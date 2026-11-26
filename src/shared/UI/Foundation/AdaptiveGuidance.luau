--!strict

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDNotifications = require(ReplicatedStorage.Shared.UI.HUDNotifications)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local OpeningCueArbiter = require(ReplicatedStorage.Shared.Modules.OpeningCueArbiter)
local OpeningLessonRules = require(ReplicatedStorage.Shared.Modules.OpeningLessonRules)
local DayOneLessonRules = require(ReplicatedStorage.Shared.Modules.DayOneLessonRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local GoalLadderRules = require(ReplicatedStorage.Shared.Modules.GoalLadderRules)
local ShieldFuelRules = require(ReplicatedStorage.Shared.Modules.ShieldFuelRules)
local GuidanceTrailRules = require(ReplicatedStorage.Shared.Modules.GuidanceTrailRules)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local DropHintRules = require(ReplicatedStorage.Shared.Modules.DropHintRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local useDayOneLessons = require(script.Parent.DayOneLessons)
local useGoalLadder = require(script.Parent.GoalLadder)
local e = React.createElement
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local HINTS = TUTORIAL.HINTS
local CHEVRON_STYLE = HINTS.EDGE_CHEVRON_STYLE
local TARGET_ARROWS = HINTS.TARGET_ARROWS
local GUIDANCE_STYLE = TUTORIAL.GUIDANCE_STYLE
local GOAL_LADDER = TUTORIAL.GOAL_LADDER
-- Equipping the bracelet ends the opening, so leaving this step means it was done.
local FINAL_OBJECTIVE_STEP = "OBJECTIVE_EQUIP_BRACELET"
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

type GuidanceTarget = {
	instance: Instance?,
	kind: OpeningCueArbiter.TargetKind?,
	inView: boolean,
	instances: { Instance }?,
}

type TelemetryState = {
	cueId: string?,
	hintTier: number,
	signature: string,
}

local function noop() end

local EMPTY_INSTANCES: { Instance } = table.freeze({})

local function sameInstances(a: { Instance }, b: { Instance }): boolean
	if a == b then
		return true
	elseif #a ~= #b then
		return false
	end
	for index, instance in a do
		if b[index] ~= instance then
			return false
		end
	end
	return true
end

local function removePacketListener(packet: any, callback: (...any) -> ())
	local listeners = packet.getListeners()
	for index = #listeners, 1, -1 do
		if listeners[index] == callback then
			table.remove(listeners, index)
		end
	end
end

local function getWorldPosition(instance: Instance?): Vector3?
	if instance == nil or not instance:IsDescendantOf(Workspace) then
		return nil
	elseif instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	elseif instance:IsA("Model") then
		-- A streamed-out ore node replicates without its parts, so its pivot reads wrong; it
		-- keeps the position OreSpawner published.
		local published = instance:GetAttribute(GameConfig.MINING.GUIDANCE_POSITION_ATTRIBUTE_NAME)
		if typeof(published) == "Vector3" and instance.PrimaryPart == nil then
			return published
		end
		return instance:GetPivot().Position
	end
	local part = instance:FindFirstChildWhichIsA("BasePart", true)
	return if part ~= nil then part.Position else nil
end

local function getRootPosition(): Vector3?
	local character = localPlayer.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	return if root ~= nil and root:IsA("BasePart") then root.Position else nil
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" and value == value and math.abs(value) < math.huge then math.max(0, value) else 0
end

local function isLooseWorldItem(instance: Instance): boolean
	if
		not instance:IsDescendantOf(Workspace)
		or instance:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME) ~= nil
	then
		return false
	end
	return TutorialRules.IsLooseWorldItemState(instance:GetAttribute("State"), instance:GetAttribute("DragOwnerUserId"))
		== true
end

local function isFuel(instance: Instance): boolean
	local fuelValue = instance:GetAttribute("FuelValue")
	return type(fuelValue) == "number" and fuelValue == fuelValue and fuelValue > 0 and fuelValue < math.huge
end

local function findNearest(
	instances: { Instance },
	filter: ((Instance) -> boolean)?,
	maximumDistance: number?
): (Instance?, number)
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return nil, math.huge
	end
	local selected: Instance? = nil
	local selectedDistance = maximumDistance or math.huge
	for _, candidate in instances do
		if filter ~= nil and not filter(candidate) then
			continue
		end
		local position = getWorldPosition(candidate)
		if position == nil then
			continue
		end
		local distance = (position - rootPosition).Magnitude
		if distance < selectedDistance then
			selected = candidate
			selectedDistance = distance
		end
	end
	return selected, selectedDistance
end

local function findEmergencyFuel(): Instance?
	local target = findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return isLooseWorldItem(candidate)
			and isFuel(candidate)
			and candidate:GetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME) == true
	end)
	if target ~= nil then
		return target
	end
	return nil
end

local function findCarriedFuel(): Instance?
	local target = findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		if not candidate:IsDescendantOf(Workspace) then
			return false
		end
		return candidate:GetAttribute("State") == "Dragged"
			and candidate:GetAttribute("DragOwnerUserId") == localPlayer.UserId
			and isFuel(candidate)
	end)
	return target
end

local function isOrePiece(item: Instance): boolean
	local itemType = item:GetAttribute("ItemType")
	return type(itemType) == "string" and GameConfig.CRAFTING.GRINDER.ITEMS[itemType] ~= nil
end

-- Ore a player can mine now: a real ore type (not an outcrop such as Buried Supplies) in an
-- area the generator has opened (WorldBandReady), with something left in it. Before
-- 2026-11-23 any OreNode counted, so the arrow went to locked ore and outcrops (QA).
local function isMineableOre(node: Instance): boolean
	local oreType = node:GetAttribute("OreType")
	if
		not node:IsA("Model")
		or type(oreType) ~= "string"
		or GameConfig.MINING.RESOURCES[oreType] == nil
		or node:GetAttribute("WorldBandReady") ~= true
		or numberAttribute(node, "Health") <= 0
	then
		return false
	end
	local remaining = node:GetAttribute("RemainingMaterialYield")
	return remaining == nil or numberAttribute(node, "RemainingMaterialYield") > 0
end

-- A loose ore piece to pick up if one is near, else ore to mine for one.
local function findOreToGather(): Instance?
	local loose = findNearest(CollectionService:GetTagged("WorldItem"), function(item: Instance): boolean
		return isOrePiece(item) and isLooseWorldItem(item)
	end, HINTS.CONTEXT_HELP_RADIUS_STUDS)
	return if loose ~= nil then loose else findNearest(CollectionService:GetTagged("OreNode"), isMineableOre)
end

local function getOreMaterialId(item: Instance): string?
	local itemType = item:GetAttribute("ItemType")
	local definition = if type(itemType) == "string" then GameConfig.CRAFTING.GRINDER.ITEMS[itemType] else nil
	return if definition ~= nil then definition.materialId else nil
end

-- A loose piece of one material if one is near, else a rock of that ore.
local function findMaterialToGather(materialId: string): Instance?
	local loose = findNearest(CollectionService:GetTagged("WorldItem"), function(item: Instance): boolean
		return isLooseWorldItem(item) and getOreMaterialId(item) == materialId
	end, HINTS.CONTEXT_HELP_RADIUS_STUDS)
	return if loose ~= nil
		then loose
		else findNearest(CollectionService:GetTagged("OreNode"), function(node: Instance): boolean
			return isMineableOre(node) and node:GetAttribute("OreType") == materialId
		end)
end

-- The ore piece the local player is carrying, if any.
local function findCarriedOre(): Instance?
	for _, item in CollectionService:GetTagged("WorldItem") do
		if
			item:GetAttribute("State") == "Dragged"
			and item:GetAttribute("DragOwnerUserId") == localPlayer.UserId
			and item:IsDescendantOf(Workspace)
			and isOrePiece(item)
		then
			return item
		end
	end
	return nil
end

-- The oxygen lesson's target from the crew's shared materials (DayOneLessonRules).
local function getOxygenLessonTarget(): (DayOneLessonRules.OxygenTarget, string?)
	local recipe = CraftingCatalog.GetRecipe(TUTORIAL.DAY_ONE_LESSONS.OXYGEN_RECIPE_ID)
	if recipe == nil then
		return "Fabricator", nil
	end
	local have: { [string]: number } = {}
	for materialId in recipe.costs do
		local attributeName = CraftingCatalog.GetMaterialAttributeName(materialId)
		have[materialId] = if attributeName ~= nil then numberAttribute(localPlayer, attributeName) else 0
	end
	local carried = findCarriedOre()
	return DayOneLessonRules.GetOxygenTarget(
		recipe.costs,
		GameConfig.CRAFTING.FABRICATOR_MATERIAL_ORDER,
		have,
		if carried ~= nil then getOreMaterialId(carried) else nil
	)
end

