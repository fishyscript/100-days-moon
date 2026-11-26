--!strict

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local BraceletOnboardingRules = require(ReplicatedStorage.Shared.Modules.BraceletOnboardingRules)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local BlueprintRules = require(ReplicatedStorage.Shared.Modules.BlueprintRules)
local CraftingFlowController = require(script.Parent.CraftingFlowController)
local HotbarController = require(script.Parent.HotbarController)
local FabricatorMenuRules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
local FabricatorMenuLayout = require(script.Parent.Parent.UI.FabricatorMenuLayout)
local FabricatorMenuView = require(script.Parent.Parent.UI.FabricatorMenuView)

type RecipeDefinition = CraftingCatalog.RecipeDefinition

type CraftingResultData = {
	outputId: string,
	accepted: boolean,
	reason: number,
	recipeId: string,
	message: string,
}

local CONFIG = GameConfig.CRAFTING
local UI_CONFIG = CONFIG.UI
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

-- An oxygen tier or a held storage/mining tool at or above the recipe's tier: the card reads
-- Owned instead of naming a previous tier. The opening bracelet stays craftable for unfunded
-- crewmates, as in _isUpgradePrerequisiteMet.
function CraftingUIController._isUpgradeOwned(recipe: RecipeDefinition): boolean
	if HeldToolRules.IsHeldTool(recipe.outputItemType, GameConfig.HELD_TOOLS.ITEM_KINDS) then
		-- One each: the server refuses another while one is in the hotbar.
		for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
			if LOCAL_PLAYER:GetAttribute(`HotbarSlot{slot}ItemType`) == recipe.outputItemType then
				return true
			end
		end
		return false
	end
	if recipe.id == GameConfig.BRACELET_ONBOARDING.RECIPE_ID then
		local unfunded = Workspace:GetAttribute(GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME)
		if type(unfunded) == "number" and unfunded > 0 then
			return false
		end
	end
	local definition = UpgradeCatalog.Get(recipe.outputItemType)
	if definition == nil then
		return false
	elseif definition.family == "Oxygen" then
		local currentTier = LOCAL_PLAYER:GetAttribute(UpgradeCatalog.GetOxygenTierAttributeName())
		return type(currentTier) == "number" and currentTier >= definition.tier
	end
	local slot = definition.hotbarSlot
	if type(slot) ~= "number" then
		return false
	end
	local currentItemType = LOCAL_PLAYER:GetAttribute(`HotbarSlot{slot}ItemType`)
	local current = if type(currentItemType) == "string" then UpgradeCatalog.Get(currentItemType) else nil
	return current ~= nil and current.family == definition.family and current.tier >= definition.tier
end

local generatorMarker: BasePart
local selectedRecipeId: string? = nil
local craftRequestPending = false
local nextCraftRequestAt = -math.huge
local menuView: FabricatorMenuView.View? = nil
-- The open level tab; nil picks the selected recipe's level (FabricatorMenuRules.ResolveLevel).
local menuLevel: number? = nil
local menuCleanup: (() -> ())? = nil
local renderMenu: () -> ()
-- Collecting an output brings the menu straight back; that return stays quiet so the
-- collect chime is the one sound.
local quietReopenUntil = -math.huge

local function getGeneratorLevel(): number
	local value = generatorMarker:GetAttribute("Level")
	if type(value) ~= "number" or value ~= value then
		return GameConfig.GENERATOR.STARTING_LEVEL
	end
	return math.max(GameConfig.GENERATOR.STARTING_LEVEL, math.floor(value))
end

local function isRecipeVisible(recipe: RecipeDefinition): boolean
	local config = GameConfig.BRACELET_ONBOARDING
	return BraceletOnboardingRules.IsRecipeAllowed(
		LOCAL_PLAYER:GetAttribute(config.ACQUIRED_ATTRIBUTE_NAME) == true,
		recipe.id,
		config.RECIPE_ID,
		config.GRANT_ON_ARRIVAL
	)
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

