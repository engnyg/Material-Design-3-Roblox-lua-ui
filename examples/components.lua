--[[
	MD3 component showcase for executors — paste into your executor and run
	(or: loadstring(game:HttpGet(".../examples/components.lua"))()).

	Shows the standalone M3 components (MD3.Button, MD3.Menu, MD3.DatePicker…)
	on their own ScreenGui, page by page. Every block is built inside pcall:
	one that fails shows a red line (and a warning in the F9 console)
	instead of stopping the rest, so you can tell exactly what broke.

	RightShift: show / hide. Running it again replaces the previous one.
	The "70%" switch scales the panel down, to check press ripples land
	under your finger on a scaled UI.
]]
local MD3 = loadstring(game:HttpGet(
	"https://raw.githubusercontent.com/engnyg/Material-Design-3-Roblox-lua-ui/main/dist/MaterialDesign3.luau"
))()

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- Running it again: clean up the previous showcase first.
local genv = (getgenv and getgenv()) or _G
if genv.MD3Showcase then
	pcall(genv.MD3Showcase.Destroy)
end

local cleanup = {}
local function keep(thing)
	table.insert(cleanup, thing)
	return thing
end

local theme = MD3.Theme.Default()
theme:SetMode("Dark")

local gui = Instance.new("ScreenGui")
gui.Name = MD3.Env.RandomName()
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 50
MD3.Env.ProtectGui(gui)
gui.Parent = MD3.Env.GetGuiParent()
keep(gui)

-- Material icon images (the same sheets CreateWindow loads).
task.spawn(function()
	local ok, reason = MD3.IconImages.Load()
	if not ok then
		warn("[MD3 showcase] icons: " .. tostring(reason) .. " (falling back to built-in glyphs)")
	end
end)

--== Colors that follow the theme ==--
local painted = {}
local function paint(instance, property, role)
	table.insert(painted, { instance, property, role })
	instance[property] = theme.Colors[role]
	return instance
end
keep(theme.Changed:Connect(function()
	for _, entry in painted do
		if entry[1].Parent then
			entry[1][entry[2]] = theme.Colors[entry[3]]
		end
	end
end))

local function label(text, role, parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Text = text
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	MD3.Typography.Apply(l, role)
	paint(l, "TextColor3", (props and props.Color) or "OnSurface")
	for k, v in props or {} do
		if k ~= "Color" then
			l[k] = v
		end
	end
	l.Parent = parent
	return l
end

--== Panel ==--
local PANEL = Vector2.new(780, 560)
local panel = Instance.new("Frame")
panel.Name = "Showcase"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BorderSizePixel = 0
panel.ClipsDescendants = true
paint(panel, "BackgroundColor3", "Surface")
MD3.Shape.Corner(MD3.Shape.ExtraLarge, panel)
local stroke = Instance.new("UIStroke")
stroke.Thickness = 1
paint(stroke, "Color", "OutlineVariant")
stroke.Parent = panel
panel.Parent = gui

-- Fit small screens (phones); the 70% switch scales further down.
local uiScale = Instance.new("UIScale")
uiScale.Parent = panel
local shrink = false
local function rescale()
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	local fit = math.min(1, (viewport.X - 24) / PANEL.X, (viewport.Y - 24) / PANEL.Y)
	uiScale.Scale = math.max(fit, 0.35) * (if shrink then 0.7 else 1)
end
rescale()
if workspace.CurrentCamera then
	keep(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale))
end

-- Header: title, scale switch, theme toggle, close.
local header = Instance.new("Frame")
header.Name = "Header"
header.BackgroundTransparency = 1
header.Size = UDim2.new(1, 0, 0, 64)
header.Parent = panel
local headerPadding = Instance.new("UIPadding")
headerPadding.PaddingLeft = UDim.new(0, 24)
headerPadding.PaddingRight = UDim.new(0, 16)
headerPadding.Parent = header
label("MD3 元件展示", "TitleLarge", header, {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.new(0, 240, 0, 28),
	AutomaticSize = Enum.AutomaticSize.None,
})
local headerActions = Instance.new("Frame")
headerActions.BackgroundTransparency = 1
headerActions.AnchorPoint = Vector2.new(1, 0.5)
headerActions.Position = UDim2.fromScale(1, 0.5)
headerActions.Size = UDim2.fromOffset(0, 40)
headerActions.AutomaticSize = Enum.AutomaticSize.X
headerActions.Parent = header
local headerLayout = Instance.new("UIListLayout")
headerLayout.FillDirection = Enum.FillDirection.Horizontal
headerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
headerLayout.Padding = UDim.new(0, 8)
headerLayout.Parent = headerActions

