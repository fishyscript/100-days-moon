--!strict

-- Pure rules for aliens sent at an objective other than the generator: the Signal Beacon's mast
-- (docs/specs/exploration-content.md, docs/systems/EnemySystem.md "Objective targets"). An alien
-- spawned with SpawnOptions.objective never commits to the generator. A fighter turns on a
-- player who hit it while the aggro lasts and otherwise strikes the objective; a latcher (the
-- Sapper) only ever goes for the objective and holds on to it, and its owner drains the objective
-- per latched alien (EnemySystem.CountObjectiveLatched).

export type Objective = {
	-- Groups the aliens of one objective, for EndObjective and the counts.
	id: string,
	-- The ground point at the objective's centre; approach and reach are measured to it.
	position: Vector3,
	-- Horizontal radius of the objective's body.
	hitRadius: number,
	-- A strike needs a clear line at head height to this model (or nothing in the way).
	model: Model?,
	-- Called once per landed strike, with the striker's enemy type. Must not yield.
	onStrike: (enemyType: string) -> (),
}

export type TargetChoice = "Player" | "Objective"

local EnemyObjectiveRules = {}

local MAX_ID_LENGTH = 128

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Why `objective` can't be used, or nil.
function EnemyObjectiveRules.GetObjectiveError(objective: any): string?
	if type(objective) ~= "table" then
		return "objective must be a table"
	end
	if type(objective.id) ~= "string" or objective.id == "" or #objective.id > MAX_ID_LENGTH then
		return `objective.id must be a non-empty string of at most {MAX_ID_LENGTH} bytes`
	end
	local position = objective.position
	if
		typeof(position) ~= "Vector3"
		or not isFinite(position.X)
		or not isFinite(position.Y)
		or not isFinite(position.Z)
	then
		return "objective.position must be a finite Vector3"
	end
	if not isFinite(objective.hitRadius) or objective.hitRadius < 0 then
		return "objective.hitRadius must be a finite number of at least 0"
	end
	if objective.model ~= nil and typeof(objective.model) ~= "Instance" then
		return "objective.model must be an Instance when provided"
	end
	if type(objective.onStrike) ~= "function" then
		return "objective.onStrike must be a function"
	end
	return nil
end

-- Objective aliens are melee only, and can never be pointed at the generator as well.
function EnemyObjectiveRules.GetSpawnError(
	attackMode: string,
	forceShieldTarget: boolean?,
	canTargetShield: boolean?
): string?
	if attackMode ~= "Melee" then
		return "an objective alien must use the Melee attack mode"
	end
	if forceShieldTarget == true or canTargetShield == true then
		return "an objective alien cannot also target the generator"
	end
	return nil
end

-- A player who hit it while the aggro lasts, if it may fight players at all; else the objective.
function EnemyObjectiveRules.ChooseTarget(canTargetPlayers: boolean, hasProvokedPlayer: boolean): TargetChoice
	return if canTargetPlayers and hasProvokedPlayer then "Player" else "Objective"
end

-- A latcher holds on while it is in reach with a clear line. EnemySystem only asks while the run
-- is active and the alien isn't knocked back (those paths unlatch it first).
function EnemyObjectiveRules.ShouldLatch(isLatcher: boolean, isWithinReach: boolean, hasClearLine: boolean): boolean
	return isLatcher and isWithinReach and hasClearLine
end

-- A fighter in reach with a clear line strikes (on its own cooldown); a latcher never swings.
function EnemyObjectiveRules.ShouldStrike(isLatcher: boolean, isWithinReach: boolean, hasClearLine: boolean): boolean
	return not isLatcher and isWithinReach and hasClearLine
end

-- How far from the objective's centre to walk: a share of the reach outside its body, or close
-- in (at most a stud outside) when in reach but blocked.
function EnemyObjectiveRules.GetApproachRadius(
	hitRadius: number,
	reach: number,
	reachShare: number,
	blocked: boolean
): number
	local outside = math.max(0, reach * reachShare)
	return math.max(0, hitRadius) + (if blocked then math.min(outside, 1) else outside)
end

-- Whether a kill pays out: a fuel corpse, daily quest progress and the run's kill count
-- (EnemySystem.OnEnemyDefeated). Objective aliens give none, so failed beacon attempts can't be
-- repeated to farm fuel or kills. Without an objective this is always true: the old behaviour.
function EnemyObjectiveRules.GrantsKillRewards(hasObjective: boolean): boolean
	return not hasObjective
end

return table.freeze(EnemyObjectiveRules)
