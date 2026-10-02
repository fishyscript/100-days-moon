--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Theme = require(script.Parent.Theme)
local Moon = require(ReplicatedStorage.Shared.Config.MoonUIConfig)

local e = React.createElement
local Colors = Theme.Colors
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local TEXT_LIMITS = GameConfig.FOUNDATION.HUD.TEXT_LIMITS

local function noop() end

local function textConstraint(minTextSize: number, maxTextSize: number)
	return e("UITextSizeConstraint", {
		MaxTextSize = math.max(minTextSize, maxTextSize),
		MinTextSize = minTextSize,
	})
end

local function cancelTween(tween: Tween?)
	if tween ~= nil then
		tween:Cancel()
	end
end

local function offsetPosition(position: UDim2, offset: Vector2): UDim2
	return UDim2.new(position.X.Scale, position.X.Offset + offset.X, position.Y.Scale, position.Y.Offset + offset.Y)
end

local function resolveAssetId(assetId: string): string
	if assetId == "" or string.find(assetId, "rbxassetid://", 1, true) ~= nil then
		return assetId
	end
	return if tonumber(assetId) ~= nil then `rbxassetid://{assetId}` else assetId
end

local function useImageLoaded(assetId: string): (any, boolean)
	local imageRef = React.useRef(nil)
	local loaded, setLoaded = React.useState(false)
	React.useEffect(function()
		setLoaded(false)
		local image = imageRef.current :: ImageLabel?
		if image == nil or assetId == "" then
			return noop
		end
		if image.IsLoaded then
			setLoaded(true)
			return noop
		end
		local connection = image:GetPropertyChangedSignal("IsLoaded"):Connect(function()
			if image.IsLoaded then
				setLoaded(true)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { assetId })
	return imageRef, loaded
end

local function Panel(props: any)
	local children = props.children or {}
	local panelChildren: { [string]: any } = {
		DesktopContentScale = if props.scale ~= nil and props.scale ~= 1
			then e("UIScale", { Scale = props.scale })
			else nil,
		Corner = e("UICorner", { CornerRadius = Theme.CornerRadius }),
		Stroke = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Colors.Accent,
			Thickness = if props.emphasized then 1.4 else 1,
			Transparency = if props.emphasized then 0.12 else Theme.BorderTransparency,
		}),
		Gradient = e("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Colors.BackgroundSecondary),
				ColorSequenceKeypoint.new(1, Colors.Background),
			}),
			Rotation = 100,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.02),
				NumberSequenceKeypoint.new(1, 0.16),
			}),
		}),
		TopRule = e("Frame", {
			BackgroundColor3 = Colors.Accent,
			BackgroundTransparency = 0.12,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(0, 38, 0, 1),
			ZIndex = (props.zIndex or 10) + 1,
		}),
		BottomRule = e("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			BackgroundColor3 = Colors.Accent,
			BackgroundTransparency = 0.58,
			BorderSizePixel = 0,
			Position = UDim2.new(1, -10, 1, 0),
			Size = UDim2.new(0, 24, 0, 1),
			ZIndex = (props.zIndex or 10) + 1,
		}),
		AssetFrame = if Theme.Assets.PANEL_FRAME ~= ""
			then e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = resolveAssetId(Theme.Assets.PANEL_FRAME),
				ImageColor3 = Colors.Accent,
				ImageTransparency = 0.12,
				ScaleType = Enum.ScaleType.Slice,
				Size = UDim2.fromScale(1, 1),
				SliceCenter = Rect.new(96, 96, 928, 928),
				SliceScale = 0.18,
				ZIndex = props.zIndex or 10,
			})
			else nil,
		Noise = if Theme.Assets.TELEMETRY_NOISE ~= ""
			then e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = resolveAssetId(Theme.Assets.TELEMETRY_NOISE),
				ImageColor3 = Colors.PrimaryText,
				ImageTransparency = 0.96,
				ScaleType = Enum.ScaleType.Tile,
				Size = UDim2.fromScale(1, 1),
				TileSize = UDim2.fromOffset(128, 128),
				ZIndex = props.zIndex or 10,
			})
			else nil,
	}
	if props.lunar then
		panelChildren = {
			DesktopContentScale = if props.scale ~= nil and props.scale ~= 1
				then e("UIScale", { Scale = props.scale })
				else nil,
			Chrome = e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = if props.tone == "critical"
					then Moon.ASSETS.PanelCritical
					elseif props.tone == "warning" then Moon.ASSETS.PanelWarning
					else Moon.ASSETS.Panel,
				ScaleType = Enum.ScaleType.Slice,
				SliceCenter = Moon.SLICE_CENTER,
				SliceScale = Moon.SLICE_SCALE,
				Size = UDim2.fromScale(1, 1),
				ZIndex = props.zIndex or 10,
			}),
		}
	end
	for key, child in children do
		panelChildren[key] = child
	end

	return e("Frame", {
		Name = props.name,
		AnchorPoint = props.anchorPoint,
		BackgroundColor3 = if props.lunar then Moon.NAVY else Colors.Background,
		BackgroundTransparency = if props.lunar then 0.08 else props.backgroundTransparency or Theme.PanelTransparency,
		BorderSizePixel = 0,
		ClipsDescendants = props.clipsDescendants == true,
		LayoutOrder = props.layoutOrder,
		Position = props.position,
		Size = props.size,
		Visible = props.visible ~= false,
		ZIndex = props.zIndex or 10,
		ref = props.ref,
	}, panelChildren)
