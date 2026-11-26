--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.StarterOreRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	local missing = Rules.GetMissingMaterials({ "Iron", "Coal" }, {})
	check(#missing == 2 and missing[1] == "Iron" and missing[2] == "Coal", "both missing, in order")
	missing = Rules.GetMissingMaterials({ "Iron", "Coal" }, { "Coal", "Rosalite", "Coal" })
	check(#missing == 1 and missing[1] == "Iron", "coal present, iron missing")
	missing = Rules.GetMissingMaterials({ "Iron", "Coal" }, { "Iron", "Coal" })
	check(#missing == 0, "nothing missing")

	local center = Vector3.new(100, 7, -50)
	local flatCenter = Vector3.new(center.X, 0, center.Z)
	local points = Rules.GetCandidatePositions(center, 52, 64, 3, 12, 0)
	check(#points == 36, "three rings of twelve")
	check(math.abs((points[1] - flatCenter).Magnitude - 52) < 1e-3, "the first ring is the inner radius")
	check(math.abs((points[36] - flatCenter).Magnitude - 64) < 1e-3, "the last ring is the outer radius")
	check(points[1].Y == 0, "candidates are ground points without height")
	local single = Rules.GetCandidatePositions(center, 60, 60, 1, 4, 0)
	check(#single == 4 and math.abs((single[1] - flatCenter).Magnitude - 60) < 1e-3, "one ring")
	check(#Rules.GetCandidatePositions(center, 64, 52, 3, 12, 0) == 0, "max below min is refused")
	check(#Rules.GetCandidatePositions(center, 0 / 0, 64, 3, 12, 0) == 0, "NaN radius is refused")
	check(#Rules.GetCandidatePositions(Vector3.new(0 / 0, 0, 0), 52, 64, 3, 12, 0) == 0, "NaN centre is refused")
	check(#Rules.GetCandidatePositions(center, 52, 64, 0, 12, 0) == 0, "no rings is refused")
	local keepouts = { { position = Vector3.new(0, 50, 0), radius = 10 } }
	check(not Rules.IsClearOfKeepouts(Vector3.new(5, 0, 5), keepouts), "inside a keep-out is refused")
	check(Rules.IsClearOfKeepouts(Vector3.new(10, 0, 1), keepouts), "outside a keep-out is fine")
	check(Rules.IsClearOfKeepouts(Vector3.new(5, 0, 5), {}), "no keep-outs is fine")
	return { casesTested = cases }
end

return Tests
