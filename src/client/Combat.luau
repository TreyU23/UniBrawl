--!strict
-- Ability input (LMB = M1, Q/E/R/F, G = awaken) and client-side combat feedback.
-- The client only reports the key and the aim point; the server decides everything.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Api = require(script.Parent:WaitForChild("Api"))

local Combat = {}

local localPlayer = Players.LocalPlayer
local mouse = localPlayer:GetMouse()

local KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Q] = "Q",
	[Enum.KeyCode.E] = "E",
	[Enum.KeyCode.R] = "R",
	[Enum.KeyCode.F] = "F",
	[Enum.KeyCode.G] = "G",
}

local holding = false
local lastM1 = 0
local isBlocked: () -> boolean = function()
	return false
end

local function aimPoint(): Vector3?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	if character ~= nil then
		mouse.TargetFilter = character
	end
	local hit = mouse.Hit
	if UserInputService.MouseEnabled and hit ~= nil then
		return hit.Position
	end
	return root.Position + root.CFrame.LookVector * 50
end

local function fire(slot: string)
	if isBlocked() then
		return
	end
	local aim = aimPoint()
	if aim ~= nil then
		Api.useAbility(slot, aim)
	end
end

function Combat.init(blocked: () -> boolean)
	isBlocked = blocked

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = true
			lastM1 = os.clock()
			fire("M1")
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			local slot = KEYS[input.KeyCode]
			if slot ~= nil then
				fire(slot)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = false
		end
	end)

	-- hold LMB to keep attacking (the server enforces the real cooldown)
	RunService.Heartbeat:Connect(function()
		if holding and os.clock() - lastM1 > 0.2 then
			lastM1 = os.clock()
			fire("M1")
		end
	end)
end

-- Server asked us to move (dash abilities). Damage is decided by where the SERVER sees us.
function Combat.dash(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local dir = payload.dir
	local speed = payload.speed
	local duration = payload.duration
	if typeof(dir) ~= "Vector3" or type(speed) ~= "number" or type(duration) ~= "number" then
		return
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		return
	end
	local d = Vector3.new((dir :: Vector3).X, 0, (dir :: Vector3).Z)
	if d.Magnitude < 0.01 then
		return
	end
	d = d.Unit
	local s = math.clamp(speed :: number, 20, 220)
	local t = math.clamp(duration :: number, 0.05, 1)
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function()
		if os.clock() - started > t or humanoid.Health <= 0 or root.Parent == nil then
			if connection ~= nil then
				connection:Disconnect()
			end
			return
		end
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(d.X * s, v.Y, d.Z * s)
	end)
end

local function damageNumber(position: Vector3, amount: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position + Vector3.new(math.random(-10, 10) / 10, 3, math.random(-10, 10) / 10)
	anchor.Parent = workspace

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 40)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = tostring(amount)
	label.TextColor3 = Color3.fromRGB(255, 240, 120)
	label.TextStrokeTransparency = 0.2
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Parent = gui

	TweenService:Create(anchor, TweenInfo.new(0.7), { Position = anchor.Position + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.7), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.8)
end

local function shake()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < 0.35 do
			humanoid.CameraOffset = Vector3.new(math.random(-10, 10) / 40, math.random(-10, 10) / 40, 0)
			task.wait()
		end
		humanoid.CameraOffset = Vector3.zero
	end)
end

function Combat.fx(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.kind == "hit" and typeof(payload.pos) == "Vector3" and type(payload.amount) == "number" then
		damageNumber(payload.pos :: Vector3, payload.amount :: number)
	elseif payload.kind == "shake" then
		shake()
	end
end

return Combat
