--!strict
-- Appended to the shared hotbar engine doubles by run-day-tests.mjs.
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
local originalIsA = methods.IsA
function methods:IsA(class: string): boolean
	return (self.ClassName == "Part" and class == "BasePart") or originalIsA(self, class)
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
	TweenInfo = TweenInfo,
	UDim2 = UDim2,
	Vector2 = Vector2,
	task = task,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "Workspace" then
				return workspace
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return {
					Shared = {
						Config = { HUDConfig = "HUDConfig", GameConfig = "GameConfig" },
						Modules = { RunOpeningPresentationRules = "RunOpeningPresentationRules" },
					},
				}
			end
			error("Unexpected service in event-driven day view: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = {
	GameConfig = GameConfig,
	HUDHotbar = { Start = function(_controller: any): () end },
	HUDVitals = { Start = function(_controller: any): () end },
	HUDNotificationView = { Start = function(_controller: any): () end },
	HUDBanner = { Start = function(...: any): () end },
	HUDHints = { Start = function(_controller: any): () end },
	HUDPanels = { Start = function(_controller: any): () end },
	HUDResults = { Start = function(_controller: any): () end },
	HUDCrewmates = { Start = function(_controller: any): () end },
	HUDResponsive = { Start = function(_controller: any): () end },
	HUDClock = { Start = function(_controller: any): () end },
}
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
local HUDDay = environment.require("HUDDay")
localPlayer:SetAttribute(HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE, true)
local CONFIG = HUDConfig.DAY
local OPENING = GameConfig.RUN_OPENING
local PRESENTATION = GameConfig.ONBOARDING_PRESENTATION
local DELAY = PRESENTATION.DAY_COUNTER_DELAY_SECONDS
local PHASE = OPENING.ATTRIBUTES.PHASE
local REVISION = OPENING.ATTRIBUTES.DAY_ONE_REVISION
local COMPLETED_REVISION = PRESENTATION.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME
local COMPLETED_AT = PRESENTATION.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME

local authored: { [any]: string } = {}
local function makeHolder(parent: any, text: string?): any
	local holder = Instance.new("Frame")
	holder.Name = "DaysHolder"
	child(holder, "TextLabel", "T").Text = "DAY"
	local number = child(holder, "TextLabel", "DaysT")
	number.Text = text or "001"
	authored[number] = number.Text
	child(holder, "UIListLayout", "UIListLayout")
	holder.Parent = parent
	return holder
end
local function makeRoot(text: string?): any
	local main = Instance.new("Frame")
	main.Name = "Main"
	makeHolder(main, text)
	return main
end
local function holderOf(main: any): any
	return main:FindFirstChild("DaysHolder")
end
local function numberOf(main: any): any
	return holderOf(main):FindFirstChild("DaysT")
end
local root: any = nil
local registered: { [any]: string } = {}
local registrations = 0
local groupVisible = true
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(group == "day", "Day view must register the day group")
	expect(root ~= nil and piece.Parent == root and piece.Name == "DaysHolder", "Register current Main.DaysHolder only")
	registered[piece] = group
	registrations += 1
	piece.Visible = groupVisible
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
local function playerValue(attribute: string, value: any): ()
	localPlayer:SetAttribute(attribute, value)
	advance(0)
end
local function expectHidden(main: any, message: string): ()
	expect(registered[holderOf(main)] == nil, message .. " must unregister the piece")
	expect(not holderOf(main).Visible, message .. " must hide the piece")
end
local function expectShown(main: any, message: string): ()
	expect(registered[holderOf(main)] == "day", message .. " must register the piece")
	expect(holderOf(main).Visible, message .. " must show the piece")
end
local function pendingDelays(): { any }
	local result = {}
	for _, job in scheduled do
		if not job.cancelled and job.due > clockNow then
			table.insert(result, job)
		end
	end
	return result
