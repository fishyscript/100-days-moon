--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local HUDMotion = require(script.Parent.HUDMotion)

type Controller = {
	GetRoot: () -> Frame?,
	RegisterPiece: (HUDConfig.Group, GuiObject) -> () -> (),
	Changed: RBXScriptSignal,
}

local CONFIG = HUDConfig.DAY
local OPENING = GameConfig.RUN_OPENING
local PRESENTATION = GameConfig.ONBOARDING_PRESENTATION
local localPlayer = Players.LocalPlayer
local HUDDay = {}
local MOTION = HUDConfig.MOTION

type DigitRoll = {
	clip: Frame,
	digits: { TextLabel },
	outgoing: { TextLabel },
	handles: { HUDMotion.Handle },
	motion: HUDMotion.Scope,
	title: TextLabel?,
	text: string?,
	revision: number,
}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- Infinite runs count past day 100 (docs/specs/infinite-mode.md).
local function getMaxDay(): number
	return if Workspace:GetAttribute(GameConfig.RUN.MODE_ATTRIBUTE) == GameConfig.RUN.MODES.INFINITE
		then GameConfig.INFINITE_MODE.MAX_DAY
		else GameConfig.RUN.TOTAL_DAYS_TO_WIN
end

local function getCurrentDay(): number
	local day = Workspace:GetAttribute(CONFIG.CURRENT_DAY_ATTRIBUTE)
	return if type(day) == "number" and day == day
		then math.clamp(math.floor(day), CONFIG.FIRST_DAY, getMaxDay())
		else CONFIG.FIRST_DAY
end

