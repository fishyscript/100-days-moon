--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type GeneratorLevelConfig = {
	fuelRequirement: number,
	drainPercentPerSecond: number,
}

type ToggleableEffect = ParticleEmitter | Beam | Trail | Light

type EffectState = {
	effect: ToggleableEffect,
	enabled: boolean,
}

local ShieldGenerator = {
	Priority = 40,
}

local LEVEL_CONFIGS: { [number]: GeneratorLevelConfig } = GameConfig.GENERATOR.LEVELS :: any
local STARTING_LEVEL = GameConfig.GENERATOR.STARTING_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local MIN_FUEL_PERCENT = 0
local MAX_FUEL_PERCENT = GameConfig.GENERATOR.MAX_FUEL_PERCENT
local DRAIN_INTERVAL_SECONDS = GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS
local INTAKE_SCAN_INTERVAL_SECONDS = GameConfig.GENERATOR.INTAKE_SCAN_INTERVAL_SECONDS
local VISUAL_CONFIG = GameConfig.GENERATOR.VISUALS
local FUEL_INTAKE_CONFIG = GameConfig.GENERATOR.FUEL_INTAKE
local COLLISION_CONFIG = GameConfig.GENERATOR.COLLISION
local SHIELD_RESIZE_TWEEN = GameConfig.GENERATOR.PRESENTATION.SHIELD_RESIZE_TWEEN
local MAX_LEVEL_SHIELD_RAW_CAPACITY = GameConfig.GENERATOR.MAX_LEVEL_SHIELD_RAW_CAPACITY
local MAX_LEVEL_REGEN_DELAY_SECONDS = GameConfig.GENERATOR.MAX_LEVEL_REGEN_DELAY_SECONDS
local MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND = GameConfig.GENERATOR.MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND

local currentLevel = STARTING_LEVEL
local fuelPercent = GameConfig.GENERATOR.STARTING_FUEL_PERCENT
local generatorMarker: BasePart? = nil
local fuelIntake: BasePart? = nil
local grinderVisualHitbox: BasePart? = nil
local generatorVisualTemplates: { [number]: Model? } = {}
local activeGeneratorVisual: Model? = nil
local activeGeneratorVisualLevel = 0
local generatorVisualPivot = CFrame.identity
local generatorEffectStates: { EffectState } = {}
local shieldVisual: Model? = nil
local shieldOrigin: Attachment? = nil
local shieldVisualBaseScale = 1
local shieldVisualBaseDiameter = 0
local shieldVisualTransparencies: { [BasePart]: number } = {}
local shieldEffectStates: { EffectState } = {}
local shieldScaleTweenRevision = 0
local shieldScaleInitialized = false
local lastShieldDamageAt = -math.huge
local levelChanged = Instance.new("BindableEvent")

local singleItemOverlapParams = OverlapParams.new()
singleItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
singleItemOverlapParams.MaxParts = 1
local grinderItemOverlapParams = OverlapParams.new()
grinderItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
grinderItemOverlapParams.MaxParts = 1
local worldItemOverlapParams = OverlapParams.new()
worldItemOverlapParams.FilterType = Enum.RaycastFilterType.Include

local function expectChild(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`[ShieldGenerator] Missing required instance {parent:GetFullName()}.{name}`, 2)
	end
	return child
end

local function expectModel(parent: Instance, name: string): Model
	local child = expectChild(parent, name)
	if not child:IsA("Model") then
		error(`[ShieldGenerator] Expected {child:GetFullName()} to be a Model, got {child.ClassName}`, 2)
	end
	return child
end

local function expectBasePart(parent: Instance, name: string): BasePart
	local child = expectChild(parent, name)
	if not child:IsA("BasePart") then
		error(`[ShieldGenerator] Expected {child:GetFullName()} to be a BasePart, got {child.ClassName}`, 2)
	end
	return child
end

local function getLevelConfig(level: number): GeneratorLevelConfig
	local levelConfig = LEVEL_CONFIGS[level]
	if levelConfig == nil then
		error(`[ShieldGenerator] Missing generator config for level {level}`, 2)
	end
	return levelConfig
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function rememberEffect(states: { EffectState }, effect: ToggleableEffect)
	table.insert(states, {
		effect = effect,
		enabled = effect.Enabled,
	})
end

local function setEffectEnabled(effect: ToggleableEffect, enabled: boolean)
	if effect:IsA("ParticleEmitter") then
		effect.Enabled = enabled
		if not enabled then
			effect:Clear()
		end
	elseif effect:IsA("Beam") then
		effect.Enabled = enabled
	elseif effect:IsA("Trail") then
		effect.Enabled = enabled
	elseif effect:IsA("Light") then
		effect.Enabled = enabled
	end
