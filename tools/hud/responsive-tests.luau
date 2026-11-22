--!strict
-- Appended to the shared HUD engine doubles by run-responsive-tests.mjs.
local GameConfig: any = {
	RUN_OPENING = {
		PHASES = {
			BLACKOUT = "Blackout",
			COLLECT_PICKAXES = "CollectPickaxes",
			FIRST_CONTACT = "FirstContact",
			RESTORE_GENERATOR = "RestoreGenerator",
			NORMAL_RUN = "NormalRun",
		},
		ATTRIBUTES = { PHASE = "RunOpeningPhase" },
		CONSTRUCTION = { CAMERA = { LOCAL_ACTIVE_ATTRIBUTE = "GeneratorConstructionCameraActive" } },
	},
	GENERATOR = { VISUALS = { STARTUP_POWER_RESTORED_ATTRIBUTE_NAME = "StartupPowerRestored" } },
	RUN = {
		CINEMATIC_ACTIVE_ATTRIBUTE_NAME = "RaidCinematicActive",
		-- HUDConfig.GUIDE reads the run mode since 6d01594 (the infinite-mode guide page).
		MODES = { NORMAL = "Normal", INFINITE = "Infinite" },
		MODE_ATTRIBUTE = "RunMode",
	},
	RAIDS = { PRESENTATION = { CUTSCENE = { LOCAL_ACTIVE_ATTRIBUTE_NAME = "RaidCutsceneActive" } } },
	CRAFTING = {
		ACTIVE_ATTRIBUTE_NAME = "CraftingActive",
		PRESENTATION_ATTRIBUTE_NAME = "CraftingPresentationActive",
		OUTPUT_INTERACTION_ATTRIBUTE_NAME = "CraftingOutputInteractionActive",
	},
}
-- LOAD_PRODUCTION_CONFIG

-- AbsolutePosition space puts its origin under the top bar; GetInsetArea(None).Min is the
-- screen's top-left in that space and TopbarInset is measured from the screen top.
local GuiService: any = Instance.new("GuiService")
local fullscreenArea: any = nil
local insetQueries = 0
function GuiService:GetInsetArea(insets: any): any
	expect(insets == Enum.ScreenInsets.None, "Top-bar math reads the fullscreen inset area")
	insetQueries += 1
	return fullscreenArea
end
local function setTopbar(height: number, screenTop: number): ()
	fullscreenArea = { Min = Vector2.new(0, screenTop), Max = Vector2.new(4000, 4000) }
	GuiService.TopbarInset = { Min = Vector2.new(0, 0), Max = Vector2.new(4000, height) }
	advance(0)
