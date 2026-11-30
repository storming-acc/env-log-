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
	emitProtocol: boolean?,
	marker: string?,
	executor: boolean?,
	executorName: string?,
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
	local chunkName = "=" .. (opts.name or "target")
	local marker = opts.marker or "__ENVLOG__"

	local function emit(payload: { [string]: any })
		if opts.emitProtocol then
			rawPrint(marker .. json.encode(payload))
		end
	end

	local env = sandbox.create({
		budget = budget,
		maxInstances = maxInstances,
		logReads = opts.logReads,
		trackUnknown = opts.trackUnknown,
		onEvent = if opts.emitProtocol
			then function(event: sandbox.LogEvent)
				emit({ type = "event", kind = event.kind, text = event.text })
			end
			else nil,
	})

	local baseEpoch = os.time()
	local startClock = os.clock()
	local simTime = 0

	local function currentTick(): number
		env.charge(5)
		return baseEpoch + (os.clock() - startClock) + simTime
	end

	local function currentTime(): number
		env.charge(5)
		return (os.clock() - startClock) + simTime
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
						if item.fireAt and item.fireAt > simTime then
							simTime = item.fireAt
						end
						env.charge(50)
						local ok, err = coroutine.resume(item.thread, table.unpack(item.args, 1, item.n))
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

	local inFrameStep = false

	local function waitFn(t: number?): (number, number)
		env.charge(200)
		local dt = tonumber(t) or 0.03
		if dt < 0 then
			dt = 0
		end
		local step = math.max(dt, 0.03)
		local targetTime = simTime + step
		drainTasks(targetTime, 256)
		if simTime < targetTime then
			simTime = targetTime
		end
		if not inFrameStep then
			inFrameStep = true
			local okStep, stepErr = pcall(env.stepFrame, step, currentTime())
			inFrameStep = false
			if not okStep then
				error(tostring(stepErr), 0)
			end
		end
		return dt, currentTime()
	end
	env.setWaitHandler(waitFn)

	local base: { [string]: any } = {}
	local allowedEnvs: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	allowedEnvs[base] = true

	local safeOs = table.freeze({
		clock = os.clock,
		date = os.date,
		difftime = os.difftime,
		time = os.time,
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

	local safeInfo: (...any) -> ...any
	safeInfo = function(arg1: any, arg2: any, arg3: any): ...any
		if type(arg1) == "function" then
			local fn = arg1
			local opts = arg2
			local _ = rawDebugInfo(fn, opts)
			if isHostFunc(fn, nil) then
				return maskedInfo(fn, opts, "")
			end
			return rawDebugInfo(fn, opts)
		elseif type(arg1) == "thread" then
			local co = arg1 :: thread
			local lvl = arg2
			local opts = arg3
			if type(lvl) ~= "number" or lvl < 0 or type(opts) ~= "string" then
				return rawDebugInfo(co, lvl, opts)
			end
			local _ = rawDebugInfo(0, opts)
			local isSelf = co == coroutine.running()
			if isSelf and lvl == 0 then
				return maskedInfo(safeInfo, opts, "info")
			end
			local effLvl = if isSelf then lvl + 1 else lvl
			local f, s = rawDebugInfo(co, effLvl, "fs")
			if not f or isBottomHarness(f, s) then
				return
			end
			if isHostFunc(f, s) then
				return maskedInfo(f, opts, "")
			end
			return rawDebugInfo(co, effLvl, opts)
		else
			local lvl = arg1
			local opts = arg2
			if type(lvl) ~= "number" or lvl < 0 or type(opts) ~= "string" then
				return rawDebugInfo(lvl, opts)
			end
			local _ = rawDebugInfo(0, opts)
			if lvl == 0 then
				return maskedInfo(safeInfo, opts, "info")
			end
			local effLvl = lvl + 1
			local f, s = rawDebugInfo(effLvl, "fs")
			if not f or isBottomHarness(f, s) then
				return
			end
			if isHostFunc(f, s) then
				return maskedInfo(f, opts, "")
			end
			return rawDebugInfo(effLvl, opts)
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
		if not rawLoadstring then
			return nil, "loadstring is not available in this Luau runtime"
		end
		local loadFn = rawLoadstring :: (string, string) -> (((...any) -> ...any)?, string?)
		local fn, err = loadFn(code, name or "=loadstring")
		if fn then
			rawSetfenv(fn, base)
		end
		return fn, err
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
		end
		return nil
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
	}

	-- Populate strictly whitelisted sandbox globals
	local safeBase: { [string]: any } = {
		assert = assert,
		error = error,
		getfenv = safeGetfenv,
		setfenv = safeSetfenv,
		getmetatable = getmetatable,
		setmetatable = setmetatable,
		ipairs = ipairs,
		pairs = pairs,
		next = next,
		pcall = pcall,
		ypcall = pcall,
		xpcall = xpcall,
		rawequal = rawequal,
		rawget = rawget,
		rawlen = rawlen,
		rawset = rawset,
		select = select,
		tonumber = tonumber,
		tostring = tostring,
		type = type,
		typeof = env.typeof_fn,
		unpack = table.unpack,
		newproxy = newproxy,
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
		string = cloneFrozen(string),
		table = cloneFrozen(table),
		utf8 = cloneFrozen(utf8),
		vector = cloneFrozen(vector),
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
		print = env.print_fn,
		warn = env.warn_fn,
		tick = currentTick,
		time = currentTime,
		elapsedTime = currentTime,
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
	base._G = base

	if opts.executor ~= false then
		local renv: { [string]: any } = table.clone(base)
		renv._G = renv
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
	local targetThread = coroutine.create(runBody)
	local ok, runErr = coroutine.resume(targetThread)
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
