--!strict
-- Character roster, parsed from the outline's "?RNG - any IP use a trading card pack system".
--
-- How the outline was parsed (review these - the outline is irregular):
--   * Each outline entry is "real name" optionally followed by a parody name on the next
--     line (e.g. "Iron man" / "Tin man"). Where the outline gave a parody name it is used
--     as the display name. Where the outline gave NO parody name, I invented a generic
--     stand-in (marked standIn = true). Edit `name` in the rows below to change any of them.
--   * Typos in the outline were corrected for the realName column only (Ichijo -> Ichigo,
--     Kempachie -> Kenpachi, Uruichi -> Yoruichi, Polneraf -> Polnareff, Freiren -> Frieren...).
--   * "Rarity" per character is NOT in the outline, so every rarity below is a DEFAULT.
--   * Starters are the five named in the outline: Luffy, Batman, Spiderman, Naruto, Ichigo.
--   * eventLock = the one character per event that is locked out of normal packs.
--
-- Config.UseRealNames switches display between `name` (parody/generic) and `realName`.

local Config = require(script.Parent.Config)
local Rarity = require(script.Parent.Rarity)
local Util = require(script.Parent.Util)

local Roster = {}

export type CharDef = {
	id: string,
	ip: string,
	realName: string,
	name: string,
	standIn: boolean,
	rarity: Rarity.RarityId,
	kit: string,
	element: string,
	passive: string?,
	starter: boolean,
	eventLock: string?,
}

export type IpDef = {
	id: string,
	name: string,
	realName: string,
	standIn: boolean,
}

export type SkinDef = {
	id: string,
	charId: string,
	name: string,
	tint: number,
}

export type Pool = { [string]: { string } }

Roster.Elements = {
	Fire = 0xFF5A2E,
	Ice = 0x8FE3FF,
	Lightning = 0xFFE94D,
	Shadow = 0x6B3FA0,
	Wind = 0xBFFFD6,
	Earth = 0x9B7B4A,
	Light = 0xFFF3B0,
	Water = 0x2E9BFF,
	Blood = 0xC4122F,
	Cosmic = 0xB36BFF,
	Steel = 0xC5CBD3,
	Poison = 0x7ED321,
} :: { [string]: number }

Roster.IPs = {} :: { [string]: IpDef }
Roster.IpOrder = {} :: { string }
Roster.Chars = {} :: { [string]: CharDef }
Roster.Order = {} :: { string }
Roster.Starters = {} :: { string }

-- A leading "~" in a name marks a stand-in I invented (outline gave no parody name).
local function parseName(raw: string): (string, boolean)
	if string.sub(raw, 1, 1) == "~" then
		return string.sub(raw, 2), true
	end
	return raw, false
end

local function ip(id: string, realName: string, name: string)
	local display, standIn = parseName(name)
	Roster.IPs[id] = { id = id, name = display, realName = realName, standIn = standIn }
	table.insert(Roster.IpOrder, id)
end

local function add(
	id: string,
	ipId: string,
	realName: string,
	name: string,
	rarity: Rarity.RarityId,
	kit: string,
	element: string,
	extra: { passive: string?, starter: boolean?, eventLock: string? }?
)
	local display, standIn = parseName(name)
	local def: CharDef = {
		id = id,
		ip = ipId,
		realName = realName,
		name = display,
		standIn = standIn,
		rarity = rarity,
		kit = kit,
		element = element,
		passive = extra and extra.passive,
		starter = extra ~= nil and extra.starter == true,
		eventLock = extra and extra.eventLock,
	}
	Roster.Chars[id] = def
	table.insert(Roster.Order, id)
end

