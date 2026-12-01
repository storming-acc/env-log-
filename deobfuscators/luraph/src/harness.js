'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const { spawn } = require('child_process');
const https = require('https');
const http = require('http');

const HERE = __dirname;
const LOCAL_BIN = path.join(HERE, '..', 'bin');
const REPO_BIN = path.join(HERE, '..', '..', '..', 'bin');
const REPO_LOCAL_BIN = path.join(REPO_BIN, 'local');
const BIN = fs.existsSync(LOCAL_BIN) ? LOCAL_BIN : REPO_BIN;

function isAndroidTermux() {
  if (process.platform === 'android') return true;
  if (process.env.TERMUX_VERSION) return true;
  if ((process.env.PREFIX || '').includes('com.termux')) return true;
  return fs.existsSync('/system/bin/linker64') || fs.existsSync('/system/bin/linker');
}

function _hostElfMachines() {
  const arch = os.arch();
  if (arch === 'x64') return new Set([0x3e]);
  if (arch === 'arm64') return new Set([0xb7]);
  if (arch === 'arm') return new Set([0x28]);
  if (arch === 'ia32') return new Set([0x03]);
  if (arch === 'riscv64') return new Set([0xf3]);
  return null;
}

function isCompatibleBinary(filePath) {
  if (!filePath || !fs.existsSync(filePath)) return false;
  let stat;
  try { stat = fs.statSync(filePath); } catch { return false; }
  if (!stat.isFile()) return false;
  if (process.env.ENVLOG_SKIP_ARCH_CHECK === '1') return true;

  let fd;
  let hdr;
  try {
    fd = fs.openSync(filePath, 'r');
    const buf = Buffer.alloc(65536);
    const n = fs.readSync(fd, buf, 0, buf.length, 0);
    hdr = buf.subarray(0, n);
  } catch {
    return false;
  } finally {
    if (fd !== undefined) { try { fs.closeSync(fd); } catch {} }
  }

  if (!hdr.length) return false;
  if (hdr[0] === 0x23 && hdr[1] === 0x21) return true; // #! script

  // Windows PE
  if (hdr[0] === 0x4d && hdr[1] === 0x5a) return process.platform === 'win32';
  if (process.platform === 'win32') return /\.(exe|bat|cmd)$/i.test(filePath);

  // Mach-O
  if (hdr.length >= 4) {
    const m32 = hdr.readUInt32BE(0);
    if (m32 === 0xfeedface || m32 === 0xcefaedfe || m32 === 0xfeedfacf || m32 === 0xcffaedfe || m32 === 0xcafebabe) {
      return process.platform === 'darwin';
    }
  }

  // ELF
  if (hdr.length >= 4 && hdr[0] === 0x7f && hdr[1] === 0x45 && hdr[2] === 0x4c && hdr[3] === 0x46) {
    if (process.platform === 'darwin' || hdr.length < 64) return false;
    const eiClass = hdr[4];
    const eiData = hdr[5];
    if ((eiClass !== 1 && eiClass !== 2) || (eiData !== 1 && eiData !== 2)) return false;
    const le = eiData === 1;
    const u16 = off => le ? hdr.readUInt16LE(off) : hdr.readUInt16BE(off);
    const u32 = off => le ? hdr.readUInt32LE(off) : hdr.readUInt32BE(off);
    const u64 = off => Number(le ? hdr.readBigUInt64LE(off) : hdr.readBigUInt64BE(off));

    const eMachine = u16(18);
    const allowed = _hostElfMachines();
    if (allowed && !allowed.has(eMachine)) return false;

    const ePhoff = eiClass === 2 ? u64(32) : u32(28);
    const ePhentsize = eiClass === 2 ? u16(54) : u16(42);
    const ePhnum = eiClass === 2 ? u16(56) : u16(44);
    if (ePhoff > 0 && ePhentsize >= 32 && ePhnum > 0 && ePhoff + ePhentsize * ePhnum <= hdr.length) {
      for (let i = 0; i < ePhnum; i++) {
        const off = ePhoff + i * ePhentsize;
        const pType = u32(off);
        if (pType === 3) { // PT_INTERP
          const pOffset = eiClass === 2 ? u64(off + 8) : u32(off + 4);
          const pFilesz = eiClass === 2 ? u64(off + 32) : u32(off + 16);
          if (pFilesz > 0 && pOffset + pFilesz <= hdr.length) {
            const raw = hdr.subarray(pOffset, pOffset + pFilesz);
            const nul = raw.indexOf(0);
            const interp = raw.subarray(0, nul === -1 ? raw.length : nul).toString('ascii');
            if (interp && !fs.existsSync(interp)) return false;
          }
        }
      }
    }
    return true;
  }

  return true;
}

