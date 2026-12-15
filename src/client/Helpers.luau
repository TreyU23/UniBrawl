--!strict
-- Small display helpers shared by the UI panels.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Roster = require(Shared:WaitForChild("Roster"))
local Util = require(Shared:WaitForChild("Util"))

local State = require(script.Parent:WaitForChild("State"))

local Helpers = {}

function Helpers.charName(id: string): string
	local def = Roster.get(id)
	if def == nil then
		return id
	end
	return Roster.displayName(def)
end

function Helpers.rarityName(id: string): string
	local info = Rarity.get(id)
	if info == nil then
		return id
	end
	return info.name
end

function Helpers.coins(n: number): string
	return Util.formatNumber(n)
end

function Helpers.pct(p: number): string
	if p >= 10 then
		return string.format("%.1f%%", p)
	end
	return string.format("%.2f%%", p)
end

-- Seconds of luck potion remaining right now (the server value is a snapshot).
local potionStamp = os.clock()
State.onChange(function(delta)
	if delta.potions ~= nil then
		potionStamp = os.clock()
	end
end)

function Helpers.luck(): (number, number)
	local potions = State.get("potions")
	if type(potions) ~= "table" then
		return 1, 0
	end
	local remaining = (potions.remaining or 0) - (os.clock() - potionStamp)
	if remaining > 0 and (potions.activeMult or 0) > 0 then
		return potions.activeMult, remaining
	end
	return 1, 0
end

-- Characters sorted for display (rarity first, then acquisition order).
function Helpers.sortedChars(): { { [string]: any } }
	local chars: any = State.get("chars")
	local list: { { [string]: any } } = {}
	if type(chars) ~= "table" then
		return list
	end
	for _, inst in pairs(chars :: { [string]: { [string]: any } }) do
		table.insert(list, inst)
	end
	table.sort(list, function(a: { [string]: any }, b: { [string]: any }): boolean
		local ra = Rarity.index((Roster.get(a.id) or { rarity = "common" }).rarity)
		local rb = Rarity.index((Roster.get(b.id) or { rarity = "common" }).rarity)
		if ra ~= rb then
			return ra > rb
		end
		return (a.n or 0) < (b.n or 0)
	end)
	return list
end

function Helpers.rewardText(r: { [string]: any }): string
	local parts: { string } = {}
	if r.coins then
		table.insert(parts, Util.formatNumber(tonumber(r.coins) or 0) .. " coins")
	end
	if r.xp then
		table.insert(parts, tostring(r.xp) .. " xp")
	end
	if r.tokens then
		table.insert(parts, tostring(r.tokens) .. " tokens")
	end
	if r.potions then
		for tier, n in pairs(r.potions :: { [string]: any }) do
			table.insert(parts, tostring(n) .. "x " .. tostring(tier))
		end
	end
	if r.packs then
		for pack, n in pairs(r.packs :: { [string]: any }) do
			table.insert(parts, tostring(n) .. "x " .. tostring(pack) .. " pack")
		end
	end
	return table.concat(parts, ", ")
end

function Helpers.productAvailable(key: string?): boolean
	if key == nil then
		return false
	end
	local info = Config.Products[key]
	return info ~= nil and info.id ~= 0
end

return Helpers
