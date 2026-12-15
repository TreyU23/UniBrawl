--!strict
-- Pure economy rules: coins, AFK tiers, weekday/weekend bonuses, selling, slots, xp.
-- All time based rules use UTC (DEFAULT: the outline does not say which timezone).

local Config = require(script.Parent.Config)
local Rarity = require(script.Parent.Rarity)

local Economy = {}

local SECONDS_PER_DAY = 86400

function Economy.dayNumber(t: number): number
	return math.floor(t / SECONDS_PER_DAY)
end

-- 0 = Monday ... 6 = Sunday. Day 0 (1970-01-01) was a Thursday.
function Economy.weekdayIndex(t: number): number
	return (Economy.dayNumber(t) + 3) % 7
end

-- Unique number per Monday-based week (the day number of that week's Monday).
function Economy.weekKey(t: number): number
	local d = Economy.dayNumber(t)
	return d - ((d + 3) % 7)
end

function Economy.isWeekend(t: number): boolean
	return Economy.weekdayIndex(t) >= 5
end

-- (OUTLINE) each kill is worth 100 coins; weekends kill 5x coins.
function Economy.killCoins(t: number): number
	local base = Config.Coins.Kill
	if Economy.isWeekend(t) then
		return base * Config.Coins.WeekendKillMultiplier
	end
	return base
end

-- (OUTLINE) each assist is worth 50 coins. The weekend bonus applies to kills only.
function Economy.assistCoins(_t: number): number
	return Config.Coins.Assist
end

-- (OUTLINE) weekdays 1.5x AFK.
function Economy.afkMultiplier(t: number): number
	if Economy.isWeekend(t) then
		return 1
	end
	return Config.Coins.WeekdayAfkMultiplier
end

function Economy.afkMaxTier(): number
	return #Config.Coins.AfkRates
end

-- Coins per minute at a tier, before the weekday multiplier.
function Economy.afkRate(tier: number): number
	local rates = Config.Coins.AfkRates
	local idx = math.clamp(math.floor(tier), 1, #rates)
	return rates[idx]
end

-- Cost to upgrade FROM `tier` to tier + 1, or nil at max tier.
function Economy.afkUpgradeCost(tier: number): number?
	return Config.Coins.AfkUpgradeCosts[tier]
end

function Economy.sellValue(rarityId: string, hasSkin: boolean): number
	local base = Config.Coins.SellValues[rarityId] or 0
	if hasSkin then
		return math.floor(base * (1 + Config.Coins.SkinSellBonus))
	end
	return base
end

-- Price of the next slot pack given how many were already bought.
function Economy.slotPrice(purchased: number): number
	return Config.Inventory.SlotCoinPriceBase + Config.Inventory.SlotCoinPriceStep * purchased
end

function Economy.maxSlotPurchases(): number
	return math.floor(Config.Inventory.MaxExtraSlots / Config.Inventory.SlotsPerPurchase)
end

-- xp needed to go from `level` to level + 1.
function Economy.xpToNext(level: number): number
	return 100 + 60 * (level - 1)
end

-- Adds xp and returns the new level, xp and how many levels were gained. Level is capped.
function Economy.addXp(level: number, xp: number, amount: number): (number, number, number)
	local maxLevel = Config.Inventory.MaxLevel
	local gained = 0
	if level >= maxLevel then
		return maxLevel, 0, 0
	end
	xp += amount
	while level < maxLevel and xp >= Economy.xpToNext(level) do
		xp -= Economy.xpToNext(level)
		level += 1
		gained += 1
	end
	if level >= maxLevel then
		xp = 0
	end
	return level, xp, gained
end

function Economy.rarityIndexOf(rarityId: string): number
	return Rarity.index(rarityId)
end

return Economy
