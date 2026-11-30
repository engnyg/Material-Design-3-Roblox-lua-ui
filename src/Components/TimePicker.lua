--[[
	Material 3 Time picker: a dialog with hour / minute boxes, an AM / PM
	selector (12-hour) and a clock dial to drag on, or text fields instead
	of the dial ("Input" mode; the keyboard button switches).

	local picker = MD3.TimePicker.new({
		Hour = 9, Minute = 30,       -- 0-23
		Is24Hour = false,
		Mode = "Dial",               -- or "Input"
		Parent = screenGui,
	})
	picker.Confirmed:Connect(function(hour, minute) end)   -- hour 0-23
	picker:Show()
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
local StateLayer = require(Root.Core.StateLayer)
local Common = require(script.Parent.Common)
local Button = require(script.Parent.Button)

local TimePicker = {}
TimePicker.__index = TimePicker

local DIAL = 256 -- md.comp.time-picker.clock-dial.container.size
local HANDLE = 48 -- selector handle
local OUTER = 100 -- radius of the outer ring of numbers
local INNER = 64 -- radius of the inner ring (24-hour 00 / 13-23)
local BOX = Vector2.new(96, 80) -- time-selector container
local PERIOD = Vector2.new(52, 80)

local function pad(n: number): string
	return string.format("%02d", n)
end

function TimePicker.new(props)
	props = props or {}
	local self = setmetatable({}, TimePicker)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._is24 = props.Is24Hour == true
	self._hour = math.clamp(props.Hour or 0, 0, 23)
	self._minute = math.clamp(props.Minute or 0, 0, 59)
	self._mode = props.Mode or "Dial"
	self._selecting = "Hour" -- which box the dial edits
	self._buttons = {}
	self.IsOpen = false
	self.Confirmed = Signal.new()
	self.Dismissed = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3TimePicker",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = props.ZIndex or 900,
	}
	self.Instance = root
	self._maid:GiveTask(root)
	self._scrim = Common.Scrim(root, root.ZIndex, function()
		self:Hide()
	end, self._maid)

	local card = Create("TextButton") {
		Name = "Card",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(328, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	Shape.Corner(Shape.ExtraLarge, card)
	Create("UIPadding") {
		PaddingTop = UDim.new(0, 24),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 24),
		PaddingRight = UDim.new(0, 24),
		Parent = card,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 20),
		Parent = card,
	}
	self._card = card
	local z = card.ZIndex

	self._headline = Create("TextLabel") {
		Name = "Headline",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 16),
		Text = props.Title or (if self._mode == "Input" then "Enter time" else "Select time"),
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 1,
		ZIndex = z,
		Parent = card,
	}
	Typography.Apply(self._headline, "LabelMedium")

	-- Time row: [hour] : [minute] [AM/PM]
	local row = Create("Frame") {
		Name = "Time",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, BOX.Y),
		LayoutOrder = 2,
		ZIndex = z,
		Parent = card,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, 0),
		Parent = row,
	}
	local function timeBox(name, order)
		local box = Create("TextButton") {
			Name = name,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(BOX.X, BOX.Y),
			Text = "",
			LayoutOrder = order,
			ZIndex = z,
			Parent = row,
		}
		Shape.Corner(Shape.Small, box)
		Typography.Apply(box, "DisplayLarge")
		-- Input mode edits the number in a TextBox over the button.
		local input = Create("TextBox") {
			Name = "Input",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ClearTextOnFocus = true,
			Text = "",
			Visible = false,
			ZIndex = z + 1,
			Parent = box,
		}
		Typography.Apply(input, "DisplayMedium")
		local layer = StateLayer.new(box, Color3.new(1, 1, 1), Shape.Small)
		self._maid:GiveTask(layer)
		Common.BindPress(self._maid, box, layer)
		return { Box = box, Input = input, Layer = layer }
	end
	self._hourBox = timeBox("Hour", 1)
	self._separator = Create("TextLabel") {
		Name = "Separator",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(24, BOX.Y),
		Text = ":",
		LayoutOrder = 2,
		ZIndex = z,
		Parent = row,
	}
	Typography.Apply(self._separator, "DisplayLarge")
	self._minuteBox = timeBox("Minute", 3)
	self._maid:GiveTask(self._hourBox.Box.Activated:Connect(function()
		self:_select("Hour")
	end))
	self._maid:GiveTask(self._minuteBox.Box.Activated:Connect(function()
		self:_select("Minute")
	end))
	for _, entry in { { self._hourBox, "Hour" }, { self._minuteBox, "Minute" } } do
		local box, which = entry[1], entry[2]
		self._maid:GiveTask(box.Input.Focused:Connect(function()
			if self._selecting ~= which then
				self._selecting = which
				self:_render()
			end
		end))
		self._maid:GiveTask(box.Input.FocusLost:Connect(function()
			self:_commitInput(which, box.Input.Text)
		end))
	end

	-- AM / PM (12-hour only): a vertical pair, outlined.
	if not self._is24 then
		Create("Frame") { Name = "Gap", BackgroundTransparency = 1, Size = UDim2.fromOffset(12, 1), LayoutOrder = 4, Parent = row }
		local period = Create("Frame") {
			Name = "Period",
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(PERIOD.X, PERIOD.Y),
			ClipsDescendants = true,
			LayoutOrder = 5,
			ZIndex = z,
			Parent = row,
		}
		Shape.Corner(Shape.Small, period)
		self._periodStroke = Create("UIStroke") { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Parent = period }
		self._periodDivider = Create("Frame") {
			Name = "Divider",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = z + 2,
			Parent = period,
		}
		local function half(text, top)
			local btn = Create("TextButton") {
				Name = text,
				AutoButtonColor = false,
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0, if top then 0 else 0.5),
				Size = UDim2.fromScale(1, 0.5),
				Text = text,
				ZIndex = z + 1,
				Parent = period,
			}
			Typography.Apply(btn, "TitleMedium")
			self._maid:GiveTask(btn.Activated:Connect(function()
				local pm = not top
				if pm ~= (self._hour >= 12) then
					self._hour = (self._hour + 12) % 24
					self:_render()
				end
			end))
			return btn
		end
		self._am = half("AM", true)
		self._pm = half("PM", false)
	end

	-- Dial
	local dial = Create("Frame") {
		Name = "Dial",
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(DIAL, DIAL),
		LayoutOrder = 3,
		ZIndex = z,
		Parent = card,
	}
	Shape.Corner(Shape.Full, dial)
	self._dial = dial
	self._track = Create("Frame") {
		Name = "Track",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(2, OUTER),
		ZIndex = z + 1,
		Parent = dial,
	}
	self._center = Create("Frame") {
		Name = "Center",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		ZIndex = z + 1,
		Parent = dial,
	}
	Shape.Corner(Shape.Full, self._center)
	self._handle = Create("Frame") {
		Name = "Handle",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(HANDLE, HANDLE),
		ZIndex = z + 1,
		Parent = dial,
	}
	Shape.Corner(Shape.Full, self._handle)
	self._labels = {}
	for i = 1, (if self._is24 then 24 else 12) do
		local label = Create("TextLabel") {
			Name = "Number" .. i,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(HANDLE, HANDLE),
			ZIndex = z + 2,
			Parent = dial,
		}
		Typography.Apply(label, "BodyLarge")
		table.insert(self._labels, label)
	end
	self:_bindDial()

	-- Footer: mode switch on the left, Cancel / OK on the right.
	local footer = Create("Frame") {
		Name = "Footer",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 12, 0, 48),
		LayoutOrder = 4,
		ZIndex = z,
		Parent = card,
	}
	local modeButton = Create("TextButton") {
		Name = "Mode",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -12, 0.5, 0),
		Size = UDim2.fromOffset(48, 48),
		ZIndex = z,
		Parent = footer,
	}
	Shape.Corner(Shape.Full, modeButton)
	self._modeIcon = Common.Icon(if self._mode == "Input" then "schedule" else "keyboard", 24, modeButton, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = z + 3,
	})
	self._modeLayer = StateLayer.new(modeButton, Color3.new(1, 1, 1), Shape.Full)
	self._maid:GiveTask(self._modeLayer)
	Common.BindPress(self._maid, modeButton, self._modeLayer)
	self._maid:GiveTask(modeButton.Activated:Connect(function()
		self:SetMode(if self._mode == "Input" then "Dial" else "Input")
	end))
	local actions = Create("Frame") {
		Name = "Actions",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = z,
		Parent = footer,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		Parent = actions,
	}
	local cancel = Button.new({ Text = props.CancelText or "Cancel", Variant = "Text", Theme = self._theme, LayoutOrder = 1, Parent = actions })
	local ok = Button.new({ Text = props.ConfirmText or "OK", Variant = "Text", Theme = self._theme, LayoutOrder = 2, Parent = actions })
	self._buttons = { cancel, ok }
	cancel.Activated:Connect(function()
		self:Hide()
	end)
	ok.Activated:Connect(function()
		self.Confirmed:Fire(self._hour, self._minute)
		self:Hide()
	end)

	self:SetMode(self._mode)
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render()
	end))
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

