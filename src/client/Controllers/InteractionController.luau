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
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local MiningPresentationController = require(script.Parent.MiningPresentationController)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

type DragStateData = {
	accepted: boolean,
	item: Instance?,
	revision: number,
	reason: number,
}

type IntakeAppearance = {
	part: BasePart,
	color: Color3,
	transparency: number,
}

type DesktopDragData = {
	depth: number,
	hitOffset: Vector3,
	rotation: CFrame,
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

type TargetIndicatorPresentation = {
	text: string,
	color: Color3,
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
local CONTEXT_KEY_CODE = GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE
local SACK_STORE_PROMPT_NAME = "SackStorePrompt"
local EAT_PROMPT_NAME = GameConfig.CRAFTING.OUTPUT_CONTEXT_PROMPT_NAME
local MINE_BUTTON_NAME = "MineButton"
local VECTOR_EPSILON = 1e-4
local MINING_SEQUENCE_MODULUS = 65536
local RECHARGE_SEQUENCE_MODULUS = 65536
local DESKTOP_HOVER_UPDATE_INTERVAL = 1 / GameConfig.WORLD_ITEMS.DESKTOP_HOVER_UPDATE_HZ
local MINING_TARGET_UPDATE_INTERVAL = 1 / GameConfig.MINING.TARGET_UPDATE_HZ
local INTAKE_ACTIVE_COLOR = FUEL_INTAKE_CONFIG.ACTIVE_COLOR
local INTAKE_ACTIVE_TRANSPARENCY = FUEL_INTAKE_CONFIG.ACTIVE_TRANSPARENCY
local RESOURCE_PICKUP_FUEL_VALUES: { [string]: number } = {}
local RESOURCE_TARGET_PRESENTATIONS: { [string]: TargetIndicatorPresentation } = {}
local RESOURCE_PICKUP_TARGET_PRESENTATIONS: { [string]: TargetIndicatorPresentation } = {}
local RESOURCE_DEFINITIONS: { [string]: ResourceDefinition } = GameConfig.MINING.RESOURCES :: any

for materialName, definition in RESOURCE_DEFINITIONS do
	RESOURCE_PICKUP_FUEL_VALUES[definition.pickupItemTypes.Fragment] = definition.fuelValues.Fragment
	RESOURCE_PICKUP_FUEL_VALUES[definition.pickupItemTypes.Chunk] = definition.fuelValues.Chunk
	local materialDisplayName = string.upper(materialName)
	RESOURCE_TARGET_PRESENTATIONS[materialName] = {
		text = materialDisplayName,
		color = definition.uiColor,
	}
	RESOURCE_PICKUP_TARGET_PRESENTATIONS[definition.pickupItemTypes.Fragment] = {
		text = `{materialDisplayName} FRAGMENT`,
		color = definition.uiColor,
	}
	RESOURCE_PICKUP_TARGET_PRESENTATIONS[definition.pickupItemTypes.Chunk] = {
		text = `{materialDisplayName} CHUNK`,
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

local InteractionController = {
	Priority = 30,
}

local interactionRaycastParams = RaycastParams.new()
interactionRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
interactionRaycastParams.IgnoreWater = false

local activeDraggedItem: BasePart? = nil
local activeRevision = 0
local dragUsesTouch = false
local endingDrag = false
local pendingDraggedItem: BasePart? = nil
local pendingDragUsesTouch = false
local primaryMouseHeld = false
local pendingDesktopDragData: DesktopDragData? = nil
local activeDesktopDragData: DesktopDragData? = nil
local desktopPresentedPosition: Vector3? = nil
local desktopRenderConnection: RBXScriptConnection? = nil
local hoveredWorldItem: BasePart? = nil
local hoverElapsed = 0

local rightMousePending = false
local rightMouseStartedAt = 0
local rightMouseMovement = 0

local cachedAnimator: Animator? = nil
local cachedSwingTrack: AnimationTrack? = nil
local lastSwingAt = -math.huge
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
local activeMineTouch: InputObject? = nil
local warnedAnimationFallback = false

local dropButton: GuiButton? = nil
local storeButton: GuiButton? = nil
local dropLastButton: GuiButton? = nil
local eatButton: GuiButton? = nil
local eatButtonDefaultText: string? = nil
local mineButton: GuiButton? = nil
local sackStorePrompt: TextLabel? = nil
local sackStorePromptScale: UIScale? = nil
local sackStorePromptTween: Tween? = nil
local sackStorePromptScaleTween: Tween? = nil
local sackStorePromptShown = false
local sackStorePromptRevision = 0
local eatPrompt: TextLabel? = nil
local eatPromptDefaultText: string? = nil
local eatPromptScale: UIScale? = nil
local eatPromptTween: Tween? = nil
local eatPromptScaleTween: Tween? = nil
local eatPromptShown = false
local eatPromptRevision = 0
local intakeAppearance: IntakeAppearance? = nil
local grinderVisualHitboxAppearance: IntakeAppearance? = nil
local getMobileDragPosition: () -> Vector3?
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

local itemHighlight = Instance.new("Highlight")
itemHighlight.Enabled = false
itemHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
itemHighlight.Parent = Workspace
local dragStateChanged = Instance.new("BindableEvent")

local function isCraftingOutputInteractionActive(): boolean
	return localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
end

local function isReservedCraftedOutput(item: BasePart?): boolean
	return item ~= nil
		and item:GetAttribute("CraftedOutput") == true
		and item:GetAttribute("PickupOwnerUserId") == localPlayer.UserId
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

local function getMouseAimScreenPosition(): Vector2
	local visorAimPosition = HelmetVisorHUDController.GetAimScreenPosition()
	if visorAimPosition then
		return visorAimPosition
	end
	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

local function humanizeIdentifier(identifier: string): string
	local displayName = string.gsub(identifier, "_", " ")
	displayName = string.gsub(displayName, "(%l)(%u)", "%1 %2")
	displayName = string.gsub(displayName, "(%u)(%u%l)", "%1 %2")
	displayName = string.gsub(displayName, "%s+", " ")
	return string.upper(displayName)
end

local function getWorldItemTargetPresentation(item: BasePart): (string?, Color3?)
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
			else humanizeIdentifier(itemType)
		local corpseDisplayName = if displayName ~= "" then `{displayName} CORPSE` else "ALIEN CORPSE"
		return corpseDisplayName, color
	end

	if itemType ~= "" then
		return humanizeIdentifier(itemType), color
	end
	local loadoutItemType = item:GetAttribute("LoadoutItemType")
	if type(loadoutItemType) == "string" and loadoutItemType ~= "" then
		return humanizeIdentifier(loadoutItemType), color
	end
	if type(storedKind) == "string" and storedKind ~= "" then
		return humanizeIdentifier(storedKind), color
	end
	return nil, nil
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
	return humanizeIdentifier(oreTypeAttribute), GameConfig.MINING.PRESENTATION.TARGET_COLOR
end

local function updateInteractionTargetIndicator()
	-- A directly hovered or dragged item should not be mislabeled by ore aim assist behind it.
	local item = activeDraggedItem or pendingDraggedItem or hoveredWorldItem
	if item and item:IsDescendantOf(Workspace) then
		if interactionIndicatorSource == item and interactionIndicatorSourceKind == "WorldItem" then
			return
		end
		local text, color = getWorldItemTargetPresentation(item)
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

local function refreshRaycastFilter()
	local excluded: { Instance } = {}
	local character = localPlayer.Character
	if character then
		table.insert(excluded, character)
	end
	if activeDraggedItem then
		table.insert(excluded, getCarryableRoot(activeDraggedItem))
	end
	interactionRaycastParams.FilterDescendantsInstances = excluded
end

local function getScreenPosition(input: InputObject): Vector2
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		return getMouseAimScreenPosition()
	end
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function raycastFromScreen(screenPosition: Vector2, interactionDistance: number): RaycastResult?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if not camera or not root then
		return nil
	end

	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local rayLength = (ray.Origin - root.Position).Magnitude + interactionDistance
	return Workspace:Raycast(ray.Origin, ray.Direction * rayLength, interactionRaycastParams)
end

local function getDirectWorldItem(screenPosition: Vector2): (BasePart?, Vector3?)
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if not camera or not root then
		return nil, nil
	end

	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local result = Workspace:Raycast(
		ray.Origin,
		ray.Direction * GameConfig.WORLD_ITEMS.SELECTION_RAY_DISTANCE,
		interactionRaycastParams
	)
	if not result then
		return nil, nil
	end
	local target = resolveWorldItemHandle(result.Instance)
	local pickupOwnerUserId = if target then target:GetAttribute("PickupOwnerUserId") else nil
	if
		target
		and target:GetAttribute("State") == "World"
		and target:GetAttribute("DragOwnerUserId") == 0
		and (pickupOwnerUserId == nil or pickupOwnerUserId == 0 or pickupOwnerUserId == localPlayer.UserId)
		and (not isCraftingOutputInteractionActive() or isReservedCraftedOutput(target))
		and (target.Position - root.Position).Magnitude <= GameConfig.WORLD_ITEMS.GRAB_DISTANCE
	then
		return target, result.Position
	end
	return nil, nil
end

local function getMiningAimFromResult(result: RaycastResult?): MiningAim?
	if result == nil then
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

local function getAssistedMiningAim(screenPosition: Vector2): MiningAim?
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
				local projectedPoint, onScreen = camera:WorldToScreenPoint(center)
				local screenDistance = (Vector2.new(projectedPoint.X, projectedPoint.Y) - screenPosition).Magnitude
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

local function getMiningAim(screenPosition: Vector2): MiningAim?
	local directAim = getMiningAimFromResult(raycastFromScreen(screenPosition, GameConfig.MINING.REACH))
	return directAim or getAssistedMiningAim(screenPosition)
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
	return getEquippedItemType() == "Sack"
end

local function isCraftingActive(): boolean
	return localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
end

local function isMiningActionAvailable(): boolean
	return workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and not isCraftingActive()
		and getEquippedItemType() == "Pickaxe"
		and activeDraggedItem == nil
		and pendingDraggedItem == nil
end

local function setCurrentMiningAim(aim: MiningAim?)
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
	setCurrentMiningAim(getMiningAim(getMouseAimScreenPosition()))
end

local function nextMiningRequestSequence(): number
	miningRequestSequence = (miningRequestSequence + 1) % MINING_SEQUENCE_MODULUS
	return miningRequestSequence
end

local function sendMiningHit(sequence: number, aim: MiningAim)
	if not aim.target:IsDescendantOf(Workspace) or aim.target:GetAttribute("Stage") == "Depleted" then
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

	local aim = getMiningAim(getMouseAimScreenPosition())
	setCurrentMiningAim(aim)
	if aim == nil and not allowMiss then
		return false
	end

	local now = os.clock()
	if now - lastSwingAt < GameConfig.MINING.SWING_COOLDOWN_SECONDS then
		return false
	end
	lastSwingAt = now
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
			end
		end
	end

	MiningPresentationController.PlaySwing()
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
	local wakeDelay = math.max(0, lastSwingAt + GameConfig.MINING.SWING_COOLDOWN_SECONDS - os.clock())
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
	end)
end

requestMiningSwing = function(explicitPress: boolean)
	if not isMiningActionAvailable() then
		miningBuffered = false
		return
	end

	local remaining = lastSwingAt + GameConfig.MINING.SWING_COOLDOWN_SECONDS - os.clock()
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

local function stopMiningHold(clearBuffer: boolean)
	miningHeld = false
	activeMineTouch = nil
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

local function isLoadoutPickup(item: BasePart?): boolean
	if item == nil or item:GetAttribute("PickupToHotbar") ~= true then
		return false
	end
	local itemType = item:GetAttribute("LoadoutItemType")
	return type(itemType) == "string" and itemType ~= ""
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

local function getLoadoutPickupDisplayName(item: BasePart): string
	local itemType = item:GetAttribute("LoadoutItemType")
	if type(itemType) ~= "string" or itemType == "" then
		return "ITEM"
	end
	return humanizeIdentifier(itemType)
end

local function getButtonText(button: GuiButton): string?
	if button:IsA("TextButton") then
		return button.Text
	end
	local label = button:FindFirstChildWhichIsA("TextLabel", true)
	return if label then label.Text else nil
end

local function setButtonText(button: GuiButton, text: string)
	if button:IsA("TextButton") then
		button.Text = text
		return
	end
	local label = button:FindFirstChildWhichIsA("TextLabel", true)
	if label then
		label.Text = text
	end
end

local function findFuelIntake(): BasePart?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local intake = if gameMap then gameMap:FindFirstChild(FUEL_INTAKE_NAME) else nil
	if intake and intake:IsA("BasePart") then
		return intake
	end
	return nil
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

updateMobileControls = function()
	local dragging = activeDraggedItem ~= nil
	local draggingConsumable = isConsumable(activeDraggedItem)
	local draggingLoadoutPickup = isLoadoutPickup(activeDraggedItem)
	local draggingRechargeItem = isRechargeItem(activeDraggedItem)
	local sackEquipped = isSackEquipped()
	local touchEnabled = UserInputService.TouchEnabled
	local touchDragging = touchEnabled and dragging and dragUsesTouch
	local sackCountValue = localPlayer:GetAttribute("SackCount")
	local sackHasItems = type(sackCountValue) == "number" and sackCountValue > 0
	if dropButton then
		dropButton.Visible = touchDragging
	end
	if storeButton then
		storeButton.Visible = touchDragging and sackEquipped and isStorable(activeDraggedItem)
	end
	if eatButton then
		eatButton.Visible = touchDragging and (draggingConsumable or draggingLoadoutPickup or draggingRechargeItem)
		setButtonText(
			eatButton,
			if draggingRechargeItem
				then "RECHARGE"
				else if draggingLoadoutPickup then "PICK UP" else eatButtonDefaultText or "EAT"
		)
	end
	if dropLastButton then
		dropLastButton.Visible = touchEnabled and not dragging and sackEquipped and sackHasItems
	end
	if mineButton then
		local shouldShow = touchEnabled and isMiningActionAvailable()
		local ready = shouldShow and currentMiningAim ~= nil
		mineButton.Visible = shouldShow
		-- A visible inactive GuiButton does not sink touch input, so keep it active
		-- and gate the mining action separately while preserving the disabled styling.
		mineButton.Active = shouldShow
		mineButton.BackgroundColor3 = if ready
			then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_READY_COLOR
			else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_COLOR
		if mineButton:IsA("TextButton") then
			mineButton.TextColor3 = if ready
				then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_TEXT_COLOR
				else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_TEXT_COLOR
		end
		local stroke = mineButton:FindFirstChild("MissionControlStroke")
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = if ready
				then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_READY_STROKE_COLOR
				else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_STROKE_COLOR
		end
	end
end

local function isDesktopPointerAvailable(): boolean
	return UserInputService.MouseEnabled and UserInputService.KeyboardEnabled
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

local function setSackStorePromptVisible(visible: boolean)
	local prompt = sackStorePrompt
	if not prompt or sackStorePromptShown == visible then
		return
	end

	sackStorePromptShown = visible
	sackStorePromptRevision += 1
	local revision = sackStorePromptRevision
	if sackStorePromptTween then
		sackStorePromptTween:Cancel()
	end
	if sackStorePromptScaleTween then
		sackStorePromptScaleTween:Cancel()
	end

	local scale = sackStorePromptScale
	if visible then
		prompt.Visible = true
		prompt.TextTransparency = 1
		prompt.TextStrokeTransparency = 1
		prompt.BackgroundTransparency = 1
		if scale then
			scale.Scale = 0.96
		end

		local promptTween = TweenService:Create(
			prompt,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				BackgroundTransparency = 0.04,
				TextTransparency = 0,
				TextStrokeTransparency = 0.72,
			}
		)
		sackStorePromptTween = promptTween
		promptTween:Play()
		if scale then
			local scaleTween = TweenService:Create(
				scale,
				TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			sackStorePromptScaleTween = scaleTween
			scaleTween:Play()
		end
		return
	end

	local promptTween = TweenService:Create(
		prompt,
		TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}
	)
	sackStorePromptTween = promptTween
	promptTween:Play()
	if scale then
		local scaleTween = TweenService:Create(
			scale,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.98 }
		)
		sackStorePromptScaleTween = scaleTween
		scaleTween:Play()
	end
	task.spawn(function()
		promptTween.Completed:Wait()
		if sackStorePromptRevision == revision and not sackStorePromptShown then
			prompt.Visible = false
		end
	end)