local function getGeneratorMarker(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	return if gameMap ~= nil then gameMap:FindFirstChild(TUTORIAL.DAY_ONE_LESSONS.GENERATOR_MARKER_NAME) else nil
end

local function getGeneratorGuidanceTarget(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local intake = if gameMap then gameMap:FindFirstChild(GameConfig.GENERATOR.FUEL_INTAKE.NAME) else nil
	if intake and intake:IsA("BasePart") then
		return intake
	end
	local runtimeModel = if gameMap ~= nil
		then gameMap:FindFirstChild(GameConfig.GENERATOR.VISUALS.RUNTIME_MODEL_NAME)
		else nil
	if runtimeModel ~= nil and runtimeModel:IsA("Model") then
		return runtimeModel
	end
	local presentation = if gameMap ~= nil
		then gameMap:FindFirstChild(GameConfig.RUN_OPENING.PRESENTATION.ROOT_NAME)
		else nil
	local guidanceAnchor = if presentation ~= nil
		then presentation:FindFirstChild(GameConfig.RUN_OPENING.PRESENTATION.GENERATOR_GUIDANCE_ANCHOR_NAME, true)
		else nil
	if guidanceAnchor ~= nil then
		return guidanceAnchor
	end
	return if gameMap ~= nil then gameMap:FindFirstChild("GeneratorMarker") else nil
end

-- The rescue lesson's astronaut while it is in Workspace (RescueSystem tags it; it is
-- Persistent, so it is here from anywhere until it is stored in a bracelet).
local function findTutorialAstronaut(): Instance?
	for _, model in CollectionService:GetTagged(GameConfig.RESCUE.CARRYABLE_TAG) do
		if
			model:GetAttribute(GameConfig.RESCUE.TUTORIAL_ATTRIBUTE_NAME) == true and model:IsDescendantOf(Workspace)
		then
			return model
		end
	end
	return nil
end

local function getCraftStation(name: string): Instance?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local craftArea = if gameMap ~= nil then gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	return if craftArea ~= nil then craftArea:FindFirstChild(name) else nil
end

local function looseItemsWithAttribute(attribute: string): { Instance }
	local result: { Instance } = {}
	for _, item in CollectionService:GetTagged("WorldItem") do
		if isLooseWorldItem(item) and item:GetAttribute(attribute) == true then
			table.insert(result, item)
		end
	end
	return result
end

local function isCoalItem(item: Instance): boolean
	return item:GetAttribute("ItemType") == GameConfig.MINING.RESOURCES.Coal.pickupItemTypes.Fragment
		or item:GetAttribute("ItemType") == GameConfig.MINING.RESOURCES.Coal.pickupItemTypes.Chunk
end

local function findBraceletOutput(): Instance?
	local target = findNearest(CollectionService:GetTagged("WorldItem"), function(item: Instance): boolean
		return (
			isLooseWorldItem(item)
			or (item:GetAttribute("State") == "Dragged" and item:GetAttribute("DragOwnerUserId") == localPlayer.UserId)
		)
			and item:GetAttribute("ItemType") == GameConfig.BRACELET_ONBOARDING.ITEM_TYPE
			and item:GetAttribute(GameConfig.BRACELET_ONBOARDING.RECEIPT_ATTRIBUTE_NAME) ~= nil
	end)
	return target
end

local function coalDrops(nodeId: any): { Instance }
	local result: { Instance } = {}
	if nodeId == nil then
		return result
	end
	for _, item in CollectionService:GetTagged("WorldItem") do
		if isLooseWorldItem(item) and isCoalItem(item) and item:GetAttribute("SourceOreNodeId") == nodeId then
			table.insert(result, item)
		end
	end
	return result
end

type CoalSearchState = { signature: string, nextIndex: number }

local function findCoalNode(nodeId: any, needed: number, search: CoalSearchState): Instance?
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return nil
	end
	local candidates: { Instance } = {}
	for _, ore in CollectionService:GetTagged("OreNode") do
		if
			ore:IsDescendantOf(Workspace)
			and ore:GetAttribute("OreType") == "Coal"
			and ore:GetAttribute("WorldBandReady") == true
			and numberAttribute(ore, "Health") > 0
			and numberAttribute(ore, "RemainingMaterialYield") >= needed
		then
			if nodeId ~= nil and ore:GetAttribute("NodeId") == nodeId then
				return ore
			end
			table.insert(candidates, ore)
		end
	end
	table.sort(candidates, function(a: Instance, b: Instance): boolean
		return ((getWorldPosition(a) or rootPosition) - rootPosition).Magnitude
			< ((getWorldPosition(b) or rootPosition) - rootPosition).Magnitude
	end)
	local searchKey = {
		tostring(needed),
		tostring(math.floor(rootPosition.X / GameConfig.MINING.REACH)),
		tostring(math.floor(rootPosition.Z / GameConfig.MINING.REACH)),
	}
	for _, candidate in candidates do
		table.insert(
			searchKey,
			`{candidate:GetAttribute("NodeId")}:{candidate:GetAttribute("Stage")}:{candidate:GetAttribute(
				"RemainingMaterialYield"
			)}`
		)
	end
	local signature = table.concat(searchKey, "/")
	if search.signature ~= signature then
		search.signature = signature
		search.nextIndex = 1
	end
	local firstIndex, lastIndex, nextIndex = OpeningLessonRules.GetSearchBatch(
		search.nextIndex,
		#candidates,
		GameConfig.ONBOARDING_PRESENTATION.COAL_PATH_CANDIDATE_LIMIT
	)
	search.nextIndex = nextIndex
	-- Path checks run only when choosing a new node, never in the frame loop.
	for index = firstIndex, lastIndex do
		local ore = candidates[index]
		local position = getWorldPosition(ore)
		if position ~= nil then
			local direction = rootPosition - position
			local destination = if direction.Magnitude > 0
				then position + direction.Unit * (numberAttribute(ore, "TargetRadius") + GameConfig.MINING.REACH * 0.5)
				else position
			local path = PathfindingService:CreatePath()
			local success = pcall(function()
				path:ComputeAsync(rootPosition, destination)
			end)
			local reachable = success and path.Status == Enum.PathStatus.Success
			path:Destroy()
			if reachable then
				return ore
			end
		end
	end
	return nil
end

local function observed(mask: number, actionId: string): boolean
	local bits = TutorialRules.GetObservedBits(actionId) or 0
	return bits ~= 0 and bit32.band(mask, bits) == bits
end

local function findContextTarget(mask: number, maximumDistance: number): (Instance?, OpeningCueArbiter.TargetKind?)
	local selected: Instance? = nil
	local selectedKind: OpeningCueArbiter.TargetKind? = nil
	local selectedDistance = maximumDistance
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return nil, nil
	end

	local function consider(instance: Instance?, kind: OpeningCueArbiter.TargetKind)
		local position = getWorldPosition(instance)
		if position == nil then
			return
		end
		local distance = (position - rootPosition).Magnitude
		if distance < selectedDistance then
			selected = instance
			selectedKind = kind
			selectedDistance = distance
		end
	end

	if not observed(mask, "BreakOreStage") then
		local ore = findNearest(CollectionService:GetTagged("OreNode"), nil, selectedDistance)
		consider(ore, "Ore")
	end
	if not observed(mask, "ProcessMaterial") then
		consider(getCraftStation(GameConfig.CRAFTING.GRINDER.MODEL_NAME), "Grinder")
	end
	if not observed(mask, "CraftItem") then
		consider(getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME), "Fabricator")
	end
	return selected, selectedKind
end

local function getHighlightAdornee(target: Instance): Instance
	local current: Instance? = target
	while current ~= nil and current ~= Workspace do
		local reference = current:FindFirstChild("WorldItemHandle")
		if reference ~= nil and reference:IsA("ObjectValue") and reference.Value == target then
			return current
		end
		current = current.Parent
	end
	return target
end

local occlusionParams = RaycastParams.new()
occlusionParams.FilterType = Enum.RaycastFilterType.Exclude
occlusionParams.IgnoreWater = true

local function refreshOcclusionFilter(): ()
	local excluded: { Instance } = {}
	if localPlayer.Character ~= nil then
		table.insert(excluded, localPlayer.Character)
	end
	for _, item in CollectionService:GetTagged("WorldItem") do
		table.insert(excluded, getHighlightAdornee(item))
	end
	occlusionParams.FilterDescendantsInstances = excluded
end

local function targetPointIsInView(camera: Camera, target: Instance, targetPosition: Vector3): boolean
	local projected, onScreen = camera:WorldToViewportPoint(targetPosition)
	local viewport = camera.ViewportSize
	if
		not onScreen
		or projected.Z <= 0
		or projected.X < 0
		or projected.X > viewport.X
		or projected.Y < 0
		or projected.Y > viewport.Y
	then
		return false
	end

	local root = getHighlightAdornee(target)
	local origin = camera.CFrame.Position
	for pass = 0, HINTS.OCCLUSION_MAX_PASSES do
		local ray = targetPosition - origin
		if ray.Magnitude <= HINTS.OCCLUSION_RAY_ADVANCE_STUDS then
			return true
		end
		local result = Workspace:Raycast(origin, ray, occlusionParams)
		if result == nil or result.Instance == root or result.Instance:IsDescendantOf(root) then
			return true
		end
		if result.Instance.Transparency < HINTS.OCCLUSION_IGNORE_TRANSPARENCY or pass == HINTS.OCCLUSION_MAX_PASSES then
			return false
		end
		local advance = result.Distance + HINTS.OCCLUSION_RAY_ADVANCE_STUDS
		if advance >= ray.Magnitude then
			return true
		end
		-- Start inside/past this transparent part so the next cast can test geometry behind it.
		origin += ray.Unit * advance
	end
	return false
end

local function targetIsInView(target: Instance?): boolean
	local camera = Workspace.CurrentCamera
	local targetPosition = getWorldPosition(target)
	if camera == nil or target == nil or targetPosition == nil then
		return false
	end
	if target:IsA("Model") then
		local bounds = target:GetBoundingBox()
		if targetPointIsInView(camera, target, bounds.Position) then
			return true
		end
	end
	return targetPointIsInView(camera, target, targetPosition)
