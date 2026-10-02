--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local CraftingSystem = require(script.Parent.CraftingSystem)
local DayCycle = require(script.Parent.DayCycle)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RaidDirector = require(script.Parent.RaidDirector)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type RunOpeningPhase = RunOpeningRules.Phase
export type RunOpeningSnapshot = {
	phase: RunOpeningPhase,
	revision: number,
	phaseStartedAt: number,
	phaseEndsAt: number?,
}

type ToggleableEffect = ParticleEmitter | Beam | Trail | Light

local RunOpeningSystem = {
	Priority = 102,
}

local CONFIG = GameConfig.RUN_OPENING
local PHASES = CONFIG.PHASES
local ATTRIBUTES = CONFIG.ATTRIBUTES
local FUEL_CONFIG = CONFIG.EMERGENCY_FUEL
local PRESENTATION_CONFIG = CONFIG.PRESENTATION
local RECOVERY_CONFIG = CONFIG.RECOVERY
local NOTICE_CONFIG = CONFIG.NOTICES

local phaseChanged = Instance.new("BindableEvent")
local firstContactScheduled = Instance.new("BindableEvent")
local currentSnapshot: RunOpeningSnapshot = {
	phase = PHASES.BLACKOUT,
	revision = 0,
	phaseStartedAt = 0,
	phaseEndsAt = nil,
}
local lifecycleToken = 0
local generatorReadyLatched = false
local firstContactHostilesNotBefore: number? = nil
local firstContactResolved = false
local raidAbortCount = 0
local consumedEmergencyCellCount = 0
local nextEmergencySpawnIndex = 1
local emergencyItems: { [BasePart]: boolean } = {}
local recoveryUsedByUserId: { [number]: boolean } = {}
local recoveringByUserId: { [number]: boolean } = {}
local fallbackGrantedByUserId: { [number]: boolean } = {}
local recoveryFuelDeployed = false

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getBlackoutSeconds(): number
	return if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE.BLACKOUT_SECONDS else CONFIG.BLACKOUT_SECONDS
end

local function getPreparationSeconds(): number
	return if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE.PREPARATION_SECONDS else CONFIG.PREPARATION_SECONDS
end

local function getFallbackRemainingSeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.FALLBACK_REMAINING_SECONDS
		else CONFIG.FALLBACK_REMAINING_SECONDS
end

local function getSuccessHoldSeconds(): number
	return if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE.SUCCESS_HOLD_SECONDS else CONFIG.SUCCESS_HOLD_SECONDS
end

local function getRaidRetryDelaySeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.RAID_RETRY_DELAY_SECONDS
		else CONFIG.RAID_RETRY_DELAY_SECONDS
end

local function getRaidAbortedHoldSeconds(): number
	return if isStudioFastMode()
		then GameConfig.RAIDS.STUDIO_FAST_MODE.ABORTED_MESSAGE_SECONDS
		else GameConfig.RAIDS.ABORTED_MESSAGE_SECONDS
end

local function getWarningSeconds(): number
	return if isStudioFastMode()
		then GameConfig.RAIDS.STUDIO_FAST_MODE.WARNING_SECONDS
		else GameConfig.RAIDS.WARNING_SECONDS
end

local function getDropLeadSeconds(): number
	return if isStudioFastMode()
		then GameConfig.RAIDS.STUDIO_FAST_MODE.DROP_LEAD_SECONDS
		else GameConfig.RAIDS.DROP_LEAD_SECONDS
end

