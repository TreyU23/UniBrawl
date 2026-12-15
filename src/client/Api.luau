--!strict
-- Thin wrapper around the server's Request RemoteFunction.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local folder = ReplicatedStorage:WaitForChild(Net.FolderName)
local requestRemote = folder:WaitForChild(Net.RequestName) :: RemoteFunction
local abilityRemote = folder:WaitForChild(Net.AbilityName) :: RemoteEvent
local pushRemote = folder:WaitForChild(Net.PushName) :: RemoteEvent

local Api = {}

Api.Push = pushRemote

-- Always returns a table with .ok (never throws, never yields forever on bad data).
function Api.call(action: string, payload: { [string]: any }?): Net.Reply
	local success, reply = pcall(function()
		return requestRemote:InvokeServer(action, payload or {})
	end)
	if not success or type(reply) ~= "table" then
		return { ok = false, err = "Connection problem. Try again." }
	end
	return reply :: Net.Reply
end

function Api.useAbility(slot: string, aim: Vector3)
	abilityRemote:FireServer(slot, aim)
end

return Api
