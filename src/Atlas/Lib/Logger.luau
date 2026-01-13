--!strict
--[[
    Logger Module
    A utility module used for better logging and log formatting
]]

local types = require(script.Parent.Parent.Types.Logger)
local defaults = require(script.Parent.Parent.Config.Defaults)
local serializationUtils = require(script.Parent.Parent.Utils.Serialization)

local Logger = {}
Logger.__index = Logger

-- Log levels
local levels: { [types.LogLevel | string]: number } = {
	DEBUG = 1,
	INFO = 2,
	WARNING = 3,
	ERROR = 4,
	CRITICAL = 5,
}

local registry: { [string]: any } = {}
local sinks: {  } = {}

local globalLevel: types.LogLevel = defaults.LOG_LEVEL

--[=[
	Formats a context table into a log suffix string.
	@param ctx { [string]: any }? -- Optional context values.
	@return string
]=]
local function formatContext(ctx: { [string]: any }?): string
	if not ctx then
		return ""
	end
	local parts = {}
	for k, v in pairs(ctx) do
		table.insert(parts, string.format("%s=%s", tostring(k), serializationUtils.serializeImpl(v)))
	end
	return " | " .. table.concat(parts, " ")
end

-- default sink (console)
--[=[
	Emits logs to the default console sink.
	@param level LogLevel -- Log severity level.
	@param msg string -- Formatted log message.
	@param context { [string]: any }? -- Optional context values.
]=]
local function defaultSink(level: types.LogLevel, msg: string, context: { [string]: any }?)
	local line = string.format("[%s] %s %s", level, msg, formatContext(context))
	if level == "ERROR" or level == "CRITICAL" or level == "WARNING" then
		warn(line)
	else
		print(line)
	end
end
table.insert(sinks, defaultSink)

export type LoggerType = typeof(setmetatable(
	{} :: {
		name: string,
		level: types.LogLevel,
	},
	{} :: typeof(Logger)
))

--[=[
    Creates or fetches a logger instance for the provided name.
    @param name string -- Unique identifier for the logger instance
    @return LoggerType
]=]
function Logger:For(name: string?): LoggerType
	if not name then
		name = debug.info(2, "s")
	end
	assert(name, "")

	if registry[name] then
		return registry[name]
	end

	local inst = setmetatable({}, Logger) :: LoggerType

	inst.name = name
	inst.level = globalLevel
	registry[name] = inst

	return inst
end

--[=[
    Updates the minimum level this logger emits.
    @param level LogLevel -- Threshold level for outgoing messages
]=]
function Logger.setLevel(self: LoggerType, level: types.LogLevel)
	self.level = level
end

--[=[
    Retrieves the currently configured level for this logger.
    @return LogLevel
]=]
function Logger.getLevel(self: LoggerType): types.LogLevel
	return self.level
end

--[=[
    Sets the global logging level and applies it to every logger instance.
    @param level LogLevel -- Threshold shared across all loggers
]=]
function Logger.setGlobalLevel(_: LoggerType, level: types.LogLevel)
	if not levels[level] then
		error(`{level} is not a valid log level.`)
	end

	globalLevel = level
	for _, logger in pairs(registry) do
		logger.level = level
	end
end

--[=[
    Emits a log message if the provided level meets the logger threshold.
    @param level LogLevel -- Severity for the message
    @param msg string -- Log message body
    @param context { [string]: any }? -- Optional structured context values
]=]
function Logger._log(self: LoggerType, level: types.LogLevel, msg: string, context: { [string]: any }?, bypassLogLevel: boolean?)
	if bypassLogLevel ~= true and levels[level] < levels[self.level] then
		return
	end
	local prefix = string.format("[%s]", self.name)
	for _, sink in ipairs(sinks) do
		sink(level, prefix .. " " .. msg, context)
	end
end

--[=[
    Logs a formatted debug message.
    @param msg string -- Message template passed to string.format
    @param ... any -- Format arguments
]=]
function Logger.debug(self: LoggerType, msg: string, ...: any)
	if levels["DEBUG"] >= levels[self.level] then
		self:_log("DEBUG", string.format(msg, ...))
	end
end