local scaleButton = MD3.Button.new({ Text = "縮放 70%", Variant = "Outlined", Size = "XSmall", Toggle = true, LayoutOrder = 1, Parent = headerActions })
scaleButton.Toggled:Connect(function(on)
	shrink = on
	rescale()
end)
local modeButton = MD3.Button.new({ Text = "淺色 / 深色", Variant = "Tonal", Size = "XSmall", LayoutOrder = 2, Parent = headerActions })
modeButton.Activated:Connect(function()
	theme:Toggle()
end)
local closeButton = MD3.Button.new({ Text = "關閉", Variant = "Text", Size = "XSmall", LayoutOrder = 3, Parent = headerActions })

local snackbar = MD3.Snackbar.new({ Parent = gui })
keep(snackbar)
local function toast(text)
	snackbar:Show(text)
end

--== Pages ==--
local PAGE_NAMES = { "按鈕", "選擇與輸入", "導覽與容器", "回饋", "結果" }
local tabs = MD3.Tabs.new({
	Tabs = (function()
		local list = {}
		for _, name in PAGE_NAMES do
			table.insert(list, { Text = name })
		end
		return list
	end)(),
	Variant = "Secondary",
	Parent = panel,
})
tabs.Instance.Position = UDim2.fromOffset(0, 64)

local pages = {}
for index in PAGE_NAMES do
	local page = Instance.new("ScrollingFrame")
	page.Name = "Page" .. index
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.Position = UDim2.fromOffset(0, 112)
	page.Size = UDim2.new(1, 0, 1, -112)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.ScrollingDirection = Enum.ScrollingDirection.Y
	page.ScrollBarThickness = 4
	page.Visible = index == 1
	paint(page, "ScrollBarImageColor3", "OutlineVariant")
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 24)
	padding.PaddingRight = UDim.new(0, 24)
	padding.PaddingTop = UDim.new(0, 16)
	padding.PaddingBottom = UDim.new(0, 24)
	padding.Parent = page
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 20)
	layout.Parent = page
	page.Parent = panel
	pages[index] = page
end
tabs.Changed:Connect(function(index)
	for i, page in pages do
		page.Visible = i == index
	end
end)

--== Sections (each one in pcall) ==--
local results = { passed = 0, failed = {} }
local order = 0

-- A horizontal, wrapping row for small things like buttons.
local function row(parent, gap)
	local frame = Instance.new("Frame")
	frame.Name = "Row"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Wraps = true
	layout.Padding = UDim.new(0, gap or 8)
	layout.Parent = frame
	frame.Parent = parent
	return frame
end

-- A fixed-height box, for components that place themselves (rail, toolbar).
local function stage(parent, height)
	local frame = Instance.new("Frame")
	frame.Name = "Stage"
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true
	paint(frame, "BackgroundColor3", "SurfaceContainerLow")
	MD3.Shape.Corner(MD3.Shape.Large, frame)
	frame.Parent = parent
	return frame
end

