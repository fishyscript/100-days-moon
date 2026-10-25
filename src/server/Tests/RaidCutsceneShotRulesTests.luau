--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.RaidCutsceneShotRules)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RaidCutsceneShotRulesTests] {message}`)
		count += 1
	end
	local config = GameConfig.RAIDS.PRESENTATION.CUTSCENE.LANDING_SHOT
	local drop = Vector3.new(100, 5, -40)
	for _, facing in { Vector3.xAxis, Vector3.new(-1, 0, 0), Vector3.zAxis, Vector3.new(0, 0, -1) } do
		local pose, target = Rules.Build(drop, facing, 0, config)
		expect(
			(pose.Position - (drop + facing * 70 + Vector3.yAxis * 12)).Magnitude < 1e-5,
			"camera on camp side above drop"
		)
		expect((target - (drop + Vector3.yAxis * 14)).Magnitude < 1e-5, "target above drop")
		expect(pose.LookVector:Dot((target - pose.Position).Unit) > 0.9999, "camera aims at landing")
	end
	local raised = Rules.Build(drop, Vector3.xAxis, 30, config)
	expect(math.abs(raised.Position.Y - 42) < 1e-5, "higher ground lifts camera")
	local lifted = Rules.Build(drop, Vector3.xAxis, 30, config, 16)
	expect(math.abs(lifted.Position.Y - 58) < 1e-5, "line-of-sight raise lifts camera further")
	for _, invalid in { -1, math.huge, 0 / 0 } do
		expect(not pcall(Rules.Build, drop, Vector3.xAxis, 0, config, invalid), "reject invalid raise")
	end

	local sideCosine = math.cos(math.rad(config.SIDE_ANGLE_DEGREES))
	for _, toward in { Vector3.xAxis, Vector3.new(0, 0, -1), Vector3.new(0.6, 0, 0.8) } do
		local left = Rules.GetShotDirection(toward, 1, config)
		local right = Rules.GetShotDirection(toward, -1, config)
		for _, direction in { left, right } do
			expect(math.abs(direction.Magnitude - 1) < 1e-5 and direction.Y == 0, "shot direction is flat unit")
			expect(math.abs(direction:Dot(toward) - sideCosine) < 1e-5, "shot direction turned by the side angle")
		end
		expect(left:Cross(toward).Y * right:Cross(toward).Y < 0, "the two sides turn opposite ways")
		expect((left - right).Magnitude > 1e-3, "the two sides differ")
	end
	local straight = table.clone(config) :: any
	straight.SIDE_ANGLE_DEGREES = 0
	expect(
		(Rules.GetShotDirection(Vector3.xAxis, 1, straight) - Vector3.xAxis).Magnitude < 1e-5,
		"zero angle keeps the axis"
	)
	for _, side in { 0, 2, 0.5 } do
		expect(not pcall(Rules.GetShotDirection, Vector3.xAxis, side, config), "reject invalid side")
	end
	for _, angle in { -1, 180, math.huge, 0 / 0 } do
		local bad = table.clone(config) :: any
		bad.SIDE_ANGLE_DEGREES = angle
		expect(not pcall(Rules.GetShotDirection, Vector3.xAxis, 1, bad), "reject invalid side angle")
	end
	for _, toward in { Vector3.zero, Vector3.yAxis, Vector3.new(2, 0, 0) } do
		expect(not pcall(Rules.GetShotDirection, toward, 1, config), "reject invalid shield direction")
	end
	for _, facing in
		{ Vector3.zero, Vector3.yAxis, Vector3.new(2, 0, 0), Vector3.new(math.huge, 0, 0), Vector3.new(0 / 0, 0, 0) }
	do
		expect(not pcall(Rules.Build, drop, facing, 0, config), "reject degenerate/nonfinite/nonunit facing")
	end
	for _, invalid in { math.huge, -math.huge, 0 / 0 } do
		expect(not pcall(Rules.Build, Vector3.new(invalid, 0, 0), Vector3.xAxis, 0, config), "reject invalid drop")
		expect(not pcall(Rules.Build, drop, Vector3.xAxis, invalid, config), "reject invalid ground")
		for _, key in { "CAMERA_BACK_STUDS", "CAMERA_HEIGHT_STUDS", "TARGET_HEIGHT_STUDS" } do
			local bad = table.clone(config) :: any
			bad[key] = invalid
			expect(not pcall(Rules.Build, drop, Vector3.xAxis, 0, bad), `reject invalid {key}`)
		end
	end
	for _, key in { "CAMERA_BACK_STUDS", "CAMERA_HEIGHT_STUDS", "TARGET_HEIGHT_STUDS" } do
		local bad = table.clone(config) :: any
		bad[key] = -1
		expect(not pcall(Rules.Build, drop, Vector3.xAxis, 0, bad), `reject negative {key}`)
	end
	return { casesTested = count }
end
return Tests
