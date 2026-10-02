--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidCutsceneTimeline = require(ReplicatedStorage.Shared.Modules.RaidCutsceneTimeline)
local ShieldGenerator = require(script.Parent.Parent.Systems.ShieldGenerator)

type UFOAttributes = {
	RAID_ID: string,
	DIRECTION_INDEX: string,
	ENTRY_AT: string,
	LEAVE_AT: string,
	ENTRY_START: string,
	ENTRY_CONTROL: string,
	HOVER_POSITION: string,
	FACING_POSITION: string,
	EXIT_CONTROL: string,
	EXIT_END: string,
	HOVER_PHASE: string,
	CAMERA_AT: string,
	CAMERA_CFRAME: string,
	CAMERA_TARGET: string,
	REVISION: string,
}

type CutsceneAttributes = {
	ACTIVE: string,
	RAID_ID: string,
	SEQUENCE_START_AT: string,
	OPENING_BLACK_AT: string,
	OPENING_FADE_IN_AT: string,
	FINAL_FADE_OUT_AT: string,
	RESTORE_AT: string,
	FINAL_FADE_IN_AT: string,
	GAMEPLAY_AT: string,
	CARRIER_COUNT: string,
	REVISION: string,
}

type CutsceneFastMode = {
	PREPARE_LEAD_SECONDS: number,
	OPENING_FADE_OUT_SECONDS: number,
	OPENING_BLACK_HOLD_SECONDS: number,
	OPENING_FADE_IN_SECONDS: number,
	CAMERA_TRAVEL_SECONDS: number,
	CAMERA_SETTLE_SECONDS: number,
	SHOT_HOLD_SECONDS: number,
	FINAL_FADE_OUT_SECONDS: number,
	RESTORE_BLACK_HOLD_SECONDS: number,
	FINAL_FADE_IN_SECONDS: number,
}

type CutsceneConfig = CutsceneFastMode & {
	LOCAL_ACTIVE_ATTRIBUTE_NAME: string,
	WORKSPACE_ACTIVE_ATTRIBUTE_NAME: string,
	CAMERA_FIELD_OF_VIEW: number,
	CAMERA_FOCUS_DISTANCE_STUDS: number,
	CAMERA_TARGET_MIN_DISTANCE_STUDS: number,
	ESTABLISHING_CAMERA_LOCAL_OFFSET: Vector3,
	INSTANCE_WAIT_TIMEOUT_SECONDS: number,
	VIGNETTE_EDGE_RATIO: number,
	VIGNETTE_MAX_TRANSPARENCY: number,
	DISPLAY_ORDER: number,
	ATTRIBUTES: CutsceneAttributes,
	STUDIO_FAST_MODE: CutsceneFastMode,
}

type StudioFastMode = {
	ENTRY_SECONDS: number,
	EXIT_SECONDS: number,
	EXIT_RISE_SECONDS: number,
	EXIT_DRIFT_SECONDS: number,
	EXIT_BOOST_SECONDS: number,
	BEAM_DEPLOY_SECONDS: number,
	BEAM_RETRACT_SECONDS: number,
}

