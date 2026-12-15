--!strict
-- Creates the RemoteFunction / RemoteEvents once. Everything else requires this module.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local folder = Instance.new("Folder")
folder.Name = Net.FolderName

local request = Instance.new("RemoteFunction")
request.Name = Net.RequestName
request.Parent = folder

local ability = Instance.new("RemoteEvent")
ability.Name = Net.AbilityName
ability.Parent = folder

local push = Instance.new("RemoteEvent")
push.Name = Net.PushName
push.Parent = folder

folder.Parent = ReplicatedStorage

return {
	Request = request,
	UseAbility = ability,
	Push = push,
}
