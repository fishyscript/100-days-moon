--!strict

-- Motion and actions for the artist's LobbyHUD (StarterGui, authored in Studio): the
-- side buttons, the coins button and Settings. Every button gets entrance, hover, press
-- and release tweens; Invite opens Roblox's friend invite prompt, and Shop and the coin +
-- open the lobby shop through ShopLink. Another screen that opens from a button attaches
-- with LobbyHUDController.SetHandler.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local LobbyHUDConfig = require(ReplicatedStorage.Shared.Config.LobbyHUDConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local DailyLink = require(script.Parent.Parent.Modules.DailyLink)
local QuestLink = require(script.Parent.Parent.Modules.QuestLink)
local ShopLink = require(script.Parent.Parent.Modules.ShopLink)
local LobbyIndexButton = require(script.Parent.Parent.UI.LobbyIndexButton)

type ButtonView = {
	key: string,
	button: GuiButton,
	-- nil when the artist gave the button its own UIScale.
	scale: UIScale?,
	spin: GuiObject?,
	spinBase: number,
	spinDegrees: number,
	rotationBase: number,
	hovered: boolean,
	pressed: boolean,
	scaleTween: Tween?,
	spinTween: Tween?,
	-- Watches the press's InputObject so a release off the button still lands.
	releaseWatch: RBXScriptConnection?,
	refuseToken: number,
}

-- A side button's "!" frame, when the HUD has one.
type AlertView = {
	frame: GuiObject,
	scale: UIScale?,
	rotation: number,
}

-- What drives a "!": ShopLink and QuestLink both have this shape.
type AlertSource = {
	GetAlert: () -> boolean,
	OnAlertChanged: ((boolean) -> ()) -> RBXScriptConnection,
}

-- One "!"'s pulse: its token stops the loop, and its in-flight tweens are cancelled
-- before a reset so they can't finish over it.
type AlertPulse = {
	token: number,
	scaleTween: Tween?,
	spinTween: Tween?,
}

type Binding = {
	hud: ScreenGui,
	authoredEnabled: boolean,
	views: { ButtonView },
	coinsLabel: TextLabel?,
	coinsScale: UIScale?,
	alerts: { [string]: AlertView },
	connections: { RBXScriptConnection },
}

local LobbyHUDController = {
	Priority = 45,
}

local MOTION = LobbyHUDConfig.MOTION
local INVITE = LobbyHUDConfig.INVITE
local COINS = LobbyHUDConfig.COINS
local ALERT = LobbyHUDConfig.ALERT
local ALERT_SOURCES: { [string]: AlertSource } = {
	Shop = ShopLink,
	Quest = QuestLink,
	Daily = DailyLink,
}
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
-- The class menu, the party picker and the index take the whole screen; the HUD steps aside.
local BLOCKING_ATTRIBUTES = {
	GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE,
	GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME,
	IndexConfig.UI.HUD_BUTTON.OPEN_ATTRIBUTE,
}
local OUT = MOTION.EASE_DIRECTION

local localPlayer = Players.LocalPlayer
local handlers: { [string]: (ButtonView) -> () } = {}
local binding: Binding? = nil
local hidden = false
local hideToken = 0
local inviteBusy = false
local inviteToken = 0
local warnedMissing: { [string]: boolean } = {}
local started = false
-- The balance counts toward a new value through this, outliving any one HUD binding.
local coinsValue = Instance.new("NumberValue")
local coinsTween: Tween? = nil
-- The whole number on the label now, and the balance it's heading to; nil while loading.
local coinsShown: number? = nil
local coinsTarget: number? = nil
local alertPulses: { [string]: AlertPulse } = {}
for key in ALERT_SOURCES do
	alertPulses[key] = { token = 0, scaleTween = nil, spinTween = nil }
end

local function reducedMotion(): boolean
	return localPlayer:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
end

local function isBlocked(): boolean
	for _, attribute in BLOCKING_ATTRIBUTES do
		if localPlayer:GetAttribute(attribute) == true then
			return true
		end
	end
	return false
end

local function play(
	instance: Instance,
	seconds: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	goal: { [string]: any },
	delaySeconds: number?
): Tween?
	if reducedMotion() or seconds <= 0 then
		for property, value in goal do
			(instance :: any)[property] = value
		end
		return nil
	end
	local tween =
		TweenService:Create(instance, TweenInfo.new(seconds, style, direction, 0, false, delaySeconds or 0), goal)
	tween:Play()
	return tween
end

local function moveScale(
	view: ButtonView,
	target: number,
	seconds: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	delaySeconds: number?
)
	local scale = view.scale
	if scale == nil then
		return
	end
	local previous = view.scaleTween
	if previous ~= nil then
		previous:Cancel()
	end
	view.scaleTween = play(scale, seconds, style, direction, { Scale = target }, delaySeconds)
end

local function moveSpin(view: ButtonView, active: boolean)
	local spin = view.spin
	if spin == nil then
		return
	end
	local previous = view.spinTween
	if previous ~= nil then
		previous:Cancel()
	end
	local goal = view.spinBase + (if active then view.spinDegrees else 0)
	view.spinTween = play(spin, MOTION.SPIN_SECONDS, MOTION.SPIN_STYLE, OUT, { Rotation = goal })
end

local function restScale(view: ButtonView): number
	if view.pressed then
		return MOTION.PRESS_SCALE
	end
	return if view.hovered then MOTION.HOVER_SCALE else 1
end

-- Moves a button to the look its hover and press state call for.
local function retarget(view: ButtonView, releasing: boolean)
	if hidden then
		return
	end
	if releasing then
		moveScale(view, restScale(view), MOTION.RELEASE_SECONDS, MOTION.RELEASE_STYLE, OUT)
	elseif view.pressed then
		moveScale(view, MOTION.PRESS_SCALE, MOTION.PRESS_SECONDS, MOTION.PRESS_STYLE, OUT)
	else
		moveScale(view, restScale(view), MOTION.HOVER_SECONDS, MOTION.HOVER_STYLE, OUT)
	end
	-- Phones never hover, so a held press turns the icon too.
	moveSpin(view, view.hovered or view.pressed)
end

-- A refused press: an error cue and a short wiggle that dies down.
local function refuse(view: ButtonView)
	SoundCues.play("ui_error")
	view.refuseToken += 1
	if reducedMotion() then
		return
	end
	local token = view.refuseToken
	local button = view.button
	if view.spin == button and view.spinTween ~= nil then
		(view.spinTween :: Tween):Cancel()
	end
	task.spawn(function()
		local steps = MOTION.REFUSE_STEPS
		for step = 1, steps do
			if token ~= view.refuseToken then
				return
			end
			local side = if step % 2 == 1 then 1 else -1
			local degrees = MOTION.REFUSE_DEGREES * side * (1 - (step - 1) / steps)
			play(
				button,
				MOTION.REFUSE_STEP_SECONDS,
				MOTION.REFUSE_STYLE,
				MOTION.REFUSE_DIRECTION,
				{ Rotation = view.rotationBase + degrees }
			)
			task.wait(MOTION.REFUSE_STEP_SECONDS)
		end
		if token == view.refuseToken then
			play(button, MOTION.REFUSE_STEP_SECONDS, MOTION.REFUSE_STYLE, OUT, { Rotation = view.rotationBase })
		end
	end)
end

local function stopReleaseWatch(view: ButtonView)
	local watch = view.releaseWatch
	if watch ~= nil then
		watch:Disconnect()
		view.releaseWatch = nil
	end
end

local function settle(view: ButtonView)
	view.hovered = false
	view.pressed = false
	stopReleaseWatch(view)
	view.refuseToken += 1
	view.button.Rotation = view.rotationBase
	moveSpin(view, false)
end

-- Buttons pop in one after another, down the side column and then across.
local function enter(current: Binding)
	for index, view in current.views do
		settle(view)
		local scale = view.scale
		if scale ~= nil then
			scale.Scale = 0
		end
		moveScale(
			view,
			1,
			MOTION.ENTRANCE_SECONDS,
			MOTION.ENTRANCE_STYLE,
			OUT,
			(index - 1) * MOTION.ENTRANCE_STAGGER_SECONDS
		)
	end
end

local function syncBlocking()
	local current = binding
	if current == nil then
		return
	end
	local blocked = isBlocked()
	if blocked == hidden then
		return
	end
	hidden = blocked
	hideToken += 1
	local token = hideToken
	if not blocked then
		current.hud.Enabled = current.authoredEnabled
		enter(current)
		return
	end
	for _, view in current.views do
		-- A press cut off by the hide never gets its release.
		settle(view)
		moveScale(view, 0, MOTION.HIDE_SECONDS, MOTION.HIDE_STYLE, MOTION.HIDE_DIRECTION)
	end
	if reducedMotion() then
		current.hud.Enabled = false
		return
	end
	task.delay(MOTION.HIDE_SECONDS, function()
		if token == hideToken and binding == current then
			current.hud.Enabled = false
		end
	end)
end

-- A tap fires MouseEnter too. Testing for touch rather than for mouse types keeps
-- hover working after a window refocus, which reports Focus as the last input.
local function isTouchInput(): boolean
	return UserInputService:GetLastInputType() == Enum.UserInputType.Touch
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
		or input.KeyCode == Enum.KeyCode.ButtonA
end

local function setHovered(view: ButtonView, hovered: boolean)
	if view.hovered == hovered then
		return
	end
	view.hovered = hovered
	if hovered and not hidden then
		SoundCues.play("ui_hover")
	end
	retarget(view, false)
end

local function release(view: ButtonView, input: InputObject)
	stopReleaseWatch(view)
	local wasPressed = view.pressed
	local wasHovered = view.hovered
	view.pressed = false
	-- A finger can't hover. A tap whose MouseEnter came before the input type turned to
	-- Touch (say, the first tap after the app resumes) would otherwise stay grown.
	if input.UserInputType == Enum.UserInputType.Touch then
		view.hovered = false
	end
	if wasPressed or wasHovered ~= view.hovered then
		retarget(view, wasPressed)
	end
end

local function connectButton(view: ButtonView, connections: { RBXScriptConnection })
	local button = view.button
	table.insert(
		connections,
		button.MouseEnter:Connect(function()
			if button.Interactable and not isTouchInput() then
				setHovered(view, true)
			end
		end)
	)
	table.insert(
		connections,
		button.MouseLeave:Connect(function()
			local wasPressed = view.pressed
			view.pressed = false
			if view.hovered then
				view.hovered = false
				retarget(view, wasPressed)
			elseif wasPressed then
				retarget(view, true)
			end
		end)
	)
	table.insert(
		connections,
		button.SelectionGained:Connect(function()
			setHovered(view, true)
		end)
	)
	table.insert(
		connections,
		button.SelectionLost:Connect(function()
			setHovered(view, false)
		end)
	)
	table.insert(
		connections,
		button.InputBegan:Connect(function(input: InputObject)
			if button.Interactable and not hidden and isPress(input) then
				view.pressed = true
				retarget(view, false)
				-- A finger lifted after sliding off may never reach this button's InputEnded.
				stopReleaseWatch(view)
				view.releaseWatch = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
					local state = input.UserInputState
					if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
						release(view, input)
					end
				end)
			end
		end)
	)
	table.insert(
		connections,
		button.InputEnded:Connect(function(input: InputObject)
			if isPress(input) then
				release(view, input)
			end
		end)
	)
	table.insert(
		connections,
		button.Activated:Connect(function()
			if hidden then
				return
			end
			SoundCues.play("ui_click")
			local handler = handlers[view.key]
			if handler ~= nil then
				handler(view)
			end
		end)
	)
