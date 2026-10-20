--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
type Config = typeof(require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU)
type UIConfig = typeof(require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU.UI)
export type Metrics = { [string]: number }
export type Header = { root: Frame, text: TextLabel, underline: ImageLabel }
export type Item = {
	root: ImageButton,
	back: ImageLabel,
	selected: Frame,
	icon: ImageLabel,
	name: TextLabel,
	mark: Frame,
	dot: ImageLabel,
	markText: TextLabel,
}
export type Material =
	{ root: Frame, name: TextLabel, value: TextLabel, dot: ImageLabel, track: ImageLabel, fill: Frame }
export type Info = { root: ImageLabel, name: TextLabel, value: TextLabel }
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
	backHint: TextLabel,
	craftHint: TextLabel,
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

function Layout.GetMetrics(size: Vector2, config: UIConfig): Metrics
	local phone: Metrics = config.PHONE :: Metrics
	local desktop: Metrics = config.DESKTOP :: Metrics
	-- Scale by the tighter dimension: on 4:3 tablets width limits, so the panels
	-- shrink with it and the machine stays visible between them. Panel height
	-- still follows the screen height, so tall screens get longer lists.
	local heightT = math.clamp((size.Y - phone.HEIGHT) / (desktop.HEIGHT - phone.HEIGHT), 0, 1)
	local t = math.min(heightT, math.clamp((size.X - phone.WIDTH) / (desktop.WIDTH - phone.WIDTH), 0, 1))
	local result: Metrics = {}
	for key, value in phone do
		result[key] = value + (desktop[key] - value) * t
	end
	result.PANEL_WIDTH = math.min(result.PANEL_WIDTH, (size.X - result.SIDE_MARGIN * 2 - config.MIN_CENTRE_PIXELS) / 2)
	result.PANEL_HEIGHT = math.min(
		phone.PANEL_HEIGHT + (desktop.PANEL_HEIGHT - phone.PANEL_HEIGHT) * heightT,
		size.Y - result.PANEL_Y - result.BUTTON_BOTTOM - result.BUTTON_HEIGHT - config.PANEL_BUTTON_GAP
	)
	result.ROW_HEIGHT = math.max(config.MIN_TARGET_PIXELS, result.ROW_HEIGHT)
	return result
end

local function frame(parent: Instance, name: string): Frame
	local value = Instance.new("Frame")
	value.Name, value.BackgroundTransparency, value.BorderSizePixel = name, 1, 0
	value.Parent = parent
	return value
end

local function image(parent: Instance, name: string, asset: string): ImageLabel
	local value = Instance.new("ImageLabel")
	value.Name, value.BackgroundTransparency, value.BorderSizePixel = name, 1, 0
	value.Image, value.ScaleType = asset, Enum.ScaleType.Stretch
	value.Size = UDim2.fromScale(1, 1)
	value.Parent = parent
	return value
end

local function text(parent: Instance, name: string, copy: string, config: UIConfig, weight: Enum.FontWeight?): TextLabel
	local value = Instance.new("TextLabel")
	value.Name, value.Text, value.BackgroundTransparency = name, copy, 1
	value.FontFace = Font.new(config.FONT_ASSET, weight or Enum.FontWeight.Heavy)
	value.TextColor3, value.TextStrokeTransparency = config.COLORS.DARK, 1
	value.TextSize, value.TextScaled = config.MIN_TEXT_PIXELS, false
	value.TextTruncate = Enum.TextTruncate.AtEnd
	value.Size = UDim2.fromScale(1, 1)
	value.Parent = parent
	return value
end

local function button(parent: Instance, name: string, asset: string, copy: string, config: UIConfig): ImageButton
	local value = Instance.new("ImageButton")
	value.Name, value.Image, value.BackgroundTransparency = name, asset, 1
	value.ScaleType, value.AutoButtonColor, value.Selectable = Enum.ScaleType.Stretch, false, true
	value.Parent = parent
	text(value, "T", copy, config).TextColor3 = config.COLORS.WHITE
	return value
end

local function box(object: GuiObject, x: number, y: number, width: number, height: number): ()
	object.Position, object.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(width, height)
end

local function listLayout(parent: Instance): UIListLayout
	local value = Instance.new("UIListLayout")
	value.SortOrder = Enum.SortOrder.LayoutOrder
	value.Parent = parent
	return value
end