type UFOConfig = {
	SERVER_ASSET_ROOT_NAME: string,
	SERVER_ENEMIES_FOLDER_NAME: string,
	SOURCE_MODEL_NAME: string,
	RUNTIME_TEMPLATE_NAME: string,
	RUNTIME_FOLDER_NAME: string,
	STATE_FOLDER_NAME: string,
	CLIENT_VISUAL_FOLDER_NAME: string,
	VFX_PART_NAME: string,
	OWNED_ATTRIBUTE_NAME: string,
	MAX_CARRIERS: number,
	HOVER_HEIGHT_STUDS: number,
	CAMERA_TARGET_BELOW_STUDS: number,
	CAMERA_DISTANCE_STUDS: number,
	CAMERA_HEIGHT_STUDS: number,
	CAMERA_SIDE_OFFSET_STUDS: number,
	ENTRY_SECONDS: number,
	ENTRY_STAGGER_SECONDS: number,
	ENTRY_DISTANCE_STUDS: number,
	ENTRY_HEIGHT_STUDS: number,
	ENTRY_ARC_STUDS: number,
	ENTRY_CONTROL_DISTANCE_STUDS: number,
	ENTRY_CONTROL_HEIGHT_STUDS: number,
	ENTRY_CONTROL_ARC_STUDS: number,
	EXIT_SECONDS: number,
	EXIT_RISE_SECONDS: number,
	EXIT_RISE_HEIGHT_STUDS: number,
	EXIT_RISE_EASING_POWER: number,
	EXIT_DRIFT_SECONDS: number,
	EXIT_DRIFT_DISTANCE_STUDS: number,
	EXIT_DRIFT_EASING_POWER: number,
	EXIT_BOOST_SECONDS: number,
	EXIT_BOOST_EASING_POWER: number,
	EXIT_STAGGER_SECONDS: number,
	EXIT_DISTANCE_STUDS: number,
	EXIT_HEIGHT_STUDS: number,
	EXIT_ARC_STUDS: number,
	EXIT_CONTROL_DISTANCE_STUDS: number,
	EXIT_CONTROL_HEIGHT_STUDS: number,
	EXIT_CONTROL_ARC_STUDS: number,
	SIGMOID_SHARPNESS: number,
	ENTRY_BANK_DEGREES: number,
	EXIT_BANK_DEGREES: number,
	HOVER_BOB_AMPLITUDE_STUDS: number,
	HOVER_BOB_CYCLES_PER_SECOND: number,
	HOVER_YAW_DEGREES: number,
	HOVER_YAW_CYCLES_PER_SECOND: number,
	BEAM_MIN_HEIGHT_STUDS: number,
	BEAM_MAX_HEIGHT_STUDS: number,
	BEAM_DEPLOY_SECONDS: number,
	BEAM_RETRACT_SECONDS: number,
	BEAM_ROTATION_DEGREES_PER_SECOND: number,
	CLEANUP_DELAY_SECONDS: number,
	MODEL_YAW_OFFSET_DEGREES: number,
	ATTRIBUTES: UFOAttributes,
	CUTSCENE: CutsceneConfig,
	STUDIO_FAST_MODE: StudioFastMode,
}

type CarrierRecord = {
	state: Folder,
	focusTarget: Vector3,
	revision: number,
}

type PendingCarrier = {
	state: Folder,
	focusTarget: Vector3,
}

local RaidUFOSystem = {}

local RAID_CONFIG = GameConfig.RAIDS
local PRESENTATION = RAID_CONFIG.PRESENTATION
local CONFIG: UFOConfig = (PRESENTATION :: any).UFO
local ATTRIBUTES = CONFIG.ATTRIBUTES
local CUTSCENE = CONFIG.CUTSCENE
local CUTSCENE_ATTRIBUTES = CUTSCENE.ATTRIBUTES
local initialized = false
local generation = 0
local cutsceneRevision = 0
local activeRaidId: string? = nil
local stateRoot: Folder? = nil
local carriersByDirection: { [number]: CarrierRecord } = {}
local DURATION_EPSILON = 1e-5

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function expectPositive(name: string, value: number)
	if not isFinite(value) or value <= 0 then
		error(`[RaidUFOSystem] {name} must be a finite positive number`, 3)
	end
end

local function expectNonNegative(name: string, value: number)
	if not isFinite(value) or value < 0 then
		error(`[RaidUFOSystem] {name} must be a finite non-negative number`, 3)
	end
end

