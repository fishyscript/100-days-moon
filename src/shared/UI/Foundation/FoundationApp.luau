--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDNotifications = require(ReplicatedStorage.Shared.UI.HUDNotifications)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local Components = require(script.Parent.Components)
local MoonViews = require(script.Parent.MoonViews)
local Moon = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local Theme = require(script.Parent.Theme)
local AdaptiveGuidance = require(script.Parent.AdaptiveGuidance)

local e = React.createElement
local Colors = Theme.Colors
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local OBJECTIVES = TUTORIAL.OBJECTIVES
local TEXT_LIMITS = GameConfig.FOUNDATION.HUD.TEXT_LIMITS

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local function tutorialPanelPosition(compact: boolean): UDim2
	return if compact then UDim2.new(1, -10, 0, 66) else UDim2.new(1, -18, 0, 190)
end

local function tutorialPanelWidth(compact: boolean): number
	return if compact then 288 else TUTORIAL.PANEL_WIDTH_PIXELS
end

local function tutorialPanelOffscreenPosition(compact: boolean): UDim2
	local openPosition = tutorialPanelPosition(compact)
	return UDim2.new(
		1,
		tutorialPanelWidth(compact) + TUTORIAL.PANEL_ENTRY_OFFSET_PIXELS,
		openPosition.Y.Scale,
		openPosition.Y.Offset
	)
end

type FoundationAppProps = {
	placeKind: "Game" | "Lobby",
	loadingComplete: boolean?,
	profile: any,
	tutorial: any,
	recap: any,
	pendingRecap: any,
	rejoin: any,
	onReducedMotionChanged: (boolean) -> (),
	onTutorialCommand: (number) -> (),
	onPendingRecapCommand: (number) -> (),
	onRejoinCommand: (number) -> (),
}

type RunOpeningSnapshot = {
	phase: any,
	revision: number,
	startedAt: number?,
	endsAt: number?,
}
type RaidPresentationSnapshot = {
	state: any,
	number: number,
	enemiesRemaining: number,
	revision: number,
}
type PersonalNotice = {
	id: number,
	text: string,
	-- Refined-material notices are mirrored to the HUD notification queue and must not
	-- freeze adaptive guidance (the coal counter lagged behind each refine, 2026-10-20).
	blocksGuidance: boolean,
}
type PendingNotice = {
	text: string,
	blocksGuidance: boolean,
}

local function noop() end

local function textConstraint(minTextSize: number, maxTextSize: number)
	return e("UITextSizeConstraint", {
		MaxTextSize = math.max(minTextSize, maxTextSize),
		MinTextSize = minTextSize,
	})
end

local function isGamepadInputType(inputType: Enum.UserInputType): boolean
	return string.find(inputType.Name, "Gamepad", 1, true) == 1
end

local function isCompactViewport(viewportSize: Vector2): boolean
	return ResponsiveUIRules.IsCompactViewport(viewportSize)
end

local function canRestoreSelection(guiObject: GuiObject?): boolean
	return guiObject ~= nil
		and guiObject.Parent ~= nil
		and guiObject:IsDescendantOf(playerGui)
		and guiObject.Visible
		and guiObject.Selectable
end

