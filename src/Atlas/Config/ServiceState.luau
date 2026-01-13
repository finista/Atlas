local ServiceState = {}

ServiceState.Registered = "registered"
ServiceState.Loading = "loading"
ServiceState.Ready = "ready"
ServiceState.Starting = "starting"
ServiceState.Running = "running"
ServiceState.Failed = "failed"
ServiceState.Stopped = "stopped"
ServiceState.Stopping = "stopping"

return ServiceState
