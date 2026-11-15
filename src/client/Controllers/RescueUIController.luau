--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

type RGB = { R: number, G: number, B: number }

local CONFIG = HUDConfig.RESCUE_PROMPT
local function rgb(color: RGB): Color3
	return Color3.fromRGB(color.R, color.G, color.B)
end
local HEAVY = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Heavy)
local SEMIBOLD = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.SemiBold)
local TEXT_COLOR = rgb(CONFIG.TEXT_COLOR)
local CARD_COLOR = rgb(CONFIG.CARD.COLOR)
local STROKE_COLOR = rgb(CONFIG.CARD.STROKE_COLOR)
local TRACK_COLOR = rgb(CONFIG.RING.TRACK_COLOR)
local FILL_COLOR = rgb(CONFIG.RING.FILL_COLOR)
local KEY_CAP_COLOR = rgb(CONFIG.KEY_CAP.COLOR)
local KEY_TEXT_COLOR = rgb(CONFIG.KEY_CAP.TEXT_COLOR)
local DIVIDER_COLOR = rgb(CONFIG.DIVIDER.COLOR)
local DOT_COLOR = rgb(CONFIG.STATUS.DOT_COLOR)
local TEXT_WIDTH_OFFSET = -(CONFIG.TEXT_X_PIXELS + CONFIG.TEXT_RIGHT_PADDING_PIXELS)
local RING_IMAGE = GameConfig.HUD.LUNAR_STYLE.ASSETS.DIAL_FILL

local RescueUIController = {}
local active: { [ProximityPrompt]: () -> () } = {}
local MASK = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.499, 1),
	NumberSequenceKeypoint.new(0.501, 0),
	NumberSequenceKeypoint.new(1, 0),
})

-- Title Case like the HUD's copy ("Stranded Astronaut"): short joining words stay lower case.
-- A local copy of FabricatorMenuLayout.DisplayCopy, so this controller doesn't load the menu.
local MINOR_WORDS = { a = true, an = true, ["and"] = true, at = true, ["for"] = true, of = true, the = true, to = true }
local function titleCase(copy: string): string
	local first = true
	return (
		string.gsub(copy, "%a[%w]*", function(word: string): string
			local lower = string.lower(word)
			local keep = not first and MINOR_WORDS[lower] == true
			first = false
			return if keep then lower else string.upper(string.sub(word, 1, 1)) .. string.sub(lower, 2)
		end)
	)
end

local function corner(parent: GuiObject, radius: UDim): ()
	local value = Instance.new("UICorner")
	value.CornerRadius = radius
	value.Parent = parent
end

-- The HUD item tag's card surface, shared by the prompt and the speech card.
local function styleCard(card: Frame): ()
	card.BackgroundColor3 = CARD_COLOR
	card.BackgroundTransparency = CONFIG.CARD.BACKGROUND_TRANSPARENCY
	card.BorderSizePixel = 0
	corner(card, UDim.new(0, CONFIG.CARD.CORNER_PIXELS))
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Border"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	stroke.Color = STROKE_COLOR
	stroke.Transparency = CONFIG.CARD.STROKE_TRANSPARENCY
	stroke.Thickness = CONFIG.CARD.STROKE_THICKNESS
	stroke.Parent = card
end

local function styleText(label: TextLabel, font: Font, size: number): ()
	label.FontFace = font
	label.TextSize = size
	label.TextColor3 = TEXT_COLOR
	label.TextScaled = false
	label.TextStrokeTransparency = 1
end

local function label(parent: GuiObject, name: string, content: string, font: Font, size: number): TextLabel
	local result = Instance.new("TextLabel")
	result.Name = name
	result.BackgroundTransparency = 1
	result.Text = content
	result.TextXAlignment = Enum.TextXAlignment.Left
	styleText(result, font, size)
	result.Parent = parent
	return result
end

