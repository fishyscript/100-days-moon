--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CacheLootRules = require(ReplicatedStorage.Shared.Modules.CacheLootRules)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local Types = require(script.Parent.MapGenerationTypes)
local POIAssetRegistry = require(script.Parent.POIAssetRegistry)

type POIAssetMetadata = Types.POIAssetMetadata
type WorldManifest = Types.WorldManifest
type Registry = POIAssetRegistry.Registry

local POIContentValidator = {}

local POIS: any = GameConfig.POIS
local MAP = GameConfig.MAP_GENERATION

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function expectNonemptyString(value: any, path: string): string
	if type(value) ~= "string" or value == "" then
		error(`[POIContentValidator] {path} must be a non-empty string`, 3)
	end
	return value
end

local function expectArray(value: any, path: string): { any }
	if type(value) ~= "table" then
		error(`[POIContentValidator] {path} must be an array`, 3)
	end
	return value
end

local function expectTable(value: any, path: string): { [any]: any }
	if type(value) ~= "table" then
		error(`[POIContentValidator] {path} must be a table`, 3)
	end
	return value
end

local function claimSocket(claimed: { [string]: string }, socketName: string, path: string)
	local previousPath = claimed[socketName]
	if previousPath ~= nil then
		error(`[POIContentValidator] {path} duplicates socket {socketName} already used by {previousPath}`, 3)
	end
	claimed[socketName] = path
end

local function contains(values: { string }, wanted: string): boolean
	for _, value in values do
		if value == wanted then
			return true
		end
	end
	return false
end

local function expectSocket(asset: POIAssetMetadata, folderName: string, socketName: string, path: string)
	local sockets = asset.socketNamesByFolder[folderName]
	if sockets == nil or not contains(sockets, socketName) then
		error(
			`[POIContentValidator] {path} references missing socket {asset.assetName}.Sockets.{folderName}.{socketName}`,
			3
		)
	end
end

