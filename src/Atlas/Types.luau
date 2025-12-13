local logger = require(script.Parent.Lib.Logger)

export type AtlasPhase = "Boot" | "Loading" | "Running" | "Stopping" | "Stopped"
export type ServiceState = "registered" | "loading" | "ready" | "starting" | "running" | "failed" | "stopped" | "stopping"
export type Environment = "dev" | "prod"
export type Side = "Client" | "Server" | "Studio"

export type AtlasConfig = {
	environment: Environment?,
	serviceTag: string?,
	maxLoadTime: number?,
	logLevel: logger.LogLevel?,
}

export type ServiceCompileContext = {
	atlas: any,
	serviceName: string,

	side: Side,
	env: Environment,

	startTime: number,
	logger: any,
	network: any,

	getService: (name: string) -> any?,
	hasService: (name: string) -> boolean,
}

export type ServiceModule = {
	Depends: { string }?,
	Compile: (ServiceCompileContext) -> (),
	Start: (...any) -> (),
	Stop: (...any) -> (),
	OnFail: () -> (),
}

export type Service = {
	state: ServiceState,
	warnedSlow: boolean,
	funcs: ServiceModule,
	startTime: number?,
}

return {}
