--!strict

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local DropHintRules = require(ReplicatedStorage.Shared.Modules.DropHintRules)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local ItemDisplayName = require(ReplicatedStorage.Shared.Modules.ItemDisplayName)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local WorldItemInfoRules = require(ReplicatedStorage.Shared.Modules.WorldItemInfoRules)
local WorldItemReleaseRules = require(ReplicatedStorage.Shared.Modules.WorldItemReleaseRules)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local MiningPresentationController = require(script.Parent.MiningPresentationController)
local ItemInfoOverlay = require(script.Parent.Parent.UI.ItemInfoOverlay)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local TouchActionPresentation = require(ReplicatedStorage.Shared.UI.TouchActionPresentation)

type DragStateData = {
	accepted: boolean,
	item: Instance?,
	revision: number,
	reason: number,
	position: Vector3?,
}

type IntakeAppearance = {
	part: BasePart,
	color: Color3,
	transparency: number,
}

type ScreenDragData = {
	depth: number,
	hitOffset: Vector3,
	rotation: CFrame,
	initialPosition: Vector3,
	cameraOffset: Vector3,
}

type ReleasePresentation = {
	item: BasePart,
	-- A local copy that draws the predicted fall while the real item is hidden here; nothing
	-- is written to the real item, so Roblox keeps showing the server's copy of it exactly.
	standIn: Instance,
	realParts: { BasePart },
	standInParts: { BasePart },
	hiddenParts: { [BasePart]: number },
	hiddenDecals: { [Decal]: number },
	hiddenEffects: { [Instance]: boolean },
	-- Handle centre to the item's lowest point, so the prediction lands on that point.
	support: number,
	position: Vector3,
	velocity: Vector3,
	elapsed: number,
	grounded: boolean,
	acknowledgedAt: number?,
	lastServerPosition: Vector3,
	-- Last time the real item moved faster than rest speed; nil until it has moved at all.
	lastFastAt: number?,
	blendOffset: Vector3?,
	blendElapsed: number,
}

type ItemHighlightMode = "Hover" | "Drag"

type MiningAim = {
	target: Instance,
	position: Vector3,
	normal: Vector3,
}

type ResourceDefinition = {
	uiColor: Color3,
	pickupItemTypes: {
		Fragment: string,
		Chunk: string,
	},
	fuelValues: {
		Fragment: number,
		Chunk: number,
	},
}

type WorldItemPresentationDefinition = {
	displayName: string?,
	color: Color3?,
}

type TargetIndicatorPresentation = {
	text: string,
	color: Color3,
}

type PrimaryToolAction = {
	label: string,
	ready: boolean,
}

type TargetIndicatorSourceKind = "Ore" | "WorldItem"

local WORLD_ITEM_TAG = "WorldItem"
local WORLD_ITEM_ROOT_TAG = "WorldItemRoot"
local WORLD_ITEM_HANDLE_REFERENCE_NAME = "WorldItemHandle"
local CARRYABLE_ASTRONAUT_TAG = "CarryableAstronaut"
local ORE_NODE_TAG = "OreNode"
local GAME_HUD_NAME = GameConfig.CRAFTING.GAME_HUD_NAME
local FUEL_INTAKE_CONFIG = GameConfig.GENERATOR.FUEL_INTAKE
local FUEL_INTAKE_NAME = FUEL_INTAKE_CONFIG.NAME
local GRINDER_VISUAL_HITBOX_NAME = GameConfig.CRAFTING.GRINDER.VISUAL_HITBOX_NAME
local CUTSCENE_LOCAL_ACTIVE_ATTRIBUTE_NAME = GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME
local CONTEXT_KEY_CODE = GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE
local ITEM_INFO_CONFIG = GameConfig.WORLD_ITEMS.INFO
-- Preserve the authored MineButton instance as the single contextual mobile action slot.
local INTERACT_BUTTON_NAME = "MineButton"
local VECTOR_EPSILON = 1e-4
local MINING_SEQUENCE_MODULUS = 65536
local RECHARGE_SEQUENCE_MODULUS = 65536
local HOVER_UPDATE_INTERVAL = 1 / GameConfig.WORLD_ITEMS.DESKTOP_HOVER_UPDATE_HZ
local MINING_TARGET_UPDATE_INTERVAL = 1 / GameConfig.MINING.TARGET_UPDATE_HZ
local INTAKE_ACTIVE_COLOR = FUEL_INTAKE_CONFIG.ACTIVE_COLOR
local INTAKE_ACTIVE_TRANSPARENCY = FUEL_INTAKE_CONFIG.ACTIVE_TRANSPARENCY
local RESOURCE_PICKUP_FUEL_VALUES: { [string]: number } = {}
local RESOURCE_TARGET_PRESENTATIONS: { [string]: TargetIndicatorPresentation } = {}
local RESOURCE_PICKUP_TARGET_PRESENTATIONS: { [string]: TargetIndicatorPresentation } = {}
local RESOURCE_DEFINITIONS: { [string]: ResourceDefinition } = GameConfig.MINING.RESOURCES :: any
local RELEASE_MOTION_CONFIG: WorldItemReleaseRules.Config = table.freeze({
	minSampleSeconds = GameConfig.WORLD_ITEMS.THROW_MIN_SAMPLE_SECONDS,
	maxSampleSeconds = GameConfig.WORLD_ITEMS.THROW_MAX_SAMPLE_SECONDS,
	response = GameConfig.WORLD_ITEMS.THROW_VELOCITY_RESPONSE,
	maxSpeed = GameConfig.WORLD_ITEMS.THROW_MAX_SPEED_STUDS_PER_SECOND,
	minReleaseSpeed = GameConfig.WORLD_ITEMS.THROW_MIN_SPEED_STUDS_PER_SECOND,
})
local RELEASE_HANDOFF_CONFIG: WorldItemReleaseRules.HandoffConfig = table.freeze({
	minSeconds = GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_HANDOFF_SECONDS,
	catchUpStuds = GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_CATCH_UP_STUDS,
	settleSeconds = GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_SETTLE_SECONDS,
	stillSeconds = GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_STILL_SECONDS,
	stillAnyHeightSeconds = GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_STILL_ANY_HEIGHT_SECONDS,
})
assert(
	WorldItemReleaseRules.IsHandoffConfigValid(RELEASE_HANDOFF_CONFIG)
		and GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_REST_SPEED_STUDS_PER_SECOND >= 0,
	"[InteractionController] Invalid WORLD_ITEMS release prediction handoff config"
)

for materialName, definition in RESOURCE_DEFINITIONS do
	RESOURCE_PICKUP_FUEL_VALUES[definition.pickupItemTypes.Fragment] = definition.fuelValues.Fragment
	RESOURCE_PICKUP_FUEL_VALUES[definition.pickupItemTypes.Chunk] = definition.fuelValues.Chunk
	local materialDisplayName = string.upper(materialName)
	RESOURCE_TARGET_PRESENTATIONS[materialName] = {
		text = materialDisplayName,
		color = definition.uiColor,
	}
	-- The grinder yield suffix tells a Chunk from a Fragment when the models look alike.
	RESOURCE_PICKUP_TARGET_PRESENTATIONS[definition.pickupItemTypes.Fragment] = {
		text = WorldItemInfoRules.FormatResourcePickupLabel(
			definition.pickupItemTypes.Fragment,
			`{materialDisplayName} FRAGMENT`
		),
		color = definition.uiColor,
	}
	RESOURCE_PICKUP_TARGET_PRESENTATIONS[definition.pickupItemTypes.Chunk] = {
		text = WorldItemInfoRules.FormatResourcePickupLabel(
			definition.pickupItemTypes.Chunk,
			`{materialDisplayName} CHUNK`
		),
		color = definition.uiColor,
	}
end

local DROP_BUTTON_NAMES = { "DropButton", "Drop" }
local STORE_BUTTON_NAMES = { "StoreButton", "Store" }
local DROP_LAST_BUTTON_NAMES = { "DropLastButton", "DropLast" }
local EAT_BUTTON_NAMES = { "EatButton", "Eat" }

local Packets = Network.Packets
local WorldItemAction = Network.WorldItemAction
local SackAction = Network.SackAction
local ConsumableAction = Network.ConsumableAction
local localPlayer = Players.LocalPlayer
local localPlayerGui: PlayerGui? = nil

local InteractionController = {
	Priority = 30,
	_pickupRaycastFilter = {} :: { Instance },
	-- A table field, like the helpers below: this file's top level is at Luau's 200-local limit.
	_fieldItemRules = require(ReplicatedStorage.Shared.Modules.FieldItemRules),
}

-- Flare, Med Gel and Scanner: Used like the battery, through the world-item Use request.
function InteractionController._getFieldItemKind(item: BasePart?): string?
	return if item ~= nil then InteractionController._fieldItemRules.GetKind(item:GetAttribute("ItemType")) else nil
end

function InteractionController._isFieldItem(item: BasePart?): boolean
	return InteractionController._getFieldItemKind(item) ~= nil
end

-- A field item at your feet that Use works on without picking it up (not the Flare: it is thrown
-- from the hand, so it is carried first).
function InteractionController._isGroundFieldItem(item: BasePart?): boolean
	return item ~= nil and InteractionController._fieldItemRules.IsUsableFromGround(item:GetAttribute("ItemType"))
end

local interactionRaycastParams = RaycastParams.new()
interactionRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
interactionRaycastParams.IgnoreWater = false
local pickupRaycastParams = RaycastParams.new()
pickupRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
pickupRaycastParams.IgnoreWater = false
local dragRaycastParams = RaycastParams.new()
dragRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
dragRaycastParams.IgnoreWater = false
-- Carry prediction must match server collision, while pickup rays still query decoration.
dragRaycastParams.RespectCanCollide = true
local releaseRaycastParams = RaycastParams.new()
releaseRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
releaseRaycastParams.IgnoreWater = false
releaseRaycastParams.RespectCanCollide = true
local intakeOverlapParams = OverlapParams.new()
intakeOverlapParams.FilterType = Enum.RaycastFilterType.Include
local intakeOverlapFilter: { Instance } = {}

local activeDraggedItem: BasePart? = nil
local activeRevision = 0
local dragUsesTouch = false
local endingDrag = false
local pendingDraggedItem: BasePart? = nil
local pendingDragUsesTouch = false
local pendingReleaseRequested = false
local draggedFuelAtIntake = false
local primaryMouseHeld = false
local pendingScreenDragData: ScreenDragData? = nil
local activeScreenDragData: ScreenDragData? = nil
local screenPresentedPosition: Vector3? = nil
local screenRenderConnection: RBXScriptConnection? = nil
local localDragMotionState: WorldItemReleaseRules.State? = nil
local ReleasePresentationController: {
	presentation: ReleasePresentation?,
	connection: RBXScriptConnection?,
	Clear: () -> (),
	ClearFor: (BasePart?) -> (),
	Begin: (BasePart, Vector3, CFrame, Vector3) -> (),
	Acknowledge: () -> (),
} =
	{
		presentation = nil,
		connection = nil,
		Clear = function() end,
		ClearFor = function() end,
		Begin = function() end,
		Acknowledge = function() end,
	}
local hoveredWorldItem: BasePart? = nil
local hoverSuppressedItem: BasePart? = nil
local hoverSuppressedUntil = -math.huge
local hoverElapsed = 0
local itemInfoOverlay: ItemInfoOverlay.Handle? = nil
local itemInfoTouchSuppressUntil = -math.huge
-- Presentation only: the eat cue waits for Hunger to rise soon after this request.
local lastEatRequestedAt = -math.huge

local rightMousePending = false
local rightMouseStartedAt = 0
local rightMouseMovement = 0

local cachedAnimator: Animator? = nil
local cachedSwingTrack: AnimationTrack? = nil
local nextPickaxeSwingAt = -math.huge
local preparePickaxeStrike: (() -> (() -> ())?)? = nil
local swingRevision = 0
local miningRequestSequence = 0
local rechargeRequestSequence = 0
local currentMiningAim: MiningAim? = nil
local interactionIndicatorSource: Instance? = nil
local interactionIndicatorSourceKind: TargetIndicatorSourceKind? = nil
local miningTargetElapsed = 0
local miningHeld = false
local miningBuffered = false
local miningWakeRevision = 0
local miningWakeScheduled = false
local warnedAnimationFallback = false

local dropButton: GuiButton? = nil
local storeButton: GuiButton? = nil
local dropLastButton: GuiButton? = nil
local eatButton: GuiButton? = nil
local mineButton: GuiButton? = nil
local primaryToolActions: { [string]: PrimaryToolAction } = {}
local intakeAppearance: IntakeAppearance? = nil
local grinderVisualHitboxAppearance: IntakeAppearance? = nil
local updateMobileControls: () -> ()

local dragUpdatePayload = {
	revision = 0,
	position = Vector3.zero,
}
local storeRequestPayload = {
	action = SackAction.StoreDragged,
	item = nil,
}
local dropLastRequestPayload = {
	action = SackAction.DropLast,
	item = nil,
}

local swingAnimation = Instance.new("Animation")
swingAnimation.Name = "PickaxeSwing"
swingAnimation.AnimationId = assert(
	PlayerAnimationConfig.Resolve("PickaxeSwing"),
	"[InteractionController] PickaxeSwing must resolve to an animation ID"
)

local interactionPresentationFolder = Instance.new("Folder")
interactionPresentationFolder.Name = "LocalInteractionPresentation"
interactionPresentationFolder.Parent = Workspace

local itemHighlight = Instance.new("Highlight")
itemHighlight.Enabled = false
itemHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
itemHighlight.Parent = interactionPresentationFolder
local dragStateChanged = Instance.new("BindableEvent")
local primaryToolTap = Instance.new("BindableEvent")
-- The touch Drop Item button shares the "Above" slot with Sprint, which hides while it shows.
local touchDropShownChanged = Instance.new("BindableEvent")
local touchDropShown = false
-- Tool controllers that take a touch hold on the primary button; the first to return true owns it.
local primaryToolHoldHandlers: { (InputObject) -> boolean } = {}
local primaryToolButton: GuiButton? = nil

local function isCraftingOutputInteractionActive(): boolean
	return localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
end

function InteractionController._canUseWorldActions(item: BasePart?): boolean
	local starterPickaxe = item ~= nil
		and item:GetAttribute(GameConfig.RUN_OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME) == true
		and item:GetAttribute("LoadoutItemType") == UpgradeCatalog.GetStartingPickaxeItemType()
		and localPlayer:GetAttribute(GameConfig.RUN_OPENING.PICKAXES.CLAIMED_ATTRIBUTE_NAME) ~= true
	return RunOpeningRules.CanPerformAction(
		Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
		if starterPickaxe then "StarterPickaxe" else nil
	)
end

local function isReservedCraftedOutput(item: BasePart?): boolean
	return item ~= nil
		and item:GetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME) == true
		and item:GetAttribute(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME)
			== localPlayer.UserId
end

local function findTaggedAncestor(instance: Instance, tagName: string): Instance?
	local current: Instance? = instance
	while current and current ~= Workspace do
		if CollectionService:HasTag(current, tagName) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function getCarryableRoot(item: BasePart): Instance
	local worldItemRoot = findTaggedAncestor(item, WORLD_ITEM_ROOT_TAG)
	if worldItemRoot then
		return worldItemRoot
	end
	local astronaut = findTaggedAncestor(item, CARRYABLE_ASTRONAUT_TAG)
	return astronaut or item
end

local function resolveWorldItemHandle(target: Instance): BasePart?
	if target:IsA("BasePart") and CollectionService:HasTag(target, WORLD_ITEM_TAG) then
		return target
	end
	local worldItemRoot = findTaggedAncestor(target, WORLD_ITEM_ROOT_TAG)
	if worldItemRoot then
		local reference = worldItemRoot:FindFirstChild(WORLD_ITEM_HANDLE_REFERENCE_NAME)
		local linkedHandle = if reference and reference:IsA("ObjectValue") then reference.Value else nil
		if linkedHandle and linkedHandle:IsA("BasePart") and CollectionService:HasTag(linkedHandle, WORLD_ITEM_TAG) then
			return linkedHandle
		end
	end
	local astronaut = findTaggedAncestor(target, CARRYABLE_ASTRONAUT_TAG)
	if astronaut and astronaut:IsA("Model") then
		local handle = astronaut:FindFirstChild(GameConfig.RESCUE.INTERACTION_ROOT_NAME)
		if handle and handle:IsA("BasePart") and CollectionService:HasTag(handle, WORLD_ITEM_TAG) then
			return handle
		end
	end
	return nil
end

