--!strict

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GameTypes = require(ReplicatedStorage.Shared.Modules.GameTypes)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local AstronautFactory = require(script.Parent.Parent.Modules.AstronautFactory)
local RagdollUtility = require(script.Parent.Parent.Modules.RagdollUtility)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local RunCurrencySystem = require(script.Parent.RunCurrencySystem)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type StoredItem = GameTypes.StoredItem
type AstronautState = "Stranded" | "Ragdolled" | "Stored" | "Recovering" | "Delivered"
type AstronautActivity = "Idle" | "Walking"
type CarryPartState = {
	anchored: boolean,
	canCollide: boolean,
	canTouch: boolean,
}

type AstronautRecord = {
	id: string,
	variant: string,
	requiredGeneratorLevel: number,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	prompt: ProximityPrompt,
	state: AstronautState,
	activity: AstronautActivity,
	currentTrack: AnimationTrack?,
	healthConnection: RBXScriptConnection?,
	lastReleasedBy: Player?,
	lastWarningAt: number,
	recoveryRevision: number,
	registrationRetrying: boolean,
	walkRevision: number,
	walking: boolean,
	nextWalkAt: number,
	lastWalkFinishedAt: number,
	carryPartStates: { [BasePart]: CarryPartState }?,
}

local ASTRONAUT_SPAWN_TAG = "AstronautSpawn"
local CARRYABLE_ASTRONAUT_TAG = GameConfig.RESCUE.CARRYABLE_TAG
local RESCUED_ASTRONAUT_TAG = "RescuedAstronaut"
local PLAYER_COLLISION_GROUP = "RunPlayers"
local ASTRONAUT_COLLISION_GROUP = "RescueAstronauts"
local RUNTIME_FOLDER_NAME = "Runtime"
local ASTRONAUT_FOLDER_NAME = "RescueAstronauts"
local STORED_FOLDER_NAME = "RuntimeStoredAstronauts"
local SPAWN_FOLDER_NAME = "AstronautSpawns"
local GAME_MAP_NAME = "GameMap"

local Packets = Network.Packets
local RescueFeedbackCode = Network.RescueFeedbackCode
local random = Random.new()

local recordsById: { [string]: AstronautRecord } = {}
local astronautFolder: Folder? = nil
local storedFolder: Folder? = nil
local deliveredCount = 0
local activeWalkerCount = 0
local initialized = false
-- Fires once per astronaut delivered to camp (daily quests).
local delivered = Instance.new("BindableEvent")
local MAX_GENERATOR_LEVEL = #GameConfig.GENERATOR.LEVELS

local RescueSystem = {
	Priority = 45,
}

local function expectFolder(parent: Instance, name: string): Folder
	local instance = parent:FindFirstChild(name)
	if instance == nil or not instance:IsA("Folder") then
		error(string.format("[RescueSystem] Expected %s.%s to be a Folder", parent:GetFullName(), name), 3)
	end
	return instance
end

local function getRuntimeFolder(): Folder
	local existing = Workspace:FindFirstChild(RUNTIME_FOLDER_NAME)
	if existing then
		if not existing:IsA("Folder") then
			error("[RescueSystem] Workspace.Runtime must be a Folder", 3)
		end
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = RUNTIME_FOLDER_NAME
	folder.Parent = Workspace
	return folder
end

local function getAstronautFolder(): Folder
	local current = astronautFolder
	if current and current.Parent then
		return current
	end
	local runtime = getRuntimeFolder()
	local existing = runtime:FindFirstChild(ASTRONAUT_FOLDER_NAME)
	if existing then
		if not existing:IsA("Folder") then
			error("[RescueSystem] Workspace.Runtime.RescueAstronauts must be a Folder", 3)
		end
		astronautFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = ASTRONAUT_FOLDER_NAME
	folder.Parent = runtime
	astronautFolder = folder
	return folder
end

local function getStoredFolder(): Folder
	local current = storedFolder
	if current and current.Parent then
		return current
	end
	local existing = ServerStorage:FindFirstChild(STORED_FOLDER_NAME)
	if existing then
		if not existing:IsA("Folder") then
			error("[RescueSystem] ServerStorage.RuntimeStoredAstronauts must be a Folder", 3)
		end
		storedFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = STORED_FOLDER_NAME
	folder.Parent = ServerStorage
	storedFolder = folder
	return folder
end

local function getPlayerRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function setCollisionGroupForModel(model: Model, collisionGroup: string)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = collisionGroup
		end
	end
end