end

local function resolveGeneratorVisualLibrary(): Folder
	local assetsFolderName = VISUAL_CONFIG.ASSETS_FOLDER_NAME
	local folderName = VISUAL_CONFIG.TEMPLATE_FOLDER_NAME
	local assets = ServerStorage:FindFirstChild(assetsFolderName)
	if assets == nil then
		error(`[ShieldGenerator] Missing required ServerStorage.{assetsFolderName}`, 2)
	end
	if not assets:IsA("Folder") then
		error(`[ShieldGenerator] Expected {assets:GetFullName()} to be a Folder, got {assets.ClassName}`, 2)
	end

	local library = assets:FindFirstChild(folderName)
	if library == nil then
		error(`[ShieldGenerator] Missing required ServerStorage.{assetsFolderName}.{folderName}`, 2)
	end
	if not library:IsA("Folder") then
		error(`[ShieldGenerator] Expected {library:GetFullName()} to be a Folder, got {library.ClassName}`, 2)
	end
	return library
end

local function configureGeneratorVisualTemplates(library: Folder)
	table.clear(generatorVisualTemplates)
	local expectedNames: { [string]: boolean } = {}
	for level = STARTING_LEVEL, MAX_LEVEL do
		local templateName = VISUAL_CONFIG.TEMPLATE_NAMES_BY_LEVEL[level]
		if type(templateName) ~= "string" or templateName == "" or expectedNames[templateName] then
			error(`[ShieldGenerator] Generator visual name for level {level} is missing or duplicated`, 2)
		end
		expectedNames[templateName] = true

		local template = expectModel(library, templateName)
		if not template.Archivable then
			error(`[ShieldGenerator] Generator visual template {template:GetFullName()} must be Archivable`, 2)
		end
		local root = expectBasePart(template, VISUAL_CONFIG.ROOT_PART_NAME)
		if template.PrimaryPart ~= root then
			error(
				`[ShieldGenerator] Generator visual template {template:GetFullName()} must use {root.Name} as PrimaryPart`,
				2
			)
		end
		for _, descendant in template:GetDescendants() do
			if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
				error(`[ShieldGenerator] Generator visual templates must be script-free: {descendant:GetFullName()}`, 2)
			end
		end
		generatorVisualTemplates[level] = template
	end

	for _, child in library:GetChildren() do
		if not child:IsA("Model") or expectedNames[child.Name] ~= true then
			error(`[ShieldGenerator] Unexpected instance in generator visual library: {child:GetFullName()}`, 2)
		end
	end
end

local function configureRuntimeGeneratorVisual(visual: Model)
	local root = expectBasePart(visual, VISUAL_CONFIG.ROOT_PART_NAME)
	visual.PrimaryPart = root
	table.clear(generatorEffectStates)
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		elseif descendant:IsA("ParticleEmitter") then
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Beam") then
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Trail") then
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Light") then
			rememberEffect(generatorEffectStates, descendant)
		end
	end
end

local function configureShieldVisual(visual: Model)
	shieldScaleTweenRevision += 1
	shieldScaleInitialized = false
	local dome = expectBasePart(visual, "Dome")
	visual.PrimaryPart = dome

	local modifier = visual:FindFirstChild("EnemyPathModifier", true)
	if modifier == nil then
		error(`[ShieldGenerator] Missing required instance {visual:GetFullName()}.EnemyPathModifier`, 2)
	end
	if not modifier:IsA("PathfindingModifier") then
		error(
			`[ShieldGenerator] Expected {modifier:GetFullName()} to be a PathfindingModifier, got {modifier.ClassName}`,
			2
		)
	end
	-- PathfindingModifier regions are defined by a BasePart. Keep the authored modifier in the
	-- ShieldVisual model while making its Dome parent the runtime region that scales with the model.
	modifier.Parent = dome
	modifier.Label = GameConfig.ENEMIES.SHIELD_PATH_LABEL

	table.clear(shieldVisualTransparencies)
	table.clear(shieldEffectStates)
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			shieldVisualTransparencies[descendant] = descendant.Transparency
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		elseif descendant:IsA("ParticleEmitter") then
			rememberEffect(shieldEffectStates, descendant)
		elseif descendant:IsA("Beam") then
			rememberEffect(shieldEffectStates, descendant)
		elseif descendant:IsA("Trail") then
			rememberEffect(shieldEffectStates, descendant)
		elseif descendant:IsA("Light") then
			rememberEffect(shieldEffectStates, descendant)
		end
	end

	local domeSize = dome.Size
	shieldVisualBaseScale = visual:GetScale()
	shieldVisualBaseDiameter = math.max(domeSize.X, domeSize.Y, domeSize.Z)
	if shieldVisualBaseDiameter <= 0 then
		error(`[ShieldGenerator] Expected {dome:GetFullName()} to have a positive diameter`, 2)
	end
