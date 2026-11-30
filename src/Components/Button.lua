--[[
	Material 3 Button. Variants: "Filled" (default), "Tonal", "Outlined", "Text", "Elevated".

	MD3.Button.new({
		Text = "Continue",
		Variant = "Filled",
		Theme = myTheme,      -- optional, defaults to the shared Theme.Default()
		Parent = someFrame,
		Disabled = false,
	})

	M3 Expressive options:
		Size = "XSmall" | "Small" | "Medium" | "Large" | "XLarge"
		       (32 / 40 / 56 / 96 / 136 px tall; a UDim2 still sets an exact size)
		Shape = "Round" (default) | "Square"
		Toggle = true, Selected = false   -- a toggle button: tapping flips
		                                  -- Selected, and the shape morphs
	Pressing morphs the corners too. button.Toggled fires with the new state.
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
local Ripple = require(Root.Core.Ripple)
local Elevation = require(Root.Core.Elevation)
local Assets = require(Root.Executor.Assets)

local Button = {}
Button.__index = Button

local HEIGHT = 40

-- md.comp.button.<size>.*
local SIZES = {
	XSmall = { height = 32, padding = 12, icon = 20, gap = 8, square = 12, pressed = 8, outline = 1, type = "LabelLarge" },
	Small = { height = 40, padding = 16, icon = 20, gap = 8, square = 12, pressed = 8, outline = 1, type = "LabelLarge" },
	Medium = { height = 56, padding = 24, icon = 24, gap = 8, square = 16, pressed = 12, outline = 1, type = "TitleMedium" },
	Large = { height = 96, padding = 48, icon = 32, gap = 12, square = 28, pressed = 16, outline = 2, type = "HeadlineSmall" },
	XLarge = { height = 136, padding = 64, icon = 40, gap = 16, square = 28, pressed = 16, outline = 3, type = "HeadlineLarge" },
}
-- No Size given: the original M3 button (40 px, 24 px padding, 18 px icon).
local CLASSIC = { height = HEIGHT, padding = 24, icon = 18, gap = 8, square = 12, pressed = 8, outline = 1, type = "LabelLarge" }
Button.Sizes = SIZES

local function colorsFor(theme, variant: string, toggle: boolean?, selected: boolean?)
	local c = theme.Colors
	if toggle then
		-- Toggle buttons: unselected and selected colors differ per variant.
		if variant == "Filled" then
			return if selected
				then { container = c.Primary, label = c.OnPrimary, elevation = 0 }
				else { container = c.SurfaceContainer, label = c.OnSurfaceVariant, elevation = 0 }
		elseif variant == "Tonal" then
			return if selected
				then { container = c.Secondary, label = c.OnSecondary, elevation = 0 }
				else { container = c.SecondaryContainer, label = c.OnSecondaryContainer, elevation = 0 }
		elseif variant == "Elevated" then
			return if selected
				then { container = c.Primary, label = c.OnPrimary, elevation = 1 }
				else { container = c.SurfaceContainerLow, label = c.Primary, elevation = 1 }
		elseif variant == "Outlined" then
			return if selected
				then { container = c.InverseSurface, label = c.InverseOnSurface, elevation = 0 }
				else { container = c.Surface, containerTransparency = 1, label = c.OnSurfaceVariant, border = c.OutlineVariant, elevation = 0 }
		end
	end
	if variant == "Filled" then
		return { container = c.Primary, label = c.OnPrimary, border = nil, elevation = 0 }
	elseif variant == "Tonal" then
		return { container = c.SecondaryContainer, label = c.OnSecondaryContainer, border = nil, elevation = 0 }
	elseif variant == "Elevated" then
		return { container = c.SurfaceContainerLow, label = c.Primary, border = nil, elevation = 1 }
	elseif variant == "Outlined" then
		return { container = c.Surface, containerTransparency = 1, label = c.Primary, border = c.Outline, elevation = 0 }
	elseif variant == "Text" then
		return { container = c.Surface, containerTransparency = 1, label = c.Primary, border = nil, elevation = 0 }
	end
	error(`Unknown Button variant "{variant}"`)
end
Button.ColorsFor = colorsFor

function Button.new(props)
	props = props or {}
	local self = setmetatable({}, Button)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._variant = props.Variant or "Filled"
	self._disabled = props.Disabled or false
	self._toggle = props.Toggle == true
	self._selected = props.Selected == true
	self._square = props.Shape == "Square"
	self._pressed = false
	self.Activated = Signal.new()
	self.Toggled = Signal.new()

	local sizeName = if type(props.Size) == "string" then props.Size else nil
	local spec = if sizeName then (SIZES[sizeName] or error(`Unknown Button size "{sizeName}"`)) else CLASSIC
	self._spec = spec
	local fixedSize = if typeof(props.Size) == "UDim2" then props.Size else nil

	local button = Create("TextButton") {
		Name = props.Name or "MD3Button",
		AutoButtonColor = false,
		Text = "",
		Size = fixedSize or UDim2.new(0, 0, 0, spec.height),
		AutomaticSize = if fixedSize then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder or 0,
		ClipsDescendants = false,
	}
	self._corner = Shape.Corner(self:_shapeRadius(), button)

	-- Padding + layout live on an inner frame: the state layer and ripples
	-- are parented to the button itself and must not be laid out.
	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = if fixedSize then UDim2.fromScale(1, 1) else UDim2.new(0, 0, 1, 0),
		AutomaticSize = if fixedSize then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		Parent = button,
	}

	local padding = Create("UIPadding") {
		PaddingLeft = UDim.new(0, spec.padding),
		PaddingRight = UDim.new(0, spec.padding),
		Parent = content,
	}
	self._padding = padding

	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder, -- the default sorts by Name
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, spec.gap),
		Parent = content,
	}

	local icon = nil
	if props.Icon then
		icon = Create("ImageLabel") {
			Name = "Icon",
			BackgroundTransparency = 1,
			Image = Assets.Resolve(props.Icon),
			Size = UDim2.fromOffset(spec.icon, spec.icon),
			LayoutOrder = 1,
			Parent = content,
		}
	end
	self._icon = icon

	local label = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		Text = props.Text or "",
		Visible = (props.Text or "") ~= "" or not icon,
		LayoutOrder = 2,
		Parent = content,
	}
	Typography.Apply(label, spec.type)
	self._label = label

	local stroke = Create("UIStroke") {
		Thickness = spec.outline,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = button,
	}
	self._stroke = stroke

	self.Instance = button
	self._stateLayer = StateLayer.new(button, Color3.new(1, 1, 1), self._corner.CornerRadius)
	self._layerCorner = self._stateLayer.Instance:FindFirstChildOfClass("UICorner")

	self:_applyTheme()
	self:_bindInput()

	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if props.Parent then
		button.Parent = props.Parent
	end

	return self
