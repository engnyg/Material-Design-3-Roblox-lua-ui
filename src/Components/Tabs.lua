--[[
	Material 3 Tabs. "Primary" tabs sit under a top app bar (the indicator
	hugs the label, rounded on top); "Secondary" tabs split content within a
	page (full-width 2 px indicator). The indicator slides between tabs.

	local tabs = MD3.Tabs.new({
		Tabs = { { Text = "Video", Icon = "videocam" }, { Text = "Photos" }, { Text = "Audio", Badge = 3 } },
		Variant = "Primary",       -- or "Secondary"
		Scrollable = false,        -- true: tabs keep their width and scroll
		Selected = 1,
		Parent = frame,
	})
	tabs.Changed:Connect(function(index) end)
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

local Tabs = {}
Tabs.__index = Tabs

local HEIGHT = 48
local HEIGHT_WITH_ICON = 64 -- primary tabs with icon and label

function Tabs.new(props)
	props = props or {}
	local self = setmetatable({}, Tabs)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._primary = props.Variant ~= "Secondary"
	self._scrollable = props.Scrollable == true
	self._selected = props.Selected or 1
	self._entries = {}
	self.Changed = Signal.new()

	local specs = props.Tabs or {}
	local stacked = false
	for _, spec in specs do
		if self._primary and spec.Icon and spec.Text then
			stacked = true
		end
	end
	local height = if stacked then HEIGHT_WITH_ICON else HEIGHT

	local root = Create("Frame") {
		Name = props.Name or "MD3Tabs",
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = props.Size or UDim2.new(1, 0, 0, height),
		LayoutOrder = props.LayoutOrder or 0,
	}
	self.Instance = root

	local divider = Create("Frame") {
		Name = "Divider",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	self._divider = divider

	-- The strip holds the tabs side by side; the indicator lives in a
	-- Folder inside it so the strip's UIListLayout leaves it alone.
	local strip
	if self._scrollable then
		local scroller = Create("ScrollingFrame") {
			Name = "Scroller",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			CanvasSize = UDim2.new(0, 0, 0, 0),
			CanvasPosition = Vector2.new(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.X,
			ScrollingDirection = Enum.ScrollingDirection.X,
			ScrollBarThickness = 0,
			Parent = root,
		}
		strip = Create("Frame") {
			Name = "Strip",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			Parent = scroller,
		}
		Create("UIPadding") { PaddingLeft = UDim.new(0, 52), PaddingRight = UDim.new(0, 52), Parent = strip }
	else
		strip = Create("Frame") {
			Name = "Strip",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = root,
		}
	end
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		Parent = strip,
	}
	self._strip = strip

	-- Primary: 3 px tall with rounded top corners, made by drawing a 6 px
	-- pill whose lower half the root clips off.
	local indicator = Create("Frame") {
		Name = "Indicator",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, if self._primary then 3 else 0),
		Size = UDim2.new(0, 0, 0, if self._primary then 6 else 2),
		ZIndex = root.ZIndex + 2,
		Parent = Create("Folder") { Name = "Overlay", Parent = strip },
	}
	if self._primary then
		Shape.Corner(UDim.new(0, 3), indicator)
	end
	self._indicator = indicator

	for index, spec in specs do
		self:_buildTab(index, spec, #specs, stacked)
	end

	self:_render(true)
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render(false)
	end))
	-- Tabs move when the bar resizes (or the scroller's content grows).
	self._maid:GiveTask(strip:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_placeIndicator(true)
	end))

	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function Tabs:_buildTab(index: number, spec, count: number, stacked: boolean)
	local strip = self._strip
	local tab = Create("TextButton") {
		Name = spec.Text or ("Tab" .. index),
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = if self._scrollable then UDim2.fromScale(0, 1) else UDim2.new(1 / math.max(count, 1), 0, 1, 0),
		AutomaticSize = if self._scrollable then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		LayoutOrder = index,
		Parent = strip,
	}
	if self._scrollable then
		Create("UIPadding") { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), Parent = tab }
	end

	-- Content: icon and label, stacked (primary with both) or side by side.
	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		ZIndex = tab.ZIndex + 3,
		Parent = tab,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = if stacked then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, if stacked then 2 else 8),
		Parent = content,
	}

	local entry = { Tab = tab, Content = content }
	if spec.Icon then
		entry.Icon = Common.Icon(spec.Icon, 24, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
		if spec.Badge ~= nil then
			entry.Badge = Badge.new({ Parent = entry.Icon, Value = if spec.Badge == true then nil else spec.Badge, Theme = self._theme })
		end
	end
	if spec.Text then
		entry.Label = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			Text = spec.Text,
			LayoutOrder = 2,
			ZIndex = content.ZIndex,
			Parent = content,
		}
		Typography.Apply(entry.Label, "TitleSmall")
		if spec.Badge ~= nil and not spec.Icon then
			entry.Badge = Badge.new({ Parent = content, Value = if spec.Badge == true then nil else spec.Badge, Theme = self._theme })
			entry.Badge.Instance.LayoutOrder = 3
		end
	end

	entry.Layer = StateLayer.new(tab, Color3.new(1, 1, 1))
	self._maid:GiveTask(entry.Layer)
	Common.BindPress(self._maid, tab, entry.Layer)
	self._maid:GiveTask(tab.Activated:Connect(function()
		self:SetSelected(index)
	end))
	table.insert(self._entries, entry)
