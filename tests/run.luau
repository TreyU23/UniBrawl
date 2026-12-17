--!nocheck
-- Run with:  lune run tests/run   (from the UniBrawl folder)

local process = require("@lune/process")
local Harness = require("./harness")

local shared = Harness.mount("src/shared", "Shared")
local function load(name)
	return Harness.require(shared[name])
end

local passed, failed = 0, 0
local failures = {}
local currentGroup = ""

local T = {}

function T.group(name)
	currentGroup = name
	print("\n== " .. name)
end

function T.test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  ok   " .. name)
	else
		failed += 1
		table.insert(failures, currentGroup .. " / " .. name .. ": " .. tostring(err))
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end

function T.eq(a, b, msg)
	if a ~= b then
		error((msg or "values differ") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")", 2)
	end
end

function T.near(a, b, tol, msg)
	if math.abs(a - b) > tol then
		error((msg or "not close") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. " +/- " .. tostring(tol) .. ")", 2)
	end
end

function T.truthy(v, msg)
	if not v then
		error(msg or "expected truthy", 2)
	end
end

function T.falsy(v, msg)
	if v then
		error(msg or "expected falsy", 2)
	end
end

local specs = {
	"specs/roster",
	"specs/packs",
	"specs/economy",
	"specs/quests",
	"specs/inventory",
	"specs/trade",
	"specs/misc",
	"specs/metropolis",
}

for _, spec in ipairs(specs) do
	local fn = require("./" .. spec)
	fn(T, load, Harness)
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	print("\nFailures:")
	for _, f in ipairs(failures) do
		print(" - " .. f)
	end
	process.exit(1)
end
