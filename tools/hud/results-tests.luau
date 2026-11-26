--!strict
-- Complete production view/store/controller with event-driven engine doubles.
local localPlayer = Instance.new("Player")
local workspace = Instance.new("Workspace")
function workspace:GetServerTimeNow(): number
	return clockNow
end
function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), "Missing fixture child: " .. name)
end
function methods:Fire(...: any): ()
	self.Event:Fire(...)
end
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
}
local function token(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return token(key)
		end,
	})
end
local sent = 0
local FoundationNetwork: any = {
	Packets = {
		RunRecapReady = {
			send = function(value: boolean): ()
				expect(value == true, "Ready payload stays true")
				sent += 1
			end,
		},
	},
}
-- NETWORK_ENUMS
local warnings = {}
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim2 = UDim2,
	Vector2 = Vector2,
	Color3 = Color3,
	task = task,
	workspace = workspace,
	script = token("script"),
	os = {
		clock = function(): number
			return clockNow
		end,
	},
	warn = function(message: string): ()
		table.insert(warnings, message)
	end,
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "Workspace" then
				return workspace
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return token("ReplicatedStorage")
			end
			error("Unexpected service: " .. name)
		end,
	},
}, { __index = getfenv() })
local resultsCursorOpen = false
local CameraModeController = {
	SetResultsOpen = function(open: boolean): ()
		resultsCursorOpen = open
	end,
}
-- Records result cues; SoundCues itself is client audio with no offline engine.
local cuePlays: { string } = {}
local function takeCues(): { [string]: number }
	local played: { [string]: number } = {}
	for _, name in cuePlays do
		played[name] = (played[name] or 0) + 1
	end
	table.clear(cuePlays)
	return played
end
local SoundCues = {
	play = function(name: string, _options: any?): ()
		table.insert(cuePlays, name)
	end,
}
local modules: any = {
	GameConfig = GameConfig,
	FoundationNetwork = FoundationNetwork,
	CameraModeController = CameraModeController,
	SoundCues = SoundCues,
}
for _, name in
	{
		"HUDBanner",
		"HUDHotbar",
		"HUDVitals",
		"HUDDay",
		"HUDClock",
		"HUDNotificationView",
		"HUDHints",
		"HUDPanels",
		"HUDCrewmates",
		"HUDResponsive",
	}
do
	modules[name] = { Start = function(_controller: any): () end }
end
environment.require = function(module: any): any
	local name = if type(module) == "string" then module else module._path
	if modules[name] then
		return modules[name]
	end
	local load, message = loadstring(assert(sources[name], "Missing source: " .. name), "@" .. name)
	assert(load, message)
	setfenv(load, environment)
	local value = load()
	modules[name] = value
	return value
end
local Config = environment.require("HUDConfig")
local Store = environment.require("RunRecapStore")
local States = FoundationNetwork.RunRecapState
local Results = FoundationNetwork.RunResult
local function snapshot(overrides: any?): any
	local value = {
		revision = 1,
		state = States.Saving,
		result = Results.Won,
		dayReached = 100,
		astronautsRescued = 3,
		enemiesDefeated = 1234,
		starDustEarned = 1250,
		starDustBalance = 4310,
		elapsedSeconds = 2538,
		readyCount = 1,
		partySize = 4,
		returnAt = clockNow + 12,
		message = "SYNCING RUN DATA",
	}
	for key, item in overrides or {} do
		value[key] = item
	end
	return value
end
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
local function label(parent: any, name: string, value: string?): any
	local node = child(parent, "TextLabel", name)
	node.Text = value or ""
	node.TextBounds = Vector2.new(60, 16)
	node.TextXAlignment = Enum.TextXAlignment.Center
	local cap = child(node, "UITextSizeConstraint", "UITextSizeConstraint")
	cap.MinTextSize, cap.MaxTextSize = 6, 44
	return node
