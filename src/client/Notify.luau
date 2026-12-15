--!strict
-- Toast messages in the top centre of the screen.

local Debris = game:GetService("Debris")

local UIKit = require(script.Parent:WaitForChild("UIKit"))

local Notify = {}

local holder: Frame? = nil

function Notify.init(gui: ScreenGui)
	local h = Instance.new("Frame")
	h.Name = "Toasts"
	h.AnchorPoint = Vector2.new(0.5, 0)
	h.Position = UDim2.new(0.5, 0, 0, 70)
	h.Size = UDim2.fromOffset(460, 300)
	h.BackgroundTransparency = 1
	h.ZIndex = 50
	h.Parent = gui
	local layout = UIKit.list(h, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	holder = h
end

function Notify.show(text: string, kind: string?)
	local h = holder
	if h == nil then
		return
	end
	local color = UIKit.Theme.panel2
	local stroke = UIKit.Theme.accent
	if kind == "success" then
		stroke = UIKit.Theme.good
	elseif kind == "error" then
		stroke = UIKit.Theme.bad
	elseif kind == "warn" then
		stroke = UIKit.Theme.warn
	end
	local toast = Instance.new("TextLabel")
	toast.Size = UDim2.fromOffset(440, 34)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.BackgroundColor3 = color
	toast.BackgroundTransparency = 0.1
	toast.TextColor3 = UIKit.Theme.text
	toast.TextSize = 15
	toast.Font = Enum.Font.GothamMedium
	toast.TextWrapped = true
	toast.Text = text
	toast.ZIndex = 51
	toast.Parent = h
	UIKit.corner(toast, 8)
	UIKit.stroke(toast, stroke, 1.5)
	UIKit.padding(toast, 6)
	Debris:AddItem(toast, 5)
	task.delay(4.2, function()
		if toast.Parent ~= nil then
			UIKit.tween(toast, 0.7, { BackgroundTransparency = 1, TextTransparency = 1 })
		end
	end)
	-- keep the stack short
	local kids: { TextLabel } = {}
	for _, c in ipairs(h:GetChildren()) do
		if c:IsA("TextLabel") then
			table.insert(kids, c)
		end
	end
	while #kids > 6 do
		local oldest = table.remove(kids, 1)
		if oldest then
			oldest:Destroy()
		end
	end
end

return Notify
