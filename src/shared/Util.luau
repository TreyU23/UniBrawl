--!strict
-- Small pure helpers shared by client and server. No Roblox services are used here
-- so the module can be unit tested outside Studio (see tests/).

local Util = {}

export type Rng = Random

-- Creates a Random generator. `Random` is a Roblox global; tests inject a stand-in.
function Util.newRng(seed: number?): Rng
	if seed ~= nil then
		return Random.new(seed)
	end
	return Random.new()
end

function Util.deepCopy<T>(value: T): T
	local untyped: any = value
	if type(untyped) ~= "table" then
		return value
	end
	local out: { [any]: any } = {}
	for k, v in pairs(untyped) do
		out[k] = Util.deepCopy(v)
	end
	return out :: any
end

-- Recursively adds any key present in `defaults` but missing in `target`.
-- Existing values are never overwritten. Templates passed here must only contain empty
-- arrays (never pre-filled lists), otherwise saved lists would be padded with template items.
function Util.fill(target: { [any]: any }, defaults: { [any]: any })
	for k, v in pairs(defaults) do
		local existing = target[k]
		if existing == nil then
			target[k] = Util.deepCopy(v)
		elseif type(existing) == "table" and type(v) == "table" then
			Util.fill(existing, v)
		end
	end
end

function Util.clamp(n: number, lo: number, hi: number): number
	if n < lo then
		return lo
	end
	if n > hi then
		return hi
	end
	return n
end

function Util.count(t: { [any]: any }): number
	local n = 0
	for _ in pairs(t) do
		n += 1
	end
	return n
end

function Util.sortedKeys(t: { [string]: any }): { string }
	local keys: { string } = {}
	for k in pairs(t) do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

function Util.contains<T>(list: { T }, value: T): boolean
	for _, v in ipairs(list) do
		if v == value then
			return true
		end
	end
	return false
end

-- Picks a key according to weights. Weights may be any non-negative numbers.
-- Returns nil if the total weight is zero.
function Util.weightedPick(keys: { string }, weights: { [string]: number }, rng: Rng): string?
	local total = 0
	for _, k in ipairs(keys) do
		local w = weights[k] or 0
		if w > 0 then
			total += w
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	local acc = 0
	local last: string? = nil
	for _, k in ipairs(keys) do
		local w = weights[k] or 0
		if w > 0 then
			acc += w
			last = k
			if roll < acc then
				return k
			end
		end
	end
	return last
end

-- Deterministic shuffle (Fisher-Yates driven by a small LCG) so every server picks the
-- same daily/weekly quests for a given period key.
function Util.seededShuffle<T>(list: { T }, seed: number): { T }
	local out: { T } = table.clone(list)
	local state = (math.floor(seed) % 2147483647)
	if state <= 0 then
		state += 2147483646
	end
	local function nextInt(n: number): number
		state = (state * 48271) % 2147483647
		return (state % n) + 1
	end
	for i = #out, 2, -1 do
		local j = nextInt(i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

function Util.formatNumber(n: number): string
	local negative = n < 0
	local s = tostring(math.floor(math.abs(n) + 0.5))
	local out = s
	while true do
		local replaced, count = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
		out = replaced
		if count == 0 then
			break
		end
	end
	if negative then
		out = "-" .. out
	end
	return out
end

function Util.formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h = seconds // 3600
	local m = (seconds % 3600) // 60
	local s = seconds % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

function Util.round(n: number, places: number?): number
	local mult = 10 ^ (places or 0)
	return math.floor(n * mult + 0.5) / mult
end

-- Splits 0xRRGGBB into r, g, b (0-255). Use with Color3.fromRGB(Util.rgb(hex)).
function Util.rgb(hex: number): (number, number, number)
	local r = (hex // 65536) % 256
	local g = (hex // 256) % 256
	local b = hex % 256
	return r, g, b
end

-- Stable 32-bit string hash (djb2). Used for deterministic cosmetic choices.
function Util.hashString(s: string): number
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 4294967296
	end
	return h
end

return Util
