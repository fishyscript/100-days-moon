--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local PlayerMovementRules = require(ReplicatedStorage.Shared.Modules.PlayerMovementRules)

type AnimationSlot = PlayerAnimationConfig.AnimationSlot

type RuntimeConfig = {
	ANIMATE_WAIT_SECONDS: number,
	FADE_SECONDS: number,
	ACTION_FADE_SECONDS: number,
	CROUCH_MOVEMENT_THRESHOLD: number,
	IDLE_RECOVERY_CHECK_INTERVAL_SECONDS: number,
	IDLE_RECOVERY_GRACE_SECONDS: number,
	IDLE_MOVEMENT_THRESHOLD: number,
	IDLE_HORIZONTAL_SPEED_THRESHOLD: number,
	IDLE_RECOVERY_RETRY_SECONDS: number,
	DAMAGE_COOLDOWN_SECONDS: number,
}

type StandardBinding = {
	slot: AnimationSlot,
	path: { string },
}

type CharacterState = {
	character: Model,
	humanoid: Humanoid,
	animator: Animator,
	root: BasePart?,
	animateScript: LocalScript?,
	connections: { RBXScriptConnection },
	tracks: { [AnimationSlot]: AnimationTrack },
	runAnimation: Animation?,
	-- Animate children this controller unparented; tracks Animate loaded from them are still its own.
	retiredAnimations: { [Animation]: true },
	-- Per Animate set (its StringValue), the one Animation used for each clip ID.
	animationVariants: { [Instance]: { [string]: Animation } },
	activeCrouchSlot: AnimationSlot?,
	stationarySince: number?,
	-- When this stop last looked for a stale walk, and when Animate was last restarted for one.
	lastIdleScanAt: number,
	lastIdleRestartAt: number,
	lastHealth: number,
	lastDamageAt: number,
}

local SETTINGS = (GameConfig :: any).PLAYER_ANIMATIONS :: RuntimeConfig
local localPlayer = Players.LocalPlayer
local IDLE_ANIMATION_ID = PlayerAnimationConfig.Resolve("Idle")
local IDLE_ALT_ANIMATION_ID = PlayerAnimationConfig.Resolve("IdleAlt")
local WALK_ANIMATION_ID = PlayerAnimationConfig.Resolve("Walk")
local RUN_ANIMATION_ID = PlayerAnimationConfig.Resolve("Run")
local SPRINT_ANIMATION_ID = PlayerAnimationConfig.Resolve("Sprint")

local STANDARD_BINDINGS: { StandardBinding } = {
	{ slot = "Idle", path = { "idle", "Animation1" } },
	{ slot = "IdleAlt", path = { "idle", "Animation2" } },
	{ slot = "Walk", path = { "walk", "WalkAnim" } },
	{ slot = "Run", path = { "run", "RunAnim" } },
	{ slot = "Jump", path = { "jump", "JumpAnim" } },
	{ slot = "Fall", path = { "fall", "FallAnim" } },
	{ slot = "Climb", path = { "climb", "ClimbAnim" } },
	{ slot = "Swim", path = { "swim", "Swim" } },
	{ slot = "SwimIdle", path = { "swimidle", "SwimIdle" } },
}

local PlayerAnimationController = {
	Priority = 20,
}

local currentState: CharacterState? = nil
local characterGeneration = 0

local function validateConfig()
	if
		SETTINGS.ANIMATE_WAIT_SECONDS <= 0
		or SETTINGS.FADE_SECONDS < 0
		or SETTINGS.ACTION_FADE_SECONDS < 0
		or SETTINGS.CROUCH_MOVEMENT_THRESHOLD < 0
		or SETTINGS.IDLE_RECOVERY_CHECK_INTERVAL_SECONDS <= 0
		or SETTINGS.IDLE_RECOVERY_GRACE_SECONDS < 0
		or SETTINGS.IDLE_MOVEMENT_THRESHOLD < 0
		or SETTINGS.IDLE_HORIZONTAL_SPEED_THRESHOLD < 0
		or not (SETTINGS.IDLE_RECOVERY_RETRY_SECONDS > 0)
		or SETTINGS.DAMAGE_COOLDOWN_SECONDS < 0
	then
		error("[PlayerAnimationController] Player animation configuration is invalid", 2)
	end
end

local function stopTrack(track: AnimationTrack, fadeSeconds: number)
	pcall(function()
		track:Stop(fadeSeconds)
	end)
end

