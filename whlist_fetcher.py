#!/usr/bin/env python3
"""Whitelist & loader script fetcher for Luau/Roblox script endpoints.

Pure standard-library library and CLI supporting:
- Luarmor (sync + catcat128 request signing)
- Junkie (delivery endpoint extraction + signed CDN download)
- FlowAuth (bootstrapper URL decoding from loader stubs)
- ObscuraVM (keycheck + /k/<id> script fetch)
- Generic multi-hop HTTP URL resolution with Roblox WinInet User-Agent,
  secret-header redaction, retry/backoff, and block-page detection
"""
from __future__ import annotations

import argparse
import base64
import json
import os
from pathlib import Path
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from typing import Any

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "Roblox/WinInet RobloxApp/0.0.0.0 (GlobalDist; RobloxDirectDownload)"
)

LUARMOR_SYNC_URL = "https://sdkapi-public.luarmor.net/sync"
OBSCURA_KEYCHECK_URL = "https://obscuravm.com/api/v1/keycheck"
OBSCURA_LOAD_BASE = "https://obscuravm.com/k/"

JUNKIE_DELIVERY_RE = re.compile(
    r"https://[^\s\"')]+/api/v1/luascripts/(?:delivery|public)/([0-9a-fA-F]{64})((?:[/?][^\s\"')]*)?)"
)

BLOCK_SIGNATURES = (
    "dumper got detected",
    "blocked by",
    "access denied",
    "unauthorized",
    "insufficient permissions",
    "captcha",
    "cloudflare",
    "verify you are human",
    "verification required",
    "your request has been blocked",
    "ip has been banned",
    "not allowed",
)

SECRET_HEADERS = {
    "authorization",
    "cookie",
    "x-api-key",
    "api-key",
    "key",
    "token",
    "catcat128",
    "signature",
    "sig",
    "clientsecret",
    "secret",
}

_M32 = 0xFFFFFFFF


def _u32(val: int) -> int:
    return val & _M32


def luarmor_hash(message: str) -> str:
    """Compute the 128-bit Luarmor request hash (32-char uppercase hex)."""
    p = [1524013928, 62333482, 755453430, 3411017517]
    q = [451, 41992, 38477, 17184]
    raw = message.encode("latin-1")
    length = len(raw)
    pos = 0
    while pos < length:
        t = 0
        for u in range(4):
            idx = pos + u
            if idx < length:
                t += raw[idx] << (8 * u)
        t = _u32(t)
        for x in range(4):
            y = (p[x] ^ t) ^ p[(x + 1) % 4]
            y = _u32(_u32(y << 5) + _u32(y >> 2) + q[x])
            shift = (x * 5) % 32
            y = _u32(y ^ _u32(t >> shift))
            y = _u32(y + p[(x + 2) % 4])
            p[x] = y
        pos += 4
    for x in range(4):
        y = _u32(p[x] + p[(x + 1) % 4]) ^ p[(x + 3) % 4]
        shift = ((x + 1) * 7) % 32
        p[x] = _u32(_u32(y << shift) + _u32(y >> (32 - shift)))
    return "".join(f"{p[x]:08X}" for x in range(4))


def luarmor_sign(key: str, script_id: str, clienttime: int | str) -> str:
    """Sign a Luarmor check_key request for `catcat128` header."""
    return luarmor_hash(f"{key}_cfver1.0_{script_id}_time_{clienttime}")


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req: Any, fp: Any, code: int, msg: str, headers: Any, newurl: str) -> None:
        return None


def http_request(
    url: str,
    *,
    method: str = "GET",
    body: bytes | str | None = None,
    headers: dict[str, str] | None = None,
    follow: bool = False,
    timeout: float = 60.0,
) -> tuple[int | None, dict[str, str], bytes]:
    hdrs: dict[str, str] = {"User-Agent": USER_AGENT, "Accept": "*/*"}
    if headers:
        hdrs.update(headers)
    data = body.encode("utf-8") if isinstance(body, str) else body
    opener = urllib.request.build_opener() if follow else urllib.request.build_opener(_NoRedirect)
    req = urllib.request.Request(url, data=data, headers=hdrs, method=method)
    try:
        with opener.open(req, timeout=timeout) as resp:
            return resp.status, dict(resp.headers), resp.read()
    except urllib.error.HTTPError as exc:
        return exc.code, dict(exc.headers), exc.read()
    except Exception as exc:
        return None, {}, str(exc).encode("utf-8", errors="replace")


