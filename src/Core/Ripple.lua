-- M3 ripple: a circle that grows from the press point and fades out,
-- drawn over the StateLayer as press feedback.
--
-- Ripples are drawn inside a "Ripples" CanvasGroup that covers the surface
-- and copies its UICorner, so they're clipped to the surface's real shape.
-- ClipsDescendants only clips to the bounding box: ripples used to poke out
-- of the rounded corners of rows, and out of pill buttons altogether (those
-- don't clip at all). The group only exists while a ripple is playing.
local TweenService = game:GetService("TweenService")
local Create = require(script.Parent.Parent.Util.Create)

local Ripple = {}

local START_TRANSPARENCY = 0.7
local GROW = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- Starts fading 0.15 s in, while the circle is still growing.
local FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.15)

-- A touch that turns into a scroll shouldn't ripple every row it starts on.
-- Like Android's tap timeout, a touch ripple waits a moment and is dropped
-- if the finger has moved by then (a quick tap still ripples).
local TOUCH_DELAY = 0.08
local TOUCH_SLOP = 8 -- px

-- surface -> { Group = the clipping group, Count = ripples playing in it }
local groups = setmetatable({}, { __mode = "k" })

local function acquireGroup(surface: GuiObject)
	local entry = groups[surface]
	if entry and entry.Group.Parent == surface then
		entry.Count += 1
		return entry
	end

	local ok, group = pcall(Instance.new, "CanvasGroup")
	if not ok then -- no CanvasGroup: at least keep ripples inside the bounds
		group = Instance.new("Frame")
		group.ClipsDescendants = true
	end
	group.Name = "Ripples"
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Size = UDim2.fromScale(1, 1)
	group.ZIndex = surface.ZIndex + 2 -- above the StateLayer
	local corner = surface:FindFirstChildOfClass("UICorner")
	if corner then
		Create("UICorner") { CornerRadius = corner.CornerRadius, Parent = group }
	end
	group.Parent = surface

	entry = { Group = group, Count = 1 }
	groups[surface] = entry
	return entry
end

local function releaseGroup(surface: GuiObject, entry)
	entry.Count -= 1
	if entry.Count > 0 then
		return
	end
	if groups[surface] == entry then
		groups[surface] = nil
	end
	entry.Group:Destroy()
end

local function play(surface: GuiObject, point: Vector2, color: Color3)
	if not surface.Parent then
		return
	end
	local absPos, absSize = surface.AbsolutePosition, surface.AbsoluteSize
	if absSize.X <= 0 or absSize.Y <= 0 then
		return
	end

	-- Press point inside the surface, and a diameter that reaches the
	-- corner furthest from it.
	local x, y = point.X - absPos.X, point.Y - absPos.Y
	local dx = math.max(math.abs(x), math.abs(absSize.X - x))
	local dy = math.max(math.abs(y), math.abs(absSize.Y - y))
	local diameter = 2 * math.sqrt(dx * dx + dy * dy)

	-- Everything is in fractions of the surface's size. AbsolutePosition /
	-- AbsoluteSize are screen pixels, but offsets under a UIScale get scaled
	-- again: on phones (the window shrinks to fit) ripples used to start away
	-- from the finger, toward the top-left, and come out too small.
	-- RelativeXX measures both axes against the width, so it stays round.
	local entry = acquireGroup(surface)
	local circle = Create("Frame") {
		Name = "Ripple",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x / absSize.X, y / absSize.Y),
		Size = UDim2.fromScale(0, 0),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		BackgroundColor3 = color,
		BackgroundTransparency = START_TRANSPARENCY,
		BorderSizePixel = 0,
		[1] = Create("UICorner") { CornerRadius = UDim.new(1, 0) },
		Parent = entry.Group,
	}

	local scale = diameter / absSize.X
	TweenService:Create(circle, GROW, { Size = UDim2.fromScale(scale, scale) }):Play()
	local fade = TweenService:Create(circle, FADE, { BackgroundTransparency = 1 })
	fade.Completed:Once(function()
		circle:Destroy()
		releaseGroup(surface, entry)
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