local function destroyState()
	local state = currentState
	currentState = nil
	if not state then
		return
	end

	for _, connection in state.connections do
		connection:Disconnect()
	end
	for _, track in state.tracks do
		stopTrack(track, 0)
		track:Destroy()
	end
	table.clear(state.connections)
	table.clear(state.tracks)
	table.clear(state.retiredAnimations)
	table.clear(state.animationVariants)
end

local function findAnimation(root: Instance, path: { string }): Animation?
	local current = root
	for _, name in path do
		local child = current:FindFirstChild(name)
		if not child then
			return nil
		end
		current = child
	end
	return if current:IsA("Animation") then current else nil
end

local function isSprinting(): boolean
	return localPlayer:GetAttribute("IsSprinting") == true
end

-- Never edit the AnimationId of an Animation that Animate may be playing. A track whose Animation
-- changes ID can no longer be stopped for anyone else: the owner's Stop never reaches the server,
-- so other players keep seeing it (proved in Studio 2026-11-22; each sprint swap left the run track
-- on, and other players looked like they walked in place). Another Animation with the new ID takes
-- its place instead; stock Animate reloads the set when its children change, and the old tracks
-- still stop. Each set keeps one Animation per clip ID, so sprint toggles swap two instances.
local function replaceAnimation(state: CharacterState, animation: Animation, animationId: string): Animation
	local set = animation.Parent
	if animation.AnimationId == animationId or set == nil then
		return animation
	end
	local variants = state.animationVariants[set]
	if variants == nil then
		variants = {}
		state.animationVariants[set] = variants
	end
	variants[animation.AnimationId] = animation
	local cached: Animation? = variants[animationId]
	local nextAnimation: Animation
	if cached then
		nextAnimation = cached
	else
		nextAnimation = animation:Clone()
		nextAnimation.AnimationId = animationId
		variants[animationId] = nextAnimation
	end
	nextAnimation.Parent = set
	state.retiredAnimations[animation] = true
	state.retiredAnimations[nextAnimation] = nil
	animation.Parent = nil
	return nextAnimation
end

local function applyRunAnimation(state: CharacterState)
	local animation = state.runAnimation
	if not animation or animation.Parent == nil then
		return
	end

	local slot: AnimationSlot = if isSprinting() then "Sprint" else "Run"
	local animationId = PlayerAnimationConfig.Resolve(slot)
	if animationId then
		state.runAnimation = replaceAnimation(state, animation, animationId)
	end
end

local function applyStandardAnimations(state: CharacterState, animateRoot: Instance)
	local missingPaths = {}
	for _, binding in STANDARD_BINDINGS do
		local animation = findAnimation(animateRoot, binding.path)
		if not animation then
			table.insert(missingPaths, table.concat(binding.path, "."))
			continue
		end

		local animationId = PlayerAnimationConfig.Resolve(binding.slot)
		if animationId then
			animation = replaceAnimation(state, animation, animationId)
		end
		if binding.slot == "Run" then
			state.runAnimation = animation
		end
	end

	applyRunAnimation(state)
	if #missingPaths > 0 then
		warn(
			`[PlayerAnimationController] Animate is missing {table.concat(missingPaths, ", ")}; those slots keep their authored behavior`
		)
	end
end

local function loadTrack(
	state: CharacterState,
	slot: AnimationSlot,
	priority: Enum.AnimationPriority,
	looped: boolean
): AnimationTrack?
	local existing = state.tracks[slot]
	if existing then
		return existing
	end

	local animationId = PlayerAnimationConfig.Resolve(slot)
	if not animationId then
		return nil
	end

	local animation = Instance.new("Animation")
	animation.Name = `{slot}Animation`
	animation.AnimationId = animationId
	local succeeded, result = pcall(function(): AnimationTrack
		return state.animator:LoadAnimation(animation)
	end)
	animation:Destroy()
	if not succeeded then
		warn(`[PlayerAnimationController] Could not load {slot} animation {animationId}: {result}`)
		return nil
	end

	local track = result :: AnimationTrack
	track.Priority = priority
	track.Looped = looped
	state.tracks[slot] = track
	return track
end

local function playOneShot(slot: AnimationSlot, priority: Enum.AnimationPriority): boolean
	local state = currentState
	if not state or state.character ~= localPlayer.Character or state.humanoid.Health <= 0 then
		return false
	end

	local track = loadTrack(state, slot, priority, false)
	if not track then
		return false
	end
	if track.IsPlaying then
		stopTrack(track, 0)
	end

	local succeeded, message = pcall(function()
		track:Play(SETTINGS.ACTION_FADE_SECONDS)
	end)
	if not succeeded then
		warn(`[PlayerAnimationController] Could not play {slot} animation: {message}`)
	end
	return succeeded