end

-- Moves the indicator under the selected tab. Positions are fractions of
-- the strip (UIScale-proof): primary spans the tab's content (at least
-- 24 px), secondary the whole tab.
function Tabs:_placeIndicator(instant: boolean)
	local entry = self._entries[self._selected]
	local strip, indicator = self._strip, self._indicator
	if not entry then
		indicator.Visible = false
		return
	end
	indicator.Visible = true
	local stripPos, stripSize = strip.AbsolutePosition, strip.AbsoluteSize
	if stripSize.X <= 0 then
		return
	end
	local target = if self._primary then entry.Content else entry.Tab
	local x, width = target.AbsolutePosition.X - stripPos.X, target.AbsoluteSize.X
	if self._primary and width < 24 then
		x -= (24 - width) / 2
		width = 24
	end
	local goal = {
		Position = UDim2.new(x / stripSize.X, 0, 1, if self._primary then 3 else 0),
		Size = UDim2.new(width / stripSize.X, 0, 0, if self._primary then 6 else 2),
	}
	if instant then
		indicator.Position = goal.Position
		indicator.Size = goal.Size
	else
		Motion.Animate(indicator, goal, Motion.Spring.FastSpatial)
	end
end

function Tabs:_render(instant: boolean)
	local c = self._theme.Colors
	self.Instance.BackgroundColor3 = c.Surface
	self._divider.BackgroundColor3 = c.SurfaceVariant
	self._indicator.BackgroundColor3 = c.Primary
	for index, entry in self._entries do
		local active = index == self._selected
		local color
		if self._primary then
			color = if active then c.Primary else c.OnSurfaceVariant
		else
			color = if active then c.OnSurface else c.OnSurfaceVariant
		end
		if entry.Label then
			Common.Set(entry.Label, { TextColor3 = color }, instant)
		end
		Common.SetIconColor(entry.Icon, color)
		entry.Layer:SetColor(color)
	end
	self:_placeIndicator(instant)
end

function Tabs:SetSelected(index: number)
	if index == self._selected or not self._entries[index] then
		return
	end
	self._selected = index
	self:_render(false)
	self.Changed:Fire(index)
end

function Tabs:GetSelected(): number
	return self._selected
end

-- Sets a tab's badge: a number / text, true for a dot, nil to remove it.
function Tabs:SetBadge(index: number, value)
	local entry = self._entries[index]
	if not entry then
		return
	end
	if value == nil then
		if entry.Badge then
			entry.Badge:Destroy()
			entry.Badge = nil
		end
		return
	end
	if not entry.Badge then
		entry.Badge = Badge.new({ Parent = entry.Icon or entry.Content, Theme = self._theme })
		if not entry.Icon then
			entry.Badge.Instance.LayoutOrder = 3
		end
	end
	entry.Badge:SetValue(if value == true then nil else value)
end

function Tabs:SetTheme(theme)
	self._theme = theme
	self:_render(false)
end

function Tabs:Destroy()
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Instance:Destroy()
end

return Tabs
