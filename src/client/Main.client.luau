--!strict
-- UniBrawl client bootstrap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Roster = require(Shared:WaitForChild("Roster"))

local Api = require(script.Parent.Api)
local Combat = require(script.Parent.Combat)
local Helpers = require(script.Parent.Helpers)
local Hud = require(script.Parent.Hud)
local MetropolisMood = require(script.Parent.MetropolisMood)
local Notify = require(script.Parent.Notify)
local PackReveal = require(script.Parent.PackReveal)
local Starter = require(script.Parent.Starter)
local State = require(script.Parent.State)
local TradeUI = require(script.Parent.TradeUI)
local Windows = require(script.Parent.Windows)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "UniBrawlUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
gui.DisplayOrder = 5
gui.Parent = playerGui

Notify.init(gui)
Windows.init(gui)
PackReveal.init(gui)
TradeUI.init(gui)
Starter.init(gui)

Windows.register("shop", "Packs & Shop", require(script.Parent.panels_Shop), { "packs", "pity", "potions", "flags" })
Windows.register("inventory", "Inventory", require(script.Parent.panels_Inventory), { "chars", "equippedUid", "slots" })
Windows.register("quests", "Quests", require(script.Parent.panels_Quests), { "quests", "eventTokens" })
Windows.register("upgrades", "Upgrades & Auto-rip", require(script.Parent.panels_Upgrades), { "afkTier", "slots", "potions", "settings" })
Windows.register("worlds", "Worlds", require(script.Parent.panels_Worlds), { "sp", "rank", "worldKills" })
Windows.register("event", "Event", require(script.Parent.panels_Event), { "eventTokens", "eventLockedBought" })
Windows.register("players", "Players - Trade & Bounty", require(script.Parent.panels_Players), { "bounties" })

Hud.init(gui, function(id)
	Windows.toggle(id)
end)
Combat.init(function()
	return Windows.current() ~= nil
end)
MetropolisMood.init()

-- server -> client messages (connect BEFORE asking for state so nothing is missed)
Api.Push.OnClientEvent:Connect(function(kind: any, payload: any)
	if kind == Net.Push.State and type(payload) == "table" then
		State.merge(payload)
	elseif kind == Net.Push.Notify and type(payload) == "table" then
		Notify.show(tostring(payload.text), tostring(payload.kind))
	elseif kind == Net.Push.Trade and type(payload) == "table" then
		TradeUI.handle(payload)
	elseif kind == Net.Push.Bounties and type(payload) == "table" then
		State.merge({ bounties = payload })
	elseif kind == Net.Push.Dash then
		Combat.dash(payload)
	elseif kind == Net.Push.Fx then
		Combat.fx(payload)
	elseif kind == Net.Push.Reveal and type(payload) == "table" then
		if payload.stopped ~= nil then
			Notify.show(tostring(payload.stopped), "warn")
		elseif type(payload.reveal) == "table" then
			local received = payload.reveal.received
			local def = Roster.get(received.id)
			if def ~= nil then
				local text = "Auto-rip: " .. Helpers.charName(received.id) .. " (" .. Helpers.rarityName(received.rarity) .. ")"
				if received.sold then
					text ..= " sold +" .. Helpers.coins(received.coins)
				end
				Notify.show(text, if received.sold then "info" else "success")
			end
		end
	end
end)

-- A pack the server still holds for us (for example after a failed pick) is shown again.
State.onChange(function(delta)
	if delta.hasPending ~= nil and State.get("hasPending") == true then
		if not PackReveal.isVisible() and localPlayer:GetAttribute("AutoRip") ~= true then
			PackReveal.start(Config.Cards.PerPack)
		end
	end
end)

-- initial state (the server may still be loading our data: retry)
task.spawn(function()
	for _ = 1, 60 do
		local reply = Api.call(Net.Action.GetState, {})
		if reply.ok and type(reply.state) == "table" then
			State.merge(reply.state :: { [string]: any })
			return
		end
		task.wait(1)
	end
	Notify.show("Could not load your data. Please rejoin.", "error")
end)

