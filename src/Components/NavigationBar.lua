--[[
	Material 3 Navigation Bar (bottom bar with 3-5 destinations).

	local nav = MD3.NavigationBar.new({
		Destinations = {
			{ Icon = "home", Label = "Home" },
			{ Icon = "search", Label = "Search", Badge = 3 },
			{ Icon = "person", Label = "Profile" },
		},
		Selected = 1,
		Parent = screen,
	})
	nav.Changed:Connect(function(index) ... end)

	Icon: a Material icon name or an image. Badge: a number / text, or
	true for a dot.

	M3 Expressive: Expressive = true makes the bar 64 px with the label under
	a 56 x 32 indicator; Layout = "Horizontal" (wider screens) puts icon and
	label side by side in one 40 px pill. Without either it's the classic
	80 px bar.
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

local NavigationBar = {}
NavigationBar.__index = NavigationBar

-- Classic M3 bar, and md.comp.nav-bar (Expressive) with its vertical /
-- horizontal items.
local LAYOUTS = {
	Classic = { height = 80, indicator = Vector2.new(64, 32) },
	Vertical = { height = 64, indicator = Vector2.new(56, 32) },
	Horizontal = { height = 64, indicatorHeight = 40, padding = 16, gap = 4 },
}

function NavigationBar.new(props)
	props = props or {}
	local self = setmetatable({}, NavigationBar)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._items = {}
	self._selected = props.Selected or 1
	local layoutName = if props.Layout == "Horizontal" then "Horizontal" elseif props.Expressive then "Vertical" else "Classic"
	self._layoutName = layoutName
	local spec = LAYOUTS[layoutName]
	self.Changed = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3NavigationBar",
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, spec.height),
		LayoutOrder = props.LayoutOrder or 0,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder, -- the default sorts by Name
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = root,
	}

	local destinations = props.Destinations or {}
	for i, dest in ipairs(destinations) do
		local item = Create("TextButton") {
			Name = "Item" .. i,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1 / math.max(#destinations, 1), 0, 1, 0),
			LayoutOrder = i,
			Parent = root,
		}

		local indicator, icon, label, stateLayer
		if layoutName == "Horizontal" then
			-- One pill with the icon and the label inside.
			indicator = Create("Frame") {
				Name = "Indicator",
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(0, spec.indicatorHeight),
				AutomaticSize = Enum.AutomaticSize.X,
				Parent = item,
			}
			Shape.Corner(Shape.Full, indicator)
			local content = Create("Frame") {
				Name = "Content",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				ZIndex = indicator.ZIndex + 3,
				Parent = indicator,
			}
			Create("UIPadding") {
				PaddingLeft = UDim.new(0, spec.padding),
				PaddingRight = UDim.new(0, spec.padding),
				Parent = content,
			}
			Create("UIListLayout") {
				SortOrder = Enum.SortOrder.LayoutOrder,
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, spec.gap),
				Parent = content,
			}
			icon = Common.Icon(dest.Icon or "", 24, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
			label = Create("TextLabel") {
				Name = "Label",
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				Text = dest.Label or "",
				LayoutOrder = 2,
				ZIndex = content.ZIndex,
				Parent = content,
			}
		else
			-- Indicator pill with the icon, the label underneath.
			local content = Create("Frame") {
				Name = "Content",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(0, spec.indicator.X, 0, 0),
				Parent = item,
			}
			Create("UIListLayout") {
				SortOrder = Enum.SortOrder.LayoutOrder, -- the default sorts by Name
				FillDirection = Enum.FillDirection.Vertical,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 4),
				Parent = content,
			}
			indicator = Create("Frame") {
				Name = "Indicator",
				Size = UDim2.fromOffset(spec.indicator.X, spec.indicator.Y),
				BorderSizePixel = 0,
				LayoutOrder = 0,
				Parent = content,
			}
			Shape.Corner(Shape.Full, indicator)
			icon = Common.Icon(dest.Icon or "", 24, indicator, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				ZIndex = indicator.ZIndex + 3,
			})
			label = Create("TextLabel") {
				Name = "Label",
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.new(0, 0, 0, 16),
				Text = dest.Label or "",
				LayoutOrder = 1,
				Parent = content,
			}
		end
		Typography.Apply(label, "LabelMedium")
		stateLayer = StateLayer.new(indicator, Color3.new(1, 1, 1), Shape.Full)

		local badge = nil
		if dest.Badge ~= nil then
			badge = Badge.new({ Parent = icon, Value = if dest.Badge == true then nil else dest.Badge, Theme = self._theme })
		end

		local entry = { button = item, indicator = indicator, icon = icon, label = label, stateLayer = stateLayer, badge = badge }
		table.insert(self._items, entry)

		Common.BindPress(self._maid, item, stateLayer, { Surface = indicator })
		self._maid:GiveTask(item.Activated:Connect(function()
			self:SetSelected(i)
		end))
	end

	self.Instance = root

	self:_render(false)
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render(true)
	end))

	if props.Parent then
		root.Parent = props.Parent
	end

	return self
end

function NavigationBar:_render(animate: boolean)
	local c = self._theme.Colors
	local classic = self._layoutName == "Classic"
	local horizontal = self._layoutName == "Horizontal"
	self.Instance.BackgroundColor3 = c.SurfaceContainer

	for i, entry in ipairs(self._items) do
		local selected = i == self._selected
		local iconColor = if selected then c.OnSecondaryContainer else c.OnSurfaceVariant
		local labelColor
		if not selected then
			labelColor = c.OnSurfaceVariant
		elseif horizontal then
			labelColor = c.OnSecondaryContainer -- inside the pill
		elseif classic then
			labelColor = c.OnSurface
		else
			labelColor = c.Secondary -- md.comp.nav-bar.item-active-label-text-color
		end
		local apply = if animate
			then function(inst, p) TweenService:Create(inst, Motion.Standard(Motion.Duration.Short2), p):Play() end
			else function(inst, p) for k, v in pairs(p) do inst[k] = v end end

		apply(entry.indicator, { BackgroundColor3 = c.SecondaryContainer, BackgroundTransparency = if selected then 0 else 1 })
		Common.SetIconColor(entry.icon, iconColor)
		apply(entry.label, { TextColor3 = labelColor })
		entry.stateLayer:SetColor(c.OnSurface)
	end
end

function NavigationBar:SetSelected(index: number)
	if self._selected == index then
		return
	end
	self._selected = index
	self:_render(true)
	self.Changed:Fire(index)
end

function NavigationBar:GetSelected(): number
	return self._selected
end

-- A destination's badge: a number / text, true for a dot, nil to remove it.
function NavigationBar:SetBadge(index: number, value)
	local entry = self._items[index]
	if not entry then
		return
	end
	if value == nil then
		if entry.badge then
			entry.badge:Destroy()
			entry.badge = nil
		end
		return
	end
	entry.badge = entry.badge or Badge.new({ Parent = entry.icon, Theme = self._theme })
	entry.badge:SetValue(if value == true then nil else value)
end

function NavigationBar:SetTheme(theme)
	self._theme = theme
	self:_render(true)
end

function NavigationBar:Destroy()
	for _, entry in self._items do
		entry.stateLayer:Destroy()
	end
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Instance:Destroy()
end

return NavigationBar
