"""管理员脚本：账号管理、功能开关、群组与存储维护、在线数据库备份。

用法:
    # 1. 账号管理
    python manage.py create_user <用户名> [--password 密码]
    python manage.py list_users
    python manage.py reset_password <用户名> [--password 新密码] [--keep-sessions]
    python manage.py kick_user <用户名> [--keep-tokens]
    python manage.py delete_user <用户名> [--yes]

    # 2. 功能开关（独立控制，无需重启服务即时生效）
    python manage.py config
    python manage.py config --show-users on|off
    python manage.py config --show-online on|off

    # 3. 群组与存储管理
    python manage.py list_groups
    python manage.py dissolve_group <群组ID> [--yes]
    python manage.py storage
    python manage.py cleanup [--all-pending]

    # 4. 在线安全备份数据库
    python manage.py backup <输出文件路径>
"""
import argparse
import getpass
import sqlite3
import sys
from datetime import datetime, timezone
from pathlib import Path

from app.db import (
    ATTACHMENTS_DIR,
    DB_PATH,
    backup_database,
    cleanup_expired_attachments,
    cleanup_expired_sessions,
    cleanup_pending_messages,
    delete_user_cascade,
    dissolve_group_by_id,
    enqueue_admin_event,
    get_conn,
    get_server_features,
    init_db,
    kick_user_sessions,
    set_server_features,
)
from app.security import hash_password

MIN_PASSWORD_LEN = 8


def _parse_toggle(val: str) -> bool:
    v = val.strip().lower()
    if v in ("on", "true", "1", "yes", "enable", "enabled"):
        return True
    if v in ("off", "false", "0", "no", "disable", "disabled"):
        return False
    raise argparse.ArgumentTypeError(f"无效开关值 '{val}'，请使用 on 或 off")


def _format_bytes(num_bytes: int) -> str:
    if num_bytes < 1024:
        return f"{num_bytes} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.1f} KB"
    return f"{num_bytes / (1024 * 1024):.2f} MB"


def create_user(username: str, password: str | None) -> None:
    init_db()
    username = username.strip()
    if not username:
        print("用户名不能为空，已取消。")
        sys.exit(1)
    if password is None:
        password = getpass.getpass(f"为 {username} 设置密码: ")
        confirm = getpass.getpass("再次输入确认: ")
        if password != confirm:
            print("两次输入不一致，已取消。")
            sys.exit(1)
    if len(password) < MIN_PASSWORD_LEN:
        print(f"密码至少 {MIN_PASSWORD_LEN} 位，已取消。")
        sys.exit(1)
    with get_conn() as conn:
        try:
            conn.execute(
                "INSERT INTO users (username, password_hash) VALUES (?, ?)",
                (username, hash_password(password)),
            )
        except sqlite3.IntegrityError:
            print(f"用户 {username} 已存在。")
            sys.exit(1)
    print(f"用户 {username} 创建成功。")


def list_users() -> None:
    init_db()
    now_iso = datetime.now(timezone.utc).isoformat()
    with get_conn() as conn:
        rows = conn.execute(
            """
            SELECT
                u.id,
                u.username,
                u.created_at,
                op.connected_at AS online_since,
                (SELECT COUNT(*) FROM sessions s WHERE s.user_id = u.id AND s.expires_at >= ?) AS active_sessions,
                (SELECT COUNT(*) FROM pending_messages pm WHERE pm.to_user_id = u.id) AS pending_count,
                EXISTS(SELECT 1 FROM key_bundles kb WHERE kb.user_id = u.id) AS has_keys
            FROM users u
            LEFT JOIN online_presence op ON op.user_id = u.id
            ORDER BY u.id
            """,
            (now_iso,),
        ).fetchall()
    if not rows:
        print("当前暂无任何用户。")
        return
    print(f"共 {len(rows)} 位用户：")
    for r in rows:
        status = f"在线(自 {r['online_since']})" if r["online_since"] else "离线"
        keys = "已上传公钥" if r["has_keys"] else "未初始化公钥"
        print(
            f"  [{r['id']}] {r['username']} | {status} | 有效会话:{r['active_sessions']} | "
            f"待收离线:{r['pending_count']} | {keys} | 创建于 {r['created_at']}"
        )


