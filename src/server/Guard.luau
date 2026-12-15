--!strict
-- Token-bucket rate limiter. Every remote call goes through here so a client cannot
-- flood the server.

local Players = game:GetService("Players")

local Guard = {}

type Bucket = { tokens: number, t: number }

local buckets: { [Player]: { [string]: Bucket } } = {}

-- Returns true if the call is allowed. `rate` tokens per second, up to `burst` stored.
function Guard.allow(player: Player, key: string, rate: number, burst: number): boolean
	local forPlayer = buckets[player]
	if forPlayer == nil then
		forPlayer = {}
		buckets[player] = forPlayer
	end
	local now = os.clock()
	local b = forPlayer[key]
	if b == nil then
		b = { tokens = burst, t = now }
		forPlayer[key] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.t) * rate)
	b.t = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

Players.PlayerRemoving:Connect(function(player)
	buckets[player] = nil
end)

return Guard
