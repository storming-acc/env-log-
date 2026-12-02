# envlog

Runs a Luau/Roblox script natively in the Luau VM against a *real* (non-symbolic)
Roblox API mock and reconstructs what it did as readable pseudo-source: object
creation, property writes, service lookups, method calls, and `print`/`warn`
calls, all in the order they occurred.

This differs from a "ghost object" tracer (which turns unknown calls into
named placeholders so VM-obfuscated bytecode can be read back as source). Here,
Roblox datatypes (`Vector3`, `CFrame`, `Color3`, `UDim2`, ...) have real computed
values and equality, common `Instance` classes have inheritance chains and real
default properties, signals fire real listeners, and unknown properties read as
`nil` instead of crashing or fabricating placeholders.

## Requirements

- Python 3.10+ (host installation)
- Node.js (host installation; optional unless running Node-based deobfuscators such as `luraph`, `prometheus`, `prom_axom`, `promdeobf`, `clyde`, `ironveil`, `snowveil`)
- Prebuilt `luau` / `luau.exe` and `luau-ast` / `luau-ast.exe` binaries for `x86_64` (Linux glibc & Windows) are vendored in `bin/` (with `LUAU_EXECUTABLE` / `LUAU_AST_EXECUTABLE` supported as overrides).
- **Termux / Android (ARM64 / ARM / x86_64) or non-x86_64 hosts**: vendored `x86_64` glibc binaries are automatically skipped via ELF/ABI compatibility checks. Install `pkg install python clang nodejs` and build native patched Luau `0.748` binaries directly (no `cmake`/`make` required):

```bash
python build_luau.py
```

This compiles `luau` and `luau-ast` with `clang++` into `bin/local/` (automatically prioritized over `bin/`), or pass `--install` to also copy them into `$PREFIX/bin`.

## Usage

```bash
python3 envlog.py script.luau
python3 envlog.py script.luau --budget 5e8 --timeout 60
python3 envlog.py script.luau --json
python3 envlog.py - --raw < snippet.luau
```

Override the Luau binary if needed:

```bash
LUAU_EXECUTABLE=/path/to/luau python3 envlog.py script.luau
```

### Options

- `input`: Path to `.luau`/`.lua` script, or `-` to read from stdin
- `--budget N`: Sandbox operation budget (default `2e8`)
- `--timeout SEC`: Wall-clock timeout in seconds (default `60`)
- `--max-instances N`: Maximum `Instance` allocations (default `200000`)
- `-O, --opt {0,1,2}`: Luau compiler optimization level (default `1`)
- `--json`: Emit structured JSON (`events`, `raw_prints`, `summary`, errors) to stdout
- `--raw`: Emit only raw `print`/`warn` output to stdout
- `--filter KINDS`: Comma-separated event kinds (`create,set,call,getservice,get,httpget,httppost,print,warn,stdlib,return`)
- `--log-reads`: Also log `Instance` property reads
- `--log-unknown`: Include unknown `Instance` property accesses in `SUMMARY`
- `--no-summary`: Suppress `SUMMARY` on stderr
- `--strict-exit`: Exit with status `1` if the script throws a runtime error
- `--strict-members`: Error on unknown `Instance` member accesses (Roblox strict mode)
- `--trace-stdlib`: Wrap key stdlib decoders (`string.char`, `string.sub`, `table.concat`, `table.unpack`, `tostring`, `tonumber`, `select`, `loadstring`) under `debug.info` `"[C]"` masking and log decoded constants (`stdlib` events)
- `--executor`: Enable Roblox executor (UNC) globals (`getgenv`, `getrenv`, `gethui`, `cloneref`, `crypt`, `Drawing`, `request`, in-memory virtual FS, etc.) — enabled by default in the CLI
- `--no-executor`: Run in standard Roblox client mode without executor globals (recommended for normal Roblox scripts and scripts with startup executor blacklists)
- `--executor-name NAME`: Executor name returned by `identifyexecutor()` / `getexecutorname()` (default `"Wave"`)
- `--deobf`: Apply static deobfuscation (auto-routing to specialized devirtualizers + generic simplification passes) before execution
- `--deobf-only`: Run static deobfuscation only and emit simplified Luau source without executing
- `--deobf-tool TOOL`: Force a specific specialized static deobfuscator (`auto`, `generic`, `luraph`, `moonsec`, `moonsec_axom`, `ib2`, `ib2_axom`, `f77`, `prometheus`, `prom_axom`, `promdeobf`, `clyde`, `hercules`, `ironveil`, `luaobfuscator`, `moonveil`, `snowveil`, `voltfuscator`, `wynfuscate`, `arcway`, `luau_vm_v3`)
- `--list-deobfs`: List all integrated static deobfuscators and runtime availability
- `--detect-obf`: Detect obfuscator watermarks/signatures without executing
- `--no-rename`: Keep original confusable identifier names during `--deobf`/`--deobf-only`

## Example

Input:

```luau
local Players = game:GetService("Players")
local p = Instance.new("Part")
p.Size = Vector3.new(10, 1, 10)
p.Parent = workspace
print(p.Name, p.Size.X)
```

