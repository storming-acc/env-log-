# Vendored Luau Binaries

Prebuilt Luau runtime and AST binaries used automatically by `envlog.py`,
`api_server.py`, and the integrated deobfuscators (`luraph`, `moonsec_axom`,
`moonveil`, `promdeobf`):

- `luau.exe` / `luau` — Luau CLI (`x86_64`, Windows `0.739` / Linux `0.748`)
  with `VM/src/lveclib.cpp` patched so the `vector` metatable stays writable
  for Roblox `Vector3` shims.
- `luau-ast.exe` / `luau-ast` — Luau AST JSON emitter (`Luau.Ast.CLI`).

Override any binary path via environment variables (`LUAU_EXECUTABLE`,
`LUAU_BIN`, `LUAU_AST_EXECUTABLE`, `LUAU_AST_BIN`). Host `python` and `node`
runtimes are expected from the system environment and are not vendored.
