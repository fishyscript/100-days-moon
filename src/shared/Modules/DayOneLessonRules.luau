--!strict

-- Day 1 lessons (docs/specs/tutorial-overhaul.md, Part 2; the rescue lesson is from
-- docs/specs/astronaut-tutorial-and-raid-warning.md). After the bracelet, a player meets
-- seven actions they would do anyway. Each one ends with a short payoff that shows why it
-- matters. The client works progress out from replicated state; nothing here is trusted by
-- the server, which checks its own state before saving the lessons as done.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local LESSONS = GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS

export type LessonId =
	"StoreOre"
	| "FuelGenerator"
	| "DomeAir"
	| "GeneratorLevel"
	| "OxygenCapacity"
	| "RescueAstronaut"
	| "RaidWarning"
export type PayoffId =
	"StoreOre"
	| "FuelGenerator"
	| "DomeAirOutside"
	| "DomeAirInside"
	| "GeneratorLevel"
	| "OxygenCapacity"
	| "RescueAstronaut"
	| "RaidWarning"

export type Observation = {
	-- Mined ore in the bracelet right now (SackOreCount). The store-ore lesson counts its rises,
	-- so only a successful store moves it; dropping ore or feeding it to the generator doesn't
	-- take progress back, and ore already stored when the lesson starts doesn't count.
	storedCount: number,
	-- Fuel deliveries to the generator seen so far, by anyone in the crew.
	deliveries: number,
	generatorLevel: number,
	insideShield: boolean,
	-- The shield is up. With it down, IsInsideShield reads false everywhere.
	shieldActive: boolean,
	oxygenTier: number,
	raidWarning: boolean,
	-- The tutorial astronaut was delivered inside the shield, by anyone in the crew.
	tutorialRescued: boolean,
	-- The tutorial astronaut exists this run (RescueSystem publishes its id).
	tutorialAstronaut: boolean,
	-- It has been rescued (no longer stranded): carried, stored or lying free.
	astronautFreed: boolean,
}

export type State = {
	-- Position in ORDER. Past the end means every lesson is done.
	index: number,
	-- DomeAir: 1 once the player has been outside. RescueAstronaut: 1 once it is freed.
	stage: number,
	-- Deliveries at the last observation, so a new delivery shows as a rise.
	lastDeliveries: number,
	-- Stores into the bracelet counted while the store-ore lesson is up, and the ore count at
	-- the last observation, so a store shows as a rise.
	stores: number,
	lastStored: number,
	-- A finished lesson's payoff that waits for a moment with nothing pausing the lessons.
	payoff: PayoffId?,
	-- The current lesson starts counting after the previous payoff has been read.
	resumeAt: number,
}

local ORDER: { LessonId } = {
	"StoreOre",
	"FuelGenerator",
	"DomeAir",
	"GeneratorLevel",
	"OxygenCapacity",
	"RescueAstronaut",
	"RaidWarning",
}
table.freeze(ORDER)

local DayOneLessonRules = {}

DayOneLessonRules.ORDER = ORDER

