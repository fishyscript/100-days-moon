--!strict
-- Offline geometry and motion contracts for the fabricator menu v3 layout.
local Layout, Reveal = loadModule("FabricatorMenuLayout"), loadModule("FabricatorMenuReveal")
local config = loadModule("GameConfig").CRAFTING.MENU
local ui = config.UI
-- v3 sizes text by capped TextScaled labels and never measures, so a slow font download
-- can no longer stall construction (the 2026-10-31 hang).
local originalMeasure = services.TextService.GetTextBoundsAsync
services.TextService.GetTextBoundsAsync = function(): any
	error("Injected unavailable Inter font")
end
local fontOk = pcall(Layout.new, playerGui, config)
assert(fontOk, "Construction must not depend on text measurement")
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
check(Layout.DisplayCopy("GENERATOR LV 3") == "Generator Lv 3", "Title Case leaves numbers alone")
local cards = { layout.NewCard("Short"), layout.NewCard("TwoLines"), layout.NewCard("Overflow") }
for index, card in cards do
	card.root.LayoutOrder = index
	card.root:SetAttribute("RecipeId", card.root.Name)
	card.tagText.Text = "Lv 5"
end
cards[1].name.Text = "Space Knife"
cards[2].name.Text = "Lunar Tech Pickaxe T2"
cards[3].name.Text = string.rep("Long lunar pickaxe description ", 12) .. utf8.char(0x1F319)
local cost = layout.NewCost("Iron")
cost.name.Text, cost.value.Text = "Iron", "3 / 2"
local chip = layout.NewResource("Coal")
chip.name.Text, chip.count.Text = "Coal", "3"
layout.stockValue.Text = "0 Left"
for _, case in
	{
		{ size = Vector2.new(1920, 1080), levels = 320, details = 540, panelY = 118, exitY = 964, compact = false, columns = 4 },
		{ size = Vector2.new(1024, 768), levels = 176, details = 300, panelY = 70, exitY = 694, compact = false, columns = 3 },
		{ size = Vector2.new(844, 390), levels = 124, details = 262, panelY = 46, exitY = 340, compact = true, columns = 4 },
	}
