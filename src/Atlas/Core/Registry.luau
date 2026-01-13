local types = require(script.Parent.Parent.Types.Service)
local tables = require(script.Parent.Parent.Utils.Tables)
local Service = require(script.Parent.Service)

local Registry = {}
Registry.__index = Registry

export type RegistryType = typeof(setmetatable(
	{} :: {
		_services: { [string]: types.Service },
		_utils: { countKeys: (tbl: { [any]: any }) -> number },
	},
	{} :: typeof(Registry)
))

--[=[
	Creates a new service registry.
	@param deps table -- Optional utilities override.
	@return RegistryType
]=]
function Registry.New(deps: { utils: { countKeys: (tbl: { [any]: any }) -> number }? }): RegistryType
	local self = setmetatable({}, Registry) :: RegistryType

	self._services = {}
	self._utils = deps.utils or tables

	return self
end

--[=[
	Registers a service module by name.
	@param serviceName string -- Service identifier.
	@param service types.ServiceModule -- Service module table.
	@return boolean -- True when registration succeeds.
]=]
function Registry:register(serviceName: string, service: types.ServiceModule): boolean
	if self._services[serviceName] then
		return false
	end

	self._services[serviceName] = Service.New(service)
	return true
end

--[=[
	Gets a registered service by name.
	@param serviceName string -- Service identifier.
	@return types.Service? -- Service entry or nil.
]=]
function Registry:get(serviceName: string): types.Service?
	return self._services[serviceName]
end

--[=[
	Checks whether a service is registered.
	@param serviceName string -- Service identifier.
	@return boolean
]=]
function Registry:has(serviceName: string): boolean
	return self._services[serviceName] ~= nil
end

--[=[
	Lists all registered services.
	@return { [string]: types.Service }
]=]
function Registry:list(): { [string]: types.Service }
	return self._services
end

--[=[
	Counts registered services.
	@return number
]=]
function Registry:count(): number
	return self._utils.countKeys(self._services)
end

--[=[
	Updates the stored state for a service if it exists.
	@param serviceName string -- Service identifier.
	@param state types.ServiceState -- New state.
]=]
function Registry:setState(serviceName: string, state: types.ServiceState)
	local service = self._services[serviceName]
	if service then
		service.state = state
	end
end

--[=[
	Updates the funcs table for a service if it exists.
	@param serviceName string -- Service identifier.
	@param funcs types.ServiceModule -- New service implementation.
]=]
function Registry:updateFuncs(serviceName: string, funcs: types.ServiceModule)
	local service = self._services[serviceName]
	if service then
		service.funcs = funcs
	end
end

return Registry
