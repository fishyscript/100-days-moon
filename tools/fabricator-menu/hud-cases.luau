--!strict
local Layout, View, Reveal =
	loadModule("FabricatorMenuLayout"), loadModule("FabricatorMenuView"), loadModule("FabricatorMenuReveal")
local config = loadModule("GameConfig").CRAFTING.MENU
local ui = config.UI
local originalMeasure = services.TextService.GetTextBoundsAsync
services.TextService.GetTextBoundsAsync = function(): any
	error("Injected unavailable Inter font")
end
local fontOk = pcall(Layout.new, playerGui, config)
assert(
	not fontOk,
	"Unavailable Inter measurement must fail construction before binding, never yield in a later repaint"
)
services.TextService.GetTextBoundsAsync = originalMeasure
local layout = Layout.new(playerGui, config)
local gui = layout.gui
local cases = 0
local function check(value: boolean, message: string): ()
	assert(value, message)
	cases += 1
end
check(Layout.DisplayCopy("OUT OF STOCK") == "Out of Stock", "Title Case keeps joining words lower case")
check(Layout.DisplayCopy("OF STOCK") == "Of Stock", "Title Case capitalizes the first word")
check(Layout.DisplayCopy("NEED 1 IRON") == "Need 1 Iron", "Title Case leaves numbers alone")
local rows = {
	layout.NewItem("Short"),
	layout.NewItem("TwoLines"),
	layout.NewItem("Overflow"),
}
for index, row in rows do
	row.root.LayoutOrder = index
	row.root:SetAttribute("RecipeId", row.root.Name)
	row.root:SetAttribute("MarkKind", "Lock")
	row.markText.Text = "Lv 5"
end
rows[1].root:SetAttribute("DisplayName", "Space Knife")
rows[2].root:SetAttribute("DisplayName", "Lunar Tech Pickaxe T2")
rows[3].root:SetAttribute("DisplayName", string.rep("Long lunar pickaxe description ", 12) .. utf8.char(0x1F319))
local material = layout.NewMaterial("Material_Iron")
material.name.Text, material.value.Text = "Iron", "3 / 2"
layout.stock.value.Text, layout.unlock.value.Text = "0 Left", "Shield Lv 2"
for _, case in
	{
		{ size = Vector2.new(1920, 1080), width = 456, y = 968, row = 64 },
		{ size = Vector2.new(1024, 768), width = 330, y = 690, row = 52 },
		{ size = Vector2.new(844, 390), width = 250, y = 338, row = 44 },
	}
