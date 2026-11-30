--[[
	Material 3 Menu (M3 Expressive menus): a temporary list of choices that
	opens under an anchor (or at a point) and closes on a choice or on a
	click outside it. Drawn on the anchor's ScreenGui, above everything.

	local menu = MD3.Menu.new({
		Items = {
			{ Text = "Cut", Icon = "content_cut", Trailing = "Ctrl+X", Callback = function() end },
			{ Text = "Copy", Icon = "content_copy", Trailing = "Ctrl+C" },
			"-",                                    -- divider (or { Divider = true })
			{ Section = "Paste" },                  -- section label
			{ Text = "Paste special", Disabled = true },
			{ Text = "Bold", Selected = true },     -- selected item
		},
		Variant = "Standard",                     -- or "Vibrant" (tertiary colors)
	})
	menu.Selected:Connect(function(item, index) end)
	menu:Open(someButton)                       -- or menu:Open(Vector2.new(x, y))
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

local Menu = {}
Menu.__index = Menu

local ITEM_HEIGHT = 44 -- md.comp.menus.menu-item-height
local ITEM_WITH_SUPPORT_HEIGHT = 56
local DIVIDER_HEIGHT = 9
local SECTION_HEIGHT = 32
local PADDING = 4
local GAP = 2 -- between the anchor and the menu

local function colorsFor(theme, vibrant: boolean)
	local c = theme.Colors
	if vibrant then
		return {
			container = c.TertiaryContainer,
			label = c.OnTertiaryContainer,
			secondary = c.OnTertiaryContainer,
			selectedContainer = c.Tertiary,
			selectedLabel = c.OnTertiary,
			divider = c.OnTertiaryContainer,
		}
	end
	return {
		container = c.SurfaceContainerLow,
		label = c.OnSurface,
		secondary = c.OnSurfaceVariant,
		selectedContainer = c.TertiaryContainer,
		selectedLabel = c.OnTertiaryContainer,
		divider = c.OutlineVariant,
	}
end

local function kindOf(item): string
	if item == "-" or (type(item) == "table" and item.Divider) then
		return "Divider"
	elseif type(item) == "table" and item.Section then
		return "Section"
	end
	return "Item"
end

local function heightOf(item): number
	local kind = kindOf(item)
	if kind == "Divider" then
		return DIVIDER_HEIGHT
	elseif kind == "Section" then
		return SECTION_HEIGHT
	end
	return if item.Supporting then ITEM_WITH_SUPPORT_HEIGHT else ITEM_HEIGHT
end

function Menu.new(props)
	props = props or {}
	local self = setmetatable({}, Menu)
	self._maid = Maid.new()
	self._itemMaid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._vibrant = props.Variant == "Vibrant"
	self._width = props.Width or 200
	self._layer = props.Parent
	self._closeOnSelect = props.CloseOnSelect ~= false
	self._entries = {}
	self.IsOpen = false
	self.Selected = Signal.new()
	self.Closed = Signal.new()

	-- Full-screen holder: the click catcher behind the panel, and the panel.
	local overlay = Create("Frame") {
		Name = props.Name or "MD3Menu",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = props.ZIndex or 950,
	}
	Common.Scrim(overlay, overlay.ZIndex, function()
		self:Close()
	end, self._maid)

	local panel = Create("Frame") {
		Name = "Panel",
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = UDim2.fromOffset(self._width, 0),
		ZIndex = overlay.ZIndex + 1,
		Parent = overlay,
	}
	Shape.Corner(Shape.Large, panel) -- md.comp.menus.container-shape
	self._panel = panel

	local list = Create("ScrollingFrame") {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		CanvasPosition = Vector2.new(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ZIndex = panel.ZIndex,
		Parent = panel,
	}
	Create("UIPadding") {
		PaddingTop = UDim.new(0, PADDING),
		PaddingBottom = UDim.new(0, PADDING),
		PaddingLeft = UDim.new(0, PADDING),
		PaddingRight = UDim.new(0, PADDING),
		Parent = list,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		Parent = list,
	}
	self._list = list

	self.Instance = overlay
	self._maid:GiveTask(overlay)
	self:SetItems(props.Items or {})
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))
	return self
end

function Menu:_buildItem(item, index: number)
	local list = self._list
	local zIndex = list.ZIndex
	local kind = kindOf(item)
	local entry = { Item = item, Kind = kind }

	if kind == "Divider" then
		local holder = Create("Frame") {
			Name = "Divider",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, DIVIDER_HEIGHT),
			LayoutOrder = index,
			Parent = list,
		}
		entry.Line = Create("Frame") {
			Name = "Line",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = zIndex,
			Parent = holder,
		}
		return entry
	end

	if kind == "Section" then
		entry.Label = Create("TextLabel") {
			Name = "Section",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, SECTION_HEIGHT),
			Text = item.Section,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = index,
			ZIndex = zIndex,
			Parent = list,
		}
		Typography.Apply(entry.Label, "TitleSmall")
		Create("UIPadding") { PaddingLeft = UDim.new(0, 12), Parent = entry.Label }
		return entry
	end

	local button = Create("TextButton") {
		Name = item.Text or ("Item" .. index),
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, heightOf(item)),
		LayoutOrder = index,
		ZIndex = zIndex,
		Parent = list,
	}
	Shape.Corner(Shape.Medium, button) -- md.comp.menus.menu-item-selected-shape
	entry.Button = button

	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex + 3,
		Parent = button,
	}
	Create("UIPadding") {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		Parent = content,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		Parent = content,
	}

	local trailingWidth = 0
	if item.Icon then
		entry.Icon = Common.Icon(item.Icon, 20, content, { LayoutOrder = 1, ZIndex = zIndex + 3 })
	end
	if item.TrailingIcon then
		trailingWidth = 20
	elseif item.Trailing then
		trailingWidth = 64
	end
	local reserved = (if item.Icon then 32 else 0) + (if trailingWidth > 0 then trailingWidth + 12 else 0)

	local texts = Create("Frame") {
		Name = "Texts",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -reserved, 1, 0),
		LayoutOrder = 2,
		ZIndex = zIndex + 3,
		Parent = content,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = texts,
	}
	entry.Label = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Text = item.Text or "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 1,
		ZIndex = zIndex + 3,
		Parent = texts,
	}
	Typography.Apply(entry.Label, "LabelLarge", item.Selected)
	if item.Supporting then
		entry.Supporting = Create("TextLabel") {
			Name = "Supporting",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 16),
			Text = item.Supporting,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 2,
			ZIndex = zIndex + 3,
			Parent = texts,
		}
		Typography.Apply(entry.Supporting, "BodySmall")
	end

	if item.TrailingIcon then
		entry.Trailing = Common.Icon(item.TrailingIcon, 20, content, { Name = "Trailing", LayoutOrder = 3, ZIndex = zIndex + 3 })
	elseif item.Trailing then
		entry.Trailing = Create("TextLabel") {
			Name = "Trailing",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, trailingWidth, 1, 0),
			Text = tostring(item.Trailing),
			TextXAlignment = Enum.TextXAlignment.Right,
			LayoutOrder = 3,
			ZIndex = zIndex + 3,
			Parent = content,
		}
		Typography.Apply(entry.Trailing, "LabelLarge")
	end

	entry.Layer = StateLayer.new(button, Color3.new(1, 1, 1), Shape.Medium)
	self._itemMaid:GiveTask(entry.Layer)
	Common.BindPress(self._itemMaid, button, entry.Layer, {
		Disabled = function()
			return item.Disabled == true
		end,
	})
	self._itemMaid:GiveTask(button.Activated:Connect(function()
		if item.Disabled then
			return
		end
		self.Selected:Fire(item, index)
		if item.Callback then
			task.spawn(item.Callback, item)
		end
		if self._closeOnSelect and not item.KeepOpen then
			self:Close()
		end
	end))
	return entry
