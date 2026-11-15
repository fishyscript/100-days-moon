--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any
local ReactRoblox = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ReactRoblox")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local Components = require(script.Parent.Components)
local Theme = require(script.Parent.Theme)
local Moon = require(ReplicatedStorage.Shared.Config.MoonUIConfig)

local e = React.createElement
local Colors = table.clone(Theme.Colors)
Colors.Accent = Moon.CYAN
Colors.PrimaryText = Moon.ICE
Colors.MutedText = Moon.MUTED
Colors.Background = Moon.NAVY
Colors.Warning = Moon.WARNING
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local HINTS = TUTORIAL.HINTS
local Packets = Network.Packets
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
local fuelTargetKeys: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local nextFuelTargetKey = 0

type GuidanceTarget = {
	instance: Instance?,
	label: string,
	detail: string,
	focus: GuiObject?,
	iconIndex: number?,
}

type FuelGuidanceTarget = {
	distanceSquared: number,
	instance: Instance,
	key: string,
}

type InstanceRef = { current: Instance? }
type BooleanRef = { current: boolean }

local function noop() end

local function mapViewportPointToHost(point: Vector3, viewportSize: Vector2, hostSize: Vector2): Vector2
	if viewportSize.X <= 0 or viewportSize.Y <= 0 or hostSize.X <= 0 or hostSize.Y <= 0 then
		return Vector2.new(point.X, point.Y)
	end
	return Vector2.new(point.X * hostSize.X / viewportSize.X, point.Y * hostSize.Y / viewportSize.Y)
end

local function clampWaypointCenter(position: Vector2, margin: Vector2, viewportSize: Vector2): Vector2
	local function clampAxis(value: number, axisMargin: number, axisSize: number): number
		local minimum = axisMargin
		local maximum = axisSize - axisMargin
		return if minimum <= maximum then math.clamp(value, minimum, maximum) else axisSize * 0.5
	end
	return Vector2.new(clampAxis(position.X, margin.X, viewportSize.X), clampAxis(position.Y, margin.Y, viewportSize.Y))
end

local PROTECTED_GUI_NAMES = {
	"DayPanel",
	"GeneratorPanel",
	"Oxygen Dial / Ambient Shadow",
	"Health Dial / Ambient Shadow",
	"Food Dial / Ambient Shadow",
	"Hotbar",
	"DragControls",
	"SprintButton",
	"JumpButton",
	"CursorLockButton",
	"TutorialChecklist",
	"FieldManualButton",
	"FieldManualPanel",
	"DropActionHint",
	"Section / Right Link",
	TUTORIAL.TOUCH_CAMERA_LANE_GUARD_NAME,
}

local function isGuiObjectDisplayed(guiObject: GuiObject): boolean
	if guiObject.AbsoluteSize.X <= 0 or guiObject.AbsoluteSize.Y <= 0 then
		return false
	end
	local current: Instance? = guiObject
	while current ~= nil and current ~= playerGui do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current:IsA("LayerCollector") and not current.Enabled then
			return false
		end
		current = current.Parent
	end
	return current == playerGui
end

local function appendProtectedGuiObjects(root: Instance?, results: { GuiObject })
	if root == nil then
		return
	end
	for _, name in PROTECTED_GUI_NAMES do
		local candidate = root:FindFirstChild(name, true)
		if candidate ~= nil and candidate:IsA("GuiObject") and table.find(results, candidate) == nil then
			table.insert(results, candidate)
		end
	end
end

local function appendSiblingWaypoints(root: Instance?, currentWaypoint: GuiObject, results: { GuiObject })
	if root == nil then
		return
	end
	-- This refresh runs four times per second, not in the render callback's hot path.
	for _, candidate in root:GetDescendants() do
		if
			candidate ~= currentWaypoint
			and candidate:IsA("GuiObject")
			and candidate.Name == "TutorialWorldWaypoint"
			and table.find(results, candidate) == nil
		then
			table.insert(results, candidate)
		end
	end
end

local function countProtectedOverlaps(
	position: Vector2,
	halfSize: Vector2,
	protectedGuiObjects: { GuiObject },
	hostOrigin: Vector2,
	gutter: number
): number
	local overlaps = 0
	for _, guiObject in protectedGuiObjects do
		if not isGuiObjectDisplayed(guiObject) then
			continue
		end
		local topLeft = guiObject.AbsolutePosition - hostOrigin
		local bottomRight = topLeft + guiObject.AbsoluteSize
		local minimumX = topLeft.X - halfSize.X - gutter
		local maximumX = bottomRight.X + halfSize.X + gutter
		local minimumY = topLeft.Y - halfSize.Y - gutter
		local maximumY = bottomRight.Y + halfSize.Y + gutter
		if position.X > minimumX and position.X < maximumX and position.Y > minimumY and position.Y < maximumY then
			overlaps += 1
		end
	end
	return overlaps
end

local function avoidProtectedGui(
	position: Vector2,
	halfSize: Vector2,
	protectedGuiObjects: { GuiObject },
	hostOrigin: Vector2,
	availableViewport: Vector2
): Vector2
	local gutter = TUTORIAL.WAYPOINT_EDGE_GUTTER_PIXELS
	local minimumCenter = halfSize + Vector2.one * gutter
	local maximumCenter = availableViewport - minimumCenter
	local adjusted = position
	for _ = 1, 2 do
		for _, guiObject in protectedGuiObjects do
			if not isGuiObjectDisplayed(guiObject) then
				continue
			end
			local topLeft = guiObject.AbsolutePosition - hostOrigin
			local bottomRight = topLeft + guiObject.AbsoluteSize
			local minimumX = topLeft.X - halfSize.X - gutter
			local maximumX = bottomRight.X + halfSize.X + gutter
			local minimumY = topLeft.Y - halfSize.Y - gutter
			local maximumY = bottomRight.Y + halfSize.Y + gutter
			if adjusted.X <= minimumX or adjusted.X >= maximumX or adjusted.Y <= minimumY or adjusted.Y >= maximumY then
				continue
			end

			local bestPosition: Vector2? = nil
			local bestOverlapCount = math.huge
			local bestDistanceSquared = math.huge
			local function consider(candidate: Vector2)
				if
					candidate.X < minimumCenter.X
					or candidate.X > maximumCenter.X
					or candidate.Y < minimumCenter.Y
					or candidate.Y > maximumCenter.Y
				then
					return
				end
				local overlapCount =
					countProtectedOverlaps(candidate, halfSize, protectedGuiObjects, hostOrigin, gutter)
				local distanceSquared = (candidate - adjusted).Magnitude ^ 2
				-- When every one-step escape still overlaps, preserve the horizontal-first
				-- boundary order so a later protected object can finish the escape instead of cycling vertically.
				if
					overlapCount < bestOverlapCount
					or (overlapCount == 0 and bestOverlapCount == 0 and distanceSquared < bestDistanceSquared)
				then
					bestPosition = candidate
					bestOverlapCount = overlapCount
					bestDistanceSquared = distanceSquared
				end
			end

			-- Score all four boundaries without allocating a candidate table in this
			-- render-time path. This prevents an impossible edge push from being
			-- clamped straight back into another HUD surface.
			consider(Vector2.new(minimumX, adjusted.Y))
			consider(Vector2.new(maximumX, adjusted.Y))
			consider(Vector2.new(adjusted.X, minimumY))
			consider(Vector2.new(adjusted.X, maximumY))
			adjusted = bestPosition
				or Vector2.new(
					math.clamp(adjusted.X, minimumCenter.X, maximumCenter.X),
					math.clamp(adjusted.Y, minimumCenter.Y, maximumCenter.Y)
				)
		end
	end
	return Vector2.new(
		math.clamp(adjusted.X, minimumCenter.X, maximumCenter.X),
		math.clamp(adjusted.Y, minimumCenter.Y, maximumCenter.Y)
	)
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
	end
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	local part = instance:FindFirstChildWhichIsA("BasePart", true)
	return if part ~= nil then part.Position else nil
