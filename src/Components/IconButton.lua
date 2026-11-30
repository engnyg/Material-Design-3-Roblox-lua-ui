--[[
	Material 3 Icon Button. Variants: "Standard", "Filled", "Tonal", "Outlined".
	Optionally toggleable: pass Toggleable = true, then use :SetSelected()/:GetSelected()
	and listen to .Toggled(selected).

	MD3.IconButton.new({ Icon = "settings", Variant = "Filled", Parent = bar })

	Icon: a Material icon name ("settings") or an image (rbxassetid, URL, file).

	M3 Expressive options:
		Size = "XSmall" | "Small" (default) | "Medium" | "Large" | "XLarge"
		       (32 / 40 / 56 / 96 / 136 px tall; a UDim2 still sets an exact size)
		Width = "Narrow" | "Default" | "Wide"
		Shape = "Round" (default) | "Square"
	Pressing morphs the corners; a selected toggle flips round <-> square.
]]
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local StateLayer = require(Root.Core.StateLayer)
local Ripple = require(Root.Core.Ripple)
local Common = require(script.Parent.Common)

local IconButton = {}
IconButton.__index = IconButton

-- md.comp.icon-button.<size>.*: height, icon, square corner, pressed
-- corner, outline width, and the side padding per width.
local SIZES = {
	XSmall = { height = 32, icon = 20, square = 12, pressed = 8, outline = 1, pad = { Narrow = 4, Default = 6, Wide = 10 } },
	Small = { height = 40, icon = 24, square = 12, pressed = 8, outline = 1, pad = { Narrow = 4, Default = 8, Wide = 14 } },
	Medium = { height = 56, icon = 24, square = 16, pressed = 12, outline = 1, pad = { Narrow = 12, Default = 16, Wide = 24 } },
	Large = { height = 96, icon = 32, square = 28, pressed = 16, outline = 2, pad = { Narrow = 16, Default = 32, Wide = 48 } },
	XLarge = { height = 136, icon = 40, square = 28, pressed = 16, outline = 3, pad = { Narrow = 32, Default = 48, Wide = 72 } },
}
IconButton.Sizes = SIZES

-- md.comp.icon-button.<variant>.*
local function colorsFor(theme, variant, toggle, selected, disabled)
	local c = theme.Colors
	if disabled then
		return {
			container = c.OnSurface,
			containerTransparency = if variant == "Standard" or variant == "Outlined" then 1 else 0.88,
			icon = c.OnSurface,
			iconTransparency = 0.62,
			border = if variant == "Outlined" then c.OnSurface else nil,
			borderTransparency = 0.88,
		}
	end
	if variant == "Filled" then
		if toggle and not selected then
			return { container = c.SurfaceContainer, containerTransparency = 0, icon = c.OnSurfaceVariant, iconTransparency = 0 }
		end
		return { container = c.Primary, containerTransparency = 0, icon = c.OnPrimary, iconTransparency = 0 }
	elseif variant == "Tonal" then
		if toggle and selected then
			return { container = c.Secondary, containerTransparency = 0, icon = c.OnSecondary, iconTransparency = 0 }
		end
		return { container = c.SecondaryContainer, containerTransparency = 0, icon = c.OnSecondaryContainer, iconTransparency = 0 }
	elseif variant == "Outlined" then
		if toggle and selected then
			return { container = c.InverseSurface, containerTransparency = 0, icon = c.InverseOnSurface, iconTransparency = 0 }
		end
		return { container = c.Surface, containerTransparency = 1, icon = c.OnSurfaceVariant, iconTransparency = 0, border = c.OutlineVariant, borderTransparency = 0 }
	end
	-- Standard
	return { container = c.Surface, containerTransparency = 1, icon = if toggle and selected then c.Primary else c.OnSurfaceVariant, iconTransparency = 0 }
end
IconButton.ColorsFor = colorsFor

