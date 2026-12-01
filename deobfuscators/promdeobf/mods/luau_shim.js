'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');

function _isCompat(p) {
  try {
    const { isCompatibleBinary } = require(path.resolve(__dirname, '..', '..', 'luraph', 'src', 'harness'));
    return isCompatibleBinary(p);
  } catch {
    return fs.existsSync(p);
  }
}

function resolveLuau() {
  const exe = process.platform === 'win32' ? 'luau.exe' : 'luau';
  const repoLocalBin = path.resolve(__dirname, '..', '..', '..', 'bin', 'local', exe);
  const repoBin = path.resolve(__dirname, '..', '..', '..', 'bin', exe);
  const pathDirs = (process.env.PATH || '').split(path.delimiter).filter(Boolean);
  if (process.env.PREFIX) {
    const pbin = path.join(process.env.PREFIX, 'bin');
    if (!pathDirs.includes(pbin)) pathDirs.push(pbin);
  }

  for (const envVal of [process.env.LUAU_EXECUTABLE, process.env.LUAU_BIN, process.env.MOONVEIL_LUAU]) {
    if (!envVal) continue;
    let target = null;
    if (fs.existsSync(envVal)) {
      target = envVal;
    } else if (!envVal.includes('/') && !envVal.includes('\\')) {
      for (const dir of pathDirs) {
        const p = path.join(dir, envVal);
        if (fs.existsSync(p) && _isCompat(p)) { target = p; break; }
      }
    }
    if (target) {
      if (process.platform !== 'win32') {
        try { fs.accessSync(target, fs.constants.X_OK); }
        catch { try { fs.chmodSync(target, 0o755); } catch {} }
      }
      return target;
    }
  }

  for (const cand of [repoLocalBin, repoBin]) {
    if (_isCompat(cand)) {
      if (process.platform !== 'win32') {
        try { fs.accessSync(cand, fs.constants.X_OK); }
        catch { try { fs.chmodSync(cand, 0o755); } catch {} }
      }
      return cand;
    }
  }

  for (const dir of pathDirs) {
    const p = path.join(dir, exe);
    if (_isCompat(p)) {
      if (process.platform !== 'win32') {
        try { fs.accessSync(p, fs.constants.X_OK); }
        catch { try { fs.chmodSync(p, 0o755); } catch {} }
      }
      return p;
    }
  }
  return exe;
}

function luaQuoteArg(v) {
  if (v === null || v === undefined) return 'nil';
  if (typeof v === 'boolean') return v ? 'true' : 'false';
  if (typeof v === 'number') return Number.isFinite(v) ? String(v) : '0';
  const s = String(v);
  let out = '"';
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    if (code === 0x5c) out += '\\\\';
    else if (code === 0x22) out += '\\"';
    else if (code === 0x0a) out += '\\n';
    else if (code === 0x0d) out += '\\r';
    else if (code === 0x09) out += '\\t';
    else if (code >= 0x20 && code <= 0x7e) out += s[i];
    else out += '\\' + String(code).padStart(3, '0');
  }
  return out + '"';
}

const HARNESS = `
local function __jsonEscape(s)
    local out = {}
    for i = 1, #s do
        local b = string.byte(s, i)
        if b == 92 then out[#out+1] = "\\\\\\\\"
        elseif b == 34 then out[#out+1] = "\\\\\\""
        elseif b == 8 then out[#out+1] = "\\\\b"
        elseif b == 12 then out[#out+1] = "\\\\f"
        elseif b == 10 then out[#out+1] = "\\\\n"
        elseif b == 13 then out[#out+1] = "\\\\r"
        elseif b == 9 then out[#out+1] = "\\\\t"
        elseif b < 32 or b > 126 then out[#out+1] = string.format("\\\\u%04x", b)
        else out[#out+1] = string.char(b) end
    end
    return '"' .. table.concat(out) .. '"'
end
local function __jsonVal(v)
    local tv = type(v)
    if v == nil then return "null"
    elseif tv == "boolean" then return v and "true" or "false"
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        return string.format("%.17g", v)
    elseif tv == "string" then return __jsonEscape(v)
    elseif tv == "function" then return '"__FN__"'
    elseif tv == "table" then
        local arr = {}
        local n = #v
        for i = 1, n do arr[i] = __jsonVal(v[i]) end
        return "[" .. table.concat(arr, ",") .. "]"
    end
    return "null"
end
local __res = { __MAIN__() }
local __parts = {}
for i = 1, #__res do __parts[i] = __jsonVal(__res[i]) end
print("__SHIM_JSON__:" .. "[" .. table.concat(__parts, ",") .. "]")
`;

function execLuauChunk(luauBin, wrappedCode) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'promdeobf_shim_'));
  const file = path.join(dir, 'run.luau');
  fs.writeFileSync(file, wrappedCode, 'latin1');
  try {
    const proc = spawnSync(luauBin, [file], { encoding: 'utf8', timeout: 15000 });
    if (proc.error) throw proc.error;
    const out = proc.stdout || '';
    const line = out.split(/\r?\n/).find((l) => l.startsWith('__SHIM_JSON__:'));
    if (!line) {
      throw new Error((proc.stderr || out || `luau exited with ${proc.status}`).trim());
    }
    return JSON.parse(line.slice('__SHIM_JSON__:'.length));
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

class LuauState {
  constructor(luauBin) {
    this.luauBin = luauBin;
  }

  static async createAsync() {
    return new LuauState(resolveLuau());
  }

  loadstring(code) {
    const luauBin = this.luauBin;
    return async (...topArgs) => {
      const wrapped = `local function __MAIN__(...)\n${code}\nend\n` +
        HARNESS.replace('__MAIN__()', `__MAIN__(${topArgs.map(luaQuoteArg).join(', ')})`);
      const values = execLuauChunk(luauBin, wrapped);
      return values.map((v) => {
        if (v !== '__FN__') return v;
        return async (...fnArgs) => {
          const callWrapped =
            `local function __FACTORY__(...)\n${code}\nend\n` +
            `local function __MAIN__()\n` +
            `  local __fn = __FACTORY__()\n` +
            `  if type(__fn) == "function" then return __fn(${fnArgs.map(luaQuoteArg).join(', ')}) end\n` +
            `  return __fn\n` +
            `end\n` +
            HARNESS;
          return execLuauChunk(luauBin, callWrapped);
        };
      });
    };
  }
}

module.exports = { LuauState };