end

local function setEatPromptVisible(visible: boolean)
	local prompt = eatPrompt
	if not prompt or eatPromptShown == visible then
		return
	end

	eatPromptShown = visible
	eatPromptRevision += 1
	local revision = eatPromptRevision
	if eatPromptTween then
		eatPromptTween:Cancel()
	end
	if eatPromptScaleTween then
		eatPromptScaleTween:Cancel()
	end

	local scale = eatPromptScale
	if visible then
		prompt.Visible = true
		prompt.TextTransparency = 1
		prompt.TextStrokeTransparency = 1
		prompt.BackgroundTransparency = 1
		if scale then
			scale.Scale = 0.96
		end

		local promptTween = TweenService:Create(
			prompt,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				BackgroundTransparency = 0.04,
				TextTransparency = 0,
				TextStrokeTransparency = 0.72,
			}
		)
		eatPromptTween = promptTween
		promptTween:Play()
		if scale then
			local scaleTween = TweenService:Create(
				scale,
				TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			eatPromptScaleTween = scaleTween
			scaleTween:Play()
		end
		return
	end

	local promptTween = TweenService:Create(
		prompt,
		TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}
	)
	eatPromptTween = promptTween
	promptTween:Play()
	if scale then
		local scaleTween = TweenService:Create(
			scale,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.98 }
		)
		eatPromptScaleTween = scaleTween
		scaleTween:Play()
	end
	task.spawn(function()
		promptTween.Completed:Wait()
		if eatPromptRevision == revision and not eatPromptShown then
			prompt.Visible = false
		end
	end)