local function getRootPart(): BasePart?
	local character = localPlayer.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function getAimViewportPosition(): Vector2
	local visorAimPosition = HelmetVisorHUDController.GetAimViewportPosition()
	if visorAimPosition then
		return visorAimPosition
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local camera = Workspace.CurrentCamera
		if camera then
			return camera.ViewportSize / 2
		end
	end
	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

function InteractionController._humanizeIdentifier(identifier: string): string
	return ItemDisplayName.Humanize(identifier)
end

function InteractionController._getWorldItemTargetPresentation(item: BasePart): (string?, Color3?)
	local itemTypeAttribute = item:GetAttribute("ItemType")
	local itemType = if type(itemTypeAttribute) == "string" then itemTypeAttribute else ""
	local resourcePresentation = RESOURCE_PICKUP_TARGET_PRESENTATIONS[itemType]
	if resourcePresentation then
		return resourcePresentation.text, resourcePresentation.color
	end

	local color = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_OUTLINE_COLOR
	local storedKind = item:GetAttribute("StoredKind")
	if storedKind == "Astronaut" then
		return "ASTRONAUT", color
	elseif storedKind == "EnemyCorpse" then
		local root = getCarryableRoot(item)
		local enemyDisplayName = root:GetAttribute("EnemyDisplayName")
		local displayName = if type(enemyDisplayName) == "string" and enemyDisplayName ~= ""
			then enemyDisplayName
			else InteractionController._humanizeIdentifier(itemType)
		local corpseDisplayName = if displayName ~= "" then `{displayName} CORPSE` else "ALIEN CORPSE"
		return corpseDisplayName, color
	end

	if itemType ~= "" then
		local definition: WorldItemPresentationDefinition? = (GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[itemType]
		local displayName = if definition
				and type(definition.displayName) == "string"
				and definition.displayName ~= ""
			then definition.displayName
			else InteractionController._humanizeIdentifier(itemType)
		local configuredColor = if definition and typeof(definition.color) == "Color3" then definition.color else color
		local rechargeDefinition = RangedWeaponCatalog.GetRechargeItem(itemType)
		if rechargeDefinition then
			return `{displayName} // +{rechargeDefinition.chargeRestore} RIFLE CHARGE`, configuredColor
		end
		return displayName, configuredColor
	end
	local loadoutItemType = item:GetAttribute("LoadoutItemType")
	if type(loadoutItemType) == "string" and loadoutItemType ~= "" then
		return InteractionController._humanizeIdentifier(loadoutItemType), color
	end
	if type(storedKind) == "string" and storedKind ~= "" then
		return InteractionController._humanizeIdentifier(storedKind), color
	end
	return nil, nil
end

function InteractionController._getWorldItemDescription(item: BasePart): string
	local itemTypeAttribute = item:GetAttribute("ItemType")
	local loadoutItemTypeAttribute = item:GetAttribute("LoadoutItemType")
	local storedKindAttribute = item:GetAttribute("StoredKind")
	return WorldItemInfoRules.ResolveDescription({
		itemType = if type(itemTypeAttribute) == "string" then itemTypeAttribute else nil,
		loadoutItemType = if type(loadoutItemTypeAttribute) == "string" then loadoutItemTypeAttribute else nil,
		storedKind = if type(storedKindAttribute) == "string" then storedKindAttribute else nil,
	})
end

function InteractionController._updateItemInfoPresentation()
	local overlay = itemInfoOverlay
	local item = hoveredWorldItem
	if overlay == nil then
		return
	end
	if item == nil or not item:IsDescendantOf(Workspace) then
		overlay.SetTarget(nil, nil)
		return
	end
	local title = InteractionController._getWorldItemTargetPresentation(item)
	overlay.SetTarget(title, if title ~= nil then InteractionController._getWorldItemDescription(item) else nil)
end

local function getOreTargetPresentation(target: Instance): (string?, Color3?)
	local oreTypeAttribute = target:GetAttribute("OreType")
	if type(oreTypeAttribute) ~= "string" or oreTypeAttribute == "" then
		return nil, nil
	end
	local resourcePresentation = RESOURCE_TARGET_PRESENTATIONS[oreTypeAttribute]
	if resourcePresentation then
		return resourcePresentation.text, resourcePresentation.color
	end
	return InteractionController._humanizeIdentifier(oreTypeAttribute), GameConfig.MINING.PRESENTATION.TARGET_COLOR
end

local refreshInteractionAction: () -> ()

local function updateInteractionTargetIndicator()
	refreshInteractionAction()
	-- A directly hovered or dragged item should not be mislabeled by ore aim assist behind it.
	local item = activeDraggedItem or pendingDraggedItem or hoveredWorldItem
	if item and item:IsDescendantOf(Workspace) then
		if interactionIndicatorSource == item and interactionIndicatorSourceKind == "WorldItem" then
			return
		end
		local text, color = InteractionController._getWorldItemTargetPresentation(item)
		interactionIndicatorSource = if text then item else nil
		interactionIndicatorSourceKind = if text then "WorldItem" else nil
		HelmetVisorHUDController.SetInteractionTarget(text, color)
		return
	end

	local aim = currentMiningAim
	local target = if aim then aim.target else nil
	if target and target:IsDescendantOf(Workspace) then
		if interactionIndicatorSource == target and interactionIndicatorSourceKind == "Ore" then
			return
		end
		local text, color = getOreTargetPresentation(target)
		interactionIndicatorSource = if text then target else nil
		interactionIndicatorSourceKind = if text then "Ore" else nil
		HelmetVisorHUDController.SetInteractionTarget(text, color)
		return
	end

	if interactionIndicatorSource ~= nil or interactionIndicatorSourceKind ~= nil then
		interactionIndicatorSource = nil
		interactionIndicatorSourceKind = nil
		HelmetVisorHUDController.SetInteractionTarget(nil, nil)
	end
end

local function refreshRaycastFilter(): ()
	local excluded: { Instance } = {}
	local character = localPlayer.Character
	if character then
		table.insert(excluded, character)
	end
	if activeDraggedItem then
		table.insert(excluded, getCarryableRoot(activeDraggedItem))
	end
	interactionRaycastParams.FilterDescendantsInstances = excluded
	dragRaycastParams.FilterDescendantsInstances = excluded
	-- Machine artwork and support colliders must not hide items on their trays.
	-- Only selection rays skip them; mining and physical carry/release keep walls.
	local pickupExcluded = InteractionController._pickupRaycastFilter
	table.clear(pickupExcluded)
	for _, instance in excluded do
		table.insert(pickupExcluded, instance)
	end
	local map = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	local area = if map then map:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	if area then
		for _, name in
			{
				GameConfig.CRAFTING.FABRICATOR_NAME,
				GameConfig.CRAFTING.GRINDER.MODEL_NAME,
			}
		do
			local machine = area:FindFirstChild(name)
			if machine then
				table.insert(pickupExcluded, machine)
			end
		end
	end
	pickupRaycastParams.FilterDescendantsInstances = pickupExcluded
end

InteractionController._selectionFilterRefreshQueued = false
function InteractionController._queueSelectionFilterRefresh(instance: Instance)
	if
		InteractionController._selectionFilterRefreshQueued
		or not (
			instance.Name == GameConfig.CRAFTING.GAME_MAP_NAME
			or instance.Name == GameConfig.CRAFTING.CRAFT_AREA_NAME
			or instance.Name == GameConfig.CRAFTING.FABRICATOR_NAME
			or instance.Name == GameConfig.CRAFTING.GRINDER.MODEL_NAME
		)
	then
		return
	end
	InteractionController._selectionFilterRefreshQueued = true
	task.defer(function()
		InteractionController._selectionFilterRefreshQueued = false
		refreshRaycastFilter()
	end)
end

local function getViewportPosition(input: InputObject): Vector2
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		return getAimViewportPosition()
	end
	local topLeftInset = GuiService:GetGuiInset()
	return Vector2.new(input.Position.X, input.Position.Y) - topLeftInset
end

local function raycastFromViewport(viewportPosition: Vector2, interactionDistance: number): RaycastResult?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if not camera or not root then
		return nil
	end

	local ray = camera:ViewportPointToRay(viewportPosition.X, viewportPosition.Y)
	local rayLength = (ray.Origin - root.Position).Magnitude + interactionDistance
	return Workspace:Raycast(ray.Origin, ray.Direction * rayLength, interactionRaycastParams)
end

local PickupAimAssist = {
	targets = {} :: { [BasePart]: boolean },
}

function PickupAimAssist.IsAvailable(target: BasePart?, root: BasePart): boolean
	local pickupOwnerUserId = if target then target:GetAttribute("PickupOwnerUserId") else nil
	return target ~= nil
		and InteractionController._canUseWorldActions(target)
		and target:IsDescendantOf(Workspace)
		and target:GetAttribute("State") == "World"
		and target:GetAttribute("DragOwnerUserId") == 0
		and (pickupOwnerUserId == nil or pickupOwnerUserId == 0 or pickupOwnerUserId == localPlayer.UserId)
		and (not isCraftingOutputInteractionActive() or isReservedCraftedOutput(target))
		and (target.Position - root.Position).Magnitude <= GameConfig.WORLD_ITEMS.GRAB_DISTANCE
end

function PickupAimAssist.Raycast(origin: Vector3, direction: Vector3, root: BasePart): (BasePart?, Vector3?)
	local excluded = InteractionController._pickupRaycastFilter
	local baseCount = #excluded
	local selectedTarget: BasePart? = nil
	local hitPosition: Vector3? = nil
	local blockedTarget: BasePart? = nil
	local blockedHitPosition: Vector3? = nil
	-- Capped selection reuses the filter; only unavailable item roots are added.
	for skipped = 0, GameConfig.WORLD_ITEMS.PILE_MAX_SKIPS do
		local result = Workspace:Raycast(origin, direction, pickupRaycastParams)
		local target = if result then resolveWorldItemHandle(result.Instance) else nil
		if target == nil or result == nil then
			break
		end
		if PickupAimAssist.IsAvailable(target, root) then
			-- The server refuses even carrying a claimed starter pickaxe, so look past it;
			-- keep it as a fallback so its ALREADY CLAIMED label shows when nothing is behind.
			if InteractionController._getPickupBlockedText(target) == nil then
				selectedTarget = target
				hitPosition = result.Position
				break
			end
			if blockedTarget == nil then
				blockedTarget = target
				blockedHitPosition = result.Position
			end
		end
		if skipped == GameConfig.WORLD_ITEMS.PILE_MAX_SKIPS then
			break
		end
		table.insert(excluded, getCarryableRoot(target))
		pickupRaycastParams.FilterDescendantsInstances = excluded
	end
	if selectedTarget == nil and blockedTarget ~= nil then
		selectedTarget = blockedTarget
		hitPosition = blockedHitPosition
	end
	-- Every direct ray and touch candidate starts with the same base exclusions.
	if #excluded > baseCount then
		for index = #excluded, baseCount + 1, -1 do
			excluded[index] = nil
		end
		pickupRaycastParams.FilterDescendantsInstances = excluded
	end
	return selectedTarget, hitPosition
end

function PickupAimAssist.Get(viewportPosition: Vector2, camera: Camera, root: BasePart): (BasePart?, Vector3?)
	local bestTarget: BasePart? = nil
	local bestHitPosition: Vector3? = nil
	local bestScreenDistance = if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then GameConfig.WORLD_ITEMS.PICKUP_AIM_ASSIST_TOUCH_RADIUS_PIXELS
		else GameConfig.WORLD_ITEMS.PICKUP_AIM_ASSIST_DESKTOP_RADIUS_PIXELS
	for candidate in PickupAimAssist.targets do
		if PickupAimAssist.IsAvailable(candidate, root) then
			local projectedPoint, onScreen = camera:WorldToViewportPoint(candidate.Position)
			local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - viewportPosition).Magnitude
			if onScreen and screenDistance <= bestScreenDistance then
				local direction = candidate.Position - camera.CFrame.Position
				if direction.Magnitude > VECTOR_EPSILON then
					local clearanceAttribute = candidate:GetAttribute("DragClearanceRadius")
					local clearance = if type(clearanceAttribute) == "number" and clearanceAttribute > 0
						then clearanceAttribute
						else math.max(candidate.Size.X, candidate.Size.Y, candidate.Size.Z) / 2
					local target, hitPosition = PickupAimAssist.Raycast(
						camera.CFrame.Position,
						direction.Unit * (direction.Magnitude + clearance),
						root
					)
					if target == candidate then
						bestTarget = candidate
						bestHitPosition = hitPosition
						bestScreenDistance = screenDistance
					end
				end
			end
		end
	end
	return bestTarget, bestHitPosition
end

local function findDirectWorldItem(viewportPosition: Vector2): (BasePart?, Vector3?)
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if not camera or not root then
		return nil, nil
	end

	local ray = camera:ViewportPointToRay(viewportPosition.X, viewportPosition.Y)
	local target, hitPosition =
		PickupAimAssist.Raycast(ray.Origin, ray.Direction * GameConfig.WORLD_ITEMS.SELECTION_RAY_DISTANCE, root)
	if target then
		return target, hitPosition
	end
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		return nil, nil
	end
	return PickupAimAssist.Get(viewportPosition, camera, root)
end

local function getDirectWorldItem(viewportPosition: Vector2): (BasePart?, Vector3?)
	local target, hitPosition = findDirectWorldItem(viewportPosition)
	-- The real item is hidden while its stand-in falls; it can't be grabbed where it hangs.
	local presentation = ReleasePresentationController.presentation
	if target ~= nil and presentation ~= nil and presentation.item == target then
		return nil, nil
	end
	return target, hitPosition
end

local function getMiningAimFromResult(result: RaycastResult?): MiningAim?
	if result == nil or not InteractionController._canUseWorldActions() then
		return nil
	end
	local target = findTaggedAncestor(result.Instance, ORE_NODE_TAG)
	local root = getRootPart()
	if
		target == nil
		or root == nil
		or not target:IsDescendantOf(Workspace)
		or target:GetAttribute("Stage") == "Depleted"
		or (result.Position - root.Position).Magnitude > GameConfig.MINING.REACH
	then
		return nil
	end
	return {
		target = target,
		position = result.Position,
		normal = result.Normal,
	}
end

local function getAimAssistRadius(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch
		then GameConfig.MINING.AIM_ASSIST_TOUCH_RADIUS_PIXELS
		else GameConfig.MINING.AIM_ASSIST_DESKTOP_RADIUS_PIXELS
end

local function getMiningTargetGeometry(target: Model): (Vector3?, number?)
	local collider = target.PrimaryPart
	if collider == nil or not collider:IsDescendantOf(target) then
		local candidate = target:FindFirstChild(GameConfig.MINING.ASSETS.GAMEPLAY_COLLIDER_NAME)
		collider = if candidate and candidate:IsA("BasePart") then candidate else nil
	end
	local radius = target:GetAttribute("TargetRadius")
	if collider == nil or type(radius) ~= "number" or radius <= 0 then
		return nil, nil
	end
	return collider.Position, radius
end

local function getAssistedMiningAim(viewportPosition: Vector2): MiningAim?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if camera == nil or root == nil then
		return nil
	end

	local bestAim: MiningAim? = nil
	local bestScreenDistance = getAimAssistRadius()
	for _, candidate in CollectionService:GetTagged(ORE_NODE_TAG) do
		if
			candidate:IsA("Model")
			and candidate:IsDescendantOf(Workspace)
			and candidate:GetAttribute("Stage") ~= "Depleted"
		then
			local center, targetRadius = getMiningTargetGeometry(candidate)
			if
				center ~= nil
				and targetRadius ~= nil
				and (center - root.Position).Magnitude <= GameConfig.MINING.REACH + targetRadius
			then
				local projectedPoint, onScreen = camera:WorldToViewportPoint(center)
				local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - viewportPosition).Magnitude
				if onScreen and screenDistance <= bestScreenDistance then
					local direction = center - camera.CFrame.Position
					if direction.Magnitude > VECTOR_EPSILON then
						local result = Workspace:Raycast(
							camera.CFrame.Position,
							direction.Unit * (direction.Magnitude + targetRadius),
							interactionRaycastParams
						)
						local aim = getMiningAimFromResult(result)
						if aim and aim.target == candidate then
							bestAim = aim
							bestScreenDistance = screenDistance
						end
					end
				end
			end
		end
	end
	return bestAim
end

local function getMiningAim(viewportPosition: Vector2): MiningAim?
	if not InteractionController._canUseWorldActions() then
		return nil
	end
	local directAim = getMiningAimFromResult(raycastFromViewport(viewportPosition, GameConfig.MINING.REACH))
	return directAim or getAssistedMiningAim(viewportPosition)
end

