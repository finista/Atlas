--!strict
local Logger = require(script.Parent.Parent.Lib.Logger)
local DepGraph = require(script.Parent.Parent.Core.DependencyGraph)
local Registry = require(script.Parent.Parent.Core.Registry)
local Scheduler = require(script.Parent.Parent.Infra.Scheduler)
local PhaseController = require(script.Parent.PhaseController)

local BatchExecutor = {}
BatchExecutor.__index = BatchExecutor

export type BatchExecutorType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_dependencyGraph: DepGraph.GraphType,
		_registry: Registry.RegistryType,
		_phaseController: PhaseController.PhaseControllerType,
		_scheduler: Scheduler.SchedulerType,
	},
	{} :: typeof(BatchExecutor)
))

--[=[
	Creates a batch executor for service compilation and startup.
	@param deps table -- Constructor dependencies.
	@return BatchExecutorType
]=]
function BatchExecutor.New(deps: {
	logger: Logger.LoggerType,
	dependencyGraph: DepGraph.GraphType,
	registry: Registry.RegistryType,
	phaseController: PhaseController.PhaseControllerType,
	scheduler: Scheduler.SchedulerType,
}): BatchExecutorType
	local self = setmetatable({}, BatchExecutor) :: BatchExecutorType

	self._logger = deps.logger
	self._dependencyGraph = deps.dependencyGraph
	self._phaseController = deps.phaseController
	self._registry = deps.registry
	self._scheduler = deps.scheduler

	return self
end

--[=[
	Compiles all registered services in dependency order.
	@param executeService (string) -> boolean -- Compiler callback.
]=]
function BatchExecutor.compileRegistered(
	self: BatchExecutorType,
	executeService: (serviceName: string) -> boolean
)
	self._phaseController:setPhase("Loading")

	self:execute({
		startLabel = "Compiling",
		finishLabel = "Compiled",
		executeServiceAsync = function(serviceName: string, callback: (string, boolean) -> ())
			self._scheduler:defer(function()
				local ok = executeService(serviceName)
				callback(serviceName, ok)
			end)
		end,
		warnOnFail = true,
	})

	self._phaseController:setPhase("Stopped")
end

--[=[
	Starts all services in dependency order.
	@param executeService (string) -> boolean -- Start callback.
]=]
function BatchExecutor.startServices(self: BatchExecutorType, executeService: (serviceName: string) -> boolean)
	self._phaseController:setPhase("Boot")

	self:execute({
		startLabel = "Starting",
		finishLabel = "Started",
		executeServiceAsync = function(serviceName: string, callback: (string, boolean) -> ())
			self._scheduler:defer(function()
				local ok = executeService(serviceName)
				callback(serviceName, ok)
			end)
		end,
	})

	self._phaseController:setPhase("Running")
end

--[=[
	Executes batched service operations with progress reporting.
	@param deps table -- Execution configuration.
]=]
function BatchExecutor.execute(self: BatchExecutorType, deps: {
	startLabel: string,
	finishLabel: string?,
	executeServiceAsync: (serviceName: string, callback: (string, boolean) -> ()) -> (),
	onProgress: ((serviceName: string, current: number, total: number) -> ())?,
	warnOnFail: boolean?,
})
	local batches = self._dependencyGraph:getBatches()
	local total = self._registry:count()
	local current = 0

	for i, batch in ipairs(batches) do
		self._logger:debug("%s batch %d", deps.startLabel, i)

		local remaining = #batch
		local failedInBatch = false
		local finishedEvent = self._scheduler:createEvent()

		--[=[
			Tracks completion for a single service execution.
			@param serviceName string -- Service identifier.
			@param ok boolean -- Success flag.
		]=]
		local function onServiceDone(serviceName: string, ok: boolean)
			if not ok then
				failedInBatch = true
			end

			remaining -= 1
			current += 1

			self._phaseController:sendLoadStateSignal("compilation", current, total, serviceName)

			if deps.onProgress then
				deps.onProgress(serviceName, current, total)
			end

			if remaining <= 0 then
				finishedEvent:Fire()
			end
		end

		for _, serviceName in pairs(batch) do
			deps.executeServiceAsync(serviceName, onServiceDone)
		end

		if remaining > 0 then
			finishedEvent.Event:Wait()
			finishedEvent:Destroy()
		end

		if deps.warnOnFail and failedInBatch then
			self._logger:warn("One or more service(s) failed in batch %i, see logs above", i)
		end

		if deps.finishLabel then
			self._logger:debug("%s batch %d", deps.finishLabel, i)
		end
	end
end

return BatchExecutor
