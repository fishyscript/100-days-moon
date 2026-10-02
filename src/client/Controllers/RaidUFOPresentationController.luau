--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidUFOMotion = require(ReplicatedStorage.Shared.Modules.RaidUFOMotion)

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
	REVISION: string,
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

type UFOConfig = RaidUFOMotion.Config & {
	RUNTIME_TEMPLATE_NAME: string,
	RUNTIME_FOLDER_NAME: string,
	STATE_FOLDER_NAME: string,
	CLIENT_VISUAL_FOLDER_NAME: string,
	VFX_PART_NAME: string,
	OWNED_ATTRIBUTE_NAME: string,
	MAX_CARRIERS: number,
	BEAM_MIN_HEIGHT_STUDS: number,
	BEAM_MAX_HEIGHT_STUDS: number,
	BEAM_ROTATION_DEGREES_PER_SECOND: number,
	MODEL_YAW_OFFSET_DEGREES: number,
	ATTRIBUTES: UFOAttributes,
	STUDIO_FAST_MODE: StudioFastMode,
}

type CarrierRecord = {
	state: Folder,
	model: Model,
	vfx: BasePart,
	beamBaseSize: Vector3,
	beamBaseRelative: CFrame,
	beamBaseTransparency: number,
	authoredRotation: CFrame,
	entryAt: number,
	leaveAt: number,
	entryStart: Vector3,
	entryControl: Vector3,
	hoverPosition: Vector3,
	facingPosition: Vector3,
	exitControl: Vector3,
	exitEnd: Vector3,
	hoverPhase: number,
	revision: number,
	valid: boolean,
	enterSound: Sound?,
	hoverSound: Sound?,
	exitSound: Sound?,
	enterSoundStarted: boolean,
	hoverSoundStarted: boolean,
	exitSoundStarted: boolean,
	revisionConnection: RBXScriptConnection,
}

type GeneralAudioConfig = {
	FOLDER_NAME: string,
	UFO_ENTER_SOUND_NAME: string,
	UFO_EXIT_SOUND_NAME: string,
	UFO_HOVER_SOUND_NAME: string,
	UFO_ENTER_SOUND_DURATION_SECONDS: number,
	UFO_HOVER_ENTRY_LEAD_SECONDS: number,
}

local RaidUFOPresentationController = {
	Priority = 73,
}

