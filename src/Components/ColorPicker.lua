--[[
	Color picker. M3 has no color picker component, so this one is built
	from M3 parts: a saturation / value square, a hue bar, an optional
	opacity bar, a preview + hex field, and optional swatches. Use it inline
	or as a dialog (Cancel restores the color it opened with).

	local picker = MD3.ColorPicker.new({
		Value = Color3.fromHex("#6750A4"),
		Transparency = 0,             -- given: adds the opacity bar
		Swatches = true,              -- or a list of Color3 / hex strings
		Parent = frame,
	})
	picker.Changed:Connect(function(color, transparency) end)

	local dialog = MD3.ColorPicker.new({ Variant = "Dialog", Title = "Accent color", Parent = screenGui })
	dialog.Confirmed:Connect(function(color, transparency) end)
	dialog:Show()
]]
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local Elevation = require(Root.Core.Elevation)
local Common = require(script.Parent.Common)
local Button = require(script.Parent.Button)

local ColorPicker = {}
ColorPicker.__index = ColorPicker

local AREA_HEIGHT = 160
local BAR = 16
local SWATCH = 28

-- Material palette 500s, plus black and white.
ColorPicker.DefaultSwatches = {
	"#F44336", "#E91E63", "#9C27B0", "#673AB7", "#3F51B5", "#2196F3", "#03A9F4", "#00BCD4",
	"#009688", "#4CAF50", "#8BC34A", "#CDDC39", "#FFEB3B", "#FFC107", "#FF9800", "#FF5722",
	"#795548", "#9E9E9E", "#607D8B", "#000000", "#FFFFFF",
}

local function toColor(value): Color3?
	if typeof(value) == "Color3" then
		return value
	elseif type(value) == "string" then
		local ok, color = pcall(Color3.fromHex, (value:gsub("[^%x]", "")))
		if ok then
			return color
		end
	end
	return nil
end

function ColorPicker.new(props)
	props = props or {}
	local self = setmetatable({}, ColorPicker)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._dialog = props.Variant == "Dialog"
	self._alpha = props.Transparency ~= nil or props.Alpha == true
	self.Value = toColor(props.Value or props.Default) or Color3.new(1, 1, 1)
	self.Transparency = if self._alpha then math.clamp(props.Transparency or 0, 0, 1) else 0
	self._hue, self._sat, self._val = self.Value:ToHSV()
	self._buttons = {}
	self._swatches = {}
	self.IsOpen = false
	self.Changed = Signal.new()
	self.Confirmed = Signal.new()
	self.Dismissed = Signal.new()

	local holder -- what the picker's rows go in
	if self._dialog then
		local root = Create("Frame") {
			Name = props.Name or "MD3ColorPickerDialog",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			ZIndex = props.ZIndex or 900,
		}
		self.Instance = root
		self._scrim = Common.Scrim(root, root.ZIndex, function()
			self:_cancel()
		end, self._maid)
		local card = Create("TextButton") { -- catches taps so they don't reach the scrim
			Name = "Card",
			AutoButtonColor = false,
			Text = "",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(props.Width or 328, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = root.ZIndex + 1,
			Parent = root,
		}
		Shape.Corner(Shape.ExtraLarge, card)
		Create("UIPadding") {
			PaddingTop = UDim.new(0, 24),
			PaddingBottom = UDim.new(0, 16),
			PaddingLeft = UDim.new(0, 24),
			PaddingRight = UDim.new(0, 24),
			Parent = card,
		}
		Create("UIListLayout") { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 16), Parent = card }
		self._card = card
		self._title = Create("TextLabel") {
			Name = "Title",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 32),
			Text = props.Title or "Choose a color",
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
			ZIndex = card.ZIndex,
			Parent = card,
		}
		Typography.Apply(self._title, "HeadlineSmall")
		holder = Create("Frame") {
			Name = "Picker",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			ZIndex = card.ZIndex,
			Parent = card,
		}
		local actions = Create("Frame") {
			Name = "Actions",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
			LayoutOrder = 3,
			ZIndex = card.ZIndex,
			Parent = card,
		}
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 8),
			Parent = actions,
		}
		local cancel = Button.new({ Text = props.CancelText or "Cancel", Variant = "Text", Theme = self._theme, LayoutOrder = 1, Parent = actions })
		local ok = Button.new({ Text = props.ConfirmText or "OK", Variant = "Text", Theme = self._theme, LayoutOrder = 2, Parent = actions })
		self._buttons = { cancel, ok }
		cancel.Activated:Connect(function()
			self:_cancel()
		end)
		ok.Activated:Connect(function()
			self.Confirmed:Fire(self.Value, self.Transparency)
			self:Hide()
		end)
	else
		holder = Create("Frame") {
			Name = props.Name or "MD3ColorPicker",
			BackgroundTransparency = 1,
			Size = props.Size or UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = props.LayoutOrder or 0,
		}
		self.Instance = holder
	end
	Create("UIListLayout") { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12), Parent = holder }
	self:_build(holder, props)

	self:_paint()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_paint()
	end))
	self._maid:GiveTask(self.Instance)
	if props.Parent then
		self.Instance.Parent = props.Parent
	end
	return self
