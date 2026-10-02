--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Style = require(script.Parent.PartyMenuStyle)
local Templates = script.Parent.PartyMenuTemplates
local UI = GameConfig.LOBBY_QUEUE.UI
local ROSTER = GameConfig.LOBBY_QUEUE.PLAYER_LIST_UI

local Presentation = {}

local function layoutScale(panel: Frame, viewport: Vector2): number
	local mobile = UserInputService.TouchEnabled
		or viewport.X < Style.COMPACT_WIDTH
		or viewport.Y < Style.SHORT_VIEWPORT_HEIGHT
	local scale = if mobile
		then math.clamp(
			math.min(viewport.X / Style.MOBILE_REFERENCE_SIZE.X, viewport.Y / Style.MOBILE_REFERENCE_SIZE.Y)
				* Style.MOBILE_SCALE_BOOST,
			Style.MOBILE_MIN_SCALE,
			1
		)
		else 1
	local existing = panel:FindFirstChild("ResponsiveScale")
	local uiScale: UIScale
	if existing and existing:IsA("UIScale") then
		uiScale = existing
	else
		local created = Instance.new("UIScale")
		created.Name = "ResponsiveScale"
		created.Parent = panel
		uiScale = created
	end
	uiScale.Scale = scale
	return scale
end

local function frame(parent: Instance, name: string): Frame
	local found = parent:FindFirstChild(name)
	assert(found and found:IsA("Frame"), `Missing party frame {name}`)
	return found
end

local function label(parent: Instance, name: string): TextLabel
	local found = parent:FindFirstChild(name)
	assert(found and found:IsA("TextLabel"), `Missing party label {name}`)
	return found
end

local function install(gui: ScreenGui)
	if gui:GetAttribute("PartyMenuRevision") == Style.REVISION then
		return
	end
	local template = Templates:FindFirstChild(gui.Name)
	assert(template and template:IsA("ScreenGui"), `Missing party template {gui.Name}`)
	for _, descendant in gui:GetDescendants() do
		assert(not descendant:IsA("LuaSourceContainer"), "Party template replacement cannot remove authored scripts")
	end
	for _, child in gui:GetChildren() do
		child:Destroy()
	end
	for _, child in template:GetChildren() do
		child:Clone().Parent = gui
	end
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = template.DisplayOrder
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui:SetAttribute("PartyMenuRevision", Style.REVISION)
end

