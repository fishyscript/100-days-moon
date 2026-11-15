--!strict
-- Builds the fabricator menu v3 tree in code (docs/specs/fabricator-menu-v3.md, Figma draft
-- approved 2026-11-15). Instance names follow the Figma layers. FabricatorMenuView paints it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
type Config = typeof(require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU)
type UIConfig = typeof(require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU.UI)
export type Metrics = { [string]: number }
export type Resource = {
	root: Frame,
	content: Frame,
	icon: ImageLabel,
	name: TextLabel,
	count: TextLabel,
	layout: UIListLayout,
	padding: UIPadding,
}
export type Tab = {
	root: ImageButton,
	card: Frame,
	stroke: UIStroke,
	level: TextLabel,
	sub: TextLabel,
	dot: ImageLabel,
	lock: ImageLabel,
}
export type Card = {
	root: ImageButton,
	card: Frame,
	stroke: UIStroke,
	selected: Frame,
	model: Frame,
	icon: ImageLabel,
	name: TextLabel,
	mark: Frame,
	tag: Frame,
	tagText: TextLabel,
	dot: ImageLabel,
}
export type Cost = {
	root: Frame,
	icon: ImageLabel,
	name: TextLabel,
	value: TextLabel,
	dot: ImageLabel,
	track: Frame,
	fill: Frame,
}
export type Layout = {
	gui: ScreenGui,
	dim: Frame,
	main: Frame,
	resources: Frame,
	chips: Frame,
	levelsPanel: Frame,
	levelsTitle: TextLabel,
	levelsSub: TextLabel,
	tabs: { Tab },
	grid: Frame,
	gridTitle: TextLabel,
	gridSub: TextLabel,
	list: ScrollingFrame,
	details: Frame,
	body: ScrollingFrame,
	kind: TextLabel,
	badge: Frame,
	badgeText: TextLabel,
	title: TextLabel,
	model: Frame,
	icon: ImageLabel,
	description: TextLabel,
	stock: Frame,
	stockValue: TextLabel,
	stockInline: TextLabel,
	costs: Frame,
	craft: ImageButton,
	craftText: TextLabel,
	exit: ImageButton,
	exitText: TextLabel,
	metrics: Metrics,
	compact: boolean,
	-- Cards on the largest visible level; FabricatorMenuView sets it before each resize.
	cardCount: number,
	beforeResize: (() -> ())?,
	afterResize: (() -> ())?,
	NewResource: (string) -> Resource,
	NewCard: (string) -> Card,
	NewCost: (string) -> Cost,
	Resize: (Vector2?) -> (),
	Destroy: () -> (),
}
local Layout = {}

-- Interpolates the PHONE, TABLET and DESKTOP knots by min(width / 1920, height / 1080), then
-- derives the panel heights, the column widths and the compact flag. CraftingFlowController
-- reuses BUTTON_*, TOAST_*, PILL_* and SIDE_MARGIN for its Output-stage exit and toast.
function Layout.GetMetrics(size: Vector2, config: UIConfig): Metrics
	local phone, tablet, desktop = config.PHONE :: Metrics, config.TABLET :: Metrics, config.DESKTOP :: Metrics
	local factor = math.min(size.X / desktop.WIDTH, size.Y / desktop.HEIGHT)
	local phoneFactor = math.min(phone.WIDTH / desktop.WIDTH, phone.HEIGHT / desktop.HEIGHT)
	local tabletFactor = math.min(tablet.WIDTH / desktop.WIDTH, tablet.HEIGHT / desktop.HEIGHT)
	local low, high =
		if factor <= tabletFactor then phone else tablet, if factor <= tabletFactor then tablet else desktop
	local from, to =
		if factor <= tabletFactor then phoneFactor else tabletFactor, if factor <= tabletFactor then tabletFactor else 1
	local t = math.clamp((factor - from) / (to - from), 0, 1)
	local result: Metrics = {}
	for key, value in low do
		result[key] = value + (high[key] - value) * t
	end
	result.BUTTON_HEIGHT = math.max(config.MIN_TARGET_PIXELS, result.BUTTON_HEIGHT)
	result.TAB_HEIGHT = math.max(config.MIN_TARGET_PIXELS, result.TAB_HEIGHT)
	result.CRAFT_HEIGHT = math.max(config.MIN_TARGET_PIXELS, result.CRAFT_HEIGHT)
	result.BUTTON_Y = size.Y - result.BUTTON_BOTTOM - result.BUTTON_HEIGHT
	result.PANEL_HEIGHT = math.max(0, result.BUTTON_Y - result.PANEL_BOTTOM_GAP - result.PANEL_Y)
	local available = math.max(0, size.X - result.SIDE_MARGIN * 2 - result.COLUMN_GAP * 2)
	local sides = result.LEVELS_WIDTH + result.DETAILS_WIDTH
	local scale = math.clamp((available - config.MIN_GRID_PIXELS) / math.max(1, sides), config.MIN_COLUMN_SCALE, 1)
	result.LEVELS_WIDTH *= scale
	result.DETAILS_WIDTH *= scale
	result.GRID_WIDTH = math.max(0, available - result.LEVELS_WIDTH - result.DETAILS_WIDTH)
	result.COMPACT = if size.Y < config.COMPACT_MAX_HEIGHT then 1 else 0
	return result
end

local function frame(parent: Instance, name: string): Frame
	local object = Instance.new("Frame")
	object.Name, object.BackgroundTransparency, object.BorderSizePixel = name, 1, 0
	object.Parent = parent
	return object
end
local function image(parent: Instance, name: string, asset: string): ImageLabel
	local object = Instance.new("ImageLabel")
	object.Name, object.BackgroundTransparency, object.BorderSizePixel = name, 1, 0
	object.Image, object.ScaleType, object.Size = asset, Enum.ScaleType.Fit, UDim2.fromScale(1, 1)
	object.Parent = parent
	return object
