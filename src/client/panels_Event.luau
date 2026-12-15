--!strict
-- Current event: rules, tokens and the event-locked character.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Events = require(Shared:WaitForChild("Events"))
local Net = require(Shared:WaitForChild("Net"))
local Roster = require(Shared:WaitForChild("Roster"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action

return function(content: Frame): () -> ()
	local body = UIKit.frame(content, UDim2.new(1, 0, 1, 0), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
	UIKit.corner(body, 8)

	local function refresh()
		UIKit.clear(body)
		local ev = Events.active()
		if ev == nil then
			UIKit.label(body, "No event is running right now. A new event arrives with every update!", UDim2.new(1, -20, 0, 40), UDim2.fromOffset(10, 10), 18, UIKit.Theme.muted)
			return
		end
		local title = UIKit.label(body, ev.name, UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 8), 28, UIKit.Theme.warn)
		title.Font = Enum.Font.GothamBold
		local ips: { string } = {}
		for _, ipId in ipairs(ev.ips) do
			table.insert(ips, Roster.ipName(ipId))
		end
		local rule = if ev.restrictRoster then ("Only characters from: " .. table.concat(ips, ", ") .. " can enter worlds during this event.") else "All characters can be used."
		UIKit.label(body, ev.description .. "\n" .. rule, UDim2.new(1, -20, 0, 54), UDim2.fromOffset(10, 46), 15, UIKit.Theme.muted)

		local tokens = (State.get("eventTokens") or {})[ev.id] or 0
		UIKit.label(body, ev.tokenName .. ": " .. Helpers.coins(tokens) .. "   (+" .. ev.tokensPerKill .. " per kill, more from event quests)", UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 108), 17)
		UIKit.label(body, "Prize for finishing every event quest: " .. Helpers.coins(ev.prizeCoins) .. " coins + 1 " .. ev.prizePack .. " pack (see Quests).", UDim2.new(1, -20, 0, 40), UDim2.fromOffset(10, 136), 14, UIKit.Theme.muted)

		local locked = Roster.get(ev.lockedChar)
		if locked ~= nil then
			local card = UIKit.frame(body, UDim2.new(1, -20, 0, 150), UDim2.fromOffset(10, 190), UIKit.Theme.panel2)
			UIKit.corner(card, 8)
			UIKit.stroke(card, UIKit.rarityColor(locked.rarity), 3)
			local name = UIKit.label(card, "Event character: " .. Roster.displayName(locked), UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 6), 22, UIKit.rarityColor(locked.rarity))
			name.Font = Enum.Font.GothamBold
			UIKit.label(
				card,
				"Locked behind this event - it cannot drop from packs until the event ends. Afterwards it joins the Transcendent pool.",
				UDim2.new(1, -20, 0, 40),
				UDim2.fromOffset(10, 38),
				13,
				UIKit.Theme.muted
			)
			local bought = (State.get("eventLockedBought") or {})[ev.id] == true
			if bought then
				UIKit.label(card, "You unlocked this character.", UDim2.new(0.5, 0, 0, 30), UDim2.fromOffset(10, 100), 16, UIKit.Theme.good)
			else
				UIKit.button(
					card,
					"Unlock for " .. Helpers.coins(ev.lockedCharTokens) .. " " .. ev.tokenName,
					UDim2.fromOffset(300, 38),
					UDim2.fromOffset(10, 96),
					if tokens >= ev.lockedCharTokens then UIKit.Theme.accent else UIKit.Theme.panel,
					function()
						local reply = Api.call(A.BuyEventCharacter, {})
						if not reply.ok then
							Notify.show(reply.err or "Failed.", "error")
						end
					end
				)
				if Helpers.productAvailable("event_character") then
					UIKit.button(card, "R$ " .. Config.Products.event_character.robux, UDim2.fromOffset(160, 38), UDim2.fromOffset(320, 96), UIKit.Theme.good, function()
						local reply = Api.call(A.BuyProduct, { key = "event_character" })
						if not reply.ok then
							Notify.show(reply.err or "Failed.", "error")
						end
					end)
				end
			end
		end
	end

	return refresh
end
