--!nocheck
return function(T, load, Harness)
	local Layout = load("MetropolisLayout")
	local Worlds = load("Worlds")
	local Assets = load("MetropolisAssets")

	T.group("Metropolis layout (art/metropolis concept)")

	T.test("every cover piece sits in the 28..80 radius band, off the reserved zones, with no overlaps", function()
		local errors = Layout.validateCover()
		T.eq(#errors, 0, table.concat(errors, "; "))
	end)

	T.test("the concept has more cover than the old 22 random blocks", function()
		T.truthy(#Layout.Cover >= 30, "cover count " .. #Layout.Cover)
	end)

	T.test("layout constants match the game (arena, platform, spawn ring, portal, dummies)", function()
		T.eq(Layout.Half * 2, Worlds.WorldSize)
		T.eq(Layout.SpawnRadius, 115)
		T.eq(Layout.PlazaHalf * 2, 40)
		T.eq(Layout.PlazaHeight, 3)
		T.truthy(math.abs(Layout.Edge + 13.2 - Layout.PortalZ) < 1e-6, "gate frame sits on the portal plane z=154")
		T.eq(#Layout.dummyPoints(), 4)
		T.eq(Layout.dummyPoints()[1][1], -15)
		T.eq(Layout.dummyPoints()[4][1], 30)
		T.eq(Layout.dummyPoints()[1][2], 40)
		T.eq(#Layout.spawnPoints(), 8)
	end)

	T.test("perimeter ring tiles exactly into whole facade bays up to the arena wall", function()
		T.truthy(math.abs((Layout.Half - Layout.Edge) - 6 * Layout.Bay) < 1e-6, "building depth = 6 bays")
		T.truthy(math.abs((Layout.Edge - Layout.GateHalf) - 35 * Layout.Bay) < 1e-6, "run = 35 bays")
	end)

	T.test("footprint rotates like CFrame.Angles(0, rad(yaw), 0)", function()
		local p = Layout.footprint(0, 0, 10, 4, 0)
		T.eq(p[1][1], -5)
		T.eq(p[3][2], 2)
		local q = Layout.footprint(0, 0, 10, 4, 90)
		local maxX, maxZ = 0, 0
		for _, pt in ipairs(q) do
			maxX = math.max(maxX, math.abs(pt[1]))
			maxZ = math.max(maxZ, math.abs(pt[2]))
		end
		T.truthy(math.abs(maxX - 2) < 1e-9 and math.abs(maxZ - 5) < 1e-9, "90 degrees swaps the extents")
		-- the extents alone would also pass for a rotation the wrong way round, so check one corner:
		-- at 90 degrees local +x points to world -z, so local (5, -2) lands on (-2, -5)
		T.near(q[2][1], -2, 1e-9, "corner x")
		T.near(q[2][2], -5, 1e-9, "corner z")
	end)

	T.test("overlaps() is true for intersecting or closer-than-margin rects, false once the gap reaches the margin", function()
		local a = Layout.rect(0, 10, 0, 10)
		T.truthy(Layout.overlaps(a, Layout.rect(5, 15, 5, 15), 0), "intersecting")
		T.falsy(Layout.overlaps(a, Layout.rect(10, 20, 0, 10), 0), "shared edge, no margin")
		T.falsy(Layout.overlaps(a, Layout.rect(10.5, 20, 0, 10), 0), "0.5 apart, no margin")
		T.truthy(Layout.overlaps(a, Layout.rect(10.2, 20, 0, 10), 0.5), "0.2 apart, 0.5 margin")
		T.falsy(Layout.overlaps(a, Layout.rect(10.5, 20, 0, 10), 0.5), "0.5 apart, 0.5 margin")
	end)

	T.test("dummy yard, spawn pads, plaza ramps and portal approach stay clear of cover and decor", function()
		local zones = Layout.reserved()
		local items = {}
		for _, c in ipairs(Layout.Cover) do
			table.insert(items, c)
		end
		for _, d in ipairs(Layout.decor()) do
			if d.y == nil or d.y < 8 then
				table.insert(items, d)
			end
		end
		for _, it in ipairs(items) do
			local poly = Layout.footOf(it)
			for _, z in ipairs(zones) do
				T.falsy(Layout.overlaps(poly, z.poly, 0), it.id .. " (" .. it.kind .. ") overlaps " .. z.id)
			end
		end
	end)

	T.test("decor uses only known prop kinds and is non-empty", function()
		local decor = Layout.decor()
		T.truthy(#decor > 60, "decor count " .. #decor)
		for _, d in ipairs(decor) do
			T.truthy(Layout.Kinds[d.kind] ~= nil, "unknown kind " .. tostring(d.kind))
		end
	end)

	T.group("Metropolis texture ids")

	-- studs per tile, from make_materials() in art/metropolis/build_metropolis.py
	local TILES = {
		facade_stone = { 25.6, 32 },
		facade_glass = { 25.6, 32 },
		facade_brick = { 25.6, 32 },
		asphalt = { 24, 24 },
		sidewalk = { 32, 32 },
		concrete = { 20, 20 },
		grass = { 16, 16 },
		roof = { 16, 16 },
		medallion = { 34, 34 },
		training_pad = { 64, 16 },
		spawn_ring = { 10, 10 },
		wood_crate = { 6, 6 },
		container_red = { 10, 8.5 },
		container_teal = { 10, 8.5 },
		container_ochre = { 10, 8.5 },
		awning_red = { 8, 8 },
		awning_teal = { 8, 8 },
		awning_gold = { 8, 8 },
	}

	-- Assets.get with a temporary id; puts the real one back so this does not depend on what is uploaded.
	local function getWith(name, id)
		local saved = Assets.Ids[name]
		Assets.Ids[name] = id
		local result = Assets.get(name)
		Assets.Ids[name] = saved
		return result
	end

	T.test("every texture has an id slot and a tile size, and there are no others", function()
		for name in pairs(TILES) do
			T.eq(type(Assets.Ids[name]), "string", name .. " id slot")
			local tile = Assets.Tiles[name]
			T.truthy(tile ~= nil and tile.u > 0 and tile.v > 0, name .. " needs a positive tile size")
		end
		for name in pairs(Assets.Ids) do
			T.truthy(TILES[name] ~= nil, "unexpected id slot " .. name)
		end
		for name in pairs(Assets.Tiles) do
			T.truthy(TILES[name] ~= nil, "unexpected tile size " .. name)
		end
	end)

	T.test("ids pasted into MetropolisAssets are either empty or usable", function()
		for name, id in pairs(Assets.Ids) do
			T.truthy(id == "" or Assets.normalizeId(id) ~= nil, name .. " is not an asset id: " .. tostring(id))
		end
	end)

	T.test("get() returns the normalised id with the concept's studs per tile", function()
		for name, size in pairs(TILES) do
			local tex = getWith(name, "1234567890")
			T.truthy(tex ~= nil, name .. " with an id")
			T.eq(tex.id, "rbxassetid://1234567890", name)
			T.eq(tex.u, size[1], name .. " u")
			T.eq(tex.v, size[2], name .. " v")
		end
	end)

	T.test("get() is nil for an empty id, a garbage id and an unknown name", function()
		for name in pairs(TILES) do
			T.eq(getWith(name, ""), nil, name)
		end
		T.eq(getWith("asphalt", "todo"), nil)
		T.eq(Assets.get("no_such_texture"), nil)
	end)

	T.test("normalizeId accepts bare ids, rbxassetid:// and roblox.com asset links", function()
		for _, raw in ipairs({
			"123456789012345",
			"  123456789012345\n",
			"000123456789012345",
			"rbxassetid://123456789012345",
			"RBXASSETID://123456789012345",
			"http://www.roblox.com/asset/?id=123456789012345",
			"https://www.roblox.com/asset/?version=1&id=123456789012345&x=2",
			"https://assetdelivery.roblox.com/v1/asset/?id=123456789012345",
			"https://www.roblox.com/library/123456789012345/Asphalt",
			"https://create.roblox.com/store/asset/123456789012345",
			"https://create.roblox.com/dashboard/creations/store/123456789012345/configure",
			123456789012345, -- pasted without quotes
		}) do
			T.eq(Assets.normalizeId(raw), "rbxassetid://123456789012345", tostring(raw))
		end
	end)

	T.test("normalizeId gives nil for anything that is not an asset id", function()
		for _, raw in ipairs({
			"",
			"   ",
			"0",
			"000",
			"-5",
			"12.5",
			"1e9",
			"12 34",
			"123abc",
			"asphalt.png",
			"rbxassetid://",
			"rbxassetid://abc",
			"rbxassetid://123abc",
			"rbxasset://textures/face.png",
			"https://example.com/asset/?id=123",
			"https://notroblox.com/asset/?id=123",
			"https://www.roblox.com/asset/?id=",
			"https://www.roblox.com/asset/?id=123abc",
			"https://www.roblox.com/users/123/profile",
			0,
			-5,
			12.5,
			true,
			{},
		}) do
			T.eq(Assets.normalizeId(raw), nil, tostring(raw))
		end
		T.eq(Assets.normalizeId(nil), nil)
	end)
end
