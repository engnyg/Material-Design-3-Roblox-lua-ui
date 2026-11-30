--[[
	Material 3 Progress Indicators.

	MD3.ProgressIndicator.Linear({ Value = 0.4, Parent = frame })            -- determinate
	MD3.ProgressIndicator.Linear({ Indeterminate = true, Parent = frame })
	MD3.ProgressIndicator.Circular({ Value = 0.4, Parent = frame })          -- determinate
	MD3.ProgressIndicator.Circular({ Indeterminate = true, Parent = frame })

	M3 Expressive wavy indicators: add Wavy = true to either. The active
	part becomes a travelling wave, with a 4 px gap before the track and a
	stop dot at its end (determinate). Optional: Thickness (4, or 8 for the
	thick style), Amplitude, Wavelength, Speed (wavelengths per second).

	MD3.ProgressIndicator.Linear({ Wavy = true, Value = 0.6, Parent = frame })
	MD3.ProgressIndicator.Circular({ Wavy = true, Indeterminate = true, Parent = frame })
]]
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Theme = require(Root.Core.Theme)
local Shape = require(Root.Core.Shape)
local Common = require(script.Parent.Common)

local ProgressIndicator = {}
local WavyLinear, WavyCircular -- defined below

--============================== Linear ==============================--

local Linear = {}
Linear.__index = Linear

function ProgressIndicator.Linear(props)
	props = props or {}
	if props.Wavy then
		return WavyLinear.new(props)
	end
	local self = setmetatable({}, Linear)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._value = math.clamp(props.Value or 0, 0, 1)
	self._indeterminate = props.Indeterminate or false

	local track = Create("Frame") {
		Name = props.Name or "MD3LinearProgress",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Size = props.Size or UDim2.new(1, 0, 0, 4),
		LayoutOrder = props.LayoutOrder or 0,
	}
	Shape.Corner(Shape.Full, track)

	local bar = Create("Frame") {
		Name = "Bar",
		BorderSizePixel = 0,
		Size = UDim2.new(self._indeterminate and 0.3 or self._value, 0, 1, 0),
		Parent = track,
	}
	Shape.Corner(Shape.Full, bar)

	self.Instance = track
	self._bar = bar

	self:_applyTheme()

	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if self._indeterminate then
		self:_startIndeterminate()
	end

	if props.Parent then
		track.Parent = props.Parent
	end

	return self
end

function Linear:_applyTheme()
	self.Instance.BackgroundColor3 = self._theme.Colors.SecondaryContainer
	self._bar.BackgroundColor3 = self._theme.Colors.Primary
end

function Linear:_startIndeterminate()
	task.spawn(function()
		while self._indeterminate and self.Instance.Parent do
			local tween = TweenService:Create(self._bar, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
				Position = UDim2.new(0.85, 0, 0, 0),
			})
			self._bar.Position = UDim2.new(-0.3, 0, 0, 0)
			tween:Play()
			tween.Completed:Wait()
		end
	end)
end

function Linear:SetValue(value: number)
	self._indeterminate = false
	self._value = math.clamp(value, 0, 1)
	TweenService:Create(self._bar, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
		Size = UDim2.new(self._value, 0, 1, 0),
	}):Play()
end

function Linear:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Linear:Destroy()
	self._indeterminate = false
	self._maid:Destroy()
	self.Instance:Destroy()
end

--============================== Circular ==============================--

local Circular = {}
Circular.__index = Circular

local EPS = 0.004

