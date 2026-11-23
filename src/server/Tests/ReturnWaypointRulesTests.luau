--!strict

-- Offline tests for the way-back-to-base marker rules (QA hotfix 5).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CONFIG = require(ReplicatedStorage.Shared.Config.ReturnWaypointConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.ReturnWaypointRules)

local Tests = {}

local function state(overrides: { [string]: any }?): Rules.State
	local value: { [string]: any } = {
		enabled = true,
		settingOn = true,
		runActive = true,
		normalRun = true,
		alive = true,
		insideShield = false,
		distance = 120,
	}
	if overrides ~= nil then
		for key, override in overrides do
			value[key] = override
		end
	end
	return value :: any
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	local hide = CONFIG.HIDE_WITHIN_STUDS

	check(Rules.ShouldShow(state(), hide), "outside the shield, alive, in a run: shown")
	check(not Rules.ShouldShow(state({ insideShield = true }), hide), "inside the shield: hidden")
	check(not Rules.ShouldShow(state({ alive = false }), hide), "dead: hidden")
	check(not Rules.ShouldShow(state({ runActive = false }), hide), "no active run: hidden")
	check(not Rules.ShouldShow(state({ normalRun = false }), hide), "during the opening: hidden")
	check(not Rules.ShouldShow(state({ settingOn = false }), hide), "Settings toggle off: hidden")
	check(not Rules.ShouldShow(state({ enabled = false }), hide), "config off: hidden")
	check(not Rules.ShouldShow(state({ distance = hide - 1 }), hide), "next to the base: hidden")
	check(not Rules.ShouldShow(state({ distance = 0 / 0 }), hide), "a NaN distance: hidden")

	local viewport = Vector2.new(800, 600)
	local margin = Vector2.new(50, 50)
	local frac = CONFIG.CENTER_HIDE_FRACTION
	local centred = Rules.Place(Vector3.new(400, 300, 10), viewport, margin, frac)
	check(not centred.visible, "the base at the screen centre: hidden, the centre stays clear")
	local onScreen = Rules.Place(Vector3.new(700, 300, 10), viewport, margin, frac)
	check(onScreen.visible and onScreen.position == Vector2.new(700, 300), "on screen: over the base")
	check(onScreen.rotation == 90, "on screen: points down at the base")
	local right = Rules.Place(Vector3.new(2000, 300, 10), viewport, margin, frac)
	check(right.visible and right.position.X == 750 and right.position.Y == 300, "off the right: on the right edge")
	check(math.abs(right.rotation) < 0.001, "off the right: points right")
	local behind = Rules.Place(Vector3.new(700, 300, -10), viewport, margin, frac)
	check(behind.visible and behind.position.X < 400, "behind the camera: mirrored to the far edge")
	check(math.abs(math.abs(behind.rotation) - 180) < 0.001, "behind and to the right: points left (turn around)")
	local exactBehind = Rules.Place(Vector3.new(400, 300, -10), viewport, margin, frac)
	check(exactBehind.visible and exactBehind.position.Y == 550, "straight behind: bottom edge")
	return { casesTested = cases }
end

return Tests
