--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.CampConstructionRules)
local CONFIG = GameConfig.RUN_OPENING.CONSTRUCTION

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string)
		assert(condition, `[CampConstructionRulesTests] {message}`)
		cases += 1
	end
	local invalidStamps: { any } = { false, 0, -1, "100", math.huge, 0 / 0 }
	for _, stamp in invalidStamps do
		expect(Rules.GetStage(stamp, 101, false) == "Hidden", "invalid or unpublished timestamp revealed a machine")
		expect(not Rules.IsReady(stamp, 101), "invalid timestamp enabled machine interactions")
	end
	expect(Rules.GetStage(nil, 101, false) == "Hidden", "missing timestamp revealed a machine")
	expect(Rules.GetStage(100, 99, false) == "Hidden", "future timestamp revealed a machine")
	expect(Rules.GetStage(100, 100, false) == "Building", "timestamp did not begin construction")
	expect(Rules.GetStage(100, 100, true) == "Visible", "reduced motion should reveal without movement")
	expect(not Rules.IsReady(100, 100), "reduced motion must not accelerate authoritative readiness")
	expect(Rules.GetStage(100, 100 + CONFIG.DURATION_SECONDS, false) == "Visible", "late join replayed construction")
	expect(Rules.IsReady(100, 100 + CONFIG.DURATION_SECONDS), "completed build is not ready")
	expect(Rules.GetPartDelay(5, 5, 15) == 0, "bottom part should begin first")
	expect(
		Rules.GetPartDelay(15, 5, 15) == CONFIG.DURATION_SECONDS - CONFIG.PART_TWEEN_SECONDS,
		"top part should finish at the whole build deadline"
	)
	expect(Rules.GetPartDelay(10, 5, 15) > 0, "middle part lost bottom-to-top stagger")
	expect(Rules.GetPartDelay(5, 5, 5) == 0, "flat model should build together")
	expect(Rules.GetPartDelay(0, 5, 15) == 0, "stagger below range should clamp")
	local topDelay = Rules.GetPartDelay(15, 5, 15)
	expect(Rules.GetPartProgress(100, 100 + topDelay / 2, topDelay) == 0, "upper piece appeared too early")
	expect(Rules.GetPartProgress(100, 100 + CONFIG.PART_TWEEN_SECONDS / 2, 0) > 0, "mid-build catchup restarted")
	expect(Rules.GetPartProgress(100, 100 + CONFIG.DURATION_SECONDS, topDelay) == 1, "top piece missed deadline")
	expect(Rules.GetPartProgress(100, 200, topDelay) == 1, "finished piece replayed")
	local timeline = Rules.GetGeneratorCameraTimeline(100)
	expect(timeline.cameraAt == 100 + CONFIG.CAMERA.PREPARE_LEAD_SECONDS, "camera lost replication lead")
	expect(timeline.buildAt == timeline.cameraAt + CONFIG.CAMERA.APPROACH_SECONDS, "build starts before camera arrives")
	expect(timeline.returnAt == timeline.buildAt + CONFIG.DURATION_SECONDS, "camera leaves before the build completes")
	expect(timeline.gameplayAt == timeline.returnAt + CONFIG.CAMERA.RETURN_SECONDS, "controls return before the camera")
	expect(Rules.GetCameraPhase(timeline, 100) == "Lead", "lead camera phase missing")
	expect(Rules.GetCameraPhase(timeline, timeline.cameraAt) == "Approach", "camera approach missing")
	expect(Rules.GetCameraPhase(timeline, timeline.buildAt) == "Build", "construction view missing")
	expect(Rules.GetCameraPhase(timeline, timeline.returnAt) == "Return", "return phase missing")
	expect(Rules.GetCameraPhase(timeline, timeline.gameplayAt) == "Complete", "camera deadline replays")
	expect(
		Rules.GetCameraPhase(timeline, timeline.gameplayAt + 100) == "Complete",
		"late arrival replays completed camera"
	)
	return { casesTested = cases }
end

return Tests
