local generic = require(script.Parent.Generic)
local logger = require(script.Parent.Logger)

export type AtlasPhase = "Boot" | "Loading" | "Running" | "Stopping" | "Stopped"

export type AtlasConfig = {
	environment: generic.Environment?,
	serviceTag: string?,
	maxLoadTime: number?,
	logLevel: logger.LogLevel?,
}

return {}