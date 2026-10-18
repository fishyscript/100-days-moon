--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local ParticleBurstRules = require(ReplicatedStorage.Shared.Modules.ParticleBurstRules)

type FuelBurstData = {
	position: Vector3,
}

type Emission = {
	emitter: ParticleEmitter,
	count: number,
}

local VFX_CONFIG = GameConfig.GENERATOR.PRESENTATION.FUEL_ACCEPT_VFX
local AUDIO_CONFIG = GameConfig.GENERATOR.PRESENTATION.FUEL_ACCEPT_AUDIO
local Packets = Network.Packets

local GeneratorFuelVfxController = {
	Priority = 34,
}

local template: Attachment? = nil
local audioTemplate: Sound? = nil
local presentationFolder: Folder? = nil

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function validateVfxConfig(): boolean
	local valid = type(VFX_CONFIG) == "table"
		and type(VFX_CONFIG.ASSETS_FOLDER_NAME) == "string"
		and VFX_CONFIG.ASSETS_FOLDER_NAME ~= ""
		and type(VFX_CONFIG.VFX_FOLDER_NAME) == "string"
		and VFX_CONFIG.VFX_FOLDER_NAME ~= ""
		and type(VFX_CONFIG.ATTACHMENT_NAME) == "string"
		and VFX_CONFIG.ATTACHMENT_NAME ~= ""
		and type(VFX_CONFIG.RUNTIME_FOLDER_NAME) == "string"
		and VFX_CONFIG.RUNTIME_FOLDER_NAME ~= ""
		and type(VFX_CONFIG.RUNTIME_PART_NAME) == "string"
		and VFX_CONFIG.RUNTIME_PART_NAME ~= ""
		and isFiniteNumber(VFX_CONFIG.ANCHOR_SIZE_STUDS)
		and VFX_CONFIG.ANCHOR_SIZE_STUDS > 0
		and isFiniteNumber(VFX_CONFIG.MAX_EMIT_COUNT_PER_EMITTER)
		and VFX_CONFIG.MAX_EMIT_COUNT_PER_EMITTER >= 1
		and VFX_CONFIG.MAX_EMIT_COUNT_PER_EMITTER % 1 == 0
		and isFiniteNumber(VFX_CONFIG.MAX_PARTICLE_LIFETIME_SECONDS)
		and VFX_CONFIG.MAX_PARTICLE_LIFETIME_SECONDS > 0
		and isFiniteNumber(VFX_CONFIG.CLEANUP_PADDING_SECONDS)
		and VFX_CONFIG.CLEANUP_PADDING_SECONDS >= 0
	if not valid then
		warn("[GeneratorFuelVfxController] Fuel burst configuration is invalid; presentation disabled")
	end
	return valid
end

local function validateAudioConfig(): boolean
	local valid = type(AUDIO_CONFIG) == "table"
		and type(AUDIO_CONFIG.FOLDER_NAME) == "string"
		and AUDIO_CONFIG.FOLDER_NAME ~= ""
		and type(AUDIO_CONFIG.SOUND_NAME) == "string"
		and AUDIO_CONFIG.SOUND_NAME ~= ""
		and isFiniteNumber(AUDIO_CONFIG.CLEANUP_SECONDS)
		and AUDIO_CONFIG.CLEANUP_SECONDS > 0
	if not valid then
		warn("[GeneratorFuelVfxController] Fuel acceptance audio configuration is invalid; audio disabled")
	end
	return valid
end

local function collectEmissions(
	root: Attachment,
	disableEmitters: boolean,
	warnOnInvalid: boolean
): ({ Emission }, number)
	local emissions: { Emission } = {}
	local maximumDuration = 0
	for _, descendant in root:GetDescendants() do
		if not descendant:IsA("ParticleEmitter") then
			continue
		end
		if disableEmitters then
			descendant.Enabled = false
		end

		local count = ParticleBurstRules.ResolveEmitCount(descendant.Rate, VFX_CONFIG.MAX_EMIT_COUNT_PER_EMITTER)
		if count <= 0 then
			continue
		end
		local lifetime = descendant.Lifetime.Max
		local timeScale = descendant.TimeScale
		local effectiveDuration = lifetime / timeScale
		if
			not isFiniteNumber(lifetime)
			or lifetime <= 0
			or lifetime > VFX_CONFIG.MAX_PARTICLE_LIFETIME_SECONDS
			or not isFiniteNumber(timeScale)
			or timeScale <= 0
			or not isFiniteNumber(effectiveDuration)
		then
			if warnOnInvalid then
				warn(
					`[GeneratorFuelVfxController] Ignoring {descendant:GetFullName()}; positive-Rate emitters require Lifetime.Max within (0, {VFX_CONFIG.MAX_PARTICLE_LIFETIME_SECONDS}] and TimeScale > 0`
				)
			end
			continue
		end

		table.insert(emissions, {
			emitter = descendant,
			count = count,
		})
		maximumDuration = math.max(maximumDuration, effectiveDuration)
	end
	return emissions, maximumDuration
end

