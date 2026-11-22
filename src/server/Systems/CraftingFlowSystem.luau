--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CraftingSystem = require(script.Parent.CraftingSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type CraftingSessionRequest = {
	action: number,
}

type CraftingRequest = {
	recipeId: string,
}

type CraftingSession = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	rootWasAnchored: boolean,
	promptWasEnabled: boolean,
	diedConnection: RBXScriptConnection?,
}

local CONFIG = GameConfig.CRAFTING
local Packets = Network.Packets
local CraftingAction = Network.CraftingAction
local CraftingResultReason = Network.CraftingResultReason

local CraftingFlowSystem = {
	Priority = 47,
}

local sessions: { [Player]: CraftingSession } = {}
local lastSessionEndedAt: { [Player]: number } = {}
local lastCraftRequestAt: { [Player]: number } = {}
local activeOperator: Player? = nil
local craftingPrompt: ProximityPrompt? = nil
local craftingPromptAuthoredEnabled = false
local consoleInstance: Instance? = nil
local fabricatorCameraMarker: BasePart? = nil
local playerMarker: BasePart? = nil
local materialObserver: Player? = nil
local materialConnections: { RBXScriptConnection } = {}

local function updatePromptMaterials(): ()
	local prompt = craftingPrompt
	if prompt == nil or prompt.Parent == nil then
		return
	end
	local parts = { CONFIG.PROMPT_OBJECT_TEXT }
	local observer = materialObserver
	if observer and observer.Parent == Players then
		for _, material in CraftingCatalog.GetOrderedMaterials() do
			local count = CraftingSystem.GetMaterialCount(observer, material.id)
			if count and count > 0 then
				table.insert(parts, string.format(CONFIG.PROMPT_MATERIAL_FORMAT, material.displayName, count))
			end
		end
	end
	prompt.ObjectText = table.concat(parts, CONFIG.PROMPT_MATERIAL_SEPARATOR)
end

local function observeMaterialPlayer(player: Player?): ()
	for _, connection in materialConnections do
		connection:Disconnect()
	end
	table.clear(materialConnections)
	materialObserver = player
	if player then
		-- Every player mirrors the same pool; observe one mirror and read the
		-- authoritative getter so teammate joins never multiply the balance.
		for _, material in CraftingCatalog.GetOrderedMaterials() do
			local attributeName = CraftingCatalog.GetMaterialAttributeName(material.id)
			if attributeName then
				table.insert(
					materialConnections,
					player:GetAttributeChangedSignal(attributeName):Connect(updatePromptMaterials)
				)
			end
		end
	end
	updatePromptMaterials()
end

-- A held hotbar tool (Repair Hammer, Scanner): one each, so a refusal means it's already held.
local function isHeldToolRecipe(recipeId: string): boolean
	local recipe = CraftingCatalog.GetRecipe(recipeId)
	return recipe ~= nil and HeldToolRules.IsHeldTool(recipe.outputItemType, GameConfig.HELD_TOOLS.ITEM_KINDS)
end

local function getCraftingMessage(reason: number, recipeId: string): string
	local notification = CONFIG.NOTIFICATION
	if reason == CraftingResultReason.OutputOccupied then
		return notification.MESSAGE_PICKUP_FIRST
	elseif reason == CraftingResultReason.Busy then
		return notification.MESSAGE_BUSY
	elseif reason == CraftingResultReason.LockedRecipe then
		return notification.MESSAGE_LOCKED
	elseif reason == CraftingResultReason.InsufficientMaterials then
		return notification.MESSAGE_INSUFFICIENT
	elseif reason == CraftingResultReason.InventoryBlocked then
		return notification.MESSAGE_INVENTORY_BLOCKED
	elseif reason == CraftingResultReason.UpgradePrerequisite then
		-- A held tool has no previous tier: the refusal means one is already in the hotbar.
		return if isHeldToolRecipe(recipeId)
			then notification.MESSAGE_ALREADY_OWNED
			else notification.MESSAGE_UPGRADE_PREREQUISITE
	elseif reason == CraftingResultReason.OutputUnavailable then
		return notification.MESSAGE_OUTPUT_UNAVAILABLE
	elseif reason == CraftingResultReason.OutputCollected then
		return notification.MESSAGE_COLLECTED
	elseif reason == CraftingResultReason.OutOfStock then
		return notification.MESSAGE_OUT_OF_STOCK
	elseif reason == CraftingResultReason.BlueprintRequired then
		return notification.MESSAGE_BLUEPRINT_REQUIRED
	elseif reason == CraftingResultReason.InvalidSession then
		return notification.MESSAGE_INVALID_SESSION
	end
	return ""