end

-- The corner radius for the current state: pressed beats selected beats
-- the resting shape. A selected round toggle turns square and vice versa.
function Button:_shapeRadius(): UDim
	local spec = self._spec
	if self._pressed then
		return UDim.new(0, spec.pressed)
	end
	local square = self._square
	if self._toggle and self._selected then
		square = not square
	end
	return if square then UDim.new(0, spec.square) else Shape.Full
end

function Button:_applyShape(instant: boolean?)
	local radius = self:_shapeRadius()
	for _, corner in { self._corner, self._layerCorner } do
		if corner then
			if instant then
				corner.CornerRadius = radius
			else
				TweenService:Create(corner, Motion.Standard(Motion.Duration.Short3), { CornerRadius = radius }):Play()
			end
		end
	end
end

function Button:_applyTheme()
	local colors = colorsFor(self._theme, self._variant, self._toggle, self._selected)
	local button = self.Instance

	TweenService:Create(button, Motion.Standard(Motion.Duration.Short2), {
		BackgroundColor3 = colors.container,
		BackgroundTransparency = self._disabled and 0.88 or (colors.containerTransparency or 0),
	}):Play()

	self._label.TextColor3 = colors.label
	self._label.TextTransparency = self._disabled and 0.62 or 0
	if self._icon then
		self._icon.ImageColor3 = colors.label
		self._icon.ImageTransparency = self._disabled and 0.62 or 0
	end

	self._stroke.Color = colors.border or colors.label
	self._stroke.Transparency = colors.border and (self._disabled and 0.88 or 0) or 1

	self._stateLayer:SetColor(colors.label)

	if colors.elevation and colors.elevation > 0 and not self._disabled then
		Elevation.Apply(button, colors.elevation, self._theme.Colors.Shadow, self._corner.CornerRadius)
	else
		Elevation.Remove(button)
	end
end

function Button:_bindInput()
	local button = self.Instance
	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	local function release()
		self._stateLayer:SetState("Pressed", false)
		if self._pressed then
			self._pressed = false
			self:_applyShape()
		end
	end

	self._maid:GiveTask(button.MouseEnter:Connect(function()
		if not self._disabled then
			self._stateLayer:SetState("Hover", true)
		end
	end))
	self._maid:GiveTask(button.MouseLeave:Connect(function()
		self._stateLayer:SetState("Hover", false)
		release()
	end))
	self._maid:GiveTask(button.InputBegan:Connect(function(input)
		if self._disabled then
			return
		end
		if isPress(input) then
			self._stateLayer:SetState("Pressed", true)
			Ripple.Emit(button, input, colorsFor(self._theme, self._variant, self._toggle, self._selected).label)
			if self._spec ~= CLASSIC then
				self._pressed = true
				self:_applyShape()
			end
		end
	end))
	self._maid:GiveTask(button.InputEnded:Connect(function(input)
		if isPress(input) then
			release()
		end
	end))
	self._maid:GiveTask(button.Activated:Connect(function(...)
		if not self._disabled then
			if self._toggle then
				self:SetSelected(not self._selected)
				self.Toggled:Fire(self._selected)
			end
			self.Activated:Fire(...)
		end
	end))
end

function Button:SetText(text: string)
	self._label.Text = text
	self._label.Visible = text ~= "" or not self._icon
end

function Button:SetVariant(variant: string)
	self._variant = variant
	self:_applyTheme()
end

function Button:SetDisabled(disabled: boolean)
	self._disabled = disabled
	self.Instance.Active = not disabled
	self:_applyTheme()
end

-- Toggle buttons: sets the selected state (shape + colors), no event.
function Button:SetSelected(selected: boolean)
	self._selected = selected
	self:_applyShape()
	self:_applyTheme()
end

function Button:GetSelected(): boolean
	return self._selected
end

function Button:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Button:Destroy()
	Elevation.Remove(self.Instance)
	self._stateLayer:Destroy()
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Toggled:DisconnectAll()
	self.Instance:Destroy()
end

return Button
