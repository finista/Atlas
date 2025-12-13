local CREATOR_UID = 334108203
local players = game:GetService("Players")

return {
	onLoad = function(page, controller)
		page.Header.CloseBtn.MouseButton1Click:Connect(function()
			controller:SetPage(nil)
		end)

		local thumbnailId =
			players:GetUserThumbnailAsync(CREATOR_UID, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size352x352)
        
        page:WaitForChild("Profile").Image = thumbnailId
	end,

	onOpen = function(...) end,
	onClose = function(...) end,
}
