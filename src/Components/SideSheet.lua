--[[
	Material 3 Side sheet: secondary content along the right edge. Modal
	sheets slide in over a scrim (rounded on the left, closed by the close
	button or a tap outside); standard sheets are a plain panel beside the
	content.

	local sheet = MD3.SideSheet.new({
		Title = "Filters",
		Modal = true,
		Width = 320,                 -- 256-400
		Back = false,                -- a back arrow before the title
		Actions = { { Text = "Apply", Callback = function() end }, { Text = "Cancel" } },
		Parent = screenGui,
	})
	someFrame.Parent = sheet.Content  -- scrolling content area
	sheet:Show()
]]
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Motion = require(Root.Core.Motion)
local Elevation = require(Root.Core.Elevation)
local StateLayer = require(Root.Core.StateLayer)
local Common = require(script.Parent.Common)
local Button = require(script.Parent.Button)

local SideSheet = {}
SideSheet.__index = SideSheet

local CORNER = 16 -- md.comp.sheet.side.docked.modal.container-shape (16 0 0 16)
local HEADER = 72
local SCRIM_OPACITY = 0.32

function SideSheet.new(props)
	props = props or {}
	local self = setmetatable({}, SideSheet)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._modal = props.Modal ~= false
	self._width = math.clamp(props.Width or 320, 256, 400)
	self._buttons = {}
	self.IsOpen = not self._modal
	self.Dismissed = Signal.new()
	self.BackRequested = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3SideSheet",
		BackgroundTransparency = 1,
		AnchorPoint = if self._modal then Vector2.new(0, 0) else Vector2.new(1, 0),
		Position = if self._modal then UDim2.fromScale(0, 0) else UDim2.fromScale(1, 0),
		Size = if self._modal then UDim2.fromScale(1, 1) else UDim2.new(0, self._width, 1, 0),
		Visible = not self._modal,
		ZIndex = props.ZIndex or (if self._modal then 850 else 20),
	}
	self.Instance = root
	self._maid:GiveTask(root)
	if self._modal then
		self._scrim = Common.Scrim(root, root.ZIndex, function()
			self:Hide()
		end, self._maid)
	end

	-- Modal: it runs CORNER px past the right edge so only the left corners
	-- show rounded; sliding AnchorPoint.X from 0 to 1 moves it by its width.
	local inset = if self._modal then CORNER else 0
	local sheet = Create("TextButton") { -- catches taps so they don't reach the scrim
		Name = "Sheet",
		AutoButtonColor = false,
		Text = "",
		BorderSizePixel = 0,
		AnchorPoint = if self._modal then Vector2.new(0, 0) else Vector2.new(0, 0),
		Position = if self._modal then UDim2.new(1, inset, 0, 0) else UDim2.fromScale(0, 0),
		Size = UDim2.new(0, self._width + inset, 1, 0),
		ZIndex = root.ZIndex + 1,
		Parent = root,
	}
	if self._modal then
		Shape.Corner(UDim.new(0, CORNER), sheet)
	else
		self._divider = Create("Frame") {
			Name = "Divider",
			BorderSizePixel = 0,
			Size = UDim2.new(0, 1, 1, 0),
			ZIndex = sheet.ZIndex + 1,
			Parent = sheet,
		}
	end
	self._sheet = sheet

	-- Everything inside stays clear of the hidden right-hand strip.
	local body = Create("Frame") {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -inset, 1, 0),
		ZIndex = sheet.ZIndex,
		Parent = sheet,
	}

	-- Header: [back] title ... close
	local header = Create("Frame") {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, HEADER),
		ZIndex = body.ZIndex,
		Parent = body,
	}
	Create("UIPadding") { PaddingLeft = UDim.new(0, if props.Back then 12 else 24), PaddingRight = UDim.new(0, 12), Parent = header }
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 4),
		Parent = header,
	}
	local function iconButton(name, icon, order, onActivated)
		local btn = Create("TextButton") {
			Name = name,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(48, 48),
			LayoutOrder = order,
			ZIndex = header.ZIndex,
			Parent = header,
		}
		Shape.Corner(Shape.Full, btn)
		local glyph = Common.Icon(icon, 24, btn, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = btn.ZIndex + 3,
		})
		local layer = StateLayer.new(btn, Color3.new(1, 1, 1), Shape.Full)
		self._maid:GiveTask(layer)
		Common.BindPress(self._maid, btn, layer)
		self._maid:GiveTask(btn.Activated:Connect(onActivated))
		return { Button = btn, Icon = glyph, Layer = layer }
	end
	self._headerButtons = {}
	if props.Back then
		table.insert(self._headerButtons, iconButton("Back", "arrow_back", 1, function()
			self.BackRequested:Fire()
		end))
	end
	local reserved = (if props.Back then 52 else 0) + (if props.Close ~= false then 52 else 0)
	self._title = Create("TextLabel") {
		Name = "Title",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -reserved, 1, 0),
		Text = props.Title or "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 2,
		ZIndex = header.ZIndex,
		Parent = header,
	}
	Typography.Apply(self._title, "TitleLarge")
	if props.Close ~= false then
		table.insert(self._headerButtons, iconButton("Close", "close", 3, function()
			self:Hide()
		end))
	end

	-- Actions row at the bottom (first action filled, the rest outlined).
	local actionsHeight = 0
	if props.Actions and #props.Actions > 0 then
		actionsHeight = 72
		local actions = Create("Frame") {
			Name = "Actions",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, actionsHeight),
			ZIndex = body.ZIndex,
			Parent = body,
		}
		self._actionsDivider = Create("Frame") {
			Name = "Divider",
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = body.ZIndex,
			Parent = actions,
		}
		local row = Create("Frame") {
			Name = "Row",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = actions,
		}
		Create("UIPadding") { PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), Parent = row }
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			Parent = row,
		}
		for i, action in props.Actions do
			local btn = Button.new({
				Text = action.Text,
				Variant = action.Variant or (if i == 1 then "Filled" else "Outlined"),
				Theme = self._theme,
				LayoutOrder = i,
				Parent = row,
			})
			btn.Activated:Connect(function()
				if action.Callback then
					task.spawn(action.Callback)
				end
				if action.Dismiss ~= false and self._modal then
					self:Hide()
				end
			end)
			table.insert(self._buttons, btn)
		end
	end

	local content = Create("ScrollingFrame") {
		Name = "Content",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 1, -(HEADER + actionsHeight)),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		CanvasPosition = Vector2.new(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 3,
		ZIndex = body.ZIndex,
		Parent = body,
	}
	Create("UIPadding") { PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), Parent = content }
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

