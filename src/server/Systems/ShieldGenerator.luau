--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GrinderIntakeRules = require(ReplicatedStorage.Shared.Modules.GrinderIntakeRules)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local RegionCatalog = require(ReplicatedStorage.Shared.Config.RegionCatalog)
local WorldLightingConfig = require(ReplicatedStorage.Shared.Config.WorldLightingConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local ShieldFuelRules = require(ReplicatedStorage.Shared.Modules.ShieldFuelRules)
local GeneratorHealthRules = require(ReplicatedStorage.Shared.Modules.GeneratorHealthRules)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local EnemyGeneratorFocusRules = require(script.Parent.Parent.Modules.EnemyGeneratorFocusRules)
local RunState = require(script.Parent.RunState)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)
local WorldItemPlacementRules = require(script.Parent.Parent.Modules.WorldItemPlacementRules)

type GeneratorLevelConfig = {
	fuelRequirement: number,
	drainPercentPerSecond: number,
	enemyShieldDamageMultiplier: number?,
}

type ToggleableEffect = ParticleEmitter | Beam | Trail | Light

type EffectState = {
	effect: ToggleableEffect,
	enabled: boolean,
}

type ReactivePartState = {
	part: BasePart,
	color: Color3,
	material: Enum.Material,
}

type ReactiveSoundState = {
	sound: Sound,
	shouldPlayWhilePowered: boolean,
}

local ShieldGenerator = {
	Priority = 40,
}

local LEVEL_CONFIGS: { [number]: GeneratorLevelConfig } = GameConfig.GENERATOR.LEVELS :: any
local STARTING_LEVEL = GameConfig.GENERATOR.STARTING_LEVEL
local FIRST_ACTIVE_LEVEL = GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
local MAX_LEVEL = #GameConfig.GENERATOR.LEVELS
local MIN_FUEL_PERCENT = 0
local MAX_FUEL_PERCENT = GameConfig.GENERATOR.MAX_FUEL_PERCENT
local ONBOARDING_FUEL_REQUIREMENT = GameConfig.GENERATOR.ONBOARDING_FUEL_REQUIREMENT
local FUEL_CREDIT_MULTIPLIER: number = GameConfig.GENERATOR.FUEL_CREDIT_MULTIPLIER
local ORE_FUEL_CREDIT_MULTIPLIER: number = GameConfig.GENERATOR.ORE_FUEL_CREDIT_MULTIPLIER
local CORPSE_FUEL_CREDIT_MULTIPLIER: number = GameConfig.GENERATOR.CORPSE_FUEL_CREDIT_MULTIPLIER
local CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE: { [string]: number } =
	GameConfig.GENERATOR.CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE :: any
-- Every mined pickup's item type, so the intake can credit ore apart from corpses and cells.
local ORE_PICKUP_ITEM_TYPES: { [string]: boolean } = {}
local MINED_RESOURCES: { [string]: { pickupItemTypes: { [string]: string } } } = GameConfig.MINING.RESOURCES :: any
for _, definition in MINED_RESOURCES do
	for _, itemType in definition.pickupItemTypes do
		ORE_PICKUP_ITEM_TYPES[itemType] = true
	end
end
-- Every enemy type that leaves a fuel corpse. A corpse reaches the intake with its enemy type as
-- ItemType (SackSystem.feedGenerator passes the same for a bracelet feed).
local CORPSE_ITEM_TYPES: { [string]: boolean } = {}
for enemyType, definition in GameConfig.ENEMIES :: { [string]: any } do
	if type(definition) == "table" and type(definition.corpseFuelValue) == "number" then
		CORPSE_ITEM_TYPES[enemyType] = true
	end
end
local RESTART_FUEL_REQUIREMENT = GameConfig.GENERATOR.RESTART_FUEL_REQUIREMENT
local INITIAL_FUEL_PERCENT = GameConfig.GENERATOR.INITIAL_FUEL_PERCENT
local LEVEL_UP_FUEL_PERCENT = GameConfig.GENERATOR.LEVEL_UP_FUEL_PERCENT
local RESTART_FUEL_PERCENT = GameConfig.GENERATOR.RESTART_FUEL_PERCENT
local DRAIN_INTERVAL_SECONDS = GameConfig.RUN.STATE_REPLICATION_INTERVAL_SECONDS
local INTAKE_SCAN_INTERVAL_SECONDS = GameConfig.GENERATOR.INTAKE_SCAN_INTERVAL_SECONDS
local VISUAL_CONFIG = GameConfig.GENERATOR.VISUALS
local CONSTRUCTION_CONFIG = GameConfig.RUN_OPENING.CONSTRUCTION
local FUEL_INTAKE_CONFIG = GameConfig.GENERATOR.FUEL_INTAKE
local WORLD_ITEMS_CONFIG = GameConfig.WORLD_ITEMS
local COLLISION_CONFIG = GameConfig.GENERATOR.COLLISION
local POWER_REACTIVE_CONFIG = GameConfig.GENERATOR.PRESENTATION.POWER_REACTIVE
local SHIELD_RESIZE_TWEEN = GameConfig.GENERATOR.PRESENTATION.SHIELD_RESIZE_TWEEN
local MAX_LEVEL_SHIELD_RAW_CAPACITY = GameConfig.GENERATOR.MAX_LEVEL_SHIELD_RAW_CAPACITY
local MAX_LEVEL_REGEN_DELAY_SECONDS = GameConfig.GENERATOR.MAX_LEVEL_REGEN_DELAY_SECONDS
local MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND = GameConfig.GENERATOR.MAX_LEVEL_REGEN_RAW_UNITS_PER_SECOND
-- Generator health and the fixed air bubble (docs/specs/generator-health-and-oxygen-bubble.md).
local HEALTH = GameConfig.GENERATOR.HEALTH
local HEALTH_ATTRIBUTES = HEALTH.ATTRIBUTES
local OXYGEN_BUBBLE_RADIUS = GameConfig.GENERATOR.OXYGEN_BUBBLE.RADIUS_STUDS
local POWER_REACTIVE_ATTRIBUTE_NAME = VISUAL_CONFIG.POWER_REACTIVE_ATTRIBUTE_NAME
local STARTUP_POWER_RESTORED_ATTRIBUTE_NAME = VISUAL_CONFIG.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME
local Packets = Network.Packets
local lastRejectedRevisionByItem: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any
local lastFuelRejectionAtByPlayer: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local warnedFuelRejectionSendFailure = false

