--[[
	Material 3 List: a vertical column of one-, two- or three-line items
	with optional leading (icon / avatar / image / any control) and trailing
	(text / icon / any control) content.

	local list = MD3.List.new({ Parent = frame, Dividers = true })
	list:AddItem({ Headline = "Wi-Fi", Supporting = "Home network", Leading = { Icon = "wifi" } })
	list:AddItem({ Headline = "Alice", Leading = { Avatar = "A" }, Trailing = "12:30" })
	local item = list:AddItem({
		Headline = "Notifications",
		Trailing = MD3.Switch.new({ Value = true }),   -- any component or GuiObject
		Callback = function(item) end,                 -- makes the row clickable
	})
	list.Selectable = "Single"                         -- or "Multi": tapping selects rows
	list.Changed:Connect(function(item, selected) end)
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local StateLayer = require(Root.Core.StateLayer)
local Assets = require(Root.Executor.Assets)
local Common = require(script.Parent.Common)

local List = {}
List.__index = List

local ListItem = {}
ListItem.__index = ListItem

local HEIGHTS = { 56, 72, 88 } -- one / two / three lines

-- A component (anything with .Instance) or a GuiObject to embed.
local function embeddable(value): GuiObject?
	if typeof(value) == "Instance" then
		return value
	elseif type(value) == "table" and typeof(value.Instance) == "Instance" then
		return value.Instance
	end
	return nil
end

function List.new(props)
	props = props or {}
	local self = setmetatable({}, List)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._dividers = props.Dividers == true
	self.Selectable = props.Selectable -- nil | "Single" | "Multi"
	self.Items = {}
	self.Changed = Signal.new()
	self.Activated = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3List",
		BorderSizePixel = 0,
		BackgroundTransparency = if props.Background == false then 1 else 0,
		Size = props.Size or UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder or 0,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		Parent = root,
	}
	Create("UIPadding") {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		Parent = root,
	}
	self.Instance = root

	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	for _, item in props.Items or {} do
		self:AddItem(item)
	end
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function List:_applyTheme()
	self.Instance.BackgroundColor3 = self._theme.Colors.Surface
	for _, item in self.Items do
		item:_applyTheme()
	end
end

function List:AddItem(props)
	local item = ListItem._new(self, props, #self.Items + 1)
	table.insert(self.Items, item)
	return item
end

function List:RemoveItem(item)
	local index = table.find(self.Items, item)
	if index then
		table.remove(self.Items, index)
		item:Destroy()
	end
end

-- Selected items (in order).
function List:GetSelected()
	local selected = {}
	for _, item in self.Items do
		if item.Selected then
			table.insert(selected, item)
		end
	end
	return selected
end

function List:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function List:Destroy()
	for _, item in self.Items do
		item._maid:Destroy()
	end
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Activated:DisconnectAll()
	self.Instance:Destroy()
end

function ListItem._new(list, props, order: number)
	local self = setmetatable({}, ListItem)
	self._list = list
	self._maid = Maid.new()
	self._props = props
	self.Selected = props.Selected == true
	self.Disabled = props.Disabled == true
	self.Value = props.Value

	local lines = 1 + (if props.Supporting then 1 else 0) + (if props.Overline then 1 else 0)
	if props.Lines then
		lines = math.clamp(props.Lines, 1, 3)
	end
	local height = HEIGHTS[lines]
	local clickable = props.Callback ~= nil or list.Selectable ~= nil or props.Clickable == true

	local row = Create(if clickable then "TextButton" else "Frame") {
		Name = props.Headline or ("Item" .. order),
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order * 2,
	}
	if row:IsA("TextButton") then
		row.AutoButtonColor = false
		row.Text = ""
	end
	Shape.Corner(Shape.Large, row) -- md.comp.list.list-item-selected-container-shape
	self.Instance = row

	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = row.ZIndex + 3,
		Parent = row,
	}
	Create("UIPadding") {
		PaddingLeft = UDim.new(0, 16),
		PaddingRight = UDim.new(0, 16),
		PaddingTop = UDim.new(0, if lines == 3 then 12 else 8),
		PaddingBottom = UDim.new(0, if lines == 3 then 12 else 8),
		Parent = content,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = if lines == 3 then Enum.VerticalAlignment.Top else Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 16),
		Parent = content,
	}
	local z = content.ZIndex

	-- Leading
	local leadingWidth = 0
	local leading = props.Leading
	if type(leading) == "string" then
		leading = { Icon = leading }
	end
	if leading then
		local control = embeddable(leading)
		if control then
			control.LayoutOrder = 1
			control.Parent = content
			leadingWidth = math.max(control.Size.X.Offset, 24)
		elseif leading.Avatar then
			local avatar = Create("TextLabel") {
				Name = "Avatar",
				BorderSizePixel = 0,
				Size = UDim2.fromOffset(40, 40),
				Text = string.upper(string.sub(tostring(leading.Avatar), 1, 1)),
				LayoutOrder = 1,
				ZIndex = z,
				Parent = content,
			}
			Shape.Corner(Shape.Full, avatar)
			Typography.Apply(avatar, "TitleMedium")
			self._avatar = avatar
			leadingWidth = 40
		elseif leading.Image then
			local image = Create("ImageLabel") {
				Name = "Image",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(56, 56),
				Image = Assets.Resolve(leading.Image),
				ScaleType = Enum.ScaleType.Crop,
				LayoutOrder = 1,
				ZIndex = z,
				Parent = content,
			}
			Shape.Corner(Shape.Small, image)
			leadingWidth = 56
		elseif leading.Icon then
			self._leadingIcon = Common.Icon(leading.Icon, 24, content, { Name = "LeadingIcon", LayoutOrder = 1, ZIndex = z })
			leadingWidth = 24
		end
	end

	-- Trailing
	local trailingWidth = 0
	local trailing = props.Trailing
	local trailingControl = embeddable(trailing)
	if trailingControl then
		trailingWidth = math.max(trailingControl.Size.X.Offset, 24)
	elseif type(trailing) == "string" or type(trailing) == "number" then
		trailingWidth = 56
	elseif props.TrailingIcon then
		trailingWidth = 24
	end

	-- Texts
	local texts = Create("Frame") {
		Name = "Texts",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -((if leadingWidth > 0 then leadingWidth + 16 else 0) + (if trailingWidth > 0 then trailingWidth + 16 else 0)), 1, 0),
		LayoutOrder = 2,
		ZIndex = z,
		Parent = content,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		VerticalAlignment = if lines == 3 then Enum.VerticalAlignment.Top else Enum.VerticalAlignment.Center,
		Parent = texts,
	}
	local function text(name, value, role, order2, lineHeight, wrap)
		local label = Create("TextLabel") {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, lineHeight),
			Text = value,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = wrap,
			TextTruncate = if wrap then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd,
			LayoutOrder = order2,
			ZIndex = z,
			Parent = texts,
		}
		Typography.Apply(label, role)
		return label
	end
	if props.Overline then
		self._overline = text("Overline", props.Overline, "LabelSmall", 1, 16, false)
	end
	self._headline = text("Headline", props.Headline or "", "BodyLarge", 2, 24, false)
	if props.Supporting then
		local supportingLines = if lines == 3 and not props.Overline then 2 else 1
		self._supporting = text("Supporting", props.Supporting, "BodyMedium", 3, 20 * supportingLines, supportingLines > 1)
	end

	if trailingControl then
		trailingControl.LayoutOrder = 3
		trailingControl.Parent = content
	elseif type(trailing) == "string" or type(trailing) == "number" then
		self._trailingText = Create("TextLabel") {
			Name = "Trailing",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, trailingWidth, 0, 16),
			Text = tostring(trailing),
			TextXAlignment = Enum.TextXAlignment.Right,
			LayoutOrder = 3,
			ZIndex = z,
			Parent = content,
		}
		Typography.Apply(self._trailingText, "LabelSmall")
	elseif props.TrailingIcon then
		self._trailingIcon = Common.Icon(props.TrailingIcon, 24, content, { Name = "TrailingIcon", LayoutOrder = 3, ZIndex = z })
	end

	if clickable then
		self._layer = StateLayer.new(row, Color3.new(1, 1, 1), Shape.Large)
		self._maid:GiveTask(self._layer)
		Common.BindPress(self._maid, row, self._layer, {
			Disabled = function()
				return self.Disabled
			end,
		})
		self._maid:GiveTask(row.Activated:Connect(function()
			if self.Disabled then
				return
			end
			local mode = list.Selectable
			if mode == "Single" then
				for _, other in list.Items do
					if other ~= self and other.Selected then
						other:SetSelected(false)
					end
				end
				self:SetSelected(true)
			elseif mode == "Multi" then
				self:SetSelected(not self.Selected)
			end
			list.Activated:Fire(self)
			if props.Callback then
				task.spawn(props.Callback, self)
			end
		end))
	end

	if list._dividers and order > 1 then
		-- The layout places the holder; the line inside keeps the 16px insets.
		local holder = Create("Frame") {
			Name = "Divider",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 1),
			LayoutOrder = order * 2 - 1,
			Parent = list.Instance,
		}
		self._dividerHolder = holder
		self._divider = Create("Frame") {
			Name = "Line",
			BorderSizePixel = 0,
			Size = UDim2.new(1, -32, 0, 1),
			Position = UDim2.fromOffset(16, 0),
			Parent = holder,
		}
	end

	row.Parent = list.Instance
	self:_applyTheme()
	return self
