--!strict
-- One-shot sound cues played by SoundCues, in both places. Asset IDs come from
-- tools/model-install/uploaded-assets.json (audio, keyed sfx/<id>); takes and
-- prompts are in assets/audio/sfx/manifest.json. An empty assetId is silent, so a
-- cue can be wired before its upload. Brief: docs/assets/sound-effects.md.

export type Cue = {
	assetId: string,
	volume: number,
	-- Base playback speed, and a random +/- spread so repeats do not sound identical.
	pitch: number?,
	pitchJitter: number?,
	-- 3D cues need a position or part; 2D cues ignore one.
	spatial: boolean,
	rollOffMin: number?,
	rollOffMax: number?,
	-- Seconds before the same cue may start again, and how many may overlap.
	minInterval: number?,
	voices: number?,
	-- Skip silence at the head of a take.
	startAt: number?,
	preload: boolean?,
}

local SETTINGS = table.freeze({
	FOLDER_NAME = "SoundCues",
	ATTACHMENT_NAME = "SoundCueVoice",
	DEFAULT_VOICES = 3,
	DEFAULT_MIN_INTERVAL = 0.04,
	DEFAULT_ROLL_OFF_MIN = 8,
	DEFAULT_ROLL_OFF_MAX = 120,
	-- 3D cues beyond this multiple of their max roll-off are not started at all.
	CULL_DISTANCE_SCALE = 1.1,
	MAX_VOLUME_SCALE = 2,
	MIN_PITCH = 0.25,
})

local function ui(volume: number, extra: { [string]: any }?): Cue
	local cue: Cue = {
		assetId = "",
		volume = volume,
		spatial = false,
		pitchJitter = 0.03,
		minInterval = 0.05,
		voices = 2,
		preload = true,
	}
	if extra then
		for key, value in extra do
			(cue :: any)[key] = value
		end
	end
	return cue
end

local function world(volume: number, rollOffMin: number, rollOffMax: number, extra: { [string]: any }?): Cue
	local cue: Cue = {
		assetId = "",
		volume = volume,
		spatial = true,
		rollOffMin = rollOffMin,
		rollOffMax = rollOffMax,
		pitchJitter = 0.06,
		minInterval = 0.03,
		voices = 4,
		preload = true,
	}
	if extra then
		for key, value in extra do
			(cue :: any)[key] = value
		end
	end
	return cue
end

