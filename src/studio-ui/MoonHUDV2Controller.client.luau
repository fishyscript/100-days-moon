--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local screen = script.Parent :: ScreenGui
local root = screen:WaitForChild("Root") :: any
local vitalStack = root:WaitForChild("VitalStack") :: any
local dayCounter = root:WaitForChild("DayCounter") :: any
local shieldChip = root:WaitForChild("ShieldStatusChip") :: any
local dayTransition = root:WaitForChild("DayTransition") :: any

local COLORS = {
	track = Color3.fromRGB(18, 42, 56),
	line = Color3.fromRGB(49, 86, 107),
	health = Color3.fromRGB(255, 100, 118),
	oxygen = Color3.fromRGB(69, 229, 255),
	hunger = Color3.fromRGB(244, 185, 75),
	shield = Color3.fromRGB(111, 145, 255),
	nominal = Color3.fromRGB(107, 232, 169),
	caution = Color3.fromRGB(255, 210, 74),
	critical = Color3.fromRGB(255, 79, 100),
	offline = Color3.fromRGB(120, 146, 160),
	advisory = Color3.fromRGB(88, 184, 255),
}

local OFFSCREEN = UDim2.fromOffset(-10000, -10000)
local SEGMENTS = 10
local currentGameHud: ScreenGui? = nil
local legacy: any = {}
local shield: any = {}
local lastViewport = Vector2.zero
local parkedPositions: { [GuiObject]: UDim2 } = {}

type Metric = {
	id: string,
	stem: string,
	labelKey: string,
	barKey: string,
	row: any,
	color: Color3,
	cautionAt: number,
	criticalAt: number,
	target: number,
	display: number,
	segments: { any },
}

local function findDescendant(rootObject: Instance?, name: string): Instance?
	return rootObject and rootObject:FindFirstChild(name, true) or nil
end

local function restoreLegacy()
	for object, position in pairs(parkedPositions) do
		if object.Parent then
			object.Position = position
		end
	end
	table.clear(parkedPositions)
end

local function legacyBindingsValid(): boolean
	for _, name in
		{
			"HealthBar",
			"HealthLabel",
			"HungerBar",
			"HungerLabel",
			"HungerWarning",
			"OxygenBar",
			"OxygenLabel",
			"DayLabel",
			"DayTransitionLabel",
		}
	do
		local object = legacy[name]
		if object == nil or object.Parent == nil then
			return false
		end
	end
	return true
end

local function refreshBindings(): boolean
	local candidate = playerGui:FindFirstChild("GameHUD")
	if not candidate or not candidate:IsA("ScreenGui") then
		restoreLegacy()
		currentGameHud = nil
		table.clear(legacy)
		table.clear(shield)
		screen.Enabled = false
		return false
	end

	if candidate ~= currentGameHud or not legacyBindingsValid() then
		restoreLegacy()
		currentGameHud = candidate
		lastViewport = Vector2.zero
		legacy = {
			HealthBar = findDescendant(candidate, "HealthBar"),
			HealthLabel = findDescendant(candidate, "HealthLabel"),
			HungerBar = findDescendant(candidate, "HungerBar"),
			HungerLabel = findDescendant(candidate, "HungerLabel"),
			HungerWarning = findDescendant(candidate, "HungerWarning"),
			OxygenBar = findDescendant(candidate, "OxygenBar"),
			OxygenLabel = findDescendant(candidate, "OxygenLabel"),
			DayLabel = findDescendant(candidate, "DayLabel"),
			DayTransitionLabel = findDescendant(candidate, "DayTransitionLabel"),
		}

		local panel = candidate:FindFirstChild("ShieldPanel")
		local fuelBar = panel and panel:FindFirstChild("FuelBar")
		shield = {
			Panel = panel,
			LevelLabel = panel and panel:FindFirstChild("LevelLabel"),
			FuelBar = fuelBar,
			Fill = fuelBar and fuelBar:FindFirstChild("Fill"),
			PercentLabel = panel and panel:FindFirstChild("MoonHUDV2_PercentLabel"),
			StatusLabel = panel and panel:FindFirstChild("MoonHUDV2_StatusLabel"),
			IntegrityLabel = panel and panel:FindFirstChild("MoonHUDV2_IntegrityLabel"),
			ActionLabel = panel and panel:FindFirstChild("MoonHUDV2_ActionLabel"),
		}
	end

	screen.Enabled = candidate.Enabled
	if not candidate.Enabled then
		restoreLegacy()
		return false
	end
	return screen.Enabled
