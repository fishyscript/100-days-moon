--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local HUDNotifications = require(ReplicatedStorage.Shared.UI.HUDNotifications)
local HUDMotion = require(script.Parent.HUDMotion)

type Controller = {
	GetRoot: () -> Frame?,
	IsGroupVisible: (HUDConfig.Group) -> boolean,
	RegisterPiece: (HUDConfig.Group, GuiObject, boolean?) -> () -> (),
	Changed: RBXScriptSignal,
}
type Row = {
	wrapper: Frame,
	clone: ImageLabel,
	label: TextLabel,
	mark: Frame,
	icon: ImageLabel,
	cloneSize: UDim2,
	labelSize: UDim2,
	markSize: UDim2,
	widthFactor: number,
	fitRevision: number,
	artistColor: Color3,
	textRevision: number,
	graphemes: number,
	typeRevision: number,
	typeThread: thread?,
	motionRevision: number,
	entering: boolean,
	exiting: boolean,
	dotShown: boolean,
	dotPopping: boolean,
	blinkPending: boolean,
	kind: string?,
	handles: { HUDMotion.Handle },
	-- An invisible button over a tappable pill (HUDNotifications.SetActivated).
	tapButton: TextButton?,
}

local CONFIG = HUDConfig.NOTIFICATIONS
local SPOTLIGHT = CONFIG.SPOTLIGHT
local PROBLEM_COLOR = Color3.fromRGB(CONFIG.PROBLEM_COLOR.R, CONFIG.PROBLEM_COLOR.G, CONFIG.PROBLEM_COLOR.B)
local NAMES = HUDConfig.NAMES
local localPlayer = Players.LocalPlayer
local HUDNotificationView = {}
local MOTION = HUDConfig.MOTION
local KIND_CUES = UIFeedbackConfig.NOTIFICATIONS.KIND_CUES
local KIND_PRIORITY = UIFeedbackConfig.NOTIFICATIONS.KIND_PRIORITY
local QUIET_KINDS = UIFeedbackConfig.NOTIFICATIONS.QUIET_KINDS

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function stopTyping(row: Row): ()
	row.typeRevision += 1
	if row.typeThread then
		task.cancel(row.typeThread)
		row.typeThread = nil
	end
end

local function graphemeCount(text: string): number
	local count = 0
	for _first, _last in utf8.graphemes(text) do
		count += 1
	end
	return count
end

