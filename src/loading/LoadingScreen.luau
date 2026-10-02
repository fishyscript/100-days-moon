--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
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
local AUDIO = GameConfig.AUDIO.GENERAL
local typingSound: Sound? = nil
local TITLE_FONT =
	Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local MONO_FONT = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Regular, Enum.FontStyle.Normal)

local function playTypingSound()
	if typingSound == nil or typingSound.Parent == nil then
		local folder = SoundService:FindFirstChild(AUDIO.FOLDER_NAME)
		local candidate = if folder then folder:FindFirstChild(AUDIO.TYPE_SOUND_NAME) else nil
		typingSound = if candidate and candidate:IsA("Sound") then candidate else nil
	end
	local sound = typingSound
	if sound == nil then
		return
	end
	pcall(function()
		-- The authored template was previewed as a loop. Typing always retriggers it as a one-shot.
		sound.Looped = false
		sound.TimePosition = 0
		sound:Play()
	end)
end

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
	layoutScale: number,
	reducedMotion: boolean,
	visible: boolean,
	showCursor: boolean,
}

type FinalWarningProps = {
	compact: boolean,
	displayText: string,
	layoutScale: number,
	portrait: boolean,
	reducedMotion: boolean,
	showCursor: boolean,
	visible: boolean,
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

local function addTracking(text: string): string
	local characters: { string } = {}
	for _, codepoint in utf8.codes(text) do
		table.insert(characters, utf8.char(codepoint))
	end
	return table.concat(characters, string.rep(utf8.char(0x200A), CONFIG.HEADER_TRACKING_HAIR_SPACES))
end

local function Backdrop(props: { portrait: boolean })
	return e("Frame", {
		BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, {
		MoonArt = e("ImageLabel", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Image = CONFIG.BACKGROUND_IMAGE,
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}),
		LeftShade = e("Frame", {
			BackgroundColor3 = CONFIG.BACKGROUND_COLOR,
			BackgroundTransparency = if props.portrait then CONFIG.PORTRAIT_OVERLAY_TRANSPARENCY else 0,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(if props.portrait then 1 else CONFIG.LANDSCAPE_SHADE_WIDTH_SCALE, 1),
			ZIndex = 3,
		}, {
			Fade = if not props.portrait
				then e("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, CONFIG.LANDSCAPE_SHADE_LEFT_TRANSPARENCY),
						NumberSequenceKeypoint.new(0.72, CONFIG.LANDSCAPE_SHADE_MIDDLE_TRANSPARENCY),
						NumberSequenceKeypoint.new(1, 1),
					}),
				})
				else nil,
		}),
	})
end

