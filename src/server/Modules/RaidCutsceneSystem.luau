--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Timeline = require(ReplicatedStorage.Shared.Modules.RaidCutsceneTimeline)

local RaidCutsceneSystem = {}
local RAIDS = GameConfig.RAIDS
local CONFIG = RAIDS.PRESENTATION.CUTSCENE
local ATTRIBUTES: { [string]: string } = CONFIG.ATTRIBUTES
local SHOT_ATTRIBUTES: { [string]: string } = CONFIG.SHOT_ATTRIBUTES
local initialized = false
local stateRoot: Folder? = nil
local activeRaidId: string? = nil
local revision = 0

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end
local function timelineConfig(fast: boolean): Timeline.Config
	local timings = if fast then CONFIG.STUDIO_FAST_MODE else CONFIG
	return {
		prepareLeadSeconds = timings.PREPARE_LEAD_SECONDS,
		openingFadeOutSeconds = timings.OPENING_FADE_OUT_SECONDS,
		openingBlackHoldSeconds = timings.OPENING_BLACK_HOLD_SECONDS,
		openingFadeInSeconds = timings.OPENING_FADE_IN_SECONDS,
		landingRunupSeconds = CONFIG.LANDING_SHOT.LANDING_RUNUP_SECONDS,
		impactHoldSeconds = if fast
			then CONFIG.STUDIO_FAST_MODE.IMPACT_HOLD_SECONDS
			else CONFIG.LANDING_SHOT.IMPACT_HOLD_SECONDS,
		finalFadeOutSeconds = timings.FINAL_FADE_OUT_SECONDS,
		restoreBlackHoldSeconds = timings.RESTORE_BLACK_HOLD_SECONDS,
		finalFadeInSeconds = timings.FINAL_FADE_IN_SECONDS,
		minimumDurationSeconds = if fast then RAIDS.STUDIO_FAST_MODE.WARNING_SECONDS else RAIDS.WARNING_SECONDS,
	}
end
local function validateConfig(): ()
	for name, value in
		{
			RUNTIME_FOLDER_NAME = CONFIG.RUNTIME_FOLDER_NAME,
			STATE_FOLDER_NAME = CONFIG.STATE_FOLDER_NAME,
			OWNED_ATTRIBUTE_NAME = CONFIG.OWNED_ATTRIBUTE_NAME,
			SHOT_NAME = CONFIG.SHOT_NAME,
			LOCAL_ACTIVE_ATTRIBUTE_NAME = CONFIG.LOCAL_ACTIVE_ATTRIBUTE_NAME,
			WORKSPACE_ACTIVE_ATTRIBUTE_NAME = CONFIG.WORKSPACE_ACTIVE_ATTRIBUTE_NAME,
		}
	do
		assert(value ~= "", `[RaidCutsceneSystem] {name} must be non-empty`)
	end
	for _, attributes in { ATTRIBUTES, SHOT_ATTRIBUTES } do
		local seen: { [string]: boolean } = {}
		for _, name in attributes do
			assert(name ~= "" and not seen[name], "[RaidCutsceneSystem] Attribute names must be non-empty and unique")
			seen[name] = true
		end
	end
	local positiveValues: { [string]: number } = {
		CAMERA_FIELD_OF_VIEW = CONFIG.CAMERA_FIELD_OF_VIEW,
		CAMERA_FOCUS_DISTANCE_STUDS = CONFIG.CAMERA_FOCUS_DISTANCE_STUDS,
		CAMERA_TARGET_MIN_DISTANCE_STUDS = CONFIG.CAMERA_TARGET_MIN_DISTANCE_STUDS,
		INSTANCE_WAIT_TIMEOUT_SECONDS = CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS,
		DISPLAY_ORDER = CONFIG.DISPLAY_ORDER,
	}
	for name, value in positiveValues do
		assert(isFinite(value) and value > 0, `[RaidCutsceneSystem] {name} must be finite and positive`)
	end
	assert(CONFIG.CAMERA_FIELD_OF_VIEW < 120, "[RaidCutsceneSystem] Field of view must be below 120")
	assert(
		CONFIG.WORKSPACE_ACTIVE_ATTRIBUTE_NAME == GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME,
		"[RaidCutsceneSystem] Shared cinematic flag mismatch"
	)
	assert(
		isFinite(CONFIG.VIGNETTE_EDGE_RATIO) and CONFIG.VIGNETTE_EDGE_RATIO >= 0 and CONFIG.VIGNETTE_EDGE_RATIO <= 0.5,
		"[RaidCutsceneSystem] Invalid vignette edge"
	)
	assert(
		isFinite(CONFIG.VIGNETTE_MAX_TRANSPARENCY)
			and CONFIG.VIGNETTE_MAX_TRANSPARENCY >= 0
			and CONFIG.VIGNETTE_MAX_TRANSPARENCY <= 1,
		"[RaidCutsceneSystem] Invalid vignette transparency"
	)
	for _, fast in { false, true } do
		assert(
			Timeline.Build(0, timelineConfig(fast)).gameplayAt < RAIDS.FAILSAFE_SECONDS,
			"[RaidCutsceneSystem] Cutscene must fit raid failsafe"
		)
	end
end
local function clearChildren(root: Folder): ()
	for _, child in root:GetChildren() do
		if child:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true then
			child:Destroy()
		end
	end
