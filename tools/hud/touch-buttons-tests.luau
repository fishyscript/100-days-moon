--!strict
-- Runs the production rules and button view against the shared HUD engine doubles.
local Color3: any = {
	new = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r / 255, G = g / 255, B = b / 255 }
	end,
}
local localPlayer = Instance.new("Player")
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
local gameHUD = child(playerGui, "ScreenGui", "GameHUD")
gameHUD.Enabled = true
local hud = child(playerGui, "ScreenGui", "HUD")
hud.Enabled = true
local Workspace = Instance.new("Workspace")
local workspace = Workspace
local UserInputService = Instance.new("UserInputService")
UserInputService.TouchEnabled = true
UserInputService.WindowFocusReleased = makeSignal()
UserInputService.InputEnded = makeSignal()
UserInputService.TextBoxFocused = makeSignal()
local GuiService = Instance.new("GuiService")
GuiService.MenuOpened = makeSignal()
GuiService.MenuClosed = makeSignal()
GuiService.MenuIsOpen = false
local RunService = { Heartbeat = makeSignal() }
local ContextActionService = { BindAction = function(...: any): () end }
localPlayer.CharacterAdded = makeSignal()
localPlayer.CharacterRemoving = makeSignal()
local warnings: { string } = {}
function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), "Missing fixture child " .. name)
end
function methods:FindFirstChildWhichIsA(class: string): any
	for _, candidate in self:GetChildren() do
		if candidate:IsA(class) then
			return candidate
		end
	end
	return nil
end
function methods:FindFirstAncestorWhichIsA(class: string): any
	local current = self.Parent
	while current do
		if current:IsA(class) then
			return current
		end
		current = current.Parent
	end
	return nil
end
function methods:GetFullName(): string
	return self.Name
end
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local services: any = {
	Players = { LocalPlayer = localPlayer },
	ReplicatedStorage = moduleToken("ReplicatedStorage"),
	Workspace = Workspace,
	UserInputService = UserInputService,
	GuiService = GuiService,
	RunService = RunService,
	TweenService = TweenService,
	ContextActionService = ContextActionService,
}
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	Vector2 = Vector2,
	UDim = UDim,
	UDim2 = UDim2,
	Color3 = Color3,
	Font = Font,
	TweenInfo = TweenInfo,
	task = task,
	workspace = Workspace,
	script = moduleToken("script"),
	warn = function(message: string): ()
		table.insert(warnings, message)
	end,
	game = {
		GetService = function(_self: any, name: string): any
			return assert(services[name], "Unexpected service " .. name)
		end,
	},
}, { __index = getfenv() })
-- SprintController reads InteractionController for the shared "Above" slot (release list item 9).
local touchDropShown = false
local touchDropChanged = Instance.new("BindableEvent")
local modules: any = {
	GameConfig = GameConfig,
	-- The goal line isn't exercised here; its copy is covered by the notification source tests.
	GoalLadderRules = {
		GetGoal = function(): any
			return nil
		end,
		GetRank = function(): any
			return nil
		end,
	},
	InteractionController = {
		IsTouchDropShown = function(): boolean
			return touchDropShown
		end,
		OnTouchDropShownChanged = function(callback: (boolean) -> ()): any
			return touchDropChanged.Event:Connect(callback)
		end,
	},
}
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local chunk, message = loadstring(assert(sources[name], "Missing source " .. name), "@" .. name)
	assert(chunk, message)
	setfenv(chunk, environment)
	local value = chunk()
	modules[name] = value
	return value
end
local HUDConfig = environment.require("HUDConfig")
local Presentation = environment.require("TouchActionPresentation")
expect(Presentation.Label("PICK UP") == "Pick Up", "Pickup label uses Title Case")
expect(Presentation.Label("FIRE 72%") == "Fire 72%", "Charge label preserves its percentage")
-- Touch buttons tint the flat white set; the hotbar shows the colour set.
local itemIcons = HUDConfig.HOTBAR.FLAT_ITEM_ICONS
expect(HUDConfig.HOTBAR.ITEM_ICONS.Pickaxe ~= itemIcons.Pickaxe, "The hotbar and touch buttons use different icon sets")
for label, icon in
	{
		MINE = itemIcons.Pickaxe,
		STRIKE = itemIcons.Pickaxe,
		SWING = itemIcons.SpaceKnife,
		["FIRE 72%"] = itemIcons.EnergyRifle,
		["NO CHARGE"] = itemIcons.EnergyRifle,
		STORE = itemIcons.LunarBraceletT1,
		EAT = "rbxassetid://108384149559811",
		["PICK UP"] = "rbxassetid://123200264192526",
		GRABBING = "rbxassetid://123200264192526",
		RELEASING = "rbxassetid://123200264192526",
		DROP = "rbxassetid://74842936663944",
		["DROP ITEM"] = "rbxassetid://74842936663944",
		["DROP LAST"] = "rbxassetid://74842936663944",
		EQUIP = "rbxassetid://92123338028702",
		USE = "rbxassetid://92123338028702",
		RECHARGE = "rbxassetid://94747299071737",
		INSERT = "rbxassetid://74343981852580",
		SPRINT = "rbxassetid://120863399400479",
	}