local function refreshLockedMiningAim(lockedAim: MiningAim): MiningAim?
	local camera = Workspace.CurrentCamera
	if camera == nil or not lockedAim.target:IsA("Model") or not lockedAim.target:IsDescendantOf(Workspace) then
		return nil
	end
	local center, targetRadius = getMiningTargetGeometry(lockedAim.target)
	if center == nil or targetRadius == nil then
		return nil
	end
	local direction = center - camera.CFrame.Position
	if direction.Magnitude <= VECTOR_EPSILON then
		return nil
	end
	local result = Workspace:Raycast(
		camera.CFrame.Position,
		direction.Unit * (direction.Magnitude + targetRadius),
		interactionRaycastParams
	)
	local refreshedAim = getMiningAimFromResult(result)
	return if refreshedAim and refreshedAim.target == lockedAim.target then refreshedAim else nil
end

local function getSwingTrack(): AnimationTrack?
	local character = localPlayer.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	if cachedAnimator == animator and cachedSwingTrack then
		return cachedSwingTrack
	end

	local succeeded, result = pcall(function()
		return animator:LoadAnimation(swingAnimation)
	end)
	if not succeeded then
		return nil
	end

	local track = result :: AnimationTrack
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	cachedAnimator = animator
	cachedSwingTrack = track
	return track
end

local function getEquippedItemType(): string?
	local equippedItemType = localPlayer:GetAttribute("EquippedItemType")
	if type(equippedItemType) == "string" then
		return equippedItemType
	end
	return nil
end

local function isSackEquipped(): boolean
	local itemType = getEquippedItemType()
	return itemType ~= nil and UpgradeCatalog.IsStorageItem(itemType)
end

function InteractionController._getPickaxeSwingCooldownSeconds(): number
	local stats = UpgradeCatalog.GetPickaxeStats(getEquippedItemType() or "")
	return if stats then stats.swingCooldownSeconds else GameConfig.MINING.SWING_COOLDOWN_SECONDS
end

function InteractionController.IsEquippedLoadoutItemDroppable(): boolean
	local itemType = getEquippedItemType()
	local definition = if itemType ~= nil then GameConfig.GROUND_TOOLS[itemType] else nil
	return definition ~= nil and definition.droppable == true
end

local function isCraftingActive(): boolean
	return localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
end

local function isCinematicActive(): boolean
	return localPlayer:GetAttribute(CUTSCENE_LOCAL_ACTIVE_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.RUN_OPENING.CONSTRUCTION.CAMERA.LOCAL_ACTIVE_ATTRIBUTE) == true
end

local function isMiningActionAvailable(): boolean
	return workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and not isCraftingActive()
		and not isCinematicActive()
		and UpgradeCatalog.IsPickaxe(getEquippedItemType() or "")
		and activeDraggedItem == nil
		and pendingDraggedItem == nil
end

InteractionController._touchMiningInput = nil :: InputObject?
InteractionController._touchMiningActivation = nil :: InputObject?
InteractionController._touchMiningReleased = false
InteractionController._touchMiningConnections = {} :: { RBXScriptConnection }

function InteractionController._stopTouchMining(preserveBuffer: boolean?): ()
	if InteractionController._touchMiningInput == nil then
		return
	end
	if preserveBuffer == true and miningBuffered then
		miningHeld = false
		InteractionController._touchMiningReleased = true
		return
	end
	InteractionController._touchMiningInput = nil
	InteractionController._touchMiningReleased = false
	miningHeld = false
	miningBuffered = false
	miningWakeRevision += 1
	miningWakeScheduled = false
	for _, connection in InteractionController._touchMiningConnections do
		connection:Disconnect()
	end
	table.clear(InteractionController._touchMiningConnections)
end

local function setCurrentMiningAim(aim: MiningAim?): ()
	-- A touch hold, like a desktop hold, survives target changes such as the next ore layer;
	-- the periodic mining refresh resumes swings whenever an ore is under the crosshair.
	currentMiningAim = aim
	MiningPresentationController.SetTarget(if aim then aim.target else nil)
	updateInteractionTargetIndicator()
	updateMobileControls()
end

local function refreshCurrentMiningAim()
	if not isMiningActionAvailable() then
		setCurrentMiningAim(nil)
		return
	end
	setCurrentMiningAim(getMiningAim(getAimViewportPosition()))
end

local function nextMiningRequestSequence(): number
	miningRequestSequence = (miningRequestSequence + 1) % MINING_SEQUENCE_MODULUS
	return miningRequestSequence
end

local function sendMiningHit(sequence: number, aim: MiningAim)
	if
		not InteractionController._canUseWorldActions()
		or not aim.target:IsDescendantOf(Workspace)
		or aim.target:GetAttribute("Stage") == "Depleted"
	then
		return
	end
	MiningPresentationController.PlayPredictedImpact(sequence, aim.target, aim.position, aim.normal)
	Packets.MiningRequest.send({
		sequence = sequence,
		target = aim.target,
		hitPosition = aim.position,
	})
end

local function startPickaxeSwing(allowMiss: boolean): boolean
	if not isMiningActionAvailable() then
		return false
	end

	local aim = getMiningAim(getAimViewportPosition())
	setCurrentMiningAim(aim)
	local combatHit = if aim == nil and preparePickaxeStrike then preparePickaxeStrike() else nil
	if aim == nil and combatHit == nil and not allowMiss then
		return false
	end

	local now = os.clock()
	if now < nextPickaxeSwingAt then
		return false
	end
	nextPickaxeSwingAt = now
		+ (
			if combatHit
				then GameConfig.MELEE.PICKAXE.SWING_COOLDOWN_SECONDS
				else InteractionController._getPickaxeSwingCooldownSeconds()
		)
	if aim == nil and combatHit == nil then
		MiningPresentationController.PlaySwing()
	end
	swingRevision += 1
	local revision = swingRevision
	local requestSequence = nextMiningRequestSequence()
	local hitSent = false
	local markerConnection: RBXScriptConnection? = nil

	local function disconnectMarker()
		if markerConnection then
			markerConnection:Disconnect()
			markerConnection = nil
		end
	end

	local function sendHit()
		if hitSent then
			return
		end
		if revision ~= swingRevision then
			disconnectMarker()
			return
		end
		hitSent = true
		disconnectMarker()
		if aim then
			local refreshedAim = refreshLockedMiningAim(aim)
			if refreshedAim then
				sendMiningHit(requestSequence, refreshedAim)
				return
			end
		end
		if combatHit then
			combatHit()
		end
	end

	local track = getSwingTrack()
	if track then
		markerConnection = track:GetMarkerReachedSignal(GameConfig.MINING.ANIMATION_MARKER):Connect(sendHit)
		pcall(function()
			track:Play(GameConfig.MINING.ANIMATION_FADE_SECONDS, 1, GameConfig.MINING.ANIMATION_PLAYBACK_SPEED)
		end)
	end

	task.delay(GameConfig.MINING.ANIMATION_HIT_FALLBACK_SECONDS, function()
		if hitSent or revision ~= swingRevision then
			disconnectMarker()
			return
		end
		if not warnedAnimationFallback then
			warnedAnimationFallback = true
			warn(
				`[InteractionController] Animation marker "{GameConfig.MINING.ANIMATION_MARKER}" did not fire; using configured hit fallback`
			)
		end
		sendHit()
	end)
	return true
end

local requestMiningSwing: (boolean) -> ()

local function scheduleMiningWake()
	if miningWakeScheduled then
		return
	end
	miningWakeScheduled = true
	miningWakeRevision += 1
	local revision = miningWakeRevision
	local wakeDelay = math.max(0, nextPickaxeSwingAt - os.clock())
	task.delay(wakeDelay, function()
		if revision ~= miningWakeRevision then
			return
		end
		miningWakeScheduled = false
		if not miningHeld and not miningBuffered then
			return
		end
		miningBuffered = false
		requestMiningSwing(false)
		if InteractionController._touchMiningReleased then
			InteractionController._stopTouchMining()
		end
	end)
end

requestMiningSwing = function(explicitPress: boolean)
	if not isMiningActionAvailable() then
		miningBuffered = false
		return
	end

	local remaining = nextPickaxeSwingAt - os.clock()
	if remaining <= 0 then
		local started = startPickaxeSwing(explicitPress)
		if started and miningHeld then
			scheduleMiningWake()
		end
		return
	end

	if explicitPress and remaining <= GameConfig.MINING.INPUT_BUFFER_SECONDS then
		miningBuffered = true
	end
	if miningHeld or miningBuffered then
		scheduleMiningWake()
	end
end

local function stopMiningHold(clearBuffer: boolean): ()
	InteractionController._stopTouchMining()
	miningHeld = false
	if clearBuffer then
		miningBuffered = false
	end
end

local function resetMiningState()
	stopMiningHold(true)
	miningWakeRevision += 1
	miningWakeScheduled = false
	swingRevision += 1
	setCurrentMiningAim(nil)
end

local function isConsumable(item: BasePart?): boolean
	if item == nil then
		return false
	end
	local hungerRestore = item:GetAttribute("HungerRestore")
	return type(hungerRestore) == "number" and hungerRestore > 0
end

function InteractionController._getUpgradeItemType(item: BasePart?): string?
	if item == nil or item:GetAttribute("PickupToHotbar") ~= true then
		return nil
	end
	local itemType = item:GetAttribute("LoadoutItemType")
	if type(itemType) ~= "string" or not UpgradeCatalog.IsUpgradeOutput(itemType) then
		return nil
	end
	return itemType
end

function InteractionController._canUseUpgradeItem(item: BasePart?): boolean
	local itemType = InteractionController._getUpgradeItemType(item)
	if itemType == nil or item == nil then
		return false
	end
	local state = item:GetAttribute("State")
	local pickupOwnerUserId = item:GetAttribute("PickupOwnerUserId")
	if
		(state ~= "World" and state ~= "Dragged")
		or (type(pickupOwnerUserId) == "number" and pickupOwnerUserId ~= 0 and pickupOwnerUserId ~= localPlayer.UserId)
	then
		return false
	end
	local definition = UpgradeCatalog.Get(itemType)
	if definition == nil then
		return false
	elseif definition.family == "Oxygen" then
		local currentTier = localPlayer:GetAttribute(UpgradeCatalog.GetOxygenTierAttributeName())
		return type(currentTier) == "number" and UpgradeCatalog.CanApplyOxygenUpgrade(currentTier, itemType)
	elseif definition.family == "Repair" then
		return localPlayer:GetAttribute(GameConfig.GENERATOR.HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER) ~= true
	end

	local slot = definition.hotbarSlot
	if type(slot) ~= "number" then
		return false
	end
	local currentItemType = localPlayer:GetAttribute(`HotbarSlot{slot}ItemType`)
	if type(currentItemType) ~= "string" then
		return false
	end
	-- Loadout replicates an empty slot as "", while upgrade predecessors use nil.
	return UpgradeCatalog.CanApplyLoadoutUpgrade(if currentItemType ~= "" then currentItemType else nil, itemType)
end

function InteractionController._getUpgradeActionText(item: BasePart?): string
	local itemType = InteractionController._getUpgradeItemType(item)
	return if itemType ~= nil and UpgradeCatalog.IsStorageItem(itemType)
		then HUDConfig.TOUCH_BUTTONS.LABELS.EQUIP
		else HUDConfig.TOUCH_BUTTONS.LABELS.USE
end

function InteractionController._getPickupBlockedText(item: BasePart?): string?
	if
		item ~= nil
		and item:GetAttribute(GameConfig.RUN_OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME) == true
		and localPlayer:GetAttribute(GameConfig.RUN_OPENING.PICKAXES.CLAIMED_ATTRIBUTE_NAME) == true
	then
		return GameConfig.WORLD_ITEMS.ACTION_LABELS.ALREADY_CLAIMED
	end
	return nil
end

function InteractionController._getUpgradeRequirementText(item: BasePart?): string?
	local itemType = InteractionController._getUpgradeItemType(item)
	if item == nil or itemType == nil or InteractionController._canUseUpgradeItem(item) then
		return nil
	end
	local state = item:GetAttribute("State")
	local owner = item:GetAttribute("PickupOwnerUserId")
	if
		(state ~= "World" and state ~= "Dragged")
		or (type(owner) == "number" and owner ~= 0 and owner ~= localPlayer.UserId)
	then
		return nil
	end
	local definition = UpgradeCatalog.Get(itemType)
	if definition == nil then
		return nil
	end
	local format = GameConfig.WORLD_ITEMS.ACTION_LABELS.REQUIREMENTS[definition.family]
	if definition.family == "Repair" then
		return if localPlayer:GetAttribute(GameConfig.GENERATOR.HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER) == true
			then format
			else nil
	elseif definition.family == "Oxygen" then
		local currentTier = localPlayer:GetAttribute(UpgradeCatalog.GetOxygenTierAttributeName())
		local previousTier = definition.previousTier
		if type(currentTier) == "number" and type(previousTier) == "number" and currentTier < previousTier then
			return string.format(format, previousTier)
		end
	elseif type(definition.hotbarSlot) == "number" and type(definition.previousItemType) == "string" then
		local currentItemType = localPlayer:GetAttribute(`HotbarSlot{definition.hotbarSlot}ItemType`)
		if type(currentItemType) ~= "string" then
			return nil
		end
		local current = UpgradeCatalog.Get(currentItemType)
		local previous = UpgradeCatalog.Get(definition.previousItemType)
		-- Equal/higher equipment is not a missing prerequisite. Unknown replicated
		-- state and server-only refusal reasons retain their existing presentation.
		if
			previous ~= nil
			and not (current and current.family == definition.family and current.tier >= definition.tier)
		then
			return string.format(format, previous.tier)
		end
	end
	return nil
end

function InteractionController._getStoreActionText(item: BasePart?): TouchActionPresentation.Presentation
	local unfundedCount = Workspace:GetAttribute(GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME)
	if
		item ~= nil
		and item:GetAttribute(GameConfig.BRACELET_ONBOARDING.REQUIRED_COAL_ATTRIBUTE_NAME) == true
		and type(unfundedCount) == "number"
		and unfundedCount > 0
	then
		return TouchActionPresentation.Resolve(
			HUDConfig.TOUCH_BUTTONS.LABELS.STORE,
			false,
			GameConfig.WORLD_ITEMS.ACTION_LABELS.CARRY_TO_GRINDER
		)
	end
	local count = localPlayer:GetAttribute("SackCount")
	local capacity = localPlayer:GetAttribute("SackCapacity")
	if type(count) == "number" and type(capacity) == "number" and capacity > 0 and count >= capacity then
		return TouchActionPresentation.Resolve(
			HUDConfig.TOUCH_BUTTONS.LABELS.STORE,
			false,
			HUDConfig.TOUCH_BUTTONS.LABELS.BRACELET_FULL
		)
	end
	return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.STORE, true)
end

local function isLoadoutPickup(item: BasePart?): boolean
	if item == nil or item:GetAttribute("PickupToHotbar") ~= true then
		return false
	end
	local itemType = item:GetAttribute("LoadoutItemType")
	return type(itemType) == "string" and itemType ~= "" and not UpgradeCatalog.IsUpgradeOutput(itemType)
end

local function getRechargeAmount(item: BasePart?): number?
	if item == nil then
		return nil
	end
	local equippedItemType = getEquippedItemType()
	local weaponDefinition = if equippedItemType then RangedWeaponCatalog.Get(equippedItemType) else nil
	local itemType = item:GetAttribute("ItemType")
	if weaponDefinition == nil or type(itemType) ~= "string" or itemType ~= weaponDefinition.rechargeItemType then
		return nil
	end
	local rechargeDefinition = RangedWeaponCatalog.GetRechargeItem(itemType)
	local charge = localPlayer:GetAttribute(RangedWeaponCatalog.GetChargeAttributeName(weaponDefinition.id))
	local maximumCharge = localPlayer:GetAttribute(RangedWeaponCatalog.GetMaxChargeAttributeName(weaponDefinition.id))
	if
		rechargeDefinition == nil
		or type(charge) ~= "number"
		or type(maximumCharge) ~= "number"
		or charge >= maximumCharge
	then
		return nil
	end
	return math.min(rechargeDefinition.chargeRestore, maximumCharge - charge)
end

local function isRechargeItem(item: BasePart?): boolean
	return getRechargeAmount(item) ~= nil
end

local function isStorable(item: BasePart?): boolean
	return item ~= nil and item:GetAttribute("Storable") == true
end

local function setButtonText(button: GuiButton, text: string): ()
	VisualSystem.SetActionButtonLabel(button, text)
end

