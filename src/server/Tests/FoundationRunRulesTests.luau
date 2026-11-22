--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DayProgressionRules = require(ReplicatedStorage.Shared.Modules.DayProgressionRules)
local FirstContactPresentationRules = require(ReplicatedStorage.Shared.Modules.FirstContactPresentationRules)
local RunReturnPolicy = require(ReplicatedStorage.Shared.Modules.RunReturnPolicy)
local RunRouteRules = require(ReplicatedStorage.Shared.Modules.RunRouteRules)
local ShieldFuelRules = require(ReplicatedStorage.Shared.Modules.ShieldFuelRules)

export type TestReport = {
	dayAdvanceCasesTested: number,
	firstContactTimingCasesTested: number,
	participantListsTested: number,
	preludeEventCasesTested: number,
	routeShapesTested: number,
	rejoinCasesTested: number,
	retryCasesTested: number,
	shieldFuelCasesTested: number,
}

local FoundationRunRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[FoundationRunRulesTests] {message}`, 3)
	end
end

local function baseRoute(timestamp: number): any
	return {
		runId = "run-a",
		accessCode = "server-only-code",
		privateServerId = "private-a",
		participantUserIds = { 202, 101 },
		status = "Active",
		jobId = "job-a",
		dayReached = 4,
		partySize = 2,
		createdAt = timestamp - 10,
		updatedAt = timestamp,
	}
end

local function baseUserRoute(timestamp: number): any
	return {
		runId = "run-a",
		status = "Grace",
		dayReached = 4,
		partySize = 2,
		expiresAt = timestamp + 60,
		updatedAt = timestamp,
	}
end

function FoundationRunRulesTests.Run(): TestReport
	local dayAdvanceCases = {
		{
			currentDay = 1,
			timerExpired = false,
			weaponReady = true,
			shieldReady = true,
			leadElapsed = true,
			expected = false,
		},
		{
			currentDay = 1,
			timerExpired = true,
			weaponReady = false,
			shieldReady = true,
			leadElapsed = true,
			expected = false,
		},
		{
			currentDay = 1,
			timerExpired = true,
			weaponReady = true,
			shieldReady = false,
			leadElapsed = true,
			expected = false,
		},
		{
			currentDay = 1,
			timerExpired = true,
			weaponReady = true,
			shieldReady = true,
			leadElapsed = false,
			expected = false,
		},
		{
			currentDay = 1,
			timerExpired = true,
			weaponReady = true,
			shieldReady = true,
			leadElapsed = true,
			expected = true,
		},
		{
			currentDay = 2,
			timerExpired = false,
			weaponReady = false,
			shieldReady = false,
			leadElapsed = false,
			expected = false,
		},
		{
			currentDay = 2,
			timerExpired = true,
			weaponReady = false,
			shieldReady = false,
			leadElapsed = false,
			expected = true,
		},
	}
	for index, case in dayAdvanceCases do
		expect(
			DayProgressionRules.CanAdvanceDay(
				case.currentDay,
				case.timerExpired,
				case.weaponReady,
				case.shieldReady,
				case.leadElapsed
			) == case.expected,
			`day-advance case {index} drifted`
		)
	end

	local firstContact = GameConfig.RAIDS.FIRST_CONTACT
	local warningSeconds = GameConfig.RAIDS.WARNING_SECONDS
	local dropLeadSeconds = GameConfig.RAIDS.DROP_LEAD_SECONDS
	local weaponToHostileSeconds = firstContact.WEAPON_TO_HOSTILE_SECONDS
	local preludeLeadSeconds = firstContact.PRELUDE_MIN_LEAD_SECONDS
	expect(warningSeconds == 4.5 and dropLeadSeconds == 0.35, "first-contact warning envelope changed")
	expect(
		dropLeadSeconds == (GameConfig.RAIDS.PRESENTATION :: any).CUTSCENE.PREPARE_LEAD_SECONDS,
		"the first-contact floor pads the raid cutscene with empty camera time"
	)
	expect(weaponToHostileSeconds == 25, "weapon-to-hostile guarantee changed")
	expect(
		firstContact.REQUIRED_GENERATOR_LEVEL == GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL,
		"first contact does not wait for shield startup"
	)
	expect(
		firstContact.EVENTS[1].secondsBeforeWarning == 10
			and firstContact.EVENTS[2].secondsBeforeWarning == 5
			and firstContact.EVENTS[3].secondsBeforeWarning == 1,
		"first-contact prelude event offsets changed"
	)
	expect(
		firstContact.SILHOUETTE_GROUND_OFFSET_STUDS == 0
			and firstContact.PRESENTATION.SILHOUETTE_FOCUS_SECONDS == 1.5
			and firstContact.PRESENTATION.SILHOUETTE_CROSS_SECONDS == 1.5,
		"silhouette grounding or presentation duration changed"
	)
	expect(
		math.abs(
			DayProgressionRules.GetPreWarningLeadSeconds(weaponToHostileSeconds, warningSeconds, dropLeadSeconds)
				- 20.15
		) < 1e-9,
		"first-contact pre-warning lead drifted"
	)
	local earlyWarningAt = DayProgressionRules.ResolveFirstContactWarningAt(
		120,
		60,
		0,
		weaponToHostileSeconds,
		warningSeconds,
		dropLeadSeconds,
		preludeLeadSeconds
	)
	expect(earlyWarningAt == 120, "early weapon delayed the minimum day-one warning")
	expect(
		math.abs(DayProgressionRules.GetHostilesNotBefore(earlyWarningAt, warningSeconds, dropLeadSeconds) - 124.85)
			< 1e-9,
		"early weapon hostile boundary drifted"
	)
	local lateWarningAt = DayProgressionRules.ResolveFirstContactWarningAt(
		120,
		130,
		0,
		weaponToHostileSeconds,
		warningSeconds,
		dropLeadSeconds,
		preludeLeadSeconds
	)
	expect(math.abs(lateWarningAt - 150.15) < 1e-9, "late weapon did not receive the configured pre-warning lead")
	expect(
		math.abs(DayProgressionRules.GetHostilesNotBefore(lateWarningAt, warningSeconds, dropLeadSeconds) - 155) < 1e-9,
		"late weapon hostile boundary was earlier than 25 seconds"
	)
	local lateShieldWarningAt = DayProgressionRules.ResolveFirstContactWarningAt(
		120,
		130,
		145,
		weaponToHostileSeconds,
		warningSeconds,
		dropLeadSeconds,
		preludeLeadSeconds
	)
	expect(lateShieldWarningAt == 155, "late shield readiness skipped the full prelude")
	expect(
		DayProgressionRules.GetPreWarningLeadSeconds(1.5, 0.5, 0.25) == 0.75,
		"Studio fast-mode pre-warning lead drifted"
	)
	local firstContactTimingCasesTested = 11

	local generator = GameConfig.GENERATOR
	local shieldFuelCasesTested = 0
	local function expectFuelAddition(
		level: number,
		fuelPercent: number,
		amount: number,
		expectedLevel: number,
		expectedFuelPercent: number,
		expectedLeveledUp: boolean
	)
		local nextLevel, nextFuelPercent, leveledUp = ShieldFuelRules.ResolveAddition(
			level,
			fuelPercent,
			amount,
			if level < generator.FIRST_ACTIVE_LEVEL
				then generator.ONBOARDING_FUEL_REQUIREMENT
				elseif level == #generator.LEVELS then generator.MAX_LEVEL_SHIELD_RAW_CAPACITY
				else generator.LEVELS[level].fuelRequirement,
			generator.MAX_FUEL_PERCENT,
			generator.LEVEL_UP_FUEL_PERCENT,
			#generator.LEVELS
		)
		expect(nextLevel == expectedLevel, `shield fuel level drifted from {level}`)
		expect(nextFuelPercent == expectedFuelPercent, `shield fuel percent drifted from {fuelPercent}`)
		expect(leveledUp == expectedLeveledUp, `shield level-up flag drifted from {level}`)
		shieldFuelCasesTested += 1
	end
	-- Half the 20-fuel opening requirement (was a stale 20 from an older 50-fuel requirement).
	expectFuelAddition(0, generator.INITIAL_FUEL_PERCENT, 10, 0, 50, false)
	expectFuelAddition(0, 80, 20, 1, generator.LEVEL_UP_FUEL_PERCENT, true)
	expectFuelAddition(0, generator.INITIAL_FUEL_PERCENT, 50, 1, generator.LEVEL_UP_FUEL_PERCENT, true)
	expectFuelAddition(1, generator.LEVEL_UP_FUEL_PERCENT, 50, 2, generator.LEVEL_UP_FUEL_PERCENT, true)
	expectFuelAddition(2, generator.LEVEL_UP_FUEL_PERCENT, 150, 3, generator.LEVEL_UP_FUEL_PERCENT, true)
	expectFuelAddition(4, generator.LEVEL_UP_FUEL_PERCENT, 750, 5, generator.LEVEL_UP_FUEL_PERCENT, true)
	-- Level 5 fills its tank and stays level 5 (playtest 2026-11-22, part 4).
	expectFuelAddition(5, generator.LEVEL_UP_FUEL_PERCENT, 750, 5, generator.MAX_FUEL_PERCENT, false)
	expectFuelAddition(5, 0, 150, 5, 10, false)
	for _, case in
		{
			{ level = 0, fuelPercent = 20, expected = false },
			{ level = 0, fuelPercent = generator.MAX_FUEL_PERCENT, expected = false },
			{ level = 1, fuelPercent = 0, expected = false },
			{ level = 1, fuelPercent = generator.LEVEL_UP_FUEL_PERCENT, expected = true },
		}
	do
		expect(
			ShieldFuelRules.IsActive(case.level, case.fuelPercent, generator.FIRST_ACTIVE_LEVEL) == case.expected,
			`shield activity drifted at level {case.level} fuel {case.fuelPercent}`
		)
		shieldFuelCasesTested += 1
	end

	local preludeEventCasesTested = 0
	local preludeStates = firstContact.STATES
	local function expectPreludeEvent(state: string, ageSeconds: number, expected: boolean)
		expect(
			FirstContactPresentationRules.ShouldAcceptEvent(
				state,
				preludeStates.ACTIVE,
				preludeStates.COMPLETE,
				ageSeconds,
				firstContact.STALE_EVENT_SECONDS
			) == expected,
			`prelude event acceptance drifted for {state} at {ageSeconds}`
		)
		preludeEventCasesTested += 1
	end
	expectPreludeEvent(preludeStates.ACTIVE, 0, true)
	expectPreludeEvent(preludeStates.COMPLETE, 1.5, true)
	expectPreludeEvent(preludeStates.COMPLETE, firstContact.STALE_EVENT_SECONDS + 0.01, false)
	expectPreludeEvent(preludeStates.CANCELLED, 0.1, false)

	local maxPartySize = GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE
	local tooMany: { number } = {}
	for userId = 1, maxPartySize + 1 do
		table.insert(tooMany, userId)
	end
	local participantCases: { any } = {
		{},
		{ 101, 101 },
		{ 0 },
		{ -1 },
		{ 1.5 },
		{ 0 / 0 },
		{ math.huge },
		tooMany,
		{ [1] = 101, [3] = 303 },
		{ [1] = 101, intruder = 202 },
	}
	expect(RunRouteRules.ValidateParticipantUserIds(nil) == nil, "nil participant list passed")
	for index, value in participantCases do
		expect(RunRouteRules.ValidateParticipantUserIds(value) == nil, `invalid participant list {index} passed`)
	end
	local sorted = RunRouteRules.ValidateParticipantUserIds({ 303, 101, 202 })
	expect(sorted ~= nil and sorted[1] == 101 and sorted[2] == 202 and sorted[3] == 303, "participants not sorted")

	local timestamp = 1000
	local normalized = RunRouteRules.NormalizeRoute(baseRoute(timestamp))
	expect(normalized ~= nil, "valid run route was rejected")
	local validRoute = normalized :: RunRouteRules.RunRoute
	expect(validRoute.participantUserIds[1] == 101, "run route participants were not normalized")
	expect(RunRouteRules.RouteContainsUser(validRoute, 202), "valid route membership was rejected")
	expect(not RunRouteRules.RouteContainsUser(validRoute, 303), "forged route membership was accepted")

	local invalidRouteCases: { any } = { false, {}, baseRoute(timestamp) }
	invalidRouteCases[3].runId = ""
	local emptyAccessCode = baseRoute(timestamp)
	emptyAccessCode.accessCode = ""
	table.insert(invalidRouteCases, emptyAccessCode)
	local invalidStatus = baseRoute(timestamp)
	invalidStatus.status = "Grace"
	table.insert(invalidRouteCases, invalidStatus)
	local mismatchedParty = baseRoute(timestamp)
	mismatchedParty.partySize = 1
	table.insert(invalidRouteCases, mismatchedParty)
	local duplicateParticipant = baseRoute(timestamp)
	duplicateParticipant.participantUserIds = { 101, 101 }
	table.insert(invalidRouteCases, duplicateParticipant)
	local invalidDay = baseRoute(timestamp)
	invalidDay.dayReached = 0
	table.insert(invalidRouteCases, invalidDay)
	local invalidTimestamp = baseRoute(timestamp)
	invalidTimestamp.updatedAt = 0
	table.insert(invalidRouteCases, invalidTimestamp)
	for index, value in invalidRouteCases do
		expect(RunRouteRules.NormalizeRoute(value) == nil, `invalid run route {index} passed`)
	end

	local normalizedUserRoute = RunRouteRules.NormalizeUserRoute(baseUserRoute(timestamp))
	expect(normalizedUserRoute ~= nil, "valid user route was rejected")
	for _, status in { "Reserved", "Active", "Grace", "Abandoned", "Expired" } do
		local candidate = baseUserRoute(timestamp)
		candidate.status = status
		expect(RunRouteRules.NormalizeUserRoute(candidate) ~= nil, `valid user status {status} was rejected`)
	end
	local invalidUserRoute = baseUserRoute(timestamp)
	invalidUserRoute.status = "Closed"
	expect(RunRouteRules.NormalizeUserRoute(invalidUserRoute) == nil, "invalid user status passed")

	local userRoute = normalizedUserRoute :: RunRouteRules.UserRoute
	expect(RunRouteRules.IsAvailableRejoin(userRoute, validRoute, 101, timestamp), "valid rejoin was rejected")
	local unavailableCases = 0
	local function expectUnavailable(
		candidateUserRoute: any,
		candidateRoute: any,
		userId: number,
		now: number,
		label: string
	)
		expect(
			not RunRouteRules.IsAvailableRejoin(candidateUserRoute, candidateRoute, userId, now),
			`{label} remained rejoinable`
		)
		unavailableCases += 1
	end
	expectUnavailable(nil, validRoute, 101, timestamp, "missing user route")
	expectUnavailable(userRoute, nil, 101, timestamp, "missing run route")
	expectUnavailable(userRoute, validRoute, 303, timestamp, "forged user")
	expectUnavailable(userRoute, validRoute, 101, userRoute.expiresAt, "expired grace")
	local finalDepartureRoute = table.clone(validRoute)
	finalDepartureRoute.protocolVersion = GameConfig.FOUNDATION.RUN_SESSION.ROUTE_PROTOCOL_VERSION
	expectUnavailable(userRoute, finalDepartureRoute, 101, timestamp, "final-departure route")
	local connectedUserRoute = table.clone(userRoute)
	connectedUserRoute.status = "Active"
	expectUnavailable(connectedUserRoute, validRoute, 101, timestamp, "connected user")
	local closedRoute = table.clone(validRoute)
	closedRoute.status = "Closed"
	expectUnavailable(userRoute, closedRoute, 101, timestamp, "closed run")
	local noJobRoute = table.clone(validRoute)
	noJobRoute.jobId = ""
	expectUnavailable(userRoute, noJobRoute, 101, timestamp, "missing active job")
	local staleRoute = table.clone(validRoute)
	staleRoute.updatedAt = timestamp - GameConfig.FOUNDATION.RUN_SESSION.ROUTE_TTL_SECONDS
	expectUnavailable(userRoute, staleRoute, 101, timestamp, "stale heartbeat")

	local config = GameConfig.RUN_RETURN
	local retryCases = 0
	local function expectRetry(
		decision: RunReturnPolicy.RetryDecision,
		delaySeconds: number,
		rematch: boolean,
		label: string
	)
		expect(decision.delaySeconds == delaySeconds, `{label} used the wrong delay`)
		expect(decision.rematch == rematch, `{label} used the wrong destination policy`)
		retryCases += 1
	end
	expectRetry(
		RunReturnPolicy.AfterAttemptFailure(1, config),
		config.TELEPORT_RETRY_DELAY_SECONDS,
		false,
		"first failure"
	)
	expectRetry(
		RunReturnPolicy.AfterAttemptFailure(config.TELEPORT_ATTEMPT_LIMIT, config),
		config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
		false,
		"budget exhausted"
	)
	expectRetry(
		RunReturnPolicy.AfterAttemptFailure(config.TELEPORT_ATTEMPT_LIMIT + 100, config),
		config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
		false,
		"persistent retry"
	)
	expectRetry(
		RunReturnPolicy.AfterInitFailure("Failure", 1, config),
		config.TELEPORT_RETRY_DELAY_SECONDS,
		false,
		"generic init failure"
	)
	expectRetry(
		RunReturnPolicy.AfterInitFailure("Flooded", 1, config),
		config.TELEPORT_FLOODED_RETRY_DELAY_SECONDS,
		false,
		"flooded init failure"
	)
	expectRetry(
		RunReturnPolicy.AfterInitFailure("GameFull", 1, config),
		config.TELEPORT_RETRY_DELAY_SECONDS,
		true,
		"full lobby"
	)
	expectRetry(
		RunReturnPolicy.AfterInitFailure("Unauthorized", 1, config),
		config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
		false,
		"unknown init failure"
	)
	expectRetry(
		RunReturnPolicy.AfterInitFailure("Flooded", config.TELEPORT_ATTEMPT_LIMIT, config),
		config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
		false,
		"flooded after budget"
	)
	expectRetry(
		RunReturnPolicy.AfterInitFailure("GameFull", config.TELEPORT_ATTEMPT_LIMIT + 10, config),
		config.TELEPORT_LONG_RETRY_DELAY_SECONDS,
		true,
		"full lobby persistent retry"
	)

	local report: TestReport = table.freeze({
		dayAdvanceCasesTested = #dayAdvanceCases,
		firstContactTimingCasesTested = firstContactTimingCasesTested,
		participantListsTested = #participantCases + 2,
		preludeEventCasesTested = preludeEventCasesTested,
		routeShapesTested = #invalidRouteCases + 7,
		rejoinCasesTested = unavailableCases + 1,
		retryCasesTested = retryCases,
		shieldFuelCasesTested = shieldFuelCasesTested,
	})
	print(
		`[FoundationRunRulesTests] Passed {report.dayAdvanceCasesTested} day-advance cases, {report.firstContactTimingCasesTested} first-contact timing cases, {report.preludeEventCasesTested} prelude-event cases, {report.shieldFuelCasesTested} shield-fuel cases, {report.participantListsTested} participant lists, {report.routeShapesTested} route shapes, {report.rejoinCasesTested} rejoin cases, and {report.retryCasesTested} retry cases`
	)
	return report
end

return table.freeze(FoundationRunRulesTests)