-- Dial geometry: value -> angle (degrees clockwise from 12 o'clock) and ring radius.
function TimePicker:_dialPoint(): (number, number)
	if self._selecting == "Minute" then
		return self._minute * 6, OUTER
	end
	local hour = self._hour
	if self._is24 then
		-- Outer ring 12, 1-11; inner ring 00, 13-23.
		local inner = hour == 0 or hour > 12
		return (hour % 12) * 30, if inner then INNER else OUTER
	end
	return (hour % 12) * 30, OUTER
end

local function polar(angle: number, radius: number): UDim2
	local r = math.rad(angle)
	return UDim2.new(0.5, radius * math.sin(r), 0.5, -radius * math.cos(r))
end

function TimePicker:_bindDial()
	local dial = self._dial
	local dragging = false
	local function apply(position)
		local size = dial.AbsoluteSize
		if size.X <= 0 then
			return
		end
		local scale = size.X / DIAL
		local dx = (position.X - dial.AbsolutePosition.X) / scale - DIAL / 2
		local dy = (position.Y - dial.AbsolutePosition.Y) / scale - DIAL / 2
		local angle = math.deg(math.atan2(dx, -dy)) % 360
		if self._selecting == "Minute" then
			self._minute = math.round(angle / 6) % 60
		else
			local hour12 = math.round(angle / 30) % 12
			local pm = self._hour >= 12
			if self._is24 then
				local inner = math.sqrt(dx * dx + dy * dy) < (INNER + OUTER) / 2
				if inner then
					self._hour = if hour12 == 0 then 0 else hour12 + 12
				else
					self._hour = if hour12 == 0 then 12 else hour12
				end
			else
				self._hour = hour12 + (if pm then 12 else 0)
			end
		end
		self:_render()
	end
	self._maid:GiveTask(dial.InputBegan:Connect(function(input)
		if Common.IsPress(input) and self._mode == "Dial" then
			dragging = true
			apply(input.Position)
		end
	end))
	self._maid:GiveTask(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			apply(input.Position)
		end
	end))
	self._maid:GiveTask(UserInputService.InputEnded:Connect(function(input)
		if dragging and Common.IsPress(input) then
			dragging = false
			if self._selecting == "Hour" then
				self:_select("Minute") -- picking an hour moves on to minutes
			end
		end
	end))