local function configureCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_COLLISION_GROUP)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(ASTRONAUT_COLLISION_GROUP)
	end)
	PhysicsService:CollisionGroupSetCollidable(PLAYER_COLLISION_GROUP, ASTRONAUT_COLLISION_GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(ASTRONAUT_COLLISION_GROUP, "Default", true)

	local function configureCharacter(character: Model)
		setCollisionGroupForModel(character, PLAYER_COLLISION_GROUP)
		character.DescendantAdded:Connect(function(instance)
			if instance:IsA("BasePart") then
				instance.CollisionGroup = PLAYER_COLLISION_GROUP
			end
		end)
	end

	local function configurePlayer(player: Player)
		player.CharacterAdded:Connect(configureCharacter)
		if player.Character then
			configureCharacter(player.Character)
		end
	end

	Players.PlayerAdded:Connect(configurePlayer)
	for _, player in Players:GetPlayers() do
		configurePlayer(player)
	end
end

local function setState(record: AstronautRecord, state: AstronautState)
	record.state = state
	record.model:SetAttribute("AstronautState", state)
end

local function setActivity(record: AstronautRecord, activity: AstronautActivity)
	record.activity = activity
	record.model:SetAttribute("AstronautActivity", activity)
end

local function refreshPromptAvailability(record: AstronautRecord)
	record.prompt.Enabled = record.state == "Stranded"
		and RunState.IsActive()
		and ShieldGenerator.GetLevel() >= record.requiredGeneratorLevel
		and MapGenerationSystem.IsLevelReady(record.requiredGeneratorLevel)
end

local function refreshAllPromptAvailability()
	for _, record in recordsById do
		refreshPromptAvailability(record)
	end
end

local function stopCurrentAnimation(record: AstronautRecord)
	local track = record.currentTrack
	record.currentTrack = nil
	if track then
		pcall(function()
			track:Stop(GameConfig.RESCUE.ANIMATION_FADE_SECONDS)
			track:Destroy()
		end)
	end
end

local function playAnimation(
	record: AstronautRecord,
	animationId: string,
	looped: boolean,
	priority: Enum.AnimationPriority
): AnimationTrack?
	stopCurrentAnimation(record)
	if animationId == "" then
		return nil
	end
	local animator = record.humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = animationId
	local succeeded, result = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()
	if not succeeded then
		warn(string.format("[RescueSystem] Could not load astronaut animation %s", animationId))
		return nil
	end
	local track = result :: AnimationTrack
	track.Looped = looped
	track.Priority = priority
	local played, playMessage = pcall(function()
		track:Play(GameConfig.RESCUE.ANIMATION_FADE_SECONDS)
	end)
	if not played then
		warn(
			string.format(
				"[RescueSystem] Could not play astronaut animation %s: %s",
				animationId,
				tostring(playMessage)
			)
		)
		track:Destroy()
		return nil
	end
	record.currentTrack = track
	return track
end

local function playSound(parent: Instance, soundId: string)
	if soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = GameConfig.RESCUE.SOUND_VOLUME
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, GameConfig.RESCUE.SOUND_CLEANUP_SECONDS)
end

local function sendFeedback(player: Player, code: number, message: string)
	if player.Parent ~= Players then
		return
	end
	Packets.RescueFeedback.sendTo({
		code = code,
		message = message,
	}, player)
end

local function sendPartyFeedback(code: number, messageFor: (Player) -> string)
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			sendFeedback(player, code, messageFor(player))
		end
	end
end

local function zeroVelocities(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
			local canSetOwnership = descendant:CanSetNetworkOwnership()
			if canSetOwnership then
				descendant:SetNetworkOwner(nil)
			end
		end
	end
end

local function beginModelCarry(record: AstronautRecord): boolean
	if record.carryPartStates ~= nil then
		return true
	end
	local states: { [BasePart]: CarryPartState } = {}
	local partCount = 0
	for _, descendant in record.model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local originalAnchored = if descendant == record.root
				then record.root:GetAttribute("OriginalAnchored")
				else nil
			local originalCanCollide = if descendant == record.root
				then record.root:GetAttribute("OriginalCanCollide")
				else nil
			local originalCanTouch = if descendant == record.root
				then record.root:GetAttribute("OriginalCanTouch")
				else nil
			states[descendant] = {
				anchored = if type(originalAnchored) == "boolean" then originalAnchored else descendant.Anchored,
				canCollide = if type(originalCanCollide) == "boolean"
					then originalCanCollide
					else descendant.CanCollide,
				canTouch = if type(originalCanTouch) == "boolean" then originalCanTouch else descendant.CanTouch,
			}
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			partCount += 1
		end
	end
	if partCount == 0 then
		return false
	end
	record.carryPartStates = states
	record.model:SetAttribute("RigidCarryActive", true)
	zeroVelocities(record.model)
	return true
end

local function finishModelCarry(
	record: AstronautRecord,
	keepRootAnchored: boolean,
	restoreCollisionState: boolean
): boolean
	local states = record.carryPartStates
	if states == nil then
		record.model:SetAttribute("RigidCarryActive", false)
		return true
	end
	for part, state in states do
		if part.Parent ~= nil and part ~= record.root then
			if restoreCollisionState then
				part.CanCollide = state.canCollide
				part.CanTouch = state.canTouch
			end
			part.Anchored = state.anchored
		end
	end
	local rootState = states[record.root]
	if record.root.Parent ~= nil and rootState ~= nil then
		if restoreCollisionState then
			record.root.CanCollide = rootState.canCollide
			record.root.CanTouch = rootState.canTouch
		end
		record.root.Anchored = if keepRootAnchored then true else rootState.anchored
	end
	record.carryPartStates = nil
	record.model:SetAttribute("RigidCarryActive", false)
	return true
end

local function showFeedbackEffects(record: AstronautRecord, soundId: string, speechText: string)
	playSound(record.root, soundId)
	local existingSpeech = record.model:FindFirstChild("RescueSpeech")
	if existingSpeech then
		existingSpeech:Destroy()
	end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "RescueSparkles"
	emitter.Texture = GameConfig.RESCUE.PARTICLE_TEXTURE_ID
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(GameConfig.RESCUE.PARTICLE_LIFETIME_SECONDS)
	emitter.Speed = NumberRange.new(GameConfig.RESCUE.PARTICLE_SPEED_MIN, GameConfig.RESCUE.PARTICLE_SPEED_MAX)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = record.root
	emitter:Emit(GameConfig.RESCUE.PARTICLE_EMIT_COUNT)
	Debris:AddItem(
		emitter,
		GameConfig.RESCUE.PARTICLE_LIFETIME_SECONDS + GameConfig.RESCUE.EFFECT_CLEANUP_PADDING_SECONDS
	)

	local speech = Instance.new("BillboardGui")
	speech.Name = "RescueSpeech"
	speech.Adornee = record.head
	speech.AlwaysOnTop = true
	speech.LightInfluence = 0
	speech.MaxDistance = GameConfig.RESCUE.SPEECH_MAX_DISTANCE
	speech.StudsOffsetWorldSpace = GameConfig.RESCUE.SPEECH_OFFSET
	speech.Size = GameConfig.RESCUE.SPEECH_SIZE
	speech.Parent = record.model

	local label = Instance.new("TextLabel")
	label.Name = "Message"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 29, 40)
	label.BackgroundTransparency = 0.08
	label.Text = speechText
	label.TextColor3 = Color3.fromRGB(245, 248, 252)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = speech

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = label
	Debris:AddItem(speech, GameConfig.RESCUE.SPEECH_DURATION_SECONDS)
