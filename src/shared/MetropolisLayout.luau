--!strict
-- Layout data for the Metropolis concept (World 1). Pure data + geometry checks, no Instances, so it
-- is unit tested offline (tests/specs/metropolis.luau) and consumed by server/MetropolisBuilder.luau.
--
-- Mirrors art/metropolis/build_metropolis.py (the Blender concept). All numbers are in studs and
-- relative to the world centre (WorldService adds Worlds.center(index)).
--
-- Fixed by the game (Worlds.luau / WorldService.luau): 320x320 arena, centre platform 40x40x3,
-- spawn ring radius 115 (8 points), exit portal at z=+154, training dummies at x=-15,0,15,30 / z=+40,
-- obstacles in the radius 28..80 band.

local Layout = {}

export type Item = {
	id: string,
	kind: string,
	x: number,
	z: number,
	yaw: number, -- degrees, same sense as CFrame.Angles(0, rad(yaw), 0)
	y: number?, -- optional lift (stacked / upside-down pieces)
	flip: boolean?, -- true = upside down (overturned car)
}

Layout.Half = 160 -- arena half size (invisible walls start here)
Layout.Edge = 140.8 -- inner edge of the perimeter building ring (44 facade bays of 3.2)
Layout.Bay = 3.2
Layout.GateHalf = 28.8 -- the four gateways occupy |x| or |z| < 28.8 on their wall
Layout.PlazaHalf = 20
Layout.PlazaHeight = 3
Layout.SpawnRadius = 115
Layout.DummyZ = 40
Layout.DummyXs = { -15, 0, 15, 30 }
Layout.PortalZ = 154
Layout.CoverMin = 28
Layout.CoverMax = 80
Layout.TrainingPad = { x0 = -24, x1 = 40, z0 = 32, z1 = 48 }

-- footprint (w along local x, d along local z) in studs
Layout.Kinds = {
	taxi = { w = 12, d = 6 },
	sedan_blue = { w = 12, d = 6 },
	sedan_red = { w = 12, d = 6 },
	sedan_gray = { w = 12, d = 6 },
	van = { w = 14, d = 6.5 },
	bus = { w = 30, d = 8 },
	foodtruck = { w = 14, d = 6.5 },
	container_red = { w = 20, d = 8 },
	container_teal = { w = 20, d = 8 },
	container_ochre = { w = 20, d = 8 },
	crate = { w = 6, d = 6 },
	barrier = { w = 8, d = 2 },
	hedge = { w = 12, d = 3 },
	planter = { w = 8, d = 4 },
	fountain = { w = 14, d = 14 },
	tree = { w = 3, d = 3 },
	stall_red = { w = 9, d = 7 },
	stall_teal = { w = 9, d = 7 },
	stall_gold = { w = 9, d = 7 },
	newsstand = { w = 5.4, d = 4.4 },
	shelter = { w = 12, d = 3.6 },
	barrel = { w = 3, d = 3 },
	rubble = { w = 9, d = 8 },
	dumpster = { w = 7, d = 4 },
	scaffold = { w = 8.6, d = 8.6 },
	mixer = { w = 4.6, d = 2.8 },
	overturned = { w = 12, d = 6 },
	pallets = { w = 4.4, d = 4.4 },
	bench = { w = 4.4, d = 1.3 },
	lamp = { w = 7, d = 1.3 },
	hydrant = { w = 1.2, d = 1.2 },
	bin = { w = 1.8, d = 1.8 },
	cone = { w = 1.8, d = 1.8 },
	umbrella_teal = { w = 6, d = 6 },
	umbrella_red = { w = 6, d = 6 },
	umbrella_gold = { w = 6, d = 6 },
	crane = { w = 4.6, d = 4.6 },
} :: { [string]: { w: number, d: number } }