--[=[
    Logs a formatted info message.
    @param msg string -- Message template passed to string.format
    @param ... any -- Format arguments
]=]
function Logger.info(self: LoggerType, msg: string, ...: any)
	if levels["INFO"] >= levels[self.level] then
		self:_log("INFO", string.format(msg, ...))
	end
end

--[=[
    Logs a formatted warning message.
    @param msg string -- Message template passed to string.format
    @param ... any -- Format arguments
]=]
function Logger.warn(self: LoggerType, msg: string, ...: any)
	if levels["WARNING"] >= levels[self.level] then
		self:_log("WARNING", string.format(msg, ...))
	end
end

--[=[
    Logs a formatted error message.
    @param msg string -- Message template passed to string.format
    @param ... any -- Format arguments
]=]
function Logger.error(self: LoggerType, msg: string, ...: any)
	if levels["ERROR"] >= levels[self.level] then
		self:_log("ERROR", string.format(msg, ...))
	end
end

--[=[
    Logs a formatted critical message.
    @param msg string -- Message template passed to string.format
    @param ... any -- Format arguments
]=]
function Logger.critical(self: LoggerType, msg: string, ...: any)
	if levels["CRITICAL"] >= levels[self.level] then
		self:_log("CRITICAL", string.format(msg, ...))
	end
end

--[=[
    Logs a message with explicit level and optional context payload.
    @param level LogLevel -- Severity for the message
    @param msg string -- Message to emit
    @param context { [string]: any }? -- Optional structured context values
]=]
function Logger.log(self: LoggerType, level: types.LogLevel, msg: string, context: { [string]: any }?, bypassLogLevel: boolean?)
	self:_log(level, msg, context, bypassLogLevel)
end

--[=[
    Adds a sink that receives every emitted message.
    @param fn (LogLevel, string, { [string]: any }?) -> () -- Sink callback
]=]
function Logger.addSink(_: LoggerType, fn: (types.LogLevel, string, { [string]: any }?) -> ())
	table.insert(sinks, fn)
end

--[=[
    Removes all registered sinks.
]=]
function Logger.clearSinks(_: LoggerType)
	table.clear(sinks)
end

--[=[
    Measures execution time of a function and logs the result.
    @param label string -- Name used in the emitted log message
    @param fn () -> any -- Callback to profile
    @return any -- Result of the callback when successful
]=]
function Logger.time(self: LoggerType, label: string, fn: () -> any): (any?, number)
	local start = os.clock()
	local ok, result = pcall(fn)
	local elapsed = (os.clock() - start) * 1000
	if ok then
		self:info("%s took %.2f ms", label, elapsed)
		return result, elapsed
	else
		self:error("%s failed after %.2f ms: %s", label, elapsed, result)
		error(result)
	end
end

--[=[
    Wraps a function call and logs failures.
    @param label string -- Description of the wrapped operation
    @param fn () -> any? -- Callback to execute
    @return (boolean, any) -- (true, any) when succeeds and (false, string) when fails
]=]
function Logger.wrap(self: LoggerType, label: string, fn: () -> any?): (boolean, any)
	local ok, result = pcall(fn)
	if not ok then
		self:error("%s failed: %s", label, result)
		return false, result
	end
	return true, result
end

--[=[
    Logs an exception and its traceback.
    @param err any -- Error value
    @param traceback string? -- Optional precomputed traceback
]=]
function Logger.exception(self: LoggerType, err: any, traceback: string?)
	self:error("Exception: %s %s", tostring(err), traceback or debug.traceback())
end

--[=[
    Flushes buffered sinks. Currently a placeholder for future async sinks.
]=]
function Logger.flush(_: LoggerType)
	-- in Roblox, no buffered sinks, so this is a placeholder
end

--[=[
    Retrieves a logger by name without creating a new one.
    @param name string -- Identifier for the logger
    @return any -- Registered logger instance or nil
]=]
function Logger.get(_: LoggerType, name: string): any
	return registry[name]
end

--[=[
    Lists all registered logger instances.
    @return { any }
]=]
function Logger.list(_: LoggerType): { any }
	local arr = {}
	for _, logger in pairs(registry) do
		table.insert(arr, logger)
	end
	return arr
end

--[=[
    Clears all loggers and sinks, effectively resetting the module state.
]=]
function Logger.shutdown(_: LoggerType)
	registry = {}
	sinks = {}
end

return Logger
