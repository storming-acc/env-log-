#!/usr/bin/env python3
"""Pure-Python MoonSec V3 static deobfuscator.

Supports both Federal#9999 MoonSec V3 scripts (obfuscated helper table,
anti-tamper wrapper, state-machine flattening, BST dispatch, superinstructions,
and XOR/shift encrypted strings) and MoonSec V3 JS reconstruction variants.
Produces readable Lua source via luac_lift, disassembly, and Lua 5.1 .luac.
"""
from __future__ import annotations

import argparse
import itertools
import math
import re
import struct
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

if __package__:
    from .. import lua_ast as LA
    from ..luac_lift import (
        OP_ADD, OP_CALL, OP_CLOSE, OP_CLOSURE, OP_CONCAT, OP_DIV, OP_EQ,
        OP_FORLOOP, OP_FORPREP, OP_GETGLOBAL, OP_GETTABLE, OP_GETUPVAL,
        OP_JMP, OP_LE, OP_LEN, OP_LOADBOOL, OP_LOADK, OP_LOADNIL, OP_LT,
        OP_MOD, OP_MOVE, OP_MUL, OP_NEWTABLE, OP_NOT, OP_POW, OP_RETURN,
        OP_SELF, OP_SETGLOBAL, OP_SETLIST, OP_SETTABLE, OP_SETUPVAL,
        OP_SUB, OP_TAILCALL, OP_TEST, OP_TESTSET, OP_TFORLOOP, OP_UNM,
        OP_VARARG,
        LuaConst, LuaInstr, LuaProto, disassemble_proto, lift_proto_to_lua, write_luac,
    )
else:
    _ROOT = Path(__file__).resolve().parent.parent
    if str(_ROOT) not in sys.path:
        sys.path.insert(0, str(_ROOT))
    import lua_ast as LA  # type: ignore[no-redef]
    from luac_lift import (  # type: ignore[no-redef]
        OP_ADD, OP_CALL, OP_CLOSE, OP_CLOSURE, OP_CONCAT, OP_DIV, OP_EQ,
        OP_FORLOOP, OP_FORPREP, OP_GETGLOBAL, OP_GETTABLE, OP_GETUPVAL,
        OP_JMP, OP_LE, OP_LEN, OP_LOADBOOL, OP_LOADK, OP_LOADNIL, OP_LT,
        OP_MOD, OP_MOVE, OP_MUL, OP_NEWTABLE, OP_NOT, OP_POW, OP_RETURN,
        OP_SELF, OP_SETGLOBAL, OP_SETLIST, OP_SETTABLE, OP_SETUPVAL,
        OP_SUB, OP_TAILCALL, OP_TEST, OP_TESTSET, OP_TFORLOOP, OP_UNM,
        OP_VARARG,
        LuaConst, LuaInstr, LuaProto, disassemble_proto, lift_proto_to_lua, write_luac,
    )


class MoonSecError(Exception):
    pass


# =============================================================================
# Bytecode / Constant Decoding
# =============================================================================

def decode_moonsec_bytes(data: str, key: int) -> bytes:
    """Decode MoonSec V3 16-char nibble-alphabet encoded payload."""
    if len(data) < 16:
        raise MoonSecError("MoonSec encoded string too short (<16 chars)")
    alpha = {data[i]: i for i in range(16)}
    out = bytearray()
    rkey = key
    n = len(data)
    i = 16
    while i < n:
        c1 = data[i]
        c2 = data[i + 1] if i + 1 < n else "\0"
        v1 = alpha.get(c1, 0)
        v2 = alpha.get(c2, 0)
        out.append(((v1 << 4) + v2 + rkey) & 0xFF)
        rkey += key
        i += 2
    return bytes(out)


def decode_moonsec_const_str(raw: bytes, key: int) -> str:
    if len(raw) > 1 and raw[0] > 0x7F:
        return bytes((raw[i] + key) & 0xFF for i in range(1, len(raw))).decode("latin-1")
    return raw.decode("latin-1")


def _extract_keys_and_payload(script: str, toks: list[LA.Tok]) -> tuple[str, int, int]:
    """Extract (encoded_payload, bytecode_key, constant_key)."""
    # Key expressions look like `(123 + (function() return 0 end)())` or static arithmetic
    keys: list[int] = []
    stmts = LA.parse_lua(script)

    # Walk AST for key expressions `(N + (function() return 0 end)())` or decode(key_var, enc)
    for node in LA.walk_stmts(stmts):
        if isinstance(node, LA.Local) and len(node.names) == 1 and len(node.values) == 1:
            ex = node.values[0]
            if isinstance(ex, LA.Bin) and ex.op == "+" and isinstance(ex.r, LA.Call) and isinstance(ex.r.func, LA.Fn):
                try:
                    kv = LA.eval_expr(ex, {})
                    if isinstance(kv, (int, float)) and kv == math.floor(kv):
                        keys.append(int(kv))
                except LA.EvalFail:
                    pass

    # Find decode call: local bc = decodeFn(key_expr_or_var, enc_str)
    payload: str | None = None
    explicit_bk: int | None = None
    env_vars: dict[str, Any] = {}
    for node in LA.walk_stmts(stmts):
        if isinstance(node, LA.Local) and len(node.names) == 1 and len(node.values) == 1:
            try:
                env_vars[node.names[0]] = LA.eval_expr(node.values[0], env_vars)
            except LA.EvalFail:
                pass
        if isinstance(node, LA.Call) and len(node.args) == 2 and isinstance(node.args[1], LA.Str) and len(node.args[1].val if hasattr(node.args[1], "val") else node.args[1].v) > 32:
            sval = node.args[1].v
            if payload is None or len(sval) > len(payload):
                payload = sval
                try:
                    kv = LA.eval_expr(node.args[0], env_vars)
                    if isinstance(kv, (int, float)):
                        explicit_bk = int(kv)
                except LA.EvalFail:
                    pass

    if payload is None:
        # Longest non-packed string literal (not starting with \x04\x08)
        cands = [t.val for t in toks if t.kind == "str" and len(t.val) > 32 and not t.val.startswith("\x04\x08") and not t.val.startswith("This file was protected")]
        if not cands:
            raise MoonSecError("No MoonSec V3 encoded bytecode string found")
        payload = max(cands, key=len)

    if explicit_bk is not None:
        bk = explicit_bk
    elif keys:
        bk = keys[-1]
    else:
        raise MoonSecError("Could not recover MoonSec V3 bytecode key")

    ck = keys[0] if len(keys) >= 2 else bk
    return payload, bk, ck


def _extract_const_helpers(toks: list[LA.Tok]) -> dict[str, str]:
    """Decode packed helper constant table (`\\4\\8tonumber<8-byte key>...`)."""
    out: dict[str, str] = {}
    for t in toks:
        if t.kind != "str" or len(t.val) < 10 or not t.val.startswith("\x04"):
            continue
        b = t.val.encode("latin-1")
        p = 0
        while p < len(b):
            ctrl = b[p]
            p += 1
            if ctrl == 5:
                break
            if ctrl == 1:
                ctrl = 2
            if p >= len(b):
                break
            sz = b[p]
            p += 1
            first = b[p:p + sz].decode("latin-1")
            p += sz
            if ctrl == 0:
                if p >= len(b):
                    break
                sz2 = b[p]
                p += 1
                second = b[p:p + sz2].decode("latin-1")
                p += sz2
                val = f"{first}.{second}"
            else:
                val = first
            if p + 8 > len(b):
                break
            k = b[p:p + 8].decode("latin-1")
            p += 8
            out[k] = val
    return out


