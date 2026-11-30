--!strict
-- crypto.luau: Pure-Luau cryptographic hashes, HMAC, Base64, LZ4, and RFC 8878 Zstandard.

local crypto = {}

local band = bit32.band
local bor = bit32.bor
local bxor = bit32.bxor
local bnot = bit32.bnot
local lshift = bit32.lshift
local rshift = bit32.rshift
local rrotate = bit32.rrotate
local lrotate = bit32.lrotate

local function u32leBytes(v: number): (number, number, number, number)
	return band(v, 255), band(rshift(v, 8), 255), band(rshift(v, 16), 255), band(rshift(v, 24), 255)
end

local function u32beBytes(v: number): (number, number, number, number)
	return band(rshift(v, 24), 255), band(rshift(v, 16), 255), band(rshift(v, 8), 255), band(v, 255)
end

local function readU32le(s: string, p: number): number
	local b1, b2, b3, b4 = string.byte(s, p, p + 3)
	return bor(b1, lshift(b2, 8), lshift(b3, 16), lshift(b4, 24))
end

local function readU32be(s: string, p: number): number
	local b1, b2, b3, b4 = string.byte(s, p, p + 3)
	return bor(lshift(b1, 24), lshift(b2, 16), lshift(b3, 8), b4)
end

local function bytesToHex(raw: string): string
	local n = #raw
	local out = table.create(n)
	for i = 1, n do
		out[i] = string.format("%02x", string.byte(raw, i))
	end
	return table.concat(out)
end

-- ============================================================================
-- Base64 (RFC 4648)
-- ============================================================================
local B64_ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_DEC: { [number]: number } = {}
for i = 1, 64 do
	B64_DEC[string.byte(B64_ALPHA, i)] = i - 1
end

function crypto.base64Encode(data: string): string
	local len = #data
	if len == 0 then
		return ""
	end
	local out = table.create(math.ceil(len / 3) * 4)
	local idx = 1
	local i = 1
	while i <= len do
		local b1 = string.byte(data, i)
		local b2 = if i + 1 <= len then string.byte(data, i + 1) else 0
		local b3 = if i + 2 <= len then string.byte(data, i + 2) else 0
		local triple = bor(lshift(b1, 16), lshift(b2, 8), b3)
		local c1 = rshift(triple, 18) + 1
		local c2 = band(rshift(triple, 12), 63) + 1
		local c3 = band(rshift(triple, 6), 63) + 1
		local c4 = band(triple, 63) + 1
		out[idx] = string.sub(B64_ALPHA, c1, c1)
		out[idx + 1] = string.sub(B64_ALPHA, c2, c2)
		out[idx + 2] = if i + 1 <= len then string.sub(B64_ALPHA, c3, c3) else "="
		out[idx + 3] = if i + 2 <= len then string.sub(B64_ALPHA, c4, c4) else "="
		idx += 4
		i += 3
	end
	return table.concat(out)
end

function crypto.base64Decode(data: string, strict: boolean?): string
	local clean = if strict then data else (string.gsub(data, "%s+", ""))
	local len = #clean
	if len == 0 then
		return ""
	end
	if strict and len % 4 ~= 0 then
		error("Invalid Base64 input length", 0)
	end
	local out = table.create(math.ceil(len / 4) * 3)
	local idx = 1
	local i = 1
	while i <= len do
		local b1 = string.byte(clean, i) or 0
		local b2 = string.byte(clean, i + 1) or 0
		local cChar = string.byte(clean, i + 2)
		local dChar = string.byte(clean, i + 3)
		local a = B64_DEC[b1]
		local b = B64_DEC[b2]
		if strict and (a == nil or b == nil) then
			error("Invalid Base64 character", 0)
		end
		local cVal = 0
		local dVal = 0
		if cChar ~= nil and cChar ~= 61 then
			local dec = B64_DEC[cChar]
			if strict and dec == nil then
				error("Invalid Base64 character", 0)
			end
			cVal = dec or 0
		elseif strict and cChar == 61 and dChar ~= 61 then
			error("Invalid Base64 padding", 0)
		end
		if dChar ~= nil and dChar ~= 61 then
			local dec = B64_DEC[dChar]
			if strict and (dec == nil or cChar == 61) then
				error("Invalid Base64 character", 0)
			end
			dVal = dec or 0
		end
		if strict and i + 3 < len and (cChar == 61 or dChar == 61) then
			error("Unexpected Base64 padding before end of string", 0)
		end
		local triple = bor(lshift(a or 0, 18), lshift(b or 0, 12), lshift(cVal, 6), dVal)
		out[idx] = string.char(band(rshift(triple, 16), 255))
		idx += 1
		if cChar and cChar ~= 61 then
			out[idx] = string.char(band(rshift(triple, 8), 255))
			idx += 1
		end
		if dChar and dChar ~= 61 then
			out[idx] = string.char(band(triple, 255))
			idx += 1
		end
		i += 4
	end
	return table.concat(out)
end

-- ============================================================================
-- MD5 (RFC 1321)
-- ============================================================================
local MD5_S = {
	7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
	5,  9, 14, 20, 5,  9, 14, 20, 5,  9, 14, 20, 5,  9, 14, 20,
	4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
	6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
}
local MD5_K = {
	0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
	0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
	0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
	0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
	0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
	0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
	0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
	0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
}

function crypto.md5(msg: string): string
	local len = #msg
	local bitLen = len * 8
	local padZero = (55 - len) % 64
	local lo = bitLen % 4294967296
	local hi = math.floor(bitLen / 4294967296)
	local l1, l2, l3, l4 = u32leBytes(lo)
	local h1b, h2b, h3b, h4b = u32leBytes(hi)
	local full = msg .. "\128" .. string.rep("\0", padZero) .. string.char(l1, l2, l3, l4, h1b, h2b, h3b, h4b)

	local a0, b0, c0, d0 = 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476
	local m = table.create(16, 0)
	for off = 1, #full, 64 do
		for i = 0, 15 do
			m[i + 1] = readU32le(full, off + i * 4)
		end
		local a, b, c, d = a0, b0, c0, d0
		for i = 0, 63 do
			local f: number
			local g: number
			if i < 16 then
				f = bor(band(b, c), band(bnot(b), d))
				g = i
			elseif i < 32 then
				f = bor(band(d, b), band(bnot(d), c))
				g = (5 * i + 1) % 16
			elseif i < 48 then
				f = bxor(b, c, d)
				g = (3 * i + 5) % 16
			else
				f = bxor(c, bor(b, bnot(d)))
				g = (7 * i) % 16
			end
			f = (f + a + MD5_K[i + 1] + m[g + 1]) % 4294967296
			a = d
			d = c
			c = b
			b = (b + lrotate(f, MD5_S[i + 1])) % 4294967296
		end
		a0 = (a0 + a) % 4294967296
		b0 = (b0 + b) % 4294967296
		c0 = (c0 + c) % 4294967296
		d0 = (d0 + d) % 4294967296
	end
	local a1, a2, a3, a4 = u32leBytes(a0)
	local b1, b2, b3, b4 = u32leBytes(b0)
	local c1, c2, c3, c4 = u32leBytes(c0)
	local d1, d2, d3, d4 = u32leBytes(d0)
	return string.char(a1, a2, a3, a4, b1, b2, b3, b4, c1, c2, c3, c4, d1, d2, d3, d4)
end