local function findFuelIntake(): BasePart?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local intake = if gameMap then gameMap:FindFirstChild(FUEL_INTAKE_NAME) else nil
	if intake and intake:IsA("BasePart") then
		return intake
	end
	return nil
end

local function isDraggedFuelInsideIntake(): boolean
	local item = activeDraggedItem
	local fuelValue = if item then item:GetAttribute("FuelValue") else nil
	if item == nil or type(fuelValue) ~= "number" or fuelValue <= 0 then
		return false
	end
	local intake = findFuelIntake()
	if intake == nil then
		return false
	end
	intakeOverlapFilter[1] = item
	intakeOverlapParams.FilterDescendantsInstances = intakeOverlapFilter
	-- This mirrors the server's intake test at the capped drag packet rate and
	-- only while a fuel item is actively carried; it never runs per render frame.
	return #Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, intakeOverlapParams) > 0
end

local function restoreFuelIntake()
	local appearance = intakeAppearance
	if not appearance then
		return
	end
	if appearance.part.Parent then
		appearance.part.Color = appearance.color
		appearance.part.Transparency = appearance.transparency
	end
	intakeAppearance = nil
end

local function updateFuelIntakePresentation()
	local item = activeDraggedItem
	local fuelValue = if item then item:GetAttribute("FuelValue") else nil
	if item == nil and isSackEquipped() then
		local storedFuelValue = localPlayer:GetAttribute(GameConfig.SACK.TOP_FUEL_VALUE_ATTRIBUTE_NAME)
		if type(storedFuelValue) == "number" and storedFuelValue > 0 then
			fuelValue = storedFuelValue
		else
			local topItemType = localPlayer:GetAttribute(GameConfig.SACK.TOP_ITEM_TYPE_ATTRIBUTE_NAME)
			fuelValue = if type(topItemType) == "string" then RESOURCE_PICKUP_FUEL_VALUES[topItemType] else nil
		end
	end
	local shouldShow = type(fuelValue) == "number" and fuelValue > 0
	if not shouldShow then
		restoreFuelIntake()
		return
	end

	local intake = findFuelIntake()
	if not intake then
		restoreFuelIntake()
		return
	end
	if intakeAppearance and intakeAppearance.part ~= intake then
		restoreFuelIntake()
	end
	if not intakeAppearance then
		intakeAppearance = {
			part = intake,
			color = intake.Color,
			transparency = intake.Transparency,
		}
	end
	intake.Color = INTAKE_ACTIVE_COLOR
	intake.Transparency = INTAKE_ACTIVE_TRANSPARENCY
end

local function findGrinderVisualHitbox(): BasePart?
	local gameMap = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	local craftArea = if gameMap then gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	local grinder = if craftArea then craftArea:FindFirstChild(GameConfig.CRAFTING.GRINDER.MODEL_NAME) else nil
	local hitbox = if grinder then grinder:FindFirstChild(GRINDER_VISUAL_HITBOX_NAME) else nil
	return if hitbox and hitbox:IsA("BasePart") then hitbox else nil
end

local function updateGrinderVisualHitboxPresentation()
	local hitbox = findGrinderVisualHitbox()
	local appearance = grinderVisualHitboxAppearance
	if appearance and appearance.part ~= hitbox then
		if appearance.part.Parent then
			appearance.part.Color = appearance.color
			appearance.part.Transparency = appearance.transparency
		end
		grinderVisualHitboxAppearance = nil
		appearance = nil
	end
	if hitbox == nil then
		return
	end
	if appearance == nil then
		appearance = {
			part = hitbox,
			color = hitbox.Color,
			transparency = hitbox.Transparency,
		}
		grinderVisualHitboxAppearance = appearance
	end
	local currentAppearance = appearance
	if currentAppearance == nil then
		return
	end

	local item = activeDraggedItem
	local itemType = if item then item:GetAttribute("ItemType") else nil
	if itemType == nil and isSackEquipped() then
		itemType = localPlayer:GetAttribute(GameConfig.SACK.TOP_ITEM_TYPE_ATTRIBUTE_NAME)
	end
	local shouldShow = type(itemType) == "string" and GameConfig.CRAFTING.GRINDER.ITEMS[itemType] ~= nil
	hitbox.Color = if shouldShow then GameConfig.CRAFTING.GRINDER.ACTIVE_COLOR else currentAppearance.color
	hitbox.Transparency = if shouldShow then GameConfig.CRAFTING.GRINDER.ACTIVE_TRANSPARENCY else 1
end

local function getPrimaryInteractPresentation(): TouchActionPresentation.Presentation?
	if pendingDraggedItem ~= nil then
		return TouchActionPresentation.Resolve(
			if pendingReleaseRequested
				then HUDConfig.TOUCH_BUTTONS.LABELS.RELEASING
				else HUDConfig.TOUCH_BUTTONS.LABELS.GRABBING,
			false
		)
	end
	if activeDraggedItem ~= nil and dragUsesTouch then
		if endingDrag then
			return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.RELEASING, false)
		end
		if draggedFuelAtIntake then
			local blocked = Workspace:GetAttribute(GameConfig.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME)
				== true
			return TouchActionPresentation.Resolve(
				HUDConfig.TOUCH_BUTTONS.LABELS.INSERT,
				not blocked,
				if blocked then FUEL_INTAKE_CONFIG.BLOCKED_ACTION_TEXT else nil
			)
		elseif isRechargeItem(activeDraggedItem) then
			return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.RECHARGE, true)
		elseif InteractionController._isFieldItem(activeDraggedItem) then
			return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.USE, true)
		elseif InteractionController._canUseUpgradeItem(activeDraggedItem) then
			return TouchActionPresentation.Resolve(InteractionController._getUpgradeActionText(activeDraggedItem), true)
		elseif isLoadoutPickup(activeDraggedItem) then
			local blockedText = InteractionController._getPickupBlockedText(activeDraggedItem)
			return TouchActionPresentation.Resolve(
				HUDConfig.TOUCH_BUTTONS.LABELS.PICK_UP,
				blockedText == nil,
				blockedText
			)
		elseif isConsumable(activeDraggedItem) then
			return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.EAT, true)
		end
		return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.DROP, true)
	end
	if hoveredWorldItem ~= nil then
		local blockedText = InteractionController._getPickupBlockedText(hoveredWorldItem)
		if blockedText ~= nil then
			return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.PICK_UP, false, blockedText)
		end
		if InteractionController._getUpgradeItemType(hoveredWorldItem) ~= nil then
			if InteractionController._canUseUpgradeItem(hoveredWorldItem) then
				return TouchActionPresentation.Resolve(
					InteractionController._getUpgradeActionText(hoveredWorldItem),
					true
				)
			end
			local requirement = InteractionController._getUpgradeRequirementText(hoveredWorldItem)
			-- The primary touch dispatcher can still begin carrying this upgrade.
			return if requirement ~= nil
				then TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.PICK_UP, true, requirement)
				else nil
		end
		return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.PICK_UP, true)
	end
	if isMiningActionAvailable() then
		local combat = primaryToolActions.Melee
		if not InteractionController._canUseWorldActions() then
			return TouchActionPresentation.Resolve(
				GameConfig.MELEE.PICKAXE.MOBILE_BUTTON_TEXT,
				combat ~= nil and combat.ready
			)
		end
		if currentMiningAim == nil and combat and combat.ready then
			return TouchActionPresentation.Resolve(combat.label, true)
		end
		return TouchActionPresentation.Resolve(HUDConfig.TOUCH_BUTTONS.LABELS.MINE, currentMiningAim ~= nil)
	end

	local fallback: PrimaryToolAction? = nil
	for _, action in primaryToolActions do
		if action.ready then
			return TouchActionPresentation.Resolve(action.label, true)
		end
		fallback = action
	end
	return if fallback ~= nil then TouchActionPresentation.Resolve(fallback.label, false) else nil
end

updateMobileControls = function()
	local dragging = activeDraggedItem ~= nil
	local sackEquipped = isSackEquipped()
	local touchEnabled = UserInputService.TouchEnabled
	local touchDragging = touchEnabled and dragging and dragUsesTouch
	local sackCountValue = localPlayer:GetAttribute("SackCount")
	local sackHasItems = type(sackCountValue) == "number" and sackCountValue > 0
	local loadoutItemDroppable = InteractionController.IsEquippedLoadoutItemDroppable()
	if dropButton then
		-- The primary button eats, recharges, uses or picks up these carried items (the same list
		-- as _activatePrimaryInteract), so touch needs this button to drop them (release list
		-- item 9: food could only be eaten). Crafting outputs keep their own rule.
		local showDrop = touchDragging and not endingDrag
		if showDrop then
			if isCraftingOutputInteractionActive() then
				showDrop = isReservedCraftedOutput(activeDraggedItem)
			else
				showDrop = isRechargeItem(activeDraggedItem)
					or InteractionController._isFieldItem(activeDraggedItem)
					or InteractionController._canUseUpgradeItem(activeDraggedItem)
					or isLoadoutPickup(activeDraggedItem)
					or isConsumable(activeDraggedItem)
			end
		end
		VisualSystem.SetMobileActionVisible(dropButton, showDrop)
		VisualSystem.SetMobileActionState(dropButton, showDrop, true)
		setButtonText(dropButton, HUDConfig.TOUCH_BUTTONS.LABELS.DROP_ITEM)
		if showDrop ~= touchDropShown then
			touchDropShown = showDrop
			touchDropShownChanged:Fire(showDrop)
		end
	end
	if storeButton then
		local presentation = InteractionController._getStoreActionText(activeDraggedItem)
		local shouldShow = touchDragging
			and sackEquipped
			and isStorable(activeDraggedItem)
			and InteractionController._canUseWorldActions()
		VisualSystem.SetMobileActionVisible(storeButton, shouldShow)
		setButtonText(storeButton, presentation.actionLabel)
		VisualSystem.SetMobileActionState(storeButton, true, presentation.state == "Ready", presentation.state)
		HUDNotificationSources.Publish(HUDNotificationSources.TouchAction("store", presentation.reason, shouldShow))
	else
		HUDNotificationSources.TouchAction("store", nil, false)
	end
	if eatButton then
		eatButton.Visible = false
		eatButton.Active = false
	end
	if dropLastButton then
		VisualSystem.SetMobileActionVisible(
			dropLastButton,
			touchEnabled
				and not dragging
				and InteractionController._canUseWorldActions()
				and ((sackEquipped and sackHasItems) or loadoutItemDroppable)
		)
		VisualSystem.SetMobileActionState(dropLastButton, true, true)
		setButtonText(
			dropLastButton,
			if loadoutItemDroppable
				then HUDConfig.TOUCH_BUTTONS.LABELS.DROP_ITEM
				else HUDConfig.TOUCH_BUTTONS.LABELS.DROP_LAST
		)
	end
	if mineButton then
		local presentation = getPrimaryInteractPresentation()
		local shouldShow = touchEnabled and presentation ~= nil
		VisualSystem.SetMobileActionVisible(mineButton, shouldShow)
		setButtonText(
			mineButton,
			if presentation then presentation.actionLabel else HUDConfig.TOUCH_BUTTONS.LABELS.INTERACT
		)
		-- The one contextual dispatcher remains authoritative for pickup, mining,
		-- melee, and ranged use; readiness changes presentation only.
		VisualSystem.SetMobileActionState(
			mineButton,
			shouldShow,
			presentation ~= nil and presentation.state == "Ready",
			if presentation then presentation.state else "NotReady"
		)
		HUDNotificationSources.Publish(
			HUDNotificationSources.TouchAction("primary", if presentation then presentation.reason else nil, shouldShow)
		)
	else
		HUDNotificationSources.TouchAction("primary", nil, false)
	end
end

local function isDesktopPointerAvailable(): boolean
	return UserInputService.MouseEnabled and UserInputService.KeyboardEnabled
end

local function isPointerOverInteractiveGui(): boolean
	if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
		return false
	end
	local playerGui = localPlayerGui
	if playerGui == nil then
		return false
	end

	local fullscreenPosition = UserInputService:GetMouseLocation()
	local fullscreenArea = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local coreUiPosition = fullscreenPosition + fullscreenArea.Min
	-- This query only runs at the capped desktop-hover rate while the cursor is released.
	for _, guiObject in playerGui:GetGuiObjectsAtPosition(coreUiPosition.X, coreUiPosition.Y) do
		if guiObject:FindFirstAncestor(ITEM_INFO_CONFIG.SCREEN_GUI_NAME) ~= nil then
			continue
		end
		local current: Instance? = guiObject
		while current ~= nil and current ~= playerGui do
			if current:IsA("GuiButton") and current.Visible and current.Active then
				return true
			end
			current = current.Parent
		end
	end
	return false
end

local function setItemHighlight(item: BasePart?, mode: ItemHighlightMode?)
	itemHighlight.Enabled = false
	if item == nil or mode == nil then
		itemHighlight.Adornee = nil
		return
	end

	if mode == "Hover" then
		itemHighlight.FillColor = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_FILL_COLOR
		itemHighlight.FillTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_FILL_TRANSPARENCY
		itemHighlight.OutlineColor = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_OUTLINE_COLOR
		itemHighlight.OutlineTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_OUTLINE_TRANSPARENCY
	else
		itemHighlight.FillColor = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_FILL_COLOR
		itemHighlight.FillTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_FILL_TRANSPARENCY
		itemHighlight.OutlineColor = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_OUTLINE_COLOR
		itemHighlight.OutlineTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_OUTLINE_TRANSPARENCY
	end
	itemHighlight.Adornee = getCarryableRoot(item)
	itemHighlight.Enabled = true
end

local function setHoveredWorldItem(item: BasePart?)
	if hoveredWorldItem == item then
		InteractionController._updateItemInfoPresentation()
		updateMobileControls()
		return
	end
	hoveredWorldItem = item
	InteractionController._updateItemInfoPresentation()
	if not activeDraggedItem and not pendingDraggedItem then
		setItemHighlight(item, if item then "Hover" else nil)
	end
	updateInteractionTargetIndicator()
	updateMobileControls()
end

function InteractionController._isWorldItemTargetingAvailable(): boolean
	return workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and (not isCraftingActive() or isCraftingOutputInteractionActive())
end

local function updateWorldItemHover()
	local hoverAvailable = UserInputService.PreferredInput == Enum.PreferredInput.Touch or isDesktopPointerAvailable()
	if not hoverAvailable or not InteractionController._isWorldItemTargetingAvailable() then
		setHoveredWorldItem(nil)
		return
	end
	if activeDraggedItem or pendingDraggedItem then
		setHoveredWorldItem(nil)
		return
	end
	if isDesktopPointerAvailable() and isPointerOverInteractiveGui() then
		setHoveredWorldItem(nil)
		return
	end

	if hoverSuppressedItem ~= nil and os.clock() >= hoverSuppressedUntil then
		hoverSuppressedItem = nil
	end
	local item = getDirectWorldItem(getAimViewportPosition())
	if item == hoverSuppressedItem then
		item = nil
	end
	setHoveredWorldItem(item)
end

local function createScreenDragData(item: BasePart, hitPosition: Vector3, centerItem: boolean): ScreenDragData?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	local viewportPosition = getAimViewportPosition()
	local ray = camera:ViewportPointToRay(viewportPosition.X, viewportPosition.Y)
	local sampledPosition = if centerItem then item.Position else hitPosition
	local initialDepth = (sampledPosition - ray.Origin):Dot(ray.Direction)
	return {
		depth = math.max(
			GameConfig.WORLD_ITEMS.DESKTOP_MIN_DRAG_DEPTH,
			initialDepth - GameConfig.WORLD_ITEMS.DESKTOP_DRAG_DEPTH_BIAS
		),
		hitOffset = if centerItem then Vector3.zero else item.CFrame:PointToObjectSpace(hitPosition),
		rotation = item.CFrame.Rotation,
		initialPosition = item.Position,
		cameraOffset = Vector3.zero,
	}
end

local function clampLocalDragTarget(item: BasePart?, root: BasePart, targetPosition: Vector3): Vector3
	local centerOffset = targetPosition - root.Position
	if centerOffset.Magnitude <= VECTOR_EPSILON then
		return targetPosition
	end

	local obstruction = Workspace:Raycast(root.Position, centerOffset, dragRaycastParams)
	if obstruction == nil then
		return targetPosition
	end
	local clearanceAttribute = if item ~= nil then item:GetAttribute("DragClearanceRadius") else nil
	local clearance = if type(clearanceAttribute) == "number"
		then clearanceAttribute
		else GameConfig.WORLD_ITEMS.ITEM_SIZE / 2
	local travelDistance = math.max(0, obstruction.Distance - clearance)
	return root.Position + centerOffset.Unit * travelDistance
end

