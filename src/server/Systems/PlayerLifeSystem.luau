--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CrewConfig = require(ReplicatedStorage.Shared.Config.HUDConfig).CREWMATES
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local RagdollUtility = require(script.Parent.Parent.Modules.RagdollUtility)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunOpeningSystem = require(script.Parent.RunOpeningSystem)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)

local PlayerLifeSystem = {
	Priority = 70,
}

local deathHandled: { [Player]: boolean } = {}
local died = Instance.new("BindableEvent")
local departingPlayers: { [Player]: boolean } = {}
type CharacterBinding = {
	character: Model,
	connections: { RBXScriptConnection },
}
local characterBindings: { [Player]: CharacterBinding } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}

local function disconnectCharacter(player: Player, character: Model?): boolean
	local binding = characterBindings[player]
	if binding == nil or (character ~= nil and binding.character ~= character) then
		return false
	end
	characterBindings[player] = nil
	for _, connection in binding.connections do
		connection:Disconnect()
	end
	return true
end

local function bindHealthMirror(player: Player, humanoid: Humanoid, binding: CharacterBinding): ()
	local function publish(): ()
		if characterBindings[player] ~= binding or departingPlayers[player] == true then
			return
		end
		player:SetAttribute(CrewConfig.MAX_HEALTH_ATTRIBUTE, humanoid.MaxHealth)
		player:SetAttribute(CrewConfig.HEALTH_ATTRIBUTE, if deathHandled[player] then 0 else humanoid.Health)
	end
	table.insert(binding.connections, humanoid.HealthChanged:Connect(publish))
	table.insert(binding.connections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(publish))
	publish()
end

local function isStudioFastMode(): boolean
	return game:GetService("RunService"):IsStudio()
		and workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getRecoveryDelaySeconds(): number
	return if isStudioFastMode()
		then GameConfig.RUN_OPENING.STUDIO_FAST_MODE.RECOVERY_DELAY_SECONDS
		else GameConfig.RUN_OPENING.RECOVERY.DELAY_SECONDS
end

local function ensureAnimator(humanoid: Humanoid): Animator
	local existing = humanoid:FindFirstChildOfClass("Animator")
	if existing then
		return existing
	end

	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	return animator
end

