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
local dayTransition = root:WaitForChild("DayTransition") :: any

-- Position and size are authored on the Studio instances. This controller only
-- renders live values so Play mode cannot overwrite the approved layout.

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

local SEGMENTS = 10
local currentGameHud: ScreenGui? = nil
local hungerWarning: TextLabel? = nil
local shield: any = {}

type Metric = {
	id: string,
	stem: string,
	row: any,
	color: Color3,
	cautionAt: number,
	criticalAt: number,
	target: number,
	display: number,
	segments: { any },
}

local function refreshBindings(): boolean
	local candidate = playerGui:FindFirstChild("GameHUD")
	if not candidate or not candidate:IsA("ScreenGui") then
		currentGameHud = nil
		hungerWarning = nil
		table.clear(shield)
		screen.Enabled = false
		return false
	end

	local panelBinding = shield.Panel
	if candidate ~= currentGameHud or (panelBinding ~= nil and panelBinding.Parent == nil) then
		currentGameHud = candidate
		local warning = candidate:FindFirstChild("HungerWarning")
		hungerWarning = if warning and warning:IsA("TextLabel") then warning else nil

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
		return false
	end
	return screen.Enabled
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
		return humanoidPercent() or metric.target
	end

	return playerAttributePercent(metric.stem) or metric.target
end

local function updateMetric(metric: Metric, now: number)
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
	local current = workspace:GetAttribute("CurrentDay")
	local day = if typeof(current) == "number" and current == current
		then math.clamp(math.floor(current), 1, GameConfig.RUN.TOTAL_DAYS_TO_WIN)
		else 1
	return day, GameConfig.RUN.TOTAL_DAYS_TO_WIN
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
	dayCounter.PhaseChip.PhaseStatus.Text = if dayTransition.Visible
		then "TRANSITION"
		else night and "NIGHT" or "DAYLIGHT"
	dayCounter.TopKeyline.BackgroundColor3 = phaseColor
	dayCounter.CycleTrack.Fill.BackgroundColor3 = phaseColor
	dayCounter.CycleTrack.Fill.Size = UDim2.fromScale(progress, 1)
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
		return
	end

	local value = shieldPercent()
	local state, stateColor = shieldState(value)
	local percentage = string.format("%d%%", math.floor(value * 100 + 0.5))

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

	local response = 1 - math.exp(-GameConfig.HUD.MOON_HUD_RESPONSE_RATE * elapsed)
	local now = os.clock()
	for _, metric in ipairs(metrics) do
		metric.target = resolveMetric(metric)
		metric.display += (metric.target - metric.display) * response
		updateMetric(metric, now)
	end
	updateDay()
	updateShield()
end)
