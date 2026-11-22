--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type ConsumableRequestData = {
	action: number,
	item: Instance?,
}

type PlayerHungerState = {
	hunger: number,
	lastEatRequestAt: number,
	nextStarvationDamageAt: number?,
}

type RequestWindow = {
	startedAt: number,
	count: number,
}

local HUNGER_ATTRIBUTE = "Hunger"
local MAX_HUNGER_ATTRIBUTE = "MaxHunger"

local Packets = Network.Packets
local ConsumableAction = Network.ConsumableAction

local HungerSystem = {
	Priority = 75,
}

local statesByPlayer: { [Player]: PlayerHungerState } = {}
local requestWindows: { [Player]: RequestWindow } = {}
local activeSignal = Instance.new("BindableEvent")
local eatenCallbacks: { (Player, string) -> () } = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function allowRequest(player: Player): boolean
	local now = os.clock()
	local requestWindow = requestWindows[player]
	if requestWindow == nil or now - requestWindow.startedAt >= GameConfig.NETWORK.REQUEST_WINDOW_SECONDS then
		requestWindows[player] = {
			startedAt = now,
			count = 1,
		}
		return true
	end
	if requestWindow.count >= GameConfig.NETWORK.MAX_REQUESTS_PER_SECOND then
		return false
	end
	requestWindow.count += 1
	return true
end

local function validateConfig()
	if
		GameConfig.HUNGER.MAX <= 0
		or GameConfig.HUNGER.BASE_DEPLETION_DURATION_SECONDS <= 0
		or GameConfig.HUNGER.SPRINT_DEPLETION_MULTIPLIER < 1
		or GameConfig.HUNGER.UPDATE_INTERVAL_SECONDS <= 0
		or GameConfig.HUNGER.LOW_WARNING_RATIO <= 0
		or GameConfig.HUNGER.LOW_WARNING_RATIO >= 1
		or GameConfig.HUNGER.STARVATION_DAMAGE <= 0
		or GameConfig.HUNGER.STARVATION_DAMAGE_INTERVAL_SECONDS <= 0
		or GameConfig.HUNGER.EAT_COOLDOWN_SECONDS < 0
	then
		error("[HungerSystem] Hunger timing, drain, and damage values must be positive", 2)
	end
end

local function syncHunger(player: Player, state: PlayerHungerState)
	player:SetAttribute(HUNGER_ATTRIBUTE, state.hunger)
	player:SetAttribute(MAX_HUNGER_ATTRIBUTE, GameConfig.HUNGER.MAX)
end

local function resetHunger(player: Player, state: PlayerHungerState)
	state.hunger = GameConfig.HUNGER.MAX
	state.nextStarvationDamageAt = nil
	syncHunger(player, state)
end

local function areVitalsProtected(): boolean
	local phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	return RunOpeningRules.IsPhase(phase) and RunOpeningRules.ShouldProtectVitals(phase :: RunOpeningRules.Phase)
end

local function setupPlayer(player: Player)
	local existingState = statesByPlayer[player]
	if existingState ~= nil then
		resetHunger(player, existingState)
		return
	end

	local state: PlayerHungerState = {
		hunger = GameConfig.HUNGER.MAX,
		lastEatRequestAt = -math.huge,
		nextStarvationDamageAt = nil,
	}
	statesByPlayer[player] = state
	syncHunger(player, state)

	player.CharacterAdded:Connect(function()
		if statesByPlayer[player] == state then
			resetHunger(player, state)
		end
	end)
end

local function getLivingHumanoid(player: Player): Humanoid?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid ~= nil and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