-- ============================================================================
-- SHA-1 (RFC 3174)
-- ============================================================================
function crypto.sha1(msg: string): string
	local len = #msg
	local bitLen = len * 8
	local padZero = (55 - len) % 64
	local hi = math.floor(bitLen / 4294967296)
	local lo = bitLen % 4294967296
	local h1b, h2b, h3b, h4b = u32beBytes(hi)
	local l1, l2, l3, l4 = u32beBytes(lo)
	local full = msg .. "\128" .. string.rep("\0", padZero) .. string.char(h1b, h2b, h3b, h4b, l1, l2, l3, l4)

	local h0, h1, h2, h3, h4 = 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0
	local w = table.create(80, 0)
	for off = 1, #full, 64 do
		for i = 1, 16 do
			w[i] = readU32be(full, off + (i - 1) * 4)
		end
		for i = 17, 80 do
			w[i] = lrotate(bxor(w[i - 3], w[i - 8], w[i - 14], w[i - 16]), 1)
		end
		local a, b, c, d, e = h0, h1, h2, h3, h4
		for i = 1, 80 do
			local f: number
			local k: number
			if i <= 20 then
				f = bor(band(b, c), band(bnot(b), d))
				k = 0x5a827999
			elseif i <= 40 then
				f = bxor(b, c, d)
				k = 0x6ed9eba1
			elseif i <= 60 then
				f = bor(band(b, c), band(b, d), band(c, d))
				k = 0x8f1bbcdc
			else
				f = bxor(b, c, d)
				k = 0xca62c1d6
			end
			local temp = (lrotate(a, 5) + f + e + k + w[i]) % 4294967296
			e = d
			d = c
			c = lrotate(b, 30)
			b = a
			a = temp
		end
		h0 = (h0 + a) % 4294967296
		h1 = (h1 + b) % 4294967296
		h2 = (h2 + c) % 4294967296
		h3 = (h3 + d) % 4294967296
		h4 = (h4 + e) % 4294967296
	end
	local a1, a2, a3, a4 = u32beBytes(h0)
	local b1, b2, b3, b4 = u32beBytes(h1)
	local c1, c2, c3, c4 = u32beBytes(h2)
	local d1, d2, d3, d4 = u32beBytes(h3)
	local e1, e2, e3, e4 = u32beBytes(h4)
	return string.char(a1, a2, a3, a4, b1, b2, b3, b4, c1, c2, c3, c4, d1, d2, d3, d4, e1, e2, e3, e4)
end

-- ============================================================================
-- SHA-256 (FIPS 180-4)
-- ============================================================================
local SHA256_K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

function crypto.sha256(msg: string): string
	local len = #msg
	local bitLen = len * 8
	local padZero = (55 - len) % 64
	local hi = math.floor(bitLen / 4294967296)
	local lo = bitLen % 4294967296
	local h1b, h2b, h3b, h4b = u32beBytes(hi)
	local l1, l2, l3, l4 = u32beBytes(lo)
	local full = msg .. "\128" .. string.rep("\0", padZero) .. string.char(h1b, h2b, h3b, h4b, l1, l2, l3, l4)

	local h0, h1, h2, h3, h4, h5, h6, h7 =
		0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
		0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19

	local w = table.create(64, 0)
	for offset = 1, #full, 64 do
		for i = 1, 16 do
			w[i] = readU32be(full, offset + (i - 1) * 4)
		end
		for i = 17, 64 do
			local v15 = w[i - 15]
			local v2 = w[i - 2]
			local s0 = bxor(rrotate(v15, 7), rrotate(v15, 18), rshift(v15, 3))
			local s1 = bxor(rrotate(v2, 17), rrotate(v2, 19), rshift(v2, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
		end

		local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
		for i = 1, 64 do
			local S1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bnot(e), g))
			local temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) % 4294967296
			local S0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			local temp2 = (S0 + maj) % 4294967296

			h = g; g = f; f = e
			e = (d + temp1) % 4294967296
			d = c; c = b; b = a
			a = (temp1 + temp2) % 4294967296
		end

		h0 = (h0 + a) % 4294967296
		h1 = (h1 + b) % 4294967296
		h2 = (h2 + c) % 4294967296
		h3 = (h3 + d) % 4294967296
		h4 = (h4 + e) % 4294967296
		h5 = (h5 + f) % 4294967296
		h6 = (h6 + g) % 4294967296
		h7 = (h7 + h) % 4294967296
	end

	local out = table.create(8)
	local hs = { h0, h1, h2, h3, h4, h5, h6, h7 }
	for i = 1, 8 do
		local b1, b2, b3, b4 = u32beBytes(hs[i])
		out[i] = string.char(b1, b2, b3, b4)
	end
	return table.concat(out)
end

-- ============================================================================
-- 64-bit arithmetic helpers (hi32, lo32) for SHA-512 / SHA-384 / BLAKE2b
-- ============================================================================
local function add64(ah: number, al: number, bh: number, bl: number): (number, number)
	local lo = al + bl
	local carry = if lo >= 4294967296 then 1 else 0
	if carry == 1 then
		lo -= 4294967296
	end
	local hi = (ah + bh + carry) % 4294967296
	return hi, lo
end

local function rotr64(hi: number, lo: number, n: number): (number, number)
	if n == 0 then
		return hi, lo
	elseif n == 32 then
		return lo, hi
	elseif n < 32 then
		local rhi = bor(rshift(hi, n), lshift(lo, 32 - n))
		local rlo = bor(rshift(lo, n), lshift(hi, 32 - n))
		return rhi, rlo
	else
		local m = n - 32
		local rhi = bor(rshift(lo, m), lshift(hi, 32 - m))
		local rlo = bor(rshift(hi, m), lshift(lo, 32 - m))
		return rhi, rlo
	end
end

local function shr64(hi: number, lo: number, n: number): (number, number)
	if n >= 32 then
		return 0, rshift(hi, n - 32)
	end
	return rshift(hi, n), bor(rshift(lo, n), lshift(hi, 32 - n))
end

-- ============================================================================
-- SHA-512 / SHA-384 (FIPS 180-4)
-- ============================================================================
local SHA512_KH = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
	0xca273ece, 0xd186b8c7, 0xeada7dd6, 0xf57d4f7f, 0x06f067aa, 0x0a637dc5, 0x113f9804, 0x1b710b35,
	0x28db77f5, 0x32caab7b, 0x3c9ebe0a, 0x431d67c4, 0x4cc5d4be, 0x597f299c, 0x5fcb6fab, 0x6c44198c,
}
local SHA512_KL = {
	0xd728ae22, 0x23ef65cd, 0xec4d3b2f, 0x8189dbbc, 0xf348b538, 0xb605d019, 0xaf194f9b, 0xda6d8118,
	0xa3030242, 0x45706fbe, 0x4ee4b28c, 0xd5ffb4e2, 0xf27b896f, 0x3b1696b1, 0x25c71235, 0xcf692694,
	0x9ef14ad2, 0x384f25e3, 0x8b8cd5b5, 0x77ac9c65, 0x592b0275, 0x6ea6e483, 0xbd41fbd4, 0x831153b5,
	0xee66dfab, 0x2db43210, 0x98fb213f, 0xbeef0ee4, 0x3da88fc2, 0x930aa725, 0xe003826f, 0x0a0e6e70,
	0x46d22ffc, 0x5c26c926, 0x5ac42aed, 0x9d95b3df, 0x8baf63de, 0x3c77b2a8, 0x47edaee6, 0x1482353b,
	0x4cf10364, 0xbc423001, 0xd0f89791, 0x0654be30, 0xd6ef5218, 0x5565a910, 0x5771202a, 0x32bbd1b8,
	0xb8d2d0c8, 0x5141ab53, 0xdf8eeb99, 0xe19b48a8, 0xc5c95a63, 0xe3418acb, 0x7763e373, 0xd6b2b8a3,
	0x5defb2fc, 0x43172f60, 0xa1f0ab72, 0x1a6439ec, 0x23631e28, 0xde82bde9, 0xb2c67915, 0xe372532b,
	0xea26619c, 0x21c0c207, 0xcde0eb1e, 0xee6ed178, 0x72176fba, 0xa2c898a6, 0xbef90dae, 0x131c471b,
	0x23047d84, 0x40c72493, 0x15c9bebc, 0x9c100d4c, 0xcb3e42b6, 0xfc657e2a, 0x3ad6faec, 0x4a475817,
}