-- A line in the text column beside the ring.
local function columnLabel(
	card: Frame,
	name: string,
	content: string,
	font: Font,
	size: number,
	y: number,
	height: number
): TextLabel
	local result = label(card, name, content, font, size)
	result.Position = UDim2.fromOffset(CONFIG.TEXT_X_PIXELS, y)
	result.Size = UDim2.new(1, TEXT_WIDTH_OFFSET, 0, height)
	result.TextTruncate = Enum.TextTruncate.AtEnd
	return result
end

local function ringImage(parent: GuiObject, name: string, position: UDim2, size: UDim2): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = RING_IMAGE
	image.ScaleType = Enum.ScaleType.Fit
	image.Position = position
	image.Size = size
	image.Parent = parent
	return image
end

-- The input glyph on a light key cap in the middle of the ring: a square key for the keyboard,
-- a round button for a gamepad, and a TAP pill as wide as its text for touch.
local function keyCap(ring: Frame, prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): ()
	local style = CONFIG.KEY_CAP
	local touch = inputType == Enum.ProximityPromptInputType.Touch
	local gamepad = inputType == Enum.ProximityPromptInputType.Gamepad
	local cap = Instance.new("Frame")
	cap.Name = "KeyCapF"
	cap.AnchorPoint = Vector2.new(0.5, 0.5)
	cap.Position = UDim2.fromScale(0.5, 0.5)
	cap.BackgroundColor3 = KEY_CAP_COLOR
	cap.BackgroundTransparency = style.BACKGROUND_TRANSPARENCY
	cap.BorderSizePixel = 0
	cap.ZIndex = CONFIG.Z.KEY_CAP
	corner(cap, UDim.new(0, if gamepad then style.GAMEPAD_CORNER_PIXELS else style.CORNER_PIXELS))
	local glyph = label(
		cap,
		"InputGlyph",
		if touch
			then CONFIG.COPY.TOUCH_GLYPH
			elseif gamepad then (string.gsub(prompt.GamepadKeyCode.Name, "Button", ""))
			else prompt.KeyboardKeyCode.Name,
		HEAVY,
		if touch then style.TOUCH_TEXT_SIZE else style.TEXT_SIZE
	)
	glyph.TextColor3 = KEY_TEXT_COLOR
	glyph.TextXAlignment = Enum.TextXAlignment.Center
	if touch then
		cap.AutomaticSize = Enum.AutomaticSize.X
		cap.Size = UDim2.fromOffset(0, style.TOUCH_HEIGHT_PIXELS)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, style.TOUCH_PADDING_PIXELS)
		padding.PaddingRight = UDim.new(0, style.TOUCH_PADDING_PIXELS)
		padding.Parent = cap
		glyph.AutomaticSize = Enum.AutomaticSize.X
		glyph.Size = UDim2.fromScale(0, 1)
	else
		cap.Size = UDim2.fromOffset(style.SIZE_PIXELS, style.SIZE_PIXELS)
		glyph.Size = UDim2.fromScale(1, 1)
	end
	cap.Parent = ring
end