end
local function makeHUD(width: number, height: number): any
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.AbsoluteSize = "HUD", Vector2.new(width, height)
	local main = child(gui, "Frame", "Main")
	main.AbsoluteSize = gui.AbsoluteSize
	local dim = child(gui, "Frame", "ResultsDimF")
	dim.Visible, dim.BackgroundTransparency = false, 0.45
	local banner = child(gui, "Frame", "ResultBannerF")
	banner.Visible = false
	label(banner, "T")
	child(banner, "ImageLabel", "LineTop")
	child(banner, "ImageLabel", "LineBottom")
	local panel = child(gui, "Frame", "ResultsF")
	panel.Visible, panel.Size = false, UDim2.fromScale(1, 0.55)
	local holder = child(panel, "ImageLabel", "Holder")
	local top = child(holder, "Frame", "Top")
	label(top, "T")
	label(top, "SubT")
	child(top, "ImageLabel", "Arrows")
	local stats = child(holder, "Frame", "StatsH")
	child(stats, "UIListLayout", "UIListLayout")
	local row = child(stats, "ImageLabel", "StatH")
	row.Visible = false
	label(row, "T")
	label(row, "ValueT").TextXAlignment = Enum.TextXAlignment.Right
	child(row, "ImageLabel", "MarkH").Visible = false
	label(holder, "CrewT")
	local status = label(holder, "StatusT")
	status.Visible = false
	child(status, "ImageLabel", "MarkH")
	local bottom = child(holder, "Frame", "BottomH")
	local button = child(bottom, "ImageButton", "ReturnB")
	label(button, "T")
	label(button, "Arrow", "<")
	return gui
end
local gui = makeHUD(1920, 1080)
gui.Parent = playerGui
local Controller = environment.require("HUDController")
local ResultsView = environment.require("HUDResults")
local startResults = ResultsView.Start
local stopResults: (() -> ())? = nil
ResultsView.Start = function(controller: any): () -> ()
	local cleanup = startResults(controller)
	stopResults = cleanup
	return cleanup
end
Controller.Init()
local function part(name: string): any
	return assert(gui:FindFirstChild(name, true), name)
end
local function buttonText(): string
	return part("ReturnB"):FindFirstChild("T").Text
end
local function stat(index: number): any
	return part("StatsH"):FindFirstChild(string.format(Config.RESULTS.ROW_NAME_FORMAT, index))
end
local function update(value: any): ()
	Store.Update(value)
	localPlayer:SetAttribute(Config.ATTRIBUTES.RECAP_VISIBLE, value.state ~= States.Hidden)
	advance(0)
end
local function endRun(result: string): ()
	workspace:SetAttribute("RunState", result)
	advance(0)
end
local function reset(): ()
	Store.Reset()
	localPlayer:SetAttribute(Config.ATTRIBUTES.RECAP_VISIBLE, false)
	workspace:SetAttribute("RunState", "Active")
	advance(0)
