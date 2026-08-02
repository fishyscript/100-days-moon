--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local CONFIG = GameConfig.HUD.LOADING_SCREEN
local LINES = CONFIG.LINES :: { string }

local e = React.createElement
local localPlayer = Players.LocalPlayer

type LoadingScreenProps = {
	forceDismiss: boolean,
	ready: boolean,
	onMounted: () -> (),
	onFinished: () -> (),
}

type ProtocolRowProps = {
	active: boolean,
	completed: boolean,
	compact: boolean,
	displayText: string,
	index: number,
	ominous: boolean,
	reducedMotion: boolean,
	visible: boolean,
	showCursor: boolean,
}

local LINE_CHARACTERS: { { string } } = {}
local TOTAL_CHARACTER_COUNT = 0
for index, line in LINES do
	local characters: { string } = {}
	for _, codepoint in utf8.codes(line) do
		table.insert(characters, utf8.char(codepoint))
	end
	LINE_CHARACTERS[index] = characters
	TOTAL_CHARACTER_COUNT += #characters
end

local function cancelTween(tween: Tween?)
	if tween ~= nil then
		tween:Cancel()
	end
end

local function cancelThread(threadToCancel: thread)
	if coroutine.status(threadToCancel) ~= "dead" and coroutine.running() ~= threadToCancel then
		task.cancel(threadToCancel)
	end
end

local function noop() end

