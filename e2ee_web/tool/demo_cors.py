"""Opt in to temporary CORS for this local preview on a template-based chat site."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

SITE = Path("/etc/nginx/sites-available/chat")
ENABLED = Path("/etc/nginx/sites-enabled/chat")
ORIGIN = "http://127.0.0.1:8790"
MARK = "# e2ee-web-local-preview"
BLOCK = r'''    # e2ee-web-local-preview begin
    set $e2ee_preview_origin "";
    set $e2ee_preview_methods "";
    set $e2ee_preview_headers "";
    set $e2ee_preview_method "";
    set $e2ee_preview_vary "";
    set $e2ee_preview_source "";
    if ($uri ~ "^/api/") {
        set $e2ee_preview_vary "Origin";
        set $e2ee_preview_source $http_origin;
    }
    if ($e2ee_preview_source = "http://127.0.0.1:8790") {
        set $e2ee_preview_origin "http://127.0.0.1:8790";
        set $e2ee_preview_methods "GET, POST, DELETE, OPTIONS";
        set $e2ee_preview_headers "Content-Type, Authorization, X-E2EE-Client-Version, X-E2EE-Client-Caps, X-Attachment-Target-User, X-Attachment-Target-Group";
        set $e2ee_preview_method $request_method;
    }
    add_header Access-Control-Allow-Origin $e2ee_preview_origin always;
    add_header Access-Control-Allow-Methods $e2ee_preview_methods always;
    add_header Access-Control-Allow-Headers $e2ee_preview_headers always;
    add_header Vary $e2ee_preview_vary always;
    if ($e2ee_preview_method = OPTIONS) { return 204; }
    # e2ee-web-local-preview end
'''


def render(original, domain, remove):
    clean = original.replace(BLOCK, "")
    if MARK in clean or original.count(BLOCK) > 1:
        raise ValueError("Existing preview block has changed. Inspect manually.")
    if not re.fullmatch(r"[a-z0-9][a-z0-9.-]+", domain):
        raise ValueError("Expected a DNS name")
    # Refuse an unfamiliar layout instead of modifying another virtual host.
    servers = re.split(r"(?m)^[ \t]*server\s*\{", clean)
    if len(servers) != 3:
        raise ValueError("Expected two server blocks in the project's chat template")
    tls = servers[-1]
    if not re.search(r"(?m)^\s*listen\s+443\s+ssl\b", tls) or not re.search(
        rf"(?m)^\s*server_name\s+{re.escape(domain)}\s*;", tls
    ):
        raise ValueError("HTTPS server_name mismatch")
    anchor = "    location = /api/login {"
    if tls.count(anchor) != 1 or "location /api/" not in tls or "location /ws" not in tls:
        raise ValueError("Missing expected chat routes")
    if "access-control-allow-" in tls.lower() or "add_header" in tls.split(anchor)[1]:
        raise ValueError("Existing headers need manual review")
    if remove:
        return clean
    return clean[: -len(tls)] + tls.replace(anchor, BLOCK + anchor)


def run(*args):
    subprocess.run(args, check=True)


def response(domain, path, *options):
    raw = subprocess.check_output([
        "curl", "-sS", "--max-time", "8", "--noproxy", "*",
        "--resolve", f"{domain}:443:127.0.0.1", "-D", "-", "-o", "/dev/null",
        *options, f"https://{domain}{path}",
    ], text=True)
    lines = raw.lower().splitlines()
    return int(lines[0].split()[1]), lines[1:]


def verify(domain):
    requested = {"authorization", "content-type", "x-e2ee-client-version",
                 "x-e2ee-client-caps", "x-attachment-target-user", "x-attachment-target-group"}
    for path, method in [("login", "POST"), ("groups", "GET"),
                         ("attachments", "POST"), ("attachments/" + "0" * 32, "GET"),
                         ("me/conversations", "DELETE")]:
        status, headers = response(
            domain, "/api/" + path,
            "-X", "OPTIONS", "-H", "Origin: " + ORIGIN,
            "-H", "Access-Control-Request-Method: " + method,
            "-H", "Access-Control-Request-Headers: " + ",".join(sorted(requested)),
        )
        values = {k: {v.strip() for v in vs.split(",")}
                  for k, _, vs in (h.partition(":") for h in headers)}
        if (status != 204 or
                [h for h in headers if h.startswith("access-control-allow-origin:")] !=
                ["access-control-allow-origin: " + ORIGIN] or
                method.lower() not in values.get("access-control-allow-methods", set()) or
                not requested <= values.get("access-control-allow-headers", set())):
            raise RuntimeError("Local preflight failed for /api/" + path)
    for origin in ("", "https://example.invalid", ORIGIN):
        options = ("-H", "Origin: " + origin) if origin else ()
        status, headers = response(domain, "/api/me", *options)
        allowed = [h for h in headers if h.startswith("access-control-allow-origin:")]
        expected = ["access-control-allow-origin: " + ORIGIN] if origin == ORIGIN else []
        if status != 401 or allowed != expected:
            raise RuntimeError("Unexpected authentication or CORS response for /api/me")


def replace_site(data):
    with tempfile.NamedTemporaryFile(dir=SITE.parent, delete=False) as output:
        tmp = Path(output.name)
        output.write(data)
    try:
        shutil.copystat(SITE, tmp)
        os.replace(tmp, SITE)
    finally:
        tmp.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("domain")
    parser.add_argument("--remove", action="store_true")
    args = parser.parse_args()
    if (os.geteuid() or SITE.is_symlink() or not ENABLED.is_symlink()
            or not SITE.samefile(ENABLED) or SITE.stat().st_uid):
        raise SystemExit("Run as root on a server using the project's Nginx site layout")
    run("nginx", "-t")
    original = SITE.read_bytes()
    updated = render(original.decode(), args.domain, args.remove).encode()
    if original == updated:
        print("No changes required")
        return
    backup = Path(tempfile.mkdtemp(prefix="chat-cors-", dir="/var/backups")) / "chat"
    shutil.copy2(SITE, backup)
    print("Backup:", backup, flush=True)
    if backup.read_bytes() != original or SITE.read_bytes() != original:
        raise RuntimeError("Site changed during backup")
    replace_site(updated)
    try:
        run("nginx", "-t")
        run("systemctl", "reload", "nginx")
        if not args.remove:
            time.sleep(1)
            verify(args.domain)
    except BaseException:
        if SITE.read_bytes() == updated:
            replace_site(original)
            run("nginx", "-t")
            run("systemctl", "reload", "nginx")
            print("Restored original site")
        raise
    print("Preview CORS removed" if args.remove else "Preview CORS enabled and tested")


if __name__ == "__main__":
    main()
