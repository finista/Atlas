local network = require(script.Parent.Parent.Parent.Parent.Parent.Lib.Network).New()

local pingIcons = {
    good = "rbxassetid://121050548517596",
    medium = "rbxassetid://82623395563553",
    bad = "rbxassetid://123449457429503",
}

--[=[
	Binds UI updates to ping network events.
	@param pingText TextLabel -- Label to update with ping.
	@param image ImageLabel -- Icon to update based on ping.
]=]
return function(pingText: TextLabel, image: ImageLabel)
    network:BindToNetwork("atlas_dev:ping", function(startTime)
        local rrt = (os.clock() - startTime) * 1000 -- ms
        pingText.Text = `{math.floor(rrt)} ms`
        
        if rrt < 100 then
            image.Image = pingIcons.good
        elseif rrt > 100 and rrt < 250 then
            image.Image = pingIcons.medium
        else
            image.Image = pingIcons.bad
        end
    end)

    task.spawn(function()
        while task.wait(5) do
            network:DispatchNetwork("atlas_dev:ping", os.clock())
        end
    end)
end