local CUES: { [string]: Cue } = {
	-- UI and HUD (2D)
	ui_click = ui(1.68, { assetId = "rbxassetid://112172230096258", minInterval = 0.03, voices = 3 }),
	ui_hover = ui(0.2, { assetId = "rbxassetid://116832256001392", minInterval = 0.04 }),
	ui_open = ui(1.13, { assetId = "rbxassetid://79406414466700" }),
	ui_close = ui(0.2, { assetId = "rbxassetid://126948972745371" }),
	ui_confirm = ui(0.17, { assetId = "rbxassetid://91149850521795" }),
	ui_error = ui(0.69, { assetId = "rbxassetid://115539423876903", minInterval = 0.15 }),
	notify_tip = ui(0.65, { assetId = "rbxassetid://97062270959131", minInterval = 0.25 }),
	notify_good = ui(0.57, { assetId = "rbxassetid://132074744926947", minInterval = 0.25 }),
	notify_problem = ui(0.54, { assetId = "rbxassetid://112735547371093", minInterval = 0.25 }),
	item_acquired = ui(0.81, { assetId = "rbxassetid://91350246579428", minInterval = 0.08 }),
	purchase_success = ui(0.55, { assetId = "rbxassetid://92720425688382", pitchJitter = 0 }),
	countdown_tick = ui(0.3, { assetId = "rbxassetid://140468067082029", pitchJitter = 0, minInterval = 0.2 }),
	teleport_launch = ui(0.23, { assetId = "rbxassetid://96915713439185", pitchJitter = 0, voices = 1 }),
	hit_confirm = ui(0.53, { assetId = "rbxassetid://77698698243110", minInterval = 0.03, voices = 3 }),
	-- Typed text (loading tips, run intro captions). Letters appear 40 a second; minInterval
	-- keeps it to about one tick in three so it reads as typing, not a buzz. The asset is the
	-- old loading screen's SoundService.General.typeSound (0.14 s, volume 0.5) until the human
	-- picks a take of ui_type_tick (assets/audio/sfx/manifest.json).
	ui_type_tick = ui(
		0.5,
		{ assetId = "rbxassetid://122814710806711", minInterval = 0.06, pitchJitter = 0.08, voices = 2 }
	),
	-- Stingers (2D)
	day_start = ui(0.19, { assetId = "rbxassetid://110384277741607", pitchJitter = 0, voices = 1, minInterval = 2 }),
	raid_alarm = ui(0.15, { assetId = "rbxassetid://122830914012347", pitchJitter = 0, voices = 1, minInterval = 2 }),
	run_won = ui(0.35, { assetId = "rbxassetid://139682064634966", pitchJitter = 0, voices = 1, minInterval = 5 }),
	run_lost = ui(0.28, { assetId = "rbxassetid://138641131718560", pitchJitter = 0, voices = 1, minInterval = 5 }),
	-- The local player's own body and suit (2D)
	eat_food = ui(0.9, { assetId = "rbxassetid://76678212144745", minInterval = 0.5, voices = 1 }),
	sack_store = ui(0.57, { assetId = "rbxassetid://85053049694002", minInterval = 0.06, pitchJitter = 0.08 }),
	item_grab = ui(1.0, { assetId = "rbxassetid://114728876350599", minInterval = 0.08 }),
	jump_pushoff = ui(0.29, { assetId = "rbxassetid://104795932413787", minInterval = 0.15, pitchJitter = 0.08 }),
	land_thud = ui(0.72, { assetId = "rbxassetid://108928448478626", minInterval = 0.15, pitchJitter = 0.08 }),
	oxygen_refill = ui(0.19, { assetId = "rbxassetid://75809358661625", minInterval = 3, voices = 1 }),
	dome_pass = ui(0.28, { assetId = "rbxassetid://117808430405386", minInterval = 0.6, voices = 1 }),
	rifle_empty = ui(2.0, { assetId = "rbxassetid://120644703244823", minInterval = 0.2 }),
	-- World (3D)
	pickaxe_swing = world(0.5, 6, 70, { assetId = "rbxassetid://90932433700692", minInterval = 0.08 }),
	ore_hit_rock = world(0.55, 6, 90, { assetId = "rbxassetid://72570149071935" }),
	ore_hit_metal = world(1.2, 6, 90, { assetId = "rbxassetid://110677394133515" }),
	ore_hit_crystal = world(0.65, 6, 90, { assetId = "rbxassetid://126860450358886" }),
	ore_break_rock = world(0.9, 8, 120, { assetId = "rbxassetid://89679370805760" }),
	ore_break_metal = world(0.67, 8, 120, { assetId = "rbxassetid://95108145107670" }),
	ore_break_crystal = world(0.61, 8, 120, { assetId = "rbxassetid://120890805417592" }),
	item_land = world(0.45, 5, 60, { assetId = "rbxassetid://70995642480400", minInterval = 0.05 }),
	cache_open = world(0.32, 8, 110, { assetId = "rbxassetid://98334301848460", voices = 2 }),
	craft_complete = world(2.0, 10, 120, { assetId = "rbxassetid://122614550139205", voices = 2 }),
	alien_hit = world(0.52, 8, 120, { assetId = "rbxassetid://102819634881476", minInterval = 0.02, voices = 5 }),
	alien_hurt = world(
		0.23,
		10,
		160,
		{ assetId = "rbxassetid://91858723247644", minInterval = 0.08, voices = 4, pitchJitter = 0.08 }
	),
	alien_death = world(0.15, 12, 220, { assetId = "rbxassetid://137633761934932", minInterval = 0.05, voices = 3 }),
	shield_hit = world(0.62, 30, 400, { assetId = "rbxassetid://135095274918572", minInterval = 0.06, voices = 4 }),
	raid_drop_impact = world(
		0.47,
		60,
		900,
		{ assetId = "rbxassetid://95596856691947", pitchJitter = 0.04, voices = 3, minInterval = 0.1 }
	),
	-- Phase 1 exploration content (assets/audio/sfx/manifest.json), uploaded 2026-11-18.
	flare_throw = world(0.7, 8, 120, { assetId = "rbxassetid://117881240332627", voices = 3, minInterval = 0.1 }),
	medgel_heal = world(0.6, 8, 90, { assetId = "rbxassetid://75317730101085", voices = 3, minInterval = 0.3 }),
	scanner_ping = ui(0.5, { assetId = "rbxassetid://95766343182300", pitchJitter = 0, voices = 1, minInterval = 0.5 }),
	distant_rumble = ui(
		0.54,
		{ assetId = "rbxassetid://103803185583563", pitchJitter = 0.1, voices = 1, minInterval = 10, preload = false }
	),
	-- Exploration phase 2 (docs/specs/exploration-phase-2.md, "Art and sound"; manifest entries in
	-- assets/audio/sfx/manifest.json), picked by the human and uploaded 2026-11-21. Volumes are first
	-- guesses next to similar cues; not yet heard in Play.
	-- The Burrower (BurrowerPresentationController): the scrape is the quiet tell, heard only up close;
	-- the bite plays as its attack winds up, the dig as it goes under.
	burrower_scrape = world(0.35, 4, 14, { assetId = "rbxassetid://132485703682489", voices = 2, minInterval = 1 }),
	burrower_rumble = world(0.6, 8, 60, { assetId = "rbxassetid://78449438463207", voices = 2, minInterval = 0.5 }),
	burrower_erupt = world(0.7, 10, 90, { assetId = "rbxassetid://105105184910588", voices = 3, minInterval = 0.3 }),
	burrower_bite = world(
		0.5,
		6,
		70,
		{ assetId = "rbxassetid://76369635849016", voices = 2, minInterval = 0.3, pitchJitter = 0.06 }
	),
	burrower_dig = world(0.5, 6, 60, { assetId = "rbxassetid://121616751009596", voices = 2, minInterval = 0.4 }),
	-- Its hurt and death, and the Nest core's hit and destruction (EnemyPresentationController,
	-- CombatFeedbackConfig.ENEMY.CUES_BY_TYPE), in place of the generic alien cues.
	burrower_hurt = world(
		0.3,
		10,
		160,
		{ assetId = "rbxassetid://127845511339723", minInterval = 0.08, voices = 3, pitchJitter = 0.08 }
	),
	burrower_death = world(0.35, 12, 220, { assetId = "rbxassetid://94839806726700", minInterval = 0.1, voices = 2 }),
	nest_core_hit = world(
		0.4,
		8,
		140,
		{ assetId = "rbxassetid://103231681274546", minInterval = 0.08, voices = 3, pitchJitter = 0.06 }
	),
	nest_core_destroyed = world(
		0.8,
		20,
		300,
		{ assetId = "rbxassetid://136395868862456", pitchJitter = 0, voices = 1, minInterval = 1 }
	),
	-- Signal Beacon (docs/assets/signal-beacon.md, section 2), uploaded 2026-11-18. Volumes are
	-- first guesses next to similar cues; not yet heard in Play. The hit cue is played often, so
	-- it is quiet and rate-limited here and in SignalBeaconController.
	beacon_activate = world(0.6, 10, 140, { assetId = "rbxassetid://139219084211522", voices = 2, minInterval = 0.5 }),
	beacon_hit = world(
		0.45,
		8,
		110,
		{ assetId = "rbxassetid://122224284927979", voices = 2, minInterval = 0.3, pitchJitter = 0.08 }
	),
	beacon_fail = world(0.6, 10, 140, { assetId = "rbxassetid://109619447869362", voices = 2, minInterval = 0.5 }),
	beacon_complete = world(
		0.6,
		20,
		300,
		{ assetId = "rbxassetid://90713584347264", pitchJitter = 0, voices = 1, minInterval = 1 }
	),
	supply_pod_land = world(
		0.55,
		30,
		400,
		{ assetId = "rbxassetid://73847381216495", pitchJitter = 0.04, voices = 2, minInterval = 0.5 }
	),
}

