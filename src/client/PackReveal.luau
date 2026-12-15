--!strict
-- Full-screen "pick 1 of 5" card reveal. The contents are NOT known to the client until
-- the server answers the pick, so the cards really are face-down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Roster = require(Shared:WaitForChild("Roster"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local PackReveal = {}

local overlay: Frame? = nil
local busy = false

function PackReveal.isVisible(): boolean
	local o = overlay
	return o ~= nil and o.Visible
end

-- Errors that mean "try again" rather than "the pack is gone": keep the cards on screen.
local TRANSIENT: { [string]: boolean } = {
	["Slow down."] = true,
	["Connection problem. Try again."] = true,
	["Server error."] = true,
}

function PackReveal.init(gui: ScreenGui)
	local f = UIKit.frame(gui, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Color3.new(0, 0, 0))
	f.BackgroundTransparency = 0.25
	f.Visible = false
	f.ZIndex = 40
	overlay = f
end

local function cardFace(card: { [string]: any }, chosen: boolean): (string, Color3)
	local name = Helpers.charName(card.id)
	local rarity = Helpers.rarityName(card.rarity)
	local text = name .. "\n" .. rarity
	if card.skin ~= nil then
		text ..= "\n(skin)"
	end
	return text, UIKit.rarityColor(card.rarity)
end

-- count: number of face-down cards (5). Called after the server accepted OpenPack/QuickOpen.
function PackReveal.start(count: number)
	local o = overlay
	if o == nil or o.Visible then
		return -- already showing (the open reply and the state push can race)
	end
	UIKit.clear(o)
	o.Visible = true
	busy = false

	local title = UIKit.label(o, "Pick a card!", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 40), 32)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Font = Enum.Font.GothamBold
	title.ZIndex = 41

	local row = UIKit.frame(o, UDim2.new(1, 0, 0, 260), UDim2.new(0, 0, 0.5, -130), Color3.new(0, 0, 0))
	row.BackgroundTransparency = 1
	row.ZIndex = 41
	local layout = UIKit.list(row, 16)
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local buttons: { TextButton } = {}
	local result = UIKit.label(o, "", UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 1, -170), 22)
	result.TextXAlignment = Enum.TextXAlignment.Center
	result.ZIndex = 41

	local closeButton = UIKit.button(o, "Continue", UDim2.fromOffset(200, 44), UDim2.new(0.5, -100, 1, -100), UIKit.Theme.accent, function()
		o.Visible = false
	end)
	closeButton.ZIndex = 41
	closeButton.Visible = false

	for i = 1, count do
		local b = UIKit.button(row, "?", UDim2.fromOffset(150, 230), UDim2.fromOffset(0, 0), UIKit.Theme.panel2, nil)
		b.TextSize = 60
		b.LayoutOrder = i
		b.ZIndex = 42
		UIKit.stroke(b, UIKit.Theme.accent, 3)
		table.insert(buttons, b)
		b.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local reply = Api.call(Net.Action.ChoosePackCard, { index = i })
			if not reply.ok then
				Notify.show(reply.err or "Could not pick that card.", "error")
				busy = false
				if not TRANSIENT[reply.err or ""] then
					o.Visible = false
				end
				return
			end
			local reveal = reply.reveal :: { [string]: any }
			local cards = reveal.cards :: { { [string]: any } }
			for idx, card in ipairs(cards) do
				local btn = buttons[idx]
				if btn ~= nil then
					local text, color = cardFace(card, idx == i)
					btn.Text = text
					btn.TextSize = 17
					btn.BackgroundColor3 = color:Lerp(UIKit.Theme.bg, 0.6)
					local stroke = btn:FindFirstChildOfClass("UIStroke")
					if stroke then
						stroke.Color = color
						stroke.Thickness = if idx == i then 6 else 2
					end
					btn.BackgroundTransparency = if idx == i then 0 else 0.45
				end
			end
			local received = reveal.received :: { [string]: any }
			local line = "You got " .. Helpers.charName(received.id) .. " (" .. Helpers.rarityName(received.rarity) .. ")"
			if received.sold then
				line ..= " - auto-sold for " .. Helpers.coins(received.coins) .. " coins"
			end
			if reveal.pity then
				line ..= "  [PITY!]"
			end
			result.Text = line
			result.TextColor3 = UIKit.rarityColor(received.rarity)
			closeButton.Visible = true
			local def = Roster.get(received.id)
			if def == nil then
				result.Text = line
			end
		end)
	end
end

return PackReveal
