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

## Termux / Non-x86_64 Hosts

All Python and Node.js resolvers validate ELF architecture and `PT_INTERP` ABI
compatibility before selecting a vendored binary, so `x86_64` glibc binaries in
`bin/` will never be picked on Termux (`aarch64`/Android Bionic) or macOS.

To build native patched Luau `0.748` binaries on Termux (with only `python` and
`clang`, no `cmake`/`make`):

```bash
python ../build_luau.py          # from bin/, or `python build_luau.py` from repo root
```

Compiled binaries are placed in `bin/local/` (gitignored and checked ahead of
`bin/` and `PATH`), or pass `--install` to copy them to `$PREFIX/bin`.