local function resolveTemplate(): Attachment?
	local assets = ReplicatedStorage.Shared:FindFirstChild(VFX_CONFIG.ASSETS_FOLDER_NAME)
	local vfx = if assets then assets:FindFirstChild(VFX_CONFIG.VFX_FOLDER_NAME) else nil
	local candidate = if vfx then vfx:FindFirstChild(VFX_CONFIG.ATTACHMENT_NAME) else nil
	if candidate == nil or not candidate:IsA("Attachment") or not candidate.Archivable then
		warn(
			`[GeneratorFuelVfxController] Missing optional Archivable Attachment ReplicatedStorage.Shared.{VFX_CONFIG.ASSETS_FOLDER_NAME}.{VFX_CONFIG.VFX_FOLDER_NAME}.{VFX_CONFIG.ATTACHMENT_NAME}; fuel bursts disabled`
		)
		return nil
	end
	for _, descendant in candidate:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			warn(`[GeneratorFuelVfxController] {candidate:GetFullName()} must be script-free; fuel bursts disabled`)
			return nil
		end
	end
	local emissions = collectEmissions(candidate, false, true)
	if #emissions == 0 then
		warn(`[GeneratorFuelVfxController] {candidate:GetFullName()} has no valid positive-Rate ParticleEmitters`)
		return nil
	end
	return candidate
end

local function resolveAudioTemplate(): Sound?
	local folder = SoundService:FindFirstChild(AUDIO_CONFIG.FOLDER_NAME)
	local candidate = if folder ~= nil then folder:FindFirstChild(AUDIO_CONFIG.SOUND_NAME) else nil
	if candidate == nil or not candidate:IsA("Sound") or not candidate.Archivable or candidate.SoundId == "" then
		warn(
			`[GeneratorFuelVfxController] Missing playable Archivable Sound SoundService.{AUDIO_CONFIG.FOLDER_NAME}.{AUDIO_CONFIG.SOUND_NAME}; fuel acceptance audio disabled`
		)
		return nil
	end
	return candidate
end

local function createPresentationFolder(): Folder
	local folder = Instance.new("Folder")
	folder.Name = VFX_CONFIG.RUNTIME_FOLDER_NAME
	folder:SetAttribute("ClientGeneratorFuelBursts", true)
	folder.Parent = Workspace
	return folder
end

local function emitBurst(data: FuelBurstData)
	local currentTemplate = template
	local currentAudioTemplate = audioTemplate
	local folder = presentationFolder
	if
		folder == nil
		or folder.Parent == nil
		or (currentTemplate == nil and currentAudioTemplate == nil)
		or not isFiniteVector3(data.position)
	then
		return
	end

	local succeeded, message = xpcall(function()
		local anchor = Instance.new("Part")
		anchor.Name = VFX_CONFIG.RUNTIME_PART_NAME
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one * VFX_CONFIG.ANCHOR_SIZE_STUDS
		anchor.CFrame = CFrame.new(data.position)

		local emissions: { Emission } = {}
		local maximumDuration = 0
		if currentTemplate ~= nil then
			local attachment = currentTemplate:Clone()
			attachment.Position = Vector3.zero
			emissions, maximumDuration = collectEmissions(attachment, true, false)
			if #emissions > 0 then
				attachment.Parent = anchor
			else
				attachment:Destroy()
			end
		end

		local fuelSound: Sound? = nil
		if currentAudioTemplate ~= nil then
			fuelSound = currentAudioTemplate:Clone()
			fuelSound.Parent = anchor
		end
		if #emissions == 0 and fuelSound == nil then
			anchor:Destroy()
			return
		end
		anchor.Parent = folder

		task.spawn(function()
			RunService.Heartbeat:Wait()
			if anchor.Parent == nil then
				return
			end
			for _, emission in emissions do
				emission.emitter:Emit(GraphicsQuality.ScaleParticleCount(emission.count))
			end
			if fuelSound ~= nil then
				fuelSound:Play()
			end
			local particleCleanupSeconds = if #emissions > 0
				then maximumDuration + VFX_CONFIG.CLEANUP_PADDING_SECONDS
				else 0
			local audioCleanupSeconds = if fuelSound ~= nil then AUDIO_CONFIG.CLEANUP_SECONDS else 0
			Debris:AddItem(anchor, math.max(particleCleanupSeconds, audioCleanupSeconds))
		end)
	end, debug.traceback)
	if not succeeded then
		warn(`[GeneratorFuelVfxController] Could not render fuel burst:\n{message}`)
	end
end

function GeneratorFuelVfxController.Init()
	Packets.GeneratorFuelBurst.listen(emitBurst)
	Packets.GeneratorFuelRejected.listen(function(data: { reason: number })
		if data.reason ~= Network.GeneratorFuelRejectionReason.NearbyAliens then
			return
		end
		local player = Players.LocalPlayer
		local attribute = GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_REVISION_ATTRIBUTE
		local revision = player:GetAttribute(attribute)
		player:SetAttribute(attribute, if type(revision) == "number" then revision + 1 else 1)
	end)
	if validateVfxConfig() then
		template = resolveTemplate()
	end
	if validateAudioConfig() then
		audioTemplate = resolveAudioTemplate()
		if audioTemplate ~= nil then
			local soundToPreload = audioTemplate
			task.spawn(function()
				local loaded, message = pcall(function()
					ContentProvider:PreloadAsync({ soundToPreload })
				end)
				if not loaded then
					warn(`[GeneratorFuelVfxController] Fuel acceptance audio preload failed: {message}`)
				end
			end)
		end
	end
	if template ~= nil or audioTemplate ~= nil then
		presentationFolder = createPresentationFolder()
	end
end

return GeneratorFuelVfxController
