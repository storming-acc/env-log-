# Integrated Lua / Luau Deobfuscators

Static and hybrid deobfuscators integrated alongside pure-Python static VM devirtualizers sharing a unified Lua 5.1 AST, bytecode IR, and structured lifter (`lua_ast.py`, `luac_lift.py`), plus vendored MIT/BSD pure-Python AST parsing (`_vendor/`).

## Shared Static Infrastructure

- `lua_ast.py` — Pure-Python Lua 5.1 lexer (`lex_lua`), parser (`parse_lua`), AST walkers (`walk_stmts`, `walk_exprs`), expression evaluator (`eval_expr`), and control-flow canonicalizer (`canonicalize_stmts`).
- `luac_lift.py` — Full Lua 5.1 bytecode IR (`LuaProto`, `LuaInstr`, `LuaConst`), standard `.luac` writer (`write_luac`), disassembler (`disassemble_proto`), and control-flow-recovering Lua source lifter (`lift_proto_to_lua`).
- `_vendor/` — Vendored pure-Python MIT/BSD `luaparser`, `antlr4`, and `multimethod` packages used by `ib2_axom` and `moonsec_axom`.
- `__init__.py` — Unified registry, obfuscator detection, process-group timeout management, and routing API (`list_deobfuscators`, `detect_specialized_tools`, `run_deobfuscator`, `try_auto_deobfuscate`).

## Included Tools (`19`)

| ID | Target Family | Engine | Entrypoint | Notes |
|---|---|---|---|---|
| `luraph` | Luraph v14.x / v15.x | Node + Python + Luau | `luraph/deob.js` | Hybrid Luau-AST + SCCP + live-VM devirtualizer & tracer (`DEOB_FAST=1`, honors `LUAU_EXECUTABLE`/`LUAU_AST_EXECUTABLE`). |
| `moonsec` | MoonSec V3 | Python | `moonsec/moonsec_deobf.py` | Pure-Python AST VM solver, superinstruction splitter, Lua 5.1 lifter (`99/100` on `moonsec-v3.zip` corpus; C# reference under `moonsec/csharp/`). |
| `moonsec_axom` | MoonSec V2 / V3 | Python | `moonsec_axom/deobf.py` | Pure-Python MoonSec V2 (`rundevirtv2static.py` + `luau-ast`) and V3 (`v3vmtrace.py`) static devirtualizer. |
| `ib2` | IronBrew2 / IB2JS / AztupBrew | Python | `ib2/ib2_deobf.py` | Pure-Python base-36 LZW decoder, XOR chunk reader, mutated BST solver, superop lifter (`48/48` live IB2 builds). |
| `ib2_axom` | IronBrew2 / AztupBrew | Python | `ib2_axom/processor.py` | Python/`luaparser` IronBrew2 V2.7.0/2.7.1 & AztupBrew V2.7.2 AST devirtualizer. |
| `f77` | 77fuscator | Python | `f77/deobf77.py` | Pure-Python 6-layer XOR/LZ77 decoder, BST/opcode classifier, Lua 5.1 lifter (C# reference under `f77/csharp/`). |
| `prometheus` | Prometheus / WeAreDevs | Node.js | `prometheus/bin/pdeobf.js` | Prometheus constant pool, string encryption & VM devirtualizer. |
| `prom_axom` | Prometheus / WeAreDevs | Node.js | `prom_axom/deobfuscator.js` | Extended Prometheus/WeAreDevs AST & constant-pool solver. |
| `promdeobf` | Prometheus / Luau | Node.js | `promdeobf/main.js` | Offline AST + Luau constant extraction (`mods/luau_shim.js`, zero external WASM dependency). |
| `clyde` | Clyde | Node.js | `clyde/cli.js` | Clyde static AST + bytecode devirtualizer. |
| `hercules` | Hercules | Python | `hercules/deobfhercules.py` | Hercules payload decoder, Lua 5.4 / custom VM decompiler. |
| `ironveil` | Ironveil | Node.js | `ironveil/index.js` | Ironveil string table / table-rotation deobfuscator & formatter. |
| `luaobfuscator` | LuaObfuscator | Python (Node fallback) | `luaobfuscator_py/cli.py` | Pure-Python ChaoticGood/Evil/VM solver (`luaobfuscator_py/`) with Node.js fallback (`luaobfuscator/index.js`). |
| `moonveil` | MoonVeil v1.4.x / beta | Python + Luau | `moonveil/moonveil_decompile.py` | MoonVeil proto devirtualizer, beta dump harvester & string extractor (`MOONVEIL_OUT_DIR` isolated). |
| `snowveil` | SnowVeil | Node.js | `snowveil/deobf.js` | SnowVeil VM & macro-stream static lifter. |
| `voltfuscator` | Voltfuscator v8.x | Python | `voltfuscator/voltfuscatordeobfuscate.py` | Pure-Python Voltfuscator constant & VM decoder. |
| `wynfuscate` | wYnFuscate | Python | `wynfuscate/wynfuscate_deobfuscator.py` | Pure-Python wYnFuscate VM lifter, disassembler & bootstrap string extractor. |
| `arcway` | Arcway | Python | `arcway_deobf.py` | Keyed container permutation decoder & conservative Lua 5.1 recovery. |
| `luau_vm_v3` | Luau VM v3 | Python | `luau_vm_v3/deobf_v3.py` | Manifest decoder, VM container extractor & control-flow analyzer. |

## Usage

From `envlog.py`:

```bash
# List integrated specialized deobfuscators and host availability
python3 envlog.py --list-deobfs

# Auto-detect (specialized VM lifter or generic passes) and output clean Lua source
python3 envlog.py target.lua --deobf-only

# Force a specific deobfuscator engine before envlog runtime tracing
python3 envlog.py target.lua --deobf-tool luraph
python3 envlog.py target.lua --deobf-tool moonsec
python3 envlog.py target.lua --deobf-tool ib2 --deobf-only
```

Direct standalone CLI examples:

```bash
python3 -m deobfuscators.moonsec.moonsec_deobf input.lua -o out.lua
python3 -m deobfuscators.ib2.ib2_deobf input.lua -o out.lua
python3 -m deobfuscators.f77.deobf77 input.lua -o out.lua
```
