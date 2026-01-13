local components = script.Parent:WaitForChild("Components")
local primitives = components:WaitForChild("Primitives")

return function(consoleGui: ScreenGui)
    local main = consoleGui:WaitForChild("Main") :: Frame
    local pageController = require(components:WaitForChild("Page")).New(main:WaitForChild("Menu"), "Default")
    
    require(primitives:WaitForChild("MenuButton")).New(main:WaitForChild("MenuButton"), function()
        pageController:ToggleHidden(not pageController.isHidden)
    end);
end
