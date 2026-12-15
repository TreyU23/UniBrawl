--!strict
-- AFK income, inventory slots, luck potions and the auto-rip / auto-sell settings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Luck = require(Shared:WaitForChild("Luck"))
local Net = require(Shared:WaitForChild("Net"))
local Packs = require(Shared:WaitForChild("Packs"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Util = require(Shared:WaitForChild("Util"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action
local localPlayer = Players.LocalPlayer

local function act(action: string, payload: { [string]: any }?)
	local reply = Api.call(action, payload)
	if not reply.ok then
		Notify.show(reply.err or "Failed.", "error")
	end
end

return function(content: Frame): () -> ()
	local left = UIKit.scroll(content, UDim2.new(0.5, -5, 1, 0), UDim2.fromOffset(0, 0))
	UIKit.list(left, 8)
	UIKit.padding(left, 8)
	local right = UIKit.scroll(content, UDim2.new(0.5, -5, 1, 0), UDim2.new(0.5, 5, 0, 0))
	UIKit.list(right, 8)
	UIKit.padding(right, 8)

	local function box(parent: Instance, height: number, title: string): Frame
		local f = UIKit.frame(parent, UDim2.new(1, -12, 0, height), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
		UIKit.corner(f, 8)
		local t = UIKit.label(f, title, UDim2.new(1, -16, 0, 24), UDim2.fromOffset(8, 4), 18)
		t.Font = Enum.Font.GothamBold
		return f
	end

	local function refresh()
		UIKit.clear(left)
		UIKit.clear(right)
		local coins = State.num("coins")

		-- AFK ---------------------------------------------------------------------
		local tier = State.num("afkTier")
		if tier < 1 then
			tier = 1
		end
		local afk = box(left, 150, "AFK coins")
		local rate = Economy.afkRate(tier)
		local mult = Economy.afkMultiplier(os.time())
		UIKit.label(
			afk,
			"Stand on the green AFK pad in the lobby.\nCurrent: " .. rate .. " coins/min" .. (if mult > 1 then (" x" .. mult .. " weekday bonus = " .. rate * mult .. "/min") else ""),
			UDim2.new(1, -16, 0, 50),
			UDim2.fromOffset(8, 30),
			14,
			UIKit.Theme.muted
		)
		local cost = Economy.afkUpgradeCost(tier)
		if cost ~= nil then
			UIKit.button(
				afk,
				"Upgrade to " .. Economy.afkRate(tier + 1) .. "/min  (" .. Helpers.coins(cost) .. " coins)",
				UDim2.new(1, -16, 0, 34),
				UDim2.fromOffset(8, 86),
				if coins >= cost then UIKit.Theme.accent else UIKit.Theme.panel2,
				function()
					act(A.BuyAfkUpgrade)
				end
			)
		else
			UIKit.label(afk, "Maximum AFK income reached!", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 90), 15, UIKit.Theme.good)
		end
		if localPlayer:GetAttribute("AfkActive") == true then
			UIKit.label(afk, "Earning AFK coins right now", UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 126), 13, UIKit.Theme.good)
		end

		-- slots -------------------------------------------------------------------------
		local slots = State.get("slots") or { used = 0, max = Config.Inventory.BaseSlots, extra = 0 }
		local slotBox = box(left, 130, "Inventory slots  " .. slots.used .. "/" .. slots.max)
		if (slots.extra or 0) >= Config.Inventory.MaxExtraSlots then
			UIKit.label(slotBox, "Maximum slots reached.", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 40), 15, UIKit.Theme.good)
		else
			local price = Economy.slotPrice(math.floor((slots.extra or 0) / Config.Inventory.SlotsPerPurchase))
			UIKit.button(
				slotBox,
				"+" .. Config.Inventory.SlotsPerPurchase .. " slots  (" .. Helpers.coins(price) .. " coins)",
				UDim2.new(1, -16, 0, 34),
				UDim2.fromOffset(8, 36),
				if coins >= price then UIKit.Theme.accent else UIKit.Theme.panel2,
				function()
					act(A.BuySlots)
				end
			)
			if Helpers.productAvailable("slots_plus") then
				UIKit.button(slotBox, "R$ " .. Config.Products.slots_plus.robux .. "  (+" .. Config.Inventory.SlotsPerPurchase .. " slots)", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 78), UIKit.Theme.good, function()
					act(A.BuyProduct, { key = "slots_plus" })
				end)
			end
		end

		-- luck potions -----------------------------------------------------------------
		local mult2, remaining = Helpers.luck()
		local potions = State.get("potions") or { owned = {} }
		local luckBox = box(right, 60 + #Luck.Tiers * 76, "Luck potions")
		local status = if remaining > 0 then ("ACTIVE: x" .. mult2 .. " for " .. Util.formatTime(remaining)) else "No potion active"
		UIKit.label(luckBox, status, UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, 28), 14, if remaining > 0 then UIKit.Theme.good else UIKit.Theme.muted)
		for i, t in ipairs(Luck.Tiers) do
			local y = 52 + (i - 1) * 76
			local owned = (potions.owned or {})[t.id] or 0
			UIKit.label(luckBox, t.name .. "   (you have " .. owned .. ")", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(8, y), 15)
			UIKit.button(luckBox, "Use", UDim2.new(0.28, 0, 0, 30), UDim2.fromOffset(8, y + 24), if owned > 0 then UIKit.Theme.good else UIKit.Theme.panel2, function()
				act(A.UsePotion, { tier = t.id })
			end)
			UIKit.button(luckBox, "Buy " .. Helpers.coins(t.coins), UDim2.new(0.34, 0, 0, 30), UDim2.new(0.31, 0, 0, y + 24), if coins >= t.coins then UIKit.Theme.accent else UIKit.Theme.panel2, function()
				act(A.BuyPotion, { tier = t.id })
			end)
			if Helpers.productAvailable(t.productKey) then
				UIKit.button(luckBox, "R$ " .. Config.Products[t.productKey].robux, UDim2.new(0.28, 0, 0, 30), UDim2.new(0.68, 0, 0, y + 24), UIKit.Theme.good, function()
					act(A.BuyProduct, { key = t.productKey })
				end)
			end
		end
		UIKit.label(luckBox, "Same potions stack time. Different potions cannot be combined.", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 30 + #Luck.Tiers * 76 + 24), 12, UIKit.Theme.muted)

		-- auto rip ---------------------------------------------------------------------
		local settings = State.get("settings") or { autoRipPack = "common", autoSellMaxRarity = 0, autoSellDupes = false }
		local auto = box(right, 250, "Auto-rip")
		local running = localPlayer:GetAttribute("AutoRip") == true
		local packDef = Packs.Defs[settings.autoRipPack]
		UIKit.button(auto, "Pack: " .. (if packDef then packDef.name else "?") .. "  (tap to change)", UDim2.new(1, -16, 0, 32), UDim2.fromOffset(8, 32), UIKit.Theme.panel2, function()
			local nextIndex = 1
			for i, id in ipairs(Packs.ShopOrder) do
				if id == settings.autoRipPack then
					nextIndex = i % #Packs.ShopOrder + 1
				end
			end
			act(A.SetSettings, { autoRipPack = Packs.ShopOrder[nextIndex] })
		end)
		local sellMax = settings.autoSellMaxRarity or 0
		local sellText = if sellMax == 0 then "Auto-sell by rarity: OFF" else ("Auto-sell: " .. Helpers.rarityName(Rarity.Ids[sellMax]) .. " and below")
		UIKit.button(auto, sellText .. "  (tap to change)", UDim2.new(1, -16, 0, 32), UDim2.fromOffset(8, 70), UIKit.Theme.panel2, function()
			act(A.SetSettings, { autoSellMaxRarity = (sellMax + 1) % (#Rarity.List + 1) })
		end)
		UIKit.button(
			auto,
			"Auto-sell duplicates: " .. (if settings.autoSellDupes then "ON" else "OFF"),
			UDim2.new(1, -16, 0, 32),
			UDim2.fromOffset(8, 108),
			if settings.autoSellDupes then UIKit.Theme.good else UIKit.Theme.panel2,
			function()
				act(A.SetSettings, { autoSellDupes = not settings.autoSellDupes })
			end
		)
		UIKit.button(
			auto,
			if running then "STOP auto-rip" else "START auto-rip",
			UDim2.new(1, -16, 0, 40),
			UDim2.fromOffset(8, 148),
			if running then UIKit.Theme.bad else UIKit.Theme.accent,
			function()
				act(A.SetAutoRip, { enabled = not running })
			end
		)
		UIKit.label(
			auto,
			"Buys the chosen pack with coins when you have none, picks a random card, sells what your rules match, and stops when slots or coins run out.",
			UDim2.new(1, -16, 0, 50),
			UDim2.fromOffset(8, 192),
			12,
			UIKit.Theme.muted
		)
	end

	-- the auto-rip toggle and AFK state live in attributes, so refresh on those too
	localPlayer:GetAttributeChangedSignal("AutoRip"):Connect(function()
		State.merge({})
	end)
	localPlayer:GetAttributeChangedSignal("AfkActive"):Connect(function()
		State.merge({})
	end)

	return refresh
end
