local constants = require(script.Parent.Parent.Parent.Parent.Parent.Config.Constants)

local primitives = script.Parent.Parent:WaitForChild("Primitives")
local button = require(primitives:WaitForChild("Button"))

return {
	--[=[
		Initializes the default page UI.
		@param page Frame -- Page root.
		@param controller any -- Page controller.
	]=]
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

	--[=[
		Called when the page opens.
	]=]
	onOpen = function(...) end,
	--[=[
		Called when the page closes.
	]=]
	onClose = function(...) end,
}