end

local function MotionPanel(props: any)
	local panelRef = React.useRef(nil)
	local openingRef = React.useRef(props.visible == true and props.reducedMotion ~= true)
	local rendered, setRendered = React.useState(props.visible == true)
	local openPosition = props.position or UDim2.fromOffset(0, 0)
	local motionOffset = props.motionOffset or Vector2.new(0, TUTORIAL.PANEL_ENTRY_OFFSET_PIXELS)
	local closedPosition = props.closedPosition or offsetPosition(openPosition, motionOffset)

	React.useEffect(function()
		local visible = props.visible == true
		if visible and not rendered then
			openingRef.current = props.reducedMotion ~= true
			setRendered(true)
			return noop
		end

		local panel = panelRef.current :: CanvasGroup?
		if panel == nil or not rendered then
			return noop
		end

		if props.reducedMotion then
			openingRef.current = false
			panel.GroupTransparency = if visible then 0 else 1
			panel.Position = openPosition
			if not visible then
				setRendered(false)
			end
			return noop
		end

		panel.Visible = true
		if visible and openingRef.current then
			panel.GroupTransparency = 1
			panel.Position = closedPosition
		end
		openingRef.current = false

		local tween = TweenService:Create(
			panel,
			TweenInfo.new(
				if visible then TUTORIAL.PANEL_ENTRY_SECONDS else TUTORIAL.PANEL_EXIT_SECONDS,
				if visible then Enum.EasingStyle.Quint else Enum.EasingStyle.Quad,
				if visible then Enum.EasingDirection.Out else Enum.EasingDirection.In
			),
			{
				GroupTransparency = if visible then 0 else 1,
				Position = if visible then openPosition else closedPosition,
			}
		)
		local completedConnection: RBXScriptConnection? = nil
		if not visible then
			completedConnection = tween.Completed:Connect(function(playbackState: Enum.PlaybackState)
				if playbackState == Enum.PlaybackState.Completed then
					setRendered(false)
				end
			end)
		end
		tween:Play()
		return function()
			if completedConnection ~= nil then
				completedConnection:Disconnect()
			end
			tween:Cancel()
		end
	end, {
		props.visible,
		props.reducedMotion,
		rendered,
		openPosition,
		closedPosition,
	})

	if not rendered then
		return nil
	end

	local startsClosed = openingRef.current and props.reducedMotion ~= true
	return e("CanvasGroup", {
		AnchorPoint = props.anchorPoint,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		GroupTransparency = if startsClosed then 1 else 0,
		Interactable = props.visible == true,
		LayoutOrder = props.layoutOrder,
		Name = props.name,
		Position = if startsClosed then closedPosition else openPosition,
		Size = props.size,
		Visible = true,
		ZIndex = props.zIndex or 10,
		ref = panelRef,
	}, {
		DesktopContentScale = if props.scale ~= nil and props.scale ~= 1
			then e("UIScale", { Scale = props.scale })
			else nil,
		Panel = e(Panel, {
			lunar = props.lunar,
			tone = props.tone,
			backgroundTransparency = props.backgroundTransparency,
			children = props.children,
			clipsDescendants = props.clipsDescendants,
			emphasized = props.emphasized,
			position = UDim2.fromOffset(0, 0),
			size = UDim2.fromScale(1, 1),
			visible = true,
			zIndex = props.zIndex,
		}),
	})
