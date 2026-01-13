--!strict
local types = require(script.Parent.Parent.Types.Service)
local genericTypes = require(script.Parent.Parent.Types.Generic)

local Logger = require(script.Parent.Parent.Lib.Logger)
local Registry = require(script.Parent.Registry) 

local CompilationContext = {}
CompilationContext.__index = CompilationContext

export type CompilationContextType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_network: any,
		_registry: Registry.RegistryType,
	},
	{} :: typeof(CompilationContext)
))

--[=[
	Creates a compilation context factory.
	@param deps table -- Constructor dependencies.
	@return CompilationContextType
]=]
function CompilationContext.New(deps: {
	logger: Logger.LoggerType,
	network: any,
	registry: Registry.RegistryType,
}): CompilationContextType
	local self = setmetatable({}, CompilationContext) :: CompilationContextType

	self._logger = deps.logger
	self._network = deps.network
	self._registry = deps.registry

	return self
end

--[=[
	Builds the compile context passed to service.Compile.
	@param atlas any -- Atlas instance for context.
	@param serviceName string -- Service identifier.
	@param side genericTypes.Side -- Runtime side.
	@param env genericTypes.Environment -- Environment branch.
	@return types.ServiceCompileContext
]=]
function CompilationContext.create(
	self: CompilationContextType,
	atlas: any,
	serviceName: string,
	side: genericTypes.Side,
	env: genericTypes.Environment
): types.ServiceCompileContext
	return {
		atlas = atlas,
		serviceName = serviceName,

		side = side,
		env = env,

		startTime = os.clock(),
		logger = self._logger:For(serviceName),
		network = self._network,

		--[=[
			Fetches a ready service module by name.
			@param name string -- Service identifier.
			@return any?
		]=]
		getService = function(name: string)
			local svc = self._registry:get(name)
			if svc and svc.state == "ready" then
				return svc.funcs
			end
			return nil
		end,

		--[=[
			Checks if a service is ready.
			@param name string -- Service identifier.
			@return boolean
		]=]
		hasService = function(name: string)
			local svc = self._registry:get(name)
			return svc ~= nil and svc.state == "ready"
		end,
	}
end

return CompilationContext
