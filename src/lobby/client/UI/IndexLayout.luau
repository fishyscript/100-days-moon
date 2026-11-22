--!strict

-- Builds the lobby's LobbyHUD (the Index button) and IndexUI (the index screen)
-- in code from the approved Figma draft (docs/specs/items-aliens-index.md), with
-- the names IndexController binds. Sizes come from IndexConfig.UI.LAYOUT and are
-- laid out again whenever the screen changes size, like the fabricator menu.
-- Styling follows the controller's state: the Selected attribute on tabs, the
-- Open attribute on cards and the locked counter text.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)

export type Metrics = { [string]: number }
export type Plan = {
	columns: number,
	tabsY: number,
	gridX: number,
	gridY: number,
	gridWidth: number,
	gridHeight: number,
	columnX: number,
	columnWidth: number,
	columnHeight: number,
}
export type Layout = {
	-- nil for newScreen (the artist's LobbyHUD holds the button).
	hud: ScreenGui?,
	screen: ScreenGui,
	Resize: (size: Vector2?) -> (),
	Destroy: () -> (),
}

local IndexLayout = {}

local UI = IndexConfig.UI
local L = UI.LAYOUT
local COPY = IndexConfig.COPY
local COLORS = L.COLORS
local ALPHA = L.ALPHA
local HEAVY = Enum.FontWeight.Heavy
local SEMI_BOLD = Enum.FontWeight.SemiBold

function IndexLayout.GetMetrics(size: Vector2): Metrics
	local phone, tablet, desktop = L.PHONE :: Metrics, L.TABLET :: Metrics, L.DESKTOP :: Metrics
	local factor = math.min(size.X / desktop.WIDTH, size.Y / desktop.HEIGHT)
	local phoneFactor = math.min(phone.WIDTH / desktop.WIDTH, phone.HEIGHT / desktop.HEIGHT)
	local tabletFactor = math.min(tablet.WIDTH / desktop.WIDTH, tablet.HEIGHT / desktop.HEIGHT)
	local small = factor <= tabletFactor
	local low, high = if small then phone else tablet, if small then tablet else desktop
	local from, to = if small then phoneFactor else tabletFactor, if small then tabletFactor else 1
	local t = math.clamp((factor - from) / (to - from), 0, 1)
	local result: Metrics = {}
	for key, value in low do
		result[key] = value + (high[key] - value) * t
	end
	return result
end

-- Where the grid and the entry column go: the grid takes whole card columns and
-- the entry panel takes the rest of the width.
function IndexLayout.GetPlan(size: Vector2, m: Metrics): Plan
	local tabsY = m.TOP + m.HEADER_HEIGHT + m.HEAD_GAP
	local gridY = tabsY + m.TAB_HEIGHT + m.HEAD_GAP
	local content = size.X - m.SIDE_MARGIN * 2
	local room = content - m.DETAIL_WIDTH - m.COLUMN_GAP - m.SCROLLBAR
	local columns = math.max(1, math.floor((room + m.CARD_GAP) / (m.CARD_WIDTH + m.CARD_GAP)))
	local gridWidth = columns * m.CARD_WIDTH + (columns - 1) * m.CARD_GAP + m.SCROLLBAR + m.STROKE * 4
	local columnX = m.SIDE_MARGIN + gridWidth + m.COLUMN_GAP
	return {
		columns = columns,
		tabsY = tabsY,
		gridX = m.SIDE_MARGIN,
		gridY = gridY,
		gridWidth = gridWidth,
		gridHeight = math.max(0, size.Y - gridY - m.BOTTOM),
		columnX = columnX,
		columnWidth = math.max(0, size.X - m.SIDE_MARGIN - columnX),
		columnHeight = math.max(0, size.Y - tabsY - m.BOTTOM),
	}
end

local function frame(parent: Instance, name: string): Frame
	local object = Instance.new("Frame")
	object.Name, object.BackgroundTransparency, object.BorderSizePixel = name, 1, 0
	object.Parent = parent
	return object
end

local function label(parent: Instance, name: string, copy: string, weight: Enum.FontWeight): TextLabel
	local object = Instance.new("TextLabel")
	object.Name, object.Text, object.BackgroundTransparency, object.BorderSizePixel = name, copy, 1, 0
	object.FontFace = Font.new(L.FONT_ASSET, weight)
	object.TextColor3, object.TextWrapped = COLORS.WHITE, true
	object.Parent = parent
	return object
end

local function textButton(parent: Instance, name: string, copy: string): TextButton
	local object = Instance.new("TextButton")
	object.Name, object.Text, object.AutoButtonColor, object.BorderSizePixel = name, copy, false, 0
	object.FontFace = Font.new(L.FONT_ASSET, HEAVY)
	object.TextColor3 = COLORS.WHITE
	object.Parent = parent
	return object
end

local function image(parent: Instance, name: string, asset: string): ImageLabel
	local object = Instance.new("ImageLabel")
	object.Name, object.Image, object.BackgroundTransparency, object.BorderSizePixel = name, asset, 1, 0
	object.ScaleType = Enum.ScaleType.Stretch
	object.Parent = parent
	return object
end

local function viewport(parent: Instance): ViewportFrame
	local object = Instance.new("ViewportFrame")
	object.Name, object.BorderSizePixel = "ModelM", 0
	object.BackgroundColor3, object.BackgroundTransparency = COLORS.WHITE, ALPHA.MODEL_BACKING
	object.Parent = parent
	return object
end

local function corner(object: GuiObject, radius: UDim)
	local value = Instance.new("UICorner")
	value.CornerRadius, value.Parent = radius, object
end

local function stroke(object: GuiObject, color: Color3, transparency: number): UIStroke
	local value = Instance.new("UIStroke")
	value.Name, value.ApplyStrokeMode = "Border", Enum.ApplyStrokeMode.Border
	value.Color, value.Transparency, value.Parent = color, transparency, object
	return value
end

local function rect(object: GuiObject, x: number, y: number, width: number, height: number)
	object.Position, object.Size = UDim2.fromOffset(math.round(x), math.round(y)), UDim2.fromOffset(width, height)
end

local function scaleRect(object: GuiObject, box: { X: number, Y: number, W: number, H: number })
	object.Position, object.Size = UDim2.fromScale(box.X, box.Y), UDim2.fromScale(box.W, box.H)
end

local function borderOf(object: Instance): UIStroke?
	local found = object:FindFirstChild("Border")
	return if found ~= nil and found:IsA("UIStroke") then found else nil
end

local function child(object: Instance, name: string): Instance?
	return object:FindFirstChild(name)
end

local function setTextSize(parent: Instance, name: string, size: number)
	local text = child(parent, name)
	if text ~= nil and text:IsA("TextLabel") then
		text.TextSize = size
	elseif text ~= nil and text:IsA("TextButton") then
		text.TextSize = size
	end
end

local function setStroke(object: Instance, thickness: number)
	local border = borderOf(object)
	if border ~= nil then
		border.Thickness = thickness
	end
end

-- A check mark from two rounded bars, so the defeated badge needs no new art.
local function checkMark(parent: GuiObject)
	local bars = {
		{ name = "CheckShort", x = 0.355, y = 0.595, length = 0.24, angle = 45 },
		{ name = "CheckLong", x = 0.585, y = 0.5, length = 0.48, angle = -48 },
	}
	for _, bar in bars do
		local piece = frame(parent, bar.name)
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.Position = UDim2.fromScale(bar.x, bar.y)
		piece.Size = UDim2.fromScale(bar.length, 0.13)
		piece.Rotation = bar.angle
		piece.BackgroundColor3, piece.BackgroundTransparency = COLORS.WHITE, 0
		corner(piece, UDim.new(0.5, 0))
	end
end

-- Until the book icon is uploaded, a plain book shape stands in for it.
local function iconStandIn(parent: GuiObject)
	local book = frame(parent, "BookStandIn")
	book.AnchorPoint, book.Position, book.Size =
		Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.7, 0.85)
	book.Rotation = -8
	book.BackgroundColor3, book.BackgroundTransparency = COLORS.WHITE, ALPHA.ICON
	corner(book, UDim.new(0.12, 0))
	local gem = frame(book, "Gem")
	gem.AnchorPoint, gem.Position, gem.Size =
		Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.34, 0.28)
	gem.Rotation = 45
	gem.BackgroundColor3, gem.BackgroundTransparency = COLORS.BLACK, ALPHA.MODEL_BACKING
