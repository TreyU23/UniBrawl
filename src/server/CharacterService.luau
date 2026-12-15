--!strict
-- Applies the equipped character to the player's avatar (health, speed, nameplate, aura)
-- and handles equipping and character xp.
--
-- Scope note: avatars keep the player's normal Roblox look. The equipped character is shown
-- with a nameplate and a coloured aura (rarity / element / skin tint). To show real models,
-- load a HumanoidDescription or morph in `apply` using the character's id.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared:WaitForChild("Abilities"))
local Config = require(Shared:WaitForChild("Config"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Roster = require(Shared:WaitForChild("Roster"))
local Stats = require(Shared:WaitForChild("Stats"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local CharacterService = {}

local function colorOf(hex: number): Color3
	return Color3.fromRGB(Util.rgb(hex))
end

function CharacterService.getEquipped(player: Player): (Types.CharInstance?, Roster.CharDef?)
	local profile = DataService.get(player)
	if profile == nil or profile.equippedUid == nil then
		return nil, nil
	end
	local inst = profile.chars[profile.equippedUid]
	if inst == nil then
		return nil, nil
	end
	local def = Roster.get(inst.id)
	if def == nil then
		return nil, nil
	end
	return inst, def
end

function CharacterService.passive(player: Player): string?
	local _, def = CharacterService.getEquipped(player)
	if def == nil then
		return nil
	end
	return Abilities.passiveFor(def)
end

-- (Re)spawns the avatar. CharacterAutoLoads is off so profiles are loaded before spawning.
function CharacterService.spawn(player: Player)
	local ok = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok and player.Parent ~= nil then
		local legacy: any = player
		pcall(function()
			legacy:LoadCharacter()
		end)
	end
end

function CharacterService.isAwakened(player: Player): boolean
	local s = PlayerState.session(player)
	return os.clock() < s.awakenedUntil
end

-- Walk speed including awakened form, haste buff and momentum.
function CharacterService.walkSpeed(player: Player): number
	local s = PlayerState.session(player)
	local now = os.clock()
	local speed = Config.Combat.BaseWalkSpeed
	if now < s.awakenedUntil then
		speed *= Stats.awakenParams(s.awakenedFinal).speed
	end
	local haste = s.hasteBuff
	if haste ~= nil and now < haste.untilT then
		speed *= haste.mult
	end
	if now < s.momentumUntil then
		speed *= Stats.MomentumSpeed
	end
	return speed
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

function CharacterService.refreshSpeed(player: Player)
	local humanoid = humanoidOf(player)
	if humanoid ~= nil then
		humanoid.WalkSpeed = CharacterService.walkSpeed(player)
	end
end

local function clearVisuals(character: Model)
	local plate = character:FindFirstChild("UniNameplate", true)
	if plate then
		plate:Destroy()
	end
	local aura = character:FindFirstChild("UniAura")
	if aura then
		aura:Destroy()
	end
end

local function applyVisuals(character: Model, inst: Types.CharInstance, def: Roster.CharDef, awakened: boolean)
	local rarityInfo = Rarity.get(def.rarity)
	local rarityColor = if rarityInfo then colorOf(rarityInfo.color) else Color3.new(1, 1, 1)
	local skin = Roster.skinInfo(inst.skin)
	local tint = if skin then colorOf(skin.tint) else colorOf(Roster.Elements[def.element] or 0xFFFFFF)

	local aura = character:FindFirstChild("UniAura")
	if aura == nil or not aura:IsA("Highlight") then
		if aura then
			aura:Destroy()
		end
		local h = Instance.new("Highlight")
		h.Name = "UniAura"
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = character
		aura = h
	end
	local highlight = aura :: Highlight
	highlight.FillColor = tint
	highlight.OutlineColor = rarityColor
	highlight.FillTransparency = if awakened then 0.45 else 0.85
	highlight.OutlineTransparency = 0

	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local plate = head:FindFirstChild("UniNameplate")
		if plate then
			plate:Destroy()
		end
		local gui = Instance.new("BillboardGui")
		gui.Name = "UniNameplate"
		gui.Size = UDim2.fromOffset(220, 46)
		gui.StudsOffset = Vector3.new(0, 3, 0)
		gui.AlwaysOnTop = false
		gui.MaxDistance = 90
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = rarityColor
		label.TextStrokeTransparency = 0.25
		local suffix = if awakened then " [AWAKENED]" else ""
		label.Text = Roster.displayName(def) .. "  Lv." .. inst.level .. suffix
		label.Parent = gui
		gui.Parent = head
	end
end

-- (Re)configures the current avatar for the equipped character.
function CharacterService.apply(player: Player, fullHeal: boolean)
	local character = player.Character
	local humanoid = humanoidOf(player)
	if character == nil or humanoid == nil then
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local inst, def = CharacterService.getEquipped(player)
	if inst == nil or def == nil then
		clearVisuals(character)
		humanoid.MaxHealth = Config.Combat.BaseHealth
		if fullHeal then
			humanoid.Health = humanoid.MaxHealth
		end
		humanoid.WalkSpeed = Config.Combat.BaseWalkSpeed
		character:SetAttribute("CharId", nil)
		player:SetAttribute("CharId", nil)
		return
	end
	local maxHp = Stats.maxHealth(def.rarity, inst.level)
	local fraction = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
	humanoid.MaxHealth = maxHp
	if fullHeal then
		humanoid.Health = maxHp
	else
		humanoid.Health = math.max(1, maxHp * fraction)
	end
	humanoid.WalkSpeed = CharacterService.walkSpeed(player)
	character:SetAttribute("CharId", def.id)
	character:SetAttribute("Level", inst.level)
	player:SetAttribute("CharId", def.id)
	player:SetAttribute("CharUid", inst.uid)
	player:SetAttribute("Passive", Abilities.passiveFor(def))
	applyVisuals(character, inst, def, CharacterService.isAwakened(player))
end

function CharacterService.equip(player: Player, uid: string): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local inst = profile.chars[uid]
	if inst == nil then
		return false, "Character not found."
	end
	local s = PlayerState.session(player)
	if s.tradeId ~= nil then
		return false, "Finish your trade first."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and not WorldService.isSafe(root.Position) then
		return false, "You can only swap characters in the lobby."
	end
	profile.equippedUid = uid
	-- a fresh character starts with no cooldowns, ult or awakened state
	s.cooldowns = {}
	s.ult = 0
	s.awakenedUntil = 0
	s.powerBuff = nil
	s.hasteBuff = nil
	s.shield = 0
	player:SetAttribute("Ult", 0)
	player:SetAttribute("Awakened", false)
	CharacterService.apply(player, true)
	PlayerState.mark(player, "inventory")
	return true, nil
end

-- Adds xp to the equipped character and announces level ups.
function CharacterService.addXp(player: Player, amount: number)
	local inst, def = CharacterService.getEquipped(player)
	if inst == nil or def == nil or amount <= 0 then
		return
	end
	local gained = InventoryLogic.addXp(inst, amount)
	PlayerState.mark(player, "inventory")
	if gained > 0 then
		PlayerState.notify(player, Roster.displayName(def) .. " reached level " .. inst.level .. "!", "success")
		if inst.level >= Config.Inventory.AwakeningMinLevel and not inst.awakened and inst.aq == nil then
			PlayerState.notify(player, "You can now start the awakening quest in your inventory.", "info")
		end
		CharacterService.apply(player, false)
	end
end

function CharacterService.endAwakening(player: Player)
	local s = PlayerState.session(player)
	s.awakenedUntil = 0
	player:SetAttribute("Awakened", false)
	CharacterService.refreshSpeed(player)
	local character = player.Character
	local inst, def = CharacterService.getEquipped(player)
	if character and inst and def then
		applyVisuals(character, inst, def, false)
	end
end

function CharacterService.init()
	PlayerState.setXpHandler(CharacterService.addXp)

	local function onCharacter(player: Player, character: Model)
		-- wait for the humanoid and head, then configure
		character:WaitForChild("Humanoid", 10)
		character:WaitForChild("Head", 10)
		local s = PlayerState.session(player)
		s.cooldowns = {}
		s.ult = 0
		s.awakenedUntil = 0
		s.powerBuff = nil
		s.hasteBuff = nil
		s.shield = 0
		s.momentumUntil = 0
		s.damageLog = {}
		player:SetAttribute("Ult", 0)
		player:SetAttribute("Awakened", false)
		CharacterService.apply(player, true)
	end

	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(onCharacter, player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end
	Players.PlayerAdded:Connect(hook)
end

return CharacterService
