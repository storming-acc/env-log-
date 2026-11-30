#!/usr/bin/env python3
"""Shared Lua 5.1 bytecode IR, binary (.luac) emitter, disassembler, and source lifter.

Used by deobf77.py (77fuscator), moonsec_deobf.py (MoonSec V3), ib2_deobf.py
(IronBrew2 / PSU), and arcway_deobf.py (Arcway Lua 5.1 chunk lifting).
"""
from __future__ import annotations

import math
import re
import struct
from dataclasses import dataclass, field
from typing import Any


# Stock Lua 5.1 opcodes (lopcodes.h order)
OP_MOVE = 0
OP_LOADK = 1
OP_LOADBOOL = 2
OP_LOADNIL = 3
OP_GETUPVAL = 4
OP_GETGLOBAL = 5
OP_GETTABLE = 6
OP_SETGLOBAL = 7
OP_SETUPVAL = 8
OP_SETTABLE = 9
OP_NEWTABLE = 10
OP_SELF = 11
OP_ADD = 12
OP_SUB = 13
OP_MUL = 14
OP_DIV = 15
OP_MOD = 16
OP_POW = 17
OP_UNM = 18
OP_NOT = 19
OP_LEN = 20
OP_CONCAT = 21
OP_JMP = 22
OP_EQ = 23
OP_LT = 24
OP_LE = 25
OP_TEST = 26
OP_TESTSET = 27
OP_CALL = 28
OP_TAILCALL = 29
OP_RETURN = 30
OP_FORLOOP = 31
OP_FORPREP = 32
OP_TFORLOOP = 33
OP_SETLIST = 34
OP_CLOSE = 35
OP_CLOSURE = 36
OP_VARARG = 37

OP_NAMES = (
    "MOVE", "LOADK", "LOADBOOL", "LOADNIL", "GETUPVAL", "GETGLOBAL", "GETTABLE",
    "SETGLOBAL", "SETUPVAL", "SETTABLE", "NEWTABLE", "SELF", "ADD", "SUB", "MUL",
    "DIV", "MOD", "POW", "UNM", "NOT", "LEN", "CONCAT", "JMP", "EQ", "LT", "LE",
    "TEST", "TESTSET", "CALL", "TAILCALL", "RETURN", "FORLOOP", "FORPREP",
    "TFORLOOP", "SETLIST", "CLOSE", "CLOSURE", "VARARG",
)

ABX_OPS = frozenset({OP_LOADK, OP_GETGLOBAL, OP_SETGLOBAL, OP_CLOSURE})
ASBX_OPS = frozenset({OP_JMP, OP_FORLOOP, OP_FORPREP})
COND_OPS = frozenset({OP_EQ, OP_LT, OP_LE, OP_TEST, OP_TESTSET})

LUA_KEYWORDS = frozenset({
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
    "if", "in", "local", "nil", "not", "or", "repeat", "return", "then",
    "true", "until", "while",
})

_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


@dataclass
class LuaConst:
    kind: str  # "nil", "bool", "number", "string"
    value: Any = None
    tampered: bool = False

    def format_short(self) -> str:
        if self.kind == "string":
            if self.tampered:
                return "<tampered>"
            return quote_lua_string(str(self.value))
        if self.kind == "number":
            return format_lua_number(self.value)
        if self.kind == "bool":
            return "true" if self.value else "false"
        return "nil"


@dataclass
class LuaInstr:
    op: int
    a: int = 0
    b: int = 0
    c: int = 0
    bx: int = -1
    target: int = -1  # 0-based target PC for JMP / FORPREP / FORLOOP
    old_pc: int = -1

    def __str__(self) -> str:
        name = OP_NAMES[self.op] if 0 <= self.op < len(OP_NAMES) else f"OP_{self.op}"
        if self.op in ABX_OPS:
            return f"{name:9s} A={self.a} Bx={self.bx}"
        if self.op in ASBX_OPS:
            return f"{name:9s} A={self.a} -> {self.target}"
        return f"{name:9s} A={self.a} B={self.b} C={self.c}"


@dataclass
class LuaProto:
    param_count: int = 0
    num_upvalues: int = 0
    max_stack: int = 2
    is_vararg: int = 0
    code: list[LuaInstr] = field(default_factory=list)
    constants: list[LuaConst] = field(default_factory=list)
    children: list[LuaProto] = field(default_factory=list)
    upvalue_names: list[str] = field(default_factory=list)
    unliftable_count: int = 0
    note: str = ""


def is_lua_ident(name: Any) -> bool:
    return isinstance(name, str) and bool(_IDENT_RE.match(name)) and name not in LUA_KEYWORDS


def format_lua_number(val: int | float) -> str:
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, int):
        return str(val)
    if math.isnan(val):
        return "(0/0)"
    if math.isinf(val):
        return "(1/0)" if val > 0 else "(-1/0)"
    if val == 0.0:
        return "0"
    if float(int(val)) == val and abs(val) < 1e16:
        return str(int(val))
    return repr(val)


def quote_lua_string(s: str) -> str:
    if isinstance(s, bytes):
        raw = s
    else:
        raw = s.encode("latin-1", errors="replace")
    out = ['"']
    for b in raw:
        if b == 0x22:
            out.append('\\"')
        elif b == 0x5C:
            out.append("\\\\")
        elif b == 0x0A:
            out.append("\\n")
        elif b == 0x0D:
            out.append("\\r")
        elif b == 0x09:
            out.append("\\t")
        elif 0x20 <= b <= 0x7E:
            out.append(chr(b))
        else:
            out.append(f"\\{b:03d}")
    out.append('"')
    return "".join(out)