end

local function buildHud(): (ScreenGui, ImageButton)
	local hud = Instance.new("ScreenGui")
	hud.Name, hud.ResetOnSpawn, hud.ZIndexBehavior = UI.HUD_GUI_NAME, false, Enum.ZIndexBehavior.Sibling
	hud.DisplayOrder = L.HUD_DISPLAY_ORDER
	local button = Instance.new("ImageButton")
	button.Name, button.Image, button.AutoButtonColor = "IndexB", "", false
	button.BackgroundTransparency, button.BorderSizePixel = 1, 0
	button.Parent = hud
	local icon = image(button, "Icon", L.ASSETS.INDEX_ICON)
	icon.ScaleType, icon.ImageTransparency = Enum.ScaleType.Fit, ALPHA.ICON
	scaleRect(icon, L.BUTTON.ICON)
	if L.ASSETS.INDEX_ICON == "" then
		iconStandIn(icon)
	end
	local text = label(button, "T", COPY.BUTTON_LABEL, HEAVY)
	scaleRect(text, L.BUTTON.LABEL)
	local badge = frame(button, "NewBadgeF")
	badge.SizeConstraint = Enum.SizeConstraint.RelativeXX
	scaleRect(badge, L.BUTTON.BADGE)
	badge.BackgroundColor3, badge.BackgroundTransparency, badge.Visible = COLORS.GREEN, 0, false
	corner(badge, UDim.new(0.5, 0))
	stroke(badge, COLORS.DARK, 0).Thickness = L.BADGE_STROKE
	local count = label(badge, "CountT", "0", HEAVY)
	count.Size, count.TextColor3 = UDim2.fromScale(1, 1), COLORS.DARK
	return hud, button
