--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local STYLE = GameConfig.HUD.LUNAR_STYLE

local LunarHUDPresentation = {}

local function frame(parent: Instance, name: string): Frame
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Frame") then
		return existing
	end
	local result = Instance.new("Frame")
	result.Name = name
	result.BackgroundTransparency = 1
	result.BorderSizePixel = 0
	result.Parent = parent
	return result
end

local function image(parent: GuiObject, name: string, asset: string, zIndex: number): ImageLabel
	local existing = parent:FindFirstChild(name)
	local result = if existing and existing:IsA("ImageLabel") then existing else Instance.new("ImageLabel")
	result.Name = name
	result.BackgroundTransparency = 1
	result.BorderSizePixel = 0
	result.Image = asset
	result.ImageColor3 = Color3.new(1, 1, 1)
	result.ImageTransparency = 0
	result.Size = UDim2.fromScale(1, 1)
	result.ZIndex = zIndex
	result.Visible = true
	result.Parent = parent
	return result
end

local function label(
	parent: GuiObject,
	name: string,
	copy: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	bold: boolean
): TextLabel
	local existing = parent:FindFirstChild(name)
	local result = if existing and existing:IsA("TextLabel") then existing else Instance.new("TextLabel")
	result.Name = name
	result.AnchorPoint = Vector2.zero
	result.BackgroundTransparency = 1
	result.BorderSizePixel = 0
	result.Position = position
	result.Size = size
	result.FontFace = if bold then STYLE.TITLE_FONT else STYLE.BODY_FONT
	result.Text = copy
	result.TextColor3 = color
	result.TextStrokeTransparency = 1
	result.TextTransparency = 0
	result.TextScaled = true
	result.TextXAlignment = Enum.TextXAlignment.Center
	result.TextYAlignment = Enum.TextYAlignment.Center
	result.ZIndex = parent.ZIndex + 3
	result.Visible = true
	for _, child in result:GetChildren() do
		if child:IsA("UITextSizeConstraint") or child:IsA("UIGradient") or child:IsA("UIStroke") then
			child:Destroy()
		end
	end
	result.Parent = parent
	return result
end

local function prepare(panel: Frame, keep: { [string]: boolean })
	panel.BackgroundTransparency = 1
	panel.BorderSizePixel = 0
	panel:SetAttribute("LunarHUDStyle", STYLE.REVISION)
	for _, child in panel:GetChildren() do
		if child:IsA("GuiObject") and not keep[child.Name] then
			child.Visible = false
		elseif child:IsA("UIGradient") then
			child.Enabled = false
		elseif child:IsA("UIStroke") then
			child.Transparency = 1
		elseif child:IsA("UICorner") then
			child.CornerRadius = UDim.new(0, 0)
		end
	end
end

function LunarHUDPresentation.ApplyGenerator(panel: Frame)
	prepare(panel, { LevelValue = true, UpgradeTrack = true, UpgradePercentValue = true })
	image(panel, "LunarArtwork", STYLE.ASSETS.GENERATOR, panel.ZIndex)
	label(
		panel,
		"GeneratorTitle",
		"GENERATOR",
		UDim2.fromScale(68 / 900, 25 / 312.5),
		UDim2.fromScale(556 / 900, 70 / 312.5),
		STYLE.ICE,
		true
	).TextXAlignment =
		Enum.TextXAlignment.Left
	label(
		panel,
		"LevelLabel",
		"LV",
		UDim2.fromScale(654 / 900, 35 / 312.5),
		UDim2.fromScale(90 / 900, 54 / 312.5),
		STYLE.ICE,
		true
	)
	label(
		panel,
		"LevelValue",
		"01",
		UDim2.fromScale(758 / 900, 25 / 312.5),
		UDim2.fromScale(124 / 900, 70 / 312.5),
		STYLE.ICE,
		true
	)
	label(
		panel,
		"FuelLabel",
		"FUEL",
		UDim2.fromScale(34 / 900, 133 / 312.5),
		UDim2.fromScale(550 / 900, 40 / 312.5),
		STYLE.ICE,
		false
	).TextXAlignment =
		Enum.TextXAlignment.Left
	label(
		panel,
		"UpgradePercentValue",
		"0%",
		UDim2.fromScale(608 / 900, 146 / 312.5),
		UDim2.fromScale(274 / 900, 70 / 312.5),
		STYLE.ICE,
		true
	)
	label(
		panel,
		"ShieldStatus",
		"SHIELD OFFLINE",
		UDim2.fromScale(70 / 900, 248 / 312.5),
		UDim2.fromScale(808 / 900, 48 / 312.5),
		STYLE.ICE,
		false
	).TextXAlignment =
		Enum.TextXAlignment.Left
	local pip = frame(panel, "ShieldStatusPip")
	pip.Position = UDim2.fromScale(34 / 900, 259 / 312.5)
	pip.Size = UDim2.fromScale(22 / 900, 22 / 312.5)
	pip.BackgroundTransparency = 0
	pip.BackgroundColor3 = STYLE.WARNING
	pip.ZIndex = panel.ZIndex + 2
	local track = frame(panel, "UpgradeTrack")
	prepare(track, { UpgradeFill = true })
	track.Position = UDim2.fromScale(34 / 900, 193 / 312.5)
	track.Size = UDim2.fromScale(555 / 900, 35 / 312.5)
	track.AnchorPoint = Vector2.zero
	track.BackgroundColor3 = STYLE.TRACK
	track.BackgroundTransparency = 0.35
	track.ZIndex = panel.ZIndex + 1
	local fill = frame(track, "UpgradeFill")
	fill.Position = UDim2.fromScale(0, 0)
	fill.AnchorPoint = Vector2.zero
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundTransparency = 0
	fill.BackgroundColor3 = STYLE.CYAN
	fill.ZIndex = panel.ZIndex + 2
	image(track, "LunarSegments", STYLE.ASSETS.FUEL_SEGMENTS, panel.ZIndex + 3)
end

return LunarHUDPresentation
