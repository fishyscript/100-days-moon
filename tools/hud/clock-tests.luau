--!strict
-- Appended to the shared hotbar engine doubles by run-clock-tests.mjs.
local localPlayer = Instance.new("Player")
local workspace = Instance.new("Workspace")
function workspace:GetServerTimeNow(): number
	return clockNow
end
-- DayNightController writes ClockTime; the clock's sky icon reads it.
local lighting = Instance.new("Lighting")
lighting.ClockTime = 12
-- The doubles have no text engine; tests set TextBounds by hand.
local ClockInstance = {
	new = function(class: string): any
		local instance = Instance.new(class)
		if class == "TextLabel" then
			instance.TextBounds = Vector2.new(0, 0)
		end
		return instance
	end,
}
-- HUDClock reads only this key of GameConfig.METEOR (MeteorConfig).
GameConfig.METEOR = { STATE = { ACTIVE_WORKSPACE_ATTRIBUTE = "MeteorShowerActive" } }
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local environment: any = setmetatable({
	Instance = ClockInstance,
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim2 = UDim2,
	Vector2 = Vector2,
	Font = {
		new = function(family: string, weight: any): any
			return { Family = family, Weight = weight }
		end,
	},
	Color3 = {
		fromRGB = function(r: number, g: number, b: number): any
			return { R = r, G = g, B = b }
		end,
	},
	task = task,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "Workspace" then
				return workspace
			elseif name == "Lighting" then
				return lighting
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return {
					Shared = {
						Config = { HUDConfig = "HUDConfig", GameConfig = "GameConfig" },
						Modules = {
							DayClockRules = "DayClockRules",
							RaidWarningRules = "RaidWarningRules",
							RunOpeningPresentationRules = "RunOpeningPresentationRules",
						},
					},
				}
			end
			error("Unexpected service in the day clock: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
local warnings: { string } = {}
environment.warn = function(message: string): ()
	table.insert(warnings, message)
end
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local loaded, message = loadstring(assert(sources[name], "Missing production source: " .. name), "@" .. name)
	assert(loaded, message)
	setfenv(loaded, environment)
	local result = loaded()
	modules[name] = result
	return result
end
local HUDConfig = environment.require("HUDConfig")
local HUDClock = environment.require("HUDClock")
local CONFIG = HUDConfig.DAY_CLOCK
local DAY = HUDConfig.DAY
local ENDS_AT = CONFIG.DAY_ENDS_AT_ATTRIBUTE
local OPENING = GameConfig.RUN_OPENING
local PRESENTATION = GameConfig.ONBOARDING_PRESENTATION
local DELAY = PRESENTATION.DAY_COUNTER_DELAY_SECONDS
local PHASE = OPENING.ATTRIBUTES.PHASE
local REVISION = OPENING.ATTRIBUTES.DAY_ONE_REVISION
local COMPLETED_REVISION = PRESENTATION.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME
local COMPLETED_AT = PRESENTATION.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME
local REDUCED = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
expect(ENDS_AT == "DayEndsAt", "The clock reads GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE")

local function makeRoot(): any
	local main = Instance.new("Frame")
	main.Name = "Main"
	local days = child(main, "Frame", DAY.NAME)
	days.ZIndex = 2
	local title = child(days, "TextLabel", "T")
	title.Text = "DAY"
	title.FontFace = "TitleFont"
	title.TextColor3 = "TitleColor"
	title.ZIndex = 3
	local number = child(days, "TextLabel", DAY.NUMBER_NAME)
	number.Text = "001"
	number.FontFace = "NumberFont"
	number.TextColor3 = "NumberColor"
	number.ZIndex = 4
	return main
end
local function clockOf(main: any): any
	return main:FindFirstChild(CONFIG.NAME)
end
local function timeOf(main: any): any
	return clockOf(main):FindFirstChild(CONFIG.TIME_NAME)
end

local root: any = nil
local registered: { [any]: string } = {}
local registrations = 0
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(group == "clock", "The clock registers its own group")
	expect(root ~= nil and piece.Parent == root and piece.Name == CONFIG.NAME, "Register Main's clock only")
	expect(registered[piece] == nil, "Never register the same clock twice")
	registered[piece] = group
	registrations += 1
	piece.Visible = true
	return function(): ()
		registered[piece] = nil
		piece.Visible = false
	end
end
local function changeRoot(nextRoot: any): ()
	root = nextRoot
	Controller.Changed:Fire()
	advance(0)
end
local function worldValue(attribute: string, value: any): ()
	workspace:SetAttribute(attribute, value)
	advance(0)
end
local function expectShown(main: any, message: string): ()
	expect(registered[clockOf(main)] == "clock", message .. ": registered")
	expect(clockOf(main).Visible, message .. ": visible")
end
local function expectHidden(main: any, message: string): ()
	expect(registered[clockOf(main)] == nil, message .. ": not registered")
	expect(not clockOf(main).Visible, message .. ": hidden")
end
local function pendingJobs(): number
	local count = 0
	for _, job in scheduled do
		if not job.cancelled then
			count += 1
		end
	end
	return count
end
local function tweensOn(instance: any): number
	local count = 0
	for _, tween in TweenService.created do
		if tween.instance == instance then
			count += 1
		end
	end
	return count
end

localPlayer:SetAttribute(REDUCED, true)

-- Building in the day counter's style.
local stop = HUDClock.Start(Controller)
expect(type(stop) == "function", "Start returns cleanup")
local first = makeRoot()
changeRoot(first)
local clock = clockOf(first)
expect(clock ~= nil and clock.ClassName == "Frame", "Builds DayClockH in Main")
expect(clock.Size.Y.Scale == CONFIG.HEIGHT_SCALE, "Height follows Main")
expect(math.abs(clock.Size.X.Scale - CONFIG.HEIGHT_SCALE * CONFIG.ASPECT_RATIO) < 1e-9, "Width keeps the aspect")
expect(clock.SizeConstraint == Enum.SizeConstraint.RelativeYY, "Both axes follow Main's height")
expect(
	clock.Position.X.Scale == CONFIG.POSITION_X_SCALE and clock.Position.Y.Scale == CONFIG.POSITION_Y_SCALE,
	"Sits under the left top line"
)
expect(clock.ZIndex == 2, "Takes the day counter's ZIndex")
local title = clock:FindFirstChild(CONFIG.TITLE_NAME)
expect(title.Text == CONFIG.TITLE_TEXT, "Title reads NEXT DAY")
expect(title.FontFace == "TitleFont" and title.TextColor3 == "TitleColor", "Title copies the DAY label")
expect(title.ZIndex == 3, "Title copies the DAY label's ZIndex")
expect(timeOf(first).FontFace == "NumberFont" and timeOf(first).TextColor3 == "NumberColor", "Time copies DaysT")
expect(title.TextXAlignment == Enum.TextXAlignment.Left, "Left aligned")
expectHidden(first, "No phase or end time")
expect(registrations == 0, "Nothing registers before the run")
expect(pendingJobs() == 0, "Nothing polls before the run")

-- Counting down a later day.
worldValue(PHASE, OPENING.PHASES.NORMAL_RUN)
worldValue(DAY.CURRENT_DAY_ATTRIBUTE, 2)
expectHidden(first, "No end time")
worldValue(ENDS_AT, clockNow + 30)
expectShown(first, "Day 2 counting down")
expect(timeOf(first).Text == "0:30", "Starts at the full day")
expect(pendingJobs() == 1, "One wake per shown second")
advance(0.999)
expect(timeOf(first).Text == "0:30", "Holds until the second passes")
advance(0.001)
expect(timeOf(first).Text == "0:29", "Drops on the second")
advance(18.5)
expect(timeOf(first).Text == "0:11", "Part seconds round up")
expect(pendingJobs() == 1, "Still one wake")
-- The day before a raid counts down to it, in red; it goes back once the raid day starts.
local WARNING_CYCLES = GameConfig.RAIDS.WARNING.CYCLES_ATTRIBUTE_NAME
worldValue(WARNING_CYCLES, 0)
local raidTitle = clockOf(first):FindFirstChild(CONFIG.TITLE_NAME)
expect(raidTitle.Text == CONFIG.RAID_TITLE_TEXT, "The day before a raid reads RAID IN")
expect(timeOf(first).TextColor3 ~= "NumberColor", "The raid countdown turns red")
expect(timeOf(first).Text == "0:11", "The raid countdown keeps the time")
worldValue(WARNING_CYCLES, 1)
expect(raidTitle.Text == CONFIG.TITLE_TEXT, "Other days read NEXT DAY")
expect(timeOf(first).TextColor3 == "NumberColor", "Other days keep the day counter's colour")
worldValue(WARNING_CYCLES, nil)
expect(raidTitle.Text == CONFIG.TITLE_TEXT, "No raid coming reads NEXT DAY")
-- A running raid stops the day (docs/specs/generator-health-and-oxygen-bubble.md): DayCycle
-- zeroes DayEndsAt and publishes the frozen time; the clock reads RAID and doesn't count.
local savedEndsAt = workspace:GetAttribute(CONFIG.DAY_ENDS_AT_ATTRIBUTE)
worldValue(CONFIG.DAY_TIME_REMAINING_ATTRIBUTE, 11)
worldValue(CONFIG.DAY_ENDS_AT_ATTRIBUTE, 0)
worldValue(CONFIG.DAY_PAUSED_ATTRIBUTE, true)
expect(raidTitle.Text == CONFIG.PAUSED_TITLE_TEXT, "A running raid reads RAID")
expect(timeOf(first).Text == "0:11", "The paused clock shows the time the day stopped at")
expect(timeOf(first).TextColor3 ~= "NumberColor", "The paused clock is red")
expect(pendingJobs() == 0, "A paused clock schedules no wake")
advance(5)
expect(timeOf(first).Text == "0:11", "The paused clock doesn't count")
worldValue(CONFIG.DAY_ENDS_AT_ATTRIBUTE, savedEndsAt + 5)
worldValue(CONFIG.DAY_PAUSED_ATTRIBUTE, false)
expect(raidTitle.Text == CONFIG.TITLE_TEXT, "After the raid the clock reads NEXT DAY again")
expect(timeOf(first).Text == "0:11" and pendingJobs() == 1, "The day resumes where it stopped")
expect(timeOf(first).TextColor3 == "NumberColor", "The resumed clock is back to its colour")
advance(1)
expect(timeOf(first).Text == "0:10", "Final seconds")
expect(timeOf(first):FindFirstChild(HUDConfig.MOTION.SCALE_NAME) == nil, "Reduced motion makes no pulse")
localPlayer:SetAttribute(REDUCED, false)
advance(1)
expect(timeOf(first).Text == "0:09", "Counting on")
local scale = timeOf(first):FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
expect(scale ~= nil and scale.ClassName == "UIScale", "The pulse scales the time")
expect(tweensOn(scale) == 1, "One pulse per second")
local pulse = TweenService.created[#TweenService.created]
expect(pulse.props.Scale == HUDConfig.MOTION.CLOCK_TICK.SCALE, "Pulses to the tick scale")
expect(pulse.info.Reverses == true, "The pulse returns to 1")
advance(9)
expect(timeOf(first).Text == "0:00", "Reaches 0:00")
-- Let the last pulse's tween finish; the clock itself schedules nothing at 0:00.
advance(1)
expect(pendingJobs() == 0, "Stops waking at 0:00")
advance(2)
expect(timeOf(first).Text == "0:00", "Holds at 0:00 until the next day")
expectShown(first, "Waiting for the next day")
local pulsesBefore = tweensOn(scale)
worldValue(DAY.CURRENT_DAY_ATTRIBUTE, 3)
worldValue(ENDS_AT, clockNow + 30)
expect(timeOf(first).Text == "0:30", "A new day resets the clock")
expect(tweensOn(scale) == pulsesBefore, "A reset doesn't pulse")
worldValue(ENDS_AT, 0)
worldValue(ENDS_AT, clockNow + 5)
expect(timeOf(first).Text == "0:05", "Shows a short day")
expect(tweensOn(scale) == pulsesBefore, "Appearing in the final seconds doesn't pulse")
worldValue(ENDS_AT, clockNow + 8)
expect(timeOf(first).Text == "0:08", "Follows a later end time")
expect(tweensOn(scale) == pulsesBefore, "Moving up doesn't pulse")
advance(1)
expect(timeOf(first).Text == "0:07" and tweensOn(scale) == pulsesBefore + 1, "The next drop pulses")
worldValue(ENDS_AT, clockNow + 30)
localPlayer:SetAttribute(REDUCED, true)

-- When there is no next day.
worldValue(ENDS_AT, 0)
expectHidden(first, "The run ended")
expect(pendingJobs() == 0, "No wake without a day")
for _, value in { 0 / 0, math.huge, -math.huge, "100", true } do
	worldValue(ENDS_AT, value)
	expectHidden(first, "Hostile DayEndsAt " .. tostring(value))
end
worldValue(ENDS_AT, clockNow + 20)
expectShown(first, "Back to a real end time")
worldValue(PHASE, OPENING.PHASES.RESTORE_GENERATOR)
expectHidden(first, "Outside the normal run")
worldValue(PHASE, OPENING.PHASES.NORMAL_RUN)
expectShown(first, "Back in the normal run")

-- Day one arrives with the day counter, after its reveal delay.
worldValue(DAY.CURRENT_DAY_ATTRIBUTE, 1)
expectHidden(first, "Day one before completion")
workspace:SetAttribute(REVISION, 1)
localPlayer:SetAttribute(COMPLETED_REVISION, 1)
localPlayer:SetAttribute(COMPLETED_AT, clockNow)
-- Half-second end time, so the per-second wakes never land on the reveal by chance.
worldValue(ENDS_AT, clockNow + 30.5)
expectHidden(first, "Day one inside the delay")
advance(DELAY - 0.01)
expectHidden(first, "Just before the delay")
advance(0.01)
expectShown(first, "Exactly at the delay")
expect(timeOf(first).Text == string.format("0:%02d", math.ceil(30.5 - DELAY)), "Day one shows its time left")

-- An artist-built clock is used, not replaced.
local artist = makeRoot()
local authored = child(artist, "Frame", CONFIG.NAME)
local authoredTime = child(authored, "TextLabel", CONFIG.TIME_NAME)
authoredTime.Text = "ARTIST"
authoredTime.TextBounds = Vector2.new(0, 0)
changeRoot(artist)
expect(clock._destroyed, "Changing Main destroys the built clock")
expect(clockOf(first) == nil, "The old Main keeps no clock")
expect(clockOf(artist) == authored, "Uses the artist's DayClockH")
expect(
	#authored:GetChildren() == 2 and authored:FindFirstChild(CONFIG.STATUS_ICONS.NAME) ~= nil,
	"Adds no labels to the artist's frame, only the status icons"
)
expectShown(artist, "Artist clock")
expect(authoredTime.Text ~= "ARTIST", "Writes the time into the artist's label")

-- An artist frame without its time label turns the clock off rather than doubling it.
local incomplete = makeRoot()
child(incomplete, "Frame", CONFIG.NAME)
local warningsBefore = #warnings
changeRoot(incomplete)
local named = 0
for _, item in incomplete:GetChildren() do
	if item.Name == CONFIG.NAME then
		named += 1
	end
end
expect(named == 1, "No second DayClockH beside an incomplete one")
expect(next(registered) == nil, "An incomplete clock registers nothing")
expect(#warnings == warningsBefore + 1, "An incomplete clock warns once")
changeRoot(incomplete)
expect(#warnings == warningsBefore + 1, "and only once")

-- Clock skew and bad end times.
local skewRoot = makeRoot()
changeRoot(skewRoot)
worldValue(DAY.CURRENT_DAY_ATTRIBUTE, 5)
worldValue(CONFIG.DAY_LENGTH_ATTRIBUTE, 30)
worldValue(ENDS_AT, clockNow + 30.6)
expect(timeOf(skewRoot).Text == "0:30", "Skew never shows more than a day")
worldValue(ENDS_AT, clockNow + 1e17)
expectHidden(skewRoot, "A far-off end time")
expect(pendingJobs() == 0, "A far-off end time doesn't poll")
worldValue(ENDS_AT, clockNow + 20)
expectShown(skewRoot, "A sane end time again")

-- Status icons: a sun or moon from Lighting.ClockTime, and a meteor during a shower.
local ICONS = CONFIG.STATUS_ICONS
local METEOR_ACTIVE = GameConfig.METEOR.STATE.ACTIVE_WORKSPACE_ATTRIBUTE
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end
local skyClock = clockOf(skewRoot)
local row = skyClock:FindFirstChild(ICONS.NAME)
local skyIcon = if row then row:FindFirstChild(ICONS.SKY_NAME) else nil
local meteorIcon = if row then row:FindFirstChild(ICONS.METEOR_NAME) else nil
expect(row ~= nil and skyIcon ~= nil and meteorIcon ~= nil, "The clock builds its status icons")
expect(skyIcon.Image == ICONS.SUN_IMAGE, "Midday shows the sun")
expect(not meteorIcon.Visible and meteorIcon.Image == ICONS.METEOR_IMAGE, "No shower, no meteor")
expect(skyIcon.ZIndex == timeOf(skewRoot).ZIndex, "The icons sit on the time's layer")
lighting.ClockTime = 17.9
advance(0)
expect(skyIcon.Image == ICONS.SUN_IMAGE, "Dusk keeps the sun until it sets")
lighting.ClockTime = ICONS.SUNSET_HOUR
advance(0)
expect(skyIcon.Image == ICONS.MOON_IMAGE, "Sunset brings the moon")
lighting.ClockTime = 0
advance(0)
expect(skyIcon.Image == ICONS.MOON_IMAGE, "A raid night shows the moon")
lighting.ClockTime = 9
advance(0)
expect(skyIcon.Image == ICONS.SUN_IMAGE, "Dawn brings the sun back")
worldValue(METEOR_ACTIVE, true)
expect(meteorIcon.Visible, "A shower shows the meteor")
expect(skyIcon.Image == ICONS.SUN_IMAGE, "The sky icon stays beside it")
worldValue(METEOR_ACTIVE, false)
expect(not meteorIcon.Visible, "It hides when the shower ends")
worldValue(METEOR_ACTIVE, true)

-- They sit just past the time's text, sized from its line (the built label is the frame's width
-- and the part under the title, so 240 x 60 from y = 40 here).
local skyTime = timeOf(skewRoot)
skyClock.AbsoluteSize = Vector2.new(240, 100)
skyTime.TextBounds = Vector2.new(100, 50)
expect(pendingJobs() > 0, "A size change queues a layout rather than running at once")
advance(ICONS.LAYOUT_DELAY_SECONDS)
local side = 60 * ICONS.SIZE_SHARE
expect(
	near(row.Position.X.Scale, (100 + side * ICONS.TEXT_GAP_SHARE) / 240)
		and near(row.Position.Y.Scale, (40 + (60 - side) / 2) / 100),
	"The icons start just past the text, centred on the time's line"
)
expect(
	near(row.Size.X.Scale, side * (2 + ICONS.SPACING_SHARE) / 240) and near(row.Size.Y.Scale, side / 100),
	"The row holds two square icons"
)
skyTime.TextBounds = Vector2.new(120, 50)
advance(ICONS.LAYOUT_DELAY_SECONDS)
expect(near(row.Position.X.Scale, (120 + side * ICONS.TEXT_GAP_SHARE) / 240), "Wider text moves them along")
local settled = row.Position
skyTime.AbsoluteSize = Vector2.new(300, 75)
advance(ICONS.LAYOUT_DELAY_SECONDS)
expect(row.Position == settled, "The final-seconds tick (a scale on the label) doesn't move them")
skyTime.TextXAlignment = Enum.TextXAlignment.Right
skyTime.TextBounds = Vector2.new(100, 50)
advance(ICONS.LAYOUT_DELAY_SECONDS)
expect(near(row.Position.X.Scale, (240 + side * ICONS.TEXT_GAP_SHARE) / 240), "Right-aligned text ends at the edge")
skyTime.TextXAlignment = Enum.TextXAlignment.Left

-- A new clock reads the state as it is.
local iconRoot = makeRoot()
changeRoot(iconRoot)
local freshRow = clockOf(iconRoot):FindFirstChild(ICONS.NAME)
expect(freshRow:FindFirstChild(ICONS.METEOR_NAME).Visible, "A rebuilt clock shows a shower already running")
expect(freshRow:FindFirstChild(ICONS.SKY_NAME).Image == ICONS.SUN_IMAGE, "and the sky as it is")
worldValue(METEOR_ACTIVE, false)
expect(skewRoot:FindFirstChild(CONFIG.NAME) == nil or row._destroyed, "The old clock's icons went with it")

-- A lost clock is rebuilt.
local second = makeRoot()
changeRoot(second)
expect(authoredTime.Text == "ARTIST", "Leaving restores the artist's text")
expect(authored:FindFirstChild(CONFIG.STATUS_ICONS.NAME) == nil, "Leaving removes the icons from the artist's frame")
expect(registered[authored] == nil, "Leaving unregisters the artist's clock")
local built = clockOf(second)
built.Parent = nil
advance(0)
local rebuilt = clockOf(second)
expect(rebuilt ~= nil and rebuilt ~= built, "A removed clock is rebuilt")
expect(built._destroyed, "The removed clock is destroyed")
expectShown(second, "The rebuilt clock")

-- Cleanup.
stop()
expect(pendingJobs() == 0, "Cleanup cancels the wake")
expect(clockOf(second) == nil, "Cleanup removes the built clock")
expect(next(registered) == nil, "Cleanup unregisters")
local before = registrations
worldValue(ENDS_AT, clockNow + 30)
advance(5)
expect(registrations == before, "Nothing runs after cleanup")

print("PASS " .. tostring(assertions) .. " HUD day clock checks")