local currentLevel = STARTING_LEVEL
local fuelPercent = INITIAL_FUEL_PERCENT
local rechargePercent = 0
local generatorMarker: BasePart? = nil
local fuelIntake: BasePart? = nil
local generatorCollision: BasePart? = nil
local grinderVisualHitbox: BasePart? = nil
local generatorVisualTemplates: { [number]: Model? } = {}
local activeGeneratorVisual: Model? = nil
local activeGeneratorVisualLevel = 0
local generatorVisualPivot = CFrame.identity
local generatorEffectStates: { EffectState } = {}
local generatorReactivePartStates: { ReactivePartState } = {}
local generatorReactiveSoundStates: { ReactiveSoundState } = {}
local shieldVisual: Model? = nil
local shieldOrigin: Attachment? = nil
local shieldVisualBaseScale = 1
local shieldVisualBaseDiameter = 0
local shieldVisualTransparencies: { [BasePart]: number } = {}
local shieldEffectStates: { EffectState } = {}
local shieldScaleTweenRevision = 0
local shieldScaleInitialized = false
local lastShieldDamageAt = -math.huge
local generatorHealth = 0
-- Life Support Critical: set while the generator is destroyed (health 0) and not yet repaired.
local criticalEndsAtClock: number? = nil
local criticalEndsAtServerTime = 0
local lastRevealWaitHintAt = -math.huge
local lastRevealWaitHintLevel = 0
local hasEverActivated = false
local hasAcceptedFuel = false
-- Raw fuel per second taken by latched aliens (EnemySystem keeps it current).
local enemyFuelDrainPerSecond = 0
local lastPublishedIsActive: boolean? = nil
local warnedFuelBurstSendFailure = false
local levelChanged = Instance.new("BindableEvent")
local powerChanged = Instance.new("BindableEvent")
local fuelAccepted = Instance.new("BindableEvent")
local criticalChanged = Instance.new("BindableEvent")

local singleItemOverlapParams = OverlapParams.new()
singleItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
singleItemOverlapParams.MaxParts = 1
local grinderItemOverlapParams = OverlapParams.new()
grinderItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
grinderItemOverlapParams.MaxParts = 1
local worldItemOverlapParams = OverlapParams.new()
worldItemOverlapParams.FilterType = Enum.RaycastFilterType.Include
local handFeedRaycastParams = RaycastParams.new()
handFeedRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
handFeedRaycastParams.RespectCanCollide = true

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

-- The fuel that fills the bar: a level's upgrade requirement, or at the max level its tank,
-- which drains and refills but never levels up (docs/specs/playtest-2026-11-22-features.md).
local function getFuelRequirement(level: number): number
	if level == STARTING_LEVEL and level < FIRST_ACTIVE_LEVEL then
		return ONBOARDING_FUEL_REQUIREMENT
	elseif level == MAX_LEVEL then
		return MAX_LEVEL_SHIELD_RAW_CAPACITY
	end
	return getLevelConfig(level).fuelRequirement
end

local function getPresentationLevel(level: number): number
	return math.max(FIRST_ACTIVE_LEVEL, level)
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function publishRevealWaitHint(level: number)
	local now = os.clock()
	local warningInterval = GameConfig.MAP_GENERATION.PROGRESSIVE.REVEAL_WAIT_WARNING_SECONDS
	if level == lastRevealWaitHintLevel and now - lastRevealWaitHintAt < warningInterval then
		return
	end
	lastRevealWaitHintLevel = level
	lastRevealWaitHintAt = now

	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		return
	end
	local regionId = RegionCatalog.BY_LEVEL[level]
	local definition = if regionId then RegionCatalog.DEFINITIONS[regionId] else nil
	local hint = if definition
		then `Preparing {definition.displayName}. {definition.revealHint}`
		else `Preparing reveal level {level}.`
	local attributes = GameConfig.MAP_GENERATION.ATTRIBUTES
	gameMap:SetAttribute(attributes.REVEAL_HINT, hint)
	local revision = gameMap:GetAttribute(attributes.REVEAL_HINT_REVISION)
	gameMap:SetAttribute(attributes.REVEAL_HINT_REVISION, if type(revision) == "number" then revision + 1 else 1)
end

local function isWorldLevelReady(level: number): boolean
	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		return false
	end
	local prefix = GameConfig.MAP_GENERATION.ATTRIBUTES.LEVEL_READY_PREFIX
	return gameMap:GetAttribute(`{prefix}{level}`) == true
end

local function canAcceptFuelAmount(amount: number): boolean
	if
		not ShieldFuelRules.CanAcceptFuel(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL, MAX_LEVEL, MAX_FUEL_PERCENT)
	then
		return false
	end
	if ShieldFuelRules.IsRestartRequired(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL) then
		return true
	end
	-- Level 5 takes a piece only when it fits whole; until then it waits in the intake.
	if
		not ShieldFuelRules.FitsWhole(
			currentLevel,
			fuelPercent,
			amount,
			getFuelRequirement(currentLevel),
			MAX_LEVEL,
			MAX_FUEL_PERCENT
		)
	then
		return false
	end
	local nextLevel, _, leveledUp = ShieldFuelRules.ResolveAddition(
		currentLevel,
		fuelPercent,
		amount,
		getFuelRequirement(currentLevel),
		MAX_FUEL_PERCENT,
		LEVEL_UP_FUEL_PERCENT,
		MAX_LEVEL
	)
	if leveledUp and not isWorldLevelReady(nextLevel) then
		publishRevealWaitHint(nextLevel)
		return false
	end
	return true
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

