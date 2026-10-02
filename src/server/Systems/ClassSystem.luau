--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.ExpeditionClassRules)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)

type HealthState = {
	humanoid: Humanoid,
	lastHealth: number,
	lastDamageAt: number,
	lastHealAt: number,
	connection: RBXScriptConnection,
}
type Participant = { player: Player, humanoid: Humanoid, root: BasePart, healthState: HealthState }
local healthByPlayer: { [Player]: HealthState } = {}
local ClassSystem = { Priority = 77 }

local function cleanupHealth(player: Player)
	local state = healthByPlayer[player]
	if state then
		state.connection:Disconnect()
	end
	healthByPlayer[player] = nil
end

local function trackHealth(player: Player, humanoid: Humanoid, now: number): HealthState
	local existing = healthByPlayer[player]
	if existing and existing.humanoid == humanoid then
		return existing
	end
	cleanupHealth(player)
	ClassState.ApplyHumanoid(player, humanoid)
	local state: HealthState
	state = {
		humanoid = humanoid,
		lastHealth = humanoid.Health,
		-- Every new character waits through the damage cooldown before healing.
		lastDamageAt = now,
		lastHealAt = now,
		connection = humanoid.HealthChanged:Connect(function(health)
			if health < state.lastHealth then
				state.lastDamageAt = os.clock()
			end
			state.lastHealth = health
			if health <= 0 then
				ClassState.CloseKit(player)
			end
		end),
	}
	healthByPlayer[player] = state
	return state
end

local function getLivingParticipant(player: Player, now: number): Participant?
	if
		player.Parent ~= Players
		or player:GetAttribute("RunSessionAuthorized") ~= true
		or not ClassState.IsReady(player)
		or not RunState.IsPlayerAliveInRun(player)
	then
		return nil
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil
	end
	return { player = player, humanoid = humanoid, root = root, healthState = trackHealth(player, humanoid, now) }
end

local function tickClasses()
	if not RunState.IsActive() or RunState.IsCinematicActive() then
		return
	end
	local now = os.clock()
	local participants: { Participant } = {}
	for _, player in Players:GetPlayers() do
		local participant = getLivingParticipant(player, now)
		if participant then
			table.insert(participants, participant)
			ClassState.DeliverKit(player, function(itemType)
				return SackSystem.TryGrantStartingItem(player, itemType)
			end)
		end
	end
	-- One bounded party pass per configured tick, never per frame. Choose one
	-- qualifying heal per target even when several Medics overlap.
	for _, target in participants do
		local sources: { Rules.HealingSource } = {}
		for _, source in participants do
			local amount = ClassState.GetModifier(source.player, "medicHealAmount")
			if amount > 0 then
				table.insert(sources, {
					eligible = true,
					distance = (target.root.Position - source.root.Position).Magnitude,
					amount = amount,
					radius = ClassState.GetModifier(source.player, "medicHealRadiusStuds"),
					cooldown = ClassState.GetModifier(source.player, "medicDamageCooldownSeconds"),
					interval = ClassState.GetModifier(source.player, "medicHealIntervalSeconds"),
				})
			end
		end
		local state = target.healthState
		local amount = Rules.GetHealAmount(
			true,
			target.humanoid.Health,
			target.humanoid.MaxHealth,
			now,
			state.lastDamageAt,
			state.lastHealAt,
			sources
		)
		if amount > 0 then
			state.lastHealAt = now
			target.humanoid.Health = math.min(target.humanoid.MaxHealth, target.humanoid.Health + amount)
		end
	end
end

function ClassSystem.Init()
	Players.PlayerRemoving:Connect(function(player)
		cleanupHealth(player)
		ClassState.Unbind(player)
	end)
end

function ClassSystem.Start()
	while true do
		task.wait(GameConfig.CLASSES.RUNTIME.UPDATE_INTERVAL_SECONDS)
		tickClasses()
	end
end

return ClassSystem