end

local function getGeneratorMarker(): BasePart
	local marker = generatorMarker
	if marker == nil then
		error("[ShieldGenerator] Init must run before using generator state", 2)
	end
	return marker
end

local function getFuelIntake(): BasePart
	local intake = fuelIntake
	if intake == nil then
		error("[ShieldGenerator] Init must run before using the fuel intake", 2)
	end
	return intake
end

local function getShieldVisual(): Model
	local visual = shieldVisual
	if visual == nil then
		error("[ShieldGenerator] Init must run before using the shield visual", 2)
	end
	return visual
end

local function configureGeneratorAnchors(
	gameMap: Instance,
	marker: BasePart,
	legacyGenerator: Model?
): (BasePart, Attachment)
	local fallbackVisualCFrame = marker.CFrame
	local fallbackShieldCFrame = marker.CFrame
	if legacyGenerator ~= nil then
		local legacyRoot = legacyGenerator:FindFirstChild("Root")
		if legacyRoot ~= nil and legacyRoot:IsA("BasePart") then
			fallbackVisualCFrame = legacyRoot.CFrame
			local legacyOrigin = legacyRoot:FindFirstChild(VISUAL_CONFIG.SHIELD_ORIGIN_NAME)
			if legacyOrigin ~= nil and legacyOrigin:IsA("Attachment") then
				fallbackShieldCFrame = legacyOrigin.WorldCFrame
			end
		end
	end

	local authoredVisualAnchor = gameMap:FindFirstChild(VISUAL_CONFIG.VISUAL_ANCHOR_NAME)
	local visualAnchor: BasePart
	if authoredVisualAnchor == nil then
		local part = Instance.new("Part")
		part.Name = VISUAL_CONFIG.VISUAL_ANCHOR_NAME
		part.CFrame = fallbackVisualCFrame
		part.Parent = gameMap
		visualAnchor = part
	elseif authoredVisualAnchor:IsA("BasePart") then
		visualAnchor = authoredVisualAnchor
	else
		error(
			`[ShieldGenerator] Expected {authoredVisualAnchor:GetFullName()} to be a BasePart, got {authoredVisualAnchor.ClassName}`,
			2
		)
	end
	visualAnchor.Anchored = true
	visualAnchor.CanCollide = false
	visualAnchor.CanQuery = false
	visualAnchor.CanTouch = false
	visualAnchor.CastShadow = false
	visualAnchor.Size = Vector3.one
	visualAnchor.Transparency = 1

	local authoredShieldOrigin = marker:FindFirstChild(VISUAL_CONFIG.SHIELD_ORIGIN_NAME)
	local origin: Attachment
	if authoredShieldOrigin == nil then
		local attachment = Instance.new("Attachment")
		attachment.Name = VISUAL_CONFIG.SHIELD_ORIGIN_NAME
		attachment.CFrame = marker.CFrame:ToObjectSpace(fallbackShieldCFrame)
		attachment.Parent = marker
		origin = attachment
	elseif authoredShieldOrigin:IsA("Attachment") then
		origin = authoredShieldOrigin
	else
		error(
			`[ShieldGenerator] Expected {authoredShieldOrigin:GetFullName()} to be an Attachment, got {authoredShieldOrigin.ClassName}`,
			2
		)
	end
	return visualAnchor, origin
end

local function configureGeneratorCollision(gameMap: Instance, visualAnchor: BasePart): BasePart
	local existing = gameMap:FindFirstChild(COLLISION_CONFIG.NAME)
	local collision: BasePart
	if existing == nil then
		local part = Instance.new("Part")
		part.Name = COLLISION_CONFIG.NAME
		part.Parent = gameMap
		collision = part
	elseif existing:IsA("BasePart") then
		collision = existing
	else
		error(`[ShieldGenerator] Expected {existing:GetFullName()} to be a BasePart, got {existing.ClassName}`, 2)
	end

	collision.Anchored = true
	collision.CanCollide = true
	collision.CanQuery = true
	collision.CanTouch = false
	collision.CastShadow = false
	collision.Size = COLLISION_CONFIG.SIZE
	collision.CFrame = visualAnchor.CFrame * CFrame.new(0, COLLISION_CONFIG.CENTER_HEIGHT_ABOVE_BASE_STUDS, 0)
	collision.Transparency = 1
	return collision
end

