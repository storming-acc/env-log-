"""Pure-Python static IronBrew2 deobfuscator (LZW+base36, XOR bytecode, mutated BST, superops -> Lua 5.1 IR -> Lua)."""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
import itertools
import math
import re
import struct
import sys
from pathlib import Path
from typing import Any

from .. import lua_ast as LA
from ..luac_lift import (
    OP_ADD,
    OP_CALL,
    OP_CLOSE,
    OP_CLOSURE,
    OP_CONCAT,
    OP_DIV,
    OP_EQ,
    OP_FORLOOP,
    OP_FORPREP,
    OP_GETGLOBAL,
    OP_GETTABLE,
    OP_GETUPVAL,
    OP_JMP,
    OP_LE,
    OP_LEN,
    OP_LOADBOOL,
    OP_LOADK,
    OP_LOADNIL,
    OP_LT,
    OP_MOD,
    OP_MOVE,
    OP_MUL,
    OP_NEWTABLE,
    OP_NOT,
    OP_POW,
    OP_RETURN,
    OP_SELF,
    OP_SETGLOBAL,
    OP_SETLIST,
    OP_SETTABLE,
    OP_SETUPVAL,
    OP_SUB,
    OP_TAILCALL,
    OP_TEST,
    OP_TESTSET,
    OP_TFORLOOP,
    OP_UNM,
    OP_VARARG,
    LuaConst,
    LuaInstr,
    LuaProto,
    disassemble_proto,
    lift_proto_to_lua,
    write_luac,
)


class IB2Error(RuntimeError):
    """Raised when an IronBrew2 script cannot be statically decoded or lifted."""


# =============================================================================
# Constant String Decryptor & LZW Base-36 Payload Decoder
# =============================================================================

_IB2_STR_ENC_RE = re.compile(
    r'\(\(function\(\w+\).*?local\s+\w+\s*=\s*"((?:\\.|[^"\\])*)"\s*for\s+\w+\s*=\s*1\s*,\s*#\w+\s+do.*?end\)\s*\(\s*"((?:\\.|[^"\\])*)"\s*\)\)',
    re.S,
)


def _unescape_ib2_bytes(raw_lit: str) -> bytes:
    """Decode decimal-escaped Lua string literal from ConstantEncryption.js."""
    out = bytearray()
    i = 0
    n = len(raw_lit)
    esc_map = {
        "a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11,
        "\\": 92, '"': 34, "'": 39,
    }
    while i < n:
        ch = raw_lit[i]
        if ch == "\\" and i + 1 < n:
            nx = raw_lit[i + 1]
            if nx in esc_map:
                out.append(esc_map[nx])
                i += 2
            elif nx.isdigit():
                j = i + 1
                digits = ""
                while j < n and j < i + 4 and raw_lit[j].isdigit():
                    digits += raw_lit[j]
                    j += 1
                out.append(int(digits) & 0xFF)
                i = j
            else:
                out.append(ord(nx) & 0xFF)
                i += 2
        else:
            out.append(ord(ch) & 0xFF)
            i += 1
    return bytes(out)


def strip_ib2_const_encryption(source: str) -> str:
    """Decrypt inline IB2 ConstantEncryption.js XOR IIFEs if present."""
    def _repl(m: re.Match[str]) -> str:
        tbl = _unescape_ib2_bytes(m.group(1))
        enc = _unescape_ib2_bytes(m.group(2))
        if not tbl:
            return m.group(0)
        tl = len(tbl)
        dec = bytes(enc[i] ^ tbl[i % tl] for i in range(len(enc)))
        text = dec.decode("latin-1")
        return '"' + "".join(f"\\{b}" if b < 32 or b >= 127 or b in (34, 92) else chr(b) for b in dec) + '"'

    return _IB2_STR_ENC_RE.sub(_repl, source)


def decode_ib2_lzw(s: str) -> bytes:
    """Decode IronBrew2 base36 length-prefixed LZW bytecode string."""
    if not s or not re.fullmatch(r"[0-9A-Za-z]+", s):
        raise IB2Error("Not an IB2 base-36 LZW payload")
    s_up = s.upper()
    pos = 0
    n = len(s_up)

    def read_code() -> int:
        nonlocal pos
        if pos >= n:
            raise IB2Error("Unexpected EOF in IB2 LZW stream")
        ln = int(s_up[pos], 36)
        pos += 1
        if ln <= 0 or pos + ln > n:
            raise IB2Error("Corrupt token length in IB2 LZW stream")
        val = int(s_up[pos:pos + ln], 36)
        pos += ln
        return val

    dict_tbl: dict[int, bytes] = {i: bytes([i]) for i in range(256)}
    next_code = 256
    first = read_code()
    if first > 255:
        raise IB2Error("Invalid initial LZW dictionary code")
    w = bytes([first])
    out = bytearray(w)
    while pos < n:
        k = read_code()
        if k in dict_tbl:
            entry = dict_tbl[k]
        elif k == next_code:
            entry = w + w[:1]
        else:
            raise IB2Error(f"Bad LZW dictionary code {k} (next={next_code})")
        out.extend(entry)
        dict_tbl[next_code] = w + entry[:1]
        next_code += 1
        w = entry
    return bytes(out)


def extract_ib2_payload_and_key(source: str, tokens: list[LA.Token] | None = None) -> tuple[bytes, int]:
    """Extract raw bytecode bytes (LZW or literal) and primary XOR key."""
    if tokens is None:
        tokens = LA.lex_lua(source)
    strs = [t.val for t in tokens if t.kind == "str"]

    # Find XOR key from BitXOR(..., KEY) / o(..., KEY) inside reader functions
    xor_key = 0
    m_xor = re.search(
        r"BitXOR\([^,]+,\s*(\d+)\)|local\s+function\s+\w+\(\)\s*local\s+\w+\s*=\s*\w+\([^,]+,\s*\w+\([^)]+\)\s*,\s*(\d+)\s*\)",
        source,
    )
    if m_xor:
        xor_key = int(m_xor.group(1) or m_xor.group(2))
    else:
        # Look for repeated `bxor_fn(..., KEY)` numeric literals in reader helpers
        cand_counts: dict[int, int] = {}
        for m in re.finditer(r"=\s*\w+\(\s*\w+\s*,\s*(\d+)\s*\)|\(\s*\w+\([^)]+\)\s*,\s*(\d+)\s*\)", source[:8000]):
            k = int(m.group(1) or m.group(2))
            if 0 <= k <= 255:
                cand_counts[k] = cand_counts.get(k, 0) + 1
        if cand_counts:
            xor_key = max(cand_counts, key=cand_counts.get)  # type: ignore[arg-type]

    # Try longest base-36 LZW candidates first
    for s in sorted(strs, key=len, reverse=True):
        if len(s) >= 8 and re.fullmatch(r"[0-9A-Za-z]+", s):
            try:
                raw = decode_ib2_lzw(s)
                if len(raw) >= 12:
                    return raw, xor_key
            except IB2Error:
                pass

    # Fallback: raw XOR-encoded binary string (`--no-compress`)
    best_raw = b""
    for s in strs:
        if len(s) >= 16 and not any(ch in s for ch in ("http", "LightWyn", "IronBrew")):
            b = s.encode("latin-1")
            if len(b) > len(best_raw):
                best_raw = b
    if best_raw:
        return best_raw, xor_key

    raise IB2Error("Could not locate IronBrew2 bytecode payload")