local function scroll(parent: Instance, name: string, config: UIConfig): ScrollingFrame
	local value = Instance.new("ScrollingFrame")
	value.Name, value.BackgroundTransparency, value.BorderSizePixel = name, 1, 0
	value.CanvasSize, value.AutomaticCanvasSize = UDim2.fromScale(0, 0), Enum.AutomaticSize.Y
	value.ScrollingDirection, value.ScrollBarImageColor3 = Enum.ScrollingDirection.Y, config.COLORS.DARK
	value.ClipsDescendants = true
	value.Parent = parent
	return value
end

local function build(gui: ScreenGui, playerGui: PlayerGui, config: Config): Layout
	local ui, art, colors = config.UI, config.UI.ASSETS, config.UI.COLORS
	gui.Name, gui.ResetOnSpawn, gui.Enabled = config.SCREEN_GUI_NAME, false, false
	gui.IgnoreGuiInset, gui.ScreenInsets = true, Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior, gui.DisplayOrder = Enum.ZIndexBehavior.Sibling, ui.DISPLAY_ORDER
	local main = frame(gui, "Main")
	main.Size = UDim2.fromScale(1, 1)
	local top = frame(main, "TopInfoH")
	local topL, topR = image(top, "LineL", art.TOP_LEFT), image(top, "LineR", art.TOP_RIGHT)
	local kind = text(top, "TypeT", "", ui, Enum.FontWeight.SemiBold)
	kind.TextColor3, kind.TextTransparency = colors.WHITE, ui.ALPHA.TYPE
	local title = text(top, "ItemT", "", ui)
	title.TextColor3 = colors.WHITE
	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MinTextSize, titleConstraint.Parent = ui.MIN_TEXT_PIXELS, title
	title.TextScaled = true
	local statusH = frame(top, "StatusH")
	local backing = image(statusH, "Bck", art.PILL)
	backing.ImageColor3, backing.ImageTransparency = colors.BLACK, ui.ALPHA.PILL
	local statusDot = image(statusH, "Dot", art.DOT)
	statusDot.ImageColor3, statusDot.ScaleType = colors.GREEN, Enum.ScaleType.Fit
	local status = text(statusH, "T", "", ui)
	status.TextColor3 = colors.WHITE
	local function panel(name: string, heading: string, subtitle: string): (Frame, ImageLabel, TextLabel, TextLabel)
		local root = frame(main, name)
		image(root, "Paper", art.PAPER)
		local arrows = image(root, "Arrows", art.ARROWS)
		arrows.ImageColor3 = colors.DARK
		return root,
			arrows,
			text(root, "TitleT", heading, ui),
			text(root, "SubtitleT", subtitle, ui, Enum.FontWeight.SemiBold)
	end
	local left, leftArrows, leftTitle, leftSubtitle = panel("ListF", config.TEXT.LIST_TITLE, config.TEXT.LIST_SUBTITLE)
	local right, rightArrows, rightTitle, rightSubtitle =
		panel("DetailsF", config.TEXT.DETAILS_TITLE, config.TEXT.DETAILS_SUBTITLE)
	local filtersH = frame(left, "FiltersH")
	local filters: { [string]: ImageButton } = {}
	for _, entry in { { "ALL", "AllB" }, { "WEAPONS", "WeaponsB" }, { "MINING", "MiningB" }, { "SUIT", "SuitB" } } do
		filters[entry[1]] = button(filtersH, entry[2], art.GREY, entry[1], ui)
	end
	local list = scroll(left, "ScrollingFrame", ui)
	local rowsLayout = listLayout(list)
	local body = scroll(right, "BodyH", ui)
	local description = text(body, "DescriptionT", "", ui, Enum.FontWeight.Regular)
	description.TextWrapped, description.TextXAlignment, description.TextYAlignment =
		true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	local function info(name: string, copy: string): Info
		local root = image(body, name, art.ROW)
		local label, value = text(root, "NameT", copy, ui), text(root, "ValueT", "", ui)
		label.TextXAlignment, value.TextXAlignment = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
		return { root = root, name = label, value = value }
	end
	local stock, unlock = info("StockH", config.TEXT.STOCK_TITLE), info("UnlockH", config.TEXT.UNLOCK_TITLE)
	local function header(parent: Instance, name: string): Header
		local root = frame(parent, name)
		local label = text(root, "T", "", ui)
		label.TextXAlignment, label.TextTransparency = Enum.TextXAlignment.Left, ui.ALPHA.HEADER
		local underline = image(root, "Underline", art.UNDERLINE)
		underline.ImageColor3, underline.ImageTransparency = colors.DARK, ui.ALPHA.UNDERLINE
		return { root = root, text = label, underline = underline }
	end
	local materialsHeader = header(body, "MaterialsHeader")
	materialsHeader.text.Text = string.gsub(config.TEXT.MATERIALS_TITLE, ".", "%0" .. config.TEXT.HEADER_SPACING)
	local materials = frame(body, "MaterialsH")
	local materialsLayout = listLayout(materials)
	local hint = text(body, "HintT", config.TEXT.SHARED_HINT, ui, Enum.FontWeight.SemiBold)
	local bottom = frame(main, "BottomButtons")
	local bottomL, bottomR = image(bottom, "LineL", art.BOTTOM_LEFT), image(bottom, "LineR", art.BOTTOM_RIGHT)
	local back, craft =
		button(bottom, "BackB", art.GREY, config.TEXT.BACK, ui),
		button(bottom, "CraftB", art.GREEN, config.TEXT.CRAFT, ui)
	local backHint, craftHint =
		text(bottom, "BackHintT", config.TEXT.BACK_HINT, ui), text(bottom, "CraftHintT", config.TEXT.CRAFT_HINT, ui)
	backHint.TextColor3, craftHint.TextColor3 = colors.WHITE, colors.WHITE
	local craftConstraint = Instance.new("UITextSizeConstraint")
	craftConstraint.MinTextSize, craftConstraint.Parent = ui.MIN_TEXT_PIXELS, craft:FindFirstChild("T")
	local craftLabel = craft:FindFirstChild("T") :: TextLabel
	craftLabel.TextScaled = true
	local itemRows: { Item } = {}
	local headers: { Header } = { materialsHeader }
	local materialRows: { Material } = {}
	local refs: Layout
	local function minimum(object: GuiObject): ()
		local constraint = Instance.new("UISizeConstraint")
		constraint.Name, constraint.MinSize = "FabricatorTouchMinimum", Vector2.new(0, ui.MIN_TARGET_PIXELS)
		constraint.Parent = object
	end
	minimum(back)
	minimum(craft)
	local function newItem(name: string): Item
		local root = button(list, name, "", "", ui)
		local unusedText = root:FindFirstChild("T") :: TextLabel
		unusedText:Destroy()
		local backArt = image(root, "Back", art.ROW)
		local selected = frame(root, "Selected")
		selected.Size, selected.BackgroundColor3, selected.BackgroundTransparency =
			UDim2.fromScale(1, 1), colors.DARK, 0
		image(selected, "Back", art.ROW).ImageTransparency = ui.ALPHA.SELECTED_ART
		local notch = frame(selected, "Notch")
		notch.BackgroundColor3, notch.BackgroundTransparency = colors.WHITE, 0
		local icon = image(root, "IconI", "")
		icon.ScaleType = Enum.ScaleType.Fit
		local label = text(root, "NameT", "", ui)
		label.TextXAlignment = Enum.TextXAlignment.Left
		local mark = frame(root, "MarkH")
		local dot = image(mark, "Dot", art.DOT)
		dot.ScaleType, dot.ImageColor3 = Enum.ScaleType.Fit, colors.GREEN
		local markText = text(mark, "T", "", ui)
		markText.TextXAlignment = Enum.TextXAlignment.Right
		minimum(root)
		local row: Item = {
			root = root,
			back = backArt,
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
	local function newMaterial(name: string): Material
		local root = frame(materials, name)
		image(root, "Back", art.ROW)
		local label = text(root, "NameT", "", ui)
		label.TextXAlignment = Enum.TextXAlignment.Left
		local valueH = frame(root, "ValueH")
		-- Right-aligned row: the dot sits just left of the value at any text width.
		local valueLayout = listLayout(valueH)
		valueLayout.FillDirection, valueLayout.HorizontalAlignment, valueLayout.VerticalAlignment =
			Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center
		local dot = image(valueH, "Dot", art.DOT)
		dot.ScaleType, dot.LayoutOrder = Enum.ScaleType.Fit, 1
		local value = text(valueH, "ValueT", "", ui)
		value.TextXAlignment, value.LayoutOrder = Enum.TextXAlignment.Right, 2
		value.AutomaticSize, value.TextTruncate = Enum.AutomaticSize.X, Enum.TextTruncate.None
		local track = image(root, "Track", art.TRACK)
		track.ImageColor3, track.ImageTransparency = colors.DARK, ui.ALPHA.TRACK
		local fill = frame(track, "Fill")
		fill.BackgroundTransparency = 0
		local row: Material = { root = root, name = label, value = value, dot = dot, track = track, fill = fill }
		table.insert(materialRows, row)
		return row
	end
	local function resize(size: Vector2?): ()
		local viewport = size or gui.AbsoluteSize
		local m = Layout.GetMetrics(viewport, ui)
		refs.metrics = m
		local pw, contentWidth = m.PANEL_WIDTH, m.PANEL_WIDTH - m.PANEL_PAD * 2
		box(top, 0, 0, viewport.X, m.PANEL_Y)
		box(kind, 0, m.TYPE_Y, viewport.X, m.TYPE_HEIGHT)
		kind.TextSize = m.TYPE_TEXT
		box(title, (viewport.X - m.NAME_WIDTH) / 2, m.NAME_Y, m.NAME_WIDTH, m.NAME_HEIGHT)
		title.TextSize = m.NAME_TEXT
		titleConstraint.MaxTextSize = m.NAME_TEXT
		local lineWidth = math.min(m.TOP_LINE_WIDTH, (viewport.X - m.NAME_WIDTH) / 2 - m.LINE_MARGIN)
		box(topL, m.LINE_MARGIN, m.TOP_LINE_Y, lineWidth, m.TOP_LINE_HEIGHT)
		box(topR, viewport.X - m.LINE_MARGIN - lineWidth, m.TOP_LINE_Y, lineWidth, m.TOP_LINE_HEIGHT)
		box(statusH, (viewport.X - m.PILL_WIDTH) / 2, m.PILL_Y, m.PILL_WIDTH, m.PILL_HEIGHT)
		box(
			statusDot,
			(m.PILL_WIDTH - status.TextBounds.X) / 2 - m.PILL_GAP - m.PILL_DOT,
			(m.PILL_HEIGHT - m.PILL_DOT) / 2,
			m.PILL_DOT,
			m.PILL_DOT
		)
		box(status, 0, 0, m.PILL_WIDTH, m.PILL_HEIGHT)
		status.AutomaticSize, status.TextSize, status.TextXAlignment =
			Enum.AutomaticSize.None, m.PILL_TEXT, Enum.TextXAlignment.Center
		statusDot.Position = UDim2.fromOffset(
			(m.PILL_WIDTH - status.TextBounds.X) / 2 - m.PILL_GAP - m.PILL_DOT,
			(m.PILL_HEIGHT - m.PILL_DOT) / 2
		)
		box(left, m.SIDE_MARGIN, m.PANEL_Y, pw, m.PANEL_HEIGHT)
		box(right, viewport.X - m.SIDE_MARGIN - pw, m.PANEL_Y, pw, m.PANEL_HEIGHT)
		for _, parts in
			{
				{ arrows = leftArrows, heading = leftTitle, subtitle = leftSubtitle },
				{ arrows = rightArrows, heading = rightTitle, subtitle = rightSubtitle },
			}
		do
			box(parts.arrows, m.ARROWS_X, m.ARROWS_Y, pw - m.ARROWS_X * 2, m.ARROWS_HEIGHT)
			local heading, subtitle = parts.heading, parts.subtitle
			box(heading, 0, m.TITLE_Y, pw, m.TITLE_HEIGHT)
			heading.TextSize = m.TITLE_TEXT
			box(subtitle, 0, m.SUBTITLE_Y, pw, m.SUBTITLE_HEIGHT)
			subtitle.TextSize = m.SUBTITLE_TEXT
			subtitle.Visible = viewport.Y >= ui.COMPACT_HEIGHT
		end
		local chipTotal = m.CHIP_ALL + m.CHIP_WEAPONS + m.CHIP_MINING + m.CHIP_SUIT + m.CHIP_GAP * 3
		box(filtersH, (pw - chipTotal) / 2, m.FILTER_Y, chipTotal, m.CHIP_HEIGHT)
		local chipX = 0
		for _, id in { "ALL", "WEAPONS", "MINING", "SUIT" } do
			local width = m["CHIP_" .. id]
			box(filters[id], chipX, 0, width, m.CHIP_HEIGHT)
			local label = filters[id]:FindFirstChild("T") :: TextLabel
			label.TextSize = m.CHIP_TEXT
			chipX += width + m.CHIP_GAP
		end
		box(list, m.PANEL_PAD, m.LIST_Y, contentWidth, m.PANEL_HEIGHT - m.LIST_Y - m.LIST_BOTTOM)
		list.ScrollBarThickness, body.ScrollBarThickness = m.SCROLLBAR, m.SCROLLBAR
		rowsLayout.Padding, materialsLayout.Padding = UDim.new(0, m.ROW_GAP), UDim.new(0, m.ROW_GAP)
		for _, row in itemRows do
			row.root.Size = UDim2.fromOffset(contentWidth, m.ROW_HEIGHT)
			local markKind = row.root:GetAttribute("MarkKind")
			local markWidth = if markKind == "None" then 0 elseif markKind == "Ready" then m.DOT else m.MARK_WIDTH
			box(row.icon, m.ROW_PAD, (m.ROW_HEIGHT - m.ICON) / 2, m.ICON, m.ICON)
			local nameX = m.ROW_PAD + m.ICON + m.ICON_GAP
			box(row.name, nameX, 0, contentWidth - nameX - markWidth - m.ROW_PAD * 2, m.ROW_HEIGHT)
			row.name.TextSize, row.markText.TextSize = m.ROW_TEXT, m.MARK_TEXT
			box(row.mark, contentWidth - markWidth - m.ROW_PAD, 0, markWidth, m.ROW_HEIGHT)
			box(row.dot, markWidth - m.DOT, (m.ROW_HEIGHT - m.DOT) / 2, m.DOT, m.DOT)
			box(row.selected:FindFirstChild("Notch") :: Frame, 0, 0, m.NOTCH, m.ROW_HEIGHT)
		end
		for _, h in headers do
			h.root.Size = UDim2.fromOffset(contentWidth, m.HEADER_HEIGHT)
			box(h.text, 0, 0, contentWidth, m.HEADER_HEIGHT - m.UNDERLINE_HEIGHT)
			h.text.TextSize = m.HEADER_TEXT
			box(h.underline, 0, m.HEADER_HEIGHT - m.UNDERLINE_HEIGHT, m.UNDERLINE_WIDTH, m.UNDERLINE_HEIGHT)
		end
		box(body, m.PANEL_PAD, m.BODY_Y, contentWidth, m.PANEL_HEIGHT - m.BODY_Y - m.BODY_BOTTOM)
		local descriptionHeight = if viewport.Y < ui.COMPACT_HEIGHT
			then math.min(m.DESCRIPTION_HEIGHT, ui.DESCRIPTION_LINES * m.BODY_TEXT)
			else m.DESCRIPTION_HEIGHT
		box(description, 0, 0, contentWidth, descriptionHeight)
		description.TextSize = m.BODY_TEXT
		local y = descriptionHeight + m.BODY_GAP
		unlock.root.Visible = viewport.Y >= ui.COMPACT_HEIGHT
		for _, infoRow in { stock, unlock } do
			if not infoRow.root.Visible then
				continue
			end
			box(infoRow.root, 0, y, contentWidth, m.INFO_HEIGHT)
			box(infoRow.name, m.ROW_PAD, 0, contentWidth / 2, m.INFO_HEIGHT)
			box(infoRow.value, contentWidth / 2, 0, contentWidth / 2 - m.ROW_PAD, m.INFO_HEIGHT)
			infoRow.name.TextSize, infoRow.value.TextSize = m.INFO_TEXT, m.INFO_TEXT
			y += m.INFO_HEIGHT + m.BODY_GAP
		end
		materialsHeader.root.Position = UDim2.fromOffset(0, y)
		y += m.HEADER_HEIGHT + m.BODY_GAP
		local count = 0
		for _, row in materialRows do
			if not row.root.Parent then
				continue
			end
			if row.root.Visible then
				count += 1
			end
			row.root.Size = UDim2.fromOffset(contentWidth, m.MATERIAL_HEIGHT)
			box(row.name, m.MATERIAL_PAD, 0, contentWidth / 2 - m.MATERIAL_PAD, m.MATERIAL_LABEL_HEIGHT)
			local valueH = row.value.Parent :: Frame
			box(valueH, contentWidth / 2, 0, contentWidth / 2 - m.MATERIAL_PAD, m.MATERIAL_LABEL_HEIGHT)
			local valueLayout = valueH:FindFirstChildOfClass("UIListLayout") :: UIListLayout
			valueLayout.Padding = UDim.new(0, m.VALUE_GAP)
			row.dot.Size = UDim2.fromOffset(m.DOT, m.DOT)
			row.value.Size = UDim2.fromOffset(0, m.MATERIAL_LABEL_HEIGHT)
			row.name.TextSize, row.value.TextSize = m.MATERIAL_TEXT, m.MATERIAL_TEXT
			box(
				row.track,
				m.MATERIAL_PAD,
				m.MATERIAL_HEIGHT - m.TRACK_BOTTOM - m.TRACK_HEIGHT,
				contentWidth - m.MATERIAL_PAD * 2,
				m.TRACK_HEIGHT
			)
		end
		local materialHeight = math.max(0, count * (m.MATERIAL_HEIGHT + m.ROW_GAP) - m.ROW_GAP)
		box(materials, 0, y, contentWidth, materialHeight)
		box(
			hint,
			0,
			math.max(y + materialHeight + m.BODY_GAP, m.PANEL_HEIGHT - m.BODY_Y - m.FOOTER_BOTTOM - m.FOOTER_HEIGHT),
			contentWidth,
			m.FOOTER_HEIGHT
		)
		hint.TextSize = m.FOOTER_TEXT
		box(bottom, 0, viewport.Y - m.BOTTOM_BAND, viewport.X, m.BOTTOM_BAND)
		craftConstraint.MaxTextSize = m.BUTTON_TEXT
		local buttonX = (viewport.X - m.BUTTON_WIDTH * 2 - m.BUTTON_GAP) / 2
		local buttonY = m.BOTTOM_BAND - m.BUTTON_BOTTOM - m.BUTTON_HEIGHT
		box(back, buttonX, buttonY, m.BUTTON_WIDTH, m.BUTTON_HEIGHT)
		box(craft, buttonX + m.BUTTON_WIDTH + m.BUTTON_GAP, buttonY, m.BUTTON_WIDTH, m.BUTTON_HEIGHT)
		for _, b in { back, craft } do
			(b:FindFirstChild("T") :: TextLabel).TextSize = m.BUTTON_TEXT
		end
		box(backHint, buttonX - m.HINT_WIDTH - m.HINT_GAP, buttonY, m.HINT_WIDTH, m.BUTTON_HEIGHT)
		box(craftHint, buttonX + m.BUTTON_WIDTH * 2 + m.BUTTON_GAP + m.HINT_GAP, buttonY, m.HINT_WIDTH, m.BUTTON_HEIGHT)
		backHint.TextSize, craftHint.TextSize = m.HINT_TEXT, m.HINT_TEXT
		local bottomLineWidth = math.min(m.BOTTOM_LINE_WIDTH, buttonX - m.LINE_MARGIN - ui.BOTTOM_LINE_GAP)
		box(bottomL, m.LINE_MARGIN, m.BOTTOM_BAND - m.BOTTOM_LINE_BOTTOM, bottomLineWidth, m.BOTTOM_LINE_HEIGHT)
		box(
			bottomR,
			viewport.X - m.LINE_MARGIN - bottomLineWidth,
			m.BOTTOM_BAND - m.BOTTOM_LINE_BOTTOM,
			bottomLineWidth,
			m.BOTTOM_LINE_HEIGHT
		)
	end
	local connection: RBXScriptConnection? = nil
	local textConnection: RBXScriptConnection? = nil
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
		backHint = backHint,
		craftHint = craftHint,
		filters = filters,
		metrics = {},
		NewItem = newItem,
		NewMaterial = newMaterial,
		NewHeader = function(name: string): Header
			local h = header(list, name)
			table.insert(headers, h)
			return h
		end,
		Resize = resize,
		Destroy = function(): ()
			if connection then
				connection:Disconnect()
				connection = nil
			end
			if textConnection then
				textConnection:Disconnect()
				textConnection = nil
			end
			gui:Destroy()
		end,
	}
	refs.NewItem("ItemTemp").root.Visible = false
	refs.NewHeader("HeaderTemp").root.Visible = false
	refs.NewMaterial("MatTemp").root.Visible = false
	-- Complete the replacement before removing only the runtime clones.
	resize(Vector2.new(ui.PHONE.WIDTH, ui.PHONE.HEIGHT))
	for _, child in playerGui:GetChildren() do
		if child.Name == config.SCREEN_GUI_NAME and child:IsA("ScreenGui") then
			child:Destroy()
		end
	end
	gui.Parent = playerGui
	resize()
	connection = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if refs.beforeResize then
			refs.beforeResize()
		end
		resize()
		if refs.afterResize then
			refs.afterResize()
		end
	end)
	textConnection = status:GetPropertyChangedSignal("TextBounds"):Connect(function()
		local m = refs.metrics
		statusDot.Position = UDim2.fromOffset(
			(m.PILL_WIDTH - status.TextBounds.X) / 2 - m.PILL_GAP - m.PILL_DOT,
			(m.PILL_HEIGHT - m.PILL_DOT) / 2
		)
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
