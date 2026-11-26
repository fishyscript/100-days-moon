--!strict
-- Bundled with repository sources by run-recovery-tests.mjs. Only engine
-- dependencies are doubled; every scenario runs the real system's Init().
local host = getfenv()
local function ref(name)
	return setmetatable({
		Name = name,
		WaitForChild = function(_, child)
			return ref(child)
		end,
	}, {
		__index = function(_, child)
			return ref(child)
		end,
	})
end
local function instance(className, name)
	local attributes, children = {}, {}
	return {
		Name = name or className,
		ClassName = className,
		children = children,
		attributes = attributes,
		IsA = function(_, class)
			return class == className
		end,
		GetFullName = function(self)
			return self.Name
		end,
		SetAttribute = function(_, key, value)
			attributes[key] = value
		end,
		GetAttribute = function(_, key)
			return attributes[key]
		end,
		GetChildren = function()
			return children
		end,
		FindFirstChild = function(_, key)
			return children[key]
		end,
		GetAttributeChangedSignal = function()
			return { Connect = function() end }
		end,
		Destroy = function(self)
			self.destroyed = true
		end,
		Event = {
			Connect = function()
				return { Disconnect = function() end }
			end,
		},
		Fire = function() end,
	}
end
local function loadSource(name, environment)
	local chunk = assert(loadstring(sources[name], name))
	setfenv(chunk, setmetatable(environment, { __index = host }))
	return chunk()
end
local seedUtil = loadSource("SeedUtil", {})
local constructor = {
	new = function(x, y, z)
		return { X = x, Y = y, Z = z }
	end,
}
local configuredMap = loadSource("MapGenerationConfig", {
	script = ref("MapGenerationConfig"),
	require = function()
		return {}
	end,
	Vector3 = constructor,
	Vector2 = constructor,
	Color3 = { new = constructor.new, fromRGB = constructor.new },
	Enum = ref("Enum"),
})
local checks = 0
local function expect(condition, message)
	checks += 1
	assert(condition, message)
