--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local OutcropConfig = require(ReplicatedStorage.Shared.Config.OutcropConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local WorldFeedbackConfig = require(ReplicatedStorage.Shared.Config.WorldFeedbackConfig)
local EffectPool = require(ReplicatedStorage.Shared.Modules.EffectPool)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CameraModeController = require(script.Parent.CameraModeController)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)

type AuthoredEmitter = {
	emitter: ParticleEmitter,
	emitCount: number,
}

type EffectSlot = {
	part: Part,
	attachment: Attachment,
	dust: ParticleEmitter,
	chips: ParticleEmitter,
	sparks: ParticleEmitter,
	authoredEmitters: { AuthoredEmitter },
	busyUntil: number,
}

type HighlightSlot = {
	highlight: Highlight,
	tween: Tween?,
	revision: number,
}

type MiningFeedbackData = {
	sequence: number,
	accepted: boolean,
	reason: number,
	kind: number,
	nodeId: string,
	target: Instance?,
	position: Vector3,
	normal: Vector3,
	healthRatio: number,
	oreType: string,
}

type MiningImpactData = {
	kind: number,
	nodeId: string,
	target: Instance?,
	position: Vector3,
	normal: Vector3,
	healthRatio: number,
	oreType: string,
}

type ResourceDefinition = {
	category: "Metal" | "Crystal",
	uiColor: Color3,
}

type ImpactFamily = "Rock" | "Metal" | "Crystal" | "Outcrop"

type ImpactProfile = {
	DUST_COUNT_MULTIPLIER: number,
	CHIP_COUNT_MULTIPLIER: number,
	SPARK_COUNT: number,
	AUTHORED_EMITTER_MULTIPLIER: number,
	SOUND_VARIATION_MULTIPLIER: number,
	HIT_SOUND_NAME: string,
	BREAK_SOUND_NAME: string,
	HIT_CUE_NAME: string,
	BREAK_CUE_NAME: string,
	PITCH: number,
	BREAK_EFFECT_NAME: string,
	DEPLETE_EFFECT_NAME: string,
}

type WorldResourceDefinition = {
	impactFamily: ImpactFamily,
}

type AuthoredVoice = {
	sound: Sound,
	attachment: Attachment?,
}

type AuthoredPool = {
	voices: { AuthoredVoice },
	nextIndex: number,
}

local MiningPresentationController = {
	Priority = 72,
}

local PRESENTATION = GameConfig.MINING.PRESENTATION
local RESOURCES: { [string]: ResourceDefinition } = GameConfig.MINING.RESOURCES :: any
local WORLD_RESOURCES: { [string]: WorldResourceDefinition } = GameConfig.MAP_GENERATION.RESOURCES.DEFINITIONS :: any
local IMPACT_FAMILIES: { [ImpactFamily]: ImpactProfile } = PRESENTATION.IMPACT_FAMILIES :: any
local FEEDBACK = WorldFeedbackConfig.MINING
local Packets = Network.Packets
local MiningImpactKind = Network.MiningImpactKind
local localPlayer = Players.LocalPlayer
local random = Random.new()