end
local function close(actual: number, expected: number, message: string): ()
	expect(math.abs(actual - expected) < 0.000001, message)
end
local function complete(revision: number, when: number): ()
	workspace:SetAttribute(REVISION, revision)
	localPlayer:SetAttribute(COMPLETED_REVISION, revision)
	localPlayer:SetAttribute(COMPLETED_AT, when)
	advance(0)
end
local function expectRestored(number: any, message: string): ()
	expect(number.Text == authored[number], message)
end

-- Missing roots, partial replication, and the exact day-one boundary.
local stop = HUDDay.Start(Controller)
expect(type(stop) == "function", "Start must return cleanup")
expect(registrations == 0, "Missing root must not register")
local first = makeRoot("ARTIST NUMBER")
changeRoot(first)
expect(numberOf(first).Text == "001", "Missing CurrentDay must display 001")
expectHidden(first, "Missing phase")
worldValue(PHASE, OPENING.PHASES.NORMAL_RUN)
expectHidden(first, "Missing day-one revision")
worldValue(REVISION, 1)
expectHidden(first, "Missing completion")
playerValue(COMPLETED_REVISION, 1)
expectHidden(first, "Missing completion timestamp")
playerValue(COMPLETED_AT, clockNow)
expectHidden(first, "Completion before delay")
expect(#pendingDelays() == 1, "Day-one completion must schedule exactly one deadline")
advance(DELAY - 0.001)
expectHidden(first, "Just before delay boundary")
advance(0.001)
expectShown(first, "Exact delay boundary")
expect(#pendingDelays() == 0, "Completed boundary must not poll or reschedule")

-- Direct label formatting and SurvivalHUD-compatible sanitization.
for _, case in
	{
		{ value = 1, text = "001" },
		{ value = 9, text = "009" },
		{ value = 10, text = "010" },
		{ value = 99, text = "099" },
		{ value = 100, text = "100" },
		{ value = 9.99, text = "009" },
		{ value = -10, text = "001" },
		{ value = 999, text = "100" },
		{ value = math.huge, text = "100" },
		{ value = -math.huge, text = "001" },
		{ value = 0 / 0, text = "001" },
		{ value = "9", text = "001" },
	}
do
	worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, case.value)
	expect(numberOf(first).Text == case.text, "Unexpected day text for " .. tostring(case.value))
	expectShown(first, "Valid completed normal run")
end
-- Infinite runs count past day 100; day 1000 and up grows the digit strip
-- (docs/specs/infinite-mode.md).
local function settledDigits(main: any): { string }
	advance(HUDConfig.MOTION.DAY_ROLL.DURATION + HUDConfig.MOTION.DAY_ROLL.STAGGER * 6)
	local clip = numberOf(main):FindFirstChild(HUDConfig.MOTION.DAY_ROLL.CLIP_NAME)
	local texts: { string } = {}
	for index = 1, #clip:GetChildren() do
		local digit = clip:FindFirstChild(HUDConfig.MOTION.DAY_ROLL.DIGIT_NAME_PREFIX .. tostring(index))
		if digit then
			table.insert(texts, digit.Text)
		end
	end
	expect(#texts == #clip:GetChildren(), "Every digit in the strip is a numbered digit")
	return texts
end
worldValue(GameConfig.RUN.MODE_ATTRIBUTE, GameConfig.RUN.MODES.INFINITE)
for _, case in
	{
		{ value = 150, text = "150" },
		{ value = 999, text = "999" },
		{ value = 1000, text = "1000" },
		{ value = 1234, text = "1234" },
		{ value = 70000, text = tostring(GameConfig.INFINITE_MODE.MAX_DAY) },
	}
do
	worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, case.value)
	expect(numberOf(first).Text == case.text, "Infinite day text for " .. tostring(case.value))
	expect(table.concat(settledDigits(first)) == case.text, "Infinite digit strip for " .. tostring(case.value))
end
worldValue(GameConfig.RUN.MODE_ATTRIBUTE, GameConfig.RUN.MODES.NORMAL)
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 150)
expect(numberOf(first).Text == "100", "Normal runs still stop at 100")
expect(table.concat(settledDigits(first)) == "100", "The strip shrinks back to three digits")
worldValue(GameConfig.RUN.MODE_ATTRIBUTE, nil)
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, nil)
expect(numberOf(first).Text == "001", "Removed CurrentDay must display 001")
expect(holderOf(first):FindFirstChild("T").Text == "DAY", "Artist DAY caption changed")
expect(numberOf(first).TextTransparency == 1, "Runtime digits must hide DaysT's own text")
expect(numberOf(first):FindFirstChild(HUDConfig.MOTION.DAY_ROLL.CLIP_NAME) ~= nil, "Day digit clipping helper missing")