def resolve_hwid(hwid: str | None = None, hwid_file: str | Path | None = None) -> str:
    if hwid and hwid.strip():
        return hwid.strip()
    if hwid_file:
        p = Path(hwid_file)
        if p.is_file():
            existing = p.read_text(encoding="utf-8", errors="replace").strip()
            if existing:
                return existing
        generated = str(uuid.uuid4()).upper()
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(generated, encoding="utf-8")
        return generated
    return str(uuid.uuid4()).upper()


def _find_signed_url(raw: bytes) -> str | None:
    text = raw.decode("utf-8", "replace").strip()
    if text.startswith("https://"):
        return text
    try:
        data = json.loads(text)
    except Exception:
        return None
    if isinstance(data, str) and data.startswith(("http://", "https://")):
        return data
    if isinstance(data, dict):
        for key in ("url", "signed_url", "download_url", "cdn_url", "script_url", "link"):
            val = data.get(key)
            if isinstance(val, str) and val.startswith(("http://", "https://")):
                return val
    return None


def _log(msg: str, *, verbose: bool = True) -> None:
    if verbose:
        print(msg, file=sys.stderr, flush=True)


def junkie_fetch_script(
    public_url: str,
    script_key: str,
    *,
    hwid: str | None = None,
    min_bytes: int = 1,
    max_bytes: int = 8_000_000,
    max_attempts: int = 3,
    retry_delay: float = 5.0,
    timeout: float = 60.0,
    verbose: bool = True,
) -> str | None:
    if not public_url or not script_key:
        raise ValueError("public_url and script_key are required for Junkie fetch")
    hw = resolve_hwid(hwid)
    for attempt in range(1, max(1, max_attempts) + 1):
        _log(f"[junkie attempt {attempt}] GET loader: {public_url}", verbose=verbose)
        status, _hdrs, raw = http_request(public_url, follow=True, timeout=timeout)
        delivery_url = None
        if status == 200 and raw:
            m = JUNKIE_DELIVERY_RE.search(raw.decode("utf-8", "replace"))
            if m:
                delivery_url = m.group(0)
        if not delivery_url:
            _log(f"[junkie attempt {attempt}] no delivery URL (status={status})", verbose=verbose)
            if attempt < max_attempts:
                time.sleep(retry_delay)
            continue
        delivery_base = delivery_url.split("?", 1)[0]
        post_url = f"{delivery_base}?v=2&errors=text"
        _log(f"[junkie attempt {attempt}] POST key -> {post_url}", verbose=verbose)
        st2, h2, r2 = http_request(
            post_url,
            method="POST",
            body=script_key.encode("utf-8"),
            headers={"Content-Type": "text/plain", "x-hwid": hw},
            timeout=timeout,
        )
        if st2 == 429:
            try:
                wait = float(h2.get("Retry-After", retry_delay))
            except (TypeError, ValueError):
                wait = retry_delay
            _log(f"[junkie attempt {attempt}] rate limited (429), waiting {wait}s", verbose=verbose)
            if attempt < max_attempts:
                time.sleep(wait)
            continue
        if st2 not in (200, 302, 303, 307, 308):
            _log(f"[junkie attempt {attempt}] key exchange status={st2}", verbose=verbose)
            if attempt < max_attempts:
                time.sleep(retry_delay)
            continue
        signed = h2.get("Location") or _find_signed_url(r2)
        if not signed:
            _log(f"[junkie attempt {attempt}] missing signed URL", verbose=verbose)
            if attempt < max_attempts:
                time.sleep(retry_delay)
            continue
        st3, _h3, body = http_request(signed, follow=True, timeout=timeout)
        if st3 == 200 and body and min_bytes <= len(body) <= max_bytes:
            return body.decode("utf-8", errors="replace")
        _log(f"[junkie attempt {attempt}] script download status={st3} bytes={len(body)}", verbose=verbose)
        if attempt < max_attempts:
            time.sleep(retry_delay)
    return None