end
expect(not part("ResultsF").Visible, "Results start hidden")
update(snapshot())
advance(3)
expect(
	not part("ResultBannerF").Visible and not part("ResultsF").Visible,
	"Early packet waits for RunState to start the banner"
)
takeCues()
endRun("Won")
expect(takeCues().run_won == 1, "A run ending during play plays the win stinger once")
expect(gui.Enabled and not part("Main").Visible, "Controller enables results layer and hides Main")
expect(part("ResultBannerF").Visible and not part("ResultsF").Visible, "Win shows banner first")
expect(part("ResultBannerF"):FindFirstChild("T").Text == "DAY 100 SURVIVED!", "Win banner copy")
expect(not resultsCursorOpen, "Cursor stays with gameplay during the banner")
update(snapshot())
advance(1.99)
expect(not part("ResultsF").Visible, "Early snapshot waits for all two banner seconds")
advance(0.01)
expect(not part("ResultBannerF").Visible and part("ResultsF").Visible, "Banner hands off at two seconds")
expect(resultsCursorOpen, "Panel frees the cursor for the return button")
expect(buttonText() == "Saving Run…" and not part("ReturnB").Interactable, "Saving is disabled")
part("ReturnB").Activated:Fire()
expect(sent == 0 and not Store.RequestReady(), "Saving cannot send readiness even on synthetic activation")
expect(part("ReturnB").ImageTransparency == 0.5, "Disabled button is fifty percent")
expect(not part("CrewT").Visible and not part("StatusT").Visible, "Saving hides crew and retry")
expect(stat(1):FindFirstChild("ValueT").Text == "42:18", "Minute duration formatting")
expect(stat(2):FindFirstChild("ValueT").Text == "3", "Rescue count")
expect(stat(3):FindFirstChild("ValueT").Text == "1,234", "Kill thousands separators")
expect(
	stat(4):FindFirstChild("ValueT").Text == "+1,250" and stat(4):FindFirstChild("MarkH").Visible,
	"Earned coins and dot"
)
expect(stat(5):FindFirstChild("ValueT").Text == "4,310", "Balance separators")
stat(4).AbsolutePosition = Vector2.new(20, 10)
stat(4):FindFirstChild("ValueT").AbsolutePosition = Vector2.new(100, 18)
stat(4):FindFirstChild("ValueT").AbsoluteSize = Vector2.new(80, 20)
stat(4):FindFirstChild("ValueT").TextBounds = Vector2.new(40, 16)
expect(stat(4):FindFirstChild("MarkH").Position.X.Offset == 116, "Coin dot follows the rendered right-aligned value")
part("StatusT").AbsoluteSize = Vector2.new(200, 20)
part("StatusT").TextBounds = Vector2.new(120, 16)
expect(part("StatusT"):FindFirstChild("MarkH").Position.X.Offset == 164, "Retry dot follows centered text bounds")
expect(
	part("ResultsF"):FindFirstChild(Config.MOTION.SCALE_NAME).Scale == Config.MOTION.RESULTS_PANEL.FROM_SCALE,
	"Panel starts at configured pop scale"
)
expect(stat(1).ImageTransparency == 1 and stat(5).ImageTransparency == 1, "Rows start hidden for timed ticks")
advance(0.151)
expect(stat(1).ImageTransparency == 0 and stat(2).ImageTransparency == 1, "First row ticks before second")
advance(0.05)
expect(stat(2).ImageTransparency == 0 and stat(3).ImageTransparency == 1, "Rows stagger by fifty milliseconds")
localPlayer:SetAttribute(Config.MOTION.REDUCED_MOTION_ATTRIBUTE, true)
expect(
	stat(5).ImageTransparency == 0 and part("ResultsF"):FindFirstChild(Config.MOTION.SCALE_NAME).Scale == 1,
	"Mid-motion reduction settles all rows and panel"
)
localPlayer:SetAttribute(Config.MOTION.REDUCED_MOTION_ATTRIBUTE, false)
update(snapshot({ message = "RETRYING DATA LINK" }))
expect(
	buttonText() == "Retrying Save…" and part("StatusT").Visible and not part("CrewT").Visible,
	"Retry Saving status"
)
expect(
	part("StatusT").Text == "Saving Failed — Retrying" and part("StatusT"):FindFirstChild("MarkH").Visible,
	"Retry copy and red dot"
)
update(snapshot({ state = States.Failed }))
expect(buttonText() == "Retrying Save…" and not part("ReturnB").Interactable, "Failed uses retry state")
local deadline = clockNow + 12
update(snapshot({ state = States.Ready, returnAt = deadline, elapsedSeconds = 3723 }))
expect(buttonText() == "Return to Lobby · 12" and part("ReturnB").Interactable, "Ready label and input")
expect(stat(1):FindFirstChild("ValueT").Text == "1:02:03", "Hour duration formatting")
-- With Play Again on, the Play Again button carries the crew count and the lobby-only line hides.
expect(not part("CrewT").Visible and part("CrewT").Text == "Crew Ready 1/4", "Party line hidden by Play Again")
expect(not part("StatusT").Visible, "Retry clears on recovery")
-- Play Again (Same Team): a copy of ReturnB on its left, with the crew's vote count.
local playAgain = part("PlayAgainB")
expect(playAgain ~= nil and playAgain.Visible and playAgain.Interactable, "Play Again shows and takes input when ready")
expect(playAgain:FindFirstChild("T").Text == "Play Again (Same Team)", "Play Again label before any count")
expect(playAgain.Position.X.Scale < part("ReturnB").Position.X.Scale, "Play Again sits left of Return")
workspace:SetAttribute("PlayAgainVotes", 1)
workspace:SetAttribute("PlayAgainRemaining", 3)
expect(playAgain:FindFirstChild("T").Text == "Play Again · 1/3", "Play Again shows the vote count")
localPlayer:SetAttribute("PlayAgainVoted", true)
expect(playAgain:FindFirstChild("T").Text == "Ready 1/3" and not playAgain.Interactable, "Voted reads ready, disabled")
expect(part("ReturnB").Interactable, "A voter can still choose the lobby")
workspace:SetAttribute("PlayAgainClosed", true)
expect(not playAgain.Interactable and not part("ReturnB").Interactable, "A closed vote locks both buttons")
workspace:SetAttribute("PlayAgainClosed", nil)
localPlayer:SetAttribute("PlayAgainVoted", nil)
workspace:SetAttribute("PlayAgainVotes", nil)
workspace:SetAttribute("PlayAgainRemaining", nil)
advance(1)
expect(buttonText() == "Return to Lobby · 11", "Server countdown updates each second")
expect(takeCues().countdown_tick == nil, "The countdown only ticks near its end")
part("ReturnB").Activated:Fire()
part("ReturnB").Activated:Fire()
expect(sent == 1 and Store.IsReadySent(), "Ready sent once for repeated activation")
expect(takeCues().ui_confirm == 1, "Only the accepted ready press confirms")
expect(buttonText() == "Waiting for Crew · 11" and not part("ReturnB").Interactable, "Waiting label and disabled")
update(snapshot({ revision = 2, state = States.Ready, readyCount = 2, returnAt = deadline }))
part("ReturnB").Activated:Fire()
expect(sent == 1 and part("CrewT").Text == "Crew Ready 2/4", "Updates preserve once-per-recap latch")
advance(20)
expect(buttonText() == "Waiting for Crew · 0", "Countdown clamps at zero")
expect(
	takeCues().countdown_tick == environment.require("UIFeedbackConfig").RESULTS.COUNTDOWN_TICK_SECONDS,
	"The last seconds tick once each"
)
update(snapshot({ state = States.Ready, partySize = 1, returnAt = deadline }))
expect(not part("CrewT").Visible, "Solo hides crew")
for _, size in { { 1920, 1080, 594 }, { 1024, 768, 422.4 }, { 844, 390, 340 } } do
	gui.AbsoluteSize = Vector2.new(size[1], size[2])
	advance(0)
	local height = part("ResultsF").Size.Y.Scale * size[2] + part("ResultsF").Size.Y.Offset
	expect(math.abs(height - size[3]) < 0.001, "Viewport height rule")
	local rowText = math.max(Config.RESULTS.TEXT_MIN_SIZE, math.floor(size[3] * Config.RESULTS.ROW_TEXT_SCALE))
	for index = 1, 5 do
		for _, name in { "T", "ValueT" } do
			local cap = stat(index):FindFirstChild(name):FindFirstChildOfClass("UITextSizeConstraint")
			expect(cap.MaxTextSize == rowText, "Rows share one text size per viewport")
		end
	end
