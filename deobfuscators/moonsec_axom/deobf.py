import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
V2_TIMEOUT = 45
V3_TIMEOUT = 45
V3_STEPS = 1_500_000


def detect(src: str) -> str | None:
    head = src[:200000]
    if "MoonSec V3" in head or "_ZSWmDsaqpxPR" in head or "_KRbtOqVmJMLG" in head:
        return "v3"
    if "Protected_by_MoonSecV2" in head or "discord.gg/gQEH2uZxUk" in head:
        return "v2"
    if "MoonSec" in head:
        return "v2"
    return None


def _strip_banner(text: str) -> str:
    s = text.lstrip()
    if s.startswith("--[[") and "Axomic moonsec" in s[:256]:
        end = s.find("]]")
        if end != -1:
            return s[end + 2:].lstrip("\r\n")
    if s.startswith("-- [[") and "Axomic" in s[:256]:
        nl = s.find("\n")
        return s[nl + 1:] if nl != -1 else ""
    return text


def _tidy(text: str) -> str:
    return "\n".join(ln for ln in text.split("\n") if ln.strip() != ";")


def _run(cmd: list[str], timeout: float) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        cmd,
        cwd=HERE,
        timeout=timeout,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
    )


def run_v2(srcpath: str, workdir: str) -> tuple[str | None, dict, str | None]:
    raw_lua = os.path.join(workdir, "raw.lua")
    r = _run([sys.executable, "rundevirtv2static.py", srcpath, workdir, raw_lua], V2_TIMEOUT)
    if r.returncode != 0 or not os.path.isfile(raw_lua):
        lines = (r.stdout or "").strip().splitlines()
        err = [ln for ln in lines if "Error" in ln or "error" in ln or "exceeded" in ln]
        detail = (err[-1] if err else "\n".join(lines[-4:])).strip() or "rundevirtv2static failed"
        return None, {}, f"V2 pipeline stopped: {detail}"

    s = open(raw_lua, encoding="utf-8", errors="replace").read()
    s = s.replace("'discord.gg/gQEH2uZxUk'\n\n\n,nil,nil;", "'discord.gg/gQEH2uZxUk', nil, nil", 1)
    lines = s.split("\n")
    for i, ln in enumerate(lines):
        if ln.strip() == "function(...)":
            lines[i] = "local function devirt(...)"
            break
    lines.append("devirt(...)")
    wrap_lua = os.path.join(workdir, "wrap.lua")
    open(wrap_lua, "w", encoding="utf-8").write("\n".join(lines) + "\n")

    restyled = os.path.join(workdir, "restyled.lua")
    pp = os.path.join(workdir, "pp.lua")
    dce = os.path.join(workdir, "dce.lua")
    final = os.path.join(workdir, "final.lua")

    _run([sys.executable, "optimizeast.py", wrap_lua, restyled], V2_TIMEOUT)
    cur = restyled if os.path.isfile(restyled) else wrap_lua
    _run([sys.executable, "postprocessv2.py", cur, pp], V2_TIMEOUT)
    cur = pp if os.path.isfile(pp) else cur
    _run([sys.executable, "deadcode.py", cur, dce], V2_TIMEOUT)
    cur = dce if os.path.isfile(dce) else cur
    _run([sys.executable, "postprocessv2.py", "--finalize", cur, final], V2_TIMEOUT)
    out = final if os.path.isfile(final) else cur
    code = _strip_banner(_tidy(open(out, encoding="utf-8", errors="replace").read())).strip()
    if not code:
        return None, {}, "V2 pipeline produced empty output"
    return code + "\n", {"version": "v2", "bytes": len(code)}, None


def run_v3(srcpath: str, workdir: str) -> tuple[str | None, dict, str | None]:
    prefix = os.path.join(workdir, "vm")
    events = os.path.join(workdir, "events.json")
    _run([
        sys.executable,
        "v3vmtrace.py",
        srcpath,
        str(V3_STEPS),
        "--wm",
        "--out=" + prefix,
        "--events=" + events,
    ], V3_TIMEOUT)
    payloads = sorted(
        p for p in glob.glob(prefix + ".payload*.lua")
        if re.fullmatch(re.escape(prefix) + r"\.payload\d+\.lua", p)
    )
    if payloads:
        parts = []
        for p in payloads:
            restyled = p + ".restyled.lua"
            _run([sys.executable, "optimizeast.py", p, restyled], V3_TIMEOUT)
            final = p + ".final.lua"
            if os.path.exists(restyled):
                _run([sys.executable, "postprocessv2.py", restyled, final], V3_TIMEOUT)
            src = final if os.path.exists(final) else (restyled if os.path.exists(restyled) else p)
            parts.append(_strip_banner(_tidy(open(src, encoding="latin-1", errors="replace").read())).strip())
        code = "\n\n".join(pt for pt in parts if pt) + "\n"
        if code.strip():
            return code, {"version": "v3", "payloads": len(payloads), "partial": False}, None

    gen = os.path.join(workdir, "vm.emit.lua")
    if os.path.exists(events):
        _run([sys.executable, "v3emit.py", events, gen], V3_TIMEOUT)
    if os.path.exists(gen):
        final = gen + ".final.lua"
        _run([sys.executable, "postprocessv2.py", gen, final], V3_TIMEOUT)
        src = final if os.path.exists(final) else gen
        code = _strip_banner(_tidy(open(src, encoding="utf-8", errors="replace").read())).strip()
        if code:
            return code + "\n", {"version": "v3", "payloads": 0, "partial": True}, None

    return None, {}, "V3 pipeline failed: no payload loaded and event log unavailable"


def main() -> None:
    if len(sys.argv) < 2 or len(sys.argv) > 3:
        sys.stderr.write("usage: python3 deobf.py <input.lua> [output.lua]\n")
        sys.exit(1)

    inpath = os.path.abspath(sys.argv[1])
    if not os.path.isfile(inpath):
        sys.stderr.write(f"file not found: {inpath}\n")
        sys.exit(1)

    if len(sys.argv) == 3:
        outpath = sys.argv[2]
    else:
        base, _ = os.path.splitext(sys.argv[1])
        outpath = base + ".deobf.lua"

    raw = open(inpath, encoding="utf-8", errors="replace").read()
    ver = detect(raw) or "v2"

    workdir = tempfile.mkdtemp(prefix="moonsec_cli_")
    try:
        src = os.path.join(workdir, "input.lua")
        shutil.copy2(inpath, src)
        if ver == "v3":
            code, stats, err = run_v3(src, workdir)
        else:
            code, stats, err = run_v2(src, workdir)
        if err or code is None:
            sys.stderr.write((err or "deobfuscation failed") + "\n")
            sys.exit(1)
        open(outpath, "w", encoding="utf-8").write(code)
        print(f"wrote {outpath} ({ver.upper()}, {len(code)} bytes)")
    finally:
        shutil.rmtree(workdir, ignore_errors=True)


if __name__ == "__main__":
    main()