local function section(pageIndex, title, build)
	order += 1
	local box = Instance.new("Frame")
	box.Name = title
	box.BackgroundTransparency = 1
	box.Size = UDim2.new(1, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.LayoutOrder = order
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = box
	label(title, "TitleMedium", box, { LayoutOrder = 0, Color = "Primary" })
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 1
	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.Parent = body
	body.Parent = box
	box.Parent = pages[pageIndex]

	local ok, err = pcall(build, body)
	if ok then
		results.passed += 1
	else
		table.insert(results.failed, `{title}: {err}`)
		warn(`[MD3 showcase] {title} failed: {err}`)
		label("✗ " .. tostring(err), "BodySmall", box, { LayoutOrder = 2, Color = "Error" })
	end
end

local thumbIds = { LocalPlayer and LocalPlayer.UserId or 1, 1, 156, 261 }
local function thumb(i)
	return `rbxthumb://type=AvatarHeadShot&id={thumbIds[(i - 1) % #thumbIds + 1]}&w=420&h=420`
end

--==================== 1. Buttons ====================--
section(1, "Button：五種樣式（每顆都有水波紋）", function(body)
	local r = row(body)
	for i, variant in { "Filled", "Tonal", "Outlined", "Text", "Elevated" } do
		local b = MD3.Button.new({ Text = variant, Variant = variant, LayoutOrder = i, Parent = r })
		b.Activated:Connect(function()
			toast(variant .. " 被按下")
		end)
	end
end)

section(1, "Button：Expressive 尺寸 XSmall → Large", function(body)
	local r = row(body)
	for i, size in { "XSmall", "Small", "Medium", "Large" } do
		MD3.Button.new({ Text = size, Size = size, LayoutOrder = i, Parent = r })
	end
end)

section(1, "Toggle Button：圓形 / 方形（點了會形變）", function(body)
	local r = row(body)
	MD3.Button.new({ Text = "收藏", Toggle = true, Size = "Small", Variant = "Filled", LayoutOrder = 1, Parent = r })
	MD3.Button.new({ Text = "通知", Toggle = true, Size = "Small", Variant = "Tonal", Shape = "Square", LayoutOrder = 2, Parent = r })
	MD3.Button.new({ Text = "釘選", Toggle = true, Size = "Medium", Variant = "Outlined", Selected = true, LayoutOrder = 3, Parent = r })
end)

section(1, "ButtonGroup：標準（按下會變寬）與相連（選取變圓）", function(body)
	local standard = MD3.ButtonGroup.new({
		Buttons = { { Text = "左" }, { Text = "中" }, { Text = "右" } },
		Selection = "Single",
		Selected = 2,
		Variant = "Tonal",
		Parent = body,
	})
	standard.Changed:Connect(function(index)
		toast("標準群組選了第 " .. tostring(index) .. " 個")
	end)
	local connected = MD3.ButtonGroup.new({
		Buttons = { { Text = "日" }, { Text = "週" }, { Text = "月" }, { Text = "年" } },
		Connected = true,
		Selection = "Multi",
		Selected = { 1 },
		Parent = body,
	})
	connected.Instance.Size = UDim2.new(0, 360, 0, 40)
end)

section(1, "SplitButton（右半邊開選單）", function(body)
	local split = MD3.SplitButton.new({
		Text = "儲存",
		Items = { { Text = "另存新檔", Icon = "save_as" }, { Text = "儲存副本", Icon = "file_copy" }, "-", { Text = "匯出", Icon = "ios_share" } },
		Parent = body,
	})
	split.Activated:Connect(function()
		toast("儲存")
	end)
	split.MenuSelected:Connect(function(item)
		toast(item.Text)
	end)
end)

section(1, "SegmentedButton：單選 / 多選", function(body)
	local single = MD3.SegmentedButton.new({ Segments = { { Text = "淺色" }, { Text = "自動" }, { Text = "深色" } }, Selected = 2, Parent = body })
	single.Instance.Size = UDim2.new(0, 360, 0, 40)
	local multi = MD3.SegmentedButton.new({ Segments = { { Text = "粗體" }, { Text = "斜體" }, { Text = "底線" } }, Multi = true, Parent = body })
	multi.Instance.Size = UDim2.new(0, 360, 0, 40)
end)

section(1, "IconButton：Expressive 尺寸、寬度、形狀", function(body)
	local r = row(body)
	for i, size in { "XSmall", "Small", "Medium", "Large" } do
		MD3.IconButton.new({ Icon = "favorite", Size = size, Variant = "Filled", Toggleable = true, LayoutOrder = i, Parent = r })
	end
	local widths = row(body)
	for i, width in { "Narrow", "Default", "Wide" } do
		MD3.IconButton.new({ Icon = "edit", Size = "Medium", Width = width, Variant = "Tonal", LayoutOrder = i, Parent = widths })
	end
	MD3.IconButton.new({ Icon = "bookmark", Size = "Medium", Shape = "Square", Variant = "Outlined", Toggleable = true, LayoutOrder = 4, Parent = widths })
	label("點了會切換：圓形選取後變方形，方形選取後變圓形。", "BodySmall", body, { Color = "OnSurfaceVariant" })
end)

section(1, "FAB 與 Extended FAB 尺寸", function(body)
	local r = row(body, 16)
	for i, size in { "Standard", "Medium", "Large" } do
		MD3.FAB.new({ Icon = "edit", Size = size, LayoutOrder = i, Parent = r })
	end
	local ext = row(body, 16)
	for i, spec in { { "Small", "PrimaryContainer" }, { "Medium", "SecondaryContainer" }, { "Large", "TertiaryContainer" } } do
		MD3.FAB.new({ Icon = "edit", Text = "撰寫", Extended = true, Size = spec[1], Color = spec[2], LayoutOrder = i, Parent = ext })
	end
end)

section(1, "FABMenu（畫面右下角）", function(body)
	local fabMenu = MD3.FABMenu.new({
		Icon = "add",
		Items = { { Text = "新訊息", Icon = "chat" }, { Text = "新通話", Icon = "call" }, { Text = "新活動", Icon = "event" } },
		Parent = gui,
	})
	fabMenu.Selected:Connect(function(item)
		toast(item.Text)
	end)
	keep(fabMenu)
	label("右下角的 + 按鈕：點開會出現三個動作，FAB 變成圓形關閉鈕。", "BodyMedium", body, { Color = "OnSurfaceVariant" })
end)

--==================== 2. Selection & input ====================--
section(2, "Search（輸入時下拉建議）", function(body)
	local names = { "Wi-Fi", "藍牙", "電池", "顯示", "音效", "通知", "隱私" }
	for _, player in Players:GetPlayers() do
		table.insert(names, player.Name)
	end
	local search = MD3.Search.new({ Placeholder = "搜尋設定或玩家", Suggestions = names, Parent = body })
	search.Instance.Size = UDim2.new(1, 0, 0, 56)
	search.SuggestionChosen:Connect(function(text)
		toast("選了 " .. text)
	end)
	search.Submitted:Connect(function(text)
		toast("搜尋 " .. text)
	end)
end)

section(2, "DatePicker / TimePicker", function(body)
	local r = row(body)
	local date = MD3.DatePicker.new({ Parent = gui })
	local range = MD3.DatePicker.new({ Range = true, Parent = gui })
	local time = MD3.TimePicker.new({ Hour = 21, Minute = 30, Parent = gui })
	local time24 = MD3.TimePicker.new({ Hour = 8, Minute = 5, Is24Hour = true, Parent = gui })
	keep(date)
	keep(range)
	keep(time)
	keep(time24)
	date.Confirmed:Connect(function(d)
		toast(`{d.Year}/{d.Month}/{d.Day}`)
	end)
	range.Confirmed:Connect(function(a, b)
		toast(`{a.Month}/{a.Day} – {b.Month}/{b.Day}`)
	end)
	for _, picker in { time, time24 } do
		picker.Confirmed:Connect(function(h, m)
			toast(string.format("%02d:%02d", h, m))
		end)
	end
	for i, spec in { { "選日期", date }, { "選日期範圍", range }, { "選時間（12 小時）", time }, { "選時間（24 小時）", time24 } } do
		local b = MD3.Button.new({ Text = spec[1], Variant = "Outlined", LayoutOrder = i, Parent = r })
		b.Activated:Connect(function()
			spec[2]:Show()
		end)
	end
end)

section(2, "ColorPicker：內嵌（含透明度與色票）", function(body)
	local swatch
	local picker = MD3.ColorPicker.new({ Value = theme.Seed, Transparency = 0, Swatches = true, Parent = body })
	picker.Instance.Size = UDim2.new(0, 360, 0, 0)
	local r = row(body)
	local apply = MD3.Button.new({ Text = "套用為主題色", Variant = "Filled", LayoutOrder = 1, Parent = r })
	apply.Activated:Connect(function()
		theme:SetSeedColor(picker.Value)
		toast("主題色已更新")
	end)
	swatch = label("目前：#" .. string.upper(picker.Value:ToHex()), "BodyMedium", r, {
		LayoutOrder = 2,
		Size = UDim2.fromOffset(220, 20),
		AutomaticSize = Enum.AutomaticSize.None,
		Color = "OnSurfaceVariant",
	})
	picker.Changed:Connect(function(color, transparency)
		swatch.Text = string.format("目前：#%s · 不透明度 %d%%", string.upper(color:ToHex()), math.round((1 - transparency) * 100))
	end)
end)

section(2, "ColorPicker：對話框（取消會還原）", function(body)
	local dialog = MD3.ColorPicker.new({ Variant = "Dialog", Title = "主題色", Value = theme.Seed, Swatches = true, Parent = gui })
	keep(dialog)
	dialog.Confirmed:Connect(function(color)
		theme:SetSeedColor(color)
		toast("主題色已更新")
	end)
	local b = MD3.Button.new({ Text = "開啟色彩對話框", Variant = "Tonal", Parent = body })
	b.Activated:Connect(function()
		dialog:SetValue(theme.Seed)
		dialog:Show()
	end)
end)

--==================== 3. Navigation & containment ====================--
section(3, "Tabs：Primary（有圖示與徽章）", function(body)
	local primary = MD3.Tabs.new({
		Tabs = { { Text = "影片", Icon = "videocam" }, { Text = "相片", Icon = "photo", Badge = 3 }, { Text = "音樂", Icon = "music_note", Badge = true } },
		Parent = body,
	})
	primary.Changed:Connect(function(index)
		toast("分頁 " .. index)
	end)
end)

section(3, "可伸縮 App bar（捲動下面的清單）", function(body)
	local box = stage(body, 300)
	local bar = MD3.TopAppBar.new({
		Title = "收件匣",
		Subtitle = "3 封未讀",
		Variant = "MediumFlexible",
		NavigationIcon = "menu",
		Actions = { { Icon = "search" }, { Icon = "more_vert" } },
		Parent = box,
	})
	bar.Instance.ZIndex = 5
	local scroller = Instance.new("ScrollingFrame")
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, 136)
	scroller.Size = UDim2.new(1, 0, 1, -136)
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.ScrollBarThickness = 4
	scroller.Parent = box
	local list = MD3.List.new({ Background = false, Parent = scroller })
	for i = 1, 12 do
		list:AddItem({ Headline = "郵件 " .. i, Supporting = "往下捲，標題列會收合成 64 px", Leading = { Avatar = string.char(64 + i) } })
	end
	-- The list starts under the expanded bar and moves up as it collapses.
	bar:BindScroll(scroller)
	bar.Instance:GetPropertyChangedSignal("Size"):Connect(function()
		local height = bar.Instance.Size.Y.Offset
		scroller.Position = UDim2.fromOffset(0, height)
		scroller.Size = UDim2.new(1, 0, 1, -height)
	end)
	MD3.TopAppBar.new({ Variant = "Search", Placeholder = "搜尋郵件", Suggestions = { "帳單", "旅行", "工作" }, NavigationIcon = "menu", Parent = body })
	MD3.TopAppBar.new({ Title = "置中標題", Variant = "CenterAligned", NavigationIcon = "arrow_back", Actions = { { Icon = "account_circle" } }, Parent = body })
end)

