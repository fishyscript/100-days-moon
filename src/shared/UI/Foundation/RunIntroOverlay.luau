--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any
local ReactRoblox = require(Packages:WaitForChild("ReactRoblox")) :: any

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Caption = require(ReplicatedStorage.Shared.Modules.RunIntroCaption)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local RunIntroStore = require(script.Parent.RunIntroStore)

local e = React.createElement
local CONFIG = HUDConfig.RUN_INTRO
local TITLE = CONFIG.TITLE

local function noop() end

local function titleLabel(text: string, y: number, height: number, textSize: number): any
	return e("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Heavy),
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, height),
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = textSize,
	})
end

local function fitTitle(available: Vector2): number
	return math.min(
		available.X * TITLE.FIT_WIDTH_SCALE / TITLE.DESIGN_WIDTH,
		available.Y * TITLE.FIT_HEIGHT_SCALE / TITLE.DESIGN_HEIGHT
	)
end

local function RunIntroOverlay(props: { portalTarget: ScreenGui })
	local snapshot, setSnapshot = React.useState(RunIntroStore.GetSnapshot())

	React.useEffect(function()
		local unsubscribe = RunIntroStore.Subscribe(function(nextSnapshot: RunIntroStore.State)
			setSnapshot(nextSnapshot)
		end)
		setSnapshot(RunIntroStore.GetSnapshot())
		return unsubscribe
	end, {})

	React.useEffect(function()
		props.portalTarget.Enabled = snapshot.active
		return noop
	end, { props.portalTarget, snapshot.active })

	local titleRef = React.useRef(nil)
	local lineRef = React.useRef(nil)
	local captionRef = React.useRef(nil)
	local caption = React.useMemo(function()
		return Caption.Format(snapshot.caption, CONFIG.CAPTION_SPEAKER_COLORS)
	end, { snapshot.caption })

	-- Typewriter: start from what the controller says is already visible and type the rest. A
	-- layout effect runs inside the commit, so a new line never draws in full for a frame.
	React.useLayoutEffect(function()
		local label = captionRef.current :: TextLabel?
		if label == nil then
			return noop
		end
		if snapshot.captionTypeSeconds <= 0 or snapshot.captionVisibleFrom >= caption.totalGraphemes then
			label.MaxVisibleGraphemes = -1
			return noop
		end
		label.MaxVisibleGraphemes = snapshot.captionVisibleFrom
		local tween = TweenService:Create(
			label,
			TweenInfo.new(snapshot.captionTypeSeconds, Enum.EasingStyle.Linear),
			{ MaxVisibleGraphemes = caption.totalGraphemes }
		)
		-- A tick for each letter the tween reveals; the cue's minInterval thins them out.
		local typedThrough = snapshot.captionVisibleFrom
		local typing = label:GetPropertyChangedSignal("MaxVisibleGraphemes"):Connect(function()
			if label.MaxVisibleGraphemes > typedThrough then
				typedThrough = label.MaxVisibleGraphemes
				SoundCues.play(CONFIG.CAPTION_TYPE_CUE)
			end
		end)
		tween:Play()
		return function()
			typing:Disconnect()
			tween:Cancel()
		end
	end, { snapshot.caption, snapshot.captionVisibleFrom, snapshot.captionTypeSeconds } :: { any })
	local titleScale, setTitleScale = React.useState(1)

	React.useEffect(function()
		local screen = props.portalTarget
		local function refit()
			setTitleScale(fitTitle(screen.AbsoluteSize))
		end
		refit()
		local connection = screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
		return function()
			connection:Disconnect()
		end
	end, { props.portalTarget })

	React.useEffect(function()
		local group = titleRef.current :: CanvasGroup?
		if group == nil then
			return noop
		end
		local tween = TweenService:Create(
			group,
			TweenInfo.new(snapshot.titleSeconds, TITLE.FADE_EASING_STYLE, TITLE.FADE_EASING_DIRECTION),
			{ GroupTransparency = 1 - snapshot.titleAlpha }
		)
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { snapshot.titleAlpha, snapshot.titleSeconds })

	React.useEffect(function()
		local line = lineRef.current :: ImageLabel?
		if line == nil then
			return noop
		end
		local tween = TweenService:Create(
			line,
			TweenInfo.new(snapshot.lineSeconds, TITLE.LINE_EASING_STYLE, TITLE.LINE_EASING_DIRECTION),
			{ Size = UDim2.fromOffset(TITLE.LINE_WIDTH * snapshot.lineAlpha, TITLE.LINE_HEIGHT) }
		)
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { snapshot.lineAlpha, snapshot.lineSeconds })

	local font = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.SemiBold)
	local overlay = e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = snapshot.active,
	}, {
		Title = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ref = titleRef,
		}, {
			Content = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(0.5, TITLE.CENTER_Y_SCALE),
				Size = UDim2.fromOffset(TITLE.DESIGN_WIDTH, TITLE.DESIGN_HEIGHT),
			}, {
				Scale = e("UIScale", { Scale = titleScale }),
				Top = titleLabel(TITLE.TOP_TEXT, 0, TITLE.TOP_HEIGHT, TITLE.TOP_TEXT_SIZE),
				Bottom = titleLabel(TITLE.BOTTOM_TEXT, TITLE.BOTTOM_Y, TITLE.BOTTOM_HEIGHT, TITLE.BOTTOM_TEXT_SIZE),
				Line = e("ImageLabel", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					BackgroundTransparency = 1,
					Image = TITLE.LINE_IMAGE,
					Position = UDim2.new(0.5, 0, 0, TITLE.LINE_CENTER_Y),
					Size = UDim2.fromOffset(0, TITLE.LINE_HEIGHT),
					ref = lineRef,
				}),
			}),
		}),
		Caption = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			FontFace = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Bold),
			Position = UDim2.new(0.5, 0, 1, -CONFIG.CAPTION_BOTTOM_OFFSET),
			RichText = true,
			Size = UDim2.new(1, -CONFIG.CAPTION_SIDE_INSET * 2, CONFIG.CAPTION_HEIGHT_SCALE, 0),
			Text = caption.richText,
			TextColor3 = Color3.new(1, 1, 1),
			TextScaled = true,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Bottom,
			Visible = snapshot.caption ~= "",
			ref = captionRef,
		}, {
			Constraint = e("UITextSizeConstraint", {
				MaxTextSize = CONFIG.CAPTION_MAX_TEXT_SIZE,
				MinTextSize = CONFIG.CAPTION_MIN_TEXT_SIZE,
			}),
			Outline = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
				Color = Color3.new(0, 0, 0),
				Thickness = CONFIG.CAPTION_STROKE_THICKNESS,
				Transparency = CONFIG.CAPTION_STROKE_TRANSPARENCY,
			}),
			MaxWidth = e("UISizeConstraint", { MaxSize = Vector2.new(CONFIG.CAPTION_MAX_WIDTH, math.huge) }),
			Padding = e("UIPadding", {
				PaddingBottom = UDim.new(0, CONFIG.CAPTION_PADDING),
				PaddingLeft = UDim.new(0, CONFIG.CAPTION_PADDING),
				PaddingRight = UDim.new(0, CONFIG.CAPTION_PADDING),
				PaddingTop = UDim.new(0, CONFIG.CAPTION_PADDING),
			}),
		}),
		Skip = e("TextButton", {
			AnchorPoint = Vector2.new(1, 1),
			AutoButtonColor = true,
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = CONFIG.SKIP_BACKGROUND_TRANSPARENCY,
			BorderSizePixel = 0,
			FontFace = font,
			Position = UDim2.new(1, -CONFIG.SKIP_MARGIN, 1, -CONFIG.SKIP_MARGIN),
			Size = UDim2.fromOffset(CONFIG.SKIP_WIDTH, CONFIG.SKIP_HEIGHT),
			Text = snapshot.skipLabel,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = CONFIG.SKIP_TEXT_SIZE,
			TextWrapped = true,
			Visible = snapshot.skipVisible,
			[React.Event.Activated] = function()
				RunIntroStore.PressSkip()
			end,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, CONFIG.CAPTION_CORNER_RADIUS) }),
		}),
	})

	return ReactRoblox.createPortal(overlay, props.portalTarget)
end

return RunIntroOverlay