local function validateConfig()
	for name, value in
		{
			BLACKOUT_SECONDS = CONFIG.BLACKOUT_SECONDS,
			PREPARATION_SECONDS = CONFIG.PREPARATION_SECONDS,
			FALLBACK_REMAINING_SECONDS = CONFIG.FALLBACK_REMAINING_SECONDS,
			SUCCESS_HOLD_SECONDS = CONFIG.SUCCESS_HOLD_SECONDS,
			SCHEDULE_POLL_SECONDS = CONFIG.SCHEDULE_POLL_SECONDS,
			RAID_RETRY_DELAY_SECONDS = CONFIG.RAID_RETRY_DELAY_SECONDS,
			RECOVERY_DELAY_SECONDS = RECOVERY_CONFIG.DELAY_SECONDS,
			INVULNERABILITY_SECONDS = RECOVERY_CONFIG.INVULNERABILITY_SECONDS,
			LOST_ITEM_CHECK_SECONDS = FUEL_CONFIG.LOST_ITEM_CHECK_SECONDS,
			STUDIO_BLACKOUT_SECONDS = CONFIG.STUDIO_FAST_MODE.BLACKOUT_SECONDS,
			STUDIO_PREPARATION_SECONDS = CONFIG.STUDIO_FAST_MODE.PREPARATION_SECONDS,
			STUDIO_FALLBACK_REMAINING_SECONDS = CONFIG.STUDIO_FAST_MODE.FALLBACK_REMAINING_SECONDS,
			STUDIO_SUCCESS_HOLD_SECONDS = CONFIG.STUDIO_FAST_MODE.SUCCESS_HOLD_SECONDS,
			STUDIO_RAID_RETRY_DELAY_SECONDS = CONFIG.STUDIO_FAST_MODE.RAID_RETRY_DELAY_SECONDS,
			STUDIO_RECOVERY_DELAY_SECONDS = CONFIG.STUDIO_FAST_MODE.RECOVERY_DELAY_SECONDS,
		}
	do
		if type(value) ~= "number" or not isFinite(value) or value <= 0 then
			error(`[RunOpeningSystem] RUN_OPENING.{name} must be positive and finite`, 2)
		end
	end
	if CONFIG.FALLBACK_REMAINING_SECONDS > CONFIG.PREPARATION_SECONDS then
		error("[RunOpeningSystem] Fallback timing cannot exceed Preparation", 2)
	end
	if CONFIG.STUDIO_FAST_MODE.FALLBACK_REMAINING_SECONDS > CONFIG.STUDIO_FAST_MODE.PREPARATION_SECONDS then
		error("[RunOpeningSystem] Studio fallback timing cannot exceed Preparation", 2)
	end
	if type(CONFIG.RAID_RETRY_LIMIT) ~= "number" or CONFIG.RAID_RETRY_LIMIT < 0 or CONFIG.RAID_RETRY_LIMIT % 1 ~= 0 then
		error("[RunOpeningSystem] RAID_RETRY_LIMIT must be a non-negative integer", 2)
	end
	if
		type(FUEL_CONFIG.LOST_ITEM_TOP_MARGIN_STUDS) ~= "number"
		or not isFinite(FUEL_CONFIG.LOST_ITEM_TOP_MARGIN_STUDS)
		or FUEL_CONFIG.LOST_ITEM_TOP_MARGIN_STUDS < 0
	then
		error("[RunOpeningSystem] LOST_ITEM_TOP_MARGIN_STUDS must be finite and non-negative", 2)
	end
	if
		type(FUEL_CONFIG.SPAWN_COUNT) ~= "number"
		or FUEL_CONFIG.SPAWN_COUNT < 1
		or FUEL_CONFIG.SPAWN_COUNT % 1 ~= 0
		or type(FUEL_CONFIG.FUEL_VALUE) ~= "number"
		or FUEL_CONFIG.FUEL_VALUE <= 0
		or #FUEL_CONFIG.FALLBACK_OFFSETS < FUEL_CONFIG.SPAWN_COUNT
		or (FUEL_CONFIG.SPAWN_COUNT - 1) * FUEL_CONFIG.FUEL_VALUE < GameConfig.GENERATOR.ONBOARDING_FUEL_REQUIREMENT
		or (FUEL_CONFIG.SPAWN_COUNT - 2) * FUEL_CONFIG.FUEL_VALUE
			>= GameConfig.GENERATOR.ONBOARDING_FUEL_REQUIREMENT
	then
		error("[RunOpeningSystem] Emergency fuel must provide exactly three required cells plus one spare", 2)
	end
	if
		type(FUEL_CONFIG.HIGHLIGHT_NAME) ~= "string"
		or FUEL_CONFIG.HIGHLIGHT_NAME == ""
		or typeof(FUEL_CONFIG.HIGHLIGHT_COLOR) ~= "Color3"
		or type(FUEL_CONFIG.HIGHLIGHT_FILL_TRANSPARENCY) ~= "number"
		or not isFinite(FUEL_CONFIG.HIGHLIGHT_FILL_TRANSPARENCY)
		or FUEL_CONFIG.HIGHLIGHT_FILL_TRANSPARENCY < 0
		or FUEL_CONFIG.HIGHLIGHT_FILL_TRANSPARENCY > 1
		or type(FUEL_CONFIG.HIGHLIGHT_OUTLINE_TRANSPARENCY) ~= "number"
		or not isFinite(FUEL_CONFIG.HIGHLIGHT_OUTLINE_TRANSPARENCY)
		or FUEL_CONFIG.HIGHLIGHT_OUTLINE_TRANSPARENCY < 0
		or FUEL_CONFIG.HIGHLIGHT_OUTLINE_TRANSPARENCY > 1
	then
		error("[RunOpeningSystem] Emergency fuel highlight presentation is invalid", 2)
	end
	local emergencyDefinition = GameConfig.WORLD_ITEMS.DEFINITIONS[FUEL_CONFIG.ITEM_TYPE]
	if emergencyDefinition == nil then
		error("[RunOpeningSystem] Emergency fuel item type is not configured", 2)
	end
	if
		emergencyDefinition.fuelValue ~= FUEL_CONFIG.FUEL_VALUE
		or emergencyDefinition.storable ~= false
		or emergencyDefinition.expires ~= false
	then
		error("[RunOpeningSystem] Emergency fuel definition must be non-storable, persistent, and match FUEL_VALUE", 2)
	end
