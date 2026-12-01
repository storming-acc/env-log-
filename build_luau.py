#!/usr/bin/env python3
"""build_luau.py: Pure-Python + clang/g++ builder for patched Luau 0.748.

Builds `luau` and `luau-ast` directly from Luau 0.748 sources using clang++/clang
(or g++/gcc fallback) with zero `cmake` or `make` dependency — ideal for Termux
(Android ARM64/ARM/x86_64) as well as Linux and macOS.

Applies the env-log VM patches to Luau 0.748:
  1. Writable `vector` metatable (`VM/src/lveclib.cpp`, `VM/src/linit.cpp`)
  2. Harness stack-ceiling probe bypass + spare CallInfo slots
     (`VM/src/lstate.cpp`, `VM/src/ldo.h`, `VM/src/ldo.cpp`)

Outputs binaries to `bin/local/` by default (gitignored and prioritized ahead
of vendored x86_64/Windows binaries by all env-log resolvers), or optionally
installs into `$PREFIX/bin` / `~/.local/bin` via `--install`.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

REPO_ROOT = Path(__file__).resolve().parent
DEFAULT_OUT_DIR = REPO_ROOT / "bin" / "local"
LUAU_VERSION = "0.748"
LUAU_TARBALL_URL = f"https://codeload.github.com/luau-lang/luau/tar.gz/refs/tags/{LUAU_VERSION}"

COMMON_SOURCES = [
    "Common/src/BytecodeWire.cpp",
    "Common/src/StringUtils.cpp",
    "Common/src/TimeTrace.cpp",
]

AST_SOURCES = [
    "Ast/src/Allocator.cpp",
    "Ast/src/Ast.cpp",
    "Ast/src/Confusables.cpp",
    "Ast/src/Cst.cpp",
    "Ast/src/Lexer.cpp",
    "Ast/src/Location.cpp",
    "Ast/src/Parser.cpp",
    "Ast/src/PrettyPrinter.cpp",
]

BYTECODE_SOURCES = [
    "Bytecode/src/BytecodeBuilder.cpp",
    "Bytecode/src/BytecodeDump.cpp",
    "Bytecode/src/BytecodeGraph.cpp",
    "Bytecode/src/Sccp.cpp",
]

INLINER_SOURCES = [
    "Inliner/src/JitInliner.cpp",
    "Inliner/src/TValueVmConstImpl.cpp",
    "Inliner/src/luajitinliner.cpp",
]

COMPILER_SOURCES = [
    "Compiler/src/Builtins.cpp",
    "Compiler/src/BuiltinFolding.cpp",
    "Compiler/src/Compiler.cpp",
    "Compiler/src/ConstantFolding.cpp",
    "Compiler/src/CostModel.cpp",
    "Compiler/src/TableShape.cpp",
    "Compiler/src/Types.cpp",
    "Compiler/src/ValueTracking.cpp",
    "Compiler/src/lcode.cpp",
]

CONFIG_SOURCES = [
    "Config/src/Config.cpp",
    "Config/src/LinterConfig.cpp",
    "Config/src/LuauConfig.cpp",
]

CODEGEN_SOURCES = [
    "CodeGen/src/AssemblyBuilderA64.cpp",
    "CodeGen/src/AssemblyBuilderX64.cpp",
    "CodeGen/src/BytecodeAnalysis.cpp",
    "CodeGen/src/BytecodeSummary.cpp",
    "CodeGen/src/CodeAllocator.cpp",
    "CodeGen/src/CodeBlockUnwind.cpp",
    "CodeGen/src/CodeGen.cpp",
    "CodeGen/src/CodeGenA64.cpp",
    "CodeGen/src/CodeGenAssembly.cpp",
    "CodeGen/src/CodeGenContext.cpp",
    "CodeGen/src/CodeGenUtils.cpp",
    "CodeGen/src/CodeGenX64.cpp",
    "CodeGen/src/EmitBuiltinsX64.cpp",
    "CodeGen/src/EmitCommonX64.cpp",
    "CodeGen/src/EmitInstructionX64.cpp",
    "CodeGen/src/IrAnalysis.cpp",
    "CodeGen/src/IrBuilder.cpp",
    "CodeGen/src/IrCallWrapperX64.cpp",
    "CodeGen/src/IrDump.cpp",
    "CodeGen/src/IrLoweringA64.cpp",
    "CodeGen/src/IrLoweringX64.cpp",
    "CodeGen/src/IrRegAllocA64.cpp",
    "CodeGen/src/IrRegAllocX64.cpp",
    "CodeGen/src/IrTranslateBuiltins.cpp",
    "CodeGen/src/IrTranslation.cpp",
    "CodeGen/src/IrUtils.cpp",
    "CodeGen/src/IrValueLocationTracking.cpp",
    "CodeGen/src/NativeProtoExecData.cpp",
    "CodeGen/src/NativeState.cpp",
    "CodeGen/src/OptimizeConstProp.cpp",
    "CodeGen/src/OptimizeDeadStore.cpp",
    "CodeGen/src/OptimizeFinalX64.cpp",
    "CodeGen/src/SharedCodeAllocator.cpp",
    "CodeGen/src/UnwindBuilderDwarf2.cpp",
    "CodeGen/src/UnwindBuilderWin.cpp",
    "CodeGen/src/lcodegen.cpp",
]

VM_SOURCES = [
    "VM/src/lapi.cpp",
    "VM/src/laux.cpp",
    "VM/src/lbaselib.cpp",
    "VM/src/lbitlib.cpp",
    "VM/src/lbuffer.cpp",
    "VM/src/lbuflib.cpp",
    "VM/src/lbuiltins.cpp",
    "VM/src/lclass.cpp",
    "VM/src/lclasslib.cpp",
    "VM/src/lcorolib.cpp",
    "VM/src/ldblib.cpp",
    "VM/src/ldebug.cpp",
    "VM/src/ldo.cpp",
    "VM/src/lfunc.cpp",
    "VM/src/lgc.cpp",
    "VM/src/lgcdebug.cpp",
    "VM/src/linit.cpp",
    "VM/src/lmathlib.cpp",
    "VM/src/lmem.cpp",
    "VM/src/lnumprint.cpp",
    "VM/src/lobject.cpp",
    "VM/src/loslib.cpp",
    "VM/src/lperf.cpp",
    "VM/src/lstate.cpp",
    "VM/src/lstring.cpp",
    "VM/src/lstrlib.cpp",
    "VM/src/ltable.cpp",
    "VM/src/ltablib.cpp",
    "VM/src/ltm.cpp",
    "VM/src/ludata.cpp",
    "VM/src/lutf8lib.cpp",
    "VM/src/lveclib.cpp",
    "VM/src/lvector.cpp",
    "VM/src/lvmexecute.cpp",
    "VM/src/lvmload.cpp",
    "VM/src/lvmutils.cpp",
]

REQUIRE_SOURCES = [
    "Require/src/AliasCycleTracker.cpp",
    "Require/src/Navigation.cpp",
    "Require/src/PathUtilities.cpp",
    "Require/src/Require.cpp",
    "Require/src/RequireImpl.cpp",
    "Require/src/RequireNavigator.cpp",
]

CLI_LIB_SOURCES = [
    "CLI/src/FileUtils.cpp",
    "CLI/src/Flags.cpp",
    "CLI/src/VfsNavigator.cpp",
]

REPL_CLI_SOURCES = [
    "CLI/src/Counters.cpp",
    "CLI/src/Coverage.cpp",
    "CLI/src/Profiler.cpp",
    "CLI/src/Repl.cpp",
    "CLI/src/ReplEntry.cpp",
    "CLI/src/ReplRequirer.cpp",
]

ISOCLINE_C_SOURCE = "extern/isocline/src/isocline.c"

AST_CLI_SOURCES = [
    "CLI/src/Ast.cpp",
    "Analysis/src/AstJsonEncoder.cpp",
]

AST_SHIM_CPP = """\
#include "Luau/Common.h"
#include "Luau/Location.h"
#include <string>