local function Backdrop(props: { reducedMotion: boolean })
	local moonRef = React.useRef(nil)
	local orbitGradientRef = React.useRef(nil)
	local scanlineRef = React.useRef(nil)

	React.useEffect(function()
		if props.reducedMotion then
			return noop
		end

		local moon = moonRef.current :: Frame?
		local orbitGradient = orbitGradientRef.current :: UIGradient?
		local scanline = scanlineRef.current :: Frame?
		local moonTween: Tween? = nil
		local orbitTween: Tween? = nil
		local scanlineTween: Tween? = nil

		if moon ~= nil then
			local tween = TweenService:Create(
				moon,
				TweenInfo.new(CONFIG.MOON_PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ BackgroundTransparency = 0.87 }
			)
			moonTween = tween
			tween:Play()
		end

		if orbitGradient ~= nil then
			local tween = TweenService:Create(
				orbitGradient,
				TweenInfo.new(CONFIG.ORBIT_ROTATION_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
				{ Rotation = 340 }
			)
			orbitTween = tween
			tween:Play()
		end

		if scanline ~= nil then
			local tween = TweenService:Create(
				scanline,
				TweenInfo.new(CONFIG.SCANLINE_TRAVEL_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
				{ Position = UDim2.fromScale(0, 1.08) }
			)
			scanlineTween = tween
			tween:Play()
		end

		return function()
			cancelTween(moonTween)
			cancelTween(orbitTween)
			cancelTween(scanlineTween)
		end
	end, { props.reducedMotion })

	return e("Frame", {
		BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, {
		BackgroundGradient = e("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, CONFIG.BACKGROUND_COLOR),
				ColorSequenceKeypoint.new(0.58, Color3.fromRGB(5, 9, 13)),
				ColorSequenceKeypoint.new(1, CONFIG.BACKGROUND_BOTTOM_COLOR),
			}),
			Rotation = 90,
		}),
		Moon = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = CONFIG.MOON_COLOR,
			BackgroundTransparency = 0.92,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0.84, 0.52),
			Size = UDim2.fromScale(0.79, 1.4),
			ZIndex = 2,
			ref = moonRef,
		}, {
			Aspect = e("UIAspectRatioConstraint", {
				AspectRatio = 1,
				DominantAxis = Enum.DominantAxis.Height,
			}),
			Round = e("UICorner", {
				CornerRadius = UDim.new(1, 0),
			}),
			Edge = e("UIStroke", {
				Color = CONFIG.MOON_EDGE_COLOR,
				Thickness = 1,
				Transparency = 0.88,
			}),
			Shade = e("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 16, 22)),
					ColorSequenceKeypoint.new(0.55, CONFIG.MOON_COLOR),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 12, 17)),
				}),
				Rotation = 12,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.35),
					NumberSequenceKeypoint.new(0.5, 0.08),
					NumberSequenceKeypoint.new(1, 0.48),
				}),
			}),
			CraterA = e("Frame", {
				BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
				BackgroundTransparency = 0.72,
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0.28, 0.2),
				Size = UDim2.fromScale(0.17, 0.17),
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Edge = e("UIStroke", {
					Color = CONFIG.MOON_COLOR,
					Thickness = 1,
					Transparency = 0.82,
				}),
			}),
			CraterB = e("Frame", {
				BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
				BackgroundTransparency = 0.78,
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0.61, 0.48),
				Size = UDim2.fromScale(0.11, 0.11),
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Edge = e("UIStroke", {
					Color = CONFIG.MOON_COLOR,
					Thickness = 1,
					Transparency = 0.86,
				}),
			}),
			CraterC = e("Frame", {
				BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
				BackgroundTransparency = 0.8,
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0.37, 0.68),
				Size = UDim2.fromScale(0.08, 0.08),
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			}),
		}),
		Orbit = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.84, 0.52),
			Size = UDim2.fromScale(0.84, 1.49),
			ZIndex = 3,
		}, {
			Aspect = e("UIAspectRatioConstraint", {
				AspectRatio = 1,
				DominantAxis = Enum.DominantAxis.Height,
			}),
			Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Stroke = e("UIStroke", {
				Color = CONFIG.ACCENT_COLOR,
				Thickness = 1,
				Transparency = 0.72,
			}, {
				Gradient = e("UIGradient", {
					Rotation = -20,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.13, 0.25),
						NumberSequenceKeypoint.new(0.24, 1),
						NumberSequenceKeypoint.new(1, 1),
					}),
					ref = orbitGradientRef,
				}),
			}),
		}),
		Scanline = e("Frame", {
			BackgroundColor3 = CONFIG.ACCENT_COLOR,
			BackgroundTransparency = 0.96,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0, -0.08),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 4,
			ref = scanlineRef,
		}, {
			Glow = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.2, 0.72),
					NumberSequenceKeypoint.new(0.62, 0.82),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
		LeftShade = e("Frame", {
			BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
			BackgroundTransparency = 0.06,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0.66, 1),
			ZIndex = 5,
		}, {
			Fade = e("UIGradient", {
				Rotation = 0,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.72, 0.1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
	})
end

local function ProtocolRow(props: ProtocolRowProps)
	local rowRef = React.useRef(nil)
	local pipScaleRef = React.useRef(nil)
	local rowHeight = if props.compact then CONFIG.COMPACT_ROW_HEIGHT_PIXELS else CONFIG.DEFAULT_ROW_HEIGHT_PIXELS
	local rowGap = if props.compact then CONFIG.COMPACT_ROW_GAP_PIXELS else CONFIG.DEFAULT_ROW_GAP_PIXELS
	local pipSize = if props.compact then CONFIG.COMPACT_PIP_SIZE_PIXELS else CONFIG.DEFAULT_PIP_SIZE_PIXELS
	local textInset = if props.compact then CONFIG.COMPACT_TEXT_INSET_PIXELS else CONFIG.DEFAULT_TEXT_INSET_PIXELS
	local textSize = if props.compact then CONFIG.COMPACT_BODY_TEXT_SIZE else CONFIG.DEFAULT_BODY_TEXT_SIZE
	local basePosition = UDim2.fromOffset(0, (props.index - 1) * (rowHeight + rowGap))

	React.useEffect(function()
		if not props.visible then
			return noop
		end

		local row = rowRef.current :: CanvasGroup?
		local pipScale = pipScaleRef.current :: UIScale?
		if row == nil or pipScale == nil then
			return noop
		end

		row.GroupTransparency = 1
		row.Position = basePosition + UDim2.fromOffset(0, CONFIG.ROW_ENTRY_OFFSET_PIXELS)
		pipScale.Scale = 0.55

		if props.reducedMotion then
			row.GroupTransparency = 0
			row.Position = basePosition
			pipScale.Scale = 1
			return noop
		end

		local rowTween = TweenService:Create(
			row,
			TweenInfo.new(CONFIG.ROW_ENTRY_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{
				GroupTransparency = 0,
				Position = basePosition,
			}
		)
		local pipTween = TweenService:Create(
			pipScale,
			TweenInfo.new(CONFIG.ROW_ENTRY_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		rowTween:Play()
		pipTween:Play()

		return function()
			rowTween:Cancel()
			pipTween:Cancel()
		end
	end, { props.visible, props.compact, props.reducedMotion })

	local textColor = if props.ominous
		then CONFIG.PRIMARY_TEXT_COLOR
		elseif props.active then CONFIG.PRIMARY_TEXT_COLOR
		else CONFIG.MUTED_TEXT_COLOR
	local pipColor = if props.ominous then CONFIG.WARNING_COLOR else CONFIG.ACCENT_COLOR
	local shownText = props.displayText .. (if props.active and props.showCursor then "|" else "")

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Position = basePosition,
		Size = UDim2.new(1, 0, 0, rowHeight),
		ZIndex = 12,
		ref = rowRef,
	}, {
		PipAnchor = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.new(0, math.floor(textInset * 0.33), 0.5, 0),
			Size = UDim2.fromOffset(pipSize, pipSize),
			ZIndex = 13,
		}, {
			Scale = e("UIScale", {
				Scale = 0.55,
				ref = pipScaleRef,
			}),
			Pip = e("Frame", {
				BackgroundColor3 = pipColor,
				BackgroundTransparency = if props.active then 0.02 else 0.42,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 13,
			}, {
				Stroke = e("UIStroke", {
					Color = pipColor,
					Thickness = 1,
					Transparency = if props.active then 0.28 else 0.72,
				}),
			}),
		}),
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			Font = if props.ominous then Enum.Font.GothamBold else Enum.Font.GothamMedium,
			Position = UDim2.fromOffset(textInset, 0),
			Size = UDim2.new(1, -textInset, 1, 0),
			Text = shownText,
			TextColor3 = textColor,
			TextSize = textSize,
			TextTransparency = if props.completed and not props.ominous then 0.12 else 0,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 13,
		}),
	})
