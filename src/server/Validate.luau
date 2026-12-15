--!strict
-- Argument validation for data that arrives from clients. Anything from a remote is
-- untrusted: wrong types, NaN, huge strings and giant tables must all be rejected.

local Validate = {}

function Validate.string(v: any, maxLen: number): string?
	if type(v) ~= "string" or #v == 0 or #v > maxLen then
		return nil
	end
	return v
end

function Validate.int(v: any, lo: number, hi: number): number?
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return nil
	end
	if v ~= math.floor(v) or v < lo or v > hi then
		return nil
	end
	return v
end

function Validate.bool(v: any): boolean?
	if type(v) == "boolean" then
		return v
	end
	return nil
end

function Validate.stringList(v: any, maxItems: number, maxLen: number): { string }?
	if type(v) ~= "table" then
		return nil
	end
	local out: { string } = {}
	local count = 0
	for k, item in pairs(v) do
		count += 1
		if count > maxItems or type(k) ~= "number" or type(item) ~= "string" or #item == 0 or #item > maxLen then
			return nil
		end
		out[#out + 1] = item
	end
	if count ~= #out then
		return nil
	end
	return out
end

function Validate.vector3(v: any): Vector3?
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local p = v :: Vector3
	local limit = 1e6
	if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z then
		return nil
	end
	if math.abs(p.X) > limit or math.abs(p.Y) > limit or math.abs(p.Z) > limit then
		return nil
	end
	return p
end

return Validate
