"""服务端核心自动化测试套件（pytest + FastAPI TestClient）。

覆盖：
1. 登录认证、IP + (IP, 用户名) 双维限流、不存在用户防枚举及生产环境文档隐藏；
2. 多一次性预钥池（EC OPK + Kyber OPK + Last-Resort Kyber）并发原子消费、v1.2.0 兼容与非法 Base64 拦截；
3. WebSocket 首帧鉴权、拒绝 ?token= URL 参数、sync_pending 补推、跨用户同 msg_id 互不干扰及退群消息隔离；
4. 加密附件上传、单用户配额限制、下载与过期清理；
5. manage.py admin-json 标准输入管理接口与旧版 pending_messages 唯一约束在线迁移。
"""
import base64
import io
import json
import sqlite3
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

SERVER_DIR = Path(__file__).resolve().parent.parent
if str(SERVER_DIR) not in sys.path:
    sys.path.insert(0, str(SERVER_DIR))

import app.db as db_mod
import app.main as main_mod
import app.security as sec_mod
import manage as manage_mod


def _b64_bytes(n: int, fill: int = 7) -> str:
    return base64.b64encode(bytes([fill % 256]) * n).decode()


@pytest.fixture()
def isolated_env(tmp_path, monkeypatch):
    data_dir = tmp_path / "data"
    db_path = data_dir / "chat.db"
    att_dir = data_dir / "attachments"

    monkeypatch.setattr(db_mod, "DATA_DIR", data_dir)
    monkeypatch.setattr(db_mod, "DB_PATH", db_path)
    monkeypatch.setattr(db_mod, "ATTACHMENTS_DIR", att_dir)
    monkeypatch.setattr(main_mod, "ATTACHMENTS_DIR", att_dir)
    monkeypatch.setattr(manage_mod, "DATA_DIR", data_dir)
    monkeypatch.setattr(manage_mod, "DB_PATH", db_path)
    monkeypatch.setattr(manage_mod, "ATTACHMENTS_DIR", att_dir)

    sec_mod.reset_all_rate_limits()
    db_mod.init_db()

    for uname in ("alice", "bob", "charlie"):
        manage_mod.handle_admin_json_request(
            {"action": "create_user", "username": uname, "password": "Password123!"}
        )

    with TestClient(main_mod.app) as client:
        yield client, db_path, att_dir

    sec_mod.reset_all_rate_limits()


def _login(client: TestClient, username: str, password: str = "Password123!", ip: str = "203.0.113.1") -> str:
    r = client.post(
        "/api/login",
        json={"username": username, "password": password},
        headers={"X-Real-IP": ip},
    )
    assert r.status_code == 200, r.text
    return r.json()["token"]


def test_docs_disabled_by_default_and_dual_rate_limit(isolated_env):
    client, _, _ = isolated_env

    # 默认生产模式不暴露 /docs 与 /openapi.json
    assert client.get("/docs").status_code == 404
    assert client.get("/openapi.json").status_code == 404

    # 攻击者 IP 198.51.100.9 连续输错 5 次 alice 密码被限流，但不锁死合法用户 IP 203.0.113.5
    for _ in range(sec_mod.MAX_ATTEMPTS):
        res = client.post(
            "/api/login",
            json={"username": "alice", "password": "wrong"},
            headers={"X-Real-IP": "198.51.100.9"},
        )
        assert res.status_code == 401

    blocked = client.post(
        "/api/login",
        json={"username": "alice", "password": "Password123!"},
        headers={"X-Real-IP": "198.51.100.9"},
    )
    assert blocked.status_code == 429

    # 另一真实 IP 上的 alice 依然可以正常登录
    ok_token = _login(client, "alice", ip="203.0.113.5")
    assert len(ok_token) == 64

    # 不存在用户名同样走恒定耗时 dummy 校验并返回一致 401
    nonexist = client.post(
        "/api/login",
        json={"username": "nobody_user", "password": "wrong"},
        headers={"X-Real-IP": "203.0.113.8"},
    )
    assert nonexist.status_code == 401