end

local function updateDesktopStorePrompt()
	local draggingWithMouse = activeDraggedItem ~= nil and not dragUsesTouch and not endingDrag
	local target = if draggingWithMouse then activeDraggedItem else hoveredWorldItem
	local hasTarget = target ~= nil
	local shouldShow = isDesktopPointerAvailable()
		and workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("IsAlive") == true
		and not isCraftingActive()
		and isSackEquipped()
		and pendingDraggedItem == nil
		and hasTarget
		and isStorable(target)
	setSackStorePromptVisible(shouldShow)
end

local function updateDesktopEatPrompt()
	local draggingWithMouse = activeDraggedItem ~= nil and not dragUsesTouch and not endingDrag
	local target = if draggingWithMouse then activeDraggedItem else hoveredWorldItem
	local loadoutPickup = isLoadoutPickup(target)
	local rechargeAmount = getRechargeAmount(target)
	local craftingOutputInteraction = isCraftingOutputInteractionActive()
	local shouldShow = isDesktopPointerAvailable()
		and workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("IsAlive") == true
		and (not isCraftingActive() or (craftingOutputInteraction and isReservedCraftedOutput(target)))
		and pendingDraggedItem == nil
		and (loadoutPickup or isConsumable(target) or rechargeAmount ~= nil)
	if shouldShow and eatPrompt ~= nil then
		eatPrompt.Text = if rechargeAmount ~= nil
			then `PRESS {CONTEXT_KEY_CODE.Name} TO RECHARGE (+{rechargeAmount})`
			else if loadoutPickup and target ~= nil
				then `PRESS {CONTEXT_KEY_CODE.Name} TO PICK UP {getLoadoutPickupDisplayName(target)}`
				else `PRESS {CONTEXT_KEY_CODE.Name} TO EAT THIS ITEM`
	end
	setEatPromptVisible(shouldShow)
