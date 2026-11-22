--!strict

-- Dev panel rules (docs/specs/dev-panel.md): access, the crew rule, the rate limit, request
-- validation against hostile values, hook command strings, and the dev-run analytics gate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.DevPanelRules)
local DevMath = require(ReplicatedStorage.Shared.Modules.DevPanelMath)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)

local Action = Rules.Action
local Tests = {}

local LISTED = 9868189322
local STRANGER = 12345

local function context(): Rules.Context
	return {
		totalDays = 100,
		jumpDayMin = DevPanelConfig.RUN.JUMP_DAY_MIN,
		jumpDayMax = DevPanelConfig.RUN.JUMP_DAY_MAX,
		scheduleLength = 8,
		maxFuelUnits = 5000,
		maxSpawnCount = DevPanelConfig.ALIENS.MAX_PER_SPAWN,
		maxMaterialAmount = 50,
		maxChoiceLength = DevPanelConfig.REQUESTS.MAX_CHOICE_LENGTH,
		repairSeconds = DevPanelConfig.RUN.REPAIR_SECONDS,
		mapCenterX = 0,
		mapCenterZ = 0,
		mapRadius = 312,
		maxAbsoluteY = 2000,
		choices = {
			alien = Rules.ChoiceSet(DevPanelConfig.ALIENS.TYPES),
			item = Rules.ChoiceSet(DevPanelConfig.PLAYER.ITEMS),
			site = { CrashedProbe = true, AlienNest = true },
			material = { Coal = true },
		},
	}
end

