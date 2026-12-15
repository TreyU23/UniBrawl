--!nocheck
return function(T, load, Harness)
	local Roster = load("Roster")
	local Rarity = load("Rarity")
	local Packs = load("Packs")
	local PackLogic = load("PackLogic")
	local Luck = load("Luck")
	local Config = load("Config")

	local pool = Roster.buildPool()
	local function rng(seed)
		return Harness.Random.new(seed)
	end

	T.group("Pack odds")

	T.test("outline weights are stored exactly as written (they do NOT sum to 100)", function()
		local function sum(t)
			local s = 0
			for _, v in pairs(t) do
				s += v
			end
			return s
		end
		T.near(sum(Packs.Weights.common), 92.7, 1e-9)
		T.near(sum(Packs.Weights.rare), 83, 1e-9)
		T.near(sum(Packs.Weights.legendary), 75, 1e-9)
	end)

	T.test("displayed odds are normalized to exactly 100%", function()
		for _, id in ipairs(Packs.ShopOrder) do
			for _, luck in ipairs({ 1, 1.2, 1.5, 2 }) do
				local odds = PackLogic.odds(Packs.baseWeights(Packs.Defs[id]), luck, pool)
				local s = 0
				for _, v in pairs(odds) do
					s += v
				end
				T.near(s, 100, 1e-9, id .. " luck " .. luck)
			end
		end
	end)

	T.test("common pack: 50/92.7 of pulls are common", function()
		local odds = PackLogic.odds(Packs.Weights.common, 1, pool)
		T.near(odds.common, 50 / 92.7 * 100, 1e-9)
		T.eq(odds.celestial, 0)
		T.eq(odds.transcendent, 0)
	end)

	T.test("legendary pack never drops below legendary", function()
		local odds = PackLogic.odds(Packs.Weights.legendary, 1, pool)
		T.eq(odds.common, 0)
		T.eq(odds.rare, 0)
		T.eq(odds.epic, 0)
		T.near(odds.legendary, 45 / 75 * 100, 1e-9)
		T.near(odds.transcendent, 3 / 75 * 100, 1e-9)
	end)

	T.test("luck raises epic-and-above chances and lowers common", function()
		local base = PackLogic.odds(Packs.Weights.rare, 1, pool)
		local lucky = PackLogic.odds(Packs.Weights.rare, 2, pool)
		T.truthy(lucky.epic > base.epic)
		T.truthy(lucky.transcendent > base.transcendent)
		T.truthy(lucky.common < base.common)
		T.truthy(lucky.rare < base.rare)
	end)

	T.test("rolled frequencies match the displayed odds (200k rolls)", function()
		local r = rng(777)
		local pack = Packs.Defs.rare
		local counts = {}
		local n = 200000
		local weights = PackLogic.effectiveWeights(Packs.baseWeights(pack), 1, pool)
		for _ = 1, n do
			local rid = PackLogic.rollRarity(weights, r)
			counts[rid] = (counts[rid] or 0) + 1
		end
		local odds = PackLogic.odds(Packs.baseWeights(pack), 1, pool)
		for _, rid in ipairs(Rarity.Ids) do
			local got = (counts[rid] or 0) / n * 100
			local tol = math.max(0.25, odds[rid] * 0.06)
			T.near(got, odds[rid], tol, rid)
		end
	end)

	T.test("no arbitrage: expected sell value stays under the pack price even at 2x luck", function()
		for _, id in ipairs(Packs.ShopOrder) do
			local pack = Packs.Defs[id]
			for _, tier in ipairs(Luck.Tiers) do
				local ev = PackLogic.expectedSellValue(pack, tier.mult, pool)
				T.truthy(ev < pack.coins * 0.95, string.format("%s at %.1fx luck: EV %.0f vs price %d", id, tier.mult, ev, pack.coins))
			end
		end
		T.truthy(Config.Coins.SellValues.transcendent < Config.Coins.TranscendentSelectPrice, "select price > refund")
	end)

	T.group("Opening, choosing and pity")

	T.test("opening yields 5 valid cards", function()
		local o = PackLogic.roll({ pack = Packs.Defs.common, pool = pool, luck = 1, pityCount = 0, rng = rng(1) })
		T.eq(#o.cards, 5)
		for _, c in ipairs(o.cards) do
			T.truthy(Roster.Chars[c.id])
			T.eq(Roster.Chars[c.id].rarity, c.rarity)
			if c.skin then
				T.eq(Roster.Skins[c.skin].charId, c.id)
			end
		end
		T.eq(o.pitySlot, nil)
	end)

	T.test("pity triggers on the 50th legendary pack and always gives a transcendent", function()
		local pack = Packs.Defs.legendary
		for seed = 1, 200 do
			local o = PackLogic.roll({ pack = pack, pool = pool, luck = 1, pityCount = 49, rng = rng(seed) })
			T.truthy(o.pitySlot ~= nil, "pity slot set")
			local before = {}
			for i, c in ipairs(o.cards) do
				before[i] = c.id .. ":" .. tostring(c.skin)
			end
			local idx = (seed % 5) + 1
			local got, finalCards = PackLogic.choose(o, idx)
			T.eq(got.rarity, "transcendent", "received rarity")
			T.eq(PackLogic.nextPity(pack.pity, 49, got), 0)
			-- the multiset of revealed cards is unchanged
			local after = {}
			for i, c in ipairs(finalCards) do
				after[#after + 1] = c.id .. ":" .. tostring(c.skin)
			end
			table.sort(before)
			table.sort(after)
			for i = 1, 5 do
				T.eq(after[i], before[i], "revealed set changed")
			end
		end
	end)

	T.test("no pity before the threshold", function()
		local o = PackLogic.roll({ pack = Packs.Defs.legendary, pool = pool, luck = 1, pityCount = 48, rng = rng(5) })
		T.eq(o.pitySlot, nil)
		T.falsy(PackLogic.pityTriggered(Packs.Defs.legendary.pity, 48))
		T.truthy(PackLogic.pityTriggered(Packs.Defs.legendary.pity, 49))
	end)

	T.test("rare pack pity is celestial at 90", function()
		local pack = Packs.Defs.rare
		T.eq(pack.pity.threshold, 90)
		T.eq(pack.pity.target, "celestial")
		local o = PackLogic.roll({ pack = pack, pool = pool, luck = 1, pityCount = 89, rng = rng(9) })
		T.truthy(o.pitySlot ~= nil)
		local got = PackLogic.choose(o, 1)
		T.truthy(Rarity.index(got.rarity) >= Rarity.index("celestial"))
	end)

	T.test("choosing twice cannot reroll or re-swap", function()
		local o = PackLogic.roll({ pack = Packs.Defs.legendary, pool = pool, luck = 1, pityCount = 49, rng = rng(3) })
		local first = PackLogic.choose(o, 2)
		local second = PackLogic.choose(o, 2)
		T.eq(first.id, second.id)
	end)

	T.test("pity counter semantics: grows on a miss, resets on a hit", function()
		local pity = Packs.Defs.legendary.pity
		T.eq(PackLogic.nextPity(pity, 10, { id = "x", rarity = "legendary" }), 11)
		T.eq(PackLogic.nextPity(pity, 10, { id = "x", rarity = "celestial" }), 11)
		T.eq(PackLogic.nextPity(pity, 10, { id = "x", rarity = "transcendent" }), 0)
		T.eq(PackLogic.nextPity(nil, 10, { id = "x", rarity = "transcendent" }), 10)
	end)

	T.test("simulation: never more than 50 legendary packs between transcendents", function()
		local r = rng(2024)
		local pack = Packs.Defs.legendary
		local counter, gap, worst = 0, 0, 0
		for _ = 1, 20000 do
			local o = PackLogic.roll({ pack = pack, pool = pool, luck = 1, pityCount = counter, rng = r })
			local got = PackLogic.choose(o, r:NextInteger(1, 5))
			gap += 1
			counter = PackLogic.nextPity(pack.pity, counter, got)
			if got.rarity == "transcendent" then
				worst = math.max(worst, gap)
				gap = 0
			end
		end
		T.truthy(worst <= 50, "worst gap " .. worst)
	end)

	T.test("event packs restrict to event IPs and have no pity", function()
		local Events = load("Events")
		local ev = Events.Defs.big_three
		local evPool = Roster.buildPool({ ips = ev.ips })
		local pack = Packs.Defs[ev.prizePack]
		T.eq(pack.pity, nil)
		local r = rng(11)
		for _ = 1, 300 do
			local o = PackLogic.roll({ pack = pack, pool = evPool, luck = 1, pityCount = 0, rng = r })
			for _, c in ipairs(o.cards) do
				local ip = Roster.Chars[c.id].ip
				T.truthy(ip == "naruto" or ip == "onepiece" or ip == "bleach", c.id)
				T.truthy(c.id ~= "itachi", "locked character leaked into event pack")
			end
		end
	end)

	T.test("locked event characters never drop from normal packs", function()
		local r = rng(31)
		for _ = 1, 3000 do
			local o = PackLogic.roll({ pack = Packs.Defs.legendary, pool = pool, luck = 2, pityCount = 49, rng = r })
			for _, c in ipairs(o.cards) do
				T.falsy(Roster.Chars[c.id].eventLock, c.id .. " leaked")
			end
		end
	end)
end
