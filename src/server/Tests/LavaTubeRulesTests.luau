--!strict

-- The Lava Tube's contents (docs/specs/exploration-phase-2.md, build step 5): config validation, the
-- ore pocket (its sockets, rock ids, facing and room for the rocks), the Expedition cache in the
-- site's content, who the air pocket refills, and the third-person camera's distance inside.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local POIPlaceholderLayout = require(ReplicatedStorage.Shared.Modules.POIPlaceholderLayout)
local Rules = require(ReplicatedStorage.Shared.Modules.LavaTubeRules)

local LavaTubeRulesTests = {}

local CONFIG = GameConfig.LAVA_TUBE
local TUBE = GameConfig.EXPLORATION_PHASE_2.LAVA_TUBE
local PLACEHOLDER = TUBE.PLACEHOLDER
local RESOURCES = GameConfig.MAP_GENERATION.RESOURCES
local POIS: any = GameConfig.POIS
local GAMEPLAY_SOCKETS: { string } = PLACEHOLDER.REQUIRED_SOCKETS.GameplaySockets

-- The rocks' gameplay colliders, X x Z studs (ServerStorage.Assets.Resources, read from a saved game
-- place): every stage from the deposit class's starting size down, since OreSpawner checks each.
local COLLIDER_FOOTPRINTS: { [string]: { [string]: { number } } } = {
	Veridite = { Small = { 4.91, 4.24 }, Standard = { 6.62, 5.69 } },
	Bismuth = { Small = { 5.69, 3.91 }, Standard = { 5.69, 3.91 } },
}
-- The chamber's inside (ExplorationPhase2Config's TUBE_SHELL): side walls at X = +-9, the shoulders
-- end at Z = 8, the end wall at Z = 28.
local CHAMBER = { halfWidth = 9, front = 8, back = 28 }

local function socketPosition(name: string): { number }?
	for _, socket in PLACEHOLDER.SOCKETS.GameplaySockets do
		if socket.name == name then
			return socket.position
		end
	end
	return nil
end

function LavaTubeRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, label: string): ()
		cases += 1
		assert(condition, `[LavaTubeRulesTests] {label}`)
	end

	-- Config
	local function validate(config: any): { string }
		return Rules.ValidateConfig(
			config,
			RESOURCES.DEFINITIONS :: any,
			RESOURCES.DEPOSIT_CLASSES :: any,
			GAMEPLAY_SOCKETS
		)
	end
	local errors = validate(CONFIG)
	check(#errors == 0, `real config validates: {table.concat(errors, "; ")}`)
	local function deepCopy(value: any): any
		if type(value) ~= "table" or getmetatable(value) ~= nil then
			return value
		end
		local copy = {}
		for key, child in value do
			copy[key] = deepCopy(child)
		end
		return copy
	end
	local function invalid(edit: (any) -> (), label: string)
		local copy = deepCopy(CONFIG)
		edit(copy)
		check(#validate(copy) > 0, `refuses {label}`)
	end
	invalid(function(c)
		c.AIR_POCKET.RADIUS_STUDS = 0
	end, "a zero radius")
	invalid(function(c)
		c.AIR_POCKET.CHECK_INTERVAL_SECONDS = 0 / 0
	end, "a NaN check interval")
	invalid(function(c)
		c.AIR_POCKET.USED_ATTRIBUTE = ""
	end, "an empty attribute name")
	invalid(function(c)
		c.ORE_POCKET.DEPOSITS[1].resourceType = "Unobtainium"
	end, "an unknown ore")
	invalid(function(c)
		c.ORE_POCKET.DEPOSITS[1].depositClass = "Huge"
	end, "an unknown deposit class")
	invalid(function(c)
		c.ORE_POCKET.DEPOSITS[2].socket = c.ORE_POCKET.DEPOSITS[1].socket
	end, "a socket used twice")
	invalid(function(c)
		c.ORE_POCKET.DEPOSITS[1].socket = "Ore_99"
	end, "a socket the site doesn't have")
	invalid(function(c)
		c.ORE_POCKET.DEPOSITS[1].socket = c.SOCKETS.AIR_POCKET
	end, "a rock on the air pocket")
	invalid(function(c)
		c.ORE_POCKET.DEPOSITS = {}
	end, "an empty pocket")
	invalid(function(c)
		c.ORE_POCKET.NODE_ID_PREFIX = "Lava/Tube"
	end, "a prefix with a separator in it")
	invalid(function(c)
		c.SOCKETS.AIR_POCKET = "Vent"
	end, "an air pocket socket the site doesn't have")
	invalid(function(c)
		c.CAMERA.MINIMUM_DISTANCE_STUDS = 0
	end, "a zero camera minimum")
	invalid(function(c)
		c.CAMERA.PADDING_STUDS = -1
	end, "a negative camera padding")
	invalid(function(c)
		c.VENT.HISS_LOOP = ""
	end, "a missing hiss loop name")
	invalid(function(c)
		c.VENT.HISS_ROLL_OFF_MAX_STUDS = c.VENT.HISS_ROLL_OFF_MIN_STUDS
	end, "a hiss roll-off that ends where it starts")
	invalid(function(c)
		c.VENT.HISS_FADE_SECONDS = 0 / 0
	end, "a NaN hiss fade")
	check(#Rules.ValidateConfig(nil, {}, {}, {}) > 0, "refuses a missing config")

	-- The spec's numbers: radius 6, every 0.5 s; six rocks, Veridite and Bismuth
	check(CONFIG.AIR_POCKET.RADIUS_STUDS == 6, "air pocket radius 6")
	check(CONFIG.AIR_POCKET.CHECK_INTERVAL_SECONDS == 0.5, "air pocket checked every 0.5 s")
	local deposits = CONFIG.ORE_POCKET.DEPOSITS
	check(#deposits == 6, "six rocks")
	local byType: { [string]: number } = {}
	for _, deposit in deposits do
		byType[deposit.resourceType] = (byType[deposit.resourceType] or 0) + 1
	end
	check((byType.Veridite or 0) > 0 and (byType.Bismuth or 0) > 0, "Veridite plus Bismuth")
	check((byType.Veridite or 0) + (byType.Bismuth or 0) == 6, "only Veridite and Bismuth")
	for _, deposit in deposits do
		local definition = RESOURCES.DEFINITIONS[deposit.resourceType]
		check(
			definition ~= nil and definition.firstReliableLevel <= TUBE.REVEAL_LEVEL,
			`{deposit.resourceType} is reliable by the tube's level`
		)
	end

	-- Rock ids: one per socket, named after the site and the socket
	check(
		Rules.PocketNodeId("LavaTube", "LavaTube_01", "Ore_03") == "LavaTube/LavaTube_01/Ore_03",
		"the rock id names the site and socket"
	)
	local ids: { [string]: boolean } = {}
	for _, deposit in deposits do
		local id = Rules.PocketNodeId(CONFIG.ORE_POCKET.NODE_ID_PREFIX, "LavaTube_01", deposit.socket)
		check(not ids[id], `rock id {id} is unique`)
		ids[id] = true
	end

	-- Facing: a socket turned yaw has LookVector (-sin yaw, 0, -cos yaw)
	for _, degrees in { 0, 37, 90, -90, 180, -135 } do
		local yaw = math.rad(degrees)
		local look = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
		local got = Rules.SocketYaw(look)
		local difference = math.abs(math.atan2(math.sin(got - yaw), math.cos(got - yaw)))
		check(difference < 1e-9, `a socket turned {degrees} degrees gives its yaw ({got})`)
	end
	check(Rules.SocketYaw(Vector3.new(0, 1, 0)) == 0, "a vertical LookVector gives 0")
	check(Rules.SocketYaw(Vector3.new(0 / 0, 0, 1)) == 0, "a NaN LookVector gives 0")

	-- Room for the rocks: inside the chamber walls, clear of each other, the cache and the air pocket,
	-- with a walkway down the middle
	type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }
	local rects: { Rect } = {}
	local cacheBox = POIPlaceholderLayout.GetCacheKeepOut(PLACEHOLDER)
	local airPocket = socketPosition(CONFIG.SOCKETS.AIR_POCKET)
	check(airPocket ~= nil, "the site has its air pocket socket")
	local innerRight, innerLeft = math.huge, -math.huge
	for _, deposit in deposits do
		local position = socketPosition(deposit.socket)
		check(position ~= nil, `{deposit.socket} is a site socket`)
		local footprint = COLLIDER_FOOTPRINTS[deposit.resourceType][deposit.depositClass]
		check(footprint ~= nil, `{deposit.resourceType} {deposit.depositClass} has a measured collider`)
		if position == nil or footprint == nil then
			continue
		end
		check(position[2] == 1 + 1, `{deposit.socket} stands a stud over the floor's top`)
		local rect: Rect = {
			minX = position[1] - footprint[1] * 0.5,
			maxX = position[1] + footprint[1] * 0.5,
			minZ = position[3] - footprint[2] * 0.5,
			maxZ = position[3] + footprint[2] * 0.5,
		}
		check(
			rect.minX > -CHAMBER.halfWidth and rect.maxX < CHAMBER.halfWidth,
			`{deposit.socket}'s rock clears the side walls`
		)
		check(
			rect.minZ > CHAMBER.front and rect.maxZ < CHAMBER.back,
			`{deposit.socket}'s rock clears the shoulders and end wall`
		)
		for index, other in rects do
			check(
				rect.maxX <= other.minX or rect.minX >= other.maxX or rect.maxZ <= other.minZ or rect.minZ >= other.maxZ,
				`{deposit.socket}'s rock clears rock {index}`
			)
		end
		-- The keep-out box's bounds in the site's frame (it is axis-aligned: Loot_01 faces +X).
		local extentX = math.abs(cacheBox.axisX.X) * cacheBox.halfX + math.abs(cacheBox.axisZ.X) * cacheBox.halfZ
		local extentZ = math.abs(cacheBox.axisX.Y) * cacheBox.halfX + math.abs(cacheBox.axisZ.Y) * cacheBox.halfZ
		check(
			rect.maxX <= cacheBox.x - extentX
				or rect.minX >= cacheBox.x + extentX
				or rect.maxZ <= cacheBox.z - extentZ
				or rect.minZ >= cacheBox.z + extentZ,
			`{deposit.socket}'s rock clears the cache and the space in front of it`
		)
		if airPocket ~= nil then
			check(
				not (
						airPocket[1] > rect.minX
						and airPocket[1] < rect.maxX
						and airPocket[3] > rect.minZ
						and airPocket[3] < rect.maxZ
					),
				`{deposit.socket}'s rock leaves the air pocket open`
			)
		end
		if position[1] > 0 then
			innerRight = math.min(innerRight, rect.minX)
		else
			innerLeft = math.max(innerLeft, rect.maxX)
		end
		table.insert(rects, rect)
	end
	check(innerRight - innerLeft >= 6, `a walkway of at least 6 studs between the rows ({innerRight - innerLeft})`)

	-- The cache: an Expedition cache at Loot_01, spawned (Sealed) once its level is reached
	local profile = POIS.CONTENT_PROFILES[POIS.DEFINITIONS[TUBE.POI_ID].contentProfileId]
	check(
		profile ~= nil and #profile.lootProfileIds == 1 and profile.lootProfileIds[1] == "ExpeditionCache",
		"the tube holds the Expedition cache"
	)
	local lootProfile = POIS.LOOT_PROFILES.ExpeditionCache
	check(
		lootProfile.spawnKind == "Cache"
			and lootProfile.cacheId == "ExpeditionCache"
			and #lootProfile.socketNames == 1
			and lootProfile.socketNames[1] == "Loot_01"
			and lootProfile.heldUntilReleased ~= true,
		"at Loot_01, not held"
	)
	check(GameConfig.CACHES.DEFINITIONS.ExpeditionCache ~= nil, "the Expedition cache is defined")
	check(#profile.enemies == 0 and #profile.consumables == 0 and #profile.astronauts == 0, "no POI guards or food")

	-- The air pocket
	local center = Vector3.new(10, 2, 10)
	local radius = CONFIG.AIR_POCKET.RADIUS_STUDS
	check(Rules.IsInAirPocket(Vector3.new(10, 4, 10), center, radius), "standing on the vent is inside")
	check(Rules.IsInAirPocket(Vector3.new(10 + radius, 2, 10), center, radius), "the edge is inside")
	check(not Rules.IsInAirPocket(Vector3.new(10 + radius + 0.01, 2, 10), center, radius), "just past it is outside")
	check(not Rules.IsInAirPocket(Vector3.new(10, 2 + 10.5, 10), center, radius), "on the roof above is outside")
	check(not Rules.IsInAirPocket(Vector3.new(0 / 0, 2, 10), center, radius), "a NaN position is outside")
	check(not Rules.IsInAirPocket(center, center, 0), "a zero radius holds nothing")
	check(Rules.ShouldRefill(false, 40, 100), "a part-empty tank refills")
	check(Rules.ShouldRefill(false, 0, 100), "an empty tank refills")
	check(not Rules.ShouldRefill(true, 40, 100), "once per run")
	check(not Rules.ShouldRefill(false, 100, 100), "a full tank doesn't spend it")
	check(not Rules.ShouldRefill(false, 0 / 0, 100), "a NaN tank doesn't")
	check(not Rules.ShouldRefill(false, "40", 100), "a forged tank doesn't")
	check(not Rules.ShouldRefill(false, 40, 0), "a zero maximum doesn't")
	-- The vent's hiss is a loop slot (blank until its take is picked), heard only around the chamber.
	local hiss = SoundCueConfig.LOOPS[CONFIG.VENT.HISS_LOOP]
	check(hiss ~= nil and type(hiss.assetId) == "string" and hiss.volume > 0, "the vent hiss has a loop slot")
	check(CONFIG.VENT.HISS_ROLL_OFF_MAX_STUDS <= 60, "the hiss stays a local sound")
	-- The AirPocketUsed event's value: the tank before the refill, as a whole percent.
	check(Rules.PercentOf(23, 45) == 51 and Rules.PercentOf(0, 45) == 0, "the tank as a percent")
	check(Rules.PercentOf(45, 45) == 100 and Rules.PercentOf(90, 45) == 100, "never over 100")
	check(Rules.PercentOf(-5, 45) == 0, "never under 0")
	check(Rules.PercentOf(0 / 0, 45) == 0 and Rules.PercentOf("23", 45) == 0, "a broken tank gives 0")
	check(Rules.PercentOf(23, 0) == 0 and Rules.PercentOf(23, nil) == 0, "a broken maximum gives 0")
	-- The radius reaches about a stud past the end wall, so the server also needs the roof overhead:
	-- from a root standing on the floor (about 3 studs up), the probe must reach the 11-stud roof.
	check(CONFIG.AIR_POCKET.ROOF_PROBE_STUDS >= 10, "the air pocket's roof probe reaches the roof")
	-- The cue plays near the vent: the refill happens within the radius of the socket, 2 studs off it.
	check(
		CONFIG.VENT.CUE_RANGE_STUDS >= CONFIG.AIR_POCKET.RADIUS_STUDS + 2,
		"the cue's range covers everywhere the refill can happen"
	)

	-- The camera inside
	local padding = CONFIG.CAMERA.PADDING_STUDS
	local minimum = CONFIG.CAMERA.MINIMUM_DISTANCE_STUDS
	check(Rules.ClampCameraDistance(12, nil, padding, minimum) == 12, "nothing in the way keeps the zoom")
	check(
		math.abs(Rules.ClampCameraDistance(12, 5, padding, minimum) - (5 - padding)) < 1e-9,
		"stops in front of the roof"
	)
	check(Rules.ClampCameraDistance(12, 0.2, padding, minimum) == minimum, "never closer than the minimum")
	check(Rules.ClampCameraDistance(4, 30, padding, minimum) == 4, "a hit beyond the camera changes nothing")
	check(Rules.ClampCameraDistance(0.3, 0.1, padding, minimum) == 0.3, "never pushed out past the zoom")
	check(Rules.ClampCameraDistance(12, 0 / 0, padding, minimum) == 12, "a NaN hit is ignored")
	check(Rules.ClampCameraDistance(0 / 0, 5, padding, minimum) == 0, "a NaN zoom gives 0")
	local spectatorMax = GameConfig.CAMERA.THIRD_PERSON_MAX_ZOOM_DISTANCE
	check(CONFIG.CAMERA.ROOF_PROBE_STUDS >= 10, "the roof probe reaches a 10-stud roof")
	check(spectatorMax > 10 - 1, "the spectator's zoom can reach the roof (why the rule exists)")

	return { casesTested = cases }
end

return LavaTubeRulesTests
