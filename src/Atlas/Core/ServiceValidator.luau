--!strict
local Logger = require(script.Parent.Parent.Lib.Logger)

local ServiceValidator = {}
ServiceValidator.__index = ServiceValidator

export type ServiceValidatorType = typeof(setmetatable(
	{} :: {
		_logger: Logger.LoggerType,
	},
	{} :: typeof(ServiceValidator)
))

--[=[
	Creates a service validator.
	@param deps table -- Constructor dependencies.
	@return ServiceValidatorType
]=]
function ServiceValidator.New(deps: { logger: Logger.LoggerType }): ServiceValidatorType
	local self = setmetatable({}, ServiceValidator) :: ServiceValidatorType
	self._logger = deps.logger
	return self
end

--[=[
	Validates a service module shape and required fields.
	@param module any? -- Service module to validate.
	@return boolean -- True when valid.
	@return string? -- Error message when invalid.
]=]
function ServiceValidator.validate(self: ServiceValidatorType, module: any?): (boolean, string?)
	self._logger:log("DEBUG", "Validating module structure", { module = module })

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

	for name, typeName in pairs(fields) do
		if not module[name] then
			return false, `Field or method {name} is missing`
		end

		if typeof(module[name]) ~= typeName then
			return false, `Invalid type for {name}, expected {typeName}, got {typeof(module[name])}`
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

return ServiceValidator