end

local function buildTab(parent: Instance, tabId: string, order: number): TextButton
	local tab = textButton(parent, tabId .. "B", "")
	tab.LayoutOrder, tab.AutomaticSize = order, Enum.AutomaticSize.X
	corner(tab, UDim.new(0, L.TAB_RADIUS))
	stroke(tab, COLORS.WHITE, ALPHA.FRAME)
	local pad = Instance.new("UIPadding")
	pad.Name, pad.Parent = "Pad", tab
	local list = Instance.new("UIListLayout")
	list.FillDirection, list.SortOrder = Enum.FillDirection.Horizontal, Enum.SortOrder.LayoutOrder
	list.VerticalAlignment, list.HorizontalAlignment = Enum.VerticalAlignment.Center, Enum.HorizontalAlignment.Center
	list.Parent = tab
	for index, name in { "LabelT", "ProgressT" } do
		local text = label(tab, name, "", HEAVY)
		text.LayoutOrder, text.AutomaticSize, text.TextWrapped = index, Enum.AutomaticSize.XY, false
	end
	local dot = frame(tab, "NewBadgeF")
	dot.LayoutOrder, dot.BackgroundColor3, dot.BackgroundTransparency = 3, COLORS.GREEN, 0
	corner(dot, UDim.new(0.5, 0))
	stroke(dot, COLORS.DARK, 1).Thickness = L.BADGE_STROKE
	return tab
end

local function buildCardTemplate(parent: Instance): Frame
	local card = frame(parent, "CardTemplateF")
	card.Visible, card.BackgroundColor3, card.BackgroundTransparency = false, COLORS.BLACK, ALPHA.ROW_IDLE
	corner(card, UDim.new(0, L.CARD_RADIUS))
	stroke(card, COLORS.WHITE, ALPHA.FRAME)
	local model = viewport(card)
	scaleRect(model, L.CARD.MODEL)
	corner(model, UDim.new(0, L.MODEL_RADIUS))
	local name = label(card, "NameT", COPY.LOCKED_NAME, HEAVY)
	scaleRect(name, L.CARD.NAME)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local badge = frame(card, "NewBadgeF")
	local pays = IndexConfig.REWARD.COINS > 0
	scaleRect(badge, if pays then L.CARD.BADGE_REWARD else L.CARD.BADGE)
	badge.BackgroundColor3, badge.BackgroundTransparency, badge.Visible = COLORS.GREEN, 0, false
	corner(badge, UDim.new(0.5, 0))
	local tag = label(badge, "T", COPY.NEW_BADGE, HEAVY)
	tag.Size, tag.TextColor3 = UDim2.fromScale(1, 1), COLORS.DARK
	-- Opening a NEW card pays Coins (docs/specs/economy-rebalance.md), so the badge says how many.
	if pays then
		scaleRect(tag, L.CARD.BADGE_TEXT)
		local coin = image(badge, "CoinI", L.ASSETS.COIN)
		coin.SizeConstraint = Enum.SizeConstraint.RelativeYY
		scaleRect(coin, L.CARD.BADGE_COIN)
		local amount = label(badge, "AmountT", string.format(COPY.NEW_BADGE_REWARD, IndexConfig.REWARD.COINS), HEAVY)
		scaleRect(amount, L.CARD.BADGE_AMOUNT)
		amount.TextColor3, amount.TextWrapped = COLORS.DARK, false
	end
	local defeated = frame(card, "DefeatedF")
	defeated.SizeConstraint = Enum.SizeConstraint.RelativeXX
	scaleRect(defeated, L.CARD.DEFEATED)
	defeated.BackgroundColor3, defeated.BackgroundTransparency, defeated.Visible =
		COLORS.CRAFT_FILL, ALPHA.CRAFT_FILL, false
	corner(defeated, UDim.new(0.5, 0))
	stroke(defeated, COLORS.GREEN, 0).Thickness = L.BADGE_STROKE
	checkMark(defeated)
	return card