local function ProtocolRow(props: ProtocolRowProps)
	local rowRef = React.useRef(nil)
	local pipScaleRef = React.useRef(nil)
	local entryDependencies: { boolean | number } = {
		props.visible,
		props.compact,
		props.layoutScale,
		props.reducedMotion,
	}
	local rowHeight = math.floor(
		(if props.compact then CONFIG.COMPACT_ROW_HEIGHT_PIXELS else CONFIG.DEFAULT_ROW_HEIGHT_PIXELS)
			* props.layoutScale
	)
	local rowGap = math.floor(
		(if props.compact then CONFIG.COMPACT_ROW_GAP_PIXELS else CONFIG.DEFAULT_ROW_GAP_PIXELS) * props.layoutScale
	)
	local pipSize = math.floor(
		(if props.compact then CONFIG.COMPACT_PIP_SIZE_PIXELS else CONFIG.DEFAULT_PIP_SIZE_PIXELS) * props.layoutScale
	)
	local textInset = math.floor(
		(if props.compact then CONFIG.COMPACT_TEXT_INSET_PIXELS else CONFIG.DEFAULT_TEXT_INSET_PIXELS)
			* props.layoutScale
	)
	local textSize = math.floor(
		(if props.compact then CONFIG.COMPACT_BODY_TEXT_SIZE else CONFIG.DEFAULT_BODY_TEXT_SIZE) * props.layoutScale
	)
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
		row.Position = basePosition + UDim2.fromOffset(0, CONFIG.ROW_ENTRY_OFFSET_PIXELS * props.layoutScale)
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
	end, entryDependencies)

	local textColor = if props.active then CONFIG.PRIMARY_TEXT_COLOR else CONFIG.MUTED_TEXT_COLOR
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
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.fromOffset(pipSize, pipSize),
			ZIndex = 13,
		}, {
			Scale = e("UIScale", {
				Scale = 0.55,
				ref = pipScaleRef,
			}),
			Pip = e("Frame", {
				BackgroundColor3 = CONFIG.ACCENT_COLOR,
				BackgroundTransparency = if props.active then 0 else CONFIG.COMPLETED_PIP_TRANSPARENCY,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 13,
			}, {
				Stroke = e("UIStroke", {
					Color = CONFIG.ACCENT_COLOR,
					Thickness = 1,
					Transparency = CONFIG.PIP_STROKE_TRANSPARENCY,
				}),
			}),
		}),
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = MONO_FONT,
			Position = UDim2.fromOffset(textInset, 0),
			Size = UDim2.new(1, -textInset, 1, 0),
			Text = shownText,
			TextColor3 = textColor,
			TextSize = textSize,
			TextTransparency = if props.completed then 0.12 else 0,
			TextTruncate = Enum.TextTruncate.None,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 13,
		}),
		Separator = e("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = CONFIG.ACCENT_COLOR,
			BackgroundTransparency = CONFIG.ROW_SEPARATOR_TRANSPARENCY,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 12,
		}),
	})
end

local function FinalWarning(props: FinalWarningProps)
	local warningRef = React.useRef(nil)

	React.useEffect(function()
		if not props.visible then
			return noop
		end

		local warning = warningRef.current :: CanvasGroup?
		if warning == nil then
			return noop
		end

		warning.GroupTransparency = 1
		if props.reducedMotion then
			warning.GroupTransparency = 0
			return noop
		end

		local tween = TweenService:Create(
			warning,
			TweenInfo.new(CONFIG.ROW_ENTRY_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		)
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { props.visible, props.reducedMotion })

	local width = if props.portrait
		then UDim.new(1, -2 * CONFIG.PORTRAIT_HORIZONTAL_PADDING_PIXELS)
		else UDim.new(
			if props.compact then CONFIG.COMPACT_FINAL_WARNING_WIDTH_SCALE else 0,
			if props.compact then 0 else CONFIG.DEFAULT_FINAL_WARNING_WIDTH_PIXELS * props.layoutScale
		)
	local horizontalInset = if props.portrait
		then CONFIG.PORTRAIT_HORIZONTAL_PADDING_PIXELS
		else (if props.compact
			then CONFIG.COMPACT_CONTENT_X_PIXELS * props.layoutScale
			else CONFIG.DEFAULT_CONTENT_X_PIXELS * props.layoutScale)
	local bottomInset = if props.compact
		then CONFIG.COMPACT_FINAL_WARNING_BOTTOM_PIXELS * props.layoutScale
		else CONFIG.DEFAULT_FINAL_WARNING_BOTTOM_PIXELS * props.layoutScale
	local textSize = math.floor(
		(if props.compact then CONFIG.COMPACT_FINAL_WARNING_TEXT_SIZE else CONFIG.DEFAULT_FINAL_WARNING_TEXT_SIZE)
			* props.layoutScale
	)
	local height = math.floor(
		(
			if props.compact
				then CONFIG.COMPACT_FINAL_WARNING_HEIGHT_PIXELS
				else CONFIG.DEFAULT_FINAL_WARNING_HEIGHT_PIXELS
		) * props.layoutScale
	)
	local shownText = props.displayText .. (if props.showCursor then "|" else "")

	return e("CanvasGroup", {
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Position = UDim2.new(1, -horizontalInset, 1, -bottomInset),
		Size = UDim2.new(width.Scale, width.Offset, 0, height),
		ZIndex = 20,
		ref = warningRef,
	}, {
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = MONO_FONT,
			Size = UDim2.fromScale(1, 1),
			Text = shownText,
			TextColor3 = CONFIG.WARNING_COLOR,
			TextSize = textSize,
			TextTruncate = Enum.TextTruncate.None,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 21,
		}),
	})
