local ServiceValidator = {}
ServiceValidator.__index = ServiceValidator

export type ServiceValidatorType = typeof(setmetatable({} :: {
}, {} :: typeof(ServiceValidator)))

function ServiceValidator.New()
    local self = setmetatable({}, ServiceValidator) :: ServiceValidatorType

    return self
end

return ServiceValidator