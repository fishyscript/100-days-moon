--!strict
-- Production view with deterministic engine/tween doubles from the other HUD suites.
local player = Instance.new("Player")
local workspace = Instance.new("Workspace")
local playerGui = child(player, "PlayerGui", "PlayerGui")
local hud = child(playerGui, "ScreenGui", "HUD")
hud.DisplayOrder = 5
local root = child(hud, "Frame", "Main")
function methods:FindFirstAncestorWhichIsA(class: string): any
	local parent = self.Parent
	while parent do
		if parent:IsA(class) then
			return parent
		end
		parent = parent.Parent
	end
	return nil
end
function task.spawn(callback: () -> ()): any
	return task.defer(callback)
end
GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_REVISION = "DayOneRevision"
GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT = "DayOneStartedAt"
GameConfig.RAIDS.ATTRIBUTES = { ID = "RaidId", NUMBER = "RaidNumber", STATE = "RaidState" }
GameConfig.RAIDS.STATES = { ACTIVE = "Active" }
GameConfig.RAIDS.WARNING = { CYCLES_ATTRIBUTE_NAME = "RaidCyclesUntilNext", RAID_DAY_ATTRIBUTE_NAME = "RaidStartDay" }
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
function TweenService:GetValue(alpha: number, style: any, direction: any): number
	expect(
		style == Enum.EasingStyle.Linear and direction == Enum.EasingDirection.Out,
		"configured raid underline easing"
	)
	return alpha
end
-- Roblox stores UDim offsets as whole pixels, truncating toward zero.
local function whole(value: number): number
	return if value < 0 then math.ceil(value) else math.floor(value)
end
local pixelUDim2: any = {
	new = function(xs: number, xo: number, ys: number, yo: number): any
		return UDim2.new(xs, whole(xo), ys, whole(yo))
	end,
	fromOffset = function(x: number, y: number): any
		return UDim2.new(0, whole(x), 0, whole(y))
	end,
	fromScale = UDim2.fromScale,
}
-- Real fonts measure fractional widths; the last result per text is what layout must fit.
local GLYPH_WIDTH_RATIO = 0.4987
local measured: { [string]: any } = {}
local function measure(text: string, size: number, maxWidth: number): any
	local rawWidth = #text * size * GLYPH_WIDTH_RATIO
	local bounds = vector2(math.min(maxWidth, rawWidth), size * math.max(1, math.ceil(rawWidth / maxWidth)))
	measured[text] = { bounds = bounds, size = size, maxWidth = maxWidth }
	return bounds
end
local environment: any = setmetatable({
	utf8 = fixtureUtf8,
	Instance = Instance,
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim2 = pixelUDim2,
	Vector2 = Vector2,
	task = task,
	Font = {
		new = function(...: any): any
			return { args = { ... } }
		end,
	},
	Color3 = {
		new = function(...: any): any
			return { ... }
		end,
		fromRGB = function(...: any): any
			return { ... }
		end,
	},
	script = { Parent = { GameConfig = "GameConfig" } },
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = player }
			elseif name == "Workspace" then
				return workspace
			elseif name == "TweenService" then
				return TweenService
			elseif name == "TextService" then
				return {
					GetTextSize = function(_self: any, text: string, size: number, _font: any, bounds: any): any
						return measure(text, size, bounds.X)
					end,
					GetTextBoundsAsync = function(_self: any, params: any): any
						return measure(params.Text, params.Size, params.Width)
					end,
				}
			elseif name == "ReplicatedStorage" then
				return {
					Shared = {
						Config = { GameConfig = "GameConfig", HUDConfig = "HUDConfig" },
						Modules = { HUDBannerRules = "HUDBannerRules", SoundCues = "SoundCues" },
					},
				}
			end
			error("Unexpected banner service " .. name)
		end,
	},
}, { __index = getfenv() })
-- Records stingers; SoundCues itself is client audio with no offline engine.
local cuePlays: { string } = {}
local function takeCues(): { [string]: boolean }
	local played: { [string]: boolean } = {}
	for _, name in cuePlays do
		played[name] = true
	end
	table.clear(cuePlays)
	return played