local presentationFolder: Folder
local targetHighlight: Highlight
local hapticEffect: HapticEffect
local effectSlots: { EffectSlot } = {}
local highlightSlots: { HighlightSlot } = {}
local nextEffectSlot = 1
local nextHighlightSlot = 1
local currentTarget: Instance? = nil
local targetListeners: { () -> () } = {}
local pendingPredictions: { [number]: boolean } = {}
local discoveredResourceTypes: { [string]: boolean } = {}
local spatialSoundPools: { [Sound]: AuthoredPool } = {}
local flatSoundPools: { [Sound]: AuthoredPool } = {}
-- Reused by every mining cue; SoundCues reads options synchronously and keeps no reference.
local cueOptions: SoundCues.PlayOptions = { pitch = 1 }
local hitAttachmentTemplate: Attachment? = nil
local initialized = false

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function validateConfig()
	if
		PRESENTATION.EFFECT_POOL_SIZE < 1
		or PRESENTATION.EFFECT_POOL_SIZE % 1 ~= 0
		or PRESENTATION.IMPACT_HIGHLIGHT_POOL_SIZE < 1
		or PRESENTATION.IMPACT_HIGHLIGHT_POOL_SIZE % 1 ~= 0
		or PRESENTATION.EFFECT_SLOT_BUSY_SECONDS <= 0
		or PRESENTATION.IMPACT_HIGHLIGHT_SECONDS <= 0
		or PRESENTATION.PREDICTION_TIMEOUT_SECONDS <= 0
		or PRESENTATION.OBSERVER_MAX_DISTANCE_STUDS <= 0
		or PRESENTATION.HIT_VFX_ASSETS_FOLDER_NAME == ""
		or PRESENTATION.HIT_VFX_FOLDER_NAME == ""
		or PRESENTATION.HIT_VFX_ATTACHMENT_NAME == ""
		or PRESENTATION.HIT_VFX_EMIT_COUNT_ATTRIBUTE_NAME == ""
		or PRESENTATION.AUTHORED_SOUND_VOICES < 1
		or PRESENTATION.AUTHORED_SOUND_VOICES % 1 ~= 0
		or SoundCueConfig.CUES[PRESENTATION.SWING_CUE_NAME] == nil
		or FEEDBACK.EFFECT_SURFACE_OFFSET_STUDS < 0
		or FEEDBACK.NODE_BREAK_PITCH_SCALE <= 0
		or FEEDBACK.BREAK_FALLBACK_PITCH_SCALE <= 0
	then
		error("[MiningPresentationController] Mining presentation configuration is invalid", 2)
	end
	for _, familyName in { "Rock", "Metal", "Crystal", PRESENTATION.OUTCROP_IMPACT_FAMILY } do
		local profile = IMPACT_FAMILIES[familyName :: ImpactFamily]
		if
			profile == nil
			or profile.DUST_COUNT_MULTIPLIER < 0
			or profile.CHIP_COUNT_MULTIPLIER < 0
			or profile.SPARK_COUNT < 0
			or profile.SPARK_COUNT % 1 ~= 0
			or profile.AUTHORED_EMITTER_MULTIPLIER < 0
			or profile.SOUND_VARIATION_MULTIPLIER < 0
			or profile.HIT_SOUND_NAME == ""
			or profile.BREAK_SOUND_NAME == ""
			or SoundCueConfig.CUES[profile.HIT_CUE_NAME] == nil
			or SoundCueConfig.CUES[profile.BREAK_CUE_NAME] == nil
			or profile.PITCH <= 0
			or profile.BREAK_EFFECT_NAME == ""
			or profile.DEPLETE_EFFECT_NAME == ""
		then
			error(`[MiningPresentationController] Invalid {familyName} impact profile`, 2)
		end
	end
end

local function collectAuthoredEmitters(root: Attachment): { AuthoredEmitter }
	local authoredEmitters: { AuthoredEmitter } = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			local emitCount = descendant:GetAttribute(PRESENTATION.HIT_VFX_EMIT_COUNT_ATTRIBUTE_NAME)
			if type(emitCount) ~= "number" or not isFiniteNumber(emitCount) or emitCount < 0 or emitCount % 1 ~= 0 then
				error(
					`[MiningPresentationController] {descendant:GetFullName()} needs a non-negative integer {PRESENTATION.HIT_VFX_EMIT_COUNT_ATTRIBUTE_NAME} attribute`,
					2
				)
			end
			descendant.Enabled = false
			table.insert(authoredEmitters, {
				emitter = descendant,
				emitCount = emitCount,
			})
		end
	end
	if #authoredEmitters == 0 then
		error(`[MiningPresentationController] {root:GetFullName()} has no ParticleEmitter descendants`, 2)
	end
	return authoredEmitters
end

local function resolveHitAttachmentTemplate(): Attachment
	local assets = ReplicatedStorage.Shared:FindFirstChild(PRESENTATION.HIT_VFX_ASSETS_FOLDER_NAME)
	local vfx = if assets then assets:FindFirstChild(PRESENTATION.HIT_VFX_FOLDER_NAME) else nil
	local template = if vfx then vfx:FindFirstChild(PRESENTATION.HIT_VFX_ATTACHMENT_NAME) else nil
	if template == nil or not template:IsA("Attachment") then
		error(
			`[MiningPresentationController] Missing Attachment ReplicatedStorage.Shared.{PRESENTATION.HIT_VFX_ASSETS_FOLDER_NAME}.{PRESENTATION.HIT_VFX_FOLDER_NAME}.{PRESENTATION.HIT_VFX_ATTACHMENT_NAME}`,
			2
		)
	end
	collectAuthoredEmitters(template)
	return template
