#!/usr/bin/env python3
"""deobf.py: Static obfuscator detection, deobfuscation passes, and Luau formatter.

Supports static analysis and deobfuscation passes targeting common Roblox/Luau
obfuscators and protection layers:
  - Luraph (v11-v14 watermarks, LPH_* macros, anti-tamper/VM detection, strings)
  - Moonsec (v2/v3 signatures, string/escape/array layers, VM detection)
  - IronBrew2 / PSU / AztupBrew (VM signatures, bit/gBits helpers, PSU chunks)
  - Prometheus (constant-array rotation/decoding, arithmetic/bit32 folding, VM detection)
  - WeAreDevs / LuaObfuscator (escape sequences, string.char, table.concat,
    base64, proxy/constant-table inlining, dead-code removal, loadstring unwrapping)

Because full VM-protected scripts (e.g. Luraph v13/v14 or encrypted IronBrew2/Moonsec
bytecode) use randomized per-build virtual machines, static passes recover strings,
constant pools, unwrapped loaders, cleaned control flow, renamed confusable
identifiers, and formatted source, while dynamic behavior of opaque VMs should be
traced by running through `envlog.py` (`--deobf`).
"""
from __future__ import annotations

import ast
import base64
import math
import os
import re
import subprocess
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


# =============================================================================
# Luau / Lua Lexer
# =============================================================================

LUAU_KEYWORDS = frozenset(
    {
        "and",
        "break",
        "do",
        "else",
        "elseif",
        "end",
        "false",
        "for",
        "function",
        "if",
        "in",
        "local",
        "nil",
        "not",
        "or",
        "repeat",
        "return",
        "then",
        "true",
        "until",
        "while",
    }
)

MULTI_OPS = (
    "..=",
    "...",
    "+=",
    "-=",
    "*=",
    "/=",
    "//=",
    "%=",
    "^=",
    "->",
    "::",
    "//",
    "..",
    "==",
    "~=",
    "<=",
    ">=",
)

SINGLE_PUNCTS = set("+-*/%^#<>=~(){}[];:,.&|?!")


@dataclass
class Token:
    kind: str  # 'kw', 'ident', 'number', 'string', 'lstring', 'interp', 'op', 'punct', 'comment', 'ws', 'nl'
    text: str
    pos: int = 0


def _match_long_bracket(src: str, i: int) -> tuple[int, int] | None:
    """If src[i:] starts a [=*[...]=*] bracket, return (eq_count, end_index_exclusive)."""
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
    end = src.find(close, j + 1)
    if end == -1:
        return (eq, n)
    return (eq, end + len(close))


def _scan_quoted_string(src: str, i: int, quote: str) -> int:
    n = len(src)
    j = i + 1
    while j < n:
        ch = src[j]
        if ch == "\\":
            if j + 1 < n and src[j + 1] == "z":
                j += 2
                while j < n and src[j] in " \t\r\n\v\f":
                    j += 1
                continue
            j += 2
            continue
        if ch == quote:
            return j + 1
        if ch == "\n" and quote != "`":
            return j
        j += 1
    return n


def _scan_interp_string(src: str, i: int) -> int:
    """Scan Luau backtick interpolated string `...{expr}...` cleanly."""
    n = len(src)
    j = i + 1
    brace_depth = 0
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 2
            continue
        if brace_depth == 0:
            if ch == "`":
                return j + 1
            if ch == "{":
                brace_depth = 1
        else:
            if ch == "{":
                brace_depth += 1
            elif ch == "}":
                brace_depth -= 1
            elif ch in ('"', "'"):
                j = _scan_quoted_string(src, j, ch)
                continue
        j += 1
    return n


def tokenize(src: str) -> list[Token]:
    tokens: list[Token] = []
    n = len(src)
    i = 0
    while i < n:
        ch = src[i]

        if ch == "\n":
            tokens.append(Token("nl", "\n", i))
            i += 1
            continue
        if ch == "\r":
            if i + 1 < n and src[i + 1] == "\n":
                tokens.append(Token("nl", "\r\n", i))
                i += 2
            else:
                tokens.append(Token("nl", "\r", i))
                i += 1
            continue
        if ch in " \t\v\f":
            j = i + 1
            while j < n and src[j] in " \t\v\f":
                j += 1
            tokens.append(Token("ws", src[i:j], i))
            i = j
            continue

        # Comments
        if ch == "-" and i + 1 < n and src[i + 1] == "-":
            lb = _match_long_bracket(src, i + 2)
            if lb is not None:
                _, end = lb
                tokens.append(Token("comment", src[i:end], i))
                i = end
                continue
            end = src.find("\n", i + 2)
            if end == -1:
                end = n
            elif end > 0 and src[end - 1] == "\r":
                end -= 1
            tokens.append(Token("comment", src[i:end], i))
            i = end
            continue

        # Long string
        if ch == "[":
            lb = _match_long_bracket(src, i)
            if lb is not None:
                _, end = lb
                tokens.append(Token("lstring", src[i:end], i))
                i = end
                continue

        # Quoted strings
        if ch in ('"', "'"):
            end = _scan_quoted_string(src, i, ch)
            tokens.append(Token("string", src[i:end], i))
            i = end
            continue

        # Interpolated strings
        if ch == "`":
            end = _scan_interp_string(src, i)
            tokens.append(Token("interp", src[i:end], i))
            i = end
            continue

        # Numbers (hex, bin, float/dec)
        if ch.isdigit() or (ch == "." and i + 1 < n and src[i + 1].isdigit()):
            j = i
            if ch == "0" and i + 1 < n and src[i + 1] in "xX":
                j += 2
                while j < n and (src[j] in "0123456789abcdefABCDEF_"):
                    j += 1
                if j < n and src[j] in "pP":
                    j += 1
                    if j < n and src[j] in "+-":
                        j += 1
                    while j < n and (src[j].isdigit() or src[j] == "_"):
                        j += 1
            elif ch == "0" and i + 1 < n and src[i + 1] in "bB":
                j += 2
                while j < n and src[j] in "01_":
                    j += 1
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
            tokens.append(Token("number", src[i:j], i))
            i = j
            continue

        # Identifiers / Keywords
        if ch.isalpha() or ch == "_":
            j = i + 1
            while j < n and (src[j].isalnum() or src[j] == "_"):
                j += 1
            word = src[i:j]
            kind = "kw" if word in LUAU_KEYWORDS else "ident"
            tokens.append(Token(kind, word, i))
            i = j
            continue

        # Multi-char operators
        matched = False
        for op in MULTI_OPS:
            if src.startswith(op, i):
                tokens.append(Token("op", op, i))
                i += len(op)
                matched = True
                break
        if matched:
            continue

        # Single-char punct / operator
        if ch in SINGLE_PUNCTS:
            kind = "op" if ch in "+-*/%^#<>=~" else "punct"
            tokens.append(Token(kind, ch, i))
            i += 1
            continue

        # Unknown byte fallback
        tokens.append(Token("punct", ch, i))
        i += 1

    return tokens


def strip_trivia(tokens: list[Token]) -> list[Token]:
    return [t for t in tokens if t.kind not in ("ws", "nl", "comment")]


def detokenize(tokens: list[Token]) -> str:
    return "".join(t.text for t in tokens)


# =============================================================================
# Literal Encoding / Decoding Helpers
# =============================================================================

_ESCAPE_MAP = {
    "a": "\a",
    "b": "\b",
    "f": "\f",
    "n": "\n",
    "r": "\r",
    "t": "\t",
    "v": "\v",
    "\\": "\\",
    '"': '"',
    "'": "'",
    "\n": "\n",
}


def decode_lua_string_token(tok: Token) -> str | None:
    text = tok.text
    if tok.kind == "lstring":
        lb = _match_long_bracket(text, 0)
        if lb is None:
            return None
        eq, _ = lb
        open_len = 2 + eq
        close_len = 2 + eq
        if len(text) < open_len + close_len:
            return None
        body = text[open_len:-close_len]
        if body.startswith("\r\n"):
            body = body[2:]
        elif body.startswith("\n"):
            body = body[1:]
        return body

    if tok.kind != "string" or len(text) < 2:
        return None
    quote = text[0]
    if text[-1] != quote:
        return None
    inner = text[1:-1]
    out: list[str] = []
    i = 0
    n = len(inner)
    while i < n:
        ch = inner[i]
        if ch != "\\":
            out.append(ch)
            i += 1
            continue
        if i + 1 >= n:
            return None
        nxt = inner[i + 1]
        if nxt in _ESCAPE_MAP:
            out.append(_ESCAPE_MAP[nxt])
            i += 2
        elif nxt == "\r":
            i += 3 if (i + 2 < n and inner[i + 2] == "\n") else 2
            out.append("\n")
        elif nxt == "z":
            i += 2
            while i < n and inner[i] in " \t\r\n\v\f":
                i += 1
        elif nxt == "x":
            if i + 3 < n and all(c in "0123456789abcdefABCDEF" for c in inner[i + 2 : i + 4]):
                out.append(chr(int(inner[i + 2 : i + 4], 16)))
                i += 4
            else:
                return None
        elif nxt == "u" and i + 2 < n and inner[i + 2] == "{":
            close = inner.find("}", i + 3)
            if close == -1:
                return None
            hex_part = inner[i + 3 : close].replace("_", "")
            try:
                cp = int(hex_part, 16)
                out.append(chr(cp))
            except ValueError:
                return None
            i = close + 1
        elif nxt.isdigit():
            j = i + 1
            while j < n and j < i + 4 and inner[j].isdigit():
                j += 1
            val = int(inner[i + 1 : j])
            if val > 255:
                return None
            out.append(chr(val))
            i = j
        else:
            out.append(nxt)
            i += 2
    return "".join(out)


def encode_lua_string(s: str) -> str:
    parts: list[str] = ['"']
    for ch in s:
        code = ord(ch)
        if ch == "\\":
            parts.append("\\\\")
        elif ch == '"':
            parts.append('\\"')
        elif ch == "\n":
            parts.append("\\n")
        elif ch == "\r":
            parts.append("\\r")
        elif ch == "\t":
            parts.append("\\t")
        elif 0x20 <= code <= 0x7E:
            parts.append(ch)
        elif code < 256:
            parts.append(f"\\{code:03d}")
        else:
            parts.append(ch)
    parts.append('"')
    return "".join(parts)


def parse_lua_number(text: str) -> int | float | None:
    clean = text.replace("_", "")
    try:
        if clean.startswith(("0b", "0B")):
            return int(clean[2:], 2)
        if clean.startswith(("0x", "0X")):
            if "p" in clean.lower():
                return float.fromhex(clean)
            return int(clean, 16)
        if "." in clean or "e" in clean.lower():
            val = float(clean)
            if math.isfinite(val):
                return val
            return None
        return int(clean, 10)
    except ValueError:
        return None


def format_lua_number(v: int | float) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if v.is_integer() and abs(v) < 2**53:
        return str(int(v))
    return repr(v)