-- Every gate input is event-driven, including withdrawing a completion.
for _, phase in
	{
		OPENING.PHASES.BLACKOUT,
		OPENING.PHASES.COLLECT_PICKAXES,
		OPENING.PHASES.FIRST_CONTACT,
		OPENING.PHASES.RESTORE_GENERATOR,
		"UnknownPhase",
	}
do
	worldValue(PHASE, phase)
	expectHidden(first, phase)
end
worldValue(PHASE, nil)
expectHidden(first, "Nil phase fallback")
worldValue(PHASE, OPENING.PHASES.NORMAL_RUN)
expectShown(first, "Restored NormalRun phase")
playerValue(COMPLETED_REVISION, 2)
expectHidden(first, "Mismatched completion revision")
playerValue(COMPLETED_REVISION, 1)
expectShown(first, "Matching completion revision restored")
playerValue(COMPLETED_AT, nil)
expectHidden(first, "Withdrawn completion timestamp")
playerValue(COMPLETED_AT, clockNow - DELAY)
expectShown(first, "Restored elapsed completion timestamp")
for _, revision in { 0, -1, 0 / 0, math.huge, "1" } do
	worldValue(REVISION, revision)
	expectHidden(first, "Invalid revision")
	expect(#pendingDelays() == 0, "Invalid revision must not schedule deadline")
end
worldValue(REVISION, 1)
for _, completedAt in { 0 / 0, math.huge, -math.huge, "0" } do
	playerValue(COMPLETED_AT, completedAt)
	expectHidden(first, "Invalid completion time")
	expect(#pendingDelays() == 0, "Invalid completion time must not schedule deadline")
end
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 2)
expectShown(first, "Later day ignores incomplete day-one publication")
worldValue(REVISION, nil)
playerValue(COMPLETED_REVISION, nil)
playerValue(COMPLETED_AT, nil)
expectShown(first, "Later day with no completion attributes")
worldValue(PHASE, OPENING.PHASES.FIRST_CONTACT)
expectHidden(first, "Later day still requires NormalRun")
worldValue(PHASE, OPENING.PHASES.NORMAL_RUN)

-- Controller-owned visibility must survive updates while registered.
groupVisible = false
holderOf(first).Visible = false
Controller.Changed:Fire()
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 3)
expect(not holderOf(first).Visible, "Day update revived a controller-hidden group")
groupVisible = true
holderOf(first).Visible = true
Controller.Changed:Fire()

-- No unrelated descendants, including shared names, may rebind this piece.
local beforeUnrelated = registrations
local crew = child(first, "Frame", "CrewmatesH")
local unrelatedHolder = makeHolder(crew)
local unrelatedDayNumber = child(holderOf(first), "Frame", "Decoration")
child(unrelatedDayNumber, "TextLabel", "DaysT")
child(holderOf(first), "TextLabel", "T")
advance(0)
unrelatedHolder.Parent = nil
unrelatedDayNumber.Parent = nil
advance(0)
expect(registrations == beforeUnrelated, "Unrelated descendants rebuilt day bindings")

