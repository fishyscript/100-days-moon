--!strict

-- The name-over-health-bar BillboardGui shared by enemies and ore nodes. Sizes come from
-- GameConfig.ENEMIES.HEALTH_BAR and colors from the artist's generator panel style, so both
-- bars look the same. Display only: callers own visibility rules and health sources.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local EnemyHealthBarRules = require(ReplicatedStorage.Shared.Modules.EnemyHealthBarRules)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

local CONFIG = GameConfig.ENEMIES.HEALTH_BAR
local STYLE = GameConfig.HUD.GENERATOR_BILLBOARD.STYLE
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE

local BAR_SIZE: Vector2 = CONFIG.BAR_SIZE_PIXELS
local LABEL_SIZE: Vector2 = CONFIG.LABEL_SIZE_PIXELS
local SHOW_LABEL = CONFIG.SHOW_LABEL == true
-- Layout in unscaled pixels: the name over the bar, both centred. Children use scale
-- positions, so only the BillboardGui size and corner radii change with the phone scale.
local WIDTH = if SHOW_LABEL then math.max(BAR_SIZE.X, LABEL_SIZE.X) else BAR_SIZE.X
local LABEL_BLOCK = if SHOW_LABEL then LABEL_SIZE.Y + CONFIG.LABEL_GAP_PIXELS else 0
local HEIGHT = LABEL_BLOCK + BAR_SIZE.Y

local FILL_TWEEN = TweenInfo.new(CONFIG.FILL_TWEEN_SECONDS, CONFIG.EASING_STYLE, CONFIG.EASING_DIRECTION)
local CHIP_TWEEN = TweenInfo.new(CONFIG.CHIP_TWEEN_SECONDS, CONFIG.EASING_STYLE, CONFIG.EASING_DIRECTION)
local FADE_TWEEN = TweenInfo.new(CONFIG.FADE_SECONDS, CONFIG.EASING_STYLE, CONFIG.EASING_DIRECTION)

export type Bar = {
	gui: BillboardGui,
	label: TextLabel?,
	plate: Frame,
	track: Frame,
	fill: Frame,
	chip: Frame,
	corners: { UICorner },
	opacity: NumberValue,
	ratio: number,
	shown: boolean,
	destroyed: boolean,
	fadeTween: Tween?,
	fillTween: Tween?,
	chipTween: Tween?,
	chipJob: thread?,
	opacityConnection: RBXScriptConnection?,
}

local localPlayer = Players.LocalPlayer
local WorldHealthBar = {}

local function isReduced(): boolean
	return localPlayer:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
end

local function newFrame(name: string, parent: Instance, color: Color3, position: UDim2, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 1
	frame.Position = position
	frame.Size = size
	frame.Parent = parent
	return frame
end

local function addCorner(corners: { UICorner }, parent: Instance): ()
	local corner = Instance.new("UICorner")
	corner.Parent = parent
	table.insert(corners, corner)
end

local function applyOpacity(bar: Bar): ()
	local opacity = bar.opacity.Value
	bar.plate.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(STYLE.BACKING_TRANSPARENCY, opacity)
	bar.track.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(STYLE.TRACK_TRANSPARENCY, opacity)
	bar.fill.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.FILL_TRANSPARENCY, opacity)
	bar.chip.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.CHIP_TRANSPARENCY, opacity)
	local label = bar.label
	if label then
		label.TextTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.LABEL_TRANSPARENCY, opacity)
		label.TextStrokeTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.LABEL_STROKE_TRANSPARENCY, opacity)
	end
end