end

local function setHoveredWorldItem(item: BasePart?)
	if hoveredWorldItem == item then
		updateDesktopStorePrompt()
		updateDesktopEatPrompt()
		return
	end
	hoveredWorldItem = item
	if not activeDraggedItem and not pendingDraggedItem then
		setItemHighlight(item, if item then "Hover" else nil)
	end
	updateInteractionTargetIndicator()
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
end

local function updateDesktopHover()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or (isCraftingActive() and not isCraftingOutputInteractionActive())
	then
		setHoveredWorldItem(nil)
		return
	end
	if activeDraggedItem or pendingDraggedItem then
		setHoveredWorldItem(nil)
		return
	end

	local item = getDirectWorldItem(getMouseAimScreenPosition())
	setHoveredWorldItem(item)
end

local function createDesktopDragData(item: BasePart, hitPosition: Vector3): DesktopDragData?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	local mousePosition = getMouseAimScreenPosition()
	local ray = camera:ScreenPointToRay(mousePosition.X, mousePosition.Y)
	local initialDepth = (hitPosition - ray.Origin):Dot(ray.Direction)
	return {
		depth = math.max(
			GameConfig.WORLD_ITEMS.DESKTOP_MIN_DRAG_DEPTH,
			initialDepth - GameConfig.WORLD_ITEMS.DESKTOP_DRAG_DEPTH_BIAS
		),
		hitOffset = item.CFrame:PointToObjectSpace(hitPosition),
		rotation = item.CFrame.Rotation,
	}
end