-- Timer replacement uses only the remaining time and guards cancelled callbacks.
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 1)
complete(2, clockNow)
local staleRevisionTimer = pendingDelays()[1]
expect(staleRevisionTimer ~= nil, "Missing revision deadline")
advance(DELAY / 4)
complete(3, clockNow)
staleRevisionTimer.callback()
expectHidden(first, "Stale revision timer")
local timer = pendingDelays()[1]
close(timer.due, clockNow + DELAY, "Changed revision must use new completion deadline")
advance(DELAY / 4)
Controller.Changed:Fire()
advance(0)
expect(#pendingDelays() == 1, "Controller refresh must leave only one active deadline")
close(pendingDelays()[1].due, timer.due, "Controller refresh restarted the full delay")
advance(DELAY * 3 / 4)
expectShown(first, "New completion deadline")

-- Late root arrival midway through a delay waits only the remaining duration.
changeRoot(nil)
complete(4, clockNow)
advance(DELAY / 2)
local second = makeRoot("SECOND AUTHORED")
changeRoot(second)
expectRestored(numberOf(first), "Root removal must restore old authored text")
expect(first.DescendantAdded:Count() == 0 and first.DescendantRemoving:Count() == 0, "Old root subscriptions leaked")
expectHidden(second, "Mid-delay late binding")
expect(#pendingDelays() == 1, "Late binding must schedule one remaining deadline")
close(pendingDelays()[1].due, clockNow + DELAY / 2, "Late binding restarted the full delay")
advance(DELAY / 2)
expectShown(second, "Late binding completion boundary")

-- Replacing the number restores detached text and reconciles once.
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 9)
local oldNumber = numberOf(second)
local countBefore = registrations
oldNumber.Parent = nil
local replacement = child(holderOf(second), "TextLabel", "DaysT")
replacement.Text = "REPLACEMENT AUTHORED"
authored[replacement] = replacement.Text
advance(0)
expectRestored(oldNumber, "Detached DaysT text not restored")
expect(replacement.Text == "009", "Replacement DaysT not rendered")
expect(registrations == countBefore + 1, "Number replacement must reconcile once")

-- A partial/wrong-class hierarchy stays hidden until a valid label arrives.
local oldHolder = holderOf(second)
oldHolder.Parent = nil
advance(0)
expect(registered[oldHolder] == nil, "Detached holder remains registered")
expectRestored(replacement, "Holder removal did not restore DaysT")
local partial = makeHolder(nil, "PARTIAL AUTHORED")
local delayedNumber = partial:FindFirstChild("DaysT")
delayedNumber.Parent = nil
local wrongLabel = child(partial, "Frame", "DaysT")
partial.Parent = second
advance(0)
expectHidden(second, "Wrong-class DaysT")
wrongLabel.Parent = nil
advance(0)
expectHidden(second, "Missing DaysT")
delayedNumber.Parent = partial
advance(0)
expectShown(second, "Late valid DaysT")
expect(delayedNumber.Text == "009", "Late valid DaysT not rendered")

-- Deferred removal events may arrive after Parent has already cleared.
local removingSignal = second.DescendantRemoving
local originalFire = removingSignal.Fire
removingSignal.Fire = function(_self: any, instance: any): ()
	task.defer(function(): ()
		originalFire(removingSignal, instance)
	end)
end
delayedNumber.Parent = nil
advance(0)
expectRestored(delayedNumber, "Deferred removed number must restore text")
expectHidden(second, "Deferred number removal")
delayedNumber.Parent = partial
advance(0)
expectShown(second, "Restored deferred number")

-- Root generations invalidate both delayed visibility and queued structure work.
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 1)
complete(5, clockNow)
local staleRootTimer = pendingDelays()[1]
delayedNumber.Parent = nil
local third = makeRoot("THIRD AUTHORED")
changeRoot(third)
staleRootTimer.callback()
expectRestored(delayedNumber, "Root replacement must restore captured label")
expect(registered[partial] == nil, "Old root piece stayed registered")
expect(
	second.DescendantAdded:Count() == 0 and second.DescendantRemoving:Count() == 0,
	"Replaced root subscriptions leaked"
)
expectHidden(third, "Stale root timer")
advance(DELAY)
expectShown(third, "Current root deadline")

