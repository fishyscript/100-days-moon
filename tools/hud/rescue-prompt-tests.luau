-- Production RescueUIController against the shared engine doubles: the white HUD Rescue prompt
-- (Figma Rescue/Prompt 220:6955, approved 2026-11-15), its hold, release and cleanup
-- behaviour, and the restyled speech card. Expected numbers are the approved spec's.
local Color3 = {
	fromRGB = function(r: number, g: number, b: number): any
		return { R = r, G = g, B = b }
	end,
}
local Font = {
	new = function(asset: string, weight: any): any
		return { asset = asset, weight = weight }
	end,
}
local Vector3 = {
	new = function(x: number, y: number, z: number): any
		return { X = x, Y = y, Z = z }
	end,
}
local NumberSequenceKeypoint = {
	new = function(time: number, value: number): any
		return { Time = time, Value = value }
	end,
}
local NumberSequence = {
	new = function(keypoints: { any }): any
		return { Keypoints = keypoints }
	end,
}
local function token(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return token(key)
		end,
	})
end
-- NumberValue.Changed passes the new value, and only fires when the value changes.
local function newInstance(class: string): any
	local instance = Instance.new(class)
	if class == "NumberValue" then
		instance.Value = 0
		local changed = makeSignal()
		instance.Changed = changed
		instance:GetPropertyChangedSignal("Value"):Connect(function(): ()
			changed:Fire(instance.Value)
		end)
	end
	return instance
end

local workspace = Instance.new("Workspace")
local promptService: any = { PromptShown = makeSignal(), PromptHidden = makeSignal() }
local localPlayer = Instance.new("Player")
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
localPlayer.WaitForChild = function(self: any, name: string): any
	return assert(self:FindFirstChild(name), "Missing " .. name)
