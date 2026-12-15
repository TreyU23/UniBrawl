--!nocheck
return function(T, load)
	local Inv = load("InventoryLogic")
	local Profile = load("Profile")
	local TradeLogic = load("TradeLogic")

	T.group("Trading")

	local OK = { a = true, b = true }

	local function setup()
		local a, b = Profile.new(), Profile.new()
		local x = Inv.add(a, "luffy")
		local y = Inv.add(b, "zoro")
		local trade = TradeLogic.new("t1", 1, 2)
		return a, b, x, y, trade
	end

	T.test("a clean swap moves both characters exactly once", function()
		local a, b, x, y, trade = setup()
		T.truthy(TradeLogic.setOffer(trade, 1, { x.uid }))
		T.truthy(TradeLogic.setOffer(trade, 2, { y.uid }))
		T.truthy(TradeLogic.setReady(trade, 1, true))
		T.falsy(TradeLogic.bothReady(trade))
		T.truthy(TradeLogic.setReady(trade, 2, true))
		T.truthy(TradeLogic.bothReady(trade))
		local res, err = TradeLogic.commit(trade, a, b, OK)
		T.truthy(res, err)
		T.eq(Inv.used(a), 1)
		T.eq(Inv.used(b), 1)
		T.eq(Inv.ownedCount(a, "zoro"), 1)
		T.eq(Inv.ownedCount(a, "luffy"), 0)
		T.eq(Inv.ownedCount(b, "luffy"), 1)
		T.eq(trade.status, "done")
		-- replaying the same trade must not duplicate anything
		local res2, err2 = TradeLogic.commit(trade, a, b, OK)
		T.eq(res2, nil)
		T.eq(Inv.used(a), 1)
		T.eq(Inv.used(b), 1)
	end)

	T.test("changing an offer un-readies BOTH players", function()
		local a, b, x, y, trade = setup()
		TradeLogic.setOffer(trade, 1, { x.uid })
		TradeLogic.setReady(trade, 1, true)
		TradeLogic.setReady(trade, 2, true)
		T.truthy(TradeLogic.bothReady(trade))
		TradeLogic.setOffer(trade, 2, { y.uid })
		T.falsy(trade.a.ready)
		T.falsy(trade.b.ready)
	end)

	T.test("cannot ready an empty trade; outsiders cannot touch it", function()
		local a, b, x, y, trade = setup()
		T.falsy(TradeLogic.setReady(trade, 1, true))
		T.falsy(TradeLogic.setOffer(trade, 99, { x.uid }))
		T.falsy(TradeLogic.setReady(trade, 99, true))
	end)

	T.test("stale ownership is caught at commit (character sold after offering)", function()
		local a, b, x, y, trade = setup()
		TradeLogic.setOffer(trade, 1, { x.uid })
		TradeLogic.setOffer(trade, 2, { y.uid })
		Inv.remove(a, x.uid)
		local res, err = TradeLogic.commit(trade, a, b, OK)
		T.eq(res, nil)
		T.truthy(err)
		T.eq(Inv.used(b), 1, "other side untouched")
		T.eq(Inv.ownedCount(b, "zoro"), 1)
	end)

	T.test("equipped and locked characters cannot be traded", function()
		local a, b, x, y, trade = setup()
		TradeLogic.setOffer(trade, 1, { x.uid })
		a.equippedUid = x.uid
		T.eq(TradeLogic.commit(trade, a, b, OK), nil)
		a.equippedUid = nil
		x.locked = true
		T.eq(TradeLogic.commit(trade, a, b, OK), nil)
		x.locked = false
		T.truthy(TradeLogic.commit(trade, a, b, OK))
	end)

	T.test("slot capacity is enforced on both sides", function()
		local a, b, x, y, trade = setup()
		for _ = 1, 29 do
			Inv.add(b, "sanji")
		end
		T.eq(Inv.free(b), 0)
		-- A offers 1, B offers 0 -> B would need a free slot
		TradeLogic.setOffer(trade, 1, { x.uid })
		local res, err = TradeLogic.commit(trade, a, b, OK)
		T.eq(res, nil)
		T.truthy(err)
		-- B gives one back -> fits
		TradeLogic.setOffer(trade, 2, { y.uid })
		T.truthy(TradeLogic.commit(trade, a, b, OK))
	end)

	T.test("Robux-bought characters need BOTH players' paid-trading policy", function()
		local a, b, x, y, trade = setup()
		x.rb = true
		TradeLogic.setOffer(trade, 1, { x.uid })
		TradeLogic.setOffer(trade, 2, { y.uid })
		T.eq(TradeLogic.commit(trade, a, b, { a = true, b = false }), nil)
		T.eq(TradeLogic.commit(trade, a, b, { a = false, b = true }), nil)
		T.truthy(TradeLogic.commit(trade, a, b, { a = true, b = true }))
		-- non-Robux characters trade regardless of policy
		local a2, b2, x2, y2, trade2 = setup()
		TradeLogic.setOffer(trade2, 1, { x2.uid })
		T.truthy(TradeLogic.commit(trade2, a2, b2, { a = false, b = false }))
	end)

	T.test("offer limits and duplicates", function()
		local a, b, x, y, trade = setup()
		T.falsy(TradeLogic.setOffer(trade, 1, { x.uid, x.uid }))
		local many = {}
		for i = 1, 21 do
			many[i] = "c" .. i
		end
		T.falsy(TradeLogic.setOffer(trade, 1, many))
	end)

	T.test("cancelled trades cannot commit", function()
		local a, b, x, y, trade = setup()
		TradeLogic.setOffer(trade, 1, { x.uid })
		TradeLogic.cancel(trade)
		T.eq(TradeLogic.commit(trade, a, b, OK), nil)
		T.eq(Inv.used(a), 1)
	end)
end
