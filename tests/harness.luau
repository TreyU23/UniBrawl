--!nocheck
-- Offline test harness (runs under Lune, not in Roblox).
-- It loads the real modules from src/shared with a tiny stand-in for Roblox's `script`
-- hierarchy, `require(ModuleScript)` and `Random`, so the production source files are tested
-- unmodified.

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Harness = {}

local cache = {}

-- Deterministic stand-in for Roblox's Random (LCG).
local RandomClass = {}
RandomClass.__index = RandomClass

function RandomClass.new(seed)
	local self = setmetatable({}, RandomClass)
	local s = seed or math.floor(os.clock() * 1e6) + 12345
	s = math.floor(s) % 2147483647
	if s <= 0 then
		s += 2147483646
	end
	self.state = s
	return self
end

function RandomClass:_next()
	self.state = (self.state * 48271) % 2147483647
	return self.state / 2147483647
end

function RandomClass:NextNumber(min, max)
	-- discard a couple of values for better low-bit behaviour
	self:_next()
	local v = self:_next()
	if min ~= nil and max ~= nil then
		return min + v * (max - min)
	end
	return v
end

function RandomClass:NextInteger(min, max)
	local v = self:NextNumber()
	return min + math.floor(v * (max - min + 1))
end

Harness.Random = RandomClass
Harness.extraEnv = {}

local function makeNode(name, path, isDir, parent)
	local node = { Name = name, _path = path, _isDir = isDir, Parent = parent, _children = {} }
	setmetatable(node, {
		__index = function(t, k)
			local child = rawget(t, "_children")[k]
			if child ~= nil then
				return child
			end
			if k == "WaitForChild" or k == "FindFirstChild" then
				return function(self, childName)
					return rawget(self, "_children")[childName]
				end
			end
			return nil
		end,
	})
	return node
end

local function scan(dirPath, parent)
	for _, entry in fs.readDir(dirPath) do
		local full = dirPath .. "/" .. entry
		if fs.isDir(full) then
			local node = makeNode(entry, full, true, parent)
			parent._children[entry] = node
			scan(full, node)
		elseif string.match(entry, "%.luau$") and not string.match(entry, "%.server%.luau$") and not string.match(entry, "%.client%.luau$") then
			local name = string.gsub(entry, "%.luau$", "")
			parent._children[name] = makeNode(name, full, false, parent)
		end
	end
end

local loadModule

function Harness.mount(dirPath, name)
	local root = makeNode(name, dirPath, true, nil)
	scan(dirPath, root)
	return root
end

function loadModule(node)
	if cache[node] ~= nil then
		return cache[node].value
	end
	assert(type(node) == "table" and node._path, "require() expects a ModuleScript node")
	local source = fs.readFile(node._path)
	local env = {
		script = node,
		require = loadModule,
		Random = RandomClass,
	}
	for k, v in pairs(Harness.extraEnv) do
		env[k] = v
	end
	local fn = luau.load(source, { debugName = node._path, environment = env })
	local entry = { value = nil }
	cache[node] = entry
	entry.value = fn()
	return entry.value
end

Harness.require = loadModule

-- Runs a (Server/Client) Script file with `parentNode` as script.Parent.
function Harness.runScript(path, parentNode)
	local node = makeNode("Main", path, false, parentNode)
	local env = { script = node, require = loadModule, Random = RandomClass }
	for k, v in pairs(Harness.extraEnv) do
		env[k] = v
	end
	local fn = luau.load(fs.readFile(path), { debugName = path, environment = env })
	return fn()
end

function Harness.reset()
	cache = {}
end

return Harness
