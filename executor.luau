--!strict
--!nolint DeprecatedApi
-- executor.luau: Opt-in virtual Roblox executor (UNC) environment layered on top of the sandbox.

local crypto = require("./crypto")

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
	rawMeta: { [any]: any },
	readonlyShadow: { [any]: { [any]: any } },
	rawGetmetatable: (any) -> any,
	rawSetmetatable: (any, any) -> any,
	safeSetmetatable: (any, any) -> any,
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

local function base64Encode(data: string): string
	return crypto.base64Encode(data)
end

local function base64Decode(data: string): string
	return crypto.base64Decode(data, true)
end

local function sha256Hex(msg: string): string
	return crypto.sha256Hex(msg)
end

local function hexEncodeStr(data: string): string
	local out = table.create(#data)
	for i = 1, #data do
		out[i] = string.format("%02x", string.byte(data, i))
	end
	return table.concat(out)
end

local function hexDecodeStr(hex: string): string
	local clean = (string.gsub(hex, "%s+", ""))
	local out = table.create(#clean // 2)
	local idx = 1
	for i = 1, #clean, 2 do
		out[idx] = string.char(tonumber(string.sub(clean, i, i + 1), 16) or 0)
		idx += 1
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
			error("file not found", 0)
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
		if vFiles[norm] == nil then
			error(`file not found: '{p}'`, 0)
		end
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
			folder.Name = "Main"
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
			local clonedC = function(...: any): ...any
				return (fn :: (...any) -> ...any)(...)
			end
			if env.cFuncNames[fn] then
				env.cFuncNames[clonedC] = env.cFuncNames[fn]
			end
			return clonedC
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
			RawHeaders = "",
			Cookies = {},
			Body = "",
		}
	end

	-- Clipboard, FPS cap, thread identity, namecall, metatable tracking & protected GUI state
	local clipboardData = ""
	local fpsCap = 60
	local threadIdentity = 8
	local protectedGuis: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local readonlyOrigMt: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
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
		base64_encode = base64Encode,
		base64_decode = base64Decode,
		base64 = {
			encode = base64Encode,
			decode = base64Decode,
		},
		hex = {
			encode = hexEncodeStr,
			decode = hexDecodeStr,
		},
		random = function(size: number): string
			env.charge(15)
			local n = math.max(0, math.min(math.floor(tonumber(size) or 0), 4096))
			local bytes = table.create(n)
			for i = 1, n do
				bytes[i] = string.char(math.random(0, 255))
			end
			return table.concat(bytes)
		end,
		generatebytes = function(size: number): string
			env.charge(15)
			return base64Encode(cryptLib.random(size))
		end,
		generatekey = function(): string
			return cryptLib.generatebytes(32)
		end,
		hash = function(data: string, algo: string?): string
			env.charge(40)
			local d = assertString(data, "crypt.hash", 1)
			local a = string.lower(tostring(algo or "sha256"))
			if a == "md5" then
				return crypto.md5Hex(d)
			elseif a == "sha1" or a == "sha-1" then
				return crypto.sha1Hex(d)
			elseif a == "sha384" or a == "sha-384" then
				return crypto.sha384Hex(d)
			elseif a == "sha512" or a == "sha-512" then
				return crypto.sha512Hex(d)
			elseif a == "blake2b" or a == "blake2" then
				return crypto.blake2bHex(d, 32)
			elseif a == "blake3" then
				return crypto.blake3Hex(d)
			end
			return crypto.sha256Hex(d)
		end,
		hmac = function(data: string, key: string, algo: string?): string
			env.charge(50)
			local d = assertString(data, "crypt.hmac", 1)
			local k = assertString(key, "crypt.hmac", 2)
			local a = if algo ~= nil then string.lower(tostring(algo)) else "sha256"
			local hashFn = crypto.sha256
			local blk = 64
			if a == "md5" then
				hashFn = crypto.md5
			elseif a == "sha1" or a == "sha-1" then
				hashFn = crypto.sha1
			elseif a == "sha384" or a == "sha-384" then
				hashFn = crypto.sha384
				blk = 128
			elseif a == "sha512" or a == "sha-512" then
				hashFn = crypto.sha512
				blk = 128
			end
			return hexEncodeStr(crypto.hmac(d, k, hashFn, blk))
		end,
		lz4compress = function(s: string): string
			env.charge(25)
			return crypto.lz4Compress(assertString(s, "crypt.lz4compress", 1))
		end,
		lz4decompress = function(s: string, origSize: number?): string
			env.charge(25)
			return crypto.lz4Decompress(assertString(s, "crypt.lz4decompress", 1), origSize)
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
	local VALID_DRAWING_TYPES: { [string]: boolean } = {
		Line = true,
		Text = true,
		Image = true,
		Circle = true,
		Square = true,
		Quad = true,
		Triangle = true,
	}
	local drawings: { [any]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
	local drawingList: { any } = {}
	local drawingMt: { [string]: any } = {
		__index = function(self: any, k: string): any
			local d = drawings[self]
			if not d or d._destroyed then
				return nil
			end
			if k == "Remove" or k == "Destroy" then
				return function()
					env.charge(10)
					d._destroyed = true
					d.Visible = false
				end
			end
			return d[k]
		end,
		__newindex = function(self: any, k: string, v: any)
			local d = drawings[self]
			if not d or d._destroyed then
				return
			end
			d[k] = v
		end,
		__tostring = function(self: any): string
			local d = drawings[self]
			return if d and not d._destroyed then `Drawing.{d._type}` else "Drawing"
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
			if not VALID_DRAWING_TYPES[kStr] then
				error(`invalid Drawing type '{kStr}'`, 0)
			end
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
				Color = env.Color3.new(1, 1, 1),
				Position = env.Vector2.zero,
				Size = if kStr == "Text" then 13 else env.Vector2.zero,
				Text = "",
				TextBounds = env.Vector2.zero,
				Font = 0,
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
			local lvl = 2
			while true do
				local f, s = ctx.rawDebugInfo(lvl, "fs")
				if not f then
					break
				end
				if not ctx.isHostFunc(f, s) then
					local fnEnv = ctx.rawGetfenv(f)
					if type(fnEnv) == "table" and fnEnv ~= base and fnEnv ~= renv and fnEnv.script ~= nil then
						return fnEnv.script
					end
				end
				lvl += 1
			end
			return nil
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
			if env.typeof_fn(sig) ~= "RBXScriptSignal" then
				error(`invalid argument #1 to 'getconnections' (RBXScriptSignal expected, got {env.typeof_fn(sig)})`, 0)
			end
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
		newlclosure = function(fn: any): (...any) -> ...any
			env.charge(15)
			if type(fn) ~= "function" then
				error(`invalid argument #1 to 'newlclosure' (function expected, got {env.typeof_fn(fn)})`, 0)
			end
			local factory = getCloneFactory()
			if factory then
				local wrapped = factory(fn)
				ctx.rawSetfenv(wrapped, base)
				return wrapped
			end
			local w: any = function(...: any): ...any
				return (fn :: (...any) -> ...any)(...)
			end
			ctx.rawSetfenv(w, base)
			return w
		end,
		clonefunction = clonefunctionFn,
		cloneclosure = clonefunctionFn,
		hookfunction = hookfunctionFn,
		hookfunc = hookfunctionFn,
		replaceclosure = hookfunctionFn,
		restorefunction = restorefunctionFn,
		isexecutorclosure = isexecutorclosureFn,
		checkclosure = isexecutorclosureFn,
		isourclosure = isexecutorclosureFn,
		getfunctionhash = function(fn: any): string
			env.charge(15)
			if type(fn) ~= "function" then
				error(`invalid argument #1 to 'getfunctionhash' (function expected, got {env.typeof_fn(fn)})`, 0)
			end
			return sha256Hex(tostring(fn))
		end,
		decompile = function(scr: any): string
			env.charge(30)
			if env.isInstance(scr) then
				return tostring(env.getInstanceProp(scr, "Source") or "-- decompiled")
			end
			return "-- decompiled"
		end,
		hookmetamethod = function(obj: any, mm: string, fn: any): any
			env.charge(20)
			if type(fn) ~= "function" then
				error(`invalid argument #3 to 'hookmetamethod' (function expected, got {env.typeof_fn(fn)})`, 0)
			end
			local mmStr = assertString(mm, "hookmetamethod", 2)
			env.ev("call", `hookmetamethod({env.fmtval(obj)}, {escapeStr(mmStr)}, function() end)`)
			if env.isInstance(obj) then
				return env.hookInstMetamethod(mmStr, fn)
			end
			if type(obj) == "table" or type(obj) == "userdata" then
				local mt = ctx.rawMeta[obj] or (if type(obj) == "table" then ctx.rawGetmetatable(obj) else nil)
				if type(mt) == "table" then
					local sh = ctx.readonlyShadow[mt]
					if sh ~= nil then
						local prev = sh[mmStr]
						sh[mmStr] = fn
						return if type(prev) == "function" then prev else function() return nil end
					elseif not table.isfrozen(mt) then
						local prev = mt[mmStr]
						mt[mmStr] = fn
						if type(obj) == "table" then
							local nativeMt = ctx.rawGetmetatable(obj)
							if type(nativeMt) == "table" and nativeMt ~= mt and not table.isfrozen(nativeMt) then
								nativeMt[mmStr] = fn
							end
						end
						return if type(prev) == "function" then prev else function() return nil end
					end
				end
			end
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
		getgc = function(includeTables: boolean?): { any }
			env.charge(20)
			local seen: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
			local out: { any } = {}
			local function addItem(v: any)
				if (type(v) == "function" or (includeTables == true and type(v) == "table")) and not seen[v] then
					seen[v] = true
					table.insert(out, v)
				end
			end
			for _, v in base do
				addItem(v)
				if type(v) == "table" and v ~= base and v ~= renv then
					for _, sub in v do
						addItem(sub)
					end
				end
			end
			if includeTables == true then
				for _, inst in env.getAllInstances() do
					if not seen[inst] then
						seen[inst] = true
						table.insert(out, inst)
					end
				end
			end
			return out
		end,
		filtergc = function(_filterType: string, _filterOpts: { [string]: any }?, _returnOne: boolean?): any
			env.charge(15)
			return nil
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
			if not env.isInstance(inst) then
				error(`invalid argument #1 to 'sethiddenproperty' (Instance expected, got {env.typeof_fn(inst)})`, 0)
			end
			local ok = pcall(function()
				(inst :: any)[prop] = val
			end)
			return ok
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
		getcallbackmember = nil :: any,
		setscriptable = function(inst: any, prop: string, _val: boolean): boolean
			env.charge(10)
			return env.isInstance(inst) and (env.getInstanceProp(inst, prop) ~= nil or prop == "Parent")
		end,
		isscriptable = function(inst: any, prop: string): boolean
			env.charge(5)
			return env.isInstance(inst) and (env.getInstanceProp(inst, prop) ~= nil or prop == "Parent")
		end,
		isnetworkowner = function(part: any): boolean
			env.charge(5)
			return env.isInstance(part)
		end,
		replicatesignal = function(sig: any, ...: any)
			env.charge(15)
			env.ev("call", `replicatesignal({env.fmtval(sig)})`)
		end,
		saveinstance = function(_opts: any?)
			env.charge(50)
			env.ev("call", "saveinstance()")
		end,
		setsimulationradius = function(r: number, _maxR: number?)
			env.charge(10)
			env.ev("call", `setsimulationradius({tonumber(r) or 0})`)
		end,
		getactors = function(): { any }
			env.charge(10)
			local out: { any } = {}
			for _, inst in env.getAllInstances() do
				if env.getInstanceClass(inst) == "Actor" then
					table.insert(out, inst)
				end
			end
			return out
		end,
		run_on_actor = function(_actor: any, code: string, ...: any)
			env.charge(30)
			local fn, err = ctx.safeLoadstring(assertString(code, "run_on_actor", 2), "=Actor")
			if not fn then
				error(tostring(err), 0)
			end
			(fn :: (...any) -> ...any)(...)
		end,
		create_comm_channel = function(): (number, any)
			env.charge(15)
			local id = math.random(1, 1000000)
			local ev = env.newInstanceInternal("BindableEvent")
			return id, ev
		end,
		printidentity = function(prefix: string?)
			env.charge(5)
			local p = if prefix ~= nil then tostring(prefix) else "Current identity is"
			(base.print :: (...any) -> ())(`{p} {threadIdentity}`)
		end,
		getnamecallmethod = function(): string?
			env.charge(5)
			return env.getNamecallMethod()
		end,
		setnamecallmethod = function(m: string)
			env.charge(5)
			env.setNamecallMethod(assertString(m, "setnamecallmethod", 1))
		end,

		-- Metatable / Readonly (strictly sandboxed & reversible)
		isreadonly = function(t: any): boolean
			env.charge(5)
			if type(t) ~= "table" then
				return true
			end
			return table.isfrozen(t) or ctx.readonlyShadow[t] ~= nil
		end,
		setreadonly = function(t: any, ro: boolean)
			env.charge(10)
			if type(t) ~= "table" or table.isfrozen(t) then
				return
			end
			if ro == true then
				if ctx.readonlyShadow[t] ~= nil then
					return
				end
				local orig = ctx.rawMeta[t] or ctx.rawGetmetatable(t)
				readonlyOrigMt[t] = orig
				local shadow: { [any]: any } = {}
				for k, v in next, t do
					shadow[k] = v
				end
				for k in shadow do
					rawset(t, k, nil)
				end
				ctx.readonlyShadow[t] = shadow
				ctx.rawSetmetatable(t, {
					__index = function(self: any, k: any): any
						if k == nil then
							return nil
						end
						local v = shadow[k]
						if v ~= nil then
							return v
						end
						if type(orig) == "table" then
							local origIdx = orig.__index
							if type(origIdx) == "function" then
								return (origIdx :: (...any) -> any)(self, k)
							elseif type(origIdx) == "table" then
								return origIdx[k]
							end
						end
						return nil
					end,
					__newindex = function()
						error("attempt to modify a readonly table", 2)
					end,
					__len = function(): number
						return #shadow
					end,
					__iter = function(): (any, any)
						return next, shadow
					end,
				})
			elseif ro == false then
				local shadow = ctx.readonlyShadow[t]
				if shadow ~= nil then
					local orig = readonlyOrigMt[t]
					ctx.readonlyShadow[t] = nil
					readonlyOrigMt[t] = nil
					ctx.rawSetmetatable(t, nil)
					for k, v in shadow do
						rawset(t, k, v)
					end
					if orig ~= nil then
						if type(orig) == "table" and orig.__metatable ~= nil then
							ctx.rawMeta[t] = nil
							ctx.safeSetmetatable(t, orig)
						else
							ctx.rawMeta[t] = orig
							ctx.rawSetmetatable(t, orig)
						end
					end
				end
			end
		end,
		make_readonly = nil :: any,
		getrawmetatable = function(obj: any): any
			env.charge(10)
			if type(obj) == "string" then
				return base.string
			end
			if env.isInstance(obj) then
				return env.virtualInstMt
			end
			if env.isSandboxProxy(obj) then
				return lockedProxyMeta
			end
			local tracked = ctx.rawMeta[obj]
			if type(tracked) == "table" then
				return tracked
			end
			if type(obj) ~= "table" then
				return nil
			end
			local mt = ctx.rawGetmetatable(obj)
			return if type(mt) == "table" then mt else nil
		end,
		setrawmetatable = function(obj: any, mt: any): any
			env.charge(10)
			if type(obj) ~= "table" or table.isfrozen(obj) or ctx.readonlyShadow[obj] ~= nil then
				error("cannot modify metatable of protected or frozen object", 0)
			end
			if mt ~= nil and type(mt) ~= "table" then
				error(`invalid argument #2 to 'setrawmetatable' (nil or table expected, got {env.typeof_fn(mt)})`, 0)
			end
			ctx.rawMeta[obj] = mt
			if type(mt) == "table" and mt.__metatable ~= nil then
				local proxyMt: { [any]: any } = {}
				for mk, mv in mt do
					if mk ~= "__metatable" then
						proxyMt[mk] = mv
					end
				end
				ctx.rawSetmetatable(obj, proxyMt)
			else
				ctx.rawSetmetatable(obj, mt)
			end
			return obj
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
		getfps = function(): number
			env.charge(5)
			return fpsCap
		end,
		getobjects = function(query: any): { any }
			env.charge(20)
			env.ev("call", `getobjects({env.fmtval(query)})`)
			if type(query) == "string" then
				local matches: { any } = {}
				for _, inst in env.getAllInstances() do
					if env.getInstanceClass(inst) == query then
						table.insert(matches, inst)
					end
				end
				if #matches > 0 then
					return matches
				end
				return { env.newInstanceInternal("Folder") }
			elseif env.isInstance(query) then
				return query:GetDescendants()
			end
			return {}
		end,
		crypt = cryptLib,
		base64 = cryptLib.base64,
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
			return crypto.lz4Compress(assertString(s, "lz4compress", 1))
		end,
		lz4decompress = function(s: string, origSize: number?): string
			env.charge(25)
			return crypto.lz4Decompress(assertString(s, "lz4decompress", 1), origSize)
		end,
		Drawing = DrawingLib,
		cleardrawcache = function()
			env.charge(10)
			for _, u in drawingList do
				local d = drawings[u]
				if d then
					d._destroyed = true
					d.Visible = false
				end
			end
			table.clear(drawingList)
		end,
		isrenderobj = function(obj: any): boolean
			env.charge(5)
			local d = drawings[obj]
			return d ~= nil and not d._destroyed
		end,
		getrenderproperty = function(obj: any, prop: string): any
			env.charge(5)
			local d = drawings[obj]
			return if d and not d._destroyed then d[prop] else nil
		end,
		setrenderproperty = function(obj: any, prop: string, val: any)
			env.charge(5)
			local d = drawings[obj]
			if d and not d._destroyed then
				d[prop] = val
			end
		end,
		cache = cacheLib,
		cache_replace = cacheLib.replace,
		WebSocket = WebSocketLib,
		isrbxactive = function(): boolean return true end,
		iswindowactive = function(): boolean return true end,
		messagebox = function(text: string, caption: string?, flags: number?): number
			env.charge(15)
			env.ev("call", `messagebox({escapeStr(tostring(text))}, {escapeStr(tostring(caption or ""))}, {tostring(tonumber(flags) or 0)})`)
			return 1
		end,
		messageboxex = function(text: string, caption: string?, flags: number?): number
			env.charge(15)
			env.ev("call", `messageboxex({escapeStr(tostring(text))}, {escapeStr(tostring(caption or ""))}, {tostring(tonumber(flags) or 0)})`)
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
		rconsoleinput = function(): string
			env.charge(10)
			env.ev("call", "rconsoleinput()")
			return ""
		end,
		rconsoleerr = nil :: any,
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
	execGlobals.getmodules = execGlobals.getloadedmodules
	execGlobals.queueonteleport = execGlobals.queue_on_teleport
	execGlobals.consoleprint = execGlobals.rconsoleprint
	execGlobals.rconsolesettitle = execGlobals.rconsolename
	execGlobals.rconsoleerr = execGlobals.rconsoleerror
	execGlobals.getcallbackmember = execGlobals.getcallbackvalue
	execGlobals.make_readonly = function(t: any)
		(execGlobals.setreadonly :: (any, boolean) -> ())(t, true)
	end

	local baseDebug = base.debug :: { [string]: any }
	local safeInfoFn = baseDebug.info
	local isvalidlevelFn = function(lvl: number): boolean
		if type(lvl) ~= "number" or lvl < 0 then
			return false
		end
		return safeInfoFn(lvl + 1, "f") ~= nil
	end
	local execDebug: { [string]: any } = {
		traceback = baseDebug.traceback,
		info = safeInfoFn,
		profilebegin = baseDebug.profilebegin,
		profileend = baseDebug.profileend,
		setmemorycategory = baseDebug.setmemorycategory,
		resetmemorycategory = baseDebug.resetmemorycategory,
		getmemorycategory = function(): string
			return "default"
		end,
		isvalidlevel = isvalidlevelFn,
		validlevel = isvalidlevelFn,
		getregistry = execGlobals.getreg,
		getcallstack = function(): { any }
			return {}
		end,
		getupvalues = function(_fn: any): { any }
			return {}
		end,
		getupvalue = function(_fn: any, _idx: number): any
			return nil
		end,
		setupvalue = function(_fn: any, _idx: number, _val: any) end,
		getconstants = function(_fn: any): { any }
			return {}
		end,
		getconstant = function(_fn: any, _idx: number): any
			return nil
		end,
		setconstant = function(_fn: any, _idx: number, _val: any) end,
		getprotos = function(_fn: any): { any }
			return {}
		end,
		getproto = function(_fn: any, _idx: number): any
			return nil
		end,
		getstack = function(_lvl: number, _idx: number?): any
			return {}
		end,
		setstack = function(_lvl: number, _idx: number, _val: any) end,
		setinfo = function(_target: any, _tbl: { [string]: any }) end,
		dumpcodesize = function(): number
			return 0
		end,
		dumpheap = function(): string
			return ""
		end,
		dumprefs = function(): string
			return ""
		end,
		tracerefs = function(): { any }
			return {}
		end,
		loadmodule = function(scr: any): any
			if env.isInstance(scr) then
				return (base.require :: (any) -> any)(scr)
			end
			return nil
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

	env.setGameMethod("HttpGet", function(_self: any, url: string): string
		env.charge(50)
		env.ev("httpget", `game:HttpGet({escapeStr(tostring(url))})`)
		return ""
	end)
	env.setGameMethod("HttpPost", function(_self: any, url: string, data: any): string
		env.charge(50)
		env.ev("httppost", `game:HttpPost({escapeStr(tostring(url))}, {env.fmtval(data)})`)
		return ""
	end)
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
	env.setGameMethod("GetObjects", function(_self: any, url: string): { any }
		env.charge(50)
		env.ev("call", `game:GetObjects({escapeStr(tostring(url))})`)
		return { env.newInstanceInternal("Folder") }
	end)
end

return executor
