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
assert(!/RenderStepped|Heartbeat|BindToRenderStep/.test(view), "Loading motion must use tweens, not frame hooks");
assert(view.includes('"Bounce"') || loadingConfig.includes('STYLE = "Bounce"'), "The tip dot pops with Bounce easing");
assert(!/SURFACE OPERATIONS|RobotoMono|BACKGROUND_IMAGE/.test(view + screen + loadingConfig), "Old Mission Control loading look must stay gone");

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
expect(Timeline.NextTip(CONFIG, 1) == 2 and Timeline.NextTip(CONFIG, #CONFIG.TIPS) == 1, "Tips wrap around")

-- Minimum sequence: full length when loading, shortened once ready, done at the weight.
expect(near(Timeline.RemainingSequenceSeconds(CONFIG, 0, false), CONFIG.SEQUENCE_SECONDS), "Full sequence while loading")
expect(near(Timeline.RemainingSequenceSeconds(CONFIG, 0, true), CONFIG.SEQUENCE_SECONDS * CONFIG.READY_TIMING_SCALE), "Ready speeds up the sequence")
expect(Timeline.RemainingSequenceSeconds(CONFIG, CONFIG.SEQUENCE_PROGRESS_WEIGHT, false) == 0, "Nothing left at the weight")

-- Status copy.
expect(Timeline.StatusText(CONFIG, 0) == string.format(CONFIG.STATUS_FORMAT, CONFIG.STATUS_LOADING_TEXT, 0), "Loading status")
expect(Timeline.StatusText(CONFIG, 0.625) == string.format(CONFIG.STATUS_FORMAT, CONFIG.STATUS_LOADING_TEXT, 62), "Percent rounds down")
expect(Timeline.StatusText(CONFIG, 1) == string.format(CONFIG.STATUS_FORMAT, CONFIG.STATUS_READY_TEXT, 100), "Ready status at 100%")
expect(Timeline.Tracked("AB", 2) == "A" .. utf8.char(0x200A) .. utf8.char(0x200A) .. "B", "Hair-space tracking")
print(string.format("PASS loading screen timeline, layout, stars, tips and status (%d assertions)", checks))
`;
const output = path.resolve("tmp/onboarding/loading-screen-tests.luau");
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, body.replace("local CONFIG: any = {", "local CONFIG: any = {"));
const result = spawnSync(path.resolve("tmp/class-integration/luau-cli/luau.exe"), [output], { encoding: "utf8" });
process.stdout.write(result.stdout || "");
process.stderr.write(result.stderr || "");
if (result.error) throw result.error;
assert.equal(result.status, 0, "Loading screen timeline tests failed");
console.log("PASS loading screen contracts: bootstrap props, input blocking, tween-only motion, old look retired");
