--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CombatFeedbackConfig = require(ReplicatedStorage.Shared.Config.CombatFeedbackConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
-- Shared pooled templates; the local EffectPool type below is this file's explosion pool.
local PooledEffects = require(ReplicatedStorage.Shared.Modules.EffectPool)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)

type AuthoredEmission = {
	emitter: ParticleEmitter,
	emitCount: number,
}

type EmissionGroup = {
	delaySeconds: number,
	emissions: { AuthoredEmission },
}

type EffectSlot = {
	part: Part,
	emissionGroups: { EmissionGroup },
	busyUntil: number,
	revision: number,
}

type EffectPool = {
	slots: { EffectSlot },
	nextSlot: number,
	durationSeconds: number,
}

type ExplosionData = {
	weaponId: string,
	position: Vector3,
	normal: Vector3,
}

local CONFIG = GameConfig.RANGED_WEAPONS.EXPLOSION_VFX
local SHIELD = CombatFeedbackConfig.SHIELD
local GAME_MAP_NAME = GameConfig.RAIDS.GAME_MAP_NAME
local Packets = Network.Packets
local localPlayer = Players.LocalPlayer
local VECTOR_EPSILON = 1e-4

local RangedExplosionController = {
	Priority = 33,
}

local effectPools: { [string]: EffectPool } = {}
local templatesToPreload: { Instance } = {}
local presentationFolder: Folder? = nil
local ready = false

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function incrementCount(folder: Folder, name: string)
	local count = folder:GetAttribute(name)
	folder:SetAttribute(name, (if type(count) == "number" then count else 0) + 1)
end

local function validateConfig()
	if
		type(CONFIG.ASSETS_FOLDER_NAME) ~= "string"
		or CONFIG.ASSETS_FOLDER_NAME == ""
		or type(CONFIG.VFX_FOLDER_NAME) ~= "string"
		or CONFIG.VFX_FOLDER_NAME == ""
		or type(CONFIG.LOCAL_FOLDER_NAME) ~= "string"
		or CONFIG.LOCAL_FOLDER_NAME == ""
		or type(CONFIG.EMIT_COUNT_ATTRIBUTE_NAME) ~= "string"
		or CONFIG.EMIT_COUNT_ATTRIBUTE_NAME == ""
		or type(CONFIG.EMIT_DELAY_ATTRIBUTE_NAME) ~= "string"
		or CONFIG.EMIT_DELAY_ATTRIBUTE_NAME == ""
		or not isFiniteNumber(CONFIG.POOL_SIZE_PER_EFFECT)
		or CONFIG.POOL_SIZE_PER_EFFECT < 1
		or CONFIG.POOL_SIZE_PER_EFFECT % 1 ~= 0
		or not isFiniteNumber(CONFIG.OBSERVER_MAX_DISTANCE_STUDS)
		or CONFIG.OBSERVER_MAX_DISTANCE_STUDS <= 0
		or not isFiniteNumber(CONFIG.SURFACE_OFFSET_STUDS)
		or CONFIG.SURFACE_OFFSET_STUDS < 0
		or not isFiniteNumber(CONFIG.SLOT_BUSY_PADDING_SECONDS)
		or CONFIG.SLOT_BUSY_PADDING_SECONDS < 0
		or not isFiniteNumber(CONFIG.MAX_EMIT_COUNT_PER_EMITTER)
		or CONFIG.MAX_EMIT_COUNT_PER_EMITTER < 1
		or CONFIG.MAX_EMIT_COUNT_PER_EMITTER % 1 ~= 0
		or not isFiniteNumber(CONFIG.MAX_EMIT_DELAY_SECONDS)
		or CONFIG.MAX_EMIT_DELAY_SECONDS < 0
		or not isFiniteNumber(CONFIG.MAX_PARTICLE_LIFETIME_SECONDS)
		or CONFIG.MAX_PARTICLE_LIFETIME_SECONDS <= 0
	then
		error("[RangedExplosionController] Explosion VFX configuration is invalid", 2)
	end
