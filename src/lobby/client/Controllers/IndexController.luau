--!strict

-- Lobby Items & Aliens Index screen (docs/specs/items-aliens-index.md). It
-- binds the artist's LobbyHUD button and IndexUI screen by name; until both
-- ScreenGuis exist it only tracks the server's snapshot. All text comes from
-- IndexRules, and the server owns every write.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local MiningConfig = require(ReplicatedStorage.Shared.Config.MiningConfig)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local IndexLayout = require(script.Parent.Parent.UI.IndexLayout)
local LobbyIndexButton = require(script.Parent.Parent.UI.LobbyIndexButton)
local LobbyPanels = require(script.Parent.Parent.Modules.LobbyPanels)

type EntryState = {
	stage: number,
	isNew: boolean,
}
type SnapshotEntry = {
	id: string,
	stage: number,
	isNew: boolean,
}
type Binding = {
	hud: ScreenGui,
	-- The code-built HUD is the Index's own; the artist's LobbyHUD belongs to LobbyHUDController,
	-- which hides it and gives its buttons motion.
	ownsHud: boolean,
	screen: ScreenGui,
	indexButton: GuiButton,
	badge: GuiObject?,
	badgeCount: TextLabel?,
	root: GuiObject,
	closeButton: GuiButton?,
	tabs: Instance,
	grid: GuiObject,
	template: GuiObject,
	detail: GuiObject,
	connections: { RBXScriptConnection },
}

local IndexController = {
	Priority = 40,
}

local UI = IndexConfig.UI
local COPY = IndexConfig.COPY
local MODELS = IndexConfig.MODELS
local STAGES = IndexConfig.STAGES
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
-- The class menu and the party picker take the whole screen; the index steps aside.
local BLOCKING_ATTRIBUTES = {
	GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE,
	GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME,
}
local PRESS_SCALE_NAME = "IndexPressScale"
local OPEN_ATTRIBUTE = UI.HUD_BUTTON.OPEN_ATTRIBUTE
local Packets = Network.Packets
local IndexRequestAction = Network.IndexRequestAction

local localPlayer = Players.LocalPlayer
local states: { [string]: EntryState } = {}
local seenRequested: { [string]: boolean } = {}
local selectedTab: string = IndexConfig.TABS[1]
local binding: Binding? = nil
local isOpen = false
local detailId: string? = nil
local cards: { GuiObject } = {}
local spinConnection: RBXScriptConnection? = nil
local spinModel: PVInstance? = nil
local spinBase = CFrame.identity
local spinOffset = CFrame.identity
local spinAngle = 0
local mountedDetailId: string? = nil
local mountedDetailStage = 0
local closeToken = 0
local warnedIncomplete = false
local started = false

local function reducedMotion(): boolean
	return localPlayer:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
end

local function isBlocked(): boolean
	for _, attribute in BLOCKING_ATTRIBUTES do
		if localPlayer:GetAttribute(attribute) == true then
			return true
		end
	end
	return false
end

local function tween(instance: Instance, seconds: number, goal: { [string]: any })
	if reducedMotion() or seconds <= 0 then
		for property, value in goal do
			(instance :: any)[property] = value
		end
		return
	end
	TweenService:Create(instance, TweenInfo.new(seconds, UI.EASING_STYLE, UI.EASING_DIRECTION), goal):Play()
end

local function child(parent: Instance?, name: string): Instance?
	return if parent ~= nil then parent:FindFirstChild(name) else nil
end

local function setText(parent: Instance?, name: string, text: string)
	local label = child(parent, name)
	if label ~= nil and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function setVisible(parent: Instance?, name: string, visible: boolean)
	local object = child(parent, name)
	if object ~= nil and object:IsA("GuiObject") then
		object.Visible = visible
	end
end

local function getStage(entryId: string): number
	local state = states[entryId]
	return if state ~= nil then state.stage else 0
end

local function isNew(entryId: string): boolean
	local state = states[entryId]
	return state ~= nil and state.isNew
end

local function countNew(tabId: string?): number
	local count = 0
	for _, tab in IndexConfig.TABS do
		if tabId == nil or tab == tabId then
			for _, definition in IndexRules.GetTabEntries(tab) do
				if isNew(definition.id) then
					count += 1
				end
			end
		end
	end
	return count
