--!strict
-- Small helpers for building the UI from code (no Studio-made GUI assets are needed).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rarity = require(Shared:WaitForChild("Rarity"))
local Util = require(Shared:WaitForChild("Util"))

local UIKit = {}

UIKit.Theme = {
	bg = Color3.fromRGB(22, 24, 36),
	panel = Color3.fromRGB(32, 35, 52),
	panel2 = Color3.fromRGB(42, 46, 68),
	accent = Color3.fromRGB(94, 129, 255),
	good = Color3.fromRGB(70, 190, 110),
	bad = Color3.fromRGB(220, 80, 80),
	warn = Color3.fromRGB(240, 180, 60),
	text = Color3.fromRGB(240, 242, 250),
	muted = Color3.fromRGB(150, 156, 180),
}

function UIKit.color(hex: number): Color3
	return Color3.fromRGB(Util.rgb(hex))
end

function UIKit.rarityColor(id: string): Color3
	local info = Rarity.get(id)
	if info == nil then
		return UIKit.Theme.muted
	end
	return UIKit.color(info.color)
end

function UIKit.corner(inst: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = inst
end

function UIKit.stroke(inst: GuiObject, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
end

function UIKit.padding(inst: GuiObject, px: number)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.Parent = inst
end

function UIKit.frame(parent: Instance, size: UDim2, position: UDim2, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = position
	f.BackgroundColor3 = color or UIKit.Theme.panel
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

function UIKit.label(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number?, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = position
	l.Text = text
	l.TextSize = textSize or 16
	l.TextColor3 = color or UIKit.Theme.text
	l.Font = Enum.Font.Gotham
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextWrapped = true
	l.Parent = parent
	return l
end

function UIKit.button(parent: Instance, text: string, size: UDim2, position: UDim2, color: Color3?, onClick: (() -> ())?): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = position
	b.BackgroundColor3 = color or UIKit.Theme.accent
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Text = text
	b.TextColor3 = UIKit.Theme.text
	b.TextSize = 15
	b.Font = Enum.Font.GothamBold
	b.TextWrapped = true
	b.Parent = parent
	UIKit.corner(b, 6)
	if onClick ~= nil then
		local handler = onClick
		b.Activated:Connect(function()
			handler()
		end)
	end
	return b
end

-- Vertical list scroller that grows with its content.
function UIKit.scroll(parent: Instance, size: UDim2, position: UDim2): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = size
	s.Position = position
	s.BackgroundColor3 = UIKit.Theme.bg
	s.BackgroundTransparency = 0.4
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 6
	s.CanvasSize = UDim2.fromScale(0, 0)
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.Parent = parent
	UIKit.corner(s, 6)
	return s
end

function UIKit.list(parent: Instance, padding: number?): UIListLayout
	local l = Instance.new("UIListLayout")
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, padding or 6)
	l.Parent = parent
	return l
end

function UIKit.grid(parent: Instance, cell: Vector2, gap: number?): UIGridLayout
	local g = Instance.new("UIGridLayout")
	g.CellSize = UDim2.fromOffset(cell.X, cell.Y)
	g.CellPadding = UDim2.fromOffset(gap or 8, gap or 8)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.Parent = parent
	return g
end

-- Destroys everything in a container except layout helpers.
function UIKit.clear(container: Instance)
	for _, child in ipairs(container:GetChildren()) do
		if not (child:IsA("UIListLayout") or child:IsA("UIGridLayout") or child:IsA("UIPadding") or child:IsA("UICorner")) then
			child:Destroy()
		end
	end
end

function UIKit.progressBar(parent: Instance, size: UDim2, position: UDim2, fraction: number, color: Color3?): Frame
	local back = UIKit.frame(parent, size, position, UIKit.Theme.bg)
	UIKit.corner(back, 4)
	local fill = UIKit.frame(back, UDim2.fromScale(math.clamp(fraction, 0, 1), 1), UDim2.fromScale(0, 0), color or UIKit.Theme.good)
	UIKit.corner(fill, 4)
	return back
end

function UIKit.tween(inst: Instance, seconds: number, props: { [string]: any })
	TweenService:Create(inst, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

return UIKit
