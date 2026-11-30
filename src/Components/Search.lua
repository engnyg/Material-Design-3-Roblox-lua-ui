--[[
	Material 3 Search: a pill-shaped search bar, and a docked search view
	that drops down under it with suggestions while typing.

	local search = MD3.Search.new({
		Placeholder = "Search players",
		LeadingIcon = "search",              -- or "menu", "arrow_back"...
		TrailingIcons = { { Icon = "mic", Callback = function() end } },
		Suggestions = { "Alice", "Bob", "Carol" },   -- or function(query) return { ... } end
		Parent = frame,
	})
	search.Changed:Connect(function(text) end)
	search.Submitted:Connect(function(text) end)           -- Enter
	search.SuggestionChosen:Connect(function(text, index) end)
]]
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

local Search = {}
Search.__index = Search

local HEIGHT = 56 -- md.comp.search-bar.container-height
local ROW = 56
local MAX_ROWS = 6
local GAP = 2 -- md.comp.search-view.contained.docked.bar-results-gap

function Search.new(props)
	props = props or {}
	local self = setmetatable({}, Search)
	self._maid = Maid.new()
	self._rowMaid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._suggestions = props.Suggestions
	self._layer = props.ViewParent
	self._rows = {}
	self._buttons = {}
	self.IsViewOpen = false
	self.Changed = Signal.new()
	self.Submitted = Signal.new()
	self.SuggestionChosen = Signal.new()
	self.LeadingActivated = Signal.new()

	local bar = Create("Frame") {
		Name = props.Name or "MD3Search",
		BorderSizePixel = 0,
		Size = props.Size or UDim2.new(1, 0, 0, HEIGHT),
		LayoutOrder = props.LayoutOrder or 0,
	}
	Shape.Corner(Shape.Full, bar)
	Create("UIPadding") { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = bar }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 4),
		Parent = bar,
	}
	self.Instance = bar

	local function iconButton(name, icon, order, onActivated)
		local btn = Create("TextButton") {
			Name = name,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(48, 48),
			LayoutOrder = order,
			Parent = bar,
		}
		Shape.Corner(Shape.Full, btn)
		local glyph = Common.Icon(icon, 24, btn, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = btn.ZIndex + 3,
		})
		local layer = StateLayer.new(btn, Color3.new(1, 1, 1), Shape.Full)
		self._maid:GiveTask(layer)
		Common.BindPress(self._maid, btn, layer)
		self._maid:GiveTask(btn.Activated:Connect(onActivated))
		local entry = { Button = btn, Icon = glyph, Layer = layer }
		table.insert(self._buttons, entry)
		return entry
	end

	self._leading = iconButton("Leading", props.LeadingIcon or "search", 1, function()
		self.LeadingActivated:Fire()
		self:Focus()
	end)

	local trailingCount = #(props.TrailingIcons or {})
	local box = Create("TextBox") {
		Name = "Input",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Size = UDim2.new(1, -(52 + 52 * (trailingCount + 1)), 1, 0),
		Text = props.Text or "",
		PlaceholderText = props.Placeholder or "Search",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 2,
		Parent = bar,
	}
	Typography.Apply(box, "BodyLarge")
	self._box = box

	-- The clear button shows while there's text.
	self._clear = iconButton("Clear", "close", 3, function()
		box.Text = ""
		self:Focus()
	end)
	self._clear.Button.Visible = box.Text ~= ""
	self._trailing = {}
	for i, spec in props.TrailingIcons or {} do
		local entry = iconButton(spec.Icon, spec.Icon, 3 + i, function()
			if spec.Callback then
				task.spawn(spec.Callback)
			end
		end)
		table.insert(self._trailing, entry)
	end

	-- The docked view: a results panel under the bar, on the ScreenGui.
	local view = Create("Frame") {
		Name = "MD3SearchView",
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
		Size = UDim2.fromOffset(0, 0),
		ZIndex = props.ViewZIndex or 940,
	}
	Shape.Corner(Shape.Medium, view) -- md.comp.search-view.contained.docked.results-shape
	local results = Create("Frame") {
		Name = "Results",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = view.ZIndex,
		Parent = view,
	}
	Create("UIPadding") { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = results }
	Create("UIListLayout") { SortOrder = Enum.SortOrder.LayoutOrder, Parent = results }
	self._view = view
	self._results = results
	self._maid:GiveTask(view)

	self._maid:GiveTask(box:GetPropertyChangedSignal("Text"):Connect(function()
		self._clear.Button.Visible = box.Text ~= ""
		self.Changed:Fire(box.Text)
		if self._focused then
			self:_refresh()
		end
	end))
	self._maid:GiveTask(box.Focused:Connect(function()
		self._focused = true
		self:_refresh()
	end))
	self._maid:GiveTask(box.FocusLost:Connect(function(enterPressed)
		self._focused = false
		if enterPressed then
			self.Submitted:Fire(box.Text)
			self:CloseView()
		else
			-- Give a click on a suggestion time to land before closing.
			task.delay(0.15, function()
				if not self._focused then
					self:CloseView()
				end
			end)
		end
	end))

	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))
	if props.Parent then
		bar.Parent = props.Parent
	end
	return self