# =============================================================================
# Proto Deserialization (MSV3 Header OR AST-Recovered / Permutation Search)
# =============================================================================

MS_CK_NIL, MS_CK_BOOL, MS_CK_NUM, MS_CK_STR = "nil", "bool", "number", "string"


@dataclass
class MsConst:
    kind: str
    value: Any = None


@dataclass
class MsInstr:
    pc: int
    opnum: int
    a: int = 0
    b: int = 0
    c: int = 0
    is_ka: bool = False
    is_kb: bool = False
    is_kc: bool = False


@dataclass
class MsProto:
    param_count: int = 0
    constants: list[MsConst] = field(default_factory=list)
    instructions: list[MsInstr] = field(default_factory=list)
    children: list[MsProto] = field(default_factory=list)


class _MsFail(Exception):
    pass


class _MsReader:
    def __init__(self, data: bytes, const_key: int) -> None:
        self.d = data
        self.n = len(data)
        self.p = 0
        self.const_key = const_key

    def rem(self) -> int:
        return self.n - self.p

    def u8(self) -> int:
        if self.p >= self.n:
            raise _MsFail("eof u8")
        v = self.d[self.p]
        self.p += 1
        return v

    def i16(self) -> int:
        if self.p + 2 > self.n:
            raise _MsFail("eof i16")
        v = struct.unpack_from("<h", self.d, self.p)[0]
        self.p += 2
        return v

    def i32(self) -> int:
        if self.p + 4 > self.n:
            raise _MsFail("eof i32")
        v = struct.unpack_from("<i", self.d, self.p)[0]
        self.p += 4
        return v

    def f64(self) -> float:
        if self.p + 8 > self.n:
            raise _MsFail("eof f64")
        v = struct.unpack_from("<d", self.d, self.p)[0]
        self.p += 8
        return v

    def read_proto(self, order: tuple[str, ...], const_tags: dict[int, str], depth: int = 0) -> MsProto:
        if depth > 32:
            raise _MsFail("depth")
        proto = MsProto()
        for step in order:
            if step == "numparams":
                proto.param_count = self.u8()
            elif step == "constants":
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem():
                    raise _MsFail("const cnt")
                for _ in range(cnt):
                    tag = self.u8()
                    kind = const_tags.get(tag, MS_CK_NIL)
                    if kind == MS_CK_BOOL:
                        proto.constants.append(MsConst(MS_CK_BOOL, self.u8() != 0))
                    elif kind == MS_CK_NUM:
                        proto.constants.append(MsConst(MS_CK_NUM, self.f64()))
                    elif kind == MS_CK_STR:
                        ln = self.i32()
                        if ln < 0 or ln > self.rem():
                            raise _MsFail("str len")
                        raw = self.d[self.p:self.p + ln]
                        self.p += ln
                        proto.constants.append(MsConst(MS_CK_STR, decode_moonsec_const_str(raw, self.const_key)))
                    else:
                        proto.constants.append(MsConst(MS_CK_NIL, None))
            elif step == "instructions":
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem() // 5:
                    raise _MsFail("instr cnt")
                pc = 0
                for _ in range(cnt):
                    desc = self.u8()
                    if desc & 1:
                        continue
                    ty = (desc >> 1) & 3
                    mask = (desc >> 3) & 7
                    opnum = self.i16()
                    a = self.i16()
                    b = 0
                    c = 0
                    if ty == 0:
                        b = self.i16()
                        c = self.i16()
                    elif ty == 1:
                        b = self.i32()
                    elif ty == 2:
                        b = self.i32() - 65536
                    elif ty == 3:
                        b = self.i32() - 65536
                        c = self.i16()
                    proto.instructions.append(MsInstr(
                        pc=pc,
                        opnum=opnum,
                        a=a,
                        b=b,
                        c=c,
                        is_ka=bool(mask & 1),
                        is_kb=bool(mask & 2),
                        is_kc=bool(mask & 4),
                    ))
                    pc += 1
            elif step == "functions":
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem() // 8:
                    raise _MsFail("fn cnt")
                for _ in range(cnt):
                    proto.children.append(self.read_proto(order, const_tags, depth + 1))
        return proto


def _extract_deserializer_format(stmts: tuple[LA.Stmt, ...]) -> tuple[tuple[str, ...] | None, dict[int, str], dict[str, int], dict[str, str]]:
    """Inspect MoonSec V3 chunk deserializer AST for section order, const tags, and instruction field slots."""
    const_tags: dict[int, str] = {}
    order: list[str] = []
    op_slots: dict[str, int] = {}
    op_var_slots: dict[str, str] = {}

    # Collect integer-valued local constants across loader scope (MoonSec defines OP_ENUM=1, OP_A=2, OP_B=3, OP_C=4)
    local_ints: dict[str, int] = {}
    for node in LA.walk_stmts(stmts):
        if isinstance(node, LA.Local):
            for idx, nm in enumerate(node.names):
                if idx < len(node.values) and isinstance(node.values[idx], LA.Num):
                    v = node.values[idx].v
                    if v == math.floor(v):
                        local_ints[nm] = int(v)

    for node in LA.walk_stmts(stmts):
        if isinstance(node, LA.Fn):
            fn = node
            # Chunk reader returns `{insts, funcs, params, consts}` or similar 4-element table
            if any(isinstance(s, LA.Return) and len(s.exprs) == 1 and isinstance(s.exprs[0], LA.Table) and len(s.exprs[0].items) == 4 for s in fn.body):
                for s in fn.body:
                    if isinstance(s, LA.Assign) and "numparams" not in order:
                        order.append("numparams")
                    elif isinstance(s, LA.ForNum):
                        has_tag_cmp = any(
                            isinstance(sub, LA.If) and isinstance(sub.cond, LA.Bin) and sub.cond.op == "==" and isinstance(sub.cond.r, LA.Num)
                            for sub in LA.walk_stmts(s.body)
                        )
                        if "functions" not in order and len(s.body) == 1 and isinstance(s.body[0], LA.Assign):
                            order.append("functions")
                        elif has_tag_cmp and "constants" not in order:
                            for sub in LA.walk_stmts(s.body):
                                if isinstance(sub, LA.If):
                                    def _check_branch(cond: LA.Expr, br_stmts: tuple[LA.Stmt, ...]) -> None:
                                        if isinstance(cond, LA.Bin) and cond.op == "==" and isinstance(cond.r, LA.Num):
                                            tag = int(cond.r.v)
                                            r = repr(br_stmts)
                                            if "~=" in r:
                                                const_tags[tag] = MS_CK_BOOL
                                            elif "ForNum" in r or "127" in r or "Un(op='#'" in r or "Bin(op='-'" in r:
                                                const_tags[tag] = MS_CK_STR
                                            else:
                                                const_tags[tag] = MS_CK_NUM
                                    _check_branch(sub.cond, sub.then)
                                    for ec, eb in sub.elifs:
                                        _check_branch(ec, eb)
                            order.append("constants")
                        elif "instructions" not in order:
                            order.append("instructions")
                            seq_keys: list[tuple[int, str | None]] = []
                            for sub in LA.walk_stmts(s.body):
                                if isinstance(sub, LA.Assign) and len(sub.targets) == 1 and isinstance(sub.targets[0], LA.Index):
                                    k_ex = sub.targets[0].key
                                    k_int: int | None = None
                                    k_nm: str | None = None
                                    if isinstance(k_ex, LA.Num):
                                        k_int = int(k_ex.v)
                                    elif isinstance(k_ex, LA.Name) and k_ex.id in local_ints:
                                        k_int = local_ints[k_ex.id]
                                        k_nm = k_ex.id
                                    if k_int is not None and 1 <= k_int <= 4 and all(x[0] != k_int for x in seq_keys):
                                        seq_keys.append((k_int, k_nm))
                            labels = ("enum", "A", "B", "C")
                            for pos, (kv, knm) in enumerate(seq_keys[:4]):
                                lbl = labels[pos]
                                op_slots[lbl] = kv
                                if knm:
                                    op_var_slots[knm] = "E" if lbl == "enum" else lbl

    if len(op_slots) < 4:
        op_slots = {"enum": 1, "A": 2, "B": 3, "C": 4}
    # Map any remaining local 1..4 variables consistent with op_slots
    if len(op_var_slots) < 4:
        inv_slots = {v: ("E" if k == "enum" else k) for k, v in op_slots.items()}
        # Prefer contiguous 4-local block initialized to 1,2,3,4
        one_to_four = {nm: v for nm, v in local_ints.items() if 1 <= v <= 4}
        if len(one_to_four) == 4 and set(one_to_four.values()) == {1, 2, 3, 4}:
            for nm, v in one_to_four.items():
                op_var_slots[nm] = inv_slots[v]

    if len(order) != 4:
        return None, const_tags, op_slots, op_var_slots
    return tuple(order), const_tags, op_slots, op_var_slots


