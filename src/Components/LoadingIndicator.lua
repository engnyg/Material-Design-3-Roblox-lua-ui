--[[
	Material 3 Expressive Loading indicator: a spinning shape that keeps
	morphing, for waits shorter than a few seconds (use ProgressIndicator for
	longer or measurable work). "Contained" puts it on a filled circle, for
	use over content.

	Roblox can't morph polygons, so the shape is two rounded squares, one
	turned 45 degrees: with small corners they make an eight-pointed
	"cookie", with full corners a circle, and the corners keep sliding
	between the two while it spins.

	local spinner = MD3.LoadingIndicator.new({ Contained = true, Parent = frame })
	spinner:Stop()   -- hides it; :Start() shows it again
]]
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Theme = require(Root.Core.Theme)
local Shape = require(Root.Core.Shape)

local LoadingIndicator = {}
LoadingIndicator.__index = LoadingIndicator

local CONTAINER = 48 -- md.comp.loading-indicator.container-width / height
local ACTIVE = 38 -- md.comp.loading-indicator.active-indicator-size
local SPIN = 1.6 -- s per turn
local MORPH = 0.65 -- s per star -> circle

function LoadingIndicator.new(props)
	props = props or {}
	local self = setmetatable({}, LoadingIndicator)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._contained = props.Contained == true
	self._tweens = {}
	local size = props.Size or CONTAINER
	local scale = size / CONTAINER

	local root = Create("Frame") {
		Name = props.Name or "MD3LoadingIndicator",
		BorderSizePixel = 0,
		BackgroundTransparency = if self._contained then 0 else 1,
		AnchorPoint = props.AnchorPoint or Vector2.new(0, 0),
		Position = props.Position or UDim2.new(0, 0, 0, 0),
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = props.LayoutOrder or 0,
		Visible = false,
	}
	Shape.Corner(Shape.Full, root)
	self.Instance = root

	-- The spinning part; its UIScale breathes with the morph.
	local spinner = Create("Frame") {
		Name = "Spinner",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(ACTIVE * scale, ACTIVE * scale),
		Parent = root,
	}
	self._spinner = spinner
	self._breath = Create("UIScale") { Parent = spinner }

	-- A square turned 45 degrees must fit too: side = size / sqrt(2).
	local side = 1 / math.sqrt(2)
	self._petals = {}
	for i, rotation in { 0, 45 } do
		local petal = Create("Frame") {
			Name = "Petal" .. i,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(side, side),
			Rotation = rotation,
			Parent = spinner,
		}
		local corner = Shape.Corner(UDim.new(0.18, 0), petal)
		table.insert(self._petals, { Frame = petal, Corner = corner })
	end

	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if props.Parent then
		root.Parent = props.Parent
	end
	if props.Start ~= false then
		self:Start()
	end
	return self
end

function LoadingIndicator:_applyTheme()
	local c = self._theme.Colors
	self.Instance.BackgroundColor3 = c.PrimaryContainer
	local color = if self._contained then c.OnPrimaryContainer else c.Primary
	for _, petal in self._petals do
		petal.Frame.BackgroundColor3 = color
	end
end

function LoadingIndicator:Start()
	self:Stop()
	self.Instance.Visible = true
	self.Running = true
	local function play(instance, info, goals)
		local tween = TweenService:Create(instance, info, goals)
		tween:Play()
		table.insert(self._tweens, tween)
	end
	local forever = -1
	self._spinner.Rotation = 0
	play(self._spinner, TweenInfo.new(SPIN, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, forever), { Rotation = 360 })
	local morph = TweenInfo.new(MORPH, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, forever, true)
	for _, petal in self._petals do
		petal.Corner.CornerRadius = UDim.new(0.18, 0)
		play(petal.Corner, morph, { CornerRadius = UDim.new(0.5, 0) })
	end
	-- A circle looks smaller than the star it came from: grow it a bit.
	self._breath.Scale = 1
	play(self._breath, morph, { Scale = 1.12 })
end

function LoadingIndicator:Stop()
	for _, tween in self._tweens do
		tween:Cancel()
	end
	table.clear(self._tweens)
	self.Running = false
	self.Instance.Visible = false
end

function LoadingIndicator:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function LoadingIndicator:Destroy()
	self:Stop()
	self._maid:Destroy()
	self.Instance:Destroy()
end

return LoadingIndicator
