--!strict

export type TerrainFeatureKind = "FlatBasin" | "ShallowCrater" | "LowRidge" | "ShallowTrench"
export type RockAssemblyType =
	"CraterEjecta"
	| "CompactRidge"
	| "RidgeFeature"
	| "LocalOutcrop"
	| "BoulderField"
	| "SightlineFormation"

-- Kept as a compatibility projection for systems that still consume the V2
-- feature list. V3 formations below are the authoritative geological model.
export type TerrainFeature = {
	id: string,
	kind: TerrainFeatureKind,
	x: number,
	z: number,
	radius: number,
	length: number,
	width: number,
	magnitude: number,
	rimHeight: number,
	yawRadians: number,
	formationId: string?,
	revealLevel: number?,
	sectorId: string?,
}

export type SectorDefinition = {
	id: string,
	index: number,
	startAngleRadians: number,
	centerAngleRadians: number,
	endAngleRadians: number,
	dominantRevealLevel: number,
	regionId: string,
}

export type FormationSocket = {
	id: string,
	formationId: string,
	habitat: string,
	-- Recovery witnesses may lock a socket to the one resource whose
	-- continuation contract created it. Generic authored sockets omit this.
	targetResourceType: string?,
	revealLevel: number,
	sectorId: string,
	x: number,
	z: number,
	yawRadians: number,
	slopeDegrees: number,
	standingRadiusStuds: number,
}

export type DecorationSocket = {
	id: string,
	formationId: string,
	family: string,
	revealLevel: number,
	sectorId: string,
	x: number,
	z: number,
	yawRadians: number,
	scale: number,
}

export type POISocket = {
	id: string,
	formationId: string,
	poiType: string,
	revealLevel: number,
	sectorId: string,
	x: number,
	z: number,
	yawRadians: number,
	maximumSlopeDegrees: number,
}

export type DecorationPlacement = {
	placementMode: "Surface" | "Chamber",
	x: number,
	y: number?,
	z: number,
	normal: Vector3?,
	yawRadians: number,
	scale: number,
	variantIndex: number,
	-- Natural surface rocks are assigned before digesting the manifest. Terrain
	-- stamps and authored chamber props intentionally leave these fields nil.
	rockCategory: string?,
	assemblyType: RockAssemblyType?,
	assemblyRole: string?,
}

export type SurfaceDecorOmission = {
	reason: "ResourceClearanceOccluded" | "PlacementConstraints" | "SelectionConstraints",
	witnessFamily: string?,
	witnessPlacements: { DecorationPlacement }?,
	witnessBlockerSourceSocketId: string?,
}

export type FormationEntry = {
	id: string,
	archetype: string,
	scaleClass: string,
	x: number,
	z: number,
	yawRadians: number,
	radius: number,
	length: number,
	width: number,
	depth: number,
	height: number,
	rimHeight: number,
	revealLevel: number,
	sectorId: string,
	parentFormationId: string?,
	profileVariant: string,
	profileParameters: { [string]: number },
	materialFamily: string,
	resourceSockets: { FormationSocket },
	decorationSockets: { DecorationSocket },
	surfaceDecorOmission: SurfaceDecorOmission?,
	poiSockets: { POISocket },
	navigationTags: { [string]: boolean },
}

export type RaidRoutePoint = {
	x: number,
	z: number,
	targetY: number,
}

export type RaidRoute = {
	id: string,
	directionIndex: number,
	revealLevel: number,
	widthStuds: number,
	points: { RaidRoutePoint },
	maximumSlopeDegrees: number,
	slopeValidated: boolean,
	obstructionStatus: string,
}

export type POIAssetMetadata = {
	poiId: string,
	variantId: string,
	assetName: string,
	footprintSize: Vector2,
	footprintRadius: number,
	socketNamesByFolder: { [string]: { string } },
	socketLocalCFramesByFolder: { [string]: { [string]: CFrame } },
}