end

local function parkLegacy()
	for name, object in pairs(legacy) do
		if name ~= "HungerWarning" and object and object:IsA("GuiObject") then
			if object.Position ~= OFFSCREEN then
				parkedPositions[object] = object.Position
			end
			object.Position = OFFSCREEN
		end
	end
end

local function clampPercent(value: any): number?
	if typeof(value) ~= "number" or value ~= value then
		return nil
	end
	return math.clamp(value, 0, 1)
end

local function normalizeValue(value: any, maximum: any): number?
	if typeof(value) ~= "number" then
		return nil
	end
	if typeof(maximum) == "number" and maximum > 0 then
		return clampPercent(value / maximum)
	end
	if value > 1 then
		return clampPercent(value / 100)
	end
	return clampPercent(value)
end

local function textPercent(label: any): number?
	if not label or not label:IsA("TextLabel") then
		return nil
	end

	local source = label.Text:gsub("<.->", ""):gsub(",", "")
	local current, maximum = source:match("([%+%-]?%d+%.?%d*)%s*/%s*([%+%-]?%d+%.?%d*)")
	local currentNumber = tonumber(current)
	local maximumNumber = tonumber(maximum)
	if currentNumber and maximumNumber and maximumNumber > 0 then
		return clampPercent(currentNumber / maximumNumber)
	end

	local percentage = source:match("([%+%-]?%d+%.?%d*)%s*%%")
	local percentageNumber = tonumber(percentage)
	if percentageNumber then
		return clampPercent(percentageNumber / 100)
	end

	local number = tonumber(source:match("[%+%-]?%d+%.?%d*"))
	if number then
		if number >= 0 and number <= 1 and source:find("%.") then
			return clampPercent(number)
		end
		return clampPercent(number / 100)
	end

	return nil
end

local function objectValuePercent(object: Instance?, stem: string): number?
	if not object then
		return nil
	end

	local currentNames = { stem, stem .. "Value", "Current" .. stem, "Value", "Current" }
	local maximumNames = { "Max" .. stem, stem .. "Max", "Maximum" .. stem, "MaxValue", "Maximum" }
	local current: number? = nil
	local maximum: number? = nil

	for _, name in ipairs(currentNames) do
		local attribute = object:GetAttribute(name)
		if typeof(attribute) == "number" then
			current = attribute
			break
		end
	end
	for _, name in ipairs(maximumNames) do
		local attribute = object:GetAttribute(name)
		if typeof(attribute) == "number" then
			maximum = attribute
			break
		end
	end

	if current ~= nil then
		return normalizeValue(current, maximum)
	end

	for _, descendant in ipairs(object:GetDescendants()) do
		if descendant:IsA("NumberValue") then
			if table.find(currentNames, descendant.Name) then
				current = descendant.Value
			elseif table.find(maximumNames, descendant.Name) then
				maximum = descendant.Value
			end
		end
	end

	return current ~= nil and normalizeValue(current, maximum) or nil
end

local function widthPercent(guiObject: Instance?): number?
	if not guiObject or not guiObject:IsA("GuiObject") then
		return nil
	end

	local xScale = guiObject.Size.X.Scale
	local xOffset = guiObject.Size.X.Offset
	if xScale >= 0 and xScale <= 1 and math.abs(xOffset) <= 2 then
		return clampPercent(xScale)
	end

	local parent = guiObject.Parent
	if parent and parent:IsA("GuiObject") and parent.AbsoluteSize.X > 0 then
		return clampPercent(guiObject.AbsoluteSize.X / parent.AbsoluteSize.X)
	end
	return nil
end

local function barPercent(bar: Instance?, stem: string): number?
	if not bar then
		return nil
	end

	local fromValue = objectValuePercent(bar, stem)
	if fromValue ~= nil then
		return fromValue
	end

	local carrier = bar:FindFirstChild("Fill", true)
		or bar:FindFirstChild("Progress", true)
		or bar:FindFirstChild("BarFill", true)
	if carrier and carrier:IsA("GuiObject") then
		local value = widthPercent(carrier)
		if value ~= nil then
			return value
		end
	end

	return widthPercent(bar)
end

