--!strict
-- Trade invitations and the two-sided trade window.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Roster = require(Shared:WaitForChild("Roster"))

local Api = require(script.Parent:WaitForChild("Api"))
local Helpers = require(script.Parent:WaitForChild("Helpers"))
local Notify = require(script.Parent:WaitForChild("Notify"))
local State = require(script.Parent:WaitForChild("State"))
local UIKit = require(script.Parent:WaitForChild("UIKit"))

local A = Net.Action

local TradeUI = {}

local gui: ScreenGui? = nil
local requestFrame: Frame? = nil
local window: Frame? = nil
local current: { [string]: any }? = nil

local function cardFor(parent: Instance, inst: { [string]: any }, onClick: (() -> ())?, highlighted: boolean): TextButton
	local def = Roster.get(inst.id)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = UIKit.Theme.panel
	b.BorderSizePixel = 0
	b.AutoButtonColor = onClick ~= nil
	b.TextColor3 = if def then UIKit.rarityColor(def.rarity) else UIKit.Theme.text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextWrapped = true
	b.Text = (if def then Roster.displayName(def) else tostring(inst.id)) .. "\nLv " .. tostring(inst.level or 1) .. (if inst.rb then " (R$)" else "")
	b.ZIndex = 32
	b.Parent = parent
	UIKit.corner(b, 6)
	UIKit.stroke(b, if highlighted then UIKit.Theme.good else (if def then UIKit.rarityColor(def.rarity) else UIKit.Theme.muted), if highlighted then 4 else 2)
	if onClick ~= nil then
		local handler = onClick
		b.Activated:Connect(function()
			handler()
		end)
	end
	return b
end

local function render()
	local w = window
	local data = current
	if w == nil or data == nil then
		return
	end
	UIKit.clear(w)
	w.Visible = true
	local me = data.me :: { [string]: any }
	local them = data.them :: { [string]: any }

	local title = UIKit.label(w, "Trading with " .. tostring(them.name), UDim2.new(1, -20, 0, 34), UDim2.fromOffset(12, 6), 24)
	title.Font = Enum.Font.GothamBold
	title.ZIndex = 32

	local myOffer = me.offer :: { { [string]: any } }
	local theirOffer = them.offer :: { { [string]: any } }
	local offeredUids: { [string]: boolean } = {}
	for _, inst in ipairs(myOffer) do
		offeredUids[inst.uid] = true
	end

	-- columns
	local function column(x: number, heading: string, list: { { [string]: any } }, ready: boolean)
		local f = UIKit.frame(w, UDim2.new(0.5, -16, 0, 150), UDim2.new(x, 10, 0, 44), UIKit.Theme.panel2)
		f.ZIndex = 32
		UIKit.corner(f, 8)
		local h = UIKit.label(f, heading .. (if ready then "  - READY" else ""), UDim2.new(1, -10, 0, 22), UDim2.fromOffset(8, 2), 16, if ready then UIKit.Theme.good else UIKit.Theme.text)
		h.ZIndex = 33
		local s = UIKit.scroll(f, UDim2.new(1, -12, 1, -30), UDim2.fromOffset(6, 26))
		s.ZIndex = 33
		UIKit.grid(s, Vector2.new(112, 50), 6)
		for _, inst in ipairs(list) do
			cardFor(s, inst, nil, false).ZIndex = 34
		end
	end
	column(0, "You offer", myOffer, me.ready == true)
	column(0.5, tostring(them.name) .. " offers", theirOffer, them.ready == true)

	-- my characters
	local label = UIKit.label(w, "Your characters (tap to add / remove)", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(12, 202), 15, UIKit.Theme.muted)
	label.ZIndex = 32
	local mine = UIKit.scroll(w, UDim2.new(1, -20, 0, 190), UDim2.fromOffset(10, 226))
	mine.ZIndex = 32
	UIKit.grid(mine, Vector2.new(112, 50), 6)
	local equipped = State.get("equippedUid")
	for _, inst in ipairs(Helpers.sortedChars()) do
		if inst.uid ~= equipped and not inst.locked then
			local b = cardFor(mine, inst, function()
				local uids: { string } = {}
				for _, o in ipairs(myOffer) do
					if o.uid ~= inst.uid then
						table.insert(uids, o.uid)
					end
				end
				if not offeredUids[inst.uid] then
					table.insert(uids, inst.uid)
				end
				local reply = Api.call(A.TradeOffer, { uids = uids })
				if not reply.ok then
					Notify.show(reply.err or "Failed.", "error")
				end
			end, offeredUids[inst.uid] == true)
			b.ZIndex = 33
		end
	end

	local status = if data.confirming then ("Both ready - completing in " .. tostring(data.confirmSeconds) .. " seconds... change anything to stop it.") else "Both players must press Ready. Any change clears Ready."
	local st = UIKit.label(w, status, UDim2.new(1, -20, 0, 24), UDim2.new(0, 12, 1, -86), 14, if data.confirming then UIKit.Theme.warn else UIKit.Theme.muted)
	st.ZIndex = 32
	local ready = UIKit.button(
		w,
		if me.ready then "Unready" else "Ready",
		UDim2.fromOffset(200, 40),
		UDim2.new(0, 12, 1, -52),
		if me.ready then UIKit.Theme.warn else UIKit.Theme.good,
		function()
			local reply = Api.call(A.TradeReady, { ready = not me.ready })
			if not reply.ok then
				Notify.show(reply.err or "Failed.", "error")
			end
		end
	)
	ready.ZIndex = 33
	local cancel = UIKit.button(w, "Cancel trade", UDim2.fromOffset(200, 40), UDim2.new(0, 220, 1, -52), UIKit.Theme.bad, function()
		Api.call(A.TradeCancel, {})
	end)
	cancel.ZIndex = 33
