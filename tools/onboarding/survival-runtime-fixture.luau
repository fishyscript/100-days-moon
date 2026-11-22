--!strict
local host = getfenv()
local checks = 0
local function expect(ok, message)
	assert(ok, message)
	checks += 1
end
local function loadSource(s, env)
	local fn = assert(loadstring(s))
	setfenv(fn, setmetatable(env or {}, { __index = host }))
	return fn()
end
local opening = loadSource(
	openingConfigSource,
	{ Vector3 = {
		new = function()
			return {}
		end,
	}, Color3 = {
		fromRGB = function()
			return {}
		end,
	} }
)
local oxygenConfig = loadSource(oxygenConfigSource)
local rules = loadSource(rulesSource)
local GameConfig = { RUN_OPENING = opening, OXYGEN = oxygenConfig }
local phase = "FirstContact"
local now = 100
local attrs = { OpeningVitalsRevealEndsAt = 100.65 }
local pa = { Oxygen = 20, OpeningOxygenSeeded = true }
local alive = true
local cinematic = false
local inside = false
local root = {
	Position = {},
	IsA = function(_, name)
		return name == "BasePart"
	end,
}
local humanoid = { Health = 100 }
function humanoid:TakeDamage(damage)
	self.Health -= damage
end
local character = {
	FindFirstChild = function()
		return root
	end,
	FindFirstChildOfClass = function()
		return humanoid
	end,
}
local p = { Character = character }
function p:GetAttribute(name)
	return pa[name]
end
function p:SetAttribute(name, value)
	pa[name] = value
end
local workspace = {
	GetServerTimeNow = function()
		return now
	end,
	GetAttribute = function(_, name)
		return if name == opening.ATTRIBUTES.PHASE then phase else attrs[name]
	end,
	SetAttribute = function(_, name, value)
		attrs[name] = value
	end,
}
local devGod = false
local run = {
	IsPlayerAliveInRun = function()
		return alive
	end,
	IsDevGodMode = function()
		return devGod
	end,
	IsParticipant = function()
		return true
	end,
	IsCinematicActive = function()
		return cinematic
	end,
	IsActive = function()
		return true
	end,
}
local env =
	{ GameConfig = GameConfig, RunState = run, RunOpeningRules = rules, workspace = workspace, cinematicActive = false }
loadSource(extracted.protection, env)
for _, name in { "Blackout", "CollectPickaxes", "FirstContact" } do
	phase = name
	expect(not run.CanPlayerTakeDamage(p), "damage protection missing in " .. name)