Output (`stdout`):

```luau
local players = game:GetService("Players")
local part = Instance.new("Part")
part.Size = Vector3.new(10, 1, 10)
part.Parent = workspace
print("Part", 10)
```

Summary (`stderr`):

```text
SUMMARY	events=5	ops=665	instances=1	class:Backpack=1	class:Camera=1	class:DataModel=1	class:DebugSettings=1	class:GlobalSettings=1	class:Humanoid=1	class:LocalScript=1	class:Model=1	class:NetworkSettings=1	class:Part=3	class:PhysicsSettings=1	class:Player=1	class:PlayerGui=1	class:PlayerScripts=1	class:Players=1	class:RenderSettings=1	class:Terrain=1	class:UserGameSettings=1	class:UserSettings=1	class:Workspace=1	service:Players=1
```

## What's real vs. what's a stub

- **Luau language & stdlibs**: Executes natively in the Luau VM — supports type
  annotations, string interpolation, generalized iteration, `if-then-else`
  expressions, `+=` compound operators, `bit32`, `buffer`, `vector`, `utf8`,
  and `task` (`wait`, `spawn`, `defer`, `delay`, `cancel`, `synchronize`/`desynchronize`).
- **DataTypes (`mock.luau`)**: 35 types (`Vector3`, `Vector2`, `Vector3int16`,
  `Vector2int16`, `CFrame`, `Color3`, `BrickColor`, `UDim`, `UDim2`, `Ray`,
  `Rect`, `NumberRange`, `NumberSequence`, `NumberSequenceKeypoint`,
  `ColorSequence`, `ColorSequenceKeypoint`, `Region3`, `Region3int16`,
  `TweenInfo`, `PhysicalProperties`, `Axes`, `Faces`, `Random`, `RaycastParams`,
  `OverlapParams`, `PathWaypoint`, `FloatCurveKey`, `RotationCurveKey`,
  `CatalogSearchParams`, `DockWidgetPluginGuiInfo`, `SharedTable`, `DateTime`,
  `Font`, `Content`, `Path2DControlPoint`)
  with real math, `typeof()`, locked metatables, and constructor formatting.
- **Class hierarchy & defaults (`defaults.luau`)**: Roblox class inheritance
  links (`Object` root, creatable classes validated by `Instance.new`) and
  default properties for common classes (`BasePart`, `Part`, `Model`,
  `Humanoid`, `Sound`, `GuiObject`, `TextLabel`, `ValueBase`, `ModuleScript`,
  `FloatCurve`, `Vector3Curve`, `Path2D`, `DataModel`, ...).
- **Runtime & Services (`sandbox.luau`, `enums.luau`, `crypto.luau`)**: Locked
  `Enum`/`EnumType`/`EnumItem` (`FromName`, `FromValue`) across 664 canonical Roblox categories (with
  deprecated item aliases); `RBXScriptSignal` (`Connect`, `Once`, `Wait`,
  `Disconnect`) firing `ChildAdded`/`Removed`, `DescendantAdded`/`Removing`,
  `AncestryChanged`, `Changed`, `GetPropertyChangedSignal`, `AttributeChanged`,
  `Destroying`, `BindableEvent`/`BindableFunction`; `Clone`, `Destroy`,
  `WaitForChild`, `FindFirstChild*`, `FindFirstAncestor*`, tags & attributes,
  property sync (`Position`/`CFrame`, `Color`/`BrickColor`,
  `ClockTime`/`TimeOfDay`, `Playing`/`IsPlaying`); `Players` (with
  `LocalPlayer`, `Character` rig, and `CreateHumanoidModelFromUserIdAsync`), `Lighting`, `RunService` (frame & gravity stepping
  on `wait`/`Wait()`), `HttpService` (`JSONEncode`/`Decode` with `zbase64`, `GetAsync`,
  `PostAsync`, `RequestAsync`), `EncodingService` (`ComputeBufferHash`/`ComputeStringHash` with MD5/SHA1/SHA256/SHA384/SHA512/Blake2b/Blake3, Zstd compress/decompress), `LogService`, `TweenService`, `CollectionService`, `Debris`,
  `UserInputService`, `ContextActionService`, `StarterGui`, `CoreGui`, `GuiService`, `Stats`, `SoundService`,
  `TeleportService`, `MarketplaceService`, `ReflectionService`, `settings()`/`UserSettings()`; `ModuleScript`
  execution/caching via `require()`.
- **Unknown APIs**: Unknown properties read as `nil` (optionally tracked with
  `--log-unknown` or `--json`) so scripts degrade gracefully without crashing
  or receiving fabricated values.

## Client vs. Executor Mode & Observation Boundary

- **Two distinct surfaces (`--no-executor` vs. `--executor`)**: Exploit scripts
  call executor globals (`getgenv`, `hookfunction`, `writefile`, `Drawing`,
  etc.), while standard Roblox client scripts—including protected client scripts
  with startup executor blacklists—abort or alter execution if any executor
  global is non-`nil`. Pass `--no-executor` on the CLI when running non-executor
  client scripts. The HTTP server (`api_server.py`) defaults to `env="auto"`,
  which runs `--no-executor` first and only retries with `--executor` if a script
  errors on a missing executor global; pass `"env": "client"` or `"env": "executor"`
  to enforce either mode explicitly.