end

-- The controller animates only a UIScale it created. An artist's UIScale sets
-- the layout's size, so a frame that has one gets no scale motion.
local function getScale(object: GuiObject, name: string): UIScale?
	local own = object:FindFirstChild(name)
	if own ~= nil and own:IsA("UIScale") then
		return own
	end
	if object:FindFirstChildOfClass("UIScale") ~= nil then
		return nil
	end
	local created = Instance.new("UIScale")
	created.Name = name
	created.Parent = object
	return created
end

local function popScale(object: GuiObject, name: string, from: number, seconds: number)
	local scale = getScale(object, name)
	if scale ~= nil then
		scale.Scale = from
		tween(scale, seconds, { Scale = 1 })
	end
end

-- Press feedback: a short scale dip that never blocks the button's Activated.
local function addPressFeedback(button: GuiButton, connections: { RBXScriptConnection })
	local scale = getScale(button, PRESS_SCALE_NAME)
	if scale == nil then
		return
	end
	table.insert(
		connections,
		button.MouseButton1Down:Connect(function()
			tween(scale, UI.PRESS_SECONDS, { Scale = UI.PRESS_SCALE })
		end)
	)
	local function release()
		tween(scale, UI.PRESS_SECONDS, { Scale = 1 })
	end
	table.insert(connections, button.MouseButton1Up:Connect(release))
	table.insert(connections, button.MouseLeave:Connect(release))
end

-- On a phone the detail panel can cover the grid; a tap on it must not open
-- the card underneath.
local function isOverDetail(position: Vector3): boolean
	local current = binding
	if current == nil or not current.detail.Visible then
		return false
	end
	local origin = current.detail.AbsolutePosition
	local size = current.detail.AbsoluteSize
	return position.X >= origin.X
		and position.X <= origin.X + size.X
		and position.Y >= origin.Y
		and position.Y <= origin.Y + size.Y
end

local function onTap(object: GuiObject, callback: () -> ()): { RBXScriptConnection }
	if object:IsA("GuiButton") then
		return { object.Activated:Connect(callback) }
	end
	-- A plain Frame card: a tap is a touch or click that ends near where it began,
	-- so a drag that scrolls the grid doesn't open an entry.
	local startedAt: { [InputObject]: Vector3 } = {}
	return {
		object.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				startedAt[input] = input.Position
			elseif input.KeyCode == Enum.KeyCode.ButtonA then
				callback()
			end
		end),
		object.InputEnded:Connect(function(input: InputObject)
			local origin: Vector3? = startedAt[input]
			startedAt[input] = nil
			if
				origin ~= nil
				and (input.Position - origin).Magnitude <= UI.TAP_SLOP_PIXELS
				and not isOverDetail(input.Position)
			then
				callback()
			end
		end),
	}
end

local function getBounds(model: PVInstance): (CFrame, Vector3)
	if model:IsA("Model") then
		return model:GetBoundingBox()
	elseif model:IsA("BasePart") then
		return model.CFrame, model.Size
	end
	return model:GetPivot(), Vector3.one
end

local ORE_VIEWPORT = MODELS.ORE_VIEWPORT