local function sha2_512Core(msg: string, initH: { number }, initL: { number }, outWords: number): string
	local len = #msg
	local bitLen = len * 8
	local padZero = (111 - len) % 128
	local hi = math.floor(bitLen / 4294967296)
	local lo = bitLen % 4294967296
	local h1b, h2b, h3b, h4b = u32beBytes(hi)
	local l1, l2, l3, l4 = u32beBytes(lo)
	local full = msg
		.. "\128"
		.. string.rep("\0", padZero)
		.. string.rep("\0", 8)
		.. string.char(h1b, h2b, h3b, h4b, l1, l2, l3, l4)

	local hh = table.clone(initH)
	local hl = table.clone(initL)
	local wh = table.create(80, 0)
	local wl = table.create(80, 0)

	for off = 1, #full, 128 do
		for i = 1, 16 do
			local p = off + (i - 1) * 8
			wh[i] = readU32be(full, p)
			wl[i] = readU32be(full, p + 4)
		end
		for i = 17, 80 do
			local h15, l15 = wh[i - 15], wl[i - 15]
			local r1h, r1l = rotr64(h15, l15, 1)
			local r8h, r8l = rotr64(h15, l15, 8)
			local s7h, s7l = shr64(h15, l15, 7)
			local s0h, s0l = bxor(r1h, r8h, s7h), bxor(r1l, r8l, s7l)

			local h2, w2l = wh[i - 2], wl[i - 2]
			local u1h, u1l = rotr64(h2, w2l, 19)
			local u2h, u2l = rotr64(h2, w2l, 61)
			local u3h, u3l = shr64(h2, w2l, 6)
			local s1h, s1l = bxor(u1h, u2h, u3h), bxor(u1l, u2l, u3l)

			local t1h, t1l = add64(wh[i - 16], wl[i - 16], s0h, s0l)
			local t2h, t2l = add64(wh[i - 7], wl[i - 7], s1h, s1l)
			wh[i], wl[i] = add64(t1h, t1l, t2h, t2l)
		end

		local ah, al = hh[1], hl[1]
		local bh, bl = hh[2], hl[2]
		local ch, cl = hh[3], hl[3]
		local dh, dl = hh[4], hl[4]
		local eh, el = hh[5], hl[5]
		local fh, fl = hh[6], hl[6]
		local gh, gl = hh[7], hl[7]
		local ph, pl = hh[8], hl[8]

		for i = 1, 80 do
			local e1h, e1l = rotr64(eh, el, 14)
			local e2h, e2l = rotr64(eh, el, 18)
			local e3h, e3l = rotr64(eh, el, 41)
			local S1h, S1l = bxor(e1h, e2h, e3h), bxor(e1l, e2l, e3l)

			local chh = bxor(band(eh, fh), band(bnot(eh), gh))
			local chl = bxor(band(el, fl), band(bnot(el), gl))

			local t1h, t1l = add64(ph, pl, S1h, S1l)
			t1h, t1l = add64(t1h, t1l, chh, chl)
			t1h, t1l = add64(t1h, t1l, SHA512_KH[i], SHA512_KL[i])
			t1h, t1l = add64(t1h, t1l, wh[i], wl[i])

			local a1h, a1l = rotr64(ah, al, 28)
			local a2h, a2l = rotr64(ah, al, 34)
			local a3h, a3l = rotr64(ah, al, 39)
			local S0h, S0l = bxor(a1h, a2h, a3h), bxor(a1l, a2l, a3l)

			local majh = bxor(band(ah, bh), band(ah, ch), band(bh, ch))
			local majl = bxor(band(al, bl), band(al, cl), band(bl, cl))
			local t2h, t2l = add64(S0h, S0l, majh, majl)

			ph, pl = gh, gl
			gh, gl = fh, fl
			fh, fl = eh, el
			eh, el = add64(dh, dl, t1h, t1l)
			dh, dl = ch, cl
			ch, cl = bh, bl
			bh, bl = ah, al
			ah, al = add64(t1h, t1l, t2h, t2l)
		end

		hh[1], hl[1] = add64(hh[1], hl[1], ah, al)
		hh[2], hl[2] = add64(hh[2], hl[2], bh, bl)
		hh[3], hl[3] = add64(hh[3], hl[3], ch, cl)
		hh[4], hl[4] = add64(hh[4], hl[4], dh, dl)
		hh[5], hl[5] = add64(hh[5], hl[5], eh, el)
		hh[6], hl[6] = add64(hh[6], hl[6], fh, fl)
		hh[7], hl[7] = add64(hh[7], hl[7], gh, gl)
		hh[8], hl[8] = add64(hh[8], hl[8], ph, pl)
	end

	local out = table.create(outWords)
	for i = 1, outWords do
		local b1, b2, b3, b4 = u32beBytes(hh[i])
		local b5, b6, b7, b8 = u32beBytes(hl[i])
		out[i] = string.char(b1, b2, b3, b4, b5, b6, b7, b8)
	end
	return table.concat(out)
end

function crypto.sha512(msg: string): string
	return sha2_512Core(
		msg,
		{ 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 },
		{ 0xf3bcc908, 0x84caa73b, 0xfe94f82b, 0x5f1d36f1, 0xade682d1, 0x2b3e6c1f, 0xfb41bd6b, 0x137e2179 },
		8
	)
end

function crypto.sha384(msg: string): string
	return sha2_512Core(
		msg,
		{ 0xcbbb9d5d, 0x629a292a, 0x9159015a, 0x152fecd8, 0x67332667, 0x8eb44a87, 0xdb0c2e0d, 0x47b5481d },
		{ 0xc1059ed8, 0x367cd507, 0x3070dd17, 0xf70e5939, 0xffc00b31, 0x68581511, 0x64f98fa7, 0xbefa4fa4 },
		6
	)
end

-- ============================================================================
-- BLAKE2b (RFC 7693, default 32 bytes / 256-bit)
-- ============================================================================
local B2B_IVH = {
	0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
	0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
}
local B2B_IVL = {
	0xf3bcc908, 0x84caa73b, 0xfe94f82b, 0x5f1d36f1,
	0xade682d1, 0x2b3e6c1f, 0xfb41bd6b, 0x137e2179,
}
local B2B_SIGMA = {
	{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 },
	{ 15, 11, 5, 9, 10, 16, 14, 7, 2, 13, 1, 3, 12, 8, 6, 4 },
	{ 12, 9, 13, 1, 6, 3, 16, 14, 11, 15, 4, 7, 8, 2, 10, 5 },
	{ 8, 10, 4, 2, 14, 13, 12, 15, 3, 7, 6, 11, 5, 1, 16, 9 },
	{ 10, 1, 6, 8, 3, 5, 11, 16, 15, 2, 12, 13, 7, 9, 4, 14 },
	{ 3, 13, 7, 11, 1, 12, 9, 4, 5, 14, 8, 6, 16, 15, 2, 10 },
	{ 13, 6, 2, 16, 15, 14, 5, 11, 1, 8, 7, 4, 10, 3, 9, 12 },
	{ 14, 12, 8, 15, 13, 2, 4, 10, 6, 1, 16, 5, 9, 7, 3, 11 },
	{ 7, 16, 15, 10, 12, 4, 1, 9, 13, 3, 14, 8, 2, 5, 11, 6 },
	{ 11, 3, 9, 5, 8, 7, 2, 6, 16, 12, 10, 15, 4, 13, 14, 1 },
	{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 },
	{ 15, 11, 5, 9, 10, 16, 14, 7, 2, 13, 1, 3, 12, 8, 6, 4 },
}