end
function RaidCutsceneSystem.ClearImmediate(): ()
	activeRaidId = nil
	local root = stateRoot
	if root == nil then
		return
	end
	root:SetAttribute(ATTRIBUTES.ACTIVE, false)
	root:SetAttribute(ATTRIBUTES.RAID_ID, "")
	for key, name in ATTRIBUTES do
		if key ~= "ACTIVE" and key ~= "RAID_ID" and key ~= "REVISION" then
			root:SetAttribute(name, 0)
		end
	end
	clearChildren(root)
	revision += 1
	root:SetAttribute(ATTRIBUTES.REVISION, revision)
end
function RaidCutsceneSystem.BeginRaid(
	raidId: string,
	cameraCFrame: CFrame,
	cameraTarget: Vector3,
	gameplayNotBefore: number?
): Timeline.Timeline
	assert(initialized, "[RaidCutsceneSystem] Init must precede BeginRaid")
	assert(raidId ~= "", "[RaidCutsceneSystem] Raid ID must be non-empty")
	assert(
		isFinite(cameraTarget.X) and isFinite(cameraTarget.Y) and isFinite(cameraTarget.Z),
		"[RaidCutsceneSystem] Camera target must be finite"
	)
	for _, component in { cameraCFrame:GetComponents() } do
		assert(isFinite(component), "[RaidCutsceneSystem] Camera pose must be finite")
	end
	assert(
		(cameraTarget - cameraCFrame.Position).Magnitude >= CONFIG.CAMERA_TARGET_MIN_DISTANCE_STUDS,
		"[RaidCutsceneSystem] Camera target too close"
	)
	local publishedAt = Workspace:GetServerTimeNow()
	local fast = RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
	local plan = Timeline.Build(publishedAt, timelineConfig(fast), gameplayNotBefore)
	assert(
		plan.gameplayAt - publishedAt < RAIDS.FAILSAFE_SECONDS,
		"[RaidCutsceneSystem] Cutscene exceeds raid failsafe"
	)
	local root = stateRoot :: Folder
	root:SetAttribute(ATTRIBUTES.ACTIVE, false)
	clearChildren(root)
	local shot = Instance.new("Folder")
	shot.Name = CONFIG.SHOT_NAME
	shot:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	shot:SetAttribute(SHOT_ATTRIBUTES.RAID_ID, raidId)
	shot:SetAttribute(SHOT_ATTRIBUTES.SHOT_INDEX, 1)
	shot:SetAttribute(SHOT_ATTRIBUTES.CAMERA_AT, plan.cameraAt)
	shot:SetAttribute(SHOT_ATTRIBUTES.CAMERA_CFRAME, cameraCFrame)
	shot:SetAttribute(SHOT_ATTRIBUTES.CAMERA_TARGET, cameraTarget)
	-- Match the root commit: a late child from an older plan cannot complete a new payload.
	shot:SetAttribute(SHOT_ATTRIBUTES.REVISION, revision + 1)
	root:SetAttribute(ATTRIBUTES.RAID_ID, raidId)
	root:SetAttribute(ATTRIBUTES.SEQUENCE_START_AT, plan.sequenceStartAt)
	root:SetAttribute(ATTRIBUTES.OPENING_BLACK_AT, plan.openingBlackAt)
	root:SetAttribute(ATTRIBUTES.OPENING_FADE_IN_AT, plan.openingFadeInAt)
	root:SetAttribute(ATTRIBUTES.LANDING_AT, plan.landingAt)
	root:SetAttribute(ATTRIBUTES.IMPACT_AT, plan.impactAt)
	root:SetAttribute(ATTRIBUTES.FINAL_FADE_OUT_AT, plan.finalFadeOutAt)
	root:SetAttribute(ATTRIBUTES.RESTORE_AT, plan.restoreAt)
	root:SetAttribute(ATTRIBUTES.FINAL_FADE_IN_AT, plan.finalFadeInAt)
	root:SetAttribute(ATTRIBUTES.GAMEPLAY_AT, plan.gameplayAt)
	root:SetAttribute(ATTRIBUTES.SHOT_COUNT, 1)
	shot.Parent = root
	activeRaidId = raidId
	root:SetAttribute(ATTRIBUTES.ACTIVE, true)
	revision += 1
	root:SetAttribute(ATTRIBUTES.REVISION, revision)
	return plan
end
function RaidCutsceneSystem.CompleteCutscene(raidId: string): ()
	if activeRaidId == raidId then
		RaidCutsceneSystem.ClearImmediate()
	end
end
function RaidCutsceneSystem.Init(): ()
	if initialized then
		return
	end
	validateConfig()
	local runtime = Workspace:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	if runtime == nil then
		runtime = Instance.new("Folder")
		runtime.Name = CONFIG.RUNTIME_FOLDER_NAME
		runtime.Parent = Workspace
	end
	assert(runtime:IsA("Folder"), "[RaidCutsceneSystem] Runtime must be a Folder")
	local existing = runtime:FindFirstChild(CONFIG.STATE_FOLDER_NAME)
	if existing ~= nil then
		assert(
			existing:IsA("Folder") and existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true,
			"[RaidCutsceneSystem] Refusing to replace unowned state"
		)
		existing:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = CONFIG.STATE_FOLDER_NAME
	root:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	stateRoot = root
	RaidCutsceneSystem.ClearImmediate()
	root.Parent = runtime
	initialized = true
end
return RaidCutsceneSystem
