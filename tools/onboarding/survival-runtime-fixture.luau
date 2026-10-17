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
local run = {
	IsPlayerAliveInRun = function()
		return alive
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
local life = {
	IsAlive = function()
		return alive
	end,
}
loadSource(extracted.suffocation, { PlayerLifeSystem = life, RunState = run, GameConfig = GameConfig })
local last = {}
local maximumOxygen = 45
local oxygen = {
	GetMaxOxygen = function()
		return maximumOxygen
	end,
}
local update = loadSource(extracted.oxygen .. "\nreturn updatePlayer", {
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
expect(math.abs(pa.Oxygen - (beforeDrain - 1.6)) < 0.00001, "capacity-based refill changed outside drain")
local hits = 0
local damage = loadSource(extracted.projectile .. "\nreturn damageHitPlayer", {
	RunState = run,
	Packets = { CombatDamageFeedback = {
		sendTo = function()
			hits += 1
		end,
	} },
	Network = { CombatDamageKind = { Projectile = 1 } },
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
}
loadSource(extracted.day, denv)
expect(day.CompleteOpening() and day.CurrentDay == 1, "startup skipped day1")
expect(attrs.OpeningDayOneStartedAt == now and attrs.OpeningDayOneRevision == 1, "startup attrs not published")
expect(not day.CompleteOpening() and advanced == 0, "startup replayed or emitted an elapsed day")
local cadence = {}
loadSource(extracted.cadence, { RaidCadenceRules = cadence })
local n, raid = cadence.RecordDayAdvance(1, 2, 0, opening.NORMAL_START_DAY, 2, 100)
expect(n == 1 and not raid, "first normalday not counted")
n, raid = cadence.RecordDayAdvance(2, 3, n, opening.NORMAL_START_DAY, 2, 100)
expect(n == 2 and raid, "recurring raid missed second normalcycle")
print("Actual-source survival/damage/day fixture PASS", checks)

local closed, finalDeaths = 0, 0
local accepted, protected = true, true
local handled = {}
local deathPlayer = { SetAttribute = function() end }
local deathCharacter = { Parent = true }
local classState = {
	CloseKit = function()
		closed += 1
	end,
	ApplyHumanoid = function() end,
}
local death = loadSource(extracted.death .. "\nreturn handleDeath", {
	deathHandled = handled,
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
