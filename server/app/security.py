"""密码哈希、会话令牌、防枚举恒定耗时校验、多维登录限流、预钥/附件/WS 频控。"""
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


# ---- 登录限流：单 IP + (IP, username) + 归一化 username 全局限流 ----
MAX_ATTEMPTS = 5               # 同一 (IP, username) 每分钟最多 5 次失败
MAX_IP_ATTEMPTS = 20           # 同一 IP 每分钟最多 20 次失败（防随机用户名爆破）
MAX_GLOBAL_USER_ATTEMPTS = 15  # 同一账号跨所有 IP 每分钟最多 15 次失败（防分布式撞库）
WINDOW_SECONDS = 60

# ---- 预钥拉取限流（防 OPK 池耗尽攻击） ----
MAX_KEY_FETCH_PER_PAIR = 10    # 同一请求方对同一目标每 5 分钟最多消费 10 次预钥包
MAX_KEY_FETCH_GLOBAL = 60      # 同一请求方对全服每 5 分钟最多消费 60 次预钥包
KEY_FETCH_WINDOW_SECONDS = 300

# ---- 附件上传与下载限流 ----
MAX_ATTACHMENT_UPLOADS = 20
ATTACHMENT_WINDOW_SECONDS = 600  # 单用户每 10 分钟最多上传 20 个加密附件
MAX_ATTACHMENT_UPLOAD_ATTEMPTS = 30
ATTACHMENT_ATTEMPT_WINDOW_SECONDS = 300  # 单用户每 5 分钟最多发起 30 次附件目标校验/上传尝试（防关闭 show_users 时枚举用户名）
MAX_ATTACHMENT_DOWNLOADS = 120
ATTACHMENT_DOWNLOAD_WINDOW_SECONDS = 300  # 单用户/IP 每 5 分钟最多下载 120 次

# ---- 只读身份查询与在线状态查询限流 ----
MAX_IDENTITY_CHECKS = 120
IDENTITY_CHECK_WINDOW_SECONDS = 300
MAX_PRESENCE_QUERIES = 120
PRESENCE_QUERY_WINDOW_SECONDS = 300

# ---- 公钥包上传、群组写操作与 WebSocket 帧限流 ----
MAX_KEY_UPLOADS = 30
KEY_UPLOAD_WINDOW_SECONDS = 300
MAX_GROUP_WRITES = 40
GROUP_WRITE_WINDOW_SECONDS = 300
WS_EVENT_LIMITS: dict[str, tuple[int, float]] = {
    "message": (180, 60.0),
    "ack": (120, 60.0),
    "sync_pending": (20, 60.0),
    "ping": (90, 60.0),
    "watch_presence": (30, 60.0),
}
_MIN_GC_INTERVAL_SECONDS = 5.0
_MAX_KEYS_PER_RATE_MAP = 4096

# ---- WebSocket 未认证连接与认证失败限流 ----
MAX_UNAUTH_WS_PER_IP = 10
MAX_WS_AUTH_FAILS_PER_IP = 20
WS_AUTH_WINDOW_SECONDS = 60

_lock = threading.Lock()
_user_attempts: dict[tuple[str, str], deque[float]] = {}
_ip_attempts: dict[str, deque[float]] = {}
_global_user_attempts: dict[str, deque[float]] = {}
_attachment_uploads: dict[int, deque[float]] = {}
_attachment_upload_attempts: dict[int, deque[float]] = {}
_attachment_downloads_user: dict[int, deque[float]] = {}
_attachment_downloads_ip: dict[str, deque[float]] = {}
_key_fetch_pair: dict[tuple[int, str], deque[float]] = {}
_key_fetch_user: dict[int, deque[float]] = {}
_key_uploads: dict[int, deque[float]] = {}
_group_writes: dict[int, deque[float]] = {}
_ws_events: dict[tuple[int, str], deque[float]] = {}
_identity_checks: dict[int, deque[float]] = {}
_presence_queries: dict[int, deque[float]] = {}
_ws_auth_fails: dict[str, deque[float]] = {}
_ws_unauth_conns: dict[str, int] = {}
_last_gc_time: float = 0.0


