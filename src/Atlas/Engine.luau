--!strict
local runService = game:GetService("RunService")
local collectionService = game:GetService("CollectionService")

local lib = script.Parent:WaitForChild("Lib")
local logger = require(lib:WaitForChild("Logger")):For("Atlas")
local network = require(lib:WaitForChild("Network")).New()

local utils = require(script.Parent:WaitForChild("Utils"))
local constants = require(script.Parent:WaitForChild("Constants"))

local types = require(script.Parent.Types)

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
	},
	{} :: typeof(Atlas)
))

--[=[
    Safely loads the given module
    @param module ModuleScript -- Module to load
    @return any?
]=]
function Atlas._loadModule(_: AtlasType, module: ModuleScript): any?
	logger:debug("Processing ModuleScript %s", module.Name)
	local _, result = logger:wrap(`Load module {module.Name}`, function()
		return require(module) :: any?
	end)

	return result
end

--[=[
    Validates that the module structure follows service standards
    @param module any? -- Module to validate
    @return (boolean, string?) -- Whether the check has succeeded and error message if it didn't
]=]
function Atlas._validateModule(_: AtlasType, module: any?): (boolean, string?)
	logger:log("DEBUG", "Validating module structure", { module = module })

	local fields = {
		Compile = "function",
		Start = "function",
		Stop = "function",
		OnFail = "function",
	}

	if not module then
		return false, "Module is missing or nil."
	end

	if typeof(module) ~= "table" then
		return false, `Module is not a table. (Got {typeof(module)})`
	end

	for name, type in pairs(fields) do
		if not module[name] then
			return false, `Field or method {name} is missing`
		end

		if typeof(module[name]) ~= type then
			return false, `Invalid type for {name}, expected {type}, got {typeof(module[name])}`
		end
	end

	if not module["Depends"] then
		module["Depends"] = {}
	else
		if typeof(module["Depends"]) ~= "table" then
			return false, `Invalid type for Depends, expected table, got {typeof(module["Depends"])}`
		end

		for index, i in pairs(module["Depends"]) do
			if typeof(i) ~= "string" then
				return false, `Invalid dependency {i} at index {index}, expected a string, got {typeof(i)}`
			end
		end
	end

	return true
end

