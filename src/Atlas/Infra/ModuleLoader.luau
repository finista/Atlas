--!strict
local Logger = require(script.Parent.Parent.Lib.Logger)

local ModuleLoader = {}
ModuleLoader.__index = ModuleLoader

export type ModuleLoaderType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
	},
	{} :: typeof(ModuleLoader)
))

--[=[
	Creates a module loader.
	@param deps table -- Constructor dependencies.
	@return ModuleLoaderType
]=]
function ModuleLoader.New(deps: { logger: any }): ModuleLoaderType
	local self = setmetatable({}, ModuleLoader) :: ModuleLoaderType
	self._logger = deps.logger
	return self
end

--[=[
	Requires a ModuleScript and returns its result.
	@param module ModuleScript -- Module to require.
	@return any? -- Returned module value.
]=]
function ModuleLoader.load(self: ModuleLoaderType, module: ModuleScript): any?
	self._logger:debug("Processing ModuleScript %s", module.Name)
	local _, result = self._logger:wrap(`Load module {module.Name}`, function()
		return require(module) :: any?
	end)

	return result
end

return ModuleLoader
