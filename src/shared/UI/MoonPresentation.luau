--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Moon = {}

function Moon.Node(parent: Instance, className: string, name: string): any
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local result = Instance.new(className)
	result.Name = name
	result.Parent = parent
	return result
end

function Moon.Text(label: any, size: number, heading: boolean?)
	label.FontFace = if heading then Config.TITLE_FONT else Config.BODY_FONT
	label.TextColor3 = Config.ICE
	label.TextSize = size
	label.TextScaled = false
	label.TextStrokeTransparency = 1
	for _, child in label:GetChildren() do
		if child:IsA("UITextSizeConstraint") then
			child:Destroy()
		end
	end
end

function Moon.Icon(parent: GuiObject, name: string, asset: string, position: UDim2, size: UDim2): ImageLabel
	local icon: ImageLabel = Moon.Node(parent, "ImageLabel", name)
	icon.BackgroundTransparency = 1
	icon.Image = asset
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Position = position
	icon.Size = size
	icon.ZIndex = parent.ZIndex + 2
	return icon
end

function Moon.Shell(panel: GuiObject, tone: string?): ImageLabel
	panel.BackgroundColor3 = Config.NAVY
	panel.BackgroundTransparency = 0.08
	panel.BorderSizePixel = 0
	for _, child in panel:GetChildren() do
		if child:IsA("UIStroke") then
			child.Enabled = false
		elseif child:IsA("UIGradient") then
			child.Enabled = false
		elseif child:IsA("GuiObject") and string.sub(child.Name, 1, 15) == "FoundationPanel" then
			child.Visible = false
		end
	end
	local shell = Moon.Icon(
		panel,
		"MoonChrome",
		if tone == "critical"
			then Config.ASSETS.PanelCritical
			elseif tone == "warning" then Config.ASSETS.PanelWarning
			else Config.ASSETS.Panel,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 1)
	)
	shell.ScaleType = Enum.ScaleType.Slice
	shell.SliceCenter = Config.SLICE_CENTER
	shell.SliceScale = Config.SLICE_SCALE
	shell.ZIndex = panel.ZIndex
	return shell
end

function Moon.Button(button: TextButton, glyph: string?)
	Moon.Shell(button)
	Moon.Text(button, 16, true)
	button.AutoButtonColor = false
	if glyph then
		button.Text = ""
		Moon.Icon(button, "MoonGlyph", glyph, UDim2.new(0.5, -12, 0.5, -12), UDim2.fromOffset(24, 24))
	end
	if button:GetAttribute("MoonActionBound") then
		return
	end
	button:SetAttribute("MoonActionBound", true)
	local function tint(color: Color3)
		local chrome = button:FindFirstChild("MoonChrome")
		if chrome and chrome:IsA("ImageLabel") then
			TweenService:Create(chrome, TweenInfo.new(Config.ACTION_TWEEN_SECONDS), { ImageColor3 = color }):Play()
		end
	end
	button.MouseEnter:Connect(function()
		if button.Active then
			tint(Config.CYAN)
		end
	end)
	button.MouseLeave:Connect(function()
		tint(Color3.new(1, 1, 1))
	end)
	button.MouseButton1Down:Connect(function()
		if button.Active then
			tint(Config.MUTED)
		end
	end)
	button.MouseButton1Up:Connect(function()
		tint(Color3.new(1, 1, 1))
	end)
end

return Moon
