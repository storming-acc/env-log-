#!/usr/bin/env python3
"""HTTP API + web UI for running Luau/Roblox scripts or GitHub links through envlog.

Starts a zero-dependency threaded HTTP server bound to 0.0.0.0 that accepts scripts
or links via JSON, plain text, form data, or query params, runs `envlog.py`, returns
the pseudo-source / raw prints / JSON / deobfuscation output, and automatically stops
hosting after TTL seconds (default: 300s = 5 minutes).
"""
from __future__ import annotations

import argparse
import email
import html
import ipaddress
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

from deobfuscators import list_deobfuscators

HERE = Path(__file__).resolve().parent
MAX_INPUT_BYTES = 2 * 1024 * 1024  # 2 MiB cap for scripts and fetched links
DEFAULT_PORT = 8000
DEFAULT_TTL_SECONDS = 300.0
ALLOWED_EGRESS_NOTE = [
    "github.com (blob/raw URLs auto-resolved via api.github.com)",
    "raw.githubusercontent.com (auto-resolved via api.github.com)",
    "gist.github.com / gist.githubusercontent.com (auto-resolved via api.github.com)",
    "api.github.com",
]

_URL_ONLY_RE = re.compile(r"^https?://[^\s]+$", re.IGNORECASE)
_GITHUB_BLOB_RE = re.compile(
    r"^https?://github\.com/([^/]+)/([^/]+)/(?:blob|raw)/(.+)$",
    re.IGNORECASE,
)
_RAW_GITHUB_RE = re.compile(
    r"^https?://raw\.githubusercontent\.com/([^/]+)/([^/]+)/(.+)$",
    re.IGNORECASE,
)
_GIST_RE = re.compile(
    r"^https?://gist\.github\.com/(?:[^/]+/)?([0-9a-fA-F]+)(?:/raw(?:/[^/]+)?(?:/(.+))?)?/?$",
    re.IGNORECASE,
)
_GIST_RAW_RE = re.compile(
    r"^https?://gist\.githubusercontent\.com/[^/]+/([0-9a-fA-F]+)/raw(?:/[0-9a-fA-F]+)?(?:/(.+))?$",
    re.IGNORECASE,
)


def resolve_luau_binary() -> str:
    env_cand = os.environ.get("LUAU_EXECUTABLE")
    if env_cand:
        p = Path(env_cand)
        if p.is_file() and os.access(p, os.X_OK):
            return str(p)
        resolved = shutil.which(env_cand)
        if resolved:
            return resolved
    found = shutil.which("luau")
    if found:
        return found
    fallback = Path("/tmp/build/luau-0.748/luau")
    if fallback.is_file() and os.access(fallback, os.X_OK):
        return str(fallback)
    raise RuntimeError("No Luau interpreter found (set LUAU_EXECUTABLE or install `luau` on PATH)")


def _is_disallowed_ip(ip_str: str) -> bool:
    try:
        ip = ipaddress.ip_address(ip_str)
    except ValueError:
        return True
    if (
        ip.is_private
        or ip.is_loopback
        or ip.is_link_local
        or ip.is_multicast
        or ip.is_reserved
        or ip.is_unspecified
    ):
        return True
    # Block TEST-NET-1 (192.0.2.0/24, includes sandbox metadata IP 192.0.2.1)
    if isinstance(ip, ipaddress.IPv4Address) and ip in ipaddress.ip_network("192.0.2.0/24"):
        return True
    return False


def validate_public_url(url: str, *, allow_private_urls: bool = False) -> None:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme.lower() not in ("http", "https"):
        raise ValueError("Only http:// and https:// URLs are supported")
    host = parsed.hostname
    if not host:
        raise ValueError("URL must include a hostname")
    if allow_private_urls:
        return
    if host.lower() in ("localhost", "localhost.localdomain"):
        raise ValueError("Refusing to fetch localhost URLs")
    try:
        infos = socket.getaddrinfo(host, parsed.port or (443 if parsed.scheme == "https" else 80), type=socket.SOCK_STREAM)
    except socket.gaierror as exc:
        raise ValueError(f"Could not resolve hostname '{host}': {exc}") from exc
    if not infos:
        raise ValueError(f"Could not resolve hostname '{host}'")
    for info in infos:
        sockaddr = info[4]
        if sockaddr:
            addr = sockaddr[0].split("%", 1)[0]
            if _is_disallowed_ip(addr):
                raise ValueError(f"Refusing to fetch non-public address ({addr})")


def normalize_github_url(url: str) -> tuple[str, str, str | None]:
    """Translate GitHub/raw/Gist URLs into api.github.com endpoints reachable from the sandbox.

    Returns (fetch_url, kind, gist_filename_hint).
    kind is one of: 'github_contents', 'gist_api', 'direct'.
    """
    m = _GITHUB_BLOB_RE.match(url)
    if m:
        owner, repo, rest = m.group(1), m.group(2), m.group(3)
        parts = rest.split("/", 1)
        if len(parts) == 2 and parts[0] and parts[1]:
            ref, path = parts[0], parts[1]
            q_ref = urllib.parse.quote(ref, safe="")
            q_path = urllib.parse.quote(path, safe="/")
            return f"https://api.github.com/repos/{owner}/{repo}/contents/{q_path}?ref={q_ref}", "github_contents", None

    m = _RAW_GITHUB_RE.match(url)
    if m:
        owner, repo, rest = m.group(1), m.group(2), m.group(3)
        if rest.startswith("refs/heads/"):
            rest = rest[len("refs/heads/"):]
        elif rest.startswith("refs/tags/"):
            rest = rest[len("refs/tags/"):]
        parts = rest.split("/", 1)
        if len(parts) == 2 and parts[0] and parts[1]:
            ref, path = parts[0], parts[1]
            q_ref = urllib.parse.quote(ref, safe="")
            q_path = urllib.parse.quote(path, safe="/")
            return f"https://api.github.com/repos/{owner}/{repo}/contents/{q_path}?ref={q_ref}", "github_contents", None

    m = _GIST_RAW_RE.match(url)
    if m:
        gist_id, fname = m.group(1), m.group(2)
        return f"https://api.github.com/gists/{gist_id}", "gist_api", urllib.parse.unquote(fname) if fname else None

    m = _GIST_RE.match(url)
    if m:
        gist_id, fname = m.group(1), m.group(2)
        return f"https://api.github.com/gists/{gist_id}", "gist_api", urllib.parse.unquote(fname) if fname else None

    return url, "direct", None