end

local function sendCraftingResult(
	player: Player,
	recipeId: string,
	accepted: boolean,
	reason: number,
	outputId: string?
)
	if player.Parent ~= Players then
		return
	end
	Packets.CraftingResult.sendTo({
		accepted = accepted,
		reason = reason,
		recipeId = recipeId,
		message = getCraftingMessage(reason, recipeId),
		outputId = outputId or "",
	}, player)
end

local function validateConfig()
	if
		CONFIG.ENTRY_DISTANCE_TOLERANCE_STUDS < 0
		or CONFIG.REENTRY_COOLDOWN_SECONDS < 0
		or CONFIG.CRAFT_REQUEST_COOLDOWN_SECONDS < 0
		or CONFIG.ACTIVE_ATTRIBUTE_NAME == ""
		or CONFIG.PRESENTATION_ATTRIBUTE_NAME == ""
		or typeof(CONFIG.ENTRY_KEY_CODE) ~= "EnumItem"
		or CONFIG.ENTRY_KEY_CODE.EnumType ~= Enum.KeyCode
	then
		error("[CraftingFlowSystem] Crafting configuration is invalid", 2)
	end
end

local function zeroCharacterVelocity(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function getPromptWorldPosition(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if parent == nil then
		return nil
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.Position
	end

	local ancestorPart = parent:FindFirstAncestorWhichIsA("BasePart")
	if ancestorPart and ancestorPart:IsA("BasePart") then
		return ancestorPart.Position
	end

	local console = consoleInstance
	if console and console:IsA("BasePart") then
		return console.Position
	elseif console and console:IsA("Model") then
		return console:GetPivot().Position
	end
	return nil
end

local function getLivingCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if character == nil or character.Parent == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function finishSession(player: Player, restoreCharacter: boolean)
	local session = sessions[player]
	if session == nil then
		return
	end
	local draggedItem = WorldItemSystem.GetDraggedItem(player)
	if draggedItem and draggedItem:GetAttribute("CraftedOutput") == true then
		local revision = draggedItem:GetAttribute("Revision")
		if type(revision) == "number" then
			WorldItemSystem.EndDrag(player, revision, nil)
		end
	end

	sessions[player] = nil
	if activeOperator == player then
		activeOperator = nil
	end
	if session.diedConnection then
		session.diedConnection:Disconnect()
		session.diedConnection = nil
	end

	local rootStillExists = session.root.Parent ~= nil and session.root:IsDescendantOf(session.character)
	local canRestoreCharacter = restoreCharacter
		and rootStillExists
		and player.Character == session.character
		and session.character.Parent ~= nil
		and session.humanoid.Parent ~= nil
		and session.humanoid.Health > 0
	if canRestoreCharacter then
		zeroCharacterVelocity(session.character)
	end
	if rootStillExists then
		session.root.Anchored = session.rootWasAnchored
	end
	local prompt = craftingPrompt
	if prompt and prompt.Parent then
		prompt.Enabled = craftingPromptAuthoredEnabled
			and ShieldGenerator.IsActive()
			and Workspace:GetAttribute(GameConfig.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) ~= false
	end

	lastSessionEndedAt[player] = os.clock()
	if player.Parent == Players then
		player:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME, false)
	end
end

function CraftingFlowSystem.CloseActiveSessionForCinematic()
	local operator = activeOperator
	if operator ~= nil then
		finishSession(operator, true)
	end
end

local function beginSession(player: Player): boolean
	if
		activeOperator ~= nil
		or sessions[player] ~= nil
		or not RunState.CanPlayerAct(player)
		or not ShieldGenerator.IsActive()
		or Workspace:GetAttribute(GameConfig.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) == false
	then
		return false
	end
	local lastEndedAt = lastSessionEndedAt[player]
	if lastEndedAt and os.clock() - lastEndedAt < CONFIG.REENTRY_COOLDOWN_SECONDS then
		return false
	end

	local prompt = craftingPrompt
	local craftingCamera = fabricatorCameraMarker
	local marker = playerMarker
	if
		prompt == nil
		or craftingCamera == nil
		or marker == nil
		or not prompt.Enabled
		or not craftingCamera:IsDescendantOf(Workspace)
		or not marker:IsDescendantOf(Workspace)
	then
		return false
	end
	local promptPosition = getPromptWorldPosition(prompt)
	local character, humanoid, root = getLivingCharacter(player)
	if promptPosition == nil or character == nil or humanoid == nil or root == nil then
		return false
	end
	if
		(root.Position - promptPosition).Magnitude
		> prompt.MaxActivationDistance + CONFIG.ENTRY_DISTANCE_TOLERANCE_STUDS
	then
		return false
	end

	local session: CraftingSession = {
		character = character,
		humanoid = humanoid,
		root = root,
		rootWasAnchored = root.Anchored,
		promptWasEnabled = prompt.Enabled,
		diedConnection = nil,
	}
	local draggedItem = WorldItemSystem.GetDraggedItem(player)
	if draggedItem then
		local revision = draggedItem:GetAttribute("Revision")
		if type(revision) == "number" then
			WorldItemSystem.EndDrag(player, revision, nil)
		end
	end
	sessions[player] = session
	activeOperator = player
	prompt.Enabled = false
	root.Anchored = true
	zeroCharacterVelocity(character)
	player:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME, true)
	TutorialProgressSystem.RecordAcceptedAction(player, "OpenFabricator")
	session.diedConnection = humanoid.Died:Connect(function()
		finishSession(player, false)
	end)
	return true