def encode_luac_word(ins: LuaInstr, pc: int) -> int:
    op = ins.op & 0x3F
    a = ins.a & 0xFF
    if ins.op in ABX_OPS:
        bx = ins.bx & 0x3FFFF
        return op | (a << 6) | (bx << 14)
    if ins.op in ASBX_OPS:
        sbx = ins.target - (pc + 1)
        ubx = (sbx + 131071) & 0x3FFFF
        return op | (a << 6) | (ubx << 14)
    b = ins.b & 0x1FF
    c = ins.c & 0x1FF
    return op | (a << 6) | (c << 14) | (b << 23)


def write_luac(root: LuaProto) -> bytes:
    """Serialize a LuaProto tree into standard Lua 5.1 binary chunk bytes."""
    buf = bytearray(b"\x1bLua\x51\x00\x01\x04\x08\x04\x08\x00")

    def w_str(s: str) -> None:
        b = s.encode("latin-1", errors="replace")
        buf.extend(struct.pack("<Q", len(b) + 1))
        buf.extend(b)
        buf.append(0)

    def w_proto(p: LuaProto, is_root: bool) -> None:
        w_str("=deobfuscated" if is_root else "")
        buf.extend(struct.pack("<iiBBBB", 0, 0, p.num_upvalues & 0xFF, p.param_count & 0xFF, p.is_vararg & 0xFF, max(2, min(255, p.max_stack))))
        buf.extend(struct.pack("<i", len(p.code)))
        for pc, ins in enumerate(p.code):
            buf.extend(struct.pack("<I", encode_luac_word(ins, pc)))
        buf.extend(struct.pack("<i", len(p.constants)))
        for k in p.constants:
            if k.kind == "bool":
                buf.append(1)
                buf.append(1 if k.value else 0)
            elif k.kind == "number":
                buf.append(3)
                buf.extend(struct.pack("<d", float(k.value)))
            elif k.kind == "string" and not k.tampered:
                buf.append(4)
                w_str(str(k.value))
            else:
                buf.append(0)
        buf.extend(struct.pack("<i", len(p.children)))
        for ch in p.children:
            w_proto(ch, False)
        # empty debug sections (lineinfo, locvars, upvalues)
        buf.extend(struct.pack("<iii", 0, 0, 0))

    w_proto(root, True)
    return bytes(buf)


def disassemble_proto(root: LuaProto, label: str = "main", depth: int = 0) -> str:
    """Produce readable luac-style textual disassembly."""
    out: list[str] = []
    indent = "  " * depth
    out.append(
        f"{indent}; function {label} (params={root.param_count}, upvals={root.num_upvalues}, "
        f"stack={root.max_stack}, vararg={root.is_vararg}, instrs={len(root.code)}, consts={len(root.constants)})"
    )
    if root.note:
        out.append(f"{indent}; {root.note}")

    def k_str(idx: int) -> str:
        if 0 <= idx < len(root.constants):
            return root.constants[idx].format_short()
        return f"K?{idx}"

    def rk_str(val: int) -> str:
        if val >= 256:
            return k_str(val - 256)
        return f"R{val}"

    for pc, ins in enumerate(root.code):
        op = OP_NAMES[ins.op] if 0 <= ins.op < len(OP_NAMES) else f"OP_{ins.op}"
        comment = ""
        if ins.op == OP_LOADK:
            args = f"{ins.a:3d} {-1 - ins.bx:5d}"
            comment = f"; {k_str(ins.bx)}"
        elif ins.op in (OP_GETGLOBAL, OP_SETGLOBAL):
            args = f"{ins.a:3d} {-1 - ins.bx:5d}"
            comment = f"; {k_str(ins.bx)}"
        elif ins.op == OP_CLOSURE:
            args = f"{ins.a:3d} {ins.bx:5d}"
            comment = f"; proto[{ins.bx}]"
        elif ins.op in ASBX_OPS:
            sbx = ins.target - (pc + 1) if ins.target >= 0 else 0
            args = f"{ins.a:3d} {sbx:5d}"
            comment = f"; to [{ins.target}]"
        else:
            args = f"{ins.a:3d} {ins.b:4d} {ins.c:4d}"
            if ins.op in (OP_GETTABLE, OP_SELF):
                comment = f"; {rk_str(ins.b)}[{rk_str(ins.c)}]"
            elif ins.op == OP_SETTABLE:
                comment = f"; R{ins.a}[{rk_str(ins.b)}] := {rk_str(ins.c)}"
            elif ins.op in (OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW, OP_EQ, OP_LT, OP_LE):
                comment = f"; {rk_str(ins.b)}, {rk_str(ins.c)}"
        out.append(f"{indent}  [{pc:4d}]  {op:10s}  {args:15s}  {comment}".rstrip())

    for i, child in enumerate(root.children):
        out.append("")
        out.append(disassemble_proto(child, f"{label}/proto_{i}", depth + 1))

    return "\n".join(out)


# =============================================================================
# Readable Lua Source Lifter (Lua 5.1 bytecode -> structured Lua source)
# =============================================================================

_BIN_OPS = {
    OP_ADD: ("+", 6),
    OP_SUB: ("-", 6),
    OP_MUL: ("*", 7),
    OP_DIV: ("/", 7),
    OP_MOD: ("%", 7),
    OP_POW: ("^", 9),
}

_CMP_INV = {
    "==": "~=",
    "~=": "==",
    "<": ">=",
    ">=": "<",
    "<=": ">",
    ">": "<=",
}


def _paren(expr: str, min_prec: int, my_prec: int) -> str:
    return f"({expr})" if my_prec < min_prec else expr