end

local function getRootPosition(): Vector3?
	local character = localPlayer.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	return if root ~= nil and root:IsA("BasePart") then root.Position else nil
end

local function findNearest(instances: { Instance }, filter: ((Instance) -> boolean)?): Instance?
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return nil
	end
	local selected: Instance? = nil
	local selectedDistance = math.huge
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
	return selected
end

local function getGeneratorMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local marker = if gameMap ~= nil then gameMap:FindFirstChild("GeneratorMarker") else nil
	return if marker ~= nil and marker:IsA("BasePart") then marker else nil
end

local function getFuelTargetKey(candidate: Instance): string
	local itemId = candidate:GetAttribute("ItemId")
	if type(itemId) == "string" and itemId ~= "" then
		return `Item_{itemId}`
	end
	local existing = fuelTargetKeys[candidate]
	if existing ~= nil then
		return existing
	end
	nextFuelTargetKey += 1
	local key = `ExternalFuel_{nextFuelTargetKey}`
	fuelTargetKeys[candidate] = key
	return key
end

local function isLooseWorldItem(candidate: Instance): boolean
	return candidate:IsDescendantOf(Workspace)
		and TutorialRules.IsLooseWorldItemState(
			candidate:GetAttribute("State"),
			candidate:GetAttribute("DragOwnerUserId")
		)
end

local function findNearbyFuelTargets(): { FuelGuidanceTarget }
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return {}
	end

	local radius = GameConfig.FOUNDATION.TUTORIAL.FUEL_GUIDANCE_RADIUS_STUDS
	local radiusSquared = radius * radius
	local targets: { FuelGuidanceTarget } = {}
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if not isLooseWorldItem(candidate) then
			continue
		end
		local fuelValue = candidate:GetAttribute("FuelValue")
		if type(fuelValue) ~= "number" or fuelValue ~= fuelValue or fuelValue <= 0 or fuelValue == math.huge then
			continue
		end
		local position = getWorldPosition(candidate)
		if position == nil then
			continue
		end
		local delta = position - rootPosition
		local distanceSquared = delta:Dot(delta)
		if distanceSquared <= radiusSquared then
			table.insert(targets, {
				distanceSquared = distanceSquared,
				instance = candidate,
				key = getFuelTargetKey(candidate),
			})
		end
	end

	table.sort(targets, function(left: FuelGuidanceTarget, right: FuelGuidanceTarget): boolean
		return left.distanceSquared < right.distanceSquared
	end)
	while #targets > GameConfig.FOUNDATION.TUTORIAL.FUEL_GUIDANCE_MAX_TARGETS do
		table.remove(targets)
	end
	return targets
end

local function findDraggedFuelTarget(): Instance?
	return findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		local fuelValue = candidate:GetAttribute("FuelValue")
		return candidate:IsDescendantOf(Workspace)
			and candidate:GetAttribute("State") == "Dragged"
			and candidate:GetAttribute("DragOwnerUserId") == localPlayer.UserId
			and type(fuelValue) == "number"
			and fuelValue == fuelValue
			and fuelValue > 0
			and fuelValue < math.huge
	end)
end

local function findTutorialOreTarget(): Instance?
	local trackedNodeId = localPlayer:GetAttribute(GameConfig.FOUNDATION.TUTORIAL.ORE_TRACKED_NODE_ID_ATTRIBUTE_NAME)
	local oreNodes = CollectionService:GetTagged("OreNode")
	if type(trackedNodeId) == "string" and trackedNodeId ~= "" then
		for _, candidate in oreNodes do
			if candidate:GetAttribute("NodeId") == trackedNodeId then
				return candidate
			end
		end
	end
	local nearestIron = findNearest(oreNodes, function(candidate: Instance): boolean
		return candidate:GetAttribute("OreType") == "Iron"
	end)
	return nearestIron
		or findNearest(oreNodes, function(candidate: Instance): boolean
			return candidate:GetAttribute("OreType") == "Coal"
		end)
end

local function getCraftStation(name: string): Instance?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local craftArea = if gameMap ~= nil then gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	return if craftArea ~= nil then craftArea:FindFirstChild(name) else nil
end

local function getTutorialWeaponRecipe(): (CraftingCatalog.RecipeDefinition?, number, string, { [string]: boolean })
	local generator = getGeneratorMarker()
	local levelValue = if generator ~= nil then generator:GetAttribute("Level") else nil
	local generatorLevel = if type(levelValue) == "number"
		then math.max(GameConfig.GENERATOR.STARTING_LEVEL, math.floor(levelValue))
		else GameConfig.GENERATOR.STARTING_LEVEL
	local recipeId = TutorialRules.GetRequiredRecipeId("CollectCraftedWeapon")
	local recipe = if recipeId ~= nil then CraftingCatalog.GetRecipe(recipeId) else nil
	if recipe == nil or recipe.requiredShieldLevel > generatorLevel then
		return nil, math.huge, "", {}
	end

	local missing = 0
	local missingParts: { string } = {}
	local missingIds: { [string]: boolean } = {}
	for _, material in CraftingCatalog.GetOrderedMaterials() do
		local requiredAmount = recipe.costs[material.id]
		if requiredAmount == nil then
			continue
		end
		local value = localPlayer:GetAttribute(`{GameConfig.CRAFTING.MATERIAL_ATTRIBUTE_PREFIX}{material.id}`)
		local available = if type(value) == "number" then math.max(0, math.floor(value)) else 0
		local missingAmount = math.max(0, requiredAmount - available)
		missing += missingAmount
		if missingAmount > 0 then
			missingIds[material.id] = true
			table.insert(missingParts, `{missingAmount} {string.upper(material.id)}`)
		end
	end
	return recipe, missing, table.concat(missingParts, " + "), missingIds
end

local function findNeededOre(missingMaterialIds: { [string]: boolean }): Instance?
	return findNearest(CollectionService:GetTagged("OreNode"), function(candidate: Instance): boolean
		local oreType = candidate:GetAttribute("OreType")
		return type(oreType) == "string" and missingMaterialIds[oreType] == true
	end)
end