local function arcSequence(value: number)
	if value <= 0 then
		return NumberSequence.new(1)
	elseif value >= 1 then
		return NumberSequence.new(0)
	end
	-- Keypoint times must be strictly increasing, so keep value-EPS above 0.
	value = math.clamp(value, 2 * EPS, 1 - EPS)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(value - EPS, 0),
		NumberSequenceKeypoint.new(value, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

function ProgressIndicator.Circular(props)
	props = props or {}
	if props.Wavy then
		return WavyCircular.new(props)
	end
	local self = setmetatable({}, Circular)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._value = math.clamp(props.Value or 0.25, 0, 1)
	self._indeterminate = props.Indeterminate or false
	local diameter = props.Diameter or 40

	local root = Create("Frame") {
		Name = props.Name or "MD3CircularProgress",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(diameter, diameter),
		LayoutOrder = props.LayoutOrder or 0,
	}

	local track = Create("Frame") {
		Name = "Track",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	}
	Shape.Corner(Shape.Full, track)
	local trackStroke = Create("UIStroke") {
		Thickness = props.Thickness or 4,
		Parent = track,
	}
	self._trackStroke = trackStroke

	local active = Create("Frame") {
		Name = "Active",
		BackgroundTransparency = 1,
		Rotation = -90,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	}
	Shape.Corner(Shape.Full, active)
	local activeStroke = Create("UIStroke") {
		Thickness = props.Thickness or 4,
		Parent = active,
	}
	local gradient = Create("UIGradient") {
		Transparency = arcSequence(self._value),
		Parent = activeStroke,
	}
	self._activeFrame = active
	self._activeStroke = activeStroke
	self._gradient = gradient

	self.Instance = root

	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if self._indeterminate then
		self:_startIndeterminate()
	end

	if props.Parent then
		root.Parent = props.Parent
	end

	return self
end

function Circular:_applyTheme()
	self._trackStroke.Color = self._theme.Colors.SecondaryContainer
	self._activeStroke.Color = self._theme.Colors.Primary
end

function Circular:_startIndeterminate()
	if not self._indeterminate then
		self._gradient.Transparency = arcSequence(0.28)
	end
	task.spawn(function()
		while self._indeterminate and self.Instance.Parent do
			local tween = TweenService:Create(self._activeFrame, TweenInfo.new(1.1, Enum.EasingStyle.Linear), {
				Rotation = self._activeFrame.Rotation + 360,
			})
			tween:Play()
			tween.Completed:Wait()
		end
	end)
end

function Circular:SetValue(value: number)
	self._indeterminate = false
	self._value = math.clamp(value, 0, 1)
	self._gradient.Transparency = arcSequence(self._value)
end

function Circular:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Circular:Destroy()
	self._indeterminate = false
	self._maid:Destroy()
	self.Instance:Destroy()
end

--============================== Wavy (M3 Expressive) ==============================--

local TAU = 2 * math.pi
local GAP = 4 -- md.comp.progress-indicator.active-indicator-track-space
local STEP = 4 -- px between samples of the wave

-- Roblox can't stroke a path, so lines are a chain of short capsules:
-- rotated frames with fully round corners, each spanning two sample points
-- plus the line's thickness, so neighbours overlap into one smooth line
-- with round caps. Frames are pooled and reused every frame.
local Strokes = {}
Strokes.__index = Strokes

function Strokes.new(parent: GuiObject, thickness: number, zIndex: number)
	return setmetatable({ _parent = parent, _thickness = thickness, _zIndex = zIndex, _pool = {}, _used = 0 }, Strokes)
end

function Strokes:Begin()
	self._used = 0
end

-- A capsule whose cap centers are (x1, y1) and (x2, y2); equal points draw a dot.
function Strokes:Segment(x1: number, y1: number, x2: number, y2: number, color: Color3)
	self._used += 1
	local segment = self._pool[self._used]
	if not segment then
		segment = Create("Frame") {
			Name = "Stroke",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = self._zIndex,
			[1] = Create("UICorner") { CornerRadius = UDim.new(1, 0) },
			Parent = self._parent,
		}
		self._pool[self._used] = segment
	end
	local dx, dy = x2 - x1, y2 - y1
	local thickness = self._thickness
	segment.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
	segment.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + thickness, thickness)
	segment.Rotation = math.deg(math.atan2(dy, dx))
	segment.BackgroundColor3 = color
	segment.Visible = true
end

-- A line through `points` ({ x1, y1, x2, y2, ... }).
function Strokes:Polyline(points, color: Color3)
	if #points == 2 then
		self:Segment(points[1], points[2], points[1], points[2], color)
		return
	end
	for i = 1, #points - 3, 2 do
		self:Segment(points[i], points[i + 1], points[i + 2], points[i + 3], color)
	end
end

-- Hides the pooled frames this frame didn't use.
function Strokes:End()
	for i = self._used + 1, #self._pool do
		self._pool[i].Visible = false
	end
