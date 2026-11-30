--[[
	Material 3 Tooltips. Plain: a short label (inverse surface). Rich: a
	title, supporting text and optional actions (surface container).
	Shown when the pointer rests on `Target` (or on a long press), drawn on
	the target's ScreenGui so nothing clips them.

	MD3.Tooltip.new({ Target = saveButton.Instance, Text = "Save" })
	MD3.Tooltip.new({
		Target = infoIcon,
		Title = "Auto farm",
		Text = "Attacks the nearest enemy until you turn it off.",
		Actions = { { Text = "Learn more", Callback = function() end } },
	})
]]
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local Elevation = require(Root.Core.Elevation)
local Common = require(script.Parent.Common)
local Button = require(script.Parent.Button)

local Tooltip = {}
Tooltip.__index = Tooltip

local GAP = 4 -- between the target and the tooltip
local PLAIN_MAX_WIDTH = 200
local RICH_WIDTH = 312
local LONG_PRESS = 0.5

function Tooltip.new(props)
	props = props or {}
	local self = setmetatable({}, Tooltip)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._target = props.Target
	self._layer = props.Parent
	self._delay = props.Delay or 0.5
	self._rich = props.Rich or props.Title ~= nil or props.Actions ~= nil
	self._buttons = {}
	self._token = 0
	self.Visible = false

	local ok, root = pcall(Instance.new, "CanvasGroup") -- fades as one
	if not ok then
		root = Instance.new("Frame")
	end
	root.Name = props.Name or "MD3Tooltip"
	root.BorderSizePixel = 0
	root.AutomaticSize = Enum.AutomaticSize.XY
	root.Size = UDim2.fromOffset(0, 0)
	root.Visible = false
	root.ZIndex = props.ZIndex or 900
	Shape.Corner(if self._rich then Shape.Medium else Shape.ExtraSmall, root)
	if self._rich then
		Create("UIPadding") {
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, if props.Actions then 8 else 12),
			PaddingLeft = UDim.new(0, 16),
			PaddingRight = UDim.new(0, 16),
			Parent = root,
		}
	else
		Create("UIPadding") {
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 4),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
			Parent = root,
		}
		Create("UISizeConstraint") { MinSize = Vector2.new(0, 24), Parent = root }
	end
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 4),
		Parent = root,
	}

	local width = if self._rich then RICH_WIDTH - 32 else nil
	if self._rich and props.Title then
		local title = Create("TextLabel") {
			Name = "Title",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = props.Title,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
			Parent = root,
		}
		Typography.Apply(title, "TitleSmall")
		self._title = title
	end

	local text = Create("TextLabel") {
		Name = "Text",
		BackgroundTransparency = 1,
		Size = if width then UDim2.fromOffset(width, 0) else UDim2.fromOffset(0, 0),
		AutomaticSize = if width then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		Text = props.Text or "",
		TextWrapped = true,
		TextXAlignment = if self._rich then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		LayoutOrder = 2,
		Parent = root,
	}
	if not width then
		Create("UISizeConstraint") { MaxSize = Vector2.new(PLAIN_MAX_WIDTH, math.huge), Parent = text }
	end
	Typography.Apply(text, if self._rich then "BodyMedium" else "BodySmall")
	self._text = text

	if self._rich and props.Actions then
		local row = Create("Frame") {
			Name = "Actions",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, 40),
			LayoutOrder = 3,
			Parent = root,
		}
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 8),
			Parent = row,
		}
		Create("UIPadding") { PaddingLeft = UDim.new(0, -12), Parent = row } -- text buttons sit flush with the text
		for i, action in props.Actions do
			local btn = Button.new({ Text = action.Text, Variant = "Text", Theme = self._theme, LayoutOrder = i, Parent = row })
			btn.Activated:Connect(function()
				if action.Callback then
					task.spawn(action.Callback)
				end
				self:Hide()
			end)
			table.insert(self._buttons, btn)
		end
	end

	self.Instance = root
	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))
	self._maid:GiveTask(root)

	-- Over the tooltip itself (rich tooltips stay open while it is).
	self._maid:GiveTask(root.MouseEnter:Connect(function()
		self._overTip = true
	end))
	self._maid:GiveTask(root.MouseLeave:Connect(function()
		self._overTip = false
		if self._rich then
			self:_hideSoon(0.15)
		end
	end))

	if self._target then
		self:_bind(self._target)
	end
	return self
end

function Tooltip:_applyTheme()
	local c = self._theme.Colors
	local root = self.Instance
	if self._rich then
		root.BackgroundColor3 = c.SurfaceContainer
		self._text.TextColor3 = c.OnSurfaceVariant
		if self._title then
			self._title.TextColor3 = c.OnSurfaceVariant
		end
	else
		root.BackgroundColor3 = c.InverseSurface
		self._text.TextColor3 = c.InverseOnSurface
	end
