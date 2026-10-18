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
local function checkRenderer(
	startTime: number,
	deadline: number,
	previousDay: number,
	currentDay: number,
	opening: boolean,
	legacyEnabled: boolean?,
	activeOpeningRevision: number?,
	generation: number?
): (number, number?, number, any)
	local time = startTime
	local completion: number? = nil
	local transitions = 0
	local attributes: { [string]: any } = {}
	local delays: { { any } } = {}
	local visible, shown, waits = false, false, 0
	local transition = setmetatable({}, {
		__index = function(_: any, key: string): boolean?
			if key == "Visible" then
				return visible
			end
			return nil
		end,
		__newindex = function(_: any, key: string, value: boolean): ()
			assert(key == "Visible")
			visible = value
			shown = shown or value
		end,
	})
	local renderEnv: any = {
		GameConfig = config,
		HUDConfig = { LEGACY_ENABLED = { DAY_TRANSITION = legacyEnabled ~= false } },
		DayTransitionRules = rules,
		openingDayOneRunningRevision = if opening then 1 else 0,
		openingDayOneRevision = activeOpeningRevision or 1,
		workspace = {
			GetAttribute = function(): number
				return deadline
			end,
			GetServerTimeNow = function(): number
				return time
			end,
		},
		dayTransitionGeneration = 1,
		dayTransitionTargetDay = currentDay,
		dayTransitionDesktopScale = 1,
		dayTransitionRunning = true,
		dayTransition = transition,
		dayTransitionValue = {},
		dayTransitionKicker = { TextColor3 = 0 },
		dayTransitionValueColor = 0,
		dayTransitionScale = {},
		dayTransitionValueScale = {},
		Enum = {
			EasingStyle = { Back = 1, Quad = 2 },
			EasingDirection = { Out = 1, In = 2 },
			PlaybackState = {
				Completed = 1,
			},
		},
		updateDayTransitionCopy = function(): () end,
		applyDayTransitionTransparency = function(): () end,
		cancelDayTransitionTweens = function(): () end,
		playDayTransitionTween = function(duration: number): number
			transitions += 1
			time += duration
			return 1
		end,
		playDayNumberTween = function(duration: number?): number
			time += duration or config.HUD.DAY_TRANSITION_TICK_SECONDS
			return 1
		end,
		localPlayer = {
			SetAttribute = function(_: any, key: string, value: number): ()
				attributes[key] = value
				if key == "doneAt" then
					completion = value
				end
			end,
		},
		OPENING_UI = {
			DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME = "doneAt",
			DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME = "revision",
			DAY_COUNTER_DELAY_SECONDS = 1,
		},
		updateOpeningPresentation = function(): () end,
		task = {
			wait = function(duration: number): ()
				waits += 1
				time += duration
			end,
			delay = function(duration: number, callback: () -> ()): ()
				table.insert(delays, { duration, callback })
			end,
		},
	}
	renderEnv.cancelDayTransition = function(): ()
		renderEnv.dayTransition.Visible = false
	end
	load(rendererSource .. "\nreturn runDayTransition", renderEnv)(previousDay, generation or 1)
	assert(not renderEnv.dayTransition.Visible, "announcement must finish hidden")
	return time,
		completion,
		transitions,
		{ env = renderEnv, attributes = attributes, shown = shown, waits = waits, delays = delays }
