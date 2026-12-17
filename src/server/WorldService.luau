--!strict
-- Builds the lobby (safe zone, AFK pad, world portals) and the seven world arenas from code,
-- teleports players between them and spawns training dummies.
-- The generated geometry is intentionally plain: replace it with your own maps whenever you
-- like, as long as the numbers in shared/Worlds.luau still describe where things are.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Util = require(Shared:WaitForChild("Util"))
local Worlds = require(Shared:WaitForChild("Worlds"))

local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local Metropolis = require(script.Parent:WaitForChild("MetropolisBuilder"))

local WorldService = {}

export type EntryCheck = (Player, Worlds.WorldDef) -> (boolean, string?)

local entryCheck: EntryCheck? = nil
local spawnPoints: { [number]: { Vector3 } } = {}

WorldService.LobbySpawn = Vector3.new(0, 4, 0)
WorldService.ReturnCombatLockSeconds = 5

function WorldService.setEntryCheck(fn: EntryCheck)
	entryCheck = fn
end

function WorldService.isSafe(position: Vector3): boolean
	return Worlds.inLobby(position.X, position.Y, position.Z)
end

function WorldService.inAfkZone(position: Vector3): boolean
	return Worlds.inAfkZone(position.X, position.Y, position.Z)
end

function WorldService.worldIndexAt(position: Vector3): number?
	return Worlds.worldIndexAt(position.X, position.Z)
end