end

local function isCrouching(state: CharacterState): boolean
	return localPlayer:GetAttribute("IsCrouching") == true or state.character:GetAttribute("IsCrouching") == true
end

local function isControllerOwnedTrack(state: CharacterState, track: AnimationTrack): boolean
	for _, ownedTrack in state.tracks do
		if ownedTrack == track then
			return true
		end
	end
	return false
end

local function isConfiguredMovementTrack(state: CharacterState, track: AnimationTrack): boolean
	if isControllerOwnedTrack(state, track) then
		return false
	end
	local animation = track.Animation
	if animation == nil then
		return false
	end

	local animationId = animation.AnimationId
	return PlayerMovementRules.IsMovementAnimationId(
		animationId,
		WALK_ANIMATION_ID,
		RUN_ANIMATION_ID,
		SPRINT_ANIMATION_ID
	) or PlayerMovementRules.IsMovementAnimationId(
		animationId,
		PlayerAnimationConfig.Defaults["Walk"],
		PlayerAnimationConfig.Defaults["Run"],
		nil
	)
end

local function isConfiguredIdleTrack(state: CharacterState, track: AnimationTrack): boolean
	if isControllerOwnedTrack(state, track) then
		return false
	end
	local animation = track.Animation
	if animation == nil then
		return false
	end

	local animationId = animation.AnimationId
	return PlayerMovementRules.IsAnimationIdOneOf(animationId, IDLE_ANIMATION_ID, IDLE_ALT_ANIMATION_ID, nil)
		or PlayerMovementRules.IsAnimationIdOneOf(
			animationId,
			PlayerAnimationConfig.Defaults["Idle"],
			PlayerAnimationConfig.Defaults["IdleAlt"],
			nil
		)
end

-- A track stock Animate loaded: from one of its children, or from one replaceAnimation retired.
-- A restarted Animate forgets these, so any left playing would never stop (a tool pose included).
local function isAnimateTrack(state: CharacterState, track: AnimationTrack): boolean
	local animation: Animation? = track.Animation
	local animateScript = state.animateScript
	return animation ~= nil
		and (
			state.retiredAnimations[animation] == true
			or (animateScript ~= nil and animation:IsDescendantOf(animateScript))
		)
end

-- An anchored root (crafting, raid cinematics) can't move however the keys are held.
local function getMoveInput(state: CharacterState, root: BasePart): number
	return if root.Anchored then 0 else state.humanoid.MoveDirection.Magnitude
end

local function isGroundedStationary(state: CharacterState): boolean
	local root = state.root
	if root == nil or root.Parent == nil then
		return false
	end
	return PlayerMovementRules.IsGroundedStationary(
		state.humanoid:GetState(),
		state.humanoid.Health,
		getMoveInput(state, root),
		PlayerMovementRules.GetHorizontalSpeed(root.AssemblyLinearVelocity),
		isCrouching(state),
		SETTINGS.IDLE_MOVEMENT_THRESHOLD,
		SETTINGS.IDLE_HORIZONTAL_SPEED_THRESHOLD
	)
end

local function shouldRecoverIdle(state: CharacterState, now: number): boolean
	local stationarySince = state.stationarySince
	local root = state.root
	if stationarySince == nil or root == nil or root.Parent == nil then
		return false
	end
	return PlayerMovementRules.ShouldRecoverIdle(
		state.humanoid:GetState(),
		state.humanoid.Health,
		getMoveInput(state, root),
		PlayerMovementRules.GetHorizontalSpeed(root.AssemblyLinearVelocity),
		isCrouching(state),
		now - stationarySince,
		SETTINGS.IDLE_MOVEMENT_THRESHOLD,
		SETTINGS.IDLE_HORIZONTAL_SPEED_THRESHOLD,
		SETTINGS.IDLE_RECOVERY_GRACE_SECONDS
	)
end