local function getDesktopDragPosition(): Vector3?
	local data = activeDesktopDragData
	local root = getRootPart()
	local camera = Workspace.CurrentCamera
	if not data or not root or not camera then
		return nil
	end

	local mousePosition = getMouseAimScreenPosition()
	local ray = camera:ScreenPointToRay(mousePosition.X, mousePosition.Y)
	local grabbedPoint = ray.Origin + ray.Direction * data.depth
	local grabbedOffset = grabbedPoint - root.Position
	if grabbedOffset.Magnitude > GameConfig.WORLD_ITEMS.DESKTOP_MAX_DRAG_DISTANCE then
		grabbedPoint = root.Position + grabbedOffset.Unit * GameConfig.WORLD_ITEMS.DESKTOP_MAX_DRAG_DISTANCE
	end

	local targetPosition = grabbedPoint - data.rotation:VectorToWorldSpace(data.hitOffset)
	local centerOffset = targetPosition - root.Position

	-- Mirror the server obstruction clamp so prediction cannot visually pull through a wall.
	if centerOffset.Magnitude > VECTOR_EPSILON then
		local obstruction = Workspace:Raycast(root.Position, centerOffset, interactionRaycastParams)
		if obstruction then
			local clearanceAttribute = activeDraggedItem and activeDraggedItem:GetAttribute("DragClearanceRadius")
			local clearance = if type(clearanceAttribute) == "number"
				then clearanceAttribute
				else GameConfig.WORLD_ITEMS.ITEM_SIZE / 2
			local travelDistance = math.max(0, obstruction.Distance - clearance)
			targetPosition = root.Position + centerOffset.Unit * travelDistance
		end
	end

	return targetPosition
end

local function setPresentedCFrame(item: BasePart, targetCFrame: CFrame)
	local presentationRoot = getCarryableRoot(item)
	if item:GetAttribute("DragWholeModel") == true and presentationRoot:IsA("Model") then
		presentationRoot:TranslateBy(targetCFrame.Position - item.Position)
		return
	end
	item.CFrame = targetCFrame
end

local function clearDesktopDragPresentation()
	if desktopRenderConnection then
		desktopRenderConnection:Disconnect()
		desktopRenderConnection = nil
	end
	setItemHighlight(nil, nil)
	activeDesktopDragData = nil
	desktopPresentedPosition = nil
end

local function beginDesktopDragPresentation(item: BasePart, data: DesktopDragData, initialPosition: Vector3?)
	if desktopRenderConnection then
		desktopRenderConnection:Disconnect()
	end

	activeDesktopDragData = data
	desktopPresentedPosition = initialPosition or item.Position
	setItemHighlight(item, "Drag")

	-- The server remains authoritative at the configured packet rate; this active-only loop removes visual stepping locally.
	desktopRenderConnection = RunService.RenderStepped:Connect(function(deltaTime)
		if activeDraggedItem ~= item or dragUsesTouch or not item:IsDescendantOf(Workspace) then
			setItemHighlight(nil, nil)
			return
		end

		local presentedPosition = desktopPresentedPosition or item.Position
		if not endingDrag then
			local targetPosition = getDesktopDragPosition()
			if targetPosition then
				local alpha = 1 - math.exp(-GameConfig.WORLD_ITEMS.DESKTOP_DRAG_RESPONSIVENESS * math.max(deltaTime, 0))
				presentedPosition = presentedPosition:Lerp(targetPosition, math.clamp(alpha, 0, 1))
				desktopPresentedPosition = presentedPosition
			end
		end

		setPresentedCFrame(item, CFrame.new(presentedPosition) * data.rotation)
	end)
end

local function clearDragState()
	clearDesktopDragPresentation()
	activeDraggedItem = nil
	activeRevision = 0
	dragUsesTouch = false
	endingDrag = false
	pendingDraggedItem = nil
	pendingDragUsesTouch = false
	pendingDesktopDragData = nil
	updateInteractionTargetIndicator()
	refreshRaycastFilter()
	updateFuelIntakePresentation()
	updateGrinderVisualHitboxPresentation()
	updateMobileControls()
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	updateDesktopHover()
	dragStateChanged:Fire()
end

local function requestEndDrag()
	local item = activeDraggedItem
	if not item or endingDrag then
		return
	end
	local finalPosition = if dragUsesTouch
		then getMobileDragPosition()
		else desktopPresentedPosition or getDesktopDragPosition()
	endingDrag = true
	Packets.WorldItemRequest.send({
		action = WorldItemAction.EndDrag,
		item = nil,
		revision = activeRevision,
		position = finalPosition,
	})
	if not dragUsesTouch then
		clearDesktopDragPresentation()
		if item:GetAttribute("DragWholeModel") ~= true and item:IsDescendantOf(Workspace) then
			local originalAnchored = item:GetAttribute("OriginalAnchored")
			local originalCanCollide = item:GetAttribute("OriginalCanCollide")
			local originalCanTouch = item:GetAttribute("OriginalCanTouch")
			item.Anchored = if type(originalAnchored) == "boolean" then originalAnchored else false
			item.CanCollide = if type(originalCanCollide) == "boolean" then originalCanCollide else true
			item.CanTouch = if type(originalCanTouch) == "boolean" then originalCanTouch else true
		end
	end
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
end

local function requestStoreDraggedItem()
	if activeDraggedItem and isStorable(activeDraggedItem) and isSackEquipped() then
		Packets.SackRequest.send(storeRequestPayload)
	end
end