-- Looping beds owned by their controller (not pooled one-shots); asset IDs live here
-- with the cues so every uploaded sound is wired in one file.
export type Loop = { assetId: string, volume: number }
local LOOPS: { [string]: Loop } = {
	suit_ambience = { assetId = "rbxassetid://105303238085535", volume = 0.42 },
	-- 3D loops on a part (FieldItemPresentationController, SapperTellController), uploaded
	-- 2026-11-18. Roll-off is in their controllers' config.
	flare_burn = { assetId = "rbxassetid://136998694388566", volume = 0.35 },
	sapper_drain = { assetId = "rbxassetid://123923530492132", volume = 0.5 },
	-- The Signal Beacon's charge hum on its mast while it charges (SignalBeaconController, which
	-- raises its pitch with the hold), uploaded 2026-11-18. Not yet heard in Play.
	beacon_charge = { assetId = "rbxassetid://71457428155884", volume = 0.4 },
	-- The Lava Tube's vent hiss on the vent while it still has air for this player
	-- (LavaTubeVentController), uploaded 2026-11-21. Not yet heard in Play.
	lava_vent_hiss = { assetId = "rbxassetid://121405023067254", volume = 0.35 },
}

return table.freeze({
	SETTINGS = SETTINGS,
	CUES = table.freeze(CUES),
	LOOPS = table.freeze(LOOPS),
})
