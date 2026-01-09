export type EnvironmentType = "Client" | "Server"
export type NetworkType = "remoteEvent" | "remoteFunction" | "bindableFunction" | "bindableEvent" | "unreliableRemoteEvent"
export type Callback = (...any) -> ...any

export type Binder = (Instance, Callback, EnvironmentType) -> (any)
export type Caller = (Instance, EnvironmentType, { any }) -> ()

export type QueueObject = {
	name: string,
	method: "BindToNetwork" | "DispatchNetwork",
	meta: { any },
	autoDeleteThread: thread,
}

return {}