end

local function createDustEmitter(parent: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Dust"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Texture = PRESENTATION.DUST_TEXTURE
	emitter.Lifetime = NumberRange.new(PRESENTATION.DUST_LIFETIME_MIN_SECONDS, PRESENTATION.DUST_LIFETIME_MAX_SECONDS)
	emitter.Speed = NumberRange.new(PRESENTATION.DUST_SPEED_MIN, PRESENTATION.DUST_SPEED_MAX)
	emitter.Drag = PRESENTATION.DUST_DRAG
	emitter.Acceleration = Vector3.new(0, PRESENTATION.DUST_UPWARD_ACCELERATION, 0)
	emitter.SpreadAngle = Vector2.new(PRESENTATION.DUST_SPREAD_DEGREES, PRESENTATION.DUST_SPREAD_DEGREES)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-PRESENTATION.DUST_ROTATION_SPEED, PRESENTATION.DUST_ROTATION_SPEED)
	emitter.LightEmission = 0
	emitter.LightInfluence = 1
	emitter.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, PRESENTATION.DUST_START_SIZE),
		NumberSequenceKeypoint.new(1, PRESENTATION.DUST_END_SIZE),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(0.65, 0.52),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = parent
	return emitter
end

local function createChipEmitter(parent: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Chips"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Texture = PRESENTATION.CHIP_TEXTURE
	emitter.Lifetime = NumberRange.new(PRESENTATION.CHIP_LIFETIME_MIN_SECONDS, PRESENTATION.CHIP_LIFETIME_MAX_SECONDS)
	emitter.Speed = NumberRange.new(PRESENTATION.CHIP_SPEED_MIN, PRESENTATION.CHIP_SPEED_MAX)
	emitter.Acceleration = Vector3.new(0, -PRESENTATION.CHIP_DOWNWARD_ACCELERATION, 0)
	emitter.SpreadAngle = Vector2.new(PRESENTATION.CHIP_SPREAD_DEGREES, PRESENTATION.CHIP_SPREAD_DEGREES)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-PRESENTATION.CHIP_ROTATION_SPEED, PRESENTATION.CHIP_ROTATION_SPEED)
	emitter.LightEmission = 0.08
	emitter.LightInfluence = 0.92
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, PRESENTATION.CHIP_START_SIZE),
		NumberSequenceKeypoint.new(1, PRESENTATION.CHIP_END_SIZE),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.72, 0.18),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = parent
	return emitter
end

local function createSparkEmitter(parent: Attachment): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Sparks"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Texture = PRESENTATION.SPARK_TEXTURE
	emitter.Lifetime = NumberRange.new(PRESENTATION.SPARK_LIFETIME_MIN_SECONDS, PRESENTATION.SPARK_LIFETIME_MAX_SECONDS)
	emitter.Speed = NumberRange.new(PRESENTATION.SPARK_SPEED_MIN, PRESENTATION.SPARK_SPEED_MAX)
	emitter.Drag = PRESENTATION.SPARK_DRAG
	emitter.SpreadAngle = Vector2.new(PRESENTATION.SPARK_SPREAD_DEGREES, PRESENTATION.SPARK_SPREAD_DEGREES)
	emitter.LightEmission = 0.7
	emitter.LightInfluence = 0.3
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, PRESENTATION.SPARK_START_SIZE),
		NumberSequenceKeypoint.new(1, PRESENTATION.SPARK_END_SIZE),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = parent
	return emitter
end

local function createEffectSlot(index: number): EffectSlot
	local template = hitAttachmentTemplate
	if template == nil then
		error("[MiningPresentationController] Hit VFX template was not loaded", 2)
	end

	local part = Instance.new("Part")
	part.Name = `Impact{index}`
	part.Size = Vector3.one * 0.05
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = presentationFolder

	local attachment = Instance.new("Attachment")
	attachment.Name = "Emitter"
	attachment.Parent = part
	local authoredAttachment = template:Clone()
	authoredAttachment.Parent = part

	return {
		part = part,
		attachment = attachment,
		dust = createDustEmitter(attachment),
		chips = createChipEmitter(attachment),
		sparks = createSparkEmitter(attachment),
		authoredEmitters = collectAuthoredEmitters(authoredAttachment),
		busyUntil = -math.huge,
	}
