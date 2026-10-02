--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local C = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)

local RescueUIController = {}
local active: { [ProximityPrompt]: () -> () } = {}
local MASK = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.499, 1),
	NumberSequenceKeypoint.new(0.501, 0),
	NumberSequenceKeypoint.new(1, 0),
})

local function label(
	parent: GuiObject,
	name: string,
	content: string,
	size: number,
	position: UDim2,
	bounds: UDim2
): TextLabel
	local result: TextLabel = Moon.Node(parent, "TextLabel", name)
	result.BackgroundTransparency = 1
	result.Text = content
	result.Position = position
	result.Size = bounds
	result.ZIndex = parent.ZIndex + 3
	result.TextXAlignment = Enum.TextXAlignment.Left
	Moon.Text(result, size)
	return result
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
	gui.Size = UDim2.fromOffset(300, 96)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local card = Instance.new("Frame")
	card.Name = "RescueCard"
	card.Size = UDim2.fromScale(1, 1)
	card.Parent = gui
	Moon.Shell(card)
	local title =
		label(card, "Title", string.upper(prompt.ActionText), 22, UDim2.fromOffset(82, 15), UDim2.new(1, -98, 0, 28))
	Moon.Text(title, 22, true)
	label(card, "Detail", string.upper(prompt.ObjectText), 11, UDim2.fromOffset(82, 46), UDim2.new(1, -98, 0, 18)).TextColor3 =
		C.MUTED
	local status = label(card, "Status", "HOLD TO RESCUE", 10, UDim2.fromOffset(82, 66), UDim2.new(1, -98, 0, 16))
	status.TextColor3 = C.CYAN
	local ring = Instance.new("Frame")
	ring.Name = "HoldProgress"
	ring.BackgroundTransparency = 1
	ring.Position = UDim2.fromOffset(14, 20)
	ring.Size = UDim2.fromOffset(60, 60)
	ring.Parent = card
	local ringImage = GameConfig.HUD.LUNAR_STYLE.ASSETS.DIAL_FILL
	Moon.Icon(ring, "Track", ringImage, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1)).ImageColor3 = C.TRACK
	local fills: { ImageLabel } = {}
	local gradients: { UIGradient } = {}
	for index = 1, 2 do
		local clip = Instance.new("Frame")
		clip.Name = if index == 1 then "LeftClip" else "RightClip"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromScale(0.5, 1)
		clip.Position = UDim2.fromScale((index - 1) * 0.5, 0)
		clip.Parent = ring
		local fill =
			Moon.Icon(clip, "Fill", ringImage, UDim2.fromScale(if index == 1 then 0 else -1, 0), UDim2.fromScale(2, 1))
		fill.ImageColor3 = C.CYAN
		fill.Visible = false
		local gradient = Instance.new("UIGradient")
		gradient.Name = "Mask"
		gradient.Transparency = MASK
		gradient.Parent = fill
		fills[index] = fill
		gradients[index] = gradient
	end
	local glyph = if inputType == Enum.ProximityPromptInputType.Touch
		then "TAP"
		elseif inputType == Enum.ProximityPromptInputType.Gamepad then string.gsub(
			prompt.GamepadKeyCode.Name,
			"Button",
			""
		)
		else prompt.KeyboardKeyCode.Name
	local key = label(ring, "InputGlyph", glyph, 16, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	key.TextXAlignment = Enum.TextXAlignment.Center
	local hit = Instance.new("TextButton")
	hit.Name = "HoldAction"
	hit.BackgroundTransparency = 1
	hit.Size = UDim2.fromScale(1, 1)
	hit.Text = ""
	hit.Active = true
	hit.ZIndex = 10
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
		status.Text = "HOLD TO RESCUE"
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
			status.Text = "RESCUING..."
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

local function inspect(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == "RescuePrompt" then
		instance.Style = Enum.ProximityPromptStyle.Custom
	elseif
		instance:IsA("TextLabel")
		and instance.Parent
		and instance.Parent:IsA("BillboardGui")
		and instance.Parent.Name == "RescueSpeech"
	then
		local gui = instance.Parent
		gui.Size = UDim2.fromOffset(260, 72)
		local card: Frame = Moon.Node(gui, "Frame", "MoonSpeechCard")
		card.Size = UDim2.fromScale(1, 1)
		Moon.Shell(card)
		instance.Parent = card
		instance.BackgroundTransparency = 1
		instance.ZIndex = card.ZIndex + 3
		Moon.Text(instance, 14)
		instance.TextWrapped = true
		local padding: UIPadding = Moon.Node(instance, "UIPadding", "MoonPadding")
		padding.PaddingLeft = UDim.new(0, 18)
		padding.PaddingRight = UDim.new(0, 18)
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