local function rememberReactivePart(part: BasePart)
	table.insert(generatorReactivePartStates, {
		part = part,
		color = part.Color,
		material = part.Material,
	})
end

local function rememberReactiveSound(sound: Sound)
	table.insert(generatorReactiveSoundStates, {
		sound = sound,
		shouldPlayWhilePowered = sound.IsPlaying or sound.Looped,
	})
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
	for level = FIRST_ACTIVE_LEVEL, MAX_LEVEL do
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

local GENERATOR_LIGHT_SCALE = WorldLightingConfig.GENERATOR_LIGHT_SCALE

local function configureRuntimeGeneratorVisual(visual: Model)
	local root = expectBasePart(visual, VISUAL_CONFIG.ROOT_PART_NAME)
	visual.PrimaryPart = root
	table.clear(generatorEffectStates)
	table.clear(generatorReactivePartStates)
	table.clear(generatorReactiveSoundStates)
	for _, descendant in visual:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			if descendant:GetAttribute(POWER_REACTIVE_ATTRIBUTE_NAME) == true then
				rememberReactivePart(descendant)
			end
		elseif descendant:IsA("ParticleEmitter") then
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Beam") then
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Trail") then
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Light") then
			-- The visual is a fresh clone, so this scales the artist's template values once
			-- (docs/specs/day-night-fog-chunks.md, generator glare); the templates stay as authored.
			descendant.Brightness *= GENERATOR_LIGHT_SCALE.BRIGHTNESS
			if descendant:IsA("PointLight") or descendant:IsA("SpotLight") or descendant:IsA("SurfaceLight") then
				descendant.Range *= GENERATOR_LIGHT_SCALE.RANGE
			end
			rememberEffect(generatorEffectStates, descendant)
		elseif descendant:IsA("Sound") and descendant:GetAttribute(POWER_REACTIVE_ATTRIBUTE_NAME) == true then
			rememberReactiveSound(descendant)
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

	local existingBlocker = gameMap:FindFirstChild(COLLISION_CONFIG.ROOF_BLOCKER_NAME)
	local blocker: BasePart
	if existingBlocker == nil then
		local part = Instance.new("Part")
		part.Name = COLLISION_CONFIG.ROOF_BLOCKER_NAME
		part.Parent = gameMap
		blocker = part
	elseif existingBlocker:IsA("BasePart") then
		blocker = existingBlocker
	else
		error(
			`[ShieldGenerator] Expected {existingBlocker:GetFullName()} to be a BasePart, got {existingBlocker.ClassName}`,
			2
		)
	end
	local blockerHeight = COLLISION_CONFIG.ROOF_BLOCKER_HEIGHT_STUDS
	blocker.Anchored = true
	blocker.CanCollide = true
	blocker.CanQuery = false
	blocker.CanTouch = false
	blocker.CastShadow = false
	blocker.Transparency = 1
	blocker.Size = Vector3.new(COLLISION_CONFIG.SIZE.X, blockerHeight, COLLISION_CONFIG.SIZE.Z)
	blocker.CFrame = collision.CFrame * CFrame.new(0, (COLLISION_CONFIG.SIZE.Y + blockerHeight) / 2, 0)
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
	intake.Transparency = 1
	return intake
end

local function updateFuelIntakeTransform(visual: Model)
	local intake = getFuelIntake()
	local boundingBox, boundingSize = visual:GetBoundingBox()
	-- Keep every approach face reachable without pushing fuel through the visual.
	intake.Size = boundingSize + Vector3.one * (FUEL_INTAKE_CONFIG.BOUNDS_MARGIN_STUDS * 2)
	intake.CFrame = boundingBox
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
	for _, state in generatorReactivePartStates do
		local part = state.part
		if part:IsDescendantOf(visual) then
			if isActive then
				part.Color = state.color
				part.Material = state.material
			else
				local multiplier = POWER_REACTIVE_CONFIG.OFFLINE_COLOR_MULTIPLIER
				part.Color =
					Color3.new(state.color.R * multiplier, state.color.G * multiplier, state.color.B * multiplier)
				part.Material = POWER_REACTIVE_CONFIG.OFFLINE_MATERIAL
			end
		end
	end
	for _, state in generatorReactiveSoundStates do
		local sound = state.sound
		if sound:IsDescendantOf(visual) then
			if isActive and state.shouldPlayWhilePowered then
				if not sound.IsPlaying then
					sound:Play()
				end
			elseif sound.IsPlaying then
				sound:Stop()
			end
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
	if existing ~= nil and level > activeGeneratorVisualLevel then
		-- Model-local timing reuses construction without restarting opening readiness or its camera.
		visual:SetAttribute(CONSTRUCTION_CONFIG.GENERATOR_STARTED_AT_ATTRIBUTE, Workspace:GetServerTimeNow())
	end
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

local function resizeShieldVisual(visual: Model, targetScale: number, shouldTween: boolean, fromScale: number?)
	shieldScaleTweenRevision += 1
	local revision = shieldScaleTweenRevision
	visual:PivotTo(CFrame.new(getShieldCenter()) * visual:GetPivot().Rotation)

	if not shouldTween then
		visual:ScaleTo(targetScale)
		return
	end

	if fromScale ~= nil then
		visual:ScaleTo(fromScale)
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

local function getMaxHealth(): number
	return GeneratorHealthRules.GetMaxHealth(currentLevel, HEALTH.MAX_BY_LEVEL)
end

local function isCritical(): boolean
	return criticalEndsAtClock ~= nil
end

-- Powered: an active level with fuel, and not destroyed. Air, crafting and the grinder follow it.
local function isPowered(): boolean
	return ShieldFuelRules.IsActive(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL) and not isCritical()
end