end

local function getPhaseEndAttributeValue(phaseEndsAt: number?): number
	return phaseEndsAt or 0
end

local function publishSnapshot(snapshot: RunOpeningSnapshot)
	Workspace:SetAttribute(ATTRIBUTES.PHASE, snapshot.phase)
	Workspace:SetAttribute(ATTRIBUTES.PHASE_STARTED_AT, snapshot.phaseStartedAt)
	Workspace:SetAttribute(ATTRIBUTES.PHASE_ENDS_AT, getPhaseEndAttributeValue(snapshot.phaseEndsAt))
	Workspace:SetAttribute(ATTRIBUTES.REVISION, snapshot.revision)
end

local function setToggleableEnabled(effect: ToggleableEffect, enabled: boolean)
	if effect:IsA("ParticleEmitter") then
		effect.Enabled = enabled
		if not enabled then
			effect:Clear()
		end
	else
		effect.Enabled = enabled
	end
end

local function setPresentationGroupEnabled(groupName: string, enabled: boolean)
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local presentation = if gameMap then gameMap:FindFirstChild(PRESENTATION_CONFIG.ROOT_NAME) else nil
	local group = if presentation then presentation:FindFirstChild(groupName) else nil
	if group == nil then
		return
	end
	for _, descendant in group:GetDescendants() do
		if
			descendant:IsA("ParticleEmitter")
			or descendant:IsA("Beam")
			or descendant:IsA("Trail")
			or descendant:IsA("Light")
		then
			setToggleableEnabled(descendant, enabled)
		end
	end
end

local function refreshPresentation(phase: RunOpeningPhase)
	local emergency = phase == PHASES.BLACKOUT or phase == PHASES.RESTORE_GENERATOR
	setPresentationGroupEnabled(PRESENTATION_CONFIG.EMERGENCY_LIGHTS_NAME, emergency)
	setPresentationGroupEnabled(PRESENTATION_CONFIG.POWERED_LIGHTS_NAME, not emergency)
end

local function pulseShieldPresentation()
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local presentation = if gameMap then gameMap:FindFirstChild(PRESENTATION_CONFIG.ROOT_NAME) else nil
	local anchor = if presentation
		then presentation:FindFirstChild(PRESENTATION_CONFIG.SHIELD_PULSE_ANCHOR_NAME, true)
		else nil
	if anchor == nil then
		return
	end
	for _, descendant in anchor:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			descendant:Emit(PRESENTATION_CONFIG.SHIELD_PULSE_EMIT_COUNT)
		end
	end
