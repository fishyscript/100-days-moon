--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local CraftingOutputRules = require(ReplicatedStorage.Shared.Modules.CraftingOutputRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local ItemModelFactory = require(script.Parent.Parent.Modules.ItemModelFactory)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type RecipeDefinition = CraftingCatalog.RecipeDefinition
type SharedMaterials = { [string]: number }
type OutputFeedbackCallback = (Player, string, boolean, number) -> ()
export type RejoinSnapshot = {
	materials: SharedMaterials,
	pendingRecipeId: string?,
}

type PendingOutput = {
	owner: Player,
	recipe: RecipeDefinition,
	item: BasePart,
	highlight: Highlight,
	ready: boolean,
	destroyingConnection: RBXScriptConnection?,
	stateConnection: RBXScriptConnection?,
}

local CONFIG = GameConfig.CRAFTING
local OUTPUT_CONFIG = CONFIG.OUTPUT
local CraftingResultReason = Network.CraftingResultReason
local sharedMaterials: SharedMaterials = {}
local outputFeedbackCallbacks: { OutputFeedbackCallback } = {}
local pendingOutput: PendingOutput? = nil
local deferredRejoinOutputByPlayer: { [Player]: string } = {}
local hoverPart: BasePart? = nil
local initialized = false
local cleanupPendingForPlayer: (Player) -> ()

local CraftingSystem = {
	Priority = 46,
}

local function isPositiveInteger(value: number): boolean
	return value == value and value < math.huge and value > 0 and value % 1 == 0
end

local function syncMaterialAttribute(player: Player, materialId: string, count: number)
	local attributeName = CraftingCatalog.GetMaterialAttributeName(materialId)
	assert(attributeName ~= nil, `[CraftingSystem] Unknown material {materialId}`)
	player:SetAttribute(attributeName, count)
end

local function syncAllMaterialAttributes(player: Player)
	for materialId, count in sharedMaterials do
		syncMaterialAttribute(player, materialId, count)
	end
end

local function publishMaterialCount(materialId: string, count: number)
	for _, player in Players:GetPlayers() do
		syncMaterialAttribute(player, materialId, count)
	end
end

local function setupPlayer(player: Player)
	syncAllMaterialAttributes(player)
	player:GetAttributeChangedSignal("IsAlive"):Connect(function()
		if player:GetAttribute("IsAlive") ~= true then
			cleanupPendingForPlayer(player)
			deferredRejoinOutputByPlayer[player] = nil
		end
	end)
end

local function cleanupPlayer(player: Player)
	cleanupPendingForPlayer(player)
	deferredRejoinOutputByPlayer[player] = nil
end

local function fireOutputFeedback(player: Player, recipeId: string, accepted: boolean, reason: number)
	for _, callback in outputFeedbackCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, recipeId, accepted, reason)
		end, debug.traceback)
		if not succeeded then
			warn(`[CraftingSystem] Output feedback callback failed:\n{message}`)
		end
	end
end

local function clearPendingOutput(output: PendingOutput)
	if pendingOutput ~= output then
		return
	end
	pendingOutput = nil
	local connection = output.destroyingConnection
	output.destroyingConnection = nil
	if connection then
		connection:Disconnect()
	end
	local stateConnection = output.stateConnection
	output.stateConnection = nil
	if stateConnection then
		stateConnection:Disconnect()
	end
end

local function destroyPendingOutput(output: PendingOutput)
	clearPendingOutput(output)
	if output.item.Parent then
		WorldItemSystem.DestroyItem(output.item)
	end
end

local function releaseOutputSlot(output: PendingOutput, grabbed: boolean)
	clearPendingOutput(output)
	if output.item.Parent then
		output.item:SetAttribute(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, false)
		if grabbed then
			WorldItemSystem.SetPickupOwner(output.item, nil)
		end
	end
	fireOutputFeedback(output.owner, output.recipe.id, true, CraftingResultReason.OutputCollected)
end

local function recordCollectedOutput(player: Player, item: BasePart, itemType: string)
	local recipeId = item:GetAttribute("CraftedRecipeId")
	local recipe = if type(recipeId) == "string" then CraftingCatalog.GetRecipe(recipeId) else nil
	if recipe == nil or recipe.outputItemType ~= itemType then
		return
	end
	local definition = GameConfig.GROUND_TOOLS[itemType]
	if definition ~= nil and definition.isWeapon == true then
		local crafter = item:GetAttribute("CraftedByUserId")
		OnboardingAnalyticsSystem.RecordWeaponAcquisition(
			player,
			if crafter == player.UserId
				then "OwnCraft"
				elseif type(crafter) == "number" then "TeammateCraft"
				else "Unknown",
			itemType
		)
		TutorialProgressSystem.RecordAcceptedAction(player, "CollectCraftedWeapon", {
			recipeId = recipe.id,
			itemType = itemType,
		})
	end
