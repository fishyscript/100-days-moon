--!strict

-- The countdown to the next day, top left of the HUD. It counts down from the server's
-- DayEndsAt against the synced server clock, waking once per shown second (never per frame),
-- and shows with the day counter: the same reveal rule, and the HUD's "clock" group, which has
-- the day group's stage rules and arrival.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local DayClockRules = require(ReplicatedStorage.Shared.Modules.DayClockRules)
local RaidWarningRules = require(ReplicatedStorage.Shared.Modules.RaidWarningRules)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local HUDMotion = require(script.Parent.HUDMotion)

type Controller = {
	GetRoot: () -> Frame?,
	RegisterPiece: (HUDConfig.Group, GuiObject) -> () -> (),
	Changed: RBXScriptSignal,
}

type View = {
	holder: Frame,
	timeLabel: TextLabel,
	-- The small title over the time ("NEXT DAY", or "RAID IN" on the day before a raid).
	title: TextLabel?,
	-- Built here, so destroyed on unbind; an artist frame only gets its text restored.
	built: boolean,
	originalText: string,
	originalTitle: string,
	originalColor: Color3,
	-- "normal", "raidNext" (the day before a raid) or "paused" (a raid is running).
	titleMode: string,
	motion: HUDMotion.Motion,
}

local CONFIG = HUDConfig.DAY_CLOCK
local DAY = HUDConfig.DAY
local TICK = HUDConfig.MOTION.CLOCK_TICK
local OPENING = GameConfig.RUN_OPENING
local WARNING = GameConfig.RAIDS.WARNING
local PRESENTATION = GameConfig.ONBOARDING_PRESENTATION
local localPlayer = Players.LocalPlayer
local HUDClock = {}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function getDayLength(): number
	local length = Workspace:GetAttribute(CONFIG.DAY_LENGTH_ATTRIBUTE)
	return if isFiniteNumber(length) and length > 0 then length else GameConfig.RUN.DAY_LENGTH_SECONDS
end

-- Infinite runs count past day 100 (docs/specs/infinite-mode.md).
local function getMaxDay(): number
	return if Workspace:GetAttribute(GameConfig.RUN.MODE_ATTRIBUTE) == GameConfig.RUN.MODES.INFINITE
		then GameConfig.INFINITE_MODE.MAX_DAY
		else GameConfig.RUN.TOTAL_DAYS_TO_WIN
end

local function getCurrentDay(): number
	local day = Workspace:GetAttribute(DAY.CURRENT_DAY_ATTRIBUTE)
	return if isFiniteNumber(day) then math.clamp(math.floor(day), DAY.FIRST_DAY, getMaxDay()) else DAY.FIRST_DAY
end

local function copyStyle(label: TextLabel, source: Instance?, weight: Enum.FontWeight): ()
	if source and source:IsA("TextLabel") then
		label.FontFace = source.FontFace
		label.TextColor3 = source.TextColor3
		label.TextStrokeColor3 = source.TextStrokeColor3
		label.ZIndex = source.ZIndex
	else
		label.FontFace = Font.new(CONFIG.FALLBACK_FONT, weight)
		local color = CONFIG.FALLBACK_COLOR
		label.TextColor3 = Color3.fromRGB(color.R, color.G, color.B)
	end
	label.TextStrokeTransparency = 1
end

