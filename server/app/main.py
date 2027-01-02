"""FastAPI 应用：认证、双维限流与防枚举、多预钥池 PQXDH、附件配额、WebSocket 通道。"""
import asyncio
import base64
import binascii
import ipaddress
import json
import logging
import os
import re
import threading
import time
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone

from fastapi import Depends, FastAPI, Header, HTTPException, Query, Request, WebSocket
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
from starlette.background import BackgroundTask

from . import messaging, security
from .db import (
    ATTACHMENTS_DIR,
    LOW_PREKEY_THRESHOLD,
    can_user_access_attachment,
    cleanup_expired_attachments,
    cleanup_expired_sessions,
    cleanup_pending_messages,
    clear_online_presence,
    consume_user_key_bundle,
    get_conn,
    get_effective_server_features_for_user,
    get_known_contact_ids,
    get_prekey_counts,
    get_server_features,
    get_user_attachment_usage_bytes,
    get_user_identity_only,
    init_db,
    list_user_sessions,
    pop_admin_events,
    revoke_user_session,
    touch_session_last_seen,
    upsert_key_bundle_and_opks,
)

logger = logging.getLogger("uvicorn")

SESSION_DAYS = 30
MAX_ATTACHMENT_BYTES = 50 * 1024 * 1024  # 单文件 50 MB 加密附件上限
MAX_GROUP_MEMBERS = 100                  # 单群人数上限
def _parse_quota_mb() -> int:
    raw = os.environ.get("E2EE_USER_ATTACHMENT_QUOTA_MB", "500").strip()
    if not raw:
        return 500
    try:
        return max(50, int(raw))
    except ValueError:
        logger.warning(
            "Invalid E2EE_USER_ATTACHMENT_QUOTA_MB=%r; falling back to 500 MB", raw
        )
        return 500


_QUOTA_MB = _parse_quota_mb()
USER_ATTACHMENT_QUOTA_BYTES = _QUOTA_MB * 1024 * 1024  # 单用户默认 500 MB 暂存总配额
_SAFE_ID_RE = re.compile(r"^[0-9a-f]{32}$")

# 并发上传配额预占锁（防止 TOCTOU 竞态绕过单用户空间配额）
_quota_lock = threading.Lock()
_inflight_upload_bytes: dict[int, int] = {}
_CHUNKED_QUOTA_STEP_BYTES = 1 * 1024 * 1024  # 流式无 Content-Length 上传按 1 MB 增量预占

# 会话 last_seen_at 节流更新缓存（同一 token 每 60 秒最多写盘一次）
_last_seen_lock = threading.Lock()
_last_seen_touch_mono: dict[str, float] = {}
_LAST_SEEN_TOUCH_INTERVAL_S = 60.0

# 仅在显式设置 E2EE_ENABLE_DOCS=1 时暴露 Swagger / OpenAPI 文档
_ENABLE_DOCS = os.environ.get("E2EE_ENABLE_DOCS", "").strip().lower() in (
    "1",
    "true",
    "yes",
)

_CLEANUP_INTERVAL_SECONDS = 60 * 60
_CONFIG_WATCH_INTERVAL_SECONDS = 2.0


def _run_periodic_cleanup_sync() -> tuple[int, int]:
    cleanup_expired_sessions()
    removed = cleanup_pending_messages()
    removed_att = cleanup_expired_attachments()
    return removed, removed_att


async def _cleanup_loop() -> None:
    """后台周期任务：清理过期会话令牌、超期离线密文与超期加密附件。"""
    while True:
        await asyncio.sleep(_CLEANUP_INTERVAL_SECONDS)
        try:
            removed, removed_att = await asyncio.to_thread(_run_periodic_cleanup_sync)
            if removed or removed_att:
                logger.info(
                    "cleaned %d expired pending messages, %d expired attachments",
                    removed,
                    removed_att,
                )
        except Exception:
            logger.exception("cleanup loop error")


def _read_config_and_users_sig_sync() -> tuple[dict[str, bool], tuple[int, int]]:
    with get_conn() as conn:
        features = get_server_features(conn)
        row = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(MAX(id), 0) AS max_id FROM users"
        ).fetchone()
        users_sig = (int(row["cnt"]), int(row["max_id"]))
    return features, users_sig


def _poll_config_and_events_sync() -> tuple[dict[str, bool], tuple[int, int], list[dict]]:
    features, users_sig = _read_config_and_users_sig_sync()
    events = pop_admin_events()
    return features, users_sig, events


async def _config_watch_loop() -> None:
    """监测管理员通过 manage.py 对功能开关或用户表的变更，无需重启即时广播到在线客户端。"""
    last_features: dict[str, bool] | None = None
    last_users_sig: tuple[int, int] | None = None
    try:
        # 启动初始化仅采样配置快照，不 pop_admin_events，避免重启期间积压事件被丢弃
        f0, u0 = await asyncio.to_thread(_read_config_and_users_sig_sync)
        last_features = f0
        last_users_sig = u0
    except Exception:
        pass

    while True:
        await asyncio.sleep(_CONFIG_WATCH_INTERVAL_SECONDS)
        try:
            features, users_sig, events = await asyncio.to_thread(
                _poll_config_and_events_sync
            )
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
                elif ev_type == "user_config_updated":
                    uid = payload.get("user_id")
                    if isinstance(uid, int):
                        await messaging.push_user_server_config(uid)
        except Exception:
            logger.exception("config watch loop error")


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


app = FastAPI(
    title="Qivern Chat Server",
    lifespan=lifespan,
    docs_url="/docs" if _ENABLE_DOCS else None,
    redoc_url="/redoc" if _ENABLE_DOCS else None,
    openapi_url="/openapi.json" if _ENABLE_DOCS else None,
)


# ---------- 认证与客户端真实 IP 提取 ----------

_TRUSTED_LOCAL_PEERS = {"127.0.0.1", "::1", "localhost", "testclient"}
_trusted_proxy_cache_raw: str | None = None
_trusted_proxy_cache_nets: list[ipaddress.IPv4Network | ipaddress.IPv6Network] = []