end
for _, instance in part("ResultsF"):GetDescendants() do
	if instance:IsA("UITextSizeConstraint") then
		expect(instance.MinTextSize >= 11, "Phone text floor")
	end
	-- Return and the Play Again (Same Team) clone beside it are the only buttons.
	if instance:IsA("GuiObject") and instance.Name ~= "ReturnB" and instance.Name ~= "PlayAgainB" then
		expect(not instance.Active, "Only return and play again capture input")
	end
end
reset()
expect(gui.Enabled and part("Main").Visible and not part("ResultsDimF").Visible, "New run restores Main")
expect(not resultsCursorOpen, "New run returns the cursor to gameplay")
localPlayer:SetAttribute(Config.MOTION.REDUCED_MOTION_ATTRIBUTE, true)
local tweensBefore = #TweenService.created
endRun("Lost")
update(snapshot({ result = Results.Lost, dayReached = 37, state = States.Ready, partySize = 1 }))
expect(part("ResultBannerF").Visible and not part("ResultsF").Visible, "Reduced motion retains banner reading hold")
advance(2)
expect(
	part("Top"):FindFirstChild("T").Text == "RUN LOST" and part("SubT").Text == "Day 37 Reached",
	"Loss title/subtitle"
)
expect(#TweenService.created == tweensBefore, "Reduced motion creates no animation tweens")
expect(
	part("SubT"):FindFirstChildOfClass("UITextSizeConstraint").MinTextSize >= 11,
	"Repeat run keeps phone text floor"
)
for index = 1, 5 do
	expect(stat(index).Visible and stat(index).ImageTransparency == 0, "Reduced rows settle immediately")
end
part("ReturnB").Activated:Fire()
expect(sent == 2, "Next recap can send ready again")
local old = gui
gui = makeHUD(844, 390)
old.Parent = nil
gui.Parent = playerGui
advance(0)
expect(part("ResultsF").Visible and not part("ResultBannerF").Visible, "Replacement root does not replay banner")
part("ReturnB").Activated:Fire()
expect(sent == 2, "Root replacement preserves ready latch")
expect(not old:FindFirstChild("ResultsF").Visible, "Old root hidden")
local missingPanel = part("ResultsF")
missingPanel.Parent = nil
advance(0)
expect(not part("ResultsDimF").Visible, "Incomplete templates hide old presentation")
Controller.Changed:Fire()
Controller.Changed:Fire()
expect(warnings[#warnings] == Config.RESULTS.MISSING_WARNING, "Missing templates warn")
local warningCount = #warnings
missingPanel.Parent = gui
advance(0)
expect(
	part("ResultsF").Visible and #part("StatsH"):GetChildren() == 7,
	"Template repair rebinds exactly five rows without loops"
)
missingPanel.Parent = nil
advance(0)
expect(#warnings == warningCount, "Only one missing-template warning per view")
missingPanel.Parent = gui
advance(0)
reset()
update(snapshot({ state = States.Hidden }))
expect(not Store.RequestReady(), "Hidden cannot send ready")
expect(
	part("SubT"):FindFirstChildOfClass("UITextSizeConstraint").MinTextSize >= 11,
	"Hidden binding retains configured text floor"
)
endRun("Lost")
advance(2)
expect(
	part("ResultsF").Visible and buttonText() == "Saving Run…",
	"Late snapshot still gets a disabled saving panel after banner"
)
expect(stat(1):FindFirstChild("ValueT").Text == "—", "Absent stats use a placeholder")
update(snapshot({
	result = Results.Lost,
	state = States.Ready,
	elapsedSeconds = 0,
	starDustEarned = 0,
	starDustBalance = 1000000,
}))
expect(
	stat(1):FindFirstChild("ValueT").Text == "0:00" and stat(4):FindFirstChild("ValueT").Text == "+0",
	"Zero values format correctly"
)
expect(
	stat(5):FindFirstChild("ValueT").Text == "1,000,000" and part("ReturnB").Interactable,
	"Late snapshot hydrates stats and enables return"
)
reset()
localPlayer:SetAttribute(Config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, true)
expect(not part("Main").Visible, "Results restore still respects cinematic visibility")
localPlayer:SetAttribute(Config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
assert(stopResults)()
expect(#part("StatsH"):GetChildren() == 2, "Cleanup removes only generated rows")
expect(not resultsCursorOpen, "Cleanup releases the results cursor claim")
expect(
	part("SubT"):FindFirstChildOfClass("UITextSizeConstraint").MinTextSize == 6,
	"Final cleanup restores artist text floor"
)
-- A client that starts after the run ended shows results without replaying the stinger.
workspace:SetAttribute("RunState", "Lost")
takeCues()
local joinedStop = startResults(Controller)
advance(0)
expect(takeCues().run_lost == nil, "Results already showing at join stay silent")
joinedStop()
workspace:SetAttribute("RunState", "Active")
advance(0)
update(snapshot({ state = States.Ready }))
endRun("Won")
advance(3)
expect(not part("ResultsF").Visible and not part("ResultBannerF").Visible, "Cleanup disconnects world/store/timers")
-- An infinite run that ended past day 100 reports its day (docs/specs/infinite-mode.md).
workspace:SetAttribute("RunState", "Active")
Store.Reset()
advance(0)
local infiniteStop = startResults(Controller)
workspace:SetAttribute("RunMode", "Infinite")
endRun("Won")
expect(part("ResultBannerF"):FindFirstChild("T").Text == "INFINITE RUN OVER", "Infinite banner copy")
update(snapshot({ result = Results.Won, dayReached = 137, state = States.Ready, partySize = 1 }))
advance(2)
expect(
	part("Top"):FindFirstChild("T").Text == "RUN OVER" and part("SubT").Text == "Day 137 Reached",
	"Infinite title and subtitle"
)
infiniteStop()
workspace:SetAttribute("RunState", "Active")
Store.Reset()
advance(0)
local infiniteLossStop = startResults(Controller)
endRun("Lost")
update(snapshot({ result = Results.Lost, dayReached = 44, state = States.Ready, partySize = 1 }))
advance(2)
expect(
	part("Top"):FindFirstChild("T").Text == "RUN LOST" and part("SubT").Text == "Day 44 Reached",
	"An infinite run lost before day 100 reads RUN LOST"
)
infiniteLossStop()
workspace:SetAttribute("RunMode", nil)
workspace:SetAttribute("RunState", "Active")
advance(0)
Store.Reset()
local received: any = nil
local sealed = 0
local renderCount = 0
local listenerEnv: any = setmetatable({
	FoundationNetwork = FoundationNetwork,
	RunRecapStore = Store,
	placeKind = "Game",
	Packets = FoundationNetwork.Packets,
	recap = snapshot({ revision = 65534, state = States.Hidden }),
	GameConfig = {
		FOUNDATION = { HUD = { ASSETS = { RUN_DATA_SEALED_SOUND = "sealed" } } },
		RUN = { MODE_ATTRIBUTE = "RunMode", MODES = { NORMAL = "Normal", INFINITE = "Infinite" } },
	},
	listen = function(_packet: any, callback: (any) -> ()): ()
		received = callback
	end,
	playConfiguredSound = function(_asset: string): ()
		sealed += 1
	end,
	render = function(): ()
		renderCount += 1
	end,
}, { __index = getfenv() })
local listenerChunk = assert(loadstring(sources.revisionCheck .. sources.recapListener, "@Foundation recap owner"))
setfenv(listenerChunk, listenerEnv)
listenerChunk()
received(snapshot({ revision = 65535, state = States.Ready }))
expect(
	Store.GetSnapshot().revision == 65535 and sealed == 1 and renderCount == 1,
	"Validated owner publishes snapshot and sealed sound"
)
expect(Store.RequestReady(), "Store sends ready for accepted owner snapshot")
local sendsBeforeStale = sent
received(snapshot({ revision = 65534, state = States.Saving }))
expect(
	Store.GetSnapshot().state == States.Ready and renderCount == 1 and Store.IsReadySent(),
	"Stale snapshot cannot regress presentation or ready latch"
)
received(snapshot({ revision = 0, state = States.Ready }))
expect(
	Store.GetSnapshot().revision == 0 and sealed == 1 and renderCount == 2,
	"Revision wrap-around remains accepted without duplicate seal"
)
received(snapshot({ revision = 0, state = States.Ready }))
expect(not Store.RequestReady() and sent == sendsBeforeStale, "Equal revision cannot resend ready")
received(snapshot({ revision = 1, state = States.Hidden }))
expect(Store.GetSnapshot() == nil and not Store.IsReadySent(), "Accepted Hidden clears recap and latch")
listenerEnv.placeKind = "Lobby"
received(snapshot({ revision = 2, state = States.Ready }))
expect(Store.GetSnapshot() == nil, "Lobby packets do not publish game results")
print("PASS results Foundation revision validation, wrap-around, hidden reset, lobby isolation and ready ownership")
print(
	string.format(
		"PASS HUD results production state, formatting, countdown, ready, visibility, sizing, motion and lifecycle (%d assertions)",
		assertions
	)
)