local function getNeededRawMaterialId(
	candidate: Instance,
	missingMaterialIds: TutorialRules.MissingMaterialSet
): string?
	local itemType = candidate:GetAttribute("ItemType")
	return if type(itemType) == "string"
		then TutorialRules.GetNeededRawMaterialId(itemType, missingMaterialIds)
		else nil
end

local function getStoredRawIronUnits(): number
	local value = localPlayer:GetAttribute(GameConfig.SACK.RAW_IRON_UNITS_ATTRIBUTE_NAME)
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return 0
	end
	return math.max(0, math.floor(value))
end

local function getEligibleGroundRawIronUnits(): number
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return 0
	end
	local radius = GameConfig.FOUNDATION.TUTORIAL.RAW_IRON_GUIDANCE_RADIUS_STUDS
	local radiusSquared = radius * radius
	local total = 0
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if not candidate:IsDescendantOf(Workspace) then
			continue
		end
		local state = candidate:GetAttribute("State")
		local ownedInFlight = (state == "Dragged" and candidate:GetAttribute("DragOwnerUserId") == localPlayer.UserId)
			or (
				state == "Locked"
				and candidate:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME)
					== localPlayer.UserId
			)
		local position = getWorldPosition(candidate)
		local nearbyLoose = false
		if isLooseWorldItem(candidate) and position ~= nil then
			local delta = position - rootPosition
			nearbyLoose = delta:Dot(delta) <= radiusSquared
		end
		if not ownedInFlight and not nearbyLoose then
			continue
		end
		local itemType = candidate:GetAttribute("ItemType")
		if type(itemType) == "string" then
			total += TutorialRules.GetRawMaterialYield(itemType, "Iron")
		end
	end
	return total
end

local function findDraggedNeededRawInput(missingMaterialIds: TutorialRules.MissingMaterialSet): Instance?
	return findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return candidate:IsDescendantOf(Workspace)
			and candidate:GetAttribute("State") == "Dragged"
			and candidate:GetAttribute("DragOwnerUserId") == localPlayer.UserId
			and getNeededRawMaterialId(candidate, missingMaterialIds) ~= nil
	end)
end

local function findLooseNeededRawInput(missingMaterialIds: TutorialRules.MissingMaterialSet): Instance?
	return findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return isLooseWorldItem(candidate) and getNeededRawMaterialId(candidate, missingMaterialIds) ~= nil
	end)
end

local function findProcessingNeededRawInput(missingMaterialIds: TutorialRules.MissingMaterialSet): Instance?
	return findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return candidate:IsDescendantOf(Workspace)
			and candidate:GetAttribute("State") == "Locked"
			and candidate:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME) == localPlayer.UserId
			and getNeededRawMaterialId(candidate, missingMaterialIds) ~= nil
	end)
end

local function resolveRequiredRawInput(
	missingMaterialIds: TutorialRules.MissingMaterialSet,
	trackedInputRef: InstanceRef
): (Instance?, boolean)
	local draggedInput = findDraggedNeededRawInput(missingMaterialIds)
	if draggedInput ~= nil then
		trackedInputRef.current = draggedInput
		return draggedInput, true
	end

	local sackItemType = localPlayer:GetAttribute(GameConfig.SACK.TOP_ITEM_TYPE_ATTRIBUTE_NAME)
	if
		type(sackItemType) == "string"
		and TutorialRules.GetNeededRawMaterialId(sackItemType, missingMaterialIds) ~= nil
	then
		trackedInputRef.current = nil
		return nil, true
	end
	-- The sack is a LIFO container. Iron can be below its replicated top item, but
	-- it is still already acquired and belongs on the grinder route, not another ore route.
	if missingMaterialIds.Iron == true and getStoredRawIronUnits() > 0 then
		trackedInputRef.current = nil
		return nil, true
	end

	local trackedInput = trackedInputRef.current
	if trackedInput ~= nil then
		local state = trackedInput:GetAttribute("State")
		if
			trackedInput:IsDescendantOf(Workspace)
			and getNeededRawMaterialId(trackedInput, missingMaterialIds) ~= nil
		then
			if
				state == "Locked"
				and trackedInput:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME)
					== localPlayer.UserId
			then
				return trackedInput, true
			elseif state == "World" then
				return trackedInput, false
			end
		end
		trackedInputRef.current = nil
	end

	local processingInput = findProcessingNeededRawInput(missingMaterialIds)
	if processingInput ~= nil then
		trackedInputRef.current = processingInput
		return processingInput, true
	end

	local looseInput = findLooseNeededRawInput(missingMaterialIds)
	trackedInputRef.current = looseInput
	return looseInput, false
end

local function isGuiEffectivelyVisible(guiObject: GuiObject): boolean
	local current: Instance? = guiObject
	while current ~= nil and current ~= playerGui do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		if current:IsA("LayerCollector") and not current.Enabled then
			return false
		end
		current = current.Parent
	end
	return current == playerGui
end

local function isGuidanceControlAvailable(guiObject: GuiObject): boolean
	if not guiObject:IsA("GuiButton") then
		return false
	end
	local lastInput = UserInputService:GetLastInputType()
	local needsGamepadSelection = string.find(lastInput.Name, "Gamepad") ~= nil
	return guiObject.Active
		and guiObject.Interactable
		and (not needsGamepadSelection or guiObject.Selectable)
		and isGuiEffectivelyVisible(guiObject)
end

local function getCraftingControl(recipe: CraftingCatalog.RecipeDefinition): GuiObject?
	if localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) ~= true then
		return nil
	end
	-- Fabricator menu v3: the recipe's card in the open level's grid, Craft once it is
	-- selected, or its level tab while another level is open.
	local gui = playerGui:FindFirstChild(GameConfig.CRAFTING.MENU.SCREEN_GUI_NAME)
	local main = if gui then gui:FindFirstChild("Main") else nil
	local grid = if main then main:FindFirstChild("GridF") else nil
	local scroller = if grid then grid:FindFirstChild("ScrollingFrame") else nil
	local row = if scroller then scroller:FindFirstChild(recipe.id) else nil
	if row == nil or not row:IsA("GuiObject") or row:GetAttribute("RecipeId") ~= recipe.id or not row.Visible then
		local levels = if main then main:FindFirstChild("LevelsF") else nil
		local tabs = if levels then levels:FindFirstChild("ListH") else nil
		local tab = if tabs then tabs:FindFirstChild(`Level{recipe.requiredShieldLevel}`) else nil
		return if tab and tab:IsA("GuiObject") and isGuidanceControlAvailable(tab) then tab else nil
	end
	local selected = row:FindFirstChild("Selected")
	if selected and selected:IsA("GuiObject") and selected.Visible then
		local details = if main then main:FindFirstChild("DetailsF") else nil
		local craftButton = if details then details:FindFirstChild("CraftB") else nil
		if craftButton and craftButton:IsA("GuiObject") and isGuidanceControlAvailable(craftButton) then
			return craftButton
		end
	end
	return if isGuidanceControlAvailable(row) then row else nil
end