end

local function acquireEffectSlot(): EffectSlot
	local now = os.clock()
	for offset = 0, #effectSlots - 1 do
		local index = (nextEffectSlot + offset - 1) % #effectSlots + 1
		local slot = effectSlots[index]
		if slot.busyUntil <= now then
			nextEffectSlot = index % #effectSlots + 1
			slot.busyUntil = now + PRESENTATION.EFFECT_SLOT_BUSY_SECONDS
			return slot
		end
	end

	local slot = effectSlots[nextEffectSlot]
	nextEffectSlot = nextEffectSlot % #effectSlots + 1
	slot.busyUntil = now + PRESENTATION.EFFECT_SLOT_BUSY_SECONDS
	return slot
end

local function getSafeNormal(normal: Vector3): Vector3
	return if isFiniteVector3(normal) and normal.Magnitude > 0 then normal.Unit else Vector3.yAxis
end

local function isBreakKind(kind: number): boolean
	return kind == MiningImpactKind.StageBreak or kind == MiningImpactKind.NodeBreak
end

local function emitBurst(
	position: Vector3,
	normal: Vector3,
	color: Color3,
	impactProfile: ImpactProfile,
	strong: boolean,
	emitAuthoredHitVfx: boolean
): boolean
	if not isFiniteVector3(position) then
		return false
	end
	local safeNormal = getSafeNormal(normal)
	local slot = acquireEffectSlot()
	local offsetPosition = position + safeNormal * PRESENTATION.SURFACE_OFFSET_STUDS
	slot.part.CFrame = CFrame.lookAt(offsetPosition, offsetPosition + safeNormal)
	local colorSequence = ColorSequence.new(color)
	slot.dust.Color = colorSequence
	slot.chips.Color = colorSequence
	slot.sparks.Color = colorSequence
	local dustCount = if strong then PRESENTATION.BREAK_DUST_COUNT else PRESENTATION.DUST_COUNT
	local chipCount = if strong then PRESENTATION.BREAK_CHIP_COUNT else PRESENTATION.CHIP_COUNT
	slot.dust:Emit(GraphicsQuality.ScaleParticleCount(dustCount * impactProfile.DUST_COUNT_MULTIPLIER))
	slot.chips:Emit(GraphicsQuality.ScaleParticleCount(chipCount * impactProfile.CHIP_COUNT_MULTIPLIER))
	slot.sparks:Emit(GraphicsQuality.ScaleParticleCount(impactProfile.SPARK_COUNT * if strong then 2 else 1))
	if emitAuthoredHitVfx then
		for _, authoredEmitter in slot.authoredEmitters do
			local emitCount = GraphicsQuality.ScaleParticleCount(
				authoredEmitter.emitCount * impactProfile.AUTHORED_EMITTER_MULTIPLIER
			)
			if emitCount > 0 then
				authoredEmitter.emitter:Emit(emitCount)
			end
		end
	end
	return true
end

local function pulseImpactHighlight(target: Instance?, color: Color3)
	if target == nil or not target:IsDescendantOf(Workspace) then
		return
	end
	local slot = highlightSlots[nextHighlightSlot]
	nextHighlightSlot = nextHighlightSlot % #highlightSlots + 1
	slot.revision += 1
	local revision = slot.revision
	if slot.tween then
		slot.tween:Cancel()
	end

	local highlight = slot.highlight
	highlight.Adornee = target
	highlight.FillColor = color
	highlight.OutlineColor = color
	highlight.FillTransparency = PRESENTATION.IMPACT_FILL_TRANSPARENCY
	highlight.OutlineTransparency = PRESENTATION.IMPACT_OUTLINE_TRANSPARENCY
	highlight.Enabled = true
	local tween = TweenService:Create(
		highlight,
		TweenInfo.new(PRESENTATION.IMPACT_HIGHLIGHT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			FillTransparency = 1,
			OutlineTransparency = 1,
		}
	)
	slot.tween = tween
	tween:Play()
	task.delay(PRESENTATION.IMPACT_HIGHLIGHT_SECONDS, function()
		if slot.revision == revision then
			highlight.Enabled = false
			highlight.Adornee = nil
		end
	end)
end

