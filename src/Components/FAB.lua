--[[
	Material 3 Floating Action Button.
	Sizes: "Small" (40), "Standard" (56), "Medium" (80), "Large" (96).
	Set Extended = true + Text for the extended FAB with a label; its M3
	Expressive sizes are "Small" (56), "Medium" (80) and "Large" (96) —
	without a Size it keeps the classic 56 px extended FAB.

	MD3.FAB.new({ Icon = "edit", Size = "Medium", Parent = screen })
	MD3.FAB.new({ Icon = "edit", Text = "Compose", Extended = true, Size = "Large", Parent = screen })

	Icon: a Material icon name or an image (rbxassetid, URL, file).
	Color: "PrimaryContainer" (default), "SecondaryContainer", "TertiaryContainer",
	"Primary", "Secondary", "Tertiary" or "Surface".
]]
local TweenService = game:GetService("TweenService")

local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Motion = require(Root.Core.Motion)
local Shape = require(Root.Core.Shape)
local StateLayer = require(Root.Core.StateLayer)
local Ripple = require(Root.Core.Ripple)
local Elevation = require(Root.Core.Elevation)
local Common = require(script.Parent.Common)

local FAB = {}
FAB.__index = FAB

-- md.comp.fab[-medium|-large].*
local SIZES = {
	Small = { size = 40, radius = 12, icon = 24 },
	Standard = { size = 56, radius = 16, icon = 24 },
	Medium = { size = 80, radius = 20, icon = 28 },
	Large = { size = 96, radius = 28, icon = 36 },
}
-- md.comp.extended-fab[-small|-medium|-large].*
local EXTENDED = {
	Standard = { height = 56, radius = 16, icon = 24, left = 16, right = 20, gap = 12, type = "LabelLarge" },
	Small = { height = 56, radius = 16, icon = 24, left = 16, right = 16, gap = 8, type = "TitleMedium" },
	Medium = { height = 80, radius = 20, icon = 28, left = 26, right = 26, gap = 12, type = "TitleLarge" },
	Large = { height = 96, radius = 28, icon = 36, left = 28, right = 28, gap = 16, type = "HeadlineSmall" },
}
FAB.Sizes = SIZES
FAB.ExtendedSizes = EXTENDED

function FAB.new(props)
	props = props or {}
	local self = setmetatable({}, FAB)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._size = props.Size or "Standard"
	self._color = props.Color or "PrimaryContainer"
	self._extended = props.Extended or false
	self.Activated = Signal.new()

	local spec
	if self._extended then
		spec = EXTENDED[self._size] or error(`Unknown extended FAB size "{self._size}"`)
	else
		local fab = SIZES[self._size] or error(`Unknown FAB size "{self._size}"`)
		spec = { height = fab.size, radius = fab.radius, icon = fab.icon }
	end
	self._radius = UDim.new(0, spec.radius)

	local button = Create("TextButton") {
		Name = props.Name or "MD3FAB",
		AutoButtonColor = false,
		Text = "",
		AutomaticSize = if self._extended then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		Size = if self._extended then UDim2.new(0, 0, 0, spec.height) else UDim2.fromOffset(spec.height, spec.height),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		LayoutOrder = props.LayoutOrder or 0,
	}
	Shape.Corner(self._radius, button)

	-- Padding + layout live on an inner frame: the state layer and ripples
	-- are parented to the button itself and must not be laid out.
	local content = Create("Frame") {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = if self._extended then UDim2.new(0, 0, 1, 0) else UDim2.fromScale(1, 1),
		AutomaticSize = if self._extended then Enum.AutomaticSize.X else Enum.AutomaticSize.None,
		ZIndex = button.ZIndex + 3,
		Parent = button,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder, -- the default sorts by Name
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, spec.gap or 12),
		Parent = content,
	}
	if self._extended then
		Create("UIPadding") {
			PaddingLeft = UDim.new(0, spec.left),
			PaddingRight = UDim.new(0, spec.right),
			Parent = content,
		}
	end

	self._icon = Common.Icon(props.Icon or "", spec.icon, content, { LayoutOrder = 1, ZIndex = content.ZIndex })

	local label = nil
	if self._extended then
		label = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			Text = props.Text or "",
			LayoutOrder = 2,
			ZIndex = content.ZIndex,
			Parent = content,
		}
		Typography.Apply(label, spec.type)
	end
	self._label = label

	self.Instance = button
	self._stateLayer = StateLayer.new(button, Color3.new(1, 1, 1), self._radius)

	self:_applyTheme()
	self:_bindInput()

	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if props.Parent then
		button.Parent = props.Parent
		Elevation.Apply(button, 3, self._theme.Colors.Shadow, self._radius)
	end

	return self
end

function FAB:_colors()
	local c = self._theme.Colors
	local container = c[self._color] or c.PrimaryContainer
	local onContainer = c["On" .. self._color] or c.OnPrimaryContainer
	return container, onContainer
end

function FAB:_applyTheme()
	local container, onContainer = self:_colors()
	TweenService:Create(self.Instance, Motion.Standard(Motion.Duration.Short2), {
		BackgroundColor3 = container,
	}):Play()
	Common.SetIconColor(self._icon, onContainer)
	if self._label then
		self._label.TextColor3 = onContainer
	end
	self._stateLayer:SetColor(onContainer)
	if self.Instance.Parent then
		Elevation.Apply(self.Instance, 3, self._theme.Colors.Shadow, self._radius)
	end
end

function FAB:_bindInput()
	local button = self.Instance
	self._maid:GiveTask(button.MouseEnter:Connect(function()
		self._stateLayer:SetState("Hover", true)
		Elevation.Apply(button, 4, self._theme.Colors.Shadow, self._radius)
	end))
	self._maid:GiveTask(button.MouseLeave:Connect(function()
		self._stateLayer:SetState("Hover", false)
		self._stateLayer:SetState("Pressed", false)
		Elevation.Apply(button, 3, self._theme.Colors.Shadow, self._radius)
	end))
	self._maid:GiveTask(button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self._stateLayer:SetState("Pressed", true)
			local _, onContainer = self:_colors()
			Ripple.Emit(button, input, onContainer)
		end
	end))
	self._maid:GiveTask(button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self._stateLayer:SetState("Pressed", false)
		end
	end))
	self._maid:GiveTask(button.Activated:Connect(function(...)
		self.Activated:Fire(...)
	end))
end

function FAB:SetText(text: string)
	if self._label then
		self._label.Text = text
	end
end

function FAB:SetIcon(icon: string)
	Common.SetIcon(self._icon, icon)
end

function FAB:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function FAB:Destroy()
	Elevation.Remove(self.Instance)
	self._stateLayer:Destroy()
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Instance:Destroy()
end

return FAB
