--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Placement = require(ReplicatedStorage.Shared.Modules.OutcropPlacement)
local Footprints = require(ReplicatedStorage.Shared.Config.OutcropFootprints)
local Config = require(ReplicatedStorage.Shared.Config.OutcropConfig)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(ok: boolean, message: string)
		cases += 1
		assert(ok, "[OutcropPlacementTests] " .. message)
	end
	local function flat(_x: number, _z: number): number?
		return 10
	end
	for _, biome in Config.ASSET_BY_LEVEL do
		local fit = Placement.FitSurface(0, 0, Vector3.new(0, 1, 0), 0, Footprints[biome], flat)
		expect(fit ~= nil, "flat terrain rejected")
		local solved = fit :: any
		expect(math.abs(solved.y - (10 + 0.17 - Config.CONTACT_BURIAL_STUDS)) < 1e-5, "flat contact fit")
		for _, point in Footprints[biome] do
			expect(solved.y + point.Y <= 10, "contact ring floats above terrain")
		end
	end
	local slope = 0.06
	local normal = Vector3.new(-slope, 1, 0).Unit
	local function plane(x: number, _z: number): number?
		return 10 + slope * x
	end
	local fit = Placement.FitSurface(50, 20, normal, 0.7, Footprints.LandingBasin, plane)
	expect(fit ~= nil, "gentle slope rejected")
	local basis = Placement.GetBasis(normal, 0.7)
	for _, point in Footprints.LandingBasin do
		local offset = basis.right * point.X + normal * point.Y + basis.back * point.Z
		expect(
			(fit :: any).y + offset.Y <= (plane(50 + offset.X, 20 + offset.Z) :: number) + 1e-5,
			"sloping contact floats"
		)
	end
	expect(
		Placement.FitSurface(0, 0, Vector3.new(1, 1, 0).Unit, 0, Footprints.LandingBasin, flat) == nil,
		"steep slope accepted"
	)
	expect(Placement.FitSurface(0, 0, Vector3.new(0, 1, 0), 0, Footprints.LandingBasin, function(x, z)
		return if x > 0 then 10 else 15
	end) == nil, "broken contact patch accepted")
	expect(Placement.FitSurface(0, 0, Vector3.new(0, 1, 0), 0, Footprints.LandingBasin, function()
		return nil
	end) == nil, "missing terrain accepted")
	expect(Placement.FitSurface(0, 0, Vector3.new(0, 1, 0), 0, Footprints.LandingBasin, function()
		return 0 / 0
	end) == nil, "non-finite terrain accepted")
	return { casesTested = cases }
end
return table.freeze(Tests)
