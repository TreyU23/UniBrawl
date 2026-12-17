--!strict
-- Metropolis (World 1) lighting, for the LOCAL player only.
--
-- The lobby and all seven worlds share one place, so one global Lighting setup cannot suit them all.
-- Property changes and instances made by a LocalScript do not replicate, so this module swaps the
-- look while this player stands in Metropolis and puts every value back when they leave.
--
-- Look: art/metropolis/renders (hero.png / street.png = golden, hero_blue.png = blue). The Blender
-- sun (art/metropolis/mm_mood.py) is only 20 degrees high; behind 40-130 stud towers that would leave
-- the whole street in shadow. Here the sun is high and the warmth comes from tint and grading,
-- because reading the fight matters more than matching the render.
--
-- Not touched: Lighting.Technology / LightingStyle (Technology cannot be set by a LocalScript) and
-- the Fog* properties (Roblox ignores them while an Atmosphere exists).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Worlds = require(Shared:WaitForChild("Worlds"))

local MetropolisMood = {}

type Props = { [string]: any }
export type Preset = {
	lighting: Props, -- properties of the Lighting service
	atmosphere: Props,
	effects: { [string]: Props }, -- post effects: class name -> properties
}

-- >>> PICK THE MOOD HERE: "golden" (sunny late afternoon) or "blue" (dusk, lamps and neon stand out)
local ACTIVE_PRESET: "golden" | "blue" = "golden"

local PRESETS: { [string]: Preset } = {
	golden = {
		lighting = {
			-- Sun roughly 50 degrees up in the south-west (-X, +Z), the same side as in the render.
			-- A 100 stud tower then throws a shadow of about 80 studs, so the plaza stays sunlit.
			ClockTime = 13.6,
			GeographicLatitude = 54,
			Brightness = 2.6,
			-- cool, fairly bright fill: keeps fighters readable inside the tower shadows
			Ambient = Color3.fromRGB(96, 94, 106),
			OutdoorAmbient = Color3.fromRGB(144, 146, 160),
			ColorShift_Top = Color3.fromRGB(56, 36, 12),
			ColorShift_Bottom = Color3.fromRGB(0, 0, 0),
			EnvironmentDiffuseScale = 0.3,
			EnvironmentSpecularScale = 0.6, -- sky reflections on the glass towers
			ExposureCompensation = 0,
		},
		atmosphere = {
			Density = 0.24, -- light: opponents across the 320 stud arena must stay clear
			Offset = 0.15,
			Color = Color3.fromRGB(228, 210, 184),
			Decay = Color3.fromRGB(150, 132, 126),
			Glare = 0.2,
			Haze = 1,
		},
		effects = {
			BloomEffect = { Intensity = 0.3, Size = 20, Threshold = 1 },
			ColorCorrectionEffect = {
				Brightness = 0,
				Contrast = 0.08,
				Saturation = 0.1,
				TintColor = Color3.fromRGB(255, 244, 228),
			},
			SunRaysEffect = { Intensity = 0.04, Spread = 0.6 },
		},
	},
	blue = {
		lighting = {
			-- Sun just below the horizon (the render uses -5.5 degrees). Nothing direct reaches the
			-- streets, so the ambient fill below does the lighting: do not lower it for mood.
			ClockTime = 18.4,
			GeographicLatitude = 54,
			Brightness = 1,
			Ambient = Color3.fromRGB(104, 112, 146),
			OutdoorAmbient = Color3.fromRGB(150, 162, 206),
			ColorShift_Top = Color3.fromRGB(0, 0, 0),
			ColorShift_Bottom = Color3.fromRGB(0, 0, 0),
			EnvironmentDiffuseScale = 0.2,
			EnvironmentSpecularScale = 0.5,
			ExposureCompensation = 0.3,
		},
		atmosphere = {
			Density = 0.24,
			Offset = 0.1,
			Color = Color3.fromRGB(116, 130, 174),
			Decay = Color3.fromRGB(58, 66, 106),
			Glare = 0,
			Haze = 1,
		},
		effects = {
			-- stronger bloom: the Neon lamps, shop strips and spire orb carry this look
			BloomEffect = { Intensity = 0.6, Size = 26, Threshold = 0.9 },
			ColorCorrectionEffect = {
				Brightness = 0.02,
				Contrast = 0.05,
				Saturation = 0.05,
				TintColor = Color3.fromRGB(228, 236, 255),
			},
		},
	},
}

-- Values at which an instance WE created has (almost) no visible effect. Fades start from and end at
-- these, so creating and destroying the instances does not pop. Properties not listed do not fade.
local NEUTRAL: { [string]: Props } = {
	Atmosphere = { Density = 0, Glare = 0, Haze = 0 },
	BloomEffect = { Intensity = 0 },
	ColorCorrectionEffect = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.fromRGB(255, 255, 255) },
	SunRaysEffect = { Intensity = 0 },
}