local RAID_CONFIG = GameConfig.RAIDS
local PRESENTATION = RAID_CONFIG.PRESENTATION
local CONFIG: UFOConfig = (PRESENTATION :: any).UFO
local ATTRIBUTES = CONFIG.ATTRIBUTES
local AUDIO: GeneralAudioConfig = (GameConfig.AUDIO :: any).GENERAL
local records: { [Folder]: CarrierRecord } = {}
local warned: { [string]: boolean } = {}
local motionConfig: RaidUFOMotion.Config
local template: Model
local visualRoot: Folder

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function buildMotionConfig(): RaidUFOMotion.Config
	local studioFast = isStudioFastMode()
	return table.freeze({
		ENTRY_SECONDS = if studioFast then CONFIG.STUDIO_FAST_MODE.ENTRY_SECONDS else CONFIG.ENTRY_SECONDS,
		EXIT_SECONDS = if studioFast then CONFIG.STUDIO_FAST_MODE.EXIT_SECONDS else CONFIG.EXIT_SECONDS,
		EXIT_RISE_SECONDS = if studioFast then CONFIG.STUDIO_FAST_MODE.EXIT_RISE_SECONDS else CONFIG.EXIT_RISE_SECONDS,
		EXIT_RISE_HEIGHT_STUDS = CONFIG.EXIT_RISE_HEIGHT_STUDS,
		EXIT_RISE_EASING_POWER = CONFIG.EXIT_RISE_EASING_POWER,
		EXIT_DRIFT_SECONDS = if studioFast
			then CONFIG.STUDIO_FAST_MODE.EXIT_DRIFT_SECONDS
			else CONFIG.EXIT_DRIFT_SECONDS,
		EXIT_DRIFT_DISTANCE_STUDS = CONFIG.EXIT_DRIFT_DISTANCE_STUDS,
		EXIT_DRIFT_EASING_POWER = CONFIG.EXIT_DRIFT_EASING_POWER,
		EXIT_BOOST_SECONDS = if studioFast
			then CONFIG.STUDIO_FAST_MODE.EXIT_BOOST_SECONDS
			else CONFIG.EXIT_BOOST_SECONDS,
		EXIT_BOOST_EASING_POWER = CONFIG.EXIT_BOOST_EASING_POWER,
		SIGMOID_SHARPNESS = CONFIG.SIGMOID_SHARPNESS,
		ENTRY_BANK_DEGREES = CONFIG.ENTRY_BANK_DEGREES,
		EXIT_BANK_DEGREES = CONFIG.EXIT_BANK_DEGREES,
		HOVER_BOB_AMPLITUDE_STUDS = CONFIG.HOVER_BOB_AMPLITUDE_STUDS,
		HOVER_BOB_CYCLES_PER_SECOND = CONFIG.HOVER_BOB_CYCLES_PER_SECOND,
		HOVER_YAW_DEGREES = CONFIG.HOVER_YAW_DEGREES,
		HOVER_YAW_CYCLES_PER_SECOND = CONFIG.HOVER_YAW_CYCLES_PER_SECOND,
		BEAM_DEPLOY_SECONDS = if studioFast
			then CONFIG.STUDIO_FAST_MODE.BEAM_DEPLOY_SECONDS
			else CONFIG.BEAM_DEPLOY_SECONDS,
		BEAM_RETRACT_SECONDS = if studioFast
			then CONFIG.STUDIO_FAST_MODE.BEAM_RETRACT_SECONDS
			else CONFIG.BEAM_RETRACT_SECONDS,
	})
end

local function validateConfig()
	if
		CONFIG.RUNTIME_TEMPLATE_NAME == ""
		or CONFIG.RUNTIME_FOLDER_NAME == ""
		or CONFIG.STATE_FOLDER_NAME == ""
		or CONFIG.CLIENT_VISUAL_FOLDER_NAME == ""
		or CONFIG.VFX_PART_NAME == ""
		or CONFIG.OWNED_ATTRIBUTE_NAME == ""
		or not isFinite(CONFIG.BEAM_MIN_HEIGHT_STUDS)
		or CONFIG.BEAM_MIN_HEIGHT_STUDS < 0
		or not isFinite(CONFIG.BEAM_MAX_HEIGHT_STUDS)
		or CONFIG.BEAM_MAX_HEIGHT_STUDS <= CONFIG.BEAM_MIN_HEIGHT_STUDS
		or not isFinite(CONFIG.BEAM_ROTATION_DEGREES_PER_SECOND)
		or CONFIG.BEAM_ROTATION_DEGREES_PER_SECOND < 0
		or not isFinite(CONFIG.MODEL_YAW_OFFSET_DEGREES)
		or AUDIO.FOLDER_NAME == ""
		or AUDIO.UFO_ENTER_SOUND_NAME == ""
		or AUDIO.UFO_EXIT_SOUND_NAME == ""
		or AUDIO.UFO_HOVER_SOUND_NAME == ""
		or not isFinite(AUDIO.UFO_ENTER_SOUND_DURATION_SECONDS)
		or AUDIO.UFO_ENTER_SOUND_DURATION_SECONDS <= 0
		or CONFIG.ENTRY_SECONDS >= AUDIO.UFO_ENTER_SOUND_DURATION_SECONDS
		or not isFinite(AUDIO.UFO_HOVER_ENTRY_LEAD_SECONDS)
		or AUDIO.UFO_HOVER_ENTRY_LEAD_SECONDS < 0
	then
		error("[RaidUFOPresentationController] UFO presentation configuration is invalid", 2)
	end
end

