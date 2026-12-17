--!strict
-- Builds the Metropolis (World 1) concept from Parts at runtime: art-deco perimeter, four gateways,
-- plaza + spire, avenues with road markings, four themed quarters with cover, training yard, spawn
-- pads and a distant skyline. Mirrors art/metropolis/build_metropolis.py (the Blender concept).
--
-- Everything is generated from code and works with no uploads. The Blender scene has real textures;
-- once their ids are pasted into shared/MetropolisAssets.luau (art/metropolis/UPLOAD_TEXTURES.md) this
-- module puts them on the ground, building fronts, containers, crates, awnings, medallion, spawn pads
-- and training pad. A texture that is not uploaded (Assets.get returns nil) keeps the Part-built look.
-- WorldService keeps owning the floor, invisible walls, spawn points, exit portal and training
-- dummies - this module only dresses them.
--
-- Part budget: about 4,500-5,500 anchored Parts per Metropolis (small detail is CanCollide=false and
-- does not cast shadows). The real count is stored on the Metropolis folder as attribute "PartCount".
--
-- Layer rule used throughout: two faces that overlap in the same plane flicker, so stacked pieces get
-- different heights (ground) or different "proud" depths (facades).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("MetropolisLayout"))
local Util = require(Shared:WaitForChild("Util"))
local Assets = require(Shared:WaitForChild("MetropolisAssets"))

local Metropolis = {}

type Ctx = { ox: number, oz: number }

local partCount = 0

-- ---------------------------------------------------------------------------------------------
-- palette (matches the Blender materials)
-- ---------------------------------------------------------------------------------------------
local function rgb(hex: number): Color3
	return Color3.fromRGB(Util.rgb(hex))
end

local COL = {
	asphalt = rgb(0x3A3D44),
	sidewalk = rgb(0xA19C92),
	concrete = rgb(0x8A8D90),
	cream = rgb(0xEAE0C6),
	stone = rgb(0xD2BC92),
	glassBlue = rgb(0x30475E),
	brick = rgb(0x9C4F3A),
	window = rgb(0x1E2C40),
	shop = rgb(0x10202C),
	gold = rgb(0xD9A441),
	teal = rgb(0x2A7F8F),
	navy = rgb(0x1B2B3E),
	cyan = rgb(0x35D0FF),
	amber = rgb(0xFFB060),
	white = rgb(0xEDEDE6),
	yellow = rgb(0xE8B912),
	dark = rgb(0x23272E),
	black = rgb(0x151515),
	steel = rgb(0x8E959C),
	rust = rgb(0x6A3B22),
	leaf = rgb(0x3F7D2C),
	bark = rgb(0x5A4030),
	wood = rgb(0xA8794A),
	red = rgb(0xB3342B),
	orange = rgb(0xFF6A1A),
}

-- ---------------------------------------------------------------------------------------------
-- Part helpers
-- ---------------------------------------------------------------------------------------------
local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = collide == true
	p.CastShadow = collide == true
	p.Parent = parent
	partCount += 1
	return p
end

-- Texture on one face of a part, if that texture has been uploaded. Returns whether it was applied.
local function applyTexture(p: BasePart, name: string, face: Enum.NormalId): boolean
	local info = Assets.get(name)
	if info == nil then
		return false
	end
	local tex = Instance.new("Texture")
	tex.Texture = info.id
	tex.Face = face
	tex.StudsPerTileU = info.u
	tex.StudsPerTileV = info.v
	tex.Parent = p
	return true
end

local function applySides(p: BasePart, name: string)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		applyTexture(p, name, face)
	end
end

-- box centred at (lx, ly, lz) in the frame `base`
local function lbox(parent: Instance, name: string, base: CFrame, lx: number, ly: number, lz: number, sx: number, sy: number, sz: number, color: Color3, material: Enum.Material, collide: boolean?): Part
	return part(parent, name, Vector3.new(sx, sy, sz), base * CFrame.new(lx, ly, lz), color, material, collide)
end

-- cylinder whose axis points along local "x", "y" or "z"
local function lcyl(parent: Instance, name: string, base: CFrame, lx: number, ly: number, lz: number, axis: string, length: number, diameter: number, color: Color3, material: Enum.Material, collide: boolean?): Part
	local rot = CFrame.new(0, 0, 0)
	if axis == "y" then
		rot = CFrame.Angles(0, 0, math.pi / 2)
	elseif axis == "z" then
		rot = CFrame.Angles(0, math.pi / 2, 0)
	end
	local p = part(parent, name, Vector3.new(length, diameter, diameter), base * CFrame.new(lx, ly, lz) * rot, color, material, collide)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function lball(parent: Instance, name: string, base: CFrame, lx: number, ly: number, lz: number, diameter: number, color: Color3, material: Enum.Material, collide: boolean?): Part
	local p = part(parent, name, Vector3.new(diameter, diameter, diameter), base * CFrame.new(lx, ly, lz), color, material, collide)
	p.Shape = Enum.PartType.Ball
	return p
end

