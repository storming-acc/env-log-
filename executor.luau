--!strict
--!nolint DeprecatedApi
-- executor.luau: Opt-in virtual Roblox executor (UNC) environment layered on top of the sandbox.

local executor = {}

export type ExecutorContext = {
	env: any,
	base: { [string]: any },
	renv: { [string]: any },
	allowedEnvs: { [any]: boolean },
	hostEnv: any,
	rawDebugInfo: (...any) -> ...any,
	rawGetfenv: (any) -> any,
	rawSetfenv: (any, any) -> any,
	safeLoadstring: (string, string?) -> (((...any) -> ...any)?, string?),
	isHostFunc: (any, any?) -> boolean,
	executorName: string?,
	executorVersion: string?,
}

local function escapeStr(s: string): string
	local out = (string.gsub(s, '[%z\1-\31\127"\\]', function(c: string): string
		if c == "\\" then return "\\\\" end
		if c == '"' then return '\\"' end
		if c == "\n" then return "\\n" end
		if c == "\r" then return "\\r" end
		if c == "\t" then return "\\t" end
		if c == "\0" then return "\\000" end
		return string.format("\\%03d", string.byte(c))
	end))
	return '"' .. out .. '"'
end

-- ============================================================================
-- Pure-Luau RFC 4648 Base64
-- ============================================================================
local B64_ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_DEC: { [number]: number } = {}
for i = 1, 64 do
	B64_DEC[string.byte(B64_ALPHA, i)] = i - 1
end

local function base64Encode(data: string): string
	local len = #data
	if len == 0 then
		return ""
	end
	local out = table.create(math.ceil(len / 3) * 4)
	local idx = 1
	local i = 1
	while i <= len do
		local b1 = string.byte(data, i)
		local b2 = if i + 1 <= len then string.byte(data, i + 1) else 0
		local b3 = if i + 2 <= len then string.byte(data, i + 2) else 0
		local triple = bit32.bor(bit32.lshift(b1, 16), bit32.lshift(b2, 8), b3)
		local c1 = bit32.rshift(triple, 18) + 1
		local c2 = bit32.band(bit32.rshift(triple, 12), 63) + 1
		local c3 = bit32.band(bit32.rshift(triple, 6), 63) + 1
		local c4 = bit32.band(triple, 63) + 1
		out[idx] = string.sub(B64_ALPHA, c1, c1)
		out[idx + 1] = string.sub(B64_ALPHA, c2, c2)
		out[idx + 2] = if i + 1 <= len then string.sub(B64_ALPHA, c3, c3) else "="
		out[idx + 3] = if i + 2 <= len then string.sub(B64_ALPHA, c4, c4) else "="
		idx += 4
		i += 3
	end
	return table.concat(out)
end

local function base64Decode(data: string): string
	local clean = (string.gsub(data, "%s+", ""))
	local len = #clean
	if len == 0 then
		return ""
	end
	local out = table.create(math.ceil(len / 4) * 3)
	local idx = 1
	local i = 1
	while i <= len do
		local a = B64_DEC[string.byte(clean, i) or 0] or 0
		local b = B64_DEC[string.byte(clean, i + 1) or 0] or 0
		local cChar = string.byte(clean, i + 2)
		local dChar = string.byte(clean, i + 3)
		local c = if cChar and cChar ~= 61 then (B64_DEC[cChar] or 0) else 0
		local d = if dChar and dChar ~= 61 then (B64_DEC[dChar] or 0) else 0
		local triple = bit32.bor(bit32.lshift(a, 18), bit32.lshift(b, 12), bit32.lshift(c, 6), d)
		out[idx] = string.char(bit32.band(bit32.rshift(triple, 16), 255))
		idx += 1
		if cChar and cChar ~= 61 then
			out[idx] = string.char(bit32.band(bit32.rshift(triple, 8), 255))
			idx += 1
		end
		if dChar and dChar ~= 61 then
			out[idx] = string.char(bit32.band(triple, 255))
			idx += 1
		end
		i += 4
	end
	return table.concat(out)
end

-- ============================================================================
-- Pure-Luau SHA-256
-- ============================================================================
local SHA256_K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function sha256Hex(msg: string): string
	local len = #msg
	local bitLen = len * 8
	local padZero = (55 - len) % 64
	local padded = msg .. "\128" .. string.rep("\0", padZero)
	local hi = math.floor(bitLen / 4294967296)
	local lo = bitLen % 4294967296
	local lenBytes = string.char(
		bit32.band(bit32.rshift(hi, 24), 255),
		bit32.band(bit32.rshift(hi, 16), 255),
		bit32.band(bit32.rshift(hi, 8), 255),
		bit32.band(hi, 255),
		bit32.band(bit32.rshift(lo, 24), 255),
		bit32.band(bit32.rshift(lo, 16), 255),
		bit32.band(bit32.rshift(lo, 8), 255),
		bit32.band(lo, 255)
	)
	local full = padded .. lenBytes

	local h0, h1, h2, h3, h4, h5, h6, h7 =
		0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
		0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19

	local w = table.create(64, 0)
	local band, bxor, rrotate, rshift = bit32.band, bit32.bxor, bit32.rrotate, bit32.rshift

	for offset = 1, #full, 64 do
		for i = 1, 16 do
			local p = offset + (i - 1) * 4
			local b1, b2, b3, b4 = string.byte(full, p, p + 3)
			w[i] = bit32.bor(bit32.lshift(b1, 24), bit32.lshift(b2, 16), bit32.lshift(b3, 8), b4)
		end
		for i = 17, 64 do
			local v15 = w[i - 15]
			local v2 = w[i - 2]
			local s0 = bxor(rrotate(v15, 7), rrotate(v15, 18), rshift(v15, 3))
			local s1 = bxor(rrotate(v2, 17), rrotate(v2, 19), rshift(v2, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
		end

		local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
		for i = 1, 64 do
			local S1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bit32.bnot(e), g))
			local temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) % 4294967296
			local S0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			local temp2 = (S0 + maj) % 4294967296

			h = g
			g = f
			f = e
			e = (d + temp1) % 4294967296
			d = c
			c = b
			b = a
			a = (temp1 + temp2) % 4294967296
		end

		h0 = (h0 + a) % 4294967296
		h1 = (h1 + b) % 4294967296
		h2 = (h2 + c) % 4294967296
		h3 = (h3 + d) % 4294967296
		h4 = (h4 + e) % 4294967296
		h5 = (h5 + f) % 4294967296
		h6 = (h6 + g) % 4294967296
		h7 = (h7 + h) % 4294967296
	end

	return string.format("%08x%08x%08x%08x%08x%08x%08x%08x", h0, h1, h2, h3, h4, h5, h6, h7)