section(3, "NavigationBar：經典 / Expressive / 水平項目", function(body)
	local destinations = {
		{ Icon = "home", Label = "首頁" },
		{ Icon = "search", Label = "搜尋", Badge = 3 },
		{ Icon = "notifications", Label = "通知", Badge = true },
		{ Icon = "person", Label = "個人" },
	}
	for _, spec in { { "經典（80 px）", {} }, { "Expressive（64 px）", { Expressive = true } }, { "水平項目", { Layout = "Horizontal" } } } do
		label(spec[1], "LabelLarge", body, { Color = "OnSurfaceVariant" })
		local props = table.clone(spec[2])
		props.Destinations = destinations
		props.Parent = body
		MD3.NavigationBar.new(props)
	end
end)

section(3, "List（單選；右側可放任何元件）", function(body)
	local list = MD3.List.new({ Selectable = "Single", Dividers = true, Background = false, Parent = body })
	list:AddItem({ Headline = "Wi-Fi", Supporting = "已連線 · Home", Leading = { Icon = "wifi" }, Trailing = MD3.Switch.new({ Value = true }) })
	list:AddItem({ Headline = LocalPlayer and LocalPlayer.DisplayName or "Player", Supporting = "傳了一則訊息給你", Leading = { Avatar = LocalPlayer and LocalPlayer.Name or "P" }, Trailing = "12:30" })
	list:AddItem({ Overline = "設定", Headline = "通知", Supporting = "三行項目：上標、標題、說明文字", Leading = { Icon = "notifications" }, TrailingIcon = "chevron_right" })
end)

