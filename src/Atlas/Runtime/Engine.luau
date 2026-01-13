--!strict
local root = script.Parent.Parent

local LoggerModule = require(root.Lib.Logger)
local NetworkModule = require(root.Lib.Network)

local logger = LoggerModule:For("Atlas")
local network = NetworkModule.New()

local constants = require(root.Config.Constants)
local types = require(root.Types)

local runtimeUtils = require(root.Utils.Runtime)

local Registry = require(root.Core.Registry)
local ServiceValidator = require(root.Core.ServiceValidator)
local DependencyGraph = require(root.Core.DependencyGraph)
local CompilationContext = require(root.Core.CompilationContext)
local Compiler = require(root.Core.Compiler)

local ModuleLoader = require(root.Infra.ModuleLoader)
local CollectionLoader = require(root.Infra.CollectionLoader)
local Scheduler = require(root.Infra.Scheduler)

local PhaseController = require(root.Runtime.PhaseController)
local BatchExecutor = require(root.Runtime.BatchExecutor)
local LifecycleController = require(root.Runtime.LifecycleController)

local Atlas = {}
local instance: AtlasType? = nil
Atlas.__index = Atlas

export type AtlasType = typeof(setmetatable(
	{} :: {
		phase: types.AtlasPhase,
		side: types.Side,
		env: types.Environment,
		svcTag: string,
		maxLoadTime: number,
		_services: { [string]: types.Service },
		_logger: LoggerModule.LoggerType,
		_network: NetworkModule.Network,
		_registry: Registry.RegistryType,
		_validator: ServiceValidator.ServiceValidatorType,
		_dependencyGraph: DependencyGraph.GraphType,
		_contextFactory: CompilationContext.CompilationContextType,
		_compiler: Compiler.CompilerType,
		_moduleLoader: ModuleLoader.ModuleLoaderType,
		_collectionLoader: CollectionLoader.CollectionLoaderType,
		_scheduler: Scheduler.SchedulerType,
		_phaseController: PhaseController.PhaseControllerType,
		_batchExecutor: BatchExecutor.BatchExecutorType,
		_lifecycle: LifecycleController.LifecycleControllerType,
	},
	{} :: typeof(Atlas)
))

--[=[
	Registers a service module after validation.
	@param serviceName string -- Service identifier.
	@param service any -- Service module table.
]=]
function Atlas.registerService(self: AtlasType, serviceName: string, service: any)
	if self._registry:has(serviceName) then
		self._logger:error("Service with name %s already exists", serviceName)
		return
	end

	local valid, errorMsg = self._validator:validate(service)
	if not valid then
		self._logger:error("Failed to validate %s: %s", serviceName, errorMsg)
		return
	end

	self._registry:register(serviceName, service)
	self._logger:debug("Registered service %s", serviceName)
end

--[=[
	Loads a ModuleScript and registers it as a service.
	@param module ModuleScript -- Module to load.
]=]
function Atlas.loadServiceModule(self: AtlasType, module: ModuleScript)
	local data = self._moduleLoader:load(module)
	if data then
		self:registerService(module.Name, data)
	else
		self._logger:warn("Module %s didn't return anything, skipping.", module.Name)
	end
end

--[=[
	Registers all service modules within a container.
	@param container Instance -- Container to scan.
	@param checkDescendants boolean? -- When true, includes descendants.
]=]
function Atlas.registerServicesIn(self: AtlasType, container: Instance, checkDescendants: boolean?)
	self._collectionLoader:registerServicesIn(container, checkDescendants)
end

--[=[
	Registers all service modules tagged via CollectionService.
	@param tag string? -- Tag to search for.
]=]
function Atlas.registerTagged(self: AtlasType, tag: string?)
	self._collectionLoader:registerTagged(tag, self.svcTag)
end

--[=[
	Compiles a registered service.
	@param serviceName string -- Service identifier.
	@return boolean
]=]
function Atlas.compileService(self: AtlasType, serviceName: string): boolean
	return self._compiler:compileService(self, serviceName, self.maxLoadTime, self.side, self.env)
end

--[=[
	Compiles all registered services in dependency order.
]=]
function Atlas.compileRegistered(self: AtlasType)
	self._batchExecutor:compileRegistered(function(serviceName: string)
		return self:compileService(serviceName)
	end)
end

--[=[
	Starts a single service.
	@param serviceName string -- Service identifier.
	@return boolean
]=]
function Atlas.startService(self: AtlasType, serviceName: string)
	return self._lifecycle:startService(serviceName)
end

--[=[
	Starts all services in dependency order.
]=]
function Atlas.startServices(self: AtlasType)
	self._batchExecutor:startServices(function(serviceName: string)
		return self:startService(serviceName)
	end)