- **What `envlog` observes (and its limits)**: `envlog` logs actions that cross
  the Roblox host boundary (`Instance` creation, property writes, signals,
  service calls, HTTP requests, `print`/`warn`). Purely internal Lua computation
  or constant decoding is not logged by default; pass `--trace-stdlib` (or
  `"trace_stdlib": true` in the API) to log decoded `string.char`/`string.sub`/
  `table.concat`/`loadstring` outputs while keeping `debug.info(fn, "slnaf")`
  returning `"[C]", -1` via the sandbox's `safeInfo` stand-in oracle. Scripts
  that abort on startup integrity probes (`debug.info`, environment checks,
  missing live `PlaceId`/server assets) or decode constants without calling
  tracked stdlib APIs remain outside dynamic observation and should be paired
  with `--deobf` / `--deobf-only` static lifting.

## Files

- `bin/` — Vendored patched Luau (`luau`, `luau.exe`) and AST (`luau-ast`, `luau-ast.exe`) binaries
- `envlog.py` — Python CLI runner, payload encoder, timeout supervisor, and formatters
- `whlist_fetcher.py` — Standalone Luau whitelist/loader fetcher CLI & library (`Luarmor`, `Junkie`, `FlowAuth`, `ObscuraVM`, and generic multi-hop HTTP URL resolution)
- `api_server.py` — Zero-dependency HTTP API and Web UI (`0.0.0.0:8000`, `--ttl 300` auto-stop, GitHub/Gist link resolution)
- `deobf.py` — Obfuscator detector and static deobfuscation/routing orchestrator (`Luraph`, `MoonVeil`, `Moonsec`, `IronBrew2`, `77fuscator`, `PSU`, `Prometheus`, `Hercules`, `Clyde`, `Ironveil`, `SnowVeil`, `Arcway`, `Voltfuscator`, `wYnFuscate`, `Boronide`, `Centurion`, `Fulcrum`, `SynapseXen`, `WeAreDevs`, `LuaObfuscator`: auto-routes to specialized VM lifters in `deobfuscators/` and falls back to multi-pass static simplification, CFF unflattening, string/constant folding, and formatting)
- `deobfuscators/` — Unified registry and 19 integrated static/hybrid deobfuscators (`luraph`, `moonsec`, `moonsec_axom`, `ib2`, `ib2_axom`, `f77`, `prometheus`, `prom_axom`, `promdeobf`, `clyde`, `hercules`, `ironveil`, `luaobfuscator`, `moonveil`, `snowveil`, `voltfuscator`, `wynfuscate`, `arcway`, `luau_vm_v3`) plus shared Lua 5.1 AST & bytecode IR/lifter (`lua_ast.py`, `luac_lift.py`, `_vendor/`); see `deobfuscators/README.md`
- `run_target.luau` — Target compiler/runner, coroutine/environment isolation, and `task` scheduler
- `sandbox.luau` — Roblox `Instance`, `Enum`, signal, service, and event logger runtime
- `executor.luau` — Virtual executor (UNC) globals and in-memory filesystem (enabled by default)
- `enums.luau` — Canonical Roblox `Enum` value tables and deprecated item aliases
- `mock.luau` — Roblox DataType math, locked proxies, and pseudo-source formatters
- `defaults.luau` — Roblox class hierarchy (`SUPERCLASS`), creatability, and default property builders
- `crypto.luau` — Pure-Luau cryptography, hashing, Base64, LZ4, and RFC 8878 Zstd codec
- `json.luau` — Strict JSON encoder/decoder for `HttpService` and IPC
- `tests/test_luau.luau` — Luau unit & integration test suite
- `tests/test_cli.py` — End-to-end CLI test suite
- `tests/test_api.py` — HTTP API, env mode (`auto`/`client`/`executor`), and TTL shutdown test suite
- `tests/test_deobf.py` — Static deobfuscator unit & semantic-equivalence tests
- `tests/test_specialized_deobfs.py` — Specialized devirtualizer & CLI routing test suite

## Safety

Target scripts execute in a strictly whitelisted Luau environment inside an
isolated coroutine with `getfenv`/`setfenv` stack-walk guards, sanitized
`debug.info`/`debug.traceback` wrappers (hiding host runner paths and masking
sandbox API closures as `[C]`), and no access to host filesystem, network, OS
execution, or `debug` memory inspection (`io`, `package`, `os.execute`, etc. are
omitted). Execution is bounded by an operation budget (`--budget`), `Instance`
allocation limit (`--max-instances`), and a wall-clock timeout (`--timeout`).

## Testing

```bash
# Type-check all Luau modules in strict mode
luau-analyze --mode=strict crypto.luau json.luau mock.luau enums.luau defaults.luau sandbox.luau executor.luau run_target.luau tests/test_luau.luau

# Run Luau unit tests directly
luau tests/test_luau.luau

# Run full CLI + Luau test suite
python3 -m unittest discover -s tests -v
```