end

cleanupPendingForPlayer = function(player: Player)
	local output = pendingOutput
	if output and output.owner == player then
		destroyPendingOutput(output)
	end
end

local function resolveHoverPart(): BasePart
	local gameMap = Workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
	local craftArea = if gameMap then gameMap:FindFirstChild(CONFIG.CRAFT_AREA_NAME) else nil
	local fabricator = if craftArea then craftArea:FindFirstChild(CONFIG.FABRICATOR_NAME) else nil
	local marker = if fabricator then fabricator:FindFirstChild(OUTPUT_CONFIG.HOVER_PART_NAME) else nil
	if marker == nil or not marker:IsA("BasePart") then
		error("[CraftingSystem] Missing Workspace.GameMap.CraftArea.Fabricator.HoverPart BasePart", 2)
	end
	marker.CanCollide = false
	marker.CanTouch = false
	marker.CanQuery = false
	return marker
end

local function spendRecipeMaterials(recipe: RecipeDefinition): boolean
	for materialId, requiredCount in recipe.costs do
		if (sharedMaterials[materialId] or 0) < requiredCount then
			return false
		end
	end
	for materialId, requiredCount in recipe.costs do
		local nextCount = (sharedMaterials[materialId] or 0) - requiredCount
		sharedMaterials[materialId] = nextCount
		publishMaterialCount(materialId, nextCount)
	end
	return true
end

