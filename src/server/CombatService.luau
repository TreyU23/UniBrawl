--!strict
-- Server-authoritative combat for the battleground worlds.
--
-- The client only says "I pressed slot X aiming at point P". The server decides everything
-- else: cooldowns, whether combat is allowed (never in the lobby safe zone), hit detection,
-- damage, kill/assist credit (from a server-side damage log) and all rewards.
--
-- Archetypes (strike / projectile / dash / burst / blast / beam / buff) are driven by the
-- data in shared/Abilities.luau. Kill credit = last attacker inside the assist window;
-- assists = other attackers who dealt at least Config.Combat.AssistMinDamage in that window.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared:WaitForChild("Abilities"))
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Net = require(Shared:WaitForChild("Net"))
local Roster = require(Shared:WaitForChild("Roster"))
local Stats = require(Shared:WaitForChild("Stats"))
local Types = require(Shared:WaitForChild("Types"))
local Util = require(Shared:WaitForChild("Util"))
local Worlds = require(Shared:WaitForChild("Worlds"))

local BountyService = require(script.Parent:WaitForChild("BountyService"))
local CharacterService = require(script.Parent:WaitForChild("CharacterService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local EventService = require(script.Parent:WaitForChild("EventService"))
local Guard = require(script.Parent:WaitForChild("Guard"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local Remotes = require(script.Parent:WaitForChild("Remotes"))
local Validate = require(script.Parent:WaitForChild("Validate"))
local WorldService = require(script.Parent:WaitForChild("WorldService"))

local CombatService = {}

type Target = {
	kind: string, -- "player" | "dummy"
	humanoid: Humanoid,
	root: BasePart,
	player: Player?,
	model: Model,
}

type Ctx = {
	player: Player,
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	inst: Types.CharInstance,
	def: Roster.CharDef,
	spec: Abilities.Spec,
	slot: string,
	origin: Vector3,
	dir: Vector3,
	aim: Vector3,
	color: Color3,
	damageMult: number,
	passive: string?,
}

local rng = Util.newRng()
local fxFolder: Folder? = nil

-- ---------------------------------------------------------------------------
-- Tiny scheduler: one Heartbeat connection drives every timed effect.
-- A job returns true when it is finished.
-- ---------------------------------------------------------------------------
local jobs: { (number) -> boolean } = {}

local function schedule(job: (number) -> boolean)
	table.insert(jobs, job)
end

local function runJobs(dt: number)
	for i = #jobs, 1, -1 do
		local ok, done = pcall(jobs[i], dt)
		if not ok then
			warn("[UniBrawl] combat job error: " .. tostring(done))
			table.remove(jobs, i)
		elseif done == true then
			table.remove(jobs, i)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
local function colorOf(hex: number): Color3
	return Color3.fromRGB(Util.rgb(hex))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function getFxFolder(): Folder
	if fxFolder == nil or fxFolder.Parent == nil then
		local f = Instance.new("Folder")
		f.Name = "UniBrawlFx"
		f.Parent = workspace
		fxFolder = f
	end
	return fxFolder :: Folder
end

local function flash(position: Vector3, diameter: number, color: Color3, life: number, flatDisc: boolean?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.35
	if flatDisc then
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(0.4, diameter * 0.3, diameter * 0.3)
		p.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
		p.Parent = getFxFolder()
		TweenService:Create(p, TweenInfo.new(life), { Size = Vector3.new(0.4, diameter, diameter), Transparency = 1 }):Play()
	else
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * diameter * 0.3
		p.Position = position
		p.Parent = getFxFolder()
		TweenService:Create(p, TweenInfo.new(life), { Size = Vector3.one * diameter, Transparency = 1 }):Play()
	end
	Debris:AddItem(p, life + 0.2)
end

local function setUlt(player: Player, value: number)
	local s = PlayerState.session(player)
	s.ult = math.clamp(value, 0, Config.Combat.UltMax)
	local shown = math.floor(s.ult)
	if player:GetAttribute("Ult") ~= shown then
		player:SetAttribute("Ult", shown)
	end
end

local function addUlt(player: Player, amount: number)
	if CharacterService.isAwakened(player) then
		return -- the meter does not charge while the awakened form is active
	end
	local mult = Stats.ultGainMultiplier(CharacterService.passive(player))
	local s = PlayerState.session(player)
	setUlt(player, s.ult + amount * mult)
end

-- Players and training dummies that can be hit by `attacker`.
local function collectTargets(attacker: Player): { Target }
	local out: { Target } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= attacker and DataService.get(p) ~= nil then
			local character = p.Character
			if character ~= nil then
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				local root = character:FindFirstChild("HumanoidRootPart")
				if humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 and not WorldService.isSafe(root.Position) then
					table.insert(out, { kind = "player", humanoid = humanoid, root = root, player = p, model = character })
				end
			end
		end
	end
	for _, model in ipairs(CollectionService:GetTagged("Dummy")) do
		if model:IsA("Model") then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")
			if humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
				table.insert(out, { kind = "dummy", humanoid = humanoid, root = root, player = nil, model = model })
			end
		end
	end
	return out
end

local function wallParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, model in ipairs(CollectionService:GetTagged("Dummy")) do
		table.insert(ignore, model)
	end
	table.insert(ignore, getFxFolder())
	params.FilterDescendantsInstances = ignore
	return params
end

-- ---------------------------------------------------------------------------
-- Damage and rewards
-- ---------------------------------------------------------------------------
local function applyHit(ctx: Ctx, target: Target, raw: number)
	local humanoid = target.humanoid
	if humanoid.Health <= 0 or raw <= 0 then
		return
	end
	if target.model:FindFirstChildOfClass("ForceField") then
		return -- spawn protection
	end
	if WorldService.isSafe(target.root.Position) then
		return
	end

	local now = os.clock()
	local hpFraction = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
	local myFraction = if ctx.humanoid.MaxHealth > 0 then ctx.humanoid.Health / ctx.humanoid.MaxHealth else 1
	local damage = raw * ctx.damageMult
	damage *= Stats.outgoingMultiplier(ctx.passive, { victimHealthFraction = hpFraction, attackerHealthFraction = myFraction }, rng)

	local attackerState = PlayerState.session(ctx.player)
	attackerState.lastCombatAt = now

	local victim = target.player
	if victim ~= nil then
		local vs = PlayerState.session(victim)
		damage *= Stats.incomingMultiplier(CharacterService.passive(victim))
		if vs.shield > 0 and now < vs.shieldUntil then
			local absorbed = math.min(vs.shield, damage)
			vs.shield -= absorbed
			damage -= absorbed
		end
		vs.lastDamagedAt = now
		vs.lastCombatAt = now
		if damage > 0 then
			local entry = vs.damageLog[ctx.player.UserId]
			if entry == nil then
				entry = { total = 0, t = now }
				vs.damageLog[ctx.player.UserId] = entry
			end
			entry.total += damage
			entry.t = now
		end
	end
	if damage <= 0 then
		return
	end

	humanoid:TakeDamage(damage)
	PlayerState.push(ctx.player, Net.Push.Fx, { kind = "hit", pos = target.root.Position, amount = math.floor(damage + 0.5) })

	-- rewards for the attacker. Dummies give nothing (no farming) except ult in Studio so a
	-- solo developer can test the awakened form.
	local rewardable = target.kind == "player"
	if rewardable or RunService:IsStudio() then
		addUlt(ctx.player, damage * Config.Combat.UltPerDamage)
	end
	if rewardable then
		QuestService.record(ctx.player, "damage", damage)
		local heal = Stats.lifesteal(ctx.passive, damage)
		if heal > 0 and ctx.humanoid.Health > 0 then
			ctx.humanoid.Health = math.min(ctx.humanoid.MaxHealth, ctx.humanoid.Health + heal)
		end
		if ctx.passive == "momentum" then
			attackerState.momentumUntil = now + Stats.MomentumSeconds
			CharacterService.refreshSpeed(ctx.player)
		end
	end
end

local function rankName(sp: number): string
	return Worlds.rankName(Worlds.rankIndex(sp))
end

local function rewardKill(killer: Player, victim: Player, worldIndex: number?)
	local profile = DataService.get(killer)
	if profile == nil then
		return
	end
	local ks = PlayerState.session(killer)
	local now = os.clock()
	local last = ks.rewardedVictims[victim.UserId]
	if last ~= nil and now - last < Config.Combat.SameVictimRewardCooldown then
		PlayerState.notify(killer, "No reward: you recently defeated " .. victim.DisplayName .. ".", "info")
		return
	end
	ks.rewardedVictims[victim.UserId] = now

	local t = os.time()
	local coins = Economy.killCoins(t)
	local oldRank = Worlds.rankIndex(profile.sp)
	PlayerState.addCoins(killer, coins)
	profile.kills += 1
	profile.sp += Config.Progress.SkillPointsPerKill
	CharacterService.addXp(killer, Config.Progress.XpPerKill)
	addUlt(killer, Config.Combat.UltPerKill)

	QuestService.record(killer, "kill", 1, { worldIndex = worldIndex })
	if worldIndex ~= nil then
		QuestService.record(killer, "worldKill", 1, { worldIndex = worldIndex })
	end
	EventService.onKill(killer)

	local text = "Defeated " .. victim.DisplayName .. "  +" .. coins .. " coins"
	if Economy.isWeekend(t) then
		text ..= " (weekend 5x!)"
	end
	PlayerState.notify(killer, text, "success")

	-- world drops: higher worlds give better packs every N kills made inside that world
	if worldIndex ~= nil then
		local world = Worlds.List[worldIndex]
		if world ~= nil then
			local n = (profile.worldKills[world.id] or 0) + 1
			profile.worldKills[world.id] = n
			if n % world.dropEvery == 0 then
				PlayerState.addPack(killer, world.dropPack, 1, false)
				PlayerState.notify(killer, Worlds.displayName(world) .. " reward: 1 " .. world.dropPack .. " pack!", "success")
			end
		end
	end

	local newRank = Worlds.rankIndex(profile.sp)
	if newRank > oldRank then
		PlayerState.notify(killer, "Rank up! You are now " .. rankName(profile.sp) .. ".", "success")
	end
	BountyService.claim(killer, victim)
	PlayerState.mark(killer, "progress")
	PlayerState.refreshLeaderstats(killer)
end

local function rewardAssist(assister: Player)
	local profile = DataService.get(assister)
	if profile == nil then
		return
	end
	local coins = Economy.assistCoins(os.time())
	PlayerState.addCoins(assister, coins)
	profile.assists += 1
	profile.sp += Config.Progress.SkillPointsPerAssist
	CharacterService.addXp(assister, Config.Progress.XpPerAssist)
	addUlt(assister, Config.Combat.UltPerAssist)
	QuestService.record(assister, "assist", 1)
	PlayerState.notify(assister, "Assist  +" .. coins .. " coins", "success")
	PlayerState.mark(assister, "progress")
end

local function onDeath(victim: Player)
	local profile = DataService.get(victim)
	local vs = PlayerState.session(victim)
	local now = os.clock()
	local log = vs.damageLog
	vs.damageLog = {}
	setUlt(victim, 0)
	victim:SetAttribute("Awakened", false)
	vs.awakenedUntil = 0

	local worldIndex: number? = nil
	local character = victim.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		worldIndex = WorldService.worldIndexAt(root.Position)
	end
	if profile ~= nil then
		profile.deaths += 1
		PlayerState.mark(victim, "progress")
	end

	-- killer = most recent attacker still inside the assist window
	local killerId: number? = nil
	local newest = -math.huge
	for attackerId, entry in pairs(log) do
		if now - entry.t <= Config.Combat.AssistWindowSeconds and entry.t > newest then
			newest = entry.t
			killerId = attackerId
		end
	end
	if killerId ~= nil then
		local killer = Players:GetPlayerByUserId(killerId)
		if killer ~= nil and killer ~= victim and DataService.get(killer) ~= nil then
			rewardKill(killer, victim, worldIndex)
		end
		for attackerId, entry in pairs(log) do
			if attackerId ~= killerId and now - entry.t <= Config.Combat.AssistWindowSeconds and entry.total >= Config.Combat.AssistMinDamage then
				local assister = Players:GetPlayerByUserId(attackerId)
				if assister ~= nil and assister ~= victim then
					rewardAssist(assister)
				end
			end
		end
	end

	-- CharacterAutoLoads is off (so data loads before spawning): respawn manually
	task.delay(Config.Combat.RespawnSeconds, function()
		if victim.Parent ~= nil and DataService.get(victim) ~= nil then
			CharacterService.spawn(victim)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Archetypes
-- ---------------------------------------------------------------------------
local function strike(ctx: Ctx)
	local spec = ctx.spec
	local range = spec.range or 8
	local cosHalf = math.cos(math.rad((spec.angle or 90) / 2))
	flash(ctx.origin + ctx.dir * (range * 0.5), range, ctx.color, 0.2, false)
	for _, t in ipairs(collectTargets(ctx.player)) do
		local delta = t.root.Position - ctx.origin
		local f = flat(delta)
		local dist = f.Magnitude
		if dist <= range + 2 and math.abs(delta.Y) < 8 then
			if dist < 0.5 or f.Unit:Dot(ctx.dir) >= cosHalf then
				applyHit(ctx, t, spec.damage)
			end
		end
	end
end

local function burst(ctx: Ctx)
	local spec = ctx.spec
	local radius = spec.radius or 12
	flash(ctx.origin, radius * 2, ctx.color, 0.35, false)
	for _, t in ipairs(collectTargets(ctx.player)) do
		local delta = t.root.Position - ctx.origin
		if flat(delta).Magnitude <= radius and math.abs(delta.Y) < 12 then
			applyHit(ctx, t, spec.damage)
		end
	end
end

local function blast(ctx: Ctx)
	local spec = ctx.spec
	local range = spec.range or 50
	local radius = spec.radius or 12
	local delay = spec.delay or 0.6
	local toAim = flat(ctx.aim - ctx.origin)
	local dist = math.min(toAim.Magnitude, range)
	local point = ctx.origin + (if toAim.Magnitude > 0.5 then toAim.Unit else ctx.dir) * dist

	-- find the ground below the target point
	local params = wallParams()
	local ground = workspace:Raycast(point + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), params)
	if ground ~= nil then
		point = Vector3.new(point.X, ground.Position.Y + 0.3, point.Z)
	end
	flash(point, radius * 2, ctx.color, delay, true) -- telegraph so players can dodge

	task.delay(delay, function()
		if ctx.player.Parent == nil then
			return
		end
		flash(point + Vector3.new(0, 3, 0), radius * 2, ctx.color, 0.45, false)
		for _, t in ipairs(collectTargets(ctx.player)) do
			local delta = t.root.Position - point
			if flat(delta).Magnitude <= radius and math.abs(delta.Y) < 20 then
				applyHit(ctx, t, spec.damage)
			end
		end
	end)
end

local function projectile(ctx: Ctx)
	local spec = ctx.spec
	local speed = spec.speed or 100
	local range = spec.range or 60
	local radius = spec.radius or 2.5
	local pos = ctx.origin + ctx.dir * 3
	local targets = collectTargets(ctx.player)
	local params = wallParams()

	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * math.max(1.2, radius * 1.2)
	part.Material = Enum.Material.Neon
	part.Color = ctx.color
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Position = pos
	part.Parent = getFxFolder()

	local travelled = 0
	schedule(function(dt)
		local step = speed * dt
		local newPos = pos + ctx.dir * step
		-- sweep against targets (closest point on the segment)
		local seg = newPos - pos
		local segLen2 = seg:Dot(seg)
		for _, t in ipairs(targets) do
			if t.humanoid.Health > 0 and t.root.Parent ~= nil then
				local toTarget = t.root.Position - pos
				local alpha = if segLen2 > 0 then math.clamp(toTarget:Dot(seg) / segLen2, 0, 1) else 0
				local closest = pos + seg * alpha
				if (t.root.Position - closest).Magnitude <= radius + 2.2 then
					flash(closest, radius * 3, ctx.color, 0.3, false)
					applyHit(ctx, t, spec.damage)
					part:Destroy()
					return true
				end
			end
		end
		local wall = workspace:Raycast(pos, seg, params)
		if wall ~= nil then
			flash(wall.Position, radius * 2, ctx.color, 0.25, false)
			part:Destroy()
			return true
		end
		pos = newPos
		travelled += step
		part.Position = pos
		if travelled >= range then
			part:Destroy()
			return true
		end
		return false
	end)
end

local function dash(ctx: Ctx)
	local spec = ctx.spec
	local range = spec.range or 30
	local speed = spec.speed or 100
	local radius = spec.radius or 5
	local direction = if spec.reverse == true then -ctx.dir else ctx.dir

	local dist = range
	if spec.reverse ~= true then
		local aimDist = flat(ctx.aim - ctx.origin).Magnitude
		if aimDist > 0.5 then
			dist = math.clamp(aimDist, math.min(10, range), range)
		end
	end
	local wall = workspace:Raycast(ctx.origin, direction * dist, wallParams())
	if wall ~= nil then
		dist = math.max(0, wall.Distance - 3)
	end
	local duration = if dist > 1 then dist / speed else 0.15
	if dist > 1 then
		PlayerState.push(ctx.player, Net.Push.Dash, { dir = direction, speed = speed, duration = duration })
	end
	flash(ctx.origin, radius * 2, ctx.color, 0.3, false)

	local targets = collectTargets(ctx.player)
	local hitSet: { [Humanoid]: boolean } = {}
	local elapsed = 0
	schedule(function(dt)
		elapsed += dt
		if ctx.root.Parent == nil or ctx.humanoid.Health <= 0 then
			return true
		end
		local here = ctx.root.Position
		for _, t in ipairs(targets) do
			if not hitSet[t.humanoid] and t.humanoid.Health > 0 and t.root.Parent ~= nil then
				local delta = t.root.Position - here
				if flat(delta).Magnitude <= radius + 2 and math.abs(delta.Y) < 8 then
					hitSet[t.humanoid] = true
					flash(t.root.Position, radius * 2, ctx.color, 0.25, false)
					applyHit(ctx, t, spec.damage)
				end
			end
		end
		return elapsed >= duration + 0.1
	end)
end

local function beam(ctx: Ctx)
	local spec = ctx.spec
	local range = spec.range or 50
	local width = spec.width or 4
	local duration = spec.duration or 1
	local tick = spec.tick or 0.2
	local beamDir = ctx.dir
	local targets = collectTargets(ctx.player)

	local part = Instance.new("Part")
	part.Material = Enum.Material.Neon
	part.Color = ctx.color
	part.Transparency = 0.35
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = Vector3.new(math.max(0.8, width * 0.5), math.max(0.8, width * 0.5), range)
	part.Parent = getFxFolder()

	local elapsed, acc = 0, 0
	schedule(function(dt)
		elapsed += dt
		acc += dt
		if ctx.root.Parent == nil or ctx.humanoid.Health <= 0 then
			part:Destroy()
			return true
		end
		local o = ctx.root.Position
		local mid = o + beamDir * (range / 2)
		part.CFrame = CFrame.lookAt(mid, mid + beamDir)
		while acc >= tick do
			acc -= tick
			for _, t in ipairs(targets) do
				if t.humanoid.Health > 0 and t.root.Parent ~= nil then
					local v = t.root.Position - o
					local along = v:Dot(beamDir)
					if along >= 0 and along <= range then
						local perp = (v - beamDir * along).Magnitude
						if perp <= width / 2 + 1.5 then
							applyHit(ctx, t, spec.damage)
						end
					end
				end
			end
		end
		if elapsed >= duration then
			part:Destroy()
			return true
		end
		return false
	end)
end

local function buff(ctx: Ctx)
	local b = ctx.spec.buff
	if b == nil then
		return
	end
	local s = PlayerState.session(ctx.player)
	local now = os.clock()
	if b.kind == "power" then
		s.powerBuff = { mult = 1 + b.amount, untilT = now + b.seconds }
	elseif b.kind == "haste" then
		s.hasteBuff = { mult = 1 + b.amount, untilT = now + b.seconds }
		CharacterService.refreshSpeed(ctx.player)
	elseif b.kind == "shield" then
		s.shield = b.amount
		s.shieldUntil = now + b.seconds
	end
	flash(ctx.origin, 14, ctx.color, 0.5, false)
end

local archetypes: { [string]: (Ctx) -> () } = {
	strike = strike,
	burst = burst,
	blast = blast,
	projectile = projectile,
	dash = dash,
	beam = beam,
	buff = buff,
}

-- ---------------------------------------------------------------------------
-- Entry points
-- ---------------------------------------------------------------------------
local function activateAwakening(player: Player, humanoid: Humanoid, inst: Types.CharInstance, root: BasePart)
	local s = PlayerState.session(player)
	if CharacterService.isAwakened(player) then
		return
	end
	if s.ult < Config.Combat.UltMax then
		return
	end
	local params = Stats.awakenParams(inst.awakened)
	s.awakenedFinal = inst.awakened
	s.awakenedUntil = os.clock() + params.seconds
	setUlt(player, 0)
	player:SetAttribute("Awakened", true)
	player:SetAttribute("AwakenEnd", workspace:GetServerTimeNow() + params.seconds)
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * 0.3)
	CharacterService.apply(player, false)
	flash(root.Position, 30, Color3.new(1, 1, 1), 0.7, false)
	QuestService.record(player, "ultimate", 1)
	PlayerState.notify(player, params.name .. " form activated for " .. params.seconds .. "s!", "success")
	PlayerState.push(player, Net.Push.Fx, { kind = "shake", amount = 1 })
end

function CombatService.useAbility(player: Player, slot: any, aimRaw: any)
	if not Guard.allow(player, "ability", Config.Combat.AbilityRatePerSecond, Config.Combat.AbilityRatePerSecond * 1.5) then
		return
	end
	if not Abilities.isSlot(slot) then
		return
	end
	local slotName = slot :: string
	local aim = Validate.vector3(aimRaw)
	if aim == nil then
		return
	end
	local profile = DataService.get(player)
	local character = player.Character
	if profile == nil or character == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootInst = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or rootInst == nil or not rootInst:IsA("BasePart") then
		return
	end
	local root = rootInst
	local inst, def = CharacterService.getEquipped(player)
	if inst == nil or def == nil then
		if Guard.allow(player, "equipnotice", 0.5, 1) then
			PlayerState.notify(player, "Equip a character in your inventory first.", "info")
		end
		return
	end
	if WorldService.isSafe(root.Position) then
		if Guard.allow(player, "safenotice", 0.5, 1) then
			PlayerState.notify(player, "Combat is disabled in the lobby. Enter a world to fight.", "info")
		end
		return
	end

	local s = PlayerState.session(player)
	local now = os.clock()

	if slotName == "G" then
		activateAwakening(player, humanoid, inst, root)
		return
	end

	if (s.cooldowns[slotName] or 0) > now then
		return
	end
	local spec = Abilities.spec(def, slotName)
	if spec == nil then
		return
	end

	-- cooldown (awakened form shortens it)
	local cdMult = 1
	local awakened = CharacterService.isAwakened(player)
	if awakened then
		cdMult = Stats.awakenParams(s.awakenedFinal).cooldown
	end
	local cooldown = Abilities.baseCooldown(slotName) * cdMult
	s.cooldowns[slotName] = now + cooldown
	player:SetAttribute("CD_" .. slotName, workspace:GetServerTimeNow() + cooldown)

	-- geometry
	local origin = root.Position
	if (aim - origin).Magnitude > Config.Combat.MaxAimDistance then
		aim = origin + (aim - origin).Unit * Config.Combat.MaxAimDistance
	end
	local toAim = flat(aim - origin)
	local dir: Vector3
	if toAim.Magnitude > 0.5 then
		dir = toAim.Unit
	else
		local look = flat(root.CFrame.LookVector)
		dir = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	end

	-- damage multiplier fixed at cast time
	local mult = Stats.damageMultiplier(def.rarity, inst.level)
	if awakened then
		mult *= Stats.awakenParams(s.awakenedFinal).damage
	end
	local power = s.powerBuff
	if power ~= nil and now < power.untilT then
		mult *= power.mult
	end

	local element = Roster.Elements[def.element] or 0xFFFFFF
	local skin = Roster.skinInfo(inst.skin)
	local ctx: Ctx = {
		player = player,
		character = character,
		root = root,
		humanoid = humanoid,
		inst = inst,
		def = def,
		spec = spec,
		slot = slotName,
		origin = origin,
		dir = dir,
		aim = aim,
		color = colorOf(if skin then skin.tint else element),
		damageMult = mult,
		passive = Abilities.passiveFor(def),
	}
	local run = archetypes[spec.archetype]
	if run ~= nil then
		run(ctx)
	end
	QuestService.record(player, "ability", 1)
end

local function hookCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid == nil or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Connect(function()
		onDeath(player)
	end)
end

function CombatService.init()
	Players.RespawnTime = Config.Combat.RespawnSeconds
	Remotes.UseAbility.OnServerEvent:Connect(function(player: Player, slot: any, aim: any)
		CombatService.useAbility(player, slot, aim)
	end)

	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(hookCharacter, player, character)
		end)
		if player.Character then
			task.spawn(hookCharacter, player, player.Character)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		hook(p)
	end
	Players.PlayerAdded:Connect(hook)

	RunService.Heartbeat:Connect(runJobs)

	-- entering a world requires the rank and, during a restricted event, an allowed character
	WorldService.setEntryCheck(function(player, world)
		local profile = DataService.get(player)
		if profile == nil then
			return false, "Data not loaded."
		end
		if not Worlds.canEnter(profile.sp, world) then
			return false, "You need rank " .. Worlds.rankName(world.rank) .. " to enter " .. Worlds.displayName(world) .. "."
		end
		local s = PlayerState.session(player)
		if s.tradeId ~= nil then
			return false, "Finish your trade first."
		end
		local inst = CharacterService.getEquipped(player)
		if inst == nil then
			return false, "Equip a character before entering a world."
		end
		return EventService.canEnterWorlds(player)
	end)
end

return CombatService
