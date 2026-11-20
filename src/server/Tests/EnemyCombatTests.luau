--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local EnemyCombatRules = require(script.Parent.Parent.Modules.EnemyCombatRules)
local EnemyCoordinationRules = require(script.Parent.Parent.Modules.EnemyCoordinationRules)
local EnemyGeneratorFocusRules = require(script.Parent.Parent.Modules.EnemyGeneratorFocusRules)
local EnemyStuckRules = require(script.Parent.Parent.Modules.EnemyStuckRules)
local RaidWaveFocusRules = require(script.Parent.Parent.Modules.RaidWaveFocusRules)
local RaidWaveScaling = require(script.Parent.Parent.Modules.RaidWaveScaling)

type RaidWave = { [string]: number }

type ExpectedRaid = {
	maxAlive: number,
	waves: { RaidWave },
	originalWaveTotals: { number },
}

export type TestReport = {
	enemyTypesTested: number,
	raidsTested: number,
	wavesTested: number,
	scalingCasesTested: number,
	focusAssignmentCasesTested: number,
	coordinationCasesTested: number,
	aimCasesTested: number,
	reactionCasesTested: number,
	stuckRecoveryCasesTested: number,
	generatorFocusCasesTested: number,
}

local EnemyCombatTests = {}

local EXPECTED_PARTY_MULTIPLIERS = { 1, 1.2, 1.4, 1.6, 1.8, 2 }

