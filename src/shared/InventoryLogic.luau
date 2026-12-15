--!strict
-- Pure inventory rules: slots, adding, selling, duplicates, auto-sell.
--
-- OUTLINE: limited slots (more for coins/Robux), dupes take slots but can be sold back,
-- "Auto rip feature with a auto sell feature of a rarity or below or a character you
-- don't have". The last phrase most likely means a character you DO already have (a
-- duplicate), so auto-sell here supports: (1) a rarity-or-below threshold and (2) "sell
-- duplicates". If you really want "sell characters you do NOT own" it is a one-line change
-- in shouldAutoSell.

local Config = require(script.Parent.Config)
local Economy = require(script.Parent.Economy)
local Rarity = require(script.Parent.Rarity)
local Roster = require(script.Parent.Roster)
local Types = require(script.Parent.Types)

local InventoryLogic = {}

InventoryLogic.MAX_SELL_PER_CALL = 100

function InventoryLogic.capacity(p: Types.Profile): number
	return Config.Inventory.BaseSlots + p.extraSlots
end

function InventoryLogic.used(p: Types.Profile): number
	local n = 0
	for _ in pairs(p.chars) do
		n += 1
	end
	return n
end

function InventoryLogic.free(p: Types.Profile): number
	return InventoryLogic.capacity(p) - InventoryLogic.used(p)
end

function InventoryLogic.ownedCount(p: Types.Profile, charId: string): number
	local n = 0
	for _, inst in pairs(p.chars) do
		if inst.id == charId then
			n += 1
		end
	end
	return n
end

export type AddOptions = {
	skin: string?,
	rb: boolean?,
	level: number?,
	force: boolean?, -- ignore the slot limit (used for Robux purchases so a buyer is never stuck)
}

-- Creates a new character instance. Fails when the inventory is full or the id is unknown.
function InventoryLogic.add(p: Types.Profile, charId: string, opts: AddOptions?): (Types.CharInstance?, string?)
	if Roster.get(charId) == nil then
		return nil, "Unknown character."
	end
	local o: AddOptions = opts or {}
	if InventoryLogic.free(p) < 1 and o.force ~= true then
		return nil, "Inventory is full."
	end
	local n = p.nextN
	p.nextN += 1
	local inst: Types.CharInstance = {
		uid = "c" .. n,
		id = charId,
		level = o.level or 1,
		xp = 0,
		awakened = false,
		skin = o.skin,
		locked = false,
		rb = o.rb == true,
		n = n,
		aq = nil,
	}
	p.chars[inst.uid] = inst
	return inst, nil
end

-- Inserts an instance that came from another player (trading). A fresh uid is always
-- assigned so ids can never collide with the receiver's own characters.
function InventoryLogic.insertForeign(p: Types.Profile, inst: Types.CharInstance): Types.CharInstance
	local n = p.nextN
	p.nextN += 1
	inst.uid = "c" .. n
	inst.n = n
	inst.locked = false
	p.chars[inst.uid] = inst
	return inst
end

function InventoryLogic.remove(p: Types.Profile, uid: string): Types.CharInstance?
	local inst = p.chars[uid]
	if inst == nil then
		return nil
	end
	p.chars[uid] = nil
	if p.equippedUid == uid then
		p.equippedUid = nil
	end
	return inst
end

function InventoryLogic.sellValue(inst: Types.CharInstance): number
	local def = Roster.get(inst.id)
	if def == nil then
		return 0
	end
	return Economy.sellValue(def.rarity, inst.skin ~= nil)
end

function InventoryLogic.canSell(p: Types.Profile, uid: string): (boolean, string?)
	local inst = p.chars[uid]
	if inst == nil then
		return false, "Character not found."
	end
	if p.equippedUid == uid then
		return false, "Unequip that character first."
	end
	if inst.locked then
		return false, "That character is locked."
	end
	return true, nil
end

export type SellResult = {
	count: number,
	coins: number,
}

