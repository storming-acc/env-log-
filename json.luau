--!strict
-- json.luau: JSON encoder/decoder used by HttpService and envlog IPC.

local crypto = require("./crypto")

local json = {}

local ESCAPE_MAP: { [string]: string } = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
}

local function encodeString(s: string): string
	local out = (string.gsub(s, '[%z\1-\31"\\]', function(c: string): string
		local mapped = ESCAPE_MAP[c]
		if mapped then
			return mapped
		end
		return string.format("\\u%04x", string.byte(c))
	end))
	return '"' .. out .. '"'
end

local function isArray(tbl: { [any]: any }): (boolean, number)
	local maxIndex = 0
	local count = 0
	for k in tbl do
		if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then
			return false, 0
		end
		if k > maxIndex then
			maxIndex = k
		end
		count += 1
	end
	if count == 0 then
		return true, 0
	end
	if maxIndex ~= count then
		-- Allow sparse only if small? In Luau/Roblox HTTPService sparse arrays or non-1..n become objects if string keys, else null-padded if small.
		if maxIndex > count * 2 and maxIndex > 64 then
			return false, 0
		end
	end
	return true, maxIndex
end

local function encodeValue(val: any, seen: { [any]: boolean }): string
	local t = type(val)
	if val == nil then
		return "null"
	elseif t == "boolean" then
		return if val then "true" else "false"
	elseif t == "number" then
		if val ~= val or val == math.huge or val == -math.huge then
			return "null"
		end
		if val == 0 then
			return "0"
		end
		if val == math.floor(val) and math.abs(val) < 9007199254740992 then
			return string.format("%.0f", val)
		end
		return string.format("%.17g", val)
	elseif t == "string" then
		return encodeString(val)
	elseif t == "buffer" then
		local z = crypto.zstdCompress(buffer.tostring(val :: buffer))
		local zb64 = crypto.base64Encode(z)
		return '{"m":null,"t":"buffer","zbase64":' .. encodeString(zb64) .. "}"
	elseif t == "table" then
		if seen[val] then
			error("Cannot encode cyclic table to JSON", 0)
		end
		seen[val] = true
		local arr, maxIdx = isArray(val)
		local parts: { string } = {}
		if arr then
			for i = 1, maxIdx do
				table.insert(parts, encodeValue(val[i], seen))
			end
			seen[val] = nil
			return "[" .. table.concat(parts, ",") .. "]"
		else
			local entries: { { sk: string, k: any } } = {}
			for k in val do
				if type(k) == "string" or type(k) == "number" then
					table.insert(entries, { sk = tostring(k), k = k })
				else
					error("Cannot encode table with non-string/number key to JSON", 0)
				end
			end
			table.sort(entries, function(a: { sk: string, k: any }, b: { sk: string, k: any }): boolean
				return a.sk < b.sk
			end)
			for _, entry in entries do
				table.insert(parts, encodeString(entry.sk) .. ":" .. encodeValue(val[entry.k], seen))
			end
			seen[val] = nil
			return "{" .. table.concat(parts, ",") .. "}"
		end
	else
		error("Cannot encode type '" .. typeof(val) .. "' to JSON", 0)
	end
end

function json.encode(val: any): string
	return encodeValue(val, {})
end

local function encodeRobloxNumber(val: number): string
	if val ~= val then
		return '{"m":null,"t":"numeric","v":"nan"}'
	elseif val == math.huge then
		return '{"m":null,"t":"numeric","v":"inf"}'
	elseif val == -math.huge then
		return '{"m":null,"t":"numeric","v":"-inf"}'
	elseif val == 0 then
		if 1 / val < 0 then
			return "-0"
		end
		return "0"
	end
	if val == math.floor(val) and math.abs(val) < 9007199254740992 then
		return string.format("%.0f", val)
	end
	local s = tostring(val)
	s = (string.gsub(s, "e%+0*(%d+)", "e%1"))
	s = (string.gsub(s, "e%-0*(%d+)", "e-%1"))
	return s
end

