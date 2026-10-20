--!strict

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local BraceletOnboardingRules = require(ReplicatedStorage.Shared.Modules.BraceletOnboardingRules)
local OpeningLessonRules = require(ReplicatedStorage.Shared.Modules.OpeningLessonRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local CraftingFlowController = require(script.Parent.CraftingFlowController)
local FabricatorMenuRules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
local FabricatorMenuLayout = require(script.Parent.Parent.UI.FabricatorMenuLayout)
local FabricatorMenuView = require(script.Parent.Parent.UI.FabricatorMenuView)

type RecipeDefinition = CraftingCatalog.RecipeDefinition
type MaterialDefinition = CraftingCatalog.MaterialDefinition

type CraftingResultData = {
	outputId: string,
	accepted: boolean,
	reason: number,
	recipeId: string,
	message: string,
}

type CategoryState = {
	level: number,
	button: TextButton,
	label: TextLabel,
	count: TextLabel,
	accentRail: Frame,
	outerStroke: UIStroke,
	indexStroke: UIStroke,
	hovered: boolean,
}

type CardView = {
	button: TextButton,
	nameLabel: TextLabel,
	codeLabel: TextLabel,
	quantityLabel: TextLabel,
	unitLabel: TextLabel,
	typeLabel: TextLabel,
	statusLabel: TextLabel,
	serialLabel: TextLabel,
	statusPip: Frame,
	statusPipGlow: UIStroke,
	statusDot: Frame,
	accentRail: Frame,
	outerStroke: UIStroke,
	iconStroke: UIStroke,
	glyph: TextLabel,
	viewport: ViewportFrame,
	hasPreview: boolean,
	selectionGlow: UIStroke?,
	baseBackgroundTransparency: number,
	baseOuterColor: Color3,
	baseOuterThickness: number,
	baseOuterTransparency: number,
	baseSelectionGlowTransparency: number,
}

type CardPalette = {
	codeColor: Color3,
	quantityColor: Color3,
	unitColor: Color3,
	statusColor: Color3,
	pipColor: Color3,
	pipGlowColor: Color3,
	dotColor: Color3,
	iconStrokeColor: Color3,
}

type CardState = {
	recipe: RecipeDefinition,
	view: CardView,
	templateName: string,
	hovered: boolean,
}

type OpeningPanelState = {
	gui: GuiObject,
	position: UDim2,
	offset: Vector2,
}

type OpeningGlitchKeyframe = {
	durationSeconds: number,
	scale: number,
	positionOffset: Vector2,
	rotationOffsetDegrees: number,
	brightnessMultiplier: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
}

type MaterialSlotView = {
	material: MaterialDefinition,
	amountLabel: TextLabel,
	nameLabel: TextLabel?,
}

type RecipeCostEntry = {
	material: MaterialDefinition,
	ownedCount: number,
	requiredCount: number,
	canAfford: boolean,
}

type RecipeCostSlotView = {
	root: Frame,
	nameLabel: TextLabel,
	amountLabel: TextLabel,
	accent: Frame,
	stroke: UIStroke,
}

local CONFIG = GameConfig.CRAFTING
local UI_CONFIG = CONFIG.UI
local PREVIEW_CONFIG = CONFIG.PREVIEW
local LOCAL_PLAYER = Players.LocalPlayer
local Packets = Network.Packets
local CraftingResultReason = Network.CraftingResultReason

local CraftingUIController = {
	Priority = 91,
}

function CraftingUIController._isUpgradePrerequisiteMet(recipe: RecipeDefinition): boolean
	if recipe.id == GameConfig.BRACELET_ONBOARDING.RECIPE_ID then
		local unfunded = Workspace:GetAttribute(GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME)
		if type(unfunded) == "number" and unfunded > 0 then
			return true
		end
	end
	if not UpgradeCatalog.IsUpgradeOutput(recipe.outputItemType) then
		return true
	end
	local definition = UpgradeCatalog.Get(recipe.outputItemType)
	if definition == nil then
		return false
	elseif definition.family == "Oxygen" then
		local currentTier = LOCAL_PLAYER:GetAttribute(UpgradeCatalog.GetOxygenTierAttributeName())
		return type(currentTier) == "number"
			and UpgradeCatalog.CanApplyOxygenUpgrade(currentTier, recipe.outputItemType)
	end

	local slot = definition.hotbarSlot
	if type(slot) ~= "number" then
		return false
	end
	local currentItemType = LOCAL_PLAYER:GetAttribute(`HotbarSlot{slot}ItemType`)
	return type(currentItemType) == "string"
		and UpgradeCatalog.CanApplyLoadoutUpgrade(currentItemType, recipe.outputItemType)
end

local OPENING_SCALE_NAME = "CraftingOpeningScale"
local RUNTIME_MATERIAL_SCROLLER_NAME = "RuntimeMaterialScroller"
local RUNTIME_MATERIAL_TEXT_CONSTRAINT_NAME = "RuntimeMaterialTextSizeConstraint"
local RUNTIME_MATERIAL_HOST_EXPANDED_ATTRIBUTE = "RuntimeMaterialHostExpanded"
local RUNTIME_RECIPE_COST_LIST_NAME = "RuntimeRecipeCostList"
local RUNTIME_RECIPE_COST_TEXT_CONSTRAINT_NAME = "RuntimeRecipeCostTextSizeConstraint"
local CENTER_ANCHOR_POINT = Vector2.new(0.5, 0.5)

local resourceGui: SurfaceGui
local root: Frame
local openingScale: UIScale
local materialGrid: ScrollingFrame
local templates: Folder
local materialCountLabel: TextLabel
local generatorMarker: BasePart
local previewFolder: Folder
local materialInventoryScroller: ScrollingFrame
local materialSlotViews: { [string]: MaterialSlotView } = {}
local recipeCostSlotViews: { RecipeCostSlotView } = {}

local detailName: TextLabel
local detailCode: TextLabel
local detailQuantity: TextLabel
local detailStatus: TextLabel
local detailDescription: TextLabel
local detailGlyph: TextLabel
local detailViewport: ViewportFrame
local recipeCost: Frame
local costStroke: UIStroke
local craftButton: TextButton
local craftTitle: TextLabel
local craftStroke: UIStroke

local capacitySegments: { Frame } = {}
local categories: { CategoryState } = {}
local cardsByRecipeId: { [string]: CardState } = {}
local cardPalettes: { [string]: CardPalette } = {}
local selectedCategoryLevel = 0
local selectedRecipeId: string? = nil
local selectedRecipeCraftable = false
local craftRequestPending = false
local nextCraftRequestAt = -math.huge
local menuView: FabricatorMenuView.View? = nil
local menuFilter = "ALL"
local menuCleanup: (() -> ())? = nil
local legacyReady = false
local renderMenu: () -> ()
local detailPreviewAssetName: string? = nil
local detailHasPreview = false
local craftButtonHovered = false
local lastFilledSegmentCount = -1
local pressRevisions: { [UIScale]: number } = {}
local openingPanels: { OpeningPanelState } = {}
local openingTweens: { Tween } = {}
local openingRevision = 0
local openingInProgress = false
local recipeCardsPopulated = false
local recipeCardPopulationRevision: number? = nil
local authoredBrightness = 1
local authoredRootPosition = UDim2.fromScale(0, 0)
local authoredRootAnchorPoint = Vector2.zero
local authoredRootRotation = 0
local hologramSound: Sound? = nil
local renderCard: (CardState) -> ()
local renderAll: () -> ()
local depopulateRecipeCards: () -> ()
local populateRecipeCards: (number, boolean) -> ()

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isOpeningCurrent(revision: number): boolean
	return openingRevision == revision
		and resourceGui.Enabled
		and LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true
end

local function isRecipeCardPopulationCurrent(revision: number): boolean
	return recipeCardPopulationRevision == revision and isOpeningCurrent(revision)
end

local function expectFrame(parent: Instance, name: string): Frame
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Frame") then
		error(`[CraftingUIController] {parent:GetFullName()}.{name} must be a Frame`, 2)
	end
	return child
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[CraftingUIController] {parent:GetFullName()}.{name} must be a Folder`, 2)
	end
	return child
end

local function expectTextLabel(parent: Instance, name: string): TextLabel
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextLabel") then
		error(`[CraftingUIController] {parent:GetFullName()}.{name} must be a TextLabel`, 2)
	end
	return child
end

local function expectTextButton(parent: Instance, name: string): TextButton
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextButton") then
		error(`[CraftingUIController] {parent:GetFullName()}.{name} must be a TextButton`, 2)
	end
	return child
end

local function expectUIStroke(parent: Instance, name: string): UIStroke
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("UIStroke") then
		error(`[CraftingUIController] {parent:GetFullName()}.{name} must be a UIStroke`, 2)
	end
	return child
end

local function expectViewport(parent: Instance, name: string): ViewportFrame
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("ViewportFrame") then
		error(`[CraftingUIController] {parent:GetFullName()}.{name} must be a ViewportFrame`, 2)
	end
	return child
end

local function playTween(instance: Instance, goals: { [string]: any })
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(UI_CONFIG.TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goals
	)
	tween:Play()
end

local function visibleStrokeThickness(thickness: number): number
	return math.max(UI_CONFIG.MIN_STROKE_THICKNESS_PIXELS, thickness)
end

local function strengthenFabricatorStrokes(container: GuiObject)
	for _, descendant in container:GetDescendants() do
		if descendant:IsA("UIStroke") then
			descendant.Thickness = visibleStrokeThickness(descendant.Thickness)
		end
	end
end

local function getRootCenterPosition(): UDim2
	local size = root.Size
	local horizontalFactor = 0.5 - authoredRootAnchorPoint.X
	local verticalFactor = 0.5 - authoredRootAnchorPoint.Y
	return UDim2.new(
		authoredRootPosition.X.Scale + size.X.Scale * horizontalFactor,
		authoredRootPosition.X.Offset + size.X.Offset * horizontalFactor,
		authoredRootPosition.Y.Scale + size.Y.Scale * verticalFactor,
		authoredRootPosition.Y.Offset + size.Y.Offset * verticalFactor
	)
end

local function offsetPosition(position: UDim2, offset: Vector2): UDim2
	return UDim2.new(position.X.Scale + offset.X, position.X.Offset, position.Y.Scale + offset.Y, position.Y.Offset)
end

local function restoreOpeningPresentation()
	if root and root.Parent ~= nil then
		openingScale.Scale = 1
		root.AnchorPoint = authoredRootAnchorPoint
		root.Position = authoredRootPosition
		root.Rotation = authoredRootRotation
	end
	for _, panel in openingPanels do
		if panel.gui.Parent ~= nil then
			panel.gui.Position = panel.position
		end
	end
	if resourceGui and resourceGui.Parent ~= nil then
		resourceGui.Brightness = authoredBrightness
	end
end

local function playOpeningGlitchSequence(revision: number)
	local centeredPosition = getRootCenterPosition()
	local keyframes = UI_CONFIG.OPEN_GLITCH_KEYFRAMES
	local keyframeIndex = 0
	local playNextKeyframe: () -> ()

	playNextKeyframe = function()
		if not isOpeningCurrent(revision) then
			return
		end
		keyframeIndex += 1
		local keyframe = keyframes[keyframeIndex] :: OpeningGlitchKeyframe?
		if keyframe == nil then
			return
		end

		local tweenInfo = TweenInfo.new(keyframe.durationSeconds, keyframe.easingStyle, keyframe.easingDirection)
		local rootTween = TweenService:Create(root, tweenInfo, {
			Position = offsetPosition(centeredPosition, keyframe.positionOffset),
			Rotation = authoredRootRotation + keyframe.rotationOffsetDegrees,
		})
		local scaleTween = TweenService:Create(openingScale, tweenInfo, { Scale = keyframe.scale })
		local brightnessTween = TweenService:Create(resourceGui, tweenInfo, {
			Brightness = authoredBrightness * keyframe.brightnessMultiplier,
		})
		table.insert(openingTweens, rootTween)
		table.insert(openingTweens, scaleTween)
		table.insert(openingTweens, brightnessTween)
		rootTween.Completed:Once(function(playbackState)
			if playbackState == Enum.PlaybackState.Completed then
				playNextKeyframe()
			end
		end)
		rootTween:Play()
		scaleTween:Play()
		brightnessTween:Play()
	end

	playNextKeyframe()
end

local function cancelOpeningAnimation(stopSound: boolean)
	openingRevision += 1
	openingInProgress = false
	local tweens = openingTweens
	openingTweens = {}
	for _, tween in tweens do
		tween:Cancel()
	end
	restoreOpeningPresentation()
	if stopSound and hologramSound then
		hologramSound:Stop()
	end
end

local function finishOpeningAnimation(revision: number)
	if not isOpeningCurrent(revision) then
		return
	end
	openingTweens = {}
	openingInProgress = false
	restoreOpeningPresentation()
	populateRecipeCards(revision, LOCAL_PLAYER:GetAttribute("ReducedHudMotion") ~= true)
end

local function playOpeningSound()
	local sound = hologramSound
	if sound then
		sound:Stop()
		sound.TimePosition = 0
		sound:Play()
	end
end

local function beginOpeningAnimation(revision: number)
	if not isOpeningCurrent(revision) then
		return
	end
	resourceGui.Brightness = UI_CONFIG.OPEN_START_BRIGHTNESS
	root.AnchorPoint = CENTER_ANCHOR_POINT
	root.Position = getRootCenterPosition()
	root.Rotation = authoredRootRotation
	openingScale.Scale = UI_CONFIG.OPEN_START_SCALE

	for _, panel in openingPanels do
		local position = panel.position
		panel.gui.Position = UDim2.new(
			position.X.Scale + panel.offset.X,
			position.X.Offset,
			position.Y.Scale + panel.offset.Y,
			position.Y.Offset
		)
	end

	playOpeningSound()
	playOpeningGlitchSequence(revision)

	for index, panel in openingPanels do
		local tween = TweenService:Create(
			panel.gui,
			TweenInfo.new(
				UI_CONFIG.OPEN_TWEEN_SECONDS,
				Enum.EasingStyle.Quint,
				Enum.EasingDirection.Out,
				0,
				false,
				(index - 1) * UI_CONFIG.OPEN_STAGGER_SECONDS
			),
			{ Position = panel.position }
		)
		table.insert(openingTweens, tween)
		if index == #openingPanels then
			tween.Completed:Once(function(playbackState)
				if playbackState == Enum.PlaybackState.Completed then
					finishOpeningAnimation(revision)
				end
			end)
		end
		tween:Play()
	end
end

local function playOpeningAnimation()
	cancelOpeningAnimation(true)
	depopulateRecipeCards()
	if LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) ~= true then
		return
	end
	if LOCAL_PLAYER:GetAttribute("ReducedHudMotion") == true then
		playOpeningSound()
		finishOpeningAnimation(openingRevision)
		return
	end
	openingRevision += 1
	local revision = openingRevision
	openingInProgress = true
	openingScale.Scale = 0
	task.delay(UI_CONFIG.OPEN_DELAY_SECONDS, function()
		beginOpeningAnimation(revision)
	end)
end

local function getPressScale(button: GuiButton): UIScale
	local existing = button:FindFirstChild("CraftingPressScale")
	if existing and existing:IsA("UIScale") then
		return existing
	end

	local scale = Instance.new("UIScale")
	scale.Name = "CraftingPressScale"
	scale.Scale = 1
	scale.Parent = button
	scale.Destroying:Connect(function()
		pressRevisions[scale] = nil
	end)
	return scale
end

local function pulseButton(button: GuiButton)
	local scale = getPressScale(button)
	local revision = (pressRevisions[scale] or 0) + 1
	pressRevisions[scale] = revision

	local downTween = TweenService:Create(
		scale,
		TweenInfo.new(UI_CONFIG.PRESS_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = UI_CONFIG.PRESS_SCALE }
	)
	downTween:Play()
	downTween.Completed:Once(function()
		if pressRevisions[scale] ~= revision or scale.Parent == nil then
			return
		end
		local upTween = TweenService:Create(
			scale,
			TweenInfo.new(UI_CONFIG.PRESS_TWEEN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		upTween:Play()
	end)
end

local function getGeneratorLevel(): number
	local value = generatorMarker:GetAttribute("Level")
	if type(value) ~= "number" or value ~= value then
		return GameConfig.GENERATOR.STARTING_LEVEL
	end
	return math.max(GameConfig.GENERATOR.STARTING_LEVEL, math.floor(value))
end

local function isRecipeUnlocked(recipe: RecipeDefinition): boolean
	return getGeneratorLevel() >= recipe.requiredShieldLevel
end

local function isRecipeVisible(recipe: RecipeDefinition): boolean
	local config = GameConfig.BRACELET_ONBOARDING
	return BraceletOnboardingRules.IsRecipeAllowed(
		LOCAL_PLAYER:GetAttribute(config.ACQUIRED_ATTRIBUTE_NAME) == true,
		recipe.id,
		config.RECIPE_ID
	)
end

local function isRecipeSelectable(recipe: RecipeDefinition): boolean
	return isRecipeVisible(recipe) and isRecipeUnlocked(recipe)
end

local function openingCount(attribute: string): number
	local value = Workspace:GetAttribute(attribute)
	return if type(value) == "number"
			and value == value
			and value < math.huge
		then math.max(0, math.floor(value))
		else 0
end

local function getMaterialCount(materialId: string): number
	local attributeName = CraftingCatalog.GetMaterialAttributeName(materialId)
	if attributeName == nil then
		return 0
	end
	local value = LOCAL_PLAYER:GetAttribute(attributeName)
	if type(value) ~= "number" or value ~= value or value < 0 then
		return 0
	end
	return math.min(math.floor(value), CONFIG.MAX_MATERIAL_COUNT)
end

local function getCraftableCount(recipe: RecipeDefinition): number
	if not isRecipeVisible(recipe) then
		return 0
	end
	local opening = GameConfig.BRACELET_ONBOARDING
	local craftableCount = math.huge
	for materialId, requiredCount in recipe.costs do
		craftableCount = math.min(
			craftableCount,
			OpeningLessonRules.GetCraftableCount(
				getMaterialCount(materialId),
				requiredCount,
				openingCount(opening.RESERVED_COAL_ATTRIBUTE_NAME),
				materialId == "Coal",
				recipe.id == opening.RECIPE_ID,
				openingCount(opening.UNFUNDED_COUNT_ATTRIBUTE_NAME)
			)
		)
	end
	local attributeName = CraftingCatalog.GetStockRemainingAttributeName(recipe.id)
	local remaining = if attributeName then LOCAL_PLAYER:GetAttribute(attributeName) else nil
	return if type(remaining) == "number" and craftableCount ~= math.huge
		then math.min(craftableCount, remaining)
		else 0
end

local function isCoalReserved(recipe: RecipeDefinition): boolean
	local cost = recipe.costs.Coal
	return recipe.id ~= GameConfig.BRACELET_ONBOARDING.RECIPE_ID
		and cost ~= nil
		and getMaterialCount("Coal") >= cost
		and not BraceletOnboardingRules.CanSpendCoal(
			getMaterialCount("Coal"),
			cost,
			openingCount(GameConfig.BRACELET_ONBOARDING.RESERVED_COAL_ATTRIBUTE_NAME)
		)
end

local function getStockRemaining(recipe: RecipeDefinition): number
	local attributeName = CraftingCatalog.GetStockRemainingAttributeName(recipe.id)
	local remaining = if attributeName then LOCAL_PLAYER:GetAttribute(attributeName) else nil
	return if type(remaining) == "number" then remaining else 0
end

local function getMaterialDisplayName(material: MaterialDefinition): string
	return if LOCAL_PLAYER:GetAttribute(CONFIG.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. material.id) == true
		then material.displayName
		else CONFIG.UNDISCOVERED_MATERIAL_NAME
end

local function getAvailability(quantity: number): (string, Color3, Color3)
	if quantity <= 0 then
		return "EMPTY / UNAVAILABLE", UI_CONFIG.UNAVAILABLE_COLOR, UI_CONFIG.UNAVAILABLE_COLOR
	elseif quantity <= CONFIG.LOW_RESERVE_MAX_UNITS then
		return "LOW RESERVE", UI_CONFIG.LOW_RESERVE_COLOR, UI_CONFIG.LOW_RESERVE_COLOR
	end
	return "STORAGE STABLE", UI_CONFIG.SELECTED_COLOR, UI_CONFIG.STABLE_COLOR
end

local function formatQuantity(quantity: number): string
	if quantity < 1000 then
		return string.format("%03d", quantity)
	end
	return tostring(quantity)
end

local function matchesSelectedCategory(recipe: RecipeDefinition): boolean
	return isRecipeVisible(recipe)
		and (selectedCategoryLevel == 0 or recipe.requiredShieldLevel == selectedCategoryLevel)
end

local function clearViewportPreview(viewport: ViewportFrame)
	viewport.CurrentCamera = nil
	for _, name in { "CraftingPreviewWorld", "CraftingPreviewCamera" } do
		local child = viewport:FindFirstChild(name)
		if child ~= nil then
			child:Destroy()
		end
	end
end

local function setViewportPreview(viewport: ViewportFrame, assetName: string): boolean
	clearViewportPreview(viewport)
	local template = previewFolder:FindFirstChild(assetName)
	if template == nil or not template:IsA("Model") or template:FindFirstChildWhichIsA("BasePart", true) == nil then
		return false
	end

	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "CraftingPreviewWorld"
	worldModel.Parent = viewport

	local previewModel = template:Clone()
	previewModel.Name = "Item"
	previewModel.Parent = worldModel
	local boxCFrame = previewModel:GetBoundingBox()
	local sourcePivot = previewModel:GetPivot()
	previewModel:PivotTo(CFrame.new(-boxCFrame.Position) * sourcePivot)

	local centeredCFrame, centeredSize = previewModel:GetBoundingBox()
	local radius = math.max(centeredSize.Magnitude * 0.5, 0.1)
	local halfFieldOfView = math.rad(PREVIEW_CONFIG.FIELD_OF_VIEW * 0.5)
	local distance = radius * PREVIEW_CONFIG.PADDING / math.tan(halfFieldOfView)
	local target = centeredCFrame.Position
	local direction = PREVIEW_CONFIG.CAMERA_DIRECTION.Unit

	local camera = Instance.new("Camera")
	camera.Name = "CraftingPreviewCamera"
	camera.FieldOfView = PREVIEW_CONFIG.FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(target + direction * distance, target, Vector3.yAxis)
	camera.Focus = CFrame.new(target)
	camera.Parent = viewport

	viewport.Ambient = PREVIEW_CONFIG.AMBIENT_COLOR
	viewport.LightColor = PREVIEW_CONFIG.LIGHT_COLOR
	viewport.LightDirection = PREVIEW_CONFIG.LIGHT_DIRECTION
	viewport.CurrentCamera = camera
	return true
end

local function countUnlockedRecipes(level: number): number
	local count = 0
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		if isRecipeSelectable(recipe) and (level == 0 or recipe.requiredShieldLevel == level) then
			count += 1
		end
	end
	return count
end

local function getCardStateTemplateName(recipe: RecipeDefinition, quantity: number): string
	if not isRecipeUnlocked(recipe) then
		return "UnavaliableTemplate"
	elseif quantity <= 0 then
		return "UnavaliableTemplate"
	end
	return "SelectedTemplate"
end

local function getCardPalette(templateName: string): CardPalette
	local cached = cardPalettes[templateName]
	if cached ~= nil then
		return cached
	end

	local template = expectTextButton(templates, templateName)
	local iconWell = expectFrame(template, "IconWell")
	local statusPip = expectFrame(template, "StatusPip")
	local palette: CardPalette = {
		codeColor = expectTextLabel(template, "Code").TextColor3,
		quantityColor = expectTextLabel(template, "Quantity").TextColor3,
		unitColor = expectTextLabel(template, "Unit").TextColor3,
		statusColor = expectTextLabel(template, "Status").TextColor3,
		pipColor = statusPip.BackgroundColor3,
		pipGlowColor = expectUIStroke(statusPip, "PipGlow").Color,
		dotColor = expectFrame(template, "StatusDot").BackgroundColor3,
		iconStrokeColor = expectUIStroke(iconWell, "IconStroke").Color,
	}
	cardPalettes[templateName] = palette
	return palette
end

local function createCardView(recipe: RecipeDefinition, templateName: string): CardView
	local template = expectTextButton(templates, templateName)
	local button = template:Clone()
	button.Name = `{recipe.id}Button`
	button.LayoutOrder = recipe.index
	button.Visible = true
	button.Text = ""
	button.TextTransparency = 1
	button.AutoButtonColor = false
	button.Active = true

	local iconWell = expectFrame(button, "IconWell")
	local viewport = expectViewport(iconWell, "ViewportFrame")
	local statusLabel = expectTextLabel(button, "Status")
	local statusPip = expectFrame(button, "StatusPip")
	local statusPipGlow = expectUIStroke(statusPip, "PipGlow")
	local statusDot = expectFrame(button, "StatusDot")
	local quantityLabel = expectTextLabel(button, "Quantity")
	local outerStroke = expectUIStroke(button, "OuterStroke")
	local selectionGlow: UIStroke? = nil
	local possibleGlow = button:FindFirstChild("SelectionGlow")
	if possibleGlow ~= nil then
		if not possibleGlow:IsA("UIStroke") then
			error(`[CraftingUIController] {possibleGlow:GetFullName()} must be a UIStroke`, 2)
		end
		selectionGlow = possibleGlow
	end

	return {
		button = button,
		nameLabel = expectTextLabel(button, "Name"),
		codeLabel = expectTextLabel(button, "Code"),
		quantityLabel = quantityLabel,
		unitLabel = expectTextLabel(button, "Unit"),
		typeLabel = expectTextLabel(button, "Type"),
		statusLabel = statusLabel,
		serialLabel = expectTextLabel(button, "Serial"),
		statusPip = statusPip,
		statusPipGlow = statusPipGlow,
		statusDot = statusDot,
		accentRail = expectFrame(button, "AccentRail"),
		outerStroke = outerStroke,
		iconStroke = expectUIStroke(iconWell, "IconStroke"),
		glyph = expectTextLabel(iconWell, "Glyph"),
		viewport = viewport,
		hasPreview = setViewportPreview(viewport, recipe.previewAssetName),
		selectionGlow = selectionGlow,
		baseBackgroundTransparency = button.BackgroundTransparency,
		baseOuterColor = outerStroke.Color,
		baseOuterThickness = outerStroke.Thickness,
		baseOuterTransparency = outerStroke.Transparency,
		baseSelectionGlowTransparency = if selectionGlow then selectionGlow.Transparency else 1,
	}
end

local function bindCardInteractions(card: CardState)
	local button = card.view.button
	button.MouseEnter:Connect(function()
		card.hovered = true
		renderCard(card)
	end)
	button.MouseLeave:Connect(function()
		card.hovered = false
		renderCard(card)
	end)
	button.SelectionGained:Connect(function()
		card.hovered = true
		renderCard(card)
	end)
	button.SelectionLost:Connect(function()
		card.hovered = false
		renderCard(card)
	end)
	button.Activated:Connect(function()
		if not isRecipeSelectable(card.recipe) then
			pulseButton(button)
			return
		end
		if selectedRecipeId ~= card.recipe.id then
			CraftingFlowController.PlayHologramClick()
		end
		selectedRecipeId = card.recipe.id
		renderAll()
		pulseButton(card.view.button)
	end)
end

local function replaceCardView(card: CardState, templateName: string)
	local previousButton = card.view.button
	local wasSelected = GuiService.SelectedObject == previousButton
	local wasPopulated = previousButton.Parent == materialGrid
	card.view = createCardView(card.recipe, templateName)
	card.templateName = templateName
	bindCardInteractions(card)
	if wasPopulated then
		card.view.button.Parent = materialGrid
	end
	if wasSelected then
		GuiService.SelectedObject = card.view.button
	end
	previousButton:Destroy()
end

local function renderCategory(category: CategoryState)
	local unlocked = category.level == 0 or getGeneratorLevel() >= category.level
	local acquired = LOCAL_PLAYER:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) == true
	category.button.Visible = acquired or category.level <= 1
	unlocked = unlocked and (acquired or category.level <= 1)
	local selected = category.level == selectedCategoryLevel
	local hovered = category.hovered and unlocked
	local count = countUnlockedRecipes(category.level)
	category.count.Text = string.format("%02d", count)
	category.button.Interactable = unlocked
	category.button.Selectable = unlocked

	local strokeColor = if selected then UI_CONFIG.SELECTED_COLOR else UI_CONFIG.INACTIVE_COLOR
	local strokeThickness =
		visibleStrokeThickness(if selected then if hovered then 2.5 else 2 else if hovered then 1.5 else 1)
	local strokeTransparency = if selected then if hovered then 0 else 0.02 else if hovered then 0.14 else 0.3
	local accentColor = if selected then UI_CONFIG.SELECTED_COLOR else UI_CONFIG.INACTIVE_COLOR
	local accentTransparency = if selected then 0.02 else if hovered then 0.38 else if unlocked then 0.66 else 0.82
	local backgroundTransparency = if selected
		then if hovered then 0.26 else 0.3
		else if hovered then 0.36 else if unlocked then 0.42 else 0.48
	local countColor = if selected then UI_CONFIG.SELECTED_COLOR else UI_CONFIG.MUTED_TEXT_COLOR
	local labelColor = if unlocked then UI_CONFIG.ENABLED_TEXT_COLOR else UI_CONFIG.MUTED_TEXT_COLOR

	playTween(category.outerStroke, {
		Color = strokeColor,
		Thickness = strokeThickness,
		Transparency = strokeTransparency,
	})
	playTween(category.indexStroke, { Color = strokeColor })
	playTween(category.accentRail, {
		BackgroundColor3 = accentColor,
		BackgroundTransparency = accentTransparency,
	})
	playTween(category.button, { BackgroundTransparency = backgroundTransparency })
	playTween(category.count, { TextColor3 = countColor })
	playTween(category.label, { TextColor3 = labelColor })
end

renderCard = function(card: CardState)
	local recipe = card.recipe
	local unlocked = isRecipeUnlocked(recipe)
	local selectable = isRecipeSelectable(recipe)
	local selected = selectedRecipeId == recipe.id
	local quantity = getCraftableCount(recipe)
	local prerequisiteMet = CraftingUIController._isUpgradePrerequisiteMet(recipe)
	local statusText = if isCoalReserved(recipe)
		then GameConfig.ONBOARDING_PRESENTATION.COAL_RESERVED_MESSAGE
		elseif getStockRemaining(recipe) <= 0 then CONFIG.NOTIFICATION.MESSAGE_OUT_OF_STOCK
		elseif prerequisiteMet then getAvailability(quantity)
		else "PREVIOUS TIER REQUIRED"
	local stateTemplateName = if prerequisiteMet
		then getCardStateTemplateName(recipe, quantity)
		else "UnavaliableTemplate"
	local templateName = stateTemplateName
	if card.templateName ~= templateName then
		replaceCardView(card, templateName)
	end
	local view = card.view
	local palette = getCardPalette(stateTemplateName)
	local availabilityColor = if unlocked
			and prerequisiteMet
			and quantity > 0
		then UI_CONFIG.SELECTED_COLOR
		else UI_CONFIG.UNAVAILABLE_COLOR
	view.button.Visible = matchesSelectedCategory(recipe)
	view.button.Interactable = selectable
	view.button.Selectable = selectable

	if unlocked then
		view.nameLabel.Text = recipe.displayName
		view.codeLabel.Text = CraftingCatalog.GetRecipeCode(recipe)
		view.quantityLabel.Text = formatQuantity(quantity)
		view.typeLabel.Text = recipe.displayType
		view.serialLabel.Text = string.format("%03d", recipe.index)
		view.statusLabel.Text = statusText
	else
		view.nameLabel.Text = "UNKNOWN"
		view.codeLabel.Text = "RM-???"
		view.quantityLabel.Text = "---"
		view.typeLabel.Text = "LOCKED"
		view.serialLabel.Text = "???"
		view.statusLabel.Text = "EMPTY / UNAVAILABLE"
	end

	view.unitLabel.Text = if unlocked then `{getStockRemaining(recipe)} STOCK LEFT` else "UNITS"
	view.viewport.Visible = unlocked and view.hasPreview
	view.glyph.Visible = not view.viewport.Visible
	if unlocked and not view.hasPreview then
		view.glyph.Text = "?"
	end

	local hovered = card.hovered and selectable
	local backgroundDelta = if selected then 0.04 else 0.06
	local strokeTransparencyDelta = if selected then 0.02 else 0.1
	playTween(view.button, {
		BackgroundTransparency = if hovered
			then math.max(0, view.baseBackgroundTransparency - backgroundDelta)
			else view.baseBackgroundTransparency,
	})
	playTween(view.outerStroke, {
		Color = availabilityColor,
		Thickness = view.baseOuterThickness + (if hovered then 0.5 else 0),
		Transparency = if hovered
			then math.max(0, view.baseOuterTransparency - strokeTransparencyDelta)
			else view.baseOuterTransparency,
	})
	playTween(view.codeLabel, { TextColor3 = palette.codeColor })
	playTween(view.quantityLabel, { TextColor3 = palette.quantityColor })
	playTween(view.unitLabel, { TextColor3 = palette.unitColor })
	playTween(view.statusLabel, { TextColor3 = availabilityColor })
	playTween(view.statusPip, { BackgroundColor3 = availabilityColor })
	playTween(view.statusPipGlow, { Color = availabilityColor })
	playTween(view.statusDot, { BackgroundColor3 = availabilityColor })
	playTween(view.iconStroke, { Color = availabilityColor })
	playTween(view.accentRail, { BackgroundColor3 = availabilityColor })
	local selectionGlow = view.selectionGlow
	if selectionGlow then
		playTween(selectionGlow, {
			Color = availabilityColor,
			Transparency = if hovered
				then math.max(0, view.baseSelectionGlowTransparency - 0.14)
				else view.baseSelectionGlowTransparency,
		})
	end
end

local function buildRecipeCostSlots(amountTemplate: TextLabel)
	local previousList = recipeCost:FindFirstChild(RUNTIME_RECIPE_COST_LIST_NAME)
	if previousList ~= nil then
		previousList:Destroy()
	end
	table.clear(recipeCostSlotViews)
	amountTemplate.Visible = false

	local list = Instance.new("Frame")
	list.Name = RUNTIME_RECIPE_COST_LIST_NAME
	list.AnchorPoint = amountTemplate.AnchorPoint
	list.Position = amountTemplate.Position
	list.Size = amountTemplate.Size
	list.Rotation = amountTemplate.Rotation
	list.LayoutOrder = amountTemplate.LayoutOrder
	list.ZIndex = amountTemplate.ZIndex
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ClipsDescendants = true
	list.Parent = recipeCost

	local layout = Instance.new("UIListLayout")
	layout.Name = "CostSlotLayout"
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, UI_CONFIG.RECIPE_COST_SLOT_GAP_PIXELS)
	layout.Parent = list

	local function createCostLabel(name: string, minTextSize: number, maxTextSize: number, parent: Frame): TextLabel
		local label = amountTemplate:Clone()
		label.Name = name
		for _, child in label:GetChildren() do
			if child:IsA("UITextSizeConstraint") or child:IsA("UIPadding") then
				child:Destroy()
			end
		end
		label.AnchorPoint = Vector2.zero
		label.Position = UDim2.fromScale(0, 0)
		label.Size = UDim2.fromScale(1, 1)
		label.Rotation = 0
		label.LayoutOrder = 0
		label.ZIndex = parent.ZIndex + 2
		label.AutomaticSize = Enum.AutomaticSize.None
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.RichText = false
		label.Text = ""
		label.TextScaled = true
		label.TextWrapped = false
		label.TextTruncate = Enum.TextTruncate.None
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Visible = true
		label.Parent = parent

		local textPadding = Instance.new("UIPadding")
		textPadding.PaddingTop = UDim.new(0, UI_CONFIG.RECIPE_COST_SLOT_TEXT_PADDING_PIXELS)
		textPadding.PaddingBottom = UDim.new(0, UI_CONFIG.RECIPE_COST_SLOT_TEXT_PADDING_PIXELS)
		textPadding.PaddingLeft = UDim.new(0, UI_CONFIG.RECIPE_COST_SLOT_TEXT_PADDING_PIXELS)
		textPadding.PaddingRight = UDim.new(0, UI_CONFIG.RECIPE_COST_SLOT_TEXT_PADDING_PIXELS)
		textPadding.Parent = label

		local textConstraint = Instance.new("UITextSizeConstraint")
		textConstraint.Name = RUNTIME_RECIPE_COST_TEXT_CONSTRAINT_NAME
		textConstraint.MinTextSize = minTextSize
		textConstraint.MaxTextSize = maxTextSize
		textConstraint.Parent = label
		return label
	end

	for index = 1, CONFIG.MAX_RECIPE_MATERIAL_TYPES do
		local slot = Instance.new("Frame")
		slot.Name = `CostSlot{index}`
		slot.LayoutOrder = index
		slot.Size = UDim2.fromScale(1, 1)
		slot.ZIndex = list.ZIndex
		slot.BackgroundColor3 = UI_CONFIG.RECIPE_COST_SLOT_BACKGROUND_COLOR
		slot.BackgroundTransparency = UI_CONFIG.RECIPE_COST_SLOT_BACKGROUND_TRANSPARENCY
		slot.BorderSizePixel = 0
		slot.ClipsDescendants = true
		slot.Visible = false
		slot.Parent = list

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, UI_CONFIG.RECIPE_COST_SLOT_CORNER_RADIUS_PIXELS)
		corner.Parent = slot

		local stroke = Instance.new("UIStroke")
		stroke.Name = "StatusStroke"
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = UI_CONFIG.INACTIVE_COLOR
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Thickness = UI_CONFIG.RECIPE_COST_SLOT_STROKE_THICKNESS_PIXELS
		stroke.Transparency = UI_CONFIG.RECIPE_COST_SLOT_STROKE_TRANSPARENCY
		stroke.Parent = slot

		local accent = Instance.new("Frame")
		accent.Name = "MaterialAccent"
		accent.Size = UDim2.new(1, 0, 0, UI_CONFIG.RECIPE_COST_SLOT_ACCENT_HEIGHT_PIXELS)
		accent.ZIndex = slot.ZIndex + 1
		accent.BackgroundColor3 = UI_CONFIG.INACTIVE_COLOR
		accent.BorderSizePixel = 0
		accent.Parent = slot

		local nameLabel = createCostLabel(
			"Material",
			UI_CONFIG.RECIPE_COST_NAME_TEXT_MIN_SIZE,
			UI_CONFIG.RECIPE_COST_NAME_TEXT_MAX_SIZE,
			slot
		)
		local amountLabel = createCostLabel(
			"Amount",
			UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MIN_SIZE,
			UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MAX_SIZE,
			slot
		)

		table.insert(recipeCostSlotViews, {
			root = slot,
			nameLabel = nameLabel,
			amountLabel = amountLabel,
			accent = accent,
			stroke = stroke,
		})
	end

	local function updateCostSlotContentLayout()
		local stacked = list.AbsoluteSize.Y >= UI_CONFIG.RECIPE_COST_STACKED_MIN_HEIGHT_PIXELS
		for _, slot in recipeCostSlotViews do
			if stacked then
				local nameHeight = UI_CONFIG.RECIPE_COST_STACKED_NAME_HEIGHT_SCALE
				slot.nameLabel.Position = UDim2.fromScale(0, 0)
				slot.nameLabel.Size = UDim2.fromScale(1, nameHeight)
				slot.nameLabel.TextXAlignment = Enum.TextXAlignment.Center
				slot.amountLabel.Position = UDim2.fromScale(0, nameHeight)
				slot.amountLabel.Size = UDim2.fromScale(1, 1 - nameHeight)
				slot.amountLabel.TextXAlignment = Enum.TextXAlignment.Center
			else
				local nameWidth = UI_CONFIG.RECIPE_COST_COMPACT_NAME_WIDTH_SCALE
				slot.nameLabel.Position = UDim2.fromScale(0, 0)
				slot.nameLabel.Size = UDim2.fromScale(nameWidth, 1)
				slot.nameLabel.TextXAlignment = Enum.TextXAlignment.Left
				slot.amountLabel.Position = UDim2.fromScale(nameWidth, 0)
				slot.amountLabel.Size = UDim2.fromScale(1 - nameWidth, 1)
				slot.amountLabel.TextXAlignment = Enum.TextXAlignment.Right
			end
		end
	end

	list:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCostSlotContentLayout)
	task.defer(updateCostSlotContentLayout)
end

local function getRecipeCostEntries(recipe: RecipeDefinition): ({ RecipeCostEntry }, boolean)
	local entries: { RecipeCostEntry } = {}
	local canAfford = true
	for _, material in CraftingCatalog.GetFabricatorMaterials() do
		local requiredCount = recipe.costs[material.id]
		if requiredCount == nil then
			continue
		end
		local ownedCount = getMaterialCount(material.id)
		local materialAffordable = ownedCount >= requiredCount
		canAfford = canAfford and materialAffordable
		table.insert(entries, {
			material = material,
			ownedCount = ownedCount,
			requiredCount = requiredCount,
			canAfford = materialAffordable,
		})
	end
	return entries, canAfford
end

local function renderRecipeCosts(recipe: RecipeDefinition): boolean
	local entries, canAfford = getRecipeCostEntries(recipe)
	local entryCount = #entries
	local gapPixels = UI_CONFIG.RECIPE_COST_SLOT_GAP_PIXELS
	local slotWidthOffset = -gapPixels * math.max(0, entryCount - 1) / math.max(1, entryCount)

	for index, slot in recipeCostSlotViews do
		local entry = entries[index]
		slot.root.Visible = entry ~= nil
		if entry == nil then
			continue
		end

		slot.root.Size = UDim2.new(1 / entryCount, slotWidthOffset, 1, 0)
		slot.nameLabel.Text = getMaterialDisplayName(entry.material)
		slot.amountLabel.Text = `{entry.ownedCount} / {entry.requiredCount}`
		local statusColor = if entry.canAfford then UI_CONFIG.STABLE_COLOR else UI_CONFIG.INSUFFICIENT_COLOR
		playTween(slot.nameLabel, {
			TextColor3 = UI_CONFIG.ENABLED_TEXT_COLOR,
			TextStrokeColor3 = UI_CONFIG.ENABLED_TEXT_COLOR,
		})
		playTween(slot.amountLabel, {
			TextColor3 = statusColor,
			TextStrokeColor3 = statusColor,
		})
		playTween(slot.stroke, {
			Color = statusColor,
			Thickness = UI_CONFIG.RECIPE_COST_SLOT_STROKE_THICKNESS_PIXELS,
			Transparency = UI_CONFIG.RECIPE_COST_SLOT_STROKE_TRANSPARENCY,
		})
		playTween(slot.accent, { BackgroundColor3 = entry.material.accentColor })
	end

	return canAfford
end

local function renderCraftButton(canCraft: boolean)
	canCraft = canCraft and not craftRequestPending
	selectedRecipeCraftable = canCraft
	craftButton.Active = true
	craftButton.Interactable = canCraft
	craftButton.Selectable = canCraft
	craftButton.AutoButtonColor = false
	craftButton.Text = ""
	craftButton.TextTransparency = 1

	local hovered = craftButtonHovered and canCraft
	playTween(craftStroke, {
		Color = if canCraft then UI_CONFIG.SELECTED_COLOR else UI_CONFIG.INACTIVE_COLOR,
		Thickness = visibleStrokeThickness(if canCraft then if hovered then 3.5 else 3 else 1),
		Transparency = if canCraft then if hovered then 0.02 else 0.05 else 0.22,
	})
	playTween(craftButton, {
		BackgroundTransparency = if hovered then 0.28 else if canCraft then 0.38 else 0.48,
	})
	playTween(craftTitle, {
		TextColor3 = if canCraft then UI_CONFIG.ENABLED_TEXT_COLOR else UI_CONFIG.MUTED_TEXT_COLOR,
	})
end

local function renderMaterialInventory()
	for materialId, view in materialSlotViews do
		local formattedCount = formatQuantity(getMaterialCount(materialId))
		if view.nameLabel then
			view.nameLabel.Text = getMaterialDisplayName(view.material)
			view.amountLabel.Text = formattedCount
		else
			view.amountLabel.Text = `{getMaterialDisplayName(view.material)}  {formattedCount}`
		end
	end
end

local function renderDetail()
	local recipe = if selectedRecipeId then CraftingCatalog.GetRecipe(selectedRecipeId) else nil
	if recipe == nil or not isRecipeSelectable(recipe) then
		detailName.Text = "NO ITEM SELECTED"
		detailCode.Text = "RM--- / ---"
		detailQuantity.Text = "000 UNITS"
		detailStatus.Text = "UNAVAILABLE"
		detailStatus.TextColor3 = UI_CONFIG.UNAVAILABLE_COLOR
		detailDescription.Text = "Select an unlocked fabrication recipe."
		detailViewport.Visible = false
		detailGlyph.Visible = true
		recipeCost.Visible = false
		renderCraftButton(false)
		return
	end

	local quantity = getCraftableCount(recipe)
	local prerequisiteMet = CraftingUIController._isUpgradePrerequisiteMet(recipe)
	local statusText, _, detailStatusColor = getAvailability(quantity)
	if getStockRemaining(recipe) <= 0 then
		statusText = CONFIG.NOTIFICATION.MESSAGE_OUT_OF_STOCK
		detailStatusColor = UI_CONFIG.INSUFFICIENT_COLOR
	elseif not prerequisiteMet then
		statusText = "PREVIOUS TIER REQUIRED"
		detailStatusColor = UI_CONFIG.INSUFFICIENT_COLOR
	end
	if isCoalReserved(recipe) then
		statusText = GameConfig.ONBOARDING_PRESENTATION.COAL_RESERVED_MESSAGE
		detailStatusColor = UI_CONFIG.INSUFFICIENT_COLOR
	end
	detailName.Text = recipe.displayName
	detailCode.Text = `{CraftingCatalog.GetRecipeCode(recipe)} / {recipe.displayType}`
	detailQuantity.Text = `{formatQuantity(quantity)} UNITS`
	detailStatus.Text = statusText
	detailStatus.TextColor3 = detailStatusColor
	detailDescription.Text = `{recipe.description}\nExpedition stock: {getStockRemaining(recipe)} remaining.`

	if detailPreviewAssetName ~= recipe.previewAssetName then
		detailPreviewAssetName = recipe.previewAssetName
		detailHasPreview = setViewportPreview(detailViewport, recipe.previewAssetName)
	end
	detailViewport.Visible = detailHasPreview
	detailGlyph.Visible = not detailHasPreview
	detailGlyph.Text = "?"

	local canAfford = renderRecipeCosts(recipe)
	local costColor = if canAfford then UI_CONFIG.STABLE_COLOR else UI_CONFIG.INSUFFICIENT_COLOR
	recipeCost.Visible = true
	playTween(costStroke, {
		Color = costColor,
		Thickness = visibleStrokeThickness(if canAfford then 2 else 1),
		Transparency = if canAfford then 0.08 else 0.22,
	})
	renderCraftButton(canAfford and quantity > 0 and prerequisiteMet and recipeCardsPopulated)
end

local function reconcileSelectedRecipe()
	if selectedRecipeId ~= nil then
		local selectedRecipe = CraftingCatalog.GetRecipe(selectedRecipeId)
		if selectedRecipe and isRecipeSelectable(selectedRecipe) and matchesSelectedCategory(selectedRecipe) then
			return
		end
	end

	selectedRecipeId = nil
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		if isRecipeSelectable(recipe) and matchesSelectedCategory(recipe) then
			selectedRecipeId = recipe.id
			return
		end
	end
end

local function updateCapacityTrack()
	local maxScroll = math.max(0, materialGrid.AbsoluteCanvasSize.Y - materialGrid.AbsoluteSize.Y)
	local filledCount: number
	if maxScroll <= 0 then
		filledCount = #capacitySegments
	else
		local progress = math.clamp(materialGrid.CanvasPosition.Y / maxScroll, 0, 1)
		filledCount = 1 + math.floor(progress * math.max(#capacitySegments - 1, 0) + 0.5)
	end
	if filledCount == lastFilledSegmentCount then
		return
	end

	for index, segment in capacitySegments do
		local wasFilled = lastFilledSegmentCount >= 0 and index <= lastFilledSegmentCount
		local isFilled = index <= filledCount
		if lastFilledSegmentCount < 0 or wasFilled ~= isFilled then
			playTween(segment, {
				BackgroundColor3 = if isFilled then UI_CONFIG.SELECTED_COLOR else UI_CONFIG.INACTIVE_COLOR,
			})
		end
	end
	lastFilledSegmentCount = filledCount
end

renderAll = function()
	if menuView then
		renderMenu()
		return
	end
	if not legacyReady then
		return
	end
	if
		LOCAL_PLAYER:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) ~= true
		and selectedCategoryLevel > 1
	then
		selectedCategoryLevel = 0
	end
	reconcileSelectedRecipe()
	renderMaterialInventory()
	local unlockedCount = countUnlockedRecipes(0)
	materialCountLabel.Text =
		string.format("%02d %s AVAILABLE", unlockedCount, if unlockedCount == 1 then "ITEM" else "ITEMS")
	for _, category in categories do
		renderCategory(category)
	end
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		local card = cardsByRecipeId[recipe.id]
		if card then
			renderCard(card)
		end
	end
	renderDetail()
	task.defer(updateCapacityTrack)
end

local function refreshPreviewAsset(assetName: string)
	local changed = false
	for _, card in cardsByRecipeId do
		if card.recipe.previewAssetName == assetName and not card.view.hasPreview then
			card.view.hasPreview = setViewportPreview(card.view.viewport, assetName)
			changed = changed or card.view.hasPreview
		end
	end
	if detailPreviewAssetName == assetName and not detailHasPreview then
		detailHasPreview = setViewportPreview(detailViewport, assetName)
		changed = changed or detailHasPreview
	end
	if changed then
		renderAll()
	end
end

local function makeCategoryState(button: TextButton, level: number): CategoryState
	local indexWell = expectFrame(button, "IndexWell")
	return {
		level = level,
		button = button,
		label = expectTextLabel(button, "Label"),
		count = expectTextLabel(button, "Count"),
		accentRail = expectFrame(button, "AccentRail"),
		outerStroke = expectUIStroke(button, "OuterStroke"),
		indexStroke = expectUIStroke(indexWell, "IndexStroke"),
		hovered = false,
	}
end

local function bindCategory(category: CategoryState)
	local button = category.button
	button.Text = ""
	button.AutoButtonColor = false
	button.Active = true
	button.MouseEnter:Connect(function()
		category.hovered = true
		renderCategory(category)
	end)
	button.MouseLeave:Connect(function()
		category.hovered = false
		renderCategory(category)
	end)
	button.SelectionGained:Connect(function()
		category.hovered = true
		renderCategory(category)
	end)
	button.SelectionLost:Connect(function()
		category.hovered = false
		renderCategory(category)
	end)
	button.Activated:Connect(function()
		pulseButton(button)
		if
			LOCAL_PLAYER:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) ~= true
			and category.level > 1
		then
			return
		end
		if category.level > 0 and getGeneratorLevel() < category.level then
			return
		end
		if selectedCategoryLevel ~= category.level then
			CraftingFlowController.PlayHologramClick()
		end
		selectedCategoryLevel = category.level
		renderAll()
	end)
end

local function makeCard(recipe: RecipeDefinition): CardState
	local templateName = "DefaultTemplate"
	local card: CardState = {
		recipe = recipe,
		view = createCardView(recipe, templateName),
		templateName = templateName,
		hovered = false,
	}
	cardsByRecipeId[recipe.id] = card
	bindCardInteractions(card)
	return card
end

depopulateRecipeCards = function()
	local selectedObject = GuiService.SelectedObject
	if selectedObject ~= nil and selectedObject:IsDescendantOf(materialGrid) then
		GuiService.SelectedObject = nil
	end
	for _, card in cardsByRecipeId do
		card.view.button.Parent = nil
	end
	recipeCardPopulationRevision = nil
	recipeCardsPopulated = false
	selectedRecipeCraftable = false
	renderCraftButton(false)
	lastFilledSegmentCount = -1
end

populateRecipeCards = function(revision: number, staggerCards: boolean)
	local orderedRecipes: { RecipeDefinition } = {}
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		if isRecipeVisible(recipe) then
			table.insert(orderedRecipes, recipe)
		end
	end
	recipeCardPopulationRevision = revision
	task.spawn(function()
		for index, recipe in orderedRecipes do
			if not isRecipeCardPopulationCurrent(revision) then
				if recipeCardPopulationRevision == revision then
					recipeCardPopulationRevision = nil
				end
				return
			end
			local card = cardsByRecipeId[recipe.id]
			if card ~= nil then
				card.view.button.Parent = materialGrid
			end
			if staggerCards and index < #orderedRecipes then
				task.wait(UI_CONFIG.RECIPE_CARD_POPULATE_STAGGER_SECONDS)
			end
		end
		if not isRecipeCardPopulationCurrent(revision) then
			if recipeCardPopulationRevision == revision then
				recipeCardPopulationRevision = nil
			end
			return
		end
		recipeCardPopulationRevision = nil
		recipeCardsPopulated = true
		renderAll()
	end)
end

local function bindCraftButton()
	craftButton.AutoButtonColor = false
	craftButton.Active = true
	craftButton.MouseEnter:Connect(function()
		craftButtonHovered = true
		renderCraftButton(selectedRecipeCraftable)
	end)
	craftButton.MouseLeave:Connect(function()
		craftButtonHovered = false
		renderCraftButton(selectedRecipeCraftable)
	end)
	craftButton.SelectionGained:Connect(function()
		craftButtonHovered = true
		renderCraftButton(selectedRecipeCraftable)
	end)
	craftButton.SelectionLost:Connect(function()
		craftButtonHovered = false
		renderCraftButton(selectedRecipeCraftable)
	end)
	craftButton.Activated:Connect(function()
		local recipeId = selectedRecipeId
		local recipe = if recipeId ~= nil then CraftingCatalog.GetRecipe(recipeId) else nil
		if
			not selectedRecipeCraftable
			or craftRequestPending
			or os.clock() < nextCraftRequestAt
			or recipe == nil
			or not isRecipeSelectable(recipe)
			or getCraftableCount(recipe) <= 0
			or not CraftingUIController._isUpgradePrerequisiteMet(recipe)
		then
			return
		end
		CraftingFlowController.PlayHologramClick()
		pulseButton(craftButton)
		craftRequestPending = true
		nextCraftRequestAt = os.clock() + CONFIG.CRAFT_REQUEST_COOLDOWN_SECONDS
		renderAll()
		Packets.CraftingRequest.send({
			recipeId = recipe.id,
		})
	end)
end

local function handleCraftingResult(data: CraftingResultData)
	-- Output lifecycle feedback may arrive while a later craft is in flight.
	if data.reason ~= CraftingResultReason.OutputCollected and data.reason ~= CraftingResultReason.OutputGrabbed then
		craftRequestPending = false
	end
	if data.accepted then
		if data.reason == CraftingResultReason.OutputCollected or data.reason == CraftingResultReason.OutputGrabbed then
			if not CraftingFlowController.HandleOutputFeedback(data.outputId, data.reason) then
				return
			end
			if data.reason == CraftingResultReason.OutputGrabbed then
				return
			end
			CraftingFlowController.ShowNotification(
				if data.message ~= "" then data.message else CONFIG.NOTIFICATION.MESSAGE_COLLECTED,
				true
			)
		else
			CraftingFlowController.FocusFabricator(data.outputId)
		end
	elseif data.reason == CraftingResultReason.OutputOccupied then
		CraftingFlowController.ShowNotification(
			if data.message ~= "" then data.message else CONFIG.NOTIFICATION.MESSAGE_PICKUP_FIRST,
			false
		)
		CraftingFlowController.FocusFabricator(data.outputId)
	elseif data.message ~= "" then
		CraftingFlowController.ShowNotification(data.message, false)
	end
	renderAll()
	if menuView and not data.accepted then
		menuView:Reject()
	end
end

local function findOptionalMaterialNameLabel(slot: Frame, amountLabel: TextLabel): TextLabel?
	local candidate = slot:FindFirstChild("MaterialName", true)
	if candidate and candidate:IsA("TextLabel") and candidate ~= amountLabel then
		return candidate
	end
	for _, descendant in slot:GetDescendants() do
		if
			descendant:IsA("TextLabel")
			and descendant ~= amountLabel
			and string.find(string.upper(descendant.Text), "IRON", 1, true)
		then
			return descendant
		end
	end
	return nil
end

local function configureRuntimeMaterialTextLabel(instance: Instance)
	local label: TextLabel?
	if instance:IsA("TextLabel") then
		label = instance
	elseif instance:IsA("UITextSizeConstraint") and instance.Parent and instance.Parent:IsA("TextLabel") then
		label = instance.Parent
	else
		return
	end

	label.TextScaled = true
	local runtimeConstraint: UITextSizeConstraint? = nil
	for _, child in label:GetChildren() do
		if child:IsA("UITextSizeConstraint") then
			if child.Name == RUNTIME_MATERIAL_TEXT_CONSTRAINT_NAME and runtimeConstraint == nil then
				runtimeConstraint = child
			else
				child:Destroy()
			end
		end
	end
	if runtimeConstraint == nil then
		runtimeConstraint = Instance.new("UITextSizeConstraint")
		runtimeConstraint.Name = RUNTIME_MATERIAL_TEXT_CONSTRAINT_NAME
		runtimeConstraint.Parent = label
	end
	runtimeConstraint.MaxTextSize = UI_CONFIG.MATERIAL_TEXT_MAX_SIZE
	runtimeConstraint.MinTextSize = UI_CONFIG.MATERIAL_TEXT_MIN_SIZE
end

local function bindRuntimeMaterialText(scroller: ScrollingFrame)
	for _, descendant in scroller:GetDescendants() do
		configureRuntimeMaterialTextLabel(descendant)
	end
	scroller.DescendantAdded:Connect(function(descendant)
		configureRuntimeMaterialTextLabel(descendant)
	end)
end

local function buildMaterialInventory(materialInventory: Frame)
	local existingScroller = materialInventory:FindFirstChild(RUNTIME_MATERIAL_SCROLLER_NAME)
	if existingScroller ~= nil then
		existingScroller:Destroy()
	end
	table.clear(materialSlotViews)

	local template = materialInventory:FindFirstChild(UI_CONFIG.MATERIAL_SLOT_TEMPLATE_NAME)
	if template == nil or not template:IsA("Frame") then
		error(
			`[CraftingUIController] {materialInventory:GetFullName()}.{UI_CONFIG.MATERIAL_SLOT_TEMPLATE_NAME} must be a Frame`,
			2
		)
	end
	local templateAmount = template:FindFirstChild("Amount")
	if templateAmount == nil or not templateAmount:IsA("TextLabel") then
		error(`[CraftingUIController] {template:GetFullName()}.Amount must be a TextLabel`, 2)
	end

	local verticalExpansion = UI_CONFIG.MATERIAL_VERTICAL_EXPANSION_PIXELS
	if verticalExpansion > 0 and materialInventory:GetAttribute(RUNTIME_MATERIAL_HOST_EXPANDED_ATTRIBUTE) ~= true then
		local anchorPoint = materialInventory.AnchorPoint
		local position = materialInventory.Position
		local size = materialInventory.Size
		materialInventory.Position = UDim2.new(
			position.X.Scale,
			position.X.Offset,
			position.Y.Scale,
			position.Y.Offset + (anchorPoint.Y - 0.5) * verticalExpansion
		)
		materialInventory.Size = UDim2.new(size.X.Scale, size.X.Offset, size.Y.Scale, size.Y.Offset + verticalExpansion)
		materialInventory:SetAttribute(RUNTIME_MATERIAL_HOST_EXPANDED_ATTRIBUTE, true)
	end

	-- Authored material counters remain useful as styling seeds, but the runtime
	-- strip owns layout so adding a resource never requires another Studio slot.
	for _, child in materialInventory:GetChildren() do
		if child:IsA("Frame") then
			local amount = child:FindFirstChild("Amount")
			if amount and amount:IsA("TextLabel") then
				child.Visible = false
			end
		end
	end

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = RUNTIME_MATERIAL_SCROLLER_NAME
	scroller.Active = true
	scroller.Selectable = false
	scroller.ScrollingEnabled = true
	scroller.ScrollingDirection = Enum.ScrollingDirection.X
	scroller.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.None
	scroller.CanvasSize = UDim2.fromOffset(0, 0)
	scroller.AnchorPoint = Vector2.zero
	scroller.Position = UDim2.fromScale(0, 0)
	scroller.Size = UDim2.fromScale(1, 1)
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.ClipsDescendants = true
	scroller.ScrollBarImageColor3 = UI_CONFIG.SELECTED_COLOR
	scroller.ScrollBarThickness = UI_CONFIG.MATERIAL_SCROLLBAR_THICKNESS
	scroller.HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	scroller.ZIndex = template.ZIndex
	scroller.Parent = materialInventory
	materialInventoryScroller = scroller

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, UI_CONFIG.MATERIAL_SLOT_GAP_PIXELS)
	layout.Parent = scroller

	local visibleSlotCount = if UserInputService.TouchEnabled
		then UI_CONFIG.MATERIAL_VISIBLE_SLOTS_TOUCH
		else UI_CONFIG.MATERIAL_VISIBLE_SLOTS_DESKTOP
	visibleSlotCount = math.min(visibleSlotCount, #CraftingCatalog.GetFabricatorMaterials())
	local materialSlots: { Frame } = {}
	for layoutOrder, material in CraftingCatalog.GetFabricatorMaterials() do
		local slot = template:Clone()
		slot.Name = material.id
		slot.Visible = true
		slot.AnchorPoint = Vector2.zero
		slot.Position = UDim2.fromScale(0, 0)
		slot.Size = UDim2.fromOffset(0, 0)
		slot.LayoutOrder = layoutOrder

		local amountLabel = expectTextLabel(slot, "Amount")
		local nameLabel = findOptionalMaterialNameLabel(slot, amountLabel)
		local accentColor = material.accentColor
		slot.BackgroundColor3 = slot.BackgroundColor3:Lerp(accentColor, UI_CONFIG.MATERIAL_BACKGROUND_TINT_ALPHA)
		local slotStroke = slot:FindFirstChildOfClass("UIStroke")
		if slotStroke and slotStroke:IsA("UIStroke") then
			slotStroke.Color = slotStroke.Color:Lerp(accentColor, UI_CONFIG.MATERIAL_STROKE_TINT_ALPHA)
		end
		amountLabel.TextScaled = true
		amountLabel.TextWrapped = false
		if nameLabel then
			nameLabel.Text = getMaterialDisplayName(material)
			nameLabel.TextColor3 = accentColor:Lerp(Color3.new(1, 1, 1), UI_CONFIG.MATERIAL_NAME_WHITE_BLEND_ALPHA)
			nameLabel.TextScaled = true
			nameLabel.TextWrapped = false
			amountLabel.TextColor3 = UI_CONFIG.ENABLED_TEXT_COLOR
		else
			local highestZIndex = slot.ZIndex
			for _, descendant in slot:GetDescendants() do
				if descendant:IsA("GuiObject") and descendant ~= amountLabel then
					highestZIndex = math.max(highestZIndex, descendant.ZIndex)
				end
			end
			amountLabel.AnchorPoint = Vector2.zero
			amountLabel.Position = UDim2.fromScale(0, 0)
			amountLabel.Size = UDim2.fromScale(1, 1)
			amountLabel.ZIndex = highestZIndex + 1
			amountLabel.TextColor3 =
				accentColor:Lerp(Color3.new(1, 1, 1), UI_CONFIG.MATERIAL_FALLBACK_WHITE_BLEND_ALPHA)
			amountLabel.TextXAlignment = Enum.TextXAlignment.Center
			amountLabel.TextYAlignment = Enum.TextYAlignment.Center
		end
		materialSlotViews[material.id] = {
			material = material,
			amountLabel = amountLabel,
			nameLabel = nameLabel,
		}
		slot.Parent = scroller
		table.insert(materialSlots, slot)
	end
	bindRuntimeMaterialText(scroller)

	local function updateMaterialLayout()
		if scroller.Parent == nil then
			return
		end
		local viewportSize = scroller.AbsoluteWindowSize
		if viewportSize.X <= 0 or viewportSize.Y <= 0 then
			return
		end

		local gap = UI_CONFIG.MATERIAL_SLOT_GAP_PIXELS
		local visibleGapWidth = math.max(visibleSlotCount - 1, 0) * gap
		local slotWidth = math.max(1, math.floor((viewportSize.X - visibleGapWidth) / visibleSlotCount))
		local slotHeight = math.max(1, math.floor(viewportSize.Y - UI_CONFIG.MATERIAL_SCROLLBAR_PADDING_PIXELS))
		for _, slot in materialSlots do
			slot.Size = UDim2.fromOffset(slotWidth, slotHeight)
		end

		local contentWidth = #materialSlots * slotWidth + math.max(#materialSlots - 1, 0) * gap
		scroller.CanvasSize = UDim2.fromOffset(math.max(math.ceil(viewportSize.X), contentWidth), 0)
		local maxCanvasX = math.max(0, contentWidth - viewportSize.X)
		local clampedCanvasX = math.clamp(scroller.CanvasPosition.X, 0, maxCanvasX)
		if clampedCanvasX ~= scroller.CanvasPosition.X then
			scroller.CanvasPosition = Vector2.new(clampedCanvasX, scroller.CanvasPosition.Y)
		end
	end

	scroller:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(updateMaterialLayout)
	task.defer(updateMaterialLayout)
end

local function resolveUI(playerGui: PlayerGui)
	local gui = playerGui:FindFirstChild(CONFIG.RESOURCE_UI_NAME, true)
	if gui == nil or not gui:IsA("SurfaceGui") then
		error("[CraftingUIController] PlayerGui.ResourceMatrixHologramUI must be a SurfaceGui", 2)
	end
	resourceGui = gui

	local rootInstance = resourceGui:FindFirstChild(CONFIG.RESOURCE_UI_ROOT_NAME)
	if rootInstance == nil or not rootInstance:IsA("Frame") then
		error("[CraftingUIController] ResourceMatrixHologramUI.Root must be a Frame", 2)
	end
	root = rootInstance
	strengthenFabricatorStrokes(root)
	authoredRootPosition = root.Position
	authoredRootAnchorPoint = root.AnchorPoint
	authoredRootRotation = root.Rotation
	local scaleInstance = root:FindFirstChild(OPENING_SCALE_NAME)
	if scaleInstance ~= nil and not scaleInstance:IsA("UIScale") then
		error(`[CraftingUIController] {root:GetFullName()}.{OPENING_SCALE_NAME} must be a UIScale`, 2)
	end
	if scaleInstance and scaleInstance:IsA("UIScale") then
		openingScale = scaleInstance
	else
		openingScale = Instance.new("UIScale")
		openingScale.Name = OPENING_SCALE_NAME
		openingScale.Parent = root
	end
	openingScale.Scale = 1

	local header = expectFrame(root, "Header")
	local linkStatus = expectFrame(header, "LinkStatus")
	materialCountLabel = expectTextLabel(linkStatus, "MaterialCount")
	local materialInventory = expectFrame(header, "MaterialInventory")
	buildMaterialInventory(materialInventory)

	local grid = root:FindFirstChild("MaterialGrid")
	if grid == nil or not grid:IsA("ScrollingFrame") then
		error("[CraftingUIController] ResourceMatrixHologramUI.Root.MaterialGrid must be a ScrollingFrame", 2)
	end
	materialGrid = grid
	templates = expectFolder(materialGrid, "Templates")

	local categoryRail = expectFrame(root, "CategoryRail")
	local categoryStack = expectFrame(categoryRail, "CategoryButtonStack")
	table.insert(categories, makeCategoryState(expectTextButton(categoryStack, "ALLMATERIALSButton"), 0))
	table.insert(categories, makeCategoryState(expectTextButton(categoryStack, "ShieldLevel1Button"), 1))
	table.insert(categories, makeCategoryState(expectTextButton(categoryStack, "ShieldLevel2Button"), 2))
	table.insert(categories, makeCategoryState(expectTextButton(categoryStack, "ShieldLevel3Button"), 3))

	local detail = expectFrame(root, "SelectedItemDetail")
	detailName = expectTextLabel(detail, "Name")
	detailCode = expectTextLabel(detail, "Code")
	detailQuantity = expectTextLabel(detail, "Quantity")
	detailStatus = expectTextLabel(detail, "Status")
	detailDescription = expectTextLabel(detail, "Description")
	local detailIconWell = expectFrame(detail, "IconWell")
	detailGlyph = expectTextLabel(detailIconWell, "Glyph")
	detailViewport = expectViewport(detailIconWell, "ViewportFrame")
	recipeCost = expectFrame(detail, "RecipeCost")
	local costAmountTemplate = expectTextLabel(recipeCost, "Amount")
	costStroke = expectUIStroke(recipeCost, "CostStroke")
	buildRecipeCostSlots(costAmountTemplate)
	craftButton = expectTextButton(detail, "CraftButton")
	craftTitle = expectTextLabel(craftButton, "Title")
	craftStroke = expectUIStroke(craftButton, "CraftStroke")

	local footer = expectFrame(root, "Footer")
	local capacityTrack = expectFrame(footer, "CapacityTrack")
	for index = 1, 20 do
		table.insert(capacitySegments, expectFrame(capacityTrack, string.format("CapacitySegment%02d", index)))
	end

	authoredBrightness = resourceGui.Brightness
	openingPanels = {
		{
			gui = header,
			position = header.Position,
			offset = Vector2.new(0, -UI_CONFIG.OPEN_VERTICAL_OFFSET_SCALE),
		},
		{
			gui = categoryRail,
			position = categoryRail.Position,
			offset = Vector2.new(-UI_CONFIG.OPEN_HORIZONTAL_OFFSET_SCALE, 0),
		},
		{
			gui = materialGrid,
			position = materialGrid.Position,
			offset = Vector2.new(0, UI_CONFIG.OPEN_VERTICAL_OFFSET_SCALE),
		},
		{
			gui = detail,
			position = detail.Position,
			offset = Vector2.new(UI_CONFIG.OPEN_HORIZONTAL_OFFSET_SCALE, 0),
		},
		{
			gui = footer,
			position = footer.Position,
			offset = Vector2.new(0, UI_CONFIG.OPEN_VERTICAL_OFFSET_SCALE),
		},
	}
end

local function validateConfig()
	local glitchKeyframes = UI_CONFIG.OPEN_GLITCH_KEYFRAMES
	if
		UI_CONFIG.TWEEN_SECONDS <= 0
		or UI_CONFIG.PRESS_TWEEN_SECONDS <= 0
		or UI_CONFIG.PRESS_SCALE <= 0
		or UI_CONFIG.PRESS_SCALE >= 1
		or UI_CONFIG.MIN_STROKE_THICKNESS_PIXELS <= 0
		or UI_CONFIG.OPEN_SOUND_NAME == ""
		or not isFiniteNumber(UI_CONFIG.OPEN_DELAY_SECONDS)
		or UI_CONFIG.OPEN_DELAY_SECONDS < 0
		or UI_CONFIG.OPEN_TWEEN_SECONDS <= 0
		or UI_CONFIG.OPEN_STAGGER_SECONDS < 0
		or not isFiniteNumber(UI_CONFIG.RECIPE_CARD_POPULATE_STAGGER_SECONDS)
		or UI_CONFIG.RECIPE_CARD_POPULATE_STAGGER_SECONDS <= 0
		or UI_CONFIG.OPEN_HORIZONTAL_OFFSET_SCALE < 0
		or UI_CONFIG.OPEN_VERTICAL_OFFSET_SCALE < 0
		or UI_CONFIG.OPEN_START_BRIGHTNESS < 0
		or not isFiniteNumber(UI_CONFIG.OPEN_START_SCALE)
		or UI_CONFIG.OPEN_START_SCALE <= 0
		or #glitchKeyframes == 0
		or UI_CONFIG.MATERIAL_SLOT_TEMPLATE_NAME == ""
		or UI_CONFIG.MATERIAL_VISIBLE_SLOTS_DESKTOP <= 0
		or UI_CONFIG.MATERIAL_VISIBLE_SLOTS_DESKTOP % 1 ~= 0
		or UI_CONFIG.MATERIAL_VISIBLE_SLOTS_TOUCH <= 0
		or UI_CONFIG.MATERIAL_VISIBLE_SLOTS_TOUCH % 1 ~= 0
		or UI_CONFIG.MATERIAL_VERTICAL_EXPANSION_PIXELS < 0
		or UI_CONFIG.MATERIAL_VERTICAL_EXPANSION_PIXELS % 1 ~= 0
		or UI_CONFIG.MATERIAL_SLOT_GAP_PIXELS < 0
		or UI_CONFIG.MATERIAL_SCROLLBAR_THICKNESS < 0
		or UI_CONFIG.MATERIAL_SCROLLBAR_PADDING_PIXELS < 0
		or UI_CONFIG.MATERIAL_BACKGROUND_TINT_ALPHA < 0
		or UI_CONFIG.MATERIAL_BACKGROUND_TINT_ALPHA > 1
		or UI_CONFIG.MATERIAL_STROKE_TINT_ALPHA < 0
		or UI_CONFIG.MATERIAL_STROKE_TINT_ALPHA > 1
		or UI_CONFIG.MATERIAL_NAME_WHITE_BLEND_ALPHA < 0
		or UI_CONFIG.MATERIAL_NAME_WHITE_BLEND_ALPHA > 1
		or UI_CONFIG.MATERIAL_FALLBACK_WHITE_BLEND_ALPHA < 0
		or UI_CONFIG.MATERIAL_FALLBACK_WHITE_BLEND_ALPHA > 1
		or UI_CONFIG.MATERIAL_TEXT_MIN_SIZE <= 0
		or UI_CONFIG.MATERIAL_TEXT_MIN_SIZE % 1 ~= 0
		or UI_CONFIG.MATERIAL_TEXT_MAX_SIZE <= 0
		or UI_CONFIG.MATERIAL_TEXT_MAX_SIZE % 1 ~= 0
		or UI_CONFIG.MATERIAL_TEXT_MIN_SIZE > UI_CONFIG.MATERIAL_TEXT_MAX_SIZE
		or CONFIG.MAX_RECIPE_MATERIAL_TYPES <= 0
		or CONFIG.MAX_RECIPE_MATERIAL_TYPES % 1 ~= 0
		or UI_CONFIG.RECIPE_COST_SLOT_GAP_PIXELS < 0
		or UI_CONFIG.RECIPE_COST_SLOT_CORNER_RADIUS_PIXELS < 0
		or UI_CONFIG.RECIPE_COST_SLOT_ACCENT_HEIGHT_PIXELS <= 0
		or UI_CONFIG.RECIPE_COST_SLOT_TEXT_PADDING_PIXELS < 0
		or typeof(UI_CONFIG.RECIPE_COST_SLOT_BACKGROUND_COLOR) ~= "Color3"
		or UI_CONFIG.RECIPE_COST_SLOT_BACKGROUND_TRANSPARENCY < 0
		or UI_CONFIG.RECIPE_COST_SLOT_BACKGROUND_TRANSPARENCY > 1
		or UI_CONFIG.RECIPE_COST_SLOT_STROKE_THICKNESS_PIXELS <= 0
		or UI_CONFIG.RECIPE_COST_SLOT_STROKE_TRANSPARENCY < 0
		or UI_CONFIG.RECIPE_COST_SLOT_STROKE_TRANSPARENCY > 1
		or UI_CONFIG.RECIPE_COST_STACKED_MIN_HEIGHT_PIXELS <= 0
		or UI_CONFIG.RECIPE_COST_STACKED_NAME_HEIGHT_SCALE <= 0
		or UI_CONFIG.RECIPE_COST_STACKED_NAME_HEIGHT_SCALE >= 1
		or UI_CONFIG.RECIPE_COST_COMPACT_NAME_WIDTH_SCALE <= 0
		or UI_CONFIG.RECIPE_COST_COMPACT_NAME_WIDTH_SCALE >= 1
		or UI_CONFIG.RECIPE_COST_NAME_TEXT_MIN_SIZE <= 0
		or UI_CONFIG.RECIPE_COST_NAME_TEXT_MIN_SIZE % 1 ~= 0
		or UI_CONFIG.RECIPE_COST_NAME_TEXT_MAX_SIZE <= 0
		or UI_CONFIG.RECIPE_COST_NAME_TEXT_MAX_SIZE % 1 ~= 0
		or UI_CONFIG.RECIPE_COST_NAME_TEXT_MIN_SIZE > UI_CONFIG.RECIPE_COST_NAME_TEXT_MAX_SIZE
		or UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MIN_SIZE <= 0
		or UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MIN_SIZE % 1 ~= 0
		or UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MAX_SIZE <= 0
		or UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MAX_SIZE % 1 ~= 0
		or UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MIN_SIZE > UI_CONFIG.RECIPE_COST_AMOUNT_TEXT_MAX_SIZE
		or PREVIEW_CONFIG.FIELD_OF_VIEW <= 0
		or PREVIEW_CONFIG.FIELD_OF_VIEW >= 120
		or PREVIEW_CONFIG.PADDING <= 0
		or PREVIEW_CONFIG.CAMERA_DIRECTION.Magnitude <= 0
		or CONFIG.LOW_RESERVE_MAX_UNITS < 0
	then
		error("[CraftingUIController] Crafting UI configuration is invalid", 2)
	end
	for index, rawKeyframe in glitchKeyframes do
		local keyframe = rawKeyframe :: OpeningGlitchKeyframe
		if
			not isFiniteNumber(keyframe.durationSeconds)
			or keyframe.durationSeconds <= 0
			or not isFiniteNumber(keyframe.scale)
			or keyframe.scale <= 0
			or typeof(keyframe.positionOffset) ~= "Vector2"
			or not isFiniteNumber(keyframe.positionOffset.X)
			or not isFiniteNumber(keyframe.positionOffset.Y)
			or not isFiniteNumber(keyframe.rotationOffsetDegrees)
			or not isFiniteNumber(keyframe.brightnessMultiplier)
			or keyframe.brightnessMultiplier < 0
			or typeof(keyframe.easingStyle) ~= "EnumItem"
			or keyframe.easingStyle.EnumType ~= Enum.EasingStyle
			or typeof(keyframe.easingDirection) ~= "EnumItem"
			or keyframe.easingDirection.EnumType ~= Enum.EasingDirection
		then
			error(`[CraftingUIController] OPEN_GLITCH_KEYFRAMES[{index}] is invalid`, 2)
		end
	end
end

local function applyTouchLayout()
	local touch = UserInputService.TouchEnabled
	local gridLayout = materialGrid:FindFirstChildWhichIsA("UIGridLayout")
	if gridLayout then
		local authoredCellSize = gridLayout:GetAttribute("AuthoredCellSize")
		if typeof(authoredCellSize) ~= "UDim2" then
			authoredCellSize = gridLayout.CellSize
			gridLayout:SetAttribute("AuthoredCellSize", authoredCellSize)
		end
		gridLayout.CellSize = if touch then UI_CONFIG.TOUCH_RECIPE_CELL_SIZE else authoredCellSize :: UDim2
	end
	local function updateLabel(instance: Instance)
		if not instance:IsA("TextLabel") then
			return
		end
		local label = instance
		local original = label:GetAttribute("TouchBaseTextSize")
		if typeof(original) ~= "number" then
			original = label.TextSize
			label:SetAttribute("TouchBaseTextSize", original)
		end
		local baseTextSize = original :: number
		label.TextSize = if touch then math.round(baseTextSize * UI_CONFIG.TOUCH_TEXT_SCALE) else baseTextSize
		for _, child in label:GetChildren() do
			if child:IsA("UITextSizeConstraint") then
				local maximum = child:GetAttribute("TouchBaseMaximum")
				if typeof(maximum) ~= "number" then
					maximum = child.MaxTextSize
					child:SetAttribute("TouchBaseMaximum", maximum)
				end
				local baseMaximum = maximum :: number
				child.MaxTextSize = if touch then math.round(baseMaximum * UI_CONFIG.TOUCH_TEXT_SCALE) else baseMaximum
			end
		end
	end
	for _, descendant in root:GetDescendants() do
		updateLabel(descendant)
	end
	-- Cards are detached during the glitch reveal; include those retained instances too.
	for _, card in cardsByRecipeId do
		if card.view.button.Parent == nil then
			for _, descendant in card.view.button:GetDescendants() do
				updateLabel(descendant)
			end
		end
	end
	if touch then
		detailDescription.TextScaled = true
		detailDescription.TextWrapped = true
		local constraint = detailDescription:FindFirstChildWhichIsA("UITextSizeConstraint")
		if constraint then
			constraint.MaxTextSize = UI_CONFIG.TOUCH_DESCRIPTION_TEXT_SIZE
		end
		detailName.TextSize = UI_CONFIG.TOUCH_RECIPE_NAME_TEXT_SIZE
	end
end

local function initHologram()
	validateConfig()
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	if not playerGui:IsA("PlayerGui") then
		error("[CraftingUIController] LocalPlayer.PlayerGui must be a PlayerGui", 2)
	end

	local previews = ReplicatedStorage:WaitForChild(CONFIG.PREVIEW_FOLDER_NAME)
	if not previews:IsA("Folder") then
		error("[CraftingUIController] ReplicatedStorage crafting preview container must be a Folder", 2)
	end
	previewFolder = previews

	local gameMap = Workspace:WaitForChild(CONFIG.GAME_MAP_NAME)
	local marker = gameMap:WaitForChild("GeneratorMarker")
	if not marker:IsA("BasePart") then
		error("[CraftingUIController] Workspace.GameMap.GeneratorMarker must be a BasePart", 2)
	end
	generatorMarker = marker

	resolveUI(playerGui)
	legacyReady = true
	applyTouchLayout()
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(applyTouchLayout)
	local sound = SoundService:FindFirstChild(UI_CONFIG.OPEN_SOUND_NAME)
	if sound and sound:IsA("Sound") then
		hologramSound = sound
	else
		warn(`[CraftingUIController] SoundService.{UI_CONFIG.OPEN_SOUND_NAME} must be a Sound`)
	end
	resourceGui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if resourceGui.Enabled then
			materialInventoryScroller.CanvasPosition = Vector2.zero
			playOpeningAnimation()
		else
			cancelOpeningAnimation(true)
			depopulateRecipeCards()
		end
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
		if LOCAL_PLAYER:GetAttribute("ReducedHudMotion") == true then
			local cardsWerePopulated = recipeCardsPopulated
			cancelOpeningAnimation(false)
			if resourceGui.Enabled and not cardsWerePopulated then
				depopulateRecipeCards()
				finishOpeningAnimation(openingRevision)
			end
		end
	end)
	previewFolder.ChildAdded:Connect(function(child)
		task.defer(refreshPreviewAsset, child.Name)
	end)
	for _, category in categories do
		bindCategory(category)
	end
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		makeCard(recipe)
		local stockAttribute = CraftingCatalog.GetStockRemainingAttributeName(recipe.id)
		assert(stockAttribute)
		LOCAL_PLAYER:GetAttributeChangedSignal(stockAttribute):Connect(renderAll)
	end
	bindCraftButton()
	Packets.CraftingResult.listen(handleCraftingResult)

	for _, material in CraftingCatalog.GetFabricatorMaterials() do
		local attributeName = CraftingCatalog.GetMaterialAttributeName(material.id)
		assert(attributeName ~= nil)
		local discoveryAttribute = CONFIG.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. material.id
		local function onMaterialChanged()
			if getMaterialCount(material.id) > 0 then
				LOCAL_PLAYER:SetAttribute(discoveryAttribute, true)
			end
			renderAll()
		end
		LOCAL_PLAYER:GetAttributeChangedSignal(attributeName):Connect(onMaterialChanged)
		LOCAL_PLAYER:GetAttributeChangedSignal(discoveryAttribute):Connect(renderAll)
		onMaterialChanged()
	end
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		LOCAL_PLAYER:GetAttributeChangedSignal(`HotbarSlot{slot}ItemType`):Connect(renderAll)
	end
	LOCAL_PLAYER:GetAttributeChangedSignal(UpgradeCatalog.GetOxygenTierAttributeName()):Connect(renderAll)
	LOCAL_PLAYER:GetAttributeChangedSignal(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME):Connect(function()
		selectedCategoryLevel = 0
		selectedRecipeId = nil
		if not openingInProgress then
			cancelOpeningAnimation(false)
		end
		-- Keep the same cached cards and cancellation revision used by the authored hologram reveal.
		depopulateRecipeCards()
		renderAll()
		if resourceGui.Enabled and not openingInProgress then
			populateRecipeCards(openingRevision, LOCAL_PLAYER:GetAttribute("ReducedHudMotion") ~= true)
		end
	end)
	for _, attribute in
		{
			GameConfig.BRACELET_ONBOARDING.RESERVED_COAL_ATTRIBUTE_NAME,
			GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME,
		}
	do
		Workspace:GetAttributeChangedSignal(attribute):Connect(renderAll)
	end
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.ACTIVE_ATTRIBUTE_NAME):Connect(function()
		if LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true then
			selectedCategoryLevel = 0
			selectedRecipeId = nil
			materialGrid.CanvasPosition = Vector2.zero
			task.defer(function()
				if
					LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true
					and resourceGui.Enabled
					and not openingInProgress
					and recipeCardPopulationRevision == nil
					and not recipeCardsPopulated
				then
					playOpeningAnimation()
				end
			end)
		else
			craftRequestPending = false
			cancelOpeningAnimation(true)
			depopulateRecipeCards()
		end
		renderAll()
	end)
	generatorMarker:GetAttributeChangedSignal("Level"):Connect(renderAll)
	materialGrid:GetPropertyChangedSignal("CanvasPosition"):Connect(updateCapacityTrack)
	materialGrid:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(updateCapacityTrack)
	materialGrid:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCapacityTrack)

	renderAll()
	if resourceGui.Enabled then
		task.defer(playOpeningAnimation)
	end
end

local function outputSlotOccupied(): boolean
	for _, item in CollectionService:GetTagged("WorldItem") do
		if item:IsDescendantOf(Workspace) and item:GetAttribute(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME) == true then
			return true
		end
	end
	return false
end

local function menuState(recipe: RecipeDefinition, materials: { [string]: number }): FabricatorMenuRules.CraftState
	return FabricatorMenuRules.GetCraftState({
		recipe = recipe,
		materials = materials,
		shieldLevel = getGeneratorLevel(),
		remainingStock = getStockRemaining(recipe),
		prerequisiteMet = CraftingUIController._isUpgradePrerequisiteMet(recipe),
		coalReserved = isCoalReserved(recipe),
		requestInFlight = craftRequestPending,
		outputSlotOccupied = outputSlotOccupied(),
	})
end

local function menuMaterials(): ({ [string]: number }, { [string]: boolean })
	local materials, discovered = {}, {}
	for _, material in CraftingCatalog.GetFabricatorMaterials() do
		materials[material.id] = getMaterialCount(material.id)
		discovered[material.id] = LOCAL_PLAYER:GetAttribute(CONFIG.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. material.id)
			== true
	end
	return materials, discovered
end

local function menuSessionVisible(): boolean
	return LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true
		and LOCAL_PLAYER:GetAttribute(CONFIG.PRESENTATION_ATTRIBUTE_NAME) == true
		and LOCAL_PLAYER:GetAttribute(CONFIG.OUTPUT_INTERACTION_ATTRIBUTE_NAME) ~= true
end

renderMenu = function(): ()
	local view = menuView
	if view == nil then
		return
	end
	local materials, discovered = menuMaterials()
	local groups, errors = FabricatorMenuRules.BuildList(
		CraftingCatalog.GetOrderedRecipes(),
		CONFIG.MENU.CATEGORIES,
		function(recipe: RecipeDefinition): FabricatorMenuRules.CraftState
			-- In-flight / occupied apply to the action, not the persistent list
			-- order and marks, which still describe the individual recipe.
			local state = FabricatorMenuRules.GetCraftState({
				recipe = recipe,
				materials = materials,
				shieldLevel = getGeneratorLevel(),
				remainingStock = getStockRemaining(recipe),
				prerequisiteMet = CraftingUIController._isUpgradePrerequisiteMet(recipe),
				coalReserved = isCoalReserved(recipe),
				requestInFlight = false,
				outputSlotOccupied = false,
			})
			return state
		end,
		{ braceletAcquired = LOCAL_PLAYER:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) == true },
		menuFilter
	)
	assert(#errors == 0, table.concat(errors, "\n"))
	selectedRecipeId = FabricatorMenuRules.ResolveSelection(groups, selectedRecipeId)
	local recipe = if selectedRecipeId then CraftingCatalog.GetRecipe(selectedRecipeId) else nil
	view:Render({
		filter = menuFilter,
		groups = groups,
		selectedRecipeId = selectedRecipeId,
		craftState = if recipe then menuState(recipe, materials) else nil,
		materials = if recipe then FabricatorMenuRules.BuildMaterialRows(recipe, materials, discovered) else {},
	})
	if recipe and menuSessionVisible() then
		CraftingFlowController.SetSelectedRecipe(recipe.id, not isRecipeUnlocked(recipe))
	else
		CraftingFlowController.ClearPreview()
	end
end

local function requestMenuCraft(): ()
	if not menuSessionVisible() or craftRequestPending or os.clock() < nextCraftRequestAt then
		return
	end
	local recipe = if selectedRecipeId then CraftingCatalog.GetRecipe(selectedRecipeId) else nil
	if recipe == nil or not isRecipeVisible(recipe) then
		return
	end
	local materials = menuMaterials()
	local state = menuState(recipe, materials)
	if state.state ~= "Ready" then
		if state.notification then
			CraftingFlowController.ShowNotification(state.notification, false)
		end
		renderAll()
		if menuView then
			menuView:Reject()
		end
		return
	end
	CraftingFlowController.PlayHologramClick()
	craftRequestPending = true
	nextCraftRequestAt = os.clock() + CONFIG.CRAFT_REQUEST_COOLDOWN_SECONDS
	renderAll()
	Packets.CraftingRequest.send({ recipeId = recipe.id })
end

local function initMenu(layout: FabricatorMenuLayout.Layout): ()
	local gui = layout.gui
	local alive = true
	local menuConnections: { [RBXScriptConnection]: boolean } = {}
	local function cleanup(): ()
		if not alive then
			return
		end
		alive = false
		for connection in menuConnections do
			connection:Disconnect()
		end
		table.clear(menuConnections)
		menuCleanup = nil
	end
	menuCleanup = cleanup
	local function connect(signal: RBXScriptSignal, callback: (...any) -> ()): RBXScriptConnection
		local connection = signal:Connect(function(...: any): ()
			if alive then
				callback(...)
			end
		end)
		menuConnections[connection] = true
		return connection
	end
	local gameMap = Workspace:WaitForChild(CONFIG.GAME_MAP_NAME)
	generatorMarker = gameMap:WaitForChild("GeneratorMarker") :: BasePart
	assert(generatorMarker:IsA("BasePart"), "GameMap.GeneratorMarker must be a BasePart")
	local exiting, wasVisible = false, false
	local view = FabricatorMenuView.new(layout, {
		filter = function(id: string): ()
			if not menuSessionVisible() or exiting then
				return
			end
			menuFilter = id
			CraftingFlowController.PlayHologramClick()
			renderAll()
		end,
		selectRecipe = function(id: string): ()
			if not menuSessionVisible() or exiting then
				return
			end
			if selectedRecipeId ~= id then
				CraftingFlowController.PlayHologramClick()
			end
			selectedRecipeId = id
			renderAll()
		end,
		craft = requestMenuCraft,
		back = function(): ()
			if exiting or not menuSessionVisible() then
				return
			end
			exiting = true
			CraftingFlowController.PlayHologramClick()
			CraftingFlowController.ClearPreview()
			if menuView then
				menuView:SetVisible(false)
			end
			Packets.CraftingSessionRequest.send({ action = Network.CraftingAction.Exit })
		end,
		reject = function(message: string): ()
			CraftingFlowController.PlayHologramClick()
			CraftingFlowController.ShowNotification(message, false)
		end,
	})
	menuView = view
	gui.Enabled = false
	local function syncSession(): ()
		if not alive then
			return
		end
		local active = LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true
		if not active then
			craftRequestPending = false
			exiting = false
		end
		local visible = menuSessionVisible() and not exiting
		if visible and not wasVisible then
			local sound = SoundService:FindFirstChild(UI_CONFIG.OPEN_SOUND_NAME)
			if sound and sound:IsA("Sound") then
				sound:Play()
			end
		end
		wasVisible = visible
		renderAll()
		view:SetVisible(visible)
	end
	for _, attribute in
		{ CONFIG.ACTIVE_ATTRIBUTE_NAME, CONFIG.PRESENTATION_ATTRIBUTE_NAME, CONFIG.OUTPUT_INTERACTION_ATTRIBUTE_NAME }
	do
		connect(LOCAL_PLAYER:GetAttributeChangedSignal(attribute), function()
			task.defer(syncSession)
		end)
	end
	Packets.CraftingResult.listen(function(data: CraftingResultData): ()
		if alive then
			handleCraftingResult(data)
		end
	end)
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		local stockAttribute = assert(CraftingCatalog.GetStockRemainingAttributeName(recipe.id))
		connect(LOCAL_PLAYER:GetAttributeChangedSignal(stockAttribute), renderAll)
	end
	for _, material in CraftingCatalog.GetFabricatorMaterials() do
		local attributeName = assert(CraftingCatalog.GetMaterialAttributeName(material.id))
		local discoveryAttribute = CONFIG.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. material.id
		local function onMaterialChanged(): ()
			if getMaterialCount(material.id) > 0 then
				LOCAL_PLAYER:SetAttribute(discoveryAttribute, true)
			end
			renderAll()
		end
		connect(LOCAL_PLAYER:GetAttributeChangedSignal(attributeName), onMaterialChanged)
		connect(LOCAL_PLAYER:GetAttributeChangedSignal(discoveryAttribute), renderAll)
		onMaterialChanged()
	end
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		connect(LOCAL_PLAYER:GetAttributeChangedSignal(`HotbarSlot{slot}ItemType`), renderAll)
	end
	connect(LOCAL_PLAYER:GetAttributeChangedSignal(UpgradeCatalog.GetOxygenTierAttributeName()), renderAll)
	connect(LOCAL_PLAYER:GetAttributeChangedSignal(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME), renderAll)
	for _, attribute in
		{
			GameConfig.BRACELET_ONBOARDING.RESERVED_COAL_ATTRIBUTE_NAME,
			GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME,
		}
	do
		connect(Workspace:GetAttributeChangedSignal(attribute), renderAll)
	end
	connect(generatorMarker:GetAttributeChangedSignal("Level"), renderAll)
	local outputConnections: { [Instance]: { RBXScriptConnection } } = {}
	local function unwatch(item: Instance): ()
		local connections = outputConnections[item]
		if connections then
			for _, connection in connections do
				menuConnections[connection] = nil
				connection:Disconnect()
			end
			outputConnections[item] = nil
		end
		renderAll()
	end
	local function watch(item: Instance): ()
		if outputConnections[item] then
			return
		end
		outputConnections[item] = {
			connect(item:GetAttributeChangedSignal(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME), renderAll),
			connect(item.AncestryChanged, function()
				if not item:IsDescendantOf(Workspace) then
					unwatch(item)
				else
					renderAll()
				end
			end),
		}
		renderAll()
	end
	connect(CollectionService:GetInstanceAddedSignal("WorldItem"), watch)
	connect(CollectionService:GetInstanceRemovedSignal("WorldItem"), unwatch)
	for _, item in CollectionService:GetTagged("WorldItem") do
		watch(item)
	end
	connect(gui.Destroying, function()
		cleanup()
		view:Destroy()
		menuView = nil
		CraftingFlowController.ClearPreview()
		if LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true then
			Packets.CraftingSessionRequest.send({ action = Network.CraftingAction.Exit })
		end
	end)
	syncSession()
end

-- Build the approved screen locally; only builder failure may select the legacy surface.
function CraftingUIController.Init(): ()
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui") :: PlayerGui
	local built: FabricatorMenuLayout.Layout? = nil
	local ok, failure = pcall(function(): boolean
		local layout = FabricatorMenuLayout.new(playerGui, CONFIG.MENU)
		built = layout
		initMenu(layout)
		return true
	end)
	if ok then
		return
	end
	if menuCleanup then
		menuCleanup()
	end
	if menuView then
		menuView:Destroy()
		menuView = nil
	end
	if built then
		built.Destroy()
	end
	-- A stale class-shop clone must not shadow the hologram in the camera resolver.
	for _, child in playerGui:GetChildren() do
		if child.Name == CONFIG.MENU.SCREEN_GUI_NAME and child:IsA("ScreenGui") then
			child:Destroy()
		end
	end
	warn(`[CraftingUIController] FabricatorUI build/bind failed: {failure}; using hologram fallback when available`)
	local hologram = playerGui:FindFirstChild(CONFIG.RESOURCE_UI_NAME, true)
	if hologram and hologram:IsA("SurfaceGui") then
		initHologram()
		return
	end
	local function closeMissingSession(): ()
		if LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true then
			CraftingFlowController.ClearPreview()
			Packets.CraftingSessionRequest.send({ action = Network.CraftingAction.Exit })
		end
	end
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.ACTIVE_ATTRIBUTE_NAME):Connect(closeMissingSession)
	closeMissingSession()
end

return CraftingUIController