end

local function useCompactLayout(): boolean
	local initialCamera = Workspace.CurrentCamera
	local initialCompact = initialCamera ~= nil and initialCamera.ViewportSize.Y <= CONFIG.COMPACT_MAX_VIEWPORT_HEIGHT
	local compact, setCompact = React.useState(initialCompact)

	React.useEffect(function()
		local cameraConnection: RBXScriptConnection? = nil
		local currentCameraConnection: RBXScriptConnection? = nil

		local function bindCamera()
			if cameraConnection ~= nil then
				cameraConnection:Disconnect()
				cameraConnection = nil
			end

			local camera = Workspace.CurrentCamera
			if camera == nil then
				return
			end

			local function update()
				setCompact(camera.ViewportSize.Y <= CONFIG.COMPACT_MAX_VIEWPORT_HEIGHT)
			end
			update()
			cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end

		bindCamera()
		currentCameraConnection = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)

		return function()
			if cameraConnection ~= nil then
				cameraConnection:Disconnect()
			end
			if currentCameraConnection ~= nil then
				currentCameraConnection:Disconnect()
			end
		end
	end, {})

	return compact
end

local function useReducedMotion(): boolean
	local reducedMotion, setReducedMotion = React.useState(localPlayer:GetAttribute("ReducedHudMotion") == true)

	React.useEffect(function()
		local connection = localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
			setReducedMotion(localPlayer:GetAttribute("ReducedHudMotion") == true)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	return reducedMotion
end

local function LoadingScreen(props: LoadingScreenProps)
	local compact = useCompactLayout()
	local reducedMotion = useReducedMotion()
	local activeIndex, setActiveIndex = React.useState(0)
	local activeText, setActiveText = React.useState("")
	local completedCount, setCompletedCount = React.useState(0)
	local progress, setProgress = React.useState(0)
	local sequenceComplete, setSequenceComplete = React.useState(false)
	local finalDip, setFinalDip = React.useState(false)
	local cursorVisible, setCursorVisible = React.useState(true)

	local rootGroupRef = React.useRef(nil)
	local headerGroupRef = React.useRef(nil)
	local standardRowsGroupRef = React.useRef(nil)
	local statusGroupRef = React.useRef(nil)
	local readyRef = React.useRef(props.ready)
	local reducedMotionRef = React.useRef(reducedMotion)
	local entryPlayedRef = React.useRef(false)

	local rowHeight = if compact then CONFIG.COMPACT_ROW_HEIGHT_PIXELS else CONFIG.DEFAULT_ROW_HEIGHT_PIXELS
	local rowGap = if compact then CONFIG.COMPACT_ROW_GAP_PIXELS else CONFIG.DEFAULT_ROW_GAP_PIXELS
	local headerHeight = if compact then CONFIG.COMPACT_HEADER_HEIGHT_PIXELS else CONFIG.DEFAULT_HEADER_HEIGHT_PIXELS
	local statusHeight = if compact then CONFIG.COMPACT_STATUS_HEIGHT_PIXELS else CONFIG.DEFAULT_STATUS_HEIGHT_PIXELS
	local contentWidthScale = if compact then CONFIG.COMPACT_CONTENT_WIDTH_SCALE else CONFIG.DEFAULT_CONTENT_WIDTH_SCALE
	local contentXScale = if compact then CONFIG.COMPACT_CONTENT_X_SCALE else CONFIG.DEFAULT_CONTENT_X_SCALE
	local titleTextSize = if compact then CONFIG.COMPACT_TITLE_TEXT_SIZE else CONFIG.DEFAULT_TITLE_TEXT_SIZE
	local rowStride = rowHeight + rowGap
	local listHeight = rowStride * #LINES
	local contentHeight = headerHeight + listHeight + statusHeight
	local displayedProgress = progress * CONFIG.SEQUENCE_PROGRESS_WEIGHT
		+ (if props.ready then 1 - CONFIG.SEQUENCE_PROGRESS_WEIGHT else 0)
	local dismissAllowed = props.ready or props.forceDismiss

	React.useEffect(function()
		props.onMounted()
		return noop
	end, {})

	React.useEffect(function()
		local rootGroup = rootGroupRef.current :: CanvasGroup?
		local headerGroup = headerGroupRef.current :: CanvasGroup?
		local rootTween: Tween? = nil
		local headerTween: Tween? = nil
		if entryPlayedRef.current then
			if reducedMotion then
				if rootGroup ~= nil then
					rootGroup.GroupTransparency = 0
				end
				if headerGroup ~= nil then
					headerGroup.GroupTransparency = 0
					headerGroup.Position = UDim2.fromOffset(0, 0)
				end
			end
			return noop
		end
		entryPlayedRef.current = true

		if reducedMotion then
			if rootGroup ~= nil then
				rootGroup.GroupTransparency = 0
			end
			if headerGroup ~= nil then
				headerGroup.GroupTransparency = 0
				headerGroup.Position = UDim2.fromOffset(0, 0)
			end
			return noop
		end

		if rootGroup ~= nil then
			rootGroup.GroupTransparency = 1
			local tween = TweenService:Create(
				rootGroup,
				TweenInfo.new(CONFIG.ENTRY_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ GroupTransparency = 0 }
			)
			rootTween = tween
			tween:Play()
		end

		if headerGroup ~= nil then
			local finalPosition = headerGroup.Position
			headerGroup.GroupTransparency = 1
			headerGroup.Position = finalPosition + UDim2.fromOffset(0, CONFIG.ROW_ENTRY_OFFSET_PIXELS)
			local tween = TweenService:Create(
				headerGroup,
				TweenInfo.new(CONFIG.HEADER_ENTRY_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
				{
					GroupTransparency = 0,
					Position = finalPosition,
				}
			)
			headerTween = tween
			tween:Play()
		end

		return function()
			cancelTween(rootTween)
			cancelTween(headerTween)
		end
	end, { reducedMotion })

	React.useEffect(function()
		readyRef.current = props.ready
		return noop
	end, { props.ready })

	React.useEffect(function()
		reducedMotionRef.current = reducedMotion
		return noop
	end, { reducedMotion })

	React.useEffect(function()
		local cancelled = false
		local typingThread = task.spawn(function()
			local function waitForSequence(seconds: number)
				local adjustedSeconds = if readyRef.current then seconds * CONFIG.READY_TIMING_SCALE else seconds
				task.wait(adjustedSeconds)
			end

			waitForSequence(if reducedMotionRef.current then 0 else CONFIG.HEADER_ENTRY_SECONDS)
			local typedCharacterCount = 0

			for index = 1, #LINES do
				if cancelled then
					return
				end
				local line = LINES[index]
				local ominous = index == #LINES
				local characters = LINE_CHARACTERS[index]
				if ominous then
					waitForSequence(if reducedMotionRef.current then 0 else CONFIG.FINAL_LINE_DELAY_SECONDS)
				end

				setActiveIndex(index)
				setActiveText("")

				local typedCharacters: { string } = {}
				local characterIndex = 1
				while characterIndex <= #characters do
					if cancelled then
						return
					end
					if reducedMotionRef.current then
						setActiveText(line)
						typedCharacterCount += #characters - characterIndex + 1
						setProgress(typedCharacterCount / TOTAL_CHARACTER_COUNT)
						break
					end

					local batchSize = 1
					if readyRef.current then
						batchSize = if ominous
							then CONFIG.READY_FINAL_CHARACTER_BATCH_SIZE
							else CONFIG.READY_CHARACTER_BATCH_SIZE
					end
					local lastCharacterIndex = math.min(characterIndex + batchSize - 1, #characters)
					for batchCharacterIndex = characterIndex, lastCharacterIndex do
						table.insert(typedCharacters, characters[batchCharacterIndex])
					end
					setActiveText(table.concat(typedCharacters))
					typedCharacterCount += lastCharacterIndex - characterIndex + 1
					setProgress(typedCharacterCount / TOTAL_CHARACTER_COUNT)

					if
						ominous
						and characterIndex <= CONFIG.FINAL_DIP_CHARACTER_INDEX
						and lastCharacterIndex >= CONFIG.FINAL_DIP_CHARACTER_INDEX
						and not reducedMotionRef.current
					then
						setFinalDip(true)
						task.wait(CONFIG.FINAL_DIP_SECONDS)
						setFinalDip(false)
					end

					local character = characters[lastCharacterIndex]
					local characterSeconds = if ominous
						then CONFIG.FINAL_CHARACTER_SECONDS
						elseif character == " " then CONFIG.SPACE_CHARACTER_SECONDS
						else CONFIG.CHARACTER_SECONDS
					if character == "." or character == "," or character == ":" then
						characterSeconds += if reducedMotionRef.current then 0 else CONFIG.PUNCTUATION_PAUSE_SECONDS
					end
					waitForSequence(characterSeconds)
					characterIndex = lastCharacterIndex + 1
				end

				setCompletedCount(index)
				waitForSequence(if reducedMotionRef.current then 0 else CONFIG.LINE_PAUSE_SECONDS)
			end

			waitForSequence(if reducedMotionRef.current then 0 else CONFIG.FINAL_HOLD_SECONDS)
			setActiveIndex(0)
			setActiveText("")
			setSequenceComplete(true)
		end)

		return function()
			cancelled = true
			cancelThread(typingThread)
		end
	end, {})

	React.useEffect(function()
		if activeIndex == 0 then
			setCursorVisible(false)
			return noop
		end
		if reducedMotion then
			setCursorVisible(true)
			return noop
		end

		local cancelled = false
		local cursorThread = task.spawn(function()
			local visible = true
			setCursorVisible(visible)
			while not cancelled do
				task.wait(CONFIG.CURSOR_BLINK_SECONDS)
				if cancelled then
					return
				end
				visible = not visible
				setCursorVisible(visible)
			end
		end)

		return function()
			cancelled = true
			cancelThread(cursorThread)
		end
	end, { activeIndex, reducedMotion })

	React.useEffect(function()
		if not dismissAllowed or not sequenceComplete then
			return noop
		end

		local cancelled = false
		local detailTweens: { Tween } = {}
		local exitTween: Tween? = nil
		local exitThread = task.spawn(function()
			local detailInfo =
				TweenInfo.new(CONFIG.DETAIL_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			for _, ref in { headerGroupRef, standardRowsGroupRef, statusGroupRef } do
				local group = ref.current :: CanvasGroup?
				if group ~= nil then
					local tween = TweenService:Create(group, detailInfo, { GroupTransparency = 1 })
					table.insert(detailTweens, tween)
					tween:Play()
				end
			end

			task.wait(CONFIG.DETAIL_FADE_SECONDS + CONFIG.FINAL_LINGER_SECONDS)
			if cancelled then
				return
			end

			local rootGroup = rootGroupRef.current :: CanvasGroup?
			if rootGroup == nil then
				props.onFinished()
				return
			end

			local fadeSeconds = if reducedMotion
				then CONFIG.REDUCED_MOTION_EXIT_FADE_SECONDS
				else CONFIG.EXIT_FADE_SECONDS
			local tween = TweenService:Create(
				rootGroup,
				TweenInfo.new(fadeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ GroupTransparency = 1 }
			)
			exitTween = tween
			tween:Play()
			tween.Completed:Wait()
			if not cancelled then
				props.onFinished()
			end
		end)

		return function()
			cancelled = true
			for _, tween in detailTweens do
				tween:Cancel()
			end
			cancelTween(exitTween)
			cancelThread(exitThread)
		end
	end, { dismissAllowed, sequenceComplete })

	local standardRows: { [string]: any } = {}
	for index = 1, #LINES - 1 do
		local fullText = LINES[index]
		local active = activeIndex == index
		local completed = completedCount >= index
		standardRows[`Row{index}`] = e(ProtocolRow, {
			active = active,
			completed = completed,
			compact = compact,
			displayText = if active then activeText elseif completed then fullText else "",
			index = index,
			ominous = false,
			reducedMotion = reducedMotion,
			showCursor = active and cursorVisible,
			visible = active or completed,
		})
	end

	local finalIndex = #LINES
	local finalActive = activeIndex == finalIndex
	local finalCompleted = completedCount >= finalIndex
	local finalRow = e(ProtocolRow, {
		active = finalActive,
		completed = finalCompleted,
		compact = compact,
		displayText = if finalActive then activeText elseif finalCompleted then LINES[finalIndex] else "",
		index = finalIndex,
		ominous = true,
		reducedMotion = reducedMotion,
		showCursor = finalActive and cursorVisible,
		visible = finalActive or finalCompleted,
	})

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		ref = rootGroupRef,
	}, {
		Backdrop = e(Backdrop, {
			reducedMotion = reducedMotion,
		}),
		Content = e("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(contentXScale, 0.5),
			Size = UDim2.new(contentWidthScale, 0, 0, contentHeight),
			ZIndex = 10,
		}, {
			MaximumSize = e("UISizeConstraint", {
				MaxSize = Vector2.new(CONFIG.MAX_CONTENT_WIDTH_PIXELS, contentHeight),
			}),
			Header = e("CanvasGroup", {
				BackgroundTransparency = 1,
				GroupTransparency = 1,
				Size = UDim2.new(1, 0, 0, headerHeight),
				ZIndex = 11,
				ref = headerGroupRef,
			}, {
				Section = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Enum.Font.GothamMedium,
					Position = UDim2.fromOffset(0, 0),
					Size = UDim2.new(1, 0, 0, if compact then 18 else 24),
					Text = CONFIG.HEADER_TEXT,
					TextColor3 = CONFIG.ACCENT_COLOR,
					TextSize = if compact then CONFIG.COMPACT_HEADER_TEXT_SIZE else CONFIG.DEFAULT_HEADER_TEXT_SIZE,
					TextTransparency = 0.12,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 12,
				}),
				Title = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Enum.Font.GothamBold,
					Position = UDim2.fromOffset(0, if compact then 16 else 21),
					Size = UDim2.new(1, 0, 0, if compact then 38 else 52),
					Text = CONFIG.TITLE_TEXT,
					TextColor3 = CONFIG.PRIMARY_TEXT_COLOR,
					TextSize = titleTextSize,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 12,
				}),
				Rule = e("Frame", {
					BackgroundColor3 = CONFIG.ACCENT_COLOR,
					BackgroundTransparency = 0.28,
					BorderSizePixel = 0,
					Position = UDim2.new(0, 0, 1, -1),
					Size = UDim2.new(0.17, 0, 0, 1),
					ZIndex = 12,
				}),
			}),
			VerticalRule = e("Frame", {
				BackgroundColor3 = CONFIG.ACCENT_COLOR,
				BackgroundTransparency = 0.76,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(0, headerHeight),
				Size = UDim2.fromOffset(1, listHeight - rowGap),
				ZIndex = 11,
			}),
			List = e("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, headerHeight),
				Size = UDim2.new(1, 0, 0, listHeight),
				ZIndex = 11,
			}, {
				StandardRows = e("CanvasGroup", {
					BackgroundTransparency = 1,
					GroupTransparency = 0,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 11,
					ref = standardRowsGroupRef,
				}, standardRows),
				FinalRow = finalRow,
			}),
			Status = e("CanvasGroup", {
				BackgroundTransparency = 1,
				GroupTransparency = 0,
				Position = UDim2.fromOffset(0, headerHeight + listHeight),
				Size = UDim2.new(1, 0, 0, statusHeight),
				ZIndex = 11,
				ref = statusGroupRef,
			}, {
				Label = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Enum.Font.GothamMedium,
					Size = UDim2.new(1, 0, 0, statusHeight - 6),
					Text = if props.ready then CONFIG.STATUS_READY_TEXT else CONFIG.STATUS_LOADING_TEXT,
					TextColor3 = if props.ready then CONFIG.ACCENT_COLOR else CONFIG.DIM_TEXT_COLOR,
					TextSize = if compact then CONFIG.COMPACT_STATUS_TEXT_SIZE else CONFIG.DEFAULT_STATUS_TEXT_SIZE,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 12,
				}),
				Track = e("Frame", {
					BackgroundColor3 = CONFIG.DIM_TEXT_COLOR,
					BackgroundTransparency = 0.78,
					BorderSizePixel = 0,
					Position = UDim2.new(0, 0, 1, -2),
					Size = UDim2.new(1, 0, 0, 1),
					ZIndex = 12,
				}, {
					Fill = e("Frame", {
						BackgroundColor3 = CONFIG.ACCENT_COLOR,
						BackgroundTransparency = 0.18,
						BorderSizePixel = 0,
						Size = UDim2.fromScale(displayedProgress, 1),
						ZIndex = 13,
					}),
				}),
			}),
		}),
		FinalDip = e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = if finalDip then CONFIG.FINAL_DIP_TRANSPARENCY else 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 80,
		}),
		InputBlocker = e("TextButton", {
			Active = true,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Modal = true,
			Selectable = false,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			ZIndex = 100,
		}),
	})
end

return LoadingScreen