end

local function transitionTo(nextPhase: RunOpeningPhase, phaseEndsAt: number?): boolean
	if not RunOpeningRules.IsTransitionAllowed(currentSnapshot.phase, nextPhase) then
		return false
	end
	local snapshot: RunOpeningSnapshot = {
		phase = nextPhase,
		revision = currentSnapshot.revision + 1,
		phaseStartedAt = Workspace:GetServerTimeNow(),
		phaseEndsAt = phaseEndsAt,
	}
	currentSnapshot = snapshot
	publishSnapshot(snapshot)
	refreshPresentation(nextPhase)
	phaseChanged:Fire(snapshot)
	return true
end

local function waitUntil(targetAt: number, token: number, expectedPhase: RunOpeningPhase): boolean
	while Workspace:GetServerTimeNow() < targetAt do
		if token ~= lifecycleToken or not RunState.IsActive() or currentSnapshot.phase ~= expectedPhase then
			return false
		end
		local remaining = targetAt - Workspace:GetServerTimeNow()
		task.wait(math.min(CONFIG.SCHEDULE_POLL_SECONDS, math.max(0, remaining)))
	end
	return token == lifecycleToken and RunState.IsActive() and currentSnapshot.phase == expectedPhase
end

local function getGeneratorMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function getEmergencySpawnPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local authoredFolder = if gameMap then gameMap:FindFirstChild(FUEL_CONFIG.SPAWN_FOLDER_NAME) else nil
	if authoredFolder ~= nil then
		local markers = authoredFolder:GetChildren()
		table.sort(markers, function(a, b)
			return a.Name < b.Name
		end)
		for _, marker in markers do
			if marker:IsA("Attachment") then
				table.insert(positions, marker.WorldPosition)
			elseif marker:IsA("BasePart") then
				table.insert(positions, marker.Position)
			end
			if #positions >= FUEL_CONFIG.SPAWN_COUNT then
				break
			end
		end
	end

	local generatorMarker = getGeneratorMarker()
	while #positions < FUEL_CONFIG.SPAWN_COUNT and generatorMarker ~= nil do
		local offset = FUEL_CONFIG.FALLBACK_OFFSETS[#positions + 1]
		table.insert(positions, generatorMarker.CFrame:PointToWorldSpace(offset))
	end
	return positions
end

local function countLiveEmergencyItems(): number
	local count = 0
	local generatorMarker = getGeneratorMarker()
	local playableRadius = WorldGeometry.GetRevealRadius(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL)
	local bottomY = GameConfig.MAP_GENERATION.TERRAIN.BOTTOM_Y
	local topY = GameConfig.MAP_GENERATION.TERRAIN.TOP_Y + FUEL_CONFIG.LOST_ITEM_TOP_MARGIN_STUDS
	for item in emergencyItems do
		local position = item.Position
		local positionIsFinite = isFinite(position.X) and isFinite(position.Y) and isFinite(position.Z)
		local horizontalDistance = if positionIsFinite and generatorMarker ~= nil
			then (Vector2.new(item.Position.X, item.Position.Z) - Vector2.new(
				generatorMarker.Position.X,
				generatorMarker.Position.Z
			)).Magnitude
			else 0
		local outsidePlayableWorld = not positionIsFinite
			or position.Y < bottomY
			or position.Y > topY
			or horizontalDistance > playableRadius
		if
			item.Parent ~= nil
			and WorldItemSystem.GetItemType(item) == FUEL_CONFIG.ITEM_TYPE
			and not outsidePlayableWorld
		then
			count += 1
		else
			emergencyItems[item] = nil
			if item.Parent ~= nil and outsidePlayableWorld then
				WorldItemSystem.DestroyItem(item)
			end
		end
	end
	return count
end

local function spawnEmergencyItem(): boolean
	local positions = getEmergencySpawnPositions()
	if #positions == 0 then
		return false
	end
	local spawnIndex = ((nextEmergencySpawnIndex - 1) % #positions) + 1
	nextEmergencySpawnIndex = spawnIndex + 1
	local item = WorldItemSystem.SpawnRequiredOpeningItem(FUEL_CONFIG.ITEM_TYPE, positions[spawnIndex])
	if item == nil then
		return false
	end
	item:SetAttribute("OpeningFuelCell", true)
	local root = WorldItemSystem.GetItemRoot(item)
	if root ~= nil then
		local highlight = Instance.new("Highlight")
		highlight.Name = FUEL_CONFIG.HIGHLIGHT_NAME
		highlight.Adornee = root
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.FillColor = FUEL_CONFIG.HIGHLIGHT_COLOR
		highlight.FillTransparency = FUEL_CONFIG.HIGHLIGHT_FILL_TRANSPARENCY
		highlight.OutlineColor = FUEL_CONFIG.HIGHLIGHT_COLOR
		highlight.OutlineTransparency = FUEL_CONFIG.HIGHLIGHT_OUTLINE_TRANSPARENCY
		highlight.Parent = root
	end
	emergencyItems[item] = true
	return true
end

local function replenishEmergencyItems()
	local liveCount = countLiveEmergencyItems()
	local missingCount =
		RunOpeningRules.GetMissingEmergencyCellCount(FUEL_CONFIG.SPAWN_COUNT, consumedEmergencyCellCount, liveCount)
	for _ = 1, missingCount do
		if not spawnEmergencyItem() then
			warn("[RunOpeningSystem] Could not restore lost emergency fuel capacity; retrying")
			return
		end
	end
end

local function cleanupEmergencyItems()
	local items: { BasePart } = {}
	for item in emergencyItems do
		table.insert(items, item)
	end
	table.clear(emergencyItems)
	for _, item in items do
		if item.Parent ~= nil then
			WorldItemSystem.DestroyItem(item)
		end
	end
end

local function equipFallbackPickaxe(player: Player)
	if
		not LoadoutSystem.HasWeapon(player)
		and player:GetAttribute("EquippedSlot") ~= GameConfig.LOADOUT.PICKAXE_SLOT
	then
		LoadoutSystem.EquipSlot(player, GameConfig.LOADOUT.PICKAXE_SLOT)
	end
end

local function prepareFirstContactLoadouts()
	for _, player in Players:GetPlayers() do
		if not RunState.IsPlayerAliveInRun(player) then
			continue
		end
		CraftingSystem.TryCollectReadyWeaponOutput(player)
		if not LoadoutSystem.HasWeapon(player) and not fallbackGrantedByUserId[player.UserId] then
			if LoadoutSystem.EnsureEmergencyWeapon(player, CONFIG.EMERGENCY_WEAPON_ITEM_TYPE, true) then
				fallbackGrantedByUserId[player.UserId] = true
				player:SetAttribute(CONFIG.FALLBACK_GRANTED_ATTRIBUTE_NAME, true)
				OnboardingAnalyticsSystem.RecordWeaponAcquisition(player, "Fallback", CONFIG.EMERGENCY_WEAPON_ITEM_TYPE)
			end
		end
		equipFallbackPickaxe(player)
	end
end

local function startOpeningRaid(hostilesNotBefore: number): boolean
	if currentSnapshot.phase ~= PHASES.FIRST_CONTACT or firstContactResolved then
		return false
	end
	firstContactHostilesNotBefore = hostilesNotBefore
	return RaidDirector.StartOpeningFirstContact(hostilesNotBefore)
end

local function getFirstContactCompletionId(): string
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			local runId = player:GetAttribute("ActiveRunId")
			if type(runId) == "string" and runId ~= "" and #runId <= 96 then
				return runId
			end
		end
	end
	local jobId = if game.JobId ~= "" then game.JobId else "Studio"
	return `{jobId}:{currentSnapshot.revision}`
end

local function getConnectedParticipantUserIds(): { number }
	local userIds: { number } = {}
	for _, userId in RunState.GetParticipantUserIds() do
		if Players:GetPlayerByUserId(userId) ~= nil then
			table.insert(userIds, userId)
		end
	end
	return userIds
end

local function commitFirstContactCompletion(userIds: { number })
	local completionId = getFirstContactCompletionId()
	for _, userId in userIds do
		task.spawn(function()
			TutorialProgressSystem.CompleteFirstContactForUserId(userId, completionId)
		end)
	end
end

local function finishOpening(token: number)
	if
		token ~= lifecycleToken
		or not RunState.IsActive()
		or currentSnapshot.phase ~= PHASES.FIRST_CONTACT
		or not firstContactResolved
	then
		return
	end
	pulseShieldPresentation()
	if not waitUntil(Workspace:GetServerTimeNow() + getSuccessHoldSeconds(), token, PHASES.FIRST_CONTACT) then
		return
	end
	DayCycle.CompleteOpening()
	transitionTo(PHASES.NORMAL_RUN, nil)
	OnboardingAnalyticsSystem.RecordOpeningMilestone("Day2Reached")
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "ReachedDay2")
		end
	end
end

local function beginOpeningCompletion(grantCompletion: boolean, token: number)
	if
		token ~= lifecycleToken
		or not RunState.IsActive()
		or currentSnapshot.phase ~= PHASES.FIRST_CONTACT
		or firstContactResolved
	then
		return
	end
	firstContactResolved = true
	if grantCompletion then
		local completionUserIds = getConnectedParticipantUserIds()
		commitFirstContactCompletion(completionUserIds)
		OnboardingAnalyticsSystem.RecordOpeningMilestone("FirstContactCompleted")
		for _, userId in completionUserIds do
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil then
				OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "CompletedFirstContact")
			end
		end
	end
	task.spawn(finishOpening, token)