local function publishHealth()
	Workspace:SetAttribute(HEALTH_ATTRIBUTES.HEALTH, generatorHealth)
	Workspace:SetAttribute(HEALTH_ATTRIBUTES.MAX_HEALTH, getMaxHealth())
	Workspace:SetAttribute(HEALTH_ATTRIBUTES.CRITICAL, isCritical())
	Workspace:SetAttribute(HEALTH_ATTRIBUTES.CRITICAL_ENDS_AT, if isCritical() then criticalEndsAtServerTime else 0)
end

local function applyReplicatedState(resizeShield: boolean)
	local marker = getGeneratorMarker()
	local visual = getShieldVisual()
	local presentationLevel = getPresentationLevel(currentLevel)
	-- One fixed air bubble at every level; there is no defence dome any more.
	local shieldRadius = OXYGEN_BUBBLE_RADIUS
	local isActive = isPowered()
	local firstActivation = isActive and not hasEverActivated
	if isActive then
		hasEverActivated = true
	end

	applyGeneratorLevelVisual(presentationLevel)
	applyGeneratorVisualPower(isActive)
	marker:SetAttribute("Level", currentLevel)
	marker:SetAttribute("FuelPercent", fuelPercent)
	marker:SetAttribute("RechargePercent", rechargePercent)
	marker:SetAttribute(
		"RestartRequired",
		ShieldFuelRules.IsRestartRequired(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL)
	)
	marker:SetAttribute("ShieldCenter", getShieldCenter())
	marker:SetAttribute("ShieldRadius", shieldRadius)
	marker:SetAttribute("IsActive", isActive)
	marker:SetAttribute(STARTUP_POWER_RESTORED_ATTRIBUTE_NAME, hasEverActivated)
	publishHealth()

	if resizeShield then
		local diameter = shieldRadius * 2
		local targetScale = shieldVisualBaseScale * diameter / shieldVisualBaseDiameter
		resizeShieldVisual(
			visual,
			targetScale,
			shieldScaleInitialized,
			if firstActivation then targetScale * SHIELD_RESIZE_TWEEN.STARTUP_SCALE_RATIO else nil
		)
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
	if lastPublishedIsActive == nil or lastPublishedIsActive ~= isActive then
		lastPublishedIsActive = isActive
		powerChanged:Fire(isActive, hasEverActivated)
	end
end

local function validateConfig()
	if
		STARTING_LEVEL < 0
		or FIRST_ACTIVE_LEVEL < 1
		or STARTING_LEVEL >= FIRST_ACTIVE_LEVEL
		or MAX_LEVEL < FIRST_ACTIVE_LEVEL
	then
		error("[ShieldGenerator] Generator level range is invalid", 2)
	end
	if type(CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE) == "table" then
		for enemyType, multiplier in CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE do
			if CORPSE_ITEM_TYPES[enemyType] ~= true or not isFinite(multiplier) or multiplier <= 0 then
				error(
					`[ShieldGenerator] GENERATOR.CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE.{enemyType} must name a corpse type and be positive`,
					2
				)
			end
		end
	end
	if
		not isFinite(FUEL_CREDIT_MULTIPLIER)
		or FUEL_CREDIT_MULTIPLIER <= 0
		or not isFinite(ORE_FUEL_CREDIT_MULTIPLIER)
		or ORE_FUEL_CREDIT_MULTIPLIER <= 0
		or not isFinite(CORPSE_FUEL_CREDIT_MULTIPLIER)
		or CORPSE_FUEL_CREDIT_MULTIPLIER <= 0
		or type(CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE) ~= "table"
		or type(FUEL_INTAKE_CONFIG.BLOCK_NEAR_ENEMIES) ~= "boolean"
		or not isFinite(ONBOARDING_FUEL_REQUIREMENT)
		or ONBOARDING_FUEL_REQUIREMENT <= 0
		or not isFinite(RESTART_FUEL_REQUIREMENT)
		or RESTART_FUEL_REQUIREMENT <= 0
		or not isFinite(INITIAL_FUEL_PERCENT)
		or INITIAL_FUEL_PERCENT < MIN_FUEL_PERCENT
		or INITIAL_FUEL_PERCENT > MAX_FUEL_PERCENT
		or not isFinite(LEVEL_UP_FUEL_PERCENT)
		or LEVEL_UP_FUEL_PERCENT <= MIN_FUEL_PERCENT
		or LEVEL_UP_FUEL_PERCENT > MAX_FUEL_PERCENT
		or not isFinite(RESTART_FUEL_PERCENT)
		or RESTART_FUEL_PERCENT <= MIN_FUEL_PERCENT
		or RESTART_FUEL_PERCENT > MAX_FUEL_PERCENT
	then
		error("[ShieldGenerator] Onboarding requirement or fuel percentages are invalid", 2)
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
		or type(POWER_REACTIVE_ATTRIBUTE_NAME) ~= "string"
		or POWER_REACTIVE_ATTRIBUTE_NAME == ""
		or type(STARTUP_POWER_RESTORED_ATTRIBUTE_NAME) ~= "string"
		or STARTUP_POWER_RESTORED_ATTRIBUTE_NAME == ""
		or type(VISUAL_CONFIG.TEMPLATE_NAMES_BY_LEVEL) ~= "table"
	then
		error("[ShieldGenerator] Generator visual configuration is invalid", 2)
	end
	if
		type(POWER_REACTIVE_CONFIG) ~= "table"
		or typeof(POWER_REACTIVE_CONFIG.OFFLINE_MATERIAL) ~= "EnumItem"
		or not isFinite(POWER_REACTIVE_CONFIG.OFFLINE_COLOR_MULTIPLIER)
		or POWER_REACTIVE_CONFIG.OFFLINE_COLOR_MULTIPLIER < 0
		or POWER_REACTIVE_CONFIG.OFFLINE_COLOR_MULTIPLIER > 1
	then
		error("[ShieldGenerator] Generator power-reactive presentation configuration is invalid", 2)
	end
	local intakeMargin = FUEL_INTAKE_CONFIG.BOUNDS_MARGIN_STUDS
	if
		type(FUEL_INTAKE_CONFIG.NAME) ~= "string"
		or FUEL_INTAKE_CONFIG.NAME == ""
		or not isFinite(intakeMargin)
		or intakeMargin <= 0
		or type(FUEL_INTAKE_CONFIG.ENEMY_BLOCK_RADIUS_STUDS) ~= "number"
		or not isFinite(FUEL_INTAKE_CONFIG.ENEMY_BLOCK_RADIUS_STUDS)
		or FUEL_INTAKE_CONFIG.ENEMY_BLOCK_RADIUS_STUDS <= 0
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
		or not isFinite(SHIELD_RESIZE_TWEEN.STARTUP_SCALE_RATIO)
		or SHIELD_RESIZE_TWEEN.STARTUP_SCALE_RATIO <= 0
		or SHIELD_RESIZE_TWEEN.STARTUP_SCALE_RATIO > 1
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

	for level = FIRST_ACTIVE_LEVEL, MAX_LEVEL do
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
			or level < FIRST_ACTIVE_LEVEL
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
	return GrinderIntakeRules.IsInside(position, hitbox.CFrame, hitbox.Size)