end

local function findInteractButton(): GuiButton?
	local gameHud = playerGui:FindFirstChild(GameConfig.CRAFTING.GAME_HUD_NAME)
	local controls = if gameHud ~= nil then gameHud:FindFirstChild("DragControls", true) else nil
	local button = if controls ~= nil then controls:FindFirstChild("MineButton", true) else nil
	return if button ~= nil and button:IsA("GuiButton") then button else nil
end

local function getInputClass(): string
	local inputType = UserInputService:GetLastInputType()
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(inputType.Name, "Gamepad", 1, true) ~= nil then
		return "Gamepad"
	end
	return "KeyboardMouse"
end

local function clampAxis(value: number, minimum: number, maximum: number, fallback: number): number
	if maximum < minimum then
		return fallback
	end
	return math.clamp(value, minimum, maximum)
end

type ChevronProps = {
	name: string?,
	size: number?,
	rotation: number?,
	rootRef: { current: Frame? },
	arrowRef: { current: Frame? }?,
	desktopScale: number?,
	reducedMotion: boolean?,
	visible: boolean,
}

local function Chevron(props: ChevronProps): any
	-- Nudge the chevron toward its target. A looping engine tween, so no per-frame work.
	local nudgeRef = React.useRef(nil)
	React.useEffect(function(): () -> ()
		local nudge = nudgeRef.current :: Frame?
		if nudge == nil or not props.visible or props.reducedMotion == true then
			return noop
		end
		nudge.Position = UDim2.fromOffset(0, 0)
		local tween = TweenService:Create(
			nudge,
			TweenInfo.new(CHEVRON_STYLE.NUDGE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Position = UDim2.fromOffset(CHEVRON_STYLE.NUDGE_PIXELS, 0) }
		)
		tween:Play()
		return function(): ()
			tween:Cancel()
			nudge.Position = UDim2.fromOffset(0, 0)
		end
	end, { props.visible, props.reducedMotion == true })

	-- Two rounded arms meeting at the tip; each arm's center sits half an arm back from the tip.
	local function arm(rotation: number, color: Color3, transparency: number, offset: Vector2, zIndex: number): any
		local radians = math.rad(rotation)
		local direction = Vector2.new(math.cos(radians), math.sin(radians))
		local center = CHEVRON_STYLE.TIP_PIXELS
			- direction * (CHEVRON_STYLE.ARM_LENGTH_PIXELS - CHEVRON_STYLE.ARM_THICKNESS_PIXELS) * 0.5
			+ offset
		return e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(center.X, center.Y),
			Rotation = rotation,
			Size = UDim2.fromOffset(CHEVRON_STYLE.ARM_LENGTH_PIXELS, CHEVRON_STYLE.ARM_THICKNESS_PIXELS),
			ZIndex = zIndex,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
	end
	local angle = CHEVRON_STYLE.ARM_ANGLE_DEGREES
	local shadowOffset = CHEVRON_STYLE.SHADOW_OFFSET_PIXELS

	return e("Frame", {
		Active = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Interactable = false,
		Name = props.name or "AdaptiveGuidanceChevron",
		Selectable = false,
		Size = UDim2.fromOffset(HINTS.EDGE_CHEVRON_SIZE_PIXELS, HINTS.EDGE_CHEVRON_SIZE_PIXELS),
		Visible = false,
		ZIndex = 92,
		ref = props.rootRef,
	}, {
		ContentScale = e("UIScale", {
			Scale = (props.desktopScale or 1)
				* (props.size or HINTS.EDGE_CHEVRON_SIZE_PIXELS)
				/ HINTS.EDGE_CHEVRON_SIZE_PIXELS,
		}),
		-- Rotated to point at the target; the art inside is drawn pointing right.
		Arrow = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 92,
			ref = props.arrowRef,
			Rotation = props.rotation or 0,
		}, {
			Nudge = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 92,
				ref = nudgeRef,
			}, {
				ShadowUpper = arm(
					angle,
					CHEVRON_STYLE.SHADOW_COLOR,
					CHEVRON_STYLE.SHADOW_TRANSPARENCY,
					shadowOffset,
					92
				),
				ShadowLower = arm(
					-angle,
					CHEVRON_STYLE.SHADOW_COLOR,
					CHEVRON_STYLE.SHADOW_TRANSPARENCY,
					shadowOffset,
					92
				),
				-- Tutorial marks use the guidance colour; the raid marker keeps the white
				-- EDGE_CHEVRON_STYLE art through GuidanceChevron.
				Upper = arm(angle, GUIDANCE_STYLE.COLOR, 0, Vector2.zero, 93),
				Lower = arm(-angle, GUIDANCE_STYLE.COLOR, 0, Vector2.zero, 93),
				Dot = e("ImageLabel", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					BackgroundTransparency = 1,
					Image = CHEVRON_STYLE.DOT_IMAGE,
					ImageColor3 = CHEVRON_STYLE.DOT_COLOR,
					Position = UDim2.fromOffset(CHEVRON_STYLE.DOT_CENTER_PIXELS.X, CHEVRON_STYLE.DOT_CENTER_PIXELS.Y),
					ScaleType = Enum.ScaleType.Fit,
					Size = UDim2.fromOffset(CHEVRON_STYLE.DOT_PIXELS, CHEVRON_STYLE.DOT_PIXELS),
					ZIndex = 93,
				}),
			}),
		}),
	})
end

type ChevronUpdateRef = { current: ((Instance?) -> ())? }
type EdgeChevronProps = {
	target: Instance?,
	visible: boolean,
	desktopScale: number?,
	reducedMotion: boolean?,
	updateRef: ChevronUpdateRef?,
}

local function EdgeChevron(props: EdgeChevronProps): any
	local rootRef = React.useRef(nil)
	local arrowRef = React.useRef(nil)
	local dependencies: { Instance | boolean | number | ChevronUpdateRef } = {
		props.target or false,
		props.visible,
		props.desktopScale or 1,
		props.updateRef or false,
	}
	React.useEffect(function(): () -> ()
		local root = rootRef.current :: Frame?
		local arrow = arrowRef.current :: Frame?
		if root == nil or arrow == nil or not props.visible then
			if root ~= nil then
				root.Visible = false
			end
			return noop
		end
		local function update(target: Instance?): ()
			local camera = Workspace.CurrentCamera
			local targetPosition = getWorldPosition(target)
			if camera == nil or targetPosition == nil then
				root.Visible = false
				return
			end
			local host = root.Parent
			if host == nil or not host:IsA("GuiObject") then
				root.Visible = false
				return
			end
			local canvasSize = host.AbsoluteSize
			if canvasSize.X <= 0 or canvasSize.Y <= 0 then
				root.Visible = false
				return
			end

			-- FoundationHUD is a full-bleed ScreenGui. WorldToScreenPoint and the
			-- host's absolute rectangle share that physical screen coordinate
			-- system, while ViewportSize/WorldToViewportPoint omit the top inset.
			local projected = camera:WorldToScreenPoint(targetPosition)
			local projectedLocal = Vector2.new(projected.X, projected.Y) - host.AbsolutePosition
			local center = canvasSize * 0.5
			local direction = projectedLocal - center
			if projected.Z <= 0 then
				direction = -direction
			end
			if direction.Magnitude < 0.001 then
				direction = Vector2.new(0, -1)
			end

			local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
			local desktopScale = props.desktopScale or 1
			local edgeInset = HINTS.EDGE_CHEVRON_SIZE_PIXELS * 0.5 * desktopScale + HINTS.EDGE_CHEVRON_GUTTER_PIXELS
			local horizontalLeft = edgeInset + topLeftInset.X
			local horizontalRight = edgeInset + bottomRightInset.X
			local verticalTop = edgeInset + topLeftInset.Y
			local verticalBottom = edgeInset + bottomRightInset.Y
			local half = Vector2.new(
				math.max(1, (canvasSize.X - horizontalLeft - horizontalRight) * 0.5),
				math.max(1, (canvasSize.Y - verticalTop - verticalBottom) * 0.5)
			)
			local xScale = if math.abs(direction.X) > 0.001 then half.X / math.abs(direction.X) else math.huge
			local yScale = if math.abs(direction.Y) > 0.001 then half.Y / math.abs(direction.Y) else math.huge
			local position = center + direction * math.min(xScale, yScale)
			position = Vector2.new(
				clampAxis(position.X, horizontalLeft, canvasSize.X - horizontalRight, center.X),
				clampAxis(position.Y, verticalTop, canvasSize.Y - verticalBottom, center.Y)
			)
			root.Position = UDim2.fromOffset(math.floor(position.X + 0.5), math.floor(position.Y + 0.5))
			arrow.Rotation = math.deg(math.atan2(direction.Y, direction.X))
			root.Visible = true
		end
		local updateRef = props.updateRef
		if updateRef ~= nil then
			-- The target-arrow layer drives this same edge projection in its single render callback.
			updateRef.current = update
			return function(): ()
				updateRef.current = nil
			end
		end
		local function updateTarget(): ()
			update(props.target)
		end
		updateTarget()
		-- Camera movement changes screen direction every frame; target discovery stays on the refresh loop.
		local connection = RunService.RenderStepped:Connect(updateTarget)
		return function(): ()
			connection:Disconnect()
		end
	end, dependencies)

	return e(Chevron, {
		rootRef = rootRef,
		arrowRef = arrowRef,
		desktopScale = props.desktopScale,
		reducedMotion = props.reducedMotion,
		visible = props.visible,
	})
