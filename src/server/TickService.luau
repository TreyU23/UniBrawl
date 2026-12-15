--!strict
-- One-second server tick: luck potion timers, AFK coins, regeneration passive and
-- expiry of temporary combat states.
--
-- AFK (OUTLINE): stand in the AFK zone in the lobby to earn coins. Rate comes from the
-- player's AFK tier (5/10/15/20 per minute) and is multiplied by 1.5 on weekdays (UTC).
-- Fractions are carried over so nothing is lost to rounding.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Luck = require(Shared:WaitForChild("Luck"))
local Stats = require(Shared:WaitForChild("Stats"))

local CharacterService = require(script.Parent:WaitForChild("CharacterService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local TickService = {}

local function rootAndHumanoid(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil
	end
	return root, humanoid
end

local ticks = 0

local function step(dt: number)
	ticks += 1
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = DataService.get(player)
		if profile ~= nil then
			local s = PlayerState.session(player)

			-- luck potion
			if profile.potions.remaining > 0 then
				if Luck.tick(profile.potions, dt) then
					PlayerState.notify(player, "Your luck potion ran out.", "info")
					PlayerState.mark(player, "potions")
				elseif ticks % 10 == 0 then
					PlayerState.mark(player, "potions")
				end
			end

			local root, humanoid = rootAndHumanoid(player)

			-- AFK coins
			local afkActive = false
			if root ~= nil and s.tradeId == nil and WorldService.inAfkZone(root.Position) then
				afkActive = true
				local perMinute = Economy.afkRate(profile.afkTier) * Economy.afkMultiplier(os.time())
				profile.afkCarry += perMinute * dt / 60
				local whole = math.floor(profile.afkCarry)
				if whole >= 1 then
					profile.afkCarry -= whole
					PlayerState.addCoins(player, whole)
				end
				profile.afkSeconds += dt
				if profile.afkSeconds >= 60 then
					local minutes = math.floor(profile.afkSeconds / 60)
					profile.afkSeconds -= minutes * 60
					QuestService.record(player, "afkMinute", minutes)
				end
				player:SetAttribute("AfkPerMin", perMinute)
			end
			if player:GetAttribute("AfkActive") ~= afkActive then
				player:SetAttribute("AfkActive", afkActive)
			end

			-- regeneration passive: heal after 5s out of combat
			if humanoid ~= nil and CharacterService.passive(player) == "regeneration" then
				if now - s.lastDamagedAt >= Stats.RegenDelay and humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * Stats.RegenFraction * dt)
				end
			end

			-- temporary combat states
			if s.awakenedUntil > 0 and now >= s.awakenedUntil then
				CharacterService.endAwakening(player)
			end
			local haste = s.hasteBuff
			if haste ~= nil and now >= haste.untilT then
				s.hasteBuff = nil
			end
			local power = s.powerBuff
			if power ~= nil and now >= power.untilT then
				s.powerBuff = nil
			end
			if s.shield > 0 and now >= s.shieldUntil then
				s.shield = 0
			end
			if humanoid ~= nil then
				local want = CharacterService.walkSpeed(player)
				if math.abs(humanoid.WalkSpeed - want) > 0.01 then
					humanoid.WalkSpeed = want
				end
			end
		end
	end
end

function TickService.init()
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			local dt = math.min(now - last, 5)
			last = now
			local ok, err = pcall(step, dt)
			if not ok then
				warn("[UniBrawl] tick error: " .. tostring(err))
			end
		end
	end)
end

return TickService
