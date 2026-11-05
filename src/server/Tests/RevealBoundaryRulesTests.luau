--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.RevealBoundaryRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string)
		cases += 1
		assert(condition, "[RevealBoundaryRulesTests] " .. message)
	end
	expect(type(Rules.AcceptRadius) == "function", "monotonic readiness reducer is implemented")
	local radius, pulse = Rules.AcceptRadius(nil, 128, true)
	expect(radius == 128 and pulse == nil, "initial join does not replay a pulse")
	radius, pulse = Rules.AcceptRadius(nil, 640, true)
	expect(radius == 640 and pulse == nil, "late join establishes the current frontier silently")
	radius, pulse = Rules.AcceptRadius(128, 256, false)
	expect(radius == 128 and pulse == nil, "unready expansion retains the old frontier")
	radius, pulse = Rules.AcceptRadius(radius, 400, true)
	expect(radius == 400 and pulse == 128, "rapid expansion supersedes the unready intermediate band")
	radius, pulse = Rules.AcceptRadius(radius, 256, true)
	expect(radius == 400 and pulse == nil, "late intermediate replication cannot retract or replay")
	radius, pulse = Rules.AcceptRadius(radius, 400, true)
	expect(radius == 400 and pulse == nil, "duplicate state and respawn do not replay")
	radius, pulse = Rules.AcceptRadius(640, 1024, true)
	expect(radius == 1024 and pulse == 640, "final level presents once")
	radius, pulse = Rules.AcceptRadius(radius, 1024, true)
	expect(radius == 1024 and pulse == nil, "max-level fuel publications stay silent")
	for _, invalid in { 0, -1, math.huge, -math.huge, 0 / 0 } do
		radius, pulse = Rules.AcceptRadius(128, invalid, true)
		expect(radius == 128 and pulse == nil, "invalid radius preserves accepted state")
	end
	radius, pulse = Rules.AcceptRadius(128, nil, true)
	expect(radius == 128 and pulse == nil, "streamed-out marker does not invent a frontier")
	radius, pulse = Rules.AcceptRadius(nil, 256, false)
	expect(radius == nil and pulse == nil, "join waits for ready terrain")
	local warning = Rules.IsWarningVisible(false, 30, 28, 5)
	expect(not warning, "distant edge does not warn")
	warning = Rules.IsWarningVisible(warning, 28, 28, 5)
	expect(warning, "warn before contact")
	warning = Rules.IsWarningVisible(warning, 30, 28, 5)
	expect(warning, "hysteresis avoids threshold flicker")
	warning = Rules.IsWarningVisible(warning, 34, 28, 5)
	expect(not warning, "warning clears after returning inward")
	expect(Rules.IsWarningVisible(false, -2, 28, 5), "brief overshoot still warns")
	local presentation = GameConfig.MAP_REVEAL.PRESENTATION
	local threshold = presentation.WARNING_DISTANCE_STUDS
	local hysteresis = presentation.WARNING_HYSTERESIS_STUDS
	local fieldInset = GameConfig.MAP_REVEAL.PLAYER_BOUNDARY.SAFE_INSET_STUDS
	local openingInset = GameConfig.RUN_OPENING.CONFINEMENT.SAFE_INSET_STUDS
	expect(threshold > fieldInset and threshold > openingInset, "warning band covers server-corrected players")
	expect(hysteresis > 0, "configured warning has hysteresis")
	expect(Rules.IsWarningVisible(false, fieldInset, threshold, hysteresis), "field-corrected player is warned")
	expect(Rules.IsWarningVisible(false, openingInset, threshold, hysteresis), "opening-corrected player is warned")
	expect(Rules.IsWarningVisible(false, 0, threshold, hysteresis), "player at the wall is warned")
	expect(not Rules.IsWarningVisible(false, threshold + 1, threshold, hysteresis), "approach does not warn")
	expect(Rules.IsWarningVisible(true, threshold + hysteresis, threshold, hysteresis), "configured hysteresis holds")
	expect(
		not Rules.IsWarningVisible(true, threshold + hysteresis + 1, threshold, hysteresis),
		"configured warning clears after stepping inward"
	)
	for level, crestInset in GameConfig.MAP_GENERATION.SHIELD_BOUNDARY_TERRAIN.CREST_INSET_STUDS do
		expect(
			not Rules.IsWarningVisible(true, crestInset, threshold, hysteresis),
			`boundary ridge crest does not warn at level {level}`
		)
	end
	local start, step = Rules.GetArc(128, 0, 48, 3)
	expect(step > 0 and step * 128 <= 3.000001, "surface sampling spacing is bounded")
	expect(math.abs((start + step * 24)) < 0.000001, "arc is centered on the nearby frontier")
	local otherStart = Rules.GetArc(128, step * 0.25, 48, 3)
	expect(start == otherStart, "sub-sample movement reuses grounded geometry")
	start, step = Rules.GetArc(8, 0, 48, 3)
	expect(math.abs(step * 48 - math.pi * 2) < 0.000001, "small pulse covers at most one circle")
	start, step = Rules.GetArc(0, 0, 48, 3)
	expect(step == 0, "invalid radius emits no geometry")
	start, step = Rules.GetArc(1024, math.pi, 48, 3)
	expect(step * 1024 <= 3.000001, "outer frontier retains local sample resolution")
	print("[RevealBoundaryRulesTests] Passed", cases)
	return { casesTested = cases }
end

return table.freeze(Tests)