def is_valid_ident(name: str) -> bool:
    return bool(re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", name)) and name not in LUAU_KEYWORDS


def _to_u32(val: int | float) -> int:
    return int(val) & 0xFFFFFFFF


def _to_i32(val: int | float) -> int:
    u = int(val) & 0xFFFFFFFF
    return u - 0x100000000 if u >= 0x80000000 else u


# =============================================================================
# Obfuscator Detection / Fingerprinting
# =============================================================================

@dataclass
class DetectionResult:
    obfuscators: list[str]
    confidence: str  # 'high', 'medium', 'low', 'none'
    signatures: list[str]
    is_vm_obfuscated: bool
    extracted_strings: list[str] = field(default_factory=list)


def detect_obfuscator(source: str) -> DetectionResult:
    sigs: list[str] = []
    obfs: list[str] = []
    vm_obf = False

    def add(obf: str, sig: str, is_vm: bool = False) -> None:
        nonlocal vm_obf
        if obf not in obfs:
            obfs.append(obf)
        if sig not in sigs:
            sigs.append(sig)
        if is_vm:
            vm_obf = True

    # Luraph signatures
    if re.search(r"Luraph\s+Obfuscator|protected\s+using\s+Luraph|Luraph\s+v\d+", source, re.I):
        add("Luraph", "Luraph header/watermark", True)
    if re.search(r"\bLPH_(?:NO_VIRTUALIZE|JIT(?:_MAX|_ULTRA)?|ENCSTR|ENCNUM|CRASH|OBFUSCATED|NO_UPVALUES)\b", source):
        add("Luraph", "LPH_* macro markers", False)
    if re.search(r"local\s+\w+\s*=\s*coroutine\.wrap\s*\(", source) and re.search(r"string\.unpack\s*\(", source) and len(source) > 2000:
        if len(source.splitlines()) <= 15:
            add("Luraph", "coroutine.wrap + string.unpack compact VM signature", True)

    # PSU signatures
    if re.search(r"Obfuscated\s+using\s+PSU|PSU\s+Obfuscator", source, re.I) or "PSU|" in source:
        add("PSU", "PSU watermark/chunk prefix", True)

    # MoonVeil (v1.4.x) signatures
    mv_ver = re.search(r"MoonVeil(?:\s+Obfuscator)?\s+v?([\d.]+)", source, re.I)
    if mv_ver:
        add("MoonVeil", f"MoonVeil v{mv_ver.group(1)} watermark", False)
    if re.search(r"local\s+[\w,\s]+=\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)(?:\s*,\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)){3}", source):
        add("MoonVeil", "MoonVeil chunk prologue (type/getmetatable/pairs/bit32.bxor)", False)
    if re.search(r"(?:=\s*\(function|local\s+function\s+[A-Za-z_]\w*)\s*\(\s*([A-Za-z_]\w*)\s*,\s*([A-Za-z_]\w*)\s*\)\s*\1\s*=\s*([A-Za-z_]\w*)\s*\(\s*\1\s*\)", source):
        add("MoonVeil", "MoonVeil VM entry pattern", True)

    # Moonsec (v2/v3) signatures
    if re.search(r"MoonSec\s*(?:V[23])?|protected\s+by\s+MoonSec", source, re.I):
        add("Moonsec", "Moonsec watermark", True)
    if (
        re.search(r"function\s+\w+\s*\(\s*\w+\s*,\s*\w+\s*,\s*\w+\s*\)", source)
        and re.search(r"getfenv", source)
        and re.search(r"tonumber|bit32|bit\.", source)
        and re.search(r"\\0?\d{2,3}", source)
        and len(source.splitlines()) <= 8
        and len(source) > 3000
    ):
        add("Moonsec/IronBrew-style VM", "compact multi-escape getfenv VM pattern", True)

    # IronBrew2 / AztupBrew signatures
    if re.search(r"IronBrew|AztupBrew|IB_INLINING|LightWyn", source, re.I):
        add("IronBrew2", "IronBrew2/AztupBrew marker", True)
    ib_helpers = sum(
        1
        for kw in ("gBits8", "gBits16", "gBits32", "gBit", "gString", "gFloat", "BitXOR", "InstrPoint")
        if re.search(rf"\b{kw}\b", source)
    )
    if ib_helpers >= 2 or (
        re.search(r"BitXOR", source) and re.search(r"while\s+true\s+do", source) and re.search(r"Inst\[", source)
    ):
        add("IronBrew2", f"IronBrew2 VM deserializer helpers ({ib_helpers} matched)", True)
    else:
        try:
            from deobfuscators.ib2.ib2_deobf import detect_ib2
            if detect_ib2(source):
                add("IronBrew2", "IronBrew2 base-36 LZW / reader signature", True)
        except Exception:
            pass
    if (
        "IronBrew2" not in obfs
        and len(source) > 1500
        and re.search(r"string\.byte", source[:2048])
        and re.search(r"string\.char", source[:2048])
        and re.search(r"math\.ldexp", source[:2048])
        and re.search(r"getfenv", source[:2048])
    ):
        add("IronBrew2", "IronBrew2 stripped deserializer signature", True)

    # Prometheus signatures
    if re.search(r"protected\s+(?:with|using)\s+Prometheus|Prometheus\s+Obfuscator", source, re.I):
        add("Prometheus", "Prometheus watermark", True)
    if re.search(r"local\s+v\d+\s*=\s*\{", source) and re.search(r"for\s+v\d+\s*=\s*1\s*,\s*#v\d+", source):
        add("Prometheus", "Prometheus array-shuffle/VM pattern (v0/v1 loops)", False)
    if re.search(r'^return\s*\(\s*function\s*\(\s*\.\.\.\s*\)\s*local\s+[A-Za-z_]\w*\s*=\s*\{\s*"\\[0-9]{3}', source[:512]):
        add("Prometheus", "Prometheus escaped string-pool header", True)

    # Voltfuscator signatures
    if re.search(r"Voltfuscator\s+v?[\d.]+", source, re.I) or (
        "% 65521" in source[:32768] and "% 2147483647" in source[:32768]
    ):
        add("Voltfuscator", "Voltfuscator header/LCG record decoder", True)

    # wYnFuscate signatures
    if "wYnFuscate" in source or "wynfuscate" in source.lower():
        add("wYnFuscate", "wYnFuscate watermark/signature", True)

    # Boronide / Centurion / Fulcrum / SynapseXen signatures
    if re.search(r"Boronide", source, re.I):
        add("Boronide", "Boronide watermark", True)
    if re.search(r"Centurion\s*v?[\d.]+|obfuscated\s+using\s+Centurion", source, re.I):
        add("Centurion", "Centurion watermark", True)
    if re.search(r"Fulcrum", source, re.I) and len(source) > 1000:
        add("Fulcrum", "Fulcrum marker", True)
    if re.search(r"Synapse\s*Xen|SynapseXen", source, re.I):
        add("SynapseXen", "SynapseXen watermark", True)

    # Luraph VM table shape without header
    if "Luraph" not in obfs and len(source) > 1500 and "return setmetatable({" in source[:65536]:
        if re.search(r"\[\d+\]=(?:bit32|buffer|string|table|math)\.\w+", source[:65536]):
            add("Luraph", "Luraph VM dispatch table signature", True)

    # 77fuscator signatures
    if re.search(r"77fuscator|77f\b", source, re.I) or (
        re.search(r"BitXOR|bxor", source) and re.search(r"function\s+\w+\(\)\s*local\s+\w+\s*=\s*\w+\(", source) and re.search(r'\\[0-9]{1,3}', source)
        and "while true do" in source and "LightWyn" not in source and len(source) > 1500
    ):
        try:
            from deobfuscators.f77.deobf77 import detect_77
            if detect_77(source):
                add("77fuscator", "77fuscator XOR/LZ77 VM signature", True)
        except Exception:
            if re.search(r"77fuscator", source, re.I):
                add("77fuscator", "77fuscator marker", True)

    # Hercules signatures
    if re.search(r"Hercules\s+Obfuscator|Protected\s+by\s+Hercules", source, re.I):
        add("Hercules", "Hercules watermark", True)

    # Clyde signatures
    if "clydeprotection" in source.lower() or (re.search(r'local\s+_\w+=\(""\)\["\\99\\104', source) and re.search(r'\["\\98\\121\\116\\101"\]', source)):
        add("Clyde", "Clyde protection signature", True)

    # Ironveil signatures
    if "Ironveil" in source or (re.search(r'\["[A-Za-z0-9+/=]{16,}"\]', source) and "[10]=((" in source and "[11]=((" in source):
        add("Ironveil", "Ironveil constant-shuffle signature", True)

    # SnowVeil signatures
    if "SnowVeil" in source or ("bit32.bxor" in source and "2779993861" in source):
        add("SnowVeil", "SnowVeil checksum/VM signature", True)

    # Arcway signatures
    if "Arcway" in source or (re.search(r"if\s+\w+\(\w+\)\s*~=\s*\d{6,12}\s+then\s+error", source) and re.search(r"\*\s*37\s*\+", source)):
        add("Arcway", "Arcway permutation/adler signature", True)

    # Luau VM v3 signatures
    if re.search(r"luau\s*vm\s*v3", source, re.I) or ("vm_package" in source and "manifest" in source):
        add("LuauVMv3", "Luau VM v3 container signature", True)

    # WeAreDevs / LuaObfuscator / generic obfuscators
    if re.search(r"wearedevs\.net/obfuscator|WeAreDevs", source, re.I):
        add("WeAreDevs", "WeAreDevs obfuscator watermark", False)
    if re.search(r"LuaObfuscator\.com|LuaObfuscator", source, re.I) or "LOL!" in source[:4096]:
        add("LuaObfuscator", "LuaObfuscator watermark/VM header", "LOL!" in source[:4096])

    # Generic heuristics: heavy confusables / escapes / string.char / loadstring
    if re.search(r"\b[Il1]{8,}\b", source):
        sigs.append("confusable I/l/1 identifiers")
        if not obfs:
            obfs.append("Generic (confusable VM/obfuscator)")
    if re.search(r"(?:\\\d{3}){8,}|(?:\\x[0-9a-fA-F]{2}){8,}", source):
        sigs.append("encoded byte-escape strings")
        if not obfs:
            obfs.append("Generic (encoded strings)")
    if re.search(r"\b(?:loadstring|load)\s*\(", source) and re.search(r"string\.char\s*\(|base64", source):
        sigs.append("packed loadstring/load wrapper")
        if not obfs:
            obfs.append("Generic (packed loader)")

    if not obfs:
        confidence = "none"
    elif len(sigs) >= 2 or any("watermark" in s.lower() or "macro" in s.lower() or "deserializer" in s.lower() for s in sigs):
        confidence = "high"
    elif vm_obf or len(sigs) == 1:
        confidence = "medium"
    else:
        confidence = "low"

    return DetectionResult(
        obfuscators=obfs,
        confidence=confidence,
        signatures=sigs,
        is_vm_obfuscated=vm_obf,
    )


# =============================================================================
# Expression / Call Helpers on Non-Trivia Tokens
# =============================================================================

def _find_matching(tokens: list[Token], open_idx: int, open_ch: str, close_ch: str) -> int | None:
    depth = 0
    n = len(tokens)
    for i in range(open_idx, n):
        t = tokens[i]
        if t.kind == "punct":
            if t.text == open_ch:
                depth += 1
            elif t.text == close_ch:
                depth -= 1
                if depth == 0:
                    return i
    return None


def _split_top_args(tokens: list[Token], start: int, end: int) -> list[list[Token]]:
    if start >= end:
        return []
    args: list[list[Token]] = []
    cur: list[Token] = []
    pdepth = 0
    bdepth = 0
    cdepth = 0
    for i in range(start, end):
        t = tokens[i]
        if t.kind == "punct":
            if t.text == "(":
                pdepth += 1
            elif t.text == ")":
                pdepth -= 1
            elif t.text == "[":
                bdepth += 1
            elif t.text == "]":
                bdepth -= 1
            elif t.text == "{":
                cdepth += 1
            elif t.text == "}":
                cdepth -= 1
            elif t.text == "," and pdepth == 0 and bdepth == 0 and cdepth == 0:
                args.append(cur)
                cur = []
                continue
        cur.append(t)
    args.append(cur)
    return args


def _eval_literal_token(tok: Token) -> tuple[bool, Any]:
    if tok.kind == "number":
        v = parse_lua_number(tok.text)
        return (v is not None, v)
    if tok.kind in ("string", "lstring"):
        s = decode_lua_string_token(tok)
        return (s is not None, s)
    if tok.kind == "kw":
        if tok.text == "true":
            return (True, True)
        if tok.text == "false":
            return (True, False)
        if tok.text == "nil":
            return (True, None)
    return (False, None)


def _value_to_token(val: Any) -> Token | None:
    if val is None:
        return Token("kw", "nil")
    if isinstance(val, bool):
        return Token("kw", "true" if val else "false")
    if isinstance(val, (int, float)):
        if isinstance(val, float) and not math.isfinite(val):
            return None
        return Token("number", format_lua_number(val))
    if isinstance(val, str):
        return Token("string", encode_lua_string(val))
    return None


# =============================================================================
# Pass 1: Decode String Escapes & Unwrap LPH_* Compile Macros
# =============================================================================

def _pass_decode_strings(tokens: list[Token]) -> tuple[list[Token], bool]:
    changed = False
    out: list[Token] = []
    for tok in tokens:
        if tok.kind == "string" and ("\\" in tok.text):
            decoded = decode_lua_string_token(tok)
            if decoded is not None:
                # Re-encode cleanly if it has numeric/hex escapes that decode to readable text
                if re.search(r"\\(?:x[0-9a-fA-F]{2}|\d{1,3}|u\{[0-9a-fA-F_]+\})", tok.text):
                    re_enc = encode_lua_string(decoded)
                    if re_enc != tok.text:
                        out.append(Token("string", re_enc, tok.pos))
                        changed = True
                        continue
        out.append(tok)
    return out, changed


def _pass_unwrap_lph_macros(nt: list[Token]) -> tuple[list[Token], bool]:
    """Unwrap Luraph LPH_NO_VIRTUALIZE/LPH_JIT*/LPH_ENCSTR/LPH_ENCNUM macros."""
    changed = False
    out: list[Token] = []
    i = 0
    n = len(nt)
    unwrap_single = {
        "LPH_NO_VIRTUALIZE",
        "LPH_JIT",
        "LPH_JIT_MAX",
        "LPH_JIT_ULTRA",
        "LPH_NO_UPVALUES",
        "LPH_ENCSTR",
        "LPH_ENCNUM",
    }
    while i < n:
        t = nt[i]
        # Skip wrapping macro calls where prev token is `.` or `:` or preceded by `function`
        prev = out[-1] if out else None
        is_decl = prev is not None and prev.kind == "kw" and prev.text == "function"
        is_member = prev is not None and prev.kind == "punct" and prev.text in (".", ":")
        if (
            t.kind == "ident"
            and t.text in unwrap_single
            and not is_decl
            and not is_member
            and i + 1 < n
            and nt[i + 1].kind == "punct"
            and nt[i + 1].text == "("
        ):
            close = _find_matching(nt, i + 1, "(", ")")
            if close is not None:
                # Replace LPH_XXX(inner) with (inner) — or bare inner if single expr/function
                args = _split_top_args(nt, i + 2, close)
                if len(args) == 1 and args[0]:
                    inner = args[0]
                    if inner[0].kind == "kw" and inner[0].text == "function":
                        out.extend(inner)
                    elif len(inner) == 1 and inner[0].kind in ("string", "lstring", "number", "kw", "ident"):
                        out.extend(inner)
                    else:
                        out.append(Token("punct", "("))
                        out.extend(inner)
                        out.append(Token("punct", ")"))
                    changed = True
                    i = close + 1
                    continue
        out.append(t)
        i += 1
    return out, changed


# =============================================================================
# Pass 2: Member Indexing (`a["Prop"]` -> `a.Prop`) & Constant/Call Folding
# =============================================================================

def _pass_normalize_indexing(nt: list[Token]) -> tuple[list[Token], bool]:
    changed = False
    out: list[Token] = []
    i = 0
    n = len(nt)
    while i < n:
        if (
            i + 3 < n
            and nt[i].kind == "punct"
            and nt[i].text == "["
            and nt[i + 1].kind in ("string", "lstring")
            and nt[i + 2].kind == "punct"
            and nt[i + 2].text == "]"
        ):
            # Must be postfix indexing (not table constructor `{ ["a"] = 1 }` or after `=` / `,` / `{`)
            prev = out[-1] if out else None
            if prev is not None and (
                prev.kind == "ident"
                or (prev.kind == "punct" and prev.text in (")", "]"))
            ):
                key = decode_lua_string_token(nt[i + 1])
                if key is not None and is_valid_ident(key):
                    out.append(Token("punct", "."))
                    out.append(Token("ident", key))
                    changed = True
                    i += 3
                    continue
        out.append(nt[i])
        i += 1
    return out, changed


def _eval_builtin_call(fn_path: str, args: list[list[Token]]) -> tuple[bool, Any]:
    """Safely evaluate pure constant calls like string.char, table.concat, bit32.*, base64."""
    lit_args: list[Any] = []
    if fn_path != "table.concat":
        for a in args:
            if len(a) != 1:
                return (False, None)
            ok, v = _eval_literal_token(a[0])
            if not ok:
                return (False, None)
            lit_args.append(v)

    if fn_path == "string.char":
        if not lit_args:
            return (False, None)
        chars: list[str] = []
        for v in lit_args:
            if not isinstance(v, (int, float)) or isinstance(v, bool):
                return (False, None)
            iv = int(v)
            if iv != v or iv < 0 or iv > 255:
                return (False, None)
            chars.append(chr(iv))
        return (True, "".join(chars))

    if fn_path == "string.byte" and 1 <= len(lit_args) <= 3:
        s = lit_args[0]
        if not isinstance(s, str):
            return (False, None)
        if len(lit_args) == 1:
            return (True, ord(s[0])) if s else (False, None)
        if len(lit_args) == 2 and isinstance(lit_args[1], (int, float)):
            idx = int(lit_args[1])
            if idx < 0:
                idx = len(s) + idx + 1
            if 1 <= idx <= len(s):
                return (True, ord(s[idx - 1]))
        return (False, None)

    if fn_path == "string.len" and len(lit_args) == 1 and isinstance(lit_args[0], str):
        return (True, len(lit_args[0]))

    if fn_path == "string.reverse" and len(lit_args) == 1 and isinstance(lit_args[0], str):
        return (True, lit_args[0][::-1])

    if fn_path == "string.lower" and len(lit_args) == 1 and isinstance(lit_args[0], str):
        return (True, lit_args[0].lower())

    if fn_path == "string.upper" and len(lit_args) == 1 and isinstance(lit_args[0], str):
        return (True, lit_args[0].upper())

    if fn_path == "tonumber" and len(lit_args) in (1, 2):
        val = lit_args[0]
        base = int(lit_args[1]) if len(lit_args) == 2 and isinstance(lit_args[1], (int, float)) else 10
        if isinstance(val, (int, float)) and not isinstance(val, bool) and len(lit_args) == 1:
            return (True, val)
        if isinstance(val, str) and 2 <= base <= 36:
            try:
                return (True, int(val.strip(), base))
            except ValueError:
                if base == 10:
                    try:
                        f = float(val.strip())
                        if math.isfinite(f):
                            return (True, f)
                    except ValueError:
                        pass
        return (False, None)

    if fn_path == "tostring" and len(lit_args) == 1:
        v = lit_args[0]
        if v is None:
            return (True, "nil")
        if isinstance(v, bool):
            return (True, "true" if v else "false")
        if isinstance(v, (int, float)):
            return (True, format_lua_number(v))
        if isinstance(v, str):
            return (True, v)
        return (False, None)

    if fn_path in ("base64_decode", "base64decode", "crypt.base64decode", "crypt.base64.decode") and len(lit_args) == 1:
        if isinstance(lit_args[0], str):
            try:
                raw = base64.b64decode(lit_args[0].encode("ascii"), validate=False)
                text = raw.decode("utf-8")
                if all(0x20 <= ord(c) <= 0x7E or c in "\n\r\t" for c in text):
                    return (True, text)
            except Exception:
                return (False, None)
        return (False, None)

    if fn_path in ("base64_encode", "base64encode", "crypt.base64encode", "crypt.base64.encode") and len(lit_args) == 1:
        if isinstance(lit_args[0], str):
            return (True, base64.b64encode(lit_args[0].encode("utf-8")).decode("ascii"))
        return (False, None)

    if fn_path == "table.concat" and 1 <= len(args) <= 4:
        tbl_toks = args[0]
        if len(tbl_toks) >= 2 and tbl_toks[0].text == "{" and tbl_toks[-1].text == "}":
            sep = ""
            if len(args) >= 2:
                if len(args[1]) != 1:
                    return (False, None)
                ok_sep, sep_v = _eval_literal_token(args[1][0])
                if not ok_sep or not isinstance(sep_v, (str, int, float)) or isinstance(sep_v, bool):
                    return (False, None)
                sep = format_lua_number(sep_v) if isinstance(sep_v, (int, float)) else sep_v
            elems = _split_top_args(tbl_toks, 1, len(tbl_toks) - 1)
            strs: list[str] = []
            for e in elems:
                if not e:
                    continue
                if len(e) != 1:
                    return (False, None)
                ok_e, ev = _eval_literal_token(e[0])
                if not ok_e or not isinstance(ev, (str, int, float)) or isinstance(ev, bool):
                    return (False, None)
                strs.append(format_lua_number(ev) if isinstance(ev, (int, float)) else ev)
            start_i = 1
            end_i = len(strs)
            if len(args) >= 3:
                if len(args[2]) != 1:
                    return (False, None)
                ok_s, sv = _eval_literal_token(args[2][0])
                if not ok_s or not isinstance(sv, (int, float)) or isinstance(sv, bool):
                    return (False, None)
                start_i = int(sv)
            if len(args) == 4:
                if len(args[3]) != 1:
                    return (False, None)
                ok_en, env = _eval_literal_token(args[3][0])
                if not ok_en or not isinstance(env, (int, float)) or isinstance(env, bool):
                    return (False, None)
                end_i = int(env)
            if start_i < 1 or end_i > len(strs):
                return (False, None)
            if start_i > end_i:
                return (True, "")
            return (True, sep.join(strs[start_i - 1 : end_i]))
        return (False, None)

    # Numeric math / bit32 / bit functions
    if all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in lit_args):
        if fn_path == "math.abs" and len(lit_args) == 1:
            return (True, abs(lit_args[0]))
        if fn_path == "math.floor" and len(lit_args) == 1:
            return (True, math.floor(lit_args[0]))
        if fn_path == "math.ceil" and len(lit_args) == 1:
            return (True, math.ceil(lit_args[0]))

        if fn_path in ("bit32.band", "bit.band") and lit_args:
            acc = _to_u32(lit_args[0])
            for v in lit_args[1:]:
                acc &= _to_u32(v)
            return (True, acc)
        if fn_path in ("bit32.bor", "bit.bor") and lit_args:
            acc = _to_u32(lit_args[0])
            for v in lit_args[1:]:
                acc |= _to_u32(v)
            return (True, acc)
        if fn_path in ("bit32.bxor", "bit.bxor") and lit_args:
            acc = _to_u32(lit_args[0])
            for v in lit_args[1:]:
                acc ^= _to_u32(v)
            return (True, acc)
        if fn_path in ("bit32.bnot", "bit.bnot") and len(lit_args) == 1:
            v = (~_to_u32(lit_args[0])) & 0xFFFFFFFF
            return (True, _to_i32(v) if fn_path == "bit.bnot" else v)
        if fn_path in ("bit32.lshift", "bit.lshift") and len(lit_args) == 2:
            sh = int(lit_args[1]) & 31
            v = (_to_u32(lit_args[0]) << sh) & 0xFFFFFFFF
            return (True, _to_i32(v) if fn_path == "bit.lshift" else v)
        if fn_path in ("bit32.rshift", "bit.rshift") and len(lit_args) == 2:
            sh = int(lit_args[1]) & 31
            v = _to_u32(lit_args[0]) >> sh
            return (True, _to_i32(v) if fn_path == "bit.rshift" else v)
        if fn_path in ("bit32.arshift", "bit.arshift") and len(lit_args) == 2:
            sh = int(lit_args[1]) & 31
            v = (_to_i32(lit_args[0]) >> sh) & 0xFFFFFFFF
            return (True, _to_i32(v) if fn_path == "bit.arshift" else v)
        if fn_path in ("bit32.lrotate", "bit.rol") and len(lit_args) == 2:
            sh = int(lit_args[1]) & 31
            u = _to_u32(lit_args[0])
            v = ((u << sh) | (u >> ((32 - sh) & 31))) & 0xFFFFFFFF
            return (True, _to_i32(v) if fn_path == "bit.rol" else v)
        if fn_path in ("bit32.rrotate", "bit.ror") and len(lit_args) == 2:
            sh = int(lit_args[1]) & 31
            u = _to_u32(lit_args[0])
            v = ((u >> sh) | (u << ((32 - sh) & 31))) & 0xFFFFFFFF
            return (True, _to_i32(v) if fn_path == "bit.ror" else v)
        if fn_path == "bit.tobit" and len(lit_args) == 1:
            return (True, _to_i32(lit_args[0]))

    return (False, None)


