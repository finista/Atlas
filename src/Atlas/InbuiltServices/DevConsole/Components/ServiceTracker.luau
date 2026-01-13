local TextService = game:GetService("TextService")
local network = require(script.Parent.Parent.Parent.Parent.Lib.Network).New()

local button = require(script.Parent.Primitives.Button)
local pingTracker = require(script.Parent.Primitives.PingTracker)

local stateColorMap = {
	running = Color3.fromRGB(85, 255, 127),
	ready = Color3.fromRGB(85, 255, 127),
	failed = Color3.fromRGB(255, 0, 0),
	starting = Color3.fromRGB(255, 255, 127),
	loading = Color3.fromRGB(255, 255, 127),
	registered = Color3.fromRGB(68, 68, 68),
	stopped = Color3.fromRGB(255, 0, 0),
	stopping = Color3.fromRGB(255, 255, 127),
}


--[=[
	Autosizes a label based on its text width.
	@param label TextLabel -- Label to resize.
	@param paddingX number? -- Horizontal padding.
]=]
local function autosizeX(label: TextLabel, paddingX: number?)
	paddingX = paddingX or 8
    
	local textSize =
    TextService:GetTextSize(label.Text, label.TextSize, label.Font, Vector2.new(math.huge, label.AbsoluteSize.Y))
    
	label.Size = UDim2.fromOffset(textSize.X + (paddingX or 0) * 2, label.AbsoluteSize.Y)
end

--[=[
	Creates a service tracker page controller.
	@param atlasDataNetwork string -- Network name for atlas data.
	@param atlasServiceNetwork string -- Network name for service data.
	@param serviceActionNetwork string -- Network name for service actions.
	@return table
]=]
return function(atlasDataNetwork: string, atlasServiceNetwork: string, serviceActionNetwork: string)
    local isOpen = false
    local displayedServices: { [string]: {
        state: string,
        frame: any,
    } } = {}

	--[=[
		Fetches and updates server stats UI.
		@param page Instance -- Page root.
	]=]
    local function updateServerStats(page)
		local serverData = network:DispatchNetwork(atlasDataNetwork)
		if not serverData then
			return
		end

		page:WaitForChild("ServerUptime").Text =
			`{serverData.uptime.hours}h {serverData.uptime.minutes}m {serverData.uptime.secs}s`
		page:WaitForChild("Branch").Text = serverData.branch
		page:WaitForChild("AtlasPhase").Text = serverData.state
	end

	--[=[
		Fetches and updates service list UI.
		@param page Instance -- Page root.
	]=]
	local function updateServices(page)
		local servicesRoot = page:WaitForChild("Services")
		local serviceTemplate = servicesRoot:WaitForChild("ServiceTemplate")
		local serviceList = servicesRoot:WaitForChild("ServiceList")
		local header = servicesRoot:WaitForChild("Header")

		local payload = network:DispatchNetwork(atlasServiceNetwork)
		if not payload or not payload.services then
			return
		end

		local services = payload.services
		local hasAccess = payload.hasAccess

		local exists = {}

		--[=[
			Determines whether action buttons should be shown.
			@param state string -- Service state.
			@return boolean
		]=]
		local function shouldShowActions(state: string): boolean
			local _states = {
				stopped = true,
				running = true,
			}

			return (_states[state] or false) and hasAccess
		end

		--[=[
			Updates a service row UI to match state.
			@param frame Instance -- Service row frame.
			@param state string -- Service state.
		]=]
		local function updateFrame(frame, state)
			frame.ServiceState.Text = state
			frame.ServiceState.BackgroundColor3 = stateColorMap[state]
			frame.Actions.Visible = shouldShowActions(state)

			autosizeX(frame.ServiceState, 2)
		end

		for _, service in pairs(services) do
			local name = service.name
			local state = service.state

			exists[name] = true
			if name == "DevConsole" then
				continue
			end

			local data = displayedServices[name]
			if data then
				if data.state ~= state then
					data.state = state
					updateFrame(data.frame, state)
				end
			else
				local frame = serviceTemplate:Clone()
				frame.ServiceName.Text = name

				updateFrame(frame, state)

				frame.Visible = true
				frame.Parent = serviceList

				button.New(frame.Actions.Restart, function()
					network:DispatchNetwork(serviceActionNetwork, "restart", name)
				end)

				button.New(frame.Actions.Stop, function()
					network:DispatchNetwork(serviceActionNetwork, "toggle", name)
				end)

				displayedServices[name] = {
					state = state,
					frame = frame,
				}
			end
		end

		for name, data in pairs(displayedServices) do
			if not exists[name] then
				data.frame:Destroy()
				displayedServices[name] = nil
			end
		end

		header.Text = `Services ({#services}):`
	end

	return {
		--[=[
			Initializes the page content and handlers.
			@param page Instance -- Page root.
			@param controller any -- Page controller.
		]=]
		onLoad = function(page, controller)
			page.Header.CloseBtn.MouseButton1Click:Connect(function()
				controller:SetPage(nil)
			end)

			pingTracker(page:WaitForChild("Ping"), page:WaitForChild("PingIcon"))
		end,

		--[=[
			Starts periodic updates when the page opens.
			@param page Instance -- Page root.
		]=]
		onOpen = function(page)
			isOpen = true

			task.spawn(function()
				while isOpen and task.wait(1) do
					updateServerStats(page)
					updateServices(page)
				end
			end)
		end,

		--[=[
			Stops periodic updates when the page closes.
		]=]
		onClose = function()
			isOpen = false
		end,
	}
end