end
phase = "RestoreGenerator"
expect(run.CanPlayerTakeDamage(p), "refueling remained protected")
env.cinematicActive = true
expect(not run.CanPlayerTakeDamage(p), "cinematic allowed health damage")
env.cinematicActive = false
devGod = true
expect(not run.CanPlayerTakeDamage(p), "dev panel god mode allowed health damage")
devGod = false
local life = {
	IsAlive = function()
		return alive
	end,
}
loadSource(extracted.suffocation, {
	PlayerLifeSystem = life,
	RunState = run,
	GameConfig = GameConfig,
	AnalyticsConfig = { LAST_DAMAGE_CAUSE_ATTRIBUTE = "LastDamageCause" },
})
local last = {}
-- The run class's oxygen drain multiplier (the Pioneer's 0.85; 1 for other classes).
local oxygenModifier = 1
local maximumOxygen = 45
local oxygen = {
	GetMaxOxygen = function()
		return maximumOxygen
	end,
}
-- Air zones (docs/specs/beacon-oxygen-zone.md): the real AirZoneRules over a registry the cases fill.
local airZoneRules = loadSource(airZoneRulesSource)
local airZones = {}
local update = loadSource(extracted.oxygen .. "\nreturn updatePlayer", {
	AirZoneRules = airZoneRules,
	airZones = airZones,
	AIR_ZONE_ATTRIBUTE_NAME = oxygenConfig.AIR_ZONE_ATTRIBUTE_NAME,
	Workspace = workspace,
	GameConfig = GameConfig,
	REFUELING = opening.REFUELING,
	RunOpeningRules = rules,
	RunState = run,
	PlayerLifeSystem = life,
	lastUpdateAtByPlayer = last,
	areVitalsProtected = function()
		return rules.ShouldProtectVitals(phase)
	end,
	ShieldGenerator = {
		IsPositionInsideActiveShield = function()
			return inside
		end,
	},
	isActivelySprinting = function()
		return true
	end,
	TutorialProgressSystem = {
		IsTutorialActive = function()
			return true
		end,
	},
	ClassState = {
		GetModifier = function(_player, modifierId)
			return if modifierId == "oxygenDrainMultiplier" then oxygenModifier else 1
		end,
	},
	Oxygen = oxygen,
})
phase = "FirstContact"
update(p)
now = 100.5
update(p)
expect(pa.Oxygen == 20, "first contact drained O2")
phase = "RestoreGenerator"
now = 100.6
update(p)
expect(pa.Oxygen == 20, "status grace drained early")
now = 100.9
update(p)
expect(math.abs(pa.Oxygen - 19.75) < 0.00001, "partial status grace drain was inaccurate")
now = 110.9
update(p)
expect(math.abs(pa.Oxygen - 9.75) < 0.00001, "sprint/tutorial multiplier changed fixed refueling rate")
now = 120.65
update(p)
expect(pa.Oxygen == 0 and math.abs(humanoid.Health - 100) < 0.00001, "20s oxygen budget or zero crossing damage wrong")
now = 121.65
update(p)
expect(math.abs(humanoid.Health - 95) < 0.00001, "suffocation was not5HP/s")
phase = "FirstContact"
life.ApplyOxygenDamage(p, 5)
expect(math.abs(humanoid.Health - 95) < 0.00001, "direct suffocation call bypassed protection")
phase = "NormalRun"
inside = true
now = 122.65
update(p)
expect(pa.Oxygen > 0, "normal powered shield stopped oxygen regeneration")
for _, maximum in { 45, 90, 165, 300 } do
	maximumOxygen = maximum
	pa.Oxygen = 0
	for step = 1, 12 do
		now += 0.25
		update(p)
		if step == 6 then
			expect(math.abs(pa.Oxygen - maximum / 2) < 0.00001, "tank must be half full after 1.5 seconds")
		end
	end
	expect(math.abs(pa.Oxygen - maximum) < 0.00001, "every tank capacity must refill in three seconds")
	now += 0.25
	update(p)
	expect(pa.Oxygen == maximum, "refill exceeded tank capacity")
	pa.Oxygen = maximum / 2
	now += 1.5
	update(p)
	expect(math.abs(pa.Oxygen - maximum) < 0.00001, "half-empty tank must refill in 1.5 seconds")
end
inside = false
local beforeDrain = pa.Oxygen
now += 1
update(p)
-- Sprinting during the tutorial: base drain x the sprint multiplier (1 since 2026-11-21) x the tutorial
-- multiplier.
local expectedDrain = oxygenConfig.DRAIN_PER_SECOND
	* oxygenConfig.SPRINT_DRAIN_MULTIPLIER
	* oxygenConfig.TUTORIAL_DRAIN_MULTIPLIER
expect(math.abs(pa.Oxygen - (beforeDrain - expectedDrain)) < 0.00001, "capacity-based refill changed outside drain")
-- The class modifier scales normal drain (docs/specs/lobby-daily-rewards.md, the Pioneer).
local function drainedWith(modifier: number): number
	oxygenModifier = modifier
	pa.Oxygen = 30
	now += 1
	update(p)
	return 30 - pa.Oxygen