end

function ListItem:_applyTheme()
	local c = self._list._theme.Colors
	local selected = self.Selected
	local fade = if self.Disabled then 0.62 else 0
	local primaryText = if selected then c.OnSecondaryContainer else c.OnSurface
	local secondaryText = if selected then c.OnSecondaryContainer else c.OnSurfaceVariant
	local row = self.Instance
	row.BackgroundColor3 = c.SecondaryContainer
	row.BackgroundTransparency = if selected then 0 else 1
	self._headline.TextColor3 = primaryText
	self._headline.TextTransparency = fade
	for _, label in { self._supporting, self._overline, self._trailingText } do
		if label then
			label.TextColor3 = secondaryText
			label.TextTransparency = fade
		end
	end
	Common.SetIconColor(self._leadingIcon, secondaryText, fade)
	Common.SetIconColor(self._trailingIcon, secondaryText, fade)
	if self._avatar then
		self._avatar.BackgroundColor3 = c.PrimaryContainer
		self._avatar.TextColor3 = c.OnPrimaryContainer
	end
	if self._divider then
		self._divider.BackgroundColor3 = c.OutlineVariant
	end
	if self._layer then
		self._layer:SetColor(primaryText)
	end
end

function ListItem:SetSelected(selected: boolean)
	if self.Selected == selected then
		return
	end
	self.Selected = selected
	self:_applyTheme()
	self._list.Changed:Fire(self, selected)
end

function ListItem:SetDisabled(disabled: boolean)
	self.Disabled = disabled
	self:_applyTheme()
end

function ListItem:SetHeadline(text: string)
	self._headline.Text = text
end

function ListItem:SetSupporting(text: string)
	if self._supporting then
		self._supporting.Text = text
	end
end

function ListItem:Destroy()
	self._maid:Destroy()
	if self._dividerHolder then
		self._dividerHolder:Destroy()
	end
	self.Instance:Destroy()
end

List.Item = ListItem

return List
