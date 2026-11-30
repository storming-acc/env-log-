#!/usr/bin/env python3
"""Minimal Lua 5.1 AST parser, static expression evaluator, and CF canonicalizer.

Used by deobf77.py, moonsec_deobf.py, and ib2_deobf.py for static VM script
analysis (dispatch-tree traversal, XOR/constant-key evaluation, and handler matching).
"""
from __future__ import annotations

import math
import re
from dataclasses import dataclass, field
from typing import Any


KEYWORDS = frozenset({
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
    "if", "in", "local", "nil", "not", "or", "repeat", "return", "then",
    "true", "until", "while", "goto",
})

UNARY_OPS = frozenset({"-", "not", "#"})
BIN_PRECEDENCE = {
    "or": 1,
    "and": 2,
    "<": 3, ">": 3, "<=": 3, ">=": 3, "~=": 3, "==": 3,
    "..": 4,
    "+": 5, "-": 5,
    "*": 6, "/": 6, "%": 6,
    "^": 8,
}
RIGHT_ASSOC = frozenset({"..", "^"})


@dataclass
class Tok:
    kind: str  # "kw", "id", "num", "str", "op", "punct", "eof"
    val: Any
    raw: str
    pos: int


def _decode_quoted(src: str, i: int, quote: str) -> tuple[str, int]:
    out = bytearray()
    n = len(src)
    j = i + 1
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 1
            if j >= n:
                break
            c = src[j]
            if c == "z":
                j += 1
                while j < n and src[j] in " \t\r\n\v\f":
                    j += 1
                continue
            if c in "0123456789":
                k = j
                while k < n and k - j < 3 and src[k].isdigit():
                    k += 1
                out.append(int(src[j:k]) & 0xFF)
                j = k
                continue
            if c == "x" and j + 2 < n:
                try:
                    out.append(int(src[j + 1:j + 3], 16) & 0xFF)
                    j += 3
                    continue
                except ValueError:
                    pass
            esc = {"a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11, "\\": 92, '"': 34, "'": 39, "\n": 10}
            if c == "\r" and j + 1 < n and src[j + 1] == "\n":
                out.append(10)
                j += 2
                continue
            out.append(esc.get(c, ord(c) & 0xFF))
            j += 1
            continue
        if ch == quote:
            return out.decode("latin-1"), j + 1
        out.append(ord(ch) & 0xFF)
        j += 1
    return out.decode("latin-1"), n


def _match_lbracket(src: str, i: int) -> tuple[str, int] | None:
    n = len(src)
    if i >= n or src[i] != "[":
        return None
    j = i + 1
    while j < n and src[j] == "=":
        j += 1
    if j >= n or src[j] != "[":
        return None
    eq = j - (i + 1)
    close = "]" + ("=" * eq) + "]"
    start = j + 1
    if start < n and src[start] == "\n":
        start += 1
    elif start + 1 < n and src[start:start + 2] == "\r\n":
        start += 2
    end = src.find(close, j + 1)
    if end < 0:
        return src[start:], n
    return src[start:end], end + len(close)


def lex_lua(src: str) -> list[Tok]:
    toks: list[Tok] = []
    n = len(src)
    i = 0
    while i < n:
        ch = src[i]
        if ch in " \t\r\n\v\f":
            i += 1
            continue
        if ch == "-" and i + 1 < n and src[i + 1] == "-":
            lb = _match_lbracket(src, i + 2)
            if lb is not None:
                i = lb[1]
            else:
                nl = src.find("\n", i + 2)
                i = n if nl < 0 else nl + 1
            continue
        if ch == "[":
            lb = _match_lbracket(src, i)
            if lb is not None:
                toks.append(Tok("str", lb[0], src[i:lb[1]], i))
                i = lb[1]
                continue
        if ch in ('"', "'"):
            s, end = _decode_quoted(src, i, ch)
            toks.append(Tok("str", s, src[i:end], i))
            i = end
            continue
        if ch.isdigit() or (ch == "." and i + 1 < n and src[i + 1].isdigit()):
            j = i
            if ch == "0" and i + 1 < n and src[i + 1] in "xX":
                j += 2
                while j < n and (src[j] in "0123456789abcdefABCDEF_"):
                    j += 1
                raw = src[i:j].replace("_", "")
                val: float = float(int(raw, 16)) if len(raw) > 2 else 0.0
            elif ch == "0" and i + 1 < n and src[i + 1] in "bB":
                j += 2
                while j < n and src[j] in "01_":
                    j += 1
                raw = src[i:j].replace("_", "")
                val = float(int(raw, 2)) if len(raw) > 2 else 0.0
            else:
                while j < n and (src[j].isdigit() or src[j] == "_"):
                    j += 1
                if j < n and src[j] == "." and not (j + 1 < n and src[j + 1] == "."):
                    j += 1
                    while j < n and (src[j].isdigit() or src[j] == "_"):
                        j += 1
                if j < n and src[j] in "eE":
                    j += 1
                    if j < n and src[j] in "+-":
                        j += 1
                    while j < n and (src[j].isdigit() or src[j] == "_"):
                        j += 1
                raw = src[i:j].replace("_", "")
                val = float(raw)
            toks.append(Tok("num", val, src[i:j], i))
            i = j
            continue
        if ch.isalpha() or ch == "_":
            j = i + 1
            while j < n and (src[j].isalnum() or src[j] == "_"):
                j += 1
            word = src[i:j]
            if word in KEYWORDS:
                toks.append(Tok("kw", word, word, i))
            else:
                toks.append(Tok("id", word, word, i))
            i = j
            continue
        matched = None
        for op in ("...", "..", "==", "~=", "<=", ">=", "::"):
            if src.startswith(op, i):
                matched = op
                break
        if matched is not None:
            kind = "punct" if matched in ("...", "::") else "op"
            toks.append(Tok(kind, matched, matched, i))
            i += len(matched)
            continue
        if ch in "+-*/%^#<>=~":
            toks.append(Tok("op", ch, ch, i))
            i += 1
            continue
        toks.append(Tok("punct", ch, ch, i))
        i += 1
    toks.append(Tok("eof", "", "", n))
    return toks


# =============================================================================
# AST Nodes (frozen/hashable tuples via dataclasses with eq=True)
# =============================================================================

@dataclass(frozen=True)
class Expr:
    pass

@dataclass(frozen=True)
class Num(Expr):
    v: float

@dataclass(frozen=True)
class Str(Expr):
    v: str

@dataclass(frozen=True)
class Bool(Expr):
    v: bool

@dataclass(frozen=True)
class Nil(Expr):
    pass

@dataclass(frozen=True)
class Varargs(Expr):
    pass

@dataclass(frozen=True)
class Name(Expr):
    id: str

@dataclass(frozen=True)
class Index(Expr):
    target: Expr
    key: Expr

@dataclass(frozen=True)
class Call(Expr):
    func: Expr
    args: tuple[Expr, ...]

@dataclass(frozen=True)
class MethodCall(Expr):
    target: Expr
    method: str
    args: tuple[Expr, ...]

@dataclass(frozen=True)
class Bin(Expr):
    op: str
    l: Expr
    r: Expr

@dataclass(frozen=True)
class Un(Expr):
    op: str
    x: Expr

@dataclass(frozen=True)
class Table(Expr):
    items: tuple[Expr, ...]
    keyed: tuple[tuple[Expr, Expr], ...]

@dataclass(frozen=True)
class Fn(Expr):
    params: tuple[str, ...]
    body: tuple[Stmt, ...]


@dataclass(frozen=True)
class Stmt:
    pass

@dataclass(frozen=True)
class Local(Stmt):
    names: tuple[str, ...]
    values: tuple[Expr, ...]

@dataclass(frozen=True)
class Assign(Stmt):
    targets: tuple[Expr, ...]
    values: tuple[Expr, ...]

@dataclass(frozen=True)
class ExprStmt(Stmt):
    e: Expr

@dataclass(frozen=True)
class If(Stmt):
    cond: Expr
    then: tuple[Stmt, ...]
    elifs: tuple[tuple[Expr, tuple[Stmt, ...]], ...]
    els: tuple[Stmt, ...] | None

@dataclass(frozen=True)
class ForNum(Stmt):
    var: str
    init: Expr
    final: Expr
    body: tuple[Stmt, ...]

@dataclass(frozen=True)
class ForGen(Stmt):
    vars: tuple[str, ...]
    exprs: tuple[Expr, ...]
    body: tuple[Stmt, ...]

@dataclass(frozen=True)
class While(Stmt):
    cond: Expr
    body: tuple[Stmt, ...]

@dataclass(frozen=True)
class Repeat(Stmt):
    body: tuple[Stmt, ...]
    cond: Expr

@dataclass(frozen=True)
class Do(Stmt):
    body: tuple[Stmt, ...]

@dataclass(frozen=True)
class Return(Stmt):
    exprs: tuple[Expr, ...]

@dataclass(frozen=True)
class Break(Stmt):
    pass

@dataclass(frozen=True)
class Goto(Stmt):
    label: str

@dataclass(frozen=True)
class Label(Stmt):
    name: str


class LuaParseError(Exception):
    pass


class _Parser:
    def __init__(self, toks: list[Tok]) -> None:
        self.toks = toks
        self.p = 0

    def cur(self) -> Tok:
        return self.toks[self.p]

    def peek(self, off: int = 1) -> Tok:
        idx = min(self.p + off, len(self.toks) - 1)
        return self.toks[idx]

    def match(self, kind: str, val: Any = None) -> bool:
        t = self.cur()
        if t.kind != kind:
            return False
        if val is not None and t.val != val:
            return False
        self.p += 1
        return True

    def expect(self, kind: str, val: Any = None) -> Tok:
        t = self.cur()
        if t.kind != kind or (val is not None and t.val != val):
            raise LuaParseError(f"expected {kind}:{val!r}, got {t.kind}:{t.val!r} at pos {t.pos}")
        self.p += 1
        return t

    def parse_block(self, stop_kws: frozenset[str] = frozenset()) -> tuple[Stmt, ...]:
        stmts: list[Stmt] = []
        while self.cur().kind != "eof":
            if self.cur().kind == "kw" and self.cur().val in stop_kws:
                break
            while self.match("punct", ";"):
                pass
            if self.cur().kind == "eof" or (self.cur().kind == "kw" and self.cur().val in stop_kws):
                break
            stmts.append(self.parse_stmt())
            while self.match("punct", ";"):
                pass
        return tuple(stmts)

    def parse_stmt(self) -> Stmt:
        t = self.cur()
        if t.kind == "punct" and t.val == "::":
            self.p += 1
            nm = self.expect("id").val
            self.expect("punct", "::")
            return Label(nm)
        if t.kind == "kw":
            kw = t.val
            if kw == "local":
                self.p += 1
                if self.match("kw", "function"):
                    nm = self.expect("id").val
                    fn = self.parse_fn_body()
                    return Local((nm,), (fn,))
                names = [self.expect("id").val]
                while self.match("punct", ","):
                    names.append(self.expect("id").val)
                vals: tuple[Expr, ...] = ()
                if self.match("op", "="):
                    vals = self.parse_expr_list()
                return Local(tuple(names), vals)
            if kw == "function":
                self.p += 1
                lhs: Expr = Name(self.expect("id").val)
                is_method = False
                while self.match("punct", "."):
                    lhs = Index(lhs, Str(self.expect("id").val))
                if self.match("punct", ":"):
                    is_method = True
                    lhs = Index(lhs, Str(self.expect("id").val))
                fn = self.parse_fn_body(self_param=is_method)
                return Assign((lhs,), (fn,))
            if kw == "do":
                self.p += 1
                body = self.parse_block(frozenset({"end"}))
                self.expect("kw", "end")
                return Do(body)
            if kw == "while":
                self.p += 1
                cond = self.parse_expr()
                self.expect("kw", "do")
                body = self.parse_block(frozenset({"end"}))
                self.expect("kw", "end")
                return While(cond, body)
            if kw == "repeat":
                self.p += 1
                body = self.parse_block(frozenset({"until"}))
                self.expect("kw", "until")
                cond = self.parse_expr()
                return Repeat(body, cond)
            if kw == "if":
                self.p += 1
                cond = self.parse_expr()
                self.expect("kw", "then")
                then = self.parse_block(frozenset({"elseif", "else", "end"}))
                elifs: list[tuple[Expr, tuple[Stmt, ...]]] = []
                while self.match("kw", "elseif"):
                    ec = self.parse_expr()
                    self.expect("kw", "then")
                    eb = self.parse_block(frozenset({"elseif", "else", "end"}))
                    elifs.append((ec, eb))
                els = None
                if self.match("kw", "else"):
                    els = self.parse_block(frozenset({"end"}))
                self.expect("kw", "end")
                return If(cond, then, tuple(elifs), els)
            if kw == "for":
                self.p += 1
                v1 = self.expect("id").val
                if self.match("op", "="):
                    init = self.parse_expr()
                    self.expect("punct", ",")
                    final = self.parse_expr()
                    if self.match("punct", ","):
                        _step = self.parse_expr()
                    self.expect("kw", "do")
                    body = self.parse_block(frozenset({"end"}))
                    self.expect("kw", "end")
                    return ForNum(v1, init, final, body)
                vars_ = [v1]
                while self.match("punct", ","):
                    vars_.append(self.expect("id").val)
                self.expect("kw", "in")
                exprs = self.parse_expr_list()
                self.expect("kw", "do")
                body = self.parse_block(frozenset({"end"}))
                self.expect("kw", "end")
                return ForGen(tuple(vars_), exprs, body)
            if kw == "return":
                self.p += 1
                if self.cur().kind == "eof" or (self.cur().kind == "kw" and self.cur().val in ("end", "else", "elseif", "until")) or (self.cur().kind == "punct" and self.cur().val == ";"):
                    return Return(())
                return Return(self.parse_expr_list())
            if kw == "break":
                self.p += 1
                return Break()
            if kw == "goto":
                self.p += 1
                lbl = self.expect("id").val
                return Goto(lbl)

        first = self.parse_suffixed()
        if self.cur().kind == "punct" and self.cur().val == ",":
            lhs_list = [first]
            while self.match("punct", ","):
                lhs_list.append(self.parse_suffixed())
            self.expect("op", "=")
            vals = self.parse_expr_list()
            return Assign(tuple(lhs_list), vals)
        if self.match("op", "="):
            vals = self.parse_expr_list()
            return Assign((first,), vals)
        return ExprStmt(first)

    def parse_expr_list(self) -> tuple[Expr, ...]:
        out = [self.parse_expr()]
        while self.match("punct", ","):
            out.append(self.parse_expr())
        return tuple(out)

    def parse_fn_body(self, self_param: bool = False) -> Fn:
        self.expect("punct", "(")
        params: list[str] = ["self"] if self_param else []
        if not self.match("punct", ")"):
            while True:
                if self.match("punct", "..."):
                    params.append("...")
                    self.match("punct", ",")
                    break
                params.append(self.expect("id").val)
                if not self.match("punct", ","):
                    break
            self.expect("punct", ")")
        body = self.parse_block(frozenset({"end"}))
        self.expect("kw", "end")
        return Fn(tuple(params), body)

    def parse_expr(self, min_prec: int = 0) -> Expr:
        t = self.cur()
        if (t.kind == "op" and t.val in UNARY_OPS) or (t.kind == "kw" and t.val == "not"):
            op = t.val
            self.p += 1
            rhs = self.parse_expr(7)
            lhs = _fold_unary(op, rhs)
        else:
            lhs = self.parse_simple()

        while True:
            ct = self.cur()
            if ct.kind in ("op", "kw") and ct.val in BIN_PRECEDENCE:
                prec = BIN_PRECEDENCE[ct.val]
                if prec < min_prec:
                    break
                op = ct.val
                self.p += 1
                next_min = prec if op in RIGHT_ASSOC else prec + 1
                rhs = self.parse_expr(next_min)
                lhs = _fold_binary(op, lhs, rhs)
                continue
            break
        return lhs

    def parse_simple(self) -> Expr:
        t = self.cur()
        if t.kind == "num":
            self.p += 1
            return Num(t.val)
        if t.kind == "str":
            self.p += 1
            return Str(t.val)
        if t.kind == "kw" and t.val == "true":
            self.p += 1
            return Bool(True)
        if t.kind == "kw" and t.val == "false":
            self.p += 1
            return Bool(False)
        if t.kind == "kw" and t.val == "nil":
            self.p += 1
            return Nil()
        if t.kind == "punct" and t.val == "...":
            self.p += 1
            return Varargs()
        if t.kind == "kw" and t.val == "function":
            self.p += 1
            return self.parse_fn_body()
        if t.kind == "punct" and t.val == "{":
            return self.parse_table()
        return self.parse_suffixed()

    def parse_suffixed(self) -> Expr:
        t = self.cur()
        if t.kind == "id":
            self.p += 1
            expr: Expr = Name(t.val)
        elif self.match("punct", "("):
            expr = self.parse_expr()
            self.expect("punct", ")")
        else:
            raise LuaParseError(f"unexpected token in primary expr: {t.kind}:{t.val!r} at pos {t.pos}")

        while True:
            ct = self.cur()
            if self.match("punct", "."):
                expr = Index(expr, Str(self.expect("id").val))
            elif self.match("punct", "["):
                k = self.parse_expr()
                self.expect("punct", "]")
                expr = Index(expr, k)
            elif self.match("punct", ":"):
                m = self.expect("id").val
                args = self.parse_call_args()
                expr = MethodCall(expr, m, args)
            elif ct.kind == "punct" and ct.val in ("(", "{") or ct.kind == "str":
                args = self.parse_call_args()
                expr = Call(expr, args)
            else:
                break
        return expr

    def parse_call_args(self) -> tuple[Expr, ...]:
        t = self.cur()
        if self.match("punct", "("):
            if self.match("punct", ")"):
                return ()
            args = self.parse_expr_list()
            self.expect("punct", ")")
            return args
        if t.kind == "punct" and t.val == "{":
            return (self.parse_table(),)
        if t.kind == "str":
            self.p += 1
            return (Str(t.val),)
        raise LuaParseError(f"expected call args, got {t.kind}:{t.val!r} at pos {t.pos}")

    def parse_table(self) -> Table:
        self.expect("punct", "{")
        items: list[Expr] = []
        keyed: list[tuple[Expr, Expr]] = []
        while not self.match("punct", "}"):
            if self.match("punct", "["):
                k = self.parse_expr()
                self.expect("punct", "]")
                self.expect("op", "=")
                v = self.parse_expr()
                keyed.append((k, v))
            elif self.cur().kind == "id" and self.peek().kind == "op" and self.peek().val == "=":
                k = Str(self.expect("id").val)
                self.expect("op", "=")
                v = self.parse_expr()
                keyed.append((k, v))
            else:
                items.append(self.parse_expr())
            if not (self.match("punct", ",") or self.match("punct", ";")):
                self.expect("punct", "}")
                break
        # CFRewriter appends trailing nils
        while items and isinstance(items[-1], Nil):
            items.pop()
        return Table(tuple(items), tuple(keyed))


def _fold_unary(op: str, x: Expr) -> Expr:
    if op == "not":
        if isinstance(x, Bin) and x.op == "==":
            return Bin("~=", x.l, x.r)
        if isinstance(x, Bin) and x.op == "~=":
            return Bin("==", x.l, x.r)
    return Un(op, x)


def _fold_binary(op: str, l: Expr, r: Expr) -> Expr:
    if op == "or" and isinstance(l, Bin) and isinstance(r, Bin):
        for strict in (">", "<"):
            if l.op == strict and r.op == "==" and l.l == r.l and l.r == r.r:
                return Bin(strict + "=", l.l, l.r)
            if r.op == strict and l.op == "==" and r.l == l.l and r.r == l.r:
                return Bin(strict + "=", r.l, r.r)
    return Bin(op, l, r)


def _canon_expr(ex: Expr) -> Expr:
    if isinstance(ex, Fn):
        return Fn(ex.params, canonicalize_block(ex.body))
    if isinstance(ex, Index):
        return Index(_canon_expr(ex.target), _canon_expr(ex.key))
    if isinstance(ex, Call):
        return Call(_canon_expr(ex.func), tuple(_canon_expr(a) for a in ex.args))
    if isinstance(ex, MethodCall):
        return MethodCall(_canon_expr(ex.target), ex.method, tuple(_canon_expr(a) for a in ex.args))
    if isinstance(ex, Bin):
        return Bin(ex.op, _canon_expr(ex.l), _canon_expr(ex.r))
    if isinstance(ex, Un):
        return Un(ex.op, _canon_expr(ex.x))
    if isinstance(ex, Table):
        return Table(
            tuple(_canon_expr(it) for it in ex.items),
            tuple((_canon_expr(k), _canon_expr(v)) for k, v in ex.keyed),
        )
    return ex


def _canon_stmt_exprs(st: Stmt) -> Stmt:
    if isinstance(st, Local):
        return Local(st.names, tuple(_canon_expr(v) for v in st.values))
    if isinstance(st, Assign):
        return Assign(tuple(_canon_expr(t) for t in st.targets), tuple(_canon_expr(v) for v in st.values))
    if isinstance(st, ExprStmt):
        return ExprStmt(_canon_expr(st.e))
    if isinstance(st, If):
        return If(_canon_expr(st.cond), st.then, tuple((_canon_expr(c), b) for c, b in st.elifs), st.els)
    if isinstance(st, While):
        return While(_canon_expr(st.cond), st.body)
    if isinstance(st, Repeat):
        return Repeat(st.body, _canon_expr(st.cond))
    if isinstance(st, ForNum):
        return ForNum(st.var, _canon_expr(st.init), _canon_expr(st.final), st.body)
    if isinstance(st, ForGen):
        return ForGen(st.vars, tuple(_canon_expr(e) for e in st.exprs), st.body)
    if isinstance(st, Return):
        return Return(tuple(_canon_expr(e) for e in st.exprs))
    return st


def canonicalize_block(stmts: tuple[Stmt, ...]) -> tuple[Stmt, ...]:
    """Fold CFRewriter numeric/generic-for loop rewrites back into ForNum/ForGen."""
    out: list[Stmt] = []
    for st in stmts:
        if isinstance(st, Do) and len(st.body) == 2:
            # Numeric for rewrite
            s0, s1 = st.body
            if (
                isinstance(s0, Local)
                and len(s0.names) == 2
                and len(s0.values) == 2
                and isinstance(s1, While)
                and isinstance(s1.cond, Bool)
                and s1.cond.v is True
                and len(s1.body) >= 2
                and isinstance(s1.body[-2], If)
                and not s1.body[-2].elifs
                and s1.body[-2].els is None
                and s1.body[-2].then == (Break(),)
                and isinstance(s1.body[-1], Assign)
                and s1.body[-1].targets == (Name(s0.names[0]),)
                and s1.body[-1].values == (Bin("+", Name(s0.names[0]), Num(1.0)),)
                and isinstance(s1.body[-2].cond, Bin)
                and s1.body[-2].cond.op == ">="
                and s1.body[-2].cond.l == Name(s0.names[0])
                and s1.body[-2].cond.r == Name(s0.names[1])
            ):
                out.append(ForNum(s0.names[0], _canon_expr(s0.values[0]), _canon_expr(s0.values[1]), canonicalize_block(s1.body[:-2])))
                continue
            # Generic for rewrite
            if (
                isinstance(s0, Local)
                and len(s0.names) == 4
                and isinstance(s1, While)
                and isinstance(s1.cond, Bool)
                and s1.cond.v is True
                and len(s1.body) >= 2
                and isinstance(s1.body[0], Assign)
                and s1.body[0].targets == (Name(s0.names[2]), Name(s0.names[3]))
                and isinstance(s1.body[0].values[0], Call)
                and s1.body[0].values[0].func == Name(s0.names[0])
                and s1.body[0].values[0].args == (Name(s0.names[1]), Name(s0.names[2]))
                and isinstance(s1.body[1], If)
                and not s1.body[1].elifs
                and s1.body[1].els is None
                and s1.body[1].then == (Break(),)
                and s1.body[1].cond == Un("not", Name(s0.names[2]))
            ):
                out.append(ForGen((s0.names[2], s0.names[3]), tuple(_canon_expr(e) for e in s0.values), canonicalize_block(s1.body[2:])))
                continue
        if isinstance(st, If):
            st = If(
                _canon_expr(st.cond),
                canonicalize_block(st.then),
                tuple((_canon_expr(c), canonicalize_block(b)) for c, b in st.elifs),
                canonicalize_block(st.els) if st.els is not None else None,
            )
        elif isinstance(st, While):
            st = While(_canon_expr(st.cond), canonicalize_block(st.body))
        elif isinstance(st, Repeat):
            st = Repeat(canonicalize_block(st.body), _canon_expr(st.cond))
        elif isinstance(st, ForNum):
            st = ForNum(st.var, _canon_expr(st.init), _canon_expr(st.final), canonicalize_block(st.body))
        elif isinstance(st, ForGen):
            st = ForGen(st.vars, tuple(_canon_expr(e) for e in st.exprs), canonicalize_block(st.body))
        elif isinstance(st, Do):
            st = Do(canonicalize_block(st.body))
        else:
            st = _canon_stmt_exprs(st)
        out.append(st)
    return tuple(out)


def parse_lua(src: str) -> tuple[Stmt, ...]:
    return canonicalize_block(_Parser(lex_lua(src)).parse_block())


def parse_lua_expr(src: str) -> Expr:
    return _Parser(lex_lua(src)).parse_expr()


def walk_stmts(stmts: tuple[Stmt, ...]):
    for st in stmts:
        yield st
        if isinstance(st, If):
            yield from walk_stmts(st.then)
            for _, b in st.elifs:
                yield from walk_stmts(b)
            if st.els:
                yield from walk_stmts(st.els)
        elif isinstance(st, (While, Repeat, ForNum, ForGen, Do)):
            yield from walk_stmts(st.body)
        for ex in _stmt_exprs(st):
            yield from walk_exprs(ex)


def _stmt_exprs(st: Stmt):
    if isinstance(st, Local):
        return st.values
    if isinstance(st, Assign):
        return st.targets + st.values
    if isinstance(st, ExprStmt):
        return (st.e,)
    if isinstance(st, If):
        return (st.cond,) + tuple(c for c, _ in st.elifs)
    if isinstance(st, (While, Repeat)):
        return (st.cond,)
    if isinstance(st, ForNum):
        return (st.init, st.final)
    if isinstance(st, ForGen):
        return st.exprs
    if isinstance(st, Return):
        return st.exprs
    return ()


def walk_exprs(ex: Expr):
    yield ex
    if isinstance(ex, Index):
        yield from walk_exprs(ex.target)
        yield from walk_exprs(ex.key)
    elif isinstance(ex, Call):
        yield from walk_exprs(ex.func)
        for a in ex.args:
            yield from walk_exprs(a)
    elif isinstance(ex, MethodCall):
        yield from walk_exprs(ex.target)
        for a in ex.args:
            yield from walk_exprs(a)
    elif isinstance(ex, Bin):
        yield from walk_exprs(ex.l)
        yield from walk_exprs(ex.r)
    elif isinstance(ex, Un):
        yield from walk_exprs(ex.x)
    elif isinstance(ex, Table):
        for it in ex.items:
            yield from walk_exprs(it)
        for k, v in ex.keyed:
            yield from walk_exprs(k)
            yield from walk_exprs(v)
    elif isinstance(ex, Fn):
        yield from walk_stmts(ex.body)


# =============================================================================
# Static Tree-Walking Lua Evaluator (for XOR keys, dispatch trees, key math)
# =============================================================================

class _ReturnSignal(Exception):
    def __init__(self, val: Any) -> None:
        self.val = val


class _BreakSignal(Exception):
    pass


class EvalFail(Exception):
    pass


def _truthy(v: Any) -> bool:
    return v is not None and v is not False


def _num(v: Any) -> float:
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        return float(v)
    raise EvalFail(f"expected number, got {v!r}")


def eval_expr(expr: Expr, env: dict[str, Any], *, steps: list[int] | None = None) -> Any:
    if steps is None:
        steps = [0]
    steps[0] += 1
    if steps[0] > 20000:
        raise EvalFail("step limit exceeded")

    if isinstance(expr, Num):
        return expr.v
    if isinstance(expr, Str):
        return expr.v
    if isinstance(expr, Bool):
        return expr.v
    if isinstance(expr, Nil):
        return None
    if isinstance(expr, Name):
        if expr.id in env:
            return env[expr.id]
        raise EvalFail(f"unknown ident {expr.id}")
    if isinstance(expr, Un):
        v = eval_expr(expr.x, env, steps=steps)
        if expr.op == "-":
            return -_num(v)
        if expr.op == "not":
            return not _truthy(v)
        if expr.op == "#":
            if isinstance(v, (str, list)):
                return float(len(v))
        raise EvalFail(f"unsupported unary {expr.op}")
    if isinstance(expr, Bin):
        if expr.op == "and":
            l = eval_expr(expr.l, env, steps=steps)
            return eval_expr(expr.r, env, steps=steps) if _truthy(l) else l
        if expr.op == "or":
            l = eval_expr(expr.l, env, steps=steps)
            return l if _truthy(l) else eval_expr(expr.r, env, steps=steps)
        a = eval_expr(expr.l, env, steps=steps)
        b = eval_expr(expr.r, env, steps=steps)
        op = expr.op
        if op == "+":
            return _num(a) + _num(b)
        if op == "-":
            return _num(a) - _num(b)
        if op == "*":
            return _num(a) * _num(b)
        if op == "/":
            return _num(a) / _num(b)
        if op == "%":
            return _num(a) % _num(b)
        if op == "^":
            return _num(a) ** _num(b)
        if op == "==":
            return a == b
        if op == "~=":
            return a != b
        if op == "<":
            return _num(a) < _num(b)
        if op == "<=":
            return _num(a) <= _num(b)
        if op == ">":
            return _num(a) > _num(b)
        if op == ">=":
            return _num(a) >= _num(b)
        if op == "..":
            return str(a) + str(b)
        raise EvalFail(f"unsupported binop {op}")
    if isinstance(expr, Call):
        # IIFE: (function(p) ... end)(arg1, ...)
        if isinstance(expr.func, Fn):
            fn = expr.func
            arg_vals = [eval_expr(a, env, steps=steps) for a in expr.args]
            local_env = dict(env)
            for idx, pname in enumerate(fn.params):
                if pname != "...":
                    local_env[pname] = arg_vals[idx] if idx < len(arg_vals) else None
            try:
                _exec_stmts(fn.body, local_env, steps)
                return None
            except _ReturnSignal as rs:
                return rs.val
    raise EvalFail(f"unsupported expr {type(expr).__name__}")


def _exec_stmts(stmts: tuple[Stmt, ...], env: dict[str, Any], steps: list[int]) -> None:
    for st in stmts:
        steps[0] += 1
        if steps[0] > 20000:
            raise EvalFail("step limit exceeded")
        if isinstance(st, Local):
            vals = [eval_expr(v, env, steps=steps) for v in st.values]
            for i, nm in enumerate(st.names):
                env[nm] = vals[i] if i < len(vals) else None
        elif isinstance(st, Assign):
            vals = [eval_expr(v, env, steps=steps) for v in st.values]
            for i, tgt in enumerate(st.targets):
                if not isinstance(tgt, Name):
                    raise EvalFail("non-name assign in static eval")
                env[tgt.id] = vals[i] if i < len(vals) else None
        elif isinstance(st, If):
            if _truthy(eval_expr(st.cond, env, steps=steps)):
                _exec_stmts(st.then, env, steps)
            else:
                done = False
                for ec, eb in st.elifs:
                    if _truthy(eval_expr(ec, env, steps=steps)):
                        _exec_stmts(eb, env, steps)
                        done = True
                        break
                if not done and st.els is not None:
                    _exec_stmts(st.els, env, steps)
        elif isinstance(st, While):
            while _truthy(eval_expr(st.cond, env, steps=steps)):
                try:
                    _exec_stmts(st.body, env, steps)
                except _BreakSignal:
                    break
        elif isinstance(st, Do):
            _exec_stmts(st.body, env, steps)
        elif isinstance(st, Break):
            raise _BreakSignal()
        elif isinstance(st, Return):
            val = eval_expr(st.exprs[0], env, steps=steps) if st.exprs else None
            raise _ReturnSignal(val)
        else:
            raise EvalFail(f"unsupported stmt {type(st).__name__}")
