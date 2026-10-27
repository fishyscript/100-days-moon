--!strict

-- Jump and landing feedback. The local player gets a push-off cue and dust on a
-- jump, and a thud scaled by fall speed plus dust on a landing; other nearby players
-- get landing dust only. Humanoid.StateChanged drives everything: the local fall
-- speed is sampled on Heartbeat only between take-off and touch-down, and remote
-- landings estimate impact speed from airtime, so nothing runs while grounded.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local EffectPool = require(ReplicatedStorage.Shared.Modules.EffectPool)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)

type CharacterState = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	connections: { RBXScriptConnection },
	spawnedAt: number,
	lastJumpAt: number,
	lastLandingAt: number,
	-- Local player: the peak downward speed of the current flight.
	airborne: RBXScriptConnection?,
	peakFallSpeed: number,
	-- Other players: where and when the current flight started.
	takeoffAt: number?,
	takeoffY: number?,
}

local MOVEMENT = AmbienceConfig.MOVEMENT
local JUMP = MOVEMENT.JUMP
local LANDING = MOVEMENT.LANDING
local OTHERS = MOVEMENT.OTHERS
local MOON_GRAVITY_SCALE = GameConfig.LOW_GRAVITY.MOON_GRAVITY_SCALE
local STATE = Enum.HumanoidStateType

local localPlayer = Players.LocalPlayer

local MovementFeedbackController = {
	Priority = 84,
}

local started = false
local states: { [Player]: CharacterState } = {}
local generations: { [Player]: number } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
local windowStartedAt = -math.huge
local windowCount = 0

local function lerp(from: number, to: number, alpha: number): number
	return from + (to - from) * alpha
end

local function cuePitch(name: string, scale: number): number
	local cue = SoundCueConfig.CUES[name]
	local base = if cue ~= nil and cue.pitch ~= nil then cue.pitch else 1
	return base * scale
end

local function isInsideDome(player: Player): boolean
	return player:GetAttribute("IsInsideShield") == true
end

-- Ground under the feet, so dust sits on slopes and ledges; falls back to hip height.
local function groundCFrame(state: CharacterState): CFrame
	local root = state.root
	local hip = state.humanoid.HipHeight + root.Size.Y * 0.5
	local origin = root.Position
	rayParams.FilterDescendantsInstances = { state.character }
	local result = Workspace:Raycast(origin, Vector3.new(0, -(hip + MOVEMENT.GROUND_RAY_STUDS), 0), rayParams)
	return CFrame.new(if result ~= nil then result.Position else origin - Vector3.new(0, hip, 0))
end

local function playEffect(name: string, state: CharacterState): ()
	if name ~= "" then
		EffectPool.play(name, groundCFrame(state))
	end
end

-- `speed` is already on the lunar curve (dome speeds scaled by DOME_SPEED_SCALE).
local function landingEffect(speed: number, inside: boolean): string
	local hard = speed >= LANDING.HARD_SPEED
	if inside then
		return if hard then LANDING.DOME_HARD_EFFECT else LANDING.DOME_EFFECT
	end
	return if hard then LANDING.HARD_EFFECT else LANDING.EFFECT
end

local function canPresent(state: CharacterState, now: number): boolean
	return now - state.spawnedAt >= MOVEMENT.SPAWN_GRACE_SECONDS and state.humanoid.Health > 0
end

local function stopAirborne(state: CharacterState): ()
	local connection = state.airborne
	state.airborne = nil
	if connection ~= nil then
		connection:Disconnect()
	end
end

local function startAirborne(state: CharacterState): ()
	if state.airborne ~= nil then
		return
	end
	state.peakFallSpeed = 0
	local root = state.root
	-- Per-frame on purpose, but only while airborne: StateChanged reports the landing
	-- after the impact has already zeroed the velocity. One read, no allocation.
	state.airborne = RunService.Heartbeat:Connect(function(): ()
		local fall = -root.AssemblyLinearVelocity.Y
		if fall > state.peakFallSpeed then
			state.peakFallSpeed = fall
		end
	end)
end

local function onLocalJump(state: CharacterState): ()
	local now = os.clock()
	if not canPresent(state, now) or now - state.lastJumpAt < JUMP.MIN_INTERVAL_SECONDS then
		return
	end
	state.lastJumpAt = now
	local inside = isInsideDome(localPlayer)
	SoundCues.play(JUMP.CUE, { pitch = cuePitch(JUMP.CUE, if inside then MOVEMENT.DOME_PITCH_SCALE else 1) })
	playEffect(if inside then JUMP.DOME_EFFECT else JUMP.EFFECT, state)
end

local function onLocalLanded(state: CharacterState): ()
	local now = os.clock()
	local inside = isInsideDome(localPlayer)
	local speed = state.peakFallSpeed * (if inside then LANDING.DOME_SPEED_SCALE else 1)
	if
		speed < LANDING.MIN_SPEED
		or not canPresent(state, now)
		or now - state.lastLandingAt < LANDING.MIN_INTERVAL_SECONDS
	then
		return
	end
	state.lastLandingAt = now
	local strength =
		math.clamp((speed - LANDING.SOFT_SPEED) / math.max(LANDING.HEAVY_SPEED - LANDING.SOFT_SPEED, 1), 0, 1)
	local pitchScale = lerp(LANDING.SOFT_PITCH, LANDING.HEAVY_PITCH, strength)
		* (if inside then MOVEMENT.DOME_PITCH_SCALE else 1)
	SoundCues.play(LANDING.CUE, {
		volume = lerp(LANDING.SOFT_VOLUME, LANDING.HEAVY_VOLUME, strength),
		pitch = cuePitch(LANDING.CUE, pitchScale),
	})
	playEffect(landingEffect(speed, inside), state)