-- Cleanup restores, unregisters, disconnects and invalidates every queued callback.
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 1)
complete(6, clockNow)
local capturedTimer = pendingDelays()[1]
local finalNumber = numberOf(third)
workspace:SetAttribute(CONFIG.CURRENT_DAY_ATTRIBUTE, 99)
local queued = table.clone(scheduled)
stop()
expectRestored(finalNumber, "Cleanup did not restore artist text")
expect(registered[holderOf(third)] == nil and not holderOf(third).Visible, "Cleanup left day registered or visible")
expect(Controller.Changed:Count() == 0, "Cleanup leaked Controller.Changed")
expect(
	third.DescendantAdded:Count() == 0 and third.DescendantRemoving:Count() == 0,
	"Cleanup leaked root subscriptions"
)
for _, object in { workspace, localPlayer } do
	for attribute, signal in object._attributeSignals do
		expect(signal:Count() == 0, "Cleanup leaked attribute subscription: " .. attribute)
	end
end
capturedTimer.callback()
for _, job in queued do
	job.callback()
end
Controller.Changed:Fire()
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 100)
advance(DELAY * 2)
expectRestored(finalNumber, "Stale callbacks rewrote cleaned-up label")
expect(registered[holderOf(third)] == nil, "Stale callbacks registered cleaned-up holder")
stop()

-- Execute the padlock motion against event-driven TweenService doubles.
local motionRoot = makeRoot("ORIGINAL NUMBER")
local motionNumber = numberOf(motionRoot)
motionNumber.TextTransparency = 0.2
motionNumber.TextStrokeTransparency = 0.35
motionNumber.FontFace = "ArtistFont"
motionNumber.TextColor3 = { R = 1, G = 2, B = 3 }
motionNumber.TextScaled = true
local authoredStroke = child(motionNumber, "UIStroke", "ArtistStroke")
authoredStroke.Transparency = 0.4
root = motionRoot
workspace:SetAttribute(PHASE, OPENING.PHASES.NORMAL_RUN)
workspace:SetAttribute(CONFIG.CURRENT_DAY_ATTRIBUTE, 9)
localPlayer:SetAttribute(HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE, false)
local stopMotion = HUDDay.Start(Controller)
local clip = motionNumber:FindFirstChild(HUDConfig.MOTION.DAY_ROLL.CLIP_NAME)
expect(clip ~= nil and clip.ClipsDescendants and #clip:GetChildren() == 3, "Padlock must create three clipped digits")
expect(motionNumber.TextTransparency == 1 and authoredStroke.Transparency == 1, "Original number text/stroke must hide")
local digit3 = clip:FindFirstChild("Digit3")
expect(
	digit3.FontFace == "ArtistFont" and digit3.TextColor3 == motionNumber.TextColor3 and digit3.TextScaled,
	"Digit style must copy authored text"
)
expect(digit3:FindFirstChild("ArtistStroke").Transparency == 0.4, "Digit must preserve authored stroke")
local tweenStart = #TweenService.created
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 10)
local rolls = {}
for index = tweenStart + 1, #TweenService.created do
	local tween = TweenService.created[index]
	if tween.props.Position and tween.instance.Parent == clip then
		table.insert(rolls, tween)
	end