end

local function hasFuelBlockingEnemy(): boolean
	if not FUEL_INTAKE_CONFIG.BLOCK_NEAR_ENEMIES then
		return false
	end
	local generatorPosition = getShieldCenter()
	local shieldRadius = WorldGeometry.GetPhysicalShieldRadius(getPresentationLevel(currentLevel))
	for _, instance in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		if
			not instance:IsA("Model")
			or not instance:IsDescendantOf(Workspace)
			or instance:GetAttribute("EnemyDead") == true
		then
			continue
		end
		local humanoid = instance:FindFirstChildOfClass("Humanoid")
		if
			humanoid ~= nil
			and humanoid.Health > 0
			and EnemyGeneratorFocusRules.IsFuelBlockingThreat(
				instance:GetPivot().Position,
				generatorPosition,
				shieldRadius,
				FUEL_INTAKE_CONFIG.ENEMY_BLOCK_RADIUS_STUDS
			)
		then
			return true
		end
	end
	return false
end

function ShieldGenerator.IsFuelIntakeBlocked(): boolean
	return hasFuelBlockingEnemy()
end

local function notifyRejectedFuelAttempt(item: BasePart)
	if item:GetAttribute("State") ~= "World" then
		return
	end
	local player = WorldItemSystem.GetLastInteractor(item)
	local revision = item:GetAttribute("Revision")
	if player == nil or not RunState.IsPlayerAliveInRun(player) or type(revision) ~= "number" then
		return
	end
	if lastRejectedRevisionByItem[item] == revision then
		return
	end
	-- A suppressed attempt stays suppressed; the intake scan must not replay it later.
	lastRejectedRevisionByItem[item] = revision
	local now = os.clock()
	if
		now - (lastFuelRejectionAtByPlayer[player] or -math.huge)
		< FUEL_INTAKE_CONFIG.REJECTION_NOTICE_COOLDOWN_SECONDS
	then
		return
	end
	lastFuelRejectionAtByPlayer[player] = now
	local sent, message = pcall(Packets.GeneratorFuelRejected.sendTo, {
		reason = Network.GeneratorFuelRejectionReason.NearbyAliens,
	}, player)
	if not sent and not warnedFuelRejectionSendFailure then
		warnedFuelRejectionSendFailure = true
		warn(`[ShieldGenerator] Could not explain rejected fuel: {message}`)
	end
end

local function isTakingFuel(): boolean
	return RunOpeningRules.CanAcceptFuel(Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE))
		and RunState.IsActive()
		and ShieldFuelRules.CanAcceptFuel(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL, MAX_LEVEL, MAX_FUEL_PERCENT)
end

local function getFuelCredit(itemType: unknown, fuelValue: number, interactor: Player?): number
	local fuelMultiplier = if interactor then ClassState.GetModifier(interactor, "generatorFuelCreditMultiplier") else 1
	local sourceMultiplier = if type(itemType) == "string" and ORE_PICKUP_ITEM_TYPES[itemType] == true
		then ORE_FUEL_CREDIT_MULTIPLIER
		elseif
			type(itemType) == "string" and CORPSE_ITEM_TYPES[itemType] == true
		then CORPSE_FUEL_CREDIT_MULTIPLIER_BY_TYPE[itemType] or CORPSE_FUEL_CREDIT_MULTIPLIER
		else 1
	return fuelValue * fuelMultiplier * FUEL_CREDIT_MULTIPLIER * sourceMultiplier
end

