--!nocheck
return function(T, load)
	local Roster = load("Roster")
	local Rarity = load("Rarity")
	local Abilities = load("Abilities")
	local Stats = load("Stats")
	local Events = load("Events")
	local Packs = load("Packs")

	T.group("Roster data")

	T.test("120 characters parsed from the outline", function()
		T.eq(#Roster.Order, 120)
	end)

	T.test("ids unique and all fields valid", function()
		local seen = {}
		for _, id in ipairs(Roster.Order) do
			T.falsy(seen[id], "duplicate id " .. id)
			seen[id] = true
			local d = Roster.Chars[id]
			T.truthy(Rarity.isValid(d.rarity), id .. " rarity")
			T.truthy(Roster.IPs[d.ip], id .. " ip " .. d.ip)
			T.truthy(Abilities.Kits[d.kit], id .. " kit " .. d.kit)
			T.truthy(Roster.Elements[d.element], id .. " element " .. d.element)
			T.truthy(d.name ~= "" and d.realName ~= "", id .. " names")
			if d.passive then
				T.truthy(Stats.Passives[d.passive], id .. " passive")
			end
		end
	end)

	T.test("every kit has a valid passive and 5 specs", function()
		for kitId, kit in pairs(Abilities.Kits) do
			T.truthy(Stats.Passives[kit.passive], kitId .. " passive")
			for _, slot in ipairs(Abilities.Slots) do
				local s = kit[slot]
				T.truthy(s, kitId .. " missing " .. slot)
				T.truthy(s.name and s.archetype, kitId .. " " .. slot .. " spec")
				if s.archetype == "projectile" then
					T.truthy(s.speed and s.range and s.radius, kitId .. " " .. slot .. " projectile fields")
				elseif s.archetype == "dash" then
					T.truthy(s.speed and s.range and s.radius, kitId .. " " .. slot .. " dash fields")
				elseif s.archetype == "burst" then
					T.truthy(s.radius, kitId .. " " .. slot .. " burst radius")
				elseif s.archetype == "blast" then
					T.truthy(s.range and s.radius and s.delay, kitId .. " " .. slot .. " blast fields")
				elseif s.archetype == "beam" then
					T.truthy(s.range and s.width and s.duration and s.tick, kitId .. " " .. slot .. " beam fields")
				elseif s.archetype == "strike" then
					T.truthy(s.range and s.angle, kitId .. " " .. slot .. " strike fields")
				elseif s.archetype == "buff" then
					T.truthy(s.buff and s.buff.kind and s.buff.amount and s.buff.seconds, kitId .. " " .. slot .. " buff")
				else
					error("unknown archetype " .. tostring(s.archetype))
				end
			end
		end
	end)

	T.test("starters are exactly Luffy, Batman, Spiderman, Naruto, Ichigo", function()
		local want = { luffy = true, batman = true, spiderman = true, naruto = true, ichigo = true }
		T.eq(#Roster.Starters, 5)
		for _, id in ipairs(Roster.Starters) do
			T.truthy(want[id], "unexpected starter " .. id)
		end
	end)

	T.test("parody names from the outline are used", function()
		T.eq(Roster.Chars.ironman.name, "Tin man")
		T.eq(Roster.Chars.batman.name, "Dark vigilant")
		T.eq(Roster.Chars.luffy.name, "Loffy")
		T.eq(Roster.Chars.miku.name, "Blue Diva")
		T.eq(Roster.Chars.luigi.name, "Green brother")
		T.falsy(Roster.Chars.ironman.standIn)
		T.truthy(Roster.Chars.jotaro.standIn)
	end)

	T.test("event-locked characters exist, are transcendent, and are excluded from the pool", function()
		for _, ev in pairs(Events.Defs) do
			local def = Roster.Chars[ev.lockedChar]
			T.truthy(def, "locked char " .. ev.lockedChar)
			T.eq(def.rarity, "transcendent")
			T.eq(def.eventLock, ev.id)
			T.truthy(Roster.ipName(def.ip) ~= nil)
			for _, ipId in ipairs(ev.ips) do
				T.truthy(Roster.IPs[ipId], "event ip " .. ipId)
			end
			T.truthy(Packs.Defs[ev.prizePack], "prize pack " .. ev.prizePack)
			T.eq(Packs.Defs[ev.prizePack].eventId, ev.id)
		end
		local pool = Roster.buildPool({ retired = {} })
		for _, id in ipairs(pool.transcendent) do
			T.falsy(Roster.Chars[id].eventLock, id .. " is locked but in pool")
		end
		local retiredPool = Roster.buildPool({ retired = { "big_three" } })
		local found = false
		for _, id in ipairs(retiredPool.transcendent) do
			if id == "itachi" then
				found = true
			end
		end
		T.truthy(found, "retired event character joins the transcendent pool")
	end)

	T.test("every rarity has droppable characters in the base pool", function()
		local pool = Roster.buildPool()
		for _, rid in ipairs(Rarity.Ids) do
			T.truthy(#pool[rid] >= 1, rid .. " pool empty")
		end
		local counts = Roster.countByRarity()
		print("       rarity counts:")
		for _, rid in ipairs(Rarity.Ids) do
			print(string.format("         %-13s %d (pool %d)", rid, counts[rid], #pool[rid]))
		end
	end)

	T.test("event packs: every event IP pool can roll legendary+ ", function()
		for _, ev in pairs(Events.Defs) do
			local pool = Roster.buildPool({ ips = ev.ips })
			local n = 0
			for _, rid in ipairs({ "legendary", "mythic", "celestial", "transcendent" }) do
				n += #pool[rid]
			end
			T.truthy(n >= 3, ev.id .. " legendary+ pool too small: " .. n)
		end
	end)

	T.test("real-name switch", function()
		local Config = load("Config")
		Config.UseRealNames = true
		T.eq(Roster.displayName(Roster.Chars.ironman), "Iron man")
		T.eq(Roster.ipName("marvel"), "Marvel")
		Config.UseRealNames = false
		T.eq(Roster.displayName(Roster.Chars.ironman), "Tin man")
	end)
end
