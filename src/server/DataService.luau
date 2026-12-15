--!strict
-- Persistence with a session lock (so one account can never be loaded on two servers at
-- once and duplicate characters/coins), autosave, save-on-leave and BindToClose.
--
-- Record format in the DataStore:  { data = <profile>, lock = { jobId = string, t = unix } }
--   * load  : UpdateAsync claims the lock (fails if another live server holds it).
--   * save  : UpdateAsync writes data only while WE still own the lock.
--   * leave : final save that also clears the lock.
-- In Studio without "Enable Studio Access to API Services" the DataStore is unavailable;
-- the player then gets an EPHEMERAL profile (not saved) so playtesting still works.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Profile = require(Shared:WaitForChild("Profile"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))

local DataService = {}

type Session = {
	profile: Types.Profile,
	ephemeral: boolean,
	saving: boolean,
	released: boolean,
	lostLock: boolean,
}

local sessions: { [Player]: Session } = {}
local loadedCallbacks: { (Player, Types.Profile) -> () } = {}
local removingCallbacks: { (Player, Types.Profile) -> () } = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.Data.StoreName)
	end)
	if ok then
		store = result
	else
		warn("[UniBrawl] DataStore unavailable: " .. tostring(result))
	end
end

local function keyFor(player: Player): string
	return "P" .. tostring(player.UserId)
end

function DataService.get(player: Player): Types.Profile?
	local s = sessions[player]
	if s == nil then
		return nil
	end
	return s.profile
end

function DataService.isEphemeral(player: Player): boolean
	local s = sessions[player]
	return s ~= nil and s.ephemeral
end

function DataService.onLoaded(cb: (Player, Types.Profile) -> ())
	table.insert(loadedCallbacks, cb)
end

function DataService.onRemoving(cb: (Player, Types.Profile) -> ())
	table.insert(removingCallbacks, cb)
end

-- Tries to claim the lock and read the profile. Returns data, ephemeral, errorMessage.
local function fetch(player: Player): (any, boolean, string?)
	local ds = store
	if ds == nil then
		if RunService:IsStudio() then
			return nil, true, nil
		end
		return nil, false, "Data service is unavailable. Please rejoin."
	end
	local lastErr = "unknown"
	for attempt = 1, Config.Data.LoadRetries do
		if player.Parent == nil then
			return nil, false, "left"
		end
		local lockedByOther = false
		local ok, result = pcall(function()
			return ds:UpdateAsync(keyFor(player), function(old: any)
				if type(old) == "table" and type(old.lock) == "table" then
					local lock = old.lock
					local fresh = type(lock.t) == "number" and os.time() - lock.t < Config.Data.LockTimeoutSeconds
					if lock.jobId ~= game.JobId and fresh then
						lockedByOther = true
						return nil -- cancel the update
					end
				end
				local record: any = if type(old) == "table" then old else {}
				record.lock = { jobId = game.JobId, t = os.time() }
				return record
			end)
		end)
		if ok and not lockedByOther then
			local record: any = result
			if type(record) == "table" then
				return record.data, false, nil
			end
			return nil, false, nil
		end
		if lockedByOther then
			lastErr = "Your data is still open on another server. Please rejoin in a minute."
		elseif not ok then
			lastErr = tostring(result)
			if RunService:IsStudio() then
				warn("[UniBrawl] DataStore error in Studio, using a temporary profile: " .. lastErr)
				return nil, true, nil
			end
		end
		task.wait(1.5 + attempt * 1.5)
	end
	return nil, false, lastErr
end

-- Saves the profile. `release` also clears the session lock. Returns true on success.
function DataService.save(player: Player, release: boolean): boolean
	local s = sessions[player]
	if s == nil then
		return false
	end
	if s.ephemeral then
		return true
	end
	local ds = store
	if ds == nil then
		return false
	end
	-- never run two saves for the same player at the same time
	local waited = 0
	while s.saving and waited < 30 do
		task.wait(0.1)
		waited += 0.1
	end
	if s.saving or s.released or s.lostLock then
		return false
	end
	s.saving = true
	local snapshot = Util.deepCopy(s.profile)
	local lostLock = false
	local ok, err = pcall(function()
		ds:UpdateAsync(keyFor(player), function(old: any)
			if type(old) == "table" and type(old.lock) == "table" and old.lock.jobId ~= game.JobId then
				lostLock = true
				return nil -- another server owns this player now; do not overwrite
			end
			local record: any = { data = snapshot }
			if not release then
				record.lock = { jobId = game.JobId, t = os.time() }
			end
			return record
		end)
	end)
	s.saving = false
	if lostLock then
		s.lostLock = true
		warn("[UniBrawl] lost session lock for " .. player.Name)
		return false
	end
	if not ok then
		warn("[UniBrawl] save failed for " .. player.Name .. ": " .. tostring(err))
		return false
	end
	if release then
		s.released = true
	end
	return true
end

-- Called from Main for every joining player. Blocks until the profile is ready.
function DataService.handlePlayer(player: Player): Types.Profile?
	local data, ephemeral, err = fetch(player)
	if err == "left" or player.Parent == nil then
		-- player quit while loading: give the lock back
		if not ephemeral and store ~= nil and err ~= "left" then
			sessions[player] = { profile = Profile.reconcile(data), ephemeral = false, saving = false, released = false, lostLock = false }
			DataService.save(player, true)
			sessions[player] = nil
		end
		return nil
	end
	if err ~= nil then
		player:Kick(err)
		return nil
	end
	local profile = Profile.reconcile(data)
	sessions[player] = {
		profile = profile,
		ephemeral = ephemeral,
		saving = false,
		released = false,
		lostLock = false,
	}
	for _, cb in ipairs(loadedCallbacks) do
		local ok, cbErr = pcall(cb, player, profile)
		if not ok then
			warn("[UniBrawl] onLoaded callback failed: " .. tostring(cbErr))
		end
	end
	return profile
end

function DataService.handleLeaving(player: Player)
	local s = sessions[player]
	if s == nil then
		return
	end
	for _, cb in ipairs(removingCallbacks) do
		local ok, cbErr = pcall(cb, player, s.profile)
		if not ok then
			warn("[UniBrawl] onRemoving callback failed: " .. tostring(cbErr))
		end
	end
	DataService.save(player, true)
	sessions[player] = nil
end

function DataService.init()
	-- autosave (also refreshes the lock timestamp)
	task.spawn(function()
		while true do
			task.wait(Config.Data.AutosaveSeconds)
			-- snapshot the player list first: the table can change while we wait between saves
			local players: { Player } = {}
			for player in pairs(sessions) do
				table.insert(players, player)
			end
			for _, player in ipairs(players) do
				local s = sessions[player]
				if s ~= nil and not s.ephemeral and not s.saving and not s.released and player.Parent ~= nil then
					task.spawn(function()
						local ok, saved = pcall(DataService.save, player, false)
						if ok and not saved and s.lostLock and player.Parent ~= nil then
							player:Kick("Your session was opened elsewhere. Please rejoin.")
						elseif not ok then
							warn("[UniBrawl] autosave error: " .. tostring(saved))
						end
					end)
					task.wait(0.4)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		DataService.handleLeaving(player)
	end)

	game:BindToClose(function()
		local pending = 0
		for player, s in pairs(sessions) do
			if not s.ephemeral then
				pending += 1
				task.spawn(function()
					for _, cb in ipairs(removingCallbacks) do
						pcall(cb, player, s.profile)
					end
					DataService.save(player, true)
					pending -= 1
				end)
			end
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
