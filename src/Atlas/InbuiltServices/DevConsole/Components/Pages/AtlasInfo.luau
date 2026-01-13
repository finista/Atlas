local CREATOR_UID = 334108203
local players = game:GetService("Players")

return {
	--[=[
		Initializes the atlas info page UI.
		@param page Instance -- Page root.
		@param controller any -- Page controller.
	]=]
	onLoad = function(page, controller)
		page.Header.CloseBtn.MouseButton1Click:Connect(function()
			controller:SetPage(nil)
		end)

		local thumbnailId =
			players:GetUserThumbnailAsync(CREATOR_UID, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size352x352)
        
        page:WaitForChild("Profile").Image = thumbnailId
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
