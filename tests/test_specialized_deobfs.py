#!/usr/bin/env python3
"""Unit & integration tests for specialized Lua/Luau deobfuscators in `deobfuscators/`."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "tests" / "fixtures"
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from deobf import deobfuscate, detect_obfuscator
from deobfuscators import (
    TOOL_REGISTRY,
    detect_specialized_tools,
    is_compatible_binary,
    list_deobfuscators,
    normalize_tool_name,
    resolve_luau_ast_binary,
    resolve_luau_binary as resolve_luau,
    run_deobfuscator,
)
from deobfuscators.f77.deobf77 import deobfuscate_77, detect_77
from deobfuscators.ib2.ib2_deobf import deobfuscate_ib2, detect_ib2, strip_ib2_const_encryption
from deobfuscators.moonsec.moonsec_deobf import deobfuscate_moonsec, detect_moonsec


class SpecializedDeobfTests(unittest.TestCase):
    def test_registry_and_aliases(self) -> None:
        tools = {t["id"]: t for t in list_deobfuscators(luau_bin=resolve_luau())}
        self.assertEqual(len(tools), len(TOOL_REGISTRY))
        self.assertEqual(len(TOOL_REGISTRY), 19)
        for expected in (
            "luraph", "moonsec", "moonsec_axom", "ib2", "ib2_axom", "f77",
            "prometheus", "prom_axom", "promdeobf", "clyde", "hercules",
            "ironveil", "luaobfuscator", "moonveil", "snowveil",
            "voltfuscator", "wynfuscate", "arcway", "luau_vm_v3",
        ):
            self.assertIn(expected, tools)
        self.assertEqual(normalize_tool_name("IronBrew2"), "ib2")
        self.assertEqual(normalize_tool_name("77fuscator"), "f77")
        self.assertEqual(normalize_tool_name("MoonSec-V3"), "moonsec")
        self.assertEqual(normalize_tool_name("luraph_v15"), "luraph")
        self.assertEqual(normalize_tool_name("volt"), "voltfuscator")
        self.assertEqual(normalize_tool_name("wyn"), "wynfuscate")

    def test_envlog_list_deobfs_cli(self) -> None:
        p_txt = subprocess.run(
            [sys.executable, str(ROOT / "envlog.py"), "--list-deobfs"],
            capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(p_txt.returncode, 0, p_txt.stderr)
        self.assertIn("luraph", p_txt.stdout)
        self.assertIn("moonsec", p_txt.stdout)
        self.assertIn("ib2", p_txt.stdout)
        self.assertIn("f77", p_txt.stdout)
        self.assertIn("voltfuscator", p_txt.stdout)

        p_json = subprocess.run(
            [sys.executable, str(ROOT / "envlog.py"), "--list-deobfs", "--json"],
            capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(p_json.returncode, 0, p_json.stderr)
        data = json.loads(p_json.stdout)
        self.assertEqual(len(data["deobfuscators"]), len(TOOL_REGISTRY))

    def test_detection_priority_and_stripped_headers(self) -> None:
        # ChaoticEvil/LuaObfuscator prologue must beat stripped IB2 and Prometheus
        ce = (
            'local v0=string.char;local v1=string.byte;local v2=string.sub;'
            'local v3=bit32 or bit ;local v4=v3.bxor;local v5=table.concat;'
            'local v6=table.insert;local function v7(v24,v25) return v4(1,2) end; '
            'local math_ldexp = math.ldexp; local gf = getfenv; '
            + 'local s = "\\065\\066\\067"; ' * 120
        )
        cands_ce = detect_specialized_tools(ce)
        self.assertEqual(cands_ce[0], "luaobfuscator")

        # Stripped IronBrew2 without watermark
        ib2_stripped = (
            'local b=string.byte;local c=string.char;local l=math.ldexp;local g=getfenv;'
            + ("x=1;" * 500)
        )
        self.assertIn("ib2", detect_specialized_tools(ib2_stripped))
        self.assertIn("IronBrew2", detect_obfuscator(ib2_stripped).obfuscators)

        # Stripped Prometheus decimal-escaped table header
        prom_stripped = 'return(function(...)local a={"\\065\\066\\067"};' + ("b=1;" * 500) + "end)()"
        self.assertIn("prometheus", detect_specialized_tools(prom_stripped))
        self.assertIn("Prometheus", detect_obfuscator(prom_stripped).obfuscators)

        # Voltfuscator & wYnFuscate detectors
        volt = "-- Voltfuscator v8.1\n" + ("local x = a % 65521 + b % 2147483647\n" * 60)
        self.assertIn("voltfuscator", detect_specialized_tools(volt))
        self.assertIn("Voltfuscator", detect_obfuscator(volt).obfuscators)
        wyn = "-- wYnFuscate 1.4\n" + ("local t = {1,2,3}\n" * 80)
        self.assertIn("wynfuscate", detect_specialized_tools(wyn))
        self.assertIn("wYnFuscate", detect_obfuscator(wyn).obfuscators)

        # Large Luraph VM shape triggers luraph, while short LPH_ snippet stays generic
        lph_vm = "-- This file was protected using Luraph Obfuscator v15.1\n" + ("local a = 1\n" * 200)
        self.assertIn("luraph", detect_specialized_tools(lph_vm))
        self.assertEqual(detect_specialized_tools("-- LPH_NO_VIRTUALIZE\nprint(1)"), [])

    def test_prometheus_format_unprintable_regression(self) -> None:
        if not shutil.which("node"):
            self.skipTest("node not available")
        p = subprocess.run(
            [
                "node",
                "-e",
                "const f=require('./deobfuscators/prometheus/src/lua/format');"
                "const out=f.formatString('caf\\u00e9');"
                "if(typeof out!=='string'||!out.includes('caf'))process.exit(2);",
            ],
            cwd=str(ROOT),
            capture_output=True, text=True, timeout=10,
        )
        self.assertEqual(p.returncode, 0, p.stderr)
        # Ensure UNPRINTABLE_POINTS typo stays fixed
        fmt_js = (ROOT / "deobfuscators" / "prometheus" / "src" / "lua" / "format.js").read_text(encoding="utf-8")
        self.assertNotIn("UNPRINTABLE_POINTS", fmt_js)
        self.assertIn("UNPRINTABLE.has(", fmt_js)

    def test_luaobfuscator_python_roundtrip(self) -> None:
        sample = (
            "-- Obfuscated using LuaObfuscator.com\n"
            "local v0 = string.char; local v1 = string.byte\n"
            "local x = 40 + 2\n"
            "print(x)\n"
        )
        r = run_deobfuscator("luaobfuscator", sample, timeout=15)
        self.assertTrue(r.ok, r.error)
        self.assertIn("print(x)", r.source)

    def test_moonsec_v3_factorial_and_closure_parity(self) -> None:
        luau = resolve_luau()
        for fname, expected in (("moonsec_023.lua", "720\n"), ("moonsec_093.lua", "2\t1\n")):
            src = (FIXTURES / fname).read_text(encoding="latin-1")
            self.assertTrue(detect_moonsec(src))
            self.assertIn("moonsec", detect_specialized_tools(src))

            direct = deobfuscate_moonsec(src)
            self.assertTrue(direct["luac"].startswith(b"\x1bLuaQ"))
            self.assertGreater(direct["handlers"], 0)

            res = deobfuscate(src)
            self.assertEqual(res.tool_used, "moonsec")
            self.assertIn("tool:moonsec", res.passes_applied)

            if luau:
                env = os.environ.copy()
                env["LUAU_EXECUTABLE"] = luau
                r = subprocess.run(
                    [sys.executable, str(ROOT / "envlog.py"), str(FIXTURES / fname), "--deobf", "--raw", "--no-summary", "--strict-exit"],
                    capture_output=True, text=True, env=env, timeout=15,
                )
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(r.stdout, expected)

    def test_ib2_lzw_and_const_encryption_and_cli(self) -> None:
        src = (FIXTURES / "ib2_sample.lua").read_text(encoding="latin-1")
        self.assertTrue(detect_ib2(src))
        self.assertIn("ib2", detect_specialized_tools(src))
        self.assertIn("IronBrew2", detect_obfuscator(src).obfuscators)

        res = deobfuscate_ib2(src)
        self.assertEqual(res["xor_key"], 234)
        self.assertEqual(res["source"].strip(), 'print("1")')
        self.assertTrue(res["luac"].startswith(b"\x1bLuaQ"))

        # ConstantEncryption IIFE unwrapper check (`"A" ^ " " -> "a"`)
        enc_snippet = '((function(b)local f="\\32" for g=1,#b do end;return c;end)("\\97"))'
        unwrapped = strip_ib2_const_encryption(enc_snippet)
        self.assertIn('"A"', unwrapped)

        routed = deobfuscate(src)
        self.assertEqual(routed.tool_used, "ib2")
        self.assertEqual(routed.source.strip(), 'print("1")')

        luau = resolve_luau()
        if luau:
            env = os.environ.copy()
            env["LUAU_EXECUTABLE"] = luau
            r = subprocess.run(
                [sys.executable, str(ROOT / "envlog.py"), str(FIXTURES / "ib2_sample.lua"), "--deobf-tool", "ib2", "--raw", "--no-summary", "--strict-exit"],
                capture_output=True, text=True, env=env, timeout=15,
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(r.stdout, "1\n")

    def test_77fuscator_auto_and_luac(self) -> None:
        src = (FIXTURES / "f77_hello.lua").read_text(encoding="latin-1")
        self.assertTrue(detect_77(src))
        self.assertIn("f77", detect_specialized_tools(src))
        self.assertIn("77fuscator", detect_obfuscator(src).obfuscators)

        res = deobfuscate_77(src)
        self.assertEqual(res["report"], [])
        self.assertTrue(res["luac"].startswith(b"\x1bLuaQ"))
        self.assertIn("77fuscator", res["source"])

        routed = deobfuscate(src)
        self.assertEqual(routed.tool_used, "f77")
        self.assertIn("77fuscator", routed.source)

        luau = resolve_luau()
        if luau:
            with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as tf:
                tf.write(routed.source)
                tpath = Path(tf.name)
            try:
                rr = subprocess.run([luau, str(tpath)], capture_output=True, text=True, timeout=5)
                self.assertEqual(rr.returncode, 0, rr.stderr)
                self.assertGreater(len(rr.stdout), 100)
            finally:
                tpath.unlink(missing_ok=True)

    def test_hercules_roundtrip_and_promdeobf_if_node_available(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            sample = Path(td) / "herc.lua"
            g = subprocess.run(
                [sys.executable, str(ROOT / "deobfuscators" / "hercules" / "gen_hercules_sample.py"), str(sample)],
                capture_output=True, text=True, timeout=15,
            )
            self.assertEqual(g.returncode, 0, g.stderr)
            obf = sample.read_text(encoding="utf-8")
            self.assertIn("hercules", detect_specialized_tools(obf))
            hres = deobfuscate(obf)
            self.assertEqual(hres.tool_used, "hercules")
            self.assertIn("print", hres.source)

        if shutil.which("node") and resolve_luau():
            env = os.environ.copy()
            env["LUAU_EXECUTABLE"] = resolve_luau() or ""
            shim_res = subprocess.run(
                [
                    "node",
                    "-e",
                    "const {LuauState}=require('./deobfuscators/promdeobf/mods/luau_shim');"
                    "(async()=>{const s=await LuauState.createAsync();"
                    "const out=await s.loadstring('return 40 + 2')();"
                    "if(out[0]!==42)process.exit(2);})();",
                ],
                cwd=str(ROOT),
                env=env,
                capture_output=True, text=True, timeout=15,
            )
            self.assertEqual(shim_res.returncode, 0, shim_res.stderr)

    def test_generic_mode_and_unknown_tool_errors(self) -> None:
        src = (FIXTURES / "ib2_sample.lua").read_text(encoding="latin-1")
        gen = deobfuscate(src, tool="generic")
        self.assertIsNone(gen.tool_used)

        bad = run_deobfuscator("does_not_exist", "print(1)")
        self.assertFalse(bad.ok)
        self.assertIn("unknown specialized tool", bad.error)

        cli_err = subprocess.run(
            [sys.executable, str(ROOT / "envlog.py"), str(FIXTURES / "ib2_sample.lua"), "--deobf-tool", "nonexistent_tool"],
            capture_output=True, text=True, timeout=10,
        )
        self.assertEqual(cli_err.returncode, 1)

    def test_elf_compatibility_and_termux_guards(self) -> None:
        import struct
        from unittest import mock

        def make_elf(machine: int, interp: bytes) -> bytes:
            # Minimal 64-bit little-endian ELF with one PT_INTERP phdr at offset 64
            phoff = 64
            phentsize = 56
            interp_off = 128
            ehdr = bytearray(64)
            ehdr[0:4] = b"\x7fELF"
            ehdr[4] = 2  # ELFCLASS64
            ehdr[5] = 1  # ELFDATA2LSB
            struct.pack_into("<H", ehdr, 18, machine)
            struct.pack_into("<Q", ehdr, 32, phoff)
            struct.pack_into("<HH", ehdr, 54, phentsize, 1)
            phdr = bytearray(56)
            struct.pack_into("<I", phdr, 0, 3)  # PT_INTERP
            struct.pack_into("<Q", phdr, 8, interp_off)
            struct.pack_into("<Q", phdr, 32, len(interp) + 1)
            return bytes(ehdr) + bytes(phdr) + b"\x00" * (interp_off - phoff - phentsize) + interp + b"\x00"

        with tempfile.TemporaryDirectory() as td:
            tdir = Path(td)
            foreign_elf = tdir / "luau_arm64"
            foreign_elf.write_bytes(make_elf(0xB7, b"/system/bin/linker64"))
            bad_interp_elf = tdir / "luau_bad_interp"
            bad_interp_elf.write_bytes(make_elf(0x3E, b"/nonexistent/ld-missing.so.2"))
            shell_wrap = tdir / "luau_wrap"
            shell_wrap.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")

            with mock.patch("platform.machine", return_value="x86_64"), mock.patch("sys.platform", "linux"):
                self.assertFalse(is_compatible_binary(foreign_elf))
                self.assertFalse(is_compatible_binary(bad_interp_elf))
                self.assertTrue(is_compatible_binary(shell_wrap))

            # Simulating Android/Termux host without x86_64 linker: bin/luau is rejected, PATH fallback wins
            real_exists = os.path.exists
            def fake_exists(p):
                if str(p) == "/lib64/ld-linux-x86-64.so.2":
                    return False
                return real_exists(p)

            with (
                mock.patch("deobfuscators.REPO_LOCAL_BIN_DIR", tdir / "empty_local"),
                mock.patch("platform.machine", return_value="aarch64"),
                mock.patch("struct.calcsize", return_value=8),
                mock.patch("os.path.exists", side_effect=fake_exists),
                mock.patch.dict(os.environ, {"PATH": str(tdir), "TERMUX_VERSION": "0.118.0"}, clear=False),
            ):
                # Clear LUAU_* env vars inside patched environ
                for k in ("LUAU_EXECUTABLE", "LUAU_BIN", "LUAU_AST_EXECUTABLE", "LUAU_AST_BIN"):
                    os.environ.pop(k, None)
                arm_luau = tdir / "luau"
                arm_luau.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
                os.chmod(arm_luau, 0o755)
                self.assertEqual(resolve_luau(), str(arm_luau))
                self.assertIsNone(resolve_luau_ast_binary())

        if shutil.which("node"):
            termux_env = os.environ.copy()
            termux_env["TERMUX_VERSION"] = "0.118.0"
            node_check = subprocess.run(
                [
                    "node",
                    "-e",
                    "const h = require('./deobfuscators/luraph/src/harness');"
                    "const [cmd, args] = h.luauCmd('/tmp/luau', ['a.luau']);"
                    "if (cmd !== '/tmp/luau' || args[0] !== 'a.luau') process.exit(2);"
                    "if (h.isCompatibleBinary('./bin/luau.exe') !== (process.platform === 'win32')) process.exit(3);",
                ],
                cwd=str(ROOT),
                env=termux_env,
                capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(node_check.returncode, 0, node_check.stderr)

    def test_build_luau_patch_idempotency(self) -> None:
        import build_luau

        with tempfile.TemporaryDirectory() as td:
            src = Path(td)
            vm = src / "VM" / "src"
            vm.mkdir(parents=True)
            (vm / "lveclib.cpp").write_text(
                '    lua_pushcfunction(L, vector_index, nullptr);\n'
                '    lua_setfield(L, -2, "__index");\n\n'
                '    lua_setreadonly(L, -1, true);\n'
                '    lua_pop(L, 1); // pop the metatable\n',
                encoding="utf-8",
            )
            (vm / "linit.cpp").write_text(
                "    if (FFlag::LuauSandboxFreezesVectorMetatable)\n    {\n",
                encoding="utf-8",
            )
            (vm / "lstate.cpp").write_text(
                "    L1->base_ci = luaM_newarray(L, BASIC_CI_SIZE, CallInfo, L1->memcat);\n"
                "    luaM_freearray(L, L1->base_ci, L1->size_ci, CallInfo, L1->memcat);\n",
                encoding="utf-8",
            )
            (vm / "ldo.h").write_text(
                "#define saveci(L, p) check_exp((p) >= L->base_ci && (p) <= L->base_ci + L->size_ci, (char*)(p) - (char*)L->base_ci)\n"
                "#define restoreci(L, n) check_exp((n) >= 0 && (size_t)(n) <= sizeof(CallInfo) * L->size_ci, (CallInfo*)((char*)L->base_ci + (n)))\n",
                encoding="utf-8",
            )
            (vm / "ldo.cpp").write_text(
                "    luaM_reallocarray(L, L->base_ci, L->size_ci, newsize, CallInfo, L->memcat);\n"
                "CallInfo* luaD_growCI(lua_State* L)\n{\n"
                "    // allow extra stack space to handle stack overflow in xpcall\n"
                "    const int hardlimit = LUAI_MAXCALLS + (LUAI_MAXCALLS >> 3);\n\n"
                "    if (L->size_ci >= hardlimit)\n        return nullptr;\n}\n"
                '    if (L->nCcalls == LUAI_MAXCCALLS)\n        luaG_runerror(L, "C stack overflow");\n',
                encoding="utf-8",
            )
            build_luau.patch_luau_source(src)
            build_luau.patch_luau_source(src)  # Must succeed idempotently
            self.assertIn("is_harness_closure", (vm / "ldo.cpp").read_text(encoding="utf-8"))
            self.assertIn("false && FFlag::LuauSandboxFreezesVectorMetatable", (vm / "linit.cpp").read_text(encoding="utf-8"))

    def test_moonveil_v2_and_no_credit_banners(self) -> None:
        from deobfuscators.moonveil.moonveil.exportsource import banner, render
        self.assertEqual(banner, "")
        rendered, _ = render("-- old\nlocal old = 42\nprint(old)\n")
        self.assertNotIn("Axomic", rendered)
        self.assertNotIn("youtube.com", rendered)
        self.assertNotIn("discord.gg", rendered)
        self.assertEqual(rendered, "print(42)\n")

        forbidden = (
            "deobfuscated by",
            "Deobfed by",
            "made by 2zvh",
            "by 2zvh",
            "Axomic",
            "youtube.com/@axos0022",
            "discord.gg/Sps39CydcZ",
            "discord.gg/qteAQmfJmP",
            "LeakD",
            "omniDBF",
            "dsc.gg/odbf",
        )

        # Tool registry display names and output formatters must not expose third-party credits
        for t in list_deobfuscators(luau_bin=resolve_luau()):
            for tok in forbidden:
                self.assertNotIn(tok.lower(), t["name"].lower())

        if shutil.which("node"):
            clyde_p = subprocess.run(
                [
                    "node",
                    "-e",
                    "const c=require('./deobfuscators/clyde/clyde_static_deob');"
                    "const r=c.deobfuscateClyde('print(1)');"
                    "console.log(JSON.stringify(r));",
                ],
                cwd=str(ROOT), capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(clyde_p.returncode, 0, clyde_p.stderr)
            for tok in forbidden:
                self.assertNotIn(tok.lower(), clyde_p.stdout.lower())

            prom_p = subprocess.run(
                [
                    "node",
                    "-e",
                    "const p=require('./deobfuscators/prom_axom/src/pipeline');"
                    "if(p.attribution!=='')process.exit(2);",
                ],
                cwd=str(ROOT), capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(prom_p.returncode, 0, prom_p.stderr)


if __name__ == "__main__":
    unittest.main()