end

-- M3 flattens the wave near 0% and 100%.
local function ramp(progress: number): number
	return math.clamp(progress / 0.1, 0, 1) * math.clamp((1 - progress) / 0.1, 0, 1)
end

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- Shared by both wavy indicators.
local Wavy = {}
Wavy.__index = Wavy

function Wavy._init(self, props, defaults)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._thickness = props.Thickness or 4
	self._amplitude = props.Amplitude or defaults.amplitude
	self._wavelength = props.Wavelength or (if props.Indeterminate then defaults.indeterminateWavelength else defaults.wavelength)
	self._speed = props.Speed or 1
	self._value = math.clamp(props.Value or 0, 0, 1)
	self._shown = self._value
	self._indeterminate = props.Indeterminate == true
	self._phase = 0
	self._clock = 0
end

function Wavy._start(self, root: GuiObject, props)
	self.Instance = root
	self._track = Strokes.new(root, self._thickness, root.ZIndex + 1)
	self._active = Strokes.new(root, self._thickness, root.ZIndex + 2)
	self:_draw()
	self._maid:GiveTask(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_draw()
	end))
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_draw()
	end))
	self._maid:GiveTask(RunService.Heartbeat:Connect(function(dt)
		if root.Parent and root.Visible then
			self._clock += dt
			-- The wave travels forward; a new value is eased toward.
			self._phase = (self._phase + dt * TAU * self._speed) % TAU
			self._shown += (self._value - self._shown) * math.min(1, dt * 10)
			self:_draw()
		end
	end))
	if props.Parent then
		root.Parent = props.Parent
	end
end

-- Size in the indicator's own units (screen pixels / UIScale).
function Wavy:_size(): (number, number)
	local root = self.Instance
	local scale = Common.EffectiveScale(root)
	return root.AbsoluteSize.X / scale, root.AbsoluteSize.Y / scale
end

-- Determinate from now on (a value tweens unless `instant`).
function Wavy:SetValue(value: number, instant: boolean?)
	self._indeterminate = false
	self._value = math.clamp(value, 0, 1)
	if instant then
		self._shown = self._value
	end
	self:_draw()
end

function Wavy:GetValue(): number
	return self._value
end

function Wavy:SetIndeterminate(indeterminate: boolean)
	self._indeterminate = indeterminate
	self._clock = 0
	self:_draw()
end

function Wavy:SetTheme(theme)
	self._theme = theme
	self:_draw()
end

function Wavy:Destroy()
	self._maid:Destroy()
	self.Instance:Destroy()
end

--== Wavy linear ==--

WavyLinear = setmetatable({}, { __index = Wavy })
WavyLinear.__index = WavyLinear

-- md.comp.progress-indicator.linear.*
local LINEAR = { amplitude = 3, wavelength = 40, indeterminateWavelength = 20 }
local LINEAR_CYCLE = 1.8 -- s per indeterminate sweep

function WavyLinear.new(props)
	local self = setmetatable({}, WavyLinear)
	Wavy._init(self, props, LINEAR)
	-- md.comp.progress-indicator.linear.with-wave-height: thickness + both swings.
	local height = self._thickness + 2 * self._amplitude
	local root = Create("Frame") {
		Name = props.Name or "MD3WavyLinearProgress",
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, height),
		LayoutOrder = props.LayoutOrder or 0,
	}
	Wavy._start(self, root, props)
	return self
end