end

type ArrowTarget = {
	instance: Instance,
	adornee: Model | BasePart | Attachment,
	boundsOffset: CFrame,
	size: Vector3,
	worldItem: boolean,
	rootRef: { current: Frame? },
}

-- A loose world item stops being a target once someone grabs it or the grinder claims it;
-- a station, ore node or intake only while it is in Workspace.
local function isArrowTargetLive(instance: Instance, worldItem: boolean): boolean
	return if worldItem then isLooseWorldItem(instance) else instance:IsDescendantOf(Workspace)
end

local function collectArrowTargets(instances: { Instance }): { ArrowTarget }
	-- With no character (a respawn) the list keeps its given order rather than coming back empty.
	local origin = getRootPosition()
	local candidates: { { instance: Instance, distance: number, worldItem: boolean } } = {}
	for _, instance in instances do
		local position = getWorldPosition(instance)
		local worldItem = CollectionService:HasTag(instance, "WorldItem")
		if position ~= nil and isArrowTargetLive(instance, worldItem) then
			table.insert(candidates, {
				instance = instance,
				distance = if origin ~= nil then (position - origin).Magnitude else 0,
				worldItem = worldItem,
			})
		end
	end
	table.sort(candidates, function(a: { distance: number }, b: { distance: number }): boolean
		return a.distance < b.distance
	end)
	local targets: { ArrowTarget } = {}
	for _, candidate in candidates do
		local adornee = if candidate.worldItem then getHighlightAdornee(candidate.instance) else candidate.instance
		local boundsOffset = CFrame.identity
		local size: Vector3
		if adornee:IsA("Model") then
			local bounds, boundsSize = adornee:GetBoundingBox()
			boundsOffset = adornee:GetPivot():ToObjectSpace(bounds)
			size = boundsSize
		elseif adornee:IsA("BasePart") then
			size = adornee.Size
		elseif adornee:IsA("Attachment") then
			size = Vector3.zero
		else
			continue
		end
		table.insert(targets, {
			instance = candidate.instance,
			adornee = adornee :: Model | BasePart | Attachment,
			boundsOffset = boundsOffset,
			size = size,
			worldItem = candidate.worldItem,
			rootRef = { current = nil },
		})
		if #targets >= TARGET_ARROWS.MAX_TARGETS then
			break
		end
	end
	return targets
end

local function getArrowTop(target: ArrowTarget): Vector3
	local adornee = target.adornee
	if adornee:IsA("Attachment") then
		return adornee.WorldPosition + Vector3.yAxis * TARGET_ARROWS.LIFT_STUDS
	end
	local bounds = if adornee:IsA("Model") then adornee:GetPivot() * target.boundsOffset else adornee.CFrame
	local size = target.size
	local halfHeight = (
		math.abs(bounds.RightVector.Y) * size.X
		+ math.abs(bounds.UpVector.Y) * size.Y
		+ math.abs(bounds.LookVector.Y) * size.Z
	) * 0.5
	return bounds.Position + Vector3.yAxis * (halfHeight + TARGET_ARROWS.LIFT_STUDS)
end

type TargetArrowsProps = {
	instances: { Instance },
	-- The edge chevron points here when none of `instances` could carry an arrow.
	fallback: Instance?,
	desktopScale: number?,
	reducedMotion: boolean?,
}

local function TargetArrows(props: TargetArrowsProps): any
	local hostRef = React.useRef(nil)
	local edgeUpdateRef = React.useRef(nil) :: ChevronUpdateRef
	local targets: { ArrowTarget } = React.useMemo(function(): { ArrowTarget }
		return collectArrowTargets(props.instances)
	end, { props.instances })
	local dependencies: { { ArrowTarget } | number | Instance | boolean } =
		{ targets, props.desktopScale or 1, props.fallback or false }
	React.useEffect(function(): () -> ()
		local host = hostRef.current :: Frame?
		if host == nil then
			return noop
		end
		local scale = (props.desktopScale or 1) * TARGET_ARROWS.SIZE_PIXELS / HINTS.EDGE_CHEVRON_SIZE_PIXELS
		local tipOffset = (
			CHEVRON_STYLE.TIP_PIXELS.X
			- HINTS.EDGE_CHEVRON_SIZE_PIXELS * 0.5
			+ CHEVRON_STYLE.NUDGE_PIXELS
			+ TARGET_ARROWS.GAP_PIXELS
		) * scale
		local fallback = props.fallback
		local fallbackWorldItem = fallback ~= nil and CollectionService:HasTag(fallback, "WorldItem")
		-- Loose pieces and the camera move independently: project the cached bounds and recheck
		-- ownership every frame. Bounds discovery/sorting and all tables/Instances stay outside this callback.
		local function update(): ()
			local camera = Workspace.CurrentCamera
			local anyOnScreen = false
			local nearest: Instance? = nil
			for _, target in targets do
				local root = target.rootRef.current
				if root == nil then
					continue
				end
				root.Visible = false
				if
					not isArrowTargetLive(target.instance, target.worldItem)
					or not target.adornee:IsDescendantOf(Workspace)
				then
					continue
				end
				nearest = nearest or target.instance
				if camera == nil then
					continue
				end
				local projected, inViewport = camera:WorldToScreenPoint(getArrowTop(target))
				local position = Vector2.new(projected.X, projected.Y) - host.AbsolutePosition
				local viewport = host.AbsoluteSize
				if
					not inViewport
					or projected.Z <= 0
					or position.X < 0
					or position.X > viewport.X
					or position.Y < 0
					or position.Y > viewport.Y
					or viewport.X <= 0
					or viewport.Y <= 0
				then
					continue
				end
				root.Position = UDim2.fromOffset(math.floor(position.X + 0.5), math.floor(position.Y - tipOffset + 0.5))
				root.Visible = true
				anyOnScreen = true
			end
			if
				not anyOnScreen
				and #targets > 0
				and fallback ~= nil
				and isArrowTargetLive(fallback, fallbackWorldItem)
			then
				-- The arrow list is ordered when its instances change; the cue target is current.
				nearest = fallback
			elseif #targets == 0 and fallback ~= nil and camera ~= nil then
				local fallbackPosition = getWorldPosition(fallback)
				if fallbackPosition ~= nil then
					local projected, inViewport = camera:WorldToScreenPoint(fallbackPosition)
					local viewport = host.AbsoluteSize
					local position = Vector2.new(projected.X, projected.Y) - host.AbsolutePosition
					local onScreen = inViewport
						and projected.Z > 0
						and position.X >= 0
						and position.X <= viewport.X
						and position.Y >= 0
						and position.Y <= viewport.Y
					if onScreen then
						anyOnScreen = true
					else
						nearest = fallback
					end
				end
			end
			local updateEdge = edgeUpdateRef.current
			if updateEdge ~= nil then
				updateEdge(if anyOnScreen then nil else nearest)
			end
		end
		update()
		local connection = RunService.RenderStepped:Connect(update)
		return function(): ()
			connection:Disconnect()
		end
	end, dependencies)
	local children: { [string]: any } = {}
	for index, target in targets do
		children[`Target{index}`] = e(Chevron, {
			name = "AdaptiveGuidanceTargetArrow",
			rootRef = target.rootRef,
			rotation = 90,
			size = TARGET_ARROWS.SIZE_PIXELS,
			desktopScale = props.desktopScale,
			reducedMotion = props.reducedMotion,
			visible = true,
		})
	end
	children.Fallback = e(EdgeChevron, {
		visible = true,
		updateRef = edgeUpdateRef,
		desktopScale = props.desktopScale,
		reducedMotion = props.reducedMotion,
	})
	return e("Frame", {
		Name = "AdaptiveGuidanceTargetArrows",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ref = hostRef,
	}, children)
end

