--!strict
-- Production LobbyResultsView, LobbyResultsController and PendingRecapStore with the
-- shared HUD engine doubles. Studio checks the real art; this checks behavior.
local localPlayer = Instance.new("Player")
function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), "Missing fixture child: " .. name)
end
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
	new = function(r: number, g: number, b: number): any
		return { R = r * 255, G = g * 255, B = b * 255 }
	end,
}
-- IndexConfig's card camera direction; nothing here reads it.
local Vector3 = {
	new = function(x: number, y: number, z: number): any
		return { X = x, Y = y, Z = z }
	end,
}
local function token(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return token(key)
		end,
	})
end
local commands: { any } = {}
local FoundationNetwork: any = {
	Packets = {
		PendingRunRecapCommand = {
			send = function(value: any): ()
				table.insert(commands, value)
			end,
		},
	},
}
-- NETWORK_ENUMS
local warnings: { string } = {}
local cues: { string } = {}
local GuiService: any = { SelectedObject = nil }
local UserInputService: any = { lastInput = "UserInputType.MouseMovement", LastInputTypeChanged = makeSignal() }
function UserInputService:GetLastInputType(): any
	return self.lastInput
end
local function useInput(kind: string): ()
	UserInputService.lastInput = kind
	UserInputService.LastInputTypeChanged:Fire(kind)