local function configureFuelIntake(gameMap: Instance): BasePart
	local existing = gameMap:FindFirstChild(FUEL_INTAKE_CONFIG.NAME)
	local intake: BasePart
	if existing == nil then
		local part = Instance.new("Part")
		part.Name = FUEL_INTAKE_CONFIG.NAME
		part.Parent = gameMap
		intake = part
	elseif existing:IsA("BasePart") then
		intake = existing
	else
		error(`[ShieldGenerator] Expected {existing:GetFullName()} to be a BasePart, got {existing.ClassName}`, 2)
	end

	intake.Anchored = true
	intake.CanCollide = false
	intake.CanQuery = false
	intake.CanTouch = true
	intake.CastShadow = false
	intake.Color = FUEL_INTAKE_CONFIG.IDLE_COLOR
	intake.Material = Enum.Material.SmoothPlastic
	intake.Size = FUEL_INTAKE_CONFIG.SIZE
	intake.Transparency = 1
	return intake
end

local function updateFuelIntakeTransform(visual: Model)
	local intake = getFuelIntake()
	local boundingBox, boundingSize = visual:GetBoundingBox()
	local intakeSize = FUEL_INTAKE_CONFIG.SIZE
	local frontOffset = boundingSize.Z * 0.5 + intakeSize.Z * 0.5 - FUEL_INTAKE_CONFIG.FRONT_OVERLAP_STUDS
	intake.Size = intakeSize
	intake.CFrame = boundingBox
		* CFrame.new(0, -boundingSize.Y * 0.5 + FUEL_INTAKE_CONFIG.CENTER_HEIGHT_ABOVE_BASE_STUDS, -frontOffset)
end

local function applyGeneratorVisualPower(isActive: boolean)
	local visual = activeGeneratorVisual
	if visual == nil then
		return
	end
	for _, state in generatorEffectStates do
		local effect = state.effect
		if effect:IsDescendantOf(visual) then
			setEffectEnabled(effect, isActive and state.enabled)
		end
	end
end

local function applyGeneratorLevelVisual(level: number)
	local existing = activeGeneratorVisual
	if existing ~= nil and existing.Parent ~= nil and activeGeneratorVisualLevel == level then
		return
	end

	local template = generatorVisualTemplates[level]
	if template == nil then
		error(`[ShieldGenerator] Missing validated generator visual template for level {level}`, 2)
	end
	local visual = template:Clone()
	visual.Name = VISUAL_CONFIG.RUNTIME_MODEL_NAME
	configureRuntimeGeneratorVisual(visual)
	visual:SetAttribute(VISUAL_CONFIG.LEVEL_ATTRIBUTE_NAME, level)
	visual:PivotTo(generatorVisualPivot)
	updateFuelIntakeTransform(visual)

	local parent = getGeneratorMarker().Parent
	if parent == nil then
		error("[ShieldGenerator] GeneratorMarker must remain parented while swapping visuals", 2)
	end
	if existing ~= nil then
		existing:Destroy()
	end
	activeGeneratorVisual = visual
	activeGeneratorVisualLevel = level
	visual.Parent = parent
end

local function getShieldCenter(): Vector3
	local origin = shieldOrigin
	return if origin ~= nil then origin.WorldPosition else getGeneratorMarker().Position
end

local function resizeShieldVisual(visual: Model, targetScale: number, shouldTween: boolean)
	shieldScaleTweenRevision += 1
	local revision = shieldScaleTweenRevision
	visual:PivotTo(CFrame.new(getShieldCenter()) * visual:GetPivot().Rotation)

	if not shouldTween then
		visual:ScaleTo(targetScale)
		return
	end

	local startScale = visual:GetScale()
	local startedAt = os.clock()
	task.spawn(function()
		while shieldScaleTweenRevision == revision and visual:IsDescendantOf(Workspace) do
			local alpha = math.min((os.clock() - startedAt) / SHIELD_RESIZE_TWEEN.DURATION_SECONDS, 1)
			if alpha >= 1 then
				visual:ScaleTo(targetScale)
				return
			end
			local easedAlpha =
				TweenService:GetValue(alpha, SHIELD_RESIZE_TWEEN.EASING_STYLE, SHIELD_RESIZE_TWEEN.EASING_DIRECTION)
			visual:ScaleTo(startScale + (targetScale - startScale) * easedAlpha)

			-- Bound server replication and navmesh updates while keeping the configured growth smooth.
			task.wait(SHIELD_RESIZE_TWEEN.UPDATE_INTERVAL_SECONDS)
		end
	end)
end