-- handFed: a player dropped it into the intake from their bracelet, which counts as a crew pickup.
local function tryConsumeFuelItem(instance: Instance, overlapConfirmed: boolean, handFed: boolean?): boolean
	if not isTakingFuel() then
		return false
	end

	local item = WorldItemSystem.ResolveItemHandle(instance)
	if item == nil then
		return false
	end
	if handFed ~= true and item:GetAttribute(GameConfig.RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME) == true then
		local revision = item:GetAttribute("Revision")
		-- Nearby raid deaths may land inside the all-sides intake. Require a crew
		-- pickup before those corpses can complete the opening refueling lesson.
		if type(revision) ~= "number" or revision <= 0 then
			return false
		end
	end
	local fuelValue = WorldItemSystem.GetFuelValue(item)
	if fuelValue == nil or not isFinite(fuelValue) or fuelValue <= 0 then
		return false
	end
	local itemType = item:GetAttribute("ItemType")
	-- The authored volumes overlap, so the Grinder owns grindable items within its visual capture guide.
	if type(itemType) == "string" and isInsideGrinderCapture(item, itemType) then
		return false
	end
	if not overlapConfirmed and not overlapsFuelIntake(item) then
		return false
	end
	if hasFuelBlockingEnemy() then
		notifyRejectedFuelAttempt(item)
		return false
	end
	local lastInteractor = WorldItemSystem.GetLastInteractor(item)
	local creditedFuelValue = getFuelCredit(itemType, fuelValue, lastInteractor)
	if not canAcceptFuelAmount(creditedFuelValue) then
		return false
	end

	local consumedPosition = item.Position
	local consumedFuelValue = WorldItemSystem.ConsumeFuelItem(item)
	if consumedFuelValue == nil then
		return false
	end
	ShieldGenerator.AddFuel(creditedFuelValue)
	fuelAccepted:Fire(lastInteractor, if type(itemType) == "string" then itemType else "", creditedFuelValue, item)
	if lastInteractor ~= nil then
		OnboardingAnalyticsSystem.RecordMilestone(lastInteractor, "FirstFuelAccepted")
		TutorialProgressSystem.RecordAcceptedAction(lastInteractor, "DeliverFuel", {
			amount = creditedFuelValue,
			itemType = if type(itemType) == "string" then itemType else "",
		})
	end
	local sent, message = pcall(Packets.GeneratorFuelBurst.sendToAll, {
		position = consumedPosition,
	})
	if not sent and not warnedFuelBurstSendFailure then
		warnedFuelBurstSendFailure = true
		warn(`[ShieldGenerator] Accepted fuel, but its presentation packet failed: {message}`)
	end
	return true
end

local function consumeOverlappingFuelItems()
	if
		not RunState.IsActive()
		or not ShieldFuelRules.CanAcceptFuel(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL, MAX_LEVEL, MAX_FUEL_PERCENT)
	then
		return
	end

	local intake = getFuelIntake()
	for _, item in Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, worldItemOverlapParams) do
		if
			not ShieldFuelRules.CanAcceptFuel(
				currentLevel,
				fuelPercent,
				FIRST_ACTIVE_LEVEL,
				MAX_LEVEL,
				MAX_FUEL_PERCENT
			)
		then
			return
		end
		tryConsumeFuelItem(item, true)
	end
end

-- Where a bracelet drop aimed at the generator enters the fuel intake, or nil to drop it
-- normally. SackSystem restores the item there and ConsumeHandFedItem takes it at once, so a
-- corpse too big to set down beside the generator still goes in.
function ShieldGenerator.ResolveHandFeedPosition(player: Player, itemType: string, fuelValue: number): Vector3?
	if not isTakingFuel() or not isFinite(fuelValue) or fuelValue <= 0 or hasFuelBlockingEnemy() then
		return nil
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local collision = generatorCollision
	if character == nil or root == nil or not root:IsA("BasePart") or collision == nil then
		return nil
	end
	local look = root.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if not isFinite(forward.Magnitude) or forward.Magnitude <= 1e-5 then
		return nil
	end
	forward = forward.Unit
	-- The same hand height and reach as an ordinary drop, facing the generator's body.
	local origin = root.Position + Vector3.new(0, WORLD_ITEMS_CONFIG.DROP_ORIGIN_UP_STUDS, 0)
	local intake = getFuelIntake()
	local position = WorldItemPlacementRules.ResolveFacingEntry(
		origin,
		forward,
		WORLD_ITEMS_CONFIG.DROP_DISTANCE,
		intake.CFrame,
		intake.Size,
		collision.CFrame,
		collision.Size
	)
	if position == nil then
		return nil
	end
	local path = position - origin
	if path.Magnitude > 1e-5 then
		handFeedRaycastParams.FilterDescendantsInstances = { character, WorldItemSystem.GetWorldItemsContainer() }
		if Workspace:Raycast(origin, path, handFeedRaycastParams) ~= nil then
			return nil
		end
	end
	if
		isGrinderCapturePosition(position, itemType)
		or not canAcceptFuelAmount(getFuelCredit(itemType, fuelValue, player))
	then
		return nil
	end
	return position
end

-- Takes an item restored at ResolveHandFeedPosition; it must overlap the intake like any other.
function ShieldGenerator.ConsumeHandFedItem(item: BasePart): boolean
	return tryConsumeFuelItem(item, false, true)
end

local function getShieldRawCapacity(level: number): number
	if level == MAX_LEVEL then
		return MAX_LEVEL_SHIELD_RAW_CAPACITY
	end
	return getLevelConfig(level).fuelRequirement
end

function ShieldGenerator.AddFuel(amount: number): boolean
	if not RunOpeningRules.CanAcceptFuel(Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)) then
		return false
	end
	if not isFinite(amount) or amount <= 0 or hasFuelBlockingEnemy() then
		return false
	end
	if not canAcceptFuelAmount(amount) then
		return false
	end

	if not hasAcceptedFuel then
		hasAcceptedFuel = true
	end
	if ShieldFuelRules.IsRestartRequired(currentLevel, fuelPercent, FIRST_ACTIVE_LEVEL) then
		-- A restart credits exactly the fuel paid, not a share of the bar, so running dry on
		-- purpose is never the cheapest way to fuel the generator.
		local nextCharge, restoredFuel, restarted = ShieldFuelRules.ResolveRestartAddition(
			rechargePercent,
			amount,
			RESTART_FUEL_REQUIREMENT,
			MAX_FUEL_PERCENT,
			GeneratorHealthRules.ResolveRestartFuelPercent(
				RESTART_FUEL_REQUIREMENT,
				getShieldRawCapacity(currentLevel),
				MAX_FUEL_PERCENT
			)
		)
		rechargePercent = if restarted then 0 else nextCharge
		fuelPercent = restoredFuel
		applyReplicatedState(false)
		return true
	end
	local nextLevel, nextFuelPercent, leveledUp = ShieldFuelRules.ResolveAddition(
		currentLevel,
		fuelPercent,
		amount,
		getFuelRequirement(currentLevel),
		MAX_FUEL_PERCENT,
		LEVEL_UP_FUEL_PERCENT,
		MAX_LEVEL
	)
	currentLevel = nextLevel
	fuelPercent = nextFuelPercent
	if leveledUp then
		-- A level-up heals the generator to its new maximum, which also ends Life Support Critical.
		generatorHealth = getMaxHealth()
		local endedCritical = isCritical()
		criticalEndsAtClock = nil
		applyReplicatedState(true)
		if endedCritical then
			criticalChanged:Fire(false)
		end
		levelChanged:Fire(currentLevel)
		if currentLevel == FIRST_ACTIVE_LEVEL then
			TutorialProgressSystem.RecordSharedAction("UpgradeGenerator")
			OnboardingAnalyticsSystem.RecordSharedMilestone("ShieldRestored")
		end
		return true
	end

	applyReplicatedState(false)
	return true
