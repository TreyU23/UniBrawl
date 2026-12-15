--!strict
-- Quests (OUTLINE): daily (4) and weekly (5) standard quests, event quests, and the
-- multi-step awakening quest line. Pure logic; the server applies the returned rewards.
--
-- Decisions:
--   * Daily/weekly sets are picked deterministically from a pool by the UTC day/week
--     number, so every player sees the same set and resets happen at 00:00 UTC (weekly on
--     Monday 00:00 UTC).
--   * Awakening quests advance automatically; each step pays coins, the last step grants the
--     awakened (final) form. Progress is tracked per character instance.

local Config = require(script.Parent.Config)
local Economy = require(script.Parent.Economy)
local Events = require(script.Parent.Events)
local Types = require(script.Parent.Types)
local Util = require(script.Parent.Util)

local Quests = {}

local DAILY_COUNT = 4 -- (OUTLINE)
local WEEKLY_COUNT = 5 -- (OUTLINE)

local function def(
	id: string,
	section: string,
	name: string,
	kind: Types.QuestKind,
	target: number,
	rewards: Types.Rewards,
	minWorld: number?
): Types.QuestDef
	return { id = id, section = section, name = name, kind = kind, target = target, rewards = rewards, minWorld = minWorld }
end

Quests.DailyPool = {
	def("d_kill_5", "daily", "Defeat 5 players", "kill", 5, { coins = 1000, xp = 40 }),
	def("d_kill_10", "daily", "Defeat 10 players", "kill", 10, { coins = 2200, xp = 80 }),
	def("d_assist_5", "daily", "Get 5 assists", "assist", 5, { coins = 900, xp = 30 }),
	def("d_open_3", "daily", "Open 3 packs", "openPack", 3, { coins = 700, xp = 30 }),
	def("d_afk_10", "daily", "AFK for 10 minutes", "afkMinute", 10, { coins = 800 }),
	def("d_damage_2000", "daily", "Deal 2,000 damage", "damage", 2000, { coins = 1000, xp = 40 }),
	def("d_ability_30", "daily", "Use 30 abilities", "ability", 30, { coins = 600, xp = 30 }),
	def("d_ult_1", "daily", "Use your ultimate once", "ultimate", 1, { coins = 1200, potions = { x1_2 = 1 } }),
	def("d_sell_3", "daily", "Sell 3 characters", "sell", 3, { coins = 500 }),
} :: { Types.QuestDef }

Quests.WeeklyPool = {
	def("w_kill_50", "weekly", "Defeat 50 players", "kill", 50, { coins = 6000, xp = 200, potions = { x1_5 = 1 } }),
	def("w_world_20", "weekly", "Defeat 20 players in World 3 or higher", "worldKill", 20, { coins = 7500, xp = 250 }, 3),
	def("w_open_25", "weekly", "Open 25 packs", "openPack", 25, { coins = 5000, packs = { rare = 1 } }),
	def("w_afk_120", "weekly", "AFK for 120 minutes", "afkMinute", 120, { coins = 5000 }),
	def("w_damage_30000", "weekly", "Deal 30,000 damage", "damage", 30000, { coins = 6500, xp = 250 }),
	def("w_assist_30", "weekly", "Get 30 assists", "assist", 30, { coins = 4500, xp = 150 }),
	def("w_ult_10", "weekly", "Use your ultimate 10 times", "ultimate", 10, { coins = 5500, potions = { x2 = 1 } }),
	def("w_trade_1", "weekly", "Complete a trade", "trade", 1, { coins = 2500 }),
	def("w_sell_15", "weekly", "Sell 15 characters", "sell", 15, { coins = 3000 }),
} :: { Types.QuestDef }

Quests.Defs = {} :: { [string]: Types.QuestDef }
for _, d in ipairs(Quests.DailyPool) do
	Quests.Defs[d.id] = d
end
for _, d in ipairs(Quests.WeeklyPool) do
	Quests.Defs[d.id] = d
end

function Quests.getDef(id: string): Types.QuestDef?
	return Quests.Defs[id] or Events.QuestDefs[id]
end

-- ---------------------------------------------------------------------------
-- Standard / event quest state
-- ---------------------------------------------------------------------------
function Quests.newState(): Types.QuestState
	return {
		dailyKey = 0,
		daily = {},
		weeklyKey = 0,
		weekly = {},
		eventId = nil,
		event = {},
		eventPrizeClaimed = false,
	}
end

