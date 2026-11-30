-- Material 3 shape scale (corner radius tokens), including the M3
-- Expressive steps (LargeIncreased, ExtraLargeIncreased, ExtraExtraLarge).
local Shape = {
	None = UDim.new(0, 0),
	ExtraSmall = UDim.new(0, 4),
	Small = UDim.new(0, 8),
	Medium = UDim.new(0, 12),
	Large = UDim.new(0, 16),
	LargeIncreased = UDim.new(0, 20),
	ExtraLarge = UDim.new(0, 28),
	ExtraLargeIncreased = UDim.new(0, 32),
	ExtraExtraLarge = UDim.new(0, 48),
	Full = UDim.new(1, 0), -- pill / fully rounded, pair with UICorner on a fixed-height element
}

function Shape.Corner(radius: UDim, parent: Instance?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	if parent then
		corner.Parent = parent
	end
	return corner
end

local function clipGroup(name: string, zIndex: number)
	local ok, group = pcall(Instance.new, "CanvasGroup")
	if not ok then -- no CanvasGroup: square corners, but still clipped
		group = Instance.new("Frame")
		group.ClipsDescendants = true
	end
	group.Name = name
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.ZIndex = zIndex
	return group
end

--[[
	A surface whose two ends are rounded differently: UICorner rounds all
	four corners alike, but connected button groups and split buttons have
	fully round outer corners and small inner ones.

	Two nested CanvasGroups each clip to one end's radius. The outer one
	spans twice the host toward the end side, so only its start corners
	touch the host; the inner one spans twice the host toward the start
	side. What they both let through is the host's rectangle with
	`startRadius` corners at the start (left, or top when `vertical`) and
	`endRadius` corners at the end. Everything is in scale units, so it
	follows the host's size (AutomaticSize, UIScale).

	Put the background, state layer and ripples in `.Body`, which covers the
	host exactly; keep text and icons outside it (ZIndex above `.Instance`)
	so they aren't rasterized into the groups.

	local sided = Shape.Sided(button, Shape.Full, UDim.new(0, 8))
	sided.Body.BackgroundColor3 = color
	sided:SetRadii(Shape.Full, UDim.new(0.5, 0), tweenInfo) -- morph
]]
function Shape.Sided(host: GuiObject, startRadius: UDim, endRadius: UDim, vertical: boolean?)
	local outer = clipGroup("SidedStart", host.ZIndex)
	local inner = clipGroup("SidedEnd", host.ZIndex)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BorderSizePixel = 0
	body.ZIndex = host.ZIndex
	if vertical then
		outer.Size = UDim2.fromScale(1, 2)
		inner.Position = UDim2.fromScale(0, -0.5)
		inner.Size = UDim2.fromScale(1, 1)
		body.Position = UDim2.fromScale(0, 0.5)
		body.Size = UDim2.fromScale(1, 0.5)
	else
		outer.Size = UDim2.fromScale(2, 1)
		inner.Position = UDim2.fromScale(-0.5, 0)
		inner.Size = UDim2.fromScale(1, 1)
		body.Position = UDim2.fromScale(0.5, 0)
		body.Size = UDim2.fromScale(0.5, 1)
	end
	local startCorner = Shape.Corner(startRadius, outer)
	local endCorner = Shape.Corner(endRadius, inner)
	body.Parent = inner
	inner.Parent = outer
	outer.Parent = host

	local sided = { Instance = outer, Body = body, StartCorner = startCorner, EndCorner = endCorner }
	function sided:SetRadii(newStart: UDim, newEnd: UDim, tweenInfo: TweenInfo?)
		if tweenInfo then
			local TweenService = game:GetService("TweenService")
			TweenService:Create(startCorner, tweenInfo, { CornerRadius = newStart }):Play()
			TweenService:Create(endCorner, tweenInfo, { CornerRadius = newEnd }):Play()
		else
			startCorner.CornerRadius = newStart
			endCorner.CornerRadius = newEnd
		end
	end
	return sided
end

return Shape
