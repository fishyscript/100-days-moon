--!strict
-- Production helper and controller executed with a deterministic tween clock.
local player = Instance.new("Player")
local workspace = Instance.new("Workspace")
local services: any = { Players = { LocalPlayer = player }, TweenService = TweenService, Workspace = workspace }
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
services.ReplicatedStorage = moduleToken("ReplicatedStorage")
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	UDim2 = UDim2,
	Vector2 = Vector2,
	TweenInfo = TweenInfo,
	task = task,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			return assert(services[name], name)
		end,
	},
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local chunk, message = loadstring(assert(sources[name], name), "@" .. name)
	assert(chunk, message)
	setfenv(chunk, environment)
	local result = chunk()
	modules[name] = result
	return result
end
local Motion = environment.require("HUDMotion")
local Config = environment.require("HUDConfig")
local root = Instance.new("Frame")
root.AbsoluteSize = Vector2.new(960, 540)
local scope = Motion.new(root, player)
local label = child(root, "TextLabel", "Text")
label.TextTransparency, label.TextStrokeTransparency, label.BackgroundTransparency = 0.3, 0.8, 1
local image = child(label, "ImageLabel", "Image")
image.ImageTransparency = 0.45
local stroke = child(image, "UIStroke", "Stroke")
stroke.Transparency = 0.2
local offset = scope:offset(UDim2.fromOffset(2, 3), 24, -12)
expect(offset.X.Offset == 14 and offset.Y.Offset == -3, "Phone offset is half the reference distance")
root.AbsoluteSize = Vector2.new(1920, 1080)
offset = scope:offset(UDim2.fromOffset(2, 3), 24, -12)
expect(offset.X.Offset == 26 and offset.Y.Offset == -9, "Reference offset stays exact")
local completed = 0
local first = scope:play(label, { Position = UDim2.fromOffset(5, 9) }, "DAY_ROLL"):OnComplete(function(): ()
	completed += 1
end)
local tween = TweenService.created[#TweenService.created]
expect(
	tween.info.Time == 0.35
		and tween.info.EasingStyle == Enum.EasingStyle.Back
		and tween.info.EasingDirection == Enum.EasingDirection.Out,
	"Config drives duration and easing"
)
scope:play(label, { Position = UDim2.fromOffset(8, 12) }, "DAY_IN")
expect(tween.cancelled, "Superseding the same property cancels old tween")
first:Finish()
expect(completed == 0, "Cancelled completion cannot run")
scope:play(label, { TextTransparency = 0.4 }, "DETAIL_FADE")
advance(0.3)
expect(label.Position.X.Offset == 8 and label.TextTransparency == 0.4, "Disjoint instance property tweens coexist")
scope:play(label, { TextTransparency = 0.3 }, "DETAIL_FADE")
advance(0.15)
scope:setFade(label, 1)
expect(
	label.TextTransparency == 1 and image.ImageTransparency == 1 and stroke.Transparency == 1,
	"Group fade covers text images and strokes"
)
scope:fade(label, 0, "HINT_SHOW")
advance(0.15)
expect(
	label.TextTransparency == 0.3 and label.TextStrokeTransparency == 0.8 and label.BackgroundTransparency == 1,
	"Fade restores authored text and background opacity"
)
expect(image.ImageTransparency == 0.45 and stroke.Transparency == 0.2, "Fade restores authored descendant opacity")
local scale = scope:scale(image)
expect(scope:scale(image) == scale, "Scale is reused")
scope:play(scale, { Scale = 1.1 }, "VITAL_LOW")
local pulse = TweenService.created[#TweenService.created]
expect(
	pulse.info.RepeatCount == -1 and pulse.info.Reverses and pulse.info.Time * 2 == 0.8,
	"Low pulse uses an infinite reversible .8 second cycle"
)
local delayed = 0
scope:after(9, function(): ()
	delayed += 1
end)
scope:play(label, { Position = UDim2.fromOffset(32, 19) }, "DAY_ROLL", { delay = 5 })
player:SetAttribute("ReducedHudMotion", true)
expect(
	label.Position.X.Offset == 32 and delayed == 1 and pulse.cancelled,
	"Reduced motion settles delayed and active tweens immediately"
)
local count = #TweenService.created
scope:play(label, { Position = UDim2.fromOffset(70, 20) }, "DAY_IN")
expect(label.Position.X.Offset == 70 and #TweenService.created == count, "Reduced motion creates no tween")
player:SetAttribute("ReducedHudMotion", false)
scope:setFade(label, 1)
scope:fade(label, 0, "HINT_SHOW")
local lateCallback = 0
scope:after(4, function(): ()
	lateCallback += 1
end)
scope:destroy()
advance(10)
expect(lateCallback == 0, "Cleanup cancels delayed work")
expect(
	label.Position.X.Offset == 0
		and label.TextTransparency == 0.3
		and image.ImageTransparency == 0.45
		and stroke.Transparency == 0.2,
	"Cleanup restores original authored properties"
)
expect(scale._destroyed and image:FindFirstChild(Config.MOTION.SCALE_NAME) == nil, "Cleanup removes runtime scale")
local authoredScale = child(image, "UIScale", Config.MOTION.SCALE_NAME)
authoredScale.Scale = 1.2
local second = Motion.new(root, player)
expect(second:scale(image) == authoredScale, "Authored named scale is reused")
second:play(authoredScale, { Scale = 0.9 }, "SLOT_PRESS")
advance(0.1)
second:destroy()
expect(authoredScale.Scale == 1.2 and not authoredScale._destroyed, "Reused scale restored without deletion")

-- Independent view/controller scopes share authored baselines and runtime scale leases.
local sharedGroup = child(root, "Frame", "Shared")
local sharedImage = child(sharedGroup, "ImageLabel", "SharedImage")
sharedImage.ImageTransparency = 0.35
local owner = Motion.new(root, player)
owner:setFade(sharedGroup, 1)
local observer = Motion.new(root, player)
observer:fade(sharedGroup, 0, "HINT_SHOW")
advance(Config.MOTION.HINT_SHOW.DURATION)
expect(
	sharedImage.ImageTransparency == 0.35,
	"Late scope must restore authored baseline instead of capturing hidden opacity"
)
local sharedScale = owner:scale(sharedImage)
expect(observer:scale(sharedImage) == sharedScale, "Independent scopes must reuse the same runtime scale")
owner:destroy()
expect(not sharedScale._destroyed, "First scope cleanup must retain scale still leased by another view")
observer:play(sharedScale, { Scale = 1.08 }, "SLOT_SELECT")
advance(Config.MOTION.SLOT_SELECT.DURATION)
observer:destroy()
expect(
	sharedScale._destroyed and sharedImage.ImageTransparency == 0.35,
	"Last scope cleanup must remove runtime scale and restore original opacity"
)

local blinkScope = Motion.new(root, player)
blinkScope:play(sharedImage, { ImageTransparency = 1 }, "NOTIFICATION_BLINK", { reverses = true, repeatCount = 1 })
advance(Config.MOTION.NOTIFICATION_BLINK.DURATION * 4)
blinkScope:setFade(sharedGroup, 1)
blinkScope:fade(sharedGroup, 0, "HINT_SHOW")
advance(Config.MOTION.HINT_SHOW.DURATION)
expect(sharedImage.ImageTransparency == 0.35, "Reversible blink must preserve its final authored fade baseline")
local aggregateCompletions = 0
blinkScope:fade(sharedGroup, 1, "HINT_HIDE"):OnComplete(function(): ()
	aggregateCompletions += 1
end)
blinkScope:play(sharedImage, { ImageTransparency = 0.6 }, "DETAIL_FADE")
advance(Config.MOTION.HINT_HIDE.DURATION)
player:SetAttribute("ReducedHudMotion", true)
expect(
	aggregateCompletions == 0 and sharedImage.ImageTransparency == 0.6,
	"Superseded child must invalidate aggregate completion and release it before reduced settle"
)
blinkScope:destroy()
expect(sharedImage.ImageTransparency == 0.35, "Superseded group cleanup must restore original opacity")
player:SetAttribute("ReducedHudMotion", false)

function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), name)
end
function methods:Fire(...: any): ()
	self.Event:Fire(...)
end
environment.os = {
	clock = function(): number
		return clockNow
	end,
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
		"HUDResults",
		"HUDResponsive",
	}
do
	modules[name] = { Start = function(_controller: any): () end }
end
local gui = child(child(player, "PlayerGui", "PlayerGui"), "ScreenGui", "HUD")
local main = child(gui, "Frame", "Main")
main.AbsoluteSize = Vector2.new(1920, 1080)
local hotbar = child(main, "Frame", "HotBar")
local button = child(hotbar, "ImageButton", "SlotButton")
button.Active = true
local bars = child(main, "Frame", "Bars")
child(bars, "UIListLayout", "UIListLayout")
local vitalRows = {}
for _, name in { Config.VITALS.HEALTH_NAME, Config.VITALS.HUNGER_NAME, Config.VITALS.OXYGEN_NAME } do
	local row = child(bars, "Frame", name)
	row.Position = UDim2.fromOffset(7, 11)
	row.BackgroundTransparency = 0.4
	child(row, "Frame", "Fill")
	child(row, "ImageLabel", "Icon")
	table.insert(vitalRows, row)
end
local lines = {}
for index, location in { Vector2.new(200, 20), Vector2.new(1500, 20), Vector2.new(200, 900), Vector2.new(1500, 900) } do
	local line = child(main, "ImageLabel", "Line")
	line.Position = UDim2.fromOffset(8, 9)
	line.AbsolutePosition, line.AbsoluteSize = location, Vector2.new(100, 4)
	line.ImageTransparency = 0.2
	table.insert(lines, line)
end
local day = child(main, "Frame", "DaysHolder")
local buttons = child(main, "Frame", "ButtonsH")
child(buttons, "UIListLayout", "UIListLayout")
local panelButtons = {}
for _, name in { Config.PANELS.GUIDE_BUTTON_NAME, Config.PANELS.SETTINGS_BUTTON_NAME } do
	local panelButton = child(buttons, "ImageButton", name)
	panelButton.Active, panelButton.ImageTransparency = true, 0.25
	table.insert(panelButtons, panelButton)
end
local crew = child(main, "Frame", "CrewmatesH")
local crewList = child(crew, "Frame", "Crewmates")
child(crewList, "UIListLayout", "UIListLayout")
local crewVisuals = {}
for index = 1, 2 do
	local row = child(crewList, "Frame", "Crewmate_" .. tostring(index))
	row.LayoutOrder = index
	table.insert(crewVisuals, child(row, "ImageLabel", Config.CREWMATES.ROW_IMAGE_NAME))
end
local hints = child(main, "Frame", "Shortcuts")
child(hints, "UIListLayout", "UIListLayout")
local hintRows = {}
for index = 1, 4 do
	local row = child(hints, "ImageLabel", "Bck")
	row.LayoutOrder, row.ImageTransparency = index, 0.3
	child(row, "TextLabel", "T")
	table.insert(hintRows, row)
end
local function latestTween(instance: any, property: string): any
	for index = #TweenService.created, 1, -1 do
		local current = TweenService.created[index]
		if current.instance == instance and current.props[property] ~= nil then
			return current
		end
	end
	error("Missing tween for " .. instance.Name .. "." .. property)
end
local controller = environment.require("HUDController")
controller.Init()
local unregister = controller.RegisterPiece("hotbar", hotbar)
expect(hotbar.Visible and button.Interactable and button.Active, "Arrival never delays visibility or input")
unregister()
expect(
	not button.Interactable and not button.Active and hotbar.Visible,
	"Exit disables input immediately while visual remains"
)
local unregisterAgain = controller.RegisterPiece("hotbar", hotbar)
advance(1)
expect(hotbar.Visible and button.Interactable, "Fast hide/show cancels stale hide completion")
unregisterAgain()
advance(0.15)
expect(not hotbar.Visible, "Exit hides at completion")
controller.RegisterPiece("vitals", bars)
controller.RegisterPiece("day", day)
local unregisterButtons = controller.RegisterPiece("buttons", buttons)
controller.RegisterPiece("crewmates", crew)
local unregisterHints = controller.RegisterPiece("hints", hints)
expect(
	not bars.Visible and not day.Visible and buttons.Visible and not hints.Visible,
	"Opening gates operational pieces; the panel buttons show (Settings' Tutorial row, 2026-11-21)"
)
-- They arrive with the opening, outside the staged full-HUD reveal.
for index, panelButton in panelButtons do
	local visual = panelButton:FindFirstChild(Config.MOTION.PROXY_NAME)
	local scale = visual:FindFirstChild(Config.MOTION.SCALE_NAME)
	local inputScale = panelButton:FindFirstChild(Config.MOTION.SCALE_NAME)
	expect(
		scale.Scale == 0
			and (inputScale == nil or inputScale.Scale == 1)
			and panelButton.Active
			and panelButton.Interactable,
		"Button pop scales only inert art, preserving the original full-size hit target"
	)
	local tween = latestTween(scale, "Scale")
	expect(
		tween.info.DelayTime == (index - 1) * 0.05 and tween.info.Time == 0.25,
		"Panel buttons use .25 pop and .05 stagger"
	)
end
advance(Config.MOTION.BUTTON_IN.DURATION + 0.05 * #panelButtons)
workspace:SetAttribute(Config.ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR)
expect(bars.Visible and buttons.Visible, "Restore Power reveals vitals and keeps the buttons")
for index, row in vitalRows do
	local visual = row:FindFirstChild(Config.MOTION.PROXY_NAME)
	expect(visual ~= nil, "List-controlled vital requires its runtime visual proxy")
	expect(
		row.Position.X.Offset == 7 and row.Position.Y.Offset == 11,
		"Vital reveal must not fight the artist list layout"
	)
	expect(visual.Position.Y.Offset == Config.MOTION.VITALS_IN.OFFSET, "Vital starts below authored row")
	local tween = latestTween(visual, "Position")
	expect(
		tween.info.Time == 0.3 and tween.info.DelayTime == (index - 1) * 0.06,
		"Vitals must rise over .3 with .06 stagger"
	)
end
advance(0.421)
for _, row in vitalRows do
	expect(
		row:FindFirstChild(Config.MOTION.PROXY_NAME) == nil and row.BackgroundTransparency == 0.4,
		"Vital landing removes proxy and restores authored appearance"
	)
end
workspace:SetAttribute(Config.ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.NORMAL_RUN)
expect(day.Visible and buttons.Visible and hints.Visible and crew.Visible, "Full reveal enables pieces immediately")
for index, line in lines do
	local left = index % 2 == 1
	expect(
		if left then line.Position.X.Offset < 8 else line.Position.X.Offset > 8,
		"Each line must enter from its own screen edge"
	)
	local tween = latestTween(line, "Position")
	expect(
		tween.props.Position.X.Offset == 8
			and tween.info.Time == 0.45
			and tween.info.EasingStyle == Enum.EasingStyle.Quart,
		"Lines must land at authored position with Quart .45"
	)
	expect(tween.info.DelayTime == (if index > 2 then 0.08 else 0), "Bottom line pair must follow the top by .08")
end
expect(day.Position.Y.Offset == -12, "Day reveal starts above its resting position")
expect(latestTween(day, "Position").info.DelayTime == Config.MOTION.REVEAL.DAY, "Day follows the line reveal")
for _, panelButton in panelButtons do
	expect(
		panelButton:FindFirstChild(Config.MOTION.PROXY_NAME) == nil
			and panelButton.ImageTransparency == 0.25
			and panelButton.Active,
		"Buttons already on screen don't pop again at the full reveal"
	)
end
for index, visual in crewVisuals do
	local tween = latestTween(visual, "Position")
	expect(
		visual.Position.X.Offset == Config.MOTION.CREW_IN.OFFSET
			and tween.info.DelayTime == Config.MOTION.REVEAL.CREWMATES + (index - 1) * 0.05,
		"Crew reveal slides from right with .05 stagger"
	)
end
for index, row in hintRows do
	local visual = row:FindFirstChild(Config.MOTION.PROXY_NAME)
	expect(
		visual ~= nil and visual.Position.X.Offset == -Config.MOTION.HINT_IN.OFFSET,
		"Key hint art enters from left without changing layout"
	)
	expect(
		latestTween(visual, "Position").info.DelayTime == Config.MOTION.REVEAL.HINTS + (index - 1) * 0.04,
		"Hints reveal with .04 stagger"
	)
end
advance(Config.MOTION.REVEAL.WINDOW + 0.1)
for _, row in hintRows do
	expect(row:FindFirstChild(Config.MOTION.PROXY_NAME) == nil, "Full reveal leaves no hint proxy")
end

-- Interrupted exits must restore all opacity, including pieces with scale-only arrivals.
unregisterButtons()
panelButtons[1].ImageTransparency = 0.8
unregisterButtons = controller.RegisterPiece("buttons", buttons)
advance(Config.MOTION.BUTTON_IN.DURATION)
expect(panelButtons[1].ImageTransparency == 0.25, "Interrupted button exit must restore its authored opacity")
local unregisterLine = controller.RegisterPiece("lines", lines[1])
unregisterLine()
lines[1].ImageTransparency = 0.8
controller.RegisterPiece("lines", lines[1])
expect(lines[1].ImageTransparency == 0.2, "Interrupted line exit must restore its authored opacity")
unregisterHints()
advance(Config.MOTION.HINT_HIDE.DURATION)
controller.RegisterPiece("hints", hints)
expect(latestTween(hints, "BackgroundTransparency").info.Time == 0.15, "Later hint show uses the ordinary .15 fade")
for _, row in hintRows do
	expect(
		row:FindFirstChild(Config.MOTION.PROXY_NAME) == nil,
		"Later hint show must not replay the power-restored slide"
	)
end

-- Removal cleanup must survive silently dropped defers and coalesce a burst.
local churn = child(main, "Frame", "Churn")
local churnButtons = {}
for index = 1, 2 do
	local current = child(churn, "ImageButton", "ChurnButton" .. tostring(index))
	current.Active, current.ImageTransparency = true, 0.25
	table.insert(churnButtons, current)
end
controller.RegisterPiece("hotbar", churn)()
local removalTween = latestTween(churnButtons[1], "ImageTransparency")
churnButtons[1].ImageTransparency = 0.8
local deferDouble, delayDouble = task.defer, task.delay
local flushCount = 0
task.defer = function(_callback: () -> ()): any
	return nil
end
task.delay = function(seconds: number, callback: () -> ()): any
	flushCount += 1
	return delayDouble(seconds, callback)
end
for _, current in churnButtons do
	current.Parent = nil
end
task.defer, task.delay = deferDouble, delayDouble
advance(0)
expect(removalTween.cancelled, "Silently dropped defer must not lose detached descendant motion cleanup")
expect(churnButtons[1].ImageTransparency == 0.25, "Removal flush restores detached descendant opacity")
expect(flushCount == 1, "A descendant removal burst must schedule exactly one flush")
for _, current in churnButtons do
	current.Active, current.Interactable = false, false
	current.Parent = churn
end
controller.RegisterPiece("hotbar", churn)
expect(
	not churnButtons[1].Active and not churnButtons[1].Interactable,
	"Removal flush clears captured descendant input"
)

-- A same-frame reparent remains owned by the same piece.
controller.RegisterPiece("hotbar", churn)()
local reparentTween = latestTween(churnButtons[1], "ImageTransparency")
churnButtons[1].Parent = nil
churnButtons[1].Parent = churn
advance(0)
expect(not reparentTween.cancelled, "Removal flush must preserve descendants reattached before it runs")

-- Forgetting a piece before its queued flush must protect its next owner.
churnButtons[1].Parent = nil
churn.Parent = nil
churnButtons[1].Parent = main
controller.RegisterPiece("hotbar", churnButtons[1])()
local newOwnerTween = latestTween(churnButtons[1], "ImageTransparency")
advance(0)
expect(not newOwnerTween.cancelled, "Stale removal flush must not touch a forgotten piece's next owner")

local detached = child(main, "Frame", "Transient")
local detachedButton = child(detached, "ImageButton", "TransientButton")
detachedButton.Active = true
local removeDetached = controller.RegisterPiece("hotbar", detached)
removeDetached()
local detachTween = latestTween(detached, "BackgroundTransparency")
detached.Parent = nil
expect(
	detached.Position.Y.Offset == 0 and detached.BackgroundTransparency == 0,
	"Detached artist piece restores original geometry and opacity"
)
expect(
	detachTween.cancelled and detachedButton.Interactable and detachedButton.Active,
	"Detaching a piece cancels exits and restores immediate input state"
)
expect(
	detached.Destroying:Count() == 0 and detached.AncestryChanged:Count() == 0,
	"Detached piece must release controller listeners"
)
local doomed = child(main, "Frame", "Doomed")
controller.RegisterPiece("hotbar", doomed)()
local doomedTween = latestTween(doomed, "BackgroundTransparency")
doomed:Destroy()
advance(1)
expect(doomedTween.cancelled, "Destroying an exiting piece cancels its controller tween")
local oldMain = main
main.Parent = nil
advance(1)
expect(button.Interactable and button.Active, "Root replacement restores captured input properties")
expect(hotbar.Position.Y.Offset == 0, "Root replacement restores authored positions")
print("PASS " .. tostring(assertions) .. " HUD motion assertions")