-- ---------------------------------------------------------------------------
-- IPs (display names are generic stand-ins; the outline only named the real IPs)
-- ---------------------------------------------------------------------------
ip("marvel", "Marvel", "~Mighty Comics")
ip("dc", "DC", "~Justice Comics")
ip("onepiece", "One Piece", "~Pirate Seas")
ip("bleach", "Bleach", "~Soul Reapers")
ip("naruto", "Naruto", "~Leaf Ninja")
ip("jojo", "JoJos", "~Bizarre Stands")
ip("invincible", "Invincible", "~Caped Aliens")
ip("demonslayer", "Demon Slayer", "~Demon Hunters")
ip("zzz", "ZZZ", "~Hollow Zone")
ip("blackclover", "Black Clover", "~Magic Knights")
ip("vocaloid", "Vocaloid", "~Virtual Divas")
ip("doomguy", "Doom Guy", "~Hell Slayer")
ip("starwars", "Star Wars", "~Galactic Saga")
ip("hsr", "HSR", "~Rail Stars")
ip("mha", "MHA", "~Hero Academy")
ip("frieren", "Frieren", "~Elven Journey")
ip("aot", "AOT", "~Giant Slayers")
ip("jjk", "JJK", "~Curse Sorcerers")
ip("dbz", "DBZ", "~Warrior Saga")
ip("fireforce", "Fire Force", "~Flame Brigade")
ip("halo", "Halo", "~Ring Marines")
ip("sololeveling", "Solo Leveling", "~Shadow Hunters")
ip("gurren", "Gurren Lagann", "~Drill Warriors")
ip("pokemon", "Pokemon", "~Pocket Trainers")
ip("deadlock", "Deadlock", "~Lockdown Heroes")
ip("mario", "Mario", "~Plumber Kingdom")