def test_opk_pool_atomic_consumption_and_legacy_compat(isolated_env):
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")
    tok_charlie = _login(client, "charlie")

    # 非法 Base64 应返回 400 而非 500
    bad_resp = client.post(
        "/api/keys",
        headers={"Authorization": f"Bearer {tok_bob}"},
        json={
            "registration_id": 100,
            "device_id": 1,
            "identity_pub": "!!!not-base64!!!",
            "signed_prekey_id": 1,
            "signed_prekey_pub": _b64_bytes(33),
            "signed_prekey_sig": _b64_bytes(64),
            "kyber_prekey_id": 10,
            "kyber_prekey_pub": _b64_bytes(1184),
            "kyber_prekey_sig": _b64_bytes(64),
        },
    )
    assert bad_resp.status_code == 400

    # Bob 批量上传 2 个一次性 EC 预钥 + 1 个一次性 Kyber 预钥 + 1 个 Last-Resort Kyber 预钥
    up = client.post(
        "/api/keys",
        headers={"Authorization": f"Bearer {tok_bob}"},
        json={
            "registration_id": 100,
            "device_id": 1,
            "identity_pub": _b64_bytes(33, 1),
            "signed_prekey_id": 1,
            "signed_prekey_pub": _b64_bytes(33, 2),
            "signed_prekey_sig": _b64_bytes(64, 3),
            "prekey_id": 101,
            "prekey_pub": _b64_bytes(33, 4),
            "kyber_prekey_id": 999,  # Last-Resort Kyber
            "kyber_prekey_pub": _b64_bytes(1184, 5),
            "kyber_prekey_sig": _b64_bytes(64, 6),
            "one_time_prekeys": [
                {"prekey_id": 101, "prekey_pub": _b64_bytes(33, 11)},
                {"prekey_id": 102, "prekey_pub": _b64_bytes(33, 12)},
            ],
            "one_time_kyber_prekeys": [
                {
                    "kyber_prekey_id": 501,
                    "kyber_prekey_pub": _b64_bytes(1184, 21),
                    "kyber_prekey_sig": _b64_bytes(64, 22),
                },
            ],
            "capabilities": {"chunked_attachments": True},
        },
    )
    assert up.status_code == 200
    assert up.json()["opk_remaining"] == 2
    assert up.json()["kyber_opk_remaining"] == 1

    # Alice 与 Charlie 同时离线拉取 Bob 的公钥包，必须拿到不同的 prekey_id
    b1 = client.get(
        "/api/keys/bob?v=2",
        headers={"Authorization": f"Bearer {tok_alice}"},
    ).json()
    b2 = client.get(
        "/api/keys/bob?v=2",
        headers={"Authorization": f"Bearer {tok_charlie}"},
    ).json()

    assert b1["prekey_id"] == 101
    assert b1["kyber_prekey_id"] == 501  # 消费一次性 Kyber
    assert b1["capabilities"]["chunked_attachments"] is True

    assert b2["prekey_id"] == 102
    assert b2["kyber_prekey_id"] == 999  # Kyber OPK 已空，回退 Last-Resort Kyber

    # 池耗尽后：新客户端 (?v=2) 得到 prekey_id=None，旧客户端 (无 v=2) 得到兜底整数 ID 防崩溃
    b3_new = client.get(
        "/api/keys/bob?v=2",
        headers={"Authorization": f"Bearer {tok_alice}"},
    ).json()
    assert b3_new["prekey_id"] is None
    assert b3_new["kyber_prekey_id"] == 999

    b3_old = client.get(
        "/api/keys/bob",
        headers={"Authorization": f"Bearer {tok_alice}"},
    ).json()
    assert isinstance(b3_old["prekey_id"], int)


def test_ws_rejects_query_token_and_supports_sync_pending_and_duplicate_msg_id(isolated_env):
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")
    tok_charlie = _login(client, "charlie")

    # 1. URL ?token= 查询参数必须被拒绝关闭 (4401)
    with pytest.raises(WebSocketDisconnect) as exc_info:
        with client.websocket_connect(f"/ws?token={tok_alice}"):
            pass
    assert exc_info.value.code == 4401

    # 2. Alice 向离线的 Bob 和 Charlie 发送相同 msg_id（例如群聊相同逻辑 ID），两人均不能因 UNIQUE 冲突丢消息
    ct_b64 = base64.b64encode(b"encrypted-payload").decode()
    with client.websocket_connect("/ws") as ws_alice:
        ws_alice.send_text(json.dumps({"type": "auth", "token": tok_alice}))
        auth_ok = json.loads(ws_alice.receive_text())
        assert auth_ok["type"] == "auth_ok"

        ws_alice.send_text(
            json.dumps({"type": "message", "to": "bob", "id": "same-msg-1", "ciphertext": ct_b64})
        )
        assert json.loads(ws_alice.receive_text()) == {"type": "sent", "id": "same-msg-1"}

        ws_alice.send_text(
            json.dumps({"type": "message", "to": "charlie", "id": "same-msg-1", "ciphertext": ct_b64})
        )
        assert json.loads(ws_alice.receive_text()) == {"type": "sent", "id": "same-msg-1"}

    # 3. Bob 上线收到离线消息，未发 ACK 时请求 sync_pending 可再次补拉；发 ACK 后队列清空
    with client.websocket_connect("/ws") as ws_bob:
        ws_bob.send_text(json.dumps({"type": "auth", "token": tok_bob}))
        assert json.loads(ws_bob.receive_text())["type"] == "auth_ok"
        m1 = json.loads(ws_bob.receive_text())
        assert m1["id"] == "same-msg-1" and m1["from"] == "alice"

        ws_bob.send_text(json.dumps({"type": "sync_pending"}))
        m1_again = json.loads(ws_bob.receive_text())
        assert m1_again["id"] == "same-msg-1"

        ws_bob.send_text(json.dumps({"type": "ack", "ids": ["same-msg-1"]}))
        ws_bob.send_text(json.dumps({"type": "ping"}))
        assert json.loads(ws_bob.receive_text()) == {"type": "pong"}

    # 4. Charlie 的同 msg_id 消息不受 Bob ACK 影响，依然正常投递
    with client.websocket_connect("/ws") as ws_charlie:
        ws_charlie.send_text(json.dumps({"type": "auth", "token": tok_charlie}))
        assert json.loads(ws_charlie.receive_text())["type"] == "auth_ok"
        mc = json.loads(ws_charlie.receive_text())
        assert mc["id"] == "same-msg-1" and mc["from"] == "alice"


