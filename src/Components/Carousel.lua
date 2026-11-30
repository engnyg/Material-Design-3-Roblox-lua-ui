--[[
	Material 3 Carousel: a horizontally scrolling row of image items.
	"MultiBrowse" (default) shows large items, then a medium and a small one
	peeking at the end; items grow as they scroll in and shrink as they
	leave. "Hero" shows one large item and a small one. "Uncontained" keeps
	every item the same width.

	local carousel = MD3.Carousel.new({
		Items = {
			{ Image = "rbxassetid://...", Label = "Beach", Callback = function() end },
			{ Image = "rbxassetid://...", Label = "Forest" },
		},
		Layout = "MultiBrowse",    -- | "Hero" | "Uncontained"
		Height = 200,
		Parent = frame,
	})
	carousel.Activated:Connect(function(index, item) end)

	How it works: every item has a "virtual" spot as if all were large; a
	few keylines (large ... large, medium, small, off-screen) map those spots
	onto real positions and widths, interpolating in between, so items
	morph smoothly as the row scrolls.
]]
local Root = script.Parent.Parent
local Create = require(Root.Util.Create)
local Maid = require(Root.Util.Maid)
local Signal = require(Root.Util.Signal)
local Theme = require(Root.Core.Theme)
local Typography = require(Root.Core.Typography)
local Shape = require(Root.Core.Shape)
local Assets = require(Root.Executor.Assets)
local Common = require(script.Parent.Common)

local Carousel = {}
Carousel.__index = Carousel

local GAP = 8
local SMALL = 56 -- small items: 40-56 px
local CORNER = Shape.ExtraLarge -- md.comp.carousel-item.container-shape

function Carousel.new(props)
	props = props or {}
	local self = setmetatable({}, Carousel)
	self._maid = Maid.new()
	self._theme = props.Theme or Theme.Default()
	self._layout = props.Layout or "MultiBrowse"
	self._height = props.Height or 200
	self._largeWidth = props.ItemWidth
	self._small = math.clamp(props.SmallWidth or SMALL, 40, 56)
	self._entries = {}
	self.Activated = Signal.new()

	local root = Create("Frame") {
		Name = props.Name or "MD3Carousel",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = props.Size or UDim2.new(1, 0, 0, self._height),
		LayoutOrder = props.LayoutOrder or 0,
	}
	self.Instance = root

	local scroller = Create("ScrollingFrame") {
		Name = "Scroller",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		CanvasPosition = Vector2.new(0, 0),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Parent = root,
	}
	self._scroller = scroller
	if self._layout == "Uncontained" then
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.X
		Create("UIListLayout") {
			SortOrder = Enum.SortOrder.LayoutOrder,
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, GAP),
			Parent = scroller,
		}
	end

	for index, item in props.Items or {} do
		self:_buildItem(index, item)
	end

	self:_applyTheme()
	self._maid:GiveTask(self._theme.Changed:Connect(function()
		self:_applyTheme()
	end))
	if self._layout ~= "Uncontained" then
		self._maid:GiveTask(scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			self:_place()
		end))
		self._maid:GiveTask(scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:_arrange()
		end))
		self:_arrange()
	end
	if props.Parent then
		root.Parent = props.Parent
	end
	return self
end

function Carousel:_buildItem(index: number, item)
	local uncontained = self._layout == "Uncontained"
	local image = Create("ImageButton") {
		Name = item.Label or ("Item" .. index),
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Image = Assets.Resolve(item.Image),
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromOffset(if uncontained then (self._largeWidth or 180) else 0, self._height),
		LayoutOrder = index,
		Parent = self._scroller,
	}
	Shape.Corner(CORNER, image)
	local entry = { Image = image, Item = item }
	if item.Label then
		entry.Label = Create("TextLabel") {
			Name = "Label",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 16, 1, -12),
			Size = UDim2.new(1, -32, 0, 24),
			Text = item.Label,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = image.ZIndex + 1,
			Parent = image,
		}
		Typography.Apply(entry.Label, "TitleMedium")
	end
	self._maid:GiveTask(image.Activated:Connect(function()
		self.Activated:Fire(index, item)
		if item.Callback then
			task.spawn(item.Callback, item)
		end
	end))
	table.insert(self._entries, entry)
