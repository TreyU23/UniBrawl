--!strict
-- Applies quest progress, rollover and rewards to live profiles. The rules themselves live in
-- shared/Quests.luau (pure and unit tested).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Events = require(Shared:WaitForChild("Events"))
local Quests = require(Shared:WaitForChild("Quests"))
local Roster = require(Shared:WaitForChild("Roster"))

local CharacterService = require(script.Parent:WaitForChild("CharacterService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local QuestService = {}

local AWAKENING_KINDS: { [string]: boolean } = {
	kill = true,
	assist = true,
	ultimate = true,
	damage = true,
	worldKill = true,
}

-- Rolls daily/weekly/event sets if the UTC day/week/event changed. Cheap when nothing changed.
function QuestService.refresh(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	if Quests.rollover(profile.quests, os.time(), Config.ActiveEventId) then
		PlayerState.mark(player, "quests")
	end
end

function QuestService.record(player: Player, kind: string, amount: number, ctx: Quests.Context?)
	local profile = DataService.get(player)
	if profile == nil or amount <= 0 then
		return
	end
	QuestService.refresh(player)
	if Quests.progress(profile.quests, kind, amount, ctx) then
		PlayerState.mark(player, "quests")
	end

	if AWAKENING_KINDS[kind] then
		local inst, def = CharacterService.getEquipped(player)
		if inst ~= nil and def ~= nil and inst.aq ~= nil then
			local steps = Quests.awakeningProgress(inst, kind, amount, ctx)
			PlayerState.mark(player, "inventory")
			for _, step in ipairs(steps) do
				PlayerState.addCoins(player, step.coins)
				if step.finished then
					PlayerState.grantRewards(player, Quests.AwakeningFinalRewards, nil)
					PlayerState.notify(
						player,
						Roster.displayName(def) .. " has AWAKENED! Final form unlocked. Reward: " .. PlayerState.rewardText(Quests.AwakeningFinalRewards),
						"success"
					)
				else
					PlayerState.notify(
						player,
						"Awakening step " .. step.step .. " complete! +" .. step.coins .. " coins",
						"success"
					)
				end
			end
		end
	end
end

function QuestService.claim(player: Player, section: string, index: number): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	QuestService.refresh(player)
	local rewards, err = Quests.claim(profile.quests, section, index)
	if rewards == nil then
		return false, err
	end
	local eventId: string? = nil
	if section == "event" then
		eventId = profile.quests.eventId
	end
	PlayerState.grantRewards(player, rewards, eventId)
	PlayerState.mark(player, "quests")
	PlayerState.notify(player, "Quest reward: " .. PlayerState.rewardText(rewards), "success")
	return true, nil
end

function QuestService.claimEventPrize(player: Player): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local ev, err = Quests.claimEventPrize(profile.quests)
	if ev == nil then
		return false, err
	end
	PlayerState.addCoins(player, ev.prizeCoins)
	PlayerState.addPack(player, ev.prizePack, 1, false)
	PlayerState.mark(player, "quests")
	PlayerState.notify(player, ev.name .. " prize: " .. ev.prizeCoins .. " coins + 1 " .. ev.prizePack .. " pack!", "success")
	return true, nil
end

function QuestService.startAwakening(player: Player, uid: string): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local inst = profile.chars[uid]
	if inst == nil then
		return false, "Character not found."
	end
	local result = Quests.awakeningStart(inst)
	if not result.ok then
		return false, result.err
	end
	PlayerState.mark(player, "inventory")
	PlayerState.notify(player, "Awakening quest started! Progress counts while this character is equipped.", "success")
	return true, nil
end

function QuestService.init()
	DataService.onLoaded(function(player, _profile)
		QuestService.refresh(player)
		PlayerState.mark(player, "quests")
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in ipairs(Players:GetPlayers()) do
				QuestService.refresh(player)
			end
		end
	end)
end

-- Exposed so EventService can show the active event name.
QuestService.activeEvent = Events.active

return QuestService
