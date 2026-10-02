--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassNetwork = require(ReplicatedStorage.Shared.Modules.ClassNetwork)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)

local CLASS_CONFIG = GameConfig.CLASSES
local MENU_CONFIG = GameConfig.LOBBY_CLASSES
local QUEUE_CONFIG = GameConfig.LOBBY_QUEUE
local Packets = ClassNetwork.Packets

local ClassShopSystem = {
	Priority = 20,
}

type PendingMutation = {
	sessionId: number,
	revision: number,
	requestId: number,
	successMessage: string,
}

local busyByPlayer: { [Player]: boolean } = {}
local mutationByPlayer: { [Player]: PendingMutation } = {}
local lastCommandAt: { [Player]: number } = {}
local lastSyncAt: { [Player]: number } = {}
local linkedPlayers: { [Player]: boolean } = {}
local initialized = false

local MESSAGES = table.freeze({
	Unlocked = "CLASS UNLOCKED",
	Equipped = "CLASS EQUIPPED",
	InvalidProfile = "PROFILE NOT READY",
	InvalidClass = "CLASS UNAVAILABLE",
	AlreadyOwned = "CLASS ALREADY OWNED",
	InsufficientFunds = "INSUFFICIENT STARDUST",
	NotOwned = "UNLOCK THIS CLASS FIRST",
	AlreadyEquipped = "CLASS ALREADY EQUIPPED",
	Busy = "CLASS CHANGE STILL SAVING",
	Queued = "LEAVE THE EXPEDITION QUEUE FIRST",
	TravelPending = "EXPEDITION DEPARTURE IN PROGRESS",
	TooFar = "MOVE CLOSER TO THE CLASS SPECIALIST",
	Wait = "PLEASE WAIT",
	SavingUnlock = "SAVING CLASS UNLOCK",
	SavingEquip = "SAVING EQUIPPED CLASS",
})

local function mutationMessage(result: string): string
	return MESSAGES[result] or MESSAGES.InvalidProfile
end

local function publish(player: Player, requestId: number, message: string)
	if player.Parent ~= Players or linkedPlayers[player] ~= true then
		return
	end
	local profileSnapshot = PlayerDataService.GetSnapshot(player)
	local classSnapshot = PlayerDataService.GetClassSnapshot(player)
	Packets.ClassSnapshot.sendTo({
		requestId = requestId,
		revision = classSnapshot.revision,
		ready = profileSnapshot.ready,
		starDust = profileSnapshot.starDust,
		equippedClassId = classSnapshot.equippedClassId,
		ownedClassIds = classSnapshot.ownedClassIds,
		busy = busyByPlayer[player] == true,
		message = message,
	}, player)
end

local function isQueued(player: Player): boolean
	local zoneIndex = player:GetAttribute(QUEUE_CONFIG.ZONE_INDEX_ATTRIBUTE_NAME)
	return type(zoneIndex) == "number" and zoneIndex > 0
end

local function isNearOriginalNpc(player: Player): boolean
	local npc = Workspace:FindFirstChild(MENU_CONFIG.NPC_NAME)
	local promptParent = npc and npc:FindFirstChild(MENU_CONFIG.PROMPT_PARENT_NAME)
	local prompt = promptParent and promptParent:FindFirstChild(MENU_CONFIG.PROMPT_NAME)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not (
			npc
			and npc:IsA("Model")
			and promptParent
			and promptParent:IsA("BasePart")
			and prompt
			and prompt:IsA("ProximityPrompt")
			and prompt.Enabled
			and root
			and root:IsA("BasePart")
			and humanoid
			and humanoid.Health > 0
		)
	then
		return false
	end
	-- The NPC's server transform remains authoritative while each client moves
	-- its preview copy locally for the class-menu camera.
	return (root.Position - promptParent.Position).Magnitude
		<= prompt.MaxActivationDistance + MENU_CONFIG.PROMPT_DISTANCE_TOLERANCE
end

local function allowRequest(player: Player, sync: boolean): boolean
	local now = os.clock()
	local timestamps = if sync then lastSyncAt else lastCommandAt
	local cooldown = if sync
		then CLASS_CONFIG.SHOP.SYNC_COOLDOWN_SECONDS
		else CLASS_CONFIG.SHOP.COMMAND_COOLDOWN_SECONDS
	if now - (timestamps[player] or -math.huge) < cooldown then
		return false
	end
	timestamps[player] = now
	return true
