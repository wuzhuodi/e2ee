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
import os
import sqlite3
import sys
import threading
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

SERVER_DIR = Path(__file__).resolve().parent.parent
if str(SERVER_DIR) not in sys.path:
    sys.path.insert(0, str(SERVER_DIR))

import app.db as db_mod
import app.main as main_mod
import app.messaging as messaging_mod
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


def test_ws_auth_ok_precedes_broadcast_during_connection(isolated_env, monkeypatch):
    client, _, _ = isolated_env
    token = _login(client, "alice")
    registered = threading.Event()
    resume = threading.Event()
    set_user_online = messaging_mod.set_user_online_db

    def pause_presence_write(user_id, online):
        if online:
            registered.set()
            resume.wait(timeout=5)
        set_user_online(user_id, online)

    monkeypatch.setattr(messaging_mod, "set_user_online_db", pause_presence_write)
    with client.websocket_connect("/ws") as ws:
        ws.send_json({"type": "auth", "token": token})
        try:
            assert registered.wait(timeout=5)
            client.portal.call(messaging_mod.broadcast_users_updated)
        finally:
            resume.set()
        assert ws.receive_json()["type"] == "auth_ok"
        assert ws.receive_json()["type"] == "users_updated"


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
        with client.websocket_connect(f"/ws?token={tok_alice}") as ws_bad:
            ws_bad.receive_text()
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

    # 陌生人（尚未通信或同群）不得下载附件 -> 403
    dl_forbidden = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert dl_forbidden.status_code == 403

    # 上传者本人可下载
    dl_self = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_alice}"},
    )
    assert dl_self.status_code == 200 and len(dl_self.content) == 600

    # 创建群聊 -> 同群成员 Bob 获得下载权限
    grp = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={"name": "测试群", "members": ["alice", "bob"]},
    ).json()
    gid = grp["id"]

    dl = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert dl.status_code == 200 and len(dl.content) == 600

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
    assert parsed["data"] == {
        "show_users": False,
        "show_online": True,
        "force_prevent_screenshot": False,
        "force_prevent_screen_recording": False,
        "force_screen_security": False,
    }