end

local function SectionLabel(props: any)
	local textSize = props.textSize or 12
	return e("TextLabel", {
		BackgroundTransparency = 1,
		Font = Theme.FontBold,
		LayoutOrder = props.layoutOrder,
		Position = props.position,
		Size = props.size or UDim2.new(1, 0, 0, 18),
		Text = props.text,
		TextColor3 = props.color or Colors.Accent,
		TextScaled = true,
		TextSize = textSize,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = props.textWrapped == true,
		TextXAlignment = props.textXAlignment or Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = props.zIndex or 20,
	}, {
		TextConstraint = textConstraint(
			props.textMinSize or TEXT_LIMITS.METADATA_MIN_SIZE,
			props.textMaxSize or textSize
		),
	})
end

local function AccentButton(props: any)
	local enabled = props.enabled ~= false
	local accent = props.warning and Colors.Warning or (props.color or Colors.Accent)
	local textSize = props.textSize or 12
	local textColor = if enabled
		then (props.textColor or (if props.filled then Colors.Background else accent))
		else Colors.DimText
	local layeredText = props.layeredText == true
	return e("TextButton", {
		Active = enabled,
		AutoButtonColor = false,
		BackgroundColor3 = if props.filled then accent else Colors.BackgroundSecondary,
		BackgroundTransparency = if props.filled then 0.08 else 0.12,
		BorderSizePixel = 0,
		Font = Theme.FontBold,
		LayoutOrder = props.layoutOrder,
		Position = props.position,
		Selectable = enabled,
		Size = props.size,
		Text = props.text,
		TextColor3 = textColor,
		TextScaled = true,
		TextSize = textSize,
		TextTransparency = if layeredText then 1 else 0,
		TextWrapped = props.textWrapped == true,
		ZIndex = props.zIndex or 30,
		ref = props.ref,
		[React.Event.Activated] = function()
			if enabled and props.onActivated ~= nil then
				props.onActivated()
			end
		end,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
		Stroke = e("UIStroke", {
			Color = accent,
			Thickness = 1,
			Transparency = if enabled then 0.22 else 0.75,
		}),
		Sheen = e("UIGradient", {
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 184, 194)),
			Rotation = 90,
			Transparency = NumberSequence.new(0.85, 1),
		}),
		ForegroundText = if layeredText
			then e("TextLabel", {
				Active = false,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Font = Theme.FontBold,
				Selectable = false,
				Size = UDim2.fromScale(1, 1),
				Text = props.text,
				TextColor3 = textColor,
				TextScaled = true,
				TextSize = textSize,
				TextWrapped = props.textWrapped == true,
				ZIndex = (props.zIndex or 30) + 1,
			}, {
				TextConstraint = textConstraint(
					props.textMinSize or TEXT_LIMITS.ACTION_MIN_SIZE,
					props.textMaxSize or textSize
				),
			})
			else nil,
		TextConstraint = textConstraint(
			props.textMinSize or TEXT_LIMITS.ACTION_MIN_SIZE,
			props.textMaxSize or textSize
		),
	})
end

local function ProgressRail(props: any)
	local progress = math.clamp(props.progress or 0, 0, 1)
	return e("Frame", {
		BackgroundColor3 = Colors.DimText,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		Position = props.position,
		Size = props.size or UDim2.new(1, 0, 0, 3),
		ZIndex = props.zIndex or 20,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Fill = e("Frame", {
			BackgroundColor3 = props.color or Colors.Accent,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(progress, 1),
			ZIndex = (props.zIndex or 20) + 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Glow = e("UIStroke", {
				Color = props.color or Colors.Accent,
				Thickness = 1,
				Transparency = 0.55,
			}),
		}),
	})
