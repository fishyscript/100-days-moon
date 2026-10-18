--!strict

local config = {
	HUD = {
		DAY_TRANSITION_FADE_IN_SECONDS = 0.36,
		DAY_TRANSITION_TICK_SECONDS = 0.24,
		DAY_TRANSITION_HOLD_SECONDS = 3.2,
		DAY_TRANSITION_FADE_OUT_SECONDS = 0.55,
		DAY_TRANSITION_RAID_GRACE_SECONDS = 0.35,
		DAY_TRANSITION_ENTRY_SCALE = 0.9,
		DAY_TRANSITION_EXIT_SCALE = 1.1,
		DAY_TRANSITION_NUMBER_TICK_SCALE = 1.2,
	},
}
local function load(source: string, env: any?): any
	local fn = assert(loadstring(source))
	setfenv(fn, setmetatable(env or {}, { __index = getfenv() }))
	return fn()
end
local rules = load(durationSource, {
	game = {
		GetService = function()
			return { Shared = { Config = { GameConfig = "Config" } } }
		end,
	},
	require = function()
		return config
	end,
})
assert(math.abs(rules.GetDuration(2, 3) - 4.35) < 0.00001, "ordinary next-day duration")
assert(math.abs(rules.GetDuration(2, 6) - 5.07) < 0.00001, "rescue bonuses must finish counting before raid")
assert(math.abs(rules.GetDuration(1, 1) - 4.11) < 0.00001, "initial Day1 has no count ticks")
local hud = load(hudSource)
assert(not hud.ShouldShowGeneratorUI(nil, false, false), "initial replication must not flash UI")
assert(not hud.ShouldShowGeneratorUI(false, false, false), "hidden construction UI")
assert(not hud.ShouldShowGeneratorUI(true, true, false), "camera cinematic hides UI")
assert(not hud.ShouldShowGeneratorUI(true, false, true), "camera return hides UI")
assert(hud.ShouldShowGeneratorUI(true, false, false), "ready generator shows UI")
local now, cancelled, cinematic = 0, false, false
local deadline = 4.35
local env = {
	Workspace = {
		GetServerTimeNow = function()
			return now
		end,
	},
	DayCycle = {
		GetPresentationEndsAt = function()
			return deadline
		end,
	},
	GameConfig = config,
	CONFIG = { STATE_POLL_INTERVAL_SECONDS = 0.1 },
	RunState = {
		IsCinematicActive = function()
			return cinematic
		end,
	},
	isRaidCancelled = function()
		return cancelled
	end,
	task = {
		wait = function(dt)
			now += dt
			if now > 8 then
				cinematic = false
			end
		end,
	},
}
local wait = load(waitSource .. "\nreturn waitForDayPresentation", env)
assert(wait(1) and now + 0.000001 >= 4.7, "raid started before day animation plus replication grace")
now = 0
cancelled = true
assert(not wait(1) and now == 0, "cancelled raid should not wait or start")
now = 0
cancelled = false
cinematic = true
assert(wait(1) and now >= 8, "existing cinematic must finish before recurring raid")
now = 20
cinematic = false
assert(wait(1) and now == 20, "completed day must not add another delay")
print("PASS 12 day duration, raid-after-day wait and generator UI rule checks")