def deserialize_moonsec(raw: bytes, const_key: int, stmts: tuple[LA.Stmt, ...]) -> tuple[MsProto, dict[str, int], dict[str, str]]:
    _, _, parsed_slots, op_var_slots = _extract_deserializer_format(stmts)
    # Check optional MSV3 embedded header (used when moonsec-v3 writes self-describing blobs)
    if raw[:4] == b"MSV3":
        p = 4
        names = ["instructions", "constants", "functions", "numparams"]
        order = tuple(names[raw[p + i]] for i in range(4))
        p += 4
        ctags = {
            raw[p]: MS_CK_BOOL,
            raw[p + 1]: MS_CK_NUM,
            raw[p + 2]: MS_CK_STR,
            raw[p + 3]: MS_CK_NIL,
        }
        p += 4
        op_slots = {"enum": raw[p], "A": raw[p + 1], "B": raw[p + 2], "C": raw[p + 3]}
        p += 4
        _bk, ckey = raw[p], raw[p + 1]
        p += 2
        nvars = struct.unpack_from("<i", raw, p)[0]
        p += 4
        for _ in range(nvars):
            ln = raw[p]
            p += 1 + ln + 2
        r = _MsReader(raw[p:], ckey)
        return r.read_proto(order, ctags), op_slots, op_var_slots

    hint_order, hint_tags, op_slots, op_var_slots = _extract_deserializer_format(stmts)
    orders = [hint_order] if hint_order else []
    orders.extend(o for o in itertools.permutations(("instructions", "constants", "functions", "numparams")) if o != hint_order)

    if len(hint_tags) >= 3:
        tag_maps = [hint_tags]
    else:
        tag_maps = []
        for b, n, s in itertools.permutations(list(hint_tags.keys()) or [1, 2, 3], 3):
            tag_maps.append({b: MS_CK_BOOL, n: MS_CK_NUM, s: MS_CK_STR})

    best: tuple[int, MsProto] | None = None
    for order in orders:
        for tmap in tag_maps:
            r = _MsReader(raw, const_key)
            try:
                proto = r.read_proto(order, tmap)
                if r.p == len(raw):
                    sc = len(proto.instructions) * 2 + sum(
                        6 for c in proto.constants if c.kind == MS_CK_STR and len(str(c.value)) < 120 and all(32 <= ord(ch) <= 126 for ch in str(c.value))
                    )
                    if best is None or sc > best[0]:
                        best = (sc, proto)
            except _MsFail:
                pass
        if best is not None and hint_order is not None:
            break

    if best is None:
        raise MoonSecError("Failed to deserialize MoonSec V3 bytecode blob")
    return best[1], op_slots, op_var_slots


# =============================================================================
# VM Dispatch Tree Extraction & Structural Opcode Classification
# =============================================================================

@dataclass
class MsHandlerOp:
    op: int
    a_off: int = 0
    b_off: int = 0
    c_off: int = 0
    invert_cmp: bool = False
    swap_ab: bool = False
    use_a_as_b: bool = False  # for EQ/LT/LE using inst[OP_A] on left and inst[OP_C] on right
    kb_add_255: bool = False
    kc_add_255: bool = False
    kb_from_a: bool = False
    test_c: int = -1
    b_adj: int = 0  # +2 for RETURN, etc.
    rel_call_b: bool = False  # B -= A - 1
    rel_call_c: bool = False  # C -= A - 2
    fixed_b: int | None = None
    fixed_c: int | None = None
    is_jmp_abs: bool = False


def _is_tree_cond(cond: LA.Expr, enum_name: str) -> bool:
    mentions = False
    for ex in LA.walk_exprs(cond):
        if isinstance(ex, LA.Name):
            if ex.id == enum_name:
                mentions = True
            else:
                return False
        elif isinstance(ex, (LA.Call, LA.MethodCall, LA.Index)):
            return False
    return mentions


def _collect_tree(if_st: LA.If, path: list[tuple[LA.Expr, bool]], enum_name: str, out: list[tuple[tuple[LA.Stmt, ...], list[tuple[LA.Expr, bool]]]]) -> None:
    def descend(body: tuple[LA.Stmt, ...]) -> None:
        if len(body) == 1 and isinstance(body[0], LA.If) and _is_tree_cond(body[0].cond, enum_name):
            _collect_tree(body[0], path, enum_name, out)
        else:
            out.append((body, list(path)))

    path.append((if_st.cond, True))
    descend(if_st.then)
    path.pop()
    path.append((if_st.cond, False))
    for ec, eb in if_st.elifs:
        path.append((ec, True))
        descend(eb)
        path[-1] = (ec, False)
    if if_st.els is not None:
        descend(if_st.els)
    for _ in range(1 + len(if_st.elifs)):
        path.pop()


@dataclass
class MsDispatch:
    inst_name: str
    pc_name: str
    stk_name: str
    env_name: str
    upv_name: str
    protos_name: str
    top_name: str
    vararg_name: str
    op_slots: dict[str, int]
    op_var_slots: dict[str, str]
    leaves: dict[int, tuple[LA.Stmt, ...]]


def _collect_used_opnums(proto: MsProto, out: set[int] | None = None) -> set[int]:
    if out is None:
        out = set()
    for ins in proto.instructions:
        out.add(ins.opnum)
    for ch in proto.children:
        _collect_used_opnums(ch, out)
    return out


