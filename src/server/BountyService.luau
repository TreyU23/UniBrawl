--!strict
-- Bounty system (OUTLINE: "Payment bounty system - through coins or robux").
-- A player pays coins (or buys a Robux tier) to put a bounty on another player in the same
-- server. Whoever defeats the target collects the whole pot. Bounties live only in server
-- memory; if the target leaves, contributions are refunded as coins.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))

local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local BountyService = {}

type Bounty = {
	total: number,
	contributors: { [number]: number }, -- placer userId -> coins (Robux tiers count as coins)
}

local bounties: { [number]: Bounty } = {}

function BountyService.list(): { { userId: number, name: string, total: number } }
	local out: { { userId: number, name: string, total: number } } = {}
	for userId, b in pairs(bounties) do
		local target = Players:GetPlayerByUserId(userId)
		if target ~= nil then
			table.insert(out, { userId = userId, name = target.DisplayName, total = b.total })
		end
	end
	table.sort(out, function(a: { userId: number, name: string, total: number }, b: { userId: number, name: string, total: number }): boolean
		return a.total > b.total
	end)
	return out
end

function BountyService.broadcast(only: Player?)
	local list = BountyService.list()
	if only ~= nil then
		PlayerState.push(only, Net.Push.Bounties, list)
		return
	end
	for _, p in ipairs(Players:GetPlayers()) do
		PlayerState.push(p, Net.Push.Bounties, list)
	end
end

local function add(placer: Player, target: Player, coins: number)
	local b = bounties[target.UserId]
	if b == nil then
		b = { total = 0, contributors = {} }
		bounties[target.UserId] = b
	end
	b.total += coins
	b.contributors[placer.UserId] = (b.contributors[placer.UserId] or 0) + coins
	BountyService.broadcast()
	PlayerState.notify(target, placer.DisplayName .. " put a " .. Util.formatNumber(coins) .. " coin bounty on you!", "warn")
end

-- Validates a placement. Returns an error string or nil.
function BountyService.check(placer: Player, targetUserId: number, coins: number): (Player?, string?)
	local target = Players:GetPlayerByUserId(targetUserId)
	if target == nil then
		return nil, "That player is not in this server."
	end
	if target == placer then
		return nil, "You cannot place a bounty on yourself."
	end
	if coins < Config.Bounty.MinCoins or coins > Config.Bounty.MaxCoins then
		return nil, "Bounties must be between " .. Config.Bounty.MinCoins .. " and " .. Config.Bounty.MaxCoins .. " coins."
	end
	local existing = bounties[target.UserId]
	if existing ~= nil and existing.total + coins > Config.Bounty.MaxCoins then
		return nil, "That player already has the maximum bounty."
	end
	return target, nil
end

-- Pay with coins.
function BountyService.placeWithCoins(placer: Player, targetUserId: number, coins: number): (boolean, string?)
	local target, err = BountyService.check(placer, targetUserId, coins)
	if target == nil then
		return false, err
	end
	if not PlayerState.spendCoins(placer, coins) then
		return false, "Not enough coins."
	end
	add(placer, target, coins)
	return true, nil
end

-- Called by ShopService after a Robux bounty tier was paid for. Returns false when the
-- target is gone or capped; the caller then refunds the coin equivalent.
function BountyService.placePaid(placer: Player, targetUserId: number, coins: number): boolean
	local target = BountyService.check(placer, targetUserId, coins)
	if target == nil then
		return false
	end
	add(placer, target, coins)
	return true
end

-- Collects the bounty on `victim` for `killer`.
function BountyService.claim(killer: Player, victim: Player)
	local b = bounties[victim.UserId]
	if b == nil or killer == victim then
		return
	end
	bounties[victim.UserId] = nil
	PlayerState.addCoins(killer, b.total)
	PlayerState.notify(killer, "Bounty collected: +" .. Util.formatNumber(b.total) .. " coins!", "success")
	PlayerState.notify(victim, "Your bounty was claimed by " .. killer.DisplayName .. ".", "info")
	BountyService.broadcast()
end

function BountyService.init()
	Players.PlayerAdded:Connect(function(player)
		task.defer(function()
			BountyService.broadcast(player)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local b = bounties[player.UserId]
		if b ~= nil then
			bounties[player.UserId] = nil
			for userId, coins in pairs(b.contributors) do
				local placer = Players:GetPlayerByUserId(userId)
				if placer ~= nil and placer ~= player then
					PlayerState.addCoins(placer, coins)
					PlayerState.notify(placer, "Bounty target left: refunded " .. Util.formatNumber(coins) .. " coins.", "info")
				end
			end
		end
		task.defer(function()
			BountyService.broadcast(nil)
		end)
	end)
end

return BountyService