local function restartAnimateForIdle(state: CharacterState, now: number): boolean
	local animateScript = state.animateScript
	-- This track snapshot is taken at most once per IDLE_RECOVERY_RETRY_SECONDS while the
	-- player stays still (plus a matching AnimationPlayed retry), never every cadence tick.
	local playingTracks = state.animator:GetPlayingAnimationTracks()
	local staleMovementTrackObserved = false
	for _, track in playingTracks do
		if track.IsPlaying and isConfiguredMovementTrack(state, track) then
			staleMovementTrackObserved = true
			break
		end
	end
	if
		animateScript == nil
		or not PlayerMovementRules.ShouldRestartAnimate(
			staleMovementTrackObserved,
			animateScript.Enabled,
			now - state.lastIdleRestartAt,
			SETTINGS.IDLE_RECOVERY_RETRY_SECONDS
		)
	then
		return false
	end

	state.lastIdleRestartAt = now
	animateScript.Enabled = false
	for _, track in playingTracks do
		if
			track.IsPlaying
			and (
				isConfiguredMovementTrack(state, track)
				or isConfiguredIdleTrack(state, track)
				or isAnimateTrack(state, track)
			)
		then
			stopTrack(track, SETTINGS.FADE_SECONDS)
		end
	end
	-- Restarting clears stock Animate's private currentAnim/currentAnimTrack state.
	-- Its authored children retain our IDs, so it boots back into idle and still
	-- owns every later locomotion transition.
	task.defer(function()
		if
			animateScript.Parent ~= nil
			and animateScript:IsDescendantOf(state.character)
			and (currentState == state or state.character.Parent ~= nil)
		then
			animateScript.Enabled = true
		end
	end)
	return true
end

local function updateIdleRecovery(state: CharacterState, now: number)
	if currentState ~= state or not isGroundedStationary(state) then
		state.stationarySince = nil
		return
	end
	if state.stationarySince == nil then
		state.stationarySince = now
		state.lastIdleScanAt = -math.huge
		return
	end
	if not shouldRecoverIdle(state, now) or now - state.lastIdleScanAt < SETTINGS.IDLE_RECOVERY_RETRY_SECONDS then
		return
	end

	-- Checked again while the player stays still: a low-gravity bounce or a late Running event
	-- can bring the walk back after a repair.
	state.lastIdleScanAt = now
	restartAnimateForIdle(state, now)
end

local function onAnimationPlayed(state: CharacterState, track: AnimationTrack)
	local now = os.clock()
	if
		now - state.lastIdleRestartAt < SETTINGS.IDLE_RECOVERY_RETRY_SECONDS
		or not isConfiguredMovementTrack(state, track)
		or not shouldRecoverIdle(state, now)
	then
		return
	end

	-- If locomotion begins while the player is still, reconcile the entire Animate state
	-- machine instead of stopping a track behind its back.
	task.defer(function()
		local deferredAt = os.clock()
		if currentState == state and track.IsPlaying and shouldRecoverIdle(state, deferredAt) then
			restartAnimateForIdle(state, deferredAt)
		end
	end)
end

local function updateCrouchAnimation(state: CharacterState)
	if currentState ~= state then
		return
	end

	local nextSlot: AnimationSlot? = nil
	if isCrouching(state) and state.humanoid.Health > 0 then
		nextSlot = if state.humanoid.MoveDirection.Magnitude > SETTINGS.CROUCH_MOVEMENT_THRESHOLD
			then "CrouchWalk"
			else "CrouchIdle"
	end
	if state.activeCrouchSlot == nextSlot then
		return
	end

	local previousSlot = state.activeCrouchSlot :: AnimationSlot?
	state.activeCrouchSlot = nextSlot
	if previousSlot then
		local previousTrack = state.tracks[previousSlot :: AnimationSlot]
		if previousTrack then
			stopTrack(previousTrack, SETTINGS.FADE_SECONDS)
		end
	end
	if not nextSlot then
		return
	end

	local track = loadTrack(state, nextSlot, Enum.AnimationPriority.Action, true)
	if track then
		track:Play(SETTINGS.FADE_SECONDS)
	end
end

local function onHealthChanged(state: CharacterState, health: number)
	local previousHealth = state.lastHealth
	state.lastHealth = health
	if health <= 0 or health >= previousHealth then
		return
	end

	local now = os.clock()
	if now - state.lastDamageAt < SETTINGS.DAMAGE_COOLDOWN_SECONDS then
		return
	end
	state.lastDamageAt = now
	playOneShot("Damage", Enum.AnimationPriority.Action3)
end