end

local function handleOpeningRaidOutcome(outcome: string)
	if currentSnapshot.phase ~= PHASES.FIRST_CONTACT or firstContactResolved then
		return
	end
	if outcome == "Aborted" then
		raidAbortCount += 1
	end
	local resolution = RunOpeningRules.ResolveRaidOutcome(outcome, raidAbortCount, CONFIG.RAID_RETRY_LIMIT)
	local token = lifecycleToken
	if resolution == "AdvanceWithReward" then
		beginOpeningCompletion(true, token)
	elseif resolution == "AdvanceWithoutReward" then
		beginOpeningCompletion(false, token)
	elseif resolution == "Retry" then
		local retryDelay =
			math.max(getRaidRetryDelaySeconds(), getRaidAbortedHoldSeconds() + CONFIG.SCHEDULE_POLL_SECONDS)
		task.delay(retryDelay, function()
			if token ~= lifecycleToken or currentSnapshot.phase ~= PHASES.FIRST_CONTACT then
				return
			end
			local hostilesNotBefore = Workspace:GetServerTimeNow() + getWarningSeconds() + getDropLeadSeconds()
			if not startOpeningRaid(hostilesNotBefore) then
				handleOpeningRaidOutcome("Aborted")
			end
		end)
	end
end

local function beginFirstContact(warningAt: number, hostilesNotBefore: number, token: number)
	if not waitUntil(warningAt, token, PHASES.PREPARATION) then
		return
	end
	prepareFirstContactLoadouts()
	if not transitionTo(PHASES.FIRST_CONTACT, nil) then
		return
	end
	RaidDirector.ConsumeOpeningFirstContactSchedule()
	OnboardingAnalyticsSystem.RecordOpeningMilestone("FirstContactStarted")
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "FirstContactStarted")
		end
	end
	if not startOpeningRaid(hostilesNotBefore) then
		handleOpeningRaidOutcome("Aborted")
	end
