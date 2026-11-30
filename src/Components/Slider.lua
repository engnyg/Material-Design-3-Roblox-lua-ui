--[[
	Material 3 (Expressive) Slider, continuous or stepped.

	local slider = MD3.Slider.new({ Min = 0, Max = 100, Value = 50, Step = 1, Parent = row })
	slider.Changed:Connect(function(value) ... end)

	Size = "XSmall" (default) | "Small" | "Medium" | "Large" | "XLarge":
	track 16 / 24 / 40 / 56 / 96 px tall. (A UDim2 still sets the frame's
	size, with the XSmall track.) Medium and up can show an Icon inside the
	active track. A 4 px handle bar splits the track with a 6 px gap on each
	side; a dot marks the end; a value label shows while dragging
	(ValueIndicator = false hides it, Format = function(value) -> text).
]]
local UserInputService = game:GetService("UserInputService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local Common = require(script.Parent.Common)

local Slider = {}
Slider.__index = Slider

-- md.comp.slider.<size>.*: track height, handle height, the outer corner
-- of the active / inactive track, and the track icon.
local SIZES = {
	XSmall = { track = 16, handle = 44, corner = 8 },
	Small = { track = 24, handle = 44, corner = 8 },
	Medium = { track = 40, handle = 44, corner = 12, icon = 24, iconPadding = 6 },
	Large = { track = 56, handle = 68, corner = 16, icon = 24, iconPadding = 6 },
	XLarge = { track = 96, handle = 108, corner = 28, icon = 32, iconPadding = 8 },
}
Slider.Sizes = SIZES

local HANDLE_WIDTH = 4 -- md.comp.slider.handle-width
local GAP = 6 -- md.comp.slider.active-handle-leading / trailing-space
local INNER = UDim.new(0, 2) -- md.comp.slider.active-track-inner-corner
local STOP = 4 -- md.comp.slider.stop-indicator-size (and trailing space)

function Slider.new(props)
	props = props or {}
	local self = setmetatable({}, Slider)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._min = props.Min or 0
	self._max = props.Max or 100
	self._step = props.Step
	self._value = math.clamp(props.Value or self._min, self._min, self._max)
	self._disabled = props.Disabled or false
	self._dragging = false
	self._format = props.Format
	self.Changed = Signal.new()

	local sizeName = if type(props.Size) == "string" then props.Size else "XSmall"
	local spec = SIZES[sizeName] or error(`Unknown Slider size "{sizeName}"`)
	self._spec = spec

	local root = Create("Frame") {
		Name = props.Name or "MD3Slider",
		BackgroundTransparency = 1,
		Size = if typeof(props.Size) == "UDim2" then props.Size else UDim2.new(1, 0, 0, spec.handle),
		LayoutOrder = props.LayoutOrder or 0,
	}

	-- Invisible full-size button so clicking / tapping anywhere on the
	-- track jumps there and starts a drag, not just on the handle.
	local hitArea = Create("TextButton") {
		Name = "TrackHitArea",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = root.ZIndex + 5,
		Parent = root,
	}
	self._trackHitArea = hitArea

	-- Tracks: round on their outer end, 2 px on the end facing the handle.
	local function track(name, startRadius, endRadius)
		local host = Create("Frame") {
			Name = name,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Size = UDim2.new(0, 0, 0, spec.track),
			Parent = root,
		}
		local sided = Shape.Sided(host, startRadius, endRadius)
		sided.Body.BackgroundColor3 = Color3.new(1, 1, 1)
		return host, sided
	end
	self._activeTrack, self._activeSided = track("ActiveTrack", UDim.new(0, spec.corner), INNER)
	self._inactiveTrack, self._inactiveSided = track("InactiveTrack", INNER, UDim.new(0, spec.corner))

	self._stop = Create("Frame") {
		Name = "Stop",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -(STOP + STOP / 2), 0.5, 0),
		Size = UDim2.fromOffset(STOP, STOP),
		ZIndex = root.ZIndex + 2,
		Parent = root,
	}
	Shape.Corner(Shape.Full, self._stop)

	self._handle = Create("Frame") {
		Name = "Handle",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(HANDLE_WIDTH, spec.handle),
		ZIndex = root.ZIndex + 3,
		Parent = root,
	}
	Shape.Corner(Shape.Full, self._handle)

	if props.Icon and spec.icon then
		self._icon = Common.Icon(props.Icon, spec.icon, self._activeTrack, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, spec.iconPadding + 4, 0.5, 0),
			ZIndex = root.ZIndex + 2,
			Managed = false,
		})
	end

	-- Value label above the handle while dragging.
	if props.ValueIndicator ~= false then
		self._valueLabel = Create("TextLabel") {
			Name = "Value",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(0, 32),
			AutomaticSize = Enum.AutomaticSize.X,
			Visible = false,
			ZIndex = root.ZIndex + 6,
			Parent = root,
		}
		Shape.Corner(Shape.Full, self._valueLabel)
		Create("UIPadding") { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = self._valueLabel }
		Create("UISizeConstraint") { MinSize = Vector2.new(48, 32), Parent = self._valueLabel }
		Typography.Apply(self._valueLabel, "LabelLarge")
	end

	self.Instance = root
	self._handleArea = hitArea -- (kept for code that toggled .Active)

	self:_render(false)
	self:_bindInput()

	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_render(false)
	end))
	self._maid:GiveTask(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_render(false)
	end))

	if props.Parent then
		root.Parent = props.Parent
	end

	return self
end

function Slider:_alphaFor(value: number): number
	if self._max == self._min then
		return 0
	end
	return (value - self._min) / (self._max - self._min)