-- ---------------------------------------------------------------------------
-- Building blocks
-- ---------------------------------------------------------------------------
local function newPart(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = position
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function addLabel(part: BasePart, text: string, offsetY: number, size: UDim2?)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = size or UDim2.fromOffset(240, 60)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 140
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Parent = part
end

local function invisibleWall(parent: Instance, name: string, size: Vector3, position: Vector3)
	local w = newPart(parent, name, size, position, Color3.new(0, 0, 0))
	w.Transparency = 1
	w.CanQuery = false
end

local function boxWalls(parent: Instance, cx: number, cz: number, side: number, height: number)
	local half = side / 2
	local t = 4
	invisibleWall(parent, "WallN", Vector3.new(side + t * 2, height, t), Vector3.new(cx, height / 2, cz - half - t / 2))
	invisibleWall(parent, "WallS", Vector3.new(side + t * 2, height, t), Vector3.new(cx, height / 2, cz + half + t / 2))
	invisibleWall(parent, "WallW", Vector3.new(t, height, side), Vector3.new(cx - half - t / 2, height / 2, cz))
	invisibleWall(parent, "WallE", Vector3.new(t, height, side), Vector3.new(cx + half + t / 2, height / 2, cz))
end

local function colorOf(hex: number): Color3
	return Color3.fromRGB(Util.rgb(hex))
end

-- ---------------------------------------------------------------------------
-- Training dummies (testing only: they give no coins, ult or quest progress)
-- ---------------------------------------------------------------------------
local function buildDummy(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "Training Dummy"

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Position = position + Vector3.new(0, 3, 0)
	root.Color = Color3.fromRGB(230, 150, 60)
	root.Anchored = true
	root.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.6, 1.6, 1.6)
	head.Position = position + Vector3.new(0, 4.8, 0)
	head.Color = Color3.fromRGB(240, 200, 120)
	head.Anchored = true
	head.Parent = model

	local legs = Instance.new("Part")
	legs.Name = "Legs"
	legs.Size = Vector3.new(2, 2, 1)
	legs.Position = position + Vector3.new(0, 1, 0)
	legs.Color = Color3.fromRGB(120, 90, 60)
	legs.Anchored = true
	legs.Parent = model

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 400
	humanoid.Health = 400
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayName = "Training Dummy"
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model

	model.PrimaryPart = root
	CollectionService:AddTag(model, "Dummy")
	model.Parent = parent

	humanoid.Died:Connect(function()
		task.delay(1, function()
			model:Destroy()
		end)
		task.delay(6, function()
			if parent.Parent ~= nil then
				buildDummy(parent, position)
			end
		end)
	end)
end

-- ---------------------------------------------------------------------------
-- Map construction
-- ---------------------------------------------------------------------------
local function buildLobby(parent: Instance)
	local size = Worlds.Lobby.size
	local floor = newPart(parent, "LobbyFloor", Vector3.new(size, 4, size), Vector3.new(0, -2, 0), Color3.fromRGB(70, 74, 90))
	floor.Material = Enum.Material.Slate
	boxWalls(parent, 0, 0, size, 80)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.Position = Vector3.new(0, 0.5, 0)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = Color3.fromRGB(90, 110, 190)
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.4
	spawn.Parent = parent
	addLabel(spawn, Config.GameName .. " Lobby - Safe Zone", 6)

	-- AFK pad
	local afk = newPart(
		parent,
		"AfkZone",
		Vector3.new(Worlds.AfkZone.size, 0.6, Worlds.AfkZone.size),
		Vector3.new(Worlds.AfkZone.x, 0.3, Worlds.AfkZone.z),
		Color3.fromRGB(60, 220, 120)
	)
	afk.Material = Enum.Material.Neon
	afk.Transparency = 0.55
	afk.CanCollide = false
	addLabel(afk, "AFK ZONE - stand here to earn coins", 8, UDim2.fromOffset(360, 70))

	-- world portals around the edge of the lobby
	for _, world in ipairs(Worlds.List) do
		local angle = (world.index - 1) / #Worlds.List * math.pi * 2
		local radius = size / 2 - 30
		local pos = Vector3.new(math.cos(angle) * radius, 6, math.sin(angle) * radius)
		local portal = newPart(parent, "Portal_" .. world.id, Vector3.new(9, 12, 1.5), pos, colorOf(world.color))
		portal.Material = Enum.Material.Neon
		portal.CFrame = CFrame.lookAt(pos, Vector3.new(0, 6, 0))
		local req = Worlds.Ranks[world.rank]
		addLabel(portal, Worlds.displayName(world) .. "\nRank: " .. req.name, 9, UDim2.fromOffset(260, 80))

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Enter"
		prompt.ObjectText = Worlds.displayName(world)
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Parent = portal
		prompt.Triggered:Connect(function(player)
			local ok, err = WorldService.teleportToWorld(player, world.id)
			if not ok and err ~= nil then
				PlayerState.notify(player, err, "error")
			end
		end)
	end
end

local function buildWorld(parent: Instance, world: Worlds.WorldDef)
	local folder = Instance.new("Folder")
	folder.Name = "World_" .. world.id
	folder.Parent = parent

	local cx, cz = Worlds.center(world.index)
	local side = Worlds.WorldSize
	local base = colorOf(world.color)
	local floor = newPart(folder, "Floor", Vector3.new(side, 4, side), Vector3.new(cx, -2, cz), base)
	floor.Material = Enum.Material.Slate
	boxWalls(folder, cx, cz, side, 120)

	local rng = Random.new(world.index * 7919)
	local darker = base:Lerp(Color3.new(0, 0, 0), 0.35)
	local lighter = base:Lerp(Color3.new(1, 1, 1), 0.3)

	if world.id == "metropolis" then
		-- designed map (art/metropolis concept): plaza deck + spire, avenues, cover pieces, perimeter
		-- towers, gateways, skyline. Same footprint rules as the generic arena below.
		Metropolis.build(folder, cx, cz)
	else
		-- central raised platform
		newPart(folder, "CenterPlatform", Vector3.new(40, 3, 40), Vector3.new(cx, 1.5, cz), lighter)

		-- obstacles, kept between radius 25 and 80 so the spawn ring (radius 120) stays clear
		for i = 1, 22 do
			local angle = rng:NextNumber() * math.pi * 2
			local radius = 28 + rng:NextNumber() * 52
			local w = 4 + rng:NextNumber() * 10
			local h = 4 + rng:NextNumber() * 14
			local d = 4 + rng:NextNumber() * 10
			local pos = Vector3.new(cx + math.cos(angle) * radius, h / 2, cz + math.sin(angle) * radius)
			local block = newPart(folder, "Obstacle" .. i, Vector3.new(w, h, d), pos, if i % 2 == 0 then darker else lighter)
			block.CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0)
		end
	end

	-- spawn points on a ring
	local points: { Vector3 } = {}
	for i = 1, 8 do
		local angle = (i - 1) / 8 * math.pi * 2
		table.insert(points, Vector3.new(cx + math.cos(angle) * 115, 4, cz + math.sin(angle) * 115))
	end
	spawnPoints[world.index] = points

	-- exit portal
	local exitPos = Vector3.new(cx, 6, cz + side / 2 - 6)
	local exitPart = newPart(folder, "ExitPortal", Vector3.new(9, 12, 1.5), exitPos, Color3.fromRGB(255, 255, 255))
	exitPart.Material = Enum.Material.Neon
	exitPart.Transparency = 0.2
	addLabel(exitPart, "Return to Lobby", 9)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Return to Lobby"
	prompt.ObjectText = Worlds.displayName(world)
	prompt.HoldDuration = 1.5
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = exitPart
	prompt.Triggered:Connect(function(player)
		local ok, err = WorldService.returnToLobby(player)
		if not ok and err ~= nil then
			PlayerState.notify(player, err, "error")
		end
	end)

	-- training dummies in the first world only
	if world.index == 1 then
		local dummies = Instance.new("Folder")
		dummies.Name = "Dummies"
		dummies.Parent = folder
		for i = 1, 4 do
			buildDummy(dummies, Vector3.new(cx - 30 + i * 15, 0, cz + 40))
		end
	end