end
local function text(parent: Instance, name: string, copy: string, ui: UIConfig, weight: Enum.FontWeight?): TextLabel
	local object = Instance.new("TextLabel")
	object.Name, object.Text, object.BackgroundTransparency = name, copy, 1
	object.FontFace = Font.new(ui.FONT_ASSET, weight or Enum.FontWeight.Heavy)
	object.TextColor3, object.TextStrokeTransparency = ui.COLORS.WHITE, 1
	object.TextSize, object.TextScaled, object.TextTruncate = ui.MIN_TEXT_PIXELS, false, Enum.TextTruncate.AtEnd
	object.TextXAlignment = Enum.TextXAlignment.Left
	object.Size, object.Parent = UDim2.fromScale(1, 1), parent
	return object
end
local function box(object: GuiObject, x: number, y: number, width: number, height: number): ()
	object.Position, object.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(width, height)
end
local function corner(object: GuiObject, radius: UDim): ()
	local value = Instance.new("UICorner")
	value.CornerRadius, value.Parent = radius, object
end
local function listLayout(parent: Instance, horizontal: boolean?): UIListLayout
	local value = Instance.new("UIListLayout")
	value.SortOrder = Enum.SortOrder.LayoutOrder
	value.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	value.Parent = parent
	return value
end
local function padding(parent: Instance): UIPadding
	local value = Instance.new("UIPadding")
	value.Parent = parent
	return value
end
local function setPadding(value: UIPadding, left: number, right: number, top: number, bottom: number): ()
	value.PaddingLeft, value.PaddingRight = UDim.new(0, left), UDim.new(0, right)
	value.PaddingTop, value.PaddingBottom = UDim.new(0, top), UDim.new(0, bottom)
