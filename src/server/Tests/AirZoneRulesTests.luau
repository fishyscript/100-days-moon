--!strict

-- Air zones (docs/specs/beacon-oxygen-zone.md): validation, the circle's edges, the fastest of
-- overlapping zones, and the dome and a zone never adding up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage.Shared.Modules.AirZoneRules)

local AirZoneRulesTests = {}

function AirZoneRulesTests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, label: string): ()
		checks += 1
		assert(condition, `[AirZoneRulesTests] {label}`)
	end

	local zone: Rules.Zone = {
		center = Vector3.new(100, 10, -50),
		radius = 30,
		heightTolerance = 20,
		refillSeconds = 3,
	}

	-- Validation.
	expect(Rules.ValidateZone(zone) == nil, "a sound zone is valid")
	local function rejects(overrides: { [string]: any }, label: string): ()
		local copy: { [string]: any } = table.clone(zone :: any)
		for key, value in overrides do
			copy[key] = value
		end
		expect(Rules.ValidateZone(copy) ~= nil, `rejects {label}`)
	end
	expect(Rules.ValidateZone(nil) ~= nil, "rejects nil")
	expect(Rules.ValidateZone(5) ~= nil, "rejects a number")
	rejects({ center = Vector3.new(0 / 0, 0, 0) }, "a NaN centre")
	rejects({ center = Vector3.new(math.huge, 0, 0) }, "an infinite centre")
	rejects({ center = { X = 0, Y = 0, Z = 0 } }, "a centre that isn't a Vector3")
	rejects({ radius = 0 }, "a zero radius")
	rejects({ radius = -5 }, "a negative radius")
	rejects({ radius = 0 / 0 }, "a NaN radius")
	rejects({ heightTolerance = -1 }, "a negative height tolerance")
	rejects({ heightTolerance = math.huge }, "an infinite height tolerance")
	rejects({ refillSeconds = 0 }, "a zero refill time")
	rejects({ refillSeconds = 0 / 0 }, "a NaN refill time")
	expect(Rules.ValidateZone(table.freeze({
		center = Vector3.new(0, 0, 0),
		radius = 1,
		heightTolerance = 0,
		refillSeconds = 1,
	})) == nil, "a zero height tolerance is allowed")

	-- The circle: horizontal radius and height tolerance, edges inclusive.
	expect(Rules.IsInside(zone, Vector3.new(100, 10, -50)), "the centre is inside")
	expect(Rules.IsInside(zone, Vector3.new(130, 10, -50)), "exactly the radius is inside")
	expect(not Rules.IsInside(zone, Vector3.new(130.01, 10, -50)), "just past the radius is outside")
	expect(Rules.IsInside(zone, Vector3.new(118, 10, -26)), "a diagonal at the radius (18, 24) is inside")
	expect(not Rules.IsInside(zone, Vector3.new(119, 10, -26)), "a diagonal past the radius is outside")
	expect(Rules.IsInside(zone, Vector3.new(100, 30, -50)), "exactly the height tolerance above is inside")
	expect(Rules.IsInside(zone, Vector3.new(100, -10, -50)), "exactly the height tolerance below is inside")
	expect(not Rules.IsInside(zone, Vector3.new(100, 30.01, -50)), "past the height tolerance is outside")
	expect(not Rules.IsInside(zone, Vector3.new(0 / 0, 10, -50)), "a NaN position is outside")
	expect(not Rules.IsInside(zone, Vector3.new(100, math.huge, -50)), "an infinite position is outside")
	expect(not Rules.IsInside(zone, Vector3.new(100, 10, -math.huge)), "an infinite Z is outside")

	-- The fastest zone holding the position.
	local inside = Vector3.new(110, 10, -50)
	expect(Rules.GetRefillSeconds({}, inside) == nil, "no zones, no refill")
	expect(Rules.GetRefillSeconds({ a = zone }, inside) == 3, "one zone gives its refill time")
	expect(Rules.GetRefillSeconds({ a = zone }, Vector3.new(200, 10, -50)) == nil, "outside every zone, no refill")
	local slow: Rules.Zone = {
		center = Vector3.new(120, 10, -50),
		radius = 30,
		heightTolerance = 20,
		refillSeconds = 10,
	}
	expect(Rules.GetRefillSeconds({ a = zone, b = slow }, inside) == 3, "overlapping zones give the faster refill")
	expect(
		Rules.GetRefillSeconds({ a = zone, b = slow }, Vector3.new(145, 10, -50)) == 10,
		"inside only the slow zone gives its refill"
	)

	-- The dome and a zone never add up.
	expect(Rules.ResolveRefillSeconds(nil, nil) == nil, "neither: no refill")
	expect(Rules.ResolveRefillSeconds(3, nil) == 3, "the dome alone")
	expect(Rules.ResolveRefillSeconds(nil, 5) == 5, "a zone alone")
	expect(Rules.ResolveRefillSeconds(3, 3) == 3, "both at the same rate refill at that rate, not double")
	expect(Rules.ResolveRefillSeconds(3, 10) == 3, "the dome is faster")
	expect(Rules.ResolveRefillSeconds(10, 3) == 3, "the zone is faster")

	return { casesTested = checks }
end

return AirZoneRulesTests