def luarmor_fetch_script(
    key: str,
    script_id: str = "",
    *,
    sync_url: str = LUARMOR_SYNC_URL,
    timeout: float = 60.0,
    verbose: bool = True,
) -> str | None:
    if not key:
        raise ValueError("key is required for Luarmor fetch")
    status, _hdrs, raw = http_request(sync_url, follow=True, timeout=timeout)
    if status != 200 or not raw:
        _log(f"[luarmor] sync failed (status={status})", verbose=verbose)
        return None
    try:
        sync = json.loads(raw.decode("utf-8", "replace"))
    except Exception:
        _log("[luarmor] invalid JSON in sync response", verbose=verbose)
        return None
    st = sync.get("st")
    nodes = sync.get("nodes") or []
    if st is None or not nodes:
        _log("[luarmor] sync response missing st or nodes", verbose=verbose)
        return None
    node = str(nodes[0]).rstrip("/") + "/"
    clienttime = int(st)
    check_url = (
        f"{node}check_key?key={urllib.parse.quote(key)}"
        f"&script_id={urllib.parse.quote(script_id)}"
    )
    sig = luarmor_sign(key, script_id, clienttime)
    _log(f"[luarmor] GET {check_url}", verbose=verbose)
    st2, _h2, r2 = http_request(
        check_url,
        follow=True,
        headers={"clienttime": str(clienttime), "catcat128": sig},
        timeout=timeout,
    )
    if st2 != 200:
        _log(f"[luarmor] check_key failed ({st2})", verbose=verbose)
        return None
    text = r2.decode("utf-8", "replace")
    try:
        resp = json.loads(text)
    except Exception:
        if text.startswith("--[[") or "superflow_bytecode" in text or "loadstring" in text:
            return text
        return None
    if isinstance(resp, dict):
        for field in ("script", "data", "content", "lua", "code", "body"):
            val = resp.get(field)
            if isinstance(val, str) and val:
                return val
        for field in ("script_b64", "data_b64", "encoded"):
            val = resp.get(field)
            if isinstance(val, str) and val:
                try:
                    return base64.b64decode(val).decode("utf-8", "replace")
                except Exception:
                    pass
        if resp.get("code") == 0:
            data = resp.get("data")
            if isinstance(data, str) and data:
                return data
            if isinstance(data, dict):
                for field in ("script", "content", "lua", "code"):
                    val = data.get(field)
                    if isinstance(val, str) and val:
                        return val
    return None


def flowauth_decode_byte_string(s: str) -> str:
    out: list[str] = []
    i = 0
    n = len(s)
    while i < n:
        c = s[i]
        if c == "\\" and i + 1 < n and s[i + 1].isdigit():
            j = i + 1
            while j < n and s[j].isdigit() and (j - i - 1) < 3:
                j += 1
            out.append(chr(int(s[i + 1 : j])))
            i = j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def flowauth_extract_bootstrapper_url(loader_text: str) -> str | None:
    m = re.search(r'url\s*=\s*"((?:\\.|[^"\\])*)"', loader_text)
    if m:
        return flowauth_decode_byte_string(m.group(1))
    return None


def flowauth_fetch_script(url: str, *, timeout: float = 60.0, verbose: bool = True) -> str | None:
    if not url:
        raise ValueError("url is required for FlowAuth fetch")
    if "/v1/loaders/" in url:
        _log(f"[flowauth] GET loader: {url}", verbose=verbose)
        st, _h, raw = http_request(url, follow=True, timeout=timeout)
        if st != 200 or not raw:
            _log(f"[flowauth] loader fetch failed ({st})", verbose=verbose)
            return None
        boot_url = flowauth_extract_bootstrapper_url(raw.decode("utf-8", "replace"))
        if not boot_url:
            _log("[flowauth] could not extract bootstrapper URL from loader", verbose=verbose)
            return None
        url = boot_url
    _log(f"[flowauth] GET bootstrapper: {url}", verbose=verbose)
    st2, _h2, raw2 = http_request(url, follow=True, timeout=timeout)
    if st2 != 200 or not raw2:
        _log(f"[flowauth] bootstrapper fetch failed ({st2})", verbose=verbose)
        return None
    return raw2.decode("utf-8", errors="replace")