end

local function makeInvulnerable(record: AstronautRecord)
	record.model:SetAttribute("Invulnerable", true)
	record.humanoid.BreakJointsOnDeath = false
	record.humanoid.MaxHealth = GameConfig.RESCUE.INVULNERABLE_HEALTH
	record.humanoid.Health = record.humanoid.MaxHealth
	record.humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	local forceField = record.model:FindFirstChildOfClass("ForceField")
	if not forceField then
		local createdForceField = Instance.new("ForceField")
		createdForceField.Visible = false
		createdForceField.Parent = record.model
	end
	if not record.healthConnection then
		record.healthConnection = record.humanoid.HealthChanged:Connect(function(health)
			if health < record.humanoid.MaxHealth then
				record.humanoid.Health = record.humanoid.MaxHealth
			end
		end)
	end
end

local function notifyShieldOffline(record: AstronautRecord, player: Player?)
	if
		not player
		or player.Parent ~= Players
		or ShieldGenerator.IsActive()
		or not ShieldGenerator.IsPositionInsideShieldBounds(record.root.Position)
	then
		return
	end
	local now = os.clock()
	if now - record.lastWarningAt < GameConfig.RESCUE.INACTIVE_WARNING_COOLDOWN_SECONDS then
		return
	end
	record.lastWarningAt = now
	sendFeedback(player, RescueFeedbackCode.ShieldOffline, GameConfig.RESCUE.MESSAGE_SHIELD_OFFLINE)
end

local registerCarryable: (AstronautRecord) -> boolean

local function handleStored(record: AstronautRecord, player: Player): boolean
	if record.state ~= "Ragdolled" then
		return false
	end
	local wasDragged = record.root:GetAttribute("State") == "Dragged"
	local previousParent = record.model.Parent
	local succeeded, message = xpcall(function()
		if not beginModelCarry(record) then
			error(string.format("Astronaut %s could not enter its rigid stored state", record.id))
		end
		record.root.Anchored = true
		zeroVelocities(record.model)
		record.model.Parent = getStoredFolder()
	end, debug.traceback)
	if not succeeded then
		record.model.Parent = previousParent
		if not wasDragged then
			finishModelCarry(record, false, true)
		end
		warn(string.format("[RescueSystem] Failed to park stored astronaut %s:\n%s", record.id, tostring(message)))
		return false
	end
	record.lastReleasedBy = nil
	record.recoveryRevision += 1
	stopCurrentAnimation(record)
	setActivity(record, "Idle")
	setState(record, "Stored")
	task.defer(sendFeedback, player, RescueFeedbackCode.Stored, GameConfig.RESCUE.MESSAGE_STORED)
	return true
end

local function handleReleased(record: AstronautRecord, player: Player)
	if record.state ~= "Ragdolled" then
		return
	end
	finishModelCarry(record, true, true)
	zeroVelocities(record.model)
	record.lastReleasedBy = player
	notifyShieldOffline(record, player)
end

registerCarryable = function(record: AstronautRecord): boolean
	if record.state ~= "Ragdolled" or not record.model:IsDescendantOf(Workspace) then
		return false
	end
	if not CollectionService:HasTag(record.model, CARRYABLE_ASTRONAUT_TAG) then
		CollectionService:AddTag(record.model, CARRYABLE_ASTRONAUT_TAG)
	end
	local storedItem: StoredItem = {
		kind = "Astronaut",
		astronautId = record.id,
	}
	return WorldItemSystem.RegisterExternalItem({
		root = record.model,
		handle = record.root,
		storedItem = storedItem,
		onDragStarted = function(_player)
			return beginModelCarry(record)
		end,
		onStored = function(player)
			return handleStored(record, player)
		end,
		onReleased = function(player)
			handleReleased(record, player)
		end,
		expires = false,
		countsTowardGlobalCap = false,
		clearanceRadius = GameConfig.RESCUE.DRAG_CLEARANCE_RADIUS,
		moveWholeModel = true,
	})
end

local function ensureCarryableRegistration(record: AstronautRecord): boolean
	if CollectionService:HasTag(record.root, "WorldItem") and record.root:GetAttribute("State") == "World" then
		return true
	end
	if registerCarryable(record) then
		return true
	end
	if record.registrationRetrying then
		return false
	end
	record.registrationRetrying = true
	task.spawn(function()
		while record.state == "Ragdolled" and record.model:IsDescendantOf(Workspace) do
			task.wait(GameConfig.RESCUE.DELIVERY_SCAN_INTERVAL_SECONDS)
			if
				(CollectionService:HasTag(record.root, "WorldItem") and record.root:GetAttribute("State") == "World")
				or registerCarryable(record)
			then
				break
			end
		end
		record.registrationRetrying = false
	end)
	return false
end

