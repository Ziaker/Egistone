"""Serves docs/art-previews on this computer only, with byte ranges so the videos of the review pages can be scrubbed.

python tools/art/serve_previews.py [port]   then http://localhost:PORT/escolha-carta-2026-12-22/index.html
"""
import http.server
import re
import sys
from functools import partial
from pathlib import Path


class H(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        m = re.match(r'bytes=(\d+)-(\d*)$', self.headers.get('Range', ''))
        p = Path(self.translate_path(self.path))
        if not m or not p.is_file():
            return super().do_GET()
        size = p.stat().st_size
        a, b = int(m[1]), min(int(m[2] or size - 1), size - 1)
        if a > b:
            return self.send_error(416)
        self.send_response(206)
        self.send_header('Content-Type', self.guess_type(str(p)))
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Range', f'bytes {a}-{b}/{size}')
        self.send_header('Content-Length', str(b - a + 1))
        self.end_headers()
        with open(p, 'rb') as f:
            f.seek(a)
            try:
                self.wfile.write(f.read(b - a + 1))
            except ConnectionError:
                pass

    def log_message(self, *a):
        pass


port = int(sys.argv[1]) if len(sys.argv) > 1 else 8793
http.server.ThreadingHTTPServer(('127.0.0.1', port), partial(H, directory=str(Path(__file__).resolve().parents[2] / 'docs' / 'art-previews'))).serve_forever()