end
local function fixture(options)
	options = options or {}
	local map = table.clone(configuredMap)
	map.RECOVERY = table.clone(configuredMap.RECOVERY)
	map.RECOVERY.FALLBACK_SEEDS = options.fallbackSeeds or configuredMap.RECOVERY.FALLBACK_SEEDS
	map.RESOURCES = { ALLOCATION = { MAX_PARTY_SIZE = 6 } }
	map.DECOR = { FAMILY_ORDER = {}, BUDGETS = { HARD_MAXIMUM_PARTS = 100, TARGET_MAXIMUM_PARTS = 100 } }
	local gameMap = instance("Folder", "GameMap")
	gameMap:SetAttribute(map.SEED_OVERRIDE_ATTRIBUTE, options.seed or 999)
	local workspace = instance("Workspace")
	workspace.children.GameMap = gameMap
	local storage = instance("ServerStorage")
	local calls, attemptedSeeds, warnings = {}, {}, {}
	local terrainDirty, campMoved, runtimePresent = false, false, false
	local groundPresent = false
	local groundSessionOpen = false
	local baseCacheOpen, baseCacheOpened, wroteWithCacheOpen = false, false, false
	local failed = false
	local function visit(stage)
		table.insert(calls, stage)
		if options.failStage == stage and (options.failAlways or not failed) then
			failed = true
			error("injected " .. stage, 0)
		end
	end
	local sampler = {
		GetSurfaceHeight = function()
			return 10
		end,
		GetSurfaceNormal = function()
			return {}
		end,
	}
	local stats = { chunkCount = 1, heightCalculationSeconds = 0, terrainWriteSeconds = 0, slowestChunkSeconds = 0 }
	local registry = { assetsByPOIId = {} }
	local report = {
		surfaceDecorOmissionsWithinTarget = true,
		decorationFamiliesWithinTarget = true,
		decorationWithinTarget = true,
		terrainStampFamiliesWithinTarget = true,
		rockAssemblyTypesWithinTarget = true,
		sightlineFormationWithinTarget = true,
		decorationLevelsWithinTarget = true,
	}
	local modules = {
		GameConfig = { MAP_GENERATION = map, GENERATOR = { LEVELS = { {}, {}, {}, {}, {} } } },
		SeedUtil = seedUtil,
		MapGenerationTypes = {},
		WorldGeometry = {
			GetRevealRadius = function()
				return 128
			end,
		},
		RunSessionSystem = {
			WaitForExpectedParticipantUserIds = function()
				visit("PartyResolution")
				return { 1, 2 }, true
			end,
		},
		MapGenerationValidator = {
			ValidateConfig = function()
				visit("ConfigValidation")
			end,
			ResolveWorld = function()
				return { center = { X = 0, Y = 0 }, raidDirections = {}, raidMarkers = {} }
			end,
			ValidateSampler = function()
				visit("ManifestValidation")
				return report
			end,
		},
		POIAssetRegistry = {
			Build = function()
				visit("Assets")
				return registry
			end,
		},
		POIContentValidator = { ValidateRegistry = function() end, ValidateManifest = function() end },
		DecorAssetRegistry = {
			BuildForFamilies = function()
				return {}
			end,
		},
		RockAssetRegistry = {
			Build = function()
				return {}
			end,
		},
		ImportedRockPublisher = {
			PreflightBudget = function()
				visit("RockBudgetPreflight")
			end,
		},
		MapManifestBuilder = {
			Build = function(request)
				expect(not terrainDirty and not campMoved and not runtimePresent, "retry inherited partial world")
				expect(
					gameMap:GetAttribute(map.ATTRIBUTES.LEVEL_READY_PREFIX .. "1") == false,
					"attempt prematurely ready"
				)
				table.insert(attemptedSeeds, request.worldSeed)
				visit("ManifestComputation")
				request.computationCheckpoint()
				return {
					worldSeed = request.worldSeed,
					center = { X = 0, Y = 0 },
					digest = tostring(request.worldSeed),
					partySize = request.partySize,
					generationVersion = map.GENERATION_VERSION,
					assetSetVersion = map.ASSET_SET_VERSION,
					decorationClusters = {},
					caves = {},
					raidRoutes = {},
					pois = {},
				}
			end,
		},
		-- options.flatGround runs the flat part ground path (GROUND_MODE "FlatParts").
		FlatGroundRules = {},
		FlatGroundWriter = {
			Clear = function()
				groundPresent = false
			end,
			Build = function()
				expect(not groundPresent, "flat ground built over an earlier attempt's ground")
				groundPresent = true
				visit("FlatGround")
				return {
					seconds = 0,
					totalPartCount = 1,
					plateCount = 1,
					fillCount = 0,
					backstopCount = 1,
					edgeRingCount = 0,
					caveShellCount = 0,
					cavePartCount = 0,
				}
			end,
		},
		TerrainHeightmap = {
			new = function()
				return sampler
			end,
			BeginGroundModeSession = function()
				groundSessionOpen = true
				return if options.flatGround == true then "FlatParts" else "Terrain"
			end,
			EndGroundModeSession = function()
				groundSessionOpen = false
			end,
			BeginBaseCache = function()
				baseCacheOpen, baseCacheOpened = true, true
			end,
			EndBaseCache = function()
				baseCacheOpen = false
			end,
		},
		SubsurfaceCarver = {
			ValidateLevel = function()
				visit("CavePreflight")
			end,
			CarveLevel = function()
				visit("CaveCarving")
				return { totalSeconds = 0 }
			end,
		},
		CentralCampGrounding = {
			Prepare = function()
				visit("CampPreparation")
				return {
					Apply = function()
						campMoved = true
						visit("CampApply")
					end,
					Rollback = function()
						visit("CampRollback")
						campMoved = false
					end,
					Finalize = function()
						visit("CampFinalize")
					end,
				}
			end,
		},
		POIRuntimePublisher = {
			Prepare = function()
				visit("POIPreparation")
				return { root = instance("Folder") }
			end,
			Commit = function()
				runtimePresent = true
				return {
					AlignRaidMarkers = function()
						visit("RaidAlignment")
					end,
					Finalize = function()
						visit("POIFinalize")
					end,
					Rollback = function()
						visit("POIRollback")
						runtimePresent = false
					end,
				}
			end,
			CleanupOwnedRuntime = function()
				visit("RuntimeCleanup")
				if options.cleanupFails then
					error("injected cleanup failure", 0)
				end
				runtimePresent = false
			end,
		},
		TerrainWriter = {
			CreatePlan = function()
				return { region = {} }
			end,
			CaptureMaterialPalette = function()
				return {}
			end,
			ApplyMaterialPalette = function() end,
			RestoreMaterialPalette = function()
				visit("PaletteRollback")
			end,
			ClearOwnedRegion = function()
				visit("TerrainClear")
				terrainDirty = false
			end,
			WritePlayable = function()
				-- Recorded, not asserted: an error here would only fail the attempt inside Init.
				wroteWithCacheOpen = wroteWithCacheOpen or baseCacheOpen
				terrainDirty = true
				visit("TerrainWriting")
				return stats
			end,
		},
		WorldDiagnosticsPublisher = {
			Cleanup = function() end,
			Publish = function()
				visit("Diagnostics")
				return { seconds = 0 }
			end,
		},
		WorldDecorationPublisher = {},
	}
	local system = loadSource("MapGenerationSystem", {
		script = ref("MapGenerationSystem"),
		require = function(module)
			return assert(modules[module.Name], module.Name)
		end,
		game = {
			GetService = function(_, name)
				if name == "Workspace" then
					return workspace
				end
				if name == "ServerStorage" then
					return storage
				end
				if name == "RunService" then
					return {
						IsStudio = function()
							return true
						end,
					}
				end
				return ref(name)
			end,
		},
		Instance = { new = instance },
		Random = {
			new = function(seed)
				expect(seed == nil, "fallback shuffle must use fresh server randomness, not the requested seed")
				return {
					NextInteger = function(_, minimum, maximum)
						return if options.shuffleDraw then options.shuffleDraw(minimum, maximum) else maximum
					end,
				}
			end,
		},
		task = { wait = function() end },
		warn = function(message)
			table.insert(warnings, message)
		end,
		print = function() end,
	})
	local ok, failure = pcall(system.Init)
	-- The shared base-terrain cache spans manifest computation and validation; every attempt,
	-- failed or not, must close it so terrain writing and later queries never use it.
	expect(not baseCacheOpen, "the base-terrain cache was left open after Init")
	expect(not groundSessionOpen, "the ground-mode session was left open after Init")
	expect(not wroteWithCacheOpen, "terrain writing ran with the base-terrain cache open")
	return {
		baseCacheOpened = baseCacheOpened,
		ok = ok,
		failure = failure,
		system = system,
		map = gameMap,
		config = map,
		seeds = attemptedSeeds,
		calls = calls,
		warnings = warnings,
		terrainDirty = terrainDirty,
		groundPresent = groundPresent,
		campMoved = campMoved,
		runtimePresent = runtimePresent,
	}
