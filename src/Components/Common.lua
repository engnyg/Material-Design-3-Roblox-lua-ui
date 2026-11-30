-- Small helpers the components share: icons that are either a Material icon
-- name or an image, press feedback (state layer + ripple), and placing
-- popups (menus, tooltips, sheets) on the ScreenGui above everything else.
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Motion = require(Root.Core.Motion)
local Ripple = require(Root.Core.Ripple)
local Icons = require(Root.Core.Icons)
local Assets = require(Root.Executor.Assets)

local Common = {}

-- An icon: a Material icon name (drawn as a glyph / sprite, see Icons) or
-- an image (rbxassetid, URL, file). Returns the label / image. `props` are
-- set on it; Managed = false keeps Icons from showing / hiding a glyph
-- (for icons the component shows and hides itself).
function Common.Icon(name, size: number, parent: Instance?, props): GuiObject
	props = props or {}
	local managed = props.Managed ~= false
	local icon
	if Assets.IsImage(name) then
		icon = Create("ImageLabel") {
			Name = props.Name or "Icon",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			Image = Assets.Resolve(name),
			ScaleType = Enum.ScaleType.Fit,
		}
	else
		icon = Create("TextLabel") {
			Name = props.Name or "Icon",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			TextSize = size,
			Font = Enum.Font.GothamMedium,
		}
		Icons.Apply(icon, name or "", managed)
	end
	for key, value in props do
		if key ~= "Name" and key ~= "Managed" then
			icon[key] = value
		end
	end
	icon.Parent = parent
	return icon
end

-- Swaps the icon shown by Common.Icon (only between icons of the same kind).
function Common.SetIcon(icon: GuiObject, name, managed: boolean?)
	if icon:IsA("ImageLabel") then
		icon.Image = Assets.Resolve(name)
	else
		Icons.Apply(icon, name or "", managed ~= false)
	end
end

-- Colors an icon from Common.Icon (optionally with a transparency).
function Common.SetIconColor(icon: GuiObject?, color: Color3, transparency: number?)
	if not icon then
		return
	end
	if icon:IsA("ImageLabel") then
		icon.ImageColor3 = color
		icon.ImageTransparency = transparency or 0
	else
		icon.TextColor3 = color
		icon.TextTransparency = transparency or 0
	end
end

-- Sets `props` on `instance`, tweened (Short2, standard) unless `instant`.
function Common.Set(instance: Instance, props, instant: boolean?, tweenInfo: TweenInfo?)
	if instant then
		for key, value in props do
			instance[key] = value
		end
	else
		TweenService:Create(instance, tweenInfo or Motion.Standard(Motion.Duration.Short2), props):Play()
	end
end

function Common.IsPress(input): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

--[[
	Hover / press state layer + ripple on a clickable surface.
	opts.Surface: where the ripples go (default: the button)
	opts.Color: function returning the ripple color
	opts.Disabled: function returning true while presses should be ignored
	opts.OnPress / opts.OnRelease: called with the input
]]
function Common.BindPress(maid, button: GuiButton, layer, opts)
	opts = opts or {}
	local function disabled()
		return opts.Disabled ~= nil and opts.Disabled()
	end
	maid:GiveTask(button.MouseEnter:Connect(function()
		if not disabled() then
			layer:SetState("Hover", true)
		end
	end))
	maid:GiveTask(button.MouseLeave:Connect(function()
		layer:SetState("Hover", false)
		layer:SetState("Pressed", false)
	end))
	maid:GiveTask(button.InputBegan:Connect(function(input)
		if Common.IsPress(input) and not disabled() then
			layer:SetState("Pressed", true)
			local color = if opts.Color then opts.Color() else layer.Instance.BackgroundColor3
			Ripple.Emit(opts.Surface or button, input, color)
			if opts.OnPress then
				opts.OnPress(input)
			end
		end
	end))
	maid:GiveTask(button.InputEnded:Connect(function(input)
		if Common.IsPress(input) then
			layer:SetState("Pressed", false)
			if opts.OnRelease then
				opts.OnRelease(input)
			end
		end
	end))
end

-- The ScreenGui (or other LayerCollector) `gui` is drawn in, or nil.
function Common.LayerOf(gui: Instance?): Instance?
	local node = gui
	while node do
		if node:IsA("LayerCollector") or node.ClassName == "ScreenGui" then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- Top-left of `gui` relative to `layer`, in the layer's pixels (screen
-- pixels: a ScreenGui has no UIScale of its own).
function Common.PositionIn(gui: GuiObject, layer: Instance): Vector2
	local origin = layer.AbsolutePosition
	return Vector2.new(gui.AbsolutePosition.X - origin.X, gui.AbsolutePosition.Y - origin.Y)
end

-- True when the screen point lies on `gui`.
function Common.Contains(gui: GuiObject, point): boolean
	local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
	return point.X >= pos.X and point.X <= pos.X + size.X and point.Y >= pos.Y and point.Y <= pos.Y + size.Y
end

-- A full-screen dimming layer for modal surfaces (dialogs, sheets,
-- drawers). A TextButton, so clicks on it don't reach what's behind;
-- `onClick` (optional) runs on a click.
function Common.Scrim(parent: Instance?, zIndex: number, onClick: (() -> ())?, maid)
	local scrim = Create("TextButton") {
		Name = "Scrim",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex,
		Parent = parent,
	}
	if onClick then
		local connection = scrim.Activated:Connect(onClick)
		if maid then
			maid:GiveTask(connection)
		end
	end
	return scrim
end

-- The UIScale factor `gui` is drawn at (product of its ancestors' UIScales).
function Common.EffectiveScale(gui: Instance?): number
	local scale = 1
	local node = gui
	while node do
		local uiScale = node:FindFirstChildOfClass("UIScale")
		if uiScale then
			scale *= uiScale.Scale
		end
		node = node.Parent
	end
	return math.max(scale, 0.001)
end

return Common