// On desktop Linux, run luau under a hard virtual-memory limit so a runaway trace
// (a loop that balloons the capture tables/buffers) dies with a clean ENOMEM
// instead of being OOM-killed and taking the whole service down with a 502.
// Default 4 GB stays under a typical 6 GB service cgroup with room for node+python.
// Disabled on Android/Termux (no /bin/bash and RLIMIT_AS breaks Android mmap) or
// when DEOB_LUAU_MEM_KB=0.
function luauCmd(luau, args) {
  const memKb = process.env.DEOB_LUAU_MEM_KB || '4194304';
  if (process.platform === 'linux' && !isAndroidTermux() && memKb !== '0') {
    const shell = ['/bin/bash', '/bin/sh'].find(s => fs.existsSync(s));
    if (shell) {
      const q = s => "'" + String(s).replace(/'/g, "'\\''") + "'";
      const line = `ulimit -v ${parseInt(memKb, 10)} 2>/dev/null; exec ${[luau, ...args].map(q).join(' ')}`;
      return [shell, ['-c', line]];
    }
  }
  return [luau, args];
}

// Protocol constants shared with the Python core and the Luau runtime (see
// protocol.json at the repo root and runtime/envlog.luau's PROTO table).
const PROTO = JSON.parse(fs.readFileSync(path.join(HERE, '..', 'protocol.json'), 'utf8'));
const HEARTBEAT = PROTO.heartbeat_seconds;
const STALL = PROTO.stall_seconds;

function protoLua() {
  const ch = PROTO.chunk_hash;
  return `local PROTO = { hash_mult = ${ch.multiplier}, hash_mod = ${ch.modulus}, hash_stride = ${ch.stride}, chunk_min = ${ch.min_len} }`;
}
const PROTO_LINE_RE = /local PROTO = \{[^}]*\}/;

// Per-run protocol nonce: buildHarness generates it and prepends `local
// __MARK` before envlog.luau; every \0 marker the runtime prints carries it.
// The analyzed script never learns it, so it cannot forge protocol lines.
let MARK = '';
function mark(s) { return '\x00' + MARK + s; }

function _ensureExec(p) {
  if (process.platform !== 'win32' && fs.existsSync(p)) {
    try { fs.accessSync(p, fs.constants.X_OK); }
    catch (_) { try { fs.chmodSync(p, 0o755); } catch (_2) {} }
  }
  return p;
}

function _pathDirs() {
  const dirs = (process.env.PATH || '').split(path.delimiter).filter(Boolean);
  if (process.env.PREFIX) {
    const pbin = path.join(process.env.PREFIX, 'bin');
    if (!dirs.includes(pbin)) dirs.push(pbin);
  }
  return dirs;
}

function findLuau() {
  const exe = process.platform === 'win32' ? 'luau.exe' : 'luau';
  for (const envKey of ['LUAU_EXECUTABLE', 'LUAU_BIN']) {
    const envVal = process.env[envKey];
    if (envVal && fs.existsSync(envVal)) return _ensureExec(envVal);
  }
  for (const dir of [LOCAL_BIN, REPO_LOCAL_BIN, REPO_BIN]) {
    const local = path.join(dir, exe);
    if (isCompatibleBinary(local)) return _ensureExec(local);
  }
  for (const d of _pathDirs()) {
    const p = path.join(d, exe);
    if (isCompatibleBinary(p)) return _ensureExec(p);
  }
  throw new Error(
    `luau not found for ${process.platform}/${os.arch()}: ` +
    'run "python3 build_luau.py" (into bin/local/) or set LUAU_EXECUTABLE'
  );
}

