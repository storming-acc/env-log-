--!strict
-- mock.luau: Roblox DataType implementations with real math, equality, and constructor formatting.

local M = {}

local proxyTypes: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
local proxyData: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

M.proxyTypes = proxyTypes

local function makeProxy(typeName: string, data: any, mtTemplate: { [string]: any }): any
	local u = newproxy(true)
	local mt = getmetatable(u) :: { [string]: any }
	for k, v in mtTemplate do
		mt[k] = v
	end
	mt.__type = typeName
	mt.__metatable = "The metatable is locked"
	proxyTypes[u] = typeName
	proxyData[u] = data
	return u
end

function M.getData(val: any, expectedType: string?): any
	if expectedType and proxyTypes[val] ~= expectedType then
		return nil
	end
	return proxyData[val]
end

function M.isType(val: any, typeName: string): boolean
	return proxyTypes[val] == typeName
end

local function fmt(n: number): string
	if n == 0 then
		n = 0
	end
	if n ~= n then
		return "0/0"
	end
	if n == math.huge then
		return "math.huge"
	end
	if n == -math.huge then
		return "-math.huge"
	end
	if n == math.floor(n) and math.abs(n) < 1e15 then
		return string.format("%.0f", n)
	end
	return string.format("%.5g", n)
end

local function fmtReadable(n: number): string
	if n ~= n then
		return "nan"
	end
	if n == 0 then
		n = 0
	end
	if n == math.floor(n) and math.abs(n) < 1e15 then
		return string.format("%.0f", n)
	end
	return string.format("%.6g", n)
end

local function clamp(x: number, lo: number, hi: number): number
	if x < lo then
		return lo
	elseif x > hi then
		return hi
	end
	return x
end

local function roundInt16(n: number): number
	local v = math.floor((tonumber(n) or 0) + 0.5)
	if v > 32767 then
		return 32767
	elseif v < -32768 then
		return -32768
	end
	return v
end

type BCEntry = { num: number, name: string, rgb: { number } }
local BC_ENTRIES: { BCEntry } = {
	{ num = 1, name = "White", rgb = { 242, 243, 243 } },
	{ num = 2, name = "Grey", rgb = { 161, 165, 162 } },
	{ num = 3, name = "Light yellow", rgb = { 249, 233, 153 } },
	{ num = 5, name = "Brick yellow", rgb = { 215, 197, 154 } },
	{ num = 6, name = "Light green (Mint)", rgb = { 194, 218, 184 } },
	{ num = 9, name = "Light reddish violet", rgb = { 232, 186, 200 } },
	{ num = 11, name = "Pastel Blue", rgb = { 128, 187, 219 } },
	{ num = 12, name = "Light orange brown", rgb = { 203, 132, 66 } },
	{ num = 18, name = "Nougat", rgb = { 204, 142, 105 } },
	{ num = 21, name = "Bright red", rgb = { 196, 40, 28 } },
	{ num = 22, name = "Med. reddish violet", rgb = { 196, 112, 160 } },
	{ num = 23, name = "Bright blue", rgb = { 13, 105, 172 } },
	{ num = 24, name = "Bright yellow", rgb = { 245, 205, 48 } },
	{ num = 25, name = "Earth orange", rgb = { 98, 71, 50 } },
	{ num = 26, name = "Black", rgb = { 27, 42, 53 } },
	{ num = 27, name = "Dark grey", rgb = { 109, 110, 108 } },
	{ num = 28, name = "Dark green", rgb = { 40, 127, 71 } },
	{ num = 29, name = "Medium green", rgb = { 161, 196, 140 } },
	{ num = 36, name = "Lig. Yellowich orange", rgb = { 243, 207, 155 } },
	{ num = 37, name = "Bright green", rgb = { 75, 151, 75 } },
	{ num = 38, name = "Dark orange", rgb = { 160, 95, 53 } },
	{ num = 39, name = "Light bluish violet", rgb = { 193, 202, 222 } },
	{ num = 40, name = "Transparent", rgb = { 236, 236, 236 } },
	{ num = 41, name = "Tr. Red", rgb = { 205, 84, 75 } },
	{ num = 42, name = "Tr. Lg blue", rgb = { 193, 223, 240 } },
	{ num = 43, name = "Tr. Blue", rgb = { 123, 182, 232 } },
	{ num = 44, name = "Tr. Yellow", rgb = { 247, 241, 141 } },
	{ num = 45, name = "Light blue", rgb = { 180, 210, 228 } },
	{ num = 47, name = "Tr. Flu. Reddish orange", rgb = { 217, 133, 108 } },
	{ num = 48, name = "Tr. Green", rgb = { 132, 182, 141 } },
	{ num = 49, name = "Tr. Flu. Green", rgb = { 248, 241, 132 } },
	{ num = 50, name = "Phosph. White", rgb = { 236, 232, 222 } },
	{ num = 100, name = "Light red", rgb = { 238, 196, 182 } },
	{ num = 101, name = "Medium red", rgb = { 218, 134, 122 } },
	{ num = 102, name = "Medium blue", rgb = { 110, 153, 202 } },
	{ num = 103, name = "Light grey", rgb = { 199, 193, 183 } },
	{ num = 104, name = "Bright violet", rgb = { 107, 50, 124 } },
	{ num = 105, name = "Br. yellowish orange", rgb = { 226, 155, 64 } },
	{ num = 106, name = "Bright orange", rgb = { 218, 133, 65 } },
	{ num = 107, name = "Bright bluish green", rgb = { 0, 143, 156 } },
	{ num = 108, name = "Earth yellow", rgb = { 104, 92, 67 } },
	{ num = 110, name = "Bright bluish violet", rgb = { 67, 84, 147 } },
	{ num = 111, name = "Tr. Brown", rgb = { 191, 183, 177 } },
	{ num = 112, name = "Medium bluish violet", rgb = { 104, 116, 172 } },
	{ num = 113, name = "Tr. Medi. reddish violet", rgb = { 229, 173, 200 } },
	{ num = 115, name = "Med. yellowish green", rgb = { 199, 210, 60 } },
	{ num = 116, name = "Med. bluish green", rgb = { 85, 165, 175 } },
	{ num = 118, name = "Light bluish green", rgb = { 183, 215, 213 } },
	{ num = 119, name = "Br. yellowish green", rgb = { 164, 189, 71 } },
	{ num = 120, name = "Lig. yellowish green", rgb = { 217, 228, 167 } },
	{ num = 121, name = "Med. yellowish orange", rgb = { 231, 172, 88 } },
	{ num = 123, name = "Br. reddish orange", rgb = { 211, 111, 76 } },
	{ num = 124, name = "Bright reddish violet", rgb = { 146, 57, 120 } },
	{ num = 125, name = "Light orange", rgb = { 234, 184, 146 } },
	{ num = 126, name = "Tr. Bright bluish violet", rgb = { 165, 165, 203 } },
	{ num = 127, name = "Gold", rgb = { 220, 188, 129 } },
	{ num = 128, name = "Dark nougat", rgb = { 174, 122, 89 } },
	{ num = 131, name = "Silver", rgb = { 156, 163, 168 } },
	{ num = 133, name = "Neon orange", rgb = { 213, 115, 61 } },
	{ num = 134, name = "Neon green", rgb = { 216, 221, 86 } },
	{ num = 135, name = "Sand blue", rgb = { 116, 134, 157 } },
	{ num = 136, name = "Sand violet", rgb = { 135, 124, 144 } },
	{ num = 137, name = "Medium orange", rgb = { 224, 152, 100 } },
	{ num = 138, name = "Sand yellow", rgb = { 149, 138, 115 } },
	{ num = 140, name = "Earth blue", rgb = { 32, 58, 86 } },
	{ num = 141, name = "Earth green", rgb = { 39, 70, 45 } },
	{ num = 143, name = "Tr. Flu. Blue", rgb = { 207, 226, 247 } },
	{ num = 145, name = "Sand blue metallic", rgb = { 121, 136, 161 } },
	{ num = 146, name = "Sand violet metallic", rgb = { 149, 142, 163 } },
	{ num = 147, name = "Sand yellow metallic", rgb = { 147, 135, 103 } },
	{ num = 148, name = "Dark grey metallic", rgb = { 87, 88, 87 } },
	{ num = 149, name = "Black metallic", rgb = { 22, 29, 50 } },
	{ num = 150, name = "Light grey metallic", rgb = { 171, 173, 172 } },
	{ num = 151, name = "Sand green", rgb = { 120, 144, 130 } },
	{ num = 153, name = "Sand red", rgb = { 149, 121, 119 } },
	{ num = 154, name = "Dark red", rgb = { 123, 46, 47 } },
	{ num = 157, name = "Tr. Flu. Yellow", rgb = { 255, 246, 123 } },
	{ num = 158, name = "Tr. Flu. Red", rgb = { 225, 164, 194 } },
	{ num = 168, name = "Gun metallic", rgb = { 117, 108, 98 } },
	{ num = 176, name = "Red flip/flop", rgb = { 151, 105, 91 } },
	{ num = 178, name = "Yellow flip/flop", rgb = { 180, 132, 85 } },
	{ num = 179, name = "Silver flip/flop", rgb = { 137, 135, 136 } },
	{ num = 180, name = "Curry", rgb = { 215, 169, 75 } },
	{ num = 190, name = "Fire Yellow", rgb = { 249, 214, 46 } },
	{ num = 191, name = "Flame yellowish orange", rgb = { 232, 171, 45 } },
	{ num = 192, name = "Reddish brown", rgb = { 105, 64, 40 } },
	{ num = 193, name = "Flame reddish orange", rgb = { 207, 96, 36 } },
	{ num = 194, name = "Medium stone grey", rgb = { 163, 162, 165 } },
	{ num = 195, name = "Royal blue", rgb = { 70, 103, 164 } },
	{ num = 196, name = "Dark Royal blue", rgb = { 35, 71, 139 } },
	{ num = 198, name = "Bright reddish lilac", rgb = { 142, 66, 133 } },
	{ num = 199, name = "Dark stone grey", rgb = { 99, 95, 98 } },
	{ num = 200, name = "Lemon metalic", rgb = { 130, 138, 93 } },
	{ num = 208, name = "Light stone grey", rgb = { 229, 228, 223 } },
	{ num = 209, name = "Dark Curry", rgb = { 176, 142, 68 } },
	{ num = 210, name = "Faded green", rgb = { 112, 149, 120 } },
	{ num = 211, name = "Turquoise", rgb = { 121, 181, 181 } },
	{ num = 212, name = "Light Royal blue", rgb = { 159, 195, 233 } },
	{ num = 213, name = "Medium Royal blue", rgb = { 108, 129, 183 } },
	{ num = 216, name = "Rust", rgb = { 143, 76, 42 } },
	{ num = 217, name = "Brown", rgb = { 124, 92, 70 } },
	{ num = 218, name = "Reddish lilac", rgb = { 150, 112, 159 } },
	{ num = 219, name = "Lilac", rgb = { 107, 98, 155 } },
	{ num = 220, name = "Light lilac", rgb = { 167, 169, 206 } },
	{ num = 221, name = "Bright purple", rgb = { 205, 98, 152 } },
	{ num = 222, name = "Light purple", rgb = { 228, 173, 200 } },
	{ num = 223, name = "Light pink", rgb = { 220, 144, 149 } },
	{ num = 224, name = "Light brick yellow", rgb = { 240, 213, 160 } },
	{ num = 225, name = "Warm yellowish orange", rgb = { 235, 184, 127 } },
	{ num = 226, name = "Cool yellow", rgb = { 253, 234, 141 } },
	{ num = 232, name = "Dove blue", rgb = { 125, 187, 221 } },
	{ num = 268, name = "Medium lilac", rgb = { 52, 43, 117 } },
	{ num = 301, name = "Slime green", rgb = { 80, 109, 84 } },
	{ num = 302, name = "Smoky grey", rgb = { 91, 93, 105 } },
	{ num = 303, name = "Dark blue", rgb = { 0, 16, 176 } },
	{ num = 304, name = "Parsley green", rgb = { 44, 101, 29 } },
	{ num = 305, name = "Steel blue", rgb = { 82, 124, 174 } },
	{ num = 306, name = "Storm blue", rgb = { 51, 88, 130 } },
	{ num = 307, name = "Lapis", rgb = { 16, 42, 220 } },
	{ num = 308, name = "Dark indigo", rgb = { 61, 21, 133 } },
	{ num = 309, name = "Sea green", rgb = { 52, 142, 64 } },
	{ num = 310, name = "Shamrock", rgb = { 91, 154, 76 } },
	{ num = 311, name = "Fossil", rgb = { 159, 161, 172 } },
	{ num = 312, name = "Mulberry", rgb = { 89, 34, 89 } },
	{ num = 313, name = "Forest green", rgb = { 31, 128, 29 } },
	{ num = 314, name = "Cadet blue", rgb = { 159, 173, 192 } },
	{ num = 315, name = "Electric blue", rgb = { 9, 137, 207 } },
	{ num = 316, name = "Eggplant", rgb = { 123, 0, 123 } },
	{ num = 317, name = "Moss", rgb = { 124, 156, 107 } },
	{ num = 318, name = "Artichoke", rgb = { 138, 171, 133 } },
	{ num = 319, name = "Sage green", rgb = { 185, 196, 177 } },
	{ num = 320, name = "Ghost grey", rgb = { 202, 203, 209 } },
	{ num = 321, name = "Lilac", rgb = { 167, 94, 155 } },
	{ num = 322, name = "Plum", rgb = { 123, 47, 123 } },
	{ num = 323, name = "Olivine", rgb = { 148, 190, 129 } },
	{ num = 324, name = "Laurel green", rgb = { 168, 189, 153 } },
	{ num = 325, name = "Quill grey", rgb = { 223, 223, 222 } },
	{ num = 327, name = "Crimson", rgb = { 151, 0, 0 } },
	{ num = 328, name = "Mint", rgb = { 177, 229, 166 } },
	{ num = 329, name = "Baby blue", rgb = { 152, 194, 219 } },
	{ num = 330, name = "Carnation pink", rgb = { 255, 152, 220 } },
	{ num = 331, name = "Persimmon", rgb = { 255, 89, 89 } },
	{ num = 332, name = "Maroon", rgb = { 117, 0, 0 } },
	{ num = 333, name = "Gold", rgb = { 239, 184, 56 } },
	{ num = 334, name = "Daisy orange", rgb = { 248, 217, 109 } },
	{ num = 335, name = "Pearl", rgb = { 231, 231, 236 } },
	{ num = 336, name = "Fog", rgb = { 199, 212, 228 } },
	{ num = 337, name = "Salmon", rgb = { 255, 148, 148 } },
	{ num = 338, name = "Terra Cotta", rgb = { 190, 104, 98 } },
	{ num = 339, name = "Cocoa", rgb = { 86, 36, 36 } },
	{ num = 340, name = "Wheat", rgb = { 241, 231, 199 } },
	{ num = 341, name = "Buttermilk", rgb = { 254, 243, 187 } },
	{ num = 342, name = "Mauve", rgb = { 224, 178, 208 } },
	{ num = 343, name = "Sunrise", rgb = { 212, 144, 189 } },
	{ num = 344, name = "Tawny", rgb = { 150, 85, 85 } },
	{ num = 345, name = "Rust", rgb = { 143, 76, 42 } },
	{ num = 346, name = "Cashmere", rgb = { 211, 190, 150 } },
	{ num = 347, name = "Khaki", rgb = { 226, 220, 188 } },
	{ num = 348, name = "Lily white", rgb = { 237, 234, 234 } },
	{ num = 349, name = "Seashell", rgb = { 233, 218, 218 } },
	{ num = 350, name = "Burgundy", rgb = { 136, 62, 62 } },
	{ num = 351, name = "Cork", rgb = { 188, 155, 93 } },
	{ num = 352, name = "Burlap", rgb = { 199, 172, 120 } },
	{ num = 353, name = "Beige", rgb = { 202, 191, 163 } },
	{ num = 354, name = "Oyster", rgb = { 187, 179, 178 } },
	{ num = 355, name = "Pine Cone", rgb = { 108, 88, 75 } },
	{ num = 356, name = "Fawn brown", rgb = { 160, 132, 79 } },
	{ num = 357, name = "Hurricane grey", rgb = { 149, 137, 136 } },
	{ num = 358, name = "Cloudy grey", rgb = { 171, 168, 158 } },
	{ num = 359, name = "Linen", rgb = { 175, 148, 131 } },
	{ num = 360, name = "Copper", rgb = { 150, 103, 102 } },
	{ num = 361, name = "Dirt brown", rgb = { 86, 66, 54 } },
	{ num = 362, name = "Bronze", rgb = { 126, 104, 63 } },
	{ num = 363, name = "Flint", rgb = { 105, 102, 92 } },
	{ num = 364, name = "Dark taupe", rgb = { 90, 76, 66 } },
	{ num = 365, name = "Burnt Sienna", rgb = { 106, 57, 9 } },
	{ num = 1001, name = "Institutional white", rgb = { 248, 248, 248 } },
	{ num = 1002, name = "Mid gray", rgb = { 205, 205, 205 } },
	{ num = 1003, name = "Really black", rgb = { 17, 17, 17 } },
	{ num = 1004, name = "Really red", rgb = { 255, 0, 0 } },
	{ num = 1005, name = "Deep orange", rgb = { 255, 176, 0 } },
	{ num = 1006, name = "Alder", rgb = { 180, 128, 255 } },
	{ num = 1007, name = "Dusty Rose", rgb = { 163, 75, 75 } },
	{ num = 1008, name = "Olive", rgb = { 193, 190, 66 } },
	{ num = 1009, name = "New Yeller", rgb = { 255, 255, 0 } },
	{ num = 1010, name = "Really blue", rgb = { 0, 0, 255 } },
	{ num = 1011, name = "Navy blue", rgb = { 0, 32, 96 } },
	{ num = 1012, name = "Deep blue", rgb = { 33, 84, 185 } },
	{ num = 1013, name = "Cyan", rgb = { 4, 175, 236 } },
	{ num = 1014, name = "CGA brown", rgb = { 170, 85, 0 } },
	{ num = 1015, name = "Magenta", rgb = { 170, 0, 170 } },
	{ num = 1016, name = "Pink", rgb = { 255, 102, 204 } },
	{ num = 1017, name = "Deep orange", rgb = { 255, 175, 0 } },
	{ num = 1018, name = "Teal", rgb = { 18, 238, 212 } },
	{ num = 1019, name = "Toothpaste", rgb = { 0, 255, 255 } },
	{ num = 1020, name = "Lime green", rgb = { 0, 255, 0 } },
	{ num = 1021, name = "Camo", rgb = { 58, 125, 21 } },
	{ num = 1022, name = "Grime", rgb = { 127, 142, 100 } },
	{ num = 1023, name = "Lavender", rgb = { 140, 91, 159 } },
	{ num = 1024, name = "Pastel light blue", rgb = { 175, 221, 255 } },
	{ num = 1025, name = "Pastel orange", rgb = { 255, 201, 201 } },
	{ num = 1026, name = "Pastel violet", rgb = { 177, 167, 255 } },
	{ num = 1027, name = "Pastel blue-green", rgb = { 159, 243, 233 } },
	{ num = 1028, name = "Pastel green", rgb = { 204, 255, 204 } },
	{ num = 1029, name = "Pastel yellow", rgb = { 255, 255, 204 } },
	{ num = 1030, name = "Pastel brown", rgb = { 255, 204, 153 } },
	{ num = 1031, name = "Royal purple", rgb = { 98, 37, 209 } },
	{ num = 1032, name = "Hot pink", rgb = { 255, 0, 191 } },
}

