--!strict
-- Event tokens, the event-locked character and event restrictions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Events = require(Shared:WaitForChild("Events"))
local InventoryLogic = require(Shared:WaitForChild("InventoryLogic"))
local Roster = require(Shared:WaitForChild("Roster"))

local CharacterService = require(script.Parent:WaitForChild("CharacterService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local EventService = {}

-- During a roster-restricted event only characters from the event's IPs may enter worlds.
function EventService.canEnterWorlds(player: Player): (boolean, string?)
	local ev = Events.active()
	if ev == nil or not ev.restrictRoster then
		return true, nil
	end
	local _, def = CharacterService.getEquipped(player)
	if def == nil then
		return false, "Equip a character first."
	end
	if Events.allowsCharacter(ev, def) then
		return true, nil
	end
	-- Never lock a player out of the game: if they own no eligible character at all, the
	-- restriction is waived for them.
	local profile = DataService.get(player)
	if profile ~= nil then
		local ownsEligible = false
		for _, inst in pairs(profile.chars) do
			local owned = Roster.get(inst.id)
			if owned ~= nil and Events.allowsCharacter(ev, owned) then
				ownsEligible = true
				break
			end
		end
		if not ownsEligible then
			return true, nil
		end
	end
	return false, ev.name .. " event: equip a character from " .. table.concat(EventService.ipNames(ev), ", ") .. "."
end

function EventService.ipNames(ev: Events.EventDef): { string }
	local out: { string } = {}
	for _, ipId in ipairs(ev.ips) do
		table.insert(out, Roster.ipName(ipId))
	end
	return out
end

function EventService.onKill(player: Player)
	local ev = Events.active()
	if ev ~= nil then
		PlayerState.addEventTokens(player, ev.id, ev.tokensPerKill)
	end
end

-- Gives the active event's locked character. `paid` = bought with Robux. `force` ignores
-- the slot limit (Robux purchases must never get stuck on a full inventory).
function EventService.grantLocked(player: Player, ev: Events.EventDef, paid: boolean, force: boolean): (boolean, string?)
	local profile = DataService.get(player)
	if profile == nil then
		return false, "Data not loaded."
	end
	local inst, err = InventoryLogic.add(profile, ev.lockedChar, { rb = paid, force = force })
	if inst == nil then
		return false, err
	end
	PlayerState.mark(player, "inventory")
	return true, nil
end

function EventService.buyLockedWithTokens(player: Player): (boolean, string?)
	local profile = DataService.get(player)
	local ev = Events.active()
	if profile == nil then
		return false, "Data not loaded."
	end
	if ev == nil then
		return false, "No event is running."
	end
	if not Events.lockedCharPurchasable(ev) then
		return false, "This event is over. The character now drops from packs."
	end
	if profile.events.lockedBought[ev.id] then
		return false, "You already bought this event character."
	end
	local tokens = profile.events.tokens[ev.id] or 0
	if tokens < ev.lockedCharTokens then
		return false, "You need " .. ev.lockedCharTokens .. " " .. ev.tokenName .. "."
	end
	if InventoryLogic.free(profile) < 1 then
		return false, "Inventory is full."
	end
	local ok, err = EventService.grantLocked(player, ev, false, false)
	if not ok then
		return false, err
	end
	profile.events.tokens[ev.id] = tokens - ev.lockedCharTokens
	profile.events.lockedBought[ev.id] = true
	PlayerState.mark(player, "events")
	PlayerState.notify(player, "You unlocked " .. Roster.displayName(Roster.Chars[ev.lockedChar]) .. "!", "success")
	return true, nil
end

return EventService