local function useModalSelection(visible: boolean, targetRef: any, focusKey: any)
	local gamepadNavigation, setGamepadNavigation =
		React.useState(isGamepadInputType(UserInputService:GetLastInputType()))

	React.useEffect(function()
		local connection = UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
			setGamepadNavigation(isGamepadInputType(inputType))
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	React.useEffect(function()
		if not visible then
			return noop
		end
		local previousSelection = GuiService.SelectedObject
		if not gamepadNavigation then
			GuiService.SelectedObject = nil
		end
		return function()
			GuiService.SelectedObject = if canRestoreSelection(previousSelection) then previousSelection else nil
		end
	end, { visible })

	React.useEffect(function()
		if visible and gamepadNavigation then
			local target = targetRef.current
			if target ~= nil and target:IsA("GuiObject") and target.Selectable then
				GuiService.SelectedObject = target
			end
		elseif visible then
			GuiService.SelectedObject = nil
		end
		return noop
	end, { visible, focusKey, gamepadNavigation })
end

local function countCompleted(mask: number): number
	local count = 0
	for _, objective in OBJECTIVES do
		if bit32.band(mask, objective.bit) ~= 0 then
			count += 1
		end
	end
	return count
end

local function formatInteger(value: number): string
	local source = tostring(math.floor(math.max(0, value)))
	local reversed = string.reverse(source)
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1,")
	grouped = string.reverse(grouped)
	if string.sub(grouped, 1, 1) == "," then
		grouped = string.sub(grouped, 2)
	end
	return grouped
end

local function formatDuration(seconds: number): string
	local wholeSeconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", math.floor(wholeSeconds / 60), wholeSeconds % 60)
end

local function useViewportCompact(): (boolean, Vector2)
	local camera = Workspace.CurrentCamera
	local initialSize = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
	local viewportSize, setViewportSize = React.useState(initialSize)

	React.useEffect(function()
		local cameraConnection: RBXScriptConnection? = nil
		local cameraChangedConnection: RBXScriptConnection? = nil
		local function bindCamera()
			if cameraConnection ~= nil then
				cameraConnection:Disconnect()
				cameraConnection = nil
			end
			local currentCamera = Workspace.CurrentCamera
			if currentCamera == nil then
				return
			end
			local function update()
				setViewportSize(currentCamera.ViewportSize)
			end
			update()
			cameraConnection = currentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
		bindCamera()
		cameraChangedConnection = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
		return function()
			if cameraConnection ~= nil then
				cameraConnection:Disconnect()
			end
			if cameraChangedConnection ~= nil then
				cameraChangedConnection:Disconnect()
			end
		end
	end, {})

	return isCompactViewport(viewportSize), viewportSize
end

local function useTouchEnabled(): boolean
	local touchEnabled, setTouchEnabled = React.useState(UserInputService.TouchEnabled)
	React.useEffect(function()
		local connection = UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function()
			setTouchEnabled(UserInputService.TouchEnabled)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return touchEnabled
end

local function useRunOpeningSnapshot(placeKind: string): RunOpeningSnapshot
	local emptySnapshot: RunOpeningSnapshot = { phase = nil, revision = 0, startedAt = nil, endsAt = nil }
	local snapshot, setSnapshot = React.useState(emptySnapshot)
	local lastRevisionRef = React.useRef(-1)
	React.useEffect(function()
		if placeKind ~= "Game" then
			setSnapshot(emptySnapshot)
			return noop
		end

		local attributes = GameConfig.RUN_OPENING.ATTRIBUTES
		local cancelled = false
		local function publishSnapshot()
			local revisionBefore = Workspace:GetAttribute(attributes.REVISION)
			local phase = RunOpeningPresentationRules.NormalizePhase(Workspace:GetAttribute(attributes.PHASE))
			local startedAtValue = Workspace:GetAttribute(attributes.PHASE_STARTED_AT)
			local endsAtValue = Workspace:GetAttribute(attributes.PHASE_ENDS_AT)
			local revisionAfter = Workspace:GetAttribute(attributes.REVISION)
			if revisionBefore ~= revisionAfter then
				task.defer(publishSnapshot)
				return
			end
			if cancelled then
				return
			end
			local revision = if type(revisionAfter) == "number" and revisionAfter == revisionAfter
				then math.max(0, math.floor(revisionAfter))
				else 0
			if revisionAfter ~= nil and revision <= lastRevisionRef.current then
				return
			end
			lastRevisionRef.current = revision
			setSnapshot({
				phase = phase,
				revision = revision,
				startedAt = if type(startedAtValue) == "number" and startedAtValue == startedAtValue
					then startedAtValue
					else nil,
				endsAt = if type(endsAtValue) == "number" and endsAtValue == endsAtValue then endsAtValue else nil,
			})
		end

		local revisionConnection = Workspace:GetAttributeChangedSignal(attributes.REVISION):Connect(publishSnapshot)
		local phaseConnection = Workspace:GetAttributeChangedSignal(attributes.PHASE):Connect(function()
			-- Revision is the V3 snapshot commit marker. Phase-only updates keep old
			-- servers functional without exposing a partially replicated snapshot.
			task.defer(function()
				if Workspace:GetAttribute(attributes.REVISION) == nil then
					publishSnapshot()
				end
			end)
		end)
		publishSnapshot()
		return function()
			cancelled = true
			revisionConnection:Disconnect()
			phaseConnection:Disconnect()
		end
	end, { placeKind })
	return snapshot
end

local function useRaidPresentationSnapshot(placeKind: string): RaidPresentationSnapshot
	local emptySnapshot: RaidPresentationSnapshot = {
		state = GameConfig.RAIDS.STATES.IDLE,
		number = 0,
		enemiesRemaining = 0,
		revision = 0,
	}
	local snapshot, setSnapshot = React.useState(emptySnapshot)
	local lastRevisionRef = React.useRef(-1)
	React.useEffect(function()
		if placeKind ~= "Game" then
			setSnapshot(emptySnapshot)
			return noop
		end

		local attributes = GameConfig.RAIDS.ATTRIBUTES
		local cancelled = false
		local function publishSnapshot()
			local revisionValue = Workspace:GetAttribute(attributes.PRESENTATION_REVISION)
			local revision = if type(revisionValue) == "number" and revisionValue == revisionValue
				then math.max(0, math.floor(revisionValue))
				else 0
			if cancelled or revision < lastRevisionRef.current then
				return
			end
			lastRevisionRef.current = revision
			local raidNumber = Workspace:GetAttribute(attributes.NUMBER)
			local enemiesRemaining = Workspace:GetAttribute(attributes.ENEMIES_REMAINING)
			setSnapshot({
				state = Workspace:GetAttribute(attributes.STATE),
				number = if type(raidNumber) == "number" and raidNumber == raidNumber
					then math.max(0, math.floor(raidNumber))
					else 0,
				enemiesRemaining = if type(enemiesRemaining) == "number"
						and enemiesRemaining == enemiesRemaining
					then math.max(0, math.floor(enemiesRemaining))
					else 0,
				revision = revision,
			})
		end

		local revisionConnection = Workspace:GetAttributeChangedSignal(attributes.PRESENTATION_REVISION)
			:Connect(function()
				task.defer(publishSnapshot)
			end)
		publishSnapshot()
		return function()
			cancelled = true
			revisionConnection:Disconnect()
		end
	end, { placeKind })
	return snapshot
end

local function bindRefinedMaterialNotices(
	enqueue: (string) -> (),
	onRefined: ((string, number, number) -> ())?
): () -> ()
	local config = GameConfig.CRAFTING
	local noticeConfig = config.MATERIAL_NOTICE
	local previous: { [string]: number } = {}
	local pending: { [string]: number } = {}
	local pendingOrder: { string } = {}
	local connections: { RBXScriptConnection } = {}
	local scheduled: thread? = nil
	local nextNoticeAt = 0
	local disposed = false

	local function readCount(materialId: string): number?
		local value = localPlayer:GetAttribute(config.MATERIAL_ATTRIBUTE_PREFIX .. materialId)
		return if type(value) == "number"
				and value == value
				and value >= 0
				and value < math.huge
			then math.floor(value)
			else nil
	end

	local function isParticipating(): boolean
		return localPlayer:GetAttribute("RunParticipant") == true and Workspace:GetAttribute("RunState") == "Active"
	end

	local function cancelPending(): ()
		table.clear(pending)
		table.clear(pendingOrder)
		if scheduled ~= nil then
			task.cancel(scheduled)
			scheduled = nil
		end
	end

	local flush: () -> ()
	flush = function(): ()
		scheduled = nil
		if disposed or not isParticipating() then
			table.clear(pending)
			table.clear(pendingOrder)
			return
		end
		while #pendingOrder > 0 do
			local materialId = table.remove(pendingOrder, 1)
			if materialId == nil then
				break
			end
			local gain = pending[materialId]
			if gain ~= nil then
				pending[materialId] = nil
				local total = readCount(materialId)
				if total ~= nil then
					enqueue(string.format(noticeConfig.FORMAT, gain, config.MATERIALS[materialId].displayName, total))
					if onRefined ~= nil then
						onRefined(config.MATERIALS[materialId].displayName, gain, total)
					end
					nextNoticeAt = os.clock() + noticeConfig.COOLDOWN_SECONDS
					break
				end
			end
		end
		if next(pending) ~= nil then
			scheduled = task.delay(math.max(0, nextNoticeAt - os.clock()), flush)
		end
	end

	local function baseline(): ()
		cancelPending()
		for _, materialId in config.MATERIAL_ORDER do
			previous[materialId] = readCount(materialId)
		end
	end

	for _, materialId in config.MATERIAL_ORDER do
		previous[materialId] = readCount(materialId)
		table.insert(
			connections,
			localPlayer:GetAttributeChangedSignal(config.MATERIAL_ATTRIBUTE_PREFIX .. materialId):Connect(function(): ()
				local count = readCount(materialId)
				local oldCount = previous[materialId]
				previous[materialId] = count
				-- Missing attributes and pre-participation restores are snapshots, not refining gains.
				if not isParticipating() or count == nil or oldCount == nil or count <= oldCount then
					return
				end
				if pending[materialId] == nil then
					table.insert(pendingOrder, materialId)
				end
				pending[materialId] = (pending[materialId] or 0) + count - oldCount
				if scheduled == nil then
					if os.clock() >= nextNoticeAt then
						flush()
					else
						scheduled = task.delay(nextNoticeAt - os.clock(), flush)
					end
				end
			end)
		)
	end
	for _, attribute in { "RunParticipant", "ActiveRunId" } do
		table.insert(connections, localPlayer:GetAttributeChangedSignal(attribute):Connect(baseline))
	end
	table.insert(connections, Workspace:GetAttributeChangedSignal("RunState"):Connect(baseline))
	return function(): ()
		disposed = true
		cancelPending()
		for _, connection in connections do
			connection:Disconnect()
		end
	end
end

local function usePersonalOpeningNotice(placeKind: string, blocked: boolean): (string, boolean, boolean)
	local noticeConfig = GameConfig.RUN_OPENING.NOTICES
	local discoveryConfig = GameConfig.MAP_GENERATION.DISCOVERY
	local mapAttributes = GameConfig.MAP_GENERATION.ATTRIBUTES
	local activeNotice, setActiveNotice = React.useState({ id = 0, text = "", blocksGuidance = true } :: PersonalNotice)
	local activeNoticeRef = React.useRef(activeNotice)
	activeNoticeRef.current = activeNotice
	local pendingRef = React.useRef({} :: { PendingNotice })
	local queueRevision, setQueueRevision = React.useState(0)
	local nextNoticeIdRef = React.useRef(0)
	local enqueueRef = React.useRef(nil)

	enqueueRef.current = function(text: string, blocksGuidance: boolean)
		if text == "" or activeNoticeRef.current.text == text then
			return
		end
		local pending = pendingRef.current :: { PendingNotice }
		local last = pending[#pending]
		if last ~= nil and last.text == text then
			return
		end
		table.insert(pending, { text = text, blocksGuidance = blocksGuidance })
		setQueueRevision(function(current: number): number
			return current + 1
		end)
	end

	React.useEffect(function()
		if placeKind ~= "Game" then
			return noop
		end
		local previousEmergency = localPlayer:GetAttribute(GameConfig.RUN_OPENING.FALLBACK_GRANTED_ATTRIBUTE_NAME)
			== true
		local previousRecovering = localPlayer:GetAttribute(noticeConfig.RECOVERING_ATTRIBUTE_NAME) == true
		local clearNoticeValue =
			localPlayer:GetAttribute(noticeConfig.EMERGENCY_WEAPON_CLEAR_NOTICE_REVISION_ATTRIBUTE_NAME)
		local previousClearNoticeRevision = if type(clearNoticeValue) == "number"
				and clearNoticeValue == clearNoticeValue
			then math.max(0, math.floor(clearNoticeValue))
			else 0
		local resourceRevisionValue = localPlayer:GetAttribute(discoveryConfig.PLAYER_NOTICE_REVISION_ATTRIBUTE)
		local previousResourceRevision = if type(resourceRevisionValue) == "number"
				and resourceRevisionValue == resourceRevisionValue
			then math.max(0, math.floor(resourceRevisionValue))
			else 0
		local disposed = false
		local function enqueue(text: string, blocksGuidance: boolean?)
			local callback = enqueueRef.current
			if callback ~= nil then
				(callback :: (string, boolean) -> ())(text, blocksGuidance ~= false)
			end
		end
		local emergencyConnection = localPlayer
			:GetAttributeChangedSignal(GameConfig.RUN_OPENING.FALLBACK_GRANTED_ATTRIBUTE_NAME)
			:Connect(function()
				local currentEmergency = localPlayer:GetAttribute(
					GameConfig.RUN_OPENING.FALLBACK_GRANTED_ATTRIBUTE_NAME
				) == true
				if
					currentEmergency
					and not previousEmergency
					and localPlayer:GetAttribute(noticeConfig.RECOVERY_USED_ATTRIBUTE_NAME) ~= true
				then
					enqueue(noticeConfig.EMERGENCY_WEAPON_GRANTED)
					HUDNotificationSources.Publish(HUDNotificationSources.EmergencyKnife(false))
				end
				previousEmergency = currentEmergency
			end)
		local recoveryConnection = localPlayer
			:GetAttributeChangedSignal(noticeConfig.RECOVERING_ATTRIBUTE_NAME)
			:Connect(function()
				local currentRecovering = localPlayer:GetAttribute(noticeConfig.RECOVERING_ATTRIBUTE_NAME) == true
				if previousRecovering and not currentRecovering then
					task.defer(function()
						if
							not disposed
							and localPlayer:GetAttribute(noticeConfig.RECOVERY_USED_ATTRIBUTE_NAME) == true
							and localPlayer:GetAttribute("IsAlive") == true
						then
							enqueue(noticeConfig.RECOVERY_COMPLETE)
							HUDNotificationSources.Publish(HUDNotificationSources.Revived())
						end
					end)
				end
				previousRecovering = currentRecovering
			end)
		local clearNoticeConnection = localPlayer
			:GetAttributeChangedSignal(noticeConfig.EMERGENCY_WEAPON_CLEAR_NOTICE_REVISION_ATTRIBUTE_NAME)
			:Connect(function()
				local value =
					localPlayer:GetAttribute(noticeConfig.EMERGENCY_WEAPON_CLEAR_NOTICE_REVISION_ATTRIBUTE_NAME)
				local revision = if type(value) == "number" and value == value
					then math.max(0, math.floor(value))
					else 0
				if revision ~= previousClearNoticeRevision and revision > 0 then
					enqueue(noticeConfig.EMERGENCY_WEAPON_EXPIRING)
					HUDNotificationSources.Publish(HUDNotificationSources.EmergencyKnife(true))
				end
				previousClearNoticeRevision = revision
			end)
		local resourceNoticeConnection = localPlayer
			:GetAttributeChangedSignal(discoveryConfig.PLAYER_NOTICE_REVISION_ATTRIBUTE)
			:Connect(function()
				local value = localPlayer:GetAttribute(discoveryConfig.PLAYER_NOTICE_REVISION_ATTRIBUTE)
				local revision = if type(value) == "number" and value == value
					then math.max(0, math.floor(value))
					else 0
				if revision ~= previousResourceRevision and revision > 0 then
					local text = localPlayer:GetAttribute(discoveryConfig.PLAYER_NOTICE_ATTRIBUTE)
					if type(text) == "string" then
						enqueue(text)
					end
				end
				previousResourceRevision = revision
			end)
		local fuelNoticeConnection = localPlayer
			:GetAttributeChangedSignal(GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_REVISION_ATTRIBUTE)
			:Connect(function()
				enqueue(GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_TEXT)
				HUDNotificationSources.Publish(HUDNotificationSources.GeneratorRefusal())
			end)
		local pickupFeedback = GameConfig.WORLD_ITEMS.PICKUP_FEEDBACK
		local disconnectMaterialNotices = bindRefinedMaterialNotices(function(text: string): ()
			enqueue(text, false)
		end, function(name: string, gain: number, total: number): ()
			HUDNotificationSources.Publish(HUDNotificationSources.Refined(name, gain, total))
		end)
		local oxygenHint = GameConfig.OXYGEN.UPGRADE_HINT
		local oxygenHintConnection = localPlayer
			:GetAttributeChangedSignal(oxygenHint.REVISION_ATTRIBUTE_NAME)
			:Connect(function(): ()
				local text = localPlayer:GetAttribute(oxygenHint.TEXT_ATTRIBUTE_NAME)
				if type(text) == "string" then
					enqueue(text)
				end
			end)
		-- Flare, Med Gel, Scanner and blueprint notices from the server (FieldNotice).
		local fieldNotice = GameConfig.FIELD_ITEMS.NOTICE
		local fieldNoticeConnection = localPlayer
			:GetAttributeChangedSignal(fieldNotice.REVISION_ATTRIBUTE_NAME)
			:Connect(function(): ()
				local text = localPlayer:GetAttribute(fieldNotice.TEXT_ATTRIBUTE_NAME)
				if type(text) == "string" then
					enqueue(text, false)
					HUDNotificationSources.Publish(HUDNotificationSources.FieldItem(text))
				end
			end)
		local pickupNoticeConnection = localPlayer
			:GetAttributeChangedSignal(pickupFeedback.REVISION_ATTRIBUTE_NAME)
			:Connect(function(): ()
				local text = localPlayer:GetAttribute(pickupFeedback.TEXT_ATTRIBUTE_NAME)
				if type(text) == "string" then
					enqueue(text)
				end
			end)
		local boundMap: Instance? = nil
		local revealHintConnection: RBXScriptConnection? = nil
		local radiusConnection: RBXScriptConnection? = nil
		local mapChildConnections: { RBXScriptConnection } = {}
		local function disconnectMap(): ()
			if revealHintConnection ~= nil then
				revealHintConnection:Disconnect()
				revealHintConnection = nil
			end
			if radiusConnection ~= nil then
				radiusConnection:Disconnect()
				radiusConnection = nil
			end
			for _, connection in mapChildConnections do
				connection:Disconnect()
			end
			table.clear(mapChildConnections)
		end
		local function bindRevealHints(): ()
			local gameMap = Workspace:FindFirstChild(HUDConfig.NAMES.GAME_MAP)
			if gameMap == boundMap then
				return
			end
			disconnectMap()
			boundMap = gameMap
			if gameMap == nil then
				return
			end
			local boundMarker: Instance? = nil
			local function bindRadius(): ()
				if radiusConnection ~= nil then
					radiusConnection:Disconnect()
					radiusConnection = nil
				end
				boundMarker = gameMap:FindFirstChild(HUDConfig.NAMES.GENERATOR_MARKER)
				local marker = boundMarker
				if marker == nil then
					return
				end
				local attribute = HUDConfig.NOTIFICATIONS.EXPLORATION_RADIUS_ATTRIBUTE
				local previousRadius = marker:GetAttribute(attribute)
				radiusConnection = marker:GetAttributeChangedSignal(attribute):Connect(function(): ()
					local radius = marker:GetAttribute(attribute)
					-- A hint can say "preparing" before the generator changes level. Actual
					-- boundary growth is the replicated confirmation that the map expanded.
					if type(radius) == "number" and radius == radius and radius < math.huge then
						if type(previousRadius) == "number" and radius > previousRadius then
							HUDNotificationSources.Publish(HUDNotificationSources.MapExpanded())
						end
						previousRadius = radius
					end
				end)
			end
			bindRadius()
			table.insert(
				mapChildConnections,
				gameMap.ChildAdded:Connect(function(child: Instance): ()
					if child.Name == HUDConfig.NAMES.GENERATOR_MARKER then
						bindRadius()
					end
				end)
			)
			table.insert(
				mapChildConnections,
				gameMap.ChildRemoved:Connect(function(child: Instance): ()
					if child == boundMarker then
						bindRadius()
					end
				end)
			)
			local previousRevealRevision = gameMap:GetAttribute(mapAttributes.REVEAL_HINT_REVISION)
			revealHintConnection = gameMap
				:GetAttributeChangedSignal(mapAttributes.REVEAL_HINT_REVISION)
				:Connect(function(): ()
					local revision = gameMap:GetAttribute(mapAttributes.REVEAL_HINT_REVISION)
					if type(revision) == "number" and revision > 0 and revision ~= previousRevealRevision then
						local text = gameMap:GetAttribute(mapAttributes.REVEAL_HINT)
						if type(text) == "string" then
							enqueue(text)
						end
					end
					previousRevealRevision = revision
				end)
		end
		bindRevealHints()
		local mapAddedConnection = Workspace.ChildAdded:Connect(function(child: Instance): ()
			if child.Name == HUDConfig.NAMES.GAME_MAP then
				bindRevealHints()
			end
		end)
		local mapRemovedConnection = Workspace.ChildRemoved:Connect(function(child: Instance): ()
			if child == boundMap then
				bindRevealHints()
			end
		end)
		return function()
			disposed = true
			emergencyConnection:Disconnect()

			recoveryConnection:Disconnect()
			clearNoticeConnection:Disconnect()
			resourceNoticeConnection:Disconnect()
			fuelNoticeConnection:Disconnect()
			pickupNoticeConnection:Disconnect()
			disconnectMaterialNotices()
			oxygenHintConnection:Disconnect()
			fieldNoticeConnection:Disconnect()
			mapAddedConnection:Disconnect()
			mapRemovedConnection:Disconnect()
			disconnectMap()
		end
	end, { placeKind })

	React.useEffect(function()
		local pending = pendingRef.current :: { PendingNotice }
		if blocked or activeNotice.text ~= "" or #pending == 0 then
			return noop
		end
		nextNoticeIdRef.current += 1
		local nextNotice = table.remove(pending, 1) :: PendingNotice
		setActiveNotice({
			id = nextNoticeIdRef.current,
			text = nextNotice.text,
			blocksGuidance = nextNotice.blocksGuidance,
		})
		setQueueRevision(function(current: number): number
			return current + 1
		end)
		return noop
	end, { blocked, activeNotice.id, queueRevision })

	React.useEffect(function()
		if blocked or activeNotice.text == "" then
			return noop
		end
		local cancelled = false
		local displaySeconds = if activeNotice.text == GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_TEXT
			then GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_SECONDS
			else noticeConfig.DISPLAY_SECONDS
		local dismissThread = task.delay(displaySeconds, function()
			if not cancelled then
				setActiveNotice({ id = activeNotice.id, text = "", blocksGuidance = true })
				setQueueRevision(function(current: number): number
					return current + 1
				end)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(dismissThread) ~= "dead" and coroutine.running() ~= dismissThread then
				task.cancel(dismissThread)
			end
		end
	end, { blocked, activeNotice.id, activeNotice.text })

	local pending = pendingRef.current :: { PendingNotice }
	return activeNotice.text, activeNotice.text ~= "" or #pending > 0, activeNotice.blocksGuidance
end

local function usePresentationInterruption(placeKind: string): (boolean, boolean, boolean)
	local raidInterrupting, setRaidInterrupting = React.useState(false)
	local craftingOpen, setCraftingOpen = React.useState(false)
	local craftingMenuOpen, setCraftingMenuOpen = React.useState(false)

	React.useEffect(function()
		if placeKind ~= "Game" then
			return noop
		end
		local raidAttribute = GameConfig.RAIDS.ATTRIBUTES.STATE
		local states = GameConfig.RAIDS.STATES
		local function updateRaid()
			local state = Workspace:GetAttribute(raidAttribute)
			setRaidInterrupting(
				state == states.CINEMATIC
					or state == states.WARNING
					or state == states.DROPPING
					or state == states.ACTIVE
					or state == states.INTERMISSION
			)
		end
		local function updateCrafting()
			local presentationOpen = localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
			local outputOpen = localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
			-- An open Settings or Guide panel hides this UI the way the fabricator menu does.
			local panelOpen = localPlayer:GetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN) == true
			setCraftingOpen(presentationOpen or panelOpen)
			setCraftingMenuOpen((presentationOpen and not outputOpen) or panelOpen)
		end
		updateRaid()
		updateCrafting()
		local raidConnection = Workspace:GetAttributeChangedSignal(raidAttribute):Connect(updateRaid)
		local craftingConnection = localPlayer
			:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME)
			:Connect(updateCrafting)
		local craftingOutputConnection = localPlayer
			:GetAttributeChangedSignal(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME)
			:Connect(updateCrafting)
		local panelConnection =
			localPlayer:GetAttributeChangedSignal(HUDConfig.ATTRIBUTES.PANEL_OPEN):Connect(updateCrafting)
		return function()
			raidConnection:Disconnect()
			craftingConnection:Disconnect()
			craftingOutputConnection:Disconnect()
			panelConnection:Disconnect()
		end
	end, { placeKind })

	return raidInterrupting, craftingOpen, craftingMenuOpen
end

local function useServerTime(enabled: boolean): number
	local now, setNow = React.useState(Workspace:GetServerTimeNow())
	React.useEffect(function()
		if not enabled then
			setNow(Workspace:GetServerTimeNow())
			return noop
		end
		local cancelled = false
		local updateThread = task.spawn(function()
			while not cancelled do
				setNow(Workspace:GetServerTimeNow())
				task.wait(GameConfig.FOUNDATION.HUD.SERVER_TIME_REFRESH_SECONDS)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(updateThread) ~= "dead" and coroutine.running() ~= updateThread then
				task.cancel(updateThread)
			end
		end
	end, { enabled })
	return now
end

local function TutorialChecklist(props: any)
	local tutorial = props.tutorial
	local mask = tutorial.completedMask or 0
	local completedCount = countCompleted(mask)
	local activeStep = tutorial.activeStep or 0
	local animatedStep = props.animateCompletedStep or 0
	local rowStep = if props.compact and animatedStep > 0 then animatedStep else activeStep
	local activeObjective = OBJECTIVES[rowStep]
	local forceActiveMissionOnly = rowStep == 3
	local showFullList = not forceActiveMissionOnly and (not props.compact or props.expanded)
	local collapsedToActiveMission = not showFullList
	local visibleObjectiveCount = if showFullList then #OBJECTIVES else 1
	local naturalPanelHeight = 76 + visibleObjectiveCount * (if props.compact then 46 else 49) + 10
	local panelHeight = naturalPanelHeight
	local rows: { [string]: any } = {}

	if showFullList then
		for index, objective in OBJECTIVES do
			rows[`Objective{index}`] = e(Components.ObjectiveRow, {
				active = activeStep == index,
				animateCompletionOnMount = props.animateCompletedStep == index,
				compact = props.compact,
				completed = bit32.band(mask, objective.bit) ~= 0,
				iconIndex = objective.iconIndex,
				index = index,
				label = objective.label,
				layoutOrder = index,
				reducedMotion = props.reducedMotion,
				zIndex = 42,
			})
		end
	elseif activeObjective ~= nil then
		rows[`ActiveObjective{rowStep}`] = e(Components.ObjectiveRow, {
			active = activeStep == rowStep,
			animateCompletionOnMount = animatedStep == rowStep,
			compact = true,
			completed = bit32.band(mask, activeObjective.bit) ~= 0,
			iconIndex = activeObjective.iconIndex,
			index = rowStep,
			label = activeObjective.shortLabel,
			layoutOrder = 1,
			reducedMotion = props.reducedMotion,
			zIndex = 42,
		})
	end

	return e(Components.MotionPanel, {
		anchorPoint = Vector2.new(1, 0),
		clipsDescendants = true,
		emphasized = true,
		name = "TutorialChecklist",
		position = props.position or tutorialPanelPosition(props.compact),
		reducedMotion = props.reducedMotion,
		scale = props.desktopScale,
		size = UDim2.fromOffset(tutorialPanelWidth(props.compact), panelHeight),
		visible = props.visible,
		zIndex = 38,
		children = {
			HeaderButton = e("TextButton", {
				Active = props.compact and not forceActiveMissionOnly,
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 0),
				Selectable = props.compact and not forceActiveMissionOnly,
				Size = UDim2.new(1, 0, 0, 55),
				Text = "",
				ZIndex = 40,
				[React.Event.Activated] = function()
					if props.compact and not forceActiveMissionOnly then
						props.onToggleExpanded()
					end
				end,
			}, {
				Kicker = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Theme.Font,
					Position = UDim2.fromOffset(12, 7),
					Size = UDim2.new(1, -24, 0, 16),
					Text = if tutorial.replaying then "TRAINING PROTOCOL // PRACTICE" else "TRAINING PROTOCOL // LIVE",
					TextColor3 = Colors.Accent,
					TextScaled = true,
					TextSize = 9,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 42,
				}, {
					TextConstraint = textConstraint(TEXT_LIMITS.METADATA_MIN_SIZE, 9),
				}),
				Title = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Theme.FontBold,
					Position = UDim2.fromOffset(12, 23),
					Size = UDim2.new(1, -67, 0, 25),
					Text = if collapsedToActiveMission and activeObjective ~= nil
						then activeObjective.shortLabel
						else "FIRST EXPEDITION",
					TextColor3 = Colors.PrimaryText,
					TextScaled = true,
					TextSize = 14,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 42,
				}, {
					TextConstraint = textConstraint(TEXT_LIMITS.ACTION_MIN_SIZE, 14),
				}),
				Count = e("TextLabel", {
					AnchorPoint = Vector2.new(1, 0),
					BackgroundTransparency = 1,
					Font = Theme.FontBold,
					Position = UDim2.new(1, -6, 0, 25),
					Size = UDim2.fromOffset(48, 20),
					Text = `{completedCount}/{#OBJECTIVES}`,
					TextColor3 = Colors.Accent,
					TextScaled = true,
					TextSize = 12,
					TextXAlignment = Enum.TextXAlignment.Right,
					ZIndex = 42,
				}, {
					TextConstraint = textConstraint(TEXT_LIMITS.BODY_MIN_SIZE, 12),
				}),
			}),
			Rail = e(Components.ProgressRail, {
				position = UDim2.fromOffset(12, 57),
				progress = completedCount / #OBJECTIVES,
				size = UDim2.new(1, -24, 0, 2),
				zIndex = 42,
			}),
			Rows = e("ScrollingFrame", {
				AutomaticCanvasSize = Enum.AutomaticSize.None,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				CanvasSize = UDim2.new(1, 0, 0, visibleObjectiveCount * (if props.compact then 46 else 49)),
				Position = UDim2.fromOffset(10, 67),
				ScrollBarImageColor3 = Colors.Accent,
				ScrollBarImageTransparency = 0.35,
				ScrollBarThickness = if props.compact and props.expanded then 2 else 0,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollingEnabled = props.compact and props.expanded,
				Size = UDim2.new(1, -20, 1, -74),
				ZIndex = 41,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Vertical,
					Padding = UDim.new(0, 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Rows = e(React.Fragment, nil, rows),
			}),
		},
	})
