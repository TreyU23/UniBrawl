--!nocheck
-- A deliberately small fake of the Roblox engine, just big enough to run the REAL server
-- modules end to end under Lune (no Studio needed). It models:
--   * Instances with properties/children/attributes/signals
--   * Players, characters, humanoids (TakeDamage, Died, ForceField)
--   * DataStore (UpdateAsync with cancel semantics), Marketplace receipts, PolicyService
--   * a virtual clock for task.wait / task.delay / os.clock
-- It is NOT a physics or rendering simulation.

local Mock = {}

-- ---------------------------------------------------------------------------
-- virtual time + task library
-- ---------------------------------------------------------------------------
local now = 0
local queue = {} -- { t = number, co = thread | nil, fn = function | nil, args = table }

local function enqueue(entry)
	table.insert(queue, entry)
	table.sort(queue, function(a, b)
		if a.t ~= b.t then
			return a.t < b.t
		end
		return a.seq < b.seq
	end)
end

local seq = 0
local function nextSeq()
	seq += 1
	return seq
end

local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		print("[mock] error in coroutine: " .. tostring(err))
		Mock.errors[#Mock.errors + 1] = tostring(err)
	end
end

Mock.errors = {}

local task = {}
function task.spawn(fn, ...)
	local co = coroutine.create(fn)
	resume(co, ...)
	return co
end
function task.defer(fn, ...)
	local args = { ... }
	enqueue({ t = now, seq = nextSeq(), fn = fn, args = args })
end
function task.delay(t, fn, ...)
	local args = { ... }
	enqueue({ t = now + t, seq = nextSeq(), fn = fn, args = args })
end
function task.wait(t)
	local co = coroutine.running()
	enqueue({ t = now + (t or 0.03), seq = nextSeq(), co = co })
	coroutine.yield()
	return t or 0.03
end

-- advance virtual time, running everything that becomes due
function Mock.advance(seconds)
	local target = now + seconds
	while true do
		local first = queue[1]
		if first == nil or first.t > target then
			break
		end
		table.remove(queue, 1)
		now = math.max(now, first.t)
		if first.co then
			resume(first.co)
		else
			local co = coroutine.create(first.fn)
			resume(co, table.unpack(first.args))
		end
	end
	now = target
end

function Mock.now()
	return now
end

local osMock = setmetatable({
	clock = function()
		return now
	end,
}, { __index = os })

-- ---------------------------------------------------------------------------
-- math types
-- ---------------------------------------------------------------------------
local Vector3 = {}
local V3 = {}
V3.__index = function(t, k)
	if k == "Magnitude" then
		return math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
	elseif k == "Unit" then
		local m = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
		if m == 0 then
			return Vector3.new(0, 0, 0)
		end
		return Vector3.new(t.X / m, t.Y / m, t.Z / m)
	elseif k == "Dot" then
		return function(a, b)
			return a.X * b.X + a.Y * b.Y + a.Z * b.Z
		end
	elseif k == "Lerp" then
		return function(a, b, alpha)
			return Vector3.new(a.X + (b.X - a.X) * alpha, a.Y + (b.Y - a.Y) * alpha, a.Z + (b.Z - a.Z) * alpha)
		end
	end
	return nil
end
V3.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if type(a) == "number" then
		return Vector3.new(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
	return Vector3.new(a.X / b, a.Y / b, a.Z / b)
end
V3.__unm = function(a)
	return Vector3.new(-a.X, -a.Y, -a.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
function Vector3.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, __type = "Vector3" }, V3)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)

local CFrame = {}
local CF = {}
CF.__index = function(t, k)
	if k == "X" then
		return t.Position.X
	elseif k == "Y" then
		return t.Position.Y
	elseif k == "Z" then
		return t.Position.Z
	end
	return nil
end
CF.__mul = function(a, b)
	if type(b) == "table" and b.__type == "Vector3" then
		return a.Position + b
	end
	return setmetatable({ Position = a.Position, LookVector = a.LookVector, __type = "CFrame" }, CF)
end
function CFrame.new(x, y, z)
	local pos
	if type(x) == "table" then
		pos = x
	else
		pos = Vector3.new(x or 0, y or 0, z or 0)
	end
	return setmetatable({ Position = pos, LookVector = Vector3.new(0, 0, -1), __type = "CFrame" }, CF)
end
function CFrame.lookAt(from, to)
	local cf = CFrame.new(from)
	local d = (to - from).Unit
	if d.Magnitude > 0 then
		cf.LookVector = d
	end
	return cf
