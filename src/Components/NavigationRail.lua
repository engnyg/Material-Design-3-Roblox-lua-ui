--[[
	Material 3 Expressive Navigation rail: destinations down the side of
	the screen on mid-sized layouts. Collapsed (96 px) it stacks icon over
	label; expanded (220-360 px) it lays them side by side, like a drawer.
	A menu button at the top switches between the two; an optional FAB sits
	under it.

	local rail = MD3.NavigationRail.new({
		Items = {
			{ Icon = "inbox", Label = "Inbox", Badge = 3 },
			{ Icon = "send", Label = "Outbox" },
			{ Icon = "favorite", Label = "Favorites", Badge = true },
		},
		Selected = 1,
		Menu = true,                         -- the expand / collapse button
		FAB = { Icon = "edit", Text = "Compose", Callback = function() end },
		Parent = screenGui,
	})
	rail.Changed:Connect(function(index) end)
	rail:SetExpanded(true)
]]
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local StateLayer = require(Root.Core.StateLayer)
local Common = require(script.Parent.Common)
local Badge = require(script.Parent.Badge)

local NavigationRail = {}
NavigationRail.__index = NavigationRail

local COLLAPSED = 96 -- md.comp.nav-rail.collapsed.container-width
local EXPANDED = 220 -- md.comp.nav-rail.expanded.container-width-minimum
local ITEM_HEIGHT = 64 -- md.comp.nav-rail.item.container-height (vertical item)
local EXPANDED_ITEM_HEIGHT = 56 -- horizontal item / its active indicator
local INDICATOR = Vector2.new(56, 32) -- vertical item's active indicator
local TOP_SPACE = 44

function NavigationRail.new(props)
	props = props or {}
	local self = setmetatable({}, NavigationRail)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._selected = props.Selected or 1
	self._expanded = props.Expanded == true
	self._modal = props.Modal == true -- expanded over content, with a shadow
	self._entries = {}
	self.Changed = Signal.new()
	self.ExpandedChanged = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3NavigationRail",
		BorderSizePixel = 0,
		Size = UDim2.new(0, if self._expanded then EXPANDED else COLLAPSED, 1, 0),
		Position = props.Position or UDim2.fromScale(0, 0),
		ZIndex = props.ZIndex or 30,
	}
	self.Instance = root
	Create("UIPadding") { PaddingTop = UDim.new(0, TOP_SPACE - 8), Parent = root }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		Padding = UDim.new(0, 4),
		Parent = root,
	}

	-- Header: menu button and FAB.
	-- (Each header button sits in a full-width slot: the root's layout
	-- ignores Position, the slot doesn't.)
	local function slot(name, height, order)
		return Create("Frame") {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, height),
			LayoutOrder = order,
			Parent = root,
		}
	end
	if props.Menu ~= false then
		local menu = Create("TextButton") {
			Name = "MenuButton",
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(48, 48),
			ZIndex = root.ZIndex + 1,
			Parent = slot("MenuSlot", 48, 1),
		}
		Shape.Corner(Shape.Full, menu)
		self._menuButton = menu
		self._menuIcon = Common.Icon(if self._expanded then "menu_open" else "menu", 24, menu, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = menu.ZIndex + 3,
		})
		self._menuLayer = StateLayer.new(menu, Color3.new(1, 1, 1), Shape.Full)
		self._maid:GiveTask(self._menuLayer)
		Common.BindPress(self._maid, menu, self._menuLayer)
		self._maid:GiveTask(menu.Activated:Connect(function()
			self:SetExpanded(not self._expanded)
		end))
	end
	if props.FAB then
		local spec = props.FAB
		local fab = Create("TextButton") {
			Name = "FAB",
			AutoButtonColor = false,
			Text = "",
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(56, 56),
			ZIndex = root.ZIndex + 1,
			Parent = slot("FABSlot", 56, 2),
		}
		Shape.Corner(Shape.Large, fab)
		local content = Create("Frame") {
			Name = "Content",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = fab.ZIndex + 3,
			Parent = fab,
		}
		self._fabPadding = Create("UIPadding") { PaddingLeft = UDim.new(0, 16), Parent = content }
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 12),
			Parent = content,
		}
		self._fabContent = content
		self._fab = fab
		self._fabIcon = Common.Icon(spec.Icon or "edit", 24, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
		self._fabLabel = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Text = spec.Text or "",
			LayoutOrder = 2,
			ZIndex = content.ZIndex,
			Parent = content,
		}
		Typography.Apply(self._fabLabel, "TitleMedium")
		self._fabLayer = StateLayer.new(fab, Color3.new(1, 1, 1), Shape.Large)
		self._maid:GiveTask(self._fabLayer)
		Common.BindPress(self._maid, fab, self._fabLayer)
		self.FABActivated = Signal.new()
		self._maid:GiveTask(fab.Activated:Connect(function()
			self.FABActivated:Fire()
			if spec.Callback then
				task.spawn(spec.Callback)
			end
		end))
		-- A little air between the header and the destinations.
		Create("Frame") { Name = "Gap", BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 12), LayoutOrder = 3, Parent = root }
	end

	for index, item in props.Items or {} do
		self:_buildItem(index, item)
	end

	self:_layout(true)
	self:_render(true)
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render(true)
	end))
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function NavigationRail:_buildItem(index: number, item)
	local root = self.Instance
	local button = Create("TextButton") {
		Name = item.Label or ("Item" .. index),
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, ITEM_HEIGHT),
		LayoutOrder = 10 + index,
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	local indicator = Create("Frame") {
		Name = "Indicator",
		BorderSizePixel = 0,
		ZIndex = button.ZIndex,
		Parent = button,
	}
	Shape.Corner(Shape.Full, indicator)
	local layer = StateLayer.new(indicator, Color3.new(1, 1, 1), Shape.Full)
	self._maid:GiveTask(layer)
	Common.BindPress(self._maid, button, layer, { Surface = indicator })

	local icon = Common.Icon(item.Icon, 24, button, { ZIndex = button.ZIndex + 3 })
	local badge = nil
	if item.Badge ~= nil then
		badge = Badge.new({ Parent = icon, Value = if item.Badge == true then nil else item.Badge, Theme = self._theme })
	end
	local label = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		Text = item.Label or "",
		ZIndex = button.ZIndex + 3,
		Parent = button,
	}
	self._maid:GiveTask(button.Activated:Connect(function()
		self:SetSelected(index)
	end))
	table.insert(self._entries, { Button = button, Indicator = indicator, Layer = layer, Icon = icon, Label = label, Badge = badge })
