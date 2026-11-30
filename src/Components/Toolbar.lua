--[[
	Material 3 Expressive Toolbars: actions for the current page.
	"Docked": full width, 64 px, flush with the bottom of the screen (the
	successor of the bottom app bar). "Floating": a pill that floats over
	content, horizontal or vertical, optionally paired with a FAB.
	"Standard" colors are surface ones; "Vibrant" uses the primary container.

	local bar = MD3.Toolbar.new({
		Type = "Floating",          -- or "Docked"
		Color = "Vibrant",          -- or "Standard"
		Vertical = false,
		Items = {
			{ Icon = "format_bold", Toggle = true },
			{ Icon = "format_italic", Toggle = true, Selected = true },
			{ Icon = "undo", Callback = function() end },
		},
		FAB = { Icon = "add", Callback = function() end },   -- floating only
		Parent = screenGui,
	})
	bar.Activated:Connect(function(index, item) end)
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Elevation = require(Root.Core.Elevation)
local StateLayer = require(Root.Core.StateLayer)
local Common = require(script.Parent.Common)

local Toolbar = {}
Toolbar.__index = Toolbar

local HEIGHT = 64 -- md.comp.toolbar.*.container-height
local BUTTON = 48
local FAB_SIZE = 56

local function colorsFor(theme, vibrant: boolean)
	local c = theme.Colors
	if vibrant then
		return {
			container = c.PrimaryContainer,
			icon = c.OnPrimaryContainer,
			selectedContainer = c.SurfaceContainer,
			selectedIcon = c.OnSurface,
			fab = c.TertiaryContainer,
			onFab = c.OnTertiaryContainer,
		}
	end
	return {
		container = c.SurfaceContainer,
		icon = c.OnSurfaceVariant,
		selectedContainer = c.SecondaryContainer,
		selectedIcon = c.OnSecondaryContainer,
		fab = c.PrimaryContainer,
		onFab = c.OnPrimaryContainer,
	}
end

function Toolbar.new(props)
	props = props or {}
	local self = setmetatable({}, Toolbar)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._floating = props.Type ~= "Docked"
	self._vibrant = props.Color == "Vibrant"
	self._vertical = self._floating and props.Vertical == true
	self._entries = {}
	self.Activated = Signal.new()

	local root
	local bar
	if self._floating then
		-- Root: the bar plus the optional FAB beside it.
		root = Create("Frame") {
			Name = props.Name or "MD3Toolbar",
			BackgroundTransparency = 1,
			AnchorPoint = props.AnchorPoint or (if self._vertical then Vector2.new(1, 0.5) else Vector2.new(0.5, 1)),
			Position = props.Position or (if self._vertical then UDim2.new(1, -24, 0.5, 0) else UDim2.new(0.5, 0, 1, -16)),
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			ZIndex = props.ZIndex or 40,
		}
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = if self._vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			Parent = root,
		}
		-- The bar sits in a slot so its shadow stays out of the root's layout.
		local slot = Create("Frame") {
			Name = "BarSlot",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			LayoutOrder = 1,
			Parent = root,
		}
		bar = Create("Frame") {
			Name = "Bar",
			BorderSizePixel = 0,
			Size = if self._vertical then UDim2.fromOffset(HEIGHT, 0) else UDim2.fromOffset(0, HEIGHT),
			AutomaticSize = if self._vertical then Enum.AutomaticSize.Y else Enum.AutomaticSize.X,
			ZIndex = root.ZIndex,
			Parent = slot,
		}
		Shape.Corner(Shape.Full, bar)
		Create("UIPadding") {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
			Parent = bar,
		}
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = if self._vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			Parent = bar,
		}
	else
		root = Create("Frame") {
			Name = props.Name or "MD3Toolbar",
			BorderSizePixel = 0,
			AnchorPoint = props.AnchorPoint or Vector2.new(0, 1),
			Position = props.Position or UDim2.fromScale(0, 1),
			Size = props.Size or UDim2.new(1, 0, 0, HEIGHT),
			ZIndex = props.ZIndex or 40,
		}
		Create("UIPadding") { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), Parent = root }
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			HorizontalFlex = Enum.UIFlexAlignment.SpaceEvenly,
			Padding = UDim.new(0, 4),
			Parent = root,
		}
		bar = root
	end
	self.Instance = root
	self._bar = bar

	for index, item in props.Items or {} do
		self:_buildItem(index, item)
	end

	if self._floating and props.FAB then
		self:_buildFab(props.FAB)
	end

	self:_render()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render()
	end))
	if props.Parent then
		root.Parent = props.Parent
		self:_applyElevation()
	end
	return self