function luauAst() {
  const exe = process.platform === 'win32' ? 'luau-ast.exe' : 'luau-ast';
  for (const envKey of ['LUAU_AST_EXECUTABLE', 'LUAU_AST_BIN']) {
    const envVal = process.env[envKey];
    if (envVal && fs.existsSync(envVal)) return _ensureExec(envVal);
  }
  const luauEnv = process.env.LUAU_EXECUTABLE || process.env.LUAU_BIN;
  if (luauEnv) {
    const sibling = path.join(path.dirname(luauEnv), exe);
    if (isCompatibleBinary(sibling)) return _ensureExec(sibling);
  }
  for (const dir of [LOCAL_BIN, REPO_LOCAL_BIN, REPO_BIN]) {
    const local = path.join(dir, exe);
    if (isCompatibleBinary(local)) return _ensureExec(local);
  }
  for (const d of _pathDirs()) {
    const p = path.join(d, exe);
    if (isCompatibleBinary(p)) return _ensureExec(p);
  }
  throw new Error(
    `luau-ast not found for ${process.platform}/${os.arch()}: ` +
    'run "python3 build_luau.py" (into bin/local/) or set LUAU_AST_EXECUTABLE'
  );
}

function longString(s) {
  let level = 0;
  while (s.includes(']' + '='.repeat(level) + ']')) level++;
  const eq = '='.repeat(level);
  return '[' + eq + '[\n' + s + ']' + eq + ']';
}

function luaValue(v) {
  if (typeof v === 'boolean') return v ? 'true' : 'false';
  if (Array.isArray(v)) return '{' + v.map(luaValue).join(', ') + '}';
  if (typeof v === 'string')
    return '"' + v.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n').replace(/\r/g, '\\r') + '"';
  if (v === null || v === undefined) return 'nil';
  if (typeof v === 'object')
    return '{' + Object.entries(v).map(([k, val]) => `[${luaValue(k)}] = ${luaValue(val)}`).join(', ') + '}';
  return String(v);
}

function chunkKey(src) {
  const bytes = Buffer.from(src, 'latin1');
  let h = 0;
  for (const b of bytes) h = ((h * PROTO.chunk_hash.multiplier + b) % PROTO.chunk_hash.modulus);
  return `${bytes.length}_${h}`;
}

const P2D_CACHE = new Map();

function p2dCachePath(inputPath) {
  return inputPath.replace(/\.(luau?|txt)?$/, '.path2d');
}

function loadP2dCache(inputPath) {
  const cp = p2dCachePath(inputPath);
  if (fs.existsSync(cp)) {
    const lines = fs.readFileSync(cp, 'utf8').split('\n');
    for (const line of lines) {
      const tab = line.indexOf('\t');
      if (tab > 0) P2D_CACHE.set(line.slice(0, tab), line.slice(tab + 1));
    }
    process.stderr.write(`[*] replaying ${P2D_CACHE.size} recorded Path2D results from ${cp}\n`);
  }
  return cp;
}

function takeP2d(body) {
  const p2d = [];
  body = body.replace(new RegExp(mark('P2D ') + '([^\\t\\n]+)\\t([^\\n]*)\\n', 'g'), (_, k, v) => {
    p2d.push([k, v]);
    return '';
  });
  const nmodel = p2d.filter(([, v]) => v.endsWith('\tmodel')).length;
  if (nmodel) process.stderr.write(`[*] ${nmodel} Path2D answers computed by the offline engine model\n`);
  return body;
}

function p2dMiss(body, cachePath) {
  if (!body.includes(mark('P2DMISS'))) return body;
  process.stderr.write(`[!] this script derives keys from a Path2D call the offline model does not cover\n    (run it once with --studio if needed; writes ${cachePath})\n`);
  return body.replace(new RegExp(mark('P2DMISS') + '\\n', 'g'), '');
}

// The analyzed script can climb the Lua stack with getfenv(2+) from inside any
// callback the harness calls into (and from the runner coroutine body), so
// every harness closure it can reach must not carry the real globals: a shield
// environment (stdlib only, no loadstring/getfenv/setfenv/_G) is set on the
// function wrapping the runtime below. Sensitive values (__MARK, __SOURCE, ...)
// are parameters of that wrapper, i.e. upvalues -- getfenv only hands out
// environment tables, so they stay invisible. The outer chunk's own frames are
// unreachable: getfenv levels cannot cross the coroutine resume boundary.
const SHIELD_STDLIB = `{
        string = string, math = math, table = table, os = os, debug = debug,
        coroutine = coroutine, bit32 = bit32, buffer = buffer, utf8 = utf8, vector = vector,
        type = type, typeof = typeof, pairs = pairs, ipairs = ipairs, next = next,
        select = select, rawget = rawget, rawset = rawset, rawequal = rawequal,
        rawlen = rawlen, setmetatable = setmetatable, getmetatable = getmetatable,
        tostring = tostring, tonumber = tonumber, error = error, assert = assert, print = print,
        pcall = pcall, xpcall = xpcall, unpack = table.unpack, newproxy = newproxy,
}`;