def _prune_deque(q: deque[float], now: float, window: float) -> None:
    while q and now - q[0] > window:
        q.popleft()


def _prune_map(m: dict, now: float, window: float) -> None:
    for k in list(m.keys()):
        q = m[k]
        _prune_deque(q, now, window)
        if not q:
            m.pop(k, None)
    if len(m) > _MAX_KEYS_PER_RATE_MAP:
        overflow = len(m) - _MAX_KEYS_PER_RATE_MAP
        oldest = sorted(
            m.keys(),
            key=lambda key: m[key][-1] if m[key] else 0.0,
        )[:overflow]
        for k in oldest:
            m.pop(k, None)


def _gc_if_needed(now: float) -> None:
    global _last_gc_time
    # 无论键数多少均保留最短 5 秒冷却间隔，防止键数 >= 512 后每次请求触发全表 O(N) 扫描引发锁竞争
    if now - _last_gc_time < _MIN_GC_INTERVAL_SECONDS:
        return
    total_keys = (
        len(_user_attempts)
        + len(_ip_attempts)
        + len(_global_user_attempts)
        + len(_attachment_uploads)
        + len(_attachment_upload_attempts)
        + len(_attachment_downloads_user)
        + len(_attachment_downloads_ip)
        + len(_key_fetch_pair)
        + len(_key_fetch_user)
        + len(_key_uploads)
        + len(_group_writes)
        + len(_ws_events)
        + len(_identity_checks)
        + len(_presence_queries)
        + len(_ws_auth_fails)
    )
    if now - _last_gc_time < WINDOW_SECONDS and total_keys < 512:
        return
    _last_gc_time = now
    _prune_map(_user_attempts, now, WINDOW_SECONDS)
    _prune_map(_ip_attempts, now, WINDOW_SECONDS)
    _prune_map(_global_user_attempts, now, WINDOW_SECONDS)
    _prune_map(_attachment_uploads, now, ATTACHMENT_WINDOW_SECONDS)
    _prune_map(_attachment_upload_attempts, now, ATTACHMENT_ATTEMPT_WINDOW_SECONDS)
    _prune_map(_attachment_downloads_user, now, ATTACHMENT_DOWNLOAD_WINDOW_SECONDS)
    _prune_map(_attachment_downloads_ip, now, ATTACHMENT_DOWNLOAD_WINDOW_SECONDS)
    _prune_map(_key_fetch_pair, now, KEY_FETCH_WINDOW_SECONDS)
    _prune_map(_key_fetch_user, now, KEY_FETCH_WINDOW_SECONDS)
    _prune_map(_key_uploads, now, KEY_UPLOAD_WINDOW_SECONDS)
    _prune_map(_group_writes, now, GROUP_WRITE_WINDOW_SECONDS)
    ws_event_max_window = max(w for _, w in WS_EVENT_LIMITS.values())
    _prune_map(_ws_events, now, ws_event_max_window)
    _prune_map(_identity_checks, now, IDENTITY_CHECK_WINDOW_SECONDS)
    _prune_map(_presence_queries, now, PRESENCE_QUERY_WINDOW_SECONDS)
    _prune_map(_ws_auth_fails, now, WS_AUTH_WINDOW_SECONDS)


def _norm_user(username: str) -> str:
    return (username or "").strip().lower()


def is_rate_limited(username: str, client_ip: str = "local") -> bool:
    now = time.monotonic()
    ip_key = client_ip or "local"
    norm_u = _norm_user(username)
    pair_key = (ip_key, norm_u)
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
        if norm_u:
            global_q = _global_user_attempts.get(norm_u)
            if global_q is not None:
                _prune_deque(global_q, now, WINDOW_SECONDS)
                if len(global_q) >= MAX_GLOBAL_USER_ATTEMPTS:
                    return True
        return False


