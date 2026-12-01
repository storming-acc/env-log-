--!strict
-- defaults.luau: Roblox Instance class hierarchy, creatability, and default properties.

local defaults = {}

local SUPERCLASS: { [string]: string } = {}
SUPERCLASS.Accessory = "Accoutrement"
SUPERCLASS.AccessoryDescription = "Instance"
SUPERCLASS.AccountService = "Instance"
SUPERCLASS.Accoutrement = "Instance"
SUPERCLASS.AchievementService = "Instance"
SUPERCLASS.ActivityHistoryEventService = "Instance"
SUPERCLASS.Actor = "Model"
SUPERCLASS.AdGui = "SurfaceGuiBase"
SUPERCLASS.AdPlacement = "Instance"
SUPERCLASS.AdPortal = "Instance"
SUPERCLASS.AdService = "Instance"
SUPERCLASS.AdvancedDragger = "Instance"
SUPERCLASS.AirController = "ControllerBase"
SUPERCLASS.AlignOrientation = "Constraint"
SUPERCLASS.AlignPosition = "Constraint"
SUPERCLASS.AnalyticsService = "Instance"
SUPERCLASS.AngularVelocity = "Constraint"
SUPERCLASS.AnimatedImageService = "Instance"
SUPERCLASS.Animation = "Instance"
SUPERCLASS.AnimationClip = "Instance"
SUPERCLASS.AnimationClipProvider = "Instance"
SUPERCLASS.AnimationConstraint = "Constraint"
SUPERCLASS.AnimationController = "Instance"
SUPERCLASS.AnimationFromVideoCreatorService = "Instance"
SUPERCLASS.AnimationFromVideoCreatorStudioService = "Instance"
SUPERCLASS.AnimationGraphDefinition = "AnimationClip"
SUPERCLASS.AnimationImportData = "BaseImportData"
SUPERCLASS.AnimationNode = "Object"
SUPERCLASS.AnimationNodeDefinition = "Instance"
SUPERCLASS.AnimationPlayer = "Instance"
SUPERCLASS.AnimationRigData = "Instance"
SUPERCLASS.AnimationStreamTrack = "Instance"
SUPERCLASS.AnimationTrack = "Instance"
SUPERCLASS.AnimationValueNodeDefinition = "Instance"
SUPERCLASS.AnimationValueOutputDefinition = "Instance"
SUPERCLASS.Animator = "Instance"
SUPERCLASS.Annotation = "Instance"
SUPERCLASS.AnnotationsService = "Instance"
SUPERCLASS.AppAgeSignalsService = "Instance"
SUPERCLASS.AppHandle = "Object"
SUPERCLASS.AppLifecycleObserverService = "Instance"
SUPERCLASS.AppRatingPromptService = "Instance"
SUPERCLASS.AppStorageService = "LocalStorageService"
SUPERCLASS.AppUpdateService = "Instance"
SUPERCLASS.ArcHandles = "HandlesBase"
SUPERCLASS.AssetCounterService = "Instance"
SUPERCLASS.AssetDeliveryProxy = "Instance"
SUPERCLASS.AssetImportService = "Instance"
SUPERCLASS.AssetImportSession = "ImportSession"
SUPERCLASS.AssetManagerService = "Instance"
SUPERCLASS.AssetPatchSettings = "Instance"
SUPERCLASS.AssetQualityService = "Instance"
SUPERCLASS.AssetService = "Instance"
SUPERCLASS.AssetSoundEffect = "CustomSoundEffect"
SUPERCLASS.Atmosphere = "Instance"
SUPERCLASS.AtmosphereSensor = "SensorBase"
SUPERCLASS.Attachment = "Instance"
SUPERCLASS.AudioAnalyzer = "Instance"
SUPERCLASS.AudioChannelMixer = "Instance"
SUPERCLASS.AudioChannelSplitter = "Instance"
SUPERCLASS.AudioChorus = "Instance"
SUPERCLASS.AudioCompressor = "Instance"
SUPERCLASS.AudioDeviceInput = "Instance"
SUPERCLASS.AudioDeviceOutput = "Instance"
SUPERCLASS.AudioDistortion = "Instance"
SUPERCLASS.AudioEcho = "Instance"
SUPERCLASS.AudioEmitter = "Instance"
SUPERCLASS.AudioEqualizer = "Instance"
SUPERCLASS.AudioFader = "Instance"
SUPERCLASS.AudioFilter = "Instance"
SUPERCLASS.AudioFlanger = "Instance"
SUPERCLASS.AudioFocusService = "Instance"
SUPERCLASS.AudioGate = "Instance"
SUPERCLASS.AudioLimiter = "Instance"
SUPERCLASS.AudioListener = "Instance"
SUPERCLASS.AudioPages = "Pages"
SUPERCLASS.AudioPitchShifter = "Instance"
SUPERCLASS.AudioPlayer = "Instance"
SUPERCLASS.AudioRecorder = "Instance"
SUPERCLASS.AudioReverb = "Instance"
SUPERCLASS.AudioSearchParams = "Instance"
SUPERCLASS.AudioSpeechToText = "Instance"
SUPERCLASS.AudioStreamReader = "Instance"
SUPERCLASS.AudioStreamWriter = "Instance"
SUPERCLASS.AudioTextToSpeech = "Instance"
SUPERCLASS.AudioTremolo = "Instance"
SUPERCLASS.AudioWindSynthesizer = "Instance"
SUPERCLASS.AuroraScript = "LuaSourceContainer"
SUPERCLASS.AuroraScriptObject = "Instance"
SUPERCLASS.AuroraScriptService = "Instance"
SUPERCLASS.AuroraService = "Instance"
SUPERCLASS.AvatarAbilityRules = "Instance"
SUPERCLASS.AvatarAccessoryRules = "Instance"
SUPERCLASS.AvatarAnimationRules = "Instance"
SUPERCLASS.AvatarBodyRules = "Instance"
SUPERCLASS.AvatarChatService = "Instance"
SUPERCLASS.AvatarClothingRules = "Instance"
SUPERCLASS.AvatarCollisionRules = "Instance"
SUPERCLASS.AvatarCreationService = "Instance"
SUPERCLASS.AvatarEditorService = "Instance"
SUPERCLASS.AvatarEffectDescription = "Instance"
SUPERCLASS.AvatarImportService = "Instance"
SUPERCLASS.AvatarRules = "Instance"
SUPERCLASS.AvatarSettings = "Instance"
SUPERCLASS.BackendReplicatedStorage = "Instance"
SUPERCLASS.BackendServerScriptService = "Instance"
SUPERCLASS.BackendServerStorage = "Instance"
SUPERCLASS.Backpack = "Instance"
SUPERCLASS.BackpackItem = "Model"
SUPERCLASS.BadgeService = "Instance"
SUPERCLASS.BallSocketConstraint = "Constraint"
SUPERCLASS.BanHistoryPages = "Pages"
SUPERCLASS.BaseCoreGuiConfiguration = "Instance"
SUPERCLASS.BaseImportData = "Instance"
SUPERCLASS.BasePart = "PVInstance"
SUPERCLASS.BasePlayerGui = "Instance"
SUPERCLASS.BaseRemoteEvent = "Instance"
SUPERCLASS.BaseScript = "LuaSourceContainer"
SUPERCLASS.BaseWrap = "Instance"
SUPERCLASS.Beam = "Instance"
SUPERCLASS.BevelMesh = "DataModelMesh"
SUPERCLASS.BillboardGui = "LayerCollector"
SUPERCLASS.BinaryStringValue = "ValueBase"
SUPERCLASS.BindableEvent = "Instance"
SUPERCLASS.BindableFunction = "Instance"
SUPERCLASS.Blob = "Object"
SUPERCLASS.BlockMesh = "BevelMesh"
SUPERCLASS.BloomEffect = "PostEffect"
SUPERCLASS.BlurEffect = "PostEffect"
SUPERCLASS.BodyAngularVelocity = "BodyMover"
SUPERCLASS.BodyColors = "CharacterAppearance"
SUPERCLASS.BodyForce = "BodyMover"
SUPERCLASS.BodyGyro = "BodyMover"
SUPERCLASS.BodyMover = "Instance"
SUPERCLASS.BodyPartDescription = "Instance"
SUPERCLASS.BodyPosition = "BodyMover"
SUPERCLASS.BodyThrust = "BodyMover"
SUPERCLASS.BodyVelocity = "BodyMover"
SUPERCLASS.Bone = "Attachment"
SUPERCLASS.BoolValue = "ValueBase"
SUPERCLASS.BoxHandleAdornment = "HandleAdornment"
SUPERCLASS.BranchService = "Instance"
SUPERCLASS.Breakpoint = "Instance"
SUPERCLASS.BrickColorValue = "ValueBase"
SUPERCLASS.BrowserService = "Instance"
SUPERCLASS.BubbleChatConfiguration = "TextChatConfigurations"
SUPERCLASS.BubbleChatMessageProperties = "TextChatMessageProperties"
SUPERCLASS.BugReporterService = "Instance"
SUPERCLASS.BuoyancySensor = "SensorBase"
SUPERCLASS.CFrameValue = "ValueBase"
SUPERCLASS.CSGDictionaryService = "FlyweightService"
SUPERCLASS.CacheableContentProvider = "Instance"
SUPERCLASS.CallingService = "Instance"
SUPERCLASS.CalloutService = "Instance"
SUPERCLASS.Camera = "PVInstance"
SUPERCLASS.CanvasGroup = "GuiObject"
SUPERCLASS.Capture = "Object"
SUPERCLASS.CaptureService = "Instance"
SUPERCLASS.CapturesPages = "Pages"
SUPERCLASS.CapturesViewConfiguration = "BaseCoreGuiConfiguration"
SUPERCLASS.CatalogPages = "Pages"
SUPERCLASS.CatalogService = "Instance"
SUPERCLASS.ChangeHistoryService = "Instance"
SUPERCLASS.ChangeHistoryStreamingService = "Instance"
SUPERCLASS.ChannelSelectorSoundEffect = "CustomSoundEffect"
SUPERCLASS.ChannelTabsConfiguration = "TextChatConfigurations"
SUPERCLASS.CharacterAppearance = "Instance"
SUPERCLASS.CharacterMesh = "CharacterAppearance"
SUPERCLASS.Chat = "Instance"
SUPERCLASS.ChatInputBarConfiguration = "TextChatConfigurations"
SUPERCLASS.ChatWindowConfiguration = "TextChatConfigurations"
SUPERCLASS.ChatWindowMessageProperties = "TextChatMessageProperties"
SUPERCLASS.ChorusSoundEffect = "SoundEffect"
SUPERCLASS.ClickDetector = "Instance"
SUPERCLASS.ClientReplicator = "NetworkReplicator"
SUPERCLASS.ClientStorageService = "Instance"
SUPERCLASS.ClimbController = "ControllerBase"
SUPERCLASS.Clothing = "CharacterAppearance"
SUPERCLASS.CloudCRUDService = "Instance"
SUPERCLASS.CloudClientService = "Instance"
SUPERCLASS.CloudExecutionService = "Instance"
SUPERCLASS.CloudLocalizationTable = "LocalizationTable"
SUPERCLASS.Clouds = "Instance"
SUPERCLASS.ClusterPacketCache = "Instance"
SUPERCLASS.Collaborator = "Instance"
SUPERCLASS.CollaboratorsService = "Instance"
SUPERCLASS.CollectionService = "Instance"
SUPERCLASS.Color3Value = "ValueBase"
SUPERCLASS.ColorCorrectionEffect = "PostEffect"
SUPERCLASS.ColorGradingEffect = "PostEffect"
SUPERCLASS.CommerceService = "Instance"
SUPERCLASS.CompositeValueCurve = "Instance"
SUPERCLASS.CompressorSoundEffect = "SoundEffect"
SUPERCLASS.ConeHandleAdornment = "HandleAdornment"
SUPERCLASS.ConfigService = "Instance"
SUPERCLASS.ConfigSnapshot = "Object"
SUPERCLASS.Configuration = "Instance"
SUPERCLASS.ConfigureServerService = "Instance"
SUPERCLASS.ConnectivityService = "Instance"
SUPERCLASS.Constraint = "Instance"
SUPERCLASS.ContentProvider = "Instance"
SUPERCLASS.ContextActionService = "Instance"
SUPERCLASS.ControlState = "Instance"
SUPERCLASS.Controller = "Instance"
SUPERCLASS.ControllerBase = "Instance"
SUPERCLASS.ControllerManager = "Instance"
SUPERCLASS.ControllerPartSensor = "ControllerSensor"
SUPERCLASS.ControllerSensor = "SensorBase"
SUPERCLASS.ControllerService = "Instance"
SUPERCLASS.CookiesService = "Instance"
SUPERCLASS.CoreGui = "BasePlayerGui"
SUPERCLASS.CoreGuiConfiguration = "Instance"
SUPERCLASS.CorePackages = "Instance"
SUPERCLASS.CoreScript = "BaseScript"
SUPERCLASS.CoreScriptDebuggingManagerHelper = "Instance"
SUPERCLASS.CoreScriptSyncService = "Instance"
SUPERCLASS.CornerWedgePart = "BasePart"
SUPERCLASS.CreationDBService = "Instance"
SUPERCLASS.CreatorStoreService = "Instance"
SUPERCLASS.CrossDMScriptChangeListener = "Instance"
SUPERCLASS.CrossExperienceService = "Instance"
SUPERCLASS.CurveAnimation = "AnimationClip"
SUPERCLASS.CustomEvent = "Instance"
SUPERCLASS.CustomEventReceiver = "Instance"
SUPERCLASS.CustomLog = "Instance"
SUPERCLASS.CustomSoundEffect = "SoundEffect"
SUPERCLASS.CylinderHandleAdornment = "HandleAdornment"
SUPERCLASS.CylinderMesh = "BevelMesh"
SUPERCLASS.CylindricalConstraint = "SlidingBallConstraint"
SUPERCLASS.DataModel = "ServiceProvider"
SUPERCLASS.DataModelDiff = "Object"
SUPERCLASS.DataModelMesh = "Instance"
SUPERCLASS.DataModelSession = "Instance"
SUPERCLASS.DataStore = "GlobalDataStore"
SUPERCLASS.DataStoreGetOptions = "Instance"
SUPERCLASS.DataStoreIncrementOptions = "Instance"
SUPERCLASS.DataStoreInfo = "Instance"
SUPERCLASS.DataStoreKey = "Instance"
SUPERCLASS.DataStoreKeyInfo = "Instance"
SUPERCLASS.DataStoreKeyPages = "Pages"
SUPERCLASS.DataStoreListingPages = "Pages"
SUPERCLASS.DataStoreObjectVersionInfo = "Instance"
SUPERCLASS.DataStoreOptions = "Instance"
SUPERCLASS.DataStorePages = "Pages"
SUPERCLASS.DataStoreService = "Instance"
SUPERCLASS.DataStoreSetOptions = "Instance"
SUPERCLASS.DataStoreVersionPages = "Pages"
SUPERCLASS.Debris = "Instance"
SUPERCLASS.DebugSettings = "Instance"
SUPERCLASS.DebuggablePluginWatcher = "Instance"
SUPERCLASS.DebuggerBreakpoint = "Instance"
SUPERCLASS.DebuggerConnection = "Instance"
SUPERCLASS.DebuggerConnectionManager = "Instance"
SUPERCLASS.DebuggerLuaResponse = "Instance"
SUPERCLASS.DebuggerManager = "Instance"
SUPERCLASS.DebuggerUIService = "Instance"
SUPERCLASS.DebuggerVariable = "Instance"
SUPERCLASS.DebuggerWatch = "Instance"
SUPERCLASS.Decal = "FaceInstance"
SUPERCLASS.DeferredAssetManagerService = "Instance"
SUPERCLASS.DepthOfFieldEffect = "PostEffect"
SUPERCLASS.DesignFoundationsService = "Instance"
SUPERCLASS.DeviceDisplayService = "Instance"
SUPERCLASS.DeviceIdService = "Instance"
SUPERCLASS.Dialog = "Instance"
SUPERCLASS.DialogChoice = "Instance"
SUPERCLASS.DigitsRigDescription = "Instance"
SUPERCLASS.DisplayWakeLock = "Instance"
SUPERCLASS.DistortionSoundEffect = "SoundEffect"
SUPERCLASS.DockWidgetPluginGui = "PluginGui"
SUPERCLASS.DoubleConstrainedValue = "ValueBase"
SUPERCLASS.DraftsService = "Instance"
SUPERCLASS.DragDetector = "ClickDetector"
SUPERCLASS.Dragger = "Instance"
SUPERCLASS.DraggerService = "Instance"
SUPERCLASS.DynamicRotate = "JointInstance"
SUPERCLASS.EchoSoundEffect = "SoundEffect"
SUPERCLASS.EditableImage = "Object"
SUPERCLASS.EditableMesh = "Object"
SUPERCLASS.EditableService = "Instance"
SUPERCLASS.EditorSourceService = "Instance"
SUPERCLASS.EncodingService = "Instance"
SUPERCLASS.EqualizerSoundEffect = "SoundEffect"
SUPERCLASS.EulerRotationCurve = "Instance"
SUPERCLASS.EventIngestService = "Instance"
SUPERCLASS.ExampleV2Service = "Instance"
SUPERCLASS.ExecutedRemoteCommand = "Object"
SUPERCLASS.ExperienceAuthService = "Instance"
SUPERCLASS.ExperienceInviteOptions = "Instance"
SUPERCLASS.ExperienceNotificationService = "Instance"
SUPERCLASS.ExperienceService = "Instance"
SUPERCLASS.ExperienceStateCaptureService = "Instance"
SUPERCLASS.ExperienceStateRecordingService = "Instance"
SUPERCLASS.ExplorerFilter = "Instance"
SUPERCLASS.ExplorerFilterAutocompleter = "Instance"
SUPERCLASS.ExplorerServiceVisibilityService = "Instance"
SUPERCLASS.Explosion = "Instance"
SUPERCLASS.ExternalIdentityService = "Instance"
SUPERCLASS.FaceAnimatorService = "Instance"
SUPERCLASS.FaceControls = "Instance"
SUPERCLASS.FaceInstance = "Instance"
SUPERCLASS.FacialAgeEstimationService = "Instance"
SUPERCLASS.FacialAnimationRecordingService = "Instance"
SUPERCLASS.FacialAnimationStreamingServiceStats = "Instance"
SUPERCLASS.FacialAnimationStreamingServiceV2 = "Instance"
SUPERCLASS.FacialAnimationStreamingSubsessionStats = "Instance"
SUPERCLASS.FacsImportData = "BaseImportData"
SUPERCLASS.Feature = "Instance"
SUPERCLASS.FeatureMatchingService = "Instance"
SUPERCLASS.FeatureMatchingSession = "Object"
SUPERCLASS.FeatureMatchingTable = "Instance"
SUPERCLASS.FeatureRestrictionManager = "Instance"
SUPERCLASS.FeatureSearchParams = "Object"
SUPERCLASS.File = "Instance"
SUPERCLASS.FileManagerService = "Instance"
SUPERCLASS.FileMesh = "DataModelMesh"
SUPERCLASS.FilePickerService = "Instance"
SUPERCLASS.FileSyncReplicationService = "Instance"
SUPERCLASS.Fire = "Instance"
SUPERCLASS.Flag = "Tool"
SUPERCLASS.FlagStand = "Part"
SUPERCLASS.FlagStandService = "Instance"
SUPERCLASS.FlangeSoundEffect = "SoundEffect"
SUPERCLASS.FloatCurve = "Instance"
SUPERCLASS.FloorWire = "GuiBase3d"
SUPERCLASS.FluidForceSensor = "SensorBase"
SUPERCLASS.FlyweightService = "Instance"
SUPERCLASS.Folder = "Instance"
SUPERCLASS.FollowRotationBoneBehavior = "Instance"
SUPERCLASS.FollowTwistBoneBehavior = "Instance"
SUPERCLASS.ForceField = "Instance"
SUPERCLASS.FormFactorPart = "BasePart"
SUPERCLASS.Frame = "GuiObject"
SUPERCLASS.FriendPages = "Pages"
SUPERCLASS.FriendService = "Instance"
SUPERCLASS.FriendsCallingInstance = "Instance"
SUPERCLASS.FriendsCallingParticipant = "Instance"
SUPERCLASS.FriendsCallingService = "Instance"
SUPERCLASS.FunctionalTest = "Instance"
SUPERCLASS.GameDownloaderService = "Instance"
SUPERCLASS.GamePassService = "Instance"
SUPERCLASS.GameSettings = "Instance"
SUPERCLASS.GamepadService = "Instance"
SUPERCLASS.GamepassService = "Instance"
SUPERCLASS.GeneratedFolder = "Folder"
SUPERCLASS.GenerationService = "Instance"
SUPERCLASS.GenericChallengeService = "Instance"
SUPERCLASS.GenericSettings = "ServiceProvider"
SUPERCLASS.Geometry = "Instance"
SUPERCLASS.GeometryService = "Instance"
SUPERCLASS.GetTextBoundsParams = "Instance"
SUPERCLASS.GlobalDataStore = "Instance"
SUPERCLASS.GlobalSettings = "GenericSettings"
SUPERCLASS.Glue = "JointInstance"
SUPERCLASS.GongService = "Instance"
SUPERCLASS.GroundController = "ControllerBase"
SUPERCLASS.GroupImportData = "BaseImportData"
SUPERCLASS.GroupService = "Instance"
SUPERCLASS.GuiBase = "Instance"
SUPERCLASS.GuiBase2d = "GuiBase"
SUPERCLASS.GuiBase3d = "GuiBase"
SUPERCLASS.GuiButton = "GuiObject"
SUPERCLASS.GuiLabel = "GuiObject"
SUPERCLASS.GuiMain = "ScreenGui"
SUPERCLASS.GuiObject = "GuiBase2d"
SUPERCLASS.GuiService = "Instance"
SUPERCLASS.GuidRegistryService = "Instance"
SUPERCLASS.HSRDataContentProvider = "CacheableContentProvider"
SUPERCLASS.HandleAdornment = "PVAdornment"
SUPERCLASS.Handles = "HandlesBase"
SUPERCLASS.HandlesBase = "PartAdornment"
SUPERCLASS.HapticEffect = "Instance"
SUPERCLASS.HapticService = "Instance"
SUPERCLASS.HapticsService = "Instance"
SUPERCLASS.HarmonyService = "Instance"
SUPERCLASS.Hat = "Accoutrement"
SUPERCLASS.HeapProfilerService = "Instance"
SUPERCLASS.HeatmapQueryService = "Instance"
SUPERCLASS.HeatmapService = "Instance"
SUPERCLASS.HeightmapImporterService = "Instance"
SUPERCLASS.HiddenPlayerService = "Instance"
SUPERCLASS.HiddenSurfaceRemovalAsset = "Instance"
SUPERCLASS.Highlight = "Instance"
SUPERCLASS.HingeConstraint = "Constraint"
SUPERCLASS.Hint = "Message"
SUPERCLASS.Hole = "Feature"
SUPERCLASS.Hopper = "Instance"
SUPERCLASS.HopperBin = "BackpackItem"
SUPERCLASS.HttpRbxApiService = "Instance"
SUPERCLASS.HttpRequest = "Instance"
SUPERCLASS.HttpService = "Instance"
SUPERCLASS.Humanoid = "Instance"
SUPERCLASS.HumanoidController = "Controller"
SUPERCLASS.HumanoidDescription = "Instance"
SUPERCLASS.HumanoidRigDescription = "Instance"
SUPERCLASS.IKControl = "Instance"
SUPERCLASS.ILegacyStudioBridge = "Instance"
SUPERCLASS.IXPService = "Instance"
SUPERCLASS.ImageButton = "GuiButton"
SUPERCLASS.ImageHandleAdornment = "HandleAdornment"
SUPERCLASS.ImageLabel = "GuiLabel"
SUPERCLASS.ImageScreenCaptureService = "Instance"
SUPERCLASS.ImportSession = "Instance"
SUPERCLASS.IncrementalPatchBuilder = "Instance"
SUPERCLASS.InputAction = "Instance"
SUPERCLASS.InputActionLabel = "GuiObject"
SUPERCLASS.InputBinding = "Instance"
SUPERCLASS.InputContext = "Instance"
SUPERCLASS.InputObject = "Instance"
SUPERCLASS.InputReplayService = "Instance"
SUPERCLASS.InsertService = "Instance"
SUPERCLASS.Instance = "Object"
SUPERCLASS.InstanceAdornment = "GuiBase3d"
SUPERCLASS.InstanceExtensionsService = "Instance"
SUPERCLASS.InstanceFileSyncService = "Instance"
SUPERCLASS.InstanceRegistryService = "Instance"
SUPERCLASS.IntConstrainedValue = "ValueBase"
SUPERCLASS.IntValue = "ValueBase"
SUPERCLASS.IntegrityService = "Instance"
SUPERCLASS.IntentService = "Instance"
SUPERCLASS.InternalMessagingService = "Instance"
SUPERCLASS.InternalSyncItem = "Instance"
SUPERCLASS.InternalSyncService = "Instance"
SUPERCLASS.InternalMessagingServiceVerifier = "Instance"
SUPERCLASS.IntersectOperation = "PartOperation"
SUPERCLASS.InventoryPages = "Pages"
SUPERCLASS.JointImportData = "BaseImportData"
SUPERCLASS.JointInstance = "Instance"
SUPERCLASS.JointsService = "Instance"
SUPERCLASS.KeyboardService = "Instance"
SUPERCLASS.Keyframe = "Instance"
SUPERCLASS.KeyframeMarker = "Instance"
SUPERCLASS.KeyframeSequence = "AnimationClip"
SUPERCLASS.KeyframeSequenceProvider = "Instance"
SUPERCLASS.LanguageService = "Instance"
SUPERCLASS.LayerCollector = "GuiBase2d"
SUPERCLASS.LegacyStudioBridge = "ILegacyStudioBridge"
SUPERCLASS.Light = "Instance"
SUPERCLASS.Lighting = "Instance"
SUPERCLASS.LineForce = "Constraint"
SUPERCLASS.LineHandleAdornment = "HandleAdornment"
SUPERCLASS.LinearVelocity = "Constraint"
SUPERCLASS.LinkingService = "Instance"
SUPERCLASS.LiveScriptingService = "Instance"
SUPERCLASS.LiveSyncService = "Instance"
SUPERCLASS.LocalDebuggerConnection = "DebuggerConnection"
SUPERCLASS.LocalScript = "Script"
SUPERCLASS.LocalStorageService = "Instance"
SUPERCLASS.LocalizationService = "Instance"
SUPERCLASS.LocalizationTable = "Instance"
SUPERCLASS.LodDataEntity = "Instance"
SUPERCLASS.LodDataService = "Instance"
SUPERCLASS.LogReporterService = "Instance"
SUPERCLASS.LogService = "Instance"
SUPERCLASS.Logger = "Object"
SUPERCLASS.LoginService = "Instance"
SUPERCLASS.LuaSettings = "Instance"
SUPERCLASS.LuaSourceContainer = "Instance"
SUPERCLASS.LuaWebService = "Instance"
SUPERCLASS.LuauExpression = "Object"
SUPERCLASS.LuauExpressionService = "Instance"
SUPERCLASS.LuauScriptAnalyzerService = "Instance"
SUPERCLASS.MLModelDeliveryService = "Instance"
SUPERCLASS.MLService = "Instance"
SUPERCLASS.MLSession = "Object"
SUPERCLASS.MakeupDescription = "Instance"
SUPERCLASS.ManualGlue = "ManualSurfaceJointInstance"
SUPERCLASS.ManualSurfaceJointInstance = "JointInstance"
SUPERCLASS.ManualWeld = "ManualSurfaceJointInstance"
SUPERCLASS.MarkerCurve = "Instance"
SUPERCLASS.MarketplaceService = "Instance"
SUPERCLASS.MatchmakingService = "Instance"
SUPERCLASS.MaterialGenerationService = "Instance"
SUPERCLASS.MaterialImportData = "BaseImportData"
SUPERCLASS.MaterialService = "Instance"
SUPERCLASS.MaterialVariant = "Instance"
SUPERCLASS.MemStorageConnection = "Instance"
SUPERCLASS.MemStorageService = "Instance"
SUPERCLASS.MemoryStoreDistributedCounter = "Instance"
SUPERCLASS.MemoryStoreHashMap = "Instance"
SUPERCLASS.MemoryStoreHashMapPages = "Pages"
SUPERCLASS.MemoryStoreQueue = "Instance"
SUPERCLASS.MemoryStoreService = "Instance"
SUPERCLASS.MemoryStoreSortedMap = "Instance"
SUPERCLASS.MeshContentProvider = "CacheableContentProvider"
SUPERCLASS.MeshImportData = "BaseImportData"
SUPERCLASS.MeshPart = "TriangleMeshPart"
SUPERCLASS.Message = "Instance"
SUPERCLASS.MessageBusConnection = "Instance"
SUPERCLASS.MessageBusService = "Instance"
SUPERCLASS.MessagingService = "Instance"
SUPERCLASS.MetaBreakpoint = "Instance"
SUPERCLASS.MetaBreakpointContext = "Instance"
SUPERCLASS.MetaBreakpointManager = "Instance"
SUPERCLASS.MicroProfilerService = "Instance"
SUPERCLASS.Model = "PVInstance"
SUPERCLASS.ModelInfoService = "Instance"
SUPERCLASS.ModerationService = "Instance"
SUPERCLASS.ModuleScript = "LuaSourceContainer"
SUPERCLASS.MomentsService = "Instance"
SUPERCLASS.Motor = "JointInstance"
SUPERCLASS.Motor6D = "Motor"
SUPERCLASS.MotorFeature = "Feature"
SUPERCLASS.Mouse = "Instance"
SUPERCLASS.MouseService = "Instance"
SUPERCLASS.MultipleDocumentInterfaceInstance = "Instance"
SUPERCLASS.NegateOperation = "PartOperation"
SUPERCLASS.NetworkClient = "NetworkPeer"
SUPERCLASS.NetworkMarker = "Instance"
SUPERCLASS.NetworkPeer = "Instance"
SUPERCLASS.NetworkReplicator = "Instance"
SUPERCLASS.NetworkServer = "NetworkPeer"
SUPERCLASS.NetworkSettings = "Instance"
SUPERCLASS.NoCollisionConstraint = "Instance"
SUPERCLASS.Noise = "Instance"
SUPERCLASS.NonReplicatedCSGDictionaryService = "FlyweightService"
SUPERCLASS.NotificationService = "Instance"
SUPERCLASS.NumberPose = "PoseBase"
SUPERCLASS.NumberValue = "ValueBase"
SUPERCLASS.ObjectValue = "ValueBase"
SUPERCLASS.OmniRecommendationsService = "Instance"
SUPERCLASS.OpenCloudApiV1 = "Instance"
SUPERCLASS.OpenCloudService = "Instance"
SUPERCLASS.OperationGraph = "Instance"
SUPERCLASS.OrderedDataStore = "GlobalDataStore"
SUPERCLASS.OutfitPages = "Pages"
SUPERCLASS.OutputLink = "Object"
SUPERCLASS.PVAdornment = "GuiBase3d"
SUPERCLASS.PVInstance = "Instance"
SUPERCLASS.PackageLink = "Instance"
SUPERCLASS.PackageService = "Instance"
SUPERCLASS.PackageUIService = "Instance"
SUPERCLASS.Packages = "Instance"
SUPERCLASS.Pages = "Instance"
SUPERCLASS.Pants = "Clothing"
SUPERCLASS.ParabolaAdornment = "PVAdornment"
SUPERCLASS.Part = "FormFactorPart"
SUPERCLASS.PartAdornment = "GuiBase3d"
SUPERCLASS.PartOperation = "TriangleMeshPart"
SUPERCLASS.PartOperationAsset = "Instance"
SUPERCLASS.ParticipantHandle = "Object"
SUPERCLASS.ParticleEmitter = "Instance"
SUPERCLASS.ParticleEmitter2D = "Instance"
SUPERCLASS.PartyEmulatorService = "Instance"
SUPERCLASS.PatchBundlerFileWatch = "Instance"
SUPERCLASS.PatchMapping = "Instance"
SUPERCLASS.Path = "Instance"
SUPERCLASS.Path2D = "GuiBase"
SUPERCLASS.Path3D = "Instance"
SUPERCLASS.PathfindingLink = "Instance"
SUPERCLASS.PathfindingModifier = "Instance"
SUPERCLASS.PathfindingService = "Instance"
SUPERCLASS.PausedState = "Instance"
SUPERCLASS.PausedStateBreakpoint = "PausedState"
SUPERCLASS.PausedStateException = "PausedState"
SUPERCLASS.PerformanceControlService = "Instance"
SUPERCLASS.PermissionsService = "Instance"
SUPERCLASS.PhysicsActivitySensor = "SensorBase"
SUPERCLASS.PhysicsService = "Instance"
SUPERCLASS.PhysicsSettings = "Instance"
SUPERCLASS.PickedFile = "Object"
SUPERCLASS.PinShortcutService = "Instance"
SUPERCLASS.PitchShiftSoundEffect = "SoundEffect"
SUPERCLASS.PlaceAssetIdsService = "Instance"
SUPERCLASS.PlaceSettings = "Instance"
SUPERCLASS.PlaceStatsService = "Instance"
SUPERCLASS.PlacesService = "Instance"
SUPERCLASS.Plane = "PlaneConstraint"
SUPERCLASS.PlaneConstraint = "Constraint"
SUPERCLASS.Platform = "Part"
SUPERCLASS.PlatformCloudStorageService = "Instance"
SUPERCLASS.PlatformFriendsService = "Instance"
SUPERCLASS.PlatformLibraries = "Instance"
SUPERCLASS.Player = "Instance"
SUPERCLASS.PlayerData = "Instance"
SUPERCLASS.PlayerDataService = "Instance"
SUPERCLASS.PlayerEmulatorService = "Instance"
SUPERCLASS.PlayerGui = "BasePlayerGui"
SUPERCLASS.PlayerHydrationService = "Instance"
SUPERCLASS.PlayerListConfiguration = "BaseCoreGuiConfiguration"
SUPERCLASS.PlayerMouse = "Mouse"
SUPERCLASS.PlayerScripts = "Instance"
SUPERCLASS.PlayerViewService = "Instance"
SUPERCLASS.Players = "Instance"
SUPERCLASS.Plugin = "Instance"
SUPERCLASS.PluginAction = "Instance"
SUPERCLASS.PluginCapabilities = "Instance"
SUPERCLASS.PluginConnection = "Object"
SUPERCLASS.PluginConnectionService = "Instance"
SUPERCLASS.PluginDebugService = "Instance"
SUPERCLASS.PluginDragEvent = "Instance"
SUPERCLASS.PluginGui = "LayerCollector"
SUPERCLASS.PluginGuiService = "Instance"
SUPERCLASS.PluginManagementService = "Instance"
SUPERCLASS.PluginManager = "Instance"
SUPERCLASS.PluginManagerInterface = "Instance"
SUPERCLASS.PluginMenu = "Instance"
SUPERCLASS.PluginMouse = "Mouse"
SUPERCLASS.PluginPolicyService = "Instance"
SUPERCLASS.PluginToolbar = "Instance"
SUPERCLASS.PluginToolbarButton = "Instance"
SUPERCLASS.PointLight = "Light"
SUPERCLASS.PointsService = "Instance"
SUPERCLASS.PolicyService = "Instance"
SUPERCLASS.PopLatencyService = "Instance"
SUPERCLASS.Pose = "PoseBase"
SUPERCLASS.PoseBase = "Instance"
SUPERCLASS.PostEffect = "Instance"
SUPERCLASS.Preloaded = "Instance"
SUPERCLASS.PremiumFeaturesService = "Instance"
SUPERCLASS.PrismaticConstraint = "SlidingBallConstraint"
SUPERCLASS.PrivacyPolicyService = "Instance"
SUPERCLASS.ProceduralBehaviorSchedulerService = "Instance"
SUPERCLASS.ProceduralModel = "Model"
SUPERCLASS.ProcessInstancePhysicsService = "Instance"
SUPERCLASS.ProjectService = "Instance"
SUPERCLASS.ProximityPrompt = "Instance"
SUPERCLASS.ProximityPromptService = "Instance"
SUPERCLASS.PublishService = "Instance"
SUPERCLASS.PurchaseService = "Instance"
SUPERCLASS.PyramidHandleAdornment = "HandleAdornment"
SUPERCLASS.QWidgetPluginGui = "PluginGui"
SUPERCLASS.QueueService = "Instance"
SUPERCLASS.RTAnimationTracker = "Instance"
SUPERCLASS.RayValue = "ValueBase"
SUPERCLASS.RbxAnalyticsService = "Instance"
SUPERCLASS.RealtimeMedia = "Instance"
SUPERCLASS.RecommendationPages = "Pages"
SUPERCLASS.RecommendationService = "Instance"
SUPERCLASS.ReflectionMetadata = "Instance"
SUPERCLASS.ReflectionMetadataCallbacks = "Instance"
SUPERCLASS.ReflectionMetadataClass = "ReflectionMetadataItem"
SUPERCLASS.ReflectionMetadataClasses = "Instance"
SUPERCLASS.ReflectionMetadataEnum = "ReflectionMetadataItem"
SUPERCLASS.ReflectionMetadataEnumItem = "ReflectionMetadataItem"
SUPERCLASS.ReflectionMetadataEnums = "Instance"
SUPERCLASS.ReflectionMetadataEvents = "Instance"
SUPERCLASS.ReflectionMetadataFunctions = "Instance"
SUPERCLASS.ReflectionMetadataItem = "Instance"
SUPERCLASS.ReflectionMetadataMember = "ReflectionMetadataItem"
SUPERCLASS.ReflectionMetadataProperties = "Instance"
SUPERCLASS.ReflectionMetadataYieldFunctions = "Instance"
SUPERCLASS.ReflectionService = "Instance"
SUPERCLASS.RelativeGui = "GuiObject"
SUPERCLASS.RemoteCommandService = "Instance"
SUPERCLASS.RemoteCursorService = "Instance"
SUPERCLASS.RemoteDebuggerServer = "Instance"
SUPERCLASS.RemoteEvent = "BaseRemoteEvent"
SUPERCLASS.RemoteFunction = "Instance"
SUPERCLASS.RenderSettings = "Instance"
SUPERCLASS.RenderingTest = "Instance"
SUPERCLASS.ReplicatedFirst = "Instance"
SUPERCLASS.ReplicatedStorage = "Instance"
SUPERCLASS.RequestOrchestratorService = "Instance"
SUPERCLASS.ReverbSoundEffect = "SoundEffect"
SUPERCLASS.RibbonNotificationService = "Instance"
SUPERCLASS.RigidConstraint = "Constraint"
SUPERCLASS.RobloxPluginGuiService = "Instance"
SUPERCLASS.RobloxReplicatedStorage = "Instance"
SUPERCLASS.RobloxSerializableInstance = "Instance"
SUPERCLASS.RobloxServerStorage = "Instance"
SUPERCLASS.RocketPropulsion = "BodyMover"
SUPERCLASS.RodConstraint = "Constraint"
SUPERCLASS.RolloutValidation = "Instance"
SUPERCLASS.RolloutValidationService = "Instance"
SUPERCLASS.RomarkRbxAnalyticsService = "Instance"
SUPERCLASS.RomarkService = "Instance"
SUPERCLASS.RootImportData = "BaseImportData"
SUPERCLASS.RopeConstraint = "Constraint"
SUPERCLASS.Rotate = "JointInstance"
SUPERCLASS.RotateP = "DynamicRotate"
SUPERCLASS.RotateV = "DynamicRotate"
SUPERCLASS.RotationCurve = "Instance"
SUPERCLASS.RtMessagingService = "Instance"
SUPERCLASS.RunService = "Instance"
SUPERCLASS.RunningAverageItemDouble = "StatsItem"
SUPERCLASS.RunningAverageItemInt = "StatsItem"
SUPERCLASS.RunningAverageTimeIntervalItem = "StatsItem"
SUPERCLASS.RuntimeContentService = "Instance"
SUPERCLASS.RuntimeScriptService = "Instance"
SUPERCLASS.SafetyService = "Instance"
SUPERCLASS.SceneAnalysisService = "Instance"
SUPERCLASS.SceneSnapshot = "Object"
SUPERCLASS.ScreenGui = "LayerCollector"
SUPERCLASS.ScreenshotCapture = "Capture"
SUPERCLASS.ScreenshotHud = "Instance"
SUPERCLASS.Script = "BaseScript"
SUPERCLASS.ScriptBuilder = "Instance"
SUPERCLASS.ScriptChangeService = "Instance"
SUPERCLASS.ScriptCloneWatcher = "Instance"
SUPERCLASS.ScriptCloneWatcherHelper = "Instance"
SUPERCLASS.ScriptCommitService = "Instance"
SUPERCLASS.ScriptContext = "Instance"
SUPERCLASS.ScriptDebugger = "Instance"
SUPERCLASS.ScriptDebuggerService = "Instance"
SUPERCLASS.ScriptDocument = "Instance"
SUPERCLASS.ScriptEditorService = "Instance"
SUPERCLASS.ScriptProfilerService = "Instance"
SUPERCLASS.ScriptRegistrationService = "Instance"
SUPERCLASS.ScriptRuntime = "Instance"
SUPERCLASS.ScriptScannerService = "Instance"
SUPERCLASS.ScriptService = "Instance"
SUPERCLASS.ScrollingFrame = "GuiObject"
SUPERCLASS.Seat = "Part"
SUPERCLASS.Selection = "Instance"
SUPERCLASS.SelectionBox = "InstanceAdornment"
SUPERCLASS.SelectionHighlightManager = "Instance"
SUPERCLASS.SelectionLasso = "GuiBase3d"
SUPERCLASS.SelectionPartLasso = "SelectionLasso"
SUPERCLASS.SelectionPointLasso = "SelectionLasso"
SUPERCLASS.SelectionSphere = "PVAdornment"
SUPERCLASS.SelfViewConfiguration = "BaseCoreGuiConfiguration"
SUPERCLASS.SensorBase = "Instance"
SUPERCLASS.SerializationService = "Instance"
SUPERCLASS.ServerReplicator = "NetworkReplicator"
SUPERCLASS.ServerScriptService = "Instance"
SUPERCLASS.ServerStorage = "Instance"
SUPERCLASS.ServiceProvider = "Instance"
SUPERCLASS.ServiceVisibilityService = "Instance"
SUPERCLASS.SessionCheckService = "Instance"
SUPERCLASS.SessionLockingService = "Instance"
SUPERCLASS.SessionService = "Instance"
SUPERCLASS.SessionStorage = "Instance"
SUPERCLASS.SharedTableRegistry = "Instance"
SUPERCLASS.Shirt = "Clothing"
SUPERCLASS.ShirtGraphic = "CharacterAppearance"
SUPERCLASS.SkateboardController = "Controller"
SUPERCLASS.SkateboardPlatform = "Part"
SUPERCLASS.Skin = "CharacterAppearance"
SUPERCLASS.Sky = "Instance"
SUPERCLASS.SlidingBallConstraint = "Constraint"
SUPERCLASS.SlimAnimationDataEntity = "Instance"
SUPERCLASS.SlimAnimationReplicationService = "Instance"
SUPERCLASS.SlimContentProvider = "CacheableContentProvider"
SUPERCLASS.SlimDebugSettings = "Instance"
SUPERCLASS.SlimReplicationService = "Instance"
SUPERCLASS.SlimService = "Instance"
SUPERCLASS.Smoke = "Instance"
SUPERCLASS.SmoothVoxelsUpgraderService = "Instance"
SUPERCLASS.Snap = "JointInstance"
SUPERCLASS.SocialService = "Instance"
SUPERCLASS.SolidModelContentProvider = "CacheableContentProvider"
SUPERCLASS.Sound = "Instance"
SUPERCLASS.SoundEffect = "Instance"
SUPERCLASS.SoundGroup = "Instance"
SUPERCLASS.SoundService = "Instance"
SUPERCLASS.SoundShimService = "Instance"
SUPERCLASS.Sparkles = "Instance"
SUPERCLASS.SpawnLocation = "Part"
SUPERCLASS.SpawnerService = "Instance"
SUPERCLASS.SpecialMesh = "FileMesh"
SUPERCLASS.SphereHandleAdornment = "HandleAdornment"
SUPERCLASS.SpotLight = "Light"
SUPERCLASS.SpringConstraint = "Constraint"
SUPERCLASS.StackFrame = "Instance"
SUPERCLASS.StandalonePluginScripts = "Instance"
SUPERCLASS.StandardPages = "Pages"
SUPERCLASS.StandardQueue = "Instance"
SUPERCLASS.StartPageService = "Instance"
SUPERCLASS.StarterCharacterScripts = "StarterPlayerScripts"
SUPERCLASS.StarterGear = "Instance"
SUPERCLASS.StarterGui = "BasePlayerGui"
SUPERCLASS.StarterPack = "Instance"
SUPERCLASS.StarterPlayer = "Instance"
SUPERCLASS.StarterPlayerScripts = "Instance"
SUPERCLASS.StartupMessageService = "Instance"
SUPERCLASS.StateMachineDefinition = "Instance"
SUPERCLASS.StateMachineTransitionDefinition = "Instance"
SUPERCLASS.Stats = "Instance"
SUPERCLASS.StatsItem = "Instance"
SUPERCLASS.Status = "Model"
SUPERCLASS.StopWatchReporter = "Instance"
SUPERCLASS.StringValue = "ValueBase"
SUPERCLASS.Studio = "Instance"
SUPERCLASS.StudioActionOverride = "Object"
SUPERCLASS.StudioAssetService = "Instance"
SUPERCLASS.StudioAttachment = "Instance"
SUPERCLASS.StudioCallout = "Instance"
SUPERCLASS.StudioCameraService = "Instance"
SUPERCLASS.StudioCaptureService = "Instance"
SUPERCLASS.StudioData = "Instance"
SUPERCLASS.StudioDeviceEmulatorService = "Instance"
SUPERCLASS.StudioDeviceSimulatorService = "Instance"
SUPERCLASS.StudioObjectBase = "Instance"
SUPERCLASS.StudioPublishService = "Instance"
SUPERCLASS.StudioScreenshotCapture = "Instance"
SUPERCLASS.StudioScriptDebugEventListener = "Instance"
SUPERCLASS.StudioSdkService = "Instance"
SUPERCLASS.StudioService = "Instance"
SUPERCLASS.StudioTestService = "Instance"
SUPERCLASS.StudioTheme = "Instance"
SUPERCLASS.StudioUserService = "Instance"
SUPERCLASS.StudioWidget = "StudioObjectBase"
SUPERCLASS.StudioWidgetsService = "Instance"
SUPERCLASS.StyleBase = "Instance"
SUPERCLASS.StyleDerive = "Instance"
SUPERCLASS.StyleLink = "Instance"
SUPERCLASS.StyleQuery = "Instance"
SUPERCLASS.StyleRule = "StyleBase"
SUPERCLASS.StyleSheet = "StyleBase"
SUPERCLASS.StylingService = "Instance"
SUPERCLASS.SunRaysEffect = "PostEffect"
SUPERCLASS.SurfaceAppearance = "Instance"
SUPERCLASS.SurfaceGui = "SurfaceGuiBase"
SUPERCLASS.SurfaceGuiBase = "LayerCollector"
SUPERCLASS.SurfaceLight = "Light"
SUPERCLASS.SurfaceSelection = "PartAdornment"
SUPERCLASS.SwimController = "ControllerBase"
SUPERCLASS.SyncScriptBuilder = "ScriptBuilder"
SUPERCLASS.SystemThemeService = "Instance"
SUPERCLASS.TaskScheduler = "Instance"
SUPERCLASS.Team = "Instance"
SUPERCLASS.TeamCreateData = "Instance"
SUPERCLASS.TeamCreatePublishService = "Instance"
SUPERCLASS.TeamCreateService = "Instance"
SUPERCLASS.Teams = "Instance"
SUPERCLASS.TelemetryService = "Instance"
SUPERCLASS.TeleportAsyncResult = "Instance"
SUPERCLASS.TeleportOptions = "Instance"
SUPERCLASS.TeleportService = "Instance"
SUPERCLASS.TemporaryCageMeshProvider = "Instance"
SUPERCLASS.TemporaryScriptService = "Instance"
SUPERCLASS.Terrain = "BasePart"
SUPERCLASS.TerrainDetail = "Instance"
SUPERCLASS.TerrainIterateOperation = "Object"
SUPERCLASS.TerrainModifyOperation = "Object"
SUPERCLASS.TerrainReadOperation = "Object"
SUPERCLASS.TerrainRegion = "Instance"
SUPERCLASS.TerrainWriteOperation = "Object"
SUPERCLASS.TestCase = "Object"
SUPERCLASS.TestCoordinatorService = "Instance"
SUPERCLASS.TestExecutionContext = "Object"
SUPERCLASS.TestFailure = "Object"
SUPERCLASS.TestResult = "Object"
SUPERCLASS.TestRunResult = "Object"
SUPERCLASS.TestService = "Instance"
SUPERCLASS.TestSuite = "Object"
SUPERCLASS.TextBox = "GuiObject"
SUPERCLASS.TextBoxService = "Instance"
SUPERCLASS.TextButton = "GuiButton"
SUPERCLASS.TextChannel = "Instance"
SUPERCLASS.TextChannelWindow = "GuiObject"
SUPERCLASS.TextChatCommand = "Instance"
SUPERCLASS.TextChatConfigurations = "Instance"
SUPERCLASS.TextChatMessage = "Instance"
SUPERCLASS.TextChatMessageProperties = "Instance"
SUPERCLASS.TextChatService = "Instance"
SUPERCLASS.TextDocument = "Instance"
SUPERCLASS.TextFilterResult = "Instance"
SUPERCLASS.TextFilterTranslatedResult = "Instance"
SUPERCLASS.TextGenerator = "Instance"
SUPERCLASS.TextLabel = "GuiLabel"
SUPERCLASS.TextService = "Instance"
SUPERCLASS.TextSource = "Instance"
SUPERCLASS.Texture = "Decal"
SUPERCLASS.TextureGenerationPartGroup = "Instance"
SUPERCLASS.TextureGenerationService = "Instance"
SUPERCLASS.TextureGenerationUnwrappingRequest = "Instance"
SUPERCLASS.ThirdPartyUserService = "Instance"
SUPERCLASS.ThreadState = "Instance"
SUPERCLASS.TimerService = "Instance"
SUPERCLASS.ToastNotificationService = "Instance"
SUPERCLASS.Tool = "BackpackItem"
SUPERCLASS.Torque = "Constraint"
SUPERCLASS.TorsionSpringConstraint = "Constraint"
SUPERCLASS.TotalCountTimeIntervalItem = "StatsItem"
SUPERCLASS.TouchInputService = "Instance"
SUPERCLASS.TouchTransmitter = "Instance"
SUPERCLASS.TraceRouteService = "Instance"
SUPERCLASS.TracerService = "Instance"
SUPERCLASS.TrackerLodController = "Instance"
SUPERCLASS.TrackerStreamAnimation = "Instance"
SUPERCLASS.Trail = "Instance"
SUPERCLASS.Translator = "Instance"
SUPERCLASS.TremoloSoundEffect = "SoundEffect"
SUPERCLASS.TriangleMeshPart = "BasePart"
SUPERCLASS.TrussPart = "BasePart"
SUPERCLASS.TutorialService = "Instance"
SUPERCLASS.Tween = "TweenBase"
SUPERCLASS.TweenBase = "Instance"
SUPERCLASS.TweenService = "Instance"
SUPERCLASS.UGCAvatarService = "Instance"
SUPERCLASS.UGCValidationService = "Instance"
SUPERCLASS.UIAspectRatioConstraint = "UIConstraint"
SUPERCLASS.UIBase = "Instance"
SUPERCLASS.UIBlur = "UIComponent"
SUPERCLASS.UIComponent = "UIBase"
SUPERCLASS.UIConstraint = "UIComponent"
SUPERCLASS.UICorner = "UIComponent"
SUPERCLASS.UIDragDetector = "UIComponent"
SUPERCLASS.UIDragDetectorService = "Instance"
SUPERCLASS.UIFlexItem = "UIComponent"
SUPERCLASS.UIGradient = "UIComponent"
SUPERCLASS.UIGridLayout = "UIGridStyleLayout"
SUPERCLASS.UIGridStyleLayout = "UILayout"
SUPERCLASS.UILayout = "UIComponent"
SUPERCLASS.UIListLayout = "UIGridStyleLayout"
SUPERCLASS.UIPadding = "UIComponent"
SUPERCLASS.UIPageLayout = "UIGridStyleLayout"
SUPERCLASS.UIScale = "UIComponent"
SUPERCLASS.UIShadow = "UIComponent"
SUPERCLASS.UISizeConstraint = "UIConstraint"
SUPERCLASS.UIStroke = "UIComponent"
SUPERCLASS.UITableLayout = "UIGridStyleLayout"
SUPERCLASS.UITextSizeConstraint = "UIConstraint"
SUPERCLASS.UnionOperation = "PartOperation"
SUPERCLASS.UniqueIdLookupService = "Instance"
SUPERCLASS.UniversalConstraint = "Constraint"
SUPERCLASS.UnreliableRemoteEvent = "BaseRemoteEvent"
SUPERCLASS.UnvalidatedAssetService = "Instance"
SUPERCLASS.UserGameSettings = "Instance"
SUPERCLASS.UserInputService = "Instance"
SUPERCLASS.UserService = "Instance"
SUPERCLASS.UserSettings = "GenericSettings"
SUPERCLASS.UserStorageService = "LocalStorageService"
SUPERCLASS.VRService = "Instance"
SUPERCLASS.VRStatusService = "Instance"
SUPERCLASS.ValueBase = "Instance"
SUPERCLASS.ValueCurve = "Instance"
SUPERCLASS.Vector3Curve = "Instance"
SUPERCLASS.Vector3Value = "ValueBase"
SUPERCLASS.VectorForce = "Constraint"
SUPERCLASS.VehicleController = "Controller"
SUPERCLASS.VehicleSeat = "BasePart"
SUPERCLASS.VelocityMotor = "JointInstance"
SUPERCLASS.VersionControlService = "Instance"
SUPERCLASS.VideoCapture = "Capture"
SUPERCLASS.VideoCaptureService = "Instance"
SUPERCLASS.VideoDeviceInput = "Instance"
SUPERCLASS.VideoDisplay = "GuiObject"
SUPERCLASS.VideoFrame = "GuiObject"
SUPERCLASS.VideoPlayer = "Instance"
SUPERCLASS.VideoSampler = "Object"
SUPERCLASS.VideoScreenCaptureService = "Instance"
SUPERCLASS.VideoService = "Instance"
SUPERCLASS.ViewportCamera = "Camera"
SUPERCLASS.ViewportFrame = "GuiObject"
SUPERCLASS.VirtualInput = "Object"
SUPERCLASS.VirtualInputManager = "Instance"
SUPERCLASS.VirtualUser = "Instance"
SUPERCLASS.VisibilityCheckDispatcher = "Instance"
SUPERCLASS.Visit = "Instance"
SUPERCLASS.VisualizationMode = "Instance"
SUPERCLASS.VisualizationModeCategory = "Instance"
SUPERCLASS.VisualizationModeService = "Instance"
SUPERCLASS.VoiceChatInternal = "Instance"
SUPERCLASS.VoiceChatService = "Instance"
SUPERCLASS.VoxelBuffer = "Object"
SUPERCLASS.WebSocketClient = "Instance"
SUPERCLASS.WebSocketService = "Instance"
SUPERCLASS.WebStreamClient = "Object"
SUPERCLASS.WebViewService = "Instance"
SUPERCLASS.WedgePart = "FormFactorPart"
SUPERCLASS.Weld = "JointInstance"
SUPERCLASS.WeldConstraint = "Instance"
SUPERCLASS.WindowProtocolService = "Instance"
SUPERCLASS.Wire = "Instance"
SUPERCLASS.WireframeHandleAdornment = "HandleAdornment"
SUPERCLASS.Workspace = "WorldRoot"
SUPERCLASS.WorkspaceAnnotation = "Annotation"
SUPERCLASS.WorldModel = "WorldRoot"
SUPERCLASS.WorldRoot = "Model"
SUPERCLASS.WrapContentProvider = "CacheableContentProvider"
SUPERCLASS.WrapDeformer = "BaseWrap"
SUPERCLASS.WrapLayer = "BaseWrap"
SUPERCLASS.WrapTarget = "BaseWrap"
SUPERCLASS.WrapTextureTransfer = "Instance"

