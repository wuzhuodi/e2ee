"""WebSocket 消息通道：在线管理、非阻塞数据库访问、消息转发、离线暂存与 ACK 删除。"""
import asyncio
import base64
from contextlib import asynccontextmanager
import json
import logging

from fastapi import WebSocket, WebSocketDisconnect

try:
    from starlette.websockets import WebSocketDisconnected as _StarletteWSDisconnected
except ImportError:
    _StarletteWSDisconnected = None  # type: ignore[assignment]

_WS_DISCONNECT_ERRORS: tuple[type[BaseException], ...] = (
    (WebSocketDisconnect, _StarletteWSDisconnected)
    if _StarletteWSDisconnected is not None
    else (WebSocketDisconnect,)
)

from . import security
from .db import (
    get_conn,
    get_effective_server_features_for_user,
    get_known_contact_ids,
    get_server_features,
    get_users_screen_security_map,
    record_message_edge,
    set_user_online_db,
)

logger = logging.getLogger("uvicorn")

# 单条 WebSocket 文本帧上限（2 MB，足以覆盖 1 MB 图片 + base64 + 协议开销）。
MAX_WS_MESSAGE_BYTES = 2 * 1024 * 1024
# 单用户离线暂存队列上限，防止异常堆积占满磁盘。
MAX_PENDING_PER_USER = 500
# 强制屏幕保护（全局或单用户）开启时，客户端必须声明支持此全部能力才允许登录/连接
REQUIRED_SCREEN_SECURITY_CAP = "split_force_screen_security"
REQUIRED_WATERMARK_CAP = "implicit_watermark"
REQUIRED_SCREEN_SECURITY_CAPS: frozenset[str] = frozenset(
    {REQUIRED_SCREEN_SECURITY_CAP, REQUIRED_WATERMARK_CAP}
)
WS_CLOSE_UPGRADE_REQUIRED = 4426
UPGRADE_REQUIRED_DETAIL = (
    "当前服务器已开启强制屏幕保护（含暗纹防泄密水印），请将 Qivern 升级至最新版本后再使用"
)