end

-- An alien hit on the generator. It removes generator health, never fuel; health 0 starts
-- Life Support Critical. The name stays so EnemySystem and EnemyProjectileSystem keep calling it.
function ShieldGenerator.DamageShield(amount: number): number
	if
		not RunState.IsActive()
		or currentLevel < FIRST_ACTIVE_LEVEL
		or isCritical()
		or not isFinite(amount)
		or amount <= 0
	then
		return 0
	end
	local nextHealth, removed = GeneratorHealthRules.ApplyDamage(
		generatorHealth,
		amount,
		getLevelConfig(currentLevel).enemyShieldDamageMultiplier or 1
	)
	if removed <= 0 then
		return 0
	end
	generatorHealth = nextHealth
	lastShieldDamageAt = os.clock()
	if GeneratorHealthRules.IsDestroyed(generatorHealth) then
		generatorHealth = 0
		criticalEndsAtClock = os.clock() + HEALTH.CRITICAL_SECONDS
		criticalEndsAtServerTime = Workspace:GetServerTimeNow() + HEALTH.CRITICAL_SECONDS
		applyReplicatedState(false)
		criticalChanged:Fire(true)
		return removed
	end
	applyReplicatedState(false)
	return removed
end

-- Adds `amount` health (already a share of the maximum), ending Life Support Critical once the
-- recover share is back. Returns the health added.
local function applyRepairAmount(amount: number): number
	local maxHealth = getMaxHealth()
	local nextHealth, added = GeneratorHealthRules.ApplyRepair(generatorHealth, maxHealth, amount, 1)
	if added <= 0 then
		return 0
	end
	generatorHealth = nextHealth
	local recovered = isCritical()
		and GeneratorHealthRules.HasRecovered(generatorHealth, maxHealth, HEALTH.CRITICAL_RECOVER_PERCENT)
	if recovered then
		criticalEndsAtClock = nil
	end
	applyReplicatedState(false)
	if recovered then
		criticalChanged:Fire(false)
	end
	return added
end

-- `seconds` of bare-hands repair (the Repair prompt): REPAIR_PERCENT_PER_SECOND_HANDS of the
-- maximum per second. The Repair Hammer swings through RepairGeneratorByPercent instead.
function ShieldGenerator.RepairGenerator(_player: Player, seconds: number): number
	if not RunState.IsActive() or currentLevel < FIRST_ACTIVE_LEVEL or not isFinite(seconds) or seconds <= 0 then
		return 0
	end
	return applyRepairAmount(HEALTH.REPAIR_PERCENT_PER_SECOND_HANDS * getMaxHealth() / 100 * seconds)
end

-- One Repair Hammer swing: `percentOfMax` of the current level's maximum
-- (HELD_TOOLS.HAMMER.REPAIR_PERCENT_PER_SWING; GeneratorRepairSystem checks the swing first).
function ShieldGenerator.RepairGeneratorByPercent(percentOfMax: number): number
	if
		not RunState.IsActive()
		or currentLevel < FIRST_ACTIVE_LEVEL
		or not isFinite(percentOfMax)
		or percentOfMax <= 0
	then
		return 0
	end
	return applyRepairAmount(percentOfMax * getMaxHealth() / 100)
end