# =============================================================================
# Bytecode Deserialization
# =============================================================================

IB_CK_NIL = "nil"
IB_CK_BOOL = "bool"
IB_CK_NUM = "number"
IB_CK_STR = "string"


@dataclass
class IbConst:
    kind: str
    value: Any


@dataclass
class IbInstr:
    pc: int
    raw_idx: int
    opnum: int
    a: int
    b: int
    c: int
    is_ka: bool = False
    is_kb: bool = False
    is_kc: bool = False


@dataclass
class IbProto:
    param_count: int = 0
    constants: list[IbConst] = field(default_factory=list)
    instructions: list[IbInstr | None] = field(default_factory=list)  # None = Data placeholder hole
    children: list[IbProto] = field(default_factory=list)


class _IbFail(Exception):
    pass


class _IbReader:
    def __init__(self, raw: bytes, xor_key: int) -> None:
        self.buf = bytes(b ^ xor_key for b in raw)
        self.p = 0
        self.n = len(self.buf)

    def rem(self) -> int:
        return self.n - self.p

    def u8(self) -> int:
        if self.p >= self.n:
            raise _IbFail("eof u8")
        v = self.buf[self.p]
        self.p += 1
        return v

    def u16(self) -> int:
        if self.p + 2 > self.n:
            raise _IbFail("eof u16")
        v = struct.unpack_from("<H", self.buf, self.p)[0]
        self.p += 2
        return v

    def i32(self) -> int:
        if self.p + 4 > self.n:
            raise _IbFail("eof i32")
        v = struct.unpack_from("<i", self.buf, self.p)[0]
        self.p += 4
        return v

    def u32(self) -> int:
        if self.p + 4 > self.n:
            raise _IbFail("eof u32")
        v = struct.unpack_from("<I", self.buf, self.p)[0]
        self.p += 4
        return v

    def f64(self) -> float:
        if self.p + 8 > self.n:
            raise _IbFail("eof f64")
        v = struct.unpack_from("<d", self.buf, self.p)[0]
        self.p += 8
        return v

    def str_(self) -> str:
        ln = self.i32()
        if ln < 0 or ln > self.rem():
            raise _IbFail(f"bad strlen {ln}")
        if ln == 0:
            return ""
        s = self.buf[self.p:self.p + ln].decode("latin-1")
        self.p += ln
        return s

    def read_proto(self, steps: tuple[str, ...], const_tags: dict[int, str], depth: int = 0) -> IbProto:
        if depth > 48:
            raise _IbFail("depth")
        proto = IbProto()

        # IB2 writes Constants FIRST before the permuted ChunkStep loop!
        nconsts = self.i32()
        if nconsts < 0 or nconsts > self.rem():
            raise _IbFail("nconsts")
        for _ in range(nconsts):
            t = self.u8()
            ck = const_tags.get(t, IB_CK_NIL)
            if ck == IB_CK_BOOL:
                proto.constants.append(IbConst(IB_CK_BOOL, self.u8() != 0))
            elif ck == IB_CK_NUM:
                proto.constants.append(IbConst(IB_CK_NUM, self.f64()))
            elif ck == IB_CK_STR:
                proto.constants.append(IbConst(IB_CK_STR, self.str_()))
            else:
                proto.constants.append(IbConst(IB_CK_NIL, None))

        for step in steps:
            if step == "params":
                proto.param_count = self.u8()
            elif step == "instructions":
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem():
                    raise _IbFail("instr cnt")
                for idx in range(cnt):
                    desc = self.u8()
                    if desc & 1:
                        proto.instructions.append(None)  # InstructionType.Data hole
                        continue
                    ty = (desc >> 1) & 3
                    mask = (desc >> 3) & 7
                    opnum = self.u16()
                    a = self.u16()
                    b = 0
                    c = 0
                    if ty == 0:
                        b = self.u16()
                        c = self.u16()
                    elif ty == 1:
                        b = self.u32()
                    elif ty == 2:
                        b = self.i32() - 65536
                    elif ty == 3:
                        b = self.i32() - 65536
                        c = self.u16()
                    proto.instructions.append(IbInstr(
                        pc=idx,
                        raw_idx=idx,
                        opnum=opnum,
                        a=a,
                        b=b,
                        c=c,
                        is_ka=bool(mask & 1),
                        is_kb=bool(mask & 2),
                        is_kc=bool(mask & 4),
                    ))
            elif step == "functions":
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem() // 4:
                    raise _IbFail("fn cnt")
                for _ in range(cnt):
                    proto.children.append(self.read_proto(steps, const_tags, depth + 1))
            elif step == "lines":
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem() // 4:
                    raise _IbFail("line cnt")
                for _ in range(cnt):
                    self.i32()
        return proto