function HUDNotificationView.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local holder: Frame? = nil
	local template: ImageLabel? = nil
	local templateLabel: TextLabel? = nil
	local templateMark: Frame? = nil
	local templateIcon: ImageLabel? = nil
	local layout: UIListLayout? = nil
	local originalSortOrder: Enum.SortOrder? = nil
	local rows: { [string]: Row } = {}
	-- The text revision each key last announced. A rebind or re-show of the same notice
	-- builds a new row for it, and that must not chime again; rows already waiting when the
	-- view binds are hydration and stay quiet.
	local announced: { [string]: number } = {}
	local hydrating = false
	local physicalRows = 0
	local latestNotices: { HUDNotifications.Notice } = {}
	local admissionThread: thread? = nil
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local unregister: (() -> ())? = nil
	local unsubscribe: (() -> ())? = nil
	local sizeConnection: RBXScriptConnection? = nil
	local generation = 0
	local bindQueued = false
	local reconcile: () -> ()
	local motion: HUDMotion.Scope? = nil
	local render: ({ HUDNotifications.Notice }) -> ()
	-- The tutorial step card on show: a copy of the row's pill, popped at the screen centre
	-- while the row itself stays hidden in its slot. New pills wait until it lands.
	type Spotlight = {
		key: string,
		row: Row,
		ghost: ImageLabel,
		handles: { HUDMotion.Handle },
		unregister: () -> (),
		sizeConnection: RBXScriptConnection?,
	}
	local spotlight: Spotlight? = nil
	-- Whether the group was on screen at the last reconcile; a return replays each row's entrance.
	local groupShown = false
	local spotlightRevisions: { [string]: number } = {}

	local function queueAdmission(): ()
		if admissionThread ~= nil or not alive then
			return
		end
		local rootGeneration = generation
		admissionThread = task.defer(function(): ()
			if not alive or generation ~= rootGeneration then
				return
			end
			admissionThread = nil
			if controller.IsGroupVisible("notifications") then
				render(latestNotices)
			end
		end)
	end

	-- A Problem dot blinks once it is on screen; a blink asked for earlier waits for the pop.
	local function blinkDot(row: Row): ()
		local scope = motion
		if scope == nil or not row.blinkPending or not row.dotShown or row.dotPopping then
			return
		end
		row.blinkPending = false
		if row.kind ~= "Problem" or scope:isReduced() then
			return
		end
		table.insert(
			row.handles,
			scope:play(row.icon, { ImageTransparency = 1 }, "NOTIFICATION_BLINK", {
				repeatCount = MOTION.NOTIFICATION_BLINK.REPEATS,
				reverses = true,
			})
		)
	end

	local function hideDot(row: Row): ()
		local scope = motion
		if scope == nil then
			return
		end
		row.dotShown = false
		row.dotPopping = false
		local scale = scope:scale(row.icon)
		scope:cancel(scale)
		scale.Scale = 0
	end

	-- The dot waits for its message to finish typing, then bounces in from its center (the
	-- artist's icon is center-anchored, so its UIScale grows outward from there).
	local function showDot(row: Row): ()
		local scope = motion
		if scope == nil or row.dotShown then
			return
		end
		row.dotShown = true
		row.dotPopping = true
		local revision, rootGeneration = row.motionRevision, generation
		local scale = scope:scale(row.icon)
		scope:cancel(scale)
		scale.Scale = 0
		table.insert(
			row.handles,
			scope:play(scale, { Scale = 1 }, "NOTIFICATION_DOT"):OnComplete(function(): ()
				if alive and generation == rootGeneration and row.motionRevision == revision then
					row.dotPopping = false
					blinkDot(row)
				end
			end)
		)
	end

	local function resumeTyping(row: Row): ()
		if row.typeThread ~= nil or row.entering or row.exiting or not controller.IsGroupVisible("notifications") then
			return
		end
		if row.label.MaxVisibleGraphemes == -1 then
			showDot(row)
			return
		end
		if localPlayer:GetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE) == true then
			stopTyping(row)
			row.label.MaxVisibleGraphemes = -1
			showDot(row)
			return
		end
		local revision, rootGeneration = row.typeRevision, generation
		local function step(): ()
			if not alive or rootGeneration ~= generation or revision ~= row.typeRevision then
				return
			end
			row.typeThread = nil
			if not controller.IsGroupVisible("notifications") then
				return
			end
			local nextCount = row.label.MaxVisibleGraphemes + 1
			row.label.MaxVisibleGraphemes = if nextCount >= row.graphemes then -1 else nextCount
			if row.label.MaxVisibleGraphemes ~= -1 then
				row.typeThread = task.delay(1 / CONFIG.TYPE_CHARS_PER_SECOND, step)
			else
				showDot(row)
			end
		end
		row.typeThread = task.delay(1 / CONFIG.TYPE_CHARS_PER_SECOND, step)
	end

	local function cancelRowMotion(row: Row): ()
		row.motionRevision += 1
		for _, handle in row.handles do
			handle:Cancel()
		end
		table.clear(row.handles)
	end

	-- Ends the step card's spotlight and shows the row in its slot with its full text.
	local function endSpotlight(): ()
		local current = spotlight
		if current == nil then
			return
		end
		spotlight = nil
		for _, handle in current.handles do
			handle:Cancel()
		end
		if current.sizeConnection then
			current.sizeConnection:Disconnect()
		end
		current.unregister()
		if motion then
			motion:forget(current.ghost)
		end
		current.ghost:Destroy()
		-- Releasing the hold republishes on the next resumption, which admits waiting pills.
		HUDNotifications.SetHold(false)
		local row = current.row
		if row.wrapper.Parent ~= nil and not row.exiting then
			row.clone.Visible = true
			stopTyping(row)
			row.label.MaxVisibleGraphemes = -1
			showDot(row)
		end
		queueAdmission()
	end

	-- `attempts` covers a wrapper the layout hasn't sized yet: try again next frame.
	local function startSpotlight(key: string, row: Row, attempts: number): ()
		local scope, root, source = motion, main, template
		if not controller.IsGroupVisible("notifications") then
			-- Hidden (a banner, a panel) before the pop: the render on return queues it again.
			if rows[key] == row then
				spotlightRevisions[key] = nil
			end
			return
		end
		if scope == nil or root == nil or source == nil or scope:isReduced() or rows[key] ~= row or row.exiting then
			return
		end
		local rootSize = root.AbsoluteSize
		local slotSize = row.wrapper.AbsoluteSize
		if rootSize.X <= 0 or rootSize.Y <= 0 or slotSize.X <= 0 or slotSize.Y <= 0 then
			if attempts > 0 then
				local rootGeneration = generation
				task.delay(0, function(): ()
					if alive and generation == rootGeneration then
						startSpotlight(key, row, attempts - 1)
					end
				end)
			end
			return
		end
		-- The artist's template has its authored transparencies; the row's own clone may be
		-- mid-fade from its entrance.
		local ghost = source:Clone()
		local ghostLabel = ghost:FindFirstChild(CONFIG.TEXT_NAME)
		local ghostMark = ghost:FindFirstChild(CONFIG.MARK_NAME)
		local ghostIcon = if ghostMark ~= nil then ghostMark:FindFirstChild(CONFIG.ICON_NAME) else nil
		if
			ghostLabel == nil
			or not ghostLabel:IsA("TextLabel")
			or ghostMark == nil
			or not ghostMark:IsA("Frame")
			or ghostIcon == nil
			or not ghostIcon:IsA("ImageLabel")
		then
			ghost:Destroy()
			return
		end
		local label: TextLabel, mark: Frame, icon: ImageLabel = ghostLabel, ghostMark, ghostIcon
		endSpotlight()
		-- Scale units against the HUD root, so a UIScale on the HUD can't skew the glide.
		local function slotRect(): (UDim2, UDim2)
			local size = row.wrapper.AbsoluteSize
			local rootNow = root.AbsoluteSize
			local center = row.wrapper.AbsolutePosition + size * 0.5 - root.AbsolutePosition
			return UDim2.fromScale(center.X / math.max(1, rootNow.X), center.Y / math.max(1, rootNow.Y)),
				UDim2.fromScale(size.X / math.max(1, rootNow.X), size.Y / math.max(1, rootNow.Y))
		end
		-- The copy matches the row's fitted widths, text and dot colour, shown in full at once.
		local function matchRow(): ()
			label.Text = row.label.Text
			label.MaxVisibleGraphemes = -1
			label.Size = row.label.Size
			mark.Size = row.mark.Size
			icon.ImageColor3 = row.icon.ImageColor3
		end
		matchRow()
		ghost.Name = SPOTLIGHT.GHOST_NAME
		ghost.Visible = true
		ghost.AnchorPoint = Vector2.new(0.5, 0.5)
		ghost.Position = UDim2.fromScale(0.5, SPOTLIGHT.CENTER_Y_SCALE)
		ghost.Size = select(2, slotRect())
		ghost.ZIndex = row.clone.ZIndex + SPOTLIGHT.Z_INDEX_BOOST
		-- A pill already widened for a long message can't grow past the screen.
		local popScale = math.max(1, math.min(SPOTLIGHT.SCALE, rootSize.X * SPOTLIGHT.MAX_WIDTH_SCALE / slotSize.X))
		local scale = Instance.new("UIScale")
		scale.Scale = 0
		scale.Parent = ghost
		ghost.Parent = root
		-- Registered with the notifications group, so the HUD keeps it shown (and hides it
		-- with the group) instead of treating it as a stray child of Main.
		local unregister = controller.RegisterPiece("notifications", ghost, true)
		row.clone.Visible = false
		local current: Spotlight = { key = key, row = row, ghost = ghost, handles = {}, unregister = unregister }
		spotlight = current
		HUDNotifications.SetHold(true)
		-- The row's width is fitted from measured text, which can land after the pop: follow it
		-- until the glide takes over.
		current.sizeConnection = row.wrapper:GetPropertyChangedSignal("AbsoluteSize"):Connect(function(): ()
			if spotlight == current then
				matchRow()
				ghost.Size = select(2, slotRect())
			end
		end)
		table.insert(current.handles, scope:play(scale, { Scale = popScale }, "NOTIFICATION_SPOTLIGHT_IN"))
		table.insert(
			current.handles,
			scope:after(MOTION.NOTIFICATION_SPOTLIGHT_IN.DURATION + SPOTLIGHT.HOLD_SECONDS, function(): ()
				if spotlight ~= current or not alive or row.wrapper.Parent == nil then
					return
				end
				local sizeConnection = current.sizeConnection
				if sizeConnection then
					sizeConnection:Disconnect()
					current.sizeConnection = nil
				end
				matchRow()
				local position, size = slotRect()
				table.insert(
					current.handles,
					scope:play(ghost, { Position = position, Size = size }, "NOTIFICATION_SPOTLIGHT_OUT")
				)
				table.insert(current.handles, scope:play(scale, { Scale = 1 }, "NOTIFICATION_SPOTLIGHT_OUT"))
				table.insert(
					current.handles,
					scope:after(MOTION.NOTIFICATION_SPOTLIGHT_OUT.DURATION, function(): ()
						if spotlight == current then
							endSpotlight()
						end
					end)
				)
			end)
		)
	end

	-- A new row's wrapper is laid out by the next frame; measure its slot after that.
	local function queueSpotlight(key: string, row: Row): ()
		local rootGeneration = generation
		task.delay(0, function(): ()
			if alive and generation == rootGeneration then
				startSpotlight(key, row, SPOTLIGHT.LAYOUT_RETRY_FRAMES)
			end
		end)
	end

	local function destroyRow(row: Row): ()
		if spotlight ~= nil and spotlight.row == row then
			endSpotlight()
		end
		cancelRowMotion(row)
		stopTyping(row)
		row.fitRevision += 1
		if motion then
			motion:forget(row.wrapper)
		end
		row.wrapper:Destroy()
		physicalRows -= 1
	end

	local function enterRow(row: Row): ()
		local scope = motion
		if scope == nil then
			return
		end
		cancelRowMotion(row)
		row.entering = true
		row.exiting = false
		local revision, rootGeneration = row.motionRevision, generation
		scope:captureGroup(row.clone)
		scope:capture(row.clone, { "Position" })
		row.clone.Position = scope:offset(UDim2.fromScale(0, 0), 0, -MOTION.NOTIFICATION_IN.OFFSET)
		scope:setFade(row.clone, 1)
		table.insert(row.handles, scope:play(row.clone, { Position = UDim2.fromScale(0, 0) }, "NOTIFICATION_IN"))
		table.insert(row.handles, scope:fade(row.clone, 0, "NOTIFICATION_IN"))
		-- Typing has its own deadline: a whole-HUD fade can supersede an individual
		-- transparency tween without leaving this row permanently marked entering.
		table.insert(
			row.handles,
			scope:after(MOTION.NOTIFICATION_IN.DURATION, function(): ()
				if not alive or generation ~= rootGeneration or row.motionRevision ~= revision then
					return
				end
				row.entering = false
				resumeTyping(row)
			end)
		)
		hideDot(row)
	end

	local function exitRow(key: string, row: Row): ()
		if row.exiting then
			return
		end
		if spotlight ~= nil and spotlight.row == row then
			endSpotlight()
		end
		cancelRowMotion(row)
		stopTyping(row)
		row.entering = false
		row.exiting = true
		local scope = motion
		if scope == nil then
			destroyRow(row)
			rows[key] = nil
			queueAdmission()
			return
		end
		local revision, rootGeneration = row.motionRevision, generation
		table.insert(
			row.handles,
			scope:play(row.clone, {
				Position = scope:offset(UDim2.fromScale(0, 0), 0, -MOTION.NOTIFICATION_OUT.OFFSET),
			}, "NOTIFICATION_OUT")
		)
		table.insert(row.handles, scope:fade(row.clone, 1, "NOTIFICATION_OUT"))
		table.insert(
			row.handles,
			scope:after(MOTION.NOTIFICATION_OUT.DURATION, function(): ()
				if alive and generation == rootGeneration and row.motionRevision == revision and rows[key] == row then
					rows[key] = nil
					destroyRow(row)
					queueAdmission()
				end
			end)
		)
	end

	-- The artist's pill reads small on PC and tiny on phones, so every pill is scaled up
	-- uniformly, and further when that still leaves it under the minimum on-screen height.
	local function sizeScale(): number
		local parent, source = holder, template
		if parent == nil or source == nil then
			return CONFIG.SIZE.SCALE
		end
		local base = parent.AbsoluteSize.Y * source.Size.Y.Scale + source.Size.Y.Offset
		if base <= 0 then
			return CONFIG.SIZE.SCALE
		end
		return math.max(CONFIG.SIZE.SCALE, CONFIG.SIZE.MIN_HEIGHT_PIXELS / base)
	end

	local function scaledSize(size: UDim2, widthFactor: number, scale: number): UDim2
		return UDim2.new(size.X.Scale * widthFactor * scale, size.X.Offset, size.Y.Scale * scale, size.Y.Offset)
	end

	-- The artist's pill is sized for short tips. Widen the pill and its text area to fit the
	-- message at the label's full height, keeping the dot's absolute size unchanged.
	local function fitRow(row: Row): ()
		local parent = holder
		local root = main
		if parent == nil or root == nil then
			return
		end
		row.fitRevision += 1
		local revision = row.fitRevision
		local scale = sizeScale()
		row.wrapper.Size = scaledSize(row.cloneSize, row.widthFactor, scale)
		local text = row.label.Text
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.Font = row.label.FontFace
		params.Size = math.max(1, math.floor(row.label.AbsoluteSize.Y * CONFIG.FIT.TEXT_HEIGHT_RATIO))
		params.Width = CONFIG.FIT.MEASURE_WIDTH_PIXELS
		task.defer(function(): ()
			local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
			if not ok or not alive or revision ~= row.fitRevision or row.wrapper.Parent ~= parent then
				return
			end
			local baseWidth = parent.AbsoluteSize.X * row.cloneSize.X.Scale * scale
			if baseWidth <= 0 then
				return
			end
			local labelBase = baseWidth * row.labelSize.X.Scale
			local needed = (bounds :: Vector2).X * (1 + CONFIG.FIT.PADDING_RATIO)
			local maxFactor = math.max(1, root.AbsoluteSize.X * CONFIG.FIT.MAX_WIDTH_SCALE / baseWidth)
			local factor = math.clamp(1 + math.max(0, needed - labelBase) / baseWidth, 1, maxFactor)
			local cloneSize, labelSize, markSize = row.cloneSize, row.labelSize, row.markSize
			row.widthFactor = factor
			row.wrapper.Size = scaledSize(cloneSize, factor, scale)
			row.label.Size = UDim2.new(
				(labelSize.X.Scale + factor - 1) / factor,
				labelSize.X.Offset,
				labelSize.Y.Scale,
				labelSize.Y.Offset
			)
			row.mark.Size = UDim2.new(markSize.X.Scale / factor, markSize.X.Offset, markSize.Y.Scale, markSize.Y.Offset)
		end)
	end

	render = function(notices: { HUDNotifications.Notice }): ()
		local parent, source = holder, template
		if not alive or parent == nil or source == nil then
			return
		end
		latestNotices = notices
		local now = os.clock()
		local cueKind: string? = nil
		local retained: { [string]: boolean } = {}
		for _, notice in notices do
			if notice.expiresAt == nil or notice.expiresAt > now then
				retained[notice.key] = true
			end
		end
		for key, row in rows do
			if not retained[key] then
				exitRow(key, row)
			end
		end
		for _, notice in notices do
			if not retained[notice.key] then
				continue
			end
			local row = rows[notice.key]
			local isNew = row == nil
			if row == nil then
				-- Exiting pills still occupy a visible slot until their animation lands.
				-- Admit only the newest current snapshot once an exit frees a slot.
				if physicalRows >= CONFIG.MAX_VISIBLE then
					continue
				end
				-- New pills wait while a step card is centred; its landing re-renders.
				if spotlight ~= nil and spotlight.key ~= notice.key then
					continue
				end
				local clone = source:Clone()
				local label = clone:FindFirstChild(CONFIG.TEXT_NAME) :: TextLabel
				local mark = clone:FindFirstChild(CONFIG.MARK_NAME) :: Frame
				local icon = mark:FindFirstChild(CONFIG.ICON_NAME) :: ImageLabel
				clone.Name = notice.key
				clone.Visible = true
				-- The runtime wrapper participates in UIListLayout; the cloned artwork can
				-- then slide without the layout overwriting its animated Position.
				local wrapper = Instance.new("Frame")
				wrapper.Name = notice.key
				wrapper.BackgroundTransparency = 1
				wrapper.BorderSizePixel = 0
				wrapper.Size = scaledSize(clone.Size, 1, sizeScale())
				wrapper.Position = clone.Position
				wrapper.AnchorPoint = clone.AnchorPoint
				wrapper.ZIndex = clone.ZIndex
				row = {
					wrapper = wrapper,
					clone = clone,
					label = label,
					mark = mark,
					icon = icon,
					cloneSize = clone.Size,
					labelSize = label.Size,
					markSize = mark.Size,
					widthFactor = 1,
					fitRevision = 0,
					artistColor = icon.ImageColor3,
					textRevision = 0,
					graphemes = 0,
					typeRevision = 0,
					typeThread = nil,
					motionRevision = 0,
					entering = true,
					exiting = false,
					dotShown = false,
					dotPopping = false,
					blinkPending = false,
					kind = nil,
					handles = {},
					tapButton = nil,
				}
				rows[notice.key] = row
				physicalRows += 1
				clone.AnchorPoint = Vector2.zero
				clone.Position = UDim2.fromScale(0, 0)
				clone.Size = UDim2.fromScale(1, 1)
				clone.Parent = wrapper
				wrapper.Parent = parent
			end
			row.clone.LayoutOrder = -notice.order
			row.wrapper.LayoutOrder = -notice.order
			row.icon.ImageColor3 = if notice.kind == "Problem" then PROBLEM_COLOR else row.artistColor
			local previousRevision = row.textRevision
			if row.textRevision ~= notice.textRevision then
				stopTyping(row)
				row.textRevision = notice.textRevision
				row.label.Text = notice.text
				row.graphemes = graphemeCount(notice.text)
				row.label.MaxVisibleGraphemes = if notice.instant
						or localPlayer:GetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE) == true
						or row.graphemes == 0
					then -1
					else 0
				if row.label.MaxVisibleGraphemes == 0 then
					hideDot(row)
				end
				fitRow(row)
			end
			-- A row still sliding out that a fresh Show brings back is a new notice too.
			if (isNew or row.exiting) and announced[notice.key] ~= notice.textRevision then
				announced[notice.key] = notice.textRevision
				local quiet = QUIET_KINDS[notice.key]
				if
					not (quiet and quiet[notice.kind])
					and KIND_CUES[notice.kind] ~= nil
					and (cueKind == nil or (KIND_PRIORITY[notice.kind] or 0) > (KIND_PRIORITY[cueKind] or 0))
				then
					cueKind = notice.kind
				end
			end
			if isNew or row.exiting then
				enterRow(row)
			end
			if spotlight ~= nil and spotlight.row == row then
				local ghostLabel = spotlight.ghost:FindFirstChild(CONFIG.TEXT_NAME)
				if ghostLabel ~= nil and ghostLabel:IsA("TextLabel") then
					ghostLabel.Text = notice.text
				end
			end
			if notice.spotlight and not notice.instant and spotlightRevisions[notice.key] ~= notice.textRevision then
				spotlightRevisions[notice.key] = notice.textRevision
				queueSpotlight(notice.key, row)
			end
			local scope = motion
			if scope then
				if notice.kind == "Problem" and row.kind ~= "Problem" and not scope:isReduced() then
					row.blinkPending = true
				elseif notice.kind ~= "Problem" and row.kind == "Problem" then
					row.blinkPending = false
					scope:cancel(row.icon)
					scope:restoreGroup(row.icon)
				end
				if notice.instant and previousRevision ~= 0 and previousRevision ~= notice.textRevision then
					local scale = scope:scale(row.label)
					scope:cancel(scale)
					scale.Scale = 1
					table.insert(
						row.handles,
						scope:play(
							scale,
							{ Scale = MOTION.NOTIFICATION_UPDATE.SCALE },
							"NOTIFICATION_UPDATE",
							{ reverses = true }
						)
					)
				end
			end
			if notice.tappable and row.tapButton == nil then
				local tap = CONFIG.TAP
				local button = Instance.new("TextButton")
				button.Name = tap.BUTTON_NAME
				button.Text = ""
				button.AutoButtonColor = false
				button.Selectable = false
				button.BackgroundTransparency = 1
				button.BorderSizePixel = 0
				button.AnchorPoint = Vector2.new(0.5, 0.5)
				button.Position = UDim2.fromScale(0.5, 0.5)
				button.Size = UDim2.new(1, tap.PAD_PIXELS * 2, 1, tap.PAD_PIXELS * 2)
				button.ZIndex = row.clone.ZIndex + tap.Z_OFFSET
				local key = notice.key
				button.Activated:Connect(function(): ()
					HUDNotifications.Activate(key)
				end)
				button.Parent = row.wrapper
				row.tapButton = button
			elseif not notice.tappable then
				local stale = row.tapButton
				if stale then
					stale:Destroy()
					row.tapButton = nil
				end
			end
			row.kind = notice.kind
			resumeTyping(row)
			blinkDot(row)
		end
		local cue = if cueKind then KIND_CUES[cueKind] else nil
		if cue and not hydrating then
			SoundCues.play(cue)
		end
	end

	local function unbind(): ()
		endSpotlight()
		generation += 1
		bindQueued = false
		if admissionThread then
			task.cancel(admissionThread)
			admissionThread = nil
		end
		latestNotices = {}
		if unsubscribe then
			unsubscribe()
			unsubscribe = nil
		end
		if unregister then
			unregister()
			unregister = nil
		end
		if sizeConnection then
			sizeConnection:Disconnect()
			sizeConnection = nil
		end
		for _, row in rows do
			destroyRow(row)
		end
		table.clear(rows)
		if motion then
			motion:destroy()
			motion = nil
		end
		if layout and originalSortOrder then
			layout.SortOrder = originalSortOrder
		end
		layout, originalSortOrder = nil, nil
		holder, template, templateLabel, templateMark, templateIcon = nil, nil, nil, nil, nil
	end

	local function bind(root: Frame): ()
		local candidate = root:FindFirstChild(NAMES.NOTIFICATIONS)
		if candidate == nil or not candidate:IsA("Frame") then
			return
		end
		candidate.Visible = false
		local source = candidate:FindFirstChild(NAMES.NOTIFICATION_TEMPLATE)
		if source == nil or not source:IsA("ImageLabel") then
			return
		end
		source.Visible = false
		local label = source:FindFirstChild(CONFIG.TEXT_NAME)
		local mark = source:FindFirstChild(CONFIG.MARK_NAME)
		local icon = if mark then mark:FindFirstChild(CONFIG.ICON_NAME) else nil
		if
			label == nil
			or not label:IsA("TextLabel")
			or mark == nil
			or not mark:IsA("Frame")
			or icon == nil
			or not icon:IsA("ImageLabel")
		then
			return
		end
		holder, template, templateLabel, templateMark, templateIcon = candidate, source, label, mark, icon
		motion = HUDMotion.new(root, localPlayer)
		local list = candidate:FindFirstChildOfClass("UIListLayout")
		if list then
			layout = list
			originalSortOrder = list.SortOrder
			list.SortOrder = Enum.SortOrder.LayoutOrder
		end
		-- Pixel widths change with the screen (rotation, window resize); refit every row.
		sizeConnection = candidate:GetPropertyChangedSignal("AbsoluteSize"):Connect(function(): ()
			for _, row in rows do
				fitRow(row)
			end
		end)
		unregister = controller.RegisterPiece("notifications", candidate)
		groupShown = controller.IsGroupVisible("notifications")
		hydrating = true
		unsubscribe = HUDNotifications.Bind(render, controller.IsGroupVisible("notifications"))
		hydrating = false
	end

	local function structureChanged(instance: Instance): ()
		if not alive or bindQueued then
			return
		end
		local parent = instance.Parent
		local relevant = instance == holder
			or instance == layout
			or instance == template
			or instance == templateLabel
			or instance == templateMark
			or instance == templateIcon
			or (parent == main and instance.Name == NAMES.NOTIFICATIONS)
			or (parent ~= nil and parent.Parent == main and parent.Name == NAMES.NOTIFICATIONS and instance:IsA(
				"UIListLayout"
			))
			or (parent ~= nil and parent.Parent == main and parent.Name == NAMES.NOTIFICATIONS and instance.Name == NAMES.NOTIFICATION_TEMPLATE)
			or (template ~= nil and instance:IsDescendantOf(template))
			or (parent ~= nil and parent.Name == NAMES.NOTIFICATION_TEMPLATE and parent.Parent ~= nil and parent.Parent.Parent == main)
			or (
				parent ~= nil
				and parent.Name == CONFIG.MARK_NAME
				and parent.Parent ~= nil
				and parent.Parent.Name == NAMES.NOTIFICATION_TEMPLATE
				and parent.Parent.Parent ~= nil
				and parent.Parent.Parent.Parent == main
			)
		if not relevant then
			return
		end
		bindQueued = true
		local expected = generation
		task.defer(function(): ()
			if not alive or generation ~= expected then
				return
			end
			unbind()
			reconcile()
		end)
	end

	reconcile = function(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		if root ~= main then
			disconnectAll(rootConnections)
			unbind()
			main = root
			if root then
				table.insert(rootConnections, root.DescendantAdded:Connect(structureChanged))
				table.insert(rootConnections, root.DescendantRemoving:Connect(structureChanged))
			end
		end
		if holder == nil and root then
			bind(root)
		else
			local shown = holder ~= nil and controller.IsGroupVisible("notifications")
			-- The group faded out as a whole (a banner, a panel); its rows come back one by one.
			local returning = shown and not groupShown
			groupShown = shown
			HUDNotifications.SetVisible(shown)
			for _, row in rows do
				if not shown then
					stopTyping(row)
				elseif returning and not row.exiting and row.clone.Visible then
					enterRow(row)
				else
					resumeTyping(row)
				end
			end
		end
	end

	table.insert(connections, controller.Changed:Connect(reconcile))
	table.insert(
		connections,
		localPlayer:GetAttributeChangedSignal(CONFIG.REDUCED_MOTION_ATTRIBUTE):Connect(function(): ()
			if localPlayer:GetAttribute(CONFIG.REDUCED_MOTION_ATTRIBUTE) == true then
				for _, row in rows do
					stopTyping(row)
					row.label.MaxVisibleGraphemes = -1
					resumeTyping(row)
				end
			end
		end)
	)
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main = nil
	end
end

return HUDNotificationView
