--!strict
-- Rarity ladder (OUTLINE): common, rare, epic, legendary, mythic, celestial, transcendent.

local Rarity = {}

export type RarityId = "common" | "rare" | "epic" | "legendary" | "mythic" | "celestial" | "transcendent"

export type RarityInfo = {
	id: RarityId,
	name: string,
	index: number,
	color: number, -- 0xRRGGBB
}

Rarity.List = {
	{ id = "common", name = "Common", index = 1, color = 0xB0B7BF },
	{ id = "rare", name = "Rare", index = 2, color = 0x3FA7FF },
	{ id = "epic", name = "Epic", index = 3, color = 0xB05CFF },
	{ id = "legendary", name = "Legendary", index = 4, color = 0xFFB62E },
	{ id = "mythic", name = "Mythic", index = 5, color = 0xFF4F6D },
	{ id = "celestial", name = "Celestial", index = 6, color = 0x4FFFE0 },
	{ id = "transcendent", name = "Transcendent", index = 7, color = 0xFFFFFF },
} :: { RarityInfo }

Rarity.Ids = {} :: { RarityId }
Rarity.ById = {} :: { [string]: RarityInfo }
for _, info in ipairs(Rarity.List) do
	table.insert(Rarity.Ids, info.id)
	Rarity.ById[info.id] = info
end

-- Index of the first rarity affected by luck potions (epic and above).
Rarity.LuckStartIndex = 3

function Rarity.get(id: string): RarityInfo?
	return Rarity.ById[id]
end

function Rarity.index(id: string): number
	local info = Rarity.ById[id]
	if info then
		return info.index
	end
	return 0
end

function Rarity.isValid(id: any): boolean
	return type(id) == "string" and Rarity.ById[id] ~= nil
end

-- Turns arbitrary non-negative weights into percentages that sum to exactly 100.
function Rarity.normalize(weights: { [string]: number }): { [string]: number }
	local total = 0
	for _, w in pairs(weights) do
		if w > 0 then
			total += w
		end
	end
	local out: { [string]: number } = {}
	for id, w in pairs(weights) do
		if total > 0 and w > 0 then
			out[id] = w / total * 100
		else
			out[id] = 0
		end
	end
	return out
end

return Rarity
