--!strict
local serviceTypes = require(script.Parent.Parent.Types.Service)
local genericTypes = require(script.Parent.Parent.Types.Generic)

local ServiceState = require(script.Parent.Parent.Config.ServiceState)
local Validator = require(script.Parent.ServiceValidator)
local Logger = require(script.Parent.Parent.Lib.Logger)
local Registry = require(script.Parent.Registry)
local CompilationContext = require(script.Parent.CompilationContext)
local Scheduler = require(script.Parent.Parent.Infra.Scheduler)

local Compiler = {}
Compiler.__index = Compiler

export type CompilerType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_registry: Registry.RegistryType,
		_validator: Validator.ServiceValidatorType,
		_contextFactory: CompilationContext.CompilationContextType,
		_scheduler: Scheduler.SchedulerType,
	},
	{} :: typeof(Compiler)
))

--[=[
	Creates a compiler for service modules.
	@param deps table -- Constructor dependencies.
	@return CompilerType
]=]
function Compiler.New(deps: {
	logger: Logger.LoggerType?,
	registry: Registry.RegistryType,
	validator: Validator.ServiceValidatorType,
	contextFactory: CompilationContext.CompilationContextType,
	scheduler: Scheduler.SchedulerType,
}): CompilerType
	local self = setmetatable({}, Compiler) :: CompilerType

	self._logger = deps.logger or Logger:For("Compiler")
	self._registry = deps.registry
	self._validator = deps.validator
	self._contextFactory = deps.contextFactory
	self._scheduler = deps.scheduler

	return self
end

--[=[
	Compiles a single service module.
	@param atlas any -- Atlas instance for context.
	@param serviceName string -- Service identifier.
	@param maxLoadTime number -- Load timeout in seconds.
	@param side genericTypes.Side -- Runtime side.
	@param env genericTypes.Environment -- Environment branch.
	@return boolean
]=]
function Compiler.compileService(
	self: CompilerType,
	atlas: any,
	serviceName: string,
	maxLoadTime: number,
	side: genericTypes.Side,
	env: genericTypes.Environment
): boolean
	local service = self._registry:get(serviceName)
	if not service then
		self._logger:error("Service %s not found", serviceName)
		return false
	end

	if service.state ~= ServiceState.Registered then
		self._logger:warn("Service %s is already compiled (state: %s)", serviceName, service.state)
		return service.state == ServiceState.Ready
	end

	service.state = ServiceState.Loading
	service.startTime = os.clock()

	local loadTimeWatchdogThread = self._scheduler:delay(maxLoadTime, function()
		if service.state == (ServiceState.Loading :: serviceTypes.ServiceState) and not service.warnedSlow then
			service.warnedSlow = true
			local elapsed = os.clock() - (service.startTime or 1)
			self._logger:warn(
				"Service %s is taking longer than expected to load (> %.2f s, currently %.2f s)",
				serviceName,
				maxLoadTime,
				elapsed
			)
		end
	end)

	local success, compiled = self._logger:wrap(`{serviceName}.Compile()`, function()
		local context = self._contextFactory:create(atlas, serviceName, side, env)
		self._logger:debug("Calling .Compile method of service %s", serviceName)
		return service.funcs.Compile(context)
	end)

	service.state = if success then ServiceState.Ready else ServiceState.Failed

	if not success then
		self._logger:error("Compile failed for %s", serviceName)
		service.state = ServiceState.Failed

		self._logger:wrap(`{serviceName}.OnFail()`, function()
			if service.funcs.OnFail then
				service.funcs.OnFail()
			end
			return nil
		end)

		return false
	end

	if compiled == nil then
		self._logger:error(
			"Service %s compiled successfully, but didn't return anything. "
				.. "Please follow the correct service template to prevent issues in the future",
			serviceName
		)

		service.state = ServiceState.Failed
		return false
	end

	local valid, errorMsg = self._validator:validate(compiled)
	if not valid then
		self._logger:error("Service %s compiled successfully, but gave an invalid return format: %s", serviceName, errorMsg)

		service.state = ServiceState.Failed
		return false
	end

	service.funcs = compiled
	self._scheduler:cancel(loadTimeWatchdogThread)

	return success
end

return Compiler