def _extract_moonsec_dispatch(
    stmts: tuple[LA.Stmt, ...],
    op_slots: dict[str, int],
    op_var_slots: dict[str, str],
    used_opnums: set[int] | None = None,
) -> MsDispatch:
    """Locate the MoonSec wrapper while(true) dispatch loop & solve its opcode BST."""
    for node in LA.walk_stmts(stmts):
        if not isinstance(node, LA.While) or not (isinstance(node.cond, LA.Bool) and node.cond.v is True):
            continue
        body = node.body
        if len(body) < 4:
            continue
        s0, s1, slast = body[0], body[1], body[-1]
        if not (
            isinstance(s0, LA.Assign)
            and len(s0.targets) == 1 and isinstance(s0.targets[0], LA.Name)
            and len(s0.values) == 1 and isinstance(s0.values[0], LA.Index)
            and isinstance(s0.values[0].target, LA.Name) and isinstance(s0.values[0].key, LA.Name)
        ):
            continue
        inst_name = s0.targets[0].id
        pc_name = s0.values[0].key.id
        if not (
            isinstance(s1, LA.Assign)
            and len(s1.targets) == 1 and isinstance(s1.targets[0], LA.Name)
            and len(s1.values) == 1 and isinstance(s1.values[0], LA.Index)
            and isinstance(s1.values[0].target, LA.Name) and s1.values[0].target.id == inst_name
        ):
            continue
        enum_name = s1.targets[0].id
        if not (
            isinstance(slast, LA.Assign)
            and slast.targets == (LA.Name(pc_name),)
        ):
            continue
        mid = body[2:-1]
        if len(mid) != 1 or not isinstance(mid[0], LA.If):
            continue
        tree = mid[0]
        if not _is_tree_cond(tree.cond, enum_name):
            continue

        # Identify op_slots / op_var_slots if `enum_key` came from `inst[enum_key]`
        if isinstance(s1.values[0].key, LA.Num):
            eslot = int(s1.values[0].key.v)
            op_slots["enum"] = eslot
        elif isinstance(s1.values[0].key, LA.Name) and s1.values[0].key.id not in op_var_slots:
            op_var_slots[s1.values[0].key.id] = "E"

        # Fallback: also infer op_var_slots if locals 1,2,3,4 are declared right before des() in wrapper scope
        if len(op_var_slots) < 4:
            one_to_four: list[tuple[str, int]] = []
            for st in LA.walk_stmts(stmts):
                if isinstance(st, LA.Local) and len(st.names) == 1 and len(st.values) == 1 and isinstance(st.values[0], LA.Num):
                    v = st.values[0].v
                    if v == math.floor(v) and 1 <= int(v) <= 4:
                        one_to_four.append((st.names[0], int(v)))
            for idx in range(len(one_to_four) - 3):
                win = one_to_four[idx:idx + 4]
                if [x[1] for x in win] == [1, 2, 3, 4]:
                    for (nm, _), lbl in zip(win, ("E", "A", "B", "C")):
                        op_var_slots[nm] = lbl
                    break

        # Solve BST thresholds statically
        raw_leaves: list[tuple[tuple[LA.Stmt, ...], list[tuple[LA.Expr, bool]]]] = []
        _collect_tree(tree, [], enum_name, raw_leaves)
        nums: set[int] = set()
        for _, path in raw_leaves:
            for c, _ in path:
                for ex in LA.walk_exprs(c):
                    if isinstance(ex, LA.Num):
                        v = int(ex.v)
                        nums.update((max(0, v - 1), v, v + 1))
        probe_max = max(nums | (used_opnums or set()), default=len(raw_leaves) + 2) + 2
        candidates = sorted(set(range(probe_max + 1)) | nums | (used_opnums or set()))
        used_sorted = sorted(used_opnums) if used_opnums else []

        leaves: dict[int, tuple[LA.Stmt, ...]] = {}
        for lbody, path in raw_leaves:
            # First try exact used_opnums from deserialized bytecode (resolves sparse BSTs 100%)
            matched_used: list[int] = []
            for cand in used_sorted:
                ok = True
                for cond, pol in path:
                    try:
                        val = LA.eval_expr(cond, {enum_name: float(cand)})
                    except LA.EvalFail:
                        ok = False
                        break
                    if bool(val) != pol:
                        ok = False
                        break
                if ok:
                    matched_used.append(cand)
            if len(matched_used) == 1:
                leaves[matched_used[0]] = lbody
                continue
            matched = []
            for cand in candidates:
                ok = True
                for cond, pol in path:
                    try:
                        val = LA.eval_expr(cond, {enum_name: float(cand)})
                    except LA.EvalFail:
                        ok = False
                        break
                    if bool(val) != pol:
                        ok = False
                        break
                if ok:
                    matched.append(cand)
            if matched_used:
                for mu in matched_used:
                    leaves[mu] = lbody
            elif len(matched) == 1:
                leaves[matched[0]] = lbody
            elif len(matched) > 1:
                leaves[matched[0]] = lbody

        # Identify VM runtime variable names from AST usage across leaves
        stk_name = env_name = upv_name = protos_name = top_name = vararg_name = ""
        stk_votes: dict[str, int] = {}
        for lbody in leaves.values():
            for st in LA.walk_stmts(lbody):
                if isinstance(st, LA.ExprStmt) and isinstance(st.e, LA.Call):
                    if isinstance(st.e.func, LA.Name) and len(st.e.args) == 2:
                        # LOADK: STK(I[A], I[B])
                        stk_votes[st.e.func.id] = stk_votes.get(st.e.func.id, 0) + 10
                if isinstance(st, LA.Assign) and len(st.targets) == 1 and isinstance(st.targets[0], LA.Index):
                    t = st.targets[0]
                    if isinstance(t.target, LA.Name) and isinstance(t.key, LA.Index) and isinstance(t.key.target, LA.Name) and t.key.target.id == inst_name:
                        stk_votes[t.target.id] = stk_votes.get(t.target.id, 0) + 1
                    if isinstance(t.target, LA.Name) and isinstance(st.values[0], LA.Table) and not st.values[0].items and not st.values[0].keyed:
                        stk_votes[t.target.id] = stk_votes.get(t.target.id, 0) + 5
                if isinstance(st, LA.Return) and len(st.exprs) == 1 and isinstance(st.exprs[0], LA.Call):
                    c = st.exprs[0]
                    if isinstance(c.func, LA.Index) and isinstance(c.func.target, LA.Name):
                        stk_votes[c.func.target.id] = stk_votes.get(c.func.target.id, 0) + 3
        if stk_votes:
            stk_name = max(stk_votes, key=stk_votes.get)  # type: ignore[arg-type]

        return MsDispatch(
            inst_name=inst_name,
            pc_name=pc_name,
            stk_name=stk_name,
            env_name=env_name,
            upv_name=upv_name,
            protos_name=protos_name,
            top_name=top_name,
            vararg_name=vararg_name,
            op_slots=op_slots,
            op_var_slots=op_var_slots,
            leaves=leaves,
        )

    raise MoonSecError("MoonSec V3 VM dispatch loop not found")