function WavyLinear:_draw()
	local width, height = self:_size()
	if width <= 0 then
		return
	end
	local c = self._theme.Colors
	local half = self._thickness / 2
	local mid = height / 2
	local track, active = self._track, self._active
	track:Begin()
	active:Begin()

	-- The active part's extent, in px.
	local from, to, amplitude
	if self._indeterminate then
		local u = (self._clock % LINEAR_CYCLE) / LINEAR_CYCLE
		to = smooth(math.clamp(u * 1.5, 0, 1)) * width
		from = smooth(math.clamp(u * 1.5 - 0.5, 0, 1)) * width
		amplitude = self._amplitude
	else
		from, to = 0, self._shown * width
		amplitude = self._amplitude * ramp(self._shown)
	end

	local hasActive = to - from >= half
	-- Track before (indeterminate) and after the active part, GAP away.
	local trackStart = if hasActive then to + GAP + half else half
	if hasActive and from > 0 and from - GAP - half >= half then
		track:Segment(half, mid, from - GAP - half, mid, c.SecondaryContainer)
	end
	if width - half >= trackStart then
		track:Segment(trackStart, mid, width - half, mid, c.SecondaryContainer)
		-- The stop dot marks where 100% is.
		if not self._indeterminate then
			active:Segment(width - half, mid, width - half, mid, c.Primary)
		end
	end

	if hasActive then
		local a, b = from + half, math.max(to - half, from + half)
		local count = math.max(1, math.ceil((b - a) / STEP))
		local points = table.create((count + 1) * 2)
		local k = TAU / self._wavelength
		for i = 0, count do
			local x = a + (b - a) * i / count
			table.insert(points, x)
			table.insert(points, mid + amplitude * math.sin(k * x - self._phase))
		end
		active:Polyline(points, c.Primary)
	end
	track:End()
	active:End()
end

--== Wavy circular ==--

WavyCircular = setmetatable({}, { __index = Wavy })
WavyCircular.__index = WavyCircular

-- md.comp.progress-indicator.circular.*
local CIRCULAR = { amplitude = 1.6, wavelength = 15, indeterminateWavelength = 15 }

function WavyCircular.new(props)
	local self = setmetatable({}, WavyCircular)
	Wavy._init(self, props, CIRCULAR)
	-- md.comp.progress-indicator.circular.with-wave-size
	local diameter = props.Diameter or (if self._thickness >= 8 then 52 else 48)
	local root = Create("Frame") {
		Name = props.Name or "MD3WavyCircularProgress",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(diameter, diameter),
		LayoutOrder = props.LayoutOrder or 0,
	}
	Wavy._start(self, root, props)
	return self
end

-- Points along an arc (angles clockwise from 12 o'clock, radians), the
-- radius swinging by `amplitude`. The wave is pinned to the circle (not
-- to the arc's start), so it doesn't slide as the arc grows.
function WavyCircular:_arc(center: number, radius: number, from: number, to: number, amplitude: number)
	local count = math.max(1, math.ceil((to - from) * radius / STEP))
	local points = table.create((count + 1) * 2)
	-- A whole number of waves around the circle, so it closes cleanly.
	local waves = math.max(1, math.round(TAU * radius / self._wavelength))
	for i = 0, count do
		local angle = from + (to - from) * i / count
		local r = radius + amplitude * math.sin(waves * angle - self._phase)
		table.insert(points, center + r * math.sin(angle))
		table.insert(points, center - r * math.cos(angle))
	end
	return points
end

function WavyCircular:_draw()
	local size = self:_size()
	if size <= 0 then
		return
	end
	local c = self._theme.Colors
	local half = self._thickness / 2
	local center = size / 2
	local radius = center - self._amplitude - half
	if radius <= 0 then
		return
	end
	local track, active = self._track, self._active
	track:Begin()
	active:Begin()

	local from, to, amplitude
	if self._indeterminate then
		-- Spins while the arc grows and shrinks (no track, like M3).
		local spin = self._clock * TAU / 1.6
		local span = 0.08 + 0.62 * (0.5 - 0.5 * math.cos(self._clock * TAU / 1.4))
		from, to = spin, spin + span * TAU
		amplitude = self._amplitude
	else
		from, to = 0, self._shown * TAU
		amplitude = self._amplitude * ramp(self._shown)
	end

	local cap = half / radius -- a cap's length as an angle
	local gap = GAP / radius
	local hasActive = (to - from) * radius >= half
	if hasActive then
		active:Polyline(self:_arc(center, radius, from + cap, math.max(to - cap, from + cap), amplitude), c.Primary)
	end
	if not self._indeterminate then
		if hasActive then
			local a, b = to + gap + cap, from + TAU - gap - cap
			if b > a then
				track:Polyline(self:_arc(center, radius, a, b, 0), c.SecondaryContainer)
			end
		else
			track:Polyline(self:_arc(center, radius, 0, TAU, 0), c.SecondaryContainer)
		end
	end
	track:End()
	active:End()
end

return ProgressIndicator