function IconButton.new(props)
	props = props or {}
	local self = setmetatable({}, IconButton)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._variant = props.Variant or "Standard"
	self._disabled = props.Disabled or false
	self._selected = props.Selected or false
	self._toggleable = props.Toggleable or props.Toggle or false
	self._square = props.Shape == "Square"
	self._pressed = false
	self.Activated = Signal.new()
	self.Toggled = Signal.new()

	local sizeName = if type(props.Size) == "string" then props.Size else "Small"
	local spec = SIZES[sizeName] or error(`Unknown IconButton size "{sizeName}"`)
	self._spec = spec
	local width = spec.icon + 2 * (spec.pad[props.Width or "Default"] or spec.pad.Default)

	local button = Create("TextButton") {
		Name = props.Name or "MD3IconButton",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = if typeof(props.Size) == "UDim2" then props.Size else UDim2.fromOffset(width, spec.height),
		LayoutOrder = props.LayoutOrder or 0,
	}
	self._corner = Shape.Corner(self:_shapeRadius(), button)

	local stroke = Create("UIStroke") {
		Thickness = spec.outline,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = button,
	}
	self._stroke = stroke

	self._icon = Common.Icon(props.Icon or "", spec.icon, button, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = button.ZIndex + 3,
	})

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

-- Pressed beats selected beats the resting shape; a selected toggle turns
-- a round button square and a square one round.
function IconButton:_shapeRadius(): UDim
	if self._pressed then
		return UDim.new(0, self._spec.pressed)
	end
	local square = self._square
	if self._toggleable and self._selected then
		square = not square
	end
	return if square then UDim.new(0, self._spec.square) else Shape.Full
end

function IconButton:_applyShape()
	local radius = self:_shapeRadius()
	for _, corner in { self._corner, self._layerCorner } do
		if corner then
			TweenService:Create(corner, Motion.Standard(Motion.Duration.Short3), { CornerRadius = radius }):Play()
		end
	end
end

function IconButton:_applyTheme()
	local colors = colorsFor(self._theme, self._variant, self._toggleable, self._selected, self._disabled)
	local tweenInfo = Motion.Standard(Motion.Duration.Short2)

	TweenService:Create(self.Instance, tweenInfo, {
		BackgroundColor3 = colors.container,
		BackgroundTransparency = colors.containerTransparency,
	}):Play()
	Common.SetIconColor(self._icon, colors.icon, colors.iconTransparency)

	self._stroke.Color = colors.border or colors.icon
	self._stroke.Transparency = if colors.border then (colors.borderTransparency or 0) else 1
	self._stateLayer:SetColor(colors.icon)
end

function IconButton:_bindInput()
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
		if self._disabled or not isPress(input) then
			return
		end
		self._stateLayer:SetState("Pressed", true)
		Ripple.Emit(button, input, colorsFor(self._theme, self._variant, self._toggleable, self._selected, false).icon)
		self._pressed = true
		self:_applyShape()
	end))
	self._maid:GiveTask(button.InputEnded:Connect(function(input)
		if isPress(input) then
			release()
		end
	end))
	self._maid:GiveTask(button.Activated:Connect(function(...)
		if self._disabled then
			return
		end
		if self._toggleable then
			self:SetSelected(not self._selected)
		end
		self.Activated:Fire(...)
	end))
end

function IconButton:SetSelected(selected: boolean)
	self._selected = selected
	self:_applyShape()
	self:_applyTheme()
	self.Toggled:Fire(selected)
end

function IconButton:GetSelected(): boolean
	return self._selected
end

function IconButton:SetDisabled(disabled: boolean)
	self._disabled = disabled
	self.Instance.Active = not disabled
	self:_applyTheme()
end

-- A Material icon name or an image, of the same kind as before.
function IconButton:SetIcon(icon: string)
	Common.SetIcon(self._icon, icon)
end

function IconButton:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function IconButton:Destroy()
	self._stateLayer:Destroy()
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Toggled:DisconnectAll()
	self.Instance:Destroy()
end

return IconButton