-- The crew's blueprints are Workspace attributes the server sets (BlueprintSystem). The server
-- checks again on every craft; this only picks the card's state.
local function isBlueprintFound(recipe: RecipeDefinition): boolean
	local blueprintId = recipe.requiresBlueprint
	local attributeName = if blueprintId then BlueprintRules.GetFoundAttributeName(blueprintId) else nil
	return attributeName == nil or Workspace:GetAttribute(attributeName) == true
end

local function blueprintsFoundByRecipe(): { [string]: boolean }
	local found: { [string]: boolean } = {}
	for _, blueprint in BlueprintRules.GetOrdered() do
		local attributeName = BlueprintRules.GetFoundAttributeName(blueprint.id)
		found[blueprint.recipeId] = attributeName ~= nil and Workspace:GetAttribute(attributeName) == true
	end
	return found
end

local function renderAll(): ()
	if menuView then
		renderMenu()
	end
end

local function handleCraftingResult(data: CraftingResultData): ()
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
			quietReopenUntil = os.clock() + UIFeedbackConfig.FABRICATOR.QUIET_REOPEN_SECONDS
			-- The hotbar stays quiet while the fabricator owns input, so this is the one chime.
			-- An upgrade that swaps the held tool also equips it; the claim keeps one sound.
			if HotbarController.ClaimItemCue() then
				SoundCues.play("item_acquired")
			end
			CraftingFlowController.ShowNotification(
				if data.message ~= "" then data.message else CONFIG.NOTIFICATION.MESSAGE_COLLECTED,
				true
			)
		else
			if menuView then
				menuView:Accept()
			end
			CraftingFlowController.FocusFabricator(data.outputId)
			if data.outputId ~= "" then
				CraftingFlowController.ExitAfterCraftOutput(data.outputId)
			end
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
		owned = CraftingUIController._isUpgradeOwned(recipe),
		blueprintFound = isBlueprintFound(recipe),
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
	local braceletAcquired = LOCAL_PLAYER:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) == true
	local generatorLevel = getGeneratorLevel()
	local levels = FabricatorMenuRules.BuildLevels(
		CraftingCatalog.GetOrderedRecipes(),
		CONFIG.MENU.UI.LEVEL_COUNT,
		generatorLevel,
		function(recipe: RecipeDefinition): FabricatorMenuRules.CraftState
			-- In-flight / occupied apply to the action, not the persistent card marks,
			-- which still describe the individual recipe.
			return FabricatorMenuRules.GetCraftState({
				recipe = recipe,
				materials = materials,
				shieldLevel = generatorLevel,
				remainingStock = getStockRemaining(recipe),
				prerequisiteMet = CraftingUIController._isUpgradePrerequisiteMet(recipe),
				owned = CraftingUIController._isUpgradeOwned(recipe),
				blueprintFound = isBlueprintFound(recipe),
				coalReserved = isCoalReserved(recipe),
				requestInFlight = false,
				outputSlotOccupied = false,
			})
		end,
		{ braceletAcquired = braceletAcquired }
	)
	local level = FabricatorMenuRules.ResolveLevel(levels, menuLevel, selectedRecipeId)
	menuLevel = level
	local open = levels[level]
	selectedRecipeId = FabricatorMenuRules.ResolveLevelSelection(open, selectedRecipeId)
	local recipe = if selectedRecipeId then CraftingCatalog.GetRecipe(selectedRecipeId) else nil
	view:Render({
		levels = levels,
		level = level,
		selectedRecipeId = selectedRecipeId,
		craftState = if recipe then menuState(recipe, materials) else nil,
		costs = if recipe then FabricatorMenuRules.BuildMaterialRows(recipe, materials, discovered) else {},
		resources = if open
			then FabricatorMenuRules.BuildResourceRows(open.rows, materials, discovered, blueprintsFoundByRecipe())
			else {},
		onboarding = not braceletAcquired,
	})
	-- v3 shows the item in the details card, so the fabricator plate stays empty while
	-- choosing (docs/specs/fabricator-menu-v3.md, decision 4).
	CraftingFlowController.ClearPreview()