local function findCraftedOutput(recipeId: string): Instance?
	return findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return candidate:GetAttribute("CraftedOutput") == true
			and candidate:GetAttribute("CraftedRecipeId") == recipeId
			and candidate:GetAttribute("PickupOwnerUserId") == localPlayer.UserId
	end)
end

local function resolveTarget(
	activeStep: number,
	assistanceTier: number,
	miningStarted: boolean,
	fabricatorGuidanceReady: boolean,
	trackedInputRef: InstanceRef,
	outputPendingRef: BooleanRef
): GuidanceTarget
	if activeStep == 1 then
		local ore = findTutorialOreTarget()
		if ore ~= nil then
			local oreType = string.upper(tostring(ore:GetAttribute("OreType")))
			return {
				instance = ore,
				label = if miningStarted then `{oreType} // LAYERED DEPOSIT` else `{oreType} SIGNAL`,
				detail = if miningStarted and assistanceTier >= 2 then "BREAK EACH LAYER TO RELEASE FUEL" else "",
				focus = nil,
				iconIndex = 2,
			}
		end
		return {
			instance = nil,
			label = "",
			detail = "",
			focus = nil,
		}
	elseif activeStep == 2 then
		local requiredRecipeId = TutorialRules.GetCraftingRecipeLock(activeStep)
		local craftedOutput = if type(requiredRecipeId) == "string" then findCraftedOutput(requiredRecipeId) else nil
		if craftedOutput ~= nil then
			trackedInputRef.current = nil
			outputPendingRef.current = true
			return {
				instance = craftedOutput,
				label = "YOUR SPACE KNIFE",
				detail = "PICK UP YOUR WEAPON",
				focus = nil,
				iconIndex = 5,
			}
		end
		local recipe, missingCount, missingText, missingMaterialIds = getTutorialWeaponRecipe()
		local craftingOpen = localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
		if localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true then
			outputPendingRef.current = true
		end
		if outputPendingRef.current then
			trackedInputRef.current = nil
			return {
				instance = getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME),
				label = "YOUR SPACE KNIFE",
				detail = "COLLECT THE RESERVED OUTPUT",
				focus = nil,
				iconIndex = 5,
			}
		end
		if recipe ~= nil then
			local requiredIron = recipe.costs.Iron or 0
			local materialValue = localPlayer:GetAttribute(`{GameConfig.CRAFTING.MATERIAL_ATTRIBUTE_PREFIX}Iron`)
			local processedIron = if type(materialValue) == "number" and materialValue == materialValue
				then math.max(0, math.floor(materialValue))
				else 0
			local availableRawIron = getStoredRawIronUnits() + getEligibleGroundRawIronUnits()
			local projectedIron = processedIron + availableRawIron
			if projectedIron < requiredIron and not craftingOpen then
				trackedInputRef.current = nil
				return {
					instance = findNeededOre({ Iron = true }),
					label = "IRON ORE",
					detail = `IRON REQUIRED // {projectedIron}/{requiredIron}`,
					focus = nil,
					iconIndex = 2,
				}
			end
		end
		if craftingOpen and recipe ~= nil then
			local focus = getCraftingControl(recipe)
			return {
				instance = nil,
				label = recipe.displayName,
				detail = if assistanceTier >= 3 and focus ~= nil
					then if focus.Name == "CraftB"
						then "CRAFT SPACE KNIFE"
						elseif focus:GetAttribute("Level") ~= nil then `OPEN LEVEL {recipe.requiredShieldLevel}`
						else "SELECT SPACE KNIFE"
					else if missingCount > 0 then `NEED {missingText}` else "READY TO FABRICATE",
				focus = focus,
				iconIndex = 5,
			}
		end
		if recipe ~= nil and missingCount > 0 then
			local rawInput, hasRequiredRawInput = resolveRequiredRawInput(missingMaterialIds, trackedInputRef)
			local phase = TutorialRules.ResolveCraftingGuidancePhase(missingCount, hasRequiredRawInput)
			if phase == "Grinder" then
				return {
					instance = getCraftStation(GameConfig.CRAFTING.GRINDER.MODEL_NAME),
					label = "MATERIAL GRINDER",
					detail = if assistanceTier >= 2 then `REFINE IRON // NEED {missingText}` else "IRON DESTINATION",
					focus = nil,
					iconIndex = 4,
				}
			end
			if assistanceTier < 1 then
				return { instance = nil, label = "", detail = "", focus = nil }
			end

			local ore = if rawInput == nil then findNeededOre(missingMaterialIds) else nil
			local target = rawInput or ore
			local targetMaterialId = if rawInput ~= nil
				then getNeededRawMaterialId(rawInput, missingMaterialIds)
				else if ore ~= nil then ore:GetAttribute("OreType") else nil
			local targetMaterialName = if type(targetMaterialId) == "string"
				then string.upper(targetMaterialId)
				else "REQUIRED"
			return {
				instance = target,
				label = if rawInput ~= nil then `{targetMaterialName} PICKUP` else `{targetMaterialName} ORE`,
				detail = if assistanceTier < 2
					then "IRON REQUIRED"
					else if rawInput ~= nil
						then `PICK UP // NEED {missingText}`
						else `MINE IRON // NEED {missingText}`,
				focus = nil,
			}
		end
		trackedInputRef.current = nil
		return {
			instance = if fabricatorGuidanceReady then getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME) else nil,
			label = "FABRICATOR",
			detail = if assistanceTier >= 2 then "OPEN FABRICATOR // PREPARE WEAPON" else "",
			focus = nil,
			iconIndex = 5,
		}
	end
	return { instance = nil, label = "", detail = "", focus = nil }
end

local function inputGlyphText(focus: GuiObject?): string
	local lastInput = UserInputService:GetLastInputType()
	if UserInputService.TouchEnabled and lastInput == Enum.UserInputType.Touch then
		return "TAP"
	elseif string.find(lastInput.Name, "Gamepad") ~= nil then
		return "A"
	end
	if focus ~= nil then
		local slot = focus:GetAttribute("HotbarSlot")
		if type(slot) == "number" then
			return tostring(slot)
		end
	end
	return "CLICK"
end