end

function Carousel:_applyTheme()
	local c = self._theme.Colors
	for _, entry in self._entries do
		entry.Image.BackgroundColor3 = c.SurfaceContainerHighest
		if entry.Label then
			entry.Label.TextColor3 = Color3.new(1, 1, 1) -- over the image
		end
	end
end

-- Works out the keylines for the current width.
function Carousel:_arrange()
	local scroller = self._scroller
	local scale = Common.EffectiveScale(scroller)
	local viewport = scroller.AbsoluteSize.X / scale -- in the scroller's own units
	if viewport <= 0 then
		return
	end
	local small = self._small
	local large, count, medium
	if self._layout == "Hero" then
		count, medium = 1, 0
		large = viewport - small - GAP
	else
		large = self._largeWidth or math.max(math.floor(viewport * 0.55), small * 2)
		count = math.max(1, math.floor((viewport - small - 2 * GAP) / (large + GAP)))
		-- [large gap] x count, medium, gap, small = viewport
		medium = viewport - count * (large + GAP) - GAP - small
		if medium < small then
			-- No room for a medium item: stretch the large ones instead.
			medium = 0
			large = (viewport - small) / count - GAP
		elseif medium > large then
			medium = large
		end
	end
	large = math.max(large, small)
	self._large, self._count, self._medium, self._viewport = large, count, medium, viewport

	-- Keylines: virtual center -> (real center, width).
	local step = large + GAP
	local keylines = {}
	local function add(virtual, center, width)
		table.insert(keylines, { virtual, center, width })
	end
	add(large / 2 - step, -small / 2 - GAP, small) -- leaving on the left
	for i = 0, count - 1 do
		add(large / 2 + i * step, large / 2 + i * step, large)
	end
	local nextVirtual = large / 2 + count * step
	if medium > 0 then
		add(nextVirtual, count * step + medium / 2, medium)
		nextVirtual += step
	end
	add(nextVirtual, viewport - small / 2, small)
	add(nextVirtual + step, viewport + small / 2 + GAP, small) -- entering on the right
	self._keylines = keylines

	-- Scroll until the last item reaches the last large spot.
	local total = #self._entries
	self._maxScroll = math.max(0, (total - count) * step)
	scroller.CanvasSize = UDim2.fromOffset(viewport + self._maxScroll, 0)
	self:_place()
end

function Carousel:_map(virtual: number): (number, number)
	local keylines = self._keylines
	local first, last = keylines[1], keylines[#keylines]
	if virtual <= first[1] then
		return first[2] - (first[1] - virtual), first[3]
	elseif virtual >= last[1] then
		return last[2] + (virtual - last[1]), last[3]
	end
	for i = 1, #keylines - 1 do
		local a, b = keylines[i], keylines[i + 1]
		if virtual >= a[1] and virtual <= b[1] then
			local t = (virtual - a[1]) / math.max(b[1] - a[1], 1e-6)
			return a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
		end
	end
	return virtual, self._large
end

-- Positions every item for the current scroll offset.
function Carousel:_place()
	if not self._keylines then
		return
	end
	local scroll = self._scroller.CanvasPosition.X
	local step = self._large + GAP
	for index, entry in self._entries do
		local virtual = (index - 1) * step + self._large / 2 - scroll
		local center, width = self:_map(virtual)
		local image = entry.Image
		-- In canvas coordinates: the canvas itself moved by `scroll`.
		image.Position = UDim2.fromOffset(scroll + center - width / 2, 0)
		image.Size = UDim2.fromOffset(width, self._height)
		if entry.Label then
			entry.Label.Visible = width >= self._large * 0.6
		end
	end
end

function Carousel:SetTheme(theme)
	self._theme = theme
	self:_applyTheme()
end

function Carousel:Destroy()
	self._maid:Destroy()
	self.Activated:DisconnectAll()
	self.Instance:Destroy()
end

return Carousel
