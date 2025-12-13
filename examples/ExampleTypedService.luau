--[[
Atlas Typed Service Template

This is a template for a service module. It is used to create services that can be started, stopped and compiled.
It also allows for services to have dependencies on other services.

Execution order:
1. Compile(context) - create service instance (context describes the current Atlas run)
2. Start(self) - initialize runtime state
3. Stop(self) - graceful shutdown
4. OnFail() - invoked on any lifecycle failure
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AtlasTypes = require(ReplicatedStorage:WaitForChild("Atlas"):WaitForChild("Types"))

-- Service variables
local service = {}
service.__index = service

type ServiceCompileContext = AtlasTypes.ServiceCompileContext

export type ServiceType = typeof(setmetatable({} :: {
    -- Class property types
}, {} :: typeof(service)))

service.Depends = {} -- Service dependencies (can be empty, but needs to be a table)

--[=[
    Service compilation function, must return a new instance of the service (per OOP rules)
    @param context ServiceCompileContext -- Contains atlas, serviceName, side, env, startTime, logger, network, helpers
    @return ServiceType
]=]
function service.Compile(context: ServiceCompileContext): ServiceType
	local self = setmetatable({}, service) :: ServiceType
	warn("Service compilation not implemented")

    -- Example: context.logger:info("Compiling %s on %s", context.serviceName, context.side)

	return self
end

--[=[
    Service startup method, called after compilation
    @return ()
]=]
function service.Start(self: ServiceType)
	warn("Service startup not implemented")
end

--[=[
    Service shutdown method, called after service is compiled and started
    @return ()
]=]
function service.Stop(self: ServiceType)
	warn("Service shutdown not implemented")
end

--[=[
    Service fail method, called after service fails to compile, start or shutdown
    @return ()
]=]
function service.OnFail()
	warn("Service fail not implemented")
end

return service