end
function CFrame.Angles()
	return CFrame.new(0, 0, 0)
end

local Color = {}
local C3 = {}
C3.__index = function(_, k)
	if k == "Lerp" then
		return function(self)
			return self
		end
	end
	return nil
end
function Color.new(r, g, b)
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C3)
end
function Color.fromRGB(r, g, b)
	return Color.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end

local function catchAll(name)
	return setmetatable({}, {
		__index = function(_, k)
			return function(...)
				return { __type = name, ... }
			end
		end,
	})
end

local Enum = setmetatable({}, {
	__index = function(_, enumName)
		return setmetatable({}, {
			__index = function(_, item)
				return enumName .. "." .. item
			end,
		})
	end,
})

-- ---------------------------------------------------------------------------
-- signals and instances
-- ---------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
function Signal.new()
	return setmetatable({ handlers = {} }, Signal)
end
function Signal:Connect(fn)
	local handle = { fn = fn, connected = true }
	table.insert(self.handlers, handle)
	return {
		Disconnect = function()
			handle.connected = false
		end,
		Connected = true,
	}
end
function Signal:Fire(...)
	for _, h in ipairs(table.clone(self.handlers)) do
		if h.connected then
			local co = coroutine.create(h.fn)
			resume(co, ...)
		end
	end
end

local SIGNALS = {
	Triggered = true, Died = true, CharacterAdded = true, PlayerAdded = true, PlayerRemoving = true,
	OnServerEvent = true, Changed = true, Activated = true, Touched = true, HealthChanged = true,
	ChildAdded = true, Heartbeat = true, OnClientEvent = true, InputBegan = true, InputEnded = true,
}

local Inst = {}
local function newInstance(className)
	local self = {
		ClassName = className,
		Name = className,
		_children = {},
		_attrs = {},
		_signals = {},
		_attrSignals = {},
		_parent = nil,
	}
	return setmetatable(self, Inst)
end

local function isA(self, cls)
	local c = self.ClassName
	if c == cls then
		return true
	end
	if cls == "BasePart" then
		return c == "Part" or c == "SpawnLocation" or c == "MeshPart" or c == "WedgePart"
	elseif cls == "Instance" then
		return true
	elseif cls == "PVInstance" or cls == "Model" then
		return c == "Model" or (cls == "PVInstance" and (c == "Part" or c == "SpawnLocation"))
	elseif cls == "ValueBase" then
		return c == "IntValue" or c == "StringValue"
	end
	return false
end

local methods = {}
function methods.IsA(self, cls)
	return isA(self, cls)
end
function methods.GetChildren(self)
	return table.clone(self._children)
end
function methods.FindFirstChild(self, name, recursive)
	for _, c in ipairs(self._children) do
		if c.Name == name then
			return c
		end
	end
	if recursive then
		for _, c in ipairs(self._children) do
			local f = methods.FindFirstChild(c, name, true)
			if f then
				return f
			end
		end
	end
	return nil
end
function methods.WaitForChild(self, name)
	return methods.FindFirstChild(self, name, false)
end
function methods.FindFirstChildOfClass(self, cls)
	for _, c in ipairs(self._children) do
		if isA(c, cls) then
			return c
		end
	end
	return nil
end
function methods.Destroy(self)
	if self._parent then
		for i, c in ipairs(self._parent._children) do
			if c == self then
				table.remove(self._parent._children, i)
				break
			end
		end
		self._parent = nil
	end
	rawset(self, "Parent", nil)
	self._destroyed = true
end
function methods.SetAttribute(self, name, value)
	local old = self._attrs[name]
	self._attrs[name] = value
	local sig = self._attrSignals[name]
	if sig and old ~= value then
		sig:Fire()
	end
end
function methods.GetAttribute(self, name)
	return self._attrs[name]
end
function methods.GetAttributeChangedSignal(self, name)
	local sig = self._attrSignals[name]
	if sig == nil then
		sig = Signal.new()
		self._attrSignals[name] = sig
	end
	return sig
end
function methods.PivotTo(self, cf)
	local root = methods.FindFirstChild(self, "HumanoidRootPart")
	if root then
		root.Position = cf.Position
	end
	self._pivot = cf
end