local function warnOnce(key: string, message: string)
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[RaidUFOPresentationController] {message}`)
end

local function findAudioSource(name: string): Sound?
	local folder = SoundService:FindFirstChild(AUDIO.FOLDER_NAME)
	if folder == nil then
		warnOnce("AudioFolder", `Optional SoundService.{AUDIO.FOLDER_NAME} is missing; UFO audio is disabled`)
		return nil
	end
	local instance = folder:FindFirstChild(name)
	if instance == nil or not instance:IsA("Sound") then
		warnOnce(`Audio:{name}`, `Optional UFO sound {AUDIO.FOLDER_NAME}.{name} is missing`)
		return nil
	end
	return instance
end

local function cloneSpatialSound(name: string, parent: BasePart, looped: boolean): Sound?
	local source = findAudioSource(name)
	if source == nil then
		return nil
	end
	if not source.Archivable then
		warnOnce(`AudioArchivable:{name}`, `Optional UFO sound {source:GetFullName()} is not Archivable`)
		return nil
	end
	local clone = source:Clone()
	if not clone:IsA("Sound") then
		clone:Destroy()
		warnOnce(`AudioClone:{name}`, `Optional UFO sound {source:GetFullName()} could not be cloned`)
		return nil
	end
	clone.Looped = looped
	clone.Parent = parent
	return clone
end

local function playOneShotAt(sound: Sound?, eventAt: number, now: number, fallbackDuration: number)
	if sound == nil then
		return
	end
	local lateness = math.max(0, now - eventAt)
	local loadedDuration = sound.TimeLength
	local duration = if isFinite(loadedDuration) and loadedDuration > 0 then loadedDuration else fallbackDuration
	if lateness >= duration then
		return
	end
	pcall(function()
		sound.Looped = false
		sound.TimePosition = lateness
		sound:Play()
	end)
end

local function playLoopAt(sound: Sound?, eventAt: number, now: number)
	if sound == nil then
		return
	end
	pcall(function()
		sound.Looped = true
		local duration = sound.TimeLength
		if isFinite(duration) and duration > 0 then
			sound.TimePosition = math.max(0, now - eventAt) % duration
		end
		sound:Play()
	end)
end

local function stopSound(sound: Sound?)
	if sound ~= nil and sound.IsPlaying then
		pcall(function()
			sound:Stop()
		end)
	end
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:WaitForChild(name, 10)
	if child == nil or not child:IsA("Folder") then
		error(`[RaidUFOPresentationController] Missing required Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectTemplate(): Model
	local assets = expectFolder(ReplicatedStorage, PRESENTATION.ASSETS_FOLDER_NAME)
	local child = assets:WaitForChild(CONFIG.RUNTIME_TEMPLATE_NAME, 10)
	if child == nil or not child:IsA("Model") or child.PrimaryPart == nil then
		error(
			`[RaidUFOPresentationController] Missing runtime UFO template {assets:GetFullName()}.{CONFIG.RUNTIME_TEMPLATE_NAME}`,
			2
		)
	end
	return child
end

local function prepareVisualRoot(): Folder
	local existing = Workspace:FindFirstChild(CONFIG.CLIENT_VISUAL_FOLDER_NAME)
	if existing ~= nil then
		if existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
			error(`[RaidUFOPresentationController] Refusing to replace unowned {existing:GetFullName()}`, 2)
		end
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.CLIENT_VISUAL_FOLDER_NAME
	folder:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	folder.Parent = Workspace
	return folder
end

local function destroyRecord(state: Folder)
	local record = records[state]
	if record == nil then
		return
	end
	records[state] = nil
	record.revisionConnection:Disconnect()
	record.model:Destroy()
end

local function readNumber(state: Folder, name: string): number?
	local value = state:GetAttribute(name)
	return if type(value) == "number" and isFinite(value) then value else nil
end

local function readVector3(state: Folder, name: string): Vector3?
	local value = state:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else nil
end