end

local function ConfirmSheet(props: any)
	local cancelRef = React.useRef(nil)
	local confirmRef = React.useRef(nil)
	useModalSelection(
		props.visible == true,
		if props.initialFocusConfirm == true then confirmRef else cancelRef,
		props.visible
	)
	if not props.visible then
		return nil
	end
	return e("Frame", {
		BackgroundColor3 = Colors.Black,
		BackgroundTransparency = 0.32,
		BorderSizePixel = 0,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionGroup = true,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 200,
	}, {
		Blocker = e("TextButton", {
			Active = true,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Modal = true,
			Selectable = false,
			Size = UDim2.fromScale(1, 1),
			Text = "",
			ZIndex = 201,
		}),
		Sheet = e(Components.Panel, {
			anchorPoint = Vector2.new(0.5, 0.5),
			emphasized = true,
			position = UDim2.fromScale(0.5, 0.5),
			scale = props.desktopScale,
			size = UDim2.fromOffset(360, 252),
			zIndex = 205,
			children = {
				Kicker = e(Components.SectionLabel, {
					position = UDim2.fromOffset(18, 15),
					size = UDim2.new(1, -36, 0, 18),
					text = props.kicker,
					zIndex = 210,
				}),
				Title = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Theme.FontBold,
					Position = UDim2.fromOffset(18, 39),
					Size = UDim2.new(1, -36, 0, 34),
					Text = props.title,
					TextColor3 = Colors.PrimaryText,
					TextScaled = true,
					TextSize = 18,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 210,
				}, {
					TextConstraint = textConstraint(TEXT_LIMITS.TITLE_MIN_SIZE, 18),
				}),
				Body = e("TextLabel", {
					BackgroundTransparency = 1,
					Font = Theme.Font,
					Position = UDim2.fromOffset(18, 82),
					Size = UDim2.new(1, -36, 0, 94),
					Text = props.body,
					TextColor3 = Colors.MutedText,
					TextScaled = true,
					TextSize = 12,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
					ZIndex = 210,
				}, {
					TextConstraint = textConstraint(TEXT_LIMITS.BODY_MIN_SIZE, 12),
				}),
				Cancel = e(Components.AccentButton, {
					onActivated = props.onCancel,
					position = UDim2.new(0, 18, 1, -58),
					ref = cancelRef,
					size = UDim2.new(0.5, -24, 0, 42),
					text = props.cancelText or "CANCEL",
					warning = props.cancelWarning,
					zIndex = 211,
				}),
				Confirm = e(Components.AccentButton, {
					filled = true,
					onActivated = props.onConfirm,
					position = UDim2.new(0.5, 6, 1, -58),
					ref = confirmRef,
					size = UDim2.new(0.5, -24, 0, 42),
					text = props.confirmText,
					warning = props.warning,
					zIndex = 211,
				}),
			},
		}),
	})
