--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)

type WeaponDefinition = RangedWeaponCatalog.WeaponDefinition

type EffectSlot = {
	flash: Part,
	light: PointLight,
	tracer: Part,
	busyUntil: number,
	revision: number,
}

local CONFIG = GameConfig.RANGED_WEAPONS.PRESENTATION
local localPlayer = Players.LocalPlayer
local HIDDEN_CFRAME = CFrame.new(0, -10000, 0)

local RangedShotPresentation = {}

local slots: { EffectSlot } = {}
local nextSlot = 1
local presentationFolder: Folder? = nil
local hapticEffect: HapticEffect? = nil
local warned: { [string]: boolean } = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function warnOnce(key: string, message: string)
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[RangedShotPresentation] {message}`)
end

local function validateConfig()
	if
		type(CONFIG.LOCAL_FOLDER_NAME) ~= "string"
		or CONFIG.LOCAL_FOLDER_NAME == ""
		or type(CONFIG.OWNED_ATTRIBUTE_NAME) ~= "string"
		or CONFIG.OWNED_ATTRIBUTE_NAME == ""
		or not isFiniteNumber(CONFIG.POOL_SIZE)
		or CONFIG.POOL_SIZE < 1
		or CONFIG.POOL_SIZE % 1 ~= 0
		or not isFiniteNumber(CONFIG.VISIBLE_SECONDS)
		or CONFIG.VISIBLE_SECONDS <= 0
		or not isFiniteNumber(CONFIG.MUZZLE_FLASH_SIZE_STUDS)
		or CONFIG.MUZZLE_FLASH_SIZE_STUDS <= 0
		or not isFiniteNumber(CONFIG.MUZZLE_LIGHT_RANGE_STUDS)
		or CONFIG.MUZZLE_LIGHT_RANGE_STUDS <= 0
		or not isFiniteNumber(CONFIG.MUZZLE_LIGHT_BRIGHTNESS)
		or CONFIG.MUZZLE_LIGHT_BRIGHTNESS <= 0
		or not isFiniteNumber(CONFIG.TRACER_LENGTH_STUDS)
		or CONFIG.TRACER_LENGTH_STUDS <= 0
		or not isFiniteNumber(CONFIG.TRACER_THICKNESS_STUDS)
		or CONFIG.TRACER_THICKNESS_STUDS <= 0
		or not isFiniteNumber(CONFIG.TRACER_TRANSPARENCY)
		or CONFIG.TRACER_TRANSPARENCY < 0
		or CONFIG.TRACER_TRANSPARENCY > 1
		or not isFiniteNumber(CONFIG.FIRE_CAMERA_KICK_STRENGTH)
		or CONFIG.FIRE_CAMERA_KICK_STRENGTH <= 0
		or not isFiniteNumber(CONFIG.HIT_CAMERA_IMPACT_STRENGTH)
		or CONFIG.HIT_CAMERA_IMPACT_STRENGTH < CONFIG.FIRE_CAMERA_KICK_STRENGTH
		or not isFiniteNumber(CONFIG.KILL_CAMERA_IMPACT_STRENGTH)
		or CONFIG.KILL_CAMERA_IMPACT_STRENGTH < CONFIG.HIT_CAMERA_IMPACT_STRENGTH
		or not isFiniteNumber(CONFIG.CAMERA_TOUCH_MULTIPLIER)
		or CONFIG.CAMERA_TOUCH_MULTIPLIER <= 0
		or CONFIG.CAMERA_TOUCH_MULTIPLIER > 1
		or not isFiniteNumber(CONFIG.HAPTIC_RADIUS_STUDS)
		or CONFIG.HAPTIC_RADIUS_STUDS <= 0
	then
		error("[RangedShotPresentation] Ranged presentation configuration is invalid", 2)
	end
end

local function normalizePart(part: Part)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.CFrame = HIDDEN_CFRAME
	part.Transparency = 1
end

local function createSlot(parent: Folder, index: number): EffectSlot
	local slotFolder = Instance.new("Folder")
	slotFolder.Name = `Shot{index}`
	slotFolder.Parent = parent

	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Size = Vector3.one * CONFIG.MUZZLE_FLASH_SIZE_STUDS
	normalizePart(flash)
	flash.Parent = slotFolder

	local light = Instance.new("PointLight")
	light.Name = "MuzzleLight"
	light.Brightness = CONFIG.MUZZLE_LIGHT_BRIGHTNESS
	light.Range = CONFIG.MUZZLE_LIGHT_RANGE_STUDS
	light.Enabled = false
	GraphicsQuality.SuppressInPerformanceMode(light)
	light.Parent = flash

	local tracer = Instance.new("Part")
	tracer.Name = "MuzzleStreak"
	tracer.Material = Enum.Material.Neon
	normalizePart(tracer)
	tracer.Parent = slotFolder

	return {
		flash = flash,
		light = light,
		tracer = tracer,
		busyUntil = -math.huge,
		revision = 0,
	}
end

local function acquireSlot(): EffectSlot?
	local now = os.clock()
	for offset = 0, #slots - 1 do
		local index = (nextSlot + offset - 1) % #slots + 1
		local slot = slots[index]
		if slot.busyUntil <= now then
			nextSlot = index % #slots + 1
			slot.busyUntil = now + CONFIG.VISIBLE_SECONDS
			return slot
		end
	end
	return nil
end

local function findMuzzlePosition(tool: Tool?): Vector3?
	if tool == nil then
		warnOnce("MissingTool", "Equipped EnergyRifle Tool is unavailable; local muzzle presentation skipped")
		return nil
	end
	local muzzle: Attachment? = nil
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("Attachment") and descendant.Name == GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME then
			if muzzle ~= nil then
				warnOnce("DuplicateMuzzle", `{tool:GetFullName()} has more than one Muzzle attachment`)
				return nil
			end
			muzzle = descendant
		end
	end
	if muzzle == nil then
		warnOnce("MissingMuzzle", `{tool:GetFullName()} has no Muzzle attachment`)
		return nil
	end

	local parent = muzzle.Parent
	if parent and (parent:IsA("BasePart") or parent:IsA("Bone")) then
		return muzzle.WorldPosition
	elseif parent == tool then
		local handle = tool:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return (handle.CFrame * muzzle.CFrame).Position
		end
	end
	warnOnce("InvalidMuzzle", `{muzzle:GetFullName()} is not parented to a usable Tool part`)
	return nil
end

local function hideSlot(slot: EffectSlot, revision: number)
	if slot.revision ~= revision then
		return
	end
	slot.flash.Transparency = 1
	slot.flash.CFrame = HIDDEN_CFRAME
	GraphicsQuality.SetEnabled(slot.light, false)
	slot.tracer.Transparency = 1
	slot.tracer.CFrame = HIDDEN_CFRAME
end

function RangedShotPresentation.PlayShot(tool: Tool?, definition: WeaponDefinition, aimPosition: Vector3)
	local folder = presentationFolder
	if folder == nil or not isFiniteVector3(aimPosition) then
		return
	end
	local muzzlePosition = findMuzzlePosition(tool)
	if muzzlePosition == nil or not isFiniteVector3(muzzlePosition) then
		return
	end
	local offset = aimPosition - muzzlePosition
	local distance = offset.Magnitude
	if not isFiniteNumber(distance) or distance <= 1e-4 then
		return
	end
	local slot = acquireSlot()
	if slot == nil then
		folder:SetAttribute("DroppedCount", (folder:GetAttribute("DroppedCount") or 0) + 1)
		return
	end

	local direction = offset / distance
	local tracerLength = math.min(distance, CONFIG.TRACER_LENGTH_STUDS)
	slot.revision += 1
	local revision = slot.revision
	slot.flash.Color = definition.projectileColor
	slot.flash.CFrame = CFrame.new(muzzlePosition)
	slot.flash.Transparency = 0
	slot.light.Color = definition.projectileColor
	GraphicsQuality.SetEnabled(slot.light, true)
	slot.tracer.Color = definition.projectileColor
	slot.tracer.Size = Vector3.new(CONFIG.TRACER_THICKNESS_STUDS, CONFIG.TRACER_THICKNESS_STUDS, tracerLength)
	local tracerCenter = muzzlePosition + direction * (tracerLength / 2)
	slot.tracer.CFrame = CFrame.lookAt(tracerCenter, tracerCenter + direction)
	slot.tracer.Transparency = CONFIG.TRACER_TRANSPARENCY
	task.delay(CONFIG.VISIBLE_SECONDS, hideSlot, slot, revision)

	folder:SetAttribute("PlayedCount", (folder:GetAttribute("PlayedCount") or 0) + 1)
	folder:SetAttribute("LastMuzzlePosition", muzzlePosition)
	folder:SetAttribute("LastAimPosition", aimPosition)
end

function RangedShotPresentation.PlayHitHaptic()
	local effect = hapticEffect
	if effect == nil then
		return
	end
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local camera = Workspace.CurrentCamera
	if root and root:IsA("BasePart") then
		effect.Position = root.Position
	elseif camera then
		effect.Position = camera.CFrame.Position
	else
		return
	end
	effect.Radius = CONFIG.HAPTIC_RADIUS_STUDS
	pcall(function()
		effect:Play()
	end)
end

function RangedShotPresentation.Init()
	validateConfig()
	local existing = Workspace:FindFirstChild(CONFIG.LOCAL_FOLDER_NAME)
	if existing and existing:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.LOCAL_FOLDER_NAME
	folder:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	folder:SetAttribute("PlayedCount", 0)
	folder:SetAttribute("DroppedCount", 0)
	folder.Parent = Workspace
	presentationFolder = folder

	for index = 1, CONFIG.POOL_SIZE do
		table.insert(slots, createSlot(folder, index))
	end

	local effect = Instance.new("HapticEffect")
	effect.Name = "RangedHit"
	effect.Type = Enum.HapticEffectType.GameplayCollision
	effect.Looped = false
	effect.Radius = CONFIG.HAPTIC_RADIUS_STUDS
	effect.Parent = Workspace
	hapticEffect = effect

	localPlayer.CharacterRemoving:Connect(function()
		for _, slot in slots do
			slot.revision += 1
			hideSlot(slot, slot.revision)
		end
	end)
end

return table.freeze(RangedShotPresentation)