local function requestStoreHoveredItem()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or activeDraggedItem
		or pendingDraggedItem
		or not isSackEquipped()
	then
		return
	end
	local item = getDirectWorldItem(getMouseAimScreenPosition())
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

local function requestEatItem(item: BasePart?)
	if item == nil or not isConsumable(item) then
		return
	end
	Packets.ConsumableRequest.send({
		action = ConsumableAction.Eat,
		item = item,
	})
end

local function requestPickupItem(item: BasePart?, revision: number?)
	if item == nil or not isLoadoutPickup(item) then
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

local function requestRechargeItem(item: BasePart?, revision: number?)
	if item == nil or not isRechargeItem(item) then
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

local function requestContextItem(item: BasePart?, revision: number?)
	if isRechargeItem(item) then
		requestRechargeItem(item, revision)
	elseif isLoadoutPickup(item) then
		requestPickupItem(item, revision)
	elseif isConsumable(item) then
		requestEatItem(item)
	end
end

local function requestContextHoveredItem()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or pendingDraggedItem ~= nil
	then
		return
	end

	if activeDraggedItem ~= nil and not dragUsesTouch then
		requestContextItem(activeDraggedItem, activeRevision)
		return
	end

	local item = getDirectWorldItem(getMouseAimScreenPosition())
	if not isRechargeItem(item) and not isLoadoutPickup(item) and not isConsumable(item) then
		setHoveredWorldItem(nil)
		return
	end
	requestContextItem(item, nil)
	setHoveredWorldItem(nil)
end

local function requestContextDraggedItem()
	if UserInputService.TouchEnabled and dragUsesTouch then
		requestContextItem(activeDraggedItem, activeRevision)
	end
end

local function requestDropLastItem()
	if not activeDraggedItem and not pendingDraggedItem and isSackEquipped() then
		Packets.SackRequest.send(dropLastRequestPayload)
	end
end

local function requestBeginDrag(item: BasePart, usesTouch: boolean, hitPosition: Vector3?)
	if activeDraggedItem or pendingDraggedItem then
		return
	end
	stopMiningHold(true)
	swingRevision += 1
	setCurrentMiningAim(nil)
	local revisionAttribute = item:GetAttribute("Revision")
	local revision = if type(revisionAttribute) == "number" then revisionAttribute else 0
	pendingDraggedItem = item
	pendingDragUsesTouch = usesTouch
	pendingDesktopDragData = if not usesTouch and hitPosition then createDesktopDragData(item, hitPosition) else nil
	dragStateChanged:Fire()
	setHoveredWorldItem(nil)
	updateInteractionTargetIndicator()
	if not usesTouch then
		setItemHighlight(item, "Drag")
	end
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	Packets.WorldItemRequest.send({
		action = WorldItemAction.BeginDrag,
		item = item,
		revision = revision,
		position = nil,
	})
end

local function findGuiButton(gameHUD: Instance, names: { string }): GuiButton?
	for _, name in names do
		local instance = gameHUD:FindFirstChild(name, true)
		if instance and instance:IsA("GuiButton") then
			return instance
		end
	end
	return nil
end

local function ensureMineButton(gameHUD: Instance): GuiButton?
	local dragControls = gameHUD:FindFirstChild(GameConfig.CRAFTING.OUTPUT_CONTROLS_CONTAINER_NAME)
	if dragControls == nil or not dragControls:IsA("Frame") then
		return nil
	end

	local existing = dragControls:FindFirstChild(MINE_BUTTON_NAME)
	local button: GuiButton
	if existing and existing:IsA("GuiButton") then
		button = existing
	else
		if existing then
			existing:Destroy()
		end
		local template = dragControls:FindFirstChild("DropLastButton")
		if template and template:IsA("GuiButton") then
			button = template:Clone()
			button:SetAttribute("MissionControlPressBound", nil)
		else
			local textButton = Instance.new("TextButton")
			textButton.BackgroundTransparency = 0.06
			textButton.BorderSizePixel = 0
			textButton.Font = Enum.Font.GothamMedium
			textButton.TextSize = 14
			button = textButton
		end
		button.Name = MINE_BUTTON_NAME
		button.AutoButtonColor = false
		button.Visible = false
		button.Parent = dragControls
	end

	if button:IsA("TextButton") then
		button.Text = "MINE"
		button.TextColor3 = GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_TEXT_COLOR
	else
		local label = button:FindFirstChildWhichIsA("TextLabel", true)
		if label then
			label.Text = "MINE"
		end
	end
	button.Selectable = false

	local scale = button:FindFirstChild("MissionControlScale")
	if scale == nil or not scale:IsA("UIScale") then
		if scale then
			scale:Destroy()
		end
		local createdScale = Instance.new("UIScale")
		createdScale.Name = "MissionControlScale"
		createdScale.Parent = button
	end
	local stroke = button:FindFirstChild("MissionControlStroke")
	if stroke == nil or not stroke:IsA("UIStroke") then
		if stroke then
			stroke:Destroy()
		end
		local createdStroke = Instance.new("UIStroke")
		createdStroke.Name = "MissionControlStroke"
		createdStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		createdStroke.Parent = button
	end
	if button:FindFirstChildWhichIsA("UICorner") == nil then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 7)
		corner.Parent = button
	end

	if button:GetAttribute("MiningInputBound") ~= true then
		button:SetAttribute("MiningInputBound", true)
		button.InputBegan:Connect(function(input: InputObject)
			if
				(
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				)
				and button.Active
				and currentMiningAim ~= nil
				and activeMineTouch == nil
			then
				activeMineTouch = input
				miningHeld = true
				requestMiningSwing(true)
			end
		end)
		button.InputEnded:Connect(function(input: InputObject)
			if input == activeMineTouch then
				stopMiningHold(false)
			end
		end)
	end
	VisualSystem.BindPressFeedback(button)
	return button
