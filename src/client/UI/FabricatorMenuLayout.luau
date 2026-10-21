--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
type Config = typeof(require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU)
type UIConfig = typeof(require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU.UI)
export type Metrics = { [string]: number }
export type Header = { root: Frame, text: TextLabel, underline: ImageLabel }
export type Item = {
	root: ImageButton,
	card: Frame,
	stroke: UIStroke,
	selected: Frame,
	icon: ImageLabel,
	name: TextLabel,
	mark: Frame,
	dot: ImageLabel,
	markText: TextLabel,
}
export type Material = { root: Frame, name: TextLabel, value: TextLabel, dot: ImageLabel, track: Frame, fill: Frame }
export type Info = { root: Frame, name: TextLabel, value: TextLabel }
export type Layout = {
	gui: ScreenGui,
	main: Frame,
	top: Frame,
	listPanel: Frame,
	details: Frame,
	bottom: Frame,
	title: TextLabel,
	kind: TextLabel,
	status: TextLabel,
	statusDot: ImageLabel,
	list: ScrollingFrame,
	body: ScrollingFrame,
	description: TextLabel,
	stock: Info,
	unlock: Info,
	materials: Frame,
	craft: ImageButton,
	back: ImageButton,
	craftText: TextLabel,
	backText: TextLabel,
	filters: { [string]: ImageButton },
	metrics: Metrics,
	beforeResize: (() -> ())?,
	afterResize: (() -> ())?,
	NewItem: (string) -> Item,
	NewHeader: (string) -> Header,
	NewMaterial: (string) -> Material,
	Resize: (Vector2?) -> (),
	Destroy: () -> (),
}
local Layout = {}
local FILTERS = { "ALL", "WEAPONS", "MINING", "SUIT" }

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
	result.PANEL_WIDTH =
		math.max(0, math.min(result.PANEL_WIDTH, (size.X - result.SIDE_MARGIN * 2 - config.MIN_CENTRE_PIXELS) / 2))
	result.ROW_HEIGHT = math.max(config.MIN_TARGET_PIXELS, result.ROW_HEIGHT)
	result.BUTTON_HEIGHT = math.max(config.MIN_TARGET_PIXELS, result.BUTTON_HEIGHT)
	result.BUTTON_Y = size.Y - result.BUTTON_BOTTOM - result.BUTTON_HEIGHT
	result.PANEL_HEIGHT = math.max(0, result.BUTTON_Y - config.PANEL_BUTTON_GAP - result.PANEL_Y)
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
	object.Image, object.ScaleType, object.Size = asset, Enum.ScaleType.Stretch, UDim2.fromScale(1, 1)
	object.Parent = parent
	return object
end
local function text(parent: Instance, name: string, copy: string, ui: UIConfig, weight: Enum.FontWeight?): TextLabel
	local object = Instance.new("TextLabel")
	object.Name, object.Text, object.BackgroundTransparency = name, copy, 1
	object.FontFace = Font.new(ui.FONT_ASSET, weight or Enum.FontWeight.Heavy)
	object.TextColor3, object.TextStrokeTransparency = ui.COLORS.WHITE, 1
	object.TextSize, object.TextScaled, object.TextTruncate = ui.MIN_TEXT_PIXELS, false, Enum.TextTruncate.AtEnd
	object.Size, object.Parent = UDim2.fromScale(1, 1), parent
	return object
end
local function box(object: GuiObject, x: number, y: number, width: number, height: number): ()
	object.Position, object.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(width, height)
end
local function centered(object: GuiObject, x: number, y: number, width: number, height: number): ()
	object.AnchorPoint = Vector2.new(0.5, 0.5)
	box(object, x + width / 2, y + height / 2, width, height)
end
local function corner(object: GuiObject, radius: UDim): ()
	local value = Instance.new("UICorner")
	value.CornerRadius, value.Parent = radius, object
end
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
local function padding(parent: Instance, amount: number): UIPadding
	local value = Instance.new("UIPadding")
	value.PaddingLeft, value.PaddingRight, value.PaddingTop, value.PaddingBottom =
		UDim.new(0, amount), UDim.new(0, amount), UDim.new(0, amount), UDim.new(0, amount)
	value.Parent = parent
	return value