local function addLight(parent: Instance, color: Color3, brightness: number, range: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = parent
end

local function signText(p: Part, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.5
	label.Parent = gui
	gui.Parent = p
end

local function sub(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- ground-level frame at world-relative (x, z), rotated by yaw degrees, lifted by y
local function frame(ctx: Ctx, x: number, z: number, yaw: number, y: number?): CFrame
	return CFrame.new(ctx.ox + x, y or 0, ctx.oz + z) * CFrame.Angles(0, math.rad(yaw), 0)
end

-- axis-aligned slab from world-relative corners
local function slab(ctx: Ctx, parent: Instance, name: string, x0: number, x1: number, z0: number, z1: number, y0: number, y1: number, color: Color3, material: Enum.Material, collide: boolean?): Part
	return part(parent, name, Vector3.new(math.abs(x1 - x0), y1 - y0, math.abs(z1 - z0)), CFrame.new(ctx.ox + (x0 + x1) / 2, (y0 + y1) / 2, ctx.oz + (z0 + z1) / 2), color, material, collide)
end

-- ---------------------------------------------------------------------------------------------
-- ground, lots, curbs, markings
-- ---------------------------------------------------------------------------------------------
local function buildGround(ctx: Ctx, root: Instance)
	local g = sub(root, "Ground")
	local E = Layout.Edge
	local pad = Layout.TrainingPad
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local lot = slab(ctx, g, "Lot", math.min(sx * 16, sx * E), math.max(sx * 16, sx * E), math.min(sz * 16, sz * E), math.max(sz * 16, sz * E), 0, 0.06, COL.sidewalk, Enum.Material.Concrete, true)
			applyTexture(lot, "sidewalk", Enum.NormalId.Top)
			-- Curbs along the avenue edges. They start 0.03 inside the road so their inner face is not
			-- in the same plane as the lot's edge. The two curbs that cross the training pad (z 32..48)
			-- are cut there, otherwise a 0.35 high cream strip would run across the yard.
			local cx0, cx1 = math.min(sx * 15.97, sx * 16.9), math.max(sx * 15.97, sx * 16.9)
			local function curbAlongZ(za: number, zb: number)
				slab(ctx, g, "Curb", cx0, cx1, math.min(za, zb), math.max(za, zb), 0, 0.35, COL.cream, Enum.Material.Concrete, true)
			end
			if sz > 0 then
				curbAlongZ(sz * 16, pad.z0)
				curbAlongZ(pad.z1, sz * E)
			else
				curbAlongZ(sz * 16, sz * E)
			end
			slab(ctx, g, "Curb", math.min(sx * 16, sx * E), math.max(sx * 16, sx * E), math.min(sz * 15.97, sz * 16.9), math.max(sz * 15.97, sz * 16.9), 0, 0.35, COL.cream, Enum.Material.Concrete, true)
		end
	end
	-- the four quarters. Layer heights (top surfaces): lots 0.06 < quarters 0.10 < paths 0.14 = training
	-- pad 0.14 < paint / spawn rings / target rings 0.15..0.18. Keep every step below 0.2 so nothing
	-- needs a jump and nothing is buried by the layer below it.
	applyTexture(slab(ctx, g, "ParkLawn", 26, 134, -134, -26, 0.06, 0.1, rgb(0x4E8A2E), Enum.Material.Grass, true), "grass", Enum.NormalId.Top)
	applyTexture(slab(ctx, g, "ConstructionPad", -134, -26, -134, -26, 0.06, 0.1, COL.concrete, Enum.Material.Concrete, true), "concrete", Enum.NormalId.Top)
	applyTexture(slab(ctx, g, "MarketPaving", 26, 134, 26, 134, 0.06, 0.1, rgb(0xC9B28F), Enum.Material.Cobblestone, true), "sidewalk", Enum.NormalId.Top)
	applyTexture(slab(ctx, g, "CarPark", -134, -26, 26, 134, 0.06, 0.1, rgb(0x33353B), Enum.Material.Asphalt, true), "asphalt", Enum.NormalId.Top)
	-- park diagonal path (top 0.14) + fountain paving (0.10..0.15, so the two never share a top face)
	part(g, "ParkPath", Vector3.new(170, 0.04, 5), frame(ctx, 76, -76, 45, 0.12), rgb(0xB0A99C), Enum.Material.Concrete, false)
	lcyl(g, "FountainPaving", frame(ctx, 50, -50, 0), 0, 0.125, 0, "y", 0.05, 26, rgb(0xB9CBD6), Enum.Material.Marble, false)
end

local function buildMarkings(ctx: Ctx, root: Instance)
	local m = sub(root, "Roads")
	local E = Layout.Edge
	-- paint on the asphalt avenues (lift 0.01) or on a quarter overlay (lift 0.10)
	local function strip(x0: number, x1: number, z0: number, z1: number, color: Color3, lift: number?)
		local y0 = lift or 0.01
		slab(ctx, m, "Paint", math.min(x0, x1), math.max(x0, x1), math.min(z0, z1), math.max(z0, z1), y0, y0 + 0.05, color, Enum.Material.SmoothPlastic, false)
	end
	for _, s in ipairs({ -1, 1 }) do
		local a, b = s * 36, s * (E - 3)
		strip(-0.55, -0.25, a, b, COL.yellow)
		strip(0.25, 0.55, a, b, COL.yellow)
		strip(a, b, -0.55, -0.25, COL.yellow)
		strip(a, b, 0.25, 0.55, COL.yellow)
		for _, edge in ipairs({ -14.4, 14.4 }) do
			strip(edge - 0.15, edge + 0.15, a, b, COL.white)
			strip(a, b, edge - 0.15, edge + 0.15, COL.white)
		end
		local k = 38
		while k < E - 8 do
			for _, lane in ipairs({ -7.5, 7.5 }) do
				strip(lane - 0.15, lane + 0.15, s * k, s * (k + 4), COL.white)
				strip(s * k, s * (k + 4), lane - 0.15, lane + 0.15, COL.white)
			end
			k += 8
		end
		-- zebra crossings beside the plaza ramps (the 12 wide ramp covers |offset| < 6, so stripes there
		-- would be buried under it and are skipped)
		for i = -5, 5 do
			local cx = i * 2.7
			if math.abs(cx) > 6.8 then
				strip(cx - 0.7, cx + 0.7, s * 24.5, s * 29.5, COL.white)
				strip(s * 24.5, s * 29.5, cx - 0.7, cx + 0.7, COL.white)
			end
		end
	end
	-- car-park bays in the SW quarter
	for i = 0, 16 do
		local x = -132 + i * 6
		strip(x - 0.15, x + 0.15, 96, 132, COL.white, 0.1)
	end
	strip(-132, -30, 95.85, 96.15, COL.white, 0.1)

	-- spawn pads: glowing ring + faint inner disc (8 points on the radius-115 ring, like WorldService).
	-- Three of them sit on quarter overlays (top 0.10), so the rings start at 0.15.
	for i, p in ipairs(Layout.spawnPoints()) do
		local base = frame(ctx, p[1], p[2], 0)
		if Assets.get("spawn_ring") ~= nil then
			-- the image has a transparent background, so the square it sits on is invisible
			local sq = lbox(m, "SpawnArt" .. i, base, 0, 0.17, 0, 10, 0.03, 10, COL.navy, Enum.Material.SmoothPlastic, false)
			sq.Transparency = 1
			applyTexture(sq, "spawn_ring", Enum.NormalId.Top)
		else
			lcyl(m, "SpawnRing" .. i, base, 0, 0.16, 0, "y", 0.04, 10, COL.cyan, Enum.Material.Neon, false).Transparency = 0.25
			lcyl(m, "SpawnInner" .. i, base, 0, 0.175, 0, "y", 0.03, 8.2, COL.navy, Enum.Material.SmoothPlastic, false).Transparency = 0.35
			lcyl(m, "SpawnCore" .. i, base, 0, 0.19, 0, "y", 0.03, 1.8, COL.cyan, Enum.Material.Neon, false)
		end
	end

	-- training yard: rubber pad under the four dummies (x -15..30, z 40) + target rings + sign gantry
	local pad = Layout.TrainingPad
	local padCx, padCz = (pad.x0 + pad.x1) / 2, (pad.z0 + pad.z1) / 2
	local padPart = part(m, "TrainingPad", Vector3.new(pad.x1 - pad.x0, 0.14, pad.z1 - pad.z0), CFrame.new(ctx.ox + padCx, 0.07, ctx.oz + padCz), rgb(0x7A2F2B), Enum.Material.SmoothPlastic, true)
	applyTexture(padPart, "training_pad", Enum.NormalId.Top)
	for i, dp in ipairs(Layout.dummyPoints()) do
		local base = frame(ctx, dp[1], dp[2], 0)
		lcyl(m, "TargetRingA" .. i, base, 0, 0.15, 0, "y", 0.02, 12, COL.white, Enum.Material.SmoothPlastic, false)
		lcyl(m, "TargetRingB" .. i, base, 0, 0.16, 0, "y", 0.02, 9.4, rgb(0x7A2F2B), Enum.Material.SmoothPlastic, false)
		lcyl(m, "TargetRingC" .. i, base, 0, 0.17, 0, "y", 0.02, 5.6, COL.white, Enum.Material.SmoothPlastic, false)
		lcyl(m, "TargetRingD" .. i, base, 0, 0.18, 0, "y", 0.02, 3.0, COL.red, Enum.Material.SmoothPlastic, false)
	end
	local gz = pad.z1 + 1.5
	-- sign gantry kept high so it clears avatars and sight-lines down the avenue
	for _, gx in ipairs({ pad.x0, pad.x1 }) do
		slab(ctx, m, "GantryPost", gx - 0.4, gx + 0.4, gz - 0.4, gz + 0.4, 0, 13, COL.dark, Enum.Material.Metal, true)
	end
	slab(ctx, m, "GantryBeam", pad.x0, pad.x1, gz - 0.4, gz + 0.4, 12.3, 13.1, COL.dark, Enum.Material.Metal, false)
	local panel = slab(ctx, m, "GantrySign", padCx - 11, padCx + 11, gz - 0.2, gz + 0.2, 8.6, 12.6, rgb(0x14181F), Enum.Material.SmoothPlastic, false)
	-- both faces: the spawn ring south of the yard (+z) sees the back, the plaza side the front
	signText(panel, Enum.NormalId.Front, "TRAINING YARD", COL.cyan)
	signText(panel, Enum.NormalId.Back, "TRAINING YARD", COL.cyan)
end

-- ---------------------------------------------------------------------------------------------
-- plaza deck, ramps, parapets, medallion, Aegis Spire
-- ---------------------------------------------------------------------------------------------
local function buildPlaza(ctx: Ctx, root: Instance)
	local pz = sub(root, "Plaza")
	local deck = Layout.PlazaHalf
	local H = Layout.PlazaHeight
	part(pz, "PlazaDeck", Vector3.new(deck * 2, H, deck * 2), CFrame.new(ctx.ox, H / 2, ctx.oz), rgb(0xB9CBD6), Enum.Material.Marble, true)

	-- four ramps, 12 wide, 14 long (slope ~12 degrees): high edge on the deck, toe on the street
	local run = 14
	local ang = math.atan2(H, run)
	local len = math.sqrt(run * run + H * H)
	for k = 0, 3 do
		local base = CFrame.new(ctx.ox, 0, ctx.oz) * CFrame.Angles(0, k * math.pi / 2, 0)
		-- plank thickness 0.6, top surface runs from (20, 3) to (34, 0)
		local cx = deck + run / 2 - 0.3 * math.sin(ang)
		local cy = H / 2 - 0.3 * math.cos(ang)
		part(pz, "Ramp" .. k, Vector3.new(len, 0.6, 12), base * CFrame.new(cx, cy, 0) * CFrame.Angles(0, 0, -ang), rgb(0xB9CBD6), Enum.Material.Marble, true)
		-- gold ramp-foot trim
		lbox(pz, "RampTrim" .. k, base, deck + run + 0.2, 0.1, 0, 0.5, 0.2, 12.4, COL.gold, Enum.Material.Metal, false)
	end

	-- parapets + gold caps on the deck edges (gaps at the ramps)
	for _, sgn in ipairs({ -1, 1 }) do
		for _, edge in ipairs({ -1, 1 }) do
			slab(ctx, pz, "Parapet", sgn * 13 - 7, sgn * 13 + 7, edge * 19.5 - 0.5, edge * 19.5 + 0.5, H, H + 1.2, COL.cream, Enum.Material.Concrete, true)
			slab(ctx, pz, "ParapetCap", sgn * 13 - 7.15, sgn * 13 + 7.15, edge * 19.5 - 0.65, edge * 19.5 + 0.65, H + 1.2, H + 1.4, COL.gold, Enum.Material.Metal, false)
			slab(ctx, pz, "Parapet", edge * 19.5 - 0.5, edge * 19.5 + 0.5, sgn * 13 - 7, sgn * 13 + 7, H, H + 1.2, COL.cream, Enum.Material.Concrete, true)
			slab(ctx, pz, "ParapetCap", edge * 19.5 - 0.65, edge * 19.5 + 0.65, sgn * 13 - 7.15, sgn * 13 + 7.15, H + 1.2, H + 1.4, COL.gold, Enum.Material.Metal, false)
		end
	end

	-- medallion inlay: concentric rings (each one 0.03 higher than the one below) plus a sunburst of
	-- gold rays on the navy band. With an uploaded image it is a single transparent square instead.
	local mb = frame(ctx, 0, 0, 0, H)
	if Assets.get("medallion") ~= nil then
		local art = lbox(pz, "MedallionArt", mb, 0, 0.05, 0, 34, 0.06, 34, COL.navy, Enum.Material.SmoothPlastic, false)
		art.Transparency = 1
		applyTexture(art, "medallion", Enum.NormalId.Top)
	else
		lcyl(pz, "MedallionGold", mb, 0, 0.03, 0, "y", 0.06, 34, COL.gold, Enum.Material.Metal, false)
		lcyl(pz, "MedallionTeal", mb, 0, 0.06, 0, "y", 0.06, 30.4, COL.teal, Enum.Material.SmoothPlastic, false)
		lcyl(pz, "MedallionNavy", mb, 0, 0.09, 0, "y", 0.06, 24.6, COL.navy, Enum.Material.SmoothPlastic, false)
		-- 24 rays across the navy band (radius 8.9..12.2), 0.04 thick, starting at the navy top (0.12)
		for k = 0, 23 do
			local rb = mb * CFrame.Angles(0, k * math.pi / 12, 0)
			lbox(pz, "MedallionRay", rb, 10.55, 0.14, 0, 3.3, 0.04, 0.7, COL.gold, Enum.Material.Metal, false)
		end
		lcyl(pz, "MedallionGold2", mb, 0, 0.12, 0, "y", 0.06, 17.6, COL.gold, Enum.Material.Metal, false)
		lcyl(pz, "MedallionNavy2", mb, 0, 0.15, 0, "y", 0.06, 16.0, COL.navy, Enum.Material.SmoothPlastic, false)
		lcyl(pz, "MedallionGlow", mb, 0, 0.18, 0, "y", 0.06, 11.0, COL.cyan, Enum.Material.Neon, false).Transparency = 0.45
		lcyl(pz, "MedallionCore", mb, 0, 0.21, 0, "y", 0.06, 3.0, COL.gold, Enum.Material.Metal, false)
	end

	-- Aegis Spire: 7x7 footprint, stepped base, tapering shaft, gold fins/rings, glowing orb
	local sb = frame(ctx, 0, 0, 0, H)
	lbox(pz, "SpireStep1", sb, 0, 0.4, 0, 7, 0.8, 7, COL.cream, Enum.Material.Concrete, true)
	lbox(pz, "SpireStep2", sb, 0, 1.2, 0, 5.8, 0.8, 5.8, COL.cream, Enum.Material.Concrete, true)
	lbox(pz, "SpireBand", sb, 0, 1.7, 0, 6.2, 0.22, 6.2, COL.gold, Enum.Material.Metal, false)
	local widths = { 3.4, 2.8, 2.3, 1.8, 1.4, 1.0 }
	local yy = 1.8
	for i, w in ipairs(widths) do
		local segH = 7
		lbox(pz, "SpireShaft" .. i, sb, 0, yy + segH / 2, 0, w, segH, w, COL.cream, Enum.Material.Marble, i <= 3)
		yy += segH
	end
	for k = 0, 3 do
		local fb = sb * CFrame.Angles(0, k * math.pi / 2, 0)
		lbox(pz, "SpireFin" .. k, fb, 2.0, 13, 0, 1.8, 22, 0.35, COL.gold, Enum.Material.Metal, false)
	end
	for i, d in ipairs({ { 6, 6.4 }, { 16, 5.0 }, { 26, 3.8 }, { 36, 3.0 } }) do
		lcyl(pz, "SpireRing" .. i, sb, 0, d[1], 0, "y", 0.3, d[2], COL.gold, Enum.Material.Metal, false)
	end
	lbox(pz, "SpireCrown", sb, 0, 43, 0, 1.4, 2.6, 1.4, COL.gold, Enum.Material.Metal, false)
	local orb = lball(pz, "SpireOrb", sb, 0, 47, 0, 5.2, COL.cyan, Enum.Material.Neon, false)
	addLight(orb, COL.cyan, 4, 70)
	-- tilted gold ring around the orb: 16 short beams on a circle of radius 4.4, tilted about the orb
	local ringBase = sb * CFrame.new(0, 47, 0) * CFrame.Angles(0.35, 0, 0)
	for k = 0, 15 do
		local a = k * math.pi / 8
		-- local x of the beam must follow the tangent (-sin a, cos a) in the ring plane
		local seg = ringBase * CFrame.new(math.cos(a) * 4.4, 0, math.sin(a) * 4.4) * CFrame.Angles(0, -a - math.pi / 2, 0)
		part(pz, "SpireOrbRing", Vector3.new(1.9, 0.3, 0.35), seg, COL.gold, Enum.Material.Metal, false)
	end
end

-- ---------------------------------------------------------------------------------------------
-- cover + decor builders
-- ---------------------------------------------------------------------------------------------
local M = Enum.Material
local PAINT: { [string]: Color3 } = {
	taxi = rgb(0xF2B705),
	sedan_blue = rgb(0x2F5DA8),
	sedan_red = rgb(0xB3342B),
	sedan_gray = rgb(0x7F8890),
	overturned = rgb(0xB3342B),
}
local GLASS = rgb(0x0B1822)

-- Sloped fabric awning centred at (lx, ly, lz) in `base`. The tilt is applied AFTER the offset, so it
-- turns about the awning's own centre (tilt < 0 drops the -z edge). Striped from Parts, or one slab with
-- the uploaded image on its top when that texture exists.
local function awning(f: Instance, base: CFrame, lx: number, ly: number, lz: number, tilt: number, w: number, d: number, color: Color3, texName: string)
	if Assets.get(texName) ~= nil then
		local slabPart = part(f, "Awning", Vector3.new(w, 0.2, d), base * CFrame.new(lx, ly, lz) * CFrame.Angles(tilt, 0, 0), color, M.Fabric, false)
		applyTexture(slabPart, texName, Enum.NormalId.Top)
		return
	end
	local n = 6
	local sw = w / n
	for i = 1, n do
		local c = if i % 2 == 1 then color else COL.white
		part(f, "AwningStripe", Vector3.new(sw, 0.2, d), base * CFrame.new(lx - w / 2 + sw * (i - 0.5), ly, lz) * CFrame.Angles(tilt, 0, 0), c, M.Fabric, false)
	end
end

local function wheels(f: Instance, base: CFrame, xs: { number }, z: number, dia: number, width: number, y: number)
	for _, x in ipairs(xs) do
		for _, sz in ipairs({ -1, 1 }) do
			lcyl(f, "Wheel", base, x, y, sz * z, "z", width, dia, COL.black, M.SmoothPlastic, false)
			lcyl(f, "Hub", base, x, y, sz * (z + 0.03), "z", width + 0.04, dia * 0.5, COL.steel, M.Metal, false)
		end
	end
end

local function buildCar(f: Instance, base: CFrame, paint: Color3, taxi: boolean)
	lbox(f, "Body", base, 0, 1.75, 0, 12, 2.1, 6, paint, M.SmoothPlastic, true)
	lbox(f, "Hood", base, 3.6, 2.55, 0, 4.8, 0.7, 5.8, paint, M.SmoothPlastic, true)
	lbox(f, "Trunk", base, -4.1, 2.55, 0, 3.4, 0.7, 5.8, paint, M.SmoothPlastic, true)
	lbox(f, "BumperF", base, 5.85, 1.0, 0, 0.55, 0.8, 5.9, COL.dark, M.Metal, false)
	lbox(f, "BumperR", base, -5.85, 1.0, 0, 0.55, 0.8, 5.9, COL.dark, M.Metal, false)
	local cab = lbox(f, "Cabin", base, -0.5, 3.75, 0, 5.5, 1.5, 5.3, GLASS, M.Glass, true)
	cab.Transparency = 0.25
	lbox(f, "Roof", base, -0.5, 4.62, 0, 6.0, 0.34, 5.4, paint, M.SmoothPlastic, true)
	wheels(f, base, { -3.7, 3.7 }, 2.85, 2.2, 0.9, 1.1)
	for _, sz in ipairs({ -1, 1 }) do
		lbox(f, "Headlight", base, 6.02, 2.2, sz * 1.9, 0.14, 0.55, 1.2, rgb(0xFFF2D0), M.Neon, false)
		lbox(f, "Taillight", base, -6.02, 2.2, sz * 1.9, 0.14, 0.5, 1.2, rgb(0xFF2A1A), M.Neon, false)
	end
	if taxi then
		lbox(f, "TaxiSign", base, -0.5, 5.0, 0, 1.9, 0.5, 0.9, rgb(0xFFF2D0), M.Neon, false)
		lbox(f, "TaxiStripe", base, 0, 1.8, 0, 12.02, 0.2, 6.02, COL.dark, M.SmoothPlastic, false)
	end
end

local function buildBus(f: Instance, base: CFrame)
	lbox(f, "Body", base, 0, 4.3, 0, 30, 6.6, 8, rgb(0x1E8A8F), M.SmoothPlastic, true)
	local g = lbox(f, "Windows", base, 0, 5.75, 0, 28.8, 2.3, 8.06, GLASS, M.Glass, false)
	g.Transparency = 0.2
	lbox(f, "GoldLine", base, 0, 2.6, 0, 30.1, 0.5, 8.08, COL.gold, M.Metal, false)
	lbox(f, "RoofUnit", base, 0, 7.75, 0, 29.6, 0.3, 7.4, COL.dark, M.Metal, false)
	lbox(f, "Destination", base, 15.03, 7.4, 0, 0.12, 0.8, 3.6, rgb(0xFFD9A0), M.Neon, false)
	wheels(f, base, { -10, 8.5, 11.5 }, 3.7, 2.6, 1.0, 1.3)
	for _, sz in ipairs({ -1, 1 }) do
		lbox(f, "Headlight", base, 15.02, 1.9, sz * 2.9, 0.14, 0.6, 1.1, rgb(0xFFF2D0), M.Neon, false)
	end
end

local function buildVan(f: Instance, base: CFrame, paint: Color3)
	lbox(f, "Cargo", base, -1, 3.9, 0, 10.1, 5.2, 6.5, paint, M.SmoothPlastic, true)
	lbox(f, "Cab", base, 4.8, 2.7, 0, 4.5, 2.9, 6.4, paint, M.SmoothPlastic, true)
	local g = lbox(f, "CabGlass", base, 5.1, 4.2, 0, 2.8, 1.5, 5.8, GLASS, M.Glass, false)
	g.Transparency = 0.2
	lbox(f, "LiveryPanel", base, -1, 4.4, 3.27, 7.0, 1.6, 0.05, rgb(0x1F8A8C), M.SmoothPlastic, false)
	wheels(f, base, { -4.2, 4.2 }, 3.0, 2.3, 0.9, 1.15)
	for _, sz in ipairs({ -1, 1 }) do
		lbox(f, "Headlight", base, 7.02, 2.1, sz * 1.9, 0.14, 0.55, 1.2, rgb(0xFFF2D0), M.Neon, false)
	end
end

local function buildFoodTruck(f: Instance, base: CFrame)
	lbox(f, "Body", base, -1.2, 4.1, 0, 9.8, 5.6, 6.5, COL.gold, M.SmoothPlastic, true)
	lbox(f, "Cab", base, 4.6, 2.7, 0, 4.2, 2.8, 6.4, COL.red, M.SmoothPlastic, true)
	lbox(f, "ServingWindow", base, -1.2, 4.4, -3.27, 5.6, 2.0, 0.12, rgb(0xFFD9A0), M.Neon, false)
	lbox(f, "Counter", base, -1.2, 3.45, -4.1, 6.0, 0.2, 1.5, COL.wood, M.Wood, false)
	-- inner edge ends on the body wall (z -3.25), outer edge drops toward the street
	awning(f, base, -1.2, 6.2, -4.1, -0.28, 7.2, 1.9, COL.red, "awning_red")
	wheels(f, base, { -4.2, 4.2 }, 3.0, 2.3, 0.9, 1.15)
end

local function buildContainer(f: Instance, base: CFrame, color: Color3, texName: string)
	local box = lbox(f, "Box", base, 0, 4.25, 0, 20, 8.5, 8, color, M.Metal, true)
	lbox(f, "DoorEnd", base, 10.02, 4.25, 0, 0.08, 8.1, 7.6, COL.steel, M.Metal, false)
	lbox(f, "RailTop", base, 0, 8.3, 0, 20.1, 0.4, 8.1, COL.dark, M.Metal, false)
	lbox(f, "RailBottom", base, 0, 0.2, 0, 20.1, 0.4, 8.1, COL.dark, M.Metal, false)
	if Assets.get(texName) ~= nil then
		-- the painted corrugation is in the image; skip the built ribs
		applySides(box, texName)
		return
	end
	for i = -4, 4 do
		lbox(f, "Rib", base, i * 2.2, 4.25, 0, 0.18, 8.0, 8.08, color:Lerp(Color3.new(0, 0, 0), 0.22), M.Metal, false)
	end
end

local function buildCrate(f: Instance, base: CFrame)
	local crate = lbox(f, "Crate", base, 0, 3, 0, 6, 6, 6, COL.wood, M.Wood, true)
	if Assets.get("wood_crate") ~= nil then
		applySides(crate, "wood_crate")
		applyTexture(crate, "wood_crate", Enum.NormalId.Top)
		return
	end
	local dark = rgb(0x6B4A30)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			lbox(f, "Post", base, sx * 2.8, 3, sz * 2.8, 0.5, 6.06, 0.5, dark, M.Wood, false)
		end
	end
	-- top at 6.03 like the posts (not 6.0), so it does not share a top face with the crate
	lbox(f, "BandTop", base, 0, 5.78, 0, 6.06, 0.5, 6.06, dark, M.Wood, false)
	lbox(f, "BandMid", base, 0, 3, 0, 6.06, 0.5, 6.06, dark, M.Wood, false)
	lbox(f, "BandBottom", base, 0, 0.25, 0, 6.06, 0.5, 6.06, dark, M.Wood, false)
end

local function buildBarrier(f: Instance, base: CFrame)
	lbox(f, "Base", base, 0, 0.8, 0, 8, 1.6, 1.8, rgb(0xB5B5B0), M.Concrete, true)
	lbox(f, "Upper", base, 0, 2.3, 0, 8, 1.4, 0.7, rgb(0xB5B5B0), M.Concrete, true)
	lbox(f, "Hazard", base, 0, 2.62, 0, 8.02, 0.5, 0.72, rgb(0xF2C318), M.SmoothPlastic, false)
end

local function buildHedge(f: Instance, base: CFrame)
	lbox(f, "Hedge", base, 0, 2, 0, 12, 4, 3, COL.leaf, M.Grass, true)
	lbox(f, "Plinth", base, 0, 0.3, 0, 12.4, 0.6, 3.4, COL.cream, M.Concrete, true)
end

local function buildPlanter(f: Instance, base: CFrame)
	lbox(f, "Box", base, 0, 1.2, 0, 8, 2.4, 4, COL.cream, M.Concrete, true)
	lbox(f, "Soil", base, 0, 2.35, 0, 7.4, 0.2, 3.4, rgb(0x3B2A20), M.Ground, false)
	lbox(f, "Rim", base, 0, 2.5, 0, 8.2, 0.22, 4.2, COL.gold, M.Metal, false)
	for i = -1, 1 do
		lball(f, "Bush", base, i * 2.6, 3.3, 0, 2.9, COL.leaf, M.Grass, false)
	end
end

local function buildFountain(f: Instance, base: CFrame)
	lcyl(f, "Basin", base, 0, 0.6, 0, "y", 1.2, 14, COL.cream, M.Marble, true)
	local water = lcyl(f, "Water", base, 0, 1.0, 0, "y", 0.12, 12.4, rgb(0x1F6F86), M.Glass, false)
	water.Transparency = 0.25
	lcyl(f, "Rim", base, 0, 1.25, 0, "y", 0.1, 14.3, COL.gold, M.Metal, false)
	lcyl(f, "Pedestal", base, 0, 2.0, 0, "y", 2.0, 3.0, COL.cream, M.Marble, true)
	lcyl(f, "Bowl", base, 0, 3.4, 0, "y", 0.9, 6.0, COL.cream, M.Marble, true)
	lcyl(f, "BowlWater", base, 0, 3.9, 0, "y", 0.12, 5.4, rgb(0x1F6F86), M.Glass, false).Transparency = 0.25
	lcyl(f, "Spout", base, 0, 5.0, 0, "y", 2.2, 0.8, COL.gold, M.Metal, false)
	local orb = lball(f, "Orb", base, 0, 6.3, 0, 0.9, rgb(0xAEE8FF), M.Neon, false)
	addLight(orb, rgb(0xAEE8FF), 1.5, 24)
end

local function buildTree(f: Instance, base: CFrame)
	lcyl(f, "Trunk", base, 0, 3.2, 0, "y", 6.4, 1.4, COL.bark, M.Wood, true)
	lball(f, "Canopy", base, 0, 10.6, 0, 9.2, COL.leaf, M.Grass, false)
	lball(f, "Canopy", base, 2.6, 9.4, 0.8, 7.0, rgb(0x4A8B33), M.Grass, false)
	lball(f, "Canopy", base, -2.4, 9.6, -1.2, 7.2, rgb(0x376F28), M.Grass, false)
	lball(f, "Canopy", base, 0.4, 12.8, 2.2, 6.4, rgb(0x4A8B33), M.Grass, false)
end

local function buildStall(f: Instance, base: CFrame, awningColor: Color3, texName: string)
	lbox(f, "Counter", base, 0, 1.6, -1.1, 8, 3.2, 3, COL.wood, M.Wood, true)
	lbox(f, "CounterTop", base, 0, 3.3, -1.1, 8.4, 0.2, 3.4, COL.cream, M.Concrete, false)
	-- The awning slopes: its underside is about y 6.38 over the front posts (z -2.8) and 7.2 over the
	-- back posts (z 2.4), so the posts stop just below it instead of poking through.
	for _, sx in ipairs({ -1, 1 }) do
		lcyl(f, "PostFront", base, sx * 3.9, 3.3, -2.8, "y", 6.0, 0.32, COL.steel, M.Metal, false)
		lcyl(f, "PostBack", base, sx * 3.9, 3.7, 2.4, "y", 6.8, 0.32, COL.steel, M.Metal, false)
	end
	awning(f, base, 0, 6.9, -0.2, -0.16, 9, 7, awningColor, texName)
	local goods = { COL.red, COL.gold, COL.leaf, COL.red, COL.gold }
	for i, c in ipairs(goods) do
		lbox(f, "Goods", base, -3.2 + (i - 1) * 1.6, 3.75, -1.6, 1.1, 0.7, 1.1, c, M.SmoothPlastic, false)
	end
	lbox(f, "StallLight", base, 0, 6.5, -0.6, 7, 0.15, 0.3, rgb(0xFFD9A0), M.Neon, false)
end

local function buildNewsstand(f: Instance, base: CFrame)
	lbox(f, "Body", base, 0, 2.4, 0, 4.4, 4.8, 3.4, rgb(0x1F5F58), M.Metal, true)
	lbox(f, "Window", base, 0, 2.8, -1.72, 3.4, 2.0, 0.08, rgb(0xFFD9A0), M.Neon, false)
	lbox(f, "Roof", base, 0, 5.05, 0, 5.4, 0.45, 4.4, COL.gold, M.Metal, false)
	lbox(f, "Cap", base, 0, 5.45, 0, 3.0, 0.5, 2.6, COL.dark, M.Metal, false)
end

local function buildShelter(f: Instance, base: CFrame)
	local g = lbox(f, "Back", base, 0, 2.6, 1.4, 11, 5, 0.16, GLASS, M.Glass, false)
	g.Transparency = 0.45
	for _, x in ipairs({ -5.5, 0, 5.5 }) do
		lbox(f, "Post", base, x, 2.6, 1.4, 0.3, 5.2, 0.3, COL.dark, M.Metal, true)
	end
	lbox(f, "Roof", base, 0, 5.3, 0, 12, 0.35, 3.6, COL.dark, M.Metal, false)
	lbox(f, "RoofGold", base, 0, 5.55, 0, 12, 0.12, 3.6, COL.gold, M.Metal, false)
	lbox(f, "AdPanel", base, 3.0, 3.0, 1.2, 3.6, 4.6, 0.16, rgb(0xFFE6B0), M.Neon, false)
	lbox(f, "Bench", base, -1.2, 1.3, 0.2, 5.0, 0.25, 1.2, COL.wood, M.Wood, false)
end

local function buildBarrel(f: Instance, base: CFrame)
	lcyl(f, "Drum", base, 0, 1.7, 0, "y", 3.4, 2.9, COL.rust, M.Metal, true)
	local fire = lball(f, "Fire", base, 0, 4.2, 0, 2.2, rgb(0xFF7A1A), M.Neon, false)
	fire.Transparency = 0.15
	addLight(fire, rgb(0xFF7A33), 2.5, 28)
end

local function buildRubble(f: Instance, base: CFrame, seed: number)
	local rng = Random.new(seed)
	lbox(f, "Footing", base, 0, 0.1, 0, 9, 0.2, 8, rgb(0x77797C), M.Concrete, false)
	for i = 1, 12 do
		local a = rng:NextNumber() * math.pi * 2
		local r = rng:NextNumber() * 3
		local sx, sy, sz = 1.2 + rng:NextNumber() * 2.4, 0.8 + rng:NextNumber() * 1.6, 1.0 + rng:NextNumber() * 2.2
		local rot = CFrame.Angles(rng:NextNumber() * 0.4, rng:NextNumber() * math.pi, rng:NextNumber() * 0.4)
		local cy = 0.4 + sy / 2 + (1 - r / 3) * 0.9
		part(f, "Chunk" .. i, Vector3.new(sx, sy, sz), base * CFrame.new(math.cos(a) * r, cy, math.sin(a) * r) * rot, rgb(0x8F9296), M.Concrete, true)
	end
end

local function buildDumpster(f: Instance, base: CFrame)
	lbox(f, "Bin", base, 0, 2.2, 0, 7, 3.8, 4, rgb(0x2F6B45), M.Metal, true)
	lbox(f, "Lid", base, 0, 4.2, 0, 7.3, 0.3, 4.3, COL.dark, M.Metal, false)
end

local function buildScaffold(f: Instance, base: CFrame)
	lbox(f, "Footing", base, 0, 0.12, 0, 8.6, 0.24, 8.6, COL.concrete, M.Concrete, false)
	for _, x in ipairs({ -3.8, 3.8 }) do
		for _, z in ipairs({ -3.8, 3.8 }) do
			lcyl(f, "Pole", base, x, 10, z, "y", 20, 0.4, COL.steel, M.Metal, true)
		end
	end
	for _, y in ipairs({ 6.5, 13, 19.5 }) do
		lbox(f, "Deck", base, 0, y, 0, 8.2, 0.3, 8.2, COL.wood, M.Wood, true)
		lbox(f, "RailFront", base, 0, y + 1.0, -3.9, 8.2, 0.15, 0.15, COL.steel, M.Metal, false)
		lbox(f, "RailBack", base, 0, y + 1.0, 3.9, 8.2, 0.15, 0.15, COL.steel, M.Metal, false)
	end
	lbox(f, "Tarp", base, 0, 15.5, 4.0, 7.4, 6.5, 0.06, rgb(0x1F8A8C), M.Fabric, false)
end

local function buildMixer(f: Instance, base: CFrame)
	lbox(f, "Base", base, 0, 0.9, 0, 4.6, 0.5, 2.8, rgb(0xF2C318), M.Metal, true)
	lball(f, "Drum", base, 0, 2.9, 0, 3.2, COL.gold, M.Metal, true)
	lbox(f, "Handle", base, -1.2, 1.7, 0, 0.4, 1.6, 0.4, COL.steel, M.Metal, false)
end

local function buildPallets(f: Instance, base: CFrame)
	for i = 0, 2 do
		lbox(f, "Pallet", base, 0, 0.35 + i * 0.7, 0, 4.4, 0.6, 4.4, COL.wood, M.Wood, true)
	end
	lbox(f, "Block", base, 0, 2.4, 0, 3.8, 1.4, 3.8, rgb(0x9A9DA0), M.Concrete, true)
end

local function buildBench(f: Instance, base: CFrame)
	lbox(f, "Seat", base, 0, 1.3, 0, 4.4, 0.25, 1.3, COL.wood, M.Wood, false)
	lbox(f, "Back", base, 0, 2.2, 0.55, 4.4, 1.2, 0.2, COL.wood, M.Wood, false)
	for _, sx in ipairs({ -1, 1 }) do
		lbox(f, "Leg", base, sx * 1.9, 0.65, 0, 0.25, 1.3, 1.1, COL.dark, M.Metal, false)
	end
end

local function buildLamp(f: Instance, base: CFrame, withLight: boolean)
	lbox(f, "Base", base, 0, 0.7, 0, 1.3, 1.4, 1.3, COL.dark, M.Metal, true)
	lcyl(f, "Pole", base, 0, 7.4, 0, "y", 12, 0.6, COL.dark, M.Metal, false)
	lbox(f, "Arm", base, 0, 13.4, 0, 7, 0.4, 0.4, COL.gold, M.Metal, false)
	for _, sx in ipairs({ -1, 1 }) do
		local g = lball(f, "Globe", base, sx * 3.3, 12.8, 0, 1.7, rgb(0xFFD9A0), M.Neon, false)
		if withLight and sx == 1 then
			addLight(g, rgb(0xFFD9A0), 1.2, 40)
		end
	end
end

local function buildHydrant(f: Instance, base: CFrame)
	lcyl(f, "Body", base, 0, 1.2, 0, "y", 2.4, 1.1, COL.red, M.Metal, false)
	lball(f, "Cap", base, 0, 2.5, 0, 1.1, COL.red, M.Metal, false)
end

local function buildBin(f: Instance, base: CFrame)
	lcyl(f, "Bin", base, 0, 1.2, 0, "y", 2.4, 1.8, COL.dark, M.Metal, false)
	lcyl(f, "Lid", base, 0, 2.5, 0, "y", 0.2, 2.0, COL.gold, M.Metal, false)
end

local function buildCone(f: Instance, base: CFrame)
	lbox(f, "Foot", base, 0, 0.1, 0, 1.8, 0.2, 1.8, COL.dark, M.SmoothPlastic, false)
	lcyl(f, "Cone", base, 0, 1.1, 0, "y", 1.8, 1.0, COL.orange, M.SmoothPlastic, false)
	lcyl(f, "Stripe", base, 0, 1.2, 0, "y", 0.3, 1.05, COL.white, M.SmoothPlastic, false)
end

local function buildUmbrella(f: Instance, base: CFrame, color: Color3)
	lcyl(f, "TableTop", base, 0, 1.4, 0, "y", 0.14, 2.6, COL.gold, M.Metal, false)
	lcyl(f, "Pole", base, 0, 3.2, 0, "y", 6.4, 0.24, COL.steel, M.Metal, true)
	lcyl(f, "Canopy", base, 0, 6.3, 0, "y", 0.5, 8.4, color, M.Fabric, false)
	for _, o in ipairs({ { 2.2, 0 }, { -2.2, 0 }, { 0, 2.2 }, { 0, -2.2 } }) do
		lcyl(f, "Stool", base, o[1], 0.9, o[2], "y", 1.8, 0.9, COL.dark, M.Metal, false)
	end
end

local function buildCrane(f: Instance, base: CFrame)
	local H = 96
	local yellow = rgb(0xE8B820)
	for _, x in ipairs({ -2, 2 }) do
		for _, z in ipairs({ -2, 2 }) do
			lbox(f, "Mast", base, x, H / 2, z, 0.5, H, 0.5, yellow, M.Metal, true)
		end
	end
	for y = 0, H - 6, 12 do
		lbox(f, "Brace", base, 0, y + 3, 0, 4.2, 0.3, 4.2, yellow, M.Metal, false)
		lbox(f, "BraceX", base, 0, y + 3, 2, 4.2, 0.25, 0.25, yellow, M.Metal, false)
	end
	lbox(f, "Slew", base, 0, H + 1, 0, 6, 2.2, 6, yellow, M.Metal, false)
	lbox(f, "Jib", base, 8, H + 3.2, 0, 44, 1.8, 1.8, yellow, M.Metal, false)
	lbox(f, "CounterJib", base, -9, H + 3.2, 0, 14, 1.8, 1.8, yellow, M.Metal, false)
	lbox(f, "Counterweight", base, -14, H + 1.4, 0, 4, 3, 3.2, rgb(0x9A9DA0), M.Concrete, false)
	lbox(f, "Cathead", base, 0, H + 8.2, 0, 0.5, 9, 0.5, yellow, M.Metal, false)
	lcyl(f, "Cable", base, 24, H - 12, 0, "y", 28, 0.12, COL.dark, M.Metal, false)
	lbox(f, "Hook", base, 24, H - 26.5, 0, 2.4, 1.2, 1.6, yellow, M.Metal, false)
	local beacon = lball(f, "Beacon", base, 0, H + 13, 0, 0.8, rgb(0xFF2A1A), M.Neon, false)
	addLight(beacon, rgb(0xFF2A1A), 2, 30)
end

local function buildItem(f: Instance, ctx: Ctx, item: Layout.Item, index: number)
	local kind = item.kind
	local lift = item.y or 0
	local flipped = kind == "overturned" or item.flip == true
	if flipped then
		-- upside down, the roof's outer face is at 4.79 below the lift: drop the car 0.3 so it rests on
		-- the car park (top 0.10) instead of hovering above it
		lift -= 0.3
	end
	local base = frame(ctx, item.x, item.z, item.yaw, lift)
	if flipped then
		base = base * CFrame.Angles(math.pi, 0, 0)
	end
	local sub1 = sub(f, kind .. "_" .. item.id)
	if kind == "taxi" then
		buildCar(sub1, base, PAINT.taxi, true)
	elseif kind == "sedan_blue" or kind == "sedan_red" or kind == "sedan_gray" or kind == "overturned" then
		buildCar(sub1, base, PAINT[kind], false)
	elseif kind == "van" then
		buildVan(sub1, base, rgb(0xE9ECEF))
	elseif kind == "bus" then
		buildBus(sub1, base)
	elseif kind == "foodtruck" then
		buildFoodTruck(sub1, base)
	elseif kind == "container_red" then
		buildContainer(sub1, base, rgb(0xA8372C), "container_red")
	elseif kind == "container_teal" then
		buildContainer(sub1, base, rgb(0x2C7F86), "container_teal")
	elseif kind == "container_ochre" then
		buildContainer(sub1, base, rgb(0xC48A2B), "container_ochre")
	elseif kind == "crate" then
		buildCrate(sub1, base)
	elseif kind == "barrier" then
		buildBarrier(sub1, base)
	elseif kind == "hedge" then
		buildHedge(sub1, base)
	elseif kind == "planter" then
		buildPlanter(sub1, base)
	elseif kind == "fountain" then
		buildFountain(sub1, base)
	elseif kind == "tree" then
		buildTree(sub1, base)
	elseif kind == "stall_red" then
		buildStall(sub1, base, rgb(0xC63B32), "awning_red")
	elseif kind == "stall_teal" then
		buildStall(sub1, base, rgb(0x1F8A8C), "awning_teal")
	elseif kind == "stall_gold" then
		buildStall(sub1, base, COL.gold, "awning_gold")
	elseif kind == "newsstand" then
		buildNewsstand(sub1, base)
	elseif kind == "shelter" then
		buildShelter(sub1, base)
	elseif kind == "barrel" then
		buildBarrel(sub1, base)
	elseif kind == "rubble" then
		buildRubble(sub1, base, 5 + index)
	elseif kind == "dumpster" then
		buildDumpster(sub1, base)
	elseif kind == "scaffold" then
		buildScaffold(sub1, base)
	elseif kind == "mixer" then
		buildMixer(sub1, base)
	elseif kind == "pallets" then
		buildPallets(sub1, base)
	elseif kind == "bench" then
		buildBench(sub1, base)
	elseif kind == "lamp" then
		buildLamp(sub1, base, index % 4 == 0)
	elseif kind == "hydrant" then
		buildHydrant(sub1, base)
	elseif kind == "bin" then
		buildBin(sub1, base)
	elseif kind == "cone" then
		buildCone(sub1, base)
	elseif kind == "umbrella_teal" then
		buildUmbrella(sub1, base, rgb(0x1F8A8C))
	elseif kind == "umbrella_red" then
		buildUmbrella(sub1, base, rgb(0xC63B32))
	elseif kind == "umbrella_gold" then
		buildUmbrella(sub1, base, COL.gold)
	elseif kind == "crane" then
		buildCrane(sub1, base)
	else
		warn("MetropolisBuilder: unknown prop kind " .. kind)
	end
end

-- ---------------------------------------------------------------------------------------------
-- perimeter towers (art-deco, stepped) + facade details on the arena-facing wall
-- ---------------------------------------------------------------------------------------------
local STYLES = {
	{ color = COL.stone, material = M.Concrete },
	{ color = COL.glassBlue, material = M.Glass },
	{ color = COL.brick, material = M.Brick },
}

-- Feature box attached to the `front` wall of a tier whose min corner is (tx, tz) and size (w, d).
local function facePart(parent: Instance, ctx: Ctx, front: string, tx: number, tz: number, w: number, d: number, u0: number, u1: number, y0: number, y1: number, proud: number, color: Color3, material: Enum.Material, collide: boolean?): Part
	local ln = u1 - u0
	local cy = (y0 + y1) / 2
	local h = y1 - y0
	if front == "+z" then
		return part(parent, "Face", Vector3.new(ln, h, proud), CFrame.new(ctx.ox + tx + (u0 + u1) / 2, cy, ctx.oz + tz + d + proud / 2), color, material, collide)
	elseif front == "-z" then
		return part(parent, "Face", Vector3.new(ln, h, proud), CFrame.new(ctx.ox + tx + (u0 + u1) / 2, cy, ctx.oz + tz - proud / 2), color, material, collide)
	elseif front == "+x" then
		return part(parent, "Face", Vector3.new(proud, h, ln), CFrame.new(ctx.ox + tx + w + proud / 2, cy, ctx.oz + tz + (u0 + u1) / 2), color, material, collide)
	end
	return part(parent, "Face", Vector3.new(proud, h, ln), CFrame.new(ctx.ox + tx - proud / 2, cy, ctx.oz + tz + (u0 + u1) / 2), color, material, collide)
end

local FACADE_OF_STYLE = { "facade_stone", "facade_glass", "facade_brick" }

-- Window grid on one arena-facing wall of a tier, built from Parts: one dark glass pane per tier face,
-- a cream sill strip per floor and a pilaster per bay. Their depths differ (pane 0.12 < sill 0.2 <
-- pilaster 0.3 < shop sign 0.4), so none of them shares a face with another. `base` is the tier's
-- lowest y, `top` its highest; ground tiers also get a shopfront with an amber sign band.
local function windowGrid(f: Instance, ctx: Ctx, front: string, tx: number, tz: number, w: number, d: number, base: number, top: number, ground: boolean)
	local span = if front == "+z" or front == "-z" then w else d
	local lo = if ground then 5.4 else base + 0.8
	local hi = top - 1.3
	if hi - lo < 3 then
		return
	end
	local pane = facePart(f, ctx, front, tx, tz, w, d, 0.5, span - 0.5, lo, hi, 0.12, COL.window, M.Glass, false)
	pane.Transparency = 0.1
	-- one sill per floor (floor pitch 4: 3.3 of glass, then a 0.7 strip)
	local sill = lo + 3.3
	while sill + 0.7 <= hi do
		facePart(f, ctx, front, tx, tz, w, d, 0, span, sill, sill + 0.7, 0.2, COL.cream, M.Concrete, false)
		sill += 4
	end
	-- pilasters on every bay line (span is always a whole number of 3.2 bays)
	local bays = math.floor(span / Layout.Bay + 0.5)
	for k = 0, bays do
		local u = k * Layout.Bay
		facePart(f, ctx, front, tx, tz, w, d, math.max(0, u - 0.25), math.min(span, u + 0.25), base, top - 1.1, 0.3, COL.cream, M.Concrete, false)
	end
	if ground then
		facePart(f, ctx, front, tx, tz, w, d, 0.3, span - 0.3, 0, 4.6, 0.2, COL.shop, M.Glass, false)
		facePart(f, ctx, front, tx, tz, w, d, 0, span, 4.6, 5.0, 0.4, COL.amber, M.Neon, false)
	end
end

-- `fronts` are the walls facing the arena (one for a street building, two for a corner tower). `run` is
-- the axis the neighbouring buildings continue along ("x", "z", or "" for a corner): on the ground tier
-- the cornice does not overhang along it, otherwise two neighbours of equal height would overlap in a
-- 1 stud strip with the same top face.
local function tower(ctx: Ctx, parent: Instance, name: string, x0: number, z0: number, wb: number, db: number, h0: number, tiers: { { number } }, style: number, fronts: { string }, run: string, crown: string, withDetail: boolean)
	local f = sub(parent, name)
	local st = STYLES[style]
	local facade = FACADE_OF_STYLE[style]
	local textured = Assets.get(facade) ~= nil
	local W, D = wb * Layout.Bay, db * Layout.Bay
	local levels: { { number } } = { { 0, h0 } }
	for _, t in ipairs(tiers) do
		table.insert(levels, t)
	end
	local inset = 0.0
	local y = 0.0
	local last: { number }? = nil
	for ti, lv in ipairs(levels) do
		inset += lv[1] * Layout.Bay
		local w, d, h = W - 2 * inset, D - 2 * inset, lv[2]
		if w < 2 * Layout.Bay or d < 2 * Layout.Bay then
			break
		end
		local tx, tz = x0 + inset, z0 + inset
		local tierPart = part(f, "Tier" .. ti, Vector3.new(w, h, d), CFrame.new(ctx.ox + tx + w / 2, y + h / 2, ctx.oz + tz + d / 2), st.color, st.material, true)
		if textured then
			applySides(tierPart, facade)
		end
		local top = y + h
		local ovx, ovz = 0.5, 0.5
		if ti == 1 then
			if run == "x" then
				ovx = 0
			elseif run == "z" then
				ovz = 0
			else
				ovx, ovz = 0, 0
			end
		end
		part(f, "Cornice", Vector3.new(w + 2 * ovx, 0.7, d + 2 * ovz), CFrame.new(ctx.ox + tx + w / 2, top + 0.35, ctx.oz + tz + d / 2), COL.cream, M.Concrete, false)
		-- the band is a hair narrower than the tier along a no-overhang axis, so its ends are never
		-- in the plane of the tier's end faces
		part(f, "GoldBand", Vector3.new(w + (if ovx > 0 then 0.35 else -0.04), 0.34, d + (if ovz > 0 then 0.35 else -0.04)), CFrame.new(ctx.ox + tx + w / 2, top - 0.9, ctx.oz + tz + d / 2), COL.gold, M.Metal, false)
		if withDetail and not textured then
			for _, front in ipairs(fronts) do
				windowGrid(f, ctx, front, tx, tz, w, d, y, top, ti == 1)
			end
		end
		last = { tx, tz, w, d, top }
		y = top
	end
	if last ~= nil then
		local tx, tz, w, d, top = last[1], last[2], last[3], last[4], last[5]
		local cx, cz = ctx.ox + tx + w / 2, ctx.oz + tz + d / 2
		if crown == "spire" then
			local r = math.min(w, d) * 0.3
			part(f, "Spire1", Vector3.new(r * 1.6, r * 1.6, r * 1.6), CFrame.new(cx, top + 0.7 + r * 0.8, cz), COL.gold, M.Metal, false)
			part(f, "Spire2", Vector3.new(r, r * 1.6, r), CFrame.new(cx, top + 0.7 + r * 2.4, cz), COL.gold, M.Metal, false)
			part(f, "Spire3", Vector3.new(r * 0.4, r * 1.6, r * 0.4), CFrame.new(cx, top + 0.7 + r * 4.0, cz), COL.gold, M.Metal, false)
			local tip = part(f, "Beacon", Vector3.new(1, 1, 1), CFrame.new(cx, top + 0.7 + r * 5.2, cz), rgb(0xFF2A1A), M.Neon, false)
			tip.Shape = Enum.PartType.Ball
		elseif crown == "tank" then
			local tank = part(f, "Tank", Vector3.new(6, 4.8, 4.8), CFrame.new(cx - w * 0.2, top + 3, cz) * CFrame.Angles(0, 0, math.pi / 2), COL.rust, M.Metal, false)
			tank.Shape = Enum.PartType.Cylinder
			part(f, "Plant", Vector3.new(w * 0.28, 4, d * 0.3), CFrame.new(cx + w * 0.2, top + 2, cz), rgb(0x9A9DA0), M.Concrete, false)
		elseif crown == "dome" then
			local dome = part(f, "Dome", Vector3.new(math.min(w, d) * 0.64, math.min(w, d) * 0.5, math.min(w, d) * 0.64), CFrame.new(cx, top + 0.7, cz), COL.gold, M.Metal, false)
			dome.Shape = Enum.PartType.Ball
		else
			part(f, "Crown", Vector3.new(w * 0.5, 6, d * 0.5), CFrame.new(cx, top + 3, cz), COL.cream, M.Concrete, false)
			part(f, "CrownGold", Vector3.new(w * 0.3, 1.2, d * 0.3), CFrame.new(cx, top + 6.6, cz), COL.gold, M.Metal, false)
			part(f, "Mast", Vector3.new(0.4, 10, 0.4), CFrame.new(cx, top + 12, cz), COL.steel, M.Metal, false)
		end
	end
end

local function partition(total: number, rng: Random): { number }
	local parts: { number } = {}
	local rem = total
	while rem > 0 do
		if rem < 14 then
			table.insert(parts, rem)
			break
		end
		local w = rng:NextInteger(7, math.min(12, rem - 7))
		table.insert(parts, w)
		rem -= w
	end
	return parts
end

local function randomTiers(rng: Random, wb: number, db: number): { { number } }
	local tiers: { { number } } = {}
	if rng:NextNumber() < 0.9 then
		table.insert(tiers, { 1, ({ 16, 24, 32 })[rng:NextInteger(1, 3)] })
		if rng:NextNumber() < 0.65 and math.min(wb, db) - 2 >= 5 then
			table.insert(tiers, { 1, ({ 16, 24, 28 })[rng:NextInteger(1, 3)] })
			if rng:NextNumber() < 0.4 and math.min(wb, db) - 4 >= 4 then
				table.insert(tiers, { 1, ({ 12, 16 })[rng:NextInteger(1, 2)] })
			end
		end
	end
	return tiers
end

local function pickStyle(rng: Random): number
	local r = rng:NextNumber()
	if r < 0.5 then
		return 1
	elseif r < 0.78 then
		return 2
	end
	return 3
end

local function buildPerimeter(ctx: Ctx, root: Instance)
	local pf = sub(root, "Perimeter")
	local rng = Random.new(2024)
	local E, OUT, GATE = Layout.Edge, Layout.Half, Layout.GateHalf
	local bays = math.floor((E - GATE) / Layout.Bay + 0.5) -- 35
	local crowns = { "spire", "tank", "step", "dome", "tank" }
	-- four sides; `front` is the wall that faces the arena centre
	local sides = {
		{ name = "S", front = "-z", alongX = true, fixed = E },
		{ name = "N", front = "+z", alongX = true, fixed = -OUT },
		{ name = "E", front = "-x", alongX = false, fixed = E },
		{ name = "W", front = "+x", alongX = false, fixed = -OUT },
	}
	for _, sd in ipairs(sides) do
		for _, sgn in ipairs({ -1, 1 }) do
			local pos = if sgn > 0 then GATE else -E
			for bi, nb in ipairs(partition(bays, rng)) do
				local h0 = ({ 40, 48, 56, 64 })[rng:NextInteger(1, 4)]
				local tiers = randomTiers(rng, nb, 6)
				local style = pickStyle(rng)
				local crown = crowns[rng:NextInteger(1, #crowns)]
				local name = string.format("Bld_%s%+d_%d", sd.name, sgn, bi)
				if sd.alongX then
					tower(ctx, pf, name, pos, sd.fixed, nb, 6, h0, tiers, style, { sd.front }, "x", crown, true)
				else
					tower(ctx, pf, name, sd.fixed, pos, 6, nb, h0, tiers, style, { sd.front }, "z", crown, true)
				end
				pos += nb * Layout.Bay
			end
		end
	end
	-- corner towers, taller
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local x0 = if sx > 0 then E else -OUT
			local z0 = if sz > 0 then E else -OUT
			-- both walls that face the arena get windows: x0 = E faces -x, x0 = -OUT faces +x (same for z)
			local fronts = { if sx > 0 then "-x" else "+x", if sz > 0 then "-z" else "+z" }
			tower(ctx, pf, string.format("Corner_%+d%+d", sx, sz), x0, z0, 6, 6, 64, { { 1, 24 }, { 1, 24 }, { 1, 16 } }, 1, fronts, "", "spire", true)
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- gateways: south = Lobby Station (exit portal at z=+154), north = Heroes Gate, east/west = Metro
-- ---------------------------------------------------------------------------------------------
local function buildGate(ctx: Ctx, parent: Instance, kind: string, px: number, pz: number, yaw: number)
	local f = sub(parent, "Gate_" .. kind .. "_" .. tostring(math.floor(px)) .. "_" .. tostring(math.floor(pz)))
	local base = CFrame.new(ctx.ox + px, 0, ctx.oz + pz) * CFrame.Angles(0, yaw, 0) -- local +z = outward
	local D = 19.2
	local H = if kind == "station" then 72 elseif kind == "victory" then 80 else 48
	local hb = if kind == "station" then 24 elseif kind == "victory" then 26 else 14
	local rin = if kind == "metro" then 14 else 18
	local rout = rin + (if kind == "metro" then 3 else 3.6)
	local wall = if kind == "metro" then COL.brick else COL.stone
	local wallMat = if kind == "metro" then M.Brick else M.Concrete

	for _, sx in ipairs({ -1, 1 }) do
		local cx = sx * 25.6
		lbox(f, "Pylon", base, cx, H / 2, D / 2, 6.4, H, D, wall, wallMat, true)
		lbox(f, "PylonCornice", base, cx, H + 0.4, D / 2, 7.8, 0.8, D + 1.2, COL.cream, M.Concrete, false)
		lbox(f, "PylonBand", base, cx, H - 1.2, D / 2, 6.8, 0.4, D + 0.4, COL.gold, M.Metal, false)
		for _, fx in ipairs({ -2.9, 2.9 }) do
			lbox(f, "PylonFin", base, cx + fx, H * 0.5, -0.3, 0.45, H - 6, 0.7, COL.gold, M.Metal, false)
		end
		lbox(f, "PylonCap1", base, cx, H + 3.3, D / 2, 4.2, 5.0, 4.2, COL.gold, M.Metal, false)
		lbox(f, "PylonCap2", base, cx, H + 7.6, D / 2, 2.2, 4.0, 2.2, COL.gold, M.Metal, false)
		lball(f, "PylonLamp", base, cx, H + 10.6, D / 2, 1.8, rgb(0xFFC44D), M.Neon, false)
	end
	local hw = H - 10
	lbox(f, "BackWall", base, 0, hw / 2, D - 2, 44.8, hw, 4, wall, wallMat, true)
	for _, sx in ipairs({ -1, 1 }) do
		local jw = 22.4 - rin
		lbox(f, "Jamb", base, sx * (rin + jw / 2), hb / 2, 2, jw, hb, 4, COL.cream, M.Concrete, true)
	end
	local lz = hb + rout + 1
	local lintel = lbox(f, "Lintel", base, 0, lz + 2.2, 3, 44.8, 4.4, 6, COL.cream, M.Concrete, true)
	lbox(f, "LintelGold1", base, 0, lz + 0.4, 3, 44.8, 0.5, 6.4, COL.gold, M.Metal, false)
	lbox(f, "LintelGold2", base, 0, lz + 4.3, 3, 45.2, 0.5, 6.6, COL.gold, M.Metal, false)

	-- arch: 14 slabs along a semicircle
	local n = 14
	local rmid = (rin + rout) / 2
	local seg = 2 * rmid * math.sin(math.pi / (2 * n)) * 1.12
	for i = 0, n - 1 do
		local a = math.pi * (i + 0.5) / n
		local acf = base * CFrame.new(rmid * math.cos(a), hb + rmid * math.sin(a), 2) * CFrame.Angles(0, 0, a)
		part(f, "Arch", Vector3.new(rout - rin, seg, 4), acf, COL.cream, M.Concrete, true)
		local gcf = base * CFrame.new((rin - 0.3) * math.cos(a), hb + (rin - 0.3) * math.sin(a), 1.8) * CFrame.Angles(0, 0, a)
		part(f, "ArchGold", Vector3.new(0.6, seg, 4.4), gcf, COL.gold, M.Metal, false)
	end

	local label: string = "METRO"
	local labelColor: Color3 = COL.cyan
	if kind == "station" then
		label, labelColor = "LOBBY STATION", COL.gold
		-- gold frame around the (WorldService-owned) exit portal at local z = 13.2 (world z = 154)
		for _, sx in ipairs({ -1, 1 }) do
			lbox(f, "PortalPost", base, sx * 4.85, 6.4, 13.2, 0.7, 12.8, 1.6, COL.gold, M.Metal, false)
		end
		lbox(f, "PortalTop", base, 0, 12.35, 13.2, 10.4, 0.7, 1.6, COL.gold, M.Metal, false)
		lbox(f, "Threshold", base, 0, 0.15, 12, 13, 0.3, 5, COL.cream, M.Concrete, false)
		lcyl(f, "StainedGlass", base, 0, 33.5, D - 4.3, "z", 0.4, 16, COL.cyan, M.Neon, false).Transparency = 0.2
		local clock = lcyl(f, "Clock", base, 0, 56, D - 4.3, "z", 0.5, 10.4, rgb(0xFFF0D0), M.Neon, false)
		lbox(f, "ClockHandA", base, 0, 57.6, D - 4.7, 0.35, 3.4, 0.2, COL.dark, M.Metal, false)
		lbox(f, "ClockHandB", base, 1.2, 56, D - 4.7, 2.6, 0.35, 0.2, COL.dark, M.Metal, false)
		addLight(clock, rgb(0x8FDFFF), 2.5, 50)
	elseif kind == "victory" then
		label, labelColor = "HEROES GATE", COL.gold
		lcyl(f, "MedallionA", base, 0, 30, D - 4.2, "z", 0.3, 26, COL.gold, M.Metal, false)
		lcyl(f, "MedallionB", base, 0, 30, D - 4.4, "z", 0.3, 22, COL.teal, M.SmoothPlastic, false)
		lcyl(f, "MedallionC", base, 0, 30, D - 4.6, "z", 0.3, 18, COL.navy, M.SmoothPlastic, false)
		lcyl(f, "MedallionD", base, 0, 30, D - 4.8, "z", 0.3, 10, COL.gold, M.Metal, false)
		lcyl(f, "MedallionGlow", base, 0, 30, D - 5.0, "z", 0.3, 4.4, COL.cyan, M.Neon, false)
		lcyl(f, "RoundWindow", base, 0, 60, D - 4.3, "z", 0.5, 10, COL.cyan, M.Neon, false).Transparency = 0.2
		addLight(lintel, rgb(0xFFD9A0), 2, 60)
	else
		label, labelColor = "METRO", COL.cyan
		-- A hollow tunnel between the jambs (z 4) and the back wall's face (z 15.2): dark lining on the
		-- two walls and ceiling, a black end panel, and amber light strips that stand proud of the
		-- lining so they are actually visible (they used to be buried inside a solid black box).
		local black = rgb(0x050607)
		for _, sx in ipairs({ -1, 1 }) do
			lbox(f, "TunnelWall", base, sx * 13.85, 7, 9.6, 0.3, 14, 11.2, black, M.SmoothPlastic, false)
			lbox(f, "TunnelLightHi", base, sx * 13.55, 11, 9.6, 0.3, 0.3, 10.4, COL.amber, M.Neon, false)
			lbox(f, "TunnelLightLo", base, sx * 13.55, 5, 9.6, 0.3, 0.3, 10.4, COL.amber, M.Neon, false)
		end
		lbox(f, "TunnelCeiling", base, 0, 13.85, 9.6, 27.4, 0.3, 11.2, black, M.SmoothPlastic, false)
		lbox(f, "TunnelCeilingLight", base, 0, 13.55, 9.6, 0.4, 0.3, 10.4, COL.amber, M.Neon, false)
		lbox(f, "TunnelFloor", base, 0, 0.05, 9.6, 27.4, 0.1, 11.2, rgb(0x1A1C20), M.Concrete, false)
		for _, sx in ipairs({ -1, 1 }) do
			lbox(f, "TunnelRail", base, sx * 3, 0.17, 9.6, 0.3, 0.14, 11.2, COL.steel, M.Metal, false)
		end
		-- end panel: rectangle below y 14 plus a half-disc above, 0.05 in front of the brick wall; the
		-- disc is thinner and set back so it never shares a face with the rectangle
		lbox(f, "TunnelEnd", base, 0, 7, 15.0, 27.4, 14, 0.3, black, M.SmoothPlastic, false)
		lcyl(f, "TunnelEndVault", base, 0, 14, 15.05, "z", 0.2, 27.4, black, M.SmoothPlastic, false)
		local glow = lbox(f, "TunnelGlow", base, 0, 7, 9, 1, 1, 1, COL.amber, M.Neon, false)
		glow.Transparency = 1
		addLight(glow, COL.amber, 2.5, 40)
	end
	signText(lintel, Enum.NormalId.Front, label, labelColor)
end

local function buildGates(ctx: Ctx, root: Instance)
	local gf = sub(root, "Gates")
	local E = Layout.Edge
	buildGate(ctx, gf, "station", 0, E, 0) -- south: Roblox +Z, outward = +Z
	buildGate(ctx, gf, "victory", 0, -E, math.pi) -- north
	buildGate(ctx, gf, "metro", E, 0, math.pi / 2) -- east
	buildGate(ctx, gf, "metro", -E, 0, -math.pi / 2) -- west
end

-- ---------------------------------------------------------------------------------------------
-- distant skyline (outside the invisible walls, no collision)
-- ---------------------------------------------------------------------------------------------
local function buildSkyline(ctx: Ctx, root: Instance)
	local sf = sub(root, "Skyline")
	local rng = Random.new(99)
	local step = 70
	for gx = -6, 6 do
		for gz = -6, 6 do
			local cx, cz = gx * step, gz * step
			if math.max(math.abs(cx), math.abs(cz)) >= 190 then
				local w = ({ 22, 26, 30, 34 })[rng:NextInteger(1, 4)]
				local d = ({ 22, 26, 30, 34 })[rng:NextInteger(1, 4)]
				local h = 70 + rng:NextNumber() * 130 + (if rng:NextNumber() < 0.08 then 110 else 0)
				local style = STYLES[pickStyle(rng)]
				local x, z = ctx.ox + cx + rng:NextNumber() * 8 - 4, ctx.oz + cz + rng:NextNumber() * 8 - 4
				part(sf, "Tower", Vector3.new(w, h, d), CFrame.new(x, h / 2, z), style.color, style.material, false)
				local h2 = h * 0.3
				part(sf, "TowerTop", Vector3.new(w * 0.6, h2, d * 0.6), CFrame.new(x, h + h2 / 2, z), COL.cream, M.Concrete, false)
				part(sf, "TowerBand", Vector3.new(w + 0.4, 0.6, d + 0.4), CFrame.new(x, h - 1, z), COL.gold, M.Metal, false)
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- public
-- ---------------------------------------------------------------------------------------------
function Metropolis.build(parent: Instance, cx: number, cz: number)
	local ctx: Ctx = { ox = cx, oz = cz }
	partCount = 0
	local root = Instance.new("Folder")
	root.Name = "Metropolis"
	root.Parent = parent

	-- recolour the WorldService floor as asphalt
	local floor = parent:FindFirstChild("Floor")
	if floor ~= nil and floor:IsA("BasePart") then
		floor.Color = COL.asphalt
		floor.Material = Enum.Material.Asphalt
		applyTexture(floor, "asphalt", Enum.NormalId.Top)
	end

	buildGround(ctx, root)
	buildMarkings(ctx, root)
	buildPlaza(ctx, root)
	buildPerimeter(ctx, root)
	buildGates(ctx, root)
	buildSkyline(ctx, root)

	local coverFolder = sub(root, "Cover")
	for i, item in ipairs(Layout.Cover) do
		buildItem(coverFolder, ctx, item, i)
	end
	local decorFolder = sub(root, "Decor")
	for i, item in ipairs(Layout.decor()) do
		buildItem(decorFolder, ctx, item, i)
	end
	root:SetAttribute("PartCount", partCount)
end

return Metropolis
