import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";

// Brush Title loading screen (approved concept A): pure timing/layout rules executed in Luau,
// plus source contracts for the React wrapper and the view.
const read = (file) => fs.readFileSync(file, "utf8").replaceAll("\r\n", "\n");
const timeline = read("src/loading/LoadingTimeline.luau");
const view = read("src/loading/LoadingView.luau");
const screen = read("src/loading/LoadingScreen.luau");
const bootstrap = read("src/loading/init.client.luau");
const gameConfig = read("src/shared/Config/GameConfig.luau");

function block(source, header) {
  const start = source.indexOf(header);
  assert(start >= 0, `Missing ${header}`);
  const open = source.indexOf("{", start);
  let depth = 0;
  for (let index = open; index < source.length; index++) {
    if (source[index] === "{") depth++;
    if (source[index] === "}" && --depth === 0) return source.slice(open, index + 1);
  }
  throw new Error(`Unclosed ${header}`);
}
const loadingConfig = block(gameConfig, "\t\tLOADING_SCREEN = {");

// Wrapper keeps the bootstrap contract; the view keeps motion on engine tweens.
for (const prop of ["forceDismiss", "ready", "onMounted", "onFinished"]) {
  assert(screen.includes(`props.${prop}`), `LoadingScreen must use props.${prop}`);
  assert(bootstrap.includes(`${prop} = `), `Bootstrap must pass ${prop}`);
}
assert(screen.includes("Modal = true"), "The loading screen must keep blocking input");
// Typing tick: each typed tip letter calls the view's onTipTyped, which plays the config cue.
assert.match(
  view,
  /tipText\.MaxVisibleGraphemes = if visible >= count then -1 else visible\s+if onTipTyped then\s+onTipTyped\(\)/,
  "Each typed tip letter must call onTipTyped",
);
assert(screen.includes("end, playTipTyped)"), "LoadingScreen must pass the typing tick to the view");
// SoundCues reads its config without waiting, and a failed require stays failed for the whole
// session (the HUD's too), so the loader requires it only once both have replicated, with a
// timeout and off its own path.
assert.match(
  screen,
  /task\.spawn\(function\(\): \(\)[\s\S]*?WaitForChild\("SoundCues", wait\)[\s\S]*?Config:WaitForChild\("SoundCueConfig", wait\)[\s\S]*?if module ~= nil and module:IsA\("ModuleScript"\) and cueConfig ~= nil then\s+local loaded, result = pcall\(require, module\)/,
  "SoundCues must load only after it and its config replicate, off the loader's path",
);
assert(loadingConfig.includes("TIP_TYPE_SOUND_WAIT_SECONDS = "), "The SoundCues wait must be configured");
const tipCue = loadingConfig.match(/TIP_TYPE_CUE = "([a-z_]+)"/)?.[1];
assert(tipCue, "LOADING_SCREEN.TIP_TYPE_CUE must name a cue");
assert(read("src/shared/Config/SoundCueConfig.luau").includes(`\t${tipCue} = ui(`), `${tipCue} must be a 2D SoundCues cue`);
assert(!/RenderStepped|Heartbeat|BindToRenderStep/.test(view), "Loading motion must use tweens, not frame hooks");
assert(view.includes('"Bounce"') || loadingConfig.includes('STYLE = "Bounce"'), "The tip dot pops with Bounce easing");
assert(!/SURFACE OPERATIONS|RobotoMono|BACKGROUND_IMAGE/.test(view + screen + loadingConfig), "Old Mission Control loading look must stay gone");
assert(view.includes('Instance.new("UIGradient")') && view.includes("gradient.Transparency = NumberSequence.new"), "Streaks keep a gradient tail");
assert(view.includes("gradient.Rotation = if index == 1 then 0 else 180"), "The bright head follows each travel direction");
assert.match(view, /local function startShootingStars\(\): \(\)\s+if reduced\(\) then\s+return/, "Reduced motion never starts star loops");
assert.match(view, /exiting = true\s+stopShootingStars\(\)/, "Exit stops star motion before fading details");
assert.match(view, /alive = false\s+stopShootingStars\(\)/, "Destroy stops star work before destroying instances");
assert(view.includes("root.Destroying:Connect(handle.Destroy)"), "External view destruction also cleans up");
assert.match(view, /task.cancel\(thread\)[\s\S]*?clearStarTweens\(star\)/, "Star waiters are cancelled before tweens");
assert(view.includes("table.clear(star.tweens)"), "Loop tween retention is bounded per cycle");
assert(view.includes('GetAttributeChangedSignal("ReducedHudMotion")') && view.includes("star.drawTween:Cancel()"), "Reduced motion can restore static lines even during their intro draw");

const body = `--!strict
local checks = 0
local function expect(value: boolean, message: string): ()
	checks += 1
	assert(value, message)
end
local Color3 = { fromRGB = function(r: number, g: number, b: number): any return { R = r, G = g, B = b } end }
local Vector2 = { new = function(x: number, y: number): any return { X = x, Y = y } end }
local Enum: any = setmetatable({}, { __index = function(_self: any, key: string): any return setmetatable({}, { __index = function(_c: any, item: string): string return key .. "." .. item end }) end })
local CONFIG: any = ${loadingConfig}
local function loadTimeline(): any
	local chunk = assert(loadstring([====[${timeline}]====], "@LoadingTimeline"))
	return chunk()
end
local Timeline = loadTimeline()
local function near(a: number, b: number): boolean return math.abs(a - b) < 1e-6 end

-- Layout scale: designed at 1920x1080, phones floor at 0.5, portrait shrinks to fit the title.
expect(near(Timeline.LayoutScale(CONFIG, Vector2.new(1920, 1080)), 1), "Reference size is scale 1")
expect(near(Timeline.LayoutScale(CONFIG, Vector2.new(844, 390)), CONFIG.MIN_LAYOUT_SCALE), "Landscape phone floors at the minimum scale")
expect(near(Timeline.LayoutScale(CONFIG, Vector2.new(390, 844)), 390 / CONFIG.FIT_WIDTH_PIXELS), "Portrait phone shrinks so the title fits")
expect(near(Timeline.LayoutScale(CONFIG, Vector2.new(3840, 2160)), CONFIG.MAX_LAYOUT_SCALE), "4K caps at the maximum scale")
expect(Timeline.LayoutScale(CONFIG, Vector2.new(0, 0)) == 1, "An unknown viewport keeps scale 1")
expect(Timeline.TextSize(CONFIG, CONFIG.STATUS_TEXT_SIZE, 0.3) == CONFIG.MIN_TEXT_SIZE, "Text never drops under the minimum")
local titleWidth = CONFIG.TITLE_LINE_WIDTH_PIXELS * Timeline.LayoutScale(CONFIG, Vector2.new(390, 844))
expect(titleWidth <= 390, "Portrait title lines fit the screen width")

-- Starfield: the same sky every load, inside the sky band, with every Nth star twinkling.
local first, second = Timeline.Stars(CONFIG.STARS), Timeline.Stars(CONFIG.STARS)
expect(#first == CONFIG.STARS.COUNT, "Star count")
local twinkles = 0
for index, star in first do
	expect(star.x == second[index].x and star.y == second[index].y, "Stars are seeded")
	expect(star.x >= 0 and star.x <= 1 and star.y >= 0 and star.y <= CONFIG.STARS.SKY_HEIGHT_SCALE, "Stars stay in the sky")
	expect(star.size >= CONFIG.STARS.MIN_PIXELS and star.size <= CONFIG.STARS.MAX_PIXELS, "Star size range")
	if star.twinkle then twinkles += 1 end
end
expect(twinkles == math.floor(CONFIG.STARS.COUNT / CONFIG.STARS.TWINKLE_EVERY), "Twinkling stars")

-- Tips cycle through the list.
expect(type(Timeline.ShootingStarPath) == "function", "Shooting-star path rules exist")
local shooting = CONFIG.SHOOTING_STARS
for _, viewport in { Vector2.new(1920, 1080), Vector2.new(844, 390), Vector2.new(390, 844), Vector2.new(3840, 2160) } do
	local scale = Timeline.LayoutScale(CONFIG, viewport)
	local forward = Timeline.ShootingStarPath(CONFIG, viewport.X, scale, 1)
	local backward = Timeline.ShootingStarPath(CONFIG, viewport.X, scale, -1)
	expect(forward.startX < forward.endX, "Top star travels left to right")
	expect(near(forward.startX, backward.endX) and near(forward.endX, backward.startX), "Bottom star reverses the same span")
	expect(near(forward.width, CONFIG.TITLE_LINE_WIDTH_PIXELS * scale * shooting.STREAK_WIDTH_SCALE), "Streak width follows layout scale")
	expect(near(forward.driftY * forward.height, shooting.DRIFT_PIXELS * scale), "Downward drift follows layout scale")
	expect(forward.startX * viewport.X >= forward.width / 2, "Start keeps the streak inside the viewport")
	expect(forward.endX * viewport.X <= viewport.X - forward.width / 2, "End keeps the streak inside the viewport")
end
local cycle = CONFIG.MOTION.SHOOTING_STAR_TRAVEL.DURATION + shooting.PAUSE_SECONDS
expect(Timeline.ShootingStarOffset(CONFIG, 1) == 0, "Top star has no cycle offset")
expect(near(Timeline.ShootingStarOffset(CONFIG, 2), cycle * shooting.BOTTOM_CYCLE_OFFSET), "Bottom star starts half a cycle later")
expect(shooting.BOTTOM_CYCLE_OFFSET == 0.5, "Stars alternate evenly")
expect(CONFIG.MOTION.SHOOTING_STAR_FADE_IN.DURATION + CONFIG.MOTION.SHOOTING_STAR_FADE_OUT.DURATION < CONFIG.MOTION.SHOOTING_STAR_TRAVEL.DURATION, "Fade phases fit inside travel")
expect(Timeline.NextTip(CONFIG, 1) == 2 and Timeline.NextTip(CONFIG, #CONFIG.TIPS) == 1, "Tips wrap around")

-- Minimum sequence: full length when loading, shortened once ready, done at the weight.
expect(near(Timeline.RemainingSequenceSeconds(CONFIG, 0, false), CONFIG.SEQUENCE_SECONDS), "Full sequence while loading")
expect(near(Timeline.RemainingSequenceSeconds(CONFIG, 0, true), CONFIG.SEQUENCE_SECONDS * CONFIG.READY_TIMING_SCALE), "Ready speeds up the sequence")
expect(Timeline.RemainingSequenceSeconds(CONFIG, CONFIG.SEQUENCE_PROGRESS_WEIGHT, false) == 0, "Nothing left at the weight")

-- Status copy.
expect(Timeline.StatusText(CONFIG, 0) == "0%", "Loading status is the percentage alone")
expect(Timeline.StatusText(CONFIG, 0.625) == "62%", "Percent rounds down")
expect(not string.find(Timeline.StatusText(CONFIG, 0.5), "Landing", 1, true), "No landing text")
expect(Timeline.StatusText({ STATUS_FORMAT = "%s  %d%%", STATUS_PERCENT_FORMAT = "%d%%", STATUS_LOADING_TEXT = "Loading", STATUS_READY_TEXT = "Ready!" }, 0.5) == "Loading  50%", "A label still shows when set")
expect(Timeline.StatusText(CONFIG, 1) == string.format(CONFIG.STATUS_FORMAT, CONFIG.STATUS_READY_TEXT, 100), "Ready status at 100%")
expect(Timeline.Tracked("AB", 2) == "A" .. utf8.char(0x200A) .. utf8.char(0x200A) .. "B", "Hair-space tracking")

-- The run intro starts as the screen leaves: hold only while it's still getting ready.
local INTRO = { STATES = { OFF = "Off", IDLE = "Idle", PENDING = "Pending", PLAYING = "Playing", FINISHED = "Finished" } }
local OPENING = { PHASES = { BLACKOUT = "Blackout" } }
local function snapshot(overrides: any): any
	local base: any = { runState = "Active", participant = true, rejoining = false, alive = true, phase = "Blackout", introState = "Pending" }
	for key, value in overrides do base[key] = value end
	return base
end
expect(Timeline.IsIntroPending(INTRO, OPENING, snapshot({})), "A pending intro holds the screen")
expect(Timeline.IsIntroPending(INTRO, OPENING, snapshot({ introState = "Idle" })), "An idle intro holds the screen")
local unpublished = snapshot({})
unpublished.introState = nil
expect(Timeline.IsIntroPending(INTRO, OPENING, unpublished), "An unpublished intro holds the screen")
local noPhase = snapshot({})
noPhase.phase = nil
expect(Timeline.IsIntroPending(INTRO, OPENING, noPhase), "Blackout not yet published still holds")
noPhase.introState = "Playing"
expect(not Timeline.IsIntroPending(INTRO, OPENING, noPhase), "A started intro lets go even before the phase arrives")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ introState = "Playing" })), "A started intro lets the screen go")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ introState = "Off" })), "No intro lets the screen go")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ introState = "Finished" })), "A finished intro lets the screen go")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ phase = "CollectPickaxes" })), "A later phase lets the screen go")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ runState = "Waiting" })), "Only an active run holds")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ participant = false })), "A late arrival isn't held")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ rejoining = true })), "A rejoining player isn't held")
expect(not Timeline.IsIntroPending(INTRO, OPENING, snapshot({ alive = false })), "A dead player isn't held")
print(string.format("PASS loading screen timeline, layout, stars, shooting stars, tips and status (%d assertions)", checks))
`;
const output = path.resolve("tmp/onboarding/loading-screen-tests.luau");
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, body.replace("local CONFIG: any = {", "local CONFIG: any = {"));
const result = spawnSync(path.resolve("tmp/class-integration/luau-cli/luau.exe"), [output], { encoding: "utf8" });
process.stdout.write(result.stdout || "");
process.stderr.write(result.stderr || "");
if (result.error) throw result.error;
assert.equal(result.status, 0, "Loading screen timeline tests failed");
console.log("PASS loading screen contracts: bootstrap props, input blocking, tween-only motion, shooting-star gradients/cleanup/reduced motion, old look retired");