def _render_stmt_normalized(stmts: tuple[LA.Stmt, ...], disp: MsDispatch, op_var_slots: dict[str, int]) -> str:
    """Flatten MoonSec leaf AST statements into normalized symbolic text for classification."""
    slot_to_letter: dict[int, str] = {}
    for k, sl in op_var_slots.items():
        if k in ("enum", "A", "B", "C"):
            slot_to_letter[sl] = "E" if k == "enum" else k

    def fmt_e(ex: LA.Expr, env_l: dict[str, str]) -> str:
        if isinstance(ex, LA.Name):
            if ex.id == disp.pc_name:
                return "PC"
            if ex.id == disp.inst_name:
                return "INST"
            if disp.stk_name and ex.id == disp.stk_name:
                return "STK"
            return env_l.get(ex.id, f"@{ex.id}")
        if isinstance(ex, LA.Num):
            v = ex.v
            return str(int(v)) if v == math.floor(v) else repr(v)
        if isinstance(ex, LA.Str):
            return repr(ex.v)
        if isinstance(ex, LA.Bool):
            return "true" if ex.v else "false"
        if isinstance(ex, LA.Nil):
            return "nil"
        if isinstance(ex, LA.Varargs):
            return "..."
        if isinstance(ex, LA.Index):
            t = fmt_e(ex.target, env_l)
            if t == "INST":
                if isinstance(ex.key, LA.Num):
                    sl = int(ex.key.v)
                    return f"I[{slot_to_letter.get(sl, str(sl))}]"
                if isinstance(ex.key, LA.Name) and ex.key.id in disp.op_var_slots:
                    return f"I[{disp.op_var_slots[ex.key.id]}]"
            return f"{t}[{fmt_e(ex.key, env_l)}]"
        if isinstance(ex, LA.Bin):
            return f"({fmt_e(ex.l, env_l)} {ex.op} {fmt_e(ex.r, env_l)})"
        if isinstance(ex, LA.Un):
            return f"({ex.op} {fmt_e(ex.x, env_l)})"
        if isinstance(ex, LA.Call):
            return f"{fmt_e(ex.func, env_l)}({', '.join(fmt_e(a, env_l) for a in ex.args)})"
        if isinstance(ex, LA.Table):
            return "{}" if not ex.items and not ex.keyed else "{...}"
        return "?"

    parts: list[str] = []
    env_l: dict[str, str] = {}
    for st in stmts:
        if isinstance(st, LA.Do):
            parts.append(_render_stmt_normalized(st.body, disp, op_var_slots))
        elif isinstance(st, LA.Local):
            for i, nm in enumerate(st.names):
                val = fmt_e(st.values[i], env_l) if i < len(st.values) else "nil"
                if val.startswith("I[") or val == "STK":
                    env_l[nm] = val
                else:
                    parts.append(f"L {nm}={val}")
        elif isinstance(st, LA.Assign):
            lhs = [fmt_e(t, env_l) for t in st.targets]
            rhs = [fmt_e(v, env_l) for v in st.values]
            parts.append(f"{','.join(lhs)}={','.join(rhs)}")
        elif isinstance(st, LA.ExprStmt):
            parts.append(fmt_e(st.e, env_l))
        elif isinstance(st, LA.If):
            c = fmt_e(st.cond, env_l)
            th = _render_stmt_normalized(st.then, disp, op_var_slots)
            el = _render_stmt_normalized(st.els, disp, op_var_slots) if st.els is not None else ""
            eb = ";".join(f"ELIF {fmt_e(ec, env_l)} THEN {_render_stmt_normalized(eb_, disp, op_var_slots)}" for ec, eb_ in st.elifs)
            parts.append(f"IF {c} THEN {th}{' ' + eb if eb else ''}{' ELSE ' + el if el else ''} END")
        elif isinstance(st, LA.ForNum):
            parts.append(f"FOR {st.var}={fmt_e(st.init, env_l)},{fmt_e(st.final, env_l)} DO {_render_stmt_normalized(st.body, disp, op_var_slots)} END")
        elif isinstance(st, LA.Return):
            parts.append("RET " + ",".join(fmt_e(e, env_l) for e in st.exprs))
    return "; ".join(p for p in parts if p)


def _split_superinstruction(body: tuple[LA.Stmt, ...], disp: MsDispatch) -> list[tuple[LA.Stmt, ...]]:
    """Split fused MoonSec dispatch leaves delimited by `pc = pc + 1; inst = insts[pc]`."""
    chunks: list[list[LA.Stmt]] = [[]]
    i = 0
    while i < len(body):
        if (
            i + 1 < len(body)
            and isinstance(body[i], LA.Assign)
            and body[i].targets == (LA.Name(disp.pc_name),)
            and isinstance(body[i + 1], LA.Assign)
            and body[i + 1].targets == (LA.Name(disp.inst_name),)
        ):
            chunks.append([])
            i += 2
            continue
        chunks[-1].append(body[i])
        i += 1
    return [tuple(c) for c in chunks if c]


def _classify_moonsec_leaf(body: tuple[LA.Stmt, ...], disp: MsDispatch) -> list[MsHandlerOp]:
    """Identify MoonSec single or fused opcode handlers structurally from Lua AST."""
    chunks = _split_superinstruction(body, disp)
    if not chunks:
        return [MsHandlerOp(OP_JMP, is_jmp_abs=True)]
    ops: list[MsHandlerOp] = []
    for ch in chunks:
        norm = _render_stmt_normalized(ch, disp, disp.op_slots)
        ops.append(_classify_chunk(ch, norm, disp))
    return ops