local function finite(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

-- A lesson whose action already happened is skipped without a payoff. For store ore that is
-- a bracelet already holding enough ore when the lessons start (a rejoin mid-run).
local function alreadyDone(lesson: LessonId, observation: Observation): boolean
	if lesson == "StoreOre" then
		return finite(observation.storedCount, 0) >= LESSONS.STORE_ORE_COUNT
	elseif lesson == "GeneratorLevel" then
		return finite(observation.generatorLevel, 0) >= LESSONS.REQUIRED_GENERATOR_LEVEL
	elseif lesson == "OxygenCapacity" then
		return finite(observation.oxygenTier, 0) > 0
	elseif lesson == "RescueAstronaut" then
		-- With no tutorial astronaut this run there is nothing to guide to.
		return observation.tutorialRescued or not observation.tutorialAstronaut
	end
	return false
end

local function enterNext(state: State, observation: Observation): ()
	state.index += 1
	state.stage = 0
	while state.index <= #ORDER and alreadyDone(ORDER[state.index], observation) do
		state.index += 1
	end
end

local function copy(state: State): State
	return {
		index = state.index,
		stage = state.stage,
		lastDeliveries = state.lastDeliveries,
		stores = state.stores,
		lastStored = state.lastStored,
		payoff = state.payoff,
		resumeAt = state.resumeAt,
	}
end

-- The lessons start once the bracelet is on, at the first lesson not already done.
function DayOneLessonRules.Start(observation: Observation, now: number): State
	local state: State = {
		index = 0,
		stage = 0,
		lastDeliveries = finite(observation.deliveries, 0),
		stores = 0,
		lastStored = math.max(0, finite(observation.storedCount, 0)),
		payoff = nil,
		resumeAt = now,
	}
	enterNext(state, observation)
	return state
end

function DayOneLessonRules.GetLesson(state: State): LessonId?
	return ORDER[state.index]
end

-- Stores counted toward the store-ore card, capped at its goal.
function DayOneLessonRules.GetStoreCount(state: State): number
	return math.min(state.stores, LESSONS.STORE_ORE_COUNT)
end

function DayOneLessonRules.IsDone(state: State): boolean
	return state.index > #ORDER and state.payoff == nil
end

-- The step card for the current lesson, or nil between a payoff and the next lesson. A card
-- stays up while its finished lesson's payoff waits, so the payoff can mark it done. The
-- raid lesson has no card: its action is to see a raid coming.
function DayOneLessonRules.GetCardStep(state: State, now: number): string?
	local lesson = ORDER[state.index]
	if lesson == nil or now < state.resumeAt or lesson == "RaidWarning" then
		return nil
	elseif lesson == "DomeAir" then
		return if state.stage == 0 then "LeaveShield" else "ReturnShield"
	elseif lesson == "RescueAstronaut" then
		return if state.stage == 0 then "RescueAstronaut" else "ReturnAstronaut"
	end
	return lesson
end

-- One observation of replicated state. Completion is tracked even while `paused` (a raid,
-- low oxygen, a menu), so an action taken then still counts; its payoff waits until nothing
-- pauses the lessons. Returns the next state and the payoff to show now, if any.
-- How long the next lesson waits after a payoff: long enough to read one that shows text, a short
-- beat after one that doesn't (LESSONS.SHOWN_PAYOFFS).
function DayOneLessonRules.PayoffHoldSeconds(payoff: string): number
	return if LESSONS.SHOWN_PAYOFFS[payoff] == true then LESSONS.PAYOFF_SECONDS else LESSONS.QUIET_PAYOFF_SECONDS
end

function DayOneLessonRules.Step(
	state: State,
	observation: Observation,
	paused: boolean,
	now: number
): (State, PayoffId?)
	local nextState = copy(state)
	local deliveries = finite(observation.deliveries, 0)
	-- A bad reading keeps the last one, so a later good one isn't taken for a store.
	local stored = math.max(0, finite(observation.storedCount, nextState.lastStored))
	local lesson = ORDER[nextState.index]
	if lesson == "StoreOre" and stored > nextState.lastStored then
		nextState.stores += stored - nextState.lastStored
	end
	nextState.lastStored = stored
	if lesson ~= nil and nextState.payoff == nil and now >= nextState.resumeAt then
		if lesson == "StoreOre" then
			if nextState.stores >= LESSONS.STORE_ORE_COUNT then
				nextState.payoff = "StoreOre"
			end
		elseif lesson == "FuelGenerator" then
			-- Crew-wide: a teammate's delivery counts too.
			if deliveries > nextState.lastDeliveries then
				nextState.payoff = "FuelGenerator"
			end
		elseif lesson == "DomeAir" then
			if not observation.shieldActive then
				-- Nothing to learn about the shield's air while it is down.
			elseif nextState.stage == 0 and not observation.insideShield then
				nextState.payoff = "DomeAirOutside"
			elseif nextState.stage == 1 and observation.insideShield then
				nextState.payoff = "DomeAirInside"
			end
		elseif lesson == "GeneratorLevel" then
			if finite(observation.generatorLevel, 0) >= LESSONS.REQUIRED_GENERATOR_LEVEL then
				nextState.payoff = "GeneratorLevel"
			end
		elseif lesson == "OxygenCapacity" then
			if finite(observation.oxygenTier, 0) > 0 then
				nextState.payoff = "OxygenCapacity"
			end
		elseif lesson == "RescueAstronaut" then
			-- Freeing it switches the card to carrying it home; its delivery (by anyone) ends it.
			nextState.stage = if observation.astronautFreed then 1 else 0
			if observation.tutorialRescued then
				nextState.payoff = "RescueAstronaut"
			end
		elseif lesson == "RaidWarning" then
			if observation.raidWarning then
				nextState.payoff = "RaidWarning"
			end
		end
	end
	nextState.lastDeliveries = deliveries
	local payoff: PayoffId? = nextState.payoff
	if payoff == nil or paused then
		return nextState, nil
	end
	nextState.payoff = nil
	nextState.resumeAt = now + DayOneLessonRules.PayoffHoldSeconds(payoff)
	-- Stepping outside is the first half of the dome lesson; walking back in finishes it.
	if payoff == "DomeAirOutside" then
		nextState.stage = 1
	else
		enterNext(nextState, observation)
	end
	return nextState, payoff
end

return table.freeze(DayOneLessonRules)