section(3, "Menu / Tooltip / Badge", function(body)
	local r = row(body, 16)
	local menu = MD3.Menu.new({
		Items = {
			{ Text = "剪下", Icon = "content_cut", Trailing = "Ctrl+X" },
			{ Text = "複製", Icon = "content_copy", Trailing = "Ctrl+C" },
			{ Text = "貼上", Icon = "content_paste", Trailing = "Ctrl+V", Disabled = true },
			"-",
			{ Section = "排序" },
			{ Text = "依名稱", Selected = true },
			{ Text = "依日期", Supporting = "最新的在前面" },
		},
	})
	keep(menu)
	menu.Selected:Connect(function(item)
		toast(item.Text)
	end)
	local open = MD3.Button.new({ Text = "開啟選單", Variant = "Tonal", LayoutOrder = 1, Parent = r })
	open.Activated:Connect(function()
		menu:Open(open.Instance)
	end)
	MD3.Tooltip.new({ Target = open.Instance, Text = "滑鼠停一下（或長按）就會出現" })

	local info = MD3.Button.new({ Text = "Rich tooltip", Variant = "Outlined", LayoutOrder = 2, Parent = r })
	MD3.Tooltip.new({
		Target = info.Instance,
		Title = "自動農場",
		Text = "會一直攻擊最近的敵人，直到你關掉為止。",
		Actions = { { Text = "了解", Callback = function() toast("了解") end } },
	})

	local bell = Instance.new("Frame")
	bell.BackgroundTransparency = 1
	bell.Size = UDim2.fromOffset(32, 32)
	bell.LayoutOrder = 3
	bell.Parent = r
	local glyph = Instance.new("TextLabel")
	glyph.BackgroundTransparency = 1
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.TextSize = 28
	paint(glyph, "TextColor3", "OnSurfaceVariant")
	MD3.Icons.Apply(glyph, "notifications")
	glyph.Parent = bell
	local badge = MD3.Badge.new({ Parent = bell, Value = 5 })
	local more = MD3.Button.new({ Text = "徽章 +1", Variant = "Text", LayoutOrder = 4, Parent = r })
	more.Activated:Connect(function()
		badge:SetValue((tonumber(badge.Value) or 0) + 1)
	end)
end)