local CREATABLE: { [string]: boolean } = {}
CREATABLE.Accessory = true
CREATABLE.AccessoryDescription = true
CREATABLE.Accoutrement = true
CREATABLE.Actor = true
CREATABLE.AdGui = true
CREATABLE.AdPlacement = true
CREATABLE.AdPortal = true
CREATABLE.AdvancedDragger = true
CREATABLE.AirController = true
CREATABLE.AlignOrientation = true
CREATABLE.AlignPosition = true
CREATABLE.AngularVelocity = true
CREATABLE.Animation = true
CREATABLE.AnimationConstraint = true
CREATABLE.AnimationController = true
CREATABLE.AnimationGraphDefinition = true
CREATABLE.AnimationNodeDefinition = true
CREATABLE.AnimationPlayer = true
CREATABLE.AnimationRigData = true
CREATABLE.AnimationValueNodeDefinition = true
CREATABLE.AnimationValueOutputDefinition = true
CREATABLE.Animator = true
CREATABLE.Annotation = true
CREATABLE.ArcHandles = true
CREATABLE.Atmosphere = true
CREATABLE.AtmosphereSensor = true
CREATABLE.Attachment = true
CREATABLE.AudioAnalyzer = true
CREATABLE.AudioChannelMixer = true
CREATABLE.AudioChannelSplitter = true
CREATABLE.AudioChorus = true
CREATABLE.AudioCompressor = true
CREATABLE.AudioDeviceInput = true
CREATABLE.AudioDeviceOutput = true
CREATABLE.AudioDistortion = true
CREATABLE.AudioEcho = true
CREATABLE.AudioEmitter = true
CREATABLE.AudioEqualizer = true
CREATABLE.AudioFader = true
CREATABLE.AudioFilter = true
CREATABLE.AudioFlanger = true
CREATABLE.AudioGate = true
CREATABLE.AudioLimiter = true
CREATABLE.AudioListener = true
CREATABLE.AudioPitchShifter = true
CREATABLE.AudioPlayer = true
CREATABLE.AudioRecorder = true
CREATABLE.AudioReverb = true
CREATABLE.AudioSearchParams = true
CREATABLE.AudioSpeechToText = true
CREATABLE.AudioStreamReader = true
CREATABLE.AudioStreamWriter = true
CREATABLE.AudioTextToSpeech = true
CREATABLE.AudioTremolo = true
CREATABLE.AudioWindSynthesizer = true
CREATABLE.AuroraScript = true
CREATABLE.AvatarAbilityRules = true
CREATABLE.AvatarAccessoryRules = true
CREATABLE.AvatarAnimationRules = true
CREATABLE.AvatarBodyRules = true
CREATABLE.AvatarClothingRules = true
CREATABLE.AvatarCollisionRules = true
CREATABLE.AvatarEffectDescription = true
CREATABLE.AvatarRules = true
CREATABLE.Backpack = true
CREATABLE.BallSocketConstraint = true
CREATABLE.Beam = true
CREATABLE.BillboardGui = true
CREATABLE.BinaryStringValue = true
CREATABLE.BindableEvent = true
CREATABLE.BindableFunction = true
CREATABLE.BlockMesh = true
CREATABLE.BloomEffect = true
CREATABLE.BlurEffect = true
CREATABLE.BodyAngularVelocity = true
CREATABLE.BodyColors = true
CREATABLE.BodyForce = true
CREATABLE.BodyGyro = true
CREATABLE.BodyPartDescription = true
CREATABLE.BodyPosition = true
CREATABLE.BodyThrust = true
CREATABLE.BodyVelocity = true
CREATABLE.Bone = true
CREATABLE.BoolValue = true
CREATABLE.BoxHandleAdornment = true
CREATABLE.Breakpoint = true
CREATABLE.BrickColorValue = true
CREATABLE.BubbleChatMessageProperties = true
CREATABLE.BuoyancySensor = true
CREATABLE.CFrameValue = true
CREATABLE.CSGDictionaryService = true
CREATABLE.Camera = true
CREATABLE.CanvasGroup = true
CREATABLE.CharacterMesh = true
CREATABLE.ChorusSoundEffect = true
CREATABLE.ClickDetector = true
CREATABLE.ClimbController = true
CREATABLE.Clouds = true
CREATABLE.Color3Value = true
CREATABLE.ColorCorrectionEffect = true
CREATABLE.ColorGradingEffect = true
CREATABLE.CompositeValueCurve = true
CREATABLE.CompressorSoundEffect = true
CREATABLE.ConeHandleAdornment = true
CREATABLE.Configuration = true
CREATABLE.ControlState = true
CREATABLE.ControllerManager = true
CREATABLE.ControllerPartSensor = true
CREATABLE.CornerWedgePart = true
CREATABLE.CurveAnimation = true
CREATABLE.CustomEvent = true
CREATABLE.CustomEventReceiver = true
CREATABLE.CustomLog = true
CREATABLE.CylinderHandleAdornment = true
CREATABLE.CylinderMesh = true
CREATABLE.CylindricalConstraint = true
CREATABLE.DataStoreGetOptions = true
CREATABLE.DataStoreIncrementOptions = true
CREATABLE.DataStoreOptions = true
CREATABLE.DataStoreSetOptions = true
CREATABLE.DebuggerWatch = true
CREATABLE.Decal = true
CREATABLE.DepthOfFieldEffect = true
CREATABLE.Dialog = true
CREATABLE.DialogChoice = true
CREATABLE.DigitsRigDescription = true
CREATABLE.DistortionSoundEffect = true
CREATABLE.DoubleConstrainedValue = true
CREATABLE.DragDetector = true
CREATABLE.Dragger = true
CREATABLE.EchoSoundEffect = true
CREATABLE.EqualizerSoundEffect = true
CREATABLE.EulerRotationCurve = true
CREATABLE.ExperienceInviteOptions = true
CREATABLE.ExplorerFilter = true
CREATABLE.Explosion = true
CREATABLE.FaceControls = true
CREATABLE.FeatureMatchingTable = true
CREATABLE.FileMesh = true
CREATABLE.Fire = true
CREATABLE.Flag = true
CREATABLE.FlagStand = true
CREATABLE.FlangeSoundEffect = true
CREATABLE.FloatCurve = true
CREATABLE.FloorWire = true
CREATABLE.FluidForceSensor = true
CREATABLE.FlyweightService = true
CREATABLE.Folder = true
CREATABLE.FollowRotationBoneBehavior = true
CREATABLE.FollowTwistBoneBehavior = true
CREATABLE.ForceField = true
CREATABLE.Frame = true
CREATABLE.FunctionalTest = true
CREATABLE.GeneratedFolder = true
CREATABLE.GetTextBoundsParams = true
CREATABLE.Glue = true
CREATABLE.GroundController = true
CREATABLE.GuiMain = true
CREATABLE.Handles = true
CREATABLE.HapticEffect = true
CREATABLE.Hat = true
CREATABLE.HeightmapImporterService = true
CREATABLE.HiddenSurfaceRemovalAsset = true
CREATABLE.Highlight = true
CREATABLE.HingeConstraint = true
CREATABLE.Hint = true
CREATABLE.Hole = true
CREATABLE.HopperBin = true
CREATABLE.Humanoid = true
CREATABLE.HumanoidController = true
CREATABLE.HumanoidDescription = true
CREATABLE.HumanoidRigDescription = true
CREATABLE.IKControl = true
CREATABLE.ImageButton = true
CREATABLE.ImageHandleAdornment = true
CREATABLE.ImageLabel = true
CREATABLE.InputAction = true
CREATABLE.InputActionLabel = true
CREATABLE.InputBinding = true
CREATABLE.InputContext = true
CREATABLE.IntConstrainedValue = true
CREATABLE.IntValue = true
CREATABLE.InternalSyncItem = true
CREATABLE.IntersectOperation = true
CREATABLE.Keyframe = true
CREATABLE.KeyframeMarker = true
CREATABLE.KeyframeSequence = true
CREATABLE.LineForce = true
CREATABLE.LineHandleAdornment = true
CREATABLE.LinearVelocity = true
CREATABLE.LocalScript = true
CREATABLE.LocalizationTable = true
CREATABLE.MakeupDescription = true
CREATABLE.ManualGlue = true
CREATABLE.ManualWeld = true
CREATABLE.MarkerCurve = true
CREATABLE.MaterialVariant = true
CREATABLE.MemoryStoreService = true
CREATABLE.MeshPart = true
CREATABLE.Message = true
CREATABLE.Model = true
CREATABLE.ModuleScript = true
CREATABLE.Motor = true
CREATABLE.Motor6D = true
CREATABLE.MotorFeature = true
CREATABLE.NegateOperation = true
CREATABLE.NoCollisionConstraint = true
CREATABLE.Noise = true
CREATABLE.NonReplicatedCSGDictionaryService = true
CREATABLE.NumberPose = true
CREATABLE.NumberValue = true
CREATABLE.ObjectValue = true
CREATABLE.OperationGraph = true
CREATABLE.Pants = true
CREATABLE.ParabolaAdornment = true
CREATABLE.Part = true
CREATABLE.PartOperation = true
CREATABLE.PartOperationAsset = true
CREATABLE.ParticleEmitter = true
CREATABLE.ParticleEmitter2D = true
CREATABLE.Path2D = true
CREATABLE.Path3D = true
CREATABLE.PathfindingLink = true
CREATABLE.PathfindingModifier = true
CREATABLE.PhysicsActivitySensor = true
CREATABLE.PitchShiftSoundEffect = true
CREATABLE.Plane = true
CREATABLE.PlaneConstraint = true
CREATABLE.Player = true
CREATABLE.PluginAction = true
CREATABLE.PluginCapabilities = true
CREATABLE.PointLight = true
CREATABLE.Pose = true
CREATABLE.PrismaticConstraint = true
CREATABLE.ProceduralModel = true
CREATABLE.ProximityPrompt = true
CREATABLE.ProximityPromptService = true
CREATABLE.PyramidHandleAdornment = true
CREATABLE.RTAnimationTracker = true
CREATABLE.RayValue = true
CREATABLE.RealtimeMedia = true
CREATABLE.ReflectionMetadata = true
CREATABLE.ReflectionMetadataCallbacks = true
CREATABLE.ReflectionMetadataClass = true
CREATABLE.ReflectionMetadataClasses = true
CREATABLE.ReflectionMetadataEnum = true
CREATABLE.ReflectionMetadataEnumItem = true
CREATABLE.ReflectionMetadataEnums = true
CREATABLE.ReflectionMetadataEvents = true
CREATABLE.ReflectionMetadataFunctions = true
CREATABLE.ReflectionMetadataMember = true
CREATABLE.ReflectionMetadataProperties = true
CREATABLE.ReflectionMetadataYieldFunctions = true
CREATABLE.RelativeGui = true
CREATABLE.RemoteEvent = true
CREATABLE.RemoteFunction = true
CREATABLE.RenderingTest = true
CREATABLE.ReverbSoundEffect = true
CREATABLE.RigidConstraint = true
CREATABLE.RocketPropulsion = true
CREATABLE.RodConstraint = true
CREATABLE.RopeConstraint = true
CREATABLE.Rotate = true
CREATABLE.RotateP = true
CREATABLE.RotateV = true
CREATABLE.RotationCurve = true
CREATABLE.ScreenGui = true
CREATABLE.Script = true
CREATABLE.ScrollingFrame = true
CREATABLE.Seat = true
CREATABLE.SelectionBox = true
CREATABLE.SelectionPartLasso = true
CREATABLE.SelectionPointLasso = true
CREATABLE.SelectionSphere = true
CREATABLE.Shirt = true
CREATABLE.ShirtGraphic = true
CREATABLE.SkateboardController = true
CREATABLE.SkateboardPlatform = true
CREATABLE.Skin = true
CREATABLE.Sky = true
CREATABLE.Smoke = true
CREATABLE.Snap = true
CREATABLE.Sound = true
CREATABLE.SoundGroup = true
CREATABLE.Sparkles = true
CREATABLE.SpawnLocation = true
CREATABLE.SpecialMesh = true
CREATABLE.SphereHandleAdornment = true
CREATABLE.SpotLight = true
CREATABLE.SpringConstraint = true
CREATABLE.StandalonePluginScripts = true
CREATABLE.StarterGear = true
CREATABLE.StateMachineDefinition = true
CREATABLE.StateMachineTransitionDefinition = true
CREATABLE.StringValue = true
CREATABLE.StudioAttachment = true
CREATABLE.StudioCallout = true
CREATABLE.StyleDerive = true
CREATABLE.StyleLink = true
CREATABLE.StyleQuery = true
CREATABLE.StyleRule = true
CREATABLE.StyleSheet = true
CREATABLE.SunRaysEffect = true
CREATABLE.SurfaceAppearance = true
CREATABLE.SurfaceGui = true
CREATABLE.SurfaceLight = true
CREATABLE.SurfaceSelection = true
CREATABLE.SwimController = true
CREATABLE.Team = true
CREATABLE.TeleportOptions = true
CREATABLE.TerrainDetail = true
CREATABLE.TerrainRegion = true
CREATABLE.TestService = true
CREATABLE.TextBox = true
CREATABLE.TextButton = true
CREATABLE.TextChannel = true
CREATABLE.TextChannelWindow = true
CREATABLE.TextChatCommand = true
CREATABLE.TextChatMessageProperties = true
CREATABLE.TextDocument = true
CREATABLE.TextGenerator = true
CREATABLE.TextLabel = true
CREATABLE.Texture = true
CREATABLE.Tool = true
CREATABLE.Torque = true
CREATABLE.TorsionSpringConstraint = true
CREATABLE.TrackerStreamAnimation = true
CREATABLE.Trail = true
CREATABLE.TremoloSoundEffect = true
CREATABLE.TrussPart = true
CREATABLE.Tween = true
CREATABLE.UIAspectRatioConstraint = true
CREATABLE.UIBlur = true
CREATABLE.UICorner = true
CREATABLE.UIDragDetector = true
CREATABLE.UIFlexItem = true
CREATABLE.UIGradient = true
CREATABLE.UIGridLayout = true
CREATABLE.UIListLayout = true
CREATABLE.UIPadding = true
CREATABLE.UIPageLayout = true
CREATABLE.UIScale = true
CREATABLE.UIShadow = true
CREATABLE.UISizeConstraint = true
CREATABLE.UIStroke = true
CREATABLE.UITableLayout = true
CREATABLE.UITextSizeConstraint = true
CREATABLE.UnionOperation = true
CREATABLE.UniversalConstraint = true
CREATABLE.UnreliableRemoteEvent = true
CREATABLE.ValueCurve = true
CREATABLE.Vector3Curve = true
CREATABLE.Vector3Value = true
CREATABLE.VectorForce = true
CREATABLE.VehicleController = true
CREATABLE.VehicleSeat = true
CREATABLE.VelocityMotor = true
CREATABLE.VideoDeviceInput = true
CREATABLE.VideoDisplay = true
CREATABLE.VideoFrame = true
CREATABLE.VideoPlayer = true
CREATABLE.ViewportCamera = true
CREATABLE.ViewportFrame = true
CREATABLE.VirtualInputManager = true
CREATABLE.VisualizationMode = true
CREATABLE.VisualizationModeCategory = true
CREATABLE.WedgePart = true
CREATABLE.Weld = true
CREATABLE.WeldConstraint = true
CREATABLE.Wire = true
CREATABLE.WireframeHandleAdornment = true
CREATABLE.WorkspaceAnnotation = true
CREATABLE.WorldModel = true
CREATABLE.WrapDeformer = true
CREATABLE.WrapLayer = true
CREATABLE.WrapTarget = true
CREATABLE.WrapTextureTransfer = true

