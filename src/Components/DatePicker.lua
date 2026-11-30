--[[
	Material 3 Date picker. "Modal" (default): a dialog with a headline of
	the chosen date, a month grid and Cancel / OK. "Docked": the same
	calendar as a small popup under a field (pass Anchor to :Show).
	Range = true picks a start and an end date.

	local picker = MD3.DatePicker.new({
		Title = "Select date",
		Value = { Year = 2026, Month = 11, Day = 30 },   -- default: today
		Range = false,
		Parent = screenGui,
	})
	picker.Confirmed:Connect(function(date) print(date.Year, date.Month, date.Day) end)
	-- Range: Confirmed(startDate, endDate)
	picker:Show()

	Names default to English; pass MonthNames (12) / WeekdayNames (7, from
	Sunday) to localize, and FirstDayOfWeek = 2 to start weeks on Monday.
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
local Button = require(script.Parent.Button)

local DatePicker = {}
DatePicker.__index = DatePicker

local WIDTH = 360
local CELL = 48 -- grid cell; the day circle is 40
local DAY = 40
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

local function isLeap(year: number): boolean
	return (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
end

local function daysIn(year: number, month: number): number
	local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
	if month == 2 and isLeap(year) then
		return 29
	end
	return days[month]
end

-- 0 = Sunday .. 6 = Saturday (Sakamoto's method).
local function weekday(year: number, month: number, day: number): number
	local t = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
	if month < 3 then
		year -= 1
	end
	return (year + year // 4 - year // 100 + year // 400 + t[month] + day) % 7
end

-- The first `count` characters of `text` (UTF-8 aware, so localized
-- names don't get cut mid-character).
local function prefix(text: string, count: number): string
	local stop = utf8.offset(text, count + 1)
	return if stop then string.sub(text, 1, stop - 1) else text
end

local function key(date): number
	return date.Year * 10000 + date.Month * 100 + date.Day
end

local function toDate(value)
	if type(value) == "number" then
		local t = os.date("*t", value)
		return { Year = t.year, Month = t.month, Day = t.day }
	elseif type(value) == "table" and value.Year then
		return { Year = value.Year, Month = value.Month, Day = value.Day }
	end
	return nil
end

local function today()
	local t = os.date("*t")
	return { Year = t.year, Month = t.month, Day = t.day }
end

DatePicker.DaysInMonth = daysIn
DatePicker.Weekday = weekday

function DatePicker.new(props)
	props = props or {}
	local self = setmetatable({}, DatePicker)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._docked = props.Variant == "Docked"
	self._range = props.Range == true
	self._months = props.MonthNames or MONTHS
	self._weekdays = props.WeekdayNames or WEEKDAYS
	self._firstDay = (props.FirstDayOfWeek or 1) - 1 -- 0 = Sunday
	self._minYear = props.MinYear or 1900
	self._maxYear = props.MaxYear or 2100
	self._today = today()
	self._buttons = {}
	self.IsOpen = false
	self.Confirmed = Signal.new()
	self.Dismissed = Signal.new()

	local value = toDate(props.Value) or (if self._range then nil else table.clone(self._today))
	self._value = value
	self._start = toDate(props.Start)
	self._finish = toDate(props.End)
	local shown = value or self._start or self._today
	self._year, self._month = shown.Year, shown.Month
	self._yearMode = false

	-- Full-screen holder: scrim (modal) / click catcher (docked) + the card.
	local root = Create("Frame") {
		Name = props.Name or "MD3DatePicker",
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

	local card = Create("TextButton") { -- a button so taps on it don't reach the scrim
		Name = "Card",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		AnchorPoint = if self._docked then Vector2.new(0, 0) else Vector2.new(0.5, 0.5),
		Position = if self._docked then UDim2.fromOffset(0, 0) else UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	Shape.Corner(if self._docked then Shape.Large else Shape.ExtraLarge, card)
	Create("UIListLayout") { SortOrder = Enum.SortOrder.LayoutOrder, Parent = card }
	Create("UIPadding") { PaddingBottom = UDim.new(0, 8), Parent = card }
	self._card = card
	local z = card.ZIndex

	-- Header (modal only): supporting text + the chosen date.
	if not self._docked then
		local header = Create("Frame") {
			Name = "Header",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, if self._range then 128 else 120),
			LayoutOrder = 1,
			ZIndex = z,
			Parent = card,
		}
		Create("UIPadding") {
			PaddingLeft = UDim.new(0, 24),
			PaddingRight = UDim.new(0, 12),
			PaddingTop = UDim.new(0, 16),
			PaddingBottom = UDim.new(0, 12),
			Parent = header,
		}
		self._supporting = Create("TextLabel") {
			Name = "Supporting",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 20),
			Text = props.Title or (if self._range then "Select dates" else "Select date"),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = z,
			Parent = header,
		}
		Typography.Apply(self._supporting, "LabelLarge")
		self._headline = Create("TextLabel") {
			Name = "Headline",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 40),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = z,
			Parent = header,
		}
		Typography.Apply(self._headline, if self._range then "TitleLarge" else "HeadlineLarge")
		self._headerDivider = Create("Frame") {
			Name = "Divider",
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 1),
			LayoutOrder = 2,
			ZIndex = z,
			Parent = card,
		}
	end

	-- Controls: "Month Year v" ... < >
	local controls = Create("Frame") {
		Name = "Controls",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 56),
		LayoutOrder = 3,
		ZIndex = z,
		Parent = card,
	}
	Create("UIPadding") { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = controls }
	local monthButton = Create("TextButton") {
		Name = "MonthYear",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = z,
		Parent = controls,
	}
	Shape.Corner(Shape.Full, monthButton)
	local monthContent = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = z + 3,
		Parent = monthButton,
	}
	Create("UIPadding") { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 8), Parent = monthContent }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		Parent = monthContent,
	}
	self._monthLabel = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 1,
		ZIndex = z + 3,
		Parent = monthContent,
	}
	Typography.Apply(self._monthLabel, "LabelLarge")
	self._monthArrow = Common.Icon("arrow_drop_down", 18, monthContent, { LayoutOrder = 2, ZIndex = z + 3 })
	self._monthLayer = StateLayer.new(monthButton, Color3.new(1, 1, 1), Shape.Full)
	self._maid:GiveTask(self._monthLayer)
	Common.BindPress(self._maid, monthButton, self._monthLayer)
	self._maid:GiveTask(monthButton.Activated:Connect(function()
		self:_setYearMode(not self._yearMode)
	end))

	local function chevron(name, icon, x, delta)
		local btn = Create("TextButton") {
			Name = name,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, x, 0.5, 0),
			Size = UDim2.fromOffset(48, 48),
			ZIndex = z,
			Parent = controls,
		}
		Shape.Corner(Shape.Full, btn)
		local glyph = Common.Icon(icon, 24, btn, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = z + 3,
		})
		local layer = StateLayer.new(btn, Color3.new(1, 1, 1), Shape.Full)
		self._maid:GiveTask(layer)
		Common.BindPress(self._maid, btn, layer)
		self._maid:GiveTask(btn.Activated:Connect(function()
			self:_shiftMonth(delta)
		end))
		return { Button = btn, Icon = glyph, Layer = layer }
	end
	self._prev = chevron("Previous", "chevron_left", -48, -1)
	self._next = chevron("Next", "chevron_right", 0, 1)

	-- Calendar: weekday initials + a 6 x 7 grid of days.
	local calendar = Create("Frame") {
		Name = "Calendar",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, CELL * 7),
		LayoutOrder = 4,
		ZIndex = z,
		Parent = card,
	}
	self._calendar = calendar
	local gridLeft = (WIDTH - CELL * 7) / 2
	self._weekdayLabels = {}
	for column = 0, 6 do
		local label = Create("TextLabel") {
			Name = "Weekday" .. column,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(gridLeft + column * CELL, 0),
			Size = UDim2.fromOffset(CELL, CELL),
			ZIndex = z,
			Parent = calendar,
		}
		Typography.Apply(label, "BodyLarge")
		table.insert(self._weekdayLabels, label)
	end
	self._cells = {}
	for index = 0, 41 do
		local row, column = index // 7, index % 7
		local cell = Create("Frame") {
			Name = "Cell" .. index,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(gridLeft + column * CELL, CELL * (row + 1)),
			Size = UDim2.fromOffset(CELL, CELL),
			ZIndex = z,
			Parent = calendar,
		}
		-- Range highlight: a band across the cell (or half of it at the ends).
		local band = Create("Frame") {
			Name = "Band",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, DAY),
			Visible = false,
			ZIndex = z,
			Parent = cell,
		}
		local day = Create("TextButton") {
			Name = "Day",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(DAY, DAY),
			Text = "",
			ZIndex = z + 1,
			Parent = cell,
		}
		Shape.Corner(Shape.Full, day)
		Typography.Apply(day, "BodyLarge")
		local stroke = Create("UIStroke") {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 1,
			Enabled = false,
			Parent = day,
		}
		local layer = StateLayer.new(day, Color3.new(1, 1, 1), Shape.Full)
		self._maid:GiveTask(layer)
		local entry = { Cell = cell, Band = band, Day = day, Stroke = stroke, Layer = layer }
		Common.BindPress(self._maid, day, layer, {
			Disabled = function()
				return entry.Date == nil
			end,
		})
		self._maid:GiveTask(day.Activated:Connect(function()
			if entry.Date then
				self:_pick(entry.Date)
			end
		end))
		table.insert(self._cells, entry)
	end

	-- Year selection: replaces the calendar while open.
	local years = Create("ScrollingFrame") {
		Name = "Years",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		CanvasPosition = Vector2.new(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		Visible = false,
		ZIndex = z,
		Parent = calendar,
	}
	Create("UIGridLayout") {
		CellSize = UDim2.fromOffset(72, 36),
		CellPadding = UDim2.fromOffset(32, 16),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = years,
	}
	Create("UIPadding") { PaddingTop = UDim.new(0, 8), Parent = years }
	self._yearsFrame = years
	self._yearButtons = {}
	for year = self._minYear, self._maxYear do
		local btn = Create("TextButton") {
			Name = tostring(year),
			AutoButtonColor = false,
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Text = tostring(year),
			LayoutOrder = year,
			ZIndex = z,
			Parent = years,
		}
		Shape.Corner(Shape.Full, btn)
		Typography.Apply(btn, "BodyLarge")
		self._maid:GiveTask(btn.Activated:Connect(function()
			self._year = year
			self:_setYearMode(false)
		end))
		self._yearButtons[year] = btn
	end

	-- Actions
	local actions = Create("Frame") {
		Name = "Actions",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 48),
		LayoutOrder = 5,
		ZIndex = z,
		Parent = card,
	}
	Create("UIPadding") { PaddingRight = UDim.new(0, 12), Parent = actions }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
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
		self:_confirm()
	end)

	self:_render()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render()
	end))
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function DatePicker:_shiftMonth(delta: number)
	local month = self._month + delta
	local year = self._year
	if month < 1 then
		month, year = 12, year - 1
	elseif month > 12 then
		month, year = 1, year + 1
	end
	if year < self._minYear or year > self._maxYear then
		return
	end
	self._month, self._year = month, year
	self:_render()