local function isRegisteredWorldItem(itemType: string): boolean
	if
		(GameConfig.CONSUMABLES :: any)[itemType] ~= nil
		or (GameConfig.GROUND_TOOLS :: any)[itemType] ~= nil
		or (GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[itemType] ~= nil
	then
		return true
	end
	for _, definition in GameConfig.MINING.RESOURCES :: any do
		for _, pickupItemType in definition.pickupItemTypes do
			if pickupItemType == itemType then
				return true
			end
		end
	end
	return false
end

local function validateLootProfile(
	profileId: string,
	rawProfile: any,
	asset: POIAssetMetadata,
	path: string,
	claimedLootSockets: { [string]: string }
)
	if type(rawProfile) ~= "table" then
		error(`[POIContentValidator] POIS.LOOT_PROFILES.{profileId} must be a table`, 3)
	end
	local spawnKind = expectNonemptyString(rawProfile.spawnKind, `POIS.LOOT_PROFILES.{profileId}.spawnKind`)
	local itemType = if spawnKind == "Cache"
		then ""
		else expectNonemptyString(rawProfile.itemType, `POIS.LOOT_PROFILES.{profileId}.itemType`)
	if spawnKind == "Cache" then
		local cacheId = expectNonemptyString(rawProfile.cacheId, `POIS.LOOT_PROFILES.{profileId}.cacheId`)
		local definition = GameConfig.CACHES.DEFINITIONS[cacheId]
		if definition == nil then
			error(`[POIContentValidator] Loot profile {profileId} references unknown cache {cacheId}`, 3)
		end
		CacheLootRules.ValidateDefinition(definition, function(kind: string, name: string): boolean
			if kind == "Consumable" then
				return (GameConfig.CONSUMABLES :: any)[name] ~= nil
			end
			return (GameConfig.GROUND_TOOLS :: any)[name] == nil and isRegisteredWorldItem(name)
		end)
	elseif spawnKind == "Consumable" then
		if (GameConfig.CONSUMABLES :: any)[itemType] == nil then
			error(`[POIContentValidator] Loot profile {profileId} references unknown consumable {itemType}`, 3)
		end
	elseif spawnKind == "LoadoutPickup" then
		if (GameConfig.GROUND_TOOLS :: any)[itemType] == nil then
			error(`[POIContentValidator] Loot profile {profileId} references unknown loadout pickup {itemType}`, 3)
		end
	elseif spawnKind == "WorldItem" then
		if not isRegisteredWorldItem(itemType) then
			error(`[POIContentValidator] Loot profile {profileId} references unknown world item {itemType}`, 3)
		end
	else
		error(`[POIContentValidator] Loot profile {profileId} has unsupported spawnKind {spawnKind}`, 3)
	end
	-- Held loot waits for POILootSystem.Release (the Alien Nest's cache, until its core dies).
	if rawProfile.heldUntilReleased ~= nil and type(rawProfile.heldUntilReleased) ~= "boolean" then
		error(`[POIContentValidator] POIS.LOOT_PROFILES.{profileId}.heldUntilReleased must be a boolean`, 3)
	end
	local socketNames = expectArray(rawProfile.socketNames, `POIS.LOOT_PROFILES.{profileId}.socketNames`)
	if #socketNames == 0 then
		error(`[POIContentValidator] Loot profile {profileId} must name at least one socket`, 3)
	end
	for index, rawSocketName in socketNames do
		local socketPath = `POIS.LOOT_PROFILES.{profileId}.socketNames[{index}]`
		local socketName = expectNonemptyString(rawSocketName, socketPath)
		claimSocket(claimedLootSockets, socketName, socketPath)
		expectSocket(asset, "LootSpawns", socketName, path)
	end
end

local function validateProfileForAsset(profileId: string, rawProfile: any, asset: POIAssetMetadata)
	local path = `POIS.CONTENT_PROFILES.{profileId}`
	rawProfile = expectTable(rawProfile, path)
	if #asset.socketNamesByFolder.Entrances == 0 then
		error(`[POIContentValidator] {asset.assetName}.Sockets.Entrances must contain at least one marker`, 3)
	end
	local activationRadius = rawProfile.encounterActivationRadiusStuds
		or MAP.CONTENT.DEFAULT_ENCOUNTER_ACTIVATION_RADIUS_STUDS
	if type(activationRadius) ~= "number" or not isFinite(activationRadius) or activationRadius <= 0 then
		error(`[POIContentValidator] {path}.encounterActivationRadiusStuds must be positive and finite`, 3)
	end

	local claimedEnemySockets: { [string]: string } = {}
	for index, rawEntry in expectArray(rawProfile.enemies, `{path}.enemies`) do
		local entryPath = `{path}.enemies[{index}]`
		local entry = expectTable(rawEntry, entryPath)
		local socketName = expectNonemptyString(entry.socketName, `{entryPath}.socketName`)
		local enemyType = expectNonemptyString(entry.enemyType, `{entryPath}.enemyType`)
		local enemyDefinition = (GameConfig.ENEMIES :: any)[enemyType]
		if
			type(enemyDefinition) ~= "table"
			or type(enemyDefinition.displayName) ~= "string"
			or type(enemyDefinition.templateName) ~= "string"
		then
			error(`[POIContentValidator] {path}.enemies[{index}] references unknown enemy {enemyType}`, 3)
		end
		claimSocket(claimedEnemySockets, socketName, `{entryPath}.socketName`)
		expectSocket(asset, "EnemySpawns", socketName, entryPath)
	end
	local claimedConsumableSockets: { [string]: string } = {}
	for index, rawEntry in expectArray(rawProfile.consumables, `{path}.consumables`) do
		local entryPath = `{path}.consumables[{index}]`
		local entry = expectTable(rawEntry, entryPath)
		local socketName = expectNonemptyString(entry.socketName, `{entryPath}.socketName`)
		local itemType = expectNonemptyString(entry.itemType, `{entryPath}.itemType`)
		if (GameConfig.CONSUMABLES :: any)[itemType] == nil then
			error(`[POIContentValidator] {path}.consumables[{index}] references unknown consumable {itemType}`, 3)
		end
		claimSocket(claimedConsumableSockets, socketName, `{entryPath}.socketName`)
		expectSocket(asset, "ConsumableSpawns", socketName, entryPath)
	end
	local claimedAstronautSockets: { [string]: string } = {}
	for index, rawEntry in expectArray(rawProfile.astronauts, `{path}.astronauts`) do
		local entryPath = `{path}.astronauts[{index}]`
		local entry = expectTable(rawEntry, entryPath)
		local socketName = expectNonemptyString(entry.socketName, `{entryPath}.socketName`)
		claimSocket(claimedAstronautSockets, socketName, `{entryPath}.socketName`)
		expectSocket(asset, "AstronautSpawns", socketName, entryPath)
	end
	local claimedLootProfiles: { [string]: string } = {}
	local claimedLootSockets: { [string]: string } = {}
	for index, rawProfileId in expectArray(rawProfile.lootProfileIds, `{path}.lootProfileIds`) do
		local profilePath = `{path}.lootProfileIds[{index}]`
		local lootProfileId = expectNonemptyString(rawProfileId, profilePath)
		local previousProfilePath = claimedLootProfiles[lootProfileId]
		if previousProfilePath ~= nil then
			error(
				`[POIContentValidator] {profilePath} duplicates loot profile {lootProfileId} already used by {previousProfilePath}`,
				3
			)
		end
		claimedLootProfiles[lootProfileId] = profilePath
		local lootProfile = POIS.LOOT_PROFILES[lootProfileId]
		if lootProfile == nil then
			error(`[POIContentValidator] {path}.lootProfileIds[{index}] references unknown profile {lootProfileId}`, 3)
		end
		validateLootProfile(lootProfileId, lootProfile, asset, path, claimedLootSockets)
	end
end

local function validatePreferredOreRegions(registry: Registry)
	local positionTolerance = MAP.ASSETS.POSITION_TOLERANCE_STUDS
	for index, rawDefinition in MAP.ORE_REGIONS do
		local definition: any = rawDefinition
		if definition.preferredPOIId ~= nil then
			local poiId =
				expectNonemptyString(definition.preferredPOIId, `MAP_GENERATION.ORE_REGIONS[{index}].preferredPOIId`)
			local socketName = expectNonemptyString(
				definition.preferredSocketName,
				`MAP_GENERATION.ORE_REGIONS[{index}].preferredSocketName`
			)
			local assets = registry.assetsByPOIId[poiId]
			if assets == nil or #assets == 0 then
				error(`[POIContentValidator] Preferred ore POI {poiId} has no validated variants`, 2)
			end
			for _, asset in assets do
				expectSocket(asset, "OreRegions", socketName, `MAP_GENERATION.ORE_REGIONS[{index}]`)
				local localCFrame = asset.socketLocalCFramesByFolder.OreRegions[socketName]
				local halfRegion = Vector2.new(definition.size.X, definition.size.Z) * 0.5
				local halfFootprint = asset.footprintSize * 0.5
				for _, localCorner in
					{
						Vector3.new(halfRegion.X, 0, halfRegion.Y),
						Vector3.new(halfRegion.X, 0, -halfRegion.Y),
						Vector3.new(-halfRegion.X, 0, halfRegion.Y),
						Vector3.new(-halfRegion.X, 0, -halfRegion.Y),
					}
				do
					local corner = localCFrame:PointToWorldSpace(localCorner)
					local horizontal = Vector2.new(corner.X, corner.Z)
					local outsideX = math.max(0, math.abs(corner.X) - halfFootprint.X)
					local outsideZ = math.max(0, math.abs(corner.Z) - halfFootprint.Y)
					if horizontal.Magnitude > asset.footprintRadius + positionTolerance then
						error(
							`[POIContentValidator] Ore region {definition.id} at {asset.assetName}.Sockets.OreRegions.{socketName} exceeds the POI placement radius`,
							2
						)
					end
					if
						Vector2.new(outsideX, outsideZ).Magnitude
						> MAP.TERRAIN.POI_PAD_BLEND_STUDS + positionTolerance
					then
						error(
							`[POIContentValidator] Ore region {definition.id} at {asset.assetName}.Sockets.OreRegions.{socketName} exceeds the Terrain apron`,
							2
						)
					end
				end
			end
		end
	end
end

function POIContentValidator.ValidateRegistry(registry: Registry)
	for _, poiId in POIS.ORDER do
		local definition = POIS.DEFINITIONS[poiId]
		local profileId = expectNonemptyString(definition.contentProfileId, `POIS.DEFINITIONS.{poiId}.contentProfileId`)
		local profile = POIS.CONTENT_PROFILES[profileId]
		if profile == nil then
			error(`[POIContentValidator] POIS.DEFINITIONS.{poiId} references missing content profile {profileId}`, 2)
		end
		for _, asset in registry.assetsByPOIId[poiId] do
			validateProfileForAsset(profileId, profile, asset)
			local emptyProfileId = definition.emptyRescueContentProfileId
			if emptyProfileId ~= nil then
				validateProfileForAsset(emptyProfileId, POIS.CONTENT_PROFILES[emptyProfileId], asset)
			end
		end
	end
	validatePreferredOreRegions(registry)
end

function POIContentValidator.ValidateManifest(manifest: WorldManifest)
	local astronautCount = 0
	local consumableCount = 0
	local seen: { [string]: boolean } = {}
	local counts: { [string]: number } = {}
	local rescueCounts: { [string]: number } = {}
	local rescueSites: { POIAllocationRules.POISitePoint } = {}
	for _, poi in manifest.pois do
		local ordinal = POIAllocationRules.GetOrdinal(poi.poiId, poi.instanceId)
		if seen[poi.instanceId] then
			error(`[POIContentValidator] Duplicate POI instance {poi.instanceId}`, 2)
		end
		seen[poi.instanceId] = true
		local profile = POIS.CONTENT_PROFILES[poi.contentProfileId]
		if profile == nil then
			error(`[POIContentValidator] Manifest POI {poi.instanceId} has unknown profile {poi.contentProfileId}`, 2)
		end
		table.insert(rescueSites, { poiId = poi.poiId, ordinal = ordinal, x = poi.x, z = poi.z })
		astronautCount += #profile.astronauts
		consumableCount += #profile.consumables
		counts[poi.poiId] = (counts[poi.poiId] or 0) + 1
		if #profile.astronauts > 0 then
			rescueCounts[poi.poiId] = (rescueCounts[poi.poiId] or 0) + 1
		end
	end
	for _, poiId in POIS.ORDER do
		local definition = POIS.DEFINITIONS[poiId]
		if (counts[poiId] or 0) ~= definition.minCount or (rescueCounts[poiId] or 0) ~= definition.rescueSiteCount then
			error(`[POIContentValidator] Manifest has incorrect placement or rescue-site counts for {poiId}`, 2)
		end
	end
	-- Placement counts are exact by now, so every rescue type has its full site set.
	local rescueOrdinalsByPOIId =
		POIAllocationRules.RescueOrdinalsByPOI(manifest.worldSeed, rescueSites, manifest.center)
	for index, poi in manifest.pois do
		local site = rescueSites[index]
		if
			poi.contentProfileId
			~= POIAllocationRules.GetContentProfileId(poi.poiId, site.ordinal, rescueOrdinalsByPOIId[poi.poiId])
		then
			error(`[POIContentValidator] POI {poi.instanceId} does not match its rescue-site selection`, 2)
		end
	end
	if astronautCount ~= MAP.CONTENT.ASTRONAUT_COUNT then
		error(
			`[POIContentValidator] Manifest produces {astronautCount} astronauts; expected {MAP.CONTENT.ASTRONAUT_COUNT}`,
			2
		)
	end
	if consumableCount ~= MAP.CONTENT.CONSUMABLE_COUNT then
		error(
			`[POIContentValidator] Manifest produces {consumableCount} consumables; expected {MAP.CONTENT.CONSUMABLE_COUNT}`,
			2
		)
	end
	-- MAP.CONTENT.MAX_LIVING_POI_ENEMIES is intentionally enforced at runtime.
	-- It is a simultaneous living-enemy cap, not a manifest socket cap; encounters
	-- above it remain Pending and refill as earlier POI enemies die.
end

return table.freeze(POIContentValidator)