end
local defaultDrain = drainedWith(1)
local pioneerDrain = drainedWith(0.85)
expect(defaultDrain > 0, "outside drain stopped")
expect(math.abs(pioneerDrain - defaultDrain * 0.85) < 0.00001, "class oxygen modifier did not scale the drain")
oxygenModifier = 1
-- Air zones: a zone refills like the dome with the generator off, never adds to the dome, and the
-- opening's fixed drain still wins.
expect(pa.IsInsideAirZone == false, "outside every zone the air-zone flag is false")
root.Position = { X = 5, Y = 0, Z = 5 }
airZones["Beacon:test"] = {
	center = { X = 0, Y = 0, Z = 0 },
	radius = 30,
	heightTolerance = 20,
	refillSeconds = oxygenConfig.REFILL_SECONDS,
}
maximumOxygen = 45
pa.Oxygen = 0
inside = false
now += 1.5
update(p)
expect(pa.IsInsideAirZone == true, "inside a zone the air-zone flag is true")
expect(pa.IsInsideShield == false, "an air zone is not the dome")
expect(math.abs(pa.Oxygen - 22.5) < 0.00001, "a zone with the generator off refills half a tank in 1.5 s")
now += 1.5
update(p)
expect(pa.Oxygen == 45, "a zone refills a full tank in three seconds")
inside = true
pa.Oxygen = 0
now += 1.5
update(p)
expect(math.abs(pa.Oxygen - 22.5) < 0.00001, "the dome and a zone together refill at one rate, not double")
airZones["Beacon:test"].refillSeconds = 10
pa.Oxygen = 0
now += 1.5
update(p)
expect(math.abs(pa.Oxygen - 22.5) < 0.00001, "the faster of the dome and a slower zone wins")
inside = false
pa.Oxygen = 0
now += 1
update(p)
expect(math.abs(pa.Oxygen - 4.5) < 0.00001, "a slower zone refills at its own rate")
airZones["Beacon:test"].refillSeconds = oxygenConfig.REFILL_SECONDS
root.Position = { X = 40, Y = 0, Z = 0 }
pa.Oxygen = 30
now += 1
update(p)
expect(pa.IsInsideAirZone == false, "past the radius the air-zone flag is false")
expect(pa.Oxygen < 30, "past the radius the tank drains")
root.Position = { X = 5, Y = 0, Z = 5 }
phase = "RestoreGenerator"
pa.Oxygen = 30
now += 1
update(p)
expect(pa.Oxygen < 30, "the opening's fixed drain wins over a zone")
phase = "NormalRun"
now += 0.25
update(p)
expect(pa.IsInsideAirZone == true, "back in the zone after the opening case")
airZones["Beacon:test"] = nil
now += 0.25
update(p)
expect(pa.IsInsideAirZone == false, "a removed zone clears the flag where the zone was")
root.Position = {}
-- The registry: Oxygen.SetAirZone refuses a bad zone, replaces and removes; clearAirZones (every run
-- state change) empties it and resets each player's flag.
local warned = 0
local registryEnv = {
	AirZoneRules = loadSource(airZoneRulesSource, {
		typeof = function(value)
			return if type(value) == "table" and rawget(value, "isVector") then "Vector3" else host.typeof(value)
		end,
	}),
	airZones = airZones,
	AIR_ZONE_ATTRIBUTE_NAME = oxygenConfig.AIR_ZONE_ATTRIBUTE_NAME,
	Players = {
		GetPlayers = function()
			return { p }
		end,
	},
	Oxygen = {},
	warn = function()
		warned += 1
	end,
}
local setAirZone = loadSource(extracted.airZoneSet .. "\nreturn Oxygen.SetAirZone", registryEnv)
local clearAirZones = loadSource(extracted.airZoneClear .. "\nreturn clearAirZones", registryEnv)
local function zoneAt(refillSeconds)
	return {
		center = { X = 0, Y = 0, Z = 0, isVector = true },
		radius = 30,
		heightTolerance = 20,
		refillSeconds = refillSeconds,
	}
