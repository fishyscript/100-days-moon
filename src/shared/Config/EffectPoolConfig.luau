--!strict
-- Pooled effect playback (Shared.Modules.EffectPool). Per-layer look values stay on
-- the templates in ReplicatedStorage.Shared.EffectTemplates (tools/vfx/).

return table.freeze({
	TEMPLATES_FOLDER_NAME = "EffectTemplates",
	FOLDER_NAME = "EffectPool",
	-- Template root attributes.
	POOL_SIZE_ATTRIBUTE = "PoolSize",
	TINT_ATTRIBUTE = "Tint",
	DEFAULT_POOL_SIZE = 4,
	MAX_POOL_SIZE = 12,
	-- Effects farther than this from the camera are skipped.
	MAX_VIEW_DISTANCE = 260,
	-- Idle copies wait here, below the map and above FallenPartsDestroyHeight.
	PARK_HEIGHT = -400,
})