function defaults.getSuperclass(className: string): string?
	return SUPERCLASS[className]
end

function defaults.isCreatable(className: string): boolean
	return CREATABLE[className] == true
end

function defaults.isA(className: string, targetClass: string): boolean
	if targetClass == "Object" or targetClass == "Instance" or className == targetClass then
		return true
	end
	local cur: string? = className
	local guard = 0
	while cur and guard < 24 do
		if cur == targetClass then
			return true
		end
		cur = SUPERCLASS[cur]
		guard += 1
	end
	return false
end
type Builder = (enum: (string, string) -> any, M: any) -> { [string]: any }

local CLASS_PROPS: { [string]: Builder } = {}

local function def(cls: string, fn: Builder)
	CLASS_PROPS[cls] = fn
end

def("BasePart", function(enum, M): { [string]: any }
	local V3, CF, C3, BC = M.Vector3, M.CFrame, M.Color3, M.BrickColor
	return {
		Size = V3.new(4, 1, 2),
		CFrame = CF.new(0, 0, 0),
		Position = V3.new(0, 0, 0),
		Orientation = V3.new(0, 0, 0),
		Rotation = V3.new(0, 0, 0),
		Anchored = false,
		CanCollide = true,
		CanTouch = true,
		CanQuery = true,
		Transparency = 0,
		Reflectance = 0,
		Massless = false,
		Locked = false,
		CastShadow = true,
		Archivable = true,
		Color = C3.fromRGB(163, 162, 165),
		BrickColor = BC.new(194),
		Material = enum("Material", "Plastic"),
		TopSurface = enum("SurfaceType", "Smooth"),
		BottomSurface = enum("SurfaceType", "Smooth"),
		Velocity = V3.new(0, 0, 0),
		AssemblyLinearVelocity = V3.new(0, 0, 0),
		AssemblyAngularVelocity = V3.new(0, 0, 0),
		PivotOffset = CF.identity,
		CustomPhysicalProperties = nil,
		Friction = 0.3,
		Elasticity = 0.5,
		NetworkIsSleeping = false,
		PredictionMode = enum("PredictionMode", "Automatic"),
		CollisionGroup = "Default",
	}
end)

