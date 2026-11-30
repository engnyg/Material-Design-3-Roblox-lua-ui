--[[
	Material 3 Expressive Button group: buttons in a row that react to each
	other. "Standard" groups keep a gap; the pressed button widens by 15% and
	its neighbors make room. "Connected" groups sit 2 px apart with small
	inner corners, and a selected button's inner corners round off fully
	(the successor of segmented buttons).

	local group = MD3.ButtonGroup.new({
		Buttons = { { Text = "Day" }, { Text = "Week" }, { Text = "Month", Icon = "rbxassetid://..." } },
		Connected = true,
		Selection = "Single",      -- nil (plain buttons) | "Single" | "Multi"
		Selected = 1,              -- or { 1, 3 }
		Size = "Small",            -- XSmall | Small | Medium | Large | XLarge
		Variant = "Tonal",         -- Filled | Tonal | Outlined | Elevated
		Parent = frame,
	})
	group.Activated:Connect(function(index) end)
	group.Changed:Connect(function(selected) end)  -- index (Single) or list (Multi)
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local Common = require(script.Parent.Common)
local Button = require(script.Parent.Button)
local SidedButton = require(script.Parent.SidedButton)

local ButtonGroup = {}
ButtonGroup.__index = ButtonGroup

-- md.comp.button-group.standard.<size>.between-space
local STANDARD_GAP = { XSmall = 18, Small = 12, Medium = 8, Large = 8, XLarge = 8 }
-- md.comp.button-group.connected.<size>.inner-corner.corner-size
local CONNECTED_INNER = { XSmall = 8, Small = 8, Medium = 8, Large = 16, XLarge = 20 }
local CONNECTED_GAP = 2
local PRESSED_GROWTH = 0.15 -- md.comp.button-group.standard.pressed-item-width-multiplier
local ROUND = UDim.new(0.5, 0) -- "50%": fully round, whatever the size

function ButtonGroup.new(props)
	props = props or {}
	local self = setmetatable({}, ButtonGroup)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._connected = props.Connected == true
	self._selection = props.Selection
	self._required = props.Required == true
	self._sizeName = props.Size or "Small"
	self._selected = {}
	self._items = {}
	self.Activated = Signal.new()
	self.Changed = Signal.new()

	local initial = props.Selected
	if type(initial) == "number" then
		self._selected[initial] = true
	elseif type(initial) == "table" then
		for _, index in initial do
			self._selected[index] = true
		end
	end

	local spec = Button.Sizes[self._sizeName] or error(`Unknown ButtonGroup size "{self._sizeName}"`)
	local specs = props.Buttons or {}
	local count = #specs
	local gap = if self._connected then CONNECTED_GAP else STANDARD_GAP[self._sizeName]

	local root = Create("Frame") {
		Name = props.Name or "MD3ButtonGroup",
		BackgroundTransparency = 1,
		Size = if self._connected then (props.Width or UDim2.new(1, 0, 0, spec.height)) else UDim2.new(0, 0, 0, spec.height),
		AutomaticSize = if self._connected then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder or 0,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, gap),
		Parent = root,
	}
	self.Instance = root
	local variant = props.Variant or (if self._connected then "Tonal" else "Filled")

	for index, buttonSpec in specs do
		local item
		if self._connected then
			item = SidedButton.new({
				Theme = self._theme,
				Variant = buttonSpec.Variant or variant,
				Size = self._sizeName,
				Text = buttonSpec.Text,
				Icon = buttonSpec.Icon,
				Toggle = self._selection ~= nil,
				Selected = self._selected[index] == true,
				Disabled = buttonSpec.Disabled,
				Width = UDim2.new(1 / count, -gap * (count - 1) / count, 1, 0),
				LayoutOrder = index,
				Parent = root,
			})
		else
			item = Button.new({
				Theme = self._theme,
				Variant = buttonSpec.Variant or variant,
				Size = self._sizeName,
				Shape = buttonSpec.Shape,
				Text = buttonSpec.Text or "",
				Icon = buttonSpec.Icon,
				Disabled = buttonSpec.Disabled,
				LayoutOrder = index,
				Parent = root,
			})
			-- Selection is handled here, so only the look of a toggle is used.
			item._toggle = self._selection ~= nil
			item._selected = self._selected[index] == true
			item:_applyShape(true)
			item:_applyTheme()
			self:_bindGrowth(index, item)
		end
		self._maid:GiveTask(item.Activated:Connect(function()
			self:_activate(index)
		end))
		self._items[index] = item
	end
	if self._connected then
		self:_applyRadii(true)
	end

	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

-- Standard groups: the pressed button grows, its neighbors shrink to
-- keep the row's width (through their horizontal padding, on a spring).
function ButtonGroup:_bindGrowth(index: number, item)
	local base = item._spec.padding
	local function setPadding(target, padding)
		Motion.Animate(target._padding, {
			PaddingLeft = UDim.new(0, padding),
			PaddingRight = UDim.new(0, padding),
		}, Motion.Spring.FastSpatial)
	end
	self._maid:GiveTask(item.Instance.InputBegan:Connect(function(input)
		if not Common.IsPress(input) or item._disabled then
			return
		end
		local width = item.Instance.AbsoluteSize.X / Common.EffectiveScale(item.Instance)
		local growth = width * PRESSED_GROWTH
		setPadding(item, base + growth / 2)
		local neighbors = {}
		for _, other in { self._items[index - 1], self._items[index + 1] } do
			table.insert(neighbors, other)
		end
		for _, other in neighbors do
			setPadding(other, math.max(other._spec.padding - growth / #neighbors / 2, 4))
		end
	end))
	self._maid:GiveTask(item.Instance.InputEnded:Connect(function(input)
		if Common.IsPress(input) then
			for _, other in self._items do
				setPadding(other, other._spec.padding)
			end
		end
	end))
end

-- Connected groups: outer corners fully round; inner corners small, or
-- fully round on a selected button.
function ButtonGroup:_applyRadii(instant: boolean?)
	local count = #self._items
	local inner = UDim.new(0, CONNECTED_INNER[self._sizeName])
	for index, item in self._items do
		local selected = self._selected[index] == true
		local innerRadius = if selected then ROUND else inner
		local startRadius = if index == 1 then ROUND else innerRadius
		local endRadius = if index == count then ROUND else innerRadius
		item:SetRadii(startRadius, endRadius, instant)
	end
end

function ButtonGroup:_activate(index: number)
	self.Activated:Fire(index)
	local mode = self._selection
	if not mode then
		return
	end
	-- (A standard group's Buttons flip their own look on a tap; _render
	-- puts them back in line with the group's state either way.)
	if mode == "Multi" then
		if self._selected[index] and self._required and #self:_list() == 1 then
			self:_render()
			return
		end
		self._selected[index] = not self._selected[index] or nil
	elseif self._selected[index] then
		if self._required then
			self:_render()
			return
		end
		self._selected[index] = nil
	else
		table.clear(self._selected)
		self._selected[index] = true
	end
	self:_render()
	self.Changed:Fire(self:GetSelected())
end

function ButtonGroup:_render()
	for index, item in self._items do
		local selected = self._selected[index] == true
		if self._connected then
			item:SetSelected(selected)
		elseif item._selected ~= selected then
			item:SetSelected(selected)
		end
	end
	if self._connected then
		self:_applyRadii(false)
	end
end

function ButtonGroup:_list()
	local list = {}
	for index in self._selected do
		table.insert(list, index)
	end
	table.sort(list)
	return list
end

-- Single selection: the selected index (or nil). Multi: a sorted list.
function ButtonGroup:GetSelected()
	local list = self:_list()
	if self._selection == "Multi" then
		return list
	end
	return list[1]
end

-- Sets a button's selected state without firing Changed.
function ButtonGroup:SetSelected(index: number, selected: boolean?)
	if selected == false then
		self._selected[index] = nil
	else
		if self._selection ~= "Multi" then
			table.clear(self._selected)
		end
		self._selected[index] = true
	end
	self:_render()
end

-- The button object at `index` (a Button, or a SidedButton when connected).
function ButtonGroup:GetButton(index: number)
	return self._items[index]
end

function ButtonGroup:SetTheme(theme)
	self._theme = theme
	for _, item in self._items do
		item:SetTheme(theme)
	end
end

function ButtonGroup:Destroy()
	for _, item in self._items do
		item:Destroy()
	end
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Changed:DisconnectAll()
	self.Instance:Destroy()
end

return ButtonGroup
