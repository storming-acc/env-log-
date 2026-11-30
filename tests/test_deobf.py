#!/usr/bin/env python3
"""Unit tests for static deobfuscation passes and obfuscator fingerprinting."""
from __future__ import annotations

import base64
import os
import shutil
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from deobf import deobfuscate, detect_obfuscator


def resolve_luau() -> str | None:
    cand = os.environ.get("LUAU_EXECUTABLE")
    if cand and (Path(cand).is_file() or shutil.which(cand)):
        return cand
    return shutil.which("luau")


class DeobfUnitTests(unittest.TestCase):
    def test_obfuscator_detection_families(self) -> None:
        self.assertIn("Luraph", detect_obfuscator("-- Protected using Luraph Obfuscator v14.2\nlocal x = LPH_JIT(function() end)").obfuscators)
        self.assertIn("Moonsec", detect_obfuscator("-- MoonSec V3\nlocal function a(b,c,d) getfenv() end").obfuscators)
        self.assertIn("IronBrew2", detect_obfuscator("local function BitXOR() end local function gBits32() end while true do local _ = Inst[1] break end").obfuscators)
        self.assertIn("PSU", detect_obfuscator("-- Obfuscated using PSU\nlocal blob = 'PSU|1234'").obfuscators)
        self.assertIn("Prometheus", detect_obfuscator("-- This file was protected with Prometheus\nlocal v0 = {'a','b'}\nfor v1 = 1, #v0 do end").obfuscators)
        self.assertIn("WeAreDevs", detect_obfuscator("--[[ v1.0.0 https://wearedevs.net/obfuscator ]]\nloadstring(string.char(65))()").obfuscators)
        self.assertIn("LuaObfuscator", detect_obfuscator("-- LuaObfuscator.com\nprint(1)").obfuscators)

        clean = detect_obfuscator("local p = Instance.new('Part')\np.Parent = workspace\n")
        self.assertEqual(clean.obfuscators, [])
        self.assertEqual(clean.confidence, "none")
        self.assertFalse(clean.is_vm_obfuscated)

    def test_luraph_macros_escapes_and_confusables(self) -> None:
        src = (
            "-- Protected using Luraph Obfuscator v14\n"
            "local lIllII1llI = LPH_NO_VIRTUALIZE(function(IIl1Il1llI)\n"
            '    local _0x1f = LPH_ENCSTR("\\072\\101\\108\\108\\111\\x20\\x57\\x6f\\x72\\x6c\\x64")\n'
            "    if 10 + 5 == 15 then\n"
            "        print(_0x1f, LPH_ENCNUM(2 + 3 * 4))\n"
            "    elseif false then\n"
            '        print("dead_elseif")\n'
            "    else\n"
            '        print("dead")\n'
            "    end\n"
            "end)\n"
            "lIllII1llI(1)\n"
        )
        res = deobfuscate(src)
        self.assertIn("Luraph", res.detection.obfuscators)
        self.assertIn('"Hello World"', res.source)
        self.assertIn("14", res.source)
        self.assertNotIn("LPH_NO_VIRTUALIZE", res.source)
        self.assertNotIn("LPH_ENCSTR", res.source)
        self.assertNotIn("LPH_ENCNUM", res.source)
        self.assertNotIn("lIllII1llI", res.source)
        self.assertNotIn("dead_elseif", res.source)
        self.assertNotIn('"dead"', res.source)
        self.assertIn("var_1", res.source)

        # --no-rename preserves original identifiers
        no_ren = deobfuscate(src, rename_vars=False)
        self.assertIn("lIllII1llI", no_ren.source)

    def test_prometheus_rotated_array_bit32_and_method_sugar(self) -> None:
        src = (
            "-- Protected with Prometheus\n"
            'local v0 = {"World", "Players", "GetService", "Hello"}\n'
            "for v1 = 1, 1 do table.insert(v0, table.remove(v0, 1)) end\n"
            "local svc = game[v0[2]](game, v0[1])\n"
            'while false do print("never") end\n'
            "print(v0[3], v0[4], bit32.bxor(100, 3) + 1)\n"
        )
        res = deobfuscate(src)
        self.assertIn("Prometheus", res.detection.obfuscators)
        self.assertIn('local svc = game:GetService("Players")', res.source)
        self.assertIn('print("Hello", "World", 104)', res.source)
        self.assertNotIn("local v0 =", res.source)
        self.assertNotIn("never", res.source)

    def test_wearedevs_nested_loader_and_string_decoders(self) -> None:
        inner = (
            'local p = Instance["new"](string.char(80, 97, 114, 116));'
            'p["Name"] = table.concat({"My", "Part"});'
            'print(p.Name, string.reverse("cba"), string.char(65):lower())'
        )
        b64 = base64.b64encode(inner.encode("utf-8")).decode("ascii")
        src = f'--[[ v1.0.0 https://wearedevs.net/obfuscator ]]\nloadstring(base64_decode("{b64}"))()'
        res = deobfuscate(src)
        self.assertEqual(res.unwrapped_layers, 1)
        self.assertIn("WeAreDevs", res.detection.obfuscators)
        self.assertIn('Instance.new("Part")', res.source)
        self.assertIn('p.Name = "MyPart"', res.source)
        self.assertIn('"abc"', res.source)
        self.assertIn('("A"):lower()', res.source)

    def test_operator_precedence_and_luau_if_expr_preservation(self) -> None:
        src = (
            "local x = 10\n"
            "local a = x - 1 + 2\n"
            "local b = 1 + 2 + 3\n"
            "local c = 2 ^ 3 ^ 2\n"
            'local d = if x > 5 then "big" else "small"\n'
            "print(a, b, c, d)\n"
        )
        res = deobfuscate(src)
        # Left-assoc subtraction must NOT turn `x - 1 + 2` into `x - 3`
        self.assertIn("local a = x - 1 + 2", res.source)
        self.assertIn("local b = 6", res.source)
        self.assertIn("local c = 512", res.source)
        self.assertIn('local d = if x > 5 then "big" else "small"', res.source)

    def test_semantic_equivalence_under_envlog(self) -> None:
        luau_bin = resolve_luau()
        if not luau_bin:
            self.skipTest("luau CLI binary not found (set LUAU_EXECUTABLE)")
        obf_src = (
            "-- Protected with Prometheus\n"
            'local v0 = {"C", "Part", "A", "B"}\n'
            "for v1 = 1, 2 do table.insert(v0, table.remove(v0, 1)) end\n"
            "local lIlIIl1l = LPH_NO_VIRTUALIZE(function(n)\n"
            "    return n + (bit32.band(0xFF, 0x0F) + 2)\n"
            "end)\n"
            "local p = Instance[v0[4] == \"Part\" and \"new\" or \"bad\"](v0[4])\n"
            'p["Name"] = string.char(84, 101, 115, 116)\n'
            'if false then p.Name = "Wrong" end\n'
            "print(v0[1], v0[2], v0[3], p.Name, lIlIIl1l(5))\n"
        )
        res = deobfuscate(obf_src)
        env = os.environ.copy()
        env["LUAU_EXECUTABLE"] = luau_bin
        run_orig = subprocess.run(
            [sys.executable, str(ROOT / "envlog.py"), "-", "--raw", "--no-summary", "--strict-exit"],
            input=obf_src.encode("utf-8"),
            capture_output=True,
            env=env,
            timeout=15,
        )
        run_deobf = subprocess.run(
            [sys.executable, str(ROOT / "envlog.py"), "-", "--raw", "--no-summary", "--strict-exit"],
            input=res.source.encode("utf-8"),
            capture_output=True,
            env=env,
            timeout=15,
        )
        self.assertEqual(run_orig.returncode, 0, run_orig.stderr.decode("utf-8"))
        self.assertEqual(run_deobf.returncode, 0, run_deobf.stderr.decode("utf-8"))
        self.assertEqual(run_orig.stdout.decode("utf-8"), "A\tB\tC\tTest\t22\n")
        self.assertEqual(run_deobf.stdout.decode("utf-8"), run_orig.stdout.decode("utf-8"))


if __name__ == "__main__":
    unittest.main()
