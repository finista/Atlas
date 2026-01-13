--!strict
local Scheduler = {}
Scheduler.__index = Scheduler

export type SchedulerType = typeof(setmetatable({}, Scheduler))

--[=[
	Creates a scheduler adapter over task APIs.
	@return SchedulerType
]=]
function Scheduler.New()
	local self = setmetatable({}, Scheduler)
	return self
end

--[=[
	Defers a callback to run on the task scheduler.
	@param fn () -> () -- Callback to defer.
]=]
function Scheduler:defer(fn: () -> ())
	task.defer(fn)
end

--[=[
	Schedules a callback after a delay.
	@param seconds number -- Delay duration in seconds.
	@param fn () -> () -- Callback to run.
	@return thread -- Task thread handle.
]=]
function Scheduler:delay(seconds: number, fn: () -> ()): thread
	return task.delay(seconds, fn)
end

--[=[
	Cancels a scheduled task thread.
	@param threadObj thread -- Thread handle to cancel.
]=]
function Scheduler:cancel(threadObj: thread)
	task.cancel(threadObj)
end

--[=[
	Yields the current thread.
	@param seconds number? -- Optional duration to wait.
	@return number -- Elapsed time.
]=]
function Scheduler:wait(seconds: number?): number
	return task.wait(seconds)
end

--[=[
	Creates a BindableEvent instance.
	@return BindableEvent
]=]
function Scheduler:createEvent(): BindableEvent
	return Instance.new("BindableEvent")
end

--[=[
	Returns the current os.clock time.
	@return number
]=]
function Scheduler:now(): number
	return os.clock()
end

--[=[
	Returns the current tick() time.
	@return number
]=]
function Scheduler:tick(): number
	return tick()
end

return Scheduler