end

local function invite(view: ButtonView)
	if inviteBusy then
		return
	end
	inviteBusy = true
	inviteToken += 1
	local token = inviteToken
	task.spawn(function()
		local checked, canSend = pcall(SocialService.CanSendGameInviteAsync, SocialService, localPlayer)
		if not checked or canSend ~= true then
			if not checked then
				warn(`[LobbyHUDController] CanSendGameInviteAsync failed: {canSend}`)
			end
			inviteBusy = false
			refuse(view)
			return
		end
		local options: ExperienceInviteOptions? = nil
		if INVITE.PROMPT_MESSAGE ~= "" then
			local created = Instance.new("ExperienceInviteOptions")
			created.PromptMessage = INVITE.PROMPT_MESSAGE
			options = created
		end
		local prompted, failure = pcall(SocialService.PromptGameInvite, SocialService, localPlayer, options)
		if not prompted then
			warn(`[LobbyHUDController] PromptGameInvite failed: {failure}`)
			inviteBusy = false
			refuse(view)
			return
		end
		task.delay(INVITE.BUSY_TIMEOUT_SECONDS, function()
			if token == inviteToken then
				inviteBusy = false
			end
		end)
	end)
end
handlers.Invite = invite
-- IndexController opens the Index on the button's Activated; this controller only gives it motion.
handlers.Index = function(_view: ButtonView) end

