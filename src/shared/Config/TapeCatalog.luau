--!strict

-- Data Tapes (docs/specs/exploration-content.md, phase 1). The first supply cache a crew opens
-- at a site type in a run gives every crew member that site's tape: an Index entry with a short
-- log from the earlier crew, and Coins the first time the account ever finds it.
--
-- Adding a tape is a change to this file only: add its id to ORDER and its entry to DEFINITIONS.
-- The Index's Tapes tab, the grant, the Coins and the analytics all read this table. A site type
-- with no tape must be listed in EXCLUDED_SITE_TYPES, or the game refuses to load (TapeRules).

local CrashedProbeConfig = require(script.Parent:WaitForChild("CrashedProbeConfig"))

export type Definition = {
	-- A POICatalog id. One tape per site type.
	siteType: string,
	-- Reads after "Found at": "a Crashed Cargo Lander".
	siteName: string,
	title: string,
	text: string,
}

local TapeCatalog = {
	-- Paid once per account for each tape, straight into the saved balance.
	COIN_REWARD = 10,
	-- The once-only grant id is this plus the tape id (at most 64 characters together).
	GRANT_ID_PREFIX = "Tape:",
	-- The Index card shows a title on two short lines on a phone.
	MAX_TITLE_LENGTH = 20,
	-- The Index's entry panel does not scroll. At 844 x 390 it has room for about seven
	-- 43-character lines of body text under the range and source lines (worked out from
	-- IndexConfig.UI.LAYOUT.PHONE, not yet seen on a phone).
	MAX_TEXT_LENGTH = 220,
	-- The phase-2 sites (ExplorationPhase2Config) have no tape yet; step 6 of
	-- docs/specs/exploration-phase-2.md replaces this exclusion with their tapes. An excluded type
	-- may be disabled, so this holds whether the sites are on or off.
	EXCLUDED_SITE_TYPES = { "LavaTube", "AlienNest" } :: { string },

	-- Story order: the order the sites come into range, by generator level.
	ORDER = {
		"TapeCrashedProbe",
		"TapeCargoLander",
		"TapeDrillSite",
		"TapeRoverConvoy",
		"TapeResearchHabitat",
		"TapeRidgeRelay",
		"TapeMassDriver",
		"TapeImpactAnomaly",
		"TapeContainmentSite",
	},

	-- STORY TEXT (draft for the human's edit). Logs left by the crew that came before Selene 12,
	-- and before them the probe that first heard the signal. Simple words, two or three short
	-- sentences each.
	DEFINITIONS = {
		-- Not a Selene 11 log: the unmanned probe that found the signal and called the crew in.
		TapeCrashedProbe = {
			siteType = "CrashedProbe",
			siteName = "the Crashed Probe",
			title = "Probe Report",
			text = "Probe P-7, automatic report. I landed hard, but my radio still works. "
				.. "A steady signal is coming from this basin, so I am sending it home for a crew to find.",
		},
		TapeCargoLander = {
			siteType = "CrashedCargoLander",
			siteName = "a Crashed Cargo Lander",
			title = "First Signal",
			text = "Selene 11, log 1. A signal came from this basin, so we flew in to find it. "
				.. "Our cargo lander came down hard, but we are all safe.",
		},
		TapeDrillSite = {
			siteType = "AbandonedDrillSite",
			siteName = "an Abandoned Drill Site",
			title = "Deep Drill",
			text = "Log 2. The signal comes from under the ground, so we set up drills to reach it. "
				.. "Today a drill hit a red crystal, and the signal got louder.",
		},
		TapeRoverConvoy = {
			siteType = "RoverConvoyWreck",
			siteName = "a Rover Convoy Wreck",
			title = "Tracks",
			text = "Log 3. Something tall followed our rovers in the dark. "
				.. "One of its arms is a long blade, so we call it a Scythe. We left the rovers and ran.",
		},
		TapeResearchHabitat = {
			siteType = "BuriedResearchHabitat",
			siteName = "the Buried Research Habitat",
			title = "What We Learned",
			text = "Log 4. We hid in the habitat and watched them. "
				.. "Lancers shoot from far away, and Brutes are slow but hit hard. "
				.. "Small Sappers run to a generator and drink its fuel.",
		},
		TapeRidgeRelay = {
			siteType = "BrokenRidgeRelay",
			siteName = "the Broken Ridge Relay",
			title = "Call for Help",
			text = "Log 5. We built a relay on the ridge to call home, and the aliens broke it that night. "
				.. "One call got out first. If you hear this, a new crew is on the way.",
		},
		TapeMassDriver = {
			siteType = "BrokenMassDriver",
			siteName = "the Broken Mass Driver",
			title = "Send It Home",
			text = "Log 6. We tried to launch red crystal home on the mass driver. A Brute smashed the rail first. "
				.. "The aliens guard the crystal like it is theirs.",
		},
		TapeImpactAnomaly = {
			siteType = "CrimsonImpactAnomaly",
			siteName = "a Crimson Impact Anomaly",
			title = "The Red Crater",
			text = "Log 7. No normal rock made this crater. Something fell here long ago, and the red crystal "
				.. "grew from it. The aliens have red cores too, so I think they came with it.",
		},
		TapeContainmentSite = {
			siteType = "CrimsonContainmentSite",
			siteName = "the Crimson Containment Site",
			title = "Still Calling",
			text = "Log 8. We built walls around the biggest crystal. It did not help. "
				.. "The crystal is calling to something far bigger, and it is still calling.",
		},
	} :: { [string]: Definition },
}

-- The probe's tape exists only with its site (CrashedProbeConfig.ENABLED).
if not CrashedProbeConfig.ENABLED then
	table.remove(TapeCatalog.ORDER, assert(table.find(TapeCatalog.ORDER, "TapeCrashedProbe")))
	local definitions: { [string]: Definition } = {}
	for id, definition in TapeCatalog.DEFINITIONS do
		if id ~= "TapeCrashedProbe" then
			definitions[id] = definition
		end
	end
	TapeCatalog.DEFINITIONS = definitions
end

return table.freeze(TapeCatalog)
