--[[
	Material 3 Bottom sheet: secondary content that slides up from the
	bottom edge. Modal sheets dim the screen and close on a tap outside or
	when dragged down by the handle.

	local sheet = MD3.BottomSheet.new({ Parent = screenGui })
	someList.Parent = sheet.Content          -- your content (a vertical list)
	sheet:Show()
	sheet.Dismissed:Connect(function() end)
]]
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local Elevation = require(Root.Core.Elevation)
local Common = require(script.Parent.Common)

local BottomSheet = {}
BottomSheet.__index = BottomSheet

local CORNER = 28 -- md.comp.sheet.bottom.docked.container-shape (top corners)
local MAX_WIDTH = 640
local SCRIM_OPACITY = 0.32 -- md.comp.scrim.container-opacity
local DISMISS_FRACTION = 0.3 -- dragged this far down (of its height): close

function BottomSheet.new(props)
	props = props or {}
	local self = setmetatable({}, BottomSheet)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._modal = props.Modal ~= false
	self.IsOpen = false
	self.Dismissed = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3BottomSheet",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = props.ZIndex or 850,
	}
	self.Instance = root
	self._maid:GiveTask(root)
	if self._modal then
		self._scrim = Common.Scrim(root, root.ZIndex, function()
			self:Hide()
		end, self._maid)
	end

	-- Hidden, the sheet's top edge rests on the screen's bottom edge
	-- (AnchorPoint.Y = 0); shown, its bottom does (AnchorPoint.Y = 1), so
	-- sliding the anchor point moves it by exactly its own height. It runs
	-- CORNER px below the screen so only the top corners show rounded.
	local sheet = Create("TextButton") { -- a button so taps on it don't reach the scrim
		Name = "Sheet",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, CORNER),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	Shape.Corner(UDim.new(0, CORNER), sheet)
	Create("UISizeConstraint") { MaxSize = Vector2.new(props.MaxWidth or MAX_WIDTH, math.huge), Parent = sheet }
	Create("UIPadding") { PaddingBottom = UDim.new(0, CORNER), Parent = sheet }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = sheet,
	}
	self._sheet = sheet

	-- Drag handle: a 32 x 4 pill in a 48 px tall grab area.
	if props.DragHandle ~= false then
		local grab = Create("Frame") {
			Name = "DragHandle",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 36),
			LayoutOrder = 1,
			ZIndex = sheet.ZIndex,
			Parent = sheet,
		}
		self._handle = Create("Frame") {
			Name = "Handle",
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 16),
			Size = UDim2.fromOffset(32, 4),
			ZIndex = sheet.ZIndex,
			Parent = grab,
		}
		Shape.Corner(Shape.Full, self._handle)
		self:_bindDrag(grab)
	end

	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		ZIndex = sheet.ZIndex,
		Parent = sheet,
	}
	Create("UIPadding") {
		PaddingLeft = UDim.new(0, 16),
		PaddingRight = UDim.new(0, 16),
		PaddingBottom = UDim.new(0, 16),
		Parent = content,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		Padding = UDim.new(0, 8),
		Parent = content,
	}
	self.Content = content

	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function BottomSheet:_applyTheme()
	local c = self._theme.Colors
	self._sheet.BackgroundColor3 = c.SurfaceContainerLow
	if self._handle then
		self._handle.BackgroundColor3 = c.OnSurfaceVariant
		self._handle.BackgroundTransparency = 0.6 -- md.comp.sheet.bottom.docked.drag-handle.opacity 0.4
	end
	if self._scrim then
		self._scrim.BackgroundColor3 = c.Scrim
	end
end

function BottomSheet:_bindDrag(grab: GuiObject)
	local dragging, startY, startTime = false, 0, 0
	self._maid:GiveTask(grab.InputBegan:Connect(function(input)
		if self.IsOpen and Common.IsPress(input) then
			dragging, startY, startTime = true, input.Position.Y, os.clock()
		end
	end))
	self._maid:GiveTask(UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			-- Follow the finger downward (screen pixels -> the sheet's units).
			local dy = math.max(input.Position.Y - startY, 0) / Common.EffectiveScale(self._sheet)
			self._sheet.Position = UDim2.new(0.5, 0, 1, CORNER + dy)
		end
	end))
	self._maid:GiveTask(UserInputService.InputEnded:Connect(function(input)
		if not dragging or not Common.IsPress(input) then
			return
		end
		dragging = false
		local moved = math.max(input.Position.Y - startY, 0)
		local height = self._sheet.AbsoluteSize.Y
		local fast = moved > 24 and moved / math.max(os.clock() - startTime, 1 / 60) > 800
		if moved > height * DISMISS_FRACTION or fast then
			self:Hide()
		else
			Motion.Animate(self._sheet, { Position = UDim2.new(0.5, 0, 1, CORNER) }, Motion.Spring.DefaultSpatial)
		end
	end))
end

function BottomSheet:Show()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	local root, sheet = self.Instance, self._sheet
	root.Visible = true
	sheet.Position = UDim2.new(0.5, 0, 1, CORNER)
	sheet.AnchorPoint = Vector2.new(0.5, 0)
	TweenService:Create(sheet, Motion.Emphasized(Motion.Duration.Medium4), { AnchorPoint = Vector2.new(0.5, 1) }):Play()
	if self._scrim then
		TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Medium1), { BackgroundTransparency = 1 - SCRIM_OPACITY }):Play()
	end
	if self._modal then
		Elevation.Apply(sheet, 1, self._theme.Colors.Shadow, UDim.new(0, CORNER))
	end
end

function BottomSheet:Hide()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	local sheet = self._sheet
	Elevation.Remove(sheet)
	local tween = TweenService:Create(sheet, Motion.Standard(Motion.Duration.Medium1), { AnchorPoint = Vector2.new(0.5, 0) })
	tween.Completed:Once(function()
		if not self.IsOpen then
			self.Instance.Visible = false
			sheet.Position = UDim2.new(0.5, 0, 1, CORNER)
		end
	end)
	tween:Play()
	if self._scrim then
		TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Short4), { BackgroundTransparency = 1 }):Play()
	end
	self.Dismissed:Fire()
end

function BottomSheet:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function BottomSheet:Destroy()
	Elevation.Remove(self._sheet)
	self._maid:Destroy()
	self.Dismissed:DisconnectAll()
end

return BottomSheet