end

local healthy = fixture()
expect(healthy.ok, "healthy baseline failed: " .. tostring(healthy.failure))
expect(healthy.baseCacheOpened, "the healthy attempt opened the base-terrain cache")
expect(#healthy.seeds == 1 and healthy.system.GetWorldSeed() == 999, "healthy startup changed seed")

for _, stage in
	{
		"ManifestComputation",
		"ManifestValidation",
		"RockBudgetPreflight",
		"CavePreflight",
		"POIPreparation",
		"CampApply",
		"TerrainWriting",
		"RaidAlignment",
		"CaveCarving",
		"Diagnostics",
	}
do
	local result = fixture({ failStage = stage })
	expect(result.ok, "startup did not recover from " .. stage .. ": " .. tostring(result.failure))
	expect(#result.seeds == 2 and result.seeds[2] == 104729, "wrong fallback after " .. stage)
	expect(result.system.GetManifest().worldSeed == 104729, "manifest from failed attempt retained")
	expect(result.system.GetManifest().partySize == 2, "retry lost authoritative party size")
	expect(result.map:GetAttribute("WorldGenerationAttempt") == 2, "attempt count missing")
	expect(result.map:GetAttribute("WorldGenerationFallbackUsed") == true, "fallback not observable")
	expect(
		result.map:GetAttribute(result.config.ATTRIBUTES.STATE) ~= result.config.STATES.FAILED,
		"recovered world marked failed"
	)
	expect(not result.system.IsLevelReady(1), "Init bypassed gameplay publisher readiness")
	expect(
		#result.warnings > 0 and string.find(result.warnings[1], "injected", 1, true) ~= nil,
		"failure diagnostics lost"
	)
	local snapshot = result.system.GetGenerationReport()
	expect(snapshot.requestedSeed == 999 and #snapshot.attempts == 2, "attempt history missing from report")
	expect(not snapshot.attempts[1].succeeded and snapshot.attempts[2].succeeded, "attempt outcomes lost")
	expect(table.isfrozen(snapshot.attempts) and table.isfrozen(snapshot.attempts[1]), "attempt history is mutable")
end

local exhausted = fixture({ failStage = "ManifestComputation", failAlways = true })
expect(not exhausted.ok and #exhausted.seeds == 4, "fallbacks are not bounded to original plus configured seeds")
expect(
	exhausted.map:GetAttribute(exhausted.config.ATTRIBUTES.STATE) == exhausted.config.STATES.FAILED,
	"exhaustion not failed"
)
expect(exhausted.system.GetManifest() == nil and not exhausted.system.IsLevelReady(1), "exhausted world exposed")
expect(string.find(tostring(exhausted.failure), "injected", 1, true) ~= nil, "original reason lost")

local duplicates = fixture({
	seed = 104729,
	fallbackSeeds = { 104729, 104729 + 2147483647, 8675309, 8675309 },
	failStage = "ManifestComputation",
	failAlways = true,
})
expect(#duplicates.seeds == 2 and duplicates.seeds[2] == 8675309, "duplicate normalized seeds retried")

local pool = configuredMap.RECOVERY.FALLBACK_SEEDS
local poolBefore = table.concat(pool, ",")
local uniquePool = {}
for _, seed in pool do
	local normalized = seedUtil.NormalizeSeed(seed)
	expect(not uniquePool[normalized], "configured fallback pool contains duplicates")
	uniquePool[normalized] = true
end
expect(#pool >= 8, "fallback pool was not expanded")
expect(configuredMap.RECOVERY.MAX_FALLBACK_ATTEMPTS == 3, "larger pool must retain the three-retry budget")
for candidateIndex = 1, #pool do
	local result = fixture({
		failStage = "ManifestComputation",
		failAlways = true,
		-- A valid Fisher-Yates draw sequence that brings this candidate to front.
		shuffleDraw = function(_, maximum)
			return if maximum == candidateIndex then 1 else maximum
		end,
	})
	expect(#result.seeds == 4 and result.seeds[1] == 999, "shuffle changed primary seed or retry limit")
	expect(result.seeds[2] == pool[candidateIndex], "configured fallback cannot be selected first")
	local attempted = { [999] = true }
	for index = 2, #result.seeds do
		local seed = result.seeds[index]
		expect(uniquePool[seed] and not attempted[seed], "shuffle retried a seed or used one outside the pool")
		attempted[seed] = true
	end
end
expect(table.concat(pool, ",") == poolBefore, "shuffle mutated shared configuration")
local onlyPrimary = fixture({
	seed = 104729,
	fallbackSeeds = { 104729, 104729 + 2147483647 },
	failStage = "ManifestComputation",
	failAlways = true,
})
expect(not onlyPrimary.ok and #onlyPrimary.seeds == 1, "empty eligible pool must stop after the primary seed")

for _, stage in { "ConfigValidation", "Assets", "PartyResolution" } do
	local result = fixture({ failStage = stage })
	expect(not result.ok and #result.seeds == 0, "seed-independent failure retried: " .. stage)
	local count = 0
	for _, call in result.calls do
		if call == stage then
			count += 1
		end
	end
	expect(count == 1, "shared failure repeated: " .. stage)
end

local unsafe = fixture({ failStage = "TerrainWriting", cleanupFails = true })
expect(not unsafe.ok and #unsafe.seeds == 1, "retried after cleanup failed")
expect(string.find(tostring(unsafe.failure), "cleanup failure", 1, true) ~= nil, "cleanup error missing")

local finalized = fixture({ failStage = "CampFinalize" })
expect(not finalized.ok and #finalized.seeds == 1, "retried after irreversible transaction finalization")
local invalidCamp = fixture({ failStage = "CampPreparation" })
expect(not invalidCamp.ok and #invalidCamp.seeds == 1, "retried invalid authored camp with another seed")

local postWriteFailure = fixture({ failStage = "CaveCarving", failAlways = true })
expect(not postWriteFailure.ok and #postWriteFailure.seeds == 4, "post-write attempts not exhausted")
expect(
	not postWriteFailure.terrainDirty and not postWriteFailure.campMoved and not postWriteFailure.runtimePresent,
	"exhaustion left a partial world"
)
expect(not pcall(healthy.system.Init), "recovery removed Init once-only guard")

-- The flat part ground: builds instead of writing Terrain, recovers like it, and a failed attempt
-- never leaves its ground behind.
local flat = fixture({ flatGround = true })
expect(flat.ok and flat.groundPresent, "flat ground startup failed: " .. tostring(flat.failure))
expect(table.find(flat.calls, "TerrainWriting") == nil, "flat ground still wrote Terrain")
expect(table.find(flat.calls, "CaveCarving") == nil, "flat ground still carved caves")
local flatRetry = fixture({ flatGround = true, failStage = "FlatGround" })
expect(flatRetry.ok and #flatRetry.seeds == 2 and flatRetry.groundPresent, "flat ground did not recover from a failed build")
local flatExhausted = fixture({ flatGround = true, failStage = "RaidAlignment", failAlways = true })
expect(not flatExhausted.ok and not flatExhausted.groundPresent, "an exhausted flat attempt left its ground")

local function loadingFixture(recovering, readyAt, preparingInitially, introPendingUntil)
	local elapsed = 0
	local warnings = {}
	local gameMap = instance("Folder", "GameMap")
	gameMap:SetAttribute(configuredMap.ATTRIBUTES.ATTEMPT, if recovering then 2 else 1)
	gameMap:SetAttribute(
		configuredMap.ATTRIBUTES.STATE,
		if preparingInitially then configuredMap.STATES.WRITING_PLAYABLE_AREA else configuredMap.STATES.READY
	)
	local environment = {
		CONFIG = {
			READINESS_TIMEOUT_SECONDS = 35,
			READINESS_POLL_SECONDS = 1,
			CLIENT_LIFECYCLE_READY_ATTRIBUTE = "LifecycleReady",
			INTRO_HOLD_SECONDS = 8,
			READY_FILL_SECONDS = 0.45,
			MOTION = { DETAIL_OUT = { DURATION = 0.25 }, EXIT = { DURATION = 0.6, LINGER = 0.15 } },
		},
		GameConfig = {
			MAP_GENERATION = configuredMap,
			RUN_INTRO = { ATTRIBUTES = { STATE = "RunIntroState" } },
			RUN_OPENING = { ATTRIBUTES = { PHASE = "RunOpeningPhase" } },
		},
		-- The run intro hold (LoadingTimeline.IsIntroPending) is pending until introPendingUntil.
		LoadingTimeline = {
			IsIntroPending = function()
				return introPendingUntil ~= nil and elapsed < introPendingUntil
			end,
		},
		os = {
			clock = function()
				return elapsed
			end,
		},
		task = {
			wait = function()
				elapsed += 1
				if preparingInitially and elapsed == 40 then
					gameMap:SetAttribute(configuredMap.ATTRIBUTES.ATTEMPT, 2)
				end
			end,
		},
		Workspace = {
			FindFirstChild = function()
				return gameMap
			end,
			GetAttribute = function()
				return if elapsed >= readyAt then "Active" else "Loading"
			end,
		},
		localPlayer = {
			Character = {},
			GetAttribute = function()
				return true
			end,
			FindFirstChild = function()
				return {
					FindFirstChild = function()
						return {
							GetAttribute = function()
								return true
							end,
						}
					end,
				}
			end,
		},
		game = {
			IsLoaded = function()
				return true
			end,
		},
		render = function() end,
		warn = function(message)
			table.insert(warnings, message)
		end,
		finished = false,
		ready = false,
		forceDismiss = false,
	}
	loadSource("LoadingReadiness", environment)
	environment.warnings = warnings
	return environment, elapsed
end
local recoveredLoading, recoveryElapsed = loadingFixture(true, 50)
expect(
	recoveredLoading.ready and not recoveredLoading.forceDismiss and recoveryElapsed == 50,
	"loading dismissed before recovered world was ready"
)
local regularLoading, regularElapsed = loadingFixture(false, math.huge)
expect(regularLoading.forceDismiss and regularElapsed == 35, "normal loading timeout changed")
local stuckLoading, stuckElapsed = loadingFixture(true, math.huge)
expect(
	stuckLoading.forceDismiss and stuckElapsed == configuredMap.RECOVERY.LOADING_TIMEOUT_SECONDS,
	"recovery wait is unbounded"
)
local healthyLoading = loadingFixture(false, 2)
expect(healthyLoading.ready and not healthyLoading.forceDismiss, "healthy loading no longer dismisses promptly")
-- The loader holds while the run intro gets ready, then leaves as it starts.
local heldLoading, heldElapsed = loadingFixture(false, 2, false, 5)
expect(
	heldLoading.ready and not heldLoading.forceDismiss and heldElapsed == 5,
	"the loader didn't hold until the run intro started"
)
-- An intro that never starts is capped at INTRO_HOLD_SECONDS, logged, and not force-dismissed.
local cappedLoading, cappedElapsed = loadingFixture(false, 2, false, math.huge)
expect(
	cappedLoading.ready and not cappedLoading.forceDismiss and cappedElapsed == 2 + 8,
	"the run intro hold wasn't capped at INTRO_HOLD_SECONDS"
)
expect(#cappedLoading.warnings == 1, "a capped run intro hold isn't logged once")
-- A hold that starts near the readiness timeout still runs its full length.
local lateHold, lateHoldElapsed = loadingFixture(false, 30, false, math.huge)
expect(
	lateHold.ready and not lateHold.forceDismiss and lateHoldElapsed == 30 + 8,
	"the readiness timeout cut the run intro hold short"
)
local lateRecovery, lateRecoveryElapsed = loadingFixture(false, 60, true)
expect(
	lateRecovery.ready and not lateRecovery.forceDismiss and lateRecoveryElapsed == 60,
	"loading dismissed before a late first failure could recover"
)

local function failsafeFixture(deadline, finishAt)
	local elapsed = 45
	local dismissed = false
	local environment = {
		finished = false,
		recoveryDeadline = deadline,
		os = {
			clock = function()
				return elapsed
			end,
		},
		warn = function() end,
		finishAndDestroy = function()
			dismissed = true
		end,
	}
	environment.task = {
		wait = function()
			elapsed += 1
			if finishAt and elapsed >= finishAt then
				environment.finished = true
			end
		end,
	}
	loadSource("LoadingFailsafe", environment)
	return dismissed, elapsed
end
local forced, forcedAt = failsafeFixture(120, nil)
expect(forced and forcedAt == 120, "global failsafe bypassed recovery grace")
local finishedNormally, normalAt = failsafeFixture(120, 50)
expect(not finishedNormally and normalAt == 50, "global failsafe interrupted completed recovery")
local regularForced, regularForcedAt = failsafeFixture(nil, nil)
expect(regularForced and regularForcedAt == 45, "bootstrap failsafe changed without recovery")
print(`World generation recovery PASS: {checks} assertions`)