local function restoreStoredAstronaut(
	item: StoredItem,
	position: Vector3,
	context: SackSystem.RestoreContext,
	player: Player?
): BasePart?
	if item.kind ~= "Astronaut" then
		return nil
	end
	local record = recordsById[item.astronautId]
	if not record or record.state ~= "Stored" or record.model.Parent ~= getStoredFolder() then
		return nil
	end

	local offset = position - record.root.Position
	if context == "Drop" then
		if player == nil then
			return nil
		end
		local resolved = WorldItemSystem.ResolveModelDropOffset(player, record.model)
		if resolved == nil then
			return nil
		end
		offset = resolved
	elseif context == "Feed" then
		-- Astronauts aren't fuel.
		return nil
	end
	record.model:TranslateBy(offset)
	record.model.Parent = getAstronautFolder()
	zeroVelocities(record.model)
	if not finishModelCarry(record, false, true) then
		setState(record, "Stored")
		record.model.Parent = getStoredFolder()
		return nil
	end
	zeroVelocities(record.model)
	setCollisionGroupForModel(record.model, ASTRONAUT_COLLISION_GROUP)
	setActivity(record, "Idle")
	setState(record, "Ragdolled")
	record.lastReleasedBy = player
	if not registerCarryable(record) then
		if not beginModelCarry(record) then
			warn(string.format("[RescueSystem] Could not preserve stored pose for %s", record.id))
		end
		setState(record, "Stored")
		record.model.Parent = getStoredFolder()
		return nil
	end
	notifyShieldOffline(record, player)
	return record.root
end

local function isLineOfSightClear(player: Player, record: AstronautRecord): boolean
	local playerRoot = getPlayerRoot(player)
	if not playerRoot then
		return false
	end
	local direction = record.root.Position - playerRoot.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = { record.model }
	if player.Character then
		table.insert(filter, player.Character)
	end
	params.FilterDescendantsInstances = filter
	params.IgnoreWater = false
	return Workspace:Raycast(playerRoot.Position, direction, params) == nil
end

local function returnToStranded(record: AstronautRecord)
	stopCurrentAnimation(record)
	record.humanoid.Sit = false
	record.root.Anchored = false
	zeroVelocities(record.model)
	-- Stranded is the rescue gate; the body can already be physically ragdolled.
	assert(RagdollUtility.Apply(record.model), "[RescueSystem] Failed to ragdoll stranded astronaut")
	setActivity(record, "Idle")
	setState(record, "Stranded")
	refreshPromptAvailability(record)
end

function RescueSystem.TryRescue(player: Player, astronautId: string): boolean
	local record = recordsById[astronautId]
	if
		not record
		or record.state ~= "Stranded"
		or not RunState.CanPlayerAct(player)
		or ShieldGenerator.GetLevel() < record.requiredGeneratorLevel
		or not MapGenerationSystem.IsLevelReady(record.requiredGeneratorLevel)
		or not record.model:IsDescendantOf(Workspace)
	then
		return false
	end
	local playerRoot = getPlayerRoot(player)
	if
		not playerRoot
		or (record.root.Position - playerRoot.Position).Magnitude > GameConfig.RESCUE.PROMPT_MAX_DISTANCE + GameConfig.RESCUE.PROMPT_DISTANCE_TOLERANCE
		or not isLineOfSightClear(player, record)
	then
		return false
	end

	setState(record, "Ragdolled")
	record.prompt.Enabled = false
	record.lastReleasedBy = player
	stopCurrentAnimation(record)
	record.humanoid.Sit = false
	record.root.Anchored = false
	zeroVelocities(record.model)
	local ragdollSucceeded, ragdollResult = xpcall(function()
		return RagdollUtility.Apply(record.model)
	end, debug.traceback)
	if not ragdollSucceeded or ragdollResult ~= true then
		warn(string.format("[RescueSystem] Failed to ragdoll astronaut %s: %s", record.id, tostring(ragdollResult)))
		returnToStranded(record)
		return false
	end
	setCollisionGroupForModel(record.model, ASTRONAUT_COLLISION_GROUP)
	if not registerCarryable(record) then
		warn(string.format("[RescueSystem] Failed to register rescued astronaut %s as carryable", record.id))
		returnToStranded(record)
		return false
	end

	task.defer(showFeedbackEffects, record, GameConfig.RESCUE.RESCUE_SOUND_ID, GameConfig.RESCUE.RESCUE_SPEECH_TEXT)
	task.defer(sendFeedback, player, RescueFeedbackCode.Rescued, GameConfig.RESCUE.MESSAGE_RESCUED)
	return true
end

local function rollbackRecovery(record: AstronautRecord, wasRestored: boolean)
	if record.state ~= "Recovering" then
		return
	end
	stopCurrentAnimation(record)
	finishModelCarry(record, false, true)
	record.humanoid.Sit = false
	if wasRestored then
		local succeeded, result = xpcall(function()
			return RagdollUtility.Apply(record.model)
		end, debug.traceback)
		if not succeeded or result ~= true then
			warn(
				string.format("[RescueSystem] Could not re-ragdoll %s during rollback: %s", record.id, tostring(result))
			)
		end
	end
	setActivity(record, "Idle")
	setState(record, "Ragdolled")
	if not ensureCarryableRegistration(record) then
		warn(string.format("[RescueSystem] Failed to restore carryable state for %s", record.id))
	end
	notifyShieldOffline(record, record.lastReleasedBy)
end

