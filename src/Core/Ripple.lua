-- M3 ripple: press feedback that grows out of the press point, drawn over
-- the StateLayer, then fades.
--
-- The ripple starts as a small circle at the press point and grows, moving
-- and rounding as it goes, into exactly the surface's own shape (its
-- rectangle and UICorner radius). Position, size and corner radius all
-- change linearly together, so every in-between shape is a blend of the
-- start circle and the surface shape; both lie inside the (convex) surface
-- shape, so every blend does too. It never leaves the surface's bounds:
--   * nothing to clip (no CanvasGroup), whatever the surface's shape;
--   * a surface with AutomaticSize doesn't grow with it. Earlier versions
--     drew a circle bigger than the surface and clipped it, and the circle
--     stretched auto-sized buttons and rows while it played.
local TweenService = game:GetService("TweenService")
local Create = require(script.Parent.Parent.Util.Create)

local Ripple = {}

local START_TRANSPARENCY = 0.7
local GROW = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- Starts fading 0.15 s in, while it's still growing.
local FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.15)

-- A touch that turns into a scroll shouldn't ripple every row it starts on.
-- Like Android's tap timeout, a touch ripple waits a moment and is dropped
-- if the finger has moved by then (a quick tap still ripples).
local TOUCH_DELAY = 0.08
local TOUCH_SLOP = 8 -- px

-- The UIScale factor `gui`'s children are drawn at (its own and its
-- ancestors' UIScales): screen pixels / this = the surface's own units.
local function effectiveScale(gui: Instance): number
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

local function play(surface: GuiObject, point: Vector2, color: Color3)
	if not surface.Parent then
		return
	end
	local absPos, absSize = surface.AbsolutePosition, surface.AbsoluteSize
	if absSize.X <= 0 or absSize.Y <= 0 then
		return
	end

	-- In the surface's own units (offsets inside it are scaled by UIScale).
	local scale = effectiveScale(surface)
	local width, height = absSize.X / scale, absSize.Y / scale
	local shortest = math.min(width, height)
	local corner = surface:FindFirstChildOfClass("UICorner")
	local radius = 0
	if corner then
		radius = corner.CornerRadius.Scale * shortest + corner.CornerRadius.Offset
	end
	radius = math.clamp(radius, 0, shortest / 2)

	-- Start: a small circle at the press point, pulled inside the rounded
	-- corners when the press landed in one (or outside the shape).
	local x = math.clamp((point.X - absPos.X) / scale, radius, width - radius)
	local y = math.clamp((point.Y - absPos.Y) / scale, radius, height - radius)
	local startRadius = math.min(radius, shortest / 2) * 0.6

	local ripple = Create("Frame") {
		Name = "Ripple",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x / width, y / height),
		Size = UDim2.fromOffset(startRadius * 2, startRadius * 2),
		BackgroundColor3 = color,
		BackgroundTransparency = START_TRANSPARENCY,
		BorderSizePixel = 0,
		ZIndex = surface.ZIndex + 2, -- above the StateLayer
		Parent = surface,
	}
	local rippleCorner = Create("UICorner") { CornerRadius = UDim.new(0, startRadius), Parent = ripple }

	-- End: the surface's own shape, filling it.
	TweenService:Create(ripple, GROW, {
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
	}):Play()
	TweenService:Create(rippleCorner, GROW, { CornerRadius = UDim.new(0, radius) }):Play()
	local fade = TweenService:Create(ripple, FADE, { BackgroundTransparency = 1 })
	fade.Completed:Once(function()
		ripple:Destroy()
	end)
	fade:Play()
end

local function isPoint(value): boolean
	local kind = typeof(value)
	return kind == "Vector2" or kind == "Vector3"
end

-- `input` is the press's InputObject, or a screen position (InputObject's
-- Position is a Vector3 in Roblox; only its X / Y matter).
function Ripple.Emit(surface: GuiObject, input: InputObject | Vector2 | Vector3, color: Color3)
	local position = if isPoint(input) then input else (input :: InputObject).Position
	local point = Vector2.new(position.X, position.Y)

	if not isPoint(input) and (input :: InputObject).UserInputType == Enum.UserInputType.Touch then
		local touch = input :: InputObject
		task.delay(TOUCH_DELAY, function()
			local now = touch.Position
			if (Vector2.new(now.X, now.Y) - point).Magnitude <= TOUCH_SLOP then
				play(surface, point, color)
			end
		end)
		return
	end

	play(surface, point, color)
end

return Ripple
