--!strict

-- The Lava Tube's pure rules (docs/specs/exploration-phase-2.md, "The Lava Tube"): its config, the
-- ore pocket's rock ids and facing, who the air pocket refills, and how far the third-person camera
-- may sit from its subject inside the tube. Tested offline (LavaTubeRulesTests). Config:
-- Shared.Config.LavaTubeConfig (GameConfig.LAVA_TUBE); the site is ExplorationPhase2Config.LAVA_TUBE.

local Rules = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: unknown): boolean
	return isFinite(value) and (value :: number) > 0
end

local function isFiniteVector(value: Vector3): boolean
	return isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

-- Problems with LAVA_TUBE (empty when valid). `resourceIds` and `depositClasses` are the
-- ResourceCatalog's DEFINITIONS and DEPOSIT_CLASSES; `gameplaySockets` the socket names the site
-- must have (ExplorationPhase2Config.LAVA_TUBE.PLACEHOLDER.REQUIRED_SOCKETS.GameplaySockets).
function Rules.ValidateConfig(
	config: any,
	resourceIds: { [string]: any },
	depositClasses: { [string]: any },
	gameplaySockets: { string }
): { string }
	local errors: { string } = {}
	local function expect(condition: boolean, message: string)
		if not condition then
			table.insert(errors, message)
		end
	end
	if type(config) ~= "table" then
		return { "LAVA_TUBE must be a table" }
	end
	local sockets = config.SOCKETS
	local pocket = config.ORE_POCKET
	local air = config.AIR_POCKET
	local vent = config.VENT
	local camera = config.CAMERA
	expect(type(sockets) == "table", "SOCKETS must be a table")
	expect(type(pocket) == "table", "ORE_POCKET must be a table")
	expect(type(air) == "table", "AIR_POCKET must be a table")
	expect(type(vent) == "table", "VENT must be a table")
	expect(type(camera) == "table", "CAMERA must be a table")
	if #errors > 0 then
		return errors
	end
	local available: { [string]: boolean } = {}
	for _, name in gameplaySockets do
		available[name] = true
	end
	expect(type(sockets.FOLDER) == "string" and sockets.FOLDER ~= "", "SOCKETS.FOLDER must be a name")
	expect(available[sockets.AIR_POCKET] == true, "SOCKETS.AIR_POCKET must be one of the site's sockets")
	expect(
		type(pocket.NODE_ID_PREFIX) == "string" and string.match(pocket.NODE_ID_PREFIX, "^%a%w*$") ~= nil,
		"ORE_POCKET.NODE_ID_PREFIX must be letters and digits"
	)
	local deposits = pocket.DEPOSITS
	expect(type(deposits) == "table" and #deposits > 0, "ORE_POCKET.DEPOSITS must list at least one rock")
	if type(deposits) == "table" then
		local used: { [string]: boolean } = {}
		for index, deposit in deposits do
			local label = `ORE_POCKET.DEPOSITS[{index}]`
			if type(deposit) ~= "table" then
				table.insert(errors, `{label} must be a table`)
				continue
			end
			local socket = deposit.socket
			expect(type(socket) == "string" and available[socket] == true, `{label}.socket must be a site socket`)
			expect(type(socket) ~= "string" or not used[socket], `{label}.socket is used twice`)
			expect(socket ~= sockets.AIR_POCKET, `{label}.socket is the air pocket`)
			if type(socket) == "string" then
				used[socket] = true
			end
			expect(
				type(deposit.resourceType) == "string" and resourceIds[deposit.resourceType] ~= nil,
				`{label}.resourceType must be a ResourceCatalog id`
			)
			expect(
				type(deposit.depositClass) == "string" and depositClasses[deposit.depositClass] ~= nil,
				`{label}.depositClass must be a deposit class`
			)
		end
	end
	expect(isPositive(air.RADIUS_STUDS), "AIR_POCKET.RADIUS_STUDS must be positive")
	expect(isPositive(air.CHECK_INTERVAL_SECONDS), "AIR_POCKET.CHECK_INTERVAL_SECONDS must be positive")
	expect(isPositive(air.ROOF_PROBE_STUDS), "AIR_POCKET.ROOF_PROBE_STUDS must be positive")
	expect(
		type(air.USED_ATTRIBUTE) == "string" and air.USED_ATTRIBUTE ~= "",
		"AIR_POCKET.USED_ATTRIBUTE must be a name"
	)
	expect(type(vent.PART_NAME) == "string" and vent.PART_NAME ~= "", "VENT.PART_NAME must be a name")
	expect(isFinite(vent.DIM_SECONDS) and vent.DIM_SECONDS >= 0, "VENT.DIM_SECONDS must be zero or more")
	expect(isPositive(vent.CUE_RANGE_STUDS), "VENT.CUE_RANGE_STUDS must be positive")
	expect(type(vent.HISS_LOOP) == "string" and vent.HISS_LOOP ~= "", "VENT.HISS_LOOP must be a name")
	expect(type(vent.AIR_EFFECT) == "string" and vent.AIR_EFFECT ~= "", "VENT.AIR_EFFECT must be a name")
	expect(isPositive(vent.HISS_ROLL_OFF_MIN_STUDS), "VENT.HISS_ROLL_OFF_MIN_STUDS must be positive")
	expect(
		isFinite(vent.HISS_ROLL_OFF_MAX_STUDS)
			and isFinite(vent.HISS_ROLL_OFF_MIN_STUDS)
			and vent.HISS_ROLL_OFF_MAX_STUDS > vent.HISS_ROLL_OFF_MIN_STUDS,
		"VENT.HISS_ROLL_OFF_MAX_STUDS must be beyond the minimum"
	)
	expect(
		isFinite(vent.HISS_FADE_SECONDS) and vent.HISS_FADE_SECONDS >= 0,
		"VENT.HISS_FADE_SECONDS must be zero or more"
	)
	expect(isPositive(camera.CHECK_SECONDS), "CAMERA.CHECK_SECONDS must be positive")
	expect(isPositive(camera.ROOF_PROBE_STUDS), "CAMERA.ROOF_PROBE_STUDS must be positive")
	expect(isFinite(camera.PADDING_STUDS) and camera.PADDING_STUDS >= 0, "CAMERA.PADDING_STUDS must be zero or more")
	expect(isPositive(camera.MINIMUM_DISTANCE_STUDS), "CAMERA.MINIMUM_DISTANCE_STUDS must be positive")
	return errors
end

-- The NodeId of the rock at `socketName` in the tube `instanceId`: "<prefix>/<instanceId>/<socket>".
function Rules.PocketNodeId(prefix: string, instanceId: string, socketName: string): string
	return `{prefix}/{instanceId}/{socketName}`
end

-- The yaw (radians about +Y) a rock takes from its socket's LookVector, so its long side follows the
-- site's axes: a socket turned `yaw` from the world has LookVector (-sin yaw, 0, -cos yaw). 0 for a
-- vertical or broken LookVector.
function Rules.SocketYaw(lookVector: Vector3): number
	if not isFiniteVector(lookVector) or math.abs(lookVector.X) + math.abs(lookVector.Z) < 1e-6 then
		return 0
	end
	return math.atan2(-lookVector.X, -lookVector.Z)
end

-- Whether `position` is within `radius` studs (3D) of the air pocket's centre.
function Rules.IsInAirPocket(position: Vector3, center: Vector3, radius: number): boolean
	if not isFiniteVector(position) or not isFiniteVector(center) or not isPositive(radius) then
		return false
	end
	return (position - center).Magnitude <= radius
end

-- Whether the air pocket refills this player now: not used this run, and a tank with room in it (a
-- full tank doesn't spend the one refill).
function Rules.ShouldRefill(used: boolean, oxygen: unknown, maximum: unknown): boolean
	if used or not isFinite(oxygen) or not isPositive(maximum) then
		return false
	end
	return (oxygen :: number) < (maximum :: number)
end

-- `value` as a whole percent of `maximum`, 0 to 100 (0 for broken input): the AirPocketUsed event's
-- tank before the refill.
function Rules.PercentOf(value: unknown, maximum: unknown): number
	if not isFinite(value) or not isPositive(maximum) then
		return 0
	end
	return math.clamp(math.floor((value :: number) / (maximum :: number) * 100 + 0.5), 0, 100)
end

-- How far from its subject's focus the camera may sit: `desired` when nothing is in the way
-- (`hitDistance` nil), else `padding` in front of the hit, never under `minimum` (nor beyond
-- `desired`).
function Rules.ClampCameraDistance(desired: number, hitDistance: number?, padding: number, minimum: number): number
	if not isFinite(desired) or desired <= 0 then
		return 0
	end
	if hitDistance == nil or not isFinite(hitDistance) then
		return desired
	end
	local allowed = (hitDistance :: number) - math.max(0, padding)
	return math.clamp(allowed, math.min(math.max(0, minimum), desired), desired)
end

return table.freeze(Rules)