end

local function TelemetryIcon(props: any)
	local accent = props.color or Colors.Accent
	local shouldScaleText = props.textScaled ~= false
	local imageId = if props.emblem
		then Theme.Assets.MISSION_CONTROL_EMBLEM
		else if props.atlasIndex ~= nil then Theme.Assets.ICONS_ATLAS else ""
	local imageRef, imageLoaded = useImageLoaded(imageId)
	local atlasIndex = if type(props.atlasIndex) == "number" then math.clamp(math.floor(props.atlasIndex), 1, 16) else 1
	return e("Frame", {
		AnchorPoint = props.anchorPoint,
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		Position = props.position,
		Size = props.size or UDim2.fromOffset(28, 28),
		ZIndex = props.zIndex or 30,
	}, {
		Aspect = e("UIAspectRatioConstraint", { AspectRatio = 1 }),
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Stroke = e("UIStroke", { Color = accent, Thickness = 1, Transparency = 0.2 }),
		Asset = if imageId ~= ""
			then e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = resolveAssetId(imageId),
				ImageColor3 = accent,
				ImageRectOffset = if props.atlasIndex ~= nil
					then Vector2.new(((atlasIndex - 1) % 4) * 128, math.floor((atlasIndex - 1) / 4) * 128)
					else Vector2.zero,
				ImageRectSize = if props.atlasIndex ~= nil then Vector2.new(128, 128) else Vector2.zero,
				Position = UDim2.fromScale(0.13, 0.13),
				Size = UDim2.fromScale(0.74, 0.74),
				ZIndex = (props.zIndex or 30) + 1,
				ref = imageRef,
			})
			else nil,
		Text = if imageId == "" or not imageLoaded
			then e("TextLabel", {
				BackgroundTransparency = 1,
				Font = Theme.FontBold,
				Size = UDim2.fromScale(1, 1),
				Text = props.text or "MC",
				TextColor3 = accent,
				TextScaled = shouldScaleText,
				TextSize = props.textSize or 10,
				ZIndex = (props.zIndex or 30) + 1,
			}, {
				TextConstraint = if shouldScaleText
					then e("UITextSizeConstraint", {
						MaxTextSize = props.textMaxSize or props.textSize or 10,
						MinTextSize = props.textMinSize or 7,
					})
					else nil,
			})
			else nil,
		Dish = if props.emblem and not imageLoaded
			then e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = accent,
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0.5, 0.7),
				Rotation = -30,
				Size = UDim2.fromScale(0.42, 0.05),
				ZIndex = (props.zIndex or 30) + 2,
			})
			else nil,
	})
end

local function Toggle(props: any)
	local hasIcon = props.iconIndex ~= nil
	return e("TextButton", {
		Active = true,
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		Size = props.size or UDim2.new(1, 0, 0, 44),
		Text = "",
		ZIndex = props.zIndex or 30,
		[React.Event.Activated] = props.onActivated,
	}, {
		Icon = if hasIcon
			then e(TelemetryIcon, {
				atlasIndex = props.iconIndex,
				position = UDim2.fromOffset(0, 8),
				size = UDim2.fromOffset(28, 28),
				text = "RM",
				zIndex = (props.zIndex or 30) + 1,
			})
			else nil,
		Label = e("TextLabel", {
			BackgroundTransparency = 1,
			Font = Theme.Font,
			Position = UDim2.fromOffset(if hasIcon then 36 else 0, 0),
			Size = UDim2.new(1, if hasIcon then -98 else -62, 1, 0),
			Text = props.label,
			TextColor3 = Colors.PrimaryText,
			TextScaled = true,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = (props.zIndex or 30) + 1,
		}, {
			TextConstraint = textConstraint(TEXT_LIMITS.ACTION_MIN_SIZE, 13),
		}),
		Track = e("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundColor3 = if props.enabled then Colors.Accent else Colors.DimText,
			BackgroundTransparency = if props.enabled then 0.08 else 0.28,
			BorderSizePixel = 0,
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.fromOffset(48, 24),
			ZIndex = (props.zIndex or 30) + 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Knob = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = if props.enabled then Colors.Background else Colors.PrimaryText,
				BorderSizePixel = 0,
				Position = if props.enabled then UDim2.new(1, -13, 0.5, 0) else UDim2.fromOffset(13, 12),
				Size = UDim2.fromOffset(18, 18),
				ZIndex = (props.zIndex or 30) + 2,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			}),
		}),
	})
