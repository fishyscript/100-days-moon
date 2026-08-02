--!strict

export type TerrainFeatureKind = "FlatBasin" | "ShallowCrater" | "LowRidge" | "ShallowTrench"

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
}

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

export type WorldManifest = {
	worldSeed: number,
	generationVersion: number,
	assetSetVersion: number,
	center: Vector2,
	raidDirections: { Vector2 },
	digest: string,
	terrainFeatures: { TerrainFeature },
	pois: { POIManifestEntry },
	oreRegions: { OreRegionManifestEntry },
}

return table.freeze({})
