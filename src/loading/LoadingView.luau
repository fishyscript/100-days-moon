--!strict

-- Builds and animates the Brush Title loading screen (approved concept A) inside the React host:
-- a starfield, "100 DAYS / ON THE MOON" between two of the artist's brush lines, a rotating tip
-- pill like the HUD notifications, and a brush-line progress bar. Motion is eased engine tweens;
-- script work is limited to tip typing, progress updates and shooting-star cycle boundaries.

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local LoadingTimeline = require(script.Parent.LoadingTimeline)

export type Handle = {
	SetReady: (boolean) -> (),
	Exit: (() -> ()) -> (),
	Destroy: () -> (),
}
type Motion = {
	DURATION: number,
	STYLE: string,
	DIRECTION: string,
	DELAY: number?,
	STAGGER: number?,
	OFFSET: number?,
	LINGER: number?,
}
type ShootingStar = {
	slot: Frame,
	clip: Frame,
	art: ImageLabel,
	gradient: UIGradient,
	direction: number,
	active: boolean,
	drawTween: Tween?,
	thread: thread?,
	tweens: { Tween },
}

local LoadingView = {}

local function tweenInfo(motion: Motion, delay: number?, repeatCount: number?, reverses: boolean?): TweenInfo
	return TweenInfo.new(
		motion.DURATION,
		(Enum.EasingStyle :: any)[motion.STYLE],
		(Enum.EasingDirection :: any)[motion.DIRECTION],
		repeatCount or 0,
		reverses or false,
		delay or 0
	)
end

