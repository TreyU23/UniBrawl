--!strict
-- Pack shop: normalized odds (what the server really rolls), buy/open, owned packs,
-- pity counters and the one-time Transcendent Select.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local PackLogic = require(Shared:WaitForChild("PackLogic"))
local Packs = require(Shared:WaitForChild("Packs"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Roster = require(Shared:WaitForChild("Roster"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local PackReveal = require(script.Parent:WaitForChild("PackReveal"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action

local function act(action: string, payload: { [string]: any }?, after: ((reply: Net.Reply) -> ())?)
	local reply = Api.call(action, payload)
	if not reply.ok then
		Notify.show(reply.err or "Failed.", "error")
	elseif after ~= nil then
		after(reply)
	end
end

return function(content: Frame): () -> ()
	local top = UIKit.frame(content, UDim2.new(1, 0, 0, 290), UDim2.fromOffset(0, 0), UIKit.Theme.bg)
	top.BackgroundTransparency = 1
	local bottom = UIKit.frame(content, UDim2.new(1, 0, 1, -300), UDim2.fromOffset(0, 300), UIKit.Theme.bg)
	bottom.BackgroundTransparency = 1

	local chooser: Frame? = nil

	local function showChooser()
		if chooser ~= nil then
			chooser:Destroy()
		end
		local f = UIKit.frame(content, UDim2.new(1, 0, 1, 0), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
		f.ZIndex = 20
		chooser = f
		local title = UIKit.label(f, "Choose your Transcendent character (one time)", UDim2.new(1, -120, 0, 30), UDim2.fromOffset(10, 4), 20)
		title.ZIndex = 21
		local close = UIKit.button(f, "Back", UDim2.fromOffset(90, 28), UDim2.new(1, -100, 0, 6), UIKit.Theme.bad, function()
			f:Destroy()
			chooser = nil
		end)
		close.ZIndex = 21
		local scroll = UIKit.scroll(f, UDim2.new(1, -20, 1, -50), UDim2.fromOffset(10, 40))
		scroll.ZIndex = 21
		UIKit.grid(scroll, Vector2.new(190, 54), 8)
		local pool = Roster.buildPool({ retired = Config.RetiredEventIds })
		for _, id in ipairs(pool.transcendent) do
			local b = UIKit.button(scroll, Helpers.charName(id), UDim2.fromOffset(190, 54), UDim2.fromOffset(0, 0), UIKit.Theme.panel2, function()
				act(A.ChooseTranscendent, { id = id }, function()
					f:Destroy()
					chooser = nil
					Notify.show("Transcendent character added!", "success")
				end)
			end)
			b.ZIndex = 22
			b.TextColor3 = UIKit.rarityColor("transcendent")
		end
	end

	local function refresh()
		UIKit.clear(top)
		UIKit.clear(bottom)

		local luck, _ = Helpers.luck()
		local pool = Roster.buildPool({ retired = Config.RetiredEventIds })
		local pity = State.get("pity") or {}
		local coins = State.num("coins")

		-- pack cards ---------------------------------------------------------
		local cardW = 280
		for i, packId in ipairs(Packs.ShopOrder) do
			local def = Packs.Defs[packId]
			local x = (i - 1) * (cardW + 10)
			local card = UIKit.frame(top, UDim2.fromOffset(cardW, 285), UDim2.fromOffset(x, 0), UIKit.Theme.panel)
			UIKit.corner(card, 8)
			local name = UIKit.label(card, def.name, UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, 4), 20)
			name.Font = Enum.Font.GothamBold
			UIKit.label(card, "Odds per card" .. (if luck > 1 then (" (luck x" .. luck .. ")") else ""), UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 30), 13, UIKit.Theme.muted)

			local odds = PackLogic.odds(Packs.baseWeights(def), luck, pool)
			local y = 50
			for _, rid in ipairs(Rarity.Ids) do
				local p = odds[rid] or 0
				if p > 0 then
					local row = UIKit.label(card, Helpers.rarityName(rid), UDim2.new(0.55, 0, 0, 16), UDim2.fromOffset(12, y), 14, UIKit.rarityColor(rid))
					row.TextWrapped = false
					local v = UIKit.label(card, Helpers.pct(p), UDim2.new(0.4, 0, 0, 16), UDim2.new(0.55, 0, 0, y), 14, UIKit.Theme.text)
					v.TextXAlignment = Enum.TextXAlignment.Right
					y += 16
				end
			end
			if def.pity ~= nil then
				local n = pity[def.pity.group] or 0
				UIKit.label(
					card,
					"Pity: " .. n .. "/" .. (def.pity.threshold - 1) .. " (guaranteed " .. Helpers.rarityName(def.pity.target) .. ")",
					UDim2.new(1, -16, 0, 30),
					UDim2.fromOffset(8, 168),
					12,
					UIKit.Theme.warn
				)
			end

			local owned = (State.get("packs") or {})[packId] or 0
			local priceText = if def.coins then Helpers.coins(def.coins) else "-"
			local buy = UIKit.button(card, "Buy + Open  (" .. priceText .. " coins)", UDim2.new(1, -16, 0, 34), UDim2.fromOffset(8, 202), UIKit.Theme.accent, function()
				act(A.QuickOpen, { pack = packId }, function(reply)
					PackReveal.start(reply.count :: number)
				end)
			end)
			if def.coins and coins < def.coins and owned < 1 then
				buy.BackgroundColor3 = UIKit.Theme.panel2
			end
			if Helpers.productAvailable(def.productKey) then
				local info = Config.Products[def.productKey :: string]
				UIKit.button(card, "R$ " .. info.robux, UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 244), UIKit.Theme.good, function()
					act(A.BuyProduct, { key = def.productKey })
				end)
			end
		end

		-- owned packs -----------------------------------------------------------
		UIKit.label(bottom, "Your packs", UDim2.new(0.5, 0, 0, 24), UDim2.fromOffset(0, 0), 18)
		local list = UIKit.scroll(bottom, UDim2.new(0.5, -6, 1, -30), UDim2.fromOffset(0, 28))
		UIKit.list(list, 4)
		local anyPack = false
		for _, packId in ipairs(Packs.AllIds) do
			local n = (State.get("packs") or {})[packId] or 0
			if n > 0 then
				anyPack = true
				local def = Packs.Defs[packId]
				local row = UIKit.frame(list, UDim2.new(1, -10, 0, 34), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
				UIKit.corner(row, 6)
				UIKit.label(row, def.name .. "  x" .. n, UDim2.new(0.65, 0, 1, 0), UDim2.fromOffset(8, 0), 15)
				UIKit.button(row, "Open", UDim2.new(0.3, 0, 0, 26), UDim2.new(0.68, 0, 0, 4), UIKit.Theme.accent, function()
					act(A.OpenPack, { pack = packId }, function(reply)
						PackReveal.start(reply.count :: number)
					end)
				end)
			end
		end
		if not anyPack then
			UIKit.label(list, "No unopened packs. Event prizes and world drops show up here.", UDim2.new(1, -10, 0, 40), UDim2.fromOffset(0, 0), 14, UIKit.Theme.muted)
		end

		-- transcendent select -----------------------------------------------------
		local box = UIKit.frame(bottom, UDim2.new(0.5, -6, 1, 0), UDim2.new(0.5, 6, 0, 0), UIKit.Theme.panel)
		UIKit.corner(box, 8)
		local flags = State.get("flags") or {}
		UIKit.label(box, "Transcendent Select", UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, 4), 20).Font = Enum.Font.GothamBold
		UIKit.label(
			box,
			"One-time purchase: pick any Transcendent character you want. Locked event characters are not included.",
			UDim2.new(1, -16, 0, 50),
			UDim2.fromOffset(8, 32),
			14,
			UIKit.Theme.muted
		)
		if flags.transcendentSelectUsed then
			UIKit.label(box, "Already used.", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 92), 16, UIKit.Theme.good)
		elseif flags.transcendentSelectCredit then
			UIKit.button(box, "Choose your character", UDim2.new(1, -16, 0, 36), UDim2.fromOffset(8, 92), UIKit.Theme.good, showChooser)
		else
			UIKit.button(box, "Buy for " .. Helpers.coins(Packs.TranscendentSelectPrice) .. " coins", UDim2.new(1, -16, 0, 36), UDim2.fromOffset(8, 92), UIKit.Theme.accent, function()
				act(A.BuyTranscendentSelect, nil, function()
					Notify.show("Purchased! Now choose your character.", "success")
				end)
			end)
			if Helpers.productAvailable("transcendent_select") then
				UIKit.button(box, "R$ " .. Config.Products.transcendent_select.robux, UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 134), UIKit.Theme.good, function()
					act(A.BuyProduct, { key = "transcendent_select" })
				end)
			end
		end
	end

	return refresh
end