LUAU_FASTFLAGVARIABLE(LuauExperimentalIfLocalAnalysis)
LUAU_FASTFLAGVARIABLE(LuauExperimentalWhileLocalAnalysis)

namespace Luau
{
std::string toString(const Location& location, int offset, bool useBegin)
{
    return "(" + std::to_string(location.begin.line + offset) + ", " +
           std::to_string(location.begin.column + offset) + ") - (" +
           std::to_string(location.end.line + offset) + ", " +
           std::to_string(location.end.column + offset) + ")";
}
} // namespace Luau
"""


def is_android() -> bool:
    if sys.platform == "android" or hasattr(sys, "getandroidapilevel"):
        return True
    if os.environ.get("TERMUX_VERSION") or "com.termux" in os.environ.get("PREFIX", ""):
        return True
    return os.path.exists("/system/bin/linker64") or os.path.exists("/system/bin/linker")


def _patch_replace(path: Path, old: str, new: str, marker: str, label: str) -> bool:
    text = path.read_text(encoding="utf-8")
    if marker in text:
        return False
    if old not in text:
        raise RuntimeError(f"Failed to patch {path} ({label}): expected snippet not found")
    path.write_text(text.replace(old, new, 1), encoding="utf-8", newline="\n")
    return True


def patch_luau_source(src_dir: Path) -> None:
    """Idempotently apply the env-log patches to Luau 0.748."""
    # 1. VM/src/lveclib.cpp: leave vector metatable writable
    _patch_replace(
        src_dir / "VM/src/lveclib.cpp",
        old=(
            "    lua_pushcfunction(L, vector_index, nullptr);\n"
            '    lua_setfield(L, -2, "__index");\n'
            "\n"
            "    lua_setreadonly(L, -1, true);\n"
            "    lua_pop(L, 1); // pop the metatable"
        ),
        new=(
            "    lua_pushcfunction(L, vector_index, nullptr);\n"
            '    lua_setfield(L, -2, "__index");\n'
            "\n"
            "    // deobf: left writable for vector metatable extension\n"
            "    lua_pop(L, 1); // pop the metatable"
        ),
        marker="deobf: left writable for vector metatable extension",
        label="lveclib vector metatable",
    )

    # 2. VM/src/linit.cpp: do not re-freeze vector metatable in luaL_sandbox
    _patch_replace(
        src_dir / "VM/src/linit.cpp",
        old="    if (FFlag::LuauSandboxFreezesVectorMetatable)",
        new="    if (false && FFlag::LuauSandboxFreezesVectorMetatable) // deobf: keep vector metatable writable",
        marker="deobf: keep vector metatable writable",
        label="linit vector metatable",
    )

    # 3. VM/src/lstate.cpp: allocate 128 spare CallInfo slots beyond BASIC_CI_SIZE
    _patch_replace(
        src_dir / "VM/src/lstate.cpp",
        old="    L1->base_ci = luaM_newarray(L, BASIC_CI_SIZE, CallInfo, L1->memcat);",
        new="    L1->base_ci = luaM_newarray(L, BASIC_CI_SIZE + 128, CallInfo, L1->memcat);",
        marker="BASIC_CI_SIZE + 128",
        label="lstate stack_init",
    )
    _patch_replace(
        src_dir / "VM/src/lstate.cpp",
        old="    luaM_freearray(L, L1->base_ci, L1->size_ci, CallInfo, L1->memcat);",
        new="    luaM_freearray(L, L1->base_ci, L1->size_ci + 128, CallInfo, L1->memcat);",
        marker="L1->size_ci + 128",
        label="lstate freestack",
    )

    # 4. VM/src/ldo.h: allow saveci/restoreci across the +128 spare CallInfo region
    _patch_replace(
        src_dir / "VM/src/ldo.h",
        old=(
            "#define saveci(L, p) check_exp((p) >= L->base_ci && (p) <= L->base_ci + L->size_ci, (char*)(p) - (char*)L->base_ci)\n"
            "#define restoreci(L, n) check_exp((n) >= 0 && (size_t)(n) <= sizeof(CallInfo) * L->size_ci, (CallInfo*)((char*)L->base_ci + (n)))"
        ),
        new=(
            "#define saveci(L, p) check_exp((p) >= L->base_ci && (p) <= L->base_ci + L->size_ci + 128, (char*)(p) - (char*)L->base_ci)\n"
            "#define restoreci(L, n) check_exp((n) >= 0 && (size_t)(n) <= sizeof(CallInfo) * (L->size_ci + 128), (CallInfo*)((char*)L->base_ci + (n)))"
        ),
        marker="L->size_ci + 128",
        label="ldo.h saveci/restoreci",
    )

    # 5. VM/src/ldo.cpp: reallocCI +128 and is_harness_closure bypasses
    _patch_replace(
        src_dir / "VM/src/ldo.cpp",
        old="    luaM_reallocarray(L, L->base_ci, L->size_ci, newsize, CallInfo, L->memcat);",
        new="    luaM_reallocarray(L, L->base_ci, L->size_ci + 128, newsize + 128, CallInfo, L->memcat);",
        marker="L->size_ci + 128, newsize + 128",
        label="ldo.cpp reallocCI",
    )
    _patch_replace(
        src_dir / "VM/src/ldo.cpp",
        old=(
            "CallInfo* luaD_growCI(lua_State* L)\n"
            "{\n"
            "    // allow extra stack space to handle stack overflow in xpcall\n"
            "    const int hardlimit = LUAI_MAXCALLS + (LUAI_MAXCALLS >> 3);\n"
            "\n"
            "    if (L->size_ci >= hardlimit)"
        ),
        new=(
            "static bool is_harness_closure(Closure* cl)\n"
            "{\n"
            "    if (!cl)\n"
            "        return false;\n"
            "    if (cl->isC)\n"
            "        return true;\n"
            "    if (!cl->l.p || !cl->l.p->source)\n"
            "        return false;\n"
            "    const char* s = getstr(cl->l.p->source);\n"
            '    return strstr(s, "harness") != nullptr || strstr(s, "envlog") != nullptr ||\n'
            '           strcmp(s, "=prelude") == 0 || strcmp(s, "=plugin_rt") == 0;\n'
            "}\n"
            "\n"
            "CallInfo* luaD_growCI(lua_State* L)\n"
            "{\n"
            "    // allow extra stack space to handle stack overflow in xpcall\n"
            "    const int hardlimit = LUAI_MAXCALLS + (LUAI_MAXCALLS >> 3);\n"
            "\n"
            "    if (L->size_ci >= LUAI_MAXCALLS && L->ci >= L->base_ci && L->ci < L->base_ci + L->size_ci + 120)\n"
            "    {\n"
            "        Closure* cl = (L->ci->func && ttisfunction(L->ci->func)) ? clvalue(L->ci->func) : nullptr;\n"
            "        if (is_harness_closure(cl))\n"
            "            return ++L->ci;\n"
            "    }\n"
            "\n"
            "    if (L->size_ci >= hardlimit)"
        ),
        marker="is_harness_closure",
        label="ldo.cpp growCI",
    )
    _patch_replace(
        src_dir / "VM/src/ldo.cpp",
        old=(
            "    if (L->nCcalls == LUAI_MAXCCALLS)\n"
            '        luaG_runerror(L, "C stack overflow");'
        ),
        new=(
            "    if (L->nCcalls == LUAI_MAXCCALLS)\n"
            "    {\n"
            "        if (L->ci > L->base_ci)\n"
            "        {\n"
            "            Closure* cl = (L->ci->func && ttisfunction(L->ci->func)) ? clvalue(L->ci->func) : nullptr;\n"
            "            if (is_harness_closure(cl))\n"
            "                return;\n"
            "        }\n"
            '        luaG_runerror(L, "C stack overflow");\n'
            "    }"
        ),
        marker="if (L->ci > L->base_ci)\n        {\n            Closure* cl =",
        label="ldo.cpp checkCstack",
    )


def find_compilers(cxx_arg: str | None, cc_arg: str | None) -> tuple[str, str]:
    cxx_cands = [cxx_arg, os.environ.get("CXX"), "clang++", "g++", "c++"]
    cc_cands = [cc_arg, os.environ.get("CC"), "clang", "gcc", "cc"]

    cxx = next((shutil.which(c) for c in cxx_cands if c and shutil.which(c)), None)
    if not cxx:
        raise RuntimeError(
            "No C++ compiler found (checked clang++, g++, c++). "
            "On Termux run: pkg install clang"
        )

    # Match C compiler family to chosen C++ compiler if not explicitly given
    if not cc_arg and not os.environ.get("CC"):
        base = os.path.basename(cxx)
        if "clang" in base:
            cc_cands = ["clang", "gcc", "cc"]
        elif "g++" in base:
            cc_cands = ["gcc", "clang", "cc"]
    cc = next((shutil.which(c) for c in cc_cands if c and shutil.which(c)), None)
    if not cc:
        raise RuntimeError("No C compiler found (checked clang, gcc, cc).")
    return cxx, cc


def _is_gcc(compiler: str) -> bool:
    try:
        out = subprocess.check_output([compiler, "--version"], text=True, stderr=subprocess.STDOUT)
        return "clang" not in out.lower() and ("gcc" in out.lower() or "g++" in out.lower() or "free software foundation" in out.lower())
    except Exception:
        return "g++" in os.path.basename(compiler) or "gcc" in os.path.basename(compiler)


def download_and_extract(url: str, dest: Path) -> Path:
    tgz = dest / f"luau-{LUAU_VERSION}.tar.gz"
    sys.stderr.write(f"[*] downloading Luau {LUAU_VERSION} from {url}...\n")
    req = urllib.request.Request(url, headers={"User-Agent": "env-log-build-luau/1.0"})
    with urllib.request.urlopen(req, timeout=120) as resp, tgz.open("wb") as out:
        shutil.copyfileobj(resp, out)
    sys.stderr.write(f"[*] extracting {tgz.name}...\n")
    with tarfile.open(tgz, "r:gz") as tf:
        if hasattr(tarfile, "data_filter"):
            tf.extractall(dest, filter="data")
        else:
            tf.extractall(dest)
    extracted = dest / f"luau-{LUAU_VERSION}"
    if extracted.is_dir():
        return extracted
    dirs = [p for p in dest.iterdir() if p.is_dir() and (p / "VM" / "src").is_dir()]
    if not dirs:
        raise RuntimeError(f"Unexpected tarball layout in {dest}")
    return dirs[0]


def compile_sources(
    src_dir: Path,
    obj_dir: Path,
    *,
    cxx: str,
    cc: str,
    build_luau: bool,
    build_ast: bool,
    jobs: int,
) -> tuple[list[Path], list[Path]]:
    gcc_mode = _is_gcc(cxx)
    include_dirs = [
        "CLI/include",
        "Common/include",
        "Ast/include",
        "Bytecode/include",
        "Bytecode/src",
        "Inliner/include",
        "Compiler/include",
        "Config/include",
        "CodeGen/include",
        "VM/include",
        "VM/src",
        "Require/include",
        "Analysis/include",
        "extern",
        "extern/isocline/include",
    ]
    inc_flags = [f"-I{src_dir / d}" for d in include_dirs]

    base_cxx_flags = [
        "-std=c++17",
        "-O2",
        "-DNDEBUG",
        "-Wall",
        "-Wimplicit-fallthrough",
        "-Wsign-compare",
    ]
    if gcc_mode:
        base_cxx_flags.extend(["-Wno-unused", "-Wno-maybe-uninitialized"])

    c_flags = [
        "-std=c11",
        "-O2",
        "-DNDEBUG",
        "-Wall",
        "-Wno-unused-function",
    ]

    needed_rel: list[str] = []
    if build_ast:
        needed_rel.extend(COMMON_SOURCES + AST_SOURCES + CLI_LIB_SOURCES + AST_CLI_SOURCES)
    if build_luau:
        needed_rel.extend(
            COMMON_SOURCES
            + AST_SOURCES
            + BYTECODE_SOURCES
            + INLINER_SOURCES
            + COMPILER_SOURCES
            + CONFIG_SOURCES
            + CODEGEN_SOURCES
            + VM_SOURCES
            + REQUIRE_SOURCES
            + CLI_LIB_SOURCES
            + REPL_CLI_SOURCES
            + [ISOCLINE_C_SOURCE]
        )

    # Deduplicate while preserving order
    unique_rel = list(dict.fromkeys(needed_rel))

    shim_cpp = obj_dir / "_ast_shim.cpp"
    if build_ast:
        shim_cpp.write_text(AST_SHIM_CPP, encoding="utf-8")

    tasks: list[tuple[Path, Path, list[str]]] = []
    obj_map: dict[str, Path] = {}
    for rel in unique_rel:
        src_p = src_dir / rel
        obj_p = obj_dir / f"{rel}.o"
        obj_p.parent.mkdir(parents=True, exist_ok=True)
        obj_map[rel] = obj_p
        if rel.endswith(".c"):
            cmd = [cc, *c_flags, *inc_flags, "-c", str(src_p), "-o", str(obj_p)]
        else:
            extra = ["-fno-math-errno"] if rel.startswith("VM/") else []
            cmd = [cxx, *base_cxx_flags, *extra, *inc_flags, "-c", str(src_p), "-o", str(obj_p)]
        tasks.append((src_p, obj_p, cmd))

    if build_ast:
        shim_obj = obj_dir / "_ast_shim.cpp.o"
        tasks.append((shim_cpp, shim_obj, [cxx, *base_cxx_flags, *inc_flags, "-c", str(shim_cpp), "-o", str(shim_obj)]))
        obj_map["_ast_shim.cpp"] = shim_obj

    sys.stderr.write(f"[*] compiling {len(tasks)} translation units with {os.path.basename(cxx)} (jobs={jobs})...\n")
    done = 0
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        futs = {pool.submit(subprocess.run, cmd, capture_output=True, text=True): src_p for src_p, _obj_p, cmd in tasks}
        for fut in as_completed(futs):
            src_p = futs[fut]
            res = fut.result()
            done += 1
            if res.returncode != 0:
                raise RuntimeError(f"Compile failed for {src_p}:\n{res.stdout}\n{res.stderr}")
            if done % 25 == 0 or done == len(tasks):
                sys.stderr.write(f"[*]   compiled {done}/{len(tasks)}\n")

    luau_objs = (
        [
            obj_map[r]
            for r in (
                REPL_CLI_SOURCES
                + CLI_LIB_SOURCES
                + REQUIRE_SOURCES
                + INLINER_SOURCES
                + COMPILER_SOURCES
                + CONFIG_SOURCES
                + CODEGEN_SOURCES
                + BYTECODE_SOURCES
                + AST_SOURCES
                + VM_SOURCES
                + COMMON_SOURCES
                + [ISOCLINE_C_SOURCE]
            )
        ]
        if build_luau
        else []
    )
    ast_objs = (
        [
            obj_map[r]
            for r in (
                AST_CLI_SOURCES
                + ["_ast_shim.cpp"]
                + CLI_LIB_SOURCES
                + AST_SOURCES
                + COMMON_SOURCES
            )
        ]
        if build_ast
        else []
    )
    return luau_objs, ast_objs


def link_binary(cxx: str, objs: list[Path], out_path: Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    link_flags = []
    if not is_android() and os.name != "nt":
        link_flags.append("-lpthread")
    if os.name != "nt":
        link_flags.append("-lm")
    cmd = [cxx, *[str(o) for o in objs], *link_flags, "-o", str(out_path)]
    sys.stderr.write(f"[*] linking {out_path.name}...\n")
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"Link failed for {out_path}:\n{res.stdout}\n{res.stderr}")

    strip_bin = shutil.which("llvm-strip") or shutil.which("strip")
    if strip_bin:
        subprocess.run([strip_bin, str(out_path)], capture_output=True)
    if os.name != "nt":
        os.chmod(out_path, 0o755)


def smoke_test(luau_bin: Path | None, ast_bin: Path | None) -> None:
    with tempfile.TemporaryDirectory(prefix="luau_smoke_") as td:
        tdir = Path(td)
        if luau_bin and luau_bin.is_file():
            script = tdir / "smoke.luau"
            script.write_text(
                "local mt = getmetatable(vector.create(0, 0, 0))\n"
                "assert(type(mt) == 'table' and not table.isfrozen(mt), 'vector metatable frozen')\n"
                "mt.__index = function() return 'patched_ok' end\n"
                "assert((vector.create(1, 2, 3) :: any).CustomMember == 'patched_ok')\n"
                "print('SMOKE_LUAU_OK')\n",
                encoding="utf-8",
            )
            r = subprocess.run([str(luau_bin), str(script)], capture_output=True, text=True, timeout=15)
            if r.returncode != 0 or "SMOKE_LUAU_OK" not in r.stdout:
                raise RuntimeError(f"luau smoke check failed (rc={r.returncode}): {r.stdout}\n{r.stderr}")
            sys.stderr.write(f"[+] verified {luau_bin} ({luau_bin.stat().st_size:,} bytes)\n")

        if ast_bin and ast_bin.is_file():
            script = tdir / "ast.luau"
            script.write_text("local x = 1 + 2\n", encoding="utf-8")
            r = subprocess.run([str(ast_bin), str(script)], capture_output=True, text=True, timeout=15)
            if r.returncode != 0 or '"AstStatBlock"' not in r.stdout:
                raise RuntimeError(f"luau-ast smoke check failed (rc={r.returncode}): {r.stdout}\n{r.stderr}")
            sys.stderr.write(f"[+] verified {ast_bin} ({ast_bin.stat().st_size:,} bytes)\n")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Build patched Luau 0.748 (`luau` + `luau-ast`) with clang/g++ (no cmake).")
    ap.add_argument("--src", type=Path, default=None, help="Existing Luau 0.748 source directory (skips download)")
    ap.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR, help=f"Output directory (default: {DEFAULT_OUT_DIR})")
    ap.add_argument("--target", choices=("all", "luau", "luau-ast"), default="all", help="Target binary to build")
    ap.add_argument("--cxx", default=None, help="C++ compiler (default: clang++ -> g++ -> c++)")
    ap.add_argument("--cc", default=None, help="C compiler (default: matches --cxx)")
    ap.add_argument("--jobs", "-j", type=int, default=min(os.cpu_count() or 2, 8), help="Parallel compile jobs")
    ap.add_argument("--install", action="store_true", help="Also copy built binaries to $PREFIX/bin (Termux) or ~/.local/bin")
    ap.add_argument("--build-dir", type=Path, default=None, help="Persistent object directory (default: temp dir)")
    args = ap.parse_args(argv)

    cxx, cc = find_compilers(args.cxx, args.cc)
    build_luau = args.target in ("all", "luau")
    build_ast = args.target in ("all", "luau-ast")
    exe_suffix = ".exe" if os.name == "nt" else ""

    temp_ctx = None
    try:
        if args.build_dir:
            work_dir = args.build_dir
            work_dir.mkdir(parents=True, exist_ok=True)
        else:
            temp_ctx = tempfile.TemporaryDirectory(prefix="luau_build_")
            work_dir = Path(temp_ctx.name)

        if args.src:
            src_dir = args.src.resolve()
            if not (src_dir / "VM" / "src").is_dir():
                raise RuntimeError(f"Invalid Luau source directory: {src_dir}")
        else:
            src_dir = download_and_extract(LUAU_TARBALL_URL, work_dir)

        patch_luau_source(src_dir)

        obj_dir = work_dir / "objs"
        obj_dir.mkdir(parents=True, exist_ok=True)
        luau_objs, ast_objs = compile_sources(
            src_dir,
            obj_dir,
            cxx=cxx,
            cc=cc,
            build_luau=build_luau,
            build_ast=build_ast,
            jobs=max(1, args.jobs),
        )

        out_luau = args.out_dir / f"luau{exe_suffix}" if build_luau else None
        out_ast = args.out_dir / f"luau-ast{exe_suffix}" if build_ast else None

        if out_luau:
            link_binary(cxx, luau_objs, out_luau)
        if out_ast:
            link_binary(cxx, ast_objs, out_ast)

        smoke_test(out_luau, out_ast)

        if args.install:
            prefix = os.environ.get("PREFIX")
            install_dir = Path(prefix) / "bin" if prefix else (Path.home() / ".local" / "bin")
            install_dir.mkdir(parents=True, exist_ok=True)
            for b in (out_luau, out_ast):
                if b and b.is_file():
                    dst = install_dir / b.name
                    shutil.copy2(b, dst)
                    if os.name != "nt":
                        os.chmod(dst, 0o755)
                    sys.stderr.write(f"[+] installed {dst}\n")

        sys.stderr.write("[+] build complete.\n")
        return 0
    finally:
        if temp_ctx is not None:
            temp_ctx.cleanup()


if __name__ == "__main__":
    sys.exit(main())