local function playerAttributePercent(stem: string): number?
	local value = player:GetAttribute(stem)
	if typeof(value) ~= "number" then
		return nil
	end
	local maximum = player:GetAttribute("Max" .. stem)
	if typeof(maximum) ~= "number" then
		maximum = player:GetAttribute(stem .. "Max")
	end
	return normalizeValue(value, maximum)
end

local function humanoidPercent(): number?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MaxHealth > 0 then
		return clampPercent(humanoid.Health / humanoid.MaxHealth)
	end
	return nil
end

local metrics: { Metric } = {
	{
		id = "Health",
		stem = "Health",
		labelKey = "HealthLabel",
		barKey = "HealthBar",
		row = vitalStack.HealthRow,
		color = COLORS.health,
		cautionAt = 0.30,
		criticalAt = 0.15,
		target = 1,
		display = 1,
		segments = {},
	},
	{
		id = "Oxygen",
		stem = "Oxygen",
		labelKey = "OxygenLabel",
		barKey = "OxygenBar",
		row = vitalStack.OxygenRow,
		color = COLORS.oxygen,
		cautionAt = 0.40,
		criticalAt = 0.20,
		target = 1,
		display = 1,
		segments = {},
	},
	{
		id = "Hunger",
		stem = "Hunger",
		labelKey = "HungerLabel",
		barKey = "HungerBar",
		row = vitalStack.HungerRow,
		color = COLORS.hunger,
		cautionAt = 0.25,
		criticalAt = 0.10,
		target = 1,
		display = 1,
		segments = {},
	},
}

for _, metric in ipairs(metrics) do
	for index = 1, SEGMENTS do
		local segment = metric.row.SegmentTrack:FindFirstChild(string.format("Segment%02d", index))
		if segment then
			table.insert(metric.segments, segment)
		end
	end
end

local function resolveMetric(metric: Metric): number
	if metric.id == "Health" then
		return humanoidPercent()
			or textPercent(legacy[metric.labelKey])
			or barPercent(legacy[metric.barKey], metric.stem)
			or metric.target
	end

	return playerAttributePercent(metric.stem)
		or textPercent(legacy[metric.labelKey])
		or barPercent(legacy[metric.barKey], metric.stem)
		or metric.target
end

local function updateMetric(metric: Metric, now: number)
	local hungerWarning = legacy.HungerWarning
	local forcedWarning = metric.id == "Hunger"
		and hungerWarning ~= nil
		and hungerWarning:IsA("GuiObject")
		and hungerWarning.Visible == true
	local value = metric.display
	local critical = value <= metric.criticalAt
	local caution = not critical and (value <= metric.cautionAt or forcedWarning)
	local activeColor = critical and COLORS.critical or caution and COLORS.caution or metric.color

	metric.row.Readout.Text = string.format("%d%%", math.floor(value * 100 + 0.5))
	metric.row.Readout.TextColor3 = activeColor
	metric.row.AlertBar.Visible = critical or caution
	metric.row.AlertBar.BackgroundColor3 = activeColor

	if critical and screen:GetAttribute("EnableCriticalPulse") then
		metric.row.BackgroundTransparency = 0.42
			+ ((math.sin(now * GameConfig.HUD.MOON_HUD_CRITICAL_PULSE_RATE) + 1) * 0.5) * 0.18
	else
		metric.row.BackgroundTransparency = 0.54
	end

	for index, segment in ipairs(metric.segments) do
		local amount = math.clamp(value * SEGMENTS - (index - 1), 0, 1)
		segment.Fill.Size = UDim2.fromScale(amount, 1)
		segment.Fill.BackgroundColor3 = activeColor
		segment.Hatch.Visible = critical and amount < 0.98
	end
end

local function dayValues(): (number, number)
	local source = legacy.DayLabel
	local text = source and source:IsA("TextLabel") and source.Text or "Day 1 / 100"
	text = text:gsub("<.->", "")
	local current, maximum = text:match("(%d+)%s*/%s*(%d+)")
	if current and maximum then
		local currentNumber = tonumber(current)
		local maximumNumber = tonumber(maximum)
		if currentNumber and maximumNumber then
			return currentNumber, maximumNumber
		end
	end
	local numbers: { number } = {}
	for value in text:gmatch("%d+") do
		local number = tonumber(value)
		if number then
			table.insert(numbers, number)
		end
	end
	return numbers[1] or 1, numbers[2] or 100
end

