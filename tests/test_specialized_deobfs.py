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
    list_deobfuscators,
    normalize_tool_name,
    run_deobfuscator,
)
from deobfuscators.f77.deobf77 import deobfuscate_77, detect_77
from deobfuscators.ib2.ib2_deobf import deobfuscate_ib2, detect_ib2, strip_ib2_const_encryption
from deobfuscators.moonsec.moonsec_deobf import deobfuscate_moonsec, detect_moonsec


def resolve_luau() -> str | None:
    cand = os.environ.get("LUAU_EXECUTABLE")
    if cand and (Path(cand).is_file() or shutil.which(cand)):
        return cand
    return shutil.which("luau")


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


if __name__ == "__main__":
    unittest.main()