end

local function resolveEffectTemplate(effectName: string): Part
	local assets = ReplicatedStorage.Shared:FindFirstChild(CONFIG.ASSETS_FOLDER_NAME)
	local vfx = if assets then assets:FindFirstChild(CONFIG.VFX_FOLDER_NAME) else nil
	local template = if vfx then vfx:FindFirstChild(effectName) else nil
	if template == nil or not template:IsA("Part") or not template.Archivable then
		error(
			`[RangedExplosionController] Missing Archivable Part ReplicatedStorage.Shared.{CONFIG.ASSETS_FOLDER_NAME}.{CONFIG.VFX_FOLDER_NAME}.{effectName}`,
			2
		)
	end
	return template
end

local function collectEmissionGroups(root: Instance, disableEmitters: boolean): ({ EmissionGroup }, number)
	local emissionsByDelay: { [number]: { AuthoredEmission } } = {}
	local maximumDuration = 0
	local activeEmitterCount = 0

	for _, descendant in root:GetDescendants() do
		if not descendant:IsA("ParticleEmitter") then
			continue
		end
		local emitCount = descendant:GetAttribute(CONFIG.EMIT_COUNT_ATTRIBUTE_NAME)
		local emitDelay = descendant:GetAttribute(CONFIG.EMIT_DELAY_ATTRIBUTE_NAME)
		if
			type(emitCount) ~= "number"
			or not isFiniteNumber(emitCount)
			or emitCount < 0
			or emitCount % 1 ~= 0
			or emitCount > CONFIG.MAX_EMIT_COUNT_PER_EMITTER
		then
			error(
				`[RangedExplosionController] {descendant:GetFullName()} needs a non-negative integer {CONFIG.EMIT_COUNT_ATTRIBUTE_NAME} no greater than {CONFIG.MAX_EMIT_COUNT_PER_EMITTER}`,
				2
			)
		end
		if
			type(emitDelay) ~= "number"
			or not isFiniteNumber(emitDelay)
			or emitDelay < 0
			or emitDelay > CONFIG.MAX_EMIT_DELAY_SECONDS
		then
			error(
				`[RangedExplosionController] {descendant:GetFullName()} needs a finite non-negative {CONFIG.EMIT_DELAY_ATTRIBUTE_NAME} no greater than {CONFIG.MAX_EMIT_DELAY_SECONDS}`,
				2
			)
		end
		local lifetime = descendant.Lifetime.Max
		if not isFiniteNumber(lifetime) or lifetime < 0 or lifetime > CONFIG.MAX_PARTICLE_LIFETIME_SECONDS then
			error(
				`[RangedExplosionController] {descendant:GetFullName()} particle lifetime must be between 0 and {CONFIG.MAX_PARTICLE_LIFETIME_SECONDS} seconds`,
				2
			)
		end
		if disableEmitters then
			descendant.Enabled = false
		end
		if emitCount > 0 then
			activeEmitterCount += 1
			local emissions = emissionsByDelay[emitDelay]
			if emissions == nil then
				emissions = {}
				emissionsByDelay[emitDelay] = emissions
			end
			table.insert(emissions, {
				emitter = descendant,
				emitCount = emitCount,
			})
			maximumDuration = math.max(maximumDuration, emitDelay + lifetime)
		end
	end

	if activeEmitterCount == 0 then
		error(`[RangedExplosionController] {root:GetFullName()} has no ParticleEmitter with a positive emit count`, 2)
	end
	local delays: { number } = {}
	for delaySeconds in emissionsByDelay do
		table.insert(delays, delaySeconds)
	end
	table.sort(delays)
	local groups: { EmissionGroup } = {}
	for _, delaySeconds in delays do
		table.insert(groups, {
			delaySeconds = delaySeconds,
			emissions = emissionsByDelay[delaySeconds],
		})
	end
	return groups, maximumDuration
end

local function stripScripts(root: Instance)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end
end