end

local function beginPreparation(): boolean
	if currentSnapshot.phase ~= PHASES.BLACKOUT and currentSnapshot.phase ~= PHASES.RESTORE_GENERATOR then
		return false
	end
	generatorReadyLatched = true
	cleanupEmergencyItems()
	local startedAt = Workspace:GetServerTimeNow()
	local fallbackAt, warningAt, hostilesNotBefore = RunOpeningRules.GetPreparationTimeline(
		startedAt,
		getPreparationSeconds(),
		getFallbackRemainingSeconds(),
		getWarningSeconds(),
		getDropLeadSeconds()
	)
	if not transitionTo(PHASES.PREPARATION, warningAt) then
		return false
	end
	OnboardingAnalyticsSystem.RecordOpeningMilestone("PowerRestored")
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "RestoredPower")
		end
	end
	firstContactHostilesNotBefore = hostilesNotBefore
	firstContactScheduled:Fire(warningAt, hostilesNotBefore)
	local token = lifecycleToken
	task.spawn(function()
		if waitUntil(fallbackAt, token, PHASES.PREPARATION) then
			prepareFirstContactLoadouts()
		end
	end)
	task.spawn(beginFirstContact, warningAt, hostilesNotBefore, token)
	return true
end

local function beginRunOpening()
	lifecycleToken += 1
	local token = lifecycleToken
	generatorReadyLatched = ShieldGenerator.GetLevel() >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
	firstContactHostilesNotBefore = nil
	firstContactResolved = false
	raidAbortCount = 0
	consumedEmergencyCellCount = 0
	nextEmergencySpawnIndex = 1
	table.clear(recoveryUsedByUserId)
	table.clear(recoveringByUserId)
	table.clear(fallbackGrantedByUserId)
	recoveryFuelDeployed = false
	for _, player in Players:GetPlayers() do
		player:SetAttribute("OpeningRecoveryUsed", false)
		player:SetAttribute("OpeningRecovering", false)
		player:SetAttribute(CONFIG.FALLBACK_GRANTED_ATTRIBUTE_NAME, false)
		player:SetAttribute(NOTICE_CONFIG.EMERGENCY_WEAPON_CLEAR_NOTICE_REVISION_ATTRIBUTE_NAME, 0)
	end
	cleanupEmergencyItems()
	local now = Workspace:GetServerTimeNow()
	currentSnapshot = {
		phase = PHASES.BLACKOUT,
		revision = currentSnapshot.revision + 1,
		phaseStartedAt = now,
		phaseEndsAt = now + getBlackoutSeconds(),
	}
	publishSnapshot(currentSnapshot)
	refreshPresentation(currentSnapshot.phase)
	phaseChanged:Fire(currentSnapshot)
	OnboardingAnalyticsSystem.RecordOpeningMilestone("RunStarted")
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "JoinedExpedition")
		end
	end
	replenishEmergencyItems()

	task.spawn(function()
		while
			token == lifecycleToken
			and RunState.IsActive()
			and (currentSnapshot.phase == PHASES.BLACKOUT or currentSnapshot.phase == PHASES.RESTORE_GENERATOR)
		do
			replenishEmergencyItems()
			task.wait(FUEL_CONFIG.LOST_ITEM_CHECK_SECONDS)
		end
	end)

	task.spawn(function()
		local endsAt = currentSnapshot.phaseEndsAt or now
		if not waitUntil(endsAt, token, PHASES.BLACKOUT) then
			return
		end
		if generatorReadyLatched or ShieldGenerator.GetLevel() >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL then
			beginPreparation()
		else
			transitionTo(PHASES.RESTORE_GENERATOR, nil)
		end
	end)