class ConnectionManager:
    """维护 user_id -> WebSocket 的在线映射（单进程内存）。"""

    def __init__(self) -> None:
        self.active: dict[int, WebSocket] = {}
        self.usernames: dict[int, str] = {}
        self.token_hashes: dict[int, str] = {}
        self.client_caps: dict[int, set[str]] = {}
        self._announced_online: set[int] = set()
        self._presence_locks: dict[int, list] = {}
        self._presence_broadcast_locks: dict[int, list] = {}
        self._presence_epoch: dict[int, int] = {}
        self._next_epoch: int = 0

    def _bump_epoch(self, user_id: int) -> int:
        self._next_epoch += 1
        self._presence_epoch[user_id] = self._next_epoch
        return self._next_epoch

    def current_epoch(self, user_id: int) -> int:
        return self._presence_epoch.get(user_id, 0)

    def _maybe_prune_epoch(self, user_id: int) -> None:
        if (
            user_id not in self.active
            and user_id not in self._presence_locks
            and user_id not in self._presence_broadcast_locks
        ):
            self._presence_epoch.pop(user_id, None)

    @asynccontextmanager
    async def acquire_presence(self, user_id: int):
        """按 user_id 引用计数串行化上下线状态变更，引用归零自动回收锁避免内存泄漏。"""
        entry = self._presence_locks.get(user_id)
        if entry is None:
            entry = [asyncio.Lock(), 0]
            self._presence_locks[user_id] = entry
        entry[1] += 1
        lock: asyncio.Lock = entry[0]
        try:
            async with lock:
                yield
        finally:
            entry[1] -= 1
            if entry[1] <= 0 and not lock.locked():
                if self._presence_locks.get(user_id) is entry:
                    self._presence_locks.pop(user_id, None)
            self._maybe_prune_epoch(user_id)

    @asynccontextmanager
    async def acquire_presence_broadcast(self, user_id: int):
        """独立的轻量 per-user 广播顺序锁，防止快速重连时上下线扇出乱序，同时不阻塞连接/断开锁。"""
        entry = self._presence_broadcast_locks.get(user_id)
        if entry is None:
            entry = [asyncio.Lock(), 0]
            self._presence_broadcast_locks[user_id] = entry
        entry[1] += 1
        lock: asyncio.Lock = entry[0]
        try:
            async with lock:
                yield
        finally:
            entry[1] -= 1
            if entry[1] <= 0 and not lock.locked():
                if self._presence_broadcast_locks.get(user_id) is entry:
                    self._presence_broadcast_locks.pop(user_id, None)
            self._maybe_prune_epoch(user_id)

    async def connect(
        self,
        user_id: int,
        ws: WebSocket,
        *,
        username: str = "",
        token_hash: str = "",
        client_caps: set[str] | None = None,
        already_accepted: bool = False,
    ) -> WebSocket | None:
        """登记新活跃连接并返回被顶掉的旧连接（由调用方在释放 presence 锁后关闭，避免慢关闭阻塞锁）。"""
        if not already_accepted:
            await ws.accept()
        old = self.active.get(user_id)
        self.active[user_id] = ws
        if username:
            self.usernames[user_id] = username
        self.token_hashes[user_id] = token_hash
        self.client_caps[user_id] = set(client_caps or ())
        # M-1: 仅当此前无活跃连接时重置 _announced_online；重连顶号保留已上线标记，防止新连接早退漏发离线广播
        if old is None:
            self._announced_online.discard(user_id)
        self._bump_epoch(user_id)
        return old if (old is not None and old is not ws) else None

    def mark_announced_online(self, user_id: int, ws: WebSocket) -> bool:
        if self.active.get(user_id) is ws:
            self._announced_online.add(user_id)
            return True
        return False

    def disconnect(self, user_id: int, ws: WebSocket) -> tuple[bool, bool]:
        """仅当活跃连接仍是当前对象时才移除；返回 `(went_offline, was_announced_online)`。"""
        if self.active.get(user_id) is ws:
            self.active.pop(user_id, None)
            self.usernames.pop(user_id, None)
            self.token_hashes.pop(user_id, None)
            self.client_caps.pop(user_id, None)
            was_announced = user_id in self._announced_online
            self._announced_online.discard(user_id)
            self._bump_epoch(user_id)
            return True, was_announced
        return False, False

    def supports_screen_security_policy(self, user_id: int) -> bool:
        return REQUIRED_SCREEN_SECURITY_CAPS.issubset(
            self.client_caps.get(user_id, set())
        )

    def get(self, user_id: int) -> WebSocket | None:
        return self.active.get(user_id)

    def is_online(self, user_id: int) -> bool:
        return user_id in self.active


manager = ConnectionManager()


def _query_presence_targets_sync(user_id: int) -> tuple[dict[str, bool], set[int]]:
    with get_conn() as conn:
        features = get_server_features(conn)
        if not features["show_online"] or features["show_users"]:
            return features, set()
        known_uids = get_known_contact_ids(user_id, conn=conn)
        return features, known_uids


async def _safe_send(ws: WebSocket, payload: str) -> bool:
    """安全发送文本帧：成功返回 True；失败时关闭套接字并返回 False，供上层立即中止循环并防止幽灵在线。"""
    try:
        await ws.send_text(payload)
        return True
    except Exception:
        try:
            await ws.close(code=1011)
        except Exception:
            pass
        return False


_BROADCAST_SEND_TIMEOUT_S = 2.0


async def _send_with_timeout(
    ws: WebSocket,
    payload: str,
    timeout_s: float = _BROADCAST_SEND_TIMEOUT_S,
) -> None:
    try:
        await asyncio.wait_for(_safe_send(ws, payload), timeout=timeout_s)
    except (asyncio.TimeoutError, Exception):
        pass


async def _fanout_send(
    targets: list[tuple[WebSocket, str]],
    timeout_s: float = _BROADCAST_SEND_TIMEOUT_S,
) -> None:
    """并发向多个在线 WebSocket 扇出消息，单连接超时隔离，避免慢连接拖慢全局广播或锁释放。"""
    if not targets:
        return
    await asyncio.gather(
        *(_send_with_timeout(ws, payload, timeout_s) for ws, payload in targets),
        return_exceptions=True,
    )