-- ---------------------------------------------------------------------------
-- Characters: id, ip, realName, display name, rarity, kit, element, extras
-- ---------------------------------------------------------------------------
-- Marvel
add("cap", "marvel", "Cap", "~Shield Captain", "rare", "tank", "Steel")
add("ironman", "marvel", "Iron man", "Tin man", "legendary", "gunner", "Steel")
add("spiderman", "marvel", "Spider man", "Aracnid", "rare", "speedster", "Wind", { starter = true })
add("hulk", "marvel", "Hulk", "Incredible bulk", "epic", "tank", "Earth")
add("thor", "marvel", "Thor", "Thunder god", "mythic", "mage", "Lightning")
add("doom", "marvel", "Doom", "Doctorboom", "transcendent", "mage", "Shadow", { eventLock = "super_hero" })
-- DC
add("superman", "dc", "Superman", "Super", "transcendent", "brawler", "Light")
add("batman", "dc", "Batman", "Dark vigilant", "rare", "assassin", "Shadow", { starter = true })
add("greenlantern", "dc", "Green Lantern", "Jade lantern", "epic", "mage", "Cosmic")
add("flash", "dc", "Flash", "Speedster", "epic", "speedster", "Lightning")
add("wonderwoman", "dc", "Wonder woman", "Amazing woman", "epic", "swordsman", "Light")
-- One Piece
add("luffy", "onepiece", "Luffy", "Loffy", "rare", "brawler", "Wind", { starter = true })
add("zoro", "onepiece", "Zoro", "Zuru", "epic", "swordsman", "Steel")
add("law", "onepiece", "Law", "Low", "epic", "assassin", "Cosmic")
add("sanji", "onepiece", "Sanji", "Sonjo", "common", "brawler", "Fire")
add("whitebeard", "onepiece", "Whitebeard", "Greybeard", "celestial", "tank", "Earth")
-- Bleach
add("ichigo", "bleach", "Ichigo", "Ichoro", "rare", "swordsman", "Shadow", { starter = true })
add("aizen", "bleach", "Aizen", "Aizon", "celestial", "mage", "Cosmic")
add("kisuke", "bleach", "Kisuke", "Mentor", "legendary", "mage", "Wind")
add("kenpachi", "bleach", "Kenpachi", "Eyepatch", "legendary", "swordsman", "Blood")
add("yoruichi", "bleach", "Yoruichi", "Lightning cat", "epic", "speedster", "Lightning")
-- Naruto
add("naruto", "naruto", "Naruto", "Natuta", "rare", "brawler", "Wind", { starter = true })
add("sasuke", "naruto", "Sasuke", "Sasake", "epic", "swordsman", "Lightning")
add("kakashi", "naruto", "Kakashi", "Kokoshi", "legendary", "assassin", "Lightning")
add("jiraiya", "naruto", "Jiraiya", "Jiroyo", "epic", "mage", "Fire")
add("itachi", "naruto", "Itachi", "Itichi", "transcendent", "assassin", "Shadow", { eventLock = "big_three" })
-- JoJos
add("jotaro", "jojo", "Jotaro", "~Ocean Brawler", "legendary", "brawler", "Cosmic")
add("valentine", "jojo", "Funny Valentine", "~Flag President", "mythic", "mage", "Shadow")
add("johnny", "jojo", "Johnny", "~Horse Racer", "common", "gunner", "Steel")
add("polnareff", "jojo", "Polnareff", "~Silver Knight", "common", "swordsman", "Steel")
add("joseph", "jojo", "Joseph", "~Hermit Elder", "rare", "brawler", "Wind")
-- Invincible
add("invincible", "invincible", "Invincible", "Destructable", "epic", "brawler", "Blood")
add("atomeve", "invincible", "Atom Eve", "Eve Adom", "rare", "mage", "Light")
add("rexsplode", "invincible", "Rexsplode", "~Rex Blast", "rare", "gunner", "Fire")
add("omniman", "invincible", "Omni-Man", "~Omni Titan", "celestial", "brawler", "Blood")
add("battlebeast", "invincible", "Battle Beast", "~War Beast", "legendary", "swordsman", "Steel")
-- Demon Slayer
add("tanjiro", "demonslayer", "Tanjiro", "~Sun Boy", "rare", "swordsman", "Water")
add("rengoku", "demonslayer", "Rengoku", "~Flame Pillar", "legendary", "swordsman", "Fire")
add("nezuko", "demonslayer", "Nezuko", "~Bamboo Sister", "common", "assassin", "Blood", { passive = "regeneration" })
add("tengen", "demonslayer", "Tengen", "~Sound Pillar", "epic", "gunner", "Fire")
add("inosuke", "demonslayer", "Inosuke", "~Boar Warrior", "common", "brawler", "Wind")
-- ZZZ
add("miyabi", "zzz", "Miyabi", "~Frost Blade", "epic", "swordsman", "Ice")
add("remielle", "zzz", "Remielle", "~Maid Captain", "common", "tank", "Steel")
add("billy", "zzz", "Billy", "~Gunslinger Bill", "common", "gunner", "Steel")
add("ellen", "zzz", "Ellen Joe", "~Ice Shark", "rare", "assassin", "Ice")
add("jane", "zzz", "Jane Doe", "~Jane Dough", "rare", "assassin", "Poison")
-- Black Clover
add("asta", "blackclover", "Asta", "~Anti Knight", "rare", "swordsman", "Shadow")
add("magna", "blackclover", "Magna", "~Fire Brawler", "common", "brawler", "Fire")
add("yami", "blackclover", "Yami", "~Dark Captain", "legendary", "swordsman", "Shadow")
add("noelle", "blackclover", "Noelle", "~Water Princess", "epic", "mage", "Water")
add("mereoleona", "blackclover", "Mereoleona", "~Lioness Captain", "mythic", "brawler", "Fire")
-- Vocaloid
add("miku", "vocaloid", "Miku", "Blue Diva", "rare", "mage", "Light")
add("teto", "vocaloid", "Teto", "Twin drills", "common", "gunner", "Fire")
add("neru", "vocaloid", "Neru", "Triple baka", "common", "mage", "Cosmic")
add("gumi", "vocaloid", "Gumi", "~Green Idol", "common", "gunner", "Earth")
add("rin", "vocaloid", "Rin", "~Yellow Idol", "common", "speedster", "Light")
-- Doom Guy
add("doomguy", "doomguy", "Doom Guy", "~Demon Marine", "celestial", "gunner", "Fire")
-- Star Wars
add("anakin", "starwars", "Anakin", "~Chosen Knight", "legendary", "swordsman", "Shadow")
add("obiwan", "starwars", "Obi Wan", "~High Ground Master", "epic", "swordsman", "Light")
add("rex", "starwars", "Rex", "~Clone Captain", "common", "gunner", "Steel")
add("mando", "starwars", "Mando", "~Bounty Wanderer", "rare", "gunner", "Steel")
add("luke", "starwars", "Luke", "~Farm Knight", "rare", "swordsman", "Light")
add("han", "starwars", "Han Solo", "~Smuggler Pilot", "common", "gunner", "Steel")
-- HSR
add("robin", "hsr", "Robin", "~Songbird", "epic", "mage", "Wind")
add("kafka", "hsr", "Kafka", "~Crimson Hunter", "legendary", "assassin", "Lightning")
add("silverwolf", "hsr", "Silver Wolf", "~Glitch Hacker", "rare", "mage", "Cosmic")
-- MHA
add("allmight", "mha", "All Might", "Mighty", "legendary", "brawler", "Wind")
add("bakugo", "mha", "Bakugo", "~Blast Boy", "epic", "mage", "Fire")
add("deku", "mha", "Deku", "Kuku", "rare", "brawler", "Wind")
add("todoroki", "mha", "Todoroki", "Shigiroki", "epic", "mage", "Ice")
-- Frieren
add("frieren", "frieren", "Frieren", "~Elf Mage", "legendary", "mage", "Light", { passive = "regeneration" })
add("stark", "frieren", "Stark", "~Shield Warrior", "common", "tank", "Earth")
add("fern", "frieren", "Fern", "~Apprentice Mage", "common", "mage", "Light")
add("himmel", "frieren", "Himmel", "~Hero Statue", "rare", "swordsman", "Light")
add("eisen", "frieren", "Eisen", "~Dwarf Warrior", "epic", "tank", "Earth")
-- AOT
add("eren", "aot", "Eren", "~Titan Boy", "legendary", "brawler", "Blood")
add("levi", "aot", "Levi", "~Cleaner Captain", "legendary", "assassin", "Steel")
add("colossal", "aot", "Colossal Titan", "~Giant Wall", "mythic", "tank", "Fire")
add("armored", "aot", "Armored Titan", "~Plated Titan", "mythic", "tank", "Steel")
add("erwin", "aot", "Erwin", "~Commander Charge", "common", "swordsman", "Steel")
-- JJK
add("gojo", "jjk", "Gojo", "~Blindfold Sage", "transcendent", "mage", "Cosmic")
add("sukuna", "jjk", "Sukuna", "~King of Curses", "mythic", "mage", "Shadow")
add("todo", "jjk", "Todo", "~Brotherhood Brawler", "rare", "brawler", "Earth")
add("megumi", "jjk", "Megumi", "~Shadow Summoner", "epic", "mage", "Shadow")
add("yuji", "jjk", "Yuji", "~Cursed Fighter", "rare", "brawler", "Blood")
-- DBZ
add("goku", "dbz", "Goku", "Goko", "transcendent", "brawler", "Light")
add("vegeta", "dbz", "Vegeta", "Prince", "mythic", "brawler", "Light")
add("piccolo", "dbz", "Piccolo", "~Green Sage", "rare", "brawler", "Earth")
add("trunks", "dbz", "Trunks", "~Time Swordsman", "epic", "swordsman", "Light")
add("gohan", "dbz", "Gohan", "~Scholar Fighter", "legendary", "brawler", "Lightning")
-- Fire Force
add("shinra", "fireforce", "Shinra", "~Fire Feet", "rare", "brawler", "Fire")
add("benimaru", "fireforce", "Benimaru", "~Flame Commander", "epic", "swordsman", "Fire")
add("joker", "fireforce", "Joker", "~Clown Assassin", "common", "assassin", "Steel")
add("sho", "fireforce", "Sho", "~Speed Brother", "common", "speedster", "Lightning")
add("captain1", "fireforce", "Squad Captain 1", "~Brigade Captain", "common", "swordsman", "Fire")
-- Halo
add("chief", "halo", "Chief", "~Green Spartan", "legendary", "gunner", "Steel")
add("emile", "halo", "Emile", "~Skull Spartan", "common", "gunner", "Steel")
add("jorge", "halo", "Jorge", "~Heavy Spartan", "common", "tank", "Steel")
add("buck", "halo", "Buck", "~Drop Trooper", "rare", "gunner", "Steel")
add("arbiter", "halo", "Arbiter", "~Elite Warrior", "epic", "swordsman", "Light")
-- Solo Leveling
add("choijongin", "sololeveling", "Choi Jong-in", "~Fire Hunter", "epic", "swordsman", "Fire")
add("jinwoo", "sololeveling", "Sung Jin-woo", "~Shadow Monarch", "transcendent", "assassin", "Shadow")
add("chahaein", "sololeveling", "Cha Hae-in", "~Wind Hunter", "rare", "swordsman", "Wind")
add("baekyoonho", "sololeveling", "Baek Yoon-ho", "~Tiger Hunter", "epic", "brawler", "Earth")
add("dragonmonarch", "sololeveling", "Dragon Monarch", "~Dragon Lord", "mythic", "tank", "Fire")
-- Gurren Lagann
add("simon", "gurren", "Simon", "~Drill Hero", "epic", "brawler", "Cosmic")
-- Pokemon
add("ash", "pokemon", "Ash", "~Cap Trainer", "rare", "mage", "Lightning")
add("cynthia", "pokemon", "Cynthia", "~Champion Cyn", "legendary", "mage", "Shadow")
add("dawn", "pokemon", "Dawn", "~Coordinator", "common", "mage", "Water")
add("red", "pokemon", "Red", "~Silent Champion", "legendary", "mage", "Fire")
add("brock", "pokemon", "Brock", "~Rock Leader", "common", "tank", "Earth")
-- Deadlock
add("drifter", "deadlock", "Drifter", "~Lone Drifter", "epic", "assassin", "Shadow")
add("warden", "deadlock", "Warden", "~Prison Warden", "rare", "tank", "Steel")
add("wraith", "deadlock", "Wraith", "~Ghost Gunner", "epic", "gunner", "Cosmic")
add("haze", "deadlock", "Haze", "~Haze Dagger", "common", "assassin", "Poison")
add("rem", "deadlock", "Rem", "~Rail Gunner", "common", "gunner", "Steel")
-- Mario
add("luigi", "mario", "Luigi", "Green brother", "common", "speedster", "Earth")
add("mario", "mario", "Mario", "Red brother", "rare", "brawler", "Fire")
add("daisy", "mario", "Daisy", "~Sunflower Princess", "common", "mage", "Light")
add("peach", "mario", "Peach", "~Pink Princess", "rare", "mage", "Light")