end

function RunOpeningSystem.GetSnapshot(): RunOpeningSnapshot
	return table.clone(currentSnapshot)
end

function RunOpeningSystem.GetPhase(): RunOpeningPhase
	return currentSnapshot.phase
end

function RunOpeningSystem.OnPhaseChanged(callback: (RunOpeningSnapshot) -> ()): RBXScriptConnection
	return phaseChanged.Event:Connect(callback)
end

function RunOpeningSystem.OnFirstContactScheduled(callback: (number, number) -> ()): RBXScriptConnection
	return firstContactScheduled.Event:Connect(callback)
end

function RunOpeningSystem.GetFirstContactHostilesNotBefore(): number?
	return firstContactHostilesNotBefore
end

function RunOpeningSystem.IsOpeningActive(): boolean
	return RunState.IsActive() and currentSnapshot.phase ~= PHASES.NORMAL_RUN
end

function RunOpeningSystem.IsVitalsProtected(): boolean
	return RunState.IsActive() and RunOpeningRules.ShouldProtectVitals(currentSnapshot.phase)
end

function RunOpeningSystem.TryBeginRecovery(player: Player): boolean
	local userId = player.UserId
	if
		currentSnapshot.phase ~= PHASES.FIRST_CONTACT
		or not RunState.IsParticipant(player)
		or player.Parent ~= Players
		or recoveryUsedByUserId[userId]
		or recoveringByUserId[userId]
	then
		return false
	end
	recoveryUsedByUserId[userId] = true
	recoveringByUserId[userId] = true
	player:SetAttribute("OpeningRecoveryUsed", true)
	player:SetAttribute("OpeningRecovering", true)
	return true
