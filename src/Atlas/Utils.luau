local utils = {}

--[=[
Counts the amount of keys in a dict
@param tbl {[any]: any} -- Table (Dict)
@return number -- Amount of keys
]=]
function utils.countKeys(tbl: {[any]: any}): number
    local n = 0
    for _ in pairs(tbl) do
        n += 1
    end
    return n
end

return utils