end

function TimePicker:_select(which: string)
	self._selecting = which
	if self._mode == "Input" then
		local entry = if which == "Hour" then self._hourBox else self._minuteBox
		pcall(function()
			entry.Input:CaptureFocus()
		end)
	end
	self:_render()
end

function TimePicker:_commitInput(which: string, text: string)
	local number = tonumber(text)
	if number then
		number = math.floor(number)
		if which == "Minute" then
			self._minute = math.clamp(number, 0, 59)
		elseif self._is24 then
			self._hour = math.clamp(number, 0, 23)
		else
			local pm = self._hour >= 12
			local hour12 = math.clamp(number, 1, 12) % 12
			self._hour = hour12 + (if pm then 12 else 0)
		end
	end
	self:_render()
end

function TimePicker:_displayHour(): string
	if self._is24 then
		return pad(self._hour)
	end
	local h = self._hour % 12
	return tostring(if h == 0 then 12 else h)
end

function TimePicker:_render()
	local c = self._theme.Colors
	self._card.BackgroundColor3 = c.SurfaceContainerHigh
	self._scrim.BackgroundColor3 = c.Scrim
	self._headline.TextColor3 = c.OnSurfaceVariant
	self._separator.TextColor3 = c.OnSurface

	local input = self._mode == "Input"
	for _, entry in { { self._hourBox, "Hour", self:_displayHour() }, { self._minuteBox, "Minute", pad(self._minute) } } do
		local box, which, text = entry[1], entry[2], entry[3]
		local selected = self._selecting == which
		box.Box.BackgroundColor3 = if selected then c.PrimaryContainer else c.SurfaceContainerHighest
		box.Box.TextColor3 = if selected then c.OnPrimaryContainer else c.OnSurface
		box.Box.Text = if input then "" else text
		box.Input.Visible = input
		box.Input.TextColor3 = box.Box.TextColor3
		box.Input.PlaceholderText = text
		box.Input.PlaceholderColor3 = c.OnSurfaceVariant
		box.Layer:SetColor(box.Box.TextColor3)
	end

	if self._am then
		local pm = self._hour >= 12
		self._periodStroke.Color = c.Outline
		self._periodDivider.BackgroundColor3 = c.Outline
		for _, entry in { { self._am, not pm }, { self._pm, pm } } do
			local btn, selected = entry[1], entry[2]
			btn.BackgroundColor3 = c.TertiaryContainer
			btn.BackgroundTransparency = if selected then 0 else 1
			btn.TextColor3 = if selected then c.OnTertiaryContainer else c.OnSurfaceVariant
		end
	end

	-- Dial: numbers, then the selector on top of the current value.
	local dial = self._dial
	dial.Visible = not input
	dial.BackgroundColor3 = c.SurfaceContainerHighest
	local angle, radius = self:_dialPoint()
	local minuteMode = self._selecting == "Minute"
	for i, label in self._labels do
		local value, ring
		if minuteMode then
			label.Visible = i <= 12
			value = ((i - 1) * 5)
			label.Text = pad(value)
			ring = OUTER
			label.Position = polar((i - 1) * 30, ring)
		elseif self._is24 then
			label.Visible = true
			local position = (i - 1) % 12
			local inner = i > 12
			value = if inner then (if position == 0 then 0 else position + 12) else (if position == 0 then 12 else position)
			label.Text = if inner then pad(value) else tostring(value)
			ring = if inner then INNER else OUTER
			label.Position = polar(position * 30, ring)
			Typography.Apply(label, if inner then "BodyMedium" else "BodyLarge")
		else
			label.Visible = true
			local position = i % 12
			value = if position == 0 then 12 else position
			label.Text = tostring(value)
			ring = OUTER
			label.Position = polar(position * 30, ring)
		end
		-- The label under the handle reads on the primary color.
		local under = label.Visible and label.Position == polar(angle, radius)
		label.TextColor3 = if under then c.OnPrimary else c.OnSurface
	end
	self._handle.BackgroundColor3 = c.Primary
	self._handle.Position = polar(angle, radius)
	self._track.BackgroundColor3 = c.Primary
	self._track.Size = UDim2.fromOffset(2, radius)
	self._track.Position = polar(angle, radius / 2)
	self._track.Rotation = angle
	self._center.BackgroundColor3 = c.Primary

	Common.SetIconColor(self._modeIcon, c.OnSurfaceVariant)
	self._modeLayer:SetColor(c.OnSurfaceVariant)
end

function TimePicker:SetMode(mode: string)
	self._mode = mode
	Common.SetIcon(self._modeIcon, if mode == "Input" then "schedule" else "keyboard")
	self._headline.Text = if mode == "Input" then "Enter time" else "Select time"
	self:_render()
end

function TimePicker:SetTime(hour: number, minute: number)
	self._hour = math.clamp(hour, 0, 23)
	self._minute = math.clamp(minute, 0, 59)
	self:_render()
end

function TimePicker:GetTime(): (number, number)
	return self._hour, self._minute
end

function TimePicker:Show()
	if not self.Instance.Parent then
		warn("[MD3] TimePicker:Show needs props.Parent")
		return
	end
	self.IsOpen = true
	self._selecting = "Hour"
	self:_render()
	self.Instance.Visible = true
	self._scrim.BackgroundTransparency = 1
	TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Short3), { BackgroundTransparency = 0.68 }):Play()
	Elevation.Apply(self._card, 3, self._theme.Colors.Shadow, Shape.ExtraLarge)
end

function TimePicker:Hide()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	Elevation.Remove(self._card)
	self.Instance.Visible = false
	self.Dismissed:Fire()
end

function TimePicker:SetTheme(theme)
	self._theme = theme
	self:_render()
	for _, btn in self._buttons do
		btn:SetTheme(theme)
	end
end

function TimePicker:Destroy()
	Elevation.Remove(self._card)
	for _, btn in self._buttons do
		btn:Destroy()
	end
	self._maid:Destroy()
	self.Confirmed:DisconnectAll()
	self.Dismissed:DisconnectAll()
end

return TimePicker