function buildHarness(source, cfg, chunks = {}) {
  const runtimeFile = path.join(HERE, '..', 'runtime', 'envlog.luau');
  let runtime = fs.readFileSync(runtimeFile, 'utf8').replace('--!nocheck', '');

  // PROTO constants: always inject the current protocol.json values so the
  // runtime can never drift from the drivers (the baked-in defaults are a
  // fallback for standalone Studio runs; protocol_test.py keeps them equal).
  if (!PROTO_LINE_RE.test(runtime)) {
    throw new Error("runtime/envlog.luau lost its `local PROTO = {...}` line; restore it (see protocol.json)");
  }
  runtime = runtime.replace(PROTO_LINE_RE, protoLua());

  const unicodeFile = path.join(HERE, '..', 'runtime', 'unicode_data.luau');
  const robloxFile = path.join(HERE, '..', 'runtime', 'roblox_api.luau');
  const dtypesFile = path.join(HERE, '..', 'runtime', 'datatypes.luau');

  const udata = fs.existsSync(unicodeFile) ? fs.readFileSync(unicodeFile, 'ascii').replace('--!nocheck', '') : '';
  const rdata = fs.existsSync(robloxFile) ? fs.readFileSync(robloxFile, 'ascii').replace('--!nocheck', '') : '';
  const dtypes = fs.existsSync(dtypesFile) ? fs.readFileSync(dtypesFile, 'utf8').replace('--!nocheck', '') : '';

  const cfgLua = '{' + Object.entries(cfg).map(([k, v]) => `${k} = ${luaValue(v)}`).join(', ') + '}';
  const p2dLua = '{' + [...P2D_CACHE.entries()].map(([k, v]) => `[${luaValue(k)}] = ${luaValue(v)},\n`).join('') + '}';
  const chunksLua = '{' + Object.entries(chunks).map(([k, v]) => `[${luaValue(k)}] = ${longString(v)},\n`).join('') + '}';

  MARK = crypto.randomBytes(PROTO.nonce_hex_bytes).toString('hex');

  return (
    'local __STDLIB = ' + SHIELD_STDLIB + '\n' +
    'local __SHIELD = setmetatable({}, { __index = __STDLIB })\n' +
    'local __UNICODE = (function()\n' + udata + '\nend)()\n' +
    'local __ROBLOX = (function()\n' + rdata + '\nend)()\n' +
    '__ROBLOX.datatypes = (function()\n' + dtypes + '\nend)()\n' +
    'local __RAW = { getfenv = getfenv, setfenv = setfenv, loadstring = loadstring, collectgarbage = collectgarbage }\n' +
    'local __RUN = function(__MARK, __SOURCE, __CONFIG, __P2D, __CHUNKS, __UNICODE, __ROBLOX, __RAW)\n' +
    runtime + '\n' +
    'end\n' +
    'setfenv(__RUN, __SHIELD)\n' +
    'return __RUN(' + luaValue(MARK) + ', ' + longString(source) + ', ' + cfgLua + ',\n' +
    '  ' + p2dLua + ', ' + chunksLua + ', __UNICODE, __ROBLOX, __RAW)\n'
  );
}

let LAST_RAW = '';

async function runOnce(luau, source, cfg, hpath, timeoutSec, keepHarness, chunks = {}) {
  cfg = Object.assign({ heartbeat: HEARTBEAT }, cfg);
  const harness = buildHarness(source, cfg, chunks);
  fs.writeFileSync(hpath, harness, 'latin1');

  const { body, err } = await _communicate([luau, hpath], timeoutSec * 1000, STALL * 1000);

  if (!keepHarness && fs.existsSync(hpath)) {
    try { fs.unlinkSync(hpath); } catch {}
  }

  let stdout = body.replace(new RegExp(mark('HB') + '\\r?\\n {16384}\\r?\\n', 'g'), '').replace(/\r\n/g, '\n');
  LAST_RAW = stdout + err;
  // DEOB_RAW=<file>: keep the harness's whole output (debug prints outside the trace)
  if (process.env.DEOB_RAW) { try { fs.appendFileSync(process.env.DEOB_RAW, LAST_RAW, 'latin1'); } catch {} }
  const m = new RegExp(mark('ENVLOG-BEGIN') + '\\n([\\s\\S]*?)' + mark('ENVLOG-END')).exec(stdout);
  if (!m) {
    return { body: null, err: stdout.slice(-3000) + '\n' + err.slice(-3000) };
  }
  let result = m[1];
  for (const hp of [hpath, hpath.replace(/\\/g, '/')]) {
    if (result.includes(hp + ':')) {
      result = result.replace(new RegExp(hp.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ':\\d+: ', 'g'), '');
    }
  }
  return { body: result, err: null };
}

