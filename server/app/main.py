"""FastAPI 应用：登录、令牌验证、公钥包、WebSocket 消息通道。"""
import asyncio
import base64
import json
import re
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone

from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request, WebSocket
from fastapi.responses import FileResponse
from pydantic import BaseModel

from . import messaging, security
from .db import (
    ATTACHMENTS_DIR,
    cleanup_expired_attachments,
    cleanup_expired_sessions,
    cleanup_pending_messages,
    clear_online_presence,
    get_conn,
    get_server_features,
    init_db,
    pop_admin_events,
)

SESSION_DAYS = 30
MAX_ATTACHMENT_BYTES = 50 * 1024 * 1024  # 50 MB 加密附件上限
_SAFE_ID_RE = re.compile(r"^[0-9a-f]{32}$")

# 过期会话与未投递密文的清理间隔（秒）。
_CLEANUP_INTERVAL_SECONDS = 60 * 60  # 每小时


async def _cleanup_loop() -> None:
    """后台周期任务：清理过期会话令牌与超期未投递密文。"""
    while True:
        await asyncio.sleep(_CLEANUP_INTERVAL_SECONDS)
        try:
            cleanup_expired_sessions()
            removed = cleanup_pending_messages()
            removed_att = cleanup_expired_attachments()
            if removed or removed_att:
                import logging

                logging.getLogger("uvicorn").info(
                    "cleaned %d expired pending messages, %d expired attachments",
                    removed,
                    removed_att,
                )
        except Exception:
            # 清理失败不影响主流程
            import logging

            logging.getLogger("uvicorn").exception("cleanup loop error")


# 管理员通过 manage.py 修改开关或创建新用户时的轮询同步间隔（秒）。
_CONFIG_WATCH_INTERVAL_SECONDS = 2.0


def _read_users_signature(conn) -> tuple[int, int]:
    row = conn.execute(
        "SELECT COUNT(*) AS cnt, COALESCE(MAX(id), 0) AS max_id FROM users"
    ).fetchone()
    return (int(row["cnt"]), int(row["max_id"]))


async def _config_watch_loop() -> None:
    """监测管理员通过 manage.py 对功能开关或用户表的变更，无需重启即时广播到在线客户端。"""
    last_features: dict[str, bool] | None = None
    last_users_sig: tuple[int, int] | None = None
    try:
        with get_conn() as conn:
            last_features = get_server_features(conn)
            last_users_sig = _read_users_signature(conn)
    except Exception:
        pass

    while True:
        await asyncio.sleep(_CONFIG_WATCH_INTERVAL_SECONDS)
        try:
            with get_conn() as conn:
                features = get_server_features(conn)
                users_sig = _read_users_signature(conn)
            if last_features is not None and features != last_features:
                last_features = features
                await messaging.broadcast_server_config(features)
            else:
                last_features = features
            if last_users_sig is not None and users_sig != last_users_sig:
                last_users_sig = users_sig
                await messaging.broadcast_users_updated()
            else:
                last_users_sig = users_sig

            events = pop_admin_events()
            for ev in events:
                ev_type = ev.get("type")
                payload = ev.get("payload") or {}
                if ev_type == "kick_user":
                    uid = payload.get("user_id")
                    uname = str(payload.get("username") or "")
                    if isinstance(uid, int):
                        await messaging.kick_live_user(uid, uname)
                elif ev_type == "user_deleted":
                    uid = payload.get("user_id")
                    uname = str(payload.get("username") or "")
                    if isinstance(uid, int):
                        await messaging.kick_live_user(uid, uname)
                    for grp in payload.get("affected_groups") or []:
                        gid = grp.get("group_id")
                        mids = grp.get("member_ids")
                        if isinstance(gid, str) and isinstance(mids, list):
                            await messaging.notify_group_updated(
                                gid,
                                [int(x) for x in mids if isinstance(x, int)],
                            )
                    await messaging.broadcast_users_updated()
                elif ev_type == "group_dissolved":
                    gid = payload.get("group_id")
                    mids = payload.get("member_ids")
                    if isinstance(gid, str) and isinstance(mids, list):
                        await messaging.notify_group_updated(
                            gid,
                            [int(x) for x in mids if isinstance(x, int)],
                        )
        except Exception:
            import logging

            logging.getLogger("uvicorn").exception("config watch loop error")


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    clear_online_presence()
    cleanup_task = asyncio.create_task(_cleanup_loop())
    watch_task = asyncio.create_task(_config_watch_loop())
    yield
    cleanup_task.cancel()
    watch_task.cancel()
    for t in (cleanup_task, watch_task):
        try:
            await t
        except asyncio.CancelledError:
            pass


