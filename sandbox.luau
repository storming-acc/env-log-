--!strict
-- sandbox.luau: Roblox Instance, Enum, Signal, Services, and Pseudo-Source Event Logger.

local mockMod = require("./mock")
local DEFAULTS = require("./defaults")
local enumsMod = require("./enums")
local json = require("./json")

local sandbox = {}

export type SandboxOptions = {
	budget: number?,
	maxInstances: number?,
	logReads: boolean?,
	trackUnknown: boolean?,
	onEvent: ((event: LogEvent) -> ())?,
}

export type LogEvent = {
	kind: string,
	text: string,
}

local ENUM_VALUES: { [string]: { [string]: number } } = enumsMod.VALUES
local ENUM_ALIASES: { [string]: { [string]: string } } = enumsMod.ALIASES

local KNOWN_SERVICES: { [string]: boolean } = {
	AnalyticsService = true,
	AssetService = true,
	BadgeService = true,
	CaptureService = true,
	CatalogService = true,
	Chat = true,
	CollectionService = true,
	ContentProvider = true,
	ContextActionService = true,
	CoreGui = true,
	CorePackages = true,
	CrossExperienceService = true,
	DataStoreService = true,
	Debris = true,
	FriendService = true,
	GamepassService = true,
	GroupService = true,
	GuiService = true,
	HapticsService = true,
	HttpService = true,
	InsertService = true,
	JointsService = true,
	Lighting = true,
	LocalizationService = true,
	LogService = true,
	MarketplaceService = true,
	MemStorageService = true,
	MessagingService = true,
	PathfindingService = true,
	PhysicsService = true,
	Players = true,
	PointsService = true,
	PolicyService = true,
	PremiumFeaturesService = true,
	PrivacyPolicyService = true,
	ProximityPromptService = true,
	PurchaseService = true,
	ReflectionService = true,
	ReplicatedFirst = true,
	ReplicatedStorage = true,
	RunService = true,
	ScriptContext = true,
	ScriptService = true,
	Selection = true,
	ServerScriptService = true,
	ServerStorage = true,
	SessionLockingService = true,
	SoundService = true,
	StarterCharacterScripts = true,
	StarterGui = true,
	StarterPack = true,
	StarterPlayer = true,
	StarterPlayerScripts = true,
	Stats = true,
	StudioService = true,
	Teams = true,
	TeleportService = true,
	TestService = true,
	TextChatService = true,
	TextService = true,
	TweenService = true,
	UserInputService = true,
	VRService = true,
	VirtualInputManager = true,
	VirtualUser = true,
	VoiceChatService = true,
	Workspace = true,
}

local UNIVERSAL_SIGNALS: { [string]: boolean } = {
	Changed = true,
	AncestryChanged = true,
	DescendantAdded = true,
	DescendantRemoving = true,
	ChildAdded = true,
	ChildRemoved = true,
	AttributeChanged = true,
	Destroying = true,
}

local CLASS_SIGNALS: { [string]: { [string]: boolean } } = {
	BasePart = { Touched = true, TouchEnded = true },
	Players = { PlayerAdded = true, PlayerRemoving = true },
	Player = { CharacterAdded = true, CharacterRemoving = true, Chatted = true },
	RunService = {
		Heartbeat = true, RenderStepped = true, Stepped = true,
		PreRender = true, PreAnimation = true, PreSimulation = true, PostSimulation = true,
	},
	UserInputService = {
		InputBegan = true, InputEnded = true, InputChanged = true, JumpRequest = true,
	},
	GuiButton = { MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true, Activated = true },
	TextButton = { MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true, Activated = true },
	ImageButton = { MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true, Activated = true },
	TextBox = { FocusLost = true, Focused = true },
	Humanoid = { Died = true, Running = true, Jumping = true, StateChanged = true, HealthChanged = true },
	Sound = { Played = true, Ended = true, Stopped = true, Paused = true, Resumed = true },
	Tween = { Completed = true },
	RemoteEvent = { OnClientEvent = true, OnServerEvent = true },
	UnreliableRemoteEvent = { OnClientEvent = true, OnServerEvent = true },
	BindableEvent = { Event = true },
	ClickDetector = { MouseClick = true, RightMouseClick = true, MouseHoverEnter = true, MouseHoverLeave = true },
	ProximityPrompt = { Triggered = true, PromptShown = true, PromptHidden = true },
	Tool = { Equipped = true, Unequipped = true, Activated = true, Deactivated = true },
}

local function escapeString(s: string): string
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

local function isIdent(s: string): boolean
	return string.match(s, "^[%a_][%w_]*$") ~= nil
end