do
	offlineViewport = case.size
	layout.Resize(case.size)
	local m = layout.metrics
	check(
		math.abs(m.LEVELS_WIDTH - case.levels) < 0.01
			and math.abs(m.DETAILS_WIDTH - case.details) < 0.01
			and math.abs(m.PANEL_Y - case.panelY) < 0.01
			and math.abs(m.BUTTON_Y - case.exitY) < 0.01,
		`Draft metrics at the {case.size.X} reference`
	)
	check(layout.compact == case.compact, "Compact details only on the phone reference")
	check(m.CARD_COLUMNS == case.columns, `Draft column count at {case.size.X}`)
	check(
		layout.levelsPanel.AbsolutePosition.X + layout.levelsPanel.AbsoluteSize.X <= layout.grid.AbsolutePosition.X
			and layout.grid.AbsolutePosition.X + layout.grid.AbsoluteSize.X <= layout.details.AbsolutePosition.X,
		"Three columns side by side"
	)
	check(
		layout.details.AbsolutePosition.Y + layout.details.AbsoluteSize.Y <= layout.exit.AbsolutePosition.Y + 0.01,
		"Panels end above Exit"
	)
	check(
		layout.craft.AbsolutePosition.Y + layout.craft.AbsoluteSize.Y
			<= layout.details.AbsolutePosition.Y + layout.details.AbsoluteSize.Y + 0.01,
		"Craft sits inside the details card"
	)
	check(
		layout.body.AbsolutePosition.Y + layout.body.AbsoluteSize.Y <= layout.craft.AbsolutePosition.Y + 0.01,
		"The details body scrolls above Craft instead of running under it"
	)
	local p = layout.list:FindFirstChildOfClass("UIPadding") :: UIPadding
	local maxGrowth = m.CARD_WIDTH * (config.MOTION.HOVER_SCALE - 1) / 2 + ui.SELECTED_STROKE + ui.OUTLINE_STROKE
	check(
		p.PaddingLeft.Offset >= maxGrowth
			and p.PaddingRight.Offset >= maxGrowth
			and p.PaddingTop.Offset >= maxGrowth
			and p.PaddingBottom.Offset >= maxGrowth,
		"Grid padding covers hover growth and strokes"
	)
	for _, scroll in { layout.list, layout.body } do
		check(scroll.VerticalScrollBarInset == Enum.ScrollBarInset.Always, "Scroll bar reserves its own strip")
	end
	local cells = layout.list:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout
	local gridInner = m.GRID_WIDTH - p.PaddingLeft.Offset - p.PaddingRight.Offset - m.SCROLLBAR
	check(
		cells.CellSize.X.Offset * m.CARD_COLUMNS + cells.CellPadding.X.Offset * (m.CARD_COLUMNS - 1) <= gridInner + 0.5,
		"Card columns fit the grid"
	)
	for _, tab in layout.tabs do
		check(tab.root.AbsoluteSize.Y >= 44, "Tab hit target at least 44")
		check(
			tab.card.AnchorPoint == Vector2.new(0.5, 0.5) and tab.card.Position == UDim2.fromScale(0.5, 0.5),
			"Tab visual scales from the centre"
		)
		check(
			tab.level.AbsolutePosition.X + tab.level.AbsoluteSize.X <= tab.lock.AbsolutePosition.X + 0.01,
			"Tab text never runs under the lock"
		)
	end
	for _, card in cards do
		check(
			card.root.BackgroundTransparency == 1 and not card.root:FindFirstChildOfClass("UIScale"),
			"Slot is fixed and transparent"
		)
		check(
			card.card.AnchorPoint == Vector2.new(0.5, 0.5) and card.card.Position == UDim2.fromScale(0.5, 0.5),
			"Card scales from the centre"
		)
		local constraint = card.name:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
		check(
			card.name.TextWrapped
				and card.name.TextScaled
				and constraint.MinTextSize == ui.MIN_TEXT_PIXELS
				and constraint.MaxTextSize == math.max(ui.MIN_TEXT_PIXELS, math.floor(m.CARD_TEXT)),
			"Card names wrap, then shrink no smaller than the floor"
		)
		check(
			card.model.AbsolutePosition.Y + card.model.AbsoluteSize.Y <= card.name.AbsolutePosition.Y + 0.01,
			"The name sits under the preview"
		)
	end
	for _, surface in { cards[1].card, layout.tabs[1].card, layout.exit, layout.craft, layout.stock, cost.root, chip.root } do
		check(
			(surface:FindFirstChildOfClass("UIStroke") :: UIStroke).BorderStrokePosition
				== Enum.BorderStrokePosition.Inner,
			"Every control and bar border is inner"
		)
	end
	check(
		cost.root.AbsolutePosition.X + cost.root.AbsoluteSize.X + ui.OUTLINE_STROKE
			< layout.body.AbsolutePosition.X + layout.body.AbsoluteSize.X - layout.body.ScrollBarThickness + 0.01,
		"Cost row border clears the scrollbar"
	)
	check(layout.stock.Visible == not case.compact and layout.stockInline.Visible == case.compact, "Stock placement")
	check(
		chip.root:FindFirstChildOfClass("UIListLayout") == nil
			and chip.root:FindFirstChild("OuterEdge") ~= nil
			and chip.content:FindFirstChildOfClass("UIListLayout") ~= nil,
		"The chip's outline is an overlay, not a laid-out item"
	)
	layout.description.Text = "A short description."
	task.wait()
	local shortHeight, shortCosts = layout.description.AbsoluteSize.Y, layout.costs.AbsolutePosition.Y
	layout.description.Text = string.rep("A much longer description with room to wrap safely. ", 30)
	task.wait()
	check(
		layout.description.AutomaticSize == Enum.AutomaticSize.Y
			and layout.body:FindFirstChildOfClass("UIListLayout") ~= nil,
		"Description participates in auto layout"
	)
	check(
		layout.description.AbsoluteSize.Y > shortHeight and layout.costs.AbsolutePosition.Y > shortCosts,
		"Long description pushes the costs down"
	)
	check(
		layout.costs.AbsolutePosition.Y >= layout.description.AbsolutePosition.Y + layout.description.AbsoluteSize.Y,
		"No description/costs overlap"
	)
	for _, object in gui:GetDescendants() do
		if object:IsA("TextLabel") then
			check(object.TextSize >= 11, "Text minimum across tree")
		end
		check(
			object.Name ~= "Paper" and object.Name ~= "FiltersH" and object.Name ~= "TopInfoH",
			"Retired v1/v2 pieces are absent"
		)
	end
