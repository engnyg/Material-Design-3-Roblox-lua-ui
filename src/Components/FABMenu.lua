--[[
	Material 3 Expressive FAB menu: a FAB that opens a short stack of
	related actions above it and turns into a round close button.

	local fabMenu = MD3.FABMenu.new({
		Icon = "add",
		Items = {
			{ Text = "Message", Icon = "chat", Callback = function() end },
			{ Text = "Call", Icon = "call" },
		},
		Color = "Primary",          -- Primary | Secondary | Tertiary
		Parent = screenGui,          -- sits bottom-right (Position / AnchorPoint to move it)
	})
	fabMenu.Selected:Connect(function(item, index) end)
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

local FABMenu = {}
FABMenu.__index = FABMenu

local FAB_SIZE = 56
local ITEM_HEIGHT = 56
local STAGGER = 0.03

local function colorsFor(theme, color: string)
	local c = theme.Colors
	-- md.comp.fab-menu.<color>.*: the list items use the container role,
	-- the close button the strong role.
	return {
		fab = c[color .. "Container"],
		onFab = c["On" .. color .. "Container"],
		close = c[color],
		onClose = c["On" .. color],
		item = c[color .. "Container"],
		onItem = c["On" .. color .. "Container"],
	}
end

function FABMenu.new(props)
	props = props or {}
	local self = setmetatable({}, FABMenu)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._color = props.Color or "Primary"
	self._icon = props.Icon or "add"
	self._entries = {}
	self.IsOpen = false
	self.Selected = Signal.new()
	self.Opened = Signal.new()
	self.Closed = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3FABMenu",
		BackgroundTransparency = 1,
		AnchorPoint = props.AnchorPoint or Vector2.new(1, 1),
		Position = props.Position or UDim2.new(1, -16, 1, -16),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		ZIndex = props.ZIndex or 50,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 4),
		Parent = root,
	}
	self.Instance = root

	for index, item in props.Items or {} do
		self:_buildItem(index, item, #props.Items)
	end

	-- The FAB / close button, below the items. Its slot in the list is a
	-- plain frame, so its shadow (a sibling) stays out of the layout.
	local fabSlot = Create("Frame") {
		Name = "FABSlot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(FAB_SIZE, FAB_SIZE + 4), -- 8 px below the items (4 + list padding)
		LayoutOrder = 1000,
		Parent = root,
	}
	local fab = Create("TextButton") {
		Name = "FAB",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(FAB_SIZE, FAB_SIZE),
		ZIndex = root.ZIndex + 1,
		Parent = fabSlot,
	}
	self._fabCorner = Shape.Corner(Shape.Large, fab)
	self._fab = fab
	self._fabIcon = Common.Icon(self._icon, 24, fab, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = fab.ZIndex + 3,
	})
	self._fabLayer = StateLayer.new(fab, Color3.new(1, 1, 1), Shape.Large)
	self._fabLayerCorner = self._fabLayer.Instance:FindFirstChildOfClass("UICorner")
	self._maid:GiveTask(self._fabLayer)
	Common.BindPress(self._maid, fab, self._fabLayer)
	self._maid:GiveTask(fab.Activated:Connect(function()
		self:Toggle()
	end))

	self:_render(true)
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render(true)
	end))
	if props.Parent then
		root.Parent = props.Parent
		Elevation.Apply(fab, 3, self._theme.Colors.Shadow, Shape.Large)
	end
	return self
end