local function normalizeEffectPart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
end

local function createEffectPool(effectName: string, template: Part, parent: Folder): EffectPool
	local _, templateDuration = collectEmissionGroups(template, false)
	local effectFolder = Instance.new("Folder")
	effectFolder.Name = effectName
	effectFolder.Parent = parent

	local slots: { EffectSlot } = {}
	for index = 1, CONFIG.POOL_SIZE_PER_EFFECT do
		local clone = template:Clone()
		clone.Name = `{effectName}{index}`
		stripScripts(clone)
		normalizeEffectPart(clone)
		clone.Transparency = 1
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				normalizeEffectPart(descendant)
			end
		end
		local emissionGroups, cloneDuration = collectEmissionGroups(clone, true)
		if math.abs(cloneDuration - templateDuration) > VECTOR_EPSILON then
			clone:Destroy()
			effectFolder:Destroy()
			error(`[RangedExplosionController] Runtime clone duration changed for {effectName}`, 2)
		end
		clone.CFrame = CFrame.new(0, -10000 - index * 50, 0)
		clone.Parent = effectFolder
		table.insert(slots, {
			part = clone,
			emissionGroups = emissionGroups,
			busyUntil = -math.huge,
			revision = 0,
		})
	end
	return {
		slots = slots,
		nextSlot = 1,
		durationSeconds = templateDuration + CONFIG.SLOT_BUSY_PADDING_SECONDS,
	}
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

-- Bolts share one packet whoever fired them, so a shield hit is read from geometry:
-- a detonation on the active dome's surface with an outward-facing normal.
local function isShieldSurfaceHit(position: Vector3, normal: Vector3): boolean
	local map = Workspace:FindFirstChild(GAME_MAP_NAME)
	local marker = if map then map:FindFirstChild(SHIELD.MARKER_NAME) else nil
	if marker == nil or marker:GetAttribute("IsActive") ~= true then
		return false
	end
	local center = marker:GetAttribute("ShieldCenter")
	local radius = marker:GetAttribute("ShieldRadius")
	if typeof(center) ~= "Vector3" or not isFiniteVector3(center) or type(radius) ~= "number" or radius <= 0 then
		return false
	end
	local offset = position - center
	local distance = offset.Magnitude
	if math.abs(distance - radius) > SHIELD.SURFACE_TOLERANCE_STUDS or distance <= VECTOR_EPSILON then
		return false
	end
	return normal:Dot(offset / distance) >= SHIELD.NORMAL_ALIGNMENT_MIN
end

local function playShieldHit(position: Vector3, normal: Vector3)
	if not isShieldSurfaceHit(position, normal) then
		return
	end
	local surface = position + normal * SHIELD.SURFACE_OFFSET_STUDS
	SoundCues.playAt("shield_hit", surface)
	local frame = CFrame.lookAt(surface, surface + normal)
	PooledEffects.play(SHIELD.EFFECT_NAME, frame)
	if localPlayer:GetAttribute(CombatFeedbackConfig.REDUCED_MOTION_ATTRIBUTE) ~= true then
		PooledEffects.play(SHIELD.FLASH_EFFECT_NAME, frame)
	end
end

local function acquireSlot(pool: EffectPool): EffectSlot?
	local now = os.clock()
	for offset = 0, #pool.slots - 1 do
		local index = (pool.nextSlot + offset - 1) % #pool.slots + 1
		local slot = pool.slots[index]
		if slot.busyUntil <= now then
			pool.nextSlot = index % #pool.slots + 1
			slot.busyUntil = now + pool.durationSeconds
			return slot
		end
	end
	return nil
end

local function emitGroup(slot: EffectSlot, group: EmissionGroup, revision: number)
	if slot.revision ~= revision or slot.part.Parent == nil then
		return
	end
	for _, emission in group.emissions do
		emission.emitter:Emit(GraphicsQuality.ScaleParticleCount(emission.emitCount))
	end
end