def obscura_extract_script_id(url: str) -> str | None:
    cleaned = url.strip().rstrip("/")
    m = re.search(r"/scripts/(\d+)$", cleaned)
    if m:
        return m.group(1)
    m = re.search(r"/k/([^/]+)$", cleaned)
    if m:
        return m.group(1)
    if cleaned.isdigit():
        return cleaned
    return None


def obscura_check_key(
    script_id: str,
    key: str = "",
    *,
    hwid: str | None = None,
    keycheck_url: str = OBSCURA_KEYCHECK_URL,
    timeout: float = 60.0,
    verbose: bool = True,
) -> dict[str, Any] | None:
    hw = resolve_hwid(hwid)
    params = urllib.parse.urlencode({"script_id": script_id, "key": key, "hwid": hw, "uid": ""})
    check_url = f"{keycheck_url}?{params}"
    _log(f"[obscura] keycheck: {check_url}", verbose=verbose)
    st, _h, raw = http_request(check_url, follow=True, timeout=timeout)
    if st != 200 or not raw:
        _log(f"[obscura] keycheck failed ({st})", verbose=verbose)
        return None
    try:
        parsed = json.loads(raw.decode("utf-8", "replace"))
        return parsed if isinstance(parsed, dict) else None
    except Exception:
        return None


def obscura_fetch_script(
    url_or_id: str,
    key: str = "",
    *,
    hwid: str | None = None,
    timeout: float = 60.0,
    verbose: bool = True,
) -> str | None:
    script_id = obscura_extract_script_id(url_or_id)
    if not script_id:
        raise ValueError(f"Could not extract Obscura script ID from {url_or_id!r}")
    res = obscura_check_key(script_id, key, hwid=hwid, timeout=timeout, verbose=verbose)
    if res is not None:
        code = str(res.get("code", "UNKNOWN"))
        msg = str(res.get("message", ""))
        _log(f"[obscura] keycheck: code={code} message={msg}", verbose=verbose)
        if code == "SCRIPT_ID_INCORRECT":
            return None
        if key:
            valid = bool(res.get("valid", code == "KEY_VALID"))
            if not valid:
                return None
    load_url = f"{OBSCURA_LOAD_BASE}{script_id}"
    _log(f"[obscura] GET script: {load_url}", verbose=verbose)
    st, _h, raw = http_request(
        load_url,
        follow=True,
        headers={"User-Agent": USER_AGENT, "Accept": "*/*", "Referer": "https://www.roblox.com/"},
        timeout=timeout,
    )
    if st != 200 or not raw:
        return None
    text = raw.decode("utf-8", "replace")
    if "dumper got detected" in text or "blocked by Obscura" in text or "Protected by Obscura" in text:
        _log("[obscura] blocked by runtime anti-tamper check", verbose=verbose)
        return None
    if text.startswith("--") or "return" in text[:200] or "loadstring" in text[:200]:
        return text
    return None


def generic_parse_headers(raw: str) -> dict[str, str]:
    headers: dict[str, str] = {}
    if not raw or not raw.strip():
        return headers
    s = raw.strip()
    if s.startswith("{"):
        try:
            data = json.loads(s)
            if isinstance(data, dict):
                return {str(k): str(v) for k, v in data.items()}
        except Exception:
            pass
    for part in re.split(r"[;\n]", s):
        if ":" in part:
            k, v = part.split(":", 1)
            headers[k.strip()] = v.strip()
    return headers


def generic_redact_headers(headers: dict[str, str]) -> dict[str, str]:
    return {
        k: ("***redacted***" if k.lower() in SECRET_HEADERS else v)
        for k, v in headers.items()
    }


