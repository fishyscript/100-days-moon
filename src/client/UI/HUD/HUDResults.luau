--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local RunRecapStore = require(ReplicatedStorage.Shared.UI.Foundation.RunRecapStore)
local CameraModeController = require(script.Parent.Parent.Parent.Controllers.CameraModeController)
local HUDMotion = require(script.Parent.HUDMotion)
local CONFIG = HUDConfig.RESULTS
local PLAY_AGAIN = GameConfig.FOUNDATION.SETTLEMENT.PLAY_AGAIN
local FEEDBACK = UIFeedbackConfig.RESULTS
local STATES = FoundationNetwork.RunRecapState
local localPlayer = Players.LocalPlayer

type Controller = {
	GetRoot: () -> Frame?,
	Changed: RBXScriptSignal,
	SetResultsVisible: (boolean) -> (),
}
type Row = {
	frame: GuiObject,
	label: TextLabel,
	value: TextLabel,
	mark: ImageLabel,
	caps: { UITextSizeConstraint },
}
type Binding = {
	dim: Frame,
	banner: Frame,
	bannerText: TextLabel,
	panel: Frame,
	title: TextLabel,
	subtitle: TextLabel,
	crew: TextLabel,
	status: TextLabel,
	statusMark: ImageLabel,
	button: GuiButton,
	buttonText: TextLabel,
	-- Play Again (Same Team), cloned from ReturnB while PLAY_AGAIN.ENABLED.
	playAgain: GuiButton?,
	playAgainText: TextLabel?,
	rows: { Row },
	motion: HUDMotion.Motion,
}
local HUDResults = {}