end
expect(setAirZone("Beacon:a", zoneAt(3)) == true and airZones["Beacon:a"] ~= nil, "a valid zone is registered")
expect(table.isfrozen(airZones["Beacon:a"]), "a registered zone is a frozen copy")
expect(setAirZone("Beacon:b", zoneAt(0 / 0)) == false and airZones["Beacon:b"] == nil, "a NaN refill time is refused")
expect(warned == 1, "a refused zone warns")
expect(
	setAirZone("Beacon:a", zoneAt(5)) == true and airZones["Beacon:a"].refillSeconds == 5,
	"a zone is replaced by id"
)
expect(setAirZone("Beacon:a", nil) == true and airZones["Beacon:a"] == nil, "nil removes a zone")
setAirZone("Beacon:a", zoneAt(3))
setAirZone("Beacon:c", zoneAt(3))
pa.IsInsideAirZone = true
clearAirZones()
expect(next(airZones) == nil, "a run state change clears every zone")
expect(pa.IsInsideAirZone == false, "a run state change resets the flag")
local hits = 0
local damage = loadSource(extracted.projectile .. "\nreturn damageHitPlayer", {
	RunState = run,
	Packets = { CombatDamageFeedback = {
		sendTo = function()
			hits += 1
		end,
	} },
	Network = { CombatDamageKind = { Projectile = 1 } },
	AnalyticsConfig = { LAST_DAMAGE_CAUSE_ATTRIBUTE = "LastDamageCause" },
})
phase = "FirstContact"
local hp = humanoid.Health
damage(p, 20, {})
expect(humanoid.Health == hp and hits == 0, "projectile bypassed protection")
phase = "RestoreGenerator"
damage(p, 20, {})
expect(humanoid.Health == hp - 20 and hits == 1, "projectile damage did not resume")
local day = { CurrentDay = 1 }
local advanced = 0
local openingCompletions = 0
local denv = {
	DayCycle = day,
	RunState = run,
	normalDayStartedAtClock = nil,
	dayOneRevision = 0,
	GameConfig = GameConfig,
	workspace = workspace,
	getDayLength = function()
		return 180
	end,
	publish = function() end,
	dayAdvanced = {
		Fire = function()
			advanced += 1
		end,
	},
	-- Day 1's start is announced on its own signal (the raid warning listens), not as a day change.
	openingCompleted = {
		Fire = function()
			openingCompletions += 1
		end,
	},
}
loadSource(extracted.day, denv)
expect(day.CompleteOpening() and day.CurrentDay == 1, "startup skipped day1")
expect(attrs.OpeningDayOneStartedAt == now and attrs.OpeningDayOneRevision == 1, "startup attrs not published")
expect(not day.CompleteOpening() and advanced == 0, "startup replayed or emitted an elapsed day")
expect(openingCompletions == 1, "startup announces Day 1 once")
local cadence = {}
-- Raids are on fixed days (RaidScheduleRules, 2026-11-21); a one-day schedule keeps this check small.
local raidSchedule = loadSource(raidScheduleSource)
loadSource(extracted.cadence, { RaidCadenceRules = cadence, RaidScheduleRules = raidSchedule })
local fixedDays = { FIXED_DAYS = { 3 }, REPEAT_AFTER_DAY = 100, REPEAT_EVERY_DAYS = 5 }
local n, raid, raidedThrough = cadence.RecordDayAdvance(1, 2, 0, 0, opening.NORMAL_START_DAY, fixedDays, 100)
expect(n == 1 and not raid, "first normalday not counted")
n, raid, raidedThrough = cadence.RecordDayAdvance(2, 3, n, raidedThrough, opening.NORMAL_START_DAY, fixedDays, 100)
expect(n == 2 and raid and raidedThrough == 3, "recurring raid missed its fixed day")
print("Actual-source survival/damage/day fixture PASS", checks)

local closed, finalDeaths = 0, 0
local accepted, protected = true, true
local handled = {}
local deathPlayer = { SetAttribute = function() end, GetAttribute = function() end }
local deathCharacter = { Parent = true }
local classState = {
	CloseKit = function()
		closed += 1
	end,
	ApplyHumanoid = function() end,
}
local death = loadSource(extracted.death .. "\nreturn handleDeath", {
	deathHandled = handled,
	AnalyticsConfig = { LAST_DAMAGE_CAUSE_ATTRIBUTE = "LastDamageCause" },
	died = { Fire = function() end },
	ClassState = classState,
	RunOpeningSystem = {
		IsVitalsProtected = function()
			return protected
		end,
		TryBeginRecovery = function()
			return accepted
		end,
	},
	OnboardingAnalyticsSystem = { RecordDeath = function() end },
	SackSystem = { SpillContents = function() end },
	getDropPosition = function()
		return {}
	end,
	RunState = {
		ReportDeath = function()
			finalDeaths += 1
		end,
	},
	playDeathAnimation = function()
		return false
	end,
	RagdollUtility = { Apply = function() end },
	task = { delay = function() end },
	getRecoveryDelaySeconds = function()
		return 1
	end,
})
death(deathPlayer, deathCharacter)
expect(closed == 0 and finalDeaths == 0, "protected replacement consumed pending class kit")
handled[deathPlayer] = nil
protected = false
death(deathPlayer, deathCharacter)
expect(closed == 0 and finalDeaths == 0, "accepted refueling recovery consumed pending class kit")
handled[deathPlayer] = nil
accepted = false
death(deathPlayer, deathCharacter)
expect(closed == 1 and finalDeaths == 1, "final elimination did not close pending class kit")
local callback
local healthHumanoid = { Health = 100, HealthChanged = {
	Connect = function(_, cb)
		callback = cb
		return {}
	end,
} }
local track = loadSource(
	extracted.classHealth .. "\nreturn trackHealth",
	{ healthByPlayer = {}, cleanupHealth = function() end, ClassState = classState }
)
track(deathPlayer, healthHumanoid, 0)
callback(0)
expect(closed == 1, "class health observer bypassed authoritative recovery decision")
print("Actual-source recovery/class-kit fixture PASS", 4)