def _parse_trusted_proxy_networks() -> list[ipaddress.IPv4Network | ipaddress.IPv6Network]:
    global _trusted_proxy_cache_raw, _trusted_proxy_cache_nets
    raw = os.environ.get("TRUSTED_PROXY_CIDRS", "127.0.0.1/32,::1/128")
    if raw == _trusted_proxy_cache_raw:
        return _trusted_proxy_cache_nets
    nets: list[ipaddress.IPv4Network | ipaddress.IPv6Network] = []
    for part in raw.split(","):
        part = part.strip()
        if not part:
            continue
        try:
            nets.append(ipaddress.ip_network(part, strict=False))
        except ValueError:
            pass
    _trusted_proxy_cache_raw = raw
    _trusted_proxy_cache_nets = nets
    return nets


def _is_trusted_proxy_peer(peer: str) -> bool:
    if peer in _TRUSTED_LOCAL_PEERS:
        return True
    try:
        addr = ipaddress.ip_address(peer)
    except ValueError:
        return False
    return any(addr in net for net in _parse_trusted_proxy_networks())


def _extract_client_ip_from_headers(peer: str, headers) -> str:
    """仅当直连对端属于受信任代理网段时才读取转发头；默认不信任客户端传入的 CF-Connecting-IP。"""
    if _is_trusted_proxy_peer(peer):
        trust_cf = os.environ.get("E2EE_TRUST_CF_HEADER", "").strip().lower() in (
            "1",
            "true",
            "yes",
        )
        if trust_cf:
            cf_ip = (headers.get("cf-connecting-ip") or "").strip()
            if cf_ip:
                return cf_ip[:64]
        real_ip = (headers.get("x-real-ip") or "").strip()
        if real_ip:
            return real_ip[:64]
        xff = (headers.get("x-forwarded-for") or "").strip()
        if xff:
            return xff.split(",")[0].strip()[:64]
    return peer


def _extract_client_ip(request: Request) -> str:
    peer = request.client.host if request.client else "unknown"
    return _extract_client_ip_from_headers(peer, request.headers)


def _validate_token(token: str) -> dict | None:
    """验证令牌，返回 {'user_id', 'username', 'token_hash'} 或 None。"""
    if not token or len(token) > 256:
        return None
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
    now_mono = time.monotonic()
    should_touch = False
    with _last_seen_lock:
        prev = _last_seen_touch_mono.get(token_hash)
        if prev is None or (now_mono - prev) >= _LAST_SEEN_TOUCH_INTERVAL_S:
            if len(_last_seen_touch_mono) > 4096:
                cutoff = now_mono - _LAST_SEEN_TOUCH_INTERVAL_S
                stale = [k for k, v in _last_seen_touch_mono.items() if v < cutoff]
                for k in stale:
                    _last_seen_touch_mono.pop(k, None)
            _last_seen_touch_mono[token_hash] = now_mono
            should_touch = True
    if should_touch:
        try:
            touch_session_last_seen(token_hash)
        except Exception:
            pass
    return {
        "user_id": int(row["user_id"]),
        "username": row["username"],
        "token_hash": token_hash,
    }


def _parse_client_caps(headers, extra_caps=None) -> set[str]:
    """解析客户端上报的能力列表（支持 HTTP/WS 请求头 X-E2EE-Client-Caps 及 JSON body/auth 帧）。"""
    caps: set[str] = set()
    raw_hdr = (headers.get("x-e2ee-client-caps") or "").strip()
    if raw_hdr:
        for item in raw_hdr.split(","):
            name = item.strip()[:64]
            if name:
                caps.add(name)
    if isinstance(extra_caps, (list, tuple, set)):
        for item in list(extra_caps)[:32]:
            if isinstance(item, str):
                name = item.strip()[:64]
                if name:
                    caps.add(name)
    return caps


def _enforce_screen_security_client_cap(user_id: int, client_caps: set[str]) -> None:
    """当全局或单用户开启了强制禁止截屏/录屏策略时，强制拦截未声明支持全部必需能力（含暗纹水印）的旧版客户端（HTTP 426）。"""
    eff = get_effective_server_features_for_user(user_id)
    if eff["force_prevent_screenshot"] or eff["force_prevent_screen_recording"]:
        if not messaging.REQUIRED_SCREEN_SECURITY_CAPS.issubset(client_caps):
            raise HTTPException(
                status_code=426,
                detail=messaging.UPGRADE_REQUIRED_DETAIL,
            )


def get_current_user(
    request: Request,
    authorization: str | None = Header(default=None),
) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="缺少令牌")
    user = _validate_token(authorization[len("Bearer "):])
    if user is None:
        raise HTTPException(status_code=401, detail="无效或已过期的令牌")
    _enforce_screen_security_client_cap(
        user["user_id"], _parse_client_caps(request.headers)
    )
    return user


# ---------- 登录 ----------

class LoginRequest(BaseModel):
    username: str = Field(..., min_length=1, max_length=64)
    password: str = Field(..., min_length=1, max_length=256)
    client_version: str | None = Field(default=None, max_length=32)
    client_caps: list[str] = Field(default_factory=list)


class LoginResponse(BaseModel):
    token: str
    expires_in_days: int = SESSION_DAYS