end
local environment: any = setmetatable({
	Instance = { new = newInstance },
	Enum = Enum,
	TweenInfo = TweenInfo,
	UDim = UDim,
	UDim2 = UDim2,
	Vector2 = Vector2,
	Vector3 = Vector3,
	Color3 = Color3,
	Font = Font,
	NumberSequence = NumberSequence,
	NumberSequenceKeypoint = NumberSequenceKeypoint,
	task = task,
	script = token("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "ProximityPromptService" then
				return promptService
			elseif name == "TweenService" then
				return TweenService
			elseif name == "ReplicatedStorage" then
				return token("ReplicatedStorage")
			elseif name == "Workspace" then
				return workspace
			end
			error("Unexpected service: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = { GameConfig = GameConfig }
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

local WHITE = { R = 255, G = 255, B = 255 }
local GREEN = { R = 93, G = 255, B = 5 }
local KEY_TEXT = { R = 45, G = 45, B = 44 }
local INTER = "rbxassetid://12187365364"
local function sameColor(color: any, expected: any): boolean
	return color ~= nil and color.R == expected.R and color.G == expected.G and color.B == expected.B
end
local function atOffset(value: any, x: number, y: number): boolean
	return value.X.Scale == 0 and value.X.Offset == x and value.Y.Scale == 0 and value.Y.Offset == y
end
local function isFont(label: any, weight: string): boolean
	return label.FontFace.asset == INTER and label.FontFace.weight == "FontWeight." .. weight
end
local function promptGuis(): number
	local count = 0
	for _, gui in playerGui:GetChildren() do
		if gui.Name == "MoonRescuePrompt" and not gui._destroyed then
			count += 1
		end
	end
	return count
end
local function lastTween(instance: any): any
	for index = #TweenService.created, 1, -1 do
		local tween = TweenService.created[index]
		if tween.instance == instance then
			return tween
		end
	end
	return nil
end
local function makePrompt(parent: any, name: string, action: string, object: string): any
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 1.5
	prompt.KeyboardKeyCode = { Name = "E" }
	prompt.GamepadKeyCode = { Name = "ButtonX" }
	prompt.PromptButtonHoldBegan = makeSignal()
	prompt.PromptButtonHoldEnded = makeSignal()
	prompt.HoldBeginCalls = 0
	prompt.HoldEndCalls = 0
	prompt.InputHoldBegin = function(self: any): ()
		self.HoldBeginCalls += 1
	end
	prompt.InputHoldEnd = function(self: any): ()
		self.HoldEndCalls += 1
	end
	prompt.Parent = parent
	return prompt
end

local astronaut = child(workspace, "Model", "Astronaut")
local root = child(astronaut, "Part", "HumanoidRootPart")
-- One prompt exists before Init (the initial sweep) and one arrives after (DescendantAdded).
local prompt = makePrompt(root, "RescuePrompt", "RESCUE", "STRANDED ASTRONAUT")
local Controller = environment.require("RescueUIController")
Controller.Init()
local lateRoot = child(astronaut, "Part", "LateRoot")
local latePrompt = makePrompt(lateRoot, "RescuePrompt", "RESCUE THE CREW", "STRANDED AT THE CRATER")
local craftPrompt = makePrompt(lateRoot, "CraftPrompt", "CRAFT GEAR", "FABRICATOR")
expect(prompt.Style == "ProximityPromptStyle.Custom", "Existing Rescue prompts use the custom style")
expect(latePrompt.Style == "ProximityPromptStyle.Custom", "New Rescue prompts use the custom style")
expect(craftPrompt.Style == nil, "Other prompts keep their style")
promptService.PromptShown:Fire(craftPrompt, Enum.ProximityPromptInputType.Keyboard)
expect(promptGuis() == 0, "Other prompts get no Rescue card")

-- Keyboard: the approved card, ring, key cap and text column.
promptService.PromptShown:Fire(prompt, Enum.ProximityPromptInputType.Keyboard)
local gui = playerGui:FindFirstChild("MoonRescuePrompt")
expect(gui ~= nil and gui.ClassName == "BillboardGui" and promptGuis() == 1, "Showing builds one MoonRescuePrompt")
expect(gui.Adornee == root and gui.AlwaysOnTop and gui.Active, "The card floats over the astronaut, always on top")
expect(atOffset(gui.Size, 300, 96), "Card stays 300 x 96 px at every screen size")
expect(gui.ZIndexBehavior == "ZIndexBehavior.Sibling", "Children draw over their parents")
local card = gui:FindFirstChild("RescueCard")
expect(card ~= nil and card:FindFirstChild("MoonChrome") == nil, "No blue Moon shell on the card")
expect(
	sameColor(card.BackgroundColor3, { R = 0, G = 0, B = 0 }) and card.BackgroundTransparency == 0.4,
	"Card is black at 0.4 transparency"
)
expect(card:FindFirstChildOfClass("UICorner").CornerRadius.Offset == 10, "Card corner is 10 px")
local stroke = card:FindFirstChildOfClass("UIStroke")
expect(
	stroke.ApplyStrokeMode == "ApplyStrokeMode.Border"
		and stroke.BorderStrokePosition == "BorderStrokePosition.Inner"
		and stroke.Thickness == 1
		and stroke.Transparency == 0.85
		and sameColor(stroke.Color, WHITE),
	"Card edge is a 1 px inner white stroke at 0.85"
)

local ring = card:FindFirstChild("HoldProgress")
expect(atOffset(ring.Position, 16, 16) and atOffset(ring.Size, 64, 64), "Ring is 64 x 64 at (16, 16)")
local track = ring:FindFirstChild("Track")
expect(track.Image == GameConfig.HUD.LUNAR_STYLE.ASSETS.DIAL_FILL, "Track reuses the dial ring art")
expect(sameColor(track.ImageColor3, WHITE) and track.ImageTransparency == 0.65, "Track is white at 0.65")
local leftFill = ring:FindFirstChild("LeftClip"):FindFirstChild("Fill")
local rightFill = ring:FindFirstChild("RightClip"):FindFirstChild("Fill")
local leftMask = leftFill:FindFirstChild("Mask")
local rightMask = rightFill:FindFirstChild("Mask")
expect(leftFill.Image == track.Image and rightFill.Image == track.Image, "Fill halves reuse the ring art")
expect(sameColor(leftFill.ImageColor3, GREEN) and sameColor(rightFill.ImageColor3, GREEN), "Fill is green")
expect(not leftFill.Visible and not rightFill.Visible, "Fill hidden while idle")
local cap = ring:FindFirstChild("KeyCapF")
expect(cap.AnchorPoint.X == 0.5 and cap.Position.X.Scale == 0.5 and cap.Position.Y.Scale == 0.5, "Key cap is centred")
expect(atOffset(cap.Size, 30, 30) and cap.AutomaticSize == nil, "Keyboard key cap is 30 x 30")
expect(sameColor(cap.BackgroundColor3, WHITE) and cap.BackgroundTransparency == 0.1, "Key cap is white at 0.1")
expect(cap:FindFirstChildOfClass("UICorner").CornerRadius.Offset == 6, "Keyboard key cap corner is 6 px")
expect(cap.ZIndex > ring:FindFirstChild("LeftClip").ZIndex, "Key cap draws over the fill")
local glyph = cap:FindFirstChild("InputGlyph")
expect(glyph.Text == "E" and glyph.TextSize == 18 and isFont(glyph, "Heavy"), "Glyph is the key name in Inter Black 18")
expect(sameColor(glyph.TextColor3, KEY_TEXT), "Glyph is dark on the light cap")

local title = card:FindFirstChild("Title")
expect(title.Text == "Rescue", "Title is the action text in Title Case")
expect(isFont(title, "Heavy") and title.TextSize == 24 and atOffset(title.Position, 94, 12), "Title style and place")
expect(sameColor(title.TextColor3, WHITE) and title.TextStrokeTransparency == 1, "Title is white with no stroke")
local divider = card:FindFirstChild("Divider")
expect(
	divider.ClassName == "ImageLabel" and divider.Image == "rbxassetid://81067042279771",
	"Divider is the brush line"
)
expect(atOffset(divider.Size, 150, 5) and atOffset(divider.Position, 94, 43), "Divider is 150 x 5 at (94, 43)")
expect(sameColor(divider.ImageColor3, WHITE), "Divider is white")
local detail = card:FindFirstChild("Detail")
expect(detail.Text == "Stranded Astronaut", "Detail is the object text in Title Case")
expect(isFont(detail, "SemiBold") and detail.TextSize == 14 and detail.TextTransparency == 0.15, "Detail style")
expect(atOffset(detail.Position, 94, 50), "Detail sits at (94, 50)")
local statusRow = card:FindFirstChild("StatusH")
expect(atOffset(statusRow.Position, 94, 70), "Status row sits at (94, 70)")
local layout = statusRow:FindFirstChildOfClass("UIListLayout")
expect(layout.FillDirection == "FillDirection.Horizontal" and layout.Padding.Offset == 6, "Status row is horizontal")
local dot = statusRow:FindFirstChild("Dot")
local status = statusRow:FindFirstChild("Status")
expect(atOffset(dot.Size, 9, 9) and sameColor(dot.BackgroundColor3, GREEN), "Dot is a 9 px green circle")
expect(dot:FindFirstChildOfClass("UICorner").CornerRadius.Scale == 0.5, "Dot is round")
expect(dot.LayoutOrder < status.LayoutOrder, "Dot comes before the status text")
expect(not dot.Visible and status.Text == "Hold to Rescue", "Idle status")
expect(isFont(status, "Heavy") and status.TextSize == 13, "Status is Inter Black 13")
local hit = card:FindFirstChild("HoldAction")
for _, sibling in card:GetChildren() do
	if sibling ~= hit and sibling:IsA("GuiObject") then
		expect(hit.ZIndex > sibling.ZIndex, "Hold button covers " .. sibling.Name)
	end
end

-- Holding sweeps the green ring over HoldDuration; releasing resets it.
local ratio = card:FindFirstChild("HoldRatio")
prompt.PromptButtonHoldBegan:Fire()
expect(status.Text == "Rescuing\u{2026}" and dot.Visible, "Holding shows the dot and Rescuing…")
local holdTween = lastTween(ratio)
expect(
	holdTween ~= nil
		and holdTween.props.Value == 1
		and holdTween.info.Time == prompt.HoldDuration
		and holdTween.info.EasingStyle == "EasingStyle.Linear",
	"Progress tweens linearly over HoldDuration"
)
ratio.Value = 0.25
expect(leftFill.Visible and not rightFill.Visible and leftMask.Rotation == 270, "First half sweeps in")
ratio.Value = 0.75
expect(leftFill.Visible and rightFill.Visible and leftMask.Rotation == 180 and rightMask.Rotation == 90, "Second half")
advance(prompt.HoldDuration)
expect(ratio.Value == 1 and rightMask.Rotation == 0, "Full ring at the end of the hold")
prompt.PromptButtonHoldEnded:Fire()
expect(ratio.Value == 0 and not leftFill.Visible and not rightFill.Visible, "Release clears the ring")
expect(status.Text == "Hold to Rescue" and not dot.Visible, "Release restores the idle status")
prompt.PromptButtonHoldBegan:Fire()
local cancelled = lastTween(ratio)
advance(prompt.HoldDuration / 2)
prompt.PromptButtonHoldEnded:Fire()
expect(cancelled.cancelled, "Early release cancels the tween")
advance(prompt.HoldDuration)
expect(ratio.Value == 0 and not leftFill.Visible, "A cancelled hold never fills")

-- Tap or click on the card holds the prompt; release or leaving ends the hold.
hit.InputBegan:Fire({ UserInputType = Enum.UserInputType.Touch })
expect(prompt.HoldBeginCalls == 1, "Touch begins the hold")
hit.InputEnded:Fire({ UserInputType = Enum.UserInputType.Touch })
expect(prompt.HoldEndCalls == 1, "Lifting the finger ends the hold")
hit.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
hit.MouseLeave:Fire()
expect(prompt.HoldBeginCalls == 2 and prompt.HoldEndCalls == 2, "Mouse hold ends when the pointer leaves")
hit.MouseLeave:Fire()
hit.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard })
expect(prompt.HoldBeginCalls == 2 and prompt.HoldEndCalls == 2, "Other input and a second leave do nothing")

-- Hiding mid-hold ends the hold, destroys the card and drops every connection.
hit.InputBegan:Fire({ UserInputType = Enum.UserInputType.Touch })
prompt.PromptButtonHoldBegan:Fire()
local hiddenTween = lastTween(ratio)
promptService.PromptHidden:Fire(prompt)
expect(gui.Parent == nil and promptGuis() == 0, "Hiding removes the card")
expect(prompt.HoldEndCalls == 3, "Hiding ends a pointer hold")
expect(hiddenTween.cancelled, "Hiding cancels the hold tween")
expect(
	prompt.PromptButtonHoldBegan:Count() == 0
		and prompt.PromptButtonHoldEnded:Count() == 0
		and prompt.Destroying:Count() == 0,
	"Hiding disconnects the prompt"
)

-- Touch: a TAP pill sized to its text.
promptService.PromptShown:Fire(prompt, Enum.ProximityPromptInputType.Touch)
local touchCap = playerGui:FindFirstChild("MoonRescuePrompt"):FindFirstChild("KeyCapF", true)
local touchGlyph = touchCap:FindFirstChild("InputGlyph")
local touchPadding = touchCap:FindFirstChildOfClass("UIPadding")
expect(touchGlyph.Text == "TAP" and touchGlyph.TextSize == 13 and isFont(touchGlyph, "Heavy"), "Touch shows TAP at 13")
expect(
	touchCap.AutomaticSize == "AutomaticSize.X" and touchGlyph.AutomaticSize == "AutomaticSize.X",
	"Pill fits the text"
)
expect(touchCap.Size.Y.Offset == 24 and touchCap.Size.X.Offset == 0, "Pill is 24 px tall")
expect(touchPadding.PaddingLeft.Offset == 6 and touchPadding.PaddingRight.Offset == 6, "Pill pads 6 px each side")
expect(touchCap:FindFirstChildOfClass("UICorner").CornerRadius.Offset == 6, "Pill corner is 6 px")

-- Gamepad: showing again replaces the card; a round cap with the button glyph.
local touchGui = playerGui:FindFirstChild("MoonRescuePrompt")
promptService.PromptShown:Fire(prompt, Enum.ProximityPromptInputType.Gamepad)
expect(touchGui.Parent == nil and promptGuis() == 1, "Showing again replaces the old card")
local padCap = playerGui:FindFirstChild("MoonRescuePrompt"):FindFirstChild("KeyCapF", true)
expect(atOffset(padCap.Size, 30, 30), "Gamepad cap is 30 x 30")
expect(padCap:FindFirstChildOfClass("UICorner").CornerRadius.Offset == 15, "Gamepad cap is round")
expect(padCap:FindFirstChild("InputGlyph").Text == "X", "Gamepad glyph drops the Button prefix")

-- Title Case keeps short joining words lower case after the first word.
promptService.PromptShown:Fire(latePrompt, Enum.ProximityPromptInputType.Keyboard)
expect(promptGuis() == 2, "Each prompt has its own card")
local lateCard: any = nil
for _, candidate in playerGui:GetChildren() do
	if candidate.Name == "MoonRescuePrompt" and candidate.Adornee == lateRoot then
		lateCard = candidate:FindFirstChild("RescueCard")
	end
end
expect(lateCard:FindFirstChild("Title").Text == "Rescue the Crew", "Title Case title")
expect(lateCard:FindFirstChild("Detail").Text == "Stranded at the Crater", "Title Case detail")

-- Destroying the prompt cleans its card up.
prompt:Destroy()
promptService.PromptHidden:Fire(latePrompt)
expect(promptGuis() == 0, "Destroyed and hidden prompts leave no cards")

-- The speech card moves onto the same surface with white Inter Semi Bold 14 text.
local speech = Instance.new("BillboardGui")
speech.Name = "RescueSpeech"
speech.Parent = astronaut
local message = Instance.new("TextLabel")
message.Name = "Message"
message.TextScaled = true
message.BackgroundTransparency = 0.08
message.Parent = speech
local speechCard = speech:FindFirstChild("MoonSpeechCard")
expect(atOffset(speech.Size, 260, 72), "Speech card is 260 x 72")
expect(speechCard ~= nil and message.Parent == speechCard, "Message moves onto the card")
expect(speechCard:FindFirstChild("MoonChrome") == nil, "No blue Moon shell on the speech card")
expect(
	sameColor(speechCard.BackgroundColor3, { R = 0, G = 0, B = 0 })
		and speechCard.BackgroundTransparency == 0.4
		and speechCard:FindFirstChildOfClass("UICorner").CornerRadius.Offset == 10
		and speechCard:FindFirstChildOfClass("UIStroke").Transparency == 0.85,
	"Speech card uses the prompt's surface"
)
expect(isFont(message, "SemiBold") and message.TextSize == 14 and sameColor(message.TextColor3, WHITE), "Speech text")
expect(not message.TextScaled and message.TextWrapped and message.BackgroundTransparency == 1, "Speech text wraps")
expect(message.ZIndex > speechCard.ZIndex, "Speech text draws over its card")
local speechPadding = message:FindFirstChild("MoonPadding")
expect(speechPadding.PaddingLeft.Offset == 18 and speechPadding.PaddingRight.Offset == 18, "Speech padding")
expect(#speech:GetChildren() == 1, "One speech card")

print(string.format("PASS Rescue prompt look, hold, release, cleanup and speech card (%d assertions)", assertions))
