--!strict
local collectionService = game:GetService("CollectionService")

local CollectionLoader = {}
CollectionLoader.__index = CollectionLoader

local ModuleLoader = require(script.Parent.ModuleLoader)
local Logger = require(script.Parent.Parent.Lib.Logger)
local Registry = require(script.Parent.Parent.Core.Registry)
export type CollectionLoaderType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
		_moduleLoader: ModuleLoader.ModuleLoaderType,
		_registry: Registry.RegistryType,
		_registerService: ((serviceName: string, service: any) -> ())?,
	},
	{} :: typeof(CollectionLoader)
))

--[=[
	Creates a collection-based service loader.
	@param deps table -- Constructor dependencies.
	@return CollectionLoaderType
]=]
function CollectionLoader.New(deps: {
	logger: Logger.LoggerType,
	moduleLoader: ModuleLoader.ModuleLoaderType,
	registry: Registry.RegistryType,
	registerService: ((serviceName: string, service: any) -> ())?,
}): CollectionLoaderType
	local self = setmetatable({}, CollectionLoader) :: CollectionLoaderType

	self._logger = deps.logger
	self._moduleLoader = deps.moduleLoader
	self._registry = deps.registry
	self._registerService = deps.registerService

	return self
end

--[=[
	Loads and registers a single ModuleScript service.
	@param module ModuleScript -- Module to require.
]=]
function CollectionLoader.loadServiceModule(self: CollectionLoaderType, module: ModuleScript)
	local data = self._moduleLoader:load(module)
	if data then
		if self._registerService then
			self._registerService(module.Name, data)
		else
			self._registry:register(module.Name, data)
		end
	else
		self._logger:warn("Module %s didn't return anything, skipping.", module.Name)
	end
end

--[=[
	Registers all ModuleScripts under a container.
	@param container Instance -- Container to scan.
	@param checkDescendants boolean? -- When true, includes descendants.
]=]
function CollectionLoader.registerServicesIn(
	self: CollectionLoaderType,
	container: Instance,
	checkDescendants: boolean?
)
	self._logger:info("Loading all modules in %s", container.Name)

	if checkDescendants == nil then
		self._logger:debug("Check descendants: %s", if checkDescendants then "true" else "false")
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
	Registers all ModuleScripts tagged with a CollectionService tag.
	@param tag string? -- Tag to search for.
	@param fallbackTag string -- Fallback tag when tag is nil.
]=]
function CollectionLoader.registerTagged(self: CollectionLoaderType, tag: string?, fallbackTag: string)
	self._logger:info("Collecting all instances tagged with %s", tag)

	if tag == nil then
		self._logger:debug("Tag is nil, falling back to default: %s", fallbackTag)
		tag = fallbackTag
	end

	local tagged = collectionService:GetTagged(tag)
	if #tagged <= 0 then
		self._logger:warn("Couldn't find any instances associated with tag %s", tag)
		return
	end

	for _, inst in pairs(tagged) do
		if not inst:IsA("ModuleScript") then
			self._logger:info("%s is not a ModuleScript", inst.Name)
			return
		end

		self:loadServiceModule(inst)
	end
end

return CollectionLoader