def _pick_gist_file(files: dict[str, Any], filename_hint: str | None) -> tuple[str, str]:
    if not files:
        raise ValueError("Gist contains no files")
    if filename_hint and filename_hint in files:
        entry = files[filename_hint]
        if isinstance(entry, dict) and isinstance(entry.get("content"), str):
            return filename_hint, entry["content"]
    for name, entry in files.items():
        if name.endswith((".luau", ".lua")) and isinstance(entry, dict) and isinstance(entry.get("content"), str):
            return name, entry["content"]
    for name, entry in files.items():
        if isinstance(entry, dict) and isinstance(entry.get("content"), str):
            return name, entry["content"]
    raise ValueError("Could not extract text content from Gist")


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def __init__(self, *, allow_private_urls: bool = False) -> None:
        super().__init__()
        self._allow_private_urls = allow_private_urls

    def redirect_request(self, req: urllib.request.Request, fp: Any, code: int, msg: str, headers: Any, newurl: str) -> urllib.request.Request | None:
        validate_public_url(newurl, allow_private_urls=self._allow_private_urls)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch_script_from_url(
    url: str,
    *,
    timeout: float = 10.0,
    allow_private_urls: bool = False,
) -> tuple[bytes, str, str]:
    """Fetch remote script bytes from a URL, normalizing GitHub/Gist URLs automatically.

    Returns (script_bytes, resolved_url, display_name).
    """
    raw_url = url.strip()
    fetch_url, kind, gist_hint = normalize_github_url(raw_url)
    validate_public_url(fetch_url, allow_private_urls=allow_private_urls)

    headers: dict[str, str] = {"User-Agent": "envlog-api/1.0"}
    if kind == "github_contents":
        headers["Accept"] = "application/vnd.github.raw+json"
    elif kind == "gist_api":
        headers["Accept"] = "application/vnd.github+json"

    opener = urllib.request.build_opener(_SafeRedirectHandler(allow_private_urls=allow_private_urls))
    req = urllib.request.Request(fetch_url, headers=headers)
    try:
        with opener.open(req, timeout=timeout) as resp:
            chunks: list[bytes] = []
            total = 0
            while True:
                chunk = resp.read(65536)
                if not chunk:
                    break
                total += len(chunk)
                if total > MAX_INPUT_BYTES:
                    raise ValueError(f"Remote script exceeds maximum allowed size ({MAX_INPUT_BYTES} bytes)")
                chunks.append(chunk)
            body = b"".join(chunks)
    except urllib.error.HTTPError as exc:
        raise ValueError(f"Remote host returned HTTP {exc.code} for {fetch_url}") from exc
    except urllib.error.URLError as exc:
        raise ValueError(
            f"Could not fetch URL ({exc.reason}). Note: this sandbox allows outbound HTTP only to GitHub hosts "
            f"(github.com, api.github.com, raw.githubusercontent.com, gist.github.com); for other hosts, submit the script body directly."
        ) from exc

    if kind == "gist_api":
        gist_obj = json.loads(body.decode("utf-8", errors="replace"))
        fname, content = _pick_gist_file(gist_obj.get("files") or {}, gist_hint)
        return content.encode("utf-8"), fetch_url, fname

    parsed_path = urllib.parse.urlparse(raw_url).path
    name = Path(parsed_path).name or "remote.luau"
    return body, fetch_url, name


def _parse_bool(val: Any, default: bool) -> bool:
    if val is None:
        return default
    if isinstance(val, bool):
        return val
    if isinstance(val, (int, float)):
        return bool(val)
    if isinstance(val, str):
        low = val.strip().lower()
        if low in ("1", "true", "yes", "on"):
            return True
        if low in ("0", "false", "no", "off", ""):
            return False
    return default


def _parse_float(val: Any, default: float, *, min_val: float, max_val: float) -> float:
    if val is None or val == "":
        return default
    try:
        num = float(val)
    except (TypeError, ValueError):
        return default
    if num != num:
        return default
    return max(min_val, min(max_val, num))


def _parse_int(val: Any, default: int, *, choices: tuple[int, ...] | None = None, min_val: int | None = None, max_val: int | None = None) -> int:
    if val is None or val == "":
        return default
    try:
        num = int(val)
    except (TypeError, ValueError):
        return default
    if choices is not None and num not in choices:
        return default
    if min_val is not None:
        num = max(min_val, num)
    if max_val is not None:
        num = min(max_val, num)
    return num


_NIL_OR_INDEX_ERR_RE = re.compile(r"attempt to (?:call|index) a? ?nil\b", re.IGNORECASE)
_EXEC_METHOD_ERR_RE = re.compile(r"(?:HttpGet|HttpPost|HttpGetAsync|HttpPostAsync|GetObjects)", re.IGNORECASE)
_EXEC_HINT_RE = re.compile(
    r"\b(?:getgenv|getrenv|gethui|getrawmetatable|setrawmetatable|setreadonly|isreadonly|"
    r"hookfunction|hookmetamethod|newcclosure|clonefunction|checkcaller|identifyexecutor|"
    r"getexecutorname|cloneref|Drawing|crypt|writefile|readfile|appendfile|makefolder|"
    r"request|http_request|setclipboard|fireclickdetector|firetouchinterest|firesignal|"
    r"getconnections|getnilinstances|getgc|sethiddenproperty|gethiddenproperty|"
    r"queue_on_teleport|HttpGet|HttpPost|GetObjects|syn|LPH_[A-Z_]+)\b"
)


