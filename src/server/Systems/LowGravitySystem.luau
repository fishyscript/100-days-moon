--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerMovementRules = require(ReplicatedStorage.Shared.Modules.PlayerMovementRules)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type PlayerState = {
	character: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	attachment: Attachment?,
	force: VectorForce?,
	baselineJumpPower: number?,
	baselineJumpHeight: number?,
	jumpLimited: boolean,
	characterAddedConnection: RBXScriptConnection?,
}

local LowGravitySystem = {
	Priority = 55,
}

local LOW_GRAVITY = GameConfig.LOW_GRAVITY
local MOON_GRAVITY_SCALE = LOW_GRAVITY.MOON_GRAVITY_SCALE
local OUTSIDE_SHIELD_JUMP_POWER_SCALE = LOW_GRAVITY.OUTSIDE_SHIELD_JUMP_POWER_SCALE
local OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE = LOW_GRAVITY.OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE
local UPDATE_INTERVAL_SECONDS = LOW_GRAVITY.UPDATE_INTERVAL_SECONDS
local ROOT_PART_NAME = "HumanoidRootPart"
local HUMANOID_NAME = "Humanoid"
local ATTACHMENT_NAME = "MoonGravityAttachment"
local FORCE_NAME = "MoonGravityForce"

local statesByPlayer: { [Player]: PlayerState } = {}

local function isFinitePositiveNumber(value: number): boolean
	return value == value and value > 0 and value < math.huge
end

local function validateConfig()
	if not isFinitePositiveNumber(MOON_GRAVITY_SCALE) or MOON_GRAVITY_SCALE >= 1 then
		error("[LowGravitySystem] Moon gravity scale must be between zero and one", 2)
	end
	if
		not isFinitePositiveNumber(OUTSIDE_SHIELD_JUMP_POWER_SCALE)
		or OUTSIDE_SHIELD_JUMP_POWER_SCALE >= 1
		or not isFinitePositiveNumber(OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE)
		or OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE >= 1
	then
		error("[LowGravitySystem] Outside-shield jump scales must be between zero and one", 2)
	end
	if not isFinitePositiveNumber(UPDATE_INTERVAL_SECONDS) then
		error("[LowGravitySystem] Update interval must be positive", 2)
	end
end

local function restoreJumpBaseline(state: PlayerState)
	if not state.jumpLimited then
		return
	end

	local humanoid = state.humanoid
	local baselineJumpPower = state.baselineJumpPower
	local baselineJumpHeight = state.baselineJumpHeight
	if humanoid ~= nil and baselineJumpPower ~= nil and baselineJumpHeight ~= nil then
		humanoid.JumpPower = baselineJumpPower
		humanoid.JumpHeight = baselineJumpHeight
	end
	state.baselineJumpPower = nil
	state.baselineJumpHeight = nil
	state.jumpLimited = false
end

local function setOutsideShieldJumpLimit(state: PlayerState, shouldLimit: boolean)
	local humanoid = state.humanoid
	if humanoid == nil then
		return
	end

	if not shouldLimit then
		restoreJumpBaseline(state)
		return
	end
	if not state.jumpLimited then
		state.baselineJumpPower = humanoid.JumpPower
		state.baselineJumpHeight = humanoid.JumpHeight
		state.jumpLimited = true
	end

	local baselineJumpPower = state.baselineJumpPower
	local baselineJumpHeight = state.baselineJumpHeight
	if baselineJumpPower == nil or baselineJumpHeight == nil then
		return
	end
	local jumpPower, jumpHeight = PlayerMovementRules.GetOutsideJumpValues(
		baselineJumpPower,
		baselineJumpHeight,
		OUTSIDE_SHIELD_JUMP_POWER_SCALE,
		OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE
	)
	humanoid.JumpPower = jumpPower
	humanoid.JumpHeight = jumpHeight
end

local function clearCharacterState(state: PlayerState)
	restoreJumpBaseline(state)

	local force = state.force
	if force ~= nil then
		force:Destroy()
	end
	local attachment = state.attachment
	if attachment ~= nil then
		attachment:Destroy()
	end

	state.character = nil
	state.humanoid = nil
	state.root = nil
	state.attachment = nil
	state.force = nil
	state.baselineJumpPower = nil
	state.baselineJumpHeight = nil
	state.jumpLimited = false
end

local function updateGravity(state: PlayerState)
	local humanoid = state.humanoid
	local root = state.root
	local force = state.force
	if humanoid == nil or root == nil or force == nil then
		return
	end

	if humanoid.Health <= 0 or not root:IsDescendantOf(Workspace) then
		setOutsideShieldJumpLimit(state, false)
		force.Enabled = false
		return
	end

	local isInsideActiveShield = ShieldGenerator.IsPositionInsideActiveShield(root.Position)
	setOutsideShieldJumpLimit(state, not isInsideActiveShield)
	if isInsideActiveShield then
		force.Enabled = false
		return
	end

	local assemblyMass = root.AssemblyMass
	local worldGravity = Workspace.Gravity
	if not isFinitePositiveNumber(assemblyMass) or not isFinitePositiveNumber(worldGravity) then
		force.Enabled = false
		return
	end

	-- Counteract most world gravity at the assembly center so the character falls at lunar acceleration.
	force.Force = Vector3.yAxis * assemblyMass * worldGravity * (1 - MOON_GRAVITY_SCALE)
	force.Enabled = true
end

local function bindCharacter(player: Player, state: PlayerState, character: Model)
	clearCharacterState(state)
	state.character = character

	local rootInstance = character:WaitForChild(ROOT_PART_NAME)
	local humanoidInstance = character:WaitForChild(HUMANOID_NAME)
	if statesByPlayer[player] ~= state or player.Character ~= character or state.character ~= character then
		return
	end
	if not rootInstance:IsA("BasePart") or not humanoidInstance:IsA("Humanoid") then
		warn(`[LowGravitySystem] {character:GetFullName()} is missing a valid humanoid root assembly`)
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = ATTACHMENT_NAME
	attachment.Parent = rootInstance

	local force = Instance.new("VectorForce")
	force.Name = FORCE_NAME
	force.ApplyAtCenterOfMass = true
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.Attachment0 = attachment
	force.Enabled = false
	force.Parent = rootInstance

	state.humanoid = humanoidInstance
	state.root = rootInstance
	state.attachment = attachment
	state.force = force
	updateGravity(state)
end

local function setupPlayer(player: Player)
	if statesByPlayer[player] ~= nil then
		return
	end

	local state: PlayerState = {
		character = nil,
		humanoid = nil,
		root = nil,
		attachment = nil,
		force = nil,
		baselineJumpPower = nil,
		baselineJumpHeight = nil,
		jumpLimited = false,
		characterAddedConnection = nil,
	}
	statesByPlayer[player] = state
	state.characterAddedConnection = player.CharacterAdded:Connect(function(character)
		bindCharacter(player, state, character)
	end)

	local character = player.Character
	if character ~= nil then
		task.spawn(bindCharacter, player, state, character)
	end
end

local function removePlayer(player: Player)
	local state = statesByPlayer[player]
	if state == nil then
		return
	end

	local connection = state.characterAddedConnection
	if connection ~= nil then
		connection:Disconnect()
	end
	clearCharacterState(state)
	statesByPlayer[player] = nil
end

function LowGravitySystem.Init()
	validateConfig()

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(removePlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

function LowGravitySystem.Start()
	while true do
		for _, state in statesByPlayer do
			updateGravity(state)
		end
		task.wait(UPDATE_INTERVAL_SECONDS)
	end
end

return LowGravitySystem
