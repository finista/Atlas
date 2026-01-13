--!strict
local tweenModule = require(script.Parent.Parent.TweenModule)
local logger = require(script.Parent.Parent.Parent.Parent.Lib.Logger):For()

local pagesFolder = script.Parent:WaitForChild("Pages")

local SIZE_TRANSITION_TIME = .3
local PAGE_TRANSITION_TIME = .3
local MENU_TRANSITION_TIME = .2

local Page = {}
Page.__index = Page

export type PageFuncs = {
	onLoad: (page: Frame, controller: any) -> (),
	onOpen: (page: Frame, controller: any) -> (),
	onClose: (page: Frame, controller: any) -> (),
}

export type PageType = typeof(setmetatable(
	{} :: {
		pageFrame: CanvasGroup,
		pages: Frame,
        defaultPage: string,
		currentPage: string,
		loadedPages: { [string]: PageFuncs },
		db: boolean,
		isHidden: boolean,
	},
	{} :: typeof(Page)
))

--[=[
	Switches to a specific page by name.
	@param name string? -- Target page name.
	@param ignoreDebounce boolean? -- Bypass debounce when true.
]=]
function Page.SetPage(self: PageType, name: string?, ignoreDebounce: boolean?)
	if self.currentPage == name then
		logger:debug("Page %s is already open, skipping", name)
		return
	end

    if not name then
        name = self.defaultPage
    end
    assert(name, "")

	local page = self.pages:FindFirstChild(name)
	if not page or not self.loadedPages[name] or not page:IsA("Frame") then
		logger:error("Page %s doesn't exist or is not a Frame", name)
		return
	end

	if self.db and ignoreDebounce ~= true then
		logger:debug("Dropping :SetPage() because debounce is active and ignoreDebounce is not true.")
		return
	end

	logger:debug("Transitioning to page %s", name)
	self.db = true

	if self.currentPage ~= "" then
		local currentPage = self.pages:WaitForChild(self.currentPage) :: Frame
		logger:wrap(`Page {self.currentPage} .onClose()`, function()
			self.loadedPages[self.currentPage].onClose(currentPage, self)
			return true
		end);

		tweenModule.TweenProperty(currentPage, "Position", UDim2.fromOffset(-currentPage.Size.X.Offset, 0), { Duration = PAGE_TRANSITION_TIME })
		task.delay(PAGE_TRANSITION_TIME, function()
			currentPage.Visible = false
		end)
	end

	self.currentPage = name
	
	page.Position = UDim2.fromScale(1, 0)
	page.Visible = true

	logger:wrap(`Page {name} .onOpen()`, function()
		self.loadedPages[name].onOpen(page, self)
		return true
	end)
	tweenModule.TweenProperty(page, "Position", UDim2.fromScale(0, 0), { Duration = PAGE_TRANSITION_TIME })

	tweenModule.TweenProperty(
		self.pageFrame,
		"Size",
		page.Size,
		{ Duration = SIZE_TRANSITION_TIME, EasingStyle = Enum.EasingStyle.Cubic }
	)

	task.wait(math.max(PAGE_TRANSITION_TIME, SIZE_TRANSITION_TIME) + .1)
	self.db = false
end

--[=[
	Loads page modules and binds them to frames.
]=]
function Page.LoadPages(self: PageType)
	logger:debug("Loading debug menu pages")

	for _, page in pairs(pagesFolder:GetChildren()) do
		if not page:IsA("ModuleScript") then
			logger:debug("%s expected to be a ModuleScript, got %s", page.Name, page.ClassName)
			continue
		end

		local pageFrame = self.pages:FindFirstChild(page.Name)
		if not pageFrame then
			logger:warn("Page module %s doesn't correspond to any page", page.Name)
			continue
		end

		logger:wrap(`Load page {page.Name}`, function()
			local result = require(page) :: PageFuncs
			result.onLoad(pageFrame :: Frame, self)
			self.loadedPages[page.Name] = result

			logger:debug("Loaded page %s", page.Name)
			return true
		end)
	end

	logger:debug("Finished loading pages")
end

--[=[
	Shows or hides the menu with transitions.
	@param isHidden boolean -- Whether the menu should be hidden.
]=]
function Page.ToggleHidden(self: PageType, isHidden: boolean)
	if self.db or self.isHidden == isHidden then
		return
	end

	self.db = true
	self.isHidden = isHidden

	if not isHidden then
		self.pageFrame.Visible = true
	end

	local target = if isHidden then 1 else 0
	tweenModule.TweenMany({
		{
			Instance = self.pageFrame,
			Property = "GroupTransparency",
			TargetValue = target,
		},
		{
			Instance = self.pageFrame:WaitForChild("UIStroke"),
			Property = "Transparency",
			TargetValue = target,
		},
	}, { Duration = MENU_TRANSITION_TIME })

	task.wait(MENU_TRANSITION_TIME)

	self.db = false
	if isHidden then
		self.pageFrame.Visible = false
	end
end

--[=[
	Creates a Page controller for the dev console UI.
	@param pageFrame CanvasGroup -- Root frame for the menu.
	@param defaultPage string -- Default page name.
	@return PageType
]=]
function Page.New(pageFrame: CanvasGroup, defaultPage: string): PageType
	local self = setmetatable({}, Page) :: PageType

	self.pageFrame = pageFrame
	self.pages = self.pageFrame:WaitForChild("Pages") :: Frame

    self.defaultPage = defaultPage
	self.currentPage = ""
	self.db = false
	self.isHidden = true
	self.loadedPages = {}

	self.pageFrame.GroupTransparency = 1
    (self.pageFrame:WaitForChild("UIStroke") :: UIStroke).Transparency = 1

	self:LoadPages()
	self:SetPage(defaultPage)

	return self
end

return Page
