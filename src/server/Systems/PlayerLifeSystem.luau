--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local RagdollUtility = require(script.Parent.Parent.Modules.RagdollUtility)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)

local PlayerLifeSystem = {
	Priority = 70,
}

local deathHandled: { [Player]: boolean } = {}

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

local function handleDeath(player: Player, character: Model)
	if deathHandled[player] then
		return
	end
	deathHandled[player] = true
	player:SetAttribute("IsAlive", false)
	RunState.ReportDeath(player)
	SackSystem.SpillContents(player, getDropPosition(player))
	if playDeathAnimation(character) then
		task.delay(GameConfig.PLAYER_ANIMATIONS.DEATH_RAGDOLL_DELAY_SECONDS, function()
			if character.Parent ~= nil then
				RagdollUtility.Apply(character)
			end
		end)
	else
		RagdollUtility.Apply(character)
	end
end

local function prepareCharacter(player: Player, character: Model)
	deathHandled[player] = false
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	ensureAnimator(humanoid)
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	player:SetAttribute("IsAlive", true)
	RunState.ReportAlive(player)
	humanoid.Died:Connect(function()
		handleDeath(player, character)
	end)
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

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		prepareCharacter(player, character)
	end)
	task.spawn(loadWaitingPlayer, player)
end

function PlayerLifeSystem.IsAlive(player: Player): boolean
	return player:GetAttribute("IsAlive") == true
end

function PlayerLifeSystem.ApplyOxygenDamage(player: Player)
	if not PlayerLifeSystem.IsAlive(player) then
		return
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid and humanoid.Health > 0 then
		humanoid:TakeDamage(GameConfig.OXYGEN.SUFFOCATION_DAMAGE_PER_SECOND * GameConfig.OXYGEN.UPDATE_INTERVAL_SECONDS)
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

function PlayerLifeSystem.Init()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		SackSystem.SpillContents(player, getDropPosition(player))
		deathHandled[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return PlayerLifeSystem