end

function ColorPicker:_build(holder: Frame, props)
	local z = holder.ZIndex

	-- Saturation (x) / value (y) square: the hue, a white -> clear gradient
	-- left to right, then a clear -> black one top to bottom. Hue bar beside.
	local area = Create("Frame") {
		Name = "Area",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, props.Height or AREA_HEIGHT),
		LayoutOrder = 1,
		Parent = holder,
	}
	local sv = Create("TextButton") {
		Name = "SaturationValue",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		Size = UDim2.new(1, -(BAR + 12), 1, 0),
		ZIndex = z,
		Parent = area,
	}
	Shape.Corner(Shape.Medium, sv)
	for i, spec in { { Color3.new(1, 1, 1), 0, { 0, 1 } }, { Color3.new(0, 0, 0), 90, { 1, 0 } } } do
		local layer = Create("Frame") {
			Name = if i == 1 then "Saturation" else "Value",
			BackgroundColor3 = spec[1],
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = z,
			[1] = Create("UIGradient") {
				Rotation = spec[2],
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, spec[3][1]),
					NumberSequenceKeypoint.new(1, spec[3][2]),
				}),
			},
			Parent = sv,
		}
		Shape.Corner(Shape.Medium, layer)
	end
	self._svCursor = Create("Frame") {
		Name = "Cursor",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BorderSizePixel = 0,
		ZIndex = z + 2,
		[1] = Create("UICorner") { CornerRadius = UDim.new(1, 0) },
		[2] = Create("UIStroke") { Color = Color3.new(1, 1, 1), Thickness = 2 },
		Parent = sv,
	}
	self._sv = sv

	local hueKeypoints = {}
	for i = 0, 6 do
		table.insert(hueKeypoints, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1)))
	end
	local hue = Create("TextButton") {
		Name = "Hue",
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, BAR, 1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = z,
		[1] = Create("UIGradient") { Rotation = 90, Color = ColorSequence.new(hueKeypoints) },
		Parent = area,
	}
	Shape.Corner(Shape.Full, hue)
	self._hueCursor = Create("Frame") {
		Name = "Cursor",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(1, 6, 0, 6),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = z + 2,
		[1] = Create("UICorner") { CornerRadius = UDim.new(1, 0) },
		Parent = hue,
	}
	self._hueStroke = Create("UIStroke") { Thickness = 1, Parent = self._hueCursor }
	self._hueBar = hue

	-- Opacity: the color fading in over a neutral track.
	if self._alpha then
		local bar = Create("TextButton") {
			Name = "Opacity",
			AutoButtonColor = false,
			Text = "",
			Size = UDim2.new(1, 0, 0, BAR),
			BorderSizePixel = 0,
			LayoutOrder = 2,
			ZIndex = z,
			Parent = holder,
		}
		Shape.Corner(Shape.Full, bar)
		self._alphaFill = Create("Frame") {
			Name = "Fill",
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = z,
			[1] = Create("UIGradient") {
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }),
			},
			Parent = bar,
		}
		Shape.Corner(Shape.Full, self._alphaFill)
		self._alphaCursor = Create("Frame") {
			Name = "Cursor",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(6, BAR + 6),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			ZIndex = z + 2,
			[1] = Create("UICorner") { CornerRadius = UDim.new(1, 0) },
			Parent = bar,
		}
		self._alphaStroke = Create("UIStroke") { Thickness = 1, Parent = self._alphaCursor }
		self._alphaBar = bar
	end

	-- Preview, hex field, RGB readout.
	local info = Create("Frame") {
		Name = "Info",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 3,
		Parent = holder,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		Parent = info,
	}
	self._preview = Create("Frame") {
		Name = "Preview",
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(40, 40),
		LayoutOrder = 1,
		ZIndex = z,
		Parent = info,
	}
	Shape.Corner(Shape.Medium, self._preview)
	self._previewStroke = Create("UIStroke") { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Parent = self._preview }
	local hex = Create("TextBox") {
		Name = "Hex",
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Size = UDim2.fromOffset(112, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		ZIndex = z,
		Parent = info,
	}
	Shape.Corner(Shape.ExtraSmall, hex)
	Create("UIPadding") { PaddingLeft = UDim.new(0, 12), Parent = hex }
	Typography.Apply(hex, "BodyLarge")
	self._hexStroke = Create("UIStroke") { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Parent = hex }
	self._hex = hex
	self._rgb = Create("TextLabel") {
		Name = "RGB",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(40 + 112 + 24), 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		LayoutOrder = 3,
		ZIndex = z,
		Parent = info,
	}
	Typography.Apply(self._rgb, "BodySmall")

	-- Swatches
	local swatches = props.Swatches
	if swatches == true then
		swatches = ColorPicker.DefaultSwatches
	end
	if type(swatches) == "table" and #swatches > 0 then
		local grid = Create("Frame") {
			Name = "Swatches",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 4,
			Parent = holder,
		}
		Create("UIGridLayout") {
			CellSize = UDim2.fromOffset(SWATCH, SWATCH),
			CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = grid,
		}
		for i, value in swatches do
			local color = toColor(value)
			if color then
				local swatch = Create("TextButton") {
					Name = "Swatch" .. i,
					AutoButtonColor = false,
					Text = "",
					BorderSizePixel = 0,
					BackgroundColor3 = color,
					LayoutOrder = i,
					ZIndex = z,
					Parent = grid,
				}
				Shape.Corner(Shape.Full, swatch)
				local ring = Create("UIStroke") { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Parent = swatch }
				table.insert(self._swatches, { Button = swatch, Color = color, Ring = ring })
				self._maid:GiveTask(swatch.Activated:Connect(function()
					self:_set(color, nil, true)
				end))
			end
		end
	end

	self:_bindInput()
end

function ColorPicker:_bindInput()
	local dragging = nil
	local function update(input)
		local position = input.Position
		if dragging == "sv" then
			local pos, size = self._sv.AbsolutePosition, self._sv.AbsoluteSize
			self._sat = math.clamp((position.X - pos.X) / math.max(size.X, 1), 0, 1)
			self._val = 1 - math.clamp((position.Y - pos.Y) / math.max(size.Y, 1), 0, 1)
		elseif dragging == "hue" then
			local pos, size = self._hueBar.AbsolutePosition, self._hueBar.AbsoluteSize
			self._hue = math.clamp((position.Y - pos.Y) / math.max(size.Y, 1), 0, 0.999)
		elseif dragging == "alpha" then
			local pos, size = self._alphaBar.AbsolutePosition, self._alphaBar.AbsoluteSize
			self.Transparency = 1 - math.clamp((position.X - pos.X) / math.max(size.X, 1), 0, 1)
		end
		self.Value = Color3.fromHSV(self._hue, self._sat, self._val)
		self:_paint()
		self.Changed:Fire(self.Value, self.Transparency)
	end
	local function start(name)
		return function(input)
			if Common.IsPress(input) then
				dragging = name
				update(input)
			end
		end
	end
	self._maid:GiveTask(self._sv.InputBegan:Connect(start("sv")))
	self._maid:GiveTask(self._hueBar.InputBegan:Connect(start("hue")))
	if self._alphaBar then
		self._maid:GiveTask(self._alphaBar.InputBegan:Connect(start("alpha")))
	end
	self._maid:GiveTask(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			update(input)
		end
	end))
	self._maid:GiveTask(UserInputService.InputEnded:Connect(function(input)
		if Common.IsPress(input) then
			dragging = nil
		end
	end))
	self._maid:GiveTask(self._hex.FocusLost:Connect(function()
		local color = toColor(self._hex.Text)
		if color then
			self:_set(color, nil, true)
		else
			self:_paint()
		end
	end))