end

local function buildDetail(parent: Instance): Frame
	local detail = frame(parent, "DetailF")
	detail.Visible, detail.Active, detail.ClipsDescendants = false, true, true
	detail.BackgroundColor3, detail.BackgroundTransparency = COLORS.BLACK, ALPHA.CARD
	corner(detail, UDim.new(0, L.DETAIL_RADIUS))
	stroke(detail, COLORS.WHITE, ALPHA.CARD_EDGE).Thickness = 1
	corner(viewport(detail), UDim.new(0, L.MODEL_RADIUS))
	local fields = {
		{ name = "TypeT", weight = HEAVY },
		{ name = "NameT", weight = HEAVY },
		{ name = "RangeT", weight = HEAVY },
		{ name = "SourceT", weight = SEMI_BOLD },
		{ name = "BodyT", weight = SEMI_BOLD },
	}
	for _, field in fields do
		local text = label(detail, field.name, "", field.weight)
		text.TextXAlignment, text.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
		text.AutomaticSize = Enum.AutomaticSize.Y
	end
	local typeT = detail:FindFirstChild("TypeT") :: TextLabel
	local sourceT = detail:FindFirstChild("SourceT") :: TextLabel
	typeT.TextTransparency, sourceT.TextTransparency = ALPHA.TEXT_SOFT, ALPHA.TEXT_SOFT
	local underline = image(detail, "Underline", L.ASSETS.UNDERLINE)
	underline.ScaleType = Enum.ScaleType.Fit
	local counter = label(detail, "CounterT", "", SEMI_BOLD)
	counter.TextXAlignment, counter.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	counter.AutomaticSize = Enum.AutomaticSize.Y
	corner(counter, UDim.new(0, L.COUNTER_RADIUS))
	stroke(counter, COLORS.GREEN, 0).Thickness = L.BADGE_STROKE
	local pad = Instance.new("UIPadding")
	pad.Name, pad.Parent = "Pad", counter
	local back = textButton(detail, "BackB", COPY.BACK)
	back.BackgroundColor3, back.BackgroundTransparency = COLORS.BLACK, ALPHA.ROW_IDLE
	corner(back, UDim.new(0, L.BUTTON_RADIUS))
	stroke(back, COLORS.WHITE, ALPHA.FRAME)
	return detail
end

local function styleTab(tab: Instance)
	local selected = tab:GetAttribute("Selected") == true
	if tab:IsA("GuiObject") then
		tab.BackgroundColor3 = if selected then COLORS.WHITE else COLORS.BLACK
		tab.BackgroundTransparency = if selected then ALPHA.ROW_SELECTED else ALPHA.ROW_IDLE
	end
	local border = borderOf(tab)
	if border ~= nil then
		border.Transparency = if selected then 0 else ALPHA.FRAME
	end
	local labelT, progressT = child(tab, "LabelT"), child(tab, "ProgressT")
	if labelT ~= nil and labelT:IsA("TextLabel") then
		labelT.TextColor3 = if selected then COLORS.DARK else COLORS.WHITE
	end
	if progressT ~= nil and progressT:IsA("TextLabel") then
		progressT.TextColor3 = if selected then COLORS.DARK else COLORS.WHITE
		progressT.TextTransparency = if selected then ALPHA.PROGRESS_SELECTED else ALPHA.TEXT_SOFT
	end
	local dot = child(tab, "NewBadgeF")
	local dotBorder = if dot ~= nil then borderOf(dot) else nil
	if dotBorder ~= nil then
		dotBorder.Transparency = if selected then 0 else 1
	end
end