local function shown(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	if prompt.Name ~= "RescuePrompt" or not prompt.Parent then
		return
	end
	if active[prompt] then
		active[prompt]()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "MoonRescuePrompt"
	gui.Adornee = prompt.Parent
	gui.AlwaysOnTop = true
	gui.Active = true
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Size = UDim2.fromOffset(CONFIG.CARD.WIDTH_PIXELS, CONFIG.CARD.HEIGHT_PIXELS)
	gui.StudsOffsetWorldSpace = Vector3.new(0, CONFIG.STUDS_OFFSET_Y, 0)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local card = Instance.new("Frame")
	card.Name = "RescueCard"
	card.Size = UDim2.fromScale(1, 1)
	styleCard(card)
	card.Parent = gui

	local ringStyle = CONFIG.RING
	local ring = Instance.new("Frame")
	ring.Name = "HoldProgress"
	ring.BackgroundTransparency = 1
	ring.Position = UDim2.fromOffset(ringStyle.X_PIXELS, ringStyle.Y_PIXELS)
	ring.Size = UDim2.fromOffset(ringStyle.SIZE_PIXELS, ringStyle.SIZE_PIXELS)
	ring.Parent = card
	local track = ringImage(ring, "Track", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	track.ImageColor3 = TRACK_COLOR
	track.ImageTransparency = ringStyle.TRACK_TRANSPARENCY
	track.ZIndex = CONFIG.Z.TRACK
	local fills: { ImageLabel } = {}
	local gradients: { UIGradient } = {}
	for index = 1, 2 do
		local clip = Instance.new("Frame")
		clip.Name = if index == 1 then "LeftClip" else "RightClip"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromScale(0.5, 1)
		clip.Position = UDim2.fromScale((index - 1) * 0.5, 0)
		clip.ZIndex = CONFIG.Z.FILL
		clip.Parent = ring
		local fill = ringImage(clip, "Fill", UDim2.fromScale(if index == 1 then 0 else -1, 0), UDim2.fromScale(2, 1))
		fill.ImageColor3 = FILL_COLOR
		fill.Visible = false
		local gradient = Instance.new("UIGradient")
		gradient.Name = "Mask"
		gradient.Transparency = MASK
		gradient.Parent = fill
		fills[index] = fill
		gradients[index] = gradient
	end
	keyCap(ring, prompt, inputType)

	columnLabel(
		card,
		"Title",
		titleCase(prompt.ActionText),
		HEAVY,
		CONFIG.TITLE.TEXT_SIZE,
		CONFIG.TITLE.Y_PIXELS,
		CONFIG.TITLE.HEIGHT_PIXELS
	)
	local dividerStyle = CONFIG.DIVIDER
	local divider = Instance.new("ImageLabel")
	divider.Name = "Divider"
	divider.BackgroundTransparency = 1
	divider.Image = dividerStyle.IMAGE
	divider.ImageColor3 = DIVIDER_COLOR
	divider.ImageTransparency = dividerStyle.TRANSPARENCY
	-- Fit, as the Figma draft does: the brush keeps its proportions inside the slot.
	divider.ScaleType = Enum.ScaleType.Fit
	divider.Position = UDim2.fromOffset(CONFIG.TEXT_X_PIXELS, dividerStyle.Y_PIXELS)
	divider.Size = UDim2.fromOffset(dividerStyle.WIDTH_PIXELS, dividerStyle.HEIGHT_PIXELS)
	divider.Parent = card
	local detail = columnLabel(
		card,
		"Detail",
		titleCase(prompt.ObjectText),
		SEMIBOLD,
		CONFIG.DETAIL.TEXT_SIZE,
		CONFIG.DETAIL.Y_PIXELS,
		CONFIG.DETAIL.HEIGHT_PIXELS
	)
	detail.TextTransparency = CONFIG.DETAIL.TEXT_TRANSPARENCY

	local statusStyle = CONFIG.STATUS
	local statusRow = Instance.new("Frame")
	statusRow.Name = "StatusH"
	statusRow.BackgroundTransparency = 1
	statusRow.Position = UDim2.fromOffset(CONFIG.TEXT_X_PIXELS, statusStyle.Y_PIXELS)
	statusRow.Size = UDim2.new(1, TEXT_WIDTH_OFFSET, 0, statusStyle.HEIGHT_PIXELS)
	statusRow.Parent = card
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, statusStyle.GAP_PIXELS)
	layout.Parent = statusRow
	-- The list layout skips the hidden dot, so the idle text lines up with the column.
	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.BackgroundColor3 = DOT_COLOR
	dot.BorderSizePixel = 0
	dot.Size = UDim2.fromOffset(statusStyle.DOT_PIXELS, statusStyle.DOT_PIXELS)
	dot.LayoutOrder = 1
	dot.Visible = false
	corner(dot, UDim.new(0.5, 0))
	dot.Parent = statusRow
	local status = label(statusRow, "Status", CONFIG.COPY.STATUS_IDLE, HEAVY, statusStyle.TEXT_SIZE)
	status.LayoutOrder = 2
	status.AutomaticSize = Enum.AutomaticSize.X
	status.Size = UDim2.fromScale(0, 1)

	local hit = Instance.new("TextButton")
	hit.Name = "HoldAction"
	hit.BackgroundTransparency = 1
	hit.Size = UDim2.fromScale(1, 1)
	hit.Text = ""
	hit.Active = true
	hit.ZIndex = CONFIG.Z.HOLD_BUTTON
	hit.Parent = card
	local progress = Instance.new("NumberValue")
	progress.Name = "HoldRatio"
	progress.Parent = card
	local tween: Tween? = nil
	local connections: { RBXScriptConnection } = {}
	local held = false
	local function endPointerHold()
		if held then
			held = false
			prompt:InputHoldEnd()
		end
	end
	local function reset()
		if tween then
			tween:Cancel()
			tween = nil
		end
		progress.Value = 0
		status.Text = CONFIG.COPY.STATUS_IDLE
		dot.Visible = false
	end
	table.insert(
		connections,
		progress.Changed:Connect(function(value: number)
			-- Existing instances only; the ring uses the same two masks as the vitals HUD.
			local first = math.clamp(value * 2, 0, 1)
			local second = math.clamp((value - 0.5) * 2, 0, 1)
			fills[1].Visible = first > 0
			fills[2].Visible = second > 0
			gradients[1].Rotation = 360 - first * 180
			gradients[2].Rotation = 180 - second * 180
		end)
	)
	table.insert(
		connections,
		prompt.PromptButtonHoldBegan:Connect(function()
			reset()
			status.Text = CONFIG.COPY.STATUS_HOLDING
			dot.Visible = true
			local holdTween = TweenService:Create(
				progress,
				TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear),
				{ Value = 1 }
			)
			tween = holdTween
			holdTween:Play()
		end)
	)
	table.insert(connections, prompt.PromptButtonHoldEnded:Connect(reset))
	table.insert(
		connections,
		hit.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				held = true
				prompt:InputHoldBegin()
			end
		end)
	)
	table.insert(
		connections,
		hit.InputEnded:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				endPointerHold()
			end
		end)
	)
	table.insert(connections, hit.MouseLeave:Connect(endPointerHold))
	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		endPointerHold()
		if tween then
			tween:Cancel()
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		active[prompt] = nil
		gui:Destroy()
	end
	active[prompt] = cleanup
	table.insert(connections, prompt.Destroying:Connect(cleanup))
