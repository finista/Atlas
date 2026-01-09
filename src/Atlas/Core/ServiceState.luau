local ServiceState = {}
ServiceState.__index = ServiceState

export type StateType = typeof(setmetatable({} :: {
}, {} :: typeof(ServiceState)))

function ServiceState.New()
    local self = setmetatable({}, ServiceState) :: StateType

    return self
end

return ServiceState