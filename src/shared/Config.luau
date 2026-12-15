--!strict
-- ============================================================================
-- UniBrawl central configuration.
-- Every number the outline did not specify is a DEFAULT chosen here. They are all
-- collected in this one file so you can tune them without touching game logic.
-- Items marked (OUTLINE) come straight from the design outline.
-- Items marked (DEFAULT) are values I had to choose because the outline is silent.
-- ============================================================================

local Config = {}

Config.GameName = "UniBrawl"

-- Display names. false = the parody / generic names (recommended for a public game,
-- avoids trademarked names). true = the real names written in the outline.
Config.UseRealNames = false

-- The event that is currently running. Change this each update ("Every update gets a
-- new event" - OUTLINE). Must match an id in Events.luau, or nil for no event.
Config.ActiveEventId = "big_three" :: string?
-- Events listed here are over: their locked character joins the normal drop pool
-- as transcendent ("Locked can later be added to transcendent" - OUTLINE).
Config.RetiredEventIds = {} :: { string }

Config.Cards = {
	PerPack = 5, -- (OUTLINE) choose from 5 cards
	SkinChance = 0.06, -- (DEFAULT) chance a pulled character carries a skin
}

Config.Inventory = {
	BaseSlots = 30, -- (DEFAULT) limited slots
	SlotsPerPurchase = 5, -- (DEFAULT)
	MaxExtraSlots = 170, -- (DEFAULT) hard cap = 200 total slots
	SlotCoinPriceBase = 20000, -- (DEFAULT) "high amounts of coins"
	SlotCoinPriceStep = 10000, -- (DEFAULT) each purchase costs this much more
	MaxLevel = 20, -- (OUTLINE) lvl 20 max
	AwakeningMinLevel = 5, -- (OUTLINE) lvl 5 can start awakening quests
}

Config.Coins = {
	Kill = 100, -- (OUTLINE)
	Assist = 50, -- (OUTLINE)
	WeekendKillMultiplier = 5, -- (OUTLINE) "Weekends kill 5x coins" (kills only, not assists)
	WeekdayAfkMultiplier = 1.5, -- (OUTLINE) "Week days 1.5x AFK"
	AfkRates = { 5, 10, 15, 20 }, -- (OUTLINE) coins per minute per tier
	AfkUpgradeCosts = { 5000, 15000, 30000 }, -- (OUTLINE) cost to reach tier 2, 3, 4
	TranscendentSelectPrice = 50000, -- (OUTLINE) one time buy, you pick the transcendent
	-- (DEFAULT) refund value per rarity. Tuned so that even with the 2x luck potion the
	-- expected refund of a pack stays below the pack price (checked by tests/economy).
	SellValues = {
		common = 50,
		rare = 150,
		epic = 400,
		legendary = 1200,
		mythic = 4000,
		celestial = 12000,
		transcendent = 30000,
	} :: { [string]: number },
	SkinSellBonus = 0.25, -- (DEFAULT) skinned characters refund 25% more
}

Config.Luck = {
	DurationSeconds = 600, -- (DEFAULT) one potion = 10 minutes (counts down while online)
	MaxStackedSeconds = 6 * 3600, -- (DEFAULT) cap on stacked time
}

Config.Progress = {
	SkillPointsPerKill = 10, -- (DEFAULT) "skill rank" = lifetime skill points
	SkillPointsPerAssist = 4,
	XpPerKill = 25, -- (DEFAULT) character xp
	XpPerAssist = 10,
}

Config.Combat = {
	Cooldowns = { M1 = 0.6, Q = 7, E = 10, R = 13, F = 18 } :: { [string]: number }, -- (OUTLINE) Q/E/R/F
	UltMax = 100, -- (OUTLINE) 100% ult meter
	UltPerDamage = 0.15, -- (DEFAULT)
	UltPerKill = 20, -- (DEFAULT)
	UltPerAssist = 8, -- (DEFAULT)
	AssistWindowSeconds = 15, -- (DEFAULT) damage dealt within this window earns an assist
	AssistMinDamage = 15, -- (DEFAULT) minimum damage to count as an assist
	SameVictimRewardCooldown = 30, -- (DEFAULT) anti-farm: repeat kills of one victim pay nothing
	MaxAimDistance = 400, -- (DEFAULT) aim points further than this are clamped
	AbilityRatePerSecond = 8, -- (DEFAULT) server side spam guard
	AwakenSeconds = 20, -- (DEFAULT) awakened form duration
	FinalFormSeconds = 30, -- (DEFAULT) duration once the awakening quest line is complete
	RespawnSeconds = 3,
	BaseHealth = 150, -- (DEFAULT)
	BaseWalkSpeed = 16,
}

Config.Data = {
	StoreName = "UniBrawlProfiles_v1",
	AutosaveSeconds = 60,
	LockTimeoutSeconds = 180, -- a session lock older than this is considered abandoned
	LoadRetries = 5,
}

Config.Trade = {
	MaxOfferSize = 20, -- (DEFAULT)
	RequestTimeoutSeconds = 30,
	SessionTimeoutSeconds = 300,
	ConfirmDelaySeconds = 3, -- both players ready, then a short lock before the swap
}

Config.Bounty = {
	MinCoins = 500, -- (DEFAULT)
	MaxCoins = 250000, -- (DEFAULT)
	-- Robux bounty tiers. productKey is looked up in Config.Products.
	RobuxTiers = {
		{ productKey = "bounty_small", coins = 5000, robux = 49 },
		{ productKey = "bounty_medium", coins = 25000, robux = 199 },
		{ productKey = "bounty_large", coins = 100000, robux = 699 },
	} :: { { productKey: string, coins: number, robux: number } },
}

Config.Afk = {
	QuestMinuteProgress = true,
}

-- (DEFAULT) Robux prices are placeholders shown in the UI. The REAL price is whatever you
-- set on the Developer Product in Creator Hub. Set each id below to your real DevProduct
-- id. A value of 0 means "not configured": the Robux button is hidden and the server
-- refuses to sell it.
Config.Products = {
	pack_common = { id = 0, robux = 49 },
	pack_rare = { id = 0, robux = 149 },
	pack_legendary = { id = 0, robux = 499 },
	slots_plus = { id = 0, robux = 99 },
	potion_x1_2 = { id = 0, robux = 29 },
	potion_x1_5 = { id = 0, robux = 59 },
	potion_x2 = { id = 0, robux = 99 },
	transcendent_select = { id = 0, robux = 999 },
	event_character = { id = 0, robux = 799 },
	bounty_small = { id = 0, robux = 49 },
	bounty_medium = { id = 0, robux = 199 },
	bounty_large = { id = 0, robux = 699 },
} :: { [string]: { id: number, robux: number } }

-- Server side remote rate limits (calls per second, burst). Default is used when an
-- action has no entry.
Config.RateLimit = {
	Default = { rate = 4, burst = 8 },
}

return Config
