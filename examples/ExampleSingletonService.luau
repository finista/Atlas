--[[
Atlas Typed Singleton Service Template
This module defines a self managed singleton service.

A singleton service:
- Has exactly one runtime instance per execution context
- Is instantiated by the service loader via Compile(context)
- Returns the same instance wherever service.Get() is called
- Must NOT be manually instantiated by consumers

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

local instance = nil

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

    -- Example: context.logger:info("Compiling %s", context.serviceName)

    instance = self
	return self
end

--[=[
    Returns the service singleton if said service is loaded
    @return ServiceType?
]=]
function service.Get(): ServiceType?
    return instance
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