def _extract_ib2_deser_hints(stmts: tuple[LA.Stmt, ...]) -> tuple[tuple[str, ...] | None, dict[int, str], bool]:
    """Inspect IB2 Deserialize() AST for const tags, ChunkStep order, and function 0-based vs 1-based indexing."""
    const_tags: dict[int, str] = {}
    steps: list[str] = []
    fn_zero_based = True

    for node in LA.walk_stmts(stmts):
        if isinstance(node, LA.Fn):
            # Look for Deserialize returning 4-item chunk `{Instrs, Functions, nil, Lines}`
            has_ret = any(
                isinstance(s, LA.Return) and len(s.exprs) == 1 and isinstance(s.exprs[0], LA.Table) and len(s.exprs[0].items) >= 3
                for s in node.body
            )
            has_const_loop = any(
                isinstance(s, LA.ForNum)
                and any(isinstance(sub, LA.If) and isinstance(sub.cond, LA.Bin) and sub.cond.op == "==" and isinstance(sub.cond.r, LA.Num) for sub in LA.walk_stmts(s.body))
                for s in node.body
            )
            if not (has_ret and has_const_loop):
                continue

            seen_consts = False
            for s in node.body:
                if isinstance(s, LA.ForNum):
                    has_tag_if = any(
                        isinstance(sub, LA.If) and isinstance(sub.cond, LA.Bin) and sub.cond.op == "==" and isinstance(sub.cond.r, LA.Num)
                        for sub in LA.walk_stmts(s.body)
                    )
                    if not seen_consts and has_tag_if:
                        seen_consts = True
                        for sub in LA.walk_stmts(s.body):
                            if isinstance(sub, LA.If):
                                def _chk(cond: LA.Expr, br: tuple[LA.Stmt, ...]) -> None:
                                    if isinstance(cond, LA.Bin) and cond.op == "==" and isinstance(cond.r, LA.Num):
                                        tag = int(cond.r.v)
                                        r = repr(br)
                                        if "~=" in r:
                                            const_tags[tag] = IB_CK_BOOL
                                        else:
                                            # Distinguish float vs string by calling `gString` vs `gFloat`
                                            # Wait: inspect call target frequencies later; default 0=str, 2=num or deduce from Deserialize order!
                                            if tag not in const_tags:
                                                const_tags[tag] = IB_CK_STR if len(const_tags) == 2 else IB_CK_NUM
                                _chk(sub.cond, sub.then)
                                for ec, eb in sub.elifs:
                                    _chk(ec, eb)
                        # Verify string vs float from helper definitions right above Deserialize:
                        # gFloat reads 2x gBits32 and returns math.ldexp; gString reads gSizet & sub
                        continue
                    r = repr(s.body)
                    if "65536" in r or "Band" in r or len(s.body) >= 1 and ("If(" in r):
                        if "instructions" not in steps:
                            steps.append("instructions")
                    elif len(s.body) == 1 and isinstance(s.body[0], LA.Assign) and isinstance(s.body[0].values[0], LA.Call):
                        if "functions" not in steps:
                            steps.append("functions")
                            tgt = s.body[0].targets[0]
                            if isinstance(tgt, LA.Index) and isinstance(tgt.key, LA.Name):
                                fn_zero_based = False
                    elif len(s.body) == 1 and "lines" not in steps:
                        steps.append("lines")
                elif isinstance(s, LA.Assign) and len(s.targets) == 1 and isinstance(s.targets[0], LA.Index):
                    if isinstance(s.targets[0].key, LA.Num) and int(s.targets[0].key.v) == 3 and "params" not in steps:
                        steps.append("params")

    return (tuple(steps) if len(steps) >= 3 else None), const_tags, fn_zero_based


def deserialize_ib2(raw: bytes, xor_key: int, stmts: tuple[LA.Stmt, ...], source: str) -> tuple[IbProto, bool]:
    """Deserialize IB2 chunk tree from XORed raw buffer, trying AST hints and verified tag/step orders."""
    hint_steps, hint_tags, fn_zero_based = _extract_ib2_deser_hints(stmts)

    # Also detect exact CONST_BOOL / CONST_FLOAT / CONST_STRING tags directly from Deserialize() text when available
    # Identify gFloat vs gString function names:
    m_bool = re.search(r"==\s*(\d+)\s*\)\s*then\s*\w+\s*=\s*\(\s*\w+\(\)\s*~=\s*0\s*\)", source)
    m_rest = re.findall(r"elseif\s*\(\s*\w+\s*==\s*(\d+)\s*\)\s*then\s*\w+\s*=\s*(\w+)\(\s*\)", source)
    m_fn_ldexp = re.search(r"local\s+function\s+(\w+)\(\s*\).*?2\s*\^\s*52", source, re.S)
    float_fn = m_fn_ldexp.group(1) if m_fn_ldexp else None
    if m_bool and len(m_rest) == 2:
        tmap_exact: dict[int, str] = {int(m_bool.group(1)): IB_CK_BOOL}
        for t_s, fn_n in m_rest:
            t_i = int(t_s)
            if float_fn and fn_n == float_fn:
                tmap_exact[t_i] = IB_CK_NUM
            elif float_fn:
                tmap_exact[t_i] = IB_CK_STR
        if len(tmap_exact) == 3:
            hint_tags = tmap_exact

    step_cands: list[tuple[str, ...]] = []
    if hint_steps:
        step_cands.append(hint_steps)
        if "lines" not in hint_steps:
            step_cands.append((*hint_steps, "lines"))
    for perm3 in itertools.permutations(("params", "instructions", "functions")):
        step_cands.append(perm3)
    for perm4 in itertools.permutations(("params", "instructions", "functions", "lines")):
        step_cands.append(perm4)

    tag_cands: list[dict[int, str]] = []
    if len(hint_tags) == 3 and set(hint_tags.values()) == {IB_CK_BOOL, IB_CK_NUM, IB_CK_STR}:
        tag_cands.append(hint_tags)
    keys = list(hint_tags.keys()) if len(hint_tags) == 3 else [0, 1, 2]
    for b, n, s in itertools.permutations(keys, 3):
        tm = {b: IB_CK_BOOL, n: IB_CK_NUM, s: IB_CK_STR}
        if tm not in tag_cands:
            tag_cands.append(tm)
    # Also common {1:bool, 2:num, 3:str}
    for b, n, s in itertools.permutations([1, 2, 3], 3):
        tm = {b: IB_CK_BOOL, n: IB_CK_NUM, s: IB_CK_STR}
        if tm not in tag_cands:
            tag_cands.append(tm)

    # Search step order x tag map for exact EOF parse with valid strings
    all_steps = list(dict.fromkeys(step_cands))
    best: tuple[int, IbProto] | None = None
    for stp in all_steps:
        for tm in tag_cands:
            r = _IbReader(raw, xor_key)
            try:
                proto = r.read_proto(stp, tm)
                if r.p == len(raw):
                    sc = sum(1 for i in proto.instructions if i is not None) * 2 + sum(
                        6 for c in proto.constants if c.kind == IB_CK_STR and len(str(c.value)) < 120 and all(32 <= ord(ch) <= 126 or ch in "\n\r\t" for ch in str(c.value))
                    )
                    if best is None or sc > best[0]:
                        best = (sc, proto)
            except _IbFail:
                pass
        if best is not None:
            break

    if best is None:
        raise IB2Error("Failed to deserialize IronBrew2 bytecode")
    return best[1], fn_zero_based