local BC_BY_NUM: { [number]: BCEntry } = {}
local BC_BY_NAME: { [string]: BCEntry } = {}
for _, entry in BC_ENTRIES do
	if not BC_BY_NUM[entry.num] then
		BC_BY_NUM[entry.num] = entry
	end
	if not BC_BY_NAME[entry.name] then
		BC_BY_NAME[entry.name] = entry
	end
end
BC_BY_NAME["Red"] = BC_BY_NAME["Bright red"]
BC_BY_NAME["Blue"] = BC_BY_NAME["Bright blue"]
BC_BY_NAME["Green"] = BC_BY_NAME["Bright green"]
BC_BY_NAME["Yellow"] = BC_BY_NAME["Bright yellow"]
BC_BY_NAME["Dark gray"] = BC_BY_NAME["Dark stone grey"]
BC_BY_NAME["Gray"] = BC_BY_NAME["Medium stone grey"]

-- 128-entry BrickColor.palette(0..127) mapping (index 15 == Camo 1021)
local BC_PALETTE_NUMS: { number } = {
	1, 208, 194, 199, 26, 1003, 1001, 1002,
	21, 1004, 154, 193, 106, 1005, 24, 1021,
	1009, 119, 37, 1020, 28, 1022, 107, 1018,
	1019, 1013, 45, 23, 1012, 1010, 1011, 110,
	104, 1006, 1031, 124, 221, 1015, 1016, 1032,
	330, 337, 331, 327, 332, 338, 339, 344,
	350, 1007, 192, 217, 18, 128, 5, 224,
	346, 347, 353, 352, 351, 356, 362, 360,
	359, 355, 361, 364, 365, 1014, 38, 25,
	12, 105, 121, 123, 125, 133, 137, 180,
	190, 191, 209, 225, 226, 334, 340, 341,
	3, 6, 29, 115, 120, 134, 141, 151,
	210, 301, 304, 309, 310, 313, 317, 318,
	319, 323, 324, 328, 1008, 1028, 102, 116,
	118, 135, 140, 195, 196, 211, 212, 213,
	232, 303, 305, 306, 307, 314, 315, 329,
}

local function daysFromCivil(y: number, m: number, d: number): number
	if m <= 2 then
		y -= 1
	end
	local era = math.floor(y / 400)
	local yoe = y - era * 400
	local doy = math.floor((153 * (m + (if m > 2 then -3 else 9)) + 2) / 5) + d - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

-- ============================================================================
-- Constructor formatting for pseudo-source output
-- ============================================================================
local function isIdentityRot(m: { number }): boolean
	return math.abs(m[4] - 1) < 1e-6 and math.abs(m[5]) < 1e-6 and math.abs(m[6]) < 1e-6
		and math.abs(m[7]) < 1e-6 and math.abs(m[8] - 1) < 1e-6 and math.abs(m[9]) < 1e-6
		and math.abs(m[10]) < 1e-6 and math.abs(m[11]) < 1e-6 and math.abs(m[12] - 1) < 1e-6
end

