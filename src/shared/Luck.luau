--!strict
-- Luck potions (OUTLINE): 2x, 1.5x, 1.2x luck for a period of time.
--   * Multiple of the SAME potion stack for longer time.
--   * DIFFERENT potions cannot be stacked for better odds: while one tier is active a
--     different tier is refused (the player waits for it to end).
-- Time counts down only while the player is online (DEFAULT).
-- How luck is applied is defined in PackLogic.effectiveWeights: it multiplies the weights
-- of epic-and-above, then everything is renormalized.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local Luck = {}

export type Tier = {
	id: string,
	mult: number,
	name: string,
	coins: number,
	productKey: string,
}

Luck.Tiers = {
	{ id = "x1_2", mult = 1.2, name = "1.2x Luck Potion", coins = 1500, productKey = "potion_x1_2" },
	{ id = "x1_5", mult = 1.5, name = "1.5x Luck Potion", coins = 4000, productKey = "potion_x1_5" },
	{ id = "x2", mult = 2, name = "2x Luck Potion", coins = 9000, productKey = "potion_x2" },
} :: { Tier }

Luck.ById = {} :: { [string]: Tier }
for _, t in ipairs(Luck.Tiers) do
	Luck.ById[t.id] = t
end

function Luck.get(id: string): Tier?
	return Luck.ById[id]
end

function Luck.newState(): Types.PotionState
	return { owned = {}, activeMult = 0, remaining = 0 }
end

function Luck.currentMultiplier(state: Types.PotionState): number
	if state.remaining > 0 and state.activeMult > 0 then
		return state.activeMult
	end
	return 1
end

function Luck.count(state: Types.PotionState, tierId: string): number
	return state.owned[tierId] or 0
end

function Luck.add(state: Types.PotionState, tierId: string, n: number)
	state.owned[tierId] = (state.owned[tierId] or 0) + n
end

-- Uses one owned potion. Returns ok, errorMessage.
function Luck.activate(state: Types.PotionState, tierId: string): (boolean, string?)
	local tier = Luck.ById[tierId]
	if tier == nil then
		return false, "Unknown potion."
	end
	if (state.owned[tierId] or 0) < 1 then
		return false, "You do not own that potion."
	end
	local active = state.remaining > 0 and state.activeMult > 0
	if active and math.abs(state.activeMult - tier.mult) > 1e-9 then
		return false, "A different luck potion is already active."
	end
	local newRemaining = (active and state.remaining or 0) + Config.Luck.DurationSeconds
	if newRemaining > Config.Luck.MaxStackedSeconds then
		return false, "Maximum stacked time reached."
	end
	state.owned[tierId] -= 1
	state.activeMult = tier.mult
	state.remaining = newRemaining
	return true, nil
end

-- Advances the timer. Returns true when the potion just ran out.
function Luck.tick(state: Types.PotionState, dt: number): boolean
	if state.remaining <= 0 then
		return false
	end
	state.remaining -= dt
	if state.remaining <= 0 then
		state.remaining = 0
		state.activeMult = 0
		return true
	end
	return false
end

return Luck
