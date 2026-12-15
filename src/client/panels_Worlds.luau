--!strict
-- World list with rank gates and drop rewards, plus the player's skill rank.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Packs = require(Shared:WaitForChild("Packs"))
local Worlds = require(Shared:WaitForChild("Worlds"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action

return function(content: Frame): () -> ()
	local top = UIKit.frame(content, UDim2.new(1, 0, 0, 70), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
	UIKit.corner(top, 8)
	local scroll = UIKit.scroll(content, UDim2.new(1, 0, 1, -80), UDim2.fromOffset(0, 78))
	UIKit.list(scroll, 6)
	UIKit.padding(scroll, 6)

	local function refresh()
		UIKit.clear(top)
		UIKit.clear(scroll)
		local sp = State.num("sp")
		local rank = Worlds.rankIndex(sp)
		local nextSp = Worlds.nextRankSp(sp)
		local title = UIKit.label(top, "Skill rank: " .. Worlds.rankName(rank), UDim2.new(0.6, 0, 0, 26), UDim2.fromOffset(10, 4), 22, UIKit.Theme.warn)
		title.Font = Enum.Font.GothamBold
		local frac = 1
		local text = Helpers.coins(sp) .. " skill points (max rank)"
		if nextSp ~= nil then
			local base = Worlds.Ranks[rank].sp
			frac = (sp - base) / math.max(1, nextSp - base)
			text = Helpers.coins(sp) .. " / " .. Helpers.coins(nextSp) .. " skill points to " .. Worlds.rankName(rank + 1)
		end
		UIKit.label(top, text, UDim2.new(0.6, 0, 0, 18), UDim2.fromOffset(10, 32), 13, UIKit.Theme.muted)
		UIKit.progressBar(top, UDim2.new(0.6, 0, 0, 10), UDim2.fromOffset(10, 54), frac, UIKit.Theme.accent)
		UIKit.button(top, "Return to Lobby", UDim2.new(0.28, 0, 0, 40), UDim2.new(0.7, 0, 0, 14), UIKit.Theme.panel2, function()
			local reply = Api.call(A.ReturnToLobby, {})
			if not reply.ok then
				Notify.show(reply.err or "Failed.", "error")
			end
		end)

		local worldKills = State.get("worldKills") or {}
		for _, world in ipairs(Worlds.List) do
			local unlocked = Worlds.canEnter(sp, world)
			local f = UIKit.frame(scroll, UDim2.new(1, -12, 0, 56), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
			UIKit.corner(f, 8)
			UIKit.stroke(f, UIKit.color(world.color), 2)
			local n = UIKit.label(f, world.index .. ". " .. Worlds.displayName(world), UDim2.new(0.45, 0, 0, 24), UDim2.fromOffset(10, 4), 18)
			n.Font = Enum.Font.GothamBold
			local pack = Packs.Defs[world.dropPack]
			local kills = worldKills[world.id] or 0
			UIKit.label(
				f,
				"Rank " .. Worlds.rankName(world.rank) .. "  |  drops: " .. (if pack then pack.name else world.dropPack) .. " every " .. world.dropEvery .. " kills (" .. (kills % world.dropEvery) .. "/" .. world.dropEvery .. ")",
				UDim2.new(0.7, 0, 0, 22),
				UDim2.fromOffset(10, 29),
				12,
				if unlocked then UIKit.Theme.muted else UIKit.Theme.bad
			)
			UIKit.button(f, if unlocked then "Enter" else "Locked", UDim2.new(0.2, 0, 0, 34), UDim2.new(0.77, 0, 0, 11), if unlocked then UIKit.Theme.good else UIKit.Theme.panel2, function()
				local reply = Api.call(A.EnterWorld, { world = world.id })
				if not reply.ok then
					Notify.show(reply.err or "Failed.", "error")
				end
			end)
		end
	end

	return refresh
end