async def broadcast_presence(
    user_id: int,
    username: str,
    online: bool,
    *,
    expected_epoch: int | None = None,
) -> None:
    """当管理员开启「显示在线状态」时，向有权限感知的在线客户端并发推送上下线事件。

    通过 `expected_epoch` + `acquire_presence_broadcast` 确保快速重连/断线时不会乱序覆盖新状态。
    """
    if not username:
        return
    if expected_epoch is not None and (
        manager.current_epoch(user_id) != expected_epoch
        or manager.is_online(user_id) != online
    ):
        return
    features, known_uids = await asyncio.to_thread(
        _query_presence_targets_sync, user_id
    )
    if not features["show_online"]:
        return

    async with manager.acquire_presence_broadcast(user_id):
        if expected_epoch is not None and (
            manager.current_epoch(user_id) != expected_epoch
            or manager.is_online(user_id) != online
        ):
            return
        if features["show_users"]:
            target_ids = [uid for uid in list(manager.active.keys()) if uid != user_id]
        else:
            # show_users=false 时仅向同群或已形成双向通信关系的联系人推送，禁止陌生账号探测
            target_ids = [
                uid
                for uid in known_uids
                if uid != user_id and uid in manager.active
            ]

        if not target_ids:
            return
        payload = json.dumps(
            {"type": "presence", "username": username, "online": online}
        )
        targets = [
            (ws, payload)
            for uid in target_ids
            if (ws := manager.get(uid)) is not None
        ]
        await _fanout_send(targets)


async def broadcast_server_config(features: dict[str, bool]) -> None:
    """向全部在线客户端并发广播最新的服务器功能开关（叠加每个用户各自的独立强制策略）；
    若客户端不支持强制屏幕保护策略而当前策略已开启，并发断开连接要求升级。"""
    active_uids = list(manager.active.keys())
    if not active_uids:
        return
    user_flags = await asyncio.to_thread(get_users_screen_security_map, active_uids)
    global_ss = bool(features.get("force_prevent_screenshot"))
    global_sr = bool(features.get("force_prevent_screen_recording"))
    show_users = bool(features.get("show_users"))
    show_online = bool(features.get("show_online"))
    send_targets: list[tuple[WebSocket, str]] = []
    kick_uids: list[int] = []
    for uid in active_uids:
        ws = manager.get(uid)
        if ws is None:
            continue
        u_ss, u_sr = user_flags.get(uid, (False, False))
        eff_ss = global_ss or u_ss
        eff_sr = global_sr or u_sr
        if (eff_ss or eff_sr) and not manager.supports_screen_security_policy(uid):
            kick_uids.append(uid)
            continue
        payload = json.dumps(
            {
                "type": "server_config",
                "show_users": show_users,
                "show_online": show_online,
                "force_prevent_screenshot": eff_ss,
                "force_prevent_screen_recording": eff_sr,
                "force_screen_security": eff_ss and eff_sr,
            }
        )
        send_targets.append((ws, payload))
    tasks = []
    if send_targets:
        tasks.append(_fanout_send(send_targets))
    for uid in kick_uids:
        tasks.append(kick_upgrade_required(uid))
    if tasks:
        await asyncio.gather(*tasks, return_exceptions=True)


async def push_user_server_config(user_id: int) -> None:
    """当单个用户的独立屏幕保护策略变更时，立即向其在线连接推送最新生效配置；
    若旧版客户端不支持强制屏幕保护，立即以 4426 断开并要求升级。"""
    ws = manager.get(user_id)
    if ws is None:
        return
    eff = await asyncio.to_thread(get_effective_server_features_for_user, user_id)
    if (
        eff["force_prevent_screenshot"] or eff["force_prevent_screen_recording"]
    ) and not manager.supports_screen_security_policy(user_id):
        await kick_upgrade_required(user_id)
        return
    payload = json.dumps(
        {
            "type": "server_config",
            "show_users": eff["show_users"],
            "show_online": eff["show_online"],
            "force_prevent_screenshot": eff["force_prevent_screenshot"],
            "force_prevent_screen_recording": eff["force_prevent_screen_recording"],
            "force_screen_security": eff["force_screen_security"],
        }
    )
    await _send_with_timeout(ws, payload)


async def broadcast_users_updated() -> None:
    """当管理员创建新用户且开启了成员列表时，并发通知在线客户端刷新成员目录。"""
    features = await asyncio.to_thread(get_server_features)
    if not features["show_users"]:
        return
    payload = json.dumps({"type": "users_updated"})
    targets = [
        (ws, payload)
        for uid in list(manager.active.keys())
        if (ws := manager.get(uid)) is not None
    ]
    await _fanout_send(targets)