end

-- Sets the color (and transparency); `notify` fires Changed.
function ColorPicker:_set(color: Color3, transparency: number?, notify: boolean?)
	self.Value = color
	if transparency ~= nil and self._alpha then
		self.Transparency = math.clamp(transparency, 0, 1)
	end
	-- Keep the hue for greys, which have none of their own.
	local h, s, v = color:ToHSV()
	if s > 0 then
		self._hue = h
	end
	self._sat, self._val = s, v
	self:_paint()
	if notify then
		self.Changed:Fire(self.Value, self.Transparency)
	end
end

function ColorPicker:_paint()
	local c = self._theme.Colors
	local color = self.Value
	self._sv.BackgroundColor3 = Color3.fromHSV(self._hue, 1, 1)
	self._svCursor.BackgroundColor3 = color
	self._svCursor.Position = UDim2.fromScale(self._sat, 1 - self._val)
	self._hueCursor.Position = UDim2.fromScale(0.5, self._hue)
	self._hueStroke.Color = c.Outline
	self._preview.BackgroundColor3 = color
	self._preview.BackgroundTransparency = self.Transparency
	self._previewStroke.Color = c.OutlineVariant
	self._hex.Text = "#" .. string.upper(color:ToHex())
	self._hex.BackgroundColor3 = c.SurfaceContainerHighest
	self._hex.TextColor3 = c.OnSurface
	self._hexStroke.Color = c.Outline
	local text = string.format("RGB %d, %d, %d", math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255))
	if self._alpha then
		self._alphaBar.BackgroundColor3 = c.OutlineVariant
		self._alphaFill.BackgroundColor3 = color
		self._alphaCursor.Position = UDim2.fromScale(1 - self.Transparency, 0.5)
		self._alphaStroke.Color = c.Outline
		text ..= string.format("\nOpacity %d%%", math.round((1 - self.Transparency) * 100))
	end
	self._rgb.Text = text
	self._rgb.TextColor3 = c.OnSurfaceVariant
	local hex = color:ToHex()
	for _, swatch in self._swatches do
		local selected = swatch.Color:ToHex() == hex
		swatch.Ring.Color = if selected then c.OnSurface else c.OutlineVariant
		swatch.Ring.Thickness = if selected then 3 else 1
	end
	if self._card then
		self._card.BackgroundColor3 = c.SurfaceContainerHigh
		self._title.TextColor3 = c.OnSurface
		self._scrim.BackgroundColor3 = c.Scrim
	end
