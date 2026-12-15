--!strict
-- Data-driven ability kits.
--
-- Scope note: ~120 characters x 5 unique hand-animated attacks cannot be generated from
-- code. Instead every character uses one of 7 KITS (each = M1 + Q + E + R + F built from
-- a handful of ARCHETYPES) and is flavoured by its element (name prefix + colour) and its
-- rarity/level scaling. To give a character unique moves, add an entry to `Overrides` with
-- its own five specs, or extend the kit tables. Visual effects are simple generated parts;
-- play real animations/VFX from CombatService.playFx if you have assets.
--
-- "5 attacks" (OUTLINE) is read as: M1 (basic attack) + Q + E + R + F. The outline's
-- cooldown table lists Q 7s, E 10s, R 13s, F 18s; G is the ultimate/awakening.

local Config = require(script.Parent.Config)
local Roster = require(script.Parent.Roster)

local Abilities = {}

export type Archetype = "strike" | "projectile" | "dash" | "burst" | "blast" | "beam" | "buff"

export type BuffSpec = {
	kind: string, -- "power" | "haste" | "shield"
	amount: number, -- power: +fraction damage, haste: +fraction speed, shield: absorb points
	seconds: number,
}

export type Spec = {
	name: string,
	archetype: Archetype,
	damage: number, -- base damage (per tick for beams)
	range: number?,
	radius: number?,
	speed: number?,
	angle: number?, -- cone width in degrees (strike)
	width: number?, -- beam width
	duration: number?, -- beam duration
	tick: number?, -- beam tick interval
	delay: number?, -- blast telegraph delay
	reverse: boolean?, -- dash away from the aim point
	buff: BuffSpec?,
}

export type Kit = {
	name: string,
	passive: string,
	M1: Spec,
	Q: Spec,
	E: Spec,
	R: Spec,
	F: Spec,
}

Abilities.Slots = { "M1", "Q", "E", "R", "F" }
Abilities.AllSlots = { "M1", "Q", "E", "R", "F", "G" }

