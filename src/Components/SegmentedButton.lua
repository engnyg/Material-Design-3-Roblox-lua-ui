--[[
	Material 3 Segmented button: 2-5 outlined segments in one pill, for
	picking an option (single select) or several (multi select). A selected
	segment fills with the secondary container and shows a check mark.
	(M3 Expressive suggests a connected ButtonGroup for new designs; this
	is the classic component.)

	local seg = MD3.SegmentedButton.new({
		Segments = { { Text = "Day" }, { Text = "Week" }, { Text = "Month", Icon = "calendar_month" } },
		Selected = 1,              -- or { 1, 3 } with Multi = true
		Multi = false,
		Parent = frame,
	})
	seg.Changed:Connect(function(selected) end)   -- index, or a list of indices when Multi
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local StateLayer = require(Root.Core.StateLayer)
local Common = require(script.Parent.Common)

local SegmentedButton = {}
SegmentedButton.__index = SegmentedButton

local HEIGHT = 40
local ICON = 18

function SegmentedButton.new(props)
	props = props or {}
	local self = setmetatable({}, SegmentedButton)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._multi = props.Multi == true
	self._required = props.Required ~= false -- single select keeps one selected
	self._entries = {}
	self._selected = {}
	self.Changed = Signal.new()

	local initial = props.Selected
	if type(initial) == "number" then
		self._selected[initial] = true
	elseif type(initial) == "table" then
		for _, index in initial do
			self._selected[index] = true
		end
	elseif not self._multi and self._required then
		self._selected[1] = true
	end

	local root = Create("Frame") {
		Name = props.Name or "MD3SegmentedButton",
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, HEIGHT),
		LayoutOrder = props.LayoutOrder or 0,
	}
	Shape.Corner(Shape.Full, root)
	self._stroke = Create("UIStroke") {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		Parent = root,
	}
	self.Instance = root

	-- Clips the selected fills to the pill (ClipsDescendants would leave
	-- square ends).
	local ok, clip = pcall(Instance.new, "CanvasGroup")
	if not ok then
		clip = Instance.new("Frame")
		clip.ClipsDescendants = true
	end
	clip.Name = "Clip"
	clip.BackgroundTransparency = 1
	clip.Size = UDim2.fromScale(1, 1)
	Shape.Corner(Shape.Full, clip)
	clip.Parent = root
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		Parent = clip,
	}

	local specs = props.Segments or {}
	for index, spec in specs do
		local segment = Create("TextButton") {
			Name = spec.Text or ("Segment" .. index),
			AutoButtonColor = false,
			Text = "",
			BorderSizePixel = 0,
			Size = UDim2.new(1 / math.max(#specs, 1), 0, 1, 0),
			LayoutOrder = index,
			Parent = clip,
		}
		local divider = nil
		if index > 1 then
			divider = Create("Frame") {
				Name = "Divider",
				BorderSizePixel = 0,
				Size = UDim2.new(0, 1, 1, 0),
				ZIndex = segment.ZIndex + 4,
				Parent = segment,
			}
		end
		local content = Create("Frame") {
			Name = "Content",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(0, ICON),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = segment.ZIndex + 3,
			Parent = segment,
		}
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			Parent = content,
		}
		local entry = { Segment = segment, Divider = divider, Spec = spec }
		entry.Check = Common.Icon("check", ICON, content, { Name = "Check", LayoutOrder = 1, ZIndex = content.ZIndex, Managed = false })
		if spec.Icon then
			entry.Icon = Common.Icon(spec.Icon, ICON, content, { LayoutOrder = 2, ZIndex = content.ZIndex, Managed = false })
		end
		if spec.Text then
			entry.Label = Create("TextLabel") {
				Name = "Label",
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 20),
				Text = spec.Text,
				LayoutOrder = 3,
				ZIndex = content.ZIndex,
				Parent = content,
			}
			Typography.Apply(entry.Label, "LabelLarge")
		end
		entry.Layer = StateLayer.new(segment, Color3.new(1, 1, 1))
		self._maid:GiveTask(entry.Layer)
		Common.BindPress(self._maid, segment, entry.Layer, {
			Disabled = function()
				return spec.Disabled == true
			end,
		})
		self._maid:GiveTask(segment.Activated:Connect(function()
			if not spec.Disabled then
				self:_toggle(index)
			end
		end))
		table.insert(self._entries, entry)
	end

	self:_render()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render()
	end))
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function SegmentedButton:_toggle(index: number)
	if self._multi then
		self._selected[index] = not self._selected[index] or nil
	else
		if self._selected[index] then
			if self._required then
				return
			end
			self._selected[index] = nil
		else
			table.clear(self._selected)
			self._selected[index] = true
		end
	end
	self:_render()
	self.Changed:Fire(self:GetSelected())
end

function SegmentedButton:_render()
	local c = self._theme.Colors
	self._stroke.Color = c.Outline
	for index, entry in self._entries do
		local selected = self._selected[index] == true
		local fade = if entry.Spec.Disabled then 0.62 else 0
		local color = if selected then c.OnSecondaryContainer else c.OnSurface
		Common.Set(entry.Segment, {
			BackgroundColor3 = c.SecondaryContainer,
			BackgroundTransparency = if selected then 0 else 1,
		})
		if entry.Divider then
			entry.Divider.BackgroundColor3 = c.Outline
		end
		-- The check replaces the icon when selected (or shows alone).
		entry.Check.Visible = selected
		if entry.Icon then
			entry.Icon.Visible = not selected
		end
		Common.SetIconColor(entry.Check, color, fade)
		Common.SetIconColor(entry.Icon, color, fade)
		if entry.Label then
			entry.Label.TextColor3 = color
			entry.Label.TextTransparency = fade
		end
		entry.Layer:SetColor(color)
	end
end

-- The selected index (single select, nil if none), or a sorted list of
-- indices (multi select).
function SegmentedButton:GetSelected()
	if not self._multi then
		for index in self._selected do
			return index
		end
		return nil
	end
	local list = {}
	for index in self._selected do
		table.insert(list, index)
	end
	table.sort(list)
	return list
end

-- Selects / deselects a segment without firing Changed.
function SegmentedButton:SetSelected(index: number, selected: boolean?)
	if selected == false then
		self._selected[index] = nil
	else
		if not self._multi then
			table.clear(self._selected)
		end
		self._selected[index] = true
	end
	self:_render()
end

function SegmentedButton:SetTheme(theme)
	self._theme = theme
	self:_render()
end

function SegmentedButton:Destroy()
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Instance:Destroy()
end

return SegmentedButton
