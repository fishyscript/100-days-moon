--!strict
-- Isolated art-review limits; not loaded by GameConfig or the production spawner.
return table.freeze({
	maxTiltDegrees = 18,
	maxSurfaceSlopeDegrees = 35,
	maximumSinkStuds = 1.25,
	maxSinkHeightRatio = 0.3,
	minExposedHeightRatio = 0.45,
	contactToleranceStuds = 0.015,
	testYawRadians = 0.71,
})
