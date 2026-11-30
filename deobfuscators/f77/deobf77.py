#!/usr/bin/env python3
"""Pure-Python 77fuscator static deobfuscator (full 6-layer port).

Ports all layers of 77fuscatorDeobfuscator-main cleanly to zero-dependency Python:
  1. Peel LZW+base36 outer compression and extract 77FUS| hex or raw blob.
  2. Statically evaluate XOR_KEY / NumberObfuscation IIFEs (with 0-255 brute force fallback).
  3. Brute-force per-build section order & constant tag permutations (v1 & v2 blobs).
  4. Extract VM dispatch binary search tree & structurally classify all opcode handlers.
  5. Lift proto tree (polymorphic repair, GetInstruction fixup, fake-global recovery,
     prologue strip, operand decode, CFG trace scheduling, encrypted string recovery).
  6. Emit reconstructed Lua source, textual disassembly, and stock Lua 5.1 .luac bytecode.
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
        OP_VARARG, OP_NAMES,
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
        OP_VARARG, OP_NAMES,
        LuaConst, LuaInstr, LuaProto, disassemble_proto, lift_proto_to_lua, write_luac,
    )


class Deobf77Error(Exception):
    pass


# =============================================================================
# Layer 1: Peel LZW + Base36 + 77FUS| Blob Extraction
# =============================================================================

_B36 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
_B36_MAP = {ch: idx for idx, ch in enumerate(_B36)}
_PAYLOAD_RE = re.compile(r"77FUS\|([0-9A-Z]+)")
_LONG_B36_RE = re.compile(r"'([0-9A-Z]{1000,})'")


def _is_pure_hex(s: str) -> bool:
    return len(s) % 2 == 0 and all(c in "0123456789ABCDEF" for c in s)


def _lzw_try_decode(payload: str, seed: int) -> str | None:
    n = len(payload)
    i = 0
    codes: list[int] = []
    while i < n:
        ch = payload[i]
        ln = _B36_MAP.get(ch, -1)
        i += 1
        if ln <= 0 or i + ln > n:
            return None
        val = 0
        for j in range(ln):
            d = _B36_MAP.get(payload[i + j], -1)
            if d < 0:
                return None
            val = val * 36 + d
        i += ln
        codes.append(val)
    if not codes:
        return None
    d_list = [chr(c) for c in range(seed)]
    first = codes[0]
    if first >= len(d_list):
        return None
    w = d_list[first]
    out = [w]
    for code in codes[1:]:
        if code < len(d_list):
            entry = d_list[code]
        elif code == len(d_list):
            entry = w + w[0]
        else:
            return None
        out.append(entry)
        d_list.append(w + entry[0])
        w = entry
    return "".join(out)


def peel_layers(script: str) -> tuple[str, bytes, bool]:
    """Return (vm_script, blob_bytes, was_compressed)."""
    vm_script = script
    was_compressed = False

    m = _PAYLOAD_RE.search(script)
    if m and m.group(1) and not _is_pure_hex(m.group(1)):
        payload = m.group(1)
        for seed in (256, 208):
            dec = _lzw_try_decode(payload, seed)
            if dec is not None and (m2 := _PAYLOAD_RE.search(dec)) and _is_pure_hex(m2.group(1)):
                vm_script = dec
                was_compressed = True
                break
        if not was_compressed:
            dec = _lzw_try_decode(payload, 256)
            if dec is None:
                raise Deobf77Error("Compressed 77FUS| payload failed LZW decode")
            vm_script = dec
            was_compressed = True

    # Try hex 77FUS| blob inside vm_script
    for hm in _PAYLOAD_RE.finditer(vm_script):
        pl = hm.group(1)
        if pl and _is_pure_hex(pl):
            return vm_script, bytes.fromhex(pl), was_compressed

    # Variant v2: prefix-less raw LZW+base36 blob in long '...' literal
    if "77FUS|" not in vm_script:
        for lm in _LONG_B36_RE.finditer(vm_script):
            pl = lm.group(1)
            dec = _lzw_try_decode(pl, 256) or _lzw_try_decode(pl, 208)
            if dec:
                return vm_script, dec.encode("latin-1"), was_compressed

    raise Deobf77Error("No 77fuscator payload blob found in script")


# =============================================================================
# Layer 2: Static XOR_KEY Evaluator
# =============================================================================

def _as_key(v: Any) -> int | None:
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        if math.isfinite(v) and v == math.floor(v) and 0 <= v <= 255:
            return int(v)
    return None


def find_xor_keys(stmts: tuple[LA.Stmt, ...]) -> list[int]:
    cands: list[int] = []
    for node in LA.walk_stmts(stmts):
        if isinstance(node, LA.Local) and node.names and node.names[0] == "XOR_KEY" and len(node.values) == 1:
            try:
                k = _as_key(LA.eval_expr(node.values[0], {}))
                if k is not None and k not in cands:
                    cands.insert(0, k)
            except LA.EvalFail:
                pass
        elif isinstance(node, LA.Call) and isinstance(node.func, LA.Fn):
            fn = node.func
            if (
                len(fn.params) == 1
                and len(fn.body) >= 2
                and isinstance(fn.body[0], LA.Local)
                and any(isinstance(s, LA.While) for s in fn.body)
            ):
                try:
                    k = _as_key(LA.eval_expr(node, {}))
                    if k is not None and k not in cands:
                        cands.append(k)
                except LA.EvalFail:
                    pass
    return cands


# =============================================================================
# Layer 3: Blob Deserializer (v1 and v2)
# =============================================================================

CK_NIL, CK_BOOL, CK_NUM, CK_STR = 0, 1, 2, 3
IK_ABC, IK_ABX, IK_ASBX, IK_ASBXC = 0, 1, 2, 3
SEC_PARAM, SEC_CONST, SEC_INST, SEC_FUNC = 0, 1, 2, 3


@dataclass
class BlobConst:
    kind: int
    data: Any = None
    tampered: bool = False


@dataclass
class BlobInstr:
    pc: int
    kind: int = IK_ABC
    enum: int = 0
    a: int = 0
    b: int = 0
    c: int = 0
    e: int = 0
    f: int = 0
    fields: dict[int, int] | None = None
    is_data: bool = False


@dataclass
class BlobProto:
    param_count: int = 0
    constants: list[BlobConst] = field(default_factory=list)
    instructions: list[BlobInstr] = field(default_factory=list)
    children: list[BlobProto] = field(default_factory=list)


class _ParseFail(Exception):
    pass


class _BlobStream:
    def __init__(self, data: bytes, xor_key: int) -> None:
        self.d = data
        self.n = len(data)
        self.p = 0
        self.key = xor_key

    def rem(self) -> int:
        return self.n - self.p

    def u8(self) -> int:
        if self.p >= self.n:
            raise _ParseFail("eof u8")
        v = self.d[self.p]
        self.p += 1
        return v

    def u16(self) -> int:
        if self.p + 2 > self.n:
            raise _ParseFail("eof u16")
        v = struct.unpack_from("<H", self.d, self.p)[0]
        self.p += 2
        return v

    def i16(self) -> int:
        if self.p + 2 > self.n:
            raise _ParseFail("eof i16")
        v = struct.unpack_from("<h", self.d, self.p)[0]
        self.p += 2
        return v

    def u24(self) -> int:
        if self.p + 3 > self.n:
            raise _ParseFail("eof u24")
        b0, b1, b2 = self.d[self.p], self.d[self.p + 1], self.d[self.p + 2]
        self.p += 3
        return b0 | (b1 << 8) | (b2 << 16)

    def i32(self) -> int:
        if self.p + 4 > self.n:
            raise _ParseFail("eof i32")
        v = struct.unpack_from("<i", self.d, self.p)[0]
        self.p += 4
        return v

    def f64(self) -> float:
        if self.p + 8 > self.n:
            raise _ParseFail("eof f64")
        v = struct.unpack_from("<d", self.d, self.p)[0]
        self.p += 8
        return v

    def uleb(self) -> int:
        val = 0
        shift = 0
        while True:
            b = self.u8()
            val |= (b & 0x7F) << shift
            if (b & 0x80) == 0:
                return val
            shift += 7
            if shift > 35:
                raise _ParseFail("bad uleb")

    def read_chunk_v1(self, order: tuple[int, ...], type_for_tag: tuple[int, ...], depth: int = 0) -> BlobProto:
        if depth > 32:
            raise _ParseFail("recursion")
        proto = BlobProto()
        for sec in order:
            if sec == SEC_PARAM:
                proto.param_count = self.u16() ^ self.key
                if proto.param_count > 1024:
                    raise _ParseFail("param count")
            elif sec == SEC_CONST:
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem():
                    raise _ParseFail("const count")
                for _ in range(cnt):
                    tag = self.u8()
                    if tag > 3:
                        raise _ParseFail("const tag")
                    kind = type_for_tag[tag]
                    if kind == CK_NIL:
                        proto.constants.append(BlobConst(CK_NIL))
                    elif kind == CK_BOOL:
                        proto.constants.append(BlobConst(CK_BOOL, self.u8() != 0))
                    elif kind == CK_NUM:
                        proto.constants.append(BlobConst(CK_NUM, self.f64()))
                    else:
                        flag = self.u8()
                        if flag == 1:
                            proto.constants.append(BlobConst(CK_STR, "", tampered=True))
                        elif flag != 0:
                            raise _ParseFail("str flag")
                        else:
                            ln = self.i32()
                            if ln < 0 or ln > self.rem():
                                raise _ParseFail("str len")
                            s = self.d[self.p:self.p + ln].decode("latin-1")
                            self.p += ln
                            proto.constants.append(BlobConst(CK_STR, s))
            elif sec == SEC_INST:
                cnt = self.uleb()
                if cnt > self.rem() // 4:
                    raise _ParseFail("inst count")
                for i in range(cnt):
                    desc = self.u8()
                    ins = BlobInstr(pc=i)
                    if desc & 1:
                        ins.is_data = True
                        proto.instructions.append(ins)
                        continue
                    itype = (desc >> 1) & 7
                    if itype > 3:
                        raise _ParseFail("itype")
                    ins.kind = itype
                    enum_v = self.uleb()
                    if enum_v > 4096:
                        raise _ParseFail("enum")
                    ins.enum = enum_v
                    ins.a = self.i16()
                    if itype == IK_ABC:
                        ins.b = self.u24()
                        ins.c = self.u24()
                        ins.e = self.i16()
                        ins.f = self.i32()
                    elif itype == IK_ABX:
                        ins.b = self.i32()
                    elif itype == IK_ASBX:
                        ins.b = self.i32() - 65536
                    else:
                        ins.b = self.i32() - 65536
                        ins.c = self.u24()
                        ins.e = self.i16()
                        ins.f = self.i32()
                    proto.instructions.append(ins)
            elif sec == SEC_FUNC:
                cnt = self.uleb()
                if cnt > self.rem() // 8:
                    raise _ParseFail("fn count")
                for _ in range(cnt):
                    proto.children.append(self.read_chunk_v1(order, type_for_tag, depth + 1))
        return proto

    def read_chunk_v2(self, order: tuple[int, ...], tag_to_kind: tuple[int, ...], field_order: list[tuple[int, bool]], depth: int = 0) -> BlobProto:
        if depth > 32:
            raise _ParseFail("recursion")
        proto = BlobProto()
        for sec in order:
            if sec == SEC_PARAM:
                proto.param_count = self.u16() ^ self.key
                if proto.param_count > 1024:
                    raise _ParseFail("param")
            elif sec == SEC_CONST:
                cnt = self.i32()
                if cnt < 0 or cnt > self.rem():
                    raise _ParseFail("const")
                for _ in range(cnt):
                    tag = self.u8()
                    if tag >= len(tag_to_kind):
                        raise _ParseFail("tag")
                    kind = tag_to_kind[tag]
                    if kind == CK_BOOL:
                        proto.constants.append(BlobConst(CK_BOOL, self.u8() != 0))
                    elif kind == CK_NUM:
                        proto.constants.append(BlobConst(CK_NUM, self.f64()))
                    elif kind == CK_STR:
                        flag = self.u8()
                        if flag == 1:
                            proto.constants.append(BlobConst(CK_STR, "", tampered=True))
                        elif flag != 0:
                            raise _ParseFail("str flag")
                        else:
                            ln = self.uleb()
                            if ln > self.rem():
                                raise _ParseFail("str len")
                            s = self.d[self.p:self.p + ln].decode("latin-1")
                            self.p += ln
                            proto.constants.append(BlobConst(CK_STR, s))
                    else:
                        raise _ParseFail("nil in v2")
            elif sec == SEC_INST:
                cnt = self.uleb()
                if cnt > self.rem() // 8:
                    raise _ParseFail("inst")
                for i in range(cnt):
                    desc = self.u8()
                    ins = BlobInstr(pc=i)
                    if desc & 1:
                        ins.is_data = True
                        proto.instructions.append(ins)
                        continue
                    enum_v = self.uleb()
                    if enum_v > 4096:
                        raise _ParseFail("enum")
                    ins.enum = enum_v
                    ins.fields = {}
                    for fkey, is16 in field_order:
                        ins.fields[fkey] = self.i16() if is16 else self.i32()
                    proto.instructions.append(ins)
            elif sec == SEC_FUNC:
                cnt = self.uleb()
                if cnt > self.rem() // 8:
                    raise _ParseFail("fn")
                for _ in range(cnt):
                    proto.children.append(self.read_chunk_v2(order, tag_to_kind, field_order, depth + 1))
        return proto


def _score_proto(proto: BlobProto) -> int:
    sc = 0
    if 0 <= proto.param_count <= 20:
        sc += 4
    sc += len(proto.instructions) * 2
    for c in proto.constants:
        if c.kind == CK_STR and not c.tampered:
            s = str(c.data)
            if len(s) <= 200 and all(32 <= ord(ch) <= 126 or ch in "\r\n\t" for ch in s):
                sc += 6
            elif len(s) > 0:
                sc -= 2
        elif c.kind == CK_NUM and not (math.isnan(float(c.data)) or math.isinf(float(c.data))):
            sc += 2
    for ch in proto.children:
        sc += _score_proto(ch)
    return sc


def _extract_v2_layout(vm_script: str) -> list[tuple[int, bool]] | None:
    m = re.search(
        r"([A-Za-z_]\w*)\s*=\s*\{\s*\[(\d+)\]\s*=\s*([A-Za-z_]\w*)\(\)\s*,\s*\[(\d+)\]\s*=\s*([A-Za-z_]\w*)\(\)\s*,?\s*\}",
        vm_script,
    )
    if not m:
        return None
    tvar, i32_reader = m.group(1), m.group(5)
    fields: dict[int, bool] = {int(m.group(4)): False}
    lo = max(0, m.start() - 300)
    hi = min(len(vm_script), m.end() + 300)
    win = vm_script[lo:hi]
    for fm in re.finditer(re.escape(tvar) + r"\s*\[(\d+)\]\s*=\s*([A-Za-z_]\w*)\(\)", win):
        fields[int(fm.group(1))] = fm.group(2) != i32_reader
    if len(fields) != 5:
        return None
    return list(fields.items())


@dataclass
class BlobResult:
    root: BlobProto
    xor_key: int
    is_v2: bool
    ties: list[BlobProto] = field(default_factory=list)


def deserialize_blob(blob: bytes, preferred_keys: list[int], vm_script: str) -> BlobResult:
    keys = list(preferred_keys) + [k for k in range(256) if k not in preferred_keys]
    orders = list(itertools.permutations((SEC_PARAM, SEC_CONST, SEC_INST, SEC_FUNC)))
    mappings = list(itertools.permutations((0, 1, 2, 3)))

    successes: list[tuple[int, BlobProto, int, bool]] = []
    pref_cnt = len(preferred_keys)

    for ki, key in enumerate(keys):
        if ki >= pref_cnt and successes:
            break
        data = bytes(b ^ key for b in blob)
        for order in orders:
            for mapping in mappings:
                type_for_tag = [0] * 4
                for t in range(4):
                    type_for_tag[mapping[t]] = t
                st = _BlobStream(data, key)
                try:
                    root = st.read_chunk_v1(order, tuple(type_for_tag))
                    if st.p == len(data):
                        successes.append((_score_proto(root), root, key, False))
                except _ParseFail:
                    pass

    if not successes:
        v2_fields = _extract_v2_layout(vm_script)
        if v2_fields is not None:
            v2_maps = list(itertools.permutations((CK_BOOL, CK_NUM, CK_STR)))
            field_orders = list(itertools.permutations(v2_fields))
            for ki, key in enumerate(keys):
                if ki >= pref_cnt and successes:
                    break
                data = bytes(b ^ key for b in blob)
                for f_ord in field_orders:
                    for order in orders:
                        for mapping in v2_maps:
                            st = _BlobStream(data, key)
                            try:
                                root = st.read_chunk_v2(order, mapping, list(f_ord))
                                if st.p == len(data):
                                    successes.append((_score_proto(root), root, key, True))
                            except _ParseFail:
                                pass

    if not successes:
        raise Deobf77Error("Failed to deserialize 77fuscator blob with any permutation/key")

    successes.sort(key=lambda x: x[0], reverse=True)
    best_sc, best_root, best_key, is_v2 = successes[0]
    ties = [r for sc, r, _, v2 in successes if v2 and sc == best_sc] if is_v2 else []
    return BlobResult(root=best_root, xor_key=best_key, is_v2=is_v2, ties=ties)


# =============================================================================
# Layer 4: Dispatch Tree + Structural Handler Classification
# =============================================================================

_LOADER_ARGS = (
    "Byte", "Char", "Sub", "Concat", "LDExp", "GetFEnv", "Setmetatable", "Select",
    "Unpack", "ToNumber", "Next", "Insert", "Floor", "BitXOR", "BOR", "BAnd",
    "GSub", "Abs", "BRSHIFT", "BLSHIFT",
)

_ROLE_NAMES = frozenset({
    "Stk", "Inst", "Const", "Instr", "InstrPoint", "Env", "Upvalues", "Lupvals",
    "Proto", "Chunk", "Top", "Args", "PCount", "Params", "Vararg", "Varargsz",
    "Cache", "PersistentStacks", "ConstantsCache", "BitXOR", "Wrap", "Unpack",
    "Select", "Abs", "Next", "GetFEnv", "_R",
})

_KEY_NAMES = ("KEY_A", "KEY_B", "KEY_C")


@dataclass
class DispatchInfo:
    instr_name: str
    inst_name: str
    ip_name: str
    enum_name: str
    enum_key: int
    leaves: dict[int, tuple[LA.Stmt, ...]]
    lib_aliases: dict[str, str]


def _recover_lib_aliases(stmts: tuple[LA.Stmt, ...]) -> dict[str, str]:
    arg_var: dict[str, str] = {}
    for node in LA.walk_stmts(stmts):
        names: list[str] | None = None
        vals: tuple[LA.Expr, ...] | None = None
        if isinstance(node, LA.Local) and node.values:
            names = list(node.names)
            vals = node.values
        elif isinstance(node, LA.Assign) and all(isinstance(v, LA.Name) for v in node.targets):
            names = [v.id for v in node.targets]  # type: ignore[attr-defined]
            vals = node.values
        if names and vals and len(vals) == 1 and isinstance(vals[0], LA.Varargs) and len(names) >= len(_LOADER_ARGS):
            for idx, role in enumerate(_LOADER_ARGS):
                arg_var[names[idx]] = role

    guard_map = {"BitXOR": "BitXOR", "BOR": "BitBOR", "BAnd": "BitBAND", "BRSHIFT": "BitRSHIFT", "BLSHIFT": "BitLSHIFT"}
    aliases: dict[str, str] = {}
    for node in LA.walk_stmts(stmts):
        tgt = None
        val = None
        if isinstance(node, LA.Local) and len(node.names) == 1 and len(node.values) == 1:
            tgt, val = node.names[0], node.values[0]
        elif isinstance(node, LA.Assign) and len(node.targets) == 1 and len(node.values) == 1 and isinstance(node.targets[0], LA.Name):
            tgt, val = node.targets[0].id, node.values[0]
        if tgt and isinstance(val, LA.Bin) and val.op == "or" and isinstance(val.l, LA.Name) and isinstance(val.r, LA.Fn):
            ident = arg_var.get(val.l.id)
            if ident and ident in guard_map:
                aliases[tgt] = guard_map[ident]
    return aliases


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

    # Handle elifs + else cleanly
    rest_stack: list[tuple[LA.Expr, bool]] = [(if_st.cond, False)]
    path.extend(rest_stack)
    for ec, eb in if_st.elifs:
        path.append((ec, True))
        descend(eb)
        path[-1] = (ec, False)
    if if_st.els is not None:
        descend(if_st.els)
    for _ in range(1 + len(if_st.elifs)):
        path.pop()


def extract_dispatch_tree(stmts: tuple[LA.Stmt, ...]) -> DispatchInfo:
    lib_aliases = _recover_lib_aliases(stmts)
    for node in LA.walk_stmts(stmts):
        if not isinstance(node, LA.While):
            continue
        if not (isinstance(node.cond, LA.Bool) and node.cond.v is True):
            continue
        body = node.body
        if len(body) < 4:
            continue
        s0, s1, slast = body[0], body[1], body[-1]
        if not (
            isinstance(s0, LA.Assign)
            and len(s0.targets) == 1 and len(s0.values) == 1
            and isinstance(s0.targets[0], LA.Name)
            and isinstance(s0.values[0], LA.Index)
            and isinstance(s0.values[0].target, LA.Name)
            and isinstance(s0.values[0].key, LA.Name)
        ):
            continue
        inst_name = s0.targets[0].id
        instr_name = s0.values[0].target.id
        ip_name = s0.values[0].key.id

        if not (
            isinstance(s1, LA.Assign)
            and len(s1.targets) == 1 and len(s1.values) == 1
            and isinstance(s1.targets[0], LA.Name)
            and isinstance(s1.values[0], LA.Index)
            and isinstance(s1.values[0].target, LA.Name)
            and s1.values[0].target.id == inst_name
            and isinstance(s1.values[0].key, LA.Num)
        ):
            continue
        enum_name = s1.targets[0].id
        enum_key = int(s1.values[0].key.v)

        if not (
            isinstance(slast, LA.Assign)
            and slast.targets == (LA.Name(ip_name),)
            and len(slast.values) == 1
            and isinstance(slast.values[0], LA.Bin)
            and slast.values[0].op == "+"
            and (
                (slast.values[0].l == LA.Name(ip_name) and slast.values[0].r == LA.Num(1.0))
                or (slast.values[0].r == LA.Name(ip_name) and slast.values[0].l == LA.Num(1.0))
            )
        ):
            continue

        middle = body[2:-1]
        if len(middle) != 1 or not isinstance(middle[0], LA.If):
            continue
        tree = middle[0]
        if not _is_tree_cond(tree.cond, enum_name):
            continue

        raw_leaves: list[tuple[tuple[LA.Stmt, ...], list[tuple[LA.Expr, bool]]]] = []
        _collect_tree(tree, [], enum_name, raw_leaves)
        leaves: dict[int, tuple[LA.Stmt, ...]] = {}
        cnt = len(raw_leaves)
        for lbody, path in raw_leaves:
            match = -1
            for cand in range(cnt):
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
                    if match != -1:
                        raise Deobf77Error(f"Ambiguous dispatch leaf ({match} vs {cand})")
                    match = cand
            if match < 0:
                raise Deobf77Error("Dispatch tree leaf did not match any enum")
            leaves[match] = lbody

        return DispatchInfo(
            instr_name=instr_name,
            inst_name=inst_name,
            ip_name=ip_name,
            enum_name=enum_name,
            enum_key=enum_key,
            leaves=leaves,
            lib_aliases=lib_aliases,
        )

    raise Deobf77Error("77fuscator VM dispatch loop not found")


@dataclass
class Template:
    kind: str
    variant: str
    body: tuple[LA.Stmt, ...]
    b_const: bool = False
    c_const: bool = False


def _build_templates() -> list[Template]:
    raw: list[tuple[str, str, str, bool, bool]] = []

    def add(kind: str, var: str, src: str, bc: bool = False, cc: bool = False) -> None:
        raw.append((kind, var, src, bc, cc))

    add("Move", "", "Stk[Inst[KEY_A]]=Stk[Inst[KEY_B]]", False, False)
    add("LoadK", "", "Stk[Inst[KEY_A]]=Const[Inst[KEY_B]]", True, False)
    add("LoadN", "", "Stk[Inst[KEY_A]]=Inst[KEY_B]", False, False)
    add("LoadBool", "", "Stk[Inst[KEY_A]]=(Inst[KEY_B]~=0)", False, False)
    add("LoadBoolSkip", "", "Stk[Inst[KEY_A]]=(Inst[KEY_B]~=0) InstrPoint=InstrPoint+1", False, False)
    add("LoadNil", "Multi", "for Idx=Inst[KEY_A],Inst[KEY_B] do Stk[Idx]=nil end", False, False)
    add("LoadNilSingle", "", "Stk[Inst[KEY_A]]=nil", False, False)
    add("LoadKList", "", "local off = Inst[KEY_A] for i = off, Inst[KEY_C] do Stk[i] = Const[i - off + 1] end", False, False)
    add("MoveList", "", "local A = Inst[KEY_A] local B = Inst[KEY_B] local diff = Inst[KEY_C] for i = A, B do Stk[i] = Stk[i - diff] end", False, False)

    add("GetUpval", "", "local UV=Upvalues[Inst[KEY_B]] Stk[Inst[KEY_A]]=UV[1][UV[2]]", False, False)
    add("SetUpval", "", "local UV=Upvalues[Inst[KEY_B]] UV[1][UV[2]]=Stk[Inst[KEY_A]]", False, False)
    add("GetGlobal", "", "Stk[Inst[KEY_A]]=Env[Const[Inst[KEY_B]]]", True, False)
    add("SetGlobal", "", "Env[Const[Inst[KEY_B]]]=Stk[Inst[KEY_A]]", True, False)

    add("GetTable", "", "Stk[Inst[KEY_A]]=Stk[Inst[KEY_B]][Stk[Inst[KEY_C]]]", False, False)
    add("GetTable", "ConstC", "Stk[Inst[KEY_A]]=Stk[Inst[KEY_B]][Const[Inst[KEY_C]]]", False, True)
    add("GetTableN", "", "Stk[Inst[KEY_A]]=Stk[Inst[KEY_B]][Inst[KEY_C]]", False, False)
    add("SetTable", "", "Stk[Inst[KEY_A]][Stk[Inst[KEY_B]]]=Stk[Inst[KEY_C]]", False, False)
    add("SetTable", "B", "Stk[Inst[KEY_A]][Const[Inst[KEY_B]]]=Stk[Inst[KEY_C]]", True, False)
    add("SetTable", "C", "Stk[Inst[KEY_A]][Stk[Inst[KEY_B]]]=Const[Inst[KEY_C]]", False, True)
    add("SetTable", "BC", "Stk[Inst[KEY_A]][Const[Inst[KEY_B]]]=Const[Inst[KEY_C]]", True, True)
    add("SetTableNC", "", "Stk[Inst[KEY_A]][Stk[Inst[KEY_B]]]=Inst[KEY_C]", False, False)
    add("SetTableNB", "", "Stk[Inst[KEY_A]][Inst[KEY_B]]=Stk[Inst[KEY_C]]", False, False)
    add("SetTableNBC", "", "Stk[Inst[KEY_A]][Inst[KEY_B]]=Inst[KEY_C]", False, False)
    add("NewTable", "", "Stk[Inst[KEY_A]]={}", False, False)
    add("NewTable", "BElse", "Stk[Inst[KEY_A]]={Unpack({},1,Inst[KEY_B])}", False, False)
    add("Self", "", "local A=Inst[KEY_A] local B=Stk[Inst[KEY_B]] Stk[A+1]=B Stk[A]=B[Stk[Inst[KEY_C]]]", False, False)
    add("Self", "C", "local A=Inst[KEY_A] local B=Stk[Inst[KEY_B]] Stk[A+1]=B Stk[A]=B[Const[Inst[KEY_C]]]", False, True)
    add("CopyTable", "", "local t = Stk[Inst[KEY_B]] for i,v in Next,Stk[Inst[KEY_A]] do t[#t+1] = v end", False, False)
    add("UnpackTable", "", "return Unpack(Stk[Inst[KEY_A]])", False, False)

    for k, op in (("Add", "+"), ("Sub", "-"), ("Mul", "*"), ("Div", "/"), ("Mod", "%"), ("Pow", "^")):
        sb, sc, cb, cc = "Stk[Inst[KEY_B]]", "Stk[Inst[KEY_C]]", "Const[Inst[KEY_B]]", "Const[Inst[KEY_C]]"
        add(k, "", f"Stk[Inst[KEY_A]]={sb}{op}{sc}", False, False)
        add(k, "B", f"Stk[Inst[KEY_A]]={cb}{op}{sc}", True, False)
        add(k, "C", f"Stk[Inst[KEY_A]]={sb}{op}{cc}", False, True)
        add(k, "BC", f"Stk[Inst[KEY_A]]={cb}{op}{cc}", True, True)

    add("Unm", "", "Stk[Inst[KEY_A]]=-Stk[Inst[KEY_B]]", False, False)
    add("Not", "", "Stk[Inst[KEY_A]]=(not Stk[Inst[KEY_B]])", False, False)
    add("Len", "", "Stk[Inst[KEY_A]]=#Stk[Inst[KEY_B]]", False, False)
    add("Concat", "Multi", "local B=Inst[KEY_B] local K=Stk[B] for Idx=B+1,Inst[KEY_C] do K=K..Stk[Idx] end Stk[Inst[KEY_A]]=K", False, False)
    add("Concat", "Single", "local B=Inst[KEY_B] Stk[Inst[KEY_A]] = Stk[B] .. Stk[B+1]", False, False)

    add("Jmp", "", "InstrPoint=Inst[KEY_B]", False, False)
    add("SetTop", "", "Top=Inst[KEY_A]", False, False)
    for var, op in (("", "=="), ("Ne", "~=")):
        sb, sc, cb, cc = "Stk[Inst[KEY_B]]", "Stk[Inst[KEY_C]]", "Const[Inst[KEY_B]]", "Const[Inst[KEY_C]]"
        add("Eq", var, f"if ({sb} {op} {sc}) then InstrPoint = InstrPoint + 1 end", False, False)
        add("Eq", var + "B", f"if ({cb} {op} {sc}) then InstrPoint = InstrPoint + 1 end", True, False)
        add("Eq", var + "C", f"if ({sb} {op} {cc}) then InstrPoint = InstrPoint + 1 end", False, True)
        add("Eq", var + "BC", f"if ({cb} {op} {cc}) then InstrPoint = InstrPoint + 1 end", True, True)

    for k, var, op in (("Lt", "", "<"), ("Le", "", "<="), ("Lt", "Gt", ">"), ("Le", "Ge", ">=")):
        sa, sc, ca, cc = "Stk[Inst[KEY_A]]", "Stk[Inst[KEY_C]]", "Const[Inst[KEY_A]]", "Const[Inst[KEY_C]]"
        add(k, var, f"if ({sa} {op} {sc}) then InstrPoint=InstrPoint+1 else InstrPoint=Inst[KEY_B] end", False, False)
        add(k, var + "B", f"if ({ca} {op} {sc}) then InstrPoint=InstrPoint+1 else InstrPoint=Inst[KEY_B] end", True, False)
        add(k, var + "C", f"if ({sa} {op} {cc}) then InstrPoint=InstrPoint+1 else InstrPoint=Inst[KEY_B] end", False, True)
        add(k, var + "BC", f"if ({ca} {op} {cc}) then InstrPoint=InstrPoint+1 else InstrPoint=Inst[KEY_B] end", True, True)

    add("Test", "", "if Stk[Inst[KEY_A]] then InstrPoint=InstrPoint+1 else InstrPoint=Inst[KEY_B] end", False, False)
    add("Test", "C", "if not Stk[Inst[KEY_A]] then InstrPoint=InstrPoint+1 else InstrPoint=Inst[KEY_B] end", False, False)
    add("TestSet", "", "local B=Stk[Inst[KEY_C]] if B then InstrPoint=InstrPoint+1 else Stk[Inst[KEY_A]]=B InstrPoint=Inst[KEY_B] end", False, False)
    add("TestSet", "C", "local B=Stk[Inst[KEY_C]] if not B then InstrPoint=InstrPoint+1 else Stk[Inst[KEY_A]]=B InstrPoint=Inst[KEY_B] end", False, False)

    rc = "local Edx = 0 for Idx = A, Inst[KEY_C] do Edx = Edx + 1 Stk[Idx] = Results[Edx] end"
    rt = "local Edx = 0 for Idx = A, Top do Edx = Edx + 1 Stk[Idx] = Results[Edx] end"
    add("Call", "", f"local A = Inst[KEY_A] local Results = {{ Stk[A](Unpack(Stk, A + 1, Inst[KEY_B])) }} {rc}", False, False)
    add("Call", "B2", f"local A = Inst[KEY_A] local Results = {{ Stk[A](Stk[A + 1]) }} {rc}", False, False)
    add("Call", "B0", f"local A = Inst[KEY_A] local Results = {{ Stk[A](Unpack(Stk, A + 1, Top)) }} {rc}", False, False)
    add("Call", "B1", "local A = Inst[KEY_A] local Results = { Stk[A]() } local Limit = Inst[KEY_C] local Edx = 0 for Idx = A, Limit do Edx = Edx + 1 Stk[Idx] = Results[Edx] end", False, False)
    add("Call", "C0", f"local A = Inst[KEY_A] local Results, Limit = _R(Stk[A](Unpack(Stk, A + 1, Inst[KEY_B]))) Top = Limit + A - 1 {rt}", False, False)
    add("Call", "C0B2", f"local A = Inst[KEY_A] local Results, Limit = _R(Stk[A](Stk[A + 1])) Top = Limit + A - 1 {rt}", False, False)
    add("Call", "C1", "local A = Inst[KEY_A] Stk[A](Unpack(Stk, A + 1, Inst[KEY_B]))", False, False)
    add("Call", "C1B2", "local A = Inst[KEY_A] Stk[A](Stk[A + 1])", False, False)
    add("Call", "B0C0", f"local A = Inst[KEY_A] local Results, Limit = _R(Stk[A](Unpack(Stk, A + 1, Top))) Top = Limit + A - 1 {rt}", False, False)
    add("Call", "B0C1", "local A = Inst[KEY_A] Stk[A](Unpack(Stk, A + 1, Top))", False, False)
    add("Call", "B1C0", f"local A = Inst[KEY_A] local Results, Limit = _R(Stk[A]()) Top = Limit + A - 1 {rt}", False, False)
    add("Call", "B1C1", "Stk[Inst[KEY_A]]()", False, False)
    add("Call", "C2", "local A = Inst[KEY_A] Stk[A] = Stk[A](Unpack(Stk, A + 1, Inst[KEY_B]))", False, False)
    add("Call", "C2B2", "local A = Inst[KEY_A] Stk[A] = Stk[A](Stk[A + 1])", False, False)
    add("Call", "B0C2", "local A = Inst[KEY_A] Stk[A] = Stk[A](Unpack(Stk, A + 1, Top))", False, False)
    add("Call", "B1C2", "local A = Inst[KEY_A] Stk[A] = Stk[A]()", False, False)

    add("TailCall", "", "local A = Inst[KEY_A] do return Stk[A](Unpack(Stk, A + 1, Inst[KEY_B])) end", False, False)
    add("TailCall", "B0", "local A = Inst[KEY_A] do return Stk[A](Unpack(Stk, A + 1, Top)) end", False, False)
    add("TailCall", "B1", "do return Stk[Inst[KEY_A]]() end", False, False)

    add("Return", "", "local A = Inst[KEY_A] do return Unpack(Stk, A, A + Inst[KEY_B]) end", False, False)
    add("Return", "B2", "do return Stk[Inst[KEY_A]] end", False, False)
    add("Return", "B3", "local A = Inst[KEY_A] do return Stk[A], Stk[A + 1] end", False, False)
    add("Return", "B0", "local A = Inst[KEY_A] do return Unpack(Stk, A, Top) end", False, False)
    add("Return", "B1", "do return end", False, False)

    add("ForLoop", "", "local A = Inst[KEY_A] local step = Stk[A + 2] local index = Stk[A] + step local limit = Stk[A + 1] local loops if step == Abs(step) then loops = index <= limit else loops = index >= limit end if loops then Stk[A] = index Stk[A + 3] = index InstrPoint = Inst[KEY_B] end", False, False)
    add("ForPrep", "", "local A=Inst[KEY_A] Stk[A]=(Stk[A] or 0)-(Stk[A+2] or 0) InstrPoint=Inst[KEY_B]", False, False)
    add("TForLoop", "", "local A = Inst[KEY_A] local C = Inst[KEY_C] local Offset = A + 2 local Result = { Stk[A](Stk[A + 1], Stk[Offset]) } for Idx = 1, C do Stk[Offset + Idx] = Result[Idx] end local R = Stk[A + 3] if R then Stk[Offset] = R else InstrPoint = InstrPoint + 1 end", False, False)

    add("SetList", "", "local A=Inst[KEY_A] local Offset=(Inst[KEY_C]-1)*50 local T=Stk[A] local B=Inst[KEY_B] for Idx=1,B do T[Offset+Idx]=Stk[A+Idx] end", False, False)
    add("SetList", "C1", "local A=Inst[KEY_A] local T=Stk[A] local B=Inst[KEY_B] for Idx=1,B do T[Idx]=Stk[A+Idx] end", False, False)
    add("SetList", "B0", "local A=Inst[KEY_A] local Offset=(Inst[KEY_C]-1)*50 local T=Stk[A] local X=Top-A for Idx=1,X do T[Offset+Idx]=Stk[A+Idx] end", False, False)
    add("SetList", "C0", "local A=Inst[KEY_A] InstrPoint=InstrPoint+1 local Offset=(Instr[InstrPoint][KEY_DATA]-1)*50 local T=Stk[A] local B=Inst[KEY_B] for Idx=1,B do T[Offset+Idx]=Stk[A+Idx] end", False, False)
    add("SetList", "B0C0", "local A=Inst[KEY_A] InstrPoint=InstrPoint+1 local Offset=(Instr[InstrPoint][KEY_DATA]-1)*50 local T=Stk[A] local X=Top-A for Idx=1,X do T[Offset+Idx]=Stk[A+Idx] end", False, False)
    add("SetList", "B0C1", "local A=Inst[KEY_A] local T=Stk[A] local X=Top-A for Idx=1,X do T[Idx]=Stk[A+Idx] end", False, False)

    add("Close", "", "local A=Inst[KEY_A] local Cls={} for Idx=1,#Lupvals do local List=Lupvals[Idx] for Idz=0,#List do local Upv=List[Idz] local NStk=Upv[1] local Pos=Upv[2] if NStk==Stk and Pos>=A then Cls[Pos]=NStk[Pos] Upv[1]=Cls end end end", False, False)
    add("Closure", "", "local NewProto=Proto[Inst[KEY_B]] local uvlist = {} local C = Inst[KEY_C] for i = 1, C, 1 do InstrPoint = InstrPoint + 1 local pseudo = Instr[InstrPoint] if pseudo[KEY_ENUM] == MOVEENUM then uvlist[i - 1] = { Stk, pseudo[KEY_B] } else uvlist[i - 1] = Upvalues[pseudo[KEY_B]] end Lupvals[(#Lupvals) + 1] = uvlist end Stk[Inst[KEY_A]] = Wrap(NewProto, uvlist)", False, False)
    add("Closure", "NU", "Stk[Inst[KEY_A]]=Wrap(Proto[Inst[KEY_B]],nil)", False, False)

    add("VarArg", "", "local A = Inst[KEY_A] local B = Inst[KEY_B] for Idx = A, B do Stk[Idx] = Vararg[Idx - A] end", False, False)
    add("VarArg", "B0", "local A = Inst[KEY_A] Top = A + Varargsz - 1 for Idx = A, Top do local VA = Vararg[Idx - A] Stk[Idx] = VA end", False, False)

    add("GetInstruction", "", "Stk[Inst[KEY_A]]=Instr[InstrPoint + Inst[KEY_B]]", False, False)
    add("SetFenv", "", "Env = Stk[Inst[KEY_A]]", False, False)
    add("CallSpec", "", "Stk[Inst[KEY_C]] = Stk[Inst[KEY_A]](Stk[Inst[KEY_B]])", False, False)
    add("FuncDecl", "", "local CurrentInst = Inst Stk[Inst[KEY_A]]=function() return CurrentInst[KEY_A] end", False, False)
    add("Replay", "", "if Inst[KEY_A] ~= 0 then InstrPoint = InstrPoint + Inst[KEY_B] Inst[KEY_B] = 0 end", False, False)
    add("ReplayJmp", "", "if Inst[KEY_A] == 0 then InstrPoint = InstrPoint + Inst[KEY_B] local instrPointer = Inst[InstrPoint + Inst[KEY_C]] instrPointer[KEY_A] = 1 Inst[KEY_A] = 1 end", False, False)
    add("ReverseConstB", "", "Const[Inst[KEY_B]] = -Const[Inst[KEY_B]]", False, False)
    add("ReverseConstC", "", "Const[Inst[KEY_C]] = -Const[Inst[KEY_C]]", False, False)
    add("ReverseStkB", "", "Stk[Inst[KEY_B]] = -Stk[Inst[KEY_B]]", False, False)
    add("ReverseStkC", "", "Stk[Inst[KEY_C]] = -Stk[Inst[KEY_C]]", False, False)

    add("NewStack", "", "Stk = {} for Idx = 0, PCount do if Idx < Params then Stk[Idx] = Args[Idx + 1] else break end end", False, False)
    add("PrepStackArgs", "", "for Idx = 0, PCount do if Idx >= Params then Vararg[Idx - Params] = Args[Idx + 1] else Stk[Idx] = Args[Idx + 1] end end", False, False)
    add("PrepArgs", "", "Args = {...}", False, False)
    add("PrepEnv", "", "Env = GetFEnv()", False, False)
    add("PrepPCount", "", "PCount = Select('#', ...) - 1", False, False)
    add("PrepTop", "", "Top = -1", False, False)
    add("PrepVarargSize", "", "Varargsz = PCount - Params + 1", False, False)

    return [Template(k, v, LA.parse_lua(src), bc, cc) for k, v, src, bc, cc in raw]


_TEMPLATES: list[Template] | None = None


def _get_templates() -> list[Template]:
    global _TEMPLATES
    if _TEMPLATES is None:
        _TEMPLATES = _build_templates()
    return _TEMPLATES


@dataclass
class HandlerInfo:
    kind: str
    enum_id: int
    variant: str = ""
    b_const: bool = False
    c_const: bool = False
    key_a: int = -1
    key_b: int = -1
    key_c: int = -1
    ambiguous: bool = False
    poly_fields: dict[int, tuple[int, int]] | None = None
    poly_real_enum: int = -1
    closure_move_enum: int = -1
    pushed_value: int = -1
    ir: tuple[LA.Stmt, ...] = ()


class _MatchState:
    def __init__(self, fixed_keys: dict[str, float] | None = None) -> None:
        self.new_roles: dict[str, str] = {}
        self.wildcards: dict[str, str] = {}
        self.nums: dict[str, float] = dict(fixed_keys) if fixed_keys else {}

    def key_distinct(self) -> bool:
        vals = [v for k, v in self.nums.items() if k.startswith("KEY_")]
        return len(vals) == len(set(vals))


class HandlerDb:
    def __init__(self, dispatch: DispatchInfo) -> None:
        self.key_enum = dispatch.enum_key
        self.lib_aliases = dispatch.lib_aliases
        self.roles: dict[str, str] = {}
        self.role_of: dict[str, str] = {}
        self.handlers: dict[int, HandlerInfo] = {}
        self.known_keys: dict[str, float] = {}
        self.key_a = -1
        self.key_b = -1
        self.key_c = -1
        self.bind_role("Inst", dispatch.inst_name)
        self.bind_role("Instr", dispatch.instr_name)
        self.bind_role("InstrPoint", dispatch.ip_name)
        for actual, helper in dispatch.lib_aliases.items():
            if helper == "BitXOR":
                self.bind_role("BitXOR", actual)

    def bind_role(self, role: str, actual: str) -> None:
        self.roles[role] = actual
        self.role_of[actual] = role

    def _bind_role_match(self, st: _MatchState, role: str, actual: str) -> bool:
        if role in self.roles:
            return self.roles[role] == actual
        if role in st.new_roles:
            return st.new_roles[role] == actual
        if actual in self.role_of or actual in st.new_roles.values():
            return False
        st.new_roles[role] = actual
        return True

    def _bind_wc(self, st: _MatchState, name: str, actual: str, *, allow_rebind: bool = False) -> bool:
        if allow_rebind or name not in st.wildcards:
            st.wildcards[name] = actual
            return True
        return st.wildcards[name] == actual

    def _match_expr(self, t: LA.Expr, b: LA.Expr, st: _MatchState) -> bool:
        if isinstance(t, LA.Name):
            nm = t.id
            if nm in ("NUMANY", "MOVEENUM") or nm.startswith("KEY_"):
                if not isinstance(b, LA.Num):
                    return False
                if nm in st.nums:
                    return st.nums[nm] == b.v
                st.nums[nm] = b.v
                return True
            if nm in _ROLE_NAMES:
                return isinstance(b, LA.Name) and self._bind_role_match(st, nm, b.id)
            return isinstance(b, LA.Name) and self._bind_wc(st, nm, b.id)
        if isinstance(t, LA.Num):
            return isinstance(b, LA.Num) and t.v == b.v
        if isinstance(t, LA.Str):
            return isinstance(b, LA.Str) and t.v == b.v
        if isinstance(t, LA.Bool):
            return isinstance(b, LA.Bool) and t.v == b.v
        if isinstance(t, LA.Nil):
            return isinstance(b, LA.Nil)
        if isinstance(t, LA.Varargs):
            return isinstance(b, LA.Varargs)
        if isinstance(t, LA.Index):
            return isinstance(b, LA.Index) and self._match_expr(t.target, b.target, st) and self._match_expr(t.key, b.key, st)
        if isinstance(t, LA.Call):
            return isinstance(b, LA.Call) and self._match_expr(t.func, b.func, st) and len(t.args) == len(b.args) and all(self._match_expr(x, y, st) for x, y in zip(t.args, b.args))
        if isinstance(t, LA.Bin):
            return isinstance(b, LA.Bin) and t.op == b.op and self._match_expr(t.l, b.l, st) and self._match_expr(t.r, b.r, st)
        if isinstance(t, LA.Un):
            return isinstance(b, LA.Un) and t.op == b.op and self._match_expr(t.x, b.x, st)
        if isinstance(t, LA.Table):
            return (
                isinstance(b, LA.Table)
                and len(t.items) == len(b.items)
                and len(t.keyed) == len(b.keyed)
                and all(self._match_expr(x, y, st) for x, y in zip(t.items, b.items))
                and all(self._match_expr(tk, bk, st) and self._match_expr(tv, bv, st) for (tk, tv), (bk, bv) in zip(t.keyed, b.keyed))
            )
        if isinstance(t, LA.Fn):
            return isinstance(b, LA.Fn) and len(t.params) == len(b.params) and self._match_list(t.body, b.body, st)
        return False

    def _match_stmt(self, t: LA.Stmt, b: LA.Stmt, st: _MatchState) -> bool:
        if isinstance(t, LA.Local) and isinstance(b, LA.Local):
            return len(t.names) == len(b.names) and len(t.values) == len(b.values) and all(self._match_expr(tv, bv, st) for tv, bv in zip(t.values, b.values)) and all(self._bind_wc(st, tn, bn, allow_rebind=True) for tn, bn in zip(t.names, b.names))
        if isinstance(t, LA.Assign) and isinstance(b, LA.Assign):
            return len(t.targets) == len(b.targets) and len(t.values) == len(b.values) and all(self._match_expr(tt, bt, st) for tt, bt in zip(t.targets, b.targets)) and all(self._match_expr(tv, bv, st) for tv, bv in zip(t.values, b.values))
        if isinstance(t, LA.ExprStmt) and isinstance(b, LA.ExprStmt):
            return self._match_expr(t.e, b.e, st)
        if isinstance(t, LA.If) and isinstance(b, LA.If):
            return (
                self._match_expr(t.cond, b.cond, st)
                and self._match_list(t.then, b.then, st)
                and len(t.elifs) == len(b.elifs)
                and all(self._match_expr(tc, bc, st) and self._match_list(tb, bb, st) for (tc, tb), (bc, bb) in zip(t.elifs, b.elifs))
                and ((t.els is None and b.els is None) or (t.els is not None and b.els is not None and self._match_list(t.els, b.els, st)))
            )
        if isinstance(t, LA.ForNum) and isinstance(b, LA.ForNum):
            if not (self._match_expr(t.init, b.init, st) and self._match_expr(t.final, b.final, st)):
                return False
            saved = dict(st.wildcards)
            self._bind_wc(st, t.var, b.var, allow_rebind=True)
            ok = self._match_list(t.body, b.body, st)
            st.wildcards = saved
            return ok
        if isinstance(t, LA.ForGen) and isinstance(b, LA.ForGen):
            if len(t.vars) != len(b.vars) or len(t.exprs) != len(b.exprs) or not all(self._match_expr(te, be, st) for te, be in zip(t.exprs, b.exprs)):
                return False
            saved = dict(st.wildcards)
            for tv, bv in zip(t.vars, b.vars):
                self._bind_wc(st, tv, bv, allow_rebind=True)
            ok = self._match_list(t.body, b.body, st)
            st.wildcards = saved
            return ok
        if isinstance(t, LA.While) and isinstance(b, LA.While):
            return self._match_expr(t.cond, b.cond, st) and self._match_list(t.body, b.body, st)
        if isinstance(t, LA.Do) and isinstance(b, LA.Do):
            return self._match_list(t.body, b.body, st)
        if isinstance(t, LA.Return) and isinstance(b, LA.Return):
            return len(t.exprs) == len(b.exprs) and all(self._match_expr(te, be, st) for te, be in zip(t.exprs, b.exprs))
        if isinstance(t, LA.Break) and isinstance(b, LA.Break):
            return True
        return False

    def _match_list(self, t: tuple[LA.Stmt, ...], b: tuple[LA.Stmt, ...], st: _MatchState) -> bool:
        return len(t) == len(b) and all(self._match_stmt(ts, bs, st) for ts, bs in zip(t, b))

    def _try_poly(self, enum_id: int, body: tuple[LA.Stmt, ...]) -> HandlerInfo | None:
        if len(body) != 2:
            return None
        a0, a1 = body
        if not (isinstance(a0, LA.Assign) and len(a0.targets) == 1 and len(a0.values) == 1):
            return None
        if not (isinstance(a1, LA.Assign) and len(a1.targets) == 1 and len(a1.values) == 1):
            return None
        instr, ip, inst = self.roles["Instr"], self.roles["InstrPoint"], self.roles["Inst"]
        if a0.targets[0] != LA.Index(LA.Name(instr), LA.Name(ip)):
            return None
        if a1.targets[0] != LA.Name(ip) or a1.values[0] != LA.Bin("-", LA.Name(ip), LA.Num(1.0)):
            return None
        tbl = a0.values[0]
        if not (isinstance(tbl, LA.Table) and not tbl.items):
            return None
        fields: dict[int, tuple[int, int]] = {}
        real_enum = -1
        for k, v in tbl.keyed:
            if not isinstance(k, LA.Num):
                return None
            kid = int(k.v)
            if isinstance(v, LA.Num):
                if kid != self.key_enum:
                    return None
                real_enum = int(v.v)
            elif isinstance(v, LA.Index) and v.target == LA.Name(inst) and isinstance(v.key, LA.Num) and int(v.key.v) == kid:
                fields[kid] = (0, 0)
            elif isinstance(v, LA.Bin) and v.op in ("+", "-") and isinstance(v.l, LA.Index) and v.l.target == LA.Name(inst) and isinstance(v.l.key, LA.Num) and int(v.l.key.v) == kid and isinstance(v.r, LA.Num):
                fields[kid] = (1 if v.op == "+" else -1, int(v.r.v))
            else:
                return None
        if real_enum < 0:
            return None
        return HandlerInfo("Polymorphic", enum_id, poly_fields=fields, poly_real_enum=real_enum, ir=body)

    def _try_push(self, enum_id: int, body: tuple[LA.Stmt, ...]) -> HandlerInfo | None:
        if len(body) != 1 or not isinstance(body[0], LA.Assign):
            return None
        a0 = body[0]
        if len(a0.targets) != 1 or len(a0.values) != 1:
            return None
        tgt = a0.targets[0]
        if not (isinstance(tgt, LA.Index) and isinstance(tgt.target, LA.Name) and isinstance(tgt.key, LA.Index) and isinstance(tgt.key.target, LA.Name) and tgt.key.target.id == self.roles["Inst"] and isinstance(tgt.key.key, LA.Num)):
            return None
        val = a0.values[0]
        if not isinstance(val, (LA.Num, LA.Name)):
            return None
        if "Stk" in self.roles:
            if tgt.target.id != self.roles["Stk"]:
                return None
        else:
            self.bind_role("Stk", tgt.target.id)
        key_lit = int(tgt.key.key.v)
        if isinstance(val, LA.Num):
            return HandlerInfo("Unknown", enum_id, variant="pushnum", key_a=key_lit, pushed_value=int(val.v), ir=body)
        role = self.role_of.get(val.id)
        rmap = {
            "Stk": "PushStack", "Const": "PushConsts", "Instr": "PushInsts",
            "InstrPoint": "PushPC", "Env": "GetFEnv", "Cache": "PushCache",
            "PersistentStacks": "PushStackPersistent", "ConstantsCache": "PushConstCache",
            "BitXOR": "PushXor",
        }
        kind = rmap.get(role or "")
        if kind is None and val.id in ("Cache", "PersistentStacks", "ConstantsCache"):
            kind = rmap[val.id]
        if kind is None:
            return HandlerInfo("PushCache", enum_id, variant=f"unresolved:{val.id}", key_a=key_lit, ambiguous=True, ir=body)
        return HandlerInfo(kind, enum_id, key_a=key_lit, ir=body)

    def _try_assign(self, enum_id: int, body: tuple[LA.Stmt, ...]) -> HandlerInfo | None:
        if len(body) != 1 or not isinstance(body[0], LA.Assign):
            return None
        a0 = body[0]
        if len(a0.targets) != 1 or len(a0.values) != 1 or not isinstance(a0.targets[0], LA.Name):
            return None
        role = self.role_of.get(a0.targets[0].id)
        if role is None:
            return None
        val = a0.values[0]
        if isinstance(val, LA.Table) and not val.items and not val.keyed:
            k = {"Stk": "PrepStack", "Lupvals": "PrepLUpvals", "Vararg": "PrepVararg"}.get(role)
            return HandlerInfo(k, enum_id, ir=body) if k else None
        if isinstance(val, LA.Index) and isinstance(val.target, LA.Name) and isinstance(val.key, LA.Num):
            k = {"Const": "PrepConsts", "Proto": "PrepProtos", "Params": "PrepParams"}.get(role)
            if not k:
                return None
            if "Chunk" not in self.roles:
                self.bind_role("Chunk", val.target.id)
            elif self.roles["Chunk"] != val.target.id:
                return None
            return HandlerInfo(k, enum_id, ir=body)
        return None

    def _try_bitwise(self, enum_id: int, body: tuple[LA.Stmt, ...]) -> HandlerInfo | None:
        if len(body) != 1 or not isinstance(body[0], LA.Assign):
            return None
        a0 = body[0]
        if len(a0.targets) != 1 or len(a0.values) != 1:
            return None
        tgt = a0.targets[0]
        if not (isinstance(tgt, LA.Index) and isinstance(tgt.target, LA.Name) and isinstance(tgt.key, LA.Index) and isinstance(tgt.key.target, LA.Name) and tgt.key.target.id == self.roles["Inst"] and isinstance(tgt.key.key, LA.Num)):
            return None
        if "Stk" in self.roles and tgt.target.id != self.roles["Stk"]:
            return None
        call = a0.values[0]
        if not (isinstance(call, LA.Call) and isinstance(call.func, LA.Name) and 1 <= len(call.args) <= 2):
            return None
        helper = self.lib_aliases.get(call.func.id)
        hmap = {"BitBAND": "BAnd", "BitBOR": "BOr", "BitXOR": "BXor", "BitLSHIFT": "BLShift", "BitRSHIFT": "BRShift"}
        if helper in hmap:
            kind, amb = hmap[helper], False
        elif len(call.args) == 1:
            kind, amb = "BNot", False
        else:
            kind, amb = "IntDiv", True

        c_actual = self.roles.get("Const")
        def is_c(ex: LA.Expr) -> bool:
            return isinstance(ex, LA.Index) and isinstance(ex.target, LA.Name) and c_actual is not None and ex.target.id == c_actual
        def arg_key(ex: LA.Expr) -> int:
            if isinstance(ex, LA.Index) and isinstance(ex.key, LA.Index) and isinstance(ex.key.key, LA.Num):
                return int(ex.key.key.v)
            return -1

        bc = len(call.args) > 1 and is_c(call.args[0])
        cc = len(call.args) > 1 and is_c(call.args[1])
        return HandlerInfo(
            kind, enum_id,
            variant="" if len(call.args) == 1 else (("B" if bc else "") + ("C" if cc else "")),
            key_a=int(tgt.key.key.v),
            key_b=arg_key(call.args[0]),
            key_c=arg_key(call.args[1]) if len(call.args) > 1 else -1,
            b_const=bc, c_const=cc, ambiguous=amb, ir=body,
        )

    def _try_classify(self, enum_id: int, body: tuple[LA.Stmt, ...]) -> HandlerInfo | None:
        if not body:
            return HandlerInfo("Nop", enum_id, variant="empty", ambiguous=True)
        poly = self._try_poly(enum_id, body)
        if poly is not None:
            return poly
        best_tpl = None
        best_st = None
        best_score = 10**9
        best_cnt = 0
        for tpl in _get_templates():
            st = _MatchState(self.known_keys)
            if not self._match_list(tpl.body, body, st) or not st.key_distinct():
                continue
            sc = len(st.new_roles)
            if sc < best_score:
                best_score = sc
                best_cnt = 1
                best_tpl = tpl
                best_st = st
            elif sc == best_score:
                best_cnt += 1
        if best_tpl is not None and best_cnt == 1 and best_st is not None:
            for role, actual in best_st.new_roles.items():
                self.bind_role(role, actual)
            ka = int(best_st.nums["KEY_A"]) if "KEY_A" in best_st.nums else -1
            kb = int(best_st.nums["KEY_B"]) if "KEY_B" in best_st.nums else -1
            kc = int(best_st.nums["KEY_C"]) if "KEY_C" in best_st.nums else -1
            return HandlerInfo(
                kind=best_tpl.kind,
                enum_id=enum_id,
                variant=best_tpl.variant,
                b_const=best_tpl.b_const,
                c_const=best_tpl.c_const,
                key_a=ka,
                key_b=kb,
                key_c=kc,
                closure_move_enum=int(best_st.nums.get("MOVEENUM", -1)) if best_tpl.kind == "Closure" and not best_tpl.variant else -1,
                ir=body,
            )
        return self._try_push(enum_id, body) or self._try_assign(enum_id, body) or self._try_bitwise(enum_id, body)

    def _update_known_keys(self) -> None:
        for attr, kname in (("key_a", "KEY_A"), ("key_b", "KEY_B"), ("key_c", "KEY_C")):
            if kname in self.known_keys:
                continue
            vals = [getattr(h, attr) for h in self.handlers.values() if getattr(h, attr) >= 0]
            if vals:
                best = max(set(vals), key=vals.count)
                if vals.count(best) >= 2:
                    self.known_keys[kname] = float(best)

    def classify_all(self, dispatch: DispatchInfo) -> None:
        remaining = sorted(dispatch.leaves.keys())
        progressed = True
        while progressed and remaining:
            progressed = False
            next_rem: list[int] = []
            for eid in remaining:
                info = self._try_classify(eid, dispatch.leaves[eid])
                if info is not None:
                    self.handlers[eid] = info
                    progressed = True
                else:
                    next_rem.append(eid)
            self._update_known_keys()
            remaining = next_rem
        for eid in remaining:
            self.handlers[eid] = HandlerInfo("Unknown", eid, ir=dispatch.leaves[eid])
        self._finalize()

    def _finalize(self) -> None:
        def mode(vals: list[int]) -> int:
            pos = [v for v in vals if v >= 0]
            if not pos:
                return -1
            return max(set(pos), key=pos.count)

        self.key_a = mode([h.key_a for h in self.handlers.values()])
        self.key_b = mode([h.key_b for h in self.handlers.values()])
        self.key_c = mode([h.key_c for h in self.handlers.values()])

        c_actual = self.roles.get("Const")
        if c_actual:
            for h in self.handlers.values():
                if h.kind in ("BAnd", "BOr", "BXor", "BLShift", "BRShift", "IntDiv", "BNot") and len(h.ir) == 1 and isinstance(h.ir[0], LA.Assign) and isinstance(h.ir[0].values[0], LA.Call):
                    args = h.ir[0].values[0].args
                    if len(args) > 1:
                        h.b_const = isinstance(args[0], LA.Index) and isinstance(args[0].target, LA.Name) and args[0].target.id == c_actual
                        h.c_const = isinstance(args[1], LA.Index) and isinstance(args[1].target, LA.Name) and args[1].target.id == c_actual
                        h.variant = ("B" if h.b_const else "") + ("C" if h.c_const else "")

        for h in self.handlers.values():
            if h.variant == "pushnum":
                if h.pushed_value == self.key_a:
                    h.kind = "PushAKey"
                elif h.pushed_value == self.key_b:
                    h.kind = "PushBKey"
                elif h.pushed_value == self.key_c:
                    h.kind = "PushCKey"
                elif h.pushed_value == self.key_enum:
                    h.kind = "PushEnumKey"
                else:
                    h.kind = "Unknown"
                h.variant = ""


# =============================================================================
# Layer 5: Lifter & String Recovery
# =============================================================================

_PREP_KINDS = frozenset({
    "PrepArgs", "PrepConsts", "PrepEnv", "PrepLUpvals", "PrepParams",
    "PrepPCount", "PrepProtos", "PrepStack", "PrepStackArgs", "PrepTop",
    "PrepVararg", "PrepVarargSize", "NewStack",
})
_KNOWN_GLOBALS = frozenset({"math", "string", "table", "coroutine", "debug", "os", "task", "buffer", "bit", "bit32"})


def _role_val(ins: BlobInstr, h: HandlerInfo, db: HandlerDb, role: str) -> int:
    key = h.key_a if role == "A" else (h.key_b if role == "B" else (h.key_c if role == "C" else -1))
    if key < 0:
        return -1
    if ins.fields is not None:
        return ins.fields.get(key, -1)
    if key == db.key_a:
        return ins.a
    if key == db.key_b:
        return ins.b
    if key == db.key_c:
        return ins.c
    return -1


def _set_field(ins: BlobInstr, db: HandlerDb, key: int, value: int) -> None:
    if ins.fields is not None:
        ins.fields[key] = value
    elif key == db.key_a:
        ins.a = value
    elif key == db.key_b:
        ins.b = value
    elif key == db.key_c:
        ins.c = value


def plausibility_score(proto: BlobProto, db: HandlerDb) -> int:
    score = 0
    cnt = len(proto.instructions)
    for ins in proto.instructions:
        if ins.is_data or ins.enum not in db.handlers:
            continue
        h = db.handlers[ins.enum]
        if h.kind in ("Jmp", "ForLoop", "ForPrep", "Lt", "Le", "Test", "TestSet"):
            t = _role_val(ins, h, db, "B")
            score += 3 if 0 <= t < cnt else -3
        elif h.kind in ("LoadK", "GetGlobal", "SetGlobal", "LoadN"):
            b = _role_val(ins, h, db, "B")
            score += 3 if 1 <= b <= len(proto.constants) else -3
        elif h.kind in ("Call", "TailCall", "Return"):
            a = _role_val(ins, h, db, "A")
            score += 1 if 0 <= a < 260 else -3
        elif h.kind == "Closure":
            b = _role_val(ins, h, db, "B")
            score += 3 if 0 <= b < len(proto.children) else -3
    for ch in proto.children:
        score += plausibility_score(ch, db)
    return score


@dataclass
class _Node:
    old_pc: int
    op: int
    a: int = 0
    b: int = 0
    c: int = 0
    bx: int = -1
    jump_target: int = -1
    skip_target: int = -1
    flow: int = -1
    transparent: bool = False
    flippable: bool = False
    no_flow: bool = False
    is_nop: bool = False
    emitted: bool = False
    pinned: bool = False
    pair: _Node | None = None
    pseudos: list[_Node] = field(default_factory=list)


def _variant_lit(variant: str, role: str) -> int:
    idx = variant.find(role)
    if idx >= 0 and idx + 1 < len(variant) and variant[idx + 1].isdigit():
        return int(variant[idx + 1])
    return 0


def _lift_proto(proto: BlobProto, db: HandlerDb, is_main: bool, path: str, report: list[str]) -> LuaProto:
    ins = proto.instructions
    n = len(ins)
    infos: list[HandlerInfo] = []
    deleted = [False] * n
    redirect: dict[int, int] = {}

    for i in range(n):
        h = db.handlers.get(ins[i].enum, HandlerInfo("Unknown", ins[i].enum))
        if h.kind == "Polymorphic" and h.poly_real_enum in db.handlers:
            if h.poly_fields:
                for key, (sign, off) in h.poly_fields.items():
                    if sign == 0:
                        continue
                    if ins[i].fields is not None:
                        ins[i].fields[key] = ins[i].fields.get(key, 0) + sign * off
                    elif key == db.key_a:
                        ins[i].a += sign * off
                    elif key == db.key_b:
                        ins[i].b += sign * off
                    elif key == db.key_c:
                        ins[i].c += sign * off
            ins[i].enum = h.poly_real_enum
            h = db.handlers[h.poly_real_enum]
        infos.append(h)

    # GetInstruction fixup patterns
    for i in range(n):
        if deleted[i] or ins[i].is_data or infos[i].kind != "GetInstruction":
            continue
        span = _role_val(ins[i], infos[i], db, "B")
        target = i + span
        if span not in (4, 6) or target >= n or deleted[target]:
            continue
        def kind_at(pc: int) -> str:
            return infos[pc].kind if pc < n and not deleted[pc] else "Unknown"
        repaired = False
        if span == 4:
            stc = _role_val(ins[i + 2], infos[i + 2], db, "C")
            k1 = kind_at(i + 1)
            if k1 == "PushEnumKey":
                ins[target].enum = stc
                repaired = True
            elif k1 == "PushAKey":
                _set_field(ins[target], db, db.key_a, stc)
                repaired = True
            elif k1 == "PushBKey":
                _set_field(ins[target], db, db.key_b, stc)
                repaired = True
        elif kind_at(i + 1) == "PushAKey" and kind_at(i + 2) == "PushBKey":
            _set_field(ins[target], db, db.key_a, _role_val(ins[i + 3], infos[i + 3], db, "C"))
            _set_field(ins[target], db, db.key_b, _role_val(ins[i + 4], infos[i + 4], db, "C"))
            repaired = True
        elif kind_at(i + 1) == "PushCKey" and kind_at(i + 3) == "PushEnumKey":
            _set_field(ins[target], db, db.key_c, _role_val(ins[i + 2], infos[i + 2], db, "C"))
            ins[target].enum = _role_val(ins[i + 4], infos[i + 4], db, "C")
            repaired = True
        if repaired:
            for j in range(i, target):
                deleted[j] = True
            redirect[i] = target
            infos[target] = db.handlers.get(ins[target].enum, HandlerInfo("Unknown", ins[target].enum))

    # Fake-global recovery (anti-tamper prologue scan)
    env_map: dict[str, str] = {}
    reg_state: dict[int, tuple[str, str]] = {}
    for i in range(n):
        if deleted[i] or ins[i].is_data:
            continue
        h = infos[i]
        if h.kind == "PrepStackArgs":
            break
        a = _role_val(ins[i], h, db, "A")
        if h.kind == "LoadK":
            ci = _role_val(ins[i], h, db, "B") - 1
            if a >= 0 and 0 <= ci < len(proto.constants) and proto.constants[ci].kind == CK_STR and not proto.constants[ci].tampered:
                reg_state[a] = ("str", str(proto.constants[ci].data))
        elif h.kind == "GetGlobal":
            ci = _role_val(ins[i], h, db, "B") - 1
            if a >= 0 and 0 <= ci < len(proto.constants) and proto.constants[ci].kind == CK_STR and not proto.constants[ci].tampered:
                reg_state[a] = ("global", str(proto.constants[ci].data))
        elif h.kind == "SetTable":
            b = _role_val(ins[i], h, db, "B")
            c = _role_val(ins[i], h, db, "C")
            ks, vs = reg_state.get(b), reg_state.get(c)
            if ks and vs and ks[0] == "str" and vs[0] == "global" and vs[1] in _KNOWN_GLOBALS and 2 <= len(ks[1]) <= 12 and all("A" <= ch <= "Z" or "0" <= ch <= "9" for ch in ks[1]):
                env_map[ks[1]] = vs[1]
        elif a >= 0:
            reg_state.pop(a, None)

    # Prologue strip
    strip_end = -1
    for i in range(n - 1):
        if deleted[i] or ins[i].is_data:
            continue
        if infos[i].kind == "LoadNilSingle" and _role_val(ins[i], infos[i], db, "A") == 0 and not deleted[i + 1] and infos[i + 1].kind == "PrepStackArgs":
            strip_end = i + 1
            break
    if strip_end < 0:
        for i in range(n - 1):
            if deleted[i] or ins[i].is_data:
                continue
            if infos[i].kind == "LoadNil" and _role_val(ins[i], infos[i], db, "A") == 0 and not deleted[i + 1] and infos[i + 1].kind == "PrepStackArgs":
                strip_end = i + 1
                break
    if strip_end < 0:
        j = 0
        while j < n and (deleted[j] or ins[j].is_data or infos[j].kind in _PREP_KINDS):
            j += 1
        strip_end = j - 1
    for i in range(0, min(strip_end + 1, n)):
        deleted[i] = True

    ck_map = {CK_NIL: "nil", CK_BOOL: "bool", CK_NUM: "number", CK_STR: "string"}
    lifted = LuaProto(
        param_count=proto.param_count,
        constants=[LuaConst(ck_map[c.kind], c.data, c.tampered) for c in proto.constants],
    )
    nodes: list[_Node | None] = [None] * n
    child_nups: dict[int, int] = {}
    fused: set[int] = set()
    unliftable = 0

    def add_num_const(v: float) -> int:
        lifted.constants.append(LuaConst("number", float(v)))
        return len(lifted.constants) - 1

    def rk(val: int, is_c: bool) -> int:
        return (val + 255) if is_c else val

    def consume_jmp(idx: int) -> int:
        j = idx + 1
        if j >= n or deleted[j] or ins[j].is_data:
            return -1
        jh = infos[j]
        if jh.kind == "Jmp" or (jh.kind == "ForPrep" and _role_val(ins[j], jh, db, "A") < 0):
            deleted[j] = True
            return _role_val(ins[j], jh, db, "B")
        return -1

    def decode_node(i: int) -> _Node:
        nonlocal unliftable
        h = infos[i]
        k = h.kind
        a = _role_val(ins[i], h, db, "A")
        b = _role_val(ins[i], h, db, "B")
        c = _role_val(ins[i], h, db, "C")

        if k == "Move":
            return _Node(i, OP_MOVE, a, b, 0)
        if k == "LoadK":
            return _Node(i, OP_LOADK, a, bx=b - 1)
        if k == "LoadN":
            return _Node(i, OP_LOADK, a, bx=add_num_const(b - 1))
        if k == "LoadBool":
            return _Node(i, OP_LOADBOOL, a, b, 0)
        if k == "LoadBoolSkip":
            nd = _Node(i, OP_LOADBOOL, a, b, 1, flow=i + 2)
            if i + 1 < n and not deleted[i + 1] and not ins[i + 1].is_data:
                pair = decode_node(i + 1)
                if pair.jump_target < 0 and pair.skip_target < 0 and not pair.no_flow and not pair.is_nop and not pair.pseudos:
                    nd.pair = pair
                    deleted[i + 1] = True
                    fused.add(i + 1)
            return nd
        if k == "LoadNil":
            return _Node(i, OP_LOADNIL, a, b, 0)
        if k == "LoadNilSingle":
            return _Node(i, OP_LOADNIL, a, a, 0)
        if k == "GetUpval":
            return _Node(i, OP_GETUPVAL, a, b, 0)
        if k == "SetUpval":
            return _Node(i, OP_SETUPVAL, a, b, 0)
        if k in ("GetGlobal", "SetGlobal"):
            idx0 = b - 1
            if 0 <= idx0 < len(lifted.constants) and lifted.constants[idx0].kind == "string" and not lifted.constants[idx0].tampered:
                nm = str(lifted.constants[idx0].value)
                if nm in env_map:
                    lifted.constants[idx0] = LuaConst("string", env_map[nm])
                return _Node(i, OP_GETGLOBAL if k == "GetGlobal" else OP_SETGLOBAL, a, bx=idx0)
            unliftable += 1
            return _Node(i, OP_JMP, flow=i + 1, is_nop=True)
        if k == "GetTable":
            return _Node(i, OP_GETTABLE, a, b, rk(c, h.c_const))
        if k == "GetTableN":
            return _Node(i, OP_GETTABLE, a, b, add_num_const(c) | 256)
        if k == "SetTable":
            return _Node(i, OP_SETTABLE, a, rk(b, h.b_const), rk(c, h.c_const))
        if k == "NewTable":
            return _Node(i, OP_NEWTABLE, a, 0, 0)
        if k == "Self":
            return _Node(i, OP_SELF, a, b, rk(c, h.c_const))
        if k in ("Add", "Sub", "Mul", "Div", "Mod", "Pow"):
            c_c = h.c_const
            if k == "Mod" and h.b_const and h.c_const and (c == 0 or c - 1 >= len(lifted.constants) or lifted.constants[c - 1].kind != "number"):
                c_c = False
            omap = {"Add": OP_ADD, "Sub": OP_SUB, "Mul": OP_MUL, "Div": OP_DIV, "Mod": OP_MOD, "Pow": OP_POW}
            return _Node(i, omap[k], a, rk(b, h.b_const), rk(c, c_c))
        if k == "Unm":
            return _Node(i, OP_UNM, a, b, 0)
        if k == "Not":
            return _Node(i, OP_NOT, a, b, 0)
        if k == "Len":
            return _Node(i, OP_LEN, a, b, 0)
        if k == "Concat":
            return _Node(i, OP_CONCAT, a, b, c if h.key_c >= 0 else b + 1)
        if k == "Jmp":
            return _Node(i, OP_JMP, jump_target=b, transparent=True)
        if k == "ForPrep" and a < 0:
            return _Node(i, OP_JMP, jump_target=b, transparent=True)
        if k == "ForPrep":
            return _Node(i, OP_FORPREP, a, jump_target=b, flow=i + 1)
        if k == "ForLoop":
            return _Node(i, OP_FORLOOP, a, jump_target=b, flow=i + 1)
        if k in ("Lt", "Le"):
            is_g = h.variant.startswith("G")
            op = OP_LT if (k == "Lt") != is_g else OP_LE
            return _Node(i, op, 1 if is_g else 0, rk(a, h.b_const), rk(c, h.c_const), jump_target=b, skip_target=i + 2, flippable=True)
        if k == "Eq":
            jt = consume_jmp(i)
            return _Node(i, OP_EQ, 1 if h.variant.startswith("Ne") else 0, rk(b, h.b_const), rk(c, h.c_const), jump_target=jt, skip_target=i + 2, flippable=True)
        if k == "Test":
            return _Node(i, OP_TEST, a, 0, 1 if h.variant == "C" else 0, jump_target=b, skip_target=i + 2, flippable=True)
        if k == "TestSet":
            return _Node(i, OP_TESTSET, a, c, 1 if h.variant == "C" else 0, jump_target=b, skip_target=i + 2, flippable=True)
        if k == "TForLoop":
            jt = consume_jmp(i)
            return _Node(i, OP_TFORLOOP, a, 0, c, jump_target=jt, skip_target=i + 2, flippable=False)
        if k == "Call":
            bb = (b - a + 1) if h.key_b >= 0 else _variant_lit(h.variant, "B")
            cc = (c - a + 2) if h.key_c >= 0 else _variant_lit(h.variant, "C")
            return _Node(i, OP_CALL, a, bb, cc)
        if k == "TailCall":
            bb = (b - a + 1) if h.key_b >= 0 else _variant_lit(h.variant, "B")
            nd = _Node(i, OP_TAILCALL, a, bb, 0, no_flow=True)
            nd.pair = _Node(-1, OP_RETURN, a, 0, 0, no_flow=True)
            return nd
        if k == "Return":
            aa = a if h.key_a >= 0 else 0
            bb = (b + 2) if h.key_b >= 0 else _variant_lit(h.variant, "B")
            return _Node(i, OP_RETURN, aa, bb, 0, no_flow=True)
        if k == "SetList":
            if "C0" in h.variant:
                unliftable += 1
                return _Node(i, OP_JMP, flow=i + 1, is_nop=True)
            bb = b if h.key_b >= 0 else _variant_lit(h.variant, "B")
            cc = c if h.key_c >= 0 else _variant_lit(h.variant, "C")
            return _Node(i, OP_SETLIST, a, bb, cc)
        if k == "Close":
            return _Node(i, OP_CLOSE, a, 0, 0)
        if k == "Closure":
            nups = 0 if h.variant == "NU" else c
            child_nups[b] = max(child_nups.get(b, 0), nups)
            nd = _Node(i, OP_CLOSURE, a, bx=b)
            for off in range(1, nups + 1):
                if i + off >= n or deleted[i + off]:
                    break
                ph = infos[i + off]
                pb = _role_val(ins[i + off], ph, db, "B")
                if ph.kind == "Move":
                    nd.pseudos.append(_Node(i + off, OP_MOVE, 0, pb))
                elif ph.kind == "GetUpval":
                    nd.pseudos.append(_Node(i + off, OP_GETUPVAL, 0, pb))
                deleted[i + off] = True
                fused.add(i + off)
            nd.flow = i + 1 + nups
            return nd
        if k == "VarArg":
            bb = (b - a + 2) if h.key_b >= 0 else _variant_lit(h.variant, "B")
            return _Node(i, OP_VARARG, a, bb, 0)
        if k == "Nop":
            return _Node(i, OP_JMP, flow=i + 1, is_nop=True)
        if k == "PushCache":
            return _Node(i, OP_NEWTABLE, a, 0, 0)
        unliftable += 1
        report.append(f"{path} pc {i}: unliftable {k}/{h.variant}; substituted NOP")
        return _Node(i, OP_JMP, flow=i + 1, is_nop=True)

    for i in range(strip_end + 1, n):
        if not deleted[i] and not ins[i].is_data:
            nodes[i] = decode_node(i)
    lifted.unliftable_count = unliftable

    def map_flow(pc: int) -> int:
        for j in range(max(0, pc), n):
            if not deleted[j] and nodes[j] is not None:
                return j
        return -1

    def map_target(pc: int) -> int:
        guard = 0
        while pc < n and pc in redirect and guard < 8:
            pc = redirect[pc]
            guard += 1
        if 0 <= pc < n and nodes[pc] is not None:
            return pc
        if pc in fused:
            return pc
        return map_flow(pc)

    for nd in nodes:
        if nd is None:
            continue
        if nd.jump_target >= 0:
            nd.jump_target = map_target(nd.jump_target)
        if nd.skip_target >= 0:
            nd.skip_target = map_flow(nd.skip_target)
        if nd.flow >= 0:
            nd.flow = map_flow(nd.flow)
        elif not nd.no_flow and nd.jump_target < 0 and nd.skip_target < 0 and not nd.pseudos and not nd.is_nop:
            nd.flow = map_flow(nd.old_pc + 1)
        if nd.is_nop and nd.flow >= 0:
            nd.flow = map_flow(nd.flow)
        if nd.pair is not None:
            nd.pair.flow = nd.flow

    entry = map_flow(strip_end + 1)
    if entry < 0:
        lifted.code.append(LuaInstr(OP_RETURN, 0, 1, 0))
    else:
        _linearize(nodes, entry, lifted, report)
        if not lifted.code or not (lifted.code[-1].op == OP_RETURN and lifted.code[-1].b == 1):
            lifted.code.append(LuaInstr(OP_RETURN, 0, 1, 0))

    # Children pruning & remap
    ref_order: list[int] = []
    ref_seen: set[int] = set()
    for ci in lifted.code:
        if ci.op == OP_CLOSURE and ci.bx >= 0 and ci.bx not in ref_seen:
            ref_seen.add(ci.bx)
            ref_order.append(ci.bx)
    remap = {old: idx for idx, old in enumerate(ref_order)}
    for ci in lifted.code:
        if ci.op == OP_CLOSURE and ci.bx >= 0:
            ci.bx = remap[ci.bx]
    for old_idx in ref_order:
        if 0 <= old_idx < len(proto.children):
            ch = _lift_proto(proto.children[old_idx], db, False, f"{path}/{old_idx}", report)
            ch.num_upvalues = child_nups.get(old_idx, 0)
            lifted.children.append(ch)

    _finalize_header(lifted, is_main)
    return lifted


def _linearize(nodes: list[_Node | None], entry: int, lifted: LuaProto, report: list[str]) -> None:
    n = len(nodes)

    def raw_succ(nd: _Node):
        if nd.skip_target >= 0:
            yield nd.jump_target
            yield nd.skip_target
            return
        if nd.jump_target >= 0:
            yield nd.jump_target
        if not nd.no_flow and nd.flow >= 0:
            yield nd.flow

    def thread(pc: int) -> int:
        seen: set[int] = set()
        while 0 <= pc < n:
            nd = nodes[pc]
            if nd is None or (not nd.transparent and not nd.is_nop):
                return pc
            nxt = nd.flow if nd.is_nop else nd.jump_target
            if nxt < 0:
                return pc
            if nxt in seen:
                cy = nodes[nxt]
                if cy is not None:
                    cy.pinned = True
                    cy.transparent = False
                return nxt
            seen.add(nxt)
            pc = nxt
        return pc

    for nd in nodes:
        if nd is None:
            continue
        if nd.jump_target >= 0:
            nd.jump_target = thread(nd.jump_target)
        if nd.skip_target >= 0:
            nd.skip_target = thread(nd.skip_target)
        if nd.flow >= 0:
            nd.flow = thread(nd.flow)

    reachable = [False] * n
    stack: list[int] = []
    def seed(pc: int) -> None:
        if 0 <= pc < n and not reachable[pc]:
            reachable[pc] = True
            stack.append(pc)
    seed(thread(entry))
    while stack:
        nd = nodes[stack.pop()]
        if nd is not None:
            for s in raw_succ(nd):
                seed(s)
    for nd in nodes:
        if nd is not None and nd.pinned:
            seed(nd.old_pc)
            while stack:
                m = nodes[stack.pop()]
                if m is not None:
                    for s in raw_succ(m):
                        seed(s)

    order: list[_Node] = []
    work: list[int] = [thread(entry)]

    def enqueue(pc: int) -> None:
        if 0 <= pc < n and (nd := nodes[pc]) is not None and not nd.emitted and reachable[pc]:
            work.append(pc)

    def emit_jmp(target_pc: int) -> None:
        order.append(_Node(-1, OP_JMP, jump_target=target_pc, emitted=True))

    while work:
        head = work.pop(0)
        if not (0 <= head < n):
            continue
        nd = nodes[head]
        if nd is None or nd.emitted or not reachable[head]:
            continue
        while True:
            nd.emitted = True
            order.append(nd)
            for p in nd.pseudos:
                p.emitted = True
            if nd.pair is not None:
                nd.pair.emitted = True

            if nd.skip_target >= 0:
                jump, skip = nd.jump_target, nd.skip_target
                snode = nodes[skip] if 0 <= skip < n else None
                jnode = nodes[jump] if 0 <= jump < n else None
                if snode is not None and not snode.emitted:
                    emit_jmp(jump)
                    enqueue(jump)
                    nd = snode
                    continue
                if nd.flippable and jnode is not None and not jnode.emitted:
                    if nd.op in (OP_EQ, OP_LT, OP_LE):
                        nd.a ^= 1
                    else:
                        nd.c ^= 1
                    emit_jmp(skip)
                    enqueue(skip)
                    nd = jnode
                    continue
                emit_jmp(jump)
                if skip >= 0:
                    emit_jmp(skip)
                enqueue(jump)
                enqueue(skip)
                break

            if nd.op == OP_FORPREP:
                enqueue(nd.jump_target)
                f = nd.flow
                if 0 <= f < n and (fn := nodes[f]) is not None and not fn.emitted:
                    nd = fn
                    continue
                break

            if nd.jump_target >= 0:
                enqueue(nd.jump_target)
                f = nd.flow
                if 0 <= f < n and (fn := nodes[f]) is not None and not fn.emitted:
                    nd = fn
                    continue
                if f >= 0 and nd.op == OP_FORLOOP:
                    emit_jmp(f)
                break

            if nd.no_flow:
                break

            f = nd.flow
            if 0 <= f < n and (fn := nodes[f]) is not None and not fn.emitted:
                nd = fn
                continue
            if f >= 0:
                emit_jmp(f)
            break

    for nd in nodes:
        if nd is not None and not nd.emitted and reachable[nd.old_pc]:
            nd.emitted = True
            order.append(nd)

    new_pc: dict[int, int] = {}
    out_idx = 0
    for nd in order:
        if nd.old_pc >= 0:
            new_pc[nd.old_pc] = out_idx
        out_idx += 1
        if nd.pair is not None:
            if nd.pair.old_pc >= 0:
                new_pc[nd.pair.old_pc] = out_idx
            out_idx += 1
        for p in nd.pseudos:
            if p.old_pc >= 0:
                new_pc[p.old_pc] = out_idx
            out_idx += 1

    def to_ins(nd: _Node) -> LuaInstr:
        t = -1
        if nd.op in (OP_JMP, OP_FORPREP, OP_FORLOOP):
            tgt = nd.flow if nd.is_nop else nd.jump_target
            t = new_pc.get(tgt, 0)
        return LuaInstr(nd.op, nd.a, nd.b, nd.c, nd.bx, target=t, old_pc=nd.old_pc)

    for nd in order:
        lifted.code.append(to_ins(nd))
        if nd.pair is not None:
            lifted.code.append(to_ins(nd.pair))
        for p in nd.pseudos:
            lifted.code.append(to_ins(p))


def _finalize_header(lifted: LuaProto, is_main: bool) -> None:
    need = 1
    open_top = False
    has_vararg = False
    for ci in lifted.code:
        def r(rk: int) -> int:
            return rk if rk < 256 else 0
        m = 0
        op = ci.op
        if op in (OP_MOVE, OP_UNM, OP_NOT, OP_LEN):
            m = max(ci.a, ci.b)
        elif op in (OP_LOADK, OP_LOADBOOL, OP_GETUPVAL, OP_GETGLOBAL, OP_NEWTABLE, OP_CLOSURE):
            m = ci.a
        elif op == OP_LOADNIL:
            m = ci.b
        elif op == OP_GETTABLE:
            m = max(ci.a, ci.b, r(ci.c))
        elif op in (OP_SETGLOBAL, OP_SETUPVAL, OP_TEST):
            m = ci.a
        elif op in (OP_SETTABLE, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_POW):
            m = max(ci.a, r(ci.b), r(ci.c))
        elif op == OP_SELF:
            m = ci.a + 1
        elif op == OP_CONCAT:
            m = ci.c
        elif op in (OP_EQ, OP_LT, OP_LE):
            m = max(r(ci.b), r(ci.c))
        elif op == OP_TESTSET:
            m = max(ci.a, ci.b)
        elif op in (OP_CALL, OP_TAILCALL):
            m = ci.a + max(ci.b if ci.b > 0 else 8, (ci.c - 1) if ci.c > 0 else 8)
        elif op == OP_RETURN:
            m = ci.a + max(ci.b - 1, 0)
        elif op in (OP_FORLOOP, OP_FORPREP):
            m = ci.a + 3
        elif op == OP_TFORLOOP:
            m = ci.a + 2 + ci.c
        elif op == OP_SETLIST:
            m = ci.a + (ci.b if ci.b > 0 else 8)
        elif op == OP_VARARG:
            m = ci.a + ((ci.b - 1) if ci.b > 0 else 8)
            has_vararg = True
        if op in (OP_CALL, OP_TAILCALL, OP_SETLIST, OP_VARARG) and (ci.b == 0 or ci.c == 0):
            open_top = True
        if m + 1 > need:
            need = m + 1
    if open_top:
        need += 8
    need += 2
    lifted.max_stack = min(255, max(need, lifted.param_count + 1))
    lifted.is_vararg = 2 if (is_main or has_vararg) else 0


def recover_strings(proto: LuaProto) -> int:
    total = _recover_strings_proto(proto)
    return total


def _recover_strings_proto(proto: LuaProto) -> int:
    recovered = 0
    code = proto.code

    def str_at(idx: int) -> str | None:
        if 0 <= idx < len(proto.constants):
            c = proto.constants[idx]
            if c.kind == "string" and not c.tampered:
                return str(c.value)
        return None

    def num_at(idx: int) -> float | None:
        if 0 <= idx < len(proto.constants):
            c = proto.constants[idx]
            if c.kind == "number":
                return float(c.value)
        return None

    sites: list[tuple[int, int, int, str, str]] = []
    for i in range(len(code) - 3):
        if not (code[i].op == OP_LOADK and code[i + 1].op == OP_LOADK and code[i + 2].op == OP_LOADK and code[i + 3].op == OP_CALL):
            continue
        call = code[i + 3]
        if call.b != 4 or call.c != 2:
            continue
        if code[i].a != call.a + 1 or code[i + 1].a != call.a + 2 or code[i + 2].a != call.a + 3:
            continue
        kstr, enc, ln = str_at(code[i].bx), str_at(code[i + 1].bx), num_at(code[i + 2].bx)
        if kstr is None or enc is None or ln is None:
            continue
        if ln != math.floor(ln) or not (1 <= ln <= 4096) or int(ln) != len(kstr):
            continue
        if not (0 < len(enc) <= int(ln)):
            continue
        sites.append((i, call.a, code[i].bx, kstr, enc))

    if sites and all(s[2] == sites[0][2] for s in sites):
        removed = [False] * len(code)
        for pos, fn_reg, _, kstr, enc in sites:
            kb = kstr.encode("latin-1")
            eb = enc.encode("latin-1")
            dec = bytes(eb[j] ^ kb[j % len(kb)] for j in range(len(eb))).decode("latin-1")
            proto.constants.append(LuaConst("string", dec))
            code[pos] = LuaInstr(OP_LOADK, fn_reg, bx=len(proto.constants) - 1, old_pc=code[pos].old_pc)
            for k in range(1, 4):
                if pos + k < len(code):
                    removed[pos + k] = True
            if pos > 0 and not removed[pos - 1] and code[pos - 1].op == OP_MOVE and code[pos - 1].a == fn_reg:
                removed[pos - 1] = True
            recovered += 1
        if recovered > 0:
            _compact_proto(proto, removed)

    for ch in proto.children:
        recovered += _recover_strings_proto(ch)
    return recovered


def _compact_proto(proto: LuaProto, removed: list[bool]) -> None:
    n = len(proto.code)
    new_pc = [-1] * n
    keep: list[LuaInstr] = []
    for i, ins in enumerate(proto.code):
        if not removed[i]:
            new_pc[i] = len(keep)
            keep.append(ins)

    def remap(old_t: int) -> int:
        if old_t < 0:
            return old_t
        for j in range(old_t, n):
            if new_pc[j] >= 0:
                return new_pc[j]
        return len(keep) - 1

    for ins in keep:
        if ins.op in (OP_JMP, OP_FORPREP, OP_FORLOOP):
            ins.target = remap(ins.target)
    proto.code = keep


# =============================================================================
# Public API & CLI
# =============================================================================

def detect_77fuscator(source: str) -> bool:
    if "77FUS|" in source or "77fuscator" in source.lower():
        return True
    if _LONG_B36_RE.search(source) and "local XOR_KEY" in source:
        return True
    return False


def detect_77(source: str) -> bool:
    if "77FUS|" in source or bool(_PAYLOAD_RE.search(source)):
        return True
    if "77fuscator" in source.lower():
        return True
    if ("ConstantsCache" in source or "PersistentStacks" in source or "XOR_KEY" in source) and bool(_LONG_B36_RE.search(source)):
        return True
    return False


def deobfuscate_77(source: str, *, decrypt_strings: bool = True) -> dict[str, Any]:
    vm_script, blob, was_compressed = peel_layers(source)
    stmts = LA.parse_lua(vm_script)
    pref_keys = find_xor_keys(stmts)
    blob_res = deserialize_blob(blob, pref_keys, vm_script)
    dispatch = extract_dispatch_tree(stmts)
    db = HandlerDb(dispatch)
    db.classify_all(dispatch)
    if blob_res.ties:
        blob_res.ties.sort(key=lambda p: plausibility_score(p, db), reverse=True)
        blob_res.root = blob_res.ties[0]
    report: list[str] = []
    lifted = _lift_proto(blob_res.root, db, True, "main", report)
    str_count = recover_strings(lifted) if decrypt_strings else 0
    lua_src = lift_proto_to_lua(lifted)
    disasm = disassemble_proto(lifted)
    luac = write_luac(lifted)
    return {
        "source": lua_src,
        "disasm": disasm,
        "luac": luac,
        "proto": lifted,
        "xor_key": blob_res.xor_key,
        "was_compressed": was_compressed,
        "is_v2": blob_res.is_v2,
        "recovered_strings": str_count,
        "report": report,
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Static 77fuscator deobfuscator (pure Python)")
    ap.add_argument("input", help="Input 77fuscator-obfuscated Lua file")
    ap.add_argument("-o", "--out", help="Write lifted Lua source to file (or .luac if ending with .luac)")
    ap.add_argument("--luac", help="Write stock Lua 5.1 binary chunk (.luac)")
    ap.add_argument("--disasm", action="store_true", help="Print disassembly instead of Lua source")
    ap.add_argument("--no-strings", action="store_true", help="Skip static encrypted string recovery")
    args = ap.parse_args(argv)

    src = Path(args.input).read_text(encoding="latin-1")
    res = deobfuscate_77(src, decrypt_strings=not args.no_strings)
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
