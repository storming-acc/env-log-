#!/usr/bin/env python3
"""Unit tests for whlist_fetcher.py (offline, mocked HTTP transport)."""
from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import whlist_fetcher as wf


class WhitelistFetcherTests(unittest.TestCase):
    def test_luarmor_hash_and_sign_parity(self) -> None:
        self.assertEqual(
            wf.luarmor_hash("test_cfver1.0_abc_time_123"),
            "E13A3372900B6DB0BF954B14057308D2",
        )
        self.assertEqual(
            wf.luarmor_sign("BAfjuLxndwTvMBNiCyqMsXMaTcOqXpcr", "abc", 1739703913),
            "5DFD541D75FA38818DECB162346B532E",
        )

    def test_flowauth_decode_and_extract(self) -> None:
        stub = 'loadstring(game:HttpGet({url="https://example.test/v1/boot\\047loader\\046lua"}.url))()'
        self.assertEqual(
            wf.flowauth_extract_bootstrapper_url(stub),
            "https://example.test/v1/boot/loader.lua",
        )

    def test_obscura_extract_id_and_script_id_incorrect_gate(self) -> None:
        self.assertEqual(wf.obscura_extract_script_id("https://obscuravm.com/scripts/12345/"), "12345")
        self.assertEqual(wf.obscura_extract_script_id("https://obscuravm.com/k/abc_99"), "abc_99")
        self.assertEqual(wf.obscura_extract_script_id("777"), "777")
        self.assertIsNone(wf.obscura_extract_script_id("https://obscuravm.com/"))

        calls: list[str] = []

        def fake_http(url: str, **kwargs):
            calls.append(url)
            return 200, {}, json.dumps({"code": "SCRIPT_ID_INCORRECT", "message": "bad id"}).encode()

        with mock.patch.object(wf, "http_request", side_effect=fake_http):
            res = wf.obscura_fetch_script("https://obscuravm.com/k/999", key="", verbose=False)
        self.assertIsNone(res)
        self.assertEqual(len(calls), 1)
        self.assertIn("keycheck", calls[0])

    def test_generic_helpers_and_multihop(self) -> None:
        hdrs = wf.generic_parse_headers("Authorization: Bearer sec; X-Custom: ok")
        redacted = wf.generic_redact_headers(hdrs)
        self.assertEqual(redacted["Authorization"], "***redacted***")
        self.assertEqual(redacted["X-Custom"], "ok")

        self.assertEqual(
            wf.generic_extract_url('{"script_url": "https://cdn.example/payload.lua"}'),
            "https://cdn.example/payload.lua",
        )
        self.assertTrue(wf.generic_looks_like_script("local a = 1\nprint(a)"))
        self.assertFalse(wf.generic_looks_like_script("<html>403 Forbidden</html>"))

        def fake_http(url: str, **kwargs):
            if url == "https://entry.test/init":
                return 200, {}, b'{"url":"https://cdn.test/final.lua"}'
            if url == "https://cdn.test/final.lua":
                return 200, {}, b'local msg = "fetched"\nprint(msg)'
            return 404, {}, b""

        with mock.patch.object(wf, "http_request", side_effect=fake_http):
            txt, err = wf.generic_fetch_from_url("https://entry.test/init", verbose=False)
        self.assertIsNone(err)
        self.assertEqual(txt, 'local msg = "fetched"\nprint(msg)')

    def test_luarmor_and_junkie_fetch_mocked(self) -> None:
        def fake_luarmor(url: str, **kwargs):
            if url == wf.LUARMOR_SYNC_URL:
                return 200, {}, json.dumps({"st": 1739703913, "nodes": ["https://node.test"]}).encode()
            if "check_key" in url:
                self.assertIn("catcat128", kwargs.get("headers", {}))
                return 200, {}, json.dumps({"script": 'print("luarmor_ok")'}).encode()
            return 404, {}, b""

        with mock.patch.object(wf, "http_request", side_effect=fake_luarmor):
            out = wf.luarmor_fetch_script("KEY123", "SID1", verbose=False)
        self.assertEqual(out, 'print("luarmor_ok")')

        h64 = "a" * 64
        delivery = f"https://api.jnkie.com/api/v1/luascripts/delivery/{h64}"

        def fake_junkie(url: str, **kwargs):
            if url == "https://api.jnkie.com/loader":
                return 200, {}, f'local u = "{delivery}"'.encode()
            if url.startswith(delivery):
                return 200, {}, json.dumps({"signed_url": "https://cdn.jnkie.test/script.lua"}).encode()
            if url == "https://cdn.jnkie.test/script.lua":
                return 200, {}, b'return print("junkie_ok")'
            return 404, {}, b""

        with mock.patch.object(wf, "http_request", side_effect=fake_junkie):
            out_j = wf.junkie_fetch_script(
                "https://api.jnkie.com/loader",
                "my-key",
                hwid="TEST-HWID",
                max_attempts=1,
                verbose=False,
            )
        self.assertEqual(out_j, 'return print("junkie_ok")')


if __name__ == "__main__":
    unittest.main()