local function request(overrides: { [string]: any }): { [string]: any }
	local value: { [string]: any } = {
		requestId = 1,
		action = Action.EndDay,
		number = 0,
		choice = "",
		position = Vector3.new(0, 0, 0),
		flag = false,
	}
	for key, override in overrides do
		value[key] = override
	end
	return value
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	local nan = 0 / 0
	local allowlist = { [LISTED] = "skardev21" }

	-- Access: Studio gives everyone the panel unless the live rules are switched on there.
	check(Rules.IsAllowed(LISTED, allowlist, false, false), "the listed id is allowed live")
	check(not Rules.IsAllowed(STRANGER, allowlist, false, false), "an unlisted id is refused live")
	check(Rules.IsAllowed(STRANGER, allowlist, true, false), "Studio allows anyone by default")
	check(not Rules.IsAllowed(STRANGER, allowlist, true, true), "Studio with live rules refuses the unlisted")
	check(Rules.IsAllowed(LISTED, allowlist, true, true), "Studio with live rules keeps the listed id")
	check(not Rules.IsAllowed(nan, allowlist, false, false), "a NaN id is refused")
	check(not Rules.IsAllowed("9868189322", allowlist, false, false), "a string id is refused")
	check(not Rules.IsAllowed(0, { [0] = "x" }, false, false), "id 0 is refused even if listed")

	-- Crew rule: everyone in the server must be on the list.
	check(Rules.IsCrewAllowed({ LISTED }, allowlist, false, false), "solo listed player passes")
	check(not Rules.IsCrewAllowed({ LISTED, STRANGER }, allowlist, false, false), "a stranger blocks the crew")
	check(Rules.IsCrewAllowed({ LISTED, STRANGER }, allowlist, true, false), "Studio allows any crew")
	check(Rules.IsCrewAllowed({}, allowlist, false, false), "an empty server has no stranger")

	-- Rate limit: a rolling second.
	local stamps: { number } = {}
	local per = DevPanelConfig.REQUESTS.PER_SECOND
	for index = 1, per do
		check(Rules.TakeRequestSlot(stamps, 10 + index * 0.01, per), `request {index} in a second is allowed`)
	end
	check(not Rules.TakeRequestSlot(stamps, 10.5, per), "one more in the same second is refused")
	check(Rules.TakeRequestSlot(stamps, 11.02, per), "a slot frees once a second has passed")

	-- Request shape.
	local ctx = context()
	local parsed, reason = Rules.ReadRequest(request({}), ctx)
	check(parsed ~= nil and parsed.action == Action.EndDay and reason == nil, "a plain EndDay parses")
	check(select(2, Rules.ReadRequest("EndDay", ctx)) == "BadRequest", "a non-table is refused")
	check(select(2, Rules.ReadRequest(request({ requestId = 0 }), ctx)) == "BadRequestId", "request id 0 is refused")
	check(
		select(2, Rules.ReadRequest(request({ requestId = 1.5 }), ctx)) == "BadRequestId",
		"a fractional id is refused"
	)
	check(select(2, Rules.ReadRequest(request({ requestId = nan }), ctx)) == "BadRequestId", "a NaN id is refused")
	check(
		select(2, Rules.ReadRequest(request({ action = 99 }), ctx)) == "UnknownAction",
		"an unknown action is refused"
	)
	check(select(2, Rules.ReadRequest(request({ action = nan }), ctx)) == "UnknownAction", "a NaN action is refused")
	check(
		select(2, Rules.ReadRequest(request({ action = 3.5 }), ctx)) == "UnknownAction",
		"a fractional action is refused"
	)

	-- Numbers: whole, finite, in range.
	local jump = function(day: any)
		return Rules.ReadRequest(request({ action = Action.JumpToDay, number = day }), ctx)
	end
	check(jump(2) ~= nil and jump(99) ~= nil, "days 2 and 99 are in range")
	check(select(2, jump(1)) == "NumberOutOfRange", "day 1 is out of range")
	check(select(2, jump(100)) == "NumberOutOfRange", "day 100 is out of range (End day wins instead)")
	check(select(2, jump(nan)) == "BadNumber", "a NaN day is refused")
	check(select(2, jump(math.huge)) == "BadNumber", "an infinite day is refused")
	check(select(2, jump(50.5)) == "BadNumber", "a fractional day is refused")
	check(select(2, jump("50")) == "BadNumber", "a string day is refused")
	local shortRun = context()
	shortRun.totalDays = 30
	check(
		select(2, Rules.ReadRequest(request({ action = Action.JumpToDay, number = 30 }), shortRun))
			== "NumberOutOfRange",
		"the jump stays below the run's last day"
	)
	check(
		select(2, Rules.ReadRequest(request({ action = Action.StartRaid, number = 1 }), ctx)) == "NumberOutOfRange",
		"raid 1 (First Contact) can't be started"
	)
	check(
		Rules.ReadRequest(request({ action = Action.StartRaid, number = 8 }), ctx) ~= nil,
		"the last scheduled raid can be started"
	)
	check(
		select(2, Rules.ReadRequest(request({ action = Action.AddFuel, number = 5001 }), ctx)) == "NumberOutOfRange",
		"fuel over the hook's cap is refused"
	)

	-- Choices: looked up in config, never free text.
	local spawn = function(overrides: { [string]: any })
		local base: { [string]: any } = {
			action = Action.SpawnAliens,
			choice = "BruteAlien",
			number = 3,
			position = Vector3.new(10, 5, 10),
			flag = true,
		}
		for key, value in overrides do
			base[key] = value
		end
		return Rules.ReadRequest(request(base), ctx)
	end
	local spawned = spawn({})
	check(
		spawned ~= nil and spawned.choice == "BruteAlien" and spawned.number == 3 and spawned.flag == true,
		"a frozen Brute spawn parses"
	)
	check(select(2, spawn({ choice = "NestCore" })) == "UnknownChoice", "the Nest core isn't spawnable")
	check(select(2, spawn({ choice = string.rep("A", 33) })) == "BadChoice", "a long choice is refused")
	check(select(2, spawn({ choice = "" })) == "BadChoice", "an empty choice is refused")
	check(select(2, spawn({ choice = 5 })) == "BadChoice", "a number choice is refused")
	check(select(2, spawn({ number = 0 })) == "NumberOutOfRange", "zero aliens is refused")
	check(select(2, spawn({ number = 11 })) == "NumberOutOfRange", "more than the per-spawn cap is refused")
	check(select(2, spawn({ flag = "yes" })) == "BadFlag", "a non-boolean flag is refused")

	-- Positions: finite and inside the map.
	check(select(2, spawn({ position = Vector3.new(nan, 0, 0) })) == "BadPosition", "a NaN position is refused")
	check(
		select(2, spawn({ position = Vector3.new(0, math.huge, 0) })) == "BadPosition",
		"an infinite height is refused"
	)
	check(select(2, spawn({ position = Vector3.new(400, 0, 0) })) == "BadPosition", "outside the map is refused")
	check(select(2, spawn({ position = Vector3.new(0, 2500, 0) })) == "BadPosition", "far above the map is refused")
	check(select(2, spawn({ position = { X = 0, Y = 0, Z = 0 } })) == "BadPosition", "a spoofed table is refused")
	check(spawn({ position = Vector3.new(220, 0, 220) }) ~= nil, "a point inside the radius parses")

	check(
		select(2, Rules.ReadRequest(request({ action = Action.GiveItem, choice = "NotAnItem" }), ctx))
			== "UnknownChoice",
		"an unknown item is refused"
	)
	check(
		Rules.ReadRequest(request({ action = Action.TeleportSite, choice = "AlienNest" }), ctx) ~= nil,
		"a known site parses"
	)
	check(
		select(2, Rules.ReadRequest(request({ action = Action.AddMaterial, choice = "Coal", number = 51 }), ctx))
			== "NumberOutOfRange",
		"too much material is refused"
	)
	check(
		select(2, Rules.ReadRequest(request({ action = Action.GodMode, flag = 1 }), ctx)) == "BadFlag",
		"god mode needs a boolean"
	)

	-- Hook command strings, which the hook parses again.
	local function hookFor(overrides: { [string]: any }): string?
		local value = assert(Rules.ReadRequest(request(overrides), ctx))
		return Rules.BuildHookCommand(value, ctx)
	end
	check(hookFor({ action = Action.JumpToDay, number = 42 }) == "JumpToDay:42", "jump builds JumpToDay:n")
	check(hookFor({ action = Action.StartRaid, number = 3 }) == "StartRaid:3", "raid builds StartRaid:n")
	check(hookFor({ action = Action.BreakGenerator }) == "DrainShield", "break builds DrainShield")
	check(
		hookFor({ action = Action.RepairGenerator }) == `RepairGenerator:{DevPanelConfig.RUN.REPAIR_SECONDS}`,
		"repair builds RepairGenerator with the configured seconds"
	)
	check(hookFor({ action = Action.SkipIntro }) == "SkipIntro", "skip intro builds SkipIntro")
	check(
		hookFor({ action = Action.TeleportSite, choice = "AlienNest" }) == "GoToSite:AlienNest",
		"a site teleport builds GoToSite:<site>"
	)
	check(hookFor({ action = Action.GodMode, flag = true }) == nil, "god mode isn't a hook command")
	for _, action in Action do
		local spec = assert(Rules.GetSpec(action), `action {action} has a spec`)
		if spec.hook ~= nil then
			check(#spec.hook + 6 <= 48, `{spec.hook} fits the hook's command length`)
		end
	end

	-- Spawn ring.
	local offsets = Rules.SpreadOffsets(4, 6)
	check(#offsets == 4 and offsets[1].x == 0 and offsets[1].z == 0, "the first alien stands at the aim point")
	check(math.abs(math.sqrt(offsets[2].x ^ 2 + offsets[2].z ^ 2) - 6) < 1e-9, "the others stand on the ring")
	check(#Rules.SpreadOffsets(0, 6) == 0, "no offsets for zero aliens")

	-- Every configured choice id is unique and short enough to send.
	for _, list in { DevPanelConfig.ALIENS.TYPES, DevPanelConfig.PLAYER.ITEMS } do
		local seen: { [string]: boolean } = {}
		for _, entry in list do
			check(not seen[entry.id], `{entry.id} is listed once`)
			check(#entry.id <= DevPanelConfig.REQUESTS.MAX_CHOICE_LENGTH, `{entry.id} fits the choice length`)
			seen[entry.id] = true
		end
	end

	-- Camera and lighting math.
	check(DevMath.DampAlpha(0, 0.016) == 1, "zero half-life snaps")
	check(math.abs(DevMath.DampAlpha(0.5, 0.5) - 0.5) < 1e-9, "one half-life closes half the gap")
	check(DevMath.DampAlpha(0.5, 0) == 1, "a zero frame snaps rather than dividing")
	check(DevMath.SmoothingHalfLife(0, 0.6) == 0 and DevMath.SmoothingHalfLife(1, 0.6) == 0.6, "smoothing ends")
	check(DevMath.SmoothingHalfLife(2, 0.6) == 0.6, "smoothing clamps above 1")
	check(DevMath.Ease(0) == 0 and DevMath.Ease(1) == 1 and DevMath.Ease(0.5) == 0.5, "ease ends and middle")
	check(DevMath.Ease(-1) == 0 and DevMath.Ease(2) == 1, "ease clamps")
	check(DevMath.MoveProgress(3, 6) == 0.5 and DevMath.MoveProgress(9, 6) == 1, "move progress")
	check(DevMath.MoveProgress(1, 0) == 1, "a zero-length move is done")
	local yaw, pitch = DevMath.YawPitch(0, 0, -1, math.rad(85))
	check(math.abs(yaw) < 1e-9 and math.abs(pitch) < 1e-9, "looking down -Z is yaw 0, pitch 0")
	local _, steep = DevMath.YawPitch(0, 1, 0, math.rad(85))
	check(math.abs(steep - math.rad(85)) < 1e-9, "straight up clamps to the pitch limit")
	local ox, oy, oz = DevMath.OrbitOffset(0, 10, 3)
	check(math.abs(ox - 10) < 1e-9 and oy == 3 and math.abs(oz) < 1e-9, "orbit offset at angle 0")
	check(DevMath.DarknessForClock(12, 6, 18, 2) == 0, "noon is day")
	check(DevMath.DarknessForClock(0, 6, 18, 2) == 1, "midnight is night")
	check(DevMath.DarknessForClock(24.5, 6, 18, 2) == 1, "clock wraps past 24")
	check(math.abs(DevMath.DarknessForClock(6, 6, 18, 2) - 0.5) < 1e-9, "dawn is half dark")
	check(math.abs(DevMath.DarknessForClock(18, 6, 18, 2) - 0.5) < 1e-9, "dusk is half dark")
	check(DevMath.SliderValue(50, 100, 0, 24, 0.5) == 12, "slider middle")
	check(
		DevMath.SliderValue(-10, 100, 2, 99, 1) == 2 and DevMath.SliderValue(500, 100, 2, 99, 1) == 99,
		"slider clamps"
	)
	check(DevMath.SliderValue(10, 0, 5, 9, 1) == 5, "a zero-width slider reads its minimum")

	-- A dev run stops GameAnalytics sends.
	local sent = 0
	local function bump()
		sent += 1
	end
	GameAnalytics.Configure({
		service = {
			LogOnboardingFunnelStepEvent = bump,
			LogFunnelStepEvent = bump,
			LogCustomEvent = bump,
			LogEconomyEvent = bump,
		} :: any,
		isStudio = function(): boolean
			return false
		end,
		clock = function(): number
			return 0
		end,
		playerCount = function(): number
			return 1
		end,
		isConnected = function(): boolean
			return true
		end,
		fieldKeys = { "CustomField01", "CustomField02", "CustomField03" },
		flowTypes = { Source = "Source", Sink = "Sink" },
		warn = function() end,
	})
	local player = {} :: any
	DevRun.SetActiveForTests(false)
	GameAnalytics.LogCustom(player, "DevPanelTest", 1)
	local before = sent
	DevRun.SetActiveForTests(true)
	GameAnalytics.LogCustom(player, "DevPanelTest", 1)
	check(before >= 1 and sent == before, "a dev run sends no GameAnalytics events")
	DevRun.SetActiveForTests(false)
	GameAnalytics.Configure(nil)

	return { casesTested = cases }
end

return Tests
