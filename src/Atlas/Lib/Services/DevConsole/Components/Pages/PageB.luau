return {
    onLoad = function(page: any, controller: any)
        (page.Header:WaitForChild("CloseBtn") :: ImageButton).MouseButton1Click:Connect(function()
            controller:SetPage(nil)
        end)
    end,
    onOpen = function() end,
    onClose = function() end
}