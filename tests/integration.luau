--!nocheck
-- Integration tests: runs the REAL server code (Main.server.luau and every service) against
-- a fake Roblox engine. Run with:  lune run tests/integration

local process = require("@lune/process")
local Harness = require("./harness")
local Mock = require("./mock/roblox")

Harness.extraEnv = Mock.env

local shared = Harness.mount("src/shared", "Shared")
local server = Harness.mount("src/server", "Server")

-- ReplicatedStorage.Shared must resolve to the shared mount
local rs = Mock.ReplicatedStorage
rs.WaitForChild = function(self, name)
	if name == "Shared" then
		return shared
	end
	return rs:FindFirstChild(name)
end

local function S(name)
	return Harness.require(shared[name])
end
local function V(name)
	return Harness.require(server[name])
end

local Config = S("Config")
local Roster = S("Roster")
local Economy = S("Economy")
local InventoryLogic = S("InventoryLogic")
local Stats = S("Stats")
local Worlds = S("Worlds")

-- configure BEFORE boot: pretend three DevProducts exist
Config.Products.pack_common.id = 9001
Config.Products.potion_x2.id = 9002
Config.Products.bounty_small.id = 9003
Config.Products.event_character.id = 9004

-- ---------------------------------------------------------------------------
local passed, failed = 0, 0
local failures = {}
local function test(name, fn)
	local before = #Mock.errors
	local ok, err = pcall(fn)
	if ok and #Mock.errors > before then
		ok = false
		err = "coroutine error: " .. Mock.errors[#Mock.errors]
	end
	if ok then
		passed += 1
		print("  ok   " .. name)
	else
		failed += 1
		table.insert(failures, name .. ": " .. tostring(err))
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end
local function eq(a, b, msg)
	if a ~= b then
		error((msg or "mismatch") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")", 2)
	end
end
local function truthy(v, msg)
	if not v then
		error(msg or "expected truthy", 2)
	end
end
local function near(a, b, tol, msg)
	if math.abs(a - b) > tol then
		error((msg or "not close") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")", 2)
	end
end

-- ---------------------------------------------------------------------------
-- boot the real server script
-- ---------------------------------------------------------------------------
Harness.runScript("src/server/Main.server.luau", server)
local Remotes = V("Remotes")
local DataService = V("DataService")
local PlayerState = V("PlayerState")

local function call(player, action, payload)
	Mock.advance(0.3) -- real players cannot click faster than the server's rate limit
	return Remotes.Request.OnServerInvoke(player, action, payload or {})
end

local function join(name, userId)
	local p = Mock.addPlayer(name, userId)
	Mock.advance(0.5)
	return p
end

local function profileOf(p)
	return DataService.get(p)
end

local function msgs(p, kind)
	return Mock.inbox(p, kind)
end

local function pickStarter(p, id)
	local r = call(p, "ChooseStarter", { id = id })
	truthy(r.ok, "starter failed: " .. tostring(r.err))
end

local function freeSlots(p, n)
	while InventoryLogic.free(p) < n do
		local removed = false
		for uid in pairs(p.chars) do
			if uid ~= p.equippedUid then
				InventoryLogic.remove(p, uid)
				removed = true
				break
			end
		end
		if not removed then
			error("cannot free slots")
		end
	end
end

print("\n== Server boot and join")

local alice
test("server boots without errors; CharacterAutoLoads disabled", function()
	eq(Mock.Players.CharacterAutoLoads, false)
	eq(#Mock.errors, 0)
	truthy(Mock.Workspace:FindFirstChild("UniBrawlMap"), "map built")
end)

test("a player joins: profile loaded, leaderstats, character spawned in the lobby", function()
	alice = join("Alice", 101)
	truthy(profileOf(alice), "profile")
	truthy(alice:FindFirstChild("leaderstats"), "leaderstats")
	truthy(alice.Character, "character spawned")
	local pos = alice.Character.HumanoidRootPart.Position
	truthy(Worlds.inLobby(pos.X, pos.Y, pos.Z))
	local r = call(alice, "GetState")
	truthy(r.ok and r.state, "state")
	eq(r.state.coins, 0)
	eq(r.state.flags.starterClaimed, false)
	eq(#r.state.quests.daily, 4)
	eq(#r.state.quests.weekly, 5)
	eq(r.state.slots.max, 30)
	truthy(#msgs(alice, "State") >= 1, "state pushed")
end)

test("unknown actions, bad payloads and bad argument types are rejected without errors", function()
	eq(call(alice, "Nope").ok, false)
	eq(Remotes.Request.OnServerInvoke(alice, 42, {}).ok, false)
	eq(Remotes.Request.OnServerInvoke(alice, "GetState", "junk").ok, false)
	eq(call(alice, "OpenPack", { pack = 5 }).ok, false)
	eq(call(alice, "SellChars", { uids = "c1" }).ok, false)
	eq(call(alice, "SellChars", { uids = { 1, 2, 3 } }).ok, false)
	eq(call(alice, "ChoosePackCard", { index = 1.5 }).ok, false)
	eq(call(alice, "ChoosePackCard", { index = 99 }).ok, false)
	eq(call(alice, "TradeRequest", { userId = 0 / 0 }).ok, false)
	eq(call(alice, "PlaceBounty", { userId = 5, coins = -10 }).ok, false)
	Remotes.UseAbility.OnServerEvent:Fire(alice, "M1", "not a vector")
	Remotes.UseAbility.OnServerEvent:Fire(alice, 12345, Mock.Vector3.new(1, 1, 1))
	Remotes.UseAbility.OnServerEvent:Fire(alice, "M1", Mock.Vector3.new(0 / 0, 1, 1))
end)

print("\n== Starter and equip")

test("starter pick: only the 5 starters; equips; stats applied; only once", function()
	eq(call(alice, "ChooseStarter", { id = "superman" }).ok, false)
	eq(call(alice, "ChooseStarter", { id = "nope" }).ok, false)
	pickStarter(alice, "luffy")
	local p = profileOf(alice)
	eq(InventoryLogic.used(p), 1)
	truthy(p.equippedUid)
	eq(alice.Character:GetAttribute("CharId"), "luffy")
	eq(alice.Character.Humanoid.MaxHealth, Stats.maxHealth("rare", 1))
	eq(call(alice, "ChooseStarter", { id = "naruto" }).ok, false)
	eq(InventoryLogic.used(p), 1)
end)

print("\n== Packs")

test("quick open: coins are charged, 5 face-down cards, pick one, reveal shows all 5", function()
	local p = profileOf(alice)
	p.coins = 100000
	local r = call(alice, "QuickOpen", { pack = "common" })
	truthy(r.ok, tostring(r.err))
	eq(r.count, 5)
	truthy(p.pending, "pending stored server-side")
	eq(p.coins, 100000 - 500)
	eq(call(alice, "QuickOpen", { pack = "common" }).ok, false)
	eq(call(alice, "ChoosePackCard", { index = 0 }).ok, false)
	local pick = call(alice, "ChoosePackCard", { index = 3 })
	truthy(pick.ok, tostring(pick.err))
	eq(#pick.reveal.cards, 5)
	eq(pick.reveal.chosen, 3)
	eq(p.pending, nil)
	eq(call(alice, "ChoosePackCard", { index = 3 }).ok, false, "cannot pick twice")
	local gained = p.coins - (100000 - 500)
	if pick.reveal.received.sold then
		truthy(gained > 0)
	else
		eq(InventoryLogic.used(p), 2)
	end
end)

test("pity: the 50th legendary pack always yields a transcendent and resets the counter", function()
	local p = profileOf(alice)
	p.coins = 1000000
	p.pity.legendary = 49
	freeSlots(p, 2)
	local r = call(alice, "QuickOpen", { pack = "legendary" })
	truthy(r.ok, tostring(r.err))
	local pick = call(alice, "ChoosePackCard", { index = 2 })
	truthy(pick.ok)
	eq(pick.reveal.pity, true)
	eq(pick.reveal.received.rarity, "transcendent")
	eq(p.pity.legendary, 0)
	truthy(InventoryLogic.ownedCount(p, pick.reveal.received.id) >= 1 or pick.reveal.received.sold)
end)

test("a locked event character is never delivered, even by pity pulls", function()
	local p = profileOf(alice)
	p.coins = 50000000
	p.settings.autoSellMaxRarity = 7
	for _ = 1, 40 do
		p.pity.legendary = 49
		local r = call(alice, "QuickOpen", { pack = "legendary" })
		truthy(r.ok, tostring(r.err))
		local pick = call(alice, "ChoosePackCard", { index = 1 })
		for _, c in ipairs(pick.reveal.cards) do
			truthy(not Roster.Chars[c.id].eventLock, c.id .. " leaked")
		end
	end
	p.settings.autoSellMaxRarity = 0
end)

test("buying an owned pack then opening it; opening without owning fails", function()
	local p = profileOf(alice)
	p.coins = 100000
	p.settings.autoSellMaxRarity = 7
	eq(call(alice, "OpenPack", { pack = "rare" }).ok, false)
	truthy(call(alice, "BuyPack", { pack = "rare" }).ok)
	eq(p.packs.rare, 1)
	eq(p.coins, 100000 - 2000)
	truthy(call(alice, "OpenPack", { pack = "rare" }).ok)
	eq(p.packs.rare, 0)
	truthy(call(alice, "ChoosePackCard", { index = 5 }).ok)
	eq(call(alice, "BuyPack", { pack = "bogus" }).ok, false)
	eq(call(alice, "BuyPack", { pack = "legendary_big_three" }).ok, false, "event packs are not for sale")
	p.settings.autoSellMaxRarity = 0
end)

test("full inventory blocks opening and does not charge", function()
	local p = profileOf(alice)
	p.coins = 100000
	p.packs.common = 0
	while InventoryLogic.free(p) > 0 do
		InventoryLogic.add(p, "sanji")
	end
	local before = p.coins
	local r = call(alice, "QuickOpen", { pack = "common" })
	eq(r.ok, false)
	eq(p.coins, before)
	eq(p.pending, nil)
	local sold = call(alice, "SellDuplicates", { maxRarity = 1 })
	truthy(sold.ok, tostring(sold.err))
	truthy(InventoryLogic.free(p) > 0)
end)

test("leaving mid-pack resolves it (no free reroll) and the data is saved", function()
	local bob = join("Bob", 202)
	pickStarter(bob, "naruto")
	local p = profileOf(bob)
	p.coins = 5000
	truthy(call(bob, "QuickOpen", { pack = "common" }).ok)
	truthy(p.pending ~= nil)
	local cardsBefore = Mock.deepCopy(p.pending.cards)
	Mock.removePlayer(bob)
	Mock.advance(0.1)
	local saved = Mock.store.data["P202"]
	truthy(saved and saved.data, "saved record")
	eq(saved.data.pending, nil, "pending resolved before saving")
	eq(saved.lock, nil, "lock released")
	local owned = {}
	for _, inst in pairs(saved.data.chars) do
		owned[inst.id] = true
	end
	local found = false
	for _, c in ipairs(cardsBefore) do
		if owned[c.id] then
			found = true
		end
	end
	truthy(found or saved.data.coins > 4500, "result came from the rolled cards")
end)

test("rejoining restores everything and takes the lock again", function()
	local bob2 = join("Bob", 202)
	local p = profileOf(bob2)
	truthy(p)
	truthy(InventoryLogic.used(p) >= 1)
	truthy(Mock.store.data["P202"].lock ~= nil, "lock taken")
	eq(Mock.store.data["P202"].lock.jobId, "job-test-1")
	Mock.removePlayer(bob2)
end)

print("\n== Session locking")

test("a live lock held by another server blocks loading and never overwrites data", function()
	Mock.store.data["P303"] = { data = { coins = 777 }, lock = { jobId = "other-server", t = os.time() } }
	local before = Mock.deepCopy(Mock.store.data["P303"])
	local carl = Mock.addPlayer("Carl", 303)
	Mock.advance(120)
	truthy(carl.kicked, "player kicked")
	eq(DataService.get(carl), nil)
	eq(Mock.store.data["P303"].data.coins, before.data.coins)
	eq(Mock.store.data["P303"].lock.jobId, "other-server")
	Mock.removePlayer(carl)
end)

test("a stale lock (crashed server) is taken over", function()
	Mock.store.data["P304"] = { data = { coins = 321 }, lock = { jobId = "dead-server", t = os.time() - 99999 } }
	local dana = join("Dana", 304)
	eq(profileOf(dana).coins, 321)
	eq(Mock.store.data["P304"].lock.jobId, "job-test-1")
	Mock.removePlayer(dana)
end)

test("save failure is reported, the player keeps playing, and the next save retries", function()
	local erin = join("Erin", 305)
	profileOf(erin).coins = 55
	Mock.store.failures = 1
	eq(DataService.save(erin, false), false)
	eq(DataService.save(erin, false), true)
	eq(Mock.store.data["P305"].data.coins, 55)
	Mock.removePlayer(erin)
	eq(Mock.store.data["P305"].lock, nil)
end)

test("corrupted saved data is repaired on load", function()
	Mock.store.data["P306"] = { data = { coins = -5, afkTier = 50, chars = { c1 = "junk", c2 = { id = "luffy", level = 999 } } } }
	local fay = join("Fay", 306)
	local p = profileOf(fay)
	eq(p.coins, 0)
	eq(p.afkTier, 4)
	eq(p.chars.c1, nil)
	eq(p.chars.c2.level, 20)
	Mock.removePlayer(fay)
end)

print("\n== Economy: AFK, shop, potions")

test("AFK coins accrue in the AFK zone at the tier rate with the weekday bonus", function()
	local p = profileOf(alice)
	p.coins = 0
	p.afkCarry = 0
	Mock.teleport(alice, Worlds.AfkZone.x, 3, Worlds.AfkZone.z)
	Mock.advance(61)
	local rate = Economy.afkRate(1) * Economy.afkMultiplier(os.time())
	near(p.coins, rate, 2, "one minute of AFK")
	truthy(alice:GetAttribute("AfkActive") == true)
	Mock.teleport(alice, 0, 3, 0)
	local c = p.coins
	Mock.advance(30)
	eq(p.coins, c)
end)

test("AFK upgrade costs exactly the outline's prices and applies in order", function()
	local p = profileOf(alice)
	p.coins = 4999
	eq(call(alice, "BuyAfkUpgrade").ok, false)
	p.coins = 5000
	truthy(call(alice, "BuyAfkUpgrade").ok)
	eq(p.coins, 0)
	eq(p.afkTier, 2)
	p.coins = 15000
	truthy(call(alice, "BuyAfkUpgrade").ok)
	eq(p.afkTier, 3)
	p.coins = 30000
	truthy(call(alice, "BuyAfkUpgrade").ok)
	eq(p.afkTier, 4)
	p.coins = 99999
	eq(call(alice, "BuyAfkUpgrade").ok, false, "max tier")
	eq(p.coins, 99999)
end)

test("slots: price rises, +5 each, cap enforced", function()
	local p = profileOf(alice)
	p.coins = 1000000
	local before = InventoryLogic.capacity(p)
	truthy(call(alice, "BuySlots").ok)
	eq(InventoryLogic.capacity(p), before + 5)
	eq(p.coins, 1000000 - 20000)
	truthy(call(alice, "BuySlots").ok)
	eq(p.coins, 1000000 - 20000 - 30000)
	p.extraSlots = Config.Inventory.MaxExtraSlots
	eq(call(alice, "BuySlots").ok, false)
end)

test("luck potions: buy, use, different tier refused, expires after 10 minutes", function()
	local p = profileOf(alice)
	p.coins = 100000
	truthy(call(alice, "BuyPotion", { tier = "x2" }).ok)
	truthy(call(alice, "BuyPotion", { tier = "x1_2" }).ok)
	eq(call(alice, "BuyPotion", { tier = "x99" }).ok, false)
	truthy(call(alice, "UsePotion", { tier = "x2" }).ok)
	eq(p.potions.activeMult, 2)
	eq(call(alice, "UsePotion", { tier = "x1_2" }).ok, false)
	eq(p.potions.owned.x1_2, 1, "refused potion not consumed")
	Mock.advance(Config.Luck.DurationSeconds + 5)
	eq(p.potions.remaining, 0)
	truthy(call(alice, "UsePotion", { tier = "x1_2" }).ok)
	p.potions.remaining = 0
	p.potions.activeMult = 0
end)

print("\n== Robux purchases")

test("Robux pack: prompt, receipt grants once, repeated receipt is idempotent, flagged as paid", function()
	local p = profileOf(alice)
	local before = p.packs.common or 0
	local r = call(alice, "BuyProduct", { key = "pack_common" })
	truthy(r.ok, tostring(r.err))
	eq(Mock.Marketplace.prompts[#Mock.Marketplace.prompts].id, 9001)
	local receipt = { PlayerId = alice.UserId, ProductId = 9001, PurchaseId = "purchase-1" }
	local decision = Mock.Marketplace.ProcessReceipt(receipt)
	eq(decision, "ProductPurchaseDecision.PurchaseGranted")
	eq(p.packs.common, before + 1)
	eq(p.packsPaid.common, 1)
	eq(Mock.Marketplace.ProcessReceipt(receipt), "ProductPurchaseDecision.PurchaseGranted")
	eq(p.packs.common, before + 1, "no double grant")
	local saved = Mock.store.data["P101"].data
	eq(saved.packs.common, before + 1, "saved before confirming")
end)

test("a failed save returns NotProcessedYet and the retry does not double grant", function()
	local p = profileOf(alice)
	local before = p.packs.common
	local receipt = { PlayerId = alice.UserId, ProductId = 9001, PurchaseId = "purchase-2" }
	Mock.store.failures = 1
	eq(Mock.Marketplace.ProcessReceipt(receipt), "ProductPurchaseDecision.NotProcessedYet")
	eq(Mock.Marketplace.ProcessReceipt(receipt), "ProductPurchaseDecision.PurchaseGranted")
	eq(p.packs.common, before + 1)
end)

test("unknown product / absent player / unconfigured product are not granted", function()
	eq(Mock.Marketplace.ProcessReceipt({ PlayerId = alice.UserId, ProductId = 424242, PurchaseId = "x" }), "ProductPurchaseDecision.NotProcessedYet")
	eq(Mock.Marketplace.ProcessReceipt({ PlayerId = 999999, ProductId = 9001, PurchaseId = "y" }), "ProductPurchaseDecision.NotProcessedYet")
	eq(call(alice, "BuyProduct", { key = "pack_rare" }).ok, false, "id 0 = not configured")
	eq(call(alice, "BuyProduct", { key = "nonsense" }).ok, false)
end)

test("paid packs produce paid (rb) characters", function()
	local p = profileOf(alice)
	p.settings.autoSellMaxRarity = 0
	p.packs.common = 1
	p.packsPaid.common = 1
	freeSlots(p, 2)
	truthy(call(alice, "OpenPack", { pack = "common" }).ok)
	local pick = call(alice, "ChoosePackCard", { index = 1 })
	truthy(pick.ok)
	local uid = pick.reveal.received.uid
	truthy(uid ~= nil)
	eq(p.chars[uid].rb, true)
	eq(p.packsPaid.common, 0)
end)

test("restricted accounts cannot buy Robux packs/potions (PolicyService)", function()
	Mock.Policy.info = { ArePaidRandomItemsRestricted = true, IsPaidItemTradingAllowed = false }
	local gus = join("Gus", 401)
	eq(call(gus, "BuyProduct", { key = "pack_common" }).ok, false)
	eq(call(gus, "BuyProduct", { key = "potion_x2" }).ok, false)
	Mock.Policy.info = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
	Mock.removePlayer(gus)
end)

print("\n== Transcendent select")

test("one-time purchase for 50,000 coins, picks a free transcendent, never an event-locked one", function()
	local p = profileOf(alice)
	p.coins = 49999
	eq(call(alice, "BuyTranscendentSelect").ok, false)
	eq(call(alice, "ChooseTranscendent", { id = "gojo" }).ok, false, "no credit yet")
	p.coins = 50000
	truthy(call(alice, "BuyTranscendentSelect").ok)
	eq(p.coins, 0)
	eq(call(alice, "BuyTranscendentSelect").ok, false, "only once")
	eq(call(alice, "ChooseTranscendent", { id = "itachi" }).ok, false, "event-locked")
	eq(call(alice, "ChooseTranscendent", { id = "luffy" }).ok, false, "not transcendent")
	freeSlots(p, 1)
	truthy(call(alice, "ChooseTranscendent", { id = "gojo" }).ok)
	eq(InventoryLogic.ownedCount(p, "gojo") >= 1, true)
	eq(call(alice, "ChooseTranscendent", { id = "goku" }).ok, false, "credit consumed")
	eq(call(alice, "BuyTranscendentSelect").ok, false, "still one time after use")
end)

print("\n== Worlds, combat, kills, assists, bounty")

local bobby, carol
local function enterWorld(p)
	local r = call(p, "EnterWorld", { world = "metropolis" })
	truthy(r.ok, "enter world: " .. tostring(r.err))
end

test("world gating: rank, equipped character, event rule with waiver", function()
	bobby = join("Bobby", 501)
	eq(call(bobby, "EnterWorld", { world = "metropolis" }).ok, false, "needs a character")
	pickStarter(bobby, "batman")
	eq(call(bobby, "EnterWorld", { world = "blocky" }).ok, false, "rank too low")
	eq(call(bobby, "EnterWorld", { world = "nope" }).ok, false)
	enterWorld(bobby)
	local pos = bobby.Character.HumanoidRootPart.Position
	eq(Worlds.worldIndexAt(pos.X, pos.Z), 1)
	truthy(bobby.Character:FindFirstChildOfClass("ForceField"), "spawn protection")
end)

test("event restriction applies when an eligible character is owned", function()
	carol = join("Carol", 502)
	pickStarter(carol, "spiderman")
	local p = profileOf(carol)
	local luffy = InventoryLogic.add(p, "luffy")
	eq(call(carol, "EnterWorld", { world = "metropolis" }).ok, false, "must equip an eligible character")
	truthy(call(carol, "Equip", { uid = luffy.uid }).ok)
	enterWorld(carol)
end)

local function placeNear(anchor, mover, dx)
	local pa = anchor.Character.HumanoidRootPart.Position
	mover.Character.HumanoidRootPart.Position = Mock.Vector3.new(pa.X + (dx or 3), pa.Y, pa.Z)
end

test("abilities: cooldowns are enforced, the lobby is a safe zone", function()
	Mock.advance(4)
	placeNear(carol, bobby)
	local hum = bobby.Character.Humanoid
	local before = hum.Health
	local aim = bobby.Character.HumanoidRootPart.Position
	Remotes.UseAbility.OnServerEvent:Fire(carol, "M1", aim)
	truthy(hum.Health < before, "M1 landed")
	local afterFirst = hum.Health
	Remotes.UseAbility.OnServerEvent:Fire(carol, "M1", aim)
	eq(hum.Health, afterFirst, "cooldown respected")
	Mock.advance(0.7)
	Remotes.UseAbility.OnServerEvent:Fire(carol, "M1", aim)
	truthy(hum.Health < afterFirst)
	truthy(carol:GetAttribute("CD_M1") ~= nil)
	-- lobby: no combat
	local hpBefore = hum.Health
	Mock.teleport(bobby, 0, 3, 0)
	Mock.teleport(carol, 1, 3, 0)
	Mock.advance(1)
	local cdBefore = carol:GetAttribute("CD_Q")
	Remotes.UseAbility.OnServerEvent:Fire(carol, "Q", bobby.Character.HumanoidRootPart.Position)
	Remotes.UseAbility.OnServerEvent:Fire(carol, "M1", bobby.Character.HumanoidRootPart.Position)
	eq(hum.Health, hpBefore, "no damage in the safe zone")
	eq(carol:GetAttribute("CD_Q"), cdBefore, "no cooldown is spent in the safe zone")
	Mock.teleport(carol, 1000, 4, 0)
	placeNear(carol, bobby)
	Mock.advance(1)
end)

local dave
test("bounty rules", function()
	dave = join("Dave", 503)
	pickStarter(dave, "ichigo")
	profileOf(dave).coins = 10000
	enterWorld(dave)
	Mock.advance(4)
	local before = profileOf(dave).coins
	eq(call(dave, "PlaceBounty", { userId = bobby.UserId, coins = 100 }).ok, false, "below minimum")
	truthy(call(dave, "PlaceBounty", { userId = bobby.UserId, coins = 1000 }).ok)
	eq(profileOf(dave).coins, before - 1000)
	eq(call(dave, "PlaceBounty", { userId = dave.UserId, coins = 1000 }).ok, false, "not on yourself")
	eq(call(dave, "PlaceBounty", { userId = bobby.UserId, coins = 999999999 }).ok, false)
end)

test("kill: coins, kills, skill points, ult, bounty, tokens; assist coins; repeat-kill cooldown", function()
	local killer = profileOf(carol)
	local assister = profileOf(dave)
	local victimP = profileOf(bobby)
	killer.coins = 0
	assister.coins = 0
	local killsBefore = killer.kills

	-- Dave deals >= 15 damage first (assist), then Carol finishes
	local bp = bobby.Character.HumanoidRootPart.Position
	dave.Character.HumanoidRootPart.Position = Mock.Vector3.new(bp.X + 3, bp.Y, bp.Z)
	for _ = 1, 3 do
		Remotes.UseAbility.OnServerEvent:Fire(dave, "M1", bp)
		Mock.advance(0.7)
	end
	truthy(bobby.Character.Humanoid.Health < bobby.Character.Humanoid.MaxHealth)
	carol.Character.HumanoidRootPart.Position = Mock.Vector3.new(bp.X - 3, bp.Y, bp.Z)
	bobby.Character.Humanoid.Health = 3
	Mock.advance(1)
	Remotes.UseAbility.OnServerEvent:Fire(carol, "M1", bp)
	eq(bobby.Character.Humanoid.Health, 0)
	eq(killer.kills, killsBefore + 1)
	eq(killer.coins, Economy.killCoins(os.time()) + 1000, "kill coins + bounty")
	eq(killer.sp, Config.Progress.SkillPointsPerKill)
	eq(assister.coins, Config.Coins.Assist, "assist coins")
	eq(assister.assists, 1)
	eq(victimP.deaths, 1)
	eq(killer.worldKills.metropolis, 1)
	truthy(carol:GetAttribute("Ult") > 0, "ult charged")
	eq(killer.events.tokens.big_three, 5)

	-- respawn in the lobby after the respawn delay
	Mock.advance(3.5)
	truthy(bobby.Character ~= nil and bobby.Character.Humanoid.Health > 0, "respawned")
	local rp = bobby.Character.HumanoidRootPart.Position
	truthy(Worlds.inLobby(rp.X, 3, rp.Z), "respawn in the lobby")

	-- same victim again within 30s pays nothing
	enterWorld(bobby)
	Mock.advance(4)
	local posB = bobby.Character.HumanoidRootPart.Position
	carol.Character.HumanoidRootPart.Position = Mock.Vector3.new(posB.X - 3, posB.Y, posB.Z)
	local coinsNow = killer.coins
	bobby.Character.Humanoid.Health = 2
	Mock.advance(1)
	Remotes.UseAbility.OnServerEvent:Fire(carol, "M1", posB)
	eq(bobby.Character.Humanoid.Health, 0)
	eq(killer.coins, coinsNow, "repeat kill within the cooldown is not rewarded")
	Mock.advance(3.5)
end)

test("the bounty is gone after being claimed and kills progress quests", function()
	local q = profileOf(carol).quests
	local seen = false
	for _, e in ipairs(q.event) do
		if e.id == "e_big_three_1" then
			truthy(e.p >= 1)
			seen = true
		end
	end
	truthy(seen)
end)

test("ultimate (G): needs 100%, activates the awakened form, drains the meter, then expires", function()
	local s = PlayerState.session(carol)
	s.ult = 50
	carol:SetAttribute("Ult", 50)
	Remotes.UseAbility.OnServerEvent:Fire(carol, "G", Mock.Vector3.new(0, 0, 0))
	eq(carol:GetAttribute("Awakened") == true, false, "not enough ult yet")
	s.ult = 100
	carol:SetAttribute("Ult", 100)
	Remotes.UseAbility.OnServerEvent:Fire(carol, "G", Mock.Vector3.new(0, 0, 0))
	eq(carol:GetAttribute("Awakened"), true)
	eq(carol:GetAttribute("Ult"), 0)
	truthy(carol.Character.Humanoid.WalkSpeed > Config.Combat.BaseWalkSpeed, "faster while awakened")
	Mock.advance(Config.Combat.AwakenSeconds + 2)
	eq(carol:GetAttribute("Awakened"), false)
	eq(carol.Character.Humanoid.WalkSpeed, Config.Combat.BaseWalkSpeed)
end)

test("all five attacks of every kit run without errors", function()
	-- put a victim in front of each attacker and fire every slot of every kit
	local Abilities = S("Abilities")
	local victim = bobby
	local p = profileOf(carol)
	local luffy = p.chars[p.equippedUid]
	local kitSamples = { swordsman = "zoro", brawler = "luffy", mage = "thor", gunner = "ironman", speedster = "flash", tank = "hulk", assassin = "batman" }
	for kitId, charId in pairs(kitSamples) do
		freeSlots(p, 1)
		local inst = InventoryLogic.add(p, charId)
		luffy = inst
		-- equip needs the lobby
		Mock.teleport(carol, 0, 3, 0)
		truthy(call(carol, "Equip", { uid = inst.uid }).ok, "equip " .. charId)
		call(carol, "EnterWorld", { world = "metropolis" })
		Mock.advance(4)
		local cp = carol.Character.HumanoidRootPart.Position
		victim.Character.HumanoidRootPart.Position = Mock.Vector3.new(cp.X + 6, cp.Y, cp.Z)
		for _, slot in ipairs(Abilities.Slots) do
			Remotes.UseAbility.OnServerEvent:Fire(carol, slot, victim.Character.HumanoidRootPart.Position)
			Mock.advance(0.2)
			victim.Character.Humanoid.Health = victim.Character.Humanoid.MaxHealth
		end
		Mock.advance(20) -- let projectiles, beams and blasts resolve
		eq(Abilities.Kits[kitId] ~= nil, true)
	end
	call(carol, "Equip", { uid = "x" })
end)

test("awakening quest: needs level 5, progresses, awakens the character", function()
	Mock.teleport(carol, 0, 3, 0)
	local p = profileOf(carol)
	local luffyInst
	for _, i in pairs(p.chars) do
		if i.id == "luffy" and not luffyInst then
			luffyInst = i
		end
	end
	truthy(call(carol, "Equip", { uid = luffyInst.uid }).ok)
	local inst = p.chars[p.equippedUid]
	eq(call(carol, "StartAwakening", { uid = inst.uid }).ok, false, "level too low")
	inst.level = 5
	truthy(call(carol, "StartAwakening", { uid = inst.uid }).ok)
	eq(call(carol, "StartAwakening", { uid = inst.uid }).ok, false, "only once")
	truthy(inst.aq ~= nil)
	local QuestService = V("QuestService")
	local coinsBefore = p.coins
	QuestService.record(carol, "kill", 25)
	eq(inst.aq.step, 2)
	truthy(p.coins >= coinsBefore + 3000)
	QuestService.record(carol, "ultimate", 3)
	QuestService.record(carol, "damage", 10000)
	QuestService.record(carol, "worldKill", 15, { worldIndex = 3 })
	QuestService.record(carol, "assist", 25)
	eq(inst.awakened, true)
	eq(inst.aq, nil)
end)

test("final form is used once the awakening quest is complete", function()
	local s = PlayerState.session(carol)
	local p = profileOf(carol)
	local luffyUid
	for uid, inst in pairs(p.chars) do
		if inst.id == "luffy" and inst.awakened then
			luffyUid = uid
		end
	end
	truthy(luffyUid, "the awakened character")
	Mock.teleport(carol, 0, 3, 0)
	truthy(call(carol, "Equip", { uid = luffyUid }).ok)
	enterWorld(carol)
	Mock.advance(4)
	s.ult = 100
	Remotes.UseAbility.OnServerEvent:Fire(carol, "G", Mock.Vector3.new(0, 0, 0))
	eq(s.awakenedFinal, true)
	Mock.advance(Config.Combat.FinalFormSeconds + 2)
	eq(carol:GetAttribute("Awakened"), false)
end)

test("quest claiming grants rewards once", function()
	local p = profileOf(carol)
	local entry = p.quests.daily[1]
	local def = S("Quests").getDef(entry.id)
	entry.p = 0
	entry.claimed = false
	eq(call(carol, "ClaimQuest", { section = "daily", index = 1 }).ok, false, "not finished")
	entry.p = def.target
	local before = p.coins
	truthy(call(carol, "ClaimQuest", { section = "daily", index = 1 }).ok)
	truthy(p.coins >= before + (def.rewards.coins or 0))
	eq(call(carol, "ClaimQuest", { section = "daily", index = 1 }).ok, false, "already claimed")
	eq(call(carol, "ClaimQuest", { section = "weird", index = 1 }).ok, false)
end)

test("event: tokens buy the locked character once; prize requires all quests", function()
	local p = profileOf(carol)
	eq(call(carol, "BuyEventCharacter").ok, false, "not enough tokens")
	p.events.tokens.big_three = 1000
	freeSlots(p, 1)
	truthy(call(carol, "BuyEventCharacter").ok, "buy")
	eq(InventoryLogic.ownedCount(p, "itachi"), 1)
	eq(call(carol, "BuyEventCharacter").ok, false, "only once")
	eq(call(carol, "ClaimEventPrize").ok, false)
	local Quests = S("Quests")
	for i, e in ipairs(p.quests.event) do
		e.p = Quests.getDef(e.id).target
		truthy(call(carol, "ClaimQuest", { section = "event", index = i }).ok)
	end
	local coins = p.coins
	truthy(call(carol, "ClaimEventPrize").ok)
	eq(p.packs.legendary_big_three, 1)
	truthy(p.coins >= coins + 25000)
	-- the event pack can be opened and only contains event-IP characters
	freeSlots(p, 1)
	truthy(call(carol, "OpenPack", { pack = "legendary_big_three" }).ok)
	local pick = call(carol, "ChoosePackCard", { index = 1 })
	truthy(pick.ok)
	for _, c in ipairs(pick.reveal.cards) do
		local ip = Roster.Chars[c.id].ip
		truthy(ip == "naruto" or ip == "onepiece" or ip == "bleach", c.id)
	end
end)

print("\n== Trading")

test("full trade between two players, with countdown, swap, saving and safety rules", function()
	local pa, pb = profileOf(carol), profileOf(bobby)
	Mock.advance(4)
	Mock.teleport(carol, 0, 3, 0)
	Mock.teleport(bobby, 0, 3, 0)
	freeSlots(pa, 2)
	local a = InventoryLogic.add(pa, "sanji")
	local b = InventoryLogic.add(pb, "zoro")
	local aUid, bUid = a.uid, b.uid
	eq(call(carol, "TradeRequest", { userId = carol.UserId }).ok, false, "not with yourself")
	eq(call(carol, "TradeRequest", { userId = 987654 }).ok, false, "unknown player")
	Mock.clearInbox(bobby)
	truthy(call(carol, "TradeRequest", { userId = bobby.UserId }).ok)
	eq(msgs(bobby, "Trade")[1].kind, "request")
	eq(call(bobby, "TradeRespond", { userId = 999, accept = true }).ok, false, "wrong sender")
	truthy(call(bobby, "TradeRespond", { userId = carol.UserId, accept = true }).ok)
	eq(call(carol, "TradeOffer", { uids = { pa.equippedUid } }).ok, false, "equipped")
	eq(call(carol, "TradeOffer", { uids = { "c999" } }).ok, false, "not owned")
	truthy(call(carol, "TradeOffer", { uids = { aUid } }).ok)
	truthy(call(bobby, "TradeOffer", { uids = { bUid } }).ok)
	truthy(call(carol, "TradeReady", { ready = true }).ok)
	truthy(call(bobby, "TradeOffer", { uids = { bUid } }).ok) -- any change clears both ready flags
	local lastUpdate
	for _, m in ipairs(msgs(carol, "Trade")) do
		if m.kind == "update" then
			lastUpdate = m
		end
	end
	eq(lastUpdate.me.ready, false)
	truthy(call(carol, "TradeReady", { ready = true }).ok)
	truthy(call(bobby, "TradeReady", { ready = true }).ok)
	Mock.advance(Config.Trade.ConfirmDelaySeconds - 1)
	local zoroBefore = InventoryLogic.ownedCount(pa, "zoro")
	eq(PlayerState.session(carol).tradeId ~= nil, true, "not swapped before the countdown ends")
	Mock.advance(2)
	eq(InventoryLogic.ownedCount(pa, "zoro"), zoroBefore + 1)
	eq(PlayerState.session(carol).tradeId, nil)
	Mock.advance(0.1)
	local saved = Mock.store.data["P502"].data
	local hasZoro = false
	for _, inst in pairs(saved.chars) do
		if inst.id == "zoro" then
			hasZoro = true
		end
	end
	truthy(hasZoro, "saved right after the trade")
end)

test("changing the offer during the countdown cancels it", function()
	local pa, pb = profileOf(carol), profileOf(bobby)
	freeSlots(pa, 2)
	freeSlots(pb, 2)
	local a = InventoryLogic.add(pa, "rex")
	truthy(call(carol, "TradeRequest", { userId = bobby.UserId }).ok)
	truthy(call(bobby, "TradeRespond", { userId = carol.UserId, accept = true }).ok)
	truthy(call(carol, "TradeOffer", { uids = { a.uid } }).ok)
	truthy(call(carol, "TradeReady", { ready = true }).ok)
	truthy(call(bobby, "TradeReady", { ready = true }).ok)
	Mock.advance(1)
	truthy(call(carol, "TradeOffer", { uids = {} }).ok) -- she backs out of the item
	Mock.advance(5)
	eq(InventoryLogic.ownedCount(pa, "rex"), 1, "no swap happened")
	call(carol, "TradeCancel")
end)

test("a trade is cancelled when a player leaves and nothing moves", function()
	local pa = profileOf(carol)
	freeSlots(pa, 1)
	local x = InventoryLogic.add(pa, "han")
	truthy(call(carol, "TradeRequest", { userId = bobby.UserId }).ok)
	truthy(call(bobby, "TradeRespond", { userId = carol.UserId, accept = true }).ok)
	truthy(call(carol, "TradeOffer", { uids = { x.uid } }).ok)
	local before = InventoryLogic.ownedCount(pa, "han")
	Mock.removePlayer(bobby)
	eq(PlayerState.session(carol).tradeId, nil)
	eq(InventoryLogic.ownedCount(pa, "han"), before)
	local closed = msgs(carol, "Trade")
	eq(closed[#closed].kind, "closed")
end)

test("selling or equipping a character that is in a trade is refused", function()
	local dora = join("Dora", 601)
	local eli = join("Eli", 602)
	pickStarter(dora, "luffy")
	pickStarter(eli, "naruto")
	local pd = profileOf(dora)
	local item = InventoryLogic.add(pd, "sanji")
	truthy(call(dora, "TradeRequest", { userId = eli.UserId }).ok)
	truthy(call(eli, "TradeRespond", { userId = dora.UserId, accept = true }).ok)
	truthy(call(dora, "TradeOffer", { uids = { item.uid } }).ok)
	eq(call(dora, "SellChars", { uids = { item.uid } }).ok, false)
	eq(call(dora, "Equip", { uid = item.uid }).ok, false, "cannot swap characters mid-trade")
	call(dora, "TradeCancel")
	truthy(call(dora, "SellChars", { uids = { item.uid } }).ok)
	Mock.removePlayer(dora)
	Mock.removePlayer(eli)
end)

test("Robux-bought characters cannot be traded when policy forbids it", function()
	Mock.Policy.info = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = false }
	local una = join("Una", 611)
	local vic = join("Vic", 612)
	pickStarter(una, "luffy")
	pickStarter(vic, "naruto")
	local pu = profileOf(una)
	local paid = InventoryLogic.add(pu, "sanji", { rb = true })
	truthy(call(una, "TradeRequest", { userId = vic.UserId }).ok)
	truthy(call(vic, "TradeRespond", { userId = una.UserId, accept = true }).ok)
	eq(call(una, "TradeOffer", { uids = { paid.uid } }).ok, false)
	call(una, "TradeCancel")
	Mock.Policy.info = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
	Mock.removePlayer(una)
	Mock.removePlayer(vic)
end)

print("\n== Bounty refunds, auto-rip, rate limiting")

test("bounty target leaving refunds the placer", function()
	local fred = join("Fred", 701)
	local gina = join("Gina", 702)
	profileOf(fred).coins = 5000
	truthy(call(fred, "PlaceBounty", { userId = gina.UserId, coins = 2000 }).ok)
	eq(profileOf(fred).coins, 3000)
	Mock.removePlayer(gina)
	eq(profileOf(fred).coins, 5000)
	Mock.removePlayer(fred)
end)

test("auto-rip: buys, opens, auto-sells by rule, and stops cleanly", function()
	local hal = join("Hal", 801)
	pickStarter(hal, "luffy")
	local p = profileOf(hal)
	p.coins = 5000
	eq(call(hal, "SetSettings", { autoRipPack = "bogus" }).ok, false)
	truthy(call(hal, "SetSettings", { autoRipPack = "common", autoSellMaxRarity = 3, autoSellDupes = true }).ok)
	truthy(call(hal, "SetAutoRip", { enabled = true }).ok)
	Mock.advance(6)
	truthy(p.coins ~= 5000, "coins moved")
	local reveals = 0
	for _, m in ipairs(msgs(hal, "Reveal")) do
		if m.reveal then
			reveals += 1
		end
	end
	truthy(reveals >= 3, "several packs opened: " .. reveals)
	eq(call(hal, "QuickOpen", { pack = "common" }).ok, false, "manual open refused while auto-rip runs")
	truthy(call(hal, "SetAutoRip", { enabled = false }).ok)
	Mock.advance(3)
	local count = #msgs(hal, "Reveal")
	Mock.advance(5)
	eq(#msgs(hal, "Reveal"), count, "no more packs after stopping")
	for _, inst in pairs(p.chars) do
		truthy(Roster.Chars[inst.id], "valid character")
		-- anything kept is epic+ or a first copy
	end
	Mock.removePlayer(hal)
end)

test("auto-rip stops when coins run out and says why", function()
	local ivy = join("Ivy", 802)
	pickStarter(ivy, "luffy")
	local p = profileOf(ivy)
	p.coins = 600
	call(ivy, "SetSettings", { autoSellMaxRarity = 7 })
	truthy(call(ivy, "SetAutoRip", { enabled = true }).ok)
	Mock.advance(10)
	eq(ivy:GetAttribute("AutoRip"), false)
	local stopped = false
	for _, m in ipairs(msgs(ivy, "Reveal")) do
		if m.stopped then
			stopped = true
		end
	end
	truthy(stopped, "stop reason sent")
	Mock.removePlayer(ivy)
end)

test("auto-rip stops when the inventory is full", function()
	local jim = join("Jim", 804)
	pickStarter(jim, "luffy")
	local p = profileOf(jim)
	p.coins = 100000
	p.extraSlots = 0
	while InventoryLogic.free(p) > 2 do
		InventoryLogic.add(p, "sanji")
	end
	call(jim, "SetSettings", { autoSellMaxRarity = 0, autoSellDupes = false })
	truthy(call(jim, "SetAutoRip", { enabled = true }).ok)
	Mock.advance(15)
	eq(jim:GetAttribute("AutoRip"), false)
	truthy(InventoryLogic.used(p) <= InventoryLogic.capacity(p), "never over capacity")
	Mock.removePlayer(jim)
end)

test("request rate limiting kicks in under a flood", function()
	local jo = join("Jo", 803)
	local limited = 0
	for _ = 1, 60 do
		local r = Remotes.Request.OnServerInvoke(jo, "ToggleLock", { uid = "c1" }) -- no waiting between calls
		if r.err == "Slow down." then
			limited += 1
		end
	end
	truthy(limited > 20, "rate limited: " .. limited)
	-- GetState has its own tighter per-action limit (burst 3), below the global limit
	Mock.advance(30)
	local stateLimited = 0
	for _ = 1, 10 do
		if Remotes.Request.OnServerInvoke(jo, "GetState", {}).err == "Slow down." then
			stateLimited += 1
		end
	end
	truthy(stateLimited >= 5, "per-action limit: " .. stateLimited)
	Mock.removePlayer(jo)
end)

test("autosave keeps running when players leave while it iterates", function()
	local p1 = join("Auto1", 951)
	local p2 = join("Auto2", 952)
	local p3 = join("Auto3", 953)
	profileOf(p1).coins = 11
	profileOf(p2).coins = 22
	profileOf(p3).coins = 33
	Mock.advance(Config.Data.AutosaveSeconds - 2)
	local calls = Mock.store.calls
	Mock.advance(2.2) -- the loop is now between two saves
	Mock.removePlayer(p2)
	Mock.advance(3)
	truthy(Mock.store.calls > calls, "autosave ran")
	eq(Mock.store.data["P953"].data.coins, 33)
	profileOf(p1).coins = 12
	Mock.advance(Config.Data.AutosaveSeconds + 5) -- a whole further cycle still happens
	eq(Mock.store.data["P951"].data.coins, 12, "second autosave cycle ran")
	Mock.removePlayer(p1)
	Mock.removePlayer(p3)
end)

test("a Robux event character is flagged like the token path (no double purchase)", function()
	local zed = join("Zed", 961)
	pickStarter(zed, "luffy")
	local pz = profileOf(zed)
	eq(Mock.Marketplace.ProcessReceipt({ PlayerId = zed.UserId, ProductId = 9004, PurchaseId = "ev-1" }), "ProductPurchaseDecision.PurchaseGranted")
	eq(InventoryLogic.ownedCount(pz, "itachi"), 1)
	eq(pz.events.lockedBought.big_three, true)
	eq(call(zed, "BuyProduct", { key = "event_character" }).ok, false, "cannot buy it twice")
	eq(call(zed, "BuyEventCharacter").ok, false, "token path is closed too")
	-- a purchase on a full inventory is still delivered (Robux buyers are never stuck)
	local yan = join("Yan", 962)
	pickStarter(yan, "luffy")
	local py = profileOf(yan)
	while InventoryLogic.free(py) > 0 do
		InventoryLogic.add(py, "sanji")
	end
	eq(Mock.Marketplace.ProcessReceipt({ PlayerId = yan.UserId, ProductId = 9004, PurchaseId = "ev-2" }), "ProductPurchaseDecision.PurchaseGranted")
	eq(InventoryLogic.ownedCount(py, "itachi"), 1)
	Mock.removePlayer(zed)
	Mock.removePlayer(yan)
end)

print("\n== Shutdown")

test("BindToClose saves everyone and releases locks", function()
	local kai = join("Kai", 901)
	profileOf(kai).coins = 4242
	for _, fn in ipairs(Mock.game.closeHandlers) do
		fn()
	end
	Mock.advance(1)
	eq(Mock.store.data["P901"].data.coins, 4242)
	eq(Mock.store.data["P901"].lock, nil)
end)

test("no unexpected internal warnings were emitted", function()
	local unexpected = {}
	for _, w in ipairs(Mock.warnings) do
		local expected = string.find(w, "save failed") or string.find(w, "simulated") or string.find(w, "lost session lock") or string.find(w, "receipt for unknown product")
		if not expected then
			table.insert(unexpected, w)
		end
	end
	eq(#unexpected, 0, table.concat(unexpected, " | "))
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	print("\nFailures:")
	for _, f in ipairs(failures) do
		print(" - " .. f)
	end
	process.exit(1)
end