function Presentation.LayoutSelection(gui: ScreenGui, viewport: Vector2)
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end
	local modal = frame(frame(gui, UI.CONTAINER_NAME), UI.MODAL_NAME)
	local short = viewport.Y < Style.SHORT_VIEWPORT_HEIGHT
	local scale = layoutScale(modal, viewport)
	if scale < 1 then
		viewport = viewport * Style.MOBILE_MAX_SCREEN_FRACTION / scale
	end
	local compact = viewport.X < Style.COMPACT_WIDTH
	local padding = if short then Style.SHORT_PADDING elseif compact then Style.COMPACT_PADDING else Style.PADDING
	local gap = if short then Style.SHORT_GAP else Style.GAP
	local headerHeight = if short then Style.SHORT_HEADER_HEIGHT else Style.HEADER_HEIGHT
	local summaryHeight = if short then Style.SHORT_SUMMARY_HEIGHT else Style.SUMMARY_HEIGHT
	local actionHeight =
		math.max(Style.MIN_TOUCH_HEIGHT / scale, if short then Style.MIN_TOUCH_HEIGHT else Style.ACTION_HEIGHT)
	local width = math.min(Style.SELECTION_MAX_WIDTH, viewport.X - Style.MARGIN * 2)
	local inner = width - padding * 2
	local columns = if compact then 2 else 3
	local rows = math.ceil(GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE / columns)
	local cardHeight = if compact then Style.COMPACT_CARD_HEIGHT else Style.CARD_HEIGHT
	local gridHeight = rows * cardHeight + (rows - 1) * Style.GAP
	local naturalHeight = padding * 2 + headerHeight + gridHeight + summaryHeight + actionHeight + gap * 3
	local height = math.min(naturalHeight, viewport.Y - Style.MARGIN * 2)
	modal.Size = UDim2.fromOffset(width, height)
	label(modal, "Kicker").Position = UDim2.fromOffset(padding, padding)
	label(modal, "Kicker").Size = UDim2.fromOffset(inner - 86, 16)
	local title = label(modal, "Title")
	title.Position = UDim2.fromOffset(padding, padding + 18)
	title.Size = UDim2.fromOffset(inner, 38)
	title.TextSize = if compact then 26 else 30
	local instruction = label(modal, "Instruction")
	instruction.Visible = not short
	instruction.Position = UDim2.fromOffset(padding, padding + 56)
	instruction.Size = UDim2.fromOffset(inner, 28)
	local status = label(modal, UI.STATUS_LABEL_NAME)
	status.Position = UDim2.fromOffset(width - padding - 86, padding)
	status.Size = UDim2.fromOffset(86, 16)
	local actionY = height - padding - actionHeight
	local summaryY = actionY - gap - summaryHeight
	local summary = label(modal, UI.SUMMARY_LABEL_NAME)
	summary.Position = UDim2.fromOffset(padding, summaryY)
	summary.Size = UDim2.fromOffset(inner, summaryHeight)
	local scroll = modal:FindFirstChild("CapacityViewport") :: ScrollingFrame
	local top = padding + headerHeight + gap
	scroll.Position = UDim2.fromOffset(padding, top)
	scroll.Size = UDim2.fromOffset(inner, math.max(Style.MIN_TOUCH_HEIGHT, summaryY - gap - top))
	scroll.CanvasSize = UDim2.fromOffset(0, gridHeight)
	local cardWidth = (inner - Style.GAP * (columns - 1) - 4) / columns
	for index = 1, GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE do
		local card = scroll:FindFirstChild(string.format("%s%02d", UI.PARTY_SIZE_BUTTON_PREFIX, index)) :: GuiButton
		card.Size = UDim2.fromOffset(cardWidth, cardHeight)
		card.Position = UDim2.fromOffset(
			((index - 1) % columns) * (cardWidth + Style.GAP) + cardWidth / 2,
			math.floor((index - 1) / columns) * (cardHeight + Style.GAP) + cardHeight / 2
		)
		local value = label(card, "Value")
		value.TextSize = if compact then 32 else 38
		value.Size = UDim2.fromOffset(cardWidth - 24, 48)
		local caption = label(card, "Caption")
		caption.Position = UDim2.fromOffset(12, cardHeight - 30)
		caption.Size = UDim2.fromOffset(cardWidth - 24, 22)
		caption.TextSize = if cardWidth < 145 then 10 else 12
		local icon = card:FindFirstChild("ClassIcon") :: ImageLabel
		icon.Size = UDim2.fromOffset(if compact then 32 else 48, if compact then 32 else 48)
		icon.Position = UDim2.fromOffset(cardWidth - (if compact then 44 else 60), 16)
		label(card, "SelectedMark").Position = UDim2.fromOffset(cardWidth - 24, 0)
	end
	local backWidth = math.max(80, math.floor(inner * 0.3))
	local back = modal:FindFirstChild(UI.BACK_BUTTON_NAME) :: GuiButton
	back.Size = UDim2.fromOffset(backWidth, actionHeight)
	back.Position = UDim2.fromOffset(padding + backWidth / 2, actionY + actionHeight / 2)
	local confirmWidth = inner - backWidth - Style.GAP
	local confirm = modal:FindFirstChild(UI.CONFIRM_BUTTON_NAME) :: GuiButton
	confirm.Size = UDim2.fromOffset(confirmWidth, actionHeight)
	confirm.Position = UDim2.fromOffset(width - padding - confirmWidth / 2, actionY + actionHeight / 2)
