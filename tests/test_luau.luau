--!strict
--!nolint DeprecatedApi
-- tests/test_luau.luau: unit & integration tests for json, mock, defaults, sandbox, and run_target.

local json = require("../json")
local mock = require("../mock")
local defaults = require("../defaults")
local sandbox = require("../sandbox")
local runTarget = require("../run_target")

local passed = 0

local function check(cond: boolean, msg: string)
	if not cond then
		error("ASSERTION FAILED: " .. msg, 2)
	end
	passed += 1
end

local function checkNear(a: number, b: number, eps: number?, msg: string?)
	local tol = eps or 1e-4
	if math.abs(a - b) > tol or a ~= a then
		error(`ASSERTION FAILED ({msg or "near"}): expected {b}, got {a}`, 2)
	end
	passed += 1
end

-- ============================================================================
-- 1. JSON tests
-- ============================================================================
do
	check(json.encode(nil) == "null", "json encode nil")
	check(json.encode(true) == "true", "json encode true")
	check(json.encode(false) == "false", "json encode false")
	check(json.encode(42) == "42", "json encode int")
	check(json.encode(-0) == "0", "json encode negative zero")
	check(json.encode({ 10, 20, 30 }) == "[10,20,30]", "json encode array")
	check(json.encode({}) == "[]", "json encode empty table as array")

	local round = json.decode('{"a":1,"b":[true,false,null],"s":"hi\\n\\t\\"\\\\\\u0041\\uD83D\\uDE00"}') :: { [string]: any }
	check(round.a == 1, "json decode number")
	check(round.b[1] == true and round.b[2] == false and round.b[3] == nil, "json decode array bool/null")
	check(round.s == "hi\n\t\"\\A😀", "json decode escapes and UTF-16 surrogate pair")

	local smallSparse: { [number]: string } = {}
	smallSparse[1] = "a"
	smallSparse[3] = "c"
	check(json.encode(smallSparse) == '["a",null,"c"]', "small sparse array null-padded")

	local largeSparse: { [number]: string } = {}
	largeSparse[1] = "a"
	largeSparse[100] = "c"
	check(string.sub(json.encode(largeSparse), 1, 1) == "{", "large sparse table encoded as object")

	local badInputs = {
		"",
		"   ",
		"{",
		"[1,]",
		'{"a":1,}',
		"01",
		"-01",
		"1.",
		"1e",
		"1e+",
		'"unterminated',
		'"bad\\q"',
		'"\\uD800"',
		'"\\uDC00"',
		"true trailing",
	}
	for _, bad in badInputs do
		local ok = pcall(json.decode, bad)
		check(not ok, `json.decode rejects invalid input: {bad}`)
	end

	local cyc: { any } = {}
	cyc[1] = cyc
	local okCyc = pcall(json.encode, cyc)
	check(not okCyc, "json.encode rejects cyclic tables")

	check(json.encode(0 / 0) == "null", "json.encode encodes NaN as null")
	check(json.encode(math.huge) == "null", "json.encode encodes Inf as null")
end

