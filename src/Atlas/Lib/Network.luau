--!strict

--[[ 
A network manager for client/server.
An easier way to handle event bus and replication by minimizing the needs to manually create remote events.
]]

export type EnvironmentType = "Client" | "Server"
export type NetworkType = "remoteEvent" | "remoteFunction" | "bindableFunction" | "bindableEvent" | "unreliableRemoteEvent"
export type Callback = (...any) -> ...any

export type QueueObject = {
	name: string,
	method: "BindToNetwork" | "DispatchNetwork",
	meta: { any },
	autoDeleteThread: thread,
}

local runService = game:GetService("RunService")
local replicatedStorage = game:GetService("ReplicatedStorage")

local logger = require(script.Parent:WaitForChild("Logger")):For("Atlas.Network")

local NETWORK_TYPE_TO_INSTANCE: { [NetworkType]: string } = {
	remoteEvent = "RemoteEvent",
	remoteFunction = "RemoteFunction",
	bindableFunction = "BindableFunction",
	bindableEvent = "BindableEvent",
	unreliableRemoteEvent = "UnreliableRemoteEvent",
}

local SAME_ENV_ONLY_INSTANCES = { "BindableFunction", "BindableEvent" }
local SERVER_ONLY_NETWORKS: { NetworkType } = { "remoteEvent", "remoteFunction", "unreliableRemoteEvent" }

local constants = {
	NETWORK_QUEUE_LIFETIME = 20,
}

local networkInstance = nil

local network = {}
network.__index = network

export type Network = typeof(setmetatable(
	{} :: {
		queue: { QueueObject },
		environment: EnvironmentType,
		networkFolder: Folder,
		clientFolder: Folder,
		serverFolder: Folder,
		clientDetectorConnection: RBXScriptConnection?,
		serverDetectorConnection: RBXScriptConnection?,
	},
	{} :: typeof(network)
))

--[=[
	Gets or creates the root AtlasNetwork folder in ReplicatedStorage.
	Ensures Client and Server subfolders exist.

	@return Folder -- The root "AtlasNetwork" folder.
]=]
function network.GetOrCreateNetworkFolder()
	if runService:IsClient() then
		return replicatedStorage:WaitForChild("AtlasNetwork")
	end

	if not _G._network_folder_created then
		local networkFolder = Instance.new("Folder")
		local serverFolder = Instance.new("Folder")
		local clientFolder = Instance.new("Folder")

		serverFolder.Name = "Server"
		serverFolder.Parent = networkFolder

		clientFolder.Name = "Client"
		clientFolder.Parent = networkFolder

		networkFolder.Name = "AtlasNetwork"
		networkFolder.Parent = replicatedStorage

		_G._network_folder_created = true
	end

	return replicatedStorage:WaitForChild("AtlasNetwork")
end

--[=[
	Finds an existing network instance by name.

	@param name string -- Name of the network instance to look up.
	@param onFail (() -> ())? -- Optional callback if instance is not found.
	@return Instance? -- The network Instance, or nil if not found.
]=]
function network.GetInstance(self: Network, name: string, onFail: (() -> ())?): Instance?
	for _, env in pairs({ "Client", "Server" }) do
		local folder = self.networkFolder:FindFirstChild(env) :: Folder
		local instance = folder:FindFirstChild(name)
		if not instance then
			continue
		end

		if table.find(SAME_ENV_ONLY_INSTANCES, instance.ClassName) then
			assert(self.environment == env, `Cannot connect to {env} only networks from the {self.environment}.`)
		end

		return instance
	end

	if onFail then
		onFail()
	end

	return nil :: any
end