end
local modules: any = {
	GameConfig = GameConfig,
	SoundCues = {
		play = function(name: string, _options: any?): ()
			table.insert(cuePlays, name)
		end,
	},
}
environment.require = function(name: string): any
	if modules[name] then
		return modules[name]
	end
	local fn = assert(loadstring(assert(sources[name]), "@" .. name))
	setfenv(fn, environment)
	modules[name] = fn()
	return modules[name]
end
local config = environment.require("HUDConfig")
workspace:SetAttribute("RunState", "Active")
workspace:SetAttribute("RunOpeningPhase", "NormalRun")
workspace:SetAttribute("CurrentDay", 5)
workspace:SetAttribute("DayOneRevision", 1)
workspace:SetAttribute("DayOneStartedAt", 20)
local changed = makeSignal()
local showingCalls: { boolean } = {}
local stop = environment.require("HUDBanner").Start(
	playerGui,
	function(): any
		return root
	end,
	changed,
	function(showing: boolean): ()
		table.insert(showingCalls, showing)
	end
)
local gui = assert(playerGui:FindFirstChild("HUDBanner"))
gui.AbsoluteSize = vector2(800, 400)
advance(0)
local group = assert(gui:FindFirstChild("Banner", true))
local title = group:FindFirstChild("Title"):FindFirstChild("Text")
local subtitle = group:FindFirstChild("Subtitle"):FindFirstChild("Text")
local fitPad = 1 + config.BANNER.FIT_PADDING_RATIO
local fitViewports = {
	vector2(800, 400),
	vector2(1280, 720),
	vector2(1366, 768),
	vector2(2560, 1440),
	vector2(3840, 2160),
	vector2(812, 375),
	vector2(375, 812),
	vector2(390, 844),
	vector2(360, 640),
	vector2(1024, 1366),
}
for height = 600, 1440 do
	table.insert(fitViewports, vector2(1920, height))
	table.insert(fitViewports, vector2(math.floor(height * 1.7777), height))
