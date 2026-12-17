--!nocheck
-- Client smoke test: boots the REAL client (Main.client.luau and every UI module) against the
-- fake engine, connected to the REAL server code, then drives the UI: picks a starter, opens
-- every window with a rich profile, clicks buttons, opens a pack, receives trade payloads,
-- presses ability keys and ticks the HUD. Fails on any Lua error or "[UniBrawl UI]" warning.
-- Run with:  lune run tests/client_smoke

local process = require("@lune/process")
local Harness = require("./harness")
local Mock = require("./mock/roblox")

Harness.extraEnv = Mock.env

local shared = Harness.mount("src/shared", "Shared")
local server = Harness.mount("src/server", "Server")
local client = Harness.mount("src/client", "Client")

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
local function C(name)
	return Harness.require(client[name])
end

local Config = S("Config")
local Roster = S("Roster")
local InventoryLogic = S("InventoryLogic")

-- ---------------------------------------------------------------------------
local passed, failed = 0, 0
local failures = {}
local function test(name, fn)
	local errorsBefore = #Mock.errors
	local warningsBefore = #Mock.warnings
	local ok, err = pcall(fn)
	if ok and #Mock.errors > errorsBefore then
		ok = false
		err = "Lua error in a callback: " .. Mock.errors[#Mock.errors]
	end
	if ok then
		for i = warningsBefore + 1, #Mock.warnings do
			local w = Mock.warnings[i]
			if string.find(w, "UniBrawl UI") then
				ok = false
				err = "UI warning: " .. w
			end
		end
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

local function descendants(inst, out)
	out = out or {}
	for _, c in ipairs(inst._children) do
		table.insert(out, c)
		descendants(c, out)
	end
	return out
end
local function findAll(root, pred)
	local out = {}
	for _, d in ipairs(descendants(root)) do
		if pred(d) then
			table.insert(out, d)
		end
	end
	return out
end
local function find(root, pred)
	return findAll(root, pred)[1]
end
local function textHas(inst, needle)
	return type(inst.Text) == "string" and string.find(inst.Text, needle, 1, true) ~= nil
end
local function buttonWith(root, needle)
	return find(root, function(i)
		return i.ClassName == "TextButton" and textHas(i, needle)
	end)
end
local function labelWith(root, needle)
	return find(root, function(i)
		return i.ClassName == "TextLabel" and textHas(i, needle)
	end)
end
local function click(btn)
	truthy(btn, "button to click was not found")
	btn.Activated:Fire()
	Mock.advance(0.4)
end

-- ---------------------------------------------------------------------------
Harness.runScript("src/server/Main.server.luau", server)
local Remotes = V("Remotes")
local DataService = V("DataService")
local PlayerState = V("PlayerState")

local me = Mock.addPlayer("Me", 4242)
Mock.advance(0.5) -- the server pushes state before the client script exists (real race)
Mock.setLocalPlayer(me)
Harness.runScript("src/client/Main.client.luau", client)
Mock.advance(0.5)

local gui = me:FindFirstChild("PlayerGui"):FindFirstChild("UniBrawlUI")
local Windows = C("Windows")
local State = C("State")
local PackReveal = C("PackReveal")

print("\n== Client boot")

test("client boots without errors and builds the HUD", function()
	truthy(gui, "ScreenGui created")
	eq(#Mock.errors, 0)
	C("Hud") -- already loaded by Main.client
	Mock.Run.Heartbeat:Fire(0.2)
	Mock.Run.Heartbeat:Fire(0.2)
	truthy(labelWith(gui, "Coins 0"), "coins label")
	truthy(labelWith(gui, "Rank Rookie"), "rank label")
	truthy(labelWith(gui, "No character equipped"))
	truthy(labelWith(gui, "Lobby - safe zone"), "lobby indicator")
end)

test("the first GetState reached the client store", function()
	eq(State.get("coins"), 0)
	eq(State.get("flags").starterClaimed, false)
	eq(#State.get("quests").daily, 4)
end)

print("\n== Starter overlay")

local starterOverlay
test("the starter picker is shown to a new player with the 5 starters", function()
	starterOverlay = find(gui, function(i)
		return i.ClassName == "Frame" and i.ZIndex == 60
	end)
	truthy(starterOverlay and starterOverlay.Visible, "overlay visible")
	for _, id in ipairs(Roster.Starters) do
		truthy(buttonWith(starterOverlay, Roster.displayName(Roster.Chars[id])), "starter button " .. id)
	end
end)

test("clicking a starter picks it on the server and hides the overlay", function()
	click(buttonWith(starterOverlay, "Loffy"))
	Mock.advance(0.5)
	eq(starterOverlay.Visible, false)
	local p = DataService.get(me)
	eq(InventoryLogic.used(p), 1)
	truthy(p.equippedUid)
	truthy(State.get("chars")[p.equippedUid], "client store has the character")
	Mock.Run.Heartbeat:Fire(0.2)
	truthy(labelWith(gui, "Loffy  Lv.1"), "HUD shows the character")
end)

-- a rich profile that exercises every branch of the UI
local profile = DataService.get(me)
local function populate()
	profile.coins = 123456
	profile.sp = 3000
	profile.kills = 77
	profile.worldKills = { metropolis = 13, blocky = 4 }
	profile.extraSlots = 10
	profile.afkTier = 2
	profile.pity = { rare = 12, legendary = 33 }
	profile.packs = { common = 2, legendary_big_three = 1 }
	profile.packsPaid = { common = 1 }
	profile.potions = { owned = { x1_2 = 1, x2 = 2 }, activeMult = 1.5, remaining = 321 }
	profile.events.tokens.big_three = 640
	profile.settings.autoSellMaxRarity = 2
	profile.settings.autoSellDupes = true
	local skinned = InventoryLogic.add(profile, "zoro", { skin = "zoro_golden" })
	skinned.level = 12
	skinned.xp = 80
	local awakened = InventoryLogic.add(profile, "goku")
	awakened.awakened = true
	awakened.level = 20
	local inProgress = InventoryLogic.add(profile, "naruto")
	inProgress.level = 6
	inProgress.aq = { step = 2, p = 1 }
	local readyToStart = InventoryLogic.add(profile, "ichigo")
	readyToStart.level = 5
	local locked = InventoryLogic.add(profile, "ironman")
	locked.locked = true
	InventoryLogic.add(profile, "sanji")
	InventoryLogic.add(profile, "sanji")
	InventoryLogic.add(profile, "itachi", { rb = true })
	-- quest progress: one finished, one claimed, rest partial
	profile.quests.daily[1].p = 3
	profile.quests.daily[2].p = 1e6
	profile.quests.weekly[1].p = 2
	profile.quests.event[1].p = 1e6
	profile.quests.event[2].claimed = true
	for _, g in ipairs(S("Snapshot").Groups) do
		PlayerState.mark(me, g)
	end
	Mock.advance(0.6)
end

test("a rich profile reaches the client", function()
	populate()
	eq(State.get("coins"), 123456)
	eq(State.get("slots").used, 9)
	eq(State.get("potions").activeMult, 1.5)
	eq(State.get("eventTokens").big_three, 640)
end)

print("\n== Every window opens, with no UI errors")

for _, id in ipairs({ "shop", "inventory", "quests", "upgrades", "worlds", "event", "players" }) do
	test("window '" .. id .. "' opens and renders content", function()
		Windows.open(id)
		Mock.advance(0.4)
		eq(Windows.current(), id)
		local frame = find(gui, function(i)
			return i.Name == "Window_" .. id
		end)
		truthy(frame and frame.Visible, "visible")
		local buttons = findAll(frame, function(i)
			return i.ClassName == "TextButton"
		end)
		truthy(#buttons >= 1, "has buttons (" .. #buttons .. ")")
		-- state changes while open must not throw either
		State.merge({})
		Mock.advance(0.4)
		Windows.close()
	end)
end

test("inventory shows every owned character and a detail pane", function()
	Windows.open("inventory")
	Mock.advance(0.4)
	local frame = find(gui, function(i)
		return i.Name == "Window_inventory"
	end)
	local cards = findAll(frame, function(i)
		return i.ClassName == "TextButton" and i.Text == ""
	end)
	eq(#cards, 9)
	click(cards[1])
	truthy(buttonWith(frame, "Equip") or buttonWith(frame, "Equipped"), "detail pane")
	-- select the in-progress awakening character and the ready-to-start one
	for _, card in ipairs(findAll(frame, function(i)
		return i.ClassName == "TextButton" and i.Text == ""
	end)) do
		click(card)
	end
	truthy(labelWith(frame, "Slots 9/40"), "slots header")
	Windows.close()
end)

print("\n== Clicking through the UI")

test("inventory: equip, lock, mark/sell, start awakening, bulk dupes", function()
	Windows.open("inventory")
	Mock.advance(0.4)
	local frame = find(gui, function(i)
		return i.Name == "Window_inventory"
	end)
	local function cardsNow()
		return findAll(frame, function(i)
			return i.ClassName == "TextButton" and i.Text == ""
		end)
	end
	-- the ichigo card (level 5, awakening not started): find it by its detail text
	local started = false
	for _, card in ipairs(cardsNow()) do
		click(card)
		local b = buttonWith(frame, "Start awakening quest")
		if b then
			click(b)
			started = true
			break
		end
	end
	truthy(started, "found a character that can start awakening")
	local freshQuests = 0
	for _, inst in pairs(profile.chars) do
		if inst.aq and inst.aq.step == 1 and inst.aq.p == 0 then
			freshQuests += 1
		end
	end
	truthy(freshQuests >= 1, "server started an awakening quest")
	local lockBtn = buttonWith(frame, "Lock") or buttonWith(frame, "Unlock")
	click(lockBtn)
	local mark = buttonWith(frame, "Mark to sell")
	if mark then
		click(mark)
		click(buttonWith(frame, "Sell marked"))
	end
	click(buttonWith(frame, "Dupes <= Common"))
	Windows.close()
end)

test("an open window is only rebuilt when state it reads changes (clicks are not lost)", function()
	Windows.open("inventory")
	Mock.advance(0.4)
	local frame = find(gui, function(i)
		return i.Name == "Window_inventory"
	end)
	local card = find(frame, function(i)
		return i.ClassName == "TextButton" and i.Text == ""
	end)
	truthy(card and card.Parent ~= nil)
	State.merge({ coins = 999, afkTier = 3, quests = State.get("quests") }) -- unrelated to the inventory
	Mock.advance(0.5)
	truthy(card.Parent ~= nil, "card survived unrelated updates")
	State.merge({ chars = State.get("chars") }) -- the inventory reads this
	Mock.advance(0.5)
	eq(card.Parent, nil, "window rebuilt after a relevant change")
	State.merge({}) -- forced refresh (attribute-driven) always rebuilds
	Mock.advance(0.5)
	Windows.close()
end)

test("shop: buy + open shows 5 face-down cards, picking reveals all 5", function()
	profile.settings.autoSellMaxRarity = 7
	while InventoryLogic.free(profile) < 2 do
		for uid in pairs(profile.chars) do
			if uid ~= profile.equippedUid then
				InventoryLogic.remove(profile, uid)
				break
			end
		end
	end
	PlayerState.mark(me, "inventory", "settings")
	Mock.advance(0.5)
	Windows.open("shop")
	Mock.advance(0.4)
	local frame = find(gui, function(i)
		return i.Name == "Window_shop"
	end)
	truthy(labelWith(frame, "Odds per card"), "odds shown")
	truthy(labelWith(frame, "Pity:"), "pity shown")
	click(buttonWith(frame, "Buy + Open"))
	local overlay = find(gui, function(i)
		return i.ClassName == "Frame" and i.ZIndex == 40
	end)
	truthy(overlay and overlay.Visible, "reveal overlay visible")
	local cards = findAll(overlay, function(i)
		return i.ClassName == "TextButton" and i.Text == "?"
	end)
	eq(#cards, 5, "five face-down cards")
	click(cards[2])
	local revealed = findAll(overlay, function(i)
		return i.ClassName == "TextButton" and i.Text ~= "?" and i.Text ~= "Continue"
	end)
	eq(#revealed, 5, "all five revealed")
	local cont = buttonWith(overlay, "Continue")
	truthy(cont and cont.Visible)
	click(cont)
	eq(overlay.Visible, false)
	Windows.close()
end)

test("a pack the server still holds is shown again automatically", function()
	local reply = Remotes.Request.OnServerInvoke(me, "QuickOpen", { pack = "common" })
	truthy(reply.ok, tostring(reply.err))
	Mock.advance(0.6) -- state push carries hasPending
	local overlay = find(gui, function(i)
		return i.ClassName == "Frame" and i.ZIndex == 40
	end)
	truthy(overlay.Visible, "recovered overlay")
	truthy(PackReveal.isVisible())
	local cards = findAll(overlay, function(i)
		return i.ClassName == "TextButton" and i.Text == "?"
	end)
	eq(#cards, 5)
	click(cards[5])
	click(buttonWith(overlay, "Continue"))
	eq(profile.pending, nil)
end)

test("a transient pick failure keeps the cards on screen so the player can retry", function()
	local reply = Remotes.Request.OnServerInvoke(me, "QuickOpen", { pack = "common" })
	truthy(reply.ok, tostring(reply.err))
	Mock.advance(0.6)
	local overlay = find(gui, function(i)
		return i.ClassName == "Frame" and i.ZIndex == 40
	end)
	truthy(overlay.Visible)
	-- exhaust this action's rate limiter (bad indexes are rejected but still use up tokens)
	for _ = 1, 12 do
		Remotes.Request.OnServerInvoke(me, "ChoosePackCard", { index = 99 })
	end
	local cards = findAll(overlay, function(i)
		return i.ClassName == "TextButton" and i.Text == "?"
	end)
	cards[1].Activated:Fire()
	Mock.advance(0.01)
	truthy(overlay.Visible, "overlay stays open after 'Slow down.'")
	Mock.advance(5)
	cards = findAll(overlay, function(i)
		return i.ClassName == "TextButton" and i.Text == "?"
	end)
	click(cards[1])
	eq(profile.pending, nil)
	click(buttonWith(overlay, "Continue"))
end)

test("upgrades and quests windows: buy, use potion, claim, auto-rip toggle", function()
	profile.coins = 500000
	PlayerState.mark(me, "wallet")
	Mock.advance(0.5)
	Windows.open("upgrades")
	Mock.advance(0.4)
	local frame = find(gui, function(i)
		return i.Name == "Window_upgrades"
	end)
	click(buttonWith(frame, "Upgrade to"))
	click(buttonWith(frame, "slots  ("))
	click(buttonWith(frame, "Buy 1,500"))
	click(buttonWith(frame, "START auto-rip"))
	truthy(me:GetAttribute("AutoRip") == true, "auto-rip started")
	Mock.advance(3)
	click(buttonWith(frame, "STOP auto-rip"))
	click(buttonWith(frame, "tap to change"))
	Windows.close()

	Windows.open("quests")
	Mock.advance(0.4)
	local qframe = find(gui, function(i)
		return i.Name == "Window_quests"
	end)
	local claim = buttonWith(qframe, "Claim")
	truthy(claim, "a finished quest can be claimed")
	click(claim)
	Windows.close()
end)

test("worlds, event and players windows", function()
	Windows.open("worlds")
	Mock.advance(0.4)
	local frame = find(gui, function(i)
		return i.Name == "Window_worlds"
	end)
	local enter = findAll(frame, function(i)
		return i.ClassName == "TextButton" and i.Text == "Enter"
	end)[1]
	truthy(enter, "enter button")
	Windows.close()

	Windows.open("event")
	Mock.advance(0.4)
	local eframe = find(gui, function(i)
		return i.Name == "Window_event"
	end)
	truthy(labelWith(eframe, "The Big Three"), "event title")
	truthy(labelWith(eframe, "Big Three Tokens: "), "tokens")
	Windows.close()

	local other = Mock.addPlayer("Other", 5151)
	Mock.advance(0.6)
	Windows.open("players")
	Mock.advance(0.4)
	local pframe = find(gui, function(i)
		return i.Name == "Window_players"
	end)
	truthy(labelWith(pframe, "Other"), "other player listed")
	click(buttonWith(pframe, "Trade"))
	click(buttonWith(pframe, "+500 bounty"))
	truthy(DataService.get(other), "other player loaded")
	Windows.close()
	Mock.removePlayer(other)
	Mock.advance(0.5)
end)

print("\n== Trade UI, combat input and HUD")

test("trade request / update / closed payloads render", function()
	local push = Remotes.Push
	push:FireClient(me, "Trade", { kind = "request", fromUserId = 777, fromName = "Pal", seconds = 30 })
	Mock.advance(0.2)
	local req = find(gui, function(i)
		return i.ClassName == "Frame" and i.ZIndex == 45
	end)
	truthy(req, "request prompt")
	click(buttonWith(req, "Decline"))
	local update = {
		kind = "update",
		id = "t1",
		version = 3,
		confirming = true,
		confirmSeconds = 3,
		me = { userId = 4242, name = "Me", ready = true, offer = { { uid = "c1", id = "zoro", level = 2, rb = false } } },
		them = { userId = 777, name = "Pal", ready = false, offer = { { uid = "c9", id = "luffy", level = 1, rb = true, skin = "luffy_golden" } } },
	}
	push:FireClient(me, "Trade", update)
	Mock.advance(0.2)
	local win = find(gui, function(i)
		return i.ClassName == "Frame" and i.ZIndex == 31
	end)
	truthy(win and win.Visible, "trade window")
	truthy(labelWith(win, "Trading with Pal"))
	truthy(buttonWith(win, "Unready"), "my ready state")
	click(buttonWith(win, "Cancel trade"))
	push:FireClient(me, "Trade", { kind = "closed", result = "done", message = "Trade complete!" })
	Mock.advance(0.2)
	eq(win.Visible, false)
end)

test("ability keys, mouse and touch input reach the server; HUD shows cooldowns and ult", function()
	-- go to a world with a character so abilities are allowed
	profile.sp = 3000
	local r = Remotes.Request.OnServerInvoke(me, "EnterWorld", { world = "metropolis" })
	truthy(r.ok, tostring(r.err))
	Mock.advance(4)
	Windows.close()
	local UIS = Mock.services.UserInputService
	local Enum = Mock.env.Enum
	local function key(code)
		UIS.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = code }, false)
		Mock.advance(0.2)
	end
	key(Enum.KeyCode.Q)
	truthy(me:GetAttribute("CD_Q") ~= nil, "Q reached the server")
	key(Enum.KeyCode.E)
	truthy(me:GetAttribute("CD_E") ~= nil, "E reached the server")
	-- a key pressed while typing/over UI (gameProcessed) is ignored
	local before = me:GetAttribute("CD_R")
	UIS.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.R }, true)
	Mock.advance(0.2)
	eq(me:GetAttribute("CD_R"), before)
	-- hold the mouse button: repeats M1
	UIS.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 }, false)
	Mock.advance(0.7)
	Mock.Run.Heartbeat:Fire(0.3)
	UIS.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
	truthy(me:GetAttribute("CD_M1") ~= nil)
	-- abilities are blocked while a window is open
	Windows.open("shop")
	local cdBefore = me:GetAttribute("CD_F")
	key(Enum.KeyCode.F)
	eq(me:GetAttribute("CD_F"), cdBefore)
	Windows.close()
	-- ultimate + awakened HUD states
	me:SetAttribute("Ult", 100)
	for _ = 1, 3 do
		Mock.Run.Heartbeat:Fire(0.2)
	end
	truthy(labelWith(gui, "100%"), "ult meter text")
	me:SetAttribute("Awakened", true)
	me:SetAttribute("AwakenEnd", Mock.now() + 12)
	me:SetAttribute("AfkActive", true)
	me:SetAttribute("AfkPerMin", 7.5)
	Mock.Run.Heartbeat:Fire(0.2)
	Mock.Run.Heartbeat:Fire(0.2)
end)

test("dash, hit numbers and screen shake payloads are handled; bad payloads are ignored", function()
	local push = Remotes.Push
	local V3 = Mock.Vector3
	push:FireClient(me, "Dash", { dir = V3.new(1, 0, 0), speed = 100, duration = 0.2 })
	Mock.advance(0.1)
	Mock.Run.Heartbeat:Fire(0.05)
	Mock.advance(0.5)
	Mock.Run.Heartbeat:Fire(0.05)
	push:FireClient(me, "Fx", { kind = "hit", pos = V3.new(0, 3, 0), amount = 42 })
	push:FireClient(me, "Fx", { kind = "shake", amount = 1 })
	push:FireClient(me, "Dash", "garbage")
	push:FireClient(me, "Dash", { dir = "x", speed = {}, duration = true })
	push:FireClient(me, "Fx", 5)
	push:FireClient(me, "Fx", { kind = "hit", pos = "no", amount = "no" })
	push:FireClient(me, "Trade", { kind = "update" }) -- malformed: must not crash the whole client
	push:FireClient(me, "Notify", { text = "hello", kind = "success" })
	push:FireClient(me, "Reveal", { auto = true, stopped = "Out of coins" })
	push:FireClient(me, "Bounties", { { userId = 1, name = "X", total = 5000 } })
	Mock.advance(1)
end)

test("auto-rip results are shown as toasts", function()
	push = Remotes.Push
	push:FireClient(me, "Reveal", {
		auto = true,
		reveal = { chosen = 1, cards = {}, pity = false, received = { id = "luffy", rarity = "rare", sold = true, coins = 150 } },
	})
	Mock.advance(0.3)
	truthy(labelWith(gui, "Auto-rip:"), "toast")
end)

print("\n== Metropolis mood (local lighting)")

-- These run last: they move the player around and replace the character.
local Lighting = Mock.game:GetService("Lighting")
local Mood = C("MetropolisMood")
local moodPreset = Mood.Presets[Mood.ActivePreset]

-- 0.5 s is one position poll; the extra time lets the fade finish
local function poll()
	Mock.Run.Heartbeat:Fire(0.5)
end
local function settle()
	poll()
	Mock.Run.Heartbeat:Fire(2)
end
-- gives Lighting recognisable values and returns a check that they are all back
local function lightingBaseline()
	local base = {}
	local n = 0
	for prop in pairs(moodPreset.lighting) do
		n += 1
		base[prop] = if type(moodPreset.lighting[prop]) == "number" then 0.137 + n else Mock.env.Color3.new(n / 100, 0, 0)
		Lighting[prop] = base[prop]
	end
	local children = #Lighting:GetChildren()
	return base, function()
		for prop, value in pairs(base) do
			eq(Lighting[prop], value, "Lighting." .. prop .. " restored")
		end
		eq(#Lighting:GetChildren(), children, "only the original effects are left")
	end
end

test("Metropolis lighting applies on entry and is exactly undone for the lobby and other worlds", function()
	Mock.teleport(me, 0, 3, 0)
	settle()
	eq(#Lighting:GetChildren(), 0, "nothing left over in the lobby")
	local _, checkRestored = lightingBaseline()
	for _, outsideX in ipairs({ 0, 2000 }) do -- the lobby, then world 2
		Mock.teleport(me, 1000, 3, 0)
		settle()
		for prop, value in pairs(moodPreset.lighting) do
			eq(Lighting[prop], value, "Lighting." .. prop .. " applied")
		end
		truthy(Lighting:FindFirstChildOfClass("Atmosphere"), "atmosphere")
		for className in pairs(moodPreset.effects) do
			truthy(Lighting:FindFirstChildOfClass(className), className)
		end
		Mock.teleport(me, outsideX, 3, 0)
		settle()
		checkRestored()
	end
end)

test("Metropolis lighting survives mid-fade re-entry, an existing Atmosphere and a respawn", function()
	local atmosphere = Mock.env.Instance.new("Atmosphere")
	atmosphere.Density = 0.777
	atmosphere.Parent = Lighting
	local base, checkRestored = lightingBaseline()

	-- in, out and in again without ever letting a fade finish
	for _, x in ipairs({ 1000, 0, 1000 }) do
		Mock.teleport(me, x, 3, 0)
		poll()
		truthy(Lighting.ClockTime ~= base.ClockTime and Lighting.ClockTime ~= moodPreset.lighting.ClockTime, "still mid-fade")
	end
	settle()
	eq(atmosphere.Density, moodPreset.atmosphere.Density, "the existing atmosphere is retuned")
	local atmospheres = 0
	for _, child in ipairs(Lighting:GetChildren()) do
		if child.ClassName == "Atmosphere" then
			atmospheres += 1
		end
	end
	eq(atmospheres, 1, "no second atmosphere")

	-- no character: keep the look; respawned in the lobby: restore it
	local character = me.Character
	me.Character = nil
	settle()
	eq(Lighting.ClockTime, moodPreset.lighting.ClockTime, "kept while respawning")
	me.Character = character
	Mock.spawnCharacter(me)
	settle()
	checkRestored()
	eq(atmosphere.Density, 0.777, "the existing atmosphere is restored")
	atmosphere:Destroy()
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	print("\nFailures:")
	for _, f in ipairs(failures) do
		print(" - " .. f)
	end
	process.exit(1)
end
