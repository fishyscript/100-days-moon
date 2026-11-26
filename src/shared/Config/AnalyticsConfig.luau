--!strict
-- Names, steps and limits for the analytics funnel (docs/specs/analytics-funnel.md).
-- Step numbers are frozen once the game relaunches: changing one breaks the funnel's
-- history in Creator Hub.

export type Step = {
	step: number,
	name: string,
}

local function step(index: number, name: string): Step
	return table.freeze({ step = index, name = name })
end

local AnalyticsConfig = {
	ENABLED = true,
	-- Studio sends nothing unless this is on (Roblox drops Studio events anyway).
	LOG_IN_STUDIO = false,

	-- Set by every server-side damage source just before it hurts a player, and read
	-- when that player dies.
	LAST_DAMAGE_CAUSE_ATTRIBUTE = "LastDamageCause",

	-- AnalyticsService allows 120 + 20 x players requests a minute. SAFETY keeps a
	-- margin for the older opening events, which don't go through GameAnalytics.
	RATE = table.freeze({
		BASE_PER_MINUTE = 120,
		PER_PLAYER_PER_MINUTE = 20,
		SAFETY = 0.8,
		-- The bucket holds this share of a minute's allowance, so a burst plus the
		-- refill that follows stays under the platform limit.
		BURST_SHARE = 0.25,
		DROP_WARNING_INTERVAL_SECONDS = 60,
	}),

	-- One-time funnel, shared by the lobby and game places. Steps 4 and 6-9 are logged
	-- by OnboardingAnalyticsSystem from GameConfig.ONBOARDING_ANALYTICS, which must use
	-- the same numbers (AnalyticsFunnelTests checks it).
	ONBOARDING_STEPS = table.freeze({
		LobbyLoaded = step(1, "Lobby Loaded"),
		EnteredLaunchZone = step(2, "Entered Launch Zone"),
		QueueConfirmed = step(3, "Queue Confirmed"),
		ArrivedInRun = step(4, "Arrived In Run"),
		IntroFinished = step(5, "Intro Finished"),
		FirstContactStarted = step(6, "First Contact Started"),
		FirstContactCleared = step(7, "First Contact Cleared"),
		GeneratorStarted = step(8, "Generator Started"),
		BraceletEquipped = step(9, "Bracelet Equipped"),
		OxygenTankCrafted = step(10, "Oxygen Tank Crafted"),
		FirstRaidSurvived = step(11, "First Raid Survived"),
		ReachedDay10 = step(12, "Reached Day 10"),
		FirstRunEnded = step(13, "First Run Ended"),
		SecondRunStarted = step(14, "Second Run Started"),
	}),
	ONBOARDING_DAY_MARK = 10,

	FUNNELS = table.freeze({
		Run = table.freeze({
			name = "Run",
			started = step(1, "Started"),
			-- Logged the first time the displayed day reaches or passes each mark.
			dayMarks = table.freeze({
				table.freeze({ day = 3, step = 2, name = "Day 3" }),
				table.freeze({ day = 5, step = 3, name = "Day 5" }),
				table.freeze({ day = 10, step = 4, name = "Day 10" }),
				table.freeze({ day = 20, step = 5, name = "Day 20" }),
				table.freeze({ day = 35, step = 6, name = "Day 35" }),
				table.freeze({ day = 50, step = 7, name = "Day 50" }),
				table.freeze({ day = 75, step = 8, name = "Day 75" }),
				table.freeze({ day = 100, step = 9, name = "Day 100" }),
			}),
		}),
		Queue = table.freeze({
			name = "Queue",
			steps = table.freeze({
				ZoneEntered = step(1, "Zone Entered"),
				SizeChosen = step(2, "Size Chosen"),
				CountdownStarted = step(3, "Countdown Started"),
				TeleportStarted = step(4, "Teleport Started"),
			}),
		}),
		-- The shop opens on the client, so the server's funnel starts at the prompt. Roblox
		-- counts skipped steps as done, so unseen "Opened" and "Viewed" steps would read 100%.
		-- Class purchases have no funnel: they show as Coins sinks with the class id.
		Shop = table.freeze({
			name = "Shop",
			steps = table.freeze({
				PurchasePrompted = step(1, "Purchase Prompted"),
				PurchaseGranted = step(2, "Purchase Granted"),
			}),
			-- A product's receipt usually lands before its prompt closes (the prompt closes
			-- when the player taps OK on the success message). A grant and a purchased prompt
			-- close this far apart are one purchase, in either order.
			MATCH_SECONDS = 120,
		}),
	}),

	EVENTS = table.freeze({
		RunEnded = "RunEnded",
		RunMinutes = "RunMinutes",
		RunLeftEarly = "RunLeftEarly",
		RaidResult = "RaidResult",
		RaidGeneratorLost = "RaidGeneratorLost",
		PlayerDeath = "PlayerDeath",
		PartyAtStart = "PartyAtStart",
		AstronautRescued = "AstronautRescued",
		GeneratorLevel = "GeneratorLevel",
		TeleportFailed = "TeleportFailed",
		-- A Play Again (Same Team) vote on the end screen, against the voter: value 1; fields are
		-- the votes so far and the crew still on the screen (spec starter-bracelet-and-replay).
		PlayAgainPressed = "PlayAgainPressed",
		-- At run end, per participant: value is the fog chunks the team revealed; fields are the
		-- share of the grid revealed (10% bands) and the day band (docs/specs/day-night-fog-chunks.md).
		ChunksRevealed = "ChunksRevealed",
		-- The run intro ended, once per participant: value 1; fields are Skipped or Watched,
		-- FirstRun or Returning, and the party size. A funnel only breaks down by its first
		-- step's fields, so this can't ride on onboarding step 5.
		IntroFinished = "IntroFinished",
		-- Once per blueprint per run: value is the day; fields are the blueprint, day band, party.
		BlueprintFound = "BlueprintFound",
		-- Once per tape per run: value is the day; fields are the site type, day band, party.
		TapeFound = "TapeFound",
		-- Once per meteor shower, against one crew member: value is the meteors landed; fields
		-- are the day band and party size.
		MeteorShower = "MeteorShower",
		-- A meteor node mined out, against the miner: value 1; fields are the ore and day band.
		MeteorNodeMined = "MeteorNodeMined",
		-- Once per site per run, the first time a crew member comes within its visit radius,
		-- against that player: value 1; fields are the site type and day band (SiteVisitRules).
		SiteVisited = "SiteVisited",
		-- A Signal Beacon switched on, against the crew member who did it: value is the day; fields
		-- are the day band and party size.
		BeaconStarted = "BeaconStarted",
		-- A Signal Beacon attempt's end, against the crew member who switched it on: value is the
		-- seconds since switch-on; fields are the result (Success, LeftRing or MastDestroyed), day
		-- band and party size.
		BeaconResult = "BeaconResult",
		-- Exploration phase 2 (docs/specs/exploration-phase-2.md, "Analytics"; RunEventLog).
		-- An ambush Burrower's encounter ended (not a Nest guard's), against the player who set it
		-- off: value is the dives it used; fields are the outcome (BurrowerRules.EncounterOutcome:
		-- Killed, PlayerDied, Escaped, Vanished or Ended), where it hid (Rock, or Pocket for the Lava
		-- Tube's always-occupied rock) and the day band. An escaped Burrower set off again logs again.
		BurrowerEncounter = "BurrowerEncounter",
		-- The Alien Nest's core destroyed, against a crew member: value is the day; fields are the
		-- party size, the reinforcements landed and the day band.
		NestDestroyed = "NestDestroyed",
		-- The Lava Tube's air pocket refilled a player's oxygen, against them: value is the tank's
		-- percent before the refill; fields are the day band and party size.
		AirPocketUsed = "AirPocketUsed",
	}),

	ECONOMY = table.freeze({
		CURRENCY = "Coins",
		-- How long a balance change waits for its reason (and a reason for its change)
		-- before it is logged as Other.
		REASON_GRACE_SECONDS = 5,
		FLUSH_MARGIN_SECONDS = 0.5,
		TRANSACTION_TYPES = table.freeze({
			Gameplay = "Gameplay",
			IAP = "IAP",
			Code = "Code",
			Gift = "Gift",
			Shop = "Shop",
			Other = "Other",
		}),
		SKUS = table.freeze({
			RunSettlement = "RunSettlement",
			TutorialReward = "TutorialReward",
			DailyReward = "DailyReward",
			Quest = "Quest",
			-- A Data Tape's once-per-account Coins, paid during a run.
			Tape = "Tape",
			-- Coins for opening a NEW Index card in the lobby.
			IndexEntry = "IndexEntry",
			ClassReroll = "ClassReroll",
			Code = "Code",
			Gift = "Gift",
			Other = "Other",
		}),
	}),
}

return table.freeze(AnalyticsConfig)
