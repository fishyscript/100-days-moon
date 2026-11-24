--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type TargetKind =
	"Fuel"
	| "GeneratorIntake"
	| "EnemyAction"
	| "Ore"
	| "Grinder"
	| "Fabricator"
	| "Pickaxe"
	| "Coal"
	| "Bracelet"
	| "Astronaut"
export type TargetPresentation = "None" | "Highlight" | "EdgeChevron"

export type ResolveInput = {
	phase: any,
	phaseElapsed: number,
	helpRequested: boolean,
	blocked: boolean,
	carryingFuel: boolean,
	targetAvailable: boolean,
	targetInView: boolean,
	fighterEngaged: boolean,
	contextTargetKind: TargetKind?,
	contextTargetInView: boolean,
	shieldActive: boolean?,
	fuelBlocked: boolean?,
	openingReserveUsed: boolean?,
	openingRecoveryPending: boolean?,
	oxygenTier: number?,
	postVictoryHintElapsed: number?,
	pickaxeClaimed: boolean?,
	braceletStep: string?,
	braceletCoal: number?,
	oxygenUrgent: boolean?,
	raidThreat: boolean?,
	-- The current Day 1 lesson's step (DayOneLessons), once the bracelet is on, and what its
	-- marks point at when that changes within a step (the rescue lesson's carry step).
	lessonStep: string?,
	lessonTargetKind: TargetKind?,
	-- The goal line's goal (GoalLadder) once the lessons are done, and what its marks point at.
	goalId: string?,
	goalTargetKind: TargetKind?,
}

export type Cue = {
	id: string,
	instruction: string?,
	targetKind: TargetKind?,
	targetPresentation: TargetPresentation,
	pulseInteract: boolean,
}

local PHASES = GameConfig.RUN_OPENING.PHASES
local HINTS = GameConfig.FOUNDATION.TUTORIAL.HINTS

local COPY = table.freeze({
	RESTORE_POWER = "RESTORE POWER",
	PICK_UP_FUEL = "CARRY ALIEN BODY TO GENERATOR",
	INSERT_FUEL = "INSERT FUEL",
	FIGHT_ALIENS = "FIGHT OFF THE ALIENS",
	MINE_ORE = "MINE ORE",
	REFINE_ORE = "REFINE ORE",
	CRAFT_EQUIPMENT = "CRAFT EQUIPMENT",
	CLEAR_ALIENS = "CLEAR THE ALIENS",
	REFUEL_GENERATOR = "REFUEL GENERATOR",
	UPGRADE_OXYGEN = "UPGRADE OXYGEN TO EXPLORE FARTHER",
	GUIDE_ME = GameConfig.FOUNDATION.HUD.FIELD_MANUAL.GUIDE_ACTION_LABEL,
	HIDE_GUIDANCE = GameConfig.FOUNDATION.HUD.FIELD_MANUAL.HIDE_ACTION_LABEL,
	COLLECT_PICKAXE = "COLLECT A PICKAXE",
	WAIT_FOR_CREW = "WAIT FOR YOUR CREW",
	MINE_COAL = "MINE COAL FOR YOUR STORAGE BRACELET",
	COLLECT_COAL = "PICK UP LOOSE PIECES",
	GRIND_COAL = "TAKE COAL TO GRINDER",
	CRAFT_BRACELET = "CRAFT A TIER 1 STORAGE BRACELET",
	EQUIP_BRACELET = "EQUIP YOUR STORAGE BRACELET",
	WAIT_BRACELET = "WAIT FOR A CREW BRACELET TO BE AVAILABLE",
	LESSON_MINE_ORE = "MINE AN ORE ROCK",
	LESSON_PICK_UP_ORE = "PICK UP A PIECE OF ORE",
	LESSON_STORE_ORE = "STORE ORE IN YOUR BRACELET",
	LESSON_FUEL = "PUT FUEL IN THE GENERATOR",
	LESSON_LEAVE_SHIELD = "STEP OUTSIDE THE SHIELD",
	LESSON_RETURN_SHIELD = "WALK BACK INTO THE SHIELD",
	LESSON_GENERATOR_LEVEL = "FILL THE GENERATOR TO LEVEL 2",
	LESSON_OXYGEN = "CRAFT OXYGEN CAPACITY",
	LESSON_RESCUE = "RESCUE THE STRANDED ASTRONAUT",
	LESSON_RETURN_ASTRONAUT = "CARRY THE ASTRONAUT INSIDE THE SHIELD",
	NEXT_GOAL = "WORK TOWARD THE NEXT GOAL",
})

-- Day 1 lesson step -> its copy and world target. Stepping outside has no single target.
local LESSON_COPY: { [string]: string } = {
	MineOre = COPY.LESSON_MINE_ORE,
	PickUpOre = COPY.LESSON_PICK_UP_ORE,
	StoreOre = COPY.LESSON_STORE_ORE,
	FuelGenerator = COPY.LESSON_FUEL,
	LeaveShield = COPY.LESSON_LEAVE_SHIELD,
	ReturnShield = COPY.LESSON_RETURN_SHIELD,
	GeneratorLevel = COPY.LESSON_GENERATOR_LEVEL,
	OxygenCapacity = COPY.LESSON_OXYGEN,
	RescueAstronaut = COPY.LESSON_RESCUE,
	ReturnAstronaut = COPY.LESSON_RETURN_ASTRONAUT,
}
local LESSON_TARGETS: { [string]: TargetKind } = {
	MineOre = "Ore",
	PickUpOre = "Ore",
	StoreOre = "Ore",
	FuelGenerator = "GeneratorIntake",
	ReturnShield = "GeneratorIntake",
	GeneratorLevel = "GeneratorIntake",
	OxygenCapacity = "Fabricator",
	RescueAstronaut = "Astronaut",
	ReturnAstronaut = "GeneratorIntake",
}

local TELEMETRY_CUE_IDS = table.freeze({
	RestoreEmergencyFuel = "FuelHighlight",
	RestoreGeneratorIntake = "InsertFuel",
	FirstContactAction = "WeaponPulse",
	ContextOre = "MineResource",
	ContextGrinder = "ProcessResource",
	ContextFabricator = "CraftItem",
	RecoveryClearAliens = "WeaponPulse",
	RecoveryRefuel = "InsertFuel",
	CollectPickaxe = "WeaponPulse",
	BraceletMineCoal = "MineResource",
	BraceletCollectCoal = "FuelHighlight",
	BraceletGrindCoal = "ProcessResource",
	BraceletCraftBracelet = "CraftItem",
	BraceletEquipBracelet = "CraftItem",
	BraceletWaitForBracelet = "CraftItem",
})

local OpeningCueArbiter = {}

local function finiteNonnegative(value: number): number
	if value ~= value or math.abs(value) == math.huge then
		return 0
	end
	return math.max(0, value)
end

local function targetPresentation(inView: boolean, assistanceAge: number): TargetPresentation
	if not inView and assistanceAge >= HINTS.OFFSCREEN_CHEVRON_SECONDS then
		return "EdgeChevron"
	end
	return "Highlight"
end

local function contextInstruction(kind: TargetKind): string
	if kind == "Ore" then
		return COPY.MINE_ORE
	elseif kind == "Grinder" then
		return COPY.REFINE_ORE
	elseif kind == "Fabricator" then
		return COPY.CRAFT_EQUIPMENT
	end
	return COPY.RESTORE_POWER
end

local RAID_STATES = GameConfig.RAIDS.STATES
-- Every raid state from the cutscene to the last wave; guidance (the goal line included) steps aside
-- through all of them (human, 2026-11-21: "hide stuff like reach generator level 3 during a raid").
-- The cutscene and warning were missing, so the goal line showed while the aliens flew in.
local RAID_THREAT_STATES: { [string]: boolean } = {
	[RAID_STATES.CINEMATIC] = true,
	[RAID_STATES.WARNING] = true,
	[RAID_STATES.DROPPING] = true,
	[RAID_STATES.ACTIVE] = true,
	[RAID_STATES.INTERMISSION] = true,
}

function OpeningCueArbiter.IsRaidThreat(raidState: unknown): boolean
	return type(raidState) == "string" and RAID_THREAT_STATES[raidState] == true
end

function OpeningCueArbiter.Resolve(input: ResolveInput): Cue?
	if input.helpRequested ~= true or input.blocked then
		return nil
	end

	local elapsed = finiteNonnegative(input.phaseElapsed)
	if input.raidThreat == true and input.phase ~= PHASES.FIRST_CONTACT then
		return nil
	end
	if input.oxygenUrgent == true and input.phase == PHASES.NORMAL_RUN then
		-- The quiet goal line stays up through low oxygen, without marks, so it doesn't drop
		-- and re-announce on every trip outside the shield. Everything else waits.
		if input.goalId ~= nil then
			return {
				id = `Goal{input.goalId}`,
				instruction = COPY.NEXT_GOAL,
				targetKind = nil,
				targetPresentation = "None",
				pulseInteract = false,
			}
		end
		return nil
	end
	if
		input.phase == PHASES.COLLECT_PICKAXES
		or (input.pickaxeClaimed ~= true and (input.phase == PHASES.FIRST_CONTACT or input.phase == PHASES.NORMAL_RUN))
	then
		return {
			id = "CollectPickaxe",
			instruction = if input.pickaxeClaimed then COPY.WAIT_FOR_CREW else COPY.COLLECT_PICKAXE,
			targetKind = if input.pickaxeClaimed then nil else "Pickaxe",
			targetPresentation = if not input.pickaxeClaimed and input.targetAvailable then "Highlight" else "None",
			pulseInteract = not input.pickaxeClaimed,
		}
	end
	if input.phase == PHASES.NORMAL_RUN and input.braceletStep ~= nil then
		local step = input.braceletStep
		if step == "WaitForBracelet" then
			return {
				id = "BraceletWaitForBracelet",
				instruction = COPY.WAIT_BRACELET,
				targetKind = nil,
				targetPresentation = "None",
				pulseInteract = false,
			}
		end
		local instructions: { [string]: string } = {
			MineCoal = COPY.MINE_COAL,
			CollectCoal = COPY.COLLECT_COAL,
			GrindCoal = COPY.GRIND_COAL,
			CraftBracelet = COPY.CRAFT_BRACELET,
			EquipBracelet = COPY.EQUIP_BRACELET,
		}
		local kinds: { [string]: TargetKind } = {
			MineCoal = "Ore",
			CollectCoal = "Coal",
			GrindCoal = "Grinder",
			CraftBracelet = "Fabricator",
			EquipBracelet = "Bracelet",
		}
		local kind: TargetKind? = kinds[step]
		if kind ~= nil then
			local instruction = instructions[step]
			if step == "CollectCoal" or step == "GrindCoal" then
				local coalCost = GameConfig.BRACELET_ONBOARDING.COAL_COST
				local coal = math.min(coalCost, math.floor(finiteNonnegative(input.braceletCoal or 0)))
				instruction = `COAL {coal}/{coalCost} - {instruction}`
			end
			local cue: Cue = {
				id = `Bracelet{step}`,
				instruction = instruction,
				targetKind = kind,
				targetPresentation = if input.targetAvailable
					then (if input.targetInView or step == "CollectCoal" then "Highlight" else "EdgeChevron")
					else "None",
				pulseInteract = input.targetAvailable and input.targetInView,
			}
			return cue
		end
	end
	local lessonStep = input.lessonStep
	if input.phase == PHASES.NORMAL_RUN and lessonStep ~= nil and LESSON_COPY[lessonStep] ~= nil then
		local kind: TargetKind? = input.lessonTargetKind or LESSON_TARGETS[lessonStep]
		local cue: Cue = {
			id = `Lesson{lessonStep}`,
			instruction = LESSON_COPY[lessonStep],
			targetKind = kind,
			targetPresentation = if kind ~= nil and input.targetAvailable
				then (if input.targetInView then "Highlight" else "EdgeChevron")
				else "None",
			pulseInteract = false,
		}
		return cue
	end
	-- The goal line outranks the station hints: once the lessons are done it is the one card.
	local goalId = input.goalId
	if input.phase == PHASES.NORMAL_RUN and goalId ~= nil then
		local kind: TargetKind? = input.goalTargetKind
		local cue: Cue = {
			id = `Goal{goalId}`,
			instruction = COPY.NEXT_GOAL,
			targetKind = kind,
			targetPresentation = if kind ~= nil and input.targetAvailable
				then (if input.targetInView then "Highlight" else "EdgeChevron")
				else "None",
			pulseInteract = false,
		}
		return cue
	end
	if input.phase == PHASES.RESTORE_GENERATOR then
		local assistanceAge = HINTS.HELP_ASSISTANCE_AGE_SECONDS

		if input.carryingFuel then
			return {
				id = "RestoreGeneratorIntake",
				instruction = if assistanceAge >= HINTS.INTERACT_PULSE_SECONDS then COPY.INSERT_FUEL else nil,
				targetKind = "GeneratorIntake",
				targetPresentation = if input.targetAvailable
					then targetPresentation(
						input.targetInView,
						math.max(assistanceAge, HINTS.OFFSCREEN_CHEVRON_SECONDS)
					)
					else "None",
				pulseInteract = assistanceAge >= HINTS.INTERACT_PULSE_SECONDS,
			}
		end

		if assistanceAge < HINTS.FIRST_TIME_HIGHLIGHT_SECONDS or not input.targetAvailable then
			return nil
		end
		return {
			id = "RestoreEmergencyFuel",
			instruction = if assistanceAge >= HINTS.INTERACT_PULSE_SECONDS then COPY.PICK_UP_FUEL else nil,
			targetKind = "Fuel",
			targetPresentation = "Highlight",
			pulseInteract = assistanceAge >= HINTS.INTERACT_PULSE_SECONDS,
		}
	elseif input.phase == PHASES.FIRST_CONTACT then
		if input.fighterEngaged or elapsed < HINTS.FIRST_CONTACT_ACTION_SECONDS then
			return nil
		end
		return {
			id = "FirstContactAction",
			instruction = COPY.FIGHT_ALIENS,
			targetKind = "EnemyAction",
			targetPresentation = "None",
			pulseInteract = true,
		}
	elseif input.phase == PHASES.NORMAL_RUN and input.contextTargetKind ~= nil then
		local kind = input.contextTargetKind :: TargetKind
		local cue: Cue = {
			id = `Context{kind}`,
			instruction = contextInstruction(kind :: any),
			targetKind = kind :: any,
			targetPresentation = if input.contextTargetInView then "Highlight" else "EdgeChevron",
			pulseInteract = true,
		}
		return cue
	end

	return nil
end

function OpeningCueArbiter.GetPlayerFacingCopy(): { string }
	local result: { string } = {}
	for _, value in COPY do
		table.insert(result, value :: string)
	end
	table.sort(result)
	return result
end

function OpeningCueArbiter.GetTelemetryCueId(cue: Cue): string?
	return TELEMETRY_CUE_IDS[cue.id]
end

function OpeningCueArbiter.GetHintTier(cue: Cue): number
	if cue.pulseInteract or cue.instruction ~= nil then
		return 3
	elseif cue.targetPresentation == "EdgeChevron" then
		return 2
	elseif cue.targetPresentation == "Highlight" then
		return 1
	end
	return 0
end

return table.freeze(OpeningCueArbiter)
