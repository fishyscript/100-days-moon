--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local Tests = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function finiteFrame(frame: CFrame): boolean
	for _, component in { frame:GetComponents() } do
		if not isFinite(component) then
			return false
		end
	end
	return true
end

local function inView(camera: CFrame, fieldOfView: number, aspect: number, point: Vector3): boolean
	local relative = point - camera.Position
	local forward = relative:Dot(camera.LookVector)
	if forward <= 0 then
		return false
	end
	local halfHeight = math.tan(math.rad(fieldOfView) * 0.5) * forward
	return math.abs(relative:Dot(camera.UpVector)) <= halfHeight
		and math.abs(relative:Dot(camera.RightVector)) <= halfHeight * aspect
end

function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RunIntroShotRulesTests] {message}`)
		count += 1
	end
	local config = GameConfig.RUN_INTRO
	local spawnOffsets = GameConfig.RUN_OPENING.INITIAL_SPAWN.OFFSETS

	-- No real character may be on screen: every slot at every distance, turned through every
	-- bearing, from feet to head and allowing for a camp a few studs above or below the ship.
	local aspects = { 4 / 3, 16 / 10, 16 / 9, 2.16, 21 / 9 }
	local heights = { -4, 0, 4, 8, 12 }
	local turns = config.LANDING.BEARING_COUNT
	for _, shot in config.SHOTS do
		for _, sampleAlpha in { 0, 0.25, 0.5, 0.75, 1 } do
			local camera = Rules.GetCameraFrame(shot, sampleAlpha, CFrame.identity)
			expect(finiteFrame(camera), `{shot.id} pose is finite`)
			-- A shot that faces camp hides the real characters instead.
			local checkedAspects: { number } = if shot.showsCamp then {} else aspects
			for _, aspect in checkedAspects do
				local fieldOfView =
					Rules.GetFieldOfView(shot.fieldOfView, aspect, config.REFERENCE_ASPECT, config.MAX_FIELD_OF_VIEW)
				for _, distance in config.LANDING.DISTANCE_STUDS do
					for turn = 0, turns - 1 do
						local angle = turn / turns * math.pi * 2
						local cosine, sine = math.cos(angle), math.sin(angle)
						for _, offset in spawnOffsets do
							local x = offset.X * cosine - offset.Z * sine
							local z = distance + offset.X * sine + offset.Z * cosine
							for _, height in heights do
								assert(
									not inView(camera, fieldOfView, aspect, Vector3.new(x, height, z)),
									`[RunIntroShotRulesTests] {shot.id} shows a spawn slot at aspect {aspect}`
								)
							end
						end
					end
				end
			end
			count += 1
		end
	end

	local shot = config.SHOTS[1]
	expect(Rules.GetShotAlpha(shot, shot.startsAt, false) == 0, "alpha starts at 0")
	expect(Rules.GetShotAlpha(shot, shot.endsAt, false) == 1, "alpha ends at 1")
	expect(Rules.GetShotAlpha(shot, shot.startsAt - 5, false) == 0, "alpha clamps before the shot")
	expect(Rules.GetShotAlpha(shot, shot.endsAt + 5, false) == 1, "alpha clamps after the shot")
	expect(Rules.GetShotAlpha(shot, shot.startsAt, true) == 0.5, "reduced motion holds the midpoint")
	expect(Rules.GetShotAlpha(shot, shot.endsAt, true) == 0.5, "reduced motion doesn't travel")

	local frame = Rules.GetCameraFrame(shot, 0, CFrame.new(10, 20, 30))
	expect(
		(frame.Position - (shot.fromPosition + Vector3.new(10, 20, 30))).Magnitude < 1e-5,
		"pose is landing relative"
	)

	expect(Rules.GetFieldOfView(60, 16 / 9, 16 / 9, 85) == 60, "reference aspect keeps the shot")
	expect(Rules.GetFieldOfView(60, 21 / 9, 16 / 9, 85) == 60, "wider screens keep the shot")
	local narrow = Rules.GetFieldOfView(60, 4 / 3, 16 / 9, 85)
	expect(narrow > 60 and narrow <= 85, "narrow screens widen the shot")
	expect(Rules.GetFieldOfView(80, 1, 16 / 9, 85) == 85, "field of view is capped")
	expect(Rules.GetFieldOfView(60, 0, 16 / 9, 85) == 60, "a zero viewport keeps the shot")
	expect(Rules.GetFieldOfView(60, 0 / 0, 16 / 9, 85) == 60, "a NaN viewport keeps the shot")
	local walk = config.SHOTS[#config.SHOTS]
	expect(walk.showsCamp == true and walk.followsWalk == true, "only the last shot faces camp and follows the crew")
	for index = 1, #config.SHOTS - 1 do
		expect(not config.SHOTS[index].showsCamp, "every earlier shot looks away from camp")
	end
	expect(
		Rules.GetShotAlpha(walk, walk.moveStartsAt :: number, false) == 0,
		"the camera stays close until the pull-out"
	)
	expect(Rules.GetShotAlpha(walk, walk.startsAt + 1, false) == 0, "the walk starts in third person")
	expect(Rules.GetShotAlpha(walk, walk.endsAt, false) == 1, "the pull-out finishes with the shot")
	expect(Rules.GetFollowSeconds(walk, walk.startsAt - 1, false) == 0, "no following before the shot")
	expect(
		Rules.GetFollowSeconds(walk, walk.endsAt + 9, false) == walk.endsAt - walk.startsAt,
		"following stops with the shot"
	)
	expect(Rules.GetFollowSeconds(shot, shot.endsAt, false) == 0, "other shots don't follow")
	expect(
		Rules.GetFollowSeconds(walk, walk.startsAt, true) == Rules.GetFollowSeconds(walk, walk.endsAt, true),
		"reduced motion holds still"
	)
	local walkSeconds = walk.endsAt - walk.startsAt
	local closeUp = Rules.GetCameraFrame(walk, 0, CFrame.identity, 0)
	local pulledOut = Rules.GetCameraFrame(walk, 1, CFrame.identity, walkSeconds)
	expect(closeUp.Position.Y < 10, "the walk starts near the crew's height")
	expect(pulledOut.Position.Y > 30, "the walk ends high above them")
	for index = 1, config.MAX_CREW do
		local startFrame = Rules.GetCrewFrame(index, walk.startsAt)
		local endFrame = Rules.GetCrewFrame(index, walk.endsAt)
		expect(startFrame.LookVector.Z > 0.99 and endFrame.LookVector.Z > 0.99, "the crew walks toward camp")
		expect(endFrame.Position.Z > startFrame.Position.Z, "the crew moves forward")
		expect(closeUp.Position.Z < startFrame.Position.Z, "the camera starts behind the crew")
		for _, aspect in aspects do
			local fieldOfView =
				Rules.GetFieldOfView(walk.fieldOfView, aspect, config.REFERENCE_ASPECT, config.MAX_FIELD_OF_VIEW)
			expect(
				inView(closeUp, fieldOfView, aspect, startFrame.Position + Vector3.new(0, 5, 0)),
				"crew fill the start"
			)
			expect(inView(pulledOut, fieldOfView, aspect, endFrame.Position), "crew stay in frame as it pulls out")
		end
	end
	local reachedCamp = config.CREW.STAND_POINTS[1].Z + Rules.GetWalkOutStuds()
	expect(reachedCamp < config.LANDING.DISTANCE_STUDS[1], "the crew stops short of the camp centre")

	local shuttle = config.SHUTTLE
	local forward = Vector3.new(0, 0, -1)
	local touchdown = Rules.GetShuttleFrame(6.4, forward)
	expect(touchdown.Position.Magnitude < 1e-5, "the ship is down at 6.4 s")
	for _, elapsed in { 7, 10, 13.5 } do
		expect(Rules.GetShuttleFrame(elapsed, forward).Position.Magnitude < 1e-5, "the ship stays put on the ground")
	end
	for elapsed = 0, 24.9, 0.1 do
		local pose = Rules.GetShuttleFrame(elapsed, forward)
		assert(finiteFrame(pose), "[RunIntroShotRulesTests] shuttle pose is finite")
		assert(pose.Position.Y >= -1e-5, `[RunIntroShotRulesTests] shuttle goes underground at {elapsed}`)
	end
	count += 1
	for elapsed = 0.1, 6.3, 0.1 do
		local earlier = Rules.GetShuttleFrame(elapsed - 0.1, forward)
		local later = Rules.GetShuttleFrame(elapsed, forward)
		assert(later.Position.Y <= earlier.Position.Y + 1e-5, "[RunIntroShotRulesTests] descent never climbs")
	end
	count += 1
	local justBefore = Rules.GetShuttleFrame(19.19, forward)
	local justAfter = Rules.GetShuttleFrame(19.21, forward)
	expect((justBefore.Position - justAfter.Position).Magnitude < 12, "the fall starts where the climb ended")
	local ended = Rules.GetShuttleFrame(24.9, forward)
	expect(math.abs(ended.Position.Y - shuttle.FALL.END_HEIGHT_STUDS) < 1e-5, "the fall ends near the horizon")
	expect(Rules.GetShuttleFrame(99, forward).Position.Y == ended.Position.Y, "the fall holds after it ends")
	expect(finiteFrame(Rules.GetShuttleFrame(-5, forward)), "before the track holds the first key")

	local straight = Rules.GetFallDirection(CFrame.identity, nil, 25)
	expect((straight - forward).Magnitude < 1e-5, "no wreck falls straight ahead")
	local nanFall = Rules.GetFallDirection(CFrame.identity, 0 / 0, 25)
	expect((nanFall - forward).Magnitude < 1e-5, "a NaN wreck falls straight ahead")
	local ahead = Rules.GetFallDirection(CFrame.identity, math.pi, 25)
	expect((ahead - forward).Magnitude < 1e-5, "a wreck ahead falls straight ahead")
	local behind = Rules.GetFallDirection(CFrame.identity, 0, 25)
	expect(math.abs(math.deg(math.atan2(behind.X, -behind.Z))) <= 25 + 1e-5, "the fall is kept in frame")
	local turned = Rules.GetFallDirection(CFrame.identity, math.pi * 0.9, 25)
	expect(turned.X > 0 and turned.Z < 0, "the fall turns toward the wreck")
	expect(math.abs(turned.Magnitude - 1) < 1e-5 and turned.Y == 0, "the fall is flat and unit")

	local ramp = shuttle.RAMP
	expect(math.abs(Rules.GetRampRadians(0) - math.rad(ramp.CLOSED_DEGREES)) < 1e-5, "ramp starts closed")
	expect(math.abs(Rules.GetRampRadians(11) - math.rad(ramp.OPEN_DEGREES)) < 1e-5, "ramp opens")
	expect(math.abs(Rules.GetRampRadians(14) - math.rad(ramp.CLOSED_DEGREES)) < 1e-5, "ramp closes before liftoff")
	expect(ramp.CLOSES_AT + ramp.CLOSE_SECONDS <= shuttle.KEYS[5].at, "ramp is shut when the ship moves")
	expect(shuttle.THRUSTER_LIGHT.LANDS_AT == shuttle.KEYS[4].at, "the thruster light stops at touchdown")
	expect(shuttle.THRUSTER_LIGHT.LIFTS_AT == shuttle.KEYS[5].at, "the thruster light starts at liftoff")
	expect(shuttle.POD.BREAKS_AT == shuttle.FALL.STARTS_AT, "the pod breaks away as the fall starts")
	expect(shuttle.POD.BREAKS_AT == config.SKY_STAGE.HIT_AT, "the pod breaks away at the hit")
	local dustCues = config.GROUND_DUST.AT
	expect(#dustCues == 2, "dust plays at landing and at liftoff")
	expect(dustCues[1] < shuttle.THRUSTER_LIGHT.LANDS_AT, "the landing dust starts before touchdown")
	expect(dustCues[2] == shuttle.THRUSTER_LIGHT.LIFTS_AT, "the liftoff dust starts with the thrusters")
	local skyShot: typeof(config.SHOTS[1])? = nil
	for _, candidate in config.SHOTS do
		if candidate.id == config.SKY_STAGE.SHOT_ID then
			skyShot = candidate
		end
	end
	assert(skyShot, "[RunIntroShotRulesTests] the sky stage names a real shot")
	expect(skyShot.fromPosition == skyShot.toPosition, "the sky shot's camera holds still")
	expect(
		skyShot.startsAt < config.SKY_STAGE.HIT_AT and config.SKY_STAGE.HIT_AT < skyShot.endsAt,
		"the hit lands inside the sky shot"
	)
	local hitPoint = shuttle.KEYS[#shuttle.KEYS].position
	local stagePoint = Rules.GetSkyStagePoint(skyShot.fromPosition, hitPoint, config.SKY_STAGE.SCALE)
	local realSight = (hitPoint - skyShot.fromPosition).Unit
	local stageSight = (stagePoint - skyShot.fromPosition).Unit
	expect((realSight - stageSight).Magnitude < 1e-5, "the stage keeps the line of sight")
	expect((stagePoint - skyShot.fromPosition).Magnitude < 150, "the stage is close enough to beat the haze")
	expect(config.SKY_STAGE.FIRE_TRAIL_AT > config.SKY_STAGE.HIT_AT, "the fire trail starts after the hit")
	expect(config.SKY_STAGE.FIRE_TRAIL_LATEST_AT < skyShot.endsAt, "a late fire trail still starts inside the sky shot")
	expect(
		config.SKY_STAGE.FIRE_TRAIL_AT < config.SKY_STAGE.FIRE_TRAIL_LATEST_AT,
		"the fire trail's cue comes before its deadline"
	)

	local crew = config.CREW
	expect(#crew.STAND_POINTS == config.MAX_CREW, "a stand point for every crew member")
	for index = 1, config.MAX_CREW do
		local startsAt = Rules.GetCrewStartsAt(index)
		local _, startFraction, startVisible = Rules.GetCrewFrame(index, startsAt - 0.1)
		expect(startFraction == 0 and not startVisible, "crew wait inside the ship")
		local standing, fraction, visible = Rules.GetCrewFrame(index, 15)
		expect(fraction == 1 and visible, "crew finish walking by liftoff")
		expect((standing.Position - crew.STAND_POINTS[index]).Magnitude < 1e-5, "crew reach their stand point")
		expect(standing.LookVector.Z < -0.99, "crew turn to watch the ship")
		local walking = Rules.GetCrewFrame(index, startsAt + 0.3)
		expect(walking.LookVector.Z > 0.99, "crew walk toward camp")
		expect(crew.STAND_POINTS[index].Z >= crew.PATH[#crew.PATH].Z, "crew stand past the ramp")
	end
	local rampFoot = ramp.HINGE
		+ Vector3.new(0, -math.sin(math.rad(ramp.OPEN_DEGREES)), math.cos(math.rad(ramp.OPEN_DEGREES)))
			* ramp.LENGTH_STUDS
	expect(math.abs(rampFoot.Y) < 0.05, "the open ramp reaches the ground")
	expect((crew.PATH[2] - ramp.HINGE).Magnitude < 1e-5, "the crew's path turns at the hinge")
	expect((crew.PATH[#crew.PATH] - rampFoot).Magnitude < 0.1, "the crew's path ends at the ramp's foot")
	for _, elapsed in { 10.5, 11.2, 12 } do
		local onDeck = Rules.GetCrewFrame(1, elapsed).Position
		if onDeck.Z > ramp.HINGE.Z and onDeck.Z < rampFoot.Z then
			local deckHeight = ramp.HINGE.Y * (rampFoot.Z - onDeck.Z) / (rampFoot.Z - ramp.HINGE.Z)
			expect(math.abs(onDeck.Y - deckHeight) < 0.05, "the crew walks on the ramp's deck")
		end
	end
	local lastOffRamp = Rules.GetCrewStartsAt(config.MAX_CREW)
		+ ((crew.PATH[2] - crew.PATH[1]).Magnitude + (crew.PATH[3] - crew.PATH[2]).Magnitude)
			/ crew.WALK_STUDS_PER_SECOND
	expect(lastOffRamp <= ramp.CLOSES_AT, "the last of the crew is off the ramp before it closes")
	expect(Rules.GetCrewFrame(1, Rules.GetCrewStartsAt(1)).Position == crew.PATH[1], "crew start inside the hold")
	for index = 1, config.MAX_CREW do
		for other = index + 1, config.MAX_CREW do
			local gap = (crew.STAND_POINTS[index] - crew.STAND_POINTS[other]).Magnitude
			expect(gap >= 3, "crew don't stand inside each other")
		end
	end

	local center = Vector3.new(-24.5, 8.75, 0)
	local sites = Rules.GetCandidateSites(center, { 80, 96 }, 12)
	expect(#sites == 24, "every distance and bearing is a candidate")
	for _, site in sites do
		local flat = site.position - center
		expect(math.abs(Vector3.new(flat.X, 0, flat.Z).Magnitude - site.distance) < 1e-4, "site sits at its distance")
		expect(math.abs(site.outward.Magnitude - 1) < 1e-5, "site outward is a unit vector")
		local landing = Rules.GetLandingFrame(site.position, site.outward)
		expect((landing.LookVector - site.outward).Magnitude < 1e-5, "the nose points away from camp")
		expect(
			math.abs(Rules.GetYawToward(center, site.position) - site.bearingRadians) < 1e-5
				or math.abs(math.abs(Rules.GetYawToward(center, site.position) - site.bearingRadians) - math.pi * 2)
					< 1e-5,
			"yaw and bearing agree"
		)
	end

	local flatScore = Rules.ScoreSite({ 5, 5, 5, 5, 5 }, 0, 10)
	expect(flatScore == 0, "a flat clear site near the wreck is ideal")
	expect(Rules.ScoreSite({ 5, 7, 5, 5, 5 }, 0, 10) > flatScore, "slope costs score")
	expect(Rules.ScoreSite({ 5, 5, 5, 5, 5 }, 1, 10) > flatScore, "a blocked camera costs score")
	expect(Rules.ScoreSite({ 5, 5, 5, 5, 5 }, 0, 120) > flatScore, "a far wreck costs score")
	expect(Rules.ScoreSite({ 5, 5, 5, 5, 5 }, 0, 60) == flatScore, "the wreck preference is a band")
	expect(Rules.ScoreSite({ 5, 5, 5, 5, 5 }, 0, nil) == flatScore, "no wreck costs nothing")
	expect(
		Rules.ScoreSite({ 5, 5, 5, 5, 5 }, 0, 180) < Rules.ScoreSite({ 5, 8, 5, 5, 5 }, 0, 0),
		"flat ground matters more than the wreck"
	)
	expect(math.abs(Rules.GetBearingOffsetDegrees(0, math.pi) - 180) < 1e-5, "opposite bearings are 180 apart")
	expect(math.abs(Rules.GetBearingOffsetDegrees(0.1, math.pi * 2 + 0.1)) < 1e-5, "bearings wrap")
	expect(math.abs(Rules.GetBearingOffsetDegrees(0.2, -0.2) - math.deg(0.4)) < 1e-5, "bearing offset is absolute")
	return { casesTested = count }
end
return Tests
