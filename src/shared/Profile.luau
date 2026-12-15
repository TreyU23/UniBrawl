--!strict
-- Player save-data template and loading/repair. Pure (no DataStore calls here).

local Config = require(script.Parent.Config)
local Luck = require(script.Parent.Luck)
local Quests = require(script.Parent.Quests)
local Types = require(script.Parent.Types)
local Util = require(script.Parent.Util)

local Profile = {}

Profile.VERSION = 1
Profile.MAX_RECEIPTS = 100

function Profile.new(): Types.Profile
	return {
		version = Profile.VERSION,
		coins = 0,
		coinsEarned = 0,
		sp = 0,
		kills = 0,
		assists = 0,
		deaths = 0,
		chars = {},
		nextN = 1,
		extraSlots = 0,
		equippedUid = nil,
		packs = {},
		packsPaid = {},
		pity = { rare = 0, legendary = 0 },
		pending = nil,
		afkTier = 1,
		afkCarry = 0,
		afkSeconds = 0,
		potions = Luck.newState(),
		quests = Quests.newState(),
		settings = { autoRipPack = "common", autoSellMaxRarity = 0, autoSellDupes = false },
		flags = { starterClaimed = false, transcendentSelectCredit = false, transcendentSelectUsed = false },
		events = { tokens = {}, lockedBought = {} },
		worldKills = {},
		receipts = {},
	}
end

local function finiteNonNegative(v: any, default: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge or v < 0 then
		return default
	end
	return v
end

-- Takes whatever was loaded from the DataStore and returns a safe, complete profile.
-- Unknown keys are kept; missing keys are filled from the template; broken numbers repaired.
function Profile.reconcile(data: any): Types.Profile
	local profile: any
	if type(data) == "table" then
		profile = data
	else
		profile = {}
	end
	Util.fill(profile, Profile.new() :: any)

	profile.coins = math.floor(finiteNonNegative(profile.coins, 0))
	profile.coinsEarned = math.floor(finiteNonNegative(profile.coinsEarned, 0))
	profile.sp = math.floor(finiteNonNegative(profile.sp, 0))
	profile.kills = math.floor(finiteNonNegative(profile.kills, 0))
	profile.assists = math.floor(finiteNonNegative(profile.assists, 0))
	profile.deaths = math.floor(finiteNonNegative(profile.deaths, 0))
	profile.extraSlots = math.min(math.floor(finiteNonNegative(profile.extraSlots, 0)), Config.Inventory.MaxExtraSlots)
	profile.afkTier = math.clamp(math.floor(finiteNonNegative(profile.afkTier, 1)), 1, #Config.Coins.AfkRates)
	profile.afkCarry = finiteNonNegative(profile.afkCarry, 0)
	profile.afkSeconds = finiteNonNegative(profile.afkSeconds, 0)
	profile.nextN = math.max(1, math.floor(finiteNonNegative(profile.nextN, 1)))

	-- Repair characters: make sure each instance has every field and a sane level.
	local maxN = 0
	for uid, rawInst in pairs(profile.chars) do
		local inst: any = rawInst
		if type(inst) ~= "table" or type(inst.id) ~= "string" then
			profile.chars[uid] = nil
		else
			inst.uid = uid
			inst.level = math.clamp(math.floor(finiteNonNegative(inst.level, 1)), 1, Config.Inventory.MaxLevel)
			inst.xp = math.floor(finiteNonNegative(inst.xp, 0))
			inst.awakened = inst.awakened == true
			inst.locked = inst.locked == true
			inst.rb = inst.rb == true
			inst.n = math.floor(finiteNonNegative(inst.n, 0))
			if inst.n > maxN then
				maxN = inst.n
			end
		end
	end
	if profile.nextN <= maxN then
		profile.nextN = maxN + 1
	end
	if profile.equippedUid ~= nil and profile.chars[profile.equippedUid] == nil then
		profile.equippedUid = nil
	end

	-- Pack counters must be non-negative integers.
	for _, key in ipairs({ "packs", "packsPaid" }) do
		for id, n in pairs(profile[key]) do
			profile[key][id] = math.floor(finiteNonNegative(n, 0))
		end
	end
	for id, paid in pairs(profile.packsPaid) do
		local total = profile.packs[id] or 0
		if paid > total then
			profile.packsPaid[id] = total
		end
	end

	local s = profile.settings
	if type(s.autoRipPack) ~= "string" then
		s.autoRipPack = "common"
	end
	s.autoSellMaxRarity = math.clamp(math.floor(finiteNonNegative(s.autoSellMaxRarity, 0)), 0, 7)
	s.autoSellDupes = s.autoSellDupes == true

	return profile :: Types.Profile
end

return Profile