local function encodeRobloxValue(val: any, seen: { [any]: boolean }): string
	local t = type(val)
	if val == nil then
		return "null"
	elseif t == "boolean" then
		return if val then "true" else "false"
	elseif t == "number" then
		return encodeRobloxNumber(val)
	elseif t == "string" then
		return encodeString(val)
	elseif t == "buffer" then
		local z = crypto.zstdCompress(buffer.tostring(val :: buffer))
		local zb64 = crypto.base64Encode(z)
		return '{"m":null,"t":"buffer","zbase64":' .. encodeString(zb64) .. "}"
	elseif t == "table" then
		if seen[val] then
			error("tables cannot be cyclic", 0)
		end
		seen[val] = true
		local n = #(val :: { any })
		local parts: { string } = {}
		if n > 0 then
			for i = 1, n do
				table.insert(parts, encodeRobloxValue(val[i], seen))
			end
			seen[val] = nil
			return "[" .. table.concat(parts, ",") .. "]"
		elseif next(val :: { [any]: any }) == nil then
			seen[val] = nil
			return "[]"
		else
			local entries: { { sk: string, k: any } } = {}
			for k in val :: { [any]: any } do
				if type(k) == "string" or type(k) == "number" then
					table.insert(entries, { sk = tostring(k), k = k })
				else
					error("Cannot encode table with non-string/number key to JSON", 0)
				end
			end
			table.sort(entries, function(a: { sk: string, k: any }, b: { sk: string, k: any }): boolean
				return a.sk < b.sk
			end)
			for _, entry in entries do
				table.insert(parts, encodeString(entry.sk) .. ":" .. encodeRobloxValue(val[entry.k], seen))
			end
			seen[val] = nil
			return "{" .. table.concat(parts, ",") .. "}"
		end
	else
		error("Cannot encode type '" .. typeof(val) .. "' to JSON", 0)
	end
end

function json.robloxEncode(val: any): string
	return encodeRobloxValue(val, {})
end

local function skipWs(s: string, pos: number): number
	local _, nxt = string.find(s, "^[ \t\r\n]*", pos)
	return (nxt :: number) + 1
end

local decodeValue: (s: string, pos: number) -> (any, number)

local function decodeString(s: string, pos: number): (string, number)
	-- pos is right after opening '"'
	local chunks: { string } = {}
	local n = #s
	local i = pos
	while i <= n do
		local ch = string.sub(s, i, i)
		if ch == '"' then
			return table.concat(chunks), i + 1
		elseif ch == "\\" then
			i += 1
			if i > n then
				error("Unterminated escape sequence in JSON string", 0)
			end
			local esc = string.sub(s, i, i)
			if esc == '"' or esc == "\\" or esc == "/" then
				table.insert(chunks, esc)
				i += 1
			elseif esc == "b" then
				table.insert(chunks, "\b")
				i += 1
			elseif esc == "f" then
				table.insert(chunks, "\f")
				i += 1
			elseif esc == "n" then
				table.insert(chunks, "\n")
				i += 1
			elseif esc == "r" then
				table.insert(chunks, "\r")
				i += 1
			elseif esc == "t" then
				table.insert(chunks, "\t")
				i += 1
			elseif esc == "u" then
				local hex = string.sub(s, i + 1, i + 4)
				if #hex < 4 or not string.match(hex, "^%x%x%x%x$") then
					error("Invalid \\u escape in JSON string", 0)
				end
				local code = tonumber(hex, 16) :: number
				i += 5
					-- Handle UTF-16 surrogate pair
					if code >= 0xD800 and code <= 0xDBFF and string.sub(s, i, i + 1) == "\\u" then
						local hex2 = string.sub(s, i + 2, i + 5)
						if #hex2 == 4 and string.match(hex2, "^%x%x%x%x$") then
							local low = tonumber(hex2, 16) :: number
							if low >= 0xDC00 and low <= 0xDFFF then
								code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
								i += 6
							end
						end
					end
					if code >= 0xD800 and code <= 0xDFFF then
						error("Unpaired UTF-16 surrogate in JSON string", 0)
					end
					table.insert(chunks, utf8.char(code))
			else
				error("Invalid escape character '\\" .. esc .. "' in JSON string", 0)
			end
		else
			local nextSpecial = string.find(s, '["\\]', i)
			if not nextSpecial then
				error("Unterminated JSON string", 0)
			end
			if nextSpecial > i then
				table.insert(chunks, string.sub(s, i, nextSpecial - 1))
				i = nextSpecial
			end
		end
	end
	error("Unterminated JSON string", 0)
end

