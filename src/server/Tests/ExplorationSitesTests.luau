--!strict

-- Exploration phase 2's sites in world generation (docs/specs/exploration-phase-2.md, build step
-- 3): the Lava Tube and the Alien Nest catalog entries, their one flag (counts, hosts, MAX_TOTAL,
-- tapes and world versions), and the code-built placeholders (prefab bounds, sockets, budgets,
-- the cache's clear space from the floor it lands on, and a tube whose floor, walls and roof are
-- solid with an open mouth, solid jambs and a ramp up from the porch).
-- Placement itself is covered by tools/world-generation/manifest-sweep.mjs --sites on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POIAllocationRules = require(ReplicatedStorage.Shared.Modules.POIAllocationRules)
local POIPlaceholderLayout = require(ReplicatedStorage.Shared.Modules.POIPlaceholderLayout)
local TapeRules = require(ReplicatedStorage.Shared.Modules.TapeRules)

local ExplorationSitesTests = {}

local POIS: any = GameConfig.POIS
local PHASE_2 = GameConfig.EXPLORATION_PHASE_2
local MAP = GameConfig.MAP_GENERATION

type Box = { minimum: Vector3, maximum: Vector3 }

-- Colliders as axis-aligned boxes; the tube's are unrotated (checked below), so this is exact.
local function colliderBoxes(placeholder: POIPlaceholderLayout.Placeholder): { Box }
	local boxes: { Box } = {}
	for _, spec in placeholder.COLLIDERS do
		local minimum = Vector3.new(math.huge, math.huge, math.huge)
		local maximum = Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, corner in POIPlaceholderLayout.GetCorners(spec) do
			minimum =
				Vector3.new(math.min(minimum.X, corner.X), math.min(minimum.Y, corner.Y), math.min(minimum.Z, corner.Z))
			maximum =
				Vector3.new(math.max(maximum.X, corner.X), math.max(maximum.Y, corner.Y), math.max(maximum.Z, corner.Z))
		end
		table.insert(boxes, { minimum = minimum, maximum = maximum })
	end
	return boxes
end

local function isSolid(boxes: { Box }, x: number, y: number, z: number): boolean
	for _, box in boxes do
		if
			x >= box.minimum.X
			and x <= box.maximum.X
			and y >= box.minimum.Y
			and y <= box.maximum.Y
			and z >= box.minimum.Z
			and z <= box.maximum.Z
		then
			return true
		end
	end
	return false
end

-- Steps from (x, y, z) along (dx, dz) until a collider or the footprint's edge; true on a collider.
local function hitsWall(boxes: { Box }, half: Vector2, x: number, y: number, z: number, dx: number, dz: number): boolean
	local step = 0.25
	local px, pz = x, z
	while math.abs(px) <= half.X and math.abs(pz) <= half.Y do
		if isSolid(boxes, px, y, pz) then
			return true
		end
		px += dx * step
		pz += dz * step
	end
	return false
end

function ExplorationSitesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end

	local enabled = PHASE_2.SITES_ENABLED
	local count = if enabled then 1 else 0
	local tube = PHASE_2.LAVA_TUBE
	local nest = PHASE_2.NEST

	-- Catalog: one flag switches both sites, their counts and hosts, MAX_TOTAL and the versions.
	check(POIS.ORDER[1] == "CrashedProbe", "the Probe keeps first place in POI order")
	check(
		POIS.ORDER[#POIS.ORDER - 1] == tube.POI_ID and POIS.ORDER[#POIS.ORDER] == nest.POI_ID,
		"the phase-2 sites come last, so every earlier type keeps its place"
	)
	check(POIS.MAX_TOTAL == (if enabled then 19 else 17), "MAX_TOTAL is 19 with the sites, 17 without")
	-- Without the sites the versions are the Crashed Probe's (16 / 9 on, 15 / 8 off).
	local probe = GameConfig.CRASHED_PROBE.ENABLED
	check(
		MAP.GENERATION_VERSION
			== (if enabled then 17 elseif probe then 16 else 15)
				+ (if MAP.GROUND_MODE == "FlatParts" then MAP.FLAT_GROUND_VERSION_OFFSET else 0),
		"generation 17 with the sites, the Probe's version without (+10 on flat ground)"
	)
	check(
		MAP.ASSET_SET_VERSION == (if enabled then 10 elseif probe then 9 else 8),
		"asset set 10 with the sites, the Probe's version without"
	)
	local majorLevels: { [string]: number } = {}
	for _, plan in MAP.FORMATIONS.MAJOR_LANDMARK_PLAN do
		majorLevels[plan.id] = plan.revealLevel
	end
	for _, site in { tube, nest } do
		local definition = POIS.DEFINITIONS[site.POI_ID]
		check(definition ~= nil and definition.enabled == enabled, `the flag switches {site.POI_ID}`)
		check(definition.assetPrefix == `{site.POI_ID}_`, `{site.POI_ID} asset prefix`)
		check(definition.minCount == count and definition.maxCount == count, `one {site.POI_ID} per run when on`)
		check(
			definition.minimumRevealLevel == site.REVEAL_LEVEL and definition.maximumRevealLevel == site.REVEAL_LEVEL,
			`{site.POI_ID} reveal level`
		)
		check(definition.placementRule == nil, `{site.POI_ID} is hosted, not camp-ring`)
		check(POIAllocationRules.GetPlacementRule(site.POI_ID) == "Formation", `{site.POI_ID} uses a host formation`)
		check(definition.codeBuiltPlaceholder == true, `{site.POI_ID} has a code-built placeholder`)
		check(definition.rescueSiteCount == 0, `{site.POI_ID} holds no astronaut`)
		check(definition.minimumSpacingStuds >= 160, `{site.POI_ID} keeps the hosted sites' spacing`)
		check(
			definition.maximumSlopeDegrees <= MAP.TERRAIN.MAX_GENERAL_SLOPE_DEGREES,
			`{site.POI_ID} slope is within the general limit`
		)
		check(majorLevels[site.HOST_FORMATION_ID] == site.REVEAL_LEVEL, `{site.POI_ID} host is a Major at its level`)
		if enabled then
			check(
				#definition.hostFormationIdsByOrdinal == 1
					and definition.hostFormationIdsByOrdinal[1] == site.HOST_FORMATION_ID,
				`{site.POI_ID} names its host`
			)
			check(POIAllocationRules.GetHostFormationId(site.POI_ID, 1) == site.HOST_FORMATION_ID, "host lookup")
			check(POIAllocationRules.GetCaveId(site.POI_ID, 1) == nil, `{site.POI_ID} carves no cave`)
			check(
				POIAllocationRules.GetContentProfileId(site.POI_ID, 1, nil) == definition.contentProfileId,
				`{site.POI_ID} content profile`
			)
		else
			check(#definition.hostFormationIdsByOrdinal == 0, `a disabled {site.POI_ID} names no host`)
		end
		-- No POI guards, food or astronauts at either site: NestSystem runs the Nest's fight (step 4;
		-- its held cache is checked in NestRulesTests) and LavaTubeSystem the tube's pocket (step 5).
		local profile = POIS.CONTENT_PROFILES[definition.contentProfileId]
		check(
			profile ~= nil and #profile.enemies == 0 and #profile.consumables == 0 and #profile.astronauts == 0,
			`{site.POI_ID} has no POI guards, food or astronauts`
		)
		if site == tube then
			check(
				#profile.lootProfileIds == 1 and profile.lootProfileIds[1] == "ExpeditionCache",
				"the tube holds its Expedition cache (step 5)"
			)
		end
	end
	-- The hosts are shared with the existing sites of that level.
	check(
		table.find(POIS.DEFINITIONS.AbandonedDrillSite.hostFormationIdsByOrdinal, tube.HOST_FORMATION_ID) ~= nil,
		"the tube shares a drill site's escarpment"
	)
	check(
		table.find(POIS.DEFINITIONS.RoverConvoyWreck.hostFormationIdsByOrdinal, nest.HOST_FORMATION_ID) ~= nil,
		"the nest shares the rovers' crater"
	)
	-- The drill cave is under the first drill site, on the other level-3 Major.
	check(
		POIS.DEFINITIONS.AbandonedDrillSite.hostFormationIdsByOrdinal[1] ~= tube.HOST_FORMATION_ID,
		"the tube's host is not the drill cave's formation"
	)
	local required = 0
	for _, poiId in POIS.ORDER do
		local definition = POIS.DEFINITIONS[poiId]
		if definition.enabled then
			required += definition.minCount
		end
	end
	check(required <= POIS.MAX_TOTAL, "the required sites fit MAX_TOTAL")

	-- Tapes (step 6): each site holds its tape exactly when the sites are on, and is never excluded.
	local sitesOn = PHASE_2.SITES_ENABLED
	local tubeTape = TapeRules.GetForSite(tube.POI_ID)
	local nestTape = TapeRules.GetForSite(nest.POI_ID)
	check((tubeTape ~= nil) == sitesOn and (nestTape ~= nil) == sitesOn, "both sites hold a tape with the flag")
	check(
		tubeTape == nil or (tubeTape.id == "TapeLavaTube" and tubeTape.level == tube.REVEAL_LEVEL),
		"the tube's tape comes into range with the tube"
	)
	check(
		nestTape == nil or (nestTape.id == "TapeAlienNest" and nestTape.level == nest.REVEAL_LEVEL),
		"the Nest's tape comes into range with the Nest"
	)
	check(
		table.find(GameConfig.TAPES.EXCLUDED_SITE_TYPES, tube.POI_ID) == nil
			and table.find(GameConfig.TAPES.EXCLUDED_SITE_TYPES, nest.POI_ID) == nil,
		"neither site is excluded from tapes"
	)
	check(pcall(TapeRules.ValidateConfig, GameConfig.TAPES, POIS.ORDER, POIS.DEFINITIONS), "the tape config is valid")

	-- Placeholders: the prefab contract, sockets, budgets and the cache's clear space.
	for _, site in { tube, nest } do
		local placeholder = site.PLACEHOLDER
		local problems = POIPlaceholderLayout.Check(site.POI_ID, placeholder)
		check(#problems == 0, `{site.POI_ID} placeholder is valid: {table.concat(problems, "; ")}`)
		check(
			POIPlaceholderLayout.CountBaseParts(placeholder) <= 40 and #placeholder.COLLIDERS <= 40,
			`{site.POI_ID} is within POI V4's budget (40 objects, 40 colliders)`
		)
		local socketCount = 0
		for _, list in placeholder.SOCKETS do
			socketCount += #list
		end
		check(
			POIPlaceholderLayout.CountBaseParts(placeholder) == 2 + #placeholder.PARTS + socketCount,
			`{site.POI_ID} counts visuals and markers against the object budget, colliders apart`
		)
		-- The cache drops onto the floor under Loot_01 (the tube's at Y 1, the Nest's pad at 0), and
		-- its clear space starts there.
		local floorY = POIPlaceholderLayout.GetCacheFloor(placeholder)
		local keepOutBox = POIPlaceholderLayout.GetCacheKeepOut(placeholder)
		check(floorY == (if site == tube then 1 else 0), `{site.POI_ID}'s cache lands on its floor ({floorY})`)
		check(
			keepOutBox.minimumY == floorY and keepOutBox.maximumY == floorY + placeholder.CACHE_KEEP_OUT.HEIGHT_STUDS,
			`{site.POI_ID}'s cache keep-out starts at that floor`
		)
		local metadata = POIPlaceholderLayout.GetAssetMetadata(site.POI_ID, placeholder)
		check(metadata.assetName == `{site.POI_ID}_Placeholder`, `{site.POI_ID} asset name`)
		check(#metadata.socketNamesByFolder.Entrances >= 1, `{site.POI_ID} has an entrance`)
		check(
			#metadata.socketNamesByFolder.LootSpawns == 1 and metadata.socketNamesByFolder.LootSpawns[1] == "Loot_01",
			`{site.POI_ID} has Loot_01`
		)
		check(metadata.socketLocalCFramesByFolder.GameplaySockets == nil, "optional folders are not published")
		local footprint = metadata.footprintSize
		check(
			math.abs(metadata.footprintRadius - footprint.Magnitude * 0.5) < 1e-9,
			`{site.POI_ID} footprint radius matches its size`
		)
		-- The graded pad is flat across the footprint, so the whole shell stands inside it.
		local half = footprint * 0.5
		for _, spec in placeholder.COLLIDERS do
			for _, corner in POIPlaceholderLayout.GetCorners(spec) do
				check(
					math.abs(corner.X) <= half.X + 1e-6 and math.abs(corner.Z) <= half.Y + 1e-6,
					`{site.POI_ID} collider {spec.name} stands on the flat pad`
				)
			end
		end
		-- Every socket the later steps read.
		local named: { [string]: boolean } = {}
		for folderName, list in placeholder.SOCKETS do
			for _, socket in list do
				named[`{folderName}.{socket.name}`] = true
			end
		end
		for folderName, list in placeholder.REQUIRED_SOCKETS do
			for _, name in list do
				check(named[`{folderName}.{name}`] == true, `{site.POI_ID} has {folderName}.{name}`)
			end
		end
	end
	-- A collider in the cache's space is caught.
	do
		local blocked = table.clone(tube.PLACEHOLDER)
		local colliders = table.clone(blocked.COLLIDERS)
		local loot = blocked.SOCKETS.LootSpawns[1].position
		table.insert(colliders, {
			name = "Blocker",
			shape = "Block",
			size = { 1, 2, 1 },
			position = { loot[1], loot[2] + 1, loot[3] },
			palette = "Basalt",
		})
		blocked.COLLIDERS = colliders
		check(#POIPlaceholderLayout.Check(tube.POI_ID, blocked) > 0, "a collider over the cache is refused")
	end
	-- A low collider between the floor and Loot_01's height, in the clear strip in front of the
	-- cache, is caught (the keep-out once started at the socket, a stud above the floor).
	do
		local blocked = table.clone(tube.PLACEHOLDER)
		local colliders = table.clone(blocked.COLLIDERS)
		local box = POIPlaceholderLayout.GetCacheKeepOut(blocked)
		table.insert(colliders, {
			name = "LowBlocker",
			shape = "Block",
			size = { 1, 0.5, 1 },
			position = { box.x, 1.25, box.z },
			palette = "Basalt",
		})
		blocked.COLLIDERS = colliders
		local problems = POIPlaceholderLayout.Check(tube.POI_ID, blocked)
		check(
			#problems == 1 and string.find(problems[1], "LowBlocker", 1, true) ~= nil,
			`a low collider in the gap under Loot_01's height is refused ({table.concat(problems, "; ")})`
		)
	end
	-- A shelf under the cache's ground ray but above Loot_01 would catch the cache there.
	do
		local blocked = table.clone(tube.PLACEHOLDER)
		local colliders = table.clone(blocked.COLLIDERS)
		local loot = blocked.SOCKETS.LootSpawns[1].position
		table.insert(colliders, {
			name = "Shelf",
			shape = "Block",
			size = { 1, 0.5, 1 },
			position = { loot[1], loot[2] + 5, loot[3] },
			palette = "Basalt",
		})
		blocked.COLLIDERS = colliders
		local problems = POIPlaceholderLayout.Check(tube.POI_ID, blocked)
		local caught = false
		for _, problem in problems do
			caught = caught or string.find(problem, "catches the supply cache", 1, true) ~= nil
		end
		check(caught, "a collider that would catch the cache above Loot_01 is refused")
	end

	-- The tube: unrotated shell; 10 studs of headroom; solid floor, roof and walls; an open mouth.
	do
		local placeholder = tube.PLACEHOLDER
		-- Every collider is unrotated; all are boxes but the mouth's ramp, a wedge on the porch.
		for _, spec in placeholder.COLLIDERS do
			check(
				spec.rotationDegrees == nil and (spec.shape == "Block" or spec.name == "MouthSillCollider"),
				`tube collider {spec.name} is an upright box`
			)
		end
		local boxes = colliderBoxes(placeholder)
		local half = POIPlaceholderLayout.GetFootprintSize(placeholder) * 0.5
		local floorTop, roofUnder = 1, 11
		-- The interior: the run (x -5..5, z -26..8) and the chamber (x -9..9, z 8..28).
		local interior = { { -5, 5, -26, 8 }, { -9, 9, 8, 28 } }
		local inset = 0.3
		for _, rect in interior do
			local x = rect[1] + inset
			while x <= rect[2] - inset do
				local z = rect[3] + inset
				while z <= rect[4] - inset do
					check(isSolid(boxes, x, floorTop - 0.25, z), `tube floor is solid at {x}, {z}`)
					check(isSolid(boxes, x, roofUnder + 0.25, z), `tube roof is solid at {x}, {z}`)
					for _, y in { floorTop + 0.25, 6, roofUnder - 0.25 } do
						check(not isSolid(boxes, x, y, z), `tube interior is clear at {x}, {y}, {z}`)
					end
					z += 1
				end
				x += 1
			end
		end
		check(roofUnder - floorTop >= 10, "the tube has 10 studs of headroom")
		-- Walls: from any interior point, sideways and toward the far end there is always rock.
		for _, y in { 2, 6, 10 } do
			for z = -25, 27, 1 do
				local x0 = 0
				check(hitsWall(boxes, half, x0, y, z, 1, 0), `tube right wall closes at z {z}, y {y}`)
				check(hitsWall(boxes, half, x0, y, z, -1, 0), `tube left wall closes at z {z}, y {y}`)
			end
			for x = -8, 8, 1 do
				check(hitsWall(boxes, half, x, y, 9, 0, 1), `tube end wall closes at x {x}, y {y}`)
			end
			-- The mouth is open across the run's width.
			for x = -4, 4, 1 do
				check(not hitsWall(boxes, half, x, y, 0, 0, -1), `tube mouth is open at x {x}, y {y}`)
			end
		end
		-- The mouth: solid jambs either side of the opening, and a ramp from the porch up to the
		-- floor's top across it (rising toward +Z), so there's no ledge to step up.
		local collidersByName: { [string]: any } = {}
		for _, spec in placeholder.COLLIDERS do
			collidersByName[spec.name] = spec
		end
		for _, name in { "MouthJambLeftCollider", "MouthJambRightCollider", "MouthLintelCollider" } do
			local spec = collidersByName[name]
			check(spec ~= nil, `the mouth has {name}`)
			if spec ~= nil then
				check(isSolid(boxes, spec.position[1], spec.position[2], spec.position[3]), `{name} is solid`)
			end
		end
		check(isSolid(boxes, -6.2, 2, -26.5) and isSolid(boxes, 6.2, 2, -26.5), "nobody walks through a jamb")
		local ramp = collidersByName.MouthSillCollider
		check(ramp ~= nil and ramp.shape == "Wedge", "the mouth has a ramp collider")
		if ramp ~= nil then
			local rampTop = ramp.position[2] + ramp.size[2] * 0.5
			local rampBack = ramp.position[3] + ramp.size[3] * 0.5
			local rampFront = ramp.position[3] - ramp.size[3] * 0.5
			check(math.abs(rampTop - floorTop) < 1e-9, "the ramp rises to the floor's top")
			check(math.abs(rampBack - -26) < 1e-9 and rampFront < -26, "the ramp meets the floor at the mouth")
			check(ramp.position[2] - ramp.size[2] * 0.5 <= -0.4, "the ramp starts under the porch's ground")
			check(math.abs(ramp.position[1]) < 1e-9 and ramp.size[1] >= 10 - 1e-9, "the ramp spans the opening")
			check(math.deg(math.atan2(ramp.size[2], ramp.size[3])) <= 35, "the ramp is a walkable slope")
		end
		local entrance = placeholder.SOCKETS.Entrances[1].position
		check(
			entrance[3] < -26 and entrance[3] > -half.Y and math.abs(entrance[2] - floorTop) < 1e-9,
			"the entrance marker stands on the porch in front of the mouth"
		)
		local gameplay: { [string]: { number } } = {}
		for _, socket in placeholder.SOCKETS.GameplaySockets do
			gameplay[socket.name] = socket.position
		end
		check(gameplay.AirPocket[3] > 20, "the air pocket is at the far end")
		local loot = placeholder.SOCKETS.LootSpawns[1].position
		check(
			loot[2] + GameConfig.CACHES.PLACEMENT.GROUND_RAY_UP_STUDS < roofUnder,
			"the cache's ground ray starts under the roof"
		)
	end

	-- The nest: the Core socket sits at the Core part, and its guard and drop spots are on the pad.
	do
		local placeholder = nest.PLACEHOLDER
		local corePart: any = nil
		for _, spec in placeholder.PARTS do
			if spec.name == "Core" then
				corePart = spec
			end
		end
		check(corePart ~= nil, "the nest has a distinct Core part")
		local coreSocket: any = nil
		for _, socket in placeholder.SOCKETS.GameplaySockets do
			if socket.name == "Core" then
				coreSocket = socket
			end
		end
		check(
			coreSocket ~= nil
				and coreSocket.position[1] == corePart.position[1]
				and coreSocket.position[2] == corePart.position[2]
				and coreSocket.position[3] == corePart.position[3],
			"the Core socket is the Core part's centre"
		)
		local half = POIPlaceholderLayout.GetFootprintSize(placeholder) * 0.5
		for _, socket in placeholder.SOCKETS.GameplaySockets do
			if socket.name ~= "Core" then
				check(
					math.abs(socket.position[1]) <= half.X and math.abs(socket.position[3]) <= half.Y,
					`nest socket {socket.name} is on the flat pad`
				)
			end
		end
	end

	return { casesTested = cases }
end

return ExplorationSitesTests