def reset_user_password(
    username: str,
    password: str | None,
    *,
    revoke_sessions: bool = True,
) -> None:
    init_db()
    target = username.strip()
    if password is None:
        password = getpass.getpass(f"为 {target} 设置新密码: ")
        confirm = getpass.getpass("再次输入确认: ")
        if password != confirm:
            print("两次输入不一致，已取消。")
            sys.exit(1)
    if len(password) < MIN_PASSWORD_LEN:
        print(f"新密码至少 {MIN_PASSWORD_LEN} 位，已取消。")
        sys.exit(1)

    with get_conn() as conn:
        row = conn.execute(
            "SELECT id FROM users WHERE username = ?",
            (target,),
        ).fetchone()
        if row is None:
            print(f"用户 {target} 不存在。")
            sys.exit(1)
        uid = int(row["id"])
        conn.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (hash_password(password), uid),
        )
        if revoke_sessions:
            conn.execute("DELETE FROM sessions WHERE user_id = ?", (uid,))
            enqueue_admin_event(
                "kick_user",
                {"user_id": uid, "username": target},
                conn=conn,
            )

    suffix = "（已吊销旧会话并强制下线）" if revoke_sessions else "（保留现有登录会话）"
    print(f"用户 {target} 密码已重置{suffix}。")


def kick_user(username: str, *, revoke_tokens: bool = True) -> None:
    init_db()
    try:
        res = kick_user_sessions(username, revoke_tokens=revoke_tokens)
    except ValueError as e:
        print(str(e))
        sys.exit(1)
    print(
        f"已向用户 {res['username']} 发送强制下线指令（吊销会话数：{res['revoked_sessions']}）。"
    )


def delete_user(username: str, *, assume_yes: bool = False) -> None:
    init_db()
    target = username.strip()
    if not assume_yes:
        ans = input(f"确认彻底删除用户 '{target}' 及其所有关联数据吗？[y/N]: ").strip().lower()
        if ans not in ("y", "yes"):
            print("已取消。")
            return
    try:
        res = delete_user_cascade(target)
    except ValueError as e:
        print(str(e))
        sys.exit(1)
    print(
        f"已删除用户 {res['username']}（清理附件 {res['removed_attachments']} 个，更新关联群组 {res['updated_groups']} 个）。"
    )


def manage_config(show_users: bool | None, show_online: bool | None) -> None:
    init_db()
    if show_users is None and show_online is None:
        features = get_server_features()
        print("当前服务器功能设置：")
    else:
        features = set_server_features(
            show_users=show_users,
            show_online=show_online,
        )
        print("服务器功能设置已更新（运行中的服务端将自动同步生效）：")

    users_label = "开启 (on)" if features["show_users"] else "关闭 (off)"
    online_label = "开启 (on)" if features["show_online"] else "关闭 (off)"
    print(f"  - 显示服务器内人员 (show_users) : {users_label}")
    print(f"  - 显示在线状态     (show_online): {online_label}")


def list_groups() -> None:
    init_db()
    with get_conn() as conn:
        groups = conn.execute(
            """
            SELECT g.id, g.name, g.created_at, u.username AS creator
            FROM groups g
            JOIN users u ON u.id = g.created_by
            ORDER BY g.created_at DESC
            """
        ).fetchall()
        if not groups:
            print("当前暂无任何群组。")
            return
        print(f"共 {len(groups)} 个群组：")
        for g in groups:
            members = [
                r["username"]
                for r in conn.execute(
                    """
                    SELECT u.username
                    FROM group_members gm JOIN users u ON u.id = gm.user_id
                    WHERE gm.group_id = ?
                    ORDER BY gm.joined_at, u.username
                    """,
                    (g["id"],),
                ).fetchall()
            ]
            pending_cnt = conn.execute(
                "SELECT COUNT(*) FROM pending_messages WHERE group_id = ?",
                (g["id"],),
            ).fetchone()[0]
            print(
                f"  [{g['id']}] {g['name']} | 创建者:{g['creator']} | "
                f"成员({len(members)}): {', '.join(members)} | 待投递密文:{pending_cnt} | 创建于 {g['created_at']}"
            )