def("Part", function(enum): { [string]: any }
	return {
		Shape = enum("PartType", "Block"),
		TopSurface = enum("SurfaceType", "Studs"),
		BottomSurface = enum("SurfaceType", "Inlet"),
	}
end)

def("MeshPart", function(): { [string]: any }
	return { MeshId = "", TextureID = "" }
end)

def("Seat", function(): { [string]: any }
	return { Disabled = false, Occupant = nil }
end)

def("VehicleSeat", function(): { [string]: any }
	return {
		MaxSpeed = 25,
		Torque = 10,
		TurnSpeed = 1,
		Throttle = 0,
		Steer = 0,
		Disabled = false,
		Occupant = nil,
	}
end)

def("SpawnLocation", function(): { [string]: any }
	return {
		AllowTeamChangeOnTouch = false,
		Duration = 0,
		Enabled = true,
		Neutral = true,
	}
end)

def("Model", function(_enum, M): { [string]: any }
	return {
		PrimaryPart = nil,
		WorldPivot = M.CFrame.identity,
	}
end)

def("Workspace", function(): { [string]: any }
	return {
		Gravity = 196.1999969482422,
		FallenPartsDestroyHeight = -500,
		DistributedGameTime = 0,
		StreamingEnabled = false,
		CurrentCamera = nil,
		Terrain = nil,
	}
end)