end
-- Both labels wrap inside one-line CanvasGroups, so any box under its measured text loses words.
local function expectFit(viewport: any, label: string): ()
	local titleGroup, subtitleGroup = group:FindFirstChild("Title"), group:FindFirstChild("Subtitle")
	local brushLine, dot = group:FindFirstChild("BrushLine"), subtitleGroup:FindFirstChild("Dot")
	local titleFit, subFit = measured[title.Text], measured[subtitle.Text]
	local maxWidth = math.floor(viewport.X * config.BANNER.MAX_WIDTH_SCALE)
	local where = `{label} at {viewport.X}x{viewport.Y}`
	-- A plain day has no subtitle since 2026-11-21: no row, and the banner ends under the stroke.
	if subtitle.Text == "" then
		expect(not subtitleGroup.Visible, `a plain day hides the subtitle row {where}`)
		expect(title.TextSize == math.floor(title.TextSize) and titleFit.size == title.TextSize, `title size {where}`)
		local plainWidth = titleGroup.Size.X.Offset
		expect(plainWidth >= math.ceil(titleFit.bounds.X), `title box fits measured text {where}`)
		expect(plainWidth >= titleFit.bounds.X * fitPad - 1, `title box keeps fit padding {where}`)
		expect(titleGroup.Size.Y.Offset >= math.ceil(titleFit.bounds.Y), `title box fits measured lines {where}`)
		expect(plainWidth <= group.Size.X.Offset, `title inside banner {where}`)
		expect(group.Size.X.Offset <= maxWidth, `banner within max width {where}`)
		local plainStroke =
			math.min(maxWidth, math.max(titleFit.bounds.X, title.TextSize * config.BANNER.LINE_MIN_WIDTH_TITLE_RATIO))
		expect(
			brushLine.Size.X.Offset == whole(plainStroke * config.BANNER.LINE_WIDTH_RATIO),
			`brush follows the title {where}`
		)
		expect(
			brushLine.Position.Y.Offset + brushLine.Size.Y.Offset <= group.Size.Y.Offset + 1,
			`the stroke ends inside the banner {where}`
		)
		return
	end
	expect(subtitleGroup.Visible, `a subtitle shows its row {where}`)
	expect(title.TextSize == math.floor(title.TextSize) and titleFit.size == title.TextSize, `title size {where}`)
	expect(subtitle.TextSize == math.floor(subtitle.TextSize) and subFit.size == subtitle.TextSize, `sub size {where}`)
	local titleWidth, subWidth = titleGroup.Size.X.Offset, subtitle.Size.X.Offset
	expect(titleWidth >= math.ceil(titleFit.bounds.X), `title box fits measured text {where}`)
	expect(subWidth >= math.ceil(subFit.bounds.X), `subtitle box fits measured text {where}`)
	expect(titleWidth >= titleFit.bounds.X * fitPad - 1, `title box keeps fit padding {where}`)
	expect(subWidth >= subFit.bounds.X * fitPad - 1, `subtitle box keeps fit padding {where}`)
	expect(titleGroup.Size.Y.Offset >= math.ceil(titleFit.bounds.Y), `title box fits measured lines {where}`)
	expect(subtitle.Size.Y.Offset >= math.ceil(subFit.bounds.Y), `subtitle box fits measured lines {where}`)
	expect(subtitle.Position.X.Offset >= dot.Size.X.Offset, `subtitle clears the dot {where}`)
	expect(
		subtitle.Position.X.Offset + subWidth <= subtitleGroup.Size.X.Offset
			and subtitle.Size.Y.Offset <= subtitleGroup.Size.Y.Offset,
		`subtitle inside its group {where}`
	)
	expect(
		titleWidth <= group.Size.X.Offset
			and subtitleGroup.Size.X.Offset <= group.Size.X.Offset
			and subtitleGroup.Position.Y.Offset + subtitleGroup.Size.Y.Offset <= group.Size.Y.Offset,
		`title and subtitle inside banner {where}`
	)
	expect(group.Size.X.Offset <= maxWidth, `banner within max width {where}`)
	local textWidth = math.max(titleFit.bounds.X, subFit.bounds.X + subtitle.Position.X.Offset)
	local stroke = math.min(maxWidth, math.max(textWidth, title.TextSize * config.BANNER.LINE_MIN_WIDTH_TITLE_RATIO))
	expect(brushLine.Size.X.Offset == whole(stroke * config.BANNER.LINE_WIDTH_RATIO), `brush ignores padding {where}`)
end
-- Returns how many viewports wrapped the subtitle onto more than one line.
local function sweepFit(label: string): number
	local restore = gui.AbsoluteSize
	local wrapped = 0
	for _, viewport in fitViewports do
		gui.AbsoluteSize = viewport
		expectFit(viewport, `{label} estimate`)
		advance(0)
		expectFit(viewport, label)
		if subtitle.Text ~= "" and measured[subtitle.Text].bounds.Y > subtitle.TextSize then
			wrapped += 1
		end
	end
	gui.AbsoluteSize = restore
	advance(0)
	return wrapped
