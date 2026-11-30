-- Material 3 motion tokens (durations) and the closest built-in Roblox easing
-- equivalents to the M3 "standard" / "emphasized" curves (Roblox TweenInfo
-- doesn't accept arbitrary cubic-bezier control points, so these are the
-- nearest EasingStyle/EasingDirection matches).
--
-- M3 Expressive moves on springs instead of curves: Motion.Spring holds the
-- six spring tokens and Motion.Animate runs one (TweenService can't).
local RunService = game:GetService("RunService")
local Signal = require(script.Parent.Parent.Util.Signal)

local Motion = {}

Motion.Duration = {
	Short1 = 0.05,
	Short2 = 0.10,
	Short3 = 0.15,
	Short4 = 0.20,
	Medium1 = 0.25,
	Medium2 = 0.30,
	Medium3 = 0.35,
	Medium4 = 0.40,
	Long1 = 0.45,
	Long2 = 0.50,
	Long3 = 0.55,
	Long4 = 0.60,
	ExtraLong1 = 0.70,
	ExtraLong2 = 0.80,
	ExtraLong3 = 0.90,
	ExtraLong4 = 1.00,
}

function Motion.Standard(duration: number?): TweenInfo
	return TweenInfo.new(duration or Motion.Duration.Medium2, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
end

function Motion.Emphasized(duration: number?): TweenInfo
	return TweenInfo.new(duration or Motion.Duration.Medium4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

function Motion.Decelerate(duration: number?): TweenInfo
	return TweenInfo.new(duration or Motion.Duration.Short4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
end

function Motion.Accelerate(duration: number?): TweenInfo
	return TweenInfo.new(duration or Motion.Duration.Short2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

-- md.sys.motion.spring.*: "spatial" springs move things (position, size,
-- shape) and may overshoot a little; "effects" springs change color and
-- opacity and never overshoot.
Motion.Spring = {
	FastSpatial = { Damping = 0.9, Stiffness = 1400 },
	DefaultSpatial = { Damping = 0.9, Stiffness = 700 },
	SlowSpatial = { Damping = 0.9, Stiffness = 300 },
	FastEffects = { Damping = 1, Stiffness = 3800 },
	DefaultEffects = { Damping = 1, Stiffness = 1600 },
	SlowEffects = { Damping = 1, Stiffness = 800 },
}

-- Property values as plain number lists, so one spring can drive any of them.
local function pack(value)
	local kind = typeof(value)
	if kind == "number" then
		return { value }, kind
	elseif kind == "UDim2" then
		return { value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset }, kind
	elseif kind == "UDim" then
		return { value.Scale, value.Offset }, kind
	elseif kind == "Vector2" then
		return { value.X, value.Y }, kind
	elseif kind == "Color3" then
		return { value.R, value.G, value.B }, kind
	end
	return nil, kind
end

local function unpack(list, kind)
	if kind == "number" then
		return list[1]
	elseif kind == "UDim2" then
		return UDim2.new(list[1], list[2], list[3], list[4])
	elseif kind == "UDim" then
		return UDim.new(list[1], list[2])
	elseif kind == "Vector2" then
		return Vector2.new(list[1], list[2])
	end
	return Color3.new(math.clamp(list[1], 0, 1), math.clamp(list[2], 0, 1), math.clamp(list[3], 0, 1))
end

local STEP = 1 / 240 -- integration step, s
local running = {} -- instance -> { [property] = state }
local count = 0
local connection = nil

local function remove(instance, property, state): boolean
	local props = running[instance]
	if props and props[property] == state then
		props[property] = nil
		count -= 1
		if next(props) == nil then
			running[instance] = nil
		end
		return true
	end
	return false
end

local function step(dt: number)
	dt = math.min(dt, 0.1) -- a hitch shouldn't fling things around
	-- Completed handlers may start new springs; fire them after the walk.
	local done = {}
	local function finish(instance, property, state)
		remove(instance, property, state)
		table.insert(done, { state.Handle, property })
	end
	for instance, props in running do
		for property, state in props do
			local k, c = state.Stiffness, state.Friction
			local remaining = dt
			while remaining > 0 do
				local h = math.min(STEP, remaining)
				remaining -= h
				for i, x in state.Value do
					local v = state.Velocity[i] + (-k * (x - state.Goal[i]) - c * state.Velocity[i]) * h
					state.Velocity[i] = v
					state.Value[i] = x + v * h
				end
			end
			local settled = true
			for i, x in state.Value do
				if math.abs(x - state.Goal[i]) > state.Epsilon[i] or math.abs(state.Velocity[i]) > state.Epsilon[i] * 10 then
					settled = false
					break
				end
			end
			local value = if settled then state.Target else unpack(state.Value, state.Kind)
			if not pcall(function()
				instance[property] = value
			end) or settled then
				finish(instance, property, state)
			end
		end
	end
	for _, entry in done do
		entry[1].Completed:Fire(entry[2])
	end
	-- (After the handlers: one that starts a new spring reuses this
	-- connection instead of connecting while Heartbeat is firing.)
	if count == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

--[[
	Animates `goals` ({ Property = value }) on `instance` with a spring
	(default Motion.Spring.DefaultSpatial). Numbers, UDim2, UDim, Vector2
	and Color3 animate; other values are set at once. A new goal for a
	property that's still moving keeps its velocity, so springs retarget
	smoothly. Returns a handle: handle.Completed fires once per property as
	it settles; handle:Stop() freezes them where they are.

	Motion.Animate(frame, { Size = UDim2.fromOffset(120, 40) }, Motion.Spring.FastSpatial)
]]
function Motion.Animate(instance: Instance, goals, spring)
	spring = spring or Motion.Spring.DefaultSpatial
	local stiffness = spring.Stiffness
	local friction = 2 * spring.Damping * math.sqrt(stiffness)
	local handle = { Completed = Signal.new(), _states = {} }

	for property, target in goals do
		local goal, kind = pack(target)
		local current = goal and pack(instance[property])
		if not goal or not current or #current ~= #goal then
			instance[property] = target
			continue
		end
		local props = running[instance]
		if not props then
			props = {}
			running[instance] = props
		end
		local previous = props[property]
		local velocity = {}
		local epsilon = {}
		for i = 1, #goal do
			velocity[i] = if previous and previous.Kind == kind then previous.Velocity[i] or 0 else 0
			-- Offsets settle to a hundredth of a pixel, scales to 1e-4.
			epsilon[i] = math.max(math.abs(goal[i] - current[i]) * 1e-3, 1e-4)
		end
		if previous then
			count -= 1
		end
		local state = {
			Value = current,
			Velocity = velocity,
			Goal = goal,
			Target = target,
			Kind = kind,
			Epsilon = epsilon,
			Stiffness = stiffness,
			Friction = friction,
			Handle = handle,
		}
		props[property] = state
		handle._states[property] = state
		count += 1
	end

	if count > 0 and not connection then
		connection = RunService.Heartbeat:Connect(step)
	end

	function handle:Stop()
		for property, state in self._states do
			remove(instance, property, state)
		end
		table.clear(self._states)
	end
	return handle
end

return Motion
