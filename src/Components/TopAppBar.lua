--[[
	Material 3 (Expressive) Top App Bar.

	local bar = MD3.TopAppBar.new({
		Title = "Settings",
		Subtitle = "Account",                 -- optional
		Variant = "Small",                    -- see below
		NavigationIcon = "arrow_back",        -- Material icon name or image
		Actions = { { Icon = "search", OnActivated = function() end } },
		Parent = screen,
	})
	bar:BindScroll(scrollingFrame)          -- collapse / tint while scrolling

	Variants:
		"Small"           64 px, title next to the navigation icon
		"CenterAligned"   64 px, title centered
		"MediumFlexible"  112 px (136 with a subtitle): a big title under the
		                  icons that collapses into the small bar on scroll
		"LargeFlexible"   120 px (152 with a subtitle), even bigger title
		"Search"          a search field in the bar (Placeholder, Suggestions:
		                  see MD3.Search; bar.Search is that Search)

	Scrolled content turns the bar SurfaceContainer
	(md.comp.app-bar.on-scroll-container-color).
]]
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Motion = require(Root.Core.Motion)
local IconButton = require(script.Parent.IconButton)
local Search = require(script.Parent.Search)

local TopAppBar = {}
TopAppBar.__index = TopAppBar

local BAR = 64 -- md.comp.app-bar.small.container-height
local BUTTON = 48
-- md.comp.app-bar.<medium|large>-flexible.*: expanded height (with a
-- subtitle), title / subtitle type.
local FLEXIBLE = {
	MediumFlexible = { height = 112, withSubtitle = 136, title = "HeadlineMedium", subtitle = "LabelLarge", titleHeight = 36 },
	LargeFlexible = { height = 120, withSubtitle = 152, title = "DisplaySmall", subtitle = "TitleMedium", titleHeight = 44 },
}

function TopAppBar.new(props)
	props = props or {}
	local self = setmetatable({}, TopAppBar)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._actionButtons = {}
	self._variant = props.Variant or "Small"
	self._flexible = FLEXIBLE[self._variant]
	self._collapse = 0
	self._scrolled = false

	local hasSubtitle = props.Subtitle ~= nil and props.Subtitle ~= ""
	local expanded = if self._flexible
		then (if hasSubtitle then self._flexible.withSubtitle else self._flexible.height)
		else BAR
	self._expanded = expanded

	local root = Create("Frame") {
		Name = props.Name or "MD3TopAppBar",
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, expanded),
		LayoutOrder = props.LayoutOrder or 0,
	}
	self.Instance = root

	-- The 64 px row: [nav] title / search ... [actions]
	local top = Create("Frame") {
		Name = "Top",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, BAR),
		Parent = root,
	}
	local left = 4
	if props.NavigationIcon then
		self._navButton = IconButton.new({
			Icon = props.NavigationIcon,
			Theme = self._theme,
			Parent = top,
		})
		self._navButton.Instance.AnchorPoint = Vector2.new(0, 0.5)
		self._navButton.Instance.Position = UDim2.new(0, 8, 0.5, 0) -- 4 px edge + the 48 px target's margin
		if props.OnNavigate then
			self._navButton.Activated:Connect(props.OnNavigate)
		end
		left = 4 + BUTTON
	else
		left = 16
	end

	local actions = Create("Frame") {
		Name = "Actions",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(0, BUTTON),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = top,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = actions,
	}
	for i, action in ipairs(props.Actions or {}) do
		-- Each 40 px button in a 48 px target.
		local slot = Create("Frame") {
			Name = "Action" .. i,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(BUTTON, BUTTON),
			LayoutOrder = i,
			Parent = actions,
		}
		local btn = IconButton.new({ Icon = action.Icon, Theme = self._theme, Parent = slot })
		btn.Instance.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Instance.Position = UDim2.fromScale(0.5, 0.5)
		if action.OnActivated then
			btn.Activated:Connect(action.OnActivated)
		end
		table.insert(self._actionButtons, btn)
	end
	local right = 4 + BUTTON * #(props.Actions or {}) + (if #(props.Actions or {}) > 0 then 0 else 12)

	if self._variant == "Search" then
		self.Search = Search.new({
			Theme = self._theme,
			Placeholder = props.Placeholder or "Search",
			Suggestions = props.Suggestions,
			Size = UDim2.new(1, -(left + right + 8), 0, 56),
			Parent = top,
		})
		self.Search.Instance.AnchorPoint = Vector2.new(0, 0.5)
		self.Search.Instance.Position = UDim2.new(0, left + 4, 0.5, 0)
	else
		-- Small title (also what a flexible bar collapses into).
		local centered = self._variant == "CenterAligned"
		local inset = if centered then math.max(left, right) else 0
		local titleBox = Create("Frame") {
			Name = "TitleBox",
			BackgroundTransparency = 1,
			Position = UDim2.new(0, if centered then inset else left, 0, 0),
			Size = UDim2.new(1, if centered then -2 * inset else -(left + right), 1, 0),
			Parent = top,
		}
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalAlignment = if centered then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left,
			Parent = titleBox,
		}
		local align = if centered then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
		self._title = Create("TextLabel") {
			Name = "Title",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 28),
			Text = props.Title or "",
			TextXAlignment = align,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 1,
			Parent = titleBox,
		}
		Typography.Apply(self._title, "TitleLarge")
		if hasSubtitle then
			self._subtitle = Create("TextLabel") {
				Name = "Subtitle",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 16),
				Text = props.Subtitle,
				TextXAlignment = align,
				TextTruncate = Enum.TextTruncate.AtEnd,
				LayoutOrder = 2,
				Parent = titleBox,
			}
			Typography.Apply(self._subtitle, "LabelMedium")
		end
		self._titleBox = titleBox
	end

	-- Flexible bars: the big title (and subtitle) under the top row.
	if self._flexible then
		local spec = self._flexible
		local big = Create("Frame") {
			Name = "Expanded",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 16, 1, -(if hasSubtitle then 16 else 20)),
			Size = UDim2.new(1, -32, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = root,
		}
		Create("UIListLayout") { SortOrder = Enum.SortOrder.LayoutOrder, Parent = big }
		self._bigTitle = Create("TextLabel") {
			Name = "Title",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, spec.titleHeight),
			Text = props.Title or "",
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 1,
			Parent = big,
		}
		Typography.Apply(self._bigTitle, spec.title)
		if hasSubtitle then
			self._bigSubtitle = Create("TextLabel") {
				Name = "Subtitle",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 24),
				Text = props.Subtitle,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				LayoutOrder = 2,
				Parent = big,
			}
			Typography.Apply(self._bigSubtitle, spec.subtitle)
		end
		self._big = big
	end

	self:_applyTheme()
	self:_applyCollapse()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if props.Parent then
		root.Parent = props.Parent
	end

	return self
