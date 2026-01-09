export type LogLevel = "DEBUG" | "INFO" | "WARNING" | "ERROR" | "CRITICAL"
export type Sink = (level: LogLevel, message: string, context: { [string]: any }?) -> ()

return {}