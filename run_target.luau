--!strict
--!nolint DeprecatedApi
-- run_target.luau: compiles and runs a target Luau script inside the isolated Roblox mock environment.

local sandbox = require("./sandbox")
local defaults = require("./defaults")
local json = require("./json")
local executor = require("./executor")

export type RunOptions = {
	source: string,
	name: string?,
	budget: number?,
	maxInstances: number?,
	logReads: boolean?,
	trackUnknown: boolean?,
	strictMembers: boolean?,
	emitProtocol: boolean?,
	marker: string?,
	executor: boolean?,
	executorName: string?,
	traceStdlib: boolean?,
}

export type RunResult = {
	ok: boolean,
	loadError: string?,
	runtimeError: string?,
	events: { sandbox.LogEvent },
	rawPrints: { string },
	summary: {
		events: number,
		ops: number,
		instances: number,
		classes: { [string]: number },
		services: { [string]: number },
		unknown: { [string]: number },
	},
}

local rawLoadstring: any = (getfenv(0) :: any).loadstring
local rawGetfenv: any = getfenv
local rawSetfenv: any = setfenv
local rawGetmetatable: any = getmetatable
local rawSetmetatable: any = setmetatable
local rawNewproxy: any = newproxy
local rawDebugInfo: any = debug.info
local rawDebugTraceback: any = debug.traceback
local rawPrint = print
local hostEnv = rawGetfenv(1)

local function cloneFrozen(tbl: any): any
	if table.isfrozen(tbl) then
		return tbl
	end
	local c = table.clone(tbl)
	table.freeze(c)
	return c
end

