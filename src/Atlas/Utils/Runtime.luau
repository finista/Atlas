--!strict
local runService = game:GetService("RunService")
local genericTypes = require(script.Parent.Parent.Types.Generic)

local runtimeUtils = {}

--[=[
	Determines the current runtime side (Client/Server/Studio).
	@return genericTypes.Side
]=]
function runtimeUtils.getSide(): genericTypes.Side
    local side = if runService:IsClient() then "Client" else "Server"
	if runService:IsStudio() and side == "Server" then
		side = "Studio"
	end

    return side :: genericTypes.Side
end

return runtimeUtils
