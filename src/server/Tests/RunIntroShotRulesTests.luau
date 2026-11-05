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
			-- A shot that faces camp hides the real characters instead, and the chase and cabin
			-- shots are far above the map.
			local checkedAspects: { number } = if shot.showsCamp or not Rules.IsLandingShot(shot) then {} else aspects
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
	-- The walk glides in from the fall instead of cutting, then holds close before pulling out.
	local blendIn = walk.blendInSeconds :: number
	expect(config.SHOTS[#config.SHOTS - 1].id == "TheFall", "the walk follows the fall")
	expect(Rules.GetBlendInAlpha(walk, walk.startsAt, false) == 0, "the walk opens where the fall ended")
	expect(Rules.GetBlendInAlpha(walk, walk.startsAt + blendIn, false) == 1, "the glide settles")
	expect(Rules.GetBlendInAlpha(walk, walk.startsAt, true) == 1, "reduced motion keeps a hard cut")
	for index = 1, #config.SHOTS - 1 do
		local other = config.SHOTS[index]
		expect(Rules.GetBlendInAlpha(other, other.startsAt, false) == 1, `{other.id} cuts in`)
	end
	expect(walk.startsAt + blendIn < (walk.moveStartsAt :: number), "the glide settles before the pull-out")
	expect(
		config.SHOTS[#config.SHOTS - 1].endsAt - config.SKY_STAGE.IMPACT.AT >= 1,
		"a beat on the impact before the glide"
	)
	local walkSeconds = walk.endsAt - walk.startsAt
	local closeUp = Rules.GetCameraFrame(walk, 0, CFrame.identity, 0)
	local pulledOut = Rules.GetCameraFrame(walk, 1, CFrame.identity, walkSeconds)
	expect(closeUp.Position.Y < 10, "the walk starts near the crew's height")
	expect(pulledOut.Position.Y > 30, "the walk ends high above them")
	for index = 1, config.MAX_CREW do
		local startFrame = Rules.GetCrewFrame(index, walk.startsAt)
		local endFrame = Rules.GetCrewFrame(index, walk.endsAt)
		expect(
			startFrame.LookVector.Z < -0.99 and endFrame.LookVector.Z < -0.99,
			"the crew walks away from camp, toward the crash"
		)
		expect(endFrame.Position.Z < startFrame.Position.Z, "the crew moves forward")
		expect(closeUp.Position.Z > startFrame.Position.Z, "the camera starts behind the crew")
		for _, aspect in aspects do
			local fieldOfView =
				Rules.GetFieldOfView(walk.fieldOfView, aspect, config.REFERENCE_ASPECT, config.MAX_FIELD_OF_VIEW)
			-- The shot starts close on the centre astronaut, the local player.
			if index == 1 then
				expect(
					inView(closeUp, fieldOfView, aspect, startFrame.Position + Vector3.new(0, 5, 0)),
					"the local player fills the start"
				)
				expect(
					(closeUp.Position - (startFrame.Position + Vector3.new(0, 5, 0))).Magnitude < 7,
					"the camera starts close to the local player"
				)
			end
			expect(inView(pulledOut, fieldOfView, aspect, endFrame.Position), "crew stay in frame as it pulls out")
		end
	end
	local walkedOut = Rules.GetWalkOutOffset(walk.endsAt)
	expect(
		walkedOut.Z < 0 and math.abs(walkedOut.Magnitude - Rules.GetWalkOutStuds()) < 1e-5,
		"the crew walks away from camp"
	)
	expect(closeUp.LookVector.Z < 0 and pulledOut.LookVector.Z < 0, "the last shot looks away from camp")

	local shuttle = config.SHUTTLE
	local forward = Vector3.new(0, 0, -1)
	local landsAt = shuttle.THRUSTER_LIGHT.LANDS_AT
	local liftsAt = shuttle.THRUSTER_LIGHT.LIFTS_AT
	local fall = shuttle.FALL
	local touchdown = Rules.GetShuttleFrame(landsAt, forward)
	expect(touchdown.Position.Magnitude < 1e-5, "the ship is down at touchdown")
	for _, elapsed in { landsAt + 0.5, (landsAt + liftsAt) * 0.5, liftsAt - 0.1 } do
		expect(Rules.GetShuttleFrame(elapsed, forward).Position.Magnitude < 1e-5, "the ship stays put on the ground")
	end
	for elapsed = 0, fall.ENDS_AT, 0.1 do
		local pose = Rules.GetShuttleFrame(elapsed, forward)
		assert(finiteFrame(pose), "[RunIntroShotRulesTests] shuttle pose is finite")
		assert(pose.Position.Y >= -1e-5, `[RunIntroShotRulesTests] shuttle goes underground at {elapsed}`)
	end
	count += 1
	for elapsed = shuttle.KEYS[1].at + 0.1, landsAt - 0.1, 0.1 do
		local earlier = Rules.GetShuttleFrame(elapsed - 0.1, forward)
		local later = Rules.GetShuttleFrame(elapsed, forward)
		assert(later.Position.Y <= earlier.Position.Y + 1e-5, "[RunIntroShotRulesTests] descent never climbs")
	end
	count += 1
	local justBefore = Rules.GetShuttleFrame(fall.STARTS_AT - 0.01, forward)
	local justAfter = Rules.GetShuttleFrame(fall.STARTS_AT + 0.01, forward)
	expect((justBefore.Position - justAfter.Position).Magnitude < 12, "the fall starts where the climb ended")
	local ended = Rules.GetShuttleFrame(fall.ENDS_AT, forward)
	expect(math.abs(ended.Position.Y - fall.END_HEIGHT_STUDS) < 1e-5, "the fall ends on the ground")
	expect(fall.END_HEIGHT_STUDS == 0, "the ship is seen to hit the ground")
	expect(fall.ENDS_AT == config.SKY_STAGE.IMPACT.AT, "the impact plays where the fall ends")

	-- The chase: nose first, fast, and far above the map.
	local chase = shuttle.CHASE
	local chaseStart = Rules.GetShuttleFrame(chase.STARTS_AT, forward)
	local chaseEnd = Rules.GetShuttleFrame(chase.ENDS_AT, forward)
	local travel = chaseEnd.Position - chaseStart.Position
	expect(travel.Magnitude / (chase.ENDS_AT - chase.STARTS_AT) > 300, "the ship streaks through the chase")
	expect(chaseStart.LookVector:Dot(travel.Unit) > 0.999, "the ship flies nose first")
	expect(chaseEnd.Position.Y > 1000, "the chase is high above the map")
	expect(chase.ENDS_AT < shuttle.KEYS[1].at, "the chase ends before the approach")
	local chaseShot = config.SHOTS[1]
	expect(chaseShot.space == "Ship" and chaseShot.startsAt == chase.STARTS_AT, "the first shot chases the ship")
	expect(chaseShot.endsAt == chase.ENDS_AT, "the chase shot ends with the chase")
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
	local openAt = ramp.OPENS_AT + ramp.OPEN_SECONDS + 0.2
	expect(math.abs(Rules.GetRampRadians(openAt) - math.rad(ramp.OPEN_DEGREES)) < 1e-5, "ramp opens")
	expect(
		math.abs(Rules.GetRampRadians(ramp.CLOSES_AT + ramp.CLOSE_SECONDS) - math.rad(ramp.CLOSED_DEGREES)) < 1e-5,
		"ramp closes before liftoff"
	)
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
	expect(
		config.SKY_STAGE.NEAR_SCALE > 0 and config.SKY_STAGE.NEAR_SCALE < config.SKY_STAGE.SCALE,
		"the fireball and impact stage is nearer than the sky stage"
	)
	local fallShot = config.SHOTS[#config.SHOTS - 1]
	expect(fallShot.id == "TheFall" and fallShot.tracksShuttle == true, "the fall shot follows the ship down")
	expect(
		fallShot.fromPosition == skyShot.fromPosition and fallShot.toPosition == skyShot.fromPosition,
		"the fall shot only turns, so the sky stage keeps its line of sight"
	)
	expect(fallShot.startsAt == skyShot.endsAt, "the fall follows the hit")
	expect(
		fallShot.startsAt < config.SKY_STAGE.IMPACT.AT and config.SKY_STAGE.IMPACT.AT < fallShot.endsAt,
		"the impact lands inside the fall shot"
	)
	local impact = config.SKY_STAGE.IMPACT
	expect(impact.AT + impact.LATEST_START_SECONDS < fallShot.endsAt, "a late impact still starts inside the fall")

	-- The cut into the fall keeps the hit's framing, then the camera turns onto the ship.
	local hitTarget = Rules.GetShotTarget(skyShot, 1)
	local fallTarget = Rules.GetShotTarget(fallShot, 0)
	expect((hitTarget - fallTarget).Magnitude < 1e-5, "the fall opens where the hit was looking")
	local shipAtCut = Rules.GetShuttleFrame(fallShot.startsAt, forward).Position
	expect(
		(Rules.GetTrackingTarget(fallShot, fallShot.startsAt, fallTarget, shipAtCut) - fallTarget).Magnitude < 1e-5,
		"no jump at the cut"
	)
	local settled = fallShot.startsAt + (fallShot.trackBlendSeconds :: number)
	local shipSettled = Rules.GetShuttleFrame(settled, forward).Position
	expect(
		(Rules.GetTrackingTarget(fallShot, settled, Rules.GetShotTarget(fallShot, 0.2), shipSettled) - shipSettled).Magnitude
			< 1e-5,
		"the camera is on the ship once the turn ends"
	)
	-- What the fall camera really renders: no spawn slot in view, whichever way the ship falls.
	for _, wreckYaw in { math.pi, math.pi * 0.75, math.pi * 1.25, 0 } do
		local direction = Rules.GetFallDirection(CFrame.identity, wreckYaw, shuttle.FALL.MAX_TURN_DEGREES)
		for elapsed = fallShot.startsAt, fallShot.endsAt, 0.5 do
			local alpha = Rules.GetShotAlpha(fallShot, elapsed, false)
			local aim = Rules.GetTrackingTarget(
				fallShot,
				elapsed,
				Rules.GetShotTarget(fallShot, alpha),
				Rules.GetShuttleFrame(elapsed, direction).Position
			)
			local camera = CFrame.lookAt(fallShot.fromPosition, aim, Vector3.yAxis)
			for _, aspect in aspects do
				local fieldOfView = Rules.GetFieldOfView(
					fallShot.fieldOfView,
					aspect,
					config.REFERENCE_ASPECT,
					config.MAX_FIELD_OF_VIEW
				)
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
									"[RunIntroShotRulesTests] the fall camera shows a spawn slot"
								)
							end
						end
					end
				end
			end
		end
	end
	count += 1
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
		local _, arrived = Rules.GetCrewFrame(index, shuttle.THRUSTER_LIGHT.LIFTS_AT)
		expect(arrived == 1, "crew finish walking by liftoff")
		local standing, fraction, visible = Rules.GetCrewFrame(index, shuttle.THRUSTER_LIGHT.LIFTS_AT + 2)
		expect(fraction == 1 and visible, "crew stay at their stand points after liftoff")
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
	local firstStep = Rules.GetCrewStartsAt(1)
	for _, elapsed in { firstStep + 0.8, firstStep + 1.2, firstStep + 1.7 } do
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

	expect(crew.STAND_POINTS[1].X == 0, "slot 1, the local player, stands in the centre")
	local walkCamera = walk.fromPosition
	for index = 2, config.MAX_CREW do
		local stand = crew.STAND_POINTS[index]
		local between = stand.Z > crew.STAND_POINTS[1].Z and stand.Z < walkCamera.Z and math.abs(stand.X) < 2.5
		expect(not between, "nobody stands between the walk's camera and the local player")
	end
	expect(crew.FIRST_STEP_AT >= ramp.OPENS_AT + ramp.OPEN_SECONDS, "the crew wait for the ramp to open")

	-- Cabin: one seat per crew member, inside the bay, facing across it.
	local cabin = config.CABIN
	expect(#cabin.SEATS == config.MAX_CREW, "a seat for every crew member")
	for index = 1, config.MAX_CREW do
		local seat = Rules.GetSeatFrame(index)
		local position = seat.Position
		expect(math.abs(position.X) < cabin.SIZE.X * 0.5, "seats are inside the cabin")
		expect(position.Z > cabin.COCKPIT_Z and position.Z < cabin.SIZE.Z * 0.5, "seats are in the crew bay")
		expect(math.abs(seat.LookVector.X) > 0.99 and seat.LookVector.X * position.X < 0, "seats face across the bay")
		for other = index + 1, config.MAX_CREW do
			expect((position - Rules.GetSeatFrame(other).Position).Magnitude >= 2.5, "seats don't overlap")
		end
	end
	expect(math.abs(Rules.GetSeatFrame(1).Position.Z - cabin.BENCH_Z) < 1e-5, "seat 1 is the centre seat")
	local lastCabinShot = 0
	for _, candidate in config.SHOTS do
		if candidate.space == "Cabin" then
			lastCabinShot = math.max(lastCabinShot, candidate.endsAt)
			expect(candidate.startsAt >= chase.ENDS_AT, "the cabin shots follow the chase")
		end
	end
	expect(lastCabinShot == crew.SEATED_UNTIL, "the crew sit until the cabin shots end")
	expect(
		config.SHOTS[4].id == "FinalApproach" and config.SHOTS[4].startsAt == lastCabinShot,
		"the approach shot follows the cabin"
	)
	expect(shuttle.KEYS[1].at < lastCabinShot, "the ship is already moving, unseen, when its shot starts")

	-- Shake: still outside its windows, bounded inside, the same every time, and gone after the hit.
	expect(Rules.GetShake(0.5) == CFrame.identity, "no shake over the black")
	expect(Rules.GetShake(20) == CFrame.identity, "no shake on the approach")
	for _, window in config.SHAKE.WINDOWS do
		local peak = 0
		for elapsed = window.STARTS_AT, window.ENDS_AT - 0.01, 0.05 do
			local offset = Rules.GetShake(elapsed)
			peak = math.max(peak, offset.Position.Magnitude)
			assert(
				offset.Position.Magnitude <= window.AMPLITUDE_STUDS * 1.6,
				"[RunIntroShotRulesTests] shake stays inside its amplitude"
			)
		end
		count += 1
		expect(peak > 0, "the shake moves the camera")
		expect(Rules.GetShake(window.ENDS_AT) == CFrame.identity, "the shake ends with its window")
		local sample = (window.STARTS_AT + window.ENDS_AT) * 0.5
		expect(Rules.GetShake(sample) == Rules.GetShake(sample), "the shake is a pure function of scene time")
	end
	local hitShake = config.SHAKE.WINDOWS[2]
	expect(hitShake.STARTS_AT == config.SKY_STAGE.HIT_AT and hitShake.DECAYS, "the hit shakes, then settles")
	expect(
		Rules.GetShake(hitShake.ENDS_AT - 0.05).Position.Magnitude < hitShake.AMPLITUDE_STUDS * 0.05,
		"the shake has settled by its end"
	)

	-- Blur: clear, then a quick rise after the hit and a slow ease back.
	local blur = config.BLUR
	expect(Rules.GetBlurSize(blur.STARTS_AT - 0.1, false) == 0, "no blur before the hit")
	expect(
		math.abs(Rules.GetBlurSize(blur.STARTS_AT + blur.RISE_SECONDS + 0.1, false) - blur.SIZE) < 1e-5,
		"full blur after the rise"
	)
	local blurEnds = blur.STARTS_AT + blur.RISE_SECONDS + blur.HOLD_SECONDS + blur.FALL_SECONDS
	expect(Rules.GetBlurSize(blurEnds + 0.01, false) == 0, "the blur clears")
	expect(blurEnds <= fallShot.startsAt + 0.5, "the blur clears as the fall starts")
	expect(
		math.abs(Rules.GetBlurSize(blur.STARTS_AT + blur.RISE_SECONDS, true) - blur.SIZE * blur.REDUCED_MOTION_SCALE)
			< 1e-5,
		"reduced motion blurs less"
	)
	expect(blur.STARTS_AT == config.SKY_STAGE.HIT_AT, "the blur starts at the explosion")

	-- Crew order: the local player first, then the server's order, hostile values last.
	expect(Rules.CompareCrew(7, 3, 8, 1, 7), "the local player comes first")
	expect(not Rules.CompareCrew(8, 1, 7, 3, 7), "nobody comes before the local player")
	expect(Rules.CompareCrew(8, 1, 9, 2, 7), "others follow the server's order")
	expect(not Rules.CompareCrew(9, 2, 8, 1, 7), "the order is strict")
	expect(not Rules.CompareCrew(8, 1, 8, 1, 7), "an entry never comes before itself")
	expect(Rules.CompareCrew(8, 1, 9, 0 / 0, 7), "a NaN order sorts last")
	expect(not Rules.CompareCrew(9, 0 / 0, 9, 0 / 0, 7), "two NaN orders don't contradict each other")
	expect(Rules.CompareCrew(8, 2, 9, "1", 7), "a non-number order sorts last")
	local sorted = { { 9, 3 }, { 7, 2 }, { 8, 0 / 0 }, { 6, 1 } }
	table.sort(sorted, function(a, b)
		return Rules.CompareCrew(a[1], a[2], b[1], b[2], 7)
	end)
	expect(
		sorted[1][1] == 7 and sorted[2][1] == 6 and sorted[3][1] == 9 and sorted[4][1] == 8,
		"a crew sorts into slots"
	)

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
