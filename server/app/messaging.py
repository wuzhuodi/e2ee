"""WebSocket 消息通道：在线管理、消息转发、离线暂存与 ACK 删除。"""
import base64
import json
import logging

from fastapi import WebSocket, WebSocketDisconnect

from .db import get_conn

logger = logging.getLogger("uvicorn")

# 单条 WebSocket 文本帧上限（2 MB，足以覆盖 1 MB 图片 + base64 + 协议开销）。
MAX_WS_MESSAGE_BYTES = 2 * 1024 * 1024
# 单用户离线暂存队列上限，防止异常堆积占满磁盘。
MAX_PENDING_PER_USER = 500


class ConnectionManager:
    """维护 user_id -> WebSocket 的在线映射（单进程内存）。"""

    def __init__(self) -> None:
        self.active: dict[int, WebSocket] = {}

    async def connect(
        self,
        user_id: int,
        ws: WebSocket,
        *,
        already_accepted: bool = False,
    ) -> None:
        if not already_accepted:
            await ws.accept()
        old = self.active.get(user_id)
        self.active[user_id] = ws
        if old is not None and old is not ws:
            try:
                await old.close(code=4000)
            except Exception:
                pass

    def disconnect(self, user_id: int, ws: WebSocket) -> None:
        # 仅当活跃连接仍是当前对象时才移除，防止旧连接断开误删新连接。
        if self.active.get(user_id) is ws:
            self.active.pop(user_id, None)

    def get(self, user_id: int) -> WebSocket | None:
        return self.active.get(user_id)


manager = ConnectionManager()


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


async def handle_ws(
    ws: WebSocket,
    user_id: int,
    username: str,
    *,
    already_accepted: bool = False,
) -> None:
    """单个 WebSocket 连接的生命周期。"""
    await manager.connect(user_id, ws, already_accepted=already_accepted)
    try:
        if already_accepted:
            await ws.send_text(json.dumps({"type": "auth_ok"}))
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
        manager.disconnect(user_id, ws)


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