function _communicate(cmd, timeoutMs, stallMs) {
  return new Promise((resolve) => {
    const [c0, cargs] = luauCmd(cmd[0], cmd.slice(1));
    const proc = spawn(c0, cargs, { stdio: ['ignore', 'pipe', 'pipe'] });
    const outBufs = [], errBufs = [];
    let lastOutput = Date.now();
    let done = false;

    function finish() {
      if (done) return;
      done = true;
      clearInterval(watchdog);
      resolve({
        body: Buffer.concat(outBufs).toString('utf8', 0, undefined),
        err: Buffer.concat(errBufs).toString('utf8', 0, undefined),
      });
    }

    proc.stdout.on('data', b => { outBufs.push(b); lastOutput = Date.now(); });
    proc.stderr.on('data', b => { errBufs.push(b); lastOutput = Date.now(); });
    proc.on('close', finish);
    proc.on('error', err => { errBufs.push(Buffer.from(err.message)); finish(); });

    const start = Date.now();
    const watchdog = setInterval(() => {
      const now = Date.now();
      if (now - start > timeoutMs || (stallMs && now - lastOutput > stallMs)) {
        proc.kill('SIGKILL');
        errBufs.push(Buffer.from(`\ntimed out after ${Math.round((now - start) / 1000)}s`));
        finish();
      }
    }, 200);
  });
}

function takeChunks(body) {
  const found = [];
  body = body.replace(new RegExp(mark('CHUNK ') + '(\\S+)\\n([0-9a-f]*)\\n', 'g'), (_, k, hx) => {
    found.push([k, Buffer.from(hx, 'hex').toString('latin1')]);
    return '';
  });
  return { chunks: found, body };
}

class HarnessServer {
  constructor(luau, source, cfg, chunks = {}) {
    const os = require('os');
    this.dir = fs.mkdtempSync(path.join(os.tmpdir(), 'deobf_serve_'));
    const harnessContent = buildHarness(source, Object.assign({}, cfg, { serve: true }), chunks);
    fs.writeFileSync(path.join(this.dir, 'harness.luau'), harnessContent, 'latin1');
    const [c0, cargs] = luauCmd(luau, []);
    this.proc = spawn(c0, cargs, {
      cwd: this.dir,
      stdio: ['pipe', 'pipe', 'pipe'],
    });
    this.buf = Buffer.alloc(0);
    this.nreq = 0;
    this.deadline = null;
    this.timedOut = false;
    this._startWatchdog();
    this._send('__S = require("./harness")\n__S("", "", "start")\n');
  }

  _startWatchdog() {
    this._wd = setInterval(() => {
      if (this.deadline !== null && Date.now() > this.deadline) {
        this.timedOut = true;
        this.proc.kill('SIGKILL');
      }
    }, 250);
  }

  _send(data) {
    try { this.proc.stdin.write(data); } catch {}
  }

  async reply(timeoutMs) {
    this.deadline = Date.now() + timeoutMs;
    try {
      return await this._readUntilEnd(timeoutMs);
    } finally {
      this.deadline = null;
    }
  }

  _readUntilEnd(timeoutMs) {
    const END = Buffer.from(mark('ENVLOG-END'));
    return new Promise((resolve) => {
      const accum = [];
      const onData = (chunk) => {
        accum.push(chunk);
        const all = Buffer.concat(accum);
        const idx = all.indexOf(END);
        if (idx !== -1) {
          this.proc.stdout.off('data', onData);
          this.proc.stdout.off('end', onEnd);
          clearTimeout(timer);
          const out = all.slice(0, idx + END.length).toString('utf8');
          LAST_RAW = out;
          const m = new RegExp(mark('ENVLOG-BEGIN') + '\\n([\\s\\S]*?)' + mark('ENVLOG-END')).exec(out);
          if (!m) return resolve({ body: null, err: out.slice(-3000) });
          return resolve({ body: m[1], err: null });
        }
      };
      const onEnd = () => {
        clearTimeout(timer);
        const out = Buffer.concat(accum).toString('utf8');
        resolve({ body: null, err: (this.timedOut ? 'timed out' : 'harness exited') + ': ' + out.slice(-3000) });
      };
      const timer = setTimeout(() => {
        this.proc.stdout.off('data', onData);
        this.proc.stdout.off('end', onEnd);
        this.proc.kill('SIGKILL');
        const out = Buffer.concat(accum).toString('utf8');
        resolve({ body: null, err: 'timed out: ' + out.slice(-3000) });
      }, timeoutMs);
      this.proc.stdout.on('data', onData);
      this.proc.stdout.once('end', onEnd);
    });
  }