end

local function RejoinCard(props: any)
	local snapshot = props.snapshot
	if snapshot.state == FoundationNetwork.RejoinState.None then
		return nil
	end
	local joining = snapshot.state == FoundationNetwork.RejoinState.Joining
	local failed = snapshot.state == FoundationNetwork.RejoinState.Failed
	local remaining = math.max(0, math.ceil(snapshot.expiresAt - props.now))
	return e(Components.Panel, {
		anchorPoint = Vector2.new(0.5, 0),
		emphasized = true,
		position = UDim2.new(0.5, 0, 0, 84),
		scale = props.desktopScale,
		size = UDim2.fromOffset(420, 198),
		zIndex = 70,
		children = {
			Icon = e(Components.TelemetryIcon, {
				anchorPoint = Vector2.new(1, 0),
				atlasIndex = 11,
				color = if failed then Colors.Warning else Colors.Accent,
				position = UDim2.new(1, -18, 0, 13),
				size = UDim2.fromOffset(34, 34),
				text = "RJ",
				zIndex = 75,
			}),
			Kicker = e(Components.SectionLabel, {
				position = UDim2.fromOffset(18, 14),
				text = "ACTIVE EXPEDITION",
				zIndex = 75,
			}),
			Title = e("TextLabel", {
				BackgroundTransparency = 1,
				Font = Theme.FontBold,
				Position = UDim2.fromOffset(18, 39),
				Size = UDim2.new(1, -72, 0, 34),
				Text = if failed then "ROUTE LINK UNAVAILABLE" else `CREW HOLDING // DAY {snapshot.dayReached}`,
				TextColor3 = if failed then Colors.Warning else Colors.PrimaryText,
				TextScaled = true,
				TextSize = 18,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 75,
			}, {
				TextConstraint = textConstraint(14, 18),
			}),
			Meta = e("TextLabel", {
				BackgroundTransparency = 1,
				Font = Theme.Font,
				Position = UDim2.fromOffset(18, 76),
				Size = UDim2.new(1, -36, 0, 30),
				Text = if failed
					then snapshot.message
					else `{snapshot.partySize} CREW // REJOIN WINDOW {formatDuration(remaining)}`,
				TextColor3 = Colors.MutedText,
				TextScaled = true,
				TextSize = 11,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 75,
			}, {
				TextConstraint = textConstraint(TEXT_LIMITS.BODY_MIN_SIZE, 11),
			}),
			Rejoin = e(Components.AccentButton, {
				enabled = not joining and remaining > 0,
				filled = true,
				onActivated = props.onRejoin,
				position = UDim2.new(0, 18, 1, -60),
				size = UDim2.new(0.64, -24, 0, 42),
				text = if joining then "OPENING ROUTE…" else if failed then "RETRY LINK" else "REJOIN CREW",
				zIndex = 76,
			}),
			Leave = e(Components.AccentButton, {
				enabled = not joining,
				onActivated = props.onLeave,
				position = UDim2.new(0.64, 6, 1, -60),
				size = UDim2.new(0.36, -24, 0, 42),
				text = "LEAVE RUN",
				warning = true,
				zIndex = 76,
			}),
		},
	})
