--!strict

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local OpeningCueArbiter = require(ReplicatedStorage.Shared.Modules.OpeningCueArbiter)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local Components = require(script.Parent.Components)
local Theme = require(script.Parent.Theme)
local Moon = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local MoonViews = require(script.Parent.MoonViews)

local e = React.createElement
local Colors = table.clone(Theme.Colors)
Colors.Accent = Moon.CYAN
Colors.PrimaryText = Moon.ICE
Colors.MutedText = Moon.MUTED
Colors.Background = Moon.NAVY
Colors.Warning = Moon.WARNING
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local HINTS = TUTORIAL.HINTS
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

type GuidanceTarget = {
	instance: Instance?,
	kind: OpeningCueArbiter.TargetKind?,
	inView: boolean,
}

type TelemetryState = {
	cueId: string?,
	hintTier: number,
	signature: string,
}

local function noop() end

local function removePacketListener(packet: any, callback: (...any) -> ())
	local listeners = packet.getListeners()
	for index = #listeners, 1, -1 do
		if listeners[index] == callback then
			table.remove(listeners, index)
		end
	end
end

local function getWorldPosition(instance: Instance?): Vector3?
	if instance == nil or not instance:IsDescendantOf(Workspace) then
		return nil
	elseif instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	local part = instance:FindFirstChildWhichIsA("BasePart", true)
	return if part ~= nil then part.Position else nil
end

local function getRootPosition(): Vector3?
	local character = localPlayer.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	return if root ~= nil and root:IsA("BasePart") then root.Position else nil
end

local function isLooseWorldItem(instance: Instance): boolean
	if not instance:IsDescendantOf(Workspace) then
		return false
	end
	return TutorialRules.IsLooseWorldItemState(instance:GetAttribute("State"), instance:GetAttribute("DragOwnerUserId"))
		== true
end

local function isFuel(instance: Instance): boolean
	local fuelValue = instance:GetAttribute("FuelValue")
	return type(fuelValue) == "number" and fuelValue == fuelValue and fuelValue > 0 and fuelValue < math.huge
end

local function findNearest(
	instances: { Instance },
	filter: ((Instance) -> boolean)?,
	maximumDistance: number?
): (Instance?, number)
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return nil, math.huge
	end
	local selected: Instance? = nil
	local selectedDistance = maximumDistance or math.huge
	for _, candidate in instances do
		if filter ~= nil and not filter(candidate) then
			continue
		end
		local position = getWorldPosition(candidate)
		if position == nil then
			continue
		end
		local distance = (position - rootPosition).Magnitude
		if distance < selectedDistance then
			selected = candidate
			selectedDistance = distance
		end
	end
	return selected, selectedDistance
end

local function findEmergencyFuel(): Instance?
	local target = findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return isLooseWorldItem(candidate)
			and isFuel(candidate)
			and candidate:GetAttribute("ItemType") == GameConfig.RUN_OPENING.EMERGENCY_FUEL.ITEM_TYPE
	end)
	if target ~= nil then
		return target
	end
	-- Rolling servers may spawn emergency fuel before the V3 item type reaches
	-- the client. A positive loose fuel value remains a safe fallback target.
	local fallback = findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		return isLooseWorldItem(candidate) and isFuel(candidate)
	end)
	return fallback
end

local function findCarriedFuel(): Instance?
	local target = findNearest(CollectionService:GetTagged("WorldItem"), function(candidate: Instance): boolean
		if not candidate:IsDescendantOf(Workspace) then
			return false
		end
		return candidate:GetAttribute("State") == "Dragged"
			and candidate:GetAttribute("DragOwnerUserId") == localPlayer.UserId
			and isFuel(candidate)
	end)
	return target
end

