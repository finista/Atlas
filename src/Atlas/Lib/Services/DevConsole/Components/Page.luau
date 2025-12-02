--!strict
local tweenModule = require(script.Parent.Parent.TweenModule)
local logger = require(script.Parent.Parent.Parent.Parent.Logger):For()

local pagesFolder = script.Parent:WaitForChild("Pages")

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
		transition: Frame,
		pages: Frame,
        defaultPage: string,
		currentPage: string,
		loadedPages: { [string]: PageFuncs },
		db: boolean,
		isHidden: boolean,
	},
	{} :: typeof(Page)
))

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

	if self.db and not ignoreDebounce then
		logger:debug("Dropping :SetPage() because debounce is active and ignoreDebounce is not true.")
		return
	end

	logger:debug("Transitioning to page %s", name)
	self.db = true

	tweenModule.TweenProperty(self.transition, "BackgroundTransparency", 0, { Duration = 0.1 })
	task.wait(0.1)

	if self.currentPage ~= "" then
		logger:wrap(`Page {self.currentPage} .onClose()`, function()
			self.loadedPages[self.currentPage].onClose(self.pages:WaitForChild(self.currentPage) :: Frame, self)
			return true
		end);
		(self.pages:WaitForChild(self.currentPage) :: Frame).Visible = false
	end

	page.Visible = true
	logger:wrap(`Page {name} .onOpen()`, function()
		self.loadedPages[name].onOpen(page, self)
		return true
	end)

	self.currentPage = name

	tweenModule.TweenProperty(
		self.pageFrame,
		"Size",
		page.Size,
		{ Duration = 0.2, EasingStyle = Enum.EasingStyle.Cubic }
	)

	tweenModule.TweenProperty(self.transition, "BackgroundTransparency", 1, { Duration = 0.1 })
	task.wait(0.8)

	self.db = false
end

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

function Page.ToggleHidden(self: PageType, isHidden: boolean)
	if self.isHidden == isHidden then
		return
	end

	self.isHidden = isHidden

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
	}, { Duration = 0.1 })
end

function Page.New(pageFrame: CanvasGroup, defaultPage: string): PageType
	local self = setmetatable({}, Page) :: PageType

	self.pageFrame = pageFrame
	self.transition = self.pageFrame:WaitForChild("_Transition") :: Frame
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
