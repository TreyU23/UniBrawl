--!strict
-- Events (OUTLINE):
--   Big Three  - prize: coins, legendary Big Three pack
--   Super Hero - prize: coins, legendary Super Hero pack
--   One character is locked behind the event, the rest join the normal drop pool.
--   Locked characters can later be added to the transcendent pool (Config.RetiredEventIds)
--   or bought with Robux. Event currency buys the locked character.
--   Special events restrict which IPs may be used (restrictRoster).
--   Every update gets a new event: add a definition here and set Config.ActiveEventId.

local Config = require(script.Parent.Config)
local Roster = require(script.Parent.Roster)
local Types = require(script.Parent.Types)
local Util = require(script.Parent.Util)

local Events = {}

export type EventDef = {
	id: string,
	name: string,
	description: string,
	ips: { string },
	lockedChar: string,
	tokenName: string,
	tokensPerKill: number,
	lockedCharTokens: number, -- event-currency price of the locked character
	restrictRoster: boolean, -- only characters from `ips` may enter worlds during the event
	prizeCoins: number,
	prizePack: string,
	quests: { Types.QuestDef },
}

local function q(
	eventId: string,
	n: number,
	name: string,
	kind: Types.QuestKind,
	target: number,
	tokens: number,
	coins: number,
	potions: { [string]: number }?
): Types.QuestDef
	return {
		id = "e_" .. eventId .. "_" .. n,
		section = "event",
		name = name,
		kind = kind,
		target = target,
		rewards = { tokens = tokens, coins = coins, potions = potions },
	}
end

Events.Defs = {
	big_three = {
		id = "big_three",
		name = "The Big Three",
		description = "Only Leaf Ninja, Pirate Seas and Soul Reaper characters may enter worlds.",
		ips = { "naruto", "onepiece", "bleach" },
		lockedChar = "itachi",
		tokenName = "Big Three Tokens",
		tokensPerKill = 5,
		lockedCharTokens = 1000,
		restrictRoster = true,
		prizeCoins = 25000,
		prizePack = "legendary_big_three",
		quests = {
			q("big_three", 1, "Defeat 30 players", "kill", 30, 250, 2000),
			q("big_three", 2, "Get 15 assists", "assist", 15, 150, 1500),
			q("big_three", 3, "Use your ultimate 5 times", "ultimate", 5, 200, 2000, { x1_5 = 1 }),
			q("big_three", 4, "Open 5 packs", "openPack", 5, 200, 1500),
			q("big_three", 5, "Deal 15,000 damage", "damage", 15000, 250, 2500),
		},
	},
	super_hero = {
		id = "super_hero",
		name = "Super Hero Showdown",
		description = "Only Mighty Comics and Justice Comics characters may enter worlds.",
		ips = { "marvel", "dc" },
		lockedChar = "doom",
		tokenName = "Hero Tokens",
		tokensPerKill = 5,
		lockedCharTokens = 1000,
		restrictRoster = true,
		prizeCoins = 25000,
		prizePack = "legendary_super_hero",
		quests = {
			q("super_hero", 1, "Defeat 30 players", "kill", 30, 250, 2000),
			q("super_hero", 2, "Get 15 assists", "assist", 15, 150, 1500),
			q("super_hero", 3, "Use your ultimate 5 times", "ultimate", 5, 200, 2000, { x1_5 = 1 }),
			q("super_hero", 4, "Open 5 packs", "openPack", 5, 200, 1500),
			q("super_hero", 5, "Deal 15,000 damage", "damage", 15000, 250, 2500),
		},
	},
} :: { [string]: EventDef }

Events.QuestDefs = {} :: { [string]: Types.QuestDef }
for _, ev in pairs(Events.Defs) do
	for _, qd in ipairs(ev.quests) do
		Events.QuestDefs[qd.id] = qd
	end
end

function Events.get(id: string?): EventDef?
	if id == nil then
		return nil
	end
	return Events.Defs[id]
end

function Events.active(): EventDef?
	return Events.get(Config.ActiveEventId)
end

function Events.isRetired(id: string): boolean
	return Util.contains(Config.RetiredEventIds, id)
end

-- May this character be used in worlds while the event is running?
function Events.allowsCharacter(ev: EventDef?, def: Roster.CharDef): boolean
	if ev == nil or not ev.restrictRoster then
		return true
	end
	return Util.contains(ev.ips, def.ip)
end

-- Is the event's locked character purchasable with event tokens right now?
-- (Only while the event is active; once retired it drops from packs instead.)
function Events.lockedCharPurchasable(ev: EventDef): boolean
	return not Events.isRetired(ev.id)
end

return Events
