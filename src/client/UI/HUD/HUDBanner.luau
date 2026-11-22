--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.HUDBannerRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CONFIG = HUDConfig.BANNER
local MOTION = CONFIG.MOTION
local OPENING = GameConfig.RUN_OPENING
local RAID = GameConfig.RAIDS
local HUDBanner = {}

local function inert(object: GuiObject, parent: Instance): ()
	object.Active, object.Interactable, object.Selectable = false, false, false
	object.BackgroundTransparency = 1
	object.Parent = parent
end

-- `onShowing` hears true when a banner appears and false once it starts to fade, so the HUD
-- can clear the groups in CONFIG.HIDDEN_GROUPS out of its way.
function HUDBanner.Start(
	playerGui: PlayerGui,
	getRoot: () -> Frame?,
	changed: RBXScriptSignal,
	onShowing: ((boolean) -> ())?
): () -> ()
	local player = Players.LocalPlayer
	local connections: { RBXScriptConnection } = {}
	local tweens: { Tween } = {}
	local alive = true
	local serial = 0
	local typeRevision = 0
	local typeThread: thread? = nil
	local current: Rules.Request? = nil
	local quietRaidId = ""
	local showing = false
	local shownShotId = ""
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUDBanner"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui:SetAttribute("RaidCutsceneOverlay", true)
	gui.Parent = playerGui
	local panelFocus = Instance.new("Frame")
	panelFocus.Name = "PanelFocus"
	panelFocus.Size = UDim2.fromScale(1, 1)
	inert(panelFocus, gui)
	local group = Instance.new("CanvasGroup")
	group.Name = "Banner"
	group.AnchorPoint = Vector2.new(0.5, 0.5)
	group.Position = UDim2.fromScale(0.5, CONFIG.CENTER_Y)
	group.Visible = false
	inert(group, panelFocus)
	local titleGroup = Instance.new("CanvasGroup")
	titleGroup.Name = "Title"
	inert(titleGroup, group)
	local title = Instance.new("TextLabel")
	title.Name = "Text"
	title.FontFace = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Heavy)
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextWrapped = true
	title.Size = UDim2.fromScale(1, 1)
	inert(title, titleGroup)
	local shadow = title:Clone()
	shadow.Name = "Shadow"
	shadow.TextColor3 = Color3.new(0, 0, 0)
	shadow.TextTransparency = CONFIG.SHADOW_TRANSPARENCY
	shadow.Position = UDim2.fromOffset(CONFIG.SHADOW_OFFSET, CONFIG.SHADOW_OFFSET)
	shadow.ZIndex = 1
	inert(shadow, titleGroup)
	title.ZIndex = 2
	local lineHolder = Instance.new("Frame")
	lineHolder.Name = "BrushLine"
	lineHolder.AnchorPoint = Vector2.new(0.5, 0)
	inert(lineHolder, group)
	local clip = Instance.new("Frame")
	clip.Name = "CenterClip"
	clip.ClipsDescendants = true
	clip.AnchorPoint = Vector2.new(0.5, 0.5)
	clip.Position = UDim2.fromScale(0.5, 0.5)
	inert(clip, lineHolder)
	local line = Instance.new("ImageLabel")
	line.Name = "Brush"
	line.Image = CONFIG.LINE_IMAGE
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale(0.5, 0.5)
	inert(line, clip)
	local subtitleGroup = Instance.new("CanvasGroup")
	subtitleGroup.Name = "Subtitle"
	subtitleGroup.AnchorPoint = Vector2.new(0.5, 0)
	inert(subtitleGroup, group)
	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Text"
	subtitle.FontFace = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Bold)
	subtitle.TextColor3 = Color3.new(1, 1, 1)
	subtitle.TextWrapped = true
	-- Left-aligned so the text hugs the dot even when the measured width runs wide.
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	inert(subtitle, subtitleGroup)
	local dot = Instance.new("ImageLabel")
	dot.Name = "Dot"
	dot.Image = CONFIG.DOT_IMAGE
	dot.AnchorPoint = Vector2.new(0, 0.5)
	inert(dot, subtitleGroup)
	local dotScale = Instance.new("UIScale")
	dotScale.Parent = dot
	local subtitleY = 0
	local layoutRevision = 0
	local announced = false

	local function announce(value: boolean): ()
		if announced ~= value then
			announced = value
			if onShowing then
				onShowing(value)
			end
		end
	end

	local function reduced(): boolean
		return player:GetAttribute("ReducedHudMotion") == true
	end
	local function cancelTweens(): ()
		for _, tween in tweens do
			tween:Cancel()
		end
		table.clear(tweens)
	end
	local function tween(object: Instance, seconds: number, style: Enum.EasingStyle, goals: { [string]: any }): ()
		local animation =
			TweenService:Create(object, TweenInfo.new(seconds, style, Enum.EasingDirection[MOTION.DIRECTION]), goals)
		table.insert(tweens, animation)
		animation:Play()
	end
	local function resetReveal(): ()
		title.MaxVisibleGraphemes, shadow.MaxVisibleGraphemes = -1, -1
		clip.Size = UDim2.fromScale(1, 1)
	end
	-- A banner fading out keeps whatever was typed; the reveal resets once it is hidden.
	local function stopTyping(reset: boolean): ()
		typeRevision += 1
		if typeThread then
			task.cancel(typeThread)
			typeThread = nil
		end
		if reset then
			resetReveal()
		end
	end
	local function settle(): ()
		title.MaxVisibleGraphemes, shadow.MaxVisibleGraphemes = -1, -1
		group.GroupTransparency = 0
		titleGroup.GroupTransparency = 0
		titleGroup.Position = UDim2.fromOffset(0, 0)
		subtitleGroup.GroupTransparency = 0
		clip.Size = UDim2.fromScale(1, 1)
		dotScale.Scale = 1
	end
	local function layout(): ()
		layoutRevision += 1
		local revision = layoutRevision
		local root = getRoot()
		local hud = if root then root:FindFirstAncestorWhichIsA("ScreenGui") else nil
		gui.DisplayOrder = (if hud then hud.DisplayOrder else 0) + CONFIG.DISPLAY_ORDER_OFFSET
		local viewport = gui.AbsoluteSize
		-- UDim offsets, TextSize and GetTextBoundsParams.Size all truncate, so sizes and spans stay
		-- whole pixels and the measured text is exactly the rendered text.
		local width = math.max(1, math.floor(viewport.X * CONFIG.MAX_WIDTH_SCALE))
		local titleSize =
			math.floor(math.clamp(viewport.Y * CONFIG.TITLE_HEIGHT_SCALE, CONFIG.TITLE_MIN, CONFIG.TITLE_MAX))
		local subSize =
			math.floor(math.clamp(viewport.Y * CONFIG.SUBTITLE_HEIGHT_SCALE, CONFIG.SUBTITLE_MIN, CONFIG.SUBTITLE_MAX))
		local gap = subSize * CONFIG.GAP_RATIO
		local dotSize = subSize * CONFIG.DOT_RATIO
		local dotGap = math.ceil(dotSize + gap)
		local pad = 1 + CONFIG.FIT_PADDING_RATIO
		-- Measure narrower than the banner may grow, so the padded boxes are never clamped back under the text.
		local titleMeasure = math.max(1, math.floor(width / pad))
		local subMeasure = math.max(1, math.floor((width - dotGap) / pad))
		local titleText, subText = title.Text, subtitle.Text
		local function applyBounds(titleBounds: Vector2, subBounds: Vector2): ()
			-- Both labels wrap inside clipping CanvasGroups: a box even a pixel under the drawn text
			-- wraps its last word onto a line that is never shown.
			local titleWidth = math.ceil(titleBounds.X * pad)
			local subTextWidth = math.ceil(subBounds.X * pad)
			-- One line keeps size * TEXT_HEIGHT_RATIO; wrapped lines get the same headroom.
			local headroom = CONFIG.TEXT_HEIGHT_RATIO - 1
			local titleHeight = math.ceil(math.max(titleBounds.Y, titleSize) + titleSize * headroom)
			local subHeight = math.ceil(math.max(subBounds.Y, subSize) + subSize * headroom)
			local hasSubtitle = subText ~= ""
			local fitWidth = math.min(width, math.max(titleWidth, if hasSubtitle then subTextWidth + dotGap else 0))
			local lineHeight = titleSize * CONFIG.LINE_HEIGHT_RATIO
			subtitleY = titleHeight + lineHeight + gap * 2
			group.Size = UDim2.fromOffset(
				fitWidth,
				if hasSubtitle then subtitleY + subHeight else titleHeight + lineHeight + gap
			)
			titleGroup.Size = UDim2.fromOffset(fitWidth, titleHeight)
			title.TextSize, shadow.TextSize, subtitle.TextSize = titleSize, titleSize, subSize
			-- Short titles ("Day 2") still get a full brush stroke under them. The stroke follows the
			-- unpadded text so the fit padding stays invisible.
			local textWidth = math.max(titleBounds.X, if hasSubtitle then subBounds.X + dotGap else 0)
			local lineWidth = math.min(width, math.max(textWidth, titleSize * CONFIG.LINE_MIN_WIDTH_TITLE_RATIO))
			lineHolder.Size = UDim2.fromOffset(lineWidth * CONFIG.LINE_WIDTH_RATIO, lineHeight)
			lineHolder.Position = UDim2.new(0.5, 0, 0, titleHeight + gap)
			line.Size = lineHolder.Size
			local subWidth = math.min(fitWidth, subTextWidth + dotGap)
			subtitleGroup.Size = UDim2.fromOffset(subWidth, subHeight)
			subtitleGroup.Position = UDim2.new(0.5, 0, 0, subtitleY)
			subtitle.Position = UDim2.fromOffset(dotGap, 0)
			subtitle.Size = UDim2.fromOffset(math.max(1, subWidth - dotGap), subHeight)
			dot.Size = UDim2.fromOffset(dotSize, dotSize)
			dot.Position = UDim2.fromScale(0, 0.5)
		end
		-- Font downloads can yield indefinitely. Size immediately with an engine fallback,
		-- then refine with the artist font without holding the announcement hostage.
		applyBounds(
			TextService:GetTextSize(titleText, titleSize, Enum.Font.GothamBold, Vector2.new(titleMeasure, math.huge)),
			TextService:GetTextSize(subText, subSize, Enum.Font.GothamBold, Vector2.new(subMeasure, math.huge))
		)
		task.spawn(function(): ()
			local function bounds(text: string, font: Font, size: number, maxWidth: number): Vector2
				local params = Instance.new("GetTextBoundsParams")
				params.Text, params.Font, params.Size, params.Width = text, font, size, maxWidth
				local ok, result = pcall(function(): Vector2
					return TextService:GetTextBoundsAsync(params)
				end)
				params:Destroy()
				return if ok then result else Vector2.new(maxWidth, size * CONFIG.TEXT_HEIGHT_RATIO)
			end
			local titleBounds = bounds(titleText, title.FontFace, titleSize, titleMeasure)
			local subBounds = bounds(subText, subtitle.FontFace, subSize, subMeasure)
			if alive and revision == layoutRevision then
				applyBounds(titleBounds, subBounds)
			end
		end)
	end
	local function hide(instant: boolean): ()
		serial += 1
		local token = serial
		showing = false
		current = nil
		announce(false)
		stopTyping(false)
		cancelTweens()
		if instant or reduced() then
			group.Visible = false
			resetReveal()
		else
			tween(group, MOTION.FADE_SECONDS, Enum.EasingStyle[MOTION.FADE_STYLE], { GroupTransparency = 1 })
			task.delay(MOTION.FADE_SECONDS, function(): ()
				if alive and serial == token then
					group.Visible = false
					resetReveal()
				end
			end)
		end
	end
	local function show(request: Rules.Request): ()
		if request.kind == "day" and current and current.kind == "raid" then
			return
		end
		serial += 1
		local token = serial
		local replacing = group.Visible and not reduced()
		current, showing = request, true
		stopTyping(false)
		cancelTweens()
		if replacing then
			tween(group, MOTION.REPLACE_SECONDS, Enum.EasingStyle[MOTION.FADE_STYLE], { GroupTransparency = 1 })
		end
		local function enter(): ()
			if not alive or serial ~= token then
				return
			end
			cancelTweens()
			-- Hide glyphs before changing copy; layout always measures the full text.
			title.MaxVisibleGraphemes, shadow.MaxVisibleGraphemes = 0, 0
			title.Text, subtitle.Text = Rules.Copy(request, CONFIG.COPY)
			shadow.Text = title.Text
			-- A plain day has no subtitle (COPY.DAY_SUBTITLE is empty): no dot, no row.
			subtitleGroup.Visible = subtitle.Text ~= ""
			local accent = if request.kind == "day" then CONFIG.DAY_COLOR else CONFIG.RAID_COLOR
			line.ImageColor3 = Color3.fromRGB(accent.R, accent.G, accent.B)
			dot.ImageColor3 = line.ImageColor3
			layout()
			settle()
			group.Visible = true
			local raid = request.kind == "raid"
			-- A raid already running when this client first saw the run still gets its banner,
			-- but its alarm is old news.
			if not raid then
				SoundCues.play("day_start")
			elseif request.raidId ~= quietRaidId then
				SoundCues.play("raid_alarm")
			end
			clip.AnchorPoint = Vector2.new(if raid then 0 else 0.5, 0.5)
			clip.Position = UDim2.fromScale(if raid then 0 else 0.5, 0.5)
			line.AnchorPoint = clip.AnchorPoint
			line.Position = clip.Position
			if not reduced() then
				subtitleGroup.GroupTransparency = 1
				clip.Size = UDim2.fromScale(0, 1)
				dotScale.Scale = MOTION.DOT_START_SCALE
				local revision = typeRevision
				local function showSubtitle(): ()
					if not alive or serial ~= token or typeRevision ~= revision or reduced() then
						return
					end
					tween(
						subtitleGroup,
						MOTION.TITLE_SECONDS,
						Enum.EasingStyle[MOTION.TITLE_STYLE],
						{ GroupTransparency = 0 }
					)
					tween(dotScale, MOTION.DOT_SECONDS, Enum.EasingStyle[MOTION.DOT_STYLE], { Scale = 1 })
				end
				if raid then
					local graphemes = 0
					for _first, _last in utf8.graphemes(title.Text) do
						graphemes += 1
					end
					local visible = 0
					local function step(): ()
						if not alive or serial ~= token or typeRevision ~= revision then
							return
						end
						typeThread = nil
						visible += 1
						title.MaxVisibleGraphemes = if visible >= graphemes then -1 else visible
						shadow.MaxVisibleGraphemes = title.MaxVisibleGraphemes
						local progress = if graphemes <= 1 then 1 else (visible - 1) / (graphemes - 1)
						local eased =
							TweenService:GetValue(progress, MOTION.TYPE_LINE_STYLE, MOTION.TYPE_LINE_DIRECTION)
						clip.Size = UDim2.fromScale(eased, 1)
						if visible < graphemes then
							typeThread = task.delay(1 / MOTION.TYPE_CHARS_PER_SECOND, step)
						else
							showSubtitle()
						end
					end
					step()
				else
					titleGroup.Position = UDim2.fromOffset(0, MOTION.RISE_PIXELS)
					titleGroup.GroupTransparency = 1
					tween(titleGroup, MOTION.TITLE_SECONDS, Enum.EasingStyle[MOTION.TITLE_STYLE], {
						Position = UDim2.fromOffset(0, 0),
						GroupTransparency = 0,
					})
					tween(
						clip,
						MOTION.LINE_SECONDS,
						Enum.EasingStyle[MOTION.LINE_STYLE],
						{ Size = UDim2.fromScale(1, 1) }
					)
					task.delay(MOTION.SUBTITLE_DELAY, showSubtitle)
				end
			end
			local hold = if request.kind == "day" then CONFIG.DAY_HOLD_SECONDS else CONFIG.RAID_MAX_SECONDS
			local entrance = if reduced() then 0 else MOTION.SUBTITLE_DELAY + MOTION.DOT_SECONDS
			task.delay(hold + (if request.kind == "day" then entrance else 0), function(): ()
				if alive and serial == token then
					hide(false)
				end
			end)
			-- After the hide is scheduled, so a failed entrance can't keep the notices away.
			announce(true)
		end
		if replacing then
			task.delay(MOTION.REPLACE_SECONDS, enter)
		else
			enter()
		end
	end
	local function numberAttribute(instance: Instance, name: string): number
		local value = instance:GetAttribute(name)
		return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else 0
	end
	local function stringAttribute(instance: Instance, name: string): string
		local value = instance:GetAttribute(name)
		return if type(value) == "string" then value else ""
	end
	local function snapshot(): Rules.Snapshot
		local phase = Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE)
		return {
			runId = stringAttribute(player, "ActiveRunId"),
			active = Workspace:GetAttribute("RunState") == "Active",
			normal = phase == OPENING.PHASES.NORMAL_RUN,
			firstContact = phase == OPENING.PHASES.FIRST_CONTACT,
			recap = player:GetAttribute(HUDConfig.ATTRIBUTES.RECAP_VISIBLE) == true,
			day = numberAttribute(Workspace, "CurrentDay"),
			revision = numberAttribute(Workspace, OPENING.ATTRIBUTES.DAY_ONE_REVISION),
			startedAt = numberAttribute(Workspace, OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT),
			raidId = stringAttribute(Workspace, RAID.ATTRIBUTES.ID),
			raidNumber = numberAttribute(Workspace, RAID.ATTRIBUTES.NUMBER),
			raidActive = Workspace:GetAttribute(RAID.ATTRIBUTES.STATE) == RAID.STATES.ACTIVE,
			shotId = stringAttribute(player, CONFIG.SHOT_ATTRIBUTE),
			cutscene = player:GetAttribute(HUDConfig.ATTRIBUTES.RAID_CUTSCENE_ACTIVE) == true,
			-- RaidDirector sets these with CurrentDay in one frame; the refresh is deferred,
			-- so the banner reads them together.
			raidDay = numberAttribute(Workspace, RAID.WARNING.RAID_DAY_ATTRIBUTE_NAME) >= 1
				and numberAttribute(Workspace, RAID.WARNING.RAID_DAY_ATTRIBUTE_NAME)
					== numberAttribute(Workspace, "CurrentDay"),
			preRaidDay = Workspace:GetAttribute(RAID.WARNING.CYCLES_ATTRIBUTE_NAME) == 0,
		}
	end
	local state = Rules.New(snapshot())
	quietRaidId = stringAttribute(Workspace, RAID.ATTRIBUTES.ID)
	local function refresh(): ()
		if not alive then
			return
		end
		local s = snapshot()
		local endedShot = shownShotId ~= "" and s.shotId ~= shownShotId
		shownShotId = s.shotId
		local previousRun = state.runId
		local request = Rules.Step(state, s)
		if not s.active or s.recap or s.runId ~= previousRun then
			quietRaidId = s.raidId
			hide(true)
			return
		end
		if current and current.kind == "raid" and endedShot then
			hide(false)
		end
		if request then
			show(request)
		end
	end
	local queued = false
	local function queueRefresh(): ()
		if queued then
			return
		end
		queued = true
		task.defer(function(): ()
			queued = false
			refresh()
		end)
	end
	for _, name in
		{
			"CurrentDay",
			"RunState",
			OPENING.ATTRIBUTES.PHASE,
			OPENING.ATTRIBUTES.DAY_ONE_REVISION,
			OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT,
			RAID.ATTRIBUTES.ID,
			RAID.ATTRIBUTES.NUMBER,
			RAID.ATTRIBUTES.STATE,
		}
	do
		table.insert(connections, Workspace:GetAttributeChangedSignal(name):Connect(queueRefresh))
	end
	for _, name in
		{
			"ActiveRunId",
			HUDConfig.ATTRIBUTES.RECAP_VISIBLE,
			CONFIG.SHOT_ATTRIBUTE,
			HUDConfig.ATTRIBUTES.RAID_CUTSCENE_ACTIVE,
		}
	do
		table.insert(connections, player:GetAttributeChangedSignal(name):Connect(queueRefresh))
	end
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function(): ()
			if reduced() or (current and current.kind == "raid") then
				stopTyping(true)
				cancelTweens()
				if showing then
					settle()
				else
					group.Visible = false
				end
			end
		end)
	)
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	local function followPanel(): ()
		panelFocus.Visible = player:GetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN) ~= true
	end
	table.insert(connections, changed:Connect(layout))
	table.insert(connections, player:GetAttributeChangedSignal(HUDConfig.ATTRIBUTES.PANEL_OPEN):Connect(followPanel))
	layout()
	followPanel()
	refresh()
	return function(): ()
		announce(false)
		alive = false
		serial += 1
		stopTyping(true)
		cancelTweens()
		for _, connection in connections do
			connection:Disconnect()
		end
		gui:Destroy()
	end
end

return HUDBanner