-- Studio debug only (StudioDebugHook's SetFuel, gated there): sets the current level's bar to a
-- percent. 0 leaves it needing a restart, as running dry does. Refused before the first level.
function ShieldGenerator.StudioSetFuelPercent(percent: number): boolean
	if
		not RunState.IsActive()
		or currentLevel < FIRST_ACTIVE_LEVEL
		or not isFinite(percent)
		or percent < MIN_FUEL_PERCENT
		or percent > MAX_FUEL_PERCENT
	then
		return false
	end
	fuelPercent = percent
	if percent > MIN_FUEL_PERCENT then
		rechargePercent = 0
	end
	applyReplicatedState(false)
	return true
end

-- The total raw fuel per second that latched aliens take. It is applied with the passive drain,
-- under the same limits: an active level (the max level included), fuel left, and a normal run.
function ShieldGenerator.SetEnemyFuelDrain(rawUnitsPerSecond: number)
	enemyFuelDrainPerSecond = if isFinite(rawUnitsPerSecond) then math.max(0, rawUnitsPerSecond) else 0
end

function ShieldGenerator.GetHealth(): number
	return generatorHealth
end

function ShieldGenerator.GetMaxHealth(): number
	return getMaxHealth()
end

function ShieldGenerator.IsCritical(): boolean
	return isCritical()
end

-- There is no defence dome: aliens are never stopped at, or sent to attack, a shield surface.
function ShieldGenerator.IsBarrierActive(): boolean
	return false
end

function ShieldGenerator.OnCriticalChanged(callback: (boolean) -> ())
	return criticalChanged.Event:Connect(callback)
end

function ShieldGenerator.GetFuelIntakeCFrame(): CFrame?
	return if fuelIntake and fuelIntake.Parent then fuelIntake.CFrame else nil
end

function ShieldGenerator.GetLevel(): number
	return currentLevel
end

function ShieldGenerator.GetFuelPercent(): number
	return fuelPercent
end

function ShieldGenerator.IsActive(): boolean
	return isPowered()
end

function ShieldGenerator.HasEverActivated(): boolean
	return hasEverActivated
end

function ShieldGenerator.GetShieldCenter(): Vector3
	return getShieldCenter()
end

-- The fixed air bubble's radius. Raid landing geometry adds its own clearance to it.
function ShieldGenerator.GetShieldRadius(): number
	return OXYGEN_BUBBLE_RADIUS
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

function ShieldGenerator.OnPowerChanged(callback: (boolean, boolean) -> ())
	return powerChanged.Event:Connect(callback)
end

function ShieldGenerator.OnFuelAccepted(callback: (Player?, string, number, BasePart) -> ())
	return fuelAccepted.Event:Connect(callback)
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
	generatorCollision = configureGeneratorCollision(gameMap, visualAnchor)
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
	table.clear(generatorReactivePartStates)
	table.clear(generatorReactiveSoundStates)
	shieldVisual = visual
	shieldOrigin = origin
	currentLevel = STARTING_LEVEL
	fuelPercent = INITIAL_FUEL_PERCENT
	rechargePercent = 0
	lastShieldDamageAt = -math.huge
	generatorHealth = 0
	criticalEndsAtClock = nil
	Workspace:SetAttribute(HEALTH_ATTRIBUTES.RUN_END_REASON, nil)
	hasEverActivated = false
	hasAcceptedFuel = false
	enemyFuelDrainPerSecond = 0
	lastPublishedIsActive = nil
	applyReplicatedState(true)

	worldItemOverlapParams.FilterDescendantsInstances = { WorldItemSystem.GetWorldItemsContainer() }
	intake.Touched:Connect(function(otherPart)
		tryConsumeFuelItem(otherPart, true)
	end)
	WorldItemSystem.OnItemReleased(function(_player: Player, item: BasePart, _position: Vector3, reason: number)
		if reason ~= Network.DragReason.None then
			local revision = item:GetAttribute("Revision")
			if type(revision) == "number" then
				lastRejectedRevisionByItem[item] = revision
			end
			return
		end
		tryConsumeFuelItem(item, false)
	end)
	WorldItemSystem.ConnectDragPositionChanged(
		function(_player: Player, draggedItem: BasePart, position: Vector3, _unobstructedPosition: Vector3)
			local itemType = draggedItem:GetAttribute("ItemType")
			if type(itemType) == "string" and isGrinderCapturePosition(position, itemType) then
				return
			end
			tryConsumeFuelItem(draggedItem, false)
		end
	)
end

-- One drain-loop step: fuel drain (every active level, level 5 included), level-5 health
-- regeneration while powered, and the Life Support Critical deadline. Start calls it every
-- DRAIN_INTERVAL_SECONDS; it is a named function so the fuel tests can run it.
local function runDrainTick(): ()
	if not RunState.IsActive() then
		return
	end
	if
		currentLevel >= FIRST_ACTIVE_LEVEL
		and currentLevel <= MAX_LEVEL
		and fuelPercent > MIN_FUEL_PERCENT
		and RunOpeningRules.ShouldDrainGeneratorFuel(Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE))
	then
		local drain = getLevelConfig(currentLevel).drainPercentPerSecond * DRAIN_INTERVAL_SECONDS
		fuelPercent = ShieldFuelRules.ResolveRawDrain(
			currentLevel,
			math.max(MIN_FUEL_PERCENT, fuelPercent - drain),
			enemyFuelDrainPerSecond * DRAIN_INTERVAL_SECONDS,
			getFuelRequirement(currentLevel),
			FIRST_ACTIVE_LEVEL,
			MAX_LEVEL,
			MIN_FUEL_PERCENT,
			MAX_FUEL_PERCENT
		)
		applyReplicatedState(false)
	end
	-- Level 5 regenerates generator health after a quiet spell (it used to regenerate fuel),
	-- only while powered: a generator out of fuel doesn't heal itself.
	if
		currentLevel == MAX_LEVEL
		and isPowered()
		and generatorHealth < getMaxHealth()
		and os.clock() - lastShieldDamageAt >= HEALTH.REGEN_DELAY_SECONDS
	then
		generatorHealth = GeneratorHealthRules.ApplyRepair(
			generatorHealth,
			getMaxHealth(),
			HEALTH.REGEN_PER_SECOND,
			DRAIN_INTERVAL_SECONDS
		)
		applyReplicatedState(false)
	end
	-- Life Support Critical ran out before the crew repaired the generator.
	local endsAt = criticalEndsAtClock
	if endsAt ~= nil and RunState.IsCinematicActive() then
		-- Repairs are blocked during a cinematic, so the countdown waits for it.
		criticalEndsAtClock = endsAt + DRAIN_INTERVAL_SECONDS
		criticalEndsAtServerTime += DRAIN_INTERVAL_SECONDS
		publishHealth()
	elseif endsAt ~= nil and GeneratorHealthRules.HasCriticalExpired(os.clock(), endsAt) then
		if GeneratorHealthRules.HasRecovered(generatorHealth, getMaxHealth(), HEALTH.CRITICAL_RECOVER_PERCENT) then
			-- Backstop: health came back by another path; recover instead of losing.
			criticalEndsAtClock = nil
			applyReplicatedState(false)
			criticalChanged:Fire(false)
		else
			Workspace:SetAttribute(HEALTH_ATTRIBUTES.RUN_END_REASON, HEALTH.RUN_END_REASON_DESTROYED)
			RunState.EndRun("Lost")
		end
	end
end

function ShieldGenerator.Start()
	task.spawn(function()
		while true do
			task.wait(INTAKE_SCAN_INTERVAL_SECONDS)
			Workspace:SetAttribute(
				GameConfig.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME,
				RunState.IsActive() and hasFuelBlockingEnemy()
			)
			consumeOverlappingFuelItems()
		end
	end)

	while true do
		task.wait(DRAIN_INTERVAL_SECONDS)
		runDrainTick()
	end
end

return ShieldGenerator