local function newLabel(name: string, parent: Frame, top: number, height: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Position = UDim2.fromScale(0, top)
	label.Size = UDim2.fromScale(1, height)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

-- Two lines in the day counter's style: a small title over a large m:ss time.
local function build(root: Frame): (Frame, TextLabel)
	local days = root:FindFirstChild(DAY.NAME)
	local holder = Instance.new("Frame")
	holder.Name = CONFIG.NAME
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.AnchorPoint = Vector2.zero
	holder.Position = UDim2.fromScale(CONFIG.POSITION_X_SCALE, CONFIG.POSITION_Y_SCALE)
	-- RelativeYY sizes both axes from Main's height, so the shape holds on every screen.
	holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
	holder.Size = UDim2.fromScale(CONFIG.HEIGHT_SCALE * CONFIG.ASPECT_RATIO, CONFIG.HEIGHT_SCALE)
	holder.Visible = false
	if days and days:IsA("GuiObject") then
		holder.ZIndex = days.ZIndex
	end
	local title = newLabel(CONFIG.TITLE_NAME, holder, 0, CONFIG.TITLE_SHARE)
	title.Text = CONFIG.TITLE_TEXT
	copyStyle(title, if days then days:FindFirstChild(CONFIG.STYLE_TITLE_NAME) else nil, Enum.FontWeight.Regular)
	local timeLabel = newLabel(CONFIG.TIME_NAME, holder, CONFIG.TITLE_SHARE, 1 - CONFIG.TITLE_SHARE)
	timeLabel.Text = ""
	copyStyle(timeLabel, if days then days:FindFirstChild(DAY.NUMBER_NAME) else nil, Enum.FontWeight.Heavy)
	holder.Parent = root
	return holder, timeLabel
end

function HUDClock.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local view: View? = nil
	local unregister: (() -> ())? = nil
	local lastSeconds: number? = nil
	local warnedIncomplete = false
	local wakeRevision = 0
	local wakeThread: thread? = nil
	local connections: { RBXScriptConnection } = {}
	local bindingConnections: { RBXScriptConnection } = {}
	local reconcile: () -> ()

	local function cancelWake(): ()
		wakeRevision += 1
		if wakeThread then
			task.cancel(wakeThread)
			wakeThread = nil
		end
	end

	local function pulse(current: View): ()
		if current.motion:isReduced() then
			return
		end
		local scale = current.motion:scale(current.timeLabel)
		current.motion:cancel(scale)
		scale.Scale = 1
		current.motion:play(scale, { Scale = TICK.SCALE }, "CLOCK_TICK", { reverses = true })
	end

	local function update(): ()
		local current = view
		if not alive or current == nil then
			return
		end
		cancelWake()
		local now = Workspace:GetServerTimeNow()
		local endsAt = Workspace:GetAttribute(CONFIG.DAY_ENDS_AT_ATTRIBUTE)
		local dayLength = getDayLength()
		local seconds = DayClockRules.GetSecondsShown(endsAt, now, dayLength, CONFIG.SKEW_SECONDS)
		-- A raid stops the day: show the time it stopped at.
		local paused = Workspace:GetAttribute(CONFIG.DAY_PAUSED_ATTRIBUTE) == true
		if paused then
			local frozen = Workspace:GetAttribute(CONFIG.DAY_TIME_REMAINING_ATTRIBUTE)
			seconds = if isFiniteNumber(frozen) then math.clamp(math.floor(frozen :: number), 0, dayLength) else nil
		end
		local day = getCurrentDay()
		local phase = Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE)
		local completedAt = localPlayer:GetAttribute(PRESENTATION.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME)
		local counterShown = RunOpeningPresentationRules.ShouldShowDayCounter(
			phase,
			Workspace:GetAttribute(OPENING.ATTRIBUTES.DAY_ONE_REVISION),
			localPlayer:GetAttribute(PRESENTATION.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME),
			completedAt,
			now,
			day
		)
		local show = seconds ~= nil and counterShown
		-- The day before a raid counts down to the raid, in red; during the raid it reads RAID.
		local titleMode = if paused
			then "paused"
			elseif RaidWarningRules.IsRaidNext(Workspace:GetAttribute(WARNING.CYCLES_ATTRIBUTE_NAME)) then "raidNext"
			else "normal"
		if titleMode ~= current.titleMode then
			current.titleMode = titleMode
			if current.title then
				current.title.Text = if titleMode == "paused"
					then CONFIG.PAUSED_TITLE_TEXT
					elseif titleMode == "raidNext" then CONFIG.RAID_TITLE_TEXT
					else current.originalTitle
			end
			local red = CONFIG.RAID_COLOR
			current.timeLabel.TextColor3 = if titleMode ~= "normal"
				then Color3.fromRGB(red.R, red.G, red.B)
				else current.originalColor
		end
		if seconds then
			local text = DayClockRules.Format(seconds)
			if current.timeLabel.Text ~= text then
				current.timeLabel.Text = text
				if
					show
					and lastSeconds ~= nil
					and seconds < lastSeconds
					and DayClockRules.ShouldPulse(seconds, CONFIG.FINAL_SECONDS)
				then
					pulse(current)
				end
			end
		end
		lastSeconds = seconds
		if show and unregister == nil then
			unregister = controller.RegisterPiece("clock", current.holder)
		elseif not show and unregister then
			unregister()
			unregister = nil
		end

		local nextWake = if seconds and not paused
			then DayClockRules.GetWaitSeconds(endsAt :: number, now, CONFIG.MIN_WAIT_SECONDS, dayLength)
			else nil
		-- Day one's counter waits out its reveal delay; wake when it's due so both arrive together.
		if seconds and not counterShown and phase == OPENING.PHASES.NORMAL_RUN and isFiniteNumber(completedAt) then
			local untilReveal = (completedAt :: number) + PRESENTATION.DAY_COUNTER_DELAY_SECONDS - now
			if untilReveal > 0 then
				nextWake = math.min(nextWake or math.huge, math.max(CONFIG.MIN_WAIT_SECONDS, untilReveal))
			end
		end
		if nextWake then
			local expected = wakeRevision
			wakeThread = task.delay(nextWake, function(): ()
				if alive and wakeRevision == expected then
					wakeThread = nil
					update()
				end
			end)
		end
	end

	local function unbind(): ()
		cancelWake()
		disconnectAll(bindingConnections)
		if unregister then
			unregister()
			unregister = nil
		end
		local current = view
		view = nil
		lastSeconds = nil
		if current then
			current.motion:destroy()
			if current.built then
				current.holder:Destroy()
			else
				current.timeLabel.Text = current.originalText
				current.timeLabel.TextColor3 = current.originalColor
				if current.title then
					current.title.Text = current.originalTitle
				end
			end
		end
	end

	local function bind(root: Frame): ()
		local holder: Frame? = nil
		local timeLabel: TextLabel? = nil
		local built = false
		local authored = root:FindFirstChild(CONFIG.NAME)
		if authored then
			-- An artist frame still being built: a second clock beside it would duplicate the name.
			local label = if authored:IsA("Frame") then authored:FindFirstChild(CONFIG.TIME_NAME) else nil
			if label == nil or not label:IsA("TextLabel") then
				if not warnedIncomplete then
					warnedIncomplete = true
					warn(CONFIG.INCOMPLETE_WARNING)
				end
				return
			end
			local frame = authored :: Frame
			holder, timeLabel = frame, label
			frame.Visible = false
		else
			holder, timeLabel = build(root)
			built = true
		end
		local frame, label = holder :: Frame, timeLabel :: TextLabel
		local titleCandidate = frame:FindFirstChild(CONFIG.TITLE_NAME)
		local title: TextLabel? = if titleCandidate ~= nil and titleCandidate:IsA("TextLabel")
			then titleCandidate
			else nil
		view = {
			holder = frame,
			timeLabel = label,
			title = title,
			built = built,
			originalText = label.Text,
			originalTitle = if title then title.Text else CONFIG.TITLE_TEXT,
			originalColor = label.TextColor3,
			titleMode = "normal",
			motion = HUDMotion.new(root, localPlayer),
		}
		for _, attribute in
			{
				CONFIG.DAY_ENDS_AT_ATTRIBUTE,
				CONFIG.DAY_LENGTH_ATTRIBUTE,
				DAY.CURRENT_DAY_ATTRIBUTE,
				OPENING.ATTRIBUTES.PHASE,
				OPENING.ATTRIBUTES.DAY_ONE_REVISION,
				WARNING.CYCLES_ATTRIBUTE_NAME,
				CONFIG.DAY_PAUSED_ATTRIBUTE,
				CONFIG.DAY_TIME_REMAINING_ATTRIBUTE,
			}
		do
			table.insert(bindingConnections, Workspace:GetAttributeChangedSignal(attribute):Connect(update))
		end
		for _, attribute in
			{ PRESENTATION.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME, PRESENTATION.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME }
		do
			table.insert(bindingConnections, localPlayer:GetAttributeChangedSignal(attribute):Connect(update))
		end
		-- Rebuild if the frame or its time label leaves Main; the HUD reloads replace Main itself.
		local function lost(): ()
			if alive and view and view.holder == frame and not label:IsDescendantOf(root) then
				unbind()
				task.defer(reconcile)
			end
		end
		table.insert(bindingConnections, frame.AncestryChanged:Connect(lost))
		table.insert(bindingConnections, label.AncestryChanged:Connect(lost))
		update()
	end

	reconcile = function(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		if main ~= root then
			unbind()
			main = root
		end
		if view == nil and root then
			bind(root)
		end
	end

	table.insert(connections, controller.Changed:Connect(reconcile))
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		unbind()
		main = nil
	end
end

return HUDClock