-- Shows a metal ore model's vein in the ore's colour: untextured and visible (the near-detail vein
-- is authored hidden for the world's level of detail). Crystal ores keep their textures.
local function paintOreVein(entryId: string, part: BasePart)
	local resources: { [string]: { uiColor: Color3, category: string } } = MiningConfig.RESOURCES :: any
	local resource = resources[entryId]
	if
		resource == nil
		or resource.category ~= "Metal"
		or string.sub(part.Name, 1, #ORE_VIEWPORT.MINERAL_PREFIX) ~= ORE_VIEWPORT.MINERAL_PREFIX
	then
		return
	end
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	part.Color = (ORE_VIEWPORT.VEIN_COLORS :: { [string]: Color3 })[entryId] or resource.uiColor
	part.Transparency = 0
end

local function prepareModel(model: Instance, entryId: string)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			if descendant.Name == MODELS.COLLIDER_PART_NAME then
				descendant.Transparency = 1
			end
			paintOreVein(entryId, descendant)
		end
	end
	if model:IsA("BasePart") then
		model.Anchored = true
		model.CanCollide = false
	end
end

local function clearViewport(viewport: ViewportFrame)
	for _, item in viewport:GetChildren() do
		if item:IsA("PVInstance") or item:IsA("Camera") then
			item:Destroy()
		end
	end
end

-- Clones the entry's model straight into the viewport: anchored models need no
-- WorldModel. A locked entry draws as a black silhouette.
local function mountModel(viewport: Instance?, entryId: string): PVInstance?
	if viewport == nil or not viewport:IsA("ViewportFrame") then
		return nil
	end
	clearViewport(viewport)
	local unlocked = getStage(entryId) >= STAGES.Discovered
	viewport.ImageColor3 = if unlocked then UI.UNLOCKED_IMAGE_COLOR else UI.LOCKED_IMAGE_COLOR
	local folder = ReplicatedStorage:FindFirstChild(MODELS.FOLDER_NAME)
	local modelName = (MODELS.MODEL_NAMES :: { [string]: string })[entryId] or entryId
	local source = if folder ~= nil then folder:FindFirstChild(modelName) else nil
	if source == nil or not source:IsA("PVInstance") then
		return nil
	end
	local model = source:Clone() :: PVInstance
	prepareModel(model, entryId)
	local center, size = getBounds(model)
	local yaws = MODELS.YAW_DEGREES :: { [string]: number }
	local pitches = MODELS.PITCH_DEGREES :: { [string]: number }
	local yawDegrees = yaws[entryId] or yaws[modelName] or 0
	local pitchDegrees = pitches[entryId] or pitches[modelName] or 0
	if yawDegrees ~= 0 or pitchDegrees ~= 0 then
		-- Turn the model about its centre rather than moving the camera: the
		-- viewport's light is fixed in world space, so a camera moved round to
		-- the far side would see the unlit face. The tilt comes after the turn.
		local turnCentre = CFrame.new(center.Position)
		model:PivotTo(
			turnCentre
				* CFrame.Angles(math.rad(pitchDegrees), 0, 0)
				* CFrame.Angles(0, math.rad(-yawDegrees), 0)
				* turnCentre:ToObjectSpace(model:GetPivot())
		)
	end
	local radius = math.max(size.Magnitude * 0.5, 0.1) * UI.CAMERA_PADDING
	local distance = radius / math.tan(math.rad(UI.CAMERA_FIELD_OF_VIEW) * 0.5)
	local direction = UI.CAMERA_DIRECTION.Unit
	local camera = Instance.new("Camera")
	camera.FieldOfView = UI.CAMERA_FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(center.Position + direction * distance, center.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	model.Parent = viewport
	return model
end

local function stopSpin()
	if spinConnection ~= nil then
		spinConnection:Disconnect()
		spinConnection = nil
	end
	spinModel = nil
end

local function startSpin(model: PVInstance?)
	stopSpin()
	if model == nil or reducedMotion() then
		return
	end
	spinModel = model
	local center = getBounds(model)
	spinBase = CFrame.new(center.Position)
	spinOffset = spinBase:ToObjectSpace(model:GetPivot())
	spinAngle = 0
	local speed = math.rad(UI.SPIN_DEGREES_PER_SECOND)
	-- Only while the detail panel is open: one CFrame and one PivotTo per frame,
	-- no tables, so the turning model costs no per-frame allocations.
	spinConnection = RunService.RenderStepped:Connect(function(deltaTime: number)
		local current = spinModel
		if current == nil or current.Parent == nil then
			stopSpin()
			return
		end
		spinAngle = (spinAngle + deltaTime * speed) % (math.pi * 2)
		current:PivotTo(spinBase * CFrame.Angles(0, spinAngle, 0) * spinOffset)
	end)
end

local function renderBadge()
	local current = binding
	if current == nil then
		return
	end
	local count = countNew(nil)
	if current.badge ~= nil then
		current.badge.Visible = count > 0
	end
	if current.badgeCount ~= nil then
		current.badgeCount.Text = tostring(count)
	end
end

local function renderTabs()
	local current = binding
	if current == nil then
		return
	end
	for _, tabId in IndexConfig.TABS do
		local button = child(current.tabs, tabId .. "B")
		if button ~= nil then
			local definitions = IndexRules.GetTabEntries(tabId)
			local found = 0
			for _, definition in definitions do
				if getStage(definition.id) >= STAGES.Discovered then
					found += 1
				end
			end
			setText(button, "LabelT", string.upper(tabId))
			setText(button, "ProgressT", string.format(COPY.PROGRESS, found, #definitions))
			setVisible(button, "NewBadgeF", countNew(tabId) > 0)
			button:SetAttribute("Selected", tabId == selectedTab)
		end
	end
end

local function renderDetail()
	local current = binding
	if current == nil then
		return
	end
	local detail = current.detail
	local entryId = detailId
	if entryId == nil then
		stopSpin()
		mountedDetailId = nil
		detail.Visible = false
		return
	end
	local view = IndexRules.Describe(entryId, getStage(entryId))
	if view == nil then
		return
	end
	detail.Visible = true
	setText(detail, "NameT", view.name)
	setText(detail, "TypeT", view.typeText)
	setText(detail, "RangeT", view.rangeText)
	setText(detail, "SourceT", view.sourceText)
	setText(detail, "BodyT", view.bodyText)
	setText(detail, "CounterT", view.counterText)
	setVisible(detail, "CounterT", view.kind == "Alien" and view.stage >= STAGES.Discovered)
	-- A snapshot that changes nothing for this entry keeps the turning model as it is.
	if mountedDetailId ~= entryId or mountedDetailStage ~= view.stage then
		mountedDetailId = entryId
		mountedDetailStage = view.stage
		startSpin(mountModel(child(detail, "ModelM"), entryId))
	end
end

local openDetail: (entryId: string) -> ()

local function clearCards()
	for _, card in cards do
		card:Destroy()
	end
	table.clear(cards)
end

local function renderCard(card: GuiObject, entryId: string)
	local unlocked = getStage(entryId) >= STAGES.Discovered
	setText(card, "NameT", if unlocked then IndexRules.GetNoticeName(entryId) else COPY.LOCKED_NAME)
	setVisible(card, "NewBadgeF", isNew(entryId))
	setVisible(card, "DefeatedF", getStage(entryId) >= STAGES.Defeated)
	-- The screen styles the card whose entry is showing.
	card:SetAttribute("Open", detailId == entryId)
	local viewport = child(card, "ModelM")
	if viewport ~= nil and viewport:IsA("ViewportFrame") then
		viewport.ImageColor3 = if unlocked then UI.UNLOCKED_IMAGE_COLOR else UI.LOCKED_IMAGE_COLOR
	end
end

-- Only the open tab holds cards and models; switching tabs destroys the rest.
local function renderGrid()
	local current = binding
	if current == nil then
		return
	end
	clearCards()
	for order, definition in IndexRules.GetTabEntries(selectedTab) do
		local entryId = definition.id
		local card = current.template:Clone()
		card.Name = entryId
		card.LayoutOrder = order
		card.Visible = true
		renderCard(card, entryId)
		mountModel(child(card, "ModelM"), entryId)
		onTap(card, function()
			if entryId ~= detailId then
				SoundCues.play("ui_click")
			end
			openDetail(entryId)
		end)
		card.Parent = current.grid
		table.insert(cards, card)
	end
end

local function refreshCards()
	for _, card in cards do
		renderCard(card, card.Name)
	end
end

-- The coin and "+5" over the entry panel once the server has paid for a NEW card
-- (docs/specs/economy-rebalance.md). Never predicted: only IndexReward shows it, and only over
-- the entry it paid for; a late reward for a card the player has moved past shows nothing (the
-- coin count still rises). A newer pop replaces an older one.
local function showRewardPop(entryId: string, coins: number)
	local current = binding
	if current == nil or not isOpen or coins <= 0 or detailId ~= entryId then
		return
	end
	local pop = UI.REWARD_POP
	local layout = UI.LAYOUT
	local previous = current.detail:FindFirstChild("RewardPopF")
	if previous ~= nil then
		previous:Destroy()
	end
	local holder = Instance.new("Frame")
	holder.Name = "RewardPopF"
	holder.Active = false
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 0)
	holder.Size = UDim2.fromScale(1, pop.H)
	holder.Position = UDim2.fromScale(pop.X, pop.Y + pop.RISE)
	holder.ZIndex = pop.Z_INDEX
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = pop.ASPECT
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = holder
	local coin = Instance.new("ImageLabel")
	coin.Name = "CoinI"
	coin.BackgroundTransparency = 1
	coin.Image = layout.ASSETS.COIN
	coin.ImageTransparency = 1
	coin.SizeConstraint = Enum.SizeConstraint.RelativeYY
	coin.Size = UDim2.fromScale(1, 1)
	coin.ZIndex = pop.Z_INDEX
	coin.Parent = holder
	local amount = Instance.new("TextLabel")
	amount.Name = "AmountT"
	amount.BackgroundTransparency = 1
	amount.Text = string.format(COPY.REWARD_POP, coins)
	amount.FontFace = Font.new(layout.FONT_ASSET, Enum.FontWeight.Heavy)
	amount.TextColor3 = layout.COLORS.COIN
	amount.TextStrokeColor3 = layout.COLORS.DARK
	amount.TextScaled = true
	amount.TextXAlignment = Enum.TextXAlignment.Left
	amount.TextTransparency, amount.TextStrokeTransparency = 1, 1
	amount.Position = UDim2.fromScale(pop.TEXT_X, 0)
	amount.Size = UDim2.fromScale(1 - pop.TEXT_X, 1)
	amount.ZIndex = pop.Z_INDEX
	amount.Parent = holder
	holder.Parent = current.detail
	SoundCues.play(pop.SOUND)
	tween(holder, pop.IN_SECONDS, { Position = UDim2.fromScale(pop.X, pop.Y) })
	tween(coin, pop.IN_SECONDS, { ImageTransparency = 0 })
	tween(amount, pop.IN_SECONDS, { TextTransparency = 0, TextStrokeTransparency = 0 })
	task.delay(pop.IN_SECONDS + pop.HOLD_SECONDS, function()
		if holder.Parent == nil then
			return
		end
		tween(holder, pop.OUT_SECONDS, { Position = UDim2.fromScale(pop.X, pop.Y - pop.RISE) })
		tween(coin, pop.OUT_SECONDS, { ImageTransparency = 1 })
		tween(amount, pop.OUT_SECONDS, { TextTransparency = 1, TextStrokeTransparency = 1 })
		task.delay(pop.OUT_SECONDS, function()
			holder:Destroy()
		end)
	end)
end

local function onReward(data: { entryId: string, coins: number })
	if type(data) == "table" and type(data.entryId) == "string" and type(data.coins) == "number" then
		showRewardPop(data.entryId, data.coins)
	end
end

openDetail = function(entryId: string)
	detailId = entryId
	if isNew(entryId) and not seenRequested[entryId] then
		seenRequested[entryId] = true
		-- Clear the tag at once; the server's next snapshot confirms it.
		local state = states[entryId]
		if state ~= nil then
			state.isNew = false
		end
		Packets.IndexRequest.send({ action = IndexRequestAction.MarkSeen, entryId = entryId })
		renderTabs()
		renderBadge()
	end
	refreshCards()
	renderDetail()
end

local function selectTab(tabId: string)
	if tabId == selectedTab and #cards > 0 then
		return
	end
	selectedTab = tabId
	detailId = nil
	renderTabs()
	renderGrid()
	renderDetail()
	local current = binding
	if current ~= nil then
		popScale(current.grid, "IndexTabScale", UI.TAB_SWITCH_SCALE, UI.TAB_FADE_SECONDS)
	end
end

local function open()
	local current = binding
	if current == nil or isOpen or isBlocked() then
		return
	end
	-- Before it counts as open, so its own close isn't among the others.
	LobbyPanels.Opening("Index")
	isOpen = true
	localPlayer:SetAttribute(OPEN_ATTRIBUTE, true)
	closeToken += 1
	SoundCues.play("ui_open")
	current.screen.Enabled = true
	popScale(current.root, "IndexOpenScale", UI.OPEN_SCALE, UI.OPEN_SECONDS)
	renderTabs()
	renderGrid()
	renderDetail()
	Packets.IndexRequest.send({ action = IndexRequestAction.Sync, entryId = "" })
end

-- Only the player's own close is heard; a lobby menu taking the screen closes it quietly.
local close: (announce: boolean?) -> ()
local function closeIndex(announce: boolean?)
	local current = binding
	if current == nil or not isOpen then
		return
	end
	if announce then
		SoundCues.play("ui_close")
	end
	isOpen = false
	localPlayer:SetAttribute(OPEN_ATTRIBUTE, false)
	detailId = nil
	mountedDetailId = nil
	stopSpin()
	clearCards()
	local scale = getScale(current.root, "IndexOpenScale")
	if scale ~= nil then
		tween(scale, UI.CLOSE_SECONDS, { Scale = UI.OPEN_SCALE })
	end
	local screen = current.screen
	closeToken += 1
	local token = closeToken
	task.delay(if reducedMotion() then 0 else UI.CLOSE_SECONDS, function()
		if token == closeToken then
			screen.Enabled = false
		end
	end)
end
close = closeIndex
LobbyPanels.Register("Index", function(): ()
	close(false)
end)

-- Hides the Index button, and closes an open index, while a lobby menu is up.
local function syncBlocking()
	local current = binding
	if current == nil then
		return
	end
	local blocked = isBlocked()
	if current.ownsHud then
		current.hud.Enabled = not blocked
	end
	if blocked then
		-- A press cut off by the hide never gets its release.
		local pressScale = current.indexButton:FindFirstChild(PRESS_SCALE_NAME)
		if pressScale ~= nil and pressScale:IsA("UIScale") then
			pressScale.Scale = 1
		end
		close()
	end
end

local tryBind: () -> ()

local function unbind()
	local current = binding
	if current == nil then
		return
	end
	binding = nil
	isOpen = false
	localPlayer:SetAttribute(OPEN_ATTRIBUTE, false)
	detailId = nil
	mountedDetailId = nil
	stopSpin()
	clearCards()
	for _, connection in current.connections do
		connection:Disconnect()
	end
	current.screen.Enabled = false
	-- A replacement may already be in PlayerGui before the old one is destroyed.
	task.defer(tryBind)
end

function tryBind()
	if binding ~= nil then
		return
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local hud = child(playerGui, UI.HUD_GUI_NAME)
	local screen = child(playerGui, UI.SCREEN_GUI_NAME)
	if hud == nil or screen == nil or not hud:IsA("ScreenGui") or not screen:IsA("ScreenGui") then
		return
	end
	local ownButton = child(hud, "IndexB")
	local indexButton: Instance? = ownButton or LobbyIndexButton.Ensure(hud)
	local root = child(screen, "RootF")
	local tabs = child(root, "TabsF")
	local grid = child(root, "GridF")
	local template = child(grid, "CardTemplateF")
	local detail = child(root, "DetailF")
	if
		indexButton == nil
		or not indexButton:IsA("GuiButton")
		or root == nil
		or not root:IsA("GuiObject")
		or tabs == nil
		or grid == nil
		or not grid:IsA("GuiObject")
		or template == nil
		or not template:IsA("GuiObject")
		or detail == nil
		or not detail:IsA("GuiObject")
	then
		if not warnedIncomplete then
			warnedIncomplete = true
			warn("[IndexController] LobbyHUD or IndexUI is missing a required child; see the spec's UI handoff")
		end
		return
	end
	local badge = child(indexButton, "NewBadgeF")
	local badgeCount = child(badge, "CountT")
	local closeButton = child(root, "CloseB")
	local current: Binding = {
		hud = hud,
		ownsHud = ownButton ~= nil,
		screen = screen,
		indexButton = indexButton,
		badge = if badge ~= nil and badge:IsA("GuiObject") then badge else nil,
		badgeCount = if badgeCount ~= nil and badgeCount:IsA("TextLabel") then badgeCount else nil,
		root = root,
		closeButton = if closeButton ~= nil and closeButton:IsA("GuiButton") then closeButton else nil,
		tabs = tabs,
		grid = grid,
		template = template,
		detail = detail,
		connections = {},
	}
	template.Visible = false
	screen.Enabled = false
	binding = current
	local connections = current.connections
	table.insert(connections, indexButton.Activated:Connect(open))
	-- On the artist's HUD, LobbyHUDController already scales the button (one UIScale per button).
	if current.ownsHud then
		addPressFeedback(indexButton, connections)
	end
	if current.closeButton ~= nil then
		table.insert(
			connections,
			current.closeButton.Activated:Connect(function()
				close(true)
			end)
		)
		addPressFeedback(current.closeButton, connections)
	end
	local backButton = child(detail, "BackB")
	if backButton ~= nil and backButton:IsA("GuiButton") then
		table.insert(
			connections,
			backButton.Activated:Connect(function()
				if detailId ~= nil then
					SoundCues.play("ui_click")
				end
				detailId = nil
				refreshCards()
				renderDetail()
			end)
		)
		addPressFeedback(backButton, connections)
	end
	for _, tabId in IndexConfig.TABS do
		local tabButton = child(tabs, tabId .. "B")
		if tabButton ~= nil and tabButton:IsA("GuiButton") then
			table.insert(
				connections,
				tabButton.Activated:Connect(function()
					if tabId ~= selectedTab then
						SoundCues.play("ui_click")
					end
					selectTab(tabId)
				end)
			)
			addPressFeedback(tabButton, connections)
		end
	end
	-- ResetOnSpawn or an artist rebuild replaces the ScreenGuis; rebind to the new ones.
	table.insert(connections, hud.Destroying:Connect(unbind))
	table.insert(connections, screen.Destroying:Connect(unbind))
	table.insert(
		connections,
		hud.AncestryChanged:Connect(function()
			if hud.Parent == nil then
				unbind()
			end
		end)
	)
	table.insert(
		connections,
		screen.AncestryChanged:Connect(function()
			if screen.Parent == nil then
				unbind()
			end
		end)
	)
	renderBadge()
	renderTabs()
	syncBlocking()
end

local function onSnapshot(data: { entries: { SnapshotEntry } })
	table.clear(states)
	-- The snapshot is the truth: an entry still NEW here (say, a dropped request)
	-- may be sent again when it's opened.
	table.clear(seenRequested)
	for _, entry in data.entries do
		if IndexRules.IsEntry(entry.id) and IndexRules.IsValidStage(entry.id, entry.stage) then
			states[entry.id] = { stage = entry.stage, isNew = entry.isNew == true }
		end
	end
	renderBadge()
	if isOpen then
		renderTabs()
		refreshCards()
		if detailId ~= nil then
			renderDetail()
		end
	end
end

function IndexController.Start()
	if started or not IndexConfig.ENABLED then
		return
	end
	started = true
	Packets.IndexSnapshot.listen(onSnapshot)
	Packets.IndexReward.listen(onReward)
	Packets.IndexRequest.send({ action = IndexRequestAction.Sync, entryId = "" })
	for _, attribute in BLOCKING_ATTRIBUTES do
		localPlayer:GetAttributeChangedSignal(attribute):Connect(syncBlocking)
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(added: Instance)
		if added.Name == UI.HUD_GUI_NAME or added.Name == UI.SCREEN_GUI_NAME then
			-- The artist's trees arrive whole from StarterGui; children may lag a frame.
			task.defer(tryBind)
		end
	end)
	-- The screens are built in code unless the place ships ScreenGuis with these
	-- names. Wait for the place to load so a StarterGui copy is seen, on a thread
	-- so later controllers don't wait too.
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		local function shipped(name: string): boolean
			return StarterGui:FindFirstChild(name) ~= nil or playerGui:FindFirstChild(name) ~= nil
		end
		local hudShipped, screenShipped = shipped(UI.HUD_GUI_NAME), shipped(UI.SCREEN_GUI_NAME)
		if not hudShipped and not screenShipped then
			IndexLayout.new(playerGui)
		elseif hudShipped and not screenShipped then
			-- The artist's HUD (with LobbyIndexButton's button) and the code-built index screen.
			IndexLayout.newScreen(playerGui)
		elseif not hudShipped then
			warn("[IndexController] The place ships IndexUI without LobbyHUD; the index needs both")
		end
		tryBind()
	end)
end

return IndexController
