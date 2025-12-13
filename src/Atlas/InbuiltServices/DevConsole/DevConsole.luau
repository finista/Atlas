local atlas = require(script.Parent.Parent.Parent.Engine).Get()
local lib = script.Parent.Parent.Parent:WaitForChild("Lib")

local logger = require(lib:WaitForChild("Logger")):For()
local network = require(lib:WaitForChild("Network")).New()

local service = {}
service.__index = service
service.Depends = {}

local startTime = os.clock()

function service._hasAccess(self, player: Player)
    return self.env == "Studio" or game.CreatorId == player.UserId
end

function service.Compile(context)
	local self = setmetatable({}, service)

    if context.side ~= "Client" then
        network:RegisterNetwork("remoteEvent", "atlas_dev:ping")
        network:RegisterNetwork("remoteEvent", "atlas_dev:service_action")

        network:RegisterNetwork("remoteFunction", "atlas_dev:get_service_data")
        network:RegisterNetwork("remoteFunction", "atlas_dev:get_atlas_data")
    end

    self.env = context.side
    self.branch = context.env

	return self
end

function service.Start(self)
    if self.env ~= "Client" then
        self.ping_connection = network:BindToNetwork("atlas_dev:ping", function(player, time)
            network:DispatchNetwork("atlas_dev:ping", player, time)
        end)

        self.atlas_data_connection = network:BindToNetwork("atlas_dev:get_atlas_data", function()
            local seconds = os.clock() - startTime

            local hours = math.floor(seconds / 3600)
            local minutes = math.floor((seconds % 3600) / 60)
            local secs = math.floor(seconds % 60)

            return {
                uptime = {
                    hours = hours,
                    minutes = minutes,
                    secs = secs
                };

                state = atlas.phase;
                branch = self.branch;
            }
        end)
    
        self.service_data_connection = network:BindToNetwork("atlas_dev:get_service_data", function(player: Player)
            local result = {
                hasAccess = self:_hasAccess(player),
                services = {},
            }

            for serviceName, data in pairs(atlas._services) do
                table.insert(result.services, {
                    name = serviceName,
                    state = data.state,
                })
            end
    
            return result
        end)

        self.service_action_connnection = network:BindToNetwork(
            "atlas_dev:service_action", 
            function(player: Player, type: string, serviceName: string)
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
    else
        local loader = require(script.Parent:WaitForChild("ConsoleLoader"))
        local player = game:GetService("Players").LocalPlayer
        local console = script.Parent:WaitForChild("AtlasConsole"):Clone()

        loader(console)
        console.Parent = player.PlayerGui
        self.console = console
    end
end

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

function service.OnFail()
    logger:warn("Atlas DevConsole has experienced an issue while loading, check console for more errors")
end

return service
