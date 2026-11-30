--!strict
-- defaults.luau: Roblox Instance class hierarchy and default properties.

local defaults = {}

local SUPERCLASS: { [string]: string } = {
	-- Base / Core
	ServiceProvider = "Instance",
	DataModel = "ServiceProvider",
	PVInstance = "Instance",
	Model = "PVInstance",
	Workspace = "Model",
	Folder = "Instance",
	Configuration = "Instance",
	Camera = "Instance",

	-- Parts
	BasePart = "PVInstance",
	FormFactorPart = "BasePart",
	Part = "FormFactorPart",
	MeshPart = "BasePart",
	WedgePart = "BasePart",
	CornerWedgePart = "BasePart",
	TrussPart = "BasePart",
	Seat = "Part",
	VehicleSeat = "BasePart",
	SpawnLocation = "Part",

	-- Character / Animation / Audio
	Humanoid = "Instance",
	Animator = "Instance",
	Animation = "Instance",
	Sound = "Instance",
	Tool = "Model",
	Backpack = "Instance",
	Accessory = "Instance",
	Hat = "Accessory",
	Shirt = "Instance",
	Pants = "Instance",
	BodyColors = "Instance",
	Player = "Instance",
	PlayerGui = "Instance",
	PlayerScripts = "Instance",
	Team = "Instance",

	-- Scripts & Values & Remotes
	LuaSourceContainer = "Instance",
	BaseScript = "LuaSourceContainer",
	Script = "BaseScript",
	LocalScript = "BaseScript",
	ModuleScript = "LuaSourceContainer",

	ValueBase = "Instance",
	NumberValue = "ValueBase",
	IntValue = "ValueBase",
	StringValue = "ValueBase",
	BoolValue = "ValueBase",
	ObjectValue = "ValueBase",
	Color3Value = "ValueBase",
	Vector3Value = "ValueBase",
	CFrameValue = "ValueBase",

	RemoteEvent = "Instance",
	UnreliableRemoteEvent = "Instance",
	RemoteFunction = "Instance",
	BindableEvent = "Instance",
	BindableFunction = "Instance",

	-- GUI
	GuiBase = "Instance",
	GuiBase2d = "GuiBase",
	LayerCollector = "GuiBase2d",
	ScreenGui = "LayerCollector",
	BillboardGui = "LayerCollector",
	SurfaceGui = "LayerCollector",
	GuiObject = "GuiBase2d",
	Frame = "GuiObject",
	ScrollingFrame = "GuiObject",
	TextLabel = "GuiObject",
	TextButton = "GuiObject",
	TextBox = "GuiObject",
	ImageLabel = "GuiObject",
	ImageButton = "GuiObject",
	ViewportFrame = "GuiObject",

	UIBase = "Instance",
	UIComponent = "UIBase",
	UIConstraint = "UIComponent",
	UILayout = "UIComponent",
	UIListLayout = "UILayout",
	UIGridLayout = "UILayout",
	UIPageLayout = "UILayout",
	UICorner = "UIComponent",
	UIStroke = "UIComponent",
	UIPadding = "UIComponent",
	UIScale = "UIComponent",
	UIAspectRatioConstraint = "UIConstraint",
	UIGradient = "UIComponent",

	-- Lighting & Effects
	Light = "Instance",
	PointLight = "Light",
	SpotLight = "Light",
	SurfaceLight = "Light",
	ParticleEmitter = "Instance",
	Beam = "Instance",
	Trail = "Instance",
	Highlight = "Instance",
	Sky = "Instance",
	Atmosphere = "Instance",
	PostEffect = "Instance",
	BlurEffect = "PostEffect",
	BloomEffect = "PostEffect",
	ColorCorrectionEffect = "PostEffect",
	SunRaysEffect = "PostEffect",

	-- Constraints / Attachments / Meshes / Interaction
	Attachment = "Instance",
	JointInstance = "Instance",
	Weld = "JointInstance",
	Snap = "JointInstance",
	Motor6D = "JointInstance",
	WeldConstraint = "Instance",
	Constraint = "Instance",
	HingeConstraint = "Constraint",
	AlignPosition = "Constraint",
	AlignOrientation = "Constraint",
	LinearVelocity = "Constraint",
	RopeConstraint = "Constraint",
	SpringConstraint = "Constraint",
	RodConstraint = "Constraint",
	ClickDetector = "Instance",
	ProximityPrompt = "Instance",
	FaceInstance = "Instance",
	Decal = "FaceInstance",
	Texture = "FaceInstance",
	DataModelMesh = "Instance",
	SpecialMesh = "DataModelMesh",
	BlockMesh = "DataModelMesh",
	CylinderMesh = "DataModelMesh",

	-- Services
	Players = "Instance",
	Lighting = "Instance",
	RunService = "Instance",
	ReplicatedStorage = "Instance",
	ReplicatedFirst = "Instance",
	StarterGui = "Instance",
	StarterPack = "Instance",
	StarterPlayer = "Instance",
	ServerScriptService = "Instance",
	ServerStorage = "Instance",
	SoundService = "Instance",
	TweenService = "Instance",
	UserInputService = "Instance",
	ContextActionService = "Instance",
	CollectionService = "Instance",
	Debris = "Instance",
	HttpService = "Instance",
	ReflectionService = "Instance",
	TextService = "Instance",
	GuiService = "Instance",
	MarketplaceService = "Instance",
	TeleportService = "Instance",
	PathfindingService = "Instance",
	PhysicsService = "Instance",
	ProximityPromptService = "Instance",
	CoreGui = "Instance",
	Teams = "Instance",
	ContentProvider = "Instance",
}

