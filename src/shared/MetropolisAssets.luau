--!strict
-- Uploaded texture ids for the Metropolis world (World 1). Pure data, no Instances, so it is unit
-- tested offline (tests/specs/metropolis.luau).
--
-- Roblox can only show an image after it has been uploaded, so every id starts as "" = "not
-- uploaded": Assets.get returns nil for it and the builder keeps its plain material instead.
-- Step by step instructions: art/metropolis/UPLOAD_TEXTURES.md

local Assets = {}

-- PASTE IDS HERE, between the quotes. The name is the PNG in art/metropolis/textures/ (facade_stone =
-- facade_stone.png). "1234567890", "rbxassetid://1234567890" and a roblox.com asset link all work.
-- Use the IMAGE id, not the Decal id (see UPLOAD_TEXTURES.md).
Assets.Ids = {
	-- building fronts
	facade_stone = "",
	facade_glass = "",
	facade_brick = "",
	-- ground
	asphalt = "",
	sidewalk = "",
	concrete = "",
	grass = "",
	roof = "",
	-- one-off floor art (transparent background except training_pad)
	medallion = "",
	training_pad = "",
	spawn_ring = "",
	-- props
	wood_crate = "",
	container_red = "",
	container_teal = "",
	container_ochre = "",
	awning_red = "",
	awning_teal = "",
	awning_gold = "",
} :: { [string]: string }

-- Studs covered by one repeat of the image (u = across, v = down). Same numbers as the `tile` tuples in
-- make_materials() in art/metropolis/build_metropolis.py. Where the concept reuses an image at several
-- scales this is the scale of the material named after it (M_Sidewalk, M_Concrete); the concept also
-- uses sidewalk at 16 (plaza) and 12 (market cobbles), and concrete at 12 (trim).
Assets.Tiles = {
	facade_stone = { u = 25.6, v = 32 }, -- 8 bays x 8 floors
	facade_glass = { u = 25.6, v = 32 },
	facade_brick = { u = 25.6, v = 32 },
	asphalt = { u = 24, v = 24 },
	sidewalk = { u = 32, v = 32 },
	concrete = { u = 20, v = 20 },
	grass = { u = 16, v = 16 },
	roof = { u = 16, v = 16 },
	medallion = { u = 34, v = 34 },
	training_pad = { u = 64, v = 16 },
	spawn_ring = { u = 10, v = 10 },
	wood_crate = { u = 6, v = 6 },
	container_red = { u = 10, v = 8.5 },
	container_teal = { u = 10, v = 8.5 },
	container_ochre = { u = 10, v = 8.5 },
	awning_red = { u = 8, v = 8 },
	awning_teal = { u = 8, v = 8 },
	awning_gold = { u = 8, v = 8 },
} :: { [string]: { u: number, v: number } }

-- Where an asset id sits in a lower-cased roblox.com link. Deliberately not "any number in the link":
-- /users/123/ or /games/123/ are not assets.
local LINK_PATTERNS = {
	"[?&]id=(%d+)%f[^%w]", -- roblox.com/asset/?id=1, assetdelivery.roblox.com/v1/asset/?id=1
	"/library/(%d+)%f[^%w]",
	"/asset/(%d+)%f[^%w]", -- create.roblox.com/store/asset/1/Name
	"/creations/store/(%d+)%f[^%w]", -- create.roblox.com/dashboard/creations/store/1/configure
}

local function digitsOf(text: string): string?
	local plain: string? = string.match(text, "^%d+$") or string.match(text, "^rbxassetid://(%d+)$")
	if plain ~= nil then
		return plain
	end
	local host: string? = string.match(text, "^https?://([^/?#]+)")
	if host == nil or not (host == "roblox.com" or string.match(host, "%.roblox%.com$") ~= nil) then
		return nil
	end
	for _, pattern in ipairs(LINK_PATTERNS) do
		local found: string? = string.match(text, pattern)
		if found ~= nil then
			return found
		end
	end
	return nil
end

-- "rbxassetid://<digits>" for anything recognisable as an asset id, else nil. 0 counts as "not
-- configured", like the product ids in Config.luau.
function Assets.normalizeId(raw: any): string?
	if type(raw) == "number" and raw % 1 == 0 then
		raw = string.format("%.0f", raw) -- id pasted without the quotes
	end
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = string.match(string.lower(raw), "^%s*(.-)%s*$") or ""
	local digits = digitsOf(trimmed)
	if digits == nil then
		return nil
	end
	local significant = string.match(digits, "^0*(%d*)$") or ""
	if significant == "" then
		return nil
	end
	return "rbxassetid://" .. significant
end

-- The texture to show for `name`, or nil when there is none (unknown name, not uploaded, not an id).
-- u / v are studs per tile (Texture.StudsPerTileU / StudsPerTileV).
function Assets.get(name: string): { id: string, u: number, v: number }?
	local tile = Assets.Tiles[name]
	local id = Assets.normalizeId(Assets.Ids[name])
	if tile == nil or id == nil then
		return nil
	end
	return { id = id, u = tile.u, v = tile.v }
end

return Assets
