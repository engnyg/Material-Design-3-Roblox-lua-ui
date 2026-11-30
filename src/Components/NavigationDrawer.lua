--[[
	Material 3 Navigation drawer: a 360 px panel of destinations at the side
	of the screen. "Modal" (default) slides over the content with a scrim and
	closes on a choice or a tap outside; "Standard" stays on screen.

	local drawer = MD3.NavigationDrawer.new({
		Title = "Mail",
		Items = {
			{ Label = "Inbox", Icon = "inbox", Badge = "24" },
			{ Label = "Outbox", Icon = "send" },
			{ Divider = true },
			{ Header = "Labels" },
			{ Label = "Family", Icon = "bookmark" },
		},
		Selected = 1,
		Modal = true,
		Parent = screenGui,
	})
	drawer.Changed:Connect(function(index, item) end)
	drawer:Open()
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
local Elevation = require(Root.Core.Elevation)
local StateLayer = require(Root.Core.StateLayer)
local Common = require(script.Parent.Common)

local NavigationDrawer = {}
NavigationDrawer.__index = NavigationDrawer

local WIDTH = 360 -- md.comp.navigation-drawer.container-width
local ITEM_HEIGHT = 56 -- active-indicator-height
local CORNER = 16 -- the end corners (container-shape 0 16 16 0)
local SCRIM_OPACITY = 0.4 -- md.comp.navigation-drawer.scrim-opacity

function NavigationDrawer.new(props)
	props = props or {}
	local self = setmetatable({}, NavigationDrawer)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._modal = props.Modal ~= false
	self._selected = props.Selected or 1
	self._width = props.Width or WIDTH
	self._closeOnSelect = props.CloseOnSelect ~= false
	self._entries = {}
	self.IsOpen = not self._modal
	self.Changed = Signal.new()
	self.Closed = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3NavigationDrawer",
		BackgroundTransparency = 1,
		Size = if self._modal then UDim2.fromScale(1, 1) else UDim2.new(0, self._width, 1, 0),
		ZIndex = props.ZIndex or (if self._modal then 800 else 20),
		Visible = not self._modal,
	}
	self.Instance = root

	if self._modal then
		self._scrim = Common.Scrim(root, root.ZIndex, function()
			self:Close()
		end, self._maid)
	end

	-- A modal sheet runs CORNER px off the left edge, so only its right-hand
	-- corners show rounded (UICorner can't round just one side). A standard
	-- drawer is square.
	local inset = if self._modal then CORNER else 0
	local sheet = Create("Frame") {
		Name = "Sheet",
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(if self._modal then -self._width - CORNER else 0, 0),
		Size = UDim2.new(0, self._width + inset, 1, 0),
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	if self._modal then
		Shape.Corner(UDim.new(0, CORNER), sheet)
	end
	self._sheet = sheet

	local list = Create("ScrollingFrame") {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(inset, 0),
		Size = UDim2.new(1, -inset, 1, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		CanvasPosition = Vector2.new(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ZIndex = sheet.ZIndex,
		Parent = sheet,
	}
	Create("UIPadding") {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		Parent = list,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		Parent = list,
	}
	self._list = list

	if props.Title then
		self._title = Create("TextLabel") {
			Name = "Title",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 56),
			Text = props.Title,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 0,
			ZIndex = list.ZIndex,
			Parent = list,
		}
		Typography.Apply(self._title, "TitleSmall")
		Create("UIPadding") { PaddingLeft = UDim.new(0, 16), Parent = self._title }
	end

	for index, item in props.Items or {} do
		self:_buildItem(index, item)
	end

	self:_render(true)
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render(true)
	end))
	self._maid:GiveTask(root)
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function NavigationDrawer:_buildItem(index: number, item)
	local list = self._list
	local entry = { Item = item }
	if item.Divider then
		local holder = Create("Frame") {
			Name = "Divider",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 17),
			LayoutOrder = index,
			Parent = list,
		}
		entry.Line = Create("Frame") {
			Name = "Line",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -32, 0, 1),
			ZIndex = list.ZIndex,
			Parent = holder,
		}
		table.insert(self._entries, entry)
		return
	end
	if item.Header then
		entry.Header = Create("TextLabel") {
			Name = "Header",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 56),
			Text = item.Header,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = index,
			ZIndex = list.ZIndex,
			Parent = list,
		}
		Typography.Apply(entry.Header, "TitleSmall")
		Create("UIPadding") { PaddingLeft = UDim.new(0, 16), Parent = entry.Header }
		table.insert(self._entries, entry)
		return
	end

	local button = Create("TextButton") {
		Name = item.Label or ("Item" .. index),
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, ITEM_HEIGHT),
		LayoutOrder = index,
		ZIndex = list.ZIndex,
		Parent = list,
	}
	Shape.Corner(Shape.Full, button)
	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = button.ZIndex + 3,
		Parent = button,
	}
	Create("UIPadding") { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 24), Parent = content }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		Parent = content,
	}
	if item.Icon then
		entry.Icon = Common.Icon(item.Icon, 24, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
	end
	local badgeWidth = if item.Badge ~= nil then 48 else 0
	entry.Label = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -((if item.Icon then 36 else 0) + (if badgeWidth > 0 then badgeWidth + 12 else 0)), 1, 0),
		Text = item.Label or "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 2,
		ZIndex = content.ZIndex,
		Parent = content,
	}
	Typography.Apply(entry.Label, "LabelLarge")
	if item.Badge ~= nil then
		entry.Badge = Create("TextLabel") {
			Name = "Badge",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, badgeWidth, 1, 0),
			Text = tostring(item.Badge),
			TextXAlignment = Enum.TextXAlignment.Right,
			LayoutOrder = 3,
			ZIndex = content.ZIndex,
			Parent = content,
		}
		Typography.Apply(entry.Badge, "LabelLarge")
	end
	entry.Button = button
	entry.Layer = StateLayer.new(button, Color3.new(1, 1, 1), Shape.Full)
	self._maid:GiveTask(entry.Layer)
	Common.BindPress(self._maid, button, entry.Layer)
	self._maid:GiveTask(button.Activated:Connect(function()
		self:SetSelected(index)
		if item.Callback then
			task.spawn(item.Callback, item)
		end
		if self._modal and self._closeOnSelect then
			self:Close()
		end
	end))
	table.insert(self._entries, entry)
	entry.Index = index
