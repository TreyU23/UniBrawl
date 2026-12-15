--!nocheck
return function(T, load, Harness)
	local Luck = load("Luck")
	local Profile = load("Profile")
	local Stats = load("Stats")
	local Snapshot = load("Snapshot")
	local Inv = load("InventoryLogic")
	local Util = load("Util")
	local Config = load("Config")
	local Abilities = load("Abilities")
	local Roster = load("Roster")

	T.group("Luck potions")

	T.test("same potion stacks time; different potion is refused while active", function()
		local s = Luck.newState()
		Luck.add(s, "x2", 3)
		Luck.add(s, "x1_5", 1)
		T.eq(Luck.currentMultiplier(s), 1)
		T.truthy(Luck.activate(s, "x2"))
		T.eq(s.remaining, Config.Luck.DurationSeconds)
		T.truthy(Luck.activate(s, "x2"))
		T.eq(s.remaining, Config.Luck.DurationSeconds * 2)
		T.eq(Luck.currentMultiplier(s), 2)
		local ok, err = Luck.activate(s, "x1_5")
		T.falsy(ok)
		T.eq(s.owned.x1_5, 1, "refused potion is not consumed")
		T.eq(s.owned.x2, 1)
	end)

	T.test("potion expires and then another tier can be used", function()
		local s = Luck.newState()
		Luck.add(s, "x2", 1)
		Luck.add(s, "x1_2", 1)
		Luck.activate(s, "x2")
		T.falsy(Luck.tick(s, 100))
		T.truthy(Luck.tick(s, Config.Luck.DurationSeconds))
		T.eq(Luck.currentMultiplier(s), 1)
		T.truthy(Luck.activate(s, "x1_2"))
		T.eq(Luck.currentMultiplier(s), 1.2)
	end)

	T.test("cannot activate what you do not own, or unknown tiers", function()
		local s = Luck.newState()
		T.falsy(Luck.activate(s, "x2"))
		T.falsy(Luck.activate(s, "x99"))
	end)

	T.test("stack cap", function()
		local s = Luck.newState()
		Luck.add(s, "x2", 100)
		local n = 0
		while Luck.activate(s, "x2") do
			n += 1
		end
		T.eq(n, Config.Luck.MaxStackedSeconds / Config.Luck.DurationSeconds)
	end)

	T.group("Profile")

	T.test("new profile is complete and JSON friendly", function()
		local p = Profile.new()
		T.eq(p.coins, 0)
		T.eq(p.pity.legendary, 0)
		T.eq(p.afkTier, 1)
		T.eq(p.settings.autoRipPack, "common")
	end)

	T.test("reconcile repairs corrupted data and fills new fields", function()
		local raw = {
			coins = -50,
			sp = "lots",
			afkTier = 99,
			extraSlots = 99999,
			chars = {
				c1 = { id = "luffy", level = 500, xp = -4, n = 7 },
				c2 = "garbage",
				c3 = { level = 2 },
			},
			equippedUid = "c404",
			packs = { common = 3.7, rare = -1 },
			packsPaid = { common = 10 },
			settings = { autoSellMaxRarity = 42 },
		}
		local p = Profile.reconcile(raw)
		T.eq(p.coins, 0)
		T.eq(p.sp, 0)
		T.eq(p.afkTier, 4)
		T.eq(p.extraSlots, Config.Inventory.MaxExtraSlots)
		T.truthy(p.chars.c1)
		T.eq(p.chars.c1.level, 20)
		T.eq(p.chars.c1.xp, 0)
		T.eq(p.chars.c2, nil)
		T.eq(p.chars.c3, nil)
		T.eq(p.equippedUid, nil)
		T.eq(p.packs.common, 3)
		T.eq(p.packs.rare, 0)
		T.eq(p.packsPaid.common, 3, "paid packs can never exceed total packs")
		T.eq(p.settings.autoSellMaxRarity, 7)
		T.truthy(p.nextN > 7, "serial counter moved past existing characters")
		T.truthy(p.quests and p.flags and p.potions and p.events)
		local q = Profile.reconcile(nil)
		T.eq(q.coins, 0)
	end)

	T.test("reconcile keeps valid saved data untouched", function()
		local p = Profile.new()
		p.coins = 1234
		Inv.add(p, "luffy")
		p.quests.daily = { { id = "d_kill_5", p = 2, claimed = false } }
		local copy = Util.deepCopy(p)
		local r = Profile.reconcile(copy)
		T.eq(r.coins, 1234)
		T.eq(Inv.used(r), 1)
		T.eq(#r.quests.daily, 1)
		T.eq(r.quests.daily[1].p, 2)
	end)

	T.group("Snapshot / stats / abilities")

	T.test("snapshot groups", function()
		local p = Profile.new()
		p.coins = 77
		Inv.add(p, "luffy")
		local s = Snapshot.build(p)
		T.eq(s.coins, 77)
		T.eq(s.slots.used, 1)
		T.eq(s.slots.max, 30)
		T.eq(s.rank, 1)
		T.eq(s.equippedUid, "")
		local partial = Snapshot.build(p, { "wallet" })
		T.eq(partial.coins, 77)
		T.eq(partial.chars, nil)
		-- snapshot is a copy, not a live reference
		s.chars.c1.level = 99
		T.eq(p.chars.c1.level, 1)
	end)

	T.test("stats scale monotonically with rarity and level", function()
		local prev = 0
		for _, rid in ipairs({ "common", "rare", "epic", "legendary", "mythic", "celestial", "transcendent" }) do
			local d = Stats.damageMultiplier(rid, 1)
			T.truthy(d > prev)
			prev = d
		end
		T.truthy(Stats.maxHealth("common", 20) > Stats.maxHealth("common", 1))
		T.truthy(Stats.maxHealth("transcendent", 1) > Stats.maxHealth("common", 1))
		T.eq(Stats.maxHealth("common", 1), Config.Combat.BaseHealth)
		T.truthy(Stats.AwakenFinal.damage > Stats.AwakenBase.damage)
		T.truthy(Stats.AwakenFinal.cooldown < Stats.AwakenBase.cooldown)
	end)

	T.test("passives behave as described", function()
		local r = Harness.Random.new(5)
		local ctx = { victimHealthFraction = 0.2, attackerHealthFraction = 0.2 }
		T.eq(Stats.outgoingMultiplier("executioner", ctx, r), 1.2)
		T.eq(Stats.outgoingMultiplier("fury", ctx, r), 1.15)
		T.eq(Stats.outgoingMultiplier("guardian", ctx, r), 1)
		T.eq(Stats.outgoingMultiplier("executioner", { victimHealthFraction = 0.9, attackerHealthFraction = 1 }, r), 1)
		T.eq(Stats.incomingMultiplier("guardian"), 0.88)
		T.eq(Stats.incomingMultiplier("crit"), 1)
		T.near(Stats.lifesteal("lifesteal", 100), 8, 1e-9)
		T.eq(Stats.lifesteal("crit", 100), 0)
		T.eq(Stats.ultGainMultiplier("charge"), 1.3)
		local crits = 0
		for _ = 1, 20000 do
			if Stats.outgoingMultiplier("crit", ctx, r) > 1 then
				crits += 1
			end
		end
		T.near(crits / 20000, 0.10, 0.015)
	end)

	T.test("cooldowns match the outline: Q 7s, E 10s, R 13s, F 18s, G = 100% ult", function()
		T.eq(Abilities.baseCooldown("Q"), 7)
		T.eq(Abilities.baseCooldown("E"), 10)
		T.eq(Abilities.baseCooldown("R"), 13)
		T.eq(Abilities.baseCooldown("F"), 18)
		T.eq(Config.Combat.UltMax, 100)
		T.truthy(Abilities.isSlot("G"))
		T.falsy(Abilities.isSlot("Z"))
		T.falsy(Abilities.isSlot(5))
		T.eq(Abilities.displayName(Roster.Chars.luffy, "Q"), "Wind Rush")
	end)

	T.group("Util")

	T.test("number/time formatting", function()
		T.eq(Util.formatNumber(0), "0")
		T.eq(Util.formatNumber(1234567), "1,234,567")
		T.eq(Util.formatNumber(999), "999")
		T.eq(Util.formatTime(65), "1:05")
		T.eq(Util.formatTime(3725), "1:02:05")
	end)

	T.test("seeded shuffle is deterministic and a permutation", function()
		local list = { "a", "b", "c", "d", "e", "f", "g" }
		local x = Util.seededShuffle(list, 123)
		local y = Util.seededShuffle(list, 123)
		for i = 1, #list do
			T.eq(x[i], y[i])
		end
		table.sort(x)
		for i = 1, #list do
			T.eq(x[i], list[i])
		end
	end)

	T.test("weighted pick never returns zero-weight keys", function()
		local r = Harness.Random.new(1)
		for _ = 1, 2000 do
			local k = Util.weightedPick({ "a", "b", "c" }, { a = 0, b = 1, c = 0 }, r)
			T.eq(k, "b")
		end
		T.eq(Util.weightedPick({ "a" }, { a = 0 }, r), nil)
	end)
end
