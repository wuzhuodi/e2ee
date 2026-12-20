"""FastAPI 应用：登录、令牌验证、公钥包、WebSocket 消息通道。"""
import asyncio
import base64
import json
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone

from fastapi import Depends, FastAPI, Header, HTTPException, Query, WebSocket
from pydantic import BaseModel

from . import messaging, security
from .db import cleanup_pending_messages, get_conn, init_db

SESSION_DAYS = 30

# 过期会话与未投递密文的清理间隔（秒）。
_CLEANUP_INTERVAL_SECONDS = 60 * 60  # 每小时


async def _cleanup_loop() -> None:
    """后台周期任务：清理过期会话令牌与超期未投递密文。"""
    while True:
        await asyncio.sleep(_CLEANUP_INTERVAL_SECONDS)
        try:
            with get_conn() as conn:
                conn.execute(
                    "DELETE FROM sessions WHERE expires_at < ?",
                    (datetime.now(timezone.utc).isoformat(),),
                )
            removed = cleanup_pending_messages()
            if removed:
                import logging

                logging.getLogger("uvicorn").info(
                    "cleaned %d expired pending messages", removed
                )
        except Exception:
            # 清理失败不影响主流程
            import logging

            logging.getLogger("uvicorn").exception("cleanup loop error")


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    task = asyncio.create_task(_cleanup_loop())
    yield
    task.cancel()
    try:
        await task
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