def test_security_hardening_v130(isolated_env, monkeypatch):
    """验证 S-01/S-04/S-06/S-09/S-13/S-18/B-03/B-08/B-09 关键修复。"""
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")

    # S-06: 超长密码被 Pydantic 拦截 (422)，不触发 Argon2id CPU DoS
    r_long = client.post(
        "/api/login",
        json={"username": "alice", "password": "A" * 300},
    )
    assert r_long.status_code == 422

    # S-01 & S-04 & B-03: /api/keys/{u}/identity 不消耗 OPK，且不回填 ec_opks[0] 到 fallback
    bundle = {
        "registration_id": 1001,
        "device_id": 1,
        "identity_pub": base64.b64encode(b"I" * 33).decode(),
        "signed_prekey_id": 10,
        "signed_prekey_pub": base64.b64encode(b"S" * 33).decode(),
        "signed_prekey_sig": base64.b64encode(b"G" * 64).decode(),
        "kyber_prekey_id": 20,
        "kyber_prekey_pub": base64.b64encode(b"K" * 1024).decode(),
        "kyber_prekey_sig": base64.b64encode(b"Q" * 64).decode(),
        "one_time_prekeys": [
            {"prekey_id": 101, "prekey_pub": base64.b64encode(b"P" * 33).decode()},
        ],
        "one_time_kyber_prekeys": [
            {
                "kyber_prekey_id": 201,
                "kyber_prekey_pub": base64.b64encode(b"L" * 1024).decode(),
                "kyber_prekey_sig": base64.b64encode(b"R" * 64).decode(),
            }
        ],
    }
    up = client.post("/api/keys", headers={"Authorization": f"Bearer {tok_alice}"}, json=bundle)
    assert up.status_code == 200
    assert up.json()["opk_remaining"] == 1

    # /api/keys-count 同时提供标准与兼容字段
    cnt = client.get("/api/keys-count", headers={"Authorization": f"Bearer {tok_alice}"}).json()
    assert cnt["opk_remaining"] == 1 and cnt["ec_prekey_count"] == 1

    # 只读身份检查不消耗 OPK
    id_only = client.get("/api/keys/alice/identity", headers={"Authorization": f"Bearer {tok_bob}"})
    assert id_only.status_code == 200
    assert id_only.json()["identity_pub"] == bundle["identity_pub"]
    cnt2 = client.get("/api/keys-count", headers={"Authorization": f"Bearer {tok_alice}"}).json()
    assert cnt2["opk_remaining"] == 1

    # 消费 1 次后池空，第二次不会复用已消费的 101
    k1 = client.get("/api/keys/alice?v=2", headers={"Authorization": f"Bearer {tok_bob}"}).json()
    assert k1["prekey_id"] == 101
    k2 = client.get("/api/keys/alice?v=1", headers={"Authorization": f"Bearer {tok_bob}"}).json()
    assert k2["prekey_id"] is None

    # S-09 & B-08: 仅群主可拉人 + 群主退群自动移交 created_by
    grp = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={"name": "治理群", "members": ["alice", "bob"]},
    ).json()
    gid = grp["id"]
    # 非群主 Bob 拉人被拒 403
    r_inv = client.post(
        f"/api/groups/{gid}/members",
        headers={"Authorization": f"Bearer {tok_bob}"},
        json={"username": "charlie"},
    )
    assert r_inv.status_code == 403
    # 群主 Alice 退群后，Bob 自动成为新群主
    assert client.delete(
        f"/api/groups/{gid}/members/me",
        headers={"Authorization": f"Bearer {tok_alice}"},
    ).status_code == 200
    g_after = client.get(
        f"/api/groups/{gid}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    ).json()
    assert g_after["created_by"] == "bob"

    # B-08: Bob 作为最后一人调用 clear_my_conversations，left_groups 准确计为 1
    clr = client.delete(
        "/api/me/conversations",
        headers={"Authorization": f"Bearer {tok_bob}"},
    ).json()
    assert clr["left_groups"] == 1

    # S-18(3): 会话列表与单会话吊销
    sess_list = client.get("/api/sessions", headers={"Authorization": f"Bearer {tok_alice}"}).json()
    assert len(sess_list) >= 1 and any(s["is_current"] for s in sess_list)

    # B-09: cleanup_storage 支持 clear_all_attachments
    up_att = client.post(
        "/api/attachments",
        headers={"Authorization": f"Bearer {tok_alice}"},
        content=b"hello",
    )
    assert up_att.status_code == 200
    res_clean = manage_mod.handle_admin_json_request(
        {"action": "cleanup_storage", "clear_all_attachments": True}
    )
    assert res_clean["removed_attachments"] >= 1

    # 管理员强制开启禁止截屏与录屏开关（独立控制 + 旧字段向下兼容）
    cfg0 = client.get("/api/server-config", headers={"Authorization": f"Bearer {tok_alice}"}).json()
    assert cfg0["force_screen_security"] is False
    assert cfg0["force_prevent_screenshot"] is False
    assert cfg0["force_prevent_screen_recording"] is False

    new_hdr = {
        "Authorization": f"Bearer {tok_alice}",
        "X-E2EE-Client-Caps": "split_force_screen_security,implicit_watermark",
    }

    # 仅开启强制禁止截屏
    u_ss = manage_mod.handle_admin_json_request(
        {"action": "set_features", "force_prevent_screenshot": True}
    )
    assert u_ss["force_prevent_screenshot"] is True
    assert u_ss["force_prevent_screen_recording"] is False
    assert u_ss["force_screen_security"] is False
    # 未声明能力的旧客户端应被 426 拒绝
    assert (
        client.get("/api/users", headers={"Authorization": f"Bearer {tok_alice}"}).status_code
        == 426
    )
    users_resp = client.get("/api/users", headers=new_hdr)
    assert users_resp.status_code == 200
    assert users_resp.json()["force_prevent_screenshot"] is True
    assert users_resp.json()["force_prevent_screen_recording"] is False

    # 再单独开启强制禁止录屏，此时 force_screen_security 聚合为 True
    u_sr = manage_mod.handle_admin_json_request(
        {"action": "set_features", "force_prevent_screen_recording": True}
    )
    assert u_sr["force_prevent_screenshot"] is True
    assert u_sr["force_prevent_screen_recording"] is True
    assert u_sr["force_screen_security"] is True

    cfg1 = client.get("/api/server-config", headers=new_hdr).json()
    assert cfg1["force_screen_security"] is True
    assert cfg1["force_prevent_screenshot"] is True
    assert cfg1["force_prevent_screen_recording"] is True
    with client.websocket_connect("/ws") as ws_check:
        ws_check.send_text(
            json.dumps(
                {
                    "type": "auth",
                    "token": tok_alice,
                    "client_caps": ["split_force_screen_security", "implicit_watermark"],
                }
            )
        )
        auth_ok = json.loads(ws_check.receive_text())
        assert auth_ok["type"] == "auth_ok"
        assert auth_ok["force_screen_security"] is True
        assert auth_ok["force_prevent_screenshot"] is True
        assert auth_ok["force_prevent_screen_recording"] is True

    # 仅关闭强制禁止截屏，保留强制禁止录屏
    u_only_sr = manage_mod.handle_admin_json_request(
        {"action": "set_features", "force_prevent_screenshot": False}
    )
    assert u_only_sr["force_prevent_screenshot"] is False
    assert u_only_sr["force_prevent_screen_recording"] is True
    assert u_only_sr["force_screen_security"] is False


def test_v140_rc2_security_hardening(tmp_path, monkeypatch):
    """回归验证 v1.4.0-rc.2 安全修复：会话吊销即时踢 WS、附件目标绑定、限流与退群清理。"""
    import app.db as db_mod
    import app.main as main_mod
    import app.security as sec_mod

    monkeypatch.setattr(db_mod, "DATA_DIR", tmp_path)
    monkeypatch.setattr(db_mod, "DB_PATH", tmp_path / "chat.db")
    monkeypatch.setattr(db_mod, "ATTACHMENTS_DIR", tmp_path / "attachments")
    monkeypatch.setattr(main_mod, "ATTACHMENTS_DIR", tmp_path / "attachments")
    sec_mod.reset_all_rate_limits()
    db_mod.init_db()

    with db_mod.get_conn() as conn:
        for name in ("alice", "bob", "charlie"):
            conn.execute(
                "INSERT INTO users (username, password_hash) VALUES (?, ?)",
                (name, sec_mod.hash_password("StrongPass123!")),
            )

    with TestClient(main_mod.app) as client:
        tok_a1 = client.post(
            "/api/login", json={"username": "alice", "password": "StrongPass123!"}
        ).json()["token"]
        tok_a2 = client.post(
            "/api/login", json={"username": "alice", "password": "StrongPass123!"}
        ).json()["token"]
        tok_bob = client.post(
            "/api/login", json={"username": "bob", "password": "StrongPass123!"}
        ).json()["token"]
        tok_charlie = client.post(
            "/api/login", json={"username": "charlie", "password": "StrongPass123!"}
        ).json()["token"]

        # 1. 吊销指定会话时，应立即踢下该会话的活跃 WS 连接
        sessions = client.get(
            "/api/sessions", headers={"Authorization": f"Bearer {tok_a1}"}
        ).json()
        other_sid = next(s["session_id"] for s in sessions if not s["is_current"])
        with client.websocket_connect("/ws") as ws_a2:
            ws_a2.send_text(json.dumps({"type": "auth", "token": tok_a2}))
            assert json.loads(ws_a2.receive_text())["type"] == "auth_ok"
            del_r = client.delete(
                f"/api/sessions/{other_sid}",
                headers={"Authorization": f"Bearer {tok_a1}"},
            )
            assert del_r.status_code == 200
            with pytest.raises(Exception):
                ws_a2.receive_text()

        # 2. 附件目标绑定：alice 指定只给 bob 的附件，charlie 即使与 alice 建过联系也不可下载
        with db_mod.get_conn() as conn:
            a_id = conn.execute("SELECT id FROM users WHERE username='alice'").fetchone()[0]
            b_id = conn.execute("SELECT id FROM users WHERE username='bob'").fetchone()[0]
            c_id = conn.execute("SELECT id FROM users WHERE username='charlie'").fetchone()[0]
            db_mod.record_user_contact(a_id, b_id, conn=conn)
            db_mod.record_user_contact(a_id, c_id, conn=conn)
        up = client.post(
            "/api/attachments",
            content=b"encrypted-payload-bytes",
            headers={
                "Authorization": f"Bearer {tok_a1}",
                "X-Attachment-Target-User": "bob",
            },
        )
        assert up.status_code == 200
        att_id = up.json()["id"]
        assert client.get(
            f"/api/attachments/{att_id}",
            headers={"Authorization": f"Bearer {tok_bob}"},
        ).status_code == 200
        assert client.get(
            f"/api/attachments/{att_id}",
            headers={"Authorization": f"Bearer {tok_charlie}"},
        ).status_code == 403

        # 3. 退群使群组变空时，应同时清理该群残留的 pending_messages
        grp = client.post(
            "/api/groups",
            json={"name": "temp-grp", "members": ["bob"]},
            headers={"Authorization": f"Bearer {tok_a1}"},
        ).json()
        gid = grp["id"]
        with db_mod.get_conn() as conn:
            conn.execute(
                "INSERT INTO pending_messages (msg_id, from_user_id, to_user_id, group_id, ciphertext) VALUES (?, ?, ?, ?, ?)",
                ("m-grp-1", a_id, b_id, gid, b"dummy-ct"),
            )
        assert client.delete(
            f"/api/groups/{gid}/members/me",
            headers={"Authorization": f"Bearer {tok_a1}"},
        ).status_code == 200
        assert client.delete(
            f"/api/groups/{gid}/members/me",
            headers={"Authorization": f"Bearer {tok_bob}"},
        ).status_code == 200
        with db_mod.get_conn() as conn:
            rem = conn.execute(
                "SELECT COUNT(*) FROM pending_messages WHERE group_id = ?", (gid,)
            ).fetchone()[0]
            assert rem == 0

        # 4. 单用户独立强制防截屏/防录屏策略：仅对目标用户生效且与全局开关按 OR 叠加
        import manage as manage_mod

        monkeypatch.setattr(manage_mod, "DATA_DIR", tmp_path)
        monkeypatch.setattr(manage_mod, "DB_PATH", tmp_path / "chat.db")
        monkeypatch.setattr(manage_mod, "ATTACHMENTS_DIR", tmp_path / "attachments")

        res_bob = manage_mod.handle_admin_json_request(
            {
                "action": "set_user_security",
                "username": "bob",
                "force_prevent_screenshot": True,
                "force_prevent_screen_recording": False,
            }
        )
        assert res_bob["force_prevent_screenshot"] is True
        assert res_bob["force_prevent_screen_recording"] is False
        assert res_bob["effective"]["force_prevent_screenshot"] is True
        assert res_bob["effective"]["force_prevent_screen_recording"] is False

        # alice 不受 bob 单独设置影响（旧版无 cap 客户端也可正常访问）
        cfg_alice = client.get(
            "/api/server-config", headers={"Authorization": f"Bearer {tok_a1}"}
        ).json()
        assert cfg_alice["force_prevent_screenshot"] is False
        assert cfg_alice["force_prevent_screen_recording"] is False

        # bob 未带能力头的旧客户端：/api/login、HTTP API 和 /ws 均必须被强制升级门禁拒绝 (426 / 4426)
        assert (
            client.post(
                "/api/login",
                json={"username": "bob", "password": "StrongPass123!"},
            ).status_code
            == 426
        )
        assert (
            client.get(
                "/api/server-config", headers={"Authorization": f"Bearer {tok_bob}"}
            ).status_code
            == 426
        )
        with pytest.raises(WebSocketDisconnect) as ws_up_exc:
            with client.websocket_connect("/ws") as ws_old_bob:
                ws_old_bob.send_text(json.dumps({"type": "auth", "token": tok_bob}))
                err_frame = json.loads(ws_old_bob.receive_text())
                assert err_frame["type"] == "error"
                assert err_frame["code"] == "upgrade_required"
                ws_old_bob.receive_text()
        assert ws_up_exc.value.code == 4426

        # bob 仅带旧版 split_force_screen_security 但缺少 implicit_watermark 同样被 426 拒绝
        assert (
            client.get(
                "/api/server-config",
                headers={
                    "Authorization": f"Bearer {tok_bob}",
                    "X-E2EE-Client-Caps": "split_force_screen_security",
                },
            ).status_code
            == 426
        )

        # bob 带新版完整能力标记（含暗纹水印）的客户端：/api/login、/api/server-config、/api/users 与 WS 均正常通过
        bob_new_hdr = {
            "Authorization": f"Bearer {tok_bob}",
            "X-E2EE-Client-Caps": "split_force_screen_security,implicit_watermark",
        }
        assert (
            client.post(
                "/api/login",
                json={
                    "username": "bob",
                    "password": "StrongPass123!",
                    "client_version": "1.4.0",
                    "client_caps": [
                        "split_force_screen_security",
                        "implicit_watermark",
                    ],
                },
            ).status_code
            == 200
        )
        cfg_bob = client.get("/api/server-config", headers=bob_new_hdr).json()
        assert cfg_bob["force_prevent_screenshot"] is True
        assert cfg_bob["force_prevent_screen_recording"] is False
        users_bob = client.get("/api/users", headers=bob_new_hdr).json()
        assert users_bob["force_prevent_screenshot"] is True
        assert users_bob["force_prevent_screen_recording"] is False
        with client.websocket_connect("/ws") as ws_bob:
            ws_bob.send_text(
                json.dumps(
                    {
                        "type": "auth",
                        "token": tok_bob,
                        "client_caps": [
                            "split_force_screen_security",
                            "implicit_watermark",
                        ],
                    }
                )
            )
            auth_ok = json.loads(ws_bob.receive_text())
            assert auth_ok["type"] == "auth_ok"
            assert auth_ok["force_prevent_screenshot"] is True
            assert auth_ok["force_prevent_screen_recording"] is False

        # 全局开启禁止录屏后，bob 叠加为两项全开启，alice 仅禁止录屏开启；且未带能力头的 alice 也被 426 拒绝
        manage_mod.handle_admin_json_request(
            {"action": "set_features", "force_prevent_screen_recording": True}
        )
        alice_new_hdr = {
            "Authorization": f"Bearer {tok_a1}",
            "X-E2EE-Client-Caps": "split_force_screen_security,implicit_watermark",
        }
        assert (
            client.get(
                "/api/server-config", headers={"Authorization": f"Bearer {tok_a1}"}
            ).status_code
            == 426
        )
        cfg_bob2 = client.get("/api/server-config", headers=bob_new_hdr).json()
        assert cfg_bob2["force_prevent_screenshot"] is True
        assert cfg_bob2["force_prevent_screen_recording"] is True
        assert cfg_bob2["force_screen_security"] is True
        cfg_alice2 = client.get("/api/server-config", headers=alice_new_hdr).json()
        assert cfg_alice2["force_prevent_screenshot"] is False
        assert cfg_alice2["force_prevent_screen_recording"] is True


def test_full_audit_remediation_server(isolated_env, tmp_path):
    """回归验证全量审计服务端修复：H-1/H-2/H-3/H-5、M-1~M-4、L-2/L-3/L-4。"""
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")
    tok_charlie = _login(client, "charlie")

    # 准备 alice 的公钥包并验证 L-3 (device_id 范围校验)
    bad_bundle = {
        "registration_id": 1001,
        "device_id": 0,
        "identity_pub": _b64_bytes(33, 1),
        "signed_prekey_id": 1,
        "signed_prekey_pub": _b64_bytes(33, 2),
        "signed_prekey_sig": _b64_bytes(64, 3),
        "kyber_prekey_id": 1,
        "kyber_prekey_pub": _b64_bytes(1184, 4),
        "kyber_prekey_sig": _b64_bytes(64, 5),
    }
    assert (
        client.post(
            "/api/keys",
            headers={"Authorization": f"Bearer {tok_alice}"},
            json=bad_bundle,
        ).status_code
        == 400
    )
    good_bundle = {**bad_bundle, "device_id": 1}
    assert (
        client.post(
            "/api/keys",
            headers={"Authorization": f"Bearer {tok_alice}"},
            json=good_bundle,
        ).status_code
        == 200
    )

    # H-1: GET /api/keys/alice 不得单方面写入 user_contacts（show_users=false 时不可窥探在线或下附件）
    manage_mod.handle_admin_json_request(
        {"action": "set_features", "show_users": False, "show_online": True}
    )
    assert (
        client.get(
            "/api/keys/alice?v=2",
            headers={"Authorization": f"Bearer {tok_charlie}"},
        ).status_code
        == 200
    )
    up_unscoped = client.post(
        "/api/attachments",
        headers={"Authorization": f"Bearer {tok_alice}"},
        content=b"private-bytes",
    )
    assert up_unscoped.status_code == 200
    att_id = up_unscoped.json()["id"]
    # charlie 仅拉取过 alice 公钥，并未通信或同群，必须 403 且看不到在线状态
    assert (
        client.get(
            f"/api/attachments/{att_id}",
            headers={"Authorization": f"Bearer {tok_charlie}"},
        ).status_code
        == 403
    )
    with client.websocket_connect("/ws") as ws_a:
        ws_a.send_text(json.dumps({"type": "auth", "token": tok_alice}))
        assert json.loads(ws_a.receive_text())["type"] == "auth_ok"
        pres = client.post(
            "/api/users/presence",
            headers={"Authorization": f"Bearer {tok_charlie}"},
            json={"usernames": ["alice"]},
        ).json()
        assert pres["presence"]["alice"] is False

    # H-3: 无效 X-Attachment-Target-User / 非成员 Target-Group 必须 fail-closed（404 / 403），且清理磁盘与配额
    r_bad_user = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-User": "nonexistent_ghost_user",
        },
        content=b"should-not-persist",
    )
    assert r_bad_user.status_code == 404
    r_bad_grp = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-Group": "nonexistent-group-id",
        },
        content=b"should-not-persist",
    )
    assert r_bad_grp.status_code == 403
    assert len(main_mod._inflight_upload_bytes) == 0
    # 磁盘仅保留前面合法上传的 1 个 .bin，无泄漏 .tmp/.bin
    assert len(list(db_mod.ATTACHMENTS_DIR.glob("*.tmp"))) == 0
    assert len(list(db_mod.ATTACHMENTS_DIR.glob("*.bin"))) == 1

    # H-5: POST /api/logout 立即踢下该令牌对应的活跃 WS 连接
    with client.websocket_connect("/ws") as ws_bob:
        ws_bob.send_text(json.dumps({"type": "auth", "token": tok_bob}))
        assert json.loads(ws_bob.receive_text())["type"] == "auth_ok"
        lo = client.post(
            "/api/logout", headers={"Authorization": f"Bearer {tok_bob}"}
        )
        assert lo.status_code == 200
        with pytest.raises(Exception):
            ws_bob.receive_text()

    # L-4: _parse_client_caps 接受 set 不抛 TypeError
    parsed_caps = main_mod._parse_client_caps({}, {"a", "b"})
    assert parsed_caps == {"a", "b"}

    # M-4: manage.py cleanup 尊重修改时间宽限期，不误删刚刚落盘的孤儿 .bin/.tmp，但会清理陈旧孤儿文件
    fresh_orphan = db_mod.ATTACHMENTS_DIR / "fresh_uploading.bin"
    fresh_orphan.write_bytes(b"fresh")
    stale_orphan = db_mod.ATTACHMENTS_DIR / "stale_orphan.tmp"
    stale_orphan.write_bytes(b"stale")
    old_ts = os.path.getmtime(stale_orphan) - 3600
    os.utime(stale_orphan, (old_ts, old_ts))
    c_res = manage_mod._perform_cleanup_counts()
    assert fresh_orphan.exists()
    assert not stale_orphan.exists()
    assert c_res["removed_orphan_files"] == 1

    # L-2: backup_database 原子写入且不破坏已有备份
    bak = tmp_path / "safe_backup.db"
    bak.write_bytes(b"previous-backup")
    size = db_mod.backup_database(bak)
    assert size > 0 and bak.exists()
    assert len(list(tmp_path.glob(".*.tmp"))) == 0

    # Re-audit M-1: 同时传 target-user 和 target-group 直接 400
    r_both = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-User": "bob",
            "X-Attachment-Target-Group": "some-group",
        },
        content=b"both-targets",
    )
    assert r_both.status_code == 400

    # Re-audit L-3: 下载附件附带 nosniff 与 attachment 头
    dl_ok = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_alice}"},
    )
    assert dl_ok.status_code == 200
    assert dl_ok.headers.get("x-content-type-options") == "nosniff"
    assert "attachment;" in (dl_ok.headers.get("content-disposition") or "")

    # Re-audit M-2: admin-json create_user 拦截 ASCII 控制字符
    with pytest.raises(ValueError):
        manage_mod.handle_admin_json_request(
            {
                "action": "create_user",
                "username": "bad\x01user",
                "password": "StrongPass123!",
            }
        )