end
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	Vector2 = Vector2,
	UDim = UDim,
	UDim2 = UDim2,
	task = task,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "GuiService" then
				return GuiService
			elseif name == "ReplicatedStorage" then
				return moduleToken("ReplicatedStorage")
			end
			error("Unexpected service in HUD responsive tests: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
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

local rulesReport = environment.require("ResponsiveUIRulesTests").Run()
expect(rulesReport.casesTested > 0, "ResponsiveUIRulesTests ran")
local HUDConfig = environment.require("HUDConfig")
local HUDResponsive = environment.require("HUDResponsive")
local CONFIG = HUDConfig.RESPONSIVE
local PHONE_SCALE = GameConfig.HUD.PHONE_HUD_SCALE

local root: any = nil
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
local function changeRoot(nextRoot: any): ()
	root = nextRoot
	Controller.Changed:Fire()
	advance(0)
end
local function near(actual: number, expected: number, tolerance: number, message: string): ()
	expect(
		math.abs(actual - expected) <= tolerance,
		message .. " expected " .. tostring(expected) .. " got " .. tostring(actual)
	)
end
local function makeHud(): (any, any)
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUD"
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.FullscreenExtension
	-- Studio's authored Main: full size, centered.
	local main = child(gui, "Frame", "Main")
	main.Size = UDim2.fromScale(1, 1)
	main.Position = UDim2.fromScale(0.5, 0.5)
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	-- DayClockH is built by HUDClock at runtime, before or after HUDResponsive binds.
	for _, name in { "HotBar", "Bars", "DayClockH", "CrewmatesH", "ButtonsH" } do
		child(main, "Frame", name)
	end
	return gui, main
end
local function setScreen(gui: any, x: number, y: number, width: number, height: number): ()
	gui.AbsolutePosition = Vector2.new(x, y)
	gui.AbsoluteSize = Vector2.new(width, height)
	advance(0)
end
-- Whole-pixel rounding (shift rounded up, centered Position rounded) can leave the band up to ~1.5 px low.
local BAND_SLACK_PIXELS = 2
-- Where the engine would put Main's top band and bottom edge for the current Size/Position.
local function geometry(gui: any, main: any): (number, number)
	local size, origin = gui.AbsoluteSize, gui.AbsolutePosition
	local height = size.Y * main.Size.Y.Scale + main.Size.Y.Offset
	local top = origin.Y + size.Y * main.Position.Y.Scale + main.Position.Y.Offset - main.AnchorPoint.Y * height
	return top + height * CONFIG.TOP_BAND_TOP_SCALE, top + height
end
local function topbarBottom(): number
	return GuiService.TopbarInset.Max.Y + fullscreenArea.Min.Y
end
local function expectAuthored(main: any, message: string): ()
	expect(
		main.Size.X.Scale == 1
			and main.Size.X.Offset == 0
			and main.Size.Y.Scale == 1
			and main.Size.Y.Offset == 0
			and main.Position.X.Scale == 0.5
			and main.Position.X.Offset == 0
			and main.Position.Y.Scale == 0.5
			and main.Position.Y.Offset == 0,
		message
	)
end
local function expectCompatibility(gui: any, value: any, message: string): ()
	expect(
		gui.SafeAreaCompatibility == value,
		message .. " expected " .. tostring(value) .. " got " .. tostring(gui.SafeAreaCompatibility)
	)
end
local EXTENDED = Enum.SafeAreaCompatibility.FullscreenExtension
local SAFE_AREA_ONLY = Enum.SafeAreaCompatibility.None
local function scaleOf(main: any, name: string): any
	return main:FindFirstChild(name):FindFirstChild(CONFIG.SCALE_NAME)
end
local function expectScales(main: any, value: number, message: string): ()
	for _, name in CONFIG.SCALED_PIECES do
		local scale = scaleOf(main, name)
		expect(scale ~= nil and scale:IsA("UIScale") and scale.Scale == value, message .. " " .. name)
	end
	for _, name in { "CrewmatesH", "ButtonsH" } do
		expect(scaleOf(main, name) == nil, message .. " leaves " .. name .. " unscaled")
	end
end

setTopbar(58, -58)
local gui, main = makeHud()
local guiChildren = 0
gui.ChildAdded:Connect(function(_child: any): ()
	guiChildren += 1
end)
setScreen(gui, 0, -58, 1920, 1080)
local stop = HUDResponsive.Start(Controller)
expectAuthored(main, "No root leaves Main untouched")
expect(scaleOf(main, "HotBar") == nil, "No root adds no scales")
expectCompatibility(gui, EXTENDED, "No root leaves the HUD's safe-area compatibility")
changeRoot(main)
-- Main is never stretched over the notch, so its geometry is the same at every top-bar shift.
expectCompatibility(gui, SAFE_AREA_ONLY, "Bound HUD keeps Main in the device safe area")
expectScales(main, 1, "1080p keeps the authored size")
expectAuthored(main, "1080p already clears the top bar, so Main is unchanged")
expect(insetQueries > 0, "Top-bar fit ran")

setScreen(gui, 0, -58, 1366, 768)
expectScales(main, 1, "768p is not a phone")
local band, bottom = geometry(gui, main)
expect(
	band >= topbarBottom() and band < topbarBottom() + BAND_SLACK_PIXELS,
	"768p moves the top Lines just below the top bar"
)
near(bottom, -58 + 768, 1, "768p keeps Main's bottom edge")
expect(main.Size.Y.Offset < 0 and main.Size.Y.Offset == math.floor(main.Size.Y.Offset), "Shift is whole pixels")

-- Landscape phone: device safe area is narrower than the screen, top bar 48 px.
setTopbar(48, -48)
setScreen(gui, 59, -48, 734, 372)
expectScales(main, PHONE_SCALE, "Phone enlarges")
band, bottom = geometry(gui, main)
expect(
	band >= topbarBottom() and band < topbarBottom() + BAND_SLACK_PIXELS,
	"Phone moves the top Lines below the top bar"
)
near(bottom, -48 + 372, 1, "Phone keeps Main's bottom edge")
local phoneShift = -main.Size.Y.Offset
expect(phoneShift > 0, "Phone shifts Main down")
-- Same screen in screen-top coordinates must give the same shift.
setTopbar(48, 0)
setScreen(gui, 59, 0, 734, 372)
expect(-main.Size.Y.Offset == phoneShift, "Shift does not depend on where the coordinate origin sits")
setScreen(gui, 0, 0, 932, 430)
expectScales(main, PHONE_SCALE, "Pro Max landscape counts as a phone")

-- Top bar hidden: nothing to clear, so Main returns to the exact authored size.
setTopbar(0, 0)
expectAuthored(main, "Without a top bar Main is unchanged")
expectCompatibility(gui, SAFE_AREA_ONLY, "A zero shift does not hand Main back to the fullscreen extension")
setTopbar(48, -48)
setScreen(gui, 59, -48, 734, 372)
expect(main.Size.Y.Offset < 0, "Top-bar change re-applies the shift")
setScreen(gui, 0, -48, 0, 0)
expectScales(main, 1, "Zero-size screen falls back to scale 1")
setScreen(gui, 59, -48, 734, 372)

-- A HotBar that arrives later still gets the phone scale; a second pass does not duplicate it.
local lateBar = main:FindFirstChild("HotBar")
lateBar.Parent = nil
local replacementBar = child(main, "Frame", "HotBar")
local lateScale = replacementBar:FindFirstChild(CONFIG.SCALE_NAME)
expect(lateScale ~= nil and lateScale.Scale == PHONE_SCALE, "Late HotBar gets the phone scale")
Controller.Changed:Fire()
advance(0)
local count = 0
for _, item in replacementBar:GetChildren() do
	if item.Name == CONFIG.SCALE_NAME then
		count += 1
	end
end
expect(count == 1, "Refresh does not add a second scale")

-- Root replacement restores the old Main and drops its scales.
local secondGui, second = makeHud()
setScreen(secondGui, 59, -48, 734, 372)
local oldScales = { scaleOf(main, "Bars"), lateScale }
changeRoot(second)
expectAuthored(main, "Root replacement restores the old Main")
expectCompatibility(gui, EXTENDED, "Root replacement restores the old HUD's compatibility")
expectCompatibility(secondGui, SAFE_AREA_ONLY, "Replacement HUD keeps Main in the device safe area")
for _, scale in oldScales do
	expect(scale._destroyed, "Root replacement destroys the old scales")
end
expectScales(second, PHONE_SCALE, "Replacement root is fitted")
expect(gui:GetPropertyChangedSignal("AbsoluteSize"):Count() == 0, "Root replacement drops old screen listeners")
setScreen(gui, 0, -58, 1920, 1080)
expect(second.Size.Y.Offset < 0, "Old screen changes do not touch the new root")

-- A root outside a ScreenGui is ignored.
local orphan = Instance.new("Frame")
orphan.Size = UDim2.fromScale(1, 1)
changeRoot(orphan)
expectAuthored(second, "Unbinding restores Main")
expectCompatibility(secondGui, EXTENDED, "Unbinding restores the HUD's compatibility")
expect(orphan.Size.Y.Offset == 0 and orphan:FindFirstChild(CONFIG.SCALE_NAME) == nil, "Orphan root is left alone")
changeRoot(second)
expect(second.Size.Y.Offset < 0, "Rebinding re-applies the fit")
expectCompatibility(secondGui, SAFE_AREA_ONLY, "Rebinding re-applies the safe-area compatibility")

stop()
expectAuthored(second, "Stop restores Main")
expectCompatibility(secondGui, EXTENDED, "Stop restores the HUD's compatibility")
expect(scaleOf(second, "HotBar") == nil and scaleOf(second, "Bars") == nil, "Stop removes the scales")
expect(
	Controller.Changed:Count() == 0
		and GuiService:GetPropertyChangedSignal("TopbarInset"):Count() == 0
		and secondGui:GetPropertyChangedSignal("AbsoluteSize"):Count() == 0
		and secondGui:GetPropertyChangedSignal("AbsolutePosition"):Count() == 0
		and second.ChildAdded:Count() == 0,
	"Stop disconnects every listener"
)
setTopbar(58, -58)
expectAuthored(second, "Stopped view ignores top-bar changes")
expect(guiChildren == 0, "Nothing is parented directly under the HUD ScreenGui")
print("PASS " .. tostring(assertions) .. " HUD responsive layout checks")
