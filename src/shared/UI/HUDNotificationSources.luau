--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local GoalLadderRules = require(ReplicatedStorage.Shared.Modules.GoalLadderRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local TitleCase = require(ReplicatedStorage.Shared.Modules.TitleCase)
local HUDNotifications = require(script.Parent.HUDNotifications)

export type Message = {
	key: string,
	text: string,
	kind: "Tip" | "Good" | "Problem",
	seconds: number?,
	-- Objectives only: the COPY key of the step, so a count change can be told from a new step.
	step: string?,
	-- Show this as a tutorial step card (HUDConfig.NOTIFICATIONS.SPOTLIGHT).
	spotlight: boolean?,
}

local CONFIG = HUDConfig.NOTIFICATIONS
local COPY = CONFIG.COPY
-- Cue id -> the COPY key of its step.
local objectiveSteps: { [string]: string } = {
	CollectPickaxe = "OBJECTIVE_COLLECT_PICKAXE",
	RestoreEmergencyFuel = "OBJECTIVE_CARRY_ALIEN_BODY",
	RestoreGeneratorIntake = "OBJECTIVE_INSERT_FUEL",
	FirstContactAction = "OBJECTIVE_FIGHT_ALIENS",
	ContextOre = "OBJECTIVE_MINE_ORE",
	ContextGrinder = "OBJECTIVE_REFINE_ORE",
	ContextFabricator = "OBJECTIVE_CRAFT_EQUIPMENT",
	BraceletMineCoal = "OBJECTIVE_MINE_COAL",
	BraceletCollectCoal = "OBJECTIVE_COLLECT_COAL",
	BraceletGrindCoal = "OBJECTIVE_GRIND_COAL",
	BraceletCraftBracelet = "OBJECTIVE_CRAFT_BRACELET",
	BraceletEquipBracelet = "OBJECTIVE_EQUIP_BRACELET",
	BraceletWaitForBracelet = "OBJECTIVE_WAIT_BRACELET",
	LessonMineOre = "OBJECTIVE_LESSON_MINE_ORE",
	LessonPickUpOre = "OBJECTIVE_LESSON_PICK_UP_ORE",
	LessonStoreOre = "OBJECTIVE_LESSON_STORE_ORE",
	LessonFuelGenerator = "OBJECTIVE_LESSON_FUEL",
	LessonLeaveShield = "OBJECTIVE_LESSON_LEAVE_SHIELD",
	LessonReturnShield = "OBJECTIVE_LESSON_RETURN_SHIELD",
	LessonGeneratorLevel = "OBJECTIVE_LESSON_GENERATOR_LEVEL",
	LessonOxygenCapacity = "OBJECTIVE_LESSON_OXYGEN",
	LessonRescueAstronaut = "OBJECTIVE_LESSON_RESCUE",
	LessonReturnAstronaut = "OBJECTIVE_LESSON_RETURN_ASTRONAUT",
}
-- The opening's steps in the order a player meets them. Moving to a later step means the
-- earlier one is done; moving back (more coal needed) or to an unranked hint is not.
local objectiveOrder: { [string]: number } = {
	OBJECTIVE_COLLECT_PICKAXE = 1,
	-- Claiming a pickaxe finishes "Grab a Pickaxe" even when the crew is still collecting.
	OBJECTIVE_WAIT_FOR_CREW = 1.5,
	OBJECTIVE_FIGHT_ALIENS = 2,
	OBJECTIVE_RESTORE_POWER = 3,
	OBJECTIVE_CARRY_ALIEN_BODY = 3,
	OBJECTIVE_INSERT_FUEL = 4,
	OBJECTIVE_MINE_COAL = 5,
	OBJECTIVE_COLLECT_COAL = 6,
	OBJECTIVE_GRIND_COAL = 7,
	OBJECTIVE_CRAFT_BRACELET = 8,
	OBJECTIVE_WAIT_BRACELET = 8,
	OBJECTIVE_EQUIP_BRACELET = 9,
	-- Day 1 lessons. Each one ends with its own payoff, so these ranks only make them pop.
	OBJECTIVE_LESSON_MINE_ORE = 9.3,
	OBJECTIVE_LESSON_PICK_UP_ORE = 9.6,
	OBJECTIVE_LESSON_STORE_ORE = 10,
	OBJECTIVE_LESSON_FUEL = 11,
	OBJECTIVE_LESSON_LEAVE_SHIELD = 12,
	OBJECTIVE_LESSON_RETURN_SHIELD = 13,
	OBJECTIVE_LESSON_GENERATOR_LEVEL = 14,
	OBJECTIVE_LESSON_OXYGEN = 15,
	OBJECTIVE_LESSON_RESCUE = 16,
	OBJECTIVE_LESSON_RETURN_ASTRONAUT = 17,
}
-- Lesson payoff id -> the COPY key of its text.
local payoffCopy: { [string]: string } = {
	StoreOre = "PAYOFF_STORE_ORE",
	FuelGenerator = "PAYOFF_FUEL",
	DomeAirOutside = "PAYOFF_LEAVE_SHIELD",
	DomeAirInside = "PAYOFF_RETURN_SHIELD",
	GeneratorLevel = "PAYOFF_GENERATOR_LEVEL",
	OxygenCapacity = "PAYOFF_OXYGEN",
}
-- Goal line steps are "GOAL:<id>" and rank after every opening step and lesson, in ladder
-- order, so reaching a goal shows its done mark before the next one.
local GOAL_STEP_PREFIX = "GOAL:"
local GOAL_RANK_BASE = 100

-- infinite: an infinite run goes on past the day goal, so it reads "Survive Past Day".
local function goalText(goal: GoalLadderRules.Goal, infinite: boolean?): string
	if goal.kind == "GeneratorLevel" then
		return string.format(COPY.GOAL_GENERATOR_LEVEL, goal.value)
	elseif goal.kind == "Day" then
		return string.format(if infinite == true then COPY.GOAL_DAY_INFINITE else COPY.GOAL_DAY, goal.value)
	end
	return if goal.value == 1 then COPY.GOAL_RESCUE_ONE else string.format(COPY.GOAL_RESCUES, goal.value)
end

local function stepRank(step: string?): number?
	if step == nil then
		return nil
	elseif string.sub(step, 1, #GOAL_STEP_PREFIX) == GOAL_STEP_PREFIX then
		local rank = GoalLadderRules.GetRank(string.sub(step, #GOAL_STEP_PREFIX + 1))
		return if rank ~= nil then GOAL_RANK_BASE + rank else nil
	end
	return objectiveOrder[step]
end

local coalSteps: { [string]: boolean } = {
	OBJECTIVE_MINE_COAL = true,
	OBJECTIVE_COLLECT_COAL = true,
	OBJECTIVE_GRIND_COAL = true,
}

-- How to store the ore the player carries during the store-ore lesson: keyboard or touch, and
-- whether the bracelet is already out (AdaptiveGuidance works it out).
export type StoreHint = "HoldKey" | "PressKey" | "HoldTouch" | "TapStore"

local function storeHintText(hint: StoreHint): string
	local key = GameConfig.SACK.STORE_KEY_CODE.Name
	local button = HUDConfig.TOUCH_BUTTONS.LABELS.STORE
	if hint == "HoldKey" then
		return string.format(COPY.OBJECTIVE_STORE_HOLD_KEY, key)
	elseif hint == "PressKey" then
		return string.format(COPY.OBJECTIVE_STORE_PRESS_KEY, key)
	elseif hint == "HoldTouch" then
		return string.format(COPY.OBJECTIVE_STORE_HOLD_TOUCH, button)
	end
	return string.format(COPY.OBJECTIVE_STORE_TAP, button)
end

local Sources = {}
local touchActionReasons: { [string]: string } = {}

local function message(key: string, text: string, kind: "Tip" | "Good" | "Problem", seconds: number?): Message
	return { key = key, text = text, kind = kind, seconds = seconds }
end

function Sources.Publish(value: Message?): ()
	if value ~= nil then
		HUDNotifications.Show(value.key, value.text, value.kind, value.seconds, value.spotlight)
	end
end

function Sources.TouchAction(source: string, reason: string?, touchEnabled: boolean): Message?
	local text = if touchEnabled and reason ~= nil and reason ~= "" then TitleCase.Convert(reason) else nil
	if touchActionReasons[source] == text then
		return nil
	end
	touchActionReasons[source] = text
	local config = HUDConfig.TOUCH_BUTTONS.NOTIFICATION
	return if text ~= nil then message(config.KEY_PREFIX .. source, text, "Problem", config.LIFETIME_SECONDS) else nil
end

-- `stored` is the stores counted by the store-ore lesson, for its card's count; `infinite` is
-- whether this is an infinite run (the caller reads the run mode, so this module stays
-- engine-free). `storeHint`, while the store-ore player carries ore, turns that card into how
-- to store it; the step stays the same, so the card changes in place.
function Sources.Objective(
	cueId: string?,
	phase: string?,
	pickaxeClaimed: boolean,
	coal: number,
	stored: number?,
	infinite: boolean?,
	storeHint: StoreHint?
): Message?
	-- The goal line is quiet: an ordinary pill that never pops at the centre.
	if cueId ~= nil and string.sub(cueId, 1, 4) == "Goal" then
		local goal = GoalLadderRules.GetGoal(string.sub(cueId, 5))
		if goal == nil then
			return nil
		end
		local value = message("objective", goalText(goal, infinite), "Tip", nil)
		value.step = GOAL_STEP_PREFIX .. goal.id
		value.spotlight = false
		return value
	end
	local step = if cueId ~= nil then objectiveSteps[cueId] else nil
	if cueId == "CollectPickaxe" and pickaxeClaimed then
		step = "OBJECTIVE_WAIT_FOR_CREW"
	end
	-- The opening strip is a fallback only; the adaptive cue owns the more specific instruction.
	if step == nil then
		local phases = GameConfig.RUN_OPENING.PHASES
		if phase == phases.RESTORE_GENERATOR then
			step = "OBJECTIVE_RESTORE_POWER"
		elseif phase == phases.COLLECT_PICKAXES then
			step = if pickaxeClaimed then "OBJECTIVE_WAIT_FOR_CREW" else "OBJECTIVE_COLLECT_PICKAXE"
		elseif phase == phases.FIRST_CONTACT then
			step = "OBJECTIVE_FIGHT_ALIENS"
		end
	end
	if step == nil then
		return nil
	end
	local text = (COPY :: any)[step] :: string
	if coalSteps[step] then
		local cost = GameConfig.BRACELET_ONBOARDING.COAL_COST
		text = string.format(COPY.OBJECTIVE_COAL_PROGRESS, text, math.clamp(math.floor(coal), 0, cost), cost)
	elseif step == "OBJECTIVE_LESSON_STORE_ORE" then
		local goal = GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.STORE_ORE_COUNT
		local count = if type(stored) == "number" and stored == stored then stored else 0
		count = math.clamp(math.floor(count), 0, goal)
		-- A one-piece goal reads without a count ("Store Ore").
		if storeHint ~= nil then
			local hint = storeHintText(storeHint)
			text = if goal > 1 then string.format(COPY.STORE_HINT_PROGRESS, hint, count, goal) else hint
		elseif goal > 1 then
			text = string.format(COPY.OBJECTIVE_COAL_PROGRESS, text, count, goal)
		end
	end
	local value = message("objective", text, "Tip", nil)
	value.step = step
	-- Opening steps pop as step cards. Context hints come and go with distance, so they
	-- stay ordinary pills rather than re-popping each time the player walks back in range.
	value.spotlight = objectiveOrder[step] ~= nil
	return value
end

-- The card a finished step flashes before the next one.
function Sources.ObjectiveDone(text: string): string
	return string.format(COPY.OBJECTIVE_DONE, text)
end

-- True when `nextStep` comes after `previousStep` in the opening, so the earlier step is done.
-- A step followed by no step is not done: a raid or low oxygen hides the card for a while.
function Sources.IsObjectiveProgress(previousStep: string?, nextStep: string?): boolean
	local previousRank = stepRank(previousStep)
	local nextRank = stepRank(nextStep)
	return previousRank ~= nil and nextRank ~= nil and nextRank > previousRank
end

-- A Day 1 lesson's payoff: why the action the player just took matters. `nextRaidDay` names the
-- next raid's day in the raid warning's payoff (RaidDirector publishes it).
function Sources.LessonPayoff(payoffId: string, nextRaidDay: number?): Message?
	-- Only a few payoffs show text (FoundationConfig DAY_ONE_LESSONS.SHOWN_PAYOFFS).
	if GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.SHOWN_PAYOFFS[payoffId] ~= true then
		return nil
	end
	local text: string
	if payoffId == "RaidWarning" then
		text = if type(nextRaidDay) == "number"
				and nextRaidDay == nextRaidDay
				and nextRaidDay % 1 == 0
			then string.format(COPY.PAYOFF_RAID, nextRaidDay)
			else COPY.PAYOFF_RAID_SOON
	elseif payoffId == "RescueAstronaut" then
		text = COPY.PAYOFF_RESCUE
	else
		local key = payoffCopy[payoffId]
		if key == nil then
			return nil
		end
		text = (COPY :: any)[key] :: string
	end
	local value = message("lesson-payoff", text, "Good", CONFIG.GOOD_SECONDS)
	value.spotlight = true
	return value
end

function Sources.Raid(enemiesRemaining: number): Message
	local count = math.max(0, math.floor(enemiesRemaining))
	return message(
		"raid",
		if count == 1 then COPY.RAID_ENEMY else string.format(COPY.RAID_ENEMIES, count),
		"Problem",
		nil
	)
end

-- On the day before a raid, shortly before the day ends.
function Sources.RaidSoon(): Message
	return message("raid-soon", COPY.RAID_SOON, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.RaidSurvived(): Message
	return message("raid-survived", COPY.RAID_SURVIVED, "Good", CONFIG.GOOD_SECONDS)
end

-- The final field cannot grow, so "upgrade the generator" copy would be a dead end there.
function Sources.Boundary(atMaxLevel: boolean): Message
	return message("boundary", if atMaxLevel then COPY.BOUNDARY_CONTACT else COPY.BOUNDARY_LIMIT, "Problem", nil)
end

function Sources.Rescue(code: number): Message?
	local codes = Network.RescueFeedbackCode
	if code == codes.ShieldOffline then
		return message("rescue", COPY.RESCUE_SHIELD_OFFLINE, "Problem", CONFIG.PROBLEM_SECONDS)
	end
	local text = if code == codes.Rescued
		then COPY.RESCUE_READY
		elseif code == codes.Stored then COPY.RESCUE_STORED
		elseif code == codes.Delivered then string.format(COPY.RESCUE_DELIVERED, GameConfig.RESCUE.REWARD_STARDUST)
		else nil
	return if text ~= nil then message("rescue", text, "Good", CONFIG.GOOD_SECONDS) else nil
end

function Sources.Training(confirmed: boolean, bonusGranted: boolean): Message
	local text = if not confirmed
		then COPY.TRAINING_SYNCING
		elseif bonusGranted then string.format(
			COPY.TRAINING_COMPLETE,
			GameConfig.FOUNDATION.TUTORIAL.COMPLETION_REWARD_STAR_DUST
		)
		else COPY.TRAINING_SEALED
	return message("training", text, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.SackRefusal(reason: number): Message?
	local reasons = Network.SackReason
	local text = if reason == reasons.Full
		then COPY.BRACELET_FULL
		elseif reason == reasons.NotEquipped then COPY.BRACELET_REQUIRED
		elseif reason == reasons.Cooldown then COPY.TRY_AGAIN
		elseif reason == reasons.Invalid or reason == reasons.Busy or reason == reasons.NotAlive then COPY.CANNOT_ACT
		else nil
	return if text ~= nil then message("bracelet-refusal", text, "Problem", CONFIG.PROBLEM_SECONDS) else nil
end

function Sources.DragRefusal(reason: number): Message?
	local reasons = Network.DragReason
	local text = if reason == reasons.TooFar
		then COPY.PICKUP_TOO_FAR
		elseif reason == reasons.Stale then COPY.PICKUP_STALE
		elseif reason == reasons.Invalid or reason == reasons.Busy or reason == reasons.NotAlive then COPY.CANNOT_ACT
		else nil
	return if text ~= nil then message("pickup-refusal", text, "Problem", CONFIG.PROBLEM_SECONDS) else nil
end

function Sources.GeneratorRefusal(): Message
	return message("generator-refusal", COPY.GENERATOR_REFUSAL, "Problem", CONFIG.GENERATOR_REFUSAL_SECONDS)
end

function Sources.Discovery(materialName: string): Message
	local name = TitleCase.Convert(materialName)
	return message("discovery:" .. name, string.format(COPY.DISCOVERY, name), "Good", CONFIG.GOOD_SECONDS)
end

-- Items & Aliens Index; the title is already in notice case (IndexRules.GetNoticeName).
-- An ore shares the per-run discovery key, so its first ever discovery
-- replaces "Coal Discovered!" instead of stacking a second row.
function Sources.IndexEntry(title: string, isOre: boolean, upgraded: boolean): Message
	local key = if isOre then "discovery:" .. title else "index:" .. title
	local text = string.format(if upgraded then COPY.INDEX_ENTRY_DEFEATED else COPY.INDEX_ENTRY_NEW, title)
	return message(key, text, "Good", CONFIG.GOOD_SECONDS)
end

-- A Data Tape's first find for this account. It uses the Index's key, not the field-item one,
-- so it stacks with a blueprint notice from the same cache.
function Sources.TapeFound(title: string, coins: number): Message
	return message("index:" .. title, string.format(COPY.INDEX_ENTRY_TAPE, title, coins), "Good", CONFIG.GOOD_SECONDS)
end

function Sources.Refined(materialName: string, gain: number, total: number): Message
	local name = TitleCase.Convert(materialName)
	return message(
		"refined:" .. name,
		string.format(COPY.REFINED_MATERIAL, gain, name, total),
		"Good",
		CONFIG.GOOD_SECONDS
	)
end

-- A server notice for the Flare, Med Gel, Scanner or a found blueprint (FieldNotice). The
-- server's text is upper case; the pill shows it in notice case like the others.
function Sources.FieldItem(text: string): Message?
	if text == "" then
		return nil
	end
	return message("field-item", TitleCase.Convert(text), "Tip", CONFIG.HINT_SECONDS)
end

-- A meteor shower notice from the server (MeteorShowerSystem): "Meteor Shower Tomorrow" and the
-- start. Its own key, so a field-item or blueprint notice can't replace the warning.
function Sources.MeteorShower(text: string): Message?
	if text == "" then
		return nil
	end
	return message("meteor-shower", TitleCase.Convert(text), "Problem", CONFIG.HINT_SECONDS)
end

-- A Signal Beacon notice from the server (SignalBeaconSystem): switched on, signal sent, beacon
-- lost, supply pod landed. Its own key, so a field-item or meteor notice can't replace it. The
-- server names the kind; anything else shows as a tip.
function Sources.SignalBeacon(text: string, kind: string?): Message?
	if text == "" then
		return nil
	end
	local resolved: "Tip" | "Good" | "Problem" = if kind == "Good"
		then "Good"
		elseif kind == "Problem" then "Problem"
		else "Tip"
	return message("signal-beacon", TitleCase.Convert(text), resolved, CONFIG.HINT_SECONDS)
end

function Sources.MapExpanded(): Message
	return message("map-expansion", COPY.MAP_EXPANDED, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.EmergencyKnife(weakening: boolean): Message
	return message(
		"emergency-knife",
		if weakening then COPY.EMERGENCY_KNIFE_WEAKENING else COPY.EMERGENCY_KNIFE_EQUIPPED,
		if weakening then "Problem" else "Good",
		if weakening then CONFIG.PROBLEM_SECONDS else CONFIG.GOOD_SECONDS
	)
end

function Sources.Revived(): Message
	return message("revive", COPY.REVIVED, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.OxygenHint(hasBracelet: boolean): Message
	return message(
		"oxygen-hint",
		if hasBracelet then COPY.OXYGEN_UPGRADE else COPY.OXYGEN_BRACELET_FIRST,
		"Tip",
		CONFIG.HINT_SECONDS
	)
end

-- Keeps the normal notification sound: at 30% the low-oxygen warning loop hasn't started yet.
function Sources.OxygenLow(): Message
	return message("oxygen-low", COPY.OXYGEN_LOW, "Problem", CONFIG.PROBLEM_SECONDS)
end

-- Infinite mode (docs/specs/infinite-mode.md): once when the run's first day starts, and
-- once when it passes day 100.
function Sources.InfiniteStart(): Message
	return message("infinite-start", COPY.INFINITE_START, "Tip", CONFIG.GOOD_SECONDS)
end

function Sources.InfiniteMilestone(): Message
	return message("infinite-milestone", COPY.INFINITE_MILESTONE, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.OxygenCritical(): Message
	return message("oxygen-critical", COPY.OXYGEN_CRITICAL, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.GeneratorLowFuel(): Message
	return message("generator-low-fuel", COPY.GENERATOR_LOW_FUEL, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.RescueBonus(days: number): Message
	return message(
		"rescue-bonus",
		if days == 1 then COPY.RESCUE_BONUS_DAY else string.format(COPY.RESCUE_BONUS_DAYS, days),
		"Good",
		CONFIG.GOOD_SECONDS
	)
end

return table.freeze(Sources)
