--!nocheck
return function(T, load)
	local Economy = load("Economy")
	local Config = load("Config")
	local Worlds = load("Worlds")

	T.group("Economy")

	local DAY = 86400
	-- day 0 = Thu 1970-01-01. Day 4 = Mon, 5 = Tue ... 8 = Fri, 9 = Sat, 10 = Sun.
	T.test("weekday index (Mon=0) is correct for known dates", function()
		T.eq(Economy.weekdayIndex(0), 3) -- Thursday
		T.eq(Economy.weekdayIndex(4 * DAY), 0) -- Monday
		T.eq(Economy.weekdayIndex(9 * DAY), 5) -- Saturday
		T.eq(Economy.weekdayIndex(10 * DAY + 86399), 6) -- Sunday last second
		T.eq(Economy.weekdayIndex(11 * DAY), 0) -- Monday again
		-- 2026-12-15 is a Tuesday: 20802 days since the epoch
		T.eq(Economy.weekdayIndex(20802 * DAY), 1)
	end)

	T.test("weekends: kills pay 5x (500), weekdays 100; assists always 50", function()
		T.eq(Economy.killCoins(0), 100)
		T.eq(Economy.killCoins(9 * DAY), 500)
		T.eq(Economy.killCoins(10 * DAY), 500)
		T.eq(Economy.killCoins(11 * DAY), 100)
		T.eq(Economy.assistCoins(9 * DAY), 50)
		T.eq(Economy.assistCoins(0), 50)
	end)

	T.test("AFK: weekdays 1.5x, weekend 1x", function()
		T.eq(Economy.afkMultiplier(4 * DAY), 1.5)
		T.eq(Economy.afkMultiplier(8 * DAY), 1.5)
		T.eq(Economy.afkMultiplier(9 * DAY), 1)
		T.eq(Economy.afkMultiplier(10 * DAY), 1)
	end)

	T.test("AFK tiers: 5 -> 10 (5000) -> 15 (15000) -> 20 (30000)", function()
		T.eq(Economy.afkRate(1), 5)
		T.eq(Economy.afkRate(2), 10)
		T.eq(Economy.afkRate(3), 15)
		T.eq(Economy.afkRate(4), 20)
		T.eq(Economy.afkUpgradeCost(1), 5000)
		T.eq(Economy.afkUpgradeCost(2), 15000)
		T.eq(Economy.afkUpgradeCost(3), 30000)
		T.eq(Economy.afkUpgradeCost(4), nil)
		T.eq(Economy.afkMaxTier(), 4)
	end)

	T.test("week key changes exactly on Monday 00:00 UTC", function()
		T.eq(Economy.weekKey(4 * DAY), 4)
		T.eq(Economy.weekKey(10 * DAY + 86399), 4)
		T.eq(Economy.weekKey(11 * DAY), 11)
		T.eq(Economy.weekKey(0), -3)
	end)

	T.test("sell values and skin bonus", function()
		T.eq(Economy.sellValue("common", false), Config.Coins.SellValues.common)
		T.eq(Economy.sellValue("rare", true), math.floor(Config.Coins.SellValues.rare * 1.25))
		T.eq(Economy.sellValue("nonsense", false), 0)
	end)

	T.test("slot prices rise and cap matches max extra slots", function()
		T.eq(Economy.slotPrice(0), 20000)
		T.eq(Economy.slotPrice(3), 50000)
		T.eq(Economy.maxSlotPurchases() * Config.Inventory.SlotsPerPurchase, Config.Inventory.MaxExtraSlots)
	end)

	T.test("xp and levels: cap at 20", function()
		local level, xp, gained = Economy.addXp(1, 0, 100)
		T.eq(level, 2)
		T.eq(xp, 0)
		T.eq(gained, 1)
		level, xp, gained = Economy.addXp(1, 0, 1000000)
		T.eq(level, 20)
		T.eq(xp, 0)
		level, xp, gained = Economy.addXp(20, 0, 500)
		T.eq(level, 20)
		T.eq(gained, 0)
		level, xp, gained = Economy.addXp(5, 10, 0)
		T.eq(level, 5)
		T.eq(xp, 10)
	end)

	T.group("Worlds and ranks")

	T.test("seven worlds in the outline's order", function()
		T.eq(#Worlds.List, 7)
		T.eq(Worlds.List[1].realName, "Metropolis")
		T.eq(Worlds.List[2].realName, "Minecraft World")
		T.eq(Worlds.List[3].realName, "The ring")
		T.eq(Worlds.List[4].realName, "Mustafar")
		T.eq(Worlds.List[5].realName, "Mars")
		T.eq(Worlds.List[6].realName, "Marineford")
		T.eq(Worlds.List[7].realName, "BattleWorld")
	end)

	T.test("rank gates: higher worlds need higher rank and better packs", function()
		T.truthy(Worlds.canEnter(0, Worlds.List[1]))
		T.falsy(Worlds.canEnter(0, Worlds.List[2]))
		T.truthy(Worlds.canEnter(250, Worlds.List[2]))
		T.falsy(Worlds.canEnter(799, Worlds.List[3]))
		T.truthy(Worlds.canEnter(16000, Worlds.List[7]))
		local order = { common = 1, rare = 2, legendary = 3 }
		for i = 2, 7 do
			T.truthy(Worlds.List[i].rank > Worlds.List[i - 1].rank)
			T.truthy(order[Worlds.List[i].dropPack] >= order[Worlds.List[i - 1].dropPack])
		end
	end)

	T.test("geometry helpers", function()
		T.truthy(Worlds.inLobby(0, 5, 0))
		T.falsy(Worlds.inLobby(500, 5, 0))
		T.falsy(Worlds.inLobby(0, 500, 0))
		T.truthy(Worlds.inAfkZone(Worlds.AfkZone.x, 3, Worlds.AfkZone.z))
		T.falsy(Worlds.inAfkZone(0, 3, 0))
		T.eq(Worlds.worldIndexAt(3000, 10), 3)
		T.eq(Worlds.worldIndexAt(500, 0), nil)
		-- the AFK zone lies inside the lobby (safe zone)
		T.truthy(Worlds.inLobby(Worlds.AfkZone.x, 3, Worlds.AfkZone.z))
	end)

	T.test("no world portal overlaps the AFK pad (same placement maths as WorldService)", function()
		local radius = Worlds.Lobby.size / 2 - 30
		local half = Worlds.AfkZone.size / 2 + 8 -- portals are ~9 wide: keep a margin
		for _, w in ipairs(Worlds.List) do
			local angle = (w.index - 1) / #Worlds.List * math.pi * 2
			local px, pz = math.cos(angle) * radius, math.sin(angle) * radius
			local inside = math.abs(px - Worlds.AfkZone.x) <= half and math.abs(pz - Worlds.AfkZone.z) <= half
			T.falsy(inside, "portal " .. w.id .. " overlaps the AFK pad")
			T.truthy(Worlds.inLobby(px, 6, pz), "portal " .. w.id .. " inside the lobby")
		end
	end)
end
