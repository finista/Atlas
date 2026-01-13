--!strict
local tables = require(script.Parent.Parent.Utils.Tables)
local Logger = require(script.Parent.Parent.Lib.Logger)
local Registry = require(script.Parent.Registry)

local DependencyGraph = {}
DependencyGraph.__index = DependencyGraph

export type GraphType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_registry: Registry.RegistryType,
	},
	{} :: typeof(DependencyGraph)
))

--[=[
	Creates a dependency graph for registered services.
	@param deps table -- Constructor dependencies.
	@return GraphType
]=]
function DependencyGraph.New(deps: {
	logger: Logger.LoggerType,
	registry: Registry.RegistryType,
}): GraphType
	local self = setmetatable({}, DependencyGraph) :: GraphType

	self._logger = deps.logger
	self._registry = deps.registry

	return self
end

--[=[
	Builds dependency-ordered batches of service names.
	@return { { string } } -- Ordered service name batches.
]=]
function DependencyGraph.getBatches(self: GraphType): { { string } }
	self._logger:debug("Generating service batches (dependency-aware)")

	local services = self._registry:list()
	local toCompile: { [string]: boolean } = {}
	local batched: { [string]: boolean } = {}
	local batches: { { string } } = {}

	for serviceName in pairs(services) do
		toCompile[serviceName] = true
	end

	local round = 0
	while next(toCompile) do
		round += 1
		self._logger:debug(
			"Batching round %d started. Remaining services: %d",
			round,
			tables.countKeys(toCompile)
		)

		local batch = {}

		for name in pairs(toCompile) do
			local service = services[name].funcs
			local dependencies: { string } = service.Depends or {}

			if #dependencies > 0 then
				self._logger:debug("Service %s depends on: %s", name, table.concat(dependencies, ", "))
			else
				self._logger:debug("Service %s has no dependencies", name)
			end

			local canBatch = true
			for _, dep in ipairs(dependencies) do
				if not batched[dep] then
					canBatch = false
					self._logger:debug(" -> Cannot batch %s yet, waiting on dependency: %s", name, dep)
					break
				end
			end

			if canBatch then
				table.insert(batch, name)
				self._logger:debug(" -> Service %s added to this round's batch", name)
			end
		end

		if #batch == 0 then
			local remaining = {}
			for name in pairs(toCompile) do
				table.insert(remaining, name)
			end
			self._logger:error(
				"Dependency resolution failed. Circular or missing deps among: %s",
				table.concat(remaining, ", ")
			)
			break
		end

		self._logger:debug("Batch %d finalized: %s", round, table.concat(batch, ", "))

		for _, name in ipairs(batch) do
			batched[name] = true
			toCompile[name] = nil
		end

		table.insert(batches, batch)
	end

	self._logger:info("Batch generation finished. Total batches: %d", #batches)
	for i, batch in ipairs(batches) do
		self._logger:debug(" -> Batch %d: %s", i, table.concat(batch, ", "))
	end

	return batches
end

return DependencyGraph