local function FocusRingVisual(props: any)
	local ringRef = React.useRef(nil)
	local glyphRef = React.useRef(nil)
	React.useEffect(function()
		local ring = ringRef.current :: Frame?
		local glyph = glyphRef.current :: TextLabel?
		if ring == nil or glyph == nil or props.target == nil then
			if ring ~= nil then
				ring.Visible = false
			end
			return noop
		end
		local target = props.target :: GuiObject
		local function update()
			if not target:IsDescendantOf(playerGui) or not isGuiEffectivelyVisible(target) then
				ring.Visible = false
				return
			end
			local inset = 5
			local hostOrigin = Vector2.zero
			if not props.surfaceSpace then
				local foundationHud = playerGui:FindFirstChild(GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME)
				local host = if foundationHud ~= nil then foundationHud:FindFirstChild("ReactHost") else nil
				hostOrigin = if host ~= nil and host:IsA("GuiObject") then host.AbsolutePosition else Vector2.zero
			end
			ring.Visible = true
			ring.Position = UDim2.fromOffset(
				target.AbsolutePosition.X - hostOrigin.X - inset,
				target.AbsolutePosition.Y - hostOrigin.Y - inset
			)
			ring.Size = UDim2.fromOffset(target.AbsoluteSize.X + inset * 2, target.AbsoluteSize.Y + inset * 2)
			local glyphBelow = target.AbsolutePosition.Y - hostOrigin.Y < TUTORIAL.FOCUS_GLYPH_FLIP_Y_PIXELS
			glyph.AnchorPoint = if glyphBelow then Vector2.new(0.5, 0) else Vector2.new(0.5, 1)
			glyph.Position = if glyphBelow then UDim2.new(0.5, 0, 1, 5) else UDim2.new(0.5, 0, 0, -5)
			glyph.Text = if props.showGlyph == true
				then `{inputGlyphText(target)} // {props.instruction}`
				else props.instruction
			glyph.Visible = props.showCaption ~= false
		end
		update()
		local elapsed = 0
		local updateSeconds = GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_UPDATE_SECONDS
		local connection = RunService.RenderStepped:Connect(function(deltaTime: number)
			elapsed += deltaTime
			if elapsed < updateSeconds then
				return
			end
			elapsed %= updateSeconds
			-- One render-rate UDim2 update keeps the ring aligned with moving authored controls.
			update()
		end)
		return function()
			connection:Disconnect()
		end
	end, { props.target, props.instruction, props.showCaption, props.showGlyph, props.surfaceSpace })

	return e("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = props.zIndex or 84,
		ref = ringRef,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 7) }),
		Stroke = e("UIStroke", { Color = GameConfig.INTERACTION_HIGHLIGHT.COLOR, Thickness = 2, Transparency = 0.05 }),
		Glyph = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundColor3 = Colors.Accent,
			BackgroundTransparency = 0.04,
			BorderSizePixel = 0,
			FontFace = Moon.TITLE_FONT,
			Position = UDim2.new(0.5, 0, 0, -5),
			Size = UDim2.fromOffset(170, 28),
			Text = "",
			TextColor3 = Colors.Background,
			TextSize = 11,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Visible = props.showCaption ~= false,
			ZIndex = (props.zIndex or 84) + 1,
			ref = glyphRef,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
		}),
	})
end

local function FocusRing(props: any)
	local target = props.target :: GuiObject?
	local surfaceGui = if target ~= nil then target:FindFirstAncestorWhichIsA("SurfaceGui") else nil
	if surfaceGui ~= nil then
		-- Crafting controls use SurfaceGui canvas pixels, so keep the React-owned overlay in that same 3D canvas.
		return ReactRoblox.createPortal(
			e(FocusRingVisual, {
				instruction = props.instruction,
				showCaption = props.showCaption,
				surfaceSpace = true,
				target = target,
				showGlyph = props.showGlyph,
				zIndex = props.zIndex,
			}),
			surfaceGui,
			"TutorialFocusRing"
		)
	end
	return e(FocusRingVisual, props)
end

local function FuelTargetLayer(props: any)
	if not props.visible then
		return nil
	end
	local portals: { [string]: any } = {}
	for _, target: FuelGuidanceTarget in props.targets do
		portals[`Highlight_{target.key}`] = ReactRoblox.createPortal(
			e("Highlight", {
				Adornee = target.instance,
				DepthMode = Enum.HighlightDepthMode.Occluded,
				FillColor = GameConfig.FOUNDATION.TUTORIAL.FUEL_HIGHLIGHT_COLOR,
				FillTransparency = GameConfig.FOUNDATION.TUTORIAL.FUEL_HIGHLIGHT_FILL_TRANSPARENCY,
				Name = "TutorialFuelHighlight",
				OutlineColor = GameConfig.FOUNDATION.TUTORIAL.FUEL_HIGHLIGHT_COLOR,
				OutlineTransparency = GameConfig.FOUNDATION.TUTORIAL.FUEL_HIGHLIGHT_OUTLINE_TRANSPARENCY,
			}),
			Workspace,
			`TutorialFuelHighlight_{target.key}`
		)
	end
	return e(React.Fragment, nil, portals)
end

