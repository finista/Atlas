--!strict
local types = require(script.Parent.Parent.Types.Service)
local ServiceState = require(script.Parent.Parent.Config.ServiceState)

local Logger = require(script.Parent.Parent.Lib.Logger)
local Registry = require(script.Parent.Parent.Core.Registry)
local PhaseController = require(script.Parent.PhaseController)
local Scheduler = require(script.Parent.Parent.Infra.Scheduler)

local LifecycleController = {}
LifecycleController.__index = LifecycleController

export type LifecycleControllerType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_registry: Registry.RegistryType,
		_phaseController: PhaseController.PhaseControllerType,
		_scheduler: Scheduler.SchedulerType,
	},
	{} :: typeof(LifecycleController)
))

--[=[
	Creates a lifecycle controller for services.
	@param deps table -- Constructor dependencies.
	@return LifecycleControllerType
]=]
function LifecycleController.New(deps: {
	logger: Logger.LoggerType,
	registry: Registry.RegistryType,
	phaseController: PhaseController.PhaseControllerType,
	scheduler: Scheduler.SchedulerType,
}): LifecycleControllerType
	local self = setmetatable({}, LifecycleController) :: LifecycleControllerType

	self._logger = deps.logger
	self._registry = deps.registry
	self._phaseController = deps.phaseController
	self._scheduler = deps.scheduler

	return self
end

--[=[
	Starts a service if it is ready or stopped.
	@param serviceName string -- Service identifier.
	@return boolean
]=]
function LifecycleController.startService(self: LifecycleControllerType, serviceName: string): boolean
	local service = self._registry:get(serviceName)
	if not service then
		self._logger:warn("Service %s doesn't exist", serviceName)
		return false
	end

	if service.state ~= ServiceState.Ready and service.state ~= ServiceState.Stopped then
		self._logger:warn("Service %s is not ready for startup (%s)", serviceName, service.state)
		return false
	end

	service.state = ServiceState.Starting

	local ok = self._logger:wrap(`{serviceName}:Start()`, function()
		service.funcs:Start()
		return true
	end)

	if not ok then
		self._logger:warn("Failed to start service %s", serviceName)
		service.state = ServiceState.Failed
		return false
	end

	service.state = ServiceState.Running
	return true
end

--[=[
	Stops a running service.
	@param name string -- Service identifier.
	@param cascade boolean? -- Stop dependent services.
]=]
function LifecycleController.stopService(self: LifecycleControllerType, name: string, cascade: boolean?)
	local service = self._registry:get(name)
	if not service then
		self._logger:error("Service %s doesn't exist", name)
		return
	end

	if service.state ~= ServiceState.Running then
		self._logger:warn("Service %s is not running", name)
		return
	end

	self._phaseController:setPhase("Stopping")
	service.state = ServiceState.Stopping

	local success = self._logger:time(`{name}:Stop()`, function()
		return self._logger:wrap("", function()
			if service.funcs and service.funcs.Stop then
				self._logger:debug("Calling %s:Stop()", name)
				service.funcs:Stop()
			end
			return true
		end)
	end)

	if not success then
		self._logger:error("Failed to stop service %s", name)
		service.state = ServiceState.Failed
		return
	end

	service.state = ServiceState.Stopped
	self._logger:info("Stopped service %s", name)

	self._phaseController:setPhase("Running")

	if cascade then
		local services = self._registry:list()
		for dependentName, svc in pairs(services) do
			local deps: { string } = svc.funcs.Depends or {}
			if table.find(deps, name) and svc.state == ServiceState.Ready then
				self._logger:debug("Stopping dependent service %s because it depends on %s", dependentName, name)
				self._scheduler:defer(function()
					self:stopService(dependentName, true)
				end)
			end
		end
	end
end

--[=[
	Restarts a service and optionally its dependents.
	@param name string -- Service identifier.
	@param cascade boolean? -- Restart dependent services.
	@return boolean
]=]
function LifecycleController.restartService(self: LifecycleControllerType, name: string, cascade: boolean?): boolean
	local service = self._registry:get(name)
	if not service then
		self._logger:error("Service %s doesn't exist", name)
		return false
	end

	if service.state == ServiceState.Loading then
		self._logger:warn("Service %s is currently loading and cannot be restarted", name)
		return false
	end

	self._logger:info("Restarting service %s", name)

	if service.state == ServiceState.Running then
		local ok = self._logger:wrap(`{name}:restart:stop`, function()
			self:stopService(name, false)
			return true
		end)

		if not ok then
			self._logger:error("Failed to stop service %s during restart", name)
			return false
		end
	end

	if service.state ~= ServiceState.Stopped and service.state ~= ServiceState.Ready then
		self._logger:warn("Service %s cannot be restarted from state %s", name, service.state)
		return false
	end

	local started = self._logger:wrap(`{name}:restart:start`, function()
		return self:startService(name)
	end)

	if not started then
		self._logger:error("Failed to restart service %s", name)
		return false
	end

	if cascade then
		local services = self._registry:list()
		for dependentName, svc in pairs(services) do
			local deps: { string } = svc.funcs.Depends or {}
			if table.find(deps, name) then
				self._logger:debug("Restarting dependent service %s because it depends on %s", dependentName, name)
				self._scheduler:defer(function()
					self:restartService(dependentName, true)
				end)
			end
		end
	end

	self._logger:info("Service %s restarted", name)
	return true
end

--[=[
	Blocks until a service is ready or a timeout elapses.
	@param name string -- Service identifier.
	@param timeout number? -- Maximum wait time in seconds.
	@return any
]=]
function LifecycleController.waitForService(self: LifecycleControllerType, name: string, timeout: number?): any
	timeout = timeout or math.huge
	assert(timeout, "")

	local service = self._registry:get(name)
	if not service then
		self._logger:error("Service %s doesn't exist", service)
		return
	end

	if service.state == ServiceState.Failed then
		self._logger:error("Failed to get service %s because it failed to compile.")
		return
	end

	local start = tick()
	repeat
		self._scheduler:wait()
	until service.state == ServiceState.Ready or tick() - start >= timeout

	if tick() - start >= timeout then
		self._logger:warn("Get service %s timed out after %d seconds", name, timeout)
		return
	end

	return service.funcs
end

--[=[
	Returns a service module if it is ready.
	@param name string -- Service identifier.
	@return types.ServiceModule?
]=]
function LifecycleController.tryGetService(self: LifecycleControllerType, name: string): types.ServiceModule?
	local service = self._registry:get(name)
	if service and service.state == ServiceState.Ready then
		return service.funcs
	end
	return nil
end

return LifecycleController
