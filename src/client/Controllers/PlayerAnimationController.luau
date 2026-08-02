--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)

type AnimationSlot = PlayerAnimationConfig.AnimationSlot

type RuntimeConfig = {
	ANIMATE_WAIT_SECONDS: number,
	FADE_SECONDS: number,
	ACTION_FADE_SECONDS: number,
	CROUCH_MOVEMENT_THRESHOLD: number,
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
	connections: { RBXScriptConnection },
	tracks: { [AnimationSlot]: AnimationTrack },
	runAnimation: Animation?,
	activeCrouchSlot: AnimationSlot?,
	lastHealth: number,
	lastDamageAt: number,
}

local SETTINGS = (GameConfig :: any).PLAYER_ANIMATIONS :: RuntimeConfig
local localPlayer = Players.LocalPlayer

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

local function applyRunAnimation(state: CharacterState)
	local animation = state.runAnimation
	if not animation or animation.Parent == nil then
		return
	end

	local slot: AnimationSlot = if isSprinting() then "Sprint" else "Run"
	local animationId = PlayerAnimationConfig.Resolve(slot)
	if animationId and animation.AnimationId ~= animationId then
		animation.AnimationId = animationId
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
		if animationId and animation.AnimationId ~= animationId then
			animation.AnimationId = animationId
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

		local state: CharacterState = {
			character = character,
			humanoid = humanoidInstance,
			animator = animatorInstance,
			connections = {},
			tracks = {},
			runAnimation = nil,
			activeCrouchSlot = nil,
			lastHealth = humanoidInstance.Health,
			lastDamageAt = -math.huge,
		}
		currentState = state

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
			end)
		)
		table.insert(
			state.connections,
			humanoidInstance.StateChanged:Connect(function(oldState, newState)
				if oldState == Enum.HumanoidStateType.Freefall and newState == Enum.HumanoidStateType.Landed then
					playOneShot("Land", Enum.AnimationPriority.Movement)
				end
				updateCrouchAnimation(state)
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

return PlayerAnimationController