local function WorldWaypoint(props: any)
	local rootRef = React.useRef(nil)
	local arrowRef = React.useRef(nil)
	local distanceRef = React.useRef(nil)
	local scaleRef = React.useRef(nil)
	local edgeOnly = props.edgeOnly == true
	React.useEffect(function()
		local root = rootRef.current :: CanvasGroup?
		local arrow = arrowRef.current :: TextLabel?
		local distanceLabel = distanceRef.current :: TextLabel?
		if root == nil or arrow == nil or (not edgeOnly and distanceLabel == nil) or props.target == nil then
			if root ~= nil then
				root.Visible = false
			end
			return noop
		end
		if not props.visible then
			return noop
		end
		local target = props.target :: Instance
		local protectedGuiObjects: { GuiObject } = {}
		local nextProtectedRefreshAt = 0
		local function refreshProtectedGuiObjects(foundationHud: Instance?)
			local now = os.clock()
			if now < nextProtectedRefreshAt then
				return
			end
			nextProtectedRefreshAt = now + TUTORIAL.WORLD_TARGET_REFRESH_SECONDS
			table.clear(protectedGuiObjects)
			appendProtectedGuiObjects(playerGui:FindFirstChild(GameConfig.CRAFTING.GAME_HUD_NAME), protectedGuiObjects)
			appendProtectedGuiObjects(playerGui:FindFirstChild("TouchGui"), protectedGuiObjects)
			appendProtectedGuiObjects(playerGui:FindFirstChild("CursorLockGui"), protectedGuiObjects)
			appendProtectedGuiObjects(playerGui:FindFirstChild("HelmetVisorHUD"), protectedGuiObjects)
			appendProtectedGuiObjects(foundationHud, protectedGuiObjects)
			appendSiblingWaypoints(foundationHud, root, protectedGuiObjects)
		end
		local function update()
			local camera = Workspace.CurrentCamera
			local targetPosition = getWorldPosition(target)
			local playerPosition = getRootPosition()
			if camera == nil or targetPosition == nil or playerPosition == nil then
				root.Visible = false
				return
			end
			local viewport = camera.ViewportSize
			if viewport.X <= 0 or viewport.Y <= 0 then
				root.Visible = false
				return
			end
			local screenPoint, onScreen = camera:WorldToViewportPoint(targetPosition)
			local foundationHud = playerGui:FindFirstChild(GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME)
			local host = if foundationHud ~= nil then foundationHud:FindFirstChild("ReactHost") else nil
			local hostOrigin = if host ~= nil and host:IsA("GuiObject") then host.AbsolutePosition else Vector2.zero
			local availableViewport = if host ~= nil and host:IsA("GuiObject") then host.AbsoluteSize else viewport
			if availableViewport.X <= 0 or availableViewport.Y <= 0 then
				root.Visible = false
				return
			end
			local center = availableViewport * 0.5
			-- WorldToViewportPoint is expressed in full camera-viewport pixels because
			-- FoundationHUD ignores GUI insets. Scale it into the actual React host;
			-- subtracting the host's absolute origin mixes two coordinate spaces and
			-- drifts whenever the host canvas differs from the camera viewport.
			local raw = mapViewportPointToHost(screenPoint, viewport, availableViewport)
			local delta = raw - center
			local rootSize = root.AbsoluteSize
			local halfSize = Vector2.new(math.max(1, rootSize.X * 0.5), math.max(1, rootSize.Y * 0.5))
			local margin = halfSize + Vector2.one * TUTORIAL.WAYPOINT_EDGE_GUTTER_PIXELS
			if screenPoint.Z <= 0 then
				-- Behind-camera projection is mirrored through the viewport center.
				-- Invert that direction and force the chevron to the nearest safe edge.
				delta = -delta
				if delta.Magnitude < 0.001 then
					local cameraSpace = camera.CFrame:PointToObjectSpace(targetPosition)
					delta = Vector2.new(cameraSpace.X, -cameraSpace.Y)
					if delta.Magnitude < 0.001 then
						delta = Vector2.new(0, 1)
					end
				end
				local safeHalfSize = Vector2.new(math.max(1, center.X - margin.X), math.max(1, center.Y - margin.Y))
				local xScale = if math.abs(delta.X) > 0.001 then safeHalfSize.X / math.abs(delta.X) else math.huge
				local yScale = if math.abs(delta.Y) > 0.001 then safeHalfSize.Y / math.abs(delta.Y) else math.huge
				raw = center + delta * math.min(xScale, yScale)
			end
			local edgeClamped = clampWaypointCenter(raw, margin, availableViewport)
			refreshProtectedGuiObjects(foundationHud)
			local safePosition =
				avoidProtectedGui(edgeClamped, halfSize, protectedGuiObjects, hostOrigin, availableViewport)
			local displaced = (safePosition - raw).Magnitude > 2
			-- This UI tracks a world target, so the UDim2 update is the intentional render-frame allocation.
			root.Position = UDim2.fromOffset(math.floor(safePosition.X + 0.5), math.floor(safePosition.Y + 0.5))
			local projectedInsideHost = raw.X >= 0
				and raw.X <= availableViewport.X
				and raw.Y >= 0
				and raw.Y <= availableViewport.Y
			arrow.Visible = not onScreen
				or not projectedInsideHost
				or screenPoint.Z <= 0
				or (not edgeOnly and displaced)
			root.Visible = not edgeOnly or arrow.Visible
			if arrow.Visible then
				local arrowDelta = if displaced and screenPoint.Z > 0 then raw - safePosition else delta
				if arrowDelta.Magnitude < 0.001 then
					arrowDelta = Vector2.new(0, -1)
				end
				arrow.Rotation = math.deg(math.atan2(arrowDelta.Y, arrowDelta.X)) + 90
			end
			if distanceLabel ~= nil then
				distanceLabel.Text = `{math.floor((targetPosition - playerPosition).Magnitude + 0.5)}m`
			end
		end
		update()
		local elapsed = 0
		local updateSeconds = GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_UPDATE_SECONDS
		local connection = RunService.RenderStepped:Connect(function(deltaTime: number)
			elapsed += deltaTime
			if elapsed < updateSeconds then
				return
			end
			elapsed %= updateSeconds
			update()
		end)
		return function()
			connection:Disconnect()
		end
	end, { props.target, props.visible, edgeOnly })

	React.useEffect(function()
		local root = rootRef.current :: CanvasGroup?
		local scale = scaleRef.current :: UIScale?
		local visible = props.visible == true and props.target ~= nil
		if root == nil or scale == nil then
			return noop
		end
		if props.reducedMotion then
			root.GroupTransparency = if visible then 0 else 1
			root.Visible = visible
			scale.Scale = 1
			return noop
		end

		root.Visible = true
		if visible then
			root.GroupTransparency = 1
			scale.Scale = GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_ENTRY_SCALE
		end
		local fadeTween = TweenService:Create(
			root,
			TweenInfo.new(
				if visible
					then GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_ENTRY_SECONDS
					else GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_EXIT_SECONDS,
				if visible then Enum.EasingStyle.Quint else Enum.EasingStyle.Quad,
				if visible then Enum.EasingDirection.Out else Enum.EasingDirection.In
			),
			{ GroupTransparency = if visible then 0 else 1 }
		)
		local scaleTween = TweenService:Create(
			scale,
			TweenInfo.new(
				if visible
					then GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_ENTRY_SECONDS
					else GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_EXIT_SECONDS,
				if visible then Enum.EasingStyle.Quint else Enum.EasingStyle.Quad,
				if visible then Enum.EasingDirection.Out else Enum.EasingDirection.In
			),
			{
				Scale = if visible then 1 else GameConfig.FOUNDATION.TUTORIAL.WAYPOINT_ENTRY_SCALE,
			}
		)
		local completedConnection: RBXScriptConnection? = nil
		if not visible then
			completedConnection = fadeTween.Completed:Connect(function(playbackState: Enum.PlaybackState)
				if playbackState == Enum.PlaybackState.Completed then
					root.Visible = false
				end
			end)
		end
		fadeTween:Play()
		scaleTween:Play()
		return function()
			if completedConnection ~= nil then
				completedConnection:Disconnect()
			end
			fadeTween:Cancel()
			scaleTween:Cancel()
		end
	end, { props.target, props.visible, props.reducedMotion })

	local hasDetail = props.progress ~= nil or (type(props.detail) == "string" and props.detail ~= "")
	local cardWidth = if hasDetail
		then TUTORIAL.WAYPOINT_DETAIL_CARD_WIDTH_PIXELS
		else TUTORIAL.WAYPOINT_CARD_WIDTH_PIXELS
	local cardHeight = if hasDetail
		then TUTORIAL.WAYPOINT_DETAIL_CARD_HEIGHT_PIXELS
		else TUTORIAL.WAYPOINT_CARD_HEIGHT_PIXELS
	local rootWidth = if edgeOnly then TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS else cardWidth
	local rootHeight = if edgeOnly
		then TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS
		else cardHeight + TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS
	local headerY = if hasDetail then 5 else 10
	local textLimits = GameConfig.FOUNDATION.HUD.TEXT_LIMITS

	return e("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		GroupTransparency = if props.visible and props.reducedMotion then 0 else 1,
		Name = "TutorialWorldWaypoint",
		Size = UDim2.fromOffset(rootWidth, rootHeight),
		Visible = false,
		ZIndex = 82,
		ref = rootRef,
	}, {
		Scale = e("UIScale", { Scale = 1, ref = scaleRef }),
		Arrow = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			FontFace = Moon.TITLE_FONT,
			Position = if edgeOnly
				then UDim2.fromScale(0.5, 0.5)
				else UDim2.new(0.5, 0, 0, TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS * 0.5),
			Size = UDim2.fromOffset(
				TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS,
				TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS
			),
			Text = "",
			TextColor3 = Colors.Accent,
			TextScaled = true,
			TextSize = 15,
			Visible = false,
			ZIndex = 85,
			ref = arrowRef,
		}, {
			Glyph = e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = Moon.ASSETS.Right,
				Rotation = -90,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 86,
			}),
			TextConstraint = e("UITextSizeConstraint", {
				MaxTextSize = 15,
				MinTextSize = textLimits.ACTION_MIN_SIZE,
			}),
		}),
		Card = if edgeOnly
			then nil
			else e(Components.Panel, {
				lunar = true,
				anchorPoint = Vector2.new(0.5, 0),
				position = UDim2.new(0.5, 0, 0, TUTORIAL.WAYPOINT_ROOT_ARROW_HEIGHT_PIXELS),
				size = UDim2.fromOffset(cardWidth, cardHeight),
				zIndex = 82,
				children = {
					Icon = e(Components.TelemetryIcon, {
						atlasIndex = props.iconIndex,
						position = UDim2.fromOffset(6, headerY),
						size = UDim2.fromOffset(18, 18),
						text = "//",
						textSize = 6,
						zIndex = 84,
					}),
					Label = e("TextLabel", {
						BackgroundTransparency = 1,
						FontFace = Moon.TITLE_FONT,
						Position = UDim2.fromOffset(29, headerY),
						Size = UDim2.new(1, -78, 0, 19),
						Text = props.label,
						TextColor3 = Colors.PrimaryText,
						TextScaled = true,
						TextSize = 10,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = Enum.TextXAlignment.Left,
						ZIndex = 84,
					}, {
						TextConstraint = e("UITextSizeConstraint", {
							MaxTextSize = 10,
							MinTextSize = textLimits.METADATA_MIN_SIZE,
						}),
					}),
					Detail = if hasDetail and props.detail ~= ""
						then e("TextLabel", {
							BackgroundTransparency = 1,
							FontFace = Moon.BODY_FONT,
							Position = UDim2.fromOffset(9, 24),
							Size = UDim2.new(1, -18, 0, 20),
							Text = props.detail,
							TextColor3 = Colors.Accent,
							TextScaled = true,
							TextSize = 9,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextXAlignment = Enum.TextXAlignment.Left,
							ZIndex = 84,
						}, {
							TextConstraint = e("UITextSizeConstraint", {
								MaxTextSize = 9,
								MinTextSize = textLimits.METADATA_MIN_SIZE,
							}),
						})
						else nil,
					Distance = e("TextLabel", {
						AnchorPoint = Vector2.new(1, 0),
						BackgroundTransparency = 1,
						FontFace = Moon.TITLE_FONT,
						Position = UDim2.new(1, -8, 0, headerY),
						Size = UDim2.fromOffset(42, 19),
						Text = "",
						TextColor3 = Colors.Accent,
						TextScaled = true,
						TextSize = 10,
						TextXAlignment = Enum.TextXAlignment.Right,
						ZIndex = 84,
						ref = distanceRef,
					}, {
						TextConstraint = e("UITextSizeConstraint", {
							MaxTextSize = 10,
							MinTextSize = textLimits.METADATA_MIN_SIZE,
						}),
					}),
					Progress = if props.progress ~= nil
						then e(Components.ProgressRail, {
							position = UDim2.new(0, 9, 1, -7),
							progress = props.progress,
							size = UDim2.new(1, -18, 0, 2),
							zIndex = 84,
						})
						else nil,
				},
			}),
	})
