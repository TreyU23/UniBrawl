--!strict
-- Shared data shapes. This module only exports types (and an empty table) so it can be
-- required from anywhere without creating dependency cycles.

export type Rewards = {
	coins: number?,
	xp: number?, -- character xp for the equipped character
	tokens: number?, -- active event tokens
	potions: { [string]: number }?, -- luck potion tier id -> count
	packs: { [string]: number }?, -- pack id -> count
}

export type QuestKind =
	"kill"
	| "assist"
	| "openPack"
	| "afkMinute"
	| "damage"
	| "ability"
	| "ultimate"
	| "sell"
	| "trade"
	| "worldKill"

export type QuestDef = {
	id: string,
	section: string, -- "daily" | "weekly" | "event"
	name: string,
	kind: QuestKind,
	target: number,
	minWorld: number?, -- worldKill / kill only count in this world index or higher
	rewards: Rewards,
}

export type QuestEntry = {
	id: string,
	p: number,
	claimed: boolean,
}

export type QuestState = {
	dailyKey: number,
	daily: { QuestEntry },
	weeklyKey: number,
	weekly: { QuestEntry },
	eventId: string?,
	event: { QuestEntry },
	eventPrizeClaimed: boolean,
}

export type AwakeningState = {
	step: number,
	p: number,
}

export type CharInstance = {
	uid: string,
	id: string,
	level: number,
	xp: number,
	awakened: boolean,
	skin: string?,
	locked: boolean, -- protects from selling
	rb: boolean, -- obtained with Robux (affects trade policy)
	n: number, -- acquisition serial (sort order)
	aq: AwakeningState?,
}

export type Card = {
	id: string,
	rarity: string,
	skin: string?,
}

export type PendingOpen = {
	pack: string,
	cards: { Card },
	pitySlot: number?,
	pityTarget: string?,
	paid: boolean, -- came from a Robux-bought pack
}

export type PotionState = {
	owned: { [string]: number },
	activeMult: number, -- 0 = none
	remaining: number, -- seconds left of the active potion
}

export type Settings = {
	autoRipPack: string,
	autoSellMaxRarity: number, -- 0 = off, otherwise rarity index and below is sold
	autoSellDupes: boolean,
}

export type Profile = {
	version: number,
	coins: number,
	coinsEarned: number,
	sp: number,
	kills: number,
	assists: number,
	deaths: number,
	chars: { [string]: CharInstance },
	nextN: number,
	extraSlots: number,
	equippedUid: string?,
	packs: { [string]: number },
	packsPaid: { [string]: number },
	pity: { [string]: number },
	pending: PendingOpen?,
	afkTier: number,
	afkCarry: number,
	afkSeconds: number,
	potions: PotionState,
	quests: QuestState,
	settings: Settings,
	flags: { starterClaimed: boolean, transcendentSelectCredit: boolean, transcendentSelectUsed: boolean },
	events: { tokens: { [string]: number }, lockedBought: { [string]: boolean } },
	worldKills: { [string]: number },
	receipts: { string },
}

return {}
