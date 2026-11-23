--!strict

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassStockRules = require(ReplicatedStorage.Shared.Modules.ClassStockRules)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local QuestRules = require(ReplicatedStorage.Shared.Modules.QuestRules)
local DailyRewardRules = require(ReplicatedStorage.Shared.Modules.DailyRewardRules)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local RunSettlementRules = require(ReplicatedStorage.Shared.Modules.RunSettlementRules)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local ProfileStore = require(ServerScriptService.ServerShared.Vendor.ProfileStore)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local ReturnWaypointConfig = require(ReplicatedStorage.Shared.Config.ReturnWaypointConfig)
local CoinFlowAnalytics = require(script.Parent.Parent.Analytics.CoinFlowAnalytics)
local ProfileMutationRules = require(script.Parent.ProfileMutationRules)
local ProfileTemplate = require(script.Parent.ProfileTemplate)

type PlayerProfileData = ProfileTemplate.PlayerProfileData
type PlayerSettings = ProfileTemplate.PlayerSettings
type SettingName =
	"ReducedHudMotion"
	| "MusicVolume"
	| "SoundEffectsVolume"
	| "PerformanceMode"
	| "CameraShake"
	| "CameraSensitivity"
	| "ReturnWaypoint"
export type SettingsSaveMarker = { settings: PlayerSettings }
type SaveMarker = string | SettingsSaveMarker

export type ProfileSnapshot = {
	revision: number,
	ready: boolean,
	starDust: number,
	runsPlayed: number,
	wins: number,
	bestDay: number,
	totalRescues: number,
	totalEnemyKills: number,
	reducedHudMotion: boolean,
	musicVolume: number,
	soundEffectsVolume: number,
	performanceMode: boolean,
	cameraShake: boolean,
	cameraSensitivity: number,
	returnWaypoint: boolean,
}

export type ClassSnapshot = ClassRules.ClassSnapshot

export type PendingRunRecap = RunSettlementRules.PendingRunRecap
export type SettlementReceipt = RunSettlementRules.SettlementReceipt

export type FirstContactCompletionReceipt = {
	kind: string,
	version: number,
	completionId: string,
}

local PROFILE = GameConfig.FOUNDATION.PROFILE
local SETTINGS = GameConfig.FOUNDATION.SETTINGS
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local Packets = FoundationNetwork.Packets
local SETTINGS_BY_ACTION: { [number]: SettingName } = {
	[FoundationNetwork.SettingsAction.SetReducedHudMotion] = "ReducedHudMotion",
	[FoundationNetwork.SettingsAction.SetMusicVolume] = "MusicVolume",
	[FoundationNetwork.SettingsAction.SetSoundEffectsVolume] = "SoundEffectsVolume",
	[FoundationNetwork.SettingsAction.SetPerformanceMode] = "PerformanceMode",
	[FoundationNetwork.SettingsAction.SetCameraShake] = "CameraShake",
	[FoundationNetwork.SettingsAction.SetCameraSensitivity] = "CameraSensitivity",
	[FoundationNetwork.SettingsAction.SetReturnWaypoint] = "ReturnWaypoint",
}
local PENDING_RECAP_CLEARED_SAVE_MARKER_PREFIX = "PendingRunRecapCleared:"
local PENDING_RECAP_SAVE_MARKER_PREFIX = "PendingRunRecap:"
local CLASS_REVISION_SAVE_MARKER_PREFIX = "ClassRevision:"
local INDEX_REVISION_SAVE_MARKER_PREFIX = "IndexRevision:"
-- One marker per purchase and per code, never a revision: receipts and code
-- redeems can each change the Shop table while an earlier save is pending.
local SHOP_RECEIPT_SAVE_MARKER_PREFIX = "ShopReceipt:"
local SHOP_CODE_SAVE_MARKER_PREFIX = "ShopCode:"
-- A claimed daily quest: QuestClaim:<day>:<questId>.
local QUEST_CLAIM_SAVE_MARKER_PREFIX = "QuestClaim:"
-- A Daily Rewards claim: DailyClaim:<utc day>.
local DAILY_CLAIM_SAVE_MARKER_PREFIX = "DailyClaim:"
-- A received gift applied (by gift id), and a buyer's saved gift intent.
local SHOP_GIFT_SAVE_MARKER_PREFIX = "ShopGift:"
local SHOP_GIFT_INTENT_SAVE_MARKER_PREFIX = "ShopGiftIntent:"
-- A gift receipt tied to its recipient before the message is sent.
local SHOP_GIFT_BIND_SAVE_MARKER_PREFIX = "ShopGiftBind:"
-- Profile message kinds owned by other server modules (shop gifts).
local profileMessageHandlers: { (Player, any, () -> ()) -> boolean } = {}
local TUTORIAL_OBSERVED_SAVE_MARKER_PREFIX = "TutorialObserved:"
local rawStore = ProfileStore.New(PROFILE.STORE_NAME, ProfileTemplate.Create())
local profileStore = if RunService:IsStudio() then rawStore.Mock else rawStore

local PlayerDataService = {}

local profiles: { [Player]: any } = {}
local profileSessionIds: { [Player]: number } = {}
local nextProfileSessionId = 0
local revisions: { [Player]: number } = {}
local loadStartedAt: { [Player]: number } = {}
local lastSettingsRequestAt: { [Player]: number } = {}
local settingsSaveTokens: { [Player]: number } = {}
local pendingSettingsNames: { [Player]: { [SettingName]: boolean } } = {}
local confirmingSettlementMessageRunIds: { [Player]: { [string]: boolean } } = {}
local confirmingFirstContactMessage: { [Player]: boolean } = {}
local readySignal = Instance.new("BindableEvent")
local snapshotChangedSignal = Instance.new("BindableEvent")
local initialized = false

local VALID_TUTORIAL_STATUS = {
	NotStarted = true,
	Active = true,
	Completed = true,
	Skipped = true,
}

local VALID_REWARD_STATE = {
	Eligible = true,
	Granted = true,
	Forfeited = true,
}

-- Roblox keeps only the CustomField01-03 keys (Enum.AnalyticsCustomFieldKeys names) and
-- silently drops any other key, so the detail always goes in CustomField01.
local function logSaveHealth(player: Player, eventName: string, detail: string)
	if RunService:IsStudio() or player.Parent ~= Players then
		return
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, 1, { CustomField01 = detail })
	end)
end