local function setupCharacter(character: Model)
	characterGeneration += 1
	local generation = characterGeneration
	destroyState()

	task.spawn(function()
		local humanoidInstance = character:WaitForChild("Humanoid", SETTINGS.ANIMATE_WAIT_SECONDS)
		if generation ~= characterGeneration or localPlayer.Character ~= character then
			return
		end
		if not humanoidInstance or not humanoidInstance:IsA("Humanoid") then
			warn("[PlayerAnimationController] Character has no Humanoid")
			return
		end

		local animatorInstance = humanoidInstance:FindFirstChildOfClass("Animator")
			or humanoidInstance:WaitForChild("Animator", SETTINGS.ANIMATE_WAIT_SECONDS)
		if generation ~= characterGeneration or localPlayer.Character ~= character then
			return
		end
		if not animatorInstance or not animatorInstance:IsA("Animator") then
			warn("[PlayerAnimationController] Character has no server-created Animator")
			return
		end
		local rootInstance = character:FindFirstChild("HumanoidRootPart")
			or character:WaitForChild("HumanoidRootPart", SETTINGS.ANIMATE_WAIT_SECONDS)
		if generation ~= characterGeneration or localPlayer.Character ~= character then
			return
		end

		local state: CharacterState = {
			character = character,
			humanoid = humanoidInstance,
			animator = animatorInstance,
			root = if rootInstance and rootInstance:IsA("BasePart") then rootInstance else nil,
			animateScript = nil,
			connections = {},
			tracks = {},
			runAnimation = nil,
			retiredAnimations = {},
			animationVariants = {},
			activeCrouchSlot = nil,
			stationarySince = nil,
			lastIdleScanAt = -math.huge,
			lastIdleRestartAt = -math.huge,
			lastHealth = humanoidInstance.Health,
			lastDamageAt = -math.huge,
		}
		currentState = state

		table.insert(
			state.connections,
			animatorInstance.AnimationPlayed:Connect(function(track)
				onAnimationPlayed(state, track)
			end)
		)
		table.insert(
			state.connections,
			humanoidInstance.HealthChanged:Connect(function(health)
				onHealthChanged(state, health)
			end)
		)
		table.insert(
			state.connections,
			humanoidInstance.Running:Connect(function()
				updateCrouchAnimation(state)
				updateIdleRecovery(state, os.clock())
			end)
		)
		table.insert(
			state.connections,
			humanoidInstance.StateChanged:Connect(function(oldState, newState)
				if oldState == Enum.HumanoidStateType.Freefall and newState == Enum.HumanoidStateType.Landed then
					playOneShot("Land", Enum.AnimationPriority.Movement)
				end
				updateCrouchAnimation(state)
				updateIdleRecovery(state, os.clock())
			end)
		)
		table.insert(
			state.connections,
			character:GetAttributeChangedSignal("IsCrouching"):Connect(function()
				updateCrouchAnimation(state)
			end)
		)

		updateCrouchAnimation(state)
		local animateRoot = character:WaitForChild("Animate", SETTINGS.ANIMATE_WAIT_SECONDS)
		if generation ~= characterGeneration or currentState ~= state then
			return
		end
		if animateRoot then
			if animateRoot:IsA("LocalScript") then
				state.animateScript = animateRoot
				state.stationarySince = nil
				state.lastIdleScanAt = -math.huge
			end
			applyStandardAnimations(state, animateRoot)
		else
			warn(
				"[PlayerAnimationController] Character has no Animate script; standard animation overrides were skipped"
			)
		end
	end)
end

function PlayerAnimationController.PlayInteract(): boolean
	return playOneShot("Interact", Enum.AnimationPriority.Action)
end

function PlayerAnimationController.PlayDamage(): boolean
	return playOneShot("Damage", Enum.AnimationPriority.Action3)
end

function PlayerAnimationController.Init()
	validateConfig()
	localPlayer.CharacterAdded:Connect(setupCharacter)
	localPlayer.CharacterRemoving:Connect(function()
		characterGeneration += 1
		destroyState()
	end)
	localPlayer:GetAttributeChangedSignal("IsSprinting"):Connect(function()
		local state = currentState
		if state then
			applyRunAnimation(state)
		end
	end)
	localPlayer:GetAttributeChangedSignal("IsCrouching"):Connect(function()
		local state = currentState
		if state then
			updateCrouchAnimation(state)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(_prompt, player)
		if player == localPlayer then
			PlayerAnimationController.PlayInteract()
		end
	end)
	local character = localPlayer.Character
	if character then
		setupCharacter(character)
	end
end

function PlayerAnimationController.Start()
	while true do
		local state = currentState
		if state then
			updateIdleRecovery(state, os.clock())
		end
		task.wait(SETTINGS.IDLE_RECOVERY_CHECK_INTERVAL_SECONDS)
	end
end

return PlayerAnimationController