end

function Toolbar:_buildItem(index: number, item)
	local bar = self._bar
	local button = Create("TextButton") {
		Name = item.Text or item.Icon or ("Item" .. index),
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(if item.Text then 0 else BUTTON, BUTTON),
		AutomaticSize = if item.Text then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		LayoutOrder = index,
		ZIndex = bar.ZIndex + 1,
		Parent = bar,
	}
	Shape.Corner(Shape.Full, button)
	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = if item.Text then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 1),
		AutomaticSize = if item.Text then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		ZIndex = button.ZIndex + 3,
		Parent = button,
	}
	if item.Text then
		Create("UIPadding") { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), Parent = content }
	end
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		Parent = content,
	}
	local entry = { Button = button, Item = item, Selected = item.Selected == true }
	if item.Icon then
		entry.Icon = Common.Icon(item.Icon, 24, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
	end
	if item.Text then
		entry.Label = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Text = item.Text,
			LayoutOrder = 2,
			ZIndex = content.ZIndex,
			Parent = content,
		}
		Typography.Apply(entry.Label, "LabelLarge")
	end
	entry.Layer = StateLayer.new(button, Color3.new(1, 1, 1), Shape.Full)
	self._maid:GiveTask(entry.Layer)
	Common.BindPress(self._maid, button, entry.Layer, {
		Disabled = function()
			return item.Disabled == true
		end,
	})
	self._maid:GiveTask(button.Activated:Connect(function()
		if item.Disabled then
			return
		end
		if item.Toggle then
			entry.Selected = not entry.Selected
			self:_render()
		end
		self.Activated:Fire(index, item, entry.Selected)
		if item.Callback then
			task.spawn(item.Callback, entry.Selected)
		end
	end))
	self._entries[index] = entry
end

function Toolbar:_buildFab(spec)
	local slot = Create("Frame") {
		Name = "FABSlot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(FAB_SIZE, FAB_SIZE),
		LayoutOrder = 2,
		Parent = self.Instance,
	}
	local fab = Create("TextButton") {
		Name = "FAB",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = self.Instance.ZIndex,
		Parent = slot,
	}
	Shape.Corner(Shape.Large, fab)
	self._fab = fab
	self._fabIcon = Common.Icon(spec.Icon or "add", 24, fab, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = fab.ZIndex + 3,
	})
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
end

function Toolbar:_applyElevation()
	local shadow = self._theme.Colors.Shadow
	if self._floating then
		Elevation.Apply(self._bar, 3, shadow, Shape.Full)
		if self._fab then
			Elevation.Apply(self._fab, 3, shadow, Shape.Large)
		end
	end
end

function Toolbar:_render()
	local colors = colorsFor(self._theme, self._vibrant)
	self._bar.BackgroundColor3 = colors.container
	for _, entry in self._entries do
		local selected = entry.Selected
		local fade = if entry.Item.Disabled then 0.62 else 0
		local color = if selected then colors.selectedIcon else colors.icon
		Common.Set(entry.Button, {
			BackgroundColor3 = colors.selectedContainer,
			BackgroundTransparency = if selected then 0 else 1,
		})
		Common.SetIconColor(entry.Icon, color, fade)
		if entry.Label then
			entry.Label.TextColor3 = color
			entry.Label.TextTransparency = fade
		end
		entry.Layer:SetColor(color)
	end
	if self._fab then
		self._fab.BackgroundColor3 = colors.fab
		Common.SetIconColor(self._fabIcon, colors.onFab)
		self._fabLayer:SetColor(colors.onFab)
	end
end

-- Toggle items: sets the selected state (no event).
function Toolbar:SetSelected(index: number, selected: boolean)
	local entry = self._entries[index]
	if entry then
		entry.Selected = selected
		self:_render()
	end
end

function Toolbar:GetSelected(index: number): boolean
	local entry = self._entries[index]
	return entry ~= nil and entry.Selected
end

function Toolbar:SetTheme(theme)
	self._theme = theme
	self:_render()
end

function Toolbar:Destroy()
	Elevation.Remove(self._bar)
	if self._fab then
		Elevation.Remove(self._fab)
		self.FABActivated:DisconnectAll()
	end
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Instance:Destroy()
end

return Toolbar