-- ============================================================================
-- 2. Mock DataType tests
-- ============================================================================
do
	-- Vector3
	local v1 = mock.Vector3.new(3, 4, 0)
	local v2 = mock.Vector3.new(1, 2, 2)
	check(mock.isType(v1, "Vector3"), "Vector3 isType")
	checkNear(v1.Magnitude, 5, 1e-6, "Vector3.Magnitude")
	checkNear(v1.Unit.X, 0.6, 1e-6, "Vector3.Unit.X")
	checkNear(v1:Dot(v2), 11, 1e-6, "Vector3:Dot")
	local cr = mock.Vector3.xAxis:Cross(mock.Vector3.yAxis)
	checkNear(cr.Z, 1, 1e-6, "Vector3:Cross")
	check((v1 + v2).X == 4 and (v1 * 2).Y == 8 and (-v1).X == -3, "Vector3 arithmetic")
	check(getmetatable(v1 :: any) == "The metatable is locked", "Vector3 metatable locked")

	-- Vector2 & int16 variants
	local v2a = mock.Vector2.new(3, 4)
	checkNear(v2a.Magnitude, 5, 1e-6, "Vector2.Magnitude")
	checkNear(mock.Vector2.new(2, 0):Cross(mock.Vector2.new(0, 3)), 6, 1e-6, "Vector2:Cross")
	local i16 = mock.Vector3int16.new(1.8, -2.7, 99999)
	check(i16.X == 2 and i16.Y == -3 and i16.Z == 32767, "Vector3int16 rounding & clamp")

	-- CFrame
	local cf = mock.CFrame.new(10, 20, 30) * mock.CFrame.Angles(0, math.pi / 2, 0)
	check(mock.isType(cf, "CFrame"), "CFrame isType")
	checkNear(cf.Position.X, 10, 1e-6, "CFrame.Position.X")
	local localPt = mock.Vector3.new(0, 0, -5)
	local worldPt = cf * localPt
	checkNear(worldPt.X, 5, 1e-4, "CFrame * Vector3 X")
	checkNear(worldPt.Z, 30, 1e-4, "CFrame * Vector3 Z")
	local inv = cf:Inverse() * cf
	checkNear(inv.Position.Magnitude, 0, 1e-4, "CFrame:Inverse")
	local la = mock.CFrame.lookAt(mock.Vector3.new(0, 0, 0), mock.Vector3.new(0, 0, -10))
	checkNear(la.LookVector.Z, -1, 1e-4, "CFrame.lookAt LookVector")

	-- Color3 & BrickColor
	local c = mock.Color3.fromRGB(255, 0, 128)
	checkNear(c.R, 1, 1e-6, "Color3.fromRGB R")
	checkNear(c.G, 0, 1e-6, "Color3.fromRGB G")
	local cHex = mock.Color3.fromHex("#ff8000")
	check(cHex:ToHex() == "ff8000", "Color3 hex roundtrip")
	local h, s, v = mock.Color3.fromRGB(255, 0, 0):ToHSV()
	local back = mock.Color3.fromHSV(h, s, v)
	checkNear(back.R, 1, 1e-4, "Color3 HSV roundtrip")
	local bc = mock.BrickColor.new("Bright red")
	check(bc.Number == 21 and bc.Name == "Bright red", "BrickColor lookup")

	-- UDim, UDim2, Ray, Rect, Sequences, Random, DateTime
	local u2 = mock.UDim2.fromScale(0.5, 0.25) + mock.UDim2.fromOffset(10, -4)
	checkNear(u2.X.Scale, 0.5, 1e-6, "UDim2 X.Scale")
	check(u2.X.Offset == 10 and u2.Y.Offset == -4, "UDim2 offsets")
	local ray = mock.Ray.new(mock.Vector3.zero, mock.Vector3.new(0, 10, 0))
	checkNear(ray:Distance(mock.Vector3.new(3, 5, 0)), 3, 1e-5, "Ray:Distance")
	local r1 = mock.Random.new(42)
	local r2 = mock.Random.new(42)
	check(r1:NextInteger(1, 1000) == r2:NextInteger(1, 1000), "Random deterministic seed")
	check(r1:NextNumber() == r2:NextNumber(), "Random deterministic NextNumber")
	local dt = mock.DateTime.fromIsoDate("2026-11-30T12:34:56Z")
	check(dt ~= nil and dt:ToIsoDate() == "2026-11-30T12:34:56Z", "DateTime ISO roundtrip")
	local rp = mock.RaycastParams.new()
	rp.FilterType = "Exclude"
	check(rp.FilterType == "Exclude", "RaycastParams mutable field")

	-- Extended DataTypes coverage
	local cfA = mock.CFrame.fromEulerAnglesYXZ(0.2, 0.4, -0.1) + mock.Vector3.new(1, 2, 3)
	local cfB = mock.CFrame.fromAxisAngle(mock.Vector3.yAxis, math.pi / 4)
	local cfLerp = cfA:Lerp(cfB, 0.5)
	check(mock.isType(cfLerp, "CFrame"), "CFrame:Lerp")
	local rx, ry, rz = cfA:ToEulerAnglesYXZ()
	checkNear(rx, 0.2, 1e-3, "ToEulerAnglesYXZ rx")
	checkNear(ry, 0.4, 1e-3, "ToEulerAnglesYXZ ry")
	checkNear(rz, -0.1, 1e-3, "ToEulerAnglesYXZ rz")
	checkNear(cfA:PointToObjectSpace(cfA:PointToWorldSpace(mock.Vector3.new(3, 4, 5))).X, 3, 1e-4, "PointToWorld/ObjectSpace")
	checkNear(cfA:VectorToObjectSpace(cfA:VectorToWorldSpace(mock.Vector3.new(1, -2, 3))).Z, 3, 1e-4, "VectorToWorld/ObjectSpace")
	local _, _, _, r00 = cfA:GetComponents()
	check(type(r00) == "number", "CFrame:GetComponents")

	local rct = mock.Rect.new(1, 2, 11, 22)
	check(rct.Width == 10 and rct.Height == 20, "Rect Width/Height")
	local nr = mock.NumberRange.new(2, 8)
	check(nr.Min == 2 and nr.Max == 8, "NumberRange")
	local ns = mock.NumberSequence.new(0.2, 0.8)
	check(#ns.Keypoints == 2 and ns.Keypoints[2].Value == 0.8, "NumberSequence")
	local cs = mock.ColorSequence.new(mock.Color3.new(1, 0, 0), mock.Color3.new(0, 0, 1))
	check(#cs.Keypoints == 2 and cs.Keypoints[1].Value.R == 1, "ColorSequence")
	local reg = mock.Region3.new(mock.Vector3.new(1, 1, 1), mock.Vector3.new(5, 5, 5)):ExpandToGrid(4)
	checkNear(reg.Size.X, 8, 1e-4, "Region3:ExpandToGrid")
	local regI = mock.Region3int16.new(mock.Vector3int16.new(0, 0, 0), mock.Vector3int16.new(1, 2, 3))
	check(regI.Max.Z == 3, "Region3int16")
	local ti = mock.TweenInfo.new(2, nil, nil, 1, true, 0.5)
	check(ti.Time == 2 and ti.Reverses == true and ti.DelayTime == 0.5, "TweenInfo")
	local pp = mock.PhysicalProperties.new(0.8, 0.4, 0.6)
	checkNear(pp.Density, 0.8, 1e-6, "PhysicalProperties")
	local ax = mock.Axes.new()
	local fc = mock.Faces.new()
	check(mock.isType(ax, "Axes") and mock.isType(fc, "Faces"), "Axes/Faces")
	local ov = mock.OverlapParams.new()
	ov.MaxParts = 12
	check(ov.MaxParts == 12, "OverlapParams")
	local dtUni = mock.DateTime.fromUniversalTime(2026, 11, 30, 5, 6, 7, 0)
	check(dtUni:ToIsoDate() == "2026-11-30T05:06:07Z", "DateTime.fromUniversalTime")
	check(mock.BrickColor.Red().Name == "Bright red" and mock.BrickColor.palette(0) ~= nil, "BrickColor helpers")
end

-- ============================================================================
-- 3. Defaults tests
-- ============================================================================
do
	check(defaults.isA("Part", "BasePart"), "Part isA BasePart")
	check(defaults.isA("Part", "PVInstance"), "Part isA PVInstance")
	check(defaults.isA("Part", "Instance"), "Part isA Instance")
	check(not defaults.isA("Part", "GuiObject"), "Part is not GuiObject")
	check(defaults.isA("TextButton", "GuiObject"), "TextButton isA GuiObject")
	check(defaults.getSuperclass("Part") == "FormFactorPart", "Part superclass")
	check(defaults.getSuperclass("FormFactorPart") == "BasePart", "FormFactorPart superclass")
end

-- ============================================================================
-- 4. Sandbox Instance / Enum / Signal / Service / Accounting tests
-- ============================================================================
do
	local streamed: { sandbox.LogEvent } = {}
	local sb = sandbox.create({
		budget = 50000,
		maxInstances = 50,
		trackUnknown = true,
		onEvent = function(e: sandbox.LogEvent)
			table.insert(streamed, e)
		end,
	})
	sb.beginExecution()

	local players = sb.game:GetService("Players")
	check(players.LocalPlayer ~= nil, "Players.LocalPlayer exists")
	check(players.LocalPlayer.UserId == 1, "LocalPlayer UserId")
	check(players.LocalPlayer:FindFirstChild("PlayerGui") ~= nil, "LocalPlayer.PlayerGui exists")
	check(#players:GetPlayers() == 1, "Players:GetPlayers()")

	local part = sb.Instance.new("Part")
	part.Name = "MyPart"
	part.Size = sb.Vector3.new(4, 2, 6)
	part.Position = sb.Vector3.new(10, 5, 0)
	checkNear(part.CFrame.Position.X, 10, 1e-5, "Position->CFrame sync")
	part.CFrame = sb.CFrame.new(1, 2, 3)
	checkNear(part.Position.Y, 2, 1e-5, "CFrame->Position sync")
	part.Color = sb.Color3.fromRGB(196, 40, 28)
	check(part.BrickColor.Name == "Bright red", "Color->BrickColor sync")

	local childAddedCount = 0
	local conn = sb.workspace.ChildAdded:Connect(function(ch: any)
		if ch == part then
			childAddedCount += 1
		end
	end)
	part.Parent = sb.workspace
	check(childAddedCount == 1, "Workspace.ChildAdded fired")
	conn:Disconnect()
	check(not conn.Connected, "Connection disconnected")

	part:SetAttribute("Health", 75)
	check(part:GetAttribute("Health") == 75, "Attributes")
	local cs = sb.game:GetService("CollectionService")
	cs:AddTag(part, "Enemy")
	check(part:HasTag("Enemy") and #cs:GetTagged("Enemy") == 1, "Tags & CollectionService")

	local clone = part:Clone()
	check(clone ~= nil and clone ~= part and clone.Parent == nil, "Clone detached")
	check(clone:GetAttribute("Health") == 75 and clone:HasTag("Enemy"), "Clone copies attributes & tags")

	local val = sb.Instance.new("IntValue")
	local changedSeen: { any } = {}
	val.Changed:Connect(function(nv: any)
		table.insert(changedSeen, nv)
	end)
	val.Value = 99
	check(#changedSeen == 1 and changedSeen[1] == 99, "ValueBase.Changed fires with new value")

	local http = sb.game:GetService("HttpService")
	local encoded = http:JSONEncode({ hello = "world" })
	local decoded = http:JSONDecode(encoded)
	check(decoded.hello == "world", "HttpService JSON roundtrip")
	check(http:UrlEncode("a b+c") == "a%20b%2Bc", "HttpService UrlEncode")

	local ts = sb.game:GetService("TweenService")
	local tw = ts:Create(part, sb.TweenInfo.new(0.5), { Position = sb.Vector3.new(20, 30, 40) })
	local completed = false
	tw.Completed:Once(function()
		completed = true
	end)
	tw:Play()
	check(completed and math.abs(part.Position.X - 20) < 1e-5 and math.abs(part.CFrame.Position.X - 20) < 1e-5, "Tween:Play updates target & CFrame")

	local _missing = part.SomeUnknownProp
	check(sb.log.unknown["Part.SomeUnknownProp"] == 1, "Unknown property tracked")
	check(_missing == nil, "Unknown property reads as nil")

	check(sb.typeof_fn(part) == "Instance", "sandbox typeof Instance")
	check(sb.typeof_fn(sb.Vector3.zero) == "Vector3", "sandbox typeof Vector3")
	check(sb.typeof_fn(sb.CFrame.identity) == "CFrame", "sandbox typeof CFrame")
	local caps = sb.SecurityCapabilities.new()
	check(sb.typeof_fn(caps) == "SecurityCapabilities", "SecurityCapabilities typeof")
	check(caps.LocalUser == false and not caps:Contains(), "SecurityCapabilities methods/flags")
	check(sb.SecurityCapabilities.fromCurrent().Plugin == false, "SecurityCapabilities.fromCurrent")
	check(sb.Enum.PartType.Ball.Value == 0, "Enum lookup")
	check(sb.Enum.Material.Plastic.EnumType == sb.Enum.Material, "EnumType identity")

	-- Check internal Players sub-objects didn't inflate user instance count
	-- User created: part (1), clone (2), val (3), tw (4) -> 4 instances
	check(sb.log.instancesCreated == 4, `Expected 4 user instances, got {sb.log.instancesCreated}`)
	check(#streamed == #sb.log.events, "onEvent streamed all logged events")

	-- Hierarchy, WaitForChild, Archivable, Bindable, Humanoid, Sound, Lighting, Destroy
	local folder = sb.Instance.new("Folder")
	folder.Name = "RootFolder"
	folder.Parent = sb.workspace
	local sub = sb.Instance.new("Model", folder)
	sub.Name = "SubModel"
	local leaf = sb.Instance.new("Part", sub)
	leaf.Name = "LeafPart"
	check(folder:FindFirstChild("LeafPart", true) == leaf, "FindFirstChild recursive")
	check(sub:FindFirstChildWhichIsA("BasePart") == leaf, "FindFirstChildWhichIsA")
	check(leaf:FindFirstAncestor("RootFolder") == folder, "FindFirstAncestor")
	check(leaf:IsDescendantOf(sb.workspace) and sb.workspace:IsAncestorOf(leaf), "IsDescendantOf/IsAncestorOf")
	check(#folder:GetDescendants() == 2, "GetDescendants")
	check(leaf:GetFullName() == "Workspace.RootFolder.SubModel.LeafPart", "GetFullName")
	check(sb.workspace.RootFolder.SubModel.LeafPart == leaf, "Child-by-name indexing")
	check(sb.game.Players == players, "game.Players auto-service lookup")
	check(folder:WaitForChild("SubModel") == sub, "WaitForChild existing")
	check(folder:WaitForChild("Missing", 0.1) == nil, "WaitForChild with timeout returns nil")
	local ph = folder:WaitForChild("GeneratedChild")
	check(ph ~= nil and ph.Name == "GeneratedChild", "WaitForChild placeholder")

	local nonArch = sb.Instance.new("Part", folder)
	nonArch.Archivable = false
	local fClone = folder:Clone()
	check(fClone ~= nil and #fClone:GetChildren() == 1, "Clone skips Archivable=false child")

	local be = sb.Instance.new("BindableEvent")
	local beGot = 0
	be.Event:Connect(function(v: number) beGot = v end)
	be:Fire(42)
	check(beGot == 42, "BindableEvent")

	local bf = sb.Instance.new("BindableFunction")
	bf.OnInvoke = function(x: number) return x * 3 end
	check(bf:Invoke(7) == 21, "BindableFunction")

	local hum = sb.Instance.new("Humanoid")
	local died = false
	hum.Died:Connect(function() died = true end)
	hum:TakeDamage(150)
	check(hum.Health == 0 and died, "Humanoid TakeDamage/Died")

	local snd = sb.Instance.new("Sound")
	snd:Play()
	check(snd.Playing and snd.IsPlaying, "Sound:Play")
	snd:Stop()
	check(not snd.Playing and not snd.IsPlaying, "Sound:Stop")

	local lit = sb.game:GetService("Lighting")
	lit.ClockTime = 6.5
	check(lit.TimeOfDay == "06:30:00", "Lighting ClockTime->TimeOfDay sync")

	local destroyedFired = false
	folder.Destroying:Connect(function() destroyedFired = true end)
	folder:Destroy()
	check(destroyedFired and folder.Parent == nil and #folder:GetChildren() == 0, "Destroy clears hierarchy & fires Destroying")

	sb.endExecution()

	-- Concurrent sandbox isolation test (sb1 budget failure must not affect sb2)
	local sb1 = sandbox.create({ budget = 100 })
	local sb2 = sandbox.create({ budget = 50000 })
	sb1.beginExecution()
	sb2.beginExecution()
	local okFail = pcall(function()
		local _ = sb1.Instance.new("Part")
	end)
	check(not okFail, "sb1 fails on tiny budget")
	local p2 = sb2.Instance.new("Part")
	p2.Position = sb2.Vector3.new(1, 2, 3)
	check(p2.Position.Y == 2, "sb2 unaffected by sb1 failure")

	-- Budget limit test
	local smallBudgetSb = sandbox.create({ budget = 100 })
	smallBudgetSb.beginExecution()
	local okBudget, errBudget = pcall(function()
		local _ = smallBudgetSb.Instance.new("Part")
	end)
	check(not okBudget and string.find(tostring(errBudget), "instruction budget exceeded") ~= nil, "budget exceeded error")

	-- Max instances limit test
	local smallInstSb = sandbox.create({ maxInstances = 1 })
	smallInstSb.beginExecution()
	local _a = smallInstSb.Instance.new("Part")
	local okMax, errMax = pcall(function()
		local _b = smallInstSb.Instance.new("Part")
	end)
	check(not okMax and string.find(tostring(errMax), "instance limit exceeded") ~= nil, "instance limit exceeded error")
end

-- ============================================================================
-- 5. run_target.luau tests (Luau features, tasks, ModuleScripts, sandbox isolation)
-- ============================================================================
do
	local r1 = runTarget({
		source = [=[
			-- Typed Luau, interpolation, generalized iteration, bit32, buffer, task, ModuleScript
			type Pair = { a: number, b: number }
			local function add(p: Pair): number
				return p.a + p.b
			end
			local sum = 0
			for _, v in { 1, 2, 3 } do
				sum += v
			end
			assert(sum == 6 and add({ a = 2, b = 5 }) == 7)
			assert(bit32.band(0xF0, 0x3C) == 0x30)
			local buf = buffer.create(4)
			buffer.writeu32(buf, 0, 0x12345678)
			assert(buffer.readu32(buf, 0) == 0x12345678)
			assert(typeof(Vector3.new(1, 2, 3)) == "Vector3")
			assert(typeof(CFrame.new()) == "CFrame")

			-- ModuleScript require + caching + script global
			local mod = Instance.new("ModuleScript")
			mod.Name = "MyMod"
			mod.Source = [[
				local count = 0
				assert(script.Name == "MyMod")
				return { inc = function() count += 1; return count end }
			]]
			local m1 = require(mod)
			local m2 = require(mod)
			assert(m1 == m2 and m1.inc() == 1 and m2.inc() == 2)

			local modFalse = Instance.new("ModuleScript")
			modFalse.Source = "return false"
			assert(require(modFalse) == false and require(modFalse) == false)

			-- Task scheduling & wait draining
			local seq = {}
			task.delay(0.2, function() table.insert(seq, "delay2") end)
			task.delay(0.1, function() table.insert(seq, "delay1") end)
			task.defer(function() table.insert(seq, "defer") end)
			local cancelled = false
			local cthread = task.delay(0.05, function() cancelled = true end)
			task.cancel(cthread)
			task.wait(0.25)
			assert(not cancelled, "cancelled task should not run")
			assert(table.concat(seq, ",") == "defer,delay1,delay2", "got " .. table.concat(seq, ","))

			print(`done:{sum}`)
		]=],
	})
	check(r1.ok and r1.runtimeError == nil and r1.loadError == nil, `runTarget Luau features failed: {tostring(r1.runtimeError)}`)
	check(#r1.rawPrints == 1 and r1.rawPrints[1] == "done:6", "runTarget rawPrints")

	-- Sandbox escape prevention & debug isolation
	local r2 = runTarget({
		source = [[
			assert(io == nil and package == nil and os.execute == nil)
			assert(getfenv(0) ~= _G and getfenv(1) == getfenv(0) and getfenv(99) == getfenv(0))
			assert(getfenv(pcall) == getfenv(0) and getfenv(debug.info) == getfenv(0))
			local ok1 = pcall(setfenv, 0, {})
			local ok2 = pcall(setfenv, pcall, {})
			local ok3 = pcall(setfenv, require, {})
			local ok4 = pcall(setfenv, debug.info, {})
			assert(not ok1 and not ok2 and not ok3 and not ok4)

			local ps, pl, pn, pf = debug.info(print, "slnf")
			assert(ps == "[C]" and pl == -1 and pn == "" and pf == print)
			local s0, n0 = debug.info(0, "sn")
			assert(s0 == "[C]" and n0 == "info")
			local s2, f2 = debug.info(2, "sf")
			assert(s2 == nil and f2 == nil, "runner frame must not leak")
			local tb = debug.traceback("trace")
			assert(string.find(tb, "run_target.luau", 1, true) == nil, "traceback leaked host path: " .. tb)
			assert(string.find(tb, "runBody", 1, true) == nil, "traceback leaked runBody: " .. tb)

			local fn, err = loadstring("return 40 + 2")
			assert(fn ~= nil and err == nil)
			assert(fn() == 42)
			print("isolated")
		]],
	})
	check(r2.ok and r2.rawPrints[1] == "isolated", `runTarget isolation failed: {tostring(r2.runtimeError)}`)

	-- RunService frame stepping, LocalPlayer.Character, and additional services
	local rSvc = runTarget({
		source = [[
			local Players = game:GetService("Players")
			local char = Players.LocalPlayer.Character
			assert(char ~= nil and char:FindFirstChildOfClass("Humanoid") ~= nil)
			assert(char:FindFirstChild("HumanoidRootPart") ~= nil)
			assert(char:IsDescendantOf(workspace))

			local RunService = game:GetService("RunService")
			local hbCount = 0
			local lastDt = 0
			RunService.Heartbeat:Connect(function(dt)
				hbCount += 1
				lastDt = dt
			end)
			local waitedDt = RunService.Heartbeat:Wait()
			assert(type(waitedDt) == "number" and waitedDt > 0)
			local steppedElapsed, steppedDt = RunService.Stepped:Wait()
			assert(type(steppedElapsed) == "number" and type(steppedDt) == "number" and steppedDt > 0)
			assert(hbCount == 2 and lastDt > 0)

			local HttpService = game:GetService("HttpService")
			assert(HttpService:GetAsync("https://example.com") == "")
			assert(HttpService:PostAsync("https://example.com", "body") == "")
			local res = HttpService:RequestAsync({ Url = "https://example.com", Method = "GET" })
			assert(res.Success and res.StatusCode == 200)

			local StarterGui = game:GetService("StarterGui")
			StarterGui:SetCore("SendNotification", { Title = "Hi" })
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
			assert(StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Chat) == false)

			local SoundService = game:GetService("SoundService")
			SoundService:PlayLocalSound(Instance.new("Sound"))

			local TeleportService = game:GetService("TeleportService")
			TeleportService:Teleport(12345, Players.LocalPlayer)

			local MarketplaceService = game:GetService("MarketplaceService")
			assert(MarketplaceService:UserOwnsGamePassAsync(1, 2) == false)
			assert(MarketplaceService:GetProductInfo(99).AssetId == 99)
		]],
	})
	check(rSvc.ok and rSvc.runtimeError == nil, `runTarget services failed: {tostring(rSvc.runtimeError)}`)

	-- Compile/load error reporting
	local r3 = runTarget({
		source = "local x =",
		name = "bad.luau",
	})
	check(not r3.ok and r3.loadError ~= nil, "runTarget reports loadError")

	-- Runtime error reporting
	local r4 = runTarget({
		source = 'error("boom")',
	})
	check(not r4.ok and r4.runtimeError ~= nil and string.find(r4.runtimeError :: string, "boom") ~= nil, "runTarget reports runtimeError")

	-- Top-level return value logging
	local r5 = runTarget({
		source = 'print("hi")\nreturn "ok", 42, nil',
	})
	check(r5.ok and #r5.events == 2 and r5.events[2].kind == "return" and r5.events[2].text == 'return "ok", 42, nil', "runTarget logs top-level return")
	local r6 = runTarget({
		source = "return",
	})
	check(r6.ok and #r6.events == 0, "empty return logs no return event")

	-- Roblox fidelity: class hierarchy, validation, enums/aliases, DataModel, frozen stdlib identity, new datatypes
	local r7 = runTarget({
		source = [[
			-- Instance inheritance & Object root
			local acc = Instance.new("Accessory")
			assert(acc:IsA("Accoutrement") and acc:IsA("Instance") and acc:IsA("Object"))
			local ls = Instance.new("LocalScript")
			assert(ls:IsA("Script") and ls:IsA("BaseScript") and ls:IsA("LuaSourceContainer"))
			local tool = Instance.new("Tool")
			assert(tool:IsA("BackpackItem") and tool:IsA("Model"))
			local wp = Instance.new("WedgePart")
			assert(wp:IsA("FormFactorPart") and wp:IsA("BasePart"))

			-- Creatability & ClassName read-only & service validation
			local okBadCls = pcall(function() return Instance.new("NotAClass_zzz") end)
			assert(not okBadCls, "invalid Instance.new must error")
			local okAbstract = pcall(function() return Instance.new("BasePart") end)
			assert(not okAbstract, "abstract Instance.new must error")
			local okServiceNew = pcall(function() return Instance.new("Players") end)
			assert(not okServiceNew, "service Instance.new must error")
			local okClassWrite = pcall(function() wp.ClassName = "Model" end)
			assert(not okClassWrite, "ClassName must be read-only")
			local okBadSvc = pcall(function() return game:GetService("NotAService_zzz") end)
			assert(not okBadSvc, "invalid GetService must error")
			local okBadFind = pcall(function() return game:FindService("NotAService_zzz") end)
			assert(not okBadFind, "FindService invalid must error")
			assert(game:FindService("Part") == nil, "FindService non-service class must stay nil")
			assert(game:FindService("SoundService") ~= nil, "FindService valid service must resolve")

			-- DataModel metadata & IsLoaded
			assert(type(game.PlaceId) == "number" and game.PlaceId > 0)
			assert(type(game.GameId) == "number" and type(game.CreatorId) == "number")
			assert(type(game.JobId) == "string" and #game.JobId > 0)
			assert(game:IsLoaded() == true)

			-- Enums & aliases without polluting GetEnumItems
			assert(Enum.Font.GothamMedium == Enum.Font.GothamSemibold and Enum.Font.GothamMedium.Value == 18)
			assert(Enum.RaycastFilterType.Exclude == Enum.RaycastFilterType.Blacklist)
			assert(Enum.RaycastFilterType.Include == Enum.RaycastFilterType.Whitelist)
			assert(#Enum.RaycastFilterType:GetEnumItems() == 2)
			assert(not pcall(function() return Enum.NonExistentEnum_zzz end))
			assert(not pcall(function() return Enum.Font.NonExistentFont_zzz end))
			assert(Enum.HashAlgorithm:FromName("Sha256") == Enum.HashAlgorithm.Sha256)
			assert(#Enum:GetEnums() == 664)

			-- RaycastParams default FilterType, TweenInfo defaults, new datatypes
			local rcp = RaycastParams.new()
			assert(rcp.FilterType == Enum.RaycastFilterType.Exclude)
			local ti = TweenInfo.new()
			assert(ti.EasingStyle == Enum.EasingStyle.Quad and ti.EasingDirection == Enum.EasingDirection.Out)
			assert(typeof(PathWaypoint.new(Vector3.zero)) == "PathWaypoint")
			assert(typeof(FloatCurveKey.new(0, 1)) == "FloatCurveKey")
			assert(typeof(RotationCurveKey.new(0, CFrame.new())) == "RotationCurveKey")
			assert(typeof(CatalogSearchParams.new()) == "CatalogSearchParams")
			assert(typeof(DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float)) == "DockWidgetPluginGuiInfo")
			local st = SharedTable.new({ a = 1 })
			assert(typeof(st) == "SharedTable" and st.a == 1 and SharedTable.size(st) == 1)
			assert(typeof(CoordinateFrame.new(1, 2, 3)) == "CFrame")

			-- Locked string metatable, ypcall, collectgarbage, EncodingService, LogService, FloatCurve, Path2D
			assert(getmetatable("") == "The metatable is locked")
			assert(ypcall(function() return 9 end) == true)
			assert(type(collectgarbage("count")) == "number")
			assert(workspace.Gravity == 196.1999969482422)

			local encSvc = game:GetService("EncodingService")
			assert(#encSvc:ComputeStringHash("abc", Enum.HashAlgorithm.Blake2b) == 32)
			local zcomp = encSvc:CompressBuffer(buffer.fromstring(string.rep("RobloxZstd-", 16)), Enum.CompressionAlgorithm.Zstd)
			assert(buffer.tostring(encSvc:DecompressBuffer(zcomp, Enum.CompressionAlgorithm.Zstd)) == string.rep("RobloxZstd-", 16))
			local fc = Instance.new("FloatCurve")
			fc:SetKeys({ FloatCurveKey.new(0, 0), FloatCurveKey.new(1, 10) })
			assert(fc:GetValueAtTime(0.5) == 5)
			local p2d = Instance.new("Path2D")
			p2d:SetControlPoints({ Path2DControlPoint.new(UDim2.fromOffset(0, 0)), Path2DControlPoint.new(UDim2.fromOffset(100, 0)) })
			assert(p2d:GetLength() > 99)

			-- Path2D pixel-space tangent scaling in non-square GuiBase2d parent
			local sg = Instance.new("ScreenGui")
			local frm = Instance.new("Frame")
			frm.Size = UDim2.fromOffset(200, 100)
			frm.Parent = sg
			local scaledPath = Instance.new("Path2D")
			scaledPath.Parent = frm
			scaledPath:SetControlPoints({
				Path2DControlPoint.new(UDim2.fromScale(0, 0)),
				Path2DControlPoint.new(UDim2.fromScale(1, 1)),
			})
			local tang = scaledPath:GetTangentOnCurve(0.5)
			assert(math.abs(tang.X - (2 / math.sqrt(5))) < 1e-4 and math.abs(tang.Y - (1 / math.sqrt(5))) < 1e-4)
			sg:Destroy()

			-- Coroutine signal:Wait() yields without pending tasks and resumes on Fire() or dies on task.cancel()
			local be = Instance.new("BindableEvent")
			local gotSignal = nil
			local coWait = coroutine.create(function()
				gotSignal = be.Event:Wait()
			end)
			assert(coroutine.resume(coWait))
			assert(coroutine.status(coWait) == "suspended" and gotSignal == nil)
			be:Fire("woken")
			assert(coroutine.status(coWait) == "dead" and gotSignal == "woken")

			local cancelledDone = false
			local coCancel = coroutine.create(function()
				game.Changed:Wait()
				cancelledDone = true
			end)
			assert(coroutine.resume(coCancel))
			assert(coroutine.status(coCancel) == "suspended" and not cancelledDone)
			task.cancel(coCancel)
			assert(coroutine.status(coCancel) == "dead" and not cancelledDone)
		]],
	})
	check(r7.ok and r7.runtimeError == nil, `runTarget Roblox fidelity failed: {tostring(r7.runtimeError)}`)

	-- Standard Roblox mode (--no-executor / executor = false) keeps executor globals nil
	local rNoExec = runTarget({
		executor = false,
		source = [[
			assert(getgenv == nil and getrenv == nil and gethui == nil)
			assert(writefile == nil and readfile == nil and identifyexecutor == nil and getexecutorname == nil)
			assert(crypt == nil and Drawing == nil and request == nil and cloneref == nil)
			print("vanilla")
		]],
	})
	check(rNoExec.ok and rNoExec.rawPrints[1] == "vanilla", `no-executor mode leaked executor globals: {tostring(rNoExec.runtimeError)}`)

	-- Default mode enables executor globals
	local rExec = runTarget({
		source = [[
			local name, ver = identifyexecutor()
			assert(name == "Wave" and ver == "1.0" and getexecutorname() == "Wave" and getexecutorversion() == "1.0")

			-- Virtual FS isolation & lifecycle
			makefolder("workspace_dir")
			assert(isfolder("workspace_dir") and not isfile("workspace_dir"))
			writefile("workspace_dir/a.txt", "hello")
			assert(isfile("workspace_dir/a.txt") and readfile("workspace_dir/a.txt") == "hello")
			appendfile("workspace_dir/a.txt", " world")
			assert(readfile("workspace_dir/a.txt") == "hello world")
			writefile("./workspace_dir/mod.luau", "return 21 * 2")
			assert(dofile("workspace_dir/mod.luau") == 42)
			local listed = listfiles("workspace_dir")
			assert(#listed == 2 and listed[1] == "workspace_dir/a.txt" and listed[2] == "workspace_dir/mod.luau")
			assert(not pcall(makefolder, "workspace_dir/a.txt"))
			-- Path traversal resolves strictly inside in-memory virtual FS
			writefile("../../etc/passwd", "virtual-only")
			assert(readfile("etc/passwd") == "virtual-only")
			delfile("workspace_dir/a.txt")
			assert(not isfile("workspace_dir/a.txt"))
			delfolder("workspace_dir")
			assert(not isfolder("workspace_dir") and not isfile("workspace_dir/mod.luau"))
			writefile("img.png", "pngbytes")
			assert(string.sub(getcustomasset("img.png"), 1, 11) == "rbxasset://")

			-- Env, gethui, cloneref, connections, closures
			assert(getgenv() ~= _G)
			assert(getrenv() ~= getgenv() and getrenv().game == game and getrenv().writefile == nil)
			local gui = Instance.new("ScreenGui")
			gui.Parent = gethui()
			assert(gethui():IsA("Folder") and gethui().Parent == game:GetService("CoreGui"))

			local p = Instance.new("Part")
			local cp = cloneref(p)
			assert(cp ~= p and compareinstances(cp, p))
			cp.Name = "Cloned"
			assert(p.Name == "Cloned")

			local allInst = getinstances()
			assert(#allInst > 0)
			local nilPart = Instance.new("Part")
			local foundNil = false
			for _, v in getnilinstances() do
				if v == nilPart then foundNil = true break end
			end
			assert(foundNil)

			local be = Instance.new("BindableEvent")
			local fires = 0
			be.Event:Connect(function(x) fires += x end)
			local conns = getconnections(be.Event)
			assert(#conns == 1 and conns[1].Enabled == true)
			conns[1]:Disable()
			assert(conns[1].Enabled == false)
			be:Fire(10)
			assert(fires == 0)
			conns[1]:Enable()
			assert(conns[1].Enabled == true)
			firesignal(be.Event, 5)
			assert(fires == 5)
			conns[1]:Disconnect()
			assert(#getconnections(be.Event) == 0)

			local function lfn(x) return x + 1 end
			assert(islclosure(lfn) and not iscclosure(lfn))
			local cfn = newcclosure(lfn)
			assert(iscclosure(cfn) and not islclosure(cfn) and cfn(4) == 5)
			assert(debug.info(cfn, "s") == "[C]")
			local cl = clonefunction(lfn)
			assert(cl ~= lfn and islclosure(cl) and cl(9) == 10)
			assert(checkcaller() == true)

			local hookedOrig = hookfunction(request, function(req)
				return { Success = true, StatusCode = 418, Body = req.Url }
			end)
			assert(request({ Url = "https://x" }).StatusCode == 418)
			assert(hookedOrig({ Url = "https://x" }).StatusCode == 200)
			restorefunction(request)
			assert(request({ Url = "https://x" }).StatusCode == 200)

			-- Crypt, SHA-256, LZ4, Drawing, cache, clipboard, debug.getinfo isolation
			assert(crypt.base64encode("hello!") == "aGVsbG8h")
			assert(crypt.base64decode("aGVsbG8h") == "hello!")
			assert(crypt.hash("abc", "sha256") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
			assert(crypt.hmac("what do ya want for nothing?", "Jefe") == "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
			assert(sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
			local enc, iv = crypt.encrypt("secret message", "mykey")
			assert(crypt.decrypt(enc, "mykey", iv) == "secret message")
			local big = string.rep("LuaU-LZ4-", 10)
			assert(lz4decompress(lz4compress(big)) == big)
			assert(lz4decompress(lz4compress("")) == "")

			local sq = Drawing.new("Square")
			assert(isrenderobj(sq))
			sq.Visible = true
			assert(getrenderproperty(sq, "Visible") == true)
			setrenderproperty(sq, "Visible", false)
			assert(sq.Visible == false)
			cleardrawcache()
			assert(not isrenderobj(sq))

			assert(cache.iscached(p) == true)
			cache.invalidate(p)
			assert(cache.iscached(p) == false)

			setclipboard("copied")
			assert(getclipboard() == "copied")
			assert(HttpGet("https://example.com") == "" and HttpGetAsync("https://example.com") == "")
			assert(game:HttpGetAsync("https://example.com") == "" and game:HttpPostAsync("https://example.com", "{}") == "")
			assert(type(getreg()) == "table")
			protectgui(gui)
			unprotectgui(gui)
			assert(getthreadidentity() == 8 and getidentity() == 8)
			setthreadidentity(3)
			assert(getthreadidentity() == 3)
			setthreadidentity(8)
			assert(type(getscripts()) == "table")
			assert(#getconnections(game:GetService("RunService").Heartbeat) >= 1)
			assert(getrawmetatable({}) == nil and type(getrawmetatable(game)) == "table")
			local lockedTbl = setmetatable({}, { __metatable = "Locked!" })
			local rmt2 = getrawmetatable(lockedTbl)
			assert(getmetatable(lockedTbl) == "Locked!" and type(rmt2) == "table" and rmt2.__metatable == "Locked!")
			setreadonly(rmt2, false)
			rmt2.__probe = true
			assert(rmt2.__probe == true)
			local roTbl = { 10 }
			setreadonly(roTbl, true)
			assert(isreadonly(roTbl) == true and not pcall(function() roTbl[1] = 20 end))
			setreadonly(roTbl, false)
			roTbl[1] = 20
			assert(isreadonly(roTbl) == false and roTbl[1] == 20)
			local txtDraw = Drawing.new("Text")
			assert(txtDraw.Size == 13 and tostring(txtDraw.Color) == "1, 1, 1")
			txtDraw:Remove()
			assert(txtDraw.Visible == nil and not isrenderobj(txtDraw))
			local oldNc
			oldNc = hookmetamethod(game, "__namecall", function(self, ...)
				if getnamecallmethod() == "GetService" then
					local arg = ...
					if arg == "HookProbeSvc" then
						return "hooked"
					end
				end
				return oldNc(self, ...)
			end)
			assert(game:GetService("HookProbeSvc") == "hooked")
			hookmetamethod(game, "__namecall", oldNc)
			assert(isexecutorclosure(writefile) == true and isexecutorclosure(math.sin) == false)
			local hookRepl = function() return { Success = true, StatusCode = 499, Body = "" } end
			hookfunction(request, hookRepl)
			assert(request({ Url = "https://x" }).StatusCode == 499)
			restorefunction(hookRepl)
			assert(request({ Url = "https://x" }).StatusCode == 200)
			local ms = Instance.new("ModuleScript")
			ms.Source = "return 123"
			assert(getscriptsource(ms) == "return 123" and getscriptfromfunction(lfn) == script)
			assert(sethiddenproperty(p, "Name", "HiddenRenamed") and gethiddenproperty(p, "Name") == "HiddenRenamed")
			assert(debug.getinfo(print).what == "C" and debug.getinfo(lfn).what == "Lua")
			assert(string.find(debug.traceback("x"), "executor.luau", 1, true) == nil)
			print("exec_ok")
		]],
	})
	check(rExec.ok and rExec.rawPrints[1] == "exec_ok", `executor mode failed: {tostring(rExec.runtimeError)}`)

	-- Custom executor name
	local rCustomExec = runTarget({
		executor = true,
		executorName = "Synapse X",
		source = [[
			assert(identifyexecutor() == "Synapse X" and getexecutorname() == "Synapse X")
		]],
	})
	check(rCustomExec.ok and rCustomExec.runtimeError == nil, `custom executor name failed: {tostring(rCustomExec.runtimeError)}`)

	-- Roblox parity regression coverage (PCG32 Random, JSONEncode, ValueBase/CollectionService, BindableFunction, Animation/Constraints, Stepped/physics/clock)
	local rParity = runTarget({
		strictMembers = true,
		executor = false,
		source = [[
			-- Random PCG32 NextUnitVector
			local u = Random.new(1):NextUnitVector()
			assert(u.X == 0.42857980728149414 and u.Y == -0.10929630696773529 and u.Z == 0.8968688249588013)

			-- HttpService:JSONEncode & JSONDecode edge semantics
			local http = game:GetService("HttpService")
			assert(http:JSONEncode({}) == "[]" and next(http:JSONDecode("{}")) == nil)
			assert(http:JSONEncode({ [1] = 1, [3] = 3 }) == "[1]" and http:JSONEncode({ [2] = 5 }) == '{"2":5}')
			assert(http:JSONEncode({ a = 1, [1] = 2 }) == "[2]" and http:JSONEncode({ ["1"] = "a", [1] = "b" }) == '["b"]')
			assert(http:JSONEncode({ 0 / 0 }) == '[{"m":null,"t":"numeric","v":"nan"}]')
			assert(http:JSONEncode({ math.huge }) == '[{"m":null,"t":"numeric","v":"inf"}]')
			assert(http:JSONEncode({ -math.huge }) == '[{"m":null,"t":"numeric","v":"-inf"}]')
			assert(http:JSONEncode({ 1.5, -0.0, 1e300 }) == "[1.5,-0,1e300]")
			local decOk, decErr = pcall(http.JSONDecode, http, "bad_json")
			assert(not decOk and tostring(decErr) == "Can't parse JSON")
			local cyc = {}
			cyc.self = cyc
			local encOk, encErr = pcall(http.JSONEncode, http, cyc)
			assert(not encOk and tostring(encErr) == "tables cannot be cyclic")

			-- ValueBase.Changed fires only on Value
			local iv = Instance.new("IntValue")
			local changedVals = {}
			iv.Changed:Connect(function(v) table.insert(changedVals, v) end)
			iv.Value = 7
			iv.Name = "Renamed"
			iv.Value = 8
			assert(#changedVals == 2 and changedVals[1] == 7 and changedVals[2] == 8)

			-- CollectionService:GetTagged filters to DataModel descendants
			local cs = game:GetService("CollectionService")
			local taggedPart = Instance.new("Part")
			cs:AddTag(taggedPart, "TagScope")
			assert(cs:HasTag(taggedPart, "TagScope") and #cs:GetTagged("TagScope") == 0)
			taggedPart.Parent = workspace
			assert(#cs:GetTagged("TagScope") == 1 and cs:GetTagged("TagScope")[1] == taggedPart)
			taggedPart.Parent = nil
			assert(#cs:GetTagged("TagScope") == 0 and cs:HasTag(taggedPart, "TagScope"))

			-- BindableFunction multi-argument invocation with table + Instance
			local bf = Instance.new("BindableFunction")
			local refFolder = Instance.new("Folder")
			refFolder.Name = "Ref"
			local payload = setmetatable({ [1] = "alpha", [2] = { k = 99 } }, { __tostring = function() return "x" end })
			bf.OnInvoke = function(t, o)
				return t, o
			end
			local rt, ro = bf:Invoke(payload, refFolder)
			assert(rt[1] == "alpha" and rt[2].k == 99 and ro == refFolder)

			-- Animation/constraint/emitter class properties & methods
			local mc = Instance.new("MarkerCurve")
			mc:InsertMarkerAtTime(0.5, "a")
			mc:InsertMarkerAtTime(1.5, "b")
			assert(mc.Length == 2 and #mc:Clone():GetMarkers() == 2)
			local kf = Instance.new("Keyframe")
			kf.Time = 2.5
			local km = Instance.new("KeyframeMarker")
			km.Value = "v1"
			kf:AddMarker(km)
			assert(#kf:Clone():GetMarkers() == 1 and kf:Clone():GetMarkers()[1].Value == "v1")
			local ks = Instance.new("KeyframeSequence")
			ks:AddKeyframe(kf)
			assert(#ks:Clone():GetKeyframes() == 1)
			local rc = Instance.new("RotationCurve")
			assert(rc.Length == 0)
			local rp = Instance.new("RopeConstraint")
			rp.WinchSpeed = 13.5
			assert(rp:Clone().WinchSpeed == 13.5)
			local av = Instance.new("AngularVelocity")
			av.MaxTorque = 33.5
			assert(av:Clone().MaxTorque == 33.5)
			local pe = Instance.new("ParticleEmitter")
			pe.LightEmission = 0.5
			pe:Emit(4)
			pe:Clear()
			local atm = Instance.new("Atmosphere")
			atm.Density = 0.4
			assert(atm:Clone().Density == 0.4)
			local dd = Instance.new("DragDetector")
			dd.MaxDragAngle = 45
			assert(dd:Clone().MaxDragAngle == 45)
			local sm = Instance.new("Smoke")
			sm.Opacity = 0.6
			assert(sm:Clone().Opacity == 0.6)
			local bg = Instance.new("BodyGyro")
			bg.P = 3500
			assert(bg:Clone().P == 3500)
			local sf = Instance.new("ScrollingFrame")
			sf.ScrollBarImageTransparency = 0.5
			assert(sf:Clone().ScrollBarImageTransparency == 0.5)
			local il = Instance.new("ImageLabel")
			il.SliceScale = 2
			assert(il:Clone().SliceScale == 2)
			local ac = Instance.new("AnimationConstraint")
			ac.AngularStrength = 0.5
			assert(ac:Clone().AngularStrength == 0.5)
			local rules = Instance.new("AvatarAbilityRules")
			rules.EnableCrouching = false
			assert(rules:Clone().EnableCrouching == false)

			-- DataType validation & clamping + virtual time stepping
			assert(not pcall(NumberRange.new, 10, 2))
			assert(NumberRange.new(1 + 2^-24, 2).Min == 1)
			assert(not pcall(NumberSequence.new, { NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.8, 2) }))
			local pp = PhysicalProperties.new(-5, -2, -1, -10, -10)
			assert(math.abs(pp.Density - 0.0001) < 1e-6 and pp.Friction == 0 and pp.Elasticity == 0)
			local rcpList = { refFolder }
			local rcp = RaycastParams.new()
			rcp.FilterDescendantsInstances = rcpList
			table.insert(rcpList, taggedPart)
			assert(#rcp.FilterDescendantsInstances == 1)

			-- Stepped / GetServerTimeNow / os.time / AssemblyLinearVelocity across coroutine task.wait
			local done = false
			coroutine.wrap(function()
				local RunService = game:GetService("RunService")
				local steps = 0
				local lastT = nil
				local movedT = false
				local c = RunService.Stepped:Connect(function(t)
					steps += 1
					if lastT ~= nil and t ~= lastT then movedT = true end
					lastT = t
				end)
				local p = Instance.new("Part")
				p.Anchored = false
				p.CanCollide = false
				p.Position = Vector3.new(0, 14000, 0)
				p.Parent = workspace
				p.AssemblyLinearVelocity = Vector3.new(60, 0, 0)
				local a = p.Position
				local t0 = os.time()
				local s0 = workspace:GetServerTimeNow()
				task.wait(1.1)
				c:Disconnect()
				assert(steps > 1 and movedT)
				assert(p.Position.X > a.X + 0.5)
				assert(os.time() > t0)
				assert(workspace:GetServerTimeNow() - s0 > 0.5)
				p:Destroy()
				done = true
			end)()
			task.wait(1.2)
			assert(done)
			print("parity_ok")
		]],
	})
	check(rParity.ok and rParity.rawPrints[1] == "parity_ok", `Roblox parity failed: {tostring(rParity.runtimeError)}`)

	-- 24. traceStdlib under debug.info("[C]", -1) provenance check + client-mode isolation
	local rTrace = runTarget({
		executor = false,
		traceStdlib = true,
		source = [[
			-- Verify no executor globals leak in client mode
			assert(getgenv == nil and hookfunction == nil and newcclosure == nil and writefile == nil)

			-- Host library provenance oracle check across traced stdlib hooks
			local expected = {
				{ string.char, "char" },
				{ string.sub, "sub" },
				{ table.concat, "concat" },
				{ table.unpack, "unpack" },
				{ unpack, "unpack" },
				{ tostring, "tostring" },
				{ tonumber, "tonumber" },
				{ select, "select" },
				{ loadstring, "loadstring" },
				{ debug.info, "info" },
			}
			for _, item in expected do
				local s, l, n, a, v, f = debug.info(item[1], "slnaf")
				assert(s == "[C]", "expected [C], got " .. tostring(s))
				assert(l == -1, "expected -1, got " .. tostring(l))
				assert(n == item[2], "expected name " .. item[2] .. ", got " .. tostring(n))
				assert(a == 0 and v == true)
				assert(rawequal(f, item[1]), "identity mismatch for " .. item[2])
			end

			local function userFn() end
			local us, ul = debug.info(userFn, "sl")
			assert(us ~= "[C]" and type(ul) == "number" and ul > 0)

			assert(table.isfrozen(string) and table.isfrozen(table))

			-- xpcall frame provenance on traced stdlib failure
			local caughtSrc, caughtLine, caughtFn
			local okSub = xpcall(string.sub, function()
				caughtSrc, caughtLine, caughtFn = debug.info(2, "slf")
			end, {} :: any, 1)
			assert(not okSub)
			assert(caughtSrc == "[C]" and caughtLine == -1 and rawequal(caughtFn, string.sub))

			-- Actual stdlib decoding & dynamic chunk logging
			local a = string.char(68, 69, 67, 79, 68, 69, 68)
			local b = table.concat({ "Pl", "ay", "ers" })
			local c = string.sub("prefix_SecretToken_suffix", 8, 18)
			local chunk = assert(loadstring("return 21 * 2"))
			assert(chunk() == 42)
			assert(tonumber("42") == 42 and tostring(42) == "42" and select("#", unpack({ 10, nil, 30 })) == 3)
			print(a, b, c)
		]],
	})
	check(rTrace.ok and rTrace.rawPrints[1] == "DECODED\tPlayers\tSecretToken", `traceStdlib failed: {tostring(rTrace.runtimeError)}`)
	local sawChar = false
	local sawConcat = false
	local sawSub = false
	local sawLoad = false
	for _, ev in rTrace.events do
		if ev.kind == "stdlib" then
			if string.find(ev.text, 'string.char -> "DECODED"', 1, true) then sawChar = true end
			if string.find(ev.text, 'table.concat -> "Players"', 1, true) then sawConcat = true end
			if string.find(ev.text, 'string.sub -> "SecretToken"', 1, true) then sawSub = true end
			if string.find(ev.text, 'loadstring("return 21 * 2")', 1, true) then sawLoad = true end
		end
	end
	check(sawChar and sawConcat and sawSub and sawLoad, "traceStdlib missing expected stdlib decode events")
end

print(`ALL LUAU TESTS PASSED ({passed} checks)`)