end

local function hexToBytes(hex: string): string
	local out = table.create(#hex // 2)
	local idx = 1
	for i = 1, #hex, 2 do
		out[idx] = string.char(tonumber(string.sub(hex, i, i + 1), 16) or 0)
		idx += 1
	end
	return table.concat(out)
end

local function hmacSha256Hex(msg: string, key: string): string
	local k = if #key > 64 then hexToBytes(sha256Hex(key)) else key
	if #k < 64 then
		k = k .. string.rep("\0", 64 - #k)
	end
	local oPad = table.create(64)
	local iPad = table.create(64)
	for i = 1, 64 do
		local kb = string.byte(k, i)
		oPad[i] = string.char(bit32.bxor(kb, 0x5c))
		iPad[i] = string.char(bit32.bxor(kb, 0x36))
	end
	local innerRaw = hexToBytes(sha256Hex(table.concat(iPad) .. msg))
	return sha256Hex(table.concat(oPad) .. innerRaw)
end

-- ============================================================================
-- Pure-Luau LZ4 Block Codec
-- ============================================================================
local function lz4Compress(raw: string): string
	local len = #raw
	if len == 0 then
		return ""
	end
	local litToken = if len >= 15 then 0xF0 else bit32.lshift(len, 4)
	local parts: { string } = { string.char(litToken) }
	if len >= 15 then
		local rem = len - 15
		while rem >= 255 do
			table.insert(parts, "\255")
			rem -= 255
		end
		table.insert(parts, string.char(rem))
	end
	table.insert(parts, raw)
	return table.concat(parts)
end

local function lz4Decompress(compressed: string, _origSize: number?): string
	local len = #compressed
	if len == 0 then
		return ""
	end
	local out: { string } = {}
	local outBytes = 0
	local pos = 1
	while pos <= len do
		local token = string.byte(compressed, pos)
		pos += 1
		local litLen = bit32.rshift(token, 4)
		if litLen == 15 then
			while pos <= len do
				local b = string.byte(compressed, pos)
				pos += 1
				litLen += b
				if b ~= 255 then
					break
				end
			end
		end
		if litLen > 0 then
			local slice = string.sub(compressed, pos, pos + litLen - 1)
			table.insert(out, slice)
			outBytes += #slice
			pos += litLen
		end
		if pos > len then
			break
		end
		local lo = string.byte(compressed, pos) or 0
		local hi = string.byte(compressed, pos + 1) or 0
		pos += 2
		local offset = lo + hi * 256
		if offset == 0 or offset > outBytes then
			error("invalid LZ4 offset", 0)
		end
		local matchLen = bit32.band(token, 15) + 4
		if bit32.band(token, 15) == 15 then
			while pos <= len do
				local b = string.byte(compressed, pos)
				pos += 1
				matchLen += b
				if b ~= 255 then
					break
				end
			end
		end
		local fullSoFar = table.concat(out)
		local startIdx = #fullSoFar - offset + 1
		local copied = table.create(matchLen)
		for k = 1, matchLen do
			local srcIdx = startIdx + ((k - 1) % offset)
			copied[k] = string.sub(fullSoFar, srcIdx, srcIdx)
		end
		local seg = table.concat(copied)
		table.insert(out, seg)
		outBytes += #seg
	end
	return table.concat(out)
end

-- ============================================================================
-- Install Executor API onto sandboxed `base`
-- ============================================================================
function executor.install(ctx: ExecutorContext)
	local env = ctx.env
	local base = ctx.base
	local renv = ctx.renv
	local allowedEnvs = ctx.allowedEnvs
	local execName = if ctx.executorName and ctx.executorName ~= "" then ctx.executorName else "Wave"
	local execVersion = if ctx.executorVersion and ctx.executorVersion ~= "" then ctx.executorVersion else "1.0"

	-- Virtual in-memory filesystem (isolated from host OS)
	local vFiles: { [string]: string } = {}
	local vFolders: { [string]: boolean } = {}

	local function normPath(rawPath: string): string
		local s = (string.gsub(tostring(rawPath), "\\", "/"))
		local stack: { string } = {}
		for part in string.gmatch(s, "[^/]+") do
			if part == "." or part == "" then
				continue
			elseif part == ".." then
				if #stack > 0 then
					table.remove(stack)
				end
			else
				table.insert(stack, part)
			end
		end
		return table.concat(stack, "/")
	end

	local function ensureParentFolders(norm: string)
		local pos = 1
		while true do
			local slash = string.find(norm, "/", pos, true)
			if not slash then
				break
			end
			local dir = string.sub(norm, 1, slash - 1)
			vFolders[dir] = true
			pos = slash + 1
		end
	end

	local function assertString(val: any, fnName: string, argIdx: number): string
		if type(val) ~= "string" then
			error(`invalid argument #{argIdx} to '{fnName}' (string expected, got {env.typeof_fn(val)})`, 0)
		end
		return val
	end

	local function writefileFn(path: string, data: string)
		env.charge(25)
		local p = assertString(path, "writefile", 1)
		local d = assertString(data, "writefile", 2)
		local norm = normPath(p)
		if norm == "" or vFolders[norm] then
			error(`cannot write file '{p}'`, 0)
		end
		ensureParentFolders(norm)
		vFiles[norm] = d
		env.ev("call", `writefile({escapeStr(norm)}, {env.fmtval(d)})`)
	end

	local function readfileFn(path: string): string
		env.charge(20)
		local p = assertString(path, "readfile", 1)
		local norm = normPath(p)
		local content = vFiles[norm]
		if content == nil then
			error(`file '{p}' does not exist`, 0)
		end
		return content
	end

	local function appendfileFn(path: string, data: string)
		env.charge(25)
		local p = assertString(path, "appendfile", 1)
		local d = assertString(data, "appendfile", 2)
		local norm = normPath(p)
		if norm == "" or vFolders[norm] then
			error(`cannot append to file '{p}'`, 0)
		end
		ensureParentFolders(norm)
		vFiles[norm] = (vFiles[norm] or "") .. d
		env.ev("call", `appendfile({escapeStr(norm)}, {env.fmtval(d)})`)
	end

	local function isfileFn(path: string): boolean
		env.charge(10)
		if type(path) ~= "string" then
			return false
		end
		return vFiles[normPath(path)] ~= nil
	end

	local function isfolderFn(path: string): boolean
		env.charge(10)
		if type(path) ~= "string" then
			return false
		end
		local norm = normPath(path)
		return norm == "" or vFolders[norm] == true
	end

	local function makefolderFn(path: string)
		env.charge(20)
		local p = assertString(path, "makefolder", 1)
		local norm = normPath(p)
		if norm ~= "" then
			if vFiles[norm] ~= nil then
				error(`cannot create folder '{p}': file already exists`, 0)
			end
			ensureParentFolders(norm)
			vFolders[norm] = true
		end
		env.ev("call", `makefolder({escapeStr(norm)})`)
	end

	local function listfilesFn(folder: string?): { string }
		env.charge(20)
		local norm = if folder ~= nil then normPath(assertString(folder, "listfiles", 1)) else ""
		if norm ~= "" and not vFolders[norm] then
			error(`folder '{tostring(folder)}' does not exist`, 0)
		end
		local prefix = if norm == "" then "" else (norm .. "/")
		local prefixLen = #prefix
		local seen: { [string]: boolean } = {}
		local out: { string } = {}

		for fp in vFiles do
			if prefixLen == 0 or string.sub(fp, 1, prefixLen) == prefix then
				local rest = string.sub(fp, prefixLen + 1)
				if rest ~= "" and not string.find(rest, "/", 1, true) then
					if not seen[fp] then
						seen[fp] = true
						table.insert(out, fp)
					end
				end
			end
		end
		for dp in vFolders do
			if prefixLen == 0 or string.sub(dp, 1, prefixLen) == prefix then
				local rest = string.sub(dp, prefixLen + 1)
				if rest ~= "" and not string.find(rest, "/", 1, true) then
					if not seen[dp] then
						seen[dp] = true
						table.insert(out, dp)
					end
				end
			end
		end
		table.sort(out)
		return out
	end

	local function delfileFn(path: string)
		env.charge(20)
		local p = assertString(path, "delfile", 1)
		local norm = normPath(p)
		if vFiles[norm] == nil then
			error(`file '{p}' does not exist`, 0)
		end
		vFiles[norm] = nil
		env.ev("call", `delfile({escapeStr(norm)})`)
	end

	local function delfolderFn(path: string)
		env.charge(20)
		local p = assertString(path, "delfolder", 1)
		local norm = normPath(p)
		if norm == "" or not vFolders[norm] then
			error(`folder '{p}' does not exist`, 0)
		end
		local prefix = norm .. "/"
		local prefixLen = #prefix
		for fp in table.clone(vFiles) do
			if string.sub(fp, 1, prefixLen) == prefix then
				vFiles[fp] = nil
			end
		end
		for dp in table.clone(vFolders) do
			if dp == norm or string.sub(dp, 1, prefixLen) == prefix then
				vFolders[dp] = nil
			end
		end
		env.ev("call", `delfolder({escapeStr(norm)})`)
	end

	local function loadfileFn(path: string, chunkname: string?): (((...any) -> ...any)?, string?)
		local content = readfileFn(path)
		local norm = normPath(path)
		return ctx.safeLoadstring(content, chunkname or ("=" .. norm))
	end

	local function dofileFn(path: string): ...any
		local fn, err = loadfileFn(path)
		if not fn then
			error(tostring(err), 0)
		end
		return (fn :: () -> ...any)()
	end

	local function getcustomassetFn(path: string): string
		env.charge(15)
		local p = assertString(path, "getcustomasset", 1)
		local norm = normPath(p)
		env.ev("call", `getcustomasset({escapeStr(norm)})`)
		return "rbxasset://" .. norm
	end

	-- Hidden UI container under CoreGui
	local huiObj: any = nil
	local function gethuiFn(): any
		env.charge(15)
		if not huiObj then
			local coreGui = env.getServiceInternal("CoreGui")
			local folder = env.newInstanceInternal("Folder", "gethui()")
			folder.Name = "HiddenUI"
			folder.Parent = coreGui
			huiObj = folder
		end
		return huiObj
	end

	-- Closure & environment inspection
	local function iscclosureFn(fn: any): boolean
		env.charge(5)
		if type(fn) ~= "function" then
			return false
		end
		return ctx.rawDebugInfo(fn, "s") == "[C]" or ctx.isHostFunc(fn, nil)
	end

	local function islclosureFn(fn: any): boolean
		env.charge(5)
		if type(fn) ~= "function" then
			return false
		end
		return not iscclosureFn(fn)
	end

	local function newcclosureFn(fn: any): (...any) -> ...any
		env.charge(15)
		if type(fn) ~= "function" then
			error(`invalid argument #1 to 'newcclosure' (function expected, got {env.typeof_fn(fn)})`, 0)
		end
		-- Wrapper runs in hostEnv so safeInfo/iscclosure treat it as "[C]"
		return function(...: any): ...any
			return (fn :: (...any) -> ...any)(...)
		end
	end

	local cloneFactory: ((any) -> ((...any) -> ...any))? = nil
	local function getCloneFactory(): ((any) -> ((...any) -> ...any))?
		if not cloneFactory then
			local compiled = ctx.safeLoadstring("return function(f) return function(...) return f(...) end end", "=clonefunction")
			if compiled then
				cloneFactory = (compiled :: () -> ((any) -> ((...any) -> ...any)))()
			end
		end
		return cloneFactory
	end

	local function clonefunctionFn(fn: any): (...any) -> ...any
		env.charge(15)
		if type(fn) ~= "function" then
			error(`invalid argument #1 to 'clonefunction' (function expected, got {env.typeof_fn(fn)})`, 0)
		end
		if iscclosureFn(fn) then
			return function(...: any): ...any
				return (fn :: (...any) -> ...any)(...)
			end
		end
		local factory = getCloneFactory()
		local fnEnv = ctx.rawGetfenv(fn)
		local targetEnv = if fnEnv ~= ctx.hostEnv and allowedEnvs[fnEnv] then fnEnv else base
		if factory then
			local cloned = factory(fn)
			ctx.rawSetfenv(cloned, targetEnv)
			return cloned
		end
		local wrapper: any = function(...: any): ...any
			return (fn :: (...any) -> ...any)(...)
		end
		ctx.rawSetfenv(wrapper, targetEnv)
		return wrapper
	end

	local hookedOriginals: { [any]: { target: any, orig: any } } = setmetatable({}, { __mode = "k" }) :: any
	local hookedByTarget: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

	local function hookfunctionFn(target: any, replacement: any): (...any) -> ...any
		env.charge(20)
		if type(target) ~= "function" then
			error(`invalid argument #1 to 'hookfunction' (function expected, got {env.typeof_fn(target)})`, 0)
		end
		if type(replacement) ~= "function" then
			error(`invalid argument #2 to 'hookfunction' (function expected, got {env.typeof_fn(replacement)})`, 0)
		end
		local orig = clonefunctionFn(target)
		if not hookedByTarget[target] then
			hookedByTarget[target] = orig
		end
		hookedOriginals[replacement] = { target = target, orig = hookedByTarget[target] }
		for k, v in base do
			if v == target then
				base[k] = replacement
			end
		end
		for k, v in renv do
			if v == target then
				renv[k] = replacement
			end
		end
		env.ev("call", "hookfunction(target, replacement)")
		return orig
	end

	local function restorefunctionFn(target: any)
		env.charge(15)
		local rec = hookedOriginals[target]
		local restoreTo = if rec then rec.orig else hookedByTarget[target]
		if restoreTo then
			for k, v in base do
				if v == target or (rec and v == rec.target) then
					base[k] = restoreTo
				end
			end
			for k, v in renv do
				if v == target or (rec and v == rec.target) then
					renv[k] = restoreTo
				end
			end
		end
		env.ev("call", "restorefunction(target)")
	end

	-- Remember genuine functions from renv (including stdlib tables) before executor globals are overlaid
	local renvFuncs: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	for _, rv in renv do
		if type(rv) == "function" then
			renvFuncs[rv] = true
		elseif type(rv) == "table" and rv ~= renv then
			for _, sub in rv do
				if type(sub) == "function" then
					renvFuncs[sub] = true
				end
			end
		end
	end

	local function isexecutorclosureFn(fn: any): boolean
		env.charge(5)
		if type(fn) ~= "function" then
			return false
		end
		if renvFuncs[fn] then
			return false
		end
		return true
	end

	-- HTTP request
	local function requestFn(opts: any): { [string]: any }
		env.charge(50)
		if type(opts) ~= "table" then
			error("invalid argument #1 to 'request' (table expected)", 0)
		end
		env.ev("call", `request({env.fmtval(opts)})`)
		return {
			Success = true,
			StatusCode = 200,
			StatusMessage = "OK",
			Headers = {},
			Body = "",
		}
	end

	-- Clipboard, FPS cap, thread identity, namecall, metatable tracking & protected GUI state
	local clipboardData = ""
	local fpsCap = 60
	local namecallMethod = ""
	local threadIdentity = 7
	local protectedGuis: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local trackedMetatables: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local lockedProxyMeta = table.freeze({
		__metatable = "The metatable is locked",
	})

	local function setclipboardFn(text: string)
		env.charge(15)
		clipboardData = assertString(text, "setclipboard", 1)
		env.ev("call", `setclipboard({escapeStr(clipboardData)})`)
	end

	local function httpGetFn(urlOrSelf: any, maybeUrl: any?): string
		env.charge(50)
		local url = if maybeUrl ~= nil and env.isInstance(urlOrSelf) then maybeUrl else urlOrSelf
		env.ev("httpget", `HttpGet({escapeStr(tostring(url))})`)
		return ""
	end

	local function httpPostFn(urlOrSelf: any, urlOrData: any, maybeData: any?): string
		env.charge(50)
		local url: any
		local data: any
		if maybeData ~= nil and env.isInstance(urlOrSelf) then
			url = urlOrData
			data = maybeData
		else
			url = urlOrSelf
			data = urlOrData
		end
		env.ev("httppost", `HttpPost({escapeStr(tostring(url))}, {env.fmtval(data)})`)
		return ""
	end

	local function protectguiFn(gui: any)
		env.charge(10)
		protectedGuis[gui] = true
		env.ev("call", `protectgui({env.fmtval(gui)})`)
	end

	local function unprotectguiFn(gui: any)
		env.charge(10)
		protectedGuis[gui] = nil
		env.ev("call", `unprotectgui({env.fmtval(gui)})`)
	end

	local function getThreadIdentityFn(): number
		env.charge(5)
		return threadIdentity
	end

	local function setThreadIdentityFn(id: number)
		env.charge(5)
		local n = tonumber(id)
		if n then
			threadIdentity = math.floor(n)
		end
	end

	-- Crypt library
	local cryptLib: { [string]: any }
	cryptLib = {
		base64encode = base64Encode,
		base64decode = base64Decode,
		base64 = {
			encode = base64Encode,
			decode = base64Decode,
		},
		generatebytes = function(size: number): string
			env.charge(15)
			local n = math.max(0, math.min(math.floor(tonumber(size) or 0), 4096))
			local bytes = table.create(n)
			for i = 1, n do
				bytes[i] = string.char(math.random(0, 255))
			end
			return base64Encode(table.concat(bytes))
		end,
		generatekey = function(): string
			return cryptLib.generatebytes(32)
		end,
		hash = function(data: string, _algo: string?): string
			env.charge(40)
			return sha256Hex(assertString(data, "crypt.hash", 1))
		end,
		hmac = function(data: string, key: string, _algo: string?): string
			env.charge(50)
			return hmacSha256Hex(assertString(data, "crypt.hmac", 1), assertString(key, "crypt.hmac", 2))
		end,
		encrypt = function(data: string, key: string, iv: string?, _mode: string?): (string, string)
			env.charge(30)
			local plain = assertString(data, "crypt.encrypt", 1)
			local keyStr = assertString(key, "crypt.encrypt", 2)
			local ivStr = if iv ~= nil then tostring(iv) else cryptLib.generatebytes(16)
			local streamKey = sha256Hex(keyStr .. "\0" .. ivStr)
			local out = table.create(#plain)
			local kLen = #streamKey
			for i = 1, #plain do
				local kb = string.byte(streamKey, ((i - 1) % kLen) + 1)
				out[i] = string.char(bit32.bxor(string.byte(plain, i), kb))
			end
			return base64Encode(table.concat(out)), ivStr
		end,
		decrypt = function(data: string, key: string, iv: string?, _mode: string?): string
			env.charge(30)
			local cipher = base64Decode(assertString(data, "crypt.decrypt", 1))
			local keyStr = assertString(key, "crypt.decrypt", 2)
			local ivStr = if iv ~= nil then tostring(iv) else ""
			local streamKey = sha256Hex(keyStr .. "\0" .. ivStr)
			local out = table.create(#cipher)
			local kLen = #streamKey
			for i = 1, #cipher do
				local kb = string.byte(streamKey, ((i - 1) % kLen) + 1)
				out[i] = string.char(bit32.bxor(string.byte(cipher, i), kb))
			end
			return table.concat(out)
		end,
	}

	-- Drawing API
	local drawings: { [any]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
	local drawingList: { any } = {}
	local drawingMt: { [string]: any } = {
		__index = function(self: any, k: string): any
			local d = drawings[self]
			if not d then
				error("Drawing object destroyed", 0)
			end
			if k == "Remove" or k == "Destroy" then
				return function()
					env.charge(10)
					d._destroyed = true
					d.Visible = false
					drawings[self] = nil
				end
			end
			return d[k]
		end,
		__newindex = function(self: any, k: string, v: any)
			local d = drawings[self]
			if not d then
				error("Drawing object destroyed", 0)
			end
			d[k] = v
		end,
		__tostring = function(self: any): string
			local d = drawings[self]
			return if d then `Drawing.{d._type}` else "Drawing"
		end,
		__metatable = "The metatable is locked",
	}

	local DrawingLib: { [string]: any } = {
		Fonts = table.freeze({
			UI = 0,
			System = 1,
			Plex = 2,
			Monospace = 3,
		}),
		new = function(kind: string): any
			env.charge(25)
			local kStr = assertString(kind, "Drawing.new", 1)
			local u = newproxy(true)
			local mt = getmetatable(u) :: { [string]: any }
			for mk, mv in drawingMt do
				mt[mk] = mv
			end
			drawings[u] = {
				_type = kStr,
				_destroyed = false,
				Visible = false,
				ZIndex = 0,
				Transparency = 1,
				Color = env.Color3.new(0, 0, 0),
				Position = env.Vector2.zero,
				Size = env.Vector2.zero,
				Text = "",
				TextBounds = env.Vector2.zero,
				Font = 0,
				SizePx = 13,
				Center = false,
				Outline = false,
				OutlineColor = env.Color3.new(0, 0, 0),
				From = env.Vector2.zero,
				To = env.Vector2.zero,
				Thickness = 1,
				NumSides = 0,
				Radius = 0,
				Filled = false,
				PointA = env.Vector2.zero,
				PointB = env.Vector2.zero,
				PointC = env.Vector2.zero,
				PointD = env.Vector2.zero,
				Data = "",
				Rounding = 0,
			}
			table.insert(drawingList, u)
			env.ev("call", `Drawing.new({escapeStr(kStr)})`)
			return u
		end,
	}

	-- Cache library
	local cacheReplacements: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local cacheInvalidated: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local cacheLib = {
		invalidate = function(inst: any)
			env.charge(10)
			cacheInvalidated[inst] = true
		end,
		iscached = function(inst: any): boolean
			env.charge(5)
			return env.isInstance(inst) and not cacheInvalidated[inst]
		end,
		replace = function(inst: any, replacement: any)
			env.charge(10)
			cacheReplacements[inst] = replacement
		end,
	}

	-- WebSocket stub
	local WebSocketLib = {
		connect = function(url: string): { [string]: any }
			env.charge(30)
			local uStr = assertString(url, "WebSocket.connect", 1)
			env.ev("call", `WebSocket.connect({escapeStr(uStr)})`)
			local closed = false
			return {
				Send = function(_self: any, msg: string)
					env.charge(15)
					env.ev("call", `webSocket:Send({escapeStr(tostring(msg))})`)
				end,
				Close = function(_self: any)
					env.charge(10)
					if not closed then
						closed = true
						env.ev("call", "webSocket:Close()")
					end
				end,
				OnMessage = { Connect = function() return { Connected = true, Disconnect = function() end } end },
				OnClose = { Connect = function() return { Connected = true, Disconnect = function() end } end },
			}
		end,
	}

	-- Track locked user metatables so getrawmetatable cannot mutate VM/sandbox internals
	local execGlobals: { [string]: any } = {
		-- Identity
		identifyexecutor = function(): (string, string)
			env.charge(5)
			return execName, execVersion
		end,
		getexecutorname = function(): string
			env.charge(5)
			return execName
		end,
		getthreadidentity = getThreadIdentityFn,
		setthreadidentity = setThreadIdentityFn,
		getidentity = getThreadIdentityFn,
		setidentity = setThreadIdentityFn,
		getthreadcontext = getThreadIdentityFn,
		setthreadcontext = setThreadIdentityFn,

		-- Environment & UI
		getgenv = function(): { [string]: any }
			env.charge(5)
			return base
		end,
		getrenv = function(): { [string]: any }
			env.charge(5)
			return renv
		end,
		getreg = function(): { any }
			env.charge(10)
			return { coroutine.running() }
		end,
		gethui = gethuiFn,
		protectgui = protectguiFn,
		unprotectgui = unprotectguiFn,
		getcallingscript = function(): any
			env.charge(5)
			return env.script
		end,

		-- Virtual Filesystem
		writefile = writefileFn,
		readfile = readfileFn,
		appendfile = appendfileFn,
		isfile = isfileFn,
		isfolder = isfolderFn,
		makefolder = makefolderFn,
		listfiles = listfilesFn,
		delfile = delfileFn,
		delfolder = delfolderFn,
		loadfile = loadfileFn,
		dofile = dofileFn,
		getcustomasset = getcustomassetFn,
		getsynasset = getcustomassetFn,

		-- Instance & Signal helpers
		cloneref = function(inst: any): any
			env.charge(10)
			return env.cloneRef(inst)
		end,
		compareinstances = function(a: any, b: any): boolean
			env.charge(5)
			return env.isSameInstance(a, b)
		end,
		getinstances = function(): { any }
			env.charge(20)
			return env.getAllInstances()
		end,
		getnilinstances = function(): { any }
			env.charge(20)
			local all = env.getAllInstances()
			local out: { any } = {}
			for _, inst in all do
				if inst.Parent == nil then
					table.insert(out, inst)
				end
			end
			return out
		end,
		getconnections = function(sig: any): { any }
			env.charge(15)
			return env.getSignalConnections(sig)
		end,
		firesignal = function(sig: any, ...: any)
			env.charge(20)
			env.fireSignal(sig, ...)
		end,
		fireclickdetector = function(cd: any, _dist: number?, eventName: string?)
			env.charge(15)
			env.ev("call", `fireclickdetector({env.fmtval(cd)})`)
			if env.isInstance(cd) then
				local sig = env.getSignal(cd, eventName or "MouseClick")
				if sig then
					env.fireSignal(sig, env.game:GetService("Players").LocalPlayer)
				end
			end
		end,
		fireproximityprompt = function(pp: any)
			env.charge(15)
			env.ev("call", `fireproximityprompt({env.fmtval(pp)})`)
			if env.isInstance(pp) then
				local sig = env.getSignal(pp, "Triggered")
				if sig then
					env.fireSignal(sig, env.game:GetService("Players").LocalPlayer)
				end
			end
		end,
		firetouchinterest = function(part1: any, part2: any, toggle: any)
			env.charge(15)
			env.ev("call", `firetouchinterest({env.fmtval(part1)}, {env.fmtval(part2)}, {env.fmtval(toggle)})`)
			if env.isInstance(part1) and env.isInstance(part2) then
				local sigName = if toggle == 1 or toggle == true then "TouchEnded" else "Touched"
				local sig = env.getSignal(part1, sigName)
				if sig then
					env.fireSignal(sig, part2)
				end
			end
		end,

		-- Closures & Hooks
		checkcaller = function(): boolean
			env.charge(5)
			return true
		end,
		iscclosure = iscclosureFn,
		islclosure = islclosureFn,
		newcclosure = newcclosureFn,
		clonefunction = clonefunctionFn,
		hookfunction = hookfunctionFn,
		replaceclosure = hookfunctionFn,
		restorefunction = restorefunctionFn,
		isexecutorclosure = isexecutorclosureFn,
		checkclosure = isexecutorclosureFn,
		isourclosure = isexecutorclosureFn,
		hookmetamethod = function(obj: any, mm: string, fn: any): any
			env.charge(20)
			if type(fn) ~= "function" then
				error(`invalid argument #3 to 'hookmetamethod' (function expected, got {env.typeof_fn(fn)})`, 0)
			end
			local mmStr = assertString(mm, "hookmetamethod", 2)
			if type(obj) == "table" then
				local mt = getmetatable(obj)
				if type(mt) == "table" and not table.isfrozen(mt) then
					local prev = mt[mmStr]
					mt[mmStr] = fn
					env.ev("call", `hookmetamethod({env.fmtval(obj)}, {escapeStr(mmStr)}, function() end)`)
					return if type(prev) == "function" then prev else function() return nil end
				end
			end
			env.ev("call", `hookmetamethod({env.fmtval(obj)}, {escapeStr(mmStr)}, function() end)`)
			return function()
				return nil
			end
		end,
		getsenv = function(scr: any): { [string]: any }
			env.charge(10)
			return { script = scr }
		end,
		getscriptclosure = function(scr: any): any
			env.charge(20)
			if env.isInstance(scr) then
				local src = env.getInstanceProp(scr, "Source")
				if type(src) == "string" and #src > 0 then
					local fn = ctx.safeLoadstring(src, "=" .. tostring(env.getInstanceProp(scr, "Name") or "Script"))
					return fn
				end
			end
			return nil
		end,
		getscriptfunction = nil :: any,
		getscriptbytecode = function(scr: any): string
			env.charge(10)
			if env.isInstance(scr) then
				local src = env.getInstanceProp(scr, "Source")
				if type(src) == "string" then
					return src
				end
			end
			return ""
		end,
		getscriptsource = function(scr: any): string
			env.charge(10)
			if env.isInstance(scr) then
				local src = env.getInstanceProp(scr, "Source")
				if type(src) == "string" then
					return src
				end
			end
			return ""
		end,
		getscriptfromfunction = function(fn: any): any
			env.charge(10)
			if type(fn) ~= "function" then
				return nil
			end
			local fnEnv = ctx.rawGetfenv(fn)
			if type(fnEnv) == "table" and fnEnv ~= ctx.hostEnv then
				return fnEnv.script
			end
			return nil
		end,
		getscripthash = function(scr: any): string
			env.charge(15)
			local src = if env.isInstance(scr) then (env.getInstanceProp(scr, "Source") or "") else ""
			return sha256Hex(tostring(src))
		end,
		getgc = function(_includeTables: boolean?): { any }
			env.charge(20)
			local out: { any } = {}
			for _, v in base do
				if type(v) == "function" then
					table.insert(out, v)
				end
			end
			return out
		end,
		getloadedmodules = function(): { any }
			env.charge(15)
			local out: { any } = {}
			for _, inst in env.getAllInstances() do
				if env.getInstanceClass(inst) == "ModuleScript" then
					table.insert(out, inst)
				end
			end
			return out
		end,
		getrunningscripts = function(): { any }
			env.charge(10)
			return { env.script }
		end,
		getscripts = function(): { any }
			env.charge(15)
			local out: { any } = {}
			for _, inst in env.getAllInstances() do
				local cls = env.getInstanceClass(inst)
				if cls == "LocalScript" or cls == "ModuleScript" or cls == "Script" then
					table.insert(out, inst)
				end
			end
			return out
		end,
		gethiddenproperty = function(inst: any, prop: string): (any, boolean)
			env.charge(10)
			if env.isInstance(inst) then
				local v = env.getInstanceProp(inst, prop)
				if v ~= nil then
					return v, false
				end
				return (inst :: any)[prop], false
			end
			return nil, false
		end,
		sethiddenproperty = function(inst: any, prop: string, val: any): boolean
			env.charge(10)
			if env.isInstance(inst) then
				local ok = pcall(function()
					(inst :: any)[prop] = val
				end)
				return ok
			end
			return false
		end,
		getcallbackvalue = function(inst: any, prop: string): any
			env.charge(10)
			if env.isInstance(inst) then
				return env.getInstanceProp(inst, prop)
			end
			return nil
		end,
		setcallbackvalue = function(inst: any, prop: string, val: any)
			env.charge(10)
			if env.isInstance(inst) then
				pcall(function()
					(inst :: any)[prop] = val
				end)
			end
		end,
		getnamecallmethod = function(): string
			env.charge(5)
			return namecallMethod
		end,
		setnamecallmethod = function(m: string)
			env.charge(5)
			namecallMethod = assertString(m, "setnamecallmethod", 1)
		end,

		-- Metatable / Readonly (strictly sandboxed)
		isreadonly = function(t: any): boolean
			env.charge(5)
			if type(t) ~= "table" then
				return true
			end
			return table.isfrozen(t)
		end,
		setreadonly = function(t: any, ro: boolean)
			env.charge(10)
			if type(t) == "table" and ro == true and not table.isfrozen(t) then
				table.freeze(t)
			end
		end,
		make_readonly = function(t: any)
			env.charge(10)
			if type(t) == "table" and not table.isfrozen(t) then
				table.freeze(t)
			end
		end,
		setmetatable = function(tbl: any, mt: any): any
			local res = setmetatable(tbl, mt)
			trackedMetatables[tbl] = mt
			return res
		end,
		newproxy = function(withMeta: any): any
			local u = newproxy(withMeta)
			if withMeta == true then
				trackedMetatables[u] = getmetatable(u)
			end
			return u
		end,
		getrawmetatable = function(obj: any): any
			env.charge(10)
			if env.isSandboxProxy(obj) then
				return lockedProxyMeta
			end
			local tracked = trackedMetatables[obj]
			if type(tracked) == "table" then
				return tracked
			end
			if type(obj) ~= "table" then
				return nil
			end
			local mt = getmetatable(obj)
			return if type(mt) == "table" then mt else nil
		end,
		setrawmetatable = function(obj: any, mt: any): any
			env.charge(10)
			if type(obj) ~= "table" or table.isfrozen(obj) then
				error("cannot modify metatable of protected or frozen object", 0)
			end
			local res = setmetatable(obj, mt)
			trackedMetatables[obj] = mt
			return res
		end,

		-- Network / Clipboard / Queue / FPS / Crypto / Compression / Drawing / Cache
		request = requestFn,
		http_request = requestFn,
		http = { request = requestFn },
		HttpGet = httpGetFn,
		HttpGetAsync = httpGetFn,
		HttpPost = httpPostFn,
		HttpPostAsync = httpPostFn,
		setclipboard = setclipboardFn,
		toclipboard = setclipboardFn,
		getclipboard = function(): string
			env.charge(5)
			return clipboardData
		end,
		queue_on_teleport = function(code: string)
			env.charge(15)
			local s = assertString(code, "queue_on_teleport", 1)
			env.ev("call", `queue_on_teleport({escapeStr(s)})`)
		end,
		queueonteleport = nil :: any,
		setfpscap = function(fps: number)
			env.charge(5)
			fpsCap = tonumber(fps) or 60
		end,
		getfpscap = function(): number
			env.charge(5)
			return fpsCap
		end,
		crypt = cryptLib,
		hash = cryptLib.hash,
		sha256 = function(data: string): string
			env.charge(40)
			return sha256Hex(assertString(data, "sha256", 1))
		end,
		hmac = cryptLib.hmac,
		base64_encode = base64Encode,
		base64_decode = base64Decode,
		base64encode = base64Encode,
		base64decode = base64Decode,
		lz4compress = function(s: string): string
			env.charge(25)
			return lz4Compress(assertString(s, "lz4compress", 1))
		end,
		lz4decompress = function(s: string, origSize: number?): string
			env.charge(25)
			return lz4Decompress(assertString(s, "lz4decompress", 1), origSize)
		end,
		Drawing = DrawingLib,
		cleardrawcache = function()
			env.charge(10)
			for _, u in drawingList do
				drawings[u] = nil
			end
			table.clear(drawingList)
		end,
		isrenderobj = function(obj: any): boolean
			env.charge(5)
			return drawings[obj] ~= nil
		end,
		getrenderproperty = function(obj: any, prop: string): any
			env.charge(5)
			local d = drawings[obj]
			return if d then d[prop] else nil
		end,
		setrenderproperty = function(obj: any, prop: string, val: any)
			env.charge(5)
			local d = drawings[obj]
			if d then
				d[prop] = val
			end
		end,
		cache = cacheLib,
		WebSocket = WebSocketLib,
		isrbxactive = function(): boolean return true end,
		iswindowactive = function(): boolean return true end,
		messagebox = function(text: string, caption: string?, flags: number?): number
			env.charge(15)
			env.ev("call", `messagebox({escapeStr(tostring(text))}, {escapeStr(tostring(caption or ""))}, {tostring(tonumber(flags) or 0)})`)
			return 1
		end,
		rconsoleprint = function(msg: string)
			env.charge(10)
			env.ev("call", `rconsoleprint({escapeStr(tostring(msg))})`)
		end,
		rconsolewarn = function(msg: string)
			env.charge(10)
			env.ev("call", `rconsolewarn({escapeStr(tostring(msg))})`)
		end,
		rconsoleerror = function(msg: string)
			env.charge(10)
			env.ev("call", `rconsoleerror({escapeStr(tostring(msg))})`)
		end,
		rconsolename = function(title: string)
			env.charge(10)
			env.ev("call", `rconsolename({escapeStr(tostring(title))})`)
		end,
		rconsoleclear = function()
			env.charge(5)
			env.ev("call", "rconsoleclear()")
		end,
		rconsolecreate = function()
			env.charge(5)
			env.ev("call", "rconsolecreate()")
		end,
		rconsoledestroy = function()
			env.charge(5)
			env.ev("call", "rconsoledestroy()")
		end,
		rconsolesettitle = nil :: any,
		consoleprint = nil :: any,
		mouse1click = function() env.charge(5); env.ev("call", "mouse1click()") end,
		mouse1press = function() env.charge(5); env.ev("call", "mouse1press()") end,
		mouse1release = function() env.charge(5); env.ev("call", "mouse1release()") end,
		mouse2click = function() env.charge(5); env.ev("call", "mouse2click()") end,
		mouse2press = function() env.charge(5); env.ev("call", "mouse2press()") end,
		mouse2release = function() env.charge(5); env.ev("call", "mouse2release()") end,
		mousemoveabs = function(x: number, y: number) env.charge(5); env.ev("call", `mousemoveabs({tonumber(x) or 0}, {tonumber(y) or 0})`) end,
		mousemoverel = function(dx: number, dy: number) env.charge(5); env.ev("call", `mousemoverel({tonumber(dx) or 0}, {tonumber(dy) or 0})`) end,
		mousescroll = function(px: number) env.charge(5); env.ev("call", `mousescroll({tonumber(px) or 0})`) end,
		keypress = function(key: number) env.charge(5); env.ev("call", `keypress({tonumber(key) or 0})`) end,
		keyrelease = function(key: number) env.charge(5); env.ev("call", `keyrelease({tonumber(key) or 0})`) end,

		-- Luraph / Lua 5.1 obfuscator runtime compatibility shims
		load = ctx.safeLoadstring,
		LPH_NO_VIRTUALIZE = function(fn: any): any return fn end,
		LPH_JIT = function(fn: any): any return fn end,
		LPH_JIT_MAX = function(fn: any): any return fn end,
		LPH_JIT_ULTRA = function(fn: any): any return fn end,
		LPH_NO_UPVALUES = function(fn: any): any return fn end,
		LPH_ENCSTR = function(s: any): any return s end,
		LPH_ENCNUM = function(n: any): any return n end,
		LPH_CRASH = function() env.ev("call", "LPH_CRASH()"); error("LPH_CRASH", 0) end,
		LPH_OBFUSCATED = false,
		bit = table.freeze({
			tobit = function(x: number): number
				local u = bit32.band(math.floor(x), 0xFFFFFFFF)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			bnot = function(x: number): number
				local u = bit32.bnot(x)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			band = function(...: number): number
				local u = bit32.band(...)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			bor = function(...: number): number
				local u = bit32.bor(...)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			bxor = function(...: number): number
				local u = bit32.bxor(...)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			lshift = function(x: number, n: number): number
				local u = bit32.lshift(x, n)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			rshift = function(x: number, n: number): number
				local u = bit32.rshift(x, n)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			arshift = function(x: number, n: number): number
				local u = bit32.arshift(x, n)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			rol = function(x: number, n: number): number
				local u = bit32.lrotate(x, n)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
			ror = function(x: number, n: number): number
				local u = bit32.rrotate(x, n)
				return if u >= 0x80000000 then u - 0x100000000 else u
			end,
		}),
	}

	execGlobals.getexecutorversion = function(): string
		env.charge(5)
		return execVersion
	end
	execGlobals.getscriptfunction = execGlobals.getscriptclosure
	execGlobals.queueonteleport = execGlobals.queue_on_teleport
	execGlobals.consoleprint = execGlobals.rconsoleprint
	execGlobals.rconsolesettitle = execGlobals.rconsolename

	local baseDebug = base.debug :: { [string]: any }
	local safeInfoFn = baseDebug.info
	local execDebug: { [string]: any } = {
		traceback = baseDebug.traceback,
		info = safeInfoFn,
		profilebegin = baseDebug.profilebegin,
		profileend = baseDebug.profileend,
		setmemorycategory = baseDebug.setmemorycategory,
		resetmemorycategory = baseDebug.resetmemorycategory,
		getmetatable = execGlobals.getrawmetatable,
		setmetatable = execGlobals.setrawmetatable,
		isvalidlevel = function(lvl: number): boolean
			if type(lvl) ~= "number" or lvl < 0 then
				return false
			end
			return safeInfoFn(lvl + 1, "f") ~= nil
		end,
		getinfo = function(target: any): { [string]: any }?
			env.charge(10)
			if type(target) == "number" then
				local s, l, n, f, a, v = safeInfoFn(target + 1, "slnfa")
				if not f then
					return nil
				end
				return {
					source = s,
					short_src = s,
					currentline = l,
					name = n,
					func = f,
					what = if s == "[C]" then "C" else "Lua",
					nups = 0,
					numparams = a,
					is_vararg = if v then 1 else 0,
				}
			elseif type(target) == "function" then
				local s, l, n, f, a, v = safeInfoFn(target, "slnfa")
				if not f then
					return nil
				end
				return {
					source = s,
					short_src = s,
					currentline = l,
					name = n,
					func = f,
					what = if s == "[C]" then "C" else "Lua",
					nups = 0,
					numparams = a,
					is_vararg = if v then 1 else 0,
				}
			end
			return nil
		end,
	}
	table.freeze(execDebug)
	base.debug = execDebug

	for k, v in execGlobals do
		base[k] = v
	end

	env.setGameMethod("HttpGetAsync", function(_self: any, url: string): string
		env.charge(50)
		env.ev("httpget", `game:HttpGetAsync({escapeStr(tostring(url))})`)
		return ""
	end)
	env.setGameMethod("HttpPostAsync", function(_self: any, url: string, data: any): string
		env.charge(50)
		env.ev("httppost", `game:HttpPostAsync({escapeStr(tostring(url))}, {env.fmtval(data)})`)
		return ""
	end)
end

return executor
