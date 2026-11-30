--!strict
-- enums.luau: Canonical Roblox Enum definitions and deprecated item aliases.

local VALUES: { [string]: { [string]: number } } = {}

VALUES.AccessModifierType = { Allow = 0, Deny = 1 }
VALUES.AccessoryType = { Unknown = 0, Hat = 1, Hair = 2, Face = 3, Neck = 4, Shoulder = 5, Front = 6, Back = 7, Waist = 8, TShirt = 9, Shirt = 10, Pants = 11, Jacket = 12, Sweater = 13, Shorts = 14, LeftShoe = 15, RightShoe = 16, DressSkirt = 17, Eyebrow = 18, Eyelash = 19 }
VALUES.ActionOnAutoResumeSync = { DontResume = 0, KeepStudio = 1, KeepLocal = 2 }
VALUES.ActionOnStopSync = { AlwaysAsk = 0, KeepLocalFiles = 1, DeleteLocalFiles = 2 }
VALUES.ActionType = { Nothing = 0, Pause = 1, Lose = 2, Draw = 3, Win = 4 }
VALUES.ActivePayerStatus = { Unknown = 0, Never = 1, Lapsed = 2, Casual50Percent = 3, Intermediate35Percent = 4, Top15Percent = 5 }
VALUES.ActuatorRelativeTo = { Attachment0 = 0, Attachment1 = 1, World = 2 }
VALUES.ActuatorType = { None = 0, Motor = 1, Servo = 2 }
VALUES.AdAvailabilityResult = { IsAvailable = 1, DeviceIneligible = 2, ExperienceIneligible = 3, InternalError = 4, NoFill = 5, PlayerIneligible = 6, PublisherIneligible = 7 }
VALUES.AdEventType = { VideoLoaded = 0, VideoRemoved = 1, UserCompletedVideo = 2, RewardedAdLoaded = 3, RewardedAdGrant = 4, RewardedAdUnloaded = 5 }
VALUES.AdFormat = { RewardedVideo = 0 }
VALUES.AdShape = { HorizontalRectangle = 1 }
VALUES.AdTeleportMethod = { Undefined = 0, PortalForward = 1, InGameMenuBackButton = 2, UIBackButton = 3 }
VALUES.AdUIEventType = { AdLabelClicked = 0, VolumeButtonClicked = 1, FullscreenButtonClicked = 2, PlayButtonClicked = 3, PauseButtonClicked = 4, CloseButtonClicked = 5, WhyThisAdClicked = 6, PlayEventTriggered = 7, PauseEventTriggered = 8 }
VALUES.AdUIType = { None = 0, Image = 1, Video = 2 }
VALUES.AdUnitStatus = { Inactive = 0, Active = 1 }
VALUES.AdornCullingMode = { Automatic = 0, Never = 1 }
VALUES.AdornShading = { Default = 0, Shaded = 1, XRay = 2, XRayShaded = 3, AlwaysOnTop = 4 }
VALUES.AgeCheckStatus = { Unchecked = 0, Checked = 1 }
VALUES.AlignType = { Parallel = 0, Perpendicular = 1, PrimaryAxisParallel = 2, PrimaryAxisPerpendicular = 3, PrimaryAxisLookAt = 4, AllAxes = 5 }
VALUES.AlphaMode = { Overlay = 0, Transparency = 1, TintMask = 2, Opaque = 3 }
VALUES.AnalyticsCustomFieldKeys = { CustomField01 = 0, CustomField02 = 1, CustomField03 = 2 }
VALUES.AnalyticsEconomyAction = { Default = 0, Acquire = 1, Spend = 2 }
VALUES.AnalyticsEconomyFlowType = { Sink = 0, Source = 1 }
VALUES.AnalyticsEconomyTransactionType = { IAP = 0, Shop = 1, Gameplay = 2, ContextualPurchase = 3, TimedReward = 4, Onboarding = 5 }
VALUES.AnalyticsLogLevel = { Trace = 0, Debug = 1, Information = 2, Warning = 3, Error = 4, Fatal = 5 }
VALUES.AnalyticsProgressionStatus = { Default = 0, Begin = 1, Complete = 2, Abandon = 3, Fail = 4 }
VALUES.AnalyticsProgressionType = { Custom = 0, Start = 1, Fail = 2, Complete = 3 }
VALUES.AnimatedImageScaleType = { Stretch = 0, Tile = 1, Fit = 2, Crop = 3 }
VALUES.AnimationClipFromVideoStatus = { Initializing = 0, Pending = 1, Processing = 2, ErrorGeneric = 4, Success = 6, ErrorVideoTooLong = 7, ErrorNoPersonDetected = 8, ErrorVideoUnstable = 9, Timeout = 10, Cancelled = 11, ErrorMultiplePeople = 12, ErrorUploadingVideo = 2001 }
VALUES.AnimationNodeBlend2DInputMode = { Cartesian = 0, Polar = 1 }
VALUES.AnimationNodeBlendMode = { Over = 0, Add = 1, Subtract = 2 }
VALUES.AnimationNodeInterruptible = { Always = 0, Finished = 1, Trigger = 2 }
VALUES.AnimationNodePhaseSync = { Synced = 0, Unsynced = 1 }
VALUES.AnimationNodePlayMode = { Loop = 0, PingPong = 1, OnceAndHold = 2, OnceAndReset = 3 }
VALUES.AnimationNodeTransitionType = { CrossFade = 0, InertialBlend = 1, DeadBlend = 2 }
VALUES.AnimationNodeTransitionWhen = { Finished = 0, BeforeFinished = 1 }
VALUES.AnimationNodeType = { InvalidNode = 0, AddNode = 1, OverNode = 2, Blend1DNode = 3, Blend2DNode = 4, ClipNode = 5, GraphOutput = 6, MaskNode = 7, PrioritySelectNode = 8, RandomSequenceNode = 9, SelectNode = 10, SequenceNode = 11, SpeedNode = 12, SubtractNode = 13, OneShotNode = 14, StateMachineNode = 16 }
VALUES.AnimationNodeWaitFor = { Finished = 0, Trigger = 1 }
VALUES.AnimationPriority = { Idle = 0, Movement = 1, Action = 2, Action2 = 3, Action3 = 4, Action4 = 5, Core = 1000 }
VALUES.AnimationValueNodeType = { Invalid = 0, Expression = 1, FeatureMatching = 2 }
VALUES.AnimatorRetargetingMode = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.AnnotationChannelContentPreference = { None = 0, All = 1, Unknown = 2 }
VALUES.AnnotationEditingMode = { None = 0, PlacingNew = 1, WritingNew = 2 }
VALUES.AnnotationPlaceContentPreference = { None = 0, All = 1, MentionsAndReplies = 2, Unknown = 3 }
VALUES.AnnotationRequestStatus = { Success = 0, Loading = 1, ErrorInternalFailure = 2, ErrorNotFound = 3, ErrorModerated = 4 }
VALUES.AnnotationRequestType = { Unknown = 0, Create = 1, Resolve = 2, Delete = 3, Edit = 4 }
VALUES.AntiAliasing = { Disabled = 0, Enabled = 1 }
VALUES.AppLifecycleManagerState = { Detached = 0, Active = 1, Inactive = 2, Hidden = 3 }
VALUES.AppShellActionType = { None = 0, OpenApp = 1, TapChatTab = 2, TapConversationEntry = 3, TapAvatarTab = 4, ReadConversation = 5, TapGamePageTab = 6, TapHomePageTab = 7, GamePageLoaded = 8, HomePageLoaded = 9, AvatarEditorPageLoaded = 10, HomePageInteractive = 11, TapCampaignPageTab = 12, CampaignPageLoaded = 13 }
VALUES.AppShellFeature = { None = 0, Chat = 1, AvatarEditor = 2, GamePage = 3, HomePage = 4, More = 5, Landing = 6, WatchPage = 7 }
VALUES.AppUpdateStatus = { Unknown = 0, NotSupported = 1, Failed = 2, NotAvailable = 3, Available = 4, AvailableBoundChannel = 5, AvailableBetaProgram = 6 }
VALUES.ApplyShadowMode = { Shape = 0, Text = 1 }
VALUES.ApplyStrokeMode = { Contextual = 0, Border = 1 }
VALUES.AspectType = { FitWithinMaxSize = 0, ScaleWithParentSize = 1 }
VALUES.AssetCreatorType = { User = 0, Group = 1 }
VALUES.AssetFetchStatus = { Success = 0, Failure = 1, None = 2, Loading = 3, TimedOut = 4 }
VALUES.AssetRepresentation = { FullLength = 0, ShortPreview = 1 }
VALUES.AssetType = { Image = 1, TShirt = 2, Audio = 3, Mesh = 4, Lua = 5, Hat = 8, Place = 9, Model = 10, Shirt = 11, Pants = 12, Decal = 13, Head = 17, Face = 18, Gear = 19, Badge = 21, Animation = 24, Torso = 27, RightArm = 28, LeftArm = 29, LeftLeg = 30, RightLeg = 31, Package = 32, GamePass = 34, Plugin = 38, MeshPart = 40, HairAccessory = 41, FaceAccessory = 42, NeckAccessory = 43, ShoulderAccessory = 44, FrontAccessory = 45, BackAccessory = 46, WaistAccessory = 47, ClimbAnimation = 48, DeathAnimation = 49, FallAnimation = 50, IdleAnimation = 51, JumpAnimation = 52, RunAnimation = 53, SwimAnimation = 54, WalkAnimation = 55, PoseAnimation = 56, EarAccessory = 57, EyeAccessory = 58, EmoteAnimation = 61, Video = 62, TShirtAccessory = 64, ShirtAccessory = 65, PantsAccessory = 66, JacketAccessory = 67, SweaterAccessory = 68, ShortsAccessory = 69, LeftShoeAccessory = 70, RightShoeAccessory = 71, DressSkirtAccessory = 72, FontFamily = 73, EyebrowAccessory = 76, EyelashAccessory = 77, MoodAnimation = 78, DynamicHead = 79, FaceMakeup = 88, LipMakeup = 89, EyeMakeup = 90, AvatarBackground = 92, TextDocument = 93, AnimatedImage = 95, ComputeFunction = 96, SpawnEffect = 97 }
VALUES.AssetTypeVerification = { Default = 1, ClientOnly = 2, Always = 3 }
VALUES.AudioApiRollout = { Disabled = 0, Automatic = 1, Enabled = 2 }
VALUES.AudioCaptureMode = {}
VALUES.AudioChannelLayout = { Mono = 0, Stereo = 1, Quad = 2, Surround_5 = 3, Surround_5_1 = 4, Surround_7_1 = 5, Surround_7_1_4 = 6 }
VALUES.AudioFilterType = { Peak = 0, LowShelf = 1, HighShelf = 2, Lowpass12dB = 3, Lowpass24dB = 4, Lowpass48dB = 5, Highpass12dB = 6, Highpass24dB = 7, Highpass48dB = 8, Bandpass = 9, Notch = 10, Lowpass6dB = 11 }
VALUES.AudioPositionType = { Parent = 0, Instance = 1 }
VALUES.AudioSampleFormat = { Int16 = 0, Float32 = 1 }
VALUES.AudioSimulationFidelity = { None = 0, Automatic = 1 }
VALUES.AudioSortType = { Relevance = 1, MostUsed = 2, Trending = 3, RecentlyCreated = 4, ShortestToLongest = 5, LongestToShortest = 6 }
VALUES.AudioSubType = { Music = 1, SoundEffect = 2 }
VALUES.AudioWindowSize = { Small = 0, Medium = 1, Large = 2 }
VALUES.AuthorityMode = { Server = 0, Automatic = 1 }
VALUES.AutoIndentRule = { Off = 0, Absolute = 1, Relative = 2 }
VALUES.AutomaticSize = { None = 0, X = 1, Y = 2, XY = 3 }
VALUES.AvatarAssetType = { TShirt = 2, Hat = 8, Shirt = 11, Pants = 12, Head = 17, Face = 18, Gear = 19, Torso = 27, RightArm = 28, LeftArm = 29, LeftLeg = 30, RightLeg = 31, HairAccessory = 41, FaceAccessory = 42, NeckAccessory = 43, ShoulderAccessory = 44, FrontAccessory = 45, BackAccessory = 46, WaistAccessory = 47, ClimbAnimation = 48, FallAnimation = 50, IdleAnimation = 51, JumpAnimation = 52, RunAnimation = 53, SwimAnimation = 54, WalkAnimation = 55, EmoteAnimation = 61, TShirtAccessory = 64, ShirtAccessory = 65, PantsAccessory = 66, JacketAccessory = 67, SweaterAccessory = 68, ShortsAccessory = 69, LeftShoeAccessory = 70, RightShoeAccessory = 71, DressSkirtAccessory = 72, EyebrowAccessory = 76, EyelashAccessory = 77, MoodAnimation = 78, DynamicHead = 79, FaceMakeup = 88, LipMakeup = 89, EyeMakeup = 90, AvatarBackground = 92, SpawnEffect = 97 }
VALUES.AvatarChatServiceFeature = { None = 0, UniverseAudio = 1, UniverseVideo = 2, PlaceAudio = 4, PlaceVideo = 8, UserAudioEligible = 16, UserAudio = 32, UserVideoEligible = 64, UserVideo = 128, UserBanned = 256, UserVerifiedForVoice = 512 }
VALUES.AvatarContextMenuOption = { Friend = 0, Chat = 1, Emote = 2, InspectMenu = 3 }
VALUES.AvatarEffectType = { None = 0, Spawn = 1 }
VALUES.AvatarGenerationError = { None = 0, Unknown = 1, DownloadFailed = 2, Canceled = 3, Offensive = 4, Timeout = 5, JobNotFound = 6 }
VALUES.AvatarItemType = { Asset = 1, Bundle = 2 }
VALUES.AvatarPromptResult = { Success = 1, PermissionDenied = 2, Failed = 3 }
VALUES.AvatarSettingsAccessoryLimitMethod = { Scale = 0, Remove = 1, PreviewScale = 2, PreviewRemove = 3 }
VALUES.AvatarSettingsAccessoryMode = { PlayerChoice = 0, CustomLimit = 1 }
VALUES.AvatarSettingsAnimationClipsMode = { PlayerChoice = 0, CustomClips = 1 }
VALUES.AvatarSettingsAnimationPacksMode = { PlayerChoice = 0, StandardR15 = 1, StandardR6 = 2 }
VALUES.AvatarSettingsAppearanceMode = { PlayerChoice = 0, CustomParts = 1, CustomBody = 2 }
VALUES.AvatarSettingsBuildMode = { PlayerChoice = 0, CustomBuild = 1 }
VALUES.AvatarSettingsCharacterControllerMode = { LegacyHumanoid = 0, LuaCharacterController = 1 }
VALUES.AvatarSettingsClothingMode = { PlayerChoice = 0, CustomLimit = 1 }
VALUES.AvatarSettingsCollisionMode = { Default = 0, SingleCollider = 1, Legacy = 2 }
VALUES.AvatarSettingsCustomAccessoryMode = { PlayerChoice = 0, CustomAccessories = 1 }
VALUES.AvatarSettingsCustomBodyType = { AvatarReference = 0, BundleId = 1 }
VALUES.AvatarSettingsCustomClothingMode = { PlayerChoice = 0, CustomClothing = 1 }
VALUES.AvatarSettingsHitAndTouchDetectionMode = { UseParts = 0, UseCollider = 1, UseHitbox = 2 }
VALUES.AvatarSettingsJumpMode = { JumpHeight = 0, JumpPower = 1 }
VALUES.AvatarSettingsLegacyCollisionMode = { R6Colliders = 0, InnerBoxColliders = 1 }
VALUES.AvatarSettingsScaleMode = { PlayerChoice = 0, CustomScale = 1 }
VALUES.AvatarSettingsTouchAndQueryDetectionMode = { UseParts = 0, UseCollider = 1, UseHitbox = 2 }
VALUES.AvatarThumbnailCustomizationType = { Closeup = 1, FullBody = 2 }
VALUES.AvatarUnificationMode = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.Axis = { X = 0, Y = 1, Z = 2 }
VALUES.BasicMeshPartShape = { Capsule = 5, Cone = 6, RoundedBox = 7 }
VALUES.BenefitType = { DeveloperProduct = 0, AvatarAsset = 1, AvatarBundle = 2 }
VALUES.BinType = { Script = 0, GameTool = 1, Grab = 2, Clone = 3, Hammer = 4 }
VALUES.BodyPart = { Head = 0, Torso = 1, LeftArm = 2, RightArm = 3, LeftLeg = 4, RightLeg = 5 }
VALUES.BodyPartR15 = { Head = 0, UpperTorso = 1, LowerTorso = 2, LeftFoot = 3, LeftLowerLeg = 4, LeftUpperLeg = 5, RightFoot = 6, RightLowerLeg = 7, RightUpperLeg = 8, LeftHand = 9, LeftLowerArm = 10, LeftUpperArm = 11, RightHand = 12, RightLowerArm = 13, RightUpperArm = 14, RootPart = 15, Unknown = 17 }
VALUES.BorderMode = { Outline = 0, Middle = 1, Inset = 2 }
VALUES.BorderStrokePosition = { Outer = 0, Center = 1, Inner = 2 }
VALUES.BranchStatus = { Draft = 0, ReadyToMerge = 1, Merged = 2, Archived = 3 }
VALUES.BreakReason = { Other = 0, Error = 1, SpecialBreakpoint = 2, UserBreakpoint = 3 }
VALUES.BreakpointRemoveReason = { Requested = 0, ScriptChanged = 1, ScriptRemoved = 2 }
VALUES.BulkMoveMode = { FireAllEvents = 0, FireCFrameChanged = 1 }
VALUES.BundleType = { BodyParts = 1, Animations = 2, Shoes = 3, DynamicHead = 4, DynamicHeadAvatar = 5 }
VALUES.Button = { Dismount = 8, Jump = 32 }
VALUES.ButtonStyle = { Custom = 0, RobloxButtonDefault = 1, RobloxButton = 2, RobloxRoundButton = 3, RobloxRoundDefaultButton = 4, RobloxRoundDropdownButton = 5 }
VALUES.CageType = { Inner = 0, Outer = 1 }
VALUES.CameraMode = { Classic = 0, LockFirstPerson = 1 }
VALUES.CameraNavigationModel = { Roblox = 0, IndustryCompatible = 1 }
VALUES.CameraPanMode = { Classic = 0, EdgeBump = 1 }
VALUES.CameraRotateCursorLock = { Never = 0, FpsOnly = 1, BothModes = 2 }
VALUES.CameraSpeedAdjustBinding = { None = 0, RmbScroll = 1, AltScroll = 2 }
VALUES.CameraType = { Fixed = 0, Attach = 1, Watch = 2, Track = 3, Follow = 4, Custom = 5, Scriptable = 6, Orbital = 7 }
VALUES.CanCollaborateError = { Invalid = 0, None = 1, NotAgeVerified = 2, OutsideAgeBucket = 3, TooManyCollaborators = 4, PCBlock = 5, NotFound = 6, OutsideOwnerAgeBucket = 7, NotAuthorized = 8, OutsideAgeBucketTcPc = 9, OtherCollaboratorSettingsPreventTrust = 10, AgeVerificationCountryBlocked = 11, OtherUserCannotCollaborate = 12 }
VALUES.CaptureGalleryPermission = { ReadAndUpload = 0 }
VALUES.CaptureType = { Screenshot = 1, Video = 2 }
VALUES.CatalogCategoryFilter = { None = 1, Featured = 2, Collectibles = 3, CommunityCreations = 4, Premium = 5, Recommended = 6 }
VALUES.CatalogSortAggregation = { Past12Hours = 1, PastDay = 2, Past3Days = 3, PastWeek = 4, PastMonth = 5, AllTime = 6 }
VALUES.CatalogSortType = { Relevance = 1, PriceHighToLow = 2, PriceLowToHigh = 3, MostFavorited = 5, RecentlyCreated = 6, Bestselling = 7 }
VALUES.CellBlock = { Solid = 0, VerticalWedge = 1, CornerWedge = 2, InverseCornerWedge = 3, HorizontalWedge = 4 }
VALUES.CellMaterial = { Empty = 0, Grass = 1, Sand = 2, Brick = 3, Granite = 4, Asphalt = 5, Iron = 6, Aluminum = 7, Gold = 8, WoodPlank = 9, WoodLog = 10, Gravel = 11, CinderBlock = 12, MossyStone = 13, Cement = 14, RedPlastic = 15, BluePlastic = 16, Water = 17 }
VALUES.CellOrientation = { NegZ = 0, X = 1, Z = 2, NegX = 3 }
VALUES.CenterDialogType = { UnsolicitedDialog = 1, PlayerInitiatedDialog = 2, ModalDialog = 3, QuitDialog = 4 }
VALUES.CharacterControlMode = { Default = 0, Legacy = 1, NoCharacterController = 2, LuaCharacterController = 3 }
VALUES.ChatCallbackType = { OnCreatingChatWindow = 1, OnClientSendingMessage = 2, OnClientFormattingMessage = 3, OnServerReceivingMessage = 17 }
VALUES.ChatColor = { Blue = 0, Green = 1, Red = 2, White = 3 }
VALUES.ChatMode = { Menu = 0, TextAndMenu = 1 }
VALUES.ChatPrivacyMode = { AllUsers = 0, NoOne = 1, Friends = 2 }
VALUES.ChatRestrictionStatus = { Unknown = 0, NotRestricted = 1, Restricted = 2 }
VALUES.ChatStyle = { Classic = 0, Bubble = 1, ClassicAndBubble = 2 }
VALUES.ChatVersion = { LegacyChatService = 0, TextChatService = 1 }
VALUES.ClientAnimatorThrottlingMode = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.CloseReason = { Unknown = 0, RobloxMaintenance = 1, DeveloperShutdown = 2, DeveloperUpdate = 3, ServerEmpty = 4, OutOfMemory = 5, Moderation = 6 }
VALUES.CollaboratorStatus = { None = 0, Editing3D = 1, Scripting = 2, PrivateScripting = 3 }
VALUES.CollisionFidelity = { Default = 0, Hull = 1, Box = 2, PreciseConvexDecomposition = 3, Tunable = 4 }
VALUES.CommandPermission = { Plugin = 0, LocalUser = 1 }
VALUES.CompileTarget = { Client = 0, CoreScript = 1, Studio = 2, CoreScriptRaw = 3 }
VALUES.CompletionAcceptanceBehavior = { Insert = 0, Replace = 1, ReplaceOnEnterInsertOnTab = 2, InsertOnEnterReplaceOnTab = 3 }
VALUES.CompletionItemKind = { Text = 1, Method = 2, Function = 3, Constructor = 4, Field = 5, Variable = 6, Class = 7, Interface = 8, Module = 9, Property = 10, Unit = 11, Value = 12, Enum = 13, Keyword = 14, Snippet = 15, Color = 16, File = 17, Reference = 18, Folder = 19, EnumMember = 20, Constant = 21, Struct = 22, Event = 23, Operator = 24, TypeParameter = 25 }
VALUES.CompletionItemTag = { Deprecated = 1, IncorrectIndexType = 2, PluginPermissions = 3, CommandLinePermissions = 4, RobloxPermissions = 5, AddParens = 6, PutCursorInParens = 7, TypeCorrect = 8, ClientServerBoundaryViolation = 9, Invalidated = 10, PutCursorBeforeEnd = 11 }
VALUES.CompletionTriggerKind = { Invoked = 1, TriggerCharacter = 2, TriggerForIncompleteCompletions = 3 }
VALUES.CompositeValueCurveType = { ColorRGB = 0, ColorHSV = 1, NumberRange = 2, Rect = 3, UDim = 4, UDim2 = 5, Vector2 = 6, Vector3 = 7 }
VALUES.CompressionAlgorithm = { Zstd = 0 }
VALUES.ComputerCameraMovementMode = { Default = 0, Classic = 1, Follow = 2, Orbital = 3, CameraToggle = 4 }
VALUES.ComputerMovementMode = { Default = 0, KeyboardMouse = 1, ClickToMove = 2 }
VALUES.ConfigSnapshotErrorState = { None = 0, LoadFailed = 1 }
VALUES.ConnectionError = { OK = 0, Unknown = 1, ConnectErrors = 2, AlreadyConnected = 3, NoFreeIncomingConnections = 4, ConnectionBanned = 5, InvalidPassword = 6, IncompatibleProtocolVersion = 7, IPRecentlyConnected = 8, OurSystemRequiresSecurity = 9, SecurityKeyMismatch = 10, DisconnectErrors = 256, DisconnectBadhash = 257, DisconnectSecurityKeyMismatch = 258, DisconnectProtocolMismatch = 259, DisconnectReceivePacketError = 260, DisconnectReceivePacketStreamError = 261, DisconnectSendPacketError = 262, DisconnectIllegalTeleport = 263, DisconnectDuplicatePlayer = 264, DisconnectDuplicateTicket = 265, DisconnectTimeout = 266, DisconnectLuaKick = 267, DisconnectOnRemoteSysStats = 268, DisconnectHashTimeout = 269, DisconnectCloudEditKick = 270, DisconnectPlayerless = 271, DisconnectNewSecurityKeyMismatch = 272, DisconnectEvicted = 273, DisconnectDevMaintenance = 274, DisconnectRobloxMaintenance = 275, DisconnectRejoin = 276, DisconnectConnectionLost = 277, DisconnectIdle = 278, DisconnectRaknetErrors = 279, DisconnectWrongVersion = 280, DisconnectBySecurityPolicy = 281, DisconnectBlockedIP = 282, DisconnectClientFailure = 284, DisconnectClientRequest = 285, DisconnectPrivateServerKickout = 286, DisconnectModeratedGame = 287, ServerShutdown = 288, ReplicatorTimeout = 290, PlayerRemoved = 291, DisconnectOutOfMemoryKeepPlayingLeave = 292, DisconnectRomarkEndOfTest = 293, DisconnectCollaboratorPermissionRevoked = 294, DisconnectCollaboratorUnderage = 295, NetworkInternal = 296, NetworkSend = 297, NetworkTimeout = 298, NetworkMisbehavior = 299, NetworkSecurity = 300, ReplacementReady = 301, ServerEmpty = 302, PhantomFreeze = 303, AndroidAnticheatKick = 304, AndroidEmulatorKick = 305, AndroidRootedKick = 306, ScreentimeLockoutKick = 307, DisconnectionNotification = 308, DisconnectVerboselyModeratedGame = 309, DisconnectCollaboratorNotAgeVerified = 310, DisconnectCollaboratorTrustedConnectionsRequired = 311, DisconnectCollaboratorOwnerActionRequired = 312, DisconnectCollaboratorTooManyCollaborators = 313, DisconnectCollaboratorUnknownError = 314, DisconnectCollaboratorRequestedEviction = 315, DisconnectCollaboratorTrustedConnectionsRequiredPC = 316, DisconnectRemoteAttestationUnsupported = 317, DisconnectRemoteAttestationGeneralFailure = 318, DisconnectRemoteAttestationTimeout = 319, DisconnectRemoteAttestationOSOutOfDate = 320, DisconnectRemoteAttestationBootValidationFailure = 321, PlacelaunchErrors = 512, PlacelaunchDisabled = 515, PlacelaunchError = 516, PlacelaunchGameEnded = 517, PlacelaunchGameFull = 518, PlacelaunchUserLeft = 522, PlacelaunchRestricted = 523, PlacelaunchUnauthorized = 524, PlacelaunchFlooded = 525, PlacelaunchHashExpired = 526, PlacelaunchHashException = 527, PlacelaunchPartyCannotFit = 528, PlacelaunchHttpError = 529, PlacelaunchUserPrivacyUnauthorized = 533, PlacelaunchVipOwnerNotPresent = 541, PlacelaunchAgeVerificationRequired = 542, PlacelaunchParentalApprovalRequired = 543, PlacelaunchCoreGated = 544, PlacelaunchCollaborationCoreGated = 545, PlacelaunchCreatorBan = 600, PlacelaunchDeviceBlock = 601, PlacelaunchCustomMessage = 610, PlacelaunchOtherError = 611, TeleportErrors = 768, TeleportFailure = 769, TeleportGameNotFound = 770, TeleportGameEnded = 771, TeleportGameFull = 772, TeleportUnauthorized = 773, TeleportFlooded = 774, TeleportIsTeleporting = 775, TransportErrors = 1024, DisconnectTransportIoError = 1025, DisconnectTransportIoInternetError = 1026, DisconnectTransportProtocolError = 1027, DisconnectTransportNgtcp2Error = 1028, DisconnectTransportQuicError = 1029, DisconnectTransportRnaError = 1030 }
VALUES.ConnectionState = { Connected = 0, Disconnected = 1 }
VALUES.ContentSourceType = { None = 0, Uri = 1, Object = 2, Opaque = 3 }
VALUES.ContextActionPriority = { Low = 1000, Medium = 2000, High = 3000 }
VALUES.ContextActionResult = { Sink = 0, Pass = 1 }
VALUES.ControlMode = { Classic = 0, MouseLockSwitch = 1 }
VALUES.CoreGuiType = { PlayerList = 0, Health = 1, Backpack = 2, Chat = 3, All = 4, EmotesMenu = 5, SelfView = 6, Captures = 7, AvatarSwitcher = 8, ExperienceShop = 9 }
VALUES.CreateAssetResult = { Success = 1, PermissionDenied = 2, UploadFailed = 3, Unknown = 4 }
VALUES.CreateContentResult = { Success = 1, PermissionDenied = 2, UploadFailed = 3, StorageLimitExceeded = 4, Unknown = 5 }
VALUES.CreateOutfitFailure = { InvalidName = 1, OutfitLimitReached = 2, Other = 3 }
VALUES.CreatorType = { User = 0, Group = 1 }
VALUES.CreatorTypeFilter = { User = 0, Group = 1, All = 2 }
VALUES.CurrencyType = { Default = 0, Robux = 1, Tix = 2 }
VALUES.CustomCameraMode = { Default = 0, Classic = 1, Follow = 2 }
VALUES.DataModelChangeType = { Add = 0, Remove = 1, Modify = 2, AddPackage = 3 }
VALUES.DataModelExtractorFileType = { PlaceFile = 0, FirstSlice = 1, NonFirstSlice = 2 }
VALUES.DataStoreRequestType = { GetAsync = 0, SetIncrementAsync = 1, UpdateAsync = 2, GetSortedAsync = 3, SetIncrementSortedAsync = 4, OnUpdate = 5, ListAsync = 6, GetVersionAsync = 7, RemoveVersionAsync = 8, StandardRead = 9, StandardWrite = 10, StandardList = 11, StandardRemove = 12, OrderedRead = 13, OrderedWrite = 14, OrderedList = 15, OrderedRemove = 16 }
VALUES.DebugBreakModeType = { Never = 0, Always = 1, Unhandled = 2 }
VALUES.DebuggerEndReason = { ClientRequest = 0, Timeout = 1, InvalidHost = 2, Disconnected = 3, ServerShutdown = 4, ServerProtocolMismatch = 5, ConfigurationFailed = 6, RpcError = 7 }
VALUES.DebuggerExceptionBreakMode = { Never = 0, Always = 1, Unhandled = 2 }
VALUES.DebuggerFrameType = { C = 0, Lua = 1 }
VALUES.DebuggerPauseReason = { Unknown = 0, Requested = 1, Breakpoint = 2, Exception = 3, SingleStep = 4, Entrypoint = 5 }
VALUES.DebuggerResumeType = { StepInto = 0, StepOut = 1, StepOver = 2, Resume = 3 }
VALUES.DebuggerStatus = { Success = 0, Timeout = 1, ConnectionLost = 2, InvalidResponse = 3, InternalError = 4, InvalidState = 5, RpcError = 6, InvalidArgument = 7, ConnectionClosed = 8 }
VALUES.DefaultScriptSyncFileType = { Lua = 0, Luau = 1 }
VALUES.DevCameraOcclusionMode = { Zoom = 0, Invisicam = 1 }
VALUES.DevComputerCameraMovementMode = { UserChoice = 0, Classic = 1, Follow = 2, Orbital = 3, CameraToggle = 4 }
VALUES.DevComputerMovementMode = { UserChoice = 0, KeyboardMouse = 1, ClickToMove = 2, Scriptable = 3 }
VALUES.DevTouchCameraMovementMode = { UserChoice = 0, Classic = 1, Follow = 2, Orbital = 3 }
VALUES.DevTouchMovementMode = { UserChoice = 0, Thumbstick = 1, DPad = 2, Thumbpad = 3, ClickToMove = 4, Scriptable = 5, DynamicThumbstick = 6 }
VALUES.DeveloperMemoryTag = { Internal = 0, HttpCache = 1, Instances = 2, Signals = 3, LuaHeap = 4, Script = 5, PhysicsCollision = 6, BaseParts = 7, GraphicsSolidModels = 8, GraphicsMeshParts = 10, GraphicsParticles = 11, GraphicsParts = 12, GraphicsSpatialHash = 13, GraphicsTerrain = 14, GraphicsTexture = 15, GraphicsTextureCharacter = 16, Sounds = 17, StreamingSounds = 18, TerrainVoxels = 19, Gui = 21, Animation = 22, Navigation = 23, GeometryCSG = 24, GraphicsSlimModels = 25 }
VALUES.DeviceFeatureType = { DeviceCapture = 0, InExperienceFAE = 1 }
VALUES.DeviceForm = { Console = 0, Phone = 1, Tablet = 2, Desktop = 3, VR = 4 }
VALUES.DeviceLevel = { Low = 0, Medium = 1, High = 2 }
VALUES.DeviceSimulatorScalingMode = { ScaleToPhysicalSize = 0, ActualResolution = 1, FitToWindow = 2 }
VALUES.DeviceType = { Unknown = 0, Desktop = 1, Tablet = 2, Phone = 3, TV = 4 }
VALUES.DialogBehaviorType = { SinglePlayer = 0, MultiplePlayers = 1 }
VALUES.DialogPurpose = { Quest = 0, Help = 1, Shop = 2 }
VALUES.DialogTone = { Neutral = 0, Friendly = 1, Enemy = 2 }
VALUES.DigitsRigDescriptionSide = { None = 0, Left = 1, Right = 2 }
VALUES.DiscountType = { Uncategorized = 0 }
VALUES.DisplayScalingMode = { Default = 0, Legacy = 1, Responsive = 2 }
VALUES.DisplaySize = { Small = 0, Medium = 1, Large = 2 }
VALUES.DistanceAttenuationMode = { Custom = 0, InverseTapered = 1, Linear = 2, LinearSquared = 3, Inverse = 4 }
VALUES.DomainType = { Experience = 1, Group = 2, OAuth = 3 }
VALUES.DominantAxis = { Width = 0, Height = 1 }
VALUES.DraftStatusCode = { OK = 0, DraftOutdated = 1, ScriptRemoved = 2, DraftCommitted = 3 }
VALUES.DragDetectorDragStyle = { TranslateLine = 0, TranslatePlane = 1, TranslatePlaneOrLine = 2, TranslateLineOrPlane = 3, TranslateViewPlane = 4, RotateAxis = 5, RotateTrackball = 6, Scriptable = 7, BestForDevice = 8 }
VALUES.DragDetectorPermissionPolicy = { Nobody = 0, Everybody = 1, Scriptable = 2 }
VALUES.DragDetectorResponseStyle = { Geometric = 0, Physical = 1, Custom = 2 }
VALUES.DraggerCoordinateSpace = { Object = 0, World = 1 }
VALUES.DraggerMovementMode = { Geometric = 0, Physical = 1 }
VALUES.DraggingScrollBar = { None = 0, Horizontal = 1, Vertical = 2 }
VALUES.EasingDirection = { In = 0, Out = 1, InOut = 2 }
VALUES.EasingStyle = { Linear = 0, Sine = 1, Back = 2, Quad = 3, Quart = 4, Quint = 5, Bounce = 6, Elastic = 7, Exponential = 8, Circular = 9, Cubic = 10, Bezier = 11, Spring = 12 }
VALUES.EditableStatus = { Unknown = 0, Allowed = 1, Disallowed = 2 }
VALUES.ElasticBehavior = { WhenScrollable = 0, Always = 1, Never = 2 }
VALUES.EmitterPositionType = { Parent = 0, Instance = 1 }
VALUES.EngagementLevel = { Unknown = 0, Inactive = 1, Low = 2, Medium = 3, High = 4 }
VALUES.EngineFolder = { Screenshots = 0, Videos = 1, Logs = 2, ClientSettings = 3 }
VALUES.EnviromentalPhysicsThrottle = { DefaultAuto = 0, Disabled = 1, Always = 2, Skip2 = 3, Skip4 = 4, Skip8 = 5, Skip16 = 6 }
VALUES.ExperienceActivationStatus = { Unknown = 0, New = 1, Active = 2, Lapsed = 3, Reactivated = 4 }
VALUES.ExperienceAuthScope = { DefaultScope = 0, CreatorAssetsCreate = 1 }
VALUES.ExperienceEventStatus = { Active = 0, Cancelled = 1, Moderated = 2, Unpublished = 3, Unknown = 4 }
VALUES.ExperienceRatingResult = { Completed = 1, Dismissed = 2, NotAllowed = 3, Failed = 4 }
VALUES.ExperienceStateCaptureSelectionMode = { Default = 0, SafetyHighlightMode = 1 }
VALUES.ExperienceStateRecordingLoadMode = { NewReplay = 0, ContiguousSlice = 1, NoncontiguousSlice = 2 }
VALUES.ExperienceStateRecordingLoadSourceType = { S3Url = 0, File = 1 }
VALUES.ExperienceStateRecordingPlaybackMode = { Undefined = 0, Stopped = 1, Playing = 2, Rewinding = 3 }
VALUES.ExplosionType = { NoCraters = 0, Craters = 1 }
VALUES.ExternalEditorMode = { SystemDefault = 0, UserSelectedEditor = 1 }
VALUES.FACSDataLod = { LOD0 = 0, LOD1 = 1, LODCount = 2 }
VALUES.FacialAgeEstimationResultType = { Complete = 0, Cancel = 1, Error = 2 }
VALUES.FacialAnimationStreamingState = { None = 0, Audio = 1, Video = 2, Place = 4, Server = 8 }
VALUES.FacsActionUnit = { ChinRaiserUpperLip = 0, ChinRaiser = 1, FlatPucker = 2, Funneler = 3, LowerLipSuck = 4, LipPresser = 5, LipsTogether = 6, MouthLeft = 7, MouthRight = 8, Pucker = 9, UpperLipSuck = 10, LeftCheekPuff = 11, LeftDimpler = 12, LeftLipCornerDown = 13, LeftLowerLipDepressor = 14, LeftLipCornerPuller = 15, LeftLipStretcher = 16, LeftUpperLipRaiser = 17, RightCheekPuff = 18, RightDimpler = 19, RightLipCornerDown = 20, RightLowerLipDepressor = 21, RightLipCornerPuller = 22, RightLipStretcher = 23, RightUpperLipRaiser = 24, JawDrop = 25, JawLeft = 26, JawRight = 27, Corrugator = 28, LeftBrowLowerer = 29, LeftOuterBrowRaiser = 30, LeftNoseWrinkler = 31, LeftInnerBrowRaiser = 32, RightBrowLowerer = 33, RightOuterBrowRaiser = 34, RightInnerBrowRaiser = 35, RightNoseWrinkler = 36, EyesLookDown = 37, EyesLookLeft = 38, EyesLookUp = 39, EyesLookRight = 40, LeftCheekRaiser = 41, LeftEyeUpperLidRaiser = 42, LeftEyeClosed = 43, RightCheekRaiser = 44, RightEyeUpperLidRaiser = 45, RightEyeClosed = 46, TongueDown = 47, TongueOut = 48, TongueUp = 49 }
VALUES.FeatureChannelEncoding = { Float32 = 0, Float16 = 1 }
VALUES.FeatureMatchingSource = { Input = 0, Continuity = 1, Ignore = 2 }
VALUES.FeatureNormalization = { None = 0, StandardScore = 1, UnitL2 = 2 }
VALUES.FeatureRestrictionAbuseVector = { ExperienceChat = 0, Communication = 1 }
VALUES.FeatureSelectionMode = { Nearest = 0, WeightedRandom = 1 }
VALUES.FeedbackType = { Feedback = 0, PlayerSupport = 1 }
VALUES.FieldOfViewMode = { Vertical = 0, Diagonal = 1, MaxAxis = 2 }
VALUES.FillDirection = { Horizontal = 0, Vertical = 1 }
VALUES.FilterErrorType = { BackslashNotEscapingAnything = 0, BadBespokeFilter = 1, BadName = 2, IncompleteOr = 3, IncompleteParenthesis = 4, InvalidDoubleStar = 5, InvalidTilde = 6, PropertyBadOperator = 7, PropertyDoesNotExist = 8, PropertyInvalidField = 9, PropertyInvalidValue = 10, PropertyUnsupportedFields = 11, PropertyUnsupportedProperty = 12, UnexpectedNameIndex = 13, UnexpectedToken = 14, UnfinishedBinaryOperator = 15, UnfinishedQuote = 16, UnknownBespokeFilter = 17, WildcardInProperty = 18 }
VALUES.FilterResult = { Accepted = 0, Rejected = 1 }
VALUES.FilterType = { Exclude = 0, Include = 1 }
VALUES.FinishRecordingOperation = { Cancel = 0, Commit = 1, Append = 2 }
VALUES.FluidFidelity = { Automatic = 0, UseCollisionGeometry = 1, UsePreciseGeometry = 2 }
VALUES.FluidForces = { Default = 0, Experimental = 1 }
VALUES.FollowTwistBoneAxisMode = { Local = 0, Follower = 1, StartToEndBone = 2 }
VALUES.Font = { Legacy = 0, Arial = 1, ArialBold = 2, SourceSans = 3, SourceSansBold = 4, SourceSansLight = 5, SourceSansItalic = 6, Bodoni = 7, Garamond = 8, Cartoon = 9, Code = 10, Highway = 11, SciFi = 12, Arcade = 13, Fantasy = 14, Antique = 15, SourceSansSemibold = 16, Gotham = 17, GothamMedium = 18, GothamBold = 19, GothamBlack = 20, AmaticSC = 21, Bangers = 22, Creepster = 23, DenkOne = 24, Fondamento = 25, FredokaOne = 26, GrenzeGotisch = 27, IndieFlower = 28, JosefinSans = 29, Jura = 30, Kalam = 31, LuckiestGuy = 32, Merriweather = 33, Michroma = 34, Nunito = 35, Oswald = 36, PatrickHand = 37, PermanentMarker = 38, Roboto = 39, RobotoCondensed = 40, RobotoMono = 41, Sarpanch = 42, SpecialElite = 43, TitilliumWeb = 44, Ubuntu = 45, BuilderSans = 46, BuilderSansMedium = 47, BuilderSansBold = 48, BuilderSansExtraBold = 49, Arimo = 50, ArimoBold = 51, Unknown = 100 }
VALUES.FontSize = { Size8 = 0, Size9 = 1, Size10 = 2, Size11 = 3, Size12 = 4, Size14 = 5, Size18 = 6, Size24 = 7, Size36 = 8, Size48 = 9, Size28 = 10, Size32 = 11, Size42 = 12, Size60 = 13, Size96 = 14 }
VALUES.FontStyle = { Normal = 0, Italic = 1 }
VALUES.FontWeight = { Thin = 100, ExtraLight = 200, Light = 300, Regular = 400, Medium = 500, SemiBold = 600, Bold = 700, ExtraBold = 800, Heavy = 900 }
VALUES.ForceLimitMode = { Magnitude = 0, PerAxis = 1 }
VALUES.FormFactor = { Symmetric = 0, Brick = 1, Plate = 2, Custom = 3 }
VALUES.FrameStyle = { Custom = 0, ChatBlue = 1, RobloxSquare = 2, RobloxRound = 3, ChatGreen = 4, ChatRed = 5, DropShadow = 6 }
VALUES.FramerateManagerMode = { Automatic = 0, On = 1, Off = 2 }
VALUES.FriendRequestEvent = { Issue = 0, Revoke = 1, Accept = 2, Deny = 3 }
VALUES.FriendStatus = { Unknown = 0, NotFriend = 1, Friend = 2, FriendRequestSent = 3, FriendRequestReceived = 4 }
VALUES.FriendsCallingEndReason = { None = 0, LocalHangup = 1, RemoteHangup = 2, Missed = 3, Declined = 4, Failed = 5, Canceled = 6, NoReason = 7 }
VALUES.FriendsCallingParticipantErrors = { None = 0, Unknown = 1, ConnectionFailed = 2, PublishFailed = 3, PermissionDenied = 4 }
VALUES.FriendsCallingParticipantLeaveReason = { None = 0, Hangup = 1, Declined = 2, Missed = 3, Removed = 4, Failed = 5, TimedOut = 6 }
VALUES.FriendsCallingParticipantStatus = { Invited = 0, Ringing = 1, Joined = 2, Declined = 3, Left = 4, Removed = 5, Ineligible = 6, TimedOut = 7, Muted = 8 }
VALUES.FriendsCallingPhase = { Idle = 0, Ringing = 1, Active = 2, Ended = 3 }
VALUES.FrustumStreamingMode = { Default = 0, Enabled = 1, Disabled = 2, Automatic = 3 }
VALUES.FunctionalTestResult = { Passed = 0, Warning = 1, Error = 2 }
VALUES.GameAvatarType = { R6 = 0, R15 = 1, PlayerChoice = 2 }
VALUES.GameDownloadPhase = { FetchingManifest = 0, CheckingGuards = 1, Downloading = 2 }
VALUES.GameDownloadResult = { Success = 0, ManifestUnavailable = 1, NotEnoughSpace = 2, NotOnWiFi = 3, NetworkMetered = 4, LowPowerMode = 5, Moderated = 6, NetworkError = 7, Cancelled = 8 }
VALUES.GameDownloadStartResult = { Started = 0, AlreadyDownloading = 1, GameDownloadInProgress = 2, NotOnWiFi = 3, NetworkMetered = 4, LowPowerMode = 5 }
VALUES.GamepadType = { Unknown = 0, PS4 = 1, PS5 = 2, XboxOne = 3 }
VALUES.GearGenreSetting = { AllGenres = 0, MatchingGenreOnly = 1 }
VALUES.GearType = { MeleeWeapons = 0, RangedWeapons = 1, Explosives = 2, PowerUps = 3, NavigationEnhancers = 4, MusicalInstruments = 5, SocialItems = 6, BuildingTools = 7, Transport = 8 }
VALUES.GenerateMomentTextResult = { Success = 0, Pending = 1, Failed = 2, Filtered = 3 }
VALUES.Genre = { All = 0, TownAndCity = 1, Fantasy = 2, SciFi = 3, Ninja = 4, Scary = 5, Pirate = 6, Adventure = 7, Sports = 8, Funny = 9, WildWest = 10, War = 11, SkatePark = 12, Tutorial = 13 }
VALUES.GradientTileMode = { Clamp = 0, Repeat = 1, Mirror = 2 }
VALUES.GradientType = { Linear = 0, Radial = 1, Conical = 2, Elliptical = 3 }
VALUES.GraphicsMode = { Automatic = 1, Direct3D11 = 2, OpenGL = 4, Metal = 5, Vulkan = 6, NoGraphics = 9 }
VALUES.GraphicsOptimizationMode = { Performance = 0, Balanced = 1, Quality = 2 }
VALUES.GroupMembershipStatus = { None = 0, Joined = 1, JoinRequestPending = 2, AlreadyMember = 3 }
VALUES.GuiNavigationDirection = { None = 0, Up = 1, Down = 2, Left = 3, Right = 4, Forward = 5, Backward = 6 }
VALUES.GuiState = { Idle = 0, Hover = 1, Press = 2, NonInteractable = 3 }
VALUES.GuiType = { Core = 0, Custom = 1, PlayerNameplates = 2, CustomBillboards = 3, CoreBillboards = 4 }
VALUES.HandlesStyle = { Resize = 0, Movement = 1 }
VALUES.HapticEffectType = { Custom = 0, UIHover = 1, UIClick = 2, UINotification = 3, GameplayExplosion = 4, GameplayCollision = 5 }
VALUES.HashAlgorithm = { Blake2b = 0, Blake3 = 1, Md5 = 2, Sha1 = 3, Sha256 = 4 }
VALUES.HighlightDepthMode = { AlwaysOnTop = 0, Occluded = 1 }
VALUES.HorizontalAlignment = { Center = 0, Left = 1, Right = 2 }
VALUES.HoverAnimateSpeed = { VerySlow = 0, Slow = 1, Medium = 2, Fast = 3, VeryFast = 4 }
VALUES.HttpCachePolicy = { None = 0, Full = 1, DataOnly = 2, Default = 3, InternalRedirectRefresh = 4 }
VALUES.HttpCompression = { None = 0, Gzip = 1 }
VALUES.HttpContentType = { ApplicationJson = 0, ApplicationXml = 1, ApplicationUrlEncoded = 2, TextPlain = 3, TextXml = 4 }
VALUES.HttpError = { OK = 0, InvalidUrl = 1, DnsResolve = 2, ConnectFail = 3, OutOfMemory = 4, TimedOut = 5, TooManyRedirects = 6, InvalidRedirect = 7, NetFail = 8, Aborted = 9, SslConnectFail = 10, SslVerificationFail = 11, Unknown = 12, ConnectionClosed = 13, ServerProtocolError = 14, CreatorEnvironmentsNotSupportedByService = 15, InactivityTimeout = 16, TooManyOutstandingRequests = 17, InvalidRangeResponse = 18 }
VALUES.HttpRequestType = { Default = 0, MarketplaceService = 2, Players = 7, Chat = 15, Avatar = 16, Analytics = 23, Localization = 25 }
VALUES.HumanoidCollisionType = { OuterBox = 0, InnerBox = 1 }
VALUES.HumanoidDisplayDistanceType = { Viewer = 0, Subject = 1, None = 2 }
VALUES.HumanoidHealthDisplayType = { DisplayWhenDamaged = 0, AlwaysOn = 1, AlwaysOff = 2 }
VALUES.HumanoidRigType = { R6 = 0, R15 = 1 }
VALUES.HumanoidStateType = { FallingDown = 0, Ragdoll = 1, GettingUp = 2, Jumping = 3, Swimming = 4, Freefall = 5, Flying = 6, Landed = 7, Running = 8, RunningNoPhysics = 10, StrafingNoPhysics = 11, Climbing = 12, Seated = 13, PlatformStanding = 14, Dead = 15, Physics = 16, None = 18 }
VALUES.IKCollisionsMode = { NoCollisions = 0, OtherMechanismsAnchored = 1, IncludeContactedMechanisms = 2 }
VALUES.IKControlConstraintSupport = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.IKControlType = { Transform = 0, Position = 1, Rotation = 2, LookAt = 3 }
VALUES.IXPLoadingStatus = { None = 0, Pending = 1, Initialized = 2, ErrorInvalidUser = 3, ErrorConnection = 4, ErrorJsonParse = 5, ErrorTimedOut = 6 }
VALUES.ImageAlphaType = { Default = 1, LockCanvasAlpha = 2, LockCanvasColor = 3 }
VALUES.ImageCombineType = { BlendSourceOver = 1, Overwrite = 2, Add = 3, Multiply = 4, AlphaBlend = 5, NormalMapBlend = 6, Subtract = 7, Darken = 8, Lighten = 9, Screen = 10, Overlay = 11, SoftLight = 12, HardLight = 13, Difference = 14 }
VALUES.InOut = { Edge = 0, Inset = 1, Center = 2 }
VALUES.InfoType = { Asset = 0, Product = 1, GamePass = 2, Subscription = 3, Bundle = 4 }
VALUES.InitialDockState = { Top = 0, Bottom = 1, Left = 2, Right = 3, Float = 4 }
VALUES.InputActionType = { Bool = 0, Direction1D = 1, Direction2D = 2, Direction3D = 3, ViewportPosition = 4 }
VALUES.InputBindingType = { Automatic = 0, Scriptable = 1 }
VALUES.InputSink = { None = 0, Activate = 1, All = 100 }
VALUES.InputType = { NoInput = 0, Constant = 12, Sin = 13 }
VALUES.InstanceFileSyncStatus = { NotSynced = 0, Errored = 1, SyncedAsRoot = 2, SyncedAsDescendant = 3, AncestorErrored = 4 }
VALUES.IntentReplicability = {}
VALUES.IntermediateMeshGenerationResult = { HighQualityMesh = 0 }
VALUES.InternalVideoUsage = { Default = 0, WatchPage = 1, HomeCarousel = 2, FeatureTileAd = 3 }
VALUES.InterpolationThrottlingMode = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.InviteState = { Placed = 0, Accepted = 1, Declined = 2, Missed = 3 }
VALUES.ItemLineAlignment = { Automatic = 0, Start = 1, Center = 2, End = 3, Stretch = 4 }
VALUES.JoinSource = { CreatedItemAttribution = 1 }
VALUES.JointCreationMode = { All = 0, Surface = 1, None = 2 }
VALUES.KeyCode = { None = 0, Backspace = 8, Tab = 9, Clear = 12, Return = 13, Pause = 19, Escape = 27, Space = 32, QuotedDouble = 34, Hash = 35, Dollar = 36, Percent = 37, Ampersand = 38, Quote = 39, LeftParenthesis = 40, RightParenthesis = 41, Asterisk = 42, Plus = 43, Comma = 44, Minus = 45, Period = 46, Slash = 47, Zero = 48, One = 49, Two = 50, Three = 51, Four = 52, Five = 53, Six = 54, Seven = 55, Eight = 56, Nine = 57, Colon = 58, Semicolon = 59, LessThan = 60, Equals = 61, GreaterThan = 62, Question = 63, At = 64, LeftBracket = 91, BackSlash = 92, RightBracket = 93, Caret = 94, Underscore = 95, Backquote = 96, A = 97, B = 98, C = 99, D = 100, E = 101, F = 102, G = 103, H = 104, I = 105, J = 106, K = 107, L = 108, M = 109, N = 110, O = 111, P = 112, Q = 113, R = 114, S = 115, T = 116, U = 117, V = 118, W = 119, X = 120, Y = 121, Z = 122, LeftCurly = 123, Pipe = 124, RightCurly = 125, Tilde = 126, Delete = 127, World0 = 160, World1 = 161, World2 = 162, World3 = 163, World4 = 164, World5 = 165, World6 = 166, World7 = 167, World8 = 168, World9 = 169, World10 = 170, World11 = 171, World12 = 172, World13 = 173, World14 = 174, World15 = 175, World16 = 176, World17 = 177, World18 = 178, World19 = 179, World20 = 180, World21 = 181, World22 = 182, World23 = 183, World24 = 184, World25 = 185, World26 = 186, World27 = 187, World28 = 188, World29 = 189, World30 = 190, World31 = 191, World32 = 192, World33 = 193, World34 = 194, World35 = 195, World36 = 196, World37 = 197, World38 = 198, World39 = 199, World40 = 200, World41 = 201, World42 = 202, World43 = 203, World44 = 204, World45 = 205, World46 = 206, World47 = 207, World48 = 208, World49 = 209, World50 = 210, World51 = 211, World52 = 212, World53 = 213, World54 = 214, World55 = 215, World56 = 216, World57 = 217, World58 = 218, World59 = 219, World60 = 220, World61 = 221, World62 = 222, World63 = 223, World64 = 224, World65 = 225, World66 = 226, World67 = 227, World68 = 228, World69 = 229, World70 = 230, World71 = 231, World72 = 232, World73 = 233, World74 = 234, World75 = 235, World76 = 236, World77 = 237, World78 = 238, World79 = 239, World80 = 240, World81 = 241, World82 = 242, World83 = 243, World84 = 244, World85 = 245, World86 = 246, World87 = 247, World88 = 248, World89 = 249, World90 = 250, World91 = 251, World92 = 252, World93 = 253, World94 = 254, World95 = 255, KeypadZero = 256, KeypadOne = 257, KeypadTwo = 258, KeypadThree = 259, KeypadFour = 260, KeypadFive = 261, KeypadSix = 262, KeypadSeven = 263, KeypadEight = 264, KeypadNine = 265, KeypadPeriod = 266, KeypadDivide = 267, KeypadMultiply = 268, KeypadMinus = 269, KeypadPlus = 270, KeypadEnter = 271, KeypadEquals = 272, Up = 273, Down = 274, Right = 275, Left = 276, Insert = 277, Home = 278, End = 279, PageUp = 280, PageDown = 281, F1 = 282, F2 = 283, F3 = 284, F4 = 285, F5 = 286, F6 = 287, F7 = 288, F8 = 289, F9 = 290, F10 = 291, F11 = 292, F12 = 293, F13 = 294, F14 = 295, F15 = 296, NumLock = 300, CapsLock = 301, ScrollLock = 302, RightShift = 303, LeftShift = 304, RightControl = 305, LeftControl = 306, RightAlt = 307, LeftAlt = 308, RightMeta = 309, LeftMeta = 310, LeftSuper = 311, RightSuper = 312, Mode = 313, Compose = 314, Help = 315, Print = 316, SysReq = 317, Break = 318, Menu = 319, Power = 320, Euro = 321, Undo = 322, ButtonX = 1000, ButtonY = 1001, ButtonA = 1002, ButtonB = 1003, ButtonR1 = 1004, ButtonL1 = 1005, ButtonR2 = 1006, ButtonL2 = 1007, ButtonR3 = 1008, ButtonL3 = 1009, ButtonStart = 1010, ButtonSelect = 1011, DPadLeft = 1012, DPadRight = 1013, DPadUp = 1014, DPadDown = 1015, Thumbstick1 = 1016, Thumbstick2 = 1017, Thumbstick1Up = 1018, Thumbstick1Down = 1019, Thumbstick1Left = 1020, Thumbstick1Right = 1021, Thumbstick2Up = 1022, Thumbstick2Down = 1023, Thumbstick2Left = 1024, Thumbstick2Right = 1025, MouseLeftButton = 1026, MouseRightButton = 1027, MouseMiddleButton = 1028, MouseBackButton = 1029, MouseNoButton = 1030, MouseX = 1031, MouseY = 1032, MousePosition = 1033, TouchPosition = 1034, MouseWheel = 1035, TrackpadPan = 1040, TrackpadPinch = 1045, MouseDelta = 1048, TouchDelta = 1049, TouchPinch = 1050, ButtonCenter = 1051, ButtonBack = 1052, ButtonUp = 1053, ButtonDown = 1054, ButtonLeft = 1055, ButtonRight = 1056 }
VALUES.KeyCodeStringFormat = { Default = 0, Abbreviated = 1 }
VALUES.KeyInterpolationMode = { Constant = 0, Linear = 1, Cubic = 2 }
VALUES.KeywordFilterType = { Include = 0, Exclude = 1 }
VALUES.KnownWindow = { Main = 0 }
VALUES.LeftRight = { Left = 0, Center = 1, Right = 2 }
VALUES.LexemeType = { Eof = 0, Name = 1, QuotedString = 2, Number = 3, And = 4, Or = 5, Equal = 6, TildeEqual = 7, GreaterThan = 8, GreaterThanEqual = 9, LessThan = 10, LessThanEqual = 11, Colon = 12, Dot = 13, LeftParenthesis = 14, RightParenthesis = 15, Star = 16, DoubleStar = 17, ReservedSpecial = 18 }
VALUES.LightAttenuationMode = { Legacy = 0, Realistic = 1 }
VALUES.LightingStyle = { Realistic = 0, Soft = 1 }
VALUES.Limb = { Head = 0, Torso = 1, LeftArm = 2, RightArm = 3, LeftLeg = 4, RightLeg = 5, Unknown = 6 }
VALUES.LineJoinMode = { Round = 0, Bevel = 1, Miter = 2 }
VALUES.ListDisplayMode = { Horizontal = 0, Vertical = 1 }
VALUES.ListenerLocation = { Default = 0, None = 1, Character = 2, Camera = 3 }
VALUES.ListenerPositionType = { Parent = 0, Instance = 1 }
VALUES.ListenerType = { Camera = 0, CFrame = 1, ObjectPosition = 2, ObjectCFrame = 3 }
VALUES.LiveEditingAtomicUpdateResponse = { Success = 0, FailureGuidNotFound = 1, FailureHashMismatch = 2, FailureOperationIllegal = 3 }
VALUES.LiveEditingBroadcastMessageType = { Normal = 0, Warning = 1, Error = 2 }
VALUES.LoadCharacterLayeredClothing = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.LoadDynamicHeads = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.LocationType = { Character = 0, Camera = 1, ObjectPosition = 2 }
VALUES.LuauTypeCheckMode = { Default = 0, NoCheck = 1, Nonstrict = 2, Strict = 3 }
VALUES.MakeupType = { Face = 0, Lip = 1, Eye = 2 }
VALUES.MarketplaceBulkPurchasePromptStatus = { Completed = 1, Aborted = 2, Error = 3 }
VALUES.MarketplaceItemPurchaseStatus = { Success = 1, SystemError = 2, AlreadyOwned = 3, InsufficientRobux = 4, QuantityLimitExceeded = 5, QuotaExceeded = 6, NotForSale = 7, NotAvailableForPurchaser = 8, PriceMismatch = 9, SoldOut = 10, PurchaserIsSeller = 11, InsufficientMembership = 12, PlaceInvalid = 13 }
VALUES.MarketplaceProductType = { AvatarAsset = 1, AvatarBundle = 2 }
VALUES.MarkupKind = { PlainText = 0, Markdown = 1 }
VALUES.MatchmakingType = { Default = 1, XboxOnly = 2, PlayStationOnly = 3 }
VALUES.Material = { Plastic = 256, SmoothPlastic = 272, Neon = 288, Wood = 512, WoodPlanks = 528, Marble = 784, Basalt = 788, Slate = 800, CrackedLava = 804, Concrete = 816, Limestone = 820, Granite = 832, Pavement = 836, Brick = 848, Pebble = 864, Cobblestone = 880, Rock = 896, Sandstone = 912, CorrodedMetal = 1040, DiamondPlate = 1056, Foil = 1072, Metal = 1088, Grass = 1280, LeafyGrass = 1284, Sand = 1296, Fabric = 1312, Snow = 1328, Mud = 1344, Ground = 1360, Asphalt = 1376, Salt = 1392, Ice = 1536, Glacier = 1552, Glass = 1568, ForceField = 1584, Air = 1792, Water = 2048, Cardboard = 2304, Carpet = 2305, CeramicTiles = 2306, ClayRoofTiles = 2307, RoofShingles = 2308, Leather = 2309, Plaster = 2310, Rubber = 2311 }
VALUES.MaterialPattern = { Regular = 0, Organic = 1 }
VALUES.MembershipType = { None = 0, BuildersClub = 1, TurboBuildersClub = 2, OutrageousBuildersClub = 3, Premium = 4 }
VALUES.MergeResolution = { None = 0, UseSource = 1, UseTarget = 2, Manual = 3 }
VALUES.MergeStatus = { None = 0, Loading = 1, Merging = 2 }
VALUES.MeshAttribute = { Vertex = 0, Normal = 1, Color = 2, UV = 3, Face = 4 }
VALUES.MeshPartDetailLevel = { DistanceBased = 0, Level00 = 1, Level01 = 2, Level02 = 3, Level03 = 4, Level04 = 5, Level05 = 6, Level06 = 7, Level07 = 8, Level08 = 9, Level09 = 10 }
VALUES.MeshPartHeadsAndAccessories = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.MeshScaleUnit = { Stud = 0, Meter = 1, CM = 2, MM = 3, Foot = 4, Inch = 5 }
VALUES.MeshType = { Head = 0, Torso = 1, Wedge = 2, Sphere = 3, Cylinder = 4, FileMesh = 5, Brick = 6, Prism = 7, Pyramid = 8, ParallelRamp = 9, RightAngleRamp = 10, CornerWedge = 11 }
VALUES.MessageType = { MessageOutput = 0, MessageInfo = 1, MessageWarning = 2, MessageError = 3 }
VALUES.MetadataFieldType = { UInt8 = 0, UInt16 = 1, UInt32 = 2, Float32 = 3, Int32 = 4, Int64 = 5, UInt64 = 6, Float64 = 7, Buffer = 8, Vector3 = 9, CFrame = 10, ContentId = 11, TagMask32 = 12, Vector2 = 13 }
VALUES.ModelLevelOfDetail = { Automatic = 0, StreamingMesh = 1, Disabled = 2, SLIM = 4 }
VALUES.ModelStreamingBehavior = { Default = 0, Legacy = 1, Improved = 2 }
VALUES.ModelStreamingMode = { Default = 0, Atomic = 1, Persistent = 2, PersistentPerPlayer = 3, Nonatomic = 4 }
VALUES.ModerationResultCategory = { ViolationDetected = 0, Borderline = 1, NoViolationDetected = 2 }
VALUES.ModerationResultLabel = { ChildExploitation = 0, SuicideSelfInjuryAndHarmfulBehavior = 1, ThreatsBullyingAndHarassment = 2, TerrorismAndViolentExtremism = 3, DiscriminationSlursAndHateSpeech = 4, RealWorldSensitiveEvents = 5, ViolentContentAndGore = 6, RomanticAndSexualContent = 7, IllegalAndRegulatedGoodsAndActivities = 8, Profanity = 9, Other = 100 }
VALUES.ModerationStatus = { ReviewedApproved = 1, ReviewedRejected = 2, NotReviewed = 3, NotApplicable = 4, Invalid = 5 }
VALUES.ModifierKey = { Shift = 0, Ctrl = 1, Alt = 2, Meta = 3 }
VALUES.MouseBehavior = { Default = 0, LockCenter = 1, LockCurrentPosition = 2 }
VALUES.MoveState = { Stopped = 0, Coasting = 1, Pushing = 2, Stopping = 3, AirFree = 4 }
VALUES.MuteState = { Unmuted = 0, Muted = 1 }
VALUES.NameOcclusion = { NoOcclusion = 0, EnemyOcclusion = 1, OccludeAll = 2 }
VALUES.NegateOperationHiddenHistory = { None = 0, NegatedUnion = 1, NegatedIntersection = 2 }
VALUES.NetworkOwnership = { Automatic = 0, Manual = 1, OnContact = 2 }
VALUES.NetworkStatus = { Unknown = 0, Connected = 1, Disconnected = 2 }
VALUES.NoiseType = { SimplexGabor = 0 }
VALUES.NormalId = { Right = 0, Top = 1, Back = 2, Left = 3, Bottom = 4, Front = 5 }
VALUES.NotificationButtonType = { Primary = 0, Secondary = 1 }
VALUES.OperationType = { Null = 0, Union = 1, Subtraction = 2, Intersection = 3, Primitive = 4 }
VALUES.OrientationAlignmentMode = { OneAttachment = 0, TwoAttachment = 1 }
VALUES.OrthographicMode = { Vertical = 0, Horizontal = 1, Diagonal = 2, MaxAxis = 3 }
VALUES.OutfitSource = { All = 1, Created = 2, Purchased = 3 }
VALUES.OutfitType = { All = 1, Avatar = 2, DynamicHead = 3, Shoes = 4, Makeup = 5 }
VALUES.OutputLayoutMode = { Horizontal = 0, Vertical = 1 }
VALUES.OverrideMouseIconBehavior = { None = 0, ForceShow = 1, ForceHide = 2 }
VALUES.PackagePermission = { None = 0, NoAccess = 1, Revoked = 2, UseView = 3, Edit = 4, Own = 5 }
VALUES.PageMilestoneType = { Interactive = 0, SurfaceMounted = 1, FunctionallyReady = 2, SurfaceReady = 3 }
VALUES.PageType = { AvatarEditor = 0, Party = 1, ExperienceDetail = 2, AvatarMarketplace = 3 }
VALUES.PartType = { Ball = 0, Block = 1, Cylinder = 2, Wedge = 3, CornerWedge = 4, Capsule = 5 }
VALUES.ParticleEmitter2DEmissionMode = { Point = 0, BoundingBox = 1 }
VALUES.ParticleEmitterShape = { Box = 0, Sphere = 1, Cylinder = 2, Disc = 3 }
VALUES.ParticleEmitterShapeInOut = { Outward = 0, Inward = 1, InAndOut = 2 }
VALUES.ParticleEmitterShapeStyle = { Volume = 0, Surface = 1 }
VALUES.ParticleFlipbookLayout = { None = 0, Grid2x2 = 1, Grid4x4 = 2, Grid8x8 = 3, Custom = 4 }
VALUES.ParticleFlipbookMode = { Loop = 0, OneShot = 1, PingPong = 2, Random = 3 }
VALUES.ParticleFlipbookTextureCompatible = { NotCompatible = 0, Compatible = 1, Unknown = 2 }
VALUES.ParticleOrientation = { FacingCamera = 0, FacingCameraWorldUp = 1, VelocityParallel = 2, VelocityPerpendicular = 3 }
VALUES.PathStatus = { Success = 0, ClosestNoPath = 1, ClosestOutOfRange = 2, FailStartNotEmpty = 3, FailFinishNotEmpty = 4, NoPath = 5 }
VALUES.PathWaypointAction = { Walk = 0, Jump = 1, Custom = 2 }
VALUES.PathfindingUseImprovedSearch = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.PeoplePageLayout = { Card = 0, List = 1 }
VALUES.PerformanceOverlayMode = { Overdraw = 0, Transparent = 1, Decals = 2, Lights = 3 }
VALUES.PermissionLevelShown = { Game = 0, RobloxGame = 1, RobloxScript = 2, Studio = 3, Roblox = 4 }
VALUES.PhysicalConstraintType = { AnimationConstraint = 0, Motor6D = 1 }
VALUES.PhysicsSimulationRate = { Fixed240Hz = 0, Fixed120Hz = 1, Fixed60Hz = 2 }
VALUES.PhysicsSteppingMethod = { Default = 0, Fixed = 1, Adaptive = 2 }
VALUES.PinExperienceStatus = { Success = 0, Failure = 1, AlreadyExists = 2 }
VALUES.PioneerSource = { Roblox = 0, DaveyBazooka = 1, Oof = 2, RobloxPioneerTest = 3 }
VALUES.PlaceContentPreference = { None = 0, All = 1, MentionsAndReplies = 2, Unknown = 3 }
VALUES.PlacePublishType = { None = 0, Publish = 1, Save = 2 }
VALUES.Platform = { Windows = 0, OSX = 1, IOS = 2, Android = 3, XBoxOne = 4, PS4 = 5, PS3 = 6, XBox360 = 7, WiiU = 8, NX = 9, Ouya = 10, AndroidTV = 11, Chromecast = 12, Linux = 13, SteamOS = 14, WebOS = 15, DOS = 16, BeOS = 17, UWP = 18, PS5 = 19, MetaOS = 20, Web = 21, None = 22 }
VALUES.PlaybackState = { Begin = 0, Delayed = 1, Playing = 2, Paused = 3, Completed = 4, Cancelled = 5 }
VALUES.PlayerActions = { CharacterForward = 0, CharacterBackward = 1, CharacterLeft = 2, CharacterRight = 3, CharacterJump = 4 }
VALUES.PlayerCharacterDestroyBehavior = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.PlayerChatType = { All = 0, Team = 1, Whisper = 2 }
VALUES.PlayerDeviceTrustDecision = { Accept = 0, Reject = 1 }
VALUES.PlayerDeviceTrustLevel = { Pending = 0, Unknown = 1, None = 2, Standard = 3, Full = 4 }
VALUES.PlayerExitReason = { Unknown = 0, PlatformKick = 1, CreatorKick = 2 }
VALUES.PlayerPlatformActivationStatus = { Unknown = 0, New = 1, Active = 2, Lapsed = 3, Reactivated = 4 }
VALUES.PlayerPlatformSpenderStatus = { Unknown = 0, Active = 1, OtherPayer = 2 }
VALUES.PluginConnectionTargetType = { Edit = 0, Test = 1 }
VALUES.PoseEasingDirection = { In = 0, Out = 1, InOut = 2 }
VALUES.PoseEasingStyle = { Linear = 0, Constant = 1, Elastic = 2, Cubic = 3, Bounce = 4, CubicV2 = 5 }
VALUES.PositionAlignmentMode = { OneAttachment = 0, TwoAttachment = 1 }
VALUES.PredictionMode = { Automatic = 0, On = 1, Off = 2 }
VALUES.PredictionStatus = { Authoritative = 0, Predicted = 1, None = 2 }
VALUES.PredictiveStreamingMode = { Default = 0, Enabled = 1, Disabled = 2 }
VALUES.PreferredInput = { KeyboardAndMouse = 0, Gamepad = 1, Touch = 2, MicroGamepad = 3 }
VALUES.PreferredTextSize = { Medium = 1, Large = 2, Larger = 3, Largest = 4 }
VALUES.PrefetchDownloadStatus = { NotStarted = 0, InProgress = 1, Completed = 2, Failed = 3 }
VALUES.PrimitiveType = { Null = 0, Ball = 1, Cylinder = 2, Block = 3, Wedge = 4, CornerWedge = 5 }
VALUES.PrivilegeType = { Banned = 0, Visitor = 10, Member = 128, Admin = 240, Owner = 255 }
VALUES.ProductLocationRestriction = { AvatarShop = 0, AllowedGames = 1, AllGames = 2 }
VALUES.ProductPurchaseChannel = { InExperience = 1, ExperienceDetailsPage = 2, AdReward = 3, CommerceProduct = 4 }
VALUES.ProductPurchaseDecision = { NotProcessedYet = 0, PurchaseGranted = 1 }
VALUES.ProjectionType = { Perspective = 0, Orthographic = 1 }
VALUES.PromptCreateAssetResult = { Success = 1, PermissionDenied = 2, Timeout = 3, UploadFailed = 4, NoUserInput = 5, UnknownFailure = 6, UGCValidationFailed = 7, ModeratedName = 8, PurchaseFailure = 9, TokenInvalid = 10 }
VALUES.PromptCreateAvatarResult = { Success = 1, PermissionDenied = 2, Timeout = 3, UploadFailed = 4, NoUserInput = 5, InvalidHumanoidDescription = 6, UGCValidationFailed = 7, ModeratedName = 8, MaxOutfits = 9, PurchaseFailure = 10, UnknownFailure = 11, TokenInvalid = 12 }
VALUES.PromptCreateOutfitResult = { Success = 1, PartialSuccess = 2, CreationFailure = 3, PermissionDenied = 4, Timeout = 5, NoUserInput = 6, UnknownFailure = 7, UGCValidationFailed = 8 }
VALUES.PromptCreatePlatformContentResult = { Success = 1, PermissionDenied = 2, Timeout = 3, UploadFailed = 4, NoUserInput = 5, UnknownFailure = 6, UGCValidationFailed = 7, ModeratedName = 8, PurchaseFailure = 9, TokenInvalid = 10 }
VALUES.PromptExperienceDetailsResult = { PromptClosed = 0, TeleportAttempted = 1 }
VALUES.PromptLinkSharingResult = { Success = 1, PlayerLeft = 2, InvalidLaunchData = 3 }
VALUES.PromptPublishAssetResult = { Success = 1, PermissionDenied = 2, Timeout = 3, UploadFailed = 4, NoUserInput = 5, UnknownFailure = 6 }
VALUES.PropertyStatus = { Ok = 0, Warning = 1, Error = 2 }
VALUES.ProximityPromptExclusivity = { OnePerButton = 0, OneGlobally = 1, AlwaysShow = 2 }
VALUES.ProximityPromptInputType = { Keyboard = 0, Gamepad = 1, Touch = 2 }
VALUES.ProximityPromptStyle = { Default = 0, Custom = 1 }
VALUES.PurchaseOption = { TimedOption = 1, Permanent = 2 }
VALUES.QualityLevel = { Automatic = 0, Level01 = 1, Level02 = 2, Level03 = 3, Level04 = 4, Level05 = 5, Level06 = 6, Level07 = 7, Level08 = 8, Level09 = 9, Level10 = 10, Level11 = 11, Level12 = 12, Level13 = 13, Level14 = 14, Level15 = 15, Level16 = 16, Level17 = 17, Level18 = 18, Level19 = 19, Level20 = 20, Level21 = 21 }
VALUES.QueueDecision = { Commit = 0, Defer = 1 }
VALUES.R15CollisionType = { OuterBox = 0, InnerBox = 1 }
VALUES.RaycastFilterType = { Exclude = 0, Include = 1 }
VALUES.ReadCapturesFromGalleryResult = { Success = 0, NeedPermission = 1 }
VALUES.ReceiptDecision = { NotProcessedYet = 0, Processed = 1 }
VALUES.ReceiptType = { DeveloperProduct = 0, RobuxTransferSender = 1, RobuxTransferReceiver = 2 }
VALUES.RecommendationActionType = { AddReaction = 0, RemoveReaction = 1, Share = 2, Report = 3, Comment = 4, Play = 5, Purchase = 6 }
VALUES.RecommendationDepartureIntent = { Neutral = 0, Positive = 1, Negative = 2 }
VALUES.RecommendationImpressionType = { View = 0, NotViewable = 1 }
VALUES.RecommendationItemContentType = { Static = 0, Dynamic = 1, Interactive = 2 }
VALUES.RecommendationItemVisibility = { Private = 0, Public = 1 }
VALUES.RecommendationPreferenceTargetType = { User = 0, Universe = 1, CustomTag = 2 }
VALUES.RecommendationPreferenceType = { AddFollow = 0, RemoveFollow = 1, AddMute = 2, RemoveMute = 3 }
VALUES.RejectCharacterDeletions = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.RenderFidelity = { Automatic = 0, Precise = 1, Performance = 2 }
VALUES.RenderPriority = { First = 0, Input = 100, Camera = 200, Character = 300, Last = 2000 }
VALUES.RenderingCacheOptimizationMode = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.RenderingTestComparisonMethod = { psnr = 0, diff = 1 }
VALUES.ReplicateInstanceDestroySetting = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.ReplicationMode = { Automatic = 0, Low = 1, Medium = 2, High = 3 }
VALUES.ResamplerMode = { Default = 0, Pixelated = 1 }
VALUES.ReservedHighlightId = { Standard = 0, Active = 131072, Hover = 262144, Selection = 524288, NegatedPart = 1048576 }
VALUES.RestPose = { Default = 0, RotationsReset = 1, Custom = 2 }
VALUES.RestPoseModel = { FromRigInACE = 0, FromRigInFile = 1, FromRigInFileZeroedRotations = 2, FromCustomClip = 3 }
VALUES.ReturnKeyType = { Default = 0, Done = 1, Go = 2, Next = 3, Search = 4, Send = 5 }
VALUES.ReverbType = { NoReverb = 0, GenericReverb = 1, PaddedCell = 2, Room = 3, Bathroom = 4, LivingRoom = 5, StoneRoom = 6, Auditorium = 7, ConcertHall = 8, Cave = 9, Arena = 10, Hangar = 11, CarpettedHallway = 12, Hallway = 13, StoneCorridor = 14, Alley = 15, Forest = 16, City = 17, Mountains = 18, Quarry = 19, Plain = 20, ParkingLot = 21, SewerPipe = 22, UnderWater = 23 }
VALUES.ReviewableContentState = { Pending = 0, Completed = 1, Failed = 2 }
VALUES.RibbonTool = { Select = 0, Scale = 1, Rotate = 2, Move = 3, Transform = 4, ColorPicker = 5, MaterialPicker = 6, Group = 7, Ungroup = 8, None = 9, PivotEditor = 10 }
VALUES.RigLabel = { Invalid = 0, Root = 2, LeftHip = 3, LeftKnee = 4, LeftAnkle = 5, RightHip = 7, RightKnee = 8, RightAnkle = 9, Waist = 11, LeftShoulder = 12, LeftElbow = 13, LeftWrist = 14, RightShoulder = 16, RightElbow = 17, RightWrist = 18, Neck = 20, Spine = 23, Chest = 24, HeadBase = 25, LeftClavicle = 26, RightClavicle = 27, LeftToeBase = 28, RightToeBase = 29, Thumb1 = 30, Thumb2 = 31, Thumb3 = 32, Index1 = 33, Index2 = 34, Index3 = 35, Middle1 = 36, Middle2 = 37, Middle3 = 38, Ring1 = 39, Ring2 = 40, Ring3 = 41, Pinky1 = 42, Pinky2 = 43, Pinky3 = 44 }
VALUES.RigScale = { Default = 0, Rthro = 1, RthroNarrow = 2 }
VALUES.RigType = { R15 = 0, CustomHumanoid = 1, Custom = 2, None = 3 }
VALUES.RobuxTransferEligibility = { Unknown = 0, Eligible = 1, SenderNotEligible = 2, ReceiverNotEligible = 3 }
VALUES.RollOffMode = { Inverse = 0, Linear = 1, LinearSquare = 2, InverseTapered = 3 }
VALUES.RolloutState = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.RotationOrder = { XYZ = 0, XZY = 1, YZX = 2, YXZ = 3, ZXY = 4, ZYX = 5 }
VALUES.RotationType = { MovementRelative = 0, CameraRelative = 1 }
VALUES.RsvpStatus = { None = 0, Going = 1, NotGoing = 2 }
VALUES.RtlTextSupport = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.RunContext = { Legacy = 0, Server = 1, Client = 2, Plugin = 3 }
VALUES.RunState = { Stopped = 0, Running = 1, Paused = 2 }
VALUES.RuntimeUndoBehavior = { Aggregate = 0, Snapshot = 1, Hybrid = 2 }
VALUES.SafeAreaCompatibility = { None = 0, FullscreenExtension = 1 }
VALUES.SalesTypeFilter = { All = 1, Collectibles = 2, Premium = 3, TimedOptions = 4 }
VALUES.SandboxedInstanceMode = { Default = 0, Experimental = 1 }
VALUES.SaveAvatarThumbnailCustomizationFailure = { BadThumbnailType = 1, BadYRotDeg = 2, BadFieldOfViewDeg = 3, BadDistanceScale = 4, Other = 5, Throttled = 6 }
VALUES.SaveFilter = { SaveWorld = 0, SaveGame = 1, SaveAll = 2 }
VALUES.SavedQualitySetting = { Automatic = 0, QualityLevel1 = 1, QualityLevel2 = 2, QualityLevel3 = 3, QualityLevel4 = 4, QualityLevel5 = 5, QualityLevel6 = 6, QualityLevel7 = 7, QualityLevel8 = 8, QualityLevel9 = 9, QualityLevel10 = 10 }
VALUES.ScaleType = { Stretch = 0, Slice = 1, Tile = 2, Fit = 3, Crop = 4 }
VALUES.ScopeCheckResult = { ConsentAccepted = 0, InvalidScopes = 1, Timeout = 2, NoUserInput = 3, BackendError = 4, UnexpectedError = 5, InvalidArgument = 6, ConsentDenied = 7 }
VALUES.ScreenInsets = { None = 0, DeviceSafeInsets = 1, CoreUISafeInsets = 2, TopbarSafeInsets = 3 }
VALUES.ScreenOrientation = { LandscapeLeft = 0, LandscapeRight = 1, LandscapeSensor = 2, Portrait = 3, Sensor = 4 }
VALUES.ScreenshotCaptureResult = { Success = 0, OtherError = 1, NoDeviceSupport = 2, NoSpaceOnDevice = 3 }
VALUES.ScriptScannerUpdateType = { Init = 0, Added = 1, Removed = 2 }
VALUES.ScriptStoppedReason = { Breakpoint = 0, Exception = 1, Pause = 2, Step = 3, Entry = 4 }
VALUES.ScriptVariableScope = { Local = 0, Upvalue = 1, Global = 2 }
VALUES.ScrollBarInset = { None = 0, ScrollBar = 1, Always = 2 }
VALUES.ScrollState = { Idle = 0, Scrolling = 1 }
VALUES.ScrollingDirection = { X = 1, Y = 2, XY = 4 }
VALUES.SecurityCapability = { RunClientScript = 0, RunServerScript = 1, AccessOutsideWrite = 2, AssetRequire = 3, LoadString = 4, ScriptGlobals = 5, CreateInstances = 6, Basic = 7, Audio = 8, DataStore = 9, Network = 10, Physics = 11, UI = 12, CSG = 13, Chat = 14, Animation = 15, Avatar = 16, Input = 17, Environment = 18, RemoteEvent = 19, LegacySound = 20, Players = 21, CapabilityControl = 22, Plugin = 23, LocalUser = 24, WritePlayer = 25, RobloxScript = 26, RobloxEngine = 27, Unassigned = 28, InternalTest = 29, PluginOrOpenCloud = 30, Assistant = 31, RemoteCommand = 32, AssetRead = 33, AssetManagement = 34, DynamicGeneration = 35, PlatformAvatarEditing = 36, AssetCreateUpdate = 37, Capture = 38, SensitiveInput = 39, Monetization = 40, LoadOwnedAsset = 41, Social = 42, ServerCommunication = 43, Logging = 44, PromptExternalPurchase = 45, Groups = 46, Teleport = 47, Consequences = 48, Material = 49, AvatarBehavior = 50, AvatarAppearance = 51, LoadUnownedAsset = 52 }
VALUES.SelectionBehavior = { Escape = 0, Stop = 1 }
VALUES.SelectionRenderMode = { Outlines = 0, BoundingBoxes = 1, Both = 2 }
VALUES.SelfViewPosition = { LastPosition = 0, TopLeft = 1, TopRight = 2, BottomLeft = 3, BottomRight = 4 }
VALUES.SensorMode = { Floor = 0, Ladder = 1, ClassicFloor = 2, ClassicLadder = 3 }
VALUES.SensorUpdateType = { OnRead = 0, Manual = 1 }
VALUES.SerializationFormat = { Binary = 0, Json = 1, Luau = 2 }
VALUES.ServerLiveEditingMode = { Uninitialized = 0, Enabled = 1, Disabled = 2 }
VALUES.ServiceVisibility = { Always = 0, Off = 1, WithChildren = 2 }
VALUES.Severity = { Error = 1, Warning = 2, Information = 3, Hint = 4 }
VALUES.ShowAdResult = { ShowCompleted = 1, AdNotReady = 2, AdAlreadyShowing = 3, InternalError = 4, ShowInterrupted = 5, InsufficientMemory = 6 }
VALUES.SignalBehavior = { Default = 0, Immediate = 1, Deferred = 2, AncestryDeferred = 3 }
VALUES.SimulationMode = { Default = 0, Enabled = 1, Disabled = 2 }
VALUES.SizeConstraint = { RelativeXY = 0, RelativeXX = 1, RelativeYY = 2 }
VALUES.SlimTintMode = { None = 0, LevelOfDetail = 1, Meshes = 2, MeshResourcePtr = 3, ContentId = 4, DataModelState = 5, TranscoderStatus = 6 }
VALUES.SlimTranscoderStatus = { Unknown = 0, Transcoding = 1, Succeeded = 2, Failed = 3 }
VALUES.SlimViewContext = { Player = 0, Editor = 1, ImGui = 2 }
VALUES.SolverConvergenceMetricType = { IterationBased = 0, AlgorithmAgnostic = 1 }
VALUES.SolverConvergenceVisualizationMode = { Disabled = 0, PerIsland = 1, PerEdge = 2 }
VALUES.SortDirection = { Ascending = 0, Descending = 1 }
VALUES.SortOrder = { Name = 0, Custom = 1, LayoutOrder = 2 }
VALUES.SpecialKey = { Insert = 0, Home = 1, End = 2, PageUp = 3, PageDown = 4, ChatHotkey = 5 }
VALUES.StartCorner = { TopLeft = 0, TopRight = 1, BottomLeft = 2, BottomRight = 3 }
VALUES.StateObjectFieldType = { Boolean = 0, CFrame = 1, Color3 = 2, Float = 3, Instance = 4, Random = 5, Vector2 = 6, Vector3 = 7, INVALID = 8 }
VALUES.StateReferenceFrame = { CurrentState = 0, PreviousState = 1, LastObservedState = 2 }
VALUES.Status = { Poison = 0, Confusion = 1 }
VALUES.StepFrequency = { Hz60 = 0, Hz30 = 1, Hz15 = 2, Hz10 = 3, Hz5 = 4, Hz1 = 5 }
VALUES.StreamOutBehavior = { Default = 0, LowMemory = 1, Opportunistic = 2 }
VALUES.StreamingIntegrityMode = { Default = 0, Disabled = 1, MinimumRadiusPause = 2, PauseOutsideLoadedArea = 3 }
VALUES.StreamingPauseMode = { Default = 0, Disabled = 1, ClientPhysicsPause = 2 }
VALUES.StrokeSizingMode = { FixedSize = 0, ScaledSize = 1 }
VALUES.StudioAction = { Undo = 0, Redo = 1, SelectAll = 2, DeleteSelected = 3, DuplicateSelection = 4, ClearSelection = 5, ZoomExtents = 6, Copy = 61, Cut = 62, Paste = 63 }
VALUES.StudioCaptureBufferStatus = { NotStarted = 0, Pending = 1, Ready = 2, Error = 3 }
VALUES.StudioCaptureScreenshotFormat = { RGBA8 = 0, PNG = 1 }
VALUES.StudioCloseMode = { None = 0, CloseStudio = 1, CloseDoc = 2, LogOut = 3 }
VALUES.StudioDataModelType = { Edit = 0, PlayClient = 1, PlayServer = 2, Standalone = 3, None = 4 }
VALUES.StudioPlaceUpdateFailureReason = { Other = 0, TeamCreateConflict = 1 }
VALUES.StudioScriptEditorColorCategories = { Default = 0, Operator = 1, Number = 2, String = 3, Comment = 4, Keyword = 5, Builtin = 6, Method = 7, Property = 8, Nil = 9, Bool = 10, Function = 11, Local = 12, Self = 13, LuauKeyword = 14, FunctionName = 15, TODO = 16, Background = 17, SelectionText = 18, SelectionBackground = 19, FindSelectionBackground = 20, MatchingWordBackground = 21, Warning = 22, Error = 23, Info = 24, Hint = 25, Whitespace = 26, ActiveLine = 27, DebuggerCurrentLine = 28, DebuggerErrorLine = 29, Ruler = 30, Bracket = 31, Type = 32, MenuPrimaryText = 33, MenuSecondaryText = 34, MenuSelectedText = 35, MenuBackground = 36, MenuSelectedBackground = 37, MenuScrollbarBackground = 38, MenuScrollbarHandle = 39, MenuBorder = 40, DocViewCodeBackground = 41, AICOOverlayText = 42, AICOOverlayButtonBackground = 43, AICOOverlayButtonBackgroundHover = 44, AICOOverlayButtonBackgroundPressed = 45, IndentationRuler = 46, ReviewableChangeAddedText = 47, ReviewableChangeRemovedText = 48 }
VALUES.StudioScriptEditorColorPresets = { RobloxDefault = 0, Extra1 = 1, Extra2 = 2, Custom = 3 }
VALUES.StudioStyleGuideColor = { MainBackground = 0, Titlebar = 1, Dropdown = 2, Tooltip = 3, Notification = 4, ScrollBar = 5, ScrollBarBackground = 6, TabBar = 7, Tab = 8, FilterButtonDefault = 9, FilterButtonHover = 10, FilterButtonChecked = 11, FilterButtonAccent = 12, FilterButtonBorder = 13, FilterButtonBorderAlt = 14, RibbonTab = 15, RibbonTabTopBar = 16, Button = 17, MainButton = 18, RibbonButton = 19, ViewPortBackground = 20, InputFieldBackground = 21, Item = 22, TableItem = 23, CategoryItem = 24, GameSettingsTableItem = 25, GameSettingsTooltip = 26, EmulatorBar = 27, EmulatorDropDown = 28, ColorPickerFrame = 29, CurrentMarker = 30, Border = 31, DropShadow = 32, Shadow = 33, Light = 34, Dark = 35, Mid = 36, MainText = 37, SubText = 38, TitlebarText = 39, BrightText = 40, DimmedText = 41, LinkText = 42, WarningText = 43, ErrorText = 44, InfoText = 45, SensitiveText = 46, ScriptSideWidget = 47, ScriptBackground = 48, ScriptText = 49, ScriptSelectionText = 50, ScriptSelectionBackground = 51, ScriptFindSelectionBackground = 52, ScriptMatchingWordSelectionBackground = 53, ScriptOperator = 54, ScriptNumber = 55, ScriptString = 56, ScriptComment = 57, ScriptKeyword = 58, ScriptBuiltInFunction = 59, ScriptWarning = 60, ScriptError = 61, ScriptInformation = 62, ScriptHint = 63, ScriptWhitespace = 64, ScriptRuler = 65, DocViewCodeBackground = 66, DebuggerCurrentLine = 67, DebuggerErrorLine = 68, DiffFilePathText = 69, DiffTextHunkInfo = 70, DiffTextNoChange = 71, DiffTextAddition = 72, DiffTextDeletion = 73, DiffTextSeparatorBackground = 74, DiffTextNoChangeBackground = 75, DiffTextAdditionBackground = 76, DiffTextDeletionBackground = 77, DiffLineNum = 78, DiffLineNumSeparatorBackground = 79, DiffLineNumNoChangeBackground = 80, DiffLineNumAdditionBackground = 81, DiffLineNumDeletionBackground = 82, DiffFilePathBackground = 83, DiffFilePathBorder = 84, ChatIncomingBgColor = 85, ChatIncomingTextColor = 86, ChatOutgoingBgColor = 87, ChatOutgoingTextColor = 88, ChatModeratedMessageColor = 89, Separator = 90, ButtonBorder = 91, ButtonText = 92, InputFieldBorder = 93, CheckedFieldBackground = 94, CheckedFieldBorder = 95, CheckedFieldIndicator = 96, HeaderSection = 97, Midlight = 98, StatusBar = 99, DialogButton = 100, DialogButtonText = 101, DialogButtonBorder = 102, DialogMainButton = 103, DialogMainButtonText = 104, InfoBarWarningBackground = 105, InfoBarWarningText = 106, ScriptEditorCurrentLine = 107, ScriptMethod = 108, ScriptProperty = 109, ScriptNil = 110, ScriptBool = 111, ScriptFunction = 112, ScriptLocal = 113, ScriptSelf = 114, ScriptLuauKeyword = 115, ScriptFunctionName = 116, ScriptTodo = 117, ScriptBracket = 118, AttributeCog = 119, AICOOverlayText = 128, AICOOverlayButtonBackground = 129, AICOOverlayButtonBackgroundHover = 130, AICOOverlayButtonBackgroundPressed = 131, OnboardingCover = 132, OnboardingHighlight = 133, OnboardingShadow = 134, BreakpointMarker = 136, DiffLineNumHover = 137, DiffLineNumSeparatorBackgroundHover = 138 }
VALUES.StudioStyleGuideModifier = { Default = 0, Selected = 1, Pressed = 2, Disabled = 3, Hover = 4 }
VALUES.Style = { AlternatingSupports = 0, BridgeStyleSupports = 1, NoSupports = 2 }
VALUES.SubscriptionExpirationReason = { ProductInactive = 0, ProductDeleted = 1, SubscriberCancelled = 2, SubscriberRefunded = 3, Lapsed = 4 }
VALUES.SubscriptionPaymentStatus = { Paid = 0, Refunded = 1 }
VALUES.SubscriptionPeriod = { Month = 0 }
VALUES.SubscriptionState = { NeverSubscribed = 0, SubscribedWillRenew = 1, SubscribedWillNotRenew = 2, SubscribedRenewalPaymentPending = 3, Expired = 4 }
VALUES.SurfaceConstraint = { None = 0, Hinge = 1, SteppingMotor = 2, Motor = 3 }
VALUES.SurfaceGuiShape = { Flat = 0, CurvedHorizontally = 1 }
VALUES.SurfaceGuiSizingMode = { FixedSize = 0, PixelsPerStud = 1 }
VALUES.SurfaceType = { Smooth = 0, Glue = 1, Weld = 2, Studs = 3, Inlet = 4, Universal = 5, Hinge = 6, Motor = 7, SteppingMotor = 8, SmoothNoOutlines = 10 }
VALUES.SwipeDirection = { Right = 0, Left = 1, Up = 2, Down = 3, None = 4 }
VALUES.SystemThemeValue = { error = 0, light = 1, dark = 2, systemLight = 3, systemDark = 4 }
VALUES.TableMajorAxis = { RowMajor = 0, ColumnMajor = 1 }
VALUES.TeamCreateErrorState = { PlaceSizeTooLarge = 0, PlaceSizeApproachingLimit = 1, PlaceUploadFailing = 2, NoError = 3 }
VALUES.Technology = { Legacy = 0, Voxel = 1, Compatibility = 2, ShadowMap = 3, Future = 4, Unified = 5 }
VALUES.TelemetryBackend = { UNSPECIFIED = 0, EventIngest = 1, Points = 2, Teletune = 3, EphemeralCounter = 4, EphemeralStat = 5, Counter = 6, Stat = 7 }
VALUES.TelemetryStandardizedField = { AddDatacenterId = 0, AddPlaceId = 1, AddUniverseId = 2, AddPlaceInstanceId = 3, AddPlaySessionId = 4, AddCurrentContextName = 5, AddOsInfo = 6, AddArchitectureInfo = 7, AddCpuInfo = 8, AddMemoryInfo = 9, AddSessionInfo = 10 }
VALUES.TeleportMethod = { TeleportToSpawnByName = 0, TeleportToPlaceInstance = 1, TeleportToPrivateServer = 2, TeleportPartyAsync = 3, TeleportToVIPServer = 4, TeleportToInstanceBack = 5, TeleportUnknown = 6, Teleport = 7, TeleportSwitchServer = 8 }
VALUES.TeleportResult = { Success = 0, Failure = 1, GameNotFound = 2, GameEnded = 3, GameFull = 4, Unauthorized = 5, Flooded = 6, IsTeleporting = 7 }
VALUES.TeleportState = { RequestedFromServer = 0, Started = 1, WaitingForServer = 2, Failed = 3, InProgress = 4 }
VALUES.TeleportType = { ToPlace = 0, ToInstance = 1, ToReservedServer = 2, ToVIPServer = 3, ToInstanceBack = 4 }
VALUES.TerrainAcquisitionMethod = { None = 0, Legacy = 1, Template = 2, Generate = 3, Import = 4, Convert = 5, EditAddTool = 6, EditSeaLevelTool = 7, EditReplaceTool = 8, RegionFillTool = 9, RegionPasteTool = 10, Other = 11 }
VALUES.TerrainFace = { Top = 0, Side = 1, Bottom = 2 }
VALUES.TerrainLiquidMergeOperation = { None = 0, Source = 1, Union = 2, Difference = 3, Intersect = 4 }
VALUES.TerrainSolidMergeOperation = { None = 0, Paint = 1, Source = 2, Union = 3, Dig = 4, Difference = 5, Intersect = 6, Cut = 7, Place = 8 }
VALUES.TestCaseStatus = { Pass = 0, Fail = 1, TimedOut = 2, Skipped = 3 }
VALUES.TestRunStatus = { Pass = 0, Fail = 1, NoTests = 2, Skipped = 3 }
VALUES.TextChannelDisplayMode = { AllTextChannels = 0, DefaultTextChannels = 1 }
VALUES.TextChatMessageStatus = { Unknown = 1, Success = 2, Sending = 3, TextFilterFailed = 4, Floodchecked = 5, InvalidPrivacySettings = 6, InvalidTextChannelPermissions = 7, MessageTooLong = 8, ModerationTimeout = 9 }
VALUES.TextDirection = { Auto = 0, LeftToRight = 1, RightToLeft = 2 }
VALUES.TextFilterContext = { PublicChat = 1, PrivateChat = 2 }
VALUES.TextInputType = { Default = 0, NoSuggestions = 1, Number = 2, Email = 3, Phone = 4, Password = 5, PasswordShown = 6, Username = 7, OneTimePassword = 8, NewPassword = 9, NewPasswordShown = 10 }
VALUES.TextTruncate = { None = 0, AtEnd = 1, SplitWord = 2 }
VALUES.TextXAlignment = { Left = 0, Right = 1, Center = 2 }
VALUES.TextYAlignment = { Top = 0, Center = 1, Bottom = 2 }
VALUES.TextureMode = { Stretch = 0, Wrap = 1, Static = 2 }
VALUES.TextureQueryType = { NonHumanoid = 0, NonHumanoidOrphaned = 1, Humanoid = 2, HumanoidOrphaned = 3 }
VALUES.ThreadPoolConfig = { Auto = 0, Threads1 = 1, Threads2 = 2, Threads3 = 3, Threads4 = 4, Threads8 = 8, Threads16 = 16, PerCore1 = 101, PerCore2 = 102, PerCore3 = 103, PerCore4 = 104 }
VALUES.ThrottlingPriority = { Default = 0, ElevatedOnServer = 1, Extreme = 2 }
VALUES.ThumbnailSize = { Size48x48 = 0, Size180x180 = 1, Size420x420 = 2, Size60x60 = 3, Size100x100 = 4, Size150x150 = 5, Size352x352 = 6 }
VALUES.ThumbnailType = { HeadShot = 0, AvatarBust = 1, AvatarThumbnail = 2 }
VALUES.TickCountSampleMethod = { Fast = 0, Benchmark = 1, Precise = 2 }
VALUES.TitleBarControlsPosition = { Unknown = 0, Left = 1, Right = 2 }
VALUES.TitleBarMode = { Native = 0, Custom = 1 }
VALUES.TonemapperPreset = { Default = 0, Retro = 1 }
VALUES.TopBottom = { Top = 0, Center = 1, Bottom = 2 }
VALUES.TouchCameraMovementMode = { Default = 0, Classic = 1, Follow = 2, Orbital = 3 }
VALUES.TouchMovementMode = { Default = 0, Thumbstick = 1, DPad = 2, Thumbpad = 3, ClickToMove = 4, DynamicThumbstick = 5 }
VALUES.TrackerError = { Ok = 0, NoService = 1, InitFailed = 2, NoVideo = 3, VideoError = 4, VideoNoPermission = 5, VideoUnsupported = 6, NoAudio = 7, AudioError = 8, AudioNoPermission = 9, UnsupportedDevice = 10 }
VALUES.TrackerExtrapolationFlagMode = { ForceDisabled = 0, ExtrapolateFacsAndPose = 1, ExtrapolateFacsOnly = 2, Auto = 3 }
VALUES.TrackerFaceTrackingStatus = { FaceTrackingSuccess = 0, FaceTrackingNoFaceFound = 1, FaceTrackingUnknown = 2, FaceTrackingLost = 3, FaceTrackingHasTrackingError = 4, FaceTrackingIsOccluded = 5, FaceTrackingUninitialized = 6 }
VALUES.TrackerLodFlagMode = { ForceFalse = 0, ForceTrue = 1, Auto = 2 }
VALUES.TrackerLodValueMode = { Force0 = 0, Force1 = 1, Auto = 2 }
VALUES.TrackerMode = { None = 0, Audio = 1, Video = 2, AudioVideo = 3 }
VALUES.TrackerPromptEvent = { LODCameraRecommendDisable = 0 }
VALUES.TrackerType = { None = 0, Face = 1, UpperBody = 2 }
VALUES.TriStateBoolean = { Unknown = 0, True = 1, False = 2 }
VALUES.TweenStatus = { Canceled = 0, Completed = 1 }
VALUES.UIBlurStrength = { Light = 0, Medium = 1, Heavy = 2 }
VALUES.UICaptureMode = { All = 0, None = 1 }
VALUES.UIDragDetectorBoundingBehavior = { Automatic = 0, EntireObject = 1, HitPoint = 2 }
VALUES.UIDragDetectorDragRelativity = { Absolute = 0, Relative = 1 }
VALUES.UIDragDetectorDragSpace = { Parent = 0, LayerCollector = 1, Reference = 2 }
VALUES.UIDragDetectorDragStyle = { TranslatePlane = 0, TranslateLine = 1, Rotate = 2, Scriptable = 3 }
VALUES.UIDragDetectorResponseStyle = { Offset = 0, Scale = 1, CustomOffset = 2, CustomScale = 3 }
VALUES.UIDragSpeedAxisMapping = { XY = 0, XX = 1, YY = 2 }
VALUES.UIFlexAlignment = { None = 0, Fill = 1, SpaceAround = 2, SpaceBetween = 3, SpaceEvenly = 4 }
VALUES.UIFlexMode = { None = 0, Grow = 1, Shrink = 2, Fill = 3, Custom = 4 }
VALUES.UITheme = { Light = 0, Dark = 1 }
VALUES.UiMessageType = { UiMessageError = 0, UiMessageInfo = 1 }
VALUES.UpdateState = { UpdateNotAvailable = 0, UpdateAvailable = 1, UpdateInProgress = 2, UpdateReady = 3, UpdateFailed = 4 }
VALUES.UploadCaptureResult = { Success = 0, NeedPermission = 1, CaptureModerated = 2, CaptureNotInGallery = 3, IneligibleCapture = 4, UploadQuotaReached = 5, UploadPending = 6, UploadFailed = 7 }
VALUES.UsageContext = { Default = 0, Preview = 1 }
VALUES.UserAcquisitionSource = { Unknown = 0, PendingAttribution = 1, HomeRecommendation = 2, ContinueToPlay = 3, Curation = 4, Friends = 5, Search = 6, Teleport = 7, Ads = 8, HomeOther = 9, Other = 10 }
VALUES.UserCFrame = { Head = 0, LeftHand = 1, RightHand = 2, Floor = 3 }
VALUES.UserIdMode = { Invalid = 0, Global = 1, Domain = 2 }
VALUES.UserInputState = { Begin = 0, Change = 1, End = 2, Cancel = 3, None = 4 }
VALUES.UserInputType = { MouseButton1 = 0, MouseButton2 = 1, MouseButton3 = 2, MouseWheel = 3, MouseMovement = 4, Touch = 7, Keyboard = 8, Focus = 9, Accelerometer = 10, Gyro = 11, Gamepad1 = 12, Gamepad2 = 13, Gamepad3 = 14, Gamepad4 = 15, Gamepad5 = 16, Gamepad6 = 17, Gamepad7 = 18, Gamepad8 = 19, TextInput = 20, InputMethod = 21, None = 22 }
VALUES.UserNewReturningStatus = { Unknown = 0, New = 1, Returning = 2 }
VALUES.UserReturnStatus = { Unknown = 0, New = 1, Returning = 2 }
VALUES.VRComfortSetting = { Comfort = 0, Normal = 1, Expert = 2, Custom = 3 }
VALUES.VRControllerModelMode = { Disabled = 0, Transparent = 1 }
VALUES.VRDeviceType = { Unknown = 0, OculusRift = 1, HTCVive = 2, ValveIndex = 3, OculusQuest = 4 }
VALUES.VRLaserPointerMode = { Disabled = 0, Pointer = 1, DualPointer = 2 }
VALUES.VRPresentationMode = { Stereo = 0, Flat = 1 }
VALUES.VRSafetyBubbleMode = { NoOne = 0, OnlyFriends = 1, Anyone = 2 }
VALUES.VRScaling = { World = 0, Off = 1 }
VALUES.VRSessionState = { Undefined = 0, Idle = 1, Visible = 2, Focused = 3, Stopping = 4 }
VALUES.VRTouchpad = { Left = 0, Right = 1 }
VALUES.VRTouchpadMode = { Touch = 0, VirtualThumbstick = 1, ABXY = 2 }
VALUES.VelocityConstraintMode = { Line = 0, Plane = 1, Vector = 2 }
VALUES.VerifiedLevel = { Low = 0, High = 1 }
VALUES.VerticalAlignment = { Center = 0, Top = 1, Bottom = 2 }
VALUES.VerticalScrollBarPosition = { Right = 0, Left = 1 }
VALUES.VibrationMotor = { Large = 0, Small = 1, LeftTrigger = 2, RightTrigger = 3, LeftHand = 4, RightHand = 5 }
VALUES.VideoCaptureResult = { Success = 0, OtherError = 1, ScreenSizeChanged = 2, TimeLimitReached = 3 }
VALUES.VideoCaptureStartedResult = { Success = 0, OtherError = 1, CapturingAlready = 2, NoDeviceSupport = 3, NoSpaceOnDevice = 4 }
VALUES.VideoDeviceCaptureQuality = { Default = 0, Low = 1, Medium = 2, High = 3 }
VALUES.VideoError = { Ok = 0, Eof = 1, EAgain = 2, BadParameter = 3, AllocFailed = 4, CodecInitFailed = 5, CodecCloseFailed = 6, DecodeFailed = 7, ParsingFailed = 8, Unsupported = 9, Generic = 10, DownloadFailed = 11, StreamNotFound = 12, EncodeFailed = 13, CreateFailed = 14, NoPermission = 15, NoService = 16, ReleaseFailed = 17, Unknown = 18 }
VALUES.VideoSampleSize = { Small = 0, Medium = 1, Large = 2, Full = 3 }
VALUES.ViewMode = { None = 0, GeometryComplexity = 1, Transparent = 2, Decal = 3 }
VALUES.VirtualCursorMode = { Default = 0, Disabled = 1, Enabled = 2 }
VALUES.VirtualInputMode = { None = 0, Recording = 1, Playing = 2 }
VALUES.VoiceChatDistanceAttenuationType = { Inverse = 0, Legacy = 1 }
VALUES.VoiceChatState = { Idle = 0, Joining = 1, JoiningRetry = 2, Joined = 3, Leaving = 4, Ended = 5, Failed = 6 }
VALUES.VoiceClientLeaveReasons = { Unknown = 0, ClientNetworkDisconnected = 1, PlayerLeft = 2, ClientShutdown = 3, PublishFailed = 4, RejoinReceived = 5, VoiceReboot = 6, ImguiDebugLeave = 7, LuaInitiated = 8 }
VALUES.VoiceControlPath = { Publish = 0, Subscribe = 1, Join = 2 }
VALUES.VoiceRccReconnectReason = { Unknown = 0, Migration = 1, CloseRoom = 2, FAEUpdate = 3, BlockListChanged = 4 }
VALUES.VolumetricAudio = { Disabled = 0, Automatic = 1, Enabled = 2 }
VALUES.WaterDirection = { NegX = 0, X = 1, NegY = 2, Y = 3, NegZ = 4, Z = 5 }
VALUES.WaterForce = { None = 0, Small = 1, Medium = 2, Strong = 3, Max = 4 }
VALUES.WebSocketState = { Connecting = 0, Open = 1, Closing = 2, Closed = 3 }
VALUES.WebStreamClientState = { Connecting = 0, Open = 1, Error = 2, Closed = 3 }
VALUES.WebStreamClientType = { SSE = 0, RawStream = 1, WebSocket = 2 }
VALUES.WeldConstraintPreserve = { All = 0, None = 1, Touching = 2 }
VALUES.WhenUserFirstPlayed = { Unknown = 0, Days0To30 = 1, Days31To90 = 2, Days91To180 = 3, Days181To365 = 4, Days366Plus = 5 }
VALUES.WhisperChatPrivacyMode = { AllUsers = 0, NoOne = 1 }
VALUES.WindSoundProfile = { Turbulence = 0, Whistle = 1, Foliage = 2 }
VALUES.WindowState = { Normal = 0, Minimized = 1, Maximized = 2 }
VALUES.WrapLayerAutoSkin = { Disabled = 0, EnabledPreserve = 1, EnabledOverride = 2 }
VALUES.WrapLayerDebugMode = { None = 0, BoundCage = 1, LayerCage = 2, BoundCageAndLinks = 3, Reference = 4, Rbf = 5, OuterCage = 6, ReferenceMeshAfterMorph = 7, HSROuterDetail = 8, HSROuter = 9, HSRInner = 10, HSRInnerReverse = 11, LayerCageFittedToBase = 12, LayerCageFittedToPrev = 13, PreWrapDeformerOuterCage = 14, SkinningTransfer = 15 }
VALUES.WrapTargetDebugMode = { None = 0, TargetCageOriginal = 1, TargetCageCompressed = 2, TargetCageInterface = 3, TargetLayerCageOriginal = 4, TargetLayerCageCompressed = 5, TargetLayerInterface = 6, Rbf = 7, OuterCageDetail = 8, PreWrapDeformerCage = 9 }
VALUES.ZIndexBehavior = { Global = 0, Sibling = 1 }

local ALIASES: { [string]: { [string]: string } } = {
	RaycastFilterType = { Whitelist = "Include", Blacklist = "Exclude" },
	Font = { GothamSemibold = "GothamMedium" },
	KeyCode = { Unknown = "None" },
	DomainType = { EXPERIENCE = "Experience", OAUTH = "OAuth" },
}

return {
	VALUES = VALUES,
	ALIASES = ALIASES,
}