def dissolve_group(group_id: str, *, assume_yes: bool = False) -> None:
    init_db()
    gid = group_id.strip()
    if not assume_yes:
        ans = input(f"确认强制解散群组 '{gid}' 吗？[y/N]: ").strip().lower()
        if ans not in ("y", "yes"):
            print("已取消。")
            return
    try:
        res = dissolve_group_by_id(gid)
    except ValueError as e:
        print(str(e))
        sys.exit(1)
    print(
        f"已解散群组「{res['name']}」({res['group_id']})，清理离线密文 {res['cleared_pending']} 条。"
    )


def show_storage() -> None:
    init_db()
    with get_conn() as conn:
        pm_row = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(LENGTH(ciphertext)), 0) AS bytes FROM pending_messages"
        ).fetchone()
        att_row = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(size), 0) AS bytes FROM attachments"
        ).fetchone()
        sess_cnt = conn.execute("SELECT COUNT(*) FROM sessions").fetchone()[0]

    db_bytes = 0
    for suffix in ("", "-wal", "-shm"):
        p = Path(f"{DB_PATH}{suffix}")
        if p.is_file():
            db_bytes += p.stat().st_size

    disk_att_bytes = 0
    disk_att_files = 0
    if ATTACHMENTS_DIR.is_dir():
        for f in ATTACHMENTS_DIR.glob("*.bin"):
            if f.is_file():
                disk_att_files += 1
                disk_att_bytes += f.stat().st_size

    print("服务器存储与队列统计：")
    print(f"  - SQLite 数据库文件占用 : {_format_bytes(db_bytes)} ({DB_PATH})")
    print(f"  - 登录会话记录数        : {sess_cnt}")
    print(
        f"  - 待投递离线密文队列    : {pm_row['cnt']} 条 ({_format_bytes(int(pm_row['bytes']))})"
    )
    print(
        f"  - 加密附件暂存记录/文件 : 数据库 {att_row['cnt']} 条 ({_format_bytes(int(att_row['bytes']))}) / "
        f"磁盘 {disk_att_files} 个 ({_format_bytes(disk_att_bytes)})"
    )


def run_cleanup(*, clear_all_pending: bool = False) -> None:
    init_db()
    removed_sess = cleanup_expired_sessions()
    removed_att = cleanup_expired_attachments()
    if clear_all_pending:
        with get_conn() as conn:
            removed_pm = conn.execute("DELETE FROM pending_messages").rowcount
    else:
        removed_pm = cleanup_pending_messages()

    # 同时清理磁盘上无数据库记录对应的孤立附件文件
    orphan_files = 0
    if ATTACHMENTS_DIR.is_dir():
        with get_conn() as conn:
            valid_ids = {
                r["id"] for r in conn.execute("SELECT id FROM attachments").fetchall()
            }
        for f in ATTACHMENTS_DIR.glob("*.bin"):
            if f.stem not in valid_ids:
                try:
                    f.unlink(missing_ok=True)
                    orphan_files += 1
                except OSError:
                    pass

    print(
        f"清理完成：过期会话 {removed_sess} 条，离线密文 {removed_pm} 条，"
        f"过期附件 {removed_att} 个，孤立附件文件 {orphan_files} 个。"
    )


