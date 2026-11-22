--!strict

-- Pure rules for air zones (docs/specs/beacon-oxygen-zone.md): flat circles where the server
-- refills oxygen over time, like the camp dome. Oxygen owns the registry and a finished Signal
-- Beacon adds one. No services, so every rule runs offline (AirZoneRulesTests).

-- A circle on the ground: horizontal distance from `center` within `radius`, and height within
-- `heightTolerance` of it. Inside, a tank refills from empty to full in `refillSeconds`.
export type Zone = {
	center: Vector3,
	radius: number,
	heightTolerance: number,
	refillSeconds: number,
}

local AirZoneRules = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector(value: any): boolean
	return typeof(value) == "Vector3" and isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

-- Why the zone can't be used, or nil when it can.
function AirZoneRules.ValidateZone(zone: any): string?
	if type(zone) ~= "table" then
		return "the zone must be a table"
	end
	if not isFiniteVector(zone.center) then
		return "center must be a finite Vector3"
	end
	if not isFinite(zone.radius) or zone.radius <= 0 then
		return "radius must be positive"
	end
	if not isFinite(zone.heightTolerance) or zone.heightTolerance < 0 then
		return "heightTolerance must be at least 0"
	end
	if not isFinite(zone.refillSeconds) or zone.refillSeconds <= 0 then
		return "refillSeconds must be positive"
	end
	return nil
end

-- A position that isn't finite is never inside.
function AirZoneRules.IsInside(zone: Zone, position: Vector3): boolean
	if not isFinite(position.X) or not isFinite(position.Y) or not isFinite(position.Z) then
		return false
	end
	local dx = position.X - zone.center.X
	local dz = position.Z - zone.center.Z
	return dx * dx + dz * dz <= zone.radius * zone.radius
		and math.abs(position.Y - zone.center.Y) <= zone.heightTolerance
end

-- The fastest refill among the zones holding the position, or nil outside all of them.
function AirZoneRules.GetRefillSeconds(zones: { [string]: Zone }, position: Vector3): number?
	local fastest: number? = nil
	for _, zone in zones do
		if AirZoneRules.IsInside(zone, position) and (fastest == nil or zone.refillSeconds < fastest) then
			fastest = zone.refillSeconds
		end
	end
	return fastest
end

-- Air sources never add up: a player inside the dome and a zone refills at the faster one's
-- rate. Nil when neither applies.
function AirZoneRules.ResolveRefillSeconds(shieldRefillSeconds: number?, zoneRefillSeconds: number?): number?
	if shieldRefillSeconds == nil then
		return zoneRefillSeconds
	elseif zoneRefillSeconds == nil then
		return shieldRefillSeconds
	end
	return math.min(shieldRefillSeconds, zoneRefillSeconds)
end

return table.freeze(AirZoneRules)
