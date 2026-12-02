"""Unified registry, detector, and dispatcher for integrated Lua/Luau deobfuscators."""

from __future__ import annotations

from dataclasses import dataclass, field
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
from typing import Any

PKG_DIR = Path(__file__).resolve().parent
REPO_ROOT = PKG_DIR.parent
REPO_BIN_DIR = REPO_ROOT / "bin"
REPO_LOCAL_BIN_DIR = REPO_BIN_DIR / "local"
VENDOR_DIR = PKG_DIR / "_vendor"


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
    "luraph": {
        "name": "Luraph (v14.x / v15.x)",
        "engine": "node+python+luau",
        "description": "Hybrid Luau-AST + SCCP + live-VM Luraph v14.7-v14.9 / v15 / v15.1 devirtualizer & tracer (best-effort on v15.2)",
    },
    "moonsec": {
        "name": "MoonSec V3",
        "engine": "python",
        "description": "Pure-Python MoonSec V3 static VM devirtualizer -> Lua 5.1 IR/source",
    },
    "moonsec_axom": {
        "name": "MoonSec V2/V3 (AST)",
        "engine": "python",
        "description": "Python/luaparser MoonSec V3 (and V2 table/exec) static devirtualizer",
    },
    "ib2": {
        "name": "IronBrew2",
        "engine": "python",
        "description": "Pure-Python IronBrew2 / IB2JS / AztupBrew VM + superop lifter",
    },
    "ib2_axom": {
        "name": "IronBrew2 / AztupBrew (AST)",
        "engine": "python",
        "description": "Python/luaparser IronBrew2 V2.7.0/2.7.1 & AztupBrew V2.7.2 devirtualizer",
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
    "prom_axom": {
        "name": "Prometheus (Extended AST)",
        "engine": "node",
        "description": "Extended Prometheus / WeAreDevs AST & constant-pool solver (Node.js)",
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
        "engine": "python",
        "description": "LuaObfuscator (ChaoticGood/Evil/VM) pure-Python solver",
    },
    "moonveil": {
        "name": "MoonVeil",
        "engine": "python",
        "description": "MoonVeil v1.0.5–v2.0.26 pure-Python VM/CFF devirtualizer & string recovery (with Luau fallback)",
    },
    "snowveil": {
        "name": "SnowVeil",
        "engine": "node",
        "description": "SnowVeil static VM & macro-stream deobfuscator (Node.js)",
    },
    "voltfuscator": {
        "name": "Voltfuscator",
        "engine": "python",
        "description": "Pure-Python Voltfuscator v8.x static constant/VM decoder",
    },
    "wynfuscate": {
        "name": "wYnFuscate",
        "engine": "python",
        "description": "Pure-Python wYnFuscate VM lifter & bootstrap string extractor",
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
    "luraph_v15": "luraph",
    "luraph_v14": "luraph",
    "lph": "luraph",
    "moonsecv3": "moonsec",
    "moonsec-v3": "moonsec",
    "moonsec2": "moonsec_axom",
    "ironbrew2": "ib2",
    "ironbrew": "ib2",
    "aztupbrew": "ib2",
    "ib2-axom": "ib2_axom",
    "77f": "f77",
    "77fuscator": "f77",
    "deobf77": "f77",
    "pdeobf": "prometheus",
    "wearedevs": "prometheus",
    "prom-axom": "prom_axom",
    "prometheus2": "prom_axom",
    "prom-deobf": "promdeobf",
    "hercules-deobfuscator": "hercules",
    "volt": "voltfuscator",
    "wyn": "wynfuscate",
    "luau-vm-v3": "luau_vm_v3",
    "luauvmv3": "luau_vm_v3",
}


def normalize_tool_name(name: str) -> str:
    low = name.strip().lower()
    return TOOL_ALIASES.get(low, low)


def _find_node() -> str | None:
    return shutil.which("node")


def _ensure_exec(path: Path) -> str:
    if os.name != "nt" and path.is_file() and not os.access(path, os.X_OK):
        try:
            os.chmod(path, 0o755)
        except OSError:
            pass
    return str(path)


def _exe_name(stem: str) -> str:
    return f"{stem}.exe" if os.name == "nt" else stem


def is_android() -> bool:
    if sys.platform == "android" or hasattr(sys, "getandroidapilevel"):
        return True
    if os.environ.get("TERMUX_VERSION") or "com.termux" in os.environ.get("PREFIX", ""):
        return True
    return os.path.exists("/system/bin/linker64") or os.path.exists("/system/bin/linker")


def _host_elf_machines() -> set[int] | None:
    mach = platform.machine().lower()
    if mach in ("x86_64", "amd64", "x64"):
        return {0x3E}
    if mach in ("aarch64", "arm64", "aarch64_be"):
        # 32-bit Termux/ARM userland on a 64-bit kernel reports aarch64 in uname
        if struct.calcsize("P") == 4:
            return {0xB7, 0x28}
        return {0xB7}
    if mach.startswith("armv7") or mach.startswith("armv8") or mach in ("arm", "armhf", "armeabi-v7a"):
        return {0x28}
    if mach in ("i386", "i486", "i586", "i686", "x86", "ia32"):
        return {0x03}
    if mach == "riscv64":
        return {0xF3}
    return None


def is_compatible_binary(path: str | Path) -> bool:
    """Return True if `path` appears runnable on the current OS/arch/ABI."""
    p = Path(path)
    if not p.is_file():
        return False
    if os.environ.get("ENVLOG_SKIP_ARCH_CHECK") == "1":
        return True
    try:
        with p.open("rb") as fh:
            hdr = fh.read(65536)
    except OSError:
        return False

    if not hdr:
        return False
    if hdr.startswith(b"#!"):
        return True

    # Windows PE executable
    if hdr[:2] == b"MZ":
        return os.name == "nt"
    if os.name == "nt":
        return p.suffix.lower() in (".exe", ".bat", ".cmd")

    # Mach-O (macOS)
    if hdr[:4] in (b"\xfe\xed\xfa\xce", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf", b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
        return sys.platform == "darwin"

    # ELF (Linux / Android / BSD)
    if hdr[:4] == b"\x7fELF":
        if sys.platform == "darwin" or len(hdr) < 64:
            return False
        ei_class = hdr[4]
        ei_data = hdr[5]
        if ei_class not in (1, 2) or ei_data not in (1, 2):
            return False
        endian = "<" if ei_data == 1 else ">"
        e_machine = struct.unpack(endian + "H", hdr[18:20])[0]
        allowed = _host_elf_machines()
        if allowed is not None and e_machine not in allowed:
            return False

        if ei_class == 2:
            e_phoff = struct.unpack(endian + "Q", hdr[32:40])[0]
            e_phentsize, e_phnum = struct.unpack(endian + "HH", hdr[54:58])
        else:
            e_phoff = struct.unpack(endian + "I", hdr[28:32])[0]
            e_phentsize, e_phnum = struct.unpack(endian + "HH", hdr[42:46])

        if e_phoff and e_phentsize >= 32 and e_phnum > 0 and e_phoff + e_phnum * e_phentsize <= len(hdr):
            for idx in range(e_phnum):
                off = e_phoff + idx * e_phentsize
                ph = hdr[off : off + e_phentsize]
                p_type = struct.unpack(endian + "I", ph[0:4])[0]
                if p_type == 3:  # PT_INTERP
                    if ei_class == 2:
                        p_offset = struct.unpack(endian + "Q", ph[8:16])[0]
                        p_filesz = struct.unpack(endian + "Q", ph[32:40])[0]
                    else:
                        p_offset = struct.unpack(endian + "I", ph[4:8])[0]
                        p_filesz = struct.unpack(endian + "I", ph[16:20])[0]
                    if p_filesz > 0 and p_offset + p_filesz <= len(hdr):
                        interp = hdr[p_offset : p_offset + p_filesz].split(b"\x00", 1)[0].decode("ascii", "replace")
                        if interp and not os.path.exists(interp):
                            return False
        return True

    return True


def _search_path_compatible(names: tuple[str, ...]) -> str | None:
    dirs: list[Path] = []
    path_env = os.environ.get("PATH", "")
    if path_env:
        dirs.extend(Path(d) for d in path_env.split(os.pathsep) if d)
    prefix = os.environ.get("PREFIX")
    if prefix:
        pbin = Path(prefix) / "bin"
        if pbin not in dirs:
            dirs.append(pbin)
    for d in dirs:
        for nm in names:
            cand = d / nm
            if cand.is_file() and is_compatible_binary(cand):
                return _ensure_exec(cand)
    return None


def resolve_luau_binary(luau_bin: str | None = None, *, strict_env: bool = False) -> str | None:
    """Resolve Luau CLI path: explicit arg -> env -> bin/local -> compatible bin/ -> PATH."""
    if luau_bin:
        p = Path(luau_bin)
        if p.is_file():
            return _ensure_exec(p)
        resolved = shutil.which(luau_bin)
        if resolved:
            return resolved
        if strict_env:
            raise FileNotFoundError(f"Luau executable not found: {luau_bin}")

    for env_key in ("LUAU_EXECUTABLE", "LUAU_BIN"):
        env_cand = os.environ.get(env_key)
        if not env_cand:
            continue
        p = Path(env_cand)
        if p.is_file():
            return _ensure_exec(p)
        resolved = shutil.which(env_cand)
        if resolved:
            return resolved
        if strict_env and env_key == "LUAU_EXECUTABLE":
            raise FileNotFoundError(f"LUAU_EXECUTABLE is not executable or not found: {env_cand}")

    luau_exe = _exe_name("luau")
    for candidate_dir in (REPO_LOCAL_BIN_DIR, REPO_BIN_DIR):
        cand = candidate_dir / luau_exe
        if cand.is_file() and is_compatible_binary(cand):
            return _ensure_exec(cand)

    return _search_path_compatible((luau_exe, "luau"))


def resolve_luau_ast_binary(ast_bin: str | None = None, luau_bin: str | None = None) -> str | None:
    """Resolve luau-ast path: explicit arg -> env -> Luau sibling -> bin/local -> compatible bin/ -> PATH."""
    ast_exe = _exe_name("luau-ast")
    for cand in (ast_bin, os.environ.get("LUAU_AST_EXECUTABLE"), os.environ.get("LUAU_AST_BIN")):
        if not cand:
            continue
        p = Path(cand)
        if p.is_file():
            return _ensure_exec(p)
        resolved = shutil.which(cand)
        if resolved:
            return resolved

    resolved_luau = resolve_luau_binary(luau_bin)
    if resolved_luau:
        sibling = Path(resolved_luau).parent / ast_exe
        if sibling.is_file() and is_compatible_binary(sibling):
            return _ensure_exec(sibling)

    for candidate_dir in (REPO_LOCAL_BIN_DIR, REPO_BIN_DIR):
        cand = candidate_dir / ast_exe
        if cand.is_file() and is_compatible_binary(cand):
            return _ensure_exec(cand)

    return _search_path_compatible((ast_exe, "luau-ast"))


def _find_luau(luau_bin: str | None = None) -> str | None:
    return resolve_luau_binary(luau_bin)


def list_deobfuscators(*, luau_bin: str | None = None) -> list[dict[str, Any]]:
    node_bin = _find_node()
    resolved_luau = _find_luau(luau_bin)
    out: list[dict[str, Any]] = []
    for key, meta in TOOL_REGISTRY.items():
        eng = meta["engine"]
        avail = True
        if "node" in eng and not node_bin:
            avail = False
        if "luau" in eng and not resolved_luau:
            avail = False
        out.append({
            "id": key,
            "name": meta["name"],
            "engine": eng,
            "available": avail,
            "description": meta["description"],
        })
    return out


_LURAPH_HEADER_RE = re.compile(r"This file was protected using Luraph Obfuscator v(\d+)", re.I)
_LURAPH_VM_SHAPE_RE = re.compile(r"\[\d+\]=(?:bit32|buffer|string|table|math)\.\w+")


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

    # Check LuaObfuscator (ChaoticGood/Evil/VM) before stripped IB2 so v0..v6 bxor prologues don't misroute
    luaobf_matched = (
        "LuaObfuscator" in source
        or "LOL!" in source[:4096]
        or (
            len(source) > 1500
            and re.search(r"\\\d{2,3}", source[:8192])
            and (
                re.search(r"\b(?:bit32|bit)\.bxor\b", source[:4096])
                or (re.search(r"bit32\s+or\s+bit", source[:1024]) and ".bxor" in source[:1024])
            )
            and ("v_0" in source or "v0" in source[:256] or "Chaotic" in source or re.search(r"\blocal\s+v\d+\s*=\s*tonumber\b", source[:1024]))
        )
    )
    if luaobf_matched:
        add("luaobfuscator")

    # Stripped or watermarked IronBrew2 / AztupBrew
    ib2_matched = False
    try:
        from .ib2.ib2_deobf import detect_ib2
        if detect_ib2(source):
            ib2_matched = True
    except Exception:
        pass
    if not ib2_matched and not luaobf_matched and len(source) > 1500 and (
        re.search(r"ironbrew2|aztupbrew|IB_INLINING", source, re.I)
        or (
            re.search(r"string\.byte", source[:2048])
            and re.search(r"string\.char", source[:2048])
            and re.search(r"math\.ldexp", source[:2048])
            and re.search(r"getfenv", source[:2048])
        )
    ):
        ib2_matched = True
    if ib2_matched:
        add("ib2")
        add("ib2_axom")

    if len(source) > 800 and (
        "Protected_by_MoonSecV2" in source[:8192] or "discord.gg/gQEH2uZxUk" in source[:8192]
    ):
        add("moonsec_axom")
    try:
        from .moonsec.moonsec_deobf import detect_moonsec
        if len(source) > 800 and detect_moonsec(source):
            add("moonsec")
            add("moonsec_axom")
    except Exception:
        pass

    # 2. Luraph (v14.x / v15.x VM payloads — keep synthetic LPH_* snippets on static deobf.py)
    if len(source) > 1500 and (
        _LURAPH_HEADER_RE.search(source[:600])
        or (
            "return setmetatable({" in source[:65536]
            and (_LURAPH_VM_SHAPE_RE.search(source[:65536]) or "LPH" in source[:200000])
        )
    ):
        add("luraph")

    # 3. Voltfuscator
    if len(source) > 1200 and (
        re.search(r"Voltfuscator\s+v?[\d.]+", source, re.I)
        or ("% 65521" in source[:32768] and "% 2147483647" in source[:32768])
    ):
        add("voltfuscator")

    # 4. wYnFuscate
    if len(source) > 800 and ("wYnFuscate" in source or "wynfuscate" in source.lower()):
        add("wynfuscate")

    # 5. Hercules
    try:
        herc_dir = str(PKG_DIR / "hercules")
        if herc_dir not in sys.path:
            sys.path.insert(0, herc_dir)
        from deobfhercules.payload import is_hercules  # type: ignore[import-not-found]
        if is_hercules(source):
            add("hercules")
    except Exception:
        if re.search(r"Hercules\s+Obfuscator|Protected\s+by\s+Hercules", source, re.I) and len(source) > 600:
            add("hercules")

    # 6. Clyde
    if (
        "clydeprotection" in source.lower()
        or (re.search(r'local\s+_\w+=\(""\)\["\\99\\104', source) and re.search(r'\["\\98\\121\\116\\101"\]', source))
        or (re.search(r"local\s+_dK=\{", source) and "_run(_dK,_dC" in source)
    ):
        add("clyde")

    # 7. LuaObfuscator fallback (already added early if luaobf_matched)

    # 8. Prometheus / WeAreDevs & PromDeobf
    if len(source) > 1500 and re.search(
        r"protected\s+(?:with|using)\s+Prometheus|Prometheus\s+Obfuscator|wearedevs\.net/obfuscator",
        source,
        re.I,
    ):
        add("prometheus")
        add("prom_axom")
    elif len(source) > 1500 and (
        (re.search(r"local\s+v\d+\s*=\s*\{", source) and re.search(r"for\s+v\d+\s*=\s*1\s*,\s*#v\d+", source))
        or re.search(r'^return\s*\(\s*function\s*\(\s*\.\.\.\s*\)\s*local\s+[A-Za-z_]\w*\s*=\s*\{\s*"\\[0-9]{3}', source[:512])
    ):
        add("prometheus")
        add("prom_axom")
        add("promdeobf")

    # 9. MoonVeil (large serialized VM files; short stubs use fast extract_moonveil_vm_dump)
    if len(source) > 1500 and (
        re.search(r"MoonVeil(?:\s+Obfuscator)?\s+v?[\d.]+", source, re.I)
        or re.search(r"local\s+[\w,\s]+=\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)(?:\s*,\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)){3}", source)
    ):
        add("moonveil")

    # 10. Ironveil
    if (
        "Ironveil" in source
        or (
            re.search(r'\["[A-Za-z0-9+/=]{16,}"\]', source)
            and re.search(r'\[10\]=\(\(', source)
            and re.search(r'\[11\]=\(\(', source)
        )
    ):
        add("ironveil")

    # 11. Arcway
    if (
        "Arcway" in source
        or (re.search(r"if\s+\w+\(\w+\)\s*~=\s*\d{6,12}\s+then\s+error", source) and re.search(r"\*\s*37\s*\+", source))
    ):
        add("arcway")

    # 12. SnowVeil
    if "SnowVeil" in source or ("bit32.bxor" in source and "2779993861" in source):
        add("snowveil")

    # 13. Luau VM v3
    if re.search(r"luau\s*vm\s*v3", source, re.I) or ("vm_package" in source and "manifest" in source):
        add("luau_vm_v3")

    return cands


def _build_env(*, luau_bin: str | None = None, extra_py_paths: list[Path] | None = None) -> dict[str, str]:
    env = dict(os.environ)
    resolved_luau = resolve_luau_binary(luau_bin)
    if resolved_luau:
        luau_p = Path(resolved_luau).resolve()
        env.setdefault("LUAU_EXECUTABLE", str(luau_p))
        env.setdefault("LUAU_BIN", str(luau_p))
        env.setdefault("MOONVEIL_LUAU", str(luau_p))
        env["PATH"] = f"{luau_p.parent}{os.pathsep}{env.get('PATH', '')}"
    resolved_ast = resolve_luau_ast_binary(luau_bin=resolved_luau)
    if resolved_ast:
        env.setdefault("LUAU_AST_EXECUTABLE", str(Path(resolved_ast).resolve()))
    if extra_py_paths:
        cur = env.get("PYTHONPATH", "")
        joined = os.pathsep.join(str(p) for p in extra_py_paths)
        env["PYTHONPATH"] = f"{joined}{os.pathsep}{cur}" if cur else joined
    return env


def _run_proc(
    cmd: list[str],
    *,
    cwd: Path | None = None,
    env: dict[str, str] | None = None,
    timeout: float = 30.0,
) -> tuple[int, str, str]:
    """Run a child command in its own process group and kill the whole group on timeout."""
    proc = subprocess.Popen(
        cmd,
        cwd=str(cwd) if cwd else None,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        start_new_session=(os.name != "nt"),
    )
    try:
        out_b, err_b = proc.communicate(timeout=timeout)
        return (
            proc.returncode,
            out_b.decode("utf-8", errors="replace"),
            err_b.decode("utf-8", errors="replace"),
        )
    except subprocess.TimeoutExpired:
        if os.name != "nt":
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except OSError:
                proc.kill()
        else:
            proc.kill()
        proc.communicate()
        raise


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

        extra_py: list[Path] = []
        if tid in ("ib2_axom", "moonsec_axom"):
            extra_py.append(VENDOR_DIR)
        env = _build_env(luau_bin=luau_bin, extra_py_paths=extra_py)

        with tempfile.TemporaryDirectory(prefix=f"deob_{tid}_") as td:
            tmp = Path(td)
            inp = tmp / "input.lua"
            outp = tmp / "output.lua"
            inp.write_bytes(source.encode("latin-1", errors="replace"))

            if tid == "luraph":
                node_bin = _find_node()
                if not node_bin:
                    return SpecializedResult(tool=tid, ok=False, error="node interpreter not found on PATH")
                env.setdefault("DEOB_FAST", "1")
                env.setdefault("PYTHON_BIN", sys.executable)
                budget_s = max(4, min(15, int(timeout * 0.45)))
                node_t = max(8, int(timeout * 0.85))
                cmd = [
                    node_bin,
                    str(PKG_DIR / "luraph" / "deob.js"),
                    str(inp),
                    "-o",
                    str(outp),
                    "--timeout",
                    str(node_t),
                    "--budget",
                    str(budget_s),
                    "--max-runs",
                    "4",
                ]
                rc, stdout_s, stderr_s = _run_proc(cmd, cwd=PKG_DIR / "luraph", env=env, timeout=timeout)
                if outp.is_file():
                    text = outp.read_text(encoding="utf-8", errors="replace")
                    if text.strip():
                        return SpecializedResult(tool=tid, ok=True, source=text)
                msg = (stderr_s or stdout_s).strip()[-400:] or f"luraph failed (exit {rc})"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid in ("prometheus", "prom_axom", "promdeobf", "clyde", "ironveil", "snowveil"):
                node_bin = _find_node()
                if not node_bin:
                    return SpecializedResult(tool=tid, ok=False, error="node interpreter not found on PATH")
                if tid == "prometheus":
                    cmd = [node_bin, str(PKG_DIR / "prometheus" / "bin" / "pdeobf.js"), str(inp), "-o", str(outp), "-q"]
                    cwd = PKG_DIR / "prometheus"
                elif tid == "prom_axom":
                    cmd = [node_bin, str(PKG_DIR / "prom_axom" / "deobfuscator.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "prom_axom"
                elif tid == "promdeobf":
                    cmd = [node_bin, str(PKG_DIR / "promdeobf" / "main.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "promdeobf"
                elif tid == "clyde":
                    cmd = [node_bin, str(PKG_DIR / "clyde" / "cli.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "clyde"
                elif tid == "ironveil":
                    cmd = [node_bin, str(PKG_DIR / "ironveil" / "index.js"), str(inp), str(outp)]
                    cwd = PKG_DIR / "ironveil"
                else:  # snowveil
                    cmd = [node_bin, str(PKG_DIR / "snowveil" / "deobf.js"), str(inp), "-o", str(outp)]
                    cwd = PKG_DIR / "snowveil"

                rc, stdout_s, stderr_s = _run_proc(cmd, cwd=cwd, env=env, timeout=timeout)
                if tid == "prometheus" and rc == 3:
                    rc, stdout_s, stderr_s = _run_proc(cmd + ["--force"], cwd=cwd, env=env, timeout=timeout)
                if rc != 0 or not outp.is_file():
                    msg = (stderr_s or stdout_s).strip()[:400] or f"exit code {rc}"
                    return SpecializedResult(tool=tid, ok=False, error=msg)
                text = outp.read_text(encoding="utf-8", errors="replace")
                return SpecializedResult(tool=tid, ok=bool(text.strip()), source=text)

            if tid == "luaobfuscator":
                py_cmd = [sys.executable, str(PKG_DIR / "luaobfuscator_py" / "cli.py"), str(inp), str(outp)]
                rc, stdout_s, stderr_s = _run_proc(py_cmd, cwd=PKG_DIR / "luaobfuscator_py", env=env, timeout=timeout)
                if rc in (0, 3) and outp.is_file() and outp.read_text(encoding="utf-8", errors="replace").strip():
                    text = outp.read_text(encoding="utf-8", errors="replace")
                    return SpecializedResult(tool=tid, ok=True, source=text)
                msg = (stderr_s or stdout_s).strip()[:400] or f"exit code {rc}"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "ib2_axom":
                cmd = [sys.executable, str(PKG_DIR / "ib2_axom" / "processor.py"), str(inp), str(outp)]
                rc, stdout_s, stderr_s = _run_proc(cmd, cwd=PKG_DIR / "ib2_axom", env=env, timeout=timeout)
                if rc == 0 and outp.is_file() and outp.read_text(encoding="utf-8", errors="replace").strip():
                    return SpecializedResult(tool=tid, ok=True, source=outp.read_text(encoding="utf-8", errors="replace"))
                msg = (stderr_s or stdout_s).strip()[:400] or f"ib2_axom failed (exit {rc})"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "moonsec_axom":
                cmd = [sys.executable, str(PKG_DIR / "moonsec_axom" / "deobf.py"), str(inp), str(outp)]
                rc, stdout_s, stderr_s = _run_proc(cmd, cwd=PKG_DIR / "moonsec_axom", env=env, timeout=timeout)
                if rc == 0 and outp.is_file() and outp.read_text(encoding="utf-8", errors="replace").strip():
                    return SpecializedResult(tool=tid, ok=True, source=outp.read_text(encoding="utf-8", errors="replace"))
                msg = (stderr_s or stdout_s).strip()[:400] or f"moonsec_axom failed (exit {rc})"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "voltfuscator":
                cmd = [sys.executable, str(PKG_DIR / "voltfuscator" / "voltfuscatordeobfuscate.py"), str(inp), "-o", str(outp)]
                rc, stdout_s, stderr_s = _run_proc(cmd, cwd=PKG_DIR / "voltfuscator", env=env, timeout=timeout)
                if rc == 0 and outp.is_file() and outp.read_text(encoding="utf-8", errors="replace").strip():
                    return SpecializedResult(tool=tid, ok=True, source=outp.read_text(encoding="utf-8", errors="replace"))
                msg = (stderr_s or stdout_s).strip()[:400] or f"voltfuscator failed (exit {rc})"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "wynfuscate":
                out_dir = tmp / "wyn_out"
                out_dir.mkdir(exist_ok=True)
                cmd = [sys.executable, str(PKG_DIR / "wynfuscate" / "wynfuscate_deobfuscator.py"), str(inp), "-o", str(out_dir)]
                rc, stdout_s, stderr_s = _run_proc(cmd, cwd=PKG_DIR / "wynfuscate", env=env, timeout=timeout)
                deob_files = sorted(out_dir.glob("*.deobf.lua"))
                disasm_f = next(iter(out_dir.glob("*.disassembly.txt")), None)
                disasm_txt = disasm_f.read_text(encoding="utf-8", errors="replace") if disasm_f else ""
                strs: list[str] = []
                for sname in ("input.vm_strings.txt", "input.bootstrap_strings.txt"):
                    sf = out_dir / sname
                    if sf.is_file():
                        for ln in sf.read_text(encoding="utf-8", errors="replace").splitlines():
                            m = re.match(r"^\[\d+\]\s+(.*)$", ln)
                            if m:
                                strs.append(m.group(1))
                if deob_files and deob_files[0].read_text(encoding="utf-8", errors="replace").strip():
                    return SpecializedResult(
                        tool=tid,
                        ok=True,
                        source=deob_files[0].read_text(encoding="utf-8", errors="replace"),
                        disasm=disasm_txt,
                        metadata={"recovered_strings": strs[:120]},
                    )
                if strs:
                    return SpecializedResult(
                        tool=tid,
                        ok=True,
                        source="\n".join(f"-- string: {s}" for s in strs[:120]) + "\n",
                        disasm=disasm_txt,
                        metadata={"recovered_strings": strs[:120], "partial": True},
                    )
                msg = (stderr_s or stdout_s).strip()[:400] or f"wynfuscate failed (exit {rc})"
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "moonveil":
                import time as _time
                t_start = _time.monotonic()
                mv_dir = PKG_DIR / "moonveil"
                mv_out = tmp / "moonveil_out.lua"
                mv_timeout = max(8, int(timeout * 0.65))
                mv_cmd = [
                    sys.executable,
                    "-m",
                    "moonveil",
                    str(inp),
                    "-o",
                    str(mv_out),
                    "--timeout",
                    str(mv_timeout),
                ]
                mv_timed_out = False
                rc, stdout_s, stderr_s = -1, "", ""
                try:
                    rc, stdout_s, stderr_s = _run_proc(mv_cmd, cwd=mv_dir, env=env, timeout=max(10.0, timeout * 0.72))
                except subprocess.TimeoutExpired:
                    mv_timed_out = True
                if mv_out.is_file():
                    text = mv_out.read_text(encoding="utf-8", errors="replace")
                    if text.strip() or (rc == 0 and not mv_timed_out):
                        return SpecializedResult(tool=tid, ok=True, source=text, metadata={"engine": "moonveil"})

                rem = max(5.0, timeout - (_time.monotonic() - t_start))
                env["MOONVEIL_OUT_DIR"] = str(tmp)
                cmd = [sys.executable, str(mv_dir / "moonveil_decompile.py"), str(inp), str(outp)]
                rc2, stdout2, stderr2 = _run_proc(cmd, env=env, timeout=rem)
                disasm_txt = ""
                for dname in ("moonveil_disasm.txt", "moonveil_beta_disasm.txt"):
                    df = tmp / dname
                    if df.is_file():
                        disasm_txt = df.read_text(encoding="utf-8", errors="replace")
                        break
                if outp.is_file() and outp.read_text(encoding="utf-8", errors="replace").strip():
                    text = outp.read_text(encoding="utf-8", errors="replace")
                    return SpecializedResult(tool=tid, ok=True, source=text, disasm=disasm_txt, metadata={"engine": "moonveil-legacy"})
                # Fallback to recovered strings (v1.4.x fallback or beta mode)
                for sname in ("moonveil_strings.txt", "moonveil_beta_strings.txt"):
                    str_f = tmp / sname
                    if str_f.is_file():
                        strs = [ln for ln in str_f.read_text(encoding="utf-8", errors="replace").splitlines() if not ln.startswith("--")]
                        if strs:
                            return SpecializedResult(
                                tool=tid,
                                ok=True,
                                source="\n".join(f"-- string: {s}" for s in strs) + "\n",
                                disasm=disasm_txt,
                                metadata={"recovered_strings": strs, "engine": "moonveil-legacy"},
                            )
                if disasm_txt.strip():
                    return SpecializedResult(
                        tool=tid,
                        ok=True,
                        source="-- MoonVeil beta disassembly recovered (see disasm)\n",
                        disasm=disasm_txt,
                        metadata={"engine": "moonveil-legacy"},
                    )
                msg = (stderr2 or stdout2 or stderr_s or stdout_s).strip()[:400] or (
                    f"moonveil timed out after {timeout:.0f}s" if mv_timed_out else f"moonveil failed (exit {rc2})"
                )
                return SpecializedResult(tool=tid, ok=False, error=msg)

            if tid == "luau_vm_v3":
                import json
                out_dir = tmp / "vm3_out"
                cmd = [sys.executable, str(PKG_DIR / "luau_vm_v3" / "deobf_v3.py"), str(inp), "-o", str(out_dir)]
                rc, stdout_s, stderr_s = _run_proc(cmd, env=env, timeout=timeout)
                cf = out_dir / "control_flow_lua54.lua"
                rep = out_dir / "report_v3.json"
                if not cf.is_file():
                    msg = (stderr_s or stdout_s).strip()[:400] or f"luau_vm_v3 failed (exit {rc})"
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
    "REPO_BIN_DIR",
    "REPO_LOCAL_BIN_DIR",
    "SpecializedResult",
    "TOOL_ALIASES",
    "TOOL_REGISTRY",
    "detect_specialized_tools",
    "is_android",
    "is_compatible_binary",
    "list_deobfuscators",
    "normalize_tool_name",
    "resolve_luau_ast_binary",
    "resolve_luau_binary",
    "run_deobfuscator",
    "try_auto_deobfuscate",
]
