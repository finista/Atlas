local AtlasTypes = require(script:WaitForChild("Atlas"))
local GenericTypes = require(script:WaitForChild("Generic"))
local LoggerTypes = require(script:WaitForChild("Logger"))
local NetworkTypes = require(script:WaitForChild("Network"))
local ServiceTypes = require(script:WaitForChild("Service"))

export type AtlasPhase = AtlasTypes.AtlasPhase
export type AtlasConfig = AtlasTypes.AtlasConfig

export type Environment = GenericTypes.Environment
export type Side = GenericTypes.Side

export type LogLevel = LoggerTypes.LogLevel

export type EnvironmentType = NetworkTypes.EnvironmentType
export type NetworkType = NetworkTypes.NetworkType
export type Callback = NetworkTypes.Callback
export type Binder = NetworkTypes.Binder
export type Caller = NetworkTypes.Caller
export type QueueObject = NetworkTypes.QueueObject

export type ServiceState = ServiceTypes.ServiceState
export type ServiceCompileContext = ServiceTypes.ServiceCompileContext
export type ServiceModule = ServiceTypes.ServiceModule
export type Service = ServiceTypes.Service

return {}
