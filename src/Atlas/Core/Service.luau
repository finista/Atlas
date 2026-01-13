--!strict

local types = require(script.Parent.Parent.Types.Service)
local ServiceState = require(script.Parent.Parent.Config.ServiceState)

local Service = {}

export type ServiceType = types.Service

--[=[
	Wraps a service module with runtime state.
	@param funcs types.ServiceModule -- Service implementation.
	@return types.Service
]=]
function Service.New(funcs: types.ServiceModule): types.Service
	return {
		funcs = funcs,
		state = ServiceState.Registered,
		warnedSlow = false,
		startTime = nil,
	}
end

return Service
