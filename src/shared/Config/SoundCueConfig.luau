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
	ui_open = ui(0.28, { assetId = "rbxassetid://116343652085662" }),
	ui_close = ui(0.2, { assetId = "rbxassetid://126948972745371" }),
	ui_confirm = ui(1.1, { assetId = "rbxassetid://130378345190502" }),
	ui_error = ui(0.69, { assetId = "rbxassetid://115539423876903", minInterval = 0.15 }),
	notify_tip = ui(0.15, { assetId = "rbxassetid://113127690223440", minInterval = 0.25 }),
	notify_good = ui(0.63, { assetId = "rbxassetid://115453089825903", minInterval = 0.25 }),
	notify_problem = ui(0.15, { assetId = "rbxassetid://90139125106977", minInterval = 0.25 }),
	item_acquired = ui(0.54, { assetId = "rbxassetid://110403936040834", minInterval = 0.08 }),
	purchase_success = ui(0.6, { assetId = "rbxassetid://71022651526019", pitchJitter = 0 }),
	countdown_tick = ui(0.3, { assetId = "rbxassetid://140468067082029", pitchJitter = 0, minInterval = 0.2 }),
	teleport_launch = ui(0.23, { assetId = "rbxassetid://96915713439185", pitchJitter = 0, voices = 1 }),
	hit_confirm = ui(0.38, { assetId = "rbxassetid://139309703403112", minInterval = 0.03, voices = 3 }),
	-- Stingers (2D)
	day_start = ui(0.19, { assetId = "rbxassetid://110384277741607", pitchJitter = 0, voices = 1, minInterval = 2 }),
	raid_alarm = ui(0.18, { assetId = "rbxassetid://102289504586431", pitchJitter = 0, voices = 1, minInterval = 2 }),
	run_won = ui(0.35, { assetId = "rbxassetid://139682064634966", pitchJitter = 0, voices = 1, minInterval = 5 }),
	run_lost = ui(0.28, { assetId = "rbxassetid://138641131718560", pitchJitter = 0, voices = 1, minInterval = 5 }),
	-- The local player's own body and suit (2D)
	player_hurt = ui(0.25, { assetId = "rbxassetid://135496919182754", minInterval = 0.12, pitchJitter = 0.06 }),
	eat_food = ui(0.9, { assetId = "rbxassetid://76678212144745", minInterval = 0.5, voices = 1 }),
	sack_store = ui(0.57, { assetId = "rbxassetid://85053049694002", minInterval = 0.06, pitchJitter = 0.08 }),
	item_grab = ui(1.0, { assetId = "rbxassetid://114728876350599", minInterval = 0.08 }),
	jump_pushoff = ui(0.28, { assetId = "rbxassetid://134848754232134", minInterval = 0.15, pitchJitter = 0.08 }),
	land_thud = ui(1.0, { assetId = "rbxassetid://72834278939676", minInterval = 0.15, pitchJitter = 0.08 }),
	oxygen_refill = ui(0.12, { assetId = "rbxassetid://74010585653017", minInterval = 3, voices = 1 }),
	oxygen_critical = ui(
		0.3,
		{ assetId = "rbxassetid://95284181552929", pitchJitter = 0, minInterval = 2.5, voices = 1 }
	),
	dome_pass = ui(0.28, { assetId = "rbxassetid://117808430405386", minInterval = 0.6, voices = 1 }),
	rifle_empty = ui(0.56, { assetId = "rbxassetid://96912421557075", minInterval = 0.2 }),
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
	craft_complete = world(0.28, 10, 120, { assetId = "rbxassetid://80409486040404", voices = 2 }),
	alien_hit = world(0.51, 8, 120, { assetId = "rbxassetid://103976631856522", minInterval = 0.02, voices = 5 }),
	alien_hurt = world(
		0.34,
		10,
		160,
		{ assetId = "rbxassetid://71066285595072", minInterval = 0.08, voices = 4, pitchJitter = 0.08 }
	),
	alien_death = world(0.22, 12, 220, { assetId = "rbxassetid://103813987751417", minInterval = 0.05, voices = 3 }),
	shield_hit = world(0.62, 30, 400, { assetId = "rbxassetid://135095274918572", minInterval = 0.06, voices = 4 }),
	raid_drop_impact = world(
		0.41,
		60,
		900,
		{ assetId = "rbxassetid://115009187483141", pitchJitter = 0.04, voices = 3, minInterval = 0.1 }
	),
	rescue_chime = world(0.25, 16, 200, { assetId = "rbxassetid://78066523244438", pitchJitter = 0, voices = 2 }),
	generator_low_fuel = world(
		0.2,
		14,
		160,
		{ assetId = "rbxassetid://85371606641646", pitchJitter = 0, voices = 1, minInterval = 1 }
	),
	distant_rumble = ui(
		0.54,
		{ assetId = "rbxassetid://103803185583563", pitchJitter = 0.1, voices = 1, minInterval = 10, preload = false }
	),
}

-- Looping beds owned by their controller (not pooled one-shots); asset IDs live here
-- with the cues so every uploaded sound is wired in one file.
export type Loop = { assetId: string, volume: number }
local LOOPS: { [string]: Loop } = {
	suit_ambience = { assetId = "rbxassetid://105303238085535", volume = 0.42 },
}

return table.freeze({
	SETTINGS = SETTINGS,
	CUES = table.freeze(CUES),
	LOOPS = table.freeze(LOOPS),
})