def("Terrain", function(enum, M): { [string]: any }
	return {
		Material = enum("Material", "Plastic"),
		Anchored = true,
		Locked = true,
		WaterColor = M.Color3.fromRGB(12, 84, 92),
		WaterReflectance = 1,
		WaterTransparency = 0.3,
		WaterWaveSize = 0.15,
		WaterWaveSpeed = 10,
		GrassLength = 0.7,
		Decoration = false,
		IsSmooth = true,
		MaxExtents = M.Region3int16.new(M.Vector3int16.new(-16384, -16384, -16384), M.Vector3int16.new(16384, 16384, 16384)),
	}
end)

def("Folder", function(): { [string]: any } return {} end)
def("Configuration", function(): { [string]: any } return {} end)

def("Camera", function(enum, M): { [string]: any }
	return {
		FieldOfView = 70,
		CFrame = M.CFrame.lookAt(M.Vector3.new(0, 12, 24), M.Vector3.new(0, 4, 0)),
		Focus = M.CFrame.new(0, 4, 0),
		ViewportSize = M.Vector2.new(1920, 1080),
		CameraType = enum("CameraType", "Custom"),
		CameraSubject = nil,
		OrthographicMode = enum("OrthographicMode", "Vertical"),
		OrthographicSize = 10,
		ProjectionType = enum("ProjectionType", "Perspective"),
	}
end)

