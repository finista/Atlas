--!strict
local tweenModule = require(script.Parent.Parent.Parent:WaitForChild("TweenModule"))

local MenuButton = {}
MenuButton.__index = MenuButton

export type ClassType = typeof(setmetatable(
	{} :: {
		selectionSizes: { [string]: UDim2 },
		buttonSizes: { [string]: UDim2 },
		button: Frame,
		selection: Frame,
		detector: ImageButton,
        onClick: () -> (),
	},
	{} :: typeof(MenuButton)
))

--[=[
	Creates a menu button wrapper with hover/click transitions.
	@param button Frame -- Target button frame.
	@param onClick () -> () -- Click callback.
	@return ClassType
]=]
function MenuButton.New(button: Frame, onClick: () -> ())
	local self = setmetatable({}, MenuButton) :: ClassType

	self.selectionSizes = {
		normal = UDim2.fromScale(0.83, 0.83),
		selected = UDim2.fromScale(0.89, 0.89),
	}

	self.buttonSizes = {
		normal = UDim2.fromOffset(50, 50),
		click = UDim2.fromOffset(45, 45),
	}

	self.button = button
	self.selection = button:WaitForChild("Selection") :: Frame
	self.detector = button:WaitForChild("Detector") :: ImageButton
    self.onClick = onClick

    self.detector.MouseEnter:Connect(function()
        tweenModule.TweenMany(
            {
                {
                    Instance = self.selection,
                    Property = "Size",
                    TargetValue = self.selectionSizes.selected
                },
                {
                    Instance = self.selection,
                    Property = "Transparency",
                    TargetValue = 0
                },
            }, 
            { 
                Duration = .15,
                EasingStyle = Enum.EasingStyle.Cubic,
                EasingDirection = Enum.EasingDirection.Out
            }
        )
    end)

    self.detector.MouseLeave:Connect(function()
        tweenModule.TweenMany(
            {
                {
                    Instance = self.selection,
                    Property = "Size",
                    TargetValue = self.selectionSizes.normal
                },
                {
                    Instance = self.selection,
                    Property = "Transparency",
                    TargetValue = 1
                },
                {
                    Instance = button,
                    Property = "Size",
                    TargetValue = self.buttonSizes.normal
                }
            }, 
            { 
                Duration = .25,
                EasingStyle = Enum.EasingStyle.Cubic,
                EasingDirection = Enum.EasingDirection.Out
            }
        )
    end)

    self.detector.MouseButton1Down:Connect(function()
        tweenModule.TweenProperty(
            button, "Size", self.buttonSizes.click,
            { 
                Duration = .25,
                EasingStyle = Enum.EasingStyle.Cubic,
                EasingDirection = Enum.EasingDirection.Out
            }
        )
    end)

    self.detector.MouseButton1Up:Connect(function()
        tweenModule.TweenProperty(
            button, "Size", self.buttonSizes.normal,
            { 
                Duration = .25,
                EasingStyle = Enum.EasingStyle.Cubic,
                EasingDirection = Enum.EasingDirection.Out
            }
        )
    end)

    self.detector.MouseButton1Click:Connect(function(...)
        self.onClick(...)
    end)

	return self
end

return MenuButton
