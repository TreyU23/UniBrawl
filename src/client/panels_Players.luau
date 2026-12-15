--!strict
-- Other players in the server: request a trade or place a bounty (coins, or Robux tiers).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action
local localPlayer = Players.LocalPlayer

local COIN_PRESETS = { 500, 2500, 10000 }

return function(content: Frame): () -> ()
	UIKit.label(content, "Trade characters or put a bounty on a player. Whoever defeats a player with a bounty collects it.", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(4, 0), 14, UIKit.Theme.muted)
	local scroll = UIKit.scroll(content, UDim2.new(1, 0, 1, -30), UDim2.fromOffset(0, 28))
	UIKit.list(scroll, 6)
	UIKit.padding(scroll, 6)

	local function refresh()
		UIKit.clear(scroll)
		local bounties: any = State.get("bounties") or {}
		local bountyOf: { [number]: number } = {}
		for _, b in ipairs(bounties) do
			bountyOf[b.userId] = b.total
		end
		local any = false
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= localPlayer then
				any = true
				local row = UIKit.frame(scroll, UDim2.new(1, -12, 0, 92), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
				UIKit.corner(row, 8)
				local nm = UIKit.label(row, p.DisplayName .. "  (@" .. p.Name .. ")", UDim2.new(0.6, 0, 0, 24), UDim2.fromOffset(10, 4), 17)
				nm.Font = Enum.Font.GothamBold
				local total = bountyOf[p.UserId]
				if total ~= nil then
					UIKit.label(row, "BOUNTY: " .. Helpers.coins(total) .. " coins", UDim2.new(0.4, 0, 0, 22), UDim2.new(0.6, 0, 0, 5), 14, UIKit.Theme.warn)
				end
				UIKit.button(row, "Trade", UDim2.fromOffset(90, 30), UDim2.fromOffset(10, 32), UIKit.Theme.accent, function()
					local reply = Api.call(A.TradeRequest, { userId = p.UserId })
					if reply.ok then
						Notify.show("Trade request sent to " .. p.DisplayName .. ".", "info")
					else
						Notify.show(reply.err or "Failed.", "error")
					end
				end)
				local x = 112
				for _, amount in ipairs(COIN_PRESETS) do
					UIKit.button(row, "+" .. Helpers.coins(amount) .. " bounty", UDim2.fromOffset(120, 30), UDim2.fromOffset(x, 32), UIKit.Theme.panel2, function()
						local reply = Api.call(A.PlaceBounty, { userId = p.UserId, coins = amount })
						if not reply.ok then
							Notify.show(reply.err or "Failed.", "error")
						end
					end).TextSize = 13
					x += 126
				end
				local rx = 10
				for _, tier in ipairs(Config.Bounty.RobuxTiers) do
					if Helpers.productAvailable(tier.productKey) then
						UIKit.button(row, "R$" .. tier.robux .. " = " .. Helpers.coins(tier.coins), UDim2.fromOffset(150, 28), UDim2.fromOffset(rx, 62), UIKit.Theme.good, function()
							local reply = Api.call(A.BuyProduct, { key = tier.productKey, targetUserId = p.UserId })
							if not reply.ok then
								Notify.show(reply.err or "Failed.", "error")
							end
						end).TextSize = 12
						rx += 156
					end
				end
			end
		end
		if not any then
			UIKit.label(scroll, "No other players in this server yet.", UDim2.new(1, -12, 0, 40), UDim2.fromOffset(0, 0), 16, UIKit.Theme.muted)
		end
	end

	Players.PlayerAdded:Connect(function()
		State.merge({})
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(State.merge, {})
	end)

	return refresh
end
