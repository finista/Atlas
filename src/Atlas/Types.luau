export type AtlasPhase = "Boot" | "Loading" | "Running" | "Stopping" | "Stopped"
export type ServiceState = "registered" | "loading" | "ready" | "running" | "failed" | "stopped"
export type Environment = "dev" | "prod"
export type Side = "Client" | "Server" | "Studio"

export type AtlasConfig = {
	environment: Environment?,
	serviceTag: string?,
	maxLoadTime: number?,
}

export type ServiceModule = {
    Depends: { string }?,
    Compile: (...any) -> (),
    OnStart: (...any) -> (),
    OnStop: (...any) -> (),
    OnFail: (...any) -> (),
}

export type Service = {
	state: ServiceState,
	warnedSlow: boolean,
	funcs: ServiceModule,
	startTime: number?,
}

return {}