local function reconcileRecord(record: CarrierRecord)
	local state = record.state
	local raidId = state:GetAttribute(ATTRIBUTES.RAID_ID)
	local directionIndex = readNumber(state, ATTRIBUTES.DIRECTION_INDEX)
	local entryAt = readNumber(state, ATTRIBUTES.ENTRY_AT)
	local leaveAt = readNumber(state, ATTRIBUTES.LEAVE_AT)
	local entryStart = readVector3(state, ATTRIBUTES.ENTRY_START)
	local entryControl = readVector3(state, ATTRIBUTES.ENTRY_CONTROL)
	local hoverPosition = readVector3(state, ATTRIBUTES.HOVER_POSITION)
	local facingPosition = readVector3(state, ATTRIBUTES.FACING_POSITION)
	local exitControl = readVector3(state, ATTRIBUTES.EXIT_CONTROL)
	local exitEnd = readVector3(state, ATTRIBUTES.EXIT_END)
	local hoverPhase = readNumber(state, ATTRIBUTES.HOVER_PHASE)
	local revision = readNumber(state, ATTRIBUTES.REVISION)
	if
		type(raidId) ~= "string"
		or raidId == ""
		or directionIndex == nil
		or directionIndex < 1
		or directionIndex > CONFIG.MAX_CARRIERS
		or directionIndex % 1 ~= 0
		or entryAt == nil
		or leaveAt == nil
		or leaveAt < 0
		or entryStart == nil
		or entryControl == nil
		or hoverPosition == nil
		or facingPosition == nil
		or exitControl == nil
		or exitEnd == nil
		or hoverPhase == nil
		or revision == nil
		or revision < 1
		or revision % 1 ~= 0
	then
		record.valid = false
		warn(`[RaidUFOPresentationController] Ignoring malformed carrier state {state:GetFullName()}`)
		return
	end

	record.entryAt = entryAt
	record.leaveAt = leaveAt
	record.entryStart = entryStart
	record.entryControl = entryControl
	record.hoverPosition = hoverPosition
	record.facingPosition = facingPosition
	record.exitControl = exitControl
	record.exitEnd = exitEnd
	record.hoverPhase = hoverPhase
	record.revision = revision
	record.valid = true
end

local function bindCarrierState(state: Folder)
	if records[state] ~= nil or state:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
		return
	end
	local clone = template:Clone()
	clone.Name = state.Name
	local vfx = clone:FindFirstChild(CONFIG.VFX_PART_NAME, true)
	if vfx == nil or not vfx:IsA("BasePart") or clone.PrimaryPart == nil then
		clone:Destroy()
		warn(`[RaidUFOPresentationController] Runtime UFO template is missing {CONFIG.VFX_PART_NAME} or PrimaryPart`)
		return
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
		end
	end

	local authoredPivot = clone:GetPivot()
	local record = {} :: CarrierRecord
	record.state = state
	record.model = clone
	record.vfx = vfx
	record.beamBaseSize = vfx.Size
	record.beamBaseRelative = authoredPivot:ToObjectSpace(vfx.CFrame)
	record.beamBaseTransparency = vfx.Transparency
	record.authoredRotation = CFrame.Angles(0, math.rad(CONFIG.MODEL_YAW_OFFSET_DEGREES), 0)
		* (authoredPivot - authoredPivot.Position)
	record.entryAt = 0
	record.leaveAt = 0
	record.entryStart = Vector3.zero
	record.entryControl = Vector3.zero
	record.hoverPosition = Vector3.zero
	record.facingPosition = Vector3.zAxis
	record.exitControl = Vector3.zero
	record.exitEnd = Vector3.zero
	record.hoverPhase = 0
	record.revision = 0
	record.valid = false
	record.enterSound = cloneSpatialSound(AUDIO.UFO_ENTER_SOUND_NAME, vfx, false)
	record.hoverSound = cloneSpatialSound(AUDIO.UFO_HOVER_SOUND_NAME, vfx, true)
	record.exitSound = cloneSpatialSound(AUDIO.UFO_EXIT_SOUND_NAME, vfx, false)
	record.enterSoundStarted = false
	record.hoverSoundStarted = false
	record.exitSoundStarted = false
	record.revisionConnection = state:GetAttributeChangedSignal(ATTRIBUTES.REVISION):Connect(function()
		reconcileRecord(record)
	end)
	records[state] = record
	reconcileRecord(record)