class _ProtoLifter:
    def __init__(self, proto: LuaProto, var_counter: list[int], parent_upvals: list[str] | None = None, is_root: bool = True):
        self.p = proto
        self.vc = var_counter
        self.parent_upvals = parent_upvals or []
        self.is_root = is_root
        self.declared: set[str] = set()
        self.local_vars: dict[int, str] = {}
        self.regs: dict[int, tuple[str, int]] = {}  # reg -> (expr_str, prec)
        self.param_names: list[str] = []
        for i in range(proto.param_count):
            nm = f"arg{i + 1}" if is_root else self.fresh_var("arg")
            self.param_names.append(nm)
            self.regs[i] = (nm, 100)
            self.local_vars[i] = nm
            self.declared.add(nm)
        self.upval_names: list[str] = list(proto.upvalue_names)
        while len(self.upval_names) < proto.num_upvalues:
            idx = len(self.upval_names)
            self.upval_names.append(f"upv{idx + 1}")
        self.fn_reads, self.fn_writes = self._reg_rw_counts(0, len(proto.code))
        self.hoisted: list[str] = []
        for r, wc in sorted(self.fn_writes.items()):
            if wc > 1 and r not in self.local_vars:
                vname = self.fresh_var()
                self.local_vars[r] = vname
                self.declared.add(vname)
                self.regs[r] = (vname, 100)
                self.hoisted.append(vname)

    def fresh_var(self, prefix: str = "v") -> str:
        self.vc[0] += 1
        return f"{prefix}_{self.vc[0]}"

    def k_val(self, idx: int) -> tuple[str, int]:
        if 0 <= idx < len(self.p.constants):
            c = self.p.constants[idx]
            if c.kind == "string" and not c.tampered:
                return (quote_lua_string(str(c.value)), 100)
            if c.kind == "number":
                s = format_lua_number(c.value)
                return (s, 8 if s.startswith("(") is False and s.startswith("-") else 100)
            if c.kind == "bool":
                return ("true" if c.value else "false", 100)
            if c.tampered:
                return ("nil --[[tampered]]", 100)
        return ("nil", 100)

    def k_raw(self, idx: int) -> LuaConst | None:
        if 0 <= idx < len(self.p.constants):
            return self.p.constants[idx]
        return None

    def get_r(self, r: int) -> tuple[str, int]:
        if r in self.regs:
            return self.regs[r]
        name = f"v{r}"
        return (name, 100)

    def get_rk(self, val: int) -> tuple[str, int]:
        if val >= 256:
            return self.k_val(val - 256)
        return self.get_r(val)

    def set_r(self, r: int, expr: str, prec: int = 100) -> None:
        self.regs[r] = (expr, prec)

    def _index_syntax(self, base_expr: str, base_prec: int, key_val: int) -> tuple[str, int]:
        needs_p = base_prec < 90 or base_expr.startswith("{") or base_expr.startswith('"') or base_expr.startswith("'") or base_expr.startswith("function")
        base = f"({base_expr})" if needs_p else base_expr
        if key_val >= 256:
            kc = self.k_raw(key_val - 256)
            if kc and kc.kind == "string" and not kc.tampered and is_lua_ident(kc.value):
                return (f"{base}.{kc.value}", 95)
        kexpr, _ = self.get_rk(key_val)
        return (f"{base}[{kexpr}]", 95)

    def _materialize(self, reg: int, expr: str, lines: list[str], indent: str, allow_inline: bool = True) -> None:
        # Keep simple variable/global names or pure small literals inline unless assigned multiple times or side-effecting
        self.regs[reg] = (expr, 100)

    def _format_cond(self, ins: LuaInstr, negate: bool = False) -> str:
        op = ins.op
        if op == OP_EQ:
            a_flag = ins.a != 0
            # Lua 5.1: skip if (RK(B)==RK(C)) ~= A. Next instr is JMP to false target unless negated.
            use_eq = a_flag if negate else (not a_flag)
            lhs, lp = self.get_rk(ins.b)
            rhs, rp = self.get_rk(ins.c)
            sym = "==" if use_eq else "~="
            return f"{_paren(lhs, 4, lp)} {sym} {_paren(rhs, 4, rp)}"
        if op in (OP_LT, OP_LE):
            a_flag = ins.a != 0
            base_sym = "<" if op == OP_LT else "<="
            if a_flag:
                base_sym = ">=" if op == OP_LT else ">"
            sym = _CMP_INV[base_sym] if negate else base_sym
            lhs, lp = self.get_rk(ins.b)
            rhs, rp = self.get_rk(ins.c)
            return f"{_paren(lhs, 4, lp)} {sym} {_paren(rhs, 4, rp)}"
        if op == OP_TEST:
            # if not (R(A) <=> C) then pc++; else JMP
            c_flag = ins.c != 0
            want_truthy = c_flag if negate else (not c_flag)
            val, vp = self.get_r(ins.a)
            if want_truthy:
                return val
            return f"not {_paren(val, 8, vp)}"
        if op == OP_TESTSET:
            c_flag = ins.c != 0
            want_truthy = c_flag if negate else (not c_flag)
            val, vp = self.get_r(ins.b)
            if want_truthy:
                return val
            return f"not {_paren(val, 8, vp)}"
        return "true"

    def _reg_rw_counts(self, start_pc: int, end_pc: int) -> tuple[dict[int, int], dict[int, int]]:
        """Count reads and writes for each register in [start_pc, end_pc)."""
        reads: dict[int, int] = {}
        writes: dict[int, int] = {}
        code = self.p.code

        def add_r(rk: int) -> None:
            if rk < 256:
                reads[rk] = reads.get(rk, 0) + 1

        def add_w(reg: int) -> None:
            writes[reg] = writes.get(reg, 0) + 1

        for pc in range(start_pc, end_pc):
            ins = code[pc]
            op = ins.op
            if op in (OP_MOVE, OP_UNM, OP_NOT, OP_LEN):
                add_r(ins.b)
                add_w(ins.a)
            elif op in (OP_LOADK, OP_LOADBOOL, OP_GETUPVAL, OP_GETGLOBAL, OP_NEWTABLE, OP_CLOSURE):
                add_w(ins.a)
            elif op == OP_LOADNIL:
                for r in range(ins.a, ins.b + 1):
                    add_w(r)
            elif op in (OP_SETGLOBAL, OP_SETUPVAL):
                add_r(ins.a)
            elif op in (OP_GETTABLE, OP_SELF):
                add_r(ins.b)
                add_r(ins.c)
                add_w(ins.a)
                if op == OP_SELF:
                    add_w(ins.a + 1)
            elif op == OP_SETTABLE:
                add_r(ins.a)
                add_r(ins.b)
                add_r(ins.c)
            elif op in (OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW, OP_EQ, OP_LT, OP_LE):
                add_r(ins.b)
                add_r(ins.c)
                if op in _BIN_OPS:
                    add_w(ins.a)
            elif op == OP_CONCAT:
                for r in range(ins.b, ins.c + 1):
                    add_r(r)
                add_w(ins.a)
            elif op in (OP_TEST, OP_TESTSET):
                add_r(ins.a if op == OP_TEST else ins.b)
                if op == OP_TESTSET:
                    add_w(ins.a)
            elif op in (OP_CALL, OP_TAILCALL):
                add_r(ins.a)
                if ins.b > 1:
                    for r in range(ins.a + 1, ins.a + ins.b):
                        add_r(r)
                elif ins.b == 0:
                    for r in range(ins.a + 1, ins.a + 6):
                        add_r(r)
                if op == OP_CALL and ins.c != 1:
                    add_w(ins.a)
            elif op == OP_RETURN:
                if ins.b > 1:
                    for r in range(ins.a, ins.a + ins.b - 1):
                        add_r(r)
            elif op in (OP_FORPREP, OP_FORLOOP):
                for r in range(ins.a, ins.a + 4):
                    add_r(r)
            elif op == OP_TFORLOOP:
                add_r(ins.a)
                add_r(ins.a + 1)
                add_r(ins.a + 2)
            elif op == OP_SETLIST:
                add_r(ins.a)
        return reads, writes

    def lift_range(
        self,
        start: int,
        end: int,
        indent: str = "",
        top_temp_limit: int = 0,
        *,
        break_target: int | None = None,
        loop_heads: frozenset[int] = frozenset(),
        loop_head: int | None = None,
    ) -> list[str]:
        """Lift instruction range [start, end) to Lua statements."""
        code = self.p.code
        lines: list[str] = []
        pc = start
        reads, writes = self._reg_rw_counts(start, end)
        written_regs: set[int] = set()
        closure_regs: set[int] = set()
        open_top: tuple[int, str] | None = None

        def assign_reg(reg: int, expr: str, prec: int, *, side_effect: bool = False, prefer_local: bool = False) -> None:
            written_regs.add(reg)
            use_cnt = max(reads.get(reg, 0), self.fn_reads.get(reg, 0) if indent == "" else reads.get(reg, 0))
            w_cnt = self.fn_writes.get(reg, 0)
            # Only inline if single-use, single-write, non-side-effect, and not written inside a nested block
            if not side_effect and not prefer_local and use_cnt <= 1 and w_cnt <= 1 and prec >= 1:
                self.regs[reg] = (expr, prec)
                return
            if reg in self.local_vars:
                vname = self.local_vars[reg]
                lines.append(f"{indent}{vname} = {expr}")
            else:
                vname = self.fresh_var()
                self.local_vars[reg] = vname
                self.declared.add(vname)
                lines.append(f"{indent}local {vname} = {expr}")
            self.regs[reg] = (vname, 100)

        while pc < end:
            ins = code[pc]
            op = ins.op

            # Skip trailing implicit RETURN A=0 B=1 at very end of function
            if op == OP_RETURN and ins.b == 1 and pc == len(code) - 1:
                pc += 1
                continue

            # General backward-jump loop (`while ... do ... end` / `repeat ... until ...`):
            # Find farthest JMP inside [pc+1, end) targeting `pc` (either unconditional JMP or COND+JMP)
            if pc not in loop_heads:
                back_tail = -1
                is_repeat_cond = False
                for j in range(end - 1, pc, -1):
                    if code[j].op == OP_JMP and code[j].target == pc:
                        # Ensure not an inner `if` trailing JMP unless no outer jump jumps into (pc, j)
                        if j >= 1 and code[j - 1].op in COND_OPS:
                            back_tail = j
                            is_repeat_cond = True
                        else:
                            back_tail = j
                        break
                if back_tail > pc:
                    lines.append(f"{indent}while true do")
                    lines.extend(
                        self.lift_range(
                            pc,
                            back_tail + (0 if not is_repeat_cond else 1),
                            indent + "\t",
                            break_target=back_tail + 1,
                            loop_heads=loop_heads | {pc},
                            loop_head=pc,
                        )
                    )
                    lines.append(f"{indent}end")
                    pc = back_tail + 1
                    continue

            # Numeric FOR loop: FORPREP A -> loop_target (where loop_target or loop_target-1 is FORLOOP A)
            if op == OP_FORPREP and start < ins.target <= end:
                loop_pc = -1
                if ins.target < end and code[ins.target].op == OP_FORLOOP and code[ins.target].a == ins.a:
                    loop_pc = ins.target
                elif ins.target - 1 > pc and code[ins.target - 1].op == OP_FORLOOP and code[ins.target - 1].a == ins.a:
                    loop_pc = ins.target - 1
            else:
                loop_pc = -1
            if loop_pc > pc:
                a = ins.a
                init_e, _ = self.get_r(a)
                limit_e, _ = self.get_r(a + 1)
                step_e, _ = self.get_r(a + 2)
                idx_var = self.fresh_var("i")
                self.regs[a + 3] = (idx_var, 100)
                header = f"{indent}for {idx_var} = {init_e}, {limit_e}"
                if step_e != "1":
                    header += f", {step_e}"
                header += " do"
                lines.append(header)
                lines.extend(self.lift_range(pc + 1, loop_pc, indent + "\t", break_target=loop_pc + 1, loop_heads=loop_heads, loop_head=loop_head))
                lines.append(f"{indent}end")
                pc = loop_pc + 1
                continue

            # Generic FOR loop: JMP -> tfor_pc where code[tfor_pc] is TFORLOOP and next is JMP back
            if (
                op == OP_JMP
                and pc + 1 <= ins.target < end
                and code[ins.target].op == OP_TFORLOOP
                and ins.target + 1 < end
                and code[ins.target + 1].op == OP_JMP
                and code[ins.target + 1].target == pc + 1
            ):
                tfor = code[ins.target]
                a = tfor.a
                c_cnt = max(1, tfor.c)
                iter_e, _ = self.get_r(a)
                st_e, _ = self.get_r(a + 1)
                ctl_e, _ = self.get_r(a + 2)
                loop_vars = [self.fresh_var("k") for _ in range(c_cnt)]
                for idx_k, lv in enumerate(loop_vars):
                    self.regs[a + 3 + idx_k] = (lv, 100)
                if ctl_e == "nil" and st_e == "nil":
                    in_part = iter_e
                elif ctl_e == "nil":
                    in_part = f"{iter_e}, {st_e}"
                else:
                    in_part = f"{iter_e}, {st_e}, {ctl_e}"
                lines.append(f"{indent}for {', '.join(loop_vars)} in {in_part} do")
                lines.extend(self.lift_range(pc + 1, ins.target, indent + "\t", break_target=ins.target + 2, loop_heads=loop_heads, loop_head=loop_head))
                lines.append(f"{indent}end")
                pc = ins.target + 2
                continue

            # Conditional branch: COND at pc, JMP at pc+1 -> target
            if op in COND_OPS and pc + 1 < end and code[pc + 1].op == OP_JMP:
                jmp_pc = pc + 1
                false_pc = code[jmp_pc].target

                # Loop exit (`while` header check jumping to break_target, or `repeat` footer jumping back to loop_head)
                if break_target is not None and false_pc == break_target:
                    cond_expr = self._format_cond(ins, negate=True)
                    lines.append(f"{indent}if {cond_expr} then break end")
                    pc += 2
                    continue
                if loop_head is not None and false_pc == loop_head and jmp_pc + 1 == end:
                    cond_expr = self._format_cond(ins, negate=False)
                    lines.append(f"{indent}if {cond_expr} then break end")
                    pc += 2
                    continue

                # Check LOADBOOL ternary pattern: COND; JMP -> pc+3; LOADBOOL R C=1; LOADBOOL R
                if (
                    false_pc == pc + 3
                    and pc + 3 < end
                    and code[pc + 2].op == OP_LOADBOOL
                    and code[pc + 2].c != 0
                    and code[pc + 3].op == OP_LOADBOOL
                ):
                    cond_expr = self._format_cond(ins, negate=False)
                    if code[pc + 2].b != 0 and code[pc + 3].b == 0:
                        assign_reg(code[pc + 2].a, cond_expr, 1)
                    elif code[pc + 2].b == 0 and code[pc + 3].b != 0:
                        assign_reg(code[pc + 2].a, self._format_cond(ins, negate=True), 1)
                    else:
                        t_v = "true" if code[pc + 2].b else "false"
                        f_v = "true" if code[pc + 3].b else "false"
                        assign_reg(code[pc + 2].a, f"if {cond_expr} then {t_v} else {f_v}", 1)
                    pc += 4
                    continue

                # Check structured `while` loop: false_pc > jmp_pc + 1 and code[false_pc - 1] is backward JMP -> pc
                if (
                    jmp_pc + 1 < false_pc <= end
                    and code[false_pc - 1].op == OP_JMP
                    and code[false_pc - 1].target == pc
                ):
                    cond_expr = self._format_cond(ins, negate=False)
                    lines.append(f"{indent}while {cond_expr} do")
                    lines.extend(self.lift_range(jmp_pc + 1, false_pc - 1, indent + "\t", break_target=false_pc, loop_heads=loop_heads | {pc}, loop_head=pc))
                    lines.append(f"{indent}end")
                    pc = false_pc
                    continue

                # Check structured `if cond then ... [else ...] end`
                if jmp_pc + 1 <= false_pc <= end:
                    if op == OP_TESTSET:
                        cond_expr = self._format_cond(ins, negate=False)
                        bexpr, bprec = self.get_r(ins.b)
                        then_lines = self.lift_range(jmp_pc + 1, false_pc, indent + "\t", break_target=break_target, loop_heads=loop_heads, loop_head=loop_head)
                        lines.append(f"{indent}if {cond_expr} then")
                        lines.extend(then_lines)
                        lines.append(f"{indent}else")
                        if ins.a in self.local_vars:
                            lines.append(f"{indent}\t{self.local_vars[ins.a]} = {bexpr}")
                        else:
                            vname = self.fresh_var()
                            self.local_vars[ins.a] = vname
                            self.declared.add(vname)
                            lines.append(f"{indent}\tlocal {vname} = {bexpr}")
                        self.regs[ins.a] = (self.local_vars[ins.a], 100)
                        lines.append(f"{indent}end")
                        pc = false_pc
                        continue
                    cond_expr = self._format_cond(ins, negate=False)
                    last_then = code[false_pc - 1] if false_pc - 1 >= jmp_pc + 1 else None
                    if last_then is not None and last_then.op == OP_JMP and false_pc <= last_then.target <= end:
                        end_pc = last_then.target
                        lines.append(f"{indent}if {cond_expr} then")
                        lines.extend(self.lift_range(jmp_pc + 1, false_pc - 1, indent + "\t", break_target=break_target, loop_heads=loop_heads, loop_head=loop_head))
                        if false_pc < end_pc:
                            lines.append(f"{indent}else")
                            lines.extend(self.lift_range(false_pc, end_pc, indent + "\t", break_target=break_target, loop_heads=loop_heads, loop_head=loop_head))
                        lines.append(f"{indent}end")
                        pc = end_pc
                        continue
                    lines.append(f"{indent}if {cond_expr} then")
                    lines.extend(self.lift_range(jmp_pc + 1, false_pc, indent + "\t", break_target=break_target, loop_heads=loop_heads, loop_head=loop_head))
                    lines.append(f"{indent}end")
                    pc = false_pc
                    continue

            if op == OP_MOVE:
                expr, prec = self.get_r(ins.b)
                assign_reg(ins.a, expr, prec)
            elif op == OP_LOADK:
                expr, prec = self.k_val(ins.bx)
                assign_reg(ins.a, expr, prec)
            elif op == OP_LOADBOOL:
                assign_reg(ins.a, "true" if ins.b else "false", 100)
                if ins.c:
                    pc += 1
            elif op == OP_LOADNIL:
                for r in range(ins.a, ins.b + 1):
                    assign_reg(r, "nil", 100)
            elif op == OP_GETUPVAL:
                uname = self.upval_names[ins.b] if ins.b < len(self.upval_names) else f"upv{ins.b + 1}"
                assign_reg(ins.a, uname, 100)
            elif op == OP_SETUPVAL:
                uname = self.upval_names[ins.b] if ins.b < len(self.upval_names) else f"upv{ins.b + 1}"
                val, _ = self.get_r(ins.a)
                lines.append(f"{indent}{uname} = {val}")
            elif op == OP_GETGLOBAL:
                kc = self.k_raw(ins.bx)
                if kc and kc.kind == "string" and not kc.tampered and is_lua_ident(kc.value):
                    assign_reg(ins.a, str(kc.value), 100)
                else:
                    kexpr, _ = self.k_val(ins.bx)
                    assign_reg(ins.a, f"_G[{kexpr}]", 95)
            elif op == OP_SETGLOBAL:
                val, _ = self.get_r(ins.a)
                kc = self.k_raw(ins.bx)
                if kc and kc.kind == "string" and not kc.tampered and is_lua_ident(kc.value):
                    lines.append(f"{indent}{kc.value} = {val}")
                else:
                    kexpr, _ = self.k_val(ins.bx)
                    lines.append(f"{indent}_G[{kexpr}] = {val}")
            elif op == OP_GETTABLE:
                bexpr, bprec = self.get_r(ins.b)
                expr, prec = self._index_syntax(bexpr, bprec, ins.c)
                assign_reg(ins.a, expr, prec)
            elif op == OP_SETTABLE:
                aexpr, aprec = self.get_r(ins.a)
                lhs, _ = self._index_syntax(aexpr, aprec, ins.b)
                rhs, _ = self.get_rk(ins.c)
                lines.append(f"{indent}{lhs} = {rhs}")
            elif op == OP_NEWTABLE:
                # Peek ahead: literal array via SETLIST or keyed dict via SETTABLE into ins.a
                items: list[str] = []
                # Collect inline table literal if followed immediately by SETTABLEs on untouched regs?
                # Safer and clean: create local var if referenced multiple times, else "{}"
                assign_reg(ins.a, "{}", 100, prefer_local=(reads.get(ins.a, 0) > 1))
            elif op == OP_SELF:
                bexpr, bprec = self.get_r(ins.b)
                base = bexpr if bprec >= 90 else f"({bexpr})"
                self.regs[ins.a + 1] = (bexpr, bprec)
                kc = self.k_raw(ins.c - 256) if ins.c >= 256 else None
                if kc and kc.kind == "string" and not kc.tampered and is_lua_ident(kc.value):
                    self.regs[ins.a] = (f"__SELF__:{base}:{kc.value}", 98)
                else:
                    kexpr, _ = self.get_rk(ins.c)
                    self.regs[ins.a] = (f"{base}[{kexpr}]", 95)
            elif op in _BIN_OPS:
                sym, prec = _BIN_OPS[op]
                lhs, lp = self.get_rk(ins.b)
                rhs, rp = self.get_rk(ins.c)
                r_min = prec if op in (OP_SUB, OP_DIV, OP_MOD, OP_POW) else prec
                if op == OP_POW:
                    expr = f"{_paren(lhs, prec + 1, lp)} ^ {_paren(rhs, prec, rp)}"
                else:
                    expr = f"{_paren(lhs, prec, lp)} {sym} {_paren(rhs, prec + (1 if op in (OP_SUB, OP_DIV, OP_MOD) else 0), rp)}"
                assign_reg(ins.a, expr, prec)
            elif op in (OP_UNM, OP_NOT, OP_LEN):
                val, vp = self.get_r(ins.b)
                sym = "-" if op == OP_UNM else ("not " if op == OP_NOT else "#")
                assign_reg(ins.a, f"{sym}{_paren(val, 8, vp)}", 8)
            elif op == OP_CONCAT:
                parts = []
                for r in range(ins.b, ins.c + 1):
                    pe, pp = self.get_r(r)
                    parts.append(_paren(pe, 5, pp))
                assign_reg(ins.a, " .. ".join(parts), 5)
            elif op in (OP_CALL, OP_TAILCALL):
                fn_expr, fn_prec = self.get_r(ins.a)
                args: list[str] = []
                start_arg = ins.a + 1
                if fn_expr.startswith("__SELF__:"):
                    _, obj, method = fn_expr.split(":", 2)
                    call_head = f"{obj}:{method}"
                    start_arg = ins.a + 2
                else:
                    call_head = fn_expr if fn_prec >= 90 else f"({fn_expr})"
                if ins.b == 0:
                    if open_top is not None and open_top[0] >= start_arg:
                        for r in range(start_arg, open_top[0]):
                            ae, _ = self.get_r(r)
                            args.append(ae)
                        args.append(open_top[1])
                        open_top = None
                    else:
                        top_end = top_temp_limit
                        if top_end < start_arg:
                            top_end = start_arg - 1
                            r = start_arg
                            while r in written_regs:
                                top_end = r
                                r += 1
                        for r in range(start_arg, top_end + 1):
                            ae, _ = self.get_r(r)
                            args.append(ae)
                else:
                    last_arg = ins.a + ins.b - 1
                    for r in range(start_arg, last_arg + 1):
                        ae, _ = self.get_r(r)
                        args.append(ae)
                    if open_top is not None and open_top[0] <= last_arg:
                        open_top = None
                written_regs = {r for r in written_regs if r < ins.a}
                call_expr = f"{call_head}({', '.join(args)})"
                if op == OP_TAILCALL:
                    lines.append(f"{indent}return {call_expr}")
                    if pc + 1 < end and code[pc + 1].op == OP_RETURN and code[pc + 1].b == 0:
                        pc += 1
                elif ins.c == 1:
                    lines.append(f"{indent}{call_expr}")
                elif ins.c == 2:
                    assign_reg(ins.a, call_expr, 95, side_effect=True)
                elif ins.c == 0:
                    top_temp_limit = ins.a
                    if (
                        pc + 1 < end
                        and code[pc + 1].op in (OP_CALL, OP_TAILCALL, OP_RETURN, OP_SETLIST)
                        and code[pc + 1].b == 0
                        and code[pc + 1].a <= ins.a
                    ):
                        open_top = (ins.a, call_expr)
                    else:
                        assign_reg(ins.a, call_expr, 95, side_effect=True)
                else:
                    out_vars = [self.fresh_var() for _ in range(ins.c - 1)]
                    for idx_o, ov in enumerate(out_vars):
                        self.regs[ins.a + idx_o] = (ov, 100)
                        self.local_vars[ins.a + idx_o] = ov
                        self.declared.add(ov)
                    lines.append(f"{indent}local {', '.join(out_vars)} = {call_expr}")
            elif op == OP_RETURN:
                ret_tail = ""
                has_more_stmts = any(
                    not (code[k].op == OP_RETURN and code[k].b == 1 and k == end - 1)
                    for k in range(pc + 1, end)
                )
                if ins.b == 1:
                    ret_stmt = "return"
                elif ins.b == 0:
                    if open_top is not None and open_top[0] >= ins.a:
                        vals = [self.get_r(r)[0] for r in range(ins.a, open_top[0])] + [open_top[1]]
                        open_top = None
                        ret_stmt = f"return {', '.join(vals)}"
                    else:
                        re_e, _ = self.get_r(ins.a)
                        ret_stmt = f"return {re_e}"
                else:
                    vals = [self.get_r(r)[0] for r in range(ins.a, ins.a + ins.b - 1)]
                    ret_stmt = f"return {', '.join(vals)}"
                lines.append(f"{indent}do {ret_stmt} end" if has_more_stmts else f"{indent}{ret_stmt}")
            elif op == OP_SETLIST:
                texpr, _ = self.get_r(ins.a)
                cnt = ins.b
                offset = max(0, ins.c - 1) * 50
                if cnt > 0:
                    for idx_s in range(1, cnt + 1):
                        ve, _ = self.get_r(ins.a + idx_s)
                        lines.append(f"{indent}{texpr}[{offset + idx_s}] = {ve}")
                elif open_top is not None and open_top[0] > ins.a:
                    for idx_s, r in enumerate(range(ins.a + 1, open_top[0]), start=1):
                        ve, _ = self.get_r(r)
                        lines.append(f"{indent}{texpr}[{offset + idx_s}] = {ve}")
                    base_idx = offset + (open_top[0] - ins.a - 1)
                    v_arr = self.fresh_var("arr")
                    v_idx = self.fresh_var("k")
                    lines.append(f"{indent}local {v_arr} = {{{open_top[1]}}}")
                    lines.append(f"{indent}for {v_idx} = 1, #{v_arr} do {texpr}[{base_idx} + {v_idx}] = {v_arr}[{v_idx}] end")
                    open_top = None
            elif op == OP_CLOSURE:
                child_idx = ins.bx
                if 0 <= child_idx < len(self.p.children):
                    child = self.p.children[child_idx]
                    upv_names: list[str] = []
                    for k in range(child.num_upvalues):
                        if pc + 1 < end:
                            pins = code[pc + 1]
                            if pins.op == OP_MOVE:
                                upv_names.append(self.get_r(pins.b)[0])
                                pc += 1
                                continue
                            if pins.op == OP_GETUPVAL:
                                upv_names.append(
                                    self.upval_names[pins.b] if pins.b < len(self.upval_names) else f"upv{pins.b + 1}"
                                )
                                pc += 1
                                continue
                        upv_names.append(f"upv{k + 1}")

                    # Pre-declare recursive closure var if child lacks upval pseudo-ops (stripped VM)
                    needed_upvs = max(
                        (ci.b + 1 for ci in child.code if ci.op in (OP_GETUPVAL, OP_SETUPVAL)),
                        default=0,
                    )
                    fn_var_predeclared: str | None = None
                    if child.num_upvalues == 0 and needed_upvs > 0:
                        # Check if child calls upv[u] as a function
                        called_upvs: set[int] = set()
                        upv_loaded_regs: dict[int, int] = {}
                        for ci in child.code:
                            if ci.op == OP_GETUPVAL:
                                upv_loaded_regs[ci.a] = ci.b
                            elif ci.op in (OP_CALL, OP_TAILCALL) and ci.a in upv_loaded_regs:
                                called_upvs.add(upv_loaded_regs[ci.a])
                            elif ci.a in upv_loaded_regs:
                                upv_loaded_regs.pop(ci.a, None)
                        candidates: list[tuple[int, str, bool]] = []
                        for r in range(0, ins.a):
                            if r in self.local_vars:
                                r_e = self.regs.get(r, ("", 0))[0]
                                is_fn = r < self.p.param_count or r in closure_regs or r_e.startswith("function(")
                                candidates.append((r, self.local_vars[r], is_fn))
                            elif r in self.regs:
                                r_e, _ = self.regs[r]
                                if is_lua_ident(r_e):
                                    candidates.append((r, r_e, r < self.p.param_count or r in closure_regs))
                                else:
                                    # Materialize unreferenced scalar/table local captured as upvalue (e.g. `local x = 100`, `local t = {}`, `local d = false`)
                                    vn = self.fresh_var()
                                    self.local_vars[r] = vn
                                    self.declared.add(vn)
                                    self.regs[r] = (vn, 100)
                                    lines.append(f"{indent}local {vn} = {r_e}")
                                    candidates.append((r, vn, r in closure_regs or r_e.startswith("function(")))
                        # Predeclare self-binding if closure recursively calls itself (and no matching callable parent reg or ins.a == 0)
                        fn_var_predeclared = self.local_vars.get(ins.a) or self.fresh_var()
                        if ins.a not in self.local_vars:
                            self.local_vars[ins.a] = fn_var_predeclared
                            self.declared.add(fn_var_predeclared)
                            lines.append(f"{indent}local {fn_var_predeclared}")
                        self.regs[ins.a] = (fn_var_predeclared, 100)
                        # Build inferred upval names in natural priority order
                        inferred: list[str] = []
                        used_cands: set[str] = set()
                        # For single-upval or multi-upval: prefer matching callable vs non-callable
                        non_call_cands = [nm for _, nm, isf in reversed(candidates) if not isf]
                        call_cands = [nm for _, nm, isf in candidates if isf] + [fn_var_predeclared]
                        # For non-callable, order ascending by register if multiple locals (done, val) else nearest
                        non_call_asc = [nm for _, nm, isf in candidates if not isf]
                        if needed_upvs == 1:
                            if 0 in called_upvs and not any(isf for _, _, isf in candidates):
                                inferred.append(fn_var_predeclared)
                            elif 0 in called_upvs and call_cands:
                                inferred.append(call_cands[0])
                            elif non_call_cands:
                                inferred.append(non_call_cands[0])
                            elif candidates:
                                inferred.append(candidates[-1][1])
                            else:
                                inferred.append(fn_var_predeclared)
                        else:
                            for u in range(needed_upvs):
                                if u in called_upvs:
                                    pick = next((c for c in call_cands if c not in used_cands), fn_var_predeclared)
                                else:
                                    pick = next((c for c in non_call_asc if c not in used_cands), None)
                                    if pick is None:
                                        pick = next((c for c in [nm for _, nm, _ in candidates] + list(self.upval_names) if c not in used_cands), f"upv{u + 1}")
                                used_cands.add(pick)
                                inferred.append(pick)
                        upv_names = inferred

                    child_copy = LuaProto(
                        param_count=child.param_count,
                        num_upvalues=max(child.num_upvalues, len(upv_names)),
                        max_stack=child.max_stack,
                        is_vararg=child.is_vararg,
                        code=child.code,
                        constants=child.constants,
                        children=child.children,
                        upvalue_names=upv_names,
                    )
                    fn_src = lift_proto_to_lua(child_copy, indent=len(indent), vc=self.vc, is_root=False)
                    closure_regs.add(ins.a)
                    if fn_var_predeclared is not None:
                        lines.append(f"{indent}{fn_var_predeclared} = {fn_src}")
                        self.regs[ins.a] = (fn_var_predeclared, 100)
                    else:
                        assign_reg(ins.a, fn_src, 100, prefer_local=True)
            elif op == OP_VARARG:
                if ins.b == 0:
                    if (
                        pc + 1 < end
                        and code[pc + 1].op in (OP_CALL, OP_TAILCALL, OP_RETURN, OP_SETLIST)
                        and code[pc + 1].b == 0
                        and code[pc + 1].a <= ins.a
                    ):
                        open_top = (ins.a, "...")
                    else:
                        assign_reg(ins.a, "...", 100)
                elif ins.b == 2:
                    assign_reg(ins.a, "...", 100)
                else:
                    # Multi-target vararg assignment MUST be emitted on a single statement!
                    cnt = ins.b - 1
                    names: list[str] = []
                    all_new = True
                    for r in range(ins.a, ins.a + cnt):
                        written_regs.add(r)
                        if r in self.local_vars:
                            all_new = False
                            names.append(self.local_vars[r])
                        else:
                            vn = self.fresh_var()
                            self.local_vars[r] = vn
                            self.declared.add(vn)
                            names.append(vn)
                        self.regs[r] = (self.local_vars[r], 100)
                    kw = "local " if all_new else ""
                    lines.append(f"{indent}{kw}{', '.join(names)} = ...")
            elif op == OP_JMP:
                if break_target is not None and ins.target == break_target:
                    lines.append(f"{indent}break")
                elif ins.target > pc + 1 and ins.target <= end:
                    # Unmatched forward jump: ignore no-op or skip dead tail
                    pass
                elif ins.target < pc:
                    lines.append(f"{indent}-- back jump -> [{ins.target}]")
            # OP_CLOSE is a VM cleanup detail

            pc += 1

        return lines


def lift_proto_to_lua(
    proto: LuaProto,
    *,
    indent: int = 0,
    vc: list[int] | None = None,
    is_root: bool = True,
) -> str:
    """Lift a LuaProto (top-level chunk or nested function) into readable Lua source."""
    if vc is None:
        vc = [0]
    pad = "\t" * indent
    lifter = _ProtoLifter(proto, vc, is_root=is_root)
    body_pad = pad if is_root else pad + "\t"
    body_lines = lifter.lift_range(0, len(proto.code), indent=body_pad)
    if lifter.hoisted:
        body_lines = [f"{body_pad}local {', '.join(lifter.hoisted)}"] + body_lines
    if is_root:
        return ("\n".join(body_lines) + "\n") if body_lines else ""
    params = list(lifter.param_names)
    if proto.is_vararg:
        params.append("...")
    head = f"function({', '.join(params)})"
    if not body_lines:
        return f"({head} end)" if indent == 0 else f"{head} end"
    return f"{head}\n" + "\n".join(body_lines) + f"\n{pad}end"