local function configureOutputPhysics(item: BasePart)
	local root = WorldItemSystem.GetItemRoot(item)
	if root == nil then
		return
	end
	local parts: { BasePart } = {}
	if root:IsA("BasePart") then
		table.insert(parts, root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	for _, part in parts do
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.CanCollide = false
		part.CanTouch = false
	end
	item.Anchored = true
end

local function startOutputReveal(output: PendingOutput)
	local tween = TweenService:Create(
		output.highlight,
		TweenInfo.new(OUTPUT_CONFIG.REVEAL_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
		{
			FillTransparency = 1,
			OutlineTransparency = 1,
		}
	)
	tween:Play()
	task.delay(OUTPUT_CONFIG.REVEAL_SECONDS, function()
		if pendingOutput ~= output or output.item.Parent == nil then
			return
		end
		if not WorldItemSystem.UnlockWorldItem(output.item) then
			destroyPendingOutput(output)
			return
		end
		output.ready = true
		if output.highlight.Parent then
			output.highlight:Destroy()
		end
	end)
end

local function createPendingOutput(player: Player, recipe: RecipeDefinition): PendingOutput?
	local marker = hoverPart
	if marker == nil or not marker:IsDescendantOf(Workspace) then
		return nil
	end
	local item = WorldItemSystem.SpawnLoadoutPickup(recipe.outputItemType, marker.Position)
	if item == nil then
		return nil
	end
	if
		not WorldItemSystem.TryLockWorldItem(item, recipe.outputItemType)
		or not WorldItemSystem.SetPickupOwner(item, player)
		or not WorldItemSystem.SetItemCFrame(item, marker.CFrame)
	then
		WorldItemSystem.DestroyItem(item)
		return nil
	end
	configureOutputPhysics(item)
	item:SetAttribute("CraftedOutput", true)
	item:SetAttribute("CraftedRecipeId", recipe.id)
	item:SetAttribute("CraftedByUserId", player.UserId)
	item:SetAttribute(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, true)
	item:SetAttribute(CONFIG.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME, true)
	item:SetAttribute(CONFIG.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME, player.UserId)

	local root = WorldItemSystem.GetItemRoot(item)
	if root == nil then
		WorldItemSystem.DestroyItem(item)
		return nil
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "CraftedOutputReveal"
	highlight.Adornee = root
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = OUTPUT_CONFIG.HIGHLIGHT_FILL_COLOR
	highlight.FillTransparency = OUTPUT_CONFIG.HIGHLIGHT_START_FILL_TRANSPARENCY
	highlight.OutlineColor = OUTPUT_CONFIG.HIGHLIGHT_OUTLINE_COLOR
	highlight.OutlineTransparency = OUTPUT_CONFIG.HIGHLIGHT_START_OUTLINE_TRANSPARENCY
	highlight.Parent = root

	local output: PendingOutput = {
		owner = player,
		recipe = recipe,
		item = item,
		highlight = highlight,
		ready = false,
		destroyingConnection = nil,
		stateConnection = nil,
	}
	output.destroyingConnection = item.Destroying:Connect(function()
		clearPendingOutput(output)
	end)
	output.stateConnection = item:GetAttributeChangedSignal("State"):Connect(function()
		if pendingOutput == output and CraftingOutputRules.ShouldFreeSlot(output.ready, item:GetAttribute("State")) then
			releaseOutputSlot(output, true)
		end
	end)
	return output
end

local function tryRestoreDeferredOutput(player: Player): boolean
	local recipeId = deferredRejoinOutputByPlayer[player]
	if recipeId == nil then
		return true
	end
	if pendingOutput ~= nil or player.Parent ~= Players or not RunState.IsPlayerAliveInRun(player) then
		return false
	end

	local recipe = CraftingCatalog.GetRecipe(recipeId)
	if recipe == nil or not WorldItemSystem.CanReceiveLoadoutPickup(player, recipe.outputItemType) then
		return false
	end
	local output = createPendingOutput(player, recipe)
	if output == nil then
		return false
	end
	pendingOutput = output
	deferredRejoinOutputByPlayer[player] = nil
	startOutputReveal(output)
	return true
end

local function sanitizePreviewPart(sourcePart: BasePart, sourcePivot: CFrame): BasePart
	local previewPart = sourcePart:Clone()
	for _, descendant in previewPart:GetDescendants() do
		if
			not descendant:IsA("DataModelMesh")
			and not descendant:IsA("SurfaceAppearance")
			and not descendant:IsA("Decal")
			and not descendant:IsA("Texture")
		then
			descendant:Destroy()
		end
	end
	previewPart.CFrame = sourcePivot:ToObjectSpace(sourcePart.CFrame)
	previewPart.Anchored = true
	previewPart.CanCollide = false
	previewPart.CanQuery = false
	previewPart.CanTouch = false
	previewPart.CastShadow = false
	previewPart.Massless = true
	return previewPart
end

local function createPreviewModel(recipe: RecipeDefinition): Model
	local sourceTool, usedAuthoredModel = ItemModelFactory.CreateTool(recipe.previewAssetName)
	if not usedAuthoredModel then
		warn(`[CraftingSystem] Using a placeholder preview for recipe {recipe.id}`)
	end

	local previewModel = Instance.new("Model")
	previewModel.Name = recipe.previewAssetName
	previewModel:SetAttribute("CraftingRuntimePreview", true)
	previewModel:SetAttribute("RecipeId", recipe.id)
	previewModel:SetAttribute("OutputItemType", recipe.outputItemType)

	local sourcePivot = sourceTool:GetPivot()
	for _, descendant in sourceTool:GetDescendants() do
		if descendant:IsA("BasePart") then
			local previewPart = sanitizePreviewPart(descendant, sourcePivot)
			previewPart.Parent = previewModel
		end
	end
	sourceTool:Destroy()
	return previewModel
end

local function publishPreviewModels()
	local existing = ReplicatedStorage:FindFirstChild(CONFIG.PREVIEW_FOLDER_NAME)
	if existing ~= nil and not existing:IsA("Folder") then
		error(`[CraftingSystem] ReplicatedStorage.{CONFIG.PREVIEW_FOLDER_NAME} must be a Folder`, 2)
	end

	local folder: Folder
	local shouldParentFolder = false
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = CONFIG.PREVIEW_FOLDER_NAME
		folder:SetAttribute("CraftingPreviewContainer", true)
		shouldParentFolder = true
	end

	local publishedNames: { [string]: boolean } = {}
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		if publishedNames[recipe.previewAssetName] then
			continue
		end
		publishedNames[recipe.previewAssetName] = true
		local existingPreview = folder:FindFirstChild(recipe.previewAssetName)
		if existingPreview ~= nil then
			if existingPreview:GetAttribute("CraftingRuntimePreview") == true then
				existingPreview:Destroy()
			elseif
				not existingPreview:IsA("Model") or existingPreview:FindFirstChildWhichIsA("BasePart", true) == nil
			then
				error(`[CraftingSystem] {existingPreview:GetFullName()} must be a Model containing a BasePart`, 2)
			else
				continue
			end
		end
		local previewModel = createPreviewModel(recipe)
		previewModel.Parent = folder
	end
	if shouldParentFolder then
		folder.Parent = ReplicatedStorage
	end
end

function CraftingSystem.GetMaterialCount(player: Player, materialId: string): number?
	if player.Parent ~= Players or CraftingCatalog.GetMaterial(materialId) == nil then
		return nil
	end
	return sharedMaterials[materialId]
end

function CraftingSystem.AddMaterial(player: Player, materialId: string, amount: number): (boolean, number)
	local currentCount = sharedMaterials[materialId]
	if currentCount == nil then
		return false, 0
	end
	if
		player.Parent ~= Players
		or not RunState.IsPlayerAliveInRun(player)
		or CraftingCatalog.GetMaterial(materialId) == nil
		or not isPositiveInteger(amount)
		or currentCount + amount > CONFIG.MAX_MATERIAL_COUNT
	then
		return false, currentCount
	end

	local nextCount = currentCount + amount
	sharedMaterials[materialId] = nextCount
	publishMaterialCount(materialId, nextCount)
	return true, nextCount
end

function CraftingSystem.CanAfford(player: Player, recipeId: string): boolean
	local recipe = CraftingCatalog.GetRecipe(recipeId)
	if player.Parent ~= Players or recipe == nil then
		return false
	end

	for materialId, requiredCount in recipe.costs do
		if (sharedMaterials[materialId] or 0) < requiredCount then
			return false
		end
	end
	return true
end

function CraftingSystem.TryCraft(player: Player, recipeId: string): (boolean, number)
	if
		player.Parent ~= Players
		or not RunState.IsPlayerAliveInRun(player)
		or player:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) ~= true
		or not ShieldGenerator.IsActive()
	then
		return false, CraftingResultReason.InvalidSession
	end
	local occupiedOutput = pendingOutput
	if occupiedOutput ~= nil then
		return false,
			if occupiedOutput.owner == player then CraftingResultReason.OutputOccupied else CraftingResultReason.Busy
	end

	local recipe = CraftingCatalog.GetRecipe(recipeId)
	if recipe == nil then
		return false, CraftingResultReason.InvalidSession
	elseif ShieldGenerator.GetLevel() < recipe.requiredShieldLevel then
		return false, CraftingResultReason.LockedRecipe
	elseif not CraftingSystem.CanAfford(player, recipeId) then
		return false, CraftingResultReason.InsufficientMaterials
	elseif not WorldItemSystem.CanReceiveLoadoutPickup(player, recipe.outputItemType) then
		return false,
			if UpgradeCatalog.IsUpgradeOutput(recipe.outputItemType)
				then CraftingResultReason.UpgradePrerequisite
				else CraftingResultReason.InventoryBlocked
	end

	local output = createPendingOutput(player, recipe)
	if output == nil then
		return false, CraftingResultReason.OutputUnavailable
	end
	pendingOutput = output
	if not spendRecipeMaterials(recipe) then
		destroyPendingOutput(output)
		return false, CraftingResultReason.InsufficientMaterials
	end
	startOutputReveal(output)
	TutorialProgressSystem.RecordAcceptedAction(player, "CraftItem", {
		recipeId = recipe.id,
		itemType = recipe.outputItemType,
	})
	OnboardingAnalyticsSystem.RecordCraft(player, recipe.id)
	return true, CraftingResultReason.None
end

function CraftingSystem.TryCollectReadyWeaponOutput(player: Player): boolean
	local output = pendingOutput
	if
		output == nil
		or output.owner ~= player
		or not output.ready
		or output.item.Parent == nil
		or GameConfig.GROUND_TOOLS[output.recipe.outputItemType] == nil
		or GameConfig.GROUND_TOOLS[output.recipe.outputItemType].isWeapon ~= true
	then
		return false
	end
	if not LoadoutSystem.TryAddItem(player, output.recipe.outputItemType) then
		return false
	end
	releaseOutputSlot(output, false)
	recordCollectedOutput(player, output.item, output.recipe.outputItemType)
	if output.item.Parent then
		WorldItemSystem.DestroyItem(output.item)
	end
	return true
end

function CraftingSystem.OnOutputFeedback(callback: OutputFeedbackCallback)
	table.insert(outputFeedbackCallbacks, callback)
end

function CraftingSystem.TakeRejoinSnapshot(player: Player): RejoinSnapshot?
	if player.Parent ~= Players then
		return nil
	end

	local copiedMaterials: SharedMaterials = {}
	for materialId, count in sharedMaterials do
		copiedMaterials[materialId] = count
	end
	local pendingRecipeId = deferredRejoinOutputByPlayer[player]
	local output = pendingOutput
	if output ~= nil and output.owner == player then
		pendingRecipeId = output.recipe.id
		destroyPendingOutput(output)
	end
	deferredRejoinOutputByPlayer[player] = nil
	return {
		materials = copiedMaterials,
		pendingRecipeId = pendingRecipeId,
	}
end

function CraftingSystem.RestoreRejoinSnapshot(player: Player, snapshot: RejoinSnapshot): boolean
	if player.Parent ~= Players or type(snapshot) ~= "table" or type(snapshot.materials) ~= "table" then
		return false
	end

	for _, definition in CraftingCatalog.GetOrderedMaterials() do
		local count = snapshot.materials[definition.id]
		if
			type(count) ~= "number"
			or count ~= count
			or count == math.huge
			or count < 0
			or count > CONFIG.MAX_MATERIAL_COUNT
			or count % 1 ~= 0
		then
			return false
		end
	end
	for materialId in snapshot.materials do
		if CraftingCatalog.GetMaterial(materialId) == nil then
			return false
		end
	end

	-- The run-wide pool remains authoritative while a player is disconnected;
	-- restoring a stale per-player copy would roll back teammates' spending.
	syncAllMaterialAttributes(player)
	local pendingRecipeId = snapshot.pendingRecipeId
	if pendingRecipeId ~= nil then
		if type(pendingRecipeId) ~= "string" or CraftingCatalog.GetRecipe(pendingRecipeId) == nil then
			return false
		end
		deferredRejoinOutputByPlayer[player] = pendingRecipeId
		task.spawn(function()
			while player.Parent == Players and deferredRejoinOutputByPlayer[player] == pendingRecipeId do
				if tryRestoreDeferredOutput(player) then
					return
				end
				task.wait(GameConfig.FOUNDATION.RUN_SESSION.RESTORE_RETRY_SECONDS)
			end
		end)
	end
	return true
end

function CraftingSystem.ReleaseRejoinSnapshot(snapshot: RejoinSnapshot, position: Vector3)
	local recipeId = snapshot.pendingRecipeId
	if recipeId == nil then
		return
	end
	local recipe = CraftingCatalog.GetRecipe(recipeId)
	if recipe ~= nil then
		WorldItemSystem.SpawnLoadoutPickup(recipe.outputItemType, position)
	end
end

function CraftingSystem.Init()
	if initialized then
		return
	end
	initialized = true

	if not isPositiveInteger(CONFIG.MAX_MATERIAL_COUNT) then
		error("[CraftingSystem] MAX_MATERIAL_COUNT must be a positive integer", 2)
	end
	if
		OUTPUT_CONFIG.HOVER_PART_NAME == ""
		or CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME == ""
		or CONFIG.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME == ""
		or CONFIG.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME == ""
		or OUTPUT_CONFIG.REVEAL_SECONDS <= 0
		or OUTPUT_CONFIG.HOVER_TRAVEL_STUDS < 0
		or OUTPUT_CONFIG.HOVER_FREQUENCY_HZ <= 0
		or OUTPUT_CONFIG.SPIN_SPEED_DEGREES_PER_SECOND < 0
		or OUTPUT_CONFIG.HIGHLIGHT_START_FILL_TRANSPARENCY < 0
		or OUTPUT_CONFIG.HIGHLIGHT_START_FILL_TRANSPARENCY > 1
		or OUTPUT_CONFIG.HIGHLIGHT_START_OUTLINE_TRANSPARENCY < 0
		or OUTPUT_CONFIG.HIGHLIGHT_START_OUTLINE_TRANSPARENCY > 1
	then
		error("[CraftingSystem] Crafting output configuration is invalid", 2)
	end
	for _, material in CraftingCatalog.GetOrderedMaterials() do
		if material.startingCount > CONFIG.MAX_MATERIAL_COUNT then
			error(`[CraftingSystem] Starting {material.id} exceeds MAX_MATERIAL_COUNT`, 2)
		end
		sharedMaterials[material.id] = material.startingCount
	end
	for _, recipe in CraftingCatalog.GetOrderedRecipes() do
		for materialId, requiredCount in recipe.costs do
			if requiredCount > CONFIG.MAX_MATERIAL_COUNT then
				error(`[CraftingSystem] {recipe.id} cost for {materialId} exceeds MAX_MATERIAL_COUNT`, 2)
			end
		end
	end

	hoverPart = resolveHoverPart()
	publishPreviewModels()
	WorldItemSystem.OnLoadoutItemPickedUp(function(player, item, itemType)
		recordCollectedOutput(player, item, itemType)
		local output = pendingOutput
		if output == nil or output.item ~= item or output.owner ~= player or not output.ready then
			return
		end
		releaseOutputSlot(output, false)
	end)
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(cleanupPlayer)
	RunState.OnStateChanged(function(nextState)
		if nextState ~= "Active" then
			local output = pendingOutput
			if output then
				destroyPendingOutput(output)
			end
		end
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return CraftingSystem
