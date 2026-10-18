--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)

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

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function getCurrentDay(): number
	local day = Workspace:GetAttribute(CONFIG.CURRENT_DAY_ATTRIBUTE)
	return if type(day) == "number" and day == day
		then math.clamp(math.floor(day), CONFIG.FIRST_DAY, GameConfig.RUN.TOTAL_DAYS_TO_WIN)
		else CONFIG.FIRST_DAY
end

local function renderNumber(label: TextLabel, day: number): ()
	-- Step 11 can roll changed digits here using DaysT as the authored style/geometry source.
	label.Text = string.format(CONFIG.TEXT_FORMAT, day)
end

function HUDDay.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local holder: Frame? = nil
	local numberLabel: TextLabel? = nil
	local originalText: string? = nil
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
		if not alive or currentHolder == nil or label == nil then
			return
		end
		cancelDelay()
		local day = getCurrentDay()
		renderNumber(label, day)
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