for _, id in ipairs(Roster.Order) do
	if Roster.Chars[id].starter then
		table.insert(Roster.Starters, id)
	end
end

-- ---------------------------------------------------------------------------
-- Skins ("Characters can either be with or without skins" - OUTLINE).
-- Three cosmetic editions per character, generated from data. Swap `tint` for real
-- asset ids/bundles later.
-- ---------------------------------------------------------------------------
Roster.SkinEditions = {
	{ key = "shadow", name = "Shadow Edition", tint = 0x2A2438 },
	{ key = "golden", name = "Golden Edition", tint = 0xE8B923 },
	{ key = "crimson", name = "Crimson Edition", tint = 0xB3122B },
}

Roster.Skins = {} :: { [string]: SkinDef }
Roster.SkinsByChar = {} :: { [string]: { string } }

local function skinName(def: CharDef, editionName: string): string
	return def.name .. " - " .. editionName
end

for _, id in ipairs(Roster.Order) do
	local def = Roster.Chars[id]
	local list: { string } = {}
	for _, ed in ipairs(Roster.SkinEditions) do
		local skinId = id .. "_" .. ed.key
		Roster.Skins[skinId] = { id = skinId, charId = id, name = skinName(def, ed.name), tint = ed.tint }
		table.insert(list, skinId)
	end
	Roster.SkinsByChar[id] = list