app = FastAPI(title="E2EE Chat Server", lifespan=lifespan)


# ---------- 认证 ----------

def _validate_token(token: str) -> dict | None:
    """验证令牌，返回 {'user_id', 'username'} 或 None。"""
    token_hash = security.hash_token(token)
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT s.user_id, u.username, s.expires_at
            FROM sessions s JOIN users u ON u.id = s.user_id
            WHERE s.token_hash = ?
            """,
            (token_hash,),
        ).fetchone()
    if row is None:
        return None
    if datetime.fromisoformat(row["expires_at"]) < datetime.now(timezone.utc):
        return None
    return {"user_id": row["user_id"], "username": row["username"]}


def get_current_user(authorization: str | None = Header(default=None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="缺少令牌")
    user = _validate_token(authorization[len("Bearer "):])
    if user is None:
        raise HTTPException(status_code=401, detail="无效或已过期的令牌")
    return user


# ---------- 登录 ----------

class LoginRequest(BaseModel):
    username: str
    password: str


class LoginResponse(BaseModel):
    token: str
    expires_in_days: int = SESSION_DAYS


@app.post("/api/login", response_model=LoginResponse)
def login(req: LoginRequest) -> LoginResponse:
    username = req.username.strip()
    if security.is_rate_limited(username):
        raise HTTPException(status_code=429, detail="尝试次数过多，请稍后再试")

    with get_conn() as conn:
        row = conn.execute(
            "SELECT id, password_hash FROM users WHERE username = ?",
            (username,),
        ).fetchone()

    if row is None or not security.verify_password(row["password_hash"], req.password):
        security.record_failure(username)
        raise HTTPException(status_code=401, detail="用户名或密码错误")

    security.reset_attempts(username)

    token = security.generate_token()
    token_hash = security.hash_token(token)
    expires_at = (datetime.now(timezone.utc) + timedelta(days=SESSION_DAYS)).isoformat()

    with get_conn() as conn:
        conn.execute(
            "INSERT INTO sessions (token_hash, user_id, expires_at) VALUES (?, ?, ?)",
            (token_hash, row["id"], expires_at),
        )

    return LoginResponse(token=token)


@app.get("/api/me")
def me(user: dict = Depends(get_current_user)) -> dict:
    return {"username": user["username"]}


# ---------- 服务器人员列表与在线状态（两项开关独立控制） ----------

class PresenceQueryRequest(BaseModel):
    usernames: list[str]


@app.get("/api/server-config")
def server_config(user: dict = Depends(get_current_user)) -> dict:
    """返回服务器管理员配置的功能开关（是否显示成员列表、是否显示在线状态）。"""
    return get_server_features()


@app.get("/api/users")
def list_server_users(user: dict = Depends(get_current_user)) -> dict:
    """获取服务器内人员列表；仅当管理员开启 show_users 时可用，online 字段受 show_online 独立控制。"""
    with get_conn() as conn:
        features = get_server_features(conn)
        if not features["show_users"]:
            raise HTTPException(
                status_code=403,
                detail="服务器管理员已关闭成员列表显示",
            )
        rows = conn.execute(
            "SELECT id, username FROM users ORDER BY username COLLATE NOCASE"
        ).fetchall()

    show_online = features["show_online"]
    users = [
        {
            "username": r["username"],
            "online": messaging.manager.is_online(r["id"]) if show_online else None,
        }
        for r in rows
    ]
    return {
        "show_users": True,
        "show_online": show_online,
        "users": users,
    }


@app.post("/api/users/presence")
def query_users_presence(
    req: PresenceQueryRequest,
    user: dict = Depends(get_current_user),
) -> dict:
    """查询已知联系人的在线状态（受 show_online 独立控制，即使关闭 show_users 也可查询已知会话联系人）。"""
    cleaned: list[str] = []
    seen: set[str] = set()
    for raw_name in req.usernames:
        if not isinstance(raw_name, str):
            continue
        name = raw_name.strip()
        if not name or name in seen:
            continue
        seen.add(name)
        cleaned.append(name)
        if len(cleaned) >= 200:
            break

    messaging.manager.set_watched(user["user_id"], cleaned)

    with get_conn() as conn:
        features = get_server_features(conn)
        if not features["show_online"]:
            return {"show_online": False, "presence": {}}
        if not cleaned:
            return {"show_online": True, "presence": {}}
        placeholders = ",".join("?" for _ in cleaned)
        rows = conn.execute(
            f"SELECT id, username FROM users WHERE username IN ({placeholders})",
            tuple(cleaned),
        ).fetchall()

    online_names = {
        r["username"] for r in rows if messaging.manager.is_online(r["id"])
    }
    # 对离线用户与不存在用户名统一返回 False，避免关闭 show_users 时通过在线查询枚举离线账号
    return {
        "show_online": True,
        "presence": {name: (name in online_names) for name in cleaned},
    }


@app.post("/api/logout")
def logout(authorization: str | None = Header(default=None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="缺少令牌")
    token_hash = security.hash_token(authorization[len("Bearer "):])
    with get_conn() as conn:
        conn.execute("DELETE FROM sessions WHERE token_hash = ?", (token_hash,))
    return {"status": "ok"}


# ---------- 公钥包 ----------

class KeyBundleUpload(BaseModel):
    registration_id: int
    device_id: int = 1
    identity_pub: str          # base64
    signed_prekey_id: int
    signed_prekey_pub: str     # base64
    signed_prekey_sig: str     # base64
    prekey_id: int
    prekey_pub: str            # base64
    kyber_prekey_id: int
    kyber_prekey_pub: str      # base64
    kyber_prekey_sig: str      # base64


def _b64(s: str) -> bytes:
    return base64.b64decode(s)


@app.post("/api/keys")
def upload_keys(req: KeyBundleUpload, user: dict = Depends(get_current_user)) -> dict:
    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO key_bundles (
                user_id, registration_id, device_id, identity_pub,
                signed_prekey_id, signed_prekey_pub, signed_prekey_sig,
                prekey_id, prekey_pub,
                kyber_prekey_id, kyber_prekey_pub, kyber_prekey_sig
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(user_id) DO UPDATE SET
                registration_id = excluded.registration_id,
                device_id = excluded.device_id,
                identity_pub = excluded.identity_pub,
                signed_prekey_id = excluded.signed_prekey_id,
                signed_prekey_pub = excluded.signed_prekey_pub,
                signed_prekey_sig = excluded.signed_prekey_sig,
                prekey_id = excluded.prekey_id,
                prekey_pub = excluded.prekey_pub,
                kyber_prekey_id = excluded.kyber_prekey_id,
                kyber_prekey_pub = excluded.kyber_prekey_pub,
                kyber_prekey_sig = excluded.kyber_prekey_sig
            """,
            (
                user["user_id"], req.registration_id, req.device_id,
                _b64(req.identity_pub),
                req.signed_prekey_id, _b64(req.signed_prekey_pub),
                _b64(req.signed_prekey_sig),
                req.prekey_id, _b64(req.prekey_pub),
                req.kyber_prekey_id, _b64(req.kyber_prekey_pub),
                _b64(req.kyber_prekey_sig),
            ),
        )
    return {"status": "ok"}


