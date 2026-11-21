--!strict

-- The Lava Tube's contents (docs/specs/exploration-phase-2.md, "The Lava Tube"). The site itself
-- (placement, placeholder model, sockets) is ExplorationPhase2Config.LAVA_TUBE; LavaTubeSystem runs
-- the ore pocket and the air pocket from these numbers, LavaTubeRules holds the pure decisions, and
-- the client's LavaTubeVentController and LavaTubeCameraController read the rest. Exposed as
-- GameConfig.LAVA_TUBE. Nothing here runs without a tube in the world
-- (ExplorationPhase2Config.SITES_ENABLED). The cache is the site's content profile (POICatalog).

local LavaTubeConfig = {
	-- Sockets in the site model's Sockets.GameplaySockets folder (ExplorationPhase2Config.LAVA_TUBE).
	SOCKETS = {
		FOLDER = "GameplaySockets",
		AIR_POCKET = "AirPocket",
	},

	-- Six rocks at fixed sockets, registered with OreSpawner as site deposits when the site is bound
	-- (they appear with the rest of the level's ore and follow its level gate). Small deposits: the
	-- chamber is 18 x 20 studs and also holds the cache and the vent, and the Small colliders (Veridite
	-- 4.9 x 4.2, Bismuth 5.7 x 3.9 studs) leave a 6.8-stud walkway; a Standard Veridite rock's Medium
	-- stage is 6.6 x 5.7. One rock hides a Burrower while the Nest lives (BurrowerSystem's pocket).
	ORE_POCKET = {
		-- Every rock's NodeId is "<prefix>/<POIInstanceId>/<socket>".
		NODE_ID_PREFIX = "LavaTube",
		-- depositClass is a ResourceCatalog.DEPOSIT_CLASSES id (Small: 1 yield unit).
		DEPOSITS = {
			{ socket = "Ore_01", resourceType = "Veridite", depositClass = "Small" },
			{ socket = "Ore_02", resourceType = "Veridite", depositClass = "Small" },
			{ socket = "Ore_03", resourceType = "Veridite", depositClass = "Small" },
			{ socket = "Ore_04", resourceType = "Bismuth", depositClass = "Small" },
			{ socket = "Ore_05", resourceType = "Bismuth", depositClass = "Small" },
			{ socket = "Ore_06", resourceType = "Bismuth", depositClass = "Small" },
		},
	},

	-- The vent at the far end refills a living run player's oxygen to full, once per player per run,
	-- when their root comes within RADIUS_STUDS of the AirPocket socket (3D distance) with a tank that
	-- isn't full, under the tube's roof. Checked on the server every CHECK_INTERVAL_SECONDS once the
	-- site's level is reached.
	AIR_POCKET = {
		RADIUS_STUDS = 6,
		CHECK_INTERVAL_SECONDS = 0.5,
		-- Inside means a ray this long straight up from the root meets the site's Collision parts: the
		-- radius alone reaches about a stud past the end wall's outer face.
		ROOF_PROBE_STUDS = 16,
		-- On the Player, true once they have used it this run: their client dims the vent for them
		-- and plays AmbienceConfig.OXYGEN.REFILL_CUE when it turns true.
		USED_ATTRIBUTE = "LavaTubeAirPocketUsed",
	},

	-- The vent's look for a player who has used it (LavaTubeVentController, local only).
	VENT = {
		PART_NAME = "VentGlow",
		USED_COLOR = Color3.fromRGB(40, 66, 70),
		USED_MATERIAL = Enum.Material.SmoothPlastic,
		DIM_SECONDS = 0.3,
		DIM_EASING_STYLE = Enum.EasingStyle.Quad,
		DIM_EASING_DIRECTION = Enum.EasingDirection.Out,
		-- The refill cue plays only when the local character is this close to the vent: the attribute
		-- also turns true on a rejoin mid-run, far from the tube, where only the dimming applies.
		CUE_RANGE_STUDS = 12,
		-- The hiss loop (SoundCueConfig.LOOPS) on each vent while it still has air for this player: it
		-- fades out when they use the pocket and comes back with the next run.
		HISS_LOOP = "lava_vent_hiss",
		HISS_ROLL_OFF_MIN_STUDS = 4,
		HISS_ROLL_OFF_MAX_STUDS = 40,
		HISS_FADE_SECONDS = 0.6,
		-- Air leaking from the crack (a template in ReplicatedStorage.Shared.Assets.VFX,
		-- docs/assets/exploration-effects.md): its emitters are copied onto each vent glow part and
		-- run while the vent still has air for this player, alongside the hiss.
		AIR_EFFECT = "LavaTubeVentAir",
	},

	-- The third-person camera inside the tube (LavaTubeCameraController). Living players are in first
	-- person; a spectator's camera (Classic, CAMERA.THIRD_PERSON_*_ZOOM_DISTANCE) follows a teammate,
	-- and Roblox's occlusion ignores the tube (its visible rock doesn't collide and its colliders are
	-- invisible). While the camera's subject is under the tube's Collision parts, the camera is kept
	-- in front of the first Collision part between the subject and the camera.
	CAMERA = {
		-- How often the controller checks whether the subject is inside (binding the clamp only then).
		CHECK_SECONDS = 0.25,
		-- The subject is inside when a ray this long straight up from it meets the tube's Collision.
		ROOF_PROBE_STUDS = 16,
		-- The camera stops this far in front of the Collision part it would pass.
		PADDING_STUDS = 0.6,
		-- Never closer to the subject's focus than this.
		MINIMUM_DISTANCE_STUDS = 0.5,
	},
}

-- Plain tables only: Color3 and Enum values are left as they are (offline doubles are tables too).
local function deepFreeze(value: any): any
	if type(value) ~= "table" or table.isfrozen(value) or getmetatable(value) ~= nil then
		return value
	end
	for _, child in value do
		deepFreeze(child)
	end
	table.freeze(value)
	return value
end

return deepFreeze(LavaTubeConfig)