function LoadingView.Mount(host: GuiObject, config: any, onSequenceComplete: () -> (), onTipTyped: (() -> ())?): Handle
	local player = Players.LocalPlayer
	local MOTION = config.MOTION
	local STARS = config.STARS
	local alive = true
	local ready = false
	local sequenceDone = false
	local exiting = false
	local scale = 1
	local tipIndex = 1
	local tipWidths: { [string]: number } = {}
	-- An infinite run's version of a tip, read when it shows (the mode can arrive after the loader).
	local function tipAt(index: number): string
		local infinite = config.RUN_MODE_ATTRIBUTE ~= nil
			and Workspace:GetAttribute(config.RUN_MODE_ATTRIBUTE) == config.INFINITE_RUN_MODE
		local override = if infinite and config.INFINITE_TIPS then config.INFINITE_TIPS[index] else nil
		return if type(override) == "string" then override else config.TIPS[index]
	end
	local lastPercent = -1
	local tweens: { Tween } = {}
	local connections: { RBXScriptConnection } = {}
	local threads: { thread } = {}
	local sequenceTween: Tween? = nil
	local fillTween: Tween? = nil
	local heavy = Font.new(config.FONT_ASSET, Enum.FontWeight.Heavy)
	local semiBold = Font.new(config.FONT_ASSET, Enum.FontWeight.SemiBold)

	local function reduced(): boolean
		return player:GetAttribute("ReducedHudMotion") == true
	end

	local function play(instance: Instance, info: TweenInfo, goals: { [string]: any }): Tween
		local tween = TweenService:Create(instance, info, goals)
		table.insert(tweens, tween)
		tween:Play()
		return tween
	end

	local function spawnThread(callback: () -> ()): ()
		table.insert(threads, task.spawn(callback))
	end

	local function frame(name: string, parent: Instance, zIndex: number): Frame
		local node = Instance.new("Frame")
		node.Name = name
		node.BackgroundTransparency = 1
		node.BorderSizePixel = 0
		node.ZIndex = zIndex
		node.Parent = parent
		return node
	end

	local function group(name: string, parent: Instance, zIndex: number): CanvasGroup
		local node = Instance.new("CanvasGroup")
		node.Name = name
		node.BackgroundTransparency = 1
		node.BorderSizePixel = 0
		node.ZIndex = zIndex
		node.Parent = parent
		return node
	end

	local function image(name: string, parent: Instance, asset: string, zIndex: number): ImageLabel
		local node = Instance.new("ImageLabel")
		node.Name = name
		node.BackgroundTransparency = 1
		node.BorderSizePixel = 0
		node.Image = asset
		node.ScaleType = Enum.ScaleType.Stretch
		node.ZIndex = zIndex
		node.Parent = parent
		return node
	end

	local function label(name: string, parent: Instance, font: Font, zIndex: number): TextLabel
		local node = Instance.new("TextLabel")
		node.Name = name
		node.BackgroundTransparency = 1
		node.BorderSizePixel = 0
		node.FontFace = font
		node.Text = ""
		node.TextColor3 = Color3.new(1, 1, 1)
		node.TextScaled = false
		node.TextWrapped = false
		node.ZIndex = zIndex
		node.Parent = parent
		return node
	end

	-- Root: the whole screen, faded as one for the entry and the exit.
	local root = group("BrushTitle", host, 1)
	root.BackgroundColor3 = config.BACKGROUND_COLOR
	root.BackgroundTransparency = 0
	root.GroupTransparency = 1
	root.Size = UDim2.fromScale(1, 1)

	local ground = frame("Ground", root, 2)
	ground.AnchorPoint = Vector2.new(0, 1)
	ground.BackgroundColor3 = config.GROUND_COLOR
	ground.BackgroundTransparency = 0
	ground.Position = UDim2.fromScale(0, 1)
	ground.Size = UDim2.fromScale(1, config.GROUND_HEIGHT_SCALE)

	local sky = frame("Stars", root, 3)
	sky.Size = UDim2.fromScale(1, 1)
	local starNodes: { { node: Frame, size: number } } = {}
	for index, star in LoadingTimeline.Stars(STARS) do
		local node = frame("Star", sky, 3)
		node.AnchorPoint = Vector2.new(0.5, 0.5)
		node.BackgroundColor3 = Color3.new(1, 1, 1)
		node.BackgroundTransparency = star.transparency
		node.Position = UDim2.fromScale(star.x, star.y)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = node
		table.insert(starNodes, { node = node, size = star.size })
		if star.twinkle and not reduced() then
			-- Engine-repeated tween; staggered so the sky never pulses in unison.
			play(
				node,
				TweenInfo.new(
					STARS.TWINKLE_SECONDS,
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					-1,
					true,
					(index * 0.37) % STARS.TWINKLE_SECONDS
				),
				{ BackgroundTransparency = math.min(1, star.transparency + STARS.TWINKLE_DEPTH) }
			)
		end
	end

	-- A brush line that draws out from its center: a growing clip over a fixed-size image.
	local function brushLine(name: string, asset: string): (Frame, Frame, ImageLabel)
		local slot = frame(name, root, 4)
		slot.AnchorPoint = Vector2.new(0.5, 0)
		local clip = frame("Reveal", slot, 4)
		clip.AnchorPoint = Vector2.new(0.5, 0.5)
		clip.Position = UDim2.fromScale(0.5, 0.5)
		clip.Size = UDim2.fromScale(0, 1)
		clip.ClipsDescendants = true
		local art = image("Line", clip, asset, 4)
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.Position = UDim2.fromScale(0.5, 0.5)
		return slot, clip, art
	end

	local function titleText(name: string, text: string): (Frame, TextLabel)
		local slot = frame(name, root, 4)
		slot.AnchorPoint = Vector2.new(0.5, 0)
		local node = label("T", slot, heavy, 4)
		node.Size = UDim2.fromScale(1, 1)
		node.Text = text
		node.TextTransparency = 1
		node.TextXAlignment = Enum.TextXAlignment.Center
		node.TextYAlignment = Enum.TextYAlignment.Center
		return slot, node
	end

	local lineTopSlot, lineTopClip, lineTopArt = brushLine("LineTop", config.TITLE_LINE_TOP_IMAGE)
	local topSlot, topText = titleText("TitleTop", config.TITLE_TOP_TEXT)
	local bottomSlot, bottomText =
		titleText("TitleBottom", LoadingTimeline.Tracked(config.TITLE_BOTTOM_TEXT, config.TITLE_TRACKING_HAIR_SPACES))
	local lineBottomSlot, lineBottomClip, lineBottomArt = brushLine("LineBottom", config.TITLE_LINE_BOTTOM_IMAGE)
	local shootingStars: { ShootingStar } = {}
	for index, parts in { { lineTopSlot, lineTopClip, lineTopArt }, { lineBottomSlot, lineBottomClip, lineBottomArt } } do
		local gradient = Instance.new("UIGradient")
		gradient.Enabled = false
		gradient.Rotation = if index == 1 then 0 else 180
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(
				config.SHOOTING_STARS.TAIL_MIDPOINT,
				config.SHOOTING_STARS.TAIL_MID_TRANSPARENCY
			),
			NumberSequenceKeypoint.new(1, 0),
		})
		gradient.Parent = parts[3]
		table.insert(shootingStars, {
			slot = parts[1] :: Frame,
			clip = parts[2] :: Frame,
			art = parts[3] :: ImageLabel,
			gradient = gradient,
			direction = if index == 1 then 1 else -1,
			active = false,
			drawTween = nil,
			thread = nil,
			tweens = {},
		})
	end

	local function clearStarTweens(star: ShootingStar): ()
		for _, tween in star.tweens do
			tween:Cancel()
			tween:Destroy()
		end
		table.clear(star.tweens)
	end

	local function stopShootingStars(): ()
		for _, star in shootingStars do
			if star.drawTween then
				star.drawTween:Cancel()
				star.drawTween = nil
			end
			local thread = star.thread
			star.thread = nil
			-- Stop waiters first: cancelling a tween can fire Completed.
			if thread and coroutine.status(thread) ~= "dead" and coroutine.running() ~= thread then
				task.cancel(thread)
			end
			clearStarTweens(star)
		end
	end

	local function playStar(star: ShootingStar, instance: Instance, motion: Motion, goals: { [string]: any }): Tween
		local tween = TweenService:Create(instance, tweenInfo(motion), goals)
		table.insert(star.tweens, tween)
		tween:Play()
		return tween
	end

	-- Tip, like a HUD notification without its backing (on this dark sky the brush backing
	-- only read as a smudge): typed text, then a green dot.
	local pillSlot = frame("Tip", root, 5)
	pillSlot.AnchorPoint = Vector2.new(0.5, 0)
	local pill = group("Pill", pillSlot, 5)
	pill.GroupTransparency = 1
	pill.Size = UDim2.fromScale(1, 1)
	local tipText = label("TipT", pill, heavy, 6)
	tipText.AnchorPoint = Vector2.new(0, 0.5)
	tipText.TextXAlignment = Enum.TextXAlignment.Left
	tipText.TextYAlignment = Enum.TextYAlignment.Center
	local dot = image("Dot", pill, config.DOT_IMAGE, 6)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.ImageColor3 = config.GOOD_COLOR
	dot.ScaleType = Enum.ScaleType.Fit
	local dotScale = Instance.new("UIScale")
	dotScale.Scale = 0
	dotScale.Parent = dot

	-- Progress: brush-line track, a clipped fill that glides, and the status line.
	local progressSlot = frame("Progress", root, 5)
	progressSlot.AnchorPoint = Vector2.new(0.5, 0)
	local progressGroup = group("Content", progressSlot, 5)
	progressGroup.GroupTransparency = 1
	progressGroup.Size = UDim2.fromScale(1, 1)
	local track = image("Track", progressGroup, config.PROGRESS_IMAGE, 5)
	track.ImageTransparency = config.PROGRESS_TRACK_TRANSPARENCY
	local fillClip = frame("Fill", progressGroup, 6)
	fillClip.ClipsDescendants = true
	local fillArt = image("Line", fillClip, config.PROGRESS_IMAGE, 6)
	local status = label("StatusT", progressGroup, semiBold, 6)
	status.TextTransparency = config.STATUS_TRANSPARENCY
	status.TextXAlignment = Enum.TextXAlignment.Center
	status.TextYAlignment = Enum.TextYAlignment.Top
	status.Text = LoadingTimeline.StatusText(config, 0)

	local progressValue = Instance.new("NumberValue")
	progressValue.Value = 0

	local function textSize(size: number): number
		return LoadingTimeline.TextSize(config, size, scale)
	end

	local function pillHeight(): number
		return config.PILL_HEIGHT_PIXELS * scale
	end

	local function tipWidth(tip: string): number
		-- An estimate until the real width is measured; Inter Heavy runs about 0.56 em per glyph.
		return tipWidths[tip] or (utf8.len(tip) or 0) * textSize(config.PILL_TEXT_SIZE) * 0.56
	end

	local function placeTip(tip: string, animate: boolean): ()
		local width = tipWidth(tip)
		local dotSize = config.DOT_PIXELS * scale
		local padding = config.PILL_PADDING_PIXELS * scale
		local gap = config.DOT_GAP_PIXELS * scale
		local pillWidth = padding * 2 + width + gap + dotSize
		tipText.Position = UDim2.new(0, padding, 0.5, 0)
		tipText.Size = UDim2.fromOffset(width + gap, pillHeight())
		dot.Size = UDim2.fromOffset(dotSize, dotSize)
		dot.Position = UDim2.new(0, padding + width + gap + dotSize / 2, 0.5, 0)
		local size = UDim2.fromOffset(pillWidth, pillHeight())
		if animate and not reduced() then
			play(pillSlot, tweenInfo(MOTION.TIP_SWAP), { Size = size })
		else
			pillSlot.Size = size
		end
	end

	-- Real tip widths, measured once per text size so the pill hugs each tip exactly.
	local measuredSize = -1
	local function measureTips(): ()
		local size = textSize(config.PILL_TEXT_SIZE)
		if size == measuredSize then
			return
		end
		measuredSize = size
		table.clear(tipWidths)
		spawnThread(function(): ()
			local allTips = table.clone(config.TIPS)
			for _, tip in config.INFINITE_TIPS or {} do
				table.insert(allTips, tip)
			end
			for _, tip in allTips do
				local params = Instance.new("GetTextBoundsParams")
				params.Text = tip
				params.Font = heavy
				params.Size = size
				params.Width = 100000
				local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
				if not alive or measuredSize ~= size then
					return
				end
				if ok then
					tipWidths[tip] = (bounds :: Vector2).X
				end
			end
			placeTip(tipText.Text, false)
		end)
	end

	local function layout(): ()
		local viewport = root.AbsoluteSize
		if viewport.X <= 0 or viewport.Y <= 0 then
			return
		end
		scale = LoadingTimeline.LayoutScale(config, viewport)
		local starScale = math.max(0.6, scale)
		for _, star in starNodes do
			local size = math.max(1, star.size * starScale)
			star.node.Size = UDim2.fromOffset(size, size)
		end

		local lineWidth = config.TITLE_LINE_WIDTH_PIXELS * scale
		local lineHeight = lineWidth / config.TITLE_LINE_ASPECT
		local topSize = textSize(config.TITLE_TOP_TEXT_SIZE)
		local bottomSize = textSize(config.TITLE_BOTTOM_TEXT_SIZE)
		local topHeight, bottomHeight = math.ceil(topSize * 1.2), math.ceil(bottomSize * 1.2)
		local y = viewport.Y * config.TITLE_TOP_SCALE
		for _, pair in { { lineTopSlot, lineTopArt }, { lineBottomSlot, lineBottomArt } } do
			pair[1].Size = UDim2.fromOffset(lineWidth, lineHeight)
			pair[2].Size = UDim2.fromOffset(lineWidth, lineHeight)
		end
		lineTopSlot.Position = UDim2.new(0.5, 0, 0, y)
		y += lineHeight + config.TITLE_GAP_PIXELS * scale
		topSlot.Position = UDim2.new(0.5, 0, 0, y)
		topSlot.Size = UDim2.new(1, 0, 0, topHeight)
		topText.TextSize = topSize
		y += topHeight - config.TITLE_BOTTOM_OVERLAP_PIXELS * scale
		bottomSlot.Position = UDim2.new(0.5, 0, 0, y)
		bottomSlot.Size = UDim2.new(1, 0, 0, bottomHeight)
		bottomText.TextSize = bottomSize
		y += bottomHeight + config.TITLE_GAP_PIXELS * scale
		lineBottomSlot.Position = UDim2.new(0.5, 0, 0, y)
		y += lineHeight + config.PILL_GAP_PIXELS * scale
		for _, star in shootingStars do
			if star.active then
				local path = LoadingTimeline.ShootingStarPath(config, viewport.X, scale, star.direction)
				star.slot.Size = UDim2.new(1, 0, 0, path.height)
				star.clip.Size = UDim2.fromOffset(path.width, path.height)
				star.art.Size = UDim2.fromScale(1, 1)
			end
		end

		pillSlot.Position = UDim2.new(0.5, 0, 0, y)
		tipText.TextSize = textSize(config.PILL_TEXT_SIZE)
		measureTips()
		placeTip(tipText.Text, false)

		local barWidth = config.PROGRESS_WIDTH_PIXELS * scale
		local barHeight = barWidth / config.PROGRESS_ASPECT
		local statusSize = textSize(config.STATUS_TEXT_SIZE)
		local statusTop = barHeight + config.STATUS_GAP_PIXELS * scale
		progressSlot.Position = UDim2.new(0.5, 0, config.PROGRESS_Y_SCALE, 0)
		progressSlot.Size = UDim2.fromOffset(barWidth, statusTop + math.ceil(statusSize * 1.2))
		track.Size = UDim2.fromOffset(barWidth, barHeight)
		fillArt.Size = UDim2.fromOffset(barWidth, barHeight)
		fillClip.Size = UDim2.new(progressValue.Value, 0, 0, barHeight)
		status.Position = UDim2.fromOffset(0, statusTop)
		status.Size = UDim2.new(1, 0, 0, math.ceil(statusSize * 1.2))
		status.TextSize = statusSize
	end

	-- The fill follows the eased progress value every frame it moves; the status text only
	-- changes when the whole percent does.
	table.insert(
		connections,
		progressValue.Changed:Connect(function(value: number): ()
			fillClip.Size = UDim2.new(value, 0, fillClip.Size.Y.Scale, fillClip.Size.Y.Offset)
			local percent = LoadingTimeline.Percent(value)
			if percent ~= lastPercent then
				lastPercent = percent
				status.Text = LoadingTimeline.StatusText(config, value)
			end
		end)
	)
	table.insert(connections, root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))

	local function fillToFull(): ()
		if fillTween ~= nil or progressValue.Value >= 1 then
			return
		end
		fillTween = play(
			progressValue,
			TweenInfo.new(config.READY_FILL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Value = 1 }
		)
	end

	local function runSequence(seconds: number, direction: Enum.EasingDirection): ()
		if sequenceTween then
			sequenceTween:Cancel()
		end
		local tween = play(
			progressValue,
			TweenInfo.new(seconds, Enum.EasingStyle.Sine, direction),
			{ Value = config.SEQUENCE_PROGRESS_WEIGHT }
		)
		sequenceTween = tween
		tween.Completed:Connect(function(state: Enum.PlaybackState): ()
			if not alive or state ~= Enum.PlaybackState.Completed or sequenceTween ~= tween then
				return
			end
			sequenceDone = true
			if ready then
				fillToFull()
			end
			onSequenceComplete()
		end)
	end

	-- Tips: fade in, type at the notification speed, pop the dot, hold, fade, next.
	local function runTips(): ()
		task.wait(if reduced() then 0 else MOTION.PILL_IN.DELAY)
		while alive and not exiting do
			local tip = tipAt(tipIndex)
			local startedAt = os.clock()
			local quiet = reduced()
			tipText.Text = tip
			tipText.MaxVisibleGraphemes = if quiet then -1 else 0
			tipText.TextTransparency = 0
			dot.ImageTransparency = 0
			dotScale.Scale = if quiet then 1 else 0
			placeTip(tip, true)
			if not quiet then
				local count = utf8.len(tip) or 0
				for visible = 1, count do
					task.wait(1 / config.TIP_TYPE_CHARS_PER_SECOND)
					if not alive or exiting then
						return
					end
					tipText.MaxVisibleGraphemes = if visible >= count then -1 else visible
					if onTipTyped then
						onTipTyped()
					end
				end
				play(dotScale, tweenInfo(MOTION.DOT_POP), { Scale = 1 })
			end
			task.wait(math.max(0, config.TIP_SECONDS - (os.clock() - startedAt)))
			if not alive or exiting then
				return
			end
			if not reduced() then
				play(tipText, tweenInfo(MOTION.TIP_SWAP), { TextTransparency = 1 })
				play(dot, tweenInfo(MOTION.TIP_SWAP), { ImageTransparency = 1 })
				task.wait(MOTION.TIP_SWAP.DURATION)
			end
			tipIndex = LoadingTimeline.NextTip(config, tipIndex)
		end
	end

	-- Entry: the sky fades up, the lines draw out, the title rises, then the pill and the bar.
	local function playEntry(): ()
		if reduced() then
			root.GroupTransparency = 0
			lineTopClip.Size = UDim2.fromScale(1, 1)
			lineBottomClip.Size = UDim2.fromScale(1, 1)
			topText.TextTransparency = 0
			bottomText.TextTransparency = 0
			pill.GroupTransparency = 0
			progressGroup.GroupTransparency = 0
			return
		end
		play(
			root,
			TweenInfo.new(config.ENTRY_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		)
		shootingStars[1].drawTween = play(lineTopClip, tweenInfo(MOTION.LINE_DRAW), { Size = UDim2.fromScale(1, 1) })
		shootingStars[2].drawTween = play(
			lineBottomClip,
			tweenInfo(MOTION.LINE_DRAW, MOTION.LINE_DRAW.STAGGER),
			{ Size = UDim2.fromScale(1, 1) }
		)
		for index, text in { topText, bottomText } do
			text.Position = UDim2.fromOffset(0, MOTION.TITLE_RISE.OFFSET * scale)
			play(
				text,
				tweenInfo(MOTION.TITLE_RISE, MOTION.TITLE_RISE.STAGGER * index),
				{ TextTransparency = 0, Position = UDim2.fromOffset(0, 0) }
			)
		end
		pill.Position = UDim2.fromOffset(0, MOTION.PILL_IN.OFFSET * scale)
		play(
			pill,
			tweenInfo(MOTION.PILL_IN, MOTION.PILL_IN.DELAY),
			{ GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }
		)
		play(progressGroup, tweenInfo(MOTION.PROGRESS_IN, MOTION.PROGRESS_IN.DELAY), { GroupTransparency = 0 })
	end

	local function startShootingStars(): ()
		if reduced() then
			return
		end
		-- Let both center draws and the staggered title rise finish before changing the lines.
		local introSeconds = math.max(
			MOTION.LINE_DRAW.DURATION + MOTION.LINE_DRAW.STAGGER,
			MOTION.TITLE_RISE.DURATION + MOTION.TITLE_RISE.STAGGER * 2
		)
		for index, star in shootingStars do
			star.thread = task.delay(introSeconds, function(): ()
				if not alive or exiting or reduced() then
					return
				end
				star.art.Size = UDim2.fromScale(1, 1)
				playStar(star, star.clip, MOTION.SHOOTING_STAR_SHRINK, {
					Size = UDim2.fromScale(config.SHOOTING_STARS.STREAK_WIDTH_SCALE, 1),
				})
				local shrink = playStar(star, star.art, MOTION.SHOOTING_STAR_SHRINK, { ImageTransparency = 1 })
				shrink.Completed:Wait()
				if not alive or exiting or reduced() then
					return
				end
				clearStarTweens(star)
				star.active = true
				star.gradient.Enabled = true
				layout()
				local offset = LoadingTimeline.ShootingStarOffset(config, index)
				if offset > 0 then
					task.wait(offset)
				end
				while alive and not exiting and not reduced() do
					local path = LoadingTimeline.ShootingStarPath(config, root.AbsoluteSize.X, scale, star.direction)
					star.clip.Position = UDim2.fromScale(path.startX, 0.5)
					star.art.ImageTransparency = 1
					playStar(star, star.clip, MOTION.SHOOTING_STAR_TRAVEL, {
						Position = UDim2.fromScale(path.endX, 0.5 + path.driftY),
					})
					playStar(star, star.art, MOTION.SHOOTING_STAR_FADE_IN, { ImageTransparency = 0 })
					task.wait(MOTION.SHOOTING_STAR_TRAVEL.DURATION - MOTION.SHOOTING_STAR_FADE_OUT.DURATION)
					if not alive or exiting or reduced() then
						return
					end
					local fade = playStar(star, star.art, MOTION.SHOOTING_STAR_FADE_OUT, { ImageTransparency = 1 })
					fade.Completed:Wait()
					if not alive or exiting or reduced() then
						return
					end
					clearStarTweens(star)
					task.wait(config.SHOOTING_STARS.PAUSE_SECONDS)
				end
			end)
		end
	end

	table.insert(
		connections,
		player:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function(): ()
			if not alive or exiting then
				return
			end
			stopShootingStars()
			for _, star in shootingStars do
				star.active = false
				star.gradient.Enabled = false
				star.clip.Size = UDim2.fromScale(1, 1)
				star.clip.Position = UDim2.fromScale(0.5, 0.5)
				star.art.ImageTransparency = 0
			end
			layout()
			startShootingStars()
		end)
	)

	layout()
	tipText.Text = tipAt(tipIndex)
	placeTip(tipText.Text, false)
	playEntry()
	startShootingStars()
	runSequence(config.SEQUENCE_SECONDS, Enum.EasingDirection.InOut)
	spawnThread(runTips)

	local handle: Handle = {
		SetReady = function(nextReady: boolean): ()
			if not alive or ready == nextReady then
				return
			end
			ready = nextReady
			if not ready then
				return
			end
			if sequenceDone then
				fillToFull()
			else
				-- Finish the minimum sequence sooner once the game is ready, easing out of the
				-- current speed instead of restarting from rest.
				runSequence(
					LoadingTimeline.RemainingSequenceSeconds(config, progressValue.Value, true),
					Enum.EasingDirection.Out
				)
			end
		end,
		Exit = function(onDone: () -> ()): ()
			if not alive or exiting then
				return
			end
			exiting = true
			stopShootingStars()
			spawnThread(function(): ()
				local fill = fillTween
				if ready and fill ~= nil and fill.PlaybackState == Enum.PlaybackState.Playing then
					fill.Completed:Wait()
				end
				if not alive then
					return
				end
				local quiet = reduced()
				if not quiet then
					local detail = tweenInfo(MOTION.DETAIL_OUT)
					play(topText, detail, { TextTransparency = 1 })
					play(bottomText, detail, { TextTransparency = 1 })
					play(lineTopArt, detail, { ImageTransparency = 1 })
					play(lineBottomArt, detail, { ImageTransparency = 1 })
					play(pill, detail, { GroupTransparency = 1 })
					play(progressGroup, detail, { GroupTransparency = 1 })
					task.wait(MOTION.DETAIL_OUT.DURATION + MOTION.EXIT.LINGER)
				end
				if not alive then
					return
				end
				local fade = play(
					root,
					TweenInfo.new(
						if quiet then MOTION.REDUCED_EXIT_SECONDS else MOTION.EXIT.DURATION,
						(Enum.EasingStyle :: any)[MOTION.EXIT.STYLE],
						(Enum.EasingDirection :: any)[MOTION.EXIT.DIRECTION]
					),
					{ GroupTransparency = 1 }
				)
				fade.Completed:Wait()
				if alive then
					onDone()
				end
			end)
		end,
		Destroy = function(): ()
			if not alive then
				return
			end
			alive = false
			stopShootingStars()
			for _, tween in tweens do
				tween:Cancel()
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			for _, thread in threads do
				if coroutine.status(thread) ~= "dead" and coroutine.running() ~= thread then
					task.cancel(thread)
				end
			end
			progressValue:Destroy()
			root:Destroy()
		end,
	}
	table.insert(connections, root.Destroying:Connect(handle.Destroy))
	return handle
end

return table.freeze(LoadingView)
