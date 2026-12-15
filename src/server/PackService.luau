--!strict
-- Buying, opening and auto-ripping packs. All randomness happens here on the server.
--
-- Flow: OpenPack consumes the pack and rolls 5 cards that are stored in profile.pending
-- (persisted, so quitting cannot reroll). The client only learns the count. ChoosePackCard
-- picks one slot, applies pity, delivers the card and reveals all 5 ("what you missed").
-- A pending pack found at login/logout is resolved with a random pick.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Events = require(Shared:WaitForChild("Events"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
local Luck = require(Shared:WaitForChild("Luck"))
local Net = require(Shared:WaitForChild("Net"))
local PackLogic = require(Shared:WaitForChild("PackLogic"))
local Packs = require(Shared:WaitForChild("Packs"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Roster = require(Shared:WaitForChild("Roster"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local PackService = {}

export type Received = {
	id: string,
	rarity: string,
	skin: string?,
	sold: boolean,
	coins: number,
	uid: string?,
}

export type Reveal = {
	chosen: number,
	cards: { Types.Card },
	received: Received,
	pity: boolean, -- true when this pack was a guaranteed pity pull
}

local rng = Util.newRng()

local function pendingOf(profile: Types.Profile): Types.PendingOpen?
	return profile.pending
end

local function poolFor(pack: Packs.PackDef): Roster.Pool
	local ips: { string }? = nil
	if pack.eventId ~= nil then
		local ev = Events.get(pack.eventId)
		if ev ~= nil then
			ips = ev.ips
		end
	end
	return Roster.buildPool({ ips = ips, retired = Config.RetiredEventIds })
end

-- The odds the shop displays (normalized), for the player's current luck.
function PackService.currentLuck(profile: Types.Profile): number
	return Luck.currentMultiplier(profile.potions)
end

function PackService.buyWithCoins(player: Player, packId: string): (boolean, string?)
	local profile = DataService.get(player)
	local pack = Packs.get(packId)
	if profile == nil or pack == nil then
		return false, "Unknown pack."
	end
	if pack.coins == nil then
		return false, "That pack cannot be bought with coins."
	end
	if not PlayerState.spendCoins(player, pack.coins) then
		return false, "Not enough coins."
	end
	PlayerState.addPack(player, packId, 1, false)
	return true, nil
end

local function canOpen(player: Player, profile: Types.Profile, requirePack: string?): string?
	if profile.pending ~= nil then
		return "Finish the pack you are opening first."
	end
	local s = PlayerState.session(player)
	if s.autoRip then
		return "Stop auto-rip first."
	end
	if InventoryLogic.free(profile) < 1 then
		return "Inventory is full. Sell characters or buy more slots."
	end
	if requirePack ~= nil and (profile.packs[requirePack] or 0) < 1 then
		return "You do not have that pack."
	end
	return nil
end

-- Consumes a pack and stores the rolled cards. Returns an error string or nil.
local function startOpening(player: Player, profile: Types.Profile, packId: string): string?
	local pack = Packs.get(packId)
	if pack == nil then
		return "Unknown pack."
	end
	local paid = (profile.packsPaid[packId] or 0) > 0
	profile.packs[packId] = (profile.packs[packId] or 0) - 1
	if paid then
		profile.packsPaid[packId] = (profile.packsPaid[packId] or 0) - 1
	end
	local pityCount = 0
	if pack.pity ~= nil then
		pityCount = profile.pity[pack.pity.group] or 0
	end
	local opening = PackLogic.roll({
		pack = pack,
		pool = poolFor(pack),
		luck = PackService.currentLuck(profile),
		pityCount = pityCount,
		rng = rng,
	})
	profile.pending = {
		pack = packId,
		cards = opening.cards,
		pitySlot = opening.pitySlot,
		pityTarget = opening.pityTarget,
		paid = paid,
	}
	PlayerState.mark(player, "packs")
	QuestService.record(player, "openPack", 1)
	return nil
end

function PackService.open(player: Player, packId: string): (number?, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return nil, "Data not loaded."
	end
	if not Packs.isKnown(packId) then
		return nil, "Unknown pack."
	end
	local err = canOpen(player, profile, packId)
	if err ~= nil then
		return nil, err
	end
	local startErr = startOpening(player, profile, packId)
	if startErr ~= nil then
		return nil, startErr
	end
	local pending = profile.pending :: Types.PendingOpen
	return #pending.cards, nil
end

-- Buy with coins (if needed) and open in one atomic step.
function PackService.quickOpen(player: Player, packId: string): (number?, string?)
	local profile = DataService.get(player)
	local pack = Packs.get(packId)
	if profile == nil or pack == nil then
		return nil, "Unknown pack."
	end
	local err = canOpen(player, profile, nil)
	if err ~= nil then
		return nil, err
	end
	if (profile.packs[packId] or 0) < 1 then
		if pack.coins == nil then
			return nil, "That pack cannot be bought with coins."
		end
		if profile.coins < pack.coins then
			return nil, "Not enough coins."
		end
		PlayerState.spendCoins(player, pack.coins)
		PlayerState.addPack(player, packId, 1, false)
	end
	local startErr = startOpening(player, profile, packId)
	if startErr ~= nil then
		return nil, startErr
	end
	local pending = profile.pending :: Types.PendingOpen
	return #pending.cards, nil
end

-- Delivers the received card (auto-selling when the player's rules say so).
local function deliver(player: Player, profile: Types.Profile, card: Types.Card, paid: boolean): Received
	local received: Received = {
		id = card.id,
		rarity = card.rarity,
		skin = card.skin,
		sold = false,
		coins = 0,
		uid = nil,
	}
	local sellNow = InventoryLogic.shouldAutoSell(profile, card)
	if not sellNow then
		local inst = InventoryLogic.add(profile, card.id, { skin = card.skin, rb = paid })
		if inst ~= nil then
			received.uid = inst.uid
		else
			-- inventory filled up while the pack was open (for example through a trade):
			-- never lose the pull, convert it to coins instead
			sellNow = true
		end
	end
	if sellNow then
		local value = Economy.sellValue(card.rarity, card.skin ~= nil)
		PlayerState.addCoins(player, value)
		received.sold = true
		received.coins = value
	end
	PlayerState.mark(player, "inventory", "packs")
	return received
end

-- Picks a card from the pending pack. `index` is 1..5.
function PackService.choose(player: Player, index: number): (Reveal?, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return nil, "Data not loaded."
	end
	local pending = profile.pending
	if pending == nil then
		return nil, "You are not opening a pack."
	end
	if index < 1 or index > #pending.cards or index ~= math.floor(index) then
		return nil, "Bad choice."
	end
	local wasPity = pending.pitySlot ~= nil
	local opening: PackLogic.Opening = {
		cards = pending.cards,
		pitySlot = pending.pitySlot,
		pityTarget = pending.pityTarget,
	}
	local card, finalCards = PackLogic.choose(opening, index)
	local pack = Packs.get(pending.pack)
	profile.pending = nil
	if pack ~= nil and pack.pity ~= nil then
		local group = pack.pity.group
		profile.pity[group] = PackLogic.nextPity(pack.pity, profile.pity[group] or 0, card)
	end
	local received = deliver(player, profile, card, pending.paid)

	-- copy cards for the reply (the stored table is discarded with `pending`)
	local shown: { Types.Card } = {}
	for _, c in ipairs(finalCards) do
		table.insert(shown, { id = c.id, rarity = c.rarity, skin = c.skin })
	end
	return { chosen = index, cards = shown, received = received, pity = wasPity }, nil
end

-- Resolves a leftover pending pack with a random pick (login, logout, shutdown).
function PackService.resolvePending(player: Player, notifyPlayer: boolean)
	local profile = DataService.get(player)
	if profile == nil or profile.pending == nil then
		return
	end
	local count = #profile.pending.cards
	local reveal = PackService.choose(player, rng:NextInteger(1, count))
	if reveal ~= nil and notifyPlayer then
		local def = Roster.get(reveal.received.id)
		if def ~= nil then
			local text = "An unfinished pack was opened for you: " .. Roster.displayName(def) .. " (" .. reveal.received.rarity .. ")"
			if reveal.received.sold then
				text ..= " - sold for " .. reveal.received.coins .. " coins"
			end
			PlayerState.notify(player, text, "info")
		end
	end
end

-- ---------------------------------------------------------------------------
-- Auto rip (OUTLINE): opens packs automatically with the auto-sell rules in settings.
-- ---------------------------------------------------------------------------
local function pushAuto(player: Player, payload: { [string]: any })
	PlayerState.push(player, Net.Push.Reveal, payload)
end

local function stopAuto(player: Player, reason: string?)
	local s = PlayerState.session(player)
	s.autoRip = false
	player:SetAttribute("AutoRip", false)
	if reason ~= nil then
		pushAuto(player, { auto = true, stopped = reason })
	end
end

local function autoLoop(player: Player, token: number)
	while player.Parent ~= nil do
		local s = PlayerState.session(player)
		local profile = DataService.get(player)
		if profile == nil or not s.autoRip or s.autoRipToken ~= token then
			return
		end
		local packId = profile.settings.autoRipPack
		local pack = Packs.get(packId)
		if pack == nil then
			stopAuto(player, "Pick a pack for auto-rip first.")
			return
		end
		if profile.pending ~= nil then
			stopAuto(player, "Finish the open pack first.")
			return
		end
		if InventoryLogic.free(profile) < 1 then
			stopAuto(player, "Inventory full - auto-rip stopped.")
			return
		end
		if (profile.packs[packId] or 0) < 1 then
			if pack.coins == nil or profile.coins < pack.coins then
				stopAuto(player, "Out of packs and coins - auto-rip stopped.")
				return
			end
			PlayerState.spendCoins(player, pack.coins)
			PlayerState.addPack(player, packId, 1, false)
		end
		local err = startOpening(player, profile, packId)
		if err ~= nil then
			stopAuto(player, err)
			return
		end
		local pending = pendingOf(profile)
		if pending == nil then
			stopAuto(player, "Something went wrong opening the pack.")
			return
		end
		local reveal = PackService.choose(player, rng:NextInteger(1, #pending.cards))
		if reveal ~= nil then
			pushAuto(player, { auto = true, reveal = reveal })
		end
		task.wait(1.1)
	end
end

function PackService.setAutoRip(player: Player, enabled: boolean): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local s = PlayerState.session(player)
	if not enabled then
		stopAuto(player, nil)
		return true, nil
	end
	if s.autoRip then
		return true, nil
	end
	if profile.pending ~= nil then
		return false, "Finish the open pack first."
	end
	s.autoRip = true
	s.autoRipToken += 1
	player:SetAttribute("AutoRip", true)
	local token = s.autoRipToken
	task.spawn(autoLoop, player, token)
	return true, nil
end

-- ---------------------------------------------------------------------------
-- Transcendent select (OUTLINE: "Transcendent guarantee picked 50000 coins one time buy")
-- ---------------------------------------------------------------------------
function PackService.buyTranscendentSelect(player: Player): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	if profile.flags.transcendentSelectUsed or profile.flags.transcendentSelectCredit then
		return false, "You already own the Transcendent Select."
	end
	if not PlayerState.spendCoins(player, Packs.TranscendentSelectPrice) then
		return false, "Not enough coins."
	end
	profile.flags.transcendentSelectCredit = true
	PlayerState.mark(player, "settings")
	return true, nil
end

function PackService.chooseTranscendent(player: Player, charId: string): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	if not profile.flags.transcendentSelectCredit then
		return false, "You have no Transcendent Select to use."
	end
	local def = Roster.get(charId)
	if def == nil or Rarity.index(def.rarity) ~= Rarity.index("transcendent") then
		return false, "Pick a Transcendent character."
	end
	if Roster.isEventLocked(def, Config.RetiredEventIds) then
		return false, "That character is locked behind an event."
	end
	if InventoryLogic.free(profile) < 1 then
		return false, "Inventory is full."
	end
	local inst, err = InventoryLogic.add(profile, charId, { rb = false })
	if inst == nil then
		return false, err
	end
	profile.flags.transcendentSelectCredit = false
	profile.flags.transcendentSelectUsed = true
	PlayerState.mark(player, "inventory", "settings")
	PlayerState.notify(player, "You picked " .. Roster.displayName(def) .. "!", "success")
	return true, nil
end

function PackService.init()
	DataService.onLoaded(function(player, _profile)
		PackService.resolvePending(player, true)
	end)
	DataService.onRemoving(function(player, _profile)
		local s = PlayerState.session(player)
		s.autoRip = false
		PackService.resolvePending(player, false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local s = PlayerState.session(player)
		s.autoRip = false
	end)
end

return PackService