# =============================================================================
# VM Dispatch Tree & Handler Classifier
# =============================================================================

@dataclass
class IbHandlerOp:
    op: int
    a_slot: int = 2
    b_slot: int = 3
    c_slot: int = 4
    invert_cmp: bool = False
    kb_add_255: bool = False
    kc_add_255: bool = False
    test_c: int = 0
    b_adj: int = 0
    rel_call_b: bool = False
    rel_call_c: bool = False
    fixed_b: int | None = None
    fixed_c: int | None = None
    settable_ab_swapped: bool = False
    testset_ac_swapped: bool = False
    is_fused_cmp: bool = False
    is_custom_nop: bool = False


@dataclass
class IbDispatch:
    inst_name: str
    pc_name: str
    stk_name: str
    env_name: str
    upv_name: str
    protos_name: str
    top_name: str
    vararg_name: str
    leaves: dict[int, tuple[LA.Stmt, ...]]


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


def _collect_used_opnums(proto: IbProto, out: set[int] | None = None) -> set[int]:
    if out is None:
        out = set()
    for ins in proto.instructions:
        if ins is not None:
            out.add(ins.opnum)
    for ch in proto.children:
        _collect_used_opnums(ch, out)
    return out


def _extract_ib2_dispatch(stmts: tuple[LA.Stmt, ...], used_opnums: set[int]) -> IbDispatch:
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
        if not (isinstance(slast, LA.Assign) and slast.targets == (LA.Name(pc_name),)):
            continue
        mid = body[2:-1]
        if len(mid) != 1 or not isinstance(mid[0], LA.If):
            continue
        tree = mid[0]
        if not _is_tree_cond(tree.cond, enum_name):
            continue

        raw_leaves: list[tuple[tuple[LA.Stmt, ...], list[tuple[LA.Expr, bool]]]] = []
        _collect_tree(tree, [], enum_name, raw_leaves)

        nums: set[int] = set()
        for _, path in raw_leaves:
            for c, _ in path:
                for ex in LA.walk_exprs(c):
                    if isinstance(ex, LA.Num):
                        v = int(ex.v)
                        nums.update((max(0, v - 1), v, v + 1))
        used_sorted = sorted(used_opnums)
        candidates = sorted(set(range(max(nums | used_opnums, default=len(raw_leaves) + 2) + 2)) | nums | used_opnums)

        leaves: dict[int, tuple[LA.Stmt, ...]] = {}
        for lbody, path in raw_leaves:
            matched_used = []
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
            if matched_used:
                for mu in matched_used:
                    leaves[mu] = lbody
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
            if matched:
                leaves[matched[0]] = lbody

        # Identify inner closure (`return function(...) ... while true do ... end`) to resolve shadowed local names (`Stk`, `Env`, `Upv`, `Protos`, `Vararg`)
        stk_name = env_name = upv_name = protos_name = top_name = vararg_name = ""
        outer_fn = None
        inner_fn = None
        for fn in LA.walk_stmts(stmts):
            if isinstance(fn, LA.Fn) and len(fn.params) == 3:
                for st in fn.body:
                    if isinstance(st, LA.Return) and len(st.exprs) == 1 and isinstance(st.exprs[0], LA.Fn):
                        # Check whether node is inside st.exprs[0]
                        if any(sub is node for sub in LA.walk_stmts(st.exprs[0].body)):
                            outer_fn = fn
                            inner_fn = st.exprs[0]
                            break
            if inner_fn is not None:
                break

        if outer_fn is not None and inner_fn is not None:
            # Map outer parameters and locals before `return function(...)`
            outer_sym: dict[str, str] = {
                outer_fn.params[1]: "UPV",
                outer_fn.params[2]: "ENV",
            }
            for st in outer_fn.body:
                if isinstance(st, LA.Local) and len(st.names) == 1 and len(st.values) == 1:
                    nm = st.names[0]
                    val = st.values[0]
                    if isinstance(val, LA.Index) and isinstance(val.key, LA.Num) and int(val.key.v) == 2:
                        outer_sym[nm] = "PROTOS"
                    else:
                        outer_sym.pop(nm, None)  # shadowed by Chunk[1] / Chunk[3]

            # Track lexical scoping inside `inner_fn.body` up to the `while true` VM loop
            inner_sym: dict[str, str] = dict(outer_sym)
            for st in inner_fn.body:
                if st is node:
                    break
                if isinstance(st, LA.Local):
                    for i, nm in enumerate(st.names):
                        val = st.values[i] if i < len(st.values) else None
                        if isinstance(val, LA.Name) and val.id in inner_sym:
                            inner_sym[nm] = inner_sym[val.id]
                        elif nm in inner_sym:
                            inner_sym.pop(nm, None)  # local shadows outer param/var!
                elif isinstance(st, LA.ForNum):
                    # Arg copy loop: `for Idx = 0, PCount do if Idx >= Params then Vararg[Idx - Params] = ... else Stk[Idx] = ... end end`
                    for sub in LA.walk_stmts(st.body):
                        if isinstance(sub, LA.If) and sub.els is not None:
                            for ts in sub.then:
                                if isinstance(ts, LA.Assign) and len(ts.targets) == 1 and isinstance(ts.targets[0], LA.Index) and isinstance(ts.targets[0].target, LA.Name):
                                    vararg_name = ts.targets[0].target.id
                            for es in sub.els:
                                if isinstance(es, LA.Assign) and len(es.targets) == 1 and isinstance(es.targets[0], LA.Index) and isinstance(es.targets[0].target, LA.Name):
                                    stk_name = es.targets[0].target.id

            for sym_nm, role in inner_sym.items():
                if role == "ENV":
                    env_name = sym_nm
                elif role == "UPV" and sym_nm != stk_name:
                    upv_name = sym_nm
                elif role == "PROTOS" and sym_nm != stk_name:
                    protos_name = sym_nm

        if not stk_name:
            stk_votes: dict[str, int] = {}
            for lbody in leaves.values():
                for st in LA.walk_stmts(lbody):
                    if isinstance(st, LA.Assign) and len(st.targets) == 1 and isinstance(st.targets[0], LA.Index):
                        t = st.targets[0]
                        if isinstance(t.target, LA.Name) and isinstance(t.key, LA.Index) and isinstance(t.key.target, LA.Name) and t.key.target.id == inst_name:
                            if t.target.id not in (env_name, upv_name):
                                stk_votes[t.target.id] = stk_votes.get(t.target.id, 0) + 1
            if stk_votes:
                stk_name = max(stk_votes, key=stk_votes.get)  # type: ignore[arg-type]

        return IbDispatch(
            inst_name=inst_name,
            pc_name=pc_name,
            stk_name=stk_name,
            env_name=env_name,
            upv_name=upv_name,
            protos_name=protos_name,
            top_name=top_name,
            vararg_name=vararg_name,
            leaves=leaves,
        )

    raise IB2Error("IronBrew2 VM dispatch loop not found")


