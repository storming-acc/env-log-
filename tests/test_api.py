from __future__ import annotations

import json
import os
import subprocess
import sys
import threading
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import api_server  # noqa: E402


class _MockScriptHost(BaseHTTPRequestHandler):
    def log_message(self, format: str, *args: object) -> None:
        return

    def do_GET(self) -> None:
        if self.path == "/demo.luau":
            body = b'local p = Instance.new("Part")\np.Name = "FromLink"\np.Parent = workspace\nprint(p.Name)\n'
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()


class EnvlogApiTests(unittest.TestCase):
    server: api_server.EnvlogHTTPServer
    thread: threading.Thread
    base_url: str

    @classmethod
    def setUpClass(cls) -> None:
        luau_bin = api_server.resolve_luau_binary()
        cls.server = api_server.EnvlogHTTPServer(
            ("127.0.0.1", 0),
            luau_bin=luau_bin,
            ttl_seconds=120.0,
            allow_private_urls=True,
        )
        port = cls.server.server_address[1]
        cls.base_url = f"http://127.0.0.1:{port}"
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join(timeout=3.0)

    def _req(
        self,
        path: str,
        *,
        method: str = "GET",
        body: bytes | None = None,
        headers: dict[str, str] | None = None,
    ) -> tuple[int, bytes]:
        req = urllib.request.Request(
            self.base_url + path,
            data=body,
            headers=headers or {},
            method=method,
        )
        try:
            with urllib.request.urlopen(req, timeout=15) as resp:
                return resp.status, resp.read()
        except urllib.error.HTTPError as exc:
            return exc.code, exc.read()

    def test_health_and_ui(self) -> None:
        code, raw = self._req("/health")
        self.assertEqual(code, 200)
        data = json.loads(raw.decode("utf-8"))
        self.assertTrue(data["ok"])
        self.assertEqual(data["ttl_seconds"], 120.0)
        self.assertGreater(data["expires_in_seconds"], 0.0)

        code_html, raw_html = self._req("/")
        self.assertEqual(code_html, 200)
        html_str = raw_html.decode("utf-8")
        self.assertIn("envlog HTTP API", html_str)
        self.assertNotIn("127.0.0.1:8000", html_str)

        code_json, raw_json = self._req("/", headers={"Accept": "application/json"})
        self.assertEqual(code_json, 200)
        self.assertEqual(json.loads(raw_json.decode("utf-8"))["service"], "envlog-api")

    def test_run_json_raw_plain_text_and_deobf(self) -> None:
        payload = json.dumps({
            "script": 'local p = Instance.new("Part")\np.Name = "Box"\np.Parent = workspace\nprint(p.Name, 2 + 2)\n',
        }).encode("utf-8")
        code, raw = self._req(
            "/run",
            method="POST",
            body=payload,
            headers={"Content-Type": "application/json"},
        )
        self.assertEqual(code, 200)
        res = json.loads(raw.decode("utf-8"))
        self.assertTrue(res["ok"])
        self.assertEqual(res["source_type"], "script")
        self.assertEqual(res["raw_prints"], ["Box\t4"])
        self.assertIn('part.Name = "Box"', res["output"])

        # Raw output mode + plain text format
        code_txt, raw_txt = self._req(
            "/run?mode=raw&format=text",
            method="POST",
            body=b'print("hi_plain")\n',
            headers={"Content-Type": "text/plain"},
        )
        self.assertEqual(code_txt, 200)
        self.assertEqual(raw_txt.decode("utf-8").strip(), "hi_plain")

        # GET /run?script=...&mode=deobf-only
        obf_code = urllib.parse.quote('local s = "\\72\\105"\nprint(s)')
        code_deobf, raw_deobf = self._req(f"/run?script={obf_code}&mode=deobf-only")
        self.assertEqual(code_deobf, 200)
        deobf_res = json.loads(raw_deobf.decode("utf-8"))
        self.assertTrue(deobf_res["ok"])
        self.assertIn('"Hi"', deobf_res["output"])

    def test_github_url_normalization_and_ssrf_guard(self) -> None:
        u1, k1, _ = api_server.normalize_github_url(
            "https://github.com/storming-acc/env-log-/blob/main/README.md"
        )
        self.assertEqual(k1, "github_contents")
        self.assertEqual(u1, "https://api.github.com/repos/storming-acc/env-log-/contents/README.md?ref=main")

        u2, k2, _ = api_server.normalize_github_url(
            "https://raw.githubusercontent.com/owner/repo/refs/heads/main/dir/script.luau"
        )
        self.assertEqual(k2, "github_contents")
        self.assertEqual(u2, "https://api.github.com/repos/owner/repo/contents/dir/script.luau?ref=main")

        u3, k3, hint3 = api_server.normalize_github_url(
            "https://gist.github.com/someuser/deadbeef1234"
        )
        self.assertEqual(k3, "gist_api")
        self.assertEqual(u3, "https://api.github.com/gists/deadbeef1234")
        self.assertIsNone(hint3)

        for blocked in ("http://127.0.0.1:80/a.lua", "http://192.0.2.1/x", "http://localhost/x", "file:///etc/passwd"):
            with self.assertRaises(ValueError):
                api_server.validate_public_url(blocked, allow_private_urls=False)

    def test_run_from_url(self) -> None:
        mock_srv = HTTPServer(("127.0.0.1", 0), _MockScriptHost)
        mock_port = mock_srv.server_address[1]
        mock_thread = threading.Thread(target=mock_srv.serve_forever, daemon=True)
        mock_thread.start()
        try:
            body = json.dumps({"url": f"http://127.0.0.1:{mock_port}/demo.luau"}).encode("utf-8")
            code, raw = self._req(
                "/run",
                method="POST",
                body=body,
                headers={"Content-Type": "application/json"},
            )
            self.assertEqual(code, 200)
            res = json.loads(raw.decode("utf-8"))
            self.assertTrue(res["ok"])
            self.assertEqual(res["source_type"], "url")
            self.assertEqual(res["raw_prints"], ["FromLink"])
            self.assertIn('part.Name = "FromLink"', res["output"])
        finally:
            mock_srv.shutdown()
            mock_srv.server_close()
            mock_thread.join(timeout=2.0)

    def test_ttl_auto_shutdown(self) -> None:
        env = os.environ.copy()
        env["LUAU_EXECUTABLE"] = api_server.resolve_luau_binary()
        t0 = time.monotonic()
        proc = subprocess.run(
            [sys.executable, str(ROOT / "api_server.py"), "--host", "127.0.0.1", "--port", "0", "--ttl", "0.8"],
            cwd=str(ROOT),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=8,
            check=False,
        )
        elapsed = time.monotonic() - t0
        self.assertEqual(proc.returncode, 0, msg=f"stderr:\n{proc.stderr}\nstdout:\n{proc.stdout}")
        self.assertGreaterEqual(elapsed, 0.7)
        self.assertIn("Listening on", proc.stdout)
        self.assertIn("Server stopped.", proc.stdout)


if __name__ == "__main__":
    unittest.main()