end
local function listLayout(parent: Instance): UIListLayout
	local value = Instance.new("UIListLayout")
	value.SortOrder, value.Parent = Enum.SortOrder.LayoutOrder, parent
	return value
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
local function fit(label: TextLabel, maximum: number, ui: UIConfig): ()
	label.TextSize, label.TextScaled = math.max(ui.MIN_TEXT_PIXELS, maximum), true
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	constraint.MinTextSize, constraint.MaxTextSize, constraint.Parent =
		ui.MIN_TEXT_PIXELS, math.max(ui.MIN_TEXT_PIXELS, maximum), label
end

local function build(gui: ScreenGui, playerGui: PlayerGui, config: Config): Layout
	local ui, art, colors = config.UI, config.UI.ASSETS, config.UI.COLORS
	gui.Name, gui.ResetOnSpawn, gui.Enabled = config.SCREEN_GUI_NAME, false, false
	gui.IgnoreGuiInset, gui.ScreenInsets = true, Enum.ScreenInsets.DeviceSafeInsets
	gui.SafeAreaCompatibility, gui.ClipToDeviceSafeArea = Enum.SafeAreaCompatibility.None, true
	gui.ZIndexBehavior, gui.DisplayOrder = Enum.ZIndexBehavior.Sibling, ui.DISPLAY_ORDER
	local main = frame(gui, "Main")
	main.Size = UDim2.fromScale(1, 1)
	local top = frame(main, "TopInfoH")
	local topL, topR = image(top, "LineL", art.TOP_LEFT), image(top, "LineR", art.TOP_RIGHT)
	local kind, title = text(top, "TypeT", "", ui, Enum.FontWeight.SemiBold), text(top, "ItemT", "", ui)
	local function pill(parent: Instance, name: string, copy: string): (Frame, TextLabel)
		local root = frame(parent, name)
		local backing = image(root, "Bck", art.PILL)
		backing.ImageColor3, backing.ImageTransparency = colors.BLACK, ui.ALPHA.PILL
		return root, text(root, "T", copy, ui)
	end
	local statusH, status = pill(top, "StatusH", "")
	local statusDot = image(statusH, "Dot", art.DOT)
	statusDot.ScaleType = Enum.ScaleType.Fit
	local left, right = frame(main, "ListF"), frame(main, "DetailsF")
	local leftHeading, leftTitle = pill(left, "HeadingH", config.TEXT.LIST_TITLE)
	local rightHeading, rightTitle = pill(right, "HeadingH", config.TEXT.DETAILS_TITLE)
	local filtersH = frame(left, "FiltersH")
	local function button(parent: Instance, name: string, copy: string, chip: boolean): ImageButton
		local object = Instance.new("ImageButton")
		object.Name, object.Image, object.BackgroundTransparency = name, "", 1
		object.AutoButtonColor, object.Selectable, object.Parent = false, true, parent
		local constraint = Instance.new("UISizeConstraint")
		constraint.Name, constraint.MinSize, constraint.Parent =
			"FabricatorTouchMinimum", Vector2.new(0, ui.MIN_TARGET_PIXELS), object
		local visual: GuiObject = object
		if chip then
			visual = frame(object, "Card")
			visual.AnchorPoint, visual.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
		end
		Layout.StyleSurface(
			visual,
			ui,
			if chip then ui.ROW_RADIUS else ui.BUTTON_RADIUS,
			if chip then ui.ROW_STROKE else ui.BUTTON_STROKE
		)
		text(visual, "T", copy, ui)
		return object
	end
	local filters: { [string]: ImageButton } = {}
	for _, entry in { { "ALL", "AllB" }, { "WEAPONS", "WeaponsB" }, { "MINING", "MiningB" }, { "SUIT", "SuitB" } } do
		filters[entry[1]] = button(filtersH, entry[2], ui.FILTER_LABELS[entry[1]], true)
	end
	local list, body = scroll(left, "ScrollingFrame", ui), scroll(right, "BodyH", ui)
	local listPad, bodyPad = padding(list, 0), padding(body, 0)
	local rowsLayout, bodyLayout = listLayout(list), listLayout(body)
	local description = text(body, "DescriptionT", "", ui, Enum.FontWeight.SemiBold)
	description.AutomaticSize, description.TextWrapped, description.TextTruncate =
		Enum.AutomaticSize.Y, true, Enum.TextTruncate.None
	description.TextXAlignment, description.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	local descStroke = Layout.StyleSurface(description, ui, ui.CARD_RADIUS, ui.CARD_STROKE)
	description.BackgroundTransparency, descStroke.Transparency = ui.ALPHA.CARD, ui.ALPHA.CARD_EDGE
	-- Description has its own subtle inner edge; no outer row/button outline.
	local descriptionEdge = description:FindFirstChild("OuterEdge") :: Frame
	descriptionEdge:Destroy()
	local descPadding = padding(description, 0)
	description.LayoutOrder = 1
	local function info(name: string, copy: string, order: number): Info
		local root = frame(body, name)
		root.LayoutOrder = order
		local border = Layout.StyleSurface(root, ui, ui.BAR_RADIUS, ui.BAR_STROKE)
		root.BackgroundColor3, root.BackgroundTransparency, border.Transparency = colors.WHITE, ui.ALPHA.STATUS_BAR, 0
		local label, value = text(root, "NameT", copy, ui), text(root, "ValueT", "", ui)
		label.TextXAlignment, value.TextXAlignment = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
		label.TextColor3, value.TextColor3 = colors.DARK, colors.DARK
		return { root = root, name = label, value = value }
	end
	local stock, unlock = info("StockH", config.TEXT.STOCK_TITLE, 2), info("UnlockH", config.TEXT.UNLOCK_TITLE, 3)
	local materialsHeader, materialsTitle = pill(body, "MaterialsHeader", config.TEXT.MATERIALS_TITLE)
	materialsHeader.LayoutOrder = 4
	local materials = frame(body, "MaterialsH")
	materials.LayoutOrder, materials.AutomaticSize = 5, Enum.AutomaticSize.Y
	local materialsLayout = listLayout(materials)
	local hint = text(body, "HintT", config.TEXT.SHARED_HINT, ui, Enum.FontWeight.SemiBold)
	hint.LayoutOrder, hint.TextWrapped, hint.AutomaticSize, hint.TextTransparency =
		6, true, Enum.AutomaticSize.Y, ui.ALPHA.TEXT_DIM
	local bottom = frame(main, "BottomButtons")
	local bottomL, bottomR = image(bottom, "LineL", art.BOTTOM_LEFT), image(bottom, "LineR", art.BOTTOM_RIGHT)
	local back, craft =
		button(bottom, "BackB", config.TEXT.BACK, false), button(bottom, "CraftB", config.TEXT.CRAFT, false)
	local itemRows: { Item }, headers: { Header }, materialRows: { Material } = {}, {}, {}
	local refs: Layout
	-- Measurement is event-driven, cached per layout, and uses the actual Inter face.
	-- Fonts can yield on first load; this first measure happens before parenting the GUI.
	local boundsCache: { [string]: Vector2 } = {}
	local function measure(copy: string, size: number, width: number): Vector2
		local key = `{size}:{width}:{copy}`
		local cached = boundsCache[key]
		if cached then
			return cached
		end
		local params = Instance.new("GetTextBoundsParams")
		params.Text, params.Font, params.Size, params.Width = copy, title.FontFace, size, width
		local ok, bounds = pcall(function(): Vector2
			return TextService:GetTextBoundsAsync(params)
		end)
		params:Destroy()
		if not ok then
			error(`[FabricatorMenuLayout] Inter measurement unavailable: {bounds}`)
		end
		boundsCache[key] = bounds
		return bounds
	end
	measure("Fabricator", ui.MIN_TEXT_PIXELS, ui.TEXT_MEASURE_WIDTH)
	local function newItem(name: string): Item
		local root = button(list, name, "", true)
		local card = root:FindFirstChild("Card") :: Frame
		(card:FindFirstChild("T") :: TextLabel):Destroy()
		-- Guidance reads this direct-child flag; it is not a second visible surface.
		local selected = frame(root, "Selected")
		selected.Size, selected.Visible = UDim2.fromScale(0, 0), false
		local icon, label = image(card, "IconI", ""), text(card, "NameT", "", ui)
		icon.ScaleType = Enum.ScaleType.Fit
		label.TextXAlignment, label.TextWrapped = Enum.TextXAlignment.Left, true
		label.LineHeight = ui.TEXT_LINE_HEIGHT
		local mark = frame(card, "MarkH")
		local dot, markText = image(mark, "Dot", art.DOT), text(mark, "T", "", ui)
		dot.ScaleType, dot.ImageColor3, markText.TextXAlignment =
			Enum.ScaleType.Fit, colors.GREEN, Enum.TextXAlignment.Right
		local row: Item = {
			root = root,
			card = card,
			stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke,
			selected = selected,
			icon = icon,
			name = label,
			mark = mark,
			dot = dot,
			markText = markText,
		}
		table.insert(itemRows, row)
		return row
	end
	local function newHeader(name: string): Header
		local root = frame(list, name)
		local label, underline = text(root, "T", "", ui), image(root, "Underline", art.UNDERLINE)
		label.TextXAlignment, label.TextTransparency, underline.ImageTransparency =
			Enum.TextXAlignment.Left, ui.ALPHA.HEADER, ui.ALPHA.UNDERLINE
		local h = { root = root, text = label, underline = underline }
		table.insert(headers, h)
		return h
	end
	local function newMaterial(name: string): Material
		local root = frame(materials, name)
		local border = Layout.StyleSurface(root, ui, ui.BAR_RADIUS, ui.BAR_STROKE)
		root.BackgroundColor3, root.BackgroundTransparency, border.Transparency = colors.WHITE, ui.ALPHA.STATUS_BAR, 0
		local label = text(root, "NameT", "", ui)
		label.TextXAlignment, label.TextColor3 = Enum.TextXAlignment.Left, colors.DARK
		local valueH = frame(root, "ValueH")
		local valueLayout = listLayout(valueH)
		valueLayout.FillDirection, valueLayout.HorizontalAlignment, valueLayout.VerticalAlignment =
			Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center
		local dot, value = image(valueH, "Dot", art.DOT), text(valueH, "ValueT", "", ui)
		dot.ScaleType, dot.LayoutOrder, value.LayoutOrder = Enum.ScaleType.Fit, 1, 2
		value.AutomaticSize, value.TextTruncate, value.TextColor3 =
			Enum.AutomaticSize.X, Enum.TextTruncate.None, colors.DARK
		local track = frame(root, "Track")
		track.BackgroundColor3, track.BackgroundTransparency = colors.BLACK, ui.ALPHA.TRACK
		corner(track, UDim.new(0.5, 0))
		local fill = frame(track, "Fill")
		fill.BackgroundTransparency = 0
		corner(fill, UDim.new(0.5, 0))
		local row: Material = { root = root, name = label, value = value, dot = dot, track = track, fill = fill }
		table.insert(materialRows, row)
		return row
	end
	local function setPadding(value: UIPadding, amount: number): ()
		value.PaddingLeft, value.PaddingRight, value.PaddingTop, value.PaddingBottom =
			UDim.new(0, amount), UDim.new(0, amount), UDim.new(0, amount), UDim.new(0, amount)
	end
	local function resize(size: Vector2?): ()
		local viewport = size or main.AbsoluteSize
		local m = Layout.GetMetrics(viewport, ui)
		refs.metrics = m
		local pw = m.PANEL_WIDTH
		box(top, 0, 0, viewport.X, m.PANEL_Y)
		box(kind, 0, m.TYPE_Y, viewport.X, m.TYPE_HEIGHT)
		kind.TextSize = m.TYPE_TEXT
		local titleWidth = math.min(m.NAME_WIDTH, viewport.X - m.SIDE_MARGIN * 2)
		box(title, (viewport.X - titleWidth) / 2, m.NAME_Y, titleWidth, m.NAME_HEIGHT)
		fit(title, m.NAME_TEXT, ui)
		local lineWidth = math.max(0, math.min(m.TOP_LINE_WIDTH, viewport.X / 2 - m.LINE_MARGIN))
		box(topL, m.LINE_MARGIN, m.TOP_LINE_Y, lineWidth, m.TOP_LINE_HEIGHT)
		box(topR, viewport.X - m.LINE_MARGIN - lineWidth, m.TOP_LINE_Y, lineWidth, m.TOP_LINE_HEIGHT)
		box(statusH, (viewport.X - m.PILL_WIDTH) / 2, m.PILL_Y, m.PILL_WIDTH, m.PILL_HEIGHT)
		status.TextSize = m.PILL_TEXT
		local statusWidth = measure(status.Text, m.PILL_TEXT, ui.TEXT_MEASURE_WIDTH).X
		box(status, m.PILL_DOT + m.PILL_GAP, 0, m.PILL_WIDTH - m.PILL_DOT - m.PILL_GAP, m.PILL_HEIGHT)
		fit(status, m.PILL_TEXT, ui)
		box(
			statusDot,
			math.max(m.PILL_GAP, (m.PILL_WIDTH - statusWidth - m.PILL_DOT - m.PILL_GAP) / 2),
			(m.PILL_HEIGHT - m.PILL_DOT) / 2,
			m.PILL_DOT,
			m.PILL_DOT
		)
		box(left, m.SIDE_MARGIN, m.PANEL_Y, pw, m.PANEL_HEIGHT)
		box(right, viewport.X - m.SIDE_MARGIN - pw, m.PANEL_Y, pw, m.PANEL_HEIGHT)
		for _, heading in { leftHeading, rightHeading } do
			box(heading, 0, 0, math.min(pw, m.HEADING_WIDTH), m.HEADING_HEIGHT)
		end
		leftTitle.TextSize, rightTitle.TextSize = m.HEADING_TEXT, m.HEADING_TEXT
		local chipText = math.floor(m.CHIP_TEXT)
		local function chipTotal(): number
			local total = m.CHIP_GAP * (#FILTERS - 1)
			for _, id in FILTERS do
				total += math.ceil(measure(ui.FILTER_LABELS[id], chipText, ui.TEXT_MEASURE_WIDTH).X) + m.CHIP_PAD * 2
			end
			return total
		end
		-- Reserve horizontal growth as well as the gap between neighboring visuals.
		local growth = math.max(config.MOTION.HOVER_SCALE, config.MOTION.SELECTION_SCALE) - 1
		local filterInset = math.ceil(pw * growth / 2 + ui.OUTLINE_STROKE)
		while chipText > ui.MIN_TEXT_PIXELS and chipTotal() > pw - filterInset * 2 do
			chipText -= 1
		end
		local hitHeight = math.max(ui.MIN_TARGET_PIXELS, m.CHIP_HEIGHT)
		box(
			filtersH,
			filterInset,
			m.FILTER_Y - m.PANEL_Y - (hitHeight - m.CHIP_HEIGHT) / 2,
			pw - filterInset * 2,
			hitHeight
		)
		local chipX = 0
		for _, id in FILTERS do
			local b = filters[id]
			local visual = b:FindFirstChild("Card") :: Frame
			local width = math.ceil(measure(ui.FILTER_LABELS[id], chipText, ui.TEXT_MEASURE_WIDTH).X) + m.CHIP_PAD * 2
			box(b, chipX, 0, width, hitHeight)
			visual.Size = UDim2.fromOffset(width, m.CHIP_HEIGHT);
			(visual:FindFirstChild("T") :: TextLabel).TextSize = chipText
			chipX += width + m.CHIP_GAP
		end
		local pad = math.ceil(
			pw * growth / 2 + math.max(ui.SELECTED_STROKE, ui.BAR_STROKE) + ui.OUTLINE_STROKE + ui.SCROLL_EDGE_PIXELS
		)
		local contentWidth = math.max(0, pw - pad * 2 - m.SCROLLBAR)
		setPadding(listPad, pad)
		setPadding(bodyPad, pad)
		box(list, 0, m.LIST_Y - m.PANEL_Y, pw, math.max(0, m.PANEL_HEIGHT - (m.LIST_Y - m.PANEL_Y)))
		box(body, 0, m.FILTER_Y - m.PANEL_Y, pw, math.max(0, m.PANEL_HEIGHT - (m.FILTER_Y - m.PANEL_Y)))
		list.ScrollBarThickness, body.ScrollBarThickness = m.SCROLLBAR, m.SCROLLBAR
		rowsLayout.Padding, materialsLayout.Padding, bodyLayout.Padding =
			UDim.new(0, m.ROW_GAP), UDim.new(0, m.ROW_GAP), UDim.new(0, m.BODY_GAP)
		for _, row in itemRows do
			row.root.Size, row.card.Size = UDim2.fromOffset(contentWidth, m.ROW_HEIGHT), UDim2.fromScale(1, 1)
			local markKind = row.root:GetAttribute("MarkKind")
			local markWidth = if markKind == "None"
				then 0
				elseif markKind == "Ready" then m.DOT
				else math.ceil(measure(row.markText.Text, m.MARK_TEXT, ui.TEXT_MEASURE_WIDTH).X)
			box(row.icon, m.ROW_PAD_LEFT, (m.ROW_HEIGHT - m.ICON) / 2, m.ICON, m.ICON)
			local nameX = m.ROW_PAD_LEFT + m.ICON + m.ICON_GAP
			local nameWidth = math.max(0, contentWidth - nameX - markWidth - m.ROW_PAD_RIGHT - m.MARK_GAP)
			box(row.name, nameX, 0, nameWidth, m.ROW_HEIGHT)
			row.markText.TextSize = m.MARK_TEXT
			box(row.mark, contentWidth - markWidth - m.ROW_PAD_RIGHT, 0, markWidth, m.ROW_HEIGHT)
			box(row.dot, markWidth - m.DOT, (m.ROW_HEIGHT - m.DOT) / 2, m.DOT, m.DOT)
			local full = row.root:GetAttribute("DisplayName")
			local copy = if type(full) == "string" then full else row.name.Text
			local textSize = math.floor(m.ROW_TEXT)
			local function fits(value: string): boolean
				return measure(value, textSize, math.max(1, nameWidth)).Y
					<= math.min(m.ROW_HEIGHT, textSize * ui.NAME_LINES * ui.TEXT_LINE_HEIGHT)
			end
			while textSize > ui.MIN_TEXT_PIXELS and not fits(copy) do
				textSize -= 1
			end
			if not fits(copy) then
				local ends: { number } = {}
				for _, last in utf8.graphemes(copy) do
					table.insert(ends, last)
				end
				local low, high = 0, #ends
				while low < high do
					local mid = math.ceil((low + high) / 2)
					if fits(string.sub(copy, 1, ends[mid]) .. "…") then
						low = mid
					else
						high = mid - 1
					end
				end
				copy = (if low > 0 then string.sub(copy, 1, ends[low]) else "") .. "…"
			end
			row.name.Text, row.name.TextSize = copy, textSize
		end
		for _, h in headers do
			h.root.Size = UDim2.fromOffset(contentWidth, m.HEADER_HEIGHT)
			box(h.text, 0, 0, contentWidth, m.HEADER_HEIGHT - m.UNDERLINE_HEIGHT)
			h.text.TextSize = m.HEADER_TEXT
			box(
				h.underline,
				0,
				m.HEADER_HEIGHT - m.UNDERLINE_HEIGHT,
				math.min(contentWidth, m.UNDERLINE_WIDTH),
				m.UNDERLINE_HEIGHT
			)
		end
		description.Size, description.TextSize = UDim2.fromOffset(contentWidth, 0), m.BODY_TEXT
		setPadding(descPadding, m.DESCRIPTION_PAD)
		for _, infoRow in { stock, unlock } do
			infoRow.root.Size = UDim2.fromOffset(contentWidth, m.INFO_HEIGHT)
			local valueWidth =
				math.min(contentWidth / 2, measure(infoRow.value.Text, m.INFO_TEXT, ui.TEXT_MEASURE_WIDTH).X)
			box(
				infoRow.name,
				m.ROW_PAD_LEFT,
				0,
				contentWidth - valueWidth - m.ROW_PAD_LEFT - m.ROW_PAD_RIGHT - m.MARK_GAP,
				m.INFO_HEIGHT
			)
			box(infoRow.value, contentWidth - valueWidth - m.ROW_PAD_RIGHT, 0, valueWidth, m.INFO_HEIGHT)
			fit(infoRow.name, m.INFO_TEXT, ui)
			fit(infoRow.value, m.INFO_TEXT, ui)
		end
		materialsHeader.Size =
			UDim2.fromOffset(math.min(contentWidth, m.MATERIAL_HEADING_WIDTH), m.MATERIAL_HEADING_HEIGHT)
		materialsTitle.TextSize = m.HEADING_TEXT
		fit(materialsTitle, m.HEADING_TEXT, ui)
		materials.Size = UDim2.fromOffset(contentWidth, 0)
		for _, row in materialRows do
			row.root.Size = UDim2.fromOffset(contentWidth, m.MATERIAL_HEIGHT)
			box(row.name, m.MATERIAL_PAD, 0, contentWidth / 2 - m.MATERIAL_PAD, m.MATERIAL_LABEL_HEIGHT)
			local valueH = row.value.Parent :: Frame
			box(valueH, contentWidth / 2, 0, contentWidth / 2 - m.MATERIAL_PAD, m.MATERIAL_LABEL_HEIGHT);
			(valueH:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding = UDim.new(0, m.VALUE_GAP)
			row.dot.Size, row.value.Size = UDim2.fromOffset(m.DOT, m.DOT), UDim2.fromOffset(0, m.MATERIAL_LABEL_HEIGHT)
			row.name.TextSize, row.value.TextSize = m.MATERIAL_TEXT, m.MATERIAL_TEXT
			box(
				row.track,
				m.MATERIAL_PAD,
				m.MATERIAL_HEIGHT - m.TRACK_BOTTOM - m.TRACK_HEIGHT,
				contentWidth - m.MATERIAL_PAD * 2,
				m.TRACK_HEIGHT
			)
		end
		hint.Size, hint.TextSize = UDim2.fromOffset(contentWidth, 0), m.HINT_TEXT
		box(bottom, 0, m.BUTTON_Y, viewport.X, viewport.Y - m.BUTTON_Y)
		local buttonX = (viewport.X - m.BUTTON_WIDTH * 2 - m.BUTTON_GAP) / 2
		centered(back, buttonX, 0, m.BUTTON_WIDTH, m.BUTTON_HEIGHT)
		centered(craft, buttonX + m.BUTTON_WIDTH + m.BUTTON_GAP, 0, m.BUTTON_WIDTH, m.BUTTON_HEIGHT)
		for _, b in { back, craft } do
			fit(b:FindFirstChild("T") :: TextLabel, m.BUTTON_TEXT, ui)
		end
		local bottomWidth = math.max(0, math.min(m.BOTTOM_LINE_WIDTH, buttonX - m.LINE_MARGIN))
		bottomL.Visible, bottomR.Visible = m.BOTTOM_LINE_HEIGHT > 0, m.BOTTOM_LINE_HEIGHT > 0
		box(bottomL, m.LINE_MARGIN, viewport.Y - m.BOTTOM_LINE_BOTTOM - m.BUTTON_Y, bottomWidth, m.BOTTOM_LINE_HEIGHT)
		box(
			bottomR,
			viewport.X - m.LINE_MARGIN - bottomWidth,
			viewport.Y - m.BOTTOM_LINE_BOTTOM - m.BUTTON_Y,
			bottomWidth,
			m.BOTTOM_LINE_HEIGHT
		)
	end
	local connection: RBXScriptConnection? = nil
	refs = {
		gui = gui,
		main = main,
		top = top,
		listPanel = left,
		details = right,
		bottom = bottom,
		title = title,
		kind = kind,
		status = status,
		statusDot = statusDot,
		list = list,
		body = body,
		description = description,
		stock = stock,
		unlock = unlock,
		materials = materials,
		craft = craft,
		back = back,
		craftText = craft:FindFirstChild("T") :: TextLabel,
		backText = back:FindFirstChild("T") :: TextLabel,
		filters = filters,
		metrics = {},
		NewItem = newItem,
		NewHeader = newHeader,
		NewMaterial = newMaterial,
		Resize = resize,
		Destroy = function(): ()
			if connection then
				connection:Disconnect()
				connection = nil
			end
			table.clear(boundsCache)
			gui:Destroy()
		end,
	}
	refs.NewItem("ItemTemp").root.Visible = false
	refs.NewHeader("HeaderTemp").root.Visible = false
	refs.NewMaterial("MatTemp").root.Visible = false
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