def("Humanoid", function(enum, M): { [string]: any }
	return {
		WalkSpeed = 16,
		JumpPower = 50,
		JumpHeight = 7.199999809265137,
		UseJumpPower = true,
		Health = 100,
		MaxHealth = 100,
		AutoRotate = true,
		HipHeight = 0,
		HealthDisplayDistance = 100,
		NameDisplayDistance = 100,
		DisplayDistanceType = enum("HumanoidDisplayDistanceType", "Viewer"),
		AutoJumpEnabled = true,
		AutomaticScalingEnabled = true,
		FloorMaterial = enum("Material", "Air"),
		RequiresNeck = true,
		RigType = enum("HumanoidRigType", "R6"),
		Sit = false,
		PlatformStand = false,
		MoveDirection = M.Vector3.zero,
		SeatPart = nil,
	}
end)

def("Animator", function(): { [string]: any } return {} end)

def("Sound", function(enum): { [string]: any }
	return {
		Volume = 0.5,
		PlaybackSpeed = 1,
		Looped = false,
		SoundId = "",
		PlayOnRemove = false,
		TimePosition = 0,
		TimeLength = 0,
		IsPlaying = false,
		Playing = false,
		RollOffMode = enum("RollOffMode", "Inverse"),
		RollOffMinDistance = 10,
		RollOffMaxDistance = 10000,
	}
end)

def("GuiBase2d", function(_enum, M): { [string]: any }
	return {
		AbsolutePosition = M.Vector2.zero,
		AbsoluteSize = M.Vector2.new(1920, 1080),
		AbsoluteRotation = 0,
	}
end)

def("LayerCollector", function(enum): { [string]: any }
	return {
		ResetOnSpawn = true,
		Enabled = true,
		ZIndexBehavior = enum("ZIndexBehavior", "Sibling"),
	}
end)

def("ScreenGui", function(): { [string]: any }
	return { DisplayOrder = 0, IgnoreGuiInset = false }
end)

def("BillboardGui", function(enum, M): { [string]: any }
	return {
		Active = false,
		Adornee = nil,
		AlwaysOnTop = false,
		Brightness = 1,
		ClipsDescendants = false,
		Enabled = true,
		LightInfluence = 0,
		MaxDistance = math.huge,
		ResetOnSpawn = true,
		Size = M.UDim2.fromOffset(200, 50),
		StudsOffset = M.Vector3.zero,
		ZIndexBehavior = enum("ZIndexBehavior", "Sibling"),
	}
end)

def("SurfaceGui", function(enum, M): { [string]: any }
	return {
		Adornee = nil,
		Face = enum("NormalId", "Front"),
		CanvasSize = M.Vector2.new(800, 600),
	}
end)

def("GuiObject", function(_enum, M): { [string]: any }
	return {
		Position = M.UDim2.new(0, 0, 0, 0),
		Size = M.UDim2.new(0, 100, 0, 100),
		AnchorPoint = M.Vector2.zero,
		BackgroundColor3 = M.Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		BorderColor3 = M.Color3.fromRGB(27, 42, 53),
		BorderSizePixel = 1,
		Visible = true,
		Active = false,
		ClipsDescendants = false,
		Draggable = false,
		Selectable = false,
		LayoutOrder = 0,
		Rotation = 0,
		ZIndex = 1,
	}
end)

def("Frame", function(): { [string]: any } return {} end)

def("ScrollingFrame", function(enum, M): { [string]: any }
	return {
		AbsoluteCanvasSize = M.Vector2.zero,
		AbsoluteWindowSize = M.Vector2.zero,
		BottomImage = "rbxasset://textures/ui/Scroll/scroll-bottom.png",
		CanvasPosition = M.Vector2.zero,
		CanvasSize = M.UDim2.new(0, 0, 2, 0),
		ElasticBehavior = enum("ElasticBehavior", "WhenScrollable"),
		HorizontalScrollBarInset = enum("ScrollBarInset", "None"),
		MidImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
		ScrollBarImageColor3 = M.Color3.new(1, 1, 1),
		ScrollBarImageTransparency = 0,
		ScrollBarThickness = 12,
		ScrollingDirection = enum("ScrollingDirection", "XY"),
		ScrollingEnabled = true,
		TopImage = "rbxasset://textures/ui/Scroll/scroll-top.png",
		VerticalScrollBarInset = enum("ScrollBarInset", "None"),
	}
end)

local function textDefaults(enum: (string, string) -> any, M: any): { [string]: any }
	return {
		Text = "",
		TextScaled = false,
		TextWrapped = false,
		TextSize = 14,
		TextColor3 = M.Color3.new(0, 0, 0),
		TextTransparency = 0,
		Font = enum("Font", "Legacy"),
		RichText = false,
		LineHeight = 1,
		MaxVisibleGraphemes = -1,
		TextXAlignment = enum("TextXAlignment", "Center"),
		TextYAlignment = enum("TextYAlignment", "Center"),
	}
end

def("TextLabel", textDefaults)
def("TextButton", textDefaults)
def("TextBox", function(enum, M): { [string]: any }
	local d = textDefaults(enum, M)
	d.PlaceholderText = ""
	d.ClearTextOnFocus = true
	return d
end)

local function imageDefaults(enum: (string, string) -> any, M: any): { [string]: any }
	return {
		Image = "",
		ImageColor3 = M.Color3.new(1, 1, 1),
		ImageTransparency = 0,
		ScaleType = enum("ScaleType", "Stretch"),
		SliceCenter = M.Rect.new(0, 0, 0, 0),
		SliceScale = 1,
		TileSize = M.UDim2.new(1, 0, 1, 0),
	}
end
def("ImageLabel", imageDefaults)
def("ImageButton", imageDefaults)

def("UICorner", function(_enum, M): { [string]: any }
	return { CornerRadius = M.UDim.new(0, 8) }
end)
def("UIStroke", function(enum, M): { [string]: any }
	return {
		Color = M.Color3.new(0, 0, 0),
		Thickness = 1,
		Transparency = 0,
		Enabled = true,
		ZIndex = 1,
		LineJoinMode = enum("LineJoinMode", "Round"),
		ApplyStrokeMode = enum("ApplyStrokeMode", "Contextual"),
		StrokeSizingMode = enum("StrokeSizingMode", "FixedSize"),
		BorderStrokePosition = enum("BorderStrokePosition", "Outer"),
		BorderOffset = M.UDim.new(0, 0),
	}
end)
def("UIGradient", function(_enum, M): { [string]: any }
	return {
		Color = M.ColorSequence.new(M.Color3.new(1, 1, 1)),
		Enabled = true,
		Offset = M.Vector2.zero,
		Rotation = 0,
		Transparency = M.NumberSequence.new(0),
	}
end)
def("UIPadding", function(_enum, M): { [string]: any }
	return {
		PaddingTop = M.UDim.new(0, 0),
		PaddingBottom = M.UDim.new(0, 0),
		PaddingLeft = M.UDim.new(0, 0),
		PaddingRight = M.UDim.new(0, 0),
	}
end)
def("UIListLayout", function(enum, M): { [string]: any }
	return {
		Padding = M.UDim.new(0, 0),
		FillDirection = enum("FillDirection", "Vertical"),
		SortOrder = enum("SortOrder", "LayoutOrder"),
	}
end)
def("UIGridLayout", function(enum, M): { [string]: any }
	return {
		CellPadding = M.UDim2.fromOffset(5, 5),
		CellSize = M.UDim2.fromOffset(100, 100),
		SortOrder = enum("SortOrder", "LayoutOrder"),
	}
end)
def("UIScale", function(): { [string]: any } return { Scale = 1 } end)
def("UIAspectRatioConstraint", function(): { [string]: any } return { AspectRatio = 1 } end)

def("Light", function(_enum, M): { [string]: any }
	return {
		Brightness = 1,
		Color = M.Color3.new(1, 1, 1),
		Enabled = true,
		Shadows = false,
	}
end)
def("PointLight", function(): { [string]: any } return { Range = 8 } end)
def("SpotLight", function(enum): { [string]: any }
	return { Range = 16, Angle = 90, Face = enum("NormalId", "Front") }
end)
def("SurfaceLight", function(enum): { [string]: any }
	return { Range = 16, Angle = 90, Face = enum("NormalId", "Front") }
end)

def("Attachment", function(_enum, M): { [string]: any }
	return {
		Position = M.Vector3.new(0, 0, 0),
		Orientation = M.Vector3.new(0, 0, 0),
		CFrame = M.CFrame.identity,
		Axis = M.Vector3.new(1, 0, 0),
		SecondaryAxis = M.Vector3.new(0, 1, 0),
		WorldPosition = M.Vector3.new(0, 0, 0),
		WorldCFrame = M.CFrame.identity,
		WorldAxis = M.Vector3.new(1, 0, 0),
		WorldSecondaryAxis = M.Vector3.new(0, 1, 0),
		Visible = false,
	}
end)

def("Tool", function(_enum, M): { [string]: any }
	return {
		RequiresHandle = true,
		CanBeDropped = true,
		Enabled = true,
		Grip = M.CFrame.identity,
		ToolTip = "",
	}
end)

def("Animation", function(): { [string]: any } return { AnimationId = "" } end)
def("NumberValue", function(): { [string]: any } return { Value = 0 } end)
def("IntValue", function(): { [string]: any } return { Value = 0 } end)
def("StringValue", function(): { [string]: any } return { Value = "" } end)
def("BoolValue", function(): { [string]: any } return { Value = false } end)
def("ObjectValue", function(): { [string]: any } return { Value = nil } end)
def("Color3Value", function(_enum, M): { [string]: any } return { Value = M.Color3.new(0, 0, 0) } end)
def("Vector3Value", function(_enum, M): { [string]: any } return { Value = M.Vector3.zero } end)
def("CFrameValue", function(_enum, M): { [string]: any } return { Value = M.CFrame.identity } end)

def("BaseScript", function(): { [string]: any } return { Disabled = false, Enabled = true } end)
def("ModuleScript", function(): { [string]: any } return { Source = "" } end)