-- Shop and the coin + open the shop on their page. With no shop listening yet, the
-- press is refused so it doesn't feel dead.
for key, page in LobbyHUDConfig.SHOP_PAGES do
	handlers[key] = function(view: ButtonView)
		if not ShopLink.Open(page) then
			refuse(view)
		end
	end
end

local function find(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, name in path do
		if current == nil then
			return nil
		end
		current = current:FindFirstChild(name)
	end
	return current
end

-- Only a UIScale this controller made is animated. An artist's UIScale sets the
-- layout's size, so an object that has one keeps its other motion but not scale.
local function getScale(object: GuiObject, name: string): UIScale?
	local own = object:FindFirstChild(name)
	if own ~= nil and own:IsA("UIScale") then
		return own
	end
	if object:FindFirstChildOfClass("UIScale") ~= nil then
		return nil
	end
	local created = Instance.new("UIScale")
	created.Name = name
	created.Parent = object
	return created
end

-- 15201 -> "15,201", matching the artist's placeholder.
local function formatCoins(value: number): string
	local reversed = string.reverse(string.format("%.0f", value))
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1,")
	local trimmed = string.gsub(grouped, ",$", "")
	return string.reverse(trimmed)
end

-- The server's saved balance, or nil until the profile has loaded.
local function readBalance(): number?
	if localPlayer:GetAttribute(COINS.PROFILE_READY_ATTRIBUTE) ~= true then
		return nil
	end
	local raw = localPlayer:GetAttribute(COINS.ATTRIBUTE)
	if type(raw) ~= "number" or raw ~= raw or math.abs(raw) == math.huge then
		return nil
	end
	return math.max(0, math.floor(raw))
end

local function writeCoins(value: number?)
	local current = binding
	local label = if current ~= nil then current.coinsLabel else nil
	if label ~= nil then
		label.Text = if value ~= nil then formatCoins(value) else COINS.LOADING_TEXT
	end
end

-- The count steps the label only when its whole number changes.
local function onCoinsValue(number: number)
	-- An easing that overshoots could dip below 0 on a count down.
	local rounded = math.max(0, math.round(number))
	if rounded ~= coinsShown then
		coinsShown = rounded
		writeCoins(rounded)
	end
end

-- Shows the balance. A change after the first value counts up or down to it and pops
-- the label; the first value, a rebind and reduced motion snap.
local function syncCoins(animate: boolean)
	local target = readBalance()
	local previous = coinsTarget
	coinsTarget = target
	local running = coinsTween
	if running ~= nil then
		running:Cancel()
		coinsTween = nil
	end
	if target == nil then
		coinsShown = nil
		writeCoins(nil)
		return
	end
	if not animate or previous == nil or previous == target or reducedMotion() then
		coinsShown = target
		coinsValue.Value = target
		writeCoins(target)
		return
	end
	coinsTween = play(coinsValue, COINS.COUNT_SECONDS, COINS.COUNT_STYLE, OUT, { Value = target })
	local current = binding
	local scale = if current ~= nil then current.coinsScale else nil
	if scale ~= nil and not hidden then
		scale.Scale = COINS.POP_SCALE
		play(scale, COINS.POP_SECONDS, COINS.POP_STYLE, OUT, { Scale = 1 })
	end
end

local function stopAlertTweens(pulse: AlertPulse)
	local scaleTween, spinTween = pulse.scaleTween, pulse.spinTween
	pulse.scaleTween, pulse.spinTween = nil, nil
	if scaleTween ~= nil then
		scaleTween:Cancel()
	end
	if spinTween ~= nil then
		spinTween:Cancel()
	end
end

-- Shows or hides one side button's "!" from its source, and runs its pulse while shown.
-- The pulse is one tween pair per PERIOD_SECONDS on its own thread, stopped by token.
local function syncAlert(key: string)
	local pulse = alertPulses[key]
	local source = ALERT_SOURCES[key]
	if pulse == nil or source == nil then
		return
	end
	pulse.token += 1
	stopAlertTweens(pulse)
	local current = binding
	local view = if current ~= nil then current.alerts[key] else nil
	if view == nil then
		return
	end
	local frame = view.frame
	local scale = view.scale
	local base = view.rotation
	local function rest()
		if scale ~= nil then
			scale.Scale = 1
		end
		frame.Rotation = base
	end
	local on = source.GetAlert()
	frame.Visible = on
	rest()
	if not on or reducedMotion() then
		return
	end
	local token = pulse.token
	task.spawn(function()
		local side = 1
		while token == pulse.token and not reducedMotion() do
			if scale ~= nil then
				pulse.scaleTween =
					play(scale, ALERT.PULSE_SECONDS, ALERT.PULSE_STYLE, OUT, { Scale = ALERT.PULSE_SCALE })
			end
			pulse.spinTween = play(
				frame,
				ALERT.PULSE_SECONDS,
				ALERT.PULSE_STYLE,
				OUT,
				{ Rotation = base + side * ALERT.WIGGLE_DEGREES }
			)
			task.wait(ALERT.PULSE_SECONDS)
			if token ~= pulse.token then
				return
			end
			if scale ~= nil then
				pulse.scaleTween = play(scale, ALERT.PULSE_SECONDS, ALERT.PULSE_STYLE, OUT, { Scale = 1 })
			end
			pulse.spinTween = play(frame, ALERT.PULSE_SECONDS, ALERT.PULSE_STYLE, OUT, { Rotation = base })
			side = -side
			task.wait(ALERT.PERIOD_SECONDS - ALERT.PULSE_SECONDS)
		end
		-- Reduced motion turned on between pulses (syncAlert handles the change itself, but
		-- the loop may wake first).
		if token == pulse.token then
			stopAlertTweens(pulse)
			rest()
		end
	end)
end

local function syncAllAlerts()
	for key in ALERT_SOURCES do
		syncAlert(key)
	end
end

-- Stops every pulse, for an unbind.
local function stopAllAlerts()
	for _, pulse in alertPulses do
		pulse.token += 1
		stopAlertTweens(pulse)
	end
end

-- IndexController also hides this ScreenGui for the same menus, so the live Enabled
-- may be its hide rather than the artist's choice.
local function authoredEnabled(hud: ScreenGui): boolean
	local source = StarterGui:FindFirstChild(LobbyHUDConfig.GUI_NAME)
	if source ~= nil and source:IsA("ScreenGui") then
		return source.Enabled
	end
	return hud.Enabled
end

local tryBind: () -> ()

local function unbind()
	local current = binding
	if current == nil then
		return
	end
	binding = nil
	stopAllAlerts()
	for _, connection in current.connections do
		connection:Disconnect()
	end
	for _, view in current.views do
		view.refuseToken += 1
		stopReleaseWatch(view)
		if view.scaleTween ~= nil then
			(view.scaleTween :: Tween):Cancel()
		end
		if view.spinTween ~= nil then
			(view.spinTween :: Tween):Cancel()
		end
	end
	-- A replacement may already be in PlayerGui before the old one is destroyed.
	task.defer(tryBind)
end

function tryBind()
	if binding ~= nil then
		return
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local hud = if playerGui ~= nil then playerGui:FindFirstChild(LobbyHUDConfig.GUI_NAME) else nil
	if hud == nil or not hud:IsA("ScreenGui") then
		return
	end
	LobbyIndexButton.Ensure(hud)
	local views: { ButtonView } = {}
	for _, spec in LobbyHUDConfig.BUTTONS do
		local found = find(hud, spec.path)
		if found == nil or not found:IsA("GuiButton") then
			if not warnedMissing[spec.key] then
				warnedMissing[spec.key] = true
				warn(`[LobbyHUDController] LobbyHUD has no button at {table.concat(spec.path, ".")}`)
			end
			continue
		end
		local spin: GuiObject? = nil
		if spec.spin == "" then
			spin = found
		elseif spec.spin ~= nil then
			local child = found:FindFirstChild(spec.spin)
			if child ~= nil and child:IsA("GuiObject") then
				spin = child
			end
		end
		table.insert(views, {
			key = spec.key,
			button = found,
			scale = getScale(found, LobbyHUDConfig.SCALE_NAME),
			spin = spin,
			spinBase = if spin ~= nil then spin.Rotation else 0,
			spinDegrees = spec.spinDegrees or 0,
			rotationBase = found.Rotation,
			hovered = false,
			pressed = false,
			scaleTween = nil,
			spinTween = nil,
			releaseWatch = nil,
			refuseToken = 0,
		})
	end
	local coinsFound = find(hud, COINS.LABEL_PATH)
	local coinsLabel: TextLabel? = nil
	if coinsFound ~= nil and coinsFound:IsA("TextLabel") then
		coinsLabel = coinsFound
	elseif not warnedMissing.CoinsLabel then
		warnedMissing.CoinsLabel = true
		warn(`[LobbyHUDController] LobbyHUD has no coin label at {table.concat(COINS.LABEL_PATH, ".")}`)
	end
	-- Optional: each "!" is added to the artist's HUD separately, so a HUD without one is fine.
	local alerts: { [string]: AlertView } = {}
	for key, path in LobbyHUDConfig.ALERT_PATHS do
		local found = find(hud, path)
		if found ~= nil and found:IsA("GuiObject") then
			alerts[key] = {
				frame = found,
				scale = getScale(found, ALERT.SCALE_NAME),
				rotation = found.Rotation,
			}
		end
	end
	local current: Binding = {
		hud = hud,
		authoredEnabled = authoredEnabled(hud),
		views = views,
		coinsLabel = coinsLabel,
		coinsScale = if coinsLabel ~= nil then getScale(coinsLabel, COINS.SCALE_NAME) else nil,
		alerts = alerts,
		connections = {},
	}
	binding = current
	-- A fresh HUD holds the artist's placeholder; show the real balance at once.
	syncCoins(false)
	syncAllAlerts()
	for _, view in views do
		connectButton(view, current.connections)
	end
	-- ResetOnSpawn or an artist rebuild replaces the ScreenGui; rebind to the new one.
	table.insert(current.connections, hud.Destroying:Connect(unbind))
	table.insert(
		current.connections,
		hud.AncestryChanged:Connect(function()
			if hud.Parent == nil then
				unbind()
			end
		end)
	)
	hidden = isBlocked()
	if hidden then
		for _, view in views do
			local scale = view.scale
			if scale ~= nil then
				scale.Scale = 0
			end
		end
		hud.Enabled = false
	else
		enter(current)
	end
end

-- Runs when the HUD button with this key is pressed, after its click cue. Pass nil to
-- detach. Keys are the LobbyHUDConfig.BUTTONS keys; Invite is built in.
function LobbyHUDController.SetHandler(key: string, handler: (() -> ())?)
	if handler == nil then
		handlers[key] = nil
		return
	end
	handlers[key] = function(_view: ButtonView)
		handler()
	end
end

function LobbyHUDController.Start()
	if started then
		return
	end
	started = true
	SocialService.GameInvitePromptClosed:Connect(function(player: Instance)
		if player == localPlayer then
			inviteToken += 1
			inviteBusy = false
		end
	end)
	for _, attribute in BLOCKING_ATTRIBUTES do
		localPlayer:GetAttributeChangedSignal(attribute):Connect(syncBlocking)
	end
	coinsValue.Changed:Connect(onCoinsValue)
	for key, source in ALERT_SOURCES do
		source.OnAlertChanged(function()
			syncAlert(key)
		end)
	end
	localPlayer:GetAttributeChangedSignal(REDUCED_MOTION_ATTRIBUTE):Connect(syncAllAlerts)
	localPlayer:GetAttributeChangedSignal(COINS.ATTRIBUTE):Connect(function()
		syncCoins(true)
	end)
	localPlayer:GetAttributeChangedSignal(COINS.PROFILE_READY_ATTRIBUTE):Connect(function()
		-- The server sets ProfileReady just before StarDust. Read a frame later, or the
		-- stale 0 becomes the first value and every join counts up from it.
		task.defer(syncCoins, false)
	end)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(added: Instance)
		if added.Name == LobbyHUDConfig.GUI_NAME then
			-- The artist's tree arrives whole from StarterGui; children may lag a frame.
			task.defer(tryBind)
		end
	end)
	tryBind()
end

return LobbyHUDController