end
-- The place's StarterGui; the controller checks it for the card's template.
local starterGui = Instance.new("StarterGui")
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim2 = UDim2,
	Vector2 = Vector2,
	Color3 = Color3,
	Vector3 = Vector3,
	task = task,
	script = token("script"),
	warn = function(message: string): ()
		table.insert(warnings, message)
	end,
	game = {
		IsLoaded = function(_self: any): boolean
			return true
		end,
		GetService = function(_self: any, name: string): any
			if name == "StarterGui" then
				return starterGui
			elseif name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "TweenService" then
				return TweenService
			elseif name == "GuiService" then
				return GuiService
			elseif name == "UserInputService" then
				return UserInputService
			elseif name == "ReplicatedStorage" then
				return token("ReplicatedStorage")
			end
			error("Unexpected service: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = {
	GameConfig = GameConfig,
	FoundationNetwork = FoundationNetwork,
	SoundCues = {
		play = function(name: string, _options: any?): ()
			table.insert(cues, name)
		end,
	},
}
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
local function reload(): (any, any)
	for _, name in { "PendingRecapStore", "LobbyResultsView", "LobbyResultsController" } do
		modules[name] = nil
	end
	return environment.require("PendingRecapStore"), environment.require("LobbyResultsController")
end

local Config = environment.require("LobbyResultsConfig")
local HUD = environment.require("HUDConfig")
local RESULTS = HUD.RESULTS
local MOTION = HUD.MOTION
local States = FoundationNetwork.PendingRunRecapState
local Results = FoundationNetwork.RunResult
local Actions = FoundationNetwork.PendingRunRecapCommandAction
local function snapshot(overrides: any?): any
	local value = {
		revision = 1,
		state = States.Ready,
		result = Results.Lost,
		runId = "run-a",
		dayReached = 37,
		astronautsRescued = 3,
		enemiesDefeated = 1234,
		starDustEarned = 1250,
		starDustBalance = 4310,
		message = "REWARDS RECOVERED",
		newIndexEntries = 0,
	}
	for key, item in overrides or {} do
		value[key] = item
	end
	return value
end

local function label(parent: any, name: string, text: string): any
	local node = child(parent, "TextLabel", name)
	node.Text, node.BackgroundTransparency = text, 1
	node.TextBounds = Vector2.new(60, 16)
	local cap = child(node, "UITextSizeConstraint", "UITextSizeConstraint")
	cap.MinTextSize, cap.MaxTextSize = 6, 44
	return node
end
local function image(parent: any, name: string): any
	local node = child(parent, "ImageLabel", name)
	node.BackgroundTransparency = 1
	return node
end
local function frame(parent: any, name: string): any
	local node = child(parent, "Frame", name)
	node.BackgroundTransparency = 1
	return node
end
-- The copied tree as Studio has it (StarterGui.LobbyResultsUI).
local function makeGui(width: number, height: number, withButton: boolean?): any
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.AbsoluteSize, gui.Enabled = "LobbyResultsUI", Vector2.new(width, height), false
	local dim = child(gui, "Frame", "ResultsDimF")
	dim.Visible, dim.BackgroundTransparency = false, 0.45
	local panel = frame(gui, "ResultsF")
	panel.Visible, panel.Size = false, UDim2.fromScale(1, 0.55)
	child(panel, "UIAspectRatioConstraint", "UIAspectRatioConstraint")
	local holder = image(panel, "Holder")
	local top = frame(holder, "Top")
	image(top, "Arrows")
	label(top, "T", "SURVIVED!")
	label(top, "SubT", "All 100 Days")
	local stats = frame(holder, "StatsH")
	child(stats, "UIListLayout", "UIListLayout")
	local row = image(stats, "StatH")
	row.Visible = false
	label(row, "T", "Mission Time")
	label(row, "ValueT", "1:12:40")
	image(row, "MarkH").Visible = false
	label(holder, "CrewT", "Crew Ready 1/4")
	local status = label(holder, "StatusT", "Saving Failed — Retrying")
	status.Visible = false
	image(status, "MarkH")
	local bottom = frame(holder, "BottomH")
	if withButton ~= false then
		local button = child(bottom, "ImageButton", "ReturnB")
		button.BackgroundTransparency = 1
		label(button, "Arrow", "<")
		label(button, "T", "Return to Lobby · 12")
	end
	return gui
end
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")

-- 1. No complete card in the place: the recap is acknowledged anyway, so the queue isn't blocked.
local Store, Controller = reload()
Store.Update(snapshot())
Controller.Start()
expect(#warnings == 1 and warnings[1] == Config.MISSING_WARNING, "A place without the card warns once")
expect(
	#commands == 1
		and commands[1].action == Actions.Acknowledge
		and commands[1].revision == 1
		and commands[1].runId == "run-a",
	"Without a card the recap is acknowledged with its revision and run"
)
expect(#cues == 0, "The fallback is silent")
advance(Config.ACKNOWLEDGE_RETRY_SECONDS)
expect(#commands == 2, "A dropped fallback acknowledgement is sent again")
Store.Update(snapshot({ revision = 2, state = States.Saving }))
Store.Update(snapshot({ revision = 3, state = States.Hidden }))
advance(Config.ACKNOWLEDGE_RETRY_SECONDS * 2)
expect(#commands == 2 and #warnings == 1, "Nothing more once the recap is cleared")
-- An incomplete copy in StarterGui counts as missing too.
playerGui:Destroy()
playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
table.clear(commands)
table.clear(warnings)
local incomplete = makeGui(1920, 1080, false)
incomplete.Parent = starterGui
Store, Controller = reload()
Store.Update(snapshot({ revision = 4 }))
Controller.Start()
expect(#warnings == 1 and #commands == 1 and commands[1].revision == 4, "An incomplete card falls back too")
Store.Update(snapshot({ revision = 5, state = States.Hidden }))
advance(Config.ACKNOWLEDGE_RETRY_SECONDS)
incomplete:Destroy()

-- 2. The card.
playerGui:Destroy()
playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
table.clear(commands)
table.clear(warnings)
table.clear(cues)
makeGui(1920, 1080).Parent = starterGui
Store, Controller = reload()
-- The recap is pending before the PlayerGui copy arrives; a complete StarterGui copy means wait.
Store.Update(snapshot())
Controller.Start()
advance(30)
expect(#commands == 0 and #warnings == 0, "A complete card in the place waits for its PlayerGui copy, however late")
local gui = makeGui(1920, 1080)
gui.Parent = playerGui
advance(0)
local function part(name: string): any
	return assert(gui:FindFirstChild(name, true), name)
end
local function stat(index: number): any
	return part("StatsH"):FindFirstChild(string.format(RESULTS.ROW_NAME_FORMAT, index))
end
local function title(): string
	return part("Top"):FindFirstChild("T").Text
end
local function subtitle(): string
	return part("SubT").Text
end
local function buttonText(): string
	return part("ReturnB"):FindFirstChild("T").Text
end
local function rowCount(screen: any): number
	local count = 0
	for _, node in screen:FindFirstChild("StatsH", true):GetChildren() do
		if string.match(node.Name, "^ResultStat%d$") then
			count += 1
		end
	end
	return count
end
local function update(value: any): ()
	Store.Update(value)
	advance(0)
end
local function press(): ()
	part("ReturnB").Activated:Fire()
	advance(0)
end

expect(gui.DisplayOrder == Config.DISPLAY_ORDER, "The card draws above the other lobby screens")
expect(
	part("ResultsDimF").ZIndex == RESULTS.DIM_ZINDEX and part("ResultsF").ZIndex == RESULTS.CONTENT_ZINDEX,
	"The dim always sits under the panel"
)
expect(
	part("ResultsF").SelectionGroup and part("ResultsF").SelectionBehaviorDown == Enum.SelectionBehavior.Stop,
	"Gamepad navigation stays inside the card"
)
expect(not part("StatH").Visible and rowCount(gui) == #Config.ROWS, "One row per lobby stat; the template stays hidden")
for index, text in Config.ROWS do
	expect(stat(index):FindFirstChild("T").Text == text, "Row label " .. text)
end
expect(Config.ROWS[1] == "Astronauts Rescued" and Config.ROWS[4] == "Coin Balance", "Lobby rows skip Mission Time")

expect(
	gui.Enabled and part("ResultsDimF").Visible and part("ResultsF").Visible,
	"The late copy opens with the pending recap"
)
expect(part("ResultsDimF").Active, "The dim sinks presses meant for the lobby HUD")
expect(title() == "RUN LOST" and subtitle() == "Day 37 Reached", "Lost run title and day")
expect(stat(1):FindFirstChild("ValueT").Text == "3", "Rescue count")
expect(stat(2):FindFirstChild("ValueT").Text == "1,234", "Kill thousands separators")
expect(stat(3):FindFirstChild("ValueT").Text == "+1,250", "Earned coins")
expect(stat(4):FindFirstChild("ValueT").Text == "4,310", "Balance separators")
expect(
	stat(3):FindFirstChild("MarkH").Visible
		and not stat(1):FindFirstChild("MarkH").Visible
		and not stat(4):FindFirstChild("MarkH").Visible,
	"Only Coins Earned carries the green dot"
)
expect(not part("CrewT").Visible and not part("StatusT").Visible, "No note or retry line by default")
expect(buttonText() == "Continue" and part("ReturnB").Interactable, "Ready recap offers Continue")
expect(part("ReturnB").ImageTransparency == 0, "Enabled button is fully drawn")

-- Opening motion: HUDConfig.MOTION.RESULTS_*, as in the game.
local scale = part("ResultsF"):FindFirstChild(Config.SCALE_NAME)
expect(scale.Scale == MOTION.RESULTS_PANEL.FROM_SCALE, "Panel starts at the configured pop scale")
expect(part("ResultsDimF").BackgroundTransparency == 1, "Dim fades in from clear")
expect(stat(1).ImageTransparency == 1 and stat(4).ImageTransparency == 1, "Rows start hidden for timed ticks")
advance(MOTION.RESULTS_ROW.DURATION + 0.001)
expect(stat(1).ImageTransparency == 0 and stat(2).ImageTransparency == 1, "First row ticks before the second")
advance(MOTION.RESULTS_ROW.STAGGER)
expect(stat(2).ImageTransparency == 0 and stat(3).ImageTransparency == 1, "Rows stagger by the configured gap")
advance(1)
expect(scale.Scale == 1 and part("ResultsDimF").BackgroundTransparency == RESULTS.DIM_TRANSPARENCY, "Motion settles")
expect(stat(4):FindFirstChild("ValueT").TextTransparency == 0, "Row text settles visible")

-- Sizes, as HUDResults: desktop, tablet, phone.
local function capOf(index: number): number
	return stat(index):FindFirstChild("T"):FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
end
expect(math.abs(part("ResultsF").Size.Y.Scale - 0.55) < 1e-9 and capOf(1) == 29, "Desktop panel and row text")
gui.AbsoluteSize = Vector2.new(1024, 768)
expect(math.abs(part("ResultsF").Size.Y.Scale - 0.55) < 1e-9 and capOf(2) == 20, "Tablet panel and row text")
gui.AbsoluteSize = Vector2.new(844, 390)
expect(
	math.abs(part("ResultsF").Size.Y.Scale - 340 / 390) < 1e-9 and capOf(4) == 16,
	"Phone panel grows to its floor and keeps readable rows"
)
expect(
	stat(3):FindFirstChild("ValueT"):FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize == 16,
	"Values share the row text cap"
)
stat(3).AbsolutePosition = Vector2.new(20, 10)
stat(3):FindFirstChild("ValueT").AbsolutePosition = Vector2.new(100, 18)
stat(3):FindFirstChild("ValueT").AbsoluteSize = Vector2.new(80, 20)
stat(3):FindFirstChild("ValueT").TextBounds = Vector2.new(40, 16)
local mark = stat(3):FindFirstChild("MarkH")
expect(mark.Position.X.Offset == 116 and mark.Position.Y.Offset == 18, "Coin dot follows the right-aligned value")
part("StatusT").AbsoluteSize = Vector2.new(200, 20)
part("StatusT").TextBounds = Vector2.new(120, 16)
expect(part("StatusT"):FindFirstChild("MarkH").Position.X.Offset == 164, "Retry dot follows the centred text")

-- Continue.
press()
press()
expect(
	#commands == 1
		and commands[1].action == Actions.Acknowledge
		and commands[1].revision == 1
		and commands[1].runId == "run-a",
	"Continue sends one acknowledgement for this recap"
)
expect(#cues == 1 and cues[1] == "ui_confirm", "Continue confirms once")
expect(buttonText() == Config.SAVING and not part("ReturnB").Interactable, "Pressed button waits, disabled")
expect(
	part("ReturnB").ImageTransparency == RESULTS.DISABLED_ALPHA
		and part("ReturnB"):FindFirstChild("T").TextTransparency == RESULTS.DISABLED_ALPHA,
	"Disabled button is drawn at the configured alpha"
)
update(snapshot({ revision = 2, state = States.Saving }))
expect(buttonText() == Config.SAVING and not part("ReturnB").Interactable and #commands == 1, "Server saving")
press()
expect(#commands == 1, "Saving cannot send another acknowledgement")
update(snapshot({ revision = 3, state = States.Failed }))
expect(buttonText() == RESULTS.RETRYING and not part("ReturnB").Interactable, "Failed save retries, disabled")
expect(
	part("StatusT").Visible
		and part("StatusT").Text == RESULTS.STATUS
		and part("StatusT"):FindFirstChild("MarkH").Visible,
	"Retry line and red dot"
)

-- Cleared: the card closes.
update(snapshot({ revision = 4, state = States.Hidden }))
expect(not part("ResultsDimF").Active and not part("ReturnB").Interactable, "Closing stops input at once")
expect(gui.Enabled, "The card fades before it hides")
advance(Config.CLOSE.DURATION)
expect(not gui.Enabled and not part("ResultsF").Visible and not part("ResultsDimF").Visible, "Closed card is hidden")
expect(part("Holder").ImageTransparency == 1, "Close fades the panel out")

-- Other results reopen it fully drawn.
update(snapshot({ revision = 5, result = Results.Won, dayReached = 100, newIndexEntries = 1 }))
expect(gui.Enabled and part("Holder").ImageTransparency == 0, "Reopening restores the panel")
expect(title() == "SURVIVED!" and subtitle() == "All 100 Days", "Won run title")
expect(part("CrewT").Visible and part("CrewT").Text == "1 New Index Entry", "One new index entry")
expect(buttonText() == "Continue" and part("ReturnB").ImageTransparency == 0, "A new recap re-enables Continue")
update(snapshot({ revision = 6, result = Results.Won, dayReached = 137, newIndexEntries = 3 }))
expect(title() == "RUN OVER" and subtitle() == "Day 137 Reached", "Infinite run past day 100")
expect(part("CrewT").Text == "3 New Index Entries", "Several new index entries")
update(snapshot({ revision = 7, result = Results.Departed, dayReached = 12 }))
expect(title() == Config.TITLE_DEPARTED and subtitle() == "Day 12 Reached", "Leaving a run")
expect(not part("CrewT").Visible, "No note without new entries")

-- A press the server drops gets Continue back after the retry window.
local before = #commands
press()
expect(#commands == before + 1 and buttonText() == Config.SAVING, "Pressed")
advance(Config.ACKNOWLEDGE_RETRY_SECONDS - 0.01)
expect(buttonText() == Config.SAVING, "Waits for the server's answer")
advance(0.01)
expect(buttonText() == "Continue" and part("ReturnB").Interactable, "No answer brings Continue back")
press()
expect(#commands == before + 2 and commands[#commands].revision == 7, "The second press sends again")
update(snapshot({ revision = 8, result = Results.Departed, dayReached = 12 }))
expect(buttonText() == "Continue", "A republished recap re-enables Continue at once")
advance(Config.ACKNOWLEDGE_RETRY_SECONDS)
expect(buttonText() == "Continue", "An old retry timer does not touch the new recap")

-- A recap that returns mid-close stays open.
update(snapshot({ revision = 9, state = States.Hidden }))
advance(Config.CLOSE.DURATION / 2)
update(snapshot({ revision = 10 }))
advance(Config.CLOSE.DURATION)
expect(gui.Enabled and part("ResultsF").Visible and part("ResultsDimF").Active, "A stale close cannot hide the card")

-- Gamepad: Continue holds the selection while the card shows.
update(snapshot({ revision = 11 }))
expect(GuiService.SelectedObject == nil, "Mouse and touch players get no selection ring")
useInput("UserInputType.Gamepad1")
expect(GuiService.SelectedObject == part("ReturnB"), "Picking up a gamepad selects Continue")
press()
expect(GuiService.SelectedObject == part("ReturnB"), "Waiting keeps the selection on the card")
expect(not part("ReturnB").Interactable and part("ReturnB").Selectable, "Waiting button stays selectable")
GuiService.SelectedObject = nil
update(snapshot({ revision = 12 }))
expect(GuiService.SelectedObject == part("ReturnB"), "Each render takes the selection back")
update(snapshot({ revision = 13, state = States.Hidden }))
expect(GuiService.SelectedObject == nil and not part("ReturnB").Selectable, "Closing releases the selection")
useInput("UserInputType.Gamepad1")
expect(GuiService.SelectedObject == nil, "A closed card takes no selection")
useInput("UserInputType.MouseMovement")
advance(1)

-- Reduced motion jumps to the end.
localPlayer:SetAttribute(MOTION.REDUCED_MOTION_ATTRIBUTE, true)
update(snapshot({ revision = 14 }))
expect(
	scale.Scale == 1
		and stat(4).ImageTransparency == 0
		and part("ResultsDimF").BackgroundTransparency == RESULTS.DIM_TRANSPARENCY,
	"Reduced motion opens fully drawn"
)
update(snapshot({ revision = 15, state = States.Hidden }))
expect(not gui.Enabled and not part("ResultsF").Visible, "Reduced motion closes at once")
localPlayer:SetAttribute(MOTION.REDUCED_MOTION_ATTRIBUTE, false)

-- Rebinding: the same copy is ignored, a new copy takes over (even mid-display), a broken or
-- already removed copy is ignored.
expect(#warnings == 0, "No missing-card warning while the card is bound")
update(snapshot({ revision = 16 }))
gui.Parent = nil
gui.Parent = playerGui
advance(0)
expect(rowCount(gui) == #Config.ROWS and gui.Enabled, "Re-adding the bound copy changes nothing")
expect(part("ResultsF"):FindFirstChild(Config.SCALE_NAME) == scale, "Re-adding keeps the panel's pop scale")
local copy = makeGui(1920, 1080)
copy.Parent = playerGui
advance(0)
expect(rowCount(gui) == 0 and rowCount(copy) == #Config.ROWS, "Rebinding moves the rows to the new copy")
expect(copy.Enabled and not gui.Enabled, "The new copy shows the recap on screen")
local brokenCopy = makeGui(1920, 1080, false)
brokenCopy.Parent = playerGui
advance(0)
local gone = makeGui(1920, 1080)
gone.Parent = playerGui
gone.Parent = nil
advance(0)
update(snapshot({ revision = 17 }))
expect(copy.Enabled and rowCount(copy) == #Config.ROWS and rowCount(gone) == 0, "Broken and removed copies are ignored")
update(snapshot({ revision = 18, state = States.Hidden }))
advance(1)
expect(#warnings == 0, "Still no warning")
print("PASS lobby results card states, copy, rows, sizing, motion, Continue, retry, gamepad, rebind and fallback")

-- 3. FoundationUIClient's packet listener validates revisions and feeds the store in the lobby only.
Store.Reset()
local received: any = nil
local renderCount = 0
local listenerEnv: any = setmetatable({
	FoundationNetwork = FoundationNetwork,
	PendingRecapStore = Store,
	placeKind = "Lobby",
	Packets = FoundationNetwork.Packets,
	pendingRecap = snapshot({ revision = 65534, state = States.Hidden }),
	listen = function(_packet: any, callback: (any) -> ()): ()
		received = callback
	end,
	render = function(): ()
		renderCount += 1
	end,
}, { __index = getfenv() })
local listenerChunk = assert(loadstring(sources.revisionCheck .. sources.pendingListener, "@Foundation pending recap"))
setfenv(listenerChunk, listenerEnv)
listenerChunk()
received(snapshot({ revision = 65535 }))
expect(Store.GetSnapshot().revision == 65535 and renderCount == 1, "Validated lobby snapshot reaches the store")
received(snapshot({ revision = 65534, state = States.Saving }))
expect(Store.GetSnapshot().state == States.Ready and renderCount == 1, "A stale snapshot is ignored")
received(snapshot({ revision = 0 }))
expect(Store.GetSnapshot().revision == 0, "Revision wrap-around is accepted")
received(snapshot({ revision = 1, state = States.Hidden }))
expect(Store.GetSnapshot() == nil, "Hidden clears the store")
listenerEnv.placeKind = "Game"
received(snapshot({ revision = 2 }))
expect(Store.GetSnapshot() == nil and renderCount == 4, "Game packets never reach the lobby store")
expect(not Store.RequestAcknowledge(), "Nothing to acknowledge without a recap")
Store.Update(snapshot({ revision = 3, state = States.Saving }))
expect(not Store.RequestAcknowledge(), "Only a ready recap can be acknowledged")
print("PASS lobby recap packet owner: revision order, wrap-around, hidden reset and game isolation")
print(string.format("PASS lobby results production behavior (%d assertions)", assertions))
