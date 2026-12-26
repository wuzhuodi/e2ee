"""WebSocket 消息通道：在线管理、消息转发、离线暂存与 ACK 删除。"""
import base64
import json
import logging

from fastapi import WebSocket, WebSocketDisconnect

from .db import get_conn, get_server_features, set_user_online_db

logger = logging.getLogger("uvicorn")

# 单条 WebSocket 文本帧上限（2 MB，足以覆盖 1 MB 图片 + base64 + 协议开销）。
MAX_WS_MESSAGE_BYTES = 2 * 1024 * 1024
# 单用户离线暂存队列上限，防止异常堆积占满磁盘。
MAX_PENDING_PER_USER = 500


class ConnectionManager:
    """维护 user_id -> WebSocket 的在线映射与在线状态订阅（单进程内存）。"""

    def __init__(self) -> None:
        self.active: dict[int, WebSocket] = {}
        self.usernames: dict[int, str] = {}
        self.watched: dict[int, set[str]] = {}

    async def connect(
        self,
        user_id: int,
        ws: WebSocket,
        *,
        username: str = "",
        already_accepted: bool = False,
    ) -> None:
        if not already_accepted:
            await ws.accept()
        old = self.active.get(user_id)
        self.active[user_id] = ws
        if username:
            self.usernames[user_id] = username
        self.watched.setdefault(user_id, set())
        if old is not None and old is not ws:
            try:
                await old.close(code=4000)
            except Exception:
                pass

    def disconnect(self, user_id: int, ws: WebSocket) -> bool:
        """仅当活跃连接仍是当前对象时才移除；返回该用户是否因此真正离线。"""
        if self.active.get(user_id) is ws:
            self.active.pop(user_id, None)
            self.usernames.pop(user_id, None)
            self.watched.pop(user_id, None)
            return True
        return False

    def get(self, user_id: int) -> WebSocket | None:
        return self.active.get(user_id)

    def is_online(self, user_id: int) -> bool:
        return user_id in self.active

    def set_watched(self, user_id: int, usernames: list[str] | set[str]) -> None:
        if user_id not in self.active:
            return
        cleaned = {
            u.strip()
            for u in usernames
            if isinstance(u, str) and u.strip()
        }
        # 限制单连接最多订阅 200 个联系人，防止内存膨胀
        self.watched[user_id] = set(list(cleaned)[:200])


manager = ConnectionManager()


async def broadcast_presence(user_id: int, username: str, online: bool) -> None:
    """当管理员开启「显示在线状态」时，向有权限感知的在线客户端实时推送上下线事件。"""
    if not username:
        return
    features = get_server_features()
    if not features["show_online"]:
        return

    if features["show_users"]:
        target_ids = [uid for uid in list(manager.active.keys()) if uid != user_id]
    else:
        # 未开启「显示服务器内人员」时，仅向同群成员或已添加该联系人的会话推送，绝不泄露未知用户名
        with get_conn() as conn:
            shared_group_uids = {
                r["user_id"]
                for r in conn.execute(
                    """
                    SELECT DISTINCT gm2.user_id
                    FROM group_members gm1
                    JOIN group_members gm2 ON gm1.group_id = gm2.group_id
                    WHERE gm1.user_id = ? AND gm2.user_id != ?
                    """,
                    (user_id, user_id),
                ).fetchall()
            }
        watcher_uids = {
            uid
            for uid, wset in list(manager.watched.items())
            if uid != user_id and username in wset
        }
        target_ids = [
            uid
            for uid in (shared_group_uids | watcher_uids)
            if uid in manager.active
        ]

    if not target_ids:
        return
    payload = json.dumps(
        {"type": "presence", "username": username, "online": online}
    )
    for uid in target_ids:
        ws = manager.get(uid)
        if ws is None:
            continue
        try:
            await ws.send_text(payload)
        except Exception:
            manager.disconnect(uid, ws)


async def broadcast_server_config(features: dict[str, bool]) -> None:
    """管理员修改服务器功能开关后，实时推送给所有在线客户端即时生效。"""
    payload = json.dumps(
        {
            "type": "server_config",
            "show_users": features["show_users"],
            "show_online": features["show_online"],
        }
    )
    for uid, ws in list(manager.active.items()):
        try:
            await ws.send_text(payload)
        except Exception:
            manager.disconnect(uid, ws)


async def broadcast_users_updated() -> None:
    """当开启成员列表且服务器新增/变更账号时，通知在线客户端刷新成员目录。"""
    features = get_server_features()
    if not features["show_users"]:
        return
    payload = json.dumps({"type": "users_updated"})
    for uid, ws in list(manager.active.items()):
        try:
            await ws.send_text(payload)
        except Exception:
            manager.disconnect(uid, ws)