do
	offlineViewport = case.size
	layout.Resize(case.size)
	local m = layout.metrics
	check(
		math.abs(m.PANEL_WIDTH - case.width) < 0.01
			and math.abs(m.BUTTON_Y - case.y) < 0.01
			and m.ROW_HEIGHT == case.row,
		"Approved metric interpolation at reference"
	)
	check(
		layout.listPanel.AbsolutePosition.X + layout.listPanel.AbsoluteSize.X + ui.MIN_CENTRE_PIXELS
			<= layout.details.AbsolutePosition.X,
		"Machine centre preserved"
	)
	check(
		layout.list.AbsolutePosition.Y + layout.list.AbsoluteSize.Y
			<= layout.back.AbsolutePosition.Y - ui.PANEL_BUTTON_GAP + 0.01,
		"List follows actual height above buttons"
	)
	for _, scroll in { layout.list, layout.body } do
		local p = scroll:FindFirstChildOfClass("UIPadding")
		local maxGrowth = case.width * (config.MOTION.HOVER_SCALE - 1) / 2 + ui.SELECTED_STROKE + ui.OUTLINE_STROKE
		check(
			p.PaddingLeft.Offset >= maxGrowth
				and p.PaddingRight.Offset >= maxGrowth
				and p.PaddingTop.Offset >= maxGrowth
				and p.PaddingBottom.Offset >= maxGrowth,
			"Scroll padding covers growth and strokes"
		)
		check(scroll.VerticalScrollBarInset == Enum.ScrollBarInset.Always, "Scroll bar reserves its own strip")
	end
	local edge = -math.huge
	for _, id in { "ALL", "WEAPONS", "MINING", "SUIT" } do
		local button = layout.filters[id]
		local visual = button.Card
		check(button.AbsoluteSize.Y >= 44, "Filter hit target at least 44")
		check(visual.AbsoluteSize.Y == m.CHIP_HEIGHT, "Filter keeps approved visual height")
		check(
			visual.AnchorPoint == Vector2.new(0.5, 0.5) and visual.Position == UDim2.fromScale(0.5, 0.5),
			"Centered filter visual"
		)
		local x = button.AbsolutePosition.X
		check(x >= edge, "Filters do not overlap")
		edge = x + button.AbsoluteSize.X
		check(
			edge <= layout.listPanel.AbsolutePosition.X + layout.listPanel.AbsoluteSize.X + 0.01,
			"Filters fit their column"
		)
		check(visual.T.TextSize >= 11 and not visual.T.TextWrapped, "Filter label stays on one readable line")
	end
	for _, row in rows do
		check(
			row.root.BackgroundTransparency == 1 and not row.root:FindFirstChildOfClass("UIScale"),
			"Slot is fixed and transparent"
		)
		check(
			row.card.AnchorPoint == Vector2.new(0.5, 0.5) and row.card.Position == UDim2.fromScale(0.5, 0.5),
			"Card scales from centre"
		)
		check(row.name.TextWrapped and row.name.TextSize >= 11, "Row wraps before minimum")
		check(
			row.name.AbsolutePosition.X + row.name.AbsoluteSize.X < row.mark.AbsolutePosition.X,
			"Name cannot touch right mark"
		)
		local bounds = measureText(row.name.Text, row.name.TextSize, row.name.Size.X.Offset)
		check(bounds.Y <= row.name.TextSize * 2 * ui.TEXT_LINE_HEIGHT, "Name uses at most two lines")
	end
	check(
		string.sub(rows[3].name.Text, -#utf8.char(0x2026)) == utf8.char(0x2026) and rows[3].name.TextSize == 11,
		"Overflow ends with Unicode ellipsis at minimum"
	)
	if case.size.X == 1024 then
		check(
			rows[2].name.Text == "Lunar Tech Pickaxe T2" and rows[2].name.TextSize == 19,
			"Tablet long name wraps before shrinking"
		)
	end
	for _, surface in { rows[1].card, layout.back, layout.craft, layout.stock.root, layout.unlock.root, material.root } do
		check(
			surface:FindFirstChildOfClass("UIStroke").BorderStrokePosition == Enum.BorderStrokePosition.Inner,
			"Every control and bar border is inner"
		)
		if surface.Parent == layout.body or surface.Parent == layout.materials then
			check(
				surface.AbsolutePosition.X + surface.AbsoluteSize.X + ui.OUTLINE_STROKE
					< layout.body.AbsolutePosition.X + layout.body.AbsoluteSize.X - layout.body.ScrollBarThickness,
				"Right bar border clears scrollbar"
			)
		end
	end
	layout.description.Text = "A short description."
	task.wait()
	local shortHeight, shortStock = layout.description.AbsoluteSize.Y, layout.stock.root.AbsolutePosition.Y
	layout.description.Text = string.rep("A much longer description with room to wrap safely. ", 30)
	task.wait()
	check(
		layout.description.AutomaticSize == Enum.AutomaticSize.Y
			and layout.body:FindFirstChildOfClass("UIListLayout") ~= nil,
		"Description participates in auto layout"
	)
	check(
		layout.description.AbsoluteSize.Y > shortHeight and layout.stock.root.AbsolutePosition.Y > shortStock,
		"Long description pushes following rows"
	)
	check(
		layout.stock.root.AbsolutePosition.Y
			>= layout.description.AbsolutePosition.Y + layout.description.AbsoluteSize.Y,
		"No description/stock overlap"
	)
	for _, object in gui:GetDescendants() do
		if object:IsA("TextLabel") then
			check(object.TextSize >= 11, "Text minimum across tree")
		end
		check(
			object.Name ~= "Paper"
				and object.Name ~= "Arrows"
				and object.Name ~= "BackHintT"
				and object.Name ~= "CraftHintT",
			"Retired paper decorations and external hints absent"
		)
	end
end
-- Interpolation is piecewise by min(width/1920,height/1080), not by height alone.
local mid = Layout.GetMetrics(Vector2.new(1472, 1000), ui)
check(math.abs(mid.PANEL_WIDTH - 393) < 0.01, "Tablet-desktop midpoint")
check(Layout.GetMetrics(Vector2.new(3840, 2160), ui).PANEL_WIDTH == 456, "Large metrics clamp")
check(Layout.GetMetrics(Vector2.new(844, 300), ui).ROW_HEIGHT == 44, "Small metrics clamp without shrinking touch")

-- Exercise real input bindings with overlapping tweens, not just Select in isolation.
local reveal = Reveal.new(gui, config)
local row, neighbor = rows[1], rows[2]
reveal:BindButton(row.root, row.card)
local originalSlot, originalNeighbor = row.root.Position, neighbor.root.Position
services.UserInputService.GetLastInputType = function(): any
	return Enum.UserInputType.MouseMovement
end
local press = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.Unknown }
local function oneLivePerProperty(): ()
	local seen = {}
	for _, animation in animations do
		if not animation.cancelled then
			seen[animation.object] = seen[animation.object] or {}
			for property in animation.goals do
				check(not seen[animation.object][property], "One live tween per object/property")
				seen[animation.object][property] = true
			end
		end
	end
end
for _ = 1, 12 do
	row.root.MouseEnter:Fire()
	task.wait(0.01)
	row.root.InputBegan:Fire(press)
	oneLivePerProperty()
	task.wait(0.01)
	reveal:Select(row.card, true)
	oneLivePerProperty()
	row.root.InputEnded:Fire(press)
	row.root.MouseLeave:Fire()
	reveal:Select(row.card, false)
	reveal:Select(row.card, true)
	oneLivePerProperty()
end
task.wait(0.4)
check(row.card.FabricatorMenuMotionScale.Scale == 1, "Rapid hover/press/select settles at one")
check(
	row.root.Position == originalSlot and neighbor.root.Position == originalNeighbor,
	"Scaled card never moves layout slots"
)
row.root.MouseEnter:Fire()
task.wait(0.3)
check(row.card.FabricatorMenuMotionScale.Scale == 1.03, "Hover target")
row.root.InputBegan:Fire(press)
task.wait(0.11)
check(row.card.FabricatorMenuMotionScale.Scale == 0.96, "Press target")
reveal:SetReducedMotion(true)
row.root.InputEnded:Fire(press)
row.root.MouseEnter:Fire()
reveal:Select(row.card, true)
check(row.card.FabricatorMenuMotionScale.Scale == 1, "Reduced interactions never scale")
reveal:Details({ layout.top, layout.body }, nil)
check(layout.description.TextTransparency == 0, "Reduced detail state is instant")
reveal:Destroy()
layout.Destroy()
offlineViewport = Vector2.new(1200, 800)
print("Fabricator HUD layout/motion PASS", cases, "checks (offline geometry and tween contracts)")