--[=[
	Binds a callback to a given Instance depending on its type.
	For example, connects to `.Event` or assigns `.OnInvoke`.

	@param instance Instance -- The Instance to bind to.
	@param callback Callback -- The function to run when the instance fires/invokes.
	@param environment EnvironmentType -- Whether binding from Client or Server.
	@return RBXScriptConnection? -- A connection object, if applicable.
]=]
function network.BindInstance(instance: any, callback: Callback, environment: EnvironmentType): RBXScriptConnection?
	local instanceType = instance.ClassName :: string

	-- Dispatch table mapping instance types to their binding logic
	local binders: { [string]: (Instance, Callback, EnvironmentType) -> (any) } = {
		BindableFunction = function(inst, cb)
			assert(not (inst :: BindableFunction).OnInvoke, "BindableFunction can only have one connection.");
			(inst :: BindableFunction).OnInvoke = cb
			return nil
		end,
		BindableEvent = function(inst, cb)
			return (inst :: BindableEvent).Event:Connect(cb)
		end,
		RemoteEvent = function(inst, cb, env)
			if env == "Client" then
				return (inst :: RemoteEvent).OnClientEvent:Connect(cb)
			else
				return (inst :: RemoteEvent).OnServerEvent:Connect(cb)
			end
		end,
		UnreliableRemoteEvent = function(inst, cb, env)
			if env == "Client" then
				return (inst :: UnreliableRemoteEvent).OnClientEvent:Connect(cb)
			else
				return (inst :: UnreliableRemoteEvent).OnServerEvent:Connect(cb)
			end
		end,
		RemoteFunction = function(inst, cb, env)
			if env == "Client" then
				(inst :: RemoteFunction).OnClientInvoke = cb
			else
				(inst :: RemoteFunction).OnServerInvoke = cb
			end
			return nil
		end,
	}

	local binder = binders[instanceType]
	assert(binder, `Unsupported instance type: {instanceType}`)
	return binder(instance, callback, environment)
end

--[=[
	Calls or fires a network Instance depending on its type and environment.

	@param instance Instance -- The Instance to call or fire.
	@param environment EnvironmentType -- Whether calling from Client or Server.
	@param ... any -- Extra arguments to pass.
	@return any? -- Return value if the call yields one, otherwise nil.
]=]
function network.CallInstance(instance: Instance, environment: EnvironmentType, ...: any): any?
	local instanceType = instance.ClassName :: string
	local args = { ... }

	-- Dispatch table for invoking/firing instances
	local callers: { [string]: (Instance, EnvironmentType, { any }) -> () } = {
		BindableFunction = function(inst, _, callArgs)
			return (inst :: BindableFunction):Invoke(unpack(callArgs))
		end,
		BindableEvent = function(inst, _, callArgs)
			(inst :: BindableEvent):Fire(unpack(callArgs))
		end,
		RemoteEvent = function(inst, env, callArgs)
			if env == "Client" then
				(inst :: RemoteEvent):FireServer(unpack(callArgs))
			else
				assert(
					#callArgs > 0
						and (callArgs[1] == "all" or (typeof(callArgs[1]) == "Instance" and callArgs[1]:IsA("Player"))),
					"First argument must be a Player for FireClient"
				)
				local player = table.remove(callArgs, 1) :: any
				if player == "all" then
					(inst :: RemoteEvent):FireAllClients(unpack(callArgs))
					return
				end

				(inst :: RemoteEvent):FireClient(player, unpack(callArgs))
			end
		end,
		UnreliableRemoteEvent = function(inst, env, callArgs)
			if env == "Client" then
				(inst :: UnreliableRemoteEvent):FireServer(unpack(callArgs))
			else
				assert(
					#callArgs > 0
						and (callArgs[1] == "all" or (typeof(callArgs[1]) == "Instance" and callArgs[1]:IsA("Player"))),
					"First argument must be a Player for FireClient"
				)
				local player = table.remove(callArgs, 1) :: any
				if player == "all" then
					(inst :: UnreliableRemoteEvent):FireAllClients(unpack(callArgs))
					return
				end

				(inst :: UnreliableRemoteEvent):FireClient(player, unpack(callArgs))
			end
		end,
		RemoteFunction = function(inst, env, callArgs)
			if env == "Client" then
				return (inst :: RemoteFunction):InvokeServer(unpack(callArgs))
			else
				assert(
					#callArgs > 0 and typeof(callArgs[1]) == "Instance" and callArgs[1]:IsA("Player"),
					"First argument must be a Player for InvokeClient"
				)
				local player = table.remove(callArgs, 1) :: Player
				return (inst :: RemoteFunction):InvokeClient(player, unpack(callArgs))
			end
		end,
	}

	local caller = callers[instanceType]
	assert(caller, `Unsupported instance type for calling: {instanceType}`)
	return caller(instance, environment, args)
end

--[=[
	Registers a new network instance of the given type.

	@param networkType NetworkType -- The type of network (e.g. "remoteEvent").
	@param name string -- The name of the instance.
	@return ()
]=]
function network.RegisterNetwork(self: Network, networkType: NetworkType, name: string)
	local instanceType = NETWORK_TYPE_TO_INSTANCE[networkType :: NetworkType]
	assert(instanceType, `{networkType} is not a valid network type.`)

	local target: Folder

	if self.environment == "Client" then
		assert(not table.find(SERVER_ONLY_NETWORKS, networkType), `{networkType} can only be created on the server.`)
		target = self.clientFolder
	else
		target = self.serverFolder
	end

	if target:FindFirstChild(name) then
		return
	end

	local instance = Instance.new(instanceType)
	instance.Name = name
	instance.Parent = target