local function playExplosion(data: ExplosionData)
	if not ready or not isFiniteVector3(data.position) then
		return
	end
	local definition = RangedWeaponCatalog.Get(data.weaponId)
	if definition == nil then
		return
	end
	local observerPosition = getObserverPosition()
	if observerPosition == nil then
		return
	end
	local observerDistance = (data.position - observerPosition).Magnitude
	if not isFiniteNumber(observerDistance) or observerDistance > CONFIG.OBSERVER_MAX_DISTANCE_STUDS then
		return
	end
	local normalMagnitude = data.normal.Magnitude
	local safeNormal = if isFiniteVector3(data.normal)
			and isFiniteNumber(normalMagnitude)
			and normalMagnitude > VECTOR_EPSILON
		then data.normal / normalMagnitude
		else Vector3.yAxis
	playShieldHit(data.position, safeNormal)
	local pool = effectPools[definition.explosionEffectName]
	if pool == nil then
		return
	end
	local slot = acquireSlot(pool)
	local folder = presentationFolder
	if slot == nil or folder == nil then
		if folder then
			incrementCount(folder, "DroppedCount")
		end
		return
	end

	slot.revision += 1
	local revision = slot.revision
	local position = data.position + safeNormal * CONFIG.SURFACE_OFFSET_STUDS
	slot.part.CFrame = CFrame.lookAt(position, position + safeNormal)
	for _, group in slot.emissionGroups do
		if group.delaySeconds <= 0 then
			emitGroup(slot, group, revision)
		else
			task.delay(group.delaySeconds, emitGroup, slot, group, revision)
		end
	end

	incrementCount(folder, "PlayedCount")
	folder:SetAttribute("LastWeaponId", data.weaponId)
	folder:SetAttribute("LastPosition", data.position)
	folder:SetAttribute("LastNormal", safeNormal)
end

local function initializePools()
	validateConfig()
	local existing = Workspace:FindFirstChild(CONFIG.LOCAL_FOLDER_NAME)
	if existing and existing:GetAttribute("ClientRangedExplosions") == true then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.LOCAL_FOLDER_NAME
	folder:SetAttribute("ClientRangedExplosions", true)
	folder:SetAttribute("PlayedCount", 0)
	folder:SetAttribute("DroppedCount", 0)
	folder.Parent = Workspace
	presentationFolder = folder

	local seenEffects: { [string]: boolean } = {}
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		local effectName = definition.explosionEffectName
		if seenEffects[effectName] then
			continue
		end
		seenEffects[effectName] = true
		local effectFolder: Instance? = nil
		local succeeded, result = xpcall(function(): EffectPool
			local template = resolveEffectTemplate(effectName)
			table.insert(templatesToPreload, template)
			return createEffectPool(effectName, template, folder)
		end, debug.traceback)
		if succeeded then
			effectPools[effectName] = result :: EffectPool
		else
			effectFolder = folder:FindFirstChild(effectName)
			if effectFolder then
				effectFolder:Destroy()
			end
			warn(`[RangedExplosionController] Disabled effect {effectName}:\n{result}`)
		end
	end
	ready = true

	if #templatesToPreload > 0 then
		local succeeded, message = pcall(function()
			ContentProvider:PreloadAsync(templatesToPreload)
		end)
		if not succeeded then
			warn(`[RangedExplosionController] Could not preload explosion assets: {message}`)
		end
	end
end

function RangedExplosionController.Init()
	Packets.RangedExplosion.listen(playExplosion)
end

function RangedExplosionController.Start()
	PooledEffects.warm({ SHIELD.EFFECT_NAME, SHIELD.FLASH_EFFECT_NAME })
	local failure: string? = nil
	local succeeded = xpcall(initializePools, function(message: unknown): ()
		failure = debug.traceback(tostring(message), 2)
	end)
	if not succeeded then
		warn(`[RangedExplosionController] Explosion presentation disabled:\n{failure}`)
	end
end

return RangedExplosionController