end

function Menu:_applyTheme()
	local colors = colorsFor(self._theme, self._vibrant)
	self._panel.BackgroundColor3 = colors.container
	self._list.ScrollBarImageColor3 = colors.secondary
	for _, entry in self._entries do
		local item = entry.Item
		if entry.Kind == "Divider" then
			entry.Line.BackgroundColor3 = colors.divider
		elseif entry.Kind == "Section" then
			entry.Label.TextColor3 = colors.secondary
		else
			local selected = item.Selected == true
			local fade = if item.Disabled then 0.62 else 0
			local label = if selected then colors.selectedLabel else colors.label
			local secondary = if selected then colors.selectedLabel else colors.secondary
			entry.Button.BackgroundColor3 = colors.selectedContainer
			entry.Button.BackgroundTransparency = if selected then 0 else 1
			entry.Label.TextColor3 = label
			entry.Label.TextTransparency = fade
			if entry.Supporting then
				entry.Supporting.TextColor3 = secondary
				entry.Supporting.TextTransparency = fade
			end
			Common.SetIconColor(entry.Icon, secondary, fade)
			if entry.Trailing then
				if entry.Trailing:IsA("TextLabel") and item.Trailing and not item.TrailingIcon then
					entry.Trailing.TextColor3 = secondary
					entry.Trailing.TextTransparency = fade
				else
					Common.SetIconColor(entry.Trailing, secondary, fade)
				end
			end
			entry.Layer:SetColor(label)
		end
	end