local function runTarget(opts: RunOptions): RunResult
	local budget = opts.budget or 200_000_000
	local maxInstances = opts.maxInstances or 200_000
	local chunkName = "=" .. (opts.name or "Script")
	local marker = opts.marker or "__ENVLOG__"

	local function emit(payload: { [string]: any })
		if opts.emitProtocol then
			rawPrint(marker .. json.encode(payload))
		end
	end

	type TaskItem = {
		fireAt: number?,
		fn: any,
		args: { any },
		n: number,
		cancelled: boolean,
		thread: thread,
	}
	local deferredQueue: { TaskItem } = {}
	local delayedQueue: { TaskItem } = {}
	local taskCancelled: { [thread]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local taskRefByThread: { [thread]: TaskItem } = setmetatable({}, { __mode = "k" }) :: any
	local totalTaskSteps = 0
	local targetThread: thread? = nil

	local env = sandbox.create({
		budget = budget,
		maxInstances = maxInstances,
		logReads = opts.logReads,
		trackUnknown = opts.trackUnknown,
		strictMembers = opts.strictMembers,
		hasPendingTasks = function(): boolean
			for _, item in deferredQueue do
				if not item.cancelled and not taskCancelled[item.thread] then
					return true
				end
			end
			for _, item in delayedQueue do
				if not item.cancelled and not taskCancelled[item.thread] then
					return true
				end
			end
			return false
		end,
		isMainThread = function(): boolean
			return coroutine.running() == targetThread
		end,
		onEvent = if opts.emitProtocol
			then function(event: sandbox.LogEvent)
				emit({ type = "event", kind = event.kind, text = event.text })
			end
			else nil,
	})

	local baseEpoch = os.time()
	local startClock = os.clock()
	local simTime = 0

	local stdlibCount = 0
	local MAX_STDLIB_EVENTS = 500
	local stdlibSeen: { [string]: boolean } = {}
	local function logStdlib(text: string)
		if stdlibCount < MAX_STDLIB_EVENTS and not stdlibSeen[text] then
			stdlibSeen[text] = true
			stdlibCount += 1
			env.ev("stdlib", text)
		end
	end

	local function currentTick(): number
		env.charge(5)
		return baseEpoch + (os.clock() - startClock) + simTime
	end

	local function currentTime(): number
		env.charge(5)
		return (os.clock() - startClock) + simTime
	end

	local inFrameStep = false

	local function advanceFrameSteps(adv: number, startSim: number)
		if adv <= 0 or inFrameStep then
			return
		end
		inFrameStep = true
		local numSteps = math.clamp(math.floor(adv * 60), 1, 120)
		local stepDt = adv / numSteps
		local baseClock = os.clock() - startClock
		local okStep, stepErr = true, nil :: any
		for s = 1, numSteps do
			okStep, stepErr = pcall(env.stepFrame, stepDt, baseClock + startSim + s * stepDt)
			if not okStep then
				break
			end
		end
		inFrameStep = false
		if not okStep then
			error(tostring(stepErr), 0)
		end
	end

	local function drainTasks(upToTime: number?, maxCycles: number)
		local cycles = 0
		while cycles < maxCycles and totalTaskSteps < 10000 do
			cycles += 1
			local didWork = false
			while #deferredQueue > 0 and totalTaskSteps < 10000 do
				local item = table.remove(deferredQueue, 1)
				if item and not item.cancelled and not taskCancelled[item.thread] then
					didWork = true
					totalTaskSteps += 1
					env.charge(50)
					local ok, err = coroutine.resume(item.thread, table.unpack(item.args, 1, item.n))
					if not ok then
						error(tostring(err), 0)
					end
				end
			end
			if #delayedQueue > 0 then
				table.sort(delayedQueue, function(a: TaskItem, b: TaskItem): boolean
					return (a.fireAt or 0) < (b.fireAt or 0)
				end)
				local head = delayedQueue[1]
				if head and (upToTime == nil or (head.fireAt or 0) <= upToTime) then
					local item = table.remove(delayedQueue, 1)
					if item and not item.cancelled and not taskCancelled[item.thread] then
						didWork = true
						totalTaskSteps += 1
						local adv = 0
						local prevSim = simTime
						if item.fireAt and item.fireAt > simTime then
							adv = item.fireAt - simTime
							simTime = item.fireAt
						end
						advanceFrameSteps(adv, prevSim)
						env.charge(50)
						local ok: boolean
						local err: any
						if item.fn == nil then
							ok, err = coroutine.resume(item.thread, item.args[1], (os.clock() - startClock) + simTime)
						else
							ok, err = coroutine.resume(item.thread, table.unpack(item.args, 1, item.n))
						end
						if not ok then
							error(tostring(err), 0)
						end
					elseif item then
						didWork = true
					end
				end
			end
			if not didWork then
				break
			end
		end
	end

	local function waitFn(t: number?): (number, number)
		env.charge(200)
		local dt = tonumber(t) or 0.03
		if dt < 0 then
			dt = 0
		end
		local step = math.max(dt, 0.03)
		local running = coroutine.running()
		if targetThread ~= nil and running ~= targetThread then
			local item: TaskItem = {
				fireAt = simTime + step,
				fn = nil,
				args = { step },
				n = 1,
				cancelled = false,
				thread = running,
			}
			taskRefByThread[running] = item
			table.insert(delayedQueue, item)
			return coroutine.yield()
		end
		local targetTime = simTime + step
		drainTasks(targetTime, 256)
		local rem = targetTime - simTime
		if rem > 0 then
			local prevSim = simTime
			simTime = targetTime
			advanceFrameSteps(rem, prevSim)
		elseif not inFrameStep then
			advanceFrameSteps(0.016, simTime)
		end
		return dt, currentTime()
	end
	env.setWaitHandler(waitFn)

	local base: { [string]: any } = {}
	local allowedEnvs: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	allowedEnvs[base] = true

	local safeOs = table.freeze({
		clock = function(): number
			return os.clock() + simTime
		end,
		date = function(fmt: string?, ts: number?): any
			local vTs = if ts ~= nil then ts else math.floor(baseEpoch + (os.clock() - startClock) + simTime)
			if fmt == nil then
				return os.date(nil, vTs)
			end
			return os.date(fmt, vTs)
		end,
		difftime = os.difftime,
		time = function(tbl: any?): number
			if tbl ~= nil then
				return os.time(tbl)
			end
			return math.floor(baseEpoch + (os.clock() - startClock) + simTime)
		end,
	})

	local hostSources: { [string]: boolean } = {}
	local function addHostSource(fn: any)
		if type(fn) == "function" then
			local s = rawDebugInfo(fn, "s")
			if type(s) == "string" and s ~= "[C]" then
				hostSources[s] = true
			end
		end
	end
	addHostSource(runTarget)
	addHostSource(env.print_fn)
	addHostSource(env.Vector3.new)
	addHostSource(defaults.getSuperclass)
	addHostSource(json.encode)
	addHostSource(executor.install)

	local function isEntrySource(src: any): boolean
		if type(src) ~= "string" then
			return false
		end
		return string.match(src, "[/\\]?entry%.luau$") ~= nil
			or string.match(src, "[/\\]?test_luau%.luau$") ~= nil
	end

	local function isHostSource(src: any): boolean
		if type(src) ~= "string" or src == "[C]" then
			return false
		end
		if hostSources[src] or isEntrySource(src) then
			return true
		end
		return string.match(src, "[/\\]?run_target%.luau$") ~= nil
			or string.match(src, "[/\\]?sandbox%.luau$") ~= nil
			or string.match(src, "[/\\]?mock%.luau$") ~= nil
			or string.match(src, "[/\\]?defaults%.luau$") ~= nil
			or string.match(src, "[/\\]?enums%.luau$") ~= nil
			or string.match(src, "[/\\]?json%.luau$") ~= nil
			or string.match(src, "[/\\]?crypto%.luau$") ~= nil
			or string.match(src, "[/\\]?executor%.luau$") ~= nil
	end

	local runBodyFn: any = nil

	local function isBottomHarness(fn: any, src: any): boolean
		return fn == runBodyFn or fn == drainTasks or fn == runTarget or isEntrySource(src)
	end

	local function isCFunction(fn: (...any) -> ...any): boolean
		return rawDebugInfo(fn, "s") == "[C]"
	end

	local function isHostFunc(fn: any, src: any?): boolean
		local s = src or rawDebugInfo(fn, "s")
		if isHostSource(s) then
			return true
		end
		if s ~= "[C]" and type(fn) == "function" then
			return rawGetfenv(fn) == hostEnv
		end
		return false
	end

	local function maskedInfo(fn: any, opts: string, fnName: string): ...any
		local out: { any } = {}
		local n = 0
		for i = 1, #opts do
			local ch = string.sub(opts, i, i)
			if ch == "s" then
				n += 1
				out[n] = "[C]"
			elseif ch == "l" then
				n += 1
				out[n] = -1
			elseif ch == "n" then
				n += 1
				out[n] = fnName
			elseif ch == "f" then
				n += 1
				out[n] = fn
			elseif ch == "a" then
				n += 1
				out[n] = 0
				n += 1
				out[n] = true
			end
		end
		return table.unpack(out, 1, n)
	end

	local function resolveStackFrame(co: thread?, startRawLvl: number, targetVirtualLvl: number): (any, string?, number?)
		local raw = startRawLvl
		local v = 0
		while true do
			local f: any, s: any
			if co ~= nil then
				f, s = rawDebugInfo(co, raw, "fs")
			else
				f, s = rawDebugInfo(raw, "fs")
			end
			if not f or isBottomHarness(f, s) then
				return nil, nil, nil
			end
			local nf: any, ns: any
			if co ~= nil then
				nf, ns = rawDebugInfo(co, raw + 1, "fs")
			else
				nf, ns = rawDebugInfo(raw + 1, "fs")
			end
			if s == "[C]" and nf and not isBottomHarness(nf, ns) and isHostFunc(nf, ns) then
				raw += 1
				continue
			end
			if isHostFunc(f, s) and nf and not isBottomHarness(nf, ns) and isHostFunc(nf, ns) then
				raw += 1
				continue
			end
			v += 1
			if v == targetVirtualLvl then
				return f, s, raw
			end
			raw += 1
		end
	end

	local function checkRawDebugInfo(...: any)
		local okChk, errChk = pcall(rawDebugInfo, ...)
		if not okChk then
			local msg = tostring(errChk)
			local stripped = string.match(msg, "^.-:%d+: (.+)$")
			error(stripped or msg, 0)
		end
	end

	local safeInfo: (...any) -> ...any
	safeInfo = function(arg1: any, arg2: any, arg3: any): ...any
		if type(arg1) == "function" then
			local fn = arg1
			local opts = arg2
			checkRawDebugInfo(fn, opts)
			if isHostFunc(fn, nil) then
				return maskedInfo(fn, opts, env.cFuncNames[fn] or "")
			end
			return rawDebugInfo(fn, opts)
		elseif type(arg1) == "thread" then
			local co = arg1 :: thread
			local lvl = arg2
			local opts = arg3
			if type(lvl) ~= "number" or lvl < 0 or type(opts) ~= "string" then
				checkRawDebugInfo(co, lvl, opts)
				return rawDebugInfo(co, lvl, opts)
			end
			checkRawDebugInfo(0, opts)
			local isSelf = co == coroutine.running()
			if isSelf and lvl == 0 then
				return maskedInfo(safeInfo, opts, "info")
			end
			local startLvl = if isSelf then 3 else 1
			local f, s, rawLvl = resolveStackFrame(co, startLvl, lvl)
			if not f or not rawLvl then
				return
			end
			if isHostFunc(f, s) then
				return maskedInfo(f, opts, env.cFuncNames[f] or "")
			end
			return rawDebugInfo(co, if isSelf then rawLvl - 1 else rawLvl, opts)
		else
			local lvl = arg1
			local opts = arg2
			if type(lvl) ~= "number" or lvl < 0 or type(opts) ~= "string" then
				checkRawDebugInfo(lvl, opts)
				return rawDebugInfo(lvl, opts)
			end
			checkRawDebugInfo(0, opts)
			if lvl == 0 then
				return maskedInfo(safeInfo, opts, "info")
			end
			local f, s, rawLvl = resolveStackFrame(nil, 3, lvl)
			if not f or not rawLvl then
				return
			end
			if isHostFunc(f, s) then
				return maskedInfo(f, opts, env.cFuncNames[f] or "")
			end
			return rawDebugInfo(rawLvl - 1, opts)
		end
	end

	local function isHostTbLine(line: string): boolean
		local srcPart = string.match(line, "^(.-):%d+")
		if srcPart and isHostSource(srcPart) then
			return true
		end
		return false
	end

	local function safeTraceback(arg1: any, arg2: any, arg3: any): string
		local rawTb: string
		local hasMsg = false
		local msgLines = 0
		if type(arg1) == "thread" then
			local co = arg1 :: thread
			local msg = arg2
			local lvl = arg3
			if msg ~= nil then
				hasMsg = true
				local msgStr = tostring(msg)
				msgLines = 1
				for _ in string.gmatch(msgStr, "\n") do
					msgLines += 1
				end
			end
			local effLvl = if co == coroutine.running()
				then (if lvl ~= nil then (lvl :: number) + 1 else 1)
				else lvl
			rawTb = rawDebugTraceback(co, msg, effLvl)
		else
			local msg = arg1
			local lvl = arg2
			if msg ~= nil then
				hasMsg = true
				local msgStr = tostring(msg)
				msgLines = 1
				for _ in string.gmatch(msgStr, "\n") do
					msgLines += 1
				end
			end
			local effLvl = (if lvl ~= nil then (lvl :: number) else 1) + 1
			rawTb = rawDebugTraceback(msg, effLvl)
		end

		local kept: { string } = {}
		local idx = 0
		for line in string.gmatch(rawTb .. "\n", "([^\n]*)\n") do
			idx += 1
			if hasMsg and idx <= msgLines then
				table.insert(kept, line)
			elseif line ~= "" and not isHostTbLine(line) then
				table.insert(kept, line)
			end
		end
		if #kept == 0 then
			return ""
		end
		return table.concat(kept, "\n") .. "\n"
	end

	local safeDebug = table.freeze({
		traceback = safeTraceback,
		info = safeInfo,
		profilebegin = function(_label: string) end,
		profileend = function() end,
		setmemorycategory = function(_tag: string) end,
		resetmemorycategory = function() end,
	})

	local function safeGetfenv(target: any?): any
		env.charge(10)
		if target == 0 then
			return base
		end
		if type(target) == "function" then
			local targetFn = target :: (...any) -> ...any
			if isCFunction(targetFn) then
				return base
			end
			local fnEnv = rawGetfenv(targetFn)
			if fnEnv == hostEnv or not allowedEnvs[fnEnv] then
				return base
			end
			return fnEnv
		end
		local level = if target == nil then 1 else tonumber(target)
		if not level or level < 0 or level % 1 ~= 0 then
			error("invalid argument #1 to 'getfenv'", 0)
		end
		-- +1 skips safeGetfenv itself
		local callerFn = rawDebugInfo(level + 1, "f") :: ((...any) -> ...any)?
		if not callerFn or isCFunction(callerFn) then
			return base
		end
		local fnEnv = rawGetfenv(callerFn)
		if fnEnv == hostEnv or not allowedEnvs[fnEnv] then
			return base
		end
		return fnEnv
	end

	local function safeSetfenv(target: any, newEnv: { [any]: any }): any
		env.charge(10)
		if type(newEnv) ~= "table" then
			error("bad argument #2 to 'setfenv' (table expected)", 0)
		end
		if target == 0 then
			error("'setfenv' cannot change environment of sandboxed thread", 0)
		end
		if type(target) == "function" then
			local targetFn = target :: (...any) -> ...any
			if isCFunction(targetFn) then
				error("'setfenv' cannot change environment of given object", 0)
			end
			local fnEnv = rawGetfenv(targetFn)
			if fnEnv == hostEnv or not allowedEnvs[fnEnv] then
				error("'setfenv' cannot change environment of protected function", 0)
			end
			allowedEnvs[newEnv] = true
			return rawSetfenv(targetFn, newEnv)
		end
		local level = if target == nil then 1 else tonumber(target)
		if not level or level < 1 or level % 1 ~= 0 then
			error("invalid argument #1 to 'setfenv'", 0)
		end
		local callerFn = rawDebugInfo(level + 1, "f") :: ((...any) -> ...any)?
		if not callerFn or isCFunction(callerFn) then
			error("'setfenv' cannot change environment of protected frame", 0)
		end
		local fnEnv = rawGetfenv(callerFn)
		if fnEnv == hostEnv or not allowedEnvs[fnEnv] then
			error("'setfenv' cannot change environment of protected frame", 0)
		end
		allowedEnvs[newEnv] = true
		return rawSetfenv(callerFn, newEnv)
	end

	local function safeLoadstring(code: string, name: string?): (((...any) -> ...any)?, string?)
		env.charge(50)
		if type(code) ~= "string" then
			error("invalid argument #1 to 'loadstring' (string expected, got " .. env.typeof_fn(code) .. ")", 0)
		end
		if opts.traceStdlib then
			if #code > 0 and #code <= 4096 then
				logStdlib("loadstring(" .. env.fmtval(code) .. ")")
			elseif #code > 4096 then
				logStdlib("loadstring(" .. env.fmtval(string.sub(code, 1, 256)) .. " --[[+" .. tostring(#code - 256) .. " bytes]])")
			end
		end
		if not rawLoadstring then
			return nil, "loadstring is not available in this Luau runtime"
		end
		local loadFn = rawLoadstring :: (string, string) -> (((...any) -> ...any)?, string?)
		local fn, err = loadFn(code, name or "=Script")
		if fn then
			rawSetfenv(fn, base)
		end
		return fn, err
	end

	local rawMeta: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local newproxyLockedMeta: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local readonlyShadow: { [any]: { [any]: any } } = setmetatable({}, { __mode = "k" }) :: any

	local function safeGetmetatable(obj: any): any
		if type(obj) == "string" then
			return "The metatable is locked"
		end
		if newproxyLockedMeta[obj] ~= nil then
			return newproxyLockedMeta[obj]
		end
		local rm = rawMeta[obj]
		if rm ~= nil then
			if type(rm) == "table" and rm.__metatable ~= nil then
				return rm.__metatable
			end
			return rm
		end
		if readonlyShadow[obj] ~= nil then
			return nil
		end
		return rawGetmetatable(obj)
	end

	local function wrapProtectedMeta(userMt: { [any]: any }): { [any]: any }
		local proxyMt: { [any]: any } = {}
		for mk, mv in userMt do
			if mk ~= "__metatable" then
				proxyMt[mk] = mv
			end
		end
		return proxyMt
	end

	local function safeSetmetatable(tbl: any, mt: any): any
		if type(tbl) ~= "table" then
			error("invalid argument #1 to 'setmetatable' (table expected, got " .. env.typeof_fn(tbl) .. ")", 0)
		end
		if readonlyShadow[tbl] ~= nil then
			error("attempt to modify a readonly table", 0)
		end
		if mt ~= nil and type(mt) ~= "table" then
			error("invalid argument #2 to 'setmetatable' (nil or table expected, got " .. env.typeof_fn(mt) .. ")", 0)
		end
		local curRm = rawMeta[tbl]
		if type(curRm) == "table" and curRm.__metatable ~= nil then
			error("cannot change a protected metatable", 0)
		end
		local curNative = rawGetmetatable(tbl)
		if curNative ~= nil and type(curNative) ~= "table" then
			error("cannot change a protected metatable", 0)
		end
		if type(mt) == "table" and mt.__metatable ~= nil then
			rawMeta[tbl] = mt
			rawSetmetatable(tbl, wrapProtectedMeta(mt))
			return tbl
		end
		rawMeta[tbl] = mt
		return rawSetmetatable(tbl, mt)
	end

	local function safeNewproxy(withMeta: any?): any
		if withMeta == nil or withMeta == false then
			return rawNewproxy(false)
		end
		if type(withMeta) == "userdata" then
			local sourceVmt = rawMeta[withMeta]
			local u = rawNewproxy(true)
			if sourceVmt ~= nil then
				local realMt = rawGetmetatable(u)
				local cloneVmt = table.clone(sourceVmt)
				rawMeta[u] = cloneVmt
				-- Share or copy metamethod setup
				for mk, mv in cloneVmt do
					if mk ~= "__metatable" and mk ~= "__namecall" then
						realMt[mk] = mv
					end
				end
			end
			return u
		end
		if withMeta ~= true then
			error("invalid argument #1 to 'newproxy' (boolean or userdata expected)", 0)
		end
		local u = rawNewproxy(true)
		local realMt = rawGetmetatable(u)
		local shadow: { [any]: any } = {}
		local storedNamecall: any = nil
		local storedIndex: any = nil

		realMt.__index = function(self: any, k: any): any
			if storedIndex ~= nil then
				if type(storedIndex) == "table" then
					local v = storedIndex[k]
					if v ~= nil then
						if type(v) == "function" then
							return function(s: any, ...: any): ...any
								env.setNamecallMethod(tostring(k))
								return (v :: (...any) -> ...any)(s, ...)
							end
						end
						return v
					end
				elseif type(storedIndex) == "function" then
					local res = (storedIndex :: (...any) -> any)(self, k)
					if res ~= nil then
						if type(res) == "function" then
							return function(s: any, ...: any): ...any
								env.setNamecallMethod(tostring(k))
								return (res :: (...any) -> ...any)(s, ...)
							end
						end
						return res
					end
				end
			end
			if storedNamecall ~= nil then
				local mName = tostring(k)
				return function(s: any, ...: any): ...any
					env.setNamecallMethod(mName)
					return (storedNamecall :: (...any) -> ...any)(s, ...)
				end
			end
			error(`attempt to index userdata with '{tostring(k)}'`, 0)
		end

		local vmt: { [any]: any } = {}
		rawSetmetatable(vmt, {
			__index = function(_t: any, k: any): any
				return shadow[k]
			end,
			__newindex = function(_t: any, k: any, v: any)
				shadow[k] = v
				if k == "__namecall" then
					storedNamecall = v
				elseif k == "__index" then
					storedIndex = v
				elseif k == "__metatable" then
					newproxyLockedMeta[u] = v
				else
					realMt[k] = v
				end
			end,
			__iter = function(): (any, any)
				return next, shadow
			end,
		})
		rawMeta[u] = vmt
		return u
	end

	local moduleCache: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local moduleLoaded: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function safeRequire(target: any): any
		env.charge(30)
		env.ev("call", `require({env.fmtval(target)})`)
		if env.isInstance(target) and env.getInstanceClass(target) == "ModuleScript" then
			if moduleLoaded[target] then
				return moduleCache[target]
			end
			local src = env.getInstanceProp(target, "Source")
			if type(src) == "string" and #src > 0 then
				local modFn, err = safeLoadstring(src, "=" .. tostring(env.getInstanceProp(target, "Name") or "ModuleScript"))
				if not modFn then
					error(`ModuleScript compile error: {tostring(err)}`, 0)
				end
				local modEnv: { [string]: any } = { script = target }
				setmetatable(modEnv, { __index = base })
				allowedEnvs[modEnv] = true
				rawSetfenv(modFn, modEnv)
				local res = (modFn :: () -> any)()
				moduleLoaded[target] = true
				moduleCache[target] = res
				return res
			end
			return nil
		end
		if type(target) == "number" then
			return nil
		end
		error("Attempted to call require with invalid argument(s).", 0)
	end

	local taskLib: { [string]: any }
	taskLib = {
		wait = waitFn,
		spawn = function(fnOrThread: any, ...: any): thread
			env.charge(50)
			if type(fnOrThread) == "thread" then
				local co = fnOrThread :: thread
				if not taskCancelled[co] then
					local ok, err = coroutine.resume(co, ...)
					if not ok then
						error(tostring(err), 0)
					end
				end
				return co
			elseif type(fnOrThread) == "function" then
				local co = coroutine.create(fnOrThread)
				local ok, err = coroutine.resume(co, ...)
				if not ok then
					error(tostring(err), 0)
				end
				return co
			else
				error("invalid argument #1 to 'task.spawn' (function or thread expected)", 0)
			end
		end,
		defer = function(fnOrThread: any, ...: any): thread
			env.charge(40)
			local co = if type(fnOrThread) == "thread"
				then fnOrThread :: thread
				elseif type(fnOrThread) == "function" then coroutine.create(fnOrThread)
				else error("invalid argument #1 to 'task.defer' (function or thread expected)", 0)
			local item: TaskItem = {
				fn = fnOrThread,
				args = { ... },
				n = select("#", ...),
				cancelled = false,
				thread = co,
			}
			taskRefByThread[co] = item
			table.insert(deferredQueue, item)
			return co
		end,
		delay = function(sec: number, fnOrThread: any, ...: any): thread
			env.charge(40)
			local co = if type(fnOrThread) == "thread"
				then fnOrThread :: thread
				elseif type(fnOrThread) == "function" then coroutine.create(fnOrThread)
				else error("invalid argument #2 to 'task.delay' (function or thread expected)", 0)
			local dt = math.max(tonumber(sec) or 0, 0)
			local item: TaskItem = {
				fireAt = simTime + dt,
				fn = fnOrThread,
				args = { ... },
				n = select("#", ...),
				cancelled = false,
				thread = co,
			}
			taskRefByThread[co] = item
			table.insert(delayedQueue, item)
			return co
		end,
		cancel = function(co: thread)
			env.charge(15)
			taskCancelled[co] = true
			local item = taskRefByThread[co]
			if item then
				item.cancelled = true
			end
			pcall(coroutine.close, co)
		end,
		synchronize = function() end,
		desynchronize = function() end,
		sync = function() end,
		desync = function() end,
	}

	local function safeIpairs(...: any): ...any
		if select("#", ...) < 1 then
			error("missing argument #1 to 'ipairs' (table expected)", 0)
		end
		local t = ...
		if type(t) ~= "table" then
			error(`invalid argument #1 to 'ipairs' (table expected, got {env.typeof_fn(t)})`, 0)
		end
		local sh = readonlyShadow[t]
		return ipairs(sh or t)
	end
	local function safePairs(...: any): ...any
		if select("#", ...) < 1 then
			error("missing argument #1 to 'pairs' (table expected)", 0)
		end
		local t = ...
		if type(t) ~= "table" then
			error(`invalid argument #1 to 'pairs' (table expected, got {env.typeof_fn(t)})`, 0)
		end
		local sh = readonlyShadow[t]
		return pairs(sh or t)
	end
	local function safeNext(...: any): ...any
		if select("#", ...) < 1 then
			error("missing argument #1 to 'next' (table expected)", 0)
		end
		local t, k = ...
		if type(t) ~= "table" then
			error(`invalid argument #1 to 'next' (table expected, got {env.typeof_fn(t)})`, 0)
		end
		local sh = readonlyShadow[t]
		local res = table.pack(pcall(next, sh or t, k))
		if not res[1] then
			local msg = tostring(res[2])
			error(string.match(msg, "^.-:%d+: (.+)$") or msg, 0)
		end
		return table.unpack(res, 2, res.n)
	end
	local function safeRawget(...: any): any
		local n = select("#", ...)
		if n < 1 then
			error("missing argument #1 to 'rawget' (table expected)", 0)
		elseif n < 2 then
			error("missing argument #2 to 'rawget'", 0)
		end
		local t, k = ...
		if type(t) ~= "table" then
			error(`invalid argument #1 to 'rawget' (table expected, got {env.typeof_fn(t)})`, 0)
		end
		local sh = readonlyShadow[t]
		return rawget(sh or t, k)
	end
	local function safeRawlen(...: any): number
		if select("#", ...) < 1 then
			error("missing argument #1 to 'rawlen' (table or string expected)", 0)
		end
		local t = ...
		if type(t) == "table" then
			local sh = readonlyShadow[t]
			return rawlen(sh or t)
		elseif type(t) == "string" then
			return rawlen(t)
		end
		error(`invalid argument #1 to 'rawlen' (table or string expected, got {env.typeof_fn(t)})`, 0)
	end
	local function safeRawset(...: any): any
		local n = select("#", ...)
		if n < 1 then
			error("missing argument #1 to 'rawset' (table expected)", 0)
		elseif n < 2 then
			error("missing argument #2 to 'rawset'", 0)
		elseif n < 3 then
			error("missing argument #3 to 'rawset'", 0)
		end
		local t, k, v = ...
		if type(t) ~= "table" then
			error(`invalid argument #1 to 'rawset' (table expected, got {env.typeof_fn(t)})`, 0)
		end
		if readonlyShadow[t] ~= nil then
			error("attempt to modify a readonly table", 0)
		end
		if k == nil then
			error("table index is nil", 0)
		end
		return rawset(t, k, v)
	end

	local function safeType(v: any): string
		if env.typeof_fn(v) == "Vector3" then
			return "vector"
		end
		return type(v)
	end

	local rawStringChar: any = string.char
	local rawStringSub: any = string.sub
	local rawTableConcat: any = table.concat
	local rawTableUnpack: any = table.unpack
	local rawTostring: any = tostring
	local rawTonumber: any = tonumber
	local rawSelect: any = select

	local function forwardNative(origFn: any, ...: any): ...any
		local packed: any = table.pack(pcall(origFn, ...))
		if not packed[1] then
			local msg = rawTostring(packed[2])
			local clean = string.match(msg, "^.-:%d+: (.+)$")
			error(clean or msg, 0)
		end
		return rawTableUnpack(packed, 2, packed.n)
	end

	local tracedChar: any = rawStringChar
	local tracedSub: any = rawStringSub
	local tracedConcat: any = rawTableConcat
	local tracedUnpack: any = rawTableUnpack
	local tracedTostring: any = rawTostring
	local tracedTonumber: any = rawTonumber
	local tracedSelect: any = rawSelect
	local stringLib: any = cloneFrozen(string)
	local tableLib: any = cloneFrozen(table)

	if opts.traceStdlib then
		tracedChar = function(...: any): any
			local res = forwardNative(rawStringChar, ...)
			if type(res) == "string" and #res >= 2 and #res <= 512 then
				logStdlib("string.char -> " .. env.fmtval(res))
			end
			return res
		end
		tracedSub = function(...: any): any
			local res = forwardNative(rawStringSub, ...)
			local srcArg = if rawSelect("#", ...) >= 1 then rawSelect(1, ...) else nil
			if type(res) == "string" and #res >= 4 and #res <= 256 and res ~= srcArg then
				logStdlib("string.sub -> " .. env.fmtval(res))
			end
			return res
		end
		tracedConcat = function(...: any): any
			local res = forwardNative(rawTableConcat, ...)
			if type(res) == "string" and #res >= 2 and #res <= 512 then
				logStdlib("table.concat -> " .. env.fmtval(res))
			end
			return res
		end
		tracedUnpack = function(...: any): ...any
			return forwardNative(rawTableUnpack, ...)
		end
		tracedTostring = function(...: any): any
			return forwardNative(rawTostring, ...)
		end
		tracedTonumber = function(...: any): any
			return forwardNative(rawTonumber, ...)
		end
		tracedSelect = function(...: any): ...any
			return forwardNative(rawSelect, ...)
		end
		local sClone = table.clone(string) :: { [string]: any }
		sClone.char = tracedChar
		sClone.sub = tracedSub
		table.freeze(sClone)
		stringLib = sClone

		local tClone = table.clone(table) :: { [string]: any }
		tClone.concat = tracedConcat
		tClone.unpack = tracedUnpack
		table.freeze(tClone)
		tableLib = tClone
	end

	-- Populate strictly whitelisted sandbox globals
	local safeBase: { [string]: any } = {
		assert = assert,
		error = error,
		getfenv = safeGetfenv,
		setfenv = safeSetfenv,
		getmetatable = safeGetmetatable,
		setmetatable = safeSetmetatable,
		ipairs = safeIpairs,
		pairs = safePairs,
		next = safeNext,
		pcall = pcall,
		ypcall = pcall,
		xpcall = xpcall,
		rawequal = rawequal,
		rawget = safeRawget,
		rawlen = safeRawlen,
		rawset = safeRawset,
		select = tracedSelect,
		tonumber = tracedTonumber,
		tostring = tracedTostring,
		type = safeType,
		typeof = env.typeof_fn,
		unpack = tracedUnpack,
		newproxy = safeNewproxy,
		gcinfo = gcinfo,
		collectgarbage = function(opt: string?): any
			env.charge(10)
			if opt == nil or opt == "count" then
				return gcinfo()
			end
			return 0
		end,
		_VERSION = "Luau",
		loadstring = safeLoadstring,
		require = safeRequire,
		bit32 = cloneFrozen(bit32),
		buffer = cloneFrozen(buffer),
		coroutine = cloneFrozen(coroutine),
		math = cloneFrozen(math),
		string = stringLib,
		table = tableLib,
		utf8 = cloneFrozen(utf8),
		vector = env.vector,
		os = safeOs,
		debug = safeDebug,
		-- Roblox environment globals
		game = env.game,
		Game = env.game,
		workspace = env.workspace,
		Workspace = env.workspace,
		script = env.script,
		shared = env.shared,
		Instance = env.Instance,
		Enum = env.Enum,
		Vector3 = env.Vector3,
		Vector2 = env.Vector2,
		Vector3int16 = env.Vector3int16,
		Vector2int16 = env.Vector2int16,
		CFrame = env.CFrame,
		CoordinateFrame = env.CFrame,
		Color3 = env.Color3,
		UDim = env.UDim,
		UDim2 = env.UDim2,
		Ray = env.Ray,
		Rect = env.Rect,
		NumberRange = env.NumberRange,
		NumberSequence = env.NumberSequence,
		NumberSequenceKeypoint = env.NumberSequenceKeypoint,
		ColorSequence = env.ColorSequence,
		ColorSequenceKeypoint = env.ColorSequenceKeypoint,
		BrickColor = env.BrickColor,
		Region3 = env.Region3,
		Region3int16 = env.Region3int16,
		TweenInfo = env.TweenInfo,
		PhysicalProperties = env.PhysicalProperties,
		Axes = env.Axes,
		Faces = env.Faces,
		Random = env.Random,
		RaycastParams = env.RaycastParams,
		OverlapParams = env.OverlapParams,
		PathWaypoint = env.PathWaypoint,
		FloatCurveKey = env.FloatCurveKey,
		RotationCurveKey = env.RotationCurveKey,
		CatalogSearchParams = env.CatalogSearchParams,
		DockWidgetPluginGuiInfo = env.DockWidgetPluginGuiInfo,
		SharedTable = env.SharedTable,
		DateTime = env.DateTime,
		SecurityCapabilities = env.SecurityCapabilities,
		Font = env.Font,
		Content = env.Content,
		Path2DControlPoint = env.Path2DControlPoint,
		print = env.print_fn,
		warn = env.warn_fn,
		tick = currentTick,
		time = currentTime,
		elapsedTime = currentTime,
		ElapsedTime = currentTime,
		settings = env.settings_fn,
		UserSettings = env.UserSettings_fn,
		Version = env.version_fn,
		version = env.version_fn,
		wait = waitFn,
		spawn = taskLib.spawn,
		delay = function(sec: number, fn: any)
			return taskLib.delay(sec, fn)
		end,
		task = taskLib,
	}

	for k, v in safeBase do
		base[k] = v
	end
	env.cFuncNames[safeInfo] = "info"
	env.cFuncNames[safeTraceback] = "traceback"
	env.cFuncNames[safeGetfenv] = "getfenv"
	env.cFuncNames[safeSetfenv] = "setfenv"
	env.cFuncNames[safeGetmetatable] = "getmetatable"
	env.cFuncNames[safeSetmetatable] = "setmetatable"
	env.cFuncNames[safeIpairs] = "ipairs"
	env.cFuncNames[safePairs] = "pairs"
	env.cFuncNames[safeNext] = "next"
	env.cFuncNames[safeRawget] = "rawget"
	env.cFuncNames[safeRawlen] = "rawlen"
	env.cFuncNames[safeRawset] = "rawset"
	env.cFuncNames[safeType] = "type"
	env.cFuncNames[env.typeof_fn] = "typeof"
	env.cFuncNames[safeNewproxy] = "newproxy"
	env.cFuncNames[safeLoadstring] = "loadstring"
	env.cFuncNames[safeRequire] = "require"
	if opts.traceStdlib then
		env.cFuncNames[tracedChar] = "char"
		env.cFuncNames[tracedSub] = "sub"
		env.cFuncNames[tracedConcat] = "concat"
		env.cFuncNames[tracedUnpack] = "unpack"
		env.cFuncNames[tracedTostring] = "tostring"
		env.cFuncNames[tracedTonumber] = "tonumber"
		env.cFuncNames[tracedSelect] = "select"
	end
	env.cFuncNames[waitFn] = "wait"
	env.cFuncNames[taskLib.spawn] = "spawn"
	env.cFuncNames[taskLib.defer] = "defer"
	env.cFuncNames[taskLib.delay] = "delay"
	env.cFuncNames[taskLib.cancel] = "cancel"
	env.cFuncNames[env.game.GetService] = "GetService"
	env.cFuncNames[env.Instance.new] = "new"
	if env.Instance.fromExisting then
		env.cFuncNames[env.Instance.fromExisting] = "fromExisting"
	end
	env.cFuncNames[safeOs.clock] = "clock"
	env.cFuncNames[safeOs.date] = "date"
	env.cFuncNames[safeOs.time] = "time"
	local sharedG: { [any]: any } = {}
	base._G = sharedG

	if opts.executor ~= false then
		local renv: { [string]: any } = table.clone(base)
		renv._G = sharedG
		allowedEnvs[renv] = true
		executor.install({
			env = env,
			base = base,
			renv = renv,
			allowedEnvs = allowedEnvs,
			hostEnv = hostEnv,
			rawDebugInfo = rawDebugInfo,
			rawGetfenv = rawGetfenv,
			rawSetfenv = rawSetfenv,
			rawMeta = rawMeta,
			readonlyShadow = readonlyShadow,
			rawGetmetatable = rawGetmetatable,
			rawSetmetatable = rawSetmetatable,
			safeSetmetatable = safeSetmetatable,
			safeLoadstring = safeLoadstring,
			isHostFunc = isHostFunc,
			executorName = opts.executorName,
		})
	end

	if not rawLoadstring then
		local msg = "loadstring is unavailable in this Luau runtime"
		emit({ type = "load_error", error = msg })
		return {
			ok = false,
			loadError = msg,
			runtimeError = nil,
			events = env.log.events,
			rawPrints = env.log.rawPrints,
			summary = {
				events = 0,
				ops = 0,
				instances = 0,
				classes = {},
				services = {},
				unknown = {},
			},
		}
	end

	local loadFn = rawLoadstring :: (string, string) -> (((...any) -> ...any)?, string?)
	local fn, loadErr = loadFn(opts.source, chunkName)
	if not fn then
		local errStr = tostring(loadErr)
		emit({ type = "load_error", error = errStr })
		return {
			ok = false,
			loadError = errStr,
			runtimeError = nil,
			events = env.log.events,
			rawPrints = env.log.rawPrints,
			summary = {
				events = 0,
				ops = 0,
				instances = 0,
				classes = {},
				services = {},
				unknown = {},
			},
		}
	end

	local targetMain = fn :: () -> ...any
	rawSetfenv(targetMain, base)
	env.beginExecution()

	local function runBody()
		local results = table.pack(targetMain())
		if results.n > 0 then
			local parts = table.create(results.n)
			for i = 1, results.n do
				parts[i] = env.fmtval(results[i])
			end
			env.ev("return", "return " .. table.concat(parts, ", "))
		end
		-- Drain deferred and bounded delayed tasks queued during execution
		drainTasks(nil, 256)
	end
	runBodyFn = runBody

	-- Run inside an isolated coroutine so getfenv() stack walks cannot see host frames
	targetThread = coroutine.create(runBody)
	local ok, runErr = coroutine.resume(targetThread :: thread)
	env.endExecution()

	local runtimeError: string? = if ok then nil else tostring(runErr)

	if runtimeError then
		emit({ type = "runtime_error", error = runtimeError })
	end

	local summary = {
		events = #env.log.events,
		ops = env.log.ops,
		instances = env.log.instancesCreated,
		classes = env.log.classes,
		services = env.log.services,
		unknown = env.log.unknown,
	}

	emit({
		type = "summary",
		events = summary.events,
		ops = summary.ops,
		instances = summary.instances,
		classes = summary.classes,
		services = summary.services,
		unknown = summary.unknown,
		rawPrints = env.log.rawPrints,
	})

	return {
		ok = ok,
		loadError = nil,
		runtimeError = runtimeError,
		events = env.log.events,
		rawPrints = env.log.rawPrints,
		summary = summary,
	}
end

return runTarget