  async request(cfg, timeoutMs, mode = 'dump') {
    const req = cfg.force_req || '';
    const buf = cfg.force_buf || '';
    if (req.length + buf.length < 2000 && /^[\w,@.;=+/:*\-]*$/.test(req + buf)) {
      this._send(`__S("${req}", "${buf}", "${mode}")\n`);
    } else {
      this.nreq++;
      const name = `req_${this.nreq}`;
      const content = `return {${longString(req)}, ${longString(buf)}, ${longString(mode)}}\n`;
      fs.writeFileSync(path.join(this.dir, name + '.luau'), content, 'utf8');
      this._send(`__S(table.unpack(require("./${name}")))\n`);
    }
    return this.reply(timeoutMs);
  }

  async fetch(paths, bufs, timeoutMs) {
    const { body, err } = await this.request({ force_req: paths.join(';'), force_buf: bufs }, timeoutMs, 'fetch');
    if (!body) throw new Error('harness fetch failed: ' + err.slice(-300));
    const m = new RegExp(mark('FETCH ') + '([^\\n]*)\\n').exec(body);
    if (!m || m[1].startsWith('error:')) throw new Error('harness fetch failed: ' + (m ? m[1].slice(0, 300) : body.slice(-300)));
    return m[1];
  }

  close() {
    clearInterval(this._wd);
    if (this.proc.exitCode === null) { try { this.proc.kill('SIGKILL'); } catch {} }
    try { require('fs').rmSync(this.dir, { recursive: true, force: true }); } catch {}
  }
}

function traceText(body) {
  body = body.replace(/\x00[0-9a-f]{8,32}CHUNK \S+\n[0-9a-f]*\n/g, '');
  body = body.replace(/\x00[0-9a-f]{8,32}(PROTOS|FORCE|P2D|TRIGGER)[^\n]*\n?/g, '');
  body = body.replace(/(?<=[ \t])(?=\S)(?:[A-Za-z]:)?[^:\n]*?\.luau:/g, 'harness:');
  body = body.replace(/harness:\d+: /g, '');
  body = body.replace(/"(?:[^"\\\n]|\\.)*"/g, '""');
  // the sign too: random offsets trace as "-3" in one run and "5" in the next
  // (must match core/harness.py trace_text: the long-lived harness compares both)
  return body.replace(/-?\d+(?:\.\d+)?(?:e[-+]?\d+)?/g, '0');
}

function sameTrace(a, b) {
  if (a === b) return true;
  const wa = new Set(a.match(/\w+/g) || []);
  const wb = new Set(b.match(/\w+/g) || []);
  const only = new Set([...wa, ...wb].filter(w => wa.has(w) !== wb.has(w)));
  const mask = t => t.replace(/\w+/g, m => only.has(m) ? '_' : m);
  return mask(a) === mask(b);
}

class Runner {
  constructor(job, luau) {
    this.job = job;
    this.luau = luau || findLuau();
    this.hpath = job.tracePath + '.harness.luau';
  }

  async run(source, cfg, chunks = {}) {
    return runOnce(this.luau, source, cfg, this.hpath, this.job.args.timeout, this.job.args.keepHarness, chunks);
  }

  finish() {}
}

module.exports = {
  findLuau, luauAst, luauCmd, isCompatibleBinary, isAndroidTermux,
  chunkKey, longString, luaValue,
  buildHarness, runOnce, takeChunks, takeP2d, p2dMiss,
  loadP2dCache, p2dCachePath, traceText, sameTrace,
  HarnessServer, Runner,
  getLastRaw: () => LAST_RAW,
  getMark: () => MARK,
  mark,
  HEARTBEAT, STALL,
};