end

-- Replaces the items (same format as props.Items).
function Menu:SetItems(items)
	self._itemMaid:DoCleaning()
	for _, entry in self._entries do
		local inst = entry.Button or (entry.Line and entry.Line.Parent) or entry.Label
		if inst then
			inst:Destroy()
		end
	end
	self._items = items
	self._entries = {}
	for index, item in items do
		table.insert(self._entries, self:_buildItem(item, index))
	end
	self:_applyTheme()
end

-- Marks one item as selected (others cleared), e.g. for a "sort by" menu.
function Menu:SetSelected(index: number?)
	for i, entry in self._entries do
		if entry.Kind == "Item" then
			entry.Item.Selected = i == index
			Typography.Apply(entry.Label, "LabelLarge", i == index)
		end
	end
	self:_applyTheme()
end

function Menu:_contentHeight(): number
	local height = PADDING * 2
	for _, item in self._items do
		height += heightOf(item)
	end
	return height
end

-- Opens under `anchor` (a GuiObject), or with its top-left at `anchor`
-- when it's a Vector2 (in the ScreenGui's pixels).
function Menu:Open(anchor)
	local isPoint = typeof(anchor) == "Vector2"
	-- A point opens on props.Parent, or wherever the menu last opened.
	local layer = self._layer or (if isPoint then self.Instance.Parent else Common.LayerOf(anchor))
	if not layer then
		warn("[MD3] Menu:Open needs an anchor inside a ScreenGui (or props.Parent for a point)")
		return
	end
	local overlay, panel = self.Instance, self._panel
	overlay.Parent = layer
	local layerSize = layer.AbsoluteSize
	local width = self._width
	local height = math.min(self:_contentHeight(), math.max(layerSize.Y - 16, ITEM_HEIGHT))

	local x, y, above
	if isPoint then
		x, y = anchor.X, anchor.Y
		above = y + height > layerSize.Y - 8
		if above then
			y = math.max(8, anchor.Y - height)
		end
	else
		local pos = Common.PositionIn(anchor, layer)
		local size = anchor.AbsoluteSize
		x = pos.X
		y = pos.Y + size.Y + GAP
		above = y + height > layerSize.Y - 8 and pos.Y - GAP - height >= 8
		if above then
			y = pos.Y - GAP - height
		end
	end
	x = math.clamp(x, 8, math.max(8, layerSize.X - width - 8))
	y = math.clamp(y, 8, math.max(8, layerSize.Y - height - 8))

	-- Grows out of the anchor: downward, or upward when opened above it.
	panel.AnchorPoint = Vector2.new(0, if above then 1 else 0)
	panel.Position = UDim2.fromOffset(x, if above then y + height else y)
	panel.Size = UDim2.fromOffset(width, 0)
	overlay.Visible = true
	self.IsOpen = true
	TweenService:Create(panel, Motion.Emphasized(Motion.Duration.Medium2), { Size = UDim2.fromOffset(width, height) }):Play()
	Elevation.Apply(panel, 2, self._theme.Colors.Shadow, Shape.Large)
end

function Menu:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	local panel = self._panel
	Elevation.Remove(panel)
	local tween = TweenService:Create(panel, Motion.Standard(Motion.Duration.Short3), {
		Size = UDim2.fromOffset(self._width, 0),
	})
	tween.Completed:Once(function()
		if not self.IsOpen then
			self.Instance.Visible = false
		end
	end)
	tween:Play()
	self.Closed:Fire()
end

function Menu:Toggle(anchor)
	if self.IsOpen then
		self:Close()
	else
		self:Open(anchor)
	end
end

function Menu:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Menu:Destroy()
	Elevation.Remove(self._panel)
	self._itemMaid:DoCleaning()
	self._maid:Destroy()
	self.Selected:DisconnectAll()
	self.Closed:DisconnectAll()
end

return Menu
