--[[
	Material 3 Expressive Split button: a main action and, 2 px away, a
	chevron button that opens a menu of related actions. While the menu is
	open the chevron button rounds into a circle and its arrow flips.

	local split = MD3.SplitButton.new({
		Text = "Save",
		Variant = "Filled",          -- Filled | Tonal | Outlined | Elevated
		Size = "Small",              -- XSmall | Small | Medium | Large | XLarge
		Items = { { Text = "Save as..." }, { Text = "Save a copy" } },   -- Menu items
		Parent = frame,
	})
	split.Activated:Connect(function() end)                    -- the main action
	split.MenuSelected:Connect(function(item, index) end)
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Shape = require(Root.Core.Shape)
local SidedButton = require(script.Parent.SidedButton)
local Menu = require(script.Parent.Menu)

local SplitButton = {}
SplitButton.__index = SplitButton

-- md.comp.split-button.<size>.*
local SIZES = {
	XSmall = { inner = 4, leading = 12, trailing = 10, chevron = 22, chevronPadding = 13 },
	Small = { inner = 4, leading = 16, trailing = 12, chevron = 22, chevronPadding = 13 },
	Medium = { inner = 4, leading = 24, trailing = 24, chevron = 26, chevronPadding = 15 },
	Large = { inner = 8, leading = 48, trailing = 48, chevron = 38, chevronPadding = 29 },
	XLarge = { inner = 12, leading = 64, trailing = 64, chevron = 50, chevronPadding = 43 },
}
local ROUND = UDim.new(0.5, 0)

function SplitButton.new(props)
	props = props or {}
	local self = setmetatable({}, SplitButton)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	local sizeName = props.Size or "Small"
	local spec = SIZES[sizeName] or error(`Unknown SplitButton size "{sizeName}"`)
	self._spec = spec
	self.Activated = Signal.new()
	self.MenuSelected = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3SplitButton",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		LayoutOrder = props.LayoutOrder or 0,
	}
	Create("UIListLayout") {
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 2),
		Parent = root,
	}
	self.Instance = root

	local inner = UDim.new(0, spec.inner)
	local variant = props.Variant or "Filled"
	self._leading = SidedButton.new({
		Name = "Leading",
		Theme = self._theme,
		Variant = variant,
		Size = sizeName,
		Text = props.Text,
		Icon = props.Icon,
		StartRadius = Shape.Full,
		EndRadius = inner,
		LeadingPadding = spec.leading,
		TrailingPadding = spec.trailing,
		LayoutOrder = 1,
		Parent = root,
	})
	self._trailing = SidedButton.new({
		Name = "Trailing",
		Theme = self._theme,
		Variant = variant,
		Size = sizeName,
		Icon = props.MenuIcon or "keyboard_arrow_down",
		IconSize = spec.chevron,
		StartRadius = inner,
		EndRadius = Shape.Full,
		LeadingPadding = spec.chevronPadding,
		TrailingPadding = spec.chevronPadding,
		LayoutOrder = 2,
		Parent = root,
	})

	self.Menu = Menu.new({ Items = props.Items or {}, Theme = self._theme, Variant = props.MenuVariant, Width = props.MenuWidth })
	self._maid:GiveTask(self._leading.Activated:Connect(function()
		self.Activated:Fire()
	end))
	self._maid:GiveTask(self._trailing.Activated:Connect(function()
		if self.Menu.IsOpen then
			self.Menu:Close()
		else
			self.Menu:Open(root)
			self:_setOpen(true)
		end
	end))
	self._maid:GiveTask(self.Menu.Selected:Connect(function(item, index)
		self.MenuSelected:Fire(item, index)
	end))
	self._maid:GiveTask(self.Menu.Closed:Connect(function()
		self:_setOpen(false)
	end))

	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

-- Open: the chevron button rounds off fully and its arrow points up.
function SplitButton:_setOpen(open: boolean)
	self._trailing:SetRadii(if open then ROUND else UDim.new(0, self._spec.inner), Shape.Full)
	self._trailing:SetIconRotation(if open then 180 else 0)
end

function SplitButton:SetItems(items)
	self.Menu:SetItems(items)
end

function SplitButton:SetDisabled(disabled: boolean)
	self._leading:SetDisabled(disabled)
	self._trailing:SetDisabled(disabled)
end

function SplitButton:SetTheme(theme)
	self._theme = theme
	self._leading:SetTheme(theme)
	self._trailing:SetTheme(theme)
	self.Menu:SetTheme(theme)
end

function SplitButton:Destroy()
	self.Menu:Destroy()
	self._leading:Destroy()
	self._trailing:Destroy()
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.MenuSelected:DisconnectAll()
	self.Instance:Destroy()
end

return SplitButton