def _bin_precedence(op: str) -> int:
    if op == "^":
        return 8
    if op in ("*", "/", "//", "%"):
        return 6
    if op in ("+", "-"):
        return 5
    if op == "..":
        return 4
    if op in ("<", "<=", ">", ">=", "~=", "=="):
        return 3
    if op == "and":
        return 2
    if op == "or":
        return 1
    return 0


def _eval_binary(op: str, a: Any, b: Any) -> tuple[bool, Any]:
    if op == "..":
        sa = format_lua_number(a) if isinstance(a, (int, float)) and not isinstance(a, bool) else a
        sb = format_lua_number(b) if isinstance(b, (int, float)) and not isinstance(b, bool) else b
        if isinstance(sa, str) and isinstance(sb, str):
            return (True, sa + sb)
        return (False, None)

    if op == "==":
        if type(a) is type(b) or (isinstance(a, (int, float)) and not isinstance(a, bool) and isinstance(b, (int, float)) and not isinstance(b, bool)):
            return (True, a == b)
        return (True, False)
    if op == "~=":
        if type(a) is type(b) or (isinstance(a, (int, float)) and not isinstance(a, bool) and isinstance(b, (int, float)) and not isinstance(b, bool)):
            return (True, a != b)
        return (True, True)

    if isinstance(a, (int, float)) and not isinstance(a, bool) and isinstance(b, (int, float)) and not isinstance(b, bool):
        if op == "+":
            return (True, a + b)
        if op == "-":
            return (True, a - b)
        if op == "*":
            return (True, a * b)
        if op == "/" and b != 0:
            res = a / b
            return (True, int(res) if res.is_integer() and isinstance(a, int) and isinstance(b, int) and a % b == 0 else res)
        if op == "//" and b != 0:
            return (True, a // b)
        if op == "%" and b != 0:
            return (True, a % b)
        if op == "^" and abs(b) <= 64 and abs(a) <= 10000:
            try:
                res = a**b
                if isinstance(res, (int, float)) and math.isfinite(res):
                    return (True, res)
            except Exception:
                return (False, None)
        if op == "<":
            return (True, a < b)
        if op == "<=":
            return (True, a <= b)
        if op == ">":
            return (True, a > b)
        if op == ">=":
            return (True, a >= b)

    if isinstance(a, str) and isinstance(b, str):
        if op == "<":
            return (True, a < b)
        if op == "<=":
            return (True, a <= b)
        if op == ">":
            return (True, a > b)
        if op == ">=":
            return (True, a >= b)

    if op == "and":
        truthy = a is not None and a is not False
        return (True, b if truthy else a)
    if op == "or":
        truthy = a is not None and a is not False
        return (True, a if truthy else b)

    return (False, None)


def _pass_fold_calls_and_constants(nt: list[Token]) -> tuple[list[Token], bool]:
    changed = False

    # 1. Pure builtin calls: a.b(...) or fn(...)
    out: list[Token] = []
    i = 0
    n = len(nt)
    while i < n:
        # Match ident(.ident)* ( args )
        if nt[i].kind == "ident":
            prev = out[-1] if out else None
            is_member_rhs = prev is not None and prev.kind == "punct" and prev.text in (".", ":")
            is_fn_decl = prev is not None and prev.kind == "kw" and prev.text == "function"
            if not is_member_rhs and not is_fn_decl:
                j = i + 1
                parts = [nt[i].text]
                while j + 1 < n and nt[j].kind == "punct" and nt[j].text == "." and nt[j + 1].kind == "ident":
                    parts.append(nt[j + 1].text)
                    j += 2
                if j < n and nt[j].kind == "punct" and nt[j].text == "(":
                    close = _find_matching(nt, j, "(", ")")
                    if close is not None:
                        # Ensure call is not immediately followed by `=` or `(`/`:` assignment shenanigans
                        fn_path = ".".join(parts)
                        args = _split_top_args(nt, j + 1, close)
                        ok, val = _eval_builtin_call(fn_path, args)
                        if ok:
                            new_tok = _value_to_token(val)
                            if new_tok is not None:
                                nxt_after = nt[close + 1] if close + 1 < n else None
                                needs_parens = (
                                    new_tok.kind in ("string", "lstring", "number", "kw")
                                    and nxt_after is not None
                                    and nxt_after.text in (".", ":", "[", "(")
                                )
                                if needs_parens:
                                    out.append(Token("punct", "("))
                                    out.append(new_tok)
                                    out.append(Token("punct", ")"))
                                else:
                                    out.append(new_tok)
                                changed = True
                                i = close + 1
                                continue
        out.append(nt[i])
        i += 1
    nt = out

    # 2. Unary operators (-num, not lit, #"str")
    out2: list[Token] = []
    i = 0
    n = len(nt)
    while i < n:
        if i + 1 < n:
            prev = out2[-1] if out2 else None
            is_unary_ctx = prev is None or (
                prev.kind == "op"
                or (prev.kind == "punct" and prev.text in ("(", "[", "{", ",", ";", ":"))
                or (prev.kind == "kw" and prev.text in ("return", "local", "if", "elseif", "while", "until", "and", "or", "not", "then", "do", "in", "else"))
            )
            if is_unary_ctx and nt[i].kind in ("op", "kw"):
                ok, v = _eval_literal_token(nt[i + 1])
                if ok:
                    nxt = nt[i + 2] if i + 2 < n else None
                    # Do not negate if followed by ^ (higher precedence than unary -)
                    if nt[i].text == "-" and isinstance(v, (int, float)) and not isinstance(v, bool) and (nxt is None or nxt.text != "^"):
                        new_tok = _value_to_token(-v)
                        if new_tok is not None:
                            out2.append(new_tok)
                            changed = True
                            i += 2
                            continue
                    if nt[i].text == "not":
                        truthy = v is not None and v is not False
                        out2.append(Token("kw", "false" if truthy else "true"))
                        changed = True
                        i += 2
                        continue
                    if nt[i].text == "#" and isinstance(v, str):
                        out2.append(Token("number", str(len(v))))
                        changed = True
                        i += 2
                        continue
        out2.append(nt[i])
        i += 1
    nt = out2

    # 3. Binary operators respecting operator precedence & associativity
    out3: list[Token] = []
    i = 0
    n = len(nt)
    while i < n:
        if i + 2 < n and nt[i + 1].text in (
            "+", "-", "*", "/", "//", "%", "^", "..", "<", "<=", ">", ">=", "==", "~=", "and", "or"
        ):
            ok_a, va = _eval_literal_token(nt[i])
            ok_b, vb = _eval_literal_token(nt[i + 2])
            if ok_a and ok_b:
                op = nt[i + 1].text
                prec = _bin_precedence(op)
                prev = out3[-1] if out3 else None
                nxt = nt[i + 3] if i + 3 < n else None
                prev_op = prev.text if prev is not None and prev.text in (
                    "+", "-", "*", "/", "//", "%", "^", "..", "<", "<=", ">", ">=", "==", "~=", "and", "or", "#"
                ) else None
                # Also skip LHS if `a = 1 + 2`? No, `=` has prec 0, so safe! Skip unary `-`/`not` on left if tighter than `-`/`not` (unary is prec 7, only `^` is higher)
                left_prec = 7 if prev_op in ("not", "#") or (prev_op == "-" and (len(out3) < 2 or out3[-2].text in ("(", "[", "{", ",", "=", "return"))) else (_bin_precedence(prev_op) if prev_op else 0)
                right_prec = _bin_precedence(nxt.text) if nxt is not None else 0
                is_right_assoc = op in ("^", "..")
                left_ok = (prec > left_prec) or (prec == left_prec and is_right_assoc)
                right_ok = (prec > right_prec) or (prec == right_prec and not is_right_assoc)
                if prev is not None and prev.text in (".", ":"):
                    left_ok = False
                if nxt is not None and nxt.text in (".", ":", "[", "("):
                    right_ok = False
                if left_ok and right_ok:
                    ok_res, res = _eval_binary(op, va, vb)
                    if ok_res:
                        new_tok = _value_to_token(res)
                        if new_tok is not None:
                            out3.append(new_tok)
                            changed = True
                            i += 3
                            continue
        out3.append(nt[i])
        i += 1
    nt = out3

    # 4. Strip redundant parentheses around single scalar literals: `(42)` -> `42`
    out4: list[Token] = []
    i = 0
    n = len(nt)
    while i < n:
        if (
            i + 2 < n
            and nt[i].kind == "punct"
            and nt[i].text == "("
            and nt[i + 2].kind == "punct"
            and nt[i + 2].text == ")"
            and nt[i + 1].kind in ("number", "string", "lstring", "kw")
            and nt[i + 1].text in ("true", "false", "nil", nt[i + 1].text)
        ):
            # Preserve `(fn)(...)` / `("abc"):upper()` / `foo("a")`!
            prev = out4[-1] if out4 else None
            nxt = nt[i + 3] if i + 3 < n else None
            prev_calls = prev is not None and (prev.kind in ("ident", "string", "lstring") or (prev.kind == "punct" and prev.text in (")", "]")))
            nxt_chains = nxt is not None and nxt.kind == "punct" and nxt.text in ("(", "[", ".", ":")
            if not prev_calls and not nxt_chains and nt[i + 1].kind in ("number", "string", "lstring", "kw"):
                out4.append(nt[i + 1])
                changed = True
                i += 3
                continue
        out4.append(nt[i])
        i += 1

    return out4, changed


# =============================================================================
# Pass 3: Prometheus/WeAreDevs Constant Table & Array-Rotation Decoding + Inlining
# =============================================================================

def _pass_decode_rotated_arrays_and_inline_const_tables(nt: list[Token]) -> tuple[list[Token], bool]:
    """Safely rotate literal array pools (Prometheus/WeAreDevs style) and inline immutable constant tables."""
    changed = False
    n = len(nt)

    # Step A: Recognize simple `local T = { lit1, lit2, ... }` followed directly by a literal rotation loop:
    # `for _ = 1, N do table.insert(T, table.remove(T, 1)) end` or reverse.
    out_rot: list[Token] = []
    i = 0
    while i < n:
        if (
            i + 4 < n
            and nt[i].kind == "kw"
            and nt[i].text == "local"
            and nt[i + 1].kind == "ident"
            and nt[i + 2].kind == "op"
            and nt[i + 2].text == "="
            and nt[i + 3].kind == "punct"
            and nt[i + 3].text == "{"
        ):
            tname = nt[i + 1].text
            close_brace = _find_matching(nt, i + 3, "{", "}")
            if close_brace is not None:
                elems = _split_top_args(nt, i + 4, close_brace)
                all_lit = len(elems) > 1
                vals: list[Token] = []
                for el in elems:
                    if not el:
                        continue
                    if len(el) == 1 and el[0].kind in ("string", "lstring", "number", "kw"):
                        vals.append(el[0])
                    else:
                        all_lit = False
                        break
                k = close_brace + 1
                if k < n and nt[k].text == ";":
                    k += 1
                # Match `for _ = 1, K do table.insert(T, table.remove(T, 1)) end`
                if (
                    all_lit
                    and k + 18 < n
                    and nt[k].text == "for"
                    and nt[k + 1].kind == "ident"
                    and nt[k + 2].text == "="
                    and nt[k + 3].kind == "number"
                    and nt[k + 4].text == ","
                    and nt[k + 5].kind == "number"
                    and nt[k + 6].text == "do"
                ):
                    start_v = parse_lua_number(nt[k + 3].text)
                    end_v = parse_lua_number(nt[k + 5].text)
                    body_start = k + 7
                    # Look for `end` matching `do`
                    end_idx = None
                    for m in range(body_start, min(n, body_start + 30)):
                        if nt[m].kind == "kw" and nt[m].text == "end":
                            end_idx = m
                            break
                    if end_idx is not None and isinstance(start_v, int) and isinstance(end_v, int) and end_v >= start_v and end_v - start_v <= 1_000_000:
                        body_txt = " ".join(t.text for t in nt[body_start:end_idx])
                        pat_fwd = f"table . insert ( {tname} , table . remove ( {tname} , 1 ) )"
                        pat_rev = f"table . insert ( {tname} , 1 , table . remove ( {tname} ) )"
                        steps = (end_v - start_v + 1) % len(vals)
                        if body_txt == pat_fwd:
                            vals = vals[steps:] + vals[:steps]
                            out_rot.extend(nt[i : i + 4])
                            for vi, vt in enumerate(vals):
                                if vi > 0:
                                    out_rot.append(Token("punct", ","))
                                out_rot.append(vt)
                            out_rot.append(Token("punct", "}"))
                            changed = True
                            i = end_idx + 1
                            continue
                        if body_txt == pat_rev:
                            vals = vals[-steps:] + vals[:-steps] if steps else vals
                            out_rot.extend(nt[i : i + 4])
                            for vi, vt in enumerate(vals):
                                if vi > 0:
                                    out_rot.append(Token("punct", ","))
                                out_rot.append(vt)
                            out_rot.append(Token("punct", "}"))
                            changed = True
                            i = end_idx + 1
                            continue
        out_rot.append(nt[i])
        i += 1
    nt = out_rot
    n = len(nt)

    # Step B: Inline immutable constant tables declared once at file/single scope:
    # `local T = { "a", "b", x = 42 }` where T is never reassigned, never mutated, and never shadowed.
    decl_counts: dict[str, int] = {}
    for idx in range(n - 1):
        if nt[idx].kind == "kw" and nt[idx].text == "local" and nt[idx + 1].kind == "ident":
            decl_counts[nt[idx + 1].text] = decl_counts.get(nt[idx + 1].text, 0) + 1

    const_tables: dict[str, dict[Any, Token]] = {}
    i = 0
    while i + 4 < n:
        if (
            nt[i].kind == "kw"
            and nt[i].text == "local"
            and nt[i + 1].kind == "ident"
            and nt[i + 2].kind == "op"
            and nt[i + 2].text == "="
            and nt[i + 3].kind == "punct"
            and nt[i + 3].text == "{"
        ):
            tname = nt[i + 1].text
            close_brace = _find_matching(nt, i + 3, "{", "}")
            if close_brace is not None and decl_counts.get(tname, 0) == 1:
                elems = _split_top_args(nt, i + 4, close_brace)
                if 1 <= len(elems) <= 4096:
                    mapping: dict[Any, Token] = {}
                    arr_idx = 1
                    valid = True
                    for el in elems:
                        if not el:
                            continue
                        if len(el) == 1 and el[0].kind in ("string", "lstring", "number", "kw"):
                            mapping[arr_idx] = el[0]
                            arr_idx += 1
                        elif len(el) == 3 and el[0].kind == "ident" and el[1].text == "=" and el[2].kind in ("string", "lstring", "number", "kw"):
                            mapping[el[0].text] = el[2]
                        elif len(el) == 5 and el[0].text == "[" and el[2].text == "]" and el[3].text == "=" and el[4].kind in ("string", "lstring", "number", "kw"):
                            ok_k, kv = _eval_literal_token(el[1])
                            if ok_k and kv is not None:
                                mapping[kv] = el[4]
                            else:
                                valid = False
                                break
                        else:
                            valid = False
                            break
                    if valid and mapping:
                        # Ensure tname is never mutated, reassigned, or passed into table.* mutators
                        mutated = False
                        for k in range(close_brace + 1, n):
                            if nt[k].kind == "ident" and nt[k].text == tname:
                                prev_t = nt[k - 1] if k > 0 else None
                                if prev_t is not None and prev_t.kind == "punct" and prev_t.text in (".", ":"):
                                    continue
                                # Assignment `tname =`
                                if k + 1 < n and nt[k + 1].text == "=":
                                    mutated = True
                                    break
                                # `tname.x =` or `tname[i] =`
                                if k + 3 < n and nt[k + 1].text == "." and nt[k + 3].text == "=":
                                    mutated = True
                                    break
                                if k + 1 < n and nt[k + 1].text == "[":
                                    cb = _find_matching(nt, k + 1, "[", "]")
                                    if cb is not None and cb + 1 < n and nt[cb + 1].text == "=":
                                        mutated = True
                                        break
                                # Passed into `table.insert(tname, ...)` / `table.remove(tname, ...)`
                                if k >= 3 and nt[k - 1].text == "(" and nt[k - 2].text in ("insert", "remove", "sort", "clear") and nt[k - 3].text == ".":
                                    mutated = True
                                    break
                                # Function parameter shadowing `function f(tname)`
                                if k >= 2 and nt[k - 1].text in ("(", ",") and any(
                                    nt[m].text == "function" for m in range(max(0, k - 6), k)
                                ):
                                    mutated = True
                                    break
                        if not mutated:
                            const_tables[tname] = mapping
        i += 1

    if const_tables:
        out_in: list[Token] = []
        i = 0
        while i < n:
            if nt[i].kind == "ident" and nt[i].text in const_tables:
                prev_t = out_in[-1] if out_in else None
                is_rhs = prev_t is not None and prev_t.kind == "punct" and prev_t.text in (".", ":")
                is_decl = prev_t is not None and prev_t.kind == "kw" and prev_t.text == "local"
                if not is_rhs and not is_decl:
                    tbl = const_tables[nt[i].text]
                    if i + 3 < n and nt[i + 1].text == "[" and nt[i + 3].text == "]":
                        ok_k, kv = _eval_literal_token(nt[i + 2])
                        if ok_k and kv in tbl:
                            out_in.append(tbl[kv])
                            changed = True
                            i += 4
                            continue
                    if i + 2 < n and nt[i + 1].text == "." and nt[i + 2].kind == "ident":
                        if nt[i + 2].text in tbl:
                            out_in.append(tbl[nt[i + 2].text])
                            changed = True
                            i += 3
                            continue
            out_in.append(nt[i])
            i += 1
        nt = out_in

        # Prune any const_table declaration whose variable has 0 remaining references anywhere
        ref_counts: dict[str, int] = {}
        for idx, tok in enumerate(nt):
            if tok.kind == "ident" and tok.text in const_tables:
                prev_t = nt[idx - 1] if idx > 0 else None
                if prev_t is not None and prev_t.kind == "punct" and prev_t.text in (".", ":"):
                    continue
                ref_counts[tok.text] = ref_counts.get(tok.text, 0) + 1
        dead_tables = {name for name, cnt in ref_counts.items() if cnt == 1}
        if dead_tables:
            pruned: list[Token] = []
            j = 0
            m = len(nt)
            while j < m:
                if (
                    j + 4 < m
                    and nt[j].kind == "kw"
                    and nt[j].text == "local"
                    and nt[j + 1].kind == "ident"
                    and nt[j + 1].text in dead_tables
                    and nt[j + 2].text == "="
                    and nt[j + 3].text == "{"
                ):
                    cb = _find_matching(nt, j + 3, "{", "}")
                    if cb is not None:
                        j = cb + 1
                        if j < m and nt[j].text == ";":
                            j += 1
                        changed = True
                        continue
                pruned.append(nt[j])
                j += 1
            nt = pruned

    return nt, changed


# =============================================================================
# Pass 4: Dead-Code Removal (`if false`, `while false`)
# =============================================================================

def _find_matching_if_end(nt: list[Token], if_idx: int) -> tuple[list[tuple[str, int]], int] | None:
    """For `if` at if_idx, return ([(kw, idx), ...branches...], end_idx)."""
    depth = 0
    branches: list[tuple[str, int]] = []
    i = if_idx
    n = len(nt)
    while i < n:
        t = nt[i]
        if t.kind == "kw":
            if t.text in ("if", "do", "function"):
                if t.text == "if" and depth == 0:
                    branches.append(("if", i))
                # Note: `for ... do` and `while ... do` both end with `end`, and `do` increments depth once;
                # skip incrementing on `do` when preceded by `for`/`while`? No: `for` and `while` don't increment! Only `do` increments!
                # Wait: `if` increments, `function` increments, `do` (standalone OR belonging to for/while!) increments!
                depth += 1
            elif t.text == "repeat":
                depth += 1
            elif t.text == "until":
                depth -= 1
                if depth < 0:
                    return None
            elif t.text in ("elseif", "else") and depth == 1:
                branches.append((t.text, i))
            elif t.text == "end":
                depth -= 1
                if depth == 0:
                    return branches, i
        i += 1
    return None


def _pass_remove_dead_code(nt: list[Token]) -> tuple[list[Token], bool]:
    changed = False
    out: list[Token] = []
    i = 0
    n = len(nt)
    while i < n:
        # Remove `while false do ... end`
        if i + 3 < n and nt[i].kind == "kw" and nt[i].text == "while" and nt[i + 1].kind == "kw" and nt[i + 1].text == "false" and nt[i + 2].kind == "kw" and nt[i + 2].text == "do":
            depth = 1
            j = i + 3
            while j < n and depth > 0:
                if nt[j].kind == "kw":
                    if nt[j].text in ("if", "do", "function", "repeat"):
                        depth += 1
                    elif nt[j].text in ("end", "until"):
                        depth -= 1
                j += 1
            if depth == 0:
                changed = True
                i = j
                continue

        # Simplify `if false then ...` / `if true then ...`
        # Note: skip `if ... then ... else ...` inside an expression (`=` or `return` or `(` or `,` right before `if`)
        prev = out[-1] if out else None
        is_expr_if = prev is not None and (
            prev.text in ("=", "return", "(", ",", "[", "and", "or", "not", "+", "-", "*", "/", "..", "==", "~=")
        )
        if not is_expr_if and nt[i].kind == "kw" and nt[i].text == "if" and i + 2 < n and nt[i + 1].kind == "kw" and nt[i + 1].text in ("false", "true") and nt[i + 2].kind == "kw" and nt[i + 2].text == "then":
            parsed = _find_matching_if_end(nt, i)
            if parsed is not None:
                branches, end_idx = parsed
                cond_val = nt[i + 1].text == "true"
                if cond_val:
                    # Keep body between `then` (i+2) and first branch (or `end`)
                    next_pos = branches[1][1] if len(branches) > 1 else end_idx
                    out.extend(nt[i + 3 : next_pos])
                    changed = True
                    i = end_idx + 1
                    continue
                else:
                    if len(branches) == 1:
                        # `if false then ... end` -> remove completely
                        changed = True
                        i = end_idx + 1
                        continue
                    elif branches[1][0] == "else":
                        # `if false then ... else B end` -> `B`
                        out.extend(nt[branches[1][1] + 1 : end_idx])
                        changed = True
                        i = end_idx + 1
                        continue
                    elif branches[1][0] == "elseif":
                        # `if false then ... elseif C then ...` -> `if C then ...`
                        out.append(Token("kw", "if"))
                        out.extend(nt[branches[1][1] + 1 : end_idx + 1])
                        changed = True
                        i = end_idx + 1
                        continue

        # Simplify `elseif false then ...` inside any `if ... end`
        if nt[i].kind == "kw" and nt[i].text == "elseif" and i + 2 < n and nt[i + 1].kind == "kw" and nt[i + 1].text == "false" and nt[i + 2].kind == "kw" and nt[i + 2].text == "then":
            depth = 1
            j = i + 3
            while j < n and depth > 0:
                tk = nt[j]
                if tk.kind == "kw":
                    if tk.text in ("if", "do", "function", "repeat"):
                        depth += 1
                    elif tk.text in ("elseif", "else") and depth == 1:
                        break
                    elif tk.text in ("end", "until"):
                        depth -= 1
                        if depth == 0:
                            break
                j += 1
            if j < n:
                changed = True
                i = j
                continue

        out.append(nt[i])
        i += 1
    return out, changed


# =============================================================================
# Pass 5: Unwrap Simple `loadstring("...")()` / `load("...")()` Loaders
# =============================================================================

def _try_unwrap_loader(nt: list[Token]) -> str | None:
    """If the entire script is effectively `loadstring(<literal>)()` or `return load(<literal>)()`, return inner Luau."""
    idx = 0
    if idx < len(nt) and nt[idx].kind == "kw" and nt[idx].text == "return":
        idx += 1
    if idx < len(nt) and nt[idx].kind == "punct" and nt[idx].text == "(":
        close_outer = _find_matching(nt, idx, "(", ")")
        if close_outer == len(nt) - 3 and nt[-2].text == "(" and nt[-1].text == ")":
            # `(loadstring("..."))()`
            idx += 1
    if (
        idx + 5 < len(nt)
        and nt[idx].kind == "ident"
        and nt[idx].text in ("loadstring", "load")
        and nt[idx + 1].text == "("
        and nt[idx + 2].kind in ("string", "lstring")
        and nt[idx + 3].text == ")"
    ):
        tail = nt[idx + 4 :]
        if (len(tail) == 2 and tail[0].text == "(" and tail[1].text == ")") or (
            len(tail) == 3 and tail[0].text == ")" and tail[1].text == "(" and tail[2].text == ")"
        ):
            inner = decode_lua_string_token(nt[idx + 2])
            if inner is not None and not inner.startswith("\x1b") and len(inner.strip()) > 0:
                return inner
    return None


# =============================================================================
# Pass 6: Confusable Identifier Normalization
# =============================================================================

def _is_confusable_ident(name: str) -> bool:
    if name in LUAU_KEYWORDS or name in ("_G", "_VERSION"):
        return False
    if re.match(r"^[Il1]{4,}$", name):
        return True
    if re.match(r"^[O0o]{4,}$", name):
        return True
    if re.match(r"^[Il1O0_]{6,}$", name):
        return True
    if re.match(r"^_0x[0-9a-fA-F]{2,}$", name):
        return True
    if re.match(r"^_{4,}\w*$", name):
        return True
    return False


def _pass_rename_confusable_idents(nt: list[Token]) -> tuple[list[Token], bool]:
    # Collect confusable identifiers only when declared locally (params, local, for)
    declared_map: dict[str, str] = {}
    counter = 0

    def assign_name(orig: str) -> str:
        nonlocal counter
        if orig not in declared_map:
            counter += 1
            declared_map[orig] = f"var_{counter}"
        return declared_map[orig]

    n = len(nt)
    for i, t in enumerate(nt):
        if t.kind != "ident" or not _is_confusable_ident(t.text):
            continue
        prev = nt[i - 1] if i > 0 else None
        if prev is not None and prev.kind == "kw" and prev.text in ("local", "for"):
            assign_name(t.text)
        elif prev is not None and prev.kind == "kw" and prev.text == "function":
            # local function XXX
            if i >= 2 and nt[i - 2].text == "local":
                assign_name(t.text)
        elif prev is not None and prev.text in ("(", ","):
            # Check if inside function parameter list or multi-local declaration
            for back in range(i - 1, max(-1, i - 16), -1):
                bt = nt[back]
                if bt.kind == "kw" and bt.text in ("local", "for", "function"):
                    assign_name(t.text)
                    break
                if bt.text in ("=", ";", ")", "end", "then", "do"):
                    break

    if not declared_map:
        return nt, False

    out: list[Token] = []
    changed = False
    for i, t in enumerate(nt):
        if t.kind == "ident" and t.text in declared_map:
            prev = nt[i - 1] if i > 0 else None
            nxt = nt[i + 1] if i + 1 < n else None
            is_prop_rhs = prev is not None and prev.text in (".", ":")
            is_table_field = prev is not None and prev.text in ("{", ",", ";") and nxt is not None and nxt.text == "="
            if not is_prop_rhs and not is_table_field:
                out.append(Token("ident", declared_map[t.text], t.pos))
                changed = True
                continue
        out.append(t)
    return out, changed


# =============================================================================
# Pass 7: Luau Formatter / Beautifier
# =============================================================================

_NO_SPACE_BEFORE = frozenset({".", ":", ",", ";", ")", "]", "}"})
_NO_SPACE_AFTER = frozenset({".", ":", "(", "[", "{"})
_BIN_OPS = frozenset({"+", "-", "*", "/", "//", "%", "^", "..", "<", "<=", ">", ">=", "==", "~=", "=", "+=", "-=", "*=", "/=", "//=", "%=", "..=", "->"})

_STMT_BREAK_BEFORE = frozenset({"local", "for", "while", "repeat", "return", "break", "continue", "if"})


def format_luau(tokens: list[Token], indent_str: str = "\t") -> str:
    """Cleanly format Luau tokens into readable indented source."""
    # Preserve comments inline/linewise while normalizing whitespace
    nt = [t for t in tokens if t.kind not in ("ws", "nl")]
    if not nt:
        return ""

    lines: list[str] = []
    cur: list[str] = []
    indent = 0
    paren_depth = 0
    brace_depth = 0
    expr_if_depth = 0
    pending_fn_header = False
    prev_tok: Token | None = None

    def flush_line() -> None:
        if cur:
            lines.append((indent_str * max(indent, 0)) + "".join(cur).rstrip())
            cur.clear()

    def needs_space(a: Token | None, b: Token) -> bool:
        if a is None:
            return False
        if a.kind == "comment":
            return False
        if b.text in _NO_SPACE_BEFORE or a.text in _NO_SPACE_AFTER:
            return False
        if b.text == "(" and a.kind in ("ident", "punct") and a.text not in (",", ";", "(", "[", "{"):
            return False
        if a.text == "function" and b.text == "(":
            return False
        if b.text == "[" and a.kind in ("ident", "punct") and a.text in (")", "]") or (b.text == "[" and a.kind == "ident"):
            return False
        if a.text == "#" and b.kind in ("ident", "string", "lstring", "punct"):
            return False
        if a.text == "-" and b.kind in ("number", "ident", "punct"):
            # Keep unary `-x` tight when preceded by operator/punct/kw
            return False
        if a.text in (",", ";") or b.text in _BIN_OPS or a.text in _BIN_OPS:
            return True
        if b.text == "}":
            return True
        if a.text == ")" and b.text == "(":
            return False
        return True

    n = len(nt)
    i = 0
    while i < n:
        t = nt[i]

        if t.kind == "comment":
            if cur:
                cur.append(" " + t.text)
                flush_line()
            else:
                lines.append((indent_str * max(indent, 0)) + t.text)
            prev_tok = t
            i += 1
            continue

        # Track Luau `if cond then A else B` expressions (which have no `end`)
        if t.kind == "kw" and t.text == "if" and prev_tok is not None and (
            prev_tok.text in ("=", "return", "(", ",", "[", "and", "or", "not", "+", "-", "*", "/", "..", "==", "~=")
        ):
            expr_if_depth += 1
            if cur and needs_space(prev_tok, t):
                cur.append(" ")
            cur.append(t.text)
            prev_tok = t
            i += 1
            continue

        if expr_if_depth > 0 and t.kind == "kw" and t.text in ("then", "else", "elseif"):
            if cur and needs_space(prev_tok, t):
                cur.append(" ")
            cur.append(t.text)
            if t.text == "else":
                expr_if_depth -= 1
            prev_tok = t
            i += 1
            continue

        # Dedent before `end`, `else`, `elseif`, `until` on a new block
        if t.kind == "kw" and t.text in ("elseif", "else", "end", "until") and paren_depth == 0 and brace_depth == 0:
            flush_line()
            indent = max(0, indent - 1)
            cur.append(t.text)
            if t.text == "else":
                flush_line()
                indent += 1
            elif t.text == "end":
                # Keep `end)` or `end,` together if inside call/table, else break line
                nxt = nt[i + 1] if i + 1 < n else None
                if nxt is None or nxt.text not in (")", ",", ";", "."):
                    flush_line()
            prev_tok = t
            i += 1
            continue

        # Start new statement line at top/block level before statement keywords when line already has content
        if (
            cur
            and paren_depth == 0
            and brace_depth == 0
            and t.kind == "kw"
            and t.text in _STMT_BREAK_BEFORE
            and prev_tok is not None
            and prev_tok.text not in ("=", "return", "else", "then", "do")
        ):
            # Allow `local function` and `else if`? `elseif` is single kw; `local function` starts at `local`
            flush_line()

        # Also break lines between consecutive assignments / calls like `a = 1 b = 2`, `local x = "s" print(x)`, `f() g()`
        if (
            cur
            and paren_depth == 0
            and brace_depth == 0
            and t.kind == "ident"
            and prev_tok is not None
            and prev_tok.text not in ("type", "export")
            and (
                prev_tok.kind in ("number", "string", "lstring", "ident")
                or prev_tok.text in (")", "]", "}", "true", "false", "nil", "break", "continue", "end")
            )
        ):
            flush_line()

        if t.text == ";":
            flush_line()
            prev_tok = t
            i += 1
            continue

        if t.kind == "kw" and t.text == "function" and paren_depth == 0 and brace_depth == 0:
            pending_fn_header = True

        if t.text == "(":
            paren_depth += 1
        elif t.text == ")":
            paren_depth = max(0, paren_depth - 1)
        elif t.text == "{":
            brace_depth += 1
        elif t.text == "}":
            brace_depth = max(0, brace_depth - 1)

        # Space insertion (fix unary `-` spacing cleanly)
        add_sp = needs_space(prev_tok, t)
        if prev_tok is not None and prev_tok.text == "-" and (
            len(cur) >= 2 or (prev_tok.pos > 0 and i >= 2 and nt[i - 2].kind in ("ident", "number", "punct") and nt[i - 2].text in (")", "]"))
        ):
            if i >= 2 and nt[i - 2].kind in ("ident", "number") or (i >= 2 and nt[i - 2].text in (")", "]")):
                add_sp = True
        if cur and add_sp:
            cur.append(" ")
        cur.append(t.text)

        # Indent after `then`, `do`, `repeat`, or `function(...)` (when `paren_depth == 0`)
        if t.kind == "kw" and t.text in ("then", "do", "repeat") and paren_depth == 0 and brace_depth == 0:
            flush_line()
            indent += 1
        elif pending_fn_header and t.text == ")" and paren_depth == 0 and brace_depth == 0:
            nxt = nt[i + 1] if i + 1 < n else None
            if nxt is None or nxt.text != ":":
                pending_fn_header = False
                flush_line()
                indent += 1
        elif pending_fn_header and paren_depth == 0 and brace_depth == 0 and prev_tok is not None and prev_tok.text == ":" and t.kind == "ident":
            # Typed Luau return annotation `: ReturnType`
            nxt = nt[i + 1] if i + 1 < n else None
            if nxt is None or nxt.text not in ("<", ".", "|", "&", "->"):
                pending_fn_header = False
                flush_line()
                indent += 1
        elif t.kind == "kw" and t.text == "end" and (paren_depth > 0 or brace_depth > 0):
            # Inline anonymous function `end`
            indent = max(0, indent - 1)

        prev_tok = t
        i += 1

    flush_line()
    return "\n".join(lines) + ("\n" if lines else "")


# =============================================================================
# Pass 7.5: Table-Register Promotion, Constant-Local Propagation & CFF Unflattening
# =============================================================================

def _pass_promote_table_registers(nt: list[Token]) -> tuple[list[Token], bool]:
    """Promote single-scope register tables `local R = {}` with constant-only key accesses to scalar locals."""
    n = len(nt)
    decl_counts: dict[str, int] = {}
    existing_idents: set[str] = set()
    for i, t in enumerate(nt):
        if t.kind == "ident":
            existing_idents.add(t.text)
            if i > 0 and nt[i - 1].kind == "kw" and nt[i - 1].text in ("local", "for"):
                decl_counts[t.text] = decl_counts.get(t.text, 0) + 1

    candidates: dict[str, tuple[int, int]] = {}  # name -> (decl_idx, end_brace_idx)
    i = 0
    while i + 4 < n:
        if (
            nt[i].kind == "kw"
            and nt[i].text == "local"
            and nt[i + 1].kind == "ident"
            and nt[i + 2].text == "="
            and nt[i + 3].text == "{"
            and nt[i + 4].text == "}"
        ):
            name = nt[i + 1].text
            if decl_counts.get(name, 0) == 1:
                candidates[name] = (i, i + 4)
        i += 1

    if not candidates:
        return nt, False

    promoted_slots: dict[str, dict[Any, str]] = {}
    for name, (decl_i, end_i) in candidates.items():
        slots: dict[Any, str] = {}
        valid = True
        for k in range(end_i + 1, n):
            if nt[k].kind != "ident" or nt[k].text != name:
                continue
            prev_t = nt[k - 1] if k > 0 else None
            if prev_t is not None and prev_t.text in (".", ":"):
                continue
            # Parameter shadowing check
            if prev_t is not None and prev_t.text in ("(", ",") and any(
                nt[m].text == "function" for m in range(max(0, k - 8), k)
            ):
                valid = False
                break
            # Must be `name[const_lit]` or `name.ident` (and NOT `name:Method`)
            if k + 3 < n and nt[k + 1].text == "[" and nt[k + 3].text == "]":
                ok_k, kv = _eval_literal_token(nt[k + 2])
                if ok_k and kv is not None and not isinstance(kv, bool):
                    slots.setdefault(kv, "")
                    continue
            if k + 2 < n and nt[k + 1].text == "." and nt[k + 2].kind == "ident":
                slots.setdefault(nt[k + 2].text, "")
                continue
            valid = False
            break
        if valid and slots:
            # Assign non-colliding local variable names
            for key in slots:
                if isinstance(key, str) and is_valid_ident(key):
                    base_nm = f"{name}_{key}"
                elif isinstance(key, (int, float)):
                    base_nm = f"{name}_{format_lua_number(key).replace('-', 'm').replace('.', '_')}"
                else:
                    base_nm = f"{name}_k"
                cand_nm = base_nm
                suffix = 1
                while cand_nm in existing_idents or cand_nm in LUAU_KEYWORDS:
                    suffix += 1
                    cand_nm = f"{base_nm}_{suffix}"
                existing_idents.add(cand_nm)
                slots[key] = cand_nm
            promoted_slots[name] = slots

    if not promoted_slots:
        return nt, False

    out: list[Token] = []
    changed = False
    i = 0
    while i < n:
        # Replace `local R = {}` with separate `local R_1 ; local R_2 ; ...` declarations
        if i + 4 < n and nt[i].text == "local" and nt[i + 1].kind == "ident" and nt[i + 1].text in promoted_slots and nt[i + 2].text == "=" and nt[i + 3].text == "{" and nt[i + 4].text == "}":
            slots = promoted_slots[nt[i + 1].text]
            for si, var_nm in enumerate(slots.values()):
                if si > 0:
                    out.append(Token("punct", ";"))
                out.append(Token("kw", "local"))
                out.append(Token("ident", var_nm))
            out.append(Token("punct", ";"))
            changed = True
            i += 5
            continue

        if nt[i].kind == "ident" and nt[i].text in promoted_slots:
            prev_t = out[-1] if out else None
            if prev_t is None or prev_t.text not in (".", ":"):
                slots = promoted_slots[nt[i].text]
                if i + 3 < n and nt[i + 1].text == "[" and nt[i + 3].text == "]":
                    ok_k, kv = _eval_literal_token(nt[i + 2])
                    if ok_k and kv in slots:
                        out.append(Token("ident", slots[kv]))
                        changed = True
                        i += 4
                        continue
                if i + 2 < n and nt[i + 1].text == "." and nt[i + 2].kind == "ident" and nt[i + 2].text in slots:
                    out.append(Token("ident", slots[nt[i + 2].text]))
                    changed = True
                    i += 3
                    continue

        out.append(nt[i])
        i += 1

    return out, changed


def _pass_propagate_const_locals(nt: list[Token], *, allow_inline_init: bool = True) -> tuple[list[Token], bool]:
    """Propagate single-assignment scalar constant locals (e.g. `local x; x = 1` or `local x = "a"`)."""
    n = len(nt)
    decl_counts: dict[str, int] = {}
    decl_block: dict[str, int] = {}
    write_counts: dict[str, int] = {}
    write_idx: dict[str, int] = {}
    read_counts: dict[str, int] = {}
    first_read_idx: dict[str, int] = {}
    const_vals: dict[str, Token] = {}
    uninit_locals: set[str] = set()

    def _is_scalar_lit(tok: Token) -> bool:
        return tok.kind in ("number", "string", "lstring") or (
            tok.kind == "kw" and tok.text in ("true", "false", "nil")
        )

    # Identify multi-var `local a, b, ...` declarations and function param lists to never corrupt them
    multi_decl_idents: set[int] = set()
    for idx, tok in enumerate(nt):
        if tok.kind == "kw" and tok.text == "local" and idx + 1 < n and nt[idx + 1].kind == "ident":
            k = idx + 1
            if k + 1 < n and nt[k + 1].text == ",":
                while k < n and nt[k].kind == "ident":
                    multi_decl_idents.add(k)
                    if k + 1 < n and nt[k + 1].text == ",":
                        k += 2
                    else:
                        break

    block_stack: list[int] = [0]
    next_block_id = 1
    in_if_expr = False
    for i, t in enumerate(nt):
        if t.kind == "kw":
            if t.text in ("then", "do", "function", "repeat"):
                # Note: `if cond then` ternary expression vs statement doesn't hurt block_stack (balanced by `end` for statements)
                # For Luau expression `if a then b else c` (no `end`), only push on statement `if`/`while`/`for`/`do`/`function`/`repeat`:
                if t.text == "then":
                    # Distinguish Luau `if ... then ... else ...` expression from statement `if ... then ... end`
                    # If preceded on same level by `=`/`(`/`return`/`,`/`op`, don't push (no `end` token)
                    in_if_expr = False
                    for m in range(i - 1, -1, -1):
                        if nt[m].kind == "kw" and nt[m].text == "if":
                            if m > 0 and nt[m - 1].text in ("=", "(", ",", "return") or (m > 0 and nt[m - 1].kind == "op"):
                                in_if_expr = True
                            break
                    if not in_if_expr:
                        block_stack.append(next_block_id)
                        next_block_id += 1
                else:
                    block_stack.append(next_block_id)
                    next_block_id += 1
            elif t.text in ("elseif", "else"):
                if not in_if_expr and block_stack:
                    block_stack[-1] = next_block_id
                    next_block_id += 1
            elif t.text in ("end", "until"):
                if len(block_stack) > 1:
                    block_stack.pop()
                in_if_expr = False

        if t.kind != "ident":
            continue
        cur_block = block_stack[-1]
        prev_t = nt[i - 1] if i > 0 else None
        nxt_t = nt[i + 1] if i + 1 < n else None
        if prev_t is not None and prev_t.text in (".", ":"):
            continue
        if i in multi_decl_idents:
            decl_counts[t.text] = decl_counts.get(t.text, 0) + 2
            continue
        # Table literal key skip `{ x = 1 }` or `, x = 1`
        if prev_t is not None and prev_t.text in ("{", ",") and nxt_t is not None and nxt_t.text == "=":
            continue
        if prev_t is not None and prev_t.kind == "kw" and prev_t.text in ("local", "for", "function"):
            decl_counts[t.text] = decl_counts.get(t.text, 0) + 1
            decl_block[t.text] = cur_block
            if prev_t.text == "local" and nxt_t is not None and nxt_t.text == "=" and i + 2 < n:
                after_val = nt[i + 3] if i + 3 < n else None
                if (
                    allow_inline_init
                    and _is_scalar_lit(nt[i + 2])
                    and (after_val is None or (after_val.text not in (",", ".", ":", "[", "(") and after_val.kind != "op"))
                ):
                    write_counts[t.text] = write_counts.get(t.text, 0) + 1
                    write_idx[t.text] = i
                    const_vals[t.text] = nt[i + 2]
                else:
                    write_counts[t.text] = write_counts.get(t.text, 0) + 2
            elif prev_t.text == "local" and (nxt_t is None or nxt_t.text != "="):
                uninit_locals.add(t.text)
            else:
                write_counts[t.text] = write_counts.get(t.text, 0) + 2
            continue

        # Check function params
        if prev_t is not None and prev_t.text in ("(", ",") and any(
            nt[m].text == "function" for m in range(max(0, i - 8), i)
        ):
            decl_counts[t.text] = decl_counts.get(t.text, 0) + 2
            continue

        # Write target `x = ...` or `x += ...` or `x.y = ...` or `x[i] = ...`
        if nxt_t is not None and nxt_t.text in ("=", "+=", "-=", "*=", "/=", "//=", "%=", "..="):
            write_counts[t.text] = write_counts.get(t.text, 0) + 1
            write_idx[t.text] = i
            after_val = nt[i + 3] if i + 3 < n else None
            if (
                nxt_t.text == "="
                and i + 2 < n
                and cur_block == decl_block.get(t.text)
                and _is_scalar_lit(nt[i + 2])
                and (after_val is None or (after_val.text not in (",", ".", ":", "[", "(") and after_val.kind != "op"))
            ):
                if prev_t is None or prev_t.text not in ("{", ",", "then", "do", "else"):
                    const_vals[t.text] = nt[i + 2]
                else:
                    write_counts[t.text] += 1
            else:
                write_counts[t.text] += 1
            continue
        if nxt_t is not None and nxt_t.text in (".", "["):
            j = i + 1
            mut = False
            while j < n and j < i + 8:
                if nt[j].text == "=":
                    mut = True
                    break
                if nt[j].text in (";", "then", "do", "end", "return", "local"):
                    break
                j += 1
            if mut:
                write_counts[t.text] = write_counts.get(t.text, 0) + 2
                continue

        read_counts[t.text] = read_counts.get(t.text, 0) + 1
        if t.text not in first_read_idx:
            first_read_idx[t.text] = i

    inlinable: dict[str, Token] = {
        nm: val_tok
        for nm, val_tok in const_vals.items()
        if decl_counts.get(nm, 0) == 1
        and write_counts.get(nm, 0) == 1
        and read_counts.get(nm, 0) >= 1
        and first_read_idx.get(nm, n + 1) > write_idx.get(nm, -1)
    }
    dead_uninit: set[str] = {
        nm
        for nm in uninit_locals
        if decl_counts.get(nm, 0) == 1 and write_counts.get(nm, 0) == 0 and read_counts.get(nm, 0) == 0
    }
    if not inlinable and not dead_uninit:
        return nt, False

    out: list[Token] = []
    changed = False
    i = 0
    while i < n:
        # Drop `local x = <lit>` when x is inlinable
        if i + 3 < n and nt[i].text == "local" and nt[i + 1].kind == "ident" and nt[i + 1].text in inlinable and nt[i + 2].text == "=":
            changed = True
            i += 4
            if i < n and nt[i].text == ";":
                i += 1
            continue
        # Drop single-var `local x` when x is inlinable or dead_uninit
        if i + 1 < n and nt[i].text == "local" and nt[i + 1].kind == "ident" and nt[i + 1].text in (inlinable.keys() | dead_uninit) and (i + 2 >= n or nt[i + 2].text not in ("=", ",")):
            changed = True
            i += 2
            if i < n and nt[i].text == ";":
                i += 1
            continue
        if i + 2 < n and nt[i].kind == "ident" and nt[i].text in inlinable and nt[i + 1].text == "=":
            prev_t = out[-1] if out else None
            if prev_t is None or prev_t.text not in (".", ":", "{", ","):
                changed = True
                i += 3
                if i < n and nt[i].text == ";":
                    i += 1
                continue

        if nt[i].kind == "ident" and nt[i].text in inlinable:
            prev_t = out[-1] if out else None
            if prev_t is None or prev_t.text not in (".", ":"):
                val_tok = inlinable[nt[i].text]
                nxt_after = nt[i + 1] if i + 1 < n else None
                if val_tok.kind in ("string", "lstring") and nxt_after is not None and nxt_after.text in (".", ":", "[", "("):
                    out.append(Token("punct", "("))
                    out.append(val_tok)
                    out.append(Token("punct", ")"))
                else:
                    out.append(val_tok)
                changed = True
                i += 1
                continue

        out.append(nt[i])
        i += 1
    return out, changed


def _eval_cff_cond(cond_toks: list[Token], state_var: str, s_val: int | float) -> bool | None:
    """Evaluate a pure dispatcher condition on `state_var` against numeric `s_val`."""
    # Strip balanced outer parens
    toks = cond_toks
    while len(toks) >= 2 and toks[0].text == "(" and _find_matching(toks, 0, "(", ")") == len(toks) - 1:
        toks = toks[1:-1]
    if not toks:
        return None
    if toks[0].text == "not":
        sub = _eval_cff_cond(toks[1:], state_var, s_val)
        return (not sub) if sub is not None else None
    # Split top-level `or` then `and`
    for op in ("or", "and"):
        depth = 0
        for idx, t in enumerate(toks):
            if t.text in ("(", "[", "{"):
                depth += 1
            elif t.text in (")", "]", "}"):
                depth -= 1
            elif depth == 0 and t.kind == "kw" and t.text == op:
                lv = _eval_cff_cond(toks[:idx], state_var, s_val)
                rv = _eval_cff_cond(toks[idx + 1 :], state_var, s_val)
                if lv is None or rv is None:
                    return None
                return (lv or rv) if op == "or" else (lv and rv)
    # Comparison `<var> <op> <num>` or `<num> <op> <var>`
    if len(toks) == 3 and toks[1].text in ("==", "~=", "<", "<=", ">", ">="):
        a, op, b = toks[0], toks[1].text, toks[2]
        va: int | float | None = s_val if (a.kind == "ident" and a.text == state_var) else (parse_lua_number(a.text) if a.kind == "number" else None)
        vb: int | float | None = s_val if (b.kind == "ident" and b.text == state_var) else (parse_lua_number(b.text) if b.kind == "number" else None)
        if va is None or vb is None:
            return None
        if op == "==":
            return va == vb
        if op == "~=":
            return va != vb
        if op == "<":
            return va < vb
        if op == "<=":
            return va <= vb
        if op == ">":
            return va > vb
        if op == ">=":
            return va >= vb
    return None


def _dispatch_cff_tree(body: list[Token], state_var: str, s_val: int | float) -> list[Token] | None:
    """Walk binary-search or if/elseif dispatch tree inside a CFF `while` loop for numeric `s_val`."""
    cur = body
    for _depth in range(32):
        # Single `if ... then ... end` spanning entire `cur`?
        if len(cur) >= 4 and cur[0].kind == "kw" and cur[0].text == "if":
            parsed = _find_matching_if_end(cur, 0)
            if parsed is not None and parsed[1] == len(cur) - 1:
                branches, end_idx = parsed
                # Only treat `if` as a dispatcher node if ALL branch conditions evaluate purely on `state_var`
                chosen_body: list[Token] | None = None
                all_state_conds = True
                for bi, (bkw, bpos) in enumerate(branches):
                    next_pos = branches[bi + 1][1] if bi + 1 < len(branches) else end_idx
                    if bkw == "else":
                        if chosen_body is None:
                            chosen_body = cur[bpos + 1 : next_pos]
                        break
                    # Find `then`
                    then_idx = None
                    for k in range(bpos + 1, next_pos):
                        if cur[k].kind == "kw" and cur[k].text == "then":
                            then_idx = k
                            break
                    if then_idx is None:
                        all_state_conds = False
                        break
                    cond_res = _eval_cff_cond(cur[bpos + 1 : then_idx], state_var, s_val)
                    if cond_res is None:
                        all_state_conds = False
                        break
                    if cond_res and chosen_body is None:
                        chosen_body = cur[then_idx + 1 : next_pos]
                if all_state_conds:
                    if chosen_body is None:
                        return []
                    cur = chosen_body
                    continue
        return cur
    return None


def _extract_cff_leaf(leaf: list[Token], state_var: str) -> tuple[str, Any] | None:
    """Parse leaf body ending in `S = N` or `if cond then ... S = A else ... S = B end`."""
    if not leaf:
        return None
    # Reject if `state_var` is referenced in middle except final transition
    # Case 1: trailing `state_var = <num>`
    if len(leaf) >= 3 and leaf[-3].kind == "ident" and leaf[-3].text == state_var and leaf[-2].text == "=" and leaf[-1].kind == "number":
        nxt = parse_lua_number(leaf[-1].text)
        prefix = leaf[:-3]
        if nxt is not None and all(t.text != state_var for t in prefix):
            return ("step", (prefix, nxt))
    # Case 2: trailing `if cond then ... S = A else ... S = B end`
    # Locate matching `if` for trailing `end`
    if leaf[-1].kind == "kw" and leaf[-1].text == "end":
        for idx in range(len(leaf) - 1, -1, -1):
            if leaf[idx].kind == "kw" and leaf[idx].text == "if":
                parsed = _find_matching_if_end(leaf, idx)
                if parsed is not None and parsed[1] == len(leaf) - 1:
                    branches, end_idx = parsed
                    if len(branches) == 2 and branches[0][0] == "if" and branches[1][0] == "else":
                        prefix = leaf[:idx]
                        if any(t.text == state_var for t in prefix):
                            return None
                        then_pos = None
                        for k in range(idx + 1, branches[1][1]):
                            if leaf[k].kind == "kw" and leaf[k].text == "then":
                                then_pos = k
                                break
                        if then_pos is None:
                            return None
                        cond = leaf[idx + 1 : then_pos]
                        b1 = leaf[then_pos + 1 : branches[1][1]]
                        b2 = leaf[branches[1][1] + 1 : end_idx]
                        r1 = _extract_cff_leaf(b1, state_var)
                        r2 = _extract_cff_leaf(b2, state_var)
                        if r1 and r1[0] == "step" and r2 and r2[0] == "step":
                            return ("branch", (prefix, cond, r1[1][0], r1[1][1], r2[1][0], r2[1][1]))
                    break
    return None


def _pass_unflatten_cff(nt: list[Token]) -> tuple[list[Token], bool]:
    """Unflatten acyclic numeric `local S = START; while S ~= END do ... end` state machines."""
    n = len(nt)
    out: list[Token] = []
    changed = False
    i = 0
    while i < n:
        # Match `local S = <num> while S ~= <end_num> do ... end`
        if (
            i + 9 < n
            and nt[i].kind == "kw"
            and nt[i].text == "local"
            and nt[i + 1].kind == "ident"
            and nt[i + 2].text == "="
            and nt[i + 3].kind == "number"
            and nt[i + 4].kind == "kw"
            and nt[i + 4].text == "while"
            and nt[i + 5].kind == "ident"
            and nt[i + 5].text == nt[i + 1].text
            and nt[i + 6].text == "~="
            and nt[i + 7].kind == "number"
            and nt[i + 8].kind == "kw"
            and nt[i + 8].text == "do"
        ):
            s_var = nt[i + 1].text
            start_val = parse_lua_number(nt[i + 3].text)
            end_val = parse_lua_number(nt[i + 7].text)
            # Find matching `end` for `while ... do`
            depth = 1
            j = i + 9
            while j < n and depth > 0:
                if nt[j].kind == "kw":
                    if nt[j].text in ("if", "do", "function", "repeat"):
                        depth += 1
                    elif nt[j].text in ("end", "until"):
                        depth -= 1
                j += 1
            if depth == 0 and start_val is not None and end_val is not None:
                while_end = j - 1
                # Ensure `s_var` does not appear after the while loop
                used_after = any(t.kind == "ident" and t.text == s_var for t in nt[while_end + 1 :])
                if not used_after:
                    while_body = nt[i + 9 : while_end]

                    def reachable_set(st: int | float, limit: int = 128) -> dict[int | float, int] | None:
                        dist: dict[int | float, int] = {}
                        queue: list[tuple[int | float, int]] = [(st, 0)]
                        while queue:
                            cur_s, d = queue.pop(0)
                            if cur_s in dist or cur_s == end_val:
                                continue
                            if d > limit:
                                return None
                            dist[cur_s] = d
                            leaf_toks = _dispatch_cff_tree(while_body, s_var, cur_s)
                            if leaf_toks is None:
                                return None
                            parsed_leaf = _extract_cff_leaf(leaf_toks, s_var)
                            if parsed_leaf is None:
                                return None
                            if parsed_leaf[0] == "step":
                                queue.append((parsed_leaf[1][1], d + 1))
                            else:
                                _, _, _, n1, _, n2 = parsed_leaf[1]
                                queue.append((n1, d + 1))
                                queue.append((n2, d + 1))
                        return dist

                    def unflatten_from(cur_s: int | float, stop_at: int | float, active: set[int | float], steps: int = 0) -> list[Token] | None:
                        res_toks: list[Token] = []
                        while cur_s != stop_at:
                            if steps > 128 or cur_s in active:
                                return None
                            steps += 1
                            active.add(cur_s)
                            leaf_toks = _dispatch_cff_tree(while_body, s_var, cur_s)
                            if leaf_toks is None:
                                return None
                            parsed_leaf = _extract_cff_leaf(leaf_toks, s_var)
                            if parsed_leaf is None:
                                return None
                            if parsed_leaf[0] == "step":
                                prefix, nxt_s = parsed_leaf[1]
                                res_toks.extend(prefix)
                                cur_s = nxt_s
                            else:
                                prefix, cond, b1, n1, b2, n2 = parsed_leaf[1]
                                res_toks.extend(prefix)
                                d1 = reachable_set(n1)
                                d2 = reachable_set(n2)
                                if d1 is None or d2 is None:
                                    return None
                                common = [s for s in d1 if s in d2]
                                if common:
                                    join = min(common, key=lambda s: d1[s] + d2[s])
                                else:
                                    join = end_val
                                sub1 = unflatten_from(n1, join, set(active), steps)
                                sub2 = unflatten_from(n2, join, set(active), steps)
                                if sub1 is None or sub2 is None:
                                    return None
                                res_toks.append(Token("kw", "if"))
                                res_toks.extend(cond)
                                res_toks.append(Token("kw", "then"))
                                res_toks.extend(b1)
                                res_toks.extend(sub1)
                                res_toks.append(Token("kw", "else"))
                                res_toks.extend(b2)
                                res_toks.extend(sub2)
                                res_toks.append(Token("kw", "end"))
                                cur_s = join
                        return res_toks

                    reconstructed = unflatten_from(start_val, end_val, set())
                    if reconstructed is not None:
                        out.extend(reconstructed)
                        changed = True
                        i = while_end + 1
                        continue

        out.append(nt[i])
        i += 1
    return out, changed


# =============================================================================
# MoonVeil VM Constant / Proto Dumper (via sandboxed Luau CLI)
# =============================================================================

_MV_CHUNK_RE = re.compile(
    r"local\s+[\w,\s]+=\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)(?:\s*,\s*(?:type|getmetatable|pairs|bit32\s*\.\s*bxor)){3}"
)
_MV_ENTRY_RE = re.compile(
    r"(?:=\s*\(function|local\s+function\s+[A-Za-z_]\w*)\s*\(\s*([A-Za-z_]\w*)\s*,\s*([A-Za-z_]\w*)\s*\)\s*\1\s*=\s*([A-Za-z_]\w*)\s*\(\s*\1\s*\)"
)

_MV_DUMP_PRELUDE = """
require = function() error("require is disabled", 0) end
io = nil
os = { clock = os.clock, date = os.date, difftime = os.difftime, time = os.time }
local __hexs = {}
for i = 0, 255 do __hexs[i] = string.format("%02x", i) end
local function __hex(s)
	local t = table.create(#s)
	for i = 1, #s do t[i] = __hexs[string.byte(s, i)] end
	return table.concat(t)
end
local function __num(n)
	if n ~= n then return "nan" end
	if n == math.huge then return "inf" end
	if n == -math.huge then return "-inf" end
	if n == math.floor(n) and math.abs(n) < 2^53 then return string.format("%d", n) end
	return string.format("%.17g", n)
end
function __MVDUMP(root, extra)
	local ids, order, out = {}, {}, {}
	local function val(v)
		local tv = type(v)
		if tv == "nil" then return "z" end
		if tv == "boolean" then return v and "T" or "F" end
		if tv == "number" then return "n" .. __num(v) end
		if tv == "string" then return "s" .. __hex(v) end
		if tv == "table" then
			if not ids[v] then ids[v] = #order + 1; order[#order + 1] = v end
			return "t" .. ids[v]
		end
		return "u" .. tv
	end
	out[1] = "R " .. val(root)
	if extra ~= nil then out[#out + 1] = "X " .. val(extra) end
	local i = 1
	while i <= #order do
		local t = order[i]
		local parts = {"T", tostring(i)}
		for k, v in pairs(t) do parts[#parts + 1] = val(k) .. "=" .. val(v) end
		out[#out + 1] = table.concat(parts, " ")
		i += 1
	end
	print("@@MVDUMP_BEGIN")
	print(table.concat(out, "\\n"))
	print("@@MVDUMP_END")
end
local __mvcalls = 0
function __MVHOOK(md, pf, which)
	__mvcalls += 1
	__MVDUMP(md, pf)
	if __mvcalls >= which then error("__MVDUMP_DONE", 0) end
end
"""


def extract_moonveil_vm_dump(source: str, luau_bin: str | None) -> tuple[int, list[str]]:
    """Run MoonVeil's loader entry inside an isolated `luau` process to extract VM proto strings."""
    if not luau_bin:
        return (0, [])
    m_chunk = _MV_CHUNK_RE.search(source)
    chunk = source[m_chunk.start() :] if m_chunk else source
    m_entry = _MV_ENTRY_RE.search(chunk)
    if not m_entry:
        return (0, [])
    a = m_entry.group(1)
    b = m_entry.group(2)
    hook = f" __MVHOOK({a},{b},6) "
    patched = chunk[: m_entry.end()] + hook + chunk[m_entry.end() :]
    script = _MV_DUMP_PRELUDE + "\n" + patched

    with tempfile.TemporaryDirectory(prefix="mv_dump_") as td:
        p = Path(td) / "mv.luau"
        p.write_bytes(script.encode("latin-1", errors="replace"))
        try:
            proc = subprocess.run(
                [luau_bin, str(p)],
                capture_output=True,
                timeout=5.0,
            )
            text = proc.stdout.decode("latin-1", errors="replace")
        except (subprocess.TimeoutExpired, OSError):
            return (0, [])

    blocks = text.split("@@MVDUMP_BEGIN")[1:]
    strings: list[str] = []
    seen: set[str] = set()
    for blk in blocks:
        end_idx = blk.find("@@MVDUMP_END")
        body = blk[:end_idx] if end_idx >= 0 else blk
        for line in body.splitlines():
            for tok in line.split():
                for part in tok.split("="):
                    if part.startswith("s") and len(part) >= 7:
                        try:
                            s = bytes.fromhex(part[1:]).decode("utf-8", errors="ignore")
                            if 3 <= len(s) <= 200 and all(0x20 <= ord(c) <= 0x7E for c in s) and s not in seen:
                                seen.add(s)
                                strings.append(s)
                        except ValueError:
                            pass
    return (len(blocks), strings)


# =============================================================================
# Public Static Deobfuscation Entrypoint
# =============================================================================

@dataclass
class DeobfResult:
    source: str
    detection: DetectionResult
    passes_applied: list[str]
    extracted_strings: list[str]
    unwrapped_layers: int
    tool_used: str | None = None
    disasm: str = ""


def _extract_notable_strings(tokens: list[Token], limit: int = 40) -> list[str]:
    seen: set[str] = set()
    out: list[str] = []
    for t in tokens:
        if t.kind in ("string", "lstring"):
            s = decode_lua_string_token(t)
            if s and 3 <= len(s) <= 200 and all(0x20 <= ord(c) <= 0x7E for c in s):
                if s not in seen and ("http" in s or "/" in s or any(ch.isalpha() for ch in s)):
                    seen.add(s)
                    out.append(s)
                    if len(out) >= limit:
                        break
    return out


def _finish_specialized_result(
    spec_res: Any,
    detection: DetectionResult,
    passes: list[str],
    unwrapped: int,
    *,
    mv_strings: list[str],
) -> DeobfResult:
    passes.append(f"tool:{spec_res.tool}")
    toks = strip_trivia(tokenize(spec_res.source))
    extracted = _extract_notable_strings(toks)
    meta_strs = (spec_res.metadata or {}).get("recovered_strings")
    extra_strs = meta_strs if isinstance(meta_strs, (list, tuple)) else []
    seen = set(extracted)
    for s in [*extra_strs, *mv_strings]:
        if isinstance(s, str) and s not in seen and len(extracted) < 80:
            seen.add(s)
            extracted.append(s)
    detection.extracted_strings = extracted
    return DeobfResult(
        source=spec_res.source,
        detection=detection,
        passes_applied=passes,
        extracted_strings=extracted,
        unwrapped_layers=unwrapped + 1,
        tool_used=spec_res.tool,
        disasm=getattr(spec_res, "disasm", "") or "",
    )


def deobfuscate(
    source: str,
    *,
    rename_vars: bool = True,
    format_output: bool = True,
    luau_bin: str | None = None,
    tool: str | None = None,
) -> DeobfResult:
    from deobfuscators import normalize_tool_name, resolve_luau_binary, run_deobfuscator, try_auto_deobfuscate

    effective_luau = luau_bin or resolve_luau_binary()
    detection = detect_obfuscator(source)
    passes: list[str] = []
    current = source
    unwrapped = 0
    mv_layers = 0
    mv_strings: list[str] = []

    tool_mode = normalize_tool_name(tool) if tool else "auto"

    if tool_mode not in ("auto", "generic"):
        spec_res = run_deobfuscator(tool_mode, current, luau_bin=effective_luau)
        if not spec_res.ok:
            raise RuntimeError(f"specialized deobfuscator {tool_mode!r} failed: {spec_res.error}")
        return _finish_specialized_result(spec_res, detection, passes, unwrapped, mv_strings=mv_strings)

    if "MoonVeil" in detection.obfuscators and detection.is_vm_obfuscated and effective_luau:
        mv_layers, mv_strings = extract_moonveil_vm_dump(source, effective_luau)
        if mv_layers > 0:
            passes.append("moonveil_vm_dump")
            unwrapped += mv_layers

    for _layer in range(8):
        if tool_mode == "auto":
            spec_res = try_auto_deobfuscate(current, luau_bin=effective_luau)
            if spec_res is not None and spec_res.ok and spec_res.source.strip():
                return _finish_specialized_result(spec_res, detection, passes, unwrapped, mv_strings=mv_strings)

        toks = tokenize(current)

        # Pass 1: escape sequence decoding
        toks, ch1 = _pass_decode_strings(toks)
        if ch1 and "decode_strings" not in passes:
            passes.append("decode_strings")

        # Separate non-trivia tokens for structural passes while keeping comments if single-layer
        nt = strip_trivia(toks)

        # Fixed-point loop: LPH macros + normalize indexing + rotated tables/const inline + register promo + const-local prop + folding + dead code + CFF
        for _iter in range(16):
            iter_changed = False

            nt, c_lph = _pass_unwrap_lph_macros(nt)
            if c_lph:
                iter_changed = True
                if "unwrap_lph_macros" not in passes:
                    passes.append("unwrap_lph_macros")

            nt, c_idx = _pass_normalize_indexing(nt)
            if c_idx:
                iter_changed = True
                if "normalize_indexing" not in passes:
                    passes.append("normalize_indexing")

            nt, c_rot = _pass_decode_rotated_arrays_and_inline_const_tables(nt)
            if c_rot:
                iter_changed = True
                if "inline_const_tables" not in passes:
                    passes.append("inline_const_tables")

            nt, c_reg = _pass_promote_table_registers(nt)
            if c_reg:
                iter_changed = True
                if "promote_table_registers" not in passes:
                    passes.append("promote_table_registers")

            nt, c_prop = _pass_propagate_const_locals(nt, allow_inline_init=bool(detection.obfuscators))
            if c_prop:
                iter_changed = True
                if "propagate_const_locals" not in passes:
                    passes.append("propagate_const_locals")

            nt, c_fold = _pass_fold_calls_and_constants(nt)
            if c_fold:
                iter_changed = True
                if "fold_constants" not in passes:
                    passes.append("fold_constants")

            nt, c_dead = _pass_remove_dead_code(nt)
            if c_dead:
                iter_changed = True
                if "remove_dead_code" not in passes:
                    passes.append("remove_dead_code")

            nt, c_cff = _pass_unflatten_cff(nt)
            if c_cff:
                iter_changed = True
                if "unflatten_cff" not in passes:
                    passes.append("unflatten_cff")

            if not iter_changed:
                break

        # Sugar `ident.Method(ident, ...)` -> `ident:Method(...)`
        sugared: list[Token] = []
        si = 0
        sn = len(nt)
        while si < sn:
            if (
                si + 4 < sn
                and nt[si].kind == "ident"
                and nt[si + 1].text == "."
                and nt[si + 2].kind == "ident"
                and nt[si + 3].text == "("
            ):
                prev_s = sugared[-1] if sugared else None
                if prev_s is None or prev_s.text not in (".", ":"):
                    close_call = _find_matching(nt, si + 3, "(", ")")
                    if close_call is not None:
                        call_args = _split_top_args(nt, si + 4, close_call)
                        if call_args and len(call_args[0]) == 1 and call_args[0][0].kind == "ident" and call_args[0][0].text == nt[si].text:
                            sugared.append(nt[si])
                            sugared.append(Token("punct", ":"))
                            sugared.append(nt[si + 2])
                            sugared.append(Token("punct", "("))
                            for ai, arg_toks in enumerate(call_args[1:]):
                                if ai > 0:
                                    sugared.append(Token("punct", ","))
                                sugared.extend(arg_toks)
                            sugared.append(Token("punct", ")"))
                            if "normalize_method_calls" not in passes:
                                passes.append("normalize_method_calls")
                            si = close_call + 1
                            continue
            sugared.append(nt[si])
            si += 1
        nt = sugared

        # Check if outer shell is `loadstring("...")()` / `load("...")()`
        inner = _try_unwrap_loader(nt)
        if inner is not None and inner != current:
            unwrapped += 1
            if "unwrap_loader" not in passes:
                passes.append("unwrap_loader")
            current = inner
            # Re-run detection on unwrapped layer if outer didn't catch an inner VM
            inner_det = detect_obfuscator(inner)
            for obf in inner_det.obfuscators:
                if obf not in detection.obfuscators:
                    detection.obfuscators.append(obf)
            for sig in inner_det.signatures:
                if sig not in detection.signatures:
                    detection.signatures.append(sig)
            if inner_det.is_vm_obfuscated:
                detection.is_vm_obfuscated = True
            continue

        if rename_vars:
            nt, ch_ren = _pass_rename_confusable_idents(nt)
            if ch_ren and "rename_confusables" not in passes:
                passes.append("rename_confusables")

        extracted = _extract_notable_strings(nt)
        if mv_strings:
            seen_s = set(extracted)
            for s in mv_strings:
                if s not in seen_s and len(extracted) < 80:
                    seen_s.add(s)
                    extracted.append(s)
        detection.extracted_strings = extracted

        if format_output:
            # Preserve leading comments if nothing was stripped at top? Keeping formatted nt is clean & consistent
            formatted = format_luau(nt)
            if formatted != current and "format" not in passes:
                passes.append("format")
            current = formatted
        else:
            current = " ".join(t.text for t in nt)
        break

    return DeobfResult(
        source=current,
        detection=detection,
        passes_applied=passes,
        extracted_strings=detection.extracted_strings,
        unwrapped_layers=unwrapped,
    )