end

local function showRequest(payload: { [string]: any })
	local g = gui
	if g == nil then
		return
	end
	if requestFrame ~= nil then
		requestFrame:Destroy()
	end
	local f = UIKit.frame(g, UDim2.fromOffset(380, 100), UDim2.new(0.5, -190, 0, 130), UIKit.Theme.panel)
	f.ZIndex = 45
	UIKit.corner(f, 10)
	UIKit.stroke(f, UIKit.Theme.accent, 2)
	requestFrame = f
	UIKit.label(f, tostring(payload.fromName) .. " wants to trade with you.", UDim2.new(1, -20, 0, 36), UDim2.fromOffset(10, 6), 17).ZIndex = 46
	local function respond(accept: boolean)
		f:Destroy()
		requestFrame = nil
		local reply = Api.call(A.TradeRespond, { userId = payload.fromUserId, accept = accept })
		if not reply.ok then
			Notify.show(reply.err or "Failed.", "error")
		end
	end
	UIKit.button(f, "Accept", UDim2.fromOffset(170, 38), UDim2.fromOffset(10, 52), UIKit.Theme.good, function()
		respond(true)
	end).ZIndex = 46
	UIKit.button(f, "Decline", UDim2.fromOffset(170, 38), UDim2.fromOffset(200, 52), UIKit.Theme.bad, function()
		respond(false)
	end).ZIndex = 46
	task.delay(tonumber(payload.seconds) or 30, function()
		if f.Parent ~= nil then
			f:Destroy()
		end
	end)
end

function TradeUI.init(screenGui: ScreenGui)
	gui = screenGui
	local w = UIKit.frame(screenGui, UDim2.fromOffset(700, 480), UDim2.fromScale(0.5, 0.5), UIKit.Theme.bg)
	w.AnchorPoint = Vector2.new(0.5, 0.5)
	w.Visible = false
	w.ZIndex = 31
	UIKit.corner(w, 10)
	UIKit.stroke(w, UIKit.Theme.accent, 2)
	window = w
end

function TradeUI.handle(payload: { [string]: any })
	local kind = payload.kind
	if kind == "request" then
		showRequest(payload)
	elseif kind == "update" then
		-- ignore malformed payloads instead of crashing the whole client
		if type(payload.me) ~= "table" or type(payload.them) ~= "table" or type(payload.me.offer) ~= "table" or type(payload.them.offer) ~= "table" then
			return
		end
		current = payload
		render()
	elseif kind == "closed" then
		current = nil
		if window ~= nil then
			window.Visible = false
		end
		local ok = payload.result == "done"
		Notify.show(tostring(payload.message or "Trade closed."), if ok then "success" else "info")
	end
end

State.onChange(function(delta)
	if delta.chars ~= nil and current ~= nil then
		render()
	end
end)

return TradeUI