// Run the bootstrap's real CoreGui suppress/restore against a StarterGui double.
function bootstrapChunk(startText, endText) {
  const start = bootstrap.indexOf(startText);
  assert(start >= 0, `Missing bootstrap ${startText}`);
  const end = bootstrap.indexOf(endText, start);
  assert(end >= 0, `Unclosed bootstrap ${startText}`);
  return bootstrap.slice(start, end + endText.length);
}
const coreGuiSource = [
  bootstrapChunk("local GAME_OWNED_CORE_GUI_TYPES", "\n}\n"),
  bootstrapChunk("local coreGuiStates", "\n"),
  bootstrapChunk("local topbarWasEnabled", "\n"),
  bootstrapChunk("local function suppressCoreGui()", "\nend\n"),
  bootstrapChunk("local function restoreCoreGui()", "\nend\n"),
].join("\n");
const coreGuiBody = `--!strict
local checks = 0
local function expect(value: boolean, message: string): ()
	checks += 1
	assert(value, message)
end
local CoreGuiType: any = {}
local items: { string } = {}
for _, name in { "PlayerList", "Health", "Backpack", "Chat", "All", "EmotesMenu", "SelfView", "Captures" } do
	CoreGuiType[name] = "CoreGuiType." .. name
	table.insert(items, CoreGuiType[name])
end
function CoreGuiType.GetEnumItems(_self: any): { string }
	return items
end
local Enum: any = { CoreGuiType = CoreGuiType }
local enabled: { [string]: boolean } = {}
local core: { [string]: any } = { TopbarEnabled = true }
local StarterGui: any = {}
function StarterGui.GetCoreGuiEnabled(_self: any, coreGuiType: string): boolean
	return enabled[coreGuiType]
end
function StarterGui.SetCoreGuiEnabled(_self: any, coreGuiType: string, value: boolean): ()
	if coreGuiType == CoreGuiType.All then
		for name in enabled do
			enabled[name] = value
		end
	else
		enabled[coreGuiType] = value
	end
end
function StarterGui.GetCore(_self: any, name: string): any
	return core[name]
end
function StarterGui.SetCore(_self: any, name: string, value: any): ()
	core[name] = value
end
for _, coreGuiType in items do
	if coreGuiType ~= CoreGuiType.All then
		enabled[coreGuiType] = true
	end
end
enabled[CoreGuiType.SelfView] = false
${coreGuiSource}
-- First frame: the loader snapshots Roblox's defaults (Health on) and hides everything.
suppressCoreGui()
for coreGuiType, value in enabled do
	expect(value == false, coreGuiType .. " stays hidden while loading")
end
expect(core.TopbarEnabled == false, "Topbar stays hidden while loading")
-- Controllers disable their replaced elements during Init; the keep-hidden loop repeats.
StarterGui:SetCoreGuiEnabled(CoreGuiType.Backpack, false)
StarterGui:SetCoreGuiEnabled(CoreGuiType.Health, false)
suppressCoreGui()
-- Dismissal (normal, readiness timeout and failsafe all share restoreCoreGui).
restoreCoreGui()
expect(enabled[CoreGuiType.Health] == false, "Dismissal must not re-enable Roblox's health bar")
expect(enabled[CoreGuiType.Backpack] == false, "Dismissal must not re-enable Roblox's Backpack")
for _, name in { "PlayerList", "Chat", "EmotesMenu", "Captures" } do
	expect(enabled[CoreGuiType[name]] == true, name .. " returns to its first-frame state")
end
expect(enabled[CoreGuiType.SelfView] == false, "Elements that started disabled stay disabled")
expect(core.TopbarEnabled == true, "Topbar returns to its first-frame state")
print(string.format("PASS loading screen CoreGui restore keeps game-owned Backpack and Health off (%d assertions)", checks))
`;
const coreGuiOutput = path.resolve("tmp/onboarding/loading-screen-coregui-tests.luau");
fs.writeFileSync(coreGuiOutput, coreGuiBody);
const coreGuiResult = spawnSync(path.resolve("tmp/class-integration/luau-cli/luau.exe"), [coreGuiOutput], { encoding: "utf8" });
process.stdout.write(coreGuiResult.stdout || "");
process.stderr.write(coreGuiResult.stderr || "");
if (coreGuiResult.error) throw coreGuiResult.error;
assert.equal(coreGuiResult.status, 0, "Loading screen CoreGui restore tests failed");
