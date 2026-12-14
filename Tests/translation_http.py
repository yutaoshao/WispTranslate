"""Serve fixed SSE files over real loopback HTTP and run the translation integration test."""
import functools
import http.server
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading


class FixtureHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".sse": "text/event-stream"}

    def do_GET(self):
        if self.path in ("/json-unsupported", "/json-unrelated"):
            self.send_error(400, "Unsupported response_format" if self.path == "/json-unsupported" else "Unknown model")
            return
        super().do_GET()

    def log_message(self, format, *args):
        pass


def run(test_binary):
    with tempfile.TemporaryDirectory(prefix="wisp-http-") as directory:
        root = Path(directory)
        part = 'data: {"choices":[{"delta":{"content":"你好"}}]}\r\n\r\n'
        (root / "success.sse").write_bytes((
            ": heartbeat\r\n\r\n"
            + part
            + 'data: {"choices":\n'
              'data: [{"delta":{"content":"，世界🌍"}}]}\n\n'
              'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\r\r'
              'data: [DONE]\r\r'
        ).encode())
        for name, content in [("ok", {"translation": "你好", "notes": "ignore"}), ("invalid", {"translation": []})]:
            frame = {"choices": [{"delta": {"content": json.dumps(content)}}]}
            (root / f"json-{name}.sse").write_text(f"data: {json.dumps(frame)}\n\ndata: [DONE]\n\n")
        (root / "incomplete.sse").write_bytes(part.encode())
        (root / "empty.sse").write_text("data: [DONE]\n\n", encoding="utf-8")
        (root / "invalid.sse").write_text("data: malformed JSON\n\n", encoding="utf-8")
        (root / "invalid-utf8.sse").write_bytes(b"data: \xff\n\n")
        (root / "oversized.sse").write_bytes(b"data: " + b"x" * (256 * 1024) + b"\n\n")
        (root / "filtered.sse").write_text(
            part + 'data: {"choices":[{"delta":{},"finish_reason":"content_filter"}]}\n\n',
            encoding="utf-8",
        )
        (root / "plain.txt").write_text("An ordinary text response.", encoding="utf-8")
        (root / "redirect").mkdir()

        handler = functools.partial(FixtureHandler, directory=directory)
        with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            worker = threading.Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                origin = f"http://127.0.0.1:{server.server_port}"
                subprocess.run([test_binary, origin, "-AppleLanguages", "(en)"], check=True,
                               env={**os.environ, "NO_PROXY": "127.0.0.1", "no_proxy": "127.0.0.1"})
            finally:
                server.shutdown()
                worker.join()


if __name__ == "__main__":
    run(sys.argv[1])