def record_failure(username: str, client_ip: str = "local") -> None:
    now = time.monotonic()
    ip_key = client_ip or "local"
    norm_u = _norm_user(username)
    pair_key = (ip_key, norm_u)
    with _lock:
        _gc_if_needed(now)
        ip_q = _ip_attempts.setdefault(ip_key, deque())
        _prune_deque(ip_q, now, WINDOW_SECONDS)
        ip_q.append(now)

        pair_q = _user_attempts.setdefault(pair_key, deque())
        _prune_deque(pair_q, now, WINDOW_SECONDS)
        pair_q.append(now)

        if norm_u:
            global_q = _global_user_attempts.setdefault(norm_u, deque())
            _prune_deque(global_q, now, WINDOW_SECONDS)
            global_q.append(now)


def reset_attempts(username: str, client_ip: str = "local") -> None:
    ip_key = client_ip or "local"
    norm_u = _norm_user(username)
    with _lock:
        _user_attempts.pop((ip_key, norm_u), None)


def check_and_record_key_fetch(requester_id: int, target_username: str) -> bool:
    """检查并记录一次消费型公钥包拉取；未超限返回 True，超限返回 False。"""
    now = time.monotonic()
    norm_target = _norm_user(target_username)
    pair_key = (requester_id, norm_target)
    with _lock:
        _gc_if_needed(now)
        u_q = _key_fetch_user.setdefault(requester_id, deque())
        _prune_deque(u_q, now, KEY_FETCH_WINDOW_SECONDS)
        if len(u_q) >= MAX_KEY_FETCH_GLOBAL:
            return False

        p_q = _key_fetch_pair.setdefault(pair_key, deque())
        _prune_deque(p_q, now, KEY_FETCH_WINDOW_SECONDS)
        if len(p_q) >= MAX_KEY_FETCH_PER_PAIR:
            return False

        u_q.append(now)
        p_q.append(now)
        return True


def check_and_record_attachment_upload_attempt(user_id: int) -> bool:
    """附件上传前置防枚举限流（在校验目标用户/群组前执行，阻断高速用户名探测）。"""
    now = time.monotonic()
    with _lock:
        _gc_if_needed(now)
        q = _attachment_upload_attempts.setdefault(user_id, deque())
        _prune_deque(q, now, ATTACHMENT_ATTEMPT_WINDOW_SECONDS)
        if len(q) >= MAX_ATTACHMENT_UPLOAD_ATTEMPTS:
            return False
        q.append(now)
        return True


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


def check_and_record_attachment_download(user_id: int, client_ip: str = "local") -> bool:
    """检查并记录一次附件下载；未超限返回 True，超限返回 False。"""
    now = time.monotonic()
    ip_key = client_ip or "local"
    with _lock:
        _gc_if_needed(now)
        u_q = _attachment_downloads_user.setdefault(user_id, deque())
        _prune_deque(u_q, now, ATTACHMENT_DOWNLOAD_WINDOW_SECONDS)
        if len(u_q) >= MAX_ATTACHMENT_DOWNLOADS:
            return False

        ip_q = _attachment_downloads_ip.setdefault(ip_key, deque())
        _prune_deque(ip_q, now, ATTACHMENT_DOWNLOAD_WINDOW_SECONDS)
        if len(ip_q) >= MAX_ATTACHMENT_DOWNLOADS:
            return False

        u_q.append(now)
        ip_q.append(now)
        return True


def is_ws_auth_rate_limited(client_ip: str = "local") -> bool:
    now = time.monotonic()
    ip_key = client_ip or "local"
    with _lock:
        _gc_if_needed(now)
        q = _ws_auth_fails.get(ip_key)
        if q is None:
            return False
        _prune_deque(q, now, WS_AUTH_WINDOW_SECONDS)
        return len(q) >= MAX_WS_AUTH_FAILS_PER_IP


def record_ws_auth_failure(client_ip: str = "local") -> None:
    now = time.monotonic()
    ip_key = client_ip or "local"
    with _lock:
        _gc_if_needed(now)
        q = _ws_auth_fails.setdefault(ip_key, deque())
        _prune_deque(q, now, WS_AUTH_WINDOW_SECONDS)
        q.append(now)