end

-- While the Day 1 oxygen lesson is up, the menu opens on its recipe so its red cost row shows
-- what's missing (AdaptiveGuidance sets the attribute). Returns whether it applied.
local function applyTutorialFocus(): boolean
	local focus =
		LOCAL_PLAYER:GetAttribute(GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.FABRICATOR_FOCUS_ATTRIBUTE_NAME)
	local recipe = if type(focus) == "string" then CraftingCatalog.GetRecipe(focus) else nil
	-- The lesson's payoff waits while the menu is open, so the attribute outlives the craft:
	-- once the tank is installed there's nothing left to point at.
	local oxygenTier = LOCAL_PLAYER:GetAttribute(UpgradeCatalog.GetOxygenTierAttributeName())
	if recipe == nil or not isRecipeVisible(recipe) or (type(oxygenTier) == "number" and oxygenTier > 0) then
		return false
	end
	menuLevel = nil
	selectedRecipeId = recipe.id
	return true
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
		selectLevel = function(level: number): ()
			if not menuSessionVisible() or exiting then
				return
			end
			-- A new level gets the click like a recipe pick; a re-tap stays quiet.
			if level ~= menuLevel then
				CraftingFlowController.PlayHologramClick()
			end
			menuLevel = level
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
			-- The menu's close cue is the press feedback; a hologram click would double it.
			CraftingFlowController.ClearPreview()
			if menuView then
				menuView:SetVisible(false)
			end
			Packets.CraftingSessionRequest.send({ action = Network.CraftingAction.Exit })
		end,
		reject = function(message: string): ()
			-- The view's Reject already played the refusal cue.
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
		local spotlight = false
		if visible and not wasVisible then
			local sound = SoundService:FindFirstChild(UI_CONFIG.OPEN_SOUND_NAME)
			if sound and sound:IsA("Sound") and os.clock() >= quietReopenUntil then
				sound:Play()
			end
			quietReopenUntil = -math.huge
			-- Each open starts on the selected recipe's level.
			menuLevel = nil
			spotlight = applyTutorialFocus()
		end
		wasVisible = visible
		renderAll()
		-- Closes that reach here are server-driven (the session ending, a cinematic, the
		-- hand-over to a crafted output), so they stay quiet. Back and the exit key play
		-- their close cue on the press.
		view:SetVisible(visible, true)
		if spotlight then
			view:Spotlight()
		end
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
	for _, blueprint in BlueprintRules.GetOrdered() do
		local attributeName = assert(BlueprintRules.GetFoundAttributeName(blueprint.id))
		connect(Workspace:GetAttributeChangedSignal(attributeName), renderAll)
	end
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

-- Build the menu locally; failed construction or binding releases every attempted session.
local function buildMenu(): ()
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
	-- Leave no stale menu for the flow controller to resolve after a failed build.
	for _, child in playerGui:GetChildren() do
		if child.Name == CONFIG.MENU.SCREEN_GUI_NAME and child:IsA("ScreenGui") then
			child:Destroy()
		end
	end
	warn(`[CraftingUIController] Fabricator menu failed to build/bind and is unavailable this session: {failure}`)
	local function closeMissingSession(): ()
		if LOCAL_PLAYER:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true then
			CraftingFlowController.ClearPreview()
			Packets.CraftingSessionRequest.send({ action = Network.CraftingAction.Exit })
		end
	end
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.ACTIVE_ATTRIBUTE_NAME):Connect(closeMissingSession)
	closeMissingSession()
end

-- The menu measures text in the HUD font, and that download can hang. Controllers start one
-- at a time, so a hang here would stop every controller after this one from starting.
function CraftingUIController.Init(): ()
	task.spawn(buildMenu)
end

return CraftingUIController