end

local function updateBeam(record: CarrierRecord, pose: CFrame, now: number, leaveAt: number)
	local alpha = RaidUFOMotion.EvaluateBeamAlpha(now, record.entryAt, leaveAt, motionConfig)
	local height = CONFIG.BEAM_MIN_HEIGHT_STUDS + (CONFIG.BEAM_MAX_HEIGHT_STUDS - CONFIG.BEAM_MIN_HEIGHT_STUDS) * alpha
	local baseSize = record.beamBaseSize
	record.vfx.Size = Vector3.new(baseSize.X, height, baseSize.Z)
	local extensionOffset = (height - baseSize.Y) * 0.5
	local rotation = math.rad(CONFIG.BEAM_ROTATION_DEGREES_PER_SECOND) * math.max(0, now - record.entryAt)
	record.vfx.CFrame = pose
		* record.beamBaseRelative
		* CFrame.new(0, extensionOffset, 0)
		* CFrame.Angles(0, rotation, 0)
	record.vfx.Transparency = 1 - alpha * (1 - record.beamBaseTransparency)
end

local function updateAudio(record: CarrierRecord, now: number, leaveAt: number)
	if not record.enterSoundStarted and now >= record.entryAt then
		record.enterSoundStarted = true
		playOneShotAt(record.enterSound, record.entryAt, now, AUDIO.UFO_ENTER_SOUND_DURATION_SECONDS)
	end

	local hoverStartsAt = record.entryAt + math.max(0, motionConfig.ENTRY_SECONDS - AUDIO.UFO_HOVER_ENTRY_LEAD_SECONDS)
	if not record.hoverSoundStarted and now >= hoverStartsAt and now < leaveAt then
		record.hoverSoundStarted = true
		playLoopAt(record.hoverSound, hoverStartsAt, now)
	end

	if not record.exitSoundStarted and now >= leaveAt then
		record.exitSoundStarted = true
		stopSound(record.hoverSound)
		playOneShotAt(record.exitSound, leaveAt, now, motionConfig.EXIT_SECONDS)
	end
end

local function renderCarriers()
	local now = Workspace:GetServerTimeNow()
	for _, record in records do
		if not record.valid then
			continue
		end
		if now < record.entryAt then
			if record.model.Parent ~= nil then
				record.model.Parent = nil
			end
			continue
		end
		local needsParent = record.model.Parent == nil
		local leaveAt = if record.leaveAt > 0 then record.leaveAt else math.huge
		local pose = RaidUFOMotion.EvaluatePose(
			now,
			record.entryAt,
			leaveAt,
			record.entryStart,
			record.entryControl,
			record.hoverPosition,
			record.facingPosition,
			record.exitControl,
			record.exitEnd,
			record.authoredRotation,
			record.hoverPhase,
			motionConfig
		)
		record.model:PivotTo(pose)
		updateBeam(record, pose, now, leaveAt)
		if needsParent then
			record.model.Parent = visualRoot
		end
		updateAudio(record, now, leaveAt)
	end
end

function RaidUFOPresentationController.Init()
	validateConfig()
	motionConfig = buildMotionConfig()
	template = expectTemplate()
	visualRoot = prepareVisualRoot()
	local runtime = expectFolder(Workspace, CONFIG.RUNTIME_FOLDER_NAME)
	local stateRoot = expectFolder(runtime, CONFIG.STATE_FOLDER_NAME)
	for _, child in stateRoot:GetChildren() do
		if child:IsA("Folder") then
			bindCarrierState(child)
		end
	end
	stateRoot.ChildAdded:Connect(function(child)
		if child:IsA("Folder") then
			bindCarrierState(child)
		end
	end)
	stateRoot.ChildRemoved:Connect(function(child)
		if child:IsA("Folder") then
			destroyRecord(child)
		end
	end)
	RunService.RenderStepped:Connect(renderCarriers)
end

return RaidUFOPresentationController
