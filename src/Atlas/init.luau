local lib = script:WaitForChild("Lib")
local inbuiltServices = script:WaitForChild("InbuiltServices")
local runtime = script:WaitForChild("Runtime")
local config = script:WaitForChild("Config")

return {
	Engine = require(runtime:WaitForChild("Engine")),
	Types = require(script:WaitForChild("Types")),
	Constants = require(config:WaitForChild("Constants")),
	Defaults = require(config:WaitForChild("Defaults")),
	Networking = require(lib:WaitForChild("Network")),
	Logging = require(lib:WaitForChild("Logger")),
	InbuiltServices = require(inbuiltServices:WaitForChild("index")),
	Lib = lib
}