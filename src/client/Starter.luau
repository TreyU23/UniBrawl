--!strict
-- First-time starter pick: Luffy, Batman, Spiderman, Naruto or Ichigo (shown with their
-- configured display names).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared:WaitForChild("Abilities"))
local Net = require(Shared:WaitForChild("Net"))
local Roster = require(Shared:WaitForChild("Roster"))

local Api = require(script.Parent:WaitForChild("Api"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local Starter = {}

local function build(o: Frame)
	UIKit.clear(o)
	local title = UIKit.label(o, "Welcome! Pick your starter character", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 60), 34)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Font = Enum.Font.GothamBold
	title.ZIndex = 61
	local sub = UIKit.label(o, "You can pull many more characters from packs later.", UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 108), 18, UIKit.Theme.muted)
	sub.TextXAlignment = Enum.TextXAlignment.Center
	sub.ZIndex = 61

	local row = UIKit.frame(o, UDim2.new(1, 0, 0, 260), UDim2.new(0, 0, 0.5, -110), UIKit.Theme.bg)
	row.BackgroundTransparency = 1
	row.ZIndex = 61
	local layout = UIKit.list(row, 14)
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	for i, id in ipairs(Roster.Starters) do
		local def = Roster.get(id)
		if def ~= nil then
			local kit = Abilities.kitFor(def)
			local b = UIKit.button(
				row,
				Roster.displayName(def) .. "\n\n" .. Roster.ipName(def.ip) .. "\n" .. kit.name .. "\n" .. def.element,
				UDim2.fromOffset(160, 230),
				UDim2.fromOffset(0, 0),
				UIKit.Theme.panel,
				function()
					local reply = Api.call(Net.Action.ChooseStarter, { id = id })
					if reply.ok then
						o.Visible = false
						Notify.show("Starter chosen! Open Worlds and enter Metropolis to fight.", "success")
					else
						Notify.show(reply.err or "Failed.", "error")
					end
				end
			)
			b.LayoutOrder = i
			b.ZIndex = 62
			b.TextSize = 16
			UIKit.stroke(b, UIKit.rarityColor(def.rarity), 3)
		end
	end
end

function Starter.init(gui: ScreenGui)
	local o = UIKit.frame(gui, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Color3.new(0, 0, 0))
	o.BackgroundTransparency = 0.2
	o.Visible = false
	o.ZIndex = 60

	State.onChange(function(delta)
		local flags: any = State.get("flags")
		if delta.flags ~= nil and type(flags) == "table" then
			if flags.starterClaimed == false and not o.Visible then
				build(o)
				o.Visible = true
			elseif flags.starterClaimed == true then
				o.Visible = false
			end
		end
	end)
end

return Starter
