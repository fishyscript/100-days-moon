--!strict

-- The tutorial's edge chevron (AdaptiveGuidance's Chevron) built from plain instances, for UI
-- outside the Foundation React tree. Both read FOUNDATION.TUTORIAL.HINTS.EDGE_CHEVRON_STYLE, so
-- they look the same: two rounded white arms with an offset soft shadow and an optional dot at
-- the tail, drawn pointing right. Rotate `arrow` to aim it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local HINTS = GameConfig.FOUNDATION.TUTORIAL.HINTS
local STYLE = HINTS.EDGE_CHEVRON_STYLE
local BASE_SIZE: number = HINTS.EDGE_CHEVRON_SIZE_PIXELS

export type Options = {
	name: string,
	-- Drawn size in pixels; the art is authored at EDGE_CHEVRON_SIZE_PIXELS.
	size: number?,
	-- Omit for a chevron without the tail dot.
	dotColor: Color3?,
	zIndex: number?,
}

export type Chevron = {
	root: Frame,
	-- Rotation 0 points right.
	arrow: Frame,
	nudge: Frame,
	scale: UIScale,
	arms: { Frame },
	shadows: { Frame },
	dot: ImageLabel?,
	nudgeTween: Tween?,
}

local GuidanceChevron = {}

local function makeArm(
	parent: Frame,
	name: string,
	rotation: number,
	color: Color3,
	transparency: number,
	offset: Vector2,
	zIndex: number
): Frame
	-- Each arm's center sits half an arm back from the shared tip.
	local radians = math.rad(rotation)
	local direction = Vector2.new(math.cos(radians), math.sin(radians))
	local center = STYLE.TIP_PIXELS - direction * (STYLE.ARM_LENGTH_PIXELS - STYLE.ARM_THICKNESS_PIXELS) * 0.5 + offset
	local arm = Instance.new("Frame")
	arm.Name = name
	arm.AnchorPoint = Vector2.new(0.5, 0.5)
	arm.BackgroundColor3 = color
	arm.BackgroundTransparency = transparency
	arm.BorderSizePixel = 0
	arm.Position = UDim2.fromOffset(center.X, center.Y)
	arm.Rotation = rotation
	arm.Size = UDim2.fromOffset(STYLE.ARM_LENGTH_PIXELS, STYLE.ARM_THICKNESS_PIXELS)
	arm.ZIndex = zIndex
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = arm
	arm.Parent = parent
	return arm
end