end

function NavigationDrawer:_render(instant: boolean)
	local c = self._theme.Colors
	self._sheet.BackgroundColor3 = if self._modal then c.SurfaceContainerLow else c.Surface
	if self._scrim then
		self._scrim.BackgroundColor3 = c.Scrim
	end
	if self._title then
		self._title.TextColor3 = c.OnSurfaceVariant
	end
	for _, entry in self._entries do
		if entry.Line then
			entry.Line.BackgroundColor3 = c.OutlineVariant
		elseif entry.Header then
			entry.Header.TextColor3 = c.OnSurfaceVariant
		elseif entry.Button then
			local active = entry.Index == self._selected
			local color = if active then c.OnSecondaryContainer else c.OnSurfaceVariant
			Common.Set(entry.Button, {
				BackgroundColor3 = c.SecondaryContainer,
				BackgroundTransparency = if active then 0 else 1,
			}, instant)
			entry.Label.TextColor3 = color
			Typography.Apply(entry.Label, "LabelLarge", active)
			Common.SetIconColor(entry.Icon, color)
			if entry.Badge then
				entry.Badge.TextColor3 = color
			end
			entry.Layer:SetColor(color)
		end
	end
end

function NavigationDrawer:SetSelected(index: number)
	if index == self._selected then
		return
	end
	self._selected = index
	self:_render(false)
	local item = nil
	for _, entry in self._entries do
		if entry.Index == index then
			item = entry.Item
		end
	end
	self.Changed:Fire(index, item)
end

function NavigationDrawer:GetSelected(): number
	return self._selected
end

function NavigationDrawer:Open()
	if not self._modal or self.IsOpen then
		return
	end
	self.IsOpen = true
	local root, sheet = self.Instance, self._sheet
	root.Visible = true
	Elevation.Apply(sheet, 1, self._theme.Colors.Shadow, UDim.new(0, CORNER))
	TweenService:Create(sheet, Motion.Emphasized(Motion.Duration.Medium3), { Position = UDim2.fromOffset(-CORNER, 0) }):Play()
	TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Medium1), { BackgroundTransparency = 1 - SCRIM_OPACITY }):Play()
end

function NavigationDrawer:Close()
	if not self._modal or not self.IsOpen then
		return
	end
	self.IsOpen = false
	local sheet = self._sheet
	local tween = TweenService:Create(sheet, Motion.Standard(Motion.Duration.Medium1), {
		Position = UDim2.fromOffset(-self._width - CORNER, 0),
	})
	tween.Completed:Once(function()
		if not self.IsOpen then
			self.Instance.Visible = false
			Elevation.Remove(sheet)
		end
	end)
	tween:Play()
	TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Short4), { BackgroundTransparency = 1 }):Play()
	self.Closed:Fire()
end

function NavigationDrawer:Toggle()
	if self.IsOpen then
		self:Close()
	else
		self:Open()
	end
end

function NavigationDrawer:SetTheme(theme)
	self._theme = theme
	self:_render(true)
end

function NavigationDrawer:Destroy()
	Elevation.Remove(self._sheet)
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Closed:DisconnectAll()
end

return NavigationDrawer