end
expect(not group.Visible, "view does not replay join day")
expect(#showingCalls == 0, "no banner, nothing for the HUD to clear")
expect(gui.DisplayOrder == 6 and gui:GetAttribute("RaidCutsceneOverlay") == true, "cinematic overlay and order")
expect(gui.ResetOnSpawn == false and gui.ScreenInsets == Enum.ScreenInsets.None, "fullscreen persistent layer")
expect(next(takeCues()) == nil, "joining mid-run plays no stinger")
workspace:SetAttribute("CurrentDay", 6)
advance(0)
expect(group.Visible and title.Text == "Day 6", "day view trigger")
expect(#showingCalls == 1 and showingCalls[1] == true, "a showing banner tells the HUD once")
expect(takeCues().day_start, "new day plays its stinger")
expect(title.TextSize == 30 and subtitle.TextSize == 16, "phone pixel floors")
expect(group.Size.X.Offset <= 720, "width bounded to 90 percent")
sweepFit("day copy")
expect(#TweenService.created == 2, "title and center draw begin together")
advance(0.1)
expect(#TweenService.created == 4, "subtitle and bouncing dot stagger")
player:SetAttribute("ReducedHudMotion", true)
expect(group:FindFirstChild("Title").GroupTransparency == 0, "reduced motion settles entrance")
workspace:SetAttribute("RaidId", "r1")
workspace:SetAttribute("RaidNumber", 1)
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, true)
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, "r1")
advance(0)
expect(
	title.Text == config.BANNER.COPY.RAID_TITLE and subtitle.Text == config.BANNER.COPY.FIRST_CONTACT_SUBTITLE,
	"first shot replaces day instantly when reduced"
)
expect(takeCues().raid_alarm, "a raid starting during play sounds the alarm")
sweepFit("first contact copy")
workspace:SetAttribute("CurrentDay", 7)
advance(0)
expect(title.Text == config.BANNER.COPY.RAID_TITLE, "showing raid wins newer day")
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, nil)
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
advance(0)
expect(not group.Visible, "coalesced shot and cinematic teardown hides instantly when reduced")
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
workspace:SetAttribute("RaidState", "Active")
advance(0)
expect(not group.Visible, "active state does not replay shown raid")
workspace:SetAttribute("RaidId", "r2")
workspace:SetAttribute("RaidNumber", 2)
advance(0)
expect(group.Visible and subtitle.Text == config.BANNER.COPY.RAID_SUBTITLE, "active fallback later raid")
sweepFit("raid copy")
player:SetAttribute(config.ATTRIBUTES.RECAP_VISIBLE, true)
advance(0)
expect(not group.Visible, "recap immediately hides banner")
player:SetAttribute(config.ATTRIBUTES.RECAP_VISIBLE, false)
player:SetAttribute("ReducedHudMotion", false)
workspace:SetAttribute("CurrentDay", 8)
advance(0)
workspace:SetAttribute("CurrentDay", 9)
advance(0.11)
expect(title.Text == "Day 9", "fast replacement uses latest request")
advance(4)
expect(not group.Visible, "hold then fade completes")
expect(showingCalls[#showingCalls] == false, "a fading banner hands the space back")
for index = 2, #showingCalls do
	expect(showingCalls[index] ~= showingCalls[index - 1], "showing reports only changes")
end
local shadow = group:FindFirstChild("Title"):FindFirstChild("Shadow")
local titleGroup = group:FindFirstChild("Title")
local subtitleGroup = group:FindFirstChild("Subtitle")
local clip = group:FindFirstChild("BrushLine"):FindFirstChild("CenterClip")
local brush = clip:FindFirstChild("Brush")
local dotScale = subtitleGroup:FindFirstChild("Dot"):FindFirstChild("UIScale")
local function raid(id: string): ()
	workspace:SetAttribute("RaidId", id)
	workspace:SetAttribute("RaidNumber", 2)
	advance(0)
end
local function full(): ()
	expect(title.MaxVisibleGraphemes == -1 and shadow.MaxVisibleGraphemes == -1, "title and shadow fully reset")
	expect(clip.Size.X.Scale == 1, "full underline")
end
local titleConnection = title:GetPropertyChangedSignal("Text"):Connect(function(): ()
	expect(title.MaxVisibleGraphemes == 0 and shadow.MaxVisibleGraphemes == 0, "new title never flashes before reveal")
end)
local shadowConnection = shadow:GetPropertyChangedSignal("Text"):Connect(function(): ()
	expect(shadow.MaxVisibleGraphemes == 0, "new shadow never flashes before reveal")
end)
local copy = modules.HUDBannerRules.Copy
local replacementTitle = "A\u{301} B"
local longSubtitle = "Hold the Line Until the Shield Generator Comes Back Online!"
modules.HUDBannerRules.Copy = function(request: any, copyConfig: any): (string, string)
	if request.raidId == "typing3" then
		return replacementTitle, copyConfig.RAID_SUBTITLE
	elseif request.raidId == "long-subtitle" then
		return copyConfig.RAID_TITLE, longSubtitle
	end
	return copy(request, copyConfig)
end
raid("typing1")
expect(title.MaxVisibleGraphemes == 1 and shadow.MaxVisibleGraphemes == 1, "first raid grapheme immediately visible")
expect(
	title.Text == config.BANNER.COPY.RAID_TITLE and shadow.Text == title.Text,
	"full title assigned for stable layout"
)
expect(
	titleGroup.GroupTransparency == 0 and titleGroup.Position.Y.Offset == 0,
	"typed title stays crisp and stationary"
)
expect(clip.AnchorPoint.X == 0 and clip.Position.X.Scale == 0, "raid clip grows from left edge")
expect(brush.AnchorPoint.X == 0 and brush.Position.X.Scale == 0, "brush stays fixed at left edge")
local brushWidth, titleWidth = brush.Size.X.Offset, title.Size.X.Scale
local period = 1 / config.BANNER.MOTION.TYPE_CHARS_PER_SECOND
local count = #title.Text
for n = 2, count do
	advance(period + 0.000001)
	expect(title.MaxVisibleGraphemes == (if n == count then -1 else n), "progressive raid reveal")
	expect(shadow.MaxVisibleGraphemes == title.MaxVisibleGraphemes, "shadow tracks every grapheme")
	expect(brush.Size.X.Offset == brushWidth and title.Size.X.Scale == titleWidth, "typing preserves full geometry")
	expect(math.abs(clip.Size.X.Scale - (n - 1) / (count - 1)) < 0.00001, "underline follows typing progress")
	if n < count then
		expect(
			subtitleGroup.GroupTransparency == 1 and dotScale.Scale == config.BANNER.MOTION.DOT_START_SCALE,
			"subtitle and dot wait for typing"
		)
	end
end
full()
advance(config.BANNER.MOTION.DOT_SECONDS)
expect(subtitleGroup.GroupTransparency == 0 and dotScale.Scale == 1, "subtitle fade and dot bounce after typing")
raid("typing2")
advance(config.BANNER.MOTION.REPLACE_SECONDS)
expect(title.MaxVisibleGraphemes == 1, "back to back raid starts clean")
advance(period * 3)
local stale = scheduled[#scheduled].callback
-- The earliest pending typing callback is deliberately delivered after cancellation.
for _, job in scheduled do
	if not job.cancelled and job.due > clockNow and job.due < clockNow + period * 1.1 then
		stale = job.callback
		break
	end
end
raid("typing3")
advance(config.BANNER.MOTION.REPLACE_SECONDS)
expect(title.MaxVisibleGraphemes == 1, "replacement mid typing starts at first grapheme")
stale()
expect(title.MaxVisibleGraphemes == 1 and shadow.MaxVisibleGraphemes == 1, "stale step cannot write newer raid")
advance(period + 0.000001)
expect(title.MaxVisibleGraphemes == 2 and shadow.MaxVisibleGraphemes == 2, "combining mark counts as one grapheme")
advance(period + 0.000001)
full()
expect(title.Text == replacementTitle and shadow.Text == replacementTitle, "latest raid keeps correct final text")
-- Wrapped subtitles hit the width clamp, so this is what covers the narrower subtitle measure.
raid("long-subtitle")
advance(config.BANNER.MOTION.REPLACE_SECONDS)
expect(group.Visible and subtitle.Text == longSubtitle, "long subtitle copy shown")
expect(sweepFit("long subtitle copy") > 0, "long subtitle wraps on narrow viewports")
advance(1.3)
raid("typing4")
advance(config.BANNER.MOTION.REPLACE_SECONDS + period * 2)
player:SetAttribute(config.ATTRIBUTES.RECAP_VISIBLE, true)
advance(0)
expect(not group.Visible, "recap hides mid typing")
full()
advance(1.3)
full()
player:SetAttribute(config.ATTRIBUTES.RECAP_VISIBLE, false)
raid("typing5")
advance(period * 2)
player:SetAttribute("ReducedHudMotion", true)
full()
expect(subtitleGroup.GroupTransparency == 0 and dotScale.Scale == 1, "reduced motion settles all artwork")
player:SetAttribute("ReducedHudMotion", false)
advance(period * 2)
full()
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, true)
workspace:SetAttribute("RaidId", "shot-end")
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, "shot-end")
advance(config.BANNER.MOTION.REPLACE_SECONDS + period * 2)
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, nil)
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
advance(0)
local frozen = title.MaxVisibleGraphemes
expect(frozen > 0 and shadow.MaxVisibleGraphemes == frozen, "fading banner keeps the text typed so far")
advance(period * 3)
expect(title.MaxVisibleGraphemes == frozen, "typing stops while the banner fades")
advance(config.BANNER.MOTION.FADE_SECONDS)
expect(not group.Visible, "shot ending mid typing fades out cleanly")
full()
player:SetAttribute("ReducedHudMotion", nil)
raid("preference-init")
advance(config.BANNER.MOTION.REPLACE_SECONDS + period * 2)
player:SetAttribute("ReducedHudMotion", false)
full()
expect(subtitleGroup.GroupTransparency == 0 and dotScale.Scale == 1, "nil to false preference settles raid typing")
advance(period * 2)
full()
raid("run-change")
advance(config.BANNER.MOTION.REPLACE_SECONDS + period * 2)
player:SetAttribute("ActiveRunId", "new-run")
advance(0)
expect(not group.Visible, "run change hides mid typing")
full()
advance(1)
full()
workspace:SetAttribute("RunState", "Ended")
advance(0)
workspace:SetAttribute("RunState", "Active")
workspace:SetAttribute("RaidState", "Idle")
workspace:SetAttribute("CurrentDay", 10)
advance(0)
expect(title.MaxVisibleGraphemes == -1 and shadow.MaxVisibleGraphemes == -1, "day is never typed")
player:SetAttribute("ReducedHudMotion", nil)
player:SetAttribute("ReducedHudMotion", false)
advance(config.BANNER.MOTION.SUBTITLE_DELAY + config.BANNER.MOTION.DOT_SECONDS)
expect(
	subtitleGroup.GroupTransparency == 0 and dotScale.Scale == 1,
	"false preference initialization preserves day subtitle"
)
expect(
	title.Text == "Day 10" and clip.AnchorPoint.X == 0.5 and brush.AnchorPoint.X == 0.5,
	"day restores center draw and full text"
)
advance(4)
gui.AbsoluteSize = vector2(3840, 2160)
changed:Fire()
advance(0)
expect(title.TextSize == 144 and subtitle.TextSize == 64, "4K caps")
for _, node in gui:GetDescendants() do
	if node.ClassName == "CanvasGroup" or node:IsA("GuiObject") then
		expect(node.Active == false and node.Interactable == false and node.Selectable == false, "all artwork is inert")
	end
end
local layers = 0
for _, layer in playerGui:GetChildren() do
	if layer.Name == "HUDBanner" then
		layers += 1
	end
end
expect(layers == 1 and #titleGroup:GetChildren() == 2, "repeats reuse one layer and title pair")
raid("cleanup")
advance(period * 2)
titleConnection:Disconnect()
shadowConnection:Disconnect()
stop()
expect(title.MaxVisibleGraphemes == -1 and shadow.MaxVisibleGraphemes == -1, "cleanup resets partial text")
advance(10)
expect(gui.Parent == nil and changed:Count() == 0, "cleanup destroys layer and disconnects")
-- A client that starts while a raid is already running shows the banner without the alarm.
player:SetAttribute("ReducedHudMotion", true)
player:SetAttribute(config.BANNER.SHOT_ATTRIBUTE, nil)
player:SetAttribute(config.ATTRIBUTES.RAID_CUTSCENE_ACTIVE, false)
workspace:SetAttribute("RaidId", "joined-mid-raid")
workspace:SetAttribute("RaidState", "Active")
takeCues()
local lateStop = environment.require("HUDBanner").Start(playerGui, function(): any
	return root
end, changed)
advance(0)
local lateGroup = assert(playerGui:FindFirstChild("HUDBanner")):FindFirstChild("Banner", true)
expect(lateGroup.Visible and not takeCues().raid_alarm, "a raid already running at join stays silent")
lateStop()
advance(10)
print(`PASS {assertions} banner view checks`)
