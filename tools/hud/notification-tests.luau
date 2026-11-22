--!strict
-- Appended to the shared HUD engine doubles; executes complete production modules.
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
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
}
-- The standalone Luau CLI lacks Roblox's graphemes iterator. The strings below
-- use ASCII, except one combining-mark fixture modeled as a single grapheme.
local fixtureUtf8 = table.clone(utf8)
fixtureUtf8.graphemes = function(value: string): any
	local offsets = {}
	for offset, codepoint in utf8.codes(value) do
		if codepoint ~= 0x301 then
			table.insert(offsets, offset)
		end
	end
	local index = 0
	return function(): (number?, number?)
		index += 1
		local offset = offsets[index]
		return offset, if offset then (offsets[index + 1] or #value + 1) - 1 else nil
	end
end
local game: any = {
	PlaceId = GameConfig.PLACE_IDS.GAME,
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
					Config = {
						HUDConfig = "HUDConfig",
						GameConfig = "GameConfig",
						UIFeedbackConfig = "UIFeedbackConfig",
					},
					Modules = { RunOpeningPresentationRules = "RunOpeningPresentationRules", SoundCues = "SoundCues" },
					UI = { HUDNotifications = "HUDNotifications" },
				},
			}
		elseif name == "TextService" then
			-- Pill fitting measures text; a width proportional to length is enough here.
			return {
				GetTextBoundsAsync = function(_service: any, params: any): any
					return { X = #params.Text * params.Size * 0.5, Y = params.Size }
				end,
			}
		end
		error("Unexpected service in event-driven notifications: " .. name)
	end,
}
local environment: any = setmetatable({
	Instance = Instance,
	task = task,
	Color3 = Color3,
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim2 = UDim2,
	Vector2 = Vector2,
	utf8 = fixtureUtf8,
	os = {
		clock = function(): number
			return clockNow
		end,
	},
	script = moduleToken("script"),
	game = game,
}, { __index = getfenv() })
-- Records UI cues; SoundCues itself is client audio with no offline engine.
local cuePlays: { string } = {}
local function takeCues(): { [string]: boolean }
	local played: { [string]: boolean } = {}
	for _, name in cuePlays do
		played[name] = true
	end
	table.clear(cuePlays)
	return played