end
local finished = checkRenderer(0, 4.35, 2, 3, false)
assert(math.abs(finished - 4.35) < 0.00001, "ordinary animation must finish by its deadline")
finished = checkRenderer(4.1, 4.35, 2, 3, false)
assert(finished <= 4.350001, "late cinematic release must shorten entrance and ticks, not only hold")
local expired, _, expiredTweens = checkRenderer(6, 4.35, 2, 3, false)
assert(expired == 6 and expiredTweens == 0, "expired announcement must not replay over a raid")
finished = checkRenderer(4.9, 5.07, 2, 6, false)
assert(finished <= 5.070001, "late rescue bonus must skip elapsed count ticks")
local openingFinished, openingCompleted = checkRenderer(0, 0, 1, 1, true)
assert(
	math.abs(openingFinished - 4.11) < 0.00001 and openingCompleted == openingFinished,
	"Day1 must retain actual local completion"
)
print("PASS 17 day-before-raid, actual client animation and generator UI cases")
local disabledTime, disabledCompleted, disabledTweens, disabled = checkRenderer(8.25, 0, 1, 1, true, false)
assert(
	disabledTime == 8.25 and disabledCompleted == 8.25,
	"disabled Day1 must acknowledge the current local completion time immediately"
)
assert(
	disabled.attributes.revision == 1 and disabled.env.openingDayOneRunningRevision == 0,
	"disabled Day1 must acknowledge and clear its revision"
)
assert(
	not disabled.shown and disabledTweens == 0 and disabled.waits == 0,
	"disabled transition must never show or animate"
)
assert(#disabled.delays == 1 and disabled.delays[1][1] == 1, "disabled Day1 must retain the day-counter reveal delay")
local ordinaryTime, ordinaryCompleted, ordinaryTweens, ordinary = checkRenderer(2, 99, 2, 3, false, false)
assert(
	ordinaryTime == 2
		and ordinaryCompleted == nil
		and ordinaryTweens == 0
		and ordinary.waits == 0
		and not ordinary.shown,
	"disabled ordinary day must settle without opening completion writes"
)
assert(
	not ordinary.env.dayTransitionRunning
		and ordinary.env.dayTransitionDisplayedDay == 3
		and ordinary.env.dayTransitionTargetDay == 3,
	"disabled ordinary day must settle runtime state to the target day"
)
local rescueTime, _, rescueTweens, rescue = checkRenderer(4, 99, 3, 8, false, false)
assert(
	rescueTime == 4 and rescueTweens == 0 and rescue.env.dayTransitionDisplayedDay == 8 and not rescue.shown,
	"disabled rescue jumps must settle directly to the final day"
)
local _, staleCompleted, _, stale = checkRenderer(8, 0, 1, 1, true, false, 2)
assert(
	staleCompleted == nil and stale.attributes.revision == nil and #stale.delays == 0,
	"stale opening must not acknowledge a newer revision"
)
local _, cancelledCompleted, _, cancelledRenderer = checkRenderer(8, 0, 1, 1, true, false, 1, 0)
assert(
	cancelledCompleted == nil
		and cancelledRenderer.attributes.revision == nil
		and cancelledRenderer.env.dayTransitionGeneration == 1,
	"cancelled renderer must not acknowledge or reset the current transition"
)
print("PASS 9 disabled day-transition completion, invisibility and no-wait checks")
local blockerEnv = {
	HUDConfig = { LEGACY_ENABLED = { DAY_TRANSITION = false } },
	GameConfig = {
		FOUNDATION = {
			TUTORIAL = {
				CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME = "completionBusy",
				CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME = "noticeBusy",
			},
		},
		RUN = { CINEMATIC_ACTIVE_ATTRIBUTE_NAME = "cinematic" },
		HUD = { DAY_TRANSITION_ENDS_AT_ATTRIBUTE = "deadline" },
	},
	workspace = {
		GetAttribute = function(_: any, name: string): boolean | number
			return if name == "cinematic" then true else 0
		end,
		GetServerTimeNow = function(): number
			return 8
		end,
	},
	localPlayer = {
		GetAttribute = function(): boolean
			return true
		end,
	},
}
local blocks = load(blockerSource .. "\nreturn isFoundationPresentationBlockingDayTransition", blockerEnv)
assert(
	not blocks(),
	"disabled transition must not defer opening completion behind a cinematic or Foundation presentation"
)
blockerEnv.HUDConfig.LEGACY_ENABLED.DAY_TRANSITION = true
assert(blocks(), "enabled legacy transition must still respect the cinematic blocker")
print("PASS 2 disabled transition bypass and enabled blocker compatibility checks")

local panelConfig = {
	RUN_OPENING = {
		ATTRIBUTES = { PHASE = "phase", DAY_ONE_REVISION = "revision" },
		PHASES = { NORMAL_RUN = "NormalRun" },
	},
	GENERATOR = { VISUALS = { STARTUP_POWER_RESTORED_ATTRIBUTE_NAME = "powered" } },
	ONBOARDING_PRESENTATION = { DAY_COUNTER_DELAY_SECONDS = 1 },
}
local openingRules = load(openingRulesSource, {
	game = {
		GetService = function(): any
			return { Shared = { Config = { GameConfig = "Config" } } }
		end,
	},
	require = function(): any
		return panelConfig
	end,
})
local function checkDayPanel(phase: string?, day: number, now: number): any
	local attributes: { [string]: any } = { completedRevision = 1, completedAt = 10 }
	local delays: { number } = {}
	local env: any = {
		GameConfig = panelConfig,
		HUDConfig = { LEGACY_ENABLED = { DAY_PANEL = false } },
		RunOpeningPresentationRules = openingRules,
		workspace = {
			GetAttribute = function(_: any, name: string): any
				if name == "RunState" then
					return "Active"
				end
				if name == "phase" then
					return phase
				end
				if name == "revision" then
					return 1
				end
				return nil
			end,
			GetServerTimeNow = function(): number
				return now
			end,
		},
		localPlayer = {
			GetAttribute = function(_: any, name: string): any
				return attributes[name]
			end,
			SetAttribute = function(_: any, name: string, value: any): ()
				attributes[name] = value
			end,
		},
		generatorMarker = {
			GetAttribute = function(): boolean
				return true
			end,
		},
		getCurrentDay = function(): number
			return day
		end,
		dayPanel = { Visible = false, Position = 0 },
		dayPanelRevealed = false,
		dayPanelFade = { SetAlpha = function(_: number): () end },
		dayPanelRevealValue = { Value = 0 },
		dayTransitionRunning = false,
		applyDayPanelReveal = function(_: number): () end,
		isFoundationPresentationBlockingDayTransition = function(): boolean
			return false
		end,
		OPENING_UI = {
			DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME = "completedRevision",
			DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME = "completedAt",
			DAY_COUNTER_COMPLETED_REVISION_ATTRIBUTE_NAME = "counterRevision",
			DAY_COUNTER_DELAY_SECONDS = 1,
		},
		task = {
			delay = function(duration: number, _: () -> ()): ()
				table.insert(delays, duration)
			end,
		},
		TweenService = {
			Create = function(): never
				error("disabled day panel must not tween")
			end,
		},
	}
	load(openingSource .. "\nreturn updateOpeningPresentation", env)()
	return { env = env, attributes = attributes, delays = delays }
end
local fallbackPanel = checkDayPanel(nil, 1, 11)
assert(
	not fallbackPanel.env.dayPanel.Visible and fallbackPanel.env.dayPanelRevealed,
	"disabled day panel must stay hidden in the legacy startup fallback"
)
local earlyPanel = checkDayPanel("NormalRun", 1, 10.5)
assert(
	not earlyPanel.env.dayPanel.Visible
		and not earlyPanel.env.dayPanelRevealed
		and earlyPanel.attributes.counterRevision == nil,
	"disabled day panel must preserve the day-one delay before acknowledging its reveal"
)
assert(
	#earlyPanel.delays == 1 and earlyPanel.delays[1] == 0.5,
	"day-one panel reveal must reschedule the remaining delay"
)
local readyPanel = checkDayPanel("NormalRun", 1, 11)
assert(
	not readyPanel.env.dayPanel.Visible
		and readyPanel.env.dayPanelRevealed
		and readyPanel.attributes.counterRevision == 1,
	"disabled day panel must acknowledge an allowed day-one reveal without showing"
)
local laterPanel = checkDayPanel("NormalRun", 2, 10)
assert(
	not laterPanel.env.dayPanel.Visible
		and laterPanel.env.dayPanelRevealed
		and laterPanel.attributes.counterRevision == 1,
	"disabled day panel must acknowledge later days immediately without showing"
)
print("PASS 5 disabled legacy day-panel fallback, timing and completion checks")
