--!strict
-- Per-player runtime state (NOT saved) plus helpers every service uses: pushing state to
-- the client, notifications, coins, reward granting, leaderstats and Roblox policy flags.

local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Luck = require(Shared:WaitForChild("Luck"))
local Net = require(Shared:WaitForChild("Net"))
local Snapshot = require(Shared:WaitForChild("Snapshot"))
local Types = require(Shared:WaitForChild("Types"))
local Worlds = require(Shared:WaitForChild("Worlds"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local Remotes = require(script.Parent:WaitForChild("Remotes"))

local PlayerState = {}

export type Buff = { mult: number, untilT: number }
export type DamageEntry = { total: number, t: number }

export type PendingPurchase = {
	key: string,
	extra: { [string]: any },
	at: number,
}

export type Policy = {
	paidRandomRestricted: boolean,
	paidTrading: boolean,
}

export type Session = {
	dirty: { [string]: boolean },
	-- combat
	ult: number,
	cooldowns: { [string]: number },
	awakenedUntil: number,
	awakenedFinal: boolean,
	powerBuff: Buff?,
	hasteBuff: Buff?,
	shield: number,
	shieldUntil: number,
	momentumUntil: number,
	lastDamagedAt: number,
	lastCombatAt: number,
	damageLog: { [number]: DamageEntry },
	rewardedVictims: { [number]: number },
	-- misc
	tradeId: string?,
	autoRip: boolean,
	autoRipToken: number,
	pendingPurchase: PendingPurchase?,
	policy: Policy,
	loaded: boolean,
}

local sessions: { [Player]: Session } = {}

local function newSession(): Session
	return {
		dirty = {},
		ult = 0,
		cooldowns = {},
		awakenedUntil = 0,
		awakenedFinal = false,
		powerBuff = nil,
		hasteBuff = nil,
		shield = 0,
		shieldUntil = 0,
		momentumUntil = 0,
		lastDamagedAt = 0,
		lastCombatAt = 0,
		damageLog = {},
		rewardedVictims = {},
		tradeId = nil,
		autoRip = false,
		autoRipToken = 0,
		pendingPurchase = nil,
		-- safest defaults until the real policy has been fetched
		policy = { paidRandomRestricted = true, paidTrading = false },
		loaded = false,
	}
end

function PlayerState.session(player: Player): Session
	local s = sessions[player]
	if s == nil then
		s = newSession()
		sessions[player] = s
	end
	return s
end

function PlayerState.profile(player: Player): Types.Profile?
	return DataService.get(player)
end

function PlayerState.push(player: Player, kind: string, payload: any)
	if player.Parent ~= nil then
		Remotes.Push:FireClient(player, kind, payload)
	end
end

function PlayerState.notify(player: Player, text: string, kind: string?)
	PlayerState.push(player, Net.Push.Notify, { text = text, kind = kind or "info" })
end

-- Queue a state push for one or more snapshot groups (batched ~5x per second).
function PlayerState.mark(player: Player, ...: string)
	local s = PlayerState.session(player)
	for _, group in ipairs({ ... }) do
		s.dirty[group] = true
	end
end

function PlayerState.flush(player: Player)
	local s = sessions[player]
	local profile = DataService.get(player)
	if s == nil or profile == nil or next(s.dirty) == nil then
		return
	end
	local groups: { string } = {}
	for g in pairs(s.dirty) do
		table.insert(groups, g)
	end
	s.dirty = {}
	PlayerState.push(player, Net.Push.State, Snapshot.build(profile, groups))
end

function PlayerState.refreshLeaderstats(player: Player)
	local profile = DataService.get(player)
	local folder = player:FindFirstChild("leaderstats")
	if profile == nil or folder == nil then
		return
	end
	local coins = folder:FindFirstChild("Coins")
	if coins and coins:IsA("IntValue") then
		coins.Value = profile.coins
	end
	local kills = folder:FindFirstChild("Kills")
	if kills and kills:IsA("IntValue") then
		kills.Value = profile.kills
	end
	local rank = folder:FindFirstChild("Rank")
	if rank and rank:IsA("StringValue") then
		rank.Value = Worlds.rankName(Worlds.rankIndex(profile.sp))
	end
end

local function makeLeaderstats(player: Player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = folder
	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	kills.Parent = folder
	local rank = Instance.new("StringValue")
	rank.Name = "Rank"
	rank.Parent = folder
	folder.Parent = player
end

function PlayerState.addCoins(player: Player, amount: number)
	local profile = DataService.get(player)
	if profile == nil or amount <= 0 then
		return
	end
	amount = math.floor(amount)
	profile.coins += amount
	profile.coinsEarned += amount
	PlayerState.mark(player, "wallet")
	PlayerState.refreshLeaderstats(player)
end

function PlayerState.spendCoins(player: Player, amount: number): boolean
	local profile = DataService.get(player)
	if profile == nil or amount < 0 or profile.coins < amount then
		return false
	end
	profile.coins -= math.floor(amount)
	PlayerState.mark(player, "wallet")
	PlayerState.refreshLeaderstats(player)
	return true
end

-- xp for the equipped character is applied by CharacterService (registered at start-up to
-- avoid a require cycle).
local xpHandler: ((Player, number) -> ())? = nil
function PlayerState.setXpHandler(fn: (Player, number) -> ())
	xpHandler = fn
end

function PlayerState.addEventTokens(player: Player, eventId: string, amount: number)
	local profile = DataService.get(player)
	if profile == nil or amount <= 0 then
		return
	end
	profile.events.tokens[eventId] = (profile.events.tokens[eventId] or 0) + math.floor(amount)
	PlayerState.mark(player, "events")
end

function PlayerState.addPack(player: Player, packId: string, count: number, paid: boolean)
	local profile = DataService.get(player)
	if profile == nil or count <= 0 then
		return
	end
	profile.packs[packId] = (profile.packs[packId] or 0) + count
	if paid then
		profile.packsPaid[packId] = (profile.packsPaid[packId] or 0) + count
	end
	PlayerState.mark(player, "packs")
end

-- Grants a quest/event reward bundle. `eventId` says which event the tokens belong to.
function PlayerState.grantRewards(player: Player, rewards: Types.Rewards, eventId: string?)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	if rewards.coins ~= nil then
		PlayerState.addCoins(player, rewards.coins)
	end
	if rewards.xp ~= nil and xpHandler ~= nil then
		xpHandler(player, rewards.xp)
	end
	if rewards.tokens ~= nil and eventId ~= nil then
		PlayerState.addEventTokens(player, eventId, rewards.tokens)
	end
	if rewards.potions ~= nil then
		for tier, n in pairs(rewards.potions) do
			Luck.add(profile.potions, tier, n)
		end
		PlayerState.mark(player, "potions")
	end
	if rewards.packs ~= nil then
		for packId, n in pairs(rewards.packs) do
			PlayerState.addPack(player, packId, n, false)
		end
	end
end

function PlayerState.rewardText(rewards: Types.Rewards): string
	local parts: { string } = {}
	if rewards.coins then
		table.insert(parts, rewards.coins .. " coins")
	end
	if rewards.xp then
		table.insert(parts, rewards.xp .. " xp")
	end
	if rewards.tokens then
		table.insert(parts, rewards.tokens .. " event tokens")
	end
	if rewards.potions then
		for tier, n in pairs(rewards.potions) do
			local info = Luck.get(tier)
			table.insert(parts, n .. "x " .. (info and info.name or tier))
		end
	end
	if rewards.packs then
		for packId, n in pairs(rewards.packs) do
			table.insert(parts, n .. "x " .. packId .. " pack")
		end
	end
	return table.concat(parts, ", ")
end

local function loadPolicy(player: Player)
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	local s = PlayerState.session(player)
	if ok and type(info) == "table" then
		local data: any = info
		-- Missing fields are treated conservatively (restricted / not allowed).
		s.policy = {
			paidRandomRestricted = data.ArePaidRandomItemsRestricted ~= false,
			paidTrading = data.IsPaidItemTradingAllowed == true,
		}
	end
end

function PlayerState.init()
	DataService.onLoaded(function(player, _profile)
		local s = PlayerState.session(player)
		s.loaded = true
		makeLeaderstats(player)
		PlayerState.refreshLeaderstats(player)
		task.spawn(loadPolicy, player)
	end)

	-- Other PlayerRemoving handlers (trades, bounties, auto-rip) still need the session, and
	-- Roblox does not guarantee handler order, so the session is dropped a little later.
	Players.PlayerRemoving:Connect(function(player)
		task.delay(10, function()
			if player.Parent == nil then
				sessions[player] = nil
			end
		end)
	end)

	-- batched state pushes
	task.spawn(function()
		while true do
			task.wait(0.2)
			for player in pairs(sessions) do
				PlayerState.flush(player)
			end
		end
	end)
end

return PlayerState