def _classify_chunk(ch: tuple[LA.Stmt, ...], norm: str, disp: MsDispatch) -> MsHandlerOp:
    # Unpack single `do ... end`
    while len(ch) == 1 and isinstance(ch[0], LA.Do):
        ch = ch[0].body

    s = norm.replace(" ", "")

    # 1. RETURN patterns
    # 1. RETURN patterns (never catch `return f(...)` TAILCALL!)
    if "RET" in norm and ("FOR" not in norm):
        if norm.strip() == "RET":
            return MsHandlerOp(OP_RETURN, fixed_b=1)
        if re.search(r"==1", s) and ("PC" not in s) and ("STK" in s):
            return MsHandlerOp(OP_RETURN)  # dynamic _b (moonsec-v3 RETURN)
        if re.search(r"RET\s+\S+\(\s*I\[A\]\s*,\s*I\[A\]\s*\+\s*I\[B\]", norm):
            return MsHandlerOp(OP_RETURN, b_adj=2)
        if re.search(r"STK\[I\[A\]\],STK\[", norm):
            return MsHandlerOp(OP_RETURN, fixed_b=3)
        if re.search(r"RET\s+\S+\(STK,I\[A\],\S+\)", norm):
            return MsHandlerOp(OP_RETURN, fixed_b=0)
        if re.match(r"^RET\S*STK\[I\[A\]\]$", s):
            return MsHandlerOp(OP_RETURN, fixed_b=2)

    # TAILCALL: `RET ... STK[...](...)`
    if "RET" in norm and "STK[" in s and "(" in s:
        if re.search(r"unpack\(STK", s):
            rel_b = bool(re.search(r",\s*I\[B\]\s*\)", s))
            return MsHandlerOp(OP_TAILCALL, rel_call_b=rel_b, fixed_b=None if rel_b else (0 if "I[B]" not in norm else None))
        return MsHandlerOp(OP_TAILCALL, fixed_b=1)

    # 2. LOADK: `STK(I[A], I[B])` call syntax (MoonSec signature!)
    if len(ch) == 1 and isinstance(ch[0], LA.ExprStmt) and isinstance(ch[0].e, LA.Call):
        c = ch[0].e
        if len(c.args) == 2 and "I[A]" in norm and "I[B]" in norm:
            return MsHandlerOp(OP_LOADK, b_adj=-1)
        # Single-stmt CALL00: `STK[I[A]]()`
        if len(c.args) == 0:
            return MsHandlerOp(OP_CALL, fixed_b=1, fixed_c=1)

    # 3. LOADNIL: `for _i = I[A], I[B] do stk[_i] = nil end`
    if len(ch) == 1 and isinstance(ch[0], LA.ForNum) and "=nil" in s:
        return MsHandlerOp(OP_LOADNIL)

    # 4a. FORPREP & FORLOOP (neither contains Lua `for` keyword!)
    if ">0" in s and "<=" in s and ">=" in s and "PC=I[B]" in s and "STK[" in s:
        return MsHandlerOp(OP_FORLOOP, is_jmp_abs=True)
    if ("+2)" in s or "+2]" in s) and "PC=I[B]" in s and ("-STK[" in s or "+3]=" in s) and "FOR" not in norm:
        return MsHandlerOp(OP_FORPREP, is_jmp_abs=True)

    # 4b. TFORLOOP / SETLIST / VARARG / CONCAT / CLOSE / CALL with loop
    if "FOR" in norm:
        if ("+1]" in s and ("+2)" in s or "PC=I[B]" in s)) and ("PC=(PC+1)" in s or "PC=PC+1" in s):
            return MsHandlerOp(OP_TFORLOOP, is_jmp_abs=True)
        if ".." in s:
            return MsHandlerOp(OP_CONCAT)
        if re.search(r"FOR\w+=0,", s) or ("+1]" in s and "I[C]" not in s and "*50" not in s and not re.search(r"(?:\]|@\w+)\(", s)):
            return MsHandlerOp(OP_VARARG, fixed_b=0 if "I[B]" not in norm else None)
        if "*50" in s or ("+1)," in s and "@" in norm and "(" in norm and "STK[" not in norm.split(")")[0]):
            return MsHandlerOp(OP_SETLIST, fixed_b=0 if "I[B]" not in norm else None)
        if "table.insert" in norm:
            return MsHandlerOp(OP_SETLIST, fixed_b=None if "I[B]" in norm else 0)
        if not re.search(r"(?:\]|@\w+)\(", s) and norm.count("FOR") >= 2:
            return MsHandlerOp(OP_CLOSE)
        # CALL with loop copying results
        if re.search(r"(?:\]|@\w+)\(", s):
            rel_b = bool(re.search(r"unpack\(STK,\S+,\s*I\[B\]\s*\)", s))
            fb = 1 if "()" in s else (2 if ("+1)]" in s and "I[B]" not in norm) else None)
            fc = 0 if "I[C]" not in norm else None
            return MsHandlerOp(OP_CALL, rel_call_b=rel_b, fixed_b=fb, fixed_c=fc)

    # 5. JMP: single assign `PC = I[B]`
    if s == "PC=I[B]":
        return MsHandlerOp(OP_JMP, is_jmp_abs=True)

    # 6. Conditional Jumps & Tests: EQ / LT / LE / TEST / TESTSET
    if s.startswith("IF") or ("PC=I[B]" in s and ("IF" in norm or "and" in norm or "or" in norm)):
        if "TEST" not in norm and ("==" in s or "~=" in s or "<" in s or ">" in s):
            if "==" in s or "~=" in s:
                op = OP_EQ
                inv = "~=" in s
            elif "<=" in s or ">=" in s:
                op = OP_LE
                inv = ("PC=I[B]ELSE" in s)
            else:
                op = OP_LT
                inv = ("PC=I[B]ELSE" in s)
            use_stk_a = "STK[I[A]]" in s
            use_stk_c = "STK[I[C]]" in s
            return MsHandlerOp(
                op,
                invert_cmp=inv,
                use_a_as_b=True,
                kb_add_255=not use_stk_a,
                kc_add_255=not use_stk_c,
            )
        if "=L" in s or "I[A]=" in s or "STK[I[A]]=" in s:
            tc = 1 if "IF(not" in s else 0
            return MsHandlerOp(OP_TESTSET, test_c=tc)
        tc = 1 if "IF(not" in s else 0
        return MsHandlerOp(OP_TEST, test_c=tc, fixed_b=0)

    if ("PC=(PC+1)" in s or "PC=PC+1" in s) and "PC=I[B]" in s and "STK[" in s:
        tc = 1 if "IF(not" in s else 0
        return MsHandlerOp(OP_TESTSET, test_c=tc)

    # 7. SELF: `stk[a+1] = stk[b]; stk[a] = ...`
    if ("+1)]=" in s or "+1]=" in s) and "STK[I[B]]" in s and s.count("=") >= 2:
        return MsHandlerOp(OP_SELF, kc_add_255=("STK[I[C]]" not in s))

    # 8. Binary arithmetic & unary ops (check BEFORE CALL!)
    m_arith = re.match(r"^STK\[I\[A\]\]=\((STK\[I\[B\]\]|I\[B\])([\+\-\*/%\^])(STK\[I\[C\]\]|I\[C\])\)$", s)
    if m_arith:
        op_map = {"+": OP_ADD, "-": OP_SUB, "*": OP_MUL, "/": OP_DIV, "%": OP_MOD, "^": OP_POW}
        return MsHandlerOp(
            op_map[m_arith.group(2)],
            kb_add_255=(m_arith.group(1) == "I[B]"),
            kc_add_255=(m_arith.group(3) == "I[C]"),
        )
    if "=-(STK[" in s or "=-STK[" in s or "=(-STK[" in s:
        return MsHandlerOp(OP_UNM)
    if "=(not" in s or "=notSTK" in s:
        return MsHandlerOp(OP_NOT)
    if "=(#" in s or "=#STK" in s:
        return MsHandlerOp(OP_LEN)
    if "STK[I[A]]={}" in s:
        return MsHandlerOp(OP_NEWTABLE)
    if "~=0" in s:
        has_skip = "(PC+1)" in s or "PC=PC+1" in s
        return MsHandlerOp(OP_LOADBOOL, fixed_c=1 if has_skip else 0)

    # 9. CLOSURE / CALL without loop (only match true function calls `](` or `@name(`!)
    if re.search(r"(?:\]|@\w+)\(", s) and "I[B]" in norm and "I[A]" in norm and "@" in norm and "STK[I[A]]=" in s:
        rhs = s.split("=", 1)[1]
        if not rhs.startswith("STK["):
            return MsHandlerOp(OP_CLOSURE)
    if re.search(r"(?:\]|@\w+)\(", s):
        fc = 2 if re.search(r"STK\[(?:I\[A\]|@\w+)\]=STK\[", s) else 1
        fb = 1 if "()" in s else (2 if ("+1)]" in s or "+1)" in s) else None)
        return MsHandlerOp(OP_CALL, fixed_b=fb, fixed_c=fc)

    # GETTABLE: `stk[I[A]] = stk[I[B]][...]`
    if s.startswith("STK[I[A]]=STK[I[B]]["):
        return MsHandlerOp(OP_GETTABLE, kc_add_255=("STK[I[C]]" not in s))
    # SETTABLE: `stk[I[A]][...] = ...`
    if s.startswith("STK[I[A]]["):
        lhs, rhs = s.split("=", 1)
        return MsHandlerOp(
            OP_SETTABLE,
            kb_add_255=("STK[I[B]]" not in lhs),
            kc_add_255=("STK[I[C]]" not in rhs),
        )
    # MOVE: `stk[I[A]] = stk[I[B]]`
    if s == "STK[I[A]]=STK[I[B]]":
        return MsHandlerOp(OP_MOVE)
    # SETGLOBAL / SETUPVAL: `@env[I[B]] = STK[I[A]]`
    if re.match(r"^@\w+\[I\[B\]\]=STK\[I\[A\]\]$", s):
        return MsHandlerOp(OP_SETGLOBAL)
    # GETGLOBAL / GETUPVAL: `STK[I[A]] = @env[I[B]]`
    if re.match(r"^STK\[I\[A\]\]=@\w+\[I\[B\]\]$", s):
        return MsHandlerOp(OP_GETGLOBAL)
    # LOADK fallback: `STK[I[A]] = I[B]`
    if s == "STK[I[A]]=I[B]":
        return MsHandlerOp(OP_LOADK, b_adj=-1)

    return MsHandlerOp(OP_JMP, is_jmp_abs=True)


