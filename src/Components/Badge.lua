--[[
	Material 3 Badge: a small error-colored dot, or a pill with a count,
	pinned to the top-right of an icon (navigation items, icon buttons...).

	local badge = MD3.Badge.new({ Parent = someIcon, Value = 3 })
	badge:SetValue(120)   -- "120"; above Max (999) it shows "999+"
	badge:SetValue(nil)   -- small dot
	badge:SetVisible(false)
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)

local Badge = {}
Badge.__index = Badge

local SMALL = 6 -- md.comp.badge.size
local LARGE = 16 -- md.comp.badge.large.size

function Badge.new(props)
	props = props or {}
	local self = setmetatable({}, Badge)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._max = props.Max or 999

	local badge = Create("Frame") {
		Name = props.Name or "MD3Badge",
		BorderSizePixel = 0,
		ZIndex = props.ZIndex or ((if props.Parent and props.Parent:IsA("GuiObject") then props.Parent.ZIndex else 1) + 2),
		Visible = props.Visible ~= false,
	}
	Shape.Corner(Shape.Full, badge)
	-- Large badges grow with their text but never get narrower than tall.
	self._sizeLimit = Create("UISizeConstraint") { MinSize = Vector2.new(LARGE, LARGE), Parent = badge }
	self._padding = Create("UIPadding") {
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
		Parent = badge,
	}

	local label = Create("TextLabel") {
		Name = "Label",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = badge.ZIndex,
		Parent = badge,
	}
	Typography.Apply(label, "LabelSmall")
	self._label = label

	self.Instance = badge
	self:SetValue(props.Value)
	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))

	if props.Parent then
		badge.Parent = props.Parent
	end
	return self
end

function Badge:_applyTheme()
	local c = self._theme.Colors
	self.Instance.BackgroundColor3 = c.Error
	self._label.TextColor3 = c.OnError
end

-- nil / true: the small dot. A number or text: the large badge with it.
function Badge:SetValue(value)
	self.Value = value
	local badge, label = self.Instance, self._label
	local small = value == nil or value == true
	if small then
		badge.AutomaticSize = Enum.AutomaticSize.None
		badge.Size = UDim2.fromOffset(SMALL, SMALL)
		self._sizeLimit.MinSize = Vector2.new(SMALL, SMALL)
		self._padding.PaddingLeft = UDim.new(0, 0)
		self._padding.PaddingRight = UDim.new(0, 0)
		label.Visible = false
		-- Over the icon's top-right corner.
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, 0, 0, 0)
	else
		local text = tostring(value)
		if type(value) == "number" and value > self._max then
			text = `{self._max}+`
		end
		label.Text = text
		label.Visible = true
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.Size = UDim2.fromOffset(0, LARGE)
		self._sizeLimit.MinSize = Vector2.new(LARGE, LARGE)
		self._padding.PaddingLeft = UDim.new(0, 4)
		self._padding.PaddingRight = UDim.new(0, 4)
		-- Starts at the icon's horizontal middle, a little above its top.
		badge.AnchorPoint = Vector2.new(0, 0)
		badge.Position = UDim2.new(0.5, 0, 0, -4)
	end
end

function Badge:SetVisible(visible: boolean)
	self.Instance.Visible = visible
end

function Badge:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Badge:Destroy()
	self._maid:Destroy()
	self.Instance:Destroy()
end

return Badge