function crypto.blake2b(msg: string, outLen: number?): string
	local cbOut = outLen or 32
	local hh = table.clone(B2B_IVH)
	local hl = table.clone(B2B_IVL)
	hl[1] = bxor(hl[1], bor(0x01010000, cbOut))

	local len = #msg
	local numBlocks = math.max(1, math.ceil(len / 128))
	local vh = table.create(16, 0)
	local vl = table.create(16, 0)
	local mh = table.create(16, 0)
	local ml = table.create(16, 0)

	local function mix(a: number, b: number, c: number, d: number, xh: number, xl: number, yh: number, yl: number)
		local s1h, s1l = add64(vh[a], vl[a], vh[b], vl[b])
		vh[a], vl[a] = add64(s1h, s1l, xh, xl)
		vh[d], vl[d] = rotr64(bxor(vh[d], vh[a]), bxor(vl[d], vl[a]), 32)
		vh[c], vl[c] = add64(vh[c], vl[c], vh[d], vl[d])
		vh[b], vl[b] = rotr64(bxor(vh[b], vh[c]), bxor(vl[b], vl[c]), 24)
		local s2h, s2l = add64(vh[a], vl[a], vh[b], vl[b])
		vh[a], vl[a] = add64(s2h, s2l, yh, yl)
		vh[d], vl[d] = rotr64(bxor(vh[d], vh[a]), bxor(vl[d], vl[a]), 16)
		vh[c], vl[c] = add64(vh[c], vl[c], vh[d], vl[d])
		vh[b], vl[b] = rotr64(bxor(vh[b], vh[c]), bxor(vl[b], vl[c]), 63)
	end

	local th = 0
	local tl = 0
	for blk = 1, numBlocks do
		local off = (blk - 1) * 128 + 1
		local slice = string.sub(msg, off, off + 127)
		local isLast = (blk == numBlocks)
		th, tl = add64(th, tl, 0, #slice)
		if #slice < 128 then
			slice = slice .. string.rep("\0", 128 - #slice)
		end
		for i = 1, 16 do
			local p = (i - 1) * 8 + 1
			ml[i] = readU32le(slice, p)
			mh[i] = readU32le(slice, p + 4)
		end
		for i = 1, 8 do
			vh[i], vl[i] = hh[i], hl[i]
			vh[i + 8], vl[i + 8] = B2B_IVH[i], B2B_IVL[i]
		end
		vh[13], vl[13] = bxor(vh[13], th), bxor(vl[13], tl)
		if isLast then
			vh[15], vl[15] = bnot(vh[15]), bnot(vl[15])
		end
		for r = 1, 12 do
			local sig = B2B_SIGMA[r]
			mix(1, 5,  9, 13, mh[sig[1]],  ml[sig[1]],  mh[sig[2]],  ml[sig[2]])
			mix(2, 6, 10, 14, mh[sig[3]],  ml[sig[3]],  mh[sig[4]],  ml[sig[4]])
			mix(3, 7, 11, 15, mh[sig[5]],  ml[sig[5]],  mh[sig[6]],  ml[sig[6]])
			mix(4, 8, 12, 16, mh[sig[7]],  ml[sig[7]],  mh[sig[8]],  ml[sig[8]])
			mix(1, 6, 11, 16, mh[sig[9]],  ml[sig[9]],  mh[sig[10]], ml[sig[10]])
			mix(2, 7, 12, 13, mh[sig[11]], ml[sig[11]], mh[sig[12]], ml[sig[12]])
			mix(3, 8,  9, 14, mh[sig[13]], ml[sig[13]], mh[sig[14]], ml[sig[14]])
			mix(4, 5, 10, 15, mh[sig[15]], ml[sig[15]], mh[sig[16]], ml[sig[16]])
		end
		for i = 1, 8 do
			hh[i] = bxor(hh[i], vh[i], vh[i + 8])
			hl[i] = bxor(hl[i], vl[i], vl[i + 8])
		end
	end

	local raw = table.create(8)
	for i = 1, 8 do
		local b1, b2, b3, b4 = u32leBytes(hl[i])
		local b5, b6, b7, b8 = u32leBytes(hh[i])
		raw[i] = string.char(b1, b2, b3, b4, b5, b6, b7, b8)
	end
	return string.sub(table.concat(raw), 1, cbOut)
end

-- ============================================================================
-- BLAKE3 (Official 256-bit tree hash)
-- ============================================================================
local B3_IV = {
	0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
	0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
}
local B3_PERM = { 3, 7, 4, 11, 8, 1, 5, 14, 2, 12, 13, 6, 10, 15, 16, 9 }

local function b3Compress(cv: { number }, block: string, blockLen: number, counterLo: number, counterHi: number, flags: number): { number }
	local m = table.create(16, 0)
	local padded = if #block < 64 then block .. string.rep("\0", 64 - #block) else block
	for i = 1, 16 do
		m[i] = readU32le(padded, (i - 1) * 4 + 1)
	end
	local s = {
		cv[1], cv[2], cv[3], cv[4],
		cv[5], cv[6], cv[7], cv[8],
		B3_IV[1], B3_IV[2], B3_IV[3], B3_IV[4],
		counterLo, counterHi, blockLen, flags,
	}
	local function g(a: number, b: number, c: number, d: number, mx: number, my: number)
		s[a] = (s[a] + s[b] + mx) % 4294967296
		s[d] = rrotate(bxor(s[d], s[a]), 16)
		s[c] = (s[c] + s[d]) % 4294967296
		s[b] = rrotate(bxor(s[b], s[c]), 12)
		s[a] = (s[a] + s[b] + my) % 4294967296
		s[d] = rrotate(bxor(s[d], s[a]), 8)
		s[c] = (s[c] + s[d]) % 4294967296
		s[b] = rrotate(bxor(s[b], s[c]), 7)
	end
	for round = 1, 7 do
		g(1, 5,  9, 13, m[1],  m[2])
		g(2, 6, 10, 14, m[3],  m[4])
		g(3, 7, 11, 15, m[5],  m[6])
		g(4, 8, 12, 16, m[7],  m[8])
		g(1, 6, 11, 16, m[9],  m[10])
		g(2, 7, 12, 13, m[11], m[12])
		g(3, 8,  9, 14, m[13], m[14])
		g(4, 5, 10, 15, m[15], m[16])
		if round < 7 then
			local nm = table.create(16, 0)
			for i = 1, 16 do
				nm[i] = m[B3_PERM[i]]
			end
			m = nm
		end
	end
	for i = 1, 8 do
		s[i] = bxor(s[i], s[i + 8])
		s[i + 8] = bxor(s[i + 8], cv[i])
	end
	return s
end

local function b3WordsToStr(words: { number }, count: number): string
	local out = table.create(count)
	for i = 1, count do
		local b1, b2, b3, b4 = u32leBytes(words[i])
		out[i] = string.char(b1, b2, b3, b4)
	end
	return table.concat(out)
end

function crypto.blake3(msg: string, outLen: number?): string
	local cbOut = outLen or 32
	local CHUNK_START = 1
	local CHUNK_END = 2
	local PARENT = 4
	local ROOT = 8

	local total = #msg
	local numChunks = math.max(1, math.ceil(total / 1024))
	local stack: { { number } } = {}

	local rootInputCv: { number } = B3_IV
	local rootBlock = ""
	local rootBlockLen = 0
	local rootFlags = 0

	for chunkIdx = 0, numChunks - 1 do
		local chunkOff = chunkIdx * 1024 + 1
		local chunk = string.sub(msg, chunkOff, chunkOff + 1023)
		local cv = table.clone(B3_IV)
		local nBlocks = math.max(1, math.ceil(#chunk / 64))
		local ctrLo = chunkIdx % 4294967296
		local ctrHi = math.floor(chunkIdx / 4294967296)
		for bIdx = 0, nBlocks - 1 do
			local bOff = bIdx * 64 + 1
			local blk = string.sub(chunk, bOff, bOff + 63)
			local fl = 0
			if bIdx == 0 then
				fl = bor(fl, CHUNK_START)
			end
			if bIdx == nBlocks - 1 then
				fl = bor(fl, CHUNK_END)
			end
			if numChunks == 1 and bIdx == nBlocks - 1 then
				rootInputCv = cv
				rootBlock = blk
				rootBlockLen = #blk
				rootFlags = bor(fl, ROOT)
			else
				local out = b3Compress(cv, blk, #blk, ctrLo, ctrHi, fl)
				for i = 1, 8 do
					cv[i] = out[i]
				end
			end
		end
		if numChunks > 1 then
			table.insert(stack, cv)
			local c = chunkIdx + 1
			while c % 2 == 0 do
				local right = table.remove(stack) :: { number }
				local left = table.remove(stack) :: { number }
				local parentBlk = b3WordsToStr(left, 8) .. b3WordsToStr(right, 8)
				if chunkIdx == numChunks - 1 and #stack == 0 then
					rootInputCv = table.clone(B3_IV)
					rootBlock = parentBlk
					rootBlockLen = 64
					rootFlags = bor(PARENT, ROOT)
				else
					local out = b3Compress(B3_IV, parentBlk, 64, 0, 0, PARENT)
					local nextCv = table.create(8, 0)
					for i = 1, 8 do
						nextCv[i] = out[i]
					end
					table.insert(stack, nextCv)
				end
				c = math.floor(c / 2)
			end
		end
	end

	while #stack > 1 do
		local right = table.remove(stack) :: { number }
		local left = table.remove(stack) :: { number }
		local parentBlk = b3WordsToStr(left, 8) .. b3WordsToStr(right, 8)
		if #stack == 0 then
			rootInputCv = table.clone(B3_IV)
			rootBlock = parentBlk
			rootBlockLen = 64
			rootFlags = bor(PARENT, ROOT)
		else
			local out = b3Compress(B3_IV, parentBlk, 64, 0, 0, PARENT)
			local nextCv = table.create(8, 0)
			for i = 1, 8 do
				nextCv[i] = out[i]
			end
			table.insert(stack, nextCv)
		end
	end

	local pieces: { string } = {}
	local blkCounter = 0
	local produced = 0
	while produced < cbOut do
		local words = b3Compress(rootInputCv, rootBlock, rootBlockLen, blkCounter % 4294967296, math.floor(blkCounter / 4294967296), rootFlags)
		local s = b3WordsToStr(words, 16)
		table.insert(pieces, s)
		produced += 64
		blkCounter += 1
	end
	return string.sub(table.concat(pieces), 1, cbOut)
end

-- Hex wrappers
function crypto.md5Hex(msg: string): string return bytesToHex(crypto.md5(msg)) end
function crypto.sha1Hex(msg: string): string return bytesToHex(crypto.sha1(msg)) end
function crypto.sha256Hex(msg: string): string return bytesToHex(crypto.sha256(msg)) end
function crypto.sha384Hex(msg: string): string return bytesToHex(crypto.sha384(msg)) end
function crypto.sha512Hex(msg: string): string return bytesToHex(crypto.sha512(msg)) end
function crypto.blake2bHex(msg: string, outLen: number?): string return bytesToHex(crypto.blake2b(msg, outLen)) end
function crypto.blake3Hex(msg: string, outLen: number?): string return bytesToHex(crypto.blake3(msg, outLen)) end

function crypto.hmac(msg: string, key: string, hashFn: (string) -> string, blockSize: number): string
	local k = if #key > blockSize then hashFn(key) else key
	if #k < blockSize then
		k = k .. string.rep("\0", blockSize - #k)
	end
	local oPad = table.create(blockSize)
	local iPad = table.create(blockSize)
	for i = 1, blockSize do
		local kb = string.byte(k, i)
		oPad[i] = string.char(bxor(kb, 0x5c))
		iPad[i] = string.char(bxor(kb, 0x36))
	end
	local inner = hashFn(table.concat(iPad) .. msg)
	return hashFn(table.concat(oPad) .. inner)
end

-- ============================================================================
-- LZ4 Block Codec
-- ============================================================================
function crypto.lz4Compress(raw: string): string
	local len = #raw
	if len == 0 then
		return ""
	end
	local litToken = if len >= 15 then 0xF0 else lshift(len, 4)
	local parts: { string } = { string.char(litToken) }
	if len >= 15 then
		local rem = len - 15
		while rem >= 255 do
			table.insert(parts, "\255")
			rem -= 255
		end
		table.insert(parts, string.char(rem))
	end
	table.insert(parts, raw)
	return table.concat(parts)
end

function crypto.lz4Decompress(compressed: string, _origSize: number?): string
	local len = #compressed
	if len == 0 then
		return ""
	end
	local out: { string } = {}
	local outBytes = 0
	local pos = 1
	while pos <= len do
		local token = string.byte(compressed, pos)
		pos += 1
		local litLen = rshift(token, 4)
		if litLen == 15 then
			while pos <= len do
				local b = string.byte(compressed, pos)
				pos += 1
				litLen += b
				if b < 255 then
					break
				end
			end
		end
		if litLen > 0 then
			local litEnd = pos + litLen - 1
			if litEnd > len then
				error("lz4decompress: truncated literal block", 0)
			end
			local chunk = string.sub(compressed, pos, litEnd)
			table.insert(out, chunk)
			outBytes += #chunk
			pos = litEnd + 1
		end
		if pos > len then
			break
		end
		if pos + 1 > len then
			error("lz4decompress: truncated match offset", 0)
		end
		local offLo, offHi = string.byte(compressed, pos, pos + 1)
		local offset = offLo + offHi * 256
		pos += 2
		if offset == 0 or offset > outBytes then
			error("lz4decompress: invalid match offset", 0)
		end
		local matchLen = band(token, 15) + 4
		if band(token, 15) == 15 then
			while pos <= len do
				local b = string.byte(compressed, pos)
				pos += 1
				matchLen += b
				if b < 255 then
					break
				end
			end
		end
		local flat = table.concat(out)
		out = { flat }
		local copyStart = outBytes - offset + 1
		local copied = table.create(matchLen)
		for k = 0, matchLen - 1 do
			local srcPos = copyStart + (k % offset)
			copied[k + 1] = string.sub(flat, srcPos, srcPos)
		end
		local matchStr = table.concat(copied)
		table.insert(out, matchStr)
		outBytes += #matchStr
	end
	return table.concat(out)
end

-- ============================================================================
-- RFC 8878 Zstandard (Frame, Raw/RLE/Compressed blocks, Predefined + RLE + FSE)
-- ============================================================================
local ZSTD_MAGIC = 0xFD2FB528

-- RFC 8878 Appendix A Predefined FSE distributions
local PREDEF_LL_DIST = {
	4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1,
	2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2, 1, 1, 1, 1, 1,
	-1, -1, -1, -1,
} -- log = 6 (64)

local PREDEF_ML_DIST = {
	1, 4, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1,
	1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
	1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1,
	-1, -1, -1, -1, -1,
} -- log = 6 (64)

local PREDEF_OF_DIST = {
	1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1,
	1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1,
} -- log = 5 (32)

local LL_BASE = {
	0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
	16, 18, 20, 22, 24, 28, 32, 40, 48, 64, 128, 256, 512, 1024,
	2048, 4096, 8192, 16384, 32768, 65536,
}
local LL_BITS = {
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	1, 1, 1, 1, 2, 2, 3, 3, 4, 6, 7, 8, 9, 10,
	11, 12, 13, 14, 15, 16,
}

local ML_BASE = {
	3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18,
	19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32,
	33, 34, 35, 37, 39, 41, 43, 47, 51, 59, 67, 83, 99, 131,
	259, 515, 1027, 2051, 4099, 8195, 16387, 32771, 65539,
}
local ML_BITS = {
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 1, 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 7,
	8, 9, 10, 11, 12, 13, 14, 15, 16,
}

type FseEntry = { symbol: number, nbBits: number, newState: number }
type FseTable = { log: number, entries: { FseEntry } }

local function buildFseTable(norm: { number }, log: number): FseTable
	local size = lshift(1, log)
	local entries = {} :: { FseEntry }
	local symNext = table.create(#norm, 0)
	local highThreshold = size
	local symTab = table.create(size, 0)

	for s = 1, #norm do
		local prob = norm[s]
		if prob == -1 then
			highThreshold -= 1
			symTab[highThreshold + 1] = s - 1
			symNext[s] = 1
		elseif prob > 0 then
			symNext[s] = prob
		end
	end

	local pos = 0
	local step = rshift(size, 1) + rshift(size, 3) + 3
	local mask = size - 1
	for s = 1, #norm do
		local prob = norm[s]
		if prob > 0 then
			for _ = 1, prob do
				symTab[pos + 1] = s - 1
				repeat
					pos = band(pos + step, mask)
				until pos < highThreshold
			end
		end
	end

	for u = 1, size do
		local sym = symTab[u]
		local sIdx = sym + 1
		local nextState = symNext[sIdx]
		symNext[sIdx] = nextState + 1
		local hb = 0
		local tmp = nextState
		while tmp > 1 do
			tmp = rshift(tmp, 1)
			hb += 1
		end
		local nbBits = log - hb
		local baseline = lshift(nextState, nbBits) - size
		entries[u] = { symbol = sym, nbBits = nbBits, newState = baseline }
	end

	return { log = log, entries = entries }
end

local PREDEF_LL_TABLE = buildFseTable(PREDEF_LL_DIST, 6)
local PREDEF_ML_TABLE = buildFseTable(PREDEF_ML_DIST, 6)
local PREDEF_OF_TABLE = buildFseTable(PREDEF_OF_DIST, 5)

local function buildRleFseTable(sym: number): FseTable
	return {
		log = 0,
		entries = { { symbol = sym, nbBits = 0, newState = 0 } },
	}
end

local function llToCode(ll: number): (number, number, number)
	if ll <= 15 then
		return ll, 0, 0
	end
	for c = 17, #LL_BASE do
		local nxt = LL_BASE[c + 1]
		if nxt == nil or ll < nxt then
			local base = LL_BASE[c]
			return c - 1, LL_BITS[c], ll - base
		end
	end
	return #LL_BASE - 1, LL_BITS[#LL_BASE], ll - LL_BASE[#LL_BASE]
end

local function mlToCode(ml: number): (number, number, number)
	if ml <= 34 then
		return ml - 3, 0, 0
	end
	for c = 33, #ML_BASE do
		local nxt = ML_BASE[c + 1]
		if nxt == nil or ml < nxt then
			local base = ML_BASE[c]
			return c - 1, ML_BITS[c], ml - base
		end
	end
	return #ML_BASE - 1, ML_BITS[#ML_BASE], ml - ML_BASE[#ML_BASE]
end

local function ofToCode(offsetVal: number): (number, number, number)
	local bits = 0
	local v = offsetVal
	while v > 1 do
		v = rshift(v, 1)
		bits += 1
	end
	local base = lshift(1, bits)
	return bits, bits, offsetVal - base
end

-- Backwards bitstream reader for Zstd compressed sequences & Huffman
local function createBitReader(data: string, startPos: number, endPos: number)
	local bytePos = endPos
	local bitBuf = 0
	local bitCount = 0

	if endPos < startPos then
		error("zstd: empty bitstream", 0)
	end

	-- Consume sentinel '1' bit at the top of the last byte
	local lastByte = string.byte(data, bytePos)
	if lastByte == 0 then
		error("zstd: invalid zero last byte in bitstream", 0)
	end
	bytePos -= 1
	local topBit = 7
	while rshift(lastByte, topBit) == 0 do
		topBit -= 1
	end
	bitBuf = band(lastByte, lshift(1, topBit) - 1)
	bitCount = topBit

	local function ensure(n: number)
		while bitCount < n do
			if bytePos < startPos then
				bitBuf = lshift(bitBuf, 8)
				bitCount += 8
			else
				local b = string.byte(data, bytePos)
				bytePos -= 1
				bitBuf = bor(lshift(bitBuf, 8), b)
				bitCount += 8
			end
		end
	end

	local function readBits(n: number): number
		if n == 0 then
			return 0
		end
		ensure(n)
		bitCount -= n
		local val = band(rshift(bitBuf, bitCount), lshift(1, n) - 1)
		return val
	end

	return readBits
end

-- Forward LSB-first bitstream reader (for FSE compressed table descriptions)
local function createFwdBitReader(data: string, startPos: number, endPos: number)
	local bytePos = startPos
	local bitBuf = 0
	local bitCount = 0

	local function readBits(n: number): number
		if n == 0 then
			return 0
		end
		while bitCount < n do
			local b = if bytePos <= endPos then string.byte(data, bytePos) else 0
			bytePos += 1
			bitBuf = bor(bitBuf, lshift(b, bitCount))
			bitCount += 8
		end
		local mask = if n == 32 then 0xFFFFFFFF else lshift(1, n) - 1
		local val = band(bitBuf, mask)
		bitBuf = rshift(bitBuf, n)
		bitCount -= n
		return val
	end

	local function bytesConsumed(): number
		return (bytePos - startPos) - math.floor(bitCount / 8)
	end

	return readBits, bytesConsumed
end

local function readFseDescription(data: string, pos: number, endPos: number, maxSym: number, maxLog: number): (FseTable, number)
	local readBits, bytesConsumed = createFwdBitReader(data, pos, endPos)
	local accuracyLog = readBits(4) + 5
	if accuracyLog > maxLog then
		error("zstd: FSE table log too large", 0)
	end
	local total = lshift(1, accuracyLog)
	local remaining = total
	local norm = table.create(maxSym + 1, 0)
	local sym = 0

	while remaining > 0 and sym <= maxSym do
		local maxVal = remaining + 1
		local nbBits = 0
		local tmp = maxVal
		while tmp > 0 do
			tmp = rshift(tmp, 1)
			nbBits += 1
		end
		local thresh = lshift(1, nbBits) - 1 - maxVal
		local val = readBits(nbBits - 1)
		if val >= thresh then
			val += lshift(readBits(1), nbBits - 1)
			if val >= maxVal then
				val -= thresh
			end
		end
		local prob = val - 1
		sym += 1
		norm[sym] = prob
		if prob == -1 then
			remaining -= 1
		else
			remaining -= prob
		end
		if prob == 0 then
			while true do
				local zeros = readBits(2)
				sym += zeros
				if zeros < 3 then
					break
				end
			end
		end
	end
	if remaining ~= 0 then
		error("zstd: corrupt FSE distribution", 0)
	end
	return buildFseTable(norm, accuracyLog), pos + bytesConsumed()
end

-- Backwards bitstream writer (pairs directly with createBitReader!)
local function createBitWriter()
	local bytes: { number } = {}
	local cur = 0
	local bitCount = 0

	local function writeBits(val: number, n: number)
		if n == 0 then
			return
		end
		-- Accumulate LSB-first into bytes
		local mask = if n >= 32 then 0xFFFFFFFF else lshift(1, n) - 1
		local v = band(val, mask)
		local rem = n
		while rem > 0 do
			local avail = 8 - bitCount
			local take = if rem < avail then rem else avail
			local chunk = band(v, lshift(1, take) - 1)
			cur = bor(cur, lshift(chunk, bitCount))
			bitCount += take
			v = rshift(v, take)
			rem -= take
			if bitCount == 8 then
				table.insert(bytes, cur)
				cur = 0
				bitCount = 0
			end
		end
	end

	local function finish(): string
		writeBits(1, 1) -- sentinel '1' bit
		if bitCount > 0 then
			table.insert(bytes, cur)
		end
		local chars = table.create(#bytes)
		for i = 1, #bytes do
			chars[i] = string.char(bytes[i])
		end
		return table.concat(chars)
	end

	return writeBits, finish
end

type ZstdSeq = { ll: number, offVal: number, ml: number, llCode: number, llBits: number, llEx: number, ofCode: number, ofBits: number, ofEx: number, mlCode: number, mlBits: number, mlEx: number }

local function encodeSequencesRle(seqs: { ZstdSeq }): string?
	local n = #seqs
	if n == 0 then
		return nil
	end
	local s1 = seqs[1]
	for i = 2, n do
		local si = seqs[i]
		if si.llCode ~= s1.llCode or si.ofCode ~= s1.ofCode or si.mlCode ~= s1.mlCode then
			return nil
		end
	end
	local parts: { string } = {}
	if n < 128 then
		table.insert(parts, string.char(n))
	elseif n < 0x7F00 then
		table.insert(parts, string.char(bor(0x80, rshift(n, 8)), band(n, 255)))
	else
		local adj = n - 0x7F00
		table.insert(parts, string.char(255, band(adj, 255), rshift(adj, 8)))
	end
	-- RLE_Mode for LL (1<<6=64), OF (1<<4=16), ML (1<<2=4) -> 0x54
	table.insert(parts, string.char(0x54, s1.llCode, s1.ofCode, s1.mlCode))

	local writeBits, finish = createBitWriter()
	for i = n, 1, -1 do
		local si = seqs[i]
		writeBits(si.llEx, si.llBits)
		writeBits(si.mlEx, si.mlBits)
		writeBits(si.ofEx, si.ofBits)
	end
	table.insert(parts, finish())
	return table.concat(parts)
end

-- Build reverse FSE lookup: given (symbol, targetState) -> list or table of transitions
local function findFseInitState(tbl: FseTable, sym: number): number
	for idx, entry in tbl.entries do
		if entry.symbol == sym then
			return idx - 1
		end
	end
	return 0
end

local function findFseStep(tbl: FseTable, sym: number, targetState: number): (number?, number?)
	for idx, entry in tbl.entries do
		if entry.symbol == sym then
			local minS = entry.newState
			local maxS = minS + lshift(1, entry.nbBits) - 1
			if targetState >= minS and targetState <= maxS then
				return idx - 1, targetState - minS
			end
		end
	end
	return nil, nil
end

local function encodeSequencesPredef(seqs: { ZstdSeq }): string?
	local n = #seqs
	if n == 0 then
		return nil
	end
	local parts: { string } = {}
	if n < 128 then
		table.insert(parts, string.char(n))
	elseif n < 0x7F00 then
		table.insert(parts, string.char(bor(0x80, rshift(n, 8)), band(n, 255)))
	else
		local adj = n - 0x7F00
		table.insert(parts, string.char(255, band(adj, 255), rshift(adj, 8)))
	end
	-- Predefined_Mode for LL/OF/ML -> symMode = 0x00
	table.insert(parts, "\0")

	local writeBits, finish = createBitWriter()
	local last = seqs[n]
	local llState = findFseInitState(PREDEF_LL_TABLE, last.llCode)
	local ofState = findFseInitState(PREDEF_OF_TABLE, last.ofCode)
	local mlState = findFseInitState(PREDEF_ML_TABLE, last.mlCode)

	-- Reverse order of decoder reads:
	-- Decoder reads init(LL, OF, ML), then for i=1..n: extra(OF, ML, LL), then if i<n: update(LL, ML, OF).
	-- So writer pushes LAST seq extra bits first, then stepping backward i=n-1..1: update(OF, ML, LL) + extra(LL, ML, OF), then init(ML, OF, LL).
	writeBits(last.llEx, last.llBits)
	writeBits(last.mlEx, last.mlBits)
	writeBits(last.ofEx, last.ofBits)

	for i = n - 1, 1, -1 do
		local si = seqs[i]
		local pLl, uLl = findFseStep(PREDEF_LL_TABLE, si.llCode, llState)
		local pOf, uOf = findFseStep(PREDEF_OF_TABLE, si.ofCode, ofState)
		local pMl, uMl = findFseStep(PREDEF_ML_TABLE, si.mlCode, mlState)
		if pLl == nil or pOf == nil or pMl == nil then
			return nil
		end
		local llEntry = PREDEF_LL_TABLE.entries[(pLl :: number) + 1]
		local ofEntry = PREDEF_OF_TABLE.entries[(pOf :: number) + 1]
		local mlEntry = PREDEF_ML_TABLE.entries[(pMl :: number) + 1]
		writeBits(uOf :: number, ofEntry.nbBits)
		writeBits(uMl :: number, mlEntry.nbBits)
		writeBits(uLl :: number, llEntry.nbBits)
		writeBits(si.llEx, si.llBits)
		writeBits(si.mlEx, si.mlBits)
		writeBits(si.ofEx, si.ofBits)
		llState = pLl :: number
		ofState = pOf :: number
		mlState = pMl :: number
	end

	writeBits(mlState, 6)
	writeBits(ofState, 5)
	writeBits(llState, 6)
	table.insert(parts, finish())
	return table.concat(parts)
end

local function writeZstdBlockHeader(parts: { string }, isLast: boolean, blockType: number, blockSize: number)
	local header = bor(if isLast then 1 else 0, lshift(blockType, 1), lshift(blockSize, 3))
	table.insert(parts, string.char(band(header, 255), band(rshift(header, 8), 255), band(rshift(header, 16), 255)))
end

local function compressZstdChunk(chunk: string, isLast: boolean, outParts: { string })
	local len = #chunk
	if len == 0 then
		writeZstdBlockHeader(outParts, isLast, 0, 0)
		return
	end
	-- Check RLE
	local firstByte = string.byte(chunk, 1)
	local allSame = true
	for i = 2, len do
		if string.byte(chunk, i) ~= firstByte then
			allSame = false
			break
		end
	end
	if allSame and len > 3 then
		writeZstdBlockHeader(outParts, isLast, 1, len)
		table.insert(outParts, string.char(firstByte))
		return
	end

	-- Greedy LZ77 with 3-byte hash
	local head: { [number]: number } = {}
	local lits: { string } = {}
	local seqs: { ZstdSeq } = {}
	local rep1, rep2, rep3 = 1, 4, 8
	local anchor = 1
	local pos = 1
	local limit = len - 3

	while pos <= limit do
		local b1, b2, b3 = string.byte(chunk, pos, pos + 2)
		local h = bor(lshift(b1, 16), lshift(b2, 8), b3)
		local prev = head[h]
		head[h] = pos
		local matchPos: number? = nil
		if prev and pos - prev <= 65535 then
			local maxM = len - pos + 1
			local m = 3
			while m < maxM and string.byte(chunk, prev + m) == string.byte(chunk, pos + m) do
				m += 1
			end
			if m >= 4 or (m == 3 and pos - prev <= 1024) then
				matchPos = prev
				local ll = pos - anchor
				local offset = pos - prev
				if ll > 0 then
					table.insert(lits, string.sub(chunk, anchor, pos - 1))
				end
				-- Check repeat offsets
				local offVal: number
				if offset == rep1 and ll > 0 then
					offVal = 1
				elseif offset == rep2 and ll > 0 then
					offVal = 2
					rep2 = rep1
					rep1 = offset
				elseif offset == rep3 and ll > 0 then
					offVal = 3
					rep3 = rep2
					rep2 = rep1
					rep1 = offset
				elseif ll == 0 and offset == rep2 then
					offVal = 1
					rep2 = rep1
					rep1 = offset
				elseif ll == 0 and offset == rep3 then
					offVal = 2
					rep3 = rep2
					rep2 = rep1
					rep1 = offset
				else
					offVal = offset + 3
					rep3 = rep2
					rep2 = rep1
					rep1 = offset
				end
				local llC, llB, llE = llToCode(ll)
				local ofC, ofB, ofE = ofToCode(offVal)
				local mlC, mlB, mlE = mlToCode(m)
				table.insert(seqs, {
					ll = ll, offVal = offVal, ml = m,
					llCode = llC, llBits = llB, llEx = llE,
					ofCode = ofC, ofBits = ofB, ofEx = ofE,
					mlCode = mlC, mlBits = mlB, mlEx = mlE,
				})
				for k = pos + 1, math.min(pos + m - 1, limit) do
					local k1, k2, k3 = string.byte(chunk, k, k + 2)
					head[bor(lshift(k1, 16), lshift(k2, 8), k3)] = k
				end
				pos += m
				anchor = pos
			end
		end
		if matchPos == nil then
			pos += 1
		end
	end

	if #seqs > 0 then
		if anchor <= len then
			table.insert(lits, string.sub(chunk, anchor, len))
		end
		local litData = table.concat(lits)
		local litLen = #litData
		local litHeader: string
		if litLen < 32 then
			litHeader = string.char(lshift(litLen, 3))
		elseif litLen < 4096 then
			local hdr = bor(lshift(1, 2), lshift(litLen, 4))
			litHeader = string.char(band(hdr, 255), band(rshift(hdr, 8), 255))
		else
			local hdr = bor(lshift(3, 2), lshift(litLen, 4))
			litHeader = string.char(band(hdr, 255), band(rshift(hdr, 8), 255), band(rshift(hdr, 16), 255))
		end

		local seqBytes = encodeSequencesRle(seqs) or encodeSequencesPredef(seqs)
		if seqBytes then
			local blkPayload = litHeader .. litData .. seqBytes
			if #blkPayload < len then
				writeZstdBlockHeader(outParts, isLast, 2, #blkPayload)
				table.insert(outParts, blkPayload)
				return
			end
		end
	end

	writeZstdBlockHeader(outParts, isLast, 0, len)
	table.insert(outParts, chunk)
end

function crypto.zstdCompress(data: string, _level: number?): string
	local len = #data
	local parts: { string } = {}
	local m1, m2, m3, m4 = u32leBytes(ZSTD_MAGIC)
	table.insert(parts, string.char(m1, m2, m3, m4))

	-- Single_Segment_Flag = 1 (bit 5 = 0x20)
	if len < 256 then
		table.insert(parts, string.char(0x20, len))
	elseif len < 65792 then
		local adj = len - 256
		table.insert(parts, string.char(0x60, band(adj, 255), rshift(adj, 8)))
	else
		local f1, f2, f3, f4 = u32leBytes(len)
		table.insert(parts, string.char(0xA0, f1, f2, f3, f4))
	end

	if len == 0 then
		compressZstdChunk("", true, parts)
		return table.concat(parts)
	end

	local pos = 1
	while pos <= len do
		local endPos = math.min(pos + 65535, len)
		local isLast = (endPos == len)
		compressZstdChunk(string.sub(data, pos, endPos), isLast, parts)
		pos = endPos + 1
	end
	return table.concat(parts)
end

local function parseZstdHeader(data: string): (number, number?)
	if #data < 6 then
		error("zstd: buffer too short for Zstandard frame", 0)
	end
	if readU32le(data, 1) ~= ZSTD_MAGIC then
		error("zstd: invalid Zstandard magic header", 0)
	end
	local fhd = string.byte(data, 5)
	if band(fhd, 0x08) ~= 0 then
		error("zstd: reserved FHD bit set", 0)
	end
	local fcsFlag = rshift(fhd, 6)
	local singleSeg = band(rshift(fhd, 5), 1) == 1
	local dictFlag = band(fhd, 3)
	local pos = 6
	if not singleSeg then
		if pos > #data then error("zstd: truncated window descriptor", 0) end
		pos += 1
	end
	local dictSizes = { 0, 1, 2, 4 }
	pos += dictSizes[dictFlag + 1]
	local fcsSize = if fcsFlag == 0 then (if singleSeg then 1 else 0) elseif fcsFlag == 1 then 2 elseif fcsFlag == 2 then 4 else 8
	if pos + fcsSize - 1 > #data then
		error("zstd: truncated frame content size", 0)
	end
	local fcs: number? = nil
	if fcsSize == 1 then
		fcs = string.byte(data, pos)
	elseif fcsSize == 2 then
		local lo, hi = string.byte(data, pos, pos + 1)
		fcs = lo + hi * 256 + 256
	elseif fcsSize == 4 then
		fcs = readU32le(data, pos)
	elseif fcsSize == 8 then
		local lo = readU32le(data, pos)
		local hi = readU32le(data, pos + 4)
		fcs = lo + hi * 4294967296
	end
	pos += fcsSize
	return pos, fcs
end

function crypto.zstdDecompress(data: string): string
	local pos, _fcs = parseZstdHeader(data)
	local outChunks: { string } = {}
	local outLen = 0
	local rep1, rep2, rep3 = 1, 4, 8
	local prevLlTbl: FseTable? = nil
	local prevOfTbl: FseTable? = nil
	local prevMlTbl: FseTable? = nil
	local nTotal = #data

	while pos <= nTotal do
		if pos + 2 > nTotal then
			error("zstd: truncated block header", 0)
		end
		local b1, b2, b3 = string.byte(data, pos, pos + 2)
		pos += 3
		local hdr = bor(b1, lshift(b2, 8), lshift(b3, 16))
		local isLast = band(hdr, 1) == 1
		local blockType = band(rshift(hdr, 1), 3)
		local blockSize = rshift(hdr, 3)

		if blockType == 0 then
			if pos + blockSize - 1 > nTotal then
				error("zstd: truncated raw block", 0)
			end
			local s = string.sub(data, pos, pos + blockSize - 1)
			table.insert(outChunks, s)
			outLen += #s
			pos += blockSize
		elseif blockType == 1 then
			if pos > nTotal then
				error("zstd: truncated RLE block", 0)
			end
			local ch = string.sub(data, pos, pos)
			pos += 1
			local s = string.rep(ch, blockSize)
			table.insert(outChunks, s)
			outLen += #s
		elseif blockType == 2 then
			local blkEnd = pos + blockSize - 1
			if blkEnd > nTotal then
				error("zstd: truncated compressed block", 0)
			end
			-- Literals_Section_Header
			local lh0 = string.byte(data, pos)
			local litBlockType = band(lh0, 3)
			local sizeFormat = band(rshift(lh0, 2), 3)
			local regenSize: number
			if litBlockType == 0 or litBlockType == 1 then
				if band(sizeFormat, 1) == 0 then
					regenSize = rshift(lh0, 3)
					pos += 1
				elseif sizeFormat == 1 then
					local lh1 = string.byte(data, pos + 1)
					regenSize = rshift(bor(lh0, lshift(lh1, 8)), 4)
					pos += 2
				else
					local lh1, lh2 = string.byte(data, pos + 1, pos + 2)
					regenSize = rshift(bor(lh0, lshift(lh1, 8), lshift(lh2, 16)), 4)
					pos += 3
				end
			else
				error("zstd: compressed Huffman literals unsupported in compressed literal block", 0)
			end

			local literals: string
			if litBlockType == 0 then
				literals = string.sub(data, pos, pos + regenSize - 1)
				pos += regenSize
			else
				literals = string.rep(string.sub(data, pos, pos), regenSize)
				pos += 1
			end

			-- Sequences_Section_Header
			local nSeqByte = string.byte(data, pos)
			pos += 1
			local numSeq: number
			if nSeqByte == 0 then
				numSeq = 0
			elseif nSeqByte < 128 then
				numSeq = nSeqByte
			elseif nSeqByte < 255 then
				local bNext = string.byte(data, pos)
				pos += 1
				numSeq = lshift(nSeqByte - 0x80, 8) + bNext
			else
				local lo, hi = string.byte(data, pos, pos + 1)
				pos += 2
				numSeq = lo + hi * 256 + 0x7F00
			end

			local litIdx = 1
			if numSeq > 0 then
				local mode = string.byte(data, pos)
				pos += 1
				local llMode = band(rshift(mode, 6), 3)
				local ofMode = band(rshift(mode, 4), 3)
				local mlMode = band(rshift(mode, 2), 3)

				local function loadTbl(m: number, predef: FseTable, prev: FseTable?, maxSym: number, maxLog: number): FseTable
					if m == 0 then
						return predef
					elseif m == 1 then
						local sym = string.byte(data, pos)
						pos += 1
						return buildRleFseTable(sym)
					elseif m == 2 then
						local tbl, nextPos = readFseDescription(data, pos, blkEnd, maxSym, maxLog)
						pos = nextPos
						return tbl
					else
						if not prev then error("zstd: Repeat_Mode without prior FSE table", 0) end
						return prev
					end
				end

				local llTbl = loadTbl(llMode, PREDEF_LL_TABLE, prevLlTbl, 35, 9)
				local ofTbl = loadTbl(ofMode, PREDEF_OF_TABLE, prevOfTbl, 31, 8)
				local mlTbl = loadTbl(mlMode, PREDEF_ML_TABLE, prevMlTbl, 52, 9)
				prevLlTbl, prevOfTbl, prevMlTbl = llTbl, ofTbl, mlTbl

				local readBits = createBitReader(data, pos, blkEnd)
				local llState = readBits(llTbl.log)
				local ofState = readBits(ofTbl.log)
				local mlState = readBits(mlTbl.log)

				for i = 1, numSeq do
					local llE = llTbl.entries[llState + 1]
					local ofE = ofTbl.entries[ofState + 1]
					local mlE = mlTbl.entries[mlState + 1]

					local ofCode = ofE.symbol
					local mlCode = mlE.symbol
					local llCode = llE.symbol

					local ofExtra = readBits(ofCode)
					local mlExtra = readBits(ML_BITS[mlCode + 1] or 0)
					local llExtra = readBits(LL_BITS[llCode + 1] or 0)

					local rawOffVal = lshift(1, ofCode) + ofExtra
					local llVal = LL_BASE[llCode + 1] + llExtra
					local mlVal = ML_BASE[mlCode + 1] + mlExtra

					local actualOffset: number
					if rawOffVal > 3 then
						actualOffset = rawOffVal - 3
						rep3 = rep2
						rep2 = rep1
						rep1 = actualOffset
					else
						local adjIdx = rawOffVal + (if llVal == 0 then 1 else 0)
						if adjIdx == 1 then
							actualOffset = rep1
						elseif adjIdx == 2 then
							actualOffset = rep2
							rep2 = rep1
							rep1 = actualOffset
						elseif adjIdx == 3 then
							actualOffset = rep3
							rep3 = rep2
							rep2 = rep1
							rep1 = actualOffset
						else
							actualOffset = rep1 - 1
							rep3 = rep2
							rep2 = rep1
							rep1 = actualOffset
						end
					end

					if llVal > 0 then
						local litSlice = string.sub(literals, litIdx, litIdx + llVal - 1)
						table.insert(outChunks, litSlice)
						outLen += #litSlice
						litIdx += llVal
					end

					local flat = table.concat(outChunks)
					outChunks = { flat }
					local copyStart = outLen - actualOffset + 1
					if copyStart < 1 then
						error("zstd: invalid match offset", 0)
					end
					local copied = table.create(mlVal)
					for k = 0, mlVal - 1 do
						local p = copyStart + (k % actualOffset)
						copied[k + 1] = string.sub(flat, p, p)
					end
					local matchStr = table.concat(copied)
					table.insert(outChunks, matchStr)
					outLen += #matchStr

					if i < numSeq then
						llState = llE.newState + readBits(llE.nbBits)
						mlState = mlE.newState + readBits(mlE.nbBits)
						ofState = ofE.newState + readBits(ofE.nbBits)
					end
				end
			end

			if litIdx <= #literals then
				local remLit = string.sub(literals, litIdx)
				table.insert(outChunks, remLit)
				outLen += #remLit
			end
			pos = blkEnd + 1
		else
			error("zstd: reserved block type", 0)
		end

		if isLast then
			break
		end
	end

	return table.concat(outChunks)
end

function crypto.zstdDecompressedSize(data: string): number
	local _, fcs = parseZstdHeader(data)
	if fcs ~= nil then
		return fcs
	end
	return #crypto.zstdDecompress(data)
end

return crypto
