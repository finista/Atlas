return {
	onLoad = function(page, controller)
		page.Header.CloseBtn.MouseButton1Click:Connect(function()
			controller:SetPage(nil)
		end)
	end,

	onOpen = function(...) end,
	onClose = function(...) end,
}