function FABMenu:_buildItem(index: number, item, count: number)
	local root = self.Instance
	-- A CanvasGroup per item so it fades as one.
	local ok, holder = pcall(Instance.new, "CanvasGroup")
	if not ok then
		holder = Instance.new("Frame")
	end
	holder.Name = item.Text or ("Item" .. index)
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(0, ITEM_HEIGHT)
	holder.AutomaticSize = Enum.AutomaticSize.X
	holder.LayoutOrder = index - count -- first item on top
	holder.Visible = false
	holder.ZIndex = root.ZIndex
	holder.Parent = root

	local button = Create("TextButton") {
		Name = "Button",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, ITEM_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = holder.ZIndex,
		Parent = holder,
	}
	Shape.Corner(Shape.Full, button)
	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = button.ZIndex + 3,
		Parent = button,
	}
	Create("UIPadding") { PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), Parent = content }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		Parent = content,
	}
	local entry = { Holder = holder, Button = button, Item = item }
	if item.Icon then
		entry.Icon = Common.Icon(item.Icon, 24, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
	end
	entry.Label = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Text = item.Text or "",
		LayoutOrder = 2,
		ZIndex = content.ZIndex,
		Parent = content,
	}
	Typography.Apply(entry.Label, "TitleMedium")
	entry.Layer = StateLayer.new(button, Color3.new(1, 1, 1), Shape.Full)
	self._maid:GiveTask(entry.Layer)
	Common.BindPress(self._maid, button, entry.Layer)
	self._maid:GiveTask(button.Activated:Connect(function()
		self.Selected:Fire(item, index)
		if item.Callback then
			task.spawn(item.Callback, item)
		end
		self:Close()
	end))
	table.insert(self._entries, entry)
end

function FABMenu:_render(instant: boolean?)
	local colors = colorsFor(self._theme, self._color)
	local open = self.IsOpen
	Common.Set(self._fab, { BackgroundColor3 = if open then colors.close else colors.fab }, instant)
	Common.SetIconColor(self._fabIcon, if open then colors.onClose else colors.onFab)
	self._fabLayer:SetColor(if open then colors.onClose else colors.onFab)
	for _, entry in self._entries do
		entry.Button.BackgroundColor3 = colors.item
		entry.Label.TextColor3 = colors.onItem
		Common.SetIconColor(entry.Icon, colors.onItem)
		entry.Layer:SetColor(colors.onItem)
	end
end

function FABMenu:Open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	-- The FAB becomes a round close button.
	local radius = Shape.Full
	for _, corner in { self._fabCorner, self._fabLayerCorner } do
		TweenService:Create(corner, Motion.Emphasized(Motion.Duration.Medium2), { CornerRadius = radius }):Play()
	end
	Common.SetIcon(self._fabIcon, "close")
	self._fabIcon.Size = UDim2.fromOffset(20, 20)
	if self._fabIcon:IsA("TextLabel") then
		self._fabIcon.TextSize = 20
	end
	self:_render()
	-- Items appear bottom-up, one after another.
	local count = #self._entries
	for i = count, 1, -1 do
		local entry = self._entries[i]
		local holder = entry.Holder
		holder.Visible = true
		if holder:IsA("CanvasGroup") then
			holder.GroupTransparency = 1
			local delay = (count - i) * STAGGER
			TweenService:Create(holder, TweenInfo.new(Motion.Duration.Short4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay), {
				GroupTransparency = 0,
			}):Play()
		end
	end
	self.Opened:Fire()
end

function FABMenu:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	for _, corner in { self._fabCorner, self._fabLayerCorner } do
		TweenService:Create(corner, Motion.Emphasized(Motion.Duration.Medium2), { CornerRadius = Shape.Large }):Play()
	end
	Common.SetIcon(self._fabIcon, self._icon)
	self._fabIcon.Size = UDim2.fromOffset(24, 24)
	if self._fabIcon:IsA("TextLabel") then
		self._fabIcon.TextSize = 24
	end
	self:_render()
	for _, entry in self._entries do
		local holder = entry.Holder
		if holder:IsA("CanvasGroup") then
			local tween = TweenService:Create(holder, Motion.Standard(Motion.Duration.Short3), { GroupTransparency = 1 })
			tween.Completed:Once(function()
				if not self.IsOpen then
					holder.Visible = false
				end
			end)
			tween:Play()
		else
			holder.Visible = false
		end
	end
	self.Closed:Fire()
end

function FABMenu:Toggle()
	if self.IsOpen then
		self:Close()
	else
		self:Open()
	end
end

function FABMenu:SetTheme(theme)
	self._theme = theme
	self:_render(true)
end

function FABMenu:Destroy()
	Elevation.Remove(self._fab)
	self._maid:Destroy()
	self.Selected:DisconnectAll()
	self.Opened:DisconnectAll()
	self.Closed:DisconnectAll()
	self.Instance:Destroy()
end

return FABMenu