Inst.__index = function(self, k)
	local m = methods[k]
	if m ~= nil then
		return m
	end
	if SIGNALS[k] then
		local sig = rawget(self, "_signals")[k]
		if sig == nil then
			sig = Signal.new()
			self._signals[k] = sig
		end
		return sig
	end
	if k == "CFrame" then
		local pos = rawget(self, "Position") or Vector3.new(0, 0, 0)
		return CFrame.new(pos)
	end
	-- Roblox lets you index a child by name: instance.ChildName
	for _, c in ipairs(rawget(self, "_children")) do
		if c.Name == k then
			return c
		end
	end
	-- class specific methods
	local cls = rawget(self, "ClassName")
	if cls == "Humanoid" then
		if k == "TakeDamage" then
			return function(h, amount)
				if h.Parent ~= nil and methods.FindFirstChildOfClass(h.Parent, "ForceField") then
					return
				end
				if h.Health <= 0 then
					return
				end
				h.Health = math.max(0, h.Health - amount)
				if h.Health <= 0 then
					h.Died:Fire()
				end
			end
		end
	elseif cls == "RemoteFunction" then
		if k == "InvokeServer" then
			return function(rf, ...)
				return rf.OnServerInvoke(Mock.currentClient, ...)
			end
		end
	elseif cls == "RemoteEvent" then
		if k == "FireClient" then
			return function(ev, player, kind, payload)
				player._inbox = player._inbox or {}
				table.insert(player._inbox, { kind = kind, payload = payload })
				if player == Mock.localPlayer then
					ev.OnClientEvent:Fire(kind, payload)
				end
			end
		elseif k == "FireServer" then
			return function(ev, ...)
				ev.OnServerEvent:Fire(Mock.currentClient, ...)
			end
		end
	elseif cls == "Player" then
		if k == "LoadCharacterAsync" or k == "LoadCharacter" then
			return function(p)
				Mock.spawnCharacter(p)
			end
		elseif k == "Kick" then
			return function(p, msg)
				p.kicked = msg or true
			end
		elseif k == "GetMouse" then
			return function(p)
				p._mouse = p._mouse or { Hit = CFrame.new(Vector3.new(0, 3, -20)), TargetFilter = nil }
				return p._mouse
			end
		end
	elseif cls == "Model" then
		if k == "GetPivot" then
			return function(m)
				return m._pivot
			end
		end
	end
	return nil
end

Inst.__newindex = function(self, k, v)
	if k == "Parent" then
		if self._parent then
			for i, c in ipairs(self._parent._children) do
				if c == self then
					table.remove(self._parent._children, i)
					break
				end
			end
		end
		self._parent = v
		rawset(self, "Parent", v)
		if v ~= nil then
			table.insert(v._children, self)
			if v.ClassName == "Players" then
				-- nothing: players are added through Mock.addPlayer
			end
			-- a character parented to a Player: CharacterAdded is fired by spawnCharacter
		end
		return
	end
	rawset(self, k, v)
end

local Instance = {}
function Instance.new(className)
	local i = newInstance(className)
	if className == "Humanoid" then
		i.Health = 100
		i.MaxHealth = 100
		i.WalkSpeed = 16
	elseif className == "Part" or className == "SpawnLocation" then
		i.Position = Vector3.new(0, 0, 0)
		i.Size = Vector3.new(1, 1, 1)
		i.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	end
	return i
end

-- ---------------------------------------------------------------------------
-- services
-- ---------------------------------------------------------------------------
local services = {}

local function service(name)
	local s = newInstance(name)
	s.Name = name
	services[name] = s
	return s
end

local Players = service("Players")
Players._list = {}
Players.CharacterAutoLoads = true
function Players:GetPlayers()
	return table.clone(self._list)
end
function Players:GetPlayerByUserId(id)
	for _, p in ipairs(self._list) do
		if p.UserId == id then
			return p
		end
	end
	return nil
end

local ReplicatedStorage = service("ReplicatedStorage")
local Workspace = service("Workspace")
Workspace.Terrain = newInstance("Terrain")
function Workspace:Raycast()
	return nil
end
function Workspace:GetServerTimeNow()
	return now
end
function Workspace:GetChildren()
	return table.clone(self._children)
end

local CollectionService = service("CollectionService")
CollectionService._tags = {}
function CollectionService:AddTag(inst, tag)
	self._tags[tag] = self._tags[tag] or {}
	table.insert(self._tags[tag], inst)
end
function CollectionService:GetTagged(tag)
	local out = {}
	for _, inst in ipairs(self._tags[tag] or {}) do
		if not inst._destroyed then
			table.insert(out, inst)
		end
	end
	return out
end

local Debris = service("Debris")
function Debris:AddItem(inst, seconds)
	task.delay(seconds, function()
		if inst and inst.Destroy then
			inst:Destroy()
		end
	end)
end

local TweenService = service("TweenService")
function TweenService:Create()
	return { Play = function() end }