async def notify_group_updated(group_id: str, member_user_ids: list[int]) -> None:
    """向在线群成员推送群成员变更通知，促使客户端立即刷新成员列表。"""
    payload = json.dumps({"type": "group_updated", "group_id": group_id})
    for uid in member_user_ids:
        ws = manager.get(uid)
        if ws is None:
            continue
        try:
            await ws.send_text(payload)
        except Exception:
            manager.disconnect(uid, ws)


async def kick_live_user(user_id: int, username: str) -> None:
    """管理员强制下线或删除用户时，立即断开其活跃 WebSocket 连接并广播离线状态。"""
    ws = manager.get(user_id)
    if ws is None:
        try:
            set_user_online_db(user_id, False)
        except Exception:
            pass
        return
    went_offline = manager.disconnect(user_id, ws)
    if went_offline:
        try:
            set_user_online_db(user_id, False)
        except Exception:
            pass
    try:
        await ws.close(code=4401)
    except Exception:
        pass
    if went_offline:
        try:
            await broadcast_presence(user_id, username, False)
        except Exception:
            pass


async def handle_ws(
    ws: WebSocket,
    user_id: int,
    username: str,
    *,
    already_accepted: bool = False,
) -> None:
    """单个 WebSocket 连接的生命周期。"""
    await manager.connect(
        user_id,
        ws,
        username=username,
        already_accepted=already_accepted,
    )
    try:
        set_user_online_db(user_id, True)
    except Exception:
        pass
    went_offline = False
    try:
        features = get_server_features()
        if already_accepted:
            await ws.send_text(
                json.dumps(
                    {
                        "type": "auth_ok",
                        "show_users": features["show_users"],
                        "show_online": features["show_online"],
                    }
                )
            )
        await broadcast_presence(user_id, username, True)
        # 上线先推送离线密文
        await _deliver_pending(user_id, ws)
        while True:
            raw = await ws.receive_text()
            if len(raw.encode("utf-8")) > MAX_WS_MESSAGE_BYTES:
                await ws.send_text(json.dumps({"type": "error", "detail": "消息过大"}))
                continue
            try:
                data = json.loads(raw)
            except json.JSONDecodeError:
                continue
            if not isinstance(data, dict):
                continue
            await _handle_client_message(ws, user_id, username, data)
    except WebSocketDisconnect:
        pass
    except Exception:
        logger.exception("websocket error for user=%s", username)
    finally:
        went_offline = manager.disconnect(user_id, ws)
        if went_offline:
            try:
                set_user_online_db(user_id, False)
            except Exception:
                pass
            try:
                await broadcast_presence(user_id, username, False)
            except Exception:
                pass


async def _handle_client_message(
    ws: WebSocket,
    user_id: int,
    username: str,
    data: dict,
) -> None:
    msg_type = data.get("type")
    if msg_type == "ping":
        await ws.send_text(json.dumps({"type": "pong"}))
    elif msg_type == "message":
        await _handle_send(ws, user_id, username, data)
    elif msg_type == "ack":
        await _handle_ack(user_id, data)
    elif msg_type == "watch_presence":
        names = data.get("usernames")
        if isinstance(names, list):
            manager.set_watched(
                user_id,
                [u for u in names if isinstance(u, str)],
            )


def _store_pending(
    msg_id: str,
    to_user_id: int,
    from_user_id: int,
    ciphertext: bytes,
    group_id: str | None = None,
) -> bool:
    """将密文写入 pending_messages；超限时返回 False。"""
    with get_conn() as conn:
        count = conn.execute(
            "SELECT COUNT(*) FROM pending_messages WHERE to_user_id = ?",
            (to_user_id,),
        ).fetchone()[0]
        if count >= MAX_PENDING_PER_USER:
            return False
        conn.execute(
            """
            INSERT OR IGNORE INTO pending_messages
                (msg_id, to_user_id, from_user_id, ciphertext, group_id)
            VALUES (?, ?, ?, ?, ?)
            """,
            (msg_id, to_user_id, from_user_id, ciphertext, group_id),
        )
    return True


