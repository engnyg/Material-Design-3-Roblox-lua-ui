-- Loaded by tools/smoke/run.py, which defines BUNDLE_SOURCE and the Roblox mock.

-- Fake executor environment (in-memory workspace folder). Defined before the
-- bundle loads because Env captures these globals at load time.
local files, folders = {}, {}
writefile = function(path, content) files[path] = content end
readfile = function(path) return files[path] or error(`no file {path}`) end
isfile = function(path) return files[path] ~= nil end
isfolder = function(path) return folders[path] == true end
makefolder = function(path) folders[path] = true end
delfile = function(path) files[path] = nil end
listfiles = function(folder)
	local out = {}
	for path in files do
		if path:sub(1, #folder + 1) == folder .. "/" and not path:sub(#folder + 2):find("/") then
			table.insert(out, path)
		end
	end
	return out
end
getcustomasset = function(path)
	assert(files[path], `getcustomasset: missing {path}`)
	return `rbxasset://custom/{path}`
end
local genv = {}
getgenv = function() return genv end
identifyexecutor = function() return "MockExecutor", "1.0" end
local httpRequests = {}
game.HttpGet = function(_, url)
	table.insert(httpRequests, url)
	if url:find("MaterialIconsSharp") or url:find("/icons/Sharp/") or url:find("/icons/Filled/9%.png") then
		return "404: Not Found" -- exercises the fallback to Filled / a failed page
	elseif url:find("MaterialIcons%a*%-Regular%.ttf") then
		return string.rep("x", 20000)
	elseif url:find("%.png") then
		return "\137PNG fake image bytes"
	elseif url:find("notfound") then
		return "<!DOCTYPE html><html>404</html>"
	elseif url:find("%.gif") then
		return "GIF89a fake animation"
	elseif url:find("%.webm") then
		return "\26\69\223\163 fake webm video"
	elseif url:find("%.webp") then
		return "RIFF\0\0\0\0WEBPVP8 fake"
	end
	error(`unexpected HttpGet {url}`)
end

local chunk, loadErr = loadstring(BUNDLE_SOURCE, "=MaterialDesign3")
assert(chunk, loadErr)
-- Touching the chunk's environment turns off Luau's builtin fast paths, so
-- the bundle sees the mock's typeof() instead of the native one.
setfenv(chunk, getfenv())
local MD3 = chunk()

-- Most tests want the window on screen right away; the loading-screen tests
-- near the end pass LoadingScreen explicitly.
local createWindow = MD3.CreateWindow
MD3.CreateWindow = function(selfOrProps, maybeProps)
	local props = table.clone((if selfOrProps == MD3 then maybeProps else selfOrProps) or {})
	if props.LoadingScreen == nil then
		props.LoadingScreen = false
	end
	return createWindow(props)
end

local checks = 0
local function check(cond, msg)
	checks += 1
	assert(cond, msg)
end

for _, name in {
	"Theme", "Typography", "Shape", "Motion", "Elevation", "StateLayer", "Ripple", "Icons",
	"Color", "Signal", "Maid", "Create",
	"Button", "IconButton", "FAB", "Card", "Switch", "Checkbox", "RadioButton", "Slider",
	"TextField", "Chip", "Dialog", "Snackbar", "TopAppBar", "NavigationBar",
	"ProgressIndicator", "Divider",
	"Badge", "Tooltip", "Menu", "List", "Tabs", "SegmentedButton", "ButtonGroup", "SplitButton",
	"FABMenu", "Toolbar", "LoadingIndicator", "NavigationRail", "NavigationDrawer", "BottomSheet",
	"SideSheet", "Search", "DatePicker", "TimePicker", "Carousel", "ColorPicker",
} do
	check(MD3[name] ~= nil, `MD3.{name} missing from bundle`)
end

local screen = Instance.new("ScreenGui")
local click = { UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(10, 10, 0) }

local function poke(inst)
	inst.MouseEnter:Fire()
	inst.InputBegan:Fire(click)
	inst.InputEnded:Fire(click)
	inst.Activated:Fire()
	inst.MouseLeave:Fire()
end

-- Button: every variant, disabled, activation reaches the public signal
local activated = 0
local button = MD3.Button.new({ Text = "Go", Parent = screen })
button.Activated:Connect(function() activated += 1 end)
poke(button.Instance)
check(activated == 1, "Button.Activated did not fire")
for _, variant in { "Filled", "Tonal", "Outlined", "Text", "Elevated" } do
	button:SetVariant(variant)
end
button:SetDisabled(true)
button.Instance.Activated:Fire()
check(activated == 1, "disabled Button still fired Activated")
button:Destroy()

local iconButton = MD3.IconButton.new({ Toggleable = true, Parent = screen })
poke(iconButton.Instance)
check(iconButton:GetSelected() == true, "IconButton toggle failed")

local fab = MD3.FAB.new({ Extended = true, Text = "New", Parent = screen })
poke(fab.Instance)

local card = MD3.Card.new({ Interactive = true, Parent = screen })
poke(card.Instance)
do -- the card lays out its children: the press overlay must stay out of that
	local overlay = card.Instance:FindFirstChild("Overlay")
	local touch = overlay and overlay:FindFirstChild("Touch")
	check(overlay ~= nil and overlay.ClassName == "Folder" and touch ~= nil, "Card's press overlay should sit in a Folder")
	check(card.Instance:FindFirstChild("StateLayer") == nil and touch:FindFirstChild("StateLayer") ~= nil, "Card's state layer was put in its UIListLayout")
	check(card.Instance:FindFirstChild("Ripple") == nil and touch:FindFirstChild("Ripple") ~= nil, "Card's ripples were put in its UIListLayout")
	check(touch.Position == UDim2.fromOffset(-16, -16) and touch.Size == UDim2.new(1, 32, 1, 32), "Card's overlay should undo the card's padding")
end

do -- Ripples: grow from the press point into the surface's own shape, never past its bounds
	-- The mock applies tween goals at once; record where each ripple started.
	local tweenService = game:GetService("TweenService")
	local realCreate = tweenService.Create
	local starts = {}
	tweenService.Create = function(self, inst, info, goals)
		if starts[inst] == nil and (inst.Name == "Ripple" or (inst.Parent and inst.Parent.Name == "Ripple")) then
			starts[inst] = { Position = inst.Position, Size = inst.Size, CornerRadius = inst.CornerRadius }
		end
		return realCreate(self, inst, info, goals)
	end

	local surface = Instance.new("TextButton")
	surface.AbsolutePosition = Vector2.new(100, 100)
	surface.AbsoluteSize = Vector2.new(200, 50)
	MD3.Shape.Corner(MD3.Shape.Full, surface) -- a pill: corner radius 25
	surface.Parent = screen
	local function ripples()
		local list = {}
		for _, child in surface:GetChildren() do
			if child.Name == "Ripple" then
				table.insert(list, child)
			end
		end
		return list
	end

	MD3.Ripple.Emit(surface, { UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(150, 110, 0) }, Color3.new(1, 1, 1))
	local ripple = ripples()[1]
	check(ripple ~= nil and surface:FindFirstChild("Ripples") == nil, "a ripple is a plain child of the surface (nothing to clip)")
	local start, corner = starts[ripple], ripple:FindFirstChildOfClass("UICorner")
	-- Pressed at (50, 10): x stays, y is pulled down to the pill's middle
	-- line (inside the round ends); a 0.6 x 25 px circle.
	check(start.Position == UDim2.fromScale(0.25, 0.5) and start.Size == UDim2.fromOffset(30, 30), "a ripple starts as a small circle at the press point, inside the shape")
	check(starts[corner].CornerRadius.Offset == 15, "the start is round")
	check(ripple.Position == UDim2.fromScale(0.5, 0.5) and ripple.Size == UDim2.fromScale(1, 1) and corner.CornerRadius.Offset == 25,
		"a ripple ends as exactly the surface's own shape (never past its bounds, so AutomaticSize can't grow)")

	MD3.Ripple.Emit(surface, Vector2.new(120, 120), Color3.new(1, 1, 1)) -- a bare position still works
	check(#ripples() == 2, "overlapping ripples")
	flushTweens()
	check(#ripples() == 0, "faded ripples are removed")

	-- Under a UIScale the surface's own units are screen pixels / scale.
	local scaled = Instance.new("Frame")
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.5
	uiScale.Parent = scaled
	local small = Instance.new("TextButton")
	small.AbsolutePosition = Vector2.new(0, 0)
	small.AbsoluteSize = Vector2.new(100, 20) -- 200 x 40 in its own units
	MD3.Shape.Corner(UDim.new(0, 8), small)
	small.Parent = scaled
	MD3.Ripple.Emit(small, Vector2.new(50, 10), Color3.new(1, 1, 1))
	local scaledRipple = small:FindFirstChild("Ripple")
	check(starts[scaledRipple].Position == UDim2.fromScale(0.5, 0.5) and starts[scaledRipple].Size == UDim2.fromOffset(9.6, 9.6)
		and scaledRipple:FindFirstChildOfClass("UICorner").CornerRadius.Offset == 8, "UIScale: sizes in the surface's own units")
	flushTweens()

	MD3.Ripple.Emit(surface, { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(150, 110, 0) }, Color3.new(1, 1, 1))
	check(#ripples() == 0, "a touch ripple should wait out the tap timeout (it may be a scroll)")
	tweenService.Create = realCreate
	surface:Destroy()
end

local switch = MD3.Switch.new({ Parent = screen })
poke(switch.Instance)
check(switch:GetValue() == true, "Switch did not toggle")

local checkbox = MD3.Checkbox.new({ Parent = screen })
poke(checkbox.Instance)
check(checkbox:GetValue() == true, "Checkbox did not toggle")
checkbox:SetValue("Indeterminate")
check(checkbox._mark.Text == MD3.Icons.Glyph("remove"), "Checkbox indeterminate glyph wrong")

local group = MD3.RadioButton.Group({ { Value = "a", Text = "A" }, { Value = "b", Text = "B" } }, "a", screen)
group:SetValue("b")
check(group.Value == "b", "RadioButton.Group SetValue failed")

local slider = MD3.Slider.new({ Min = 0, Max = 10, Step = 1, Value = 3, Parent = screen })
slider:SetValue(42)
check(slider:GetValue() == 10, "Slider did not clamp")

local field = MD3.TextField.new({ Label = "Name", Variant = "Filled", Parent = screen })
field._textBox.Focused:Fire()
field:SetText("hello")
field._textBox.FocusLost:Fire(true)
field:SetError(true, "Required")
check(field:GetText() == "hello", "TextField text lost")

local chip = MD3.Chip.new({ Text = "Tag", Variant = "Filter", Removable = true, Parent = screen })
poke(chip.Instance)

local dialog = MD3.Dialog.new({ Parent = screen, Title = "T", Text = "B", Actions = { { Text = "OK" } } })
local dismissed = false
dialog.Dismissed:Connect(function() dismissed = true end)
dialog:Show()
check(dialog.Instance.Visible == true, "Dialog did not show")
dialog:Hide()
flushTweens()
check(dialog.Instance.Visible == false and dismissed, "Dialog did not hide")

local snackbar = MD3.Snackbar.new({ Parent = screen })
snackbar:Show("Saved", { Text = "Undo" })

MD3.TopAppBar.new({ Title = "App", NavigationIcon = "", Actions = { { Icon = "" } }, Parent = screen })

local nav = MD3.NavigationBar.new({ Destinations = { { Label = "A" }, { Label = "B" } }, Parent = screen })
nav:SetSelected(2)
check(nav:GetSelected() == 2, "NavigationBar selection failed")

MD3.ProgressIndicator.Linear({ Value = 0.5, Parent = screen }):SetValue(1)
MD3.ProgressIndicator.Linear({ Indeterminate = true, Parent = screen })
local ring = MD3.ProgressIndicator.Circular({ Value = 0, Parent = screen })
for _, v in { 0, 0.001, 0.25, 0.5, 0.999, 1 } do
	ring:SetValue(v)
end
MD3.ProgressIndicator.Circular({ Indeterminate = true, Parent = screen })

MD3.Divider.new({ Parent = screen })


--== Components added for m3.material.io parity ==--
do -- core tokens
	check(MD3.Shape.LargeIncreased.Offset == 20 and MD3.Shape.ExtraLargeIncreased.Offset == 32 and MD3.Shape.ExtraExtraLarge.Offset == 48,
		"Expressive shape steps missing")
	check(MD3.Motion.Duration.ExtraLong4 == 1 and MD3.Motion.Spring.FastSpatial.Stiffness == 1400, "motion tokens missing")
	check(MD3.Typography.Scale.LabelLargeEmphasized ~= nil and MD3.Typography.Scale.DisplayLargeEmphasized ~= nil, "emphasized type styles missing")
	local colors = MD3.Theme.Default().Colors
	for _, role in { "PrimaryFixed", "PrimaryFixedDim", "OnPrimaryFixed", "OnPrimaryFixedVariant", "SecondaryFixed", "TertiaryFixedDim", "SurfaceTint" } do
		check(colors[role] ~= nil, `color role {role} missing`)
	end
	local label = Instance.new("TextLabel")
	MD3.Typography.Apply(label, "TitleSmall", true)
	check(label.FontFace == MD3.Typography.Scale.TitleSmallEmphasized.font, "Typography.Apply(.., true) should use the emphasized style")

	-- A spring settles on its goal as Heartbeat runs.
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(0, 0)
	frame.BackgroundTransparency = 0
	local settled = {}
	local handle = MD3.Motion.Animate(frame, { Size = UDim2.fromOffset(100, 40), BackgroundTransparency = 1 }, MD3.Motion.Spring.FastEffects)
	handle.Completed:Connect(function(property) settled[property] = true end)
	for _ = 1, 120 do
		game:GetService("RunService").Heartbeat:Fire(1 / 60)
	end
	check(settled.Size and settled.BackgroundTransparency, "springs should settle")
	check(frame.Size == UDim2.fromOffset(100, 40) and frame.BackgroundTransparency == 1, "a settled spring should land exactly on its goal")

	-- Two ends rounded differently: nested clip groups, body covers the host.
	local host = Instance.new("TextButton")
	local sided = MD3.Shape.Sided(host, MD3.Shape.Full, UDim.new(0, 8))
	check(sided.Instance.Parent == host and sided.Body.Parent.Parent == sided.Instance, "Shape.Sided structure")
	check(sided.StartCorner.CornerRadius == MD3.Shape.Full and sided.EndCorner.CornerRadius.Offset == 8, "Shape.Sided radii")
end

do -- Badge
	local icon = Instance.new("Frame")
	local badge = MD3.Badge.new({ Parent = icon })
	check(badge.Instance.Size == UDim2.fromOffset(6, 6) and not badge._label.Visible, "a badge without a value is the small dot")
	badge:SetValue(5)
	check(badge._label.Text == "5" and badge._label.Visible, "a badge shows its number")
	badge:SetValue(1200)
	check(badge._label.Text == "999+", "a badge caps at Max")
	badge:Destroy()
end

do -- Tooltip: shown on the target's ScreenGui
	local target = Instance.new("TextButton")
	target.Parent = screen
	local plain = MD3.Tooltip.new({ Target = target, Text = "Save" })
	plain:Show()
	check(plain.Visible and plain.Instance.Parent == screen, "a tooltip should show on the target's ScreenGui")
	plain:Hide()
	check(not plain.Visible, "Tooltip:Hide")
	local rich = MD3.Tooltip.new({ Target = target, Title = "Auto farm", Text = "Attacks enemies", Actions = { { Text = "Learn more" } } })
	rich:Show()
	check(rich._title ~= nil and #rich._buttons == 1, "rich tooltip parts")
	rich:Destroy()
	plain:Destroy()
end

do -- Menu
	local layer = Instance.new("ScreenGui") -- tall enough for the whole menu
	layer.AbsoluteSize = Vector2.new(800, 600)
	local anchor = Instance.new("TextButton")
	anchor.Parent = layer
	local chosen = nil
	local menu = MD3.Menu.new({
		Items = { { Text = "Cut", Icon = "content_cut", Trailing = "Ctrl+X" }, "-", { Section = "More" }, { Text = "Off", Disabled = true }, { Text = "Copy", Supporting = "To clipboard" } },
	})
	menu.Selected:Connect(function(item) chosen = item.Text end)
	menu:Open(anchor)
	check(menu.IsOpen and menu.Instance.Parent == layer and menu.Instance.Visible, "Menu:Open should show it on the ScreenGui")
	-- 4 padding x 2 + 44 + 9 + 32 + 44 + 56
	check(menu._panel.Size == UDim2.fromOffset(200, 8 + 44 + 9 + 32 + 44 + 56), "menu height should fit its items")
	menu._entries[4].Button.Activated:Fire()
	check(chosen == nil and menu.IsOpen, "a disabled item should do nothing")
	menu._entries[1].Button.Activated:Fire()
	check(chosen == "Cut" and not menu.IsOpen, "choosing an item should fire Selected and close")
	menu:Open(Vector2.new(10, 10))
	check(menu.IsOpen, "Menu:Open at a point")
	menu.Instance.Scrim.Activated:Fire()
	check(not menu.IsOpen, "a click outside closes the menu")
	menu:Destroy()
end

do -- List
	local list = MD3.List.new({ Parent = screen, Dividers = true, Selectable = "Single" })
	local a = list:AddItem({ Headline = "Wi-Fi", Supporting = "Home", Leading = { Icon = "wifi" }, Trailing = "On" })
	local b = list:AddItem({ Headline = "Alice", Leading = { Avatar = "alice" } })
	local c = list:AddItem({ Headline = "Notify", Overline = "Settings", Supporting = "Long text", Trailing = MD3.Switch.new({}) })
	check(a.Instance.Size.Y.Offset == 72 and b.Instance.Size.Y.Offset == 56 and c.Instance.Size.Y.Offset == 88, "list item heights by line count")
	check(b._avatar.Text == "A", "avatar initial")
	a.Instance.Activated:Fire()
	b.Instance.Activated:Fire()
	check(not a.Selected and b.Selected and #list:GetSelected() == 1, "single-select list")
	check(list.Instance:FindFirstChild("Divider") ~= nil, "list dividers")
	list:Destroy()
end

do -- Tabs
	local tabs = MD3.Tabs.new({ Tabs = { { Text = "Video", Icon = "videocam" }, { Text = "Photos" }, { Text = "Audio", Badge = 3 } }, Parent = screen })
	check(tabs.Instance.Size.Y.Offset == 64, "primary tabs with icon and label are 64 px")
	local changed = nil
	tabs.Changed:Connect(function(i) changed = i end)
	tabs._entries[2].Tab.Activated:Fire()
	check(changed == 2 and tabs:GetSelected() == 2, "Tabs selection")
	tabs:SetBadge(2, true)
	check(tabs._entries[2].Badge ~= nil, "Tabs:SetBadge")
	local secondary = MD3.Tabs.new({ Tabs = { { Text = "A" }, { Text = "B" } }, Variant = "Secondary", Scrollable = true, Parent = screen })
	check(secondary.Instance.Size.Y.Offset == 48 and secondary._indicator.Size.Y.Offset == 2, "secondary tabs")
	tabs:Destroy()
	secondary:Destroy()
end

do -- Segmented button
	local seg = MD3.SegmentedButton.new({ Segments = { { Text = "Day" }, { Text = "Week" }, { Text = "Month" } }, Parent = screen })
	check(seg:GetSelected() == 1, "single select starts on the first segment")
	seg._entries[2].Segment.Activated:Fire()
	check(seg:GetSelected() == 2 and seg._entries[2].Check.Visible and not seg._entries[1].Check.Visible, "single select moves")
	seg._entries[2].Segment.Activated:Fire()
	check(seg:GetSelected() == 2, "single select keeps one selected")
	local multi = MD3.SegmentedButton.new({ Segments = { { Text = "A" }, { Text = "B" } }, Multi = true, Parent = screen })
	multi._entries[1].Segment.Activated:Fire()
	multi._entries[2].Segment.Activated:Fire()
	local selected = multi:GetSelected()
	check(#selected == 2 and selected[1] == 1, "multi select")
	seg:Destroy()
	multi:Destroy()
end

do -- Buttons: Expressive sizes, toggles; button groups; split button
	local big = MD3.Button.new({ Text = "Go", Size = "Large", Parent = screen })
	check(big.Instance.Size.Y.Offset == 96, "Button Size = Large is 96 px")
	big:Destroy()
	local toggle = MD3.Button.new({ Text = "Fav", Toggle = true, Size = "Small", Parent = screen })
	poke(toggle.Instance)
	check(toggle:GetSelected(), "a toggle button flips on a tap")
	toggle:Destroy()

	local group = MD3.ButtonGroup.new({ Buttons = { { Text = "A" }, { Text = "B" }, { Text = "C" } }, Selection = "Single", Selected = 1, Parent = screen })
	group:GetButton(2).Instance.Activated:Fire()
	check(group:GetSelected() == 2 and group:GetButton(2):GetSelected() and not group:GetButton(1):GetSelected(), "standard group single selection")
	group:Destroy()

	local connected = MD3.ButtonGroup.new({ Buttons = { { Text = "A" }, { Text = "B" }, { Text = "C" } }, Connected = true, Selection = "Multi", Parent = screen })
	local middle = connected:GetButton(2)
	check(middle._sided.StartCorner.CornerRadius.Offset == 8 and middle._sided.EndCorner.CornerRadius.Offset == 8, "connected inner corners")
	middle.Instance.Activated:Fire()
	check(connected:GetSelected()[1] == 2 and middle._sided.StartCorner.CornerRadius.Scale == 0.5, "a selected connected button rounds fully")
	connected:Destroy()

	local split = MD3.SplitButton.new({ Text = "Save", Items = { { Text = "Save as" } }, Parent = screen })
	local ran = false
	split.Activated:Connect(function() ran = true end)
	split._leading.Instance.Activated:Fire()
	check(ran, "split button main action")
	split._trailing.Instance.Activated:Fire()
	check(split.Menu.IsOpen and split._trailing._sided.StartCorner.CornerRadius.Scale == 0.5, "the chevron opens the menu and rounds off")
	split.Menu:Close()
	check(split._trailing._sided.StartCorner.CornerRadius.Offset == 4, "closing the menu restores the inner corner")
	split:Destroy()
end

do -- FAB menu, toolbars, loading indicator
	local fabMenu = MD3.FABMenu.new({ Items = { { Text = "Chat", Icon = "chat" }, { Text = "Call" } }, Parent = screen })
	fabMenu._fab.Activated:Fire()
	check(fabMenu.IsOpen and fabMenu._entries[1].Holder.Visible, "FAB menu opens")
	local picked = nil
	fabMenu.Selected:Connect(function(item) picked = item.Text end)
	fabMenu._entries[2].Button.Activated:Fire()
	check(picked == "Call" and not fabMenu.IsOpen, "choosing a FAB menu item closes it")
	fabMenu:Destroy()

	local bar = MD3.Toolbar.new({ Items = { { Icon = "format_bold", Toggle = true }, { Icon = "undo" } }, FAB = { Icon = "add" }, Color = "Vibrant", Parent = screen })
	bar._entries[1].Button.Activated:Fire()
	check(bar:GetSelected(1) and not bar:GetSelected(2), "toolbar toggle item")
	check(bar._fab ~= nil, "floating toolbar FAB")
	bar:Destroy()
	local docked = MD3.Toolbar.new({ Type = "Docked", Items = { { Icon = "home" } }, Parent = screen })
	check(docked.Instance.Size.Y.Offset == 64, "docked toolbar height")
	docked:Destroy()

	local spinner = MD3.LoadingIndicator.new({ Contained = true, Parent = screen })
	check(spinner.Running and spinner.Instance.Visible, "loading indicator starts")
	spinner:Stop()
	check(not spinner.Running and not spinner.Instance.Visible, "loading indicator stops")
	spinner:Destroy()
end

do -- Navigation rail and drawer
	local rail = MD3.NavigationRail.new({ Items = { { Icon = "inbox", Label = "Inbox", Badge = 3 }, { Icon = "send", Label = "Sent" } }, FAB = { Icon = "edit", Text = "Compose" }, Parent = screen })
	check(rail.Instance.Size.X.Offset == 96, "collapsed rail width")
	rail._entries[2].Button.Activated:Fire()
	check(rail:GetSelected() == 2, "rail selection")
	rail._menuButton.Activated:Fire()
	check(rail.Instance.Size.X.Offset == 220 and rail._fabLabel.Visible, "the menu button expands the rail")
	rail:Destroy()

	local drawer = MD3.NavigationDrawer.new({
		Title = "Mail",
		Items = { { Label = "Inbox", Icon = "inbox", Badge = "24" }, { Divider = true }, { Header = "Labels" }, { Label = "Family" } },
		Parent = screen,
	})
	drawer:Open()
	check(drawer.IsOpen and drawer.Instance.Visible, "drawer opens")
	local changedTo = nil
	drawer.Changed:Connect(function(index) changedTo = index end)
	drawer._entries[4].Button.Activated:Fire()
	check(changedTo == 4 and not drawer.IsOpen, "choosing a destination closes a modal drawer")
	drawer:Destroy()
end

do -- Sheets
	local bottom = MD3.BottomSheet.new({ Parent = screen })
	local label = Instance.new("TextLabel")
	label.Parent = bottom.Content
	bottom:Show()
	check(bottom.IsOpen and bottom._sheet.AnchorPoint == Vector2.new(0.5, 1), "bottom sheet slides up")
	local dismissed = false
	bottom.Dismissed:Connect(function() dismissed = true end)
	bottom._scrim.Activated:Fire()
	check(dismissed and not bottom.IsOpen, "a tap on the scrim dismisses the bottom sheet")
	bottom:Destroy()

	local side = MD3.SideSheet.new({ Title = "Filters", Back = true, Actions = { { Text = "Apply" }, { Text = "Cancel" } }, Parent = screen })
	side:Show()
	check(side.IsOpen and side._sheet.AnchorPoint == Vector2.new(1, 0), "side sheet slides in")
	check(#side._buttons == 2 and #side._headerButtons == 2, "side sheet header and actions")
	side._buttons[1].Instance.Activated:Fire()
	check(not side.IsOpen, "an action closes a modal side sheet")
	side:Destroy()
end

do -- Search
	local search = MD3.Search.new({ Suggestions = { "Alice", "Bob", "alfred" }, Parent = screen })
	check(#search:_matches("al") == 2 and #search:_matches("") == 3, "search filters suggestions case-insensitively")
	search._box.Focused:Fire()
	check(search.IsViewOpen and #search._rows == 3, "focusing shows the suggestions")
	local chosen = nil
	search.SuggestionChosen:Connect(function(text) chosen = text end)
	search._rows[2].Button.Activated:Fire()
	check(chosen == "Bob" and search:GetText() == "Bob" and not search.IsViewOpen, "choosing a suggestion fills the bar")
	local submitted = nil
	search.Submitted:Connect(function(text) submitted = text end)
	search._box.FocusLost:Fire(true)
	check(submitted == "Bob", "Enter submits")
	search:Destroy()
end

do -- Date picker
	check(MD3.DatePicker.DaysInMonth(2024, 2) == 29 and MD3.DatePicker.DaysInMonth(2026, 2) == 28, "leap years")
	check(MD3.DatePicker.Weekday(2026, 11, 30) == 1, "2026-11-30 is a Monday")
	local picker = MD3.DatePicker.new({ Value = { Year = 2026, Month = 11, Day = 30 }, Parent = screen })
	picker:Show()
	-- November 2026 starts on a Sunday: day N sits in cell N.
	local cell = picker._cells[15]
	check(cell.Date and cell.Date.Day == 15 and cell.Day.Text == "15", "calendar grid")
	check(picker._cells[1].Day.Text == "1" and picker._cells[31].Day.Text == "", "month bounds")
	check(picker._headline.Text == "Mon, Nov 30", "headline shows the chosen date")
	cell.Day.Activated:Fire()
	local confirmed = nil
	picker.Confirmed:Connect(function(date) confirmed = date end)
	picker._buttons[2].Instance.Activated:Fire()
	check(confirmed and confirmed.Day == 15 and not picker.IsOpen, "OK confirms the picked day")
	picker:_shiftMonth(2)
	check(picker._month == 1 and picker._year == 2027, "month navigation wraps the year")
	picker:Destroy()

	local range = MD3.DatePicker.new({ Range = true, Value = 0, Parent = screen })
	range:SetValue({ Year = 2026, Month = 11, Day = 2 }, { Year = 2026, Month = 11, Day = 5 })
	check(range._cells[4].Band.Visible and range._cells[3].Band.Visible, "the range band covers the days between")
	range:Destroy()
end

do -- Time picker
	local picker = MD3.TimePicker.new({ Hour = 15, Minute = 7, Parent = screen })
	picker:Show()
	check(picker._hourBox.Box.Text == "3" and picker._minuteBox.Box.Text == "07", "12-hour display")
	check(picker._pm.BackgroundTransparency == 0 and picker._am.BackgroundTransparency == 1, "PM selected")
	picker._am.Activated:Fire()
	check(picker:GetTime() == 3, "AM moves the hour back 12")
	picker:_commitInput("Minute", "45")
	local h, m = picker:GetTime()
	check(h == 3 and m == 45, "typed minutes")
	picker:SetMode("Input")
	check(not picker._dial.Visible and picker._hourBox.Input.Visible, "input mode hides the dial")
	local got = nil
	picker.Confirmed:Connect(function(hour, minute) got = { hour, minute } end)
	picker._buttons[2].Instance.Activated:Fire()
	check(got and got[1] == 3 and got[2] == 45, "OK confirms the time")
	picker:Destroy()
	local clock24 = MD3.TimePicker.new({ Hour = 0, Minute = 0, Is24Hour = true, Parent = screen })
	check(clock24._hourBox.Box.Text == "00" and #clock24._labels == 24, "24-hour dial")
	clock24:Destroy()
end

do -- Carousel
	local carousel = MD3.Carousel.new({ Items = { { Image = "rbxassetid://1", Label = "A" }, { Image = "rbxassetid://2" }, { Image = "rbxassetid://3" } }, Parent = screen })
	check(carousel._keylines ~= nil and #carousel._entries == 3, "carousel keylines")
	carousel._scroller.CanvasPosition = Vector2.new(20, 0)
	check(carousel._entries[1].Image.Position.X.Offset ~= nil, "carousel repositions on scroll")
	local opened = nil
	carousel.Activated:Connect(function(index) opened = index end)
	carousel._entries[3].Image.Activated:Fire()
	check(opened == 3, "carousel item activation")
	carousel:Destroy()
	local strip = MD3.Carousel.new({ Layout = "Uncontained", Items = { { Image = "rbxassetid://1" } }, Parent = screen })
	check(strip._entries[1].Image.Size.X.Offset == 180, "uncontained items keep their width")
	strip:Destroy()
end


do -- Wavy progress indicators (M3 Expressive)
	local heartbeat = game:GetService("RunService").Heartbeat
	local function strokes(indicator)
		local visible = 0
		for _, child in indicator.Instance:GetChildren() do
			if child.Name == "Stroke" and child.Visible then
				visible += 1
			end
		end
		return visible
	end
	local linear = MD3.ProgressIndicator.Linear({ Wavy = true, Value = 0.5, Parent = screen })
	check(linear.Instance.Size.Y.Offset == 10, "wavy linear: thickness 4 + 2 x amplitude 3")
	-- 100 px wide in the mock: a wave over 0-50, a gap, the track, the stop dot.
	check(strokes(linear) > 5, "the wave should be drawn from several segments")
	local before = {}
	for _, child in linear.Instance:GetChildren() do
		if child.Name == "Stroke" then
			before[child] = child.Position
		end
	end
	heartbeat:Fire(1 / 60)
	local moved = false
	for child, position in before do
		if child.Position ~= position then
			moved = true
		end
	end
	check(moved, "the wave should travel every frame")
	linear:SetValue(1, true)
	check(linear:GetValue() == 1, "wavy SetValue")
	linear:SetValue(0, true)
	check(strokes(linear) == 2, "at 0% only the full track and its stop dot are left")
	linear:SetIndeterminate(true)
	heartbeat:Fire(0.5)
	check(strokes(linear) >= 2, "indeterminate wavy linear sweeps a wave")
	linear:Destroy()

	-- Colors, fading, flattening (what a HUD health / media bar needs).
	local function allStrokes(indicator)
		local list = {}
		for _, d in indicator.Instance:GetDescendants() do
			if d.Name == "Stroke" and d.Visible then
				table.insert(list, d)
			end
		end
		return list
	end
	local red, grey = Color3.fromRGB(255, 0, 0), Color3.fromRGB(60, 60, 60)
	local custom = MD3.ProgressIndicator.Linear({ Wavy = true, Value = 0.5, Color = red, TrackColor = grey, ZIndex = 6, Parent = screen })
	local reds, greys = 0, 0
	for _, stroke in allStrokes(custom) do
		if stroke.BackgroundColor3 == red then reds += 1 elseif stroke.BackgroundColor3 == grey then greys += 1 end
		check(stroke.ZIndex >= 7, "wavy ZIndex: strokes draw above the indicator's ZIndex")
	end
	check(reds > 5 and greys == 1, "wavy Color / TrackColor (wave + stop dot red, track grey)")
	custom:SetColors("Tertiary", nil)
	local tertiary = 0
	for _, stroke in allStrokes(custom) do
		if stroke.BackgroundColor3 == MD3.Theme.Default().Colors.Tertiary then tertiary += 1 end
	end
	check(tertiary > 5, "wavy SetColors takes theme role names")

	custom:SetTransparency(0.4)
	local layer = custom.Instance:FindFirstChild("Fade")
	check(layer and layer.ClassName == "CanvasGroup" and layer.GroupTransparency == 0.4, "wavy SetTransparency fades one CanvasGroup")
	local inLayer = true
	for _, stroke in allStrokes(custom) do
		inLayer = inLayer and stroke.Parent == layer and stroke.BackgroundTransparency == 0
	end
	check(inLayer and #allStrokes(custom) > 5, "faded strokes live in the layer and stay solid (no darker joints)")
	custom:SetTransparency(0)
	local backOnRoot = true
	for _, stroke in allStrokes(custom) do
		backOnRoot = backOnRoot and stroke.Parent == custom.Instance
	end
	check(backOnRoot and custom:GetTransparency() == 0, "at transparency 0 the strokes leave the CanvasGroup (crisp)")
	custom:SetTransparency(0.7)
	check(layer.GroupTransparency == 0.7 and allStrokes(custom)[1].Parent == layer, "fading again reuses the layer")

	local function flat(indicator)
		for _, stroke in allStrokes(indicator) do
			if math.abs(stroke.Rotation) > 0.01 then
				return false
			end
		end
		return true
	end
	local paused = MD3.ProgressIndicator.Linear({ Wavy = true, Value = 0.5, Waving = false, Parent = screen })
	check(flat(paused), "Waving = false draws a straight line")
	local still = {}
	for _, stroke in allStrokes(paused) do still[stroke] = stroke.Position end
	heartbeat:Fire(1 / 60)
	local unmoved = true
	for stroke, position in still do unmoved = unmoved and stroke.Position == position end
	check(unmoved, "a flat wave doesn't travel")
	paused:SetWaving(true)
	for _ = 1, 30 do heartbeat:Fire(1 / 60) end
	check(not flat(paused), "SetWaving(true) brings the wave back")
	paused:SetWaving(false)
	for _ = 1, 90 do heartbeat:Fire(1 / 60) end
	check(flat(paused), "SetWaving(false) flattens it again")
	paused:SetValue(0.8, true)
	check(flat(paused) and #allStrokes(paused) > 5, "a flat indicator still redraws on SetValue")
	custom:Destroy()
	paused:Destroy()

	local circular = MD3.ProgressIndicator.Circular({ Wavy = true, Value = 0.3, Parent = screen })
	check(circular.Instance.Size == UDim2.fromOffset(48, 48), "wavy circular is 48 px")
	check(strokes(circular) > 10, "the wavy ring should be drawn")
	local spinner = MD3.ProgressIndicator.Circular({ Wavy = true, Indeterminate = true, Thickness = 8, Parent = screen })
	check(spinner.Instance.Size == UDim2.fromOffset(52, 52), "thick wavy circular is 52 px")
	heartbeat:Fire(0.3)
	check(strokes(spinner) > 3, "indeterminate wavy circular spins an arc")
	circular:Destroy()
	spinner:Destroy()

	-- Flat indicators are unchanged.
	check(MD3.ProgressIndicator.Linear({ Value = 0.5 }).Instance.Name == "MD3LinearProgress", "flat linear unchanged")
end

do -- Color picker
	local changed = nil
	local picker = MD3.ColorPicker.new({ Value = Color3.fromHex("#FF0000"), Transparency = 0.25, Swatches = true, Parent = screen })
	picker.Changed:Connect(function(color, transparency) changed = { color, transparency } end)
	check(picker._hex.Text == "#FF0000", "hex field shows the color")
	check(picker._alphaBar ~= nil and picker._rgb.Text:find("Opacity 75%%") ~= nil, "opacity bar and readout")
	check(#picker._swatches == #MD3.ColorPicker.DefaultSwatches, "default swatches")

	-- Drag on the square: the mock square is 100 x 40 at (0, 0).
	picker._sv.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(100, 0, 0) })
	local h, s, v = picker.Value:ToHSV()
	check(changed and math.abs(s - 1) < 1e-6 and math.abs(v - 1) < 1e-6 and h == 0, "top-right of the square: full saturation and value")
	game:GetService("UserInputService").InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(0, 0, 0) })

	picker._hex.Text = "00ff00"
	picker._hex.FocusLost:Fire(true)
	check(picker.Value == Color3.fromHex("#00FF00") and changed[1] == picker.Value, "typing a hex sets the color")
	picker._swatches[6].Button.Activated:Fire()
	check(picker.Value:ToHex() == "2196f3" and picker._swatches[6].Ring.Thickness == 3, "a swatch sets the color and shows as selected")
	picker:SetValue("#123456", 0.5)
	check(picker.Value:ToHex() == "123456" and picker.Transparency == 0.5, "SetValue with hex and transparency")
	picker:Destroy()

	local dialog = MD3.ColorPicker.new({ Variant = "Dialog", Value = Color3.new(1, 1, 1), Parent = screen })
	dialog:Show()
	check(dialog.IsOpen and dialog.Instance.Visible, "color picker dialog opens")
	dialog:SetValue(Color3.new(0, 0, 0))
	dialog._buttons[1].Instance.Activated:Fire() -- Cancel
	check(not dialog.IsOpen and dialog.Value == Color3.new(1, 1, 1), "Cancel restores the color it opened with")
	local confirmed = nil
	dialog.Confirmed:Connect(function(color) confirmed = color end)
	dialog:Show()
	dialog:SetValue(Color3.new(0, 0, 0))
	dialog._buttons[2].Instance.Activated:Fire() -- OK
	check(confirmed == Color3.new(0, 0, 0) and not dialog.IsOpen, "OK confirms")
	dialog:Destroy()
end


do -- M3 Expressive: icon button sizes / widths / shapes
	local big = MD3.IconButton.new({ Icon = "settings", Size = "Large", Parent = screen })
	check(big.Instance.Size == UDim2.fromOffset(32 + 2 * 32, 96), "Large icon button: 96 tall, 32 px icon + 32 px padding each side")
	check(big._icon.ClassName == "TextLabel", "an icon name should become a glyph")
	check(MD3.IconButton.new({ Icon = "add", Size = "Large", Width = "Wide" }).Instance.Size.X.Offset == 32 + 2 * 48, "Wide icon button")
	check(MD3.IconButton.new({ Icon = "add", Size = "XSmall", Width = "Narrow" }).Instance.Size == UDim2.fromOffset(20 + 8, 32), "Narrow XSmall icon button")
	local toggle = MD3.IconButton.new({ Icon = "favorite", Variant = "Filled", Toggleable = true, Parent = screen })
	local c = MD3.Theme.Default().Colors
	check(toggle.Instance.BackgroundColor3 == c.SurfaceContainer, "an unselected filled toggle is surface-container")
	toggle.Instance.InputBegan:Fire(click)
	check(toggle._corner.CornerRadius.Offset == 8, "pressing morphs the corners")
	toggle.Instance.InputEnded:Fire(click)
	toggle.Instance.Activated:Fire()
	check(toggle:GetSelected() and toggle._corner.CornerRadius.Offset == 12 and toggle._corner.CornerRadius.Scale == 0 and toggle.Instance.BackgroundColor3 == c.Primary,
		"a selected round toggle turns square and primary")
	local square = MD3.IconButton.new({ Icon = "edit", Shape = "Square", Toggleable = true, Selected = true })
	check(square._corner.CornerRadius == MD3.Shape.Full, "a selected square toggle turns round")
	big:Destroy()
	toggle:Destroy()
end

do -- M3 Expressive: FAB and extended FAB sizes
	local medium = MD3.FAB.new({ Icon = "edit", Size = "Medium", Parent = screen })
	check(medium.Instance.Size == UDim2.fromOffset(80, 80) and medium._icon.Size == UDim2.fromOffset(28, 28), "Medium FAB is 80 px with a 28 px icon")
	local large = MD3.FAB.new({ Icon = "edit", Text = "Compose", Extended = true, Size = "Large", Color = "Tertiary", Parent = screen })
	check(large.Instance.Size.Y.Offset == 96 and large._label.TextSize == MD3.Typography.Scale.HeadlineSmall.size, "Large extended FAB: 96 px, headline-small label")
	check(large.Instance.BackgroundColor3 == MD3.Theme.Default().Colors.Tertiary, "FAB Color = Tertiary")
	local classic = MD3.FAB.new({ Icon = "edit", Text = "Go", Extended = true })
	check(classic.Instance.Size.Y.Offset == 56 and classic._label.TextSize == MD3.Typography.Scale.LabelLarge.size, "an extended FAB without a size stays classic")
	medium:Destroy()
	large:Destroy()
end

do -- M3 Expressive: navigation bar items
	local destinations = { { Icon = "home", Label = "Home" }, { Icon = "search", Label = "Search", Badge = 2 }, { Icon = "person", Label = "Me" } }
	local classic = MD3.NavigationBar.new({ Destinations = destinations, Parent = screen })
	check(classic.Instance.Size.Y.Offset == 80, "the classic navigation bar is 80 px")
	local vertical = MD3.NavigationBar.new({ Destinations = destinations, Expressive = true, Parent = screen })
	check(vertical.Instance.Size.Y.Offset == 64 and vertical._items[1].indicator.Size == UDim2.fromOffset(56, 32), "Expressive bar: 64 px, 56 x 32 indicator")
	check(vertical._items[1].label.TextColor3 == MD3.Theme.Default().Colors.Secondary, "Expressive active label is secondary")
	check(vertical._items[2].badge ~= nil, "destination badge")
	local horizontal = MD3.NavigationBar.new({ Destinations = destinations, Layout = "Horizontal", Parent = screen })
	local item = horizontal._items[1]
	check(horizontal.Instance.Size.Y.Offset == 64 and item.indicator.Size.Y.Offset == 40 and item.label.Parent.Parent == item.indicator,
		"horizontal items: icon and label inside a 40 px pill")
	horizontal._items[3].button.Activated:Fire()
	check(horizontal:GetSelected() == 3 and horizontal._items[3].indicator.BackgroundTransparency == 0, "horizontal selection")
	horizontal:SetBadge(1, true)
	check(horizontal._items[1].badge ~= nil, "NavigationBar:SetBadge")
	classic:Destroy()
	vertical:Destroy()
	horizontal:Destroy()
end

do -- M3 Expressive: slider sizes
	local slider = MD3.Slider.new({ Min = 0, Max = 100, Value = 50, Size = "Large", Icon = "volume_up", Parent = screen })
	check(slider.Instance.Size.Y.Offset == 68 and slider._activeTrack.Size.Y.Offset == 56, "Large slider: 68 px handle, 56 px track")
	-- At 50%: the handle centered, a 6 px gap and half the handle's width either side.
	check(slider._handle.Position == UDim2.new(0.5, 0, 0.5, 0), "handle at the middle")
	check(slider._activeTrack.Size == UDim2.new(0.5, -8, 0, 56) and slider._inactiveTrack.Position == UDim2.new(0.5, 8, 0.5, 0), "tracks stop 6 px short of the handle")
	check(slider._activeSided.StartCorner.CornerRadius.Offset == 16 and slider._activeSided.EndCorner.CornerRadius.Offset == 2, "active track: 16 px outer corner, 2 px inner")
	check(slider._icon ~= nil and slider._stop.Visible, "track icon and stop dot")
	slider._trackHitArea.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(100, 0, 0) })
	check(slider:GetValue() == 100 and slider._valueLabel.Visible and slider._valueLabel.Text == "100", "dragging shows the value")
	game:GetService("UserInputService").InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(0, 0, 0) })
	check(not slider._valueLabel.Visible, "the value hides after the drag")
	for _ = 1, 120 do
		game:GetService("RunService").Heartbeat:Fire(1 / 60)
	end
	check(slider._handle.Position == UDim2.new(1, -2, 0.5, 0) and not slider._inactiveTrack.Visible, "at 100% the handle springs to the end")
	check(MD3.Slider.new({ Size = "XLarge" }).Instance.Size.Y.Offset == 108, "XLarge slider")
	slider:Destroy()
end

do -- M3 Expressive: flexible app bars
	local scroller = Instance.new("ScrollingFrame")
	scroller.CanvasPosition = Vector2.new(0, 0)
	local bar = MD3.TopAppBar.new({ Title = "Inbox", Subtitle = "3 unread", Variant = "MediumFlexible", NavigationIcon = "menu", Actions = { { Icon = "search" } }, Parent = screen })
	check(bar.Instance.Size.Y.Offset == 136, "medium flexible with a subtitle: 136 px")
	check(bar._bigTitle.TextSize == MD3.Typography.Scale.HeadlineMedium.size, "medium flexible title is headline-medium")
	bar:BindScroll(scroller)
	check(bar._title.TextTransparency == 1 and bar._bigTitle.TextTransparency == 0, "expanded: only the big title shows")
	scroller.CanvasPosition = Vector2.new(0, 36)
	check(bar.Instance.Size.Y.Offset == 100, "half the collapse distance: halfway down to 64 px")
	scroller.CanvasPosition = Vector2.new(0, 500)
	check(bar.Instance.Size.Y.Offset == 64 and bar._bigTitle.TextTransparency == 1 and bar._title.TextTransparency == 0, "collapsed into the small bar")
	check(bar.Instance.BackgroundColor3 == MD3.Theme.Default().Colors.SurfaceContainer, "scrolled content tints the bar")
	scroller.CanvasPosition = Vector2.new(0, 0)
	check(bar.Instance.BackgroundColor3 == MD3.Theme.Default().Colors.Surface, "back at the top: surface again")
	bar:Destroy()
	check(MD3.TopAppBar.new({ Title = "Big", Variant = "LargeFlexible" }).Instance.Size.Y.Offset == 120, "large flexible: 120 px")
	local centered = MD3.TopAppBar.new({ Title = "Center", Variant = "CenterAligned", NavigationIcon = "arrow_back" })
	check(centered._title.TextXAlignment == Enum.TextXAlignment.Center, "center-aligned title")
	local search = MD3.TopAppBar.new({ Variant = "Search", Placeholder = "Search mail", Suggestions = { "a" }, NavigationIcon = "menu", Parent = screen })
	check(search.Search ~= nil and search.Search._box.PlaceholderText == "Search mail", "search app bar")
	search:Destroy()
end

-- Live theming with everything above still alive
local theme = MD3.Theme.Default()
theme:Toggle()
check(theme.Mode == "Dark", "Theme did not toggle")
theme:SetSeedColor(Color3.fromHex("#006C51"))
theme:Toggle()

-- Icons: Roblox BuilderIcons until a font is set (or plain characters with
-- BuilderIcons off), real Material codepoint after
local probe = Instance.new("TextLabel")
MD3.Icons.Apply(probe, "settings")
check(probe.Text == "gear" and probe.FontFace == MD3.Icons.BuilderFont, "BuilderIcons fallback wrong")
MD3.Icons.Apply(probe, "builder:sword")
check(probe.Text == "sword", "builder: prefix not honored")
MD3.Icons.SetBuilderIconsEnabled(false)
check(MD3.Icons.Glyph("check") == "\u{2713}", "Icons plain fallback glyph wrong")
check(not MD3.Icons.CanRender("settings"), "CanRender should be false without any icon font")
MD3.Icons.SetBuilderIconsEnabled(true)
MD3.Icons.SetFont(Font.new("rbxassetid://0"))
check(MD3.Icons.Glyph("check") == utf8.char(0xe5ca), "Icons codepoint wrong")

--== Executor layer ==--
local Env = MD3.Env
check(Env.IsExecutor and Env.Name == "MockExecutor", "Env did not detect the executor")
check(Env.CanUseFiles and Env.CanUseCustomAssets, "Env did not detect file functions")
Env.MakeFolder("A/B/C")
check(isfolder("A") and isfolder("A/B") and isfolder("A/B/C"), "Env.MakeFolder is not recursive")
check(Env.GetGuiParent() == game:GetService("Players").LocalPlayer.PlayerGui, "Env.GetGuiParent fallback wrong")
check(#Env.RandomName() == 12, "Env.RandomName length")

local font = MD3.IconFont.Load("MD3")
check(font ~= nil and files["MD3/MaterialIconsOutlined-Regular.ttf"] ~= nil, "IconFont should default to Outlined")
check(httpRequests[#httpRequests]:find("engnyg/Material%-Design%-3%-Roblox%-lua%-ui/main/assets/fonts/") ~= nil, "Outlined font should come from this repo")
check(MD3.Icons.GetFont() == font, "IconFont.Load did not set the icon font")
local round = MD3.IconFont.Load("MD3", "Round")
check(round ~= nil and round ~= font and files["MD3/MaterialIconsRound-Regular.ttf"] ~= nil, "IconFont Round style")
local sharp = MD3.IconFont.Load("MD3", "Sharp")
check(sharp ~= nil and files["MD3/MaterialIcons-Regular.ttf"] ~= nil and files["MD3/MaterialIconsSharp-Regular.ttf"] == nil, "IconFont did not fall back to Filled")
check(select(2, MD3.IconFont.Load("MD3", "Nope")) ~= nil, "unknown icon style should report an error")
-- Switching styles redraws icons that already exist
local existing = Instance.new("TextLabel")
existing.Parent = screen
MD3.Icons.Apply(existing, "settings")
check(existing.FontFace == MD3.Icons.GetFont() and existing.Text == utf8.char(0xe8b8), "icon not drawn with the current style")
MD3.IconFont.Load("MD3", "Round")
check(existing.FontFace == round and MD3.IconFont.CurrentStyle == "Round", "existing icon did not follow the style switch")
MD3.IconFont.Load("MD3", "Outlined")
check(existing.FontFace == font and MD3.IconFont.CurrentStyle == "Outlined", "existing icon did not follow the second switch")
-- With no icon font at all, it falls back to its own font (not a stale icon font)
local ownFont = MD3.Typography.Scale.BodyMedium.font
local plain = Instance.new("TextLabel")
plain.FontFace = ownFont
plain.Parent = screen
MD3.Icons.Apply(plain, "check")
MD3.Icons.SetBuilderIconsEnabled(false)
MD3.Icons.SetFont(nil)
check(plain.Text == "\u{2713}" and plain.FontFace == ownFont, "plain fallback did not restore the label's own font")
MD3.IconFont.Load("MD3", "Outlined")
MD3.Icons.SetBuilderIconsEnabled(true)
check(existing.FontFace == font, "existing icon did not return to the Material font")

-- Without any icon source, Material names draw nothing rather than a bare
-- Private Use Area character (which Windows renders as e.g. Chinese text)
MD3.Icons.SetFont(nil)
MD3.Icons.SetBuilderIconsEnabled(false)
check(MD3.Icons.Glyph("settings") == "" and not MD3.Icons.CanRender("settings"), "bare PUA codepoint emitted without a font")
MD3.Icons.SetBuilderIconsEnabled(true)
MD3.IconFont.Load("MD3", "Outlined")

-- Icon images (sprite sheets) loaded NeverLose-style, taking priority over the font
local IconImages = MD3.IconImages
local sheetLabel = Instance.new("TextLabel")
sheetLabel.TextSize = 20
sheetLabel.Parent = screen
MD3.Icons.Apply(sheetLabel, "home", true)
check(IconImages.Load("Filled") == true and IconImages.CurrentStyle == "Filled", "IconImages.Load failed")
check(files["MD3/assets/MaterialIcons2-Filled-0.png"] ~= nil, "icon sheet not saved to the workspace")
local sheetSprite = sheetLabel:FindFirstChild("MD3Icon")
check(sheetSprite and sheetSprite.Visible and sheetLabel.Text == "", "existing icon did not switch to the sprite sheet")
check(sheetSprite.Image == "rbxasset://custom/MD3/assets/MaterialIcons2-Filled-0.png", `sprite image wrong: {sheetSprite.Image}`)
local homeIndex = MD3.IconSheet.Index.home
check(homeIndex < MD3.IconSheet.PerPage, "the library's own icons should be on page 0")
check(sheetSprite.ImageRectOffset.X == (homeIndex % 14) * 72 + 4 and sheetSprite.ImageRectOffset.Y == math.floor(homeIndex / 14) * 72 + 4, "sprite cell offset wrong")
sheetLabel.TextColor3 = Color3.new(1, 0, 0)
check(sheetSprite.ImageColor3 == Color3.new(1, 0, 0), "sprite did not follow the label color")
check(IconImages.Load("Sharp") == false and IconImages.CurrentStyle == "Filled", "a broken sheet download should keep the previous style")
check(files["MD3/assets/MaterialIcons2-Sharp-0.png"] == nil, "a non-PNG download was left on disk")
MOCK_ASSET_STATUS = Enum.AssetFetchStatus.Failure
check(IconImages.Load("Round") == false and IconImages.CurrentStyle == "Filled", "an image Roblox can't load should be rejected")
MOCK_ASSET_STATUS = nil
check(select(2, IconImages.Load("Nope")) ~= nil, "unknown sheet style should report an error")
IconImages.Unload()
check(not sheetSprite.Visible and sheetLabel.Text ~= "", "Unload did not return to glyphs")

do -- The whole icon set, on pages that load the first time they're needed
	local Icons, Sheet = MD3.Icons, MD3.IconSheet
	check(Sheet.Count > 4000 and Sheet.Pages > 1, `expected the full icon set, got {Sheet.Count} glyphs`)
	check(Icons.Has("discord") and Icons.Has("robot_2") and Icons.Has("brightness_dark"), "legacy, Symbols-only and alias names should all be known")
	check(not Icons.Has("not_an_icon") and not Icons.Has(nil :: any), "Has accepted an unknown name")
	check(Sheet.Codepoints.home == 0xe88a and Sheet.Codepoints.robot_2 == nil, "font codepoints should cover Material Icons names only")
	local arrows = Icons.Search("ARROW")
	check(#arrows > 50 and table.find(arrows, "arrow_back") ~= nil and #Icons.Search("") >= Sheet.Count, "Search failed")
	check(Sheet.Index.brightness_dark == Sheet.Index.brightness_4, "aliases should share a cell")

	-- first name on page 3 / 9 (Sheet.Index is name -> cell)
	local function nameOn(page)
		for name, cell in Sheet.Index do
			if cell // Sheet.PerPage == page and cell % Sheet.PerPage == 20 then
				return name
			end
		end
		error(`no icon on page {page}`)
	end
	local farName, brokenName = nameOn(3), nameOn(9)

	check(IconImages.Load("Filled") == true, "IconImages.Load failed")
	local requests = #httpRequests
	local far = Instance.new("TextLabel")
	far.Parent = screen
	Icons.Apply(far, farName, true)
	local farSprite = far:FindFirstChild("MD3Icon")
	check(farSprite and farSprite.Visible and farSprite.Image == "rbxasset://custom/MD3/assets/MaterialIcons2-Filled-3.png", "an icon on another page should load that page")
	check(farSprite.ImageRectOffset.X == (20 % 14) * 72 + 4 and farSprite.ImageRectOffset.Y == (20 // 14) * 72 + 4, "page-local cell offset wrong")
	check(#httpRequests == requests + 1 and httpRequests[#httpRequests]:find("/icons/Filled/3.png", 1, true), "page 3 should be fetched once")
	local sibling = Instance.new("TextLabel")
	sibling.Parent = screen
	Icons.Apply(sibling, nameOn(3), true)
	check(#httpRequests == requests + 1, "a page should not be fetched twice")

	-- A page that can't be downloaded: the icon falls back, the page isn't retried
	local broken = Instance.new("TextLabel")
	broken.Parent = screen
	Icons.Apply(broken, brokenName, true)
	local brokenSprite = broken:FindFirstChild("MD3Icon")
	check(not (brokenSprite and brokenSprite.Visible), "an icon on a failed page should not show a sprite")
	check(not Icons.CanRender(brokenName) or Icons.Resolve(brokenName) ~= "", "CanRender should not count a failed page")
	requests = #httpRequests
	Icons.Apply(broken, brokenName, true)
	check(#httpRequests == requests, "a failed page should not be retried on every draw")

	for _, label in { far, sibling, broken } do
		label:Destroy()
	end

	-- Pages that load slowly: fallback first, the sprite once the page arrives
	local pending = {}
	local function slowLoader(page)
		table.insert(pending, { page = page, thread = coroutine.running() })
		return coroutine.yield()
	end
	Icons.SetSheet("rbxasset://page0", slowLoader)
	local slow = Instance.new("TextLabel")
	slow.Parent = screen
	Icons.Apply(slow, farName, true)
	local slowSprite = slow:FindFirstChild("MD3Icon")
	check(#pending == 1 and pending[1].page == 3, "the loader should be asked for page 3")
	check(not (slowSprite and slowSprite.Visible) and Icons.CanRender(farName), "a loading page shows the fallback but still counts as drawable")
	Icons.Apply(slow, farName, true)
	check(#pending == 1, "a loading page should not be requested again")
	coroutine.resume(pending[1].thread, "rbxasset://page3")
	slowSprite = slow:FindFirstChild("MD3Icon")
	check(slowSprite and slowSprite.Visible and slowSprite.Image == "rbxasset://page3" and slow.Visible, "the icon should switch to the sprite once its page loads")

	-- A style switch while a page loads: the stale page is dropped
	Icons.SetSheet("rbxasset://other0", slowLoader)
	local stale = pending[#pending]
	Icons.SetSheet("rbxasset://newest0", function() return nil end)
	coroutine.resume(stale.thread, "rbxasset://stale3")
	check(slow:FindFirstChild("MD3Icon").Image ~= "rbxasset://stale3", "a page from a replaced sheet was shown")

	-- Without a loader only page 0 comes from the sheet (old SetSheet(image) calls)
	Icons.SetSheet("rbxasset://only0")
	check(sheetLabel:FindFirstChild("MD3Icon").Image == "rbxasset://only0" and not slow:FindFirstChild("MD3Icon").Visible, "SetSheet(image) should cover page 0 only")

	slow:Destroy()
	IconImages.Unload()
end

-- External images: HttpGet -> writefile -> getcustomasset (cached)
local Assets = MD3.Assets
local logoUrl = "https://raw.githubusercontent.com/someone/repo/main/assets/logo.png?raw=true"
local logo = Assets.Resolve(logoUrl)
check(logo:match("^rbxasset://custom/MD3/assets/%x+_logo%.png$") ~= nil, `Assets.Resolve(url) gave {logo}`)
local requestsBefore = #httpRequests
check(Assets.Resolve(logoUrl) == logo and #httpRequests == requestsBefore, "Assets did not cache the download")
check(Assets.Resolve(123) == "rbxassetid://123" and Assets.Resolve("456") == "rbxassetid://456", "Assets numeric ids")
check(Assets.Resolve("rbxassetid://7") == "rbxassetid://7", "Assets should pass rbxassetid through")
check(Assets.Resolve("https://example.com/notfound") == "", "Assets accepted an HTML error page")
writefile("MyHub/icon.png", "bytes")
check(Assets.Resolve("MyHub/icon.png") == "rbxasset://custom/MyHub/icon.png", "Assets workspace file")
check(Assets.IsImage(logoUrl) and not Assets.IsImage("settings"), "Assets.IsImage")
local imageButton = MD3.IconButton.new({ Icon = logoUrl, Parent = screen })
check(imageButton._icon.Image == logo, "component Icon prop did not resolve the URL")

local host = Instance.new("ScreenGui")
local loadedCallbacks = {}
local function record(name)
	return function(...)
		loadedCallbacks[name] = table.pack(...)
	end
end

local Window = MD3:CreateWindow({
	Title = "Smoke Hub",
	Subtitle = "test",
	Icon = "widgets",
	Logo = logoUrl,
	Parent = host,
	MobileButton = true,
	ConfigFolder = "SmokeHub",
})
check(Window.Gui.Parent == host, "Window did not parent its ScreenGui")
check(IconImages.CurrentStyle == "Outlined", "Window should load the Outlined icon images")
check(Window.Theme.Mode == "Dark", "Window should default to dark mode")

local main = Window:AddTab({ Title = "Main", Icon = "home" })
check(Window.SelectedTab == main and main.Instance.Visible, "first tab not auto-selected")
local other = Window:CreateTab({ Title = "Other", Icon = logoUrl })
check(other._icon:IsA("ImageLabel") and other._icon.Image == logo, "Tab image icon not loaded")
local section = main:AddSection("Combat")

local clicks = 0
local button = section:AddButton({ Title = "Hit", Callback = function() clicks += 1 end })
button.Instance.Activated:Fire()
check(clicks == 1, "Button callback did not fire")

local toggle = section:AddToggle({ Title = "Auto", Flag = "Auto", Callback = record("toggle") })
toggle.Instance.Activated:Fire()
check(toggle.Value == true and loadedCallbacks.toggle[1] == true, "Toggle row click did not toggle")
toggle:Set(false)
check(toggle._switch:GetValue() == false, "Toggle:Set did not update the switch")

local slider = section:AddSlider({ Title = "Speed", Min = 16, Max = 100, Step = 0.5, Default = 20, Suffix = " ws", Flag = "Speed", Callback = record("slider") })
slider:Set(33.3)
check(slider.Value == 33.5 and loadedCallbacks.slider[1] == 33.5, "Slider did not snap to step")
slider:Set(1000)
check(slider.Value == 100, "Slider did not clamp")

local input = main:AddInput({ Title = "Name", Numeric = true, Flag = "Name", Callback = record("input") })
input:Set("12a3")
check(input.Value == "123", "Numeric Input did not filter")

local dropdown = main:AddDropdown({ Title = "Weapon", Options = { "Sword", "Bow" }, Default = "Sword", Flag = "Weapon", Callback = record("dropdown") })
dropdown:Set("Bow")
check(dropdown.Value == "Bow" and loadedCallbacks.dropdown[1] == "Bow", "Dropdown single select failed")
dropdown:SetOptions({ "Staff" })
check(dropdown.Value == nil, "Dropdown kept a removed option")

local multi = main:AddDropdown({ Title = "Targets", Options = { "A", "B", "C" }, Multi = true, Default = { "A" }, Flag = "Targets" })
multi:Set({ B = true, C = true })
table.sort(multi.Value)
check(#multi.Value == 2 and multi.Value[1] == "B", "Multi dropdown dictionary input failed")

local pressed = 0
local keybind = main:AddKeybind({ Title = "Dash", Default = "Q", Flag = "Dash", Callback = function() pressed += 1 end })
check(keybind.Value == Enum.KeyCode.Q, "Keybind string default not parsed")
local uis = game:GetService("UserInputService")
uis.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Q }, false)
check(pressed == 1, "Keybind did not fire")
uis.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Q }, true)
check(pressed == 1, "Keybind fired on a game-processed input")

local picker = other:AddColorPicker({ Title = "ESP", Default = Color3.fromRGB(255, 0, 0), Flag = "Esp", Callback = record("picker") })
picker:Set("#00ff00")
check(picker.Value:ToHex() == "00ff00", "ColorPicker hex input failed")

local label = other:AddLabel("hello")
label:Set("world")
check(label.Instance.Text == "world", "Label:Set failed")

do -- The nav pill covers the selected tab on a scaled-down (phone) window too:
	-- screen positions are divided by the window's UIScale.
	local body, button = Window._body, other._button
	local scale, oldScale = Window._uiScale, Window._uiScale.Scale
	local oldBody, oldPos, oldSize = body.AbsolutePosition, button.AbsolutePosition, button.AbsoluteSize
	scale.Scale = 0.5
	body.AbsolutePosition = Vector2.new(100, 100)
	button.AbsolutePosition = Vector2.new(130, 160) -- 60 x 120 inside the body, unscaled
	button.AbsoluteSize = Vector2.new(85, 20) -- 170 x 40 unscaled
	Window:_slideToTab(other, true)
	local pill = Window._navPill
	check(pill.Position.X.Offset == 60 and pill.Position.Y.Offset == 120, "nav pill position ignores the window's UIScale")
	check(pill.Size.X.Offset == 170 and pill.Size.Y.Offset == 40, "nav pill size ignores the window's UIScale")
	scale.Scale = oldScale
	body.AbsolutePosition, button.AbsolutePosition, button.AbsoluteSize = oldBody, oldPos, oldSize
	Window:_slideToTab(Window.SelectedTab, true)
end
other:AddParagraph({ Title = "About", Content = "text" })
other:AddDivider()

-- Toggle key hides/shows the window
uis.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.RightShift }, false)
check(Window.Visible == false and Window.Instance.Visible == false, "toggle key did not hide the window")
Window:Toggle()
check(Window.Visible == true, "Window:Toggle did not show the window")
Window:Minimize()
check(Window.Minimized, "Window did not minimize")
Window:Minimize(false)

Window:Notify({ Title = "Hi", Content = "there", Duration = 1 })
Window:Notify({ Title = "Img", Image = logoUrl, Duration = 1 })
local dialog = Window:Dialog({ Title = "Q", Content = "?", Buttons = { { Title = "OK", Callback = record("dialog") } } })
check(dialog.Instance.Visible, "Window:Dialog did not show")

-- Configs round-trip through the fake file system
local settings = Window:AddSettingsTab()
check(Window.Flags.MD3_DarkMode and Window.Flags.MD3_ToggleKey, "settings tab flags missing")
local styleDropdown = Window.Flags.MD3_IconStyle
check(styleDropdown and styleDropdown.Value == "Outlined", "settings tab icon style dropdown missing")
local navSprite = main._icon:FindFirstChild("MD3Icon")
check(navSprite and navSprite.Image:find("-Outlined-0.png", 1, true) ~= nil, "tab icon not drawn from the Outlined sheet")
styleDropdown:Set("Round")
check(IconImages.CurrentStyle == "Round" and navSprite.Image:find("-Round-0.png", 1, true) ~= nil, "settings dropdown did not switch the icon style live")
styleDropdown:Set("Sharp")
check(IconImages.CurrentStyle == "Round" and styleDropdown.Value == "Round", "failed style switch should keep showing the previous style")
styleDropdown:Set("Outlined")
check(Window:SaveConfig("main"), "SaveConfig failed")
check(table.find(Window:ListConfigs(), "main"), "ListConfigs missing saved config")
toggle:Set(true)
slider:Set(50)
dropdown:SetOptions({ "Sword", "Bow" })
multi:Set({})
keybind:Set(Enum.KeyCode.E)
picker:Set(Color3.new(0, 0, 1))
check(Window:LoadConfig("main"), "LoadConfig failed")
check(toggle.Value == false and slider.Value == 100, "config did not restore toggle/slider")
check(#multi.Value == 2 and keybind.Value == Enum.KeyCode.Q, "config did not restore multi/keybind")
check(picker.Value:ToHex() == "00ff00", "config did not restore color")
Window:SetAutoLoad("main")
check(Window:GetAutoLoad() == "main" and Window:LoadAutoloadConfig(), "autoload failed")
settings:Select()
check(Window.SelectedTab == settings, "Tab:Select failed")

--== Theme overrides + theme editor ==--
local wt = Window.Theme
local red, green = Color3.new(1, 0, 0), Color3.new(0, 1, 0)
local generatedPrimary = wt.Colors.Primary
wt:SetOverride("Primary", red)
check(wt.Colors.Primary == red and wt:IsOverridden("Primary"), "SetOverride did not pin Primary")
check(wt.Colors.IconAccent == red, "IconAccent should follow an overridden Primary")
check(wt.Colors.OnPrimary == wt:ContrastColor(red), "OnPrimary should be recomputed for contrast")
wt:SetSeedColor(Color3.fromHex("#006A6A"))
check(wt.Colors.Primary == red, "override lost on SetSeedColor")
wt:SetMode(if wt.Mode == "Dark" then "Light" else "Dark")
check(wt.Colors.Primary == red, "override lost on SetMode")

-- IconColor + icon roles
local iconButton = main:AddButton({ Title = "Danger", Icon = "delete", IconColor = "Error" })
local iconLabel = iconButton.Instance:FindFirstChild("Body").Header.Control.Icon
check(iconLabel.TextColor3 == wt.Colors.Error, "Button IconColor role not applied")
local fixedTab = Window:AddTab({ Title = "Fixed", Icon = "bolt", IconColor = green })
check(fixedTab._icon.TextColor3 == green, "Tab IconColor Color3 not applied")
local plainButton = main:AddButton({ Title = "Plain", Icon = "home" })
local plainIcon = plainButton.Instance:FindFirstChild("Body").Header.Control.Icon
wt:SetOverride("Icon", green)
check(plainIcon.TextColor3 == green, "Icon role override did not recolor icons")
check(main._icon.TextColor3 == green or Window.SelectedTab == main, "unselected tab icon should use the Icon role")

-- Editor pickers stay in sync and edit overrides
local editorFlag = Window.Flags.MD3_ThemeOverrides
check(editorFlag and editorFlag.Value.Colors.Primary == red and editorFlag.Value.Colors.Icon == green, "MD3_ThemeOverrides flag not tracking overrides")
check(Window:SaveConfig("themed"), "SaveConfig with overrides failed")
wt:ClearOverrides()
check(wt.Colors.Primary ~= red and not wt:IsOverridden("Icon"), "ClearOverrides failed")
check(Window:LoadConfig("themed") and wt.Colors.Primary == red and wt.Colors.Icon == green, "config did not restore theme overrides")

local exported = wt:Export()
check(exported.Overrides.Primary == "ff0000" and exported.Mode == wt.Mode, "Theme:Export wrong")
wt:ClearOverrides()
wt:Import(exported)
check(wt.Colors.Primary == red, "Theme:Import did not restore overrides")
wt:Import({ Seed = "B3261E", Mode = "Light", Overrides = {} })
check(wt.Mode == "Light" and wt.Seed:ToHex() == "b3261e" and not wt:IsOverridden("Primary"), "Theme:Import seed/mode wrong")
check(Window.Flags.MD3_DarkMode.Value == false and Window.Flags.MD3_Accent.Value == wt.Seed, "settings toggles not synced after import")
check(generatedPrimary ~= nil, "sanity")

-- The editor UI itself (Settings > Theme editor)
local editor = nil
for _, section in settings._sections do
	if section._header and section._header.Text == "Theme editor" then
		editor = section
	end
end
check(editor ~= nil, "settings tab has no theme editor section")
local function find(title)
	for _, element in editor._elements do
		if element._title and element._title.Text == title then
			return element
		end
	end
	error(`theme editor has no "{title}"`)
end
find("Preset"):Set("Blue")
check(wt.Seed:ToHex() == "0061a4" and Window.Flags.MD3_Accent.Value:ToHex() == "0061a4", "preset did not apply")
local surfacePicker = find("Background")
check(surfacePicker.Value == wt.Colors.Surface and surfacePicker._desc.Text == "Surface", "picker not showing the current color")
surfacePicker:Set(Color3.fromHex("#112233"))
check(wt.Colors.Surface:ToHex() == "112233" and surfacePicker._desc.Text == "Surface · custom", "picker edit did not override the role")
check(wt.Colors.OnSurface == wt:ContrastColor(wt.Colors.Surface), "text color not adjusted for the custom background")
find("Reset custom colors"):Fire()
check(not wt:IsOverridden("Surface") and surfacePicker.Value == wt.Colors.Surface, "reset did not refresh pickers")
wt:SetOverride("Tertiary", red)
local json = game:GetService("HttpService"):JSONEncode(wt:Export())
wt:ClearOverrides()
find("Import theme"):Set(json)
check(wt.Colors.Tertiary == red, "import input did not apply the theme")
wt:ClearOverrides()

--== Theme / icon / text color (one control each) ==--
local white = Color3.new(1, 1, 1)
wt:SetTextColor(white)
check(wt.Colors.OnSurface == white and wt.Colors.OnBackground == white, "SetTextColor did not set the text color")
check(wt.Colors.OnSurfaceVariant == MD3.Color.Blend(white, wt.Colors.Surface, 0.3), "secondary text should follow the text color")
check(wt.Colors.Icon == wt.Colors.OnSurfaceVariant, "icons should follow the text color by default")
wt:SetIconColor(green)
check(wt.Colors.Icon == green and wt.Colors.IconAccent == green and wt.Colors.IconSelected == green, "SetIconColor should recolor every icon")
wt:SetOverride("IconAccent", red)
check(wt.Colors.IconAccent == red and wt.Colors.Icon == green, "a specific icon role override should win")
wt:ClearOverrides()

local appearance = settings._sections[1]
local function findIn(section, title)
	for _, element in section._elements do
		if element._title and element._title.Text == title then
			return element
		end
	end
	error(`no "{title}" in {section._header.Text}`)
end
check(findIn(appearance, "Theme color") == Window.Flags.MD3_Accent, "Theme color picker missing")
local iconPicker, textPicker = findIn(appearance, "Icon color"), findIn(appearance, "Text color")
check(iconPicker.Value == wt.Colors.Icon and textPicker.Value == wt.Colors.OnSurface, "quick pickers not showing current colors")
iconPicker:Set(green)
textPicker:Set(white)
check(wt.Colors.Icon == green and wt.Colors.OnSurface == white, "quick pickers did not recolor")
check(iconPicker._desc.Text == "Custom" and textPicker._desc.Text == "Custom", "quick pickers not marked custom")
check(plainIcon.TextColor3 == green, "existing icons did not follow the icon color")
findIn(appearance, "Reset icon & text colors"):Fire()
check(not wt:IsOverridden("Icon") and not wt:IsOverridden("OnSurface") and textPicker.Value == wt.Colors.OnSurface, "reset icon & text colors failed")

--== Transparency ==--
-- Color picker opacity bar
local alphaPicker = other:AddColorPicker({ Title = "Alpha", Default = red, Transparency = 0.25, Flag = "AlphaColor", Callback = record("alpha") })
check(alphaPicker.Transparency == 0.25, "ColorPicker Transparency default")
alphaPicker:SetTransparency(0.5)
check(loadedCallbacks.alpha[1] == red and loadedCallbacks.alpha[2] == 0.5, "ColorPicker callback should get (color, transparency)")
check(Window:SaveConfig("alpha"), "SaveConfig with transparency failed")
alphaPicker:Set({ Color = green, Transparency = 0.1 })
check(alphaPicker.Value == green and alphaPicker.Transparency == 0.1, "ColorPicker table Set")
check(Window:LoadConfig("alpha") and alphaPicker.Value == red and alphaPicker.Transparency == 0.5, "config did not restore color + transparency")
local plainPicker = other:AddColorPicker({ Title = "No alpha", Default = red, Callback = record("noalpha") })
plainPicker:Set(green)
check(loadedCallbacks.noalpha.n == 1, "a picker without Transparency should keep the one-argument callback")

do -- Opening the color picker: animated, header-only press feedback
	local rowFrame = plainPicker.Instance
	local panel = rowFrame.Body.Extra
	local touch = rowFrame:FindFirstChild("Touch")
	local mouse1 = Enum.UserInputType.MouseButton1
	local function tap(y)
		local input = { UserInputType = mouse1, Position = Vector3.new(10, y, 0) }
		rowFrame.InputBegan:Fire(input)
		rowFrame.InputEnded:Fire(input)
		rowFrame.Activated:Fire()
	end
	local function ripples()
		local n = 0
		for _, child in touch:GetChildren() do
			if child.Name == "Ripple" then
				n += 1
			end
		end
		return n
	end
	flushTweens()
	check(touch ~= nil and touch.ClipsDescendants and touch.Size.Y.Offset == 50, "press feedback should cover only the header")
	check(touch:FindFirstChild("StateLayer") ~= nil and rowFrame:FindFirstChild("StateLayer") == nil, "the state layer should live on the header")
	-- The row's height is managed by the picker (AutomaticSize lags on
	-- devices): header 40 (mock) + padding 10 + 10, plus 8 + 168 when open.
	local function rowHeight()
		return rowFrame.Size.Y.Offset
	end
	check(rowFrame.AutomaticSize == Enum.AutomaticSize.None and rowFrame.ClipsDescendants, "the row should size itself and clip the picker")
	check(not plainPicker.Expanded and not panel.Visible and rowHeight() == 60, "the picker should start closed")
	check(panel.Size.Y.Offset == 168, "the picker keeps its full size and slides in with the row")

	tap(10) -- on the header
	check(plainPicker.Expanded and panel.Visible and rowHeight() == 236, "a header tap should grow the row to fit the picker")
	check(ripples() == 1, "a header tap should ripple on the header")
	flushTweens()
	check(panel.Visible and rowHeight() == 236, "the picker should stay open")

	local ripplesBefore = ripples()
	tap(100) -- inside the open picker, below the header
	check(plainPicker.Expanded, "a tap inside the open picker should not close it")
	check(ripples() == ripplesBefore, "no ripple over the open picker")

	tap(10)
	check(not plainPicker.Expanded and rowHeight() == 60 and panel.Visible, "a header tap should start closing it")
	flushTweens()
	check(not panel.Visible and rowHeight() == 60, "the panel should hide once closed")

	plainPicker:SetExpanded(true)
	plainPicker:SetExpanded(false)
	plainPicker:SetExpanded(true) -- re-opened mid-animation
	flushTweens()
	check(plainPicker.Expanded and panel.Visible and rowHeight() == 236, "re-opening mid-animation should end open")
	plainPicker:SetExpanded(false)
	flushTweens()

	-- A taller header (e.g. a wrapped title) refits the row.
	rowFrame.Body.Header.AbsoluteSize = Vector2.new(100, 60)
	check(rowHeight() == 80, "the row should follow its header's height")
	rowFrame.Body.Header.AbsoluteSize = Vector2.new(100, 40)

	-- Touch-only devices: no hover tint (MouseLeave often never comes)
	uis.TouchEnabled, uis.MouseEnabled = true, false
	local touchToggle = other:AddToggle({ Title = "Touch hover" })
	touchToggle.Instance.MouseEnter:Fire()
	check(touchToggle.Instance.StateLayer.BackgroundTransparency == 1, "hover should be off on touch-only devices")
	uis.TouchEnabled, uis.MouseEnabled = false, nil
	local mouseToggle = other:AddToggle({ Title = "Mouse hover" })
	mouseToggle.Instance.MouseEnter:Fire()
	check(math.abs(mouseToggle.Instance.StateLayer.BackgroundTransparency - 0.92) < 1e-6, "hover should still work with a mouse")
end

-- Theme role transparency reaches the window
wt:SetOverride("Surface", Color3.fromHex("#101018"), 0.4)
check(Window.Instance.BackgroundTransparency == 0.4, "Surface transparency not applied to the window background")
wt:SetTransparency("Surface", nil)
check(Window.Instance.BackgroundTransparency == 0, "removing the transparency should make the window opaque again")
wt:SetTransparency("SurfaceContainerHigh", 0.5)
check(plainButton.Instance.BackgroundTransparency == 0.5, "row transparency not applied")
wt:SetOverride("OnSurface", white, 0.2)
local rowTitle = plainButton.Instance:FindFirstChild("Body").Header:FindFirstChild("Text").Title
check(rowTitle.TextTransparency == 0.2 and plainIcon.TextTransparency == 0.2, "text transparency should reach text and (cascading) icons")
local plainSprite = plainIcon:FindFirstChild("MD3Icon")
check(plainSprite == nil or plainSprite.ImageTransparency == 0.2, "icon image should follow the icon transparency")
check(wt:Export().Transparency.OnSurface == 0.2, "Export should include transparency")
wt:ClearOverrides()
check(Window.Instance.BackgroundTransparency == 0 and plainButton.Instance.BackgroundTransparency == 0 and rowTitle.TextTransparency == 0, "ClearOverrides should restore opacity")

-- Theme editor pickers edit transparency and it's saved
surfacePicker:SetTransparency(0.3)
check(wt:GetTransparency("Surface") == 0.3 and Window.Flags.MD3_ThemeOverrides.Value.Transparency.Surface == 0.3, "editor opacity did not set the role transparency")
check(surfacePicker._desc.Text == "Surface · custom", "transparency-only change should mark the role custom")
check(Window:SaveConfig("see-through"), "SaveConfig see-through failed")
wt:ClearOverrides()
check(Window:LoadConfig("see-through") and wt:GetTransparency("Surface") == 0.3 and Window.Instance.BackgroundTransparency == 0.3, "config did not restore theme transparency")
wt:ClearOverrides()

--== Resizing ==--
local grip = Window._grip
local startSize = Window:GetSize()
local mouse = Enum.UserInputType.MouseButton1
grip.InputBegan:Fire({ UserInputType = mouse, Position = Vector3.new(100, 100, 0) })
uis.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = Vector3.new(200, 150, 0) })
uis.InputEnded:Fire({ UserInputType = mouse, Position = Vector3.new(200, 150, 0) })
local resized = Window:GetSize()
local scale = Window._uiScale.Scale
check(resized.X.Offset == math.round(startSize.X.Offset + 100 / scale) and resized.Y.Offset == math.round(startSize.Y.Offset + 50 / scale), `resize handle size wrong: {resized.X.Offset}x{resized.Y.Offset}`)
check(Window.Instance.Size == resized or (Window.Instance.Size.X.Offset == resized.X.Offset and Window.Instance.Size.Y.Offset == resized.Y.Offset), "window not resized")
check(files["SmokeHub/window.json"] ~= nil, "resized size not saved")
grip.InputBegan:Fire({ UserInputType = mouse, Position = Vector3.new(500, 500, 0) })
uis.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = Vector3.new(-2000, -2000, 0) })
uis.InputEnded:Fire({ UserInputType = mouse, Position = Vector3.new(-2000, -2000, 0) })
check(Window:GetSize().X.Offset == 420 and Window:GetSize().Y.Offset == 280, "resize should stop at the minimum size")
Window:SetSize(640, 400)
local restoredWindow = MD3.CreateWindow({ Title = "Restore", Parent = host, ConfigFolder = "SmokeHub" })
check(restoredWindow:GetSize().X.Offset == 640 and restoredWindow:GetSize().Y.Offset == 400, "a new window did not restore the saved size")
restoredWindow:ResetSize()
check(restoredWindow:GetSize().X.Offset == 600 and restoredWindow:GetSize().Y.Offset == 420, "ResetSize should return to the default size")
restoredWindow:Destroy()
local fixedWindow = MD3.CreateWindow({ Title = "Fixed size", Parent = host, ConfigFolder = "SmokeHub", RememberSize = false, Size = UDim2.fromOffset(500, 350) })
check(fixedWindow:GetSize().X.Offset == 500, "RememberSize = false should ignore the saved size")
fixedWindow:Destroy()
-- Minimize folds up into the title bar and restore unfolds downward: the top
-- edge (center minus half the scaled height) must not move, at any UIScale.
local function topEdge()
	local main = Window.Instance
	return main.Position.Y.Offset - main.Size.Y.Offset * Window._uiScale.Scale / 2
end
local savedScale = Window._uiScale.Scale
for _, uiScale in { 1, 0.8 } do
	Window._uiScale.Scale = uiScale
	local top, fullHeight = topEdge(), Window.Instance.Size.Y.Offset
	Window:Minimize(true)
	check(not grip.Visible, "resize handle should hide while minimized")
	check(Window.Instance.Size.Y.Offset < fullHeight, "Minimize did not shrink the window")
	check(math.abs(topEdge() - top) < 1e-6, `Minimize moved the top edge at scale {uiScale}`)
	Window:Minimize(false)
	check(Window.Instance.Size.Y.Offset == fullHeight, "restore did not return to full height")
	check(math.abs(topEdge() - top) < 1e-6, `restore did not expand downward at scale {uiScale}`)
end
Window._uiScale.Scale = savedScale

local colored = MD3.CreateWindow({ Title = "Colors", Parent = host, ThemeColor = Color3.fromHex("#006E1C"), TextColor = white, IconColor = red })
check(colored.Theme.Seed:ToHex() == "006e1c" and colored.Theme.Colors.OnSurface == white and colored.Theme.Colors.Icon == red, "CreateWindow ThemeColor/TextColor/IconColor")
colored:Destroy()

-- Theme switch with the whole window alive
Window.Theme:Toggle()
Window.Theme:SetSeedColor(Color3.fromHex("#B3261E"))

-- Re-running the script replaces the old window
local unloaded = false
Window.OnUnload:Connect(function() unloaded = true end)
local second = MD3.CreateWindow({ Title = "Smoke Hub", Parent = host })
check(unloaded and Window._destroyed, "re-created window did not replace the old one")
second:Destroy()
check(second.Gui.Parent == nil, "Window:Destroy left the ScreenGui behind")

-- HUD: watermark, keybind list, indicators
local keyboard = Enum.UserInputType.Keyboard
local function press(key) uis.InputBegan:Fire({ UserInputType = keyboard, KeyCode = key }, false) end
local function release(key) uis.InputEnded:Fire({ UserInputType = keyboard, KeyCode = key }) end

local hudWindow = MD3.CreateWindow({ Title = "HUD Hub", Icon = "widgets", Parent = host })
local hudTab = hudWindow:AddTab({ Title = "Binds" })
local fly = hudTab:AddKeybind({ Title = "Fly", Default = "F", Mode = "Toggle" })
hudTab:AddKeybind({ Title = "Sprint", Default = "LeftShift", Mode = "Hold" })
local dashBind = hudTab:AddKeybind({ Title = "Dash", Default = "Q" })
hudTab:AddKeybind({ Title = "Unbound", Mode = "Toggle" })

local wm = hudWindow:AddWatermark({ FPS = true, Ping = true, Clock = true })
local layer = hudWindow._hudLayer
check(layer ~= nil and layer.Parent == hudWindow.Gui and wm.Instance.Parent == layer, "watermark is not on the HUD layer")
local blocks = wm._blocks
check(#blocks == 4 and wm.TitleBlock == blocks[1], "watermark should have title + FPS + ping + clock")
check(wm.TitleBlock:GetText() == "HUD Hub", "watermark title should default to the window title")
check(not blocks[1]._separator.Visible and blocks[2]._separator.Visible, "watermark separators wrong")
check(blocks[2]:GetText() == "-- FPS", "FPS should show -- before the first sample")
check(blocks[3]:GetText() == "45 ms", `ping block shows {blocks[3]:GetText()}`)
check(string.match(blocks[4]:GetText(), "^%d%d:%d%d:%d%d$") ~= nil, `clock block shows {blocks[4]:GetText()}`)
local heartbeat = game:GetService("RunService").Heartbeat
for _ = 1, 31 do -- 30 × 1/60 lands a hair under the 0.5 s window in floating point
	heartbeat:Fire(1 / 60)
end
check(blocks[2]:GetText() == "60 FPS", `FPS block shows {blocks[2]:GetText()}`)

local blockClicks = 0
local custom = wm:AddBlock("bolt", "Ready")
custom:OnClick(function() blockClicks += 1 end)
custom.Instance.InputBegan:Fire(click)
uis.InputEnded:Fire(click)
check(blockClicks == 1, "clicking a watermark block did not run its callback")
custom:SetText("Running")
check(custom:GetText() == "Running", "Block:SetText failed")
blocks[1]:SetVisible(false)
check(not blocks[2]._separator.Visible, "the first visible block should have no separator")
blocks[1]:SetVisible(true)
custom:Destroy()
check(#wm._blocks == 4 and custom.Instance.Parent == nil, "Block:Destroy did not remove the block")

-- HUD drags are clamped to the screen; the mock's default size is tiny.
layer.AbsoluteSize = Vector2.new(1920, 1080)
local wmStart = wm.Instance.Position
wm.Instance.InputBegan:Fire(click)
uis.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = Vector3.new(60, 40, 0) })
uis.InputEnded:Fire(click)
check(wm.Instance.Position.X.Offset == wmStart.X.Offset + 50 and wm.Instance.Position.Y.Offset == wmStart.Y.Offset + 30, "watermark did not drag")

local list = hudWindow:AddKeybindList()
check(list.Count == 0 and not list.Instance.Visible, "an active-only keybind list should hide while nothing is on")
press(Enum.KeyCode.F)
check(fly.State and list.Count == 1 and list.Instance.Visible, "a toggled-on keybind is not listed")
local flyRow = list._rows:FindFirstChild("Fly")
check(flyRow ~= nil and flyRow.Key.Text == "F", "keybind row should show the key")
press(Enum.KeyCode.LeftShift)
check(list.Count == 2, "a held keybind is not listed")
release(Enum.KeyCode.LeftShift)
check(list.Count == 1, "a released hold keybind is still listed")
fly:Set(Enum.KeyCode.G)
check(list._rows:FindFirstChild("Fly").Key.Text == "G", "keybind list did not follow a rebind")
press(Enum.KeyCode.G)
check(not fly.State and list.Count == 0 and not list.Instance.Visible, "keybind list did not empty when toggled off")

local all = hudWindow:AddKeybindList({ ShowAll = true, Position = UDim2.fromOffset(300, 200) })
check(all.Count == 3 and all.Instance.Visible, `ShowAll should list the 3 bound keybinds, got {all.Count}`)
check(all.Instance.Position.X.Offset == 300 and all.Instance.AnchorPoint.X == 0, "UDim2 Position not applied")
dashBind:Destroy()
check(all.Count == 2, "a destroyed keybind is still listed")

local red = Color3.fromRGB(255, 80, 80)
local auto = hudWindow:AddIndicator({ Text = "AUTO", Icon = "bolt" })
local hc = hudWindow:AddIndicator({ Text = "HC", Color = red })
check(auto.Instance.Parent == hudWindow._hudIndicators and hc.Instance.LayoutOrder > auto.Instance.LayoutOrder, "indicators should stack in order")
check(auto._label.TextColor3 == hudWindow.Theme.Colors.Primary and hc._label.TextColor3 == red, "indicator colors wrong")
auto:SetColor("Error")
hudWindow.Theme:Toggle()
check(auto._label.TextColor3 == hudWindow.Theme.Colors.Error, "indicator color did not follow the theme")
auto:SetText("FL")
check(auto:GetText() == "FL", "Indicator:SetText failed")
auto:SetRender(false)
check(not auto.Instance.Visible, "Indicator:SetRender(false) did not hide it")

hudWindow:SetVisible(false)
check(layer.Visible and wm.Instance.Visible, "the HUD should stay up while the window is hidden")
hudWindow:SetVisible(true)
hudWindow:AddSettingsTab()
local showHud = hudWindow.Flags.MD3_ShowHUD
check(showHud ~= nil, "the settings tab should offer Show HUD once a HUD exists")
showHud:Set(false)
check(not layer.Visible, "Show HUD off did not hide the HUD")
showHud:Set(true)

-- HUD transparency is separate from the window's
local hudTheme = hudWindow.Theme
local wmStroke = wm.Instance:FindFirstChild("UIStroke")
local titleLabel = wm.TitleBlock._label
local hcLabel = hc._label
local function near(a, b)
	return type(a) == "number" and math.abs(a - b) < 1e-6
end
hudTheme:SetTransparency("SurfaceContainerHigh", 0.5) -- window rows
hudTheme:SetTransparency("OnSurface", 0.5) -- window text
hudTheme:SetTransparency("Primary", 0.5) -- the indicator's color role
check(near(wm.Instance.BackgroundTransparency, 0) and near(titleLabel.TextTransparency, 0) and near(hcLabel.TextTransparency, 0),
	"window transparency leaked into the HUD")
check(near(auto._label.TextTransparency, 0), "an indicator took its color role's transparency")

hudWindow:SetHUDTransparency(0.4, 0.2)
local bg, text = hudWindow:GetHUDTransparency()
check(near(bg, 0.4) and near(text, 0.2), "GetHUDTransparency wrong")
check(near(wm.Instance.BackgroundTransparency, 0.4) and near(wmStroke.Transparency, 0.4), "HUD background transparency not applied")
check(near(blocks[2]._separator.BackgroundTransparency, 0.4), "separators should follow the HUD background")
check(near(titleLabel.TextTransparency, 0.2) and near(hcLabel.TextTransparency, 0.2), "HUD text transparency not applied")
local titleIcon = wm.TitleBlock._icon
check(titleIcon ~= nil and near(if titleIcon:IsA("ImageLabel") then titleIcon.ImageTransparency else titleIcon.TextTransparency, 0.2), "HUD icons should follow the text transparency")
press(Enum.KeyCode.G) -- Fly on again, so the list has a row with a key chip
local chip = list._rows:FindFirstChild("Fly").Key
check(near(chip.BackgroundTransparency, 0.4) and near(chip.TextTransparency, 0.2), "keybind chips should follow the HUD transparency")
local windowRow = hudTab._elements[1].Instance
check(near(windowRow.BackgroundTransparency, 0.5), "HUD transparency leaked into the window")

auto:SetTransparency(0.9)
check(near(auto.Instance.BackgroundTransparency, 0.9) and near(auto._label.TextTransparency, 0.2), "per-piece background transparency")
check(near(hc.Instance.BackgroundTransparency, 0.4), "one indicator's transparency changed another")
auto:SetTransparency(nil, 0.7)
check(near(auto.Instance.BackgroundTransparency, 0.4) and near(auto._label.TextTransparency, 0.7), "per-piece text transparency")
hudTheme:Toggle()
check(near(auto._label.TextTransparency, 0.7) and near(wm.Instance.BackgroundTransparency, 0.4), "HUD transparency lost on theme change")
check(near(hudWindow.Flags.MD3_ThemeOverrides:Get().Transparency.HUDBackground, 0.4), "HUD transparency is not saved with the theme")

local function findElement(window, title)
	for _, tab in window.Tabs do
		for _, section in tab._sections do
			for _, element in section._elements do
				if element._title and element._title.Text == title then
					return element
				end
			end
		end
	end
	return nil
end
local bgSlider = findElement(hudWindow, "Background transparency")
local textSlider = findElement(hudWindow, "Text transparency")
check(bgSlider ~= nil and textSlider ~= nil, "settings tab should have HUD transparency sliders")
check(bgSlider.Value == 40 and textSlider.Value == 20, "HUD sliders did not follow SetHUDTransparency")
bgSlider:Set(75)
check(near(wm.Instance.BackgroundTransparency, 0.75) and near(titleLabel.TextTransparency, 0.2), "background slider did not set the HUD background")
check(near(windowRow.BackgroundTransparency, 0.5), "HUD slider changed the window")
hudWindow:SetHUDTransparency(0, 0)
check(bgSlider.Value == 0 and textSlider.Value == 0 and near(wm.Instance.BackgroundTransparency, 0), "HUD back to solid")

hudWindow:Destroy()
check(wm._destroyed and list._destroyed and all._destroyed and auto._destroyed, "HUD pieces not destroyed with the window")
for _ = 1, 30 do
	heartbeat:Fire(1 / 30)
end
check(wm.FPS == 60, "the watermark kept ticking after unload")

-- Loading screen
local loading = MD3.CreateWindow({ Title = "Loader Hub", Subtitle = "v2", Icon = "widgets", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = true })
local splash = loading._loadingScreen
check(splash ~= nil and splash.Instance.Parent == loading.Gui, "the loading screen was not shown")
check(not loading.IsLoaded and not loading.Instance.Visible, "the window should wait for the loading screen")
check(splash.Instance.Title.Text == "Loader Hub" and splash.Instance.Subtitle.Text == "v2", "loading screen should show the window title and subtitle")
local loadedFired = 0
loading.Loaded:Connect(function() loadedFired += 1 end)
local loadingTab = loading:AddTab({ Title = "Main" })
loadingTab:AddToggle({ Title = "Built while loading" })
check(#loading.Tabs == 1, "the script should keep building the window while it loads")

loading._iconsReady = false -- icon images still downloading
heartbeat:Fire(0.6)
local midway = splash.Progress
check(midway > 0 and midway < 0.7, `progress while waiting for icons: {midway}`)
heartbeat:Fire(1)
check(not splash.Finished and splash.Progress < 0.7, "the loading screen should wait for the icon images")
loading._iconsReady = true
heartbeat:Fire(0.1)
check(splash.Finished and splash.Progress == 1, "the loading screen did not finish once the icons were in")
check(not loading.Instance.Visible and loadedFired == 0, "the window should appear after the fade-out, not before")
flushTweens()
check(loading.IsLoaded and loadedFired == 1 and loading.Instance.Visible, "the window was not shown after loading")
check(splash.Instance.Parent == nil and loading._loadingScreen == nil, "the loading card was not removed")
heartbeat:Fire(1)
check(loadedFired == 1, "Loaded fired more than once")

-- Minimum time, and hiding the window while it loads
local hidden = MD3.CreateWindow({ Title = "Hidden Hub", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = { Title = "Custom", Duration = 3 } })
local hiddenSplash = hidden._loadingScreen
check(hiddenSplash.Instance.Title.Text == "Custom", "LoadingScreen.Title not used")
hidden:Toggle()
check(hidden.Visible == false and not hidden.Instance.Visible, "toggling during loading should only record the wish")
hidden:Toggle()
check(hidden.Visible == true and not hidden.Instance.Visible, "showing the window during loading should wait for the loading screen")
hidden:Toggle()
heartbeat:Fire(2)
check(not hiddenSplash.Finished, "LoadingScreen.Duration should keep it up for 3 s")
heartbeat:Fire(1.5)
flushTweens()
check(hidden.IsLoaded and not hidden.Instance.Visible, "a window hidden during loading should stay hidden")
hidden:Toggle()
check(hidden.Instance.Visible, "the window did not show after loading")
hidden:Destroy()

-- SkipLoading, and unloading mid-way
local skipped = MD3.CreateWindow({ Title = "Skip Hub", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = true })
skipped:SkipLoading()
flushTweens()
check(skipped.IsLoaded and skipped.Instance.Visible, "SkipLoading did not show the window")
skipped:Destroy()
local unloadedEarly = MD3.CreateWindow({ Title = "Early Hub", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = true })
local earlyCard = unloadedEarly._loadingScreen.Instance
unloadedEarly:Destroy()
heartbeat:Fire(5)
flushTweens()
check(earlyCard.Parent == nil and not unloadedEarly.IsLoaded, "unloading during the loading screen left it behind")

-- The player's on/off switch (saved for the next run)
loading:AddSettingsTab()
local loadingSwitch = findElement(loading, "Loading animation")
check(loadingSwitch ~= nil and loadingSwitch.Value == true, "the settings tab should have the loading animation switch, on")
loadingSwitch:Set(false)
check(files["LoaderHub/loading.txt"] == "off" and not loading:GetLoadingScreenEnabled(), "turning the switch off was not saved")
loading:Destroy()
local noSplash = MD3.CreateWindow({ Title = "Next Run", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = true })
check(noSplash._loadingScreen == nil and noSplash.IsLoaded and noSplash.Instance.Visible, "the saved off switch was ignored")
noSplash:SetLoadingScreenEnabled(true)
noSplash:Destroy()
local again = MD3.CreateWindow({ Title = "Run After", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = true })
check(again._loadingScreen ~= nil, "turning the switch back on was ignored")
again:Destroy()

-- LoadingScreen = false from the script: never shown, no switch in settings
local scriptOff = MD3.CreateWindow({ Title = "Script Off", Parent = host, ConfigFolder = "LoaderHub", LoadingScreen = false })
check(scriptOff._loadingScreen == nil and scriptOff.IsLoaded and not scriptOff:GetLoadingScreenEnabled(), "LoadingScreen = false was not respected")
scriptOff:AddSettingsTab()
check(findElement(scriptOff, "Loading animation") == nil, "no loading switch when the script turned it off")
scriptOff:Destroy()

-- Silent start: no loading screen, starts hidden, autoload without a toast
local silent = MD3.CreateWindow({ Title = "Silent Hub", Parent = host, ConfigFolder = "SilentHub", ToggleKey = "F8", Silent = true, LoadingScreen = true })
check(silent.Silent and silent._loadingScreen == nil and silent.IsLoaded, "Silent should skip the loading screen")
check(silent.Visible == false and not silent.Instance.Visible, "a silent window should start hidden")
local silentTab = silent:AddTab({ Title = "Main" })
local silentToggle = silentTab:AddToggle({ Title = "Auto", Flag = "SilentAuto" })
silentToggle:Set(true)
silent:SaveConfig("default")
silent:SetAutoLoad("default")
silentToggle:Set(false)
local function toasts(window)
	return #window._notifier.Instance:GetChildren() - 1 -- minus the UIListLayout
end
check(silent:LoadAutoloadConfig() and silentToggle.Value == true, "silent autoload did not apply the config")
check(toasts(silent) == 0, "silent autoload should not notify")
silent:Notify({ Title = "Explicit" })
check(toasts(silent) == 1, "an explicit Notify should still show in silent mode")
silent:AddSettingsTab()
check(findElement(silent, "Loading animation") == nil, "no loading switch in silent mode")
press(Enum.KeyCode.F8)
check(silent.Visible and silent.Instance.Visible, "the toggle key should open a silent window")
silentTab:AddKeybind({ Title = "Dash", Default = "F9" })
press(Enum.KeyCode.F9)
check(toasts(silent) == 1, "keybinds should not notify in silent mode")
silent:Destroy()
local loud = MD3.CreateWindow({ Title = "Loud Hub", Parent = host, ConfigFolder = "SilentHub" })
loud:AddTab({ Title = "Main" }):AddToggle({ Title = "Auto", Flag = "SilentAuto" })
check(loud.Instance.Visible and loud:LoadAutoloadConfig() and toasts(loud) == 1, "a normal window should notify on autoload")
loud:Destroy()

-- Keybind toasts: the player's own keybinds notify, the UI toggle key doesn't
local toastWin = MD3.CreateWindow({ Title = "Toast Hub", Parent = host, ToggleKey = "F7" })
local keysTab = toastWin:AddTab({ Title = "Keys" })
keysTab:AddKeybind({ Title = "Fly", Default = "F2", Mode = "Toggle" })
keysTab:AddKeybind({ Title = "Dash", Default = "F3" })
local holdKey = keysTab:AddKeybind({ Title = "Sprint", Default = "F4", Mode = "Hold" })
keysTab:AddKeybind({ Title = "Muted", Default = "F5", Notify = false })
toastWin:AddSettingsTab() -- has a "Toggle UI" keybind on F7 too
local function lastToast(window)
	local newest = nil
	for _, slot in window._notifier.Instance:GetChildren() do
		if slot.Name == "Notification" and (newest == nil or slot.LayoutOrder > newest.LayoutOrder) then
			newest = slot
		end
	end
	-- The card is a TextButton, so .Text is its Text property: look the column up by name.
	local column = newest.Card:FindFirstChild("Text")
	return column.Title.Text, column.Content.Text
end
press(Enum.KeyCode.F7)
check(not toastWin.Visible and toasts(toastWin) == 0, "the UI toggle key should not notify")
press(Enum.KeyCode.F7)
check(toastWin.Visible and toasts(toastWin) == 0, "the UI toggle key should not notify (showing)")
press(Enum.KeyCode.F2)
local title, content = lastToast(toastWin)
check(toasts(toastWin) == 1 and title == "Fly" and content == "Enabled (F2)", `toggle keybind toast: {title} / {content}`)
press(Enum.KeyCode.F2)
flushTweens()
title, content = lastToast(toastWin)
check(toasts(toastWin) == 1 and content == "Disabled (F2)", "a keybind's new toast should replace its previous one")
press(Enum.KeyCode.F3)
title, content = lastToast(toastWin)
check(toasts(toastWin) == 2 and title == "Dash" and content == "Activated (F3)", `press keybind toast: {title} / {content}`)
press(Enum.KeyCode.F4)
release(Enum.KeyCode.F4)
check(toasts(toastWin) == 2, "hold keybinds should stay quiet by default")
press(Enum.KeyCode.F5)
check(toasts(toastWin) == 2, "Notify = false should stay quiet")
toastWin:SetKeybindNotify(false)
press(Enum.KeyCode.F3)
flushTweens()
check(toasts(toastWin) == 2 and not toastWin:GetKeybindNotify(), "SetKeybindNotify(false) should silence every keybind")
toastWin:SetKeybindNotify(true)
holdKey:SetNotify(true)
press(Enum.KeyCode.F4)
release(Enum.KeyCode.F4)
title, content = lastToast(toastWin)
check(toasts(toastWin) == 3 and content == "Holding (F4)", "SetNotify(true) on a hold keybind")
toastWin:Destroy()
local quietKeys = MD3.CreateWindow({ Title = "Quiet Keys", Parent = host, KeybindNotify = false })
quietKeys:AddTab({ Title = "Keys" }):AddKeybind({ Title = "Dash", Default = "F10" })
press(Enum.KeyCode.F10)
check(toasts(quietKeys) == 0, "KeybindNotify = false should silence keybinds")
quietKeys:Destroy()

-- Custom background image
local bgWin = MD3.CreateWindow({ Title = "Background Hub", Parent = host, ConfigFolder = "BgHub", Background = logoUrl })
local bgImage = bgWin._background
local bgSource, bgTransparency = bgWin:GetBackground()
check(bgSource == logoUrl and bgImage.Visible and bgImage.Image ~= "", "CreateWindow Background was not loaded")
local bgGroup = bgWin._backgroundGroup
check(near(bgTransparency, 0.4) and near(bgGroup.GroupTransparency, 0.4), "default background transparency should be 0.4")
check(bgImage.Parent == bgGroup and bgGroup.Parent == bgWin.Instance and bgGroup.ZIndex < bgWin.Instance.TopBar.ZIndex, "the background should sit behind the window content")
check(bgGroup:FindFirstChild("UICorner") ~= nil and bgGroup.Size == UDim2.fromScale(1, 1) and bgImage.Size == UDim2.fromScale(1, 1), "the background should fill the window with rounded corners")
bgWin:SetBackgroundTransparency(0.7)
check(near(bgGroup.GroupTransparency, 0.7), "SetBackgroundTransparency failed")
local shownImage = bgImage.Image
local bgOk, bgErr = bgWin:SetBackground("https://example.com/notfound")
check(not bgOk and bgErr ~= nil and bgImage.Image == shownImage and bgWin:GetBackground() == logoUrl, "a failed image should keep the current background")

bgWin:AddSettingsTab()
local bgInput = bgWin.Flags.MD3_Background
local bgSlider = bgWin.Flags.MD3_BackgroundTransparency
check(bgInput ~= nil and bgInput.Value == logoUrl and bgSlider ~= nil and bgSlider.Value == 70, "settings Background controls should show the current background")
bgWin:SaveConfig("bg")
bgInput:Set("")
check(not bgImage.Visible and bgWin:GetBackground() == nil, "clearing the background field should remove the background")
bgInput:Set("https://example.com/notfound")
check(bgInput.Value == "" and not bgImage.Visible and toasts(bgWin) == 1, "a bad URL should notify and put the field back")
bgSlider:Set(20)
check(near(bgGroup.GroupTransparency, 0.2), "the transparency slider did not apply")
bgWin:SetBackground(logoUrl, 0.5)
check(bgInput.Value == logoUrl and bgSlider.Value == 50, "SetBackground from code should update the settings controls")
findElement(bgWin, "Remove background"):Fire()
check(not bgImage.Visible and bgInput.Value == "", "Remove background failed")
check(bgWin:LoadConfig("bg"), "loading the background config failed")
check(bgImage.Visible and bgWin:GetBackground() == logoUrl and near(bgGroup.GroupTransparency, 0.7), "the background was not restored from the config")

do -- own scope: the file is near Luau's 200-locals limit
-- Blur: offset copies averaged evenly, clipped by the group
check(#bgWin._backgroundLayers == 1 and bgWin:GetBackgroundBlur() == 0, "no blur copies by default")
bgWin:SetBackgroundBlur(8)
local layers = bgWin._backgroundLayers
check(#layers == 13 and layers[1] == bgImage, "blur should draw the image plus 12 copies")
local weightsOk, sameImage, allInGroup = true, true, true
for i, layer in layers do
	weightsOk = weightsOk and near(layer.ImageTransparency, 1 - 1 / i) and layer.ZIndex == i
	sameImage = sameImage and layer.Image == bgImage.Image
	allInGroup = allInGroup and layer.Parent == bgGroup and layer.Size == UDim2.new(1, 16, 1, 16)
end
check(weightsOk, "blur copies should be weighted 1/i so they average evenly")
check(sameImage and allInGroup, "blur copies should show the same image, padded, inside the group")
local outer = layers[13].Position
check(near(math.sqrt(outer.X.Offset ^ 2 + outer.Y.Offset ^ 2), 8) and near(math.sqrt(layers[2].Position.X.Offset ^ 2 + layers[2].Position.Y.Offset ^ 2), 4), "blur rings at half and full radius")
bgWin:SetBackgroundBlur(99)
check(bgWin:GetBackgroundBlur() == 24, "blur should stop at 24 px")
bgWin:SetBackground("rbxassetid://777")
check(layers[5].Image == "rbxassetid://777", "blur copies should follow a new image")
local blurSlider = bgWin.Flags.MD3_BackgroundBlur
check(blurSlider ~= nil and blurSlider.Value == 24, "the blur slider should show the current blur")
blurSlider:Set(0)
check(#bgWin._backgroundLayers == 1 and bgImage.Size == UDim2.fromScale(1, 1) and bgImage.ImageTransparency == 0, "blur 0 should go back to the single image")
bgWin:SetBackground(nil)
bgWin:SetBackgroundBlur(10)
check(#bgWin._backgroundLayers == 1, "no copies without an image")
local blurStart = MD3.CreateWindow({ Title = "Blur Start", Parent = host, Background = logoUrl, BackgroundBlur = 6 })
check(blurStart:GetBackgroundBlur() == 6 and #blurStart._backgroundLayers == 13, "CreateWindow BackgroundBlur")
blurStart:Destroy()
end
bgWin:Destroy()

do -- own scope: the file is near Luau's 200-locals limit
-- File formats: GIF / WebP / web pages are refused with a reason
check(Assets.Sniff("\137PNG....") == "png" and Assets.Sniff("\255\216\255\224") == "jpg", "Sniff png / jpg")
check(Assets.Sniff("\26\69\223\163") == "webm" and Assets.Sniff("GIF89a") == "gif" and Assets.Sniff("RIFF\0\0\0\0WEBP") == "webp", "Sniff webm / gif / webp")
local gifUrl = "https://example.com/anim.gif"
local webmUrl = "https://raw.githubusercontent.com/engnyg/Material-Design-3-Roblox-lua-ui/main/assets/background/lystore.webm"
local noImage, gifReason = Assets.ResolveWithReason(gifUrl)
check(noImage == "" and string.find(gifReason, "GIF", 1, true) ~= nil and string.find(gifReason, "WebM", 1, true) ~= nil, `GIF reason: {gifReason}`)
local _, webpReason = Assets.ResolveWithReason("https://example.com/pic.webp")
check(string.find(webpReason, "WebP", 1, true) ~= nil, "WebP should be refused")
local _, videoAsImage = Assets.ResolveWithReason(webmUrl, "image")
check(string.find(videoAsImage, "video", 1, true) ~= nil, "a WebM should not load as an image")
local _, imageAsVideo = Assets.ResolveWithReason(logoUrl, "video")
check(string.find(imageAsVideo, "WebM", 1, true) ~= nil, "a PNG should not load as a video")

-- Video background, and failures that notify
local vidWin = MD3.CreateWindow({ Title = "Video Hub", Parent = host, ConfigFolder = "VidHub", Background = gifUrl })
check(toasts(vidWin) == 1 and select(2, lastToast(vidWin)):find("GIF", 1, true) ~= nil, "a GIF Background in CreateWindow should notify why")
check(not vidWin._background.Visible and not vidWin._backgroundVideo.Visible, "a GIF should not become the background")
local silentGif = MD3.CreateWindow({ Title = "Silent Gif", Parent = host, Background = gifUrl, Silent = true })
check(toasts(silentGif) == 0, "Silent mode should not notify about the background")
silentGif:Destroy()

local video = vidWin._backgroundVideo
local veil = vidWin._backgroundVeil
check(vidWin:SetBackground(webmUrl, 0.3), "SetBackground(.webm) failed")
local _, vidT, vidKind = vidWin:GetBackground()
check(vidKind == "Video" and near(vidT, 0.3), "GetBackground should report a video")
check(video.Visible and video.Video ~= "" and video.Looped and video.Volume == 0 and video.Playing, "the video should play, looped and muted")
check(not vidWin._background.Visible, "the image should hide while a video plays")
check(near(veil.BackgroundTransparency, 0.7) and veil.BackgroundColor3 == vidWin.Theme.Colors.Surface, "the veil should do the transparency")
vidWin:SetVisible(false)
check(not video.Playing, "the video should pause while the window is hidden")
vidWin:SetVisible(true)
check(video.Playing, "the video should resume when the window shows")
vidWin:SetBackground(logoUrl)
check(vidWin._background.Visible and not video.Visible and not video.Playing and video.Video == "", "switching to an image should stop the video")
check(not vidWin:SetBackground(webmUrl, nil, "Image"), "kind = Image should refuse a WebM")
check(vidWin:SetBackground("rbxassetid://123", nil, "Video") and video.Video == "rbxassetid://123" and video.Visible, "kind = Video for a Roblox video id")

vidWin:AddSettingsTab()
local vidInput = vidWin.Flags.MD3_Background
local before = toasts(vidWin)
vidInput:Set(gifUrl)
check(toasts(vidWin) == before + 1 and select(2, lastToast(vidWin)):find("GIF", 1, true) ~= nil, "a GIF in the settings field should notify why")
vidInput:Set(webmUrl)
check(video.Visible and vidWin:GetBackground() == webmUrl, "a WebM in the settings field should become a video background")
vidWin:SaveConfig("vid")
vidWin:SetBackground(nil)
check(not video.Visible and not video.Playing, "removing should stop the video")
check(vidWin:LoadConfig("vid") and video.Visible and video.Playing, "the video background was not restored from the config")

-- A GIF cached on disk by an older version is refused and deleted
local cachedPath = nil
for path in files do
	if path:find("lystore%.webm$") then
		cachedPath = path
	end
end
check(cachedPath ~= nil, "the WebM should have been cached in the workspace")
files[cachedPath] = "GIF89a stale"
Assets.Forget(webmUrl)
local staleOk, staleReason = vidWin:SetBackground(webmUrl)
check(not staleOk and staleReason:find("WebM", 1, true) ~= nil and files[cachedPath] == nil, "a bad cached file should be refused and deleted")
check(vidWin:SetBackground(webmUrl) and video.Visible, "after deleting the bad file the WebM should download again")

-- Downloaded fine but Roblox can't play it (e.g. Delta Mobile): removed, with a notification
local toastsBefore = toasts(vidWin)
MOCK_ASSET_STATUS = Enum.AssetFetchStatus.Failure
local refusedOk = vidWin:SetBackground(webmUrl)
MOCK_ASSET_STATUS = nil
check(refusedOk and not video.Visible and not video.Playing and vidWin:GetBackground() == nil, "a video Roblox can't play should be removed")
check(toasts(vidWin) == toastsBefore + 1 and select(2, lastToast(vidWin)):find("couldn't play", 1, true) ~= nil, "a video Roblox can't play should notify why")

-- Another script can reach the open window by its title
check(MD3:GetWindow("Video Hub") == vidWin and MD3.GetWindow("Video Hub") == vidWin and MD3:GetWindow("Nope") == nil, "GetWindow by title")
vidWin:Destroy()
check(MD3:GetWindow("Video Hub") == nil, "GetWindow after unload")
end

-- Theme presets: NeverLose (a full preset: mode + pinned colors)
local rgb = Color3.fromRGB
local nlPreset = nil
for _, preset in MD3.Theme.Presets do
	if preset.Name == "NeverLose" then
		nlPreset = preset
	end
end
check(nlPreset ~= nil and nlPreset.Seed == "4E7FFC", "the NeverLose preset is missing")
local pt = MD3.Theme.new(nil, "Light")
check(pt:ApplyPreset("NeverLose"), "ApplyPreset(NeverLose) returned false")
check(pt.Mode == "Dark" and pt.Seed:ToHex() == "4e7ffc", "NeverLose should be dark with a #4E7FFC seed")
check(pt.Colors.Primary == rgb(78, 127, 252) and pt.Colors.Surface == rgb(8, 8, 13) and pt.Colors.SurfaceContainerHigh == rgb(20, 22, 27), "NeverLose accent / surfaces")
check(pt.Colors.OnSurface == rgb(255, 255, 255) and pt.Colors.OnSurfaceVariant == rgb(186, 186, 186) and pt.Colors.OutlineVariant == rgb(45, 48, 58), "NeverLose text / outline")
check(pt.Colors.HUDBackground == rgb(8, 8, 13) and pt.Colors.IconSelected == rgb(78, 127, 252) and pt.Colors.Error == rgb(255, 102, 105), "NeverLose HUD / selected icon / error")

-- Changing the theme color replaces the pinned accent, keeps the surfaces
pt:SetSeedColor(Color3.fromHex("B3261E"))
check(pt.Colors.Primary == Color3.fromHex("B3261E"), "NeverLose's accent should be exactly the new theme color")
check(pt.Colors.IconSelected == pt.Colors.Primary and pt.Colors.IconAccent == pt.Colors.Primary, "NeverLose's selected / accent icons should follow the new accent")
check(pt.Colors.OnPrimary == rgb(255, 255, 255), "NeverLose keeps white on the accent")
check(pt.Colors.Surface == rgb(8, 8, 13), "a new theme color should keep NeverLose's surfaces")

-- Switching presets drops NeverLose's colors but keeps the user's own
pt:ApplyPreset("NeverLose")
local gold = rgb(255, 200, 0)
pt:SetOverride("Icon", gold) -- replaces one of NeverLose's colors
pt:SetOverride("Tertiary", gold) -- a role NeverLose doesn't touch
pt:ApplyPreset("Green")
local greenDark = MD3.Theme.new(Color3.fromHex("006E1C"), "Dark")
check(pt.Colors.Surface == greenDark.Colors.Surface and pt.Colors.Primary == greenDark.Colors.Primary, "switching away from NeverLose left its colors behind")
check(pt.Colors.Icon == gold and pt.Colors.Tertiary == gold, "switching presets dropped the user's own colors")
check(not pt:ApplyPreset("Nope"), "an unknown preset should return false")

local nlWin = MD3.CreateWindow({ Title = "NL Hub", Parent = host, Preset = "NeverLose" })
check(nlWin.Theme.Colors.Surface == rgb(8, 8, 13) and nlWin.Instance.BackgroundColor3 == rgb(8, 8, 13), "CreateWindow Preset was not applied")
nlWin:Destroy()
local nlRed = MD3.CreateWindow({ Title = "NL Red", Parent = host, Preset = "NeverLose", Mode = "Light", ThemeColor = Color3.fromHex("B3261E") })
check(nlRed.Theme.Mode == "Light" and nlRed.Theme.Seed:ToHex() == "b3261e", "explicit Mode / ThemeColor should win over the preset")
check(nlRed.Theme.Colors.Primary == Color3.fromHex("B3261E") and nlRed.Theme.Colors.Surface == rgb(8, 8, 13), "ThemeColor with a preset: new accent, preset surfaces")
nlRed:Destroy()

local presetWin = MD3.CreateWindow({ Title = "Preset Hub", Parent = host })
presetWin:AddSettingsTab()
local presetDropdown = findElement(presetWin, "Preset")
check(presetDropdown ~= nil, "the theme editor should have the Preset dropdown")
presetDropdown:Set("NeverLose")
check(presetWin.Theme.Colors.Surface == rgb(8, 8, 13) and presetWin.Instance.BackgroundColor3 == rgb(8, 8, 13), "the Preset dropdown did not apply NeverLose")
-- The icon link survives a config round trip and a theme export / import
local savedTheme = presetWin.Flags.MD3_ThemeOverrides:Get()
check(savedTheme.Follow.IconSelected == "Primary", "the theme config should keep NeverLose's icon link")
local reloaded = MD3.Theme.new()
reloaded:SetOverrides(savedTheme.Colors, savedTheme.Transparency, savedTheme.Follow)
reloaded:SetSeedColor(Color3.fromHex("006E1C"))
check(reloaded.Colors.Primary == Color3.fromHex("006E1C") and reloaded.Colors.IconSelected == reloaded.Colors.Primary,
	"after a config reload a new theme color should still become NeverLose's accent")
check(reloaded.Colors.Surface == rgb(8, 8, 13), "after a config reload NeverLose's surfaces should stay")
local imported = MD3.Theme.new()
imported:Import(presetWin.Theme:Export())
check(imported.Colors.IconSelected == rgb(78, 127, 252) and imported.Colors.Surface == rgb(8, 8, 13), "a NeverLose theme export / import lost colors")
presetDropdown:Set("Blue")
check(presetWin.Theme.Colors.Surface ~= rgb(8, 8, 13), "switching the dropdown away from NeverLose kept its colors")
presetWin:Destroy()

-- LinoriaLib's 8 built-in themes, copied from its addons/ThemeManager.lua
-- ("Default" is "Linoria" here): { FontColor, MainColor, AccentColor, BackgroundColor, OutlineColor }
local linoria = {
	Linoria = { "ffffff", "1c1c1c", "0055ff", "141414", "323232" },
	BBot = { "ffffff", "1e1e1e", "7e48a3", "232323", "141414" },
	Fatality = { "ffffff", "1e1842", "c50754", "191335", "3c355d" },
	Jester = { "ffffff", "242424", "db4467", "1c1c1c", "373737" },
	Mint = { "ffffff", "242424", "3db488", "1c1c1c", "373737" },
	["Tokyo Night"] = { "ffffff", "191925", "6759b3", "16161f", "323232" },
	Ubuntu = { "ffffff", "3e3e3e", "e2581e", "323232", "191919" },
	Quartz = { "ffffff", "232330", "426e87", "1d1b26", "27232f" },
}
local presetNames = {}
for _, preset in MD3.Theme.Presets do
	check(not presetNames[preset.Name], `duplicate preset name {preset.Name}`)
	presetNames[preset.Name] = true
end
local hex = Color3.fromHex
for name, c in linoria do
	local lt = MD3.Theme.new(nil, "Light")
	check(lt:ApplyPreset(name), `LinoriaLib theme {name} is missing`)
	local col = lt.Colors
	check(lt.Mode == "Dark" and lt.Seed:ToHex() == c[3] and col.Primary == hex(c[3]), `{name}: accent`)
	check(col.OnSurface == hex(c[1]) and col.OnPrimary == hex(c[1]), `{name}: font color`)
	check(col.Surface == hex(c[2]) and col.SurfaceContainerHigh == hex(c[2]) and col.HUDBackground == hex(c[2]), `{name}: main color`)
	check(col.SurfaceContainerLow == hex(c[4]) and col.SurfaceContainerHighest == hex(c[4]), `{name}: background color`)
	check(col.OutlineVariant == hex(c[5]) and col.SecondaryContainer == hex(c[5]), `{name}: outline color`)
	check(col.OnSurfaceVariant == hex("8e8e8e") and col.Error == hex("ff3232") and col.IconSelected == col.Primary, `{name}: fixed colors`)
end
-- Switching between full presets replaces the whole look
local switcher = MD3.Theme.new()
switcher:ApplyPreset("Fatality")
switcher:ApplyPreset("NeverLose")
check(switcher.Colors.Surface == rgb(8, 8, 13) and switcher.Colors.SurfaceContainerLow == hex("0d1116"), "Fatality -> NeverLose should switch the surfaces")
check(switcher.Colors.OnSurfaceVariant == rgb(186, 186, 186), "Fatality -> NeverLose should switch the secondary text")
switcher:ApplyPreset("Tokyo Night")
switcher:SetSeedColor(hex("3db488"))
check(switcher.Colors.Primary == hex("3db488") and switcher.Colors.Surface == hex("191925"), "a new theme color on Tokyo Night: new accent, same surfaces")

-- UIListLayout sorts by Name unless told otherwise, which scrambled the
-- dialog (actions above the title). Every layout must sort by LayoutOrder.
local layouts, unsorted = 0, 0
for _, inst in MOCK_INSTANCES do
	if inst.ClassName == "UIListLayout" then
		layouts += 1
		if inst.SortOrder ~= Enum.SortOrder.LayoutOrder then
			unsorted += 1
		end
	end
end
check(layouts > 50 and unsorted == 0, `{unsorted} of {layouts} UIListLayouts don't sort by LayoutOrder`)

-- Dialog: title, body, actions in that order; no full-size catcher inside the layout
local layoutWindow = MD3.CreateWindow({ Title = "Layout test", Parent = host })
local ordered = layoutWindow:Dialog({ Title = "T", Content = "C", Buttons = { { Title = "A" }, { Title = "B" } } })
local card = ordered._card
check(card.ClassName == "TextButton", "Dialog card should catch clicks itself")
check(card:FindFirstChild("CardCatcher") == nil, "Dialog still has a CardCatcher inside its layout")
check(card.Title.LayoutOrder < card.Body.LayoutOrder and card.Body.LayoutOrder < card.Actions.LayoutOrder, "Dialog content order wrong")
check(ordered._buttons[1].Instance.LayoutOrder < ordered._buttons[2].Instance.LayoutOrder, "Dialog action order wrong")
layoutWindow:Destroy()

print(`smoke test passed ({checks} checks)`)