do
	expect(Presentation.Icon(label) == icon, label .. " uses the approved icon")
end
local function colorIs(value: any, r: number, g: number, b: number): boolean
	return value.R == r and value.G == g and value.B == b
end
local ready = Presentation.Look("Ready")
expect(ready.fillTransparency == 0.55 and colorIs(ready.fillColor, 0, 0, 0), "Ready has translucent black fill")
expect(ready.iconTransparency == 0 and ready.labelTransparency == 0, "Ready content is opaque")
expect(colorIs(ready.iconColor, 255, 255, 255) and colorIs(ready.labelColor, 255, 255, 255), "Ready content is white")
for _, state in { "NotReady", "Blocked" } do
	local look = Presentation.Look(state)
	expect(look.fillTransparency == 1, state .. " has no fill")
	expect(look.iconTransparency == 0.5 and look.labelTransparency == 0.5, state .. " content is half opacity")
end
local pressed = Presentation.Look("Pressed")
expect(pressed.scale == 0.91, "Pressed scales to 0.91")
expect(pressed.fillTransparency == 0.3 and colorIs(pressed.fillColor, 255, 255, 255), "Pressed has white fill")
expect(pressed.iconTransparency == 0.6 and colorIs(pressed.iconColor, 0, 0, 0), "Pressed icon is dark")
expect(colorIs(pressed.labelColor, 45, 45, 44), "Pressed label uses approved dark color")
local on = Presentation.Look("On")
expect(on.fillTransparency == 0.35 and colorIs(on.fillColor, 93, 255, 5), "Sprint On uses green fill")
local blocked = Presentation.Resolve("PICK UP", false, "ALREADY CLAIMED")
expect(blocked.label == "Blocked" and blocked.state == "Blocked", "Blocked refusal stays a short label")
expect(blocked.reason == "Already Claimed", "Refusal reason is separate Title Case notification copy")
local advisory = Presentation.Resolve("PICK UP", true, "REQUIRES OXYGEN TIER 1")
expect(advisory.label == "Pick Up" and advisory.state == "Ready", "Upgrade advisory preserves the carry action")
expect(advisory.reason == "Requires Oxygen Tier 1", "Advisory remains available to notification source")
for _, label in { "GRABBING", "RELEASING", "MINE", "NO CHARGE" } do
	local value = Presentation.Resolve(label, false)
	expect(
		value.state == "NotReady" and value.label == Presentation.Label(label),
		"Plain not-ready preserves " .. label
	)
end
print("PASS " .. tostring(assertions) .. " touch action presentation checks")