local function InteractPulse(props: any)
	React.useEffect(function()
		if not props.visible then
			return noop
		end
		local cancelled = false
		local pulseThread = task.spawn(function()
			local stroke: UIStroke? = nil
			while not cancelled do
				local button = findInteractButton()
				if button == nil then
					task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
					continue
				end
				local currentStroke = Instance.new("UIStroke")
				stroke = currentStroke
				currentStroke.Name = "AdaptiveGuidanceInteractPulse"
				currentStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				currentStroke.Color = GUIDANCE_STYLE.COLOR
				currentStroke.Thickness = 3
				currentStroke.Transparency = 0.02
				currentStroke.Parent = button
				if props.reducedMotion then
					while not cancelled and button.Parent ~= nil do
						task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
					end
				else
					local startedAt = os.clock()
					while not cancelled and button.Parent ~= nil do
						local alpha = (
							math.sin((os.clock() - startedAt) * math.pi * 2 / TUTORIAL.ACTIVE_PULSE_SECONDS) + 1
						) * 0.5
						currentStroke.Transparency = 0.08 + alpha * 0.5
						currentStroke.Thickness = 2 + (1 - alpha) * 2
						RunService.RenderStepped:Wait()
					end
				end
				if currentStroke.Parent ~= nil then
					currentStroke:Destroy()
				end
				stroke = nil
			end
			if stroke ~= nil and stroke.Parent ~= nil then
				stroke:Destroy()
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(pulseThread) ~= "dead" and coroutine.running() ~= pulseThread then
				task.cancel(pulseThread)
			end
			local button = findInteractButton()
			local stale = if button ~= nil then button:FindFirstChild("AdaptiveGuidanceInteractPulse") else nil
			if stale ~= nil then
				stale:Destroy()
			end
		end
	end, { props.visible, props.reducedMotion })
	return nil
end

local function getFlatFootprint(instance: Instance): number
	if instance:IsA("Model") then
		local _, size = instance:GetBoundingBox()
		return math.max(size.X, size.Z) * 0.5
	elseif instance:IsA("BasePart") then
		return math.max(instance.Size.X, instance.Size.Z) * 0.5
	end
	return 0
end

type GroundTrailProps = {
	target: Instance,
}

-- Glowing dashes on the ground from the player toward the target. The dash pool is made
-- once per mount. The dashes follow the player every frame while the player or the target
-- moves; the ray filter is rebuilt on a TRAIL_REFRESH_SECONDS loop.
local function GroundTrail(props: GroundTrailProps): any
	local dashesRef = React.useRef(nil :: { BasePart }?)
	local folderRef = React.useRef(nil :: Folder?)
	React.useEffect(function(): () -> ()
		local folder = Instance.new("Folder")
		folder.Name = GUIDANCE_STYLE.TRAIL_FOLDER_NAME
		local dashes: { BasePart } = {}
		for index = 1, GUIDANCE_STYLE.TRAIL_MAX_SEGMENTS do
			local dash = Instance.new("Part")
			dash.Name = `Dash{index}`
			dash.Anchored = true
			dash.CanCollide = false
			dash.CanQuery = false
			dash.CanTouch = false
			dash.CastShadow = false
			dash.Material = Enum.Material.Neon
			dash.Color = GUIDANCE_STYLE.COLOR
			dash.Size = Vector3.new(
				GUIDANCE_STYLE.TRAIL_WIDTH_STUDS,
				GUIDANCE_STYLE.TRAIL_THICKNESS_STUDS,
				GUIDANCE_STYLE.TRAIL_DASH_STUDS
			)
			dash.Transparency = 1
			dash.Parent = folder
			dashes[index] = dash
		end
		folder.Parent = Workspace
		dashesRef.current = dashes
		folderRef.current = folder
		return function(): ()
			dashesRef.current = nil
			folderRef.current = nil
			folder:Destroy()
		end
	end, {})

	React.useEffect(function(): () -> ()
		local dashes = dashesRef.current
		local folder = folderRef.current
		if dashes == nil or folder == nil then
			return noop
		end
		local target = props.target
		local adornee = getHighlightAdornee(target)
		local footprint = getFlatFootprint(adornee)
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.IgnoreWater = true
		rayParams.RespectCanCollide = true
		local distances: { number } = {}
		local transparencies: { number } = {}
		local excluded: { Instance } = {}
		local movedParts: { BasePart } = {}
		local movedFrames: { CFrame } = {}
		local rayDrop = Vector3.new(0, -GUIDANCE_STYLE.TRAIL_RAY_DEPTH_STUDS, 0)

		local function hide(dash: BasePart): ()
			if dash.Transparency ~= 1 then
				dash.Transparency = 1
			end
		end

		-- Characters walk across the line; the trail and the target never hold it up. Walking
		-- the tagged items is the costly part, so it runs on the slow loop, not every frame.
		local function rebuildFilter(): ()
			table.clear(excluded)
			table.insert(excluded, folder)
			table.insert(excluded, adornee)
			for _, player in Players:GetPlayers() do
				if player.Character ~= nil then
					table.insert(excluded, player.Character)
				end
			end
			for _, item in CollectionService:GetTagged("WorldItem") do
				if item:GetAttribute("State") == "Dragged" then
					table.insert(excluded, getHighlightAdornee(item))
				end
			end
			rayParams.FilterDescendantsInstances = excluded
		end

		local lastRoot: Vector3? = nil
		local lastGoal: Vector3? = nil
		local function update(force: boolean): ()
			local root = getRootPosition()
			local goal = getWorldPosition(target)
			if
				not force
				and root ~= nil
				and goal ~= nil
				and lastRoot ~= nil
				and lastGoal ~= nil
				and (root - lastRoot).Magnitude < GUIDANCE_STYLE.TRAIL_MOVE_EPSILON_STUDS
				and (goal - lastGoal).Magnitude < GUIDANCE_STYLE.TRAIL_MOVE_EPSILON_STUDS
			then
				return
			end
			lastRoot, lastGoal = root, goal
			local flat = if root ~= nil and goal ~= nil
				then Vector3.new(goal.X - root.X, 0, goal.Z - root.Z)
				else Vector3.zero
			local distance = flat.Magnitude
			local count = if root ~= nil
					and goal ~= nil
					and distance > 0.001
				then GuidanceTrailRules.Layout(distance, footprint, GUIDANCE_STYLE, distances, transparencies)
				else 0
			if count == 0 or root == nil or goal == nil then
				for _, dash in dashes do
					hide(dash)
				end
				return
			end
			table.clear(movedParts)
			table.clear(movedFrames)
			local direction = flat.Unit
			for index, dash in dashes do
				-- Fully faded end dashes need no ray.
				if index > count or transparencies[index] >= 1 then
					hide(dash)
					continue
				end
				local along = distances[index] + GUIDANCE_STYLE.TRAIL_DASH_STUDS * 0.5
				local height = goal.Y + (root.Y - goal.Y) * math.min(1, along / distance)
				local point = goal - direction * along
				local origin = Vector3.new(point.X, height + GUIDANCE_STYLE.TRAIL_RAY_HEIGHT_STUDS, point.Z)
				local hit = Workspace:Raycast(origin, rayDrop, rayParams)
				local forward = if hit ~= nil then direction - hit.Normal * direction:Dot(hit.Normal) else Vector3.zero
				if hit == nil or forward.Magnitude < 0.001 then
					hide(dash)
					continue
				end
				local position = hit.Position + hit.Normal * GUIDANCE_STYLE.TRAIL_GROUND_LIFT_STUDS
				table.insert(movedParts, dash)
				table.insert(movedFrames, CFrame.lookAt(position, position + forward.Unit, hit.Normal))
				if dash.Transparency ~= transparencies[index] then
					dash.Transparency = transparencies[index]
				end
			end
			if #movedParts > 0 then
				Workspace:BulkMoveTo(movedParts, movedFrames, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end

		local cancelled = false
		local thread = task.spawn(function()
			while not cancelled do
				rebuildFilter()
				update(true)
				task.wait(GUIDANCE_STYLE.TRAIL_REFRESH_SECONDS)
			end
		end)
		-- Per-frame so the line turns with the player instead of in quarter-second steps. A
		-- still frame costs two position reads; a moving one costs at most TRAIL_MAX_SEGMENTS
		-- short downward rays and one BulkMoveTo (its CFrames are the only allocations).
		local frameConnection = RunService.RenderStepped:Connect(function(): ()
			update(false)
		end)
		return function(): ()
			cancelled = true
			frameConnection:Disconnect()
			if coroutine.status(thread) ~= "dead" and coroutine.running() ~= thread then
				task.cancel(thread)
			end
			for _, dash in dashes do
				hide(dash)
			end
		end
	end, { props.target })
	return nil
end

local function AdaptiveGuidance(props: any)
	local target, setTarget = React.useState({ instance = nil, kind = nil, inView = false } :: GuidanceTarget)
	local contextTarget, setContextTarget =
		React.useState({ instance = nil, kind = nil, inView = false } :: GuidanceTarget)
	local observedMask, setObservedMask = React.useState(0)
	-- The server leaves the mask unset until the profile loads; until then the lessons can't
	-- tell a returning player from a new one.
	local observedKnown, setObservedKnown = React.useState(false)
	-- Set by the server once this run is counted; a player of unknown standing gets full marks.
	local savedFullGuidance, setSavedFullGuidance = React.useState(true)
	local fighterEngaged, setFighterEngaged = React.useState(false)
	local openingState, setOpeningState = React.useState({} :: any)
	local selectedCoalNodeRef = React.useRef(nil)
	local coalSearchRef = React.useRef({ signature = "", nextIndex = 1 } :: CoalSearchState)
	local telemetryRevisionRef = React.useRef(0)
	local maximumHintTierRef = React.useRef(0)
	local guidanceEnabledRef = React.useRef(props.helpRequested == true)
	local pendingHelpRequestRef = React.useRef(false)
	local previousTelemetryRef = React.useRef({
		cueId = nil,
		hintTier = 0,
		signature = "",
	} :: TelemetryState)
	local objectiveTextRef = React.useRef(nil :: string?)
	local objectiveStepRef = React.useRef(nil :: string?)
	local stalledKey, setStalledKey = React.useState("")
	-- A raid, low oxygen or a screen in the way pauses the lessons and the goal line's idle clock.
	local guidancePaused = props.visible ~= true
		or props.blocked == true
		or openingState.raidThreat == true
		or openingState.oxygenUrgent == true
	local lessons = useDayOneLessons(
		props.helpRequested == true and observedKnown and props.phase == GameConfig.RUN_OPENING.PHASES.NORMAL_RUN,
		guidancePaused,
		observedMask,
		props.helpRequested == true and observedKnown
	)
	local lessonStep: string? = lessons.step
	local lessonsBusy = lessons.busy
	-- The oxygen lesson opens the fabricator on its recipe (CraftingUIController).
	local fabricatorFocus: string? = if lessonStep == "OxygenCapacity"
		then TUTORIAL.DAY_ONE_LESSONS.OXYGEN_RECIPE_ID
		else nil
	React.useEffect(function(): () -> ()
		local attributeName = TUTORIAL.DAY_ONE_LESSONS.FABRICATOR_FOCUS_ATTRIBUTE_NAME
		localPlayer:SetAttribute(attributeName, fabricatorFocus)
		return function(): ()
			localPlayer:SetAttribute(attributeName, nil)
		end
	end, { fabricatorFocus or false })
	-- The goal line starts once the lessons are done: saved before, or finished this run.
	local goals, revealGoal = useGoalLadder(
		props.helpRequested == true
			and observedKnown
			and props.phase == GameConfig.RUN_OPENING.PHASES.NORMAL_RUN
			and (TutorialRules.IsDayOneLessonsDone(observedMask) or lessons.finished),
		guidancePaused
	)
	local goalId: string? = goals.goalId
	local revealGoalRef = React.useRef(revealGoal)
	revealGoalRef.current = revealGoal

	React.useEffect(function()
		local maskAttribute = TUTORIAL.CLIENT_OBSERVED_MASK_ATTRIBUTE_NAME
		local fullGuidanceAttribute = TUTORIAL.CLIENT_FULL_GUIDANCE_ATTRIBUTE_NAME
		local function refreshObserved()
			local maskValue = localPlayer:GetAttribute(maskAttribute)
			setObservedMask(if type(maskValue) == "number" then math.max(0, math.floor(maskValue)) else 0)
			setObservedKnown(type(maskValue) == "number")
		end
		local function refreshFullGuidance()
			setSavedFullGuidance(localPlayer:GetAttribute(fullGuidanceAttribute) ~= false)
		end
		refreshObserved()
		refreshFullGuidance()
		local maskConnection = localPlayer:GetAttributeChangedSignal(maskAttribute):Connect(refreshObserved)
		local fullGuidanceConnection =
			localPlayer:GetAttributeChangedSignal(fullGuidanceAttribute):Connect(refreshFullGuidance)
		return function()
			maskConnection:Disconnect()
			fullGuidanceConnection:Disconnect()
		end
	end, {})

	React.useEffect(function()
		setFighterEngaged(false)
		if props.phase ~= GameConfig.RUN_OPENING.PHASES.FIRST_CONTACT then
			return noop
		end
		local callback = function(data: any)
			if data.accepted == true and data.target ~= nil then
				setFighterEngaged(true)
			end
		end
		Network.Packets.MeleeFeedback.listen(callback)
		return function()
			removePacketListener(Network.Packets.MeleeFeedback, callback)
		end
	end, { props.phase })

	React.useEffect(function()
		local cancelled = false
		local guidanceEnabled = props.helpRequested == true
		if not guidanceEnabled then
			setTarget({ instance = nil, kind = nil, inView = false })
			setContextTarget({ instance = nil, kind = nil, inView = false })
		end
		local function refresh()
			local phases = GameConfig.RUN_OPENING.PHASES
			if not guidanceEnabled or props.blocked == true or props.phase == phases.BLACKOUT then
				return
			end
			refreshOcclusionFilter()
			local openingTarget: Instance? = nil
			local targetKind: OpeningCueArbiter.TargetKind? = nil
			local highlights: { Instance }? = nil
			local braceletStep: string? = nil
			local braceletCoal: number? = nil
			local carryingOre = false
			local config = GameConfig.BRACELET_ONBOARDING
			local pickaxeClaimed = localPlayer:GetAttribute(GameConfig.RUN_OPENING.PICKAXES.CLAIMED_ATTRIBUTE_NAME)
				== true
			if
				not pickaxeClaimed
				and (
					props.phase == phases.COLLECT_PICKAXES
					or props.phase == phases.FIRST_CONTACT
					or props.phase == phases.NORMAL_RUN
				)
			then
				local pickaxes = looseItemsWithAttribute(GameConfig.RUN_OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME)
				highlights = pickaxes
				openingTarget = findNearest(pickaxes)
				targetKind = "Pickaxe"
			elseif props.phase == phases.RESTORE_GENERATOR then
				local carryingFuel = findCarriedFuel() ~= nil
				openingTarget = if carryingFuel then getGeneratorGuidanceTarget() else findEmergencyFuel()
				targetKind = if carryingFuel then "GeneratorIntake" else "Fuel"
				if not carryingFuel then
					highlights = looseItemsWithAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME)
				end
			elseif
				props.phase == phases.NORMAL_RUN
				and localPlayer:GetAttribute(config.ACQUIRED_ATTRIBUTE_NAME) ~= true
			then
				local output = findBraceletOutput()
				local carriedCoal = findNearest(
					CollectionService:GetTagged("WorldItem"),
					function(item: Instance): boolean
						return isCoalItem(item)
							and item:IsDescendantOf(Workspace)
							and item:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME) == nil
							and item:GetAttribute("State") == "Dragged"
							and item:GetAttribute("DragOwnerUserId") == localPlayer.UserId
					end
				)
				local materialAttribute = CraftingCatalog.GetMaterialAttributeName("Coal")
				local coal = if materialAttribute ~= nil then numberAttribute(localPlayer, materialAttribute) else 0
				local pendingCoal = 0
				local grinderConfig = GameConfig.CRAFTING.GRINDER
				for _, item in CollectionService:GetTagged("WorldItem") do
					local itemType = item:GetAttribute("ItemType")
					local definition = if type(itemType) == "string" then grinderConfig.ITEMS[itemType] else nil
					if definition ~= nil then
						pendingCoal += OpeningLessonRules.GetPendingCoalYield(
							definition.materialId,
							definition.yieldCount,
							item:GetAttribute(grinderConfig.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME),
							localPlayer.UserId,
							item:IsDescendantOf(Workspace),
							item:GetAttribute("OpeningCoalProcessed") == true
						)
					end
				end
				local sharedCoal = coal + pendingCoal
				braceletCoal = sharedCoal
				local drops = coalDrops(selectedCoalNodeRef.current)
				braceletStep = OpeningLessonRules.ResolveStep(
					false,
					output ~= nil,
					carriedCoal ~= nil,
					sharedCoal,
					config.COAL_COST,
					#drops > 0,
					numberAttribute(Workspace, config.UNFUNDED_COUNT_ATTRIBUTE_NAME)
				)
				if braceletStep == "EquipBracelet" then
					openingTarget, targetKind = output, "Bracelet"
				elseif braceletStep == "WaitForBracelet" then
					openingTarget, targetKind = nil, nil
				elseif braceletStep == "GrindCoal" then
					openingTarget, targetKind = getCraftStation(GameConfig.CRAFTING.GRINDER.MODEL_NAME), "Grinder"
				elseif braceletStep == "CraftBracelet" then
					openingTarget, targetKind = getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME), "Fabricator"
				elseif braceletStep == "CollectCoal" then
					openingTarget, targetKind = findNearest(drops), "Coal"
					highlights = drops
				else
					openingTarget = findCoalNode(
						selectedCoalNodeRef.current,
						math.max(1, config.COAL_COST - sharedCoal),
						coalSearchRef.current
					)
					targetKind = "Ore"
					if openingTarget ~= nil then
						selectedCoalNodeRef.current = openingTarget:GetAttribute("NodeId")
					end
				end
			elseif props.phase == phases.NORMAL_RUN and lessonStep ~= nil then
				if lessonStep == "MineOre" then
					openingTarget, targetKind =
						findNearest(CollectionService:GetTagged("OreNode"), isMineableOre), "Ore"
				elseif lessonStep == "PickUpOre" then
					-- A piece on the ground, the player's own drops first; else a rock to mine.
					local own = findNearest(CollectionService:GetTagged("WorldItem"), function(item: Instance): boolean
						return isOrePiece(item)
							and isLooseWorldItem(item)
							and item:GetAttribute("SpawnSourceUserId") == localPlayer.UserId
					end, HINTS.CONTEXT_HELP_RADIUS_STUDS)
					openingTarget, targetKind = own or findOreToGather(), "Ore"
				elseif lessonStep == "StoreOre" then
					-- Carrying ore, the card says how to store it and nothing in the world needs
					-- pointing at; otherwise the arrow leads to ore.
					carryingOre = findCarriedOre() ~= nil
					if not carryingOre then
						openingTarget = findOreToGather()
						targetKind = "Ore"
					end
				elseif lessonStep == "OxygenCapacity" then
					local oxygenTarget, materialId = getOxygenLessonTarget()
					if oxygenTarget == "Grinder" then
						openingTarget, targetKind = getCraftStation(GameConfig.CRAFTING.GRINDER.MODEL_NAME), "Grinder"
					elseif oxygenTarget == "Gather" and materialId ~= nil then
						openingTarget, targetKind = findMaterialToGather(materialId), "Ore"
					else
						openingTarget, targetKind = getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME), "Fabricator"
					end
				elseif lessonStep == "RescueAstronaut" then
					openingTarget, targetKind = findTutorialAstronaut(), "Astronaut"
				elseif lessonStep == "ReturnAstronaut" then
					-- Lying free it needs picking up; carried or stored, it goes to the shield.
					local astronaut = findTutorialAstronaut()
					local handle = if astronaut ~= nil
						then astronaut:FindFirstChild(GameConfig.RESCUE.INTERACTION_ROOT_NAME)
						else nil
					if astronaut ~= nil and handle ~= nil and handle:GetAttribute("State") ~= "Dragged" then
						openingTarget, targetKind = astronaut, "Astronaut"
					else
						openingTarget, targetKind = getGeneratorGuidanceTarget(), "GeneratorIntake"
					end
				elseif lessonStep ~= "LeaveShield" then
					-- Fuel and the way back into the shield both lead to the generator.
					openingTarget, targetKind = getGeneratorGuidanceTarget(), "GeneratorIntake"
				end
			elseif props.phase == phases.NORMAL_RUN and goalId ~= nil then
				-- Generator and day goals both come down to feeding the generator: fuel in hand or
				-- in the bracelet goes to it, otherwise ore to gather. Astronaut locations are
				-- never revealed (docs/DESIGN.md, Astronaut rescues), so a rescue goal has no mark.
				-- A generator takes no fuel only at its top level with a full bar, so late day goals
				-- have nothing to point at then.
				local goal = GoalLadderRules.GetGoal(goalId)
				local generator = GameConfig.GENERATOR
				local marker = getGeneratorMarker()
				local takesFuel = marker ~= nil
					and ShieldFuelRules.CanAcceptFuel(
						numberAttribute(marker, TUTORIAL.DAY_ONE_LESSONS.GENERATOR_LEVEL_ATTRIBUTE_NAME),
						numberAttribute(marker, GOAL_LADDER.GENERATOR_FUEL_ATTRIBUTE_NAME),
						generator.FIRST_ACTIVE_LEVEL,
						#generator.LEVELS,
						generator.MAX_FUEL_PERCENT
					)
				if goal ~= nil and goal.kind ~= "Rescues" and takesFuel then
					if
						findCarriedFuel() ~= nil
						or numberAttribute(localPlayer, TUTORIAL.DAY_ONE_LESSONS.SACK_FUEL_COUNT_ATTRIBUTE_NAME) > 0
					then
						openingTarget, targetKind = getGeneratorGuidanceTarget(), "GeneratorIntake"
					else
						openingTarget, targetKind = findOreToGather(), "Ore"
					end
				end
			end
			if cancelled then
				return
			end
			local oxygen = numberAttribute(localPlayer, "Oxygen")
			local maxOxygen = numberAttribute(localPlayer, "MaxOxygen")
			local raidThreat = OpeningCueArbiter.IsRaidThreat(Workspace:GetAttribute(GameConfig.RAIDS.ATTRIBUTES.STATE))
			setOpeningState({
				braceletStep = braceletStep,
				braceletCoal = braceletCoal,
				carryingOre = carryingOre,
				pickaxeClaimed = pickaxeClaimed,
				oxygenUrgent = (props.phase == phases.NORMAL_RUN or props.phase == phases.RESTORE_GENERATOR)
					and maxOxygen > 0
					and oxygen / maxOxygen <= GameConfig.OXYGEN.LOW_WARNING_RATIO,
				raidThreat = raidThreat,
			})
			setTarget({
				instance = openingTarget,
				kind = targetKind,
				inView = targetIsInView(openingTarget),
				instances = highlights,
			})
			local nextContextTarget: Instance? = nil
			local nextContextKind: OpeningCueArbiter.TargetKind? = nil
			if
				props.phase == phases.NORMAL_RUN
				and pickaxeClaimed
				and braceletStep == nil
				and not lessonsBusy
				and goalId == nil
			then
				nextContextTarget, nextContextKind = findContextTarget(observedMask, HINTS.CONTEXT_HELP_RADIUS_STUDS)
			end
			setContextTarget({
				instance = nextContextTarget,
				kind = nextContextKind,
				inView = targetIsInView(nextContextTarget),
			})
		end
		local refreshThread = task.spawn(function()
			while not cancelled do
				refresh()
				task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(refreshThread) ~= "dead" and coroutine.running() ~= refreshThread then
				task.cancel(refreshThread)
			end
		end
	end, {
		props.phase,
		props.phaseStartedAt,
		props.helpRequested,
		props.blocked,
		observedMask,
		lessonStep or false,
		lessonsBusy,
		goalId or false,
	})

	local phaseElapsed = if type(props.phaseStartedAt) == "number"
		then math.max(0, props.now - props.phaseStartedAt)
		else 0
	local cue = OpeningCueArbiter.Resolve({
		phase = props.phase,
		phaseElapsed = phaseElapsed,
		helpRequested = props.helpRequested == true,
		blocked = props.visible ~= true or props.blocked == true,
		carryingFuel = target.kind == "GeneratorIntake",
		targetAvailable = target.instance ~= nil,
		targetInView = target.inView,
		fighterEngaged = fighterEngaged,
		contextTargetKind = contextTarget.kind,
		contextTargetInView = contextTarget.inView,
		braceletStep = openingState.braceletStep,
		braceletCoal = openingState.braceletCoal,
		pickaxeClaimed = openingState.pickaxeClaimed,
		oxygenUrgent = openingState.oxygenUrgent,
		raidThreat = openingState.raidThreat,
		lessonStep = lessonStep,
		lessonTargetKind = if lessonStep ~= nil then target.kind else nil,
		goalId = goalId,
		goalTargetKind = if goalId ~= nil then target.kind else nil,
	})
	local cueTarget = if cue ~= nil and string.sub(cue.id, 1, 7) ~= "Context"
		then target.instance
		else if cue ~= nil then contextTarget.instance else nil
	local telemetryCueId = if cue ~= nil then OpeningCueArbiter.GetTelemetryCueId(cue) else nil
	local hintTier = if cue ~= nil then OpeningCueArbiter.GetHintTier(cue) else 0
	local helpRequested = props.helpRequested == true
	local telemetrySignature = if telemetryCueId ~= nil and cue ~= nil
		then `{telemetryCueId}:{hintTier}:{cue.targetPresentation}:{if helpRequested then "Help" else "Automatic"}`
		else ""
	local fullGuidance = props.fullGuidance ~= false and savedFullGuidance
	local isLessonCue = cue ~= nil and string.sub(cue.id, 1, 6) == "Lesson"
	-- An infinite run's goal line reads "Survive Past Day" (HUDNotificationSources stays engine-free).
	local infiniteRun = Workspace:GetAttribute(GameConfig.RUN.MODE_ATTRIBUTE) == GameConfig.RUN.MODES.INFINITE
	-- Carrying ore on the store-ore card: how to store it, for keyboard or touch, and whether
	-- the bracelet is out yet. Gamepad has no store button, so it keeps the plain card.
	local storeHint: HUDNotificationSources.StoreHint? = nil
	if isLessonCue and lessonStep == "StoreOre" and openingState.carryingOre == true then
		local input =
			DropHintRules.ResolveInput(UserInputService.PreferredInput.Name, UserInputService:GetLastInputType().Name)
		local equipped = localPlayer:GetAttribute(HUDConfig.HINTS.ATTRIBUTES.EQUIPPED_ITEM)
		local braceletOut = type(equipped) == "string" and UpgradeCatalog.IsStorageItem(equipped)
		if input == "Keyboard" then
			storeHint = if braceletOut then "PressKey" else "HoldKey"
		elseif input == "Touch" then
			storeHint = if braceletOut then "TapStore" else "HoldTouch"
		end
	end
	local objective = HUDNotificationSources.Objective(
		if cue ~= nil and cue.instruction ~= nil then cue.id else nil,
		props.phase,
		openingState.pickaxeClaimed == true,
		openingState.braceletCoal or 0,
		lessons.stored,
		infiniteRun,
		storeHint
	)
	-- A finished lesson whose card a pause cleared (low oxygen, a raid) doesn't pop its card
	-- again just before its payoff; a card a blocker kept (a menu) stays for its done mark.
	if isLessonCue and lessons.payoffPending and objectiveStepRef.current == nil then
		objective = nil
	end
	-- A returning player's opening cards take their slot without the centre pop. Lessons run
	-- once per player, so theirs always pop.
	if objective ~= nil and not fullGuidance and not isLessonCue then
		objective.spotlight = false
	end
	local objectiveText = if objective ~= nil then objective.text else nil
	local objectiveStep = if objective ~= nil then objective.step else nil
	-- A finished lesson's card shows its done mark with the count completed.
	local lessonDoneObjective = if lessons.completedCueId ~= nil
		then HUDNotificationSources.Objective(
			lessons.completedCueId,
			props.phase,
			true,
			0,
			TUTORIAL.DAY_ONE_LESSONS.STORE_ORE_COUNT
		)
		else nil
	local lessonDoneStep = if lessonDoneObjective ~= nil then lessonDoneObjective.step else nil
	local lessonDoneText = if lessonDoneObjective ~= nil then lessonDoneObjective.text else nil
	-- The step too: the "Mine Ore" context hint and the Mine Ore lesson card share their text, and
	-- a text-only key kept the hint's step, so the lesson card never popped or got its done mark.
	local objectiveDependencies: { string | boolean } = {
		objectiveText or "",
		objectiveStep or "",
		props.visible == true,
		helpRequested,
		props.blocked == true,
	}
	-- The objective pill is the tutorial's step card. A new step pops it at the screen centre
	-- (HUDNotificationView's spotlight); a new count on the same step bumps it in place; a
	-- finished step first shows its done mark with the confirm sound.
	React.useEffect(function(): () -> ()
		if props.visible ~= true or not helpRequested then
			HUDNotifications.Clear("objective")
			objectiveTextRef.current = nil
			objectiveStepRef.current = nil
			return noop
		end
		if
			props.blocked == true
			or (objectiveText == objectiveTextRef.current and objectiveStep == objectiveStepRef.current)
		then
			return noop
		end
		local previousStep, previousText = objectiveStepRef.current, objectiveTextRef.current
		objectiveTextRef.current = objectiveText
		objectiveStepRef.current = objectiveStep
		local function showNext(): ()
			if objective ~= nil then
				HUDNotificationSources.Publish(objective)
			else
				HUDNotifications.Clear("objective")
			end
		end
		if objective ~= nil and previousText ~= nil and previousStep == objectiveStep then
			HUDNotifications.Update("objective", objective.text)
			return noop
		end
		local braceletEquipped = localPlayer:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME)
			== true
		local lessonFinished = previousStep ~= nil and previousStep == lessonDoneStep and previousStep ~= objectiveStep
		local finished = previousText ~= nil
			and (
				HUDNotificationSources.IsObjectiveProgress(previousStep, objectiveStep)
				or (previousStep == FINAL_OBJECTIVE_STEP and braceletEquipped)
				or lessonFinished
			)
		if not finished then
			showNext()
			return noop
		end
		local doneText = if lessonFinished and lessonDoneText ~= nil then lessonDoneText else previousText :: string
		HUDNotifications.Update("objective", HUDNotificationSources.ObjectiveDone(doneText))
		SoundCues.play(GUIDANCE_STYLE.STEP_DONE_SOUND)
		local nextThread = task.delay(GUIDANCE_STYLE.STEP_DONE_SECONDS, showNext)
		return function(): ()
			if coroutine.status(nextThread) == "suspended" then
				task.cancel(nextThread)
				-- The done mark is still up: forget it, so the next run shows its step as new.
				objectiveTextRef.current = nil
				objectiveStepRef.current = nil
			end
		end
	end, objectiveDependencies)
	React.useEffect(function(): () -> ()
		return function(): ()
			HUDNotifications.Clear("objective")
		end
	end, {})

	local telemetryDependencies: { string | boolean } = { telemetrySignature, helpRequested }
	React.useEffect(function()
		if not helpRequested then
			pendingHelpRequestRef.current = false
		elseif not guidanceEnabledRef.current then
			pendingHelpRequestRef.current = true
		end
		guidanceEnabledRef.current = helpRequested
		local previous = previousTelemetryRef.current :: TelemetryState
		if telemetrySignature == previous.signature then
			return noop
		end

		local outgoingCueId = telemetryCueId
		local reason: string
		if outgoingCueId == nil then
			outgoingCueId = previous.cueId
			reason = "Resolved"
		elseif pendingHelpRequestRef.current then
			reason = "HelpRequested"
		elseif previous.cueId == nil then
			reason = "Shown"
		elseif hintTier > previous.hintTier then
			reason = "Escalated"
		elseif outgoingCueId ~= previous.cueId then
			reason = "Shown"
		else
			reason = "Resolved"
		end

		maximumHintTierRef.current = math.max(maximumHintTierRef.current, hintTier)
		if outgoingCueId ~= nil then
			telemetryRevisionRef.current = math.min(4294967295, telemetryRevisionRef.current + 1)
			FoundationNetwork.Packets.GuidanceCueTelemetry.send({
				cueId = outgoingCueId,
				cueRevision = telemetryRevisionRef.current,
				reason = reason,
				maxHintTier = maximumHintTierRef.current,
				inputClass = getInputClass(),
			})
		end
		if telemetryCueId ~= nil then
			pendingHelpRequestRef.current = false
		end
		previousTelemetryRef.current = {
			cueId = telemetryCueId,
			hintTier = hintTier,
			signature = telemetrySignature,
		}
		return noop
	end, telemetryDependencies)

	-- A step stalls when it shows this long with no progress (no new step and no new count).
	local stallKey = if cue ~= nil then `{cue.id}|{objectiveText or ""}` else ""
	React.useEffect(function(): () -> ()
		if stallKey == "" then
			return noop
		end
		local stallThread = task.delay(HINTS.NO_PROGRESS_SECONDS, function(): ()
			setStalledKey(stallKey)
		end)
		return function(): ()
			if coroutine.status(stallThread) == "suspended" then
				task.cancel(stallThread)
			end
		end
	end, { stallKey })
	-- A player's first runs get the marks at once on opening steps. Lessons, and every step for
	-- a returning player, get them only on a stall, so nobody is nagged.
	-- The goal line is quiet: its marks show only after GOAL_LADDER.IDLE_SECONDS without
	-- progress, or at once when the player taps the line.
	local isGoalCue = cue ~= nil and string.sub(cue.id, 1, 4) == "Goal"
	-- The rescue lesson's whole point is finding the astronaut, so its marks show at once.
	local marksAtOnce = isLessonCue
		and lessonStep ~= nil
		and TUTORIAL.DAY_ONE_LESSONS.MARKS_AT_ONCE_STEPS[lessonStep] == true
	local marksAllowed = if isGoalCue
		then goals.marks
		else (stallKey ~= "" and stalledKey == stallKey) or (fullGuidance and not isLessonCue) or marksAtOnce
	-- Tappable only when its marks would point somewhere (not a rescue, not a full generator).
	local goalTappable = isGoalCue and cue ~= nil and cue.targetKind ~= nil
	React.useEffect(function(): () -> ()
		if not goalTappable then
			return noop
		end
		HUDNotifications.SetActivated("objective", function(): ()
			revealGoalRef.current()
		end)
		return function(): ()
			HUDNotifications.SetActivated("objective", nil)
		end
	end, { goalTappable })

	-- Every cue with a world target gets the full set of marks: a highlight and an arrow on
	-- each target, and the edge chevron when none is on screen. "Highlight" and "EdgeChevron"
	-- only differ in what the arbiter reports for telemetry.
	local showTarget = marksAllowed and cue ~= nil and cue.targetPresentation ~= "None" and cueTarget ~= nil
	local isContextCue = cue ~= nil and string.sub(cue.id, 1, 7) == "Context"
	local singleTarget: { Instance } = React.useMemo(function(): { Instance }
		return if cueTarget ~= nil then { cueTarget } else EMPTY_INSTANCES
	end, { cueTarget or false })
	local guideInstances: { Instance } = if not showTarget
		then EMPTY_INSTANCES
		elseif not isContextCue and target.instances ~= nil then target.instances
		else singleTarget
	-- The refresh loop rebuilds the target list every tick; keep the old one while it holds
	-- the same instances, so the highlights (and their pulse) aren't recreated each tick.
	local highlightListRef = React.useRef(EMPTY_INSTANCES)
	if not sameInstances(highlightListRef.current, guideInstances) then
		highlightListRef.current = guideInstances
	end
	local highlightInstances: { Instance } = highlightListRef.current
	local highlightDependencies: { { Instance } | boolean } = { highlightInstances, props.reducedMotion == true }
	React.useEffect(function(): () -> ()
		if #highlightInstances == 0 then
			return noop
		end
		local highlights: { Highlight } = {}
		local pulses: { Tween } = {}
		for _, instance in highlightInstances do
			local highlight = Instance.new("Highlight")
			highlight.Name = "AdaptiveGuidanceTargetHighlight"
			highlight.Adornee = getHighlightAdornee(instance)
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.FillColor = GUIDANCE_STYLE.COLOR
			highlight.FillTransparency = GUIDANCE_STYLE.FILL_TRANSPARENCY
			highlight.OutlineColor = GUIDANCE_STYLE.COLOR
			highlight.OutlineTransparency = GUIDANCE_STYLE.OUTLINE_TRANSPARENCY
			highlight.Parent = Workspace
			table.insert(highlights, highlight)
			if props.reducedMotion ~= true then
				local pulse = TweenService:Create(
					highlight,
					TweenInfo.new(
						GUIDANCE_STYLE.OUTLINE_PULSE_SECONDS,
						Enum.EasingStyle.Sine,
						Enum.EasingDirection.InOut,
						-1,
						true
					),
					{ OutlineTransparency = GUIDANCE_STYLE.OUTLINE_PULSE_TRANSPARENCY }
				)
				pulse:Play()
				table.insert(pulses, pulse)
			end
		end
		return function()
			for _, pulse in pulses do
				pulse:Cancel()
			end
			for _, highlight in highlights do
				highlight:Destroy()
			end
		end
	end, highlightDependencies)
	if props.helpRequested ~= true then
		return nil
	end

	local targetArrowsEnabled = showTarget and #highlightInstances > 0
	return e(React.Fragment, nil, {
		TargetArrows = if targetArrowsEnabled and cue ~= nil
			then e(TargetArrows, {
				key = cue.id,
				instances = highlightInstances,
				fallback = cueTarget,
				desktopScale = props.desktopScale,
				reducedMotion = props.reducedMotion,
			})
			else nil,
		Trail = if showTarget and cueTarget ~= nil then e(GroundTrail, { target = cueTarget }) else nil,
		Interact = e(InteractPulse, {
			reducedMotion = props.reducedMotion,
			visible = marksAllowed and cue ~= nil and cue.pulseInteract,
		}),
	})
end

return AdaptiveGuidance