local function disconnect(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function whole(value: number): number
	return if value == value and math.abs(value) < math.huge then math.max(0, math.floor(value)) else 0
end

local function integer(value: number): string
	local reversed = string.reverse(string.format("%.0f", whole(value)))
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1,")
	local trimmed = string.gsub(grouped, ",$", "")
	return string.reverse(trimmed)
end

local function duration(value: number): string
	local seconds = whole(value)
	return if seconds >= 3600
		then string.format(CONFIG.HOURS_FORMAT, math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
		else string.format(CONFIG.MINUTES_FORMAT, math.floor(seconds / 60), seconds % 60)
end

local function find(parent: Instance?, name: string): Instance?
	return if parent then parent:FindFirstChild(name) else nil
end

local function terminal(value: any): string?
	return if value == "Won" or value == "Lost" then value else nil
end

function HUDResults.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local gui: ScreenGui? = nil
	local binding: Binding? = nil
	local rootConnections: { RBXScriptConnection } = {}
	local connections: { RBXScriptConnection } = {}
	local boundConnections: { RBXScriptConnection } = {}
	local owned: { [Instance]: boolean } = {}
	local watched: { [Instance]: boolean } = {}
	local changingTree, queued, warned = false, false, false
	local result: string? = nil
	local bannerDone = false
	local bannerTimer: thread? = nil
	local bannerFadeTimer: thread? = nil
	local countdown: thread? = nil
	local tickedSecond = -1
	local previousSnapshot = RunRecapStore.GetSnapshot()
	local lastWorldState = Workspace:GetAttribute(HUDConfig.ATTRIBUTES.RUN_STATE)
	local panelShown = false
	local dimShown = false
	local render: () -> ()
	local reconcile: () -> ()

	local function stopTimers(): ()
		if bannerTimer then
			task.cancel(bannerTimer)
			bannerTimer = nil
		end
		if bannerFadeTimer then
			task.cancel(bannerFadeTimer)
			bannerFadeTimer = nil
		end
		if countdown then
			task.cancel(countdown)
			countdown = nil
		end
	end

	local function layout(): ()
		local current, screen = binding, gui
		if current == nil or screen == nil then
			return
		end
		-- Measure the ScreenGui the size is written against; the camera viewport can lag it
		-- (1x1 at startup) or differ by the top-bar inset.
		local vh = screen.AbsoluteSize.Y
		if vh > 0 then
			local height = math.max(CONFIG.HEIGHT_SCALE * vh, math.min(CONFIG.MIN_HEIGHT, CONFIG.MAX_HEIGHT_SCALE * vh))
			current.panel.Size = UDim2.new(current.panel.Size.X.Scale, current.panel.Size.X.Offset, height / vh, 0)
			-- TextScaled alone shrinks only the longest label, so cap every row at one shared size.
			local rowText = math.max(CONFIG.TEXT_MIN_SIZE, math.floor(height * CONFIG.ROW_TEXT_SCALE))
			for _, row in current.rows do
				for _, cap in row.caps do
					cap.MaxTextSize = rowText
				end
			end
		end
		local row = current.rows[4]
		local value = row.value
		local x = value.AbsolutePosition.X - row.frame.AbsolutePosition.X + value.AbsoluteSize.X - value.TextBounds.X
		local y = value.AbsolutePosition.Y - row.frame.AbsolutePosition.Y + value.AbsoluteSize.Y / 2
		row.mark.Position = UDim2.fromOffset(x - CONFIG.MARK_GAP_PIXELS, y)
		local status = current.status
		current.statusMark.Position =
			UDim2.new(0, (status.AbsoluteSize.X + status.TextBounds.X) / 2 + CONFIG.MARK_GAP_PIXELS, 0.5, 0)
	end

	-- An infinite run only wins by passing day 100, then ends on a wipe: it reports the day.
	local function isInfiniteEnd(): boolean
		return result == "Won"
			and Workspace:GetAttribute(GameConfig.RUN.MODE_ATTRIBUTE) == GameConfig.RUN.MODES.INFINITE
	end

	-- A run lost when Life Support Critical ran out (docs/specs/generator-health-and-oxygen-bubble.md).
	local function isGeneratorDestroyed(): boolean
		local health = GameConfig.GENERATOR.HEALTH
		return result ~= "Won"
			and Workspace:GetAttribute(health.ATTRIBUTES.RUN_END_REASON) == health.RUN_END_REASON_DESTROYED
	end

	local function renderData(current: Binding): ()
		local snapshot = RunRecapStore.GetSnapshot()
		local ready = snapshot ~= nil and snapshot.state == STATES.Ready
		local retrying = snapshot ~= nil
			and (
				snapshot.state == STATES.Failed
				or (snapshot.state == STATES.Saving and snapshot.message == CONFIG.RETRY_MESSAGE)
			)
		-- After the Play Again vote closes the crew is leaving: both buttons lock.
		local closed = PLAY_AGAIN.ENABLED and Workspace:GetAttribute(PLAY_AGAIN.CLOSED_ATTRIBUTE) == true
		local waiting = ready and (RunRecapStore.IsReadySent() or closed)
		local remaining = if snapshot then whole(math.ceil(snapshot.returnAt - Workspace:GetServerTimeNow())) else 0
		local infinite = isInfiniteEnd()
		current.title.Text = if infinite
			then CONFIG.TITLE_INFINITE
			elseif result == "Won" then CONFIG.TITLE_WON
			else CONFIG.TITLE_LOST
		local day = if snapshot then snapshot.dayReached else whole(Workspace:GetAttribute("CurrentDay") or 0)
		current.subtitle.Text = if infinite
			then string.format(CONFIG.SUBTITLE_INFINITE, day)
			elseif result == "Won" then CONFIG.SUBTITLE_WON
			elseif isGeneratorDestroyed() then string.format(CONFIG.SUBTITLE_DESTROYED, day)
			else string.format(CONFIG.SUBTITLE_LOST, day)
		current.buttonText.Text = if retrying
			then CONFIG.RETRYING
			elseif waiting then string.format(CONFIG.WAITING, remaining)
			elseif ready then string.format(CONFIG.READY, remaining)
			else CONFIG.SAVING
		current.button.Active = ready and not waiting
		current.button.Interactable = ready and not waiting
		current.button.Selectable = ready and not waiting
		current.motion:setFade(current.button, if ready and not waiting then 0 else CONFIG.DISABLED_ALPHA)
		local playAgain, playAgainText = current.playAgain, current.playAgainText
		if playAgain and playAgainText then
			local votes = whole(Workspace:GetAttribute(PLAY_AGAIN.VOTES_ATTRIBUTE) or 0)
			local crewLeft = whole(Workspace:GetAttribute(PLAY_AGAIN.REMAINING_ATTRIBUTE) or 0)
			local voted = localPlayer:GetAttribute(PLAY_AGAIN.VOTED_ATTRIBUTE) == true
			local canVote = ready and not voted and not closed
			playAgain.Visible = ready
			playAgainText.Text = if voted
				then string.format(CONFIG.PLAY_AGAIN_VOTED, votes, crewLeft)
				elseif crewLeft >= 2 then string.format(CONFIG.PLAY_AGAIN_COUNT, votes, crewLeft)
				else CONFIG.PLAY_AGAIN
			playAgain.Active, playAgain.Interactable, playAgain.Selectable = canVote, canVote, canVote
			current.motion:setFade(playAgain, if canVote then 0 else CONFIG.DISABLED_ALPHA)
		end
		-- With Play Again on, its button carries the crew count, so the lobby-only line would
		-- contradict it (full review, 2026-11-25).
		current.crew.Visible = ready and snapshot ~= nil and snapshot.partySize >= 2 and not PLAY_AGAIN.ENABLED
		current.crew.Text = if snapshot then string.format(CONFIG.CREW, snapshot.readyCount, snapshot.partySize) else ""
		current.status.Visible = retrying
		current.status.Text = CONFIG.STATUS
		current.statusMark.Visible = retrying
		local values = if snapshot
			then {
				duration(snapshot.elapsedSeconds),
				integer(snapshot.astronautsRescued),
				integer(snapshot.enemiesDefeated),
				string.format(CONFIG.EARNED_FORMAT, integer(snapshot.starDustEarned)),
				integer(snapshot.starDustBalance),
			}
			else nil
		for index, row in current.rows do
			row.value.Text = if values then values[index] else CONFIG.PENDING_VALUE
			row.mark.Visible = index == 4 and snapshot ~= nil
		end
		layout()
	end

	render = function(): ()
		if not alive then
			return
		end
		local current = binding
		local visible = current ~= nil and result ~= nil
		controller.SetResultsVisible(visible)
		-- Free the mouse once there is a button to press; a won run is still in first person.
		CameraModeController.SetResultsOpen(visible and bannerDone)
		if current == nil then
			return
		end
		if not visible then
			current.dim.Visible, current.banner.Visible, current.panel.Visible = false, false, false
			if dimShown then
				for _, group in { current.dim, current.banner, current.panel } do
					local parts = group:GetDescendants()
					table.insert(parts, group)
					for _, part in parts do
						current.motion:cancel(part)
					end
					current.motion:restoreGroup(group)
				end
			end
			current.button.Active, current.button.Interactable, current.button.Selectable = false, false, false
			if current.playAgain then
				current.playAgain.Active, current.playAgain.Interactable, current.playAgain.Selectable =
					false, false, false
			end
			dimShown, panelShown = false, false
			if countdown then
				task.cancel(countdown)
				countdown = nil
			end
			return
		end
		if not dimShown then
			dimShown = true
			current.dim.Visible = true
			current.motion:setFade(current.dim, 1)
			current.motion:fade(current.dim, 0, "RESULTS_DIM")
		end
		current.bannerText.Text = if isInfiniteEnd()
			then CONFIG.BANNER_INFINITE
			elseif result == "Won" then CONFIG.BANNER_WON
			elseif isGeneratorDestroyed() then CONFIG.BANNER_DESTROYED
			else CONFIG.BANNER_LOST
		current.banner.Visible = not bannerDone
		current.panel.Visible = bannerDone
		if not bannerDone then
			return
		end
		renderData(current)
		if not panelShown then
			panelShown = true
			local scale = current.motion:scale(current.panel)
			scale.Scale = HUDConfig.MOTION.RESULTS_PANEL.FROM_SCALE
			current.motion:play(scale, { Scale = 1 }, "RESULTS_PANEL")
			for index, row in current.rows do
				row.frame.Visible = true
				current.motion:setFade(row.frame, 1)
				current.motion:fade(
					row.frame,
					0,
					"RESULTS_ROW",
					{ delay = (index - 1) * HUDConfig.MOTION.RESULTS_ROW.STAGGER }
				)
			end
		end
		local snapshot = RunRecapStore.GetSnapshot()
		if snapshot and snapshot.state == STATES.Ready and countdown == nil then
			countdown = task.delay(CONFIG.COUNTDOWN_SECONDS, function(): ()
				countdown = nil
				local latest = RunRecapStore.GetSnapshot()
				local remaining = if latest then whole(math.ceil(latest.returnAt - Workspace:GetServerTimeNow())) else 0
				if remaining > 0 and remaining <= FEEDBACK.COUNTDOWN_TICK_SECONDS and remaining ~= tickedSecond then
					tickedSecond = remaining
					SoundCues.play("countdown_tick")
				end
				render()
			end)
		elseif (snapshot == nil or snapshot.state ~= STATES.Ready) and countdown then
			task.cancel(countdown)
			countdown = nil
		end
	end

	-- A run that had already ended when this client started shows its results silently.
	local function begin(nextResult: string, announce: boolean): ()
		if result ~= nil then
			return
		end
		result, bannerDone = nextResult, false
		tickedSecond = -1
		if announce then
			SoundCues.play(if nextResult == "Won" then "run_won" else "run_lost")
		end
		-- This is a content reading hold, independent of reduced-motion animation.
		bannerFadeTimer = task.delay(
			math.max(0, CONFIG.BANNER_SECONDS - HUDConfig.MOTION.RESULTS_BANNER_OUT.DURATION),
			function(): ()
				bannerFadeTimer = nil
				local current = binding
				if current and not current.motion:isReduced() then
					current.motion:fade(current.banner, 1, "RESULTS_BANNER_OUT")
				end
			end
		)
		bannerTimer = task.delay(CONFIG.BANNER_SECONDS, function(): ()
			bannerTimer = nil
			bannerDone = true
			render()
		end)
		render()
	end

	local function clear(): ()
		stopTimers()
		result, bannerDone = nil, false
		render()
	end

	local function unbind(): ()
		changingTree = true
		disconnect(boundConnections)
		local current = binding
		binding = nil
		if current then
			current.motion:destroy()
			current.dim.Visible, current.banner.Visible, current.panel.Visible = false, false, false
		end
		for instance in owned do
			instance:Destroy()
		end
		table.clear(owned)
		table.clear(watched)
		dimShown, panelShown = false, false
		changingTree = false
	end

	local function bind(screen: ScreenGui): ()
		local dim, banner, panel =
			find(screen, CONFIG.DIM_NAME), find(screen, CONFIG.BANNER_NAME), find(screen, CONFIG.PANEL_NAME)
		local holder = find(panel, "Holder")
		local top, stats = find(holder, "Top"), find(holder, "StatsH")
		local template = find(stats, "StatH")
		local title, subtitle = find(top, "T"), find(top, "SubT")
		local crew, status = find(holder, "CrewT"), find(holder, "StatusT")
		local statusMark = find(status, "MarkH")
		local button = find(find(holder, "BottomH"), "ReturnB")
		local buttonText, bannerText = find(button, "T"), find(banner, "T")
		local rowLabel, rowValue, rowMark = find(template, "T"), find(template, "ValueT"), find(template, "MarkH")
		if
			not (
				dim
				and dim:IsA("Frame")
				and banner
				and banner:IsA("Frame")
				and panel
				and panel:IsA("Frame")
				and title
				and title:IsA("TextLabel")
				and subtitle
				and subtitle:IsA("TextLabel")
				and crew
				and crew:IsA("TextLabel")
				and status
				and status:IsA("TextLabel")
				and statusMark
				and statusMark:IsA("ImageLabel")
				and button
				and button:IsA("GuiButton")
				and buttonText
				and buttonText:IsA("TextLabel")
				and bannerText
				and bannerText:IsA("TextLabel")
				and template
				and template:IsA("GuiObject")
				and rowLabel
				and rowLabel:IsA("TextLabel")
				and rowValue
				and rowValue:IsA("TextLabel")
				and rowMark
				and rowMark:IsA("ImageLabel")
			)
		then
			if not warned then
				warned = true
				warn(CONFIG.MISSING_WARNING)
			end
			return
		end
		changingTree = true
		local motion = HUDMotion.new(screen, localPlayer)
		for _, root in { dim, banner, panel } do
			local parts = root:GetDescendants()
			table.insert(parts, root)
			for _, part in parts do
				watched[part] = true
				if part:IsA("GuiObject") then
					motion:capture(part, { "Active", "Selectable" })
					part.Active, part.Selectable = false, false
				elseif part:IsA("UITextSizeConstraint") then
					motion:capture(part, { "MinTextSize", "MaxTextSize" })
					part.MinTextSize = math.max(CONFIG.TEXT_MIN_SIZE, part.MinTextSize)
					part.MaxTextSize = math.max(part.MinTextSize, part.MaxTextSize)
				end
			end
			motion:capture(root, { "ZIndex" })
			root.ZIndex = if root == dim then CONFIG.DIM_ZINDEX else CONFIG.CONTENT_ZINDEX
		end
		motion:capture(dim, { "BackgroundTransparency" })
		dim.BackgroundTransparency = CONFIG.DIM_TRANSPARENCY
		motion:capture(panel, { "Size" })
		motion:capture(template, { "Visible" })
		template.Visible = false
		motion:capture(button, { "Interactable", "Modal", "AutoButtonColor" })
		button.Modal, button.AutoButtonColor = true, false
		local playAgain: GuiButton? = nil
		local playAgainText: TextLabel? = nil
		if PLAY_AGAIN.ENABLED then
			-- Stopgap until the artist places PlayAgainB: ReturnB's left half becomes a copy of it.
			motion:capture(button, { "Size", "Position" })
			local size, position = button.Size, button.Position
			local half = (size.X.Scale - CONFIG.PLAY_AGAIN_GAP_SCALE) / 2
			local clone = button:Clone()
			clone.Name = CONFIG.PLAY_AGAIN_NAME
			clone.Size = UDim2.new(half, size.X.Offset / 2, size.Y.Scale, size.Y.Offset)
			clone.Position = position
			button.Size = clone.Size
			button.Position = UDim2.new(
				position.X.Scale + half + CONFIG.PLAY_AGAIN_GAP_SCALE,
				position.X.Offset + size.X.Offset / 2,
				position.Y.Scale,
				position.Y.Offset
			)
			owned[clone] = true
			clone.Visible = false
			clone.Parent = button.Parent
			local cloneText = clone:FindFirstChild("T")
			playAgain = clone
			playAgainText = if cloneText and cloneText:IsA("TextLabel") then cloneText else nil
		end
		motion:capture(statusMark, { "ImageColor3", "Position", "AnchorPoint" })
		statusMark.ImageColor3 = Color3.fromRGB(CONFIG.PROBLEM_COLOR.R, CONFIG.PROBLEM_COLOR.G, CONFIG.PROBLEM_COLOR.B)
		statusMark.AnchorPoint = Vector2.new(0, 0.5)
		local rows: { Row } = {}
		for index, text in CONFIG.ROWS do
			local clone = template:Clone()
			clone.Name, clone.LayoutOrder = string.format(CONFIG.ROW_NAME_FORMAT, index), index
			owned[clone] = true
			local row: Row = {
				frame = clone,
				label = clone:FindFirstChild("T") :: TextLabel,
				value = clone:FindFirstChild("ValueT") :: TextLabel,
				mark = clone:FindFirstChild("MarkH") :: ImageLabel,
				caps = {},
			}
			for _, text in { row.label, row.value } do
				local cap = text:FindFirstChildOfClass("UITextSizeConstraint")
				if cap then
					table.insert(row.caps, cap)
				end
			end
			row.label.Text = text
			row.mark.AnchorPoint = Vector2.new(1, 0.5)
			row.mark.ImageColor3 = Color3.fromRGB(CONFIG.GOOD_COLOR.R, CONFIG.GOOD_COLOR.G, CONFIG.GOOD_COLOR.B)
			clone.Parent = stats
			table.insert(rows, row)
		end
		binding = {
			dim = dim,
			banner = banner,
			bannerText = bannerText,
			panel = panel,
			title = title,
			subtitle = subtitle,
			crew = crew,
			status = status,
			statusMark = statusMark,
			button = button,
			buttonText = buttonText,
			playAgain = playAgain,
			playAgainText = playAgainText,
			rows = rows,
			motion = motion,
		}
		table.insert(
			boundConnections,
			button.Activated:Connect(function(): ()
				if result ~= nil and bannerDone and RunRecapStore.RequestReady() then
					SoundCues.play("ui_confirm")
				end
			end)
		)
		if playAgain then
			table.insert(
				boundConnections,
				playAgain.Activated:Connect(function(): ()
					local snapshot = RunRecapStore.GetSnapshot()
					if
						result ~= nil
						and bannerDone
						and snapshot ~= nil
						and snapshot.state == STATES.Ready
						and localPlayer:GetAttribute(PLAY_AGAIN.VOTED_ATTRIBUTE) ~= true
						and Workspace:GetAttribute(PLAY_AGAIN.CLOSED_ATTRIBUTE) ~= true
					then
						FoundationNetwork.Packets.PlayAgainVote.send(true)
						RunRecapStore.ClearReady()
						SoundCues.play("ui_confirm")
					end
				end)
			)
		end
		for _, attribute in { PLAY_AGAIN.VOTES_ATTRIBUTE, PLAY_AGAIN.REMAINING_ATTRIBUTE, PLAY_AGAIN.CLOSED_ATTRIBUTE } do
			table.insert(boundConnections, Workspace:GetAttributeChangedSignal(attribute):Connect(render))
		end
		table.insert(
			boundConnections,
			localPlayer:GetAttributeChangedSignal(PLAY_AGAIN.VOTED_ATTRIBUTE):Connect(render)
		)
		for _, text in { rows[4].value, status } do
			for _, property in { "TextBounds", "AbsoluteSize", "AbsolutePosition" } do
				table.insert(boundConnections, text:GetPropertyChangedSignal(property):Connect(layout))
			end
		end
		table.insert(boundConnections, rows[4].frame:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout))
		changingTree = false
		layout()
	end

	local function structureChanged(instance: Instance): ()
		if changingTree or queued or not alive or not instance:IsA("GuiObject") then
			return
		end
		local cursor: Instance? = instance
		while cursor do
			if owned[cursor] then
				return
			end
			cursor = cursor.Parent
		end
		local relevant = watched[instance] or (instance.Parent ~= nil and watched[instance.Parent])
		cursor = instance
		while cursor and cursor ~= gui do
			if
				cursor.Parent == gui
				and (
					cursor.Name == CONFIG.DIM_NAME
					or cursor.Name == CONFIG.BANNER_NAME
					or cursor.Name == CONFIG.PANEL_NAME
				)
			then
				relevant = true
			end
			cursor = cursor.Parent
		end
		if not relevant then
			return
		end
		queued = true
		task.defer(function(): ()
			queued = false
			if alive then
				unbind()
				reconcile()
			end
		end)
	end

	reconcile = function(): ()
		if not alive or changingTree then
			return
		end
		local root = controller.GetRoot()
		local parent = if root then root.Parent else nil
		local screen = if parent and parent:IsA("ScreenGui") then parent else nil
		if root ~= main or screen ~= gui then
			disconnect(rootConnections)
			unbind()
			main, gui = root, screen
			if screen then
				table.insert(rootConnections, screen.DescendantAdded:Connect(structureChanged))
				table.insert(rootConnections, screen.DescendantRemoving:Connect(structureChanged))
				table.insert(rootConnections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
			end
		end
		if screen and binding == nil then
			bind(screen)
		end
		render()
	end

	local unsubscribe = RunRecapStore.Subscribe(function(): ()
		local snapshot = RunRecapStore.GetSnapshot()
		if snapshot then
			local ended = terminal(Workspace:GetAttribute(HUDConfig.ATTRIBUTES.RUN_STATE))
			if ended then
				begin(ended, true)
			end
		elseif previousSnapshot ~= nil then
			clear()
		end
		previousSnapshot = snapshot
		render()
	end)
	table.insert(connections, controller.Changed:Connect(reconcile))
	table.insert(
		connections,
		Workspace:GetAttributeChangedSignal(HUDConfig.ATTRIBUTES.RUN_STATE):Connect(function(): ()
			local state = Workspace:GetAttribute(HUDConfig.ATTRIBUTES.RUN_STATE)
			local ended = terminal(state)
			if ended then
				begin(ended, true)
			elseif state ~= lastWorldState then
				clear()
			end
			lastWorldState = state
		end)
	)
	reconcile()
	local ended = terminal(lastWorldState)
	if ended then
		begin(ended, false)
	end
	return function(): ()
		if not alive then
			return
		end
		alive = false
		stopTimers()
		unsubscribe()
		disconnect(connections)
		disconnect(rootConnections)
		unbind()
		controller.SetResultsVisible(false)
		CameraModeController.SetResultsOpen(false)
	end
end

return HUDResults