end

local function tryBindHudControls(playerGui: PlayerGui): boolean
	local gameHUD = playerGui:FindFirstChild(GAME_HUD_NAME)
	if not gameHUD then
		return false
	end

	if not dropButton or not dropButton:IsDescendantOf(gameHUD) then
		dropButton = findGuiButton(gameHUD, DROP_BUTTON_NAMES)
		if dropButton then
			dropButton.Activated:Connect(requestEndDrag)
		end
	end
	if not storeButton or not storeButton:IsDescendantOf(gameHUD) then
		storeButton = findGuiButton(gameHUD, STORE_BUTTON_NAMES)
		if storeButton then
			storeButton.Activated:Connect(requestStoreDraggedItem)
		end
	end
	if not dropLastButton or not dropLastButton:IsDescendantOf(gameHUD) then
		dropLastButton = findGuiButton(gameHUD, DROP_LAST_BUTTON_NAMES)
		if dropLastButton then
			dropLastButton.Activated:Connect(requestDropLastItem)
		end
	end
	if not eatButton or not eatButton:IsDescendantOf(gameHUD) then
		eatButton = findGuiButton(gameHUD, EAT_BUTTON_NAMES)
		if eatButton then
			eatButtonDefaultText = getButtonText(eatButton)
			eatButton.Activated:Connect(requestContextDraggedItem)
		end
	end
	if not mineButton or not mineButton:IsDescendantOf(gameHUD) then
		mineButton = ensureMineButton(gameHUD)
	end
	if not sackStorePrompt or not sackStorePrompt:IsDescendantOf(gameHUD) then
		local prompt = gameHUD:FindFirstChild(SACK_STORE_PROMPT_NAME)
		if prompt and prompt:IsA("TextLabel") then
			sackStorePrompt = prompt
			local scale = prompt:FindFirstChild("MissionControlScale")
			sackStorePromptScale = if scale and scale:IsA("UIScale") then scale else nil
			sackStorePromptShown = false
			prompt.Visible = false
		end
	end
	if not eatPrompt or not eatPrompt:IsDescendantOf(gameHUD) then
		local prompt = gameHUD:FindFirstChild(EAT_PROMPT_NAME)
		if prompt and prompt:IsA("TextLabel") then
			eatPrompt = prompt
			eatPromptDefaultText = prompt.Text
			local scale = prompt:FindFirstChild("MissionControlScale")
			eatPromptScale = if scale and scale:IsA("UIScale") then scale else nil
			eatPromptShown = false
			prompt.Visible = false
		end
	end

	updateMobileControls()
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	return dropButton ~= nil
		and storeButton ~= nil
		and dropLastButton ~= nil
		and eatButton ~= nil
		and sackStorePrompt ~= nil
		and eatPrompt ~= nil
		and mineButton ~= nil
end

local function watchHudControls(playerGui: PlayerGui)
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
			or instance.Name == MINE_BUTTON_NAME
			or instance.Name == SACK_STORE_PROMPT_NAME
			or instance.Name == EAT_PROMPT_NAME
		then
			task.defer(tryBindHudControls, playerGui)
		end
	end)

	task.spawn(function()
		local gameHUD = playerGui:WaitForChild(GAME_HUD_NAME)
		while not tryBindHudControls(playerGui) do
			gameHUD.DescendantAdded:Wait()
		end
	end)
end

getMobileDragPosition = function(): Vector3?
	local root = getRootPart()
	local camera = Workspace.CurrentCamera
	if not root or not camera then
		return nil
	end

	local look = camera.CFrame.LookVector
	local horizontalLook = Vector3.new(look.X, 0, look.Z)
	if horizontalLook.Magnitude < VECTOR_EPSILON then
		local rootLook = root.CFrame.LookVector
		horizontalLook = Vector3.new(rootLook.X, 0, rootLook.Z)
	end
	if horizontalLook.Magnitude < VECTOR_EPSILON then
		return nil
	end

	return root.Position
		+ horizontalLook.Unit * GameConfig.WORLD_ITEMS.MOBILE_CARRY_RADIUS
		+ Vector3.new(0, GameConfig.WORLD_ITEMS.MOBILE_CARRY_HEIGHT, 0)
end

local function handlePrimaryInput(input: InputObject)
	local usesTouch = input.UserInputType == Enum.UserInputType.Touch
	local screenPosition = getScreenPosition(input)

	if activeDraggedItem or pendingDraggedItem then
		return
	end

	local worldItem, hitPosition = getDirectWorldItem(screenPosition)
	if worldItem then
		requestBeginDrag(worldItem, usesTouch, hitPosition)
		return
	end

	if not usesTouch and not isCraftingActive() then
		if getEquippedItemType() == "Pickaxe" then
			miningHeld = true
			requestMiningSwing(true)
		end
	end
end