end

-- ---------------------------------------------------------------------------
-- Lookups
-- ---------------------------------------------------------------------------
function Roster.get(id: string): CharDef?
	return Roster.Chars[id]
end

function Roster.displayName(def: CharDef): string
	if Config.UseRealNames then
		return def.realName
	end
	return def.name
end

function Roster.ipName(ipId: string): string
	local info = Roster.IPs[ipId]
	if info == nil then
		return ipId
	end
	if Config.UseRealNames then
		return info.realName
	end
	return info.name
end

function Roster.skinInfo(skinId: string?): SkinDef?
	if skinId == nil then
		return nil
	end
	return Roster.Skins[skinId]
end

function Roster.isEventLocked(def: CharDef, retired: { string }): boolean
	if def.eventLock == nil then
		return false
	end
	return not Util.contains(retired, def.eventLock)
end

export type PoolOptions = {
	ips: { string }?, -- restrict to these IPs
	retired: { string }?, -- event ids that are over (locked chars become normal)
	raritiesOnly: { string }?,
}

-- Characters that can drop from packs, grouped by rarity. Event-locked characters are
-- excluded until their event is retired.
function Roster.buildPool(opts: PoolOptions?): Pool
	local options: PoolOptions = opts or {}
	local retired = options.retired or {}
	local pool: Pool = {}
	for _, rid in ipairs(Rarity.Ids) do
		pool[rid] = {}
	end
	for _, id in ipairs(Roster.Order) do
		local def = Roster.Chars[id]
		local okIp = options.ips == nil or Util.contains(options.ips, def.ip)
		if okIp and not Roster.isEventLocked(def, retired) then
			table.insert(pool[def.rarity], id)
		end
	end
	return pool
end

function Roster.countByRarity(): { [string]: number }
	local out: { [string]: number } = {}
	for _, rid in ipairs(Rarity.Ids) do
		out[rid] = 0
	end
	for _, id in ipairs(Roster.Order) do
		local r = Roster.Chars[id].rarity
		out[r] += 1
	end
	return out
end

return Roster
