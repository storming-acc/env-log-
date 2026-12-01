#!/usr/bin/env python3
"""envlog.py: run a Luau/Roblox script against a real (non-symbolic) Roblox API mock.

Runs the target script inside the Luau VM (via the `luau` CLI) with real computed
values for Roblox datatypes (Vector3, CFrame, Color3, UDim2, ...), class inheritance
and default properties, signals/events, and strict sandbox isolation. Unknown Instance
properties still read as nil so scripts and environment-fidelity benchmarks degrade
gracefully instead of crashing or receiving fabricated placeholders.

Needs a `luau` CLI interpreter on PATH (or LUAU_EXECUTABLE=/path/to/luau).

Usage:
  python3 envlog.py script.luau
  python3 envlog.py script.luau --budget 5e8 --timeout 60
  python3 envlog.py script.luau --json
  python3 envlog.py - --raw < snippet.luau
"""
from __future__ import annotations

import argparse
import json
import math
import os
import secrets
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

from deobf import deobfuscate, detect_obfuscator
from deobfuscators import list_deobfuscators, normalize_tool_name

HERE = Path(__file__).resolve().parent

_BYTE_TABLE: list[str] = []
for _b in range(256):
    if _b == 0x5C:  # backslash
        _BYTE_TABLE.append("\\\\")
    elif _b == 0x22:  # quote
        _BYTE_TABLE.append('\\"')
    elif _b == 0x0A:  # \n
        _BYTE_TABLE.append("\\n")
    elif _b == 0x0D:  # \r
        _BYTE_TABLE.append("\\r")
    elif _b == 0x09:  # \t
        _BYTE_TABLE.append("\\t")
    elif 0x20 <= _b <= 0x7E:
        _BYTE_TABLE.append(chr(_b))
    else:
        _BYTE_TABLE.append(f"\\{_b:03d}")


def encode_luau_bytes(raw: bytes) -> str:
    return '"' + "".join(_BYTE_TABLE[b] for b in raw) + '"'


def encode_luau_str(s: str) -> str:
    return encode_luau_bytes(s.encode("utf-8", errors="surrogateescape"))


def find_luau() -> str:
    env_cand = os.environ.get("LUAU_EXECUTABLE")
    if env_cand:
        p = Path(env_cand)
        if p.is_file() and os.access(p, os.X_OK):
            return str(p)
        resolved = shutil.which(env_cand)
        if resolved:
            return resolved
        sys.exit(f"error: LUAU_EXECUTABLE is not executable or not found: {env_cand}")

    for cand in ("luau",):
        path = shutil.which(cand)
        if path:
            return path
    sys.exit("error: no Luau interpreter found (install `luau` or set LUAU_EXECUTABLE=/path/to/luau)")


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Run a Luau script in a real Roblox-API mock and log pseudo-source events"
    )
    ap.add_argument("input", nargs="?", help="Path to .luau/.lua script, or '-' to read from stdin")
    ap.add_argument("--budget", type=float, default=2e8, help="Sandbox operation budget (default: 2e8)")
    ap.add_argument("--timeout", type=float, default=60.0, help="Wall-clock timeout in seconds (default: 60)")
    ap.add_argument("--max-instances", type=int, default=200000, help="Max Instance allocations (default: 200000)")
    ap.add_argument("-O", "--opt", type=int, choices=(0, 1, 2), default=1, help="Luau compiler optimization level (default: 1)")
    ap.add_argument("--json", action="store_true", help="Emit structured JSON output to stdout")
    ap.add_argument("--raw", action="store_true", help="Emit only raw print/warn values")
    ap.add_argument("--filter", default="", help="Comma-separated event kinds to display (e.g. create,set,call,getservice,print,warn,stdlib)")
    ap.add_argument("--log-reads", action="store_true", help="Also log Instance property reads")
    ap.add_argument("--log-unknown", action="store_true", help="Include unknown Instance property accesses in SUMMARY")
    ap.add_argument("--no-summary", action="store_true", help="Suppress SUMMARY output on stderr")
    ap.add_argument("--strict-exit", action="store_true", help="Exit with code 1 if the script throws a runtime error")
    ap.add_argument("--strict-members", action="store_true", help="Error on unknown Instance member accesses (Roblox strict mode)")
    ap.add_argument("--trace-stdlib", action="store_true", help="Wrap key stdlib decoders (string.char/sub, table.concat/unpack, tostring, tonumber, select) under debug.info [C] masking and log decoded constants")
    exec_group = ap.add_mutually_exclusive_group()
    exec_group.add_argument("--executor", dest="executor", action="store_true", help="Enable Roblox executor (UNC) globals and in-memory virtual FS (default)")
    exec_group.add_argument("--no-executor", dest="executor", action="store_false", help="Run in standard Roblox client mode without executor globals")
    ap.set_defaults(executor=True)
    ap.add_argument("--executor-name", default="Wave", help="Executor name returned by identifyexecutor()/getexecutorname() (default: Wave)")
    ap.add_argument("--deobf", action="store_true", help="Apply static deobfuscation passes (Luraph/Moonsec/IronBrew2/77f/Prometheus/Hercules/etc.) before execution")
    ap.add_argument("--deobf-only", action="store_true", help="Run static deobfuscation only and output the simplified Luau source without executing")
    ap.add_argument("--deobf-tool", default=None, help="Select specialized static deobfuscator (auto, generic, luraph, moonsec, moonsec_axom, ib2, ib2_axom, f77, prometheus, prom_axom, promdeobf, clyde, hercules, ironveil, luaobfuscator, moonveil, snowveil, voltfuscator, wynfuscate, arcway, luau_vm_v3)")
    ap.add_argument("--list-deobfs", action="store_true", help="List available integrated static deobfuscators and exit")
    ap.add_argument("--detect-obf", action="store_true", help="Detect obfuscator signatures and report metadata without executing")
    ap.add_argument("--no-rename", action="store_true", help="Keep original confusable identifier names during --deobf/--deobf-only")
    return ap


