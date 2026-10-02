--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type TargetKind = "Fuel" | "GeneratorIntake" | "EnemyAction" | "Ore" | "Grinder" | "Fabricator"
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
	PICK_UP_FUEL = "PICK UP FUEL",
	INSERT_FUEL = "INSERT FUEL",
	DEFEND_SHIELD = "DEFEND THE SHIELD",
	MINE_ORE = "MINE ORE",
	REFINE_ORE = "REFINE ORE",
	CRAFT_EQUIPMENT = "CRAFT EQUIPMENT",
	CLEAR_ALIENS = "CLEAR THE ALIENS",
	REFUEL_GENERATOR = "REFUEL GENERATOR",
	UPGRADE_OXYGEN = "UPGRADE OXYGEN TO EXPLORE FARTHER",
	GUIDE_ME = GameConfig.FOUNDATION.HUD.FIELD_MANUAL.GUIDE_ACTION_LABEL,
	HIDE_GUIDANCE = GameConfig.FOUNDATION.HUD.FIELD_MANUAL.HIDE_ACTION_LABEL,
})

local TELEMETRY_CUE_IDS = table.freeze({
	RestoreEmergencyFuel = "FuelHighlight",
	RestoreGeneratorIntake = "InsertFuel",
	FirstContactAction = "WeaponPulse",
	ContextOre = "MineResource",
	ContextGrinder = "ProcessResource",
	ContextFabricator = "CraftItem",
	RecoveryClearAliens = "WeaponPulse",
	RecoveryRefuel = "InsertFuel",
	PostVictoryOxygen = "CraftItem",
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

function OpeningCueArbiter.Resolve(input: ResolveInput): Cue?
	if input.helpRequested ~= true or input.blocked then
		return nil
	end

	local elapsed = finiteNonnegative(input.phaseElapsed)
	local recoveringOpening = input.phase == PHASES.FIRST_CONTACT
		or (
			input.phase == PHASES.NORMAL_RUN
			and input.openingReserveUsed == true
			and input.openingRecoveryPending == true
		)
	if recoveringOpening and input.shieldActive == false then
		if input.fuelBlocked == true then
			return {
				id = "RecoveryClearAliens",
				instruction = COPY.CLEAR_ALIENS,
				targetKind = "EnemyAction",
				targetPresentation = "None",
				pulseInteract = false,
			}
		end
		return {
			id = "RecoveryRefuel",
			instruction = COPY.REFUEL_GENERATOR,
			targetKind = if input.carryingFuel then "GeneratorIntake" else "Fuel",
			targetPresentation = if input.targetAvailable
				then targetPresentation(input.targetInView, HINTS.HELP_ASSISTANCE_AGE_SECONDS)
				else "None",
			pulseInteract = false,
		}
	end
	if input.phase == PHASES.NORMAL_RUN and input.shieldActive == true and input.oxygenTier == 0 then
		local hintAge = input.postVictoryHintElapsed
		if hintAge ~= nil and hintAge >= 0 and hintAge < GameConfig.RUN_OPENING.POST_VICTORY_GUIDANCE_SECONDS then
			return {
				id = "PostVictoryOxygen",
				instruction = COPY.UPGRADE_OXYGEN,
				targetKind = "Fabricator",
				targetPresentation = if input.targetAvailable
					then targetPresentation(input.targetInView, HINTS.HELP_ASSISTANCE_AGE_SECONDS)
					else "None",
				pulseInteract = false,
			}
		end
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
			targetPresentation = targetPresentation(input.targetInView, assistanceAge),
			pulseInteract = assistanceAge >= HINTS.INTERACT_PULSE_SECONDS,
		}
	elseif input.phase == PHASES.FIRST_CONTACT then
		if input.fighterEngaged or elapsed < HINTS.FIRST_CONTACT_ACTION_SECONDS then
			return nil
		end
		return {
			id = "FirstContactAction",
			instruction = COPY.DEFEND_SHIELD,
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