end

-- "3 new index entries" on the recap card; the count comes from the lobby server.
local function indexRecapLine(count: number): string
	return if count == 1
		then IndexConfig.COPY.RECAP_NEW_ENTRY
		else string.format(IndexConfig.COPY.RECAP_NEW_ENTRIES, count)
end

local function PendingRunRecap(props: any)
	local snapshot = props.snapshot
	local visible = snapshot.state ~= FoundationNetwork.PendingRunRecapState.Hidden
	local ready = snapshot.state == FoundationNetwork.PendingRunRecapState.Ready
	local blockerRef = React.useRef(nil)
	local acknowledgeRef = React.useRef(nil)
	useModalSelection(visible, if ready then acknowledgeRef else blockerRef, ready)
	if not visible then
		return nil
	end
	return e(MoonViews.PendingRecap, {
		snapshot = snapshot,
		ready = ready,
		resultText = if snapshot.result == FoundationNetwork.RunResult.Won
			then "EXPEDITION COMPLETE"
			else "EXPEDITION ENDED",
		statusText = if not ready
			then "SYNCING EXPEDITION RECORD"
			elseif (snapshot.newIndexEntries or 0) > 0 then `REWARDS SECURED // {string.upper(
				indexRecapLine(snapshot.newIndexEntries)
			)}`
			else "REWARDS SECURED",
		message = if ready then "Your run rewards have been saved. Claim to continue." else snapshot.message,
		kicker = "RETURNED TO LOBBY",
		viewportSize = props.viewportSize,
		desktopScale = props.desktopScale,
		readyRef = acknowledgeRef,
		blockerRef = blockerRef,
		onReady = props.onAcknowledge,
		actionText = "CLAIM",
		reducedMotion = props.reducedMotion,
		labels = { "TEAM RESCUES", "HOSTILES DEFEATED", "COINS EARNED", "NEW BALANCE" },
		icons = { Moon.ASSETS.Users, Moon.ASSETS.Skull, Moon.ASSETS.Diamond, Moon.ASSETS.Diamond },
		earnedIndex = 3,
		values = {
			tostring(snapshot.astronautsRescued),
			formatInteger(snapshot.enemiesDefeated),
			"+" .. formatInteger(snapshot.starDustEarned),
			formatInteger(snapshot.starDustBalance),
		},
	})