export type POIManifestEntry = {
	instanceId: string,
	poiId: string,
	variantId: string,
	assetName: string,
	contentProfileId: string,
	revealLevel: number,
	localSeed: number,
	x: number,
	z: number,
	yawRadians: number,
	footprintSize: Vector2,
	footprintRadius: number,
	formationId: string?,
	placementSocketId: string?,
	terrainAdjustmentRadiusStuds: number?,
	-- false: the site sits on natural ground with no graded pad (the Crashed Probe). nil grades.
	gradesTerrain: boolean?,
	caveId: string?,
}

export type ResourceEntry = {
	id: string,
	openingCoal: boolean?,
	resourceType: string,
	depositClass: string,
	placementMode: "Surface" | "Chamber",
	sourceSocketId: string,
	caveId: string?,
	x: number,
	y: number?,
	z: number,
	normal: Vector3?,
	yawRadians: number,
	formationId: string,
	habitat: string,
	revealLevel: number,
	sectorId: string,
	guaranteed: boolean,
	yieldUnits: number,
	yieldMultiplier: number,
	slopeDegrees: number,
	standingRadiusStuds: number,
}

export type ResourceDemandSummary = {
	partySize: number,
	partySizeTier: string,
	sharedFuelRawDemand: number,
	targetFuelRawYield: number,
	perPlayerRecipeDemand: { [string]: number },
	guaranteedYieldByResource: { [string]: number },
	bonusYieldByResource: { [string]: number },
}

export type DecorationCluster = {
	id: string,
	assetFamily: string,
	formationId: string?,
	caveId: string?,
	revealLevel: number,
	sectorId: string,
	collisionClass: string,
	placements: { DecorationPlacement },
}

export type CaveCarveOperation = {
	kind: string,
	x: number,
	y: number,
	z: number,
	yawRadians: number,
	size: Vector3,
}

export type CaveResourceSocket = {
	id: string,
	resourceType: string,
	habitat: string,
	position: Vector3,
	normal: Vector3,
	yawRadians: number,
	standingPosition: Vector3,
	standingRadiusStuds: number,
}

export type CaveManifestEntry = {
	id: string,
	kind: string,
	formationId: string,
	revealLevel: number,
	sectorId: string,
	entranceX: number,
	entranceZ: number,
	entranceYawRadians: number,
	floorY: number,
	operations: { CaveCarveOperation },
	resourceSockets: { CaveResourceSocket },
	resourceSocketIds: { string },
	navigationValidated: boolean,
}

-- V2 compatibility data retained for legacy runtime publishers during
-- migration. Mining deposits are driven by ResourceEntry, not these regions.
export type OreRegionManifestEntry = {
	id: string,
	regionType: string,
	requiredLevel: number,
	x: number,
	z: number,
	yawRadians: number,
	size: Vector3,
	preferredPOIInstanceId: string?,
	preferredSocketName: string?,
}

export type OutcropManifestEntry = {
	id: string,
	biome: string,
	revealLevel: number,
	localSeed: number,
	x: number,
	y: number,
	z: number,
	normal: Vector3,
	yawRadians: number,
}

export type WorldManifest = {
	worldSeed: number,
	generationVersion: number,
	assetSetVersion: number,
	center: Vector2,
	partySize: number,
	partySizeTier: string,
	subsystemSeeds: { [string]: number },
	sectors: { SectorDefinition },
	raidDirections: { Vector2 },
	raidRoutes: { RaidRoute },
	digest: string,
	formations: { FormationEntry },
	terrainFeatures: { TerrainFeature },
	pois: { POIManifestEntry },
	resources: { ResourceEntry },
	resourceDemand: ResourceDemandSummary,
	decorationClusters: { DecorationCluster },
	caves: { CaveManifestEntry },
	oreRegions: { OreRegionManifestEntry },
	outcrops: { OutcropManifestEntry },
}

return table.freeze({})