local function getGeneratorGuidanceTarget(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local presentation = if gameMap ~= nil
		then gameMap:FindFirstChild(GameConfig.RUN_OPENING.PRESENTATION.ROOT_NAME)
		else nil
	local guidanceAnchor = if presentation ~= nil
		then presentation:FindFirstChild(GameConfig.RUN_OPENING.PRESENTATION.GENERATOR_GUIDANCE_ANCHOR_NAME, true)
		else nil
	if guidanceAnchor ~= nil then
		return guidanceAnchor
	end
	return if gameMap ~= nil then gameMap:FindFirstChild("GeneratorMarker") else nil
end

local function getCraftStation(name: string): Instance?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local craftArea = if gameMap ~= nil then gameMap:FindFirstChild(GameConfig.CRAFTING.CRAFT_AREA_NAME) else nil
	return if craftArea ~= nil then craftArea:FindFirstChild(name) else nil
end

local function getGeneratorMarker(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	return if gameMap ~= nil then gameMap:FindFirstChild("GeneratorMarker") else nil
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" and value == value and math.abs(value) < math.huge then math.max(0, value) else 0
end

local function observed(mask: number, actionId: string): boolean
	local bits = TutorialRules.GetObservedBits(actionId) or 0
	return bits ~= 0 and bit32.band(mask, bits) == bits
end

local function findContextTarget(mask: number, maximumDistance: number): (Instance?, OpeningCueArbiter.TargetKind?)
	local selected: Instance? = nil
	local selectedKind: OpeningCueArbiter.TargetKind? = nil
	local selectedDistance = maximumDistance
	local rootPosition = getRootPosition()
	if rootPosition == nil then
		return nil, nil
	end

	local function consider(instance: Instance?, kind: OpeningCueArbiter.TargetKind)
		local position = getWorldPosition(instance)
		if position == nil then
			return
		end
		local distance = (position - rootPosition).Magnitude
		if distance < selectedDistance then
			selected = instance
			selectedKind = kind
			selectedDistance = distance
		end
	end

	if not observed(mask, "BreakOreStage") then
		local ore = findNearest(CollectionService:GetTagged("OreNode"), nil, selectedDistance)
		consider(ore, "Ore")
	end
	if not observed(mask, "ProcessMaterial") then
		consider(getCraftStation(GameConfig.CRAFTING.GRINDER.MODEL_NAME), "Grinder")
	end
	if not observed(mask, "CraftItem") then
		consider(getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME), "Fabricator")
	end
	return selected, selectedKind
end

local function targetIsInView(target: Instance?): boolean
	local camera = Workspace.CurrentCamera
	local targetPosition = getWorldPosition(target)
	if camera == nil or target == nil or targetPosition == nil then
		return false
	end
	local projected, onScreen = camera:WorldToViewportPoint(targetPosition)
	local viewport = camera.ViewportSize
	if
		not onScreen
		or projected.Z <= 0
		or projected.X < 0
		or projected.X > viewport.X
		or projected.Y < 0
		or projected.Y > viewport.Y
	then
		return false
	end

	local ray = targetPosition - camera.CFrame.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if localPlayer.Character ~= nil then { localPlayer.Character } else {}
	params.IgnoreWater = true
	local result = Workspace:Raycast(camera.CFrame.Position, ray, params)
	if result == nil then
		return true
	end
	return result.Instance == target or result.Instance:IsDescendantOf(target)
end

local function findInteractButton(): GuiButton?
	local gameHud = playerGui:FindFirstChild(GameConfig.CRAFTING.GAME_HUD_NAME)
	local controls = if gameHud ~= nil then gameHud:FindFirstChild("DragControls", true) else nil
	local button = if controls ~= nil then controls:FindFirstChild("MineButton", true) else nil
	return if button ~= nil and button:IsA("GuiButton") then button else nil
end

local function cueMaxWidth(viewportWidth: number): number
	return if viewportWidth <= HINTS.SMALL_CUE_VIEWPORT_WIDTH_PIXELS
		then HINTS.SMALL_CUE_MAX_WIDTH_PIXELS
		else HINTS.LANDSCAPE_CUE_MAX_WIDTH_PIXELS
end

local function getInputClass(): string
	local inputType = UserInputService:GetLastInputType()
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(inputType.Name, "Gamepad", 1, true) ~= nil then
		return "Gamepad"
	end
	return "KeyboardMouse"
end

local function clampAxis(value: number, minimum: number, maximum: number, fallback: number): number
	if maximum < minimum then
		return fallback
	end
	return math.clamp(value, minimum, maximum)
end

local function EdgeChevron(props: any)
	local rootRef = React.useRef(nil)
	local arrowRef = React.useRef(nil)
	React.useEffect(function()
		local root = rootRef.current :: Frame?
		local arrow = arrowRef.current :: ImageLabel?
		if root == nil or arrow == nil or not props.visible or props.target == nil then
			if root ~= nil then
				root.Visible = false
			end
			return noop
		end
		local target = props.target :: Instance
		local function update()
			local camera = Workspace.CurrentCamera
			local targetPosition = getWorldPosition(target)
			if camera == nil or targetPosition == nil then
				root.Visible = false
				return
			end
			local host = root.Parent
			if host == nil or not host:IsA("GuiObject") then
				root.Visible = false
				return
			end
			local canvasSize = host.AbsoluteSize
			if canvasSize.X <= 0 or canvasSize.Y <= 0 then
				root.Visible = false
				return
			end

			-- FoundationHUD is a full-bleed ScreenGui. WorldToScreenPoint and the
			-- host's absolute rectangle share that physical screen coordinate
			-- system, while ViewportSize/WorldToViewportPoint omit the top inset.
			local projected = camera:WorldToScreenPoint(targetPosition)
			local projectedLocal = Vector2.new(projected.X, projected.Y) - host.AbsolutePosition
			local center = canvasSize * 0.5
			local direction = projectedLocal - center
			if projected.Z <= 0 then
				direction = -direction
			end
			if direction.Magnitude < 0.001 then
				direction = Vector2.new(0, -1)
			end

			local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
			local desktopScale = props.desktopScale or 1
			local edgeInset = HINTS.EDGE_CHEVRON_SIZE_PIXELS * 0.5 * desktopScale + HINTS.EDGE_CHEVRON_GUTTER_PIXELS
			local horizontalLeft = edgeInset + topLeftInset.X
			local horizontalRight = edgeInset + bottomRightInset.X
			local verticalTop = edgeInset + topLeftInset.Y
			local verticalBottom = edgeInset + bottomRightInset.Y
			local half = Vector2.new(
				math.max(1, (canvasSize.X - horizontalLeft - horizontalRight) * 0.5),
				math.max(1, (canvasSize.Y - verticalTop - verticalBottom) * 0.5)
			)
			local xScale = if math.abs(direction.X) > 0.001 then half.X / math.abs(direction.X) else math.huge
			local yScale = if math.abs(direction.Y) > 0.001 then half.Y / math.abs(direction.Y) else math.huge
			local position = center + direction * math.min(xScale, yScale)
			position = Vector2.new(
				clampAxis(position.X, horizontalLeft, canvasSize.X - horizontalRight, center.X),
				clampAxis(position.Y, verticalTop, canvasSize.Y - verticalBottom, center.Y)
			)
			root.Position = UDim2.fromOffset(math.floor(position.X + 0.5), math.floor(position.Y + 0.5))
			arrow.Rotation = math.deg(math.atan2(direction.Y, direction.X))
			root.Visible = true
		end
		update()
		local connection = RunService.RenderStepped:Connect(update)
		return function()
			connection:Disconnect()
		end
	end, { props.target, props.visible, props.desktopScale })

	return e("Frame", {
		Active = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Colors.Background,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Name = "AdaptiveGuidanceChevron",
		Selectable = false,
		Size = UDim2.fromOffset(HINTS.EDGE_CHEVRON_SIZE_PIXELS, HINTS.EDGE_CHEVRON_SIZE_PIXELS),
		Visible = false,
		ZIndex = 92,
		ref = rootRef,
	}, {
		DesktopContentScale = if props.desktopScale ~= nil and props.desktopScale ~= 1
			then e("UIScale", { Scale = props.desktopScale })
			else nil,
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Stroke = e("UIStroke", { Color = Colors.Accent, Thickness = 1.5, Transparency = 0.04 }),
		Arrow = e("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Image = Moon.ASSETS.Right,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(28, 28),
			ZIndex = 94,
			ref = arrowRef,
		}),
	})
