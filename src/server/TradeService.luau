--!strict
-- Player-to-player character trading. The rules (validation, atomic swap) live in the pure
-- shared/TradeLogic.luau; this module handles invitations, sessions, networking and saving.
--
-- Safety properties:
--   * every change to either offer clears both "ready" flags;
--   * after both players are ready there is a short countdown, and any change cancels it;
--   * the swap is re-validated against the LIVE profiles at commit time;
--   * a trade is cancelled if either player leaves, dies in a way that changes ownership,
--     or the session times out;
--   * both profiles are saved right after a successful swap.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local TradeLogic = require(Shared:WaitForChild("TradeLogic"))
local Types = require(Shared:WaitForChild("Types"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local TradeService = {}

type Session = {
	trade: TradeLogic.Trade,
	players: { [number]: Player }, -- userId -> player
	startedAt: number,
	confirmVersion: number, -- trade.version when the countdown started (0 = none)
}

type Request = {
	fromUserId: number,
	at: number,
}

local sessions: { [string]: Session } = {}
local requests: { [number]: Request } = {} -- keyed by target userId

local function summary(inst: Types.CharInstance): { [string]: any }
	return {
		uid = inst.uid,
		id = inst.id,
		level = inst.level,
		awakened = inst.awakened,
		skin = inst.skin,
		rb = inst.rb,
	}
end

local function sideSnapshot(session: Session, userId: number): { [string]: any }
	local trade = session.trade
	local side = if trade.a.userId == userId then trade.a else trade.b
	local player = session.players[userId]
	local profile = if player then DataService.get(player) else nil
	local offer: { { [string]: any } } = {}
	if profile ~= nil then
		for _, uid in ipairs(side.offer) do
			local inst = profile.chars[uid]
			if inst ~= nil then
				table.insert(offer, summary(inst))
			end
		end
	end
	return {
		userId = userId,
		name = if player then player.DisplayName else "?",
		ready = side.ready,
		offer = offer,
	}
end

local function pushState(session: Session)
	local trade = session.trade
	for userId, player in pairs(session.players) do
		local otherId = if trade.a.userId == userId then trade.b.userId else trade.a.userId
		PlayerState.push(player, Net.Push.Trade, {
			kind = "update",
			id = trade.id,
			version = trade.version,
			confirming = session.confirmVersion == trade.version and TradeLogic.bothReady(trade),
			confirmSeconds = Config.Trade.ConfirmDelaySeconds,
			me = sideSnapshot(session, userId),
			them = sideSnapshot(session, otherId),
		})
	end
end

local function closeSession(session: Session, result: string, message: string)
	local trade = session.trade
	if trade.status == "open" then
		TradeLogic.cancel(trade)
	end
	sessions[trade.id] = nil
	for _, player in pairs(session.players) do
		local s = PlayerState.session(player)
		if s.tradeId == trade.id then
			s.tradeId = nil
		end
		PlayerState.push(player, Net.Push.Trade, { kind = "closed", result = result, message = message })
	end
end

local function sessionOf(player: Player): Session?
	local s = PlayerState.session(player)
	if s.tradeId == nil then
		return nil
	end
	return sessions[s.tradeId]
end

local function policyFor(session: Session): TradeLogic.Policy
	local pa = session.players[session.trade.a.userId]
	local pb = session.players[session.trade.b.userId]
	return {
		a = pa ~= nil and PlayerState.session(pa).policy.paidTrading,
		b = pb ~= nil and PlayerState.session(pb).policy.paidTrading,
	}
end

local function commit(session: Session)
	local trade = session.trade
	local pa = session.players[trade.a.userId]
	local pb = session.players[trade.b.userId]
	if pa == nil or pb == nil or pa.Parent == nil or pb.Parent == nil then
		closeSession(session, "cancelled", "The other player left.")
		return
	end
	local profA = DataService.get(pa)
	local profB = DataService.get(pb)
	if profA == nil or profB == nil then
		closeSession(session, "cancelled", "Trade failed.")
		return
	end
	local result, err = TradeLogic.commit(trade, profA, profB, policyFor(session))
	if result == nil then
		closeSession(session, "failed", err or "Trade failed.")
		return
	end
	PlayerState.mark(pa, "inventory")
	PlayerState.mark(pb, "inventory")
	closeSession(session, "done", "Trade complete!")
	QuestService.record(pa, "trade", 1)
	QuestService.record(pb, "trade", 1)
	-- persist immediately: a crash right after a trade must not duplicate characters
	task.spawn(DataService.save, pa, false)
	task.spawn(DataService.save, pb, false)
end

local function startCountdown(session: Session)
	local trade = session.trade
	session.confirmVersion = trade.version
	pushState(session)
	local startVersion = trade.version
	task.delay(Config.Trade.ConfirmDelaySeconds, function()
		if sessions[trade.id] ~= session then
			return
		end
		if trade.status == "open" and trade.version == startVersion and TradeLogic.bothReady(trade) then
			commit(session)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Public API (called from Router)
-- ---------------------------------------------------------------------------
function TradeService.request(player: Player, targetUserId: number): (boolean, string?)
	local target = Players:GetPlayerByUserId(targetUserId)
	if target == nil or target == player then
		return false, "That player is not available."
	end
	if DataService.get(player) == nil or DataService.get(target) == nil then
		return false, "That player is still loading."
	end
	local mine = PlayerState.session(player)
	local theirs = PlayerState.session(target)
	if mine.tradeId ~= nil then
		return false, "Finish your current trade first."
	end
	if theirs.tradeId ~= nil then
		return false, "That player is already trading."
	end
	local existing = requests[target.UserId]
	if existing ~= nil and os.clock() - existing.at < Config.Trade.RequestTimeoutSeconds and existing.fromUserId ~= player.UserId then
		return false, "That player has a pending request."
	end
	requests[target.UserId] = { fromUserId = player.UserId, at = os.clock() }
	PlayerState.push(target, Net.Push.Trade, {
		kind = "request",
		fromUserId = player.UserId,
		fromName = player.DisplayName,
		seconds = Config.Trade.RequestTimeoutSeconds,
	})
	return true, nil
end

function TradeService.respond(player: Player, fromUserId: number, accept: boolean): (boolean, string?)
	local req = requests[player.UserId]
	if req == nil or req.fromUserId ~= fromUserId then
		return false, "That request expired."
	end
	requests[player.UserId] = nil
	local from = Players:GetPlayerByUserId(fromUserId)
	if from == nil then
		return false, "That player left."
	end
	if not accept then
		PlayerState.notify(from, player.DisplayName .. " declined your trade request.", "info")
		return true, nil
	end
	if os.clock() - req.at > Config.Trade.RequestTimeoutSeconds then
		return false, "That request expired."
	end
	local a = PlayerState.session(from)
	local b = PlayerState.session(player)
	if a.tradeId ~= nil or b.tradeId ~= nil then
		return false, "One of you is already trading."
	end
	local id = HttpService:GenerateGUID(false)
	local trade = TradeLogic.new(id, from.UserId, player.UserId)
	local session: Session = {
		trade = trade,
		players = { [from.UserId] = from, [player.UserId] = player },
		startedAt = os.clock(),
		confirmVersion = 0,
	}
	sessions[id] = session
	a.tradeId = id
	b.tradeId = id
	pushState(session)
	task.delay(Config.Trade.SessionTimeoutSeconds, function()
		if sessions[id] == session and trade.status == "open" then
			closeSession(session, "cancelled", "The trade timed out.")
		end
	end)
	return true, nil
end

function TradeService.setOffer(player: Player, uids: { string }): (boolean, string?)
	local session = sessionOf(player)
	local profile = DataService.get(player)
	if session == nil or profile == nil then
		return false, "You are not in a trade."
	end
	local paidOk = policyFor(session)
	local allowPaid = paidOk.a and paidOk.b
	for _, uid in ipairs(uids) do
		local inst = profile.chars[uid]
		if inst == nil then
			return false, "You do not own that character."
		end
		if profile.equippedUid == uid then
			return false, "Unequip that character before trading it."
		end
		if inst.locked then
			return false, "Unlock that character before trading it."
		end
		if inst.rb and not allowPaid then
			return false, "Characters bought with Robux cannot be traded for your account."
		end
	end
	local ok, err = TradeLogic.setOffer(session.trade, player.UserId, uids)
	if not ok then
		return false, err
	end
	session.confirmVersion = 0
	pushState(session)
	return true, nil
end

function TradeService.setReady(player: Player, ready: boolean): (boolean, string?)
	local session = sessionOf(player)
	if session == nil then
		return false, "You are not in a trade."
	end
	local ok, err = TradeLogic.setReady(session.trade, player.UserId, ready)
	if not ok then
		return false, err
	end
	if TradeLogic.bothReady(session.trade) then
		startCountdown(session)
	else
		session.confirmVersion = 0
		pushState(session)
	end
	return true, nil
end

function TradeService.cancel(player: Player, reason: string?)
	local session = sessionOf(player)
	if session == nil then
		return
	end
	closeSession(session, "cancelled", reason or (player.DisplayName .. " cancelled the trade."))
end

-- Is this character currently offered in a trade? (blocks selling it)
function TradeService.offeredUids(player: Player): { [string]: boolean }
	local out: { [string]: boolean } = {}
	local session = sessionOf(player)
	if session == nil then
		return out
	end
	local trade = session.trade
	local side = if trade.a.userId == player.UserId then trade.a else trade.b
	for _, uid in ipairs(side.offer) do
		out[uid] = true
	end
	return out
end

function TradeService.init()
	Players.PlayerRemoving:Connect(function(player)
		requests[player.UserId] = nil
		for target, req in pairs(requests) do
			if req.fromUserId == player.UserId then
				requests[target] = nil
			end
		end
		local session = sessionOf(player)
		if session ~= nil then
			closeSession(session, "cancelled", player.DisplayName .. " left the game.")
		end
	end)
end

return TradeService