@app.post("/api/login", response_model=LoginResponse)
def login(req: LoginRequest, request: Request) -> LoginResponse:
    username = req.username.strip()
    client_ip = _extract_client_ip(request)
    if not username or len(username) > 64:
        raise HTTPException(status_code=400, detail="用户名格式无效")
    if security.is_rate_limited(username, client_ip):
        raise HTTPException(status_code=429, detail="尝试次数过多，请稍后再试")

    with get_conn() as conn:
        row = conn.execute(
            "SELECT id, password_hash FROM users WHERE username = ?",
            (username,),
        ).fetchone()

    if row is None:
        security.verify_dummy_password(req.password)
        security.record_failure(username, client_ip)
        raise HTTPException(status_code=401, detail="用户名或密码错误")

    if not security.verify_password(row["password_hash"], req.password):
        security.record_failure(username, client_ip)
        raise HTTPException(status_code=401, detail="用户名或密码错误")

    security.reset_attempts(username, client_ip)

    _enforce_screen_security_client_cap(
        int(row["id"]),
        _parse_client_caps(request.headers, req.client_caps),
    )

    token = security.generate_token()
    token_hash = security.hash_token(token)
    session_id = uuid.uuid4().hex[:16]
    now_iso = datetime.now(timezone.utc).isoformat()
    expires_at = (
        datetime.now(timezone.utc) + timedelta(days=SESSION_DAYS)
    ).isoformat()

    with get_conn() as conn:
        conn.execute(
            """
            INSERT INTO sessions (token_hash, user_id, expires_at, session_id, created_at, last_seen_at)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (token_hash, row["id"], expires_at, session_id, now_iso, now_iso),
        )

    return LoginResponse(token=token)


@app.get("/api/me")
def me(user: dict = Depends(get_current_user)) -> dict:
    return {"username": user["username"]}


@app.get("/api/sessions")
def get_my_sessions(user: dict = Depends(get_current_user)) -> list[dict]:
    """列出当前用户的有效登录会话。"""
    return list_user_sessions(user["user_id"], user["token_hash"])


@app.delete("/api/sessions/{session_id}")
async def delete_my_session(
    session_id: str,
    user: dict = Depends(get_current_user),
) -> dict:
    """吊销当前用户的指定登录会话，并立即断开该会话对应的活跃 WebSocket 连接。"""
    if not re.match(r"^[0-9a-f]{16}$", session_id):
        raise HTTPException(status_code=400, detail="无效的会话 ID")
    revoked_hash = await asyncio.to_thread(
        revoke_user_session, user["user_id"], session_id
    )
    if revoked_hash is None:
        raise HTTPException(status_code=404, detail="会话不存在")
    await messaging.kick_live_session(user["user_id"], revoked_hash)
    return {"status": "ok"}


# ---------- 服务器人员列表与在线状态（两项开关独立控制） ----------

class PresenceQueryRequest(BaseModel):
    usernames: list[str]


@app.get("/api/server-config")
def server_config(user: dict = Depends(get_current_user)) -> dict:
    """返回对当前用户最终生效的功能开关（叠加全局开关与单用户强制策略）。"""
    return get_effective_server_features_for_user(user["user_id"])


@app.get("/api/users")
def list_server_users(user: dict = Depends(get_current_user)) -> dict:
    """获取服务器内人员列表；仅当管理员开启 show_users 时可用，online 字段受 show_online 独立控制。"""
    with get_conn() as conn:
        features = get_effective_server_features_for_user(user["user_id"], conn=conn)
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
        "force_prevent_screenshot": features["force_prevent_screenshot"],
        "force_prevent_screen_recording": features["force_prevent_screen_recording"],
        "force_screen_security": features["force_screen_security"],
        "users": users,
    }


@app.post("/api/users/presence")
def query_users_presence(
    req: PresenceQueryRequest,
    user: dict = Depends(get_current_user),
) -> dict:
    """查询已知联系人的在线状态（受 show_online 独立控制，即使关闭 show_users 也可查询已知会话联系人）。"""
    if not security.check_and_record_presence_query(user["user_id"]):
        raise HTTPException(status_code=429, detail="查询在线状态过于频繁，请稍后再试")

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

    with get_conn() as conn:
        features = get_server_features(conn)
        if not features["show_online"]:
            return {"show_online": False, "presence": {}}
        if not cleaned:
            return {"show_online": True, "presence": {}}
        known_ids = None if features["show_users"] else get_known_contact_ids(user["user_id"], conn=conn)
        placeholders = ",".join("?" for _ in cleaned)
        rows = conn.execute(
            f"SELECT id, username FROM users WHERE username IN ({placeholders})",
            tuple(cleaned),
        ).fetchall()

    allowed_rows = [
        r
        for r in rows
        if (known_ids is None or int(r["id"]) in known_ids or int(r["id"]) == user["user_id"])
    ]

    online_names = {
        r["username"]
        for r in allowed_rows
        if messaging.manager.is_online(r["id"])
    }
    return {
        "show_online": True,
        "presence": {name: (name in online_names) for name in cleaned},
    }


def _delete_session_and_get_uid_sync(token_hash: str) -> int | None:
    with get_conn() as conn:
        row = conn.execute(
            "SELECT user_id FROM sessions WHERE token_hash = ?",
            (token_hash,),
        ).fetchone()
        conn.execute("DELETE FROM sessions WHERE token_hash = ?", (token_hash,))
    return int(row["user_id"]) if row is not None else None


@app.post("/api/logout")
async def logout(authorization: str | None = Header(default=None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="缺少令牌")
    token_hash = security.hash_token(authorization[len("Bearer "):])
    uid = await asyncio.to_thread(_delete_session_and_get_uid_sync, token_hash)
    if uid is not None:
        await messaging.kick_live_session(uid, token_hash)
    return {"status": "ok"}


# ---------- 公钥包与多一次性预钥池（标准 PQXDH，向下兼容 v1.2.0） ----------

class OneTimePreKeyItem(BaseModel):
    prekey_id: int
    prekey_pub: str


class OneTimeKyberPreKeyItem(BaseModel):
    kyber_prekey_id: int
    kyber_prekey_pub: str
    kyber_prekey_sig: str


class KeyBundleUpload(BaseModel):
    registration_id: int
    device_id: int = 1
    identity_pub: str
    signed_prekey_id: int
    signed_prekey_pub: str
    signed_prekey_sig: str
    prekey_id: int | None = None
    prekey_pub: str | None = None
    kyber_prekey_id: int
    kyber_prekey_pub: str
    kyber_prekey_sig: str
    one_time_prekeys: list[OneTimePreKeyItem] = Field(default_factory=list)
    one_time_kyber_prekeys: list[OneTimeKyberPreKeyItem] = Field(default_factory=list)
    capabilities: dict[str, bool] = Field(default_factory=dict)


def _decode_b64_checked(
    field_name: str,
    raw: str,
    *,
    min_len: int = 16,
    max_len: int = 4096,
) -> bytes:
    if not isinstance(raw, str) or not raw.strip():
        raise HTTPException(status_code=400, detail=f"密钥字段 {field_name} 不能为空")
    try:
        data = base64.b64decode(raw, validate=True)
    except (binascii.Error, ValueError):
        raise HTTPException(status_code=400, detail=f"密钥字段 {field_name} Base64 格式无效")
    if len(data) < min_len or len(data) > max_len:
        raise HTTPException(status_code=400, detail=f"密钥字段 {field_name} 长度超出合法范围")
    return data


def _check_key_id(field_name: str, val: int) -> int:
    if val < 0 or val > 0x7FFFFFFF:
        raise HTTPException(status_code=400, detail=f"密钥 ID {field_name} 超出合法范围")
    return val


@app.post("/api/keys")
def upload_keys(req: KeyBundleUpload, user: dict = Depends(get_current_user)) -> dict:
    if not security.check_and_record_key_upload(user["user_id"]):
        raise HTTPException(status_code=429, detail="上传公钥过于频繁，请稍后再试")
    if len(req.one_time_prekeys) > 128 or len(req.one_time_kyber_prekeys) > 128:
        raise HTTPException(status_code=400, detail="单次上传预钥数量超出上限")

    _check_key_id("registration_id", req.registration_id)
    _check_key_id("device_id", req.device_id)
    if req.device_id <= 0:
        raise HTTPException(status_code=400, detail="device_id 必须为正整数")
    _check_key_id("signed_prekey_id", req.signed_prekey_id)
    _check_key_id("kyber_prekey_id", req.kyber_prekey_id)

    identity_pub = _decode_b64_checked("identity_pub", req.identity_pub, min_len=32, max_len=64)
    signed_pub = _decode_b64_checked("signed_prekey_pub", req.signed_prekey_pub, min_len=32, max_len=64)
    signed_sig = _decode_b64_checked("signed_prekey_sig", req.signed_prekey_sig, min_len=32, max_len=128)
    kyber_pub = _decode_b64_checked("kyber_prekey_pub", req.kyber_prekey_pub, min_len=512, max_len=3072)
    kyber_sig = _decode_b64_checked("kyber_prekey_sig", req.kyber_prekey_sig, min_len=32, max_len=128)

    ec_opks: list[tuple[int, bytes]] = []
    for item in req.one_time_prekeys:
        _check_key_id("one_time_prekeys.prekey_id", item.prekey_id)
        if item.prekey_id <= 0:
            raise HTTPException(status_code=400, detail="一次性预钥 ID 必须为正整数")
        pub = _decode_b64_checked("one_time_prekeys.prekey_pub", item.prekey_pub, min_len=32, max_len=64)
        ec_opks.append((item.prekey_id, pub))

    pq_opks: list[tuple[int, bytes, bytes]] = []
    for item in req.one_time_kyber_prekeys:
        _check_key_id("one_time_kyber_prekeys.kyber_prekey_id", item.kyber_prekey_id)
        if item.kyber_prekey_id <= 0:
            raise HTTPException(status_code=400, detail="一次性 Kyber 预钥 ID 必须为正整数")
        kpub = _decode_b64_checked(
            "one_time_kyber_prekeys.kyber_prekey_pub",
            item.kyber_prekey_pub,
            min_len=512,
            max_len=3072,
        )
        ksig = _decode_b64_checked(
            "one_time_kyber_prekeys.kyber_prekey_sig",
            item.kyber_prekey_sig,
            min_len=32,
            max_len=128,
        )
        pq_opks.append((item.kyber_prekey_id, kpub, ksig))

    if req.prekey_id is not None and req.prekey_pub is not None:
        _check_key_id("prekey_id", req.prekey_id)
        fallback_pid = req.prekey_id
        fallback_pub = _decode_b64_checked("prekey_pub", req.prekey_pub, min_len=32, max_len=64)
    else:
        # 严禁将 ec_opks[0] 回填为 fallback_prekey_id，避免一次性预钥消费后导致兜底握手失败
        fallback_pid = 0
        fallback_pub = b""

    clean_caps = {
        str(k)[:48]: bool(v)
        for k, v in list(req.capabilities.items())[:16]
    }

    counts = upsert_key_bundle_and_opks(
        user_id=user["user_id"],
        registration_id=req.registration_id,
        device_id=req.device_id,
        identity_pub=identity_pub,
        signed_prekey_id=req.signed_prekey_id,
        signed_prekey_pub=signed_pub,
        signed_prekey_sig=signed_sig,
        fallback_prekey_id=fallback_pid,
        fallback_prekey_pub=fallback_pub,
        last_resort_kyber_id=req.kyber_prekey_id,
        last_resort_kyber_pub=kyber_pub,
        last_resort_kyber_sig=kyber_sig,
        one_time_prekeys=ec_opks,
        one_time_kyber_prekeys=pq_opks,
        capabilities=clean_caps,
    )
    return {"status": "ok", **counts}


@app.get("/api/keys-count")
def get_my_keys_count(user: dict = Depends(get_current_user)) -> dict:
    """查询当前登录用户在服务端剩余的一次性预钥数量。"""
    counts = get_prekey_counts(user["user_id"])
    return {
        **counts,
        "ec_prekey_count": counts["opk_remaining"],
        "kyber_prekey_count": counts["kyber_opk_remaining"],
    }


@app.get("/api/keys/{username}/identity")
async def get_keys_identity_only(
    username: str,
    user: dict = Depends(get_current_user),
) -> dict:
    """只读检查目标用户的身份公钥与能力声明，绝不消耗对方的一次性预钥（OPK）。"""
    if not security.check_and_record_identity_check(user["user_id"]):
        raise HTTPException(status_code=429, detail="查询身份公钥过于频繁，请稍后再试")
    info = await asyncio.to_thread(get_user_identity_only, username)
    if info is None:
        raise HTTPException(status_code=404, detail="未找到该用户的公钥包")
    return info


@app.get("/api/keys/{username}")
async def get_keys(
    username: str,
    v: int = Query(default=1),
    user: dict = Depends(get_current_user),
) -> dict:
    if not security.check_and_record_key_fetch(user["user_id"], username):
        raise HTTPException(status_code=429, detail="获取公钥过于频繁，请稍后再试")
    consumed = await asyncio.to_thread(
        consume_user_key_bundle,
        username,
        allow_null_opk=(v >= 2),
    )
    if consumed is None:
        raise HTTPException(status_code=404, detail="未找到该用户的公钥包")

    bundle, target_uid, counts = consumed
    if (
        counts["opk_remaining"] < LOW_PREKEY_THRESHOLD
        or counts["kyber_opk_remaining"] < LOW_PREKEY_THRESHOLD
    ):
        await messaging.notify_prekeys_low(
            target_uid,
            counts["opk_remaining"],
            counts["kyber_opk_remaining"],
        )
    return bundle


# ---------- 加密附件（视频 / 文件密文暂存，非阻塞流式写盘 + 配额控制） ----------

def _validate_attachment_target_sync(
    uploader_id: int,
    *,
    target_username: str | None = None,
    target_group_id: str | None = None,
) -> None:
    """在流式接收 50 MB 附件落盘前预先校验目标用户/群组成员身份，避免无效上传白占磁盘与带宽。"""
    if target_username and target_group_id:
        raise HTTPException(
            status_code=400,
            detail="不能同时指定 X-Attachment-Target-User 与 X-Attachment-Target-Group",
        )
    if not target_username and not target_group_id:
        return
    with get_conn() as conn:
        if target_group_id:
            in_grp = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (target_group_id, uploader_id),
            ).fetchone()
            if in_grp is None:
                raise HTTPException(
                    status_code=403,
                    detail="无权向目标群组上传附件（群组不存在或非群成员）",
                )
        elif target_username:
            u_row = conn.execute(
                "SELECT id FROM users WHERE username = ?",
                (target_username,),
            ).fetchone()
            if u_row is None:
                raise HTTPException(
                    status_code=404,
                    detail="目标接收用户不存在，拒绝上传附件",
                )


def _record_attachment_db_sync(
    att_id: str,
    uploader_id: int,
    total: int,
    *,
    target_username: str | None = None,
    target_group_id: str | None = None,
) -> None:
    if target_username and target_group_id:
        raise HTTPException(
            status_code=400,
            detail="不能同时指定 X-Attachment-Target-User 与 X-Attachment-Target-Group",
        )
    with get_conn() as conn:
        target_uid: int | None = None
        bound_gid: str | None = None
        if target_group_id:
            in_grp = conn.execute(
                "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
                (target_group_id, uploader_id),
            ).fetchone()
            if in_grp is None:
                raise HTTPException(
                    status_code=403,
                    detail="无权向目标群组上传附件（群组不存在或非群成员）",
                )
            bound_gid = target_group_id
        elif target_username:
            u_row = conn.execute(
                "SELECT id FROM users WHERE username = ?",
                (target_username,),
            ).fetchone()
            if u_row is None:
                raise HTTPException(
                    status_code=404,
                    detail="目标接收用户不存在，拒绝上传附件",
                )
            target_uid = int(u_row["id"])
        conn.execute(
            """
            INSERT INTO attachments (id, uploader_id, size, target_user_id, target_group_id)
            VALUES (?, ?, ?, ?, ?)
            """,
            (att_id, uploader_id, total, target_uid, bound_gid),
        )


def _reserve_upload_quota_sync(
    user_id: int,
    reserve_bytes: int,
    *,
    min_bytes: int | None = None,
) -> tuple[bool, int]:
    """原子检查并预占单用户附件暂存配额，防止并发上传 TOCTOU 绕过上限。

    当指定 `min_bytes`（用于无 Content-Length 的流式上传）时，若剩余配额不足 `reserve_bytes`
    但仍 >= `min_bytes`，则弹性预占全部剩余配额并返回实际预占字节数，避免小文件被误拒 413。
    """
    with _quota_lock:
        used = get_user_attachment_usage_bytes(user_id)
        inflight = _inflight_upload_bytes.get(user_id, 0)
        remaining = USER_ATTACHMENT_QUOTA_BYTES - (used + inflight)
        required_min = reserve_bytes if min_bytes is None else min_bytes
        if remaining < required_min:
            return False, 0
        actual = min(reserve_bytes, remaining)
        _inflight_upload_bytes[user_id] = inflight + actual
        return True, actual


def _release_upload_quota(user_id: int, reserve_bytes: int) -> None:
    with _quota_lock:
        cur = _inflight_upload_bytes.get(user_id, 0)
        rem = cur - reserve_bytes
        if rem <= 0:
            _inflight_upload_bytes.pop(user_id, None)
        else:
            _inflight_upload_bytes[user_id] = rem


@app.post("/api/attachments")
async def upload_attachment(
    request: Request,
    user: dict = Depends(get_current_user),
) -> dict:
    """上传客户端已端到端加密的二进制密文，服务端不保存文件名与明文。"""
    raw_cl = request.headers.get("content-length")
    expected_len = 0
    if raw_cl and raw_cl.isdigit():
        expected_len = int(raw_cl)
        if expected_len > MAX_ATTACHMENT_BYTES:
            raise HTTPException(
                status_code=413,
                detail=f"附件过大，上限 {MAX_ATTACHMENT_BYTES // (1024 * 1024)} MB",
            )
    is_chunked = expected_len == 0
    initial_reserve = (
        expected_len
        if expected_len > 0
        else min(_CHUNKED_QUOTA_STEP_BYTES, MAX_ATTACHMENT_BYTES)
    )
    raw_target_username = (request.headers.get("x-attachment-target-user") or "").strip()
    raw_target_group_id = (request.headers.get("x-attachment-target-group") or "").strip()
    if len(raw_target_username) > 64 or len(raw_target_group_id) > 64:
        raise HTTPException(status_code=400, detail="附件目标标识过长（上限 64 字符）")
    target_username = raw_target_username or None
    target_group_id = raw_target_group_id or None

    # 独立的高阈值前置限流：在查库校验目标用户之前拦截高速用户名枚举与线程池刷屏
    if not security.check_and_record_attachment_upload_attempt(user["user_id"]):
        raise HTTPException(status_code=429, detail="附件上传请求过于频繁，请稍后再试")

    # 先校验体积与目标作用域再计入严格上传频控和预占配额，避免少量非法参数误扣上传配额
    await asyncio.to_thread(
        _validate_attachment_target_sync,
        user["user_id"],
        target_username=target_username,
        target_group_id=target_group_id,
    )

    if not security.check_and_record_attachment_upload(user["user_id"]):
        raise HTTPException(status_code=429, detail="上传附件过于频繁，请稍后再试")

    ok, reserved_bytes = await asyncio.to_thread(
        _reserve_upload_quota_sync,
        user["user_id"],
        initial_reserve,
        min_bytes=1 if is_chunked else initial_reserve,
    )
    if not ok:
        raise HTTPException(
            status_code=413,
            detail=f"您的加密附件暂存空间已达上限（{_QUOTA_MB} MB），请稍后再试",
        )

    att_id = uuid.uuid4().hex
    tmp_target = ATTACHMENTS_DIR / f"{att_id}.tmp"
    final_target = ATTACHMENTS_DIR / f"{att_id}.bin"
    total = 0
    buf = bytearray()
    flush_threshold = 512 * 1024  # 512 KB 聚合下放工作线程写盘
    f = None
    committed = False

    try:
        await asyncio.to_thread(ATTACHMENTS_DIR.mkdir, parents=True, exist_ok=True)
        f = await asyncio.to_thread(tmp_target.open, "wb")
        async for chunk in request.stream():
            if not chunk:
                continue
            total += len(chunk)
            if total > MAX_ATTACHMENT_BYTES:
                raise HTTPException(
                    status_code=413,
                    detail=f"附件过大，上限 {MAX_ATTACHMENT_BYTES // (1024 * 1024)} MB",
                )
            if total > reserved_bytes:
                if not is_chunked:
                    raise HTTPException(
                        status_code=413,
                        detail="上传字节数超出声明大小",
                    )
                needed = total - reserved_bytes
                step = min(
                    max(_CHUNKED_QUOTA_STEP_BYTES, needed),
                    MAX_ATTACHMENT_BYTES - reserved_bytes,
                )
                ok_more, added = await asyncio.to_thread(
                    _reserve_upload_quota_sync,
                    user["user_id"],
                    step,
                    min_bytes=needed,
                )
                if not ok_more:
                    raise HTTPException(
                        status_code=413,
                        detail=f"您的加密附件暂存空间已达上限（{_QUOTA_MB} MB），请稍后再试",
                    )
                reserved_bytes += added
            buf.extend(chunk)
            if len(buf) >= flush_threshold:
                to_write = bytes(buf)
                buf.clear()
                await asyncio.to_thread(f.write, to_write)
        if buf:
            await asyncio.to_thread(f.write, bytes(buf))
            buf.clear()
        await asyncio.to_thread(f.close)
        f = None

        if total == 0:
            raise HTTPException(status_code=400, detail="附件为空")

        await asyncio.to_thread(os.replace, tmp_target, final_target)
        await asyncio.to_thread(
            _record_attachment_db_sync,
            att_id,
            user["user_id"],
            total,
            target_username=target_username,
            target_group_id=target_group_id,
        )
        committed = True
        return {"id": att_id, "size": total}
    except HTTPException:
        raise
    except asyncio.CancelledError:
        raise
    except Exception:
        raise HTTPException(status_code=500, detail="上传附件失败")
    finally:
        if f is not None:
            try:
                f.close()
            except Exception:
                pass
        if not committed:
            for p in (tmp_target, final_target):
                try:
                    p.unlink(missing_ok=True)
                except OSError:
                    pass
        _release_upload_quota(user["user_id"], reserved_bytes)


@app.get("/api/attachments/{attachment_id}")
def download_attachment(
    attachment_id: str,
    request: Request,
    user: dict = Depends(get_current_user),
):
    client_ip = _extract_client_ip(request)
    if not security.check_and_record_attachment_download(user["user_id"], client_ip):
        raise HTTPException(status_code=429, detail="下载附件过于频繁，请稍后再试")
    if not _SAFE_ID_RE.match(attachment_id):
        raise HTTPException(status_code=400, detail="无效的附件 ID")
    exists, allowed = can_user_access_attachment(user["user_id"], attachment_id)
    target = ATTACHMENTS_DIR / f"{attachment_id}.bin"
    if not exists:
        raise HTTPException(status_code=404, detail="附件不存在或已过期")
    if not allowed:
        raise HTTPException(status_code=403, detail="无权访问该附件")
    try:
        fh = target.open("rb")
    except (FileNotFoundError, IsADirectoryError):
        raise HTTPException(status_code=404, detail="附件不存在或已过期")
    try:
        file_size = os.fstat(fh.fileno()).st_size
    except OSError:
        fh.close()
        raise HTTPException(status_code=404, detail="附件不存在或已过期")

    def _stream_attachment():
        try:
            while True:
                chunk = fh.read(64 * 1024)
                if not chunk:
                    break
                yield chunk
        finally:
            fh.close()

    return StreamingResponse(
        _stream_attachment(),
        media_type="application/octet-stream",
        background=BackgroundTask(fh.close),
        headers={
            "Accept-Ranges": "none",
            "Content-Length": str(file_size),
            "X-Content-Type-Options": "nosniff",
            "Content-Disposition": f'attachment; filename="{attachment_id}.bin"',
        },
    )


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


def _create_group_sync(creator_id: int, creator_name: str, name: str, raw_members: list[str]) -> tuple[dict, list[int]]:
    requested = {m.strip() for m in raw_members if isinstance(m, str) and m.strip()}
    requested.add(creator_name)
    if len(requested) < 2:
        raise HTTPException(status_code=400, detail="群组至少需要 2 名成员")
    if len(requested) > MAX_GROUP_MEMBERS:
        raise HTTPException(
            status_code=400,
            detail=f"群组成员数量不能超过 {MAX_GROUP_MEMBERS} 人",
        )

    with get_conn() as conn:
        features = get_server_features(conn)
        placeholders = ",".join("?" for _ in requested)
        rows = conn.execute(
            f"SELECT id, username FROM users WHERE username IN ({placeholders})",
            tuple(requested),
        ).fetchall()
        found = {r["username"]: int(r["id"]) for r in rows}
        missing = sorted(requested - found.keys())
        if missing:
            detail = (
                f"以下用户不存在: {', '.join(missing)}"
                if features["show_users"]
                else "部分成员无法加入群组，请核对用户名"
            )
            raise HTTPException(status_code=404, detail=detail)

        group_id = uuid.uuid4().hex
        conn.execute(
            "INSERT INTO groups (id, name, created_by) VALUES (?, ?, ?)",
            (group_id, name, creator_id),
        )
        for uid in found.values():
            conn.execute(
                "INSERT OR IGNORE INTO group_members (group_id, user_id) VALUES (?, ?)",
                (group_id, uid),
            )
        result = _serialize_group(conn, group_id)
        notify_ids = [uid for uid in found.values() if uid != creator_id]
        return result, notify_ids


@app.post("/api/groups")
async def create_group(
    req: CreateGroupRequest,
    user: dict = Depends(get_current_user),
) -> dict:
    name = req.name.strip()
    if not name or len(name) > 64:
        raise HTTPException(status_code=400, detail="群名称长度需在 1~64 字符之间")
    other_members = {
        m.strip()
        for m in req.members
        if isinstance(m, str) and m.strip() and m.strip() != user["username"]
    }
    if not other_members:
        raise HTTPException(status_code=400, detail="群组至少需要 2 名成员")
    if len(other_members) + 1 > MAX_GROUP_MEMBERS:
        raise HTTPException(
            status_code=400,
            detail=f"群组成员数量不能超过 {MAX_GROUP_MEMBERS} 人",
        )
    features = await asyncio.to_thread(get_server_features)
    # M-5/M-2: show_users=false 时按真实去重候选成员数全额计费，杜绝截断导致批量探测用户名绕过配额
    write_cost = 1 if features["show_users"] else len(other_members)
    if not security.check_and_record_group_write(user["user_id"], cost=write_cost):
        raise HTTPException(status_code=429, detail="群组操作过于频繁，请稍后再试")
    result, notify_ids = await asyncio.to_thread(
        _create_group_sync,
        user["user_id"],
        user["username"],
        name,
        req.members,
    )
    if notify_ids:
        await messaging.notify_group_updated(result["id"], notify_ids)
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


def _add_group_member_sync(actor_id: int, group_id: str, target_name: str) -> tuple[dict, list[int], bool]:
    with get_conn(immediate=True) as conn:
        features = get_server_features(conn)
        g_row = conn.execute(
            "SELECT created_by FROM groups WHERE id = ?",
            (group_id,),
        ).fetchone()
        is_member = conn.execute(
            "SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?",
            (group_id, actor_id),
        ).fetchone()
        if g_row is None or is_member is None:
            raise HTTPException(status_code=403, detail="非群成员无法邀请")
        if int(g_row["created_by"]) != actor_id:
            raise HTTPException(status_code=403, detail="仅群主可以邀请新成员")
        cur_count = conn.execute(
            "SELECT COUNT(*) FROM group_members WHERE group_id = ?",
            (group_id,),
        ).fetchone()[0]
        if cur_count >= MAX_GROUP_MEMBERS:
            raise HTTPException(
                status_code=400,
                detail=f"群组成员数量已达上限（{MAX_GROUP_MEMBERS} 人）",
            )
        target = conn.execute(
            "SELECT id FROM users WHERE username = ?",
            (target_name,),
        ).fetchone()
        if target is None:
            detail = (
                f"用户 {target_name} 不存在"
                if features["show_users"]
                else "无法添加该成员，请核对用户名"
            )
            raise HTTPException(status_code=404, detail=detail)
        cur = conn.execute(
            "INSERT OR IGNORE INTO group_members (group_id, user_id) VALUES (?, ?)",
            (group_id, target["id"]),
        )
        added = cur.rowcount > 0
        member_ids = [
            int(r["user_id"])
            for r in conn.execute(
                "SELECT user_id FROM group_members WHERE group_id = ?",
                (group_id,),
            ).fetchall()
        ]
        result = _serialize_group(conn, group_id)
        return result, member_ids, added


@app.post("/api/groups/{group_id}/members")
async def add_group_member(
    group_id: str,
    req: AddMemberRequest,
    user: dict = Depends(get_current_user),
) -> dict:
    if not security.check_and_record_group_write(user["user_id"]):
        raise HTTPException(status_code=429, detail="群组操作过于频繁，请稍后再试")
    target_name = req.username.strip()
    if not target_name:
        raise HTTPException(status_code=400, detail="用户名不能为空")
    result, member_ids, added = await asyncio.to_thread(
        _add_group_member_sync, user["user_id"], group_id, target_name
    )
    if added:
        await messaging.notify_group_updated(group_id, member_ids)
    return result


def _leave_group_sync(user_id: int, group_id: str) -> list[int]:
    removed_att_ids: list[str] = []
    with get_conn(immediate=True) as conn:
        conn.execute(
            "DELETE FROM group_members WHERE group_id = ? AND user_id = ?",
            (group_id, user_id),
        )
        conn.execute(
            "DELETE FROM pending_messages WHERE to_user_id = ? AND group_id = ?",
            (user_id, group_id),
        )
        remain_ids = [
            int(r["user_id"])
            for r in conn.execute(
                """
                SELECT user_id FROM group_members
                WHERE group_id = ?
                ORDER BY joined_at ASC, user_id ASC
                """,
                (group_id,),
            ).fetchall()
        ]
        if not remain_ids:
            removed_att_ids = [
                r["id"]
                for r in conn.execute(
                    "SELECT id FROM attachments WHERE target_group_id = ?",
                    (group_id,),
                ).fetchall()
            ]
            conn.execute("DELETE FROM attachments WHERE target_group_id = ?", (group_id,))
            conn.execute("DELETE FROM pending_messages WHERE group_id = ?", (group_id,))
            conn.execute("DELETE FROM groups WHERE id = ?", (group_id,))
        else:
            conn.execute(
                "UPDATE groups SET created_by = ? WHERE id = ? AND created_by = ?",
                (remain_ids[0], group_id, user_id),
            )
    for att_id in removed_att_ids:
        try:
            (ATTACHMENTS_DIR / f"{att_id}.bin").unlink(missing_ok=True)
        except OSError:
            pass
    return remain_ids


@app.delete("/api/groups/{group_id}/members/me")
async def leave_group(group_id: str, user: dict = Depends(get_current_user)) -> dict:
    remain_ids = await asyncio.to_thread(
        _leave_group_sync, user["user_id"], group_id
    )
    if remain_ids:
        await messaging.notify_group_updated(group_id, remain_ids)
    return {"status": "ok"}


def _clear_conversations_sync(user_id: int) -> tuple[dict[str, list[int]], int, int]:
    notify_map: dict[str, list[int]] = {}
    removed_att_ids: list[str] = []
    with get_conn(immediate=True) as conn:
        gids = [
            r["group_id"]
            for r in conn.execute(
                "SELECT group_id FROM group_members WHERE user_id = ?",
                (user_id,),
            ).fetchall()
        ]
        conn.execute(
            "DELETE FROM group_members WHERE user_id = ?",
            (user_id,),
        )
        for gid in gids:
            remain_ids = [
                int(r["user_id"])
                for r in conn.execute(
                    """
                    SELECT user_id FROM group_members
                    WHERE group_id = ?
                    ORDER BY joined_at ASC, user_id ASC
                    """,
                    (gid,),
                ).fetchall()
            ]
            if not remain_ids:
                removed_att_ids.extend(
                    r["id"]
                    for r in conn.execute(
                        "SELECT id FROM attachments WHERE target_group_id = ?",
                        (gid,),
                    ).fetchall()
                )
                conn.execute("DELETE FROM attachments WHERE target_group_id = ?", (gid,))
                conn.execute("DELETE FROM pending_messages WHERE group_id = ?", (gid,))
                conn.execute("DELETE FROM groups WHERE id = ?", (gid,))
            else:
                conn.execute(
                    "UPDATE groups SET created_by = ? WHERE id = ? AND created_by = ?",
                    (remain_ids[0], gid, user_id),
                )
                notify_map[gid] = remain_ids

        conn.execute(
            "DELETE FROM user_contacts WHERE user_a = ? OR user_b = ?",
            (user_id, user_id),
        )
        conn.execute(
            "DELETE FROM user_message_edges WHERE sender_id = ? OR recipient_id = ?",
            (user_id, user_id),
        )
        cur = conn.execute(
            "DELETE FROM pending_messages WHERE to_user_id = ?",
            (user_id,),
        )
        cleared_pending = cur.rowcount
    for att_id in removed_att_ids:
        try:
            (ATTACHMENTS_DIR / f"{att_id}.bin").unlink(missing_ok=True)
        except OSError:
            pass
    return notify_map, len(gids), cleared_pending


@app.delete("/api/me/conversations")
async def clear_my_conversations(user: dict = Depends(get_current_user)) -> dict:
    """清除聊天记录时调用：退出所有已加入群聊并清空该用户服务端未投递密文队列。"""
    notify_map, total_left_groups, cleared_pending = await asyncio.to_thread(
        _clear_conversations_sync, user["user_id"]
    )
    for gid, member_ids in notify_map.items():
        await messaging.notify_group_updated(gid, member_ids)

    return {
        "status": "ok",
        "left_groups": total_left_groups,
        "cleared_pending": cleared_pending,
    }


# ---------- WebSocket（彻底移除 ?token= 查询参数，仅允许 Header 或首帧鉴权） ----------

_WS_AUTH_TIMEOUT_SECONDS = 5.0
_WS_MAX_AUTH_FRAME_BYTES = 4096


@app.websocket("/ws")
async def ws_endpoint(websocket: WebSocket):
    # 严禁通过 URL 查询参数传递令牌，防止令牌落入 Nginx / CDN 访问日志
    if websocket.query_params.get("token"):
        await websocket.accept()
        await websocket.close(code=4401)
        return

    peer = websocket.client.host if websocket.client else "unknown"
    client_ip = _extract_client_ip_from_headers(peer, websocket.headers)
    if security.is_ws_auth_rate_limited(client_ip):
        await websocket.accept()
        await websocket.close(code=4429)
        return

    token = ""
    auth_header = websocket.headers.get("authorization", "")
    if auth_header.startswith("Bearer "):
        token = auth_header[len("Bearer "):]
    client_caps = _parse_client_caps(websocket.headers)

    accepted = False
    if not token:
        if not security.acquire_unauth_ws(client_ip):
            await websocket.accept()
            await websocket.close(code=4429)
            return
        try:
            # 首帧鉴权：连接建立后 5 秒内必须发送 {"type": "auth", "token": "..."}，且长度 <= 4KB
            await websocket.accept()
            accepted = True
            try:
                raw = await asyncio.wait_for(
                    websocket.receive_text(),
                    timeout=_WS_AUTH_TIMEOUT_SECONDS,
                )
                if len(raw.encode("utf-8")) > _WS_MAX_AUTH_FRAME_BYTES:
                    security.record_ws_auth_failure(client_ip)
                    await websocket.close(code=4401)
                    return
                data = json.loads(raw)
            except Exception:
                security.record_ws_auth_failure(client_ip)
                await websocket.close(code=4401)
                return
            if not isinstance(data, dict) or data.get("type") != "auth":
                security.record_ws_auth_failure(client_ip)
                await websocket.close(code=4401)
                return
            token = str(data.get("token") or "")
            client_caps |= _parse_client_caps({}, data.get("client_caps"))
        finally:
            security.release_unauth_ws(client_ip)

    user = await asyncio.to_thread(_validate_token, token)
    if user is None:
        security.record_ws_auth_failure(client_ip)
        if not accepted:
            await websocket.accept()
        await websocket.close(code=4401)
        return

    eff = await asyncio.to_thread(
        get_effective_server_features_for_user, user["user_id"]
    )
    if (
        eff["force_prevent_screenshot"] or eff["force_prevent_screen_recording"]
    ) and not messaging.REQUIRED_SCREEN_SECURITY_CAPS.issubset(client_caps):
        if not accepted:
            await websocket.accept()
        try:
            await websocket.send_text(
                json.dumps(
                    {
                        "type": "error",
                        "code": "upgrade_required",
                        "detail": messaging.UPGRADE_REQUIRED_DETAIL,
                    }
                )
            )
        except Exception:
            pass
        await websocket.close(code=messaging.WS_CLOSE_UPGRADE_REQUIRED)
        return

    await messaging.handle_ws(
        websocket,
        user["user_id"],
        user["username"],
        already_accepted=accepted,
        token_hash=user["token_hash"],
        client_caps=client_caps,
    )
