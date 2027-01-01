"""Serve only the static preview on loopback. No API, proxy or credentials."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import argparse
import os

WEB = Path(__file__).resolve().parents[1] / "build" / "web"
FONT = Path(os.environ.get("WINDIR", "C:/Windows")) / "Fonts/NotoSansSC-VF.ttf"


class Preview(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map,
                      ".wasm": "application/wasm", ".js": "text/javascript"}

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB), **kwargs)

    def send_head(self):
        if self.headers.get("Host") not in {
            f"127.0.0.1:{self.server.server_port}", f"localhost:{self.server.server_port}"
        }:
            self.send_error(403)
            return
        if self.path == "/demo-font.ttf" and FONT.is_file():
            self.send_response(200)
            self.send_header("Content-Type", "font/ttf")
            self.send_header("Content-Length", str(FONT.stat().st_size))
            self.end_headers()
            return FONT.open("rb")
        return super().send_head()

    def list_directory(self, path):
        self.send_error(404)

    def end_headers(self):
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8790)
    parser.add_argument("--check", action="store_true", help="serve browser tests only")
    args = parser.parse_args()
    if args.check:
        WEB = WEB.with_name("check")
    if not (WEB / "index.html").exists():
        parser.error("Build the web demo first.")
    with ThreadingHTTPServer(("127.0.0.1", args.port), Preview) as server:
        print(f"http://127.0.0.1:{server.server_port}/", flush=True)
        server.serve_forever()