local function applyReplicatedState(resizeShield: boolean)
	local marker = getGeneratorMarker()
	local visual = getShieldVisual()
	local shieldRadius = WorldGeometry.GetPhysicalShieldRadius(currentLevel)
	local isActive = fuelPercent > MIN_FUEL_PERCENT

	applyGeneratorLevelVisual(currentLevel)
	applyGeneratorVisualPower(isActive)
	marker:SetAttribute("Level", currentLevel)
	marker:SetAttribute("FuelPercent", fuelPercent)
	marker:SetAttribute("ShieldRadius", shieldRadius)
	marker:SetAttribute("IsActive", isActive)

	if resizeShield then
		local diameter = shieldRadius * 2
		local targetScale = shieldVisualBaseScale * diameter / shieldVisualBaseDiameter
		resizeShieldVisual(visual, targetScale, shieldScaleInitialized)
		shieldScaleInitialized = true
	end
	for part, transparency in shieldVisualTransparencies do
		if part:IsDescendantOf(visual) then
			part.Transparency = if isActive then transparency else 1
		end
	end
	for _, state in shieldEffectStates do
		local effect = state.effect
		if effect:IsDescendantOf(visual) then
			setEffectEnabled(effect, isActive and state.enabled)
		end
	end
end

local function validateConfig()
	if STARTING_LEVEL < 1 or MAX_LEVEL < STARTING_LEVEL then
		error("[ShieldGenerator] Generator level range is invalid", 2)
	end
	if DRAIN_INTERVAL_SECONDS <= 0 then
		error("[ShieldGenerator] Drain interval must be positive", 2)
	end
	if INTAKE_SCAN_INTERVAL_SECONDS <= 0 then
		error("[ShieldGenerator] Intake scan interval must be positive", 2)
	end
	if
		type(VISUAL_CONFIG.ASSETS_FOLDER_NAME) ~= "string"
		or VISUAL_CONFIG.ASSETS_FOLDER_NAME == ""
		or type(VISUAL_CONFIG.TEMPLATE_FOLDER_NAME) ~= "string"
		or VISUAL_CONFIG.TEMPLATE_FOLDER_NAME == ""
		or type(VISUAL_CONFIG.RUNTIME_MODEL_NAME) ~= "string"
		or VISUAL_CONFIG.RUNTIME_MODEL_NAME == ""
		or type(VISUAL_CONFIG.ROOT_PART_NAME) ~= "string"
		or VISUAL_CONFIG.ROOT_PART_NAME == ""
		or type(VISUAL_CONFIG.VISUAL_ANCHOR_NAME) ~= "string"
		or VISUAL_CONFIG.VISUAL_ANCHOR_NAME == ""
		or type(VISUAL_CONFIG.SHIELD_ORIGIN_NAME) ~= "string"
		or VISUAL_CONFIG.SHIELD_ORIGIN_NAME == ""
		or type(VISUAL_CONFIG.LEVEL_ATTRIBUTE_NAME) ~= "string"
		or VISUAL_CONFIG.LEVEL_ATTRIBUTE_NAME == ""
		or type(VISUAL_CONFIG.TEMPLATE_NAMES_BY_LEVEL) ~= "table"
	then
		error("[ShieldGenerator] Generator visual configuration is invalid", 2)
	end
	local intakeSize = FUEL_INTAKE_CONFIG.SIZE
	if
		type(FUEL_INTAKE_CONFIG.NAME) ~= "string"
		or FUEL_INTAKE_CONFIG.NAME == ""
		or typeof(intakeSize) ~= "Vector3"
		or not isFinite(intakeSize.X)
		or not isFinite(intakeSize.Y)
		or not isFinite(intakeSize.Z)
		or intakeSize.X <= 0
		or intakeSize.Y <= 0
		or intakeSize.Z <= 0
		or not isFinite(FUEL_INTAKE_CONFIG.CENTER_HEIGHT_ABOVE_BASE_STUDS)
		or FUEL_INTAKE_CONFIG.CENTER_HEIGHT_ABOVE_BASE_STUDS < 0
		or not isFinite(FUEL_INTAKE_CONFIG.FRONT_OVERLAP_STUDS)
		or FUEL_INTAKE_CONFIG.FRONT_OVERLAP_STUDS < 0
		or FUEL_INTAKE_CONFIG.FRONT_OVERLAP_STUDS >= intakeSize.Z
		or typeof(FUEL_INTAKE_CONFIG.IDLE_COLOR) ~= "Color3"
		or typeof(FUEL_INTAKE_CONFIG.ACTIVE_COLOR) ~= "Color3"
		or not isFinite(FUEL_INTAKE_CONFIG.ACTIVE_TRANSPARENCY)
		or FUEL_INTAKE_CONFIG.ACTIVE_TRANSPARENCY < 0
		or FUEL_INTAKE_CONFIG.ACTIVE_TRANSPARENCY > 1
	then
		error("[ShieldGenerator] Generator fuel-intake configuration is invalid", 2)
	end
	local collisionSize = COLLISION_CONFIG.SIZE
	if
		type(COLLISION_CONFIG.NAME) ~= "string"
		or COLLISION_CONFIG.NAME == ""
		or typeof(collisionSize) ~= "Vector3"
		or not isFinite(collisionSize.X)
		or not isFinite(collisionSize.Y)
		or not isFinite(collisionSize.Z)
		or collisionSize.X <= 0
		or collisionSize.Y <= 0
		or collisionSize.Z <= 0
		or not isFinite(COLLISION_CONFIG.CENTER_HEIGHT_ABOVE_BASE_STUDS)
		or COLLISION_CONFIG.CENTER_HEIGHT_ABOVE_BASE_STUDS < 0
	then
		error("[ShieldGenerator] Generator collision configuration is invalid", 2)
	end
	if
		not isFinite(SHIELD_RESIZE_TWEEN.DURATION_SECONDS)
		or SHIELD_RESIZE_TWEEN.DURATION_SECONDS <= 0
		or not isFinite(SHIELD_RESIZE_TWEEN.UPDATE_INTERVAL_SECONDS)
		or SHIELD_RESIZE_TWEEN.UPDATE_INTERVAL_SECONDS <= 0
		or SHIELD_RESIZE_TWEEN.UPDATE_INTERVAL_SECONDS > SHIELD_RESIZE_TWEEN.DURATION_SECONDS
	then
		error("[ShieldGenerator] Shield resize tween timing is invalid", 2)
	end
	if not isFinite(MAX_LEVEL_SHIELD_RAW_CAPACITY) or MAX_LEVEL_SHIELD_RAW_CAPACITY <= 0 then
		error("[ShieldGenerator] Max-level raw shield capacity must be positive", 2)
	end
	if not isFinite(MAX_LEVEL_REGEN_DELAY_SECONDS) or MAX_LEVEL_REGEN_DELAY_SECONDS < 0 then
		error("[ShieldGenerator] Max-level regeneration delay must be nonnegative", 2)
	end
	if not isFinite(MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND) or MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND <= 0 then
		error("[ShieldGenerator] Max-level regeneration rate must be positive", 2)
	end

	for level = STARTING_LEVEL, MAX_LEVEL do
		local levelConfig = getLevelConfig(level)
		local templateName = VISUAL_CONFIG.TEMPLATE_NAMES_BY_LEVEL[level]
		if type(templateName) ~= "string" or templateName == "" then
			error(`[ShieldGenerator] Missing generator visual template name for level {level}`, 2)
		end
		local shieldRadius = WorldGeometry.GetPhysicalShieldRadius(level)
		if not isFinite(shieldRadius) or shieldRadius <= 0 or levelConfig.drainPercentPerSecond < 0 then
			error(`[ShieldGenerator] Invalid shield radius or drain rate for level {level}`, 2)
		end
		if level < MAX_LEVEL and levelConfig.fuelRequirement <= 0 then
			error(`[ShieldGenerator] Fuel requirement for level {level} must be positive`, 2)
		end
	end
	for level, templateName in VISUAL_CONFIG.TEMPLATE_NAMES_BY_LEVEL do
		if
			type(level) ~= "number"
			or level < STARTING_LEVEL
			or level > MAX_LEVEL
			or level % 1 ~= 0
			or type(templateName) ~= "string"
		then
			error("[ShieldGenerator] Generator visual names must exactly match configured integer levels", 2)
		end
	end
