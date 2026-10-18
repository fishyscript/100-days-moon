--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local C = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)
local Runtime = {}

local function text(parent: GuiObject, name: string, size: number, heading: boolean?): TextLabel
	local label: TextLabel = Moon.Node(parent, "TextLabel", name)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = parent.ZIndex + 2
	Moon.Text(label, size, heading)
	return label
end

function Runtime.Spectate(panel: Frame)
	Moon.Shell(panel)
	panel.Size = UDim2.fromOffset(C.SPECTATE_SIZE.X, C.SPECTATE_SIZE.Y)
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -20)
	local kicker = text(panel, "MoonKicker", 11)
	kicker.Text = "SPECTATING // CREW LINK"
	kicker.TextColor3 = C.CYAN
	kicker.Position = UDim2.fromOffset(64, 12)
	kicker.Size = UDim2.new(1, -128, 0, 20)
	kicker.TextXAlignment = Enum.TextXAlignment.Center
	local name = panel:FindFirstChild("TargetLabel")
	if name and name:IsA("TextLabel") then
		Moon.Text(name, 18, true)
		name.ZIndex = panel.ZIndex + 2
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.Position = UDim2.fromOffset(62, 34)
		name.Size = UDim2.new(1, -124, 0, 30)
	end
	for index, buttonName in { "PrevButton", "NextButton" } do
		local button = panel:FindFirstChild(buttonName)
		if button and button:IsA("TextButton") then
			button.ZIndex = panel.ZIndex + 2
			Moon.Button(button, if index == 1 then C.ASSETS.Left else C.ASSETS.Right)
			button.Position = if index == 1 then UDim2.fromOffset(10, 22) else UDim2.new(1, -54, 0, 22)
			button.Size = UDim2.fromOffset(44, 44)
		end
	end
end

function Runtime.Result(overlay: Frame, label: TextLabel)
	overlay.BackgroundColor3 = C.NAVY
	Moon.Text(label, 36, true)
	label.TextColor3 = C.ICE
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.new(0.9, 0, 0, 50)
	local kicker = text(overlay, "MoonResultKicker", 12)
	kicker.Text = "LUNAR OPERATIONS // EXPEDITION LOG"
	kicker.TextColor3 = C.CYAN
	kicker.AnchorPoint = Vector2.new(0.5, 1)
	kicker.Position = UDim2.new(0.5, 0, 0.5, -34)
	kicker.Size = UDim2.new(0.9, 0, 0, 24)
	kicker.TextXAlignment = Enum.TextXAlignment.Center
	local detail = text(overlay, "MoonResultDetail", 12)
	detail.Text = "SEALING CREW TELEMETRY"
	detail.TextColor3 = C.MUTED
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.new(0.5, 0, 0.5, 38)
	detail.Size = UDim2.new(0.9, 0, 0, 24)
	detail.TextXAlignment = Enum.TextXAlignment.Center
end

return Runtime