local function getScreenDragPosition(): Vector3?
	local data = activeScreenDragData
	local root = getRootPart()
	local camera = Workspace.CurrentCamera
	if not data or not root or not camera then
		return nil
	end

	local viewportPosition = getAimViewportPosition()
	local ray = camera:ViewportPointToRay(viewportPosition.X, viewportPosition.Y)
	local grabbedPoint = ray.Origin + ray.Direction * data.depth
	local grabbedOffset = grabbedPoint - root.Position
	if grabbedOffset.Magnitude > GameConfig.WORLD_ITEMS.DESKTOP_MAX_DRAG_DISTANCE then
		grabbedPoint = root.Position + grabbedOffset.Unit * GameConfig.WORLD_ITEMS.DESKTOP_MAX_DRAG_DISTANCE
	end

	local targetPosition = grabbedPoint
		- data.rotation:VectorToWorldSpace(data.hitOffset)
		+ camera.CFrame:VectorToWorldSpace(data.cameraOffset)
	local targetOffset = targetPosition - root.Position
	if targetOffset.Magnitude > GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE then
		targetPosition = root.Position + targetOffset.Unit * GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
	end
	-- Mirror the server obstruction clamp so either input mode predicts the same safe release point.
	return clampLocalDragTarget(activeDraggedItem, root, targetPosition)
end

local function setPresentedCFrame(item: BasePart, targetCFrame: CFrame)
	local presentationRoot = getCarryableRoot(item)
	if item:GetAttribute("DragWholeModel") == true and presentationRoot:IsA("Model") then
		presentationRoot:TranslateBy(targetCFrame.Position - item.Position)
		return
	end
	item.CFrame = targetCFrame
end

-- Grab, predicted landing and eat sounds and dust for the local player (presentation
-- only). One table keeps this module under Luau's 200-local limit.
local WorldItemFeedback = {
	CONFIG = require(ReplicatedStorage.Shared.Config.WorldFeedbackConfig),
	SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues),
	EffectPool = require(ReplicatedStorage.Shared.Modules.EffectPool),
	probeParams = RaycastParams.new(),
	grabbedItem = nil :: BasePart?,
	lastHunger = nil :: number?,
}
WorldItemFeedback.probeParams.FilterType = Enum.RaycastFilterType.Exclude
WorldItemFeedback.probeParams.RespectCanCollide = true

function WorldItemFeedback.SurfaceCFrame(position: Vector3, normal: Vector3): CFrame
	local up = if normal.Magnitude > VECTOR_EPSILON then normal.Unit else Vector3.yAxis
	local reference = if math.abs(up.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	return CFrame.fromMatrix(position, reference:Cross(up).Unit, up)
end

function WorldItemFeedback.Land(item: BasePart, position: Vector3, normal: Vector3, speed: number): ()
	local config = WorldItemFeedback.CONFIG.ITEM_LAND
	if speed < config.MIN_SPEED then
		return
	end
	local heavy = findTaggedAncestor(item, CARRYABLE_ASTRONAUT_TAG) ~= nil
	WorldItemFeedback.SoundCues.playAt(config.CUE, position, {
		volume = math.clamp(speed / config.FULL_VOLUME_SPEED, config.MIN_VOLUME_SCALE, 1),
		pitch = if heavy then config.HEAVY_PITCH else nil,
	})
	WorldItemFeedback.EffectPool.play(config.EFFECT, WorldItemFeedback.SurfaceCFrame(position, normal))
end

-- A puff only where the item actually left the ground (not a hovering crafted output).
function WorldItemFeedback.Grab(item: BasePart): ()
	local config = WorldItemFeedback.CONFIG.ITEM_GRAB
	WorldItemFeedback.SoundCues.play(config.CUE)
	local excluded: { Instance } = { getCarryableRoot(item) }
	local character = localPlayer.Character
	if character ~= nil then
		table.insert(excluded, character)
	end
	local params = WorldItemFeedback.probeParams
	params.FilterDescendantsInstances = excluded
	local reach = item.Size.Y / 2 + config.GROUND_PROBE_STUDS
	local result = Workspace:Raycast(item.Position, Vector3.new(0, -reach, 0), params)
	if result then
		WorldItemFeedback.EffectPool.play(
			config.EFFECT,
			WorldItemFeedback.SurfaceCFrame(result.Position, result.Normal)
		)
	end
end

-- Fires on every drag state change; plays once per newly carried item.
function WorldItemFeedback.OnDragStateChanged(): ()
	local item = activeDraggedItem
	if item == WorldItemFeedback.grabbedItem then
		return
	end
	WorldItemFeedback.grabbedItem = item
	if item ~= nil and item:IsDescendantOf(Workspace) then
		WorldItemFeedback.Grab(item)
	end
end

-- No reply packet exists for eating, so a Hunger rise right after a local eat request
-- is the success signal; rises from joins, respawns and other sources stay silent.
function WorldItemFeedback.OnHungerChanged(): ()
	local value = localPlayer:GetAttribute(HUDConfig.VITALS.HUNGER_ATTRIBUTE)
	local hunger = if type(value) == "number" then value else nil
	local previous = WorldItemFeedback.lastHunger
	WorldItemFeedback.lastHunger = hunger
	if hunger == nil or previous == nil or hunger <= previous then
		return
	end
	local config = WorldItemFeedback.CONFIG.EAT
	if os.clock() - lastEatRequestedAt > config.CONFIRM_WINDOW_SECONDS then
		return
	end
	lastEatRequestedAt = -math.huge
	WorldItemFeedback.SoundCues.play(config.CUE)
end

local function isVisualEffect(instance: Instance): boolean
	return instance:IsA("LayerCollector")
		or instance:IsA("ParticleEmitter")
		or instance:IsA("Beam")
		or instance:IsA("Trail")
		or instance:IsA("Light")
		or instance:IsA("Highlight")
		or instance:IsA("Fire")
		or instance:IsA("Smoke")
		or instance:IsA("Sparkles")
end

-- Switches a visual effect on or off, returning how it was. Nil for anything else.
local function setVisualEffectEnabled(instance: Instance, enabled: boolean): boolean?
	local previous: boolean? = nil
	if instance:IsA("LayerCollector") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("ParticleEmitter") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Beam") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Trail") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Light") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Highlight") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Fire") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Smoke") then
		previous = instance.Enabled
		instance.Enabled = enabled
	elseif instance:IsA("Sparkles") then
		previous = instance.Enabled
		instance.Enabled = enabled
	end
	return previous
end

-- Removes the stand-in and shows the real item again. Nothing was written to the real item's
-- parts, so it is already exactly where Roblox shows the server's copy.
function ReleasePresentationController.Clear()
	if ReleasePresentationController.connection then
		ReleasePresentationController.connection:Disconnect()
		ReleasePresentationController.connection = nil
	end
	local presentation = ReleasePresentationController.presentation
	ReleasePresentationController.presentation = nil
	if presentation == nil then
		return
	end
	for part, modifier in presentation.hiddenParts do
		part.LocalTransparencyModifier = modifier
	end
	for decal, modifier in presentation.hiddenDecals do
		decal.LocalTransparencyModifier = modifier
	end
	for effect, enabled in presentation.hiddenEffects do
		-- Restore only what this client switched off; a change from the server meanwhile wins.
		if setVisualEffectEnabled(effect, enabled) == true then
			setVisualEffectEnabled(effect, true)
		end
	end
	presentation.standIn:Destroy()
	if hoverSuppressedItem == presentation.item then
		hoverSuppressedUntil = os.clock()
	end
end

-- Ends the presentation only if it is for this item (a grab of it, or a reset of its drag);
-- another item's fall finishes on its own.
function ReleasePresentationController.ClearFor(item: BasePart?)
	local presentation = ReleasePresentationController.presentation
	if item ~= nil and presentation ~= nil and presentation.item == item then
		ReleasePresentationController.Clear()
	end
end

-- Behaviour and sound stay with the real item. Visual effects and labels move with the
-- stand-in (the real item's are switched off meanwhile); the Humanoid stays, inert, so
-- clothing still draws.
local STAND_IN_STRIPPED_CLASSES = table.freeze({
	"LuaSourceContainer",
	"Sound",
	"ProximityPrompt",
	"ClickDetector",
	"Animator",
	"JointInstance",
	"Constraint",
	"WeldConstraint",
	"NoCollisionConstraint",
})

local function isStrippedFromStandIn(instance: Instance): boolean
	for _, className in STAND_IN_STRIPPED_CLASSES do
		if instance:IsA(className) then
			return true
		end
	end
	return false
end

-- A local, inert copy of the carried item (the part, or its whole model). Each stand-in part
-- is paired with the real part it copies, and the real item's visual effects are listed.
-- Nil if the item can't be copied exactly.
local function createReleaseStandIn(root: Instance): (Instance?, { BasePart }, { BasePart }, { Instance })
	if not root.Archivable then
		return nil, {}, {}, {}
	end
	local copy = root:Clone()
	local real = root:GetDescendants()
	local copied = copy:GetDescendants()
	if #real ~= #copied then
		copy:Destroy()
		return nil, {}, {}, {}
	end
	table.insert(real, 1, root)
	table.insert(copied, 1, copy)
	local realParts: { BasePart } = {}
	local standInParts: { BasePart } = {}
	local realEffects: { Instance } = {}
	local stripped: { Instance } = {}
	for index, instance in copied do
		local original = real[index]
		if instance.ClassName ~= original.ClassName or instance.Name ~= original.Name then
			copy:Destroy()
			return nil, {}, {}, {}
		end
		-- No tags or attributes, so no system mistakes the copy for a world item.
		for _, tag in CollectionService:GetTags(instance) do
			CollectionService:RemoveTag(instance, tag)
		end
		for name in instance:GetAttributes() do
			instance:SetAttribute(name, nil)
		end
		if isStrippedFromStandIn(instance) then
			table.insert(stripped, instance)
		elseif instance:IsA("BasePart") then
			instance.Anchored = true
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
			table.insert(standInParts, instance)
			table.insert(realParts, original :: BasePart)
		elseif instance:IsA("Humanoid") then
			instance.EvaluateStateMachine = false
			instance.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			instance.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		elseif isVisualEffect(original) then
			table.insert(realEffects, original)
		end
	end
	for _, instance in stripped do
		if instance.Parent ~= nil then
			instance:Destroy()
		end
	end
	return copy, realParts, standInParts, realEffects
end

function ReleasePresentationController.Begin(item: BasePart, position: Vector3, rotation: CFrame, velocity: Vector3)
	ReleasePresentationController.Clear()
	if item:GetAttribute("OriginalAnchored") == true or not item:IsDescendantOf(Workspace) then
		return
	end
	local root = getCarryableRoot(item)
	local standIn, realParts, standInParts, realEffects = createReleaseStandIn(root)
	if standIn == nil then
		return
	end
	-- Land on the item's lowest point, not a radius around its handle.
	local offset = position - item.Position
	local frame: CFrame, size: Vector3 = rotation, item.Size
	if root:IsA("Model") then
		frame, size = root:GetBoundingBox()
		frame += offset
	end
	local halfHeight = (
		math.abs(frame.RightVector.Y) * size.X
		+ math.abs(frame.UpVector.Y) * size.Y
		+ math.abs(frame.LookVector.Y) * size.Z
	) / 2
	local support = if root:IsA("Model") then math.max(0, position.Y - (frame.Position.Y - halfHeight)) else halfHeight
	-- Hide the real item here only; the stand-in draws the fall in its place.
	local hiddenParts: { [BasePart]: number } = {}
	local hiddenDecals: { [Decal]: number } = {}
	for _, part in realParts do
		hiddenParts[part] = part.LocalTransparencyModifier
		part.LocalTransparencyModifier = 1
		for _, child in part:GetChildren() do
			if child:IsA("Decal") then
				hiddenDecals[child] = child.LocalTransparencyModifier
				child.LocalTransparencyModifier = 1
			end
		end
	end

	local hiddenEffects: { [Instance]: boolean } = {}
	for _, effect in realEffects do
		local enabled = setVisualEffectEnabled(effect, false)
		if enabled ~= nil then
			hiddenEffects[effect] = enabled
		end
	end
	-- Aim and hover can't land on the hidden real item until the stand-in hands over to it.
	hoverSuppressedItem = item
	hoverSuppressedUntil = math.huge

	ReleasePresentationController.presentation = {
		item = item,
		standIn = standIn,
		realParts = realParts,
		standInParts = standInParts,
		hiddenParts = hiddenParts,
		hiddenDecals = hiddenDecals,
		hiddenEffects = hiddenEffects,
		support = support,
		position = position,
		velocity = WorldItemReleaseRules.ResolveVelocity({
			position = position,
			timestamp = os.clock(),
			velocity = velocity,
		}, RELEASE_MOTION_CONFIG),
		elapsed = 0,
		grounded = false,
		acknowledgedAt = nil,
		lastServerPosition = item.Position,
		lastFastAt = nil,
		blendOffset = nil,
		blendElapsed = 0,
	}
	local excluded: { Instance } = { root, standIn }
	local character = localPlayer.Character
	if character ~= nil then
		table.insert(excluded, character)
	end
	releaseRaycastParams.FilterDescendantsInstances = excluded
	standIn.Parent = interactionPresentationFolder

	-- This active-only prediction hides release latency; the server still validates the drop
	-- and owns all physics. It runs for at most RELEASE_PREDICTION_MAX_SECONDS plus one blend.
	ReleasePresentationController.connection = RunService.RenderStepped:Connect(function(deltaTime: number)
		local presentation = ReleasePresentationController.presentation
		if presentation == nil or presentation.item ~= item or not item:IsDescendantOf(Workspace) then
			ReleasePresentationController.Clear()
			return
		end
		local now = os.clock()
		local step = math.max(0, deltaTime)
		presentation.elapsed += step
		local acknowledgedAt = presentation.acknowledgedAt
		-- The real item is never written here, so its position is the server's copy every frame.
		local serverPosition = item.Position
		if acknowledgedAt ~= nil and step > 0 then
			local speed = (serverPosition - presentation.lastServerPosition).Magnitude / step
			if speed > GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_REST_SPEED_STUDS_PER_SECOND then
				presentation.lastFastAt = now
			end
		end
		presentation.lastServerPosition = serverPosition

		if presentation.blendOffset == nil and not presentation.grounded then
			presentation.velocity += Vector3.new(0, -Workspace.Gravity * step, 0)
			local displacement = presentation.velocity * step
			local distance = displacement.Magnitude
			if distance > VECTOR_EPSILON then
				local support = presentation.support
				local result = Workspace:Raycast(
					presentation.position,
					displacement.Unit * (distance + support),
					releaseRaycastParams
				)
				if result then
					local impactSpeed = presentation.velocity.Magnitude
					presentation.position = result.Position + result.Normal * support
					presentation.velocity = Vector3.zero
					presentation.grounded = true
					-- Once per release: grounded never resets for this presentation.
					WorldItemFeedback.Land(item, result.Position, result.Normal, impactSpeed)
				else
					presentation.position += displacement
				end
			end
		end

		if presentation.blendOffset == nil then
			local lastFastAt = presentation.lastFastAt
			if
				presentation.elapsed >= GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_MAX_SECONDS
				or WorldItemReleaseRules.CanHandOff(
					if acknowledgedAt ~= nil then now - acknowledgedAt else nil,
					presentation.grounded,
					item.Anchored,
					serverPosition.Y - presentation.position.Y,
					if lastFastAt ~= nil then now - lastFastAt else nil,
					RELEASE_HANDOFF_CONFIG
				)
			then
				presentation.blendOffset = presentation.position - serverPosition
			end
		end
		-- The stand-in copies the real item's pose (the server's, late), shifted onto the
		-- prediction; the blend shrinks the shift to nothing, following the real item.
		local offset = presentation.position - serverPosition
		local blendOffset = presentation.blendOffset
		if blendOffset ~= nil then
			presentation.blendElapsed += step
			local alpha = WorldItemReleaseRules.ResolveBlendAlpha(
				presentation.blendElapsed,
				GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_BLEND_SECONDS
			)
			if alpha >= 1 then
				ReleasePresentationController.Clear()
				return
			end
			offset = blendOffset * (1 - alpha)
		end
		for index, standInPart in presentation.standInParts do
			standInPart.CFrame = presentation.realParts[index].CFrame + offset
		end
	end)
end

-- Called when the server's reply arrives; movement seen before it was the drag, not the fall.
function ReleasePresentationController.Acknowledge()
	local presentation = ReleasePresentationController.presentation
	if presentation ~= nil and presentation.acknowledgedAt == nil then
		presentation.acknowledgedAt = os.clock()
		presentation.lastServerPosition = presentation.item.Position
	end