section(3, "BottomSheet / SideSheet / NavigationDrawer", function(body)
	local r = row(body)
	local bottom = MD3.BottomSheet.new({ Parent = gui })
	keep(bottom)
	label("往下拖把手可以關閉，或點旁邊的暗色區域。", "BodyLarge", bottom.Content, { Color = "OnSurface" })
	local sheetList = MD3.List.new({ Background = false, Parent = bottom.Content })
	sheetList:AddItem({ Headline = "分享", Leading = { Icon = "share" }, Callback = function() bottom:Hide() end })
	sheetList:AddItem({ Headline = "複製連結", Leading = { Icon = "link" }, Callback = function() bottom:Hide() end })

	local side = MD3.SideSheet.new({ Title = "篩選", Back = true, Actions = { { Text = "套用" }, { Text = "取消" } }, Parent = gui })
	keep(side)
	label("側邊面板的內容區可以捲動。", "BodyLarge", side.Content, { Color = "OnSurfaceVariant" })
	MD3.SegmentedButton.new({ Segments = { { Text = "全部" }, { Text = "未讀" } }, Parent = side.Content })

	local drawer = MD3.NavigationDrawer.new({
		Title = "郵件",
		Items = {
			{ Label = "收件匣", Icon = "inbox", Badge = "24" },
			{ Label = "寄件備份", Icon = "send" },
			{ Label = "已加星號", Icon = "star" },
			{ Divider = true },
			{ Header = "標籤" },
			{ Label = "家人", Icon = "bookmark" },
			{ Label = "工作", Icon = "bookmark" },
		},
		Parent = gui,
	})
	keep(drawer)
	drawer.Changed:Connect(function(_, item)
		toast(item and item.Label or "")
	end)

	for i, spec in { { "Bottom sheet", bottom }, { "Side sheet", side }, { "Navigation drawer", drawer } } do
		local b = MD3.Button.new({ Text = spec[1], Variant = "Outlined", LayoutOrder = i, Parent = r })
		b.Activated:Connect(function()
			if spec[2].Open then
				spec[2]:Open()
			else
				spec[2]:Show()
			end
		end)
	end
end)