end

local function useViewportLayout(): (boolean, boolean, Vector2)
	local initialCamera = Workspace.CurrentCamera
	local initialViewport = if initialCamera ~= nil then initialCamera.ViewportSize else Vector2.zero
	local initialPortrait = initialViewport.Y > 0 and initialViewport.X < initialViewport.Y
	local initialCompact = initialPortrait
		or (initialViewport.Y > 0 and initialViewport.Y <= CONFIG.COMPACT_MAX_VIEWPORT_HEIGHT)
	local compact, setCompact = React.useState(initialCompact)
	local portrait, setPortrait = React.useState(initialPortrait)
	local viewportSize, setViewportSize = React.useState(initialViewport)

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
				setViewportSize(Vector2.zero)
				setCompact(false)
				setPortrait(false)
				return
			end

			local function update()
				local nextViewportSize = camera.ViewportSize
				local nextPortrait = nextViewportSize.X < nextViewportSize.Y
				setViewportSize(nextViewportSize)
				setPortrait(nextPortrait)
				setCompact(nextPortrait or nextViewportSize.Y <= CONFIG.COMPACT_MAX_VIEWPORT_HEIGHT)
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

	return compact, portrait, viewportSize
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
	local compact, portrait, viewportSize = useViewportLayout()
	local layoutScale = 1
	if viewportSize.X > 0 and viewportSize.Y > 0 then
		if compact then
			local compactReferenceBottom = CONFIG.COMPACT_CONTENT_Y_PIXELS
				+ CONFIG.COMPACT_HEADER_HEIGHT_PIXELS
				+ (CONFIG.COMPACT_ROW_HEIGHT_PIXELS + CONFIG.COMPACT_ROW_GAP_PIXELS) * (#LINES - 1)
				+ CONFIG.COMPACT_PROGRESS_TOP_GAP_PIXELS
				+ CONFIG.COMPACT_STATUS_HEIGHT_PIXELS
			local compactUsableHeight = viewportSize.Y - CONFIG.COMPACT_PROGRESS_HEIGHT_PIXELS
			layoutScale = math.clamp(compactUsableHeight / compactReferenceBottom, CONFIG.MIN_LAYOUT_SCALE, 1)
		else
			layoutScale = math.clamp(
				math.min(
					viewportSize.X / CONFIG.REFERENCE_VIEWPORT_WIDTH_PIXELS,
					viewportSize.Y / CONFIG.REFERENCE_VIEWPORT_HEIGHT_PIXELS
				),
				CONFIG.MIN_LAYOUT_SCALE,
				CONFIG.MAX_LAYOUT_SCALE
			)
		end
	end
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

	local rowHeight = math.floor(
		(if compact then CONFIG.COMPACT_ROW_HEIGHT_PIXELS else CONFIG.DEFAULT_ROW_HEIGHT_PIXELS) * layoutScale
	)
	local rowGap =
		math.floor((if compact then CONFIG.COMPACT_ROW_GAP_PIXELS else CONFIG.DEFAULT_ROW_GAP_PIXELS) * layoutScale)
	local headerHeight = math.floor(
		(if compact then CONFIG.COMPACT_HEADER_HEIGHT_PIXELS else CONFIG.DEFAULT_HEADER_HEIGHT_PIXELS) * layoutScale
	)
	local statusHeight = math.floor(
		(if compact then CONFIG.COMPACT_STATUS_HEIGHT_PIXELS else CONFIG.DEFAULT_STATUS_HEIGHT_PIXELS) * layoutScale
	)
	local contentX = if portrait
		then CONFIG.PORTRAIT_HORIZONTAL_PADDING_PIXELS
		elseif compact then CONFIG.COMPACT_CONTENT_X_PIXELS * layoutScale
		else CONFIG.DEFAULT_CONTENT_X_PIXELS * layoutScale
	local contentY = if portrait
		then CONFIG.PORTRAIT_CONTENT_Y_PIXELS * layoutScale
		elseif compact then CONFIG.COMPACT_CONTENT_Y_PIXELS * layoutScale
		else CONFIG.DEFAULT_CONTENT_Y_PIXELS * layoutScale
	local contentWidth = if portrait
		then math.max(0, viewportSize.X - 2 * CONFIG.PORTRAIT_HORIZONTAL_PADDING_PIXELS)
		elseif compact then math.min(
			viewportSize.X - 2 * contentX,
			viewportSize.X * CONFIG.COMPACT_LANDSCAPE_CONTENT_WIDTH_SCALE
				+ CONFIG.COMPACT_TEXT_INSET_PIXELS * layoutScale
		)
		else CONFIG.DEFAULT_CONTENT_WIDTH_PIXELS * layoutScale
	local titleTextSize = math.floor(
		(
			if portrait
				then CONFIG.PORTRAIT_TITLE_TEXT_SIZE
				elseif compact then CONFIG.COMPACT_TITLE_TEXT_SIZE
				else CONFIG.DEFAULT_TITLE_TEXT_SIZE
		) * layoutScale
	)
	local rowStride = rowHeight + rowGap
	local listHeight = rowStride * (#LINES - 1)
	local statusTopGap = (
		if compact then CONFIG.COMPACT_PROGRESS_TOP_GAP_PIXELS else CONFIG.DEFAULT_PROGRESS_TOP_GAP_PIXELS
	) * layoutScale
	local contentHeight = headerHeight + listHeight + statusTopGap + statusHeight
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
						local typedCharacter = characters[batchCharacterIndex]
						table.insert(typedCharacters, typedCharacter)
						if string.match(typedCharacter, "%S") then
							playTypingSound()
						end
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
			layoutScale = layoutScale,
			reducedMotion = reducedMotion,
			showCursor = active and cursorVisible,
			visible = active or completed,
		})
	end

	local finalIndex = #LINES
	local finalActive = activeIndex == finalIndex
	local finalCompleted = completedCount >= finalIndex
	local finalWarning = e(FinalWarning, {
		compact = compact,
		displayText = if finalActive then activeText elseif finalCompleted then LINES[finalIndex] else "",
		layoutScale = layoutScale,
		portrait = portrait,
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
			portrait = portrait,
		}),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(contentX, contentY),
			Size = UDim2.fromOffset(contentWidth, contentHeight),
			ZIndex = 10,
		}, {
			Header = e("CanvasGroup", {
				BackgroundTransparency = 1,
				GroupTransparency = 1,
				Size = UDim2.new(1, 0, 0, headerHeight),
				ZIndex = 11,
				ref = headerGroupRef,
			}, {
				Accent = e("Frame", {
					BackgroundColor3 = CONFIG.ACCENT_COLOR,
					BorderSizePixel = 0,
					Position = UDim2.fromOffset(
						(
							if compact
								then CONFIG.COMPACT_TITLE_ACCENT_X_OFFSET_PIXELS
								else CONFIG.DEFAULT_TITLE_ACCENT_X_OFFSET_PIXELS
						) * layoutScale,
						0
					),
					Size = UDim2.fromOffset(
						math.max(1, CONFIG.TITLE_ACCENT_WIDTH_PIXELS * layoutScale),
						(
							if compact
								then CONFIG.COMPACT_TITLE_ACCENT_HEIGHT_PIXELS
								else CONFIG.DEFAULT_TITLE_ACCENT_HEIGHT_PIXELS
						) * layoutScale
					),
					ZIndex = 12,
				}),
				Section = e("TextLabel", {
					BackgroundTransparency = 1,
					FontFace = MONO_FONT,
					Size = UDim2.new(
						1,
						0,
						0,
						(
							if compact
								then CONFIG.COMPACT_HEADER_LABEL_HEIGHT_PIXELS
								else CONFIG.DEFAULT_HEADER_LABEL_HEIGHT_PIXELS
						) * layoutScale
					),
					Text = addTracking(CONFIG.HEADER_TEXT),
					TextColor3 = CONFIG.ACCENT_COLOR,
					TextSize = math.floor(
						(if compact then CONFIG.COMPACT_HEADER_TEXT_SIZE else CONFIG.DEFAULT_HEADER_TEXT_SIZE)
							* layoutScale
					),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					ZIndex = 12,
				}),
				Title = e("TextLabel", {
					BackgroundTransparency = 1,
					FontFace = TITLE_FONT,
					LineHeight = CONFIG.TITLE_LINE_HEIGHT_SCALE,
					Position = UDim2.fromOffset(
						0,
						(if compact then CONFIG.COMPACT_TITLE_Y_PIXELS else CONFIG.DEFAULT_TITLE_Y_PIXELS) * layoutScale
					),
					Size = UDim2.new(
						1,
						0,
						0,
						(if compact then CONFIG.COMPACT_TITLE_HEIGHT_PIXELS else CONFIG.DEFAULT_TITLE_HEIGHT_PIXELS)
							* layoutScale
					),
					Text = CONFIG.TITLE_TEXT,
					TextColor3 = CONFIG.PRIMARY_TEXT_COLOR,
					TextSize = titleTextSize,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					ZIndex = 12,
				}),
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
			}),
			Status = e("CanvasGroup", {
				BackgroundTransparency = 1,
				GroupTransparency = 0,
				Position = UDim2.fromOffset(0, headerHeight + listHeight + statusTopGap),
				Size = UDim2.new(1, 0, 0, statusHeight),
				ZIndex = 11,
				ref = statusGroupRef,
			}, {
				Track = e("Frame", {
					BackgroundColor3 = CONFIG.PROGRESS_TRACK_COLOR,
					BorderSizePixel = 0,
					Size = UDim2.new(
						1,
						0,
						0,
						(
							if compact
								then CONFIG.COMPACT_PROGRESS_HEIGHT_PIXELS
								else CONFIG.DEFAULT_PROGRESS_HEIGHT_PIXELS
						) * layoutScale
					),
					ZIndex = 12,
				}, {
					Fill = e("Frame", {
						BackgroundColor3 = CONFIG.ACCENT_COLOR,
						BorderSizePixel = 0,
						Size = UDim2.fromScale(math.clamp(displayedProgress, 0, 1), 1),
						ZIndex = 13,
					}),
				}),
				Label = e("TextLabel", {
					BackgroundTransparency = 1,
					FontFace = MONO_FONT,
					Position = UDim2.fromOffset(
						0,
						(if compact then CONFIG.COMPACT_STATUS_Y_PIXELS else CONFIG.DEFAULT_STATUS_Y_PIXELS)
							* layoutScale
					),
					Size = UDim2.new(
						1,
						0,
						0,
						statusHeight
							- (if compact then CONFIG.COMPACT_STATUS_Y_PIXELS else CONFIG.DEFAULT_STATUS_Y_PIXELS)
								* layoutScale
					),
					Text = if props.ready then CONFIG.STATUS_READY_TEXT else CONFIG.STATUS_LOADING_TEXT,
					TextColor3 = CONFIG.ACCENT_COLOR,
					TextSize = math.floor(
						(if compact then CONFIG.COMPACT_STATUS_TEXT_SIZE else CONFIG.DEFAULT_STATUS_TEXT_SIZE)
							* layoutScale
					),
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					ZIndex = 12,
				}),
			}),
		}),
		FinalWarning = finalWarning,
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