end

local function findOwnedDraggedItem(): Instance?
	return findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return candidate:IsDescendantOf(Workspace)
			and candidate:GetAttribute("State") == "Dragged"
			and candidate:GetAttribute("DragOwnerUserId") == localPlayer.UserId
	end)
end

local function getProgressSignature(activeStep: number): string
	local signature = {
		tostring(activeStep),
		tostring(localPlayer:GetAttribute("EquippedItemType")),
		tostring(localPlayer:GetAttribute(GameConfig.SACK.TOP_ITEM_TYPE_ATTRIBUTE_NAME)),
		tostring(getStoredRawIronUnits()),
		tostring(getEligibleGroundRawIronUnits()),
		tostring(localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME)),
		tostring(localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME)),
	}
	local generator = getGeneratorMarker()
	if generator ~= nil then
		table.insert(signature, tostring(generator:GetAttribute("Level")))
	end
	for _, material in CraftingCatalog.GetOrderedMaterials() do
		table.insert(
			signature,
			tostring(localPlayer:GetAttribute(`{GameConfig.CRAFTING.MATERIAL_ATTRIBUTE_PREFIX}{material.id}`))
		)
	end
	local draggedItem = findOwnedDraggedItem()
	if draggedItem ~= nil then
		table.insert(signature, tostring(draggedItem:GetAttribute("ItemId")))
		table.insert(signature, tostring(draggedItem:GetAttribute("State")))
	end
	local recipeId = TutorialRules.GetRequiredRecipeId("CollectCraftedWeapon")
	local output = if recipeId ~= nil then findCraftedOutput(recipeId) else nil
	if output ~= nil then
		table.insert(signature, tostring(output:GetAttribute("ItemId")))
		table.insert(signature, tostring(output:GetAttribute("State")))
	end
	return table.concat(signature, "|")
end

local function hintsArePaused(): boolean
	return localPlayer:GetAttribute("RunParticipant") ~= true or localPlayer:GetAttribute("IsAlive") ~= true
end