end

function Presentation.LayoutRoster(gui: ScreenGui, viewport: Vector2)
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end
	local panel = frame(gui, ROSTER.PANEL_NAME)
	local scale = layoutScale(panel, viewport)
	viewport /= scale
	local count = gui:GetAttribute("RosterMemberCount")
	local memberCount = if type(count) == "number" then math.max(1, count) else 1
	local width = math.min(
		Style.ROSTER_MAX_WIDTH,
		math.max(Style.ROSTER_MIN_WIDTH, viewport.X * Style.ROSTER_SCREEN_FRACTION),
		viewport.X - Style.MARGIN * 2
	)
	local rowsHeight = memberCount * Style.ROSTER_ROW_HEIGHT + (memberCount - 1) * Style.ROSTER_ROW_GAP
	local height =
		math.min(rowsHeight + Style.ROSTER_HEADER_HEIGHT + Style.ROSTER_FOOTER_HEIGHT, viewport.Y - Style.MARGIN * 2)
	panel.Size = UDim2.fromOffset(width, height)
	local content = frame(panel, ROSTER.CONTENT_NAME)
	local counter = label(content, "Capacity")
	counter.Position = UDim2.new(1, -116, 0, 49)
	label(content, "Title").TextSize = if width < 350 then 26 else 30
	local scroll = content:FindFirstChild("RosterViewport") :: ScrollingFrame
	scroll.CanvasSize = UDim2.fromOffset(0, rowsHeight)
	frame(scroll, ROSTER.ROWS_NAME).Size = UDim2.new(1, -4, 0, rowsHeight)
	for _, descendant in scroll:GetDescendants() do
		if descendant:IsA("GuiButton") then
			local authoredSize = descendant:GetAttribute("AuthoredTouchSize")
			if typeof(authoredSize) ~= "UDim2" then
				authoredSize = descendant.Size
				descendant:SetAttribute("AuthoredTouchSize", authoredSize)
			end
			local size = Style.MIN_TOUCH_HEIGHT / scale
			descendant.Size = if scale < 1 then UDim2.fromOffset(size, size) else authoredSize :: UDim2
		end
	end
end

local function bindLayout(gui: ScreenGui, host: Frame, layout: (ScreenGui, Vector2) -> ())
	local connection = host:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		layout(gui, host.AbsoluteSize)
	end)
	gui.Destroying:Once(function()
		connection:Disconnect()
	end)
	layout(gui, host.AbsoluteSize)
end

function Presentation.PrepareSelection(gui: ScreenGui)
	install(gui)
	bindLayout(gui, frame(gui, UI.CONTAINER_NAME), Presentation.LayoutSelection)
end

function Presentation.PrepareRoster(gui: ScreenGui)
	install(gui)
	bindLayout(gui, frame(gui, "SafeArea"), Presentation.LayoutRoster)
end

function Presentation.RenderSelection(card: GuiButton, selected: boolean)
	label(card, "Value").TextColor3 = if selected then Style.CYAN else Style.ICE
	label(card, "SelectedMark").Visible = selected
end

function Presentation.RenderMember(slot: Frame, iconId: string?, leader: boolean)
	local icon = slot:FindFirstChild("ClassIcon") :: ImageLabel
	icon.Image = iconId or GameConfig.CLASSES.DEFINITIONS[GameConfig.CLASSES.DEFAULT_CLASS_ID].icon
	label(slot, "LeaderLabel").Visible = leader
end

function Presentation.RenderRoster(gui: ScreenGui, count: number, capacity: number)
	gui:SetAttribute("RosterMemberCount", count)
	local content = frame(frame(gui, ROSTER.PANEL_NAME), ROSTER.CONTENT_NAME)
	label(content, "Capacity").Text = string.format("%02d / %02d", count, capacity)
	Presentation.LayoutRoster(gui, frame(gui, "SafeArea").AbsoluteSize)
end

return Presentation