local function dayProgress(): number
	local remaining = workspace:GetAttribute("DayTimeRemaining")
	local duration = workspace:GetAttribute("DayLengthSeconds")
	if typeof(remaining) ~= "number" or typeof(duration) ~= "number" or duration <= 0 then
		return 0
	end
	return math.clamp(1 - remaining / duration, 0, 1)
end

local function updateDay()
	local day, total = dayValues()
	dayCounter.DayValue.Text = string.format("%03d", math.clamp(math.floor(day), 0, 999))
	dayCounter.TotalValue.Text = "/ " .. tostring(total)

	local progress = dayProgress()
	local night = progress >= 0.5
	local phaseColor = night and COLORS.advisory or COLORS.oxygen
	dayCounter.PhaseChip.BackgroundColor3 = phaseColor
	dayCounter.PhaseChip.Stroke.Color = phaseColor
	dayCounter.PhaseChip.PhaseStatus.TextColor3 = phaseColor
	dayCounter.PhaseChip.PhaseStatus.Text = night and "NIGHT" or "DAYLIGHT"
	dayCounter.TopKeyline.BackgroundColor3 = phaseColor
	dayCounter.CycleTrack.Fill.BackgroundColor3 = phaseColor
	dayCounter.CycleTrack.Fill.Size = UDim2.fromScale(progress, 1)

	local source = legacy.DayTransitionLabel
	local visible = source and source:IsA("TextLabel") and source.Visible and source.TextTransparency < 0.98
	dayTransition.Visible = visible or false
	if visible then
		dayTransition.Value.Text = source.Text
		dayTransition.Value.TextTransparency = source.TextTransparency
		dayTransition.Kicker.TextTransparency = math.clamp(source.TextTransparency + 0.08, 0, 1)
		dayTransition.Phase.Text = night and "SUNSET" or "SUNRISE"
		dayTransition.Phase.TextTransparency = math.clamp(source.TextTransparency + 0.12, 0, 1)
		dayCounter.PhaseChip.PhaseStatus.Text = "TRANSITION"
	end
end

local function shieldPercent(): number
	-- The existing controllers already own FuelBar.Fill, so mirror that endpoint first.
	local fromFill = widthPercent(shield.Fill)
	if fromFill ~= nil then
		return fromFill
	end
	return playerAttributePercent("Shield") or playerAttributePercent("ShieldCharge") or 0
end

local function generatorActive(): boolean?
	-- SurvivalHUDController publishes this attribute through VisualSystem. Prefer it so
	-- a fueled-but-disabled generator is never presented as ACTIVE by the new HUD.
	local panelValue = shield.Panel and shield.Panel:GetAttribute("MissionControlGeneratorActive")
	if typeof(panelValue) == "boolean" then
		return panelValue
	end

	-- Keep the status correct during the brief interval before VisualSystem updates the panel.
	local gameMap = workspace:FindFirstChild("GameMap")
	local marker = gameMap and gameMap:FindFirstChild("GeneratorMarker")
	local markerValue = marker and marker:GetAttribute("IsActive")
	if typeof(markerValue) == "boolean" then
		return markerValue
	end
	return nil
end

local function shieldState(value: number): (string, Color3)
	if generatorActive() == false then
		return "OFFLINE", COLORS.critical
	end

	local explicit = shield.Panel and (shield.Panel:GetAttribute("ShieldState") or shield.Panel:GetAttribute("State"))
	if typeof(explicit) == "string" and explicit ~= "" then
		local normalized = string.upper(explicit)
		if normalized == "OFFLINE" or normalized == "DOWN" then
			return normalized, COLORS.offline
		elseif normalized == "CRITICAL" then
			return normalized, COLORS.critical
		elseif normalized == "LOW POWER" then
			return normalized, COLORS.caution
		end
		return normalized, COLORS.shield
	end
	if value <= 0.001 then
		return "DOWN", COLORS.offline
	elseif value <= 0.10 then
		return "CRITICAL", COLORS.critical
	elseif value <= 0.25 then
		return "LOW POWER", COLORS.caution
	end
	return "ACTIVE", COLORS.shield
end