function defaults.getSuperclass(className: string): string?
	return SUPERCLASS[className]
end

function defaults.isA(className: string, targetClass: string): boolean
	if targetClass == "Instance" or className == targetClass then
		return true
	end
	local cur: string? = className
	local guard = 0
	while cur and guard < 16 do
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
	}
end)

def("Part", function(enum): { [string]: any }
	return { Shape = enum("PartType", "Block") }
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
		Gravity = 196.2,
		FallenPartsDestroyHeight = -500,
		StreamingEnabled = false,
	}
end)

def("Folder", function(): { [string]: any } return {} end)
def("Configuration", function(): { [string]: any } return {} end)

def("Camera", function(enum, M): { [string]: any }
	return {
		FieldOfView = 70,
		CFrame = M.CFrame.identity,
		Focus = M.CFrame.identity,
		ViewportSize = M.Vector2.new(1920, 1080),
		CameraType = enum("CameraType", "Custom"),
	}
end)

def("Humanoid", function(enum, M): { [string]: any }
	return {
		WalkSpeed = 16,
		JumpPower = 50,
		JumpHeight = 7.2,
		UseJumpPower = true,
		Health = 100,
		MaxHealth = 100,
		AutoRotate = true,
		HipHeight = 2,
		HealthDisplayDistance = 100,
		NameDisplayDistance = 100,
		DisplayDistanceType = enum("HumanoidDisplayDistanceType", "Viewer"),
		AutoJumpEnabled = true,
		RigType = enum("HumanoidRigType", "R15"),
		Sit = false,
		PlatformStand = false,
		MoveDirection = M.Vector3.zero,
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

def("BillboardGui", function(_enum, M): { [string]: any }
	return {
		Adornee = nil,
		Size = M.UDim2.fromOffset(200, 50),
		AlwaysOnTop = false,
		MaxDistance = math.huge,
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
		LayoutOrder = 0,
		Rotation = 0,
		ZIndex = 1,
	}
end)

def("Frame", function(): { [string]: any } return {} end)

def("ScrollingFrame", function(_enum, M): { [string]: any }
	return {
		CanvasSize = M.UDim2.new(0, 0, 2, 0),
		CanvasPosition = M.Vector2.zero,
		ScrollBarThickness = 12,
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

local function imageDefaults(_enum: (string, string) -> any, M: any): { [string]: any }
	return {
		Image = "",
		ImageColor3 = M.Color3.new(1, 1, 1),
		ImageTransparency = 0,
	}
end
def("ImageLabel", imageDefaults)
def("ImageButton", imageDefaults)

def("UICorner", function(_enum, M): { [string]: any }
	return { CornerRadius = M.UDim.new(0, 8) }
end)
def("UIStroke", function(_enum, M): { [string]: any }
	return {
		Color = M.Color3.new(0, 0, 0),
		Thickness = 1,
		Transparency = 0,
		Enabled = true,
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
		WorldPosition = M.Vector3.new(0, 0, 0),
		WorldCFrame = M.CFrame.identity,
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

def("ParticleEmitter", function(_enum, M): { [string]: any }
	return {
		Enabled = true,
		Rate = 20,
		Lifetime = M.NumberRange.new(5, 10),
		Speed = M.NumberRange.new(5),
		Size = M.NumberSequence.new(1),
		Transparency = M.NumberSequence.new(0),
		Color = M.ColorSequence.new(M.Color3.new(1, 1, 1)),
	}
end)
def("Beam", function(): { [string]: any }
	return { Attachment0 = nil, Attachment1 = nil, Enabled = true, Width0 = 1, Width1 = 1 }
end)
def("Trail", function(): { [string]: any }
	return { Attachment0 = nil, Attachment1 = nil, Enabled = true, Lifetime = 2 }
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

def("Player", function(): { [string]: any }
	return {
		UserId = 1,
		DisplayName = "Player",
		AccountAge = 1000,
		Neutral = true,
		Team = nil,
		Character = nil,
	}
end)

function defaults.build(className: string, enumFn: (string, string) -> any, M: any): { [string]: any }
	local chain: { string } = {}
	local cur: string? = className
	local guard = 0
	while cur and guard < 16 do
		table.insert(chain, cur)
		cur = SUPERCLASS[cur]
		guard += 1
	end
	local result: { [string]: any } = {
		Name = className,
		ClassName = className,
		Parent = nil,
		Archivable = true,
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
