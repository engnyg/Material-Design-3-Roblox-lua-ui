-- A button whose two ends can be rounded differently (Shape.Sided), for
-- connected button groups and split buttons. Colors and sizes follow
-- Button (Button.Sizes / Button.ColorsFor). Internal building block.
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local StateLayer = require(Root.Core.StateLayer)
local Elevation = require(Root.Core.Elevation)
local Common = require(script.Parent.Common)
local Button = require(script.Parent.Button)

local SidedButton = {}
SidedButton.__index = SidedButton

function SidedButton.new(props)
	local self = setmetatable({}, SidedButton)
	self._maid = Maid.new()
	self._theme = props.Theme
	self._variant = props.Variant or "Filled"
	self._toggle = props.Toggle == true
	self._selected = props.Selected == true
	self._disabled = props.Disabled == true
	self.Activated = Signal.new()
	local spec = Button.Sizes[props.Size or "Small"]
	self._spec = spec

	local button = Create("TextButton") {
		Name = props.Name or "MD3SidedButton",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = props.Width or UDim2.new(0, 0, 0, spec.height),
		AutomaticSize = if props.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder or 0,
	}
	self.Instance = button
	self._sided = Shape.Sided(button, props.StartRadius or Shape.Full, props.EndRadius or Shape.Full)
	local body = self._sided.Body
	self._body = body

	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = if props.Width then UDim2.fromScale(1, 1) else UDim2.new(0, 0, 1, 0),
		AutomaticSize = if props.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		ZIndex = button.ZIndex + 4,
		Parent = button,
	}
	Create("UIPadding") {
		PaddingLeft = UDim.new(0, props.LeadingPadding or spec.padding),
		PaddingRight = UDim.new(0, props.TrailingPadding or spec.padding),
		Parent = content,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, spec.gap),
		Parent = content,
	}
	if props.Icon then
		self._icon = Common.Icon(props.Icon, props.IconSize or spec.icon, content, { LayoutOrder = 1, ZIndex = content.ZIndex })
	end
	if props.Text and props.Text ~= "" then
		self._label = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			Text = props.Text,
			LayoutOrder = 2,
			ZIndex = content.ZIndex,
			Parent = content,
		}
		Typography.Apply(self._label, spec.type)
	end
	self._content = content

	self._layer = StateLayer.new(body, Color3.new(1, 1, 1))
	self._maid:GiveTask(self._layer)
	Common.BindPress(self._maid, button, self._layer, {
		Surface = body,
		Disabled = function()
			return self._disabled
		end,
	})
	self._maid:GiveTask(button.Activated:Connect(function()
		if not self._disabled then
			self.Activated:Fire()
		end
	end))

	self:_applyTheme(true)
	if props.Parent then
		button.Parent = props.Parent
	end
	return self
end

function SidedButton:_applyTheme(instant: boolean?)
	local colors = Button.ColorsFor(self._theme, self._variant, self._toggle, self._selected)
	local fade = if self._disabled then 0.62 else 0
	Common.Set(self._body, {
		BackgroundColor3 = colors.container,
		BackgroundTransparency = if self._disabled then 0.88 else (colors.containerTransparency or 0),
	}, instant)
	if self._label then
		self._label.TextColor3 = colors.label
		self._label.TextTransparency = fade
	end
	Common.SetIconColor(self._icon, colors.label, fade)
	self._layer:SetColor(colors.label)
	if colors.elevation and colors.elevation > 0 and not self._disabled and self.Instance.Parent then
		Elevation.Apply(self.Instance, colors.elevation, self._theme.Colors.Shadow, Shape.Full)
	else
		Elevation.Remove(self.Instance)
	end
end

function SidedButton:SetRadii(startRadius: UDim, endRadius: UDim, instant: boolean?)
	self._sided:SetRadii(startRadius, endRadius, if instant then nil else Motion.Standard(Motion.Duration.Short3))
end

function SidedButton:SetSelected(selected: boolean)
	self._selected = selected
	self:_applyTheme()
end

function SidedButton:SetDisabled(disabled: boolean)
	self._disabled = disabled
	self:_applyTheme()
end

function SidedButton:SetIconRotation(rotation: number)
	if self._icon then
		Common.Set(self._icon, { Rotation = rotation }, false, Motion.Standard(Motion.Duration.Short4))
	end
end

function SidedButton:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function SidedButton:Destroy()
	Elevation.Remove(self.Instance)
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Instance:Destroy()
end

return SidedButton