local function updateShield()
	if not shield.Panel or not shield.Fill then
		shieldChip.Visible = false
		return
	end

	shieldChip.Visible = true
	local value = shieldPercent()
	local state, stateColor = shieldState(value)
	local percentage = string.format("%d%%", math.floor(value * 100 + 0.5))

	shieldChip.Percent.Text = percentage
	shieldChip.Percent.TextColor3 = stateColor
	shieldChip.Status.Text = state
	shieldChip.Status.TextColor3 = stateColor
	shieldChip.StatusDot.BackgroundColor3 = stateColor
	shieldChip.Stroke.Color = stateColor

	if shield.PercentLabel and shield.PercentLabel:IsA("TextLabel") then
		shield.PercentLabel.Text = percentage
		shield.PercentLabel.TextColor3 = stateColor
	end
	if shield.StatusLabel and shield.StatusLabel:IsA("TextLabel") then
		shield.StatusLabel.Text = state
		shield.StatusLabel.TextColor3 = stateColor
	end
	if shield.IntegrityLabel and shield.IntegrityLabel:IsA("TextLabel") then
		shield.IntegrityLabel.Text = value <= 0.10 and "INTEGRITY CRITICAL"
			or value <= 0.25 and "INTEGRITY LOW"
			or "INTEGRITY NOMINAL"
		shield.IntegrityLabel.TextColor3 = stateColor
	end
end

local function layoutVital(compact: boolean, narrow: boolean)
	vitalStack.Size = compact and UDim2.fromOffset(244, 106) or UDim2.fromOffset(304, 132)
	vitalStack.Position = UDim2.fromOffset(compact and 12 or 18, narrow and 96 or (compact and 12 or 18))
	vitalStack.TitleBrace.Position = UDim2.fromOffset(compact and 8 or 10, compact and 5 or 8)
	vitalStack.TitleBrace.Size = UDim2.fromOffset(3, compact and 14 or 17)
	vitalStack.Title.Position = UDim2.fromOffset(compact and 16 or 20, compact and 3 or 6)
	vitalStack.Title.Size = UDim2.fromOffset(compact and 132 or 160, compact and 16 or 16)
	vitalStack.Title.TextSize = compact and 10 or 12
	vitalStack.SystemStatus.Position = UDim2.new(1, compact and -70 or -86, 0, compact and 3 or 6)
	vitalStack.SystemStatus.Size = UDim2.fromOffset(compact and 62 or 76, 16)
	vitalStack.SystemStatus.TextSize = compact and 8 or 9
	vitalStack.HeaderRule.Position = UDim2.fromOffset(compact and 8 or 10, compact and 22 or 28)
	vitalStack.HeaderRule.Size = UDim2.new(1, compact and -16 or -20, 0, 1)

	local rowY = compact and { 25, 52, 79 } or { 32, 65, 98 }
	for index, metric in ipairs(metrics) do
		local row = metric.row
		row.Position = UDim2.fromOffset(compact and 8 or 10, rowY[index])
		row.Size = UDim2.new(1, compact and -16 or -20, 0, compact and 24 or 28)
		row.AlertBar.Position = UDim2.fromOffset(0, compact and 4 or 5)
		row.AlertBar.Size = UDim2.fromOffset(2, compact and 16 or 18)
		row.Code.Position = UDim2.fromOffset(compact and 4 or 7, compact and 2 or 4)
		row.Code.Size = UDim2.fromOffset(compact and 22 or 24, 20)
		row.Code.TextSize = compact and 8 or 9
		row.MetricName.Position = UDim2.fromOffset(compact and 30 or 36, compact and 2 or 4)
		row.MetricName.Size = UDim2.fromOffset(compact and 45 or 58, 20)
		row.MetricName.TextSize = compact and 9 or 10
		row.SegmentTrack.Position = UDim2.fromOffset(compact and 77 or 98, compact and 8 or 9)
		row.SegmentTrack.Size = UDim2.fromOffset(compact and 107 or 137, compact and 8 or 10)
		row.Readout.Position = UDim2.new(1, compact and -42 or -45, 0, compact and 2 or 4)
		row.Readout.Size = UDim2.fromOffset(compact and 36 or 38, 20)
		row.Readout.TextSize = compact and 10 or 11
	end
end