def("JointInstance", function(_enum, M): { [string]: any }
	return {
		Part0 = nil,
		Part1 = nil,
		C0 = M.CFrame.identity,
		C1 = M.CFrame.identity,
		Enabled = true,
	}
end)
def("WeldConstraint", function(): { [string]: any }
	return { Part0 = nil, Part1 = nil, Enabled = true, Active = false }
end)

def("ParticleEmitter", function(enum, M): { [string]: any }
	return {
		Acceleration = M.Vector3.zero,
		Brightness = 1,
		Color = M.ColorSequence.new(M.Color3.new(1, 1, 1)),
		Drag = 0,
		EmissionDirection = enum("NormalId", "Top"),
		Enabled = true,
		Lifetime = M.NumberRange.new(5, 10),
		LightEmission = 0,
		LightInfluence = 1,
		LockedToPart = false,
		Orientation = enum("ParticleOrientation", "FacingCamera"),
		Rate = 20,
		RotSpeed = M.NumberRange.new(0),
		Rotation = M.NumberRange.new(0),
		Shape = enum("ParticleEmitterShape", "Box"),
		ShapeInOut = enum("ParticleEmitterShapeInOut", "Outward"),
		ShapePartial = 1,
		ShapeStyle = enum("ParticleEmitterShapeStyle", "Volume"),
		Size = M.NumberSequence.new(1),
		Speed = M.NumberRange.new(5),
		SpreadAngle = M.Vector2.zero,
		Squash = M.NumberSequence.new(0),
		Texture = "",
		TimeScale = 1,
		Transparency = M.NumberSequence.new(0),
		VelocityInheritance = 0,
		ZOffset = 0,
	}
end)
def("Beam", function(_enum, M): { [string]: any }
	return {
		Attachment0 = nil,
		Attachment1 = nil,
		Color = M.ColorSequence.new(M.Color3.new(1, 1, 1)),
		Enabled = true,
		Width0 = 1,
		Width1 = 1,
	}
end)
def("Trail", function(_enum, M): { [string]: any }
	return {
		Attachment0 = nil,
		Attachment1 = nil,
		Color = M.ColorSequence.new(M.Color3.new(1, 1, 1)),
		Enabled = true,
		Lifetime = 2,
		LightEmission = 0,
		LightInfluence = 0,
		MaxLength = 0,
		MinLength = 0.1,
		Texture = "",
		TextureLength = 1,
		Transparency = M.NumberSequence.new(0),
		WidthScale = M.NumberSequence.new(1),
	}
end)
def("Highlight", function(_enum, M): { [string]: any }
	return {
		Adornee = nil,
		Enabled = true,
		FillColor = M.Color3.fromRGB(255, 0, 0),
		FillTransparency = 0.5,
		OutlineColor = M.Color3.new(1, 1, 1),
		OutlineTransparency = 0,
	}
end)
def("ClickDetector", function(): { [string]: any }
	return { MaxActivationDistance = 32, CursorIcon = "" }
end)
def("ProximityPrompt", function(enum): { [string]: any }
	return {
		ActionText = "Interact",
		ObjectText = "",
		Enabled = true,
		HoldDuration = 0,
		MaxActivationDistance = 10,
		KeyboardKeyCode = enum("KeyCode", "E"),
	}
end)
def("FaceInstance", function(enum, M): { [string]: any }
	return {
		Texture = "",
		Transparency = 0,
		Color3 = M.Color3.new(1, 1, 1),
		Face = enum("NormalId", "Front"),
	}
end)
def("DataModelMesh", function(_enum, M): { [string]: any }
	return { Scale = M.Vector3.one, Offset = M.Vector3.zero }
end)

def("Player", function(_enum, M): { [string]: any }
	return {
		UserId = 1,
		DisplayName = "Player",
		AccountAge = 1000,
		Neutral = true,
		Team = nil,
		TeamColor = M.BrickColor.White(),
		Character = nil,
		LocaleId = "en-us",
	}
end)

def("Lighting", function(enum, M): { [string]: any }
	return {
		ClockTime = 14,
		TimeOfDay = "14:00:00",
		Brightness = 2,
		Ambient = M.Color3.fromRGB(138, 138, 138),
		OutdoorAmbient = M.Color3.fromRGB(127, 127, 127),
		ColorShift_Bottom = M.Color3.new(0, 0, 0),
		ColorShift_Top = M.Color3.new(0, 0, 0),
		FogColor = M.Color3.fromRGB(191, 191, 191),
		FogStart = 0,
		FogEnd = 100000,
		GeographicLatitude = 41.733,
		GlobalShadows = true,
		ExposureCompensation = 0,
		Technology = enum("Technology", "ShadowMap"),
	}
end)

def("HttpService", function(): { [string]: any }
	return { HttpEnabled = false }
end)

def("GuiService", function(): { [string]: any }
	return {
		SelectedObject = nil,
		GuiNavigationEnabled = true,
		MenuIsOpen = false,
		AutoSelectGuiEnabled = true,
		CoreGuiNavigationEnabled = true,
	}
end)

def("UserInputService", function(enum): { [string]: any }
	return {
		KeyboardEnabled = true,
		MouseEnabled = true,
		TouchEnabled = false,
		GamepadEnabled = false,
		AccelerometerEnabled = false,
		GyroscopeEnabled = false,
		VREnabled = false,
		MouseDeltaSensitivity = 1,
		MouseIconEnabled = true,
		MouseIcon = "",
		MouseBehavior = enum("MouseBehavior", "Default"),
	}
end)

def("Stats", function(): { [string]: any }
	return {
		HeartbeatTimeMs = 16.666,
		PhysicsStepTimeMs = 4.16,
		InstanceCount = 42,
		DataSendKbps = 1.5,
		DataReceiveKbps = 4.2,
		ContactsCount = 0,
		MovingPrimitivesCount = 0,
		PrimitivesCount = 10,
		RenderCPUFrameTimeMs = 4.5,
		RenderGPUFrameTimeMs = 6.2,
	}
end)

def("LocalizationService", function(): { [string]: any }
	return {
		RobloxLocaleId = "en-us",
		SystemLocaleId = "en-us",
	}
end)

def("TextChatService", function(enum): { [string]: any }
	return {
		ChatVersion = enum("ChatVersion", "TextChatService"),
		CreateDefaultTextChannels = true,
		CreateDefaultCommands = true,
	}
end)

def("Mouse", function(_enum, M): { [string]: any }
	return {
		X = 0,
		Y = 0,
		ViewSizeX = 1920,
		ViewSizeY = 1080,
		Hit = M.CFrame.identity,
		Origin = M.CFrame.identity,
		Target = nil,
		TargetFilter = nil,
		TargetSurface = 0,
		UnitRay = M.Ray.new(M.Vector3.zero, M.Vector3.new(0, 0, -1)),
		Icon = "",
	}
end)

def("FloatCurve", function(): { [string]: any }
	return { Length = 0 }
end)

def("Path2D", function(_enum, M): { [string]: any }
	return {
		Visible = true,
		Transparency = 0,
		Thickness = 1,
		Closed = false,
		Color3 = M.Color3.new(1, 1, 1),
		ZIndex = 1,
		SelectedControlPoint = 0,
		SelectedControlPointData = M.Path2DControlPoint.new(),
	}
end)

def("RenderSettings", function(enum): { [string]: any }
	return {
		QualityLevel = enum("QualityLevel", "Level01"),
		GraphicsMode = enum("GraphicsMode", "Automatic"),
		EditQualityLevel = enum("QualityLevel", "Automatic"),
		MeshPartDetailLevel = enum("MeshPartDetailLevel", "DistanceBased"),
		FrameRateManager = 0,
		ReloadAssets = false,
	}
end)

def("NetworkSettings", function(): { [string]: any }
	return {
		IncomingReplicationLag = 0,
		PrintEvents = false,
		PrintJoinSizeBreakdown = false,
		PrintPhysicsErrors = false,
		PrintStreamInstanceQuota = false,
	}
end)

def("PhysicsSettings", function(): { [string]: any }
	return {
		AllowSleep = true,
		AreAnchorsShown = false,
		AreAssembliesShown = false,
		AreAwakePartsHighlighted = false,
		AreBodyTypesShown = false,
		AreContactIslandsShown = false,
		AreContactPointsShown = false,
		AreJointCoordinatesShown = false,
		AreMechanismsShown = false,
		AreModelCoordsShown = false,
		AreNonAnchoredPartsShown = false,
		AreOwnersShown = false,
		ArePartCoordsShown = false,
		AreRegionsShown = false,
		AreTerrainForcesShown = false,
		AreTimestepsShown = false,
		AreUnalignedPartsShown = false,
		AreWorldCoordsShown = false,
		DisableCSGv2 = false,
		IsReceiveAgeShown = false,
		IsTreeShown = false,
		PhysicsEnvironmentalThrottle = 0,
		ShowDecompositionGeometry = false,
	}
end)

def("DebugSettings", function(): { [string]: any }
	return {
		ErrorReporting = 0,
		IsFmodProfilingEnabled = false,
		IsScriptStackTracingEnabled = false,
		ReportSoundWarnings = false,
		TickCountPreciseOverride = 0,
	}
end)

def("UserGameSettings", function(enum, M): { [string]: any }
	return {
		GraphicsQualityLevel = 3,
		SavedQualityLevel = enum("SavedQualitySetting", "QualityLevel1"),
		MouseSensitivity = 1,
		Fullscreen = false,
		CameraMode = enum("CustomCameraMode", "Default"),
		RotationType = enum("RotationType", "MovementRelative"),
		ControlMode = enum("ControlMode", "Classic"),
		MouseSensitivityFirstPerson = M.Vector2.new(1, 1),
		MouseSensitivityThirdPerson = M.Vector2.new(1, 1),
		MasterVolume = 1,
	}
end)

def("DataModel", function(enum): { [string]: any }
	return {
		PlaceId = 1,
		GameId = 1,
		CreatorId = 1,
		PlaceVersion = 1,
		JobId = "00000000-0000-4000-8000-000000000001",
		CreatorType = enum("CreatorType", "User"),
	}
end)

def("MaterialService", function(): { [string]: any }
	return {
		Use2022Materials = true,
		UseNewMaterialNaming = true,
	}
end)

def("Clouds", function(_enum, M): { [string]: any }
	return {
		Color = M.Color3.new(1, 1, 1),
		Cover = 0.5,
		Density = 0.7,
		Enabled = true,
	}
end)

def("Explosion", function(_enum, M): { [string]: any }
	return {
		BlastPressure = 500000,
		BlastRadius = 4,
		DestroyJointRadiusPercent = 1,
		Position = M.Vector3.zero,
		TimeScale = 1,
		Visible = true,
	}
end)

def("SoundEffect", function(): { [string]: any }
	return {
		Enabled = true,
		Priority = 0,
	}
end)

def("ReverbSoundEffect", function(): { [string]: any }
	return {
		DecayTime = 1.5,
		Density = 1,
		Diffusion = 1,
		DryLevel = -6,
		WetLevel = 0,
	}
end)

def("EqualizerSoundEffect", function(): { [string]: any }
	return {
		HighGain = 0,
		LowGain = 0,
		MidGain = 0,
	}
end)

def("FlangeSoundEffect", function(): { [string]: any }
	return {
		Depth = 0.45,
		Mix = 0.85,
		Rate = 5,
	}
end)

def("TremoloSoundEffect", function(): { [string]: any }
	return {
		Depth = 1,
		Duty = 0.5,
		Frequency = 5,
	}
end)

def("CompressorSoundEffect", function(): { [string]: any }
	return {
		Attack = 0.1,
		GainMakeup = 0,
		Ratio = 40,
		Release = 0.1,
		SideChain = nil,
		Threshold = -40,
	}
end)

def("SelectionBox", function(_enum, M): { [string]: any }
	return {
		Adornee = nil,
		Color3 = M.Color3.fromRGB(13, 105, 172),
		LineThickness = 0.15,
		SurfaceColor3 = M.Color3.fromRGB(13, 105, 172),
		SurfaceTransparency = 1,
		Transparency = 0,
		Visible = true,
	}
end)

def("GetTextBoundsParams", function(enum, M): { [string]: any }
	return {
		Text = "",
		Size = 16,
		Width = 0,
		Font = M.Font.fromEnum(enum("Font", "SourceSans")),
	}
end)

def("Path", function(enum): { [string]: any }
	return {
		Status = enum("PathStatus", "NoPath"),
	}
end)

def("AudioEqualizer", function(_enum, M): { [string]: any }
	return {
		Bypass = false,
		LowGain = 0,
		MidGain = 0,
		HighGain = 0,
		MidRange = M.NumberRange.new(400, 4000),
	}
end)

def("AudioGate", function(): { [string]: any }
	return {
		Bypass = false,
		Attack = 0.01,
		Release = 0.1,
		Threshold = -20,
	}
end)

def("AudioPlayer", function(_enum, M): { [string]: any }
	return {
		Asset = "",
		AssetId = "",
		AutoLoad = true,
		IsPlaying = false,
		IsReady = true,
		Looping = false,
		LoopRegion = M.NumberRange.new(0, 60000),
		PlaybackRegion = M.NumberRange.new(0, 60000),
		PlaybackSpeed = 1,
		TimeLength = 0,
		TimePosition = 0,
		Volume = 1,
	}
end)

def("AvatarBodyRules", function(_enum, M): { [string]: any }
	return {
		CustomHeight = M.NumberRange.new(5, 6),
	}
end)

def("TerrainRegion", function(_enum, M): { [string]: any }
	return {
		Size = M.Vector3int16.new(0, 0, 0),
		SizeInCells = M.Vector3int16.new(0, 0, 0),
		IsSmooth = true,
		ExtentsMin = M.Vector3int16.new(0, 0, 0),
		ExtentsMax = M.Vector3int16.new(0, 0, 0),
	}
end)

def("LocalizationTable", function(): { [string]: any }
	return {
		SourceLocaleId = "en-us",
	}
end)

def("ChorusSoundEffect", function(): { [string]: any }
	return {
		Depth = 0.15,
		Mix = 0.5,
		Rate = 0.5,
	}
end)

def("DistortionSoundEffect", function(): { [string]: any }
	return { Level = 0.75 }
end)

def("PitchShiftSoundEffect", function(): { [string]: any }
	return { Octave = 1.25 }
end)

def("SpringConstraint", function(): { [string]: any }
	return {
		Coils = 3,
		CurrentLength = 1,
		Damping = 0,
		FreeLength = 1,
		LimitsEnabled = false,
		MaxForce = math.huge,
		MaxLength = 5,
		MinLength = 0,
		Radius = 0.4,
		Stiffness = 0,
		Thickness = 0.1,
	}
end)

