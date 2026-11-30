"""Unified registry, detector, and dispatcher for integrated Lua/Luau deobfuscators."""

from __future__ import annotations

from dataclasses import dataclass, field
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from typing import Any

PKG_DIR = Path(__file__).resolve().parent


@dataclass
class SpecializedResult:
    tool: str
    ok: bool
    source: str = ""
    disasm: str = ""
    luac: bytes | None = None
    metadata: dict[str, Any] = field(default_factory=dict)
    error: str = ""


TOOL_REGISTRY: dict[str, dict[str, str]] = {
    "moonsec": {
        "name": "MoonSec V3",
        "engine": "python",
        "description": "Pure-Python MoonSec V3 static VM devirtualizer -> Lua 5.1 IR/source",
    },
    "ib2": {
        "name": "IronBrew2",
        "engine": "python",
        "description": "Pure-Python IronBrew2 / IB2JS / AztupBrew VM + superop lifter",
    },
    "f77": {
        "name": "77fuscator",
        "engine": "python",
        "description": "Pure-Python 6-layer 77fuscator (XOR/LZ77/VM) static deobfuscator",
    },
    "prometheus": {
        "name": "Prometheus",
        "engine": "node",
        "description": "Prometheus VM, constant-pool & string-encryption solver (Node.js)",
    },
    "promdeobf": {
        "name": "PromDeobf",
        "engine": "node",
        "description": "Offline Prometheus/Luau constant-extraction AST solver (Node.js)",
    },
    "clyde": {
        "name": "Clyde",
        "engine": "node",
        "description": "Clyde obfuscator static AST/VM devirtualizer (Node.js)",
    },
    "hercules": {
        "name": "Hercules",
        "engine": "python",
        "description": "Hercules static payload decoder & VM decompiler (Python)",
    },
    "ironveil": {
        "name": "Ironveil",
        "engine": "node",
        "description": "Ironveil static string/table/control-flow deobfuscator (Node.js)",
    },
    "luaobfuscator": {
        "name": "LuaObfuscator",
        "engine": "node",
        "description": "LuaObfuscator VM reconstructor & disassembler (Node.js)",
    },
    "moonveil": {
        "name": "MoonVeil",
        "engine": "python+luau",
        "description": "MoonVeil v1.4.x devirtualizer & string recovery (requires Luau CLI)",
    },
    "snowveil": {
        "name": "SnowVeil",
        "engine": "node",
        "description": "SnowVeil static VM & macro-stream deobfuscator (Node.js)",
    },
    "arcway": {
        "name": "Arcway",
        "engine": "python",
        "description": "Arcway keyed container & permutation bytecode recovery (Python)",
    },
    "luau_vm_v3": {
        "name": "Luau VM v3",
        "engine": "python",
        "description": "Keyed Luau VM v3 container & control-flow extractor (Python)",
    },
}

TOOL_ALIASES: dict[str, str] = {
    "moonsecv3": "moonsec",
    "moonsec-v3": "moonsec",
    "ironbrew2": "ib2",
    "ironbrew": "ib2",
    "aztupbrew": "ib2",
    "77f": "f77",
    "77fuscator": "f77",
    "deobf77": "f77",
    "pdeobf": "prometheus",
    "wearedevs": "prometheus",
    "prom-deobf": "promdeobf",
    "hercules-deobfuscator": "hercules",
    "luau-vm-v3": "luau_vm_v3",
    "luauvmv3": "luau_vm_v3",
}


def normalize_tool_name(name: str) -> str:
    low = name.strip().lower()
    return TOOL_ALIASES.get(low, low)


def _find_node() -> str | None:
    return shutil.which("node")


def list_deobfuscators(*, luau_bin: str | None = None) -> list[dict[str, Any]]:
    node_bin = _find_node()
    out: list[dict[str, Any]] = []
    for key, meta in TOOL_REGISTRY.items():
        eng = meta["engine"]
        avail = True
        if eng == "node" and not node_bin:
            avail = False
        elif "luau" in eng and not (luau_bin or shutil.which("luau") or os.environ.get("LUAU_EXECUTABLE")):
            avail = False
        out.append({
            "id": key,
            "name": meta["name"],
            "engine": eng,
            "available": avail,
            "description": meta["description"],
        })
    return out