end

local function clearScreenDragPresentation()
	if screenRenderConnection then
		screenRenderConnection:Disconnect()
		screenRenderConnection = nil
	end
	setItemHighlight(nil, nil)
	activeScreenDragData = nil
	screenPresentedPosition = nil
end

local function beginScreenDragPresentation(item: BasePart, data: ScreenDragData, initialPosition: Vector3?)
	ReleasePresentationController.ClearFor(item)
	if screenRenderConnection then
		screenRenderConnection:Disconnect()
	end

	activeScreenDragData = data
	local resolvedInitialPosition = initialPosition or item.Position
	screenPresentedPosition = resolvedInitialPosition
	localDragMotionState = WorldItemReleaseRules.Begin(resolvedInitialPosition, os.clock())
	setItemHighlight(item, "Drag")

	-- The server remains authoritative at the configured packet rate; this active-only loop removes visual stepping locally.
	screenRenderConnection = RunService.RenderStepped:Connect(function(deltaTime)
		if activeDraggedItem ~= item or not item:IsDescendantOf(Workspace) then
			setItemHighlight(nil, nil)
			return
		end

		local presentedPosition = screenPresentedPosition or item.Position
		if not endingDrag then
			local targetPosition = getScreenDragPosition()
			if targetPosition then
				local alpha = 1 - math.exp(-GameConfig.WORLD_ITEMS.DESKTOP_DRAG_RESPONSIVENESS * math.max(deltaTime, 0))
				presentedPosition = presentedPosition:Lerp(targetPosition, math.clamp(alpha, 0, 1))
				screenPresentedPosition = presentedPosition
			end
		end
		setPresentedCFrame(item, CFrame.new(presentedPosition) * data.rotation)
	end)
end

local function clearDragState(preserveReleasePresentation: boolean?)
	clearScreenDragPresentation()
	if preserveReleasePresentation then
		hoverSuppressedUntil =
			math.max(hoverSuppressedUntil, os.clock() + GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_HANDOFF_SECONDS)
		ReleasePresentationController.Acknowledge()
	else
		ReleasePresentationController.ClearFor(activeDraggedItem)
		ReleasePresentationController.ClearFor(pendingDraggedItem)
	end
	localDragMotionState = nil
	activeDraggedItem = nil
	activeRevision = 0
	dragUsesTouch = false
	endingDrag = false
	pendingDraggedItem = nil
	pendingDragUsesTouch = false
	pendingReleaseRequested = false
	draggedFuelAtIntake = false
	pendingScreenDragData = nil
	updateInteractionTargetIndicator()
	refreshRaycastFilter()
	updateFuelIntakePresentation()
	updateGrinderVisualHitboxPresentation()
	updateMobileControls()
	updateWorldItemHover()
	dragStateChanged:Fire()
end

function InteractionController._requestEndDrag()
	local item = activeDraggedItem
	if not item or endingDrag then
		return
	end
	local finalPosition = screenPresentedPosition or getScreenDragPosition()
	local releasePosition = finalPosition or item.Position
	local releaseRotation = if activeScreenDragData ~= nil then activeScreenDragData.rotation else item.CFrame.Rotation
	local motionState = localDragMotionState
	if motionState ~= nil then
		localDragMotionState =
			WorldItemReleaseRules.Update(motionState, releasePosition, os.clock(), RELEASE_MOTION_CONFIG)
	end
	local releaseVelocity = WorldItemReleaseRules.ResolveVelocity(localDragMotionState, RELEASE_MOTION_CONFIG)
	endingDrag = true
	hoverSuppressedItem = item
	hoverSuppressedUntil = os.clock() + GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_HANDOFF_SECONDS
	Packets.WorldItemRequest.send({
		action = WorldItemAction.EndDrag,
		item = nil,
		revision = activeRevision,
		position = finalPosition,
	})
	clearScreenDragPresentation()
	ReleasePresentationController.Begin(item, releasePosition, releaseRotation, releaseVelocity)
	updateMobileControls()
end

function InteractionController._requestStoreDraggedItem()
	if
		InteractionController._canUseWorldActions()
		and activeDraggedItem
		and isStorable(activeDraggedItem)
		and isSackEquipped()
	then
		Packets.SackRequest.send(storeRequestPayload)
	end
end

function InteractionController._requestStoreHoveredItem()
	if
		not InteractionController._canUseWorldActions()
		or not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or activeDraggedItem
		or pendingDraggedItem
		or not isSackEquipped()
	then
		return
	end
	local item = getDirectWorldItem(getAimViewportPosition())
	if not isStorable(item) then
		setHoveredWorldItem(nil)
		return
	end

	Packets.SackRequest.send({
		action = SackAction.StoreWorldItem,
		item = item,
	})
	setHoveredWorldItem(nil)
end

function InteractionController._requestEatItem(item: BasePart?)
	if not InteractionController._canUseWorldActions() or item == nil or not isConsumable(item) then
		return
	end
	Packets.ConsumableRequest.send({
		action = ConsumableAction.Eat,
		item = item,
	})
	lastEatRequestedAt = os.clock()
end

-- Keyboard players get the key for the hovered item in the item tag over the aim marker
-- ("[E] Pick Up"), matching what E does in _requestContextItem. Touch players have the
-- action button instead.
function InteractionController._getDesktopActionPrompt(): string?
	local prompt = HUDConfig.RETICLE.PROMPT
	local labels = HUDConfig.TOUCH_BUTTONS.LABELS
	local item = hoveredWorldItem
	if
		item == nil
		or activeDraggedItem ~= nil
		or pendingDraggedItem ~= nil
		or not isDesktopPointerAvailable()
		or DropHintRules.ResolveInput(UserInputService.PreferredInput.Name, UserInputService:GetLastInputType().Name) ~= "Keyboard"
		or not item:IsDescendantOf(Workspace)
		or not InteractionController._canUseWorldActions(item)
	then
		return nil
	end
	local key = CONTEXT_KEY_CODE.Name
	local action = InteractionController._getPickupBlockedText(item)
	if action ~= nil then
		-- The blocked reason replaces the key.
	elseif
		InteractionController._getUpgradeItemType(item) ~= nil and InteractionController._canUseUpgradeItem(item)
	then
		action = string.format(prompt.FORMAT, key, InteractionController._getUpgradeActionText(item))
	elseif InteractionController._getUpgradeItemType(item) ~= nil then
		action = InteractionController._getUpgradeRequirementText(item)
	elseif isRechargeItem(item) then
		action = string.format(prompt.FORMAT, key, labels.RECHARGE)
	elseif InteractionController._isGroundFieldItem(item) then
		action = string.format(prompt.FORMAT, key, labels.USE)
	elseif isLoadoutPickup(item) then
		action = string.format(prompt.FORMAT, key, labels.PICK_UP)
	elseif isConsumable(item) then
		action = string.format(prompt.FORMAT, key, labels.EAT)
	end
	local text = action or string.format(prompt.FORMAT, prompt.CARRY_KEY, prompt.CARRY_LABEL)
	-- The item info card's key joins the same line (the card shows no key prompt for keyboards).
	if InteractionController._getWorldItemTargetPresentation(item) ~= nil then
		text ..= prompt.SEPARATOR .. string.format(
			prompt.FORMAT,
			GameConfig.WORLD_ITEMS.INFO.KEY_CODE.Name,
			prompt.INFO_LABEL
		)
	end
	return text
end

refreshInteractionAction = function(): ()
	HelmetVisorHUDController.SetInteractionAction(InteractionController._getDesktopActionPrompt())
end

function InteractionController._requestPickupItem(item: BasePart?, revision: number?)
	if not InteractionController._canUseWorldActions(item) or item == nil or not isLoadoutPickup(item) then
		return
	end
	local revisionAttribute = item:GetAttribute("Revision")
	local resolvedRevision: number = if revision ~= nil
		then revision
		else if type(revisionAttribute) == "number" then revisionAttribute else 0
	Packets.WorldItemRequest.send({
		action = WorldItemAction.Pickup,
		item = item,
		revision = resolvedRevision,
		position = nil,
	})
end

function InteractionController._requestUseUpgradeItem(item: BasePart?, revision: number?)
	if
		not InteractionController._canUseWorldActions()
		or item == nil
		or not InteractionController._canUseUpgradeItem(item)
	then
		return
	end
	local revisionAttribute = item:GetAttribute("Revision")
	local resolvedRevision: number = if revision ~= nil
		then revision
		else if type(revisionAttribute) == "number" then revisionAttribute else 0
	Packets.WorldItemRequest.send({
		action = WorldItemAction.Use,
		item = item,
		revision = resolvedRevision,
		position = nil,
	})
end

-- Use on a Flare, Med Gel or Scanner. The request's position field carries the Flare's aim
-- point: straight ahead of the camera, flattened, at the flare's full range from the thrower.
-- The server treats it as hostile and resolves the throw itself (FieldItemRules).
function InteractionController._requestUseFieldItem(item: BasePart?, revision: number?)
	local kind = InteractionController._getFieldItemKind(item)
	if not InteractionController._canUseWorldActions() or item == nil or kind == nil then
		return
	end
	local aim: Vector3? = nil
	if kind == "Flare" then
		local character = localPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local camera = Workspace.CurrentCamera
		if root == nil or not root:IsA("BasePart") or camera == nil then
			return
		end
		local flare = GameConfig.FIELD_ITEMS.FLARE
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 1e-3 then
			-- Looking straight down or up: throw the way the character faces.
			local facing = root.CFrame.LookVector
			flat = Vector3.new(facing.X, 0, facing.Z)
		end
		if flat.Magnitude < 1e-3 then
			return
		end
		aim = root.Position + Vector3.yAxis * flare.ORIGIN_HEIGHT_STUDS + flat.Unit * flare.MAX_RANGE_STUDS
	end
	local revisionAttribute = item:GetAttribute("Revision")
	local resolvedRevision: number = if revision ~= nil
		then revision
		else if type(revisionAttribute) == "number" then revisionAttribute else 0
	Packets.WorldItemRequest.send({
		action = WorldItemAction.Use,
		item = item,
		revision = resolvedRevision,
		position = aim,
	})
end

function InteractionController._requestRechargeItem(item: BasePart?, revision: number?)
	if not InteractionController._canUseWorldActions() or item == nil or not isRechargeItem(item) then
		return
	end
	local revisionAttribute = item:GetAttribute("Revision")
	local resolvedRevision: number = if revision ~= nil
		then revision
		else if type(revisionAttribute) == "number" then revisionAttribute else 0
	rechargeRequestSequence = (rechargeRequestSequence + 1) % RECHARGE_SEQUENCE_MODULUS
	Packets.RangedRechargeRequest.send({
		sequence = rechargeRequestSequence,
		item = item,
		revision = resolvedRevision,
	})
end

function InteractionController._requestContextItem(item: BasePart?, revision: number?)
	if InteractionController._canUseUpgradeItem(item) then
		InteractionController._requestUseUpgradeItem(item, revision)
	elseif isRechargeItem(item) then
		InteractionController._requestRechargeItem(item, revision)
	elseif InteractionController._isFieldItem(item) then
		InteractionController._requestUseFieldItem(item, revision)
	elseif isLoadoutPickup(item) then
		InteractionController._requestPickupItem(item, revision)
	elseif isConsumable(item) then
		InteractionController._requestEatItem(item)
	end
end

function InteractionController._requestContextHoveredItem()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or pendingDraggedItem ~= nil
	then
		return
	end

	if activeDraggedItem ~= nil and not dragUsesTouch then
		InteractionController._requestContextItem(activeDraggedItem, activeRevision)
		return
	end

	local item = getDirectWorldItem(getAimViewportPosition())
	if
		not InteractionController._canUseUpgradeItem(item)
		and not isRechargeItem(item)
		and not InteractionController._isGroundFieldItem(item)
		and not isLoadoutPickup(item)
		and not isConsumable(item)
	then
		setHoveredWorldItem(nil)
		return
	end
	InteractionController._requestContextItem(item, nil)
	setHoveredWorldItem(nil)
end

function InteractionController._requestContextDraggedItem()
	if UserInputService.TouchEnabled and dragUsesTouch then
		InteractionController._requestContextItem(activeDraggedItem, activeRevision)
	end
end

function InteractionController._requestDropLastItem()
	if
		InteractionController._canUseWorldActions()
		and not activeDraggedItem
		and not pendingDraggedItem
		and isSackEquipped()
	then
		Packets.SackRequest.send(dropLastRequestPayload)
	end
end

function InteractionController.RequestHeldItemDrop()
	if
		not InteractionController._canUseWorldActions()
		or activeDraggedItem
		or pendingDraggedItem
		or isCraftingActive()
	then
		return
	end
	if isSackEquipped() then
		InteractionController._requestDropLastItem()
	elseif InteractionController.IsEquippedLoadoutItemDroppable() then
		Packets.LoadoutDropRequest.send(true)
	end
end

function InteractionController._requestBeginDrag(item: BasePart, usesTouch: boolean, hitPosition: Vector3?)
	if not InteractionController._canUseWorldActions(item) or activeDraggedItem or pendingDraggedItem then
		return
	end
	stopMiningHold(true)
	swingRevision += 1
	setCurrentMiningAim(nil)
	local revisionAttribute = item:GetAttribute("Revision")
	local revision = if type(revisionAttribute) == "number" then revisionAttribute else 0
	pendingDraggedItem = item
	pendingDragUsesTouch = usesTouch
	pendingReleaseRequested = false
	pendingScreenDragData = if hitPosition then createScreenDragData(item, hitPosition, usesTouch) else nil
	dragStateChanged:Fire()
	setHoveredWorldItem(nil)
	updateInteractionTargetIndicator()
	setItemHighlight(item, "Drag")
	Packets.WorldItemRequest.send({
		action = WorldItemAction.BeginDrag,
		item = item,
		revision = revision,
		position = nil,
	})
end

function InteractionController._activatePrimaryInteract(): ()
	if InteractionController._touchMiningActivation ~= nil then
		return
	end
	local craftingActive = isCraftingActive()
	if
		not UserInputService.TouchEnabled
		or UserInputService:GetFocusedTextBox() ~= nil
		or isCinematicActive()
		or (craftingActive and not isCraftingOutputInteractionActive())
	then
		return
	end

	if activeDraggedItem ~= nil then
		if draggedFuelAtIntake then
			InteractionController._requestEndDrag()
		elseif
			-- Keep in step with updateMobileControls' Drop Item rule.
			isRechargeItem(activeDraggedItem)
			or InteractionController._isFieldItem(activeDraggedItem)
			or InteractionController._canUseUpgradeItem(activeDraggedItem)
			or isLoadoutPickup(activeDraggedItem)
			or isConsumable(activeDraggedItem)
		then
			InteractionController._requestContextDraggedItem()
		else
			InteractionController._requestEndDrag()
		end
		return
	elseif pendingDraggedItem ~= nil then
		if pendingDragUsesTouch then
			pendingReleaseRequested = true
			updateMobileControls()
		end
		return
	end

	local worldItem, hitPosition = getDirectWorldItem(getAimViewportPosition())
	if worldItem ~= nil then
		if InteractionController._canUseUpgradeItem(worldItem) then
			InteractionController._requestUseUpgradeItem(worldItem, nil)
			setHoveredWorldItem(nil)
			return
		end
		InteractionController._requestBeginDrag(worldItem, true, hitPosition)
		return
	elseif craftingActive then
		return
	end

	if UpgradeCatalog.IsPickaxe(getEquippedItemType() or "") then
		requestMiningSwing(true)
		return
	end
	primaryToolTap:Fire()
end

function InteractionController._isTouchMiningUIBlocked(button: GuiButton): boolean
	local playerGui = localPlayerGui
	if playerGui == nil or not button:IsDescendantOf(playerGui) or not button.Active then
		return true
	end
	local current: Instance? = button
	while current ~= nil and current ~= playerGui do
		if (current:IsA("GuiObject") and not current.Visible) or (current:IsA("ScreenGui") and not current.Enabled) then
			return true
		end
		current = current.Parent
	end
	return GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() ~= nil
end

-- A touch hold on the primary button with a non-pickaxe tool (knife, rifle) goes to the
-- tool's controller, which repeats its attack until the touch ends. Pickaxes use the mining
-- hold above; world items keep pickup and carry on Activated. A claimed hold marks the touch
-- like a mining hold does, so its release doesn't run the tap path as well.
function InteractionController._beginTouchPrimaryHold(button: GuiButton, input: InputObject): ()
	if
		input.UserInputType ~= Enum.UserInputType.Touch
		or UpgradeCatalog.IsPickaxe(getEquippedItemType() or "")
		or isCraftingActive()
		or isCinematicActive()
		or activeDraggedItem ~= nil
		or pendingDraggedItem ~= nil
		or InteractionController._isTouchMiningUIBlocked(button)
		or getDirectWorldItem(getAimViewportPosition()) ~= nil
	then
		return
	end
	for _, handler in primaryToolHoldHandlers do
		if handler(input) then
			InteractionController._touchMiningActivation = input
			return
		end
	end