local function pick(pool: { Types.QuestDef }, count: number, seed: number): { Types.QuestEntry }
	local ids: { string } = {}
	for _, d in ipairs(pool) do
		table.insert(ids, d.id)
	end
	local shuffled = Util.seededShuffle(ids, seed)
	local out: { Types.QuestEntry } = {}
	for i = 1, math.min(count, #shuffled) do
		table.insert(out, { id = shuffled[i], p = 0, claimed = false })
	end
	return out
end

-- Rolls daily/weekly/event sets over when the period changed. Returns true if anything changed.
function Quests.rollover(state: Types.QuestState, now: number, activeEventId: string?): boolean
	local changed = false
	local day = Economy.dayNumber(now)
	if state.dailyKey ~= day then
		state.dailyKey = day
		state.daily = pick(Quests.DailyPool, DAILY_COUNT, day)
		changed = true
	end
	local week = Economy.weekKey(now)
	if state.weeklyKey ~= week then
		state.weeklyKey = week
		state.weekly = pick(Quests.WeeklyPool, WEEKLY_COUNT, week + 7919)
		changed = true
	end
	if state.eventId ~= activeEventId then
		state.eventId = activeEventId
		state.event = {}
		state.eventPrizeClaimed = false
		local ev = Events.get(activeEventId)
		if ev ~= nil then
			for _, qd in ipairs(ev.quests) do
				table.insert(state.event, { id = qd.id, p = 0, claimed = false })
			end
		end
		changed = true
	end
	return changed
end

export type Context = {
	worldIndex: number?,
}

local function bump(list: { Types.QuestEntry }, kind: string, amount: number, ctx: Context): boolean
	local changed = false
	for _, entry in ipairs(list) do
		local d = Quests.getDef(entry.id)
		if d ~= nil and d.kind == kind and not entry.claimed and entry.p < d.target then
			local okWorld = d.minWorld == nil or (ctx.worldIndex ~= nil and ctx.worldIndex >= d.minWorld)
			if okWorld then
				entry.p = math.min(d.target, entry.p + amount)
				changed = true
			end
		end
	end
	return changed
end

-- A "kill" also satisfies worldKill quests when the context carries the world index; both
-- kinds are bumped by the caller (QuestService passes kind="worldKill" separately).
function Quests.progress(state: Types.QuestState, kind: string, amount: number, ctx: Context?): boolean
	local c: Context = ctx or {}
	local a = bump(state.daily, kind, amount, c)
	local b = bump(state.weekly, kind, amount, c)
	local e = bump(state.event, kind, amount, c)
	return a or b or e
end

local function sectionList(state: Types.QuestState, section: string): { Types.QuestEntry }?
	if section == "daily" then
		return state.daily
	elseif section == "weekly" then
		return state.weekly
	elseif section == "event" then
		return state.event
	end
	return nil
end

-- Claims a finished quest. Returns the rewards or nil + error.
function Quests.claim(state: Types.QuestState, section: string, index: number): (Types.Rewards?, string?)
	local list = sectionList(state, section)
	if list == nil then
		return nil, "Unknown quest section."
	end
	local entry = list[index]
	if entry == nil then
		return nil, "No such quest."
	end
	local d = Quests.getDef(entry.id)
	if d == nil then
		return nil, "Quest no longer exists."
	end
	if entry.claimed then
		return nil, "Already claimed."
	end
	if entry.p < d.target then
		return nil, "Quest not finished."
	end
	entry.claimed = true
	return d.rewards, nil
end

function Quests.eventPrizeReady(state: Types.QuestState): boolean
	if state.eventPrizeClaimed or #state.event == 0 then
		return false
	end
	for _, entry in ipairs(state.event) do
		if not entry.claimed then
			return false
		end
	end
	return true
end

-- Returns the event prize (coins + pack) once every event quest has been claimed.
function Quests.claimEventPrize(state: Types.QuestState): (Events.EventDef?, string?)
	local ev = Events.get(state.eventId)
	if ev == nil then
		return nil, "No active event."
	end
	if not Quests.eventPrizeReady(state) then
		return nil, "Finish and claim every event quest first."
	end
	state.eventPrizeClaimed = true
	return ev, nil
end

-- ---------------------------------------------------------------------------
-- Awakening quest line
-- ---------------------------------------------------------------------------
export type AwakeningStep = {
	kind: Types.QuestKind,
	target: number,
	minWorld: number?,
	name: string,
	coins: number,
}

Quests.AwakeningSteps = {
	{ kind = "kill", target = 25, name = "Defeat 25 players with this character", coins = 3000 },
	{ kind = "ultimate", target = 3, name = "Use the ultimate 3 times", coins = 3000 },
	{ kind = "damage", target = 10000, name = "Deal 10,000 damage", coins = 5000 },
	{ kind = "worldKill", target = 15, minWorld = 3, name = "Defeat 15 players in World 3 or higher", coins = 7000 },
	{ kind = "assist", target = 25, name = "Get 25 assists", coins = 7000 },
} :: { AwakeningStep }

-- Granted when the last step completes.
Quests.AwakeningFinalRewards = { coins = 25000, xp = 500, potions = { x1_5 = 1 } } :: Types.Rewards

export type StartResult = { ok: boolean, err: string? }

function Quests.awakeningStart(inst: Types.CharInstance): StartResult
	if inst.awakened then
		return { ok = false, err = "Already awakened." }
	end
	if inst.aq ~= nil then
		return { ok = false, err = "Awakening quest already started." }
	end
	if inst.level < Config.Inventory.AwakeningMinLevel then
		return { ok = false, err = "Reach level " .. Config.Inventory.AwakeningMinLevel .. " first." }
	end
	inst.aq = { step = 1, p = 0 }
	return { ok = true, err = nil }
end

export type StepEvent = {
	step: number,
	coins: number,
	finished: boolean,
}

-- Advances the awakening quest of one character. Returns the completed-step events.
function Quests.awakeningProgress(inst: Types.CharInstance, kind: string, amount: number, ctx: Context?): { StepEvent }
	local events: { StepEvent } = {}
	local aq = inst.aq
	if aq == nil or inst.awakened then
		return events
	end
	local c: Context = ctx or {}
	local remaining = amount
	while remaining > 0 and inst.aq ~= nil do
		local state = inst.aq
		local step = Quests.AwakeningSteps[state.step]
		if step == nil or step.kind ~= kind then
			break
		end
		if step.minWorld ~= nil and (c.worldIndex == nil or c.worldIndex < step.minWorld) then
			break
		end
		local need = step.target - state.p
		local add = math.min(need, remaining)
		state.p += add
		remaining -= add
		if state.p >= step.target then
			local finished = state.step >= #Quests.AwakeningSteps
			table.insert(events, { step = state.step, coins = step.coins, finished = finished })
			if finished then
				inst.awakened = true
				inst.aq = nil
			else
				state.step += 1
				state.p = 0
			end
		end
	end
	return events
end

return Quests