local EXPECTED_RAIDS: { [number]: ExpectedRaid } = {
	[2] = {
		maxAlive = 3,
		waves = {
			{ SwordAlien = 1 },
			{ SwordAlien = 2 },
		},
		originalWaveTotals = { 1, 2 },
	},
	[3] = {
		maxAlive = 2,
		waves = {
			{ SwordAlien = 2 },
			{ SwordAlien = 2 },
		},
		originalWaveTotals = { 2, 2 },
	},
	[7] = {
		maxAlive = 3,
		waves = {
			{ SwordAlien = 2 },
			{ SwordAlien = 3 },
		},
		originalWaveTotals = { 2, 3 },
	},
	[10] = {
		maxAlive = 4,
		waves = {
			{ SwordAlien = 3 },
			{ SwordAlien = 3 },
		},
		originalWaveTotals = { 3, 3 },
	},
	[20] = {
		maxAlive = 4,
		waves = {
			{ SwordAlien = 2, RifleAlien = 1 },
			{ SwordAlien = 3, RifleAlien = 1 },
		},
		originalWaveTotals = { 3, 4 },
	},
	-- From day 25 a Sapper takes one Sword Alien's place (two from day 50); totals are unchanged.
	[25] = {
		maxAlive = 4,
		waves = {
			{ SwordAlien = 2, RifleAlien = 1 },
			{ SwordAlien = 2, RifleAlien = 1, SapperAlien = 1 },
		},
		originalWaveTotals = { 3, 4 },
	},
	[35] = {
		maxAlive = 5,
		waves = {
			{ SwordAlien = 2, RifleAlien = 1 },
			{ SwordAlien = 2, RifleAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 2, RifleAlien = 1, BruteAlien = 1 },
		},
		originalWaveTotals = { 3, 4, 4 },
	},
	[50] = {
		maxAlive = 6,
		waves = {
			{ SwordAlien = 2, RifleAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 2, RifleAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 3, RifleAlien = 1, BruteAlien = 1 },
		},
		originalWaveTotals = { 4, 4, 5 },
	},
	[70] = {
		maxAlive = 7,
		waves = {
			{ SwordAlien = 2, RifleAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 3, RifleAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 3, RifleAlien = 2, BruteAlien = 1 },
		},
		originalWaveTotals = { 4, 5, 6 },
	},
	[85] = {
		maxAlive = 8,
		waves = {
			{ SwordAlien = 3, RifleAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 3, RifleAlien = 2, SapperAlien = 1 },
			{ SwordAlien = 4, RifleAlien = 2, BruteAlien = 1 },
		},
		originalWaveTotals = { 5, 6, 7 },
	},
	[95] = {
		maxAlive = 8,
		waves = {
			{ SwordAlien = 3, RifleAlien = 2, SapperAlien = 1 },
			{ SwordAlien = 3, RifleAlien = 2, BruteAlien = 1, SapperAlien = 1 },
			{ SwordAlien = 4, RifleAlien = 3, BruteAlien = 1 },
		},
		originalWaveTotals = { 6, 7, 8 },
	},
}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[EnemyCombatTests] {message}`, 3)
	end
end

local function countEntries(values: { [any]: any }): number
	local count = 0
	for _ in values do
		count += 1
	end
	return count
end

local function testWaveFocusAssignments(): number
	local casesTested = 0
	for partySize = 1, 6 do
		local userIds: { number } = {}
		for index = partySize, 1, -1 do
			table.insert(userIds, 1000 + index)
		end
		for directionCount = 1, 2 do
			local assignments = RaidWaveFocusRules.AssignUserIds(userIds, directionCount)
			local counts = table.create(directionCount, 0)
			for _, directionIndex in assignments do
				expect(directionIndex >= 1 and directionIndex <= directionCount, "focus direction is out of range")
				counts[directionIndex] += 1
			end
			expect(countEntries(assignments) == partySize, "focus assignment omitted a player")
			local minimum = math.huge
			local maximum = 0
			for _, count in counts do
				minimum = math.min(minimum, count)
				maximum = math.max(maximum, count)
			end
			expect(maximum - minimum <= 1, "focus assignment is not balanced")
			local reversedUserIds = table.clone(userIds)
			table.sort(reversedUserIds)
			for userId, directionIndex in RaidWaveFocusRules.AssignUserIds(reversedUserIds, directionCount) do
				expect(assignments[userId] == directionIndex, "focus assignment is not deterministic")
			end
			casesTested += 1
		end
	end

	for _, invalidCase in
		{
			{ userIds = { 1001 }, targetCount = 0 },
			{ userIds = { 1001, 1001 }, targetCount = 1 },
			{ userIds = { 1.5 }, targetCount = 1 },
			{ userIds = { 0 / 0 }, targetCount = 1 },
			{ userIds = { math.huge }, targetCount = 1 },
		}
	do
		local succeeded = pcall(RaidWaveFocusRules.AssignUserIds, invalidCase.userIds, invalidCase.targetCount)
		expect(not succeeded, "invalid focus assignment input was accepted")
		casesTested += 1
	end
	local studioAssignments = RaidWaveFocusRules.AssignUserIds({ -2, -1 }, 2)
	expect(studioAssignments[-2] == 1 and studioAssignments[-1] == 2, "Studio test-player IDs were rejected")
	casesTested += 1
	expect(GameConfig.RAIDS.PRESENTATION.WAVE_FOCUS_SECONDS == 2.5, "wave focus must remain 2.5 seconds")
	return casesTested
end

local function sumWave(wave: RaidWave): number
	local total = 0
	for _, count in wave do
		total += count
	end
	return total
end

local function expectWaveMatches(actual: RaidWave, expected: RaidWave, raidDay: number, waveIndex: number)
	expect(countEntries(actual) == countEntries(expected), `day {raidDay} wave {waveIndex} enemy type count changed`)
	for enemyType, expectedCount in expected do
		expect(
			actual[enemyType] == expectedCount,
			`day {raidDay} wave {waveIndex} expected {expectedCount} {enemyType}`
		)
	end
end

local function testEnemyDefinitions()
	local enemyTypes = GameConfig.ENEMIES.TYPES
	expect(#enemyTypes == 5, "registered enemy type count changed")
	expect(enemyTypes[1] == "SwordAlien", "SwordAlien must remain the first registered enemy type")
	expect(enemyTypes[2] == "RifleAlien", "RifleAlien is not registered")
	expect(enemyTypes[3] == "BruteAlien", "BruteAlien is not registered")
	expect(enemyTypes[4] == "SapperAlien", "SapperAlien is not registered")
	-- The Burrower (docs/specs/exploration-phase-2.md); its rules are in BurrowerRulesTests.
	expect(enemyTypes[5] == "BurrowerAlien", "BurrowerAlien is not registered")

	local brute = GameConfig.ENEMIES.BruteAlien
	expect(brute.attackMode == "Melee", "BruteAlien must be melee")
	expect(brute.displayName == "BRUTE ALIEN", "BruteAlien display name changed")
	expect(brute.templateName == "BruteAlien", "BruteAlien template name changed")
	expect(brute.equipment.kind == "AuthoredPart", "BruteAlien must carry an authored club")
	expect(brute.equipment.handleName == "ClubHandle", "BruteAlien club handle changed")
	expect(brute.maxHealth == 150, "BruteAlien health changed")
	expect(brute.walkSpeed == 9, "BruteAlien walk speed changed")
	expect(brute.attackDamage == 35, "BruteAlien damage changed")
	expect(brute.shieldDamageRawUnits == 5, "BruteAlien shield damage changed")
	expect(brute.corpseFuelValue == 35, "BruteAlien corpse fuel changed")
	expect(brute.walkSpeed < GameConfig.ENEMIES.SwordAlien.walkSpeed, "BruteAlien must stay slower than the SwordAlien")
	expect(brute.attackAnimationMarker == "Strike", "BruteAlien must keep a strike marker")
	expect(GameConfig.ENEMIES.TEST_ENEMY_TYPE == "SwordAlien", "default test enemy changed")

	local sword = GameConfig.ENEMIES.SwordAlien
	expect(sword.attackMode == "Melee", "SwordAlien must remain melee")
	expect(sword.equipment.kind == "AuthoredPart", "SwordAlien must keep its authored weapon")
	expect(sword.equipment.limbName == "RightLowerArm", "SwordAlien blade must grow from the R15 forearm")
	expect(brute.equipment.limbName == "RightHand", "BruteAlien club must sit in the R15 right hand")
	-- Remade alien rigs use authored clips only; the stock R6 clips no longer fit their joints.
	for _, enemyType in enemyTypes do
		local definition = GameConfig.ENEMIES[enemyType]
		for _, key in
			{ "idleAnimationId", "walkAnimationId", "jumpAnimationId", "fallAnimationId", "attackAnimationId" }
		do
			local id = definition[key]
			expect(
				id ~= "rbxassetid://180426354" and id ~= "rbxassetid://125750702" and id ~= "rbxassetid://180436148",
				`{enemyType}.{key} still uses a stock R6 clip`
			)
		end
	end

	local rifle = GameConfig.ENEMIES.RifleAlien
	expect(rifle.attackMode == "Projectile", "RifleAlien must use projectile attacks")
	expect(rifle.displayName == "RIFLE ALIEN", "RifleAlien display name changed")
	expect(rifle.templateName == "RifleAlien", "RifleAlien template name changed")
	expect(rifle.equipment.kind == "AuthoredPart", "RifleAlien must grow its cannon from the body")
	expect(rifle.equipment.handleName == "CannonHandle", "RifleAlien cannon handle changed")
	expect(rifle.equipment.limbName == "RightLowerArm", "RifleAlien cannon must sit on the R15 forearm")
	expect(rifle.toolHoldAnimationId ~= "", "RifleAlien needs its authored aim hold")
	expect(rifle.attackAnimationId ~= "", "RifleAlien needs its authored firing clip")
	expect(rifle.attackAnimationMarker == "Fire", "RifleAlien shots must land on the Fire marker")
	expect(rifle.maxHealth == 75, "RifleAlien health changed")
	expect(rifle.walkSpeed == 10, "RifleAlien walk speed changed")
	expect(rifle.playerAcquireRadius == 55, "RifleAlien player acquire radius changed")
	expect(rifle.playerLoseRadius == 70, "RifleAlien player loss radius changed")
	expect(rifle.attackRange == 45, "RifleAlien attack range changed")
	expect(rifle.preferredDistance == 32, "RifleAlien preferred distance changed")
	expect(rifle.retreatDistance == 24, "RifleAlien retreat threshold changed")
	expect(rifle.attackDamage == 15, "RifleAlien player damage changed")
	expect(rifle.attackCooldownSeconds == 1.4, "RifleAlien fire interval changed")
	expect(rifle.attackWindupSeconds == 0.4, "RifleAlien windup changed")
	expect(rifle.attackRecoverySeconds == 0.35, "RifleAlien recovery changed")
	expect(rifle.finalAimCorrectionDegrees == 12, "RifleAlien final aim correction changed")
	expect(rifle.projectileWeaponId == "EnergyRifle", "RifleAlien projectile appearance changed")
	expect(rifle.projectileSpeedStudsPerSecond == 150, "RifleAlien projectile speed changed")
	expect(rifle.projectileMaxDistanceStuds == 120, "RifleAlien projectile travel changed")
	expect(rifle.projectileMaxDistanceStuds >= rifle.attackRange, "RifleAlien cannot reach its maximum attack range")
	expect(rifle.shieldDamageRawUnits == 2, "RifleAlien shield damage changed")

	local playerRifle = GameConfig.RANGED_WEAPONS.DEFINITIONS.EnergyRifle
	expect(playerRifle.projectileSpeedStudsPerSecond == 180, "player EnergyRifle speed must remain unchanged")
	expect(
		rifle.projectileSpeedStudsPerSecond < playerRifle.projectileSpeedStudsPerSecond,
		"RifleAlien projectile must remain slower than the player EnergyRifle"
	)

	local projectileConfig = GameConfig.ENEMIES.PROJECTILES
	expect(projectileConfig.MAX_ACTIVE == 32, "enemy projectile global cap changed")
	expect(projectileConfig.MAX_PER_ENEMY == 2, "enemy projectile per-enemy cap changed")
	expect(
		GameConfig.ENEMIES.COORDINATION.RANGED_PREFERRED_DISTANCE_TOLERANCE_STUDS == 4,
		"RifleAlien preferred-distance tolerance changed"
	)
end

local function testCoordinationRules(): number
	local config = GameConfig.ENEMIES.COORDINATION
	local casesTested = 0
	local function canStart(
		attackMode: "Melee" | "Projectile",
		meleeAttackers: number,
		rangedAttackers: number,
		now: number,
		lastAnyAttackAt: number,
		lastMeleeAttackAt: number,
		lastRangedAttackAt: number
	): boolean
		return EnemyCoordinationRules.CanStartPlayerAttack(
			attackMode,
			meleeAttackers,
			rangedAttackers,
			now,
			lastAnyAttackAt,
			lastMeleeAttackAt,
			lastRangedAttackAt,
			config.MAX_PLAYER_ATTACKERS,
			config.MAX_RANGED_ATTACKERS,
			config.MAX_TOTAL_PLAYER_ATTACKERS,
			config.ANY_ATTACK_START_SPACING_SECONDS,
			config.PLAYER_ATTACK_START_SPACING_SECONDS,
			config.RANGED_ATTACK_START_SPACING_SECONDS
		)
	end

	expect(config.MAX_TOTAL_PLAYER_ATTACKERS == 3, "combined player pressure cap changed")
	expect(config.ANY_ATTACK_START_SPACING_SECONDS == 0.25, "combined attack spacing changed")
	expect(config.MELEE_SLOT_LEASE_SECONDS == 0.75, "melee slot lease changed")
	expect(not canStart("Melee", 1, 2, 10, 0, 0, 0), "mixed attackers exceeded the combined cap")
	casesTested += 1
	expect(not canStart("Projectile", 0, 3, 10, 0, 0, 0), "ranged subtype cap was ignored")
	casesTested += 1
	expect(not canStart("Melee", 2, 0, 10, 0, 0, 0), "melee subtype cap was ignored")
	casesTested += 1
	expect(not canStart("Projectile", 1, 1, 10, 9.76, 0, 0), "shared attack spacing was ignored")
	casesTested += 1
	expect(canStart("Projectile", 1, 1, 10, 9.75, 0, 0), "shared spacing rejected its boundary")
	casesTested += 1
	expect(
		EnemyCoordinationRules.IsMeleeLeaseValid(true, true, false, 5.74, 5.75),
		"valid melee lease was not retained"
	)
	casesTested += 1
	expect(
		not EnemyCoordinationRules.IsMeleeLeaseValid(false, true, false, 5, 6),
		"invalid melee participant retained its lease"
	)
	casesTested += 1
	expect(
		not EnemyCoordinationRules.IsMeleeLeaseValid(true, false, false, 5, 6),
		"target change retained the old melee lease"
	)
	casesTested += 1
	expect(
		not EnemyCoordinationRules.IsMeleeLeaseValid(true, true, false, 6, 6),
		"expired idle melee lease remained valid"
	)
	casesTested += 1
	expect(
		EnemyCoordinationRules.IsMeleeLeaseValid(true, true, true, 6, 6),
		"active melee attack lost its expired inner-slot lease"
	)
	casesTested += 1
	expect(
		EnemyCoordinationRules.CanAcquireMeleeLease(1, 1, config.MAX_PLAYER_ATTACKERS),
		"open melee slot rejected the next ranked candidate"
	)
	casesTested += 1
	expect(
		not EnemyCoordinationRules.CanAcquireMeleeLease(1, 2, config.MAX_PLAYER_ATTACKERS),
		"melee lease assignment exceeded its remaining slots"
	)
	casesTested += 1
	return casesTested
end

local function testAimRules(): number
	local casesTested = 0
	local correctionDegrees = GameConfig.ENEMIES.RifleAlien.finalAimCorrectionDegrees
	local withinLimit = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(5)):VectorToWorldSpace(Vector3.zAxis)
	local withinResult = EnemyCombatRules.ClampAimDirection(Vector3.zAxis, withinLimit, correctionDegrees)
	expect(withinResult ~= nil and withinResult:Dot(withinLimit) > 0.9999, "valid final aim was altered")
	casesTested += 1

	local wideResult = EnemyCombatRules.ClampAimDirection(Vector3.zAxis, Vector3.xAxis, correctionDegrees)
	expect(wideResult ~= nil, "wide final aim correction returned nil")
	if wideResult then
		local correctedDegrees = math.deg(math.acos(math.clamp(Vector3.zAxis:Dot(wideResult), -1, 1)))
		expect(math.abs(correctedDegrees - correctionDegrees) < 0.001, "final aim correction exceeded its limit")
	end
	casesTested += 1

	expect(
		EnemyCombatRules.ClampAimDirection(Vector3.zero, Vector3.xAxis, correctionDegrees) == nil,
		"zero committed aim was accepted"
	)
	casesTested += 1
	return casesTested
end

local function testReactionRules(): number
	local cooldown = GameConfig.ENEMIES.HIT_REACTION.FULL_REACTION_COOLDOWN_SECONDS
	expect(cooldown == 0.8, "full reaction cooldown changed")
	expect(EnemyCombatRules.CanApplyFullReaction(10, 10), "reaction cooldown rejected its boundary")
	expect(not EnemyCombatRules.CanApplyFullReaction(10, 10 + cooldown), "reaction cooldown allowed chaining")
	return 2
end

local function testStuckRecoveryRules(): number
	local config = GameConfig.ENEMIES.STUCK_RECOVERY
	local casesTested = 0
	local freshSampled, freshStage = EnemyStuckRules.AdvanceRecoveryStage(
		true,
		0,
		0,
		config.SAMPLE_SECONDS,
		config.MIN_PROGRESS_STUDS,
		0,
		config.MAX_STAGE
	)
	expect(not freshSampled and freshStage == 0, "fresh idle-to-chase baseline falsely escalated recovery")
	casesTested += 1
	local sampled, stage, progressed = EnemyStuckRules.AdvanceRecoveryStage(
		true,
		config.SAMPLE_SECONDS - 0.01,
		0,
		config.SAMPLE_SECONDS,
		config.MIN_PROGRESS_STUDS,
		0,
		config.MAX_STAGE
	)
	expect(not sampled and stage == 0 and not progressed, "recovery advanced before its sample window")
	casesTested += 1

	sampled, stage, progressed = EnemyStuckRules.AdvanceRecoveryStage(
		true,
		config.SAMPLE_SECONDS,
		config.MIN_PROGRESS_STUDS,
		config.SAMPLE_SECONDS,
		config.MIN_PROGRESS_STUDS,
		2,
		config.MAX_STAGE
	)
	expect(sampled and stage == 0 and progressed, "meaningful progress did not reset recovery")
	casesTested += 1

	for expectedStage = 1, config.MAX_STAGE do
		sampled, stage, progressed = EnemyStuckRules.AdvanceRecoveryStage(
			true,
			config.SAMPLE_SECONDS,
			0,
			config.SAMPLE_SECONDS,
			config.MIN_PROGRESS_STUDS,
			stage,
			config.MAX_STAGE
		)
		expect(sampled and stage == expectedStage and not progressed, `recovery did not enter stage {expectedStage}`)
		casesTested += 1
	end

	local _, cappedStage = EnemyStuckRules.AdvanceRecoveryStage(
		true,
		config.SAMPLE_SECONDS,
		0,
		config.SAMPLE_SECONDS,
		config.MIN_PROGRESS_STUDS,
		stage,
		config.MAX_STAGE
	)
	expect(cappedStage == config.MAX_STAGE, "recovery stage was not bounded")
	casesTested += 1
	local _, idleStage = EnemyStuckRules.AdvanceRecoveryStage(
		false,
		config.SAMPLE_SECONDS,
		0,
		config.SAMPLE_SECONDS,
		config.MIN_PROGRESS_STUDS,
		stage,
		config.MAX_STAGE
	)
	expect(idleStage == 0, "non-moving state retained stuck recovery")
	casesTested += 1
	return casesTested
end

local function testGeneratorFocusRules(): number
	local stopRadius = GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.STOP_RADIUS_STUDS
	local arrivalTolerance = GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.ARRIVAL_TOLERANCE_STUDS
	expect(stopRadius == 10, "generator breach stop radius changed")
	expect(arrivalTolerance == 4, "generator breach arrival tolerance changed")
	-- No defence dome (docs/specs/generator-health-and-oxygen-bubble.md, decision 3): once the
	-- generator has first activated, raid aliens always focus it for the rest of the run.
	expect(
		not EnemyGeneratorFocusRules.IsFocusActive(false, true),
		"generator focus started before the first activation (opening or First Contact)"
	)
	expect(EnemyGeneratorFocusRules.IsFocusActive(true, true), "generator focus was off after the first activation")
	expect(not EnemyGeneratorFocusRules.IsFocusActive(true, false), "generator focus stayed on outside an active run")
	expect(EnemyGeneratorFocusRules.ShouldCommit(true, true), "shield-capable enemy did not commit to the generator")
	expect(not EnemyGeneratorFocusRules.ShouldCommit(false, true), "a POI enemy joined the generator assault")
	expect(
		not EnemyGeneratorFocusRules.ShouldCommit(true, EnemyGeneratorFocusRules.IsFocusActive(false, true)),
		"enemy committed before the generator first activated"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldTargetGenerator(true, true, false),
		"committed enemy without a player target did not head for the generator"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldTargetGenerator(true, false, true),
		"opening raid enemy did not use the ground approach before the first activation"
	)
	expect(
		not EnemyGeneratorFocusRules.ShouldTargetGenerator(true, false, false),
		"uncommitted enemy received the generator movement objective"
	)
	expect(
		not EnemyGeneratorFocusRules.ShouldTargetGenerator(false, false, false),
		"POI enemy received the generator movement objective"
	)
	expect(
		EnemyGeneratorFocusRules.CanAttackGenerator(true, false),
		"committed enemy holding at the generator could not attack it"
	)
	expect(
		not EnemyGeneratorFocusRules.CanAttackGenerator(true, true),
		"enemy kept attacking a destroyed (critical) generator"
	)
	expect(
		not EnemyGeneratorFocusRules.CanAttackGenerator(false, false),
		"uncommitted enemy attacked the generator before its first activation"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldHuntPlayers(true, true),
		"committed enemy did not hunt players while the generator was destroyed"
	)
	expect(
		not EnemyGeneratorFocusRules.ShouldHuntPlayers(true, false),
		"committed enemy hunted distant players while the generator stood"
	)
	expect(not EnemyGeneratorFocusRules.ShouldHuntPlayers(false, true), "uncommitted enemy switched to hunting players")
	local engageRadius = GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.PLAYER_ENGAGE_RADIUS_STUDS
	local swordAcquireRadius = GameConfig.ENEMIES.SwordAlien.playerAcquireRadius
	expect(engageRadius == 12, "generator-focus player engage radius changed")
	expect(engageRadius < swordAcquireRadius, "generator-focus engage radius no longer narrows player acquisition")
	expect(
		EnemyGeneratorFocusRules.GetPlayerAcquireRadius(true, swordAcquireRadius, engageRadius) == engageRadius,
		"committed enemy acquired unprovoked players beyond the engage radius"
	)
	expect(
		EnemyGeneratorFocusRules.GetPlayerAcquireRadius(false, swordAcquireRadius, engageRadius) == swordAcquireRadius,
		"uncommitted enemy lost its normal player acquisition radius"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldRetainProvokedTarget(false, true, false),
		"ordinary damage aggro lost its temporary distance override"
	)
	expect(
		not EnemyGeneratorFocusRules.ShouldRetainProvokedTarget(true, true, false),
		"a committed enemy retained a player beyond its normal limits"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldRetainProvokedTarget(true, true, true),
		"a committed enemy rejected a nearby provoking player"
	)
	expect(
		not EnemyGeneratorFocusRules.ShouldIgnoreSpawnLeash(false, true, false),
		"a newly committed enemy ignored its initial generator-arrival leash"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldIgnoreSpawnLeash(false, true, true),
		"an arrived generator enemy remained trapped by its original spawn leash"
	)
	expect(
		EnemyGeneratorFocusRules.ShouldIgnoreSpawnLeash(true, false, false),
		"a forced raid enemy unexpectedly retained its spawn leash"
	)
	local fuelBlockRadius = GameConfig.GENERATOR.FUEL_INTAKE.ENEMY_BLOCK_RADIUS_STUDS
	expect(fuelBlockRadius == 16, "generator enemy fuel-block radius changed")
	expect(
		EnemyGeneratorFocusRules.IsFuelBlockingThreat(Vector3.new(47, 0, 0), Vector3.zero, 48, fuelBlockRadius),
		"enemy inside the shield footprint did not block refueling"
	)
	expect(
		EnemyGeneratorFocusRules.IsFuelBlockingThreat(Vector3.new(8, 100, 8), Vector3.zero, 6, fuelBlockRadius),
		"enemy close to the generator did not block refueling"
	)
	expect(
		not EnemyGeneratorFocusRules.IsFuelBlockingThreat(Vector3.new(49, 0, 0), Vector3.zero, 48, fuelBlockRadius),
		"enemy outside both protected radii blocked refueling"
	)
	expect(
		EnemyGeneratorFocusRules.IsWithinStopRadius(Vector3.new(6, 40, 8), Vector3.zero, stopRadius),
		"generator stop radius rejected its horizontal boundary"
	)
	expect(
		not EnemyGeneratorFocusRules.IsWithinStopRadius(Vector3.new(6.1, 0, 8), Vector3.zero, stopRadius),
		"generator stop radius accepted an outside point"
	)
	expect(
		EnemyGeneratorFocusRules.IsWithinStopRadius(
			Vector3.new(stopRadius + arrivalTolerance, 40, 0),
			Vector3.zero,
			stopRadius + arrivalTolerance
		),
		"generator arrival tolerance rejected a visually arrived enemy"
	)
	local generatorPosition = Vector3.new(10, 12, -5)
	local enemyPosition = Vector3.new(30, 3, 35)
	local approachPosition = EnemyGeneratorFocusRules.GetApproachPosition(enemyPosition, generatorPosition, stopRadius)
	local sourceOffset = Vector2.new(enemyPosition.X - generatorPosition.X, enemyPosition.Z - generatorPosition.Z)
	local approachOffset =
		Vector2.new(approachPosition.X - generatorPosition.X, approachPosition.Z - generatorPosition.Z)
	expect(
		math.abs(approachOffset.Magnitude - stopRadius) <= 1e-5,
		"generator approach point did not stay on the configured stop ring"
	)
	expect(
		approachOffset.Unit:Dot(sourceOffset.Unit) >= 0.9999,
		"generator approach point crossed the generator instead of using the enemy-facing side"
	)
	local collisionSize = GameConfig.GENERATOR.COLLISION.SIZE
	local collisionHalfDiagonal = Vector2.new(collisionSize.X, collisionSize.Z).Magnitude * 0.5
	expect(
		approachOffset.Magnitude > collisionHalfDiagonal,
		"generator approach point overlapped the generator collision envelope"
	)
	local hitRadius = GameConfig.ENEMIES.GENERATOR_BREACH_FOCUS.GENERATOR_HIT_RADIUS_STUDS
	local padding = GameConfig.ENEMIES.ATTACK_RANGE_PADDING_STUDS
	expect(hitRadius == 5, "generator hit radius changed")
	expect(
		hitRadius * 2 <= math.min(collisionSize.X, collisionSize.Z),
		"generator hit radius reaches past the generator collision footprint"
	)
	for _, enemyType in { "SwordAlien", "BruteAlien" } do
		local reach = GameConfig.ENEMIES[enemyType].attackRange + padding
		expect(
			EnemyGeneratorFocusRules.IsWithinStrikeReach(Vector3.new(stopRadius, 3, 0), Vector3.zero, hitRadius, reach),
			`{enemyType} holding on the stop ring could not reach the generator`
		)
		expect(
			not EnemyGeneratorFocusRules.IsWithinStrikeReach(
				Vector3.new(stopRadius + reach + 1, 3, 0),
				Vector3.zero,
				hitRadius,
				reach
			),
			`{enemyType} struck the generator from beyond its reach`
		)
	end
	expect(
		EnemyGeneratorFocusRules.IsWithinStrikeReach(Vector3.new(6, 40, 8), Vector3.zero, hitRadius, 5),
		"generator strike reach used vertical distance instead of horizontal"
	)
	local collisionName = GameConfig.GENERATOR.COLLISION.NAME
	expect(
		EnemyGeneratorFocusRules.IsGeneratorContact(
			collisionName,
			collisionName,
			Vector3.new(40, 0, 0),
			Vector3.zero,
			5
		),
		"a hit on the generator collision did not count as a generator hit"
	)
	expect(
		EnemyGeneratorFocusRules.IsGeneratorContact("Rock", collisionName, Vector3.new(3, 4, 0), Vector3.zero, 5),
		"a hit inside the generator radius did not count as a generator hit"
	)
	expect(
		not EnemyGeneratorFocusRules.IsGeneratorContact("Rock", collisionName, Vector3.new(3, 4.1, 0), Vector3.zero, 5),
		"a hit outside the generator radius counted as a generator hit"
	)
	return 48
end

local function testRaidSchedule(): (number, number, number)
	local raidsTested = 0
	local wavesTested = 0
	local scalingCasesTested = 0
	local seenDays: { [number]: boolean } = {}
	expect(GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP == 12, "global raid enemy cap changed")
	expect(
		countEntries(GameConfig.RAIDS.PARTY_MULTIPLIERS) == #EXPECTED_PARTY_MULTIPLIERS,
		"party multiplier count changed"
	)
	for partySize, expectedMultiplier in EXPECTED_PARTY_MULTIPLIERS do
		expect(
			GameConfig.RAIDS.PARTY_MULTIPLIERS[partySize] == expectedMultiplier,
			`party {partySize} raid multiplier changed`
		)
	end

	for _, rawRaid in GameConfig.RAIDS.SCHEDULE do
		local raid = rawRaid :: any
		local expected = EXPECTED_RAIDS[raid.day]
		expect(expected ~= nil, `unexpected raid scheduled for day {raid.day}`)
		if expected then
			expect(not seenDays[raid.day], `duplicate raid scheduled for day {raid.day}`)
			seenDays[raid.day] = true
			expect(raid.maxAlive == expected.maxAlive, `day {raid.day} maxAlive changed`)
			expect(#raid.waves == #expected.waves, `day {raid.day} wave count changed`)

			for waveIndex, rawWave in raid.waves do
				local wave = rawWave :: RaidWave
				local expectedWave = expected.waves[waveIndex]
				expect(expectedWave ~= nil, `day {raid.day} has an unexpected wave {waveIndex}`)
				if expectedWave then
					expectWaveMatches(wave, expectedWave, raid.day, waveIndex)
					expect(
						sumWave(wave) == expected.originalWaveTotals[waveIndex],
						`day {raid.day} wave {waveIndex} no longer preserves its original total`
					)
					for partySize, multiplier in GameConfig.RAIDS.PARTY_MULTIPLIERS do
						local effectiveCap =
							math.min(GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP, raid.maxAlive + partySize - 1)
						local scaledWave, scaledTotal =
							RaidWaveScaling.Scale(wave, multiplier, effectiveCap, GameConfig.RAIDS.UNSCALED_ENEMY_TYPES)
						local expectedTotal =
							math.min(effectiveCap, math.round(expected.originalWaveTotals[waveIndex] * multiplier))
						expect(
							scaledTotal == expectedTotal and sumWave(scaledWave) == expectedTotal,
							`day {raid.day} wave {waveIndex} party {partySize} changed its scaled total`
						)
						expect(
							countEntries(scaledWave) == countEntries(wave),
							`day {raid.day} wave {waveIndex} party {partySize} lost an enemy type`
						)
						for enemyType in wave do
							expect(
								(scaledWave[enemyType] or 0) >= 1,
								`day {raid.day} wave {waveIndex} party {partySize} removed {enemyType}`
							)
						end
						scalingCasesTested += 1
					end
				end
				wavesTested += 1
			end
		end
		raidsTested += 1
	end

	expect(raidsTested == countEntries(EXPECTED_RAIDS), "raid schedule is missing an expected day")
	expect(scalingCasesTested == 162, "party-scaling coverage changed")
	for day in EXPECTED_RAIDS do
		expect(seenDays[day] == true, `expected raid day {day} is missing`)
	end

	return raidsTested, wavesTested, scalingCasesTested
end

function EnemyCombatTests.Run(): TestReport
	testEnemyDefinitions()
	local coordinationCasesTested = testCoordinationRules()
	local aimCasesTested = testAimRules()
	local reactionCasesTested = testReactionRules()
	local stuckRecoveryCasesTested = testStuckRecoveryRules()
	local generatorFocusCasesTested = testGeneratorFocusRules()
	local raidsTested, wavesTested, scalingCasesTested = testRaidSchedule()
	local focusAssignmentCasesTested = testWaveFocusAssignments()

	local report: TestReport = table.freeze({
		enemyTypesTested = #GameConfig.ENEMIES.TYPES,
		raidsTested = raidsTested,
		wavesTested = wavesTested,
		scalingCasesTested = scalingCasesTested,
		focusAssignmentCasesTested = focusAssignmentCasesTested,
		coordinationCasesTested = coordinationCasesTested,
		aimCasesTested = aimCasesTested,
		reactionCasesTested = reactionCasesTested,
		stuckRecoveryCasesTested = stuckRecoveryCasesTested,
		generatorFocusCasesTested = generatorFocusCasesTested,
	})
	print(
		`[EnemyCombatTests] Passed {report.enemyTypesTested} enemy types, {report.raidsTested} raids, {report.wavesTested} waves, {report.scalingCasesTested} party-scaling cases, {report.focusAssignmentCasesTested} wave-focus assignments, {report.coordinationCasesTested} coordination cases, {report.aimCasesTested} aim cases, {report.reactionCasesTested} reaction cases, {report.stuckRecoveryCasesTested} stuck-recovery cases, and {report.generatorFocusCasesTested} generator-focus cases`
	)
	return report
end

return table.freeze(EnemyCombatTests)