end

-- The rescued astronaut's speech bubble (built by RescueSystem) moves onto the same card.
local function styleSpeech(message: TextLabel, gui: BillboardGui): ()
	local speech = CONFIG.SPEECH
	gui.Size = UDim2.fromOffset(speech.WIDTH_PIXELS, speech.HEIGHT_PIXELS)
	local card = Instance.new("Frame")
	card.Name = "MoonSpeechCard"
	card.Size = UDim2.fromScale(1, 1)
	styleCard(card)
	card.Parent = gui
	message.Parent = card
	message.BackgroundTransparency = 1
	message.ZIndex = card.ZIndex + 1
	styleText(message, SEMIBOLD, speech.TEXT_SIZE)
	message.TextWrapped = true
	local padding = Instance.new("UIPadding")
	padding.Name = "MoonPadding"
	padding.PaddingLeft = UDim.new(0, speech.PADDING_X_PIXELS)
	padding.PaddingRight = UDim.new(0, speech.PADDING_X_PIXELS)
	padding.Parent = message
end

local function inspect(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == "RescuePrompt" then
		instance.Style = Enum.ProximityPromptStyle.Custom
	elseif instance:IsA("TextLabel") then
		local gui = instance.Parent
		if gui and gui:IsA("BillboardGui") and gui.Name == "RescueSpeech" then
			styleSpeech(instance, gui)
		end
	end
end

function RescueUIController.Init()
	ProximityPromptService.PromptShown:Connect(shown)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		if active[prompt] then
			active[prompt]()
		end
	end)
	Workspace.DescendantAdded:Connect(inspect)
	for _, instance in Workspace:GetDescendants() do
		inspect(instance)
	end
end

return RescueUIController