local removedCalls = 0
local connectedPlayers = {}
local removedPlayer = { Parent = connectedPlayers, Character = deathCharacter }
local departures = {}
local missing = loadSource(extracted.missing .. "\nreturn handleMissingCharacter", {
	task = {
		defer = function(cb)
			cb()
		end,
	},
	departingPlayers = departures,
	Players = connectedPlayers,
	RunState = {
		IsPlayerAliveInRun = function()
			return true
		end,
	},
	handleDeath = function()
		removedCalls += 1
	end,
})
missing(removedPlayer, deathCharacter)
expect(removedCalls == 1, "root/character removal bypassed protected replacement path")
removedPlayer.Character = {}
missing(removedPlayer, deathCharacter)
expect(removedCalls == 1, "normal character replacement caused duplicate respawn")
removedPlayer.Character = nil
departures[removedPlayer] = true
missing(removedPlayer, deathCharacter)
expect(removedCalls == 1, "departure accidentally scheduled recovery")
print("Actual-source character removal checks PASS", 3)

type HintAttributes = { [string]: any }
type HintSample = (boolean?) -> ()

local hintPresentation = {}
loadSource(
	extracted.normalizeOpeningPhase .. "\n" .. extracted.operationalHud,
	{ RunOpeningPresentationRules = hintPresentation, PHASES = opening.PHASES }
)
local function newOxygenHintFixture(
	initialOxygen: number?,
	initialTier: number?
): (HintAttributes, HintAttributes, HintSample)
	local hintAttrs: HintAttributes = {
		Oxygen = initialOxygen,
		MaxOxygen = 45,
		OxygenCapacityTier = initialTier,
		RunParticipant = true,
		IsAlive = true,
		ActiveRunId = "run-a",
		HotbarSlot2ItemType = "LunarBraceletT1",
	}
	local worldAttrs: HintAttributes = {
		RunState = "Active",
		[opening.ATTRIBUTES.PHASE] = opening.PHASES.NORMAL_RUN,
	}
	local hintPlayer = {}
	function hintPlayer:GetAttribute(name: string): any
		return hintAttrs[name]
	end
	function hintPlayer:SetAttribute(name: string, value: any): ()
		hintAttrs[name] = value
	end
	local hintEnv = {
		GameConfig = GameConfig,
		HUDNotificationSources = {
			OxygenHint = function(hasBracelet: boolean): boolean
				return hasBracelet
			end,
			Publish = function(hasBracelet: boolean): ()
				hintAttrs.NotificationCount = (hintAttrs.NotificationCount or 0) + 1
				hintAttrs.NotificationHasBracelet = hasBracelet
			end,
		},
		OXYGEN_UPGRADE_HINT_CONFIG = oxygenConfig.UPGRADE_HINT,
		OXYGEN_TIER_ATTRIBUTE_NAME = "OxygenCapacityTier",
		STORAGE_ITEM_ATTRIBUTE_NAME = "HotbarSlot2ItemType",
		localPlayer = hintPlayer,
		game = { JobId = "fixture-job" },
		workspace = {
			GetAttribute = function(_self: any, name: string): any
				return worldAttrs[name]
			end,
		},
		UpgradeCatalog = {
			IsStorageItem = function(itemType: string): boolean
				return itemType == "LunarBraceletT1" or itemType == "LunarBraceletT2"
			end,
		},
		RunOpeningPresentationRules = hintPresentation,
		updateOxygenMeter = function(_value: number, _maximum: number, _recovering: boolean, _animate: boolean): () end,
		shouldAnimateMeters = function(): boolean
			return false
		end,
		numberAttribute = function(name: string, fallback: number): number
			local value = hintAttrs[name]
			return if type(value) == "number" then value else fallback
		end,
		oxygenCaption = {},
		oxygenMeter = { leftFill = {}, rightFill = {} },
		oxygenIcon = {},
		oxygenTrack = {},
		LUNAR_STYLE = {},
		Color3 = {
			new = function(_red: number, _green: number, _blue: number): HintAttributes
				return {}
			end,
		},
		OXYGEN_WARNING_CONFIG = {},
		updateOxygenPulse = function(_deltaTime: number): () end,
		setOxygenWarningSoundPlaying = function(_playing: boolean): () end,
	}
	hintEnv.GameConfig =
		{ OXYGEN = oxygenConfig, RUN_OPENING = opening, RUN = { CINEMATIC_ACTIVE_ATTRIBUTE_NAME = "CinematicActive" } }
	local sample = loadSource(extracted.oxygenHint .. "\n" .. extracted.oxygenHud .. "\nreturn updateOxygen", hintEnv)
	return hintAttrs, worldAttrs, sample