end

local function overlapsFuelIntake(item: BasePart): boolean
	local intake = getFuelIntake()
	singleItemOverlapParams.FilterDescendantsInstances = { item }
	return #Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, singleItemOverlapParams) > 0
end

local function isInsideGrinderCapture(item: BasePart, itemType: string): boolean
	if GameConfig.CRAFTING.GRINDER.ITEMS[itemType] == nil then
		return false
	end
	local hitbox = grinderVisualHitbox
	if hitbox == nil or not hitbox:IsDescendantOf(Workspace) then
		return false
	end
	grinderItemOverlapParams.FilterDescendantsInstances = { item }
	return #Workspace:GetPartBoundsInBox(hitbox.CFrame, hitbox.Size, grinderItemOverlapParams) > 0
end

local function isGrinderCapturePosition(position: Vector3, itemType: string): boolean
	if GameConfig.CRAFTING.GRINDER.ITEMS[itemType] == nil then
		return false
	end
	local hitbox = grinderVisualHitbox
	if hitbox == nil or not hitbox:IsDescendantOf(Workspace) then
		return false
	end
	local localPosition = hitbox.CFrame:PointToObjectSpace(position)
	local halfSize = hitbox.Size * 0.5
	return math.abs(localPosition.X) <= halfSize.X
		and math.abs(localPosition.Y) <= halfSize.Y
		and math.abs(localPosition.Z) <= halfSize.Z
