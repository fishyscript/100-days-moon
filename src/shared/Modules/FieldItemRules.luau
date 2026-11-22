--!strict

-- Flare, Med Gel and Scanner (docs/specs/exploration-content.md, phase 1). Pure rules shared by
-- FieldItemSystem (the server decides) and the client (which only picks labels and the marker).
-- Numbers come from GameConfig.FIELD_ITEMS.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- The Scanner's rules stay here, but it is a held hotbar tool (HeldToolSystem), not a carried
-- field item (docs/specs/playtest-2026-11-22-features.md, part 3).
export type Kind = "Flare" | "MedGel"
export type FlareReason = "None" | "NotHeld" | "InvalidAim" | "Cooldown" | "TooMany"
export type FlareThrowInput = {
	-- The thrower is carrying this flare (the server's drag record, never the client's word).
	held: boolean,
	now: number,
	lastThrowAt: number?,
	-- Flares of this player's still burning.
	aliveCount: number,
	-- Where the throw starts: the server's position for the thrower.
	origin: Vector3,
	-- The client's aim point. Hostile: may be missing, NaN, infinite or the origin itself.
	aim: Vector3?,
}
export type FlareThrow = {
	ok: boolean,
	reason: FlareReason,
	-- A unit vector from the origin toward the aim point; nil unless ok.
	direction: Vector3?,
	-- How far along it the flare travels, never more than MAX_RANGE_STUDS.
	distance: number,
}
export type MedGelReason = "None" | "Dead" | "AlreadyHealing" | "FullHealth"
export type ScanKind = "Cache" | "Astronaut"
export type ScanTarget = { kind: ScanKind, position: Vector3, distance: number }

local CONFIG = GameConfig.FIELD_ITEMS
local FLARE = CONFIG.FLARE
local MED_GEL = CONFIG.MED_GEL
local SCANNER = CONFIG.SCANNER
local EPSILON = 1e-6