def resolve_env_mode(opts: dict[str, Any]) -> str:
    env_raw = opts.get("env")
    if isinstance(env_raw, str) and env_raw.strip():
        low = env_raw.strip().lower()
        if low in ("auto", "client-first", "safe"):
            return "auto"
        if low in ("client", "no-executor", "roblox", "sandbox"):
            return "client"
        if low in ("executor", "exec", "unc"):
            return "executor"
    exec_raw = opts.get("executor")
    if exec_raw is not None and exec_raw != "":
        return "executor" if _parse_bool(exec_raw, False) else "client"
    return "auto"


def _looks_like_missing_executor_api(runtime_error: str | None) -> bool:
    if not runtime_error:
        return False
    return bool(_NIL_OR_INDEX_ERR_RE.search(runtime_error) or _EXEC_METHOD_ERR_RE.search(runtime_error))


def _has_executor_hint(raw_source: bytes, runtime_error: str | None) -> bool:
    if runtime_error and _EXEC_METHOD_ERR_RE.search(runtime_error):
        return True
    text = raw_source.decode("utf-8", errors="ignore")
    return bool(_EXEC_HINT_RE.search(text))


def _run_envlog_once(
    raw_source: bytes,
    *,
    luau_bin: str,
    mode: str = "pseudo",
    executor: bool = False,
    executor_name: str = "Wave",
    strict_members: bool = False,
    trace_stdlib: bool = False,
    deobf: bool = False,
    deobf_only: bool = False,
    deobf_tool: str | None = None,
    detect_obf: bool = False,
    log_reads: bool = False,
    log_unknown: bool = False,
    filter_kinds: str = "",
    budget: float = 2e8,
    timeout: float = 15.0,
    opt: int = 1,
    no_rename: bool = False,
) -> dict[str, Any]:
    cmd = [sys.executable, str(HERE / "envlog.py"), "-", "--json"]
    cmd.extend(["--budget", str(int(budget))])
    cmd.extend(["--timeout", str(timeout)])
    cmd.extend(["-O", str(opt)])
    if not executor:
        cmd.append("--no-executor")
    elif executor_name:
        cmd.extend(["--executor-name", executor_name])
    if strict_members:
        cmd.append("--strict-members")
    if trace_stdlib:
        cmd.append("--trace-stdlib")
    if log_reads:
        cmd.append("--log-reads")
    if log_unknown:
        cmd.append("--log-unknown")
    if filter_kinds:
        cmd.extend(["--filter", filter_kinds])
    if no_rename:
        cmd.append("--no-rename")

    m_low = (mode or "pseudo").strip().lower()
    if detect_obf or m_low == "detect":
        cmd.append("--detect-obf")
    elif deobf_only or m_low == "deobf-only":
        cmd.append("--deobf-only")
        if deobf_tool:
            cmd.extend(["--deobf-tool", deobf_tool])
    elif deobf or m_low == "deobf" or deobf_tool:
        cmd.append("--deobf")
        if deobf_tool:
            cmd.extend(["--deobf-tool", deobf_tool])

    proc_env = os.environ.copy()
    proc_env["LUAU_EXECUTABLE"] = luau_bin
    proc = subprocess.run(
        cmd,
        input=raw_source,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=proc_env,
        timeout=timeout + 10.0,
        check=False,
    )

    stdout_text = proc.stdout.decode("utf-8", errors="replace").strip()
    stderr_text = proc.stderr.decode("utf-8", errors="replace").strip()
    if not stdout_text:
        return {
            "ok": False,
            "mode": m_low,
            "output": stderr_text or f"envlog failed with exit code {proc.returncode}",
            "load_error": None,
            "runtime_error": stderr_text or f"envlog exit code {proc.returncode}",
            "timed_out": proc.returncode == 124,
            "events": [],
            "raw_prints": [],
            "summary": {},
        }

    try:
        parsed = json.loads(stdout_text)
    except json.JSONDecodeError:
        return {
            "ok": False,
            "mode": m_low,
            "output": stdout_text,
            "load_error": None,
            "runtime_error": stderr_text or "Invalid JSON from envlog",
            "timed_out": False,
            "events": [],
            "raw_prints": [],
            "summary": {},
        }

    if detect_obf or m_low == "detect":
        obfs = ", ".join(parsed.get("obfuscators") or []) or "none"
        lines = [
            f"obfuscators={obfs}",
            f"confidence={parsed.get('confidence', 0)}",
            f"vm_obfuscated={str(bool(parsed.get('is_vm_obfuscated'))).lower()}",
        ]
        for sig in parsed.get("signatures") or []:
            lines.append(f"signature: {sig}")
        return {
            "ok": True,
            "mode": "detect",
            "output": "\n".join(lines),
            "detection": parsed,
        }

    if deobf_only or m_low == "deobf-only":
        return {
            "ok": True,
            "mode": "deobf-only",
            "output": parsed.get("source", ""),
            "deobf": {k: v for k, v in parsed.items() if k != "source"},
        }

    events = parsed.get("events") or []
    raw_prints = parsed.get("raw_prints") or []
    load_error = parsed.get("load_error")
    runtime_error = parsed.get("runtime_error")

    if load_error is not None:
        output_text = f"LOAD_ERROR\t{load_error}"
    elif m_low == "raw":
        output_text = "\n".join(str(x) for x in raw_prints)
    else:
        lines = [str(e.get("text", "")) for e in events]
        if runtime_error is not None:
            lines.append(f"RUNTIME_ERROR\t{runtime_error}")
        output_text = "\n".join(lines)

    res: dict[str, Any] = {
        "ok": bool(parsed.get("ok")),
        "mode": m_low,
        "output": output_text,
        "events": events,
        "raw_prints": raw_prints,
        "summary": parsed.get("summary") or {},
        "load_error": load_error,
        "runtime_error": runtime_error,
        "timed_out": bool(parsed.get("timed_out")),
        "env_used": "executor" if executor else "client",
        "executor": bool(executor),
        "trace_stdlib": bool(trace_stdlib),
    }
    if "deobf" in parsed:
        res["deobf"] = parsed["deobf"]
    return res