end

function InteractionController._beginTouchMining(button: GuiButton, input: InputObject): ()
	if
		input.UserInputType ~= Enum.UserInputType.Touch
		or InteractionController._touchMiningInput ~= nil
		or not isMiningActionAvailable()
		or InteractionController._isTouchMiningUIBlocked(button)
	then
		return
	end
	-- Keep pickup/carry/drop on Activated, even when a pickaxe is equipped.
	local worldItem = getDirectWorldItem(getAimViewportPosition())
	if worldItem ~= nil then
		return
	end
	refreshCurrentMiningAim()
	-- Only ore starts a hold; an enemy-targeted tap keeps the one-shot path on Activated,
	-- so its buffered combat swing isn't discarded by hold cleanup.
	if currentMiningAim == nil then
		return
	end
	InteractionController._touchMiningInput = input
	InteractionController._touchMiningActivation = input
	local connections = InteractionController._touchMiningConnections
	local function stopIfBlocked(): ()
		if InteractionController._isTouchMiningUIBlocked(button) then
			InteractionController._stopTouchMining()
		end
	end
	-- Only the button's own ancestry can hide it; watching all of PlayerGui is too costly per press.
	local ancestor: Instance? = button
	while ancestor ~= nil and ancestor ~= localPlayerGui do
		if ancestor:IsA("GuiObject") then
			table.insert(connections, ancestor:GetPropertyChangedSignal("Visible"):Connect(stopIfBlocked))
		elseif ancestor:IsA("ScreenGui") then
			table.insert(connections, ancestor:GetPropertyChangedSignal("Enabled"):Connect(stopIfBlocked))
		end
		ancestor = ancestor.Parent
	end
	table.insert(connections, button:GetPropertyChangedSignal("Active"):Connect(stopIfBlocked))
	table.insert(connections, button.AncestryChanged:Connect(stopIfBlocked))
	local function stop(): ()
		InteractionController._stopTouchMining()
	end
	table.insert(connections, GuiService.MenuOpened:Connect(stop))
	table.insert(connections, UserInputService.TextBoxFocused:Connect(stop))
	table.insert(
		connections,
		input:GetPropertyChangedSignal("UserInputState"):Connect(function(): ()
			if
				input.UserInputState == Enum.UserInputState.End
				or input.UserInputState == Enum.UserInputState.Cancel
			then
				InteractionController._stopTouchMining(input.UserInputState == Enum.UserInputState.End)
			end
		end)
	)
	miningHeld = true
	requestMiningSwing(true)
end

function InteractionController._findGuiButton(gameHUD: Instance, names: { string }): GuiButton?
	for _, name in names do
		local instance = gameHUD:FindFirstChild(name, true)
		if instance and instance:IsA("GuiButton") then
			return instance
		end
	end
	return nil
end

function InteractionController._ensureInteractButton(gameHUD: Instance): GuiButton?
	local existing = gameHUD:FindFirstChild(INTERACT_BUTTON_NAME, true)
	local button: GuiButton
	if existing and existing:IsA("GuiButton") and existing:GetAttribute("RepoMobileActionButton") == true then
		button = existing
	else
		if existing then
			existing:Destroy()
		end
		button = Instance.new("TextButton")
		button.Name = INTERACT_BUTTON_NAME
	end
	button.Parent = gameHUD
	button.Visible = false

	button.Selectable = false
	VisualSystem.StyleMobileActionButton(button)
	VisualSystem.BindMobileActionToJump(button, "Right")
	setButtonText(button, HUDConfig.TOUCH_BUTTONS.LABELS.INTERACT)
	button:SetAttribute("CraftingOutputAction", true)

	if button:GetAttribute("PrimaryInteractInputBound") ~= true then
		button:SetAttribute("PrimaryInteractInputBound", true)
		button:SetAttribute("MiningInputBound", nil)
		button.Activated:Connect(InteractionController._activatePrimaryInteract)
	end
	return button
end

function InteractionController._tryBindHudControls(playerGui: PlayerGui): boolean
	local gameHUD = playerGui:FindFirstChild(GAME_HUD_NAME)
	if not gameHUD then
		return false
	end

	if not dropButton or not dropButton:IsDescendantOf(gameHUD) then
		dropButton = InteractionController._findGuiButton(gameHUD, DROP_BUTTON_NAMES)
		if dropButton then
			dropButton:SetAttribute("CraftingOutputAction", true)
			dropButton:SetAttribute("LunarSecondary", true)
			VisualSystem.BindMobileActionToJump(dropButton, "Above")
			setButtonText(dropButton, HUDConfig.TOUCH_BUTTONS.LABELS.DROP_ITEM)
			dropButton.Activated:Connect(InteractionController._requestEndDrag)
		end
	end
	if not storeButton or not storeButton:IsDescendantOf(gameHUD) then
		storeButton = InteractionController._findGuiButton(gameHUD, STORE_BUTTON_NAMES)
		if storeButton then
			storeButton:SetAttribute("CraftingOutputAction", true)
			storeButton:SetAttribute("LunarSecondary", true)
			VisualSystem.BindMobileActionToJump(storeButton, "Secondary")
			setButtonText(storeButton, HUDConfig.TOUCH_BUTTONS.LABELS.STORE)
			storeButton.Activated:Connect(InteractionController._requestStoreDraggedItem)
		end
	end
	if not dropLastButton or not dropLastButton:IsDescendantOf(gameHUD) then
		dropLastButton = InteractionController._findGuiButton(gameHUD, DROP_LAST_BUTTON_NAMES)
		if dropLastButton then
			dropLastButton:SetAttribute("LunarSecondary", true)
			VisualSystem.BindMobileActionToJump(dropLastButton, "Secondary")
			dropLastButton.Activated:Connect(InteractionController.RequestHeldItemDrop)
		end
	end
	if not eatButton or not eatButton:IsDescendantOf(gameHUD) then
		eatButton = InteractionController._findGuiButton(gameHUD, EAT_BUTTON_NAMES)
		if eatButton then
			eatButton.Activated:Connect(InteractionController._requestContextDraggedItem)
		end
	end
	if not mineButton or not mineButton:IsDescendantOf(gameHUD) then
		mineButton = InteractionController._ensureInteractButton(gameHUD)
		primaryToolButton = mineButton
		local button = mineButton
		if button ~= nil and button:GetAttribute("TouchMiningInputBound") ~= true then
			button:SetAttribute("TouchMiningInputBound", true)
			button.InputBegan:Connect(function(input: InputObject): ()
				if
					input.UserInputType == Enum.UserInputType.Touch
					and InteractionController._touchMiningInput == nil
				then
					InteractionController._touchMiningActivation = nil
				end
				InteractionController._beginTouchMining(button, input)
				InteractionController._beginTouchPrimaryHold(button, input)
			end)
		end
	end
	updateMobileControls()
	return dropButton ~= nil and storeButton ~= nil and dropLastButton ~= nil and eatButton ~= nil and mineButton ~= nil
end

function InteractionController._watchHudControls(playerGui: PlayerGui)
	playerGui.DescendantAdded:Connect(function(instance)
		if
			instance.Name == GAME_HUD_NAME
			or instance.Name == DROP_BUTTON_NAMES[1]
			or instance.Name == DROP_BUTTON_NAMES[2]
			or instance.Name == STORE_BUTTON_NAMES[1]
			or instance.Name == STORE_BUTTON_NAMES[2]
			or instance.Name == DROP_LAST_BUTTON_NAMES[1]
			or instance.Name == DROP_LAST_BUTTON_NAMES[2]
			or instance.Name == EAT_BUTTON_NAMES[1]
			or instance.Name == EAT_BUTTON_NAMES[2]
			or instance.Name == INTERACT_BUTTON_NAME
		then
			task.defer(InteractionController._tryBindHudControls, playerGui)
		end
	end)

	task.spawn(function()
		local gameHUD = playerGui:WaitForChild(GAME_HUD_NAME)
		while not InteractionController._tryBindHudControls(playerGui) do
			gameHUD.DescendantAdded:Wait()
		end
	end)
end

function InteractionController._handlePrimaryInput(input: InputObject)
	local viewportPosition = getViewportPosition(input)

	if activeDraggedItem or pendingDraggedItem then
		return
	end

	local worldItem, hitPosition = getDirectWorldItem(viewportPosition)
	if worldItem then
		InteractionController._requestBeginDrag(worldItem, false, hitPosition)
		return
	end

	if not isCraftingActive() then
		if UpgradeCatalog.IsPickaxe(getEquippedItemType() or "") then
			miningHeld = true
			requestMiningSwing(true)
		end
	end
end

function InteractionController._getItemInfoInputKind(): ItemInfoOverlay.InputKind
	local preferredInput = UserInputService.PreferredInput
	if preferredInput == Enum.PreferredInput.Touch then
		return "Touch"
	elseif preferredInput == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	end
	return "Keyboard"
end

function InteractionController._toggleItemInfo()
	local overlay = itemInfoOverlay
	if
		overlay == nil
		or not InteractionController._isWorldItemTargetingAvailable()
		or activeDraggedItem ~= nil
		or pendingDraggedItem ~= nil
		or isCinematicActive()
	then
		if overlay ~= nil then
			overlay.Close()
		end
		return
	end

	-- Resolve from the current aim when the key is pressed instead of trusting the
	-- capped hover loop's cache. This also covers a target acquired between hover
	-- samples or while Roblox changes the preferred input to keyboard.
	local viewportPosition = getAimViewportPosition()
	local pointerBlocked = isDesktopPointerAvailable() and isPointerOverInteractiveGui()
	local item = if pointerBlocked then nil else getDirectWorldItem(viewportPosition)
	local root = getRootPart()
	if item == nil and not pointerBlocked then
		local cachedItem = hoveredWorldItem
		if cachedItem ~= nil and root ~= nil and PickupAimAssist.IsAvailable(cachedItem, root) then
			item = cachedItem
		end
	end
	if item == nil or not item:IsDescendantOf(Workspace) then
		overlay.Close()
		return
	end
	if item ~= hoveredWorldItem then
		setHoveredWorldItem(item)
	else
		InteractionController._updateItemInfoPresentation()
	end
	overlay.Toggle()
end

function InteractionController.ToggleItemInfo()
	InteractionController._toggleItemInfo()
end

function InteractionController._onTouchTap(touchPositions: { Vector2 }, gameProcessedEvent: boolean)
	-- TouchTap is a completed gesture (not a swipe). A processed tap, more than one
	-- contact, or focused text input must never leak through to gameplay activation.
	if
		gameProcessedEvent
		or #touchPositions ~= 1
		or UserInputService:GetFocusedTextBox() ~= nil
		or isCinematicActive()
		or os.clock() < itemInfoTouchSuppressUntil
	then
		return
	end
	InteractionController._activatePrimaryInteract()
end

function InteractionController._onInputBegan(input: InputObject, gameProcessedEvent: boolean): ()
	-- World touches start a new gesture; processed button touches clear their
	-- consumed activation in the button handler, independent of event order.
	if
		not gameProcessedEvent
		and input.UserInputType == Enum.UserInputType.Touch
		and InteractionController._touchMiningInput == nil
	then
		InteractionController._touchMiningActivation = nil
	end
	if isCinematicActive() then
		return
	end
	if gameProcessedEvent then
		return
	end
	if input.KeyCode == Enum.KeyCode.ButtonR2 and isMiningActionAvailable() then
		miningHeld = true
		requestMiningSwing(true)
		return
	end
	if isCraftingActive() then
		if not isCraftingOutputInteractionActive() then
			return
		end
		if input.KeyCode == GameConfig.SACK.STORE_KEY_CODE and isReservedCraftedOutput(activeDraggedItem) then
			InteractionController._requestStoreDraggedItem()
		elseif
			(
				input.KeyCode == GameConfig.LOADOUT.DROP_KEY_CODE
				or input.KeyCode == GameConfig.LOADOUT.DROP_GAMEPAD_KEY_CODE
			) and isReservedCraftedOutput(activeDraggedItem)
		then
			InteractionController._requestEndDrag()
		elseif input.KeyCode == CONTEXT_KEY_CODE then
			InteractionController._requestContextHoveredItem()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			primaryMouseHeld = true
			InteractionController._handlePrimaryInput(input)
		end
		return
	end
	if
		input.KeyCode == GameConfig.LOADOUT.DROP_KEY_CODE
		or input.KeyCode == GameConfig.LOADOUT.DROP_GAMEPAD_KEY_CODE
	then
		InteractionController.RequestHeldItemDrop()
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightMousePending = true
		rightMouseStartedAt = os.clock()
		rightMouseMovement = 0
		return
	end

	if input.KeyCode == GameConfig.SACK.STORE_KEY_CODE then
		if activeDraggedItem then
			InteractionController._requestStoreDraggedItem()
		else
			InteractionController._requestStoreHoveredItem()
		end
		return
	end
	if input.KeyCode == CONTEXT_KEY_CODE then
		InteractionController._requestContextHoveredItem()
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryMouseHeld = true
		InteractionController._handlePrimaryInput(input)
	end
end

function InteractionController._onInputChanged(input: InputObject)
	if rightMousePending and input.UserInputType == Enum.UserInputType.MouseMovement then
		rightMouseMovement += input.Delta.Magnitude
	end
end

function InteractionController._onInputEnded(input: InputObject): ()
	if input == InteractionController._touchMiningInput then
		InteractionController._stopTouchMining(input.UserInputState == Enum.UserInputState.End)
	end
	if input.KeyCode == Enum.KeyCode.ButtonR2 then
		stopMiningHold(false)
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryMouseHeld = false
		stopMiningHold(false)
		if activeDraggedItem and not dragUsesTouch then
			InteractionController._requestEndDrag()
		elseif pendingDraggedItem and not pendingDragUsesTouch then
			setItemHighlight(nil, nil)
		end
		return
	end

	if input.UserInputType ~= Enum.UserInputType.MouseButton2 or not rightMousePending then
		return
	end
	local elapsed = os.clock() - rightMouseStartedAt
	local isQuickClick = elapsed <= GameConfig.SACK.QUICK_RIGHT_CLICK_SECONDS
		and rightMouseMovement <= GameConfig.SACK.QUICK_RIGHT_CLICK_MAX_MOVEMENT
	rightMousePending = false
	if isQuickClick then
		InteractionController._requestDropLastItem()
	end
end

function InteractionController._showPickupFeedback(reason: number): ()
	HUDNotificationSources.Publish(HUDNotificationSources.DragRefusal(reason))
	local feedback = GameConfig.WORLD_ITEMS.PICKUP_FEEDBACK
	local text: string? = nil
	if reason ~= Network.DragReason.None then
		local copy: { [string]: string } = feedback.DRAG_REASONS
		for name, code in Network.DragReason do
			if reason == code then
				text = copy[name]
				break
			end
		end
	end
	if text then
		-- Client-local presentation only; the result handler supplies the server's decision.
		local revision = localPlayer:GetAttribute(feedback.REVISION_ATTRIBUTE_NAME)
		localPlayer:SetAttribute(feedback.TEXT_ATTRIBUTE_NAME, text)
		localPlayer:SetAttribute(
			feedback.REVISION_ATTRIBUTE_NAME,
			if type(revision) == "number" then revision + 1 else 1
		)
	end
end

