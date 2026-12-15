--!strict
-- Client-side mirror of the data the server sends us (partial updates are merged in).

local State = {}

State.data = {} :: { [string]: any }

local listeners: { (delta: { [string]: any }) -> () } = {}

function State.onChange(fn: (delta: { [string]: any }) -> ())
	table.insert(listeners, fn)
end

function State.merge(delta: { [string]: any })
	for k, v in pairs(delta) do
		State.data[k] = v
	end
	for _, fn in ipairs(listeners) do
		task.spawn(fn, delta)
	end
end

function State.get(key: string): any
	return State.data[key]
end

function State.num(key: string): number
	local v = State.data[key]
	if type(v) == "number" then
		return v
	end
	return 0
end

return State
