--!strict
-- Pack definitions and drop-weight tables (OUTLINE "Rarity" + "Coins" sections).
--
-- IMPORTANT: the outline's percentages do not add up to 100 (common pack = 92.7,
-- rare pack = 83, legendary pack = 75). They are stored here exactly as written and
-- treated as RELATIVE WEIGHTS. The real odds are the weights divided by their total
-- (PackLogic.odds) and that normalized figure is what the shop displays, so the odds the
-- player sees always match what the server rolls.

local Config = require(script.Parent.Config)
local Rarity = require(script.Parent.Rarity)

local Packs = {}

export type PityDef = {
	group: string, -- counter name in profile.pity
	threshold: number, -- the Nth pack without a hit is guaranteed
	target: Rarity.RarityId, -- guaranteed rarity
}

export type PackDef = {
	id: string,
	name: string,
	description: string,
	weightsKey: string,
	coins: number?, -- nil = cannot be bought with coins
	productKey: string?, -- Config.Products key for Robux
	pity: PityDef?,
	eventId: string?, -- restrict the pool to this event's IPs
	order: number,
}

-- (OUTLINE) Raw weights, exactly as written in the design document.
Packs.Weights = {
	common = {
		common = 50,
		rare = 25,
		epic = 13,
		legendary = 3.5,
		mythic = 1.2,
		celestial = 0,
		transcendent = 0,
	},
	rare = {
		common = 15,
		rare = 25,
		epic = 30,
		legendary = 8,
		mythic = 3.5,
		celestial = 1.2,
		transcendent = 0.3,
	},
	legendary = {
		common = 0,
		rare = 0,
		epic = 0,
		legendary = 45,
		mythic = 20,
		celestial = 7,
		transcendent = 3,
	},
} :: { [string]: { [string]: number } }

Packs.Defs = {
	common = {
		id = "common",
		name = "Common Pack",
		description = "Base drop chances.",
		weightsKey = "common",
		coins = 500, -- (OUTLINE)
		productKey = "pack_common",
		pity = nil,
		eventId = nil,
		order = 1,
	},
	rare = {
		id = "rare",
		name = "Rare Pack",
		description = "Better odds. Pity: every 90th pack is a guaranteed Celestial.",
		weightsKey = "rare",
		coins = 2000, -- (OUTLINE)
		productKey = "pack_rare",
		pity = { group = "rare", threshold = 90, target = "celestial" }, -- (OUTLINE)
		eventId = nil,
		order = 2,
	},
	legendary = {
		id = "legendary",
		name = "Legendary Pack",
		description = "Legendary or better. Pity: every 50th pack is a guaranteed Transcendent.",
		weightsKey = "legendary",
		coins = 10000, -- (OUTLINE)
		productKey = "pack_legendary",
		pity = { group = "legendary", threshold = 50, target = "transcendent" }, -- (OUTLINE)
		eventId = nil,
		order = 3,
	},
	-- Event prize packs (OUTLINE: "Big Three prize: coins, legendary Big three pack").
	-- Not for sale; only awarded by events. They reuse the legendary weights but only drop
	-- characters from the event's IPs, and do not touch the pity counters.
	legendary_big_three = {
		id = "legendary_big_three",
		name = "Legendary Big Three Pack",
		description = "Event prize. Only Big Three characters.",
		weightsKey = "legendary",
		coins = nil,
		productKey = nil,
		pity = nil,
		eventId = "big_three",
		order = 10,
	},
	legendary_super_hero = {
		id = "legendary_super_hero",
		name = "Legendary Super Hero Pack",
		description = "Event prize. Only Super Hero characters.",
		weightsKey = "legendary",
		coins = nil,
		productKey = nil,
		pity = nil,
		eventId = "super_hero",
		order = 11,
	},
} :: { [string]: PackDef }

-- Packs shown in the shop, in order.
Packs.ShopOrder = { "common", "rare", "legendary" }

-- Every pack id that can be held in inventory.
Packs.AllIds = {} :: { string }
for id in pairs(Packs.Defs) do
	table.insert(Packs.AllIds, id)
end
table.sort(Packs.AllIds, function(a, b)
	return Packs.Defs[a].order < Packs.Defs[b].order
end)

function Packs.get(id: string): PackDef?
	return Packs.Defs[id]
end

function Packs.isKnown(id: any): boolean
	return type(id) == "string" and Packs.Defs[id] ~= nil
end

function Packs.baseWeights(def: PackDef): { [string]: number }
	return Packs.Weights[def.weightsKey]
end

-- Transcendent Select (OUTLINE: "Transcendent guarantee picked 50000 coins one time buy").
Packs.TranscendentSelectPrice = Config.Coins.TranscendentSelectPrice

return Packs