--[=[
    Gets compilation batches (compilation order)
    @return { { string } }
]=]
function Atlas._getBatches(self: AtlasType)
	logger:info("Generating service batches (dependency-aware)")

	local toCompile: { [string]: boolean } = {}
	local batched: { [string]: boolean } = {}
	local batches: { { string } } = {}

	-- seed toCompile
	for serviceName in pairs(self._services) do
		toCompile[serviceName] = true
	end

	local round = 0
	while next(toCompile) do
		round += 1
		logger:debug("Batching round %d started. Remaining services: %d", round, utils.countKeys(toCompile))

		local batch = {}

		for name in pairs(toCompile) do
			local service = self._services[name].funcs
			local dependencies: { string } = service.Depends or {}

			if #dependencies > 0 then
				logger:debug("Service %s depends on: %s", name, table.concat(dependencies, ", "))
			else
				logger:debug("Service %s has no dependencies", name)
			end

			local canBatch = true
			for _, dep in ipairs(dependencies) do
				if not batched[dep] then
					canBatch = false
					logger:debug(" -> Cannot batch %s yet, waiting on dependency: %s", name, dep)
					break
				end
			end

			if canBatch then
				table.insert(batch, name)
				logger:debug(" -> Service %s added to this round's batch", name)
			end
		end

		if #batch == 0 then
			local remaining = {}
			for name in pairs(toCompile) do
				table.insert(remaining, name)
			end
			logger:error(
				"Dependency resolution failed. Circular or missing deps among: %s",
				table.concat(remaining, ", ")
			)
			break
		end

		logger:debug("Batch %d finalized: %s", round, table.concat(batch, ", "))

		for _, name in ipairs(batch) do
			batched[name] = true
			toCompile[name] = nil
		end

		table.insert(batches, batch)
	end

	logger:info("Batch generation finished. Total batches: %d", #batches)
	for i, batch in ipairs(batches) do
		logger:debug(" -> Batch %d: %s", i, table.concat(batch, ", "))
	end

	return batches
end

--[=[
	Runs service compilation through task.defer
	@param serviceName string -- Name of the service
	@param callback (string, boolean) -> () -- Callback service name + did succeed
	@return ()
]=]
function Atlas._compileServiceAsync(self: AtlasType, serviceName: string, callback: (string, boolean) -> ())
	task.defer(function()
		local ok = self:compileService(serviceName)
		callback(serviceName, ok)
	end)
end

--[=[
	Upadates current phase for Atlas and sends out a state network signal
	@param phase AtlasPhase -- Phase
	@return ()
]=]
function Atlas._setPhase(self: AtlasType, phase: types.AtlasPhase)
	local phases = { "Boot", "Loading", "Running", "Stopping", "Stopped" }
	if not table.find(phases, phase) then
		logger:error("%s is not a valid Atlas phase", phase)
	end

	self.phase = phase
	network:DispatchNetwork(constants.STATE_NETWORK, phase)
end

--[=[
	Sends out a load state signal
	@param type string -- Type of the signal (eg "compilation" or "starting")
	@param current number -- Current position
	@param total number -- Total amount of positions
	@param ... any -- Meta (Custom values not bound to signal type)
	@return ()
]=]
function Atlas._sendLoadStateSignal(_: AtlasType, type: string, current: number, total: number, ...)
	network:DispatchNetwork(constants.LOAD_STATE_NETWORK, {
		type = type,
		current = current,
		total = total,
		meta = { ... },
	})
end

--[=[
	Creates a simple compilation context for the given service
	@param serviceName string -- Name of the service
	@return types.ServiceCompileContext
]=]
function Atlas._createCompilationContext(self: AtlasType, serviceName: string): types.ServiceCompileContext
	return {
		atlas = self,
		serviceName = serviceName,

		side = self.side,
		env = self.env,

		startTime = os.clock(),
		logger = logger:For(serviceName),
		network = network,

		getService = function(name: string)
			local svc = self._services[name]
			if svc and svc.state == "ready" then
				return svc.funcs
			end
			return nil
		end,

		hasService = function(name: string)
			local svc = self._services[name]
			return svc ~= nil and svc.state == "ready"
		end,
	}
end

--[=[
    Registers a service with the given name to the registry
    @param serviceName string -- Name of the service
    @param service any -- Service singleton
    @return ()
]=]
function Atlas.registerService(self: AtlasType, serviceName: string, service: any)
	if self._services[serviceName] then
		logger:error("Service with name %s already exists", serviceName)
		return
	end

	local valid, error = self:_validateModule(service)
	if not valid then
		logger:error("Failed to validate %s: %s", serviceName, error)
		return
	end

	self._services[serviceName] = {
		funcs = service,
		state = "registered",
		warnedSlow = false,
	}

	logger:info("Registered service %s", serviceName)
end

--[=[
    Loads and registers the given service module
    @param module ModuleScript -- Service module
    @return ()
]=]
function Atlas.loadServiceModule(self: AtlasType, module: ModuleScript)
	local data = self:_loadModule(module)
	if data then
		self:registerService(module.Name, data)
	else
		logger:warn("Module %s didn't return anything, skipping.", module.Name)
	end
end

--[=[
    Registers all service modules in the given container
    @param container Instance -- Container from which modules will be taken
    @param checkDescendants boolean? -- Default: true - Check descendants (Useful if you have folders or nested services)
    @return ()
]=]
function Atlas.registerServicesIn(self: AtlasType, container: Instance, checkDescendants: boolean?)
	logger:info("Loading all modules in %s", container.Name)

	if checkDescendants == nil then
		logger:debug("Check descendants: %s", if checkDescendants then "true" else "false")
		checkDescendants = true
	end

	local modules = if checkDescendants then container:GetDescendants() else container:GetChildren()
	for _, module in pairs(modules) do
		if not module:IsA("ModuleScript") then
			continue
		end

		self:loadServiceModule(module)
	end
end

--[=[
    Collects and registers all tagged services
    @param tag string? -- Tag which should be used (Defaults to config's service tag)
    @return ()
]=]
function Atlas.registerTagged(self: AtlasType, tag: string?)
	logger:info("Collecting all instances tagged with %s", tag)

	if tag == nil then
		logger:debug("Tag is nil, falling back to default: %s", self.svcTag)
		tag = self.svcTag
	end

	local tagged = collectionService:GetTagged(tag)
	if #tagged <= 0 then
		logger:warn("Couldn't find any instances associated with tag %s", tag)
		return
	end

	for _, inst in pairs(tagged) do
		if not inst:IsA("ModuleScript") then
			logger:info("%s is not a ModuleScript", inst.Name)
			return
		end

		self:loadServiceModule(inst)
	end
end

--[=[
    Compiles a registered service with the given name
    @param serviceName string -- Name of the service
    @return boolean -- Whether the build succeeded
]=]
function Atlas.compileService(self: AtlasType, serviceName: string): boolean
	local service = self._services[serviceName]
	if not service then
		logger:error("Service %s not found", serviceName)
		return false
	end

	if service.state ~= "registered" then
		logger:warn("Service %s is already compiled (state: %s)", serviceName, service.state)
		return service.state == "ready"
	end

	service.state = "loading"
	service.startTime = os.clock()

	local loadTimeWatchdogThread = task.delay(self.maxLoadTime, function()
		if service.state == ("loading" :: types.ServiceState) and not service.warnedSlow then
			service.warnedSlow = true
			local elapsed = os.clock() - (service.startTime or 1)
			logger:warn(
				"Service %s is taking longer than expected to load (> %.2f s, currently %.2f s)",
				serviceName,
				self.maxLoadTime,
				elapsed
			)
		end
	end)

	local success, compiled = logger:wrap(`{serviceName}.Compile()`, function()
		local context = self:_createCompilationContext(serviceName)
		logger:debug("Calling .Compile method of service %s", serviceName)
		return service.funcs.Compile(context)
	end)

	service.state = if success then "ready" else "failed"

	if not success then
		logger:error("Compile failed for %s", serviceName)
		service.state = "failed"

		logger:wrap(`{serviceName}.OnFail()`, function()
			if service.funcs.OnFail then
				service.funcs.OnFail()
			end
			return nil
		end)

		return false
	end

	if compiled == nil then
		logger:error(
			"Service %s compiled successfully, but didn't return anything. "
				.. "Please follow the correct service template to prevent issues in the future",
			serviceName
		)

		service.state = "failed"
		return false
	end

	local valid, error = self:_validateModule(compiled)
	if not valid then
		logger:error("Service %s compiled successfully, but gave an invalid return format: %s", serviceName, error)

		service.state = "failed"
		return false
	end

	service.funcs = compiled
	task.cancel(loadTimeWatchdogThread)

	return success
end

--[=[
    Compiles all registered services
    @return ()
]=]
function Atlas.compileRegistered(self: AtlasType)
	logger:info("Begin service compilation")
	self:_setPhase("Loading")

	local batches = self:_getBatches()

	local total = utils.countKeys(self._services)
	local current = 0

	for i, batch in pairs(batches) do
		logger:debug("Compiling batch %d", i)

		local remaining = #batch
		local failedInBatch = false

		local finishedEvent = Instance.new("BindableEvent")

		local function onServiceDone(service: string, ok: boolean)
			if not ok then
				failedInBatch = true
			end

			remaining -= 1
			current += 1

			self:_sendLoadStateSignal("compilation", current, total, service)

			if remaining <= 0 then
				finishedEvent:Fire()
			end
		end

		for _, serviceName in pairs(batch) do
			self:_compileServiceAsync(serviceName, onServiceDone)
		end

		finishedEvent.Event:Wait()
		finishedEvent:Destroy()

		if failedInBatch then
			logger:warn("One or more service(s) failed in batch %i, see logs above", i)
		end
		logger:debug("Finished compiling batch %d", i)
	end

	logger:info("Finished compiling services")
	self:_setPhase("Boot")
end

--[=[
	Starts a service with the given name
	@param serviceName string -- Name of the service to start
	@return boolean
]=]
function Atlas.startService(self: AtlasType, serviceName: string)
	local service = self._services[serviceName]
	if not service then
		logger:warn("Service %s doesn't exist", serviceName)
		return false
	end

	if service.state ~= "ready" and service.state ~= "stopped" then
		logger:warn("Service %s is not ready for startup (%s)", serviceName, service.state)
		return false
	end

	service.state = "starting"

	local ok = logger:wrap(`{serviceName}:Start()`, function()
		service.funcs:Start()
		return true
	end)

	if not ok then
		logger:warn("Failed to start service %s", serviceName)
		service.state = "failed"
		return false
	end

	service.state = "running"
	return true
end

--[=[
	Starts all registered services with batching
	@return ()
]=]
function Atlas.startServices(self: AtlasType)
	logger:info("Starting services")

	local batches = self:_getBatches()

	local total = utils.countKeys(self._services)
	local current = 0

	for i, batch in ipairs(batches) do
		logger:debug("Starting batch %d", i)

		local remaining = #batch
		local finished = Instance.new("BindableEvent")

		for _, name in ipairs(batch) do
			task.defer(function()
				self:startService(name)

				remaining -= 1
				current += 1

				self:_sendLoadStateSignal("startup", current, total, name)

				if remaining <= 0 then
					finished:Fire()
				end
			end)
		end

		if remaining > 0 then
			finished.Event:Wait()
			finished:Destroy()
		end
	end

	self:_setPhase("Running")
	logger:info("Started services")
end

--[=[
    Stops a service with the given name
    @param name string -- Service name
    @param cascade boolean? -- Should the service also shut down its dependencies
    @return ()
]=]
function Atlas.stopService(self: AtlasType, name: string, cascade: boolean?)
	local service = self._services[name]
	if not service then
		logger:error("Service %s doesn't exist", name)
		return
	end

	if service.state ~= "running" then
		logger:warn("Service %s is not running", name)
		return
	end

	self:_setPhase("Stopping")
	service.state = "stopping"

	local success = logger:time(`{name}:Stop()`, function()
		return logger:wrap("", function()
			if service.funcs and service.funcs.Stop then
				logger:debug("Calling %s:Stop()", name)
				service.funcs:Stop()
			end
			return true
		end)
	end)

	if not success then
		logger:error("Failed to stop service %s", name)
		service.state = "failed"

		return
	end

	service.state = "stopped"
	logger:info("Stopped service %s", name)

	self:_setPhase("Running")

	if cascade then
		for dependentName, svc in pairs(self._services) do
			local deps: { string } = svc.funcs.Depends or {}
			if table.find(deps, name) and svc.state == "ready" then
				logger:debug("Stopping dependent service %s because it depends on %s", dependentName, name)
				task.defer(function()
					self:stopService(dependentName, true)
				end)
			end
		end
	end
end

--[=[
	Restarts a service without recompiling
	@param name string -- Service name
	@param cascade boolean? -- Restart dependent services
	@return boolean
]=]
function Atlas.restartService(self: AtlasType, name: string, cascade: boolean?): boolean
	local service = self._services[name]
	if not service then
		logger:error("Service %s doesn't exist", name)
		return false
	end

	if service.state == "loading" then
		logger:warn("Service %s is currently loading and cannot be restarted", name)
		return false
	end

	logger:info("Restarting service %s", name)

	if service.state == "running" then
		local ok = logger:wrap(`{name}:restart:stop`, function()
			self:stopService(name, false)
			return true
		end)

		if not ok then
			logger:error("Failed to stop service %s during restart", name)
			return false
		end
	end

	if service.state ~= "stopped" and service.state ~= "ready" then
		logger:warn(
			"Service %s cannot be restarted from state %s",
			name,
			service.state
		)
		return false
	end

	local started = logger:wrap(`{name}:restart:start`, function()
		return self:startService(name)
	end)

	if not started then
		logger:error("Failed to restart service %s", name)
		return false
	end

	if cascade then
		for dependentName, svc in pairs(self._services) do
			local deps: { string } = svc.funcs.Depends or {}
			if table.find(deps, name) then
				logger:debug(
					"Restarting dependent service %s because it depends on %s",
					dependentName,
					name
				)
				task.defer(function()
					self:restartService(dependentName, true)
				end)
			end
		end
	end

	logger:info("Service %s restarted", name)
	return true
end

--[=[
    Safely gets a service
    @param name string -- Name of the service
    @param timeout number? Default: math.huge -- Service wait timeout (We wait until the service is up before releasing the thread)
    @return any
]=]
function Atlas.waitForService(self: AtlasType, name: string, timeout: number?): any
	timeout = timeout or math.huge
	assert(timeout, "")

	local service = self._services[name]
	if not service then
		logger:error("Service %s doesn't exist", service)
		return
	end

	if service.state == "failed" then
		logger:error("Failed to get service %s because it failed to compile.")
		return
	end

	local start = tick()
	repeat
		task.wait()
	until service.state == "ready" or tick() - start >= timeout

	if tick() - start >= timeout then
		logger:warn("Get service %s timed out after %d seconds", name, timeout)
		return
	end

	return service.funcs
end

--[=[
	A non blocking service accessor
	@param name string -- Name of the service
	@returns ServiceModule? -- Service (nil if not ready or doesn't exist)
]=]
function Atlas.tryGetService(self, name): types.ServiceModule?
	local service = self._services[name]
	if service and service.state == "ready" then
		return service.funcs
	end
	return nil
end

--[=[
    Creates a new Atlas instance
    @param config AtlasConfig -- Configuration
    @return AtlasType
]=]
function Atlas.New(config: types.AtlasConfig): AtlasType
	if instance then
		logger:warn("Tried calling Atlas.New() while an instance already exists, try using Atlas.Get() instead")
		return instance
	end

	config = config or {} :: types.AtlasConfig

	local self = setmetatable({}, Atlas) :: AtlasType

	self.side = if runService:IsClient() then "Client" else "Server"
	if runService:IsStudio() and self.side == "Server" then
		self.side = "Studio"
	end

	if config.logLevel ~= nil then
		logger:setGlobalLevel(config.logLevel)
	end

	self.phase = "Stopped"
	self.env = (config.environment or "dev") :: types.Environment
	self.svcTag = config.serviceTag or "Service"
	self.maxLoadTime = config.maxLoadTime or 1

	self._services = {}

	network:RegisterNetwork("bindableEvent", constants.STATE_NETWORK)
	network:RegisterNetwork("bindableEvent", constants.LOAD_STATE_NETWORK)

	logger:log("INFO", `Running Atlas | {constants.VERSION} | Branch: {self.env} | Environment: {self.side}`, nil, true)

	instance = self
	return self
end

--[=[
    Gets the Atlas instance
    - **Cannot be used before calling Atlas.New()**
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