async def notify_group_updated(group_id: str, user_ids: list[int]) -> None:
    """并发向在线的群成员推送群变更通知，触发客户端拉取最新群信息。"""
    payload = json.dumps({"type": "group_updated", "group_id": group_id})
    targets = [
        (ws, payload)
        for uid in user_ids
        if (ws := manager.get(uid)) is not None
    ]
    await _fanout_send(targets)


async def notify_prekeys_low(
    user_id: int,
    opk_remaining: int,
    kyber_opk_remaining: int,
) -> None:
    """当目标用户在线且服务端一次性预钥池低于水位时，通知客户端立即后台补充。"""
    ws = manager.get(user_id)
    if ws is None:
        return
    payload = json.dumps(
        {
            "type": "prekeys_low",
            "opk_remaining": opk_remaining,
            "kyber_opk_remaining": kyber_opk_remaining,
        }
    )
    await _safe_send(ws, payload)


async def kick_live_user(
    user_id: int,
    username: str = "",
    *,
    expected_token_hash: str | None = None,
) -> None:
    """强制断开指定用户的活跃 WebSocket 连接，并按用户串行同步离线状态。

    若传入 expected_token_hash，则在锁内原子校验当前连接令牌哈希，消除 TOCTOU 误踢新连接的竞态。
    """
    ws: WebSocket | None = None
    should_broadcast_offline = False
    offline_epoch = 0
    uname = username
    async with manager.acquire_presence(user_id):
        if (
            expected_token_hash is not None
            and manager.token_hashes.get(user_id) != expected_token_hash
        ):
            return
        ws = manager.get(user_id)
        uname = username or manager.usernames.get(user_id, "")
        if ws is None:
            if not manager.is_online(user_id):
                try:
                    await asyncio.to_thread(set_user_online_db, user_id, False)
                except Exception:
                    pass
            return
        went_offline, was_announced = manager.disconnect(user_id, ws)
        if went_offline and not manager.is_online(user_id):
            try:
                await asyncio.to_thread(set_user_online_db, user_id, False)
            except Exception:
                pass
            should_broadcast_offline = was_announced
            offline_epoch = manager.current_epoch(user_id)
    if should_broadcast_offline and not manager.is_online(user_id):
        try:
            await broadcast_presence(
                user_id, uname, False, expected_epoch=offline_epoch
            )
        except Exception:
            pass
    try:
        await asyncio.wait_for(ws.close(code=4401), timeout=_BROADCAST_SEND_TIMEOUT_S)
    except Exception:
        pass


async def kick_upgrade_required(user_id: int, username: str = "") -> None:
    """当强制屏幕保护策略开启而在线客户端版本过低时，发送升级提示并以 4426 关闭连接。"""
    ws: WebSocket | None = None
    should_broadcast_offline = False
    offline_epoch = 0
    uname = username
    async with manager.acquire_presence(user_id):
        ws = manager.get(user_id)
        uname = username or manager.usernames.get(user_id, "")
        if ws is None:
            return
        # M-2: 锁内二次校验能力声明，防止用户在此间隙已升级重连后被误踢
        if manager.supports_screen_security_policy(user_id):
            return
        went_offline, was_announced = manager.disconnect(user_id, ws)
        if went_offline and not manager.is_online(user_id):
            try:
                await asyncio.to_thread(set_user_online_db, user_id, False)
            except Exception:
                pass
            should_broadcast_offline = was_announced
            offline_epoch = manager.current_epoch(user_id)
    if should_broadcast_offline and not manager.is_online(user_id):
        try:
            await broadcast_presence(
                user_id, uname, False, expected_epoch=offline_epoch
            )
        except Exception:
            pass
    await _send_with_timeout(
        ws,
        json.dumps(
            {
                "type": "error",
                "code": "upgrade_required",
                "detail": UPGRADE_REQUIRED_DETAIL,
            }
        ),
    )
    try:
        await asyncio.wait_for(
            ws.close(code=WS_CLOSE_UPGRADE_REQUIRED),
            timeout=_BROADCAST_SEND_TIMEOUT_S,
        )
    except Exception:
        pass


async def kick_live_session(user_id: int, token_hash: str) -> None:
    """仅当该用户当前活跃 WS 使用的正是被吊销的 token_hash 时才在锁内原子断开该连接。"""
    if not token_hash:
        return
    await kick_live_user(user_id, expected_token_hash=token_hash)


