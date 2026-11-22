--!strict

-- Held hotbar tools (docs/specs/playtest-2026-11-22-features.md, parts 2 and 3): kinds, the
-- request rate limit, the hammer's repair rule, the scanner's recharge readout, touch labels and
-- the shipped HELD_TOOLS config.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)

local HeldToolRulesTests = {}

local NAN = 0 / 0

function HeldToolRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, `[HeldToolRulesTests] {message}`)
	end

	-- Kinds ---------------------------------------------------------------------------------
	local kinds = { RepairHammer = "Hammer", Scanner = "Scanner", Broken = "Wrench" }
	check(Rules.GetKind("RepairHammer", kinds) == "Hammer", "the hammer is a Hammer")
	check(Rules.GetKind("Scanner", kinds) == "Scanner", "the scanner is a Scanner")
	check(Rules.GetKind("Broken", kinds) == nil, "an unknown kind is not a held tool")
	check(Rules.GetKind("SpaceKnife", kinds) == nil, "the knife is not a held tool")
	for _, value in { nil :: any, 5, true, {}, "" } do
		check(not Rules.IsHeldTool(value, kinds), `{tostring(value)} is not a held tool`)
	end

	-- Request rate limit ------------------------------------------------------------------------
	local window: Rules.RequestWindow? = nil
	local allowed = 0
	for index = 1, 15 do
		local ok
		ok, window = Rules.AllowRequest(100 + index * 0.01, window, 10)
		if ok then
			allowed += 1
		end
	end
	check(allowed == 10, "ten requests in one second, no more")
	local okAfter
	okAfter, window = Rules.AllowRequest(101.2, window, 10)
	check(okAfter and window ~= nil and window.count == 1, "a new second opens a new window")
	local okBack, backWindow = Rules.AllowRequest(50, window, 10)
	check(okBack and backWindow.count == 1 and backWindow.startedAt == 50, "a clock going backwards resets")
	for _, bad in { NAN, math.huge } do
		local okBad = Rules.AllowRequest(bad, nil, 10)
		check(not okBad, "a broken clock is refused")
	end
	check(not (Rules.AllowRequest(1, nil, 0)), "a zero limit refuses everything")

	-- The hammer's repair rule -------------------------------------------------------------------
	check(Rules.CanHammerRepair(10, 18, 100, 450, 2, 1), "in range and damaged repairs")
	check(Rules.CanHammerRepair(18, 18, 0, 450, 2, 1), "at the edge of range, destroyed, repairs")
	check(not Rules.CanHammerRepair(18.01, 18, 100, 450, 2, 1), "out of range doesn't repair")
	check(not Rules.CanHammerRepair(5, 18, 450, 450, 2, 1), "a full generator doesn't repair")
	check(not Rules.CanHammerRepair(5, 18, 10, 450, 0, 1), "the opening generator doesn't repair")
	check(not Rules.CanHammerRepair(5, 18, 10, 0, 2, 1), "no maximum, no repair")
	for _, bad in { NAN, math.huge, -1 } do
		check(not Rules.CanHammerRepair(bad, 18, 10, 450, 2, 1), `a distance of {bad} doesn't repair`)
		check(not Rules.CanHammerRepair(5, 18, bad, 450, 2, 1) or bad == -1, `a health of {bad} doesn't repair`)
	end

	-- Scanner readout ------------------------------------------------------------------------------
	check(Rules.GetSecondsUntilReady(100, 130) == 30, "30 s left")
	check(Rules.GetSecondsUntilReady(100, 100.2) == 1, "a part second rounds up")
	check(Rules.GetSecondsUntilReady(100, 90) == 0, "a past time is ready")
	check(Rules.GetSecondsUntilReady(100, nil) == 0 and Rules.GetSecondsUntilReady(100, NAN) == 0, "no time is ready")

	-- Touch labels ------------------------------------------------------------------------------
	local labels = { REPAIR = "REPAIR", SWING = "SWING", SCAN = "SCAN", SCAN_RECHARGING_FORMAT = "SCAN %dS" }
	check(Rules.GetTouchLabel("Hammer", labels, true, 0) == "REPAIR", "the hammer by a damaged generator")
	check(Rules.GetTouchLabel("Hammer", labels, false, 0) == "SWING", "the hammer elsewhere")
	check(Rules.GetTouchLabel("Scanner", labels, false, 0) == "SCAN", "a ready scanner")
	check(Rules.GetTouchLabel("Scanner", labels, false, 12) == "SCAN 12S", "a recharging scanner")

	-- Shipped config --------------------------------------------------------------------------------
	local config = GameConfig.HELD_TOOLS
	local shippedKinds: { [string]: string } = config.ITEM_KINDS :: any
	check(Rules.GetKind(config.HAMMER.ITEM_TYPE, shippedKinds) == "Hammer", "the shipped hammer is a held tool")
	for itemType in shippedKinds do
		local tool = GameConfig.GROUND_TOOLS[itemType]
		check(
			tool ~= nil and tool.droppable == true and tool.isWeapon ~= true,
			`{itemType} is a droppable non-weapon tool`
		)
		check(GameConfig.UPGRADES.DEFINITIONS[itemType] == nil, `{itemType} is not an upgrade output`)
	end
	local hammer = config.HAMMER
	check(hammer.SWING_SECONDS > 0 and hammer.SWING_GRACE_SECONDS >= 0, "the swing timing is valid")
	check(hammer.SWING_GRACE_SECONDS < hammer.SWING_SECONDS, "the grace is shorter than a swing")
	-- 2.7 percent every 0.6 s is the hammer's old 4.5 percent a second.
	check(
		math.abs(hammer.REPAIR_PERCENT_PER_SWING / hammer.SWING_SECONDS - 4.5) < 1e-6,
		"the hammer repairs 4.5 percent a second"
	)
	check(config.MAX_REQUESTS_PER_SECOND >= math.ceil(1 / hammer.SWING_SECONDS), "the rate limit allows a held swing")
	check(
		math.abs(
			hammer.REPAIR_PERCENT_PER_SWING / hammer.SWING_SECONDS
				- 3 * GameConfig.GENERATOR.HEALTH.REPAIR_PERCENT_PER_SECOND_HANDS
		) < 1e-6,
		"the hammer is three times the hands"
	)

	return { casesTested = cases }
end

return table.freeze(HeldToolRulesTests)