local function updatePlayer(player: Player, state: PlayerHungerState, deltaTime: number, now: number)
	if
		areVitalsProtected()
		or RunState.IsCinematicActive()
		or not RunState.IsPlayerAliveInRun(player)
		or RunState.IsDevGodMode(player)
	then
		return
	end

	local humanoid = getLivingHumanoid(player)
	if humanoid == nil then
		return
	end

	local root = humanoid.RootPart
	local horizontalSpeed = 0
	if root ~= nil then
		local velocity = root.AssemblyLinearVelocity
		horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	end

	local drainMultiplier = 1
	local isMoving = isFiniteNumber(horizontalSpeed) and horizontalSpeed > GameConfig.SPRINT.MOVEMENT_SPEED_THRESHOLD
	local isUsingSprintSpeed = horizontalSpeed >= GameConfig.SPRINT.SPRINT_SPEED_DETECTION_THRESHOLD
	if isMoving and (player:GetAttribute("IsSprinting") == true or isUsingSprintSpeed) then
		drainMultiplier = GameConfig.HUNGER.SPRINT_DEPLETION_MULTIPLIER
	end

	local baseDrainPerSecond = GameConfig.HUNGER.MAX / GameConfig.HUNGER.BASE_DEPLETION_DURATION_SECONDS
	local nextHunger = math.max(
		0,
		state.hunger
			- baseDrainPerSecond
				* drainMultiplier
				* ClassState.GetModifier(player, "hungerDrainMultiplier")
				* deltaTime
	)
	if nextHunger ~= state.hunger then
		state.hunger = nextHunger
		syncHunger(player, state)
	end

	if nextHunger > 0 then
		state.nextStarvationDamageAt = nil
		return
	end

	local nextDamageAt = state.nextStarvationDamageAt
	if nextDamageAt == nil then
		state.nextStarvationDamageAt = now + GameConfig.HUNGER.STARVATION_DAMAGE_INTERVAL_SECONDS
	elseif now >= nextDamageAt then
		state.nextStarvationDamageAt = now + GameConfig.HUNGER.STARVATION_DAMAGE_INTERVAL_SECONDS
		if RunState.CanPlayerTakeDamage(player) then
			player:SetAttribute(AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE, "Hunger")
			humanoid:TakeDamage(GameConfig.HUNGER.STARVATION_DAMAGE)
		end
	end
end

function HungerSystem.GetHunger(player: Player): number?
	local state = statesByPlayer[player]
	return if state then state.hunger else nil
end

function HungerSystem.SetHungerForRejoin(player: Player, value: number): boolean
	local state = statesByPlayer[player]
	if state == nil or not isFiniteNumber(value) then
		return false
	end
	state.hunger = math.clamp(value, 0, GameConfig.HUNGER.MAX)
	state.nextStarvationDamageAt = nil
	syncHunger(player, state)
	return true
end

function HungerSystem.CanSprint(player: Player): boolean
	local state = statesByPlayer[player]
	return state ~= nil and state.hunger > 0 and RunState.CanPlayerAct(player, "Move")
end

function HungerSystem.RestoreHunger(player: Player, amount: number): number?
	local state = statesByPlayer[player]
	if state == nil or not isFiniteNumber(amount) or amount <= 0 then
		return nil
	end

	state.hunger = math.clamp(state.hunger + amount, 0, GameConfig.HUNGER.MAX)
	if state.hunger > 0 then
		state.nextStarvationDamageAt = nil
	end
	syncHunger(player, state)
	return state.hunger
end

function HungerSystem.TryEat(player: Player, item: BasePart): boolean
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) then
		return false
	end

	local state = statesByPlayer[player]
	if state == nil then
		return false
	end

	local now = os.clock()
	if now - state.lastEatRequestAt < GameConfig.HUNGER.EAT_COOLDOWN_SECONDS then
		return false
	end
	state.lastEatRequestAt = now
	if state.hunger >= GameConfig.HUNGER.MAX then
		return false
	end

	local itemType, hungerRestore = WorldItemSystem.ConsumeConsumable(player, item)
	if itemType == nil or hungerRestore == nil then
		return false
	end

	local restored = HungerSystem.RestoreHunger(player, hungerRestore) ~= nil
	-- The item is gone either way, so it counts as eaten.
	for _, callback in eatenCallbacks do
		local succeeded, message = xpcall(function()
			callback(player, itemType)
		end, debug.traceback)
		if not succeeded then
			warn(`[HungerSystem] Eaten callback failed:\n{message}`)
		end
	end
	return restored
end

function HungerSystem.OnEaten(callback: (Player, string) -> ())
	table.insert(eatenCallbacks, callback)
end

function HungerSystem.Init()
	validateConfig()

	Packets.ConsumableRequest.listen(function(data: ConsumableRequestData, player: Player?)
		if player == nil or not allowRequest(player) or data.action ~= ConsumableAction.Eat then
			return
		end

		local item = data.item
		if item ~= nil and item:IsA("BasePart") then
			HungerSystem.TryEat(player, item)
		end
	end)

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		statesByPlayer[player] = nil
		requestWindows[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	RunState.OnStateChanged(function(state)
		if state == "Active" then
			activeSignal:Fire()
		end
	end)
end

function HungerSystem.Start()
	if not RunState.IsActive() then
		activeSignal.Event:Wait()
	end

	local lastUpdateAt = os.clock()
	while RunState.IsActive() do
		task.wait(GameConfig.HUNGER.UPDATE_INTERVAL_SECONDS)
		local now = os.clock()
		local deltaTime = math.max(0, now - lastUpdateAt)
		lastUpdateAt = now
		for player, state in statesByPlayer do
			updatePlayer(player, state, deltaTime, now)
		end
	end
end

return HungerSystem