end

function Tooltip:_bind(target: GuiObject)
	local maid = self._maid
	local hoverable = not (UserInputService.TouchEnabled and not UserInputService.MouseEnabled)
	maid:GiveTask(target.MouseEnter:Connect(function()
		if hoverable then
			self:_showSoon(self._delay)
		end
	end))
	maid:GiveTask(target.MouseLeave:Connect(function()
		self:_hideSoon(if self._rich then 0.15 else 0)
	end))
	maid:GiveTask(target.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			self:_showSoon(LONG_PRESS) -- long press
		elseif Common.IsPress(input) and not self._rich then
			self:Hide() -- clicking the target dismisses a plain tooltip
		end
	end))
	maid:GiveTask(target.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if self.Visible then
				if not self._rich then
					self:_hideSoon(1.5)
				end
			else
				self._token += 1 -- released before the long press: not a tooltip
			end
		end
	end))
	-- A tap or click anywhere else closes it.
	maid:GiveTask(UserInputService.InputBegan:Connect(function(input)
		if self.Visible and Common.IsPress(input) and not Common.Contains(self.Instance, input.Position)
			and not Common.Contains(target, input.Position) then
			self:Hide()
		end
	end))
	maid:GiveTask(target.Destroying:Connect(function()
		self:Destroy()
	end))
end

function Tooltip:_showSoon(delay: number)
	self._token += 1
	local token = self._token
	task.delay(delay, function()
		if self._token == token then
			self:Show()
		end
	end)
end

function Tooltip:_hideSoon(delay: number)
	self._token += 1
	local token = self._token
	if delay <= 0 then
		self:Hide()
		return
	end
	task.delay(delay, function()
		if self._token == token and not self._overTip then
			self:Hide()
		end
	end)
end

-- Shows the tooltip next to its target (or at `position`, in the layer's
-- pixels, when given).
function Tooltip:Show(position: Vector2?)
	local target = self._target
	local layer = self._layer or Common.LayerOf(target)
	if not layer then
		return
	end
	local root = self.Instance
	root.Parent = layer
	local layerSize = layer.AbsoluteSize

	if position then
		root.AnchorPoint = Vector2.new(0, 0)
		root.Position = UDim2.fromOffset(position.X, position.Y)
	elseif target then
		local pos = Common.PositionIn(target, layer)
		local size = target.AbsoluteSize
		if self._rich then
			-- Below the target, left-aligned; above it near the bottom.
			local below = pos.Y + size.Y + GAP + 160 < layerSize.Y
			local x = math.clamp(pos.X, 8, math.max(8, layerSize.X - RICH_WIDTH - 8))
			root.AnchorPoint = Vector2.new(0, if below then 0 else 1)
			root.Position = UDim2.fromOffset(x, if below then pos.Y + size.Y + GAP else pos.Y - GAP)
		else
			-- Centered above the target; below it at the top of the screen.
			local above = pos.Y - GAP - 24 > 0
			local low = 8 + PLAIN_MAX_WIDTH / 4
			local x = math.clamp(pos.X + size.X / 2, low, math.max(low, layerSize.X - 8 - PLAIN_MAX_WIDTH / 4))
			root.AnchorPoint = Vector2.new(0.5, if above then 1 else 0)
			root.Position = UDim2.fromOffset(x, if above then pos.Y - GAP else pos.Y + size.Y + GAP)
		end
	end

	if not self.Visible then
		self.Visible = true
		root.Visible = true
		if root:IsA("CanvasGroup") then
			root.GroupTransparency = 1
			TweenService:Create(root, Motion.Standard(Motion.Duration.Short3), { GroupTransparency = 0 }):Play()
		end
		if self._rich then
			Elevation.Apply(root, 2, self._theme.Colors.Shadow, Shape.Medium)
		end
	end
end

function Tooltip:Hide()
	self._token += 1
	if not self.Visible then
		return
	end
	self.Visible = false
	self._overTip = false
	local root = self.Instance
	Elevation.Remove(root)
	if root:IsA("CanvasGroup") then
		local tween = TweenService:Create(root, Motion.Standard(Motion.Duration.Short2), { GroupTransparency = 1 })
		tween.Completed:Once(function()
			if not self.Visible then
				root.Visible = false
			end
		end)
		tween:Play()
	else
		root.Visible = false
	end
end

function Tooltip:SetText(text: string)
	self._text.Text = text
end

function Tooltip:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
	for _, btn in self._buttons do
		btn:SetTheme(theme)
	end
end

function Tooltip:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._token += 1
	Elevation.Remove(self.Instance)
	for _, btn in self._buttons do
		btn:Destroy()
	end
	self._maid:Destroy()
end

return Tooltip