async def handle_ws(
    ws: WebSocket,
    user_id: int,
    username: str,
    *,
    token_hash: str = "",
    client_caps: set[str] | None = None,
    already_accepted: bool = False,
) -> None:
    """单个 WebSocket 连接的生命周期。"""
    old_ws: WebSocket | None = None
    async with manager.acquire_presence(user_id):
        old_ws = await manager.connect(
            user_id,
            ws,
            username=username,
            token_hash=token_hash,
            client_caps=client_caps,
            already_accepted=already_accepted,
        )
        if manager.get(user_id) is ws:
            try:
                await asyncio.to_thread(set_user_online_db, user_id, True)
            except Exception:
                pass
    if old_ws is not None:
        try:
            await asyncio.wait_for(
                old_ws.close(code=4000), timeout=_BROADCAST_SEND_TIMEOUT_S
            )
        except Exception:
            pass
    try:
        features = await asyncio.to_thread(
            get_effective_server_features_for_user, user_id
        )
        if already_accepted:
            sent_ok = await _safe_send(
                ws,
                json.dumps(
                    {
                        "type": "auth_ok",
                        "show_users": features["show_users"],
                        "show_online": features["show_online"],
                        "force_prevent_screenshot": features["force_prevent_screenshot"],
                        "force_prevent_screen_recording": features[
                            "force_prevent_screen_recording"
                        ],
                        "force_screen_security": features["force_screen_security"],
                    }
                ),
            )
            if not sent_ok:
                return
        # 上线优先推送离线密文，避免等待跨用户在线状态扇出 I/O 并减少刚建连期间的重复投递窗口
        await _deliver_pending(user_id, ws)
        should_announce_online = False
        online_epoch = 0
        async with manager.acquire_presence(user_id):
            should_announce_online = manager.mark_announced_online(user_id, ws)
            if should_announce_online:
                online_epoch = manager.current_epoch(user_id)
        if should_announce_online and manager.get(user_id) is ws:
            await broadcast_presence(
                user_id, username, True, expected_epoch=online_epoch
            )
        while True:
            raw = await ws.receive_text()
            if len(raw.encode("utf-8")) > MAX_WS_MESSAGE_BYTES:
                await _safe_send(ws, json.dumps({"type": "error", "detail": "消息过大"}))
                continue
            try:
                data = json.loads(raw)
            except json.JSONDecodeError:
                continue
            if not isinstance(data, dict):
                continue
            await _handle_client_message(ws, user_id, username, data)
    except _WS_DISCONNECT_ERRORS:
        pass
    except RuntimeError as exc:
        msg = str(exc).lower()
        if (
            "disconnect" in msg
            or "not connected" in msg
            or "already completed" in msg
            or ("websocket" in msg and "close" in msg)
        ):
            pass
        else:
            logger.exception("websocket runtime error for user=%s", username)
    except Exception:
        logger.exception("websocket error for user=%s", username)
    finally:
        should_broadcast_offline = False
        offline_epoch = 0
        async with manager.acquire_presence(user_id):
            went_offline, was_announced = manager.disconnect(user_id, ws)
            if went_offline and not manager.is_online(user_id):
                try:
                    await asyncio.to_thread(set_user_online_db, user_id, False)
                except Exception:
                    pass
                should_broadcast_offline = was_announced
                offline_epoch = manager.current_epoch(user_id)
        if should_broadcast_offline and not manager.is_online(user_id):
            try:
                await broadcast_presence(
                    user_id, username, False, expected_epoch=offline_epoch
                )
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
        if not security.check_and_record_ws_event(user_id, "ping"):
            return
        await _safe_send(ws, json.dumps({"type": "pong"}))
    elif msg_type == "message":
        if not security.check_and_record_ws_event(user_id, "message"):
            msg_id = data.get("id")
            err = {"type": "error", "detail": "发送消息过于频繁，请稍后再试"}
            if isinstance(msg_id, str) and msg_id:
                err["id"] = msg_id
            await _safe_send(ws, json.dumps(err))
            return
        await _handle_send(ws, user_id, username, data)
    elif msg_type == "ack":
        if not security.check_and_record_ws_event(user_id, "ack"):
            return
        await _handle_ack(user_id, data)
    elif msg_type == "sync_pending":
        if not security.check_and_record_ws_event(user_id, "sync_pending"):
            await _safe_send(
                ws,
                json.dumps({"type": "error", "detail": "同步消息过于频繁，请稍后再试"}),
            )
            return
        await _deliver_pending(user_id, ws)
    elif msg_type == "watch_presence":
        # 兼容性保留空处理：实际在线状态推送严格由服务端基于 show_users / 真实联系人边计算，禁止客户端任意订阅
        security.check_and_record_ws_event(user_id, "watch_presence")