end

-- Studio debug only (StudioDebugHook OpenFabricator): a locked Studio screen never shows the
-- prompt, so this stands the player in front of it and runs the real beginSession, every gate
-- included.
function CraftingFlowSystem.StudioBeginSession(player: Player): boolean
	if not RunService:IsStudio() then
		return false
	end
	local prompt = craftingPrompt
	local position = if prompt then getPromptWorldPosition(prompt) else nil
	local character, _, root = getLivingCharacter(player)
	if prompt == nil or position == nil or character == nil or root == nil then
		return false
	end
	local away = Vector3.new(root.Position.X - position.X, 0, root.Position.Z - position.Z)
	if away.Magnitude < 0.1 then
		away = Vector3.zAxis
	end
	local stand = position + away.Unit * CONFIG.STUDIO_ENTRY_DISTANCE_STUDS
	local before = character:GetPivot()
	character:PivotTo(CFrame.lookAt(stand, Vector3.new(position.X, stand.Y, position.Z)))
	if beginSession(player) then
		return true
	end
	-- Refused by a real gate (cooldown, another operator, power): put the player back.
	character:PivotTo(before)
	return false
end

local function resolveAuthoredInstances(): boolean
	local gameMap = Workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
	local craftArea = if gameMap then gameMap:FindFirstChild(CONFIG.CRAFT_AREA_NAME) else nil
	local fabricator = if craftArea then craftArea:FindFirstChild(CONFIG.FABRICATOR_NAME) else nil
	local console = if fabricator then fabricator:FindFirstChild(CONFIG.CONSOLE_NAME) else nil
	local prompt = if console then console:FindFirstChildWhichIsA("ProximityPrompt", true) else nil
	local cameras = if gameMap then gameMap:FindFirstChild(CONFIG.CAMERAS_FOLDER_NAME) else nil
	local authoredCameraMarker = if cameras then cameras:FindFirstChild(CONFIG.FABRICATOR_CAMERA_MARKER_NAME) else nil
	local marker = Workspace:FindFirstChild(CONFIG.PLAYER_MARKER_NAME)

	if console == nil or prompt == nil or not prompt:IsA("ProximityPrompt") then
		warn("[CraftingFlowSystem] Missing ProximityPrompt under Workspace.GameMap.CraftArea.Fabricator.Console")
		return false
	elseif authoredCameraMarker == nil or not authoredCameraMarker:IsA("BasePart") then
		warn("[CraftingFlowSystem] Missing Workspace.GameMap.Cams.FabricatorMarker BasePart")
		return false
	elseif marker == nil or not marker:IsA("BasePart") then
		warn("[CraftingFlowSystem] Workspace.DELETERIG must be replaced by a BasePart before crafting can run")
		return false
	end

	consoleInstance = console
	craftingPrompt = prompt
	craftingPromptAuthoredEnabled = prompt.Enabled
	prompt.KeyboardKeyCode = CONFIG.ENTRY_KEY_CODE
	updatePromptMaterials()
	prompt.ActionText = CONFIG.PROMPT_ACTION_TEXT
	fabricatorCameraMarker = authoredCameraMarker
	playerMarker = marker
	if not marker.Anchored or marker.Transparency < 1 or marker.CanCollide or marker.CanTouch or marker.CanQuery then
		warn("[CraftingFlowSystem] Workspace.DELETERIG should be anchored, fully transparent, and non-interactive")
	end
	return true