local function blankFrame(name: string, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = zIndex
	return frame
end

function GuidanceChevron.new(options: Options): Chevron
	local zIndex = options.zIndex or 1
	local root = blankFrame(options.name, zIndex)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Size = UDim2.fromOffset(BASE_SIZE, BASE_SIZE)
	root.Active = false
	root.Interactable = false
	root.Selectable = false
	local scale = Instance.new("UIScale")
	scale.Scale = (options.size or BASE_SIZE) / BASE_SIZE
	scale.Parent = root
	local arrow = blankFrame("Arrow", zIndex)
	arrow.Parent = root
	local nudge = blankFrame("Nudge", zIndex)
	nudge.Parent = arrow

	local angle = STYLE.ARM_ANGLE_DEGREES
	local shadows = {
		makeArm(
			nudge,
			"ShadowUpper",
			angle,
			STYLE.SHADOW_COLOR,
			STYLE.SHADOW_TRANSPARENCY,
			STYLE.SHADOW_OFFSET_PIXELS,
			zIndex
		),
		makeArm(
			nudge,
			"ShadowLower",
			-angle,
			STYLE.SHADOW_COLOR,
			STYLE.SHADOW_TRANSPARENCY,
			STYLE.SHADOW_OFFSET_PIXELS,
			zIndex
		),
	}
	local arms = {
		makeArm(nudge, "Upper", angle, STYLE.COLOR, 0, Vector2.zero, zIndex + 1),
		makeArm(nudge, "Lower", -angle, STYLE.COLOR, 0, Vector2.zero, zIndex + 1),
	}
	local dot: ImageLabel? = nil
	local dotColor = options.dotColor
	if dotColor then
		local image = Instance.new("ImageLabel")
		image.Name = "Dot"
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.BackgroundTransparency = 1
		image.Image = STYLE.DOT_IMAGE
		image.ImageColor3 = dotColor
		image.Position = UDim2.fromOffset(STYLE.DOT_CENTER_PIXELS.X, STYLE.DOT_CENTER_PIXELS.Y)
		image.ScaleType = Enum.ScaleType.Fit
		image.Size = UDim2.fromOffset(STYLE.DOT_PIXELS, STYLE.DOT_PIXELS)
		image.ZIndex = zIndex + 1
		image.Parent = nudge
		dot = image
	end
	return {
		root = root,
		arrow = arrow,
		nudge = nudge,
		scale = scale,
		arms = arms,
		shadows = shadows,
		dot = dot,
		nudgeTween = nil,
	}
end

function GuidanceChevron.SetSize(chevron: Chevron, pixels: number): ()
	local scale = pixels / BASE_SIZE
	if chevron.scale.Scale ~= scale then
		chevron.scale.Scale = scale
	end
end

-- The tutorial's nudge toward the target: a looping engine tween, so no per-frame work.
function GuidanceChevron.SetNudging(chevron: Chevron, enabled: boolean): ()
	if enabled == (chevron.nudgeTween ~= nil) then
		return
	end
	local tween = chevron.nudgeTween
	if tween then
		tween:Cancel()
		chevron.nudgeTween = nil
		chevron.nudge.Position = UDim2.fromOffset(0, 0)
		return
	end
	chevron.nudge.Position = UDim2.fromOffset(0, 0)
	local nudgeTween = TweenService:Create(
		chevron.nudge,
		TweenInfo.new(STYLE.NUDGE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Position = UDim2.fromOffset(STYLE.NUDGE_PIXELS, 0) }
	)
	nudgeTween:Play()
	chevron.nudgeTween = nudgeTween
end

-- 0 draws the chevron as authored; 1 hides it. The shadow fades with the arms.
function GuidanceChevron.SetTransparency(chevron: Chevron, transparency: number): ()
	local alpha = math.clamp(transparency, 0, 1)
	for _, arm in chevron.arms do
		arm.BackgroundTransparency = alpha
	end
	local shadowAlpha = 1 - (1 - STYLE.SHADOW_TRANSPARENCY) * (1 - alpha)
	for _, shadow in chevron.shadows do
		shadow.BackgroundTransparency = shadowAlpha
	end
	local dot = chevron.dot
	if dot then
		dot.ImageTransparency = alpha
	end
end

export type ShadowText = { label: TextLabel, shadow: TextLabel }

-- White HUD text with the chevron's offset soft shadow behind it, for labels beside chevrons.
function GuidanceChevron.NewText(
	name: string,
	parent: GuiObject,
	font: Font,
	textSize: number,
	position: UDim2,
	size: UDim2,
	zIndex: number
): ShadowText
	local function make(labelName: string, color: Color3, transparency: number, offset: Vector2, z: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = labelName
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.FontFace = font
		label.Position = position + UDim2.fromOffset(offset.X, offset.Y)
		label.Size = size
		label.Text = ""
		label.TextColor3 = color
		label.TextSize = textSize
		label.TextTransparency = transparency
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.ZIndex = z
		label.Parent = parent
		return label
	end
	return {
		shadow = make(
			name .. "Shadow",
			STYLE.SHADOW_COLOR,
			STYLE.SHADOW_TRANSPARENCY,
			STYLE.SHADOW_OFFSET_PIXELS,
			zIndex
		),
		label = make(name, STYLE.COLOR, 0, Vector2.zero, zIndex + 1),
	}
end

function GuidanceChevron.SetText(text: ShadowText, value: string): ()
	if text.label.Text ~= value then
		text.label.Text = value
		text.shadow.Text = value
	end
end

function GuidanceChevron.SetTextAlignment(text: ShadowText, alignment: Enum.TextXAlignment): ()
	if text.label.TextXAlignment ~= alignment then
		text.label.TextXAlignment = alignment
		text.shadow.TextXAlignment = alignment
	end
end

-- 0 draws the text as authored; 1 hides it. The shadow fades with it.
function GuidanceChevron.SetTextTransparency(text: ShadowText, transparency: number): ()
	local alpha = math.clamp(transparency, 0, 1)
	text.label.TextTransparency = alpha
	text.shadow.TextTransparency = 1 - (1 - STYLE.SHADOW_TRANSPARENCY) * (1 - alpha)
end

function GuidanceChevron.Destroy(chevron: Chevron): ()
	GuidanceChevron.SetNudging(chevron, false)
	chevron.root:Destroy()
end

return table.freeze(GuidanceChevron)
