--!strict
-- Inventory: character grid, details, equip / lock / sell, bulk duplicate sale and the
-- awakening quest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared:WaitForChild("Abilities"))
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Net = require(Shared:WaitForChild("Net"))
local Quests = require(Shared:WaitForChild("Quests"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Roster = require(Shared:WaitForChild("Roster"))
local Stats = require(Shared:WaitForChild("Stats"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action

return function(content: Frame): () -> ()
	local selected: string? = nil
	local marked: { [string]: boolean } = {}
	local confirmUntil = 0

	local header = UIKit.frame(content, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 0), UIKit.Theme.bg)
	header.BackgroundTransparency = 1
	local gridHolder = UIKit.scroll(content, UDim2.new(0, 560, 1, -48), UDim2.fromOffset(0, 46))
	local grid = UIKit.grid(gridHolder, Vector2.new(104, 118), 8)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	UIKit.padding(gridHolder, 6)
	local detail = UIKit.frame(content, UDim2.new(1, -570, 1, -48), UDim2.fromOffset(570, 46), UIKit.Theme.panel)
	UIKit.corner(detail, 8)

	local function act(action: string, payload: { [string]: any }?, okText: string?): Net.Reply?
		local reply = Api.call(action, payload)
		if not reply.ok then
			Notify.show(reply.err or "Failed.", "error")
			return nil
		end
		if okText ~= nil then
			Notify.show(okText, "success")
		end
		return reply
	end

	local function markedList(): { string }
		local out: { string } = {}
		local chars = State.get("chars") or {}
		for uid in pairs(marked) do
			if chars[uid] ~= nil then
				table.insert(out, uid)
			else
				marked[uid] = nil
			end
		end
		return out
	end

	local function sellMarked()
		local uids = markedList()
		if #uids == 0 then
			return
		end
		local chars = State.get("chars") or {}
		local high = false
		for _, uid in ipairs(uids) do
			local def = Roster.get(chars[uid].id)
			if def ~= nil and Rarity.index(def.rarity) >= 4 then
				high = true
			end
		end
		if high and os.clock() > confirmUntil then
			confirmUntil = os.clock() + 6
			Notify.show("You marked Legendary or higher characters. Press Sell again to confirm.", "warn")
			return
		end
		local reply = act(A.SellChars, { uids = uids })
		if reply ~= nil then
			marked = {}
			Notify.show("Sold " .. tostring(reply.count) .. " characters for " .. Helpers.coins(reply.coins :: number) .. " coins.", "success")
		end
	end

	local function buildHeader()
		UIKit.clear(header)
		local slots = State.get("slots") or { used = 0, max = Config.Inventory.BaseSlots }
		local label = UIKit.label(header, "Slots " .. slots.used .. "/" .. slots.max, UDim2.fromOffset(130, 34), UDim2.fromOffset(4, 3), 18)
		label.Font = Enum.Font.GothamBold
		if slots.used >= slots.max then
			label.TextColor3 = UIKit.Theme.bad
		end
		local chars = State.get("chars") or {}
		local total = 0
		local count = 0
		for uid in pairs(marked) do
			local inst = chars[uid]
			if inst ~= nil then
				local def = Roster.get(inst.id)
				if def ~= nil then
					total += Economy.sellValue(def.rarity, inst.skin ~= nil)
					count += 1
				end
			end
		end
		local sell = UIKit.button(
			header,
			"Sell marked (" .. count .. ")  +" .. Helpers.coins(total),
			UDim2.fromOffset(210, 32),
			UDim2.fromOffset(140, 4),
			if count > 0 then UIKit.Theme.bad else UIKit.Theme.panel2,
			sellMarked
		)
		sell.TextSize = 14
		local x = 360
		for _, r in ipairs({ { 1, "Dupes <= Common" }, { 2, "<= Rare" }, { 3, "<= Epic" } }) do
			local b = UIKit.button(header, r[2] :: string, UDim2.fromOffset(if r[1] == 1 then 130 else 90, 32), UDim2.fromOffset(x, 4), UIKit.Theme.panel2, function()
				local reply = act(A.SellDuplicates, { maxRarity = r[1] })
				if reply ~= nil then
					Notify.show("Sold " .. tostring(reply.count) .. " duplicates for " .. Helpers.coins(reply.coins :: number) .. " coins.", "success")
				end
			end)
			b.TextSize = 13
			x += if r[1] == 1 then 136 else 96
		end
	end

	local function buildDetail(inst: { [string]: any }?)
		UIKit.clear(detail)
		if inst == nil then
			UIKit.label(detail, "Select a character.", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 10), 16, UIKit.Theme.muted)
			return
		end
		local def = Roster.get(inst.id)
		if def == nil then
			return
		end
		local rcolor = UIKit.rarityColor(def.rarity)
		local name = UIKit.label(detail, Roster.displayName(def), UDim2.new(1, -16, 0, 28), UDim2.fromOffset(8, 6), 22, rcolor)
		name.Font = Enum.Font.GothamBold
		local skin = Roster.skinInfo(inst.skin)
		local sub = Helpers.rarityName(def.rarity) .. "  |  " .. Roster.ipName(def.ip) .. "  |  " .. def.element
		if skin ~= nil then
			sub ..= "\nSkin: " .. skin.name
		end
		UIKit.label(detail, sub, UDim2.new(1, -16, 0, 34), UDim2.fromOffset(8, 34), 13, UIKit.Theme.muted)

		-- level / xp
		local level = inst.level or 1
		local maxLevel = Config.Inventory.MaxLevel
		local xpText = if level >= maxLevel then "MAX" else ((inst.xp or 0) .. "/" .. Economy.xpToNext(level) .. " xp")
		UIKit.label(detail, "Level " .. level .. "   " .. xpText, UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 72), 15)
		local frac = if level >= maxLevel then 1 else (inst.xp or 0) / Economy.xpToNext(level)
		UIKit.progressBar(detail, UDim2.new(1, -16, 0, 8), UDim2.fromOffset(8, 94), frac, UIKit.Theme.accent)

		-- passive + abilities
		local passiveInfo = Stats.Passives[Abilities.passiveFor(def)]
		local lines: { string } = {}
		if passiveInfo ~= nil then
			table.insert(lines, "Passive - " .. passiveInfo.name .. ": " .. passiveInfo.description)
		end
		for _, slot in ipairs(Abilities.Slots) do
			local cd = if slot == "M1" then "" else (" (" .. Abilities.baseCooldown(slot) .. "s)")
			table.insert(lines, slot .. cd .. "  " .. Abilities.displayName(def, slot))
		end
		table.insert(lines, "G  Awakened form (100% ult)")
		UIKit.label(detail, table.concat(lines, "\n"), UDim2.new(1, -16, 0, 150), UDim2.fromOffset(8, 106), 13, UIKit.Theme.text).TextYAlignment = Enum.TextYAlignment.Top

		-- awakening
		local y = 262
		if inst.awakened then
			UIKit.label(detail, "AWAKENED - Final Form unlocked", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, y), 15, UIKit.Theme.warn)
		elseif inst.aq ~= nil then
			local step = Quests.AwakeningSteps[inst.aq.step]
			if step ~= nil then
				UIKit.label(
					detail,
					"Awakening " .. inst.aq.step .. "/" .. #Quests.AwakeningSteps .. ": " .. step.name .. "  (" .. math.floor(inst.aq.p) .. "/" .. step.target .. ")",
					UDim2.new(1, -16, 0, 36),
					UDim2.fromOffset(8, y),
					13,
					UIKit.Theme.warn
				)
			end
		elseif level >= Config.Inventory.AwakeningMinLevel then
			UIKit.button(detail, "Start awakening quest", UDim2.new(1, -16, 0, 28), UDim2.fromOffset(8, y), UIKit.Theme.warn, function()
				act(A.StartAwakening, { uid = inst.uid })
			end)
		else
			UIKit.label(detail, "Reach level " .. Config.Inventory.AwakeningMinLevel .. " to start the awakening quest.", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, y), 13, UIKit.Theme.muted)
		end

		-- buttons
		local isEquipped = State.get("equippedUid") == inst.uid
		local by = 304
		UIKit.button(
			detail,
			if isEquipped then "Equipped" else "Equip",
			UDim2.fromOffset(120, 34),
			UDim2.fromOffset(8, by),
			if isEquipped then UIKit.Theme.good else UIKit.Theme.accent,
			function()
				if not isEquipped then
					act(A.Equip, { uid = inst.uid })
				end
			end
		)
		UIKit.button(detail, if inst.locked then "Unlock" else "Lock", UDim2.fromOffset(70, 34), UDim2.fromOffset(134, by), UIKit.Theme.panel2, function()
			act(A.ToggleLock, { uid = inst.uid })
		end)
		local isMarked = marked[inst.uid] == true
		local value = Economy.sellValue(def.rarity, inst.skin ~= nil)
		UIKit.button(
			detail,
			if isMarked then "Unmark sale" else ("Mark to sell +" .. Helpers.coins(value)),
			UDim2.fromOffset(100, 34),
			UDim2.fromOffset(210, by),
			if isMarked then UIKit.Theme.bad else UIKit.Theme.panel2,
			function()
				if isMarked then
					marked[inst.uid] = nil
				else
					marked[inst.uid] = true
				end
				buildHeader()
				buildDetail(inst)
			end
		).TextSize = 12
	end

	local function refresh()
		buildHeader()
		UIKit.clear(gridHolder)
		local list = Helpers.sortedChars()
		local equippedUid = State.get("equippedUid")
		local selectedInst: { [string]: any }? = nil
		for index, inst in ipairs(list) do
			if inst.uid == selected then
				selectedInst = inst
			end
			local def = Roster.get(inst.id)
			if def ~= nil then
				local rcolor = UIKit.rarityColor(def.rarity)
				local card = Instance.new("TextButton")
				card.Text = ""
				card.BackgroundColor3 = UIKit.Theme.panel
				card.BorderSizePixel = 0
				card.LayoutOrder = index
				card.Parent = gridHolder
				UIKit.corner(card, 8)
				UIKit.stroke(card, rcolor, if inst.uid == selected then 4 else 2)
				local nm = UIKit.label(card, Roster.displayName(def), UDim2.new(1, -8, 0, 52), UDim2.fromOffset(4, 6), 14, rcolor)
				nm.Font = Enum.Font.GothamBold
				nm.TextXAlignment = Enum.TextXAlignment.Center
				UIKit.label(card, "Lv " .. (inst.level or 1), UDim2.new(1, -8, 0, 18), UDim2.fromOffset(4, 62), 13, UIKit.Theme.text).TextXAlignment = Enum.TextXAlignment.Center
				local tags: { string } = {}
				if equippedUid == inst.uid then
					table.insert(tags, "EQUIPPED")
				end
				if inst.awakened then
					table.insert(tags, "*")
				end
				if inst.locked then
					table.insert(tags, "LOCK")
				end
				if inst.skin ~= nil then
					table.insert(tags, "SKIN")
				end
				if marked[inst.uid] then
					table.insert(tags, "SELL")
				end
				local tagLabel = UIKit.label(card, table.concat(tags, " "), UDim2.new(1, -8, 0, 32), UDim2.fromOffset(4, 82), 11, UIKit.Theme.warn)
				tagLabel.TextXAlignment = Enum.TextXAlignment.Center
				card.Activated:Connect(function()
					selected = inst.uid
					refresh()
				end)
			end
		end
		buildDetail(selectedInst)
	end

	return refresh
end