end

local function InteractPulse(props: any)
	React.useEffect(function()
		if not props.visible then
			return noop
		end
		local cancelled = false
		local pulseThread = task.spawn(function()
			local stroke: UIStroke? = nil
			while not cancelled do
				local button = findInteractButton()
				if button == nil then
					task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
					continue
				end
				local currentStroke = Instance.new("UIStroke")
				stroke = currentStroke
				currentStroke.Name = "AdaptiveGuidanceInteractPulse"
				currentStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				currentStroke.Color = Colors.Accent
				currentStroke.Thickness = 3
				currentStroke.Transparency = 0.02
				currentStroke.Parent = button
				if props.reducedMotion then
					while not cancelled and button.Parent ~= nil do
						task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
					end
				else
					local startedAt = os.clock()
					while not cancelled and button.Parent ~= nil do
						local alpha = (
							math.sin((os.clock() - startedAt) * math.pi * 2 / TUTORIAL.ACTIVE_PULSE_SECONDS) + 1
						) * 0.5
						currentStroke.Transparency = 0.08 + alpha * 0.5
						currentStroke.Thickness = 2 + (1 - alpha) * 2
						RunService.RenderStepped:Wait()
					end
				end
				if currentStroke.Parent ~= nil then
					currentStroke:Destroy()
				end
				stroke = nil
			end
			if stroke ~= nil and stroke.Parent ~= nil then
				stroke:Destroy()
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(pulseThread) ~= "dead" and coroutine.running() ~= pulseThread then
				task.cancel(pulseThread)
			end
			local button = findInteractButton()
			local stale = if button ~= nil then button:FindFirstChild("AdaptiveGuidanceInteractPulse") else nil
			if stale ~= nil then
				stale:Destroy()
			end
		end
	end, { props.visible, props.reducedMotion })
	return nil
end

local function InstructionPill(props: any)
	local maximumWidth = math.min(cueMaxWidth(props.viewportSize.X), math.max(1, props.viewportSize.X - 20))
	local width = if props.subtask then maximumWidth * HINTS.SUBTASK_CUE_WIDTH_SCALE else maximumWidth
	return e(Components.MotionPanel, {
		lunar = true,
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, props.topOffset),
		reducedMotion = props.reducedMotion,
		scale = props.desktopScale,
		size = UDim2.fromOffset(width, 40),
		visible = props.visible,
		zIndex = 90,
		children = {
			Icon = e(MoonViews.Icon, {
				asset = Moon.ASSETS.Target,
				position = UDim2.fromOffset(12, 8),
				size = UDim2.fromOffset(24, 24),
				zIndex = 92,
			}),
			Text = e(MoonViews.Text, {
				text = props.text,
				heading = true,
				textSize = 16,
				position = UDim2.fromOffset(44, 0),
				size = UDim2.new(1, -56, 1, 0),
				zIndex = 92,
			}),
		},
	})