local function layoutDay(compact: boolean)
	dayCounter.Size = compact and UDim2.fromOffset(184, 54) or UDim2.fromOffset(244, 72)
	dayCounter.Position = UDim2.new(0.5, 0, 0, compact and 8 or 8)
	dayCounter.TopKeyline.Size = UDim2.fromOffset(compact and 64 or 84, 2)
	dayCounter.Eyebrow.Position = UDim2.fromOffset(compact and 8 or 12, compact and 4 or 7)
	dayCounter.Eyebrow.Size = UDim2.fromOffset(compact and 84 or 112, compact and 12 or 15)
	dayCounter.Eyebrow.TextSize = compact and 8 or 10
	dayCounter.PhaseChip.Position = UDim2.new(1, compact and -58 or -74, 0, compact and 4 or 7)
	dayCounter.PhaseChip.Size = UDim2.fromOffset(compact and 50 or 62, compact and 12 or 15)
	dayCounter.PhaseChip.PhaseStatus.TextSize = compact and 7 or 8
	dayCounter.DayValue.Position = UDim2.fromOffset(compact and 8 or 12, compact and 16 or 22)
	dayCounter.DayValue.Size = UDim2.fromOffset(compact and 108 or 142, compact and 27 or 34)
	dayCounter.DayValue.TextSize = compact and 23 or 30
	dayCounter.TotalValue.Position = UDim2.fromOffset(compact and 119 or 158, compact and 23 or 31)
	dayCounter.TotalValue.Size = UDim2.fromOffset(compact and 56 or 70, compact and 16 or 20)
	dayCounter.TotalValue.TextSize = compact and 9 or 11
	dayCounter.CycleTrack.Position = UDim2.fromOffset(compact and 8 or 12, compact and 46 or 61)
	dayCounter.CycleTrack.Size = UDim2.new(1, compact and -16 or -24, 0, compact and 2 or 3)

	shieldChip.Position = UDim2.new(0.5, 0, 0, compact and 66 or 86)
	shieldChip.Size = compact and UDim2.fromOffset(154, 24) or UDim2.fromOffset(190, 28)
	shieldChip.StatusDot.Position = UDim2.fromOffset(compact and 7 or 9, compact and 8 or 10)
	shieldChip.StatusDot.Size = UDim2.fromOffset(compact and 6 or 7, compact and 6 or 7)
	shieldChip.Label.Position = UDim2.fromOffset(compact and 18 or 23, compact and 2 or 4)
	shieldChip.Label.Size = UDim2.fromOffset(compact and 44 or 54, 20)
	shieldChip.Label.TextSize = compact and 8 or 9
	shieldChip.Status.Position = UDim2.fromOffset(compact and 61 or 78, compact and 2 or 4)
	shieldChip.Status.Size = UDim2.fromOffset(compact and 57 or 67, 20)
	shieldChip.Status.TextSize = compact and 8 or 9
	shieldChip.Percent.Position = UDim2.new(1, compact and -35 or -42, 0, compact and 2 or 4)
	shieldChip.Percent.Size = UDim2.fromOffset(compact and 29 or 34, 20)
	shieldChip.Percent.TextSize = compact and 9 or 10

	dayTransition.Position = UDim2.new(0.5, 0, 0, compact and 96 or 122)
	dayTransition.Size = compact and UDim2.fromOffset(260, 76) or UDim2.fromOffset(360, 96)
	dayTransition.Kicker.Position = UDim2.fromOffset(12, compact and 8 or 14)
	dayTransition.Kicker.Size = UDim2.new(1, -24, 0, compact and 14 or 17)
	dayTransition.Kicker.TextSize = compact and 9 or 10
	dayTransition.Value.Position = UDim2.fromOffset(12, compact and 22 or 31)
	dayTransition.Value.Size = UDim2.new(1, -24, 0, compact and 31 or 40)
	dayTransition.Value.TextSize = compact and 22 or 28
	dayTransition.Phase.Position = UDim2.fromOffset(12, compact and 55 or 72)
	dayTransition.Phase.Size = UDim2.new(1, -24, 0, compact and 11 or 13)
	dayTransition.Phase.TextSize = compact and 8 or 9
end