local function expectName(name: string, value: string)
	if value == "" then
		error(`[RaidUFOSystem] {name} must be a non-empty string`, 3)
	end
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[RaidUFOSystem] Missing required folder {parent:GetFullName()}.{name}`, 3)
	end
	if not child:IsA("Folder") then
		error(`[RaidUFOSystem] Expected {child:GetFullName()} to be a Folder, got {child.ClassName}`, 3)
	end
	return child
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function buildTimelineConfig(studioFastMode: boolean): RaidCutsceneTimeline.Config
	local timings: CutsceneFastMode = if studioFastMode then CUTSCENE.STUDIO_FAST_MODE else CUTSCENE
	local motion: StudioFastMode | UFOConfig = if studioFastMode then CONFIG.STUDIO_FAST_MODE else CONFIG
	return {
		prepareLeadSeconds = timings.PREPARE_LEAD_SECONDS,
		openingFadeOutSeconds = timings.OPENING_FADE_OUT_SECONDS,
		openingBlackHoldSeconds = timings.OPENING_BLACK_HOLD_SECONDS,
		openingFadeInSeconds = timings.OPENING_FADE_IN_SECONDS,
		cameraTravelSeconds = timings.CAMERA_TRAVEL_SECONDS,
		cameraSettleSeconds = timings.CAMERA_SETTLE_SECONDS,
		entrySeconds = motion.ENTRY_SECONDS,
		beamDeploySeconds = motion.BEAM_DEPLOY_SECONDS,
		shotHoldSeconds = timings.SHOT_HOLD_SECONDS,
		finalFadeOutSeconds = timings.FINAL_FADE_OUT_SECONDS,
		restoreBlackHoldSeconds = timings.RESTORE_BLACK_HOLD_SECONDS,
		finalFadeInSeconds = timings.FINAL_FADE_IN_SECONDS,
		minimumDurationSeconds = if studioFastMode
			then RAID_CONFIG.STUDIO_FAST_MODE.WARNING_SECONDS
			else RAID_CONFIG.WARNING_SECONDS,
	}
end

local function validateConfig()
	for fieldName, value in
		{
			SERVER_ASSET_ROOT_NAME = CONFIG.SERVER_ASSET_ROOT_NAME,
			SERVER_ENEMIES_FOLDER_NAME = CONFIG.SERVER_ENEMIES_FOLDER_NAME,
			SOURCE_MODEL_NAME = CONFIG.SOURCE_MODEL_NAME,
			RUNTIME_TEMPLATE_NAME = CONFIG.RUNTIME_TEMPLATE_NAME,
			RUNTIME_FOLDER_NAME = CONFIG.RUNTIME_FOLDER_NAME,
			STATE_FOLDER_NAME = CONFIG.STATE_FOLDER_NAME,
			CLIENT_VISUAL_FOLDER_NAME = CONFIG.CLIENT_VISUAL_FOLDER_NAME,
			VFX_PART_NAME = CONFIG.VFX_PART_NAME,
			OWNED_ATTRIBUTE_NAME = CONFIG.OWNED_ATTRIBUTE_NAME,
			CUTSCENE_LOCAL_ACTIVE_ATTRIBUTE_NAME = CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME,
			CUTSCENE_WORKSPACE_ACTIVE_ATTRIBUTE_NAME = CUTSCENE.WORKSPACE_ACTIVE_ATTRIBUTE_NAME,
		}
	do
		expectName(`RAIDS.PRESENTATION.UFO.{fieldName}`, value)
	end

	if
		not isFinite(CONFIG.MAX_CARRIERS)
		or CONFIG.MAX_CARRIERS < 1
		or CONFIG.MAX_CARRIERS % 1 ~= 0
		or CONFIG.MAX_CARRIERS ~= RAID_CONFIG.MAX_ATTACK_DIRECTIONS
	then
		error("[RaidUFOSystem] MAX_CARRIERS must match the configured maximum attack-direction count", 2)
	end

	for fieldName, value in
		{
			HOVER_HEIGHT_STUDS = CONFIG.HOVER_HEIGHT_STUDS,
			CAMERA_DISTANCE_STUDS = CONFIG.CAMERA_DISTANCE_STUDS,
			CAMERA_HEIGHT_STUDS = CONFIG.CAMERA_HEIGHT_STUDS,
			ENTRY_SECONDS = CONFIG.ENTRY_SECONDS,
			ENTRY_DISTANCE_STUDS = CONFIG.ENTRY_DISTANCE_STUDS,
			ENTRY_HEIGHT_STUDS = CONFIG.ENTRY_HEIGHT_STUDS,
			ENTRY_ARC_STUDS = CONFIG.ENTRY_ARC_STUDS,
			ENTRY_CONTROL_DISTANCE_STUDS = CONFIG.ENTRY_CONTROL_DISTANCE_STUDS,
			ENTRY_CONTROL_HEIGHT_STUDS = CONFIG.ENTRY_CONTROL_HEIGHT_STUDS,
			ENTRY_CONTROL_ARC_STUDS = CONFIG.ENTRY_CONTROL_ARC_STUDS,
			EXIT_SECONDS = CONFIG.EXIT_SECONDS,
			EXIT_RISE_SECONDS = CONFIG.EXIT_RISE_SECONDS,
			EXIT_RISE_HEIGHT_STUDS = CONFIG.EXIT_RISE_HEIGHT_STUDS,
			EXIT_RISE_EASING_POWER = CONFIG.EXIT_RISE_EASING_POWER,
			EXIT_DRIFT_SECONDS = CONFIG.EXIT_DRIFT_SECONDS,
			EXIT_DRIFT_DISTANCE_STUDS = CONFIG.EXIT_DRIFT_DISTANCE_STUDS,
			EXIT_DRIFT_EASING_POWER = CONFIG.EXIT_DRIFT_EASING_POWER,
			EXIT_BOOST_SECONDS = CONFIG.EXIT_BOOST_SECONDS,
			EXIT_BOOST_EASING_POWER = CONFIG.EXIT_BOOST_EASING_POWER,
			EXIT_DISTANCE_STUDS = CONFIG.EXIT_DISTANCE_STUDS,
			EXIT_HEIGHT_STUDS = CONFIG.EXIT_HEIGHT_STUDS,
			EXIT_ARC_STUDS = CONFIG.EXIT_ARC_STUDS,
			EXIT_CONTROL_DISTANCE_STUDS = CONFIG.EXIT_CONTROL_DISTANCE_STUDS,
			EXIT_CONTROL_HEIGHT_STUDS = CONFIG.EXIT_CONTROL_HEIGHT_STUDS,
			EXIT_CONTROL_ARC_STUDS = CONFIG.EXIT_CONTROL_ARC_STUDS,
			SIGMOID_SHARPNESS = CONFIG.SIGMOID_SHARPNESS,
			BEAM_MAX_HEIGHT_STUDS = CONFIG.BEAM_MAX_HEIGHT_STUDS,
			BEAM_DEPLOY_SECONDS = CONFIG.BEAM_DEPLOY_SECONDS,
			BEAM_RETRACT_SECONDS = CONFIG.BEAM_RETRACT_SECONDS,
			STUDIO_ENTRY_SECONDS = CONFIG.STUDIO_FAST_MODE.ENTRY_SECONDS,
			STUDIO_EXIT_SECONDS = CONFIG.STUDIO_FAST_MODE.EXIT_SECONDS,
			STUDIO_EXIT_RISE_SECONDS = CONFIG.STUDIO_FAST_MODE.EXIT_RISE_SECONDS,
			STUDIO_EXIT_DRIFT_SECONDS = CONFIG.STUDIO_FAST_MODE.EXIT_DRIFT_SECONDS,
			STUDIO_EXIT_BOOST_SECONDS = CONFIG.STUDIO_FAST_MODE.EXIT_BOOST_SECONDS,
			STUDIO_BEAM_DEPLOY_SECONDS = CONFIG.STUDIO_FAST_MODE.BEAM_DEPLOY_SECONDS,
			STUDIO_BEAM_RETRACT_SECONDS = CONFIG.STUDIO_FAST_MODE.BEAM_RETRACT_SECONDS,
		}
	do
		expectPositive(`RAIDS.PRESENTATION.UFO.{fieldName}`, value)
	end

	for fieldName, value in
		{
			CAMERA_TARGET_BELOW_STUDS = CONFIG.CAMERA_TARGET_BELOW_STUDS,
			CAMERA_SIDE_OFFSET_STUDS = CONFIG.CAMERA_SIDE_OFFSET_STUDS,
			ENTRY_STAGGER_SECONDS = CONFIG.ENTRY_STAGGER_SECONDS,
			EXIT_STAGGER_SECONDS = CONFIG.EXIT_STAGGER_SECONDS,
			ENTRY_BANK_DEGREES = CONFIG.ENTRY_BANK_DEGREES,
			EXIT_BANK_DEGREES = CONFIG.EXIT_BANK_DEGREES,
			HOVER_BOB_AMPLITUDE_STUDS = CONFIG.HOVER_BOB_AMPLITUDE_STUDS,
			HOVER_BOB_CYCLES_PER_SECOND = CONFIG.HOVER_BOB_CYCLES_PER_SECOND,
			HOVER_YAW_DEGREES = CONFIG.HOVER_YAW_DEGREES,
			HOVER_YAW_CYCLES_PER_SECOND = CONFIG.HOVER_YAW_CYCLES_PER_SECOND,
			BEAM_MIN_HEIGHT_STUDS = CONFIG.BEAM_MIN_HEIGHT_STUDS,
			BEAM_ROTATION_DEGREES_PER_SECOND = CONFIG.BEAM_ROTATION_DEGREES_PER_SECOND,
			CLEANUP_DELAY_SECONDS = CONFIG.CLEANUP_DELAY_SECONDS,
		}
	do
		expectNonNegative(`RAIDS.PRESENTATION.UFO.{fieldName}`, value)
	end

	if CONFIG.BEAM_MAX_HEIGHT_STUDS <= CONFIG.BEAM_MIN_HEIGHT_STUDS then
		error("[RaidUFOSystem] Beam maximum height must exceed its minimum height", 2)
	end
	local stagedExitSeconds = CONFIG.EXIT_RISE_SECONDS + CONFIG.EXIT_DRIFT_SECONDS + CONFIG.EXIT_BOOST_SECONDS
	if math.abs(CONFIG.EXIT_SECONDS - stagedExitSeconds) > DURATION_EPSILON then
		error("[RaidUFOSystem] EXIT_SECONDS must equal the staged rise, drift, and boost durations", 2)
	end
	local studioStagedExitSeconds = CONFIG.STUDIO_FAST_MODE.EXIT_RISE_SECONDS
		+ CONFIG.STUDIO_FAST_MODE.EXIT_DRIFT_SECONDS
		+ CONFIG.STUDIO_FAST_MODE.EXIT_BOOST_SECONDS
	if math.abs(CONFIG.STUDIO_FAST_MODE.EXIT_SECONDS - studioStagedExitSeconds) > DURATION_EPSILON then
		error("[RaidUFOSystem] Studio EXIT_SECONDS must equal the staged rise, drift, and boost durations", 2)
	end
	if CONFIG.BEAM_DEPLOY_SECONDS > CONFIG.ENTRY_SECONDS or CONFIG.BEAM_RETRACT_SECONDS > CONFIG.EXIT_SECONDS then
		error("[RaidUFOSystem] Beam timing must fit within the normal UFO entry and exit", 2)
	end
	if
		CONFIG.STUDIO_FAST_MODE.BEAM_DEPLOY_SECONDS > CONFIG.STUDIO_FAST_MODE.ENTRY_SECONDS
		or CONFIG.STUDIO_FAST_MODE.BEAM_RETRACT_SECONDS > CONFIG.STUDIO_FAST_MODE.EXIT_SECONDS
	then
		error("[RaidUFOSystem] Beam timing must fit within the Studio UFO entry and exit", 2)
	end
	if CONFIG.CAMERA_TARGET_BELOW_STUDS >= CONFIG.HOVER_HEIGHT_STUDS then
		error("[RaidUFOSystem] Camera focus must remain above the raid spawn ground", 2)
	end
	if typeof(CUTSCENE.ESTABLISHING_CAMERA_LOCAL_OFFSET) ~= "Vector3" then
		error("[RaidUFOSystem] Cutscene establishing camera offset must be a Vector3", 2)
	end
	expectPositive("RAIDS.PRESENTATION.UFO.CUTSCENE.CAMERA_FIELD_OF_VIEW", CUTSCENE.CAMERA_FIELD_OF_VIEW)
	expectPositive("RAIDS.PRESENTATION.UFO.CUTSCENE.CAMERA_FOCUS_DISTANCE_STUDS", CUTSCENE.CAMERA_FOCUS_DISTANCE_STUDS)
	expectPositive(
		"RAIDS.PRESENTATION.UFO.CUTSCENE.CAMERA_TARGET_MIN_DISTANCE_STUDS",
		CUTSCENE.CAMERA_TARGET_MIN_DISTANCE_STUDS
	)
	expectPositive(
		"RAIDS.PRESENTATION.UFO.CUTSCENE.INSTANCE_WAIT_TIMEOUT_SECONDS",
		CUTSCENE.INSTANCE_WAIT_TIMEOUT_SECONDS
	)
	if CUTSCENE.CAMERA_FIELD_OF_VIEW >= 120 then
		error("[RaidUFOSystem] Cutscene camera field of view must remain below 120 degrees", 2)
	end
	if CUTSCENE.WORKSPACE_ACTIVE_ATTRIBUTE_NAME ~= GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME then
		error("[RaidUFOSystem] Cutscene and RunState must share the authoritative active attribute", 2)
	end
	expectPositive("RAIDS.PRESENTATION.UFO.CUTSCENE.DISPLAY_ORDER", CUTSCENE.DISPLAY_ORDER)
	expectNonNegative("RAIDS.PRESENTATION.UFO.CUTSCENE.VIGNETTE_EDGE_RATIO", CUTSCENE.VIGNETTE_EDGE_RATIO)
	expectNonNegative("RAIDS.PRESENTATION.UFO.CUTSCENE.VIGNETTE_MAX_TRANSPARENCY", CUTSCENE.VIGNETTE_MAX_TRANSPARENCY)
	if CUTSCENE.VIGNETTE_EDGE_RATIO > 0.5 or CUTSCENE.VIGNETTE_MAX_TRANSPARENCY > 1 then
		error("[RaidUFOSystem] Cutscene vignette ratios must stay within normalized bounds", 2)
	end

	for _, studioFastMode in { false, true } do
		local maximumTimeline = RaidCutsceneTimeline.Build(0, CONFIG.MAX_CARRIERS, buildTimelineConfig(studioFastMode))
		if maximumTimeline.gameplayAt - maximumTimeline.sequenceStartAt >= RAID_CONFIG.FAILSAFE_SECONDS then
			error("[RaidUFOSystem] Maximum cutscene duration must remain below the raid failsafe", 2)
		end
	end

	local seenAttributes: { [string]: boolean } = {}
	for attributeName, value in ATTRIBUTES do
		expectName(`RAIDS.PRESENTATION.UFO.ATTRIBUTES.{attributeName}`, value)
		if seenAttributes[value] then
			error(`[RaidUFOSystem] Duplicate UFO state attribute name {value}`, 2)
		end
		seenAttributes[value] = true
	end
	local seenCutsceneAttributes: { [string]: boolean } = {}
	for attributeName, value in CUTSCENE_ATTRIBUTES do
		expectName(`RAIDS.PRESENTATION.UFO.CUTSCENE.ATTRIBUTES.{attributeName}`, value)
		if seenCutsceneAttributes[value] then
			error(`[RaidUFOSystem] Duplicate cutscene state attribute name {value}`, 2)
		end
		seenCutsceneAttributes[value] = true
	end
end

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if not existing:IsA("Folder") then
			error(`[RaidUFOSystem] Expected {existing:GetFullName()} to be a Folder, got {existing.ClassName}`, 3)
		end
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function publishRuntimeTemplate(): Model
	local assets = expectFolder(ServerStorage, CONFIG.SERVER_ASSET_ROOT_NAME)
	local enemies = expectFolder(assets, CONFIG.SERVER_ENEMIES_FOLDER_NAME)
	local source = enemies:FindFirstChild(CONFIG.SOURCE_MODEL_NAME)
	if source == nil or not source:IsA("Model") then
		error(`[RaidUFOSystem] Missing required Model {enemies:GetFullName()}.{CONFIG.SOURCE_MODEL_NAME}`, 2)
	end
	if not source.Archivable or source.PrimaryPart == nil then
		error("[RaidUFOSystem] UFOSmall must be Archivable and define a PrimaryPart", 2)
	end
	local sourceVFX = source:FindFirstChild(CONFIG.VFX_PART_NAME, true)
	if sourceVFX == nil or not sourceVFX:IsA("BasePart") then
		error(`[RaidUFOSystem] UFOSmall must contain the BasePart {CONFIG.VFX_PART_NAME}`, 2)
	end
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BaseScript") then
			error(`[RaidUFOSystem] UFOSmall must remain script-free; found {descendant:GetFullName()}`, 2)
		end
	end

	local presentationAssets = expectFolder(ReplicatedStorage, PRESENTATION.ASSETS_FOLDER_NAME)
	local existing = presentationAssets:FindFirstChild(CONFIG.RUNTIME_TEMPLATE_NAME)
	if existing ~= nil then
		if existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
			error(`[RaidUFOSystem] Refusing to replace unowned {existing:GetFullName()}`, 2)
		end
		existing:Destroy()
	end

	local clone = source:Clone()
	clone.Name = CONFIG.RUNTIME_TEMPLATE_NAME
	clone:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
		end
	end
	clone.Parent = presentationAssets
	return clone
end

local function prepareStateRoot(): Folder
	local runtime = getOrCreateFolder(Workspace, CONFIG.RUNTIME_FOLDER_NAME)
	local existing = runtime:FindFirstChild(CONFIG.STATE_FOLDER_NAME)
	if existing ~= nil then
		if not existing:IsA("Folder") or existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
			error(`[RaidUFOSystem] Refusing to replace unowned {existing:GetFullName()}`, 2)
		end
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.STATE_FOLDER_NAME
	folder:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE, false)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.RAID_ID, "")
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.SEQUENCE_START_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.OPENING_BLACK_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.OPENING_FADE_IN_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.FINAL_FADE_OUT_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.RESTORE_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.FINAL_FADE_IN_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.GAMEPLAY_AT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.CARRIER_COUNT, 0)
	folder:SetAttribute(CUTSCENE_ATTRIBUTES.REVISION, cutsceneRevision)
	folder.Parent = runtime
	return folder
end

local function getExitSeconds(): number
	local timings: StudioFastMode | UFOConfig = if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE else CONFIG
	return timings.EXIT_RISE_SECONDS + timings.EXIT_DRIFT_SECONDS + timings.EXIT_BOOST_SECONDS
end

local function clearChildren()
	local root = stateRoot
	if root == nil then
		return
	end
	for _, child in root:GetChildren() do
		if child:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true then
			child:Destroy()
		end
	end
end

function RaidUFOSystem.ClearImmediate()
	generation += 1
	activeRaidId = nil
	table.clear(carriersByDirection)
	local root = stateRoot
	if root ~= nil then
		root:SetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE, false)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.RAID_ID, "")
		root:SetAttribute(CUTSCENE_ATTRIBUTES.SEQUENCE_START_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.OPENING_BLACK_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.OPENING_FADE_IN_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.FINAL_FADE_OUT_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.RESTORE_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.FINAL_FADE_IN_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.GAMEPLAY_AT, 0)
		root:SetAttribute(CUTSCENE_ATTRIBUTES.CARRIER_COUNT, 0)
	end
	clearChildren()
	if root ~= nil then
		cutsceneRevision += 1
		root:SetAttribute(CUTSCENE_ATTRIBUTES.REVISION, cutsceneRevision)
	end
end

function RaidUFOSystem.BeginRaid(raidId: string, groundPositions: { Vector3 }): number
	if not initialized then
		error("[RaidUFOSystem] Init must be called before BeginRaid", 2)
	end
	if raidId == "" then
		error("[RaidUFOSystem] raidId must be a non-empty string", 2)
	end
	if #groundPositions < 1 or #groundPositions > CONFIG.MAX_CARRIERS then
		error(`[RaidUFOSystem] Expected between one and {CONFIG.MAX_CARRIERS} carrier positions`, 2)
	end
	local providedCarrierCount = 0
	for directionIndex, groundPosition in groundPositions do
		if
			type(directionIndex) ~= "number"
			or directionIndex < 1
			or directionIndex > #groundPositions
			or directionIndex % 1 ~= 0
		then
			error("[RaidUFOSystem] Carrier positions must be a dense array", 2)
		end
		if
			typeof(groundPosition) ~= "Vector3"
			or not isFinite(groundPosition.X)
			or not isFinite(groundPosition.Y)
			or not isFinite(groundPosition.Z)
		then
			error("[RaidUFOSystem] Every carrier position must be a finite Vector3", 2)
		end
		providedCarrierCount += 1
	end
	if providedCarrierCount ~= #groundPositions then
		error("[RaidUFOSystem] Carrier positions must be a dense array", 2)
	end

	local shieldCenter = ShieldGenerator.GetShieldCenter()
	local publishedAt = Workspace:GetServerTimeNow()
	local timeline = RaidCutsceneTimeline.Build(publishedAt, #groundPositions, buildTimelineConfig(isStudioFastMode()))
	local pendingCarriers: { PendingCarrier } = table.create(#groundPositions)

	for directionIndex, groundPosition in groundPositions do
		local horizontalOffset = Vector3.new(groundPosition.X - shieldCenter.X, 0, groundPosition.Z - shieldCenter.Z)
		if horizontalOffset.Magnitude <= 1e-4 then
			error("[RaidUFOSystem] A carrier position cannot overlap the shield center", 2)
		end

		local outward = horizontalOffset.Unit
		local lateral = Vector3.yAxis:Cross(outward)
		local arcSign = if directionIndex % 2 == 1 then 1 else -1
		local hoverPosition = groundPosition + Vector3.yAxis * CONFIG.HOVER_HEIGHT_STUDS
		local facingPosition = Vector3.new(shieldCenter.X, hoverPosition.Y, shieldCenter.Z)
		local focusTarget = hoverPosition - Vector3.yAxis * CONFIG.CAMERA_TARGET_BELOW_STUDS
		local cameraPosition = hoverPosition
			- outward * CONFIG.CAMERA_DISTANCE_STUDS
			+ Vector3.yAxis * CONFIG.CAMERA_HEIGHT_STUDS
			+ lateral * (CONFIG.CAMERA_SIDE_OFFSET_STUDS * arcSign)
		local cameraCFrame = CFrame.lookAt(cameraPosition, focusTarget, Vector3.yAxis)
		local entryStart = hoverPosition
			+ outward * CONFIG.ENTRY_DISTANCE_STUDS
			+ Vector3.yAxis * CONFIG.ENTRY_HEIGHT_STUDS
			+ lateral * (CONFIG.ENTRY_ARC_STUDS * arcSign)
		local entryControl = hoverPosition
			+ outward * CONFIG.ENTRY_CONTROL_DISTANCE_STUDS
			+ Vector3.yAxis * CONFIG.ENTRY_CONTROL_HEIGHT_STUDS
			- lateral * (CONFIG.ENTRY_CONTROL_ARC_STUDS * arcSign)
		local exitControl = hoverPosition
			+ outward * CONFIG.EXIT_CONTROL_DISTANCE_STUDS
			+ Vector3.yAxis * CONFIG.EXIT_CONTROL_HEIGHT_STUDS
			+ lateral * (CONFIG.EXIT_CONTROL_ARC_STUDS * arcSign)
		local exitEnd = hoverPosition
			+ outward * CONFIG.EXIT_DISTANCE_STUDS
			+ Vector3.yAxis * CONFIG.EXIT_HEIGHT_STUDS
			- lateral * (CONFIG.EXIT_ARC_STUDS * arcSign)

		local state = Instance.new("Folder")
		local carrierTiming = timeline.carriers[directionIndex]
		state.Name = `Carrier{directionIndex}`
		state:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
		state:SetAttribute(ATTRIBUTES.RAID_ID, raidId)
		state:SetAttribute(ATTRIBUTES.DIRECTION_INDEX, directionIndex)
		state:SetAttribute(ATTRIBUTES.ENTRY_AT, carrierTiming.entryAt)
		state:SetAttribute(ATTRIBUTES.LEAVE_AT, 0)
		state:SetAttribute(ATTRIBUTES.ENTRY_START, entryStart)
		state:SetAttribute(ATTRIBUTES.ENTRY_CONTROL, entryControl)
		state:SetAttribute(ATTRIBUTES.HOVER_POSITION, hoverPosition)
		state:SetAttribute(ATTRIBUTES.FACING_POSITION, facingPosition)
		state:SetAttribute(ATTRIBUTES.EXIT_CONTROL, exitControl)
		state:SetAttribute(ATTRIBUTES.EXIT_END, exitEnd)
		state:SetAttribute(ATTRIBUTES.HOVER_PHASE, (directionIndex - 1) * math.pi)
		state:SetAttribute(ATTRIBUTES.CAMERA_AT, carrierTiming.cameraAt)
		state:SetAttribute(ATTRIBUTES.CAMERA_CFRAME, cameraCFrame)
		state:SetAttribute(ATTRIBUTES.CAMERA_TARGET, focusTarget)
		state:SetAttribute(ATTRIBUTES.REVISION, 1)
		table.insert(pendingCarriers, {
			state = state,
			focusTarget = focusTarget,
		})
	end

	generation += 1
	activeRaidId = nil
	table.clear(carriersByDirection)
	local root = stateRoot :: Folder
	root:SetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE, false)
	clearChildren()
	root:SetAttribute(CUTSCENE_ATTRIBUTES.RAID_ID, raidId)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.SEQUENCE_START_AT, timeline.sequenceStartAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.OPENING_BLACK_AT, timeline.openingBlackAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.OPENING_FADE_IN_AT, timeline.openingFadeInAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.FINAL_FADE_OUT_AT, timeline.finalFadeOutAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.RESTORE_AT, timeline.restoreAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.FINAL_FADE_IN_AT, timeline.finalFadeInAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.GAMEPLAY_AT, timeline.gameplayAt)
	root:SetAttribute(CUTSCENE_ATTRIBUTES.CARRIER_COUNT, #pendingCarriers)
	for directionIndex, pending in pendingCarriers do
		pending.state.Parent = root
		carriersByDirection[directionIndex] = {
			state = pending.state,
			focusTarget = pending.focusTarget,
			revision = 1,
		}
	end
	activeRaidId = raidId
	root:SetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE, true)
	cutsceneRevision += 1
	root:SetAttribute(CUTSCENE_ATTRIBUTES.REVISION, cutsceneRevision)
	return timeline.gameplayAt
end

function RaidUFOSystem.CompleteCutscene(raidId: string)
	if activeRaidId ~= raidId then
		return
	end
	local root = stateRoot :: Folder
	if root:GetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE) ~= true then
		return
	end
	root:SetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE, false)
	cutsceneRevision += 1
	root:SetAttribute(CUTSCENE_ATTRIBUTES.REVISION, cutsceneRevision)
end

function RaidUFOSystem.GetFocusTarget(raidId: string, directionIndex: number): Vector3?
	if activeRaidId ~= raidId then
		return nil
	end
	local record = carriersByDirection[directionIndex]
	return if record ~= nil and record.state.Parent ~= nil then record.focusTarget else nil
end

function RaidUFOSystem.EndRaid(raidId: string)
	if activeRaidId ~= raidId then
		return
	end
	RaidUFOSystem.CompleteCutscene(raidId)
	local cleanupGeneration = generation
	local leaveStartedAt = Workspace:GetServerTimeNow()
	local maximumLeaveAt = leaveStartedAt
	for directionIndex, record in carriersByDirection do
		local leaveAt = leaveStartedAt + (directionIndex - 1) * CONFIG.EXIT_STAGGER_SECONDS
		maximumLeaveAt = math.max(maximumLeaveAt, leaveAt)
		record.revision += 1
		record.state:SetAttribute(ATTRIBUTES.LEAVE_AT, leaveAt)
		record.state:SetAttribute(ATTRIBUTES.REVISION, record.revision)
	end

	task.delay(maximumLeaveAt - leaveStartedAt + getExitSeconds() + CONFIG.CLEANUP_DELAY_SECONDS, function()
		if cleanupGeneration ~= generation or activeRaidId ~= raidId then
			return
		end
		activeRaidId = nil
		table.clear(carriersByDirection)
		clearChildren()
	end)
end

function RaidUFOSystem.Init()
	if initialized then
		return
	end
	validateConfig()
	publishRuntimeTemplate()
	stateRoot = prepareStateRoot()
	initialized = true
end

return RaidUFOSystem