function sandbox.create(opts: SandboxOptions?)
	local cfg: SandboxOptions = opts or {}
	local budget = cfg.budget or 200_000_000
	local maxInstances = cfg.maxInstances or 200_000
	local logReads = cfg.logReads == true
	local trackUnknown = if cfg.trackUnknown ~= nil then cfg.trackUnknown else true

	local ops = 0
	local instancesCreated = 0
	local setupPhase = true
	local signalDepth = 0
	local internalDepth = 0
	local waitHandler: ((dt: number) -> (number, number))? = nil
	local runServiceObj: any = nil

	local log = {
		events = {} :: { LogEvent },
		rawPrints = {} :: { string },
		services = {} :: { [string]: number },
		classes = {} :: { [string]: number },
		unknown = {} :: { [string]: number },
		ops = 0,
		instancesCreated = 0,
	}

	local function charge(cost: number)
		if setupPhase or internalDepth > 0 then
			return
		end
		ops += cost
		log.ops = ops
		if ops > budget then
			error("instruction budget exceeded", 0)
		end
	end

	local function ev(kind: string, text: string)
		if setupPhase then
			return
		end
		local item: LogEvent = { kind = kind, text = text }
		table.insert(log.events, item)
		if cfg.onEvent then
			cfg.onEvent(item)
		end
	end

	local function recordUnknown(key: string)
		if setupPhase or not trackUnknown then
			return
		end
		log.unknown[key] = (log.unknown[key] or 0) + 1
	end

	local enumLookup: (string, string) -> any
	local M = mockMod.create(charge, function(etype: string, eitem: string): any
		return enumLookup(etype, eitem)
	end)
	local proxyTypes = M.proxyTypes
	local instData: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local signalData: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local connData: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local enumTypeData: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	local enumItemData: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

	local labels: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
	local labelCount: { [string]: number } = {}
	local allInstances: { any } = setmetatable({}, { __mode = "v" }) :: any
	local allInstanceCount = 0

	local function classTag(cls: string): string
		local clean = (string.gsub(cls or "obj", "[^%w_]", "_"))
		return (string.gsub(clean, "^%u", string.lower))
	end

	local function newLabel(obj: any, cls: string): string
		local tag = classTag(cls)
		labelCount[tag] = (labelCount[tag] or 0) + 1
		local nm = if labelCount[tag] == 1 then tag else (tag .. tostring(labelCount[tag]))
		labels[obj] = nm
		return nm
	end

	local fmtval: (v: any, depth: number?, seen: { [any]: boolean }?) -> string

	local function label(v: any): string
		if proxyTypes[v] == "Instance" or labels[v] then
			return labels[v] or tostring(v)
		end
		return fmtval(v, 0, nil)
	end

	local function fmtNumber(n: number): string
		if n ~= n then
			return "0/0"
		elseif n == math.huge then
			return "math.huge"
		elseif n == -math.huge then
			return "-math.huge"
		end
		if n == 0 then
			n = 0
		end
		if n == math.floor(n) and math.abs(n) < 1e15 then
			return string.format("%.0f", n)
		end
		return string.format("%.15g", n)
	end

	fmtval = function(v: any, depth: number?, seen: { [any]: boolean }?): string
		local d = depth or 0
		local t = type(v)
		if v == nil then
			return "nil"
		elseif t == "boolean" then
			return if v then "true" else "false"
		elseif t == "number" then
			return fmtNumber(v)
		elseif t == "string" then
			return escapeString(v)
		elseif t == "function" then
			return "function() end"
		elseif t == "vector" then
			return `Vector3.new({fmtNumber(v.x)}, {fmtNumber(v.y)}, {fmtNumber(v.z)})`
		elseif t == "table" then
			local sMap: { [any]: boolean } = seen or {}
			if sMap[v] then
				return "{...}"
			end
			if d >= 2 then
				return "{...}"
			end
			sMap[v] = true
			local mt = getmetatable(v :: any) :: { [any]: any }?
			if mt and mt.__tostring then
				sMap[v] = nil
				return tostring(v)
			end
			local count = 0
			local maxArr = 0
			local isArr = true
			for k in v do
				count += 1
				if type(k) == "number" and k >= 1 and k % 1 == 0 then
					if k > maxArr then
						maxArr = k
					end
				else
					isArr = false
				end
			end
			if count == 0 then
				sMap[v] = nil
				return "{}"
			end
			local parts: { string } = {}
			if isArr and maxArr == count then
				local limit = math.min(count, 12)
				for i = 1, limit do
					table.insert(parts, fmtval(v[i], d + 1, sMap))
				end
				if count > 12 then
					table.insert(parts, "...")
				end
			else
				local entries: { { sk: string, k: any } } = {}
				for k in v do
					table.insert(entries, { sk = tostring(k), k = k })
				end
				table.sort(entries, function(a: { sk: string, k: any }, b: { sk: string, k: any }): boolean
					return a.sk < b.sk
				end)
				local limit = math.min(#entries, 12)
				for i = 1, limit do
					local entry = entries[i]
					local keyStr = if type(entry.k) == "string" and isIdent(entry.k)
						then entry.k
						else `[{fmtval(entry.k, d + 1, sMap)}]`
					table.insert(parts, `{keyStr} = {fmtval(v[entry.k], d + 1, sMap)}`)
				end
				if #entries > 12 then
					table.insert(parts, "...")
				end
			end
			sMap[v] = nil
			return "\{" .. table.concat(parts, ", ") .. "\}"
		end

		local lbl = labels[v]
		if lbl then
			return lbl
		end
		local ctor = M.formatConstructor(v)
		if ctor then
			return ctor
		end
		local pt = proxyTypes[v]
		if pt == "EnumItem" then
			return tostring(v)
		elseif pt == "Enum" then
			return "Enum." .. tostring(v)
		elseif pt == "Enums" then
			return "Enum"
		end
		local ok, s = pcall(tostring, v)
		return if ok then s else "<?>"
	end

	local function fmtArgs(...: any): string
		local n = select("#", ...)
		if n == 0 then
			return ""
		end
		local parts = table.create(n)
		for i = 1, n do
			parts[i] = fmtval((select(i, ...)))
		end
		return table.concat(parts, ", ")
	end

	-- ========================================================================
	-- Enum system
	-- ========================================================================
	local enumCache: { [string]: { [string]: any } } = {}
	local enumTypeCache: { [string]: any } = {}
	local enumRoot: any

	local enumItemMt: { [string]: any } = {
		__index = function(self: any, k: string): any
			charge(5)
			local d = enumItemData[self]
			if k == "Name" then return d.Name end
			if k == "Value" then return d.Value end
			if k == "EnumType" then return d.EnumType end
			return nil
		end,
		__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end,
		__tostring = function(self: any): string
			local d = enumItemData[self]
			return `Enum.{d.EnumTypeName}.{d.Name}`
		end,
		__metatable = "The metatable is locked",
	}

	local enumTypeMt: { [string]: any }
	local function getEnumItem(etype: string, eitem: string): any
		charge(10)
		local valMap = ENUM_VALUES[etype]
		if not valMap then
			return nil
		end
		local aliasMap = ENUM_ALIASES[etype]
		local canonical = if aliasMap and aliasMap[eitem] then aliasMap[eitem] else eitem
		if valMap[canonical] == nil then
			return nil
		end
		local bucket = enumCache[etype]
		if not bucket then
			bucket = {}
			enumCache[etype] = bucket
		end
		local it = bucket[canonical]
		if not it then
			local u = newproxy(true)
			local mt = getmetatable(u) :: { [string]: any }
			for mk, mv in enumItemMt do
				mt[mk] = mv
			end
			local etObj = enumTypeCache[etype]
			enumItemData[u] = {
				Name = canonical,
				Value = valMap[canonical],
				EnumTypeName = etype,
				EnumType = etObj,
			}
			proxyTypes[u] = "EnumItem"
			bucket[canonical] = u
			it = u
		end
		return it
	end

	local function getEnumType(etype: string): any
		if not ENUM_VALUES[etype] then
			return nil
		end
		local et = enumTypeCache[etype]
		if not et then
			local u = newproxy(true)
			local mt = getmetatable(u) :: { [string]: any }
			for mk, mv in enumTypeMt do
				mt[mk] = mv
			end
			enumTypeData[u] = { Name = etype }
			proxyTypes[u] = "Enum"
			enumTypeCache[etype] = u
			et = u
			-- Pre-populate known items in ENUM_VALUES so GetEnumItems() is complete
			local known = ENUM_VALUES[etype]
			if known then
				for itemName in known do
					getEnumItem(etype, itemName)
				end
			end
		end
		return et
	end

	enumTypeMt = {
		__index = function(self: any, k: string): any
			local etype = enumTypeData[self].Name
			if k == "GetEnumItems" then
				return function(): { any }
					charge(15)
					local bucket = enumCache[etype]
					local res: { any } = {}
					if bucket then
						for _, item in bucket do
							table.insert(res, item)
						end
						table.sort(res, function(a, b)
							local da, db = enumItemData[a], enumItemData[b]
							if da.Value ~= db.Value then
								return da.Value < db.Value
							end
							return da.Name < db.Name
						end)
					end
					return res
				end
			end
			return getEnumItem(etype, tostring(k))
		end,
		__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end,
		__tostring = function(self: any): string
			return enumTypeData[self].Name
		end,
		__metatable = "The metatable is locked",
	}

	local enumRootProxy = newproxy(true)
	do
		local mt = getmetatable(enumRootProxy) :: { [string]: any }
		mt.__index = function(_self: any, k: string): any
			if k == "GetEnums" then
				return function(): { any }
					charge(15)
					for etype in ENUM_VALUES do
						getEnumType(etype)
					end
					local res: { any } = {}
					for _, et in enumTypeCache do
						table.insert(res, et)
					end
					table.sort(res, function(a, b)
						return enumTypeData[a].Name < enumTypeData[b].Name
					end)
					return res
				end
			end
			return getEnumType(tostring(k))
		end
		mt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		mt.__tostring = function(): string
			return "Enums"
		end
		mt.__metatable = "The metatable is locked"
		proxyTypes[enumRootProxy] = "Enums"
		enumRoot = enumRootProxy
	end

	enumLookup = function(etype: string, eitem: string): any
		if not getEnumType(etype) then
			return nil
		end
		return getEnumItem(etype, eitem)
	end

	-- ========================================================================
	-- Signals & Connections
	-- ========================================================================
	local function makeConnection(sig: any, fn: (...any) -> (), once: boolean): any
		local u = newproxy(true)
		local mt = getmetatable(u) :: { [string]: any }
		local cd = {
			Connected = true,
			Enabled = true,
			fn = fn,
			once = once,
			signal = sig,
		}
		local function disconnect()
			if not cd.Connected then
				return
			end
			cd.Connected = false
			local sd = signalData[sig]
			if sd then
				for i, entry in sd.listeners do
					if entry == u then
						table.remove(sd.listeners, i)
						break
					end
				end
			end
		end
		mt.__index = function(_self: any, k: string): any
			if k == "Connected" then
				return cd.Connected
			elseif k == "Disconnect" then
				return function()
					charge(5)
					disconnect()
				end
			end
			return nil
		end
		mt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		mt.__tostring = function(): string
			return "Connection"
		end
		mt.__metatable = "The metatable is locked"
		proxyTypes[u] = "RBXScriptConnection"
		connData[u] = cd
		return u
	end

	local function makeSignal(onWaitFn: (() -> ...any)?): any
		local u = newproxy(true)
		local mt = getmetatable(u) :: { [string]: any }
		local sd = { listeners = {} :: { any } }
		signalData[u] = sd
		proxyTypes[u] = "RBXScriptSignal"

		local function connectImpl(fn: (...any) -> (), once: boolean): any
			charge(15)
			if type(fn) ~= "function" then
				error("Attempt to connect failed: Passed value is not a function", 0)
			end
			local conn = makeConnection(u, fn, once)
			table.insert(sd.listeners, conn)
			return conn
		end

		mt.__index = function(_self: any, k: string): any
			if k == "Connect" or k == "ConnectParallel" then
				return function(_s: any, fn: (...any) -> ()): any
					return connectImpl(fn, false)
				end
			elseif k == "Once" then
				return function(_s: any, fn: (...any) -> ()): any
					return connectImpl(fn, true)
				end
			elseif k == "Wait" then
				return function(): ...any
					charge(15)
					if onWaitFn then
						return onWaitFn()
					end
					return nil
				end
			end
			return nil
		end
		mt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		mt.__tostring = function(): string
			return "Signal"
		end
		mt.__metatable = "The metatable is locked"
		return u
	end

	local function fireSignal(sig: any?, ...: any)
		if not sig then
			return
		end
		local sd = signalData[sig]
		if not sd or #sd.listeners == 0 then
			return
		end
		if signalDepth >= 32 then
			return
		end
		signalDepth += 1
		local snapshot = table.clone(sd.listeners)
		for _, conn in snapshot do
			local cd = connData[conn]
			if cd and cd.Connected and cd.Enabled ~= false then
				if cd.once then
					conn:Disconnect()
				end
				local ok, err = pcall(cd.fn, ...)
				if not ok then
					signalDepth -= 1
					error(err, 0)
				end
			end
		end
		signalDepth -= 1
	end

	local function getOrCreateSignal(d: any, name: string): any
		local sig = d.signals[name]
		if not sig then
			sig = makeSignal()
			d.signals[name] = sig
		end
		return sig
	end

	local function getOrCreatePropSignal(d: any, propName: string): any
		local sig = d.propSignals[propName]
		if not sig then
			sig = makeSignal()
			d.propSignals[propName] = sig
		end
		return sig
	end

	local function getOrCreateAttrSignal(d: any, attrName: string): any
		local sig = d.attrSignals[attrName]
		if not sig then
			sig = makeSignal()
			d.attrSignals[attrName] = sig
		end
		return sig
	end

	-- ========================================================================
	-- Tags store (shared between CollectionService and Instance methods)
	-- ========================================================================
	local taggedInstances: { [string]: { [any]: boolean } } = {}
	local tagAddedSignals: { [string]: any } = {}
	local tagRemovedSignals: { [string]: any } = {}

	local function addTagInternal(inst: any, tag: string)
		local d = instData[inst]
		if not d or d.tags[tag] then
			return
		end
		d.tags[tag] = true
		local bucket = taggedInstances[tag]
		if not bucket then
			bucket = setmetatable({}, { __mode = "k" }) :: any
			taggedInstances[tag] = bucket
		end
		bucket[inst] = true
		fireSignal(tagAddedSignals[tag], inst)
	end

	local function removeTagInternal(inst: any, tag: string)
		local d = instData[inst]
		if not d or not d.tags[tag] then
			return
		end
		d.tags[tag] = nil
		local bucket = taggedInstances[tag]
		if bucket then
			bucket[inst] = nil
		end
		fireSignal(tagRemovedSignals[tag], inst)
	end

	-- ========================================================================
	-- Instance system
	-- ========================================================================
	local newInstance: (className: string, silent: boolean?, customLabel: string?) -> any
	local getService: (name: string) -> any
	local game: any

	local function isAncestorOf(ancestor: any, node: any): boolean
		local cur = instData[node] and instData[node].props.Parent
		local guard = 0
		while cur and guard < 256 do
			if cur == ancestor then
				return true
			end
			cur = instData[cur] and instData[cur].props.Parent
			guard += 1
		end
		return false
	end

	local function collectDescendants(inst: any, out: { any })
		local d = instData[inst]
		if not d then
			return
		end
		for _, child in d.children do
			table.insert(out, child)
			collectDescendants(child, out)
		end
	end

	local function fireAncestryChain(inst: any, affectedChild: any, newParent: any?)
		local d = instData[inst]
		if not d then
			return
		end
		fireSignal(d.signals.AncestryChanged, affectedChild, newParent)
		for _, child in d.children do
			fireAncestryChain(child, affectedChild, newParent)
		end
	end

	local function disconnectAllOnData(d: any)
		for _, sig in d.signals do
			local sd = signalData[sig]
			if sd then
				for _, conn in sd.listeners do
					local cd = connData[conn]
					if cd then cd.Connected = false end
				end
				table.clear(sd.listeners)
			end
		end
		for _, sig in d.propSignals do
			local sd = signalData[sig]
			if sd then
				for _, conn in sd.listeners do
					local cd = connData[conn]
					if cd then cd.Connected = false end
				end
				table.clear(sd.listeners)
			end
		end
		for _, sig in d.attrSignals do
			local sd = signalData[sig]
			if sd then
				for _, conn in sd.listeners do
					local cd = connData[conn]
					if cd then cd.Connected = false end
				end
				table.clear(sd.listeners)
			end
		end
	end

	local function destroyTree(inst: any)
		local d = instData[inst]
		if not d or d.destroyed then
			return
		end
		fireSignal(d.signals.Destroying)
		for i = #d.children, 1, -1 do
			destroyTree(d.children[i])
		end
		local oldParent = d.props.Parent
		if oldParent then
			local pd = instData[oldParent]
			if pd then
				for i, c in pd.children do
					if c == inst then
						table.remove(pd.children, i)
						break
					end
				end
				fireSignal(pd.signals.ChildRemoved, inst)
				local anc = oldParent
				local guard = 0
				while anc and guard < 256 do
					local ad = instData[anc]
					if not ad then break end
					fireSignal(ad.signals.DescendantRemoving, inst)
					anc = ad.props.Parent
					guard += 1
				end
			end
		end
		d.props.Parent = nil
		fireAncestryChain(inst, inst, nil)
		for tag in table.clone(d.tags) do
			removeTagInternal(inst, tag)
		end
		table.clear(d.attributes)
		disconnectAllOnData(d)
		d.destroyed = true
	end

	local function setParentInternal(inst: any, newParent: any?, silentLog: boolean?)
		local d = instData[inst]
		if not d then
			return
		end
		if d.destroyed then
			error(`The Parent property of {tostring(d.props.Name)} is locked, current parent: NULL, new parent {tostring(newParent)}`, 0)
		end
		if newParent ~= nil then
			if proxyTypes[newParent] ~= "Instance" then
				error("invalid argument #3 (Instance expected, got " .. (proxyTypes[newParent] or typeof(newParent)) .. ")", 0)
			end
			if newParent == inst or isAncestorOf(inst, newParent) then
				error(`Attempt to set parent of {tostring(d.props.Name)} to {tostring(newParent)} would result in circular reference`, 0)
			end
		end
		local oldParent = d.props.Parent
		if oldParent == newParent then
			return
		end
		if oldParent then
			local pd = instData[oldParent]
			if pd then
				for i, c in pd.children do
					if c == inst then
						table.remove(pd.children, i)
						break
					end
				end
				fireSignal(pd.signals.ChildRemoved, inst)
				local anc = oldParent
				local guard = 0
				while anc and guard < 256 do
					local ad = instData[anc]
					if not ad then break end
					fireSignal(ad.signals.DescendantRemoving, inst)
					anc = ad.props.Parent
					guard += 1
				end
			end
		end
		d.props.Parent = newParent
		if newParent then
			local npd = instData[newParent]
			table.insert(npd.children, inst)
		end
		if not silentLog then
			ev("set", `{label(inst)}.Parent = {fmtval(newParent)}`)
		end
		if newParent then
			local npd = instData[newParent]
			fireSignal(npd.signals.ChildAdded, inst)
			local anc = newParent
			local guard = 0
			while anc and guard < 256 do
				local ad = instData[anc]
				if not ad then break end
				fireSignal(ad.signals.DescendantAdded, inst)
				anc = ad.props.Parent
				guard += 1
			end
		end
		fireAncestryChain(inst, inst, newParent)
		fireSignal(d.signals.Changed, "Parent")
		fireSignal(d.propSignals.Parent)
	end

	local function cloneRecursive(srcInst: any, isRoot: boolean): any
		local sd = instData[srcInst]
		if not sd or sd.props.Archivable == false then
			return nil
		end
		local c = newInstance(sd.className, true)
		local cd = instData[c]
		for k, v in sd.props do
			if k ~= "Parent" then
				cd.props[k] = v
			end
		end
		cd.props.Parent = nil
		for ak, av in sd.attributes do
			cd.attributes[ak] = av
		end
		for tag in sd.tags do
			addTagInternal(c, tag)
		end
		if isRoot then
			ev("create", `local {labels[c]} = {label(srcInst)}:Clone()`)
		end
		for _, child in sd.children do
			local childClone = cloneRecursive(child, false)
			if childClone then
				setParentInternal(childClone, c, true)
			end
		end
		return c
	end

	local function findChild(inst: any, name: string, recursive: boolean?): any
		local d = instData[inst]
		if not d then
			return nil
		end
		for _, c in d.children do
			if instData[c].props.Name == name then
				return c
			end
		end
		if recursive then
			for _, c in d.children do
				local found = findChild(c, name, true)
				if found then
					return found
				end
			end
		end
		return nil
	end

	local function findChildWhichIsA(inst: any, cls: string, recursive: boolean?): any
		local d = instData[inst]
		if not d then
			return nil
		end
		for _, c in d.children do
			if DEFAULTS.isA(instData[c].className, cls) then
				return c
			end
		end
		if recursive then
			for _, c in d.children do
				local found = findChildWhichIsA(c, cls, true)
				if found then
					return found
				end
			end
		end
		return nil
	end

	local UNIVERSAL: { [string]: any } = {
		Destroy = function(self: any)
			charge(30)
			ev("call", `{label(self)}:Destroy()`)
			destroyTree(self)
		end,
		Clone = function(self: any): any
			charge(40)
			return cloneRecursive(self, true)
		end,
		IsA = function(self: any, cls: string): boolean
			charge(10)
			local d = instData[self]
			return DEFAULTS.isA(d.className, tostring(cls))
		end,
		GetFullName = function(self: any): string
			charge(15)
			local parts: { string } = {}
			local cur: any = self
			local guard = 0
			while cur and guard < 256 do
				local cd = instData[cur]
				if not cd or cur == game then
					break
				end
				table.insert(parts, 1, tostring(cd.props.Name))
				cur = cd.props.Parent
				guard += 1
			end
			if #parts == 0 and self == game then
				return "Game"
			end
			return table.concat(parts, ".")
		end,
		FindFirstChild = function(self: any, name: string, recursive: boolean?): any
			charge(15)
			return findChild(self, tostring(name), recursive)
		end,
		FindFirstChildOfClass = function(self: any, cls: string): any
			charge(15)
			local d = instData[self]
			local target = tostring(cls)
			for _, c in d.children do
				if instData[c].className == target then
					return c
				end
			end
			return nil
		end,
		FindFirstChildWhichIsA = function(self: any, cls: string, recursive: boolean?): any
			charge(15)
			return findChildWhichIsA(self, tostring(cls), recursive)
		end,
		FindFirstAncestor = function(self: any, name: string): any
			charge(15)
			local target = tostring(name)
			local cur = instData[self].props.Parent
			local guard = 0
			while cur and guard < 256 do
				local cd = instData[cur]
				if cd.props.Name == target then
					return cur
				end
				cur = cd.props.Parent
				guard += 1
			end
			return nil
		end,
		FindFirstAncestorOfClass = function(self: any, cls: string): any
			charge(15)
			local target = tostring(cls)
			local cur = instData[self].props.Parent
			local guard = 0
			while cur and guard < 256 do
				local cd = instData[cur]
				if cd.className == target then
					return cur
				end
				cur = cd.props.Parent
				guard += 1
			end
			return nil
		end,
		FindFirstAncestorWhichIsA = function(self: any, cls: string): any
			charge(15)
			local target = tostring(cls)
			local cur = instData[self].props.Parent
			local guard = 0
			while cur and guard < 256 do
				local cd = instData[cur]
				if DEFAULTS.isA(cd.className, target) then
					return cur
				end
				cur = cd.props.Parent
				guard += 1
			end
			return nil
		end,
		WaitForChild = function(self: any, name: string, timeout: number?): any
			charge(20)
			local childName = tostring(name)
			local existing = findChild(self, childName, false)
			if existing then
				return existing
			end
			if timeout ~= nil then
				ev("call", `{label(self)}:WaitForChild({escapeString(childName)}, {fmtNumber(timeout)})`)
				return nil
			end
			local placeholder = newInstance("Instance", true)
			instData[placeholder].props.Name = childName
			if isIdent(childName) then
				local tag = classTag(childName)
				labelCount[tag] = (labelCount[tag] or 0) + 1
				labels[placeholder] = if labelCount[tag] == 1 then tag else (tag .. tostring(labelCount[tag]))
			end
			ev("call", `local {labels[placeholder]} = {label(self)}:WaitForChild({escapeString(childName)})`)
			return placeholder
		end,
		GetChildren = function(self: any): { any }
			charge(15)
			return table.clone(instData[self].children)
		end,
		GetDescendants = function(self: any): { any }
			charge(20)
			local out: { any } = {}
			collectDescendants(self, out)
			return out
		end,
		IsDescendantOf = function(self: any, other: any): boolean
			charge(15)
			if proxyTypes[other] ~= "Instance" then
				return false
			end
			return isAncestorOf(other, self)
		end,
		IsAncestorOf = function(self: any, other: any): boolean
			charge(15)
			if proxyTypes[other] ~= "Instance" then
				return false
			end
			return isAncestorOf(self, other)
		end,
		ClearAllChildren = function(self: any)
			charge(25)
			ev("call", `{label(self)}:ClearAllChildren()`)
			local ch = instData[self].children
			for i = #ch, 1, -1 do
				destroyTree(ch[i])
			end
		end,
		GetPropertyChangedSignal = function(self: any, propName: string): any
			charge(10)
			return getOrCreatePropSignal(instData[self], tostring(propName))
		end,
		SetAttribute = function(self: any, name: string, value: any)
			charge(15)
			local attrName = tostring(name)
			local d = instData[self]
			if d.attributes[attrName] ~= value then
				ev("call", `{label(self)}:SetAttribute({escapeString(attrName)}, {fmtval(value)})`)
			end
			d.attributes[attrName] = value
			fireSignal(d.signals.AttributeChanged, attrName)
			fireSignal(d.attrSignals[attrName])
		end,
		GetAttribute = function(self: any, name: string): any
			charge(10)
			return instData[self].attributes[tostring(name)]
		end,
		GetAttributes = function(self: any): { [string]: any }
			charge(15)
			return table.clone(instData[self].attributes)
		end,
		GetAttributeChangedSignal = function(self: any, name: string): any
			charge(10)
			return getOrCreateAttrSignal(instData[self], tostring(name))
		end,
		AddTag = function(self: any, tag: string)
			charge(15)
			local t = tostring(tag)
			ev("call", `{label(self)}:AddTag({escapeString(t)})`)
			addTagInternal(self, t)
		end,
		RemoveTag = function(self: any, tag: string)
			charge(15)
			local t = tostring(tag)
			ev("call", `{label(self)}:RemoveTag({escapeString(t)})`)
			removeTagInternal(self, t)
		end,
		HasTag = function(self: any, tag: string): boolean
			charge(10)
			return instData[self].tags[tostring(tag)] == true
		end,
		GetTags = function(self: any): { string }
			charge(15)
			local out: { string } = {}
			for tag in instData[self].tags do
				table.insert(out, tag)
			end
			table.sort(out)
			return out
		end,
	}

	-- ========================================================================
	-- Class-specific methods
	-- ========================================================================
	local CLASS_METHODS: { [string]: { [string]: any } } = {
		BasePart = {
			GetPivot = function(self: any): any
				charge(10)
				return instData[self].props.CFrame
			end,
			PivotTo = function(self: any, cf: any)
				charge(15)
				ev("call", `{label(self)}:PivotTo({fmtval(cf)})`)
				local d = instData[self]
				d.props.CFrame = cf
				if M.isType(cf, "CFrame") then
					d.props.Position = cf.Position
				end
			end,
			GetMass = function(): number
				charge(10)
				return 1
			end,
		},
		Model = {
			GetPivot = function(self: any): any
				charge(10)
				local d = instData[self]
				if d.props.PrimaryPart then
					return instData[d.props.PrimaryPart].props.CFrame
				end
				return d.props.WorldPivot or M.CFrame.identity
			end,
			PivotTo = function(self: any, cf: any)
				charge(15)
				ev("call", `{label(self)}:PivotTo({fmtval(cf)})`)
				local d = instData[self]
				d.props.WorldPivot = cf
				if d.props.PrimaryPart and M.isType(cf, "CFrame") then
					local pd = instData[d.props.PrimaryPart]
					pd.props.CFrame = cf
					pd.props.Position = cf.Position
				end
			end,
			SetPrimaryPartCFrame = function(self: any, cf: any)
				charge(15)
				ev("call", `{label(self)}:SetPrimaryPartCFrame({fmtval(cf)})`)
				local d = instData[self]
				if d.props.PrimaryPart and M.isType(cf, "CFrame") then
					local pd = instData[d.props.PrimaryPart]
					pd.props.CFrame = cf
					pd.props.Position = cf.Position
				end
			end,
			GetPrimaryPartCFrame = function(self: any): any
				charge(10)
				local d = instData[self]
				if d.props.PrimaryPart then
					return instData[d.props.PrimaryPart].props.CFrame
				end
				return d.props.WorldPivot or M.CFrame.identity
			end,
			MoveTo = function(self: any, pos: any)
				charge(15)
				ev("call", `{label(self)}:MoveTo({fmtval(pos)})`)
			end,
		},
		Sound = {
			Play = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Play()`)
				local d = instData[self]
				d.props.Playing = true
				d.props.IsPlaying = true
				fireSignal(d.signals.Played)
			end,
			Stop = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Stop()`)
				local d = instData[self]
				d.props.Playing = false
				d.props.IsPlaying = false
				fireSignal(d.signals.Stopped)
			end,
			Pause = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Pause()`)
				local d = instData[self]
				d.props.Playing = false
				d.props.IsPlaying = false
				fireSignal(d.signals.Paused)
			end,
			Resume = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Resume()`)
				local d = instData[self]
				d.props.Playing = true
				d.props.IsPlaying = true
				fireSignal(d.signals.Resumed)
			end,
		},
		Humanoid = {
			MoveTo = function(self: any, pos: any, part: any?)
				charge(15)
				if part ~= nil then
					ev("call", `{label(self)}:MoveTo({fmtval(pos)}, {fmtval(part)})`)
				else
					ev("call", `{label(self)}:MoveTo({fmtval(pos)})`)
				end
			end,
			TakeDamage = function(self: any, amount: number)
				charge(15)
				ev("call", `{label(self)}:TakeDamage({fmtval(amount)})`)
				local d = instData[self]
				local hp = math.max(0, (d.props.Health or 100) - (tonumber(amount) or 0))
				d.props.Health = hp
				fireSignal(d.signals.HealthChanged, hp)
				if hp == 0 then
					fireSignal(d.signals.Died)
				end
			end,
			ChangeState = function(self: any, state: any)
				charge(15)
				ev("call", `{label(self)}:ChangeState({fmtval(state)})`)
			end,
			GetState = function(): any
				charge(10)
				return enumLookup("HumanoidStateType", "Running")
			end,
			LoadAnimation = function(self: any, anim: any): any
				charge(20)
				local track = newInstance("AnimationTrack", true)
				ev("call", `local {labels[track]} = {label(self)}:LoadAnimation({fmtval(anim)})`)
				return track
			end,
		},
		Animator = {
			LoadAnimation = function(self: any, anim: any): any
				charge(20)
				local track = newInstance("AnimationTrack", true)
				ev("call", `local {labels[track]} = {label(self)}:LoadAnimation({fmtval(anim)})`)
				return track
			end,
		},
		AnimationTrack = {
			Play = function(self: any, ...: any)
				charge(15)
				ev("call", `{label(self)}:Play({fmtArgs(...)})`)
			end,
			Stop = function(self: any, ...: any)
				charge(15)
				ev("call", `{label(self)}:Stop({fmtArgs(...)})`)
			end,
			AdjustSpeed = function(self: any, speed: number?)
				charge(10)
				ev("call", `{label(self)}:AdjustSpeed({fmtval(speed or 1)})`)
			end,
		},
		RemoteEvent = {
			FireServer = function(self: any, ...: any)
				charge(20)
				ev("call", `{label(self)}:FireServer({fmtArgs(...)})`)
			end,
			FireClient = function(self: any, ...: any)
				charge(20)
				ev("call", `{label(self)}:FireClient({fmtArgs(...)})`)
			end,
			FireAllClients = function(self: any, ...: any)
				charge(20)
				ev("call", `{label(self)}:FireAllClients({fmtArgs(...)})`)
			end,
		},
		UnreliableRemoteEvent = {
			FireServer = function(self: any, ...: any)
				charge(20)
				ev("call", `{label(self)}:FireServer({fmtArgs(...)})`)
			end,
		},
		RemoteFunction = {
			InvokeServer = function(self: any, ...: any): any
				charge(20)
				ev("call", `{label(self)}:InvokeServer({fmtArgs(...)})`)
				return nil
			end,
		},
		BindableEvent = {
			Fire = function(self: any, ...: any)
				charge(20)
				ev("call", `{label(self)}:Fire({fmtArgs(...)})`)
				fireSignal(instData[self].signals.Event, ...)
			end,
		},
		BindableFunction = {
			Invoke = function(self: any, ...: any): ...any
				charge(20)
				ev("call", `{label(self)}:Invoke({fmtArgs(...)})`)
				local cb: any = instData[self].props.OnInvoke
				if type(cb) == "function" then
					return (cb :: (...any) -> ...any)(...)
				end
				return nil
			end,
		},
		Player = {
			GetMouse = function(self: any): any
				charge(15)
				local d = instData[self]
				if not d.mouse then
					local m = newInstance("Mouse", true)
					instData[m].props.X = 0
					instData[m].props.Y = 0
					instData[m].props.ViewSizeX = 1920
					instData[m].props.ViewSizeY = 1080
					instData[m].props.Hit = M.CFrame.identity
					instData[m].props.Origin = M.CFrame.identity
					instData[m].props.Target = nil
					d.mouse = m
				end
				return d.mouse
			end,
			Kick = function(self: any, msg: string?)
				charge(20)
				ev("call", `{label(self)}:Kick({if msg ~= nil then escapeString(tostring(msg)) else ""})`)
			end,
		},
		Tween = {
			Play = function(self: any)
				charge(20)
				ev("call", `{label(self)}:Play()`)
				local d = instData[self]
				d.props.PlaybackState = enumLookup("PlaybackState", "Playing")
				if d.tweenTarget and d.tweenGoals then
					local td = instData[d.tweenTarget]
					if td and not td.destroyed then
						for k, v in d.tweenGoals do
							td.props[k] = v
							if DEFAULTS.isA(td.className, "BasePart") or td.className == "Attachment" then
								if k == "Position" and M.isType(v, "Vector3") and M.isType(td.props.CFrame, "CFrame") then
									local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = td.props.CFrame:GetComponents()
									td.props.CFrame = M.CFrame.new(v.X, v.Y, v.Z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
								elseif k == "CFrame" and M.isType(v, "CFrame") then
									td.props.Position = v.Position
								elseif k == "Color" and M.isType(v, "Color3") then
									td.props.BrickColor = M.BrickColor.new(v)
								elseif k == "BrickColor" and M.isType(v, "BrickColor") then
									td.props.Color = v.Color
								end
							end
						end
					end
				end
				d.props.PlaybackState = enumLookup("PlaybackState", "Completed")
				fireSignal(d.signals.Completed, d.props.PlaybackState)
			end,
			Pause = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Pause()`)
				instData[self].props.PlaybackState = enumLookup("PlaybackState", "Paused")
			end,
			Cancel = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Cancel()`)
				local d = instData[self]
				d.props.PlaybackState = enumLookup("PlaybackState", "Cancelled")
				fireSignal(d.signals.Completed, d.props.PlaybackState)
			end,
		},
	}

	local function lookupClassMethod(className: string, key: string): any
		local cur: string? = className
		local guard = 0
		while cur and guard < 16 do
			local bucket = CLASS_METHODS[cur]
			if bucket and bucket[key] ~= nil then
				return bucket[key]
			end
			cur = DEFAULTS.getSuperclass(cur)
			guard += 1
		end
		return nil
	end

	local function hasClassSignal(className: string, key: string): boolean
		if UNIVERSAL_SIGNALS[key] then
			return true
		end
		local cur: string? = className
		local guard = 0
		while cur and guard < 16 do
			local bucket = CLASS_SIGNALS[cur]
			if bucket and bucket[key] then
				return true
			end
			cur = DEFAULTS.getSuperclass(cur)
			guard += 1
		end
		return false
	end

	-- ========================================================================
	-- Instance metatable
	-- ========================================================================
	local instMt: { [string]: any } = {
		__index = function(self: any, k: any): any
			charge(20)
			if type(k) ~= "string" then
				return nil
			end
			local d = instData[self]
			local props = d.props
			if k == "Parent" then
				return props.Parent
			end
			if props[k] ~= nil then
				if logReads and not setupPhase then
					ev("get", `{label(self)}.{k}`)
				end
				return props[k]
			end
			if d.methods and d.methods[k] ~= nil then
				return d.methods[k]
			end
			local cm = lookupClassMethod(d.className, k)
			if cm ~= nil then
				return cm
			end
			if UNIVERSAL[k] ~= nil then
				return UNIVERSAL[k]
			end
			if hasClassSignal(d.className, k) then
				return getOrCreateSignal(d, k)
			end
			-- Child by name lookup (e.g., workspace.Baseplate, lp.PlayerGui)
			local child = findChild(self, k, false)
			if child then
				return child
			end
			-- On DataModel (`game`), auto-resolve known services if accessed as property (e.g. game.Players)
			if d.className == "DataModel" and KNOWN_SERVICES[k] then
				return getService(k)
			end
			recordUnknown(`{d.className}.{k}`)
			return nil
		end,

		__newindex = function(self: any, k: any, v: any)
			charge(20)
			if k == "ClassName" then
				error("Unable to assign property ClassName. Property is read only", 0)
			end
			local d = instData[self]
			if k == "Parent" then
				setParentInternal(self, v, false)
				return
			end
			local props = d.props
			local keyStr = tostring(k)

			-- Property syncing for Roblox fidelity
			if DEFAULTS.isA(d.className, "BasePart") or d.className == "Attachment" then
				if keyStr == "Position" and M.isType(v, "Vector3") then
					local curCF = props.CFrame
					if M.isType(curCF, "CFrame") then
						local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = curCF:GetComponents()
						props.CFrame = M.CFrame.new(v.X, v.Y, v.Z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
					end
				elseif keyStr == "CFrame" and M.isType(v, "CFrame") then
					props.Position = v.Position
					local rx, ry, rz = v:ToEulerAnglesYXZ()
					props.Orientation = M.Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz))
					local ex, ey, ez = v:ToEulerAnglesXYZ()
					props.Rotation = M.Vector3.new(math.deg(ex), math.deg(ey), math.deg(ez))
				elseif keyStr == "Color" and M.isType(v, "Color3") then
					props.BrickColor = M.BrickColor.new(v)
				elseif keyStr == "BrickColor" and M.isType(v, "BrickColor") then
					props.Color = v.Color
				end
			elseif d.className == "Lighting" and keyStr == "ClockTime" and type(v) == "number" then
				local hrs = math.floor(v) % 24
				local mins = math.floor((v - math.floor(v)) * 60)
				props.TimeOfDay = string.format("%02d:%02d:00", hrs, mins)
			elseif d.className == "Sound" and keyStr == "Playing" and type(v) == "boolean" then
				props.IsPlaying = v
			end

			if props[k] ~= v then
				ev("set", `{label(self)}.{keyStr} = {fmtval(v)}`)
			end
			props[k] = v

			if DEFAULTS.isA(d.className, "ValueBase") and keyStr == "Value" then
				fireSignal(d.signals.Changed, v)
			else
				fireSignal(d.signals.Changed, keyStr)
			end
			fireSignal(d.propSignals[keyStr])
		end,

		__tostring = function(self: any): string
			return tostring(instData[self].props.Name or "Instance")
		end,
		__metatable = "The metatable is locked",
	}

	newInstance = function(className: string, silent: boolean?, customLabel: string?): any
		if not setupPhase and internalDepth == 0 then
			instancesCreated += 1
			log.instancesCreated = instancesCreated
			if instancesCreated > maxInstances then
				error("instance limit exceeded", 0)
			end
			charge(500)
		end
		log.classes[className] = (log.classes[className] or 0) + 1
		internalDepth += 1
		local props = DEFAULTS.build(className, enumLookup, M)
		internalDepth -= 1
		local u = newproxy(true)
		local mt = getmetatable(u) :: { [string]: any }
		for mk, mv in instMt do
			mt[mk] = mv
		end
		proxyTypes[u] = "Instance"
		instData[u] = {
			className = className,
			props = props,
			children = {},
			signals = {},
			propSignals = {},
			attrSignals = {},
			attributes = {},
			tags = {},
			methods = nil,
			destroyed = false,
		}
		local nm = if customLabel then customLabel else newLabel(u, className)
		if customLabel then
			labels[u] = customLabel
		end
		if not silent then
			ev("create", `local {nm} = Instance.new({escapeString(className)})`)
		end
		allInstanceCount += 1
		allInstances[allInstanceCount] = u
		return u
	end

	local InstanceCtor = {
		new = function(className: string, parent: any?): any
			local cls = tostring(className)
			if not DEFAULTS.isCreatable(cls) then
				error(`Unable to create an Instance of type "{cls}"`, 0)
			end
			local inst = newInstance(cls, false)
			if parent ~= nil then
				inst.Parent = parent
			end
			return inst
		end,
	}

	-- ========================================================================
	-- Services & Roots
	-- ========================================================================
	local serviceCache: { [string]: any } = {}

	local gameObj = newInstance("DataModel", true)
	game = gameObj
	labels[game] = "game"
	instData[game].props.Name = "Game"
	instData[game].methods = {
		IsLoaded = function(): boolean
			charge(5)
			return true
		end,
		GetService = function(_self: any, name: string): any
			local nm = tostring(name)
			if not KNOWN_SERVICES[nm] then
				error(`'{nm}' is not a valid Service name`, 0)
			end
			return getService(nm)
		end,
		FindService = function(_self: any, name: string): any
			local nm = tostring(name)
			if serviceCache[nm] then
				return serviceCache[nm]
			end
			if KNOWN_SERVICES[nm] then
				return getService(nm)
			end
			return nil
		end,
		HttpGet = function(_self: any, url: string): string
			charge(50)
			ev("httpget", `game:HttpGet({escapeString(tostring(url))})`)
			return ""
		end,
		HttpPost = function(_self: any, url: string, data: any): string
			charge(50)
			ev("httppost", `game:HttpPost({escapeString(tostring(url))}, {fmtval(data)})`)
			return ""
		end,
		GetObjects = function(_self: any, url: string): { any }
			charge(50)
			ev("call", `game:GetObjects({escapeString(tostring(url))})`)
			return {}
		end,
		BindToClose = function(_self: any, fn: () -> ())
			charge(15)
			ev("call", "game:BindToClose(function() end)")
		end,
	}

	local workspaceObj = newInstance("Workspace", true)
	labels[workspaceObj] = "workspace"
	instData[workspaceObj].props.Name = "Workspace"
	setParentInternal(workspaceObj, game, true)
	local camObj = newInstance("Camera", true)
	instData[camObj].props.Name = "Camera"
	setParentInternal(camObj, workspaceObj, true)
	instData[workspaceObj].props.CurrentCamera = camObj
	instData[workspaceObj].methods = {
		Raycast = function(_self: any, origin: any, dir: any, params: any?): any
			charge(25)
			if params ~= nil then
				ev("call", `workspace:Raycast({fmtval(origin)}, {fmtval(dir)}, {fmtval(params)})`)
			else
				ev("call", `workspace:Raycast({fmtval(origin)}, {fmtval(dir)})`)
			end
			return nil
		end,
		GetPartBoundsInBox = function(_self: any, cf: any, size: any): { any }
			charge(25)
			ev("call", `workspace:GetPartBoundsInBox({fmtval(cf)}, {fmtval(size)})`)
			return {}
		end,
		GetPartBoundsInRadius = function(_self: any, pos: any, radius: number): { any }
			charge(25)
			ev("call", `workspace:GetPartBoundsInRadius({fmtval(pos)}, {fmtval(radius)})`)
			return {}
		end,
		GetPartsInPart = function(_self: any, part: any): { any }
			charge(25)
			ev("call", `workspace:GetPartsInPart({fmtval(part)})`)
			return {}
		end,
		FindPartOnRay = function(_self: any, ray: any): any
			charge(25)
			ev("call", `workspace:FindPartOnRay({fmtval(ray)})`)
			return nil
		end,
	}
	serviceCache["Workspace"] = workspaceObj

	getService = function(name: string): any
		charge(25)
		log.services[name] = (log.services[name] or 0) + 1
		local existing = serviceCache[name]
		if existing then
			return existing
		end
		internalDepth += 1
		local s = newInstance(name, true)
		labels[s] = classTag(name)
		ev("getservice", `local {labels[s]} = game:GetService({escapeString(name)})`)
		setParentInternal(s, game, true)
		local sd = instData[s]

		if name == "Players" then
			local lp = newInstance("Player", true, "localPlayer")
			local lpd = instData[lp]
			lpd.props.Name = "LocalPlayer"
			lpd.props.DisplayName = "LocalPlayer"
			lpd.props.UserId = 1
			setParentInternal(lp, s, true)
			local pg = newInstance("PlayerGui", true, "localPlayer.PlayerGui")
			instData[pg].props.Name = "PlayerGui"
			setParentInternal(pg, lp, true)
			local bp = newInstance("Backpack", true, "localPlayer.Backpack")
			instData[bp].props.Name = "Backpack"
			setParentInternal(bp, lp, true)
			local ps = newInstance("PlayerScripts", true, "localPlayer.PlayerScripts")
			instData[ps].props.Name = "PlayerScripts"
			setParentInternal(ps, lp, true)
			local char = newInstance("Model", true, "localPlayer.Character")
			local charD = instData[char]
			charD.props.Name = "LocalPlayer"
			local hrp = newInstance("Part", true, "localPlayer.Character.HumanoidRootPart")
			instData[hrp].props.Name = "HumanoidRootPart"
			setParentInternal(hrp, char, true)
			local head = newInstance("Part", true, "localPlayer.Character.Head")
			instData[head].props.Name = "Head"
			instData[head].props.Size = M.Vector3.new(2, 1, 1)
			instData[head].props.Position = M.Vector3.new(0, 1.5, 0)
			instData[head].props.CFrame = M.CFrame.new(0, 1.5, 0)
			setParentInternal(head, char, true)
			local hum = newInstance("Humanoid", true, "localPlayer.Character.Humanoid")
			instData[hum].props.Name = "Humanoid"
			setParentInternal(hum, char, true)
			charD.props.PrimaryPart = hrp
			setParentInternal(char, workspaceObj, true)
			lpd.props.Character = char
			sd.props.LocalPlayer = lp
			sd.methods = {
				GetPlayers = function(): { any }
					charge(15)
					local out: { any } = {}
					for _, c in sd.children do
						if instData[c].className == "Player" then
							table.insert(out, c)
						end
					end
					return out
				end,
				GetPlayerByUserId = function(_self: any, uid: number): any
					charge(15)
					for _, c in sd.children do
						local cd = instData[c]
						if cd.className == "Player" and cd.props.UserId == uid then
							return c
						end
					end
					return nil
				end,
				GetPlayerFromCharacter = function(_self: any, char: any): any
					charge(15)
					if char == nil then
						return nil
					end
					for _, c in sd.children do
						local cd = instData[c]
						if cd.className == "Player" and cd.props.Character == char then
							return c
						end
					end
					return nil
				end,
			}
		elseif name == "Lighting" then
			sd.props.TimeOfDay = "14:00:00"
			sd.props.ClockTime = 14
			sd.props.Brightness = 2
			sd.props.Ambient = M.Color3.fromRGB(127, 127, 127)
			sd.props.OutdoorAmbient = M.Color3.fromRGB(127, 127, 127)
			sd.props.FogEnd = 100000
			sd.props.FogStart = 0
			sd.props.GlobalShadows = true
			sd.methods = {
				GetMinutesAfterMidnight = function(): number
					charge(10)
					return (sd.props.ClockTime or 14) * 60
				end,
				SetMinutesAfterMidnight = function(_self: any, mins: number)
					charge(10)
					local ct = ((tonumber(mins) or 0) / 60) % 24
					sd.props.ClockTime = ct
					local hrs = math.floor(ct)
					local m = math.floor((ct - hrs) * 60)
					sd.props.TimeOfDay = string.format("%02d:%02d:00", hrs, m)
				end,
			}
		elseif name == "RunService" then
			runServiceObj = s
			local function dtWaitCb(): ...any
				if waitHandler then
					local actualDt, _elapsed = waitHandler(1 / 60)
					return actualDt
				end
				return 1 / 60
			end
			local function steppedWaitCb(): ...any
				if waitHandler then
					local actualDt, elapsed = waitHandler(1 / 60)
					return elapsed, actualDt
				end
				return 1 / 60, 1 / 60
			end
			for _, sigName in { "Heartbeat", "RenderStepped", "PreRender", "PreAnimation", "PreSimulation", "PostSimulation" } do
				sd.signals[sigName] = makeSignal(dtWaitCb)
			end
			sd.signals["Stepped"] = makeSignal(steppedWaitCb)
			-- Built-in CoreScript listeners so RunService frame signals behave like a live Roblox client
			for _, sigName in { "Heartbeat", "RenderStepped", "Stepped" } do
				local sig = sd.signals[sigName]
				if sig then
					sig:Connect(function() end)
				end
			end
			sd.methods = {
				IsClient = function(): boolean return true end,
				IsServer = function(): boolean return false end,
				IsStudio = function(): boolean return false end,
				IsRunMode = function(): boolean return true end,
				IsRunning = function(): boolean return true end,
				BindToRenderStep = function(_self: any, stepName: string, prio: number, _fn: any)
					charge(15)
					ev("call", `{labels[s]}:BindToRenderStep({escapeString(tostring(stepName))}, {fmtNumber(tonumber(prio) or 0)}, function() end)`)
				end,
				UnbindFromRenderStep = function(_self: any, stepName: string)
					charge(15)
					ev("call", `{labels[s]}:UnbindFromRenderStep({escapeString(tostring(stepName))})`)
				end,
			}
		elseif name == "HttpService" then
			sd.methods = {
				GenerateGUID = function(_self: any, wrap: boolean?): string
					charge(15)
					local hex = "0123456789abcdef"
					local function seg(len: number): string
						local t = table.create(len)
						for i = 1, len do
							local idx = math.random(1, 16)
							t[i] = string.sub(hex, idx, idx)
						end
						return table.concat(t)
					end
					local yIdx = math.random(1, 4)
					local yChar = string.sub("89ab", yIdx, yIdx)
					local g = `{seg(8)}-{seg(4)}-4{seg(3)}-{yChar}{seg(3)}-{seg(12)}`
					if wrap == false then
						return g
					end
					return `\{{g}\}`
				end,
				JSONEncode = function(_self: any, val: any): string
					charge(30)
					return json.encode(val)
				end,
				JSONDecode = function(_self: any, str: string): any
					charge(30)
					return json.decode(str)
				end,
				UrlEncode = function(_self: any, str: string): string
					charge(15)
					return (string.gsub(tostring(str), "([^%w%-_.~])", function(c: string): string
						return string.format("%%%02X", string.byte(c))
					end))
				end,
				GetAsync = function(_self: any, url: string): string
					charge(50)
					ev("httpget", `{labels[s]}:GetAsync({escapeString(tostring(url))})`)
					return ""
				end,
				PostAsync = function(_self: any, url: string, data: any): string
					charge(50)
					ev("httppost", `{labels[s]}:PostAsync({escapeString(tostring(url))}, {fmtval(data)})`)
					return ""
				end,
				RequestAsync = function(_self: any, reqOpts: any): { [string]: any }
					charge(50)
					ev("call", `{labels[s]}:RequestAsync({fmtval(reqOpts)})`)
					return {
						Success = true,
						StatusCode = 200,
						StatusMessage = "OK",
						Headers = {},
						Body = "",
					}
				end,
			}
		elseif name == "TweenService" then
			sd.methods = {
				Create = function(_self: any, target: any, tweenInfo: any, goalTable: { [string]: any }): any
					charge(30)
					local tw = newInstance("Tween", true)
					local twd = instData[tw]
					twd.props.Instance = target
					twd.props.TweenInfo = tweenInfo
					twd.props.PlaybackState = enumLookup("PlaybackState", "Begin")
					twd.tweenTarget = target
					twd.tweenGoals = goalTable
					ev("create", `local {labels[tw]} = {labels[s]}:Create({fmtval(target)}, {fmtval(tweenInfo)}, {fmtval(goalTable)})`)
					return tw
				end,
				GetValue = function(_self: any, alpha: number, _style: any?, _dir: any?): number
					charge(10)
					return alpha
				end,
			}
		elseif name == "CollectionService" then
			sd.methods = {
				AddTag = function(_self: any, inst: any, tag: string)
					charge(15)
					local t = tostring(tag)
					ev("call", `{labels[s]}:AddTag({fmtval(inst)}, {escapeString(t)})`)
					addTagInternal(inst, t)
				end,
				RemoveTag = function(_self: any, inst: any, tag: string)
					charge(15)
					local t = tostring(tag)
					ev("call", `{labels[s]}:RemoveTag({fmtval(inst)}, {escapeString(t)})`)
					removeTagInternal(inst, t)
				end,
				HasTag = function(_self: any, inst: any, tag: string): boolean
					charge(10)
					local d = instData[inst]
					return d ~= nil and d.tags[tostring(tag)] == true
				end,
				GetTags = function(_self: any, inst: any): { string }
					charge(15)
					local d = instData[inst]
					if not d then return {} end
					local out: { string } = {}
					for t in d.tags do
						table.insert(out, t)
					end
					table.sort(out)
					return out
				end,
				GetTagged = function(_self: any, tag: string): { any }
					charge(20)
					local bucket = taggedInstances[tostring(tag)]
					local out: { any } = {}
					if bucket then
						for inst in bucket do
							table.insert(out, inst)
						end
					end
					return out
				end,
				GetInstanceAddedSignal = function(_self: any, tag: string): any
					charge(10)
					local t = tostring(tag)
					if not tagAddedSignals[t] then
						tagAddedSignals[t] = makeSignal()
					end
					return tagAddedSignals[t]
				end,
				GetInstanceRemovedSignal = function(_self: any, tag: string): any
					charge(10)
					local t = tostring(tag)
					if not tagRemovedSignals[t] then
						tagRemovedSignals[t] = makeSignal()
					end
					return tagRemovedSignals[t]
				end,
			}
		elseif name == "Debris" then
			sd.methods = {
				AddItem = function(_self: any, item: any, lifetime: number?)
					charge(15)
					if lifetime ~= nil then
						ev("call", `{labels[s]}:AddItem({fmtval(item)}, {fmtNumber(tonumber(lifetime) or 0)})`)
					else
						ev("call", `{labels[s]}:AddItem({fmtval(item)})`)
					end
				end,
			}
		elseif name == "UserInputService" then
			sd.props.TouchEnabled = false
			sd.props.KeyboardEnabled = true
			sd.props.MouseEnabled = true
			sd.props.GamepadEnabled = false
			sd.props.MouseBehavior = enumLookup("MouseBehavior", "Default")
			sd.props.MouseIconEnabled = true
			sd.methods = {
				IsKeyDown = function(): boolean
					charge(10)
					return false
				end,
				IsMouseButtonPressed = function(): boolean
					charge(10)
					return false
				end,
				GetMouseLocation = function(): any
					charge(10)
					return M.Vector2.zero
				end,
				GetKeysPressed = function(): { any }
					charge(10)
					return {}
				end,
				GetFocusedTextBox = function(): any
					charge(10)
					return nil
				end,
			}
		elseif name == "ContextActionService" then
			sd.methods = {
				BindAction = function(_self: any, actionName: string, _fn: any, createTouch: boolean?, ...: any)
					charge(20)
					ev("call", `{labels[s]}:BindAction({escapeString(tostring(actionName))}, function() end, {tostring(createTouch == true)}{if select("#", ...) > 0 then ", " .. fmtArgs(...) else ""})`)
				end,
				BindActionAtPriority = function(_self: any, actionName: string, _fn: any, createTouch: boolean?, prio: number, ...: any)
					charge(20)
					ev("call", `{labels[s]}:BindActionAtPriority({escapeString(tostring(actionName))}, function() end, {tostring(createTouch == true)}, {fmtNumber(tonumber(prio) or 0)}{if select("#", ...) > 0 then ", " .. fmtArgs(...) else ""})`)
				end,
				UnbindAction = function(_self: any, actionName: string)
					charge(15)
					ev("call", `{labels[s]}:UnbindAction({escapeString(tostring(actionName))})`)
				end,
			}
		elseif name == "ReflectionService" then
			sd.methods = {
				GetClasses = function(): { any } return {} end,
				GetPropertiesOfClass = function(): { any } return {} end,
				GetMethodsOfClass = function(): { any } return {} end,
				GetEventsOfClass = function(): { any } return {} end,
				GetClass = function(): any return nil end,
			}
		elseif name == "StarterGui" then
			local coreGuiState: { [string]: boolean } = {}
			sd.methods = {
				SetCore = function(_self: any, coreName: string, val: any)
					charge(15)
					ev("call", `{labels[s]}:SetCore({escapeString(tostring(coreName))}, {fmtval(val)})`)
				end,
				SetCoreGuiEnabled = function(_self: any, coreType: any, enabled: boolean)
					charge(15)
					coreGuiState[tostring(coreType)] = enabled == true
					ev("call", `{labels[s]}:SetCoreGuiEnabled({fmtval(coreType)}, {tostring(enabled == true)})`)
				end,
				GetCoreGuiEnabled = function(_self: any, coreType: any): boolean
					charge(10)
					local v = coreGuiState[tostring(coreType)]
					return if v == nil then true else v
				end,
			}
		elseif name == "SoundService" then
			sd.methods = {
				PlayLocalSound = function(_self: any, sound: any)
					charge(15)
					ev("call", `{labels[s]}:PlayLocalSound({fmtval(sound)})`)
				end,
			}
		elseif name == "TeleportService" then
			sd.methods = {
				Teleport = function(_self: any, placeId: any, ...: any)
					charge(20)
					if select("#", ...) > 0 then
						ev("call", `{labels[s]}:Teleport({fmtval(placeId)}, {fmtArgs(...)})`)
					else
						ev("call", `{labels[s]}:Teleport({fmtval(placeId)})`)
					end
				end,
				TeleportToPlaceInstance = function(_self: any, placeId: any, instanceId: any, ...: any)
					charge(20)
					if select("#", ...) > 0 then
						ev("call", `{labels[s]}:TeleportToPlaceInstance({fmtval(placeId)}, {fmtval(instanceId)}, {fmtArgs(...)})`)
					else
						ev("call", `{labels[s]}:TeleportToPlaceInstance({fmtval(placeId)}, {fmtval(instanceId)})`)
					end
				end,
			}
		elseif name == "MarketplaceService" then
			sd.methods = {
				UserOwnsGamePassAsync = function(_self: any, userId: any, gamePassId: any): boolean
					charge(20)
					ev("call", `{labels[s]}:UserOwnsGamePassAsync({fmtval(userId)}, {fmtval(gamePassId)})`)
					return false
				end,
				GetProductInfo = function(_self: any, assetId: any, ...: any): { [string]: any }
					charge(20)
					if select("#", ...) > 0 then
						ev("call", `{labels[s]}:GetProductInfo({fmtval(assetId)}, {fmtArgs(...)})`)
					else
						ev("call", `{labels[s]}:GetProductInfo({fmtval(assetId)})`)
					end
					return {
						Name = "Asset",
						Description = "",
						AssetId = tonumber(assetId) or 0,
						ProductId = 0,
						PriceInRobux = 0,
						IsForSale = false,
					}
				end,
				PromptGamePassPurchase = function(_self: any, player: any, gamePassId: any)
					charge(15)
					ev("call", `{labels[s]}:PromptGamePassPurchase({fmtval(player)}, {fmtval(gamePassId)})`)
				end,
				PromptProductPurchase = function(_self: any, player: any, productId: any)
					charge(15)
					ev("call", `{labels[s]}:PromptProductPurchase({fmtval(player)}, {fmtval(productId)})`)
				end,
			}
		end

		internalDepth -= 1
		serviceCache[name] = s
		return s
	end

	local scriptObj = newInstance("LocalScript", true)
	labels[scriptObj] = "script"
	instData[scriptObj].props.Name = "Script"

	local function makeSecurityCaps(): any
		local sub = newproxy(true)
		local subMt = getmetatable(sub) :: { [string]: any }
		subMt.__index = function(_self: any, k: string): any
			if k == "Contains" then
				return function(): boolean return false end
			end
			return false
		end
		subMt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		subMt.__tostring = function(): string
			return "SecurityCapabilities"
		end
		subMt.__metatable = "The metatable is locked"
		proxyTypes[sub] = "SecurityCapabilities"
		return sub
	end

	local SecurityCapabilities = newproxy(true)
	do
		local scMt = getmetatable(SecurityCapabilities) :: { [string]: any }
		scMt.__index = function(_self: any, k: string): any
			if k == "new" or k == "fromCurrent" or k == "FromCurrent" then
				return function(): any
					return makeSecurityCaps()
				end
			end
			return false
		end
		scMt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		scMt.__tostring = function(): string
			return "SecurityCapabilities"
		end
		scMt.__metatable = "The metatable is locked"
	end

	local function tostr(v: any): string
		local ok, s = pcall(fmtval, v)
		if ok then
			return s
		end
		local ok2, plain = pcall(tostring, v)
		return if ok2 then plain else "<?>"
	end

	local function rawStr(v: any): string
		local ok, s = pcall(tostring, v)
		return if ok then s else "<?>"
	end

	local function capturedPrint(...: any)
		charge(25)
		local n = select("#", ...)
		local parts = table.create(n)
		local rawParts = table.create(n)
		for i = 1, n do
			local arg = select(i, ...)
			parts[i] = tostr(arg)
			rawParts[i] = rawStr(arg)
		end
		table.insert(log.rawPrints, table.concat(rawParts, "\t"))
		ev("print", `print({table.concat(parts, ", ")})`)
	end

	local function capturedWarn(...: any)
		charge(25)
		local n = select("#", ...)
		local parts = table.create(n)
		local rawParts = table.create(n)
		for i = 1, n do
			local arg = select(i, ...)
			parts[i] = tostr(arg)
			rawParts[i] = rawStr(arg)
		end
		table.insert(log.rawPrints, table.concat(rawParts, "\t"))
		ev("warn", `warn({table.concat(parts, ", ")})`)
	end

	local function customTypeof(v: any): string
		local pt = proxyTypes[v]
		if pt then
			return pt
		end
		return typeof(v)
	end

	local function beginExecution()
		setupPhase = false
	end

	local function endExecution()
	end

	local function setWaitHandler(fn: ((dt: number) -> (number, number))?)
		waitHandler = fn
	end

	local function stepFrame(dt: number, elapsed: number)
		if not runServiceObj then
			return
		end
		local rsd = instData[runServiceObj]
		if not rsd then
			return
		end
		local sigs = rsd.signals
		fireSignal(sigs.PreRender, dt)
		fireSignal(sigs.RenderStepped, dt)
		fireSignal(sigs.Stepped, elapsed, dt)
		fireSignal(sigs.PreAnimation, dt)
		fireSignal(sigs.PreSimulation, dt)
		fireSignal(sigs.Heartbeat, dt)
		fireSignal(sigs.PostSimulation, dt)
	end

	return {
		SecurityCapabilities = SecurityCapabilities,
		game = game,
		workspace = workspaceObj,
		script = scriptObj,
		shared = {},
		Instance = InstanceCtor,
		Enum = enumRoot,
		Vector3 = M.Vector3,
		Vector2 = M.Vector2,
		Vector3int16 = M.Vector3int16,
		Vector2int16 = M.Vector2int16,
		CFrame = M.CFrame,
		Color3 = M.Color3,
		UDim = M.UDim,
		UDim2 = M.UDim2,
		Ray = M.Ray,
		Rect = M.Rect,
		NumberRange = M.NumberRange,
		NumberSequence = M.NumberSequence,
		NumberSequenceKeypoint = M.NumberSequenceKeypoint,
		ColorSequence = M.ColorSequence,
		ColorSequenceKeypoint = M.ColorSequenceKeypoint,
		BrickColor = M.BrickColor,
		Region3 = M.Region3,
		Region3int16 = M.Region3int16,
		TweenInfo = M.TweenInfo,
		PhysicalProperties = M.PhysicalProperties,
		Axes = M.Axes,
		Faces = M.Faces,
		Random = M.Random,
		RaycastParams = M.RaycastParams,
		OverlapParams = M.OverlapParams,
		PathWaypoint = M.PathWaypoint,
		FloatCurveKey = M.FloatCurveKey,
		RotationCurveKey = M.RotationCurveKey,
		CatalogSearchParams = M.CatalogSearchParams,
		DockWidgetPluginGuiInfo = M.DockWidgetPluginGuiInfo,
		SharedTable = M.SharedTable,
		DateTime = M.DateTime,
		print_fn = capturedPrint,
		warn_fn = capturedWarn,
		typeof_fn = customTypeof,
		ev = ev,
		fmtval = fmtval,
		label = label,
		charge = charge,
		beginExecution = beginExecution,
		endExecution = endExecution,
		setWaitHandler = setWaitHandler,
		stepFrame = stepFrame,
		isInstance = function(v: any): boolean return proxyTypes[v] == "Instance" end,
		isSandboxProxy = function(v: any): boolean return proxyTypes[v] ~= nil end,
		getInstanceProp = function(v: any, k: string): any
			local d = instData[v]
			return if d then d.props[k] else nil
		end,
		getInstanceClass = function(v: any): string?
			local d = instData[v]
			return if d then d.className else nil
		end,
		cloneRef = function(inst: any): any
			local d = instData[inst]
			if not d then
				error("invalid argument #1 to 'cloneref' (Instance expected)", 0)
			end
			local u = newproxy(true)
			local mt = getmetatable(u) :: { [string]: any }
			for mk, mv in instMt do
				mt[mk] = mv
			end
			proxyTypes[u] = "Instance"
			instData[u] = d
			labels[u] = labels[inst]
			return u
		end,
		isSameInstance = function(a: any, b: any): boolean
			local da = instData[a]
			return da ~= nil and da == instData[b]
		end,
		getAllInstances = function(): { any }
			local out: { any } = {}
			for _, inst in allInstances do
				if inst ~= nil and instData[inst] then
					table.insert(out, inst)
				end
			end
			return out
		end,
		getSignalConnections = function(sig: any): { any }
			local sd = signalData[sig]
			if not sd then
				return {}
			end
			local out: { any } = {}
			for _, conn in table.clone(sd.listeners) do
				local cd = connData[conn]
				if cd and cd.Connected then
					local wrapper: { [string]: any }
					wrapper = {
						Enabled = cd.Enabled ~= false,
						ForeignState = false,
						LuaConnection = true,
						Function = cd.fn,
						Thread = nil,
						Fire = function(_self: any, ...: any)
							cd.fn(...)
						end,
						Defer = function(_self: any, ...: any)
							cd.fn(...)
						end,
						Disconnect = function(_self: any)
							wrapper.Enabled = false
							conn:Disconnect()
						end,
						Disable = function(_self: any)
							cd.Enabled = false
							wrapper.Enabled = false
						end,
						Enable = function(_self: any)
							cd.Enabled = true
							wrapper.Enabled = true
						end,
					}
					table.insert(out, wrapper)
				end
			end
			return out
		end,
		fireSignal = fireSignal,
		getSignal = function(inst: any, sigName: string): any
			local d = instData[inst]
			if not d then
				return nil
			end
			return d.signals[sigName]
		end,
		getServiceInternal = function(name: string): any
			internalDepth += 1
			local wasSetup = setupPhase
			setupPhase = true
			local svc = getService(name)
			setupPhase = wasSetup
			internalDepth -= 1
			return svc
		end,
		newInstanceInternal = function(cls: string, customLabel: string?): any
			internalDepth += 1
			local wasSetup = setupPhase
			setupPhase = true
			local obj = newInstance(cls, true, customLabel)
			setupPhase = wasSetup
			internalDepth -= 1
			return obj
		end,
		setGameMethod = function(name: string, fn: any)
			local gd = instData[game]
			if gd and gd.methods then
				gd.methods[name] = fn
			end
		end,
		log = log,
	}
end

return sandbox