local function TutorialGuidance(props: any)
	local trackedCraftingInputRef = React.useRef(nil)
	local outputPendingRef = React.useRef(false)
	local lastProgressAtRef = React.useRef(os.clock())
	local stationarySinceRef = React.useRef(os.clock())
	local lastPositionRef = React.useRef(nil)
	local lastSignatureRef = React.useRef("")
	local target, setTarget = React.useState({
		instance = nil,
		label = "",
		detail = "",
		focus = nil,
	} :: GuidanceTarget)
	local fuelTargets, setFuelTargets = React.useState({} :: { FuelGuidanceTarget })
	local assistanceTier, setAssistanceTier = React.useState(0)
	local miningStarted, setMiningStarted = React.useState(false)
	local fabricatorGuidanceReady, setFabricatorGuidanceReady = React.useState(false)
	local fabricatorReadyAtRef = React.useRef(nil)
	local meaningfulRevision, setMeaningfulRevision = React.useState(0)

	React.useEffect(function()
		trackedCraftingInputRef.current = nil
		outputPendingRef.current = false
		lastProgressAtRef.current = os.clock()
		stationarySinceRef.current = os.clock()
		lastPositionRef.current = getRootPosition()
		lastSignatureRef.current = getProgressSignature(props.activeStep)
		setAssistanceTier(0)
		setMiningStarted(false)
		fabricatorReadyAtRef.current = nil
		setFabricatorGuidanceReady(false)
		if props.activeStep <= 0 then
			setFuelTargets({})
		end
		return noop
	end, { props.activeStep })

	React.useEffect(function()
		if props.activeStep ~= 1 then
			return noop
		end
		local callback = function(data: any)
			if data.accepted ~= true then
				return
			end
			setMiningStarted(true)
			setMeaningfulRevision(function(revision: number): number
				return revision + 1
			end)
		end
		Packets.MiningFeedback.listen(callback)
		return function()
			removePacketListener(Packets.MiningFeedback, callback)
		end
	end, { props.activeStep })

	React.useEffect(function()
		lastProgressAtRef.current = os.clock()
		stationarySinceRef.current = os.clock()
		setAssistanceTier(0)
		return noop
	end, { meaningfulRevision })

	React.useEffect(function()
		if props.activeStep <= 0 then
			return noop
		end
		local cancelled = false
		local hintThread = task.spawn(function()
			while not cancelled do
				local now = os.clock()
				if not props.visible or hintsArePaused() then
					fabricatorReadyAtRef.current = nil
					setFabricatorGuidanceReady(false)
					lastProgressAtRef.current = now
					stationarySinceRef.current = now
					lastPositionRef.current = getRootPosition()
					lastSignatureRef.current = getProgressSignature(props.activeStep)
					setAssistanceTier(0)
					task.wait(HINTS.SIGNATURE_REFRESH_SECONDS)
					continue
				end

				local position = getRootPosition()
				local previousPosition = lastPositionRef.current
				if position ~= nil then
					if
						previousPosition == nil
						or (position - (previousPosition :: Vector3)).Magnitude >= HINTS.POSITION_RESET_STUDS
					then
						stationarySinceRef.current = now
						lastPositionRef.current = position
					end
				end

				local signature = getProgressSignature(props.activeStep)
				if signature ~= lastSignatureRef.current then
					lastSignatureRef.current = signature
					lastProgressAtRef.current = now
					stationarySinceRef.current = now
					setAssistanceTier(0)
				end

				if props.activeStep == 2 then
					local recipe, missingCount = getTutorialWeaponRecipe()
					if recipe ~= nil and missingCount == 0 then
						local readyAt = fabricatorReadyAtRef.current
						if readyAt == nil then
							readyAt = now
							fabricatorReadyAtRef.current = readyAt
						end
						setFabricatorGuidanceReady(
							TutorialRules.IsFabricatorGuidanceReady(
								now - (readyAt :: number),
								HINTS.FABRICATOR_GUIDANCE_DELAY_SECONDS
							)
						)
					else
						fabricatorReadyAtRef.current = nil
						setFabricatorGuidanceReady(false)
					end
				end

				local noProgressSeconds = now - lastProgressAtRef.current
				local stationarySeconds = now - stationarySinceRef.current
				local nextTier = if noProgressSeconds >= HINTS.EXACT_INPUT_SECONDS
					then 3
					else if noProgressSeconds >= HINTS.CALLOUT_SECONDS
						then 2
						else if stationarySeconds >= HINTS.STATIONARY_SECONDS
								or noProgressSeconds >= HINTS.NO_PROGRESS_SECONDS
							then 1
							else 0
				setAssistanceTier(nextTier)
				task.wait(HINTS.SIGNATURE_REFRESH_SECONDS)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(hintThread) ~= "dead" and coroutine.running() ~= hintThread then
				task.cancel(hintThread)
			end
		end
	end, { props.activeStep, props.visible })

	React.useEffect(function()
		if props.activeStep <= 0 then
			setTarget({ instance = nil, label = "", detail = "", focus = nil })
			setFuelTargets({})
			return noop
		end
		local function refreshTargets()
			setTarget(
				resolveTarget(
					props.activeStep,
					assistanceTier,
					miningStarted,
					fabricatorGuidanceReady,
					trackedCraftingInputRef,
					outputPendingRef
				)
			)
			setFuelTargets(if props.activeStep == 1 then findNearbyFuelTargets() else {})
		end
		refreshTargets()
		local cancelled = false
		local refreshThread = task.spawn(function()
			while not cancelled do
				task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
				if not cancelled then
					refreshTargets()
				end
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(refreshThread) ~= "dead" and coroutine.running() ~= refreshThread then
				task.cancel(refreshThread)
			end
		end
	end, { props.activeStep, assistanceTier, miningStarted, fabricatorGuidanceReady })

	React.useEffect(function()
		local adornee = target.instance
		if not props.visible or adornee == nil or props.activeStep == 3 then
			return noop
		end
		local highlight = Instance.new("Highlight")
		highlight.Name = "TutorialTargetHighlight"
		highlight.Adornee = adornee
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = GameConfig.INTERACTION_HIGHLIGHT.COLOR
		highlight.FillTransparency = GameConfig.FOUNDATION.TUTORIAL.HIGHLIGHT_FILL_TRANSPARENCY
		highlight.OutlineColor = GameConfig.INTERACTION_HIGHLIGHT.COLOR
		highlight.OutlineTransparency = GameConfig.FOUNDATION.TUTORIAL.HIGHLIGHT_OUTLINE_TRANSPARENCY
		highlight.Parent = Workspace
		return function()
			highlight:Destroy()
		end
	end, { target.instance, props.activeStep, props.visible })

	local generator = getGeneratorMarker()
	local draggedFuel = if props.activeStep == 1 then findDraggedFuelTarget() else nil
	local showFuelAssistance = assistanceTier >= 1 or draggedFuel ~= nil
	local targetIsGenerator = target.instance ~= nil and target.instance == generator

	return e(React.Fragment, nil, {
		CameraSwipeGuard = if UserInputService.TouchEnabled
			then e("Frame", {
				Active = false,
				BackgroundTransparency = 1,
				Name = TUTORIAL.TOUCH_CAMERA_LANE_GUARD_NAME,
				Position = UDim2.fromScale(
					TUTORIAL.TOUCH_CAMERA_LANE_POSITION_SCALE.X,
					TUTORIAL.TOUCH_CAMERA_LANE_POSITION_SCALE.Y
				),
				Selectable = false,
				Size = UDim2.fromScale(
					TUTORIAL.TOUCH_CAMERA_LANE_SIZE_SCALE.X,
					TUTORIAL.TOUCH_CAMERA_LANE_SIZE_SCALE.Y
				),
				Visible = props.visible,
				ZIndex = 0,
			})
			else nil,
		Focus = if props.visible and target.focus ~= nil
			then e(FocusRing, {
				instruction = target.detail,
				showCaption = props.activeStep == 2 or assistanceTier >= 2,
				showGlyph = assistanceTier >= 3,
				target = target.focus,
			})
			else nil,
		FuelTargets = e(FuelTargetLayer, {
			targets = fuelTargets,
			visible = props.visible and props.activeStep == 1 and showFuelAssistance,
		}),
		GeneratorEdgeArrow = e(WorldWaypoint, {
			edgeOnly = true,
			reducedMotion = props.reducedMotion,
			target = generator,
			visible = props.visible and props.activeStep == 1 and generator ~= nil,
		}),
		Waypoint = e(WorldWaypoint, {
			detail = target.detail,
			iconIndex = target.iconIndex or props.activeStep,
			label = target.label,
			reducedMotion = props.reducedMotion,
			target = target.instance,
			visible = props.visible and props.activeStep <= 2 and target.instance ~= nil and not targetIsGenerator,
		}),
	})
end

return TutorialGuidance