end

local function AdaptiveGuidance(props: any)
	local target, setTarget = React.useState({ instance = nil, kind = nil, inView = false } :: GuidanceTarget)
	local contextTarget, setContextTarget =
		React.useState({ instance = nil, kind = nil, inView = false } :: GuidanceTarget)
	local observedMask, setObservedMask = React.useState(0)
	local fighterEngaged, setFighterEngaged = React.useState(false)
	local openingState, setOpeningState = React.useState({} :: any)
	local openingRecoveryPendingRef = React.useRef(false)
	local openingRecoveryCompletedRef = React.useRef(false)
	local sawFirstContactRef = React.useRef(false)
	local victoryHintStartedAtRef = React.useRef(nil)
	local telemetryRevisionRef = React.useRef(0)
	local maximumHintTierRef = React.useRef(0)
	local guidanceEnabledRef = React.useRef(props.helpRequested == true)
	local pendingHelpRequestRef = React.useRef(false)
	local previousTelemetryRef = React.useRef({
		cueId = nil,
		hintTier = 0,
		signature = "",
	} :: TelemetryState)

	React.useEffect(function()
		local maskAttribute = TUTORIAL.CLIENT_OBSERVED_MASK_ATTRIBUTE_NAME
		local function refreshObserved()
			local maskValue = localPlayer:GetAttribute(maskAttribute)
			setObservedMask(if type(maskValue) == "number" then math.max(0, math.floor(maskValue)) else 0)
		end
		refreshObserved()
		local maskConnection = localPlayer:GetAttributeChangedSignal(maskAttribute):Connect(refreshObserved)
		return function()
			maskConnection:Disconnect()
		end
	end, {})

	React.useEffect(function()
		setFighterEngaged(false)
		if props.phase ~= GameConfig.RUN_OPENING.PHASES.FIRST_CONTACT then
			return noop
		end
		local callback = function(data: any)
			if data.accepted == true and data.target ~= nil then
				setFighterEngaged(true)
			end
		end
		Network.Packets.MeleeFeedback.listen(callback)
		return function()
			removePacketListener(Network.Packets.MeleeFeedback, callback)
		end
	end, { props.phase })

	React.useEffect(function()
		local cancelled = false
		local guidanceEnabled = props.helpRequested == true
		if not guidanceEnabled then
			setTarget({ instance = nil, kind = nil, inView = false })
			setContextTarget({ instance = nil, kind = nil, inView = false })
		end
		local function refresh()
			local generator = getGeneratorMarker()
			local shieldActive = generator == nil or generator:GetAttribute("IsActive") ~= false
			local reserveUsed = localPlayer:GetAttribute(GameConfig.RUN_OPENING.OXYGEN_RESERVE.USED_ATTRIBUTE_NAME)
				== true
			local phases = GameConfig.RUN_OPENING.PHASES
			local elapsed = if type(props.phaseStartedAt) == "number"
				then math.max(0, Workspace:GetServerTimeNow() - props.phaseStartedAt)
				else math.huge
			if props.phase == phases.FIRST_CONTACT then
				sawFirstContactRef.current = true
				if not shieldActive then
					openingRecoveryPendingRef.current = true
				end
			elseif props.phase == phases.NORMAL_RUN then
				if shieldActive then
					openingRecoveryPendingRef.current = false
					openingRecoveryCompletedRef.current = true
					if
						victoryHintStartedAtRef.current == nil
						and (
							sawFirstContactRef.current
							or elapsed < GameConfig.RUN_OPENING.POST_VICTORY_GUIDANCE_SECONDS
						)
					then
						victoryHintStartedAtRef.current = os.clock()
					end
				elseif
					not openingRecoveryCompletedRef.current
					and reserveUsed
					and elapsed < GameConfig.RUN_OPENING.POST_VICTORY_GUIDANCE_SECONDS
				then
					openingRecoveryPendingRef.current = true
				end
			else
				openingRecoveryPendingRef.current = false
				openingRecoveryCompletedRef.current = false
				sawFirstContactRef.current = false
				victoryHintStartedAtRef.current = nil
			end
			-- Keep only the inexpensive recovery history current while coaching is off.
			-- No world-item/ore scans or visibility rays run until Guide Me is enabled.
			if not guidanceEnabled or props.phase == phases.BLACKOUT or props.phase == phases.PREPARATION then
				return
			end
			local oxygenTier = numberAttribute(localPlayer, UpgradeCatalog.GetOxygenTierAttributeName())
			local openingTarget: Instance?
			local targetKind: OpeningCueArbiter.TargetKind? = nil
			if props.phase == phases.NORMAL_RUN and shieldActive and oxygenTier == 0 then
				openingTarget = getCraftStation(GameConfig.CRAFTING.FABRICATOR_NAME)
				targetKind = "Fabricator"
			elseif
				props.phase == phases.RESTORE_GENERATOR
				or (not shieldActive and (props.phase == phases.FIRST_CONTACT or openingRecoveryPendingRef.current))
			then
				local carryingFuel = findCarriedFuel() ~= nil
				openingTarget = if carryingFuel then getGeneratorGuidanceTarget() else findEmergencyFuel()
				targetKind = if carryingFuel then "GeneratorIntake" else "Fuel"
			end
			setOpeningState({
				shieldActive = shieldActive,
				fuelBlocked = Workspace:GetAttribute(GameConfig.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME)
					== true,
				openingReserveUsed = reserveUsed,
				openingRecoveryPending = openingRecoveryPendingRef.current,
				oxygenTier = oxygenTier,
				postVictoryHintElapsed = if victoryHintStartedAtRef.current ~= nil
					then os.clock() - victoryHintStartedAtRef.current
					else nil,
			})
			setTarget({
				instance = openingTarget,
				kind = targetKind,
				inView = targetIsInView(openingTarget),
			})

			local nextContextTarget: Instance?
			local nextContextKind: OpeningCueArbiter.TargetKind?
			if props.phase == phases.NORMAL_RUN then
				nextContextTarget, nextContextKind = findContextTarget(observedMask, HINTS.CONTEXT_HELP_RADIUS_STUDS)
			end
			setContextTarget({
				instance = nextContextTarget,
				kind = nextContextKind,
				inView = targetIsInView(nextContextTarget),
			})
		end
		refresh()
		local refreshThread = task.spawn(function()
			while not cancelled do
				task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
				if not cancelled then
					refresh()
				end
			end
		end)
		return function()
			cancelled = true
			if coroutine.status(refreshThread) ~= "dead" and coroutine.running() ~= refreshThread then
				task.cancel(refreshThread)
			end
		end
	end, { props.phase, props.phaseStartedAt, props.helpRequested, observedMask })

	local phaseElapsed = if type(props.phaseStartedAt) == "number"
		then math.max(0, props.now - props.phaseStartedAt)
		else 0
	local cue = OpeningCueArbiter.Resolve({
		phase = props.phase,
		phaseElapsed = phaseElapsed,
		helpRequested = props.helpRequested == true,
		blocked = props.visible ~= true or props.blocked == true,
		carryingFuel = target.kind == "GeneratorIntake",
		targetAvailable = target.instance ~= nil,
		targetInView = target.inView,
		fighterEngaged = fighterEngaged,
		contextTargetKind = contextTarget.kind,
		contextTargetInView = contextTarget.inView,
		shieldActive = openingState.shieldActive,
		fuelBlocked = openingState.fuelBlocked,
		openingReserveUsed = openingState.openingReserveUsed,
		openingRecoveryPending = openingState.openingRecoveryPending,
		oxygenTier = openingState.oxygenTier,
		postVictoryHintElapsed = openingState.postVictoryHintElapsed,
	})
	local cueTarget = if cue ~= nil
			and (cue.targetKind == "Fuel" or cue.targetKind == "GeneratorIntake" or cue.id == "PostVictoryOxygen")
		then target.instance
		else if cue ~= nil then contextTarget.instance else nil
	local telemetryCueId = if cue ~= nil then OpeningCueArbiter.GetTelemetryCueId(cue) else nil
	local hintTier = if cue ~= nil then OpeningCueArbiter.GetHintTier(cue) else 0
	local helpRequested = props.helpRequested == true
	local telemetrySignature = if telemetryCueId ~= nil and cue ~= nil
		then `{telemetryCueId}:{hintTier}:{cue.targetPresentation}:{if helpRequested then "Help" else "Automatic"}`
		else ""

	React.useEffect(function()
		if not helpRequested then
			pendingHelpRequestRef.current = false
		elseif not guidanceEnabledRef.current then
			pendingHelpRequestRef.current = true
		end
		guidanceEnabledRef.current = helpRequested
		local previous = previousTelemetryRef.current :: TelemetryState
		if telemetrySignature == previous.signature then
			return noop
		end

		local outgoingCueId = telemetryCueId
		local reason: string
		if outgoingCueId == nil then
			outgoingCueId = previous.cueId
			reason = "Resolved"
		elseif pendingHelpRequestRef.current then
			reason = "HelpRequested"
		elseif previous.cueId == nil then
			reason = "Shown"
		elseif hintTier > previous.hintTier then
			reason = "Escalated"
		elseif outgoingCueId ~= previous.cueId then
			reason = "Shown"
		else
			reason = "Resolved"
		end

		maximumHintTierRef.current = math.max(maximumHintTierRef.current, hintTier)
		if outgoingCueId ~= nil then
			telemetryRevisionRef.current = math.min(4294967295, telemetryRevisionRef.current + 1)
			FoundationNetwork.Packets.GuidanceCueTelemetry.send({
				cueId = outgoingCueId,
				cueRevision = telemetryRevisionRef.current,
				reason = reason,
				maxHintTier = maximumHintTierRef.current,
				inputClass = getInputClass(),
			})
		end
		if telemetryCueId ~= nil then
			pendingHelpRequestRef.current = false
		end
		previousTelemetryRef.current = {
			cueId = telemetryCueId,
			hintTier = hintTier,
			signature = telemetrySignature,
		}
		return noop
	end, { telemetrySignature, helpRequested })

	React.useEffect(function()
		if cue == nil or cue.targetPresentation ~= "Highlight" or cueTarget == nil then
			return noop
		end
		local highlight = Instance.new("Highlight")
		highlight.Name = "AdaptiveGuidanceTargetHighlight"
		highlight.Adornee = cueTarget
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		local color = if cue.targetKind == "Fuel" then TUTORIAL.FUEL_HIGHLIGHT_COLOR else Colors.Accent
		highlight.FillColor = color
		highlight.FillTransparency = if cue.targetKind == "Fuel"
			then TUTORIAL.FUEL_HIGHLIGHT_FILL_TRANSPARENCY
			else TUTORIAL.HIGHLIGHT_FILL_TRANSPARENCY
		highlight.OutlineColor = color
		highlight.OutlineTransparency = if cue.targetKind == "Fuel"
			then TUTORIAL.FUEL_HIGHLIGHT_OUTLINE_TRANSPARENCY
			else TUTORIAL.HIGHLIGHT_OUTLINE_TRANSPARENCY
		highlight.Parent = Workspace
		return function()
			highlight:Destroy()
		end
	end, { cueTarget, if cue ~= nil then cue.targetKind else nil, if cue ~= nil then cue.targetPresentation else nil })

	if props.helpRequested ~= true then
		return nil
	end

	return e(React.Fragment, nil, {
		Chevron = e(EdgeChevron, {
			desktopScale = props.desktopScale,
			target = cueTarget,
			visible = cue ~= nil and cue.targetPresentation == "EdgeChevron",
		}),
		Interact = e(InteractPulse, {
			reducedMotion = props.reducedMotion,
			visible = cue ~= nil and cue.pulseInteract,
		}),
		Instruction = e(InstructionPill, {
			compact = props.compact,
			desktopScale = props.desktopScale,
			reducedMotion = props.reducedMotion,
			subtask = cue ~= nil and cue.id == "RestoreEmergencyFuel",
			text = if cue ~= nil then cue.instruction or "" else "",
			topOffset = props.instructionTopOffset,
			viewportSize = props.viewportSize,
			visible = cue ~= nil and cue.instruction ~= nil,
		}),
	})
end

return AdaptiveGuidance
