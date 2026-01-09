local Service = {}
Service.__index = Service

export type ServiceType = typeof(setmetatable({} :: {
}, {} :: typeof(Service)))

function Service.New()
    local self = setmetatable({}, Service) :: ServiceType

    return self
end

return Service