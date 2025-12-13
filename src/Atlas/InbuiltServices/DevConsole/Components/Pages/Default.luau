local constants = require(script.Parent.Parent.Parent.Parent.Parent.Constants)

local primitives = script.Parent.Parent:WaitForChild("Primitives")
local button = require(primitives:WaitForChild("Button"))

return {
	onLoad = function(page: Frame, controller: any)
		(page:WaitForChild("AtlasVersion"):WaitForChild("Version") :: TextLabel).Text = constants.VERSION

		for _, i in pairs(page:GetChildren()) do
			if not i:IsA("ImageButton") then
				continue
			end

			local pageTarget = i:GetAttribute("PageTarget")
			button.New(i, function()
				if not pageTarget or pageTarget == "" then
					return
				end
				controller:SetPage(pageTarget, pageTarget)
			end)
		end
	end,

	onOpen = function(...) end,
	onClose = function(...) end,
}