-- All-or-nothing sell. `blocked` is an optional set of uids that are currently untouchable
-- (for example offered in a trade).
function InventoryLogic.sell(p: Types.Profile, uids: { string }, blocked: { [string]: boolean }?): (SellResult?, string?)
	if #uids == 0 then
		return nil, "Nothing selected."
	end
	if #uids > InventoryLogic.MAX_SELL_PER_CALL then
		return nil, "Too many characters selected."
	end
	local seen: { [string]: boolean } = {}
	local total = 0
	for _, uid in ipairs(uids) do
		if seen[uid] then
			return nil, "Duplicate selection."
		end
		seen[uid] = true
		if blocked ~= nil and blocked[uid] then
			return nil, "A selected character is in a trade."
		end
		local ok, err = InventoryLogic.canSell(p, uid)
		if not ok then
			return nil, err
		end
		total += InventoryLogic.sellValue(p.chars[uid])
	end
	for _, uid in ipairs(uids) do
		InventoryLogic.remove(p, uid)
	end
	p.coins += total
	p.coinsEarned += total
	return { count = #uids, coins = total }, nil
end

-- Should a freshly received card be sold immediately? Evaluate BEFORE adding it.
function InventoryLogic.shouldAutoSell(p: Types.Profile, card: Types.Card): boolean
	local s = p.settings
	if s.autoSellMaxRarity > 0 and Rarity.index(card.rarity) <= s.autoSellMaxRarity then
		return true
	end
	if s.autoSellDupes and InventoryLogic.ownedCount(p, card.id) >= 1 then
		return true
	end
	return false
end

-- "Best" copy of a character: awakened > level > xp > locked > has skin > oldest.
local function better(a: Types.CharInstance, b: Types.CharInstance): boolean
	if a.awakened ~= b.awakened then
		return a.awakened
	end
	if a.level ~= b.level then
		return a.level > b.level
	end
	if a.xp ~= b.xp then
		return a.xp > b.xp
	end
	if a.locked ~= b.locked then
		return a.locked
	end
	local aSkin = a.skin ~= nil
	local bSkin = b.skin ~= nil
	if aSkin ~= bSkin then
		return aSkin
	end
	return a.n < b.n
end

-- Duplicates that are safe to bulk-sell: for every character owned more than once, keep
-- the best copy and offer the rest if they are level 1, unlocked, not equipped, not part
-- of an awakening quest, and at or below `maxRarityIndex`.
function InventoryLogic.duplicateUids(p: Types.Profile, maxRarityIndex: number): { string }
	local groups: { [string]: { Types.CharInstance } } = {}
	for _, inst in pairs(p.chars) do
		local list = groups[inst.id]
		if list == nil then
			list = {}
			groups[inst.id] = list
		end
		table.insert(list, inst)
	end
	local out: { string } = {}
	for charId, list in pairs(groups) do
		if #list > 1 then
			local def = Roster.get(charId)
			if def ~= nil and Rarity.index(def.rarity) <= maxRarityIndex then
				table.sort(list, better)
				for i = 2, #list do
					local inst = list[i]
					local safe = inst.level == 1
						and inst.xp == 0
						and not inst.locked
						and not inst.awakened
						and inst.aq == nil
						and p.equippedUid ~= inst.uid
					if safe then
						table.insert(out, inst.uid)
					end
				end
			end
		end
	end
	table.sort(out)
	return out
end

-- Characters sorted for display: rarity (high first), then acquisition order.
function InventoryLogic.sorted(p: Types.Profile): { Types.CharInstance }
	local list: { Types.CharInstance } = {}
	for _, inst in pairs(p.chars) do
		table.insert(list, inst)
	end
	table.sort(list, function(a: Types.CharInstance, b: Types.CharInstance): boolean
		local da = Roster.get(a.id)
		local db = Roster.get(b.id)
		local ra: number = 0
		if da ~= nil then
			ra = Rarity.index(da.rarity)
		end
		local rb: number = 0
		if db ~= nil then
			rb = Rarity.index(db.rarity)
		end
		if ra ~= rb then
			return ra > rb
		end
		return a.n < b.n
	end)
	return list
end

-- Adds xp to a character instance and returns the number of levels gained.
function InventoryLogic.addXp(inst: Types.CharInstance, amount: number): number
	local level, xp, gained = Economy.addXp(inst.level, inst.xp, amount)
	inst.level = level
	inst.xp = xp
	return gained
end

return InventoryLogic