end

-- Sets the color without firing Changed (a hex string works too).
function ColorPicker:SetValue(color, transparency: number?)
	local value = toColor(color)
	if value then
		self:_set(value, transparency, false)
	end
end

function ColorPicker:GetValue(): (Color3, number)
	return self.Value, self.Transparency
end

function ColorPicker:SetTransparency(transparency: number)
	self:_set(self.Value, transparency, false)
end

-- Dialog variant: opens it; Cancel / a tap outside restores this color.
function ColorPicker:Show()
	if not self._dialog then
		return
	end
	if not self.Instance.Parent then
		warn("[MD3] ColorPicker dialog needs props.Parent")
		return
	end
	self.IsOpen = true
	self._opened = { self.Value, self.Transparency }
	self.Instance.Visible = true
	self._scrim.BackgroundTransparency = 1
	TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Short3), { BackgroundTransparency = 0.68 }):Play()
	Elevation.Apply(self._card, 3, self._theme.Colors.Shadow, Shape.ExtraLarge)
end

function ColorPicker:Hide()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	Elevation.Remove(self._card)
	self.Instance.Visible = false
	self.Dismissed:Fire()
end

function ColorPicker:_cancel()
	if self._opened then
		local color, transparency = self._opened[1], self._opened[2]
		local changed = color ~= self.Value or transparency ~= self.Transparency
		self:_set(color, transparency, changed)
	end
	self:Hide()
end

function ColorPicker:SetTheme(theme)
	self._theme = theme
	self:_paint()
	for _, btn in self._buttons do
		btn:SetTheme(theme)
	end
end

function ColorPicker:Destroy()
	if self._card then
		Elevation.Remove(self._card)
	end
	for _, btn in self._buttons do
		btn:Destroy()
	end
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Confirmed:DisconnectAll()
	self.Dismissed:DisconnectAll()
end

return ColorPicker
