local atlas = require(script.Parent.Parent.Parent.Runtime.Engine).Get()
local lib = script.Parent.Parent.Parent:WaitForChild("Lib")

local logger = require(lib:WaitForChild("Logger")):For()
local network = require(lib:WaitForChild("Network")).New()

local service = {}
service.__index = service
service.Depends = {}

local startTime = os.clock()

--[=[
	Checks whether a player can access the dev console.
	@param player Player -- Target player.
	@return boolean
]=]
function service._hasAccess(self, player: Player)
	return self.env == "Studio" or game.CreatorId == player.UserId
end

--[=[
	Initializes service state and registers networks.
	@param context any -- Service compile context.
	@return any -- Service instance.
]=]
function service.Compile(context)
	local self = setmetatable({}, service)

	self.env = context.side
	self.branch = context.env
	self.network_prefix = if context.side ~= "Client" then "atlas_dev" else "atlas_dev_local"

	if context.side ~= "Client" then
		network:RegisterNetwork("remoteFunction", "atlas_dev:get_service_data")
		network:RegisterNetwork("remoteFunction", "atlas_dev:get_atlas_data")

		network:RegisterNetwork("remoteEvent", "atlas_dev:ping")
		network:RegisterNetwork("remoteEvent", "atlas_dev:service_action")
    else
		network:RegisterNetwork("bindableFunction", "atlas_dev_local:get_service_data")
		network:RegisterNetwork("bindableFunction", "atlas_dev_local:get_atlas_data")

		network:RegisterNetwork("bindableEvent", "atlas_dev_local:service_action")
    end

	return self
end

--[=[
	Starts the dev console service.
]=]
function service.Start(self)
	if self.env ~= "Client" then
		self.ping_connection = network:BindToNetwork("atlas_dev:ping", function(player, time)
			network:DispatchNetwork("atlas_dev:ping", player, time)
		end)
	else
		local loader = require(script.Parent:WaitForChild("ConsoleLoader"))
		local player = game:GetService("Players").LocalPlayer
		local console = script.Parent:WaitForChild("AtlasConsole"):Clone()

		loader(console)
		console.Parent = player.PlayerGui
		self.console = console
	end

	self.atlas_data_connection = network:BindToNetwork(`{self.network_prefix}:get_atlas_data`, function()
		local seconds = os.clock() - startTime

		local hours = math.floor(seconds / 3600)
		local minutes = math.floor((seconds % 3600) / 60)
		local secs = math.floor(seconds % 60)

		return {
			uptime = {
				hours = hours,
				minutes = minutes,
				secs = secs,
			},

			state = atlas:getState(),
			branch = self.branch,
		}
	end)

	self.service_data_connection = network:BindToNetwork(
		`{self.network_prefix}:get_service_data`,
		function(player: Player)
			local result = {
				hasAccess = if self.env == "Client" then true else self:_hasAccess(player),
				services = {},
			}

			for serviceName, data in pairs(atlas._services) do
				table.insert(result.services, {
					name = serviceName,
					state = data.state,
				})
			end

			return result
		end
	)

	self.service_action_connnection = network:BindToNetwork(
		`{self.network_prefix}:service_action`,
		function(player: Player, type: string, serviceName: string)
			if typeof(player) == "string" and self.env == "Client" then
				serviceName = type
				type = player
				player = game:GetService("Players").LocalPlayer
			end

			if not self:_hasAccess(player) then
				return
			end

			local serviceData = atlas._services[serviceName]
			if not service then
				return
			end

			if type == "toggle" then
				if serviceData.state == "running" then
					atlas:stopService(serviceName, false)
				elseif serviceData.state == "stopped" then
					atlas:startService(serviceName)
				end
			elseif type == "restart" then
				atlas:restartService(serviceName, true)
			end
		end
	)
end

--[=[
	Stops the dev console service and disconnects events.
]=]
function service.Stop(self)
	if self.console then
		self.console:Destroy()
	end

	if self.ping_connection then
		self.ping_connection:Disconnect()
	end

	if self.atlas_data_connection then
		self.atlas_data_connection:Disconnect()
	end

	if self.service_data_connection then
		self.service_data_connection:Disconnect()
	end

	if self.service_action_connnection then
		self.service_action_connnection:Disconnect()
	end
end

--[=[
	Handles compile failures for the dev console service.
]=]
function service.OnFail()
	logger:warn("Atlas DevConsole has experienced an issue while loading, check console for more errors")
end

return service