def execute_envlog(
    raw_source: bytes,
    *,
    luau_bin: str,
    mode: str = "pseudo",
    env: str | None = None,
    executor: bool | None = None,
    executor_name: str = "Wave",
    strict_members: bool = False,
    trace_stdlib: bool = False,
    deobf: bool = False,
    deobf_only: bool = False,
    deobf_tool: str | None = None,
    detect_obf: bool = False,
    log_reads: bool = False,
    log_unknown: bool = False,
    filter_kinds: str = "",
    budget: float = 2e8,
    timeout: float = 15.0,
    opt: int = 1,
    no_rename: bool = False,
) -> dict[str, Any]:
    if env is not None:
        env_mode = env
    elif executor is not None:
        env_mode = "executor" if executor else "client"
    else:
        env_mode = "auto"

    m_low = (mode or "pseudo").strip().lower()
    is_static = detect_obf or m_low == "detect" or deobf_only or m_low == "deobf-only"
    use_exec_first = env_mode == "executor"

    res = _run_envlog_once(
        raw_source,
        luau_bin=luau_bin,
        mode=mode,
        executor=use_exec_first,
        executor_name=executor_name,
        strict_members=strict_members,
        trace_stdlib=trace_stdlib,
        deobf=deobf,
        deobf_only=deobf_only,
        deobf_tool=deobf_tool,
        detect_obf=detect_obf,
        log_reads=log_reads,
        log_unknown=log_unknown,
        filter_kinds=filter_kinds,
        budget=budget,
        timeout=timeout,
        opt=opt,
        no_rename=no_rename,
    )

    if (
        not is_static
        and env_mode == "auto"
        and not res.get("ok")
        and res.get("load_error") is None
        and _looks_like_missing_executor_api(res.get("runtime_error"))
    ):
        fallback = _run_envlog_once(
            raw_source,
            luau_bin=luau_bin,
            mode=mode,
            executor=True,
            executor_name=executor_name,
            strict_members=strict_members,
            trace_stdlib=trace_stdlib,
            deobf=deobf,
            deobf_only=deobf_only,
            deobf_tool=deobf_tool,
            detect_obf=detect_obf,
            log_reads=log_reads,
            log_unknown=log_unknown,
            filter_kinds=filter_kinds,
            budget=budget,
            timeout=timeout,
            opt=opt,
            no_rename=no_rename,
        )
        if fallback.get("ok") or _has_executor_hint(raw_source, res.get("runtime_error")):
            res = fallback

    if not is_static:
        res["env_requested"] = env_mode
    return res


