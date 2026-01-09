local defaults = require(script.Parent.Parent.Config.Defaults)
local utils = {}

--[=[
    Serializes any given value into a readable code
    @param value any -- Value to serialize
    @param depth number? -- Recursion tracker (Do not touch)
    @param visited { [any]: boolean }? -- Visited tracker (Do not touch)
    @return string -- String interpretation of the given value
]=]
function utils.serializeImpl(
	value: any,
	depth: number?,
	visited: { [any]: boolean }?
): string
	if visited == nil then
		visited = {}
        depth = 0
	end
	assert(visited, "")
    assert(depth, "")

	local t = typeof(value)

	if t == "nil" then
		return "nil"

	elseif t == "string" then
		return string.format("%q", value)

	elseif t == "number" or t == "boolean" then
		return tostring(value)

	elseif t == "function" then
		local name = debug.info(value, "n")
		return name and #name > 0
			and ("function %s"):format(name)
			or "function <anonymous>"

	elseif t == "Instance" then
		return ("Instance %s"):format(value:GetFullName())

	elseif t == "userdata" then
		return "userdata"

	elseif t == "thread" then
		return "thread"

	elseif t == "table" then
		-- Cycle detection
		if visited[value] then
			return "<circular>"
		end
		visited[value] = true

		if depth >= defaults.SERIALIZER_MAX_DEPTH then
			return "{ ... }"
		end

		local parts = {}
		local charCount = 2 -- "{ }"

		for k, v in pairs(value) do
			local key = utils.serializeImpl(k, depth + 1, visited)
			local val = utils.serializeImpl(v, depth + 1, visited)
			local entry = ("%s = %s"):format(key, val)

			-- account for ", "
			local extra = (#parts > 0) and 2 or 0
			local nextCount = charCount + #entry + extra

			if nextCount > defaults.SERIALIZER_MAX_CHARS then
				table.insert(parts, "...")
				break
			end

			charCount = nextCount
			table.insert(parts, entry)
		end

		return "{ " .. table.concat(parts, ", ") .. " }"

	else
		return ("<%s>"):format(t)
	end
end

return utils