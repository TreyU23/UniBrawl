--!nocheck
return function(T, load)
	local Quests = load("Quests")
	local Events = load("Events")
	local Config = load("Config")

	local DAY = 86400
	local TUE = 5 * DAY + 3600 -- a Tuesday

	T.group("Quests")

	T.test("rollover builds 4 daily + 5 weekly quests (OUTLINE) and event quests", function()
		local s = Quests.newState()
		T.truthy(Quests.rollover(s, TUE, "big_three"))
		T.eq(#s.daily, 4)
		T.eq(#s.weekly, 5)
		T.eq(#s.event, #Events.Defs.big_three.quests)
		T.eq(s.eventId, "big_three")
		T.falsy(Quests.rollover(s, TUE + 60, "big_three"), "no change within the same day")
		local ids = {}
		for _, e in ipairs(s.daily) do
			T.falsy(ids[e.id], "duplicate daily")
			ids[e.id] = true
			T.truthy(Quests.getDef(e.id))
		end
	end)

	T.test("daily set is identical for every player on a given day", function()
		local a, b = Quests.newState(), Quests.newState()
		Quests.rollover(a, TUE, nil)
		Quests.rollover(b, TUE + 9000, nil)
		for i = 1, 4 do
			T.eq(a.daily[i].id, b.daily[i].id)
		end
		for i = 1, 5 do
			T.eq(a.weekly[i].id, b.weekly[i].id)
		end
	end)

	T.test("daily resets at midnight UTC, weekly only on Monday", function()
		local s = Quests.newState()
		Quests.rollover(s, TUE, nil)
		local weeklyBefore = s.weekly[1].id
		s.daily[1].p = 3
		T.truthy(Quests.rollover(s, TUE + DAY, nil), "next day")
		T.eq(s.daily[1].p, 0)
		T.eq(s.weekly[1].id, weeklyBefore, "weekly unchanged midweek")
		s.weekly[1].p = 1
		T.truthy(Quests.rollover(s, 11 * DAY, nil), "next Monday")
		T.eq(s.weekly[1].p, 0)
	end)

	T.test("progress, claim, and no double claim", function()
		local s = Quests.newState()
		Quests.rollover(s, TUE, nil)
		-- force a known quest
		s.daily[1] = { id = "d_kill_5", p = 0, claimed = false }
		T.falsy(Quests.progress(s, "assist", 1))
		T.truthy(Quests.progress(s, "kill", 3))
		T.eq(s.daily[1].p, 3)
		local r, err = Quests.claim(s, "daily", 1)
		T.eq(r, nil)
		T.eq(err, "Quest not finished.")
		Quests.progress(s, "kill", 99)
		T.eq(s.daily[1].p, 5, "progress capped at target")
		r, err = Quests.claim(s, "daily", 1)
		T.truthy(r)
		T.eq(r.coins, 1000)
		r, err = Quests.claim(s, "daily", 1)
		T.eq(r, nil)
		T.eq(err, "Already claimed.")
		r, err = Quests.claim(s, "daily", 99)
		T.eq(err, "No such quest.")
		r, err = Quests.claim(s, "bogus", 1)
		T.eq(err, "Unknown quest section.")
	end)

	T.test("worldKill quests only count in the required world or higher", function()
		local s = Quests.newState()
		Quests.rollover(s, TUE, nil)
		s.weekly[1] = { id = "w_world_20", p = 0, claimed = false }
		Quests.progress(s, "worldKill", 1, { worldIndex = 2 })
		T.eq(s.weekly[1].p, 0)
		Quests.progress(s, "worldKill", 1, { worldIndex = 3 })
		T.eq(s.weekly[1].p, 1)
		Quests.progress(s, "worldKill", 1, nil)
		T.eq(s.weekly[1].p, 1)
	end)

	T.test("event prize needs every event quest claimed", function()
		local s = Quests.newState()
		Quests.rollover(s, TUE, "big_three")
		local ev, err = Quests.claimEventPrize(s)
		T.eq(ev, nil)
		for i, entry in ipairs(s.event) do
			local d = Quests.getDef(entry.id)
			entry.p = d.target
			T.truthy(Quests.claim(s, "event", i))
		end
		ev, err = Quests.claimEventPrize(s)
		T.truthy(ev)
		T.eq(ev.prizePack, "legendary_big_three")
		T.eq(ev.prizeCoins, 25000)
		ev, err = Quests.claimEventPrize(s)
		T.eq(ev, nil, "prize is one time")
	end)

	T.test("switching event resets event quests", function()
		local s = Quests.newState()
		Quests.rollover(s, TUE, "big_three")
		s.event[1].p = 5
		T.truthy(Quests.rollover(s, TUE, "super_hero"))
		T.eq(s.event[1].p, 0)
		T.eq(s.eventId, "super_hero")
		T.truthy(Quests.rollover(s, TUE, nil))
		T.eq(#s.event, 0)
	end)

	T.group("Awakening quest")

	local function inst(level)
		return { uid = "c1", id = "luffy", level = level, xp = 0, awakened = false, locked = false, rb = false, n = 1 }
	end

	T.test("needs level 5 (OUTLINE) and can only start once", function()
		local i = inst(4)
		local r = Quests.awakeningStart(i)
		T.falsy(r.ok)
		i.level = 5
		T.truthy(Quests.awakeningStart(i).ok)
		T.falsy(Quests.awakeningStart(i).ok)
		i.awakened = true
		i.aq = nil
		T.falsy(Quests.awakeningStart(i).ok)
	end)

	T.test("runs through every step in order and then awakens", function()
		local i = inst(5)
		Quests.awakeningStart(i)
		-- wrong kind does nothing
		T.eq(#Quests.awakeningProgress(i, "ultimate", 5), 0)
		local steps = Quests.AwakeningSteps
		local done = 0
		for idx, step in ipairs(steps) do
			local kind = step.kind
			local ctx = step.minWorld and { worldIndex = step.minWorld } or nil
			local ev = Quests.awakeningProgress(i, kind, step.target, ctx)
			T.eq(#ev, 1, "step " .. idx)
			T.eq(ev[1].step, idx)
			T.eq(ev[1].coins, step.coins)
			T.eq(ev[1].finished, idx == #steps)
			done += 1
		end
		T.truthy(i.awakened)
		T.eq(i.aq, nil)
		T.eq(done, #steps)
		T.eq(#Quests.awakeningProgress(i, "kill", 5), 0, "nothing after awakening")
	end)

	T.test("overflow progress carries into the next step only when its kind matches", function()
		local i = inst(5)
		Quests.awakeningStart(i)
		local ev = Quests.awakeningProgress(i, "kill", 1000)
		T.eq(#ev, 1)
		T.eq(i.aq.step, 2)
		T.eq(i.aq.p, 0)
	end)

	T.test("world kill step ignores kills below world 3", function()
		local i = inst(5)
		i.aq = { step = 4, p = 0 }
		T.eq(#Quests.awakeningProgress(i, "worldKill", 15, { worldIndex = 2 }), 0)
		T.eq(i.aq.p, 0)
		T.eq(#Quests.awakeningProgress(i, "worldKill", 15, { worldIndex = 3 }), 1)
	end)
end