function InteractionController._onDragState(data: DragStateData): ()
	-- An equip/use refusal can still acknowledge the item we are carrying.
	if data.reason ~= Network.DragReason.None then
		InteractionController._showPickupFeedback(data.reason)
	end
	local item = data.item
	if data.accepted and item and item:IsA("BasePart") then
		local acceptedPosition = data.position
		if
			acceptedPosition ~= nil
			and (
				typeof(acceptedPosition) ~= "Vector3"
				or not (
					acceptedPosition.X > -math.huge
					and acceptedPosition.X < math.huge
					and acceptedPosition.Y > -math.huge
					and acceptedPosition.Y < math.huge
					and acceptedPosition.Z > -math.huge
					and acceptedPosition.Z < math.huge
				)
			)
		then
			acceptedPosition = nil
		end
		ReleasePresentationController.ClearFor(item)
		local previousItem = activeDraggedItem
		local previousUsesTouch = dragUsesTouch
		local previousScreenDragData = activeScreenDragData
		local previousPresentedPosition = screenPresentedPosition
		local matchedPendingItem = pendingDraggedItem == item
		local shouldReleaseAcceptedDrag = matchedPendingItem and pendingReleaseRequested
		activeDraggedItem = item
		activeRevision = data.revision
		endingDrag = false
		if matchedPendingItem then
			dragUsesTouch = pendingDragUsesTouch
		elseif previousItem == item then
			dragUsesTouch = previousUsesTouch
		else
			dragUsesTouch = false
		end

		local nextScreenDragData: ScreenDragData? = nil
		if matchedPendingItem then
			nextScreenDragData = pendingScreenDragData
		elseif previousItem == item then
			nextScreenDragData = previousScreenDragData
		end
		nextScreenDragData = nextScreenDragData or createScreenDragData(item, item.Position, dragUsesTouch)
		local camera = Workspace.CurrentCamera
		if previousItem ~= item and nextScreenDragData and acceptedPosition and camera then
			-- The server may lift a newly grabbed ragdoll before its physical pose
			-- replicates. Keep that recovery in the hold frame as the camera turns.
			nextScreenDragData.cameraOffset =
				camera.CFrame:VectorToObjectSpace(acceptedPosition - nextScreenDragData.initialPosition)
		end

		pendingDraggedItem = nil
		pendingDragUsesTouch = false
		pendingReleaseRequested = false
		pendingScreenDragData = nil
		updateInteractionTargetIndicator()
		refreshRaycastFilter()
		updateFuelIntakePresentation()
		updateGrinderVisualHitboxPresentation()
		updateMobileControls()

		if nextScreenDragData then
			local initialPosition = if previousItem == item then previousPresentedPosition else acceptedPosition
			beginScreenDragPresentation(item, nextScreenDragData, initialPosition)
		else
			clearScreenDragPresentation()
			localDragMotionState = WorldItemReleaseRules.Begin(item.Position, os.clock())
		end

		if shouldReleaseAcceptedDrag then
			InteractionController._requestEndDrag()
		elseif not dragUsesTouch and not primaryMouseHeld then
			InteractionController._requestEndDrag()
		end
		dragStateChanged:Fire()
		return
	end

	clearDragState(endingDrag and data.reason == Network.DragReason.None)
end

function InteractionController.Init()
	if
		GameConfig.WORLD_ITEMS.PICKUP_AIM_ASSIST_DESKTOP_RADIUS_PIXELS <= 0
		or GameConfig.WORLD_ITEMS.PICKUP_AIM_ASSIST_TOUCH_RADIUS_PIXELS < GameConfig.WORLD_ITEMS.PICKUP_AIM_ASSIST_DESKTOP_RADIUS_PIXELS
		or not WorldItemReleaseRules.IsConfigValid(RELEASE_MOTION_CONFIG)
		or GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_HANDOFF_SECONDS < 0
		or GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_HANDOFF_SECONDS
			> GameConfig.WORLD_ITEMS.RELEASE_PREDICTION_MAX_SECONDS
	then
		error("[InteractionController] World-item interaction configuration is invalid", 2)
	end
	for _, candidate in CollectionService:GetTagged(WORLD_ITEM_TAG) do
		if candidate:IsA("BasePart") then
			PickupAimAssist.targets[candidate] = true
		end
	end
	CollectionService:GetInstanceAddedSignal(WORLD_ITEM_TAG):Connect(function(candidate: Instance)
		if candidate:IsA("BasePart") then
			PickupAimAssist.targets[candidate] = true
		end
	end)
	CollectionService:GetInstanceRemovedSignal(WORLD_ITEM_TAG):Connect(function(candidate: Instance)
		if candidate:IsA("BasePart") then
			PickupAimAssist.targets[candidate] = nil
		end
	end)

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ swingAnimation })
		end)
	end)

	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	localPlayerGui = playerGui
	local mountedItemInfoOverlay = ItemInfoOverlay.Mount(playerGui, InteractionController._toggleItemInfo, function()
		itemInfoTouchSuppressUntil = os.clock() + ITEM_INFO_CONFIG.TOUCH_PRIMARY_SUPPRESSION_SECONDS
	end, HelmetVisorHUDController.GetCrosshairAbsoluteCenter, HelmetVisorHUDController.SetInteractionTargetSuppressed)
	itemInfoOverlay = mountedItemInfoOverlay
	mountedItemInfoOverlay.SetInputKind(InteractionController._getItemInfoInputKind())
	local tutorialConfig = GameConfig.FOUNDATION.TUTORIAL
	local function updateItemInfoSuppression()
		mountedItemInfoOverlay.SetSuppressed(
			isCinematicActive()
				or localPlayer:GetAttribute(tutorialConfig.CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME) == true
				or localPlayer:GetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN) == true
		)
	end
	updateItemInfoSuppression()
	refreshRaycastFilter()
	InteractionController._watchHudControls(playerGui)

	UserInputService.InputBegan:Connect(InteractionController._onInputBegan)
	UserInputService.InputChanged:Connect(InteractionController._onInputChanged)
	UserInputService.InputEnded:Connect(InteractionController._onInputEnded)
	UserInputService.TouchTap:Connect(InteractionController._onTouchTap)
	UserInputService.WindowFocusReleased:Connect(function()
		primaryMouseHeld = false
		stopMiningHold(true)
		rightMousePending = false
		setHoveredWorldItem(nil)
		if activeDraggedItem and not dragUsesTouch then
			InteractionController._requestEndDrag()
		end
	end)
	Packets.DragState.listen(InteractionController._onDragState)
	dragStateChanged.Event:Connect(WorldItemFeedback.OnDragStateChanged)
	-- Seeded here so the first replicated Hunger (join, respawn) never counts as eating.
	local hunger = localPlayer:GetAttribute(HUDConfig.VITALS.HUNGER_ATTRIBUTE)
	WorldItemFeedback.lastHunger = if type(hunger) == "number" then hunger else nil
	localPlayer:GetAttributeChangedSignal(HUDConfig.VITALS.HUNGER_ATTRIBUTE):Connect(WorldItemFeedback.OnHungerChanged)
	WorldItemFeedback.EffectPool.warm({
		WorldItemFeedback.CONFIG.ITEM_LAND.EFFECT,
		WorldItemFeedback.CONFIG.ITEM_GRAB.EFFECT,
	})

	local function updateInteractionPresentation()
		updateFuelIntakePresentation()
		updateGrinderVisualHitboxPresentation()
		updateMobileControls()
	end
	local function updateActionAvailability()
		if isMiningActionAvailable() then
			refreshCurrentMiningAim()
		else
			resetMiningState()
		end
		updateInteractionPresentation()
		updateWorldItemHover()
	end
	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(function(): ()
		InteractionController._stopTouchMining()
		updateActionAvailability()
	end)
	for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
		localPlayer:GetAttributeChangedSignal(`HotbarSlot{slot}ItemType`):Connect(updateInteractionPresentation)
	end
	localPlayer
		:GetAttributeChangedSignal(UpgradeCatalog.GetOxygenTierAttributeName())
		:Connect(updateInteractionPresentation)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.GENERATOR.HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER)
		:Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("SackCount"):Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("SackCapacity"):Connect(updateInteractionPresentation)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.RUN_OPENING.PICKAXES.CLAIMED_ATTRIBUTE_NAME)
		:Connect(updateInteractionPresentation)
	Workspace:GetAttributeChangedSignal(GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME)
		:Connect(updateInteractionPresentation)
	Workspace:GetAttributeChangedSignal(GameConfig.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME)
		:Connect(updateInteractionPresentation)
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		localPlayer
			:GetAttributeChangedSignal(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
			:Connect(updateInteractionPresentation)
		localPlayer
			:GetAttributeChangedSignal(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id))
			:Connect(updateInteractionPresentation)
	end
	localPlayer
		:GetAttributeChangedSignal(GameConfig.SACK.TOP_ITEM_TYPE_ATTRIBUTE_NAME)
		:Connect(updateInteractionPresentation)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.SACK.TOP_IS_FUEL_ATTRIBUTE_NAME)
		:Connect(updateInteractionPresentation)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.SACK.TOP_FUEL_VALUE_ATTRIBUTE_NAME)
		:Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateActionAvailability)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateActionAvailability)
	localPlayer
		:GetAttributeChangedSignal(tutorialConfig.CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME)
		:Connect(updateItemInfoSuppression)
	localPlayer:GetAttributeChangedSignal(HUDConfig.ATTRIBUTES.PANEL_OPEN):Connect(updateItemInfoSuppression)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME):Connect(function()
		if isCraftingActive() and not isCraftingOutputInteractionActive() then
			primaryMouseHeld = false
			rightMousePending = false
			stopMiningHold(true)
			clearDragState()
			setHoveredWorldItem(nil)
		end
		updateActionAvailability()
	end)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME):Connect(function()
		if isCraftingActive() and not isCraftingOutputInteractionActive() then
			primaryMouseHeld = false
			rightMousePending = false
			stopMiningHold(true)
			clearDragState()
			setHoveredWorldItem(nil)
		end
		updateActionAvailability()
	end)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME):Connect(function()
		if not isCraftingOutputInteractionActive() and isCraftingActive() then
			primaryMouseHeld = false
			stopMiningHold(true)
			if activeDraggedItem ~= nil and isReservedCraftedOutput(activeDraggedItem) then
				InteractionController._requestEndDrag()
			elseif pendingDraggedItem ~= nil and isReservedCraftedOutput(pendingDraggedItem) then
				pendingReleaseRequested = true
			else
				clearDragState()
			end
			setHoveredWorldItem(nil)
		end
		updateActionAvailability()
	end)
	local function onCinematicChanged()
		if isCinematicActive() then
			InteractionController.PrepareForCinematic()
		end
		updateItemInfoSuppression()
		updateActionAvailability()
	end
	localPlayer:GetAttributeChangedSignal(CUTSCENE_LOCAL_ACTIVE_ATTRIBUTE_NAME):Connect(onCinematicChanged)
	localPlayer
		:GetAttributeChangedSignal(GameConfig.RUN_OPENING.CONSTRUCTION.CAMERA.LOCAL_ACTIVE_ATTRIBUTE)
		:Connect(onCinematicChanged)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateActionAvailability)
	Workspace:GetAttributeChangedSignal(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE):Connect(function()
		resetMiningState()
		updateWorldItemHover()
		updateActionAvailability()
	end)
	UserInputService:GetPropertyChangedSignal("MouseEnabled"):Connect(updateWorldItemHover)
	UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(updateWorldItemHover)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function()
		updateInteractionPresentation()
		updateWorldItemHover()
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		local overlay = itemInfoOverlay
		if overlay ~= nil then
			overlay.SetInputKind(InteractionController._getItemInfoInputKind())
		end
		refreshCurrentMiningAim()
		updateWorldItemHover()
		refreshInteractionAction()
	end)
	localPlayer.CharacterAdded:Connect(function()
		resetMiningState()
		cachedAnimator = nil
		cachedSwingTrack = nil
		setHoveredWorldItem(nil)
		setItemHighlight(nil, nil)
		task.defer(function()
			refreshRaycastFilter()
			refreshCurrentMiningAim()
		end)
	end)
	localPlayer.CharacterRemoving:Connect(resetMiningState)
	Workspace.DescendantAdded:Connect(function(instance)
		InteractionController._queueSelectionFilterRefresh(instance)
		if instance.Name == FUEL_INTAKE_NAME then
			updateFuelIntakePresentation()
		elseif instance.Name == GRINDER_VISUAL_HITBOX_NAME then
			updateGrinderVisualHitboxPresentation()
		end
	end)
	Workspace.DescendantRemoving:Connect(InteractionController._queueSelectionFilterRefresh)
	RunService.RenderStepped:Connect(function(deltaTime)
		hoverElapsed += deltaTime
		if hoverElapsed >= HOVER_UPDATE_INTERVAL then
			hoverElapsed %= HOVER_UPDATE_INTERVAL
			updateWorldItemHover()
		end

		miningTargetElapsed += deltaTime
		if miningTargetElapsed >= MINING_TARGET_UPDATE_INTERVAL then
			miningTargetElapsed %= MINING_TARGET_UPDATE_INTERVAL
			-- Aim assist scans the small tagged-node set at a capped rate, never every render frame.
			refreshCurrentMiningAim()
			if miningHeld and currentMiningAim then
				requestMiningSwing(false)
			end
		end
	end)
	task.defer(updateActionAvailability)
end

function InteractionController.Start()
	local updateInterval = 1 / GameConfig.WORLD_ITEMS.DRAG_UPDATE_HZ
	while true do
		task.wait(updateInterval)
		if isCinematicActive() then
			continue
		end
		if isCraftingActive() and not isCraftingOutputInteractionActive() then
			continue
		end
		local item = activeDraggedItem
		if not item then
			continue
		elseif not item:IsDescendantOf(Workspace) then
			clearDragState()
			continue
		elseif endingDrag then
			continue
		end

		local position = screenPresentedPosition or getScreenDragPosition()
		if position then
			local now = os.clock()
			local motionState = localDragMotionState
			if motionState == nil then
				motionState = WorldItemReleaseRules.Begin(item.Position, now)
			end
			if motionState ~= nil then
				localDragMotionState = WorldItemReleaseRules.Update(motionState, position, now, RELEASE_MOTION_CONFIG)
			end
			dragUpdatePayload.revision = activeRevision
			dragUpdatePayload.position = position
			Packets.WorldItemUpdate.send(dragUpdatePayload)
		end
		local fuelAtIntake = isDraggedFuelInsideIntake()
		if fuelAtIntake ~= draggedFuelAtIntake then
			draggedFuelAtIntake = fuelAtIntake
			updateMobileControls()
		end
	end
end

function InteractionController.PrepareForCinematic()
	primaryMouseHeld = false
	rightMousePending = false
	stopMiningHold(true)
	if activeDraggedItem ~= nil and not endingDrag then
		InteractionController._requestEndDrag()
	elseif pendingDraggedItem ~= nil then
		clearDragState()
	end
	setHoveredWorldItem(nil)
	setCurrentMiningAim(nil)
end

function InteractionController.IsPrimaryWorldItemTargeted(): boolean
	if activeDraggedItem ~= nil or pendingDraggedItem ~= nil then
		return true
	end
	return getDirectWorldItem(getAimViewportPosition()) ~= nil
end

function InteractionController.IsDraggingWorldItem(): boolean
	return activeDraggedItem ~= nil or pendingDraggedItem ~= nil
end

function InteractionController.SetPrimaryToolAction(source: string, label: string, available: boolean, ready: boolean)
	if available then
		local action = primaryToolActions[source]
		if action == nil then
			action = {
				label = label,
				ready = ready,
			}
			primaryToolActions[source] = action
		else
			action.label = label
			action.ready = ready
		end
	else
		primaryToolActions[source] = nil
	end
	updateMobileControls()
end

function InteractionController.OnDragStateChanged(callback: () -> ()): RBXScriptConnection
	return dragStateChanged.Event:Connect(callback)
end

function InteractionController.GetDraggedWorldItem(): (BasePart?, number?)
	return activeDraggedItem, if activeDraggedItem then activeRevision else nil
end

-- Mining owns pickaxe input and animation; melee supplies only the enemy hit attempt.
function InteractionController.HasMiningTarget(): boolean
	return currentMiningAim ~= nil
end

function InteractionController.SetPickaxeStrikeResolver(resolver: () -> (() -> ())?)
	preparePickaxeStrike = resolver
end

-- Whether the touch Drop Item button is showing; it takes the "Above" slot from Sprint.
function InteractionController.IsTouchDropShown(): boolean
	return touchDropShown
end

function InteractionController.OnTouchDropShownChanged(callback: (boolean) -> ()): RBXScriptConnection
	return touchDropShownChanged.Event:Connect(callback)
end

function InteractionController.OnPrimaryToolTap(callback: () -> ()): RBXScriptConnection
	return primaryToolTap.Event:Connect(callback)
end

-- Offers a touch press on the primary button (non-pickaxe tool, no world item targeted) to a
-- tool controller. Return true to take the hold; the controller ends it on the touch's End or
-- Cancel, or when IsPrimaryToolButtonBlocked() turns true.
function InteractionController.AddPrimaryToolHoldHandler(handler: (InputObject) -> boolean): ()
	table.insert(primaryToolHoldHandlers, handler)
end

-- True while the primary touch button can't be pressed (hidden, inactive, menu or text box).
function InteractionController.IsPrimaryToolButtonBlocked(): boolean
	local button = primaryToolButton
	return button == nil or InteractionController._isTouchMiningUIBlocked(button)
end

return InteractionController
