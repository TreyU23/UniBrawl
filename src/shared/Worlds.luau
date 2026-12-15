--!strict
-- Worlds, skill ranks and lobby geometry (OUTLINE: "Multiple worlds, certain skill rank
-- needed, new card packs gained the higher you go", "Main lobby safe zone").
--
-- Decisions (the outline does not define these):
--   * "Skill rank" = lifetime Skill Points (SP). SP only ever goes up (kills +10, assists +4),
--     so a rank can never be lost and a player is never locked out of a world they reached.
--   * Rank N is required for world N. Thresholds below are DEFAULTS.
--   * Each world drops an unopened pack every `every` kills made inside that world; higher
--     worlds drop better packs.
--   * Worlds are simple generated arenas (see server/WorldService.luau) so no map art is
--     required. Replace the generated geometry with your own models later.

local Config = require(script.Parent.Config)

local Worlds = {}

export type RankDef = {
	id: string,
	name: string,
	sp: number,
}

export type WorldDef = {
	id: string,
	index: number,
	name: string, -- generic display name
	realName: string, -- name from the outline
	rank: number, -- required rank index (1 = Rookie)
	color: number,
	dropPack: string,
	dropEvery: number,
}

Worlds.Ranks = {
	{ id = "rookie", name = "Rookie", sp = 0 },
	{ id = "bronze", name = "Bronze", sp = 250 },
	{ id = "silver", name = "Silver", sp = 800 },
	{ id = "gold", name = "Gold", sp = 2000 },
	{ id = "platinum", name = "Platinum", sp = 4500 },
	{ id = "diamond", name = "Diamond", sp = 9000 },
	{ id = "master", name = "Master", sp = 16000 },
} :: { RankDef }

Worlds.List = {
	{ id = "metropolis", index = 1, name = "Metropolis", realName = "Metropolis", rank = 1, color = 0x5F6B7A, dropPack = "common", dropEvery = 10 },
	{ id = "blocky", index = 2, name = "Blocky World", realName = "Minecraft World", rank = 2, color = 0x5DA130, dropPack = "common", dropEvery = 6 },
	{ id = "ring", index = 3, name = "The Ring", realName = "The ring", rank = 3, color = 0x2F6B8F, dropPack = "rare", dropEvery = 12 },
	{ id = "molten", index = 4, name = "Molten Planet", realName = "Mustafar", rank = 4, color = 0x8F2A12, dropPack = "rare", dropEvery = 8 },
	{ id = "mars", index = 5, name = "Mars", realName = "Mars", rank = 5, color = 0xB5532E, dropPack = "rare", dropEvery = 5 },
	{ id = "harbor", index = 6, name = "Navy Harbor", realName = "Marineford", rank = 6, color = 0x3E5C76, dropPack = "legendary", dropEvery = 25 },
	{ id = "battleworld", index = 7, name = "Battle World", realName = "BattleWorld", rank = 7, color = 0x6A1B9A, dropPack = "legendary", dropEvery = 15 },
} :: { WorldDef }

Worlds.ById = {} :: { [string]: WorldDef }
for _, w in ipairs(Worlds.List) do
	Worlds.ById[w.id] = w
end

-- Geometry (studs). Pure numbers so the same data drives server building and checks.
Worlds.Lobby = {
	size = 240, -- square side
	height = 150, -- safe zone volume height above the floor
}
Worlds.AfkZone = {
	x = -68,
	z = -68,
	size = 40,
}
Worlds.WorldSize = 320
Worlds.WorldSpacing = 1000

function Worlds.get(id: string): WorldDef?
	return Worlds.ById[id]
end

function Worlds.displayName(w: WorldDef): string
	if Config.UseRealNames then
		return w.realName
	end
	return w.name
end

function Worlds.center(index: number): (number, number)
	return index * Worlds.WorldSpacing, 0
end

function Worlds.rankIndex(sp: number): number
	local idx = 1
	for i, r in ipairs(Worlds.Ranks) do
		if sp >= r.sp then
			idx = i
		end
	end
	return idx
end

function Worlds.rankName(index: number): string
	local r = Worlds.Ranks[index]
	if r then
		return r.name
	end
	return "?"
end

-- Skill points needed for the next rank, or nil at max rank.
function Worlds.nextRankSp(sp: number): number?
	local idx = Worlds.rankIndex(sp)
	local nextRank = Worlds.Ranks[idx + 1]
	if nextRank then
		return nextRank.sp
	end
	return nil
end

function Worlds.canEnter(sp: number, world: WorldDef): boolean
	return Worlds.rankIndex(sp) >= world.rank
end

function Worlds.inLobby(x: number, y: number, z: number): boolean
	local half = Worlds.Lobby.size / 2
	return math.abs(x) <= half and math.abs(z) <= half and y >= -20 and y <= Worlds.Lobby.height
end

function Worlds.inAfkZone(x: number, y: number, z: number): boolean
	local half = Worlds.AfkZone.size / 2
	return math.abs(x - Worlds.AfkZone.x) <= half and math.abs(z - Worlds.AfkZone.z) <= half and y >= -5 and y <= 40
end

-- World index containing the point, or nil when the point is not inside any world arena.
function Worlds.worldIndexAt(x: number, z: number): number?
	local half = Worlds.WorldSize / 2
	for _, w in ipairs(Worlds.List) do
		local cx, cz = Worlds.center(w.index)
		if math.abs(x - cx) <= half and math.abs(z - cz) <= half then
			return w.index
		end
	end
	return nil
end

return Worlds