end

local function onLocalState(
	state: CharacterState,
	oldState: Enum.HumanoidStateType,
	newState: Enum.HumanoidStateType
): ()
	if newState == STATE.Jumping then
		onLocalJump(state)
		startAirborne(state)
	elseif newState == STATE.Freefall then
		startAirborne(state)
	elseif newState == STATE.Landed then
		if oldState == STATE.Freefall then
			onLocalLanded(state)
		end
		stopAirborne(state)
	else
		stopAirborne(state)
	end
end

local function onRemoteLanded(state: CharacterState): ()
	local takeoffAt = state.takeoffAt
	local takeoffY = state.takeoffY
	state.takeoffAt = nil
	state.takeoffY = nil
	if takeoffAt == nil or takeoffY == nil then
		return
	end
	local now = os.clock()
	local airtime = now - takeoffAt
	if
		airtime < OTHERS.MIN_AIR_SECONDS
		or not canPresent(state, now)
		or now - state.lastLandingAt < OTHERS.PLAYER_MIN_INTERVAL_SECONDS
	then
		return
	end
	local camera = Workspace.CurrentCamera
	local root = state.root
	if camera == nil or (camera.CFrame.Position - root.Position).Magnitude > OTHERS.MAX_DISTANCE_STUDS then
		return
	end
	if now - windowStartedAt >= OTHERS.WINDOW_SECONDS then
		windowStartedAt = now
		windowCount = 0
	end
	if windowCount >= OTHERS.MAX_PER_WINDOW then
		return
	end
	local inside = isInsideDome(state.player)
	local gravity = Workspace.Gravity * (if inside then 1 else MOON_GRAVITY_SCALE)
	-- A ballistic flight from (takeoffAt, takeoffY) lands at g*t/2 + drop/t.
	local speed = (gravity * airtime * 0.5 + (takeoffY - root.Position.Y) / airtime)
		* (if inside then LANDING.DOME_SPEED_SCALE else 1)
	if speed < LANDING.MIN_SPEED then
		return
	end
	windowCount += 1
	state.lastLandingAt = now
	playEffect(landingEffect(speed, inside), state)
end

local function onRemoteState(
	state: CharacterState,
	oldState: Enum.HumanoidStateType,
	newState: Enum.HumanoidStateType
): ()
	if newState == STATE.Jumping or (newState == STATE.Freefall and state.takeoffAt == nil) then
		state.takeoffAt = os.clock()
		state.takeoffY = state.root.Position.Y
	elseif newState == STATE.Landed and oldState == STATE.Freefall then
		onRemoteLanded(state)
	elseif newState ~= STATE.Freefall then
		state.takeoffAt = nil
		state.takeoffY = nil
	end
end

local function unbindCharacter(player: Player): ()
	local state = states[player]
	if state == nil then
		return
	end
	states[player] = nil
	stopAirborne(state)
	for _, connection in state.connections do
		connection:Disconnect()
	end
	table.clear(state.connections)
end

local function bindCharacter(player: Player, character: Model): ()
	unbindCharacter(player)
	local generation = (generations[player] or 0) + 1
	generations[player] = generation
	local humanoid = character:WaitForChild("Humanoid", MOVEMENT.CHARACTER_WAIT_SECONDS)
	local root = character:WaitForChild("HumanoidRootPart", MOVEMENT.CHARACTER_WAIT_SECONDS)
	if
		generations[player] ~= generation
		or player.Character ~= character
		or humanoid == nil
		or not humanoid:IsA("Humanoid")
		or root == nil
		or not root:IsA("BasePart")
	then
		return
	end
	local isLocal = player == localPlayer
	local state: CharacterState = {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		connections = {},
		spawnedAt = os.clock(),
		lastJumpAt = -math.huge,
		lastLandingAt = -math.huge,
		airborne = nil,
		peakFallSpeed = 0,
		takeoffAt = nil,
		takeoffY = nil,
	}
	states[player] = state
	table.insert(
		state.connections,
		humanoid.StateChanged:Connect(function(oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType): ()
			if states[player] ~= state then
				return
			end
			if isLocal then
				onLocalState(state, oldState, newState)
			else
				onRemoteState(state, oldState, newState)
			end
		end)
	)
	table.insert(
		state.connections,
		humanoid.Died:Connect(function(): ()
			stopAirborne(state)
		end)
	)
	table.insert(
		state.connections,
		character.Destroying:Connect(function(): ()
			if states[player] == state then
				unbindCharacter(player)
			end
		end)
	)
end

local function watchPlayer(player: Player): ()
	if playerConnections[player] ~= nil then
		return
	end
	playerConnections[player] = {
		player.CharacterAdded:Connect(function(character: Model): ()
			bindCharacter(player, character)
		end),
		player.CharacterRemoving:Connect(function(character: Model): ()
			local state = states[player]
			if state ~= nil and state.character == character then
				unbindCharacter(player)
			end
		end),
	}
	local character = player.Character
	if character ~= nil then
		task.spawn(bindCharacter, player, character)
	end
end

local function forgetPlayer(player: Player): ()
	unbindCharacter(player)
	generations[player] = nil
	local connections = playerConnections[player]
	playerConnections[player] = nil
	if connections ~= nil then
		for _, connection in connections do
			connection:Disconnect()
		end
	end
end

function MovementFeedbackController.Start(): ()
	if started then
		return
	end
	started = true
	EffectPool.warm({ JUMP.EFFECT, LANDING.EFFECT, LANDING.HARD_EFFECT })
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(forgetPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return MovementFeedbackController
