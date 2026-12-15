--!strict
-- UniBrawl server bootstrap. Order matters: data first, then services that depend on it.

local Players = game:GetService("Players")

-- Profiles are loaded BEFORE a character spawns, so the engine's auto-spawn is disabled and
-- CharacterService.spawn / CombatService (respawn) take over.
Players.CharacterAutoLoads = false

local DataService = require(script.Parent.DataService)
local PlayerState = require(script.Parent.PlayerState)
local WorldService = require(script.Parent.WorldService)
local CharacterService = require(script.Parent.CharacterService)
local QuestService = require(script.Parent.QuestService)
local BountyService = require(script.Parent.BountyService)
local PackService = require(script.Parent.PackService)
local TradeService = require(script.Parent.TradeService)
local TickService = require(script.Parent.TickService)
local ShopService = require(script.Parent.ShopService)
local CombatService = require(script.Parent.CombatService)
local Router = require(script.Parent.Router)

DataService.init()
PlayerState.init()
WorldService.init()
CharacterService.init()
QuestService.init()
BountyService.init()
PackService.init()
TradeService.init()
TickService.init()
ShopService.init()
CombatService.init()
Router.init()

local function onPlayerAdded(player: Player)
	local profile = DataService.handlePlayer(player)
	if profile == nil or player.Parent == nil then
		return
	end
	CharacterService.spawn(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

print("[UniBrawl] server ready")