def detect_specialized_tools(source: str) -> list[str]:
    """Return candidate specialized tool IDs ordered from highest-confidence to lowest."""
    cands: list[str] = []

    def add(tid: str) -> None:
        if tid not in cands:
            cands.append(tid)

    # 1. Pure-Python fast exact detectors
    try:
        from .f77.deobf77 import detect_77
        if detect_77(source):
            add("f77")
    except Exception:
        pass

    try:
        from .ib2.ib2_deobf import detect_ib2
        if detect_ib2(source):
            add("ib2")
    except Exception:
        pass

    try:
        from .moonsec.moonsec_deobf import detect_moonsec
        if len(source) > 800 and detect_moonsec(source):
            add("moonsec")
    except Exception:
        pass

    # 2. Hercules
    try:
        import sys
        herc_dir = str(PKG_DIR / "hercules")
        if herc_dir not in sys.path:
            sys.path.insert(0, herc_dir)
        from deobfhercules.payload import is_hercules  # type: ignore[import-not-found]
        if is_hercules(source):
            add("hercules")
    except Exception:
        if re.search(r"Hercules\s+Obfuscator|Protected\s+by\s+Hercules", source, re.I) and len(source) > 600:
            add("hercules")

    # 3. Clyde
    if (
        "clydeprotection" in source.lower()
        or (re.search(r'local\s+_\w+=\(""\)\["\\99\\104', source) and re.search(r'\["\\98\\121\\116\\101"\]', source))
        or (re.search(r"local\s+_dK=\{", source) and "_run(_dK,_dC" in source)
    ):
        add("clyde")

    # 4. Prometheus & PromDeobf (require large wrapped VM / obfuscated payload, not short generic tests)
    if len(source) > 1500 and re.search(
        r"protected\s+(?:with|using)\s+Prometheus|Prometheus\s+Obfuscator|wearedevs\.net/obfuscator",
        source,
        re.I,
    ):
        add("prometheus")
    elif len(source) > 1500 and re.search(r"local\s+v\d+\s*=\s*\{", source) and re.search(r"for\s+v\d+\s*=\s*1\s*,\s*#v\d+", source):
        add("prometheus")
        add("promdeobf")

    # 5. MoonVeil (large serialized VM files; short stubs use fast extract_moonveil_vm_dump)
    if len(source) > 1500 and (
        re.search(r"MoonVeil(?:\s+Obfuscator)?\s+v?[\d.]+", source, re.I)
        or re.search(r"local\s+[\w,\s]+=\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)(?:\s*,\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)){3}", source)
    ):
        add("moonveil")

    # 6. Ironveil
    if (
        "Ironveil" in source
        or (
            re.search(r'\["[A-Za-z0-9+/=]{16,}"\]', source)
            and re.search(r'\[10\]=\(\(', source)
            and re.search(r'\[11\]=\(\(', source)
        )
    ):
        add("ironveil")

    # 7. LuaObfuscator
    if "LuaObfuscator" in source or (
        re.search(r"\b(?:bit32|bit)\.bxor\b", source) and "v_0" in source and "while" in source and len(source) > 4000
    ):
        add("luaobfuscator")

    # 8. Arcway
    if (
        "Arcway" in source
        or (re.search(r"if\s+\w+\(\w+\)\s*~=\s*\d{6,12}\s+then\s+error", source) and re.search(r"\*\s*37\s*\+", source))
    ):
        add("arcway")

    # 9. SnowVeil
    if "SnowVeil" in source or ("bit32.bxor" in source and "2779993861" in source):
        add("snowveil")

    # 10. Luau VM v3
    if re.search(r"luau\s*vm\s*v3", source, re.I) or ("vm_package" in source and "manifest" in source):
        add("luau_vm_v3")

    return cands


def _build_env(*, luau_bin: str | None = None) -> dict[str, str]:
    env = dict(os.environ)
    if luau_bin:
        env.setdefault("LUAU_EXECUTABLE", luau_bin)
        env.setdefault("MOONVEIL_LUAU", luau_bin)
        env["PATH"] = f"{Path(luau_bin).parent}{os.pathsep}{env.get('PATH', '')}"
    return env


