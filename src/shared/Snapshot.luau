--!strict
-- Builds the sanitized slice of a profile that is sent to the owning client.
-- Groups let the server push only what changed.

local InventoryLogic = require(script.Parent.InventoryLogic)
local Types = require(script.Parent.Types)
local Util = require(script.Parent.Util)
local Worlds = require(script.Parent.Worlds)

local Snapshot = {}

Snapshot.Groups = {
	"wallet",
	"progress",
	"inventory",
	"packs",
	"afk",
	"potions",
	"quests",
	"settings",
	"events",
}

local builders: { [string]: (p: Types.Profile, out: { [string]: any }) -> () } = {
	wallet = function(p, out)
		out.coins = p.coins
	end,
	progress = function(p, out)
		out.sp = p.sp
		out.kills = p.kills
		out.assists = p.assists
		out.deaths = p.deaths
		out.rank = Worlds.rankIndex(p.sp)
		out.nextRankSp = Worlds.nextRankSp(p.sp) or 0
		out.worldKills = Util.deepCopy(p.worldKills)
	end,
	inventory = function(p, out)
		out.chars = Util.deepCopy(p.chars)
		out.equippedUid = p.equippedUid or ""
		out.slots = { used = InventoryLogic.used(p), max = InventoryLogic.capacity(p), extra = p.extraSlots }
	end,
	packs = function(p, out)
		out.packs = Util.deepCopy(p.packs)
		out.packsPaid = Util.deepCopy(p.packsPaid)
		out.pity = Util.deepCopy(p.pity)
		out.hasPending = p.pending ~= nil
	end,
	afk = function(p, out)
		out.afkTier = p.afkTier
	end,
	potions = function(p, out)
		out.potions = Util.deepCopy(p.potions)
	end,
	quests = function(p, out)
		out.quests = Util.deepCopy(p.quests)
	end,
	settings = function(p, out)
		out.settings = Util.deepCopy(p.settings)
		out.flags = Util.deepCopy(p.flags)
	end,
	events = function(p, out)
		out.eventTokens = Util.deepCopy(p.events.tokens)
		out.eventLockedBought = Util.deepCopy(p.events.lockedBought)
	end,
}

function Snapshot.build(p: Types.Profile, groups: { string }?): { [string]: any }
	local out: { [string]: any } = {}
	local wanted = groups or Snapshot.Groups
	for _, g in ipairs(wanted) do
		local b = builders[g]
		if b ~= nil then
			b(p, out)
		end
	end
	return out
end

return Snapshot