local function completeDelivery(record: AstronautRecord)
	if record.state ~= "Recovering" or deliveredCount >= GameConfig.RESCUE.MAX_DELIVERED then
		return
	end
	finishModelCarry(record, false, false)
	deliveredCount += 1
	Workspace:SetAttribute("RescuedAstronautCount", deliveredCount)
	if record.model:GetAttribute(GameConfig.RESCUE.TUTORIAL_ATTRIBUTE_NAME) == true then
		Workspace:SetAttribute(GameConfig.RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME, true)
	end
	setState(record, "Delivered")
	setActivity(record, "Idle")
	record.humanoid.Sit = false
	record.humanoid.AutoRotate = true
	record.humanoid.WalkSpeed = GameConfig.RESCUE.WALK_SPEED
	record.root.Anchored = false
	zeroVelocities(record.model)
	record.lastWalkFinishedAt = os.clock()
	record.nextWalkAt = record.lastWalkFinishedAt
		+ random:NextNumber(GameConfig.RESCUE.PATROL_IDLE_MIN_SECONDS, GameConfig.RESCUE.PATROL_IDLE_MAX_SECONDS)
	CollectionService:RemoveTag(record.model, CARRYABLE_ASTRONAUT_TAG)
	CollectionService:AddTag(record.model, RESCUED_ASTRONAUT_TAG)
	makeInvulnerable(record)
	playAnimation(record, GameConfig.RESCUE.IDLE_ANIMATION_ID, true, Enum.AnimationPriority.Idle)
	RunCurrencySystem.AwardParty(GameConfig.RESCUE.REWARD_STARDUST)
	delivered:Fire()
	task.defer(showFeedbackEffects, record, GameConfig.RESCUE.DELIVERY_SOUND_ID, GameConfig.RESCUE.SPEECH_TEXT)
	-- Each player sees their own share: shop passes scale it.
	task.defer(sendPartyFeedback, RescueFeedbackCode.Delivered, function(player: Player): string
		return string.format(
			GameConfig.RESCUE.MESSAGE_DELIVERED,
			RunCurrencySystem.GetPartyShare(player, GameConfig.RESCUE.REWARD_STARDUST)
		)
	end)
end

local function beginDelivery(record: AstronautRecord): boolean
	if
		record.state ~= "Ragdolled"
		or not RunState.IsActive()
		or not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
		or deliveredCount >= GameConfig.RESCUE.MAX_DELIVERED
	then
		return false
	end
	if not finishModelCarry(record, false, true) or not WorldItemSystem.UnregisterExternalItem(record.root) then
		return false
	end

	record.recoveryRevision += 1
	local revision = record.recoveryRevision
	setState(record, "Recovering")
	setActivity(record, "Idle")
	task.spawn(function()
		local wasRestored = false
		local failure: string? = nil
		local succeeded = xpcall(function()
			task.wait(GameConfig.RESCUE.DELIVERY_CONFIRM_SECONDS)
			if
				(record.state :: AstronautState) ~= "Recovering"
				or record.recoveryRevision ~= revision
				or not RunState.IsActive()
				or not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
			then
				rollbackRecovery(record, false)
				return
			end

			if not beginModelCarry(record) then
				rollbackRecovery(record, false)
				return
			end
			zeroVelocities(record.model)
			if not RagdollUtility.Restore(record.model) then
				warn(string.format("[RescueSystem] Could not restore astronaut %s from ragdoll", record.id))
				rollbackRecovery(record, true)
				return
			end
			wasRestored = true
			finishModelCarry(record, false, false)
			zeroVelocities(record.model)
			record.humanoid.Sit = false
			record.humanoid.AutoRotate = true
			makeInvulnerable(record)
			if GameConfig.RESCUE.RECOVERY_ANIMATION_ID ~= "" then
				playAnimation(record, GameConfig.RESCUE.RECOVERY_ANIMATION_ID, false, Enum.AnimationPriority.Action)
			else
				record.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end

			task.wait(GameConfig.RESCUE.RECOVERY_SECONDS)
			if
				(record.state :: AstronautState) ~= "Recovering"
				or record.recoveryRevision ~= revision
				or not RunState.IsActive()
				or not ShieldGenerator.IsPositionInsideActiveShield(record.root.Position)
			then
				rollbackRecovery(record, true)
				return
			end
			completeDelivery(record)
		end, function(message)
			failure = debug.traceback(tostring(message), 2)
			return message
		end)
		if not succeeded then
			warn(string.format("[RescueSystem] Recovery failed for %s:\n%s", record.id, failure or "Unknown error"))
			if (record.state :: AstronautState) == "Recovering" and record.recoveryRevision == revision then
				rollbackRecovery(record, wasRestored)
			end
		end
	end)
	return true
end

function RescueSystem.TryBeginDelivery(astronautId: string): boolean
	local record = recordsById[astronautId]
	return record ~= nil and beginDelivery(record)
end