function SideSheet:_applyTheme()
	local c = self._theme.Colors
	self._sheet.BackgroundColor3 = if self._modal then c.SurfaceContainerLow else c.Surface
	self._title.TextColor3 = c.OnSurfaceVariant
	self.Content.ScrollBarImageColor3 = c.OnSurfaceVariant
	for _, entry in self._headerButtons do
		Common.SetIconColor(entry.Icon, c.OnSurfaceVariant)
		entry.Layer:SetColor(c.OnSurfaceVariant)
	end
	if self._divider then
		self._divider.BackgroundColor3 = c.OutlineVariant
	end
	if self._actionsDivider then
		self._actionsDivider.BackgroundColor3 = c.OutlineVariant
	end
	if self._scrim then
		self._scrim.BackgroundColor3 = c.Scrim
	end
end

function SideSheet:Show()
	if self.IsOpen and self.Instance.Visible then
		return
	end
	self.IsOpen = true
	self.Instance.Visible = true
	if not self._modal then
		return
	end
	local sheet = self._sheet
	sheet.AnchorPoint = Vector2.new(0, 0)
	TweenService:Create(sheet, Motion.Emphasized(Motion.Duration.Medium3), { AnchorPoint = Vector2.new(1, 0) }):Play()
	TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Medium1), { BackgroundTransparency = 1 - SCRIM_OPACITY }):Play()
	Elevation.Apply(sheet, 1, self._theme.Colors.Shadow, UDim.new(0, CORNER))
end

function SideSheet:Hide()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	if not self._modal then
		self.Instance.Visible = false
		self.Dismissed:Fire()
		return
	end
	local sheet = self._sheet
	Elevation.Remove(sheet)
	local tween = TweenService:Create(sheet, Motion.Standard(Motion.Duration.Medium1), { AnchorPoint = Vector2.new(0, 0) })
	tween.Completed:Once(function()
		if not self.IsOpen then
			self.Instance.Visible = false
		end
	end)
	tween:Play()
	TweenService:Create(self._scrim, Motion.Standard(Motion.Duration.Short4), { BackgroundTransparency = 1 }):Play()
	self.Dismissed:Fire()
end

function SideSheet:SetTitle(text: string)
	self._title.Text = text
end

function SideSheet:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
	for _, btn in self._buttons do
		btn:SetTheme(theme)
	end
end

function SideSheet:Destroy()
	Elevation.Remove(self._sheet)
	for _, btn in self._buttons do
		btn:Destroy()
	end
	self._maid:Destroy()
	self.Dismissed:DisconnectAll()
	self.BackRequested:DisconnectAll()
end

return SideSheet
