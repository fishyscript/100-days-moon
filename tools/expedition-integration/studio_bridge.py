"""Temporary localhost transfer for approved art and native Studio exports."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/expedition-runtime"

class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(OUT), **kwargs)

    def do_POST(self):
        name = self.path.removeprefix("/")
        if not re.fullmatch(r"[A-Za-z0-9_-]+\.(json|rbxm)", name):
            self.send_error(400)
            return
        length = int(self.headers.get("Content-Length", "0"))
        if not 0 < length < 32 * 1024 * 1024:
            self.send_error(413)
            return
        (OUT / name).write_bytes(self.rfile.read(length))
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"saved")

ThreadingHTTPServer(("127.0.0.1", 8766), Handler).serve_forever()