async def _handle_send(
    sender_ws: WebSocket,
    from_user_id: int,
    from_username: str,
    data: dict,
) -> None:
    """客户端发来密文：先落盘再尝试在线投递（等接收方 ACK 后删除），防止半开连接静默丢消息。"""
    to_username = data.get("to")
    msg_id = data.get("id")
    ciphertext_b64 = data.get("ciphertext")
    raw_group_id = data.get("group_id")
    group_id = raw_group_id.strip() if isinstance(raw_group_id, str) and raw_group_id.strip() else None
    if (
        not isinstance(to_username, str)
        or not to_username
        or not isinstance(msg_id, str)
        or not msg_id
        or not isinstance(ciphertext_b64, str)
        or not ciphertext_b64
    ):
        return

    try:
        ciphertext = base64.b64decode(ciphertext_b64, validate=True)
    except Exception:
        return
    if not ciphertext or len(ciphertext) > MAX_WS_MESSAGE_BYTES:
        return

    with get_conn() as conn:
        to_row = conn.execute(
            "SELECT id FROM users WHERE username = ?", (to_username,)
        ).fetchone()
        if to_row is None:
            return
        to_user_id = to_row["id"]

        if group_id is not None:
            sender_in_group = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (group_id, from_user_id),
            ).fetchone()
            if sender_in_group is None:
                await sender_ws.send_text(
                    json.dumps({"type": "error", "id": msg_id, "detail": "你已不在该群聊中"})
                )
                return
            target_in_group = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (group_id, to_user_id),
            ).fetchone()
            if target_in_group is None:
                # 接收方已退出群聊：不落盘、不转发、不弹通知，同时通知发送方刷新群成员列表
                await sender_ws.send_text(json.dumps({"type": "sent", "id": msg_id}))
                try:
                    await sender_ws.send_text(
                        json.dumps({"type": "group_updated", "group_id": group_id})
                    )
                except Exception:
                    pass
                return

    # 先持久化，确保即使目标连接半开或发送异常也不丢消息；客户端收到后统一发 ACK 删除。
    if not _store_pending(msg_id, to_user_id, from_user_id, ciphertext, group_id=group_id):
        await sender_ws.send_text(
            json.dumps({"type": "error", "id": msg_id, "detail": "对方离线消息队列已满"})
        )
        return

    target_ws = manager.get(to_user_id)
    if target_ws is not None:
        payload = {
            "type": "message",
            "from": from_username,
            "id": msg_id,
            "ciphertext": ciphertext_b64,
            "offline": False,
        }
        if group_id is not None:
            payload["group_id"] = group_id
        try:
            await target_ws.send_text(json.dumps(payload))
        except Exception:
            # 目标连接实际已断开：清理死连接，消息已落盘，等对方重连投递。
            manager.disconnect(to_user_id, target_ws)

    await sender_ws.send_text(json.dumps({"type": "sent", "id": msg_id}))


async def _deliver_pending(user_id: int, ws: WebSocket) -> None:
    """上线时推送所有未投递密文（推送后不删，等 ACK）；跳过已退出群聊的残留密文。"""
    with get_conn() as conn:
        # 清理任何该用户已不在群成员表中的群离线密文
        conn.execute(
            """
            DELETE FROM pending_messages
            WHERE to_user_id = ?
              AND group_id IS NOT NULL
              AND NOT EXISTS (
                  SELECT 1 FROM group_members gm
                  WHERE gm.group_id = pending_messages.group_id
                    AND gm.user_id = pending_messages.to_user_id
              )
            """,
            (user_id,),
        )
        rows = conn.execute(
            """
            SELECT pm.msg_id, pm.ciphertext, pm.group_id, u.username AS from_username
            FROM pending_messages pm JOIN users u ON u.id = pm.from_user_id
            WHERE pm.to_user_id = ?
            ORDER BY pm.id
            """,
            (user_id,),
        ).fetchall()

    for row in rows:
        payload = {
            "type": "message",
            "from": row["from_username"],
            "id": row["msg_id"],
            "ciphertext": base64.b64encode(row["ciphertext"]).decode(),
            "offline": True,
        }
        if row["group_id"]:
            payload["group_id"] = row["group_id"]
        await ws.send_text(json.dumps(payload))


async def _handle_ack(user_id: int, data: dict) -> None:
    """客户端确认收到消息，仅删除属于当前用户的对应密文。"""
    ids = data.get("ids")
    if isinstance(ids, str):
        ids = [ids]
    if not isinstance(ids, list):
        return
    valid_ids = [mid for mid in ids if isinstance(mid, str) and mid]
    if not valid_ids:
        return
    with get_conn() as conn:
        for mid in valid_ids:
            conn.execute(
                "DELETE FROM pending_messages WHERE msg_id = ? AND to_user_id = ?",
                (mid, user_id),
            )