end

local function setupPlayer(player: Player)
	if materialObserver == nil then
		observeMaterialPlayer(player)
	end
	player:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME, false)
	player.CharacterRemoving:Connect(function(character)
		local session = sessions[player]
		if session and session.character == character then
			finishSession(player, false)
		end
	end)
end

function CraftingFlowSystem.Init()
	validateConfig()
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		if materialObserver == player then
			local replacement: Player? = nil
			for _, candidate in Players:GetPlayers() do
				if candidate ~= player then
					replacement = candidate
					break
				end
			end
			observeMaterialPlayer(replacement)
		end
		finishSession(player, false)
		lastSessionEndedAt[player] = nil
		lastCraftRequestAt[player] = nil
	end)

	Packets.CraftingSessionRequest.listen(function(request: CraftingSessionRequest, player: Player?)
		if player and request.action == CraftingAction.Exit then
			finishSession(player, true)
		end
	end)
	Packets.CraftingRequest.listen(function(request: CraftingRequest, player: Player?)
		if player == nil then
			return
		end
		local now = os.clock()
		local lastRequestAt = lastCraftRequestAt[player]
		if lastRequestAt and now - lastRequestAt < CONFIG.CRAFT_REQUEST_COOLDOWN_SECONDS then
			sendCraftingResult(player, request.recipeId, false, CraftingResultReason.Busy)
			return
		end
		lastCraftRequestAt[player] = now
		if sessions[player] == nil or activeOperator ~= player then
			sendCraftingResult(player, request.recipeId, false, CraftingResultReason.InvalidSession)
			return
		end
		local accepted, reason, outputId = CraftingSystem.TryCraft(player, request.recipeId)
		sendCraftingResult(player, request.recipeId, accepted, reason, outputId)
	end)
	CraftingSystem.OnOutputFeedback(function(player, recipeId, accepted, reason, outputId)
		sendCraftingResult(player, recipeId, accepted, reason, outputId)
	end)
	RunState.OnStateChanged(function(nextState)
		local operator = activeOperator
		if nextState ~= "Active" and operator then
			finishSession(operator, true)
		end
	end)
	RunState.OnCinematicChanged(function(active)
		local operator = activeOperator
		if active and operator then
			finishSession(operator, true)
		end
	end)

	if not resolveAuthoredInstances() then
		return
	end
	local prompt = craftingPrompt :: ProximityPrompt
	local function reconcilePowerState()
		local ready = Workspace:GetAttribute(GameConfig.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) ~= false
		if not ShieldGenerator.IsActive() or not ready then
			local operator = activeOperator
			if operator then
				finishSession(operator, true)
			end
		end
		if prompt.Parent then
			prompt.Enabled = craftingPromptAuthoredEnabled
				and ShieldGenerator.IsActive()
				and ready
				and activeOperator == nil
		end
	end
	ShieldGenerator.OnPowerChanged(function(_active, _hasEverActivated)
		reconcilePowerState()
	end)
	Workspace:GetAttributeChangedSignal(GameConfig.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE)
		:Connect(reconcilePowerState)
	reconcilePowerState()
	prompt.Triggered:Connect(function(player)
		beginSession(player)
	end)
	prompt.AncestryChanged:Connect(function()
		local operator = activeOperator
		if operator and not prompt:IsDescendantOf(Workspace) then
			finishSession(operator, true)
		end
	end)
	local marker = playerMarker :: BasePart
	marker.AncestryChanged:Connect(function()
		if not marker:IsDescendantOf(Workspace) then
			local operator = activeOperator
			if operator then
				finishSession(operator, true)
			end
			if prompt.Parent then
				prompt.Enabled = false
			end
		end
	end)
	local craftingCamera = fabricatorCameraMarker :: BasePart
	craftingCamera.AncestryChanged:Connect(function()
		if not craftingCamera:IsDescendantOf(Workspace) then
			local operator = activeOperator
			if operator then
				finishSession(operator, true)
			end
			if prompt.Parent then
				prompt.Enabled = false
			end
		end
	end)
end

return CraftingFlowSystem