end

local function tryConsumeFuelItem(instance: Instance, overlapConfirmed: boolean)
	if not RunState.IsActive() or currentLevel >= MAX_LEVEL then
		return
	end

	local item = WorldItemSystem.ResolveItemHandle(instance)
	if item == nil then
		return
	end
	local fuelValue = WorldItemSystem.GetFuelValue(item)
	if fuelValue == nil or not isFinite(fuelValue) or fuelValue <= 0 then
		return
	end
	local itemType = item:GetAttribute("ItemType")
	-- The authored volumes overlap, so the Grinder owns grindable items within its visual capture guide.
	if type(itemType) == "string" and isInsideGrinderCapture(item, itemType) then
		return
	end
	if not overlapConfirmed and not overlapsFuelIntake(item) then
		return
	end

	local consumedFuelValue = WorldItemSystem.ConsumeFuelItem(item)
	if consumedFuelValue == nil then
		return
	end
	ShieldGenerator.AddFuel(consumedFuelValue)
end

local function consumeOverlappingFuelItems()
	if not RunState.IsActive() or currentLevel >= MAX_LEVEL then
		return
	end

	local intake = getFuelIntake()
	for _, item in Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, worldItemOverlapParams) do
		if currentLevel >= MAX_LEVEL then
			return
		end
		tryConsumeFuelItem(item, true)
	end
end

function ShieldGenerator.AddFuel(amount: number)
	if not isFinite(amount) or amount <= 0 or currentLevel >= MAX_LEVEL then
		return
	end

	local levelConfig = getLevelConfig(currentLevel)
	local addedPercent = amount / levelConfig.fuelRequirement * MAX_FUEL_PERCENT
	local nextFuelPercent = fuelPercent + addedPercent
	if nextFuelPercent >= MAX_FUEL_PERCENT then
		currentLevel += 1
		fuelPercent = if currentLevel == MAX_LEVEL then MAX_FUEL_PERCENT else GameConfig.GENERATOR.STARTING_FUEL_PERCENT
		applyReplicatedState(true)
		levelChanged:Fire(currentLevel)
		return
	end

	fuelPercent = math.clamp(nextFuelPercent, MIN_FUEL_PERCENT, MAX_FUEL_PERCENT)
	applyReplicatedState(false)
end

local function getShieldRawCapacity(level: number): number
	if level == MAX_LEVEL then
		return MAX_LEVEL_SHIELD_RAW_CAPACITY
	end
	return getLevelConfig(level).fuelRequirement
end

function ShieldGenerator.DamageShield(amount: number): number
	if not RunState.IsActive() or not isFinite(amount) or amount <= 0 or fuelPercent <= MIN_FUEL_PERCENT then
		return 0
	end

	local rawCapacity = getShieldRawCapacity(currentLevel)
	local availableRawUnits = fuelPercent / MAX_FUEL_PERCENT * rawCapacity
	local removedRawUnits = math.min(amount, availableRawUnits)
	fuelPercent = math.max(MIN_FUEL_PERCENT, fuelPercent - removedRawUnits / rawCapacity * MAX_FUEL_PERCENT)
	lastShieldDamageAt = os.clock()
	applyReplicatedState(false)
	return removedRawUnits
end

function ShieldGenerator.GetLevel(): number
	return currentLevel
end

function ShieldGenerator.GetFuelPercent(): number
	return fuelPercent
end

function ShieldGenerator.IsActive(): boolean
	return fuelPercent > MIN_FUEL_PERCENT
end

function ShieldGenerator.GetShieldCenter(): Vector3
	return getShieldCenter()
end

function ShieldGenerator.GetShieldRadius(): number
	return WorldGeometry.GetPhysicalShieldRadius(currentLevel)
end

function ShieldGenerator.IsPositionInsideShieldBounds(position: Vector3): boolean
	if generatorMarker == nil then
		return false
	end
	return (position - getShieldCenter()).Magnitude <= ShieldGenerator.GetShieldRadius()
end

function ShieldGenerator.IsPositionInsideActiveShield(position: Vector3): boolean
	return ShieldGenerator.IsActive() and ShieldGenerator.IsPositionInsideShieldBounds(position)
end

function ShieldGenerator.OnLevelChanged(callback: (number) -> ())
	return levelChanged.Event:Connect(callback)