def _validate_and_store_send_sync(
    *,
    msg_id: str,
    from_user_id: int,
    to_username: str,
    ciphertext: bytes,
    group_id: str | None,
) -> tuple[str, int | None, bytes | None, int]:
    """在工作线程中使用 BEGIN IMMEDIATE 事务一次性完成目标校验、群权限校验、队列上限检查与幂等持久化。

    返回 `(status, to_user_id, canonical_ciphertext, sender_device_id)`。
    """
    with get_conn(immediate=True) as conn:
        to_row = conn.execute(
            "SELECT id FROM users WHERE username = ?", (to_username,)
        ).fetchone()
        if to_row is None:
            return "no_target", None, None, 1
        to_user_id = int(to_row["id"])

        if group_id is not None:
            sender_in_group = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (group_id, from_user_id),
            ).fetchone()
            if sender_in_group is None:
                return "sender_not_in_group", to_user_id, None, 1
            target_in_group = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (group_id, to_user_id),
            ).fetchone()
            if target_in_group is None:
                return "target_left_group", to_user_id, None, 1

        sender_dev_row = conn.execute(
            "SELECT device_id FROM key_bundles WHERE user_id = ?",
            (from_user_id,),
        ).fetchone()
        sender_device_id = int(sender_dev_row["device_id"]) if sender_dev_row else 1

        existing = conn.execute(
            """
            SELECT from_user_id, ciphertext, group_id
            FROM pending_messages
            WHERE msg_id = ? AND to_user_id = ?
            """,
            (msg_id, to_user_id),
        ).fetchone()
        if existing is not None:
            # 同 msg_id 幂等保护：同时核验发送方与 group_id，杜绝跨私聊/群聊复用 msg_id 贴错标签
            if (
                int(existing["from_user_id"]) != from_user_id
                or existing["group_id"] != group_id
            ):
                return "duplicate_conflict", to_user_id, None, sender_device_id
            if group_id is None:
                record_message_edge(from_user_id, to_user_id, conn=conn)
            return "ok", to_user_id, bytes(existing["ciphertext"]), sender_device_id

        count = conn.execute(
            "SELECT COUNT(*) FROM pending_messages WHERE to_user_id = ?",
            (to_user_id,),
        ).fetchone()[0]
        if count >= MAX_PENDING_PER_USER:
            return "queue_full", to_user_id, None, sender_device_id
        cur = conn.execute(
            """
            INSERT OR IGNORE INTO pending_messages
                (msg_id, to_user_id, from_user_id, ciphertext, group_id)
            VALUES (?, ?, ?, ?, ?)
            """,
            (msg_id, to_user_id, from_user_id, ciphertext, group_id),
        )
        if cur.rowcount == 0:
            reread = conn.execute(
                """
                SELECT from_user_id, ciphertext, group_id
                FROM pending_messages
                WHERE msg_id = ? AND to_user_id = ?
                """,
                (msg_id, to_user_id),
            ).fetchone()
            if reread is None:
                return "duplicate_conflict", to_user_id, None, sender_device_id
            if (
                int(reread["from_user_id"]) != from_user_id
                or reread["group_id"] != group_id
            ):
                return "duplicate_conflict", to_user_id, None, sender_device_id
            if group_id is None:
                record_message_edge(from_user_id, to_user_id, conn=conn)
            return "ok", to_user_id, bytes(reread["ciphertext"]), sender_device_id

        if group_id is None:
            record_message_edge(from_user_id, to_user_id, conn=conn)
        return "ok", to_user_id, ciphertext, sender_device_id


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
    group_id = (
        raw_group_id.strip()
        if isinstance(raw_group_id, str) and raw_group_id.strip()
        else None
    )
    if (
        not isinstance(to_username, str)
        or not to_username
        or not isinstance(msg_id, str)
        or len(msg_id) > 128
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

    status, to_user_id, canonical_ct, sender_device_id = await asyncio.to_thread(
        _validate_and_store_send_sync,
        msg_id=msg_id,
        from_user_id=from_user_id,
        to_username=to_username,
        ciphertext=ciphertext,
        group_id=group_id,
    )

    if status == "no_target" or to_user_id is None:
        await _safe_send(
            sender_ws,
            json.dumps({"type": "error", "id": msg_id, "detail": "目标用户不可达或不存在"}),
        )
        return
    if status == "duplicate_conflict":
        await _safe_send(
            sender_ws,
            json.dumps({"type": "error", "id": msg_id, "detail": "消息 ID 冲突，请重试"}),
        )
        return
    if status == "sender_not_in_group":
        await _safe_send(
            sender_ws,
            json.dumps({"type": "error", "id": msg_id, "detail": "你已不在该群聊中"}),
        )
        return
    if status == "target_left_group":
        await _safe_send(sender_ws, json.dumps({"type": "sent", "id": msg_id}))
        await _safe_send(
            sender_ws,
            json.dumps({"type": "group_updated", "group_id": group_id}),
        )
        return
    if status == "queue_full":
        await _safe_send(
            sender_ws,
            json.dumps({"type": "error", "id": msg_id, "detail": "对方离线消息队列已满"}),
        )
        return

    out_ct_b64 = (
        base64.b64encode(canonical_ct).decode()
        if canonical_ct is not None
        else ciphertext_b64
    )
    target_ws = manager.get(to_user_id)
    if target_ws is not None:
        payload = {
            "type": "message",
            "from": from_username,
            "from_device_id": sender_device_id,
            "id": msg_id,
            "ciphertext": out_ct_b64,
            "offline": False,
        }
        if group_id is not None:
            payload["group_id"] = group_id
        await _safe_send(target_ws, json.dumps(payload))

    await _safe_send(sender_ws, json.dumps({"type": "sent", "id": msg_id}))


_PENDING_BATCH_SIZE = 50


def _fetch_pending_batch_sync(
    user_id: int,
    *,
    after_id: int = 0,
    limit: int = _PENDING_BATCH_SIZE,
) -> list[tuple[int, dict]]:
    with get_conn(immediate=(after_id == 0)) as conn:
        if after_id == 0:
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
            SELECT pm.id, pm.msg_id, pm.ciphertext, pm.group_id, u.username AS from_username,
                   COALESCE(kb.device_id, 1) AS from_device_id
            FROM pending_messages pm
            JOIN users u ON u.id = pm.from_user_id
            LEFT JOIN key_bundles kb ON kb.user_id = pm.from_user_id
            WHERE pm.to_user_id = ? AND pm.id > ?
            ORDER BY pm.id
            LIMIT ?
            """,
            (user_id, after_id, limit),
        ).fetchall()
    out: list[tuple[int, dict]] = []
    for row in rows:
        item = {
            "type": "message",
            "from": row["from_username"],
            "from_device_id": int(row["from_device_id"]),
            "id": row["msg_id"],
            "ciphertext": base64.b64encode(row["ciphertext"]).decode(),
            "offline": True,
        }
        if row["group_id"]:
            item["group_id"] = row["group_id"]
        out.append((int(row["id"]), item))
    return out


async def _deliver_pending(user_id: int, ws: WebSocket) -> None:
    """按 50 条分页增量拉取并推送未投递密文，避免单次全量 Base64 编码峰值内存占用；发送失败即刻中止。"""
    after_id = 0
    while True:
        if manager.get(user_id) is not ws:
            break
        batch = await asyncio.to_thread(
            _fetch_pending_batch_sync,
            user_id,
            after_id=after_id,
            limit=_PENDING_BATCH_SIZE,
        )
        if not batch:
            break
        for row_id, payload in batch:
            if manager.get(user_id) is not ws:
                return
            ok = await _safe_send(ws, json.dumps(payload))
            if not ok:
                return
            after_id = row_id
        if len(batch) < _PENDING_BATCH_SIZE:
            break
        await asyncio.sleep(0)


def _delete_acked_sync(user_id: int, valid_ids: list[str]) -> None:
    with get_conn() as conn:
        conn.executemany(
            "DELETE FROM pending_messages WHERE msg_id = ? AND to_user_id = ?",
            [(mid, user_id) for mid in valid_ids],
        )


async def _handle_ack(user_id: int, data: dict) -> None:
    """客户端确认收到消息，仅删除属于当前用户的对应密文。"""
    ids = data.get("ids")
    if isinstance(ids, str):
        ids = [ids]
    if not isinstance(ids, list):
        return
    valid_ids = [mid for mid in ids if isinstance(mid, str) and mid][:500]
    if not valid_ids:
        return
    await asyncio.to_thread(_delete_acked_sync, user_id, valid_ids)
