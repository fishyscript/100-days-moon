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

function LunarHUDPresentation.ApplyVitals(status: Frame)
	prepare(status, {})
	local aspect = status:FindFirstChildWhichIsA("UIAspectRatioConstraint")
	if aspect then
		aspect.AspectRatio = 560 / 368
	end
	local definitions = {
		{
			prefix = "Health",
			caption = "HEALTH",
			x = 8,
			y = 0,
			size = 176,
			icon = STYLE.ASSETS.HEALTH_ICON,
			color = STYLE.HEALTH,
		},
		{
			prefix = "Food",
			caption = "HUNGER",
			x = 8,
			y = 184,
			size = 176,
			icon = STYLE.ASSETS.HUNGER_ICON,
			color = STYLE.AMBER,
		},
		{
			prefix = "Oxygen",
			caption = "OXYGEN",
			x = 194,
			y = 8,
			size = 352,
			icon = STYLE.ASSETS.OXYGEN_ICON,
			color = STYLE.CYAN,
		},
	}
	for _, definition in definitions do
		local prefix = definition.prefix .. " Dial / "
		local ring = frame(status, prefix .. "Status Ring")
		ring.AnchorPoint = Vector2.zero
		ring.Position = UDim2.fromScale(definition.x / 560, definition.y / 368)
		ring.Size = UDim2.fromScale(definition.size / 560, definition.size / 368)
		ring.BackgroundTransparency = 1
		ring.BorderSizePixel = 0
		-- Authored ring layers used different sibling depths and obscured the live values.
		ring.ZIndex = status.ZIndex
		ring.Visible = true
		for _, child in ring:GetChildren() do
			if child:IsA("GuiObject") then
				child.Visible = false
			end
		end
		image(ring, "LunarBackdrop", STYLE.ASSETS.DIAL_BACKDROP, status.ZIndex)
		local track = image(ring, "LunarTrack", STYLE.ASSETS.DIAL_FILL, status.ZIndex + 1)
		track.ImageColor3 = STYLE.TRACK
		local radial = frame(ring, "RadialFill")
		radial.AnchorPoint = Vector2.zero
		radial.Position = UDim2.fromScale(0, 0)
		radial.Size = UDim2.fromScale(1, 1)
		radial.ZIndex = status.ZIndex + 2
		radial.Visible = true
		for _, clipName in { "LeftClip", "RightClip" } do
			local clip = frame(radial, clipName)
			clip.AnchorPoint = Vector2.zero
			clip.ClipsDescendants = true
			clip.ZIndex = status.ZIndex + 2
			clip.Visible = true
			local fill = image(clip, "FillImage", STYLE.ASSETS.DIAL_FILL, status.ZIndex + 2)
			fill.AnchorPoint = Vector2.zero
			fill.ImageColor3 = definition.color
		end
		local isOxygen = definition.prefix == "Oxygen"
		local icon = image(ring, "LunarIcon", definition.icon, status.ZIndex + 3)
		icon.Position = UDim2.fromScale(0.385, 0.2)
		icon.Size = UDim2.fromScale(0.23, 0.23)
		label(
			ring,
			"Caption",
			definition.caption,
			UDim2.fromScale(0.1, 0.44),
			UDim2.fromScale(0.8, if isOxygen then 0.115 else 0.10),
			STYLE.ICE,
			false
		)
		local value = label(
			status,
			prefix .. "Value",
			if isOxygen then "45/45" else "100%",
			UDim2.fromScale(
				(definition.x + definition.size * 0.13) / 560,
				(definition.y + definition.size * 0.555) / 368
			),
			UDim2.fromScale(definition.size * 0.74 / 560, definition.size * (if isOxygen then 0.25 else 0.24) / 368),
			STYLE.VITALS_VALUE_COLOR,
			true
		)
		value.ZIndex = status.ZIndex + 4
		if isOxygen then
			local capacity = ring:FindFirstChild("Capacity")
			if capacity then
				capacity:Destroy()
			end
		end
	end
end

function LunarHUDPresentation.ApplyDay(panel: Frame)
	prepare(panel, { DayValue = true, DayLabel = true })
	panel.BackgroundColor3 = STYLE.NAVY
	panel.BackgroundTransparency = 0.08
	local border = image(panel, "LunarBorder", STYLE.ASSETS.PANEL_BORDER, panel.ZIndex)
	border.ScaleType = Enum.ScaleType.Slice
	border.SliceCenter = Rect.new(32, 32, 160, 160)
	border.SliceScale = 0.5
	label(panel, "DayLabel", "DAY", UDim2.fromScale(0.09, 0.27), UDim2.fromScale(0.25, 0.45), STYLE.MUTED, true)
	label(panel, "DayValue", "001", UDim2.fromScale(0.47, 0.13), UDim2.fromScale(0.43, 0.72), STYLE.ICE, true)
	local separator = frame(panel, "DaySeparator")
	separator.Position = UDim2.fromScale(0.41, 0.25)
	separator.Size = UDim2.new(0, 1, 0.5, 0)
	separator.BackgroundColor3 = STYLE.TRACK
	separator.BackgroundTransparency = 0
	separator.Visible = true
end

function LunarHUDPresentation.ApplyDayTransition(panel: Frame): ImageLabel
	prepare(panel, { Kicker = true, Value = true, Phase = true })
	local art = image(panel, "LunarArtwork", STYLE.ASSETS.DAY_TRANSITION, panel.ZIndex)
	label(panel, "Kicker", "NEW DAY", UDim2.fromScale(0.05, 0.086), UDim2.fromScale(0.9, 0.14), STYLE.CYAN, false)
	label(panel, "Value", "001", UDim2.fromScale(0.05, 0.25), UDim2.fromScale(0.9, 0.52), STYLE.ICE, true)
	label(
		panel,
		"Phase",
		"SURFACE OPERATIONS",
		UDim2.fromScale(0.05, 0.81),
		UDim2.fromScale(0.9, 0.12),
		STYLE.MUTED,
		false
	)
	return art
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