local function getImpactColor(_kind: number, oreType: string): Color3
	local definition = RESOURCES[oreType]
	return if definition then definition.uiColor else PRESENTATION.ROCK_COLOR
end

local function getImpactProfile(oreType: string): ImpactProfile
	-- Outcrops share the ore impact packets but are dug regolith, not ore.
	if oreType == OutcropConfig.DISPLAY_NAME then
		return IMPACT_FAMILIES[PRESENTATION.OUTCROP_IMPACT_FAMILY :: ImpactFamily]
	end
	local worldDefinition = WORLD_RESOURCES[oreType]
	local resourceDefinition = RESOURCES[oreType]
	local family: ImpactFamily = if worldDefinition
		then worldDefinition.impactFamily
		else if resourceDefinition and resourceDefinition.category == "Crystal" then "Crystal" else "Metal"
	return IMPACT_FAMILIES[family]
end

local function getSoundTemplate(name: string): Sound?
	local folder = SoundService:FindFirstChild(PRESENTATION.SOUND_FOLDER_NAME)
	if folder then
		local folderSound = folder:FindFirstChild(name)
		if folderSound and folderSound:IsA("Sound") then
			return folderSound
		end
	end
	local sound = SoundService:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		return sound
	end
	if table.find(PRESENTATION.SWING_SOUND_NAMES, name) then
		local combatAudio = GameConfig.AUDIO.COMBAT
		local combatFolder = SoundService:FindFirstChild(combatAudio.FOLDER_NAME)
		local fallback = if combatFolder then combatFolder:FindFirstChild(combatAudio.MELEE_SWING_SOUND_NAME) else nil
		if fallback and fallback:IsA("Sound") then
			return fallback
		end
	end
	return nil
end

-- Authored Studio sounds keep a few reused copies each: 3D ones on attachments in
-- Terrain, 2D ones in SoundService. A copy lost with its parent is rebuilt lazily.
local function takeAuthoredVoice(template: Sound, spatial: boolean): AuthoredVoice
	local pools = if spatial then spatialSoundPools else flatSoundPools
	local pool = pools[template]
	if pool == nil then
		pool = { voices = {}, nextIndex = 1 }
		pools[template] = pool
	end
	local index = pool.nextIndex
	pool.nextIndex = index % PRESENTATION.AUTHORED_SOUND_VOICES + 1
	local existing = pool.voices[index]
	if existing ~= nil and existing.sound:IsDescendantOf(game) then
		return existing
	end

	local sound = template:Clone()
	sound.Looped = false
	local attachment: Attachment? = nil
	if spatial then
		local anchor = Instance.new("Attachment")
		anchor.Name = "MiningSound"
		sound.Parent = anchor
		anchor.Parent = Workspace.Terrain
		attachment = anchor
	else
		sound.Parent = SoundService
	end
	local voice: AuthoredVoice = { sound = sound, attachment = attachment }
	pool.voices[index] = voice
	return voice
end

-- Plays an authored sound at `position`, or flat when position is nil.
local function playAuthored(name: string, position: Vector3?, variationMultiplier: number, pitch: number): boolean
	local template = getSoundTemplate(name)
	if template == nil then
		return false
	end
	local voice = takeAuthoredVoice(template, position ~= nil)
	local attachment = voice.attachment
	if attachment ~= nil and position ~= nil then
		attachment.WorldPosition = position
	end
	local sound = voice.sound
	local variationRange = PRESENTATION.SOUND_PLAYBACK_VARIATION * variationMultiplier
	local variation = random:NextNumber(-variationRange, variationRange)
	sound.PlaybackSpeed = math.max(0.05, template.PlaybackSpeed * pitch * (1 + variation))
	sound.TimePosition = 0
	sound:Play()
	return true
end

-- True when the cue has an upload (it may still be throttled or culled), so callers
-- skip the authored fallback instead of doubling it.
local function playCue(name: string, position: Vector3, pitch: number): boolean
	if not SoundCues.has(name) then
		return false
	end
	cueOptions.pitch = (SoundCueConfig.CUES[name].pitch or 1) * pitch
	SoundCues.playAt(name, position, cueOptions)
	return true
end

