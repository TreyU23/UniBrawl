--!strict
-- Pure combat stat maths: rarity/level scaling, awakened form, passives.
-- Every character has: M1 + Q/E/R/F (the "5 attacks"), one passive, and an awakened form
-- (activated with G at 100% ultimate charge). See Abilities.luau for the attacks.

local Config = require(script.Parent.Config)
local Rarity = require(script.Parent.Rarity)
local Util = require(script.Parent.Util)

local Stats = {}

export type AwakenParams = {
	name: string,
	damage: number, -- outgoing damage multiplier
	speed: number, -- walk speed multiplier
	cooldown: number, -- cooldown multiplier (lower = faster)
	seconds: number,
}

-- Awakened form. Before the awakening quest line is complete the temporary "Awakened"
-- state is weaker; once the quest line is done (inst.awakened = true) G activates the
-- character's full final form. (DEFAULT interpretation, see DESIGN.md)
Stats.AwakenBase = {
	name = "Awakened",
	damage = 1.25,
	speed = 1.10,
	cooldown = 0.80,
	seconds = Config.Combat.AwakenSeconds,
} :: AwakenParams

Stats.AwakenFinal = {
	name = "Final Form",
	damage = 1.45,
	speed = 1.15,
	cooldown = 0.65,
	seconds = Config.Combat.FinalFormSeconds,
} :: AwakenParams

function Stats.awakenParams(finalForm: boolean): AwakenParams
	if finalForm then
		return Stats.AwakenFinal
	end
	return Stats.AwakenBase
end

function Stats.rarityDamage(rarity: string): number
	return 1 + 0.08 * (Rarity.index(rarity) - 1)
end

function Stats.levelDamage(level: number): number
	return 1 + 0.02 * (math.clamp(level, 1, Config.Inventory.MaxLevel) - 1)
end

function Stats.damageMultiplier(rarity: string, level: number): number
	return Stats.rarityDamage(rarity) * Stats.levelDamage(level)
end

function Stats.maxHealth(rarity: string, level: number): number
	local r = 1 + 0.06 * (Rarity.index(rarity) - 1)
	local l = 1 + 0.015 * (math.clamp(level, 1, Config.Inventory.MaxLevel) - 1)
	return math.floor(Config.Combat.BaseHealth * r * l)
end

-- ---------------------------------------------------------------------------
-- Passives (OUTLINE: every character has a passive)
-- ---------------------------------------------------------------------------
export type PassiveInfo = {
	id: string,
	name: string,
	description: string,
}

Stats.Passives = {
	crit = { id = "crit", name = "Critical Edge", description = "10% chance to deal 1.5x damage." },
	lifesteal = { id = "lifesteal", name = "Bloodlust", description = "Heal for 8% of damage dealt." },
	charge = { id = "charge", name = "Overcharge", description = "Ultimate meter fills 30% faster." },
	executioner = { id = "executioner", name = "Executioner", description = "+20% damage to targets below 30% health." },
	momentum = { id = "momentum", name = "Momentum", description = "Hitting an enemy grants +15% move speed for 2s." },
	guardian = { id = "guardian", name = "Guardian", description = "Take 12% less damage." },
	fury = { id = "fury", name = "Fury", description = "+15% damage while below 40% health." },
	regeneration = { id = "regeneration", name = "Regeneration", description = "Heal 2% max health per second after 5s out of combat." },
} :: { [string]: PassiveInfo }

Stats.CritChance = 0.10
Stats.CritMultiplier = 1.5
Stats.LifestealFraction = 0.08
Stats.UltChargeMultiplier = 1.3
Stats.ExecutionerThreshold = 0.30
Stats.ExecutionerBonus = 1.20
Stats.GuardianReduction = 0.88
Stats.FuryThreshold = 0.40
Stats.FuryBonus = 1.15
Stats.MomentumSpeed = 1.15
Stats.MomentumSeconds = 2
Stats.RegenFraction = 0.02
Stats.RegenDelay = 5

export type HitContext = {
	victimHealthFraction: number,
	attackerHealthFraction: number,
}

-- Multiplier applied to damage this character DEALS because of its passive.
function Stats.outgoingMultiplier(passive: string?, ctx: HitContext, rng: Util.Rng): number
	if passive == "crit" then
		if rng:NextNumber() < Stats.CritChance then
			return Stats.CritMultiplier
		end
	elseif passive == "executioner" then
		if ctx.victimHealthFraction <= Stats.ExecutionerThreshold then
			return Stats.ExecutionerBonus
		end
	elseif passive == "fury" then
		if ctx.attackerHealthFraction <= Stats.FuryThreshold then
			return Stats.FuryBonus
		end
	end
	return 1
end

-- Multiplier applied to damage this character TAKES.
function Stats.incomingMultiplier(passive: string?): number
	if passive == "guardian" then
		return Stats.GuardianReduction
	end
	return 1
end

function Stats.lifesteal(passive: string?, damageDealt: number): number
	if passive == "lifesteal" then
		return damageDealt * Stats.LifestealFraction
	end
	return 0
end

function Stats.ultGainMultiplier(passive: string?): number
	if passive == "charge" then
		return Stats.UltChargeMultiplier
	end
	return 1
end

return Stats
