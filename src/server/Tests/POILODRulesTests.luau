--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.POILODRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	assert(Rules.Select(0, nil, false) == nil, "unrevealed POI visible")
	assert(Rules.Select(0, nil, true) == 0, "near LOD")
	assert(Rules.Select(250, nil, true) == 1, "mid LOD")
	assert(Rules.Select(800, nil, true) == 2, "far LOD")
	assert(Rules.Select(190, 0, true) == 0, "outward near hysteresis")
	assert(Rules.Select(170, 1, true) == 1, "inward near hysteresis")
	assert(Rules.Select(150, 1, true) == 0, "inward switch")
	assert(Rules.Select(2000, 0, true) == 2, "teleport should skip intermediate LOD")
	assert(Rules.Select(0, 2, true) == 0, "teleport to near")
	assert(Rules.Select(800, 2, false) == nil, "reveal revoked while far")
	assert(Rules.Select(0 / 0, 0, true) == nil, "NaN camera distance")
	return { casesTested = 11 }
end

return table.freeze(Tests)