local function chooseSoundName(names: { string }): string?
	if #names == 0 then
		return nil
	end
	return names[random:NextInteger(1, #names)]
end

-- A hit always sounds: the family cue, its authored take, a shell take, then rockHit.
local function playHitSound(profile: ImpactProfile, position: Vector3, pitchScale: number): ()
	local pitch = profile.PITCH * pitchScale
	if playCue(profile.HIT_CUE_NAME, position, pitch) then
		return
	end
	if playAuthored(profile.HIT_SOUND_NAME, position, profile.SOUND_VARIATION_MULTIPLIER, pitch) then
		return
	end
	local name = chooseSoundName(PRESENTATION.NODE_HIT_SOUND_NAMES)
	if name ~= nil and playAuthored(name, position, 1, pitch) then
		return
	end
	playAuthored(PRESENTATION.DEFAULT_HIT_SOUND_NAME, position, 1, pitch)
end

-- A break with no break take falls back to a deeper hit, so the striker's confirmed
-- break is never silent after their predicted contact already played.
local function playBreakSound(kind: number, profile: ImpactProfile, position: Vector3): ()
	local pitch = profile.PITCH * if kind == MiningImpactKind.NodeBreak then FEEDBACK.NODE_BREAK_PITCH_SCALE else 1
	if playCue(profile.BREAK_CUE_NAME, position, pitch) then
		return
	end
	if playAuthored(profile.BREAK_SOUND_NAME, position, profile.SOUND_VARIATION_MULTIPLIER, pitch) then
		return
	end
	if playAuthored(PRESENTATION.STAGE_BREAK_SOUND_NAME, position, 1, pitch) then
		return
	end
	playHitSound(profile, position, FEEDBACK.BREAK_FALLBACK_PITCH_SCALE)
end

local function playImpactSound(kind: number, profile: ImpactProfile, position: Vector3): ()
	if isBreakKind(kind) then
		playBreakSound(kind, profile, position)
	elseif kind == MiningImpactKind.NodeHit then
		playHitSound(profile, position, 1)
	end
end

local function surfaceCFrame(position: Vector3, up: Vector3): CFrame
	local reference = if math.abs(up.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	return CFrame.fromMatrix(position, reference:Cross(up).Unit, up)
end

-- Stage breaks burst off the struck face; a depleted node's cloud rises world-up,
-- since the model is gone.
local function playBreakEffect(
	kind: number,
	profile: ImpactProfile,
	position: Vector3,
	normal: Vector3,
	color: Color3
): ()
	local depleted = kind == MiningImpactKind.NodeBreak
	local safeNormal = getSafeNormal(normal)
	EffectPool.play(
		if depleted then profile.DEPLETE_EFFECT_NAME else profile.BREAK_EFFECT_NAME,
		surfaceCFrame(
			position + safeNormal * FEEDBACK.EFFECT_SURFACE_OFFSET_STUDS,
			if depleted then Vector3.yAxis else safeNormal
		),
		{ tint = color }
	)
end

local function playHaptic(position: Vector3)
	if localPlayer:GetAttribute("MiningHapticsEnabled") == false then
		return
	end
	hapticEffect.Position = position
	hapticEffect.Radius = PRESENTATION.HAPTIC_RADIUS_STUDS
	pcall(function()
		hapticEffect:Play()
	end)
end

local function getObserverPosition(): Vector3?
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root.Position
	end
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

local function publishResourceDiscovery(oreType: string): ()
	if oreType == "" or discoveredResourceTypes[oreType] then
		return
	end
	local definition = GameConfig.MAP_GENERATION.RESOURCES.DEFINITIONS[oreType]
	if definition == nil then
		return
	end
	discoveredResourceTypes[oreType] = true
	HUDNotificationSources.Publish(HUDNotificationSources.Discovery(oreType))
	localPlayer:SetAttribute(GameConfig.CRAFTING.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. oreType, true)
	local discovery = GameConfig.MAP_GENERATION.DISCOVERY
	localPlayer:SetAttribute(discovery.PLAYER_NOTICE_ATTRIBUTE, `{discovery.TITLE_PREFIX}{string.upper(oreType)}`)
	local revision = localPlayer:GetAttribute(discovery.PLAYER_NOTICE_REVISION_ATTRIBUTE)
	localPlayer:SetAttribute(
		discovery.PLAYER_NOTICE_REVISION_ATTRIBUTE,
		if type(revision) == "number" then revision + 1 else 1
	)
end

local function onMiningFeedback(data: MiningFeedbackData)
	local predicted = pendingPredictions[data.sequence] == true
	pendingPredictions[data.sequence] = nil
	if not data.accepted then
		presentationFolder:SetAttribute("LastRejectReason", data.reason)
		HelmetVisorHUDController.PulseMiningRejected()
		return
	end

	presentationFolder:SetAttribute("LastRejectReason", Network.MiningRejectReason.None)
	publishResourceDiscovery(data.oreType)
	local strong = isBreakKind(data.kind)
	local color = getImpactColor(data.kind, data.oreType)
	local impactProfile = getImpactProfile(data.oreType)
	pulseImpactHighlight(data.target, color)
	HelmetVisorHUDController.PulseMiningConfirmed(strong)
	if predicted and not strong then
		return
	end

	-- A predicted strike already played its contact; a confirmed break layers the break.
	if emitBurst(data.position, data.normal, color, impactProfile, strong, not predicted) then
		playImpactSound(data.kind, impactProfile, data.position)
		if strong then
			playBreakEffect(data.kind, impactProfile, data.position, data.normal, color)
		end
	end
	CameraModeController.AddMiningImpact(if strong then PRESENTATION.CAMERA_BREAK_STRENGTH else 1)
	playHaptic(data.position)
end

local function onMiningImpact(data: MiningImpactData)
	local observerPosition = getObserverPosition()
	if
		observerPosition == nil
		or (data.position - observerPosition).Magnitude > PRESENTATION.OBSERVER_MAX_DISTANCE_STUDS
	then
		return
	end

	local strong = isBreakKind(data.kind)
	local color = getImpactColor(data.kind, data.oreType)
	local impactProfile = getImpactProfile(data.oreType)
	local emitted = emitBurst(data.position, data.normal, color, impactProfile, strong, true)
	pulseImpactHighlight(data.target, color)
	if emitted then
		playImpactSound(data.kind, impactProfile, data.position)
		if strong then
			playBreakEffect(data.kind, impactProfile, data.position, data.normal, color)
		end
	end
end

local function notifyTargetChanged(): ()
	for _, listener in targetListeners do
		listener()
	end
end

-- The ore node under a pickaxe's crosshair, or nil.
function MiningPresentationController.GetTarget(): Instance?
	return currentTarget
end

-- Calls `listener` with no arguments whenever GetTarget changes.
function MiningPresentationController.OnTargetChanged(listener: () -> ()): ()
	table.insert(targetListeners, listener)
end

function MiningPresentationController.SetTarget(target: Instance?)
	local validTarget = target ~= nil and target:IsDescendantOf(Workspace)
	local nextTarget = if validTarget then target else nil
	if currentTarget == nextTarget then
		return
	end
	currentTarget = nextTarget
	if initialized then
		targetHighlight.Adornee = nextTarget
		targetHighlight.Enabled = nextTarget ~= nil
		HelmetVisorHUDController.SetMiningTargetReady(nextTarget ~= nil)
	end
	-- Last, so a failing listener can't leave the highlight on the old target.
	notifyTargetChanged()
end

-- InteractionController calls this only on a full miss (strikes play their contact
-- instead), so each swing sounds once: the cue on the swinger, or an authored take
-- while the cue has no upload, never both.
function MiningPresentationController.PlaySwing()
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") and SoundCues.has(PRESENTATION.SWING_CUE_NAME) then
		SoundCues.playAt(PRESENTATION.SWING_CUE_NAME, root)
		return
	end
	local name = chooseSoundName(PRESENTATION.SWING_SOUND_NAMES)
	if name then
		playAuthored(name, nil, 1, 1)
	end
end

function MiningPresentationController.PlayPredictedImpact(
	sequence: number,
	target: Instance,
	position: Vector3,
	normal: Vector3
)
	if not initialized then
		return
	end
	pendingPredictions[sequence] = true
	task.delay(PRESENTATION.PREDICTION_TIMEOUT_SECONDS, function()
		pendingPredictions[sequence] = nil
	end)

	local oreTypeAttribute = target:GetAttribute("OreType")
	local oreType = if type(oreTypeAttribute) == "string" then oreTypeAttribute else ""
	local kind = MiningImpactKind.NodeHit
	local color = getImpactColor(kind, oreType)
	local impactProfile = getImpactProfile(oreType)
	local emitted = emitBurst(position, normal, color, impactProfile, false, true)
	pulseImpactHighlight(target, color)
	HelmetVisorHUDController.PulseMiningPredicted()
	CameraModeController.AddMiningImpact(1)
	playHaptic(position)
	if emitted then
		playImpactSound(kind, impactProfile, position)
	end
end

function MiningPresentationController.Clear()
	local hadTarget = currentTarget ~= nil
	currentTarget = nil
	table.clear(pendingPredictions)
	if initialized then
		targetHighlight.Adornee = nil
		targetHighlight.Enabled = false
		HelmetVisorHUDController.SetMiningTargetReady(false)
	end
	if hadTarget then
		notifyTargetChanged()
	end
end

function MiningPresentationController.Init()
	validateConfig()
	hitAttachmentTemplate = resolveHitAttachmentTemplate()
	local existing = Workspace:FindFirstChild("LocalMiningPresentation")
	if existing and existing:GetAttribute("ClientMiningPresentation") == true then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "LocalMiningPresentation"
	folder:SetAttribute("ClientMiningPresentation", true)
	folder.Parent = Workspace
	presentationFolder = folder

	targetHighlight = Instance.new("Highlight")
	targetHighlight.Name = "MiningTarget"
	targetHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
	targetHighlight.FillColor = PRESENTATION.TARGET_COLOR
	targetHighlight.OutlineColor = PRESENTATION.TARGET_COLOR
	targetHighlight.FillTransparency = PRESENTATION.TARGET_FILL_TRANSPARENCY
	targetHighlight.OutlineTransparency = PRESENTATION.TARGET_OUTLINE_TRANSPARENCY
	targetHighlight.Enabled = false
	targetHighlight.Parent = folder

	for index = 1, PRESENTATION.EFFECT_POOL_SIZE do
		table.insert(effectSlots, createEffectSlot(index))
	end
	for index = 1, PRESENTATION.IMPACT_HIGHLIGHT_POOL_SIZE do
		local highlight = Instance.new("Highlight")
		highlight.Name = `ImpactHighlight{index}`
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Enabled = false
		highlight.Parent = folder
		table.insert(highlightSlots, {
			highlight = highlight,
			tween = nil,
			revision = 0,
		})
	end

	hapticEffect = Instance.new("HapticEffect")
	hapticEffect.Name = "MiningCollision"
	hapticEffect.Type = Enum.HapticEffectType.GameplayCollision
	hapticEffect.Looped = false
	hapticEffect.Radius = PRESENTATION.HAPTIC_RADIUS_STUDS
	hapticEffect.Parent = folder
	initialized = true
	targetHighlight.Adornee = currentTarget
	targetHighlight.Enabled = currentTarget ~= nil
	HelmetVisorHUDController.SetMiningTargetReady(currentTarget ~= nil)

	local breakEffects: { string } = {}
	for _, profile in IMPACT_FAMILIES do
		for _, effectName in { profile.BREAK_EFFECT_NAME, profile.DEPLETE_EFFECT_NAME } do
			if not table.find(breakEffects, effectName) then
				table.insert(breakEffects, effectName)
			end
		end
	end
	EffectPool.warm(breakEffects)

	Packets.MiningFeedback.listen(onMiningFeedback)
	Packets.MiningImpact.listen(onMiningImpact)
	task.spawn(function()
		local sounds: { Instance } = {}
		local seenSounds: { [Sound]: boolean } = {}
		local function addSound(sound: Sound)
			if not seenSounds[sound] then
				seenSounds[sound] = true
				table.insert(sounds, sound)
			end
		end

		local soundFolder = SoundService:FindFirstChild(PRESENTATION.SOUND_FOLDER_NAME)
		if soundFolder then
			for _, descendant in soundFolder:GetDescendants() do
				if descendant:IsA("Sound") then
					addSound(descendant)
				end
			end
		end
		local defaultHitSound = getSoundTemplate(PRESENTATION.DEFAULT_HIT_SOUND_NAME)
		if defaultHitSound then
			addSound(defaultHitSound)
		end
		if #sounds > 0 then
			pcall(function()
				ContentProvider:PreloadAsync(sounds)
			end)
		end
	end)
	localPlayer.CharacterAdded:Connect(function()
		MiningPresentationController.Clear()
	end)
	localPlayer.CharacterRemoving:Connect(function()
		MiningPresentationController.Clear()
	end)
end

return MiningPresentationController