def _render_ib2_norm(stmts: tuple[LA.Stmt, ...], disp: IbDispatch) -> str:
    def fmt_e(ex: LA.Expr, env_l: dict[str, str]) -> str:
        if isinstance(ex, LA.Name):
            if ex.id == disp.pc_name:
                return "PC"
            if ex.id == disp.inst_name:
                return "INST"
            if disp.stk_name and ex.id == disp.stk_name:
                return "STK"
            if disp.env_name and ex.id == disp.env_name:
                return "ENV"
            if disp.upv_name and ex.id == disp.upv_name:
                return "UPV"
            if disp.protos_name and ex.id == disp.protos_name:
                return "PROTOS"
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
            if t == "INST" and isinstance(ex.key, LA.Num):
                sl = int(ex.key.v)
                lbl = {1: "E", 2: "A", 3: "B", 4: "C"}.get(sl, str(sl))
                return f"I[{lbl}]"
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
            parts.append(_render_ib2_norm(st.body, disp))
        elif isinstance(st, LA.Local):
            for i, nm in enumerate(st.names):
                val = fmt_e(st.values[i], env_l) if i < len(st.values) else "nil"
                if val == "nil" or val.startswith("I[") or val == "STK":
                    if val != "nil":
                        env_l[nm] = val
                else:
                    parts.append(f"L {nm}={val}")
        elif isinstance(st, LA.Assign):
            if (
                len(st.targets) == 1
                and isinstance(st.targets[0], LA.Name)
                and len(st.values) == 1
            ):
                tnm = st.targets[0].id
                if tnm not in (disp.pc_name, disp.inst_name, disp.stk_name, disp.env_name, disp.upv_name, disp.protos_name):
                    rhs0 = fmt_e(st.values[0], env_l)
                    if rhs0.startswith("I[") or rhs0 == "STK" or re.fullmatch(r"STK\[(?:I\[[A-Z]\]|@[A-Za-z_]\w*)\]", rhs0):
                        env_l[tnm] = rhs0
                        continue
            lhs = [fmt_e(t, env_l) for t in st.targets]
            rhs = [fmt_e(v, env_l) for v in st.values]
            parts.append(f"{','.join(lhs)}={','.join(rhs)}")
        elif isinstance(st, LA.ExprStmt):
            parts.append(fmt_e(st.e, env_l))
        elif isinstance(st, LA.If):
            c = fmt_e(st.cond, env_l)
            th = _render_ib2_norm(st.then, disp)
            el = _render_ib2_norm(st.els, disp) if st.els is not None else ""
            eb = ";".join(f"ELIF {fmt_e(ec, env_l)} THEN {_render_ib2_norm(eb_, disp)}" for ec, eb_ in st.elifs)
            parts.append(f"IF {c} THEN {th}{' ' + eb if eb else ''}{' ELSE ' + el if el else ''} END")
        elif isinstance(st, LA.ForNum):
            parts.append(f"FOR {st.var}={fmt_e(st.init, env_l)},{fmt_e(st.final, env_l)} DO {_render_ib2_norm(st.body, disp)} END")
        elif isinstance(st, LA.Return):
            parts.append("RET " + ",".join(fmt_e(e, env_l) for e in st.exprs))
    return "; ".join(p for p in parts if p)


def _split_ib2_superop(body: tuple[LA.Stmt, ...], disp: IbDispatch) -> list[tuple[LA.Stmt, ...]]:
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