-- The cover pieces players fight around (replaces the 22 random blocks of the generic arena).
Layout.Cover = {
	-- avenues: abandoned traffic
	{ id = "V1", kind = "taxi", x = -9, z = -46, yaw = 78 },
	{ id = "V2", kind = "sedan_blue", x = 8, z = -64, yaw = 102 },
	{ id = "V3", kind = "van", x = -8, z = -76, yaw = 88 },
	{ id = "V4", kind = "bus", x = 58, z = 7, yaw = 4 },
	{ id = "V5", kind = "taxi", x = -60, z = -8, yaw = 176 },
	{ id = "V6", kind = "sedan_red", x = -72, z = 9, yaw = 8 },
	{ id = "V7", kind = "sedan_gray", x = 46, z = -8, yaw = 2 },
	{ id = "V8", kind = "sedan_blue", x = 7, z = 66, yaw = 95 },
	{ id = "V9", kind = "van", x = -8, z = 78, yaw = 85 },
	-- hero park (x>0, z<0)
	{ id = "P1", kind = "fountain", x = 50, z = -50, yaw = 0 },
	{ id = "P2", kind = "hedge", x = 44, z = -30, yaw = 0 },
	{ id = "P3", kind = "hedge", x = 30, z = -44, yaw = 90 },
	{ id = "P4", kind = "tree", x = 68, z = -34, yaw = 0 },
	{ id = "P5", kind = "tree", x = 38, z = -68, yaw = 0 },
	{ id = "P6", kind = "planter", x = 62, z = -44, yaw = 0 },
	{ id = "P7", kind = "planter", x = 40, z = -60, yaw = 90 },
	-- construction site (x<0, z<0)
	{ id = "C1", kind = "container_red", x = -50, z = -42, yaw = 0 },
	{ id = "C2", kind = "container_teal", x = -44, z = -62, yaw = 90 },
	{ id = "C3", kind = "crate", x = -64, z = -34, yaw = 0 },
	{ id = "C4", kind = "crate", x = -34, z = -52, yaw = 14 },
	{ id = "C5", kind = "barrier", x = -40, z = -30, yaw = 0 },
	{ id = "C6", kind = "barrier", x = -74, z = -28, yaw = 20 },
	{ id = "C7", kind = "mixer", x = -56, z = -56, yaw = 30 },
	{ id = "C8", kind = "scaffold", x = -32, z = -70, yaw = 0 },
	{ id = "C9", kind = "barrier", x = -28, z = -40, yaw = 90 },
	-- night market (x>0, z>0)
	{ id = "M1", kind = "stall_red", x = 62, z = 36, yaw = 0 },
	{ id = "M2", kind = "stall_teal", x = 60, z = 48, yaw = 0 },
	{ id = "M3", kind = "stall_gold", x = 72, z = 32, yaw = 0 },
	{ id = "M4", kind = "foodtruck", x = 48, z = 60, yaw = 0 },
	{ id = "M5", kind = "newsstand", x = 38, z = 66, yaw = 0 },
	{ id = "M6", kind = "shelter", x = 24, z = 70, yaw = 0 },
	-- aftermath car park (x<0, z>0)
	{ id = "W1", kind = "overturned", x = -48, z = 40, yaw = 30, y = 5.2, flip = true },
	{ id = "W2", kind = "taxi", x = -40, z = 66, yaw = -25 },
	{ id = "W3", kind = "barrier", x = -62, z = 40, yaw = 90 },
	{ id = "W4", kind = "barrier", x = -38, z = 54, yaw = 10 },
	{ id = "W5", kind = "barrel", x = -56, z = 52, yaw = 0 },
	{ id = "W6", kind = "rubble", x = -66, z = 30, yaw = 0 },
	{ id = "W7", kind = "dumpster", x = -48, z = 50, yaw = 0 },
} :: { Item }

-- ---------------------------------------------------------------------------------------------
-- geometry
-- ---------------------------------------------------------------------------------------------
export type Poly = { { number } } -- list of {x, z}

-- Corners of a w (local x) by d (local z) rectangle rotated like CFrame.Angles(0, rad(yaw), 0).
function Layout.footprint(x: number, z: number, w: number, d: number, yawDeg: number): Poly
	local th = math.rad(yawDeg)
	local c, s = math.cos(th), math.sin(th)
	local pts: Poly = {}
	for _, corner in ipairs({ { -w / 2, -d / 2 }, { w / 2, -d / 2 }, { w / 2, d / 2 }, { -w / 2, d / 2 } }) do
		local lx, lz = corner[1], corner[2]
		-- local +x -> (cos, -sin); local +z -> (sin, cos)
		table.insert(pts, { x + lx * c + lz * s, z - lx * s + lz * c })
	end
	return pts