end

local hintConfig = oxygenConfig.UPGRADE_HINT
local function hintRevision(hintAttrs: HintAttributes): number
	return hintAttrs[hintConfig.REVISION_ATTRIBUTE_NAME] or 0
end
local base = oxygenConfig.MAX
local boundary = base * oxygenConfig.LOW_WARNING_RATIO
local hintAttrs, hintWorld, sampleHint = newOxygenHintFixture(base, 0)
sampleHint(false)
hintAttrs.Oxygen = boundary
sampleHint()
expect(hintRevision(hintAttrs) == 0, "oxygen hint fired at threshold instead of below")
expect(hintAttrs.NotificationCount == nil, "replacement hint fired at threshold instead of below")
hintAttrs.Oxygen = boundary - 1
sampleHint()
expect(hintRevision(hintAttrs) == 1, "first real low oxygen crossing did not publish discovery hint")
expect(
	hintAttrs.NotificationCount == 1 and hintAttrs.NotificationHasBracelet == true,
	"low oxygen crossing did not publish the owned-bracelet replacement hint"
)
expect(
	hintAttrs[hintConfig.TEXT_ATTRIBUTE_NAME] == hintConfig.UPGRADE_TEXT,
	"owned bracelet received wrong oxygen hint"
)
hintAttrs.Oxygen = base
sampleHint()
hintAttrs.Oxygen = boundary - 1
sampleHint()
expect(hintRevision(hintAttrs) == 1, "refill and redrop duplicated oxygen hint")
expect(hintAttrs.NotificationCount == 1, "refill and redrop duplicated replacement oxygen hint")
hintAttrs.IsAlive = false
sampleHint()
hintAttrs.Oxygen = base
hintAttrs.IsAlive = true
sampleHint(false)
hintAttrs.Oxygen = boundary - 1
sampleHint()
expect(hintRevision(hintAttrs) == 1, "respawn or recovery reset shown oxygen hint")
hintAttrs.ActiveRunId = "run-b"
sampleHint()
expect(hintRevision(hintAttrs) == 1, "run identity update emitted initial low snapshot")
hintAttrs.Oxygen = base
sampleHint()
hintAttrs.Oxygen = boundary - 1
sampleHint()
expect(hintRevision(hintAttrs) == 2, "new run failed to rearm oxygen hint")
expect(hintAttrs.NotificationCount == 2, "new run failed to rearm replacement oxygen hint")

