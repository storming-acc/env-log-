#!/usr/bin/env python3
"""End-to-end CLI and Luau integration tests for envlog.py."""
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
ENVLOG = ROOT / "envlog.py"
LUAU_TESTS = ROOT / "tests" / "test_luau.luau"


def resolve_luau() -> str | None:
    cand = os.environ.get("LUAU_EXECUTABLE")
    if cand and (Path(cand).is_file() or shutil.which(cand)):
        return cand
    return shutil.which("luau")


def run_cli(
    args: list[str],
    *,
    stdin_bytes: bytes | None = None,
    luau_bin: str | None = None,
) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    if luau_bin:
        env["LUAU_EXECUTABLE"] = luau_bin
    return subprocess.run(
        [sys.executable, str(ENVLOG), *args],
        input=stdin_bytes,
        capture_output=True,
        env=env,
        timeout=30,
    )


class EnvlogCliTests(unittest.TestCase):
    luau_bin: str | None = None

    @classmethod
    def setUpClass(cls) -> None:
        cls.luau_bin = resolve_luau()
        if not cls.luau_bin:
            raise unittest.SkipTest("luau binary not found (set LUAU_EXECUTABLE or install luau)")

    def test_luau_module_suite(self) -> None:
        assert self.luau_bin is not None
        res = subprocess.run(
            [self.luau_bin, str(LUAU_TESTS)],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(res.returncode, 0, msg=f"stderr:\n{res.stderr}\nstdout:\n{res.stdout}")
        self.assertIn("ALL LUAU TESTS PASSED", res.stdout)

    def test_stdin_readme_snippet_and_summary(self) -> None:
        snippet = (
            b'local Players = game:GetService("Players")\n'
            b'local p = Instance.new("Part")\n'
            b"p.Size = Vector3.new(10, 1, 10)\n"
            b"p.Parent = workspace\n"
            b"print(p.Name, p.Size.X)\n"
        )
        res = run_cli(["-"], stdin_bytes=snippet, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        stdout = res.stdout.decode("utf-8")
        stderr = res.stderr.decode("utf-8")
        self.assertEqual(
            stdout,
            'local players = game:GetService("Players")\n'
            'local part = Instance.new("Part")\n'
            "part.Size = Vector3.new(10, 1, 10)\n"
            "part.Parent = workspace\n"
            'print("Part", 10)\n',
        )
        self.assertIn("SUMMARY\tevents=5\tops=665\tinstances=1", stderr)
        self.assertIn("service:Players=1", stderr)

    def test_file_input_raw_and_filter_and_no_summary(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            script = Path(td) / "demo.luau"
            script.write_text(
                'local p = Instance.new("Part")\n'
                'p.Name = "Box"\n'
                'print("hello", 123)\n'
                'warn("careful")\n',
                encoding="utf-8",
            )
            r_raw = run_cli([str(script), "--raw", "--no-summary"], luau_bin=self.luau_bin)
            self.assertEqual(r_raw.returncode, 0)
            self.assertEqual(r_raw.stdout.decode("utf-8"), "hello\t123\ncareful\n")
            self.assertEqual(r_raw.stderr.decode("utf-8"), "")

            r_filt = run_cli([str(script), "--filter", "create,warn", "--no-summary"], luau_bin=self.luau_bin)
            self.assertEqual(r_filt.returncode, 0)
            self.assertEqual(
                r_filt.stdout.decode("utf-8"),
                'local part = Instance.new("Part")\nwarn("careful")\n',
            )

    def test_json_output_reads_and_unknown(self) -> None:
        snippet = (
            b'local p = Instance.new("Part")\n'
            b"local _ = p.Name\n"
            b"local _u = p.DoesNotExistAtAll\n"
            b'print("ok")\n'
        )
        res = run_cli(["-", "--json", "--log-reads"], stdin_bytes=snippet, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        data = json.loads(res.stdout.decode("utf-8"))
        self.assertTrue(data["ok"])
        self.assertFalse(data["timed_out"])
        self.assertIsNone(data["load_error"])
        self.assertIsNone(data["runtime_error"])
        kinds = [e["kind"] for e in data["events"]]
        self.assertIn("get", kinds)
        self.assertIn("create", kinds)
        self.assertIn("print", kinds)
        self.assertEqual(data["raw_prints"], ["ok"])
        self.assertIsInstance(data["summary"]["classes"], dict)
        self.assertIsInstance(data["summary"]["services"], dict)
        self.assertEqual(data["summary"]["services"], {})
        self.assertEqual(data["summary"]["unknown"].get("Part.DoesNotExistAtAll"), 1)

    def test_log_unknown_in_summary(self) -> None:
        snippet = b'local p = Instance.new("Part")\nlocal _ = p.BogusField\n'
        res = run_cli(["-", "--log-unknown"], stdin_bytes=snippet, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        self.assertIn("unknown:Part.BogusField=1", res.stderr.decode("utf-8"))

    def test_byte_encoding_special_strings_and_utf8(self) -> None:
        snippet = (
            'local s = "quote\\"slash\\\\nl\\n]=]😀"\n'
            "print(s)\n"
        ).encode("utf-8")
        res = run_cli(["-", "--raw", "--no-summary"], stdin_bytes=snippet, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        self.assertEqual(res.stdout.decode("utf-8"), 'quote"slash\\nl\n]=]😀\n')

    def test_load_error_returns_1(self) -> None:
        res = run_cli(["-"], stdin_bytes=b"local x =", luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 1)
        self.assertTrue(res.stdout.decode("utf-8").startswith("LOAD_ERROR\t"))

        res_json = run_cli(["-", "--json"], stdin_bytes=b"local x =", luau_bin=self.luau_bin)
        self.assertEqual(res_json.returncode, 1)
        data = json.loads(res_json.stdout.decode("utf-8"))
        self.assertFalse(data["ok"])
        self.assertIsNotNone(data["load_error"])

    def test_runtime_error_and_budget_and_strict_exit(self) -> None:
        inf_loop = b'print("start")\nwhile true do local _ = Vector3.new(1,2,3) end\n'
        r_default = run_cli(["-", "--budget", "500"], stdin_bytes=inf_loop, luau_bin=self.luau_bin)
        self.assertEqual(r_default.returncode, 0)
        self.assertIn('print("start")', r_default.stdout.decode("utf-8"))
        self.assertIn("RUNTIME_ERROR\tinstruction budget exceeded", r_default.stderr.decode("utf-8"))

        r_strict = run_cli(["-", "--budget", "500", "--strict-exit"], stdin_bytes=inf_loop, luau_bin=self.luau_bin)
        self.assertEqual(r_strict.returncode, 1)
        self.assertIn("RUNTIME_ERROR\tinstruction budget exceeded", r_strict.stderr.decode("utf-8"))

    def test_max_instances_limit(self) -> None:
        code = b'for i = 1, 10 do Instance.new("Part") end\n'
        res = run_cli(["-", "--max-instances", "3", "--strict-exit"], stdin_bytes=code, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 1)
        self.assertIn("RUNTIME_ERROR\tinstance limit exceeded", res.stderr.decode("utf-8"))

    def test_timeout_streams_partial_events_and_exits_124(self) -> None:
        code = b'local p = Instance.new("Part")\nprint("before_hang")\nwhile true do end\n'
        res = run_cli(["-", "--timeout", "0.4", "--opt", "0"], stdin_bytes=code, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 124)
        self.assertIn("timed out after 0.4s", res.stderr.decode("utf-8"))
        if shutil.which("stdbuf"):
            stdout = res.stdout.decode("utf-8")
            self.assertIn('local part = Instance.new("Part")', stdout)
            self.assertIn('print("before_hang")', stdout)

        r_json = run_cli(["-", "--timeout", "0.3", "--json"], stdin_bytes=code, luau_bin=self.luau_bin)
        self.assertEqual(r_json.returncode, 124)
        data = json.loads(r_json.stdout.decode("utf-8"))
        self.assertFalse(data["ok"])
        self.assertTrue(data["timed_out"])

    def test_optimization_levels(self) -> None:
        for opt in ("0", "1", "2"):
            res = run_cli(["-", "-O", opt, "--raw", "--no-summary"], stdin_bytes=b'print("o' + opt.encode() + b'")\n', luau_bin=self.luau_bin)
            self.assertEqual(res.returncode, 0)
            self.assertEqual(res.stdout.decode("utf-8"), f"o{opt}\n")

    def test_top_level_return_event(self) -> None:
        res = run_cli(["-", "--no-summary"], stdin_bytes=b'print("msg")\nreturn "msg", 7\n', luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        self.assertEqual(res.stdout.decode("utf-8"), 'print("msg")\nreturn "msg", 7\n')

        res_filt = run_cli(["-", "--filter", "return", "--no-summary"], stdin_bytes=b'print("msg")\nreturn "msg"\n', luau_bin=self.luau_bin)
        self.assertEqual(res_filt.returncode, 0)
        self.assertEqual(res_filt.stdout.decode("utf-8"), 'return "msg"\n')

    def test_debug_isolation_and_runservice_step(self) -> None:
        snippet = (
            b'print(debug.info(print, "s"))\n'
            b'print(debug.traceback("tb"))\n'
            b'local rs = game:GetService("RunService")\n'
            b"local dt = rs.Heartbeat:Wait()\n"
            b"print(dt > 0)\n"
        )
        res = run_cli(["-", "--raw", "--no-summary"], stdin_bytes=snippet, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        out = res.stdout.decode("utf-8")
        self.assertIn("[C]\n", out)
        self.assertIn("tb\nstdin:2\n", out)
        self.assertNotIn("run_target.luau", out)
        self.assertNotIn("sandbox.luau", out)
        self.assertTrue(out.rstrip().endswith("true"))

    def test_roblox_fidelity_guards_and_enums(self) -> None:
        snippet = (
            b'assert(getmetatable("") == "The metatable is locked")\n'
            b'assert(RaycastParams.new().FilterType == Enum.RaycastFilterType.Exclude)\n'
            b'assert(game.PlaceId > 0 and game:IsLoaded())\n'
            b'assert(not pcall(function() return Instance.new("NotAClass") end))\n'
            b'assert(not pcall(function() return game:GetService("NotAService") end))\n'
            b'assert(not pcall(function() return game:FindService("NotAService") end))\n'
            b'assert(game:FindService("Part") == nil)\n'
            b'assert(game:FindService("SoundService") ~= nil)\n'
            b'print(Enum.Font.GothamMedium.Value, #Enum:GetEnums())\n'
        )
        res = run_cli(["-", "--raw", "--no-summary"], stdin_bytes=snippet, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        self.assertEqual(res.stdout.decode("utf-8"), "18\t664\n")

    def test_strict_members_flag(self) -> None:
        res_default = run_cli(
            ["-", "--raw", "--no-summary"],
            stdin_bytes=b'local p = Instance.new("Part")\nprint(p.NoSuchMember)\n',
            luau_bin=self.luau_bin,
        )
        self.assertEqual(res_default.returncode, 0)
        self.assertEqual(res_default.stdout.decode("utf-8"), "nil\n")

        res_strict = run_cli(
            ["-", "--strict-members", "--strict-exit", "--no-summary"],
            stdin_bytes=b'local p = Instance.new("Part")\nprint(p.NoSuchMember)\n',
            luau_bin=self.luau_bin,
        )
        self.assertEqual(res_strict.returncode, 1)
        self.assertIn('NoSuchMember is not a valid member of Part "Part"', res_strict.stderr.decode("utf-8"))

    def test_executor_default_and_no_executor_opt_out(self) -> None:
        vanilla = run_cli(
            ["-", "--no-executor", "--raw", "--no-summary"],
            stdin_bytes=b"print(writefile == nil, getgenv == nil, identifyexecutor == nil)\n",
            luau_bin=self.luau_bin,
        )
        self.assertEqual(vanilla.returncode, 0)
        self.assertEqual(vanilla.stdout.decode("utf-8"), "true\ttrue\ttrue\n")

        exec_script = (
            b'writefile("dir/cfg.txt", "abc")\n'
            b'local g = Instance.new("ScreenGui")\n'
            b"g.Parent = gethui()\n"
            b'print(identifyexecutor(), getexecutorname(), readfile("dir/cfg.txt"), isfolder("dir"))\n'
        )
        # Executor mode is enabled by default (no --executor needed)
        res = run_cli(["-", "--no-summary"], stdin_bytes=exec_script, luau_bin=self.luau_bin)
        self.assertEqual(res.returncode, 0)
        stdout = res.stdout.decode("utf-8")
        self.assertIn('writefile("dir/cfg.txt", "abc")', stdout)
        self.assertIn("screenGui.Parent = gethui()", stdout)
        self.assertIn('print("Wave", "Wave", "abc", true)', stdout)

        # Explicit --executor flag continues to work
        res_explicit = run_cli(
            ["-", "--executor", "--raw", "--no-summary"],
            stdin_bytes=b"print(getexecutorname())\n",
            luau_bin=self.luau_bin,
        )
        self.assertEqual(res_explicit.returncode, 0)
        self.assertEqual(res_explicit.stdout.decode("utf-8"), "Wave\n")

        custom = run_cli(
            ["-", "--executor-name", "Synapse X", "--raw", "--no-summary"],
            stdin_bytes=b"print(identifyexecutor())\n",
            luau_bin=self.luau_bin,
        )
        self.assertEqual(custom.returncode, 0)
        self.assertEqual(custom.stdout.decode("utf-8"), "Synapse X\t1.0\n")

    def test_deobf_and_detect_obf_cli(self) -> None:
        obf_script = (
            b"-- Protected using Luraph Obfuscator\n"
            b"local lIlIlIl1 = LPH_NO_VIRTUALIZE(function()\n"
            b'    print(LPH_ENCSTR("\\072\\105"), 2 + 3 * 4)\n'
            b"end)\n"
            b"lIlIlIl1()\n"
        )
        det = run_cli(["-", "--detect-obf", "--json"], stdin_bytes=obf_script, luau_bin=self.luau_bin)
        self.assertEqual(det.returncode, 0)
        det_json = json.loads(det.stdout.decode("utf-8"))
        self.assertIn("Luraph", det_json["obfuscators"])
        self.assertEqual(det_json["confidence"], "high")

        deobf_only = run_cli(["-", "--deobf-only", "--json"], stdin_bytes=obf_script, luau_bin=self.luau_bin)
        self.assertEqual(deobf_only.returncode, 0)
        do_json = json.loads(deobf_only.stdout.decode("utf-8"))
        self.assertIn('print("Hi", 14)', do_json["source"])
        self.assertNotIn("LPH_NO_VIRTUALIZE", do_json["source"])

        run_deobf = run_cli(["-", "--deobf", "--json"], stdin_bytes=obf_script, luau_bin=self.luau_bin)
        self.assertEqual(run_deobf.returncode, 0)
        rd_json = json.loads(run_deobf.stdout.decode("utf-8"))
        self.assertTrue(rd_json["ok"])
        self.assertEqual(rd_json["raw_prints"], ["Hi\t14"])
        self.assertIn("Luraph", rd_json["deobf"]["obfuscators"])

    def test_trace_stdlib_under_no_executor_and_provenance(self) -> None:
        script = (
            b"assert(getgenv == nil and hookfunction == nil and writefile == nil)\n"
            b'for _, fn in {string.char, string.sub, table.concat, tostring, select, unpack, debug.info} do\n'
            b'    local s, l = debug.info(fn, "sl")\n'
            b'    assert(s == "[C]" and l == -1, "provenance check failed")\n'
            b"end\n"
            b"local decoded = string.char(72, 101, 108, 108, 111)\n"
            b'local svc = table.concat({"Play", "ers"})\n'
            b"print(decoded, svc)\n"
        )
        res = run_cli(
            ["-", "--no-executor", "--trace-stdlib", "--json"],
            stdin_bytes=script,
            luau_bin=self.luau_bin,
        )
        self.assertEqual(res.returncode, 0)
        data = json.loads(res.stdout.decode("utf-8"))
        self.assertTrue(data["ok"], msg=f"runtime_error={data.get('runtime_error')}")
        self.assertEqual(data["raw_prints"], ["Hello\tPlayers"])
        stdlib_texts = [e["text"] for e in data["events"] if e["kind"] == "stdlib"]
        self.assertTrue(any('string.char -> "Hello"' in t for t in stdlib_texts), msg=str(stdlib_texts))
        self.assertTrue(any('table.concat -> "Players"' in t for t in stdlib_texts), msg=str(stdlib_texts))

    def test_invalid_cli_args(self) -> None:
        self.assertEqual(run_cli(["missing_file_xyz.luau"], luau_bin=self.luau_bin).returncode, 1)
        self.assertEqual(run_cli(["-", "--timeout", "-1"], stdin_bytes=b"", luau_bin=self.luau_bin).returncode, 2)
        self.assertEqual(run_cli(["-", "--budget", "nan"], stdin_bytes=b"", luau_bin=self.luau_bin).returncode, 2)


if __name__ == "__main__":
    unittest.main()