local function onInputBegan(input: InputObject, gameProcessedEvent: boolean)
	if gameProcessedEvent then
		return
	end
	if isCraftingActive() then
		if not isCraftingOutputInteractionActive() then
			return
		end
		if input.KeyCode == CONTEXT_KEY_CODE then
			requestContextHoveredItem()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			primaryMouseHeld = true
			handlePrimaryInput(input)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			handlePrimaryInput(input)
		end
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightMousePending = true
		rightMouseStartedAt = os.clock()
		rightMouseMovement = 0
		return
	end

	if input.KeyCode == Enum.KeyCode.F then
		if activeDraggedItem then
			requestStoreDraggedItem()
		else
			requestStoreHoveredItem()
		end
		return
	end
	if input.KeyCode == CONTEXT_KEY_CODE then
		requestContextHoveredItem()
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryMouseHeld = true
		handlePrimaryInput(input)
	elseif input.UserInputType == Enum.UserInputType.Touch then
		handlePrimaryInput(input)
	end
end

local function onInputChanged(input: InputObject)
	if rightMousePending and input.UserInputType == Enum.UserInputType.MouseMovement then
		rightMouseMovement += input.Delta.Magnitude
	end
end

local function onInputEnded(input: InputObject)
	if input == activeMineTouch then
		stopMiningHold(false)
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryMouseHeld = false
		stopMiningHold(false)
		if activeDraggedItem and not dragUsesTouch then
			requestEndDrag()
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
		requestDropLastItem()
	end
end

local function onDragState(data: DragStateData)
	local item = data.item
	if data.accepted and item and item:IsA("BasePart") then
		local previousItem = activeDraggedItem
		local previousUsesTouch = dragUsesTouch
		local previousDesktopDragData = activeDesktopDragData
		local previousPresentedPosition = desktopPresentedPosition
		local matchedPendingItem = pendingDraggedItem == item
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

		local nextDesktopDragData: DesktopDragData? = nil
		if not dragUsesTouch then
			if matchedPendingItem then
				nextDesktopDragData = pendingDesktopDragData
			elseif previousItem == item then
				nextDesktopDragData = previousDesktopDragData
			end
			nextDesktopDragData = nextDesktopDragData or createDesktopDragData(item, item.Position)
		end

		pendingDraggedItem = nil
		pendingDragUsesTouch = false
		pendingDesktopDragData = nil
		updateInteractionTargetIndicator()
		refreshRaycastFilter()
		updateFuelIntakePresentation()
		updateGrinderVisualHitboxPresentation()
		updateMobileControls()
		updateDesktopStorePrompt()
		updateDesktopEatPrompt()

		if nextDesktopDragData then
			local initialPosition = if previousItem == item then previousPresentedPosition else nil
			beginDesktopDragPresentation(item, nextDesktopDragData, initialPosition)
		else
			clearDesktopDragPresentation()
		end

		if not dragUsesTouch and not primaryMouseHeld then
			requestEndDrag()
		end
		dragStateChanged:Fire()
		return
	end

	clearDragState()
end

function InteractionController.Init()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ swingAnimation })
		end)
	end)

	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	refreshRaycastFilter()
	watchHudControls(playerGui)

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		primaryMouseHeld = false
		stopMiningHold(true)
		rightMousePending = false
		setHoveredWorldItem(nil)
		if activeDraggedItem and not dragUsesTouch then
			requestEndDrag()
		end
	end)
	Packets.DragState.listen(onDragState)

	local function updateInteractionPresentation()
		updateFuelIntakePresentation()
		updateGrinderVisualHitboxPresentation()
		updateMobileControls()
		updateDesktopStorePrompt()
		updateDesktopEatPrompt()
	end
	local function updateActionAvailability()
		if isMiningActionAvailable() then
			refreshCurrentMiningAim()
		else
			resetMiningState()
		end
		updateInteractionPresentation()
		updateDesktopHover()
	end
	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(updateActionAvailability)
	localPlayer:GetAttributeChangedSignal("SackCount"):Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("SackCapacity"):Connect(updateInteractionPresentation)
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
			clearDragState()
			setHoveredWorldItem(nil)
		end
		updateActionAvailability()
	end)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateActionAvailability)
	UserInputService:GetPropertyChangedSignal("MouseEnabled"):Connect(updateDesktopHover)
	UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(updateDesktopHover)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateInteractionPresentation)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshCurrentMiningAim)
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
		if instance.Name == FUEL_INTAKE_NAME then
			updateFuelIntakePresentation()
		elseif instance.Name == GRINDER_VISUAL_HITBOX_NAME then
			updateGrinderVisualHitboxPresentation()
		end
	end)
	RunService.RenderStepped:Connect(function(deltaTime)
		hoverElapsed += deltaTime
		if hoverElapsed >= DESKTOP_HOVER_UPDATE_INTERVAL then
			hoverElapsed %= DESKTOP_HOVER_UPDATE_INTERVAL
			updateDesktopHover()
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

		local position = if dragUsesTouch
			then getMobileDragPosition()
			else desktopPresentedPosition or getDesktopDragPosition()
		if position then
			dragUpdatePayload.revision = activeRevision
			dragUpdatePayload.position = position
			Packets.WorldItemUpdate.send(dragUpdatePayload)
		end
	end
end

function InteractionController.IsPrimaryWorldItemTargeted(): boolean
	if activeDraggedItem ~= nil or pendingDraggedItem ~= nil then
		return true
	end
	return getDirectWorldItem(getMouseAimScreenPosition()) ~= nil
end

function InteractionController.IsDraggingWorldItem(): boolean
	return activeDraggedItem ~= nil or pendingDraggedItem ~= nil
end

function InteractionController.OnDragStateChanged(callback: () -> ()): RBXScriptConnection
	return dragStateChanged.Event:Connect(callback)
end

return InteractionController
