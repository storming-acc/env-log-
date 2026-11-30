# Custom Luau VM Deobfuscator — v3 (PARTIAL source recovery)

IMPORTANT: This is **not** a complete semantic deobfuscator or recovered original Lua source.
The decoded input contains a keyed virtual machine. The recovered 10 prototype images
and 1,445 instructions are authenticity checked. This package also produces an
experimental control-flow-level Lua 5.4 translation that contains 11 explicit
unresolved sites for this sample, **unverified compound handler semantics**, and
**unreconstructed closure captures**, so it must **not** be treated as a faithful
runnable replacement for the input. It is not Luau-compatible because Lua's
`goto` is unsupported by Roblox Luau. The translation was **syntax checked**
against the Lua 5.4 parser, but **not executed or equivalence tested**.

## Run

From this directory, run:

    py deobf_v3.py sample.lua -o recovered

Outputs include:
- `recovered/control_flow_lua54.lua` — Lua 5.4 control-flow lifting, partially resolved
- `recovered/vm_ir.json` — decrypted instructions and CFG
- `recovered/lifted_lua_all.luau` — annotated source-like listing
- `recovered/recovered_constants.json` — verified constant-use decodings
- `recovered/report.json`, `report_v3.json` — honest statuses and unresolved sites

### Testing static stages

    py selftest_devirtualizer.py sample.lua sample_renamed.lua

This tool supports the known concrete VM format, **not every possible obfuscation**
or all future versions. `deobf_v3.py` returns success for the static recovery,
not for fully reconstructed executable source. Do not run unknown code without
reviewing the effects of its Roblox calls.