end

function Layout.rect(x0: number, x1: number, z0: number, z1: number): Poly
	return { { x0, z0 }, { x1, z0 }, { x1, z1 }, { x0, z1 } }
end

local function project(poly: Poly, ax: number, az: number): (number, number)
	local lo, hi = math.huge, -math.huge
	for _, p in ipairs(poly) do
		local v = p[1] * ax + p[2] * az
		lo = math.min(lo, v)
		hi = math.max(hi, v)
	end
	return lo, hi
end

-- Separating-axis overlap test for convex polygons; `margin` is the clearance required.
function Layout.overlaps(a: Poly, b: Poly, margin: number): boolean
	for _, poly in ipairs({ a, b }) do
		for i = 1, #poly do
			local p1 = poly[i]
			local p2 = poly[i % #poly + 1]
			local ax, az = -(p2[2] - p1[2]), p2[1] - p1[1]
			local n = math.sqrt(ax * ax + az * az)
			if n > 0 then
				ax, az = ax / n, az / n
				local alo, ahi = project(a, ax, az)
				local blo, bhi = project(b, ax, az)
				if ahi + margin <= blo or bhi + margin <= alo then
					return false
				end
			end
		end
	end
	return true
end

function Layout.spawnPoints(): { { number } }
	local pts = {}
	for i = 1, 8 do
		local angle = (i - 1) / 8 * math.pi * 2
		table.insert(pts, { math.cos(angle) * Layout.SpawnRadius, math.sin(angle) * Layout.SpawnRadius })
	end
	return pts
end

function Layout.dummyPoints(): { { number } }
	local pts = {}
	for _, x in ipairs(Layout.DummyXs) do
		table.insert(pts, { x, Layout.DummyZ })
	end
	return pts
end

-- Zones that cover and decor must keep clear: plaza + its four ramps, the dummy yard, the portal
-- approach and the spawn pads.
function Layout.reserved(): { { id: string, poly: Poly } }
	local zones = {
		{ id = "plaza", poly = Layout.rect(-22, 22, -22, 22) },
		{ id = "ramp+z", poly = Layout.rect(-8, 8, 20, 36) },
		{ id = "ramp-z", poly = Layout.rect(-8, 8, -36, -20) },
		{ id = "ramp+x", poly = Layout.rect(20, 36, -8, 8) },
		{ id = "ramp-x", poly = Layout.rect(-36, -20, -8, 8) },
		{ id = "training", poly = Layout.rect(-32, 48, 24, 56) },
		{ id = "portal", poly = Layout.rect(-14, 14, 128, 160) },
	}
	for i, p in ipairs(Layout.spawnPoints()) do
		table.insert(zones, { id = "spawn" .. i, poly = Layout.rect(p[1] - 8, p[1] + 8, p[2] - 8, p[2] + 8) })
	end
	return zones
end

local function footOf(item: Item): Poly
	local k = Layout.Kinds[item.kind]
	return Layout.footprint(item.x, item.z, k.w, k.d, item.yaw)
end

Layout.footOf = footOf

-- Returns a list of problems (empty = layout is valid).
function Layout.validateCover(): { string }
	local errors: { string } = {}
	local reserved = Layout.reserved()
	for i, item in ipairs(Layout.Cover) do
		if Layout.Kinds[item.kind] == nil then
			table.insert(errors, item.id .. ": unknown kind " .. item.kind)
			continue
		end
		local r = math.sqrt(item.x * item.x + item.z * item.z)
		if r < Layout.CoverMin or r > Layout.CoverMax then
			table.insert(errors, string.format("%s: radius %.1f outside %d..%d", item.id, r, Layout.CoverMin, Layout.CoverMax))
		end
		local poly = footOf(item)
		for _, zone in ipairs(reserved) do
			if Layout.overlaps(poly, zone.poly, 0) then
				table.insert(errors, item.id .. " overlaps reserved zone " .. zone.id)
			end
		end
		for j = i + 1, #Layout.Cover do
			local other = Layout.Cover[j]
			if Layout.Kinds[other.kind] ~= nil and Layout.overlaps(poly, footOf(other), 0.3) then
				table.insert(errors, item.id .. " overlaps " .. other.id)
			end
		end
	end
	return errors
end

-- Decorative (non-cover) props. Same placement rules as the Blender scene: anything that would
-- collide with a reserved zone, cover or earlier decor is silently skipped.
function Layout.decor(): { Item }
	local placed: { Item } = {}
	local polys: { Poly } = {}
	local reserved = Layout.reserved()
	for _, c in ipairs(Layout.Cover) do
		table.insert(polys, footOf(c))
	end
	local n = 0
	local function add(kind: string, x: number, z: number, yaw: number?, y: number?, check: boolean?)
		local item: Item = { id = "D" .. n, kind = kind, x = x, z = z, yaw = yaw or 0, y = y }
		local poly = footOf(item)
		if check ~= false then
			for _, zone in ipairs(reserved) do
				if Layout.overlaps(poly, zone.poly, 0) then
					return
				end
			end
			for _, other in ipairs(polys) do
				if Layout.overlaps(poly, other, 0.3) then
					return
				end
			end
			table.insert(polys, poly)
		end
		n += 1
		table.insert(placed, item)
	end

	-- street lamps along both avenues (arms across the road)
	for _, s in ipairs({ -19, 19 }) do
		for _, z in ipairs({ -132, -108, -84, -60, -36, 36, 60, 84, 108, 132 }) do
			add("lamp", s, z, 0)
			add("lamp", z, s, 90)
		end
	end
	-- street trees between the lamps
	for _, s in ipairs({ -22, 22 }) do
		for _, z in ipairs({ -120, -96, -72, -48, 48, 72, 96, 120 }) do
			add("tree", s, z)
			add("tree", z, s)
		end
	end
	-- park
	for _, p in ipairs({ { 112, -34 }, { 122, -62 }, { 104, -100 }, { 70, -112 }, { 40, -104 }, { 122, -112 }, { 92, -50 }, { 30, -90 } }) do
		add("tree", p[1], p[2])
	end
	for _, p in ipairs({ { 50, -38.5, 0 }, { 50, -61.5, 180 }, { 35, -50, 90 }, { 65, -50, -90 } }) do
		add("bench", p[1], p[2], p[3])
	end
	for _, p in ipairs({ { 36, -36 }, { 62, -58 }, { 24, -80 }, { 24, -100 }, { 20, -34 }, { -20, -34 }, { -20, 34 } }) do
		add("bin", p[1], p[2])
	end
	-- market umbrellas
	add("umbrella_teal", 100, 44)
	add("umbrella_red", 112, 60)
	add("umbrella_gold", 94, 62)
	add("umbrella_red", 108, 30)
	add("umbrella_teal", 92, 96)
	add("umbrella_gold", 118, 100)
	-- construction site dressing
	add("container_ochre", -108, -44, 90)
	add("container_red", -108, -44, 90, 8.5, false) -- stacked on the one below
	add("container_teal", -110, -84, 0)
	add("pallets", -100, -104)
	add("pallets", -92, -110)
	add("crate", -118, -60)
	add("crane", -112, -112)
	for _, p in ipairs({ { -24, -60 }, { -24, -40 }, { -24, -90 }, { -60, -24 }, { -100, -24 }, { -24, 96 }, { -24, 120 }, { -27, 58 }, { 51, 58 } }) do
		add("cone", p[1], p[2])
	end
	-- aftermath dressing
	add("barrel", -100, 60)
	add("barrel", -96, 66)
	add("overturned", -110, 90, 70, 5.2)
	add("rubble", -122, 50)
	add("dumpster", -90, 104)
	for _, p in ipairs({ { 18, -26 }, { -18, -26 }, { -18, 26 }, { 26, 18 }, { -26, 18 }, { 26, -18 }, { -26, -18 } }) do
		add("hydrant", p[1], p[2])
	end
	return placed
end

return Layout