def generic_looks_like_script(text: str) -> bool:
    head = text.lstrip()[:300]
    if not head:
        return False
    if head.startswith((
        "return ",
        "local ",
        "function ",
        "--[[",
        "--",
        "loadstring",
        "require ",
        "getgenv",
        "game:",
        "task.",
        "spawn",
        "pcall",
    )):
        return True
    return any(marker in head for marker in ("loadstring", "getgenv", "game:", "task.wait"))


def generic_extract_url(text: str, regex: str = "") -> str | None:
    if regex:
        m = re.search(regex, text)
        return m.group(1).strip() if m else None
    try:
        data = json.loads(text)
        if isinstance(data, dict):
            for key in (
                "url",
                "script_url",
                "download_url",
                "cdn_url",
                "script",
                "link",
                "bootstrapper",
                "bootstrapper_url",
            ):
                val = data.get(key)
                if isinstance(val, str) and val.startswith(("http://", "https://")):
                    return val
    except Exception:
        pass
    candidates = re.findall(r"https?://[^\s\"'<>\\)\]}]+", text)
    if not candidates:
        return None
    preferred = [
        u
        for u in candidates
        if re.search(r"(script|lua|asset|download|get|\.lua|bootstrapper)", u)
    ]
    return preferred[0] if preferred else candidates[0]