def _classify_ib2_chunk(ch: tuple[LA.Stmt, ...], disp: IbDispatch) -> IbHandlerOp:
    while len(ch) == 1 and isinstance(ch[0], LA.Do):
        ch = ch[0].body
    if not ch:
        return IbHandlerOp(OP_JMP, is_custom_nop=True)

    norm = _render_ib2_norm(ch, disp)
    s = norm.replace(" ", "")

    # Custom IB2 VM stack/fenv opcodes
    if s.startswith("STK={};FOR"):
        return IbHandlerOp(OP_JMP, is_custom_nop=True)
    if s == "STK[I[A]]=STK":
        return IbHandlerOp(OP_JMP, is_custom_nop=True)
    if s == "ENV=STK[I[A]]":
        return IbHandlerOp(OP_JMP, is_custom_nop=True)

    # RETURN & TAILCALL
    if "RET" in norm and "FOR" not in norm:
        if "STK[" in s and re.search(r"(?:\]|@\w+)\(", s):
            if "unpack" in norm.lower():
                rel_b = bool(re.search(r",\s*I\[B\]\s*\)", s))
                return IbHandlerOp(OP_TAILCALL, rel_call_b=rel_b, fixed_b=None if rel_b else 0)
            if "+1)]" in s:
                return IbHandlerOp(OP_TAILCALL, fixed_b=2)
            return IbHandlerOp(OP_TAILCALL, fixed_b=1)
        if norm.strip() == "RET":
            return IbHandlerOp(OP_RETURN, fixed_b=1)
        if re.search(r"I\[B\]\s*\)", norm):
            return IbHandlerOp(OP_RETURN, b_adj=2)
        if re.search(r"STK\[I\[A\]\],STK\[", s):
            return IbHandlerOp(OP_RETURN, fixed_b=3)
        if "unpack" in norm.lower():
            return IbHandlerOp(OP_RETURN, fixed_b=0)
        if s.endswith("STK[I[A]]"):
            return IbHandlerOp(OP_RETURN, fixed_b=2)

    # LOADNIL
    if len(ch) == 1 and isinstance(ch[0], LA.ForNum) and "=nil" in s:
        return IbHandlerOp(OP_LOADNIL)

    # FORPREP & FORLOOP
    if ">0" in s and "<=" in s and ">=" in s and "PC=I[B]" in s and "STK[" in s:
        return IbHandlerOp(OP_FORLOOP)
    if "+2)" in s and ">STK[" in s and "<STK[" in s and "PC=I[B]" in s:
        return IbHandlerOp(OP_FORPREP)
    if ("+2)" in s or "+2]" in s) and "PC=I[B]" in s and ("-STK[" in s or "+3]=" in s) and "FOR" not in norm:
        return IbHandlerOp(OP_FORPREP)

    # Loop-containing opcodes: TFORLOOP / CONCAT / VARARG / SETLIST / CLOSE / CALL / CLOSURE (with upvals)
    if "FOR" in norm:
        if "PROTOS[I[B]]" in s and "PC=(PC+1)" in s:
            return IbHandlerOp(OP_CLOSURE)
        if "+2]" in s and "+3]" in s and "PC=(PC+1)" in s:
            return IbHandlerOp(OP_TFORLOOP)
        if ".." in s:
            return IbHandlerOp(OP_CONCAT)
        if re.search(r"FOR\w+=0,", s) and "I[B]" not in norm and not re.search(r"(?:\]|@\w+)\(", s):
            return IbHandlerOp(OP_VARARG, fixed_b=0)
        if re.search(r"FOR\w+=0,(?:I\[B\]|@\w+)-2", s) and not re.search(r"(?:\]|@\w+)\(", s):
            return IbHandlerOp(OP_VARARG)
        if re.search(r"@\w+\(@?\w+,STK\[", s) and "I[C]" not in norm:
            return IbHandlerOp(OP_SETLIST, rel_call_b=True)
        if "*50" in s:
            return IbHandlerOp(OP_SETLIST, fixed_b=0 if "I[B]" not in norm else None)
        if not re.search(r"(?:\]|@\w+)\(", s) and norm.count("FOR") >= 2:
            return IbHandlerOp(OP_CLOSE)
        # CALL variants with `for Idx = A, ...`
        if re.search(r"(?:\]|@\w+)\(", s):
            rel_b = bool(re.search(r",\s*I\[B\]\s*\)", s))
            rel_c = "I[C]" in norm
            fb = 1 if "()" in s else (2 if "+1)]" in s and "I[B]" not in norm else (0 if "I[B]" not in norm else None))
            fc = 0 if not rel_c else None
            return IbHandlerOp(OP_CALL, rel_call_b=rel_b, rel_call_c=rel_c, fixed_b=fb, fixed_c=fc)

    # JMP
    if s == "PC=I[B]":
        return IbHandlerOp(OP_JMP)

    # Conditional Jumps & Tests: OpEq / OpNe / OpLt / OpGe / OpLe / OpGt / OpTest / OpTestSet
    if s.startswith("IF") or ("PC=I[B]" in s and "IF" in norm):
        if "==" in s or "~=" in s or "<" in s or ">" in s:
            if "==" in s or "~=" in s:
                op = OP_EQ
                inv = ("~=" in s)
            elif "<=" in s:
                op = OP_LE
                inv = ("PC=I[B]ELSE" in s)
            else:
                op = OP_LT
                inv = ("PC=I[B]ELSE" in s)
            return IbHandlerOp(
                op,
                invert_cmp=inv,
                kb_add_255=("STK[I[A]]" not in s),
                kc_add_255=("STK[I[C]]" not in s),
                is_fused_cmp=True,
            )
        tc = 0 if "IF(not" in s else 1
        if "STK[I[C]]=" in s:
            return IbHandlerOp(OP_TESTSET, test_c=tc, testset_ac_swapped=True, is_fused_cmp=True)
        return IbHandlerOp(OP_TEST, test_c=tc, fixed_b=0, is_fused_cmp=True)

    # SELF
    if ("+1]=" in s or "+1)]=" in s) and "STK[I[B]]" in s and s.count("=") >= 2:
        return IbHandlerOp(OP_SELF, kc_add_255=("STK[I[C]]" not in s))

    # Binary arithmetic
    m_arith = re.match(r"^STK\[I\[A\]\]=\((STK\[I\[B\]\]|I\[B\])([\+\-\*/%\^])(STK\[I\[C\]\]|I\[C\])\)$", s)
    if m_arith:
        op_map = {"+": OP_ADD, "-": OP_SUB, "*": OP_MUL, "/": OP_DIV, "%": OP_MOD, "^": OP_POW}
        return IbHandlerOp(
            op_map[m_arith.group(2)],
            kb_add_255=(m_arith.group(1) == "I[B]"),
            kc_add_255=(m_arith.group(3) == "I[C]"),
        )

    # NEWTABLE / LOADBOOL / UNM / NOT / LEN
    if "STK[I[A]]={}" in s:
        return IbHandlerOp(OP_NEWTABLE)
    if "~=0" in s:
        has_skip = "(PC+1)" in s or "PC=PC+1" in s
        return IbHandlerOp(OP_LOADBOOL, fixed_c=1 if has_skip else 0)
    if "=-(STK[" in s or "=-STK[" in s or "=(-STK[" in s:
        return IbHandlerOp(OP_UNM)
    if "=(not" in s or "=notSTK" in s:
        return IbHandlerOp(OP_NOT)
    if "=(#" in s or "=#STK" in s:
        return IbHandlerOp(OP_LEN)

    # CLOSURE without upvalues: `STK[I[A]] = Wrap(PROTOS[I[B]], nil, ENV)`
    if "PROTOS[I[B]]" in s and "STK[I[A]]=" in s:
        return IbHandlerOp(OP_CLOSURE, fixed_c=0)

    # CALL without loop (C=1 or C=2)
    if re.search(r"(?:\]|@\w+)\(", s):
        fc = 2 if re.search(r"^STK\[I\[A\]\]=STK\[", s) else 1
        rel_b = bool(re.search(r",\s*I\[B\]\s*\)", s))
        fb = 1 if "()" in s else (2 if "+1)]" in s and "I[B]" not in norm else (0 if "I[B]" not in norm else None))
        return IbHandlerOp(OP_CALL, rel_call_b=rel_b, fixed_b=fb, fixed_c=fc)

    # GETTABLE / SETTABLE / MOVE / GLOBALS / UPVALS / LOADK
    if s.startswith("STK[I[A]]=STK[I[B]]["):
        return IbHandlerOp(OP_GETTABLE, kc_add_255=("STK[I[C]]" not in s))
    if s.startswith("STK[I[B]][") and s.endswith("=STK[I[A]]"):
        lhs = s.split("=", 1)[0]
        return IbHandlerOp(OP_SETTABLE, settable_ab_swapped=True, kc_add_255=("STK[I[C]]" not in lhs))
    if s.startswith("STK[I[A]]["):
        lhs, rhs = s.split("=", 1)
        return IbHandlerOp(OP_SETTABLE, kb_add_255=("STK[I[B]]" not in lhs), kc_add_255=("STK[I[C]]" not in rhs))
    if s == "STK[I[A]]=STK[I[B]]":
        return IbHandlerOp(OP_MOVE)
    if s == "STK[I[A]]=ENV[I[B]]":
        return IbHandlerOp(OP_GETGLOBAL, b_adj=-1)
    if s == "ENV[I[B]]=STK[I[A]]":
        return IbHandlerOp(OP_SETGLOBAL, b_adj=-1)
    if s == "STK[I[A]]=UPV[I[B]]":
        return IbHandlerOp(OP_GETUPVAL)
    if s == "UPV[I[B]]=STK[I[A]]":
        return IbHandlerOp(OP_SETUPVAL)
    if s == "STK[I[A]]=I[B]":
        return IbHandlerOp(OP_LOADK, b_adj=-1)

    return IbHandlerOp(OP_JMP, is_custom_nop=True)