-- Builds a hidden bar; the caller parents `gui` and sets its Adornee and offset.
-- `maxDistance` is the engine cull backstop, a little past the caller's own fade distance.
function WorldHealthBar.new(name: string, labelText: string, scale: number, maxDistance: number): Bar
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Active = false
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = maxDistance
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- Lift by half the size, so the bar's bottom edge sits at the offset point.
	gui.SizeOffset = Vector2.new(0, 0.5)

	local corners: { UICorner } = {}
	local label: TextLabel? = nil
	if SHOW_LABEL then
		local text = Instance.new("TextLabel")
		text.Name = "NameLabel"
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromScale((WIDTH - LABEL_SIZE.X) / 2 / WIDTH, 0)
		text.Size = UDim2.fromScale(LABEL_SIZE.X / WIDTH, LABEL_SIZE.Y / HEIGHT)
		text.FontFace = Font.new(STYLE.FONT, STYLE.HEAVY_WEIGHT)
		text.TextColor3 = STYLE.TEXT_COLOR
		text.TextStrokeColor3 = CONFIG.LABEL_STROKE_COLOR
		text.TextScaled = true
		text.TextTransparency = 1
		text.TextStrokeTransparency = 1
		text.Text = labelText
		text.Parent = gui
		label = text
	end
	local plate = newFrame(
		"Plate",
		gui,
		STYLE.BACKING_COLOR,
		UDim2.fromScale((WIDTH - BAR_SIZE.X) / 2 / WIDTH, LABEL_BLOCK / HEIGHT),
		UDim2.fromScale(BAR_SIZE.X / WIDTH, BAR_SIZE.Y / HEIGHT)
	)
	addCorner(corners, plate)
	local padX = CONFIG.PLATE_PADDING_PIXELS / BAR_SIZE.X
	local padY = CONFIG.PLATE_PADDING_PIXELS / BAR_SIZE.Y
	local track =
		newFrame("Track", plate, STYLE.White, UDim2.fromScale(padX, padY), UDim2.fromScale(1 - padX * 2, 1 - padY * 2))
	addCorner(corners, track)
	local chip = newFrame("Chip", track, CONFIG.CHIP_COLOR, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	addCorner(corners, chip)
	local fill = newFrame("Fill", track, STYLE.Red, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	fill.ZIndex = chip.ZIndex + 1
	addCorner(corners, fill)

	local opacity = Instance.new("NumberValue")
	opacity.Value = 0

	local bar: Bar = {
		gui = gui,
		label = label,
		plate = plate,
		track = track,
		fill = fill,
		chip = chip,
		corners = corners,
		opacity = opacity,
		ratio = 1,
		shown = false,
		destroyed = false,
		fadeTween = nil,
		fillTween = nil,
		chipTween = nil,
		chipJob = nil,
		opacityConnection = nil,
	}
	bar.opacityConnection = opacity:GetPropertyChangedSignal("Value"):Connect(function(): ()
		applyOpacity(bar)
	end)
	WorldHealthBar.SetScale(bar, scale)
	applyOpacity(bar)
	return bar
end

function WorldHealthBar.SetScale(bar: Bar, scale: number): ()
	bar.gui.Size = UDim2.fromOffset(WIDTH * scale, HEIGHT * scale)
	for _, corner in bar.corners do
		corner.CornerRadius = UDim.new(0, CONFIG.CORNER_PIXELS * scale)
	end
end

function WorldHealthBar.SetLabel(bar: Bar, text: string): ()
	local label = bar.label
	if label and label.Text ~= text then
		label.Text = text
	end
end

function WorldHealthBar.CancelMotion(bar: Bar): ()
	if bar.fillTween then
		bar.fillTween:Cancel()
		bar.fillTween = nil
	end
	if bar.chipTween then
		bar.chipTween:Cancel()
		bar.chipTween = nil
	end
	if bar.chipJob then
		task.cancel(bar.chipJob)
		bar.chipJob = nil
	end
end

-- Fades in or out through the bar's own opacity; never writes BillboardGui.Enabled, which
-- CinematicVisibilityLease owns during cinematics.
function WorldHealthBar.SetShown(bar: Bar, shown: boolean, instant: boolean?): ()
	bar.shown = shown
	if bar.fadeTween then
		bar.fadeTween:Cancel()
		bar.fadeTween = nil
	end
	local target = if shown then 1 else 0
	if instant or isReduced() then
		bar.opacity.Value = target
		return
	end
	local tween = TweenService:Create(bar.opacity, FADE_TWEEN, { Value = target })
	bar.fadeTween = tween
	tween:Play()
end

-- Moves the fill to `ratio`. A drop tweens the fill while the white chip keeps showing the
-- health just lost, then catches up after a beat; a rise, a snap or reduced motion jumps.
function WorldHealthBar.SetRatio(bar: Bar, ratio: number, snap: boolean): ()
	local previous = bar.ratio
	bar.ratio = ratio
	WorldHealthBar.CancelMotion(bar)
	if snap or ratio >= previous or isReduced() then
		bar.fill.Size = UDim2.fromScale(ratio, 1)
		bar.chip.Size = UDim2.fromScale(ratio, 1)
		return
	end
	local fillTween = TweenService:Create(bar.fill, FILL_TWEEN, { Size = UDim2.fromScale(ratio, 1) })
	bar.fillTween = fillTween
	fillTween:Play()
	bar.chipJob = task.delay(CONFIG.CHIP_DELAY_SECONDS, function(): ()
		bar.chipJob = nil
		if bar.destroyed then
			return
		end
		local chipTween = TweenService:Create(bar.chip, CHIP_TWEEN, { Size = UDim2.fromScale(bar.ratio, 1) })
		bar.chipTween = chipTween
		chipTween:Play()
	end)
end

function WorldHealthBar.Destroy(bar: Bar): ()
	bar.destroyed = true
	WorldHealthBar.CancelMotion(bar)
	if bar.fadeTween then
		bar.fadeTween:Cancel()
		bar.fadeTween = nil
	end
	local connection = bar.opacityConnection
	if connection then
		connection:Disconnect()
		bar.opacityConnection = nil
	end
	bar.gui:Destroy()
	bar.opacity:Destroy()
end

return table.freeze(WorldHealthBar)