local function playDeathAnimation(character: Model): boolean
	local animationId = PlayerAnimationConfig.GetCustom("Death")
	if not animationId then
		return false
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if not animator then
		warn("[PlayerLifeSystem] Cannot play the configured death animation without an Animator")
		return false
	end

	local animation = Instance.new("Animation")
	animation.Name = "DeathAnimation"
	animation.AnimationId = animationId
	local loaded, result = pcall(function(): AnimationTrack
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()
	if not loaded then
		warn(`[PlayerLifeSystem] Could not load death animation {animationId}: {result}`)
		return false
	end

	local track = result :: AnimationTrack
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = false
	local played, message = pcall(function()
		track:Play(GameConfig.PLAYER_ANIMATIONS.ACTION_FADE_SECONDS)
	end)
	if not played then
		track:Destroy()
		warn(`[PlayerLifeSystem] Could not play death animation {animationId}: {message}`)
		return false
	end

	task.delay(GameConfig.PLAYER_ANIMATIONS.DEATH_RAGDOLL_DELAY_SECONDS, function()
		track:Destroy()
	end)
	return true
end

local function getDropPosition(player: Player): Vector3
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return Vector3.zero
end

local function applyRecoverySpawnAndProtection(player: Player, character: Model)
	if not RunOpeningSystem.IsRecoveringUserId(player.UserId) then
		return
	end
	local recoveryCFrame = RunOpeningSystem.GetRecoveryCFrame(character)
	if recoveryCFrame ~= nil then
		character:PivotTo(recoveryCFrame)
	end
	local existing = character:FindFirstChild(GameConfig.RUN_OPENING.RECOVERY.FORCE_FIELD_NAME)
	if existing ~= nil and existing:IsA("ForceField") then
		return
	end
	local forceField = Instance.new("ForceField")
	forceField.Name = GameConfig.RUN_OPENING.RECOVERY.FORCE_FIELD_NAME
	forceField.Visible = false
	forceField.Parent = character
	task.delay(GameConfig.RUN_OPENING.RECOVERY.INVULNERABILITY_SECONDS, function()
		if forceField.Parent ~= nil then
			forceField:Destroy()
		end
	end)
end

local function handleDeath(player: Player, character: Model): ()
	if deathHandled[player] then
		return
	end
	deathHandled[player] = true
	player:SetAttribute(CrewConfig.HEALTH_ATTRIBUTE, 0)
	player:SetAttribute("IsAlive", false)
	local protectedReplacement = RunOpeningSystem.IsVitalsProtected()
	-- Read and cleared here, so a later death with no tagged source isn't given this one.
	local cause = player:GetAttribute(AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE)
	player:SetAttribute(AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE, nil)
	if not protectedReplacement then
		OnboardingAnalyticsSystem.RecordDeath(player)
	end
	SackSystem.SpillContents(player, getDropPosition(player))
	local recoveryAccepted = RunOpeningSystem.TryBeginRecovery(player)
	if not recoveryAccepted then
		ClassState.CloseKit(player)
		-- Before ReportDeath: the last death ends the run, and listeners need the death first.
		if not protectedReplacement then
			died:Fire(player, if type(cause) == "string" then cause else nil)
		end
		RunState.ReportDeath(player)
	end
	if playDeathAnimation(character) then
		task.delay(GameConfig.PLAYER_ANIMATIONS.DEATH_RAGDOLL_DELAY_SECONDS, function()
			if character.Parent ~= nil then
				RagdollUtility.Apply(character)
			end
		end)
	else
		RagdollUtility.Apply(character)
	end

	if recoveryAccepted then
		task.delay(getRecoveryDelaySeconds(), function()
			if
				departingPlayers[player] == true
				or player.Parent ~= Players
				or not RunState.IsActive()
				or not RunOpeningSystem.IsRecoveringUserId(player.UserId)
			then
				RunOpeningSystem.ResolveRecovery(player, false)
				return
			end

			local loaded, message = pcall(function()
				player:LoadCharacterAsync()
			end)
			if not loaded then
				warn(`[PlayerLifeSystem] Failed to recover {player.Name}: {message}`)
				RunOpeningSystem.ResolveRecovery(player, false)
				ClassState.CloseKit(player)
				RunState.ReportDeath(player)
				return
			end
			if
				departingPlayers[player] == true
				or player.Parent ~= Players
				or not RunState.IsActive()
				or not RunOpeningSystem.IsRecoveringUserId(player.UserId)
			then
				RunOpeningSystem.ResolveRecovery(player, false)
				return
			end

			local recoveredCharacter = player.Character
			local humanoid = if recoveredCharacter then recoveredCharacter:FindFirstChildOfClass("Humanoid") else nil
			if humanoid ~= nil then
				ClassState.ApplyHumanoid(player, humanoid)
				humanoid.Health = humanoid.MaxHealth
			end
			RunOpeningSystem.ResolveRecovery(player, true)
		end)
	end
end

local function handleMissingCharacter(player: Player, character: Model)
	-- CharacterRemoving and root destruction can precede Humanoid.Died on a void/reset.
	-- Defer until a normal server replacement or PlayerRemoving has had a chance to publish.
	task.defer(function()
		if
			departingPlayers[player]
			or player.Parent ~= Players
			or not RunState.IsPlayerAliveInRun(player)
			or (player.Character ~= nil and player.Character ~= character)
		then
			return
		end
		handleDeath(player, character)
	end)
end

local function prepareCharacter(player: Player, character: Model): ()
	if departingPlayers[player] == true or player.Parent ~= Players or player.Character ~= character then
		return
	end
	disconnectCharacter(player)
	local binding: CharacterBinding = { character = character, connections = {} }
	characterBindings[player] = binding
	player:SetAttribute(CrewConfig.HEALTH_ATTRIBUTE, 0)
	deathHandled[player] = false
	local recoveringCharacter = RunOpeningSystem.IsRecoveringUserId(player.UserId)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	if
		departingPlayers[player] == true
		or player.Parent ~= Players
		or characterBindings[player] ~= binding
		or player.Character ~= character
		or (RunState.GetState() ~= "Waiting" and not RunState.IsActive())
		or (recoveringCharacter and not RunOpeningSystem.IsRecoveringUserId(player.UserId))
	then
		return
	end
	ClassState.ApplyHumanoid(player, humanoid)
	bindHealthMirror(player, humanoid, binding)
	ensureAnimator(humanoid)
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	applyRecoverySpawnAndProtection(player, character)
	if
		departingPlayers[player] == true
		or player.Parent ~= Players
		or characterBindings[player] ~= binding
		or player.Character ~= character
		or (RunState.GetState() ~= "Waiting" and not RunState.IsActive())
		or (recoveringCharacter and not RunOpeningSystem.IsRecoveringUserId(player.UserId))
	then
		return
	end
	player:SetAttribute("IsAlive", true)
	RunState.ReportAlive(player)
	table.insert(
		binding.connections,
		humanoid.Died:Connect(function(): ()
			if characterBindings[player] == binding then
				handleDeath(player, character)
			end
		end)
	)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		table.insert(
			binding.connections,
			root.Destroying:Connect(function(): ()
				handleMissingCharacter(player, character)
			end)
		)
	end
end

local function loadWaitingPlayer(player: Player)
	player:SetAttribute("IsAlive", false)
	player:SetAttribute("RunParticipant", false)
	if RunState.GetState() ~= "Waiting" then
		return
	end

	local ok, message = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok then
		warn(`[PlayerLifeSystem] Failed to load {player.Name}: {message}`)
	end
end

local function onPlayerAdded(player: Player): ()
	departingPlayers[player] = nil
	player:SetAttribute(CrewConfig.HEALTH_ATTRIBUTE, 0)
	player:SetAttribute(CrewConfig.MAX_HEALTH_ATTRIBUTE, 0)
	playerConnections[player] = {
		player.CharacterAdded:Connect(function(character: Model): ()
			prepareCharacter(player, character)
		end),
		player.CharacterRemoving:Connect(function(character: Model): ()
			if disconnectCharacter(player, character) then
				player:SetAttribute(CrewConfig.HEALTH_ATTRIBUTE, 0)
			end
			handleMissingCharacter(player, character)
		end),
	}
	task.spawn(loadWaitingPlayer, player)
end

-- Fires on a final death in the normal run (not a protected opening death or a recovery),
-- with the last server damage source: "Alien", "Oxygen", "Hunger" or nil.
function PlayerLifeSystem.OnDied(callback: (Player, string?) -> ()): RBXScriptConnection
	return died.Event:Connect(callback)
end

function PlayerLifeSystem.IsAlive(player: Player): boolean
	return player:GetAttribute("IsAlive") == true
end

function PlayerLifeSystem.ApplyOxygenDamage(player: Player, elapsedSeconds: number?)
	if not PlayerLifeSystem.IsAlive(player) or not RunState.CanPlayerTakeDamage(player) then
		return
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid and humanoid.Health > 0 then
		player:SetAttribute(AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE, "Oxygen")
		humanoid:TakeDamage(
			GameConfig.OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND
				* (elapsedSeconds or GameConfig.OXYGEN.UPDATE_INTERVAL_SECONDS)
		)
	end
end

function PlayerLifeSystem.GetAlivePlayers(): { Player }
	local alive = {}
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) and PlayerLifeSystem.IsAlive(player) then
			table.insert(alive, player)
		end
	end
	return alive
end

function PlayerLifeSystem.Init(): ()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player): ()
		departingPlayers[player] = true
		disconnectCharacter(player)
		local connections = playerConnections[player]
		playerConnections[player] = nil
		if connections then
			for _, connection in connections do
				connection:Disconnect()
			end
		end
		SackSystem.SpillContents(player, getDropPosition(player))
		RunOpeningSystem.ResolveRecovery(player, false)
		deathHandled[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return PlayerLifeSystem