# =============================================================================
# Control-Flow Recovery & Anti-Tamper Peeling
# =============================================================================

def _find_upval_or_global_disambig(op: int, ins: MsInstr, consts: list[MsConst]) -> int:
    """In MoonSec V3, GETGLOBAL/SETGLOBAL always mark B in constant mask (is_kb=True), whereas GETUPVAL/SETUPVAL have is_kb=False."""
    if op == OP_GETGLOBAL and not ins.is_kb:
        return OP_GETUPVAL
    if op == OP_SETGLOBAL and not ins.is_kb:
        return OP_SETUPVAL
    return op


def _lift_ms_proto(proto: MsProto, mapping: dict[int, list[MsHandlerOp]], is_root: bool) -> LuaProto:
    out_consts = [LuaConst(c.kind, c.value) for c in proto.constants]
    code: list[LuaInstr] = []

    # Step 1: decode instructions, recording old_pc -> start new index for jump resolution
    old_to_new: dict[int, int] = {}
    raw_jumps: list[tuple[int, int]] = []  # (new_idx, old_target_pc)
    for ms_idx, ms in enumerate(proto.instructions):
        old_to_new[ms_idx] = len(code)
        hlist = mapping.get(ms.opnum)
        if not hlist:
            code.append(LuaInstr(OP_JMP, target=len(code) + 1))
            continue
        # Note: fused superinstructions consume consecutive ms instructions starting at ms_idx!
        # Wait: MoonSec JS emits 1 ms instruction per variant; real MoonSec with superinstructions
        # emits `pc = pc + 1` between handlers, advancing through extra ms entries cleanly.
        spec = hlist[0]
        op = _find_upval_or_global_disambig(spec.op, ms, out_consts)
        a, b, c = ms.a, ms.b, ms.c
        if op in (OP_GETGLOBAL, OP_SETGLOBAL, OP_LOADK):
            if ms.is_kb or spec.b_adj == -1:
                b = b - 1
            li = LuaInstr(op, a, bx=b, old_pc=ms.pc)
        elif op in (OP_CLOSURE,):
            li = LuaInstr(op, a, bx=b, c=c, old_pc=ms.pc)
        elif op in (OP_JMP, OP_FORLOOP, OP_FORPREP):
            # In MoonSec V3, ms.b was stored as (abs_target) or shifted in reader; abs target is ms.b (0-based)!
            li = LuaInstr(op, a, old_pc=ms.pc)
            raw_jumps.append((len(code), b))
        elif op in (OP_EQ, OP_LT, OP_LE):
            aa = 1 if spec.invert_cmp else 0
            bb = (a + 255) if (ms.is_ka or spec.kb_add_255) else a
            cc = (c + 255) if (ms.is_kc or spec.kc_add_255) else c
            # Preserve C# / MoonSec V3 RK handling: if ms.is_ka was set on raw blob and not yet offset:
            if ms.is_ka and bb < 256:
                bb = a + 255
            if ms.is_kc and cc < 256:
                cc = c + 255
            li = LuaInstr(op, aa, bb, cc, old_pc=ms.pc)
            # Notice MoonSec stores else_target in `b`! Emit explicit JMP after comparison if not already adjacent
            code.append(li)
            if not (ms_idx + 1 < len(proto.instructions) and mapping.get(proto.instructions[ms_idx + 1].opnum, [MsHandlerOp(0)])[0].op == OP_JMP):
                raw_jumps.append((len(code), b))
                code.append(LuaInstr(OP_JMP, old_pc=ms.pc))
            continue
        elif op == OP_TEST:
            tc = spec.test_c if spec.test_c >= 0 else (1 if c != 0 else 0)
            li = LuaInstr(OP_TEST, a, 0, tc, old_pc=ms.pc)
            code.append(li)
            if not (ms_idx + 1 < len(proto.instructions) and mapping.get(proto.instructions[ms_idx + 1].opnum, [MsHandlerOp(0)])[0].op == OP_JMP):
                raw_jumps.append((len(code), b))
                code.append(LuaInstr(OP_JMP, old_pc=ms.pc))
            continue
        elif op == OP_TESTSET:
            tc = spec.test_c if spec.test_c >= 0 else 0
            li = LuaInstr(OP_TESTSET, a, c, tc, old_pc=ms.pc)
            code.append(li)
            raw_jumps.append((len(code), b))
            code.append(LuaInstr(OP_JMP, old_pc=ms.pc))
            continue
        elif op == OP_TFORLOOP:
            li = LuaInstr(OP_TFORLOOP, a, 0, c, old_pc=ms.pc)
            code.append(li)
            raw_jumps.append((len(code), b))
            code.append(LuaInstr(OP_JMP, old_pc=ms.pc))
            continue
        else:
            if spec.kb_add_255 or (ms.is_kb and op in (OP_SETTABLE, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW)):
                if b < 256:
                    b = b + 255
            if spec.kc_add_255 or (ms.is_kc and op in (OP_GETTABLE, OP_SETTABLE, OP_SELF, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW)):
                if c < 256:
                    c = c + 255
            if spec.rel_call_b and op in (OP_CALL, OP_TAILCALL):
                b = b - a + 1
            if spec.rel_call_c and op == OP_CALL:
                c = c - a + 2
            if spec.fixed_b is not None:
                b = spec.fixed_b
            if spec.fixed_c is not None:
                c = spec.fixed_c
            if spec.b_adj and spec.fixed_b is None:
                b = b + spec.b_adj
            li = LuaInstr(op, a, b, c, old_pc=ms.pc)
        code.append(li)

    old_to_new[len(proto.instructions)] = len(code)

    # Resolve jump targets (0-based bytecode target pc -> code index)
    for cidx, tgt1 in raw_jumps:
        t0 = max(0, min(len(proto.instructions), tgt1))
        mapped = old_to_new.get(t0, len(code))
        code[cidx].target = mapped

    # Fix test-flip patterns (COND; JMP x; JMP y -> flip COND and drop first JMP)
    i = 0
    while i + 2 < len(code):
        if code[i].op in (OP_EQ, OP_LT, OP_LE, OP_TEST) and code[i + 1].op == OP_JMP and code[i + 2].op == OP_JMP:
            if code[i].op == OP_TEST:
                code[i].c ^= 1
            else:
                code[i].a ^= 1
            del code[i + 1]
            for ins in code:
                if ins.op in (OP_JMP, OP_FORPREP, OP_FORLOOP) and ins.target > i + 1:
                    ins.target -= 1
        i += 1

    # Strip MoonSec watermark guard in root chunk (`This file was protected with MoonSec V3...`)
    if is_root and code and code[0].op == OP_EQ:
        has_wm = False
        for rk in (code[0].b, code[0].c):
            if rk >= 256 and rk - 256 < len(out_consts):
                kc = out_consts[rk - 256]
                if kc.kind == "string" and str(kc.value).startswith("This file was protected with MoonSec"):
                    has_wm = True
                    break
        if has_wm and len(code) > 1 and code[1].op == OP_JMP and 0 < code[1].target < len(code):
            cut = code[1].target
            code = code[cut:]
            for ci in code:
                if ci.op in (OP_JMP, OP_FORPREP, OP_FORLOOP):
                    ci.target = max(0, ci.target - cut)

    # Fix missing RETURN after TAILCALL
    k = 0
    while k < len(code):
        if code[k].op == OP_TAILCALL and (k + 1 >= len(code) or code[k + 1].op != OP_RETURN):
            code.insert(k + 1, LuaInstr(OP_RETURN, code[k].a, 0, 0))
            for ins in code:
                if ins.op in (OP_JMP, OP_FORPREP, OP_FORLOOP) and ins.target > k + 1:
                    ins.target += 1
        k += 1

    if not code or not (code[-1].op == OP_RETURN and code[-1].b == 1):
        code.append(LuaInstr(OP_RETURN, 0, 1, 0))

    # Children pruning for root (after watermark strip) + recursive lift
    child_nups: dict[int, int] = {}
    ref_order: list[int] = []
    ref_seen: set[int] = set()
    for ci in code:
        if ci.op == OP_CLOSURE:
            child_nups[ci.bx] = max(child_nups.get(ci.bx, 0), ci.c)
            if ci.bx not in ref_seen:
                ref_seen.add(ci.bx)
                ref_order.append(ci.bx)
    children: list[LuaProto] = []
    remap = {old: idx for idx, old in enumerate(ref_order)}
    for ci in code:
        if ci.op == OP_CLOSURE and ci.bx in remap:
            ci.bx = remap[ci.bx]
    for old_idx in ref_order:
        if 0 <= old_idx < len(proto.children):
            ch = _lift_ms_proto(proto.children[old_idx], mapping, False)
            ch.num_upvalues = child_nups.get(old_idx, 0)
            children.append(ch)

    has_vararg = is_root or any(c.op == OP_VARARG for c in code)
    max_s = max([proto.param_count + 2] + [max(c.a, c.b if c.b < 256 else 0, c.c if c.c < 256 else 0) + 4 for c in code])
    return LuaProto(
        param_count=proto.param_count,
        num_upvalues=0,
        max_stack=min(255, max_s),
        is_vararg=2 if has_vararg else 0,
        code=code,
        constants=out_consts,
        children=children,
    )