def test_round4_audit_regressions(isolated_env, monkeypatch, caplog):
    """验证第四轮复审关键修复：P1-2/P1-3/P1-5/P2-3/P2-5。"""
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")

    # P2-3: _validate_username 拦截 DEL (0x7F) 与 C1 控制字符 (0x80-0x9F)
    for bad_name in ("bad\x7fname", "bad\x85name", "bad\x9bname"):
        with pytest.raises(ValueError):
            manage_mod._validate_username(bad_name)

    # P2-5: X-Attachment-Target-User / Target-Group 超过 64 字符返回 400（不静默截断）
    r_too_long_user = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-User": "a" * 65,
        },
        content=b"abc",
    )
    assert r_too_long_user.status_code == 400
    r_too_long_grp = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-Group": "g" * 65,
        },
        content=b"abc",
    )
    assert r_too_long_grp.status_code == 400

    # P1-3: 连续被拒绝的非法目标上传不消耗正常上传限流次数（阈值 20 次）
    for _ in range(25):
        r_reject = client.post(
            "/api/attachments",
            headers={
                "Authorization": f"Bearer {tok_alice}",
                "X-Attachment-Target-User": "ghost_does_not_exist",
            },
            content=b"noop",
        )
        assert r_reject.status_code == 404

    r_ok = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-User": "bob",
        },
        content=b"valid-payload",
    )
    assert r_ok.status_code == 200
    att_id = r_ok.json()["id"]

    # P1-5: 超过 7 天保留期的附件即便尚未运行定时清理，下载也必须立即返回 404
    with db_mod.get_conn() as conn:
        conn.execute(
            "UPDATE attachments SET created_at = datetime('now', '-8 days') WHERE id = ?",
            (att_id,),
        )
    r_expired = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert r_expired.status_code == 404

    # P1-2: 服务端主动登出踢下活跃 WS 连接时，不应记录未捕获异常堆栈
    caplog.clear()
    with caplog.at_level("ERROR", logger="uvicorn"):
        with client.websocket_connect("/ws") as ws_bob:
            ws_bob.send_text(json.dumps({"type": "auth", "token": tok_bob}))
            assert json.loads(ws_bob.receive_text())["type"] == "auth_ok"
            lo = client.post(
                "/api/logout", headers={"Authorization": f"Bearer {tok_bob}"}
            )
            assert lo.status_code == 200
            with pytest.raises(Exception):
                ws_bob.receive_text()
    ws_errors = [
        rec for rec in caplog.records if "websocket error" in rec.getMessage()
    ]
    assert ws_errors == []

    # Round 5 M-2: 高速探测不存在的 X-Attachment-Target-User 超过前置防枚举阈值（60 次）后必须返回 429
    hit_429 = False
    for i in range(45):
        r_probe = client.post(
            "/api/attachments",
            headers={
                "Authorization": f"Bearer {tok_alice}",
                "X-Attachment-Target-User": f"probe_enum_{i}",
            },
            content=b"noop",
        )
        if r_probe.status_code == 429:
            hit_429 = True
            break
        assert r_probe.status_code == 404
    assert hit_429 is True