end
expect(#rolls == 4, "009 -> 010 must roll only two changed digits, old and new")
expect(
	rolls[1].instance.Name == "Digit3Previous" and rolls[2].instance.Name == "Digit3",
	"Rightmost changed digit must roll first"
)
expect(
	rolls[3].instance.Name == "Digit2Previous" and rolls[4].instance.Name == "Digit2",
	"Next changed digit must move right to left"
)
expect(
	rolls[2].info.DelayTime == 0 and rolls[4].info.DelayTime == HUDConfig.MOTION.DAY_ROLL.STAGGER,
	"Changed digit stagger must be config driven"
)
expect(
	rolls[1].props.Position.Y.Scale == -1 and digit3.Position.Y.Scale == 1,
	"Old digit must leave up while new starts below"
)
expect(
	rolls[2].info.Time == HUDConfig.MOTION.DAY_ROLL.DURATION and rolls[2].info.EasingStyle == Enum.EasingStyle.Back,
	"Padlock landing must use configured Back duration"
)
advance(HUDConfig.MOTION.DAY_ROLL.DURATION + HUDConfig.MOTION.DAY_ROLL.STAGGER)
expect(#clip:GetChildren() == 3 and digit3.Position.Y.Scale == 0, "Landing must remove old digits and align new digits")
local titleScale = holderOf(motionRoot):FindFirstChild("T"):FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
local bump = TweenService.created[#TweenService.created]
expect(
	bump.instance == titleScale and bump.props.Scale == HUDConfig.MOTION.DAY_BUMP.SCALE,
	"DAY must bump when the last roll lands"
)
advance(HUDConfig.MOTION.DAY_BUMP.DURATION * 2)
expect(titleScale.Scale == 1, "DAY bump must settle at authored scale")
tweenStart = #TweenService.created
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 11)
local changedCount = 0
for index = tweenStart + 1, #TweenService.created do
	if TweenService.created[index].props.Position then
		changedCount += 1
	end
end
expect(changedCount == 2, "010 -> 011 must animate just one old/new digit pair")
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 99)
localPlayer:SetAttribute(HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE, true)
expect(
	#clip:GetChildren() == 3 and digit3.Text == "9" and digit3.Position.Y.Scale == 0,
	"Reduced motion must settle an interrupted roll"
)
local queuedMotion = table.clone(scheduled)
local observer = environment.require("HUDMotion").new(motionRoot, localPlayer)
observer:captureGroup(motionNumber)
stopMotion()
expect(clip._destroyed and motionNumber.Text == "ORIGINAL NUMBER", "Cleanup must remove digits and restore DaysT text")
expect(
	motionNumber.TextTransparency == 0.2
		and motionNumber.TextStrokeTransparency == 0.35
		and authoredStroke.Transparency == 0.4,
	"Cleanup must restore authored transparency"
)
expect(titleScale._destroyed, "Cleanup must remove runtime title scale")
observer:destroy()
for _, job in queuedMotion do
	job.callback()
end
expect(motionNumber.Text == "ORIGINAL NUMBER", "Cancelled roll callbacks must not rewrite DaysT")

-- Integrate the actual controller gates and its Init -> HUDDay.Start wiring.
local integrationStop: (() -> ())? = nil
modules.HUDDay = {
	Start = function(controller: any): () -> ()
		local cleanup = HUDDay.Start(controller)
		integrationStop = cleanup
		return cleanup
	end,
}
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
local screenGui = child(playerGui, "ScreenGui", "HUD")
local integratedRoot = makeRoot()
integratedRoot.Parent = screenGui
local gameMap = child(workspace, "Folder", "GameMap")
local marker = child(gameMap, "Part", "GeneratorMarker")
marker:SetAttribute(HUDConfig.ATTRIBUTES.STARTUP_POWER_RESTORED, true)
worldValue(PHASE, OPENING.PHASES.BLACKOUT)
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 2)
local actualController = environment.require("HUDController")
actualController.Init()
advance(0)
expect(integrationStop ~= nil, "HUDController.Init must start HUDDay")
expect(not holderOf(integratedRoot).Visible, "Actual controller must hide day during Opening")
worldValue(PHASE, OPENING.PHASES.RESTORE_GENERATOR)
expect(not holderOf(integratedRoot).Visible, "Actual controller must hide day during RestorePower")
worldValue(PHASE, nil)
expect(
	actualController.GetStage() == HUDConfig.STAGES.FULL,
	"Powered nil-phase fixture must reach controller Full stage"
)
expect(not holderOf(integratedRoot).Visible, "Full-stage nil-phase fallback must not bypass day rule")
worldValue(PHASE, OPENING.PHASES.NORMAL_RUN)
expect(holderOf(integratedRoot).Visible, "Actual controller must show eligible NormalRun day")
for _, gate in
	{
		{ object = workspace, attribute = HUDConfig.ATTRIBUTES.CINEMATIC_ACTIVE },
		{ object = localPlayer, attribute = HUDConfig.ATTRIBUTES.RAID_CUTSCENE_ACTIVE },
		{ object = localPlayer, attribute = HUDConfig.ATTRIBUTES.CONSTRUCTION_CAMERA_ACTIVE },
		{ object = localPlayer, attribute = HUDConfig.ATTRIBUTES.CRAFTING_ACTIVE },
		{ object = localPlayer, attribute = HUDConfig.ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE },
		{ object = localPlayer, attribute = HUDConfig.ATTRIBUTES.RECAP_VISIBLE },
	}