end

local function FoundationApp(props: FoundationAppProps)
	React.useEffect(function(): () -> ()
		HUDNotifications.SetPlaceKind(props.placeKind)
		return noop
	end, { props.placeKind })
	local compact, viewportSize = useViewportCompact()
	local desktopScale = ResponsiveUIRules.GetDesktopContentScale(viewportSize)
	local notificationScale = ResponsiveUIRules.GetNotificationScale(viewportSize, UserInputService.TouchEnabled)
	local openingSnapshot = useRunOpeningSnapshot(props.placeKind)
	local raidSnapshot = useRaidPresentationSnapshot(props.placeKind)
	local raidInterrupting, craftingOpen, craftingMenuOpen = usePresentationInterruption(props.placeKind)
	local guidanceEnabled, setGuidanceEnabled =
		React.useState(localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) ~= false)
	React.useEffect(function()
		if props.placeKind ~= "Game" then
			return noop
		end
		local attribute = TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME
		local connection = localPlayer:GetAttributeChangedSignal(attribute):Connect(function()
			setGuidanceEnabled(localPlayer:GetAttribute(attribute) ~= false)
		end)
		if localPlayer:GetAttribute(attribute) == nil then
			localPlayer:SetAttribute(attribute, true)
		end
		return function()
			connection:Disconnect()
		end
	end, { props.placeKind })
	local checklistExpanded, setChecklistExpanded = React.useState(false)
	local abandonConfirmOpen, setAbandonConfirmOpen = React.useState(false)
	local completionToastVisible, setCompletionToastVisible = React.useState(false)
	local completionPresentationPending, setCompletionPresentationPending = React.useState(false)
	local completionReceiptConfirmed, setCompletionReceiptConfirmed = React.useState(true)
	local completionRowStep, setCompletionRowStep = React.useState(0)
	local previousCompletionEventRef = React.useRef(props.tutorial.completionEvent)
	local completionAlreadyPresentedRef = React.useRef(false)
	local openingRaidCompletionExpectedRef = React.useRef(false)
	local openingRaidCohortCapturedRef = React.useRef(false)
	local previousStepEventRef = React.useRef(props.tutorial.stepEvent)
	local raidNotificationActiveRef = React.useRef(false)
	local previousRaidStateRef = React.useRef(raidSnapshot.state)
	local displayedTutorialStep, setDisplayedTutorialStep = React.useState(props.tutorial.activeStep)
	local recapVisible = props.recap.state ~= FoundationNetwork.RunRecapState.Hidden
	local pendingRecapVisible = props.pendingRecap.state ~= FoundationNetwork.PendingRunRecapState.Hidden
	local openingSnapshotActive = RunOpeningPresentationRules.IsSnapshotActive(openingSnapshot.phase)
	local openingSharedCuePhase = RunOpeningPresentationRules.IsSharedOpeningCuePhase(openingSnapshot.phase)
	local preparationActive = false
	local adaptiveTimingActive = openingSnapshot.phase == GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR
		or openingSnapshot.phase == GameConfig.RUN_OPENING.PHASES.COLLECT_PICKAXES
		or openingSnapshot.phase == GameConfig.RUN_OPENING.PHASES.FIRST_CONTACT
	local now = useServerTime(
		props.rejoin.state ~= FoundationNetwork.RejoinState.None or preparationActive or adaptiveTimingActive
	)
	local openingCueText =
		RunOpeningPresentationRules.ResolveCueText(openingSnapshot.phase, openingSnapshot.endsAt, now)

	React.useEffect(function()
		if recapVisible then
			setChecklistExpanded(false)
		end
		return noop
	end, { recapVisible })

	React.useEffect(function()
		if props.tutorial.activeStep == 3 then
			setChecklistExpanded(false)
		end
		return noop
	end, { props.tutorial.activeStep })

	React.useEffect(function()
		local nextStep = props.tutorial.activeStep
		if
			displayedTutorialStep == nextStep
			or displayedTutorialStep == 0
			or props.profile.reducedHudMotion == true
		then
			setDisplayedTutorialStep(nextStep)
			return noop
		end
		local cancelled = false
		local activationThread = task.delay(TUTORIAL.NEXT_ROW_DELAY_SECONDS, function()
			if not cancelled then
				setDisplayedTutorialStep(nextStep)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(activationThread) ~= "dead" and coroutine.running() ~= activationThread then
				task.cancel(activationThread)
			end
		end
	end, { props.tutorial.activeStep, props.profile.reducedHudMotion })

	React.useEffect(function()
		local previousEvent = previousCompletionEventRef.current
		previousCompletionEventRef.current = props.tutorial.completionEvent
		if previousEvent ~= props.tutorial.completionEvent then
			setCompletionReceiptConfirmed(true)
			if not completionAlreadyPresentedRef.current then
				completionAlreadyPresentedRef.current = true
				setCompletionToastVisible(true)
			end
		end
		return noop
	end, { props.tutorial.completionEvent })

	React.useEffect(function()
		local raidState = raidSnapshot.state
		if raidState == GameConfig.RAIDS.STATES.IDLE then
			openingRaidCohortCapturedRef.current = false
			openingRaidCompletionExpectedRef.current = false
		elseif
			raidSnapshot.number == 1
			and raidState ~= GameConfig.RAIDS.STATES.CLEARED
			and raidState ~= GameConfig.RAIDS.STATES.ABORTED
			and not openingRaidCohortCapturedRef.current
		then
			openingRaidCohortCapturedRef.current = true
			openingRaidCompletionExpectedRef.current = localPlayer:GetAttribute(
				TUTORIAL.CLIENT_FIRST_CONTACT_COMPLETE_ATTRIBUTE_NAME
			) ~= true
			if openingRaidCompletionExpectedRef.current then
				setCompletionReceiptConfirmed(false)
			end
		elseif
			raidSnapshot.number == 1
			and raidState == GameConfig.RAIDS.STATES.CLEARED
			and openingRaidCompletionExpectedRef.current
		then
			-- The authoritative clear owns presentation timing. Persistence may still
			-- be confirming in the background, but it must never stall the Day cue.
			completionAlreadyPresentedRef.current = true
			setCompletionPresentationPending(true)
			setCompletionToastVisible(true)
		end
		return noop
	end, { raidSnapshot.revision })

	React.useEffect(function()
		local previousEvent = previousStepEventRef.current
		previousStepEventRef.current = props.tutorial.stepEvent
		if previousEvent ~= props.tutorial.stepEvent and props.tutorial.completedStep > 0 then
			setCompletionRowStep(props.tutorial.completedStep)
		end
		return noop
	end, { props.tutorial.stepEvent, props.tutorial.completedStep })

	React.useEffect(function()
		if completionRowStep <= 0 or raidInterrupting then
			return noop
		end
		local cancelled = false
		local clearThread = task.delay(TUTORIAL.NEXT_ROW_DELAY_SECONDS, function()
			if not cancelled then
				setCompletionRowStep(0)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(clearThread) ~= "dead" and coroutine.running() ~= clearThread then
				task.cancel(clearThread)
			end
		end
	end, { completionRowStep, raidInterrupting })

	-- Onboarding text reaches players through the new HUD notifications
	-- (HUDNotificationSources); AdaptiveGuidance adds world highlights and chevrons.
	local raidState = raidSnapshot.state
	local raidCueText = RunOpeningPresentationRules.ResolveRaidCueText(
		raidState,
		raidSnapshot.number,
		raidSnapshot.enemiesRemaining,
		openingSnapshot.phase
	)
	local displayedPhaseCueText = if openingSnapshot.phase == GameConfig.RUN_OPENING.PHASES.FIRST_CONTACT
		then raidCueText
		else raidCueText or openingCueText
	local raidActionWindow = openingSnapshot.phase == GameConfig.RUN_OPENING.PHASES.FIRST_CONTACT
		and raidState == GameConfig.RAIDS.STATES.ACTIVE
	local raidObjectiveWindow = raidState == GameConfig.RAIDS.STATES.ACTIVE
		or raidState == GameConfig.RAIDS.STATES.DROPPING
		or raidState == GameConfig.RAIDS.STATES.INTERMISSION
	local adaptiveBlocked = not guidanceEnabled
		or recapVisible
		or abandonConfirmOpen
		or completionToastVisible
		or craftingOpen
		or (raidInterrupting and not raidActionWindow)
	local showOpeningStrip = displayedPhaseCueText ~= nil
		and openingSnapshot.phase ~= GameConfig.RUN_OPENING.PHASES.BLACKOUT
		and openingSnapshot.phase ~= GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR
		and openingSnapshot.phase ~= GameConfig.RUN_OPENING.PHASES.COLLECT_PICKAXES
		and (not raidInterrupting or raidObjectiveWindow)
		and not craftingOpen
		and not recapVisible
		and not abandonConfirmOpen
	local openingCompletionExpectedNow = raidSnapshot.number == 1
		and raidState == GameConfig.RAIDS.STATES.CLEARED
		and openingRaidCompletionExpectedRef.current
	local personalNoticeBlocked = recapVisible
		or abandonConfirmOpen
		or craftingMenuOpen
		or (raidInterrupting and not raidObjectiveWindow)
	local personalNoticeText, primaryNoticeBusy, personalNoticeBlocksGuidance =
		usePersonalOpeningNotice(props.placeKind, personalNoticeBlocked)
	local personalNoticeVisible = personalNoticeText ~= "" and not personalNoticeBlocked
	local completionActuallyVisible = completionToastVisible
		and not recapVisible
		and not abandonConfirmOpen
		and not showOpeningStrip
		and not primaryNoticeBusy
		and not craftingOpen
	local completionSequenceActive = completionPresentationPending
		or openingCompletionExpectedNow
		or completionToastVisible
	local raidNotificationDependencies: { string | number } = {
		props.placeKind,
		tostring(raidState),
		raidSnapshot.enemiesRemaining,
	}

	React.useEffect(function(): () -> ()
		if props.placeKind ~= "Game" then
			return noop
		end
		if raidObjectiveWindow then
			local notice = HUDNotificationSources.Raid(raidSnapshot.enemiesRemaining)
			if raidNotificationActiveRef.current then
				HUDNotifications.Update(notice.key, notice.text)
			else
				HUDNotificationSources.Publish(notice)
				raidNotificationActiveRef.current = true
			end
		else
			HUDNotifications.Clear("raid")
			raidNotificationActiveRef.current = false
			if raidState == GameConfig.RAIDS.STATES.CLEARED and previousRaidStateRef.current ~= raidState then
				HUDNotificationSources.Publish(HUDNotificationSources.RaidSurvived())
			end
		end
		previousRaidStateRef.current = raidState
		return noop
	end, raidNotificationDependencies)

	React.useEffect(function(): () -> ()
		if props.placeKind == "Game" and completionToastVisible then
			HUDNotificationSources.Publish(
				HUDNotificationSources.Training(completionReceiptConfirmed, props.tutorial.bonusGranted == true)
			)
		end
		return noop
	end, { props.placeKind, completionToastVisible, completionReceiptConfirmed, props.tutorial.bonusGranted })

	React.useEffect(function(): () -> ()
		return function(): ()
			HUDNotifications.Clear("raid")
		end
	end, {})

	React.useEffect(function()
		if not completionActuallyVisible then
			return noop
		end
		local cancelled = false
		local dismissThread = task.delay(TUTORIAL.COMPLETION_TOAST_SECONDS, function()
			if not cancelled then
				setCompletionToastVisible(false)
				setCompletionPresentationPending(false)
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(dismissThread) ~= "dead" and coroutine.running() ~= dismissThread then
				task.cancel(dismissThread)
			end
		end
	end, { completionActuallyVisible })

	React.useEffect(function()
		localPlayer:SetAttribute(TUTORIAL.CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME, completionSequenceActive)
		return noop
	end, { completionSequenceActive })
	React.useEffect(function()
		localPlayer:SetAttribute(TUTORIAL.CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME, primaryNoticeBusy)
		return noop
	end, { primaryNoticeBusy })
	React.useEffect(function()
		return function()
			localPlayer:SetAttribute(TUTORIAL.CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME, false)
			localPlayer:SetAttribute(TUTORIAL.CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME, false)
		end
	end, {})

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		AdaptiveGuidance = if props.placeKind == "Game"
			then e(AdaptiveGuidance, {
				blocked = adaptiveBlocked or (personalNoticeVisible and personalNoticeBlocksGuidance),
				compact = compact,
				desktopScale = notificationScale,
				helpRequested = guidanceEnabled,
				now = now,
				phase = openingSnapshot.phase,
				phaseStartedAt = openingSnapshot.startedAt,
				reducedMotion = props.profile.reducedHudMotion == true,
				viewportSize = viewportSize,
				visible = guidanceEnabled and not recapVisible,
			})
			else nil,
		Rejoin = if props.placeKind == "Lobby" and not pendingRecapVisible
			then e(RejoinCard, {
				desktopScale = desktopScale,
				now = now,
				onLeave = function()
					setAbandonConfirmOpen(true)
				end,
				onRejoin = function()
					props.onRejoinCommand(FoundationNetwork.RejoinCommandAction.Rejoin)
				end,
				snapshot = props.rejoin,
			})
			else nil,
		PendingRecap = if props.placeKind == "Lobby"
			then e(PendingRunRecap, {
				reducedMotion = props.profile.reducedHudMotion == true,
				compact = compact,
				desktopScale = desktopScale,
				onAcknowledge = function()
					props.onPendingRecapCommand(FoundationNetwork.PendingRunRecapCommandAction.Acknowledge)
				end,
				snapshot = props.pendingRecap,
				viewportSize = viewportSize,
			})
			else nil,
		AbandonConfirm = e(ConfirmSheet, {
			body = "You will surrender your active expedition slot. This does not end the run for the remaining crew, and the route cannot be restored after you leave.",
			confirmText = "LEAVE RUN",
			desktopScale = desktopScale,
			kicker = "ACTIVE EXPEDITION",
			onCancel = function()
				setAbandonConfirmOpen(false)
			end,
			onConfirm = function()
				setAbandonConfirmOpen(false)
				props.onRejoinCommand(FoundationNetwork.RejoinCommandAction.Abandon)
			end,
			title = "ABANDON YOUR CREW?",
			visible = abandonConfirmOpen,
			warning = true,
		}),
	})
end

return FoundationApp