local function getGroundAt(position: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = { getAstronautFolder() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(filter, player.Character)
		end
	end
	params.FilterDescendantsInstances = filter
	params.IgnoreWater = false
	local origin = position + Vector3.new(0, GameConfig.RESCUE.PATH_GROUND_RAY_HEIGHT, 0)
	local direction = Vector3.new(0, -GameConfig.RESCUE.PATH_GROUND_RAY_DEPTH, 0)
	local result = Workspace:Raycast(origin, direction, params)
	return if result then result.Position else nil
end

local function getPatrolDestination(record: AstronautRecord): Vector3?
	local center = ShieldGenerator.GetShieldCenter()
	local availableRadius = math.max(0, ShieldGenerator.GetShieldRadius() - GameConfig.RESCUE.PATROL_EDGE_MARGIN)
	for _ = 1, GameConfig.RESCUE.PATROL_DESTINATION_ATTEMPTS do
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = math.sqrt(random:NextNumber()) * availableRadius
		local candidate = center + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		local ground = getGroundAt(candidate)
		if
			ground
			and (ground - record.root.Position).Magnitude >= GameConfig.RESCUE.PATROL_MIN_TRAVEL_DISTANCE
			and ShieldGenerator.IsPositionInsideShieldBounds(ground)
		then
			return ground
		end
	end
	return nil
end

local function canContinueWalking(record: AstronautRecord, revision: number): boolean
	return record.walking
		and record.walkRevision == revision
		and record.state == "Delivered"
		and record.model:IsDescendantOf(Workspace)
		and RunState.IsActive()
		and ShieldGenerator.IsActive()
end

local function followPath(record: AstronautRecord, path: Path, revision: number): boolean
	local blockedAt = math.huge
	local blockedConnection = path.Blocked:Connect(function(index)
		blockedAt = math.min(blockedAt, index)
	end)
	local moveConnection: RBXScriptConnection? = nil
	local pathSucceeded = false
	local succeeded, message = xpcall(function()
		local reachedPathEnd = true
		for index, waypoint in path:GetWaypoints() do
			if not canContinueWalking(record, revision) or blockedAt <= index then
				reachedPathEnd = false
				break
			end
			if waypoint.Action == Enum.PathWaypointAction.Jump then
				record.humanoid.Jump = true
			end

			local finished = false
			local reached = false
			moveConnection = record.humanoid.MoveToFinished:Connect(function(didReach)
				reached = didReach
				finished = true
			end)
			record.humanoid:MoveTo(waypoint.Position)
			local deadline = os.clock() + GameConfig.RESCUE.PATROL_WAYPOINT_TIMEOUT_SECONDS
			while not finished and os.clock() < deadline and canContinueWalking(record, revision) do
				task.wait(GameConfig.RESCUE.PATROL_STEP_POLL_SECONDS)
			end
			if moveConnection then
				moveConnection:Disconnect()
				moveConnection = nil
			end
			if not finished or not reached then
				reachedPathEnd = false
				break
			end
		end
		pathSucceeded = reachedPathEnd and canContinueWalking(record, revision)
	end, debug.traceback)
	if moveConnection then
		moveConnection:Disconnect()
	end
	blockedConnection:Disconnect()
	if not succeeded then
		warn(string.format("[RescueSystem] Path following failed for %s:\n%s", record.id, tostring(message)))
	end
	return succeeded and pathSucceeded
end

local function finishWalker(record: AstronautRecord)
	if not record.walking then
		return
	end
	record.walking = false
	activeWalkerCount = math.max(0, activeWalkerCount - 1)
	record.lastWalkFinishedAt = os.clock()
	record.nextWalkAt = record.lastWalkFinishedAt
		+ random:NextNumber(GameConfig.RESCUE.PATROL_IDLE_MIN_SECONDS, GameConfig.RESCUE.PATROL_IDLE_MAX_SECONDS)
	if record.state == "Delivered" then
		record.humanoid:MoveTo(record.root.Position)
		setActivity(record, "Idle")
		playAnimation(record, GameConfig.RESCUE.IDLE_ANIMATION_ID, true, Enum.AnimationPriority.Idle)
	end
end

local function runWalk(record: AstronautRecord, revision: number)
	local reachedDestination = false
	for _ = 1, GameConfig.RESCUE.PATROL_PATH_RETRIES do
		if not canContinueWalking(record, revision) then
			break
		end
		local destination = getPatrolDestination(record)
		if not destination then
			continue
		end
		local path = PathfindingService:CreatePath({
			AgentRadius = GameConfig.RESCUE.PATH_AGENT_RADIUS,
			AgentHeight = GameConfig.RESCUE.PATH_AGENT_HEIGHT,
			AgentCanJump = GameConfig.RESCUE.PATH_AGENT_CAN_JUMP,
			AgentJumpHeight = GameConfig.RESCUE.PATH_AGENT_JUMP_HEIGHT,
			AgentMaxSlope = GameConfig.RESCUE.PATH_AGENT_MAX_SLOPE,
		})
		local computed = pcall(function()
			path:ComputeAsync(record.root.Position, destination)
		end)
		if computed and path.Status == Enum.PathStatus.Success and followPath(record, path, revision) then
			reachedDestination = true
			break
		end
	end
	if not reachedDestination and canContinueWalking(record, revision) then
		record.humanoid:MoveTo(record.root.Position)
	end
end

local function beginWalk(record: AstronautRecord)
	if record.walking or record.state ~= "Delivered" then
		return
	end
	record.walking = true
	record.walkRevision += 1
	local revision = record.walkRevision
	activeWalkerCount += 1
	setActivity(record, "Walking")
	playAnimation(record, GameConfig.RESCUE.WALK_ANIMATION_ID, true, Enum.AnimationPriority.Movement)
	task.spawn(function()
		local succeeded, message = xpcall(function()
			runWalk(record, revision)
		end, debug.traceback)
		if not succeeded then
			warn(string.format("[RescueSystem] Patrol failed for %s:\n%s", record.id, tostring(message)))
		end
		finishWalker(record)
	end)
end

local function stopAllWalkers()
	for _, record in recordsById do
		if record.walking then
			record.walkRevision += 1
			finishWalker(record)
		elseif record.state == "Delivered" and record.activity ~= "Idle" then
			setActivity(record, "Idle")
			playAnimation(record, GameConfig.RESCUE.IDLE_ANIMATION_ID, true, Enum.AnimationPriority.Idle)
		end
	end
end

local function getNextWalker(): AstronautRecord?
	local now = os.clock()
	local selected: AstronautRecord? = nil
	for _, record in recordsById do
		if
			record.state == "Delivered"
			and not record.walking
			and record.activity == "Idle"
			and record.nextWalkAt <= now
			and (
				not selected
				or record.lastWalkFinishedAt < selected.lastWalkFinishedAt
				or (record.lastWalkFinishedAt == selected.lastWalkFinishedAt and record.id < selected.id)
			)
		then
			selected = record
		end
	end
	return selected
end

local function scanForDeliveries()
	if not RunState.IsActive() or not ShieldGenerator.IsActive() then
		return
	end
	for _, record in recordsById do
		if record.state == "Ragdolled" and ShieldGenerator.IsPositionInsideActiveShield(record.root.Position) then
			beginDelivery(record)
		end
	end
end

local function validateConfig()
	if
		GameConfig.RESCUE.SPAWN_COUNT <= 0
		or GameConfig.RESCUE.PROMPT_MAX_DISTANCE <= 0
		or GameConfig.RESCUE.DELIVERY_SCAN_INTERVAL_SECONDS <= 0
		or GameConfig.RESCUE.DELIVERY_CONFIRM_SECONDS < 0
		or GameConfig.RESCUE.RECOVERY_SECONDS < 0
		or GameConfig.RESCUE.REWARD_STARDUST <= 0
		or GameConfig.RESCUE.MAX_DELIVERED ~= GameConfig.RESCUE.SPAWN_COUNT
		or GameConfig.RESCUE.PATROL_MAX_CONCURRENT <= 0
		or GameConfig.RESCUE.PATROL_MAX_CONCURRENT > GameConfig.RESCUE.MAX_DELIVERED
		or GameConfig.RESCUE.WALK_SPEED <= 0
	then
		error("[RescueSystem] Rescue configuration is invalid", 2)
	end
end

local function getMarkerGround(marker: BasePart, markerFolder: Folder): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { markerFolder }
	params.IgnoreWater = false
	-- POI sockets sit above their intended floor, including inside roofs and vehicles.
	local origin = if type(marker:GetAttribute("POIInstanceId")) == "string"
		then marker.Position
		else marker.Position + Vector3.new(0, GameConfig.RESCUE.PATH_GROUND_RAY_HEIGHT, 0)
	local direction = Vector3.new(0, -GameConfig.RESCUE.PATH_GROUND_RAY_DEPTH, 0)
	local result = Workspace:Raycast(origin, direction, params)
	if not result then
		error(string.format("[RescueSystem] No ground found below %s", marker:GetFullName()), 3)
	end
	return result.Position
end

local function spawnAstronaut(template: Model, marker: BasePart, markerFolder: Folder, tutorial: boolean)
	local astronautId = marker:GetAttribute("AstronautId")
	local variant = marker:GetAttribute("Variant")
	local requiredLevel = marker:GetAttribute("RequiredGeneratorLevel")
	local spawnWeight = marker:GetAttribute("SpawnWeight")
	if
		type(astronautId) ~= "string"
		or astronautId == ""
		or type(variant) ~= "string"
		or variant == ""
		or type(requiredLevel) ~= "number"
		or requiredLevel % 1 ~= 0
		or requiredLevel < 1
		or requiredLevel > MAX_GENERATOR_LEVEL
		or type(spawnWeight) ~= "number"
		or spawnWeight <= 0
	then
		error(string.format("[RescueSystem] Invalid attributes on %s", marker:GetFullName()), 3)
	end
	if recordsById[astronautId] then
		error(string.format("[RescueSystem] Duplicate AstronautId %s", astronautId), 3)
	end

	local model = AstronautFactory.PrepareClone(template, astronautId, variant)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild(GameConfig.RESCUE.INTERACTION_ROOT_NAME)
	local head = model:FindFirstChild("Head")
	if not humanoid or not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then
		error(string.format("[RescueSystem] Generated astronaut %s is missing R15 parts", astronautId), 3)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RescuePrompt"
	prompt.ActionText = GameConfig.RESCUE.PROMPT_ACTION_TEXT
	prompt.ObjectText = GameConfig.RESCUE.PROMPT_OBJECT_TEXT
	prompt.HoldDuration = GameConfig.RESCUE.PROMPT_HOLD_DURATION_SECONDS
	prompt.MaxActivationDistance = GameConfig.RESCUE.PROMPT_MAX_DISTANCE
	prompt.RequiresLineOfSight = GameConfig.RESCUE.PROMPT_REQUIRES_LINE_OF_SIGHT
	prompt.Parent = root

	local record: AstronautRecord = {
		id = astronautId,
		variant = variant,
		requiredGeneratorLevel = requiredLevel,
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		prompt = prompt,
		state = "Stranded",
		activity = "Idle",
		currentTrack = nil,
		healthConnection = nil,
		lastReleasedBy = nil,
		lastWarningAt = -math.huge,
		recoveryRevision = 0,
		registrationRetrying = false,
		walkRevision = 0,
		walking = false,
		nextWalkAt = math.huge,
		lastWalkFinishedAt = 0,
		carryPartStates = nil,
	}
	recordsById[astronautId] = record

	model:SetAttribute("AstronautState", "Stranded")
	model:SetAttribute("AstronautActivity", "Idle")
	model:SetAttribute("RequiredGeneratorLevel", requiredLevel)
	if tutorial then
		-- The Day 1 rescue lesson points at this one from anywhere, so it never streams out.
		model:SetAttribute(GameConfig.RESCUE.TUTORIAL_ATTRIBUTE_NAME, true)
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	end
	model:SetAttribute("SpawnWeight", spawnWeight)
	for _, attributeName in { "POIInstanceId", "SocketName" } do
		local value = marker:GetAttribute(attributeName)
		if type(value) == "string" and value ~= "" then
			model:SetAttribute(attributeName, value)
		end
	end
	makeInvulnerable(record)
	CollectionService:AddTag(model, CARRYABLE_ASTRONAUT_TAG)
	setCollisionGroupForModel(model, ASTRONAUT_COLLISION_GROUP)
	model.DescendantAdded:Connect(function(instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = ASTRONAUT_COLLISION_GROUP
		end
	end)

	local ground = getMarkerGround(marker, markerFolder)
	local position = ground + Vector3.new(0, GameConfig.RESCUE.SPAWN_HEIGHT, 0)
	local look = marker.CFrame.LookVector
	local horizontalLook = Vector3.new(look.X, 0, look.Z)
	if horizontalLook.Magnitude < 0.001 then
		horizontalLook = Vector3.new(0, 0, -1)
	end
	root.Anchored = true
	-- Place every body part before entering Workspace. Ragdolling a newly
	-- parented rig after moving only its root can strand limbs at the template.
	model:PivotTo(CFrame.lookAt(position, position + horizontalLook.Unit) * root.PivotOffset)
	model.Parent = getAstronautFolder()
	zeroVelocities(model)
	humanoid.WalkSpeed = GameConfig.RESCUE.WALK_SPEED
	returnToStranded(record)

	prompt.Triggered:Connect(function(player)
		RescueSystem.TryRescue(player, astronautId)
	end)
	refreshPromptAvailability(record)
	if tutorial then
		Workspace:SetAttribute(GameConfig.RESCUE.TUTORIAL_ID_ATTRIBUTE_NAME, astronautId)
	end
end

-- The Day 1 rescue lesson's astronaut: the tutorial level's marker nearest the camp, ties
-- broken by name so every server picks the same one.
local function findTutorialMarker(markers: { BasePart }): BasePart?
	local center = ShieldGenerator.GetShieldCenter()
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, marker in markers do
		local distance = Vector2.new(marker.Position.X - center.X, marker.Position.Z - center.Z).Magnitude
		if distance < bestDistance or (distance == bestDistance and best ~= nil and marker.Name < best.Name) then
			best, bestDistance = marker, distance
		end
	end
	return best
end

local function registerAstronautSpawns()
	local gameMap = Workspace:FindFirstChild(GAME_MAP_NAME)
	if not gameMap then
		error("[RescueSystem] Missing Workspace.GameMap", 2)
	end
	local markerFolder = expectFolder(gameMap, SPAWN_FOLDER_NAME)
	local markers: { BasePart } = {}
	local markersByLevel: { [number]: { BasePart } } = {}
	for _, child in markerFolder:GetChildren() do
		if child:IsA("BasePart") and CollectionService:HasTag(child, ASTRONAUT_SPAWN_TAG) then
			table.insert(markers, child)
			local requiredLevel = child:GetAttribute("RequiredGeneratorLevel")
			if
				type(requiredLevel) ~= "number"
				or requiredLevel % 1 ~= 0
				or requiredLevel < 1
				or requiredLevel > MAX_GENERATOR_LEVEL
			then
				error(string.format("[RescueSystem] Invalid reveal level on %s", child:GetFullName()), 2)
			end
			local levelMarkers = markersByLevel[requiredLevel]
			if levelMarkers == nil then
				levelMarkers = {}
				markersByLevel[requiredLevel] = levelMarkers
			end
			table.insert(levelMarkers, child)
		end
	end
	table.sort(markers, function(a, b)
		return a.Name < b.Name
	end)
	if #markers ~= GameConfig.RESCUE.SPAWN_COUNT then
		error(
			string.format(
				"[RescueSystem] Expected %d tagged astronaut markers, found %d",
				GameConfig.RESCUE.SPAWN_COUNT,
				#markers
			),
			2
		)
	end

	local template = AstronautFactory.EnsureTemplate()
	MapGenerationSystem.RegisterLevelContentPublisher("RescuePlacement", function(revealLevel)
		local levelMarkers = markersByLevel[revealLevel]
		if levelMarkers ~= nil then
			local tutorialMarker = if revealLevel == GameConfig.RESCUE.TUTORIAL_REQUIRED_GENERATOR_LEVEL
				then findTutorialMarker(levelMarkers)
				else nil
			for _, marker in levelMarkers do
				spawnAstronaut(template, marker, markerFolder, marker == tutorialMarker)
			end
		end
	end)
end

function RescueSystem.OnDelivered(callback: () -> ()): RBXScriptConnection
	return delivered.Event:Connect(callback)
end

function RescueSystem.GetDeliveredCount(): number
	return deliveredCount
end

function RescueSystem.GetActiveWalkerCount(): number
	return activeWalkerCount
end

function RescueSystem.GetAstronautModel(astronautId: string): Model?
	local record = recordsById[astronautId]
	return if record then record.model else nil
end

-- Where every astronaut who can be rescued right now is waiting (the Scanner): still Stranded,
-- and at a site the generator level has opened.
function RescueSystem.GetStrandedPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, record in recordsById do
		if
			record.state == "Stranded"
			and record.model:IsDescendantOf(Workspace)
			and ShieldGenerator.GetLevel() >= record.requiredGeneratorLevel
			and MapGenerationSystem.IsLevelReady(record.requiredGeneratorLevel)
		then
			table.insert(positions, record.root.Position)
		end
	end
	return positions
end

function RescueSystem.GetAstronautState(astronautId: string): AstronautState?
	local record = recordsById[astronautId]
	return if record then record.state else nil
end

function RescueSystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	configureCollisionGroups()
	getAstronautFolder()
	getStoredFolder()
	deliveredCount = 0
	activeWalkerCount = 0
	Workspace:SetAttribute("RescuedAstronautCount", 0)
	Workspace:SetAttribute(GameConfig.RESCUE.TUTORIAL_ID_ATTRIBUTE_NAME, nil)
	Workspace:SetAttribute(GameConfig.RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME, nil)
	registerAstronautSpawns()
	if not SackSystem.RegisterRestorer("Astronaut", restoreStoredAstronaut) then
		error("[RescueSystem] Astronaut sack restorer was already registered", 2)
	end
	RunState.OnStateChanged(function(state)
		if state ~= "Active" then
			stopAllWalkers()
		end
		refreshAllPromptAvailability()
	end)
	ShieldGenerator.OnLevelChanged(function(_level)
		refreshAllPromptAvailability()
	end)
	MapGenerationSystem.OnLevelReady(function(_level)
		refreshAllPromptAvailability()
	end)
end

function RescueSystem.Start()
	task.spawn(function()
		while true do
			task.wait(GameConfig.RESCUE.DELIVERY_SCAN_INTERVAL_SECONDS)
			scanForDeliveries()
		end
	end)

	while true do
		task.wait(GameConfig.RESCUE.PATROL_SCHEDULER_INTERVAL_SECONDS)
		if not RunState.IsActive() or not ShieldGenerator.IsActive() then
			stopAllWalkers()
			continue
		end
		while activeWalkerCount < GameConfig.RESCUE.PATROL_MAX_CONCURRENT do
			local record = getNextWalker()
			if not record then
				break
			end
			beginWalk(record)
		end
	end
end

return RescueSystem