section(3, "NavigationRail（左上角的選單鈕可展開）與 Toolbar", function(body)
	local box = stage(body, 360)
	local rail = MD3.NavigationRail.new({
		Items = {
			{ Icon = "inbox", Label = "收件匣", Badge = 3 },
			{ Icon = "send", Label = "寄出" },
			{ Icon = "favorite", Label = "最愛", Badge = true },
			{ Icon = "settings", Label = "設定" },
		},
		FAB = { Icon = "edit", Text = "撰寫" },
		Parent = box,
	})
	rail.Changed:Connect(function(index)
		toast("目的地 " .. index)
	end)
	local floating = MD3.Toolbar.new({
		Color = "Vibrant",
		Items = {
			{ Icon = "format_bold", Toggle = true },
			{ Icon = "format_italic", Toggle = true, Selected = true },
			{ Icon = "format_underlined", Toggle = true },
			{ Icon = "undo" },
		},
		FAB = { Icon = "add", Callback = function() toast("Toolbar FAB") end },
		Position = UDim2.new(0.5, 48, 1, -16),
		Parent = box,
	})
	floating.Activated:Connect(function(_, item, selected)
		toast(item.Icon .. (if selected then " 開" else ""))
	end)
	local vertical = MD3.Toolbar.new({
		Vertical = true,
		Items = { { Icon = "zoom_in" }, { Icon = "zoom_out" }, { Icon = "fit_screen" } },
		Position = UDim2.new(1, -16, 0.45, 0),
		Parent = box,
	})
	vertical.Instance.AnchorPoint = Vector2.new(1, 0.5)

	local dockedBox = stage(body, 64)
	MD3.Toolbar.new({
		Type = "Docked",
		Items = { { Icon = "home" }, { Icon = "search" }, { Icon = "add_box" }, { Icon = "person" } },
		Parent = dockedBox,
	})
end)

section(3, "Carousel：MultiBrowse / Hero / Uncontained", function(body)
	local items = {}
	for i = 1, 8 do
		table.insert(items, { Image = thumb(i), Label = "項目 " .. i })
	end
	for _, layout in { "MultiBrowse", "Hero", "Uncontained" } do
		label(layout, "LabelLarge", body, { Color = "OnSurfaceVariant" })
		local carousel = MD3.Carousel.new({ Items = items, Layout = layout, Height = 160, Parent = body })
		carousel.Activated:Connect(function(index)
			toast(layout .. " #" .. index)
		end)
	end
end)

--==================== 4. Feedback ====================--
section(4, "波浪進度條（M3 Expressive）", function(body)
	local determinate = MD3.ProgressIndicator.Linear({ Wavy = true, Value = 0.3, Parent = body })
	local thick = MD3.ProgressIndicator.Linear({ Wavy = true, Value = 0.6, Thickness = 8, Parent = body })
	MD3.ProgressIndicator.Linear({ Wavy = true, Indeterminate = true, Parent = body })
	local r = row(body, 24)
	local ring = MD3.ProgressIndicator.Circular({ Wavy = true, Value = 0.65, LayoutOrder = 1, Parent = r })
	MD3.ProgressIndicator.Circular({ Wavy = true, Indeterminate = true, LayoutOrder = 2, Parent = r })
	MD3.ProgressIndicator.Circular({ Wavy = true, Indeterminate = true, Thickness = 8, LayoutOrder = 3, Parent = r })
	local b = MD3.Button.new({ Text = "隨機進度", Variant = "Tonal", LayoutOrder = 4, Parent = r })
	b.Activated:Connect(function()
		determinate:SetValue(math.random())
		thick:SetValue(math.random())
		ring:SetValue(math.random())
	end)
end)

section(4, "平的進度條（原本的樣式）", function(body)
	MD3.ProgressIndicator.Linear({ Value = 0.45, Parent = body })
	MD3.ProgressIndicator.Linear({ Indeterminate = true, Parent = body })
	local r = row(body, 24)
	MD3.ProgressIndicator.Circular({ Value = 0.7, LayoutOrder = 1, Parent = r })
	MD3.ProgressIndicator.Circular({ Indeterminate = true, LayoutOrder = 2, Parent = r })
end)

