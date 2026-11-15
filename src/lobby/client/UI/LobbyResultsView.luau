--!strict
-- Draws the run results card in StarterGui.LobbyResultsUI (docs/systems/LobbyResults.md):
-- the game's white panel (HUD.ResultsDimF and HUD.ResultsF, copied from the game place)
-- filled from the saved run recap. Part names, copy, sizes and opening motion follow
-- HUDResults (docs/specs/end-of-run-results.md), without its banner and countdown.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local LobbyResultsConfig = require(ReplicatedStorage.Shared.Config.LobbyResultsConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local PendingRecapStore = require(ReplicatedStorage.Shared.UI.Foundation.PendingRecapStore)

local RESULTS = HUDConfig.RESULTS
local MOTION = HUDConfig.MOTION
local CONFIG = LobbyResultsConfig
local STATES = FoundationNetwork.PendingRunRecapState
local RESULT = FoundationNetwork.RunResult
local GAMEPAD_INPUTS = {
	[Enum.UserInputType.Gamepad1] = true,
	[Enum.UserInputType.Gamepad2] = true,
	[Enum.UserInputType.Gamepad3] = true,
	[Enum.UserInputType.Gamepad4] = true,
	[Enum.UserInputType.Gamepad5] = true,
	[Enum.UserInputType.Gamepad6] = true,
	[Enum.UserInputType.Gamepad7] = true,
	[Enum.UserInputType.Gamepad8] = true,
}

export type Model = {
	title: string,
	subtitle: string,
	-- In LobbyResultsConfig.ROWS order.
	values: { string },
	-- The line under the stats: index entries this run added, if any.
	note: string?,
	-- The red "Saving Failed — Retrying" line, in the note's place.
	retrying: boolean,
	button: string,
	enabled: boolean,
}

export type View = {
	Render: (self: View, model: Model?) -> (),
	IsShown: (self: View) -> boolean,
	Destroy: (self: View) -> (),
}

type MotionSpec = { DURATION: number, STYLE: string, DIRECTION: string }
-- A GuiObject's authored transparencies, which every fade scales toward 1.
type Fade = { object: GuiObject, rest: { [string]: number } }
type Row = {
	frame: GuiObject,
	value: TextLabel,
	mark: ImageLabel,
	caps: { UITextSizeConstraint },
	fades: { Fade },
}

local LobbyResultsView = {}

local function whole(value: number): number
	return if value == value and math.abs(value) < math.huge then math.max(0, math.floor(value)) else 0
end

local function integer(value: number): string
	local reversed = string.reverse(string.format("%.0f", whole(value)))
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1,")
	local trimmed = string.gsub(grouped, ",$", "")
	return string.reverse(trimmed)
end

function LobbyResultsView.Model(snapshot: PendingRecapStore.Snapshot?, acknowledging: boolean): Model?
	if snapshot == nil or snapshot.state == STATES.Hidden then
		return nil
	end
	local day = whole(snapshot.dayReached)
	local won = snapshot.result == RESULT.Won
	-- Only an infinite run wins past the last day, and it reports the day it ended on.
	local infinite = won and day > GameConfig.RUN.TOTAL_DAYS_TO_WIN
	local ready = snapshot.state == STATES.Ready
	local retrying = snapshot.state == STATES.Failed
	local entries = whole(snapshot.newIndexEntries)
	return {
		title = if infinite
			then RESULTS.TITLE_INFINITE
			elseif won then RESULTS.TITLE_WON
			elseif snapshot.result == RESULT.Departed then CONFIG.TITLE_DEPARTED
			else RESULTS.TITLE_LOST,
		subtitle = if infinite
			then string.format(RESULTS.SUBTITLE_INFINITE, day)
			elseif won then RESULTS.SUBTITLE_WON
			else string.format(RESULTS.SUBTITLE_LOST, day),
		values = {
			integer(snapshot.astronautsRescued),
			integer(snapshot.enemiesDefeated),
			string.format(RESULTS.EARNED_FORMAT, integer(snapshot.starDustEarned)),
			integer(snapshot.starDustBalance),
		},
		note = if entries == 1
			then IndexConfig.COPY.RECAP_NEW_ENTRY
			elseif entries > 1 then string.format(IndexConfig.COPY.RECAP_NEW_ENTRIES, entries)
			else nil,
		retrying = retrying,
		button = if retrying
			then RESULTS.RETRYING
			elseif ready and not acknowledging then CONFIG.CONTINUE
			else CONFIG.SAVING,
		enabled = ready and not acknowledging,
	}
end

local function find(parent: Instance?, name: string): Instance?
	return if parent then parent:FindFirstChild(name) else nil
end

local function transparencyProperties(object: GuiObject): { string }
	if object:IsA("TextLabel") or object:IsA("TextButton") then
		return { "BackgroundTransparency", "TextTransparency", "TextStrokeTransparency" }
	elseif object:IsA("ImageLabel") or object:IsA("ImageButton") then
		return { "BackgroundTransparency", "ImageTransparency" }
	end
	return { "BackgroundTransparency" }
end

local function captureFades(root: Instance): { Fade }
	local fades: { Fade } = {}
	local parts = root:GetDescendants()
	table.insert(parts, 1, root)
	for _, part in parts do
		if part:IsA("GuiObject") then
			local rest: { [string]: number } = {}
			local visible = false
			for _, property in transparencyProperties(part) do
				local value = (part :: any)[property] :: number
				if value < 1 then
					rest[property], visible = value, true
				end
			end
			if visible then
				table.insert(fades, { object = part, rest = rest })
			end
		end
	end
	return fades
end

-- Alpha 0 is the authored look and 1 is invisible.
local function fadeGoal(fade: Fade, alpha: number): { [string]: any }
	local goal: { [string]: any } = {}
	for property, rest in fade.rest do
		goal[property] = rest + (1 - rest) * alpha
	end
	return goal
end

local function tweenInfo(spec: MotionSpec, delaySeconds: number?): TweenInfo
	return TweenInfo.new(
		spec.DURATION,
		(Enum.EasingStyle :: any)[spec.STYLE],
		(Enum.EasingDirection :: any)[spec.DIRECTION],
		0,
		false,
		delaySeconds or 0
	)
end

type Parts = {
	dim: Frame,
	panel: Frame,
	stats: Instance,
	template: GuiObject,
	title: TextLabel,
	subtitle: TextLabel,
	note: TextLabel,
	status: TextLabel,
	statusMark: ImageLabel,
	button: GuiButton,
	buttonText: TextLabel,
}

local function findParts(gui: Instance): Parts?
	local dim, panel = find(gui, RESULTS.DIM_NAME), find(gui, RESULTS.PANEL_NAME)
	local holder = find(panel, "Holder")
	local top, stats = find(holder, "Top"), find(holder, "StatsH")
	local template = find(stats, "StatH")
	local title, subtitle = find(top, "T"), find(top, "SubT")
	local note, status = find(holder, "CrewT"), find(holder, "StatusT")
	local statusMark = find(status, "MarkH")
	local button = find(find(holder, "BottomH"), "ReturnB")
	local buttonText = find(button, "T")
	local rowLabel, rowValue, rowMark = find(template, "T"), find(template, "ValueT"), find(template, "MarkH")
	if
		dim
		and dim:IsA("Frame")
		and panel
		and panel:IsA("Frame")
		and stats
		and template
		and template:IsA("GuiObject")
		and title
		and title:IsA("TextLabel")
		and subtitle
		and subtitle:IsA("TextLabel")
		and note
		and note:IsA("TextLabel")
		and status
		and status:IsA("TextLabel")
		and statusMark
		and statusMark:IsA("ImageLabel")
		and button
		and button:IsA("GuiButton")
		and buttonText
		and buttonText:IsA("TextLabel")
		and rowLabel
		and rowLabel:IsA("TextLabel")
		and rowValue
		and rowValue:IsA("TextLabel")
		and rowMark
		and rowMark:IsA("ImageLabel")
	then
		return {
			dim = dim,
			panel = panel,
			stats = stats,
			template = template,
			title = title,
			subtitle = subtitle,
			note = note,
			status = status,
			statusMark = statusMark,
			button = button,
			buttonText = buttonText,
		}
	end
	return nil
end

-- True when the ScreenGui has every part the card needs.
function LobbyResultsView.IsComplete(gui: Instance): boolean
	return findParts(gui) ~= nil
end

local function usingGamepad(): boolean
	return GAMEPAD_INPUTS[UserInputService:GetLastInputType()] == true
end

function LobbyResultsView.new(gui: ScreenGui, onContinue: () -> (), reducedMotion: () -> boolean): View?
	local parts = findParts(gui)
	if parts == nil then
		return nil
	end
	local dim, panel, stats, template = parts.dim, parts.panel, parts.stats, parts.template
	local title, subtitle, note, status = parts.title, parts.subtitle, parts.note, parts.status
	local statusMark, button, buttonText = parts.statusMark, parts.button, parts.buttonText

	local connections: { RBXScriptConnection } = {}
	local running: { [Instance]: Tween } = {}
	local owned: { Instance } = {}
	local shown, enabled = false, false
	local closeToken = 0
	local closeThread: thread? = nil

	gui.DisplayOrder = CONFIG.DISPLAY_ORDER
	gui.Enabled = false
	dim.Visible, panel.Visible = false, false
	-- The Active dim must stay under the panel, or it would cover Continue.
	dim.ZIndex, panel.ZIndex = RESULTS.DIM_ZINDEX, RESULTS.CONTENT_ZINDEX
	-- Gamepad navigation can't leave the card for the lobby HUD under it.
	panel.SelectionGroup = true
	panel.SelectionBehaviorUp, panel.SelectionBehaviorDown = Enum.SelectionBehavior.Stop, Enum.SelectionBehavior.Stop
	panel.SelectionBehaviorLeft, panel.SelectionBehaviorRight = Enum.SelectionBehavior.Stop, Enum.SelectionBehavior.Stop
	dim.BackgroundTransparency = RESULTS.DIM_TRANSPARENCY
	local dimRest = dim.BackgroundTransparency
	for _, part in panel:GetDescendants() do
		if part:IsA("GuiObject") then
			part.Active, part.Selectable = false, false
		elseif part:IsA("UITextSizeConstraint") then
			part.MinTextSize = math.max(RESULTS.TEXT_MIN_SIZE, part.MinTextSize)
			part.MaxTextSize = math.max(part.MinTextSize, part.MaxTextSize)
		end
	end
	template.Visible = false
	button.Modal, button.AutoButtonColor = true, false
	statusMark.ImageColor3 = Color3.fromRGB(RESULTS.PROBLEM_COLOR.R, RESULTS.PROBLEM_COLOR.G, RESULTS.PROBLEM_COLOR.B)
	statusMark.AnchorPoint = Vector2.new(0, 0.5)
	-- The pop scale, unless the artist already sized the panel with a UIScale of their own.
	local scale: UIScale? = nil
	if panel:FindFirstChildOfClass("UIScale") == nil then
		local created = Instance.new("UIScale")
		created.Name = CONFIG.SCALE_NAME
		created.Parent = panel
		scale = created
		table.insert(owned, created)
	end

	local rows: { Row } = {}
	for index, label in CONFIG.ROWS do
		local clone = template:Clone()
		clone.Name, clone.LayoutOrder = string.format(RESULTS.ROW_NAME_FORMAT, index), index
		clone.Visible = true
		local row: Row = {
			frame = clone,
			value = clone:FindFirstChild("ValueT") :: TextLabel,
			mark = clone:FindFirstChild("MarkH") :: ImageLabel,
			caps = {},
			fades = {},
		}
		local labelText = clone:FindFirstChild("T") :: TextLabel
		labelText.Text = label
		for _, text in { labelText, row.value } do
			local cap = text:FindFirstChildOfClass("UITextSizeConstraint")
			if cap then
				table.insert(row.caps, cap)
			end
		end
		row.mark.AnchorPoint = Vector2.new(1, 0.5)
		row.mark.ImageColor3 = Color3.fromRGB(RESULTS.GOOD_COLOR.R, RESULTS.GOOD_COLOR.G, RESULTS.GOOD_COLOR.B)
		row.mark.Visible = index == CONFIG.EARNED_ROW
		row.fades = captureFades(clone)
		clone.Parent = stats
		table.insert(owned, clone)
		table.insert(rows, row)
	end
	-- Captured after the rows exist, so a close fades them with the rest of the panel.
	local panelFades = captureFades(panel)
	local buttonFades = captureFades(button)

	local function stop(object: Instance): ()
		local tween = running[object]
		if tween then
			tween:Cancel()
			running[object] = nil
		end
	end

	local function set(object: Instance, goal: { [string]: any }): ()
		stop(object)
		for property, value in goal do
			(object :: any)[property] = value
		end
	end

	local function play(object: Instance, info: TweenInfo, goal: { [string]: any }): ()
		if reducedMotion() then
			set(object, goal)
			return
		end
		stop(object)
		local tween = TweenService:Create(object, info, goal)
		running[object] = tween
		tween:Play()
	end

	local function layout(): ()
		-- Measure the ScreenGui the panel's scale size is written against, as HUDResults does.
		local viewportHeight = gui.AbsoluteSize.Y
		if viewportHeight > 0 then
			local height = math.max(
				RESULTS.HEIGHT_SCALE * viewportHeight,
				math.min(RESULTS.MIN_HEIGHT, RESULTS.MAX_HEIGHT_SCALE * viewportHeight)
			)
			panel.Size = UDim2.new(panel.Size.X.Scale, panel.Size.X.Offset, height / viewportHeight, 0)
			-- TextScaled alone shrinks only the longest label, so every row shares one cap.
			local rowText = math.max(RESULTS.TEXT_MIN_SIZE, math.floor(height * RESULTS.ROW_TEXT_SCALE))
			for _, row in rows do
				for _, cap in row.caps do
					cap.MaxTextSize = rowText
				end
			end
		end
		-- The green dot sits just left of the right-aligned coin value.
		local row = rows[CONFIG.EARNED_ROW]
		local value = row.value
		local x = value.AbsolutePosition.X - row.frame.AbsolutePosition.X + value.AbsoluteSize.X - value.TextBounds.X
		local y = value.AbsolutePosition.Y - row.frame.AbsolutePosition.Y + value.AbsoluteSize.Y / 2
		row.mark.Position = UDim2.fromOffset(x - RESULTS.MARK_GAP_PIXELS, y)
		statusMark.Position =
			UDim2.new(0, (status.AbsoluteSize.X + status.TextBounds.X) / 2 + RESULTS.MARK_GAP_PIXELS, 0.5, 0)
	end

	local function releaseSelection(): ()
		local selected = GuiService.SelectedObject
		if selected ~= nil and selected:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end

	-- Continue holds the selection while the card shows, even while it waits, so a gamepad
	-- can't wander onto the lobby HUD.
	local function claimSelection(): ()
		local selected = GuiService.SelectedObject
		if shown and usingGamepad() and (selected == nil or not selected:IsDescendantOf(gui)) then
			GuiService.SelectedObject = button
		end
	end

	local function open(): ()
		shown = true
		closeToken += 1
		if closeThread then
			task.cancel(closeThread)
			closeThread = nil
		end
		gui.Enabled = true
		dim.Visible, panel.Visible = true, true
		-- Sinks presses on the lobby HUD under the card.
		dim.Active = true
		button.Selectable = true
		for _, fade in panelFades do
			set(fade.object, fadeGoal(fade, 0))
		end
		set(dim, { BackgroundTransparency = 1 })
		play(dim, tweenInfo(MOTION.RESULTS_DIM), { BackgroundTransparency = dimRest })
		if scale then
			set(scale, { Scale = MOTION.RESULTS_PANEL.FROM_SCALE })
			play(scale, tweenInfo(MOTION.RESULTS_PANEL), { Scale = 1 })
		end
		for index, row in rows do
			local info = tweenInfo(MOTION.RESULTS_ROW, (index - 1) * MOTION.RESULTS_ROW.STAGGER)
			for _, fade in row.fades do
				set(fade.object, fadeGoal(fade, 1))
				play(fade.object, info, fadeGoal(fade, 0))
			end
		end
	end

	local function close(): ()
		shown, enabled = false, false
		closeToken += 1
		local token = closeToken
		dim.Active = false
		button.Active, button.Interactable, button.Selectable = false, false, false
		releaseSelection()
		local info = tweenInfo(CONFIG.CLOSE)
		play(dim, info, { BackgroundTransparency = 1 })
		if scale then
			play(scale, info, { Scale = CONFIG.CLOSE.TO_SCALE })
		end
		for _, fade in panelFades do
			play(fade.object, info, fadeGoal(fade, 1))
		end
		local function finish(): ()
			closeThread = nil
			if token == closeToken then
				dim.Visible, panel.Visible = false, false
				gui.Enabled = false
			end
		end
		if reducedMotion() then
			finish()
		else
			closeThread = task.delay(CONFIG.CLOSE.DURATION, finish)
		end
	end

	local view = {} :: View

	function view.Render(_self: View, model: Model?): ()
		if model == nil then
			if shown then
				close()
			end
			return
		end
		title.Text, subtitle.Text = model.title, model.subtitle
		for index, row in rows do
			row.value.Text = model.values[index]
		end
		note.Text = model.note or ""
		note.Visible = model.note ~= nil and not model.retrying
		status.Text = RESULTS.STATUS
		status.Visible, statusMark.Visible = model.retrying, model.retrying
		buttonText.Text = model.button
		if not shown then
			open()
		end
		enabled = model.enabled
		button.Active, button.Interactable = enabled, enabled
		local alpha = if enabled then 0 else RESULTS.DISABLED_ALPHA
		for _, fade in buttonFades do
			set(fade.object, fadeGoal(fade, alpha))
		end
		claimSelection()
		layout()
	end

	function view.IsShown(_self: View): boolean
		return shown
	end

	function view.Destroy(_self: View): ()
		closeToken += 1
		if closeThread then
			task.cancel(closeThread)
			closeThread = nil
		end
		for object in running do
			stop(object)
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		releaseSelection()
		for _, instance in owned do
			instance:Destroy()
		end
		table.clear(owned)
		shown, enabled = false, false
		gui.Enabled = false
	end

	table.insert(
		connections,
		button.Activated:Connect(function(): ()
			if shown and enabled then
				onContinue()
			end
		end)
	)
	local earned = rows[CONFIG.EARNED_ROW]
	for _, text in { earned.value, status } do
		for _, property in { "TextBounds", "AbsoluteSize", "AbsolutePosition" } do
			table.insert(connections, text:GetPropertyChangedSignal(property):Connect(layout))
		end
	end
	table.insert(connections, earned.frame:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout))
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	table.insert(connections, UserInputService.LastInputTypeChanged:Connect(claimSelection))
	layout()
	return view
end

return LobbyResultsView