def run_deobfuscator(
    tool: str,
    source: str,
    *,
    luau_bin: str | None = None,
    timeout: float = 30.0,
) -> SpecializedResult:
    tid = normalize_tool_name(tool)
    if tid not in TOOL_REGISTRY:
        return SpecializedResult(tool=tid, ok=False, error=f"unknown specialized tool: {tool!r}")

    try:
        if tid == "moonsec":
            from .moonsec.moonsec_deobf import deobfuscate_moonsec
            res = deobfuscate_moonsec(source)
            return SpecializedResult(
                tool=tid,
                ok=bool(res["source"].strip()),
                source=res["source"],
                disasm=res["disasm"],
                luac=res["luac"],
                metadata={"handlers": res.get("handlers", 0)},
            )

        if tid == "ib2":
            from .ib2.ib2_deobf import deobfuscate_ib2
            res = deobfuscate_ib2(source)
            return SpecializedResult(
                tool=tid,
                ok=bool(res["source"].strip()),
                source=res["source"],
                disasm=res["disasm"],
                luac=res["luac"],
                metadata={"xor_key": res.get("xor_key"), "handlers": res.get("handlers", 0)},
            )

        if tid == "f77":
            from .f77.deobf77 import deobfuscate_77
            res = deobfuscate_77(source)
            return SpecializedResult(
                tool=tid,
                ok=bool(res["source"].strip()),
                source=res["source"],
                disasm=res["disasm"],
                luac=res["luac"],
                metadata={
                    "xor_key": res.get("xor_key"),
                    "was_compressed": res.get("was_compressed"),
                    "is_v2": res.get("is_v2"),
                    "recovered_strings": res.get("recovered_strings", []),
                    "report": res.get("report", []),
                },
            )

        if tid == "arcway":
            from . import arcway_deobf
            out = arcway_deobf.deobfuscate(source)
            return SpecializedResult(tool=tid, ok=bool(out.strip()), source=out)

        if tid == "hercules":
            import sys
            herc_dir = str(PKG_DIR / "hercules")
            if herc_dir not in sys.path:
                sys.path.insert(0, herc_dir)
            from deobfhercules import deobfuscate as herc_deob  # type: ignore[import-not-found]
            hres = herc_deob(source)
            if not hres.success or not hres.output.strip():
                return SpecializedResult(tool=tid, ok=False, error=hres.error or f"hercules status={hres.mode}")
            return SpecializedResult(
                tool=tid,
                ok=True,
                source=hres.output,
                metadata={"mode": hres.mode, "stats": hres.stats or {}},
            )

        # CLI-based tools isolated cleanly inside TemporaryDirectory
        env = _build_env(luau_bin=luau_bin)
        with tempfile.TemporaryDirectory(prefix=f"deob_{tid}_") as td:
            tmp = Path(td)
            inp = tmp / "input.lua"
            outp = tmp / "output.lua"
            inp.write_bytes(source.encode("latin-1", errors="replace"))

            if tid in ("prometheus", "promdeobf", "clyde", "ironveil", "luaobfuscator", "snowveil"):
                node_bin = _find_node()
                if not node_bin:
                    return SpecializedResult(tool=tid, ok=False, error="node interpreter not found on PATH")
                if tid == "prometheus":
                    cmd = [node_bin, str(PKG_DIR / "prometheus" / "bin" / "pdeobf.js"), str(inp), "-o", str(outp), "-q"]
                    cwd = PKG_DIR / "prometheus"
                elif tid == "promdeobf":
                    cmd = [node_bin, str(PKG_DIR / "promdeobf" / "main.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "promdeobf"
                elif tid == "clyde":
                    cmd = [node_bin, str(PKG_DIR / "clyde" / "cli.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "clyde"
                elif tid == "ironveil":
                    cmd = [node_bin, str(PKG_DIR / "ironveil" / "index.js"), str(inp), str(outp)]
                    cwd = PKG_DIR / "ironveil"
                elif tid == "luaobfuscator":
                    cmd = [node_bin, str(PKG_DIR / "luaobfuscator" / "index.js"), str(inp), "--out", str(outp)]
                    cwd = PKG_DIR / "luaobfuscator"
                else:  # snowveil
                    cmd = [node_bin, str(PKG_DIR / "snowveil" / "deobf.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "snowveil"

                proc = subprocess.run(cmd, cwd=str(cwd), env=env, capture_output=True, text=True, timeout=timeout)
                # For explicit `--deobf-tool prometheus`, retry with --force if detection failed
                if tid == "prometheus" and proc.returncode == 3:
                    cmd_f = cmd + ["--force"]
                    proc = subprocess.run(cmd_f, cwd=str(cwd), env=env, capture_output=True, text=True, timeout=timeout)
                if proc.returncode != 0 or not outp.is_file():
                    msg = (proc.stderr or proc.stdout).strip()[:400] or f"exit code {proc.returncode}"
                    return SpecializedResult(tool=tid, ok=False, error=msg)
                text = outp.read_text(encoding="utf-8", errors="replace")
                return SpecializedResult(tool=tid, ok=bool(text.strip()), source=text)

            if tid == "moonveil":
                import sys
                cmd = [sys.executable, str(PKG_DIR / "moonveil" / "moonveil_decompile.py"), str(inp), str(outp)]
                proc = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=timeout)
                if outp.is_file() and outp.read_text(encoding="utf-8", errors="replace").strip():
                    text = outp.read_text(encoding="utf-8", errors="replace")
                    disasm_f = tmp / "moonveil_disasm.txt"
                    disasm_txt = disasm_f.read_text(encoding="utf-8", errors="replace") if disasm_f.is_file() else ""
                    return SpecializedResult(tool=tid, ok=True, source=text, disasm=disasm_txt)
                # Fallback to recovered strings if devirtualization was partial
                str_f = tmp / "moonveil_strings.txt"
                if str_f.is_file():
                    strs = [ln for ln in str_f.read_text(encoding="utf-8", errors="replace").splitlines() if not ln.startswith("--")]
                    if strs:
                        return SpecializedResult(
                            tool=tid,
                            ok=True,
                            source="\n".join(f"-- string: {s}" for s in strs) + "\n",
                            metadata={"recovered_strings": strs},
                        )
                msg = (proc.stderr or proc.stdout).strip()[:400] or f"moonveil failed (exit {proc.returncode})"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "luau_vm_v3":
                import json, sys
                out_dir = tmp / "vm3_out"
                cmd = [sys.executable, str(PKG_DIR / "luau_vm_v3" / "deobf_v3.py"), str(inp), "-o", str(out_dir)]
                proc = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=timeout)
                cf = out_dir / "control_flow_lua54.lua"
                rep = out_dir / "report_v3.json"
                if not cf.is_file():
                    msg = (proc.stderr or proc.stdout).strip()[:400] or f"luau_vm_v3 failed (exit {proc.returncode})"
                    return SpecializedResult(tool=tid, ok=False, error=msg)
                meta = json.loads(rep.read_text(encoding="utf-8")) if rep.is_file() else {}
                text = cf.read_text(encoding="utf-8", errors="replace")
                return SpecializedResult(tool=tid, ok=bool(text.strip()), source=text, metadata=meta)

    except subprocess.TimeoutExpired:
        return SpecializedResult(tool=tid, ok=False, error=f"{tid} timed out after {timeout:g}s")
    except Exception as exc:
        return SpecializedResult(tool=tid, ok=False, error=f"{type(exc).__name__}: {exc}")

    return SpecializedResult(tool=tid, ok=False, error=f"unhandled tool: {tid}")


def try_auto_deobfuscate(
    source: str,
    *,
    luau_bin: str | None = None,
    timeout: float = 25.0,
) -> SpecializedResult | None:
    """Detect and run the highest-priority specialized deobfuscator matching `source`."""
    cands = detect_specialized_tools(source)
    for tid in cands:
        res = run_deobfuscator(tid, source, luau_bin=luau_bin, timeout=timeout)
        if res.ok and res.source.strip():
            return res
    return None


__all__ = [
    "SpecializedResult",
    "TOOL_ALIASES",
    "TOOL_REGISTRY",
    "detect_specialized_tools",
    "list_deobfuscators",
    "normalize_tool_name",
    "run_deobfuscator",
    "try_auto_deobfuscate",
]
