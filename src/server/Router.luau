--!strict
-- The single entry point for client requests (RemoteFunction "Request").
-- Every handler: validates its arguments, checks permissions on the server, performs the
-- change WITHOUT yielding (so check-then-act is atomic) and returns { ok, err, ... }.
-- The client is never trusted for amounts, prices, ownership or timing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
local Net = require(Shared:WaitForChild("Net"))
local Packs = require(Shared:WaitForChild("Packs"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Roster = require(Shared:WaitForChild("Roster"))
local Snapshot = require(Shared:WaitForChild("Snapshot"))
local Util = require(Shared:WaitForChild("Util"))

local BountyService = require(script.Parent:WaitForChild("BountyService"))
local CharacterService = require(script.Parent:WaitForChild("CharacterService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EventService = require(script.Parent:WaitForChild("EventService"))
local Guard = require(script.Parent:WaitForChild("Guard"))
local PackService = require(script.Parent:WaitForChild("PackService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local Remotes = require(script.Parent:WaitForChild("Remotes"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))
local TradeService = require(script.Parent:WaitForChild("TradeService"))
local Validate = require(script.Parent:WaitForChild("Validate"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local Router = {}

type Payload = { [string]: any }
type Handler = (player: Player, p: Payload) -> Net.Reply

local A = Net.Action

local function ok(extra: Payload?): Net.Reply
	local reply: Net.Reply = { ok = true }
	if extra ~= nil then
		for k, v in pairs(extra) do
			reply[k] = v
		end
	end
	return reply
end

local function fail(message: string?): Net.Reply
	return { ok = false, err = message or "Request failed." }
end

local function result(success: boolean, err: string?): Net.Reply
	if success then
		return ok()
	end
	return fail(err)
end

local handlers: { [string]: Handler } = {}

-- ---------------------------------------------------------------------------
handlers[A.GetState] = function(player, _p)
	local profile = DataService.get(player)
	if profile == nil then
		local loading: Net.Reply = { ok = false, loading = true }
		return loading
	end
	QuestService.refresh(player)
	BountyService.broadcast(player)
	return ok({ state = Snapshot.build(profile) })
end

handlers[A.ChooseStarter] = function(player, p)
	local profile = DataService.get(player)
	local id = Validate.string(p.id, 32)
	if profile == nil or id == nil then
		return fail("Bad request.")
	end
	if profile.flags.starterClaimed then
		return fail("You already picked a starter.")
	end
	if not Util.contains(Roster.Starters, id) then
		return fail("That is not a starter character.")
	end
	local inst, err = InventoryLogic.add(profile, id, {})
	if inst == nil then
		return fail(err)
	end
	profile.flags.starterClaimed = true
	local equipped, equipErr = CharacterService.equip(player, inst.uid)
	PlayerState.mark(player, "inventory", "settings")
	if not equipped then
		PlayerState.notify(player, equipErr or "Could not equip.", "info")
	end
	return ok()
end

-- ---- packs --------------------------------------------------------------
handlers[A.BuyPack] = function(player, p)
	local pack = Validate.string(p.pack, 32)
	if pack == nil then
		return fail("Bad request.")
	end
	return result(PackService.buyWithCoins(player, pack))
end

handlers[A.OpenPack] = function(player, p)
	local pack = Validate.string(p.pack, 32)
	if pack == nil then
		return fail("Bad request.")
	end
	local count, err = PackService.open(player, pack)
	if count == nil then
		return fail(err)
	end
	return ok({ count = count })
end

handlers[A.QuickOpen] = function(player, p)
	local pack = Validate.string(p.pack, 32)
	if pack == nil then
		return fail("Bad request.")
	end
	local count, err = PackService.quickOpen(player, pack)
	if count == nil then
		return fail(err)
	end
	return ok({ count = count })
end

handlers[A.ChoosePackCard] = function(player, p)
	local index = Validate.int(p.index, 1, Config.Cards.PerPack)
	if index == nil then
		return fail("Bad request.")
	end
	local reveal, err = PackService.choose(player, index)
	if reveal == nil then
		return fail(err)
	end
	return ok({ reveal = reveal })
end

handlers[A.BuyTranscendentSelect] = function(player, _p)
	return result(PackService.buyTranscendentSelect(player))
end

handlers[A.ChooseTranscendent] = function(player, p)
	local id = Validate.string(p.id, 32)
	if id == nil then
		return fail("Bad request.")
	end
	return result(PackService.chooseTranscendent(player, id))
end

-- ---- inventory ------------------------------------------------------------
handlers[A.SellChars] = function(player, p)
	local profile = DataService.get(player)
	local uids = Validate.stringList(p.uids, InventoryLogic.MAX_SELL_PER_CALL, 24)
	if profile == nil or uids == nil then
		return fail("Bad request.")
	end
	local res, err = InventoryLogic.sell(profile, uids, TradeService.offeredUids(player))
	if res == nil then
		return fail(err)
	end
	PlayerState.mark(player, "inventory", "wallet")
	PlayerState.refreshLeaderstats(player)
	QuestService.record(player, "sell", res.count)
	return ok({ coins = res.coins, count = res.count })
end

handlers[A.SellDuplicates] = function(player, p)
	local profile = DataService.get(player)
	local maxRarity = Validate.int(p.maxRarity, 1, #Rarity.List)
	if profile == nil or maxRarity == nil then
		return fail("Bad request.")
	end
	local offered = TradeService.offeredUids(player)
	local uids: { string } = {}
	for _, uid in ipairs(InventoryLogic.duplicateUids(profile, maxRarity)) do
		if not offered[uid] and #uids < InventoryLogic.MAX_SELL_PER_CALL then
			table.insert(uids, uid)
		end
	end
	if #uids == 0 then
		return fail("No duplicates to sell. (Locked, levelled, equipped and best copies are kept.)")
	end
	local res, err = InventoryLogic.sell(profile, uids, offered)
	if res == nil then
		return fail(err)
	end
	PlayerState.mark(player, "inventory", "wallet")
	PlayerState.refreshLeaderstats(player)
	QuestService.record(player, "sell", res.count)
	return ok({ coins = res.coins, count = res.count })
end

handlers[A.ToggleLock] = function(player, p)
	local profile = DataService.get(player)
	local uid = Validate.string(p.uid, 24)
	if profile == nil or uid == nil then
		return fail("Bad request.")
	end
	local inst = profile.chars[uid]
	if inst == nil then
		return fail("Character not found.")
	end
	inst.locked = not inst.locked
	PlayerState.mark(player, "inventory")
	return ok({ locked = inst.locked })
end

handlers[A.Equip] = function(player, p)
	local uid = Validate.string(p.uid, 24)
	if uid == nil then
		return fail("Bad request.")
	end
	return result(CharacterService.equip(player, uid))
end

handlers[A.StartAwakening] = function(player, p)
	local uid = Validate.string(p.uid, 24)
	if uid == nil then
		return fail("Bad request.")
	end
	return result(QuestService.startAwakening(player, uid))
end

-- ---- economy / shop ---------------------------------------------------------
handlers[A.BuyAfkUpgrade] = function(player, _p)
	return result(ShopService.buyAfkUpgrade(player))
end

handlers[A.BuySlots] = function(player, _p)
	return result(ShopService.buySlots(player))
end

handlers[A.BuyPotion] = function(player, p)
	local tier = Validate.string(p.tier, 16)
	if tier == nil then
		return fail("Bad request.")
	end
	return result(ShopService.buyPotion(player, tier))
end

handlers[A.UsePotion] = function(player, p)
	local tier = Validate.string(p.tier, 16)
	if tier == nil then
		return fail("Bad request.")
	end
	return result(ShopService.usePotion(player, tier))
end

handlers[A.BuyProduct] = function(player, p)
	local key = Validate.string(p.key, 32)
	if key == nil then
		return fail("Bad request.")
	end
	local extra: Payload = {}
	if p.targetUserId ~= nil then
		local target = Validate.int(p.targetUserId, 1, 2 ^ 52)
		if target == nil then
			return fail("Bad request.")
		end
		extra.targetUserId = target
	end
	return result(ShopService.prompt(player, key, extra))
end

-- ---- quests / events --------------------------------------------------------
handlers[A.ClaimQuest] = function(player, p)
	local section = Validate.string(p.section, 12)
	local index = Validate.int(p.index, 1, 20)
	if section == nil or index == nil then
		return fail("Bad request.")
	end
	return result(QuestService.claim(player, section, index))
end

handlers[A.ClaimEventPrize] = function(player, _p)
	return result(QuestService.claimEventPrize(player))
end

handlers[A.BuyEventCharacter] = function(player, _p)
	return result(EventService.buyLockedWithTokens(player))
end

-- ---- worlds -------------------------------------------------------------------
handlers[A.EnterWorld] = function(player, p)
	local id = Validate.string(p.world, 24)
	if id == nil then
		return fail("Bad request.")
	end
	return result(WorldService.teleportToWorld(player, id))
end

handlers[A.ReturnToLobby] = function(player, _p)
	return result(WorldService.returnToLobby(player))
end

-- ---- settings / auto rip -----------------------------------------------------
handlers[A.SetSettings] = function(player, p)
	local profile = DataService.get(player)
	if profile == nil then
		return fail("Data not loaded.")
	end
	if p.autoRipPack ~= nil then
		local pack = Validate.string(p.autoRipPack, 32)
		if pack == nil or not Packs.isKnown(pack) then
			return fail("Unknown pack.")
		end
		profile.settings.autoRipPack = pack
	end
	if p.autoSellMaxRarity ~= nil then
		local r = Validate.int(p.autoSellMaxRarity, 0, #Rarity.List)
		if r == nil then
			return fail("Bad request.")
		end
		profile.settings.autoSellMaxRarity = r
	end
	if p.autoSellDupes ~= nil then
		local d = Validate.bool(p.autoSellDupes)
		if d == nil then
			return fail("Bad request.")
		end
		profile.settings.autoSellDupes = d
	end
	PlayerState.mark(player, "settings")
	return ok()
end

handlers[A.SetAutoRip] = function(player, p)
	local enabled = Validate.bool(p.enabled)
	if enabled == nil then
		return fail("Bad request.")
	end
	return result(PackService.setAutoRip(player, enabled))
end

-- ---- trading ------------------------------------------------------------------
handlers[A.TradeRequest] = function(player, p)
	local userId = Validate.int(p.userId, 1, 2 ^ 52)
	if userId == nil then
		return fail("Bad request.")
	end
	return result(TradeService.request(player, userId))
end

handlers[A.TradeRespond] = function(player, p)
	local userId = Validate.int(p.userId, 1, 2 ^ 52)
	local accept = Validate.bool(p.accept)
	if userId == nil or accept == nil then
		return fail("Bad request.")
	end
	return result(TradeService.respond(player, userId, accept))
end

handlers[A.TradeOffer] = function(player, p)
	local uids = Validate.stringList(p.uids, Config.Trade.MaxOfferSize, 24)
	if uids == nil then
		return fail("Bad request.")
	end
	return result(TradeService.setOffer(player, uids))
end

handlers[A.TradeReady] = function(player, p)
	local ready = Validate.bool(p.ready)
	if ready == nil then
		return fail("Bad request.")
	end
	return result(TradeService.setReady(player, ready))
end

handlers[A.TradeCancel] = function(player, _p)
	TradeService.cancel(player, nil)
	return ok()
end

-- ---- bounty ---------------------------------------------------------------------
handlers[A.PlaceBounty] = function(player, p)
	local userId = Validate.int(p.userId, 1, 2 ^ 52)
	local coins = Validate.int(p.coins, 1, Config.Bounty.MaxCoins)
	if userId == nil or coins == nil then
		return fail("Bad request.")
	end
	return result(BountyService.placeWithCoins(player, userId, coins))
end

-- ---------------------------------------------------------------------------
local actionLimits: { [string]: { rate: number, burst: number } } = {
	[A.GetState] = { rate = 1, burst = 3 },
}

function Router.init()
	-- a freshly loaded player gets the full state pushed
	DataService.onLoaded(function(player, _profile)
		PlayerState.mark(player, table.unpack(Snapshot.Groups))
	end)

	Remotes.Request.OnServerInvoke = function(player: Player, action: any, payload: any): any
		if type(action) ~= "string" then
			return fail("Bad request.")
		end
		local handler = handlers[action]
		if handler == nil then
			return fail("Unknown action.")
		end
		if payload ~= nil and type(payload) ~= "table" then
			return fail("Bad request.")
		end
		local limit = actionLimits[action] or Config.RateLimit.Default
		if not Guard.allow(player, "req:" .. action, limit.rate, limit.burst) then
			return fail("Slow down.")
		end
		if not Guard.allow(player, "req:all", 12, 24) then
			return fail("Slow down.")
		end
		if DataService.get(player) == nil then
			return { ok = false, loading = true, err = "Still loading your data." }
		end
		local success, reply = pcall(handler, player, payload or {})
		if not success then
			warn("[UniBrawl] handler " .. action .. " failed: " .. tostring(reply))
			return fail("Server error.")
		end
		return reply
	end
end

return Router