def run_backup(output_path: str) -> None:
    init_db()
    dest = Path(output_path).expanduser().resolve()
    size = backup_database(dest)
    print(f"数据库备份成功：{dest} ({_format_bytes(size)})")


def main() -> None:
    parser = argparse.ArgumentParser(description="E2EE App 服务端管理员工具")
    subparsers = parser.add_subparsers(dest="command")

    p_create = subparsers.add_parser("create_user", help="创建新用户账号")
    p_create.add_argument("username", help="用户名")
    p_create.add_argument("--password", default=None, help="密码（不提供则交互输入）")

    subparsers.add_parser("list_users", help="列出服务器上的所有用户与在线状态")

    p_reset = subparsers.add_parser("reset_password", help="修改/重置用户密码")
    p_reset.add_argument("username", help="用户名")
    p_reset.add_argument("--password", default=None, help="新密码（不提供则交互输入）")
    p_reset.add_argument(
        "--keep-sessions",
        action="store_true",
        help="保留该用户现有登录令牌（默认重置密码时吊销所有旧会话并踢下线）",
    )

    p_kick = subparsers.add_parser("kick_user", help="强制将用户踢下线")
    p_kick.add_argument("username", help="用户名")
    p_kick.add_argument(
        "--keep-tokens",
        action="store_true",
        help="仅断开当前在线连接而不吊销登录令牌（默认同时吊销所有令牌）",
    )

    p_del = subparsers.add_parser("delete_user", help="彻底删除用户账号及关联数据")
    p_del.add_argument("username", help="用户名")
    p_del.add_argument("--yes", action="store_true", help="跳过交互确认")

    p_cfg = subparsers.add_parser(
        "config",
        help="查看或独立设置「显示服务器内人员」与「显示在线状态」开关",
    )
    p_cfg.add_argument(
        "--show-users",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否允许客户端查看服务器内成员列表（on 或 off）",
    )
    p_cfg.add_argument(
        "--show-online",
        type=_parse_toggle,
        default=None,
        metavar="on|off",
        help="是否允许客户端查看成员在线状态（on 或 off）",
    )

    subparsers.add_parser("list_groups", help="列出所有群组及成员")

    p_dissolve = subparsers.add_parser("dissolve_group", help="强制解散指定群组")
    p_dissolve.add_argument("group_id", help="群组 ID")
    p_dissolve.add_argument("--yes", action="store_true", help="跳过交互确认")

    subparsers.add_parser("storage", help="查看数据库、离线密文队列与加密附件存储统计")

    p_clean = subparsers.add_parser("cleanup", help="清理过期会话、离线密文与加密附件")
    p_clean.add_argument(
        "--all-pending",
        action="store_true",
        help="同时清空所有尚未投递的离线密文（默认仅清理超过 7 天保留期的密文）",
    )

    p_bak = subparsers.add_parser("backup", help="在线安全备份 SQLite 数据库到指定文件")
    p_bak.add_argument("output", help="备份输出文件路径")

    args = parser.parse_args()
    if args.command == "create_user":
        create_user(args.username, args.password)
    elif args.command == "list_users":
        list_users()
    elif args.command == "reset_password":
        reset_user_password(
            args.username,
            args.password,
            revoke_sessions=not args.keep_sessions,
        )
    elif args.command == "kick_user":
        kick_user(args.username, revoke_tokens=not args.keep_tokens)
    elif args.command == "delete_user":
        delete_user(args.username, assume_yes=args.yes)
    elif args.command == "config":
        manage_config(args.show_users, args.show_online)
    elif args.command == "list_groups":
        list_groups()
    elif args.command == "dissolve_group":
        dissolve_group(args.group_id, assume_yes=args.yes)
    elif args.command == "storage":
        show_storage()
    elif args.command == "cleanup":
        run_cleanup(clear_all_pending=args.all_pending)
    elif args.command == "backup":
        run_backup(args.output)
    else:
        parser.print_help()
        sys.exit(1)


if __name__ == "__main__":
    main()