end
-- Interpolation is piecewise by min(width / 1920, height / 1080), not by height alone.
local mid = Layout.GetMetrics(Vector2.new(1472, 1000), ui)
check(math.abs(mid.LEVELS_WIDTH - 248) < 0.01, "Tablet-desktop midpoint")
check(Layout.GetMetrics(Vector2.new(3840, 2160), ui).LEVELS_WIDTH == 320, "Large metrics clamp")
local small = Layout.GetMetrics(Vector2.new(844, 300), ui)
check(small.TAB_HEIGHT == 44 and small.CRAFT_HEIGHT == 44, "Small metrics clamp without shrinking touch")
local narrow = Layout.GetMetrics(Vector2.new(667, 375), ui)
check(
	narrow.GRID_WIDTH >= ui.MIN_GRID_PIXELS - 0.5 and narrow.LEVELS_WIDTH >= 124 * ui.MIN_COLUMN_SCALE - 0.5,
	"Narrow phones shrink the side columns to keep the grid usable"
)

-- A level that would overflow its grid gets an extra column instead of a scroll.
layout.cardCount = 4
layout.Resize(Vector2.new(1365, 768))
check(layout.metrics.CARD_COLUMNS == 4, "Four cards fit one row in a 1365 x 768 window")
layout.cardCount = 0
layout.Resize(Vector2.new(1365, 768))
check(layout.metrics.CARD_COLUMNS == 3, "Without cards the column count follows the card width")
layout.cardCount = 4
layout.Resize(Vector2.new(1024, 768))
check(layout.metrics.CARD_COLUMNS == 3, "The tablet keeps three columns: two rows fit")
-- Short phones: the five tabs shrink their gap to stay inside the level column.
offlineViewport = Vector2.new(780, 360)
layout.Resize(offlineViewport)
local lastTab = layout.tabs[#layout.tabs].root
check(
	lastTab.AbsolutePosition.Y + lastTab.AbsoluteSize.Y
		<= layout.levelsPanel.AbsolutePosition.Y + layout.levelsPanel.AbsoluteSize.Y + 0.5,
	"Five tabs fit the level column on a 360 px phone"
)
check(lastTab.AbsoluteSize.Y >= 44, "Short-phone tabs keep the touch floor")
offlineViewport = Vector2.new(844, 390)
layout.Resize(offlineViewport)
-- Exercise real input bindings with overlapping tweens, not just Select in isolation.
local reveal = Reveal.new(gui, config)
local card, neighbor = cards[1], cards[2]
reveal:BindButton(card.root, card.card)
local originalSlot, originalNeighbor = card.root.Position, neighbor.root.Position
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
	card.root.MouseEnter:Fire()
	task.wait(0.01)
	card.root.InputBegan:Fire(press)
	oneLivePerProperty()
	task.wait(0.01)
	reveal:Select(card.card, true)
	oneLivePerProperty()
	card.root.InputEnded:Fire(press)
	card.root.MouseLeave:Fire()
	reveal:Select(card.card, false)
	reveal:Select(card.card, true)
	oneLivePerProperty()
end
task.wait(0.4)
check(card.card.FabricatorMenuMotionScale.Scale == 1, "Rapid hover/press/select settles at one")
check(card.root.Position == originalSlot and neighbor.root.Position == originalNeighbor, "Scaled card never moves slots")
card.root.MouseEnter:Fire()
task.wait(0.3)
check(card.card.FabricatorMenuMotionScale.Scale == config.MOTION.HOVER_SCALE, "Hover target")
card.root.InputBegan:Fire(press)
task.wait(0.11)
check(card.card.FabricatorMenuMotionScale.Scale == config.MOTION.PRESS_SCALE, "Press target")
local tab = layout.tabs[2]
reveal:BindButton(tab.root, tab.card)
tab.root.MouseEnter:Fire()
task.wait(0.3)
check(tab.card.FabricatorMenuMotionScale.Scale == config.MOTION.HOVER_SCALE, "Tabs hover like cards")
tab.root.MouseLeave:Fire()
reveal:SetReducedMotion(true)
card.root.InputEnded:Fire(press)
card.root.MouseEnter:Fire()
reveal:Select(card.card, true)
check(card.card.FabricatorMenuMotionScale.Scale == 1, "Reduced interactions never scale")
reveal:Details({ layout.body }, nil)
check(layout.description.TextTransparency == 0, "Reduced detail state is instant")
reveal:Destroy()
layout.Destroy()
offlineViewport = Vector2.new(1200, 800)
print("Fabricator HUD layout/motion PASS", cases, "checks (offline geometry and tween contracts)")