do
	gate.object:SetAttribute(gate.attribute, true)
	advance(0)
	expect(not holderOf(integratedRoot).Visible, "Actual controller gate failed: " .. gate.attribute)
	worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, workspace:GetAttribute(CONFIG.CURRENT_DAY_ATTRIBUTE) + 1)
	expect(not holderOf(integratedRoot).Visible, "Day update bypassed actual controller gate: " .. gate.attribute)
	gate.object:SetAttribute(gate.attribute, false)
	advance(0)
	expect(holderOf(integratedRoot).Visible, "Actual controller gate did not recover: " .. gate.attribute)
end
playerValue(HUDConfig.ATTRIBUTES.CRAFTING_ACTIVE, true)
playerValue(HUDConfig.ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE, true)
expect(
	screenGui.Enabled and not holderOf(integratedRoot).Visible,
	"Crafting output must keep day hidden within enabled HUD"
)
playerValue(HUDConfig.ATTRIBUTES.CRAFTING_ACTIVE, false)
playerValue(HUDConfig.ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE, false)
for _, state in { "Won", "Lost" } do
	worldValue(HUDConfig.ATTRIBUTES.RUN_STATE, state)
	expect(not holderOf(integratedRoot).Visible, "Ended run must hide day: " .. state)
end
worldValue(HUDConfig.ATTRIBUTES.RUN_STATE, "Running")
worldValue(CONFIG.CURRENT_DAY_ATTRIBUTE, 1)
complete(10, clockNow)
worldValue(HUDConfig.ATTRIBUTES.CINEMATIC_ACTIVE, true)
advance(DELAY)
expect(not holderOf(integratedRoot).Visible, "Day-one deadline must not revive an active cinematic")
worldValue(HUDConfig.ATTRIBUTES.CINEMATIC_ACTIVE, false)
expect(holderOf(integratedRoot).Visible, "Completed day-one counter must return after cinematic")
playerValue(HUDConfig.ATTRIBUTES.RUN_PARTICIPANT, true)
playerValue(HUDConfig.ATTRIBUTES.IS_ALIVE, false)
expect(holderOf(integratedRoot).Visible, "Spectating must retain eligible day counter")
local stopIntegrated = integrationStop :: () -> ()
stopIntegrated()
expect(not holderOf(integratedRoot).Visible, "Integrated cleanup did not unregister")
expect(numberOf(integratedRoot).Text == "001", "Integrated cleanup did not restore authored text")

print("PASS " .. tostring(assertions) .. " HUD day checks")