def _classify_ib2_leaf(body: tuple[LA.Stmt, ...], disp: IbDispatch) -> list[IbHandlerOp]:
    chunks = _split_ib2_superop(body, disp)
    if not chunks:
        return [IbHandlerOp(OP_JMP, is_custom_nop=True)]
    return [_classify_ib2_chunk(c, disp) for c in chunks]


# =============================================================================
# Translation to Lua 5.1 IR & Lifting
# =============================================================================

def _lift_ib2_proto(proto: IbProto, mapping: dict[int, list[IbHandlerOp]], fn_zero_based: bool, is_root: bool) -> LuaProto:
    out_consts = [LuaConst(c.kind, c.value) for c in proto.constants]
    code: list[LuaInstr] = []
    raw_to_new: dict[int, int] = {}
    raw_jumps: list[tuple[int, int]] = []

    raw_n = len(proto.instructions)
    referenced_pcs: set[int] = set()
    for p_ins in proto.instructions:
        if p_ins is None:
            continue
        hs = mapping.get(p_ins.opnum) or []
        if hs and hs[0].op in (OP_JMP, OP_FORLOOP, OP_FORPREP, OP_TFORLOOP, OP_EQ, OP_LT, OP_LE, OP_TEST, OP_TESTSET):
            referenced_pcs.add(p_ins.b)
        for sub in hs[1:]:
            if sub.op in (OP_JMP, OP_FORLOOP, OP_FORPREP, OP_TFORLOOP, OP_EQ, OP_LT, OP_LE, OP_TEST, OP_TESTSET):
                referenced_pcs.add(p_ins.b)

    idx = 0
    while idx < raw_n:
        raw_to_new[idx] = len(code)
        ins = proto.instructions[idx]
        if ins is None:
            idx += 1
            continue
        hlist = mapping.get(ins.opnum) or [IbHandlerOp(OP_JMP, is_custom_nop=True)]

        skip_next_slot = False
        for sub_i, spec in enumerate(hlist):
            cur_slot = idx + sub_i
            if cur_slot not in raw_to_new:
                raw_to_new[cur_slot] = len(code)
            cur = proto.instructions[cur_slot] if (cur_slot < raw_n and proto.instructions[cur_slot] is not None) else ins
            if spec.is_custom_nop:
                continue
            a, b, c = cur.a, cur.b, cur.c
            op = spec.op
            if op in (OP_GETGLOBAL, OP_SETGLOBAL, OP_LOADK):
                li = LuaInstr(op, a, bx=max(0, b - 1), old_pc=cur.pc)
            elif op == OP_CLOSURE:
                nup = spec.fixed_c if spec.fixed_c is not None else c
                child_bx = b if fn_zero_based else max(0, b - 1)
                code.append(LuaInstr(OP_CLOSURE, a, bx=child_bx, c=nup, old_pc=cur.pc))
                # Consume `nup` upvalue binding pseudo-instructions right after OpClosure
                for u in range(nup):
                    uslot = cur_slot + 1 + u
                    if uslot < raw_n and proto.instructions[uslot] is not None:
                        pu = proto.instructions[uslot]
                        uh = mapping.get(pu.opnum, [IbHandlerOp(OP_MOVE)])[0]
                        uop = OP_GETUPVAL if uh.op == OP_GETUPVAL else OP_MOVE
                        code.append(LuaInstr(uop, 0, pu.b, 0, old_pc=pu.pc))
                idx += nup
                continue
            elif op in (OP_JMP, OP_FORLOOP, OP_FORPREP):
                li = LuaInstr(op, a, old_pc=cur.pc)
                raw_jumps.append((len(code), b))
            elif op in (OP_EQ, OP_LT, OP_LE):
                aa = 1 if spec.invert_cmp else 0
                bb = (a + 255) if (cur.is_ka or spec.kb_add_255) else a
                cc = (c + 255) if (cur.is_kc or spec.kc_add_255) else c
                code.append(LuaInstr(op, aa, bb, cc, old_pc=cur.pc))
                raw_jumps.append((len(code), b))
                code.append(LuaInstr(OP_JMP, old_pc=cur.pc))
                if sub_i + 1 == len(hlist):
                    if (cur_slot + 1) in referenced_pcs:
                        raw_jumps.append((len(code), cur_slot + 2))
                        code.append(LuaInstr(OP_JMP, old_pc=cur.pc))
                    else:
                        skip_next_slot = True
                continue
            elif op == OP_TEST:
                if b == 0 and cur_slot + 1 < raw_n and proto.instructions[cur_slot + 1] is not None and (mapping.get(proto.instructions[cur_slot + 1].opnum) or [IbHandlerOp(OP_JMP)])[0].op == OP_JMP:
                    # Unmutated IB2 JS OpTest leaves B=0 and relies on the following OP_JMP
                    code.append(LuaInstr(OP_TEST, a, 0, spec.test_c, old_pc=cur.pc))
                else:
                    code.append(LuaInstr(OP_TEST, a, 0, spec.test_c, old_pc=cur.pc))
                    raw_jumps.append((len(code), b))
                    code.append(LuaInstr(OP_JMP, old_pc=cur.pc))
                    if sub_i + 1 == len(hlist):
                        if (cur_slot + 1) in referenced_pcs:
                            raw_jumps.append((len(code), cur_slot + 2))
                            code.append(LuaInstr(OP_JMP, old_pc=cur.pc))
                        else:
                            skip_next_slot = True
                continue
            elif op == OP_TESTSET:
                dest = c if spec.testset_ac_swapped else a
                src = a if spec.testset_ac_swapped else c
                if b == 0 and cur_slot + 1 < raw_n and proto.instructions[cur_slot + 1] is not None and (mapping.get(proto.instructions[cur_slot + 1].opnum) or [IbHandlerOp(OP_JMP)])[0].op == OP_JMP:
                    code.append(LuaInstr(OP_TESTSET, dest, src, spec.test_c, old_pc=cur.pc))
                else:
                    code.append(LuaInstr(OP_TESTSET, dest, src, spec.test_c, old_pc=cur.pc))
                    raw_jumps.append((len(code), b))
                    code.append(LuaInstr(OP_JMP, old_pc=cur.pc))
                    if sub_i + 1 == len(hlist):
                        if (cur_slot + 1) in referenced_pcs:
                            raw_jumps.append((len(code), cur_slot + 2))
                            code.append(LuaInstr(OP_JMP, old_pc=cur.pc))
                        else:
                            skip_next_slot = True
                continue
            elif op == OP_SETTABLE and spec.settable_ab_swapped:
                # IB2: Stk[B][RK(C)] = Stk[A] -> Lua 5.1: R(A=b)[RK(B=kc)] = R(C=a)
                kb = (c + 255) if (cur.is_kc or spec.kc_add_255) else c
                li = LuaInstr(OP_SETTABLE, b, kb, a, old_pc=cur.pc)
            else:
                if spec.kb_add_255 or (cur.is_kb and op in (OP_SETTABLE, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW)):
                    if b < 256:
                        b = b + 255
                if spec.kc_add_255 or (cur.is_kc and op in (OP_GETTABLE, OP_SETTABLE, OP_SELF, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW)):
                    if c < 256:
                        c = c + 255
                if spec.rel_call_b and op in (OP_CALL, OP_TAILCALL):
                    b = b - a + 1
                elif spec.rel_call_b and op == OP_SETLIST:
                    b = b - a
                if spec.rel_call_c and op == OP_CALL:
                    c = c - a + 2
                if spec.fixed_b is not None:
                    b = spec.fixed_b
                if spec.fixed_c is not None:
                    c = spec.fixed_c
                if spec.b_adj and spec.fixed_b is None:
                    b = b + spec.b_adj
                li = LuaInstr(op, a, b, c, old_pc=cur.pc)
            code.append(li)
        idx += max(1, len(hlist)) + (1 if skip_next_slot else 0)

    raw_to_new[raw_n] = len(code)
    for cidx, tgt in raw_jumps:
        t0 = max(0, min(raw_n, tgt))
        code[cidx].target = raw_to_new.get(t0, len(code))

    # Add trailing RETURN after TAILCALL if absent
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

    child_nups: dict[int, int] = {}
    for ci in code:
        if ci.op == OP_CLOSURE:
            child_nups[ci.bx] = max(child_nups.get(ci.bx, 0), ci.c)
    children: list[LuaProto] = []
    for cidx, ch in enumerate(proto.children):
        lc = _lift_ib2_proto(ch, mapping, fn_zero_based, False)
        lc.num_upvalues = child_nups.get(cidx, 0)
        children.append(lc)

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


