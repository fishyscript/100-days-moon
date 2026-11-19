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
	-- A fighter turns on an unprovoked living player within the aggro radius of it, and keeps
	-- chasing them within the leash (larger, so it doesn't flip at the edge). Either way the
	-- player must be within the anchor radius of `position` (horizontal), so it never follows a
	-- player away from the objective. All three, or none: without them it only fights a player who
	-- hit it.
	playerAggroRadius: number?,
	playerLeashRadius: number?,
	playerAnchorRadius: number?,
}

export type TargetChoice = "Player" | "Objective"

-- An objective's unprovoked-player radii (GetPlayerReach).
export type PlayerReach = { aggro: number, leash: number, anchor: number }

-- A player an objective fighter could go for: alive in the run, and their distances to the alien
-- and (horizontal) to the objective.
export type Candidate<P> = { player: P, alive: boolean, toAlien: number, toObjective: number }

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
	local aggro, leash, anchor = objective.playerAggroRadius, objective.playerLeashRadius, objective.playerAnchorRadius
	if aggro == nil and leash == nil and anchor == nil then
		return nil
	end
	if
		not isFinite(aggro)
		or aggro < 0
		or not isFinite(leash)
		or leash < aggro
		or not isFinite(anchor)
		or anchor < 0
	then
		return "objective player radii: aggro, leash and anchor together, finite, leash at least aggro"
	end
	return nil
end

-- Why an objective alien spawned `horizontal` studs from the objective (and `vertical` above or
-- below it) can't keep its anchor. An unprovoked player it chases is within the anchor of the
-- objective (horizontal), so up to horizontal + anchor across and about `vertical` up or down from
-- its spawn point, and canHitPlayer measures that in 3D against the spawn leash. Terrain height
-- inside the anchor isn't counted; the beacon's margin is about 23 studs. Nil when it fits or
-- there is no anchor.
function EnemyObjectiveRules.GetAnchorError(
	objective: Objective,
	horizontal: number,
	vertical: number,
	leashRadius: number
): string?
	local anchor = objective.playerAnchorRadius
	if anchor == nil then
		return nil
	end
	local reach = math.sqrt((horizontal + anchor) ^ 2 + vertical ^ 2)
	if not isFinite(reach) or reach > leashRadius then
		return `objective anchor {anchor} reaches past the spawn leash ({reach} > {leashRadius})`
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
-- When the aggro runs out, ChooseNearbyPlayer decides (so a player who stops hitting it and walks
-- away from the objective loses it).
function EnemyObjectiveRules.ChooseTarget(canTargetPlayers: boolean, hasProvokedPlayer: boolean): TargetChoice
	return if canTargetPlayers and hasProvokedPlayer then "Player" else "Objective"
end

-- The radii an alien goes for unprovoked players with: nil without an objective (raid and POI
-- aliens keep their own targeting), for one that can't fight players (a latcher), or for an
-- objective without radii.
function EnemyObjectiveRules.GetPlayerReach(objective: Objective?, canTargetPlayers: boolean): PlayerReach?
	if objective == nil or not canTargetPlayers then
		return nil
	end
	local aggro, leash, anchor = objective.playerAggroRadius, objective.playerLeashRadius, objective.playerAnchorRadius
	if not isFinite(aggro) or not isFinite(leash) or not isFinite(anchor) then
		return nil
	end
	return { aggro = aggro :: number, leash = math.max(aggro :: number, leash :: number), anchor = anchor :: number }
end

-- The player it is already chasing stays while alive, within the leash of it and within the
-- anchor of the objective. Never without radii.
function EnemyObjectiveRules.KeepsTarget(
	reach: PlayerReach?,
	alive: boolean,
	toAlien: number,
	toObjective: number
): boolean
	return reach ~= nil and alive and toAlien <= reach.leash and toObjective <= reach.anchor
end

-- A new player can be taken while alive, within the aggro radius of it and within the anchor of
-- the objective. Never without radii.
function EnemyObjectiveRules.CanTakeTarget(
	reach: PlayerReach?,
	alive: boolean,
	toAlien: number,
	toObjective: number
): boolean
	return reach ~= nil and alive and toAlien <= reach.aggro and toObjective <= reach.anchor
end

-- The unprovoked player to go for, or nil for the objective: the current target while KeepsTarget,
-- else the nearest candidate CanTakeTarget allows. EnemySystem runs the same two checks in its
-- scan without building these tables.
function EnemyObjectiveRules.ChooseNearbyPlayer<P>(
	reach: PlayerReach?,
	current: Candidate<P>?,
	candidates: { Candidate<P> }
): P?
	if
		current ~= nil and EnemyObjectiveRules.KeepsTarget(reach, current.alive, current.toAlien, current.toObjective)
	then
		return current.player
	end
	local chosen: P? = nil
	local nearest = math.huge
	for _, candidate in candidates do
		if
			EnemyObjectiveRules.CanTakeTarget(reach, candidate.alive, candidate.toAlien, candidate.toObjective)
			and candidate.toAlien < nearest
		then
			chosen = candidate.player
			nearest = candidate.toAlien
		end
	end
	return chosen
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