end

function RunOpeningSystem.ResolveRecovery(player: Player, recovered: boolean)
	local userId = player.UserId
	if not recoveringByUserId[userId] then
		return
	end
	recoveringByUserId[userId] = nil
	player:SetAttribute("OpeningRecovering", false)
	if recovered and player.Parent == Players and currentSnapshot.phase == PHASES.FIRST_CONTACT then
		equipFallbackPickaxe(player)
	end
end

function RunOpeningSystem.IsRecoveringUserId(userId: number): boolean
	return recoveringByUserId[userId] == true
end

function RunOpeningSystem.GetRecoveryCFrame(): CFrame?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local presentation = if gameMap then gameMap:FindFirstChild(RECOVERY_CONFIG.PRESENTATION_FOLDER_NAME) else nil
	local marker = if presentation then presentation:FindFirstChild(RECOVERY_CONFIG.SPAWN_NAME, true) else nil
	if marker ~= nil then
		if marker:IsA("Attachment") then
			return marker.WorldCFrame
		elseif marker:IsA("BasePart") then
			return marker.CFrame
		end
	end
	local generatorMarker = getGeneratorMarker()
	return if generatorMarker then CFrame.new(generatorMarker.Position + Vector3.new(0, 4, 0)) else nil
end

function RunOpeningSystem.Init()
	validateConfig()
	publishSnapshot(currentSnapshot)
	ShieldGenerator.OnPowerChanged(function(active, hasEverActivated)
		if
			not RunState.IsActive()
			or not RunOpeningRules.CanActivateOxygenReserve(
				currentSnapshot.phase,
				hasEverActivated,
				active,
				recoveryFuelDeployed
			)
		then
			return
		end
		recoveryFuelDeployed = true
		-- These are a single restart allowance, separate from startup replacement.
		for _ = 1, CONFIG.OXYGEN_RESERVE.RECOVERY_FUEL_CELL_COUNT do
			if not spawnEmergencyItem() then
				warn("[RunOpeningSystem] Could not place opening restart fuel")
			end
		end
	end)
	ShieldGenerator.OnLevelChanged(function(level)
		if level < GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL or not RunState.IsActive() then
			return
		end
		generatorReadyLatched = true
		if currentSnapshot.phase == PHASES.RESTORE_GENERATOR then
			beginPreparation()
		end
	end)
	ShieldGenerator.OnFuelAccepted(function(_player, itemType, _amount, item)
		if
			itemType == FUEL_CONFIG.ITEM_TYPE
			and emergencyItems[item]
			and (currentSnapshot.phase == PHASES.BLACKOUT or currentSnapshot.phase == PHASES.RESTORE_GENERATOR)
		then
			emergencyItems[item] = nil
			consumedEmergencyCellCount += 1
		end
	end)
	RaidDirector.OnRaidFinished(function(_raidId, raidNumber, outcome)
		if raidNumber == 1 then
			handleOpeningRaidOutcome(outcome)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		recoveringByUserId[player.UserId] = nil
		player:SetAttribute("OpeningRecovering", false)
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			beginRunOpening()
		elseif state == "Won" or state == "Lost" then
			lifecycleToken += 1
			cleanupEmergencyItems()
			table.clear(recoveringByUserId)
		end
	end)
end

return RunOpeningSystem