section(4, "Slider：Expressive 五種尺寸", function(body)
	for i, size in { "XSmall", "Small", "Medium", "Large" } do
		local slider = MD3.Slider.new({
			Min = 0,
			Max = 100,
			Step = 1,
			Value = 20 + i * 15,
			Size = size,
			Icon = if size == "Medium" or size == "Large" then "volume_up" else nil,
			Parent = body,
		})
		slider.Instance.Size = UDim2.new(0, 360, 0, slider.Instance.Size.Y.Offset)
	end
	label("拖曳時把手上方會顯示數值；Medium 以上可以在軌道裡放圖示。", "BodySmall", body, { Color = "OnSurfaceVariant" })
end)

section(4, "LoadingIndicator", function(body)
	local r = row(body, 24)
	MD3.LoadingIndicator.new({ LayoutOrder = 1, Parent = r })
	MD3.LoadingIndicator.new({ Contained = true, LayoutOrder = 2, Parent = r })
	MD3.LoadingIndicator.new({ Contained = true, Size = 72, LayoutOrder = 3, Parent = r })
end)

section(4, "Snackbar / Dialog", function(body)
	local r = row(body)
	local s = MD3.Button.new({ Text = "顯示 Snackbar", Variant = "Tonal", LayoutOrder = 1, Parent = r })
	s.Activated:Connect(function()
		snackbar:Show("已封存", { Text = "復原" })
	end)
	local dialog = MD3.Dialog.new({
		Parent = gui,
		Title = "要刪除這個項目嗎？",
		Text = "刪除後無法復原。",
		Actions = { { Text = "取消", Variant = "Text" }, { Text = "刪除", Variant = "Filled", OnActivated = function() toast("已刪除") end } },
	})
	keep(dialog)
	local d = MD3.Button.new({ Text = "顯示 Dialog", Variant = "Outlined", LayoutOrder = 2, Parent = r })
	d.Activated:Connect(function()
		dialog:Show()
	end)
end)

section(4, "Motion：Expressive 彈簧", function(body)
	local box = stage(body, 72)
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 16, 0.5, 0)
	dot.Size = UDim2.fromOffset(40, 40)
	dot.BorderSizePixel = 0
	paint(dot, "BackgroundColor3", "Primary")
	MD3.Shape.Corner(MD3.Shape.Full, dot)
	dot.Parent = box
	local r = row(body)
	local right = false
	for i, name in { "FastSpatial", "DefaultSpatial", "SlowSpatial" } do
		local b = MD3.Button.new({ Text = name, Variant = "Outlined", Size = "XSmall", LayoutOrder = i, Parent = r })
		b.Activated:Connect(function()
			right = not right
			MD3.Motion.Animate(dot, {
				Position = if right then UDim2.new(1, -56, 0.5, 0) else UDim2.new(0, 16, 0.5, 0),
			}, MD3.Motion.Spring[name])
		end)
	end
end)

--==================== 5. Results ====================--
local summary = if #results.failed == 0
	then `全部 {results.passed} 個區塊都載入成功。`
	else `{results.passed} 個區塊成功，{#results.failed} 個失敗：`
section(5, "載入結果", function(body)
	label(summary, "BodyLarge", body, { Color = if #results.failed == 0 then "Primary" else "Error" })
	for _, line in results.failed do
		label("✗ " .. line, "BodySmall", body, { Color = "Error" })
	end
	label("錯誤也印在 F9 主控台（[MD3 showcase] 開頭）。", "BodySmall", body, { Color = "OnSurfaceVariant" })
end)
if #results.failed > 0 then
	tabs:SetBadge(5, #results.failed)
end
print("[MD3 showcase] " .. summary)
for _, line in results.failed do
	warn("[MD3 showcase] " .. line)
end

--== Show / hide / close ==--
local function destroy()
	for i = #cleanup, 1, -1 do
		local thing = cleanup[i]
		pcall(function()
			if typeof(thing) == "RBXScriptConnection" then
				thing:Disconnect()
			elseif type(thing) == "table" and thing.Disconnect then
				thing:Disconnect()
			elseif thing.Destroy then
				thing:Destroy()
			end
		end)
	end
	table.clear(cleanup)
	if genv.MD3Showcase and genv.MD3Showcase.Gui == gui then
		genv.MD3Showcase = nil
	end
end
closeButton.Activated:Connect(destroy)
keep(UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.RightShift then
		gui.Enabled = not gui.Enabled
	end
end))
genv.MD3Showcase = { Gui = gui, Destroy = destroy }

toast(summary)