def generic_fetch_from_url(
    entry_url: str,
    *,
    method: str = "GET",
    headers: dict[str, str] | None = None,
    body: bytes | str | None = None,
    extract_regex: str = "",
    max_hops: int = 3,
    retries: int = 2,
    retry_delay: float = 3.0,
    timeout: float = 60.0,
    min_bytes: int = 0,
    max_bytes: int = 0,
    verbose: bool = True,
) -> tuple[str | None, str | None]:
    current = entry_url
    hdrs = headers or {}
    for hop in range(max_hops + 1):
        _log(f"[generic] hop {hop}/{max_hops}: {current}", verbose=verbose)
        if hdrs:
            _log(f"[generic] headers: {generic_redact_headers(hdrs)}", verbose=verbose)
        status, rheaders, raw, ok = None, {}, b"", False
        for attempt in range(1, retries + 2):
            status, rheaders, raw = http_request(
                current,
                method=method,
                body=body,
                headers=hdrs,
                follow=True,
                timeout=timeout,
            )
            if status == 200 and raw:
                ok = True
                break
            retryable = status is None or status == 429 or (status is not None and status >= 500)
            if retryable and attempt <= retries:
                wait = retry_delay
                if status == 429:
                    try:
                        wait = float(rheaders.get("Retry-After", retry_delay))
                    except (TypeError, ValueError):
                        wait = retry_delay
                _log(f"[generic] status={status}, retrying in {wait}s", verbose=verbose)
                time.sleep(wait)
                continue
            break
        if not ok:
            return None, f"request to {current} failed (status {status})"
        text = raw.decode("utf-8", "replace")
        if not text.strip():
            return None, f"empty body from {current}"
        if len(text) < 4096:
            lowered = text.lower()
            for sig in BLOCK_SIGNATURES:
                if sig in lowered:
                    return None, f"blocked/error page from {current} ({sig!r})"
        if min_bytes and len(text) >= min_bytes and not (max_bytes and len(text) > max_bytes):
            return text, None
        next_url = generic_extract_url(text, extract_regex)
        if next_url and next_url != current and hop < max_hops:
            current = next_url
            continue
        if generic_looks_like_script(text):
            if max_bytes and len(text) > max_bytes:
                return None, f"content from {current} exceeds max_bytes={max_bytes}"
            return text, None
        if extract_regex:
            return None, f"extract_regex did not match response from {current}"
        return None, f"no nested URL or script content found at {current}"
    return None, f"exhausted {max_hops + 1} hops without final script"


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Fetch Luau/Roblox scripts from whitelist or multi-hop loader endpoints.",
    )
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--url", help="Generic loader/script URL (comma-separated fallback URLs allowed)")
    mode.add_argument("--junkie-url", help="Junkie public download URL")
    mode.add_argument("--luarmor-key", help="Luarmor license key")
    mode.add_argument("--flowauth-url", help="FlowAuth loader or bootstrapper URL")
    mode.add_argument("--obscura-url", help="ObscuraVM /scripts/<id> or /k/<id> URL or numeric ID")

    ap.add_argument("--script-key", default="", help="Key for Junkie / ObscuraVM (--obscura-url)")
    ap.add_argument("--luarmor-script-id", default="", help="Luarmor script_id")
    ap.add_argument("--hwid", default="", help="Explicit HWID string (default: ephemeral UUID)")
    ap.add_argument("--hwid-file", default="", help="Optional path to persist/read HWID")
    ap.add_argument("--method", default="GET", help="HTTP method for --url (default: GET)")
    ap.add_argument("--headers", default="", help="JSON or 'K: V; ...' headers for --url")
    ap.add_argument("--body", default="", help="Request body for --url")
    ap.add_argument("--extract-regex", default="", help="Capture-group regex to extract nested URL for --url")
    ap.add_argument("--max-hops", type=int, default=3, help="Max redirect/nested-URL hops for --url (default: 3)")
    ap.add_argument("--retries", type=int, default=2, help="Retries on 429/5xx/network errors (default: 2)")
    ap.add_argument("--max-attempts", type=int, default=3, help="Max Junkie fetch attempts (default: 3)")
    ap.add_argument("--timeout", type=float, default=60.0, help="Per-request timeout seconds (default: 60)")
    ap.add_argument("--min-bytes", type=int, default=0, help="Minimum expected response bytes")
    ap.add_argument("--max-bytes", type=int, default=0, help="Maximum allowed response bytes (0 = no cap)")
    ap.add_argument("-o", "--output", default="", help="Output file path (prints to stdout if omitted)")
    ap.add_argument("-q", "--quiet", action="store_true", help="Suppress progress logs on stderr")
    return ap


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    verbose = not args.quiet
    hwid = resolve_hwid(args.hwid or None, args.hwid_file or None)
    script: str | None = None
    err: str | None = None

    if args.url:
        hdrs = generic_parse_headers(args.headers)
        for entry in [u.strip() for u in args.url.split(",") if u.strip()]:
            script, err = generic_fetch_from_url(
                entry,
                method=args.method.upper(),
                headers=hdrs,
                body=args.body or None,
                extract_regex=args.extract_regex,
                max_hops=args.max_hops,
                retries=args.retries,
                timeout=args.timeout,
                min_bytes=args.min_bytes,
                max_bytes=args.max_bytes,
                verbose=verbose,
            )
            if script is not None:
                break
    elif args.junkie_url:
        if not args.script_key:
            sys.stderr.write("error: --script-key is required with --junkie-url\n")
            return 2
        script = junkie_fetch_script(
            args.junkie_url,
            args.script_key,
            hwid=hwid,
            min_bytes=max(1, args.min_bytes),
            max_bytes=args.max_bytes or 8_000_000,
            max_attempts=args.max_attempts,
            timeout=args.timeout,
            verbose=verbose,
        )
        if script is None:
            err = "Junkie fetch failed"
    elif args.luarmor_key:
        script = luarmor_fetch_script(
            args.luarmor_key,
            args.luarmor_script_id,
            timeout=args.timeout,
            verbose=verbose,
        )
        if script is None:
            err = "Luarmor fetch failed"
    elif args.flowauth_url:
        script = flowauth_fetch_script(args.flowauth_url, timeout=args.timeout, verbose=verbose)
        if script is None:
            err = "FlowAuth fetch failed"
    elif args.obscura_url:
        script = obscura_fetch_script(
            args.obscura_url,
            args.script_key,
            hwid=hwid,
            timeout=args.timeout,
            verbose=verbose,
        )
        if script is None:
            err = "ObscuraVM fetch failed"

    if script is None:
        sys.stderr.write(f"error: {err or 'fetch failed'}\n")
        return 1

    if args.output:
        out_p = Path(args.output)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(script, encoding="utf-8")
        _log(f"saved {len(script)} chars -> {out_p}", verbose=verbose)
    else:
        sys.stdout.write(script)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