end

local function confirmMutation(player: Player, pending: PendingMutation)
	while
		player.Parent == Players
		and mutationByPlayer[player] == pending
		and PlayerDataService.IsClassMutationCurrent(player, pending.sessionId, pending.revision)
	do
		if PlayerDataService.ConfirmClassRevision(player, pending.sessionId, pending.revision) then
			if mutationByPlayer[player] ~= pending then
				return
			end
			mutationByPlayer[player] = nil
			busyByPlayer[player] = nil
			publish(player, pending.requestId, pending.successMessage)
			return
		end
		-- An ambiguous timeout does not undo the in-memory purchase/equip. The
		-- pending attribute remains true and this exact session/revision retries.
		task.wait(CLASS_CONFIG.SHOP.SAVE_RETRY_SECONDS)
	end

	if mutationByPlayer[player] == pending then
		mutationByPlayer[player] = nil
		busyByPlayer[player] = nil
	end
end

local function beginMutation(player: Player, request: any, equip: boolean)
	if busyByPlayer[player] then
		publish(player, request.requestId, MESSAGES.Busy)
		return
	end
	if isQueued(player) then
		publish(player, request.requestId, MESSAGES.Queued)
		return
	end
	if player:GetAttribute(CLASS_CONFIG.ATTRIBUTES.TRAVEL_PENDING) == true then
		publish(player, request.requestId, MESSAGES.TravelPending)
		return
	end
	if not isNearOriginalNpc(player) then
		publish(player, request.requestId, MESSAGES.TooFar)
		return
	end
	if not ClassRules.IsValidClassId(request.classId) then
		publish(player, request.requestId, MESSAGES.InvalidClass)
		return
	end

	busyByPlayer[player] = true
	local changed: boolean
	local result: string
	local revision: number
	local sessionId: number?
	if equip then
		changed, result, revision, sessionId = PlayerDataService.EquipClass(player, request.classId)
	else
		changed, result, revision, sessionId = PlayerDataService.PurchaseClass(player, request.classId)
	end
	if not changed or sessionId == nil then
		busyByPlayer[player] = nil
		publish(player, request.requestId, mutationMessage(result))
		return
	end

	local pending: PendingMutation = {
		sessionId = sessionId,
		revision = revision,
		requestId = request.requestId,
		successMessage = if equip then MESSAGES.Equipped else MESSAGES.Unlocked,
	}
	mutationByPlayer[player] = pending
	publish(player, request.requestId, if equip then MESSAGES.SavingEquip else MESSAGES.SavingUnlock)
	task.spawn(confirmMutation, player, pending)
end

local function handleCommand(request: any, player: Player?)
	if player == nil or player.Parent ~= Players or type(request) ~= "table" then
		return
	end
	local action = request.action
	local isSync = action == ClassNetwork.Action.Sync
	if isSync then
		-- Receiving Sync proves the client finished registering its ByteNet reader.
		-- Profile-ready pushes before this point would race namespace startup.
		linkedPlayers[player] = true
	end
	if not allowRequest(player, isSync) then
		publish(player, request.requestId, MESSAGES.Wait)
		return
	end
	if isSync then
		publish(player, request.requestId, "")
	elseif action == ClassNetwork.Action.Unlock then
		beginMutation(player, request, false)
	elseif action == ClassNetwork.Action.Equip then
		beginMutation(player, request, true)
	else
		publish(player, request.requestId, MESSAGES.InvalidClass)
	end
end

function ClassShopSystem.Init()
	if initialized then
		return
	end
	initialized = true

	Packets.ClassCommand.listen(handleCommand)
	PlayerDataService.OnSnapshotChanged(function(player)
		publish(player, 0, "")
	end)
	Players.PlayerRemoving:Connect(function(player)
		busyByPlayer[player] = nil
		mutationByPlayer[player] = nil
		lastCommandAt[player] = nil
		lastSyncAt[player] = nil
		linkedPlayers[player] = nil
	end)
end

return ClassShopSystem