end
local bannerShowing: ((boolean) -> ())? = nil
local modules: any = {
	GameConfig = GameConfig,
	SoundCues = {
		play = function(name: string, _options: any?): ()
			table.insert(cuePlays, name)
		end,
	},
	HUDHotbar = { Start = function(_controller: any): () end },
	HUDVitals = { Start = function(_controller: any): () end },
	HUDDay = { Start = function(_controller: any): () end },
	HUDClock = { Start = function(_controller: any): () end },
	HUDBanner = {
		Start = function(_playerGui: any, _getRoot: any, _changed: any, onShowing: ((boolean) -> ())?): ()
			bannerShowing = onShowing
		end,
	},
	HUDHints = { Start = function(_controller: any): () end },
	HUDPanels = { Start = function(_controller: any): () end },
	HUDResults = { Start = function(_controller: any): () end },
	HUDCrewmates = { Start = function(_controller: any): () end },
	HUDResponsive = { Start = function(_controller: any): () end },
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
local API = environment.require("HUDNotifications")
local View = environment.require("HUDNotificationView")
local CONFIG = HUDConfig.NOTIFICATIONS
local latest: { any } = {}
local calls = 0
local function delivered(notices: { any }): ()
	latest = notices
	calls += 1
end
local function notice(key: string): any
	for _, entry in latest do
		if entry.key == key then
			return entry
		end
	end
	return nil
end
local function reset(): ()
	API.SetPlaceKind("Lobby")
	API.SetPlaceKind("Game")
	latest = {}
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

local function life(text: string, seconds: number): number
	local characters = #text
	return math.max(
		seconds,
		characters / CONFIG.TYPE_CHARS_PER_SECOND + characters / CONFIG.READ.CHARS_PER_SECOND + CONFIG.READ.BASE_SECONDS
	)
end

-- Queues before binding. A timed notice's clock only starts once it is on screen.
API.Show("objective", "Collect a Pickaxe!", "Tip")
API.Show("unseen", "Old", "Good", 1)
advance(30)
local detach = API.Bind(delivered, false)
expect(calls == 0, "Hidden binding delivered messages")
API.SetVisible(true)
expect(
	#latest == 2 and notice("objective") ~= nil and notice("unseen") ~= nil,
	"A timed notice expired before it was ever shown"
)
advance(life("Old", 1) - 0.05)
expect(notice("unseen") ~= nil, "A short notice left before its reading time")
advance(0.1)
expect(notice("unseen") == nil and #latest == 1, "A timed notice outlived its reading time")
expect(pendingJobs() == 0, "Persistent notice scheduled an expiry")
local revision = notice("objective").textRevision
API.Show("objective", "Collect a Pickaxe!", "Tip")
expect(#latest == 1 and notice("objective").textRevision == revision, "Same text refresh retyped or duplicated")
API.Show("objective", "Mine Ore!", "Tip")
expect(
	notice("objective").textRevision ~= revision and not notice("objective").instant,
	"Replacement must type changed text"
)
API.Update("objective", "Refine Ore!")
expect(
	notice("objective").text == "Refine Ore!" and notice("objective").instant,
	"Persistent Update must swap without retyping"
)
API.Update("missing", "Nothing")
expect(#latest == 1, "Update created a missing key")

API.Show("toast", "Toast", "Good", 2)
revision = notice("toast").textRevision
advance(1)
API.Show("toast", "Toast", "Good", 2)
expect(notice("toast").textRevision == revision, "Same-key transient refresh retyped")
API.Update("toast", "Changed")
expect(notice("toast").text == "Toast", "Update changed a transient")
advance(1.1)
expect(notice("toast") ~= nil, "Refreshed timer expired at old deadline")
advance(0.9)
expect(notice("toast") == nil and notice("objective") ~= nil, "Refreshed deadline or persistent lifetime wrong")

-- A burst queues instead of deleting the notices already on screen. Two pills fit since 2026-11-21
-- (the objective and one timed notice).
expect(CONFIG.MAX_VISIBLE == 2, "two pills on screen at once")
API.Show("first", "First", "Good", 9)
API.Show("second", "Second", "Good", 9)
API.Show("third", "Third", "Good", 9)
expect(
	#latest == CONFIG.MAX_VISIBLE
		and notice("first") ~= nil
		and notice("second") == nil
		and notice("third") == nil
		and notice("objective") ~= nil,
	"Capacity must queue the newer timed notices behind the shown one"
)
API.Show("oops", "Too Far", "Problem", 3)
expect(
	notice("oops") == nil and notice("first") ~= nil and notice("second") == nil,
	"A problem must wait behind a shown notice, not push it off mid-read"
)
advance(life("First", 9))
expect(
	notice("first") == nil and notice("oops") ~= nil and notice("second") == nil and notice("third") == nil,
	"A waiting problem must go ahead of waiting good news once a slot frees"
)
API.Clear("oops")
expect(notice("second") ~= nil and notice("third") == nil, "Waiting good news follows in arrival order")
API.Clear("second")
expect(notice("second") == nil and notice("third") ~= nil, "Clear did not remove key")
API.Clear("missing")
API.SetVisible(false)
local hiddenCalls = calls
API.Show("hidden", "Hidden", "Problem", 1)
advance(20)
expect(calls == hiddenCalls, "Hidden queue published a visual update")
API.SetVisible(true)
expect(
	notice("third") ~= nil and notice("hidden") == nil,
	"Hidden time must not use up a shown notice's reading time, and the problem waits behind it"
)
advance(life("Third", 9))
expect(notice("third") == nil and notice("hidden") ~= nil, "The waiting problem shows once the slot frees")
advance(life("Hidden", 1))
expect(notice("hidden") == nil, "The problem expires after its reading time")
for index = 1, CONFIG.MAX_WAITING + 3 do
	API.Show("wait" .. index, "Wait", "Good", 9)
end
local seenWaiting: { [string]: boolean } = {}
for _ = 1, CONFIG.MAX_WAITING + 3 do
	advance(9)
	for _, entry in latest do
		if string.sub(entry.key, 1, 4) == "wait" then
			seenWaiting[entry.key] = true
		end
	end
end
expect(
	seenWaiting.wait1 == nil and seenWaiting.wait3 == nil,
	"The oldest waiting tips must be dropped past the waiting cap"
)
expect(
	seenWaiting.wait4 == true and seenWaiting["wait" .. (CONFIG.MAX_WAITING + 3)] == true,
	"Every waiting tip within the cap must reach the screen"
)
expect(notice("wait1") == nil and notice("wait11") == nil, "Waiting notices must all expire")
reset()
for _, key in { "one", "two", "three", "four" } do
	API.Show(key, key, "Tip")
end
expect(#latest == 2 and notice("one") == nil and notice("two") == nil, "All-persistent visible capacity failed")
API.Clear("four")
expect(
	#latest == 2 and notice("two") ~= nil and notice("one") == nil,
	"Capacity discarded an uncleared persistent record"
)
API.Show("transient", "Temporary", "Good", 1)
expect(
	#latest == 2 and notice("transient") ~= nil and notice("two") == nil,
	"Transient did not temporarily displace oldest persistent"
)
advance(life("Temporary", 1))
expect(
	#latest == 2 and notice("two") ~= nil and notice("transient") == nil,
	"Persistent did not return after transient expiry"
)
-- Quiet mode (a new player's Day 1 lessons, 2026-11-21): finds aren't shown; the objective keeps its
-- slot and everything else shows as usual.
reset()
API.SetQuietMode(true)
API.Show("objective", "Mine Ore!", "Tip")
API.Show("discovery:Coal", "Coal Discovered!", "Good", 3)
API.Show("refined:Iron", "+1 Iron", "Good", 3)
API.Show("index:Battery", "Battery Added to the Index", "Good", 3)
expect(
	notice("discovery:Coal") == nil
		and notice("refined:Iron") == nil
		and notice("index:Battery") == nil
		and notice("objective") ~= nil
		and #latest == 1,
	"Quiet mode drops discoveries, refines and Index finds"
)
API.Show("lesson-payoff", "Air Drains Outside", "Good", 3)
API.Show("oops", "Too Far", "Problem", 3)
expect(
	notice("lesson-payoff") ~= nil and notice("objective") ~= nil and notice("oops") == nil,
	"Quiet mode keeps the objective beside other news, and a problem waits its turn"
)
API.SetQuietMode(false)
API.Show("discovery:Iron", "Iron Discovered!", "Good", 3)
advance(life("Air Drains Outside", 3))
expect(notice("oops") ~= nil and notice("discovery:Iron") == nil, "The waiting problem goes first")
advance(life("Too Far", 3))
expect(notice("discovery:Iron") ~= nil, "Finds show again after quiet mode")
reset()
detach()
local freshDetach = API.Bind(delivered, true)
detach()
API.Show("newbind", "New", "Tip")
expect(notice("newbind") ~= nil, "Stale binding cleanup removed the replacement listener")
freshDetach()
reset()
API.SetPlaceKind("Lobby")
API.Show("lobby", "Ignored", "Good", 5)
expect(pendingJobs() == 0, "Lobby calls scheduled work")
API.SetPlaceKind("Game")
detach = API.Bind(delivered, true)
expect(#latest == 0, "Lobby retained notification state")
detach()

local artistColor = Color3.fromRGB(93, 255, 5)
local function makeRoot(): any
	local main = Instance.new("Frame")
	main.Name = "Main"
	local holder = child(main, "Frame", "Notifications")
	child(holder, "UIListLayout", "UIListLayout").SortOrder = Enum.SortOrder.Name
	local template = child(holder, "ImageLabel", "Bck")
	local label = child(template, "TextLabel", "TaskT")
	label.Text = "Pick Up Fuel!"
	label.MaxVisibleGraphemes = -1
	child(template, "UIListLayout", "UIListLayout")
	child(child(template, "Frame", "MarkH"), "ImageLabel", "Icon").ImageColor3 = artistColor
	return main
end
local root: any = nil
local visible = true
local registrations = 0
local registered: { [any]: boolean } = {}
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.IsGroupVisible(group: string): boolean
	expect(group == "notifications", "Incorrect visibility group")
	return visible
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(group == "notifications" and piece.Parent == root, "Incorrect registered group/root")
	registrations += 1
	registered[piece] = true
	piece.Visible = visible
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
local function holderOf(main: any): any
	return main:FindFirstChild("Notifications")
end
local function rowOf(key: string): any
	local wrapper = holderOf(root):FindFirstChild(key)
	return if wrapper then wrapper:FindFirstChild(key) else nil
end
local function labelOf(key: string): any
	return assert(rowOf(key), "Missing row " .. key):FindFirstChild("TaskT")
end
local function setVisible(nextVisible: boolean): ()
	visible = nextVisible
	if root then
		holderOf(root).Visible = nextVisible
	end
	Controller.Changed:Fire()
	advance(0)
end

API.Show("objective", "Pick Up Fuel!", "Tip")
local stop = View.Start(Controller)
expect(registrations == 0, "Missing root registered a view")
local first = makeRoot()
changeRoot(first)
expect(not takeCues().notify_tip, "A notice already waiting when the view binds must not chime")
local template = holderOf(first):FindFirstChild("Bck")
expect(
	holderOf(first):FindFirstChildOfClass("UIListLayout").SortOrder == Enum.SortOrder.LayoutOrder,
	"Notification layout must respect newest-first LayoutOrder"
)
expect(not template.Visible and template:FindFirstChild("TaskT").Text == "Pick Up Fuel!", "Artist template changed")
local label = labelOf("objective")
expect(
	label.Text == "Pick Up Fuel!" and label.MaxVisibleGraphemes == 0,
	"Typing must assign full text once and start at zero"
)
advance(HUDConfig.MOTION.NOTIFICATION_IN.DURATION)
expect(label.MaxVisibleGraphemes == 0, "Typing must wait for entrance to finish")
advance(1 / CONFIG.TYPE_CHARS_PER_SECOND)
expect(label.MaxVisibleGraphemes == 1, "Typing did not advance exactly one grapheme")
API.Show("objective", "Pick Up Fuel!", "Tip")
expect(label.MaxVisibleGraphemes == 1, "Same-key refresh reset typing")
advance(2 / CONFIG.TYPE_CHARS_PER_SECOND + 0.000001)
expect(label.MaxVisibleGraphemes == 3 and label.Text == "Pick Up Fuel!", "Typing rebuilt text or skipped steps")
setVisible(false)
advance(1)
expect(label.MaxVisibleGraphemes == 3, "Hidden typing did not pause")
API.Show("queued", "Waited", "Good", 3)
expect(rowOf("queued") == nil, "Hidden arrival created a row")
setVisible(true)
expect(labelOf("queued").MaxVisibleGraphemes == 0, "Queued message did not begin when visible")
expect(takeCues().notify_good, "A new Good row chimes when it appears")
expect(rowOf("objective").Position.Y.Offset < 0, "A row already on screen replays its entrance when the group returns")
advance(HUDConfig.MOTION.NOTIFICATION_IN.DURATION)
expect(rowOf("objective").Position.Y.Offset == 0, "The returning row settles in its slot")
API.Update("objective", "Mine Ore!")
expect(label.Text == "Mine Ore!" and label.MaxVisibleGraphemes == -1, "Update retyped instead of swapping")
local objectiveDot = rowOf("objective"):FindFirstChild("MarkH"):FindFirstChild("Icon"):FindFirstChildOfClass("UIScale")
expect(
	objectiveDot.Scale == 0 and TweenService.created[#TweenService.created].instance == objectiveDot,
	"A finished Update reveals the dot"
)
API.Show("objective", "New Goal", "Problem")
expect(label.MaxVisibleGraphemes == 0, "Changed Show must retype")
expect(objectiveDot.Scale == 0, "Retyping hides the dot until the new text is typed")
local color = rowOf("objective"):FindFirstChild("MarkH"):FindFirstChild("Icon").ImageColor3
expect(
	color.R == CONFIG.PROBLEM_COLOR.R and color.G == CONFIG.PROBLEM_COLOR.G and color.B == CONFIG.PROBLEM_COLOR.B,
	"Problem color incorrect"
)
API.Show("objective", "New Goal", "Good")
expect(
	rowOf("objective"):FindFirstChild("MarkH"):FindFirstChild("Icon").ImageColor3 == artistColor,
	"Good did not restore captured artist green"
)
expect(next(takeCues()) == nil, "Text and kind changes on an existing row must not chime")
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
expect(
	label.MaxVisibleGraphemes == -1 and labelOf("queued").MaxVisibleGraphemes == -1,
	"Reduced motion did not finish existing rows"
)
-- Two pills fit (2026-11-21): the waited notice leaves first (at once, under reduced motion).
API.Clear("queued")
API.Show("reduced", "Instant", "Good", 3)
expect(labelOf("reduced").MaxVisibleGraphemes == -1, "Reduced motion typed new text")
expect(
	rowOf("reduced"):FindFirstChild("MarkH"):FindFirstChild("Icon"):FindFirstChildOfClass("UIScale").Scale == 1,
	"Reduced motion shows the dot at once"
)
expect(rowOf("reduced").LayoutOrder < rowOf("objective").LayoutOrder, "Newest row is not above older rows")
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
API.Clear("reduced")
API.Show("unicode", "e\u{301}x", "Good", 1)
expect(rowOf("unicode") == nil, "New row must wait while an exiting pill occupies the last slot")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
advance(HUDConfig.MOTION.NOTIFICATION_IN.DURATION)
advance(1 / CONFIG.TYPE_CHARS_PER_SECOND)
expect(labelOf("unicode").MaxVisibleGraphemes == 1, "Combining glyph did not count as one grapheme")
advance(1 / CONFIG.TYPE_CHARS_PER_SECOND)
expect(labelOf("unicode").MaxVisibleGraphemes == -1, "Grapheme completion boundary incorrect")
setVisible(false)
advance(4)
setVisible(true)
expect(rowOf("unicode") ~= nil, "Hidden time used up a shown notice's reading time")
advance(3)
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
expect(
	rowOf("queued") == nil and rowOf("unicode") == nil and rowOf("objective") ~= nil,
	"Expiry after the HUD returned did not reconcile rows"
)
local oldRow = rowOf("objective")
local oldScheduled = table.clone(scheduled)
local second = makeRoot()
changeRoot(second)
expect(oldRow._destroyed and registered[holderOf(first)] == nil, "Root replacement leaked old clones or registration")
expect(
	holderOf(first):FindFirstChildOfClass("UIListLayout").SortOrder == Enum.SortOrder.Name,
	"Root replacement did not restore artist layout sort"
)
expect(first.DescendantAdded:Count() == 0 and first.DescendantRemoving:Count() == 0, "Old root subscriptions leaked")
expect(
	rowOf("objective") ~= nil and not holderOf(second):FindFirstChild("Bck").Visible,
	"Root replacement did not restore persistent messages"
)
for _, job in oldScheduled do
	job.callback()
end
local beforeUnrelated = registrations
child(second, "Frame", "Decoration")
advance(0)
expect(registrations == beforeUnrelated, "Unrelated descendant rebound notifications")
local icon = holderOf(second):FindFirstChild("Bck"):FindFirstChild("MarkH"):FindFirstChild("Icon")
icon.Parent = nil
advance(0)
expect(not holderOf(second).Visible, "Incomplete artist template remained registered")
icon.Parent = holderOf(second):FindFirstChild("Bck"):FindFirstChild("MarkH")
advance(0)
expect(holderOf(second).Visible and rowOf("objective") ~= nil, "Late template icon did not rebind")
local finalRow = rowOf("objective")
local capturedJobs = table.clone(scheduled)
stop()
stop()
expect(finalRow._destroyed and not holderOf(second).Visible, "Cleanup leaked clones/visibility")
expect(
	holderOf(second):FindFirstChildOfClass("UIListLayout").SortOrder == Enum.SortOrder.Name,
	"Cleanup did not restore artist layout sort"
)
expect(
	Controller.Changed:Count() == 0
		and localPlayer:GetAttributeChangedSignal(CONFIG.REDUCED_MOTION_ATTRIBUTE):Count() == 0,
	"Cleanup leaked subscriptions"
)
for _, job in capturedJobs do
	job.callback()
end
advance(1)
expect(holderOf(second):FindFirstChild("objective") == nil, "Stale callbacks revived cleaned view")
reset()

-- A cleared row stays until its exit completes, and a returning
-- key supersedes that exit without destroying its reused row or restarting the queue.
root = makeRoot()
visible = true
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
local stopMotion = View.Start(Controller)
API.Show("changing", "Changed Kind", "Problem")
API.Show("changing", "Changed Kind", "Good")
advance(HUDConfig.MOTION.NOTIFICATION_IN.DURATION + 1 / CONFIG.TYPE_CHARS_PER_SECOND + 0.000001)
expect(labelOf("changing").MaxVisibleGraphemes == 1, "Superseding dot fade during arrival must not stall typing")
API.Clear("changing")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
API.Show("leaving", "First", "Good", 20)
local leaving = rowOf("leaving")
advance(HUDConfig.MOTION.NOTIFICATION_IN.DURATION)
API.Show("second", "Second", "Good", 20)
API.Show("third", "Third", "Good", 20)
API.Show("fourth", "Fourth", "Good", 20)
-- Two pills fit (2026-11-21), so the third and fourth timed notices wait.
expect(
	rowOf("third") == nil and rowOf("fourth") == nil and rowOf("leaving") == leaving,
	"Timed notices past the cap must queue, not evict"
)
API.Clear("leaving")
expect(not leaving._destroyed and rowOf("leaving") == leaving, "A cleared pill must animate out before destroy")
expect(rowOf("third") == nil, "The next physical pill must wait for the exit")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION - 0.001)
expect(not leaving._destroyed, "Cleared pill destroyed before configured exit duration")
advance(0.001)
expect(leaving._destroyed and rowOf("leaving") == nil, "Cleared pill must be removed on exit completion")
expect(
	rowOf("third") ~= nil and labelOf("third").MaxVisibleGraphemes == 0 and rowOf("fourth") == nil,
	"Freed slot must admit the next waiting row before starting its entrance and typing"
)
API.Clear("second")
local returning = rowOf("third")
API.Clear("third")
API.Show("third", "Returned", "Tip")
expect(rowOf("third") == returning and not returning._destroyed, "Returning key must reuse and cancel its exiting row")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
expect(rowOf("third") == returning and not returning._destroyed, "Stale exit callback destroyed the returned pill")
local tweensBeforeUpdate = #TweenService.created
API.Update("third", "Updated")
local updateTweens = {}
for index = tweensBeforeUpdate + 1, #TweenService.created do
	local tween = TweenService.created[index]
	if tween.props.Scale == HUDConfig.MOTION.NOTIFICATION_UPDATE.SCALE then
		table.insert(updateTweens, tween)
	end
end
expect(#updateTweens == 1 and updateTweens[1].info.Reverses, "Persistent Update must bump once without retyping")
expect(labelOf("third").MaxVisibleGraphemes == -1, "Motion update must keep full text visible")

-- Two pills fit (2026-11-21): the fourth notice, now on screen, leaves first.
API.Clear("fourth")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)

-- The dot stays hidden until the message has typed out, then bounces in from its center.
API.Show("problem", "Problem", "Problem")
local problemIcon = rowOf("problem"):FindFirstChild("MarkH"):FindFirstChild("Icon")
local problemDot = problemIcon:FindFirstChildOfClass("UIScale")
expect(problemDot ~= nil and problemDot.Scale == 0, "A new pill's dot starts hidden")
advance(HUDConfig.MOTION.NOTIFICATION_IN.DURATION + 6 / CONFIG.TYPE_CHARS_PER_SECOND + 0.000001)
expect(
	labelOf("problem").MaxVisibleGraphemes == 6 and problemDot.Scale == 0,
	"The dot must wait for the last character"
)
advance(1 / CONFIG.TYPE_CHARS_PER_SECOND)
local pop = TweenService.created[#TweenService.created]
expect(
	labelOf("problem").MaxVisibleGraphemes == -1
		and pop.instance == problemDot
		and pop.props.Scale == 1
		and pop.info.EasingStyle == Enum.EasingStyle.Bounce
		and pop.info.EasingDirection == Enum.EasingDirection.Out,
	"Once the text is typed, the dot bounces in"
)
expect(problemDot.Scale == 0, "The bounce grows the dot from nothing")
advance(HUDConfig.MOTION.NOTIFICATION_DOT.DURATION)
expect(problemDot.Scale == 1, "The bounce settles the dot at full size")
local blink = TweenService.created[#TweenService.created]
expect(
	blink.instance.Name == "Icon" and blink.info.Reverses and blink.info.RepeatCount == 1,
	"Problem dot must blink exactly twice using reversible tween repeats"
)
expect(blink.info.Time * 2 == 0.12, "Each Problem blink must take 0.12 seconds")
API.Clear("third")
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
expect(returning._destroyed and rowOf("third") == nil, "Reduced motion must settle an in-flight exit immediately")
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
API.Show("cleanup", "Do Not Type Later", "Tip")
local cleanupRow = rowOf("cleanup")
local interruptedJobs = table.clone(scheduled)
stopMotion()
for _, job in interruptedJobs do
	if job.cancelled then
		job.callback()
	end
end
expect(
	cleanupRow._destroyed and rowOf("cleanup") == nil,
	"Cleanup during arrival must cancel motion/typing and remove helpers"
)
reset()
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)

-- Capacity includes exiting rows even during a burst. Deferred admission always
-- consults the newest published snapshot and never revives an expired notice.
root = makeRoot()
visible = true
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
local stopBurst = View.Start(Controller)
local observedRows: { [string]: boolean } = {}
local function physicalCount(): number
	local count = 0
	for _, instance in holderOf(root):GetChildren() do
		if instance:IsA("Frame") and instance:FindFirstChild(instance.Name) then
			count += 1
		end
	end
	return count
end
local addedConnection = holderOf(root).ChildAdded:Connect(function(instance: any): ()
	if instance:IsA("Frame") then
		observedRows[instance.Name] = true
		expect(physicalCount() <= CONFIG.MAX_VISIBLE, "Notification burst exceeded the physical pill limit")
	end
end)
for index = 1, 8 do
	API.Show("burst" .. tostring(index), "Burst " .. tostring(index), "Good", 20)
	if index > CONFIG.MAX_VISIBLE then
		API.Clear("burst" .. tostring(index - CONFIG.MAX_VISIBLE))
	end
	expect(physicalCount() <= CONFIG.MAX_VISIBLE, "Show admitted more physical pills than fit")
end
-- Two pills fit (2026-11-21): the two cleared first still occupy the slots while they exit.
expect(
	physicalCount() == CONFIG.MAX_VISIBLE and rowOf("burst8") == nil,
	"Burst arrivals must wait behind still-visible exits"
)
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
expect(
	rowOf("burst8") ~= nil and rowOf("burst7") ~= nil and rowOf("burst6") == nil,
	"Only latest snapshot rows should enter after burst exits"
)
expect(
	not observedRows.burst4 and not observedRows.burst5 and not observedRows.burst6,
	"Superseded deferred notices must never be admitted"
)
API.Show("waitsTurn", "Waits Its Turn", "Good", 0.1)
expect(rowOf("waitsTurn") == nil, "A timed notice past the cap must wait for a free slot")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
expect(not observedRows.waitsTurn, "A waiting notice must not push out a shown one")
API.Clear("burst7")
expect(rowOf("waitsTurn") == nil, "A waiting notice must still wait for the exit")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
expect(rowOf("waitsTurn") ~= nil, "A waiting notice must enter once a slot frees")
setVisible(false)
advance(5)
setVisible(true)
advance(0)
expect(rowOf("waitsTurn") ~= nil, "Hidden time must not use up a shown notice's reading time")
local reused = rowOf("burst8")
API.Clear("burst8")
API.Show("burst8", "Returned Again", "Tip")
expect(
	rowOf("burst8") == reused and physicalCount() <= CONFIG.MAX_VISIBLE,
	"Returning existing key must reuse its slot during exit"
)
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
for index = 9, 14 do
	API.Show("burst" .. tostring(index), "Instant " .. tostring(index), "Good", 20)
	API.Clear(if index == 9 then "waitsTurn" else "burst" .. tostring(index - 1))
	expect(physicalCount() <= CONFIG.MAX_VISIBLE, "Reduced motion synchronous exits must preserve capacity")
end
advance(0)
expect(
	rowOf("burst14") ~= nil and rowOf("burst13") == nil and rowOf("burst8") ~= nil,
	"Reduced admission must use the latest snapshot without recursion"
)
addedConnection:Disconnect()
stopBurst()
reset()

-- One moment, one sound. A notice whose moment already has its own sound stays quiet,
-- rows that appear together play only the most urgent kind, and a key that returns
-- while its pill is still sliding out chimes again.
root = makeRoot()
visible = true
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
local stopCues = View.Start(Controller)
table.clear(cuePlays)
API.Show("rescue", "Astronaut Stored", "Good", 20)
expect(#cuePlays == 0, "A rescue Good notice must leave the sound to the rescue chime or sack store")
API.Show("raid", "3 Enemies Left", "Problem")
expect(#cuePlays == 0, "The raid notice must leave the sound to the raid banner")
API.Clear("raid")
API.Clear("rescue")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
API.Show("rescue", "Shield Offline", "Problem", 20)
expect(#cuePlays == 1 and cuePlays[1] == "notify_problem", "A rescue refusal keeps its Problem cue")
API.Clear("rescue")
advance(HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
table.clear(cuePlays)
setVisible(false)
-- Two pills fit (2026-11-21), so two queue here.
API.Show("goodLater", "Good", "Good", 20)
API.Show("problemLater", "Problem", "Problem", 20)
setVisible(true)
expect(rowOf("goodLater") ~= nil and rowOf("problemLater") ~= nil, "Queued rows appear together once the HUD returns")
expect(#cuePlays == 1 and cuePlays[1] == "notify_problem", "Rows that appear together play only the most urgent cue")
table.clear(cuePlays)
API.Clear("goodLater")
API.Show("goodLater", "Good Again", "Good", 20)
expect(#cuePlays == 1 and cuePlays[1] == "notify_good", "A fresh notice for a key still sliding out chimes again")
table.clear(cuePlays)
stopCues()
reset()

-- Tutorial step cards: a spotlight notice pops a copy of its pill at the screen centre,
-- holds, then glides into its slot; other new pills wait until it lands.
root = makeRoot()
root.AbsoluteSize = Vector2.new(1000, 800)
visible = true
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, false)
local stopSpotlight = View.Start(Controller)
local SPOT = CONFIG.SPOTLIGHT
local function ghostOf(main: any): any
	return main:FindFirstChild(SPOT.GHOST_NAME)
end
local spotlightSeconds = HUDConfig.MOTION.NOTIFICATION_SPOTLIGHT_IN.DURATION
	+ SPOT.HOLD_SECONDS
	+ HUDConfig.MOTION.NOTIFICATION_SPOTLIGHT_OUT.DURATION
API.Show("objective", "Mine Coal 0/3", "Tip", nil, true)
expect(ghostOf(root) == nil, "The step card waits for layout before popping")
advance(0)
local ghost = ghostOf(root)
expect(ghost ~= nil and ghost.Parent == root, "A step card must pop a copy of its pill on the HUD root")
expect(registered[ghost] == true and ghost.Visible, "The card must be registered with the notifications group")
expect(
	ghost.ImageTransparency == 0 and ghost:FindFirstChild("TaskT").TextTransparency == 0,
	"The card must use the template's own transparencies, not the row's entrance fade"
)
expect(not rowOf("objective").Visible, "The pill stays hidden in its slot while its card is centred")
expect(
	ghost:FindFirstChild("TaskT").Text == "Mine Coal 0/3" and ghost:FindFirstChild("TaskT").MaxVisibleGraphemes == -1,
	"The card shows its whole text at once"
)
expect(
	ghost.Position.X.Scale == 0.5 and ghost.Position.Y.Scale == SPOT.CENTER_Y_SCALE,
	"The card pops at the screen centre"
)
-- A short notice that arrives while the card is up must not run out its time unseen.
API.Show("waiting", "Ore!", "Good", 1)
local waitingSeconds = life("Ore!", 1)
expect(waitingSeconds < spotlightSeconds, "Fixture: the held notice must be shorter than the card")
expect(rowOf("waiting") == nil, "New pills wait while a step card is centred")
API.Update("objective", "Mine Coal 1/3")
expect(ghost:FindFirstChild("TaskT").Text == "Mine Coal 1/3", "A count change shows on the centred card")
local objectiveWrapper = holderOf(root):FindFirstChild("objective")
objectiveWrapper.AbsoluteSize = Vector2.new(300, 60)
expect(
	math.abs(ghost.Size.X.Scale - 300 / 1000) < 1e-9,
	"The centred card must follow the row's width once it is fitted"
)
advance(spotlightSeconds - 0.01)
expect(ghostOf(root) == ghost, "The card stays up for its pop, hold and glide")
advance(0.011)
expect(ghostOf(root) == nil and ghost._destroyed, "The card is removed once it lands")
expect(registered[ghost] == nil, "The landed card must be unregistered")
expect(
	rowOf("objective").Visible and labelOf("objective").MaxVisibleGraphemes == -1,
	"The landed pill shows its full text"
)
expect(rowOf("waiting") ~= nil, "Waiting pills are admitted once the card lands")
advance(waitingSeconds - 0.05)
expect(rowOf("waiting") ~= nil and not rowOf("waiting")._destroyed, "A held notice keeps its full reading time")
advance(0.1 + HUDConfig.MOTION.NOTIFICATION_OUT.DURATION)
expect(rowOf("waiting") == nil, "A held notice still expires after its reading time")
API.Show("objective", "Mine Coal 1/3", "Tip", nil, true)
advance(0)
expect(ghostOf(root) == nil, "The same text never pops again")
API.Show("objective", "Grab Coal 1/3", "Tip")
advance(0)
expect(ghostOf(root) == nil, "Only spotlight notices pop")
API.Show("objective", "Grind Coal 1/3", "Tip", nil, true)
advance(0)
expect(ghostOf(root) ~= nil, "A new step's card pops again")
API.Clear("objective")
expect(ghostOf(root) == nil, "Clearing the step ends its card")
-- A banner that hides the notices before a new card's pop: the card pops once they return.
API.Show("objective", "Store Coal 0/3", "Tip", nil, true)
setVisible(false)
expect(ghostOf(root) == nil, "A step card must not pop while the notices are hidden")
setVisible(true)
advance(0)
expect(ghostOf(root) ~= nil, "A step card hidden before its pop must pop once the notices return")
API.Clear("objective")
expect(ghostOf(root) == nil, "Clearing the returned step ends its card")
-- A tappable pill (the goal line) carries an invisible button that calls its handler.
local taps = 0
API.SetActivated("objective", function(): ()
	taps += 1
end)
API.Show("objective", "Reach Generator Lv 3", "Tip")
advance(0)
local tapWrapper = holderOf(root):FindFirstChild("objective")
local tapButton = if tapWrapper then tapWrapper:FindFirstChild(CONFIG.TAP.BUTTON_NAME) else nil
expect(tapButton ~= nil and tapButton.ClassName == "TextButton", "A tappable pill gets a tap button")
expect(tapButton.Text == "" and tapButton.BackgroundTransparency == 1, "The tap button is invisible")
expect(
	tapButton.Size.Y.Offset == CONFIG.TAP.PAD_PIXELS * 2 and tapButton.Size.Y.Scale == 1,
	"The tap button reaches past the pill for a finger"
)
tapButton.Activated:Fire()
expect(taps == 1, "Tapping the pill calls its handler")
API.SetActivated("objective", nil)
advance(0)
expect(tapWrapper:FindFirstChild(CONFIG.TAP.BUTTON_NAME) == nil, "The button goes once the pill is plain again")
API.Activate("objective")
expect(taps == 1, "A plain pill ignores Activate")
API.Clear("objective")
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)
API.Show("objective", "Craft Bracelet", "Tip", nil, true)
advance(0)
expect(ghostOf(root) == nil and rowOf("objective").Visible, "Reduced motion shows the step in its slot without a card")
stopSpotlight()
reset()
localPlayer:SetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE, true)

-- The real controller owns cinematic/crafting gates while retaining spectating/output notifications.
local integrationStop: (() -> ())? = nil
modules.HUDNotificationView = {
	Start = function(controller: any): () -> ()
		local cleanup = View.Start(controller)
		integrationStop = cleanup
		return cleanup
	end,
}
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
local screenGui = child(playerGui, "ScreenGui", "HUD")
local integratedRoot = makeRoot()
integratedRoot.Parent = screenGui
workspace:SetAttribute(HUDConfig.ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.NORMAL_RUN)
API.Show("integration", "Shown", "Tip")
local actualController = environment.require("HUDController")
actualController.Init()
advance(0)
expect(
	integrationStop ~= nil and holderOf(integratedRoot).Visible,
	"HUDController.Init did not start/register notification view"
)
localPlayer:SetAttribute(HUDConfig.ATTRIBUTES.RUN_PARTICIPANT, true)
localPlayer:SetAttribute(HUDConfig.ATTRIBUTES.IS_ALIVE, false)
expect(holderOf(integratedRoot).Visible, "Spectating hid notifications")
localPlayer:SetAttribute(HUDConfig.ATTRIBUTES.CRAFTING_ACTIVE, true)
expect(not holderOf(integratedRoot).Visible, "Crafting did not hide notifications")
localPlayer:SetAttribute(HUDConfig.ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE, true)
expect(holderOf(integratedRoot).Visible, "Crafting output did not allow notifications")
workspace:SetAttribute(HUDConfig.ATTRIBUTES.CINEMATIC_ACTIVE, true)
expect(not holderOf(integratedRoot).Visible, "Cinematic did not hide notifications")
workspace:SetAttribute(HUDConfig.ATTRIBUTES.CINEMATIC_ACTIVE, false)
expect(holderOf(integratedRoot).Visible, "Notifications did not return after cinematic")
local announceBanner = assert(bannerShowing, "HUDController did not give the banner a showing callback")
announceBanner(true)
advance(HUDConfig.MOTION.GROUP_OUT.DURATION)
expect(not holderOf(integratedRoot).Visible, "A showing banner did not clear the notifications")
expect(
	actualController.IsGroupVisible("hotbar") == actualController.IsGroupEligible("hotbar"),
	"A banner hid more than its groups"
)
announceBanner(false)
advance(0)
expect(holderOf(integratedRoot).Visible, "Notifications did not return as the banner faded")
local cleanupIntegrated = integrationStop :: () -> ()
cleanupIntegrated()
reset()
advance(0) -- Controller releases detached row snapshots in a deferred ancestry check.
expect(pendingJobs() == 0, "Cleanup retained scheduled notification work")
print("PASS " .. tostring(assertions) .. " HUD notification queue/view checks")