def("LinearVelocity", function(enum, M): { [string]: any }
	return {
		Enabled = true,
		ForceLimitMode = enum("ForceLimitMode", "Magnitude"),
		LineDirection = M.Vector3.new(1, 0, 0),
		LineVelocity = 0,
		MaxAxesForce = M.Vector3.new(1000, 1000, 1000),
		MaxForce = 1000,
		MaxPlanarAxesForce = M.Vector2.new(1000, 1000),
		PlaneVelocity = M.Vector2.zero,
		PrimaryTangentAxis = M.Vector3.new(1, 0, 0),
		RelativeTo = enum("ActuatorRelativeTo", "World"),
		SecondaryTangentAxis = M.Vector3.new(0, 1, 0),
		VectorVelocity = M.Vector3.zero,
		VelocityConstraintMode = enum("VelocityConstraintMode", "Vector"),
	}
end)

def("Decal", function(enum, M): { [string]: any }
	return {
		Color3 = M.Color3.new(1, 1, 1),
		Face = enum("NormalId", "Front"),
		LocalTransparencyModifier = 0,
		Rotation = 0,
		Texture = "",
		Transparency = 0,
		ZIndex = 1,
	}
end)

def("Texture", function(): { [string]: any }
	return {
		OffsetStudsU = 0,
		OffsetStudsV = 0,
		StudsPerTileU = 2,
		StudsPerTileV = 2,
	}
end)

def("DragDetector", function(enum, M): { [string]: any }
	return {
		DragAxis = M.Vector3.new(0, 1, 0),
		DragFrame = M.CFrame.identity,
		DragStyle = enum("DragDetectorDragStyle", "TranslatePlane"),
		Enabled = true,
		MaxDragAngle = 0,
		MaxDragTranslation = M.Vector3.zero,
		MaxForce = 10000,
		MaxTorque = 10000,
		MinDragAngle = 0,
		MinDragTranslation = M.Vector3.zero,
		Orientation = M.Vector3.zero,
		PermissionPolicy = enum("DragDetectorPermissionPolicy", "Everybody"),
		ReferenceInstance = nil,
		ResponseStyle = enum("DragDetectorResponseStyle", "Physical"),
		Responsiveness = 10,
		RunLocally = false,
		TrackballRadialPullFactor = 1,
		TrackballRollFactor = 1,
	}
end)

def("Fire", function(_enum, M): { [string]: any }
	return {
		Color = M.Color3.fromRGB(236, 139, 70),
		Enabled = true,
		Heat = 9,
		SecondaryColor = M.Color3.fromRGB(139, 80, 55),
		Size = 5,
		TimeScale = 1,
	}
end)

def("BodyVelocity", function(_enum, M): { [string]: any }
	return {
		MaxForce = M.Vector3.new(4000, 4000, 4000),
		P = 1250,
		Velocity = M.Vector3.zero,
	}
end)

def("BodyPosition", function(_enum, M): { [string]: any }
	return {
		D = 1250,
		MaxForce = M.Vector3.new(4000, 4000, 4000),
		P = 10000,
		Position = M.Vector3.new(0, 50, 0),
	}
end)

def("AudioChorus", function(): { [string]: any }
	return { Bypass = false, Depth = 0.5, Mix = 0.5, Rate = 1 }
end)

def("AudioEcho", function(): { [string]: any }
	return { Bypass = false, DelayTime = 0.25, DryLevel = 0, Feedback = 0.5, WetLevel = 0 }
end)

def("AudioReverb", function(): { [string]: any }
	return {
		Bypass = false,
		DecayRatio = 0.5,
		DecayTime = 1.5,
		Density = 1,
		Diffusion = 1,
		DryLevel = 0,
		EarlyDelayTime = 0.02,
		HighCutFrequency = 5000,
		LateDelayTime = 0.04,
		LowShelfFrequency = 250,
		LowShelfGain = 0,
		ReferenceFrequency = 5000,
		WetLevel = -6,
	}
end)

def("AudioTremolo", function(): { [string]: any }
	return { Bypass = false, Depth = 1, Duty = 0.5, Frequency = 5, Shape = 0, Skew = 0 }
end)

def("AudioCompressor", function(): { [string]: any }
	return { Attack = 0.01, Bypass = false, MakeupGain = 0, Ratio = 2, Release = 0.1, Threshold = -20 }
end)

def("AnimationConstraint", function(_enum, M): { [string]: any }
	return {
		AngularDamping = 0,
		AngularStrength = 1,
		IsKinematic = false,
		LinearDamping = 0,
		LinearStrength = 1,
		MaxForce = math.huge,
		MaxTorque = math.huge,
		Transform = M.CFrame.identity,
	}
end)

def("AvatarAbilityRules", function(): { [string]: any }
	return {
		EnableClimbing = true,
		EnableCrouching = true,
		EnableFallingDown = true,
		EnableFreefall = true,
		EnableGettingUp = true,
		EnableJumping = true,
		EnableLanded = true,
		EnablePhysics = true,
		EnablePlatformStanding = true,
		EnableRagdoll = true,
		EnableRunning = true,
		EnableSeated = true,
		EnableSwimming = true,
	}
end)

def("WrapLayer", function(enum, M): { [string]: any }
	return {
		AutoSkin = enum("WrapLayerAutoSkin", "Disabled"),
		BindOffset = M.CFrame.identity,
		CageOrigin = M.CFrame.identity,
		Color = M.Color3.new(1, 1, 1),
		Enabled = true,
		Order = 1,
		Puffiness = 1,
		ReferenceMeshId = "",
		ReferenceOrigin = M.CFrame.identity,
		ShrinkFactor = 0,
	}
end)

def("AccessoryDescription", function(enum, M): { [string]: any }
	return {
		AccessoryType = enum("AccessoryType", "Unknown"),
		AssetId = 0,
		Instance = nil,
		IsLayered = false,
		Order = 0,
		Position = M.Vector3.zero,
		Puffiness = 1,
		Rotation = M.Vector3.zero,
		Scale = M.Vector3.one,
	}
end)

def("PoseBase", function(enum): { [string]: any }
	return {
		EasingDirection = enum("PoseEasingDirection", "In"),
		EasingStyle = enum("PoseEasingStyle", "Linear"),
		MaskWeight = 0,
		Weight = 1,
	}
end)

def("Pose", function(_enum, M): { [string]: any }
	return {
		CFrame = M.CFrame.identity,
	}
end)

def("NumberPose", function(): { [string]: any }
	return {
		Value = 0,
	}
end)

def("Keyframe", function(): { [string]: any }
	return {
		Time = 0,
	}
end)

def("KeyframeMarker", function(): { [string]: any }
	return {
		Value = "",
	}
end)

def("KeyframeSequence", function(enum): { [string]: any }
	return {
		AuthoredHipHeight = 2,
		Loop = true,
		Priority = enum("AnimationPriority", "Action"),
	}
end)

def("MarkerCurve", function(): { [string]: any }
	return {
		Length = 0,
	}
end)

def("RotationCurve", function(): { [string]: any }
	return {
		Length = 0,
	}
end)

def("Constraint", function(_enum, M): { [string]: any }
	return {
		Active = false,
		Attachment0 = nil,
		Attachment1 = nil,
		Color = M.BrickColor.new(1001),
		Enabled = true,
		Visible = false,
	}
end)

def("RopeConstraint", function(): { [string]: any }
	return {
		CurrentDistance = 0,
		Length = 5,
		Restitution = 0,
		Thickness = 0.1,
		WinchEnabled = false,
		WinchForce = 10000,
		WinchResponsiveness = 45,
		WinchSpeed = 2,
		WinchTarget = 5,
	}
end)

def("HingeConstraint", function(enum): { [string]: any }
	return {
		ActuatorType = enum("ActuatorType", "None"),
		AngularResponsiveness = 45,
		AngularSpeed = 0,
		AngularVelocity = 0,
		CurrentAngle = 0,
		LimitsEnabled = false,
		LowerAngle = -45,
		MotorMaxAcceleration = math.huge,
		MotorMaxTorque = 0,
		Radius = 0.15,
		Restitution = 0,
		ServoMaxTorque = 0,
		TargetAngle = 0,
		UpperAngle = 45,
	}
end)

def("AlignPosition", function(enum, M): { [string]: any }
	return {
		ApplyAtCenterOfMass = false,
		MaxAxesForce = M.Vector3.new(10000, 10000, 10000),
		MaxForce = 10000,
		MaxVelocity = math.huge,
		Mode = enum("PositionAlignmentMode", "TwoAttachment"),
		Position = M.Vector3.zero,
		ReactionForceEnabled = false,
		Responsiveness = 10,
		RigidityEnabled = false,
	}
end)

def("AlignOrientation", function(enum, M): { [string]: any }
	return {
		AlignType = enum("AlignType", "AllAxes"),
		CFrame = M.CFrame.identity,
		MaxAngularVelocity = math.huge,
		MaxTorque = 10000,
		Mode = enum("OrientationAlignmentMode", "TwoAttachment"),
		PrimaryAxisOnly = false,
		ReactionTorqueEnabled = false,
		Responsiveness = 10,
		RigidityEnabled = false,
	}
end)

def("AngularVelocity", function(enum, M): { [string]: any }
	return {
		AngularVelocity = M.Vector3.zero,
		MaxTorque = 0,
		ReactionTorqueEnabled = false,
		RelativeTo = enum("ActuatorRelativeTo", "World"),
	}
end)

def("NoCollisionConstraint", function(): { [string]: any }
	return {
		Enabled = true,
		Part0 = nil,
		Part1 = nil,
	}
end)

def("Atmosphere", function(_enum, M): { [string]: any }
	return {
		Color = M.Color3.fromRGB(199, 170, 107),
		Decay = M.Color3.fromRGB(92, 60, 13),
		Density = 0.3,
		Glare = 0,
		Haze = 0,
		Offset = 0,
	}
end)

def("Smoke", function(_enum, M): { [string]: any }
	return {
		Color = M.Color3.new(1, 1, 1),
		Enabled = true,
		Opacity = 0.5,
		RiseVelocity = 1,
		Size = 1,
		TimeScale = 1,
	}
end)

def("Sparkles", function(_enum, M): { [string]: any }
	return {
		Enabled = true,
		SparkleColor = M.Color3.fromRGB(144, 25, 255),
		TimeScale = 1,
	}
end)

def("SelectionPointLasso", function(_enum, M): { [string]: any }
	return {
		Color3 = M.Color3.fromRGB(13, 105, 172),
		Humanoid = nil,
		Point = M.Vector3.zero,
		Visible = true,
	}
end)

def("BodyGyro", function(_enum, M): { [string]: any }
	return {
		CFrame = M.CFrame.identity,
		D = 500,
		MaxTorque = M.Vector3.new(400000, 0, 400000),
		P = 3000,
	}
end)

def("BodyForce", function(_enum, M): { [string]: any }
	return {
		Force = M.Vector3.new(0, 1, 0),
	}
end)

def("IKControl", function(enum, M): { [string]: any }
	return {
		ChainRoot = nil,
		Enabled = true,
		EndEffector = nil,
		EndEffectorOffset = M.CFrame.identity,
		Offset = M.CFrame.identity,
		Pole = nil,
		Priority = 0,
		SmoothTime = 0.2,
		Target = nil,
		Type = enum("IKControlType", "Transform"),
		Weight = 1,
	}
end)

def("PathfindingLink", function(): { [string]: any }
	return {
		Attachment0 = nil,
		Attachment1 = nil,
		IsBidirectional = true,
		Label = "",
	}
end)

def("PathfindingModifier", function(): { [string]: any }
	return {
		Label = "",
		PassThrough = false,
	}
end)

local NULLABLE_PROPS: { [string]: { [string]: boolean } } = {
	BasePart = { CustomPhysicalProperties = true },
	Seat = { Occupant = true },
	VehicleSeat = { Occupant = true },
	BindableFunction = { OnInvoke = true },
	RemoteFunction = { OnClientInvoke = true, OnServerInvoke = true },
	ObjectValue = { Value = true },
	Player = { Team = true, RespawnLocation = true, ReplicationFocus = true, Character = true },
	GuiService = { SelectedObject = true, SelectedCoreObject = true },
	Camera = { CameraSubject = true },
	Humanoid = { SeatPart = true },
	Constraint = { Attachment0 = true, Attachment1 = true },
	WeldConstraint = { Part0 = true, Part1 = true },
	JointInstance = { Part0 = true, Part1 = true },
	Beam = { Attachment0 = true, Attachment1 = true },
	Trail = { Attachment0 = true, Attachment1 = true },
	BillboardGui = { Adornee = true },
	SurfaceGui = { Adornee = true },
	Highlight = { Adornee = true },
	SelectionBox = { Adornee = true },
	CompressorSoundEffect = { SideChain = true },
	AccessoryDescription = { Instance = true },
	DragDetector = { ReferenceInstance = true },
	NoCollisionConstraint = { Part0 = true, Part1 = true },
	SelectionPointLasso = { Humanoid = true },
	IKControl = { ChainRoot = true, EndEffector = true, Pole = true, Target = true },
	PathfindingLink = { Attachment0 = true, Attachment1 = true },
	Mouse = { Target = true, TargetFilter = true },
	Model = { PrimaryPart = true },
	Sound = { SoundGroup = true },
	GuiObject = {
		SelectionImageObject = true,
		NextSelectionDown = true,
		NextSelectionLeft = true,
		NextSelectionRight = true,
		NextSelectionUp = true,
	},
	Workspace = { CurrentCamera = true, Terrain = true },
	Players = { LocalPlayer = true },
}

function defaults.hasNullableProp(className: string, propName: string): boolean
	local cur: string? = className
	local guard = 0
	while cur and guard < 24 do
		local tbl = NULLABLE_PROPS[cur]
		if tbl and tbl[propName] then
			return true
		end
		cur = SUPERCLASS[cur]
		guard += 1
	end
	return false
end

function defaults.hasClass(className: string): boolean
	return className == "Instance" or className == "Object" or SUPERCLASS[className] ~= nil
end

function defaults.build(className: string, enumFn: (string, string) -> any, M: any): { [string]: any }
	local chain: { string } = {}
	local cur: string? = className
	local guard = 0
	while cur and guard < 24 do
		table.insert(chain, cur)
		cur = SUPERCLASS[cur]
		guard += 1
	end
	local result: { [string]: any } = {
		Name = className,
		ClassName = className,
		Parent = nil,
		Archivable = true,
		DefinesCapabilities = false,
		IsInSandbox = false,
	}
	for i = #chain, 1, -1 do
		local builder = CLASS_PROPS[chain[i]]
		if builder then
			local props = builder(enumFn, M)
			for k, v in props do
				result[k] = v
			end
		end
	end
	return result
end

return defaults