@app.get("/api/keys/{username}")
def get_keys(username: str, user: dict = Depends(get_current_user)) -> dict:
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT kb.*
            FROM key_bundles kb JOIN users u ON u.id = kb.user_id
            WHERE u.username = ?
            """,
            (username,),
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="未找到该用户的公钥包")

    return {
        "username": username,
        "registration_id": row["registration_id"],
        "device_id": row["device_id"],
        "identity_pub": base64.b64encode(row["identity_pub"]).decode(),
        "signed_prekey_id": row["signed_prekey_id"],
        "signed_prekey_pub": base64.b64encode(row["signed_prekey_pub"]).decode(),
        "signed_prekey_sig": base64.b64encode(row["signed_prekey_sig"]).decode(),
        "prekey_id": row["prekey_id"],
        "prekey_pub": base64.b64encode(row["prekey_pub"]).decode(),
        "kyber_prekey_id": row["kyber_prekey_id"],
        "kyber_prekey_pub": base64.b64encode(row["kyber_prekey_pub"]).decode(),
        "kyber_prekey_sig": base64.b64encode(row["kyber_prekey_sig"]).decode(),
    }


# ---------- 加密附件（视频 / 文件密文暂存） ----------

@app.post("/api/attachments")
async def upload_attachment(
    request: Request,
    user: dict = Depends(get_current_user),
) -> dict:
    """上传客户端已端到端加密的二进制密文，服务端不保存文件名与明文。"""
    ATTACHMENTS_DIR.mkdir(parents=True, exist_ok=True)
    att_id = uuid.uuid4().hex
    target = ATTACHMENTS_DIR / f"{att_id}.bin"
    total = 0
    try:
        with target.open("wb") as f:
            async for chunk in request.stream():
                if not chunk:
                    continue
                total += len(chunk)
                if total > MAX_ATTACHMENT_BYTES:
                    raise HTTPException(
                        status_code=413,
                        detail=f"附件过大，上限 {MAX_ATTACHMENT_BYTES // (1024 * 1024)} MB",
                    )
                f.write(chunk)
    except HTTPException:
        target.unlink(missing_ok=True)
        raise
    except Exception:
        target.unlink(missing_ok=True)
        raise HTTPException(status_code=500, detail="上传附件失败")

    if total == 0:
        target.unlink(missing_ok=True)
        raise HTTPException(status_code=400, detail="附件为空")

    with get_conn() as conn:
        conn.execute(
            "INSERT INTO attachments (id, uploader_id, size) VALUES (?, ?, ?)",
            (att_id, user["user_id"], total),
        )
    return {"id": att_id, "size": total}


@app.get("/api/attachments/{attachment_id}")
def download_attachment(
    attachment_id: str,
    user: dict = Depends(get_current_user),
):
    if not _SAFE_ID_RE.match(attachment_id):
        raise HTTPException(status_code=400, detail="无效的附件 ID")
    with get_conn() as conn:
        row = conn.execute(
            "SELECT id FROM attachments WHERE id = ?",
            (attachment_id,),
        ).fetchone()
    target = ATTACHMENTS_DIR / f"{attachment_id}.bin"
    if row is None or not target.is_file():
        raise HTTPException(status_code=404, detail="附件不存在或已过期")
    return FileResponse(target, media_type="application/octet-stream")


# ---------- 群组管理（仅存成员关系元数据，消息端到端加密） ----------

class CreateGroupRequest(BaseModel):
    name: str
    members: list[str]


class AddMemberRequest(BaseModel):
    username: str


def _serialize_group(conn, group_id: str) -> dict | None:
    g = conn.execute(
        """
        SELECT g.id, g.name, u.username AS created_by
        FROM groups g JOIN users u ON u.id = g.created_by
        WHERE g.id = ?
        """,
        (group_id,),
    ).fetchone()
    if g is None:
        return None
    members = [
        r["username"]
        for r in conn.execute(
            """
            SELECT u.username
            FROM group_members gm JOIN users u ON u.id = gm.user_id
            WHERE gm.group_id = ?
            ORDER BY gm.joined_at, u.username
            """,
            (group_id,),
        ).fetchall()
    ]
    return {
        "id": g["id"],
        "name": g["name"],
        "created_by": g["created_by"],
        "members": members,
    }


@app.post("/api/groups")
async def create_group(
    req: CreateGroupRequest,
    user: dict = Depends(get_current_user),
) -> dict:
    name = req.name.strip()
    if not name or len(name) > 64:
        raise HTTPException(status_code=400, detail="群名称长度需在 1~64 字符之间")

    requested = {m.strip() for m in req.members if m.strip()}
    requested.add(user["username"])
    if len(requested) < 2:
        raise HTTPException(status_code=400, detail="群组至少需要 2 名成员")

    with get_conn() as conn:
        placeholders = ",".join("?" for _ in requested)
        rows = conn.execute(
            f"SELECT id, username FROM users WHERE username IN ({placeholders})",
            tuple(requested),
        ).fetchall()
        found = {r["username"]: r["id"] for r in rows}
        missing = sorted(requested - found.keys())
        if missing:
            raise HTTPException(
                status_code=404,
                detail=f"以下用户不存在: {', '.join(missing)}",
            )

        group_id = uuid.uuid4().hex
        conn.execute(
            "INSERT INTO groups (id, name, created_by) VALUES (?, ?, ?)",
            (group_id, name, user["user_id"]),
        )
        for uid in found.values():
            conn.execute(
                "INSERT OR IGNORE INTO group_members (group_id, user_id) VALUES (?, ?)",
                (group_id, uid),
            )
        result = _serialize_group(conn, group_id)
        notify_ids = [uid for uid in found.values() if uid != user["user_id"]]

    if notify_ids:
        await messaging.notify_group_updated(group_id, notify_ids)
    return result


@app.get("/api/groups")
def list_groups(user: dict = Depends(get_current_user)) -> list[dict]:
    with get_conn() as conn:
        gids = [
            r["group_id"]
            for r in conn.execute(
                """
                SELECT gm.group_id
                FROM group_members gm JOIN groups g ON g.id = gm.group_id
                WHERE gm.user_id = ?
                ORDER BY g.created_at DESC
                """,
                (user["user_id"],),
            ).fetchall()
        ]
        result = []
        for gid in gids:
            g = _serialize_group(conn, gid)
            if g is not None:
                result.append(g)
        return result


@app.get("/api/groups/{group_id}")
def get_group(group_id: str, user: dict = Depends(get_current_user)) -> dict:
    with get_conn() as conn:
        is_member = conn.execute(
            "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
            (group_id, user["user_id"]),
        ).fetchone()
        if is_member is None:
            raise HTTPException(status_code=404, detail="群组不存在或无权访问")
        g = _serialize_group(conn, group_id)
        if g is None:
            raise HTTPException(status_code=404, detail="群组不存在")
        return g


@app.post("/api/groups/{group_id}/members")
async def add_group_member(
    group_id: str,
    req: AddMemberRequest,
    user: dict = Depends(get_current_user),
) -> dict:
    target_name = req.username.strip()
    if not target_name:
        raise HTTPException(status_code=400, detail="用户名不能为空")
    with get_conn() as conn:
        is_member = conn.execute(
            "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
            (group_id, user["user_id"]),
        ).fetchone()
        if is_member is None:
            raise HTTPException(status_code=403, detail="非群成员无法邀请")
        target = conn.execute(
            "SELECT id FROM users WHERE username = ?",
            (target_name,),
        ).fetchone()
        if target is None:
            raise HTTPException(status_code=404, detail=f"用户 {target_name} 不存在")
        conn.execute(
            "INSERT OR IGNORE INTO group_members (group_id, user_id) VALUES (?, ?)",
            (group_id, target["id"]),
        )
        member_ids = [
            r["user_id"]
            for r in conn.execute(
                "SELECT user_id FROM group_members WHERE group_id = ?",
                (group_id,),
            ).fetchall()
        ]
        result = _serialize_group(conn, group_id)

    await messaging.notify_group_updated(group_id, member_ids)
    return result


@app.delete("/api/groups/{group_id}/members/me")
async def leave_group(group_id: str, user: dict = Depends(get_current_user)) -> dict:
    with get_conn() as conn:
        conn.execute(
            "DELETE FROM group_members WHERE group_id = ? AND user_id = ?",
            (group_id, user["user_id"]),
        )
        # 立即清理该用户在该群尚未投递的离线密文，确保退群后不会再收到该群任何消息
        conn.execute(
            "DELETE FROM pending_messages WHERE to_user_id = ? AND group_id = ?",
            (user["user_id"], group_id),
        )
        remain_ids = [
            r["user_id"]
            for r in conn.execute(
                "SELECT user_id FROM group_members WHERE group_id = ?",
                (group_id,),
            ).fetchall()
        ]
        if not remain_ids:
            conn.execute("DELETE FROM groups WHERE id = ?", (group_id,))

    if remain_ids:
        await messaging.notify_group_updated(group_id, remain_ids)
    return {"status": "ok"}


@app.delete("/api/me/conversations")
async def clear_my_conversations(user: dict = Depends(get_current_user)) -> dict:
    """清除聊天记录时调用：退出所有已加入群聊并清空该用户服务端未投递密文队列。"""
    notify_map: dict[str, list[int]] = {}
    with get_conn() as conn:
        gids = [
            r["group_id"]
            for r in conn.execute(
                "SELECT group_id FROM group_members WHERE user_id = ?",
                (user["user_id"],),
            ).fetchall()
        ]
        conn.execute(
            "DELETE FROM group_members WHERE user_id = ?",
            (user["user_id"],),
        )
        for gid in gids:
            remain_ids = [
                r["user_id"]
                for r in conn.execute(
                    "SELECT user_id FROM group_members WHERE group_id = ?",
                    (gid,),
                ).fetchall()
            ]
            if not remain_ids:
                conn.execute("DELETE FROM groups WHERE id = ?", (gid,))
            else:
                notify_map[gid] = remain_ids

        cur = conn.execute(
            "DELETE FROM pending_messages WHERE to_user_id = ?",
            (user["user_id"],),
        )
        cleared_pending = cur.rowcount

    for gid, member_ids in notify_map.items():
        await messaging.notify_group_updated(gid, member_ids)

    return {
        "status": "ok",
        "left_groups": len(gids),
        "cleared_pending": cleared_pending,
    }


# ---------- WebSocket ----------

_WS_AUTH_TIMEOUT_SECONDS = 5.0


@app.websocket("/ws")
async def ws_endpoint(websocket: WebSocket, token: str = Query(default="")):
    # 1. 优先从 Authorization Header 获取令牌，其次兼容 query ?token=
    if not token:
        auth_header = websocket.headers.get("authorization", "")
        if auth_header.startswith("Bearer "):
            token = auth_header[len("Bearer "):]

    accepted = False
    if not token:
        # 2. 首帧鉴权：避免令牌出现在 URL 日志中
        await websocket.accept()
        accepted = True
        try:
            raw = await asyncio.wait_for(
                websocket.receive_text(),
                timeout=_WS_AUTH_TIMEOUT_SECONDS,
            )
            data = json.loads(raw)
        except Exception:
            await websocket.close(code=4401)
            return
        if not isinstance(data, dict) or data.get("type") != "auth":
            await websocket.close(code=4401)
            return
        token = str(data.get("token") or "")

    user = _validate_token(token)
    if user is None:
        await websocket.close(code=4401)
        return

    await messaging.handle_ws(
        websocket,
        user["user_id"],
        user["username"],
        already_accepted=accepted,
    )
