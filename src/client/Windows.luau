--!strict
-- A single-window-at-a-time manager. Each window registers a build function that fills its
-- content frame and returns a refresh function; the manager refreshes the visible window
-- whenever server state changes.

local UIKit = require(script.Parent:WaitForChild("UIKit"))
local State = require(script.Parent:WaitForChild("State"))

local Windows = {}

type Entry = {
	id: string,
	title: string,
	frame: Frame,
	content: Frame,
	refresh: () -> (),
	built: boolean,
	build: (content: Frame) -> (() -> ()),
	keys: { string }?, -- state keys this window reads; nil = refresh on every change
}

local entries: { [string]: Entry } = {}
local order: { string } = {}
local currentId: string? = nil
local root: ScreenGui? = nil
local refreshQueued = false

function Windows.init(gui: ScreenGui)
	root = gui
	State.onChange(function(delta)
		Windows.queueRefresh(delta)
	end)
end

-- An empty delta means "something outside State changed" and always refreshes. Otherwise the
-- open window is only rebuilt when a key it actually reads changed, so unrelated pushes
-- (AFK coin ticks, quest progress...) do not destroy its buttons mid-click.
function Windows.queueRefresh(delta: { [string]: any }?)
	local id = currentId
	if id == nil then
		return
	end
	local e = entries[id]
	if delta ~= nil and e ~= nil and e.keys ~= nil and next(delta) ~= nil then
		local relevant = false
		for _, key in ipairs(e.keys) do
			if delta[key] ~= nil then
				relevant = true
				break
			end
		end
		if not relevant then
			return
		end
	end
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.delay(0.1, function()
		refreshQueued = false
		Windows.refreshCurrent()
	end)
end

function Windows.refreshCurrent()
	local id = currentId
	if id == nil then
		return
	end
	local e = entries[id]
	if e ~= nil and e.built then
		local ok, err = pcall(e.refresh)
		if not ok then
			warn("[UniBrawl UI] refresh failed for " .. id .. ": " .. tostring(err))
		end
	end
end

function Windows.register(id: string, title: string, build: (content: Frame) -> (() -> ()), keys: { string }?)
	local gui = root
	assert(gui ~= nil, "Windows.init first")
	local frame = UIKit.frame(gui, UDim2.fromOffset(880, 520), UDim2.fromScale(0.5, 0.5), UIKit.Theme.bg)
	frame.Name = "Window_" .. id
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Visible = false
	frame.ZIndex = 10
	UIKit.corner(frame, 10)
	UIKit.stroke(frame, UIKit.Theme.panel2, 2)

	local bar = UIKit.frame(frame, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 0), UIKit.Theme.panel)
	UIKit.corner(bar, 10)
	local titleLabel = UIKit.label(bar, title, UDim2.new(1, -60, 1, 0), UDim2.fromOffset(14, 0), 20)
	titleLabel.Font = Enum.Font.GothamBold
	UIKit.button(bar, "X", UDim2.fromOffset(32, 28), UDim2.new(1, -42, 0, 6), UIKit.Theme.bad, function()
		Windows.close()
	end)

	local content = UIKit.frame(frame, UDim2.new(1, -20, 1, -52), UDim2.fromOffset(10, 46), UIKit.Theme.bg)
	content.BackgroundTransparency = 1

	entries[id] = {
		id = id,
		title = title,
		frame = frame,
		content = content,
		refresh = function() end,
		built = false,
		build = build,
		keys = keys,
	}
	table.insert(order, id)
end

function Windows.close()
	local id = currentId
	if id ~= nil then
		local e = entries[id]
		if e ~= nil then
			e.frame.Visible = false
		end
	end
	currentId = nil
end

function Windows.open(id: string)
	local e = entries[id]
	if e == nil then
		return
	end
	if currentId ~= nil and currentId ~= id then
		Windows.close()
	end
	if not e.built then
		e.built = true
		local ok, refreshOrErr = pcall(e.build, e.content)
		if ok then
			e.refresh = refreshOrErr :: () -> ()
		else
			warn("[UniBrawl UI] build failed for " .. id .. ": " .. tostring(refreshOrErr))
		end
	end
	currentId = id
	e.frame.Visible = true
	Windows.refreshCurrent()
end

function Windows.toggle(id: string)
	if currentId == id then
		Windows.close()
	else
		Windows.open(id)
	end
end

function Windows.current(): string?
	return currentId
end

return Windows
