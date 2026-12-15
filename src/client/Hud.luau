--!strict
-- Always-visible HUD: coins, rank, equipped character, luck timer, ability bar with
-- cooldowns and the ultimate meter, and the menu buttons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared:WaitForChild("Abilities"))
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Roster = require(Shared:WaitForChild("Roster"))
local Util = require(Shared:WaitForChild("Util"))
local Worlds = require(Shared:WaitForChild("Worlds"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local Hud = {}

local localPlayer = Players.LocalPlayer

local MENU: { { string } } = {
	{ "shop", "Packs" },
	{ "inventory", "Inventory" },
	{ "quests", "Quests" },
	{ "upgrades", "Upgrades" },
	{ "worlds", "Worlds" },
	{ "event", "Event" },
	{ "players", "Players" },
}

local SLOT_KEYS: { [string]: string } = { M1 = "LMB", Q = "Q", E = "E", R = "R", F = "F", G = "G" }

type SlotWidgets = {
	box: Frame,
	cover: Frame,
	timer: TextLabel,
	name: TextLabel,
}

function Hud.init(gui: ScreenGui, toggleWindow: (id: string) -> ())
	-- stats panel ---------------------------------------------------------------
	local stats = UIKit.frame(gui, UDim2.fromOffset(270, 124), UDim2.fromOffset(10, 10), UIKit.Theme.bg)
	stats.BackgroundTransparency = 0.25
	UIKit.corner(stats, 8)
	local coinsLabel = UIKit.label(stats, "", UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, 4), 22, Color3.fromRGB(255, 214, 90))
	coinsLabel.Font = Enum.Font.GothamBold
	local rankLabel = UIKit.label(stats, "", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 32), 14)
	local charLabel = UIKit.label(stats, "", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 52), 14)
	local xpBar = UIKit.progressBar(stats, UDim2.new(1, -16, 0, 6), UDim2.fromOffset(8, 72), 0, UIKit.Theme.accent)
	local zoneLabel = UIKit.label(stats, "", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 82), 13, UIKit.Theme.muted)
	local luckLabel = UIKit.label(stats, "", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 101), 13, UIKit.Theme.good)

	-- menu --------------------------------------------------------------------------
	local menu = UIKit.frame(gui, UDim2.fromOffset(110, #MENU * 40 + 6), UDim2.fromOffset(10, 142), UIKit.Theme.bg)
	menu.BackgroundTransparency = 0.25
	UIKit.corner(menu, 8)
	for i, entry in ipairs(MENU) do
		UIKit.button(menu, entry[2], UDim2.new(1, -10, 0, 34), UDim2.fromOffset(5, 5 + (i - 1) * 40), UIKit.Theme.panel2, function()
			toggleWindow(entry[1])
		end)
	end

	-- ability bar -------------------------------------------------------------------
	local barWidth = 6 * 72
	local bar = UIKit.frame(gui, UDim2.fromOffset(barWidth, 112), UDim2.new(0.5, -barWidth / 2, 1, -126), UIKit.Theme.bg)
	bar.BackgroundTransparency = 1
	local slots: { [string]: SlotWidgets } = {}
	for i, slot in ipairs(Abilities.AllSlots) do
		local box = UIKit.frame(bar, UDim2.fromOffset(66, 66), UDim2.fromOffset((i - 1) * 72, 38), UIKit.Theme.panel)
		UIKit.corner(box, 8)
		UIKit.stroke(box, UIKit.Theme.panel2, 2)
		local cover = UIKit.frame(box, UDim2.fromScale(1, 0), UDim2.fromScale(0, 0), Color3.new(0, 0, 0))
		cover.BackgroundTransparency = 0.45
		UIKit.corner(cover, 8)
		local key = UIKit.label(box, SLOT_KEYS[slot], UDim2.fromOffset(40, 16), UDim2.fromOffset(4, 2), 13, UIKit.Theme.warn)
		key.Font = Enum.Font.GothamBold
		key.ZIndex = 3
		local timer = UIKit.label(box, "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 20)
		timer.TextXAlignment = Enum.TextXAlignment.Center
		timer.Font = Enum.Font.GothamBold
		timer.ZIndex = 4
		local name = UIKit.label(bar, "", UDim2.fromOffset(70, 30), UDim2.fromOffset((i - 1) * 72 - 2, 6), 10, UIKit.Theme.muted)
		name.TextXAlignment = Enum.TextXAlignment.Center
		name.TextYAlignment = Enum.TextYAlignment.Bottom
		slots[slot] = { box = box, cover = cover, timer = timer, name = name }
		-- tap/click an ability box (mobile friendly)
		local hit = Instance.new("TextButton")
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Size = UDim2.fromScale(1, 1)
		hit.ZIndex = 6
		hit.Parent = box
		hit.Activated:Connect(function()
			local character = localPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				Api.useAbility(slot, root.Position + root.CFrame.LookVector * 40)
			end
		end)
	end

	-- update loop (10 Hz) ---------------------------------------------------------
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 0.1 then
			return
		end
		accumulator = 0
		local serverNow = workspace:GetServerTimeNow()

		coinsLabel.Text = "Coins " .. Util.formatNumber(State.num("coins"))
		local sp = State.num("sp")
		local rank = Worlds.rankIndex(sp)
		rankLabel.Text = "Rank " .. Worlds.rankName(rank) .. "  |  " .. Util.formatNumber(State.num("kills")) .. " kills"

		local chars: any = State.get("chars")
		local equippedUid: any = State.get("equippedUid")
		local inst: any = nil
		if type(chars) == "table" and type(equippedUid) == "string" and equippedUid ~= "" then
			inst = chars[equippedUid]
		end
		local def = if inst then Roster.get(inst.id) else nil
		if inst ~= nil and def ~= nil then
			charLabel.Text = Roster.displayName(def) .. "  Lv." .. inst.level
			charLabel.TextColor3 = UIKit.rarityColor(def.rarity)
			local frac = 1
			if inst.level < Config.Inventory.MaxLevel then
				frac = (inst.xp or 0) / Economy.xpToNext(inst.level)
			end
			local fill = xpBar:FindFirstChildOfClass("Frame")
			if fill then
				fill.Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1)
			end
		else
			charLabel.Text = "No character equipped"
			charLabel.TextColor3 = UIKit.Theme.muted
		end

		-- where am I?
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local p = root.Position
			if Worlds.inLobby(p.X, p.Y, p.Z) then
				zoneLabel.Text = "Lobby - safe zone"
				zoneLabel.TextColor3 = UIKit.Theme.good
			else
				local idx = Worlds.worldIndexAt(p.X, p.Z)
				local world = if idx then Worlds.List[idx] else nil
				zoneLabel.Text = if world then ("World: " .. Worlds.displayName(world) .. " - PvP") else "PvP zone"
				zoneLabel.TextColor3 = UIKit.Theme.bad
			end
		end

		local luck, remaining = Helpers.luck()
		if remaining > 0 then
			luckLabel.Text = "Luck x" .. luck .. "  " .. Util.formatTime(remaining)
		elseif localPlayer:GetAttribute("AfkActive") == true then
			luckLabel.Text = "AFK +" .. tostring(localPlayer:GetAttribute("AfkPerMin") or 0) .. " coins/min"
		else
			luckLabel.Text = ""
		end

		-- ability bar
		local ult = tonumber(localPlayer:GetAttribute("Ult")) or 0
		local awakened = localPlayer:GetAttribute("Awakened") == true
		for _, slot in ipairs(Abilities.AllSlots) do
			local w = slots[slot]
			if def ~= nil then
				w.name.Text = if slot == "G" then "Awaken" else Abilities.displayName(def, slot)
			else
				w.name.Text = ""
			end
			if slot == "G" then
				if awakened then
					local endsAt = tonumber(localPlayer:GetAttribute("AwakenEnd")) or serverNow
					w.timer.Text = string.format("%.0f", math.max(0, endsAt - serverNow))
					w.timer.TextColor3 = Color3.fromRGB(255, 220, 90)
					w.cover.Size = UDim2.fromScale(1, 0)
					w.box.BackgroundColor3 = Color3.fromRGB(110, 80, 20)
				else
					w.timer.Text = string.format("%d%%", math.floor(ult))
					w.timer.TextColor3 = if ult >= 100 then Color3.fromRGB(255, 220, 90) else UIKit.Theme.text
					w.cover.Size = UDim2.fromScale(1, 1 - math.clamp(ult / 100, 0, 1))
					w.box.BackgroundColor3 = if ult >= 100 then Color3.fromRGB(110, 80, 20) else UIKit.Theme.panel
				end
			else
				local readyAt = tonumber(localPlayer:GetAttribute("CD_" .. slot)) or 0
				local left = readyAt - serverNow
				local total = Abilities.baseCooldown(slot)
				if left > 0.05 then
					w.cover.Size = UDim2.fromScale(1, math.clamp(left / math.max(total, 0.1), 0, 1))
					w.timer.Text = if left >= 1 then string.format("%.0f", left) else string.format("%.1f", left)
				else
					w.cover.Size = UDim2.fromScale(1, 0)
					w.timer.Text = ""
				end
			end
		end
	end)
end

return Hud