end
-- Scaled text shrinks to its box, capped at the metric size (the HUD's TextScaled rule).
local function fit(label: TextLabel, maximum: number, ui: UIConfig): ()
	local size = math.max(ui.MIN_TEXT_PIXELS, math.floor(maximum))
	label.TextSize, label.TextScaled = size, true
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	constraint.MinTextSize, constraint.MaxTextSize, constraint.Parent = ui.MIN_TEXT_PIXELS, size, label
end
local function fixed(label: TextLabel, size: number, ui: UIConfig): ()
	label.TextScaled, label.TextSize = false, math.max(ui.MIN_TEXT_PIXELS, math.floor(size))
end

-- The HUD surface: a dark fill, an inner light frame, and a thin dark outer edge.
function Layout.StyleSurface(object: GuiObject, ui: UIConfig, radius: number, thickness: number): UIStroke
	object.BackgroundColor3, object.BackgroundTransparency, object.BorderSizePixel =
		ui.COLORS.BLACK, ui.ALPHA.ROW_IDLE, 0
	corner(object, UDim.new(0, radius))
	local stroke = Instance.new("UIStroke")
	stroke.Name, stroke.ApplyStrokeMode = "Border", Enum.ApplyStrokeMode.Border
	stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	stroke.Color, stroke.Transparency, stroke.Thickness = ui.COLORS.WHITE, ui.ALPHA.FRAME, thickness
	stroke.Parent = object
	local edge = frame(object, "OuterEdge")
	edge.Size = UDim2.fromScale(1, 1)
	corner(edge, UDim.new(0, radius))
	local outline = Instance.new("UIStroke")
	outline.BorderStrokePosition = Enum.BorderStrokePosition.Outer
	outline.Color, outline.Transparency, outline.Thickness = ui.COLORS.BLACK, ui.ALPHA.OUTLINE, ui.OUTLINE_STROKE
	outline.Parent = edge
	return stroke
end
-- The light status bar (the HUD's O2 meter): white fill, solid inner frame, dark text on top.
local function styleBar(object: GuiObject, ui: UIConfig): UIStroke
	local stroke = Layout.StyleSurface(object, ui, ui.BAR_RADIUS, ui.BAR_STROKE)
	object.BackgroundColor3, object.BackgroundTransparency, stroke.Transparency =
		ui.COLORS.WHITE, ui.ALPHA.STATUS_BAR, 0
	return stroke
end

-- Title Case like the HUD's copy ("Out of Stock"): short joining words stay lower case.
local MINOR_WORDS = { a = true, an = true, ["and"] = true, at = true, ["for"] = true, of = true, the = true, to = true }
function Layout.DisplayCopy(copy: string): string
	local first = true
	return (
		string.gsub(copy, "%a[%w]*", function(word: string): string
			local lower = string.lower(word)
			local keep = not first and MINOR_WORDS[lower] == true
			first = false
			return if keep then lower else string.upper(string.sub(word, 1, 1)) .. string.sub(lower, 2)
		end)
	)
end

function Layout.InputLabel(preferred: Enum.PreferredInput, action: string, config: Config): string
	local copy: { [string]: any } = config.TEXT
	local prefix = if preferred == Enum.PreferredInput.KeyboardAndMouse
		then "KEYBOARD_"
		elseif preferred == Enum.PreferredInput.Gamepad then "GAMEPAD_"
		else ""
	return if prefix ~= "" and copy[prefix .. action] then copy[prefix .. action] else Layout.DisplayCopy(copy[action])
end

local function scroll(parent: Instance, name: string, ui: UIConfig): ScrollingFrame
	local value = Instance.new("ScrollingFrame")
	value.Name, value.BackgroundTransparency, value.BorderSizePixel = name, 1, 0
	value.CanvasSize, value.AutomaticCanvasSize = UDim2.fromScale(0, 0), Enum.AutomaticSize.Y
	value.ScrollingDirection, value.ScrollBarImageColor3 = Enum.ScrollingDirection.Y, ui.COLORS.WHITE
	value.VerticalScrollBarInset, value.HorizontalScrollBarInset =
		Enum.ScrollBarInset.Always, Enum.ScrollBarInset.Always
	value.ClipsDescendants, value.Parent = true, parent
	return value
end
-- A fixed input slot with a centred visual Card, so hover and press scale about the centre
-- and neighbours never move (the v2 pattern FabricatorMenuReveal relies on).
local function slot(parent: Instance, name: string, ui: UIConfig, radius: number): (ImageButton, Frame, UIStroke)
	local root = Instance.new("ImageButton")
	root.Name, root.Image, root.BackgroundTransparency = name, "", 1
	root.AutoButtonColor, root.Selectable, root.Parent = false, true, parent
	local minimum = Instance.new("UISizeConstraint")
	minimum.Name, minimum.MinSize, minimum.Parent = "FabricatorTouchMinimum", Vector2.new(0, ui.MIN_TARGET_PIXELS), root
	local card = frame(root, "Card")
	card.AnchorPoint, card.Position, card.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
	return root, card, Layout.StyleSurface(card, ui, radius, ui.ROW_STROKE)
end
local function button(parent: Instance, name: string, copy: string, ui: UIConfig): (ImageButton, TextLabel)
	local root = Instance.new("ImageButton")
	root.Name, root.Image = name, ""
	root.AutoButtonColor, root.Selectable, root.Parent = false, true, parent
	local minimum = Instance.new("UISizeConstraint")
	minimum.Name, minimum.MinSize, minimum.Parent = "FabricatorTouchMinimum", Vector2.new(0, ui.MIN_TARGET_PIXELS), root
	Layout.StyleSurface(root, ui, ui.BUTTON_RADIUS, ui.BUTTON_STROKE)
	local label = text(root, "T", copy, ui)
	label.TextXAlignment = Enum.TextXAlignment.Center
	return root, label
end

local function build(gui: ScreenGui, playerGui: PlayerGui, config: Config): Layout
	local ui, art, colors, copy = config.UI, config.UI.ASSETS, config.UI.COLORS, config.TEXT
	gui.Name, gui.ResetOnSpawn, gui.Enabled = config.SCREEN_GUI_NAME, false, false
	gui.IgnoreGuiInset, gui.ScreenInsets = true, Enum.ScreenInsets.DeviceSafeInsets
	gui.SafeAreaCompatibility, gui.ClipToDeviceSafeArea = Enum.SafeAreaCompatibility.None, true
	gui.ZIndexBehavior, gui.DisplayOrder = Enum.ZIndexBehavior.Sibling, ui.DISPLAY_ORDER
	local dim = frame(gui, "DimF")
	dim.Size, dim.BackgroundColor3, dim.BackgroundTransparency, dim.ZIndex =
		UDim2.fromScale(1, 1), colors.BLACK, ui.ALPHA.DIM, 0
	local main = frame(gui, "Main")
	main.Size, main.ZIndex = UDim2.fromScale(1, 1), 1

	-- Resource bar: the open level's materials between the HUD's brush lines.
	local resources = frame(main, "ResourcesF")
	local resourcesLayout = listLayout(resources, true)
	resourcesLayout.HorizontalAlignment, resourcesLayout.VerticalAlignment =
		Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center
	local lineL = image(resources, "LineL", art.LINE_LEFT)
	local chips = frame(resources, "ChipsH")
	local lineR = image(resources, "LineR", art.LINE_RIGHT)
	lineL.LayoutOrder, chips.LayoutOrder, lineR.LayoutOrder = 1, 2, 3
	lineL.ScaleType, lineR.ScaleType = Enum.ScaleType.Stretch, Enum.ScaleType.Stretch
	chips.AutomaticSize = Enum.AutomaticSize.X
	local chipsLayout = listLayout(chips, true)
	chipsLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	-- Level tabs.
	local levelsPanel = frame(main, "LevelsF")
	local levelsLayout = listLayout(levelsPanel)
	local levelsTitle = text(levelsPanel, "HeadingT", copy.LEVELS_TITLE, ui)
	local levelsSub = text(levelsPanel, "SubT", copy.LEVELS_SUBTITLE, ui, Enum.FontWeight.SemiBold)
	local levelsLine = image(levelsPanel, "Line", art.UNDERLINE)
	local tabList = frame(levelsPanel, "ListH")
	levelsTitle.LayoutOrder, levelsSub.LayoutOrder, levelsLine.LayoutOrder, tabList.LayoutOrder = 1, 2, 3, 4
	levelsSub.TextTransparency, levelsLine.ScaleType = ui.ALPHA.TEXT_SOFT, Enum.ScaleType.Stretch
	local tabsLayout = listLayout(tabList)
	local tabsPadding = padding(tabList)
	local tabs: { Tab } = {}
	for level = 1, ui.LEVEL_COUNT do
		local root, card, stroke = slot(tabList, `Level{level}`, ui, ui.ROW_RADIUS)
		root.LayoutOrder = level
		root:SetAttribute("Level", level)
		local levelText = text(card, "LevelT", string.format(copy.LEVEL_NAME, level), ui)
		local subText = text(card, "SubT", "", ui, Enum.FontWeight.SemiBold)
		local mark = frame(card, "MarkH")
		mark.Size = UDim2.fromScale(1, 1)
		local dot, lock = image(mark, "Dot", art.DOT), image(mark, "LockI", art.LOCK)
		dot.ImageColor3 = colors.GREEN
		table.insert(
			tabs,
			{ root = root, card = card, stroke = stroke, level = levelText, sub = subText, dot = dot, lock = lock }
		)
	end

	-- Card grid for the open level.
	local grid = frame(main, "GridF")
	local gridLayout = listLayout(grid)
	local gridTitle = text(grid, "HeadingT", "", ui)
	local gridSub = text(grid, "SubT", "", ui, Enum.FontWeight.SemiBold)
	local gridLine = image(grid, "Line", art.UNDERLINE)
	local list = scroll(grid, "ScrollingFrame", ui)
	gridTitle.LayoutOrder, gridSub.LayoutOrder, gridLine.LayoutOrder, list.LayoutOrder = 1, 2, 3, 4
	gridSub.TextTransparency, gridLine.ScaleType = ui.ALPHA.TEXT_SOFT, Enum.ScaleType.Stretch
	local cells = Instance.new("UIGridLayout")
	cells.SortOrder, cells.FillDirection = Enum.SortOrder.LayoutOrder, Enum.FillDirection.Horizontal
	cells.Parent = list
	local listPadding = padding(list)

	-- Details card.
	local details = frame(main, "DetailsF")
	details.BackgroundColor3, details.BackgroundTransparency = colors.BLACK, ui.ALPHA.PANEL
	corner(details, UDim.new(0, ui.PANEL_RADIUS))
	local detailsEdge = Instance.new("UIStroke")
	detailsEdge.Name, detailsEdge.ApplyStrokeMode = "Border", Enum.ApplyStrokeMode.Border
	detailsEdge.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	detailsEdge.Color, detailsEdge.Transparency, detailsEdge.Thickness =
		colors.WHITE, ui.ALPHA.PANEL_EDGE, ui.PANEL_STROKE
	detailsEdge.Parent = details
	local body = scroll(details, "BodyH", ui)
	-- Keeps the bars' one-pixel outer edge inside the clip on every side.
	local bodyInset = ui.OUTLINE_STROKE + ui.SCROLL_EDGE_PIXELS
	setPadding(padding(body), bodyInset, bodyInset, bodyInset, bodyInset)
	local bodyLayout = listLayout(body)
	local top = frame(body, "TopH")
	top.LayoutOrder, top.AutomaticSize = 1, Enum.AutomaticSize.Y
	local topLayout = listLayout(top)
	local info = frame(top, "InfoH")
	info.AutomaticSize = Enum.AutomaticSize.Y
	local infoLayout = listLayout(info)
	local typeRow = frame(info, "TypeRowH")
	typeRow.LayoutOrder = 1
	local kind = text(typeRow, "TypeT", "", ui)
	kind.TextTransparency = ui.ALPHA.TEXT_SOFT
	local badge = frame(typeRow, "LevelBadge")
	badge.AnchorPoint, badge.Position, badge.AutomaticSize =
		Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5), Enum.AutomaticSize.X
	badge.BackgroundColor3, badge.BackgroundTransparency = colors.WHITE, ui.ALPHA.ROW_SELECTED
	corner(badge, UDim.new(0.5, 0))
	local badgePadding = padding(badge)
	local badgeText = text(badge, "T", "", ui)
	badgeText.AutomaticSize, badgeText.TextTruncate, badgeText.TextColor3 =
		Enum.AutomaticSize.X, Enum.TextTruncate.None, colors.DARK
	local title = text(info, "NameT", "", ui)
	title.LayoutOrder, title.TextWrapped, title.TextTruncate, title.AutomaticSize =
		2, true, Enum.TextTruncate.None, Enum.AutomaticSize.Y
	local underline = image(info, "Underline", art.UNDERLINE)
	underline.LayoutOrder, underline.ScaleType = 3, Enum.ScaleType.Stretch
	local model = frame(top, "ModelM")
	model.BackgroundColor3, model.BackgroundTransparency = colors.WHITE, ui.ALPHA.MODEL_IDLE
	corner(model, UDim.new(0, ui.MODEL_RADIUS))
	local icon = image(model, "IconI", "")
	icon.AnchorPoint, icon.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	local description = text(body, "DescriptionT", "", ui, Enum.FontWeight.SemiBold)
	description.LayoutOrder, description.AutomaticSize, description.TextWrapped, description.TextTruncate =
		2, Enum.AutomaticSize.Y, true, Enum.TextTruncate.None
	description.TextYAlignment = Enum.TextYAlignment.Top
	local stock = frame(body, "StockT")
	stock.LayoutOrder = 3
	styleBar(stock, ui)
	local stockName = text(stock, "NameT", copy.STOCK_TITLE, ui)
	local stockValue = text(stock, "ValueT", "", ui)
	stockName.TextColor3, stockValue.TextColor3, stockValue.TextXAlignment =
		colors.DARK, colors.DARK, Enum.TextXAlignment.Right
	local costs = frame(body, "CostsH")
	costs.LayoutOrder, costs.AutomaticSize = 4, Enum.AutomaticSize.Y
	local costsLayout = listLayout(costs)
	local header = frame(costs, "HeaderH")
	header.LayoutOrder = 0
	local costsTitle = text(header, "HeadingT", copy.COSTS_TITLE, ui)
	costsTitle.TextTransparency = ui.ALPHA.TEXT_SOFT
	local stockInline = text(header, "StockT", "", ui)
	stockInline.TextXAlignment = Enum.TextXAlignment.Right
	local craft, craftText = button(details, "CraftB", copy.CRAFT, ui)
	local exit, exitText = button(gui, "ExitB", copy.EXIT, ui)
	exit.AnchorPoint, exit.ZIndex = Vector2.new(0.5, 0.5), 2
	exit.BackgroundColor3, exit.BackgroundTransparency = colors.EXIT_FILL, ui.ALPHA.EXIT_FILL
	local exitStroke = exit:FindFirstChild("Border") :: UIStroke
	exitStroke.Color, exitStroke.Transparency = colors.RED, 0

	local resourceRows: { Resource } = {}
	local cardRows: { Card } = {}
	local costRows: { Cost } = {}
	local refs: Layout
	local function newResource(name: string): Resource
		local root = frame(chips, name)
		root.AutomaticSize = Enum.AutomaticSize.X
		styleBar(root, ui)
		-- The list layout lives on an inner frame so the bar's OuterEdge stays a full-size
		-- overlay instead of being laid out as the first item.
		local content = frame(root, "ContentH")
		content.AutomaticSize, content.Size = Enum.AutomaticSize.X, UDim2.fromScale(0, 1)
		local layout = listLayout(content, true)
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		local inset = padding(content)
		local iconImage = image(content, "IconI", "")
		local label = text(content, "NameT", "", ui, Enum.FontWeight.SemiBold)
		local count = text(content, "CountT", "", ui)
		iconImage.LayoutOrder, label.LayoutOrder, count.LayoutOrder = 1, 2, 3
		for _, value in { label, count } do
			value.AutomaticSize, value.TextTruncate, value.TextColor3 =
				Enum.AutomaticSize.X, Enum.TextTruncate.None, colors.DARK
		end
		local row: Resource = {
			root = root,
			content = content,
			icon = iconImage,
			name = label,
			count = count,
			layout = layout,
			padding = inset,
		}
		table.insert(resourceRows, row)
		return row
	end
	local function newCard(name: string): Card
		local root, card, stroke = slot(list, name, ui, ui.ROW_RADIUS)
		-- Guidance reads this direct-child flag; it is not a second visible surface.
		local selected = frame(root, "Selected")
		selected.Size, selected.Visible = UDim2.fromScale(0, 0), false
		local modelFrame = frame(card, "ModelM")
		modelFrame.BackgroundColor3, modelFrame.BackgroundTransparency = colors.WHITE, ui.ALPHA.MODEL_IDLE
		corner(modelFrame, UDim.new(0, ui.MODEL_RADIUS))
		local iconImage = image(modelFrame, "IconI", "")
		iconImage.AnchorPoint, iconImage.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
		local label = text(card, "NameT", "", ui)
		label.TextXAlignment, label.TextWrapped, label.TextTruncate =
			Enum.TextXAlignment.Center, true, Enum.TextTruncate.None
		label.LineHeight = ui.TEXT_LINE_HEIGHT
		local mark = frame(modelFrame, "MarkH")
		local markLayout = listLayout(mark, true)
		markLayout.HorizontalAlignment, markLayout.VerticalAlignment =
			Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center
		local tag = frame(mark, "TagF")
		tag.AutomaticSize, tag.BackgroundColor3, tag.BackgroundTransparency =
			Enum.AutomaticSize.X, colors.BLACK, ui.ALPHA.TAG
		corner(tag, UDim.new(0.5, 0))
		padding(tag)
		local tagText = text(tag, "T", "", ui)
		tagText.AutomaticSize, tagText.TextTruncate = Enum.AutomaticSize.X, Enum.TextTruncate.None
		local dot = image(mark, "Dot", art.DOT)
		dot.ImageColor3, tag.LayoutOrder, dot.LayoutOrder = colors.GREEN, 1, 2
		local row: Card = {
			root = root,
			card = card,
			stroke = stroke,
			selected = selected,
			model = modelFrame,
			icon = iconImage,
			name = label,
			mark = mark,
			tag = tag,
			tagText = tagText,
			dot = dot,
		}
		table.insert(cardRows, row)
		return row
	end
	local function newCost(name: string): Cost
		local root = frame(costs, name)
		styleBar(root, ui)
		local iconImage = image(root, "IconI", "")
		local label = text(root, "NameT", "", ui)
		label.TextColor3 = colors.DARK
		local valueH = frame(root, "ValueH")
		local valueLayout = listLayout(valueH, true)
		valueLayout.HorizontalAlignment, valueLayout.VerticalAlignment =
			Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center
		local dot, value = image(valueH, "Dot", art.DOT), text(valueH, "ValueT", "", ui)
		dot.LayoutOrder, value.LayoutOrder = 1, 2
		value.AutomaticSize, value.TextTruncate, value.TextColor3 =
			Enum.AutomaticSize.X, Enum.TextTruncate.None, colors.DARK
		local track = frame(root, "Track")
		track.BackgroundColor3, track.BackgroundTransparency, track.ClipsDescendants =
			colors.BLACK, ui.ALPHA.TRACK, true
		corner(track, UDim.new(0.5, 0))
		local fill = frame(track, "Fill")
		fill.BackgroundTransparency = 0
		corner(fill, UDim.new(0.5, 0))
		local row: Cost =
			{ root = root, icon = iconImage, name = label, value = value, dot = dot, track = track, fill = fill }
		table.insert(costRows, row)
		return row
	end

	local growth = math.max(config.MOTION.HOVER_SCALE, config.MOTION.SELECTION_SCALE) - 1
	local function resize(size: Vector2?): ()
		local viewport = size or main.AbsoluteSize
		local m = Layout.GetMetrics(viewport, ui)
		local compact = m.COMPACT == 1
		refs.metrics, refs.compact = m, compact

		-- Resource bar.
		box(resources, 0, m.RES_Y, viewport.X, m.RES_HEIGHT)
		resourcesLayout.Padding = UDim.new(0, m.RES_LINE_GAP)
		local lineWidth = math.max(0, math.min(m.TOP_LINE_WIDTH, viewport.X / 4))
		lineL.Size, lineR.Size =
			UDim2.fromOffset(lineWidth, m.TOP_LINE_HEIGHT), UDim2.fromOffset(lineWidth, m.TOP_LINE_HEIGHT)
		chips.Size, chipsLayout.Padding = UDim2.fromOffset(0, m.RES_HEIGHT), UDim.new(0, m.RES_GAP)
		for _, row in resourceRows do
			row.root.Size = UDim2.fromOffset(0, m.RES_HEIGHT)
			row.layout.Padding = UDim.new(0, m.RES_INNER_GAP)
			setPadding(row.padding, m.RES_PAD * 0.6, m.RES_PAD + 2, 0, 0)
			row.icon.Size = UDim2.fromOffset(m.RES_ICON, m.RES_ICON)
			for _, label in { row.name, row.count } do
				label.Size = UDim2.fromOffset(0, m.RES_HEIGHT)
				fixed(label, m.RES_TEXT, ui)
			end
		end

		-- Level tabs.
		box(levelsPanel, m.SIDE_MARGIN, m.PANEL_Y, m.LEVELS_WIDTH, m.PANEL_HEIGHT)
		levelsLayout.Padding = UDim.new(0, m.HEADING_GAP)
		levelsTitle.Size = UDim2.fromOffset(m.LEVELS_WIDTH, math.ceil(m.HEADING_TEXT * 1.2))
		fit(levelsTitle, m.HEADING_TEXT, ui)
		levelsSub.Visible = not compact
		levelsSub.Size = UDim2.fromOffset(m.LEVELS_WIDTH, math.ceil(m.SUB_TEXT * 1.3))
		fit(levelsSub, m.SUB_TEXT, ui)
		levelsLine.Size = UDim2.fromOffset(m.LEVELS_WIDTH * ui.LEVEL_LINE_WIDTH_SCALE, m.LINE_HEIGHT)
		tabList.Size = UDim2.fromOffset(m.LEVELS_WIDTH, m.PANEL_HEIGHT)
		-- Short phones: the five tabs share the height left under the heading. The gap shrinks
		-- first, then the tabs, never below the touch floor.
		local headingHeight = math.ceil(m.HEADING_TEXT * 1.2)
			+ (if compact then 0 else math.ceil(m.SUB_TEXT * 1.3) + m.HEADING_GAP)
			+ m.LINE_HEIGHT
			+ m.HEADING_GAP * 3
		local tabRoom = math.max(0, m.PANEL_HEIGHT - headingHeight)
		local tabCount = #tabs
		-- Shorter still (360 px phones): drop the divider line to make room for the floor.
		local tight = tabRoom < tabCount * ui.MIN_TARGET_PIXELS + (tabCount - 1)
		levelsLine.Visible = not tight
		if tight then
			tabRoom += m.LINE_HEIGHT + m.HEADING_GAP
		end
		local tabHeight =
			math.max(ui.MIN_TARGET_PIXELS, math.min(m.TAB_HEIGHT, (tabRoom - (tabCount - 1)) / math.max(1, tabCount)))
		local tabGap = math.clamp((tabRoom - tabHeight * tabCount) / math.max(1, tabCount - 1), 1, m.TAB_GAP)
		m.TAB_HEIGHT, m.TAB_GAP = tabHeight, tabGap
		tabsLayout.Padding = UDim.new(0, m.TAB_GAP)
		setPadding(tabsPadding, 0, 0, m.HEADING_GAP, 0)
		for _, tab in tabs do
			tab.root.Size = UDim2.fromOffset(m.LEVELS_WIDTH, m.TAB_HEIGHT)
			local markWidth = math.max(m.TAB_DOT, m.TAB_LOCK)
			local textWidth = math.max(0, m.LEVELS_WIDTH - m.TAB_PAD * 2 - markWidth - m.TAB_PAD * 0.5)
			local levelHeight, subHeight = math.ceil(m.TAB_TEXT * 1.15), math.ceil(m.TAB_SUB_TEXT * 1.2)
			local top = (m.TAB_HEIGHT - levelHeight - subHeight) / 2
			box(tab.level, m.TAB_PAD, top, textWidth, levelHeight)
			box(tab.sub, m.TAB_PAD, top + levelHeight, textWidth, subHeight)
			fit(tab.level, m.TAB_TEXT, ui)
			fit(tab.sub, m.TAB_SUB_TEXT, ui)
			box(tab.dot, m.LEVELS_WIDTH - m.TAB_PAD - m.TAB_DOT, (m.TAB_HEIGHT - m.TAB_DOT) / 2, m.TAB_DOT, m.TAB_DOT)
			local lockWidth = m.TAB_LOCK * 24 / 28
			box(
				tab.lock,
				m.LEVELS_WIDTH - m.TAB_PAD - lockWidth,
				(m.TAB_HEIGHT - m.TAB_LOCK) / 2,
				lockWidth,
				m.TAB_LOCK
			)
		end

		-- Grid.
		box(grid, m.SIDE_MARGIN + m.LEVELS_WIDTH + m.COLUMN_GAP, m.PANEL_Y, m.GRID_WIDTH, m.PANEL_HEIGHT)
		gridLayout.Padding = UDim.new(0, m.HEADING_GAP)
		local titleHeight, subHeight = math.ceil(m.HEADING_TEXT * 1.2), math.ceil(m.SUB_TEXT * 1.3)
		gridTitle.Size, gridSub.Size =
			UDim2.fromOffset(m.GRID_WIDTH, titleHeight), UDim2.fromOffset(m.GRID_WIDTH, subHeight)
		fit(gridTitle, m.HEADING_TEXT, ui)
		fit(gridSub, m.SUB_TEXT, ui)
		gridLine.Size = UDim2.fromOffset(m.GRID_WIDTH * ui.GRID_LINE_WIDTH_SCALE, m.LINE_HEIGHT)
		local listTop = titleHeight + subHeight + m.LINE_HEIGHT + m.HEADING_GAP * 3
		list.Size = UDim2.fromOffset(m.GRID_WIDTH, math.max(0, m.PANEL_HEIGHT - listTop))
		list.ScrollBarThickness = m.SCROLLBAR
		-- Room for hover growth plus the selected stroke and outline at the edges.
		local pad =
			math.ceil(m.CARD_WIDTH * growth / 2 + ui.SELECTED_STROKE + ui.OUTLINE_STROKE + ui.SCROLL_EDGE_PIXELS)
		setPadding(listPadding, pad, pad, pad, pad)
		local inner = math.max(1, m.GRID_WIDTH - pad * 2 - m.SCROLLBAR)
		local columns =
			math.clamp(math.floor((inner + m.CARD_GAP) / (m.CARD_WIDTH + m.CARD_GAP) + 0.5), 1, ui.MAX_CARD_COLUMNS)
		local cardWidth = math.max(1, math.floor((inner - m.CARD_GAP * (columns - 1)) / columns))
		local cardHeight = math.floor(cardWidth * m.CARD_ASPECT)
		-- Smaller cards beat a scroll: add a column while the largest level's cards would overflow.
		local listHeight = math.max(0, m.PANEL_HEIGHT - listTop) - pad * 2
		local function overflows(): boolean
			local rows = math.ceil(refs.cardCount / columns)
			return rows > 1 and rows * cardHeight + (rows - 1) * m.CARD_GAP > listHeight
		end
		while columns < ui.MAX_CARD_COLUMNS and overflows() do
			columns += 1
			cardWidth = math.max(1, math.floor((inner - m.CARD_GAP * (columns - 1)) / columns))
			cardHeight = math.floor(cardWidth * m.CARD_ASPECT)
		end
		refs.metrics.CARD_COLUMNS, refs.metrics.CARD_W, refs.metrics.CARD_H = columns, cardWidth, cardHeight
		cells.CellSize, cells.CellPadding =
			UDim2.fromOffset(cardWidth, cardHeight), UDim2.fromOffset(m.CARD_GAP, m.CARD_GAP)
		local modelHeight = math.max(1, cardHeight - m.CARD_PAD * 2.6 - m.CARD_NAME_HEIGHT)
		local iconSize = math.min(cardWidth - m.CARD_PAD * 2, modelHeight) * ui.CARD_ICON_SCALE
		for _, row in cardRows do
			-- UIGridLayout places the slot; the explicit size keeps its bounds readable before then.
			row.root.Size = UDim2.fromOffset(cardWidth, cardHeight)
			box(row.model, m.CARD_PAD, m.CARD_PAD, cardWidth - m.CARD_PAD * 2, modelHeight)
			row.icon.Size = UDim2.fromOffset(iconSize, iconSize)
			local nameTop = m.CARD_PAD + modelHeight
			box(row.name, m.CARD_PAD, nameTop, cardWidth - m.CARD_PAD * 2, cardHeight - nameTop - m.CARD_PAD * 0.4)
			fit(row.name, m.CARD_TEXT, ui)
			local inset = math.ceil(m.CARD_PAD * 0.6)
			box(row.mark, inset, inset, cardWidth - m.CARD_PAD * 2 - inset * 2, math.ceil(m.CARD_TAG_TEXT * 1.6))
			local markLayout = row.mark:FindFirstChildOfClass("UIListLayout") :: UIListLayout
			markLayout.Padding = UDim.new(0, math.ceil(m.CARD_TAG_TEXT * 0.4))
			row.tag.Size = UDim2.fromOffset(0, math.ceil(m.CARD_TAG_TEXT * 1.5))
			setPadding(
				row.tag:FindFirstChildOfClass("UIPadding") :: UIPadding,
				math.ceil(m.CARD_TAG_TEXT * 0.55),
				math.ceil(m.CARD_TAG_TEXT * 0.55),
				0,
				0
			)
			row.tagText.Size = UDim2.fromOffset(0, math.ceil(m.CARD_TAG_TEXT * 1.5))
			fixed(row.tagText, m.CARD_TAG_TEXT, ui)
			row.dot.Size = UDim2.fromOffset(m.CARD_DOT, m.CARD_DOT)
		end

		-- Details.
		local detailsWidth = m.DETAILS_WIDTH
		box(details, viewport.X - m.SIDE_MARGIN - detailsWidth, m.PANEL_Y, detailsWidth, m.PANEL_HEIGHT)
		local inside = math.max(0, detailsWidth - m.DETAILS_PAD * 2)
		box(craft, m.DETAILS_PAD, m.PANEL_HEIGHT - m.DETAILS_PAD - m.CRAFT_HEIGHT, inside, m.CRAFT_HEIGHT)
		fit(craftText, m.CRAFT_TEXT, ui)
		box(
			body,
			m.DETAILS_PAD,
			m.DETAILS_PAD,
			inside,
			math.max(0, m.PANEL_HEIGHT - m.DETAILS_PAD * 2 - m.CRAFT_HEIGHT - m.BODY_GAP)
		)
		body.ScrollBarThickness = m.SCROLLBAR
		local content = math.max(0, inside - m.SCROLLBAR - bodyInset * 2)
		bodyLayout.Padding = UDim.new(0, m.BODY_GAP)
		top.Size = UDim2.fromOffset(content, 0)
		topLayout.FillDirection = if compact then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		topLayout.Padding = UDim.new(0, if compact then m.BODY_GAP + 2 else m.BODY_GAP)
		-- Wide: name first, the big preview below. Compact: a small preview beside the name.
		info.LayoutOrder, model.LayoutOrder = if compact then 2 else 1, if compact then 1 else 2
		local infoWidth = if compact then math.max(0, content - m.MODEL_HEIGHT - m.BODY_GAP - 2) else content
		info.Size = UDim2.fromOffset(infoWidth, 0)
		infoLayout.Padding = UDim.new(0, math.ceil(m.BODY_GAP * 0.35))
		local rowHeight = math.max(math.ceil(m.TYPE_TEXT * 1.3), m.BADGE_HEIGHT)
		typeRow.Size = UDim2.fromOffset(infoWidth, rowHeight)
		local badgeReserve = m.BADGE_PAD * 2 + m.BADGE_TEXT * 2.6 + 8
		box(kind, 0, 0, math.max(0, infoWidth - badgeReserve), rowHeight)
		-- A long type line ends in an ellipsis on narrow phones instead of overflowing the badge.
		fixed(kind, m.TYPE_TEXT, ui)
		badge.Size = UDim2.fromOffset(0, m.BADGE_HEIGHT)
		setPadding(badgePadding, m.BADGE_PAD, m.BADGE_PAD, 0, 0)
		badgeText.Size = UDim2.fromOffset(0, m.BADGE_HEIGHT)
		fixed(badgeText, m.BADGE_TEXT, ui)
		title.Size = UDim2.fromOffset(infoWidth, 0)
		fixed(title, m.NAME_TEXT, ui)
		underline.Visible = not compact
		underline.Size = UDim2.fromOffset(math.min(infoWidth, m.UNDERLINE_WIDTH), m.UNDERLINE_HEIGHT)
		local modelSize = if compact
			then Vector2.new(m.MODEL_HEIGHT, m.MODEL_HEIGHT)
			else Vector2.new(content, m.MODEL_HEIGHT)
		model.Size = UDim2.fromOffset(modelSize.X, modelSize.Y)
		local detailsIcon = math.min(modelSize.X, modelSize.Y) * ui.DETAILS_ICON_SCALE
		icon.Size = UDim2.fromOffset(detailsIcon, detailsIcon)
		description.Size = UDim2.fromOffset(content, 0)
		fixed(description, m.BODY_TEXT, ui)
		stock.Visible = not compact
		stock.Size = UDim2.fromOffset(content, m.STOCK_HEIGHT)
		local stockPad = m.COST_PAD
		box(stockName, stockPad, 0, content * 0.65 - stockPad, m.STOCK_HEIGHT)
		box(stockValue, content * 0.65, 0, content * 0.35 - stockPad, m.STOCK_HEIGHT)
		fit(stockName, m.STOCK_TEXT, ui)
		fit(stockValue, m.STOCK_TEXT, ui)
		costs.Size = UDim2.fromOffset(content, 0)
		costsLayout.Padding = UDim.new(0, m.COST_GAP)
		local headerHeight = math.ceil(m.COSTS_TEXT * 1.35)
		header.Size = UDim2.fromOffset(content, headerHeight)
		box(costsTitle, 0, 0, content * 0.5, headerHeight)
		box(stockInline, content * 0.5, 0, content * 0.5, headerHeight)
		fit(costsTitle, m.COSTS_TEXT, ui)
		fit(stockInline, m.COSTS_TEXT, ui)
		stockInline.Visible = compact
		local trackY = m.COST_HEIGHT - m.COST_TRACK - math.ceil(m.COST_PAD * 0.55)
		local mid = trackY / 2 + 1
		local labelHeight = math.ceil(m.COST_TEXT * 1.3)
		for _, row in costRows do
			row.root.Size = UDim2.fromOffset(content, m.COST_HEIGHT)
			box(row.icon, m.COST_PAD * 0.6, mid - m.COST_ICON / 2, m.COST_ICON, m.COST_ICON)
			local nameX = m.COST_PAD * 0.6 + m.COST_ICON + m.COST_PAD * 0.5
			box(row.name, nameX, mid - labelHeight / 2, content * 0.55 - nameX, labelHeight)
			fit(row.name, m.COST_TEXT, ui)
			local valueH = row.value.Parent :: Frame
			box(valueH, content * 0.55, mid - labelHeight / 2, content * 0.45 - m.COST_PAD, labelHeight);
			(valueH:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding =
				UDim.new(0, math.ceil(m.COST_DOT * 0.6))
			row.dot.Size = UDim2.fromOffset(m.COST_DOT, m.COST_DOT)
			row.value.Size = UDim2.fromOffset(0, labelHeight)
			fixed(row.value, m.COST_TEXT, ui)
			box(row.track, m.COST_PAD, trackY, content - m.COST_PAD * 2, m.COST_TRACK)
		end

		-- Exit, bottom centre.
		exit.Position = UDim2.fromOffset(viewport.X / 2, m.BUTTON_Y + m.BUTTON_HEIGHT / 2)
		exit.Size = UDim2.fromOffset(m.BUTTON_WIDTH, m.BUTTON_HEIGHT)
		fit(exitText, m.BUTTON_TEXT, ui)
	end
	local connection: RBXScriptConnection? = nil
	refs = {
		gui = gui,
		dim = dim,
		main = main,
		resources = resources,
		chips = chips,
		levelsPanel = levelsPanel,
		levelsTitle = levelsTitle,
		levelsSub = levelsSub,
		tabs = tabs,
		grid = grid,
		gridTitle = gridTitle,
		gridSub = gridSub,
		list = list,
		details = details,
		body = body,
		kind = kind,
		badge = badge,
		badgeText = badgeText,
		title = title,
		model = model,
		icon = icon,
		description = description,
		stock = stock,
		stockValue = stockValue,
		stockInline = stockInline,
		costs = costs,
		craft = craft,
		craftText = craftText,
		exit = exit,
		exitText = exitText,
		metrics = {},
		compact = false,
		cardCount = 0,
		NewResource = newResource,
		NewCard = newCard,
		NewCost = newCost,
		Resize = resize,
		Destroy = function(): ()
			if connection then
				connection:Disconnect()
				connection = nil
			end
			gui:Destroy()
		end,
	}
	refs.NewResource("MaterialTemp").root.Visible = false
	refs.NewCard("CardTemp").root.Visible = false
	refs.NewCost("CostTemp").root.Visible = false
	resize(Vector2.new(ui.PHONE.WIDTH, ui.PHONE.HEIGHT))
	for _, child in playerGui:GetChildren() do
		if child.Name == config.SCREEN_GUI_NAME and child:IsA("ScreenGui") then
			child:Destroy()
		end
	end
	gui.Parent = playerGui
	resize()
	connection = main:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if refs.beforeResize then
			refs.beforeResize()
		end
		resize()
		if refs.afterResize then
			refs.afterResize()
		end
	end)
	return refs
end
function Layout.new(playerGui: PlayerGui, config: Config): Layout
	local gui = Instance.new("ScreenGui")
	local ok, result = pcall(build, gui, playerGui, config)
	if not ok then
		gui:Destroy()
		error(result)
	end
	return result
end
return Layout