local function styleCard(card: GuiObject, m: Metrics)
	local open = card:GetAttribute("Open") == true
	card.BackgroundColor3 = if open then COLORS.WHITE else COLORS.BLACK
	card.BackgroundTransparency = if open then ALPHA.ROW_SELECTED else ALPHA.ROW_IDLE
	local border = borderOf(card)
	if border ~= nil then
		border.Transparency = if open then 0 else ALPHA.FRAME
		border.Thickness = if open then m.STROKE + L.EMPHASIS_STROKE else m.STROKE
	end
	local model = child(card, "ModelM")
	if model ~= nil and model:IsA("GuiObject") then
		model.BackgroundColor3 = if open then COLORS.BLACK else COLORS.WHITE
		model.BackgroundTransparency = if open then ALPHA.MODEL_BACKING_OPEN else ALPHA.MODEL_BACKING
	end
	local name = child(card, "NameT")
	if name ~= nil and name:IsA("TextLabel") then
		name.TextColor3 = if open then COLORS.DARK else COLORS.WHITE
		name.TextSize = m.CARD_TEXT
	end
	local badge = child(card, "NewBadgeF")
	if badge ~= nil then
		setTextSize(badge, "T", m.BADGE_TEXT)
		setTextSize(badge, "AmountT", m.BADGE_TEXT)
	end
end

-- The controller writes COUNTER_LOCKED until the alien is defeated.
local function styleCounter(counter: TextLabel)
	local learned = counter.Text ~= COPY.COUNTER_LOCKED
	counter.BackgroundColor3 = if learned then COLORS.CRAFT_FILL else COLORS.BLACK
	counter.BackgroundTransparency = if learned then ALPHA.CRAFT_FILL else ALPHA.ROW_IDLE
	counter.TextTransparency = if learned then 0 else ALPHA.TEXT_DIM
	local border = borderOf(counter)
	if border ~= nil then
		border.Color = if learned then COLORS.GREEN else COLORS.WHITE
		border.Transparency = if learned then 0 else ALPHA.FRAME_DIM
	end
end