def acquire_unauth_ws(client_ip: str = "local") -> bool:
    ip_key = client_ip or "local"
    with _lock:
        cur = _ws_unauth_conns.get(ip_key, 0)
        if cur >= MAX_UNAUTH_WS_PER_IP:
            return False
        _ws_unauth_conns[ip_key] = cur + 1
        return True


def release_unauth_ws(client_ip: str = "local") -> None:
    ip_key = client_ip or "local"
    with _lock:
        cur = _ws_unauth_conns.get(ip_key, 0)
        if cur <= 1:
            _ws_unauth_conns.pop(ip_key, None)
        else:
            _ws_unauth_conns[ip_key] = cur - 1


def check_and_record_identity_check(user_id: int) -> bool:
    """检查并记录一次只读身份公钥查询（防止高频探测）。"""
    now = time.monotonic()
    with _lock:
        _gc_if_needed(now)
        q = _identity_checks.setdefault(user_id, deque())
        _prune_deque(q, now, IDENTITY_CHECK_WINDOW_SECONDS)
        if len(q) >= MAX_IDENTITY_CHECKS:
            return False
        q.append(now)
        return True


def check_and_record_presence_query(user_id: int) -> bool:
    """检查并记录一次在线状态批量查询（防止高频探测）。"""
    now = time.monotonic()
    with _lock:
        _gc_if_needed(now)
        q = _presence_queries.setdefault(user_id, deque())
        _prune_deque(q, now, PRESENCE_QUERY_WINDOW_SECONDS)
        if len(q) >= MAX_PRESENCE_QUERIES:
            return False
        q.append(now)
        return True


def check_and_record_key_upload(user_id: int) -> bool:
    """检查并记录一次公钥包上传，防止高频批量写入预钥池导致磁盘/CPU 放大。"""
    now = time.monotonic()
    with _lock:
        _gc_if_needed(now)
        q = _key_uploads.setdefault(user_id, deque())
        _prune_deque(q, now, KEY_UPLOAD_WINDOW_SECONDS)
        if len(q) >= MAX_KEY_UPLOADS:
            return False
        q.append(now)
        return True


def check_and_record_group_write(user_id: int, cost: int = 1) -> bool:
    """检查并记录建群或拉人写操作，支持按成员探测数量计费，防止在 show_users=false 下批量枚举用户名。"""
    step = max(1, int(cost))
    now = time.monotonic()
    with _lock:
        _gc_if_needed(now)
        q = _group_writes.setdefault(user_id, deque())
        _prune_deque(q, now, GROUP_WRITE_WINDOW_SECONDS)
        if len(q) + step > MAX_GROUP_WRITES:
            return False
        for _ in range(step):
            q.append(now)
        return True


def check_and_record_ws_event(user_id: int, event_type: str) -> bool:
    """按帧类型对单用户的 WebSocket 请求做滑动窗口限流。"""
    limit_cfg = WS_EVENT_LIMITS.get(event_type)
    if limit_cfg is None:
        return True
    max_count, window_s = limit_cfg
    now = time.monotonic()
    key = (user_id, event_type)
    with _lock:
        _gc_if_needed(now)
        q = _ws_events.setdefault(key, deque())
        _prune_deque(q, now, window_s)
        if len(q) >= max_count:
            return False
        q.append(now)
        return True


def reset_all_rate_limits() -> None:
    """清空全部内存限流状态（供自动化测试使用）。"""
    global _last_gc_time
    with _lock:
        _user_attempts.clear()
        _ip_attempts.clear()
        _global_user_attempts.clear()
        _attachment_uploads.clear()
        _attachment_upload_attempts.clear()
        _attachment_downloads_user.clear()
        _attachment_downloads_ip.clear()
        _key_fetch_pair.clear()
        _key_fetch_user.clear()
        _key_uploads.clear()
        _group_writes.clear()
        _ws_events.clear()
        _identity_checks.clear()
        _presence_queries.clear()
        _ws_auth_fails.clear()
        _ws_unauth_conns.clear()
        _last_gc_time = 0.0
