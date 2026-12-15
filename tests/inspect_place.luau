--!nocheck
-- Loads the built place file with Lune's Roblox library and prints its script tree, proving
-- the .rbxlx parses and contains what Studio will expect.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local game = roblox.deserializePlace(fs.readFile("UniBrawl.rbxlx"))
local counts = { Script = 0, LocalScript = 0, ModuleScript = 0 }
local empty = {}

local function walk(inst, depth)
	local cls = inst.ClassName
	if counts[cls] ~= nil then
		counts[cls] += 1
		local ok, src = pcall(function()
			return inst.Source
		end)
		if not ok or #src == 0 then
			table.insert(empty, inst:GetFullName())
		end
	end
	for _, child in inst:GetChildren() do
		walk(child, depth + 1)
	end
end

for _, name in { "ReplicatedStorage", "ServerScriptService", "StarterPlayer" } do
	local svc = game:GetService(name)
	print(name)
	local function show(i, indent)
		local extra = ""
		if i.ClassName == "Script" or i.ClassName == "LocalScript" then
			extra = "  [" .. i.ClassName .. ", RunContext=" .. tostring(i.RunContext) .. "]"
		end
		print(string.rep("  ", indent) .. i.Name .. " (" .. i.ClassName .. ")" .. extra)
		if i.ClassName == "Folder" or i.ClassName == "StarterPlayerScripts" or i.ClassName == "StarterPlayer" then
			for _, c in i:GetChildren() do
				if c.ClassName == "Folder" or c.ClassName == "StarterPlayerScripts" or c.ClassName == "Script" or c.ClassName == "LocalScript" then
					show(c, indent + 1)
				end
			end
		end
	end
	for _, c in svc:GetChildren() do
		show(c, 1)
	end
	walk(svc, 0)
end
local charScripts = game:GetService("StarterPlayer"):FindFirstChild("StarterCharacterScripts")
print("StarterCharacterScripts/Health present: " .. tostring(charScripts ~= nil and charScripts:FindFirstChild("Health") ~= nil))
print(string.format("\nScripts: %d  LocalScripts: %d  ModuleScripts: %d", counts.Script, counts.LocalScript, counts.ModuleScript))
print("Scripts with empty source: " .. #empty)