local Rules = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isPositive(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function isName(value: any): boolean
	return type(value) == "string" and value ~= ""
end

-- Errors on numbers the systems can't run with. `worldItems` is WORLD_ITEMS.DEFINITIONS and
-- `groundTools` GROUND_TOOLS; all are parameters so tests can pass broken ones.
function Rules.ValidateConfig(config: any, worldItems: { [string]: any }, groundTools: { [string]: any }): ()
	local function fail(message: string): ()
		error(`[FieldItemRules] {message}`, 3)
	end
	if type(config) ~= "table" or type(config.NOTICE) ~= "table" then
		fail("FIELD_ITEMS is invalid")
	end
	if not isName(config.NOTICE.TEXT_ATTRIBUTE_NAME) or not isName(config.NOTICE.REVISION_ATTRIBUTE_NAME) then
		fail("FIELD_ITEMS.NOTICE needs attribute names")
	end
	local seenItemTypes: { [string]: boolean } = {}
	for _, key in { "FLARE", "MED_GEL" } do
		local section = config[key]
		local itemType = if type(section) == "table" then section.ITEM_TYPE else nil
		local definition = if isName(itemType) then worldItems[itemType] else nil
		-- Every field item is carried and stored like the battery.
		if type(definition) ~= "table" or definition.storable ~= true or seenItemTypes[itemType] then
			fail(`FIELD_ITEMS.{key}.ITEM_TYPE must be its own storable WORLD_ITEMS.DEFINITIONS entry`)
		end
		seenItemTypes[itemType] = true
	end
	-- The Scanner is a held hotbar tool: its own GROUND_TOOLS entry, not a world item.
	local scannerSection = config.SCANNER
	local scannerItemType = if type(scannerSection) == "table" then scannerSection.ITEM_TYPE else nil
	if
		not isName(scannerItemType)
		or type(groundTools[scannerItemType]) ~= "table"
		or worldItems[scannerItemType] ~= nil
		or seenItemTypes[scannerItemType]
	then
		fail("FIELD_ITEMS.SCANNER.ITEM_TYPE must be its own GROUND_TOOLS entry and not a world item")
	end
	local flare, medGel, scanner = config.FLARE, config.MED_GEL, config.SCANNER
	if
		not isPositive(flare.MAX_RANGE_STUDS)
		or not isPositive(flare.MIN_AIM_STUDS)
		or flare.MIN_AIM_STUDS >= flare.MAX_RANGE_STUDS
		or not isFiniteNumber(flare.THROW_COOLDOWN_SECONDS)
		or flare.THROW_COOLDOWN_SECONDS < 0
		or not isPositive(flare.MAX_ALIVE_PER_PLAYER)
		or flare.MAX_ALIVE_PER_PLAYER % 1 ~= 0
		or not isPositive(flare.FLIGHT_SPEED_STUDS_PER_SECOND)
		or not isPositive(flare.MIN_FLIGHT_SECONDS)
		or not isPositive(flare.LIFETIME_SECONDS)
		or not isPositive(flare.STUN_RADIUS_STUDS)
		or not isPositive(flare.STUN_SECONDS)
		or not isPositive(flare.GROUND_RAY_DOWN_STUDS)
		or not isFiniteNumber(flare.GROUND_RAY_UP_STUDS)
		or flare.GROUND_RAY_UP_STUDS < 0
		or not isPositive(flare.LIGHT_RANGE_STUDS)
		or not isPositive(flare.LIGHT_BRIGHTNESS)
	then
		fail("FIELD_ITEMS.FLARE ranges, timings and limits must be positive")
	end
	if
		not isPositive(medGel.HEAL_AMOUNT)
		or not isPositive(medGel.DURATION_SECONDS)
		or not isPositive(medGel.TICK_SECONDS)
		or medGel.TICK_SECONDS > medGel.DURATION_SECONDS
		or not isName(medGel.HEALING_ATTRIBUTE_NAME)
	then
		fail("FIELD_ITEMS.MED_GEL needs a positive heal, duration and a tick no longer than the duration")
	end
	if
		not isFiniteNumber(scanner.COOLDOWN_SECONDS)
		or scanner.COOLDOWN_SECONDS < 0
		or not isPositive(scanner.PING_SECONDS)
		or not isPositive(scanner.ARRIVE_DISTANCE_STUDS)
		or not isName(scanner.POSITION_ATTRIBUTE_NAME)
		or not isName(scanner.EXPIRES_AT_ATTRIBUTE_NAME)
		or not isName(scanner.KIND_ATTRIBUTE_NAME)
		or not isName(scanner.READY_AT_ATTRIBUTE_NAME)
		or not isName(scanner.LABELS.Cache)
		or not isName(scanner.LABELS.Astronaut)
	then
		fail("FIELD_ITEMS.SCANNER needs a cooldown, a ping time, an arrival distance and its names")
	end
end

Rules.ValidateConfig(CONFIG, GameConfig.WORLD_ITEMS.DEFINITIONS, GameConfig.GROUND_TOOLS)

local KIND_BY_ITEM_TYPE: { [string]: Kind } = {
	[FLARE.ITEM_TYPE] = "Flare",
	[MED_GEL.ITEM_TYPE] = "MedGel",
}

function Rules.GetKind(itemType: any): Kind?
	return if type(itemType) == "string" then KIND_BY_ITEM_TYPE[itemType] else nil
end

function Rules.IsFieldItem(itemType: any): boolean
	return Rules.GetKind(itemType) ~= nil
end

-- A flare is thrown from the hand; a Med Gel also works on an item at your feet.
function Rules.MustBeHeld(kind: Kind?): boolean
	return kind == "Flare"
end

-- Whether Use works on this item type while it lies at the player's feet, not only in hand.
function Rules.IsUsableFromGround(itemType: any): boolean
	return Rules.IsFieldItem(itemType) and not Rules.MustBeHeld(Rules.GetKind(itemType))
end

-- Both carried field items are spent when used (the reusable Scanner is a hotbar tool now).
function Rules.IsConsumedOnUse(_kind: Kind): boolean
	return true
end

-- Flare ----------------------------------------------------------------------------------

local function refuseThrow(reason: FlareReason): FlareThrow
	return { ok = false, reason = reason, direction = nil, distance = 0 }
end

-- The whole server-side decision for a throw. The aim point only supplies a direction: the
-- result's direction is always a finite unit vector and its distance is clamped to the range.
function Rules.ResolveFlareThrow(input: FlareThrowInput): FlareThrow
	if input.held ~= true then
		return refuseThrow("NotHeld")
	end
	local aim = input.aim
	if not isFiniteVector3(input.origin) or aim == nil or not isFiniteVector3(aim) then
		return refuseThrow("InvalidAim")
	end
	local offset = aim - input.origin
	local length = offset.Magnitude
	if not isFiniteNumber(length) or length < FLARE.MIN_AIM_STUDS then
		return refuseThrow("InvalidAim")
	end
	local lastThrowAt = input.lastThrowAt
	if
		not isFiniteNumber(input.now)
		or (lastThrowAt ~= nil and input.now - lastThrowAt < FLARE.THROW_COOLDOWN_SECONDS)
	then
		return refuseThrow("Cooldown")
	end
	if not isFiniteNumber(input.aliveCount) or input.aliveCount >= FLARE.MAX_ALIVE_PER_PLAYER then
		return refuseThrow("TooMany")
	end
	local direction = offset / length
	if not isFiniteNumber(direction.X) or not isFiniteNumber(direction.Y) or not isFiniteNumber(direction.Z) then
		return refuseThrow("InvalidAim")
	end
	return {
		ok = true,
		reason = "None",
		direction = direction,
		distance = math.min(length, FLARE.MAX_RANGE_STUDS),
	}
end

function Rules.GetFlareFlightSeconds(distance: number): number
	if not isFiniteNumber(distance) or distance <= 0 then
		return FLARE.MIN_FLIGHT_SECONDS
	end
	return math.max(FLARE.MIN_FLIGHT_SECONDS, distance / FLARE.FLIGHT_SPEED_STUDS_PER_SECOND)
end

function Rules.GetFlareMessage(reason: FlareReason): string?
	if reason == "Cooldown" then
		return FLARE.MESSAGES.COOLDOWN
	elseif reason == "TooMany" then
		return FLARE.MESSAGES.TOO_MANY
	elseif reason == "NotHeld" then
		return FLARE.MESSAGES.NOT_HELD
	end
	return nil
end

-- Med Gel --------------------------------------------------------------------------------

-- Asked before the gel is spent, so a refused use never costs the item.
function Rules.CanUseMedGel(health: number, maxHealth: number, alreadyHealing: boolean): (boolean, MedGelReason)
	if not isFiniteNumber(health) or not isPositive(maxHealth) or health <= 0 then
		return false, "Dead"
	elseif alreadyHealing then
		return false, "AlreadyHealing"
	elseif health >= maxHealth then
		return false, "FullHealth"
	end
	return true, "None"
end

function Rules.GetMedGelTickHeal(): number
	return MED_GEL.HEAL_AMOUNT * MED_GEL.TICK_SECONDS / MED_GEL.DURATION_SECONDS
end

-- One tick of a running heal. `remaining` is the health the gel still has to give. Each tick
-- spends its share whether or not the player had room for it, so the gel lasts DURATION_SECONDS
-- and never heals past the maximum. A dead player loses what is left.
function Rules.StepMedGel(health: number, maxHealth: number, remaining: number): (number, number, boolean)
	if
		not isFiniteNumber(health)
		or not isPositive(maxHealth)
		or not isFiniteNumber(remaining)
		or health <= 0
		or remaining <= EPSILON
	then
		return health, 0, true
	end
	local share = math.min(Rules.GetMedGelTickHeal(), remaining)
	local nextHealth = math.min(maxHealth, health + share)
	local nextRemaining = remaining - share
	return math.max(health, nextHealth), nextRemaining, nextRemaining <= EPSILON
end

function Rules.GetMedGelMessage(reason: MedGelReason): string?
	if reason == "AlreadyHealing" then
		return MED_GEL.MESSAGES.ALREADY_HEALING
	elseif reason == "FullHealth" then
		return MED_GEL.MESSAGES.FULL_HEALTH
	elseif reason == "None" then
		return MED_GEL.MESSAGES.APPLIED
	end
	return nil
end

-- Scanner --------------------------------------------------------------------------------

-- Returns whether a scan may run and, if not, the whole seconds still to wait.
function Rules.CanScan(now: number, lastScanAt: number?): (boolean, number)
	if not isFiniteNumber(now) then
		return false, math.ceil(SCANNER.COOLDOWN_SECONDS)
	elseif lastScanAt == nil then
		return true, 0
	end
	local left = SCANNER.COOLDOWN_SECONDS - (now - lastScanAt)
	if left <= 0 then
		return true, 0
	end
	return false, math.ceil(left)
end

-- The nearest unopened cache or stranded astronaut to `origin`; nil when none are left. The
-- caller passes only targets that are really available (sealed caches, rescuable astronauts).
function Rules.ChooseScanTarget(
	origin: Vector3,
	cachePositions: { Vector3 },
	astronautPositions: { Vector3 }
): ScanTarget?
	if not isFiniteVector3(origin) then
		return nil
	end
	local best: ScanTarget? = nil
	local function consider(kind: ScanKind, positions: { Vector3 }): ()
		for _, position in positions do
			if not isFiniteVector3(position) then
				continue
			end
			local distance = (position - origin).Magnitude
			if isFiniteNumber(distance) and (best == nil or distance < best.distance) then
				best = { kind = kind, position = position, distance = distance }
			end
		end
	end
	-- Caches first: at an exact tie the cache wins.
	consider("Cache", cachePositions)
	consider("Astronaut", astronautPositions)
	return best
end

function Rules.GetScanLabel(kind: ScanKind): string
	return if kind == "Astronaut" then SCANNER.LABELS.Astronaut else SCANNER.LABELS.Cache
end

function Rules.GetScanNotice(target: ScanTarget?): string
	if target == nil then
		return SCANNER.MESSAGES.NOTHING
	end
	return string.format(
		SCANNER.MESSAGES.FOUND_FORMAT,
		Rules.GetScanLabel(target.kind),
		math.floor(target.distance + 0.5)
	)
end

function Rules.GetScanCooldownNotice(secondsLeft: number): string
	return string.format(SCANNER.MESSAGES.COOLDOWN_FORMAT, math.max(1, math.ceil(secondsLeft)))
end

-- Client: the ping's marker shows until it expires or the player arrives.
function Rules.IsPingLive(now: number, expiresAt: any, distance: number): boolean
	return isFiniteNumber(now)
		and isFiniteNumber(expiresAt)
		and isFiniteNumber(distance)
		and now < expiresAt
		and distance > SCANNER.ARRIVE_DISTANCE_STUDS
end

return table.freeze(Rules)