local function finiteInteger(value: any, minimum: number, maximum: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return minimum
	end
	return math.clamp(math.floor(value), minimum, maximum)
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function normalizeVolume(value: any, default: number): number
	return if isFiniteNumber(value)
		then math.clamp(value :: number, SETTINGS.MIN_VOLUME, SETTINGS.MAX_VOLUME)
		else default
end

-- The allowed range of a numeric setting, or nil for an On / Off one.
local function numericRange(setting: SettingName): (number?, number?)
	if setting == "MusicVolume" or setting == "SoundEffectsVolume" then
		return SETTINGS.MIN_VOLUME, SETTINGS.MAX_VOLUME
	elseif setting == "CameraSensitivity" then
		return SETTINGS.MIN_CAMERA_SENSITIVITY, SETTINGS.MAX_CAMERA_SENSITIVITY
	end
	return nil, nil
end

local function migrateData(data: { [any]: any }): boolean
	local version = finiteInteger(data.SchemaVersion, 0, 255)
	if version > PROFILE.SCHEMA_VERSION then
		return false
	end
	while version < PROFILE.SCHEMA_VERSION do
		if version == 0 then
			-- Pre-foundation profiles are reconciled against the v1 template below.
			version = 1
			data.SchemaVersion = version
		elseif version == 1 then
			-- Class state is reconciled after migration; unrelated Unlocks remain intact.
			version = 2
			data.SchemaVersion = version
		elseif version == 2 then
			-- Personal stock starts uninitialized; ownership and currency remain intact.
			version = 3
			data.SchemaVersion = version
		else
			return false
		end
	end
	return true
end

local function hasNewerSchema(data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	local rawVersion = data.SchemaVersion
	return type(rawVersion) == "number" and rawVersion == rawVersion and rawVersion > PROFILE.SCHEMA_VERSION
end

local function normalizeData(data: any): PlayerProfileData?
	local template = ProfileTemplate.Create()
	if type(data) ~= "table" then
		return template
	end
	if not migrateData(data) then
		return nil
	end

	if type(data.Currencies) ~= "table" then
		data.Currencies = template.Currencies
	end
	if type(data.Stats) ~= "table" then
		data.Stats = template.Stats
	end
	if type(data.Settings) ~= "table" then
		data.Settings = template.Settings
	end
	if type(data.Tutorial) ~= "table" then
		data.Tutorial = template.Tutorial
	end
	data.Classes = ClassRules.NormalizeProfileClasses(data.Classes)
	data.ClassShop = ClassStockRules.Normalize(data.ClassShop)
	if type(data.Unlocks) ~= "table" then
		data.Unlocks = {}
	end
	if type(data.RecentSettledRunIds) ~= "table" then
		data.RecentSettledRunIds = {}
	end
	if type(data.RecentAcknowledgedRunRecapIds) ~= "table" then
		data.RecentAcknowledgedRunRecapIds = {}
	end
	data.Index = IndexRules.Normalize(data.Index)
	data.Shop = ShopRules.Normalize(data.Shop)
	data.Quests = QuestRules.Normalize(data.Quests)
	data.DailyRewards = DailyRewardRules.Normalize(data.DailyRewards)

	data.SchemaVersion = PROFILE.SCHEMA_VERSION
	data.Currencies.StarDust = finiteInteger(data.Currencies.StarDust, 0, 9_000_000_000_000)
	data.Stats.RunsPlayed = finiteInteger(data.Stats.RunsPlayed, 0, 4_000_000_000)
	data.Stats.Wins = finiteInteger(data.Stats.Wins, 0, 4_000_000_000)
	data.Stats.BestDay = finiteInteger(data.Stats.BestDay, 0, 65535)
	data.Stats.TotalAstronautsReturned = finiteInteger(data.Stats.TotalAstronautsReturned, 0, 4_000_000_000)
	data.Stats.TotalEnemyKills = finiteInteger(data.Stats.TotalEnemyKills, 0, 4_000_000_000)
	data.Settings.ReducedHudMotion = data.Settings.ReducedHudMotion == true
	data.Settings.MusicVolume = normalizeVolume(data.Settings.MusicVolume, SETTINGS.DEFAULTS.MusicVolume)
	data.Settings.SoundEffectsVolume =
		normalizeVolume(data.Settings.SoundEffectsVolume, SETTINGS.DEFAULTS.SoundEffectsVolume)
	data.Settings.PerformanceMode = data.Settings.PerformanceMode == true
	-- "On" was never the saved default, so a save that has it on was the player's choice.
	-- This also covers saves from before the flag, which Reconcile fills with false.
	data.Settings.PerformanceModeChosen = data.Settings.PerformanceModeChosen == true or data.Settings.PerformanceMode
	data.Settings.CameraShake = data.Settings.CameraShake ~= false
	data.Settings.ReturnWaypoint = data.Settings.ReturnWaypoint ~= false
	data.Settings.CameraSensitivity = if isFiniteNumber(data.Settings.CameraSensitivity)
		then math.clamp(
			data.Settings.CameraSensitivity,
			SETTINGS.MIN_CAMERA_SENSITIVITY,
			SETTINGS.MAX_CAMERA_SENSITIVITY
		)
		else SETTINGS.DEFAULTS.CameraSensitivity
	data.Tutorial.Status = if VALID_TUTORIAL_STATUS[data.Tutorial.Status] then data.Tutorial.Status else "NotStarted"
	local tutorialVersion = finiteInteger(data.Tutorial.Version, 1, 255)
	local migratedTutorial = TutorialRules.MigratePersistedRecord(
		tutorialVersion,
		data.Tutorial.Status,
		finiteInteger(data.Tutorial.CompletedMask, 0, TUTORIAL.LEGACY_ALL_COMPLETED_MASK),
		finiteInteger(data.Tutorial.ObservedMask, 0, TUTORIAL.SAVED_OBSERVED_MASK),
		data.Tutorial.FirstContactComplete == true
	)
	data.Tutorial.Version = migratedTutorial.Version
	data.Tutorial.Status = migratedTutorial.Status
	data.Tutorial.CompletedMask = migratedTutorial.CompletedMask
	data.Tutorial.ObservedMask = migratedTutorial.ObservedMask
	data.Tutorial.FirstContactComplete = migratedTutorial.FirstContactComplete
	local rewardWasGranted = ProfileMutationRules.HasGrant(data, TUTORIAL.REWARD_GRANT_ID)
	if rewardWasGranted then
		data.Tutorial.FirstContactComplete = true
		data.Tutorial.ObservedMask = bit32.bor(data.Tutorial.ObservedMask, TUTORIAL.FIRST_CONTACT_OBSERVATION_BIT)
		data.Tutorial.CompletedMask = TUTORIAL.ALL_COMPLETED_MASK
		if data.Tutorial.Status ~= "Skipped" then
			data.Tutorial.Status = "Completed"
		end
		data.Tutorial.RewardState = "Granted"
	elseif data.Tutorial.Status == "Skipped" then
		data.Tutorial.RewardState = "Forfeited"
	elseif data.Tutorial.FirstContactComplete then
		-- A terminal record without the durable grant marker must reconcile the
		-- original TutorialV1 award exactly once after the profile is active.
		data.Tutorial.Status = "Completed"
		data.Tutorial.RewardState = "Eligible"
	else
		data.Tutorial.RewardState = if VALID_REWARD_STATE[data.Tutorial.RewardState]
			then data.Tutorial.RewardState
			else "Eligible"
	end

	local normalizedLedger: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, runId in data.RecentSettledRunIds do
		if type(runId) == "string" and #runId > 0 and #runId <= 96 and not seen[runId] then
			seen[runId] = true
			table.insert(normalizedLedger, runId)
			if #normalizedLedger >= PROFILE.SETTLEMENT_LEDGER_LIMIT then
				break
			end
		end
	end
	data.RecentSettledRunIds = normalizedLedger
	local normalizedRecapLedger: { string } = {}
	table.clear(seen)
	for _, runId in data.RecentAcknowledgedRunRecapIds do
		if type(runId) == "string" and #runId > 0 and #runId <= 96 and not seen[runId] then
			seen[runId] = true
			table.insert(normalizedRecapLedger, runId)
			if #normalizedRecapLedger >= PROFILE.SETTLEMENT_LEDGER_LIMIT then
				break
			end
		end
	end
	data.RecentAcknowledgedRunRecapIds = normalizedRecapLedger
	data.PendingRunRecap = RunSettlementRules.NormalizePendingRunRecap(data.PendingRunRecap)
	if
		data.PendingRunRecap ~= nil and ProfileMutationRules.HasAcknowledgedRunRecap(data, data.PendingRunRecap.runId)
	then
		data.PendingRunRecap = nil
	end

	return data :: PlayerProfileData
end

local function validReceipt(value: any): boolean
	return RunSettlementRules.NormalizeSettlementReceipt(value) ~= nil
end

local function validFirstContactReceipt(value: any): boolean
	return type(value) == "table"
		and value.kind == TUTORIAL.FIRST_CONTACT_RECEIPT_KIND
		and value.version == TUTORIAL.FIRST_CONTACT_RECEIPT_VERSION
		and type(value.completionId) == "string"
		and #value.completionId >= 1
		and #value.completionId <= 96
end

local function applyReceiptToData(data: PlayerProfileData, receipt: SettlementReceipt): boolean
	return ProfileMutationRules.ApplySettlement(data, receipt, PROFILE.SETTLEMENT_LEDGER_LIMIT)
end

local function applyFirstContactToData(data: PlayerProfileData): (boolean, boolean)
	return ProfileMutationRules.ApplyTutorialFirstContact(
		data,
		TUTORIAL.VERSION,
		TUTORIAL.ALL_COMPLETED_MASK,
		TUTORIAL.FIRST_CONTACT_OBSERVATION_BIT,
		TUTORIAL.REWARD_GRANT_ID,
		TUTORIAL.COMPLETION_REWARD_STAR_DUST
	)
end

local function setSafeAttributes(player: Player, data: PlayerProfileData?)
	player:SetAttribute("ProfileReady", data ~= nil)
	player:SetAttribute("StarDust", if data then data.Currencies.StarDust else 0)
	player:SetAttribute("Wins", if data then data.Stats.Wins else 0)
	player:SetAttribute("BestDay", if data then data.Stats.BestDay else 0)
	player:SetAttribute("TotalAstronautsReturned", if data then data.Stats.TotalAstronautsReturned else 0)
	player:SetAttribute("TotalEnemyKills", if data then data.Stats.TotalEnemyKills else 0)
	local settings = if data then data.Settings else SETTINGS.DEFAULTS
	player:SetAttribute("ReducedHudMotion", settings.ReducedHudMotion)
	player:SetAttribute("MusicVolume", settings.MusicVolume)
	player:SetAttribute("SoundEffectsVolume", settings.SoundEffectsVolume)
	-- Chosen goes first: the client reads it to decide whether PerformanceMode or the
	-- device default applies, so the other order flips a first "On" off for a moment.
	player:SetAttribute(
		SETTINGS.PERFORMANCE_MODE_CHOSEN_ATTRIBUTE,
		if data then data.Settings.PerformanceModeChosen else false
	)
	player:SetAttribute("PerformanceMode", settings.PerformanceMode)
	player:SetAttribute("CameraShake", settings.CameraShake)
	player:SetAttribute("CameraSensitivity", settings.CameraSensitivity)
	-- The setting's name, which PlayerSettingsClient and ReturnWaypointController both read.
	player:SetAttribute(ReturnWaypointConfig.ENABLED_ATTRIBUTE_NAME, settings.ReturnWaypoint)
	player:SetAttribute(
		GameConfig.CLASSES.ATTRIBUTES.EQUIPPED_CLASS_ID,
		if data then ClassRules.GetEquippedClassId(data.Classes) else GameConfig.CLASSES.DEFAULT_CLASS_ID
	)
	if data == nil then
		player:SetAttribute(GameConfig.CLASSES.ATTRIBUTES.MUTATION_PENDING, false)
	end
end

local function nextRevision(player: Player): number
	local revision = ((revisions[player] or 0) + 1) % 65536
	revisions[player] = revision
	return revision
end

function PlayerDataService.GetSnapshot(player: Player): ProfileSnapshot
	local profile = profiles[player]
	if profile == nil then
		return {
			revision = revisions[player] or 0,
			ready = false,
			starDust = 0,
			runsPlayed = 0,
			wins = 0,
			bestDay = 0,
			totalRescues = 0,
			totalEnemyKills = 0,
			reducedHudMotion = SETTINGS.DEFAULTS.ReducedHudMotion,
			musicVolume = SETTINGS.DEFAULTS.MusicVolume,
			soundEffectsVolume = SETTINGS.DEFAULTS.SoundEffectsVolume,
			performanceMode = SETTINGS.DEFAULTS.PerformanceMode,
			cameraShake = SETTINGS.DEFAULTS.CameraShake,
			cameraSensitivity = SETTINGS.DEFAULTS.CameraSensitivity,
			returnWaypoint = SETTINGS.DEFAULTS.ReturnWaypoint,
		}
	end

	local data = profile.Data :: PlayerProfileData
	return {
		revision = revisions[player] or 0,
		ready = true,
		starDust = data.Currencies.StarDust,
		runsPlayed = data.Stats.RunsPlayed,
		wins = data.Stats.Wins,
		bestDay = data.Stats.BestDay,
		totalRescues = data.Stats.TotalAstronautsReturned,
		totalEnemyKills = data.Stats.TotalEnemyKills,
		reducedHudMotion = data.Settings.ReducedHudMotion,
		musicVolume = data.Settings.MusicVolume,
		soundEffectsVolume = data.Settings.SoundEffectsVolume,
		performanceMode = data.Settings.PerformanceMode,
		cameraShake = data.Settings.CameraShake,
		cameraSensitivity = data.Settings.CameraSensitivity,
		returnWaypoint = data.Settings.ReturnWaypoint,
	}
end

function PlayerDataService.PublishSnapshot(player: Player)
	if player.Parent ~= Players then
		return
	end
	local profile = profiles[player]
	local data = if profile then profile.Data :: PlayerProfileData else nil
	nextRevision(player)
	setSafeAttributes(player, data)
	local snapshot = PlayerDataService.GetSnapshot(player)
	Packets.ProfileSnapshot.sendTo(snapshot, player)
	snapshotChangedSignal:Fire(player, snapshot)
end

function PlayerDataService.OnSnapshotChanged(callback: (Player, ProfileSnapshot) -> ()): RBXScriptConnection
	return snapshotChangedSignal.Event:Connect(callback)
end

function PlayerDataService.IsReady(player: Player): boolean
	return profiles[player] ~= nil
end

function PlayerDataService.AwaitReady(player: Player, timeoutSeconds: number?): boolean
	if profiles[player] ~= nil then
		return true
	end
	local deadline = os.clock() + (timeoutSeconds or PROFILE.LOAD_TIMEOUT_SECONDS)
	while player.Parent == Players and profiles[player] == nil and os.clock() < deadline do
		task.wait(PROFILE.READY_POLL_SECONDS)
	end
	return profiles[player] ~= nil
end

function PlayerDataService.GetProfileData(player: Player): PlayerProfileData?
	local profile = profiles[player]
	return if profile then profile.Data :: PlayerProfileData else nil
end

function PlayerDataService.GetClassSnapshot(player: Player): ClassSnapshot
	local data = PlayerDataService.GetProfileData(player)
	return ClassRules.GetSnapshot(if data then data.Classes else nil)
end

function PlayerDataService.GetEquippedClassId(player: Player): string
	local data = PlayerDataService.GetProfileData(player)
	return ClassRules.GetEquippedClassId(if data then data.Classes else nil)
end

function PlayerDataService.MutateClassShop(
	player: Player,
	action: ClassRules.ShopAction,
	classId: string,
	expectedRevision: number,
	now: number,
	luckyAllowed: boolean,
	sample: () -> number,
	restricted: boolean
): (boolean, string, number, number?)
	local profile = profiles[player]
	local sessionId = profileSessionIds[player]
	if player.Parent ~= Players or profile == nil or sessionId == nil or not profile:IsActive() then
		return false, ClassRules.MutationResult.InvalidProfile, 0, nil
	end
	local data = profile.Data :: PlayerProfileData
	if player:GetAttribute(GameConfig.CLASSES.ATTRIBUTES.MUTATION_PENDING) == true then
		return false, ClassRules.MutationResult.Busy, data.Classes.Revision, sessionId
	end
	local changed, result =
		ClassRules.TryShopMutation(data, action, classId, expectedRevision, now, luckyAllowed, sample, restricted)
	if changed then
		player:SetAttribute(GameConfig.CLASSES.ATTRIBUTES.MUTATION_PENDING, true)
		PlayerDataService.PublishSnapshot(player)
	end
	return changed, result, data.Classes.Revision, sessionId
end

function PlayerDataService.IsClassMutationCurrent(player: Player, sessionId: number, classRevision: number): boolean
	local profile = profiles[player]
	if
		player.Parent ~= Players
		or profile == nil
		or not profile:IsActive()
		or profileSessionIds[player] ~= sessionId
	then
		return false
	end
	return (profile.Data :: PlayerProfileData).Classes.Revision == classRevision
end

function PlayerDataService.GetPendingRunRecap(player: Player): PendingRunRecap?
	local data = PlayerDataService.GetProfileData(player)
	local recap = if data then data.PendingRunRecap else nil
	return if recap then table.clone(recap) else nil
end

function PlayerDataService.AcknowledgePendingRunRecap(player: Player, runId: string): boolean
	local data = PlayerDataService.GetProfileData(player)
	return data ~= nil and ProfileMutationRules.AcknowledgePendingRunRecap(data, runId, PROFILE.SETTLEMENT_LEDGER_LIMIT)
end

-- Edits the live Index table and bumps its Revision when the mutator reports a
-- change. Never yields, so it is safe inside pickup callbacks.
function PlayerDataService.UpdateIndex(player: Player, mutator: (IndexRules.IndexData) -> boolean): boolean
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return false
	end
	local changed = mutator(data.Index)
	if changed then
		data.Index.Revision += 1
	end
	return changed
end

-- Opening a NEW Index card in the lobby: clears the tag and pays its once-only `coins` in one
-- non-yielding mutation (ProfileMutationRules.MarkIndexSeen). Returns whether the tag changed
-- and the Coins paid. The caller tags the coin change and publishes the snapshot.
function PlayerDataService.MarkIndexSeen(player: Player, entryId: string, coins: number): (boolean, number)
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return false, 0
	end
	return ProfileMutationRules.MarkIndexSeen(data, entryId, coins)
end

function PlayerDataService.GetIndexRevision(player: Player): number?
	local data = PlayerDataService.GetProfileData(player)
	return if data then data.Index.Revision else nil
end

function PlayerDataService.GetIndexSaveMarker(revision: number): string
	return `{INDEX_REVISION_SAVE_MARKER_PREFIX}{revision}`
end

-- Edits the live profile for daily quests (docs/specs/lobby-quests.md): the
-- mutator gets the whole profile (coins in Currencies, the rest in Quests) and
-- returns whether it changed anything. Never yields.
function PlayerDataService.UpdateQuests(player: Player, mutator: (PlayerProfileData) -> boolean): boolean
	local profile = profiles[player]
	if player.Parent ~= Players or profile == nil or not profile:IsActive() then
		return false
	end
	return mutator(profile.Data :: PlayerProfileData)
end

function PlayerDataService.GetQuestClaimMarker(day: number, questId: string): string
	return `{QUEST_CLAIM_SAVE_MARKER_PREFIX}{day}:{questId}`
end

-- Edits the live profile for Daily Rewards (docs/specs/lobby-daily-rewards.md): the
-- mutator gets the whole profile (coins in Currencies, Lucky Rerolls in Shop, the class
-- in Classes, the track in DailyRewards) and returns whether it changed anything.
-- Never yields.
function PlayerDataService.UpdateDailyRewards(player: Player, mutator: (PlayerProfileData) -> boolean): boolean
	local profile = profiles[player]
	if player.Parent ~= Players or profile == nil or not profile:IsActive() then
		return false
	end
	return mutator(profile.Data :: PlayerProfileData)
end

function PlayerDataService.GetDailyClaimMarker(day: number): string
	return `{DAILY_CLAIM_SAVE_MARKER_PREFIX}{day}`
end

-- Edits the live profile for the lobby shop: the mutator gets the whole profile
-- (coins live in Currencies, the rest in Shop) and returns whether it changed
-- anything. Never yields; callers confirm the save with a shop marker.
function PlayerDataService.UpdateShop(player: Player, mutator: (PlayerProfileData) -> boolean): boolean
	local profile = profiles[player]
	if player.Parent ~= Players or profile == nil or not profile:IsActive() then
		return false
	end
	return mutator(profile.Data :: PlayerProfileData)
end

function PlayerDataService.GetShopReceiptMarker(purchaseId: string): string
	return `{SHOP_RECEIPT_SAVE_MARKER_PREFIX}{purchaseId}`
end

function PlayerDataService.GetShopCodeMarker(code: string): string
	return `{SHOP_CODE_SAVE_MARKER_PREFIX}{code}`
end

function PlayerDataService.GetShopGiftMarker(giftId: string): string
	return `{SHOP_GIFT_SAVE_MARKER_PREFIX}{giftId}`
end

function PlayerDataService.GetShopGiftIntentMarker(intentId: string): string
	return `{SHOP_GIFT_INTENT_SAVE_MARKER_PREFIX}{intentId}`
end

function PlayerDataService.GetShopGiftBindMarker(purchaseId: string): string
	return `{SHOP_GIFT_BIND_SAVE_MARKER_PREFIX}{purchaseId}`
end

-- Registers a profile message kind owned by another server module. The
-- handler returns true when the message is its kind. It may yield, and calls
-- `processed` once its change to the profile is made, so both save together.
function PlayerDataService.OnProfileMessage(handler: (Player, any, () -> ()) -> boolean)
	table.insert(profileMessageHandlers, handler)
end

function PlayerDataService.UpdateTutorial(player: Player, mutator: (any) -> boolean): boolean
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return false
	end
	local changed = mutator(data.Tutorial)
	if changed then
		PlayerDataService.PublishSnapshot(player)
	end
	return changed
end

local function setSetting(player: Player, setting: SettingName, value: any): boolean
	local minimum, maximum = numericRange(setting)
	if minimum ~= nil and maximum ~= nil then
		if not isFiniteNumber(value) or value < minimum or value > maximum then
			return false
		end
	elseif type(value) ~= "boolean" then
		return false
	end
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return false
	end
	-- Flipping Performance Mode to its saved value still records the choice, because
	-- the effective value before a choice is the device's default, not the saved one.
	local firstPerformanceChoice = setting == "PerformanceMode" and not data.Settings.PerformanceModeChosen
	if data.Settings[setting] == value and not firstPerformanceChoice then
		return false
	end
	if setting == "ReducedHudMotion" then
		data.Settings.ReducedHudMotion = value :: boolean
	elseif setting == "MusicVolume" then
		data.Settings.MusicVolume = value :: number
	elseif setting == "SoundEffectsVolume" then
		data.Settings.SoundEffectsVolume = value :: number
	elseif setting == "PerformanceMode" then
		data.Settings.PerformanceMode = value :: boolean
		data.Settings.PerformanceModeChosen = true
	elseif setting == "CameraShake" then
		data.Settings.CameraShake = value :: boolean
	elseif setting == "CameraSensitivity" then
		data.Settings.CameraSensitivity = value :: number
	elseif setting == "ReturnWaypoint" then
		data.Settings.ReturnWaypoint = value :: boolean
	end
	PlayerDataService.PublishSnapshot(player)
	return true
end

function PlayerDataService.SetReducedHudMotion(player: Player, enabled: boolean): boolean
	return setSetting(player, "ReducedHudMotion", enabled)
end

-- Whether a once-only grant was already paid; nil while the profile isn't loaded. For callers
-- that must know before granting (to tag the coin change only when Coins will move).
function PlayerDataService.HasStarDustGrant(player: Player, grantId: string): boolean?
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return nil
	end
	return ProfileMutationRules.HasGrant(data, grantId)
end

function PlayerDataService.GrantStarDustOnce(player: Player, grantId: string, amount: number): boolean
	local data = PlayerDataService.GetProfileData(player)
	if data == nil or #grantId < 1 or #grantId > 64 then
		return false
	end
	local normalizedAmount = finiteInteger(amount, 0, 4_000_000_000)
	if not ProfileMutationRules.GrantStarDustOnce(data, grantId, normalizedAmount) then
		return false
	end
	PlayerDataService.PublishSnapshot(player)
	return true
end

function PlayerDataService.CreateFirstContactCompletionReceipt(completionId: string): FirstContactCompletionReceipt?
	local receipt = {
		kind = TUTORIAL.FIRST_CONTACT_RECEIPT_KIND,
		version = TUTORIAL.FIRST_CONTACT_RECEIPT_VERSION,
		completionId = completionId,
	}
	return if validFirstContactReceipt(receipt) then receipt else nil
end

function PlayerDataService.ApplyFirstContactCompletion(player: Player): (boolean, boolean)
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return false, false
	end
	local changed, rewardGranted = applyFirstContactToData(data)
	if rewardGranted then
		CoinFlowAnalytics.Tag(
			player,
			AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
			AnalyticsConfig.ECONOMY.SKUS.TutorialReward
		)
	end
	if changed then
		PlayerDataService.PublishSnapshot(player)
	end
	return changed, rewardGranted
end

-- Marks the tutorial Skipped (docs/specs/skip-tutorial.md). The caller confirms the save with the
-- "TutorialSkipped" marker.
function PlayerDataService.ApplyTutorialSkip(player: Player): boolean
	local data = PlayerDataService.GetProfileData(player)
	if data == nil or data.Tutorial.Status == "Skipped" then
		return false
	end
	-- First Contact already earned the reward but it isn't paid yet (the game server pays on its
	-- next sync). A Skipped record forfeits anything unpaid, so pay it first.
	if data.Tutorial.FirstContactComplete and not ProfileMutationRules.HasGrant(data, TUTORIAL.REWARD_GRANT_ID) then
		local _, rewardGranted = applyFirstContactToData(data)
		if rewardGranted then
			CoinFlowAnalytics.Tag(
				player,
				AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
				AnalyticsConfig.ECONOMY.SKUS.TutorialReward
			)
		end
	end
	if not ProfileMutationRules.ApplyTutorialSkip(data, TUTORIAL.REWARD_GRANT_ID) then
		return false
	end
	PlayerDataService.PublishSnapshot(player)
	return true
end

function PlayerDataService.ApplySettlementReceipt(player: Player, receipt: SettlementReceipt): boolean
	if not validReceipt(receipt) then
		return false
	end
	local data = PlayerDataService.GetProfileData(player)
	if data == nil or not applyReceiptToData(data, receipt) then
		return false
	end
	CoinFlowAnalytics.Tag(
		player,
		AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
		AnalyticsConfig.ECONOMY.SKUS.RunSettlement
	)
	PlayerDataService.PublishSnapshot(player)
	return true
end

local function savedDataHasMarker(lastSavedData: any, marker: SaveMarker?): boolean
	if marker == nil then
		return type(lastSavedData) == "table"
	end
	if type(lastSavedData) ~= "table" then
		return false
	end
	if type(marker) == "table" then
		local savedSettings = lastSavedData.Settings
		local expected = marker.settings
		return type(savedSettings) == "table"
			and savedSettings.ReducedHudMotion == expected.ReducedHudMotion
			and savedSettings.MusicVolume == expected.MusicVolume
			and savedSettings.SoundEffectsVolume == expected.SoundEffectsVolume
			and savedSettings.PerformanceMode == expected.PerformanceMode
			and savedSettings.PerformanceModeChosen == expected.PerformanceModeChosen
			and savedSettings.CameraShake == expected.CameraShake
			and savedSettings.CameraSensitivity == expected.CameraSensitivity
			and savedSettings.ReturnWaypoint == expected.ReturnWaypoint
	end
	if string.sub(marker, 1, 6) == "Grant:" then
		return type(lastSavedData.Unlocks) == "table" and lastSavedData.Unlocks[marker] == true
	end
	if string.sub(marker, 1, 13) == "TutorialMask:" then
		local expectedMask = tonumber(string.sub(marker, 14))
		return expectedMask ~= nil
			and type(lastSavedData.Tutorial) == "table"
			and bit32.band(lastSavedData.Tutorial.CompletedMask or 0, expectedMask) == expectedMask
	end
	if string.sub(marker, 1, #TUTORIAL_OBSERVED_SAVE_MARKER_PREFIX) == TUTORIAL_OBSERVED_SAVE_MARKER_PREFIX then
		local expectedMask = tonumber(string.sub(marker, #TUTORIAL_OBSERVED_SAVE_MARKER_PREFIX + 1))
		return expectedMask ~= nil
			and type(lastSavedData.Tutorial) == "table"
			and bit32.band(lastSavedData.Tutorial.ObservedMask or 0, expectedMask) == expectedMask
	end
	if marker == "TutorialSkipped" then
		return type(lastSavedData.Tutorial) == "table"
			and lastSavedData.Tutorial.Status == "Skipped"
			and TutorialRules.IsTerminalRewardState(lastSavedData.Tutorial.RewardState)
	end
	-- First Contact finished after a skip: the saved copy must carry the milestone too, not just the
	-- Skipped status an earlier save already had (docs/specs/skip-tutorial.md).
	if marker == "TutorialSkippedFirstContact" then
		return type(lastSavedData.Tutorial) == "table"
			and lastSavedData.Tutorial.Status == "Skipped"
			and lastSavedData.Tutorial.FirstContactComplete == true
			and TutorialRules.IsTerminalRewardState(lastSavedData.Tutorial.RewardState)
	end
	if marker == "TutorialCompleted" then
		return type(lastSavedData.Tutorial) == "table"
			and lastSavedData.Tutorial.Status == "Completed"
			and lastSavedData.Tutorial.FirstContactComplete == true
			and TutorialRules.IsTerminalRewardState(lastSavedData.Tutorial.RewardState)
	end
	if string.sub(marker, 1, #PENDING_RECAP_CLEARED_SAVE_MARKER_PREFIX) == PENDING_RECAP_CLEARED_SAVE_MARKER_PREFIX then
		local runId = string.sub(marker, #PENDING_RECAP_CLEARED_SAVE_MARKER_PREFIX + 1)
		local pendingRecap = lastSavedData.PendingRunRecap
		return runId ~= ""
			and type(lastSavedData.RecentAcknowledgedRunRecapIds) == "table"
			and table.find(lastSavedData.RecentAcknowledgedRunRecapIds, runId) ~= nil
			and (type(pendingRecap) ~= "table" or pendingRecap.runId ~= runId)
	end
	if string.sub(marker, 1, #PENDING_RECAP_SAVE_MARKER_PREFIX) == PENDING_RECAP_SAVE_MARKER_PREFIX then
		local runId = string.sub(marker, #PENDING_RECAP_SAVE_MARKER_PREFIX + 1)
		local pendingRecap = lastSavedData.PendingRunRecap
		return runId ~= ""
			and (
				(type(pendingRecap) == "table" and pendingRecap.runId == runId)
				or (
					type(lastSavedData.RecentAcknowledgedRunRecapIds) == "table"
					and table.find(lastSavedData.RecentAcknowledgedRunRecapIds, runId) ~= nil
				)
			)
	end
	if string.sub(marker, 1, #INDEX_REVISION_SAVE_MARKER_PREFIX) == INDEX_REVISION_SAVE_MARKER_PREFIX then
		-- Any save that carried this revision or a later one holds the write.
		local expectedRevision = tonumber(string.sub(marker, #INDEX_REVISION_SAVE_MARKER_PREFIX + 1))
		local savedIndex = lastSavedData.Index
		return expectedRevision ~= nil
			and type(savedIndex) == "table"
			and type(savedIndex.Revision) == "number"
			and savedIndex.Revision >= expectedRevision
	end
	if string.sub(marker, 1, #SHOP_RECEIPT_SAVE_MARKER_PREFIX) == SHOP_RECEIPT_SAVE_MARKER_PREFIX then
		return ShopRules.SavedHasReceipt(lastSavedData.Shop, string.sub(marker, #SHOP_RECEIPT_SAVE_MARKER_PREFIX + 1))
	end
	if string.sub(marker, 1, #QUEST_CLAIM_SAVE_MARKER_PREFIX) == QUEST_CLAIM_SAVE_MARKER_PREFIX then
		local day, questId = string.match(string.sub(marker, #QUEST_CLAIM_SAVE_MARKER_PREFIX + 1), "^(%-?%d+):(.+)$")
		local dayNumber = tonumber(day)
		return dayNumber ~= nil
			and questId ~= nil
			and QuestRules.SavedHasClaim(lastSavedData.Quests, dayNumber, questId)
	end
	if string.sub(marker, 1, #DAILY_CLAIM_SAVE_MARKER_PREFIX) == DAILY_CLAIM_SAVE_MARKER_PREFIX then
		local day = tonumber(string.sub(marker, #DAILY_CLAIM_SAVE_MARKER_PREFIX + 1))
		return day ~= nil and DailyRewardRules.SavedHasClaim(lastSavedData.DailyRewards, day)
	end
	if string.sub(marker, 1, #SHOP_CODE_SAVE_MARKER_PREFIX) == SHOP_CODE_SAVE_MARKER_PREFIX then
		return ShopRules.SavedHasCode(lastSavedData.Shop, string.sub(marker, #SHOP_CODE_SAVE_MARKER_PREFIX + 1))
	end
	if string.sub(marker, 1, #SHOP_GIFT_INTENT_SAVE_MARKER_PREFIX) == SHOP_GIFT_INTENT_SAVE_MARKER_PREFIX then
		return ShopRules.SavedHasGiftIntent(
			lastSavedData.Shop,
			string.sub(marker, #SHOP_GIFT_INTENT_SAVE_MARKER_PREFIX + 1)
		)
	end
	if string.sub(marker, 1, #SHOP_GIFT_BIND_SAVE_MARKER_PREFIX) == SHOP_GIFT_BIND_SAVE_MARKER_PREFIX then
		return ShopRules.SavedHasGiftBinding(
			lastSavedData.Shop,
			string.sub(marker, #SHOP_GIFT_BIND_SAVE_MARKER_PREFIX + 1)
		)
	end
	if string.sub(marker, 1, #SHOP_GIFT_SAVE_MARKER_PREFIX) == SHOP_GIFT_SAVE_MARKER_PREFIX then
		return ShopRules.SavedHasGift(lastSavedData.Shop, string.sub(marker, #SHOP_GIFT_SAVE_MARKER_PREFIX + 1))
	end
	if string.sub(marker, 1, #CLASS_REVISION_SAVE_MARKER_PREFIX) == CLASS_REVISION_SAVE_MARKER_PREFIX then
		local expectedRevision = tonumber(string.sub(marker, #CLASS_REVISION_SAVE_MARKER_PREFIX + 1))
		return expectedRevision ~= nil
			and type(lastSavedData.Classes) == "table"
			and lastSavedData.Classes.Revision == expectedRevision
	end
	return type(lastSavedData.RecentSettledRunIds) == "table"
		and table.find(lastSavedData.RecentSettledRunIds, marker) ~= nil
end

-- True when the last completed save already carries the marker, e.g. an autosave.
function PlayerDataService.HasSavedMarker(player: Player, marker: string): boolean
	local profile = profiles[player]
	return profile ~= nil and savedDataHasMarker(profile.LastSavedData, marker)
end

function PlayerDataService.ConfirmClassRevision(player: Player, sessionId: number, classRevision: number): boolean
	if not PlayerDataService.IsClassMutationCurrent(player, sessionId, classRevision) then
		return false
	end
	local confirmed = PlayerDataService.SaveAndConfirm(player, `{CLASS_REVISION_SAVE_MARKER_PREFIX}{classRevision}`)
	if not confirmed or not PlayerDataService.IsClassMutationCurrent(player, sessionId, classRevision) then
		return false
	end
	player:SetAttribute(GameConfig.CLASSES.ATTRIBUTES.MUTATION_PENDING, false)
	return true
end

function PlayerDataService.SaveAndConfirm(player: Player, marker: SaveMarker?, timeoutSeconds: number?): boolean
	local profile = profiles[player]
	if profile == nil or not profile:IsActive() then
		return false
	end

	local saved = false
	local connection = profile.OnAfterSave:Connect(function(lastSavedData: any)
		if savedDataHasMarker(lastSavedData, marker) then
			saved = true
		end
	end)
	profile:Save()
	local deadline = os.clock() + (timeoutSeconds or PROFILE.SAVE_CONFIRM_TIMEOUT_SECONDS)
	while not saved and profile:IsActive() and os.clock() < deadline do
		task.wait(PROFILE.SAVE_CONFIRM_POLL_SECONDS)
	end
	connection:Disconnect()
	return saved and savedDataHasMarker(profile.LastSavedData, marker)
end

function PlayerDataService.MessageSettlementAsync(userId: number, receipt: SettlementReceipt): boolean
	if userId <= 0 or not validReceipt(receipt) then
		return false
	end
	local ok, result = pcall(function()
		return profileStore:MessageAsync(`{PROFILE.KEY_PREFIX}{userId}`, receipt)
	end)
	return ok and result == true
end

-- Sends a shop gift to a profile wherever it is: this server, another, or
-- offline. The recipient's server applies it once (ShopGifts).
function PlayerDataService.MessageShopGiftAsync(userId: number, message: any): boolean
	if userId <= 0 or userId % 1 ~= 0 or not ShopRules.IsGiftMessage(message) then
		return false
	end
	local ok, result = pcall(function()
		return profileStore:MessageAsync(`{PROFILE.KEY_PREFIX}{userId}`, message)
	end)
	return ok and result == true
end

function PlayerDataService.MessageFirstContactCompletionAsync(
	userId: number,
	receipt: FirstContactCompletionReceipt
): boolean
	if userId <= 0 or not validFirstContactReceipt(receipt) then
		return false
	end
	local ok, result = pcall(function()
		return profileStore:MessageAsync(`{PROFILE.KEY_PREFIX}{userId}`, receipt)
	end)
	return ok and result == true
end

local function logConfirmedMessageSettlement(player: Player, receipt: SettlementReceipt)
	if RunService:IsStudio() or player.Parent ~= Players then
		return
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, "RunMessageSaveConfirmed", 1, {
			CustomField01 = receipt.result,
		})
		AnalyticsService:LogFunnelStepEvent(player, "MoonRun", receipt.runId, 2, "RunDataSealed", {})
	end)
end

local function confirmSettlementMessage(player: Player, profile: any, receipt: SettlementReceipt)
	local pending = confirmingSettlementMessageRunIds[player]
	if pending == nil then
		pending = {}
		confirmingSettlementMessageRunIds[player] = pending
	end
	local confirmationKey = `{receipt.runId}:{receipt.version}`
	if pending[confirmationKey] then
		return
	end
	pending[confirmationKey] = true

	task.spawn(function()
		local failureLogged = false
		while player.Parent == Players and profiles[player] == profile and profile:IsActive() do
			local marker = if receipt.pendingRunRecap ~= nil
				then `{PENDING_RECAP_SAVE_MARKER_PREFIX}{receipt.runId}`
				else receipt.runId
			if PlayerDataService.SaveAndConfirm(player, marker) then
				logConfirmedMessageSettlement(player, receipt)
				break
			end
			if not failureLogged then
				failureLogged = true
				logSaveHealth(player, "RunMessageSaveRetry", receipt.result)
			end
			task.wait(PROFILE.SAVE_RETRY_SECONDS)
		end
		local activePending = confirmingSettlementMessageRunIds[player]
		if activePending == pending then
			activePending[confirmationKey] = nil
			if next(activePending) == nil then
				confirmingSettlementMessageRunIds[player] = nil
			end
		end
	end)
end

local function confirmFirstContactMessage(player: Player, profile: any)
	if confirmingFirstContactMessage[player] then
		return
	end
	confirmingFirstContactMessage[player] = true
	task.spawn(function()
		while player.Parent == Players and profiles[player] == profile and profile:IsActive() do
			local data = profile.Data :: PlayerProfileData
			-- A skip's own earlier save would satisfy "TutorialSkipped" without the milestone.
			local marker = if data.Tutorial.Status ~= "Skipped"
				then "TutorialCompleted"
				elseif data.Tutorial.FirstContactComplete then "TutorialSkippedFirstContact"
				else "TutorialSkipped"
			if PlayerDataService.SaveAndConfirm(player, marker) then
				break
			end
			logSaveHealth(player, "TutorialMessageSaveRetry", marker)
			task.wait(PROFILE.SAVE_RETRY_SECONDS)
		end
		confirmingFirstContactMessage[player] = nil
	end)
end

local function loadPlayer(player: Player)
	if profiles[player] ~= nil or loadStartedAt[player] ~= nil then
		return
	end
	loadStartedAt[player] = os.clock()
	setSafeAttributes(player, nil)

	local profileKey = `{PROFILE.KEY_PREFIX}{player.UserId}`
	local loadDeadline = os.clock() + PROFILE.LOAD_TIMEOUT_SECONDS
	local profile = profileStore:StartSessionAsync(profileKey, {
		Cancel = function()
			return player.Parent ~= Players or os.clock() >= loadDeadline
		end,
	})
	local loadMilliseconds = (os.clock() - (loadStartedAt[player] or os.clock())) * 1000
	loadStartedAt[player] = nil
	if profile == nil then
		if not RunService:IsStudio() then
			pcall(function()
				AnalyticsService:LogCustomEvent(player, "ProfileLoadMilliseconds", loadMilliseconds, {
					CustomField01 = "Failed",
				})
			end)
		end
		if player.Parent == Players then
			player:Kick("Your mission profile could not be loaded. Please reconnect.")
		end
		readySignal:Fire(player, false)
		return
	end
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	if hasNewerSchema(profile.Data) then
		profile:EndSession()
		if player.Parent == Players then
			player:Kick("Your mission profile was created by a newer game version. Please reconnect after updating.")
		end
		readySignal:Fire(player, false)
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	local normalizedData = normalizeData(profile.Data)
	if normalizedData == nil then
		profile:EndSession()
		if player.Parent == Players then
			player:Kick("Your mission profile was created by a newer game version. Please reconnect after updating.")
		end
		readySignal:Fire(player, false)
		return
	end
	profile.Data = normalizedData
	profile.OnSessionEnd:Connect(function()
		if profiles[player] == profile then
			profiles[player] = nil
			profileSessionIds[player] = nil
			PlayerDataService.PublishSnapshot(player)
			readySignal:Fire(player, false)
			if player.Parent == Players then
				player:Kick("Your mission profile opened elsewhere. Please reconnect.")
			end
		end
	end)

	profiles[player] = profile
	nextProfileSessionId += 1
	profileSessionIds[player] = nextProfileSessionId
	-- Messages waiting for the player are applied below, before the first snapshot.
	CoinFlowAnalytics.Baseline(player, (profile.Data :: PlayerProfileData).Currencies.StarDust)
	profile:MessageHandler(function(message: any, processed: () -> ())
		if validReceipt(message) then
			local receipt = message :: SettlementReceipt
			local applied = applyReceiptToData(profile.Data :: PlayerProfileData, receipt)
			if
				not applied
				and not ProfileMutationRules.HasSettlement(profile.Data :: PlayerProfileData, receipt.runId)
			then
				return
			end
			-- Lock the durable message before starting any yielding confirmation work.
			-- Its removal and the profile mutation are committed by the same save.
			processed()
			if applied and player.Parent == Players then
				CoinFlowAnalytics.Tag(
					player,
					AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
					AnalyticsConfig.ECONOMY.SKUS.RunSettlement
				)
				PlayerDataService.PublishSnapshot(player)
			end
			confirmSettlementMessage(player, profile, receipt)
			return
		end
		if validFirstContactReceipt(message) then
			local applied, rewardGranted = applyFirstContactToData(profile.Data :: PlayerProfileData)
			if rewardGranted then
				CoinFlowAnalytics.Tag(
					player,
					AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
					AnalyticsConfig.ECONOMY.SKUS.TutorialReward
				)
			end
			local tutorial = (profile.Data :: PlayerProfileData).Tutorial
			if not applied and tutorial.FirstContactComplete ~= true then
				return
			end
			processed()
			if applied and player.Parent == Players then
				PlayerDataService.PublishSnapshot(player)
			end
			confirmFirstContactMessage(player, profile)
			return
		end
		for _, handler in profileMessageHandlers do
			if profiles[player] ~= profile or not profile:IsActive() then
				return
			end
			if handler(player, message, processed) then
				return
			end
		end
	end)
	if not RunService:IsStudio() then
		pcall(function()
			AnalyticsService:LogCustomEvent(player, "ProfileLoadMilliseconds", loadMilliseconds, {
				CustomField01 = "Ready",
			})
		end)
	end
	PlayerDataService.PublishSnapshot(player)
	readySignal:Fire(player, true)
end

local function releasePlayer(player: Player)
	local profile = profiles[player]
	profiles[player] = nil
	profileSessionIds[player] = nil
	revisions[player] = nil
	loadStartedAt[player] = nil
	lastSettingsRequestAt[player] = nil
	settingsSaveTokens[player] = nil
	pendingSettingsNames[player] = nil
	confirmingSettlementMessageRunIds[player] = nil
	confirmingFirstContactMessage[player] = nil
	if profile ~= nil and profile:IsActive() then
		profile:EndSession()
	end
end

function PlayerDataService.Init()
	if initialized then
		return
	end
	if
		PROFILE.READY_POLL_SECONDS <= 0
		or PROFILE.SAVE_CONFIRM_POLL_SECONDS <= 0
		or PROFILE.SAVE_CONFIRM_TIMEOUT_SECONDS <= 0
		or PROFILE.SETTINGS_REQUEST_COOLDOWN_SECONDS < 0
		or PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS <= 0
		or PROFILE.SAVE_RETRY_SECONDS <= 0
	then
		error("Foundation profile timing values are invalid")
	end
	initialized = true

	ProfileStore.OnError:Connect(function(_message: string, storeName: string, profileKey: string)
		local userId = tonumber(string.sub(profileKey, #PROFILE.KEY_PREFIX + 1))
		local player = if userId then Players:GetPlayerByUserId(userId) else nil
		if player ~= nil then
			logSaveHealth(player, "ProfileStoreError", storeName)
		end
	end)
	ProfileStore.OnCriticalToggle:Connect(function(isCritical: boolean)
		for _, player in Players:GetPlayers() do
			logSaveHealth(player, "ProfileStoreCriticalState", if isCritical then "Entered" else "Recovered")
		end
	end)

	Packets.SettingsRequest.listen(function(request: any, player: Player?)
		if player == nil or player.Parent ~= Players or type(request) ~= "table" then
			return
		end
		local action = request.action
		if not isFiniteNumber(action) then
			return
		end
		local setting: SettingName? = SETTINGS_BY_ACTION[action]
		if action ~= FoundationNetwork.SettingsAction.Sync and setting == nil then
			return
		end
		local now = os.clock()
		if now - (lastSettingsRequestAt[player] or -math.huge) < PROFILE.SETTINGS_REQUEST_COOLDOWN_SECONDS then
			return
		end
		lastSettingsRequestAt[player] = now
		if action == FoundationNetwork.SettingsAction.Sync then
			PlayerDataService.PublishSnapshot(player)
			return
		end
		if setting == nil then
			return
		end
		local value = if numericRange(setting) ~= nil then request.value else request.enabled
		if not setSetting(player, setting, value) then
			return
		end
		local data = PlayerDataService.GetProfileData(player)
		if data == nil then
			return
		end
		-- Keep a detached whole-state marker: a mixed-settings save cannot confirm
		-- against an older payload that happens to match only the latest control.
		local marker: SettingsSaveMarker = { settings = table.freeze(table.clone(data.Settings)) }
		local pending: { [SettingName]: boolean } = pendingSettingsNames[player] or {}
		pending[setting] = true
		pendingSettingsNames[player] = pending
		local settingNames: { string } = {}
		for name in pending do
			table.insert(settingNames, name)
		end
		table.sort(settingNames)
		local saveToken = (settingsSaveTokens[player] or 0) + 1
		settingsSaveTokens[player] = saveToken
		task.delay(PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS, function()
			local failureLogged = false
			while
				player.Parent == Players
				and settingsSaveTokens[player] == saveToken
				and PlayerDataService.IsReady(player)
			do
				local confirmed = PlayerDataService.SaveAndConfirm(player, marker)
				if
					settingsSaveTokens[player] ~= saveToken
					or player.Parent ~= Players
					or not PlayerDataService.IsReady(player)
				then
					return
				end
				if confirmed then
					pendingSettingsNames[player] = nil
					return
				end
				if not failureLogged then
					failureLogged = true
					logSaveHealth(player, "ProfileSettingsSaveRetry", table.concat(settingNames, ","))
				end
				task.wait(PROFILE.SAVE_RETRY_SECONDS)
			end
		end)
	end)

	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadPlayer, player)
	end)
	Players.PlayerRemoving:Connect(releasePlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end
end

return PlayerDataService
