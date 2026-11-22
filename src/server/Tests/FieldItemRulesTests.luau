--!strict

-- Flare, Med Gel and Scanner rules (docs/specs/exploration-content.md, phase 1): hostile throw
-- input, the cooldown and the cap; healing maths and limits; scan target choice and cooldown;
-- config validation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.FieldItemRules)

local FieldItemRulesTests = {}

local CONFIG = GameConfig.FIELD_ITEMS
local FLARE = CONFIG.FLARE
local MED_GEL = CONFIG.MED_GEL
local SCANNER = CONFIG.SCANNER
local NAN = 0 / 0
local TOLERANCE = 1e-6

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, inner in value do
		result[key] = copy(inner)
	end
	return result
end

function FieldItemRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end
	local function near(a: number, b: number): boolean
		return math.abs(a - b) <= TOLERANCE
	end

	-- The approved starting values.
	check(FLARE.LIFETIME_SECONDS == 40, "a flare burns for 40 s")
	check(FLARE.STUN_RADIUS_STUDS == 12 and FLARE.STUN_SECONDS == 2, "a flare stuns within 12 studs for 2 s")
	check(MED_GEL.HEAL_AMOUNT == 50 and MED_GEL.DURATION_SECONDS == 5, "a gel heals 50 over 5 s")
	check(SCANNER.COOLDOWN_SECONDS == 30, "the scanner recharges for 30 s")

	-- Item kinds.
	check(Rules.GetKind("Flare") == "Flare" and Rules.GetKind("MedGel") == "MedGel", "flare and gel kinds")
	-- The Scanner is a held hotbar tool since playtest 2026-11-22 (HeldToolSystem), not a field item.
	check(Rules.GetKind("Scanner") == nil and not Rules.IsFieldItem("Scanner"), "the scanner is not a field item")
	for _, other in { "Battery", "RationBar", "", "flare" } do
		check(not Rules.IsFieldItem(other), `{other} is not a field item`)
	end
	check(not Rules.IsFieldItem(nil) and not Rules.IsFieldItem(12) and not Rules.IsFieldItem({}), "hostile item types")
	check(Rules.MustBeHeld("Flare") and not Rules.MustBeHeld("MedGel"), "only the flare must be held")
	check(Rules.IsConsumedOnUse("Flare") and Rules.IsConsumedOnUse("MedGel"), "flare and gel are spent")

	-- Flare throw -------------------------------------------------------------------------
	local origin = Vector3.new(10, 5, -20)
	-- A point this far from the origin, built with Vector3.new like a real request's aim.
	local function from(x: number, y: number, z: number): Vector3
		return Vector3.new(origin.X + x, origin.Y + y, origin.Z + z)
	end
	local function throwInput(): Rules.FlareThrowInput
		return {
			held = true,
			now = 100,
			lastThrowAt = nil,
			aliveCount = 0,
			origin = origin,
			aim = from(0, 0, 20),
		}
	end
	local good = Rules.ResolveFlareThrow(throwInput())
	check(good.ok and good.reason == "None", "a held flare aimed ahead is thrown")
	local goodDirection = assert(good.direction)
	check(near(goodDirection.Magnitude, 1), "the direction is a unit vector")
	check(
		near(goodDirection.Z, 1) and near(goodDirection.X, 0) and near(goodDirection.Y, 0),
		"the direction points at the aim"
	)
	check(near(good.distance, 20), "a throw inside the range keeps its distance")

	local function refused(label: string, mutate: (Rules.FlareThrowInput) -> (), reason: Rules.FlareReason): ()
		local value = throwInput()
		mutate(value)
		local result = Rules.ResolveFlareThrow(value)
		check(
			not result.ok and result.reason == reason and result.direction == nil and result.distance == 0,
			`{label} is refused as {reason}`
		)
	end
	refused("a flare that is not held", function(value)
		value.held = false
	end, "NotHeld")
	refused("a missing aim", function(value)
		value.aim = nil
	end, "InvalidAim")
	refused("a NaN aim", function(value)
		value.aim = Vector3.new(NAN, 0, 0)
	end, "InvalidAim")
	refused("a NaN aim on another axis", function(value)
		value.aim = Vector3.new(0, 0, NAN)
	end, "InvalidAim")
	refused("an infinite aim", function(value)
		value.aim = Vector3.new(math.huge, 0, 0)
	end, "InvalidAim")
	refused("a negative-infinite aim", function(value)
		value.aim = Vector3.new(0, -math.huge, 0)
	end, "InvalidAim")
	refused("a zero vector (aim at the origin)", function(value)
		value.aim = value.origin
	end, "InvalidAim")
	refused("an aim closer than the minimum", function(value)
		value.aim = from(FLARE.MIN_AIM_STUDS * 0.5, 0, 0)
	end, "InvalidAim")
	refused("an aim that is not a vector", function(value)
		(value :: any).aim = "north"
	end, "InvalidAim")
	refused("a NaN origin", function(value)
		value.origin = Vector3.new(NAN, 0, 0)
	end, "InvalidAim")
	refused("a throw inside the cooldown", function(value)
		value.lastThrowAt = value.now - FLARE.THROW_COOLDOWN_SECONDS * 0.5
	end, "Cooldown")
	refused("a throw at the same instant as the last", function(value)
		value.lastThrowAt = value.now
	end, "Cooldown")
	refused("a NaN clock", function(value)
		value.now = NAN
	end, "Cooldown")
	refused("a throw at the cap", function(value)
		value.aliveCount = FLARE.MAX_ALIVE_PER_PLAYER
	end, "TooMany")
	refused("a throw past the cap", function(value)
		value.aliveCount = FLARE.MAX_ALIVE_PER_PLAYER + 5
	end, "TooMany")
	refused("a NaN flare count", function(value)
		value.aliveCount = NAN
	end, "TooMany")
	-- Not held wins over everything else, so a spoofed item never reveals the other checks.
	refused("an unheld flare with a NaN aim", function(value)
		value.held = false
		value.aim = Vector3.new(NAN, NAN, NAN)
	end, "NotHeld")

	-- Over-range: the direction is kept and the distance is clamped to the maximum.
	for _, scale in { 1.01, 2, 100, 1e6 } do
		local value = throwInput()
		value.aim = from(FLARE.MAX_RANGE_STUDS * scale, 0, 0)
		local far = Rules.ResolveFlareThrow(value)
		local farDirection = assert(far.direction)
		check(far.ok and near(far.distance, FLARE.MAX_RANGE_STUDS), `an aim {scale}x past the range is clamped to it`)
		check(near(farDirection.Magnitude, 1) and near(farDirection.X, 1), "a clamped throw keeps a unit direction")
	end
	local edge = throwInput()
	edge.aim = from(0, FLARE.MAX_RANGE_STUDS, 0)
	check(near(Rules.ResolveFlareThrow(edge).distance, FLARE.MAX_RANGE_STUDS), "an aim at exactly the range is allowed")
	local diagonal = throwInput()
	diagonal.aim = from(3, 4, 0)
	local diagonalThrow = Rules.ResolveFlareThrow(diagonal)
	local diagonalDirection = assert(diagonalThrow.direction)
	check(
		near(diagonalThrow.distance, 5) and near(diagonalDirection.X, 0.6) and near(diagonalDirection.Y, 0.8),
		"a diagonal aim"
	)
	local ready = throwInput()
	ready.lastThrowAt = ready.now - FLARE.THROW_COOLDOWN_SECONDS
	check(Rules.ResolveFlareThrow(ready).ok, "a throw at the end of the cooldown is allowed")
	local almostFull = throwInput()
	almostFull.aliveCount = FLARE.MAX_ALIVE_PER_PLAYER - 1
	check(Rules.ResolveFlareThrow(almostFull).ok, "the last flare under the cap is allowed")

	check(
		near(Rules.GetFlareFlightSeconds(FLARE.FLIGHT_SPEED_STUDS_PER_SECOND), 1),
		"flight time is distance over speed"
	)
	for _, distance in { 0, -4, NAN, math.huge } do
		check(
			Rules.GetFlareFlightSeconds(distance) == FLARE.MIN_FLIGHT_SECONDS,
			"a bad distance uses the minimum flight"
		)
	end
	check(Rules.GetFlareMessage("Cooldown") == FLARE.MESSAGES.COOLDOWN, "cooldown message")
	check(Rules.GetFlareMessage("TooMany") == FLARE.MESSAGES.TOO_MANY, "cap message")
	check(Rules.GetFlareMessage("NotHeld") == FLARE.MESSAGES.NOT_HELD, "not-held message")
	check(
		Rules.GetFlareMessage("InvalidAim") == nil and Rules.GetFlareMessage("None") == nil,
		"no message for the rest"
	)

	-- Med Gel -----------------------------------------------------------------------------
	local allowed, reason = Rules.CanUseMedGel(40, 100, false)
	check(allowed and reason == "None", "a hurt player can use a gel")
	allowed, reason = Rules.CanUseMedGel(40, 100, true)
	check(not allowed and reason == "AlreadyHealing", "one gel at a time")
	allowed, reason = Rules.CanUseMedGel(100, 100, false)
	check(not allowed and reason == "FullHealth", "a gel is not wasted at full health")
	allowed, reason = Rules.CanUseMedGel(120, 100, false)
	check(not allowed and reason == "FullHealth", "over full health counts as full")
	for _, health in { 0, -5, NAN, math.huge } do
		allowed, reason = Rules.CanUseMedGel(health, 100, false)
		check(not allowed and reason == "Dead", "a dead or invalid health cannot use a gel")
	end
	allowed, reason = Rules.CanUseMedGel(40, 0, false)
	check(not allowed and reason == "Dead", "a zero maximum cannot use a gel")
	check(Rules.GetMedGelMessage("AlreadyHealing") == MED_GEL.MESSAGES.ALREADY_HEALING, "already-healing message")
	check(Rules.GetMedGelMessage("FullHealth") == MED_GEL.MESSAGES.FULL_HEALTH, "full-health message")
	check(
		Rules.GetMedGelMessage("None") == MED_GEL.MESSAGES.APPLIED and Rules.GetMedGelMessage("Dead") == nil,
		"applied message"
	)

	local tickHeal = Rules.GetMedGelTickHeal()
	local ticks = MED_GEL.DURATION_SECONDS / MED_GEL.TICK_SECONDS
	check(near(tickHeal * ticks, MED_GEL.HEAL_AMOUNT), "the ticks add up to the heal amount")
	-- From 10 health: every tick lands, the gel ends after the duration, and 50 is healed.
	local health, remaining, finished = 10, MED_GEL.HEAL_AMOUNT, false
	local steps = 0
	while not finished do
		health, remaining, finished = Rules.StepMedGel(health, 100, remaining)
		steps += 1
		check(health <= 100 and remaining >= 0, "a tick stays inside the limits")
		assert(steps <= ticks + 1, "the gel never runs longer than its duration")
	end
	check(steps == ticks, `the gel takes {ticks} ticks, which is {MED_GEL.DURATION_SECONDS} s`)
	check(near(health, 10 + MED_GEL.HEAL_AMOUNT), "a gel heals exactly its amount when there is room")
	-- From 80 health: capped at the maximum, and it still ends on time.
	health, remaining, finished, steps = 80, MED_GEL.HEAL_AMOUNT, false, 0
	while not finished do
		health, remaining, finished = Rules.StepMedGel(health, 100, remaining)
		steps += 1
		check(health <= 100, "a gel never heals above the maximum")
	end
	check(near(health, 100) and steps == ticks, "a capped gel fills the bar and lasts the same time")
	-- Damage during the heal: the rest still applies from the lower health.
	local hurt, hurtRemaining = Rules.StepMedGel(30, 100, MED_GEL.HEAL_AMOUNT)
	check(near(hurt, 30 + tickHeal) and near(hurtRemaining, MED_GEL.HEAL_AMOUNT - tickHeal), "one tick heals one share")
	local afterHit, afterRemaining = Rules.StepMedGel(hurt - 20, 100, hurtRemaining)
	check(
		near(afterHit, hurt - 20 + tickHeal) and near(afterRemaining, hurtRemaining - tickHeal),
		"damage does not cancel the gel"
	)
	-- Lost on death.
	local deadHealth, deadRemaining, deadFinished = Rules.StepMedGel(0, 100, 30)
	check(deadHealth == 0 and deadRemaining == 0 and deadFinished, "a dead player loses the rest of the gel")
	deadHealth, deadRemaining, deadFinished = Rules.StepMedGel(-3, 100, 30)
	check(deadHealth == -3 and deadRemaining == 0 and deadFinished, "negative health ends the gel without healing")
	-- Hostile or exhausted inputs end the heal and never raise health.
	for _, input in { { 50, 100, 0 }, { 50, 100, -10 }, { 50, 100, NAN }, { 50, 0, 20 }, { 50, NAN, 20 } } do
		local nextHealth, nextRemaining, done = Rules.StepMedGel(input[1], input[2], input[3])
		check(nextHealth == 50 and nextRemaining == 0 and done, "an invalid heal step ends without healing")
	end
	local lastHealth, lastRemaining, lastDone = Rules.StepMedGel(50, 100, tickHeal * 0.5)
	check(
		near(lastHealth, 50 + tickHeal * 0.5) and lastRemaining <= TOLERANCE and lastDone,
		"a part share finishes the gel"
	)
	local overMax = Rules.StepMedGel(130, 100, 20)
	check(overMax == 130, "health already above the maximum is left alone")

	-- Scanner -----------------------------------------------------------------------------
	local here = Vector3.new(0, 0, 0)
	local nearCache, farCache = Vector3.new(30, 0, 0), Vector3.new(0, 0, 300)
	local nearAstronaut, farAstronaut = Vector3.new(0, 0, 12), Vector3.new(-200, 0, 0)
	local target = Rules.ChooseScanTarget(here, { farCache, nearCache }, { farAstronaut })
	check(target ~= nil and target.kind == "Cache" and target.position == nearCache, "the nearest unopened cache wins")
	check(target ~= nil and near(target.distance, 30), "the ping carries the distance")
	target = Rules.ChooseScanTarget(here, { farCache, nearCache }, { farAstronaut, nearAstronaut })
	check(target ~= nil and target.kind == "Astronaut" and target.position == nearAstronaut, "a nearer astronaut wins")
	target = Rules.ChooseScanTarget(here, {}, { farAstronaut })
	check(target ~= nil and target.kind == "Astronaut" and near(target.distance, 200), "astronauts alone")
	target = Rules.ChooseScanTarget(here, { farCache }, {})
	check(target ~= nil and target.kind == "Cache" and near(target.distance, 300), "caches alone")
	check(Rules.ChooseScanTarget(here, {}, {}) == nil, "nothing left to find")
	target = Rules.ChooseScanTarget(here, { Vector3.new(50, 0, 0) }, { Vector3.new(0, 0, 50) })
	check(target ~= nil and target.kind == "Cache", "an exact tie goes to the cache")
	target = Rules.ChooseScanTarget(Vector3.new(0, 0, 290), { farCache, nearCache }, { nearAstronaut })
	check(target ~= nil and target.position == farCache, "nearest is measured from the user")
	target = Rules.ChooseScanTarget(here, { Vector3.new(NAN, 0, 0), farCache }, { Vector3.new(math.huge, 0, 0) })
	check(target ~= nil and target.position == farCache, "invalid positions are skipped")
	check(Rules.ChooseScanTarget(here, { Vector3.new(NAN, 0, 0) }, {}) == nil, "only invalid positions means nothing")
	check(
		Rules.ChooseScanTarget(Vector3.new(NAN, 0, 0), { nearCache }, {}) == nil,
		"an invalid user position finds nothing"
	)
	target = Rules.ChooseScanTarget(here, { here }, {})
	check(target ~= nil and target.distance == 0, "a cache underfoot is still a target")

	local canScan, wait = Rules.CanScan(500, nil)
	check(canScan and wait == 0, "the first scan is free")
	canScan, wait = Rules.CanScan(500, 500)
	check(not canScan and wait == SCANNER.COOLDOWN_SECONDS, "a scan right after another waits the whole cooldown")
	canScan, wait = Rules.CanScan(500 + SCANNER.COOLDOWN_SECONDS - 0.25, 500)
	check(not canScan and wait == 1, "the wait rounds up to a whole second")
	canScan, wait = Rules.CanScan(500 + SCANNER.COOLDOWN_SECONDS * 0.5, 500)
	check(not canScan and wait == math.ceil(SCANNER.COOLDOWN_SECONDS * 0.5), "half the cooldown left")
	canScan, wait = Rules.CanScan(500 + SCANNER.COOLDOWN_SECONDS, 500)
	check(canScan and wait == 0, "a scan at the end of the cooldown is allowed")
	canScan, wait = Rules.CanScan(500 + SCANNER.COOLDOWN_SECONDS * 3, 500)
	check(canScan and wait == 0, "a scan long after is allowed")
	canScan = Rules.CanScan(NAN, 500)
	check(not canScan, "a NaN clock cannot scan")

	check(
		Rules.GetScanLabel("Cache") == SCANNER.LABELS.Cache
			and Rules.GetScanLabel("Astronaut") == SCANNER.LABELS.Astronaut,
		"labels"
	)
	check(Rules.GetScanNotice(nil) == SCANNER.MESSAGES.NOTHING, "nothing-left notice")
	local found = Rules.GetScanNotice({ kind = "Astronaut", position = nearAstronaut, distance = 211.6 })
	check(
		found == string.format(SCANNER.MESSAGES.FOUND_FORMAT, SCANNER.LABELS.Astronaut, 212),
		"the found notice names the target and a rounded distance"
	)
	check(
		Rules.GetScanCooldownNotice(12) == string.format(SCANNER.MESSAGES.COOLDOWN_FORMAT, 12),
		"the cooldown notice shows the seconds left"
	)
	check(Rules.GetScanCooldownNotice(0) == string.format(SCANNER.MESSAGES.COOLDOWN_FORMAT, 1), "never zero seconds")

	local arrive = SCANNER.ARRIVE_DISTANCE_STUDS
	check(Rules.IsPingLive(10, 20, arrive + 1), "a fresh ping away from its target is live")
	check(not Rules.IsPingLive(20, 20, arrive + 1), "a ping ends when it expires")
	check(not Rules.IsPingLive(10, 20, arrive), "a ping ends on arrival")
	check(not Rules.IsPingLive(10, 0, 500), "a cleared ping is not live")
	check(not Rules.IsPingLive(10, nil, 500) and not Rules.IsPingLive(10, "soon", 500), "a missing expiry is not live")
	check(not Rules.IsPingLive(NAN, 20, 500) and not Rules.IsPingLive(10, 20, NAN), "NaN is never live")

	-- Config validation --------------------------------------------------------------------
	local worldItems = GameConfig.WORLD_ITEMS.DEFINITIONS
	local groundTools = GameConfig.GROUND_TOOLS
	check(pcall(Rules.ValidateConfig, CONFIG, worldItems, groundTools), "the shipped config is valid")
	local function refuses(label: string, mutate: (config: any, worldItems: any, groundTools: any) -> ()): ()
		local config, items, tools = copy(CONFIG), copy(worldItems), copy(groundTools)
		-- copy() turns Vector3 and Color3 doubles into plain tables; validation reads numbers only.
		mutate(config, items, tools)
		check(not pcall(Rules.ValidateConfig, config, items, tools), `config validation refuses {label}`)
	end
	refuses("a scanner that is still a world item", function(_, items)
		items.Scanner = { storable = true }
	end)
	refuses("a scanner with no hotbar tool", function(_, _, tools)
		tools.Scanner = nil
	end)
	refuses("a missing scanner ready attribute", function(config)
		config.SCANNER.READY_AT_ATTRIBUTE_NAME = ""
	end)
	refuses("a missing notice attribute", function(config)
		config.NOTICE.TEXT_ATTRIBUTE_NAME = ""
	end)
	refuses("an item type with no world item", function(config)
		config.FLARE.ITEM_TYPE = "Torch"
	end)
	refuses("an item that cannot be stored", function(_, items)
		items.MedGel.storable = false
	end)
	refuses("two field items sharing one item type", function(config)
		config.SCANNER.ITEM_TYPE = config.FLARE.ITEM_TYPE
	end)
	refuses("a zero range", function(config)
		config.FLARE.MAX_RANGE_STUDS = 0
	end)
	refuses("a NaN range", function(config)
		config.FLARE.MAX_RANGE_STUDS = NAN
	end)
	refuses("a minimum aim past the range", function(config)
		config.FLARE.MIN_AIM_STUDS = config.FLARE.MAX_RANGE_STUDS
	end)
	refuses("a negative throw cooldown", function(config)
		config.FLARE.THROW_COOLDOWN_SECONDS = -1
	end)
	refuses("a fractional flare cap", function(config)
		config.FLARE.MAX_ALIVE_PER_PLAYER = 1.5
	end)
	refuses("a zero flare cap", function(config)
		config.FLARE.MAX_ALIVE_PER_PLAYER = 0
	end)
	refuses("a zero lifetime", function(config)
		config.FLARE.LIFETIME_SECONDS = 0
	end)
	refuses("a zero stun radius", function(config)
		config.FLARE.STUN_RADIUS_STUDS = 0
	end)
	refuses("an infinite stun", function(config)
		config.FLARE.STUN_SECONDS = math.huge
	end)
	refuses("a zero heal", function(config)
		config.MED_GEL.HEAL_AMOUNT = 0
	end)
	refuses("a tick longer than the heal", function(config)
		config.MED_GEL.TICK_SECONDS = config.MED_GEL.DURATION_SECONDS + 1
	end)
	refuses("a zero tick", function(config)
		config.MED_GEL.TICK_SECONDS = 0
	end)
	refuses("a negative scan cooldown", function(config)
		config.SCANNER.COOLDOWN_SECONDS = -30
	end)
	refuses("a zero ping time", function(config)
		config.SCANNER.PING_SECONDS = 0
	end)
	refuses("a missing ping attribute", function(config)
		config.SCANNER.POSITION_ATTRIBUTE_NAME = nil
	end)
	refuses("a missing label", function(config)
		config.SCANNER.LABELS.Astronaut = ""
	end)

	return { casesTested = cases }
end

return table.freeze(FieldItemRulesTests)
