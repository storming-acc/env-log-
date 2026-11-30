# Integrated Lua / Luau Deobfuscators

Static and hybrid deobfuscators integrated from `storming-acc/encrypt-x-deobf-all-` alongside pure-Python static VM devirtualizers sharing a unified Lua 5.1 AST, bytecode IR, and structured lifter (`lua_ast.py`, `luac_lift.py`).

## Shared Static Infrastructure

- `lua_ast.py` — Pure-Python Lua 5.1 lexer (`lex_lua`), parser (`parse_lua`), AST walkers (`walk_stmts`, `walk_exprs`), expression evaluator (`eval_expr`), and control-flow canonicalizer (`canonicalize_stmts`).
- `luac_lift.py` — Full Lua 5.1 bytecode IR (`LuaProto`, `LuaInstr`, `LuaConst`), standard `.luac` writer (`write_luac`), disassembler (`disassemble_proto`), and control-flow-recovering Lua source lifter (`lift_proto_to_lua`).
- `__init__.py` — Unified registry, obfuscator detection, and routing API (`list_deobfuscators`, `detect_specialized_tools`, `run_deobfuscator`, `try_auto_deobfuscate`).

## Included Tools (`13`)

| ID | Target Family | Engine | Entrypoint | Notes |
|---|---|---|---|---|
| `moonsec` | MoonSec V3 | Python | `moonsec/moonsec_deobf.py` | Pure-Python AST VM solver, superinstruction splitter, Lua 5.1 lifter (`99/100` on `moonsec-v3.zip` corpus; C# reference under `moonsec/csharp/`). |
| `ib2` | IronBrew2 / IB2JS / AztupBrew | Python | `ib2/ib2_deobf.py` | Pure-Python base-36 LZW decoder, XOR chunk reader, mutated BST solver, superop lifter (`48/48` live IB2 builds). |
| `f77` | 77fuscator | Python | `f77/deobf77.py` | Pure-Python 6-layer XOR/LZ77 decoder, BST/opcode classifier, Lua 5.1 lifter (C# reference under `f77/csharp/`). |
| `prometheus` | Prometheus | Node.js | `prometheus/bin/pdeobf.js` | Prometheus constant pool, string encryption & VM devirtualizer. |
| `promdeobf` | PromDeobf | Node.js | `promdeobf/main.js` | Offline AST + Luau constant extraction (`mods/luau_shim.js`, zero external WASM dependency). |
| `clyde` | Clyde | Node.js | `clyde/cli.js` | Clyde static AST + bytecode devirtualizer. |
| `hercules` | Hercules | Python | `hercules/deobfhercules.py` | Hercules payload decoder, Lua 5.4 / custom VM decompiler. |
| `ironveil` | Ironveil | Node.js | `ironveil/index.js` | Ironveil string table / table-rotation deobfuscator & formatter. |
| `luaobfuscator` | LuaObfuscator | Node.js | `luaobfuscator/index.js` | LuaObfuscator AST solver, VM reconstructor & disassembler. |
| `moonveil` | MoonVeil v1.4.x | Python + Luau | `moonveil/moonveil_decompile.py` | MoonVeil proto devirtualizer, trace reconstructor & string extractor (`moonveil_auto.py`). |
| `snowveil` | SnowVeil | Node.js | `snowveil/deobf.js` | SnowVeil VM & macro-stream static lifter. |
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
python3 envlog.py target.lua --deobf-tool moonsec
python3 envlog.py target.lua --deobf-tool ib2 --deobf-only
```

Direct standalone CLI examples:

```bash
python3 -m deobfuscators.moonsec.moonsec_deobf input.lua -o out.lua
python3 -m deobfuscators.ib2.ib2_deobf input.lua -o out.lua
python3 -m deobfuscators.f77.deobf77 input.lua -o out.lua
```