end

--[=[
	Stops a running service.
	@param name string -- Service identifier.
	@param cascade boolean? -- Stop dependent services.
]=]
function Atlas.stopService(self: AtlasType, name: string, cascade: boolean?)
	self._phaseController:setPhase("Stopping")
	self._lifecycle:stopService(name, cascade)
	self._phaseController:setPhase("Running")
end

--[=[
	Restarts a service without recompiling.
	@param name string -- Service identifier.
	@param cascade boolean? -- Restart dependent services.
	@return boolean
]=]
function Atlas.restartService(self: AtlasType, name: string, cascade: boolean?): boolean
	return self._lifecycle:restartService(name, cascade)
end

--[=[
	Waits for a service to reach the ready state.
	@param name string -- Service identifier.
	@param timeout number? -- Maximum wait time in seconds.
	@return any
]=]
function Atlas.waitForService(self: AtlasType, name: string, timeout: number?): any
	return self._lifecycle:waitForService(name, timeout)
end

--[=[
	Gets a ready service module if available.
	@param name string -- Service identifier.
	@return types.ServiceModule?
]=]
function Atlas.tryGetService(self: AtlasType, name: string): types.ServiceModule?
	return self._lifecycle:tryGetService(name)
end

--[=[
	Get current atlas state/phase
	@return types.AtlasPhase
]=]
function Atlas.getState(self: AtlasType): types.AtlasPhase
	return self._phaseController:getPhase()
end

--[=[
	Creates or returns the singleton Atlas instance.
	@param config types.AtlasConfig -- Optional configuration.
	@return AtlasType
]=]
function Atlas.New(config: types.AtlasConfig): AtlasType
	if instance then
		logger:warn("Tried calling Atlas.New() while an instance already exists, try using Atlas.Get() instead")
		return instance
	end

	config = config or {} :: types.AtlasConfig

	local self = setmetatable({}, Atlas) :: AtlasType

	self._logger = logger
	self._network = network

	self.side = runtimeUtils.getSide()

	if config.logLevel ~= nil then
		logger:setGlobalLevel(config.logLevel)
	end

	self.phase = "Stopped"
	self.env = (config.environment or "dev") :: types.Environment
	self.svcTag = config.serviceTag or "Service"
	self.maxLoadTime = config.maxLoadTime or 1

	self._scheduler = Scheduler.New()
	self._registry = Registry.New({})
	self._services = self._registry:list()

	self._validator = ServiceValidator.New({ logger = logger:For("Atlas.Validator") })
	self._dependencyGraph = DependencyGraph.New({ logger = logger:For("Atlas.Graph"), registry = self._registry })
	self._contextFactory = CompilationContext.New({ logger = logger:For("Atlas.Context"), network = network, registry = self._registry })
	self._compiler = Compiler.New({
		logger = logger:For("Atlas.Compiler"),
		registry = self._registry,
		validator = self._validator,
		contextFactory = self._contextFactory,
		scheduler = self._scheduler,
	})

	self._moduleLoader = ModuleLoader.New({ logger = logger:For("Atlas.ModuleProcessor") })
	self._collectionLoader = CollectionLoader.New({
		logger = logger:For("Atlas.CollectionLoader"),
		registry = self._registry,
		moduleLoader = self._moduleLoader,
		registerService = function(serviceName: string, service: any)
			self:registerService(serviceName, service)
		end,
	})

	self._phaseController = PhaseController.New({ logger = logger:For("Atlas.PhaseController"), network = network, constants = constants })
	self._batchExecutor = BatchExecutor.New({
		logger = logger:For("Atlas.BatchExecutor"),
		registry = self._registry,
		dependencyGraph = self._dependencyGraph,
		scheduler = self._scheduler,
		phaseController = self._phaseController,
	})

	self._lifecycle = LifecycleController.New({
		logger = logger:For("Atlas.Lifecycle"),
		registry = self._registry,
		phaseController = self._phaseController,
		scheduler = self._scheduler,
	})

	network:RegisterNetwork("bindableEvent", constants.STATE_NETWORK)
	network:RegisterNetwork("bindableEvent", constants.LOAD_STATE_NETWORK)

	logger:log(
		"INFO",
		`Running Atlas | {constants.VERSION} | Branch: {self.env} | Environment: {self.side}`,
		nil,
		true
	)

	instance = self
	return self
end

--[=[
	Returns the current Atlas instance if initialized.
	@return AtlasType?
]=]
function Atlas.Get(): AtlasType?
	if not instance then
		logger:error("Cannot get an Atlas instance before initialization. Make sure you've called Atlast.New() first")
		return
	end

	return instance
end

return Atlas