end

function TopAppBar:_applyTheme()
	local c = self._theme.Colors
	-- md.comp.app-bar.container-color / on-scroll-container-color
	self.Instance.BackgroundColor3 = if self._scrolled then c.SurfaceContainer else c.Surface
	for _, label in { self._title, self._bigTitle } do
		label.TextColor3 = c.OnSurface
	end
	for _, label in { self._subtitle, self._bigSubtitle } do
		label.TextColor3 = c.OnSurfaceVariant
	end
end

-- 0 = expanded, 1 = collapsed into the small bar.
function TopAppBar:_applyCollapse()
	if not self._flexible then
		return
	end
	local t = self._collapse
	self.Instance.Size = UDim2.new(1, 0, 0, self._expanded - (self._expanded - BAR) * t)
	-- The big title fades out as the bar shrinks; the small one fades in
	-- once it's nearly gone.
	local bigFade = math.clamp(t * 1.6, 0, 1)
	local smallFade = 1 - math.clamp((t - 0.6) / 0.4, 0, 1)
	self._bigTitle.TextTransparency = bigFade
	if self._bigSubtitle then
		self._bigSubtitle.TextTransparency = bigFade
	end
	if self._title then
		self._title.TextTransparency = smallFade
	end
	if self._subtitle then
		self._subtitle.TextTransparency = smallFade
	end
end

-- Collapses a flexible bar: 0 (expanded) .. 1 (small bar).
function TopAppBar:SetCollapse(fraction: number)
	self._collapse = math.clamp(fraction, 0, 1)
	self:_applyCollapse()
end

-- Marks content as scrolled under the bar (the container color changes).
function TopAppBar:SetScrolled(scrolled: boolean)
	if self._scrolled == scrolled then
		return
	end
	self._scrolled = scrolled
	local c = self._theme.Colors
	TweenService:Create(self.Instance, Motion.Standard(Motion.Duration.Short4), {
		BackgroundColor3 = if scrolled then c.SurfaceContainer else c.Surface,
	}):Play()
end

-- Follows a ScrollingFrame: a flexible bar collapses over the first
-- (expanded - 64) px of scrolling, and any bar tints once content scrolls
-- under it. Returns the connection.
function TopAppBar:BindScroll(scroller: ScrollingFrame)
	local function update()
		local y = scroller.CanvasPosition.Y
		if self._flexible then
			self:SetCollapse(y / (self._expanded - BAR))
		end
		self:SetScrolled(y > 0)
	end
	local connection = scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(update)
	self._maid:GiveTask(connection)
	update()
	return connection
end

function TopAppBar:SetTitle(text: string)
	for _, label in { self._title, self._bigTitle } do
		label.Text = text
	end
end

function TopAppBar:SetSubtitle(text: string)
	for _, label in { self._subtitle, self._bigSubtitle } do
		label.Text = text
	end
end

function TopAppBar:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
	if self._navButton then
		self._navButton:SetTheme(theme)
	end
	for _, btn in self._actionButtons do
		btn:SetTheme(theme)
	end
	if self.Search then
		self.Search:SetTheme(theme)
	end
end

function TopAppBar:Destroy()
	self._maid:Destroy()
	if self._navButton then
		self._navButton:Destroy()
	end
	for _, btn in self._actionButtons do
		btn:Destroy()
	end
	if self.Search then
		self.Search:Destroy()
	end
	self.Instance:Destroy()
end

return TopAppBar