local function layoutShield(compact: boolean)
	local panel = shield.Panel
	if not panel then
		return
	end

	if compact then
		-- Mobile controls occupy the lower-right and the hotbar occupies lower-center.
		-- Short phone screens need the panel tucked above Sprint/Jump; taller
		-- compact screens have enough room for a slightly lower placement.
		local viewportHeight = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 0
		local compactY = viewportHeight <= 400 and 48 or 88
		panel.AnchorPoint = Vector2.new(1, 0)
		panel.Position = UDim2.new(1, -4, 0, compactY)
	else
		panel.AnchorPoint = Vector2.new(0.5, 1)
		panel.Position = UDim2.new(0.5, 0, 1, -96)
	end
	panel.Size = compact and UDim2.fromOffset(250, 104) or UDim2.fromOffset(320, 128)

	local title = panel:FindFirstChild("MoonHUDV2_ShieldTitle")
	local accent = panel:FindFirstChild("MoonHUDV2_Accent")
	local rule = panel:FindFirstChild("MoonHUDV2_Rule")
	local charge = panel:FindFirstChild("MoonHUDV2_ChargeLabel")
	if title then
		title.Position = UDim2.fromOffset(compact and 9 or 12, compact and 4 or 7)
		title.Size = UDim2.fromOffset(compact and 122 or 150, compact and 15 or 18)
		title.TextSize = compact and 10 or 12
	end
	if accent then
		accent.Position = UDim2.fromOffset(0, compact and 7 or 10)
		accent.Size = UDim2.fromOffset(3, compact and 18 or 22)
	end
	if rule then
		rule.Position = UDim2.fromOffset(compact and 9 or 12, compact and 25 or 32)
		rule.Size = UDim2.new(1, compact and -18 or -24, 0, 1)
	end
	if charge then
		charge.Position = UDim2.fromOffset(compact and 9 or 12, compact and 29 or 37)
		charge.Size = UDim2.fromOffset(compact and 70 or 90, 15)
		charge.TextSize = compact and 9 or 10
	end
	if shield.LevelLabel then
		shield.LevelLabel.Position = UDim2.new(1, compact and -118 or -148, 0, compact and 4 or 7)
		shield.LevelLabel.Size = UDim2.fromOffset(compact and 109 or 136, compact and 15 or 18)
		shield.LevelLabel.TextSize = compact and 9 or 11
	end
	if shield.PercentLabel then
		shield.PercentLabel.Position = UDim2.new(1, compact and -58 or -72, 0, compact and 29 or 37)
		shield.PercentLabel.Size = UDim2.fromOffset(compact and 49 or 60, 15)
		shield.PercentLabel.TextSize = compact and 10 or 11
	end
	if shield.FuelBar then
		shield.FuelBar.Position = UDim2.fromOffset(compact and 9 or 12, compact and 45 or 56)
		shield.FuelBar.Size = UDim2.new(1, compact and -18 or -24, 0, compact and 11 or 14)
	end
	if shield.StatusLabel then
		shield.StatusLabel.Position = UDim2.fromOffset(compact and 9 or 12, compact and 61 or 78)
		shield.StatusLabel.Size = UDim2.fromOffset(compact and 98 or 126, compact and 14 or 16)
		shield.StatusLabel.TextSize = compact and 9 or 10
	end
	if shield.IntegrityLabel then
		shield.IntegrityLabel.Position = UDim2.new(1, compact and -118 or -145, 0, compact and 61 or 78)
		shield.IntegrityLabel.Size = UDim2.fromOffset(compact and 109 or 133, compact and 14 or 16)
		shield.IntegrityLabel.TextSize = compact and 8 or 9
	end
	if shield.ActionLabel then
		shield.ActionLabel.Position = UDim2.fromOffset(compact and 9 or 12, compact and 82 or 101)
		shield.ActionLabel.Size = UDim2.new(1, compact and -18 or -24, 0, compact and 15 or 17)
		shield.ActionLabel.TextSize = compact and 8 or 9
	end
end

local function updateLayout()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	if viewport == lastViewport then
		return
	end
	lastViewport = viewport

	local compact = viewport.X < 900 or viewport.Y < 520
	local narrow = compact and viewport.X <= 720
	layoutVital(compact, narrow)
	layoutDay(compact)
	layoutShield(compact)
end

local sampleClock = 0

-- Keep rendered frames allocation-free between bounded HUD samples. The authored
-- segments are cached above, so sampled updates never search the hierarchy.
RunService.RenderStepped:Connect(function(deltaTime: number)
	sampleClock += deltaTime
	if sampleClock < GameConfig.HUD.MOON_HUD_SAMPLE_INTERVAL_SECONDS then
		return
	end
	local elapsed = sampleClock
	sampleClock = 0

	if not refreshBindings() then
		return
	end
	parkLegacy()

	local response = 1 - math.exp(-GameConfig.HUD.MOON_HUD_RESPONSE_RATE * elapsed)
	local now = os.clock()
	for _, metric in ipairs(metrics) do
		metric.target = resolveMetric(metric)
		metric.display += (metric.target - metric.display) * response
		updateMetric(metric, now)
	end
	updateDay()
	updateShield()
	updateLayout()
end)

script.Destroying:Connect(restoreLegacy)