def _rewrite_hash_helpers(script: str, helpers: dict[str, str]) -> str:
    """Replace MoonSec packed constant accesses `tab.KEY8CHAR` -> readable Lua (`string.char`, etc.)."""
    if not helpers:
        return script
    for k, val in helpers.items():
        if re.fullmatch(r"[A-Za-z0-9_]+", k):
            script = re.sub(rf"\b[A-Za-z_]\w*\.{re.escape(k)}\b", val, script)
    return script


# =============================================================================
# Public API & CLI
# =============================================================================

def detect_moonsec(source: str) -> bool:
    head = source[:512]
    if "Protected_by_MoonSecV" in head or "protected with MoonSec" in head or "MoonSec V3" in head:
        return True
    if re.search(r'\(\d+\+\(function\(\)\s*return\s+0\s+end\)\(\)\)', source):
        return True
    return False


def deobfuscate_moonsec(source: str, *, _depth: int = 0) -> dict[str, Any]:
    if _depth > 3:
        raise MoonSecError("Too many MoonSec anti-tamper layers")

    toks = LA.lex_lua(source)
    helpers = _extract_const_helpers(toks)
    clean_vm = _rewrite_hash_helpers(source, helpers)
    stmts = LA.parse_lua(clean_vm)

    payload, bk, ck = _extract_keys_and_payload(clean_vm, toks)
    raw = decode_moonsec_bytes(payload, bk)
    root_ms, op_slots, op_var_slots = deserialize_moonsec(raw, ck, stmts)
    used_opnums = _collect_used_opnums(root_ms)
    disp = _extract_moonsec_dispatch(stmts, op_slots, op_var_slots, used_opnums)
    mapping = {eid: _classify_moonsec_leaf(lbody, disp) for eid, lbody in disp.leaves.items()}

    # Anti-tamper outer script: check if root script assigns inner wrapped VM script string!
    top_assigns = [s for s in stmts if isinstance(s, LA.Assign) and len(s.values) == 1 and isinstance(s.values[0], LA.Str)]
    if _depth == 0 and len(stmts) > 5 and len(top_assigns) >= 2:
        cands = [i for i in root_ms.instructions if i.is_kb and not i.is_ka and not i.is_kc]
        if len(cands) >= 2 and 0 <= cands[-2].b - 1 < len(root_ms.constants) and root_ms.constants[cands[-2].b - 1].kind == MS_CK_NUM:
            at_key = int(root_ms.constants[cands[-2].b - 1].value)
            try:
                inner_src = decode_moonsec_bytes(top_assigns[1].values[0].v, at_key).decode("utf-8")
                if "local " in inner_src and ("function" in inner_src or "while" in inner_src):
                    return deobfuscate_moonsec(inner_src, _depth=_depth + 1)
            except Exception:
                pass

    lifted = _lift_ms_proto(root_ms, mapping, True)
    lua_src = lift_proto_to_lua(lifted)
    disasm = disassemble_proto(lifted)
    luac = write_luac(lifted)
    return {
        "source": lua_src,
        "disasm": disasm,
        "luac": luac,
        "proto": lifted,
        "bytecode_key": bk,
        "constant_key": ck,
        "handlers": len(mapping),
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Static MoonSec V3 deobfuscator (pure Python)")
    ap.add_argument("input", help="Input MoonSec-obfuscated Lua file")
    ap.add_argument("-o", "--out", help="Write output Lua (or .luac) to file")
    ap.add_argument("--luac", help="Write Lua 5.1 binary bytecode chunk")
    ap.add_argument("--disasm", action="store_true", help="Output disassembly instead of Lua source")
    args = ap.parse_args(argv)

    src = Path(args.input).read_text(encoding="latin-1")
    res = deobfuscate_moonsec(src)
    if args.luac:
        Path(args.luac).write_bytes(res["luac"])
    out_text = res["disasm"] if args.disasm else res["source"]
    if args.out:
        if args.out.endswith(".luac"):
            Path(args.out).write_bytes(res["luac"])
        else:
            Path(args.out).write_text(out_text, encoding="utf-8")
    else:
        sys.stdout.write(out_text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
