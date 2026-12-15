--!nocheck
return function(T, load)
	local Inv = load("InventoryLogic")
	local Profile = load("Profile")
	local Config = load("Config")

	T.group("Inventory")

	local function fresh()
		return Profile.new()
	end

	T.test("capacity: 30 base slots, 'dupes take slots', full inventory refuses", function()
		local p = fresh()
		T.eq(Inv.capacity(p), 30)
		for i = 1, 30 do
			T.truthy(Inv.add(p, "luffy"))
		end
		T.eq(Inv.free(p), 0)
		local inst, err = Inv.add(p, "luffy")
		T.eq(inst, nil)
		T.eq(err, "Inventory is full.")
		p.extraSlots = 5
		T.truthy(Inv.add(p, "luffy"))
		T.eq(Inv.ownedCount(p, "luffy"), 31)
	end)

	T.test("unknown character ids are rejected", function()
		local inst, err = Inv.add(fresh(), "not_a_character")
		T.eq(inst, nil)
		T.eq(err, "Unknown character.")
	end)

	T.test("sell is all-or-nothing and pays by rarity", function()
		local p = fresh()
		local a = Inv.add(p, "luffy") -- rare
		local b = Inv.add(p, "sanji") -- common
		local c = Inv.add(p, "superman", { skin = "superman_golden" }) -- transcendent + skin
		c.locked = true
		local r, err = Inv.sell(p, { a.uid, c.uid })
		T.eq(r, nil, "locked blocks the whole sale")
		T.eq(Inv.used(p), 3)
		T.eq(p.coins, 0)
		c.locked = false
		r, err = Inv.sell(p, { a.uid, b.uid, c.uid })
		T.truthy(r)
		T.eq(r.count, 3)
		T.eq(r.coins, 150 + 50 + math.floor(30000 * 1.25))
		T.eq(p.coins, r.coins)
		T.eq(Inv.used(p), 0)
	end)

	T.test("cannot sell equipped, missing, duplicate-listed or in-trade characters", function()
		local p = fresh()
		local a = Inv.add(p, "luffy")
		local b = Inv.add(p, "sanji")
		p.equippedUid = a.uid
		T.eq(Inv.sell(p, { a.uid }), nil)
		T.eq(Inv.sell(p, { "c999" }), nil)
		T.eq(Inv.sell(p, { b.uid, b.uid }), nil)
		T.eq(Inv.sell(p, { b.uid }, { [b.uid] = true }), nil)
		T.eq(Inv.sell(p, {}), nil)
		local many = {}
		for i = 1, 101 do
			many[i] = "c" .. i
		end
		T.eq(Inv.sell(p, many), nil)
		T.truthy(Inv.sell(p, { b.uid }))
	end)

	T.test("auto-sell: rarity-or-below threshold and duplicates", function()
		local p = fresh()
		local rareCard = { id = "luffy", rarity = "rare" }
		local epicCard = { id = "zoro", rarity = "epic" }
		T.falsy(Inv.shouldAutoSell(p, rareCard), "off by default")
		p.settings.autoSellMaxRarity = 2 -- rare and below
		T.truthy(Inv.shouldAutoSell(p, rareCard))
		T.truthy(Inv.shouldAutoSell(p, { id = "sanji", rarity = "common" }))
		T.falsy(Inv.shouldAutoSell(p, epicCard))
		p.settings.autoSellMaxRarity = 0
		p.settings.autoSellDupes = true
		T.falsy(Inv.shouldAutoSell(p, epicCard), "first copy is kept")
		Inv.add(p, "zoro")
		T.truthy(Inv.shouldAutoSell(p, epicCard), "second copy is a duplicate")
	end)

	T.test("bulk duplicate sale keeps the best copy and spares levelled/locked/equipped", function()
		local p = fresh()
		local keep = Inv.add(p, "luffy")
		keep.level = 7
		local d1 = Inv.add(p, "luffy")
		local d2 = Inv.add(p, "luffy")
		d2.locked = true
		local d3 = Inv.add(p, "luffy")
		local equipped = Inv.add(p, "luffy")
		p.equippedUid = equipped.uid
		local single = Inv.add(p, "zoro")
		local list = Inv.duplicateUids(p, 7)
		local set = {}
		for _, u in ipairs(list) do
			set[u] = true
		end
		T.falsy(set[keep.uid])
		T.falsy(set[d2.uid], "locked spared")
		T.falsy(set[equipped.uid], "equipped spared")
		T.falsy(set[single.uid], "single copy spared")
		T.truthy(set[d1.uid])
		T.truthy(set[d3.uid])
		-- respects rarity ceiling
		T.eq(#Inv.duplicateUids(p, 1), 0, "luffy is rare, ceiling common")
	end)

	T.test("insertForeign always assigns a fresh, collision-free uid", function()
		local p = fresh()
		local mine = Inv.add(p, "luffy")
		local foreign = { uid = mine.uid, id = "zoro", level = 3, xp = 4, awakened = false, locked = true, rb = false, n = 1 }
		local placed = Inv.insertForeign(p, foreign)
		T.truthy(placed.uid ~= mine.uid)
		T.eq(Inv.used(p), 2)
		T.eq(p.chars[mine.uid].id, "luffy")
		T.eq(p.chars[placed.uid].id, "zoro")
		T.falsy(placed.locked, "lock flag does not transfer")
	end)

	T.test("sorted lists highest rarity first", function()
		local p = fresh()
		Inv.add(p, "sanji")
		Inv.add(p, "superman")
		Inv.add(p, "luffy")
		local list = Inv.sorted(p)
		T.eq(list[1].id, "superman")
		T.eq(list[3].id, "sanji")
	end)
end