local CTOR_FORMATTERS: { [string]: (val: any) -> string } = {
	Vector3 = function(v: any): string
		local d = proxyData[v]
		return `Vector3.new({fmt(d.X)}, {fmt(d.Y)}, {fmt(d.Z)})`
	end,
	Vector2 = function(v: any): string
		local d = proxyData[v]
		return `Vector2.new({fmt(d.X)}, {fmt(d.Y)})`
	end,
	Vector3int16 = function(v: any): string
		local d = proxyData[v]
		return `Vector3int16.new({d.X}, {d.Y}, {d.Z})`
	end,
	Vector2int16 = function(v: any): string
		local d = proxyData[v]
		return `Vector2int16.new({d.X}, {d.Y})`
	end,
	Color3 = function(c: any): string
		local d = proxyData[c]
		return `Color3.new({fmt(d.R)}, {fmt(d.G)}, {fmt(d.B)})`
	end,
	BrickColor = function(bc: any): string
		local d = proxyData[bc]
		return string.format("BrickColor.new(%q)", d.Name)
	end,
	UDim = function(u: any): string
		local d = proxyData[u]
		return `UDim.new({fmt(d.Scale)}, {fmt(d.Offset)})`
	end,
	UDim2 = function(u: any): string
		local d = proxyData[u]
		local x, y = proxyData[d.X], proxyData[d.Y]
		return `UDim2.new({fmt(x.Scale)}, {fmt(x.Offset)}, {fmt(y.Scale)}, {fmt(y.Offset)})`
	end,
	CFrame = function(cf: any): string
		local m = proxyData[cf]
		if isIdentityRot(m) then
			return `CFrame.new({fmt(m[1])}, {fmt(m[2])}, {fmt(m[3])})`
		end
		local parts = table.create(12)
		for i = 1, 12 do
			parts[i] = fmt(m[i])
		end
		return `CFrame.new({table.concat(parts, ", ")})`
	end,
	Ray = function(r: any): string
		local d = proxyData[r]
		local o, dir = proxyData[d.Origin], proxyData[d.Direction]
		return `Ray.new(Vector3.new({fmt(o.X)}, {fmt(o.Y)}, {fmt(o.Z)}), Vector3.new({fmt(dir.X)}, {fmt(dir.Y)}, {fmt(dir.Z)}))`
	end,
	Rect = function(r: any): string
		local d = proxyData[r]
		local mn, mx = proxyData[d.Min], proxyData[d.Max]
		return `Rect.new({fmt(mn.X)}, {fmt(mn.Y)}, {fmt(mx.X)}, {fmt(mx.Y)})`
	end,
	NumberRange = function(nr: any): string
		local d = proxyData[nr]
		return `NumberRange.new({fmt(d.Min)}, {fmt(d.Max)})`
	end,
	NumberSequenceKeypoint = function(k: any): string
		local d = proxyData[k]
		return `NumberSequenceKeypoint.new({fmt(d.Time)}, {fmt(d.Value)}, {fmt(d.Envelope)})`
	end,
	NumberSequence = function(ns: any): string
		local kps = proxyData[ns].Keypoints
		local parts = table.create(#kps)
		for i, kp in kps do
			local dk = proxyData[kp]
			parts[i] = `NumberSequenceKeypoint.new({fmt(dk.Time)}, {fmt(dk.Value)}, {fmt(dk.Envelope)})`
		end
		return `NumberSequence.new(\{{table.concat(parts, ", ")}\})`
	end,
	ColorSequenceKeypoint = function(k: any): string
		local d = proxyData[k]
		local dc = proxyData[d.Value]
		return `ColorSequenceKeypoint.new({fmt(d.Time)}, Color3.new({fmt(dc.R)}, {fmt(dc.G)}, {fmt(dc.B)}))`
	end,
	ColorSequence = function(cs: any): string
		local kps = proxyData[cs].Keypoints
		local parts = table.create(#kps)
		for i, kp in kps do
			local dk = proxyData[kp]
			local dc = proxyData[dk.Value]
			parts[i] = `ColorSequenceKeypoint.new({fmt(dk.Time)}, Color3.new({fmt(dc.R)}, {fmt(dc.G)}, {fmt(dc.B)}))`
		end
		return `ColorSequence.new(\{{table.concat(parts, ", ")}\})`
	end,
	Region3 = function(r: any): string
		local d = proxyData[r]
		local p = proxyData[d.CFrame.Position]
		local sz = proxyData[d.Size]
		local mn = `Vector3.new({fmt(p.X - sz.X * 0.5)}, {fmt(p.Y - sz.Y * 0.5)}, {fmt(p.Z - sz.Z * 0.5)})`
		local mx = `Vector3.new({fmt(p.X + sz.X * 0.5)}, {fmt(p.Y + sz.Y * 0.5)}, {fmt(p.Z + sz.Z * 0.5)})`
		return `Region3.new({mn}, {mx})`
	end,
	Region3int16 = function(r: any): string
		local d = proxyData[r]
		local mn, mx = proxyData[d.Min], proxyData[d.Max]
		return `Region3int16.new(Vector3int16.new({mn.X}, {mn.Y}, {mn.Z}), Vector3int16.new({mx.X}, {mx.Y}, {mx.Z}))`
	end,
	TweenInfo = function(ti: any): string
		local d = proxyData[ti]
		local es = if d.EasingStyle ~= nil then tostring(d.EasingStyle) else "Enum.EasingStyle.Quad"
		local ed = if d.EasingDirection ~= nil then tostring(d.EasingDirection) else "Enum.EasingDirection.Out"
		return `TweenInfo.new({fmt(d.Time)}, {es}, {ed}, {fmt(d.RepeatCount)}, {tostring(d.Reverses)}, {fmt(d.DelayTime)})`
	end,
	PhysicalProperties = function(pp: any): string
		local d = proxyData[pp]
		return `PhysicalProperties.new({fmt(d.Density)}, {fmt(d.Friction)}, {fmt(d.Elasticity)}, {fmt(d.FrictionWeight)}, {fmt(d.ElasticityWeight)})`
	end,
	Axes = function(): string return "Axes.new()" end,
	Faces = function(): string return "Faces.new()" end,
	Random = function(): string return "Random.new()" end,
	RaycastParams = function(): string return "RaycastParams.new()" end,
	OverlapParams = function(): string return "OverlapParams.new()" end,
	PathWaypoint = function(pw: any): string
		local d = proxyData[pw]
		local p = proxyData[d.Position]
		local act = if d.Action ~= nil then tostring(d.Action) else "Enum.PathWaypointAction.Walk"
		return `PathWaypoint.new(Vector3.new({fmt(p.X)}, {fmt(p.Y)}, {fmt(p.Z)}), {act})`
	end,
	FloatCurveKey = function(k: any): string
		local d = proxyData[k]
		return `FloatCurveKey.new({fmt(d.Time)}, {fmt(d.Value)})`
	end,
	RotationCurveKey = function(k: any): string
		local d = proxyData[k]
		return `RotationCurveKey.new({fmt(d.Time)}, {M.formatConstructor(d.Value) or "CFrame.new()"})`
	end,
	CatalogSearchParams = function(): string return "CatalogSearchParams.new()" end,
	DockWidgetPluginGuiInfo = function(dg: any): string
		local d = proxyData[dg]
		return `DockWidgetPluginGuiInfo.new({tostring(d.InitialDockState)}, {tostring(d.InitialEnabled)}, {tostring(d.InitialEnabledShouldOverrideRestore)}, {fmt(d.FloatingXSize)}, {fmt(d.FloatingYSize)}, {fmt(d.MinWidth)}, {fmt(d.MinHeight)})`
	end,
	SharedTable = function(): string return "SharedTable.new()" end,
	DateTime = function(dt: any): string
		return `DateTime.fromUnixTimestampMillis({proxyData[dt].ms})`
	end,
	Font = function(f: any): string
		local d = proxyData[f]
		local w = if d.Weight ~= nil then tostring(d.Weight) else "Enum.FontWeight.Regular"
		local s = if d.Style ~= nil then tostring(d.Style) else "Enum.FontStyle.Normal"
		return `Font.new({string.format("%q", d.Family)}, {w}, {s})`
	end,
	Content = function(c: any): string
		local d = proxyData[c]
		if d.Uri and d.Uri ~= "" then
			return `Content.fromUri({string.format("%q", d.Uri)})`
		end
		return "Content.none"
	end,
	Path2DControlPoint = function(p: any): string
		local d = proxyData[p]
		return `Path2DControlPoint.new({M.formatConstructor(d.Position) or "UDim2.new()"})`
	end,
}

function M.formatConstructor(val: any): string?
	local tp = proxyTypes[val]
	if tp then
		local fn = CTOR_FORMATTERS[tp]
		if fn then
			return fn(val)
		end
	end
	return nil
end


function M.create(chargeCallback: ((cost: number) -> ())?, enumLookup: ((string, string) -> any)?): { [string]: any }
	local inst: { [string]: any } = {
		proxyTypes = proxyTypes,
		getData = M.getData,
		isType = M.isType,
		formatConstructor = M.formatConstructor,
	}
	local function charge(cost: number)
		if chargeCallback then
			chargeCallback(cost)
		end
	end

	local function optNum(v: any, fnName: string, idx: number): number
		if v == nil then
			return 0
		end
		if type(v) == "number" then
			return v
		end
		if type(v) == "string" then
			local n = tonumber(v)
			if n ~= nil then
				return n
			end
		end
		error(`invalid argument #{idx} to '{fnName}' (number expected, got {proxyTypes[v] or typeof(v)})`, 0)
	end

	-- ============================================================================
	-- Vector3
	-- ============================================================================
	local Vector3: { [string]: any } = {}
	local v3_mt: { [string]: any } = {}
	local f32Buf = buffer.create(12)
	local vec3Cache: { [string]: any } = setmetatable({}, { __mode = "v" }) :: any

	local function newVec3(x: number, y: number, z: number): any
		charge(5)
		buffer.writef32(f32Buf, 0, x)
		buffer.writef32(f32Buf, 4, y)
		buffer.writef32(f32Buf, 8, z)
		local fx = buffer.readf32(f32Buf, 0)
		local fy = buffer.readf32(f32Buf, 4)
		local fz = buffer.readf32(f32Buf, 8)
		if fx == fx and fy == fy and fz == fz then
			local key = buffer.tostring(f32Buf)
			local cached = vec3Cache[key]
			if cached ~= nil then
				return cached
			end
			local p = makeProxy("Vector3", { X = fx, Y = fy, Z = fz }, v3_mt)
			vec3Cache[key] = p
			return p
		end
		return makeProxy("Vector3", { X = fx, Y = fy, Z = fz }, v3_mt)
	end

	local function checkVec3(v: any, fnName: string): { X: number, Y: number, Z: number }
		local d = proxyTypes[v] == "Vector3" and proxyData[v]
		if not d then
			error(`Vector3 expected in {fnName}, got {proxyTypes[v] or typeof(v)}`, 0)
		end
		return d
	end

	local v3_methods: { [string]: any } = {
		Dot = function(a: any, b: any): number
			local da = checkVec3(a, "Dot")
			local db = checkVec3(b, "Dot")
			return da.X * db.X + da.Y * db.Y + da.Z * db.Z
		end,
		Cross = function(a: any, b: any): any
			local da = checkVec3(a, "Cross")
			local db = checkVec3(b, "Cross")
			return newVec3(
				da.Y * db.Z - da.Z * db.Y,
				da.Z * db.X - da.X * db.Z,
				da.X * db.Y - da.Y * db.X
			)
		end,
		Lerp = function(a: any, b: any, t: number): any
			local da = checkVec3(a, "Lerp")
			local db = checkVec3(b, "Lerp")
			return newVec3(
				da.X + (db.X - da.X) * t,
				da.Y + (db.Y - da.Y) * t,
				da.Z + (db.Z - da.Z) * t
			)
		end,
		FuzzyEq = function(a: any, b: any, eps: number?): boolean
			local da = checkVec3(a, "FuzzyEq")
			local db = checkVec3(b, "FuzzyEq")
			local e = eps or 1e-5
			return math.abs(da.X - db.X) <= e and math.abs(da.Y - db.Y) <= e and math.abs(da.Z - db.Z) <= e
		end,
		Angle = function(a: any, b: any, axis: any?): number
			local da = checkVec3(a, "Angle")
			local db = checkVec3(b, "Angle")
			local ma = math.sqrt(da.X * da.X + da.Y * da.Y + da.Z * da.Z)
			local mb = math.sqrt(db.X * db.X + db.Y * db.Y + db.Z * db.Z)
			if ma == 0 or mb == 0 then
				return 0
			end
			local cosA = clamp((da.X * db.X + da.Y * db.Y + da.Z * db.Z) / (ma * mb), -1, 1)
			local ang = math.acos(cosA)
			if axis ~= nil then
				local dAxis = checkVec3(axis, "Angle")
				local cx = da.Y * db.Z - da.Z * db.Y
				local cy = da.Z * db.X - da.X * db.Z
				local cz = da.X * db.Y - da.Y * db.X
				if cx * dAxis.X + cy * dAxis.Y + cz * dAxis.Z < 0 then
					ang = -ang
				end
			end
			return ang
		end,
		Abs = function(a: any): any
			local da = checkVec3(a, "Abs")
			return newVec3(math.abs(da.X), math.abs(da.Y), math.abs(da.Z))
		end,
		Ceil = function(a: any): any
			local da = checkVec3(a, "Ceil")
			return newVec3(math.ceil(da.X), math.ceil(da.Y), math.ceil(da.Z))
		end,
		Floor = function(a: any): any
			local da = checkVec3(a, "Floor")
			return newVec3(math.floor(da.X), math.floor(da.Y), math.floor(da.Z))
		end,
		Sign = function(a: any): any
			local da = checkVec3(a, "Sign")
			return newVec3(math.sign(da.X), math.sign(da.Y), math.sign(da.Z))
		end,
		Min = function(a: any, ...: any): any
			local da = checkVec3(a, "Min")
			local rx, ry, rz = da.X, da.Y, da.Z
			for i = 1, select("#", ...) do
				local db = checkVec3(select(i, ...), "Min")
				if db.X < rx then rx = db.X end
				if db.Y < ry then ry = db.Y end
				if db.Z < rz then rz = db.Z end
			end
			return newVec3(rx, ry, rz)
		end,
		Max = function(a: any, ...: any): any
			local da = checkVec3(a, "Max")
			local rx, ry, rz = da.X, da.Y, da.Z
			for i = 1, select("#", ...) do
				local db = checkVec3(select(i, ...), "Max")
				if db.X > rx then rx = db.X end
				if db.Y > ry then ry = db.Y end
				if db.Z > rz then rz = db.Z end
			end
			return newVec3(rx, ry, rz)
		end,
	}

	v3_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "X" or k == "x" then return d.X end
		if k == "Y" or k == "y" then return d.Y end
		if k == "Z" or k == "z" then return d.Z end
		if k == "Magnitude" then
			return math.sqrt(d.X * d.X + d.Y * d.Y + d.Z * d.Z)
		end
		if k == "Unit" then
			local m = math.sqrt(d.X * d.X + d.Y * d.Y + d.Z * d.Z)
			if m == 0 then
				return newVec3(0 / 0, 0 / 0, 0 / 0)
			end
			return newVec3(d.X / m, d.Y / m, d.Z / m)
		end
		local m = v3_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of Vector3`, 0)
	end
	v3_mt.__newindex = function(_self: any, k: any)
		error(`{tostring(k)} cannot be assigned to`, 0)
	end
	local function checkVec3Pair(a: any, b: any, op: string): ({ X: number, Y: number, Z: number }, { X: number, Y: number, Z: number })
		local ta = proxyTypes[a] or typeof(a)
		local tb = proxyTypes[b] or typeof(b)
		if ta ~= "Vector3" or tb ~= "Vector3" then
			error(`attempt to perform arithmetic ({op}) on {ta} and {tb}`, 0)
		end
		return proxyData[a], proxyData[b]
	end
	v3_mt.__add = function(a: any, b: any): any
		local da, db = checkVec3Pair(a, b, "add")
		return newVec3(da.X + db.X, da.Y + db.Y, da.Z + db.Z)
	end
	v3_mt.__sub = function(a: any, b: any): any
		local da, db = checkVec3Pair(a, b, "sub")
		return newVec3(da.X - db.X, da.Y - db.Y, da.Z - db.Z)
	end
	v3_mt.__unm = function(a: any): any
		local da = checkVec3(a, "__unm")
		return newVec3(-da.X, -da.Y, -da.Z)
	end
	v3_mt.__mul = function(a: any, b: any): any
		if type(b) == "number" then
			local da = checkVec3(a, "__mul")
			return newVec3(da.X * b, da.Y * b, da.Z * b)
		elseif type(a) == "number" then
			local db = checkVec3(b, "__mul")
			return newVec3(a * db.X, a * db.Y, a * db.Z)
		end
		local da, db = checkVec3Pair(a, b, "mul")
		return newVec3(da.X * db.X, da.Y * db.Y, da.Z * db.Z)
	end
	v3_mt.__div = function(a: any, b: any): any
		if type(b) == "number" then
			local da = checkVec3(a, "__div")
			return newVec3(da.X / b, da.Y / b, da.Z / b)
		elseif type(a) == "number" then
			local db = checkVec3(b, "__div")
			return newVec3(a / db.X, a / db.Y, a / db.Z)
		end
		local da, db = checkVec3Pair(a, b, "div")
		return newVec3(da.X / db.X, da.Y / db.Y, da.Z / db.Z)
	end
	v3_mt.__idiv = function(a: any, b: any): any
		if type(b) == "number" then
			local da = checkVec3(a, "__idiv")
			return newVec3(da.X // b, da.Y // b, da.Z // b)
		elseif type(a) == "number" then
			local db = checkVec3(b, "__idiv")
			return newVec3(a // db.X, a // db.Y, a // db.Z)
		end
		local da, db = checkVec3Pair(a, b, "idiv")
		return newVec3(da.X // db.X, da.Y // db.Y, da.Z // db.Z)
	end
	v3_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Vector3" or proxyTypes[b] ~= "Vector3" then
			return false
		end
		local da, db = proxyData[a], proxyData[b]
		return da.X == db.X and da.Y == db.Y and da.Z == db.Z
	end
	v3_mt.__tostring = function(v: any): string
		local d = proxyData[v]
		return `{fmtReadable(d.X)}, {fmtReadable(d.Y)}, {fmtReadable(d.Z)}`
	end

	function Vector3.new(x: number?, y: number?, z: number?): any
		return newVec3(optNum(x, "new", 1), optNum(y, "new", 2), optNum(z, "new", 3))
	end
	Vector3.zero = newVec3(0, 0, 0)
	Vector3.one = newVec3(1, 1, 1)
	Vector3.xAxis = newVec3(1, 0, 0)
	Vector3.yAxis = newVec3(0, 1, 0)
	Vector3.zAxis = newVec3(0, 0, 1)

	local NORMAL_ID_VECTORS: { [any]: { number } } = {
		Right = { 1, 0, 0 },
		Top = { 0, 1, 0 },
		Back = { 0, 0, 1 },
		Left = { -1, 0, 0 },
		Bottom = { 0, -1, 0 },
		Front = { 0, 0, -1 },
		[0] = { 1, 0, 0 },
		[1] = { 0, 1, 0 },
		[2] = { 0, 0, 1 },
		[3] = { -1, 0, 0 },
		[4] = { 0, -1, 0 },
		[5] = { 0, 0, -1 },
	}

	function Vector3.FromNormalId(normalId: any): any
		local key = if type(normalId) == "number"
			then normalId
			elseif proxyTypes[normalId] == "EnumItem" then normalId.Name
			else tostring(normalId)
		local v = NORMAL_ID_VECTORS[key] or { 0, 0, 0 }
		return newVec3(v[1], v[2], v[3])
	end

	function Vector3.FromAxis(axis: any): any
		local name = if proxyTypes[axis] == "EnumItem" then axis.Name else tostring(axis)
		if name == "X" or axis == 0 then
			return newVec3(1, 0, 0)
		elseif name == "Y" or axis == 1 then
			return newVec3(0, 1, 0)
		elseif name == "Z" or axis == 2 then
			return newVec3(0, 0, 1)
		end
		return newVec3(0, 0, 0)
	end

	local vectorLib = table.freeze({
		zero = Vector3.zero,
		one = Vector3.one,
		create = function(x: number?, y: number?, z: number?): any
			return newVec3(optNum(x, "create", 1), optNum(y, "create", 2), optNum(z, "create", 3))
		end,
		magnitude = function(v: any): number
			local d = checkVec3(v, "vector.magnitude")
			return math.sqrt(d.X * d.X + d.Y * d.Y + d.Z * d.Z)
		end,
		normalize = function(v: any): any
			local d = checkVec3(v, "vector.normalize")
			local m = math.sqrt(d.X * d.X + d.Y * d.Y + d.Z * d.Z)
			if m == 0 then
				return newVec3(0 / 0, 0 / 0, 0 / 0)
			end
			return newVec3(d.X / m, d.Y / m, d.Z / m)
		end,
		dot = function(a: any, b: any): number
			local da = checkVec3(a, "vector.dot")
			local db = checkVec3(b, "vector.dot")
			return da.X * db.X + da.Y * db.Y + da.Z * db.Z
		end,
		cross = function(a: any, b: any): any
			local da = checkVec3(a, "vector.cross")
			local db = checkVec3(b, "vector.cross")
			return newVec3(
				da.Y * db.Z - da.Z * db.Y,
				da.Z * db.X - da.X * db.Z,
				da.X * db.Y - da.Y * db.X
			)
		end,
		abs = function(v: any): any
			local d = checkVec3(v, "vector.abs")
			return newVec3(math.abs(d.X), math.abs(d.Y), math.abs(d.Z))
		end,
		ceil = function(v: any): any
			local d = checkVec3(v, "vector.ceil")
			return newVec3(math.ceil(d.X), math.ceil(d.Y), math.ceil(d.Z))
		end,
		floor = function(v: any): any
			local d = checkVec3(v, "vector.floor")
			return newVec3(math.floor(d.X), math.floor(d.Y), math.floor(d.Z))
		end,
		sign = function(v: any): any
			local d = checkVec3(v, "vector.sign")
			return newVec3(math.sign(d.X), math.sign(d.Y), math.sign(d.Z))
		end,
		clamp = function(v: any, mn: any, mx: any): any
			local d = checkVec3(v, "vector.clamp")
			local dmn = checkVec3(mn, "vector.clamp")
			local dmx = checkVec3(mx, "vector.clamp")
			return newVec3(clamp(d.X, dmn.X, dmx.X), clamp(d.Y, dmn.Y, dmx.Y), clamp(d.Z, dmn.Z, dmx.Z))
		end,
		min = v3_methods.Min,
		max = v3_methods.Max,
		angle = v3_methods.Angle,
		lerp = v3_methods.Lerp,
	})

	-- ============================================================================
	-- Vector2
	-- ============================================================================
	local Vector2: { [string]: any } = {}
	local v2_mt: { [string]: any } = {}

	local function newVec2(x: number, y: number): any
		charge(5)
		if x == 0 then x = 0 end
		if y == 0 then y = 0 end
		return makeProxy("Vector2", { X = x, Y = y }, v2_mt)
	end

	local function checkVec2(v: any, fnName: string): { X: number, Y: number }
		local d = proxyTypes[v] == "Vector2" and proxyData[v]
		if not d then
			error(`Vector2 expected in {fnName}, got {proxyTypes[v] or typeof(v)}`, 0)
		end
		return d
	end

	local v2_methods: { [string]: any } = {
		Dot = function(a: any, b: any): number
			local da, db = checkVec2(a, "Dot"), checkVec2(b, "Dot")
			return da.X * db.X + da.Y * db.Y
		end,
		Cross = function(a: any, b: any): number
			local da, db = checkVec2(a, "Cross"), checkVec2(b, "Cross")
			return da.X * db.Y - da.Y * db.X
		end,
		Lerp = function(a: any, b: any, t: number): any
			local da, db = checkVec2(a, "Lerp"), checkVec2(b, "Lerp")
			return newVec2(da.X + (db.X - da.X) * t, da.Y + (db.Y - da.Y) * t)
		end,
		FuzzyEq = function(a: any, b: any, eps: number?): boolean
			local da, db = checkVec2(a, "FuzzyEq"), checkVec2(b, "FuzzyEq")
			local e = eps or 1e-5
			return math.abs(da.X - db.X) <= e and math.abs(da.Y - db.Y) <= e
		end,
		Angle = function(a: any, b: any, isSigned: boolean?): number
			local da, db = checkVec2(a, "Angle"), checkVec2(b, "Angle")
			local ma = math.sqrt(da.X * da.X + da.Y * da.Y)
			local mb = math.sqrt(db.X * db.X + db.Y * db.Y)
			if ma == 0 or mb == 0 then
				return 0
			end
			local cosA = clamp((da.X * db.X + da.Y * db.Y) / (ma * mb), -1, 1)
			local ang = math.acos(cosA)
			if isSigned and (da.X * db.Y - da.Y * db.X) < 0 then
				ang = -ang
			end
			return ang
		end,
		Abs = function(a: any): any
			local da = checkVec2(a, "Abs")
			return newVec2(math.abs(da.X), math.abs(da.Y))
		end,
		Ceil = function(a: any): any
			local da = checkVec2(a, "Ceil")
			return newVec2(math.ceil(da.X), math.ceil(da.Y))
		end,
		Floor = function(a: any): any
			local da = checkVec2(a, "Floor")
			return newVec2(math.floor(da.X), math.floor(da.Y))
		end,
		Sign = function(a: any): any
			local da = checkVec2(a, "Sign")
			return newVec2(math.sign(da.X), math.sign(da.Y))
		end,
		Min = function(a: any, ...: any): any
			local da = checkVec2(a, "Min")
			local rx, ry = da.X, da.Y
			for i = 1, select("#", ...) do
				local db = checkVec2(select(i, ...), "Min")
				if db.X < rx then rx = db.X end
				if db.Y < ry then ry = db.Y end
			end
			return newVec2(rx, ry)
		end,
		Max = function(a: any, ...: any): any
			local da = checkVec2(a, "Max")
			local rx, ry = da.X, da.Y
			for i = 1, select("#", ...) do
				local db = checkVec2(select(i, ...), "Max")
				if db.X > rx then rx = db.X end
				if db.Y > ry then ry = db.Y end
			end
			return newVec2(rx, ry)
		end,
	}

	v2_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "X" then return d.X end
		if k == "Y" then return d.Y end
		if k == "Magnitude" then
			return math.sqrt(d.X * d.X + d.Y * d.Y)
		end
		if k == "Unit" then
			local m = math.sqrt(d.X * d.X + d.Y * d.Y)
			if m == 0 then
				return newVec2(0, 0)
			end
			return newVec2(d.X / m, d.Y / m)
		end
		local m = v2_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of Vector2`, 0)
	end
	v2_mt.__newindex = function(_self: any, k: any)
		error(`{tostring(k)} cannot be assigned to`, 0)
	end
	v2_mt.__add = function(a: any, b: any): any
		local da, db = checkVec2(a, "__add"), checkVec2(b, "__add")
		return newVec2(da.X + db.X, da.Y + db.Y)
	end
	v2_mt.__sub = function(a: any, b: any): any
		local da, db = checkVec2(a, "__sub"), checkVec2(b, "__sub")
		return newVec2(da.X - db.X, da.Y - db.Y)
	end
	v2_mt.__unm = function(a: any): any
		local da = checkVec2(a, "__unm")
		return newVec2(-da.X, -da.Y)
	end
	v2_mt.__mul = function(a: any, b: any): any
		if type(b) == "number" then
			local da = checkVec2(a, "__mul")
			return newVec2(da.X * b, da.Y * b)
		elseif type(a) == "number" then
			local db = checkVec2(b, "__mul")
			return newVec2(a * db.X, a * db.Y)
		end
		local da, db = checkVec2(a, "__mul"), checkVec2(b, "__mul")
		return newVec2(da.X * db.X, da.Y * db.Y)
	end
	v2_mt.__div = function(a: any, b: any): any
		if type(b) == "number" then
			local da = checkVec2(a, "__div")
			return newVec2(da.X / b, da.Y / b)
		elseif type(a) == "number" then
			local db = checkVec2(b, "__div")
			return newVec2(a / db.X, a / db.Y)
		end
		local da, db = checkVec2(a, "__div"), checkVec2(b, "__div")
		return newVec2(da.X / db.X, da.Y / db.Y)
	end
	v2_mt.__idiv = function(a: any, b: any): any
		if type(b) == "number" then
			local da = checkVec2(a, "__idiv")
			return newVec2(da.X // b, da.Y // b)
		elseif type(a) == "number" then
			local db = checkVec2(b, "__idiv")
			return newVec2(a // db.X, a // db.Y)
		end
		local da, db = checkVec2(a, "__idiv"), checkVec2(b, "__idiv")
		return newVec2(da.X // db.X, da.Y // db.Y)
	end
	v2_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Vector2" or proxyTypes[b] ~= "Vector2" then
			return false
		end
		local da, db = proxyData[a], proxyData[b]
		return da.X == db.X and da.Y == db.Y
	end
	v2_mt.__tostring = function(v: any): string
		local d = proxyData[v]
		return `{fmtReadable(d.X)}, {fmtReadable(d.Y)}`
	end

	function Vector2.new(x: number?, y: number?): any
		return newVec2(optNum(x, "new", 1), optNum(y, "new", 2))
	end
	Vector2.zero = newVec2(0, 0)
	Vector2.one = newVec2(1, 1)
	Vector2.xAxis = newVec2(1, 0)
	Vector2.yAxis = newVec2(0, 1)

	-- ============================================================================
	-- Vector3int16 / Vector2int16
	-- ============================================================================
	local Vector3int16: { [string]: any } = {}
	local v3i_mt: { [string]: any } = {}
	local function newVec3i(x: number, y: number, z: number): any
		charge(5)
		return makeProxy("Vector3int16", { X = roundInt16(x), Y = roundInt16(y), Z = roundInt16(z) }, v3i_mt)
	end
	v3i_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "X" or k == "Y" or k == "Z" then return d[k] end
		error(`{tostring(k)} is not a valid member of Vector3int16`, 0)
	end
	v3i_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	v3i_mt.__add = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		return newVec3i(da.X + db.X, da.Y + db.Y, da.Z + db.Z)
	end
	v3i_mt.__sub = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		return newVec3i(da.X - db.X, da.Y - db.Y, da.Z - db.Z)
	end
	v3i_mt.__unm = function(a: any): any
		local da = proxyData[a]
		return newVec3i(-da.X, -da.Y, -da.Z)
	end
	v3i_mt.__mul = function(a: any, b: any): any
		if type(a) == "number" and proxyTypes[b] == "Vector3int16" then
			local db = proxyData[b]
			return newVec3i(a * db.X, a * db.Y, a * db.Z)
		elseif proxyTypes[a] == "Vector3int16" and type(b) == "number" then
			local da = proxyData[a]
			return newVec3i(da.X * b, da.Y * b, da.Z * b)
		elseif proxyTypes[a] == "Vector3int16" and proxyTypes[b] == "Vector3int16" then
			local da, db = proxyData[a], proxyData[b]
			return newVec3i(da.X * db.X, da.Y * db.Y, da.Z * db.Z)
		end
		error("attempt to perform arithmetic (mul) on Vector3int16", 0)
	end
	v3i_mt.__div = function(a: any, b: any): any
		if proxyTypes[a] == "Vector3int16" and type(b) == "number" then
			local da = proxyData[a]
			return newVec3i(da.X / b, da.Y / b, da.Z / b)
		elseif proxyTypes[a] == "Vector3int16" and proxyTypes[b] == "Vector3int16" then
			local da, db = proxyData[a], proxyData[b]
			return newVec3i(da.X / db.X, da.Y / db.Y, da.Z / db.Z)
		end
		error("attempt to perform arithmetic (div) on Vector3int16", 0)
	end
	v3i_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Vector3int16" or proxyTypes[b] ~= "Vector3int16" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.X == db.X and da.Y == db.Y and da.Z == db.Z
	end
	v3i_mt.__tostring = function(v: any): string
		local d = proxyData[v]
		return `{d.X}, {d.Y}, {d.Z}`
	end
	function Vector3int16.new(x: number?, y: number?, z: number?): any
		return newVec3i(optNum(x, "new", 1), optNum(y, "new", 2), optNum(z, "new", 3))
	end

	local Vector2int16: { [string]: any } = {}
	local v2i_mt: { [string]: any } = {}
	local function newVec2i(x: number, y: number): any
		charge(5)
		return makeProxy("Vector2int16", { X = roundInt16(x), Y = roundInt16(y) }, v2i_mt)
	end
	v2i_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "X" or k == "Y" then return d[k] end
		error(`{tostring(k)} is not a valid member of Vector2int16`, 0)
	end
	v2i_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	v2i_mt.__add = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		return newVec2i(da.X + db.X, da.Y + db.Y)
	end
	v2i_mt.__sub = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		return newVec2i(da.X - db.X, da.Y - db.Y)
	end
	v2i_mt.__unm = function(a: any): any
		local da = proxyData[a]
		return newVec2i(-da.X, -da.Y)
	end
	v2i_mt.__mul = function(a: any, b: any): any
		if type(a) == "number" and proxyTypes[b] == "Vector2int16" then
			local db = proxyData[b]
			return newVec2i(a * db.X, a * db.Y)
		elseif proxyTypes[a] == "Vector2int16" and type(b) == "number" then
			local da = proxyData[a]
			return newVec2i(da.X * b, da.Y * b)
		elseif proxyTypes[a] == "Vector2int16" and proxyTypes[b] == "Vector2int16" then
			local da, db = proxyData[a], proxyData[b]
			return newVec2i(da.X * db.X, da.Y * db.Y)
		end
		error("attempt to perform arithmetic (mul) on Vector2int16", 0)
	end
	v2i_mt.__div = function(a: any, b: any): any
		if proxyTypes[a] == "Vector2int16" and type(b) == "number" then
			local da = proxyData[a]
			return newVec2i(da.X / b, da.Y / b)
		elseif proxyTypes[a] == "Vector2int16" and proxyTypes[b] == "Vector2int16" then
			local da, db = proxyData[a], proxyData[b]
			return newVec2i(da.X / db.X, da.Y / db.Y)
		end
		error("attempt to perform arithmetic (div) on Vector2int16", 0)
	end
	v2i_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Vector2int16" or proxyTypes[b] ~= "Vector2int16" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.X == db.X and da.Y == db.Y
	end
	v2i_mt.__tostring = function(v: any): string
		local d = proxyData[v]
		return `{d.X}, {d.Y}`
	end
	function Vector2int16.new(x: number?, y: number?): any
		return newVec2i(optNum(x, "new", 1), optNum(y, "new", 2))
	end

	-- ============================================================================
	-- Color3
	-- ============================================================================
	local Color3: { [string]: any } = {}
	local c3_mt: { [string]: any } = {}

	local function newColor3(r: number, g: number, b: number): any
		charge(5)
		return makeProxy("Color3", { R = r, G = g, B = b }, c3_mt)
	end

	local c3_methods: { [string]: any } = {
		Lerp = function(a: any, b: any, t: number): any
			local da, db = proxyData[a], proxyData[b]
			return newColor3(
				da.R + (db.R - da.R) * t,
				da.G + (db.G - da.G) * t,
				da.B + (db.B - da.B) * t
			)
		end,
		ToHSV = function(c: any): (number, number, number)
			local dc = proxyData[c]
			local r, g, b = dc.R, dc.G, dc.B
			local mx = math.max(r, g, b)
			local mn = math.min(r, g, b)
			local d = mx - mn
			local h = 0
			local s = if mx ~= 0 then d / mx else 0
			local v = mx
			if d ~= 0 then
				if mx == r then
					h = ((g - b) / d) % 6
				elseif mx == g then
					h = (b - r) / d + 2
				else
					h = (r - g) / d + 4
				end
				h /= 6
			end
			return h, s, v
		end,
		ToHex = function(c: any): string
			local dc = proxyData[c]
			local r = math.floor(clamp(dc.R, 0, 1) * 255 + 0.5)
			local g = math.floor(clamp(dc.G, 0, 1) * 255 + 0.5)
			local b = math.floor(clamp(dc.B, 0, 1) * 255 + 0.5)
			return string.format("%02x%02x%02x", r, g, b)
		end,
	}
	c3_methods.toHSV = c3_methods.ToHSV

	c3_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "R" or k == "G" or k == "B" then
			return d[k]
		end
		local m = c3_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of Color3`, 0)
	end
	c3_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	c3_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Color3" or proxyTypes[b] ~= "Color3" then return false end
		local da, db = proxyData[a], proxyData[b]
		return math.abs(da.R - db.R) < 1e-6 and math.abs(da.G - db.G) < 1e-6 and math.abs(da.B - db.B) < 1e-6
	end
	c3_mt.__tostring = function(c: any): string
		local d = proxyData[c]
		return `{fmtReadable(d.R)}, {fmtReadable(d.G)}, {fmtReadable(d.B)}`
	end

	function Color3.ToHSV(c: any): (number, number, number)
		if proxyTypes[c] ~= "Color3" then
			error(`invalid argument #1 to 'ToHSV' (Color3 expected, got {proxyTypes[c] or typeof(c)})`, 0)
		end
		return c3_methods.ToHSV(c)
	end
	Color3.toHSV = Color3.ToHSV

	function Color3.new(r: number?, g: number?, b: number?): any
		return newColor3(optNum(r, "new", 1), optNum(g, "new", 2), optNum(b, "new", 3))
	end

	function Color3.fromRGB(r: number?, g: number?, b: number?): any
		return newColor3(optNum(r, "fromRGB", 1) / 255, optNum(g, "fromRGB", 2) / 255, optNum(b, "fromRGB", 3) / 255)
	end

	function Color3.fromHSV(h: number?, s: number?, v: number?): any
		local hh = optNum(h, "fromHSV", 1) % 1
		local ss = clamp(optNum(s, "fromHSV", 2), 0, 1)
		local vv = optNum(v, "fromHSV", 3)
		local i = math.floor(hh * 6)
		local f = hh * 6 - i
		local p, q, t = vv * (1 - ss), vv * (1 - f * ss), vv * (1 - (1 - f) * ss)
		i = i % 6
		local r, g, b
		if i == 0 then
			r, g, b = vv, t, p
		elseif i == 1 then
			r, g, b = q, vv, p
		elseif i == 2 then
			r, g, b = p, vv, t
		elseif i == 3 then
			r, g, b = p, q, vv
		elseif i == 4 then
			r, g, b = t, p, vv
		else
			r, g, b = vv, p, q
		end
		return newColor3(r, g, b)
	end

	function Color3.fromHex(hex: string): any
		local s = string.gsub(tostring(hex), "^#", "")
		if #s == 3 then
			local r = tonumber(string.sub(s, 1, 1), 16) or 0
			local g = tonumber(string.sub(s, 2, 2), 16) or 0
			local b = tonumber(string.sub(s, 3, 3), 16) or 0
			return newColor3((r * 17) / 255, (g * 17) / 255, (b * 17) / 255)
		end
		local r = tonumber(string.sub(s, 1, 2), 16) or 0
		local g = tonumber(string.sub(s, 3, 4), 16) or 0
		local b = tonumber(string.sub(s, 5, 6), 16) or 0
		return newColor3(r / 255, g / 255, b / 255)
	end

	-- ============================================================================
	-- BrickColor
	-- ============================================================================
	local BrickColor: { [string]: any } = {}
	local bc_mt: { [string]: any } = {}


	local function newBrickColor(num: number, name: string, color: any): any
		charge(5)
		return makeProxy("BrickColor", { Number = num, Name = name, Color = color }, bc_mt)
	end

	bc_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Number" then return d.Number end
		if k == "Name" then return d.Name end
		if k == "Color" then return d.Color end
		local dc = proxyData[d.Color]
		if k == "r" then return dc.R end
		if k == "g" then return dc.G end
		if k == "b" then return dc.B end
		error(`{tostring(k)} is not a valid member of BrickColor`, 0)
	end
	bc_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	bc_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "BrickColor" or proxyTypes[b] ~= "BrickColor" then return false end
		return proxyData[a].Number == proxyData[b].Number
	end
	bc_mt.__tostring = function(bc: any): string
		return proxyData[bc].Name
	end

	local function nearestBrickColor(r: number, g: number, b: number): BCEntry
		local best = BC_ENTRIES[1]
		local bestDist = math.huge
		for _, entry in BC_ENTRIES do
			local dr = r - entry.rgb[1] / 255
			local dg = g - entry.rgb[2] / 255
			local db = b - entry.rgb[3] / 255
			local dist = dr * dr + dg * dg + db * db
			if dist < bestDist then
				bestDist = dist
				best = entry
			end
		end
		return best
	end

	function BrickColor.new(a: any, g: number?, b: number?): any
		if type(a) == "number" and g ~= nil and b ~= nil then
			local entry = nearestBrickColor(a, g, b)
			return newBrickColor(entry.num, entry.name, newColor3(entry.rgb[1] / 255, entry.rgb[2] / 255, entry.rgb[3] / 255))
		elseif proxyTypes[a] == "Color3" then
			local dc = proxyData[a]
			local entry = nearestBrickColor(dc.R, dc.G, dc.B)
			return newBrickColor(entry.num, entry.name, newColor3(entry.rgb[1] / 255, entry.rgb[2] / 255, entry.rgb[3] / 255))
		elseif type(a) == "string" then
			local entry = BC_BY_NAME[a]
			if entry then
				return newBrickColor(entry.num, entry.name, Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3]))
			end
			return newBrickColor(194, "Medium stone grey", Color3.fromRGB(163, 162, 165))
		elseif type(a) == "number" then
			local entry = BC_BY_NUM[a]
			if entry then
				return newBrickColor(entry.num, entry.name, Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3]))
			end
			return newBrickColor(194, "Medium stone grey", Color3.fromRGB(163, 162, 165))
		elseif a == nil and g == nil and b == nil then
			return newBrickColor(194, "Medium stone grey", Color3.fromRGB(163, 162, 165))
		end
		error(`invalid argument #1 to 'new' (Color3 or number or string expected, got {proxyTypes[a] or typeof(a)})`, 0)
	end

	function BrickColor.palette(idx: number): any
		local raw = tonumber(idx)
		if raw == nil then
			error("invalid argument #1 to 'palette' (number expected)", 0)
		end
		local n = math.floor(raw)
		if n < 0 or n > 127 then
			error(`palette index out of bounds ({n})`, 0)
		end
		local num = BC_PALETTE_NUMS[n + 1]
		local entry = BC_BY_NUM[num] or BC_ENTRIES[1]
		return newBrickColor(entry.num, entry.name, Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3]))
	end
	function BrickColor.random(): any
		local entry = BC_ENTRIES[math.random(1, #BC_ENTRIES)]
		return newBrickColor(entry.num, entry.name, Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3]))
	end
	function BrickColor.Random(): any
		local entry = BC_ENTRIES[math.random(1, #BC_ENTRIES)]
		return newBrickColor(entry.num, entry.name, Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3]))
	end
	function BrickColor.White(): any return BrickColor.new("White") end
	function BrickColor.Gray(): any return BrickColor.new("Medium stone grey") end
	function BrickColor.DarkGray(): any return BrickColor.new("Dark stone grey") end
	function BrickColor.Black(): any return BrickColor.new("Black") end
	function BrickColor.Red(): any return BrickColor.new("Bright red") end
	function BrickColor.Yellow(): any return BrickColor.new("Bright yellow") end
	function BrickColor.Green(): any return BrickColor.new("Bright green") end
	function BrickColor.Blue(): any return BrickColor.new("Bright blue") end

	-- ============================================================================
	-- UDim / UDim2
	-- ============================================================================
	local UDim: { [string]: any } = {}
	local udim_mt: { [string]: any } = {}

	local function newUDim(scale: number, offset: number): any
		charge(5)
		return makeProxy("UDim", { Scale = scale, Offset = offset }, udim_mt)
	end

	udim_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Scale" then return d.Scale end
		if k == "Offset" then return d.Offset end
		error(`{tostring(k)} is not a valid member of UDim`, 0)
	end
	udim_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	udim_mt.__add = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		return newUDim(da.Scale + db.Scale, da.Offset + db.Offset)
	end
	udim_mt.__sub = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		return newUDim(da.Scale - db.Scale, da.Offset - db.Offset)
	end
	udim_mt.__unm = function(a: any): any
		local da = proxyData[a]
		return newUDim(-da.Scale, -da.Offset)
	end
	udim_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "UDim" or proxyTypes[b] ~= "UDim" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Scale == db.Scale and da.Offset == db.Offset
	end
	udim_mt.__tostring = function(u: any): string
		local d = proxyData[u]
		return `{fmtReadable(d.Scale)}, {fmtReadable(d.Offset)}`
	end

	function UDim.new(scale: number?, offset: number?): any
		return newUDim(optNum(scale, "new", 1), optNum(offset, "new", 2))
	end

	local UDim2: { [string]: any } = {}
	local udim2_mt: { [string]: any } = {}

	local function newUDim2(xs: number, xo: number, ys: number, yo: number): any
		charge(5)
		return makeProxy("UDim2", { X = newUDim(xs, xo), Y = newUDim(ys, yo) }, udim2_mt)
	end

	local udim2_methods: { [string]: any } = {
		Lerp = function(a: any, b: any, t: number): any
			local da, db = proxyData[a], proxyData[b]
			local ax, ay = proxyData[da.X], proxyData[da.Y]
			local bx, by = proxyData[db.X], proxyData[db.Y]
			return newUDim2(
				ax.Scale + (bx.Scale - ax.Scale) * t,
				ax.Offset + (bx.Offset - ax.Offset) * t,
				ay.Scale + (by.Scale - ay.Scale) * t,
				ay.Offset + (by.Offset - ay.Offset) * t
			)
		end,
	}

	udim2_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "X" or k == "Width" then return d.X end
		if k == "Y" or k == "Height" then return d.Y end
		local m = udim2_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of UDim2`, 0)
	end
	udim2_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	udim2_mt.__add = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		local ax, ay = proxyData[da.X], proxyData[da.Y]
		local bx, by = proxyData[db.X], proxyData[db.Y]
		return newUDim2(ax.Scale + bx.Scale, ax.Offset + bx.Offset, ay.Scale + by.Scale, ay.Offset + by.Offset)
	end
	udim2_mt.__sub = function(a: any, b: any): any
		local da, db = proxyData[a], proxyData[b]
		local ax, ay = proxyData[da.X], proxyData[da.Y]
		local bx, by = proxyData[db.X], proxyData[db.Y]
		return newUDim2(ax.Scale - bx.Scale, ax.Offset - bx.Offset, ay.Scale - by.Scale, ay.Offset - by.Offset)
	end
	udim2_mt.__unm = function(a: any): any
		local da = proxyData[a]
		local ax, ay = proxyData[da.X], proxyData[da.Y]
		return newUDim2(-ax.Scale, -ax.Offset, -ay.Scale, -ay.Offset)
	end
	udim2_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "UDim2" or proxyTypes[b] ~= "UDim2" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.X == db.X and da.Y == db.Y
	end
	udim2_mt.__tostring = function(u: any): string
		local d = proxyData[u]
		local x, y = proxyData[d.X], proxyData[d.Y]
		return `\{{fmtReadable(x.Scale)}, {fmtReadable(x.Offset)}\}, \{{fmtReadable(y.Scale)}, {fmtReadable(y.Offset)}\}`
	end

	function UDim2.new(xs: any?, xo: any?, ys: number?, yo: number?): any
		if proxyTypes[xs] == "UDim" and proxyTypes[xo] == "UDim" then
			local dx, dy = proxyData[xs], proxyData[xo]
			return newUDim2(dx.Scale, dx.Offset, dy.Scale, dy.Offset)
		end
		return newUDim2(optNum(xs, "new", 1), optNum(xo, "new", 2), optNum(ys, "new", 3), optNum(yo, "new", 4))
	end
	function UDim2.fromScale(xs: number?, ys: number?): any
		return newUDim2(optNum(xs, "fromScale", 1), 0, optNum(ys, "fromScale", 2), 0)
	end
	function UDim2.fromOffset(xo: number?, yo: number?): any
		return newUDim2(0, optNum(xo, "fromOffset", 1), 0, optNum(yo, "fromOffset", 2))
	end

	-- ============================================================================
	-- CFrame
	-- ============================================================================
	local CFrame: { [string]: any } = {}
	local cf_mt: { [string]: any } = {}

	local function newCF(
		x: number, y: number, z: number,
		r00: number, r01: number, r02: number,
		r10: number, r11: number, r12: number,
		r20: number, r21: number, r22: number
	): any
		charge(8)
		return makeProxy("CFrame", { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 }, cf_mt)
	end

	local function checkCF(v: any, fnName: string): { number }
		local d = proxyTypes[v] == "CFrame" and proxyData[v]
		if not d then
			error(`CFrame expected in {fnName}, got {proxyTypes[v] or typeof(v)}`, 0)
		end
		return d
	end

	local function matToQuat(m: { number }): (number, number, number, number)
		local r00, r01, r02 = m[4], m[5], m[6]
		local r10, r11, r12 = m[7], m[8], m[9]
		local r20, r21, r22 = m[10], m[11], m[12]
		local trace = r00 + r11 + r22
		local qx, qy, qz, qw
		if trace > 0 then
			local s = math.sqrt(trace + 1) * 2
			qw = 0.25 * s
			qx = (r21 - r12) / s
			qy = (r02 - r20) / s
			qz = (r10 - r01) / s
		elseif r00 > r11 and r00 > r22 then
			local s = math.sqrt(1 + r00 - r11 - r22) * 2
			qw = (r21 - r12) / s
			qx = 0.25 * s
			qy = (r01 + r10) / s
			qz = (r02 + r20) / s
		elseif r11 > r22 then
			local s = math.sqrt(1 + r11 - r00 - r22) * 2
			qw = (r02 - r20) / s
			qx = (r01 + r10) / s
			qy = 0.25 * s
			qz = (r12 + r21) / s
		else
			local s = math.sqrt(1 + r22 - r00 - r11) * 2
			qw = (r10 - r01) / s
			qx = (r02 + r20) / s
			qy = (r12 + r21) / s
			qz = 0.25 * s
		end
		return qx, qy, qz, qw
	end

	local function quatToCF(x: number, y: number, z: number, qx: number, qy: number, qz: number, qw: number): any
		local mag = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
		if mag == 0 then
			return newCF(x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		qx, qy, qz, qw = qx / mag, qy / mag, qz / mag, qw / mag
		local xx, yy, zz = qx * qx, qy * qy, qz * qz
		local xy, xz, yz = qx * qy, qx * qz, qy * qz
		local wx, wy, wz = qw * qx, qw * qy, qw * qz
		return newCF(
			x, y, z,
			1 - 2 * (yy + zz), 2 * (xy - wz), 2 * (xz + wy),
			2 * (xy + wz), 1 - 2 * (xx + zz), 2 * (yz - wx),
			2 * (xz - wy), 2 * (yz + wx), 1 - 2 * (xx + yy)
		)
	end

	local function cfInverse(m: { number }): any
		local x, y, z = m[1], m[2], m[3]
		local r00, r01, r02 = m[4], m[5], m[6]
		local r10, r11, r12 = m[7], m[8], m[9]
		local r20, r21, r22 = m[10], m[11], m[12]
		local ix = -(x * r00 + y * r10 + z * r20)
		local iy = -(x * r01 + y * r11 + z * r21)
		local iz = -(x * r02 + y * r12 + z * r22)
		return newCF(ix, iy, iz, r00, r10, r20, r01, r11, r21, r02, r12, r22)
	end

	local function cfMul(a: { number }, b: { number }): any
		local nx = a[1] + b[1] * a[4] + b[2] * a[5] + b[3] * a[6]
		local ny = a[2] + b[1] * a[7] + b[2] * a[8] + b[3] * a[9]
		local nz = a[3] + b[1] * a[10] + b[2] * a[11] + b[3] * a[12]
		return newCF(
			nx, ny, nz,
			a[4] * b[4] + a[5] * b[7] + a[6] * b[10],
			a[4] * b[5] + a[5] * b[8] + a[6] * b[11],
			a[4] * b[6] + a[5] * b[9] + a[6] * b[12],
			a[7] * b[4] + a[8] * b[7] + a[9] * b[10],
			a[7] * b[5] + a[8] * b[8] + a[9] * b[11],
			a[7] * b[6] + a[8] * b[9] + a[9] * b[12],
			a[10] * b[4] + a[11] * b[7] + a[12] * b[10],
			a[10] * b[5] + a[11] * b[8] + a[12] * b[11],
			a[10] * b[6] + a[11] * b[9] + a[12] * b[12]
		)
	end

	local cf_methods: { [string]: any } = {
		Inverse = function(c: any): any
			return cfInverse(checkCF(c, "Inverse"))
		end,
		Lerp = function(a: any, b: any, t: number): any
			local ma = checkCF(a, "Lerp")
			local mb = checkCF(b, "Lerp")
			local px = ma[1] + (mb[1] - ma[1]) * t
			local py = ma[2] + (mb[2] - ma[2]) * t
			local pz = ma[3] + (mb[3] - ma[3]) * t
			local qx1, qy1, qz1, qw1 = matToQuat(ma)
			local qx2, qy2, qz2, qw2 = matToQuat(mb)
			local dot = qx1 * qx2 + qy1 * qy2 + qz1 * qz2 + qw1 * qw2
			if dot < 0 then
				qx2, qy2, qz2, qw2 = -qx2, -qy2, -qz2, -qw2
				dot = -dot
			end
			if dot > 0.9995 then
				return quatToCF(
					px, py, pz,
					qx1 + (qx2 - qx1) * t,
					qy1 + (qy2 - qy1) * t,
					qz1 + (qz2 - qz1) * t,
					qw1 + (qw2 - qw1) * t
				)
			end
			local theta0 = math.acos(clamp(dot, -1, 1))
			local sin0 = math.sin(theta0)
			local s1 = math.sin((1 - t) * theta0) / sin0
			local s2 = math.sin(t * theta0) / sin0
			return quatToCF(
				px, py, pz,
				s1 * qx1 + s2 * qx2,
				s1 * qy1 + s2 * qy2,
				s1 * qz1 + s2 * qz2,
				s1 * qw1 + s2 * qw2
			)
		end,
		ToWorldSpace = function(c: any, ...: any): ...any
			local mc = checkCF(c, "ToWorldSpace")
			local n = select("#", ...)
			if n <= 1 then
				return cfMul(mc, checkCF((...), "ToWorldSpace"))
			end
			local res = table.create(n)
			for i = 1, n do
				res[i] = cfMul(mc, checkCF(select(i, ...), "ToWorldSpace"))
			end
			return table.unpack(res, 1, n)
		end,
		ToObjectSpace = function(c: any, ...: any): ...any
			local inv = proxyData[cfInverse(checkCF(c, "ToObjectSpace"))]
			local n = select("#", ...)
			if n <= 1 then
				return cfMul(inv, checkCF((...), "ToObjectSpace"))
			end
			local res = table.create(n)
			for i = 1, n do
				res[i] = cfMul(inv, checkCF(select(i, ...), "ToObjectSpace"))
			end
			return table.unpack(res, 1, n)
		end,
		PointToWorldSpace = function(c: any, v: any): any
			local m = checkCF(c, "PointToWorldSpace")
			local dv = checkVec3(v, "PointToWorldSpace")
			return newVec3(
				m[1] + dv.X * m[4] + dv.Y * m[5] + dv.Z * m[6],
				m[2] + dv.X * m[7] + dv.Y * m[8] + dv.Z * m[9],
				m[3] + dv.X * m[10] + dv.Y * m[11] + dv.Z * m[12]
			)
		end,
		PointToObjectSpace = function(c: any, v: any): any
			local m = checkCF(c, "PointToObjectSpace")
			local dv = checkVec3(v, "PointToObjectSpace")
			local dx, dy, dz = dv.X - m[1], dv.Y - m[2], dv.Z - m[3]
			return newVec3(
				dx * m[4] + dy * m[7] + dz * m[10],
				dx * m[5] + dy * m[8] + dz * m[11],
				dx * m[6] + dy * m[9] + dz * m[12]
			)
		end,
		VectorToWorldSpace = function(c: any, v: any): any
			local m = checkCF(c, "VectorToWorldSpace")
			local dv = checkVec3(v, "VectorToWorldSpace")
			return newVec3(
				dv.X * m[4] + dv.Y * m[5] + dv.Z * m[6],
				dv.X * m[7] + dv.Y * m[8] + dv.Z * m[9],
				dv.X * m[10] + dv.Y * m[11] + dv.Z * m[12]
			)
		end,
		VectorToObjectSpace = function(c: any, v: any): any
			local m = checkCF(c, "VectorToObjectSpace")
			local dv = checkVec3(v, "VectorToObjectSpace")
			return newVec3(
				dv.X * m[4] + dv.Y * m[7] + dv.Z * m[10],
				dv.X * m[5] + dv.Y * m[8] + dv.Z * m[11],
				dv.X * m[6] + dv.Y * m[9] + dv.Z * m[12]
			)
		end,
		GetComponents = function(c: any): ...number
			local m = checkCF(c, "GetComponents")
			return m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11], m[12]
		end,
		ToEulerAnglesXYZ = function(c: any): (number, number, number)
			local m = checkCF(c, "ToEulerAnglesXYZ")
			local r00, r01, r02 = m[4], m[5], m[6]
			local r11, r12 = m[8], m[9]
			local r21, r22 = m[11], m[12]
			local ry = math.asin(clamp(r02, -1, 1))
			local rx, rz
			if math.abs(r02) < 0.99999 then
				rx = math.atan2(-r12, r22)
				rz = math.atan2(-r01, r00)
			else
				rx = math.atan2(r21, r11)
				rz = 0
			end
			return rx, ry, rz
		end,
		ToEulerAnglesYXZ = function(c: any): (number, number, number)
			local m = checkCF(c, "ToEulerAnglesYXZ")
			local r00, r02 = m[4], m[6]
			local r10, r11, r12 = m[7], m[8], m[9]
			local r20, r22 = m[10], m[12]
			local rx = math.asin(clamp(-r12, -1, 1))
			local ry, rz
			if math.abs(r12) < 0.99999 then
				ry = math.atan2(r02, r22)
				rz = math.atan2(r10, r11)
			else
				ry = math.atan2(-r20, r00)
				rz = 0
			end
			return rx, ry, rz
		end,
		ToAxisAngle = function(c: any): (any, number)
			local m = checkCF(c, "ToAxisAngle")
			local qx, qy, qz, qw = matToQuat(m)
			local mag = math.sqrt(qx * qx + qy * qy + qz * qz)
			if mag < 1e-6 then
				return newVec3(1, 0, 0), 0
			end
			local angle = 2 * math.atan2(mag, qw)
			return newVec3(qx / mag, qy / mag, qz / mag), angle
		end,
		Orthonormalize = function(c: any): any
			local m = checkCF(c, "Orthonormalize")
			local rx, ry, rz = m[4], m[7], m[10]
			local ux, uy, uz = m[5], m[8], m[11]
			local rMag = math.sqrt(rx * rx + ry * ry + rz * rz)
			if rMag == 0 then
				return newCF(m[1], m[2], m[3], 1, 0, 0, 0, 1, 0, 0, 0, 1)
			end
			rx, ry, rz = rx / rMag, ry / rMag, rz / rMag
			local zx = ry * uz - rz * uy
			local zy = rz * ux - rx * uz
			local zz = rx * uy - ry * ux
			local zMag = math.sqrt(zx * zx + zy * zy + zz * zz)
			if zMag == 0 then
				return newCF(m[1], m[2], m[3], 1, 0, 0, 0, 1, 0, 0, 0, 1)
			end
			zx, zy, zz = zx / zMag, zy / zMag, zz / zMag
			ux = zy * rz - zz * ry
			uy = zz * rx - zx * rz
			uz = zx * ry - zy * rx
			return newCF(m[1], m[2], m[3], rx, ux, zx, ry, uy, zy, rz, uz, zz)
		end,
		FuzzyEq = function(a: any, b: any, eps: number?): boolean
			local ma, mb = checkCF(a, "FuzzyEq"), checkCF(b, "FuzzyEq")
			local e = eps or 1e-5
			for i = 1, 12 do
				if math.abs(ma[i] - mb[i]) > e then
					return false
				end
			end
			return true
		end,
	}
	cf_methods.components = cf_methods.GetComponents
	cf_methods.ToOrientation = cf_methods.ToEulerAnglesYXZ
	cf_methods.ToEulerAngles = function(c: any, order: any?): (number, number, number)
		local name = if proxyTypes[order] == "EnumItem" then order.Name else tostring(order or "XYZ")
		if name == "YXZ" then
			return cf_methods.ToEulerAnglesYXZ(c)
		end
		return cf_methods.ToEulerAnglesXYZ(c)
	end

	cf_mt.__index = function(self: any, k: string): any
		local m = proxyData[self]
		if k == "Position" or k == "p" then return newVec3(m[1], m[2], m[3]) end
		if k == "X" then return m[1] end
		if k == "Y" then return m[2] end
		if k == "Z" then return m[3] end
		if k == "LookVector" then return newVec3(-m[6], -m[9], -m[12]) end
		if k == "RightVector" or k == "XVector" then return newVec3(m[4], m[7], m[10]) end
		if k == "UpVector" or k == "YVector" then return newVec3(m[5], m[8], m[11]) end
		if k == "ZVector" then return newVec3(m[6], m[9], m[12]) end
		if k == "Rotation" then return newCF(0, 0, 0, m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11], m[12]) end
		local fn = cf_methods[k]
		if fn ~= nil then return fn end
		error(`{tostring(k)} is not a valid member of CFrame`, 0)
	end
	cf_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	cf_mt.__mul = function(a: any, b: any): any
		local ma = checkCF(a, "__mul")
		if proxyTypes[b] == "Vector3" then
			local db = proxyData[b]
			return newVec3(
				ma[1] + db.X * ma[4] + db.Y * ma[5] + db.Z * ma[6],
				ma[2] + db.X * ma[7] + db.Y * ma[8] + db.Z * ma[9],
				ma[3] + db.X * ma[10] + db.Y * ma[11] + db.Z * ma[12]
			)
		end
		return cfMul(ma, checkCF(b, "__mul"))
	end
	cf_mt.__add = function(a: any, b: any): any
		local ma = checkCF(a, "__add")
		local db = checkVec3(b, "__add")
		return newCF(ma[1] + db.X, ma[2] + db.Y, ma[3] + db.Z, ma[4], ma[5], ma[6], ma[7], ma[8], ma[9], ma[10], ma[11], ma[12])
	end
	cf_mt.__sub = function(a: any, b: any): any
		local ma = checkCF(a, "__sub")
		local db = checkVec3(b, "__sub")
		return newCF(ma[1] - db.X, ma[2] - db.Y, ma[3] - db.Z, ma[4], ma[5], ma[6], ma[7], ma[8], ma[9], ma[10], ma[11], ma[12])
	end
	cf_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "CFrame" or proxyTypes[b] ~= "CFrame" then return false end
		local ma, mb = proxyData[a], proxyData[b]
		for i = 1, 12 do
			if math.abs(ma[i] - mb[i]) > 1e-6 then
				return false
			end
		end
		return true
	end
	cf_mt.__tostring = function(c: any): string
		local m = proxyData[c]
		local parts = table.create(12)
		for i = 1, 12 do
			parts[i] = fmtReadable(m[i])
		end
		return table.concat(parts, ", ")
	end

	local function makeLookAtCF(eye: { X: number, Y: number, Z: number }, target: { X: number, Y: number, Z: number }, up: { X: number, Y: number, Z: number }?): any
		local fx, fy, fz = target.X - eye.X, target.Y - eye.Y, target.Z - eye.Z
		local fMag = math.sqrt(fx * fx + fy * fy + fz * fz)
		if fMag < 1e-6 then
			return newCF(eye.X, eye.Y, eye.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		local zx, zy, zz = -fx / fMag, -fy / fMag, -fz / fMag
		local ux, uy, uz = if up then up.X else 0, if up then up.Y else 1, if up then up.Z else 0
		local xx = uy * zz - uz * zy
		local xy = uz * zx - ux * zz
		local xz = ux * zy - uy * zx
		local xMag = math.sqrt(xx * xx + xy * xy + xz * xz)
		if xMag < 1e-6 then
			-- Collinear with up: pick fallback up vector
			ux, uy, uz = 0, 0, 1
			xx = uy * zz - uz * zy
			xy = uz * zx - ux * zz
			xz = ux * zy - uy * zx
			xMag = math.sqrt(xx * xx + xy * xy + xz * xz)
			if xMag < 1e-6 then
				ux, uy, uz = 1, 0, 0
				xx = uy * zz - uz * zy
				xy = uz * zx - ux * zz
				xz = ux * zy - uy * zx
				xMag = math.sqrt(xx * xx + xy * xy + xz * xz)
			end
		end
		xx, xy, xz = xx / xMag, xy / xMag, xz / xMag
		local yx = zy * xz - zz * xy
		local yy = zz * xx - zx * xz
		local yz = zx * xy - zy * xx
		return newCF(eye.X, eye.Y, eye.Z, xx, yx, zx, xy, yy, zy, xz, yz, zz)
	end

	function CFrame.new(x: any?, y: any?, z: number?, r00: number?, r01: number?, r02: number?, r10: number?, r11: number?, r12: number?, r20: number?, r21: number?, r22: number?): any
		if proxyTypes[x] == "Vector3" then
			local pos = proxyData[x]
			if proxyTypes[y] == "Vector3" then
				return makeLookAtCF(pos, proxyData[y], nil)
			end
			return newCF(pos.X, pos.Y, pos.Z, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		if x ~= nil and type(x) ~= "number" and (type(x) ~= "string" or tonumber(x) == nil) then
			error(`invalid argument #1 to 'new' (Vector3 expected, got {proxyTypes[x] or typeof(x)})`, 0)
		end
		local px, py, pz = optNum(x, "new", 1), optNum(y, "new", 2), optNum(z, "new", 3)
		if r00 ~= nil and r11 == nil then
			-- 7-argument quaternion form: CFrame.new(x, y, z, qx, qy, qz, qw)
			return quatToCF(px, py, pz, tonumber(r00) or 0, tonumber(r01) or 0, tonumber(r02) or 0, if r10 ~= nil then (tonumber(r10) or 1) else 1)
		end
		if not r00 then
			return newCF(px, py, pz, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		return newCF(
			px, py, pz,
			tonumber(r00) or 1, tonumber(r01) or 0, tonumber(r02) or 0,
			tonumber(r10) or 0, tonumber(r11) or 1, tonumber(r12) or 0,
			tonumber(r20) or 0, tonumber(r21) or 0, tonumber(r22) or 1
		)
	end

	function CFrame.lookAt(at: any, lookAt: any, up: any?): any
		local da = checkVec3(at, "CFrame.lookAt")
		local dl = checkVec3(lookAt, "CFrame.lookAt")
		local du = if up ~= nil then checkVec3(up, "CFrame.lookAt") else nil
		return makeLookAtCF(da, dl, du)
	end

	function CFrame.lookAlong(at: any, direction: any, up: any?): any
		local da = checkVec3(at, "CFrame.lookAlong")
		local dd = checkVec3(direction, "CFrame.lookAlong")
		local du = if up ~= nil then checkVec3(up, "CFrame.lookAlong") else nil
		return makeLookAtCF(da, { X = da.X + dd.X, Y = da.Y + dd.Y, Z = da.Z + dd.Z }, du)
	end

	function CFrame.fromEulerAnglesXYZ(rx: number?, ry: number?, rz: number?): any
		local ax, ay, az = tonumber(rx) or 0, tonumber(ry) or 0, tonumber(rz) or 0
		local cx, sx = math.cos(ax), math.sin(ax)
		local cy, sy = math.cos(ay), math.sin(ay)
		local cz, sz = math.cos(az), math.sin(az)
		return newCF(
			0, 0, 0,
			cy * cz, -cy * sz, sy,
			sx * sy * cz + cx * sz, -sx * sy * sz + cx * cz, -sx * cy,
			-cx * sy * cz + sx * sz, cx * sy * sz + sx * cz, cx * cy
		)
	end
	CFrame.Angles = CFrame.fromEulerAnglesXYZ

	function CFrame.fromEulerAnglesYXZ(rx: number?, ry: number?, rz: number?): any
		local ax, ay, az = tonumber(rx) or 0, tonumber(ry) or 0, tonumber(rz) or 0
		local cx, sx = math.cos(ax), math.sin(ax)
		local cy, sy = math.cos(ay), math.sin(ay)
		local cz, sz = math.cos(az), math.sin(az)
		return newCF(
			0, 0, 0,
			cy * cz + sy * sx * sz, -cy * sz + sy * sx * cz, sy * cx,
			cx * sz, cx * cz, -sx,
			-sy * cz + cy * sx * sz, sy * sz + cy * sx * cz, cy * cx
		)
	end
	CFrame.fromOrientation = CFrame.fromEulerAnglesYXZ

	function CFrame.fromEulerAngles(rx: number?, ry: number?, rz: number?, order: any?): any
		local name = if proxyTypes[order] == "EnumItem" then order.Name else tostring(order or "XYZ")
		if name == "YXZ" then
			return CFrame.fromEulerAnglesYXZ(rx, ry, rz)
		end
		return CFrame.fromEulerAnglesXYZ(rx, ry, rz)
	end

	function CFrame.fromAxisAngle(v: any, r: number?): any
		local dv = checkVec3(v, "CFrame.fromAxisAngle")
		local ang = tonumber(r) or 0
		local mag = math.sqrt(dv.X * dv.X + dv.Y * dv.Y + dv.Z * dv.Z)
		if mag == 0 or ang == 0 then
			return newCF(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		local x, y, z = dv.X / mag, dv.Y / mag, dv.Z / mag
		local c, s = math.cos(ang), math.sin(ang)
		local t = 1 - c
		return newCF(
			0, 0, 0,
			t * x * x + c, t * x * y - s * z, t * x * z + s * y,
			t * x * y + s * z, t * y * y + c, t * y * z - s * x,
			t * x * z - s * y, t * y * z + s * x, t * z * z + c
		)
	end

	function CFrame.fromMatrix(pos: any, vX: any, vY: any, vZ: any?): any
		local dp = checkVec3(pos, "CFrame.fromMatrix")
		local dx = checkVec3(vX, "CFrame.fromMatrix")
		local dy = checkVec3(vY, "CFrame.fromMatrix")
		local dz: { X: number, Y: number, Z: number }
		if vZ ~= nil then
			dz = checkVec3(vZ, "CFrame.fromMatrix")
		else
			local cx = dx.Y * dy.Z - dx.Z * dy.Y
			local cy = dx.Z * dy.X - dx.X * dy.Z
			local cz = dx.X * dy.Y - dx.Y * dy.X
			local cm = math.sqrt(cx * cx + cy * cy + cz * cz)
			if cm > 0 then
				dz = { X = cx / cm, Y = cy / cm, Z = cz / cm }
			else
				dz = { X = 0, Y = 0, Z = 1 }
			end
		end
		return newCF(dp.X, dp.Y, dp.Z, dx.X, dy.X, dz.X, dx.Y, dy.Y, dz.Y, dx.Z, dy.Z, dz.Z)
	end

	function CFrame.fromRotationBetweenVectors(fromVec: any, toVec: any): any
		local da = checkVec3(fromVec, "CFrame.fromRotationBetweenVectors")
		local db = checkVec3(toVec, "CFrame.fromRotationBetweenVectors")
		local ma = math.sqrt(da.X * da.X + da.Y * da.Y + da.Z * da.Z)
		local mb = math.sqrt(db.X * db.X + db.Y * db.Y + db.Z * db.Z)
		if ma == 0 or mb == 0 then
			return newCF(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		local ax, ay, az = da.X / ma, da.Y / ma, da.Z / ma
		local bx, by, bz = db.X / mb, db.Y / mb, db.Z / mb
		local dot = ax * bx + ay * by + az * bz
		if dot > 0.999999 then
			return newCF(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
		end
		if dot < -0.999999 then
			local px, py, pz = 1, 0, 0
			if math.abs(ax) > 0.9 then
				px, py, pz = 0, 1, 0
			end
			local rx = ay * pz - az * py
			local ry = az * px - ax * pz
			local rz = ax * py - ay * px
			return quatToCF(0, 0, 0, rx, ry, rz, 0)
		end
		local cx = ay * bz - az * by
		local cy = az * bx - ax * bz
		local cz = ax * by - ay * bx
		return quatToCF(0, 0, 0, cx, cy, cz, 1 + dot)
	end

	CFrame.identity = newCF(0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)

	-- ============================================================================
	-- Ray / Rect / NumberRange / Sequences / Region3 / TweenInfo / PhysicalProperties
	-- ============================================================================
	local Ray: { [string]: any } = {}
	local ray_mt: { [string]: any } = {}
	local function newRay(origin: any, dir: any): any
		charge(5)
		return makeProxy("Ray", { Origin = origin, Direction = dir }, ray_mt)
	end
	local ray_methods: { [string]: any }
	ray_methods = {
		ClosestPoint = function(r: any, point: any): any
			local dr = proxyData[r]
			local o = checkVec3(dr.Origin, "ClosestPoint")
			local dir = checkVec3(dr.Direction, "ClosestPoint")
			local p = checkVec3(point, "ClosestPoint")
			local dLenSq = dir.X * dir.X + dir.Y * dir.Y + dir.Z * dir.Z
			if dLenSq == 0 then
				return dr.Origin
			end
			local t = ((p.X - o.X) * dir.X + (p.Y - o.Y) * dir.Y + (p.Z - o.Z) * dir.Z) / dLenSq
			if t < 0 then
				t = 0
			end
			return newVec3(o.X + dir.X * t, o.Y + dir.Y * t, o.Z + dir.Z * t)
		end,
		Distance = function(r: any, point: any): number
			local cp = proxyData[ray_methods.ClosestPoint(r, point)]
			local p = checkVec3(point, "Distance")
			local dx, dy, dz = p.X - cp.X, p.Y - cp.Y, p.Z - cp.Z
			return math.sqrt(dx * dx + dy * dy + dz * dz)
		end,
	}
	ray_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Origin" or k == "Direction" then return d[k] end
		if k == "Unit" then return newRay(d.Origin, d.Direction.Unit) end
		local m = ray_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of Ray`, 0)
	end
	ray_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	ray_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Ray" or proxyTypes[b] ~= "Ray" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Origin == db.Origin and da.Direction == db.Direction
	end
	ray_mt.__tostring = function(r: any): string
		local d = proxyData[r]
		return `\{{tostring(d.Origin)}\}, \{{tostring(d.Direction)}\}`
	end
	function Ray.new(origin: any, direction: any): any
		checkVec3(origin, "Ray.new")
		checkVec3(direction, "Ray.new")
		return newRay(origin, direction)
	end

	local Rect: { [string]: any } = {}
	local rect_mt: { [string]: any } = {}
	local function newRect(minV: any, maxV: any): any
		charge(5)
		local dmin, dmax = proxyData[minV], proxyData[maxV]
		return makeProxy("Rect", {
			Min = minV,
			Max = maxV,
			Width = dmax.X - dmin.X,
			Height = dmax.Y - dmin.Y,
		}, rect_mt)
	end
	rect_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Min" or k == "Max" or k == "Width" or k == "Height" then return d[k] end
		error(`{tostring(k)} is not a valid member of Rect`, 0)
	end
	rect_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	rect_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Rect" or proxyTypes[b] ~= "Rect" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Min == db.Min and da.Max == db.Max
	end
	rect_mt.__tostring = function(r: any): string
		local d = proxyData[r]
		return `{tostring(d.Min)}, {tostring(d.Max)}`
	end
	function Rect.new(a: any, b: any, c: number?, d: number?): any
		if proxyTypes[a] == "Vector2" then
			checkVec2(b, "Rect.new")
			return newRect(a, b)
		end
		return newRect(Vector2.new(a, b), Vector2.new(c, d))
	end

	local nrF32Buf = buffer.create(4)
	local function roundNRFloat32(x: number): number
		buffer.writef32(nrF32Buf, 0, x)
		return buffer.readf32(nrF32Buf, 0)
	end

	local NumberRange: { [string]: any } = {}
	local nr_mt: { [string]: any } = {}
	local function newNR(mn: number, mx: number): any
		charge(5)
		return makeProxy("NumberRange", { Min = roundNRFloat32(mn), Max = roundNRFloat32(mx) }, nr_mt)
	end
	nr_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Min" or k == "Max" then return d[k] end
		error(`{tostring(k)} is not a valid member of NumberRange`, 0)
	end
	nr_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	nr_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "NumberRange" or proxyTypes[b] ~= "NumberRange" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Min == db.Min and da.Max == db.Max
	end
	nr_mt.__tostring = function(nr: any): string
		local d = proxyData[nr]
		return `{fmtReadable(d.Min)} {fmtReadable(d.Max)} `
	end
	function NumberRange.new(minV: number, maxV: number?): any
		if minV == nil or (type(minV) ~= "number" and (type(minV) ~= "string" or tonumber(minV) == nil)) then
			error(`invalid argument #1 to 'new' (number expected, got {proxyTypes[minV] or typeof(minV)})`, 0)
		end
		local mn = tonumber(minV) :: number
		local mx: number
		if maxV ~= nil then
			mx = optNum(maxV, "new", 2)
		else
			mx = mn
		end
		if mn > mx then
			error("NumberRange: invalid range (min > max)", 0)
		end
		return newNR(mn, mx)
	end

	local NumberSequenceKeypoint: { [string]: any } = {}
	local nsk_mt: { [string]: any } = {}
	nsk_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Time" or k == "Value" or k == "Envelope" then return d[k] end
		error(`{tostring(k)} is not a valid member of NumberSequenceKeypoint`, 0)
	end
	nsk_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	nsk_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "NumberSequenceKeypoint" or proxyTypes[b] ~= "NumberSequenceKeypoint" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Time == db.Time and da.Value == db.Value and da.Envelope == db.Envelope
	end
	nsk_mt.__tostring = function(k: any): string
		local d = proxyData[k]
		return `{fmtReadable(d.Time)} {fmtReadable(d.Value)} {fmtReadable(d.Envelope)}`
	end
	function NumberSequenceKeypoint.new(time: number, value: number, envelope: number?): any
		charge(5)
		return makeProxy("NumberSequenceKeypoint", {
			Time = tonumber(time) or 0,
			Value = tonumber(value) or 0,
			Envelope = tonumber(envelope) or 0,
		}, nsk_mt)
	end

	local NumberSequence: { [string]: any } = {}
	local ns_mt: { [string]: any } = {}
	ns_mt.__index = function(self: any, k: string): any
		if k == "Keypoints" then
			return table.clone(proxyData[self].Keypoints)
		end
		error(`{tostring(k)} is not a valid member of NumberSequence`, 0)
	end
	ns_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	ns_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "NumberSequence" or proxyTypes[b] ~= "NumberSequence" then return false end
		local ka, kb = proxyData[a].Keypoints, proxyData[b].Keypoints
		if #ka ~= #kb then return false end
		for i = 1, #ka do
			if ka[i] ~= kb[i] then return false end
		end
		return true
	end
	ns_mt.__tostring = function(ns: any): string
		local kps = proxyData[ns].Keypoints
		local parts = table.create(#kps)
		for i, kp in kps do
			parts[i] = tostring(kp)
		end
		return table.concat(parts, " ") .. " "
	end
	function NumberSequence.new(a: any, b: number?): any
		charge(5)
		local kps: { any }
		if type(a) == "table" then
			kps = table.clone(a)
			if #kps < 2 then
				error("NumberSequence: requires at least 2 keypoints", 0)
			end
			local prevT = -math.huge
			for i, kp in kps do
				if proxyTypes[kp] ~= "NumberSequenceKeypoint" then
					error("NumberSequence: invalid keypoint", 0)
				end
				local t = proxyData[kp].Time
				if t < prevT then
					error("NumberSequence: keypoints must be sorted by Time", 0)
				end
				prevT = t
			end
			if proxyData[kps[1]].Time ~= 0 or proxyData[kps[#kps]].Time ~= 1 then
				error("NumberSequence: keypoints must start at Time=0 and end at Time=1", 0)
			end
		elseif type(a) == "number" then
			local v1 = a
			local v2 = if b ~= nil then b else a
			kps = { NumberSequenceKeypoint.new(0, v1, 0), NumberSequenceKeypoint.new(1, v2, 0) }
		else
			kps = { NumberSequenceKeypoint.new(0, 0, 0), NumberSequenceKeypoint.new(1, 0, 0) }
		end
		return makeProxy("NumberSequence", { Keypoints = kps }, ns_mt)
	end

	local ColorSequenceKeypoint: { [string]: any } = {}
	local csk_mt: { [string]: any } = {}
	csk_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Time" or k == "Value" then return d[k] end
		error(`{tostring(k)} is not a valid member of ColorSequenceKeypoint`, 0)
	end
	csk_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	csk_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "ColorSequenceKeypoint" or proxyTypes[b] ~= "ColorSequenceKeypoint" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Time == db.Time and da.Value == db.Value
	end
	csk_mt.__tostring = function(k: any): string
		local d = proxyData[k]
		return `{fmtReadable(d.Time)} {tostring(d.Value)}`
	end
	function ColorSequenceKeypoint.new(time: number, value: any): any
		charge(5)
		return makeProxy("ColorSequenceKeypoint", {
			Time = tonumber(time) or 0,
			Value = value,
		}, csk_mt)
	end

	local ColorSequence: { [string]: any } = {}
	local cs_mt: { [string]: any } = {}
	cs_mt.__index = function(self: any, k: string): any
		if k == "Keypoints" then
			return table.clone(proxyData[self].Keypoints)
		end
		error(`{tostring(k)} is not a valid member of ColorSequence`, 0)
	end
	cs_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	cs_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "ColorSequence" or proxyTypes[b] ~= "ColorSequence" then return false end
		local ka, kb = proxyData[a].Keypoints, proxyData[b].Keypoints
		if #ka ~= #kb then return false end
		for i = 1, #ka do
			if ka[i] ~= kb[i] then return false end
		end
		return true
	end
	cs_mt.__tostring = function(cs: any): string
		local kps = proxyData[cs].Keypoints
		local parts = table.create(#kps)
		for i, kp in kps do
			parts[i] = tostring(kp)
		end
		return table.concat(parts, " ")
	end
	function ColorSequence.new(a: any, b: any?): any
		charge(5)
		local kps: { any }
		if type(a) == "table" then
			kps = table.clone(a)
			if #kps < 2 then
				error("ColorSequence: requires at least 2 keypoints", 0)
			end
			local prevT = -math.huge
			for _, kp in kps do
				if proxyTypes[kp] ~= "ColorSequenceKeypoint" then
					error("ColorSequence: invalid keypoint", 0)
				end
				local t = proxyData[kp].Time
				if t < prevT then
					error("ColorSequence: keypoints must be sorted by Time", 0)
				end
				prevT = t
			end
			if proxyData[kps[1]].Time ~= 0 or proxyData[kps[#kps]].Time ~= 1 then
				error("ColorSequence: keypoints must start at Time=0 and end at Time=1", 0)
			end
		elseif proxyTypes[a] == "Color3" then
			local c2 = if b ~= nil then b else a
			kps = { ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(1, c2) }
		else
			local white = Color3.new(1, 1, 1)
			kps = { ColorSequenceKeypoint.new(0, white), ColorSequenceKeypoint.new(1, white) }
		end
		return makeProxy("ColorSequence", { Keypoints = kps }, cs_mt)
	end

	local Region3: { [string]: any } = {}
	local reg3_mt: { [string]: any } = {}
	local reg3_methods: { [string]: any } = {
		ExpandToGrid = function(r: any, res: number): any
			local d = proxyData[r]
			local step = math.max(tonumber(res) or 4, 1e-6)
			local p = proxyData[d.CFrame.Position]
			local sz = proxyData[d.Size]
			local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
			local minX = math.floor((p.X - hx) / step) * step
			local minY = math.floor((p.Y - hy) / step) * step
			local minZ = math.floor((p.Z - hz) / step) * step
			local maxX = math.ceil((p.X + hx) / step) * step
			local maxY = math.ceil((p.Y + hy) / step) * step
			local maxZ = math.ceil((p.Z + hz) / step) * step
			return Region3.new(newVec3(minX, minY, minZ), newVec3(maxX, maxY, maxZ))
		end,
	}
	reg3_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "CFrame" or k == "Size" then return d[k] end
		local m = reg3_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of Region3`, 0)
	end
	reg3_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	reg3_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Region3" or proxyTypes[b] ~= "Region3" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.CFrame == db.CFrame and da.Size == db.Size
	end
	reg3_mt.__tostring = function(r: any): string
		local d = proxyData[r]
		return `{tostring(d.CFrame)}; {tostring(d.Size)}`
	end
	function Region3.new(minV: any, maxV: any): any
		charge(5)
		local dmin = checkVec3(minV, "Region3.new")
		local dmax = checkVec3(maxV, "Region3.new")
		local center = newVec3((dmin.X + dmax.X) * 0.5, (dmin.Y + dmax.Y) * 0.5, (dmin.Z + dmax.Z) * 0.5)
		local size = newVec3(dmax.X - dmin.X, dmax.Y - dmin.Y, dmax.Z - dmin.Z)
		return makeProxy("Region3", { CFrame = CFrame.new(center), Size = size }, reg3_mt)
	end

	local Region3int16: { [string]: any } = {}
	local reg3i_mt: { [string]: any } = {}
	reg3i_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Min" or k == "Max" then return d[k] end
		error(`{tostring(k)} is not a valid member of Region3int16`, 0)
	end
	reg3i_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	reg3i_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Region3int16" or proxyTypes[b] ~= "Region3int16" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Min == db.Min and da.Max == db.Max
	end
	reg3i_mt.__tostring = function(r: any): string
		local d = proxyData[r]
		return `{tostring(d.Min)}; {tostring(d.Max)}`
	end
	function Region3int16.new(minV: any, maxV: any): any
		charge(5)
		return makeProxy("Region3int16", { Min = minV, Max = maxV }, reg3i_mt)
	end

	local TweenInfo: { [string]: any } = {}
	local ti_mt: { [string]: any } = {}
	ti_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Time" or k == "EasingStyle" or k == "EasingDirection" or k == "RepeatCount" or k == "Reverses" or k == "DelayTime" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of TweenInfo`, 0)
	end
	ti_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	ti_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "TweenInfo" or proxyTypes[b] ~= "TweenInfo" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Time == db.Time
			and da.EasingStyle == db.EasingStyle
			and da.EasingDirection == db.EasingDirection
			and da.RepeatCount == db.RepeatCount
			and da.Reverses == db.Reverses
			and da.DelayTime == db.DelayTime
	end
	ti_mt.__tostring = function(ti: any): string
		local d = proxyData[ti]
		return `Time:{fmtReadable(d.Time)} EasingStyle:{tostring(d.EasingStyle)} EasingDirection:{tostring(d.EasingDirection)}`
	end
	function TweenInfo.new(time: number?, easingStyle: any?, easingDirection: any?, repeatCount: number?, reverses: boolean?, delayTime: number?): any
		charge(5)
		local es = if easingStyle ~= nil then easingStyle elseif enumLookup then enumLookup("EasingStyle", "Quad") else nil
		local ed = if easingDirection ~= nil then easingDirection elseif enumLookup then enumLookup("EasingDirection", "Out") else nil
		return makeProxy("TweenInfo", {
			Time = tonumber(time) or 1,
			EasingStyle = es,
			EasingDirection = ed,
			RepeatCount = tonumber(repeatCount) or 0,
			Reverses = if reverses ~= nil then reverses else false,
			DelayTime = tonumber(delayTime) or 0,
		}, ti_mt)
	end

	local PhysicalProperties: { [string]: any } = {}
	local pp_mt: { [string]: any } = {}
	pp_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Density" or k == "Friction" or k == "Elasticity" or k == "FrictionWeight" or k == "ElasticityWeight" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of PhysicalProperties`, 0)
	end
	pp_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	pp_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "PhysicalProperties" or proxyTypes[b] ~= "PhysicalProperties" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Density == db.Density
			and da.Friction == db.Friction
			and da.Elasticity == db.Elasticity
			and da.FrictionWeight == db.FrictionWeight
			and da.ElasticityWeight == db.ElasticityWeight
	end
	pp_mt.__tostring = function(p: any): string
		local d = proxyData[p]
		return `{fmtReadable(d.Density)}, {fmtReadable(d.Friction)}, {fmtReadable(d.Elasticity)}, {fmtReadable(d.FrictionWeight)}, {fmtReadable(d.ElasticityWeight)}`
	end
	function PhysicalProperties.new(materialOrDensity: any, friction: number?, elasticity: number?, frictionWeight: number?, elasticityWeight: number?): any
		charge(5)
		local density: number
		local fric: number
		local elas: number
		local fricW: number
		local elasW: number
		if type(materialOrDensity) == "number" then
			density = clamp(materialOrDensity, 0.0001, 100)
			fric = clamp(tonumber(friction) or 0.3, 0, 2)
			elas = clamp(tonumber(elasticity) or 0.5, 0, 1)
			fricW = clamp(tonumber(frictionWeight) or 1, 0, 100)
			elasW = clamp(tonumber(elasticityWeight) or 1, 0, 100)
		else
			local matName = if proxyTypes[materialOrDensity] == "EnumItem" then materialOrDensity.Name else ""
			density = if matName == "Metal" or matName == "CorrodedMetal" or matName == "DiamondPlate" then 7.85
				elseif matName == "Wood" or matName == "WoodPlanks" then 0.35
				elseif matName == "Concrete" or matName == "Slate" or matName == "Granite" then 2.4
				elseif matName == "Ice" then 0.919
				elseif matName == "Glass" then 2.4
				else 0.7
			fric = 0.3
			elas = 0.5
			fricW = 1
			elasW = 1
		end
		return makeProxy("PhysicalProperties", {
			Density = density,
			Friction = fric,
			Elasticity = elas,
			FrictionWeight = fricW,
			ElasticityWeight = elasW,
		}, pp_mt)
	end

	-- ============================================================================
	-- Axes / Faces
	-- ============================================================================
	local Axes: { [string]: any } = {}
	local axes_mt: { [string]: any } = {}
	axes_mt.__index = function(self: any, k: string): any
		local v = proxyData[self][k]
		if v ~= nil then return v end
		error(`{tostring(k)} is not a valid member of Axes`, 0)
	end
	axes_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	axes_mt.__tostring = function(a: any): string
		local d = proxyData[a]
		local list = {}
		for _, k in { "X", "Y", "Z", "Top", "Bottom", "Left", "Right", "Back", "Front" } do
			if d[k] then table.insert(list, k) end
		end
		return table.concat(list, ", ")
	end
	function Axes.new(...: any): any
		charge(5)
		local data: { [string]: boolean } = {
			X = false, Y = false, Z = false,
			Top = false, Bottom = false, Left = false, Right = false, Back = false, Front = false,
		}
		for i = 1, select("#", ...) do
			local item = select(i, ...)
			local nm = if proxyTypes[item] == "EnumItem" then item.Name else tostring(item)
			if data[nm] ~= nil then
				data[nm] = true
				if nm == "Left" or nm == "Right" then data.X = true end
				if nm == "Top" or nm == "Bottom" then data.Y = true end
				if nm == "Front" or nm == "Back" then data.Z = true end
			end
		end
		return makeProxy("Axes", data, axes_mt)
	end

	local Faces: { [string]: any } = {}
	local faces_mt: { [string]: any } = {}
	faces_mt.__index = function(self: any, k: string): any
		local v = proxyData[self][k]
		if v ~= nil then return v end
		error(`{tostring(k)} is not a valid member of Faces`, 0)
	end
	faces_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	faces_mt.__tostring = function(f: any): string
		local d = proxyData[f]
		local list = {}
		for _, k in { "Top", "Bottom", "Left", "Right", "Back", "Front" } do
			if d[k] then table.insert(list, k) end
		end
		return table.concat(list, ", ")
	end
	function Faces.new(...: any): any
		charge(5)
		local data: { [string]: boolean } = {
			Top = false, Bottom = false, Left = false, Right = false, Back = false, Front = false,
		}
		for i = 1, select("#", ...) do
			local item = select(i, ...)
			local nm = if proxyTypes[item] == "EnumItem" then item.Name else tostring(item)
			if data[nm] ~= nil then
				data[nm] = true
			end
		end
		return makeProxy("Faces", data, faces_mt)
	end

	-- ============================================================================
	-- Random (Roblox PCG32 deterministic RNG)
	-- ============================================================================
	local Random: { [string]: any } = {}
	local rnd_mt: { [string]: any } = {}
	local pcgF32Buf = buffer.create(4)
	local function pcgF32(x: number): number
		buffer.writef32(pcgF32Buf, 0, x)
		return buffer.readf32(pcgF32Buf, 0)
	end

	local function pcgAdd64(aHi: number, aLo: number, bHi: number, bLo: number): (number, number)
		local sumLo = aLo + bLo
		local nLo = sumLo % 4294967296
		local carry = if sumLo >= 4294967296 then 1 else 0
		local nHi = (aHi + bHi + carry) % 4294967296
		return nHi, nLo
	end

	-- Multiply uint64 (hi, lo) by 0x5851F42D4C957F2D (6364136223846793005)
	local function pcgMulMult(hi: number, lo: number): (number, number)
		local a0 = lo % 65536
		local a1 = math.floor(lo / 65536)
		local a2 = hi % 65536
		local a3 = math.floor(hi / 65536)
		local p0 = a0 * 0x7F2D
		local r0 = p0 % 65536
		local c0 = math.floor(p0 / 65536)
		local p1 = c0 + a0 * 0x4C95 + a1 * 0x7F2D
		local r1 = p1 % 65536
		local c1 = math.floor(p1 / 65536)
		local p2 = c1 + a0 * 0xF42D + a1 * 0x4C95 + a2 * 0x7F2D
		local r2 = p2 % 65536
		local c2 = math.floor(p2 / 65536)
		local p3 = (c2 + a0 * 0x5851 + a1 * 0xF42D + a2 * 0x4C95 + a3 * 0x7F2D) % 65536
		return r2 + p3 * 65536, r0 + r1 * 65536
	end

	local function nextUint32(state: { number }): number
		local oldHi = state[1]
		local oldLo = state[2]
		local mHi, mLo = pcgMulMult(oldHi, oldLo)
		local nHi, nLo = pcgAdd64(mHi, mLo, 0, 105)
		state[1] = nHi
		state[2] = nLo
		local s18Lo = bit32.bor(bit32.rshift(oldLo, 18), bit32.lshift(oldHi, 14))
		local s18Hi = bit32.rshift(oldHi, 18)
		local xorLo = bit32.bxor(oldLo, s18Lo)
		local xorHi = bit32.bxor(oldHi, s18Hi)
		local xorshifted = bit32.bor(bit32.rshift(xorLo, 27), bit32.lshift(xorHi, 5))
		local rot = bit32.rshift(oldHi, 27)
		return bit32.rrotate(xorshifted, rot)
	end

	local function nextUnitFloat(state: { number }): number
		return nextUint32(state) / 4294967296
	end

	local rnd_methods: { [string]: any } = {
		NextNumber = function(self: any, minV: number?, maxV: number?): number
			charge(5)
			local u = nextUnitFloat(proxyData[self])
			if minV == nil then
				return u
			end
			if maxV == nil then
				return u * minV
			end
			return minV + (maxV - minV) * u
		end,
		NextInteger = function(self: any, minV: number, maxV: number): number
			charge(5)
			local lo = math.floor(tonumber(minV) or error("invalid argument #1 to 'NextInteger' (number expected)", 0))
			local hi = math.floor(tonumber(maxV) or error("invalid argument #2 to 'NextInteger' (number expected)", 0))
			if lo > hi then
				error("invalid argument #2 to 'NextInteger' (interval is empty)", 0)
			end
			local span = hi - lo + 1
			return lo + math.floor(nextUnitFloat(proxyData[self]) * span)
		end,
		NextUnitVector = function(self: any): any
			charge(10)
			local st = proxyData[self]
			local phi = 2 * math.pi * nextUnitFloat(st)
			local z = pcgF32(2 * nextUnitFloat(st) - 1)
			local r = pcgF32(math.sqrt(pcgF32(1 - pcgF32(z * z))))
			return newVec3(pcgF32(r * math.cos(phi)), pcgF32(r * math.sin(phi)), z)
		end,
		Shuffle = function(self: any, tbl: { any })
			charge(10)
			if type(tbl) ~= "table" then
				error(`invalid argument #1 to 'Shuffle' (table expected, got {proxyTypes[tbl] or typeof(tbl)})`, 0)
			end
			local st = proxyData[self]
			for i = #tbl, 2, -1 do
				local j = 1 + math.floor(nextUnitFloat(st) * i)
				tbl[i], tbl[j] = tbl[j], tbl[i]
			end
		end,
		Clone = function(self: any): any
			charge(5)
			local st = proxyData[self]
			return makeProxy("Random", { st[1], st[2] }, rnd_mt)
		end,
	}

	rnd_mt.__index = function(self: any, k: string): any
		local m = rnd_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of Random`, 0)
	end
	rnd_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	rnd_mt.__tostring = function(_self: any): string
		return "Random"
	end

	local autoSeedCounter = 0
	function Random.new(seed: number?): any
		charge(5)
		local sHi = 0
		local sLo = 0
		if seed == nil then
			autoSeedCounter += 1
			sLo = (math.floor(os.clock() * 1e6) + autoSeedCounter * 0x9E3779B9) % 4294967296
		else
			local s = math.floor(tonumber(seed) or 0)
			if s >= 0 then
				sHi = math.floor(s / 4294967296) % 4294967296
				sLo = s % 4294967296
			else
				local mag = -s
				local invHi = bit32.bnot(math.floor(mag / 4294967296) % 4294967296)
				local invLo = bit32.bnot(mag % 4294967296)
				sHi, sLo = pcgAdd64(invHi, invLo, 0, 1)
			end
		end
		local st = { 0, 0 }
		nextUint32(st)
		st[1], st[2] = pcgAdd64(st[1], st[2], sHi, sLo)
		nextUint32(st)
		return makeProxy("Random", st, rnd_mt)
	end

	-- ============================================================================
	-- RaycastParams / OverlapParams (mutable config objects)
	-- ============================================================================
	local RaycastParams: { [string]: any } = {}
	local rcp_mt: { [string]: any } = {}
	local rcp_methods: { [string]: any } = {
		AddToFilter = function(self: any, items: any)
			local d = proxyData[self]
			if type(items) == "table" then
				for _, item in items do
					table.insert(d.FilterDescendantsInstances, item)
				end
			else
				table.insert(d.FilterDescendantsInstances, items)
			end
		end,
	}
	rcp_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "FilterDescendantsInstances" then
			return table.clone(d.FilterDescendantsInstances)
		end
		if d[k] ~= nil then return d[k] end
		local m = rcp_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of RaycastParams`, 0)
	end
	rcp_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if d[k] == nil and k ~= "FilterDescendantsInstances" and k ~= "FilterType" and k ~= "IgnoreWater" and k ~= "CollisionGroup" and k ~= "RespectCanCollide" and k ~= "BruteForceAllSlow" then
			error(`{tostring(k)} is not a valid member of RaycastParams`, 0)
		end
		if k == "FilterDescendantsInstances" and type(v) == "table" then
			d[k] = table.clone(v)
		else
			d[k] = v
		end
	end
	rcp_mt.__tostring = function(): string return "RaycastParams" end
	function RaycastParams.new(): any
		charge(5)
		return makeProxy("RaycastParams", {
			FilterDescendantsInstances = {},
			FilterType = if enumLookup then enumLookup("RaycastFilterType", "Exclude") else nil,
			IgnoreWater = false,
			CollisionGroup = "Default",
			RespectCanCollide = false,
			BruteForceAllSlow = false,
		}, rcp_mt)
	end

	local OverlapParams: { [string]: any } = {}
	local ovp_mt: { [string]: any } = {}
	ovp_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "FilterDescendantsInstances" then
			return table.clone(d.FilterDescendantsInstances)
		end
		if d[k] ~= nil then return d[k] end
		local m = rcp_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of OverlapParams`, 0)
	end
	ovp_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if d[k] == nil and k ~= "FilterDescendantsInstances" and k ~= "FilterType" and k ~= "MaxParts" and k ~= "CollisionGroup" and k ~= "RespectCanCollide" and k ~= "BruteForceAllSlow" then
			error(`{tostring(k)} is not a valid member of OverlapParams`, 0)
		end
		if k == "FilterDescendantsInstances" and type(v) == "table" then
			d[k] = table.clone(v)
		else
			d[k] = v
		end
	end
	ovp_mt.__tostring = function(): string return "OverlapParams" end
	function OverlapParams.new(): any
		charge(5)
		return makeProxy("OverlapParams", {
			FilterDescendantsInstances = {},
			FilterType = if enumLookup then enumLookup("RaycastFilterType", "Exclude") else nil,
			MaxParts = 0,
			CollisionGroup = "Default",
			RespectCanCollide = false,
			BruteForceAllSlow = false,
		}, ovp_mt)
	end

	-- ============================================================================
	-- PathWaypoint / FloatCurveKey / RotationCurveKey / CatalogSearchParams / DockWidgetPluginGuiInfo / SharedTable
	-- ============================================================================
	local PathWaypoint: { [string]: any } = {}
	local pw_mt: { [string]: any } = {}
	pw_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Position" or k == "Action" or k == "Label" then return d[k] end
		error(`{tostring(k)} is not a valid member of PathWaypoint`, 0)
	end
	pw_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	pw_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "PathWaypoint" or proxyTypes[b] ~= "PathWaypoint" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Position == db.Position and da.Action == db.Action and da.Label == db.Label
	end
	pw_mt.__tostring = function(pw: any): string
		local d = proxyData[pw]
		return `\{{tostring(d.Position)}\}, {tostring(d.Action)}`
	end
	function PathWaypoint.new(position: any, action: any?, labelStr: string?): any
		charge(5)
		checkVec3(position, "PathWaypoint.new")
		local act = if action ~= nil then action elseif enumLookup then enumLookup("PathWaypointAction", "Walk") else nil
		return makeProxy("PathWaypoint", {
			Position = position,
			Action = act,
			Label = if labelStr ~= nil then tostring(labelStr) else "",
		}, pw_mt)
	end

	local FloatCurveKey: { [string]: any } = {}
	local fck_mt: { [string]: any } = {}
	fck_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Time" or k == "Value" or k == "Interpolation" or k == "LeftTangent" or k == "RightTangent" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of FloatCurveKey`, 0)
	end
	fck_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if k == "Interpolation" or k == "LeftTangent" or k == "RightTangent" or k == "Time" or k == "Value" then
			d[k] = v
			return
		end
		error(`{tostring(k)} cannot be assigned to`, 0)
	end
	fck_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "FloatCurveKey" or proxyTypes[b] ~= "FloatCurveKey" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Time == db.Time and da.Value == db.Value and da.Interpolation == db.Interpolation
	end
	fck_mt.__tostring = function(k: any): string
		local d = proxyData[k]
		return `{fmtReadable(d.Time)} {fmtReadable(d.Value)}`
	end
	function FloatCurveKey.new(time: number, value: number, interpolation: any?): any
		charge(5)
		if type(time) ~= "number" or type(value) ~= "number" then
			error("Unable to cast value to float", 0)
		end
		if interpolation ~= nil and proxyTypes[interpolation] ~= "EnumItem" then
			error("Unable to cast value to KeyInterpolationMode", 0)
		end
		local interp = if interpolation ~= nil then interpolation elseif enumLookup then enumLookup("KeyInterpolationMode", "Cubic") else nil
		return makeProxy("FloatCurveKey", {
			Time = time,
			Value = value,
			Interpolation = interp,
			LeftTangent = 0,
			RightTangent = 0,
		}, fck_mt)
	end

	local RotationCurveKey: { [string]: any } = {}
	local rck_mt: { [string]: any } = {}
	rck_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Time" or k == "Value" or k == "Interpolation" or k == "LeftTangent" or k == "RightTangent" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of RotationCurveKey`, 0)
	end
	rck_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if k == "Interpolation" or k == "LeftTangent" or k == "RightTangent" or k == "Time" or k == "Value" then
			d[k] = v
			return
		end
		error(`{tostring(k)} cannot be assigned to`, 0)
	end
	rck_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "RotationCurveKey" or proxyTypes[b] ~= "RotationCurveKey" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Time == db.Time and da.Value == db.Value and da.Interpolation == db.Interpolation
	end
	rck_mt.__tostring = function(k: any): string
		local d = proxyData[k]
		return `{fmtReadable(d.Time)} {tostring(d.Value)}`
	end
	function RotationCurveKey.new(time: number, value: any, interpolation: any?): any
		charge(5)
		local interp = if interpolation ~= nil then interpolation elseif enumLookup then enumLookup("KeyInterpolationMode", "Cubic") else nil
		return makeProxy("RotationCurveKey", {
			Time = tonumber(time) or 0,
			Value = if value ~= nil then value else CFrame.identity,
			Interpolation = interp,
			LeftTangent = 0,
			RightTangent = 0,
		}, rck_mt)
	end

	local CatalogSearchParams: { [string]: any } = {}
	local csp_mt: { [string]: any } = {}
	csp_mt.__index = function(self: any, k: string): any
		local v = proxyData[self][k]
		if v ~= nil then return v end
		error(`{tostring(k)} is not a valid member of CatalogSearchParams`, 0)
	end
	csp_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if d[k] == nil and k ~= "SearchKeyword" and k ~= "MinPrice" and k ~= "MaxPrice" and k ~= "SortType" and k ~= "SortAggregation" and k ~= "CategoryFilter" and k ~= "SalesTypeFilter" and k ~= "BundleTypes" and k ~= "AssetTypes" and k ~= "IncludeOffSale" and k ~= "CreatorName" and k ~= "Limit" then
			error(`{tostring(k)} is not a valid member of CatalogSearchParams`, 0)
		end
		d[k] = v
	end
	csp_mt.__tostring = function(): string return "CatalogSearchParams" end
	function CatalogSearchParams.new(): any
		charge(5)
		return makeProxy("CatalogSearchParams", {
			SearchKeyword = "",
			MinPrice = 0,
			MaxPrice = 2147483647,
			SortType = if enumLookup then enumLookup("CatalogSortType", "Relevance") else nil,
			SortAggregation = if enumLookup then enumLookup("CatalogSortAggregation", "AllTime") else nil,
			CategoryFilter = if enumLookup then enumLookup("CatalogCategoryFilter", "None") else nil,
			SalesTypeFilter = if enumLookup then enumLookup("SalesTypeFilter", "All") else nil,
			BundleTypes = {},
			AssetTypes = {},
			IncludeOffSale = false,
			CreatorName = "",
			Limit = 30,
		}, csp_mt)
	end

	local DockWidgetPluginGuiInfo: { [string]: any } = {}
	local dw_mt: { [string]: any } = {}
	dw_mt.__index = function(self: any, k: string): any
		local v = proxyData[self][k]
		if v ~= nil then return v end
		error(`{tostring(k)} is not a valid member of DockWidgetPluginGuiInfo`, 0)
	end
	dw_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	dw_mt.__tostring = function(): string return "DockWidgetPluginGuiInfo" end
	function DockWidgetPluginGuiInfo.new(initDockState: any?, initEnabled: boolean?, overrideEnabledRestore: boolean?, floatingXSize: number?, floatingYSize: number?, minWidth: number?, minHeight: number?): any
		charge(5)
		local ds = if initDockState ~= nil then initDockState elseif enumLookup then enumLookup("InitialDockState", "Float") else nil
		return makeProxy("DockWidgetPluginGuiInfo", {
			InitialDockState = ds,
			InitialEnabled = initEnabled == true,
			InitialEnabledShouldOverrideRestore = overrideEnabledRestore == true,
			FloatingXSize = tonumber(floatingXSize) or 0,
			FloatingYSize = tonumber(floatingYSize) or 0,
			MinWidth = tonumber(minWidth) or 0,
			MinHeight = tonumber(minHeight) or 0,
		}, dw_mt)
	end

	local SharedTable: { [string]: any } = {}
	local st_mt: { [string]: any } = {}
	local function checkSharedKey(k: any)
		local tk = type(k)
		if tk ~= "string" and tk ~= "number" then
			error(`SharedTable key must be string or number, got {proxyTypes[k] or typeof(k)}`, 0)
		end
	end
	local function sanitizeSharedVal(v: any, seen: { [any]: boolean }?): any
		local tv = type(v)
		if v == nil or tv == "number" or tv == "string" or tv == "boolean" then
			return v
		end
		if tv == "table" then
			local s = seen or {}
			if s[v] then
				error("cannot assign cyclic table to SharedTable", 0)
			end
			s[v] = true
			local copy: { [any]: any } = {}
			for kk, vv in v do
				checkSharedKey(kk)
				copy[kk] = sanitizeSharedVal(vv, s)
			end
			s[v] = nil
			return makeProxy("SharedTable", { data = copy, frozen = false }, st_mt)
		end
		local pt = proxyTypes[v]
		if pt == "SharedTable" then
			return v
		end
		if pt ~= nil and pt ~= "Instance" then
			return v
		end
		error(`cannot assign {pt or tv} value to SharedTable`, 0)
	end
	st_mt.__index = function(self: any, k: any): any
		return proxyData[self].data[k]
	end
	st_mt.__newindex = function(self: any, k: any, v: any)
		local d = proxyData[self]
		if d.frozen then
			error("SharedTable is frozen", 0)
		end
		checkSharedKey(k)
		d.data[k] = sanitizeSharedVal(v)
	end
	st_mt.__len = function(): number
		error("attempt to get length of a SharedTable value", 0)
	end
	st_mt.__tostring = function(): string return "SharedTable" end
	function SharedTable.new(tbl: { [any]: any }?): any
		charge(5)
		local copy: { [any]: any } = {}
		if type(tbl) == "table" then
			for k, v in tbl do
				checkSharedKey(k)
				copy[k] = sanitizeSharedVal(v)
			end
		end
		return makeProxy("SharedTable", { data = copy, frozen = false }, st_mt)
	end
	function SharedTable.size(st: any): number
		local d = proxyData[st]
		local c = 0
		for _ in d.data do
			c += 1
		end
		return c
	end
	function SharedTable.clear(st: any)
		local d = proxyData[st]
		if d.frozen then error("SharedTable is frozen", 0) end
		table.clear(d.data)
	end
	function SharedTable.clone(st: any, deep: boolean?): any
		local d = proxyData[st]
		local copy: { [any]: any } = {}
		for k, v in d.data do
			if deep and proxyTypes[v] == "SharedTable" then
				copy[k] = SharedTable.clone(v, true)
			else
				copy[k] = v
			end
		end
		return makeProxy("SharedTable", { data = copy, frozen = false }, st_mt)
	end
	function SharedTable.cloneAndFreeze(st: any, deep: boolean?): any
		local cl = SharedTable.clone(st, deep)
		proxyData[cl].frozen = true
		return cl
	end
	function SharedTable.isFrozen(st: any): boolean
		return proxyData[st].frozen == true
	end
	function SharedTable.increment(st: any, k: any, delta: number): number
		local d = proxyData[st]
		if d.frozen then error("SharedTable is frozen", 0) end
		local prev = tonumber(d.data[k]) or 0
		d.data[k] = prev + delta
		return prev
	end
	function SharedTable.update(st: any, k: any, fn: (any) -> any)
		local d = proxyData[st]
		if d.frozen then error("SharedTable is frozen", 0) end
		d.data[k] = fn(d.data[k])
	end

	-- ============================================================================
	-- DateTime
	-- ============================================================================
	local DateTime: { [string]: any } = {}
	local dt_mt: { [string]: any } = {}

	local function newDateTime(ms: number): any
		charge(5)
		return makeProxy("DateTime", { ms = math.floor(ms) }, dt_mt)
	end

	local function makeTimeTable(sec: number, ms: number, utc: boolean): { [string]: number }
		local fmtStr = if utc then "!*t" else "*t"
		local t = os.date(fmtStr, math.floor(sec)) :: { [string]: any }
		return {
			Year = t.year,
			Month = t.month,
			Day = t.day,
			Hour = t.hour,
			Minute = t.min,
			Second = t.sec,
			Millisecond = math.floor(ms % 1000),
		}
	end

	local dt_methods: { [string]: any } = {
		ToIsoDate = function(self: any): string
			local ms = proxyData[self].ms
			local sec = math.floor(ms / 1000)
			return os.date("!%Y-%m-%dT%H:%M:%SZ", sec) :: string
		end,
		ToUniversalTime = function(self: any): { [string]: number }
			local ms = proxyData[self].ms
			return makeTimeTable(math.floor(ms / 1000), ms, true)
		end,
		ToLocalTime = function(self: any): { [string]: number }
			local ms = proxyData[self].ms
			return makeTimeTable(math.floor(ms / 1000), ms, false)
		end,
		FormatUniversalTime = function(self: any, fmtStr: string, _locale: string?): string
			local ms = proxyData[self].ms
			local t = makeTimeTable(math.floor(ms / 1000), ms, true)
			local s = tostring(fmtStr or "YYYY-MM-DD HH:mm:ss")
			s = (string.gsub(s, "YYYY", string.format("%04d", t.Year)))
			s = (string.gsub(s, "MM", string.format("%02d", t.Month)))
			s = (string.gsub(s, "DD", string.format("%02d", t.Day)))
			s = (string.gsub(s, "HH", string.format("%02d", t.Hour)))
			s = (string.gsub(s, "mm", string.format("%02d", t.Minute)))
			s = (string.gsub(s, "ss", string.format("%02d", t.Second)))
			return s
		end,
		FormatLocalTime = function(self: any, fmtStr: string, _locale: string?): string
			local ms = proxyData[self].ms
			local t = makeTimeTable(math.floor(ms / 1000), ms, false)
			local s = tostring(fmtStr or "YYYY-MM-DD HH:mm:ss")
			s = (string.gsub(s, "YYYY", string.format("%04d", t.Year)))
			s = (string.gsub(s, "MM", string.format("%02d", t.Month)))
			s = (string.gsub(s, "DD", string.format("%02d", t.Day)))
			s = (string.gsub(s, "HH", string.format("%02d", t.Hour)))
			s = (string.gsub(s, "mm", string.format("%02d", t.Minute)))
			s = (string.gsub(s, "ss", string.format("%02d", t.Second)))
			return s
		end,
	}

	dt_mt.__index = function(self: any, k: string): any
		local ms = proxyData[self].ms
		if k == "UnixTimestamp" then return math.floor(ms / 1000) end
		if k == "UnixTimestampMillis" then return ms end
		local m = dt_methods[k]
		if m ~= nil then return m end
		error(`{tostring(k)} is not a valid member of DateTime`, 0)
	end
	dt_mt.__newindex = function(_self: any, k: any) error(`{tostring(k)} cannot be assigned to`, 0) end
	dt_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "DateTime" or proxyTypes[b] ~= "DateTime" then return false end
		return proxyData[a].ms == proxyData[b].ms
	end
	dt_mt.__tostring = function(self: any): string
		return dt_methods.ToIsoDate(self)
	end

	function DateTime.now(): any
		local t = os.time()
		local frac = math.floor((os.clock() % 1) * 1000)
		return newDateTime(t * 1000 + frac)
	end
	function DateTime.fromUnixTimestamp(sec: number): any
		return newDateTime((tonumber(sec) or 0) * 1000)
	end
	function DateTime.fromUnixTimestampMillis(ms: number): any
		return newDateTime(tonumber(ms) or 0)
	end

	function DateTime.fromUniversalTime(year: number, month: number?, day: number?, hour: number?, minute: number?, second: number?, millisecond: number?): any
		local y = math.floor(tonumber(year) or 1970)
		if y < 1400 or y > 9999 then
			error("DateTime year out of range [1400, 9999]", 0)
		end
		local mo = math.floor(tonumber(month) or 1)
		local dy = math.floor(tonumber(day) or 1)
		local hr = math.floor(tonumber(hour) or 0)
		local mn = math.floor(tonumber(minute) or 0)
		local sc = math.floor(tonumber(second) or 0)
		local ms = math.floor(tonumber(millisecond) or 0)
		local sec = daysFromCivil(y, mo, dy) * 86400 + hr * 3600 + mn * 60 + sc
		return newDateTime(sec * 1000 + ms)
	end

	function DateTime.fromIsoDate(iso: string): any?
		if type(iso) ~= "string" then
			return nil
		end
		local yS, mS, dS, rest = string.match(iso, "^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
		if not yS then
			return nil
		end
		local y = tonumber(yS) :: number
		local mo = tonumber(mS) :: number
		local dy = tonumber(dS) :: number
		if mo < 1 or mo > 12 or dy < 1 or dy > 31 then
			return nil
		end
		local hr, mn, sc, ms = 0, 0, 0, 0
		local tzOffsetSec = 0
		if rest and rest ~= "" then
			local hS, minS, sS, tail = string.match(rest, "^[Tt ](%d%d):(%d%d):(%d%d)(.*)$")
			if not hS then
				return nil
			end
			hr = tonumber(hS) :: number
			mn = tonumber(minS) :: number
			sc = tonumber(sS) :: number
			if hr > 23 or mn > 59 or sc > 60 then
				return nil
			end
			local tailStr: string = tail or ""
			if tailStr ~= "" then
				local frac, tz = string.match(tailStr, "^%.(%d+)(.*)$")
				if frac then
					local padded = string.sub(frac .. "000", 1, 3)
					ms = tonumber(padded) :: number
					tailStr = tz or ""
				end
				if tailStr == "Z" or tailStr == "z" or tailStr == "" then
					tzOffsetSec = 0
				else
					local sign, ohS, omS = string.match(tailStr, "^([+-])(%d%d):?(%d%d)$")
					if not sign then
						return nil
					end
					local oh = tonumber(ohS) :: number
					local om = tonumber(omS) :: number
					if oh > 23 or om > 59 then
						return nil
					end
					tzOffsetSec = (oh * 3600 + om * 60) * (if sign == "+" then 1 else -1)
				end
			end
		end
		local sec = daysFromCivil(y, mo, dy) * 86400 + hr * 3600 + mn * 60 + sc - tzOffsetSec
		return newDateTime(sec * 1000 + ms)
	end

	function DateTime.fromLocalTime(year: number, month: number?, day: number?, hour: number?, minute: number?, second: number?, millisecond: number?): any
		local y = math.floor(tonumber(year) or 1970)
		local mo = math.floor(tonumber(month) or 1)
		local dy = math.floor(tonumber(day) or 1)
		local hr = math.floor(tonumber(hour) or 0)
		local mn = math.floor(tonumber(minute) or 0)
		local sc = math.floor(tonumber(second) or 0)
		local ms = math.floor(tonumber(millisecond) or 0)
		local ok, sec = pcall(os.time, ({ year = y, month = mo, day = dy, hour = hr, min = mn, sec = sc } :: any))
		if not ok or type(sec) ~= "number" then
			sec = daysFromCivil(y, mo, dy) * 86400 + hr * 3600 + mn * 60 + sc
		end
		return newDateTime((sec :: number) * 1000 + ms)
	end

	-- ============================================================================
	-- Font / Content / Path2DControlPoint
	-- ============================================================================
	local Font: { [string]: any } = {}
	local font_mt: { [string]: any } = {}

	local function newFont(family: string, weight: any?, style: any?): any
		charge(5)
		local w = if weight ~= nil then weight elseif enumLookup then enumLookup("FontWeight", "Regular") else nil
		local s = if style ~= nil then style elseif enumLookup then enumLookup("FontStyle", "Normal") else nil
		local isBold = if w ~= nil and type(w.Value) == "number" then w.Value >= 700 else false
		return makeProxy("Font", {
			Family = tostring(family or ""),
			Weight = w,
			Style = s,
			Bold = isBold,
		}, font_mt)
	end

	font_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Family" or k == "Weight" or k == "Style" or k == "Bold" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of Font`, 0)
	end
	font_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if k == "Family" then
			d.Family = tostring(v)
		elseif k == "Weight" then
			d.Weight = v
			if v ~= nil and type(v.Value) == "number" then
				d.Bold = v.Value >= 700
			end
		elseif k == "Style" then
			d.Style = v
		elseif k == "Bold" then
			d.Bold = v == true
			if enumLookup then
				d.Weight = enumLookup("FontWeight", if d.Bold then "Bold" else "Regular")
			end
		else
			error(`{tostring(k)} is not a valid member of Font`, 0)
		end
	end
	font_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Font" or proxyTypes[b] ~= "Font" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Family == db.Family and da.Weight == db.Weight and da.Style == db.Style
	end
	font_mt.__tostring = function(self: any): string
		local d = proxyData[self]
		return `Font \{ Family = {d.Family}, Weight = {tostring(d.Weight)}, Style = {tostring(d.Style)} \}`
	end

	function Font.new(family: string, weight: any?, style: any?): any
		return newFont(family, weight, style)
	end
	function Font.fromEnum(fontEnum: any): any
		local name = if proxyTypes[fontEnum] == "EnumItem" then fontEnum.Name else tostring(fontEnum or "Legacy")
		local weightName = "Regular"
		local styleName = "Normal"
		if string.find(name, "Bold", 1, true) then
			weightName = "Bold"
		elseif string.find(name, "Semibold", 1, true) then
			weightName = "SemiBold"
		elseif string.find(name, "Light", 1, true) then
			weightName = "Light"
		end
		if string.find(name, "Italic", 1, true) then
			styleName = "Italic"
		end
		local w = if enumLookup then enumLookup("FontWeight", weightName) else nil
		local s = if enumLookup then enumLookup("FontStyle", styleName) else nil
		return newFont(`rbxasset://fonts/families/{name}.json`, w, s)
	end
	function Font.fromName(name: string, weight: any?, style: any?): any
		return newFont(`rbxasset://fonts/families/{tostring(name)}.json`, weight, style)
	end
	function Font.fromId(id: number, weight: any?, style: any?): any
		return newFont(`rbxassetid://{tostring(math.floor(tonumber(id) or 0))}`, weight, style)
	end

	local Content: { [string]: any } = {}
	local content_mt: { [string]: any } = {}

	local function newContent(sourceKind: string, uri: string?, obj: any?): any
		charge(5)
		return makeProxy("Content", {
			kind = sourceKind,
			SourceType = nil,
			Uri = uri,
			Object = obj,
			Opaque = nil,
		}, content_mt)
	end

	content_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "SourceType" then
			if d.SourceType == nil and enumLookup then
				d.SourceType = enumLookup("ContentSourceType", d.kind)
			end
			return d.SourceType
		end
		if k == "Uri" or k == "Object" or k == "Opaque" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of Content`, 0)
	end
	content_mt.__newindex = function(_self: any, k: any)
		error(`{tostring(k)} cannot be assigned to`, 0)
	end
	content_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Content" or proxyTypes[b] ~= "Content" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.kind == db.kind and da.Uri == db.Uri and da.Object == db.Object
	end
	content_mt.__tostring = function(self: any): string
		local d = proxyData[self]
		if d.Uri then return tostring(d.Uri) end
		if d.Object then return tostring(d.Object) end
		return "Content.none"
	end

	Content.none = newContent("None", nil, nil)
	function Content.fromUri(uri: string): any
		local s = tostring(uri)
		if s == "" then
			return Content.none
		end
		return newContent("Uri", s, nil)
	end
	function Content.fromObject(obj: any): any
		return newContent("Object", nil, obj)
	end
	function Content.fromAssetId(id: number): any
		local n = math.floor(tonumber(id) or 0)
		if n == 0 then
			return Content.none
		end
		return newContent("Uri", `rbxassetid://{tostring(n)}`, nil)
	end

	local raycastResult_mt: { [string]: any } = {}
	raycastResult_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Instance" or k == "Position" or k == "Normal" or k == "Distance" or k == "Material" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of RaycastResult`, 0)
	end
	raycastResult_mt.__newindex = function(_self: any, k: any)
		error(`{tostring(k)} cannot be assigned to`, 0)
	end
	raycastResult_mt.__tostring = function(self: any): string
		local d = proxyData[self]
		return `RaycastResult\{{tostring(d.Instance)} @ ({tostring(d.Position)})\}`
	end
	local function newRaycastResult(instance: any, position: any, normal: any, distance: number, material: any): any
		charge(5)
		return makeProxy("RaycastResult", {
			Instance = instance,
			Position = position,
			Normal = normal,
			Distance = distance,
			Material = material,
		}, raycastResult_mt)
	end

	local Path2DControlPoint: { [string]: any } = {}
	local p2d_mt: { [string]: any } = {}
	p2d_mt.__index = function(self: any, k: string): any
		local d = proxyData[self]
		if k == "Position" or k == "LeftTangent" or k == "RightTangent" then
			return d[k]
		end
		error(`{tostring(k)} is not a valid member of Path2DControlPoint`, 0)
	end
	p2d_mt.__newindex = function(self: any, k: string, v: any)
		local d = proxyData[self]
		if k == "Position" or k == "LeftTangent" or k == "RightTangent" then
			d[k] = v
			return
		end
		error(`{tostring(k)} is not a valid member of Path2DControlPoint`, 0)
	end
	p2d_mt.__eq = function(a: any, b: any): boolean
		if proxyTypes[a] ~= "Path2DControlPoint" or proxyTypes[b] ~= "Path2DControlPoint" then return false end
		local da, db = proxyData[a], proxyData[b]
		return da.Position == db.Position and da.LeftTangent == db.LeftTangent and da.RightTangent == db.RightTangent
	end
	p2d_mt.__tostring = function(self: any): string
		local d = proxyData[self]
		return `Path2DControlPoint({tostring(d.Position)})`
	end
	function Path2DControlPoint.new(pos: any?, leftTangent: any?, rightTangent: any?): any
		charge(5)
		return makeProxy("Path2DControlPoint", {
			Position = if proxyTypes[pos] == "UDim2" then pos else UDim2.new(),
			LeftTangent = if proxyTypes[leftTangent] == "UDim2" then leftTangent else UDim2.new(),
			RightTangent = if proxyTypes[rightTangent] == "UDim2" then rightTangent else UDim2.new(),
		}, p2d_mt)
	end

	inst.Vector3 = Vector3
	inst.Vector2 = Vector2
	inst.Vector3int16 = Vector3int16
	inst.Vector2int16 = Vector2int16
	inst.CFrame = CFrame
	inst.Color3 = Color3
	inst.UDim = UDim
	inst.UDim2 = UDim2
	inst.Ray = Ray
	inst.Rect = Rect
	inst.NumberRange = NumberRange
	inst.NumberSequence = NumberSequence
	inst.NumberSequenceKeypoint = NumberSequenceKeypoint
	inst.ColorSequence = ColorSequence
	inst.ColorSequenceKeypoint = ColorSequenceKeypoint
	inst.BrickColor = BrickColor
	inst.Region3 = Region3
	inst.Region3int16 = Region3int16
	inst.TweenInfo = TweenInfo
	inst.PhysicalProperties = PhysicalProperties
	inst.Axes = Axes
	inst.Faces = Faces
	inst.Random = Random
	inst.RaycastParams = RaycastParams
	inst.OverlapParams = OverlapParams
	inst.PathWaypoint = PathWaypoint
	inst.FloatCurveKey = FloatCurveKey
	inst.RotationCurveKey = RotationCurveKey
	inst.CatalogSearchParams = CatalogSearchParams
	inst.DockWidgetPluginGuiInfo = DockWidgetPluginGuiInfo
	inst.SharedTable = SharedTable
	inst.DateTime = DateTime
	inst.Font = Font
	inst.Content = Content
	inst.Path2DControlPoint = Path2DControlPoint
	inst.newRaycastResult = newRaycastResult
	inst.vector = vectorLib
	return inst
end

local defaultInst = M.create(nil)
M.Vector3 = defaultInst.Vector3
M.vector = defaultInst.vector
M.Vector2 = defaultInst.Vector2
M.Vector3int16 = defaultInst.Vector3int16
M.Vector2int16 = defaultInst.Vector2int16
M.CFrame = defaultInst.CFrame
M.Color3 = defaultInst.Color3
M.UDim = defaultInst.UDim
M.UDim2 = defaultInst.UDim2
M.Ray = defaultInst.Ray
M.Rect = defaultInst.Rect
M.NumberRange = defaultInst.NumberRange
M.NumberSequence = defaultInst.NumberSequence
M.NumberSequenceKeypoint = defaultInst.NumberSequenceKeypoint
M.ColorSequence = defaultInst.ColorSequence
M.ColorSequenceKeypoint = defaultInst.ColorSequenceKeypoint
M.BrickColor = defaultInst.BrickColor
M.Region3 = defaultInst.Region3
M.Region3int16 = defaultInst.Region3int16
M.TweenInfo = defaultInst.TweenInfo
M.PhysicalProperties = defaultInst.PhysicalProperties
M.Axes = defaultInst.Axes
M.Faces = defaultInst.Faces
M.Random = defaultInst.Random
M.RaycastParams = defaultInst.RaycastParams
M.OverlapParams = defaultInst.OverlapParams
M.PathWaypoint = defaultInst.PathWaypoint
M.FloatCurveKey = defaultInst.FloatCurveKey
M.RotationCurveKey = defaultInst.RotationCurveKey
M.CatalogSearchParams = defaultInst.CatalogSearchParams
M.DockWidgetPluginGuiInfo = defaultInst.DockWidgetPluginGuiInfo
M.SharedTable = defaultInst.SharedTable
M.DateTime = defaultInst.DateTime
M.Font = defaultInst.Font
M.Content = defaultInst.Content
M.Path2DControlPoint = defaultInst.Path2DControlPoint

return M