local function settleRoll(roll: DigitRoll): ()
	roll.revision += 1
	for _, handle in roll.handles do
		handle:Cancel()
	end
	table.clear(roll.handles)
	for _, digit in roll.outgoing do
		roll.motion:forget(digit)
		digit:Destroy()
	end
	table.clear(roll.outgoing)
	if roll.title then
		local scale = roll.motion:scale(roll.title)
		roll.motion:cancel(scale)
		scale.Scale = 1
	end
	for index, digit in roll.digits do
		roll.motion:cancel(digit)
		digit.Position = UDim2.fromScale((index - 1) / #roll.digits, 0)
		if roll.text then
			digit.Text = string.sub(roll.text, index, index)
		end
	end
end

-- Day 1000 and up needs a fourth digit (infinite runs). Rebuilds the strip to `count`
-- digits; the caller snaps instead of rolling on that change.
local function resizeDigits(roll: DigitRoll, count: number): ()
	local template = roll.digits[1]
	while #roll.digits < count do
		local digit = template:Clone()
		digit.Name = MOTION.DAY_ROLL.DIGIT_NAME_PREFIX .. tostring(#roll.digits + 1)
		digit.Parent = roll.clip
		table.insert(roll.digits, digit)
	end
	while #roll.digits > count and #roll.digits > 1 do
		local digit = table.remove(roll.digits) :: TextLabel
		roll.motion:forget(digit)
		digit:Destroy()
	end
	for index, digit in roll.digits do
		digit.Position = UDim2.fromScale((index - 1) / count, 0)
		digit.Size = UDim2.fromScale(1 / count, 1)
	end
end

local function renderNumber(label: TextLabel, day: number, roll: DigitRoll): ()
	local text = string.format(CONFIG.TEXT_FORMAT, day)
	label.Text = text
	if roll.text == text then
		return
	end
	settleRoll(roll)
	local oldText = roll.text
	roll.text = text
	local revision = roll.revision
	local count = #text
	if count ~= #roll.digits then
		resizeDigits(roll, count)
		oldText = nil
	end
	local changed = 0
	for index = count, 1, -1 do
		local digit = roll.digits[index]
		local nextDigit = string.sub(text, index, index)
		if oldText == nil or roll.motion:isReduced() then
			digit.Text = nextDigit
		elseif string.sub(oldText, index, index) ~= nextDigit then
			local oldDigit = digit:Clone()
			oldDigit.Name = digit.Name .. "Previous"
			oldDigit.Parent = roll.clip
			table.insert(roll.outgoing, oldDigit)
			local resting = digit.Position
			roll.motion:capture(digit, { "Position" })
			digit.Text = nextDigit
			digit.Position = UDim2.new(resting.X.Scale, resting.X.Offset, 1, 0)
			local delay = changed * MOTION.DAY_ROLL.STAGGER
			table.insert(
				roll.handles,
				roll.motion
					:play(oldDigit, {
						Position = UDim2.new(resting.X.Scale, resting.X.Offset, -1, 0),
					}, "DAY_ROLL", { delay = delay })
					:OnComplete(function(): ()
						if roll.revision == revision then
							local outgoingIndex = table.find(roll.outgoing, oldDigit)
							if outgoingIndex then
								table.remove(roll.outgoing, outgoingIndex)
							end
							roll.motion:forget(oldDigit)
							oldDigit:Destroy()
						end
					end)
			)
			table.insert(roll.handles, roll.motion:play(digit, { Position = resting }, "DAY_ROLL", { delay = delay }))
			changed += 1
		end
	end
	if changed > 0 and roll.title then
		local title = roll.title
		table.insert(
			roll.handles,
			roll.motion:after(MOTION.DAY_ROLL.DURATION + (changed - 1) * MOTION.DAY_ROLL.STAGGER, function(): ()
				if roll.revision ~= revision then
					return
				end
				local scale = roll.motion:scale(title)
				roll.motion:play(scale, { Scale = MOTION.DAY_BUMP.SCALE }, "DAY_BUMP", { reverses = true })
			end)
		)
	end
end

function HUDDay.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local holder: Frame? = nil
	local numberLabel: TextLabel? = nil
	local originalText: string? = nil
	local originalTextTransparency = 0
	local originalTextStrokeTransparency = 1
	local originalStrokes: { [UIStroke]: number } = {}
	local roll: DigitRoll? = nil
	local unregister: (() -> ())? = nil
	local generation = 0
	local delayRevision = 0
	local delayThread: thread? = nil
	local renderQueued = false
	local bindQueued = false
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local bindingConnections: { RBXScriptConnection } = {}
	local reconcile: () -> ()
	local render: (boolean) -> ()

	local function cancelDelay(): ()
		delayRevision += 1
		if delayThread then
			task.cancel(delayThread)
			delayThread = nil
		end
	end

	render = function(scheduleDelay: boolean): ()
		local currentHolder, label = holder, numberLabel
		if not alive or currentHolder == nil or label == nil or roll == nil then
			return
		end
		cancelDelay()
		local day = getCurrentDay()
		renderNumber(label, day, roll)
		local phase = Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE)
		local revision = Workspace:GetAttribute(OPENING.ATTRIBUTES.DAY_ONE_REVISION)
		local completedRevision = localPlayer:GetAttribute(PRESENTATION.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME)
		local completedAt = localPlayer:GetAttribute(PRESENTATION.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME)
		local now = Workspace:GetServerTimeNow()
		local show =
			RunOpeningPresentationRules.ShouldShowDayCounter(phase, revision, completedRevision, completedAt, now, day)
		if show then
			if unregister == nil then
				unregister = controller.RegisterPiece("day", currentHolder)
			end
		else
			if unregister then
				unregister()
				unregister = nil
			end
			currentHolder.Visible = false
		end
		if
			scheduleDelay
			and not show
			and phase == OPENING.PHASES.NORMAL_RUN
			and day == CONFIG.FIRST_DAY
			and type(revision) == "number"
			and revision > 0
			and revision < math.huge
			and completedRevision == revision
			and type(completedAt) == "number"
			and completedAt == completedAt
			and math.abs(completedAt) < math.huge
		then
			local remaining = completedAt + PRESENTATION.DAY_COUNTER_DELAY_SECONDS - now
			if remaining > 0 then
				local expectedGeneration, expectedRevision = generation, delayRevision
				delayThread = task.delay(remaining, function(): ()
					if not alive or generation ~= expectedGeneration or delayRevision ~= expectedRevision then
						return
					end
					delayThread = nil
					-- One deadline check; attribute changes schedule a new deadline when needed.
					render(false)
				end)
			end
		end
	end

	local function queueRender(): ()
		if renderQueued or not alive then
			return
		end
		renderQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			renderQueued = false
			render(true)
		end)
	end

	local function unbind(): ()
		generation += 1
		renderQueued = false
		bindQueued = false
		cancelDelay()
		disconnectAll(bindingConnections)
		if unregister then
			unregister()
			unregister = nil
		end
		if numberLabel and originalText then
			numberLabel.Text = originalText
			numberLabel.TextTransparency = originalTextTransparency
			numberLabel.TextStrokeTransparency = originalTextStrokeTransparency
		end
		for stroke, transparency in originalStrokes do
			stroke.Transparency = transparency
		end
		table.clear(originalStrokes)
		if roll then
			settleRoll(roll)
			roll.motion:destroy()
			roll.clip:Destroy()
			roll = nil
		end
		holder, numberLabel, originalText = nil, nil, nil
	end

	local function bind(root: Frame): ()
		local candidate = root:FindFirstChild(CONFIG.NAME)
		if candidate == nil or not candidate:IsA("Frame") then
			return
		end
		candidate.Visible = false
		local label = candidate:FindFirstChild(CONFIG.NUMBER_NAME)
		if label == nil or not label:IsA("TextLabel") then
			return
		end
		holder, numberLabel, originalText = candidate, label, label.Text
		originalTextTransparency, originalTextStrokeTransparency = label.TextTransparency, label.TextStrokeTransparency
		local motion = HUDMotion.new(root, localPlayer)
		local clip = Instance.new("Frame")
		clip.Name = MOTION.DAY_ROLL.CLIP_NAME
		clip.BackgroundTransparency = 1
		clip.BorderSizePixel = 0
		clip.AnchorPoint = Vector2.new(0.5, 0.5)
		clip.Position = UDim2.fromScale(0.5, 0.5)
		clip.Size = UDim2.fromScale(1, 1)
		clip.ClipsDescendants = true
		clip.ZIndex = label.ZIndex
		-- Size the digit strip to the artist label's rendered number, so the three digits
		-- keep the label's own spacing instead of spreading across its full width.
		local function fitClip(): ()
			local bounds: Vector2? = label.TextBounds
			if bounds and bounds.X > 0 and bounds.Y > 0 then
				local pad = MOTION.DAY_ROLL.CLIP_PADDING
				clip.Size = UDim2.fromOffset(math.ceil(bounds.X * pad), math.ceil(bounds.Y * pad))
			end
		end
		table.insert(bindingConnections, label:GetPropertyChangedSignal("TextBounds"):Connect(fitClip))
		fitClip()
		local digits: { TextLabel } = {}
		for index = 1, MOTION.DAY_ROLL.DIGIT_COUNT do
			local digit = label:Clone()
			digit.Name = MOTION.DAY_ROLL.DIGIT_NAME_PREFIX .. tostring(index)
			digit.AnchorPoint = Vector2.zero
			digit.Position = UDim2.fromScale((index - 1) / MOTION.DAY_ROLL.DIGIT_COUNT, 0)
			digit.Size = UDim2.fromScale(1 / MOTION.DAY_ROLL.DIGIT_COUNT, 1)
			digit.BackgroundTransparency = 1
			digit.BorderSizePixel = 0
			digit.TextXAlignment = Enum.TextXAlignment.Center
			digit.Visible = true
			digit.Parent = clip
			table.insert(digits, digit)
		end
		clip.Parent = label
		motion:capture(label, { "TextTransparency", "TextStrokeTransparency" })
		label.TextTransparency = 1
		label.TextStrokeTransparency = 1
		-- UIStroke is independent from TextStrokeTransparency; the digit clones retain it.
		for _, child in label:GetChildren() do
			if child:IsA("UIStroke") then
				originalStrokes[child] = child.Transparency
				motion:capture(child, { "Transparency" })
				child.Transparency = 1
			end
		end
		local title = candidate:FindFirstChild(MOTION.DAY_ROLL.TITLE_NAME)
		roll = {
			clip = clip,
			digits = digits,
			outgoing = {},
			handles = {},
			motion = motion,
			title = if title and title:IsA("TextLabel") then title else nil,
			text = nil,
			revision = 0,
		}
		for _, attribute in
			{ OPENING.ATTRIBUTES.PHASE, OPENING.ATTRIBUTES.DAY_ONE_REVISION, CONFIG.CURRENT_DAY_ATTRIBUTE }
		do
			table.insert(bindingConnections, Workspace:GetAttributeChangedSignal(attribute):Connect(queueRender))
		end
		for _, attribute in
			{ PRESENTATION.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME, PRESENTATION.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME }
		do
			table.insert(bindingConnections, localPlayer:GetAttributeChangedSignal(attribute):Connect(queueRender))
		end
		render(true)
	end

	local function structureChanged(instance: Instance): ()
		if bindQueued or not alive or not instance:IsA("GuiObject") then
			return
		end
		local parent = instance.Parent
		-- Bound identities also catch deferred removals after ancestry is gone.
		local relevant = instance == holder
			or instance == numberLabel
			or (parent == main and instance.Name == CONFIG.NAME)
			or (
				instance.Name == CONFIG.NUMBER_NAME
				and parent ~= nil
				and parent.Name == CONFIG.NAME
				and parent.Parent == main
			)
		if not relevant then
			return
		end
		bindQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			bindQueued = false
			unbind()
			reconcile()
		end)
	end

	reconcile = function(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		if main ~= root then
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
			render(true)
		end
	end

	table.insert(connections, controller.Changed:Connect(reconcile))
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main = nil
	end
end

return HUDDay