end

-- Places every item's parts for the collapsed or expanded layout.
function NavigationRail:_layout(instant: boolean)
	local expanded = self._expanded
	local width = if expanded then EXPANDED else COLLAPSED
	Common.Set(self.Instance, { Size = UDim2.new(0, width, 1, 0) }, instant, Motion.Emphasized(Motion.Duration.Medium2))

	-- Header: centered when collapsed, 20 px in when expanded.
	local headerX = if expanded then 20 else (COLLAPSED - 56) / 2
	if self._menuButton then
		self._menuButton.Position = UDim2.fromOffset(headerX + 4, 0)
		Common.SetIcon(self._menuIcon, if expanded then "menu_open" else "menu")
	end
	if self._fab then
		-- Collapsed: a 56 px FAB. Expanded: an extended FAB with its label.
		local fab = self._fab
		self._fabLabel.Visible = expanded
		fab.Position = UDim2.fromOffset(headerX, 0)
		fab.Size = UDim2.fromOffset(if expanded then 0 else 56, 56)
		fab.AutomaticSize = if expanded then Enum.AutomaticSize.X else Enum.AutomaticSize.None
		self._fabContent.Size = if expanded then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 1)
		self._fabContent.AutomaticSize = if expanded then Enum.AutomaticSize.X else Enum.AutomaticSize.None
		self._fabPadding.PaddingRight = UDim.new(0, if expanded then 20 else 0)
	end

	for _, entry in self._entries do
		local button, indicator, icon, label = entry.Button, entry.Indicator, entry.Icon, entry.Label
		if expanded then
			button.Size = UDim2.new(1, 0, 0, EXPANDED_ITEM_HEIGHT)
			indicator.AnchorPoint = Vector2.new(0, 0.5)
			indicator.Position = UDim2.new(0, 20, 0.5, 0)
			indicator.Size = UDim2.new(1, -40, 0, EXPANDED_ITEM_HEIGHT)
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 36, 0.5, 0)
			label.AnchorPoint = Vector2.new(0, 0.5)
			label.Position = UDim2.new(0, 36 + 24 + 8, 0.5, 0)
			label.Size = UDim2.new(1, -(36 + 24 + 8 + 28), 0, 20)
			label.TextXAlignment = Enum.TextXAlignment.Left
			Typography.Apply(label, "LabelLarge")
		else
			button.Size = UDim2.new(1, 0, 0, ITEM_HEIGHT)
			indicator.AnchorPoint = Vector2.new(0.5, 0)
			indicator.Position = UDim2.new(0.5, 0, 0, 6)
			indicator.Size = UDim2.fromOffset(INDICATOR.X, INDICATOR.Y)
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.new(0.5, 0, 0, 6 + INDICATOR.Y / 2)
			label.AnchorPoint = Vector2.new(0.5, 0)
			label.Position = UDim2.new(0.5, 0, 0, 6 + INDICATOR.Y + 4)
			label.Size = UDim2.new(1, -8, 0, 16)
			label.TextXAlignment = Enum.TextXAlignment.Center
			Typography.Apply(label, "LabelMedium")
		end
	end
	self:_render(true)
