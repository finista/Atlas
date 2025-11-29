-- Wrapper for module exports

local lib = script:WaitForChild("Lib")

return {
	Engine = require(script:WaitForChild("Engine")),
	Types = require(script:WaitForChild("Types")),
	Utils = require(script:WaitForChild("Utils")),
	Constants = require(script:WaitForChild("Constants")),
	Networking = require(lib:WaitForChild("Network")),
	Logging = require(lib:WaitForChild("Logger")),
	Schema = require(lib:WaitForChild("Schema"))
}