end

local function ObjectiveRow(props: any)
	local rowRef = React.useRef(nil)
	local strokeRef = React.useRef(nil)
	local checkScaleRef = React.useRef(nil)
	local sweepRef = React.useRef(nil)
	local checkMarkRef = React.useRef(nil)
	local previousCompletedRef = React.useRef(if props.animateCompletionOnMount then false else props.completed)
	local atlasRef = React.useRef(nil)
	local iconIndex = props.iconIndex or props.index

	React.useEffect(function()
		local row = rowRef.current :: CanvasGroup?
		if row == nil then
			return noop
		end
		if props.reducedMotion then
			row.GroupTransparency = 0
			row.Position = UDim2.fromOffset(0, 0)
			return noop
		end
		row.GroupTransparency = 1
		row.Position = UDim2.fromOffset(0, 8)
		local tween = TweenService:Create(
			row,
			TweenInfo.new(TUTORIAL.PANEL_ENTRY_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }
		)
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { props.active, props.reducedMotion })

	React.useEffect(function()
		local stroke = strokeRef.current :: UIStroke?
		if stroke == nil or not props.active or props.completed or props.reducedMotion then
			if stroke ~= nil then
				stroke.Transparency = if props.active then 0.18 else 0.74
			end
			return noop
		end
		local tween = TweenService:Create(
			stroke,
			TweenInfo.new(
				TUTORIAL.ACTIVE_PULSE_SECONDS / 2,
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut,
				-1,
				true
			),
			{ Transparency = 0.58 }
		)
		tween:Play()
		return function()
			tween:Cancel()
			stroke.Transparency = 0.18
		end
	end, { props.active, props.completed, props.reducedMotion })

	React.useEffect(function()
		local wasCompleted = previousCompletedRef.current == true
		previousCompletedRef.current = props.completed
		local checkScale = checkScaleRef.current :: UIScale?
		local sweep = sweepRef.current :: Frame?
		local checkMark = checkMarkRef.current :: TextLabel?
		if checkScale == nil or sweep == nil or checkMark == nil then
			return noop
		end

		if not props.completed then
			checkScale.Scale = 0.82
			sweep.Size = UDim2.fromScale(0, 1)
			checkMark.TextTransparency = 1
			return noop
		end
		if props.reducedMotion or wasCompleted then
			checkScale.Scale = 1
			sweep.Size = UDim2.fromScale(0, 1)
			checkMark.TextTransparency = 0
			return noop
		end

		checkScale.Scale = 0.82
		sweep.Size = UDim2.fromScale(0, 1)
		checkMark.TextTransparency = 1
		local sweepIn = TweenService:Create(
			sweep,
			TweenInfo.new(TUTORIAL.CONFIRM_SWEEP_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(1, 1) }
		)
		local checkUp = TweenService:Create(
			checkScale,
			TweenInfo.new(TUTORIAL.CHECK_POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1.12 }
		)
		local checkSettle = TweenService:Create(
			checkScale,
			TweenInfo.new(TUTORIAL.CHECK_SETTLE_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		sweepIn:Play()
		local sweepConnection = sweepIn.Completed:Connect(function()
			sweep.Size = UDim2.fromScale(0, 1)
			checkUp:Play()
		end)
		local checkConnection = checkUp.Completed:Connect(function()
			checkMark.TextTransparency = 0
			checkSettle:Play()
		end)
		return function()
			sweepConnection:Disconnect()
			checkConnection:Disconnect()
			cancelTween(sweepIn)
			cancelTween(checkUp)
			cancelTween(checkSettle)
		end
	end, { props.completed, props.reducedMotion })

	local textColor = if props.completed
		then Colors.MutedText
		elseif props.active then Colors.PrimaryText
		else Colors.DimText
	local rowHeight = props.compact and 42 or 45

	return e("CanvasGroup", {
		BackgroundColor3 = if props.active then Colors.BackgroundSecondary else Colors.Background,
		BackgroundTransparency = if props.active then 0.08 else 0.7,
		BorderSizePixel = 0,
		GroupTransparency = 0,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, rowHeight),
		ZIndex = props.zIndex or 20,
		ref = rowRef,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 3) }),
		Stroke = e("UIStroke", {
			Color = if props.completed then Colors.Success else Colors.Accent,
			Thickness = 1,
			Transparency = if props.active then 0.18 else 0.74,
			ref = strokeRef,
		}),
		Sweep = e("Frame", {
			BackgroundColor3 = Colors.Accent,
			BackgroundTransparency = 0.88,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0, 1),
			ZIndex = (props.zIndex or 20) + 1,
			ref = sweepRef,
		}, {
			Fade = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.55),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
		IndexAsset = if Theme.Assets.ICONS_ATLAS ~= ""
			then e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = resolveAssetId(Theme.Assets.ICONS_ATLAS),
				ImageColor3 = if props.completed then Colors.Success else Colors.Accent,
				ImageRectOffset = Vector2.new(((iconIndex - 1) % 4) * 128, math.floor((iconIndex - 1) / 4) * 128),
				ImageRectSize = Vector2.new(128, 128),
				Position = UDim2.fromOffset(7, math.floor((rowHeight - 22) / 2)),
				Size = UDim2.fromOffset(22, 22),
				ZIndex = (props.zIndex or 20) + 2,
				ref = atlasRef,
			})
			else nil,
		Check = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = if props.completed then Colors.Success else Colors.BackgroundSecondary,
			BackgroundTransparency = if props.completed then 0.1 else 0.42,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(39, math.floor(rowHeight / 2)),
			Size = UDim2.fromOffset(16, 16),
			ZIndex = (props.zIndex or 20) + 2,
		}, {
			Scale = e("UIScale", { Scale = if props.completed then 1 else 0.82, ref = checkScaleRef }),
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 3) }),
			Stroke = e("UIStroke", {
				Color = if props.completed then Colors.Success else Colors.DimText,
				Thickness = 1,
				Transparency = if props.completed then 0.1 else 0.48,
			}),
			Mark = e("TextLabel", {
				BackgroundTransparency = 1,
				Font = Theme.FontBold,
				Size = UDim2.fromScale(1, 1),
				Text = "✓",
				TextColor3 = Colors.Background,
				TextScaled = true,
				TextSize = 13,
				TextTransparency = if props.completed and previousCompletedRef.current then 0 else 1,
				ZIndex = (props.zIndex or 20) + 3,
				ref = checkMarkRef,
			}, {
				TextConstraint = textConstraint(10, 13),
			}),
		}),
		Label = e("TextLabel", {
			BackgroundTransparency = 1,
			Font = if props.active then Theme.FontBold else Theme.Font,
			Position = UDim2.fromOffset(54, 0),
			Size = UDim2.new(1, -62, 1, 0),
			Text = props.label,
			TextColor3 = textColor,
			TextScaled = true,
			TextSize = props.compact and 11 or 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = (props.zIndex or 20) + 2,
		}, {
			TextConstraint = textConstraint(TEXT_LIMITS.BODY_MIN_SIZE, props.compact and 11 or 12),
		}),
	})
end

return table.freeze({
	AccentButton = AccentButton,
	MotionPanel = MotionPanel,
	ObjectiveRow = ObjectiveRow,
	Panel = Panel,
	ProgressRail = ProgressRail,
	SectionLabel = SectionLabel,
	TelemetryIcon = TelemetryIcon,
	Toggle = Toggle,
})
