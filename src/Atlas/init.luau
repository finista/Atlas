--!strict
local collectionService = game:GetService("CollectionService")

local lib = script:WaitForChild("Lib")
local logger = require(lib:WaitForChild("Logger")):For("Atlas")
local network = require(lib:WaitForChild("Network")).New()
local schema = require(lib:WaitForChild("Schema"))

local utils = require(script:WaitForChild("Utils"))
local constants = require(script:WaitForChild("Constants"))

local Atlas = {}
local instance: AtlasType? = nil
Atlas.__index = Atlas

export type ServiceState = "registered" | "loading" | "ready" | "failed" | "stopped"
export type Environment = "dev" | "prod"

export type AtlasConfig = {
	environment: Environment?,
	serviceTag: string?,
	maxLoadTime: number?,
}

export type Service = {
	funcs: any?,
	state: ServiceState,
}

export type AtlasType = typeof(setmetatable(
	{} :: {
		env: Environment,
		svcTag: string,
		maxLoadTime: number,
		_services: { [string]: Service },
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
	local result = logger:wrap(`Load module {module.Name}`, function()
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
        Get = "function",
        OnStart = "function",
        OnStop = "function",
        OnFail = "function"
	}

	if not module then
		return false, "Module is missing or nil."
	end

	if typeof(module) ~= "table" then
		return false, "Module is not a table."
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
	}

	logger:info("Registered service %s", serviceName)
end

--[=[
    Loads the given service module
    @param module ModuleScript -- Service module
    @return ()
]=]
function Atlas.loadServiceModule(self: AtlasType, module: ModuleScript)
	local data = self:_loadModule(module)
	if data then
		data["Get"] = function(...)
			logger:warn(
				"Please refrain from calling :Get() on %s directly, use `Atlas:getService() :: Type` instead",
				module.Name
			)

			self:getService(module.Name, 10) -- Await so it's loaded
			data["Get"](...)
		end

		data["Compile"] = function()
			logger:error(
				"Cannot call .Compile() on compiled service %s, use `Atlas:getService() :: Type` instead",
				module.Name
			)
		end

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
		logger:debug("Check descendants: %s", checkDescendants)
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
		logger:warn("Service %s is already compiled", serviceName)
		return true
	end

	local success, elapsed = logger:time(serviceName, function()
		service.state = "loading"

		local loaded = logger:wrap("", function()
			logger:debug("Calling .Compile method of service %s", serviceName)
			service.funcs.Compile()

			return true
		end)

		service.state = if loaded then "ready" else "failed"
		return loaded
	end)

    if not success then
        logger:wrap(`{serviceName}.OnFail()`, function()
            return service.funcs.OnFail()
        end)
    end

	if (elapsed / 1000) > self.maxLoadTime then
		logger:warn("%s took longer than expected (%.2f ms, %.2f s)", serviceName, elapsed, elapsed / 1000)
	end

	return success ~= false
end

--[=[
    Compiles all registered services
    @return ()
]=]
function Atlas.compileRegistered(self: AtlasType)
	logger:info("Begin service compilation")

	local batches = self:_getBatches()
	for i, batch in pairs(batches) do
		local target = #batch
		local compiled = 0

		logger:debug("Compiling batch %d", i)

		for _, service in batch do
			task.defer(function()
				self:compileService(service)
				compiled += 1
			end)
		end

		repeat
			task.wait()
		until compiled >= target

		logger:debug("Finished compiling batch %d", i)
	end

	logger:info("Finished compiling services")

    for name, service in pairs(self._services) do
        task.defer(function()
            local success = logger:wrap(`{name}:OnStart()`, function()
                if service.funcs then
                    logger:debug("Starting service %s", name)
                    service.funcs:OnStart()
                end

                return true
            end)

            if not success then
                logger:warn("Failed to start service %s", name)
                service.state = "failed"
            end
        end)
    end

    logger:info("Started services")
end

--[=[
    Stops a service with the given name
    @param name string -- Service name
    @param cascade boolean? -- Should the service also shut down its dependencies
    @return ()
]=]
function Atlas.StopService(self: AtlasType, name: string, cascade: boolean?)
    local service = self._services[name]
    if not service then
        logger:error("Service %s doesn't exist", name)
        return
    end

    if service.state ~= "ready" then
        logger:warn("Service %s is not running", name)
        return
    end

    local success = logger:time(`{name}:Stop()`, function()
        return logger:wrap("", function()
            if service.funcs and service.funcs.Stop then
                logger:debug("Calling %s:Stop()", name)
                service.funcs.Stop()
            end
            return true
        end)
    end)

    if not success then
        logger:error("Failed to stop service %s", name)
        return
    end

    service.state = "stopped"
    logger:info("Stopped service %s", name)

    if cascade then
        for dependentName, svc in pairs(self._services) do
            local deps: { string } = svc.funcs.Depends or {}
            if table.find(deps, name) and svc.state == "ready" then
                logger:debug("Stopping dependent service %s because it depends on %s", dependentName, name)
                task.defer(function()
                    self:StopService(dependentName, true)
                end)
            end
        end
    end
end

--[=[
    Safely gets a service
    @param name string -- Name of the service
    @param timeout number? Default: math.huge -- Service wait timeout (We wait until the service is up before releasing the thread)
    @return any
]=]
function Atlas.getService(self: AtlasType, name: string, timeout: number?): any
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
    Creates a new Atlas instance
    @param config AtlasConfig -- Configuration
    @return AtlasType
]=]
function Atlas.New(config: AtlasConfig): AtlasType
	if instance then
		logger:warn("Tried calling Atlas.New() while an instance already exists, try using Atlas.Get() instead")
		return instance
	end

	local self = setmetatable({}, Atlas) :: AtlasType

	self.svcTag = config.serviceTag or "Service"
	self.env = config.environment or "dev"
	self.maxLoadTime = config.maxLoadTime or 1

	self._services = {}

	logger:info("Running Atlas | %s | Branch: %s", constants.VERSION, self.env)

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

Atlas.Network = network
Atlas.Logger = logger
Atlas.Schema = schema

return Atlas
