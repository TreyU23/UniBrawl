--!strict
-- Pure pack-rolling logic: odds, luck, "pick 1 of 5" and pity. No Roblox services.
--
-- Pick-1-of-5 + pity design (my decisions, see DESIGN.md):
--   * The server rolls all 5 cards up front and keeps them. The client only ever sees
--     face-down cards until it picks one (so contents cannot be peeked and rerolled).
--   * Pity is counted in PACKS opened (not cards) and per pity group (rare / legendary).
--   * When pity triggers, one hidden slot is forced to the target rarity. If the player
--     picks a different slot, the picked card and the forced card are swapped, so a
--     triggered pity ALWAYS lands in the player's hand. The 5 revealed cards stay the same.
--   * The counter resets when the card the player RECEIVES is at or above the target
--     rarity (natural or pity); otherwise it grows by 1.

local Config = require(script.Parent.Config)
local Rarity = require(script.Parent.Rarity)
local Roster = require(script.Parent.Roster)
local Packs = require(script.Parent.Packs)
local Util = require(script.Parent.Util)

local PackLogic = {}

export type Card = {
	id: string,
	rarity: string,
	skin: string?,
}

export type Opening = {
	cards: { Card },
	pitySlot: number?,
	pityTarget: string?,
}

-- Weights actually used for a roll: luck multiplies epic-and-above, rarities with no
-- character in the pool are removed.
function PackLogic.effectiveWeights(base: { [string]: number }, luck: number, pool: Roster.Pool): { [string]: number }
	local out: { [string]: number } = {}
	for _, rid in ipairs(Rarity.Ids) do
		local w = base[rid] or 0
		local list = pool[rid]
		if list == nil or #list == 0 then
			w = 0
		elseif Rarity.index(rid) >= Rarity.LuckStartIndex then
			w = w * math.max(luck, 1)
		end
		out[rid] = w
	end
	return out
end

-- Percentages (sum = 100) that the shop displays and the server rolls.
function PackLogic.odds(base: { [string]: number }, luck: number, pool: Roster.Pool): { [string]: number }
	return Rarity.normalize(PackLogic.effectiveWeights(base, luck, pool))
end

function PackLogic.rollRarity(weights: { [string]: number }, rng: Util.Rng): string?
	return Util.weightedPick(Rarity.Ids :: { string }, weights, rng)
end

local function rollSkin(charId: string, skinChance: number, rng: Util.Rng): string?
	if skinChance <= 0 then
		return nil
	end
	if rng:NextNumber() < skinChance then
		local list = Roster.SkinsByChar[charId]
		if list ~= nil and #list > 0 then
			return list[rng:NextInteger(1, #list)]
		end
	end
	return nil
end

local function cardFromRarity(rarity: string, pool: Roster.Pool, skinChance: number, rng: Util.Rng): Card?
	local list = pool[rarity]
	if list == nil or #list == 0 then
		return nil
	end
	local id = list[rng:NextInteger(1, #list)]
	return { id = id, rarity = rarity, skin = rollSkin(id, skinChance, rng) }
end

function PackLogic.pityTriggered(pity: Packs.PityDef?, pityCount: number): boolean
	if pity == nil then
		return false
	end
	return pityCount >= pity.threshold - 1
end

export type RollArgs = {
	pack: Packs.PackDef,
	pool: Roster.Pool,
	luck: number,
	pityCount: number,
	rng: Util.Rng,
	count: number?,
	skinChance: number?,
}

function PackLogic.roll(args: RollArgs): Opening
	local count = args.count or Config.Cards.PerPack
	local skinChance = args.skinChance
	if skinChance == nil then
		skinChance = Config.Cards.SkinChance
	end
	local weights = PackLogic.effectiveWeights(Packs.baseWeights(args.pack), args.luck, args.pool)
	local cards: { Card } = {}
	for _ = 1, count do
		local rarity = PackLogic.rollRarity(weights, args.rng)
		assert(rarity ~= nil, "pack has no droppable characters: " .. args.pack.id)
		local card = cardFromRarity(rarity, args.pool, skinChance :: number, args.rng)
		assert(card ~= nil, "empty rarity pool: " .. rarity)
		table.insert(cards, card)
	end

	local opening: Opening = { cards = cards, pitySlot = nil, pityTarget = nil }
	local pity = args.pack.pity
	if pity ~= nil and PackLogic.pityTriggered(pity, args.pityCount) then
		local forced = cardFromRarity(pity.target, args.pool, skinChance :: number, args.rng)
		if forced ~= nil then
			local slot = args.rng:NextInteger(1, count)
			cards[slot] = forced
			opening.pitySlot = slot
			opening.pityTarget = pity.target
		end
	end
	return opening
end

-- Applies the player's pick. Returns the card they receive and the final card order
-- (what is shown as "what you missed"). Mutates the opening so a second call is a no-op
-- for the same index.
function PackLogic.choose(opening: Opening, index: number): (Card, { Card })
	assert(index >= 1 and index <= #opening.cards, "bad pick index")
	local slot = opening.pitySlot
	local target = opening.pityTarget
	if slot ~= nil and target ~= nil then
		if Rarity.index(opening.cards[index].rarity) < Rarity.index(target) then
			opening.cards[index], opening.cards[slot] = opening.cards[slot], opening.cards[index]
		end
		opening.pitySlot = nil
		opening.pityTarget = nil
	end
	return opening.cards[index], opening.cards
end

function PackLogic.nextPity(pity: Packs.PityDef?, pityCount: number, received: Card): number
	if pity == nil then
		return pityCount
	end
	if Rarity.index(received.rarity) >= Rarity.index(pity.target) then
		return 0
	end
	return pityCount + 1
end

-- Expected coin value (selling the received card) of one pack at a given luck.
function PackLogic.expectedSellValue(pack: Packs.PackDef, luck: number, pool: Roster.Pool): number
	local odds = PackLogic.odds(Packs.baseWeights(pack), luck, pool)
	local ev = 0
	for rid, pct in pairs(odds) do
		ev += (pct / 100) * (Config.Coins.SellValues[rid] or 0)
	end
	return ev
end

return PackLogic
