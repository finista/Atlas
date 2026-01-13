--!strict
local tweenModule = require(script.Parent.Parent.Parent:WaitForChild("TweenModule"))

local Button = {}
Button.__index = Button

export type ButtonType = typeof(setmetatable(
	{} :: {
		button: ImageButton,
		disabled: boolean,
		clickable: boolean,
		onClick: () -> (),
	},
	{} :: typeof(Button)
))

--[=[
	Sets the disabled state for the button wrapper.
	@param disabled boolean -- Whether the button is disabled.
]=]
function Button.SetDisabled(self: ButtonType, disabled: boolean)
	self.disabled = disabled
end

--[=[
	Creates a button wrapper with hover/click behavior.
	@param button ImageButton -- Target button instance.
	@param onClick () -> () -- Click callback.
	@return ButtonType
]=]
function Button.New(button: ImageButton, onClick: () -> ())
	local self = setmetatable({}, Button) :: ButtonType

	self.button = button
	self.disabled = false
    self.onClick = onClick

    self.button.MouseButton1Click:Connect(function(...)
        if self.disabled then
            return
        end

        self.onClick(...)
    end)

	self.button.MouseEnter:Connect(function()
		if self.disabled then
			return
		end

		tweenModule.TweenProperty(self.button, "BackgroundTransparency", 0.75, { Duration = 0.1 })
	end)

	self.button.MouseLeave:Connect(function()
		tweenModule.TweenProperty(self.button, "BackgroundTransparency", 1, { Duration = 0.1 })
	end)

	return self
end

return Button