local function build(parent: Instance, includeHud: boolean): Layout
	local hud: ScreenGui?, indexButton: ImageButton? = nil, nil
	if includeHud then
		hud, indexButton = buildHud()
	end
	local screen = Instance.new("ScreenGui")
	screen.Name, screen.Enabled, screen.ResetOnSpawn = UI.SCREEN_GUI_NAME, false, false
	screen.IgnoreGuiInset, screen.ScreenInsets = true, Enum.ScreenInsets.DeviceSafeInsets
	screen.SafeAreaCompatibility, screen.ClipToDeviceSafeArea = Enum.SafeAreaCompatibility.None, false
	screen.ZIndexBehavior, screen.DisplayOrder = Enum.ZIndexBehavior.Sibling, L.SCREEN_DISPLAY_ORDER
	local dim = frame(screen, "DimF")
	dim.Active, dim.BackgroundColor3, dim.BackgroundTransparency = true, COLORS.BLACK, ALPHA.DIM
	dim.Position = UDim2.fromOffset(-L.DIM_BLEED_PIXELS, -L.DIM_BLEED_PIXELS)
	dim.Size = UDim2.new(1, L.DIM_BLEED_PIXELS * 2, 1, L.DIM_BLEED_PIXELS * 2)
	local root = frame(screen, "RootF")
	root.Size = UDim2.fromScale(1, 1)
	local title = label(root, "TitleT", COPY.TITLE, HEAVY)
	title.AnchorPoint = Vector2.new(0.5, 0)
	local lineLeft = image(root, "LineL", L.ASSETS.LINE_LEFT)
	local lineRight = image(root, "LineR", L.ASSETS.LINE_RIGHT)
	local close = textButton(root, "CloseB", COPY.CLOSE)
	close.BackgroundColor3, close.BackgroundTransparency = COLORS.BLACK, ALPHA.ROW_IDLE
	corner(close, UDim.new(0, L.BUTTON_RADIUS))
	stroke(close, COLORS.WHITE, ALPHA.FRAME)
	local tabs = frame(root, "TabsF")
	local tabList = Instance.new("UIListLayout")
	tabList.FillDirection, tabList.SortOrder = Enum.FillDirection.Horizontal, Enum.SortOrder.LayoutOrder
	tabList.VerticalAlignment, tabList.Parent = Enum.VerticalAlignment.Center, tabs
	local tabButtons: { TextButton } = {}
	for order, tabId in IndexConfig.TABS do
		table.insert(tabButtons, buildTab(tabs, tabId, order))
	end
	local grid = Instance.new("ScrollingFrame")
	grid.Name, grid.BackgroundTransparency, grid.BorderSizePixel = "GridF", 1, 0
	grid.CanvasSize, grid.AutomaticCanvasSize = UDim2.fromScale(0, 0), Enum.AutomaticSize.Y
	grid.ScrollingDirection, grid.VerticalScrollBarInset = Enum.ScrollingDirection.Y, Enum.ScrollBarInset.Always
	grid.ScrollBarImageColor3, grid.ScrollBarImageTransparency = COLORS.WHITE, ALPHA.SCROLLBAR
	grid.Parent = root
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.SortOrder, gridLayout.Parent = Enum.SortOrder.LayoutOrder, grid
	local gridPad = Instance.new("UIPadding")
	gridPad.Parent = grid
	local template = buildCardTemplate(grid)
	local hint = frame(root, "HintF")
	corner(hint, UDim.new(0, L.DETAIL_RADIUS))
	stroke(hint, COLORS.WHITE, ALPHA.FRAME_DIM)
	local hintText = label(hint, "T", COPY.HINT, SEMI_BOLD)
	hintText.AnchorPoint, hintText.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	hintText.TextTransparency = ALPHA.TEXT_SOFT
	local detail = buildDetail(root)
	local counter = detail:FindFirstChild("CounterT") :: TextLabel

	local connections: { RBXScriptConnection } = {}
	local metrics: Metrics? = nil
	local columnWidth = 0
	local currentPlan: Plan? = nil
	local restackQueued = false

	-- AbsoluteSize includes the controller's open/close UIScale on RootF; undo it
	-- so a restack mid-tween stacks by the labels' real heights.
	local function rootScale(): number
		local scale = 1
		for _, item in root:GetChildren() do
			if item:IsA("UIScale") and item.Scale > 0 then
				scale *= item.Scale
			end
		end
		return scale
	end
	-- Detail labels grow with their text, so the panel stacks them by their real height.
	local function restack()
		restackQueued = false
		local m = metrics
		if m == nil then
			return
		end
		local scale = rootScale()
		local p, size = m.DETAIL_PAD, m.DETAIL_MODEL
		local model = detail:FindFirstChild("ModelM") :: GuiObject
		rect(model, p, p, size, size)
		local cx = p + size + p
		local cw = math.max(0, columnWidth - cx - p)
		local y = p
		for _, name in { "TypeT", "NameT" } do
			local text = detail:FindFirstChild(name) :: TextLabel
			text.Position, text.Size = UDim2.fromOffset(cx, y), UDim2.fromOffset(cw, 0)
			if text.Text ~= "" then
				y += text.AbsoluteSize.Y / scale + m.BODY_GAP
			end
		end
		local lineHeight = math.max(L.MIN_LINE_PIXELS, m.LINE_HEIGHT)
		local underline = detail:FindFirstChild("Underline") :: GuiObject
		rect(underline, cx, y, math.min(cw, m.LINE_WIDTH * L.UNDERLINE_SHARE), lineHeight)
		y += lineHeight
		local back = detail:FindFirstChild("BackB") :: GuiObject
		if back.Visible then
			local backY = math.max(y + m.BODY_GAP, p + size - m.BACK_HEIGHT)
			rect(back, cx, backY, m.BACK_WIDTH, m.BACK_HEIGHT)
			y = backY + m.BACK_HEIGHT
		end
		local below = math.max(p + size, y) + p
		local fullWidth = math.max(0, columnWidth - p * 2)
		for _, name in { "RangeT", "SourceT", "BodyT", "CounterT" } do
			local text = detail:FindFirstChild(name) :: TextLabel
			text.Position, text.Size = UDim2.fromOffset(p, below), UDim2.fromOffset(fullWidth, 0)
			if text.Visible and text.Text ~= "" then
				below += text.AbsoluteSize.Y / scale + m.BLOCK_GAP
			end
		end
	end
	local function queueRestack()
		if not restackQueued then
			restackQueued = true
			task.defer(restack)
		end
	end
	for _, item in detail:GetChildren() do
		if item:IsA("TextLabel") then
			table.insert(connections, item:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueRestack))
			table.insert(connections, item:GetPropertyChangedSignal("Text"):Connect(queueRestack))
			table.insert(connections, item:GetPropertyChangedSignal("Visible"):Connect(queueRestack))
		end
	end
	table.insert(
		connections,
		counter:GetPropertyChangedSignal("Text"):Connect(function()
			styleCounter(counter)
		end)
	)
	styleCounter(counter)
	-- The entry panel is see-through, so the hint behind it hides while it's open.
	hint.Visible = not detail.Visible
	table.insert(
		connections,
		detail:GetPropertyChangedSignal("Visible"):Connect(function()
			hint.Visible = not detail.Visible
		end)
	)

	for _, tab in tabButtons do
		styleTab(tab)
		table.insert(
			connections,
			tab:GetAttributeChangedSignal("Selected"):Connect(function()
				styleTab(tab)
			end)
		)
	end
	local function prepareCard(card: Instance)
		if not card:IsA("GuiObject") or card == template then
			return
		end
		local m = metrics
		if m ~= nil then
			styleCard(card, m)
		end
		-- Cards are destroyed with their connections when the controller clears the grid.
		card:GetAttributeChangedSignal("Open"):Connect(function()
			local current = metrics
			if current ~= nil then
				styleCard(card, current)
			end
		end)
	end
	table.insert(connections, grid.ChildAdded:Connect(prepareCard))

	local function resizeHud(size: Vector2?)
		if hud == nil or indexButton == nil then
			return
		end
		local area = size or hud.AbsoluteSize
		if area.X <= 0 or area.Y <= 0 then
			return
		end
		local m = IndexLayout.GetMetrics(area)
		local buttonHeight = m.HUD_BUTTON_WIDTH / L.HUD_BUTTON_ASPECT
		rect(indexButton, L.HUD_MARGIN_PIXELS, L.HUD_MARGIN_PIXELS, m.HUD_BUTTON_WIDTH, buttonHeight)
		local buttonText = indexButton:FindFirstChild("T") :: TextLabel
		buttonText.TextSize = m.HUD_LABEL_TEXT
		local count = (indexButton:FindFirstChild("NewBadgeF") :: Instance):FindFirstChild("CountT") :: TextLabel
		count.TextSize = m.HUD_BADGE_TEXT
	end

	-- The entry panel and its hint share the tabs' row, right of the grid. When the tabs run wider than
	-- the grid (a phone), the panels start a row lower so the last tab doesn't sit on them (human,
	-- 2026-11-21: "the tapes section of the index overlaps the card description").
	local function placeSidePanels()
		local plan = currentPlan
		if plan == nil then
			return
		end
		local tabsWidth = tabList.AbsoluteContentSize.X / rootScale()
		local panelY = if tabsWidth > plan.gridWidth then plan.gridY else plan.tabsY
		local panelHeight = math.max(0, plan.columnHeight - (panelY - plan.tabsY))
		rect(hint, plan.columnX, panelY, plan.columnWidth, panelHeight)
		rect(detail, plan.columnX, panelY, plan.columnWidth, panelHeight)
	end
	table.insert(connections, tabList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(placeSidePanels))

	local function resize(size: Vector2?)
		resizeHud(size)
		local area = size or screen.AbsoluteSize
		if area.X <= 0 or area.Y <= 0 then
			return
		end
		local m = IndexLayout.GetMetrics(area)
		local plan = IndexLayout.GetPlan(area, m)
		metrics, columnWidth, currentPlan = m, plan.columnWidth, plan

		title.TextSize = m.TITLE_TEXT
		title.Position = UDim2.fromOffset(math.round(area.X / 2), m.TOP)
		title.Size = UDim2.fromOffset(math.round(m.TITLE_TEXT * L.TITLE_BOX_EM), m.HEADER_HEIGHT)
		local lineY = m.TOP + (m.HEADER_HEIGHT - m.LINE_HEIGHT) / 2
		local halfTitle = m.TITLE_TEXT * L.TITLE_HALF_WIDTH_EM + m.LINE_GAP
		rect(lineLeft, area.X / 2 - halfTitle - m.LINE_WIDTH, lineY, m.LINE_WIDTH, m.LINE_HEIGHT)
		rect(lineRight, area.X / 2 + halfTitle, lineY, m.LINE_WIDTH, m.LINE_HEIGHT)
		local closeHeight = math.max(L.MIN_TARGET_PIXELS, m.CLOSE_HEIGHT)
		rect(
			close,
			area.X - m.SIDE_MARGIN - m.CLOSE_WIDTH,
			m.TOP + (m.HEADER_HEIGHT - closeHeight) / 2,
			m.CLOSE_WIDTH,
			closeHeight
		)
		close.TextSize = m.CLOSE_TEXT
		setStroke(close, m.STROKE + L.EMPHASIS_STROKE)

		rect(tabs, plan.gridX, plan.tabsY, plan.gridWidth + m.COLUMN_GAP + plan.columnWidth, m.TAB_HEIGHT)
		tabList.Padding = UDim.new(0, m.TAB_GAP)
		for _, tab in tabButtons do
			tab.Size = UDim2.fromOffset(0, math.max(L.MIN_TARGET_PIXELS, m.TAB_HEIGHT))
			local pad = tab:FindFirstChild("Pad") :: UIPadding
			pad.PaddingLeft, pad.PaddingRight = UDim.new(0, m.TAB_PAD), UDim.new(0, m.TAB_PAD)
			local list = tab:FindFirstChildOfClass("UIListLayout") :: UIListLayout
			list.Padding = UDim.new(0, m.TAB_INNER_GAP)
			setTextSize(tab, "LabelT", m.TAB_TEXT)
			setTextSize(tab, "ProgressT", m.TAB_TEXT)
			local dot = tab:FindFirstChild("NewBadgeF") :: GuiObject
			dot.Size = UDim2.fromOffset(m.TAB_DOT, m.TAB_DOT)
			setStroke(tab, m.STROKE)
		end

		rect(grid, plan.gridX, plan.gridY, plan.gridWidth, plan.gridHeight)
		grid.ScrollBarThickness = math.round(m.SCROLLBAR)
		gridLayout.CellSize = UDim2.fromOffset(m.CARD_WIDTH, m.CARD_HEIGHT)
		gridLayout.CellPadding = UDim2.fromOffset(m.CARD_GAP, m.CARD_GAP)
		gridLayout.FillDirectionMaxCells = plan.columns
		local edge = UDim.new(0, m.STROKE * 2)
		gridPad.PaddingLeft, gridPad.PaddingTop, gridPad.PaddingBottom = edge, edge, edge
		styleCard(template, m)
		for _, card in grid:GetChildren() do
			if card:IsA("GuiObject") and card ~= template then
				styleCard(card, m)
			end
		end

		placeSidePanels()
		setStroke(hint, m.STROKE)
		hintText.Size = UDim2.fromOffset(math.max(0, plan.columnWidth - m.DETAIL_PAD * 2), m.BODY_TEXT * 3)
		hintText.TextSize = m.BODY_TEXT
		for _, name in { "RangeT", "SourceT", "BodyT", "CounterT" } do
			setTextSize(detail, name, m.BODY_TEXT)
		end
		setTextSize(detail, "TypeT", m.TYPE_TEXT)
		setTextSize(detail, "NameT", m.NAME_TEXT)
		local counterPad = counter:FindFirstChild("Pad") :: UIPadding
		local padding = UDim.new(0, m.COUNTER_PAD)
		counterPad.PaddingLeft, counterPad.PaddingRight = padding, padding
		counterPad.PaddingTop, counterPad.PaddingBottom = padding, padding
		local back = detail:FindFirstChild("BackB") :: TextButton
		back.Visible, back.TextSize = m.SHOW_BACK >= 0.5, m.BACK_TEXT
		setStroke(back, m.STROKE + L.EMPHASIS_STROKE)
		restack()
	end

	table.insert(
		connections,
		screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			resize()
		end)
	)
	-- A disabled ScreenGui may miss a rotation; lay out again whenever it opens.
	table.insert(
		connections,
		screen:GetPropertyChangedSignal("Enabled"):Connect(function()
			if screen.Enabled then
				resize()
			end
		end)
	)
	if hud ~= nil then
		table.insert(
			connections,
			hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				resizeHud()
			end)
		)
		hud.Parent = parent
	end
	screen.Parent = parent
	resize()

	return {
		hud = hud,
		screen = screen,
		Resize = resize,
		Destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			if hud ~= nil then
				hud:Destroy()
			end
			screen:Destroy()
		end,
	}
end

-- Creates both ScreenGuis under the player's PlayerGui.
function IndexLayout.new(playerGui: Instance): Layout
	return build(playerGui, true)
end

-- Creates only the index screen, for a place that ships the artist's LobbyHUD.
function IndexLayout.newScreen(playerGui: Instance): Layout
	return build(playerGui, false)
end

return IndexLayout