end

local RunService = service("RunService")
RunService.studio = false
function RunService:IsStudio()
	return self.studio
end

local UserInputService = service("UserInputService")
UserInputService.MouseEnabled = true

local HttpService = service("HttpService")
local guid = 0
function HttpService:GenerateGUID()
	guid += 1
	return "guid-" .. guid
end

-- DataStore -----------------------------------------------------------------------
local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = deepCopy(x)
	end
	return out
end
Mock.deepCopy = deepCopy

local DataStoreService = service("DataStoreService")
local store = { data = {}, failures = 0, calls = 0 }
Mock.store = store
function DataStoreService:GetDataStore()
	return {
		UpdateAsync = function(_, key, transform)
			store.calls += 1
			if store.failures > 0 then
				store.failures -= 1
				error("simulated DataStore failure")
			end
			local old = deepCopy(store.data[key])
			local new = transform(old)
			if new ~= nil then
				store.data[key] = deepCopy(new)
			end
			return new
		end,
	}
end

local MarketplaceService = service("MarketplaceService")
MarketplaceService.prompts = {}
function MarketplaceService:PromptProductPurchase(player, id)
	table.insert(self.prompts, { player = player, id = id })
end

local PolicyService = service("PolicyService")
PolicyService.info = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
function PolicyService:GetPolicyInfoForPlayerAsync()
	return PolicyService.info
end

local game = newInstance("DataModel")
game.JobId = "job-test-1"
game.closeHandlers = {}
function game:GetService(name)
	local s = services[name]
	if s == nil then
		s = newInstance(name)
		services[name] = s
	end
	return s
end
function game:BindToClose(fn)
	table.insert(self.closeHandlers, fn)
end

-- ---------------------------------------------------------------------------
-- players / characters
-- ---------------------------------------------------------------------------
function Mock.spawnCharacter(player, position)
	if player.Character then
		player.Character:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = player.Name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = position or Vector3.new(0, 3, 0)
	root.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.Parent = Workspace
	player.Character = model
	player.CharacterAdded:Fire(model)
end

function Mock.addPlayer(name, userId)
	local p = Instance.new("Player")
	p.Name = name
	p.DisplayName = name
	p.UserId = userId
	p._inbox = {}
	p.Parent = Players
	table.insert(Players._list, p)
	Players.PlayerAdded:Fire(p)
	return p
end

-- Makes `p` the client's LocalPlayer (client scripts run "as" this player).
function Mock.setLocalPlayer(p)
	Players.LocalPlayer = p
	Mock.localPlayer = p
	Mock.currentClient = p
	local gui = Instance.new("PlayerGui")
	gui.Name = "PlayerGui"
	gui.Parent = p
	p._playerGui = gui
end

function Mock.removePlayer(p)
	Players.PlayerRemoving:Fire(p)
	for i, q in ipairs(Players._list) do
		if q == p then
			table.remove(Players._list, i)
		end
	end
	p.Parent = nil
end

function Mock.inbox(player, kind)
	local out = {}
	for _, m in ipairs(player._inbox) do
		if kind == nil or m.kind == kind then
			table.insert(out, m.payload)
		end
	end
	return out
end

function Mock.clearInbox(player)
	player._inbox = {}
end

function Mock.teleport(player, x, y, z)
	local root = player.Character.HumanoidRootPart
	root.Position = Vector3.new(x, y, z)
end

-- ---------------------------------------------------------------------------
Mock.env = {
	game = game,
	workspace = Workspace,
	task = task,
	os = osMock,
	Instance = Instance,
	Vector3 = Vector3,
	CFrame = CFrame,
	Color3 = Color,
	Enum = Enum,
	UDim2 = catchAll("UDim2"),
	UDim = catchAll("UDim"),
	Vector2 = catchAll("Vector2"),
	TweenInfo = catchAll("TweenInfo"),
	RaycastParams = { new = function() return {} end },
	typeof = function(v)
		if type(v) == "table" and v.__type then
			return v.__type
		end
		return type(v)
	end,
	warn = function(...)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = tostring((select(i, ...)))
		end
		Mock.warnings[#Mock.warnings + 1] = table.concat(parts, " ")
	end,
}
Mock.warnings = {}
Mock.services = services
Mock.Vector3 = Vector3
Mock.Players = Players
Mock.ReplicatedStorage = ReplicatedStorage
Mock.Workspace = Workspace
Mock.game = game
Mock.Marketplace = MarketplaceService
Mock.Policy = PolicyService
Mock.Run = RunService

return Mock