MetropolisMood.Presets = PRESETS
MetropolisMood.ActivePreset = ACTIVE_PRESET :: string

local POLL_SECONDS = 0.5
local FADE_SECONDS = 0.8

-- One property we control. `home` is the value to put back, `from` is where the current fade began.
type Slot = {
	inst: any,
	prop: string,
	home: any,
	mood: any,
	from: any,
}

-- nil = everything is untouched. Otherwise this holds the original values, and it is dropped only
-- after they have all been written back. `setInside` never re-reads them while it exists, so coming
-- back in the middle of a fade-out cannot record half-faded values as the originals.
local slots: { Slot }? = nil
local created: { Instance } = {}
local inside = false
local fading = false
local fadeElapsed = 0

local function buildSlots(preset: Preset): { Slot }
	local list: { Slot } = {}

	-- existing object: the originals are whatever it holds right now
	local function borrow(inst: any, props: Props)
		for prop, value in pairs(props) do
			local current = inst[prop]
			table.insert(list, { inst = inst, prop = prop, home = current, mood = value, from = current })
		end
	end

	-- new object: starts neutral, is destroyed once we have left
	local function create(className: string, props: Props)
		local neutral = NEUTRAL[className]
		local inst: any = Instance.new(className)
		inst.Name = "MetropolisMood_" .. className
		for prop, value in pairs(props) do
			local start = neutral[prop]
			if start == nil then
				inst[prop] = value
			else
				inst[prop] = start
				table.insert(list, { inst = inst, prop = prop, home = start, mood = value, from = start })
			end
		end
		inst.Parent = Lighting
		table.insert(created, inst)
	end

	borrow(Lighting, preset.lighting)
	-- Only one Atmosphere is used at a time, so adding a second would be a gamble: if the place already
	-- has one, retune it and restore it like the Lighting properties. Post effects do stack, so
	-- existing ones are left alone and ours are added next to them.
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere ~= nil then
		borrow(atmosphere, preset.atmosphere)
	else
		create("Atmosphere", preset.atmosphere)
	end
	for className, props in pairs(preset.effects) do
		create(className, props)
	end
	return list
end

local function setInside(value: boolean)
	if value == inside then
		return
	end
	inside = value
	local list = slots
	if list == nil then
		list = buildSlots(PRESETS[ACTIVE_PRESET])
		slots = list
	end
	-- fade from whatever is on screen now, which also covers turning round mid-fade
	for _, slot in ipairs(list :: { Slot }) do
		slot.from = slot.inst[slot.prop]
	end
	fading = true
	fadeElapsed = 0
end

-- The fade is stepped here instead of with TweenService: with a single writer there is no leftover
-- tween that could still write a value after the originals have been restored.
local function stepFade(dt: number)
	local list = slots
	if not fading or list == nil then
		return
	end
	fadeElapsed += dt
	local t = math.clamp(fadeElapsed / FADE_SECONDS, 0, 1)
	local done = t >= 1
	local alpha = t * t * (3 - 2 * t)
	for _, slot in ipairs(list) do
		local goal = if inside then slot.mood else slot.home
		local from = slot.from
		if done then
			slot.inst[slot.prop] = goal -- the stored value itself, not a blend: the restore is exact
		elseif type(from) == "number" and type(goal) == "number" then
			slot.inst[slot.prop] = from + (goal - from) * alpha
		elseif typeof(from) == "Color3" and typeof(goal) == "Color3" then
			slot.inst[slot.prop] = from:Lerp(goal, alpha)
		end
	end
	if done then
		fading = false
		if not inside then
			for _, inst in ipairs(created) do
				inst:Destroy()
			end
			table.clear(created)
			slots = nil
		end
	end
end

-- true / false, or nil while there is no character to locate (dead, respawning, still loading).
local function locate(): boolean?
	local localPlayer = Players.LocalPlayer
	local character = localPlayer and localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	local p = root.Position
	return Worlds.worldIndexAt(p.X, p.Z) == Worlds.ById.metropolis.index
end

local started = false

function MetropolisMood.init()
	if started then
		return
	end
	started = true

	-- Polling the position (like the HUD's zone label) needs no hooks for teleports, respawns or
	-- portals: whatever moved the player, the next poll sees where they are.
	local accumulator = POLL_SECONDS -- check on the first frame
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= POLL_SECONDS then
			accumulator = 0
			local now = locate()
			if now ~= nil then -- unknown: keep the current look instead of flickering on death
				setInside(now)
			end
		end
		stepFade(dt)
	end)
end

return MetropolisMood
