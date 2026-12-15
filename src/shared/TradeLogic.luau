--!strict
-- Pure trade state machine and validation (OUTLINE: "Can trade characters").
--
-- Rules (my decisions):
--   * Only characters are traded. Equipped and locked characters cannot be offered.
--   * Changing either offer clears BOTH players' "ready" flags (no bait-and-switch).
--   * The swap is re-validated at commit time against the live profiles (ownership, slots,
--     policy) so a stale session can never duplicate or lose a character.
--   * Characters bought with Robux (rb = true) are only tradable when Roblox's policy
--     allows paid-item trading for BOTH players (PolicyService.IsPaidItemTradingAllowed).

local Config = require(script.Parent.Config)
local InventoryLogic = require(script.Parent.InventoryLogic)
local Types = require(script.Parent.Types)

local TradeLogic = {}

export type Side = {
	userId: number,
	offer: { string },
	ready: boolean,
}

export type Trade = {
	id: string,
	a: Side,
	b: Side,
	version: number,
	status: string, -- "open" | "done" | "cancelled"
}

export type Policy = {
	a: boolean, -- player A may trade paid items
	b: boolean,
}

function TradeLogic.new(id: string, aUserId: number, bUserId: number): Trade
	return {
		id = id,
		a = { userId = aUserId, offer = {}, ready = false },
		b = { userId = bUserId, offer = {}, ready = false },
		version = 1,
		status = "open",
	}
end

-- Returns (mine, theirs) or nil if the user is not part of the trade.
function TradeLogic.sides(trade: Trade, userId: number): (Side?, Side?)
	if trade.a.userId == userId then
		return trade.a, trade.b
	elseif trade.b.userId == userId then
		return trade.b, trade.a
	end
	return nil, nil
end

function TradeLogic.setOffer(trade: Trade, userId: number, uids: { string }): (boolean, string?)
	if trade.status ~= "open" then
		return false, "Trade is closed."
	end
	local mine = TradeLogic.sides(trade, userId)
	if mine == nil then
		return false, "Not part of this trade."
	end
	if #uids > Config.Trade.MaxOfferSize then
		return false, "Too many characters offered."
	end
	local seen: { [string]: boolean } = {}
	local clean: { string } = {}
	for _, uid in ipairs(uids) do
		if type(uid) ~= "string" then
			return false, "Bad offer."
		end
		if seen[uid] then
			return false, "Duplicate character in offer."
		end
		seen[uid] = true
		table.insert(clean, uid)
	end
	mine.offer = clean
	trade.a.ready = false
	trade.b.ready = false
	trade.version += 1
	return true, nil
end

function TradeLogic.setReady(trade: Trade, userId: number, ready: boolean): (boolean, string?)
	if trade.status ~= "open" then
		return false, "Trade is closed."
	end
	local mine = TradeLogic.sides(trade, userId)
	if mine == nil then
		return false, "Not part of this trade."
	end
	if ready and #trade.a.offer == 0 and #trade.b.offer == 0 then
		return false, "Offer at least one character."
	end
	mine.ready = ready
	trade.version += 1
	return true, nil
end

function TradeLogic.bothReady(trade: Trade): boolean
	return trade.status == "open" and trade.a.ready and trade.b.ready
end

local function checkSide(profile: Types.Profile, side: Side, paidOk: boolean): (boolean, string?)
	for _, uid in ipairs(side.offer) do
		local inst = profile.chars[uid]
		if inst == nil then
			return false, "A character in the trade is no longer owned."
		end
		if profile.equippedUid == uid then
			return false, "An equipped character cannot be traded."
		end
		if inst.locked then
			return false, "A locked character cannot be traded."
		end
		if inst.rb and not paidOk then
			return false, "Characters bought with Robux cannot be traded in your region."
		end
	end
	return true, nil
end

-- Full validation against the live profiles. `policy` says whether each player may trade
-- paid items; a Robux character needs BOTH to be allowed.
function TradeLogic.validate(trade: Trade, profA: Types.Profile, profB: Types.Profile, policy: Policy): (boolean, string?)
	if trade.status ~= "open" then
		return false, "Trade is closed."
	end
	if #trade.a.offer == 0 and #trade.b.offer == 0 then
		return false, "Nothing to trade."
	end
	local paidOk = policy.a and policy.b
	local okA, errA = checkSide(profA, trade.a, paidOk)
	if not okA then
		return false, errA
	end
	local okB, errB = checkSide(profB, trade.b, paidOk)
	if not okB then
		return false, errB
	end
	local usedA = InventoryLogic.used(profA) - #trade.a.offer + #trade.b.offer
	if usedA > InventoryLogic.capacity(profA) then
		return false, "Not enough inventory slots for the trade (player 1)."
	end
	local usedB = InventoryLogic.used(profB) - #trade.b.offer + #trade.a.offer
	if usedB > InventoryLogic.capacity(profB) then
		return false, "Not enough inventory slots for the trade (player 2)."
	end
	return true, nil
end

export type CommitResult = {
	toA: { Types.CharInstance },
	toB: { Types.CharInstance },
}

-- Performs the swap. No yields happen in here, so the swap is atomic on the server.
function TradeLogic.commit(trade: Trade, profA: Types.Profile, profB: Types.Profile, policy: Policy): (CommitResult?, string?)
	local ok, err = TradeLogic.validate(trade, profA, profB, policy)
	if not ok then
		return nil, err
	end
	local movedFromA: { Types.CharInstance } = {}
	for _, uid in ipairs(trade.a.offer) do
		local inst = InventoryLogic.remove(profA, uid)
		assert(inst ~= nil, "validated instance vanished")
		table.insert(movedFromA, inst)
	end
	local movedFromB: { Types.CharInstance } = {}
	for _, uid in ipairs(trade.b.offer) do
		local inst = InventoryLogic.remove(profB, uid)
		assert(inst ~= nil, "validated instance vanished")
		table.insert(movedFromB, inst)
	end
	local toA: { Types.CharInstance } = {}
	for _, inst in ipairs(movedFromB) do
		table.insert(toA, InventoryLogic.insertForeign(profA, inst))
	end
	local toB: { Types.CharInstance } = {}
	for _, inst in ipairs(movedFromA) do
		table.insert(toB, InventoryLogic.insertForeign(profB, inst))
	end
	trade.status = "done"
	return { toA = toA, toB = toB }, nil
end

function TradeLogic.cancel(trade: Trade)
	if trade.status == "open" then
		trade.status = "cancelled"
		trade.version += 1
	end
end

return TradeLogic