local function decodeNumber(s: string, pos: number): (number, number)
	local startPos, endPos = string.find(s, "^-?%d+", pos)
	if not startPos or not endPos then
		error("Invalid number in JSON at position " .. pos, 0)
	end
	local intPart = string.sub(s, startPos, endPos)
	if string.match(intPart, "^-?0%d") then
		error("Invalid leading zero in JSON number at position " .. pos, 0)
	end
	if string.sub(s, endPos + 1, endPos + 1) == "." then
		local _, fracEnd = string.find(s, "^%.%d+", endPos + 1)
		if not fracEnd then
			error("Invalid fractional number in JSON at position " .. pos, 0)
		end
		endPos = fracEnd
	end
	local expChar = string.sub(s, endPos + 1, endPos + 1)
	if expChar == "e" or expChar == "E" then
		local _, expEnd = string.find(s, "^[eE][+-]?%d+", endPos + 1)
		if not expEnd then
			error("Invalid exponent in JSON at position " .. pos, 0)
		end
		endPos = expEnd
	end
	local raw = string.sub(s, startPos, endPos)
	local num = tonumber(raw)
	if not num then
		error("Invalid number '" .. raw .. "' in JSON", 0)
	end
	return num, endPos + 1
end

local function decodeArray(s: string, pos: number): ({ any }, number)
	local arr: { any } = {}
	pos = skipWs(s, pos)
	if string.sub(s, pos, pos) == "]" then
		return arr, pos + 1
	end
	local idx = 1
	while true do
		local val: any
		val, pos = decodeValue(s, pos)
		arr[idx] = val
		idx += 1
		pos = skipWs(s, pos)
		local sep = string.sub(s, pos, pos)
		if sep == "]" then
			return arr, pos + 1
		elseif sep == "," then
			pos = skipWs(s, pos + 1)
		else
			error("Expected ',' or ']' in JSON array at position " .. pos, 0)
		end
	end
end

local function decodeObject(s: string, pos: number): (any, number)
	local obj: { [string]: any } = {}
	pos = skipWs(s, pos)
	if string.sub(s, pos, pos) == "}" then
		return obj, pos + 1
	end
	while true do
		if string.sub(s, pos, pos) ~= '"' then
			error("Expected string key in JSON object at position " .. pos, 0)
		end
		local key: string
		key, pos = decodeString(s, pos + 1)
		pos = skipWs(s, pos)
		if string.sub(s, pos, pos) ~= ":" then
			error("Expected ':' after key in JSON object at position " .. pos, 0)
		end
		pos = skipWs(s, pos + 1)
		local val: any
		val, pos = decodeValue(s, pos)
		obj[key] = val
		pos = skipWs(s, pos)
		local sep = string.sub(s, pos, pos)
		if sep == "}" then
			if obj.t == "buffer" then
				if type(obj.zbase64) == "string" then
					local compressed = crypto.base64Decode(obj.zbase64, true)
					return buffer.fromstring(crypto.zstdDecompress(compressed)), pos + 1
				elseif type(obj.base64) == "string" then
					return buffer.fromstring(crypto.base64Decode(obj.base64, true)), pos + 1
				end
			end
			return obj, pos + 1
		elseif sep == "," then
			pos = skipWs(s, pos + 1)
		else
			error("Expected ',' or '}' in JSON object at position " .. pos, 0)
		end
	end
end

decodeValue = function(s: string, pos: number): (any, number)
	pos = skipWs(s, pos)
	local ch = string.sub(s, pos, pos)
	if ch == "" then
		error("Unexpected end of JSON input", 0)
	elseif ch == '"' then
		return decodeString(s, pos + 1)
	elseif ch == "{" then
		return decodeObject(s, pos + 1)
	elseif ch == "[" then
		return decodeArray(s, pos + 1)
	elseif string.sub(s, pos, pos + 3) == "true" then
		return true, pos + 4
	elseif string.sub(s, pos, pos + 4) == "false" then
		return false, pos + 5
	elseif string.sub(s, pos, pos + 3) == "null" then
		return nil, pos + 4
	elseif ch == "-" or (ch >= "0" and ch <= "9") then
		return decodeNumber(s, pos)
	else
		error("Unexpected character '" .. ch .. "' in JSON at position " .. pos, 0)
	end
end

function json.decode(s: string): any
	if type(s) ~= "string" then
		error("Expected string argument to JSONDecode", 0)
	end
	local val, pos = decodeValue(s, 1)
	pos = skipWs(s, pos)
	if pos <= #s then
		error("Trailing characters in JSON at position " .. pos, 0)
	end
	return val
end

function json.robloxDecode(s: string): any
	if type(s) ~= "string" then
		error("Expected string argument to JSONDecode", 0)
	end
	local ok, val = pcall(json.decode, s)
	if not ok then
		error("Can't parse JSON", 0)
	end
	return val
end

return json