end

function WorldService.build()
	local existing = workspace:FindFirstChild("UniBrawlMap")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "UniBrawlMap"
	folder.Parent = workspace
	buildLobby(folder)
	for _, world in ipairs(Worlds.List) do
		buildWorld(folder, world)
	end
end

-- ---------------------------------------------------------------------------
-- Teleporting
-- ---------------------------------------------------------------------------
local function rootOf(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function protect(character: Model, seconds: number)
	local ff = Instance.new("ForceField")
	ff.Visible = true
	ff.Parent = character
	Debris:AddItem(ff, seconds)
end

function WorldService.teleportToWorld(player: Player, worldId: string): (boolean, string?)
	local world = Worlds.get(worldId)
	if world == nil then
		return false, "Unknown world."
	end
	local root = rootOf(player)
	if root == nil then
		return false, "You cannot travel right now."
	end
	if entryCheck ~= nil then
		local ok, err = entryCheck(player, world)
		if not ok then
			return false, err
		end
	end
	local points = spawnPoints[world.index]
	if points == nil or #points == 0 then
		return false, "That world is not available."
	end
	local point = points[math.random(1, #points)]
	local character = player.Character
	if character == nil then
		return false, "You cannot travel right now."
	end
	character:PivotTo(CFrame.new(point + Vector3.new(0, 3, 0)))
	protect(character, 3)
	return true, nil
end

function WorldService.returnToLobby(player: Player): (boolean, string?)
	local root = rootOf(player)
	if root == nil then
		return false, "You cannot travel right now."
	end
	if WorldService.isSafe(root.Position) then
		return false, "You are already in the lobby."
	end
	local s = PlayerState.session(player)
	if os.clock() - s.lastCombatAt < WorldService.ReturnCombatLockSeconds then
		return false, "You cannot leave while in combat."
	end
	local character = player.Character
	if character == nil then
		return false, "You cannot travel right now."
	end
	local offset = Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))
	character:PivotTo(CFrame.new(WorldService.LobbySpawn + offset))
	return true, nil
end

function WorldService.init()
	WorldService.build()
end

return WorldService