end

function ShieldGenerator.Init()
	validateConfig()

	local gameMap = expectChild(Workspace, "GameMap")
	if not gameMap:IsA("Folder") and not gameMap:IsA("Model") then
		error(`[ShieldGenerator] Expected {gameMap:GetFullName()} to be a Folder or Model, got {gameMap.ClassName}`, 2)
	end
	local marker = expectBasePart(gameMap, "GeneratorMarker")
	local visualLibrary = resolveGeneratorVisualLibrary()
	configureGeneratorVisualTemplates(visualLibrary)
	local visual = expectModel(gameMap, "ShieldVisual")
	configureShieldVisual(visual)

	local existingGenerator = gameMap:FindFirstChild(VISUAL_CONFIG.RUNTIME_MODEL_NAME)
	local legacyGenerator: Model? = nil
	if existingGenerator ~= nil then
		if not existingGenerator:IsA("Model") then
			error(
				`[ShieldGenerator] Expected {existingGenerator:GetFullName()} to be a Model, got {existingGenerator.ClassName}`,
				2
			)
		end
		legacyGenerator = existingGenerator
	end
	local visualAnchor, origin = configureGeneratorAnchors(gameMap, marker, legacyGenerator)
	configureGeneratorCollision(gameMap, visualAnchor)
	if legacyGenerator ~= nil then
		legacyGenerator:Destroy()
	end
	local intake = configureFuelIntake(gameMap)
	local craftArea = gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME)
	local grinder = if craftArea then craftArea:FindFirstChild(GameConfig.CRAFTING.GRINDER.MODEL_NAME) else nil
	local authoredGrinderVisualHitbox = if grinder
		then grinder:FindFirstChild(GameConfig.CRAFTING.GRINDER.VISUAL_HITBOX_NAME)
		else nil
	if authoredGrinderVisualHitbox and authoredGrinderVisualHitbox:IsA("BasePart") then
		grinderVisualHitbox = authoredGrinderVisualHitbox
	else
		grinderVisualHitbox = nil
		warn(
			"[ShieldGenerator] Grinder visual capture unavailable; overlapping grindable resource pickups may remain generator fuel"
		)
	end
	generatorMarker = marker
	fuelIntake = intake
	generatorVisualPivot = visualAnchor.CFrame
	activeGeneratorVisual = nil
	activeGeneratorVisualLevel = 0
	table.clear(generatorEffectStates)
	shieldVisual = visual
	shieldOrigin = origin
	currentLevel = STARTING_LEVEL
	fuelPercent = GameConfig.GENERATOR.STARTING_FUEL_PERCENT
	lastShieldDamageAt = -math.huge
	applyReplicatedState(true)

	worldItemOverlapParams.FilterDescendantsInstances = { WorldItemSystem.GetWorldItemsContainer() }
	intake.Touched:Connect(function(otherPart)
		tryConsumeFuelItem(otherPart, true)
	end)
	WorldItemSystem.ConnectDragPositionChanged(
		function(_player: Player, draggedItem: BasePart, _position: Vector3, unobstructedPosition: Vector3)
			local itemType = draggedItem:GetAttribute("ItemType")
			if type(itemType) == "string" and isGrinderCapturePosition(unobstructedPosition, itemType) then
				return
			end
			tryConsumeFuelItem(draggedItem, false)
		end
	)
end

function ShieldGenerator.Start()
	task.spawn(function()
		while true do
			task.wait(INTAKE_SCAN_INTERVAL_SECONDS)
			consumeOverlappingFuelItems()
		end
	end)

	while true do
		task.wait(DRAIN_INTERVAL_SECONDS)
		if RunState.IsActive() then
			if currentLevel < MAX_LEVEL and fuelPercent > MIN_FUEL_PERCENT then
				local drain = getLevelConfig(currentLevel).drainPercentPerSecond * DRAIN_INTERVAL_SECONDS
				fuelPercent = math.max(MIN_FUEL_PERCENT, fuelPercent - drain)
				applyReplicatedState(false)
			elseif
				currentLevel == MAX_LEVEL
				and fuelPercent < MAX_FUEL_PERCENT
				and os.clock() - lastShieldDamageAt >= MAX_LEVEL_REGEN_DELAY_SECONDS
			then
				local restoredRawUnits = MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND * DRAIN_INTERVAL_SECONDS
				fuelPercent = math.min(
					MAX_FUEL_PERCENT,
					fuelPercent + restoredRawUnits / MAX_LEVEL_SHIELD_RAW_CAPACITY * MAX_FUEL_PERCENT
				)
				applyReplicatedState(false)
			end
		end
	end
end

return ShieldGenerator