do
	local before = assertions
	local published: { any } = {}
	modules.Network = {}
	modules.HUDNotifications = {
		Show = function(key: string, text: string, kind: string, seconds: number?): ()
			table.insert(published, { key = key, text = text, kind = kind, seconds = seconds })
		end,
	}
	local Sources = environment.require("HUDNotificationSources")
	for _ = 1, 20 do
		Sources.Publish(Sources.TouchAction("primary", blocked.reason, true))
	end
	expect(#published == 1, "Blocked reason publishes once despite repeated refresh")
	expect(
		published[1].text == "Already Claimed" and published[1].kind == "Problem",
		"Blocked emits a Title Case Problem notification"
	)
	expect(
		published[1].key == HUDConfig.TOUCH_BUTTONS.NOTIFICATION.KEY_PREFIX .. "primary",
		"Touch notice has its own source key"
	)
	expect(
		published[1].seconds == HUDConfig.TOUCH_BUTTONS.NOTIFICATION.LIFETIME_SECONDS,
		"Touch notice lifetime comes from config"
	)
	Sources.Publish(Sources.TouchAction("primary", "ALREADY CLAIMED", true))
	expect(#published == 1, "Case-only changes do not repeat a reason")
	Sources.Publish(Sources.TouchAction("primary", advisory.reason, true))
	expect(
		#published == 2 and published[2].text == "Requires Oxygen Tier 1",
		"Changing to advisory publishes exactly once"
	)
	Sources.Publish(Sources.TouchAction("primary", advisory.reason, true))
	expect(#published == 2, "Repeated advisory does not publish again")
	Sources.Publish(Sources.TouchAction("store", "BRACELET FULL", true))
	expect(#published == 3 and published[3].key ~= published[2].key, "Store has an independent reason source")
	Sources.Publish(Sources.TouchAction("primary", nil, true))
	Sources.Publish(Sources.TouchAction("primary", blocked.reason, true))
	expect(#published == 4, "Cleared reason rearms when it returns")
	Sources.Publish(Sources.TouchAction("primary", "CARRY TO GRINDER", false))
	expect(#published == 4, "Desktop does not emit touch notices")
	Sources.Publish(Sources.TouchAction("primary", "CARRY TO GRINDER", true))
	expect(#published == 5 and published[5].text == "Carry to Grinder", "Touch re-entry emits current reason once")
	print("PASS " .. tostring(assertions - before) .. " touch notification deduplication checks")
end

do
	local before = assertions
	local Mobile = environment.require("MobileActionButton")
	local template = child(hud, "Frame", "TouchButtonTemplate")
	template.Visible = false
	child(template, "ImageLabel", "Back").Image = "authored-brush"
	child(template, "Frame", "Fill")
	child(template, "ImageLabel", "Icon")
	local templateLabel = child(template, "TextLabel", "T")
	templateLabel.FontFace = "artist-inter-heavy"
	child(templateLabel, "UITextSizeConstraint", "UITextSizeConstraint").MaxTextSize = 15
	local touchGui = child(playerGui, "ScreenGui", "TouchGui")
	touchGui.Enabled = true
	local frame = child(touchGui, "Frame", "TouchControlFrame")
	local jump = child(frame, "ImageButton", "JumpButton")
	jump.AbsolutePosition = Vector2.new(749, 300)
	jump.AbsoluteSize = Vector2.new(70, 70)
	local button = child(gameHUD, "TextButton", "MineButton")
	button.Text = "MINE"
	button:SetAttribute("TouchMiningInputBound", true)
	local calls = 0
	button.Activated:Connect(function(): ()
		calls += 1
	end)
	local stroke = child(button, "UIStroke", "MissionControlStroke")
	local corner = child(button, "UICorner", "MobileActionCorner")
	Mobile.Style(button)
	Mobile.SetLabel(button, "MINE")
	Mobile.BindToJump(button, "Right")
	Mobile.SetState(button, true, true, "Ready")
	advance(1)
	expect(
		button.Name == "MineButton" and button:GetAttribute("TouchMiningInputBound") == true,
		"Styling keeps button identity and attributes"
	)
	button.Activated:Fire()
	expect(calls == 1, "Styling preserves the original activation handler")
	expect(stroke._destroyed and corner._destroyed, "Old border and corner artwork is removed")
	expect(button.BackgroundTransparency == 1 and button.TextTransparency == 1, "Button's own artwork is transparent")
	expect(button:FindFirstChild("Back").Image == "authored-brush", "Brush frame is cloned from artist template")
	expect(button:FindFirstChild("T").FontFace == "artist-inter-heavy", "Artist font survives cloning")
	expect(button:FindFirstChild("T").Text == "Mine", "Cloned label uses Title Case")
	expect(
		button:FindFirstChild("T"):FindFirstChildWhichIsA("UITextSizeConstraint").MaxTextSize == 15,
		"Primary label cap is 15"
	)
	expect(button:FindFirstChild("Icon").Image == itemIcons.Pickaxe, "Primary icon follows the action")
	expect(button:FindFirstChild("Fill").BackgroundTransparency == 0.55, "Ready state reaches the rendered fill")
	expect(
		button.Size.X.Offset == 96 and button.Position.X.Offset == 723 and button.Position.Y.Offset == 186,
		"Primary phone placement preserves existing geometry"
	)
	local press = Instance.new("InputObject")
	press.UserInputType = Enum.UserInputType.Touch
	press.UserInputState = Enum.UserInputState.Begin
	button.InputBegan:Fire(press)
	advance(1)
	expect(button:FindFirstChildWhichIsA("UIScale").Scale == 0.91, "Press feedback reaches the actual button scale")
	expect(button:FindFirstChild("Fill").BackgroundTransparency == 0.3, "Press feedback reaches the actual fill")
	UserInputService.InputEnded:Fire(press)
	advance(1)
	expect(button:FindFirstChildWhichIsA("UIScale").Scale == 1, "Release restores ready scale")
	Mobile.SetLabel(button, "PICK UP")
	Mobile.SetState(button, false, false, "Blocked")
	advance(1)
	expect(button:FindFirstChild("T").Text == "Blocked", "Blocked renderer uses short label")
	expect(
		button:FindFirstChild("Icon").Image == "rbxassetid://123200264192526",
		"Blocked renderer retains the action icon"
	)
	expect(button:FindFirstChild("Icon").ImageTransparency == 0.5, "Blocked renderer dims the icon")
	Mobile.SetState(button, true, true, "Ready")
	advance(1)
	expect(button:FindFirstChild("T").Text == "Pick Up", "Unblocked renderer restores action label")
	local secondary = Mobile.CreateImage(gameHUD, "StoreButton", itemIcons.LunarBraceletT1)
	Mobile.SetLabel(secondary, "STORE")
	Mobile.SetState(secondary, false, false, "Blocked")
	expect(secondary:FindFirstChild("T").Text == "Blocked", "Unbound styled button supports Blocked state")
	Mobile.SetLabel(secondary, "PICK UP")
	expect(
		secondary:FindFirstChild("T").Text == "Blocked"
			and secondary:FindFirstChild("Icon").Image == "rbxassetid://123200264192526",
		"Updating an unbound blocked action retains its blocked label and updates its icon"
	)
	Mobile.SetState(secondary, true, true, "Ready")
	expect(secondary:FindFirstChild("T").Text == "Pick Up", "Unbound button restores action label when ready")
	Mobile.SetLabel(secondary, "STORE")
	Mobile.BindToJump(secondary, "Secondary")
	Mobile.SetState(secondary, true, true)
	advance(1)
	expect(secondary.ImageTransparency == 1, "Image button's original image is transparent")
	expect(
		secondary:FindFirstChild("T"):FindFirstChildWhichIsA("UITextSizeConstraint").MaxTextSize == 11,
		"Secondary label cap is 11"
	)
	expect(
		secondary.Size.X.Offset == 64 and secondary.Position.X.Offset == 641 and secondary.Position.Y.Offset == 202,
		"Secondary phone placement preserves existing geometry"
	)
	touchGui.Enabled = false
	advance(0)
	expect(not button.Visible and not secondary.Visible, "Actions follow disabled TouchGui")
	touchGui.Enabled = true
	advance(0)
	expect(button.Visible and secondary.Visible, "Actions return with TouchGui")
	UserInputService.TouchEnabled = false
	advance(0)
	expect(not button.Visible and not secondary.Visible, "Desktop has no touch actions")
	UserInputService.TouchEnabled = true
	advance(0)
	Mobile.Destroy(button)
	Mobile.Destroy(secondary)
	template:Destroy()
	local fallback = child(gameHUD, "TextButton", "Fallback")
	local fallbackCalls = 0
	fallback.Activated:Connect(function(): ()
		fallbackCalls += 1
	end)
	Mobile.Style(fallback)
	Mobile.SetLabel(fallback, "PICK UP")
	Mobile.BindToJump(fallback, "Right")
	Mobile.SetState(fallback, true, true)
	local fallbackImage = Mobile.CreateImage(gameHUD, "ImageFallback", "")
	Mobile.SetLabel(fallbackImage, "SPRINT")
	advance(1)
	expect(#warnings == 1, "Missing template warns only once across buttons and restyles")
	local fallbackLabel = fallback:FindFirstChild("T")
	expect(
		(fallbackLabel and fallbackLabel.Text == "Pick Up")
			or (fallback.Text == "Pick Up" and fallback.TextTransparency < 1),
		"Missing template leaves readable plain text"
	)
	fallback.Activated:Fire()
	expect(fallbackCalls == 1 and fallback.Active, "Missing template leaves the original action usable")
	Mobile.Destroy(fallback)
	Mobile.Destroy(fallbackImage)
	touchGui:Destroy()
	advance(0)
	print("PASS " .. tostring(assertions - before) .. " touch template rendering checks")
end