Abilities.Kits = {
	swordsman = {
		name = "Swordsman",
		passive = "crit",
		M1 = { name = "Slash", archetype = "strike", damage = 9, range = 9, angle = 100 },
		Q = { name = "Dash Cut", archetype = "dash", damage = 16, range = 30, speed = 110, radius = 5 },
		E = { name = "Wave Slash", archetype = "projectile", damage = 20, range = 70, speed = 90, radius = 3.5 },
		R = { name = "Whirlwind", archetype = "burst", damage = 26, radius = 15 },
		F = { name = "Blade Storm", archetype = "blast", damage = 42, range = 60, radius = 18, delay = 0.6 },
	},
	brawler = {
		name = "Brawler",
		passive = "lifesteal",
		M1 = { name = "Punch", archetype = "strike", damage = 10, range = 8, angle = 90 },
		Q = { name = "Rush", archetype = "dash", damage = 15, range = 26, speed = 100, radius = 5 },
		E = { name = "Heavy Blow", archetype = "strike", damage = 26, range = 12, angle = 80 },
		R = { name = "Ground Pound", archetype = "burst", damage = 27, radius = 16 },
		F = { name = "Rage", archetype = "buff", damage = 0, buff = { kind = "power", amount = 0.5, seconds = 10 } },
	},
	mage = {
		name = "Mage",
		passive = "charge",
		M1 = { name = "Bolt", archetype = "projectile", damage = 8, range = 80, speed = 110, radius = 2.5 },
		Q = { name = "Eruption", archetype = "blast", damage = 20, range = 55, radius = 12, delay = 0.5 },
		E = { name = "Beam", archetype = "beam", damage = 6, range = 55, width = 4, duration = 1.2, tick = 0.2 },
		R = { name = "Orb", archetype = "projectile", damage = 32, range = 90, speed = 70, radius = 6 },
		F = { name = "Meteor", archetype = "blast", damage = 48, range = 70, radius = 20, delay = 0.8 },
	},
	gunner = {
		name = "Gunner",
		passive = "executioner",
		M1 = { name = "Shot", archetype = "projectile", damage = 7, range = 120, speed = 190, radius = 2 },
		Q = { name = "Evade Shot", archetype = "dash", damage = 10, range = 24, speed = 100, radius = 5, reverse = true },
		E = { name = "Heavy Shot", archetype = "projectile", damage = 24, range = 130, speed = 160, radius = 3 },
		R = { name = "Barrage", archetype = "beam", damage = 5, range = 70, width = 3, duration = 1.6, tick = 0.2 },
		F = { name = "Airstrike", archetype = "blast", damage = 44, range = 80, radius = 18, delay = 0.9 },
	},
	speedster = {
		name = "Speedster",
		passive = "momentum",
		M1 = { name = "Jab", archetype = "strike", damage = 7, range = 8, angle = 100 },
		Q = { name = "Flash Step", archetype = "dash", damage = 14, range = 40, speed = 140, radius = 5 },
		E = { name = "Overdrive", archetype = "buff", damage = 0, buff = { kind = "haste", amount = 0.4, seconds = 6 } },
		R = { name = "Cyclone", archetype = "burst", damage = 22, radius = 14 },
		F = { name = "Blitz", archetype = "dash", damage = 38, range = 60, speed = 160, radius = 6 },
	},
	tank = {
		name = "Tank",
		passive = "guardian",
		M1 = { name = "Smash", archetype = "strike", damage = 11, range = 8, angle = 90 },
		Q = { name = "Fortify", archetype = "buff", damage = 0, buff = { kind = "shield", amount = 50, seconds = 6 } },
		E = { name = "Shockwave", archetype = "burst", damage = 22, radius = 15 },
		R = { name = "Charge", archetype = "dash", damage = 25, range = 32, speed = 90, radius = 6 },
		F = { name = "Quake", archetype = "blast", damage = 38, range = 40, radius = 22, delay = 0.7 },
	},
	assassin = {
		name = "Assassin",
		passive = "fury",
		M1 = { name = "Stab", archetype = "strike", damage = 9, range = 8, angle = 80 },
		Q = { name = "Shadow Step", archetype = "dash", damage = 18, range = 34, speed = 130, radius = 4.5 },
		E = { name = "Throwing Knife", archetype = "projectile", damage = 18, range = 80, speed = 150, radius = 2 },
		R = { name = "Blade Dance", archetype = "burst", damage = 25, radius = 12 },
		F = { name = "Execution", archetype = "dash", damage = 46, range = 50, speed = 150, radius = 5 },
	},
} :: { [string]: Kit }

-- Optional per-character kits that replace the shared kit. Empty by default.
Abilities.Overrides = {} :: { [string]: Kit }

function Abilities.kitFor(def: Roster.CharDef): Kit
	local override = Abilities.Overrides[def.id]
	if override then
		return override
	end
	return Abilities.Kits[def.kit]
end

function Abilities.passiveFor(def: Roster.CharDef): string
	if def.passive ~= nil then
		return def.passive
	end
	return Abilities.kitFor(def).passive
end

function Abilities.spec(def: Roster.CharDef, slot: string): Spec?
	local kit = Abilities.kitFor(def)
	if slot == "M1" then
		return kit.M1
	elseif slot == "Q" then
		return kit.Q
	elseif slot == "E" then
		return kit.E
	elseif slot == "R" then
		return kit.R
	elseif slot == "F" then
		return kit.F
	end
	return nil
end

-- "Fire Slash" style display name.
function Abilities.displayName(def: Roster.CharDef, slot: string): string
	local s = Abilities.spec(def, slot)
	if s == nil then
		return slot
	end
	return def.element .. " " .. s.name
end

function Abilities.baseCooldown(slot: string): number
	return Config.Combat.Cooldowns[slot] or 0
end

function Abilities.isSlot(value: any): boolean
	if type(value) ~= "string" then
		return false
	end
	for _, s in ipairs(Abilities.AllSlots) do
		if s == value then
			return true
		end
	end
	return false
end

return Abilities