def test_round6_concurrency_and_state_regressions(isolated_env):
    """验证第六轮深层逻辑与并发修复：H-1/M-2/M-3/M-16/L-1/L-2。"""
    client, _, _ = isolated_env
    tok_alice = _login(client, "alice")
    tok_bob = _login(client, "bob")

    # M-2: 磁盘附件文件被清理/缺失时下载返回 404（StreamingResponse 消除 FileResponse 500 竞态）
    up = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-User": "bob",
        },
        content=b"stream-bytes",
    )
    assert up.status_code == 200
    att_id = up.json()["id"]
    ok_dl = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert ok_dl.status_code == 200 and ok_dl.content == b"stream-bytes"
    assert ok_dl.headers.get("content-length") == str(len(b"stream-bytes"))
    assert ok_dl.headers.get("accept-ranges") == "none"
    (db_mod.ATTACHMENTS_DIR / f"{att_id}.bin").unlink()
    missing_dl = client.get(
        f"/api/attachments/{att_id}",
        headers={"Authorization": f"Bearer {tok_bob}"},
    )
    assert missing_dl.status_code == 404

    # L-2: 群解散/最后成员退群同步删除 attachments 表记录与磁盘 .bin
    grp = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={"name": "临时群", "members": ["alice", "bob"]},
    ).json()
    gid = grp["id"]
    up_grp = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-Group": gid,
        },
        content=b"group-attachment",
    )
    assert up_grp.status_code == 200
    grp_att_id = up_grp.json()["id"]
    assert (db_mod.ATTACHMENTS_DIR / f"{grp_att_id}.bin").is_file()
    assert (
        client.delete(
            f"/api/groups/{gid}/members/me",
            headers={"Authorization": f"Bearer {tok_bob}"},
        ).status_code
        == 200
    )
    leave_r = client.delete(
        f"/api/groups/{gid}/members/me",
        headers={"Authorization": f"Bearer {tok_alice}"},
    )
    assert leave_r.status_code == 200
    assert not (db_mod.ATTACHMENTS_DIR / f"{grp_att_id}.bin").exists()
    with db_mod.get_conn() as conn:
        assert (
            conn.execute(
                "SELECT 1 FROM attachments WHERE id = ?", (grp_att_id,)
            ).fetchone()
            is None
        )

    # L-1 & M-16: 跨私聊/群聊复用相同 msg_id 必须返回 duplicate_conflict，且信封携带 from_device_id
    grp2 = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={"name": "群2", "members": ["alice", "bob"]},
    ).json()
    gid2 = grp2["id"]
    with client.websocket_connect("/ws") as ws_a:
        ws_a.send_text(json.dumps({"type": "auth", "token": tok_alice}))
        assert json.loads(ws_a.receive_text())["type"] == "auth_ok"
        with client.websocket_connect("/ws") as ws_b:
            ws_b.send_text(json.dumps({"type": "auth", "token": tok_bob}))
            assert json.loads(ws_b.receive_text())["type"] == "auth_ok"
            # 先发一条私聊消息（跳过 Bob 上线触发的 presence 广播帧）
            ws_a.send_text(
                json.dumps(
                    {
                        "type": "message",
                        "to": "bob",
                        "id": "same-msg-id-cross-scope",
                        "ciphertext": base64.b64encode(b"dm-ct").decode(),
                    }
                )
            )
            ack_frame = json.loads(ws_a.receive_text())
            while ack_frame["type"] == "presence":
                ack_frame = json.loads(ws_a.receive_text())
            assert ack_frame["type"] == "sent"
            delivered = json.loads(ws_b.receive_text())
            while delivered["type"] == "presence":
                delivered = json.loads(ws_b.receive_text())
            assert delivered["type"] == "message"
            assert delivered["from_device_id"] == 1
            # 复用同一 msg_id 发到群聊 -> 必须报错 duplicate_conflict
            ws_a.send_text(
                json.dumps(
                    {
                        "type": "message",
                        "to": "bob",
                        "group_id": gid2,
                        "id": "same-msg-id-cross-scope",
                        "ciphertext": base64.b64encode(b"grp-ct").decode(),
                    }
                )
            )
            err_frame = json.loads(ws_a.receive_text())
            while err_frame["type"] == "presence":
                err_frame = json.loads(ws_a.receive_text())
            assert err_frame["type"] == "error"
            assert "冲突" in err_frame["detail"]

            # H-1: 仅单向发过一条私聊密文时，绝不得建立 user_contacts
            with db_mod.get_conn() as conn:
                one_way_contacts = conn.execute(
                    "SELECT COUNT(*) FROM user_contacts"
                ).fetchone()[0]
                assert one_way_contacts == 0

            # Bob 回复一条私聊消息后，形成双向往来，才写入 user_contacts
            ws_b.send_text(
                json.dumps(
                    {
                        "type": "message",
                        "to": "alice",
                        "id": "bob-mutual-reply-1",
                        "ciphertext": base64.b64encode(b"reply-ct").decode(),
                    }
                )
            )
            b_ack = json.loads(ws_b.receive_text())
            while b_ack["type"] == "presence" or (
                b_ack["type"] == "message"
                and b_ack.get("id") == "same-msg-id-cross-scope"
            ):
                b_ack = json.loads(ws_b.receive_text())
            assert b_ack["type"] == "sent"
            assert b_ack["id"] == "bob-mutual-reply-1"
            a_recv = json.loads(ws_a.receive_text())
            while a_recv["type"] == "presence":
                a_recv = json.loads(ws_a.receive_text())
            assert a_recv["type"] == "message"

    # Round 7 M-1 & 2c5148d M-1: WS 全部断开后，锁与 epoch 状态必须全部自动回收归零（无内存泄漏）
    assert len(main_mod.messaging.manager._presence_locks) == 0
    assert len(main_mod.messaging.manager._presence_broadcast_locks) == 0
    assert len(main_mod.messaging.manager._presence_epoch) == 0

    # 2c5148d M-2: show_users=false 下建群先拒绝超 MAX_GROUP_MEMBERS（不扣配额），且不截断按真实去重人数计费
    sec_mod.reset_all_rate_limits()
    db_mod.set_server_features(show_users=False, show_online=True)
    r_too_many = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={
            "name": "超限群",
            "members": [f"probe_over_{i}" for i in range(main_mod.MAX_GROUP_MEMBERS + 5)],
        },
    )
    assert r_too_many.status_code == 400
    # 41 个候选成员超过 40 次/5分钟配额上限，必须直接 429（不再被截断为 20）
    r_enum_41 = client.post(
        "/api/groups",
        headers={"Authorization": f"Bearer {tok_alice}"},
        json={
            "name": "探测群",
            "members": [f"probe_enum_{i}" for i in range(41)],
        },
    )
    assert r_enum_41.status_code == 429
    sec_mod.reset_all_rate_limits()

    # 2e31bed M-1 & M-2: 顶号重连保留 _announced_online 防幽灵在线；kick_upgrade_required 锁内复核能力声明防误踢
    import asyncio

    class _DummyWs:
        def __init__(self):
            self.closed_codes = []
            self.sent = []

        async def accept(self):
            pass

        async def send_text(self, text):
            self.sent.append(text)

        async def close(self, code=1000):
            self.closed_codes.append(code)

    async def _check_reconnect_and_upgrade_guard():
        mgr = main_mod.messaging.manager
        uid = 998877
        ws1 = _DummyWs()
        ws2 = _DummyWs()
        await mgr.connect(uid, ws1, username="ghost_check", client_caps=set(), already_accepted=True)
        assert mgr.mark_announced_online(uid, ws1) is True
        # ws2 顶掉 ws1 后未及重新 mark_announced_online 即断开，仍须保留 was_announced=True 以触发离线广播
        old = await mgr.connect(
            uid,
            ws2,
            username="ghost_check",
            client_caps=set(main_mod.messaging.REQUIRED_SCREEN_SECURITY_CAPS),
            already_accepted=True,
        )
        assert old is ws1
        # M-2: ws2 已具备完整屏幕保护能力，kick_upgrade_required 进锁复核后绝不得误踢 ws2
        await main_mod.messaging.kick_upgrade_required(uid, "ghost_check")
        assert mgr.get(uid) is ws2
        assert ws2.closed_codes == []
        went_offline, was_announced = mgr.disconnect(uid, ws2)
        assert went_offline is True
        assert was_announced is True
        mgr._maybe_prune_epoch(uid)

    asyncio.run(_check_reconnect_and_upgrade_guard())

    # fe399ee Low: 剩余配额不足 1 MB 时，无 Content-Length 的弹性预占允许上传更小附件
    orig_quota = main_mod.USER_ATTACHMENT_QUOTA_BYTES
    try:
        main_mod.USER_ATTACHMENT_QUOTA_BYTES = 500 * 1024  # 500 KB < 1 MB step
        ok_el, actual_el = main_mod._reserve_upload_quota_sync(
            8888, main_mod._CHUNKED_QUOTA_STEP_BYTES, min_bytes=1
        )
        assert ok_el is True and actual_el == 500 * 1024
        main_mod._release_upload_quota(8888, actual_el)
    finally:
        main_mod.USER_ATTACHMENT_QUOTA_BYTES = orig_quota

    # M-3: DELETE /api/me/conversations 同步清除 user_contacts 与 user_message_edges
    with db_mod.get_conn() as conn:
        before_contacts = conn.execute("SELECT COUNT(*) FROM user_contacts").fetchone()[0]
        assert before_contacts >= 1
    clr = client.delete(
        "/api/me/conversations",
        headers={"Authorization": f"Bearer {tok_alice}"},
    )
    assert clr.status_code == 200
    with db_mod.get_conn() as conn:
        alice_uid = conn.execute(
            "SELECT id FROM users WHERE username = 'alice'"
        ).fetchone()["id"]
        after_contacts = conn.execute(
            "SELECT COUNT(*) FROM user_contacts WHERE user_a = ? OR user_b = ?",
            (alice_uid, alice_uid),
        ).fetchone()[0]
        after_edges = conn.execute(
            "SELECT COUNT(*) FROM user_message_edges WHERE sender_id = ? OR recipient_id = ?",
            (alice_uid, alice_uid),
        ).fetchone()[0]
        assert after_contacts == 0
        assert after_edges == 0

    # M-3 (v2 audit): WS ack 帧限流校验
    sec_mod.reset_all_rate_limits()
    for _ in range(120):
        assert sec_mod.check_and_record_ws_event(999, "ack") is True
    assert sec_mod.check_and_record_ws_event(999, "ack") is False

    # M-7: delete_user_cascade 同步清理其他用户发往被删用户的 target_user_id 私聊附件
    att_to_bob = client.post(
        "/api/attachments",
        headers={
            "Authorization": f"Bearer {tok_alice}",
            "X-Attachment-Target-User": "bob",
        },
        content=b"dm-attachment-for-bob",
    )
    assert att_to_bob.status_code == 200
    bob_att_id = att_to_bob.json()["id"]
    assert (db_mod.ATTACHMENTS_DIR / f"{bob_att_id}.bin").exists()
    db_mod.delete_user_cascade("bob")
    assert not (db_mod.ATTACHMENTS_DIR / f"{bob_att_id}.bin").exists()
    with db_mod.get_conn() as conn:
        rem = conn.execute(
            "SELECT 1 FROM attachments WHERE id = ?", (bob_att_id,)
        ).fetchone()
        assert rem is None