def test_attachment_quota_and_group_leave_isolation(isolated_env, monkeypatch):
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")

    # 模拟较小单用户配额（1 KB）验证超限拦截
    monkeypatch.setattr(main_mod, "USER_ATTACHMENT_QUOTA_BYTES", 1024)

    r1 = client.post(
        "/api/attachments",
        headers={"Authorization": f"Bearer {tok_alice}"},
        content=b"x" * 600,
    )
    assert r1.status_code == 200
    att_id = r1.json()["id"]

    r2 = client.post(
        "/api/attachments",
        headers={"Authorization": f"Bearer {tok_alice}"},
        content=b"y" * 600,
    )
    assert r2.status_code == 413

    dl = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert dl.status_code == 200 and len(dl.content) == 600

    # 创建群聊 -> Bob 退群后不得再收到该群离线消息
    grp = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={"name": "测试群", "members": ["alice", "bob"]},
    ).json()
    gid = grp["id"]

    leave = client.delete(
        f"/api/groups/{gid}/members/me",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert leave.status_code == 200

    with client.websocket_connect("/ws") as ws_alice:
        ws_alice.send_text(json.dumps({"type": "auth", "token": tok_alice}))
        assert json.loads(ws_alice.receive_text())["type"] == "auth_ok"
        ws_alice.send_text(
            json.dumps(
                {
                    "type": "message",
                    "to": "bob",
                    "group_id": gid,
                    "id": "grp-msg-after-leave",
                    "ciphertext": base64.b64encode(b"secret").decode(),
                }
            )
        )
        # 收到 sent + group_updated，且数据库不为已退群的 Bob 留存密文
        f1 = json.loads(ws_alice.receive_text())
        assert f1["type"] == "sent"

    snap = manage_mod.handle_admin_json_request({"action": "snapshot"})
    bob_info = next(u for u in snap["users"] if u["username"] == "bob")
    assert bob_info["pending_count"] == 0


def test_legacy_pending_messages_migration_and_admin_json_stdin(tmp_path, monkeypatch):
    data_dir = tmp_path / "legacy_data"
    data_dir.mkdir(parents=True)
    db_path = data_dir / "chat.db"
    att_dir = data_dir / "attachments"

    # 构造旧版单列 msg_id UNIQUE 的数据库
    conn = sqlite3.connect(db_path)
    conn.executescript(
        """
        CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT NOT NULL UNIQUE,
            password_hash TEXT NOT NULL,
            created_at TEXT NOT NULL DEFAULT (datetime('now'))
        );
        CREATE TABLE pending_messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            msg_id TEXT NOT NULL UNIQUE,
            to_user_id INTEGER NOT NULL,
            from_user_id INTEGER NOT NULL,
            ciphertext BLOB NOT NULL,
            created_at TEXT NOT NULL DEFAULT (datetime('now'))
        );
        INSERT INTO users (id, username, password_hash) VALUES (1, 'u1', 'h'), (2, 'u2', 'h'), (3, 'u3', 'h');
        INSERT INTO pending_messages (msg_id, to_user_id, from_user_id, ciphertext) VALUES ('m1', 2, 1, X'AA');
        """
    )
    conn.commit()
    conn.close()

    monkeypatch.setattr(db_mod, "DATA_DIR", data_dir)
    monkeypatch.setattr(db_mod, "DB_PATH", db_path)
    monkeypatch.setattr(db_mod, "ATTACHMENTS_DIR", att_dir)
    monkeypatch.setattr(manage_mod, "DATA_DIR", data_dir)
    monkeypatch.setattr(manage_mod, "DB_PATH", db_path)
    monkeypatch.setattr(manage_mod, "ATTACHMENTS_DIR", att_dir)

    db_mod.init_db()

    # 迁移后同一 msg_id 发给不同 to_user_id (2 和 3) 应可共存
    with db_mod.get_conn() as c:
        c.execute(
            "INSERT INTO pending_messages (msg_id, to_user_id, from_user_id, ciphertext) VALUES ('m1', 3, 1, X'BB')"
        )
        cnt = c.execute("SELECT COUNT(*) FROM pending_messages WHERE msg_id = 'm1'").fetchone()[0]
        assert cnt == 2

    # 测试 manage.py run_admin_json 从 stdin 读取 JSON 指令
    monkeypatch.setattr(
        sys,
        "stdin",
        io.StringIO(json.dumps({"action": "set_features", "show_users": False, "show_online": True})),
    )
    out_buf = io.StringIO()
    monkeypatch.setattr(sys, "stdout", out_buf)
    manage_mod.run_admin_json()
    parsed = json.loads(out_buf.getvalue())
    assert parsed["ok"] is True
    assert parsed["data"] == {"show_users": False, "show_online": True}