end

function Slider:_text(): string
	if self._format then
		return tostring(self._format(self._value))
	end
	local value = self._value
	if self._step and self._step >= 1 then
		return tostring(math.round(value))
	end
	return string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", "")
end

-- Everything is placed in fractions of the slider plus fixed offsets, so
-- it needs no pixel measurements (and follows UIScale): the handle's center
-- runs from HANDLE_WIDTH / 2 to width - HANDLE_WIDTH / 2.
function Slider:_render(animate: boolean)
	local c = self._theme.Colors
	local spec = self._spec
	local alpha = self:_alphaFor(self._value)
	local disabled = self._disabled
	local half = HANDLE_WIDTH / 2
	local centerOffset = half - alpha * HANDLE_WIDTH -- handle center = alpha * width + centerOffset

	local handlePos = UDim2.new(alpha, centerOffset, 0.5, 0)
	local activeSize = UDim2.new(alpha, centerOffset - half - GAP, 0, spec.track)
	local inactivePos = UDim2.new(alpha, centerOffset + half + GAP, 0.5, 0)
	local inactiveSize = UDim2.new(1 - alpha, -(centerOffset + half + GAP), 0, spec.track)

	local goals = {
		{ self._handle, { Position = handlePos } },
		{ self._activeTrack, { Position = UDim2.fromScale(0, 0.5), Size = activeSize } },
		{ self._inactiveTrack, { Position = inactivePos, Size = inactiveSize } },
	}
	for _, goal in goals do
		if animate then
			Motion.Animate(goal[1], goal[2], Motion.Spring.FastSpatial)
		else
			for k, v in goal[2] do
				goal[1][k] = v
			end
		end
	end
	-- A track shorter than its rounded end would look broken: hide it.
	self._activeTrack.Visible = alpha > 0.001
	self._inactiveTrack.Visible = alpha < 0.999
	self._stop.Visible = alpha < 0.999

	local primary = if disabled then c.OnSurface else c.Primary
	self._activeSided.Body.BackgroundColor3 = primary
	self._activeSided.Body.BackgroundTransparency = if disabled then 0.62 else 0
	self._inactiveSided.Body.BackgroundColor3 = if disabled then c.OnSurface else c.SecondaryContainer
	self._inactiveSided.Body.BackgroundTransparency = if disabled then 0.88 else 0
	self._handle.BackgroundColor3 = primary
	self._handle.BackgroundTransparency = if disabled then 0.62 else 0
	self._stop.BackgroundColor3 = if disabled then c.OnSurface else c.OnSecondaryContainer
	if self._icon then
		Common.SetIconColor(self._icon, if disabled then c.OnSurface else c.OnPrimary)
		-- Only when the active track is long enough to hold it.
		local width = self._activeTrack.AbsoluteSize.X
		self._icon.Visible = width >= spec.icon + 2 * spec.iconPadding + 8 or (width == 0 and alpha > 0.15)
	end
	local label = self._valueLabel
	if label then
		label.BackgroundColor3 = c.InverseSurface
		label.TextColor3 = c.InverseOnSurface
		label.Text = self:_text()
		label.Position = UDim2.new(alpha, centerOffset, 0.5, -(spec.handle / 2 + 4))
		label.Visible = self._dragging
	end
end

function Slider:_valueFromInputX(inputX: number): number
	local abs = self.Instance.AbsolutePosition.X
	local width = self.Instance.AbsoluteSize.X
	if width <= 0 then
		return self._value
	end
	local alpha = math.clamp((inputX - abs) / width, 0, 1)
	local value = self._min + alpha * (self._max - self._min)
	if self._step then
		value = math.round(value / self._step) * self._step
	end
	return math.clamp(value, self._min, self._max)
end

function Slider:_bindInput()
	local function beginDrag(input)
		if self._disabled then
			return
		end
		self._dragging = true
		self:SetValue(self:_valueFromInputX(input.Position.X))
		self:_render(true)

		local moveConn, endConn
		moveConn = UserInputService.InputChanged:Connect(function(moveInput)
			if moveInput.UserInputType == Enum.UserInputType.MouseMovement or moveInput.UserInputType == Enum.UserInputType.Touch then
				if self._dragging then
					self:SetValue(self:_valueFromInputX(moveInput.Position.X))
				end
			end
		end)
		endConn = UserInputService.InputEnded:Connect(function(endInput)
			if endInput.UserInputType == Enum.UserInputType.MouseButton1 or endInput.UserInputType == Enum.UserInputType.Touch then
				self._dragging = false
				moveConn:Disconnect()
				endConn:Disconnect()
				self:_render(true)
			end
		end)
		self._maid:GiveTask(moveConn)
		self._maid:GiveTask(endConn)
	end

	self._maid:GiveTask(self._trackHitArea.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			beginDrag(input)
		end
	end))
end

function Slider:SetValue(value: number, silent: boolean?)
	value = math.clamp(value, self._min, self._max)
	if value == self._value then
		return
	end
	self._value = value
	self:_render(true)
	if not silent then
		self.Changed:Fire(value)
	end
end

function Slider:GetValue(): number
	return self._value
end

function Slider:SetDisabled(disabled: boolean)
	self._disabled = disabled
	self._trackHitArea.Active = not disabled
	self:_render(false)
end

function Slider:SetTheme(theme)
	self._theme = theme
	self:_render(false)
end

function Slider:Destroy()
	self._maid:Destroy()
	self.Changed:DisconnectAll()
	self.Instance:Destroy()
end

return Slider