end

function NavigationRail:_render(instant: boolean)
	local c = self._theme.Colors
	self.Instance.BackgroundColor3 = if self._expanded and self._modal then c.SurfaceContainer else c.Surface
	if self._menuIcon then
		Common.SetIconColor(self._menuIcon, c.OnSurfaceVariant)
		self._menuLayer:SetColor(c.OnSurfaceVariant)
	end
	if self._fab then
		self._fab.BackgroundColor3 = c.PrimaryContainer
		Common.SetIconColor(self._fabIcon, c.OnPrimaryContainer)
		self._fabLabel.TextColor3 = c.OnPrimaryContainer
		self._fabLayer:SetColor(c.OnPrimaryContainer)
	end
	for index, entry in self._entries do
		local active = index == self._selected
		-- md.comp.nav-rail.item.*: the label is secondary-colored when active
		-- (collapsed); expanded items read like drawer items.
		local iconColor = if active then c.OnSecondaryContainer else c.OnSurfaceVariant
		local labelColor
		if active then
			labelColor = if self._expanded then c.OnSecondaryContainer else c.Secondary
		else
			labelColor = c.OnSurfaceVariant
		end
		Common.Set(entry.Indicator, {
			BackgroundColor3 = c.SecondaryContainer,
			BackgroundTransparency = if active then 0 else 1,
		}, instant)
		Common.SetIconColor(entry.Icon, iconColor)
		entry.Label.TextColor3 = labelColor
		entry.Layer:SetColor(c.OnSurface)
	end
end

function NavigationRail:SetSelected(index: number)
	if index == self._selected or not self._entries[index] then
		return
	end
	self._selected = index
	self:_render(false)
	self.Changed:Fire(index)
end

function NavigationRail:GetSelected(): number
	return self._selected
end

function NavigationRail:SetExpanded(expanded: boolean)
	if self._expanded == expanded then
		return
	end
	self._expanded = expanded
	self:_layout(false)
	self.ExpandedChanged:Fire(expanded)
end

function NavigationRail:SetBadge(index: number, value)
	local entry = self._entries[index]
	if not entry then
		return
	end
	if value == nil then
		if entry.Badge then
			entry.Badge:Destroy()
			entry.Badge = nil
		end
	else
		entry.Badge = entry.Badge or Badge.new({ Parent = entry.Icon, Theme = self._theme })
		entry.Badge:SetValue(if value == true then nil else value)
	end
end

function NavigationRail:SetTheme(theme)
	self._theme = theme
	self:_render(true)
end

function NavigationRail:Destroy()
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.ExpandedChanged:DisconnectAll()
	if self.FABActivated then
		self.FABActivated:DisconnectAll()
	end
	self.Instance:Destroy()
end

return NavigationRail