for _, storageItem in { "", "Pickaxe", "LunarBraceletT2" } do
	local a, _, sample = newOxygenHintFixture(base, 0)
	a.HotbarSlot2ItemType = storageItem
	sample(false)
	a.Oxygen = boundary - 1
	sample()
	expect(
		a[hintConfig.TEXT_ATTRIBUTE_NAME]
			== (if storageItem == "LunarBraceletT2" then hintConfig.UPGRADE_TEXT else hintConfig.BRACELET_FIRST_TEXT),
		"bracelet prerequisite hint variant incorrect"
	)
	expect(
		a.NotificationCount == 1 and a.NotificationHasBracelet == (storageItem == "LunarBraceletT2"),
		"replacement oxygen hint used the wrong bracelet prerequisite"
	)
end
for _, tier in { 1, 2, -1, 0.5, math.huge } do
	local a, _, sample = newOxygenHintFixture(base, tier)
	sample(false)
	a.Oxygen = boundary - 1
	sample()
	expect(hintRevision(a) == 0, "nonzero or invalid oxygen tier showed upgrade hint")
end
for _, initial in { boundary - 1, 0 } do
	local a, _, sample = newOxygenHintFixture(initial, 0)
	sample(false)
	a.Oxygen = math.max(0, initial - 1)
	sample()
	expect(hintRevision(a) == 0, "initial or restored low snapshot showed oxygen hint")
end
for _, blockedAttribute in { "IsAlive", "RunParticipant" } do
	local a, _, sample = newOxygenHintFixture(base, 0)
	sample(false)
	a[blockedAttribute] = false
	a.Oxygen = boundary - 1
	sample()
	a[blockedAttribute] = true
	sample()
	expect(hintRevision(a) == 0, "inactive participant crossing replayed on becoming eligible")
end
local a, w, sample = newOxygenHintFixture(base, 0)
sample(false)
w.RunState = "Waiting"
a.Oxygen = boundary - 1
sample()
w.RunState = "Active"
sample()
expect(hintRevision(a) == 0, "waiting snapshot triggered oxygen hint on activation")
a.Oxygen = base
sample()
a.MaxOxygen = base * 10
sample()
expect(hintRevision(a) == 0, "capacity increase counted as actual oxygen drop")
for _, blocked in { "CinematicActive", "OpeningPhase" } do
	local b, world, sample = newOxygenHintFixture(base, 0)
	sample(false)
	if blocked == "OpeningPhase" then
		world[opening.ATTRIBUTES.PHASE] = opening.PHASES.FIRST_CONTACT
	else
		world[blocked] = true
	end
	b.Oxygen = boundary - 1
	sample()
	world.CinematicActive = false
	world[opening.ATTRIBUTES.PHASE] = opening.PHASES.NORMAL_RUN
	sample()
	expect(hintRevision(b) == 0, "hidden opening/cinematic crossing replayed after eligibility")
end
for _, missingAttribute in { "Oxygen", "MaxOxygen", "OxygenCapacityTier" } do
	local b, _, sample = newOxygenHintFixture(base, 0)
	b[missingAttribute] = nil
	sample(false)
	b.Oxygen = boundary - 1
	b.MaxOxygen = base
	b.OxygenCapacityTier = 0
	sample()
	expect(hintRevision(b) == 0, "unready attributes created fake initial threshold crossing")
end
local b, _, sample = newOxygenHintFixture(base, 0)
b[hintConfig.SHOWN_RUN_ATTRIBUTE_NAME] = "run-a"
b[hintConfig.REVISION_ATTRIBUTE_NAME] = 1
sample(false)
b.Oxygen = boundary - 1
sample()
expect(hintRevision(b) == 1, "controller recreation ignored existing per-run shown marker")
local b, _, sample = newOxygenHintFixture(base, 0)
b.ActiveRunId = nil
sample(false)
b.Oxygen = boundary - 1
sample()
expect(
	hintRevision(b) == 1 and b[hintConfig.SHOWN_RUN_ATTRIBUTE_NAME] == "fixture-job",
	"Studio session fallback did not track run"
)
local b, _, sample = newOxygenHintFixture(boundary - 1, 0)
b.RejoiningRun = true
sample(false)
b.Oxygen = base
sample()
b.Oxygen = boundary - 1
sample()
expect(hintRevision(b) == 1, "legacy rejoin failed to allow a later genuine oxygen crossing")
print("Actual-source oxygen discovery hint fixture PASS", checks - 44)
