--!strict
-- Coin purchases (AFK upgrades, slots, potions) and Robux purchases (Developer Products).
--
-- Robux rules implemented here:
--   * exactly ONE MarketplaceService.ProcessReceipt is set (by this module);
--   * every grant is idempotent: the PurchaseId is stored in the profile and a repeat
--     receipt only re-confirms the save;
--   * PurchaseGranted is returned only after the profile was saved successfully;
--   * Robux packs and potions are blocked for players whose Roblox policy restricts paid
--     random items (PolicyService.ArePaidRandomItemsRestricted).
-- Product ids come from Config.Products; id 0 = not configured = cannot be bought.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Events = require(Shared:WaitForChild("Events"))
local Luck = require(Shared:WaitForChild("Luck"))
local Packs = require(Shared:WaitForChild("Packs"))
local Profile = require(Shared:WaitForChild("Profile"))

local BountyService = require(script.Parent:WaitForChild("BountyService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EventService = require(script.Parent:WaitForChild("EventService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local ShopService = {}

-- ---------------------------------------------------------------------------
-- Coin purchases
-- ---------------------------------------------------------------------------
function ShopService.buyAfkUpgrade(player: Player): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local cost = Economy.afkUpgradeCost(profile.afkTier)
	if cost == nil then
		return false, "AFK income is already at the maximum."
	end
	if not PlayerState.spendCoins(player, cost) then
		return false, "Not enough coins."
	end
	profile.afkTier += 1
	PlayerState.mark(player, "afk")
	PlayerState.notify(player, "AFK income upgraded to " .. Economy.afkRate(profile.afkTier) .. " coins/min!", "success")
	return true, nil
end

function ShopService.buySlots(player: Player): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	if profile.extraSlots >= Config.Inventory.MaxExtraSlots then
		return false, "You already have the maximum number of slots."
	end
	local purchased = profile.extraSlots // Config.Inventory.SlotsPerPurchase
	local price = Economy.slotPrice(purchased)
	if not PlayerState.spendCoins(player, price) then
		return false, "Not enough coins."
	end
	profile.extraSlots = math.min(Config.Inventory.MaxExtraSlots, profile.extraSlots + Config.Inventory.SlotsPerPurchase)
	PlayerState.mark(player, "inventory")
	PlayerState.notify(player, "+" .. Config.Inventory.SlotsPerPurchase .. " inventory slots!", "success")
	return true, nil
end

function ShopService.buyPotion(player: Player, tierId: string): (boolean, string?)
	local profile = DataService.get(player)
	local tier = Luck.get(tierId)
	if profile == nil or tier == nil then
		return false, "Unknown potion."
	end
	if not PlayerState.spendCoins(player, tier.coins) then
		return false, "Not enough coins."
	end
	Luck.add(profile.potions, tierId, 1)
	PlayerState.mark(player, "potions")
	return true, nil
end

function ShopService.usePotion(player: Player, tierId: string): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local ok, err = Luck.activate(profile.potions, tierId)
	if not ok then
		return false, err
	end
	PlayerState.mark(player, "potions")
	return true, nil
end

-- ---------------------------------------------------------------------------
-- Robux
-- ---------------------------------------------------------------------------
local productKeyById: { [number]: string } = {}

local function isRandomKey(key: string): boolean
	return string.sub(key, 1, 5) == "pack_" or string.sub(key, 1, 7) == "potion_"
end

function ShopService.productConfigured(key: string): boolean
	local info = Config.Products[key]
	return info ~= nil and info.id ~= 0
end

-- Starts a Robux purchase. `extra` carries things the receipt cannot (e.g. bounty target).
function ShopService.prompt(player: Player, key: string, extra: { [string]: any }): (boolean, string?)
	local info = Config.Products[key]
	if info == nil or info.id == 0 then
		return false, "That purchase is not available yet."
	end
	local s = PlayerState.session(player)
	if isRandomKey(key) and s.policy.paidRandomRestricted then
		return false, "Robux purchases of random items are not available for your account."
	end
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	if key == "transcendent_select" and (profile.flags.transcendentSelectUsed or profile.flags.transcendentSelectCredit) then
		return false, "You already own the Transcendent Select."
	end
	if key == "event_character" then
		local ev = Events.active()
		if ev == nil then
			return false, "No event is running."
		end
		if profile.events.lockedBought[ev.id] then
			return false, "You already own this event character."
		end
	end
	if string.sub(key, 1, 7) == "bounty_" then
		local target = extra.targetUserId
		if type(target) ~= "number" or Players:GetPlayerByUserId(target) == nil then
			return false, "That player is not in this server."
		end
	end
	s.pendingPurchase = { key = key, extra = extra, at = os.clock() }
	MarketplaceService:PromptProductPurchase(player, info.id)
	return true, nil
end

local function pendingFor(player: Player, key: string): { [string]: any }
	local s = PlayerState.session(player)
	local p = s.pendingPurchase
	if p ~= nil and p.key == key and os.clock() - p.at < 900 then
		s.pendingPurchase = nil
		return p.extra
	end
	return {}
end

-- Applies a purchase to the live profile. Returns false if it could not be applied.
local function grant(player: Player, profile: any, key: string): boolean
	local extra = pendingFor(player, key)

	if string.sub(key, 1, 5) == "pack_" then
		local packId = string.sub(key, 6)
		if not Packs.isKnown(packId) then
			return false
		end
		PlayerState.addPack(player, packId, 1, true)
		PlayerState.notify(player, "Purchased: 1x " .. Packs.Defs[packId].name, "success")
		return true
	end

	if key == "slots_plus" then
		if profile.extraSlots + Config.Inventory.SlotsPerPurchase > Config.Inventory.MaxExtraSlots then
			PlayerState.addCoins(player, 20000) -- already at the cap: give coins instead
			PlayerState.notify(player, "Slots are maxed out - you received 20,000 coins instead.", "info")
		else
			profile.extraSlots += Config.Inventory.SlotsPerPurchase
			PlayerState.mark(player, "inventory")
			PlayerState.notify(player, "+" .. Config.Inventory.SlotsPerPurchase .. " inventory slots!", "success")
		end
		return true
	end

	for _, tier in ipairs(Luck.Tiers) do
		if tier.productKey == key then
			Luck.add(profile.potions, tier.id, 1)
			PlayerState.mark(player, "potions")
			PlayerState.notify(player, "Purchased: " .. tier.name, "success")
			return true
		end
	end

	if key == "transcendent_select" then
		if profile.flags.transcendentSelectUsed or profile.flags.transcendentSelectCredit then
			PlayerState.addCoins(player, Config.Coins.TranscendentSelectPrice)
			PlayerState.notify(player, "You already owned it - converted to coins.", "info")
		else
			profile.flags.transcendentSelectCredit = true
			PlayerState.mark(player, "settings")
			PlayerState.notify(player, "Transcendent Select unlocked! Pick your character in the shop.", "success")
		end
		return true
	end

	if key == "event_character" then
		local ev = Events.active()
		if ev == nil then
			PlayerState.addCoins(player, 25000)
			return true
		end
		local ok = EventService.grantLocked(player, ev, true, true)
		if ok then
			profile.events.lockedBought[ev.id] = true
			PlayerState.mark(player, "events")
			PlayerState.notify(player, "Event character unlocked!", "success")
		end
		return ok
	end

	if string.sub(key, 1, 7) == "bounty_" then
		for _, tier in ipairs(Config.Bounty.RobuxTiers) do
			if tier.productKey == key then
				local target = extra.targetUserId
				local placed = false
				if type(target) == "number" then
					placed = BountyService.placePaid(player, target, tier.coins)
				end
				if not placed then
					PlayerState.addCoins(player, tier.coins)
					PlayerState.notify(player, "Bounty target unavailable - you received " .. tier.coins .. " coins instead.", "info")
				end
				return true
			end
		end
	end

	return false
end

local function hasReceipt(profile: any, purchaseId: string): boolean
	for _, id in ipairs(profile.receipts) do
		if id == purchaseId then
			return true
		end
	end
	return false
end

local function processReceipt(info: { [string]: any }): Enum.ProductPurchaseDecision
	local playerId = info.PlayerId
	local productId = info.ProductId
	local purchaseId = info.PurchaseId
	if type(playerId) ~= "number" or type(productId) ~= "number" or type(purchaseId) ~= "string" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(playerId)
	if player == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = DataService.get(player)
	if profile == nil then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- repeat delivery: already granted, just make sure it reached the DataStore
	if hasReceipt(profile, purchaseId) then
		if DataService.isEphemeral(player) or DataService.save(player, false) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local key = productKeyById[productId]
	if key == nil then
		warn("[UniBrawl] receipt for unknown product id " .. tostring(productId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local ok, granted = pcall(grant, player, profile, key)
	if not ok or granted ~= true then
		warn("[UniBrawl] could not grant " .. key .. ": " .. tostring(granted))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	table.insert(profile.receipts, purchaseId)
	while #profile.receipts > Profile.MAX_RECEIPTS do
		table.remove(profile.receipts, 1)
	end

	if DataService.isEphemeral(player) or DataService.save(player, false) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function ShopService.init()
	for key, info in pairs(Config.Products) do
		if info.id ~= 0 then
			if productKeyById[info.id] ~= nil then
				warn("[UniBrawl] duplicate product id " .. info.id .. " for " .. key)
			end
			productKeyById[info.id] = key
		end
	end
	-- the ONLY ProcessReceipt in the game
	MarketplaceService.ProcessReceipt = processReceipt
end

return ShopService