def _build_ui_html(public_base: str, ttl_seconds: float) -> str:
    esc_base = html.escape(public_base, quote=True)
    ttl_int = int(round(ttl_seconds))
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>envlog API — Roblox / Luau Sandbox Runner</title>
  <style>
    :root {{
      --bg: #0d1117;
      --panel: #161b22;
      --border: #30363d;
      --text: #e6edf3;
      --muted: #8b949e;
      --accent: #58a6ff;
      --ok: #3fb950;
      --warn: #d29922;
      --err: #f85149;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      padding: 24px;
      background: var(--bg);
      color: var(--text);
      font-family: ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      line-height: 1.5;
    }}
    .wrap {{ max-width: 1020px; margin: 0 auto; display: grid; gap: 18px; }}
    .card {{
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 18px;
    }}
    header {{ display: flex; flex-wrap: wrap; gap: 12px; justify-content: space-between; align-items: center; }}
    h1 {{ margin: 0; font-size: 1.35rem; }}
    h2 {{ margin: 0 0 10px; font-size: 1.05rem; }}
    .badge {{
      display: inline-flex; align-items: center; gap: 6px;
      padding: 4px 10px; border-radius: 999px; font-size: 0.85rem;
      background: #1f2937; border: 1px solid var(--border);
    }}
    .dot {{ width: 8px; height: 8px; border-radius: 50%; background: var(--ok); }}
    .tabs {{ display: flex; gap: 8px; margin-bottom: 12px; }}
    .tab {{
      padding: 6px 12px; border-radius: 6px; border: 1px solid var(--border);
      background: transparent; color: var(--muted); cursor: pointer; font-weight: 600;
    }}
    .tab.active {{ background: #1f6feb22; color: var(--accent); border-color: var(--accent); }}
    textarea, input[type="text"], select {{
      width: 100%; background: #010409; color: var(--text);
      border: 1px solid var(--border); border-radius: 8px;
      padding: 10px 12px; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.9rem;
    }}
    textarea {{ min-height: 180px; resize: vertical; }}
    .row {{ display: flex; flex-wrap: wrap; gap: 12px; margin-top: 12px; align-items: center; }}
    .opt {{ display: flex; align-items: center; gap: 6px; font-size: 0.88rem; color: var(--muted); }}
    button.primary {{
      background: #238636; color: #fff; border: 1px solid #2ea043;
      padding: 9px 18px; border-radius: 8px; font-weight: 600; cursor: pointer;
    }}
    button.primary:disabled {{ opacity: 0.6; cursor: wait; }}
    pre {{
      margin: 0; padding: 12px; background: #010409; border: 1px solid var(--border);
      border-radius: 8px; overflow-x: auto; font-size: 0.86rem; white-space: pre-wrap; word-break: break-word;
    }}
    code {{ font-family: ui-monospace, SFMono-Regular, Menlo, monospace; }}
    .muted {{ color: var(--muted); font-size: 0.88rem; }}
    .hidden {{ display: none; }}
  </style>
</head>
<body>
  <div class="wrap">
    <div class="card">
      <header>
        <div>
          <h1>envlog HTTP API</h1>
          <div class="muted">Run Luau / Roblox scripts or GitHub links in the sandbox and get pseudo-source logs, prints, or deobfuscated code.</div>
        </div>
        <div class="badge" id="ttlBadge"><span class="dot" id="ttlDot"></span><span id="ttlText">Auto-stop in {ttl_int}s</span></div>
      </header>
    </div>

    <div class="card">
      <div class="tabs">
        <button class="tab active" id="tabScript" type="button">Send Script</button>
        <button class="tab" id="tabUrl" type="button">Send Link (GitHub / Gist)</button>
      </div>
      <div id="panelScript">
        <textarea id="scriptInput" spellcheck="false">local p = Instance.new("Part")
p.Name = "Demo"
p.Size = Vector3.new(4, 2, 6)
p.Parent = workspace
print(p.Name, p.Size.X)</textarea>
      </div>
      <div id="panelUrl" class="hidden">
        <input id="urlInput" type="text" placeholder="https://github.com/owner/repo/blob/main/script.luau" />
        <p class="muted" style="margin: 8px 0 0;">Supports GitHub blob/raw URLs, <code>raw.githubusercontent.com</code>, and <code>gist.github.com</code> links.</p>
      </div>

      <div class="row">
        <label class="opt">Mode
          <select id="modeSelect" style="width:auto;padding:5px 8px;">
            <option value="pseudo">pseudo (envlog output)</option>
            <option value="raw">raw (print/warn only)</option>
            <option value="deobf">deobf + run</option>
            <option value="deobf-only">deobf-only</option>
            <option value="detect">detect obfuscator</option>
          </select>
        </label>
        <label class="opt">Env
          <select id="envSelect" style="width:auto;padding:5px 8px;">
            <option value="auto" selected>auto (client first)</option>
            <option value="client">client (--no-executor)</option>
            <option value="executor">executor (--executor)</option>
          </select>
        </label>
        <label class="opt"><input type="checkbox" id="chkTraceStdlib" /> Trace stdlib</label>
        <label class="opt"><input type="checkbox" id="chkStrict" /> Strict members</label>
        <button class="primary" id="runBtn" type="button">Run envlog</button>
      </div>
    </div>

    <div class="card">
      <h2>Output</h2>
      <div id="statusLine" class="muted" style="margin-bottom:8px;">Ready.</div>
      <pre id="outBox">(output will appear here)</pre>
    </div>

    <div class="card">
      <h2>API Tutorial</h2>
      <p class="muted">Endpoint: <code>POST {esc_base}/run</code> (defaults to <code>env="auto"</code>: runs clean Roblox client mode <code>--no-executor</code> first so executor blacklists don't fire, falling back to executor mode only on missing executor APIs. Pass <code>"env":"client"</code> or <code>"env":"executor"</code> to force either, and <code>"trace_stdlib":true</code> to trace stdlib decoders under <code>debug.info</code> <code>[C]</code> masking.)</p>
      <pre><code># 1. Send inline Luau script (JSON)
curl -sS -X POST "{esc_base}/run" \\
  -H "Content-Type: application/json" \\
  -d '{{"script":"local p=Instance.new(\\"Part\\") p.Parent=workspace print(p.Name)"}}'

# 2. Send a GitHub / raw / Gist link (client mode + stdlib decoder tracing)
curl -sS -X POST "{esc_base}/run" \\
  -H "Content-Type: application/json" \\
  -d '{{"url":"https://github.com/owner/repo/blob/main/script.luau","env":"client","trace_stdlib":true}}'

# 3. Get plain text output directly (?format=text)
curl -sS -X POST "{esc_base}/run?format=text" \\
  -H "Content-Type: text/plain" \\
  --data-binary @script.luau</code></pre>
    </div>
  </div>

  <script>
    const tabScript = document.getElementById('tabScript');
    const tabUrl = document.getElementById('tabUrl');
    const panelScript = document.getElementById('panelScript');
    const panelUrl = document.getElementById('panelUrl');
    const runBtn = document.getElementById('runBtn');
    const outBox = document.getElementById('outBox');
    const statusLine = document.getElementById('statusLine');
    const ttlText = document.getElementById('ttlText');
    const ttlDot = document.getElementById('ttlDot');
    let inputMode = 'script';

    function setTab(mode) {{
      inputMode = mode;
      tabScript.classList.toggle('active', mode === 'script');
      tabUrl.classList.toggle('active', mode === 'url');
      panelScript.classList.toggle('hidden', mode !== 'script');
      panelUrl.classList.toggle('hidden', mode !== 'url');
    }}
    tabScript.addEventListener('click', () => setTab('script'));
    tabUrl.addEventListener('click', () => setTab('url'));

    let remaining = {ttl_int};
    function fmtTime(s) {{
      const sec = Math.max(0, Math.floor(s));
      const m = Math.floor(sec / 60);
      const r = sec % 60;
      return m + ':' + String(r).padStart(2, '0');
    }}
    async function syncHealth() {{
      try {{
        const res = await fetch('./health');
        if (!res.ok) throw new Error('offline');
        const data = await res.json();
        remaining = data.expires_in_seconds;
        ttlText.textContent = 'Auto-stop in ' + fmtTime(remaining);
      }} catch (_e) {{
        ttlDot.style.background = 'var(--err)';
        ttlText.textContent = 'Stopped (5m TTL expired)';
      }}
    }}
    setInterval(() => {{
      if (remaining > 0) {{
        remaining = Math.max(0, remaining - 1);
        ttlText.textContent = 'Auto-stop in ' + fmtTime(remaining);
      }}
    }}, 1000);
    setInterval(syncHealth, 15000);
    syncHealth();

    runBtn.addEventListener('click', async () => {{
      runBtn.disabled = true;
      statusLine.textContent = 'Running...';
      const payload = {{
        mode: document.getElementById('modeSelect').value,
        env: document.getElementById('envSelect').value,
        trace_stdlib: document.getElementById('chkTraceStdlib').checked,
        strict_members: document.getElementById('chkStrict').checked,
      }};
      if (inputMode === 'url') {{
        payload.url = document.getElementById('urlInput').value.trim();
      }} else {{
        payload.script = document.getElementById('scriptInput').value;
      }}
      try {{
        const res = await fetch('./run', {{
          method: 'POST',
          headers: {{ 'Content-Type': 'application/json' }},
          body: JSON.stringify(payload),
        }});
        const data = await res.json();
        const envTag = data.env_used ? (' [' + data.env_used + ']') : '';
        statusLine.textContent = res.ok
          ? ((data.ok ? 'OK' : 'Completed with script error') + envTag)
          : ('HTTP ' + res.status + ': ' + (data.error || 'error'));
        outBox.textContent = data.output !== undefined ? data.output : JSON.stringify(data, null, 2);
      }} catch (err) {{
        statusLine.textContent = 'Request failed (server may have reached its 5-minute auto-stop)';
        outBox.textContent = String(err);
      }} finally {{
        runBtn.disabled = false;
      }}
    }});
  </script>
</body>
</html>
"""


class EnvlogHTTPServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(
        self,
        server_address: tuple[str, int],
        *,
        luau_bin: str,
        ttl_seconds: float,
        allow_private_urls: bool = False,
        public_url: str | None = None,
    ) -> None:
        self.luau_bin = luau_bin
        self.ttl_seconds = ttl_seconds
        self.allow_private_urls = allow_private_urls
        self.started_at = time.monotonic()
        self.expires_at = self.started_at + ttl_seconds if ttl_seconds > 0 else None
        self.public_url = public_url
        super().__init__(server_address, EnvlogRequestHandler)

    def expires_in_seconds(self) -> float | None:
        if self.expires_at is None:
            return None
        return max(0.0, round(self.expires_at - time.monotonic(), 2))


class EnvlogRequestHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server: EnvlogHTTPServer

    def log_message(self, format: str, *args: Any) -> None:
        sys.stderr.write(f"[envlog-api] {self.address_string()} - {format % args}\n")
        sys.stderr.flush()

    def _send_headers(self, status: int, content_type: str, length: int) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(length))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Accept, Authorization")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()

    def _send_json(self, status: int, payload: dict[str, Any]) -> None:
        body = (json.dumps(payload, indent=2) + "\n").encode("utf-8")
        self._send_headers(status, "application/json; charset=utf-8", len(body))
        self.wfile.write(body)

    def _send_text(self, status: int, text: str) -> None:
        body = text.encode("utf-8")
        self._send_headers(status, "text/plain; charset=utf-8", len(body))
        self.wfile.write(body)

    def _send_html(self, status: int, html_text: str) -> None:
        body = html_text.encode("utf-8")
        self._send_headers(status, "text/html; charset=utf-8", len(body))
        self.wfile.write(body)

    def _infer_public_base(self) -> str:
        xf_host = self.headers.get("X-Forwarded-Host")
        raw_host = self.headers.get("Host")
        host = xf_host or raw_host
        if host and not (self.server.public_url and host.startswith(("127.0.0.1", "localhost", "0.0.0.0"))):
            proto = self.headers.get("X-Forwarded-Proto") or ("https" if xf_host or "." in host.split(":", 1)[0] and not host.startswith(("127.", "10.", "192.168.")) else "http")
            return f"{proto}://{host}".rstrip("/")
        if self.server.public_url:
            return self.server.public_url.rstrip("/")
        if host:
            proto = self.headers.get("X-Forwarded-Proto") or "http"
            return f"{proto}://{host}".rstrip("/")
        return f"http://127.0.0.1:{self.server.server_address[1]}"

    def do_OPTIONS(self) -> None:
        self._send_headers(204, "text/plain; charset=utf-8", 0)

    def do_GET(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        query = urllib.parse.parse_qs(parsed.query, keep_blank_values=True)

        if path == "/health":
            self._send_json(
                200,
                {
                    "ok": True,
                    "status": "running",
                    "default_env": "auto",
                    "supported_envs": ["auto", "client", "executor"],
                    "luau": self.server.luau_bin,
                    "ttl_seconds": self.server.ttl_seconds,
                    "uptime_seconds": round(time.monotonic() - self.server.started_at, 2),
                    "expires_in_seconds": self.server.expires_in_seconds(),
                    "allowed_egress": ALLOWED_EGRESS_NOTE,
                },
            )
            return

        if path == "/deobfs":
            self._send_json(200, {"deobfuscators": list_deobfuscators(luau_bin=self.server.luau_bin)})
            return

        if path in ("/run", "/api/run", "/envlog"):
            params = {k: v[-1] for k, v in query.items() if v}
            if any(k in params for k in ("script", "code", "source", "url", "link", "input")):
                self._handle_run(params, raw_body=None, content_type="")
                return
            self._send_json(
                400,
                {
                    "ok": False,
                    "error": "Provide ?script=... or ?url=..., or POST JSON/text to /run",
                    "example_post": {"script": "local p = Instance.new('Part') p.Parent = workspace print(p.Name)"},
                },
            )
            return

        if path == "/":
            accept = (self.headers.get("Accept") or "").lower()
            if "application/json" in accept and "text/html" not in accept:
                self._send_json(
                    200,
                    {
                        "service": "envlog-api",
                        "endpoints": {
                            "POST /run": "Execute Luau script or fetch GitHub/Gist link and return envlog output",
                            "GET /run?url=...": "Fetch and run a script URL",
                            "GET /health": "Server status and 5-minute TTL countdown",
                            "GET /deobfs": "List supported static deobfuscators",
                        },
                        "expires_in_seconds": self.server.expires_in_seconds(),
                    },
                )
                return
            self._send_html(200, _build_ui_html(self._infer_public_base(), self.server.ttl_seconds))
            return

        self._send_json(404, {"ok": False, "error": f"Unknown endpoint: {path}"})

    def do_POST(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        if path not in ("/", "/run", "/api/run", "/envlog"):
            self._send_json(404, {"ok": False, "error": f"Unknown endpoint: {path}"})
            return

        query = urllib.parse.parse_qs(parsed.query, keep_blank_values=True)
        params: dict[str, Any] = {k: v[-1] for k, v in query.items() if v}

        try:
            content_length = int(self.headers.get("Content-Length") or "0")
        except ValueError:
            self._send_json(400, {"ok": False, "error": "Invalid Content-Length header"})
            return
        if content_length < 0:
            self._send_json(400, {"ok": False, "error": "Negative Content-Length header"})
            return
        if content_length > MAX_INPUT_BYTES:
            self._send_json(413, {"ok": False, "error": f"Payload exceeds {MAX_INPUT_BYTES} byte limit"})
            return

        raw_body = self.rfile.read(content_length) if content_length > 0 else b""
        ctype = self.headers.get("Content-Type") or ""
        self._handle_run(params, raw_body=raw_body, content_type=ctype)

    def _parse_multipart(self, content_type: str, raw_body: bytes) -> dict[str, Any]:
        header_block = f"Content-Type: {content_type}\r\nMIME-Version: 1.0\r\n\r\n".encode("latin1")
        msg = email.message_from_bytes(header_block + raw_body)
        out: dict[str, Any] = {}
        if not msg.is_multipart():
            return out
        for part in msg.get_payload():
            if not isinstance(part, email.message.Message):
                continue
            disp = part.get("Content-Disposition") or ""
            m_name = re.search(r'name="([^"]+)"', disp)
            if not m_name:
                continue
            field_name = m_name.group(1)
            payload = part.get_payload(decode=True) or b""
            if field_name in ("file", "script", "code", "source") and part.get_filename():
                out["script_bytes"] = payload
            else:
                out[field_name] = payload.decode("utf-8", errors="surrogateescape")
        return out

    def _handle_run(self, query_params: dict[str, Any], *, raw_body: bytes | None, content_type: str) -> None:
        opts: dict[str, Any] = dict(query_params)
        ctype_main = content_type.split(";", 1)[0].strip().lower()
        script_bytes: bytes | None = None

        if raw_body is not None and len(raw_body) > 0:
            if ctype_main == "application/json":
                try:
                    parsed_json = json.loads(raw_body.decode("utf-8"))
                except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                    self._send_json(400, {"ok": False, "error": f"Invalid JSON body: {exc}"})
                    return
                if not isinstance(parsed_json, dict):
                    self._send_json(400, {"ok": False, "error": "JSON body must be an object"})
                    return
                opts.update(parsed_json)
            elif ctype_main == "application/x-www-form-urlencoded":
                form = urllib.parse.parse_qs(raw_body.decode("utf-8", errors="replace"), keep_blank_values=True)
                for k, v in form.items():
                    if v:
                        opts[k] = v[-1]
            elif ctype_main == "multipart/form-data":
                mp = self._parse_multipart(content_type, raw_body)
                if "script_bytes" in mp:
                    script_bytes = mp.pop("script_bytes")
                opts.update(mp)
            else:
                # Treat text/plain or unspecified content-type as raw script or single-line URL
                text_body = raw_body.decode("utf-8", errors="surrogateescape")
                stripped = text_body.strip()
                if _URL_ONLY_RE.match(stripped):
                    opts["url"] = stripped
                else:
                    script_bytes = raw_body

        # Resolve input source (script vs URL)
        url_val = opts.get("url") or opts.get("link")
        script_val = opts.get("script") if opts.get("script") is not None else opts.get("code")
        if script_val is None:
            script_val = opts.get("source")

        if url_val is None and script_val is None and script_bytes is None and opts.get("input") is not None:
            inp = str(opts["input"])
            if _URL_ONLY_RE.match(inp.strip()):
                url_val = inp.strip()
            else:
                script_val = inp

        source_type: str
        resolved_url: str | None = None
        if isinstance(url_val, str) and url_val.strip():
            source_type = "url"
            try:
                script_bytes, resolved_url, _ = fetch_script_from_url(
                    url_val,
                    timeout=10.0,
                    allow_private_urls=self.server.allow_private_urls,
                )
            except ValueError as exc:
                self._send_json(422, {"ok": False, "source_type": "url", "error": str(exc)})
                return
        elif script_bytes is not None:
            source_type = "script"
        elif isinstance(script_val, str):
            source_type = "script"
            script_bytes = script_val.encode("utf-8", errors="surrogateescape")
        else:
            self._send_json(
                400,
                {
                    "ok": False,
                    "error": "Missing script or url. Provide JSON {'script': '...'} or {'url': 'https://...'}, or raw text body.",
                },
            )
            return

        if len(script_bytes) > MAX_INPUT_BYTES:
            self._send_json(413, {"ok": False, "error": f"Script exceeds {MAX_INPUT_BYTES} byte limit"})
            return
        if not script_bytes.strip():
            self._send_json(400, {"ok": False, "error": "Script content is empty"})
            return

        mode = str(opts.get("mode") or "pseudo").strip().lower()
        fmt = str(opts.get("format") or "").strip().lower()
        if not fmt and "text/plain" in (self.headers.get("Accept") or "").lower() and "application/json" not in (self.headers.get("Accept") or "").lower():
            fmt = "text"

        deobf_tool = opts.get("deobf_tool")
        if deobf_tool is not None:
            deobf_tool = str(deobf_tool).strip() or None

        try:
            env_mode = resolve_env_mode(opts)
            result = execute_envlog(
                script_bytes,
                luau_bin=self.server.luau_bin,
                mode=mode,
                env=env_mode,
                executor_name=str(opts.get("executor_name") or "Wave"),
                strict_members=_parse_bool(opts.get("strict_members", opts.get("strict")), False),
                trace_stdlib=_parse_bool(opts.get("trace_stdlib", opts.get("traceStdlib")), False),
                deobf=_parse_bool(opts.get("deobf"), False),
                deobf_only=_parse_bool(opts.get("deobf_only"), False),
                deobf_tool=deobf_tool,
                detect_obf=_parse_bool(opts.get("detect_obf"), False),
                log_reads=_parse_bool(opts.get("log_reads"), False),
                log_unknown=_parse_bool(opts.get("log_unknown"), False),
                filter_kinds=str(opts.get("filter") or ""),
                budget=_parse_float(opts.get("budget"), 2e8, min_val=0.0, max_val=1e9),
                timeout=_parse_float(opts.get("timeout"), 15.0, min_val=0.5, max_val=30.0),
                opt=_parse_int(opts.get("opt"), 1, choices=(0, 1, 2)),
                no_rename=_parse_bool(opts.get("no_rename"), False),
            )
        except subprocess.TimeoutExpired:
            self._send_json(
                504,
                {
                    "ok": False,
                    "source_type": source_type,
                    "resolved_url": resolved_url,
                    "error": "Execution timed out",
                    "expires_in_seconds": self.server.expires_in_seconds(),
                },
            )
            return
        except Exception as exc:
            self._send_json(
                500,
                {
                    "ok": False,
                    "source_type": source_type,
                    "resolved_url": resolved_url,
                    "error": f"Internal execution error: {exc}",
                    "expires_in_seconds": self.server.expires_in_seconds(),
                },
            )
            return

        result["source_type"] = source_type
        if resolved_url is not None:
            result["resolved_url"] = resolved_url
        result["expires_in_seconds"] = self.server.expires_in_seconds()

        if fmt == "text":
            self._send_text(200, (result.get("output") or "") + ("\n" if result.get("output") and not str(result["output"]).endswith("\n") else ""))
            return
        self._send_json(200, result)


def serve(
    *,
    host: str = "0.0.0.0",
    port: int = DEFAULT_PORT,
    ttl_seconds: float = DEFAULT_TTL_SECONDS,
    public_url: str | None = None,
) -> int:
    luau_bin = resolve_luau_binary()
    if not public_url:
        sandbox_id = os.environ.get("E2B_SANDBOX_ID")
        if sandbox_id:
            public_url = f"https://{port}-{sandbox_id}.e2b.app"

    server = EnvlogHTTPServer(
        (host, port),
        luau_bin=luau_bin,
        ttl_seconds=ttl_seconds,
        public_url=public_url,
    )

    actual_port = server.server_address[1]
    shutdown_timer: threading.Timer | None = None
    if ttl_seconds > 0:
        def _auto_stop() -> None:
            sys.stderr.write(f"[envlog-api] TTL ({ttl_seconds:g}s) reached; stopping server.\n")
            sys.stderr.flush()
            server.shutdown()

        shutdown_timer = threading.Timer(ttl_seconds, _auto_stop)
        shutdown_timer.daemon = True
        shutdown_timer.start()

    sys.stdout.write(
        f"[envlog-api] Listening on http://{host}:{actual_port}"
        + (f" (public: {public_url})" if public_url else "")
        + f" | luau={luau_bin} | auto-stop={ttl_seconds:g}s\n"
    )
    sys.stdout.flush()

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        if shutdown_timer is not None:
            shutdown_timer.cancel()
        server.server_close()
    sys.stdout.write("[envlog-api] Server stopped.\n")
    sys.stdout.flush()
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Host the envlog HTTP API with automatic 5-minute shutdown")
    ap.add_argument("--host", default=os.environ.get("HOST", "0.0.0.0"), help="Bind address (default: 0.0.0.0)")
    ap.add_argument("--port", type=int, default=int(os.environ.get("PORT", DEFAULT_PORT)), help="TCP port (default: 8000)")
    ap.add_argument(
        "--ttl",
        type=float,
        default=float(os.environ.get("ENVLOG_API_TTL_SECONDS", DEFAULT_TTL_SECONDS)),
        help="Auto-stop timeout in seconds (default: 300 = 5 minutes; 0 disables)",
    )
    ap.add_argument("--public-url", default=None, help="Explicit public base URL for docs/UI")
    args = ap.parse_args()
    return serve(host=args.host, port=args.port, ttl_seconds=args.ttl, public_url=args.public_url)


if __name__ == "__main__":
    sys.exit(main())