end

function Search:_applyTheme()
	local c = self._theme.Colors
	self.Instance.BackgroundColor3 = c.SurfaceContainerHigh
	self._view.BackgroundColor3 = c.SurfaceContainerHigh
	self._box.TextColor3 = c.OnSurface
	self._box.PlaceholderColor3 = c.OnSurfaceVariant
	for _, entry in self._buttons do
		local color = if entry == self._leading then c.OnSurface else c.OnSurfaceVariant
		Common.SetIconColor(entry.Icon, color)
		entry.Layer:SetColor(color)
	end
	for _, row in self._rows do
		row.Label.TextColor3 = c.OnSurface
		Common.SetIconColor(row.Icon, c.OnSurfaceVariant)
		row.Layer:SetColor(c.OnSurface)
	end
end

-- Suggestions for the current text: the function's answer, or the list
-- filtered by the text (case-insensitive; everything when empty).
function Search:_matches(query: string): { string }
	local source = self._suggestions
	if type(source) == "function" then
		local ok, list = pcall(source, query)
		return if ok and type(list) == "table" then list else {}
	end
	local found = {}
	local needle = string.lower(query)
	for _, text in source or {} do
		if needle == "" or string.find(string.lower(tostring(text)), needle, 1, true) then
			table.insert(found, tostring(text))
		end
	end
	return found
end

function Search:_refresh()
	local matches = self:_matches(self._box.Text)
	self._rowMaid:DoCleaning()
	for _, row in self._rows do
		row.Button:Destroy()
	end
	self._rows = {}
	if #matches == 0 then
		self:CloseView()
		return
	end
	local c = self._theme.Colors
	for index, text in matches do
		if index > MAX_ROWS then
			break
		end
		local button = Create("TextButton") {
			Name = "Suggestion" .. index,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, ROW),
			LayoutOrder = index,
			ZIndex = self._view.ZIndex,
			Parent = self._results,
		}
		local icon = Common.Icon(if self._box.Text == "" then "history" else "search", 24, button, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 16, 0.5, 0),
			ZIndex = button.ZIndex + 3,
		})
		local label = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(56, 0),
			Size = UDim2.new(1, -72, 1, 0),
			Text = text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = button.ZIndex + 3,
			Parent = button,
		}
		Typography.Apply(label, "BodyLarge")
		label.TextColor3 = c.OnSurface
		Common.SetIconColor(icon, c.OnSurfaceVariant)
		local layer = StateLayer.new(button, c.OnSurface)
		self._rowMaid:GiveTask(layer)
		Common.BindPress(self._rowMaid, button, layer)
		self._rowMaid:GiveTask(button.Activated:Connect(function()
			self._box.Text = text
			self.SuggestionChosen:Fire(text, index)
			self:CloseView()
		end))
		table.insert(self._rows, { Button = button, Label = label, Icon = icon, Layer = layer })
	end
	self:_openView(math.min(#matches, MAX_ROWS))
end

function Search:_openView(rows: number)
	local layer = self._layer or Common.LayerOf(self.Instance)
	if not layer then
		return
	end
	local view, bar = self._view, self.Instance
	view.Parent = layer
	local pos = Common.PositionIn(bar, layer)
	local width = bar.AbsoluteSize.X
	local height = rows * ROW + 8
	view.Position = UDim2.fromOffset(pos.X, pos.Y + bar.AbsoluteSize.Y + GAP)
	if not self.IsViewOpen then
		self.IsViewOpen = true
		view.Visible = true
		view.Size = UDim2.fromOffset(width, 0)
		Elevation.Apply(view, 3, self._theme.Colors.Shadow, Shape.Medium)
	end
	Common.Set(view, { Size = UDim2.fromOffset(width, height) }, false, Motion.Emphasized(Motion.Duration.Medium1))
end

function Search:CloseView()
	if not self.IsViewOpen then
		return
	end
	self.IsViewOpen = false
	Elevation.Remove(self._view)
	self._view.Visible = false
end

function Search:Focus()
	pcall(function()
		self._box:CaptureFocus()
	end)
end

function Search:SetText(text: string)
	self._box.Text = text
end

function Search:GetText(): string
	return self._box.Text
end

-- New suggestions (a list, or a function(query) -> list).
function Search:SetSuggestions(source)
	self._suggestions = source
	if self.IsViewOpen then
		self:_refresh()
	end
end

function Search:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Search:Destroy()
	Elevation.Remove(self._view)
	self._rowMaid:DoCleaning()
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Submitted:DisconnectAll()
	self.SuggestionChosen:DisconnectAll()
	self.LeadingActivated:DisconnectAll()
	self.Instance:Destroy()
end

return Search
