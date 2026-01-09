local generic = require(script.Parent.Generic)

export type ServiceState = "registered" | "loading" | "ready" | "starting" | "running" | "failed" | "stopped" | "stopping"

export type ServiceCompileContext = {
	atlas: any,
	serviceName: string,

	side: generic.Side,
	env: generic.Environment,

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