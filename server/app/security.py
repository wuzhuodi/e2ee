"""密码哈希、会话令牌、防枚举恒定耗时校验、双维登录限流与附件频率限制。"""
import hashlib
import secrets
import threading
import time
from collections import deque

from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError

# Argon2id 哈希器（argon2-cffi 默认即为 Argon2id）。
_hasher = PasswordHasher()

# 进程启动预计算的占位 Argon2id 哈希：当登录用户名不存在时执行一次同成本校验，消除时序枚举侧信道。
_DUMMY_PASSWORD_HASH = _hasher.hash("e2ee-timing-guard-placeholder-secret")


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password_hash: str, password: str) -> bool:
    try:
        return _hasher.verify(password_hash, password)
    except VerifyMismatchError:
        return False
    except Exception:
        # 任何异常都按验证失败处理，避免泄露具体错误。
        return False


def verify_dummy_password(password: str) -> None:
    """对不存在的账号执行一次同开销的 Argon2id 计算，防止通过响应时间差枚举用户名。"""
    try:
        _hasher.verify(_DUMMY_PASSWORD_HASH, password)
    except Exception:
        pass


def generate_token() -> str:
    """随机 32 字节 -> 64 位十六进制字符串。"""
    return secrets.token_hex(32)


def hash_token(token: str) -> str:
    """令牌只存哈希，数据库泄露也无法冒用。"""
    return hashlib.sha256(token.encode()).hexdigest()


# ---- 登录限流：单 IP 限流 + (IP, 用户名) 组合限流，带自动过期回收 ----
MAX_ATTEMPTS = 5          # 同一 (IP, username) 每分钟最多 5 次失败
MAX_IP_ATTEMPTS = 20      # 同一 IP 每分钟最多 20 次失败（防随机用户名爆破）
WINDOW_SECONDS = 60

MAX_ATTACHMENT_UPLOADS = 20
ATTACHMENT_WINDOW_SECONDS = 600  # 单用户每 10 分钟最多上传 20 个加密附件

_lock = threading.Lock()
_user_attempts: dict[tuple[str, str], deque[float]] = {}
_ip_attempts: dict[str, deque[float]] = {}
_attachment_uploads: dict[int, deque[float]] = {}
_last_gc_time: float = 0.0


def _prune_deque(q: deque[float], now: float, window: float) -> None:
    while q and now - q[0] > window:
        q.popleft()


def _gc_if_needed(now: float) -> None:
    global _last_gc_time
    total_keys = len(_user_attempts) + len(_ip_attempts) + len(_attachment_uploads)
    if now - _last_gc_time < WINDOW_SECONDS and total_keys < 512:
        return
    _last_gc_time = now
    for k in list(_user_attempts.keys()):
        q = _user_attempts[k]
        _prune_deque(q, now, WINDOW_SECONDS)
        if not q:
            _user_attempts.pop(k, None)
    for k in list(_ip_attempts.keys()):
        q = _ip_attempts[k]
        _prune_deque(q, now, WINDOW_SECONDS)
        if not q:
            _ip_attempts.pop(k, None)
    for k in list(_attachment_uploads.keys()):
        q = _attachment_uploads[k]
        _prune_deque(q, now, ATTACHMENT_WINDOW_SECONDS)
        if not q:
            _attachment_uploads.pop(k, None)


def is_rate_limited(username: str, client_ip: str = "local") -> bool:
    now = time.monotonic()
    ip_key = client_ip or "local"
    pair_key = (ip_key, username)
    with _lock:
        _gc_if_needed(now)
        ip_q = _ip_attempts.get(ip_key)
        if ip_q is not None:
            _prune_deque(ip_q, now, WINDOW_SECONDS)
            if len(ip_q) >= MAX_IP_ATTEMPTS:
                return True
        pair_q = _user_attempts.get(pair_key)
        if pair_q is not None:
            _prune_deque(pair_q, now, WINDOW_SECONDS)
            if len(pair_q) >= MAX_ATTEMPTS:
                return True
        return False


def record_failure(username: str, client_ip: str = "local") -> None:
    now = time.monotonic()
    ip_key = client_ip or "local"
    pair_key = (ip_key, username)
    with _lock:
        _gc_if_needed(now)
        ip_q = _ip_attempts.setdefault(ip_key, deque())
        _prune_deque(ip_q, now, WINDOW_SECONDS)
        ip_q.append(now)

        pair_q = _user_attempts.setdefault(pair_key, deque())
        _prune_deque(pair_q, now, WINDOW_SECONDS)
        pair_q.append(now)


def reset_attempts(username: str, client_ip: str = "local") -> None:
    ip_key = client_ip or "local"
    with _lock:
        _user_attempts.pop((ip_key, username), None)


def check_and_record_attachment_upload(user_id: int) -> bool:
    """检查并记录一次附件上传；未超限返回 True，超限返回 False。"""
    now = time.monotonic()
    with _lock:
        _gc_if_needed(now)
        q = _attachment_uploads.setdefault(user_id, deque())
        _prune_deque(q, now, ATTACHMENT_WINDOW_SECONDS)
        if len(q) >= MAX_ATTACHMENT_UPLOADS:
            return False
        q.append(now)
        return True


def reset_all_rate_limits() -> None:
    """清空全部内存限流状态（供自动化测试使用）。"""
    global _last_gc_time
    with _lock:
        _user_attempts.clear()
        _ip_attempts.clear()
        _attachment_uploads.clear()
        _last_gc_time = 0.0