def run_envlog(args: argparse.Namespace) -> int:
    if getattr(args, "list_deobfs", False):
        try:
            luau_bin: str | None = find_luau()
        except SystemExit:
            luau_bin = None
        tools = list_deobfuscators(luau_bin=luau_bin)
        if args.json:
            sys.stdout.write(json.dumps({"deobfuscators": tools}, indent=2) + "\n")
        else:
            for t in tools:
                status = "ready" if t["available"] else "missing-runtime"
                sys.stdout.write(f"{t['id']:14s} [{t['engine']:11s}] ({status})  {t['name']}: {t['description']}\n")
        return 0

    if not args.input:
        sys.stderr.write("error: input file (or '-') is required unless --list-deobfs is specified\n")
        return 2

    if not math.isfinite(args.budget) or args.budget < 0:
        sys.stderr.write(f"error: invalid --budget: {args.budget}\n")
        return 2
    if not math.isfinite(args.timeout) or args.timeout <= 0:
        sys.stderr.write(f"error: invalid --timeout: {args.timeout}\n")
        return 2
    if args.max_instances < 0:
        sys.stderr.write(f"error: invalid --max-instances: {args.max_instances}\n")
        return 2

    if args.input == "-":
        raw_source = sys.stdin.buffer.read()
        display_name = "stdin"
    else:
        src = Path(args.input)
        if not src.is_file():
            sys.stderr.write(f"error: file not found: {src}\n")
            return 1
        raw_source = src.read_bytes()
        display_name = src.name

    text_source = raw_source.decode("utf-8", errors="surrogateescape")

    if args.detect_obf:
        det = detect_obfuscator(text_source)
        if args.json:
            sys.stdout.write(
                json.dumps(
                    {
                        "obfuscators": det.obfuscators,
                        "confidence": det.confidence,
                        "signatures": det.signatures,
                        "is_vm_obfuscated": det.is_vm_obfuscated,
                    },
                    indent=2,
                )
                + "\n"
            )
        else:
            obf_str = ", ".join(det.obfuscators) if det.obfuscators else "none"
            sys.stdout.write(f"obfuscators={obf_str}\n")
            sys.stdout.write(f"confidence={det.confidence}\n")
            sys.stdout.write(f"vm_obfuscated={'true' if det.is_vm_obfuscated else 'false'}\n")
            for sig in det.signatures:
                sys.stdout.write(f"signature: {sig}\n")
        return 0

    deobf_result = None
    if args.deobf or args.deobf_only or args.deobf_tool is not None:
        try:
            luau_bin = find_luau()
        except (FileNotFoundError, SystemExit):
            luau_bin = None
        try:
            deobf_result = deobfuscate(
                text_source,
                rename_vars=not args.no_rename,
                luau_bin=luau_bin,
                tool=args.deobf_tool,
            )
        except Exception as exc:
            sys.stderr.write(f"error: deobfuscation failed: {exc}\n")
            return 1
        raw_source = deobf_result.source.encode("utf-8", errors="surrogateescape")

    if args.deobf_only:
        assert deobf_result is not None
        det = deobf_result.detection
        if args.json:
            sys.stdout.write(
                json.dumps(
                    {
                        "obfuscators": det.obfuscators,
                        "confidence": det.confidence,
                        "signatures": det.signatures,
                        "is_vm_obfuscated": det.is_vm_obfuscated,
                        "tool_used": deobf_result.tool_used,
                        "passes": deobf_result.passes_applied,
                        "unwrapped_layers": deobf_result.unwrapped_layers,
                        "extracted_strings": deobf_result.extracted_strings,
                        "source": deobf_result.source,
                    },
                    indent=2,
                )
                + "\n"
            )
        else:
            sys.stdout.write(deobf_result.source)
            if not args.no_summary:
                obf_str = ",".join(det.obfuscators) if det.obfuscators else "none"
                passes_str = ",".join(deobf_result.passes_applied) if deobf_result.passes_applied else "none"
                tool_part = f"\ttool={deobf_result.tool_used}" if deobf_result.tool_used else ""
                sys.stderr.write(
                    f"DEOBF\tobfuscators={obf_str}\tconfidence={det.confidence}\tvm={str(det.is_vm_obfuscated).lower()}\tlayers={deobf_result.unwrapped_layers}{tool_part}\tpasses={passes_str}\n"
                )
        return 0

    luau = find_luau()
    marker = f"__ENVLOG_{secrets.token_hex(8)}__"
    filter_kinds = {k.strip() for k in args.filter.split(",") if k.strip()}

    with tempfile.TemporaryDirectory(prefix="envlog_") as td:
        tmp = Path(td)
        (tmp / ".luaurc").write_text(json.dumps({"aliases": {"envlog": str(HERE)}}), encoding="utf-8")
        (tmp / "payload.luau").write_text(
            "\n".join(
                [
                    "return {",
                    f"\tsource = {encode_luau_bytes(raw_source)},",
                    f"\tname = {encode_luau_str(display_name)},",
                    f"\tbudget = {int(args.budget)},",
                    f"\tmaxInstances = {int(args.max_instances)},",
                    f"\tlogReads = {'true' if args.log_reads else 'false'},",
                    f"\ttrackUnknown = {'true' if (args.json or args.log_unknown) else 'false'},",
                    f"\tstrictMembers = {'true' if args.strict_members else 'false'},",
                    "\temitProtocol = true,",
                    f"\tmarker = {encode_luau_str(marker)},",
                    f"\texecutor = {'true' if args.executor else 'false'},",
                    f"\texecutorName = {encode_luau_str(args.executor_name)},",
                    f"\ttraceStdlib = {'true' if getattr(args, 'trace_stdlib', False) else 'false'},",
                    "}",
                    "",
                ]
            ),
            encoding="utf-8",
        )
        entry = tmp / "entry.luau"
        entry.write_text(
            'local payload = require("./payload")\n'
            'local runTarget = require("@envlog/run_target")\n'
            "runTarget(payload)\n",
            encoding="utf-8",
        )

        cmd = [luau, f"-O{args.opt}", str(entry)]
        stdbuf = shutil.which("stdbuf")
        if stdbuf:
            cmd = [stdbuf, "-oL", *cmd]

        timed_out = False
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        try:
            stdout_data, stderr_data = proc.communicate(timeout=args.timeout)
            returncode = proc.returncode
        except subprocess.TimeoutExpired:
            timed_out = True
            proc.kill()
            stdout_data, stderr_data = proc.communicate()
            returncode = 124

    events: list[dict[str, str]] = []
    load_error: str | None = None
    runtime_error: str | None = None
    summary: dict[str, Any] | None = None
    extra_stdout: list[str] = []

    for line in stdout_data.splitlines():
        if line.startswith(marker):
            payload_str = line[len(marker) :]
            try:
                msg = json.loads(payload_str)
            except json.JSONDecodeError:
                extra_stdout.append(line)
                continue
            mtype = msg.get("type")
            if mtype == "event":
                events.append({"kind": msg.get("kind", ""), "text": msg.get("text", "")})
            elif mtype == "load_error":
                load_error = str(msg.get("error", "unknown load error"))
            elif mtype == "runtime_error":
                runtime_error = str(msg.get("error", "unknown runtime error"))
            elif mtype == "summary":
                summary = msg
        else:
            extra_stdout.append(line)

    if timed_out and runtime_error is None:
        runtime_error = f"timed out after {args.timeout:g}s"

    filtered_events = [e for e in events if not filter_kinds or e["kind"] in filter_kinds]

    if args.json:
        s_obj = summary or {}

        def _as_dict(val: Any) -> dict[str, Any]:
            return val if isinstance(val, dict) else {}

        out_obj: dict[str, Any] = {
            "ok": (load_error is None and runtime_error is None and not timed_out and returncode == 0),
            "timed_out": timed_out,
            "load_error": load_error,
            "runtime_error": runtime_error,
            "events": filtered_events,
            "raw_prints": s_obj.get("rawPrints", []),
            "summary": {
                "events": s_obj.get("events", len(events)),
                "ops": s_obj.get("ops", 0),
                "instances": s_obj.get("instances", 0),
                "classes": _as_dict(s_obj.get("classes")),
                "services": _as_dict(s_obj.get("services")),
                "unknown": _as_dict(s_obj.get("unknown")),
            },
        }
        if deobf_result is not None:
            out_obj["deobf"] = {
                "obfuscators": deobf_result.detection.obfuscators,
                "confidence": deobf_result.detection.confidence,
                "signatures": deobf_result.detection.signatures,
                "is_vm_obfuscated": deobf_result.detection.is_vm_obfuscated,
                "tool_used": deobf_result.tool_used,
                "passes": deobf_result.passes_applied,
                "unwrapped_layers": deobf_result.unwrapped_layers,
                "extracted_strings": deobf_result.extracted_strings,
            }
        sys.stdout.write(json.dumps(out_obj, indent=2) + "\n")
        if timed_out:
            return 124
        if load_error is not None or returncode != 0:
            return 1
        if args.strict_exit and runtime_error is not None:
            return 1
        return 0

    if load_error is not None:
        sys.stdout.write(f"LOAD_ERROR\t{load_error}\n")
        return 1

    if args.raw:
        for line in (summary or {}).get("rawPrints", []):
            sys.stdout.write(line + "\n")
    else:
        for e in filtered_events:
            sys.stdout.write(e["text"] + "\n")
        for extra in extra_stdout:
            sys.stdout.write(extra + "\n")

    if runtime_error is not None:
        sys.stderr.write(f"RUNTIME_ERROR\t{runtime_error}\n")
    if stderr_data.strip():
        sys.stderr.write(stderr_data)

    if not args.no_summary and summary is not None:
        parts = [
            "SUMMARY",
            f"events={summary.get('events', len(events))}",
            f"ops={summary.get('ops', 0)}",
            f"instances={summary.get('instances', 0)}",
        ]
        classes = summary.get("classes") or {}
        for cls in sorted(classes):
            parts.append(f"class:{cls}={classes[cls]}")
        services = summary.get("services") or {}
        for svc in sorted(services):
            parts.append(f"service:{svc}={services[svc]}")
        if args.log_unknown:
            unknown = summary.get("unknown") or {}
            for unk in sorted(unknown):
                parts.append(f"unknown:{unk}={unknown[unk]}")
        sys.stderr.write("\t".join(parts) + "\n")

    if timed_out:
        sys.stderr.write(f"error: timed out after {args.timeout:g}s\n")
        return 124
    if returncode != 0:
        return returncode
    if args.strict_exit and runtime_error is not None:
        return 1
    return 0


def main() -> int:
    ap = build_parser()
    args = ap.parse_args()
    return run_envlog(args)


if __name__ == "__main__":
    sys.exit(main())