# =============================================================================
# Public API & CLI
# =============================================================================

def detect_ib2(source: str) -> bool:
    head = source[:512]
    if "LightWyn" in head or "IronBrew" in head or "IB_INLINING" in head:
        return True
    if "BitXOR" in source[:4096] and re.search(r"local\s+function\s+\w+\(\w+\)\s*local\s+.*,.*=.*tonumber", source[:2048]):
        return True
    if re.search(r"\(\d+\)\s*;?\s*local\s+\w+\s*=\s*\w+\(\s*['\"][0-9A-Za-z]{20,}['\"]\s*\)", source[:4096]):
        return True
    return False


def deobfuscate_ib2(source: str) -> dict[str, Any]:
    cleaned = strip_ib2_const_encryption(source)
    toks = LA.lex_lua(cleaned)
    stmts = LA.parse_lua(cleaned)
    raw, xor_key = extract_ib2_payload_and_key(cleaned, toks)
    root_ib, fn_zero_based = deserialize_ib2(raw, xor_key, stmts, cleaned)
    used_ops = _collect_used_opnums(root_ib)
    disp = _extract_ib2_dispatch(stmts, used_ops)
    mapping = {eid: _classify_ib2_leaf(lb, disp) for eid, lb in disp.leaves.items()}

    lifted = _lift_ib2_proto(root_ib, mapping, fn_zero_based, True)
    lua_src = lift_proto_to_lua(lifted)
    disasm = disassemble_proto(lifted)
    luac = write_luac(lifted)
    return {
        "source": lua_src,
        "disasm": disasm,
        "luac": luac,
        "proto": lifted,
        "xor_key": xor_key,
        "handlers": len(mapping),
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Static IronBrew2 deobfuscator (pure Python)")
    ap.add_argument("input", help="Input IronBrew2-obfuscated Lua file")
    ap.add_argument("-o", "--out", help="Write output Lua (or .luac) to file")
    ap.add_argument("--luac", help="Write Lua 5.1 binary bytecode chunk")
    ap.add_argument("--disasm", action="store_true", help="Output disassembly instead of Lua source")
    args = ap.parse_args(argv)

    src = Path(args.input).read_text(encoding="latin-1")
    res = deobfuscate_ib2(src)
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
