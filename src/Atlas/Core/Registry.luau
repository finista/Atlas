local Registry = {}
Registry.__index = Registry

export type RegistryType = typeof(setmetatable({} :: {
}, {} :: typeof(Registry)))

function Registry.New()
    local self = setmetatable({}, Registry) :: RegistryType

    return self
end

return Registry