end

function DatePicker:_setYearMode(on: boolean)
	self._yearMode = on
	self._yearsFrame.Visible = on
	for _, entry in self._cells do
		entry.Cell.Visible = not on
	end
	for _, label in self._weekdayLabels do
		label.Visible = not on
	end
	self._prev.Button.Visible = not on
	self._next.Button.Visible = not on
	Common.Set(self._monthArrow, { Rotation = if on then 180 else 0 })
	if on then
		-- Bring the shown year into view (rows of 3, 52 px apart).
		local row = (self._year - self._minYear) // 3
		self._yearsFrame.CanvasPosition = Vector2.new(0, math.max(0, row * 52 - 104))
	end
	self:_render()
end

function DatePicker:_pick(date)
	if self._range then
		if not self._start or self._finish or key(date) < key(self._start) then
			self._start, self._finish = date, nil
		else
			self._finish = date
		end
	else
		self._value = date
	end
	self:_render()
end

function DatePicker:_confirm()
	if self._range then
		if not self._start then
			return
		end
		self.Confirmed:Fire(table.clone(self._start), table.clone(self._finish or self._start))
	elseif self._value then
		self.Confirmed:Fire(table.clone(self._value))
	end
	self:Hide()
end

function DatePicker:_headlineText(): string
	local function short(date)
		return `{prefix(self._months[date.Month], 3)} {date.Day}`
	end
	if self._range then
		if not self._start then
			return "Start date – End date"
		end
		return `{short(self._start)} – {if self._finish then short(self._finish) else "End date"}`
	end
	local date = self._value
	if not date then
		return "Selected date"
	end
	local wd = self._weekdays[weekday(date.Year, date.Month, date.Day) + 1]
	return `{prefix(wd, 3)}, {short(date)}`
end

function DatePicker:_render()
	local c = self._theme.Colors
	self._card.BackgroundColor3 = c.SurfaceContainerHigh
	self._scrim.BackgroundColor3 = c.Scrim
	if self._headline then
		self._supporting.TextColor3 = c.OnSurfaceVariant
		self._headline.TextColor3 = c.OnSurfaceVariant
		self._headline.Text = self:_headlineText()
		self._headerDivider.BackgroundColor3 = c.OutlineVariant
	end
	self._monthLabel.Text = `{self._months[self._month]} {self._year}`
	self._monthLabel.TextColor3 = c.OnSurfaceVariant
	Common.SetIconColor(self._monthArrow, c.OnSurfaceVariant)
	self._monthLayer:SetColor(c.OnSurfaceVariant)
	for _, chevron in { self._prev, self._next } do
		Common.SetIconColor(chevron.Icon, c.OnSurfaceVariant)
		chevron.Layer:SetColor(c.OnSurfaceVariant)
	end

	for column = 0, 6 do
		local label = self._weekdayLabels[column + 1]
		local name = self._weekdays[(column + self._firstDay) % 7 + 1]
		label.Text = prefix(name, 1)
		label.TextColor3 = c.OnSurface
	end

	local year, month = self._year, self._month
	local offset = (weekday(year, month, 1) - self._firstDay) % 7
	local count = daysIn(year, month)
	local todayKey = key(self._today)
	local selectedKey = self._value and key(self._value)
	local startKey = self._start and key(self._start)
	local finishKey = self._finish and key(self._finish)
	for index, entry in self._cells do
		local dayNumber = index - offset
		local inMonth = dayNumber >= 1 and dayNumber <= count
		local day = entry.Day
		if not inMonth then
			entry.Date = nil
			day.Text = ""
			day.BackgroundTransparency = 1
			entry.Stroke.Enabled = false
			entry.Band.Visible = false
		else
			local date = { Year = year, Month = month, Day = dayNumber }
			entry.Date = date
			local k = key(date)
			local selected = k == selectedKey or k == startKey or k == finishKey
			local inRange = startKey and finishKey and k > startKey and k < finishKey
			day.Text = tostring(dayNumber)
			day.BackgroundColor3 = c.Primary
			day.BackgroundTransparency = if selected then 0 else 1
			entry.Stroke.Enabled = k == todayKey and not selected
			entry.Stroke.Color = c.Primary
			local textColor
			if selected then
				textColor = c.OnPrimary
			elseif inRange then
				textColor = c.OnSecondaryContainer
			elseif k == todayKey then
				textColor = c.Primary
			else
				textColor = c.OnSurface
			end
			day.TextColor3 = textColor
			entry.Layer:SetColor(textColor)
			-- The range band: full width inside, half width at the ends.
			local band = entry.Band
			band.BackgroundColor3 = c.SecondaryContainer
			if inRange then
				band.Visible = true
				band.Position = UDim2.fromScale(0, 0.5)
				band.Size = UDim2.new(1, 0, 0, DAY)
			elseif startKey and finishKey and startKey ~= finishKey and (k == startKey or k == finishKey) then
				band.Visible = true
				band.Position = UDim2.fromScale(if k == startKey then 0.5 else 0, 0.5)
				band.Size = UDim2.new(0.5, 0, 0, DAY)
			else
				band.Visible = false
			end
		end
	end

	for y, btn in self._yearButtons do
		local selected = y == self._year
		btn.BackgroundColor3 = c.Primary
		btn.BackgroundTransparency = if selected then 0 else 1
		btn.TextColor3 = if selected then c.OnPrimary else c.OnSurfaceVariant
	end
end

-- Opens the picker. Docked pickers open under `anchor` (a GuiObject).
function DatePicker:Show(anchor: GuiObject?)
	local root, card = self.Instance, self._card
	if self._docked and anchor then
		local layer = Common.LayerOf(anchor)
		if layer then
			root.Parent = layer
			local pos = Common.PositionIn(anchor, layer)
			local x = math.clamp(pos.X, 8, math.max(8, layer.AbsoluteSize.X - WIDTH - 8))
			card.Position = UDim2.fromOffset(x, pos.Y + anchor.AbsoluteSize.Y + 4)
		end
	end
	if not root.Parent then
		warn("[MD3] DatePicker:Show needs props.Parent (or an anchor for a docked picker)")
		return
	end
	self.IsOpen = true
	self._today = today()
	self:_setYearMode(false)
	root.Visible = true
	self._scrim.BackgroundTransparency = 1
	if not self._docked then
		TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Short3), { BackgroundTransparency = 0.68 }):Play()
	end
	Elevation.Apply(card, 3, self._theme.Colors.Shadow, if self._docked then Shape.Large else Shape.ExtraLarge)
end

function DatePicker:Hide()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	Elevation.Remove(self._card)
	self.Instance.Visible = false
	self.Dismissed:Fire()
end

-- The selected date ({ Year, Month, Day }), or start and end for a range.
function DatePicker:GetValue()
	if self._range then
		return self._start, self._finish
	end
	return self._value
end

function DatePicker:SetValue(value, finish)
	if self._range then
		self._start, self._finish = toDate(value), toDate(finish)
	else
		self._value = toDate(value)
	end
	local shown = (if self._range then self._start else self._value) or self._today
	self._year, self._month = shown.Year, shown.Month
	self:_render()
end

function DatePicker:SetTheme(theme)
	self._theme = theme
	self:_render()
	for _, btn in self._buttons do
		btn:SetTheme(theme)
	end
end

function DatePicker:Destroy()
	Elevation.Remove(self._card)
	for _, btn in self._buttons do
		btn:Destroy()
	end
	self._maid:Destroy()
	self.Confirmed:DisconnectAll()
	self.Dismissed:DisconnectAll()
end

return DatePicker
