--!strict
-- sandbox.luau: Roblox Instance, Enum, Signal, Services, and Pseudo-Source Event Logger.

local mockMod = require("./mock")
local DEFAULTS = require("./defaults")
local enumsMod = require("./enums")
local json = require("./json")
local crypto = require("./crypto")

local sandbox = {}

export type SandboxOptions = {
	budget: number?,
	maxInstances: number?,
	logReads: boolean?,
	trackUnknown: boolean?,
	strictMembers: boolean?,
	hasPendingTasks: (() -> boolean)?,
	isMainThread: (() -> boolean)?,
	onEvent: ((event: LogEvent) -> ())?,
}

export type LogEvent = {
	kind: string,
	text: string,
}

local ENUM_VALUES: { [string]: { [string]: number } } = enumsMod.VALUES
local ENUM_ALIASES: { [string]: { [string]: string } } = enumsMod.ALIASES

local KNOWN_SERVICES: { [string]: boolean } = {
	AccountService = true,
	AchievementService = true,
	ActivityHistoryEventService = true,
	AdService = true,
	AnalyticsService = true,
	AnimatedImageService = true,
	AnimationClipProvider = true,
	AnimationFromVideoCreatorService = true,
	AnimationFromVideoCreatorStudioService = true,
	AnnotationsService = true,
	AppAgeSignalsService = true,
	AppLifecycleObserverService = true,
	AppRatingPromptService = true,
	AppStorageService = true,
	AppUpdateService = true,
	AssetCounterService = true,
	AssetDeliveryProxy = true,
	AssetImportService = true,
	AssetManagerService = true,
	AssetQualityService = true,
	AssetService = true,
	AudioFocusService = true,
	AuroraScriptService = true,
	AuroraService = true,
	AvatarChatService = true,
	AvatarCreationService = true,
	AvatarEditorService = true,
	AvatarImportService = true,
	AvatarSettings = true,
	BackendReplicatedStorage = true,
	BackendServerScriptService = true,
	BackendServerStorage = true,
	BadgeService = true,
	BranchService = true,
	BrowserService = true,
	BugReporterService = true,
	CSGDictionaryService = true,
	CacheableContentProvider = true,
	CallingService = true,
	CalloutService = true,
	CaptureService = true,
	CatalogService = true,
	ChangeHistoryService = true,
	ChangeHistoryStreamingService = true,
	Chat = true,
	ClientStorageService = true,
	CloudCRUDService = true,
	CloudClientService = true,
	CloudExecutionService = true,
	ClusterPacketCache = true,
	CollaboratorsService = true,
	CollectionService = true,
	CommerceService = true,
	ConfigService = true,
	ConfigureServerService = true,
	ConnectivityService = true,
	ContentProvider = true,
	ContextActionService = true,
	ControllerService = true,
	CookiesService = true,
	CoreGui = true,
	CoreGuiConfiguration = true,
	CorePackages = true,
	CoreScriptDebuggingManagerHelper = true,
	CoreScriptSyncService = true,
	CreationDBService = true,
	CreatorStoreService = true,
	CrossDMScriptChangeListener = true,
	CrossExperienceService = true,
	DataStoreService = true,
	Debris = true,
	DebugSettings = true,
	DebuggablePluginWatcher = true,
	DebuggerConnectionManager = true,
	DebuggerManager = true,
	DebuggerUIService = true,
	DeferredAssetManagerService = true,
	DesignFoundationsService = true,
	DeviceDisplayService = true,
	DeviceIdService = true,
	DraftsService = true,
	DraggerService = true,
	EditableService = true,
	EditorSourceService = true,
	EncodingService = true,
	EventIngestService = true,
	ExampleV2Service = true,
	ExperienceAuthService = true,
	ExperienceNotificationService = true,
	ExperienceService = true,
	ExperienceStateCaptureService = true,
	ExperienceStateRecordingService = true,
	ExplorerServiceVisibilityService = true,
	ExternalIdentityService = true,
	FaceAnimatorService = true,
	FacialAgeEstimationService = true,
	FacialAnimationRecordingService = true,
	FacialAnimationStreamingServiceV2 = true,
	FeatureMatchingService = true,
	FeatureRestrictionManager = true,
	FileManagerService = true,
	FileSyncReplicationService = true,
	FlagStandService = true,
	FlyweightService = true,
	FriendService = true,
	FriendsCallingService = true,
	GameDownloaderService = true,
	GamePassService = true,
	GameSettings = true,
	GamepadService = true,
	GamepassService = true,
	GenerationService = true,
	GenericChallengeService = true,
	Geometry = true,
	GeometryService = true,
	GongService = true,
	GroupService = true,
	GuiService = true,
	GuidRegistryService = true,
	HSRDataContentProvider = true,
	HapticService = true,
	HapticsService = true,
	HarmonyService = true,
	HeapProfilerService = true,
	HeatmapQueryService = true,
	HeatmapService = true,
	HeightmapImporterService = true,
	HiddenPlayerService = true,
	Hopper = true,
	HttpRbxApiService = true,
	HttpService = true,
	ILegacyStudioBridge = true,
	IXPService = true,
	ImageScreenCaptureService = true,
	IncrementalPatchBuilder = true,
	InputReplayService = true,
	InsertService = true,
	InstanceExtensionsService = true,
	InstanceFileSyncService = true,
	InstanceRegistryService = true,
	IntegrityService = true,
	IntentService = true,
	InternalMessagingService = true,
	InternalMessagingServiceVerifier = true,
	InternalSyncService = true,
	JointsService = true,
	KeyboardService = true,
	KeyframeSequenceProvider = true,
	LanguageService = true,
	LegacyStudioBridge = true,
	Lighting = true,
	LinkingService = true,
	LiveScriptingService = true,
	LiveSyncService = true,
	LocalStorageService = true,
	LocalizationService = true,
	LodDataService = true,
	LogReporterService = true,
	LogService = true,
	LoginService = true,
	LuaSettings = true,
	LuaWebService = true,
	LuauExpressionService = true,
	LuauScriptAnalyzerService = true,
	MLModelDeliveryService = true,
	MLService = true,
	MarketplaceService = true,
	MatchmakingService = true,
	MaterialGenerationService = true,
	MaterialService = true,
	MemStorageService = true,
	MemoryStoreService = true,
	MeshContentProvider = true,
	MessageBusService = true,
	MessagingService = true,
	MetaBreakpointManager = true,
	MicroProfilerService = true,
	ModelInfoService = true,
	ModerationService = true,
	MomentsService = true,
	MouseService = true,
	NetworkClient = true,
	NetworkServer = true,
	NetworkSettings = true,
	NonReplicatedCSGDictionaryService = true,
	NotificationService = true,
	OmniRecommendationsService = true,
	OpenCloudService = true,
	PackageService = true,
	PackageUIService = true,
	Packages = true,
	PartyEmulatorService = true,
	PatchBundlerFileWatch = true,
	PathfindingService = true,
	PerformanceControlService = true,
	PermissionsService = true,
	PhysicsService = true,
	PhysicsSettings = true,
	PinShortcutService = true,
	PlaceAssetIdsService = true,
	PlaceSettings = true,
	PlaceStatsService = true,
	PlacesService = true,
	PlatformCloudStorageService = true,
	PlatformFriendsService = true,
	PlatformLibraries = true,
	PlayerDataService = true,
	PlayerEmulatorService = true,
	PlayerHydrationService = true,
	PlayerViewService = true,
	Players = true,
	PluginConnectionService = true,
	PluginDebugService = true,
	PluginGuiService = true,
	PluginManagementService = true,
	PluginPolicyService = true,
	PointsService = true,
	PolicyService = true,
	PopLatencyService = true,
	Preloaded = true,
	PremiumFeaturesService = true,
	PrivacyPolicyService = true,
	ProceduralBehaviorSchedulerService = true,
	ProcessInstancePhysicsService = true,
	ProjectService = true,
	ProximityPromptService = true,
	PublishService = true,
	PurchaseService = true,
	QueueService = true,
	RbxAnalyticsService = true,
	RecommendationService = true,
	ReflectionService = true,
	RemoteCommandService = true,
	RemoteCursorService = true,
	RemoteDebuggerServer = true,
	RenderSettings = true,
	ReplicatedFirst = true,
	ReplicatedStorage = true,
	RequestOrchestratorService = true,
	RibbonNotificationService = true,
	RobloxPluginGuiService = true,
	RobloxReplicatedStorage = true,
	RobloxServerStorage = true,
	RolloutValidationService = true,
	RomarkRbxAnalyticsService = true,
	RomarkService = true,
	RtMessagingService = true,
	RunService = true,
	RuntimeContentService = true,
	RuntimeScriptService = true,
	SafetyService = true,
	SceneAnalysisService = true,
	ScriptChangeService = true,
	ScriptCloneWatcher = true,
	ScriptCloneWatcherHelper = true,
	ScriptCommitService = true,
	ScriptContext = true,
	ScriptDebuggerService = true,
	ScriptEditorService = true,
	ScriptProfilerService = true,
	ScriptRegistrationService = true,
	ScriptScannerService = true,
	ScriptService = true,
	Selection = true,
	SelectionHighlightManager = true,
	SerializationService = true,
	ServiceVisibilityService = true,
	SessionCheckService = true,
	SessionLockingService = true,
	SessionService = true,
	SharedTableRegistry = true,
	SlimAnimationReplicationService = true,
	SlimContentProvider = true,
	SlimDebugSettings = true,
	SlimReplicationService = true,
	SlimService = true,
	SmoothVoxelsUpgraderService = true,
	SocialService = true,
	SolidModelContentProvider = true,
	SoundService = true,
	SoundShimService = true,
	SpawnerService = true,
	StartPageService = true,
	StarterCharacterScripts = true,
	StarterGui = true,
	StarterPack = true,
	StarterPlayer = true,
	StarterPlayerScripts = true,
	StartupMessageService = true,
	Stats = true,
	StopWatchReporter = true,
	Studio = true,
	StudioAssetService = true,
	StudioCameraService = true,
	StudioCaptureService = true,
	StudioData = true,
	StudioDeviceEmulatorService = true,
	StudioDeviceSimulatorService = true,
	StudioPublishService = true,
	StudioScriptDebugEventListener = true,
	StudioSdkService = true,
	StudioService = true,
	StudioTestService = true,
	StudioUserService = true,
	StudioWidgetsService = true,
	StylingService = true,
	SystemThemeService = true,
	TaskScheduler = true,
	TeamCreateData = true,
	TeamCreatePublishService = true,
	TeamCreateService = true,
	Teams = true,
	TelemetryService = true,
	TeleportService = true,
	TemporaryCageMeshProvider = true,
	TemporaryScriptService = true,
	TestCoordinatorService = true,
	TestService = true,
	TextBoxService = true,
	TextChatService = true,
	TextService = true,
	TextureGenerationService = true,
	ThirdPartyUserService = true,
	TimerService = true,
	ToastNotificationService = true,
	TouchInputService = true,
	TraceRouteService = true,
	TracerService = true,
	TutorialService = true,
	TweenService = true,
	UGCAvatarService = true,
	UGCValidationService = true,
	UIDragDetectorService = true,
	UniqueIdLookupService = true,
	UnvalidatedAssetService = true,
	UserGameSettings = true,
	UserInputService = true,
	UserService = true,
	UserStorageService = true,
	VRService = true,
	VRStatusService = true,
	VersionControlService = true,
	VideoCaptureService = true,
	VideoScreenCaptureService = true,
	VideoService = true,
	VirtualInputManager = true,
	VirtualUser = true,
	VisibilityCheckDispatcher = true,
	Visit = true,
	VisualizationModeService = true,
	VoiceChatInternal = true,
	VoiceChatService = true,
	WebSocketService = true,
	WebViewService = true,
	WindowProtocolService = true,
	Workspace = true,
	WrapContentProvider = true,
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
	DataModel = { Loaded = true },
	LogService = { MessageOut = true },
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
	local strictMembers = cfg.strictMembers == true
	local hasPendingTasks = cfg.hasPendingTasks
	local isMainThreadFn = cfg.isMainThread

	local ops = 0
	local instancesCreated = 0
	local setupPhase = true
	local signalDepth = 0
	local internalDepth = 0
	local waitHandler: ((dt: number) -> (number, number))? = nil
	local runServiceObj: any = nil
	local logServiceObj: any = nil
	local workspaceObj: any = nil
	local camObj: any = nil
	local terrainObj: any = nil
	local settingsRoot: any = nil
	local userSettingsRoot: any = nil
	local serviceCache: { [string]: any } = {}
	local logHistory: { { message: string, messageType: any, timestamp: number } } = {}
	local currentNamecallMethod: string? = nil
	local hookedIndex: any = nil
	local hookedNewindex: any = nil
	local hookedNamecall: any = nil
	local inIndexHook = false
	local inNewindexHook = false
	local inNamecallHook = false
	local cFuncNames: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
	local activeTweens: { any } = {}
	local collisionGroups: { [string]: { id: number, mask: { [string]: boolean } } } = {
		Default = { id = 0, mask = {} },
	}
	local nextCgId = 1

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
	local startEpoch = os.time() + (os.clock() % 1)
	local simElapsed = 0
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
			error(`{tostring(k)} is not a valid member of EnumItem`, 0)
		end,
		__newindex = function(_self: any, k: any)
			error(`{tostring(k)} is not a valid member of EnumItem`, 0)
		end,
		__tostring = function(self: any): string
			local d = enumItemData[self]
			return `Enum.{d.EnumTypeName}.{d.Name}`
		end,
		__type = "EnumItem",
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
				local fn = function(...: any): { any }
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
				cFuncNames[fn] = "GetEnumItems"
				return fn
			elseif k == "FromName" then
				local fn = function(...: any): any
					charge(10)
					local selfArg, nameArg = ...
					if selfArg ~= self then
						error("Expected ':' not '.' calling member function FromName", 0)
					end
					if type(nameArg) ~= "string" then
						error(`invalid argument #1 to 'FromName' (string expected, got {proxyTypes[nameArg] or typeof(nameArg)})`, 0)
					end
					return getEnumItem(etype, nameArg)
				end
				cFuncNames[fn] = "FromName"
				return fn
			elseif k == "FromValue" then
				local fn = function(...: any): any
					charge(10)
					local selfArg, valArg = ...
					if selfArg ~= self then
						error("Expected ':' not '.' calling member function FromValue", 0)
					end
					local num = tonumber(valArg)
					if not num then
						error(`invalid argument #1 to 'FromValue' (number expected, got {proxyTypes[valArg] or typeof(valArg)})`, 0)
					end
					local valMap = ENUM_VALUES[etype]
					if valMap then
						for itemName, itemVal in valMap do
							if itemVal == num then
								return getEnumItem(etype, itemName)
							end
						end
					end
					return nil
				end
				cFuncNames[fn] = "FromValue"
				return fn
			end
			local item = getEnumItem(etype, tostring(k))
			if item == nil then
				error(`{tostring(k)} is not a valid member of "Enum.{etype}"`, 0)
			end
			return item
		end,
		__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end,
		__tostring = function(self: any): string
			return enumTypeData[self].Name
		end,
		__type = "Enum",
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
			local et = getEnumType(tostring(k))
			if et == nil then
				error(`{tostring(k)} is not a valid member of "Enums"`, 0)
			end
			return et
		end
		mt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		mt.__tostring = function(): string
			return "Enums"
		end
		mt.__type = "Enums"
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
				return function(selfArg: any)
					charge(5)
					if selfArg ~= u then
						error("Expected ':' not '.' calling member function Disconnect", 0)
					end
					disconnect()
				end
			end
			if strictMembers and not setupPhase then
				error(`{tostring(k)} is not a valid member of RBXScriptConnection`, 0)
			end
			return nil
		end
		mt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		mt.__tostring = function(): string
			return "Connection"
		end
		mt.__type = "RBXScriptConnection"
		mt.__metatable = "The metatable is locked"
		proxyTypes[u] = "RBXScriptConnection"
		connData[u] = cd
		return u
	end

	local function signalEqFn(a: any, b: any): boolean
		local sa = signalData[a]
		return sa ~= nil and sa == signalData[b]
	end

	local function makeSignalProxy(sd: { listeners: { any }, onWaitFn: (() -> ...any)? }): any
		local u = newproxy(true)
		local mt = getmetatable(u) :: { [string]: any }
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
					if sd.onWaitFn then
						return sd.onWaitFn()
					end
					if isMainThreadFn and not isMainThreadFn() and coroutine.isyieldable() then
						local co = coroutine.running()
						connectImpl(function(...: any)
							if coroutine.status(co) == "suspended" then
								coroutine.resume(co, ...)
							end
						end, true)
						return coroutine.yield()
					end
					local fired = false
					local packed: { [number]: any, n: number } = { n = 0 }
					local conn = connectImpl(function(...: any)
						fired = true
						packed = table.pack(...)
					end, true)
					local waited = 0
					local wh = waitHandler
					local hp = hasPendingTasks
					while not fired and waited < 30 and wh and ((hp and hp()) or #activeTweens > 0) do
						wh(0.03)
						waited += 0.03
					end
					if not fired then
						conn:Disconnect()
						return nil
					end
					return table.unpack(packed, 1, packed.n)
				end
			end
			if strictMembers and not setupPhase then
				error(`{tostring(k)} is not a valid member of RBXScriptSignal`, 0)
			end
			return nil
		end
		mt.__newindex = function(_self: any, k: any)
			error(`{tostring(k)} cannot be assigned to`, 0)
		end
		mt.__eq = signalEqFn
		mt.__tostring = function(): string
			return "Signal"
		end
		mt.__type = "RBXScriptSignal"
		mt.__metatable = "The metatable is locked"
		return u
	end

	local function makeSignal(onWaitFn: (() -> ...any)?): any
		local sd = { listeners = {} :: { any }, onWaitFn = onWaitFn }
		return makeSignalProxy(sd)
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
		return makeSignalProxy(signalData[sig])
	end

	local function getOrCreatePropSignal(d: any, propName: string): any
		local sig = d.propSignals[propName]
		if not sig then
			sig = makeSignal()
			d.propSignals[propName] = sig
		end
		return makeSignalProxy(signalData[sig])
	end

	local function getOrCreateAttrSignal(d: any, attrName: string): any
		local sig = d.attrSignals[attrName]
		if not sig then
			sig = makeSignal()
			d.attrSignals[attrName] = sig
		end
		return makeSignalProxy(signalData[sig])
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
	local computeGuiLayout: (inst: any) -> (any, any)
	local game: any
	local nextDebugId = 1

	local ATTR_ALLOWED_TYPES: { [string]: boolean } = {
		boolean = true,
		number = true,
		string = true,
		Vector3 = true,
		Vector2 = true,
		CFrame = true,
		Color3 = true,
		BrickColor = true,
		UDim = true,
		UDim2 = true,
		Rect = true,
		NumberRange = true,
		NumberSequence = true,
		ColorSequence = true,
		Font = true,
	}

	local function rbxBindableClone(v: any, seen: { [any]: boolean }?): any
		if type(v) ~= "table" then
			return v
		end
		local s = seen or {}
		if s[v] then
			error("tables cannot be cyclic", 0)
		end
		s[v] = true
		local out: { [any]: any } = {}
		local n = #v
		if n > 0 then
			for i = 1, n do
				out[i] = rbxBindableClone(v[i], s)
			end
		else
			for kk, vv in v do
				if type(kk) == "string" or type(kk) == "number" then
					out[kk] = rbxBindableClone(vv, s)
				end
			end
		end
		s[v] = nil
		return out
	end

	local function rbxDeepCopyMeta(v: any, seen: { [any]: boolean }?, totalChars: { count: number }?): any
		local acc = totalChars or { count = 0 }
		local tv = type(v)
		if v == nil or tv == "boolean" or tv == "number" then
			acc.count += 8
			if acc.count > 300 then
				error("Metadata size limit exceeded", 0)
			end
			return v
		elseif tv == "string" then
			acc.count += #(v :: string) + 2
			if acc.count > 300 then
				error("Metadata size limit exceeded", 0)
			end
			return v
		elseif tv == "table" then
			local s = seen or {}
			if s[v] then
				error("Cannot convert cyclic table to JSON", 0)
			end
			s[v] = true
			local out: { [any]: any } = {}
			for kk, vv in v do
				if type(kk) ~= "string" and type(kk) ~= "number" then
					error("Metadata keys must be strings or numbers", 0)
				end
				acc.count += #tostring(kk) + 4
				if acc.count > 300 then
					error("Metadata size limit exceeded", 0)
				end
				out[kk] = rbxDeepCopyMeta(vv, s, acc)
			end
			s[v] = nil
			return out
		end
		error(`Cannot store {proxyTypes[v] or tv} value in DataStore metadata`, 0)
	end

	local function computeAttachmentParentWorldCF(inst: any): any
		local d = instData[inst]
		local p = if d then d.props.Parent else nil
		if not p or not instData[p] then
			return M.CFrame.identity
		end
		local pd = instData[p]
		if pd.className == "Attachment" then
			local lcf = pd.props.CFrame
			local pcf = computeAttachmentParentWorldCF(p)
			return if M.isType(lcf, "CFrame") then pcf * lcf else pcf
		elseif DEFAULTS.isA(pd.className, "BasePart") then
			local cf = pd.props.CFrame
			return if M.isType(cf, "CFrame") then cf else M.CFrame.identity
		end
		return M.CFrame.identity
	end

	local function computeAttachmentWorldCF(inst: any): any
		local d = instData[inst]
		local lcf = if d and M.isType(d.props.CFrame, "CFrame") then d.props.CFrame else M.CFrame.identity
		return computeAttachmentParentWorldCF(inst) * lcf
	end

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

	local function emitLogMessage(msg: string, msgTypeName: string)
		local mtEnum = enumLookup("MessageType", msgTypeName)
		local entry = {
			message = msg,
			messageType = mtEnum,
			timestamp = os.time(),
		}
		table.insert(logHistory, entry)
		if #logHistory > 500 then
			table.remove(logHistory, 1)
		end
		if logServiceObj then
			fireSignal(instData[logServiceObj].signals.MessageOut, msg, mtEnum)
		end
	end
	emitLogMessage("Roblox client initialized", "MessageOutput")
	emitLogMessage("DataModel loaded", "MessageInfo")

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
			local npStr = if newParent == nil then "NULL" else tostring(newParent)
			error(`The Parent property of {tostring(d.className)} is locked, current parent: NULL, new parent {npStr}`, 0)
		end
		if newParent ~= nil then
			if proxyTypes[newParent] ~= "Instance" then
				error("Unable to assign property Parent. Instance expected, got " .. (proxyTypes[newParent] or typeof(newParent)), 0)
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

	local function cloneRecursive(srcInst: any, isRoot: boolean, remap: { [any]: any }?): any
		local sd = instData[srcInst]
		if not sd or sd.props.Archivable == false then
			return nil
		end
		local map = remap or {}
		local c = newInstance(sd.className, true)
		map[srcInst] = c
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
		if sd._subPoses then
			local sp: { any } = {}
			for _, sub in sd._subPoses do
				local sc = cloneRecursive(sub, false, map)
				if sc then
					table.insert(sp, sc)
				end
			end
			cd._subPoses = sp
		end
		if sd._markers then
			local ms: { { Time: number, Value: string } } = {}
			for _, m in sd._markers do
				table.insert(ms, { Time = m.Time, Value = m.Value })
			end
			cd._markers = ms
			cd.props.Length = #ms
		end
		if sd._keys then
			cd._keys = table.clone(sd._keys)
			cd.props.Length = #cd._keys
		end
		for tag in sd.tags do
			addTagInternal(c, tag)
		end
		if isRoot then
			ev("create", `local {labels[c]} = {label(srcInst)}:Clone()`)
		end
		for _, child in sd.children do
			local childClone = cloneRecursive(child, false, map)
			if childClone then
				setParentInternal(childClone, c, true)
			end
		end
		if isRoot then
			for orig, cloned in map do
				local cld = instData[cloned]
				if cld then
					for pk, pv in cld.props do
						if pk ~= "Parent" and pv ~= nil and map[pv] ~= nil then
							cld.props[pk] = map[pv]
						end
					end
				end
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

	local UNIVERSAL: { [string]: any }
	UNIVERSAL = {
		Destroy = function(self: any)
			charge(30)
			if self == game then
				error("The Parent property of Workspace is locked", 0)
			end
			local d = instData[self]
			if d and (self == workspaceObj or serviceCache[d.className] == self) then
				error(`The Parent property of {tostring(d.props.Name)} is locked`, 0)
			end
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
		IsPropertyModified = function(self: any, prop: string): boolean
			charge(5)
			local d = instData[self]
			return d.modifiedProps[tostring(prop)] == true
		end,
		ResetPropertyToDefault = function(self: any, prop: string)
			charge(5)
			local d = instData[self]
			local propStr = tostring(prop)
			internalDepth += 1
			local defs = DEFAULTS.build(d.className, enumLookup, M)
			internalDepth -= 1
			if defs[propStr] ~= nil then
				d.props[propStr] = defs[propStr]
			elseif DEFAULTS.hasNullableProp(d.className, propStr) then
				d.props[propStr] = nil
			end
			d.modifiedProps[propStr] = nil
		end,
		GetDebugId = function(self: any, _scopeLength: number?): string
			charge(5)
			return instData[self].debugId
		end,
		GetFullName = function(self: any): string
			charge(15)
			local parts: { string } = {}
			local cur: any = self
			local guard = 0
			while cur and guard < 256 do
				local cd = instData[cur]
				if not cd or cur == game or cur == settingsRoot or cur == userSettingsRoot then
					break
				end
				table.insert(parts, 1, tostring(cd.props.Name))
				cur = cd.props.Parent
				guard += 1
			end
			if #parts == 0 and (self == game or self == settingsRoot or self == userSettingsRoot) then
				return tostring(instData[self].props.Name)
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
			if proxyTypes[self] ~= "Instance" then
				error("Expected ':' not '.' calling member function WaitForChild", 0)
			end
			local childName = tostring(name)
			local existing = findChild(self, childName, false)
			if existing then
				return existing
			end
			if waitHandler and hasPendingTasks and hasPendingTasks() then
				local waited = 0
				local warned = false
				local stepDt = 0.25
				local fullName = tostring(UNIVERSAL.GetFullName(self))
				while waited < 30 do
					local step = if timeout ~= nil then math.min(stepDt, math.max(timeout - waited, 0.01)) else stepDt
					waitHandler(step)
					waited += step
					local found = findChild(self, childName, false)
					if found then
						return found
					end
					if timeout ~= nil and waited >= timeout then
						ev("call", `{label(self)}:WaitForChild({escapeString(childName)}, {fmtNumber(timeout)})`)
						return nil
					end
					if timeout == nil and not warned and waited >= 5.0 then
						warned = true
						emitLogMessage(`Infinite yield possible on '{fullName}:WaitForChild("{childName}")'`, "MessageWarning")
					end
					if not hasPendingTasks() then
						break
					end
				end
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
		GetStyledPropertyChangedSignal = function(self: any, propName: string): any
			charge(10)
			return getOrCreatePropSignal(instData[self], tostring(propName))
		end,
		SetAttribute = function(self: any, name: string, value: any)
			charge(15)
			if value ~= nil then
				local vt = proxyTypes[value] or typeof(value)
				if not ATTR_ALLOWED_TYPES[vt] then
					error(`Attribute value of type {vt} is not supported`, 0)
				end
			end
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
		QueryDescendants = function(self: any, selector: string): { any }
			charge(25)
			local sel = tostring(selector or "")
			local descs: { any } = {}
			collectDescendants(self, descs)

			local function matchSimple(inst: any, token: string): boolean
				local d = instData[inst]
				if not d then
					return false
				end
				if token == "" or token == "*" then
					return true
				end
				-- Parse compound simple selector: optional ClassName, #Name, .Tag, [attr]
				local pos = 1
				local len = #token
				local _clsStart, clsEnd, clsName = string.find(token, "^([%a_][%w_]*)", pos)
				if clsName then
					if not DEFAULTS.isA(d.className, clsName) then
						return false
					end
					pos = (clsEnd :: number) + 1
				end
				while pos <= len do
					local ch = string.sub(token, pos, pos)
					if ch == "#" then
						local _, ne, nm = string.find(token, "^#([%w_]+)", pos)
						if not nm or tostring(d.props.Name) ~= nm then
							return false
						end
						pos = (ne :: number) + 1
					elseif ch == "." then
						local _, te, tg = string.find(token, "^%.([%w_%-]+)", pos)
						if not tg or d.tags[tg] ~= true then
							return false
						end
						pos = (te :: number) + 1
					elseif ch == "[" then
						local _, ae, inner = string.find(token, "^%[([^%]]+)%]", pos)
						if not inner then
							return false
						end
						local k, v = string.match(inner, "^([^=]+)=(.+)$")
						if k then
							local attrKey = (k :: string):match("^%s*(.-)%s*$") or ""
							local rawVal = (v :: string):match("^%s*(.-)%s*$") or ""
							rawVal = rawVal:gsub("^[\"'](.-)[\"']$", "%1")
							if tostring(d.attributes[attrKey]) ~= rawVal then
								return false
							end
						else
							local attrKey = inner:match("^%s*(.-)%s*$") or ""
							if d.attributes[attrKey] == nil then
								return false
							end
						end
						pos = (ae :: number) + 1
					else
						return false
					end
				end
				return true
			end

			local function matchCompound(inst: any, expr: string): boolean
				local s = expr:match("^%s*(.-)%s*$") or ""
				local negs: { string } = {}
				s = s:gsub(":not%(([^%)]+)%)", function(inner: string): string
					table.insert(negs, inner)
					return ""
				end)
				if s ~= "" and not matchSimple(inst, s) then
					return false
				end
				for _, n in negs do
					if matchCompound(inst, n) then
						return false
					end
				end
				return true
			end

			local out: { any } = {}
			local seen: { [any]: boolean } = {}
			for part in string.gmatch(sel, "[^,]+") do
				local trimmed = part:match("^%s*(.-)%s*$") or ""
				if trimmed ~= "" then
					-- Support optional `>` child or space descendant chain
					local segs: { { op: string, expr: string } } = {}
					local rem = trimmed
					local firstOp = "desc"
					while #rem > 0 do
						local gtPos = string.find(rem, ">", 1, true)
						local spPos = string.find(rem, "%s+", 1)
						if not gtPos and not spPos then
							table.insert(segs, { op = firstOp, expr = rem })
							break
						end
						-- Check if '>' precedes or follows whitespace
						local splitPos = if gtPos and (not spPos or gtPos <= spPos) then gtPos else (spPos :: number)
						local head = (string.sub(rem, 1, splitPos - 1):match("^%s*(.-)%s*$")) or ""
						local rest = string.sub(rem, splitPos)
						local nextOp = "desc"
						if string.sub(rest, 1, 1) == ">" then
							nextOp = "child"
							rest = string.sub(rest, 2):match("^%s*(.-)%s*$") or ""
						else
							rest = rest:match("^%s*(.-)%s*$") or ""
							if string.sub(rest, 1, 1) == ">" then
								nextOp = "child"
								rest = string.sub(rest, 2):match("^%s*(.-)%s*$") or ""
							end
						end
						if head ~= "" then
							table.insert(segs, { op = firstOp, expr = head })
						end
						firstOp = nextOp
						rem = rest
					end
					if #segs > 0 then
						for _, inst in descs do
							if not seen[inst] and matchCompound(inst, segs[#segs].expr) then
								local okChain = true
								local cur = inst
								for idx = #segs - 1, 1, -1 do
									local stepOp = segs[idx + 1].op
									local targetExpr = segs[idx].expr
									if stepOp == "child" then
										local p = instData[cur].props.Parent
										if not p or p == self or not isAncestorOf(self, p) or not matchCompound(p, targetExpr) then
											okChain = false
											break
										end
										cur = p
									else
										local p = instData[cur].props.Parent
										local matched = false
										while p and p ~= self do
											if matchCompound(p, targetExpr) then
												cur = p
												matched = true
												break
											end
											p = instData[p].props.Parent
										end
										if not matched then
											okChain = false
											break
										end
									end
								end
								if okChain then
									seen[inst] = true
									table.insert(out, inst)
								end
							end
						end
					end
				end
			end
			return out
		end,
	}

	local function floatCurveSortDedupe(keys: { any }): { any }
		local seenTime: { [number]: boolean } = {}
		local out: { any } = {}
		for _, k in keys do
			if M.isType(k, "FloatCurveKey") and not seenTime[k.Time] then
				seenTime[k.Time] = true
				table.insert(out, k)
			end
		end
		table.sort(out, function(a: any, b: any): boolean
			return a.Time < b.Time
		end)
		return out
	end

	local function evalFloatCurve(keys: { any }, t: number): number?
		local n = #keys
		if n == 0 then
			return nil
		end
		if n == 1 or t <= keys[1].Time then
			return keys[1].Value
		end
		if t >= keys[n].Time then
			return keys[n].Value
		end
		for i = 1, n - 1 do
			local k0 = keys[i]
			local k1 = keys[i + 1]
			if t == k0.Time then
				return k0.Value
			end
			if t > k0.Time and t <= k1.Time then
				if t == k1.Time then
					return k1.Value
				end
				local interp = k0.Interpolation
				local interpName = if interp then interp.Name else "Cubic"
				if interpName == "Constant" then
					return k0.Value
				end
				local dt = k1.Time - k0.Time
				if dt <= 0 then
					return k0.Value
				end
				local u = (t - k0.Time) / dt
				if interpName == "Linear" then
					return k0.Value + (k1.Value - k0.Value) * u
				end
				-- Cubic Hermite
				local m0 = (k0.RightTangent or 0) * dt
				local m1 = (k1.LeftTangent or 0) * dt
				local u2 = u * u
				local u3 = u2 * u
				local h00 = 2 * u3 - 3 * u2 + 1
				local h10 = u3 - 2 * u2 + u
				local h01 = -2 * u3 + 3 * u2
				local h11 = u3 - u2
				return h00 * k0.Value + h10 * m0 + h01 * k1.Value + h11 * m1
			end
		end
		return keys[n].Value
	end

	local function evalPath2DSeg(cp0: any, cp1: any, u: number, scaleX: number?, scaleY: number?): (number, number, number, number, number, number, number, number)
		local p0, p1 = cp0.Position, cp1.Position
		local rt, lt = cp0.RightTangent, cp1.LeftTangent
		local x0s, x0o = p0.X.Scale, p0.X.Offset
		local y0s, y0o = p0.Y.Scale, p0.Y.Offset
		local x1s, x1o = x0s + rt.X.Scale, x0o + rt.X.Offset
		local y1s, y1o = y0s + rt.Y.Scale, y0o + rt.Y.Offset
		local x3s, x3o = p1.X.Scale, p1.X.Offset
		local y3s, y3o = p1.Y.Scale, p1.Y.Offset
		local x2s, x2o = x3s + lt.X.Scale, x3o + lt.X.Offset
		local y2s, y2o = y3s + lt.Y.Scale, y3o + lt.Y.Offset

		local v = 1 - u
		local v2 = v * v
		local u2 = u * u
		local b0, b1, b2, b3 = v2 * v, 3 * v2 * u, 3 * v * u2, u2 * u
		local xs = b0 * x0s + b1 * x1s + b2 * x2s + b3 * x3s
		local xo = b0 * x0o + b1 * x1o + b2 * x2o + b3 * x3o
		local ys = b0 * y0s + b1 * y1s + b2 * y2s + b3 * y3s
		local yo = b0 * y0o + b1 * y1o + b2 * y2o + b3 * y3o

		local sx = scaleX or 1
		local sy = scaleY or 1
		local dxs = 3 * v2 * (x1s - x0s) + 6 * v * u * (x2s - x1s) + 3 * u2 * (x3s - x2s)
		local dxo = 3 * v2 * (x1o - x0o) + 6 * v * u * (x2o - x1o) + 3 * u2 * (x3o - x2o)
		local dys = 3 * v2 * (y1s - y0s) + 6 * v * u * (y2s - y1s) + 3 * u2 * (y3s - y2s)
		local dyo = 3 * v2 * (y1o - y0o) + 6 * v * u * (y2o - y1o) + 3 * u2 * (y3o - y2o)
		return xs, xo, ys, yo, dxs * sx + dxo, dys * sy + dyo, x0o + x0s * sx, y0o + y0s * sy
	end

	local function evalTweenEaseIn(t: number, st: string): number
		if st == "Linear" then return t
		elseif st == "Sine" then return 1 - math.cos((t * math.pi) / 2)
		elseif st == "Quad" then return t * t
		elseif st == "Cubic" then return t * t * t
		elseif st == "Quart" then return t * t * t * t
		elseif st == "Quint" then return t * t * t * t * t
		elseif st == "Exponential" then return if t == 0 then 0 else math.pow(2, 10 * t - 10)
		elseif st == "Circular" then return 1 - math.sqrt(math.max(0, 1 - t * t))
		elseif st == "Back" then local c1 = 1.70158; local c3 = c1 + 1; return c3 * t * t * t - c1 * t * t
		elseif st == "Elastic" then
			if t == 0 or t == 1 then return t end
			local c4 = (2 * math.pi) / 3
			return -math.pow(2, 10 * t - 10) * math.sin((t * 10 - 10.75) * c4)
		elseif st == "Bounce" then
			local function bounceOut(u: number): number
				local n1, d1 = 7.5625, 2.75
				if u < 1 / d1 then return n1 * u * u
				elseif u < 2 / d1 then local v = u - 1.5 / d1; return n1 * v * v + 0.75
				elseif u < 2.5 / d1 then local v = u - 2.25 / d1; return n1 * v * v + 0.9375
				else local v = u - 2.625 / d1; return n1 * v * v + 0.984375 end
			end
			return 1 - bounceOut(1 - t)
		end
		return t
	end

	local function evalTweenAlpha(alpha: number, style: any?, dir: any?): number
		local t = math.clamp(tonumber(alpha) or 0, 0, 1)
		local st = if proxyTypes[style] == "EnumItem" then enumItemData[style].Name elseif type(style) == "string" then style else "Linear"
		local d = if proxyTypes[dir] == "EnumItem" then enumItemData[dir].Name elseif type(dir) == "string" then dir else "Out"
		if st == "Linear" then
			return t
		end
		if d == "In" then
			return evalTweenEaseIn(t, st)
		elseif d == "Out" then
			return 1 - evalTweenEaseIn(1 - t, st)
		else
			if t < 0.5 then
				return evalTweenEaseIn(t * 2, st) * 0.5
			else
				return 1 - evalTweenEaseIn((1 - t) * 2, st) * 0.5
			end
		end
	end

	local function lerpTweenValue(a: any, b: any, alpha: number): any
		if type(a) == "number" and type(b) == "number" then
			return a + (b - a) * alpha
		end
		local ta = proxyTypes[a]
		local tb = proxyTypes[b]
		if ta ~= nil and ta == tb then
			if ta == "Vector3" or ta == "Vector2" or ta == "CFrame" or ta == "Color3" or ta == "UDim2" then
				return a:Lerp(b, alpha)
			elseif ta == "UDim" then
				return M.UDim.new(a.Scale + (b.Scale - a.Scale) * alpha, a.Offset + (b.Offset - a.Offset) * alpha)
			end
		end
		return if alpha >= 1 then b else a
	end

	local function applyTweenGoalsAtAlpha(td: any, startProps: { [string]: any }, goals: { [string]: any }, alpha: number)
		for k, goalVal in goals do
			local startVal = startProps[k]
			local v = if startVal ~= nil then lerpTweenValue(startVal, goalVal, alpha) else goalVal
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

	local function partPassesParams(part: any, d: any, params: any?): boolean
		if params == nil then
			return true
		end
		local pd = M.getData(params)
		if not pd then
			return true
		end
		if pd.RespectCanCollide and d.props.CanCollide == false then
			return false
		end
		local list = pd.FilterDescendantsInstances
		local matched = false
		if type(list) == "table" then
			for _, item in list do
				if item == part or (proxyTypes[item] == "Instance" and isAncestorOf(item, part)) then
					matched = true
					break
				end
			end
		end
		local ft = pd.FilterType
		local ftName = if proxyTypes[ft] == "EnumItem" then enumItemData[ft].Name else tostring(ft or "Exclude")
		if ftName == "Include" or ftName == "Whitelist" then
			return matched
		end
		return not matched
	end

	local function rayHitPartOBB(part: any, d: any, origin: any, dir: any, expandHalf: any?): (number?, any?)
		local cf = d.props.CFrame
		local sz = d.props.Size
		if not M.isType(cf, "CFrame") or not M.isType(sz, "Vector3") then
			return nil, nil
		end
		local lo = cf:PointToObjectSpace(origin)
		local ld = cf:VectorToObjectSpace(dir)

		if not expandHalf and d.className == "Part" then
			local shp = d.props.Shape
			local shpName = if proxyTypes[shp] == "EnumItem" then enumItemData[shp].Name else tostring(shp or "Block")
			if shpName == "Ball" then
				local rad = math.min(sz.X, sz.Y, sz.Z) * 0.5
				local a = ld.X * ld.X + ld.Y * ld.Y + ld.Z * ld.Z
				local b = 2 * (lo.X * ld.X + lo.Y * ld.Y + lo.Z * ld.Z)
				local c = (lo.X * lo.X + lo.Y * lo.Y + lo.Z * lo.Z) - rad * rad
				local disc = b * b - 4 * a * c
				if disc < 0 or a <= 1e-12 then
					return nil, nil
				end
				local sq = math.sqrt(disc)
				local t = (-b - sq) / (2 * a)
				if t < 0 then
					t = (-b + sq) / (2 * a)
				end
				if t < 0 or t > 1 then
					return nil, nil
				end
				local hitLocal = lo + ld * t
				local worldNormal = cf:VectorToWorldSpace(hitLocal).Unit
				return t, worldNormal
			end
		end

		local hx = sz.X * 0.5 + (if expandHalf then expandHalf.X else 0)
		local hy = sz.Y * 0.5 + (if expandHalf then expandHalf.Y else 0)
		local hz = sz.Z * 0.5 + (if expandHalf then expandHalf.Z else 0)

		local tmin = 0
		local tmax = 1
		local nx, ny, nz = 0, 1, 0

		local axes = {
			{ lo.X, ld.X, hx, 1, 0, 0 },
			{ lo.Y, ld.Y, hy, 0, 1, 0 },
			{ lo.Z, ld.Z, hz, 0, 0, 1 },
		}
		for _, ax in axes do
			local oVal, dVal, hVal, axX, axY, axZ = ax[1], ax[2], ax[3], ax[4], ax[5], ax[6]
			if math.abs(dVal) < 1e-8 then
				if oVal < -hVal or oVal > hVal then
					return nil, nil
				end
			else
				local inv = 1 / dVal
				local t1 = (-hVal - oVal) * inv
				local t2 = (hVal - oVal) * inv
				local sgn = -1
				if t1 > t2 then
					t1, t2 = t2, t1
					sgn = 1
				end
				if t1 > tmin then
					tmin = t1
					nx, ny, nz = axX * sgn, axY * sgn, axZ * sgn
				end
				if t2 < tmax then
					tmax = t2
				end
				if tmin > tmax then
					return nil, nil
				end
			end
		end
		local worldNormal = cf:VectorToWorldSpace(M.Vector3.new(nx, ny, nz)).Unit
		return tmin, worldNormal
	end

	local function partAABBWorld(d: any): (number, number, number, number, number, number)
		local pos = d.props.Position
		local sz = d.props.Size
		local cf = d.props.CFrame
		local px = if M.isType(pos, "Vector3") then pos.X else 0
		local py = if M.isType(pos, "Vector3") then pos.Y else 0
		local pz = if M.isType(pos, "Vector3") then pos.Z else 0
		local hx = if M.isType(sz, "Vector3") then sz.X * 0.5 else 1
		local hy = if M.isType(sz, "Vector3") then sz.Y * 0.5 else 1
		local hz = if M.isType(sz, "Vector3") then sz.Z * 0.5 else 1
		if M.isType(cf, "CFrame") then
			local cx, cy, cz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
			px, py, pz = cx, cy, cz
			local ex = math.abs(r00) * hx + math.abs(r01) * hy + math.abs(r02) * hz
			local ey = math.abs(r10) * hx + math.abs(r11) * hy + math.abs(r12) * hz
			local ez = math.abs(r20) * hx + math.abs(r21) * hy + math.abs(r22) * hz
			return px - ex, py - ey, pz - ez, px + ex, py + ey, pz + ez
		end
		return px - hx, py - hy, pz - hz, px + hx, py + hy, pz + hz
	end

	local function worldRaycastImpl(origin: any, dir: any, params: any?, expandHalf: any?, ignorePart: any?, rootScope: any?): any
		if not M.isType(origin, "Vector3") or not M.isType(dir, "Vector3") then
			return nil
		end
		local scope = rootScope or workspaceObj
		local dirMag = dir.Magnitude
		if dirMag <= 1e-8 then
			return nil
		end
		local bestT = math.huge
		local bestPart: any = nil
		local bestNormal: any = nil
		for i = 1, allInstanceCount do
			local inst = allInstances[i]
			if inst ~= nil and inst ~= ignorePart and inst ~= terrainObj then
				local d = instData[inst]
				if d and not d.destroyed and DEFAULTS.isA(d.className, "BasePart") and d.props.CanQuery ~= false and isAncestorOf(scope, inst) then
					if partPassesParams(inst, d, params) then
						local t, norm = rayHitPartOBB(inst, d, origin, dir, expandHalf)
						if t ~= nil and t < bestT then
							bestT = t
							bestPart = inst
							bestNormal = norm
						end
					end
				end
			end
		end
		if bestPart then
			local hitPos = origin + dir * bestT
			local dist = dirMag * bestT
			local mat = instData[bestPart].props.Material or enumLookup("Material", "Plastic")
			return M.newRaycastResult(bestPart, hitPos, bestNormal, dist, mat)
		end
		return nil
	end

	local function worldPartsInAABB(minX: number, minY: number, minZ: number, maxX: number, maxY: number, maxZ: number, params: any?, ignorePart: any?, rootScope: any?): { any }
		local scope = rootScope or workspaceObj
		local out: { any } = {}
		local pd = if params then M.getData(params) else nil
		local maxParts = if pd and type(pd.MaxParts) == "number" and pd.MaxParts > 0 then pd.MaxParts else math.huge
		for i = 1, allInstanceCount do
			local inst = allInstances[i]
			if inst ~= nil and inst ~= ignorePart and inst ~= terrainObj then
				local d = instData[inst]
				if d and not d.destroyed and DEFAULTS.isA(d.className, "BasePart") and d.props.CanQuery ~= false and isAncestorOf(scope, inst) then
					if partPassesParams(inst, d, params) then
						local ax0, ay0, az0, ax1, ay1, az1 = partAABBWorld(d)
						if ax0 <= maxX and ax1 >= minX and ay0 <= maxY and ay1 >= minY and az0 <= maxZ and az1 >= minZ then
							table.insert(out, inst)
							if #out >= maxParts then
								break
							end
						end
					end
				end
			end
		end
		return out
	end

	local PATH2D_STEPS_PER_SEG = 64

	local function path2dSampleTable(cps: { any }, closed: boolean, scaleX: number, scaleY: number): ({ number }, number, number)
		local n = #cps
		local segCount = if n < 2 then 0 elseif closed then n else (n - 1)
		if segCount == 0 then
			return { 0 }, 0, 0
		end
		local stepsPerSeg = PATH2D_STEPS_PER_SEG
		local cumLen = { 0 }
		local total = 0
		for seg = 1, segCount do
			local cp0 = cps[seg]
			local cp1 = cps[if seg < n then seg + 1 else 1]
			local pxs, pxo, pys, pyo = evalPath2DSeg(cp0, cp1, 0)
			local px, py = pxs * scaleX + pxo, pys * scaleY + pyo
			for st = 1, stepsPerSeg do
				local u = st / stepsPerSeg
				local cxs, cxo, cys, cyo = evalPath2DSeg(cp0, cp1, u)
				local cx, cy = cxs * scaleX + cxo, cys * scaleY + cyo
				local d = math.sqrt((cx - px) * (cx - px) + (cy - py) * (cy - py))
				total += d
				table.insert(cumLen, total)
				px, py = cx, cy
			end
		end
		return cumLen, total, segCount
	end

	local function path2dParentScale(self: any): (number, number)
		local d = instData[self]
		local p = if d then d.props.Parent else nil
		if p and instData[p] and DEFAULTS.isA(instData[p].className, "GuiBase2d") then
			local _, absSize = computeGuiLayout(p)
			if M.isType(absSize, "Vector2") then
				return math.max(1, absSize.X), math.max(1, absSize.Y)
			end
		end
		return 1, 1
	end

	-- ========================================================================
	-- Class-specific methods
	-- ========================================================================
	local CLASS_METHODS: { [string]: { [string]: any } }
	CLASS_METHODS = {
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
				d.vy = 0
				if M.isType(cf, "CFrame") then
					d.props.Position = cf.Position
				end
			end,
			GetMass = function(self: any): number
				charge(10)
				local d = instData[self]
				local sz = d.props.Size
				local sx, sy, szz = if M.isType(sz, "Vector3") then sz.X else 4, if M.isType(sz, "Vector3") then sz.Y else 1, if M.isType(sz, "Vector3") then sz.Z else 2
				local vol = sx * sy * szz
				if d.className == "Part" then
					local shp = d.props.Shape
					local shpName = if proxyTypes[shp] == "EnumItem" then enumItemData[shp].Name else tostring(shp or "Block")
					if shpName == "Ball" then
						vol = (math.pi / 6) * sx * sy * szz
					elseif shpName == "Cylinder" then
						local rad = math.min(sy, szz) * 0.5
						vol = math.pi * rad * rad * sx
					end
				elseif d.className == "WedgePart" then
					vol = 0.5 * sx * sy * szz
				end
				local cpp = d.props.CustomPhysicalProperties
				local density = if M.isType(cpp, "PhysicalProperties") then cpp.Density else 0.7000000476837158
				return vol * density
			end,
			GetTouchingParts = function(self: any): { any }
				charge(20)
				local d = instData[self]
				if not isAncestorOf(workspaceObj, self) then
					return {}
				end
				local x0, y0, z0, x1, y1, z1 = partAABBWorld(d)
				local out: { any } = {}
				for i = 1, allInstanceCount do
					local inst = allInstances[i]
					if inst ~= nil and inst ~= self and inst ~= terrainObj then
						local od = instData[inst]
						if od and not od.destroyed and DEFAULTS.isA(od.className, "BasePart") and isAncestorOf(workspaceObj, inst) then
							if od.props.CanCollide ~= false or d.props.CanCollide ~= false then
								local ox0, oy0, oz0, ox1, oy1, oz1 = partAABBWorld(od)
								if ox0 <= x1 and ox1 >= x0 and oy0 <= y1 and oy1 >= y0 and oz0 <= z1 and oz1 >= z0 then
									table.insert(out, inst)
								end
							end
						end
					end
				end
				return out
			end,
			GetConnectedParts = function(self: any): { any }
				charge(15)
				local out: { any } = { self }
				local seen: { [any]: boolean } = { [self] = true }
				for i = 1, allInstanceCount do
					local inst = allInstances[i]
					if inst ~= nil then
						local jd = instData[inst]
						if jd and not jd.destroyed and (DEFAULTS.isA(jd.className, "JointInstance") or jd.className == "WeldConstraint") then
							local p0, p1 = jd.props.Part0, jd.props.Part1
							if p0 == self and p1 ~= nil and not seen[p1] then
								seen[p1] = true
								table.insert(out, p1)
							elseif p1 == self and p0 ~= nil and not seen[p0] then
								seen[p0] = true
								table.insert(out, p0)
							end
						end
					end
				end
				return out
			end,
			GetJoints = function(self: any): { any }
				charge(15)
				local out: { any } = {}
				for i = 1, allInstanceCount do
					local inst = allInstances[i]
					if inst ~= nil then
						local jd = instData[inst]
						if jd and not jd.destroyed and (DEFAULTS.isA(jd.className, "JointInstance") or jd.className == "WeldConstraint") then
							if jd.props.Part0 == self or jd.props.Part1 == self then
								table.insert(out, inst)
							end
						end
					end
				end
				return out
			end,
			BindToCollisionSummaries = function(self: any, cb: any): any
				charge(15)
				if type(cb) ~= "function" then
					error("Attempt to connect failed: Passed value is not a function", 0)
				end
				local d = instData[self]
				if not d.signals._collisionSummaries then
					d.signals._collisionSummaries = makeSignal()
				end
				return d.signals._collisionSummaries:Connect(cb)
			end,
		},
		Terrain = {
			CountCells = function(self: any): number
				charge(10)
				local voxels = instData[self].voxels
				if not voxels then
					return 0
				end
				local cnt = 0
				for _, entry in voxels do
					if entry.occ > 0 then
						cnt += 1
					end
				end
				return cnt
			end,
			GetCell = function(_self: any, x: any, _y: number?, _z: number?): (any, number)
				charge(10)
				if x ~= nil and not M.isType(x, "Vector3") and type(x) ~= "number" then
					error("invalid argument #1 to 'GetCell' (number or Vector3 expected)", 0)
				end
				return enumLookup("Material", "Air"), 0
			end,
			GetMaterialSlot = function(_self: any, idx: number): (any?, string?, any?)
				charge(10)
				local n = tonumber(idx)
				if n == nil or n < 0 or n > 63 then
					error("Material slot index out of range [0, 63]", 0)
				end
				return nil
			end,
			CopyRegion = function(_self: any, _region: any): any
				charge(25)
				return newInstance("TerrainRegion", true)
			end,
			ReadVoxels = function(self: any, region: any, resolution: number): ({ [any]: any }, { [any]: any })
				charge(25)
				local res = math.max(4, math.floor(tonumber(resolution) or 4))
				if not M.isType(region, "Region3") then
					error("invalid argument #1 to 'ReadVoxels' (Region3 expected)", 0)
				end
				local rData = M.getData(region)
				local c = rData.CFrame.Position
				local sz = rData.Size
				local minX = math.floor((c.X - sz.X * 0.5) / res)
				local minY = math.floor((c.Y - sz.Y * 0.5) / res)
				local minZ = math.floor((c.Z - sz.Z * 0.5) / res)
				local nx = math.max(1, math.round(sz.X / res))
				local ny = math.max(1, math.round(sz.Y / res))
				local nz = math.max(1, math.round(sz.Z / res))
				local voxels = instData[self].voxels or {}
				local air = enumLookup("Material", "Air")
				local mats: { [any]: any } = { Size = M.Vector3.new(nx, ny, nz) }
				local occs: { [any]: any } = { Size = M.Vector3.new(nx, ny, nz) }
				for x = 1, nx do
					local mx: { any } = {}
					local ox: { any } = {}
					for y = 1, ny do
						local my: { any } = {}
						local oy: { any } = {}
						for z = 1, nz do
							local key = `{minX + x - 1},{minY + y - 1},{minZ + z - 1}`
							local cell = voxels[key]
							if cell then
								my[z] = cell.mat
								oy[z] = cell.occ
							else
								my[z] = air
								oy[z] = 0
							end
						end
						mx[y] = my
						ox[y] = oy
					end
					mats[x] = mx
					occs[x] = ox
				end
				return mats, occs
			end,
			WriteVoxels = function(self: any, region: any, resolution: number, materials: { any }, occupancies: { any })
				charge(25)
				local res = math.max(4, math.floor(tonumber(resolution) or 4))
				if not M.isType(region, "Region3") then
					error("invalid argument #1 to 'WriteVoxels' (Region3 expected)", 0)
				end
				local d = instData[self]
				local voxels = d.voxels or {}
				d.voxels = voxels
				local rData = M.getData(region)
				local c = rData.CFrame.Position
				local sz = rData.Size
				local minX = math.floor((c.X - sz.X * 0.5) / res)
				local minY = math.floor((c.Y - sz.Y * 0.5) / res)
				local minZ = math.floor((c.Z - sz.Z * 0.5) / res)
				local air = enumLookup("Material", "Air")
				for x, mx in materials do
					if type(x) == "number" and type(mx) == "table" then
						for y, my in mx do
							if type(y) == "number" and type(my) == "table" then
								for z, mat in my do
									if type(z) == "number" then
										local occ = if occupancies and occupancies[x] and occupancies[x][y] then (tonumber(occupancies[x][y][z]) or 0) else 0
										local key = `{minX + x - 1},{minY + y - 1},{minZ + z - 1}`
										if mat == air or occ <= 0 then
											voxels[key] = nil
										else
											voxels[key] = { mat = mat, occ = math.clamp(occ, 0, 1) }
										end
									end
								end
							end
						end
					end
				end
			end,
			FillBlock = function(self: any, cf: any, size: any, material: any)
				charge(25)
				if not M.isType(cf, "CFrame") or not M.isType(size, "Vector3") then
					return
				end
				local d = instData[self]
				local voxels = d.voxels or {}
				d.voxels = voxels
				local c = cf.Position
				local minX = math.floor((c.X - size.X * 0.5) / 4)
				local minY = math.floor((c.Y - size.Y * 0.5) / 4)
				local minZ = math.floor((c.Z - size.Z * 0.5) / 4)
				local nx = math.max(1, math.round(size.X / 4))
				local ny = math.max(1, math.round(size.Y / 4))
				local nz = math.max(1, math.round(size.Z / 4))
				local air = enumLookup("Material", "Air")
				for x = 0, nx - 1 do
					for y = 0, ny - 1 do
						for z = 0, nz - 1 do
							local key = `{minX + x},{minY + y},{minZ + z}`
							if material == air then
								voxels[key] = nil
							else
								voxels[key] = { mat = material, occ = 1 }
							end
						end
					end
				end
			end,
		},
		Camera = {
			WorldToViewportPoint = function(self: any, worldPos: any): (any, boolean)
				charge(10)
				local d = instData[self]
				local cf = d.props.CFrame
				local vp = d.props.ViewportSize
				local fov = tonumber(d.props.FieldOfView) or 70
				local lp = cf:PointToObjectSpace(worldPos)
				local depth = -lp.Z
				local tanHalf = math.tan(math.rad(fov) * 0.5)
				local aspect = vp.X / math.max(1, vp.Y)
				local denom = if math.abs(depth) < 1e-6 then 1e-6 else depth
				local ndcX = lp.X / (denom * tanHalf * aspect)
				local ndcY = lp.Y / (denom * tanHalf)
				local sx = (ndcX * 0.5 + 0.5) * vp.X
				local sy = (0.5 - ndcY * 0.5) * vp.Y
				local onScreen = depth > 0 and sx >= 0 and sx <= vp.X and sy >= 0 and sy <= vp.Y
				return M.Vector3.new(sx, sy, depth), onScreen
			end,
			WorldToScreenPoint = function(self: any, worldPos: any): (any, boolean)
				return CLASS_METHODS.Camera.WorldToViewportPoint(self, worldPos)
			end,
			ScreenPointToRay = function(self: any, x: number, y: number, depth: number?): any
				charge(10)
				local d = instData[self]
				local cf = d.props.CFrame
				local vp = d.props.ViewportSize
				local fov = tonumber(d.props.FieldOfView) or 70
				local tanHalf = math.tan(math.rad(fov) * 0.5)
				local aspect = vp.X / math.max(1, vp.Y)
				local ndcX = ((tonumber(x) or 0) / math.max(1, vp.X) - 0.5) * 2
				local ndcY = (0.5 - (tonumber(y) or 0) / math.max(1, vp.Y)) * 2
				local localDir = M.Vector3.new(ndcX * tanHalf * aspect, ndcY * tanHalf, -1).Unit
				local worldDir = cf:VectorToWorldSpace(localDir)
				local origin = cf.Position + worldDir * (tonumber(depth) or 0)
				return M.Ray.new(origin, worldDir)
			end,
			ViewportPointToRay = function(self: any, x: number, y: number, depth: number?): any
				return CLASS_METHODS.Camera.ScreenPointToRay(self, x, y, depth)
			end,
			GetRoll = function(): number
				charge(5)
				return 0
			end,
			GetPanSpeed = function(): number
				charge(5)
				return 0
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
					pd.vy = 0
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
					pd.vy = 0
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
		FloatCurve = {
			GetKeys = function(self: any): { any }
				charge(10)
				local d = instData[self]
				return table.clone(d.curveKeys or {})
			end,
			SetKeys = function(self: any, keys: { any }): number
				charge(15)
				local d = instData[self]
				local sorted = floatCurveSortDedupe(keys)
				d.curveKeys = sorted
				d.props.Length = #sorted
				return #sorted
			end,
			GetKeyAtIndex = function(self: any, idx: number): any
				charge(5)
				local keys = instData[self].curveKeys or {}
				if idx < 1 or idx > #keys then
					error("Index out of bounds", 0)
				end
				return keys[idx]
			end,
			InsertKey = function(self: any, key: any): { any }
				charge(10)
				if not M.isType(key, "FloatCurveKey") then
					error("Unable to cast value to FloatCurveKey", 0)
				end
				local d = instData[self]
				local keys = d.curveKeys or {}
				d.curveKeys = keys
				for i, k in keys do
					if k.Time == key.Time then
						keys[i] = key
						d.props.Length = #keys
						return { false, i }
					end
				end
				local insertAt = #keys + 1
				for i, k in keys do
					if key.Time < k.Time then
						insertAt = i
						break
					end
				end
				table.insert(keys, insertAt, key)
				d.props.Length = #keys
				return { true, insertAt }
			end,
			RemoveKeyAtIndex = function(self: any, idx: number, count: number?): number
				charge(10)
				local d = instData[self]
				local keys = d.curveKeys or {}
				local rem = math.min(count or 1, math.max(0, #keys - idx + 1))
				for _ = 1, rem do
					table.remove(keys, idx)
				end
				d.props.Length = #keys
				return rem
			end,
			GetKeyIndicesAtTime = function(self: any, t: number): { number }
				charge(10)
				local keys = instData[self].curveKeys or {}
				local n = #keys
				if n == 0 then
					return {}
				end
				if t < keys[1].Time then
					return { 1 }
				end
				if t > keys[n].Time then
					return { n }
				end
				for i = 1, n do
					if keys[i].Time == t then
						return { i }
					elseif i < n and t > keys[i].Time and t < keys[i + 1].Time then
						return { i, i + 1 }
					end
				end
				return {}
			end,
			GetValueAtTime = function(self: any, t: number): number?
				charge(10)
				local keys = instData[self].curveKeys or {}
				return evalFloatCurve(keys, tonumber(t) or 0)
			end,
		},
		Vector3Curve = {
			X = function(self: any): any
				charge(10)
				local d = instData[self]
				if not d.xCurve then
					local fc = newInstance("FloatCurve", true)
					instData[fc].props.Name = "X"
					d.xCurve = fc
				end
				return d.xCurve
			end,
			Y = function(self: any): any
				charge(10)
				local d = instData[self]
				if not d.yCurve then
					local fc = newInstance("FloatCurve", true)
					instData[fc].props.Name = "Y"
					d.yCurve = fc
				end
				return d.yCurve
			end,
			Z = function(self: any): any
				charge(10)
				local d = instData[self]
				if not d.zCurve then
					local fc = newInstance("FloatCurve", true)
					instData[fc].props.Name = "Z"
					d.zCurve = fc
				end
				return d.zCurve
			end,
			GetValueAtTime = function(self: any, t: number): { any }
				charge(15)
				local d = instData[self]
				local tv = tonumber(t) or 0
				local vx = if d.xCurve then evalFloatCurve(instData[d.xCurve].curveKeys or {}, tv) else nil
				local vy = if d.yCurve then evalFloatCurve(instData[d.yCurve].curveKeys or {}, tv) else nil
				local vz = if d.zCurve then evalFloatCurve(instData[d.zCurve].curveKeys or {}, tv) else nil
				return { vx, vy, vz }
			end,
		},
		Path2D = {
			GetMaxControlPoints = function(): number
				return 50
			end,
			GetControlPoints = function(self: any): { any }
				charge(10)
				return table.clone(instData[self].controlPoints or {})
			end,
			SetControlPoints = function(self: any, cps: { any })
				charge(15)
				local d = instData[self]
				d.controlPoints = table.clone(cps or {})
			end,
			InsertControlPoint = function(self: any, idx: number, cp: any)
				charge(10)
				local d = instData[self]
				local cps = d.controlPoints or {}
				d.controlPoints = cps
				table.insert(cps, idx, cp)
			end,
			UpdateControlPoint = function(self: any, idx: number, cp: any)
				charge(10)
				local d = instData[self]
				local cps = d.controlPoints or {}
				d.controlPoints = cps
				cps[idx] = cp
			end,
			RemoveControlPoint = function(self: any, idx: number)
				charge(10)
				local d = instData[self]
				local cps = d.controlPoints or {}
				table.remove(cps, idx)
			end,
			GetLength = function(self: any): number
				charge(15)
				local d = instData[self]
				local cps = d.controlPoints or {}
				local sx, sy = path2dParentScale(self)
				local _, total = path2dSampleTable(cps, d.props.Closed == true, sx, sy)
				return total
			end,
			GetPositionOnCurve = function(self: any, t: number): any
				charge(15)
				local d = instData[self]
				local cps = d.controlPoints or {}
				local n = #cps
				if n == 0 then return M.UDim2.new() end
				if n == 1 then return cps[1].Position end
				local closed = d.props.Closed == true
				local segCount = if closed then n else (n - 1)
				local clamped = math.clamp(tonumber(t) or 0, 0, 1)
				local scaled = clamped * segCount
				local seg = math.min(segCount, math.max(1, math.floor(scaled) + 1))
				local u = scaled - (seg - 1)
				if clamped >= 1 then seg = segCount; u = 1 end
				local cp0 = cps[seg]
				local cp1 = cps[if seg < n then seg + 1 else 1]
				local xs, xo, ys, yo = evalPath2DSeg(cp0, cp1, u)
				return M.UDim2.new(xs, xo, ys, yo)
			end,
			GetTangentOnCurve = function(self: any, t: number): any
				charge(15)
				local d = instData[self]
				local cps = d.controlPoints or {}
				local n = #cps
				if n < 2 then return M.Vector2.zero end
				local closed = d.props.Closed == true
				local segCount = if closed then n else (n - 1)
				local clamped = math.clamp(tonumber(t) or 0, 0, 1)
				local scaled = clamped * segCount
				local seg = math.min(segCount, math.max(1, math.floor(scaled) + 1))
				local u = scaled - (seg - 1)
				if clamped >= 1 then seg = segCount; u = 1 end
				local cp0 = cps[seg]
				local cp1 = cps[if seg < n then seg + 1 else 1]
				local sx, sy = path2dParentScale(self)
				local _, _, _, _, dx, dy = evalPath2DSeg(cp0, cp1, u, sx, sy)
				local mag = math.sqrt(dx * dx + dy * dy)
				if mag <= 1e-9 then return M.Vector2.zero end
				return M.Vector2.new(dx / mag, dy / mag)
			end,
			GetPositionOnCurveArcLength = function(self: any, t: number): any
				charge(15)
				local d = instData[self]
				local cps = d.controlPoints or {}
				local n = #cps
				if n == 0 then return M.UDim2.new() end
				if n == 1 then return cps[1].Position end
				local closed = d.props.Closed == true
				local sx, sy = path2dParentScale(self)
				local cumLen, total, segCount = path2dSampleTable(cps, closed, sx, sy)
				local clamped = math.clamp(tonumber(t) or 0, 0, 1)
				local target = clamped * total
				local stepsPerSeg = PATH2D_STEPS_PER_SEG
				local paramT = clamped
				if total > 0 then
					for idx = 1, #cumLen - 1 do
						if target <= cumLen[idx + 1] or idx == #cumLen - 1 then
							local segLen = cumLen[idx + 1] - cumLen[idx]
							local frac = if segLen > 0 then (target - cumLen[idx]) / segLen else 0
							paramT = ((idx - 1) + frac) / (segCount * stepsPerSeg)
							break
						end
					end
				end
				local scaled = paramT * segCount
				local seg = math.min(segCount, math.max(1, math.floor(scaled) + 1))
				local u = scaled - (seg - 1)
				if paramT >= 1 then seg = segCount; u = 1 end
				local cp0 = cps[seg]
				local cp1 = cps[if seg < n then seg + 1 else 1]
				local xs, xo, ys, yo = evalPath2DSeg(cp0, cp1, u)
				return M.UDim2.new(xs, xo, ys, yo)
			end,
			GetTangentOnCurveArcLength = function(self: any, t: number): any
				charge(15)
				local d = instData[self]
				local cps = d.controlPoints or {}
				local n = #cps
				if n < 2 then return M.Vector2.zero end
				local closed = d.props.Closed == true
				local sx, sy = path2dParentScale(self)
				local cumLen, total, segCount = path2dSampleTable(cps, closed, sx, sy)
				local clamped = math.clamp(tonumber(t) or 0, 0, 1)
				local target = clamped * total
				local stepsPerSeg = PATH2D_STEPS_PER_SEG
				local paramT = clamped
				if total > 0 then
					for idx = 1, #cumLen - 1 do
						if target <= cumLen[idx + 1] or idx == #cumLen - 1 then
							local segLen = cumLen[idx + 1] - cumLen[idx]
							local frac = if segLen > 0 then (target - cumLen[idx]) / segLen else 0
							paramT = ((idx - 1) + frac) / (segCount * stepsPerSeg)
							break
						end
					end
				end
				local scaled = paramT * segCount
				local seg = math.min(segCount, math.max(1, math.floor(scaled) + 1))
				local u = scaled - (seg - 1)
				if paramT >= 1 then seg = segCount; u = 1 end
				local cp0 = cps[seg]
				local cp1 = cps[if seg < n then seg + 1 else 1]
				local _, _, _, _, dx, dy = evalPath2DSeg(cp0, cp1, u, sx, sy)
				local mag = math.sqrt(dx * dx + dy * dy)
				if mag <= 1e-9 then return M.Vector2.zero end
				return M.Vector2.new(dx / mag, dy / mag)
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
				local d = instData[self]
				d._state = state
				if state == enumLookup("HumanoidStateType", "Jumping") then
					local char = d.props.Parent
					if char and instData[char] then
						local hrp = findChild(char, "HumanoidRootPart", false) or instData[char].props.PrimaryPart
						if hrp and instData[hrp] then
							local jp = tonumber(d.props.JumpPower) or 50
							instData[hrp].vy = math.max(25, jp)
						end
					end
					fireSignal(d.signals.Jumping, true)
					fireSignal(d.signals.StateChanged, enumLookup("HumanoidStateType", "Running"), state)
				end
			end,
			GetState = function(self: any): any
				charge(10)
				return instData[self]._state or enumLookup("HumanoidStateType", "Running")
			end,
			EquipTool = function(self: any, tool: any)
				charge(15)
				if proxyTypes[tool] ~= "Instance" or not DEFAULTS.isA(instData[tool].className, "Tool") then
					error("invalid argument #1 to 'EquipTool' (Tool expected)", 0)
				end
				local d = instData[self]
				local char = d.props.Parent
				if not char or not instData[char] then
					return
				end
				local ownerPlayer: any = nil
				local bp: any = nil
				local pSvc = serviceCache["Players"]
				if pSvc and instData[pSvc] then
					for _, pc in instData[pSvc].children do
						if instData[pc].className == "Player" and instData[pc].props.Character == char then
							ownerPlayer = pc
							bp = findChild(pc, "Backpack", false)
							break
						end
					end
				end
				for _, ch in table.clone(instData[char].children) do
					if ch ~= tool and DEFAULTS.isA(instData[ch].className, "Tool") then
						setParentInternal(ch, bp, true)
						fireSignal(instData[ch].signals.Unequipped)
					end
				end
				setParentInternal(tool, char, true)
				local mouseArg = if ownerPlayer and instData[ownerPlayer] then instData[ownerPlayer].mouse else nil
				fireSignal(instData[tool].signals.Equipped, mouseArg)
			end,
			UnequipTools = function(self: any)
				charge(15)
				local d = instData[self]
				local char = d.props.Parent
				if not char or not instData[char] then
					return
				end
				local bp: any = nil
				local pSvc = serviceCache["Players"]
				if pSvc and instData[pSvc] then
					for _, pc in instData[pSvc].children do
						if instData[pc].className == "Player" and instData[pc].props.Character == char then
							bp = findChild(pc, "Backpack", false)
							break
						end
					end
				end
				for _, ch in table.clone(instData[char].children) do
					if DEFAULTS.isA(instData[ch].className, "Tool") then
						setParentInternal(ch, bp, true)
						fireSignal(instData[ch].signals.Unequipped)
					end
				end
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
				local n = select("#", ...)
				local args = table.create(n)
				for i = 1, n do
					args[i] = rbxBindableClone((select(i, ...)))
				end
				fireSignal(instData[self].signals.Event, table.unpack(args, 1, n))
			end,
		},
		BindableFunction = {
			Invoke = function(self: any, ...: any): ...any
				charge(20)
				ev("call", `{label(self)}:Invoke({fmtArgs(...)})`)
				local n = select("#", ...)
				local args = table.create(n)
				for i = 1, n do
					args[i] = rbxBindableClone((select(i, ...)))
				end
				local cb: any = instData[self].props.OnInvoke
				if type(cb) == "function" then
					return (cb :: (...any) -> ...any)(table.unpack(args, 1, n))
				end
				return nil
			end,
		},
		Player = {
			GetNetworkPing = function(_self: any): number
				charge(10)
				return 0.025 + ((os.clock() * 1000) % 7) * 0.001
			end,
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
			GetFriendsOnline = function(_self: any, _maxFriends: number?): { any }
				charge(15)
				return {}
			end,
			GetFriendsInServerAsync = function(_self: any): { any }
				charge(15)
				return {}
			end,
		},
		Path = {
			ComputeAsync = function(self: any, startPos: any, endPos: any)
				charge(20)
				local d = instData[self]
				d.props.Status = enumLookup("PathStatus", "Success")
				d._waypoints = { M.PathWaypoint.new(startPos), M.PathWaypoint.new(endPos) }
			end,
			GetWaypoints = function(self: any): { any }
				charge(10)
				return table.clone(instData[self]._waypoints or {})
			end,
			CheckOcclusionAsync = function(): number
				charge(10)
				return -1
			end,
		},
		WorldRoot = {
			Raycast = function(self: any, origin: any, dir: any, params: any?): any
				charge(25)
				if params ~= nil then
					ev("call", `{label(self)}:Raycast({fmtval(origin)}, {fmtval(dir)}, {fmtval(params)})`)
				else
					ev("call", `{label(self)}:Raycast({fmtval(origin)}, {fmtval(dir)})`)
				end
				return worldRaycastImpl(origin, dir, params, nil, nil, self)
			end,
			Blockcast = function(self: any, cf: any, size: any, dir: any, params: any?): any
				charge(25)
				ev("call", `{label(self)}:Blockcast({fmtval(cf)}, {fmtval(size)}, {fmtval(dir)})`)
				if not M.isType(cf, "CFrame") or not M.isType(size, "Vector3") then
					return nil
				end
				return worldRaycastImpl(cf.Position, dir, params, M.Vector3.new(size.X * 0.5, size.Y * 0.5, size.Z * 0.5), nil, self)
			end,
			Spherecast = function(self: any, pos: any, radius: number, dir: any, params: any?): any
				charge(25)
				ev("call", `{label(self)}:Spherecast({fmtval(pos)}, {fmtval(radius)}, {fmtval(dir)})`)
				local r = math.max(0, tonumber(radius) or 0)
				return worldRaycastImpl(pos, dir, params, M.Vector3.new(r, r, r), nil, self)
			end,
			Shapecast = function(self: any, part: any, dir: any, params: any?): any
				charge(25)
				ev("call", `{label(self)}:Shapecast({fmtval(part)}, {fmtval(dir)})`)
				if proxyTypes[part] ~= "Instance" or not instData[part] then
					return nil
				end
				local pd = instData[part]
				local pos = pd.props.Position
				local sz = pd.props.Size
				local expand = if M.isType(sz, "Vector3") then M.Vector3.new(sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5) else M.Vector3.zero
				return worldRaycastImpl(pos, dir, params, expand, part, self)
			end,
			GetPartBoundsInBox = function(self: any, cf: any, size: any, params: any?): { any }
				charge(25)
				ev("call", `{label(self)}:GetPartBoundsInBox({fmtval(cf)}, {fmtval(size)})`)
				if not M.isType(cf, "CFrame") or not M.isType(size, "Vector3") then
					return {}
				end
				local c = cf.Position
				local hx, hy, hz = math.abs(size.X) * 0.5, math.abs(size.Y) * 0.5, math.abs(size.Z) * 0.5
				return worldPartsInAABB(c.X - hx, c.Y - hy, c.Z - hz, c.X + hx, c.Y + hy, c.Z + hz, params, nil, self)
			end,
			GetPartBoundsInRadius = function(self: any, pos: any, radius: number, params: any?): { any }
				charge(25)
				ev("call", `{label(self)}:GetPartBoundsInRadius({fmtval(pos)}, {fmtval(radius)})`)
				if not M.isType(pos, "Vector3") then
					return {}
				end
				local r = math.max(0, tonumber(radius) or 0)
				local cands = worldPartsInAABB(pos.X - r, pos.Y - r, pos.Z - r, pos.X + r, pos.Y + r, pos.Z + r, nil, nil, self)
				local out: { any } = {}
				local pd = if params then M.getData(params) else nil
				local maxParts = if pd and type(pd.MaxParts) == "number" and pd.MaxParts > 0 then pd.MaxParts else math.huge
				for _, inst in cands do
					local d = instData[inst]
					if partPassesParams(inst, d, params) then
						local ax0, ay0, az0, ax1, ay1, az1 = partAABBWorld(d)
						local cx = math.clamp(pos.X, ax0, ax1) - pos.X
						local cy = math.clamp(pos.Y, ay0, ay1) - pos.Y
						local cz = math.clamp(pos.Z, az0, az1) - pos.Z
						if cx * cx + cy * cy + cz * cz <= r * r then
							table.insert(out, inst)
							if #out >= maxParts then
								break
							end
						end
					end
				end
				return out
			end,
			GetPartsInPart = function(self: any, part: any, params: any?): { any }
				charge(25)
				ev("call", `{label(self)}:GetPartsInPart({fmtval(part)})`)
				if proxyTypes[part] ~= "Instance" or not instData[part] then
					return {}
				end
				local x0, y0, z0, x1, y1, z1 = partAABBWorld(instData[part])
				return worldPartsInAABB(x0, y0, z0, x1, y1, z1, params, part, self)
			end,
			ArePartsTouchingOthers = function(self: any, parts: { any }, overlapIgnored: number?): boolean
				charge(20)
				if type(parts) ~= "table" then
					return false
				end
				local eps = tonumber(overlapIgnored) or 0
				local inSet: { [any]: boolean } = {}
				for _, p in parts do
					inSet[p] = true
				end
				for _, p in parts do
					local pd = instData[p]
					if pd and not pd.destroyed and DEFAULTS.isA(pd.className, "BasePart") and isAncestorOf(self, p) then
						local x0, y0, z0, x1, y1, z1 = partAABBWorld(pd)
						local hits = worldPartsInAABB(x0 + eps, y0 + eps, z0 + eps, x1 - eps, y1 - eps, z1 - eps, nil, p, self)
						for _, h in hits do
							if not inSet[h] then
								return true
							end
						end
					end
				end
				return false
			end,
			FindPartOnRay = function(self: any, ray: any, ignoreInst: any?, _terrainCellsAreCubes: boolean?, _ignoreWater: boolean?): (any, any, any, any)
				charge(25)
				ev("call", `{label(self)}:FindPartOnRay({fmtval(ray)})`)
				if not M.isType(ray, "Ray") then
					return nil, M.Vector3.zero, M.Vector3.yAxis, enumLookup("Material", "Air")
				end
				local rp = M.RaycastParams.new()
				if ignoreInst ~= nil then
					rp.FilterDescendantsInstances = { ignoreInst }
				end
				local res = worldRaycastImpl(ray.Origin, ray.Direction, rp, nil, nil, self)
				if res then
					return res.Instance, res.Position, res.Normal, res.Material
				end
				return nil, ray.Origin + ray.Direction, M.Vector3.yAxis, enumLookup("Material", "Air")
			end,
			FindPartOnRayWithIgnoreList = function(self: any, ray: any, ignoreList: { any }?): (any, any, any, any)
				charge(25)
				if not M.isType(ray, "Ray") then
					return nil, M.Vector3.zero, M.Vector3.yAxis, enumLookup("Material", "Air")
				end
				local rp = M.RaycastParams.new()
				rp.FilterType = enumLookup("RaycastFilterType", "Exclude")
				if type(ignoreList) == "table" then
					rp.FilterDescendantsInstances = ignoreList
				end
				local res = worldRaycastImpl(ray.Origin, ray.Direction, rp, nil, nil, self)
				if res then
					return res.Instance, res.Position, res.Normal, res.Material
				end
				return nil, ray.Origin + ray.Direction, M.Vector3.yAxis, enumLookup("Material", "Air")
			end,
			FindPartOnRayWithWhitelist = function(self: any, ray: any, whitelist: { any }?): (any, any, any, any)
				charge(25)
				if not M.isType(ray, "Ray") then
					return nil, M.Vector3.zero, M.Vector3.yAxis, enumLookup("Material", "Air")
				end
				local rp = M.RaycastParams.new()
				rp.FilterType = enumLookup("RaycastFilterType", "Include")
				if type(whitelist) == "table" then
					rp.FilterDescendantsInstances = whitelist
				end
				local res = worldRaycastImpl(ray.Origin, ray.Direction, rp, nil, nil, self)
				if res then
					return res.Instance, res.Position, res.Normal, res.Material
				end
				return nil, ray.Origin + ray.Direction, M.Vector3.yAxis, enumLookup("Material", "Air")
			end,
		},
		Pose = {
			AddSubPose = function(self: any, sub: any)
				charge(10)
				local d = instData[self]
				local sp = d._subPoses or {}
				d._subPoses = sp
				table.insert(sp, sub)
			end,
			RemoveSubPose = function(self: any, sub: any)
				charge(10)
				local sp = instData[self]._subPoses
				if sp then
					for i, v in sp do
						if v == sub then
							table.remove(sp, i)
							break
						end
					end
				end
			end,
			GetSubPoses = function(self: any): { any }
				charge(10)
				return table.clone(instData[self]._subPoses or {})
			end,
		},
		MarkerCurve = {
			InsertMarkerAtTime = function(self: any, timeVal: number, markerVal: any): { number }
				charge(10)
				local t = tonumber(timeVal) or 0
				local d = instData[self]
				local ms: { { Time: number, Value: string } } = d._markers or {}
				d._markers = ms
				local entry = { Time = t, Value = tostring(markerVal) }
				local idx = #ms + 1
				for i, m in ms do
					if t < m.Time then
						idx = i
						break
					end
				end
				table.insert(ms, idx, entry)
				d.props.Length = #ms
				return { idx }
			end,
			RemoveMarkerAtIndex = function(self: any, startIdx: number, count: number?)
				charge(10)
				local d = instData[self]
				local ms = d._markers
				if not ms then
					return
				end
				local n = count or 1
				for _ = 1, n do
					if startIdx >= 1 and startIdx <= #ms then
						table.remove(ms, startIdx)
					end
				end
				d.props.Length = #ms
			end,
			GetMarkers = function(self: any): { { Time: number, Value: string } }
				charge(10)
				local ms = instData[self]._markers or {}
				local out: { { Time: number, Value: string } } = {}
				for _, m in ms do
					table.insert(out, { Time = m.Time, Value = m.Value })
				end
				return out
			end,
			GetMarkerAtIndex = function(self: any, idx: number): { Time: number, Value: string }
				charge(10)
				local ms = instData[self]._markers or {}
				local m = ms[idx]
				if not m then
					error("Index out of range", 0)
				end
				return { Time = m.Time, Value = m.Value }
			end,
		},
		Keyframe = {
			AddMarker = function(self: any, marker: any)
				charge(10)
				if proxyTypes[marker] ~= "Instance" or not DEFAULTS.isA(instData[marker].className, "KeyframeMarker") then
					error("invalid argument #1 to 'AddMarker' (KeyframeMarker expected)", 0)
				end
				setParentInternal(marker, self, true)
			end,
			RemoveMarker = function(self: any, marker: any)
				charge(10)
				if proxyTypes[marker] == "Instance" and instData[marker].props.Parent == self then
					setParentInternal(marker, nil, true)
				end
			end,
			GetMarkers = function(self: any): { any }
				charge(10)
				local out: { any } = {}
				for _, ch in instData[self].children do
					if DEFAULTS.isA(instData[ch].className, "KeyframeMarker") then
						table.insert(out, ch)
					end
				end
				return out
			end,
			AddPose = function(self: any, pose: any)
				charge(10)
				if proxyTypes[pose] ~= "Instance" or not DEFAULTS.isA(instData[pose].className, "PoseBase") then
					error("invalid argument #1 to 'AddPose' (PoseBase expected)", 0)
				end
				setParentInternal(pose, self, true)
			end,
			RemovePose = function(self: any, pose: any)
				charge(10)
				if proxyTypes[pose] == "Instance" and instData[pose].props.Parent == self then
					setParentInternal(pose, nil, true)
				end
			end,
			GetPoses = function(self: any): { any }
				charge(10)
				local out: { any } = {}
				for _, ch in instData[self].children do
					if DEFAULTS.isA(instData[ch].className, "PoseBase") then
						table.insert(out, ch)
					end
				end
				return out
			end,
		},
		KeyframeSequence = {
			AddKeyframe = function(self: any, kf: any)
				charge(10)
				if proxyTypes[kf] ~= "Instance" or not DEFAULTS.isA(instData[kf].className, "Keyframe") then
					error("invalid argument #1 to 'AddKeyframe' (Keyframe expected)", 0)
				end
				setParentInternal(kf, self, true)
			end,
			RemoveKeyframe = function(self: any, kf: any)
				charge(10)
				if proxyTypes[kf] == "Instance" and instData[kf].props.Parent == self then
					setParentInternal(kf, nil, true)
				end
			end,
			GetKeyframes = function(self: any): { any }
				charge(10)
				local out: { any } = {}
				for _, ch in instData[self].children do
					if DEFAULTS.isA(instData[ch].className, "Keyframe") then
						table.insert(out, ch)
					end
				end
				return out
			end,
		},
		RotationCurve = {
			GetKeys = function(self: any): { any }
				charge(10)
				return table.clone(instData[self]._keys or {})
			end,
			SetKeys = function(self: any, keys: { any })
				charge(10)
				local d = instData[self]
				local copy = if type(keys) == "table" then table.clone(keys) else {}
				d._keys = copy
				d.props.Length = #copy
			end,
		},
		ParticleEmitter = {
			Emit = function(self: any, particleCount: number?)
				charge(10)
				ev("call", `{label(self)}:Emit({if particleCount ~= nil then fmtNumber(tonumber(particleCount) or 16) else ""})`)
			end,
			Clear = function(self: any)
				charge(10)
				ev("call", `{label(self)}:Clear()`)
			end,
		},
		EditableMesh = {
			AddVertex = function(self: any, pos: any): number
				charge(10)
				if not M.isType(pos, "Vector3") then
					error("invalid argument #1 to 'AddVertex' (Vector3 expected)", 0)
				end
				local d = instData[self]
				local verts = d._verts or {}
				d._verts = verts
				local id = #verts + 1
				verts[id] = pos
				return id
			end,
			GetPosition = function(self: any, vid: number): any
				charge(10)
				local verts = instData[self]._verts or {}
				return verts[vid] or M.Vector3.zero
			end,
			SetPosition = function(self: any, vid: number, pos: any)
				charge(10)
				local verts = instData[self]._verts
				if verts and verts[vid] then
					verts[vid] = pos
				end
			end,
			GetVertices = function(self: any): { number }
				charge(10)
				local verts = instData[self]._verts or {}
				local out: { number } = {}
				for i = 1, #verts do
					table.insert(out, i)
				end
				return out
			end,
		},
		DataStoreSetOptions = {
			SetMetadata = function(self: any, tbl: { [any]: any })
				charge(10)
				if type(tbl) ~= "table" then
					error("Metadata must be a table", 0)
				end
				instData[self]._metadata = rbxDeepCopyMeta(tbl)
			end,
			GetMetadata = function(self: any): { [any]: any }
				charge(10)
				return rbxDeepCopyMeta(instData[self]._metadata or {})
			end,
		},
		DataStoreIncrementOptions = {
			SetMetadata = function(self: any, tbl: { [any]: any })
				charge(10)
				if type(tbl) ~= "table" then
					error("Metadata must be a table", 0)
				end
				instData[self]._metadata = rbxDeepCopyMeta(tbl)
			end,
			GetMetadata = function(self: any): { [any]: any }
				charge(10)
				return rbxDeepCopyMeta(instData[self]._metadata or {})
			end,
		},
		LocalizationTable = {
			SetEntries = function(self: any, entries: { any })
				charge(15)
				local d = instData[self]
				local stored: { any } = {}
				if type(entries) == "table" then
					for _, e in entries do
						if type(e) == "table" then
							local vals: { [string]: string } = {}
							if type(e.Values) == "table" then
								for loc, txt in e.Values do
									vals[string.lower(tostring(loc))] = tostring(txt)
								end
							end
							table.insert(stored, {
								Key = tostring(e.Key or ""),
								Source = tostring(e.Source or ""),
								Context = tostring(e.Context or ""),
								Example = tostring(e.Example or ""),
								Values = vals,
							})
						end
					end
				end
				d._entries = stored
			end,
			GetEntries = function(self: any): { any }
				charge(10)
				return table.clone(instData[self]._entries or {})
			end,
			RemoveEntryValue = function(self: any, key: string, source: string, context: string, localeId: string)
				charge(10)
				local entries = instData[self]._entries or {}
				local lowLoc = string.lower(tostring(localeId))
				for _, e in entries do
					if e.Key == tostring(key) and e.Source == tostring(source) and e.Context == tostring(context) then
						e.Values[lowLoc] = nil
					end
				end
			end,
			GetTranslator = function(self: any, localeId: string?): any
				charge(15)
				local tr = newInstance("Translator", true)
				local td = instData[tr]
				td.props.LocaleId = tostring(localeId or instData[self].props.SourceLocaleId or "en-us")
				td._table = self
				return tr
			end,
		},
		Translator = {
			FormatByKey = function(self: any, key: string, args: { [any]: any }?): string
				charge(10)
				local td = instData[self]
				local lt = td._table
				local entries = if lt and instData[lt] then (instData[lt]._entries or {}) else {}
				local lowLoc = string.lower(tostring(td.props.LocaleId or "en-us"))
				local foundEntry: any = nil
				for _, e in entries do
					if e.Key == tostring(key) then
						foundEntry = e
						break
					end
				end
				if not foundEntry then
					error(`No localization entry for key '{tostring(key)}'`, 0)
				end
				local tpl = foundEntry.Values[lowLoc]
				if tpl == nil then
					error(`Missing translation for key '{tostring(key)}' in locale '{lowLoc}'`, 0)
				end
				local argTbl: { [any]: any } = if type(args) == "table" then args else {}
				local missingPlaceholder: string? = nil
				local res = string.gsub(tpl, "{([%w_]+)}", function(ph: string): string
					local idx = tonumber(ph)
					local v = if idx ~= nil then argTbl[idx] else argTbl[ph]
					if v == nil then
						missingPlaceholder = ph
						return "{" .. ph .. "}"
					end
					return tostring(v)
				end)
				if missingPlaceholder ~= nil then
					error(`Missing argument '{missingPlaceholder :: string}' for key '{tostring(key)}'`, 0)
				end
				return res
			end,
		},
		Tween = {
			Play = function(self: any)
				charge(20)
				ev("call", `{label(self)}:Play()`)
				local d = instData[self]
				local ti = d.props.TweenInfo
				local dur = if M.isType(ti, "TweenInfo") then tonumber(ti.Time) or 0 else 0
				if hasPendingTasks == nil or dur <= 0 then
					d.props.PlaybackState = enumLookup("PlaybackState", "Playing")
					if d.tweenTarget and d.tweenGoals then
						local td = instData[d.tweenTarget]
						if td and not td.destroyed then
							local startProps: { [string]: any } = {}
							applyTweenGoalsAtAlpha(td, startProps, d.tweenGoals, 1)
						end
					end
					d.props.PlaybackState = enumLookup("PlaybackState", "Completed")
					fireSignal(d.signals.Completed, d.props.PlaybackState)
					return
				end
				d.props.PlaybackState = enumLookup("PlaybackState", "Playing")
				local startProps: { [string]: any } = {}
				if d.tweenTarget and d.tweenGoals then
					local td = instData[d.tweenTarget]
					if td and not td.destroyed then
						for k in d.tweenGoals do
							startProps[k] = td.props[k]
						end
					end
				end
				d.tweenStart = startProps
				d.tweenElapsed = 0
				d.tweenActive = true
				local already = false
				for _, tw in activeTweens do
					if tw == self then
						already = true
						break
					end
				end
				if not already then
					table.insert(activeTweens, self)
				end
			end,
			Pause = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Pause()`)
				local d = instData[self]
				d.tweenActive = false
				d.props.PlaybackState = enumLookup("PlaybackState", "Paused")
			end,
			Cancel = function(self: any)
				charge(15)
				ev("call", `{label(self)}:Cancel()`)
				local d = instData[self]
				d.tweenActive = false
				for i, tw in activeTweens do
					if tw == self then
						table.remove(activeTweens, i)
						break
					end
				end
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
	-- ========================================================================
	-- Instance metatable & virtual metatable
	-- ========================================================================
	computeGuiLayout = function(inst: any): (any, any)
		local d = instData[inst]
		if not d then
			return M.Vector2.zero, M.Vector2.new(1920, 1080)
		end
		if DEFAULTS.isA(d.className, "LayerCollector") then
			local vp = if camObj and instData[camObj] then instData[camObj].props.ViewportSize else M.Vector2.new(1920, 1080)
			if M.isType(vp, "Vector2") then
				return M.Vector2.zero, vp
			end
			return M.Vector2.zero, M.Vector2.new(1920, 1080)
		end
		local parentPos = M.Vector2.zero
		local parentSize = M.Vector2.new(1920, 1080)
		local p = d.props.Parent
		if p and instData[p] and DEFAULTS.isA(instData[p].className, "GuiBase2d") then
			parentPos, parentSize = computeGuiLayout(p)
		elseif not p or not DEFAULTS.isA(instData[p].className, "GuiBase2d") then
			return d.props.AbsolutePosition or M.Vector2.zero, d.props.AbsoluteSize or M.Vector2.zero
		end
		local sz = d.props.Size
		local pos = d.props.Position
		local ap = d.props.AnchorPoint
		local w = if M.isType(sz, "UDim2") then (parentSize.X * sz.X.Scale + sz.X.Offset) else 0
		local h = if M.isType(sz, "UDim2") then (parentSize.Y * sz.Y.Scale + sz.Y.Offset) else 0
		local apx = if M.isType(ap, "Vector2") then ap.X else 0
		local apy = if M.isType(ap, "Vector2") then ap.Y else 0
		local px = parentPos.X + (if M.isType(pos, "UDim2") then (parentSize.X * pos.X.Scale + pos.X.Offset) else 0) - w * apx
		local py = parentPos.Y + (if M.isType(pos, "UDim2") then (parentSize.Y * pos.Y.Scale + pos.Y.Offset) else 0) - h * apy
		return M.Vector2.new(px, py), M.Vector2.new(w, h)
	end

	local function rawIndexFn(self: any, k: any): any
		charge(20)
		if type(k) ~= "string" then
			return nil
		end
		local d = instData[self]
		local props = d.props
		if k == "Parent" then
			return props.Parent
		end
		if d.className == "DataModel" and k == "workspace" then
			return workspaceObj
		end
		if d.className == "Camera" then
			if k == "focus" then
				return props.Focus
			elseif k == "CoordinateFrame" then
				return props.CFrame
			end
		end
		if (k == "AbsoluteSize" or k == "AbsolutePosition") and DEFAULTS.isA(d.className, "GuiBase2d") then
			local absPos, absSize = computeGuiLayout(self)
			return if k == "AbsoluteSize" then absSize else absPos
		end
		if (k == "AssemblyCenterOfMass" or k == "AssemblyMass") and DEFAULTS.isA(d.className, "BasePart") then
			if k == "AssemblyCenterOfMass" then
				return props.Position or M.Vector3.zero
			end
			return CLASS_METHODS.BasePart.GetMass(self)
		end
		if d.className == "Attachment" and (k == "WorldCFrame" or k == "WorldPosition" or k == "WorldAxis" or k == "WorldSecondaryAxis") then
			local wcf = computeAttachmentWorldCF(self)
			if k == "WorldCFrame" then
				return wcf
			elseif k == "WorldPosition" then
				return wcf.Position
			elseif k == "WorldAxis" then
				return wcf.XVector
			else
				return wcf.YVector
			end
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
		if (strictMembers or d.className == "DebugSettings") and not setupPhase then
			if DEFAULTS.hasNullableProp(d.className, k) then
				return nil
			end
			error(`{k} is not a valid member of {d.className} "{UNIVERSAL.GetFullName(self)}"`, 0)
		end
		recordUnknown(`{d.className}.{k}`)
		return nil
	end

	local STRICT_PROP_TYPES: { [string]: boolean } = {
		Vector3 = true,
		Vector2 = true,
		CFrame = true,
		Color3 = true,
		BrickColor = true,
		UDim2 = true,
		UDim = true,
		Rect = true,
		NumberRange = true,
		NumberSequence = true,
		ColorSequence = true,
		Font = true,
		boolean = true,
		number = true,
		string = true,
	}

	local function rawNewindexFn(self: any, k: any, v: any)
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
		if d.className == "Camera" then
			if keyStr == "focus" then
				keyStr = "Focus"
			elseif keyStr == "CoordinateFrame" then
				keyStr = "CFrame"
			end
		end
		local existing = props[keyStr]
		if strictMembers and not setupPhase and existing == nil and not UNIVERSAL[keyStr] and not hasClassSignal(d.className, keyStr) and not lookupClassMethod(d.className, keyStr) and not (d.methods and d.methods[keyStr]) and not DEFAULTS.hasNullableProp(d.className, keyStr) then
			error(`{keyStr} is not a valid member of {d.className} "{UNIVERSAL.GetFullName(self)}"`, 0)
		end
		if d.className == "Sound" and keyStr == "IsPlaying" then
			error("Unable to assign property IsPlaying. Property is read only", 0)
		end
		if not setupPhase and existing ~= nil then
			local expType = proxyTypes[existing] or typeof(existing)
			local gotType = proxyTypes[v] or typeof(v)
			if STRICT_PROP_TYPES[expType] and gotType ~= expType then
				error(`Unable to assign property {keyStr}. {expType} expected, got {gotType}`, 0)
			elseif expType == "Instance" and v ~= nil and gotType ~= "Instance" then
				error(`Unable to assign property {keyStr}. Instance expected, got {gotType}`, 0)
			end
		end

		-- Property clamping / coercion for Roblox fidelity
		if d.className == "IntValue" and keyStr == "Value" and type(v) == "number" then
			v = if v >= 0 then math.floor(v) else math.ceil(v)
		elseif d.className == "Sound" and keyStr == "Volume" and type(v) == "number" then
			v = math.clamp(v, 0, 10)
		elseif d.className == "EqualizerSoundEffect" and (keyStr == "HighGain" or keyStr == "MidGain" or keyStr == "LowGain") and type(v) == "number" then
			v = math.clamp(v, -80, 10)
		elseif DEFAULTS.isA(d.className, "BasePart") and keyStr == "Size" and M.isType(v, "Vector3") then
			if v.X < 0.001 or v.Y < 0.001 or v.Z < 0.001 then
				internalDepth += 1
				v = M.Vector3.new(math.max(0.001, v.X), math.max(0.001, v.Y), math.max(0.001, v.Z))
				internalDepth -= 1
			end
		end

		-- Property syncing for Roblox fidelity
		if DEFAULTS.isA(d.className, "BasePart") or d.className == "Attachment" then
			if d.className == "Attachment" and keyStr == "WorldPosition" and M.isType(v, "Vector3") then
				local pcf = computeAttachmentParentWorldCF(self)
				local loc = pcf:PointToObjectSpace(v)
				local curCF = props.CFrame
				if M.isType(curCF, "CFrame") then
					local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = curCF:GetComponents()
					props.CFrame = M.CFrame.new(loc.X, loc.Y, loc.Z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
				end
				props.Position = loc
				if not setupPhase then d.modifiedProps["Position"] = true end
				ev("set", `{label(self)}.{keyStr} = {fmtval(v)}`)
				fireSignal(d.signals.Changed, keyStr)
				fireSignal(d.propSignals[keyStr])
				return
			elseif d.className == "Attachment" and keyStr == "WorldCFrame" and M.isType(v, "CFrame") then
				local pcf = computeAttachmentParentWorldCF(self)
				local lcf = pcf:Inverse() * v
				props.CFrame = lcf
				props.Position = lcf.Position
				props.Axis = lcf.XVector
				props.SecondaryAxis = lcf.YVector
				local rx, ry, rz = lcf:ToEulerAnglesYXZ()
				props.Orientation = M.Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz))
				local ex, ey, ez = lcf:ToEulerAnglesXYZ()
				props.Rotation = M.Vector3.new(math.deg(ex), math.deg(ey), math.deg(ez))
				if not setupPhase then d.modifiedProps["CFrame"] = true end
				ev("set", `{label(self)}.{keyStr} = {fmtval(v)}`)
				fireSignal(d.signals.Changed, keyStr)
				fireSignal(d.propSignals[keyStr])
				return
			elseif d.className == "Attachment" and (keyStr == "Axis" or keyStr == "SecondaryAxis") and M.isType(v, "Vector3") then
				local pos = props.Position or M.Vector3.zero
				local xAxis: any
				local yAxis: any
				if keyStr == "Axis" then
					xAxis = if v.Magnitude > 1e-8 then v.Unit else M.Vector3.new(1, 0, 0)
					local curSec = props.SecondaryAxis or M.Vector3.new(0, 1, 0)
					local proj = curSec - xAxis * xAxis:Dot(curSec)
					if proj.Magnitude < 1e-6 then
						local fallback = if math.abs(xAxis.Y) < 0.9 then M.Vector3.new(0, 1, 0) else M.Vector3.new(0, 0, 1)
						proj = fallback - xAxis * xAxis:Dot(fallback)
					end
					yAxis = proj.Unit
				else
					yAxis = if v.Magnitude > 1e-8 then v.Unit else M.Vector3.new(0, 1, 0)
					local curAx = props.Axis or M.Vector3.new(1, 0, 0)
					local proj = curAx - yAxis * yAxis:Dot(curAx)
					if proj.Magnitude < 1e-6 then
						local fallback = if math.abs(yAxis.X) < 0.9 then M.Vector3.new(1, 0, 0) else M.Vector3.new(0, 0, 1)
						proj = fallback - yAxis * yAxis:Dot(fallback)
					end
					xAxis = proj.Unit
				end
				local zAxis = xAxis:Cross(yAxis)
				local newCF = M.CFrame.fromMatrix(pos, xAxis, yAxis, zAxis)
				props.CFrame = newCF
				props.Axis = xAxis
				props.SecondaryAxis = yAxis
				local rx, ry, rz = newCF:ToEulerAnglesYXZ()
				props.Orientation = M.Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz))
				local ex, ey, ez = newCF:ToEulerAnglesXYZ()
				props.Rotation = M.Vector3.new(math.deg(ex), math.deg(ey), math.deg(ez))
				if not setupPhase then d.modifiedProps[keyStr] = true end
				ev("set", `{label(self)}.{keyStr} = {fmtval(v)}`)
				fireSignal(d.signals.Changed, keyStr)
				fireSignal(d.propSignals[keyStr])
				return
			elseif keyStr == "Position" and M.isType(v, "Vector3") then
				d.vy = 0
				local curCF = props.CFrame
				if M.isType(curCF, "CFrame") then
					local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = curCF:GetComponents()
					props.CFrame = M.CFrame.new(v.X, v.Y, v.Z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
				end
			elseif keyStr == "CFrame" and M.isType(v, "CFrame") then
				d.vy = 0
				props.Position = v.Position
				if d.className == "Attachment" then
					props.Axis = v.XVector
					props.SecondaryAxis = v.YVector
				end
				local rx, ry, rz = v:ToEulerAnglesYXZ()
				props.Orientation = M.Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz))
				local ex, ey, ez = v:ToEulerAnglesXYZ()
				props.Rotation = M.Vector3.new(math.deg(ex), math.deg(ey), math.deg(ez))
			elseif keyStr == "Anchored" then
				d.vy = 0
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

		if props[keyStr] ~= v then
			ev("set", `{label(self)}.{keyStr} = {fmtval(v)}`)
		end
		props[keyStr] = v
		if not setupPhase then
			d.modifiedProps[keyStr] = true
		end

		if DEFAULTS.isA(d.className, "ValueBase") then
			if keyStr == "Value" then
				fireSignal(d.signals.Changed, v)
			end
		else
			fireSignal(d.signals.Changed, keyStr)
		end
		fireSignal(d.propSignals[keyStr])
	end

	local virtualInstMt: { [string]: any } = table.freeze({
		__index = function(self: any, k: any): any
			if proxyTypes[self] ~= "Instance" then
				error("invalid 'self' to __index (Instance expected)", 0)
			end
			return rawIndexFn(self, k)
		end,
		__newindex = function(self: any, k: any, v: any)
			if proxyTypes[self] ~= "Instance" then
				error("invalid 'self' to __newindex (Instance expected)", 0)
			end
			rawNewindexFn(self, k, v)
		end,
		__namecall = function(self: any, ...: any): ...any
			if proxyTypes[self] ~= "Instance" then
				error("invalid 'self' to __namecall (Instance expected)", 0)
			end
			local m = currentNamecallMethod or ""
			local fn = rawIndexFn(self, m)
			if type(fn) ~= "function" then
				local d = instData[self]
				error(`{m} is not a valid member of {d.className} "{UNIVERSAL.GetFullName(self)}"`, 0)
			end
			return (fn :: (...any) -> ...any)(self, ...)
		end,
		__tostring = function(self: any): string
			if proxyTypes[self] ~= "Instance" then
				return tostring(self)
			end
			return tostring(instData[self].props.Name or "Instance")
		end,
		__type = "Instance",
		__metatable = "The metatable is locked",
	} :: { [string]: any })

	local instMt: { [string]: any } = {
		__index = function(self: any, k: any): any
			local res: any
			if hookedIndex ~= nil and not inIndexHook then
				inIndexHook = true
				local ok, val = pcall(hookedIndex, self, k)
				inIndexHook = false
				if not ok then
					error(val, 0)
				end
				res = val
			else
				res = rawIndexFn(self, k)
			end
			if type(res) == "function" then
				local mStr = tostring(k)
				currentNamecallMethod = mStr
				if hookedNamecall ~= nil and not inNamecallHook then
					return function(callSelf: any, ...: any): ...any
						currentNamecallMethod = mStr
						inNamecallHook = true
						local packed = table.pack(pcall(hookedNamecall, callSelf, ...))
						inNamecallHook = false
						if not packed[1] then
							error(packed[2], 0)
						end
						return table.unpack(packed, 2, packed.n)
					end
				end
			end
			return res
		end,

		__newindex = function(self: any, k: any, v: any)
			if hookedNewindex ~= nil and not inNewindexHook then
				inNewindexHook = true
				local ok, err = pcall(hookedNewindex, self, k, v)
				inNewindexHook = false
				if not ok then
					error(err, 0)
				end
				return
			end
			rawNewindexFn(self, k, v)
		end,

		__tostring = function(self: any): string
			return tostring(instData[self].props.Name or "Instance")
		end,
		__type = "Instance",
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
		local dbgId = string.format("0x%08x", nextDebugId)
		nextDebugId += 1
		instData[u] = {
			className = className,
			props = props,
			modifiedProps = {},
			debugId = dbgId,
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
		fromExisting = function(src: any): any
			if proxyTypes[src] ~= "Instance" or not instData[src] then
				error("invalid argument #1 to 'fromExisting' (Instance expected)", 0)
			end
			local sd = instData[src]
			local c = newInstance(sd.className :: string, true)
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
			for mk, mv in sd.modifiedProps do
				cd.modifiedProps[mk] = mv
			end
			for tag in sd.tags do
				addTagInternal(c, tag)
			end
			if sd._subPoses then
				cd._subPoses = table.clone(sd._subPoses)
			end
			if sd._markers then
				local ms: { { Time: number, Value: string } } = {}
				for _, m in sd._markers do
					table.insert(ms, { Time = m.Time, Value = m.Value })
				end
				cd._markers = ms
				cd.props.Length = #ms
			end
			if sd._keys then
				cd._keys = table.clone(sd._keys)
				cd.props.Length = #cd._keys
			end
			return c
		end,
	}

	-- ========================================================================
	-- Services & Roots
	-- ========================================================================
	local gameObj = newInstance("DataModel", true)
	game = gameObj
	labels[game] = "game"
	instData[game].props.Name = "Game"
	instData[game].methods = {
		IsLoaded = function(): boolean
			charge(5)
			return true
		end,
		GetService = function(self: any, name: string): any
			if self ~= game then
				error("Expected ':' not '.' calling member function GetService", 0)
			end
			local nm = tostring(name)
			if not KNOWN_SERVICES[nm] then
				error(`'{nm}' is not a valid Service name`, 0)
			end
			return getService(nm)
		end,
		service = function(self: any, name: string): any
			if self ~= game then
				error("Expected ':' not '.' calling member function service", 0)
			end
			local nm = tostring(name)
			if not KNOWN_SERVICES[nm] then
				error(`'{nm}' is not a valid Service name`, 0)
			end
			return getService(nm)
		end,
		getService = function(self: any, name: string): any
			if self ~= game then
				error("Expected ':' not '.' calling member function getService", 0)
			end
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
			if DEFAULTS.hasClass(nm) then
				return nil
			end
			error(`'{nm}' is not a valid Service name`, 0)
		end,
		findService = function(_self: any, name: string): any
			local nm = tostring(name)
			if serviceCache[nm] then
				return serviceCache[nm]
			end
			if KNOWN_SERVICES[nm] then
				return getService(nm)
			end
			if DEFAULTS.hasClass(nm) then
				return nil
			end
			error(`'{nm}' is not a valid Service name`, 0)
		end,
		GetObjects = function(_self: any, url: string): { any }
			error(`The current thread cannot call 'GetObjects' (lacking capability Plugin). security context cannot load asset id {tostring(url)}`, 0)
		end,
		BindToClose = function(_self: any, fn: () -> ())
			charge(15)
			ev("call", "game:BindToClose(function() end)")
		end,
	}

	workspaceObj = newInstance("Workspace", true)
	labels[workspaceObj] = "workspace"
	instData[workspaceObj].props.Name = "Workspace"
	setParentInternal(workspaceObj, game, true)
	camObj = newInstance("Camera", true)
	instData[camObj].props.Name = "Camera"
	setParentInternal(camObj, workspaceObj, true)
	instData[workspaceObj].props.CurrentCamera = camObj
	terrainObj = newInstance("Terrain", true)
	instData[terrainObj].props.Name = "Terrain"
	setParentInternal(terrainObj, workspaceObj, true)
	instData[workspaceObj].props.Terrain = terrainObj
	local baseplateObj = newInstance("Part", true, "workspace.Baseplate")
	do
		local bpd = instData[baseplateObj]
		bpd.props.Name = "Baseplate"
		bpd.props.Size = M.Vector3.new(2048, 16, 2048)
		bpd.props.Position = M.Vector3.new(0, -8, 0)
		bpd.props.CFrame = M.CFrame.new(0, -8, 0)
		bpd.props.Anchored = true
		bpd.props.CanCollide = true
		bpd.props.CanQuery = true
		bpd.props.Locked = true
		bpd.props.Material = enumLookup("Material", "Plastic")
		bpd.props.Color = M.Color3.fromRGB(91, 91, 91)
		bpd.props.BrickColor = M.BrickColor.new(194)
		setParentInternal(baseplateObj, workspaceObj, true)
	end
	instData[workspaceObj].methods = {
		GetServerTimeNow = function(): number
			charge(5)
			return startEpoch + simElapsed
		end,
		GetRealPhysicsFPS = function(): number
			charge(5)
			return 60
		end,
		PGSIsEnabled = function(): boolean
			charge(5)
			return true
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
			instData[hrp].props.Size = M.Vector3.new(2, 2, 1)
			instData[hrp].props.Position = M.Vector3.new(0, 3, 0)
			instData[hrp].props.CFrame = M.CFrame.new(0, 3, 0)
			setParentInternal(hrp, char, true)
			local head = newInstance("Part", true, "localPlayer.Character.Head")
			instData[head].props.Name = "Head"
			instData[head].props.Size = M.Vector3.new(2, 1, 1)
			instData[head].props.Position = M.Vector3.new(0, 4.5, 0)
			instData[head].props.CFrame = M.CFrame.new(0, 4.5, 0)
			setParentInternal(head, char, true)
			local hum = newInstance("Humanoid", true, "localPlayer.Character.Humanoid")
			instData[hum].props.Name = "Humanoid"
			setParentInternal(hum, char, true)
			charD.props.PrimaryPart = hrp
			if camObj and instData[camObj] then
				instData[camObj].props.CameraSubject = hum
			end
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
				playerFromCharacter = function(self: any, char: any): any
					return sd.methods.GetPlayerFromCharacter(self, char)
				end,
				CreateHumanoidModelFromUserIdAsync = function(_self: any, uid: any): any
					charge(40)
					local model = newInstance("Model", true)
					local md = instData[model]
					md.props.Name = "Player" .. tostring(uid or 1)
					local hrp = newInstance("Part", true)
					instData[hrp].props.Name = "HumanoidRootPart"
					instData[hrp].props.Anchored = false
					instData[hrp].props.Size = M.Vector3.new(2, 2, 1)
					setParentInternal(hrp, model, true)
					local torso = newInstance("Part", true)
					instData[torso].props.Name = "Torso"
					instData[torso].props.Anchored = false
					instData[torso].props.Size = M.Vector3.new(2, 2, 1)
					setParentInternal(torso, model, true)
					local head = newInstance("Part", true)
					instData[head].props.Name = "Head"
					instData[head].props.Anchored = false
					instData[head].props.Size = M.Vector3.new(2, 1, 1)
					instData[head].props.Position = M.Vector3.new(0, 1.5, 0)
					instData[head].props.CFrame = M.CFrame.new(0, 1.5, 0)
					setParentInternal(head, model, true)
					local hum = newInstance("Humanoid", true)
					instData[hum].props.Name = "Humanoid"
					setParentInternal(hum, model, true)
					md.props.PrimaryPart = hrp
					return model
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
			sd.props.Technology = enumLookup("Technology", "ShadowMap")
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
				IsRunMode = function(): boolean return false end,
				IsEdit = function(): boolean return false end,
				IsRunning = function(): boolean return true end,
				GetRobloxVersion = function(): string return "0.703.0.7030000" end,
				BindToRenderStep = function(_self: any, stepName: string, prio: number, _fn: any)
					charge(15)
					ev("call", `{labels[s]}:BindToRenderStep({escapeString(tostring(stepName))}, {fmtNumber(tonumber(prio) or 0)}, function() end)`)
				end,
				UnbindFromRenderStep = function(_self: any, stepName: string)
					charge(15)
					ev("call", `{labels[s]}:UnbindFromRenderStep({escapeString(tostring(stepName))})`)
				end,
				Set3dRenderingEnabled = function(_self: any, enabled: boolean)
					charge(10)
					sd.props._3dRenderingEnabled = enabled == true
					ev("call", `{labels[s]}:Set3dRenderingEnabled({tostring(enabled == true)})`)
				end,
			}
		elseif name == "HttpService" then
			sd.props.HttpEnabled = false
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
					return json.robloxEncode(val)
				end,
				JSONDecode = function(_self: any, str: string): any
					charge(30)
					return json.robloxDecode(str)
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
		elseif name == "EncodingService" then
			local function hashWithAlg(rawStrInput: string, alg: any): string
				if proxyTypes[alg] == "EnumItem" and enumItemData[alg].EnumTypeName ~= "HashAlgorithm" then
					error(`Unable to cast {enumItemData[alg].EnumTypeName} to HashAlgorithm`, 0)
				end
				local algName = if proxyTypes[alg] == "EnumItem" then enumItemData[alg].Name else tostring(alg)
				if algName == "Md5" then
					return crypto.md5(rawStrInput)
				elseif algName == "Sha1" then
					return crypto.sha1(rawStrInput)
				elseif algName == "Sha256" then
					return crypto.sha256(rawStrInput)
				elseif algName == "Sha384" then
					return crypto.sha384(rawStrInput)
				elseif algName == "Sha512" then
					return crypto.sha512(rawStrInput)
				elseif algName == "Blake2b" then
					return crypto.blake2b(rawStrInput, 32)
				elseif algName == "Blake3" then
					return crypto.blake3(rawStrInput)
				end
				error(`Unable to cast {proxyTypes[alg] or typeof(alg)} to HashAlgorithm`, 0)
			end
			local function checkZstdAlg(alg: any)
				if proxyTypes[alg] == "EnumItem" and enumItemData[alg].EnumTypeName ~= "CompressionAlgorithm" then
					error(`Unable to cast {enumItemData[alg].EnumTypeName} to CompressionAlgorithm`, 0)
				end
				local algName = if proxyTypes[alg] == "EnumItem" then enumItemData[alg].Name else tostring(alg)
				if algName ~= "Zstd" then
					error(`Unable to cast {proxyTypes[alg] or typeof(alg)} to CompressionAlgorithm`, 0)
				end
			end
			sd.methods = {
				ComputeBufferHash = function(_self: any, buf: buffer, alg: any): buffer
					charge(30)
					if type(buf) ~= "buffer" then
						error("buffer expected", 0)
					end
					return buffer.fromstring(hashWithAlg(buffer.tostring(buf), alg))
				end,
				ComputeStringHash = function(_self: any, str: string, alg: any): string
					charge(30)
					return hashWithAlg(tostring(str), alg)
				end,
				Base64Encode = function(_self: any, buf: buffer): buffer
					charge(20)
					if type(buf) ~= "buffer" then
						error("buffer expected", 0)
					end
					return buffer.fromstring(crypto.base64Encode(buffer.tostring(buf)))
				end,
				Base64Decode = function(_self: any, buf: buffer): buffer
					charge(20)
					if type(buf) ~= "buffer" then
						error("buffer expected", 0)
					end
					return buffer.fromstring(crypto.base64Decode(buffer.tostring(buf), true))
				end,
				CompressBuffer = function(_self: any, buf: buffer, alg: any, _level: number?): buffer
					charge(40)
					if type(buf) ~= "buffer" then
						error("buffer expected", 0)
					end
					checkZstdAlg(alg)
					return buffer.fromstring(crypto.zstdCompress(buffer.tostring(buf)))
				end,
				GetDecompressedBufferSize = function(_self: any, buf: buffer, alg: any): number
					charge(15)
					if type(buf) ~= "buffer" then
						error("buffer expected", 0)
					end
					checkZstdAlg(alg)
					return crypto.zstdDecompressedSize(buffer.tostring(buf))
				end,
				DecompressBuffer = function(_self: any, buf: buffer, alg: any): buffer
					charge(40)
					if type(buf) ~= "buffer" then
						error("buffer expected", 0)
					end
					checkZstdAlg(alg)
					return buffer.fromstring(crypto.zstdDecompress(buffer.tostring(buf)))
				end,
			}
		elseif name == "LogService" then
			logServiceObj = s
			sd.methods = {
				GetLogHistory = function(): { any }
					charge(15)
					return table.clone(logHistory)
				end,
				ClearOutput = function()
					charge(10)
					table.clear(logHistory)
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
				GetValue = function(_self: any, alpha: number, style: any?, dir: any?): number
					charge(10)
					return evalTweenAlpha(alpha, style, dir)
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
				GetAllTags = function(): { string }
					charge(15)
					local out: { string } = {}
					for t, bucket in taggedInstances do
						if next(bucket) ~= nil then
							table.insert(out, t)
						end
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
							if isAncestorOf(gameObj, inst) then
								table.insert(out, inst)
							end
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
			sd.props.MouseDeltaSensitivity = 1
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
				GetPlatform = function(): any
					charge(10)
					return enumLookup("Platform", "Windows")
				end,
				GetLastInputType = function(): any
					charge(10)
					return enumLookup("UserInputType", "None")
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
			local coreGuiMembers = { "PlayerList", "Health", "Backpack", "Chat", "EmotesMenu", "SelfView", "Captures", "AvatarSwitcher", "ExperienceShop" }
			local coreGuiState: { [string]: boolean } = {}
			for _, mName in coreGuiMembers do
				coreGuiState[mName] = true
			end
			local coreValues: { [string]: any } = {
				DevConsoleVisible = false,
				ChatActive = false,
				TopbarEnabled = true,
				PointsNotificationsActive = true,
				BadgesNotificationsActive = true,
				AvatarContextMenuEnabled = false,
				ResetButtonCallback = true,
				GetBlockedUserIds = {},
			}
			local function coreTypeName(ct: any): string
				if proxyTypes[ct] == "EnumItem" then
					return enumItemData[ct].Name
				end
				return (tostring(ct):gsub("^Enum%.CoreGuiType%.", ""))
			end
			sd.methods = {
				GetCore = function(_self: any, coreName: string): any
					charge(10)
					local nm = tostring(coreName)
					if coreValues[nm] == nil then
						error(`GetCore: {nm} has not been registered by the CoreScripts`, 0)
					end
					if nm == "GetBlockedUserIds" then
						return table.clone(coreValues[nm])
					end
					return coreValues[nm]
				end,
				SetCore = function(_self: any, coreName: string, val: any)
					charge(15)
					local nm = tostring(coreName)
					if coreValues[nm] ~= nil then
						coreValues[nm] = val
					end
					ev("call", `{labels[s]}:SetCore({escapeString(nm)}, {fmtval(val)})`)
				end,
				SetCoreGuiEnabled = function(_self: any, coreType: any, enabled: boolean)
					charge(15)
					local nm = coreTypeName(coreType)
					local flag = enabled == true
					if nm == "All" then
						for _, mName in coreGuiMembers do
							coreGuiState[mName] = flag
						end
					else
						coreGuiState[nm] = flag
					end
					ev("call", `{labels[s]}:SetCoreGuiEnabled({fmtval(coreType)}, {tostring(flag)})`)
				end,
				GetCoreGuiEnabled = function(_self: any, coreType: any): boolean
					charge(10)
					local nm = coreTypeName(coreType)
					if nm == "All" then
						for _, mName in coreGuiMembers do
							if coreGuiState[mName] == false then
								return false
							end
						end
						return true
					end
					local v = coreGuiState[nm]
					return if v == nil then true else v
				end,
			}
		elseif name == "CoreGui" then
			local robloxGui = newInstance("ScreenGui", true)
			instData[robloxGui].props.Name = "RobloxGui"
			setParentInternal(robloxGui, s, true)
			local modulesFolder = newInstance("Folder", true)
			instData[modulesFolder].props.Name = "Modules"
			setParentInternal(modulesFolder, robloxGui, true)
		elseif name == "GuiService" then
			sd.props.SelectedObject = nil
			sd.props.GuiNavigationEnabled = true
			sd.props.MenuIsOpen = false
			sd.methods = {
				GetGuiInset = function(): (any, any)
					charge(10)
					return M.Vector2.new(0, 58), M.Vector2.new(0, 0)
				end,
				IsTenFootInterface = function(): boolean
					charge(5)
					return false
				end,
				GetScreenResolution = function(): any
					charge(5)
					return M.Vector2.new(1920, 1080)
				end,
			}
		elseif name == "LocalizationService" then
			sd.props.RobloxLocaleId = "en-us"
			sd.props.SystemLocaleId = "en-us"
		elseif name == "Stats" then
			sd.props.HeartbeatTimeMs = 16.6
			sd.props.PhysicsStepTimeMs = 4.2
			sd.props.InstanceCount = 128
			sd.props.DataSendKbps = 1.5
			sd.props.DataReceiveKbps = 4.5
			local netFolder = newInstance("Folder", true)
			instData[netFolder].props.Name = "Network"
			setParentInternal(netFolder, s, true)
			local ssiFolder = newInstance("Folder", true)
			instData[ssiFolder].props.Name = "ServerStatsItem"
			setParentInternal(ssiFolder, netFolder, true)
			local dataPing = newInstance("StatsItem", true)
			instData[dataPing].props.Name = "Data Ping"
			instData[dataPing].methods = {
				GetValue = function(): number return 45.0 end,
				GetValueString = function(): string return "45 ms" end,
			}
			setParentInternal(dataPing, ssiFolder, true)
			sd.methods = {
				GetTotalMemoryUsageMb = function(): number
					charge(10)
					return 256.5
				end,
				GetMemoryUsageMbForTag = function(_self: any, _tag: any): number
					charge(10)
					return 32.5
				end,
				GetMemoryCategoryNames = function(): { string }
					charge(10)
					return { "Internal", "Physics", "LuaHeap", "Script", "GraphicsTexture" }
				end,
				GetMemoryUsageMbAllCategories = function(): { [string]: number }
					charge(10)
					return { Internal = 64.0, Physics = 16.0, LuaHeap = 12.5, Script = 8.0, GraphicsTexture = 48.0 }
				end,
			}
		elseif name == "TextService" then
			sd.methods = {
				GetTextSize = function(_self: any, text: string, textSize: number, _font: any, frameSize: any): any
					charge(10)
					local ts = tonumber(textSize) or 14
					local maxW = if M.isType(frameSize, "Vector2") then frameSize.X else 1000
					return M.Vector2.new(math.min(maxW, #tostring(text) * ts * 0.55), ts)
				end,
				GetTextBoundsAsync = function(_self: any, params: any, fallbackText: any?): any
					charge(15)
					local txt = if type(fallbackText) == "string" then fallbackText else ""
					local ts = 16
					local width = 0
					if params ~= nil then
						local pd = instData[params]
						if pd then
							txt = tostring(pd.props.Text or txt)
							ts = tonumber(pd.props.Size) or 16
							width = tonumber(pd.props.Width) or 0
						end
					end
					local estW = #txt * ts * 0.55
					local lines = if width > 0 and estW > width then math.ceil(estW / width) else 1
					local outW = if width > 0 then math.min(width, estW) else estW
					return M.Vector2.new(outW, lines * ts)
				end,
			}
		elseif name == "ContentProvider" then
			sd.methods = {
				PreloadAsync = function(_self: any, _list: any, _cb: any?)
					charge(15)
				end,
			}
		elseif name == "TextChatService" then
			sd.props.ChatVersion = enumLookup("ChatVersion", "TextChatService")
		elseif name == "SoundService" then
			sd.methods = {
				PlayLocalSound = function(_self: any, sound: any)
					charge(15)
					ev("call", `{labels[s]}:PlayLocalSound({fmtval(sound)})`)
				end,
				GetAudioInstances = function(): { any }
					charge(10)
					local out: { any } = {}
					for i = 1, allInstanceCount do
						local inst = allInstances[i]
						if inst ~= nil then
							local d = instData[inst]
							if d and not d.destroyed and (d.className == "Sound" or DEFAULTS.isA(d.className, "AudioPlayer")) then
								table.insert(out, inst)
							end
						end
					end
					return out
				end,
				GetInputDevices = function(): { { Name: string, Guid: string } }
					charge(10)
					return { { Name = "Default Microphone", Guid = "{00000000-0000-0000-0000-000000000001}" } }
				end,
				GetOutputDevices = function(): { { Name: string, Guid: string } }
					charge(10)
					return { { Name = "Default Speakers", Guid = "{00000000-0000-0000-0000-000000000002}" } }
				end,
			}
		elseif name == "TeleportService" then
			sd.methods = {
				GetLocalPlayerTeleportData = function(): any
					charge(10)
					return nil
				end,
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
		elseif name == "PhysicsService" then
			sd.methods = {
				RegisterCollisionGroup = function(_self: any, gName: string)
					charge(10)
					local gn = tostring(gName)
					if collisionGroups[gn] then
						error(`Collision group {gn} already exists`, 0)
					end
					collisionGroups[gn] = { id = nextCgId, mask = {} }
					nextCgId += 1
				end,
				UnregisterCollisionGroup = function(_self: any, gName: string)
					charge(10)
					local gn = tostring(gName)
					if gn == "Default" then
						error("Cannot unregister Default collision group", 0)
					end
					collisionGroups[gn] = nil
				end,
				RenameCollisionGroup = function(_self: any, oldName: string, newName: string)
					charge(10)
					local on, nn = tostring(oldName), tostring(newName)
					local entry = collisionGroups[on]
					if entry then
						collisionGroups[on] = nil
						collisionGroups[nn] = entry
					end
				end,
				IsCollisionGroupRegistered = function(_self: any, gName: string): boolean
					charge(5)
					return collisionGroups[tostring(gName)] ~= nil
				end,
				GetRegisteredCollisionGroups = function(): { { name: string } }
					charge(10)
					local out: { { name: string } } = {}
					for gn in collisionGroups do
						table.insert(out, { name = gn })
					end
					table.sort(out, function(a: { name: string }, b: { name: string }): boolean return a.name < b.name end)
					return out
				end,
				CollisionGroupSetCollidable = function(_self: any, g1: string, g2: string, collidable: boolean)
					charge(10)
					local n1, n2 = tostring(g1), tostring(g2)
					if not collisionGroups[n1] then
						error(`Collision group {n1} does not exist`, 0)
					end
					if not collisionGroups[n2] then
						error(`Collision group {n2} does not exist`, 0)
					end
					local flag = collidable == true
					collisionGroups[n1].mask[n2] = flag
					collisionGroups[n2].mask[n1] = flag
				end,
				CollisionGroupsAreCollidable = function(_self: any, g1: string, g2: string): boolean
					charge(10)
					local n1, n2 = tostring(g1), tostring(g2)
					local e1 = collisionGroups[n1]
					if not e1 then
						return true
					end
					local v = e1.mask[n2]
					return if v == nil then true else v
				end,
			}
		elseif name == "BadgeService" then
			sd.methods = {
				UserHasBadgeAsync = function(_self: any, _userId: number, _badgeId: number): boolean
					charge(15)
					return false
				end,
				GetBadgeInfoAsync = function(_self: any, badgeId: number): { [string]: any }
					charge(15)
					return { Name = "Badge", Description = "", IconImageId = 0, IsEnabled = false, BadgeId = tonumber(badgeId) or 0 }
				end,
				AwardBadge = function(_self: any, _userId: number, _badgeId: number): boolean
					charge(15)
					return true
				end,
				SetBadgeEnabledAsync = function(_self: any, _badgeId: number, _enabled: boolean): boolean
					charge(15)
					return true
				end,
				CheckUserBadgesAsync = function(_self: any, _userId: number, _badgeIds: { number }?): { number }
					charge(15)
					return {}
				end,
			}
		elseif name == "PathfindingService" then
			sd.methods = {
				CreatePath = function(_self: any, _agentParams: any?): any
					charge(20)
					return newInstance("Path", true)
				end,
				FindPathAsync = function(_self: any, startPos: any, endPos: any): any
					charge(25)
					local p = newInstance("Path", true)
					local pd = instData[p]
					pd.props.Status = enumLookup("PathStatus", "Success")
					pd._waypoints = { M.PathWaypoint.new(startPos), M.PathWaypoint.new(endPos) }
					return p
				end,
			}
		elseif name == "AssetService" then
			sd.methods = {
				CreateEditableImage = function(): any
					charge(20)
					return newInstance("EditableImage", true)
				end,
				CreateEditableMesh = function(): any
					charge(20)
					return newInstance("EditableMesh", true)
				end,
				CreateDecalAsync = function(): any
					charge(20)
					return newInstance("Decal", true)
				end,
				GetBundleDetailsAsync = function(_self: any, bundleId: number): { [string]: any }
					charge(15)
					return { Id = tonumber(bundleId) or 0, Name = "Bundle", Description = "", Items = {} }
				end,
			}
		elseif name == "MemoryStoreService" then
			local maps: { [string]: { [string]: any } } = {}
			local counters: { [string]: number } = {}
			sd.methods = {
				GetSortedMap = function(_self: any, mapName: string): any
					charge(15)
					local mn = tostring(mapName)
					local store = maps[mn] or {}
					maps[mn] = store
					return {
						GetAsync = function(_s: any, k: string): any return store[tostring(k)] end,
						SetAsync = function(_s: any, k: string, v: any, _exp: number?): boolean store[tostring(k)] = v; return true end,
						RemoveAsync = function(_s: any, k: string) store[tostring(k)] = nil end,
						GetRangeAsync = function(): { any } return {} end,
					}
				end,
				GetHashMap = function(_self: any, mapName: string): any
					charge(15)
					local mn = "hm:" .. tostring(mapName)
					local store = maps[mn] or {}
					maps[mn] = store
					return {
						GetAsync = function(_s: any, k: string): any return store[tostring(k)] end,
						SetAsync = function(_s: any, k: string, v: any, _exp: number?): boolean store[tostring(k)] = v; return true end,
						RemoveAsync = function(_s: any, k: string) store[tostring(k)] = nil end,
						ListItemsAsync = function(): any return { GetCurrentPage = function() return {} end, IsFinished = true } end,
					}
				end,
				GetDistributedCounter = function(_self: any, name: string): any
					charge(15)
					local cn = tostring(name)
					if counters[cn] == nil then
						counters[cn] = 0
					end
					return {
						AddAsync = function(_s: any, delta: number, _exp: number?): number
							counters[cn] = (counters[cn] or 0) + (tonumber(delta) or 0)
							return counters[cn]
						end,
						IncrementAsync = function(_s: any, delta: number?): number
							counters[cn] = (counters[cn] or 0) + (tonumber(delta) or 1)
							return counters[cn]
						end,
						GetAsync = function(): number return counters[cn] or 0 end,
						SetAsync = function(_s: any, val: number) counters[cn] = tonumber(val) or 0 end,
					}
				end,
				GetQueue = function(_self: any, _qName: string): any
					charge(15)
					local q: { any } = {}
					return {
						AddAsync = function(_s: any, v: any) table.insert(q, v) end,
						ReadAsync = function(): ({ any }, string?) return {}, nil end,
						RemoveAsync = function() end,
					}
				end,
			}
		elseif name == "DataStoreService" then
			local stores: { [string]: { [string]: any } } = {}
			sd.methods = {
				GetDataStore = function(_self: any, dsName: string, scope: string?): any
					charge(15)
					local key = tostring(dsName) .. ":" .. tostring(scope or "global")
					local store = stores[key] or {}
					stores[key] = store
					return {
						GetAsync = function(_s: any, k: string): any return store[tostring(k)] end,
						SetAsync = function(_s: any, k: string, v: any) store[tostring(k)] = v end,
						UpdateAsync = function(_s: any, k: string, cb: (any) -> any): any
							local nv = cb(store[tostring(k)])
							store[tostring(k)] = nv
							return nv
						end,
						RemoveAsync = function(_s: any, k: string): any
							local old = store[tostring(k)]
							store[tostring(k)] = nil
							return old
						end,
					}
				end,
				GetGlobalDataStore = function(self: any): any
					return sd.methods.GetDataStore(self, "__global", "global")
				end,
			}
		elseif name == "VoiceChatService" then
			sd.methods = {
				IsVoiceEnabledForUserIdAsync = function(_self: any, _uid: number): boolean
					charge(15)
					return false
				end,
				joinVoice = function() charge(10) end,
				rejoinVoice = function() charge(10) end,
				leaveVoice = function() charge(10) end,
			}
		elseif name == "SharedTableRegistry" then
			local reg: { [string]: any } = {}
			sd.methods = {
				GetSharedTable = function(_self: any, key: string): any
					charge(10)
					local k = tostring(key)
					if reg[k] == nil then
						reg[k] = M.SharedTable.new({})
					end
					return reg[k]
				end,
				SetSharedTable = function(_self: any, key: string, st: any?)
					charge(10)
					local k = tostring(key)
					if st == nil then
						reg[k] = nil
					else
						reg[k] = st
					end
				end,
			}
		end

		internalDepth -= 1
		serviceCache[name] = s
		return s
	end

	-- GlobalSettings (`settings()`) & UserSettings (`UserSettings()`)
	internalDepth += 1
	settingsRoot = newInstance("GlobalSettings", true, "settings()")
	instData[settingsRoot].props.Name = "Global Settings"
	local renderSettings = newInstance("RenderSettings", true, "settings().Rendering")
	instData[renderSettings].props.Name = "Rendering"
	instData[renderSettings].props.QualityLevel = enumLookup("QualityLevel", "Level01")
	instData[renderSettings].props.GraphicsMode = enumLookup("GraphicsMode", "Automatic")
	instData[renderSettings].props.EditQualityLevel = enumLookup("QualityLevel", "Automatic")
	instData[renderSettings].props.MeshPartDetailLevel = enumLookup("MeshPartDetailLevel", "DistanceBased")
	setParentInternal(renderSettings, settingsRoot, true)
	local netSettings = newInstance("NetworkSettings", true, "settings().Network")
	instData[netSettings].props.Name = "Network"
	instData[netSettings].props.IncomingReplicationLag = 0
	setParentInternal(netSettings, settingsRoot, true)
	local physSettings = newInstance("PhysicsSettings", true, "settings().Physics")
	instData[physSettings].props.Name = "Physics"
	instData[physSettings].props.AllowSleep = true
	setParentInternal(physSettings, settingsRoot, true)
	local diagSettings = newInstance("DebugSettings", true, "settings().Diagnostics")
	instData[diagSettings].props.Name = "Diagnostics"
	setParentInternal(diagSettings, settingsRoot, true)
	instData[settingsRoot].methods = {
		GetService = function(_self: any, clsName: string): any
			return findChildWhichIsA(settingsRoot, tostring(clsName), false) or findChild(settingsRoot, tostring(clsName), false)
		end,
	}

	userSettingsRoot = newInstance("UserSettings", true, "UserSettings()")
	instData[userSettingsRoot].props.Name = "GlobalBasicSettings"
	local userGameSettings = newInstance("UserGameSettings", true, "UserSettings():GetService('UserGameSettings')")
	instData[userGameSettings].props.Name = "UserGameSettings"
	instData[userGameSettings].props.GraphicsQualityLevel = 3
	instData[userGameSettings].props.SavedQualityLevel = enumLookup("SavedQualitySetting", "QualityLevel1")
	instData[userGameSettings].props.MouseSensitivity = 1
	instData[userGameSettings].props.Fullscreen = false
	instData[userGameSettings].props.CameraMode = enumLookup("CustomCameraMode", "Default")
	instData[userGameSettings].props.RotationType = enumLookup("RotationType", "MovementRelative")
	instData[userGameSettings].props.ControlMode = enumLookup("ControlMode", "Classic")
	instData[userGameSettings].props.MouseSensitivityFirstPerson = M.Vector2.new(1, 1)
	instData[userGameSettings].props.MasterVolume = 1
	setParentInternal(userGameSettings, userSettingsRoot, true)
	instData[userSettingsRoot].methods = {
		GetService = function(_self: any, clsName: string): any
			local nm = tostring(clsName)
			if nm == "UserGameSettings" then
				return userGameSettings
			end
			local found = findChildWhichIsA(userSettingsRoot, nm, false) or findChild(userSettingsRoot, nm, false)
			if found then
				return found
			end
			error(`'{nm}' is not a valid Service name`, 0)
		end,
	}
	internalDepth -= 1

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
		subMt.__type = "SecurityCapabilities"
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
		local joined = table.concat(rawParts, "\t")
		table.insert(log.rawPrints, joined)
		ev("print", `print({table.concat(parts, ", ")})`)
		emitLogMessage(joined, "MessageOutput")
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
		local joined = table.concat(rawParts, "\t")
		table.insert(log.rawPrints, joined)
		ev("warn", `warn({table.concat(parts, ", ")})`)
		emitLogMessage(joined, "MessageWarning")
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
		local wsProps = instData[workspaceObj].props
		if (tonumber(wsProps.DistributedGameTime) or 0) <= 0 then
			wsProps.DistributedGameTime = 0.05
		end
	end

	local function endExecution()
	end

	local function setWaitHandler(fn: ((dt: number) -> (number, number))?)
		waitHandler = fn
	end

	local function stepTweens(dt: number)
		if #activeTweens == 0 then
			return
		end
		local completedList: { any } = {}
		local keep: { any } = {}
		for _, tw in activeTweens do
			local d = instData[tw]
			if d and not d.destroyed and d.tweenActive then
				d.tweenElapsed = (d.tweenElapsed or 0) + dt
				local ti = d.props.TweenInfo
				local dur = if M.isType(ti, "TweenInfo") then math.max(0.0001, tonumber(ti.Time) or 0.0001) else 0.0001
				local delayTime = if M.isType(ti, "TweenInfo") then math.max(0, tonumber(ti.DelayTime) or 0) else 0
				local rep = if M.isType(ti, "TweenInfo") then tonumber(ti.RepeatCount) or 0 else 0
				local reverses = if M.isType(ti, "TweenInfo") then ti.Reverses == true else false
				local style = if M.isType(ti, "TweenInfo") then ti.EasingStyle else nil
				local dir = if M.isType(ti, "TweenInfo") then ti.EasingDirection else nil

				local cycleLen = (delayTime + dur * (if reverses then 2 else 1))
				local totalCycles = if rep < 0 then math.huge else (rep + 1)
				local elapsed = d.tweenElapsed :: number
				local curCycle = math.floor(elapsed / cycleLen)
				if curCycle >= totalCycles then
					local td = if d.tweenTarget then instData[d.tweenTarget] else nil
					if td and not td.destroyed and d.tweenGoals then
						applyTweenGoalsAtAlpha(td, d.tweenStart or {}, d.tweenGoals, if reverses then 0 else 1)
					end
					d.tweenActive = false
					d.props.PlaybackState = enumLookup("PlaybackState", "Completed")
					table.insert(completedList, tw)
				else
					local inCycle = elapsed - curCycle * cycleLen
					if inCycle >= delayTime then
						local playT = inCycle - delayTime
						local rawFrac = if playT <= dur then (playT / dur) else (1 - (playT - dur) / dur)
						local alpha = evalTweenAlpha(math.clamp(rawFrac, 0, 1), style, dir)
						local td = if d.tweenTarget then instData[d.tweenTarget] else nil
						if td and not td.destroyed and d.tweenGoals then
							applyTweenGoalsAtAlpha(td, d.tweenStart or {}, d.tweenGoals, alpha)
						end
					end
					table.insert(keep, tw)
				end
			end
		end
		activeTweens = keep
		for _, tw in completedList do
			local d = instData[tw]
			if d then
				fireSignal(d.signals.Completed, d.props.PlaybackState)
			end
		end
	end

	local function stepPhysics(dt: number)
		local wsProps = instData[workspaceObj].props
		wsProps.DistributedGameTime = (tonumber(wsProps.DistributedGameTime) or 0.05) + dt
		stepTweens(dt)
		local gravity = tonumber(wsProps.Gravity) or 196.2
		for i = 1, allInstanceCount do
			local inst = allInstances[i]
			if inst ~= nil then
				local d = instData[inst]
				if d and not d.destroyed and d.props.Anchored == false and DEFAULTS.isA(d.className, "BasePart") and isAncestorOf(workspaceObj, inst) then
					local pParent = d.props.Parent
					local isCharSubPart = d.props.Name ~= "HumanoidRootPart" and pParent and instData[pParent] and findChild(pParent, "Humanoid", false) ~= nil
					if not isCharSubPart then
						local floorY = if d.props.Name == "HumanoidRootPart" then 3 else (if M.isType(d.props.Size, "Vector3") then d.props.Size.Y * 0.5 else 0.5)
						local pos = d.props.Position
						local vel = d.props.AssemblyLinearVelocity
						local vx = if M.isType(vel, "Vector3") then vel.X else 0
						local vz = if M.isType(vel, "Vector3") then vel.Z else 0
						local vyProp = if M.isType(vel, "Vector3") then vel.Y else 0
						if d.vy == nil and vyProp ~= 0 then
							d.vy = vyProp
						end
						if M.isType(pos, "Vector3") and (pos.Y > floorY or (d.vy or 0) > 0 or vx ~= 0 or vz ~= 0) then
							local nextX = pos.X + vx * dt
							local nextZ = pos.Z + vz * dt
							local nextY = pos.Y
							if pos.Y > floorY or (d.vy or 0) > 0 then
								d.vy = (d.vy or 0) - gravity * dt
								nextY = pos.Y + d.vy * dt
								if nextY <= floorY then
									nextY = floorY
									d.vy = 0
								end
							end
							d.props.AssemblyLinearVelocity = M.Vector3.new(vx, d.vy or 0, vz)
							d.props.Velocity = d.props.AssemblyLinearVelocity
							if nextX ~= pos.X or nextY ~= pos.Y or nextZ ~= pos.Z then
								d.props.Position = M.Vector3.new(nextX, nextY, nextZ)
								local curCF = d.props.CFrame
								if M.isType(curCF, "CFrame") then
									local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = curCF:GetComponents()
									d.props.CFrame = M.CFrame.new(nextX, nextY, nextZ, r00, r01, r02, r10, r11, r12, r20, r21, r22)
								end
								if d.props.Name == "HumanoidRootPart" and pParent and instData[pParent] then
									local head = findChild(pParent, "Head", false)
									if head and instData[head] then
										local hp = instData[head].props.Position
										if M.isType(hp, "Vector3") then
											instData[head].props.Position = M.Vector3.new(nextX, nextY + 1.5, nextZ)
											local hcf = instData[head].props.CFrame
											if M.isType(hcf, "CFrame") then
												local _, _, _, hr00, hr01, hr02, hr10, hr11, hr12, hr20, hr21, hr22 = hcf:GetComponents()
												instData[head].props.CFrame = M.CFrame.new(nextX, nextY + 1.5, nextZ, hr00, hr01, hr02, hr10, hr11, hr12, hr20, hr21, hr22)
											end
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end

	local function stepFrame(dt: number, elapsed: number)
		simElapsed = elapsed
		if not runServiceObj then
			stepPhysics(dt)
			return
		end
		local rsd = instData[runServiceObj]
		if not rsd then
			stepPhysics(dt)
			return
		end
		local sigs = rsd.signals
		fireSignal(sigs.PreRender, dt)
		fireSignal(sigs.RenderStepped, dt)
		fireSignal(sigs.Stepped, elapsed, dt)
		stepPhysics(dt)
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
		settings_fn = function(): any return settingsRoot end,
		UserSettings_fn = function(): any return userSettingsRoot end,
		version_fn = function(): string return "0.703.0.7030000" end,
		Vector3 = M.Vector3,
		vector = M.vector,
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
		Font = M.Font,
		Content = M.Content,
		Path2DControlPoint = M.Path2DControlPoint,
		cFuncNames = cFuncNames,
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
		virtualInstMt = virtualInstMt,
		hookInstMetamethod = function(methodName: string, fn: any): any
			if methodName == "__index" then
				local old = hookedIndex or virtualInstMt.__index
				hookedIndex = if fn == virtualInstMt.__index then nil else fn
				return old
			elseif methodName == "__newindex" then
				local old = hookedNewindex or virtualInstMt.__newindex
				hookedNewindex = if fn == virtualInstMt.__newindex then nil else fn
				return old
			elseif methodName == "__namecall" then
				local old = hookedNamecall or virtualInstMt.__namecall
				hookedNamecall = if fn == virtualInstMt.__namecall then nil else fn
				return old
			end
			error(`cannot hook metamethod '{methodName}'`, 0)
		end,
		getNamecallMethod = function(): string? return currentNamecallMethod end,
		setNamecallMethod = function(m: string?) currentNamecallMethod = m end,
		emitLog = emitLogMessage,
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
					if not cd.wrapper then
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
						cd.wrapper = wrapper
					else
						cd.wrapper.Enabled = cd.Enabled ~= false
					end
					table.insert(out, cd.wrapper)
				end
			end
			return out
		end,
		hasActiveTweens = function(): boolean
			return #activeTweens > 0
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
