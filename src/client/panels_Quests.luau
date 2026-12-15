--!strict
-- Daily / weekly / event quests and the event prize.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Events = require(Shared:WaitForChild("Events"))
local Net = require(Shared:WaitForChild("Net"))
local Quests = require(Shared:WaitForChild("Quests"))
local Util = require(Shared:WaitForChild("Util"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action

return function(content: Frame): () -> ()
	local scroll = UIKit.scroll(content, UDim2.new(1, 0, 1, 0), UDim2.fromOffset(0, 0))
	UIKit.list(scroll, 6)
	UIKit.padding(scroll, 8)

	local function section(title: string, subtitle: string)
		local h = UIKit.label(scroll, title .. "   " .. subtitle, UDim2.new(1, -12, 0, 26), UDim2.fromOffset(0, 0), 19, UIKit.Theme.warn)
		h.Font = Enum.Font.GothamBold
	end

	local function row(sectionName: string, index: number, entry: { [string]: any })
		local def = Quests.getDef(entry.id)
		if def == nil then
			return
		end
		local f = UIKit.frame(scroll, UDim2.new(1, -12, 0, 54), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
		UIKit.corner(f, 8)
		UIKit.label(f, def.name, UDim2.new(0.5, 0, 0, 22), UDim2.fromOffset(10, 4), 16)
		UIKit.label(f, "Reward: " .. Helpers.rewardText(def.rewards :: any), UDim2.new(0.5, 0, 0, 18), UDim2.fromOffset(10, 30), 12, UIKit.Theme.muted)
		local frac = math.clamp((entry.p or 0) / def.target, 0, 1)
		UIKit.progressBar(f, UDim2.new(0.28, 0, 0, 14), UDim2.new(0.52, 0, 0, 10), frac, UIKit.Theme.good)
		UIKit.label(f, math.floor(entry.p or 0) .. "/" .. def.target, UDim2.new(0.28, 0, 0, 18), UDim2.new(0.52, 0, 0, 28), 12, UIKit.Theme.muted)
		if entry.claimed then
			UIKit.label(f, "Claimed", UDim2.new(0.16, 0, 1, 0), UDim2.new(0.82, 0, 0, 0), 14, UIKit.Theme.good).TextXAlignment = Enum.TextXAlignment.Center
		elseif (entry.p or 0) >= def.target then
			UIKit.button(f, "Claim", UDim2.new(0.16, 0, 0, 34), UDim2.new(0.82, 0, 0, 10), UIKit.Theme.good, function()
				local reply = Api.call(A.ClaimQuest, { section = sectionName, index = index })
				if not reply.ok then
					Notify.show(reply.err or "Failed.", "error")
				end
			end)
		end
	end

	local function refresh()
		UIKit.clear(scroll)
		local quests: any = State.get("quests")
		if type(quests) ~= "table" then
			UIKit.label(scroll, "Loading...", UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 0), 16)
			return
		end
		local now = os.time()
		local dayLeft = 86400 - (now % 86400)
		local weekLeft = (Economy.weekKey(now) + 7) * 86400 - now

		local daily = (quests.daily or {}) :: { { [string]: any } }
		local weekly = (quests.weekly or {}) :: { { [string]: any } }
		local eventList = (quests.event or {}) :: { { [string]: any } }

		section("Daily quests", "resets in " .. Util.formatTime(dayLeft) .. " (UTC)")
		for i, e in ipairs(daily) do
			row("daily", i, e)
		end
		section("Weekly quests", "resets in " .. Util.formatTime(weekLeft) .. " (Mon 00:00 UTC)")
		for i, e in ipairs(weekly) do
			row("weekly", i, e)
		end

		local ev = Events.get(quests.eventId)
		if ev ~= nil then
			local tokens = (State.get("eventTokens") or {})[ev.id] or 0
			section(ev.name .. " event quests", Helpers.coins(tokens) .. " " .. ev.tokenName)
			for i, e in ipairs(eventList) do
				row("event", i, e)
			end
			local allClaimed = #eventList > 0
			for _, e in ipairs(eventList) do
				if not e.claimed then
					allClaimed = false
				end
			end
			local prize = UIKit.frame(scroll, UDim2.new(1, -12, 0, 50), UDim2.fromOffset(0, 0), UIKit.Theme.panel2)
			UIKit.corner(prize, 8)
			UIKit.label(prize, "Event prize: " .. Helpers.coins(ev.prizeCoins) .. " coins + 1 " .. ev.prizePack .. " pack", UDim2.new(0.7, 0, 1, 0), UDim2.fromOffset(10, 0), 15)
			if quests.eventPrizeClaimed then
				UIKit.label(prize, "Claimed", UDim2.new(0.25, 0, 1, 0), UDim2.new(0.74, 0, 0, 0), 14, UIKit.Theme.good)
			elseif allClaimed then
				UIKit.button(prize, "Claim prize", UDim2.new(0.25, 0, 0, 34), UDim2.new(0.73, 0, 0, 8), UIKit.Theme.good, function()
					local reply = Api.call(A.ClaimEventPrize, {})
					if not reply.ok then
						Notify.show(reply.err or "Failed.", "error")
					end
				end)
			else
				UIKit.label(prize, "Claim every event quest first", UDim2.new(0.28, 0, 1, 0), UDim2.new(0.71, 0, 0, 0), 12, UIKit.Theme.muted)
			end
		end
		UIKit.label(scroll, "Awakening quests are started from the Inventory (character level 5+).", UDim2.new(1, -12, 0, 30), UDim2.fromOffset(0, 0), 13, UIKit.Theme.muted)
	end

	return refresh
end