end

--[=[
	Binds a callback to a named network.
	If the instance is missing, it is queued until creation.

	@param name string -- The network name to bind to.
	@param callback Callback -- The callback to run when invoked.
	@return RBXScriptConnection? -- Connection if immediately bound, otherwise nil.
]=]
function network.BindToNetwork(self: Network, name: string, callback: Callback): RBXScriptConnection?
	local instance = self:GetInstance(name, function()
		logger:warn("[NETWORK]: Cannot find network %s, added to queue.", name)

		local index = #self.queue + 1
		self.queue[index] = {
			name = name,
			method = "BindToNetwork",
			meta = { callback },
			autoDeleteThread = task.delay(constants.NETWORK_QUEUE_LIFETIME, function()
				self.queue[index] = nil
			end),
		}
	end)

	if instance then
		return self.BindInstance(instance, callback, self.environment)
	end

	return
end

--[=[
	Dispatches (fires/calls) a named network.
	If the instance is missing, it is queued until creation.

	@param name string -- The network name to dispatch to.
	@param ... any? -- Arguments to pass to the network.
	@return any? -- Return value if supported (RemoteFunction, BindableFunction).
]=]
function network.DispatchNetwork(self: Network, name: string, ...: any?): any?
	local args = { ... }
	local instance = self:GetInstance(name, function()
		logger:warn("[NETWORK]: Cannot find network %s, added to queue.", name)

		local index = #self.queue + 1
		self.queue[index] = {
			name = name,
			method = "DispatchNetwork",
			meta = args,
			autoDeleteThread = task.delay(constants.NETWORK_QUEUE_LIFETIME, function()
				self.queue[index] = nil
			end),
		}
	end)

	if instance then
		return self.CallInstance(instance, self.environment, ...)
	end

	return nil
end

--[=[
	Checks the queue for pending binds or dispatches for a given name,
	and resolves them once the instance is available.

	@param name string -- The network name to check against queued items.
	@return ()
]=]
function network.CheckQueue(self: Network, name: string)
	local bindIdx = {}
	local dispatchIdx = {}

	for i = 1, #self.queue do
		local obj = self.queue[i]
		if obj and obj.name == name then
			if obj.method == "BindToNetwork" then
				table.insert(bindIdx, i)
			elseif obj.method == "DispatchNetwork" then
				table.insert(dispatchIdx, i)
			end
		end
	end

	local function process(indices)
		for n = #indices, 1, -1 do
			local i = indices[n]
			local obj = self.queue[i]
			if obj then
				task.cancel(obj.autoDeleteThread)

				self[obj.method](self, obj.name, table.unpack(obj.meta))
				self.queue[i] = nil

				logger:debug("[NETWORK]: Queue resolved: %s(%s, ...)", obj.method, obj.name)
				task.wait(0.05)
			end
		end
	end

	process(bindIdx)
	process(dispatchIdx)

	for index, val in pairs(self.queue) do
		if val == nil then
			table.remove(self.queue, index)
		end
	end
end

--[=[
	Creates or retrieves the singleton Network instance.

	@return Network -- The network manager singleton.
]=]
function network.New(): Network
	if networkInstance then
		return networkInstance
	end

	local self = setmetatable({}, network) :: Network

	self.queue = {}
	self.environment = (runService:IsClient() and "Client") or "Server"

	self.networkFolder = self.GetOrCreateNetworkFolder()

	self.clientFolder = self.networkFolder:FindFirstChild("Client") :: Folder
	self.serverFolder = self.networkFolder:FindFirstChild("Server") :: Folder

	self.clientDetectorConnection = self.clientFolder.ChildAdded:Connect(function(inst)
		self:CheckQueue(inst.Name)
	end)

	self.serverDetectorConnection = self.serverFolder.ChildAdded:Connect(function(inst)
		self:CheckQueue(inst.Name)
	end)

	networkInstance = self
	return self
end

--[=[
	Destroys the network instance, disconnecting events
	and clearing the queue.

	@return ()
]=]
function network.Destroy(self: Network)
	if self.clientDetectorConnection then
		self.clientDetectorConnection:Disconnect()
	end
	if self.serverDetectorConnection then
		self.serverDetectorConnection:Disconnect()
	end
	for _, queueEntry in pairs(self.queue) do
		task.cancel(queueEntry.autoDeleteThread)
	end

	self.queue = {}
	networkInstance = nil :: any
end

return network
