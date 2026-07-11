--!strict

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)

type DragStateData = {
	accepted: boolean,
	item: Instance?,
	revision: number,
	reason: number,
}

type IntakeAppearance = {
	part: BasePart,
	color: Color3,
	transparency: number,
}

type DesktopDragData = {
	depth: number,
	hitOffset: Vector3,
	rotation: CFrame,
}

type ItemHighlightMode = "Hover" | "Drag"

local WORLD_ITEM_TAG = "WorldItem"
local ORE_NODE_TAG = "OreNode"
local GAME_HUD_NAME = "GameHUD"
local FUEL_INTAKE_NAME = "FuelIntake"
local SACK_STORE_PROMPT_NAME = "SackStorePrompt"
local EAT_PROMPT_NAME = "EatPrompt"
local VECTOR_EPSILON = 1e-4
local DESKTOP_HOVER_UPDATE_INTERVAL = 1 / GameConfig.WORLD_ITEMS.DESKTOP_HOVER_UPDATE_HZ
local INTAKE_ACTIVE_COLOR = Color3.fromRGB(224, 58, 58)
local INTAKE_ACTIVE_TRANSPARENCY = 0.5

local DROP_BUTTON_NAMES = { "DropButton", "Drop" }
local STORE_BUTTON_NAMES = { "StoreButton", "Store" }
local DROP_LAST_BUTTON_NAMES = { "DropLastButton", "DropLast" }
local EAT_BUTTON_NAMES = { "EatButton", "Eat" }

local Packets = Network.Packets
local WorldItemAction = Network.WorldItemAction
local SackAction = Network.SackAction
local ConsumableAction = Network.ConsumableAction
local localPlayer = Players.LocalPlayer

local InteractionController = {
	Priority = 30,
}

local interactionRaycastParams = RaycastParams.new()
interactionRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
interactionRaycastParams.IgnoreWater = false

local activeDraggedItem: BasePart? = nil
local activeRevision = 0
local dragUsesTouch = false
local endingDrag = false
local pendingDraggedItem: BasePart? = nil
local pendingDragUsesTouch = false
local primaryMouseHeld = false
local pendingDesktopDragData: DesktopDragData? = nil
local activeDesktopDragData: DesktopDragData? = nil
local desktopPresentedPosition: Vector3? = nil
local desktopRenderConnection: RBXScriptConnection? = nil
local hoveredWorldItem: BasePart? = nil
local hoverElapsed = 0

local rightMousePending = false
local rightMouseStartedAt = 0
local rightMouseMovement = 0

local cachedAnimator: Animator? = nil
local cachedSwingTrack: AnimationTrack? = nil
local lastSwingAt = -math.huge
local swingSequence = 0
local warnedAnimationFallback = false

local dropButton: GuiButton? = nil
local storeButton: GuiButton? = nil
local dropLastButton: GuiButton? = nil
local eatButton: GuiButton? = nil
local sackStorePrompt: TextLabel? = nil
local sackStorePromptScale: UIScale? = nil
local sackStorePromptTween: Tween? = nil
local sackStorePromptScaleTween: Tween? = nil
local sackStorePromptShown = false
local sackStorePromptRevision = 0
local eatPrompt: TextLabel? = nil
local eatPromptScale: UIScale? = nil
local eatPromptTween: Tween? = nil
local eatPromptScaleTween: Tween? = nil
local eatPromptShown = false
local eatPromptRevision = 0
local intakeAppearance: IntakeAppearance? = nil

local dragUpdatePayload = {
	revision = 0,
	position = Vector3.zero,
}
local storeRequestPayload = {
	action = SackAction.StoreDragged,
	item = nil,
}
local dropLastRequestPayload = {
	action = SackAction.DropLast,
	item = nil,
}

local swingAnimation = Instance.new("Animation")
swingAnimation.Name = "PickaxeSwing"
swingAnimation.AnimationId = GameConfig.MINING.ANIMATION_ID

local itemHighlight = Instance.new("Highlight")
itemHighlight.Enabled = false
itemHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
itemHighlight.Parent = Workspace

local function getRootPart(): BasePart?
	local character = localPlayer.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function refreshRaycastFilter()
	local excluded: { Instance } = {}
	local character = localPlayer.Character
	if character then
		table.insert(excluded, character)
	end
	if activeDraggedItem then
		table.insert(excluded, activeDraggedItem)
	end
	interactionRaycastParams.FilterDescendantsInstances = excluded
end

local function getScreenPosition(input: InputObject): Vector2
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		return UserInputService:GetMouseLocation()
	end
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function raycastFromScreen(screenPosition: Vector2, interactionDistance: number): RaycastResult?
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if not camera or not root then
		return nil
	end

	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local rayLength = (ray.Origin - root.Position).Magnitude + interactionDistance
	return Workspace:Raycast(ray.Origin, ray.Direction * rayLength, interactionRaycastParams)
end

local function getDirectWorldItem(screenPosition: Vector2): (BasePart?, Vector3?)
	local camera = Workspace.CurrentCamera
	local root = getRootPart()
	if not camera or not root then
		return nil, nil
	end

	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local result = Workspace:Raycast(
		ray.Origin,
		ray.Direction * GameConfig.WORLD_ITEMS.SELECTION_RAY_DISTANCE,
		interactionRaycastParams
	)
	if not result then
		return nil, nil
	end
	local target = result.Instance
	if
		target:IsA("BasePart")
		and CollectionService:HasTag(target, WORLD_ITEM_TAG)
		and target:GetAttribute("State") == "World"
		and target:GetAttribute("DragOwnerUserId") == 0
		and (target.Position - root.Position).Magnitude <= GameConfig.WORLD_ITEMS.GRAB_DISTANCE
	then
		return target, result.Position
	end
	return nil, nil
end

local function findTaggedAncestor(instance: Instance, tagName: string): Instance?
	local current: Instance? = instance
	while current and current ~= Workspace do
		if CollectionService:HasTag(current, tagName) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function getWorldPosition(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function getNearestOreNode(): Instance?
	local root = getRootPart()
	if not root then
		return nil
	end

	local nearest: Instance? = nil
	local nearestDistance = GameConfig.MINING.REACH
	for _, candidate in CollectionService:GetTagged(ORE_NODE_TAG) do
		if candidate:IsDescendantOf(Workspace) and candidate:GetAttribute("Stage") ~= "Depleted" then
			local position = getWorldPosition(candidate)
			if position then
				local distance = (position - root.Position).Magnitude
				if distance <= nearestDistance then
					nearest = candidate
					nearestDistance = distance
				end
			end
		end
	end
	return nearest
end

local function getMiningTarget(screenPosition: Vector2): Instance?
	local result = raycastFromScreen(screenPosition, GameConfig.MINING.REACH)
	if result then
		local targetedNode = findTaggedAncestor(result.Instance, ORE_NODE_TAG)
		if targetedNode then
			return targetedNode
		end
	end
	return getNearestOreNode()
end

local function getSwingTrack(): AnimationTrack?
	local character = localPlayer.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	if cachedAnimator == animator and cachedSwingTrack then
		return cachedSwingTrack
	end

	local succeeded, result = pcall(function()
		return animator:LoadAnimation(swingAnimation)
	end)
	if not succeeded then
		return nil
	end

	local track = result :: AnimationTrack
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	cachedAnimator = animator
	cachedSwingTrack = track
	return track
end

local function sendMiningHit(screenPosition: Vector2, usesTouch: boolean)
	local aimPosition = if usesTouch then screenPosition else UserInputService:GetMouseLocation()
	Packets.MiningRequest.send({
		target = getMiningTarget(aimPosition),
	})
end

local function startPickaxeSwing(screenPosition: Vector2, usesTouch: boolean)
	local now = os.clock()
	if now - lastSwingAt < GameConfig.MINING.SWING_COOLDOWN_SECONDS then
		return
	end
	lastSwingAt = now
	swingSequence += 1
	local sequence = swingSequence
	local hitSent = false
	local markerConnection: RBXScriptConnection? = nil

	local function sendHit()
		if hitSent or sequence ~= swingSequence then
			return
		end
		hitSent = true
		if markerConnection then
			markerConnection:Disconnect()
			markerConnection = nil
		end
		sendMiningHit(screenPosition, usesTouch)
	end

	local track = getSwingTrack()
	if track then
		markerConnection = track:GetMarkerReachedSignal(GameConfig.MINING.ANIMATION_MARKER):Connect(sendHit)
		pcall(function()
			track:Play()
		end)
	end

	task.delay(GameConfig.MINING.ANIMATION_HIT_FALLBACK_SECONDS, function()
		if hitSent or sequence ~= swingSequence then
			return
		end
		if not warnedAnimationFallback then
			warnedAnimationFallback = true
			warn(
				`[InteractionController] Animation marker "{GameConfig.MINING.ANIMATION_MARKER}" did not fire; using configured hit fallback`
			)
		end
		sendHit()
	end)
end

local function getEquippedItemType(): string?
	local equippedItemType = localPlayer:GetAttribute("EquippedItemType")
	if type(equippedItemType) == "string" then
		return equippedItemType
	end
	return nil
end

local function isSackEquipped(): boolean
	return getEquippedItemType() == "Sack"
end

local function isConsumable(item: BasePart?): boolean
	if item == nil then
		return false
	end
	local hungerRestore = item:GetAttribute("HungerRestore")
	return type(hungerRestore) == "number" and hungerRestore > 0
end

local function findFuelIntake(): BasePart?
	local gameMap = Workspace:FindFirstChild("GameMap")
	local generator = if gameMap then gameMap:FindFirstChild("Generator") else nil
	local intake = if generator then generator:FindFirstChild(FUEL_INTAKE_NAME) else nil
	if intake and intake:IsA("BasePart") then
		return intake
	end
	return nil
end

local function restoreFuelIntake()
	local appearance = intakeAppearance
	if not appearance then
		return
	end
	if appearance.part.Parent then
		appearance.part.Color = appearance.color
		appearance.part.Transparency = appearance.transparency
	end
	intakeAppearance = nil
end

local function updateFuelIntakePresentation()
	local item = activeDraggedItem
	local fuelValue = if item then item:GetAttribute("FuelValue") else nil
	local shouldShow = item ~= nil and type(fuelValue) == "number" and fuelValue > 0
	if not shouldShow then
		restoreFuelIntake()
		return
	end

	local intake = findFuelIntake()
	if not intake then
		restoreFuelIntake()
		return
	end
	if intakeAppearance and intakeAppearance.part ~= intake then
		restoreFuelIntake()
	end
	if not intakeAppearance then
		intakeAppearance = {
			part = intake,
			color = intake.Color,
			transparency = intake.Transparency,
		}
	end
	intake.Color = INTAKE_ACTIVE_COLOR
	intake.Transparency = INTAKE_ACTIVE_TRANSPARENCY
end

local function updateMobileControls()
	local dragging = activeDraggedItem ~= nil
	local draggingConsumable = isConsumable(activeDraggedItem)
	local sackEquipped = isSackEquipped()
	local touchEnabled = UserInputService.TouchEnabled
	local touchDragging = touchEnabled and dragging and dragUsesTouch
	local sackCountValue = localPlayer:GetAttribute("SackCount")
	local sackCapacityValue = localPlayer:GetAttribute("SackCapacity")
	local sackHasItems = type(sackCountValue) == "number" and sackCountValue > 0
	local sackAtCapacity = type(sackCountValue) == "number"
		and type(sackCapacityValue) == "number"
		and sackCountValue >= sackCapacityValue
	local canStore = sackEquipped and not sackAtCapacity
	if dropButton then
		dropButton.Visible = touchDragging
	end
	if storeButton then
		storeButton.Visible = touchDragging and canStore
	end
	if eatButton then
		eatButton.Visible = touchDragging and draggingConsumable and not canStore
	end
	if dropLastButton then
		dropLastButton.Visible = touchEnabled and not dragging and sackEquipped and sackHasItems
	end
end

local function isDesktopPointerAvailable(): boolean
	return UserInputService.MouseEnabled and UserInputService.KeyboardEnabled
end

local function isSackAtCapacity(): boolean
	local count = localPlayer:GetAttribute("SackCount")
	local capacity = localPlayer:GetAttribute("SackCapacity")
	return type(count) == "number" and type(capacity) == "number" and count >= capacity
end

local function setItemHighlight(item: BasePart?, mode: ItemHighlightMode?)
	if item == nil or mode == nil then
		itemHighlight.Adornee = nil
		itemHighlight.Enabled = false
		return
	end

	if mode == "Hover" then
		itemHighlight.FillColor = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_FILL_COLOR
		itemHighlight.FillTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_FILL_TRANSPARENCY
		itemHighlight.OutlineColor = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_OUTLINE_COLOR
		itemHighlight.OutlineTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_OUTLINE_TRANSPARENCY
	else
		itemHighlight.FillColor = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_FILL_COLOR
		itemHighlight.FillTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_FILL_TRANSPARENCY
		itemHighlight.OutlineColor = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_OUTLINE_COLOR
		itemHighlight.OutlineTransparency = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_OUTLINE_TRANSPARENCY
	end
	itemHighlight.Adornee = item
	itemHighlight.Enabled = true
end

local function setSackStorePromptVisible(visible: boolean)
	local prompt = sackStorePrompt
	if not prompt or sackStorePromptShown == visible then
		return
	end

	sackStorePromptShown = visible
	sackStorePromptRevision += 1
	local revision = sackStorePromptRevision
	if sackStorePromptTween then
		sackStorePromptTween:Cancel()
	end
	if sackStorePromptScaleTween then
		sackStorePromptScaleTween:Cancel()
	end

	local scale = sackStorePromptScale
	if visible then
		prompt.Visible = true
		prompt.TextTransparency = 1
		prompt.TextStrokeTransparency = 1
		prompt.BackgroundTransparency = 1
		if scale then
			scale.Scale = 0.96
		end

		local promptTween = TweenService:Create(
			prompt,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				BackgroundTransparency = 0.04,
				TextTransparency = 0,
				TextStrokeTransparency = 0.72,
			}
		)
		sackStorePromptTween = promptTween
		promptTween:Play()
		if scale then
			local scaleTween = TweenService:Create(
				scale,
				TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			sackStorePromptScaleTween = scaleTween
			scaleTween:Play()
		end
		return
	end

	local promptTween = TweenService:Create(
		prompt,
		TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}
	)
	sackStorePromptTween = promptTween
	promptTween:Play()
	if scale then
		local scaleTween = TweenService:Create(
			scale,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.98 }
		)
		sackStorePromptScaleTween = scaleTween
		scaleTween:Play()
	end
	task.spawn(function()
		promptTween.Completed:Wait()
		if sackStorePromptRevision == revision and not sackStorePromptShown then
			prompt.Visible = false
		end
	end)
end

local function setEatPromptVisible(visible: boolean)
	local prompt = eatPrompt
	if not prompt or eatPromptShown == visible then
		return
	end

	eatPromptShown = visible
	eatPromptRevision += 1
	local revision = eatPromptRevision
	if eatPromptTween then
		eatPromptTween:Cancel()
	end
	if eatPromptScaleTween then
		eatPromptScaleTween:Cancel()
	end

	local scale = eatPromptScale
	if visible then
		prompt.Visible = true
		prompt.TextTransparency = 1
		prompt.TextStrokeTransparency = 1
		prompt.BackgroundTransparency = 1
		if scale then
			scale.Scale = 0.96
		end

		local promptTween = TweenService:Create(
			prompt,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				BackgroundTransparency = 0.04,
				TextTransparency = 0,
				TextStrokeTransparency = 0.72,
			}
		)
		eatPromptTween = promptTween
		promptTween:Play()
		if scale then
			local scaleTween = TweenService:Create(
				scale,
				TweenInfo.new(GameConfig.HUD.STORE_PROMPT_SHOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			eatPromptScaleTween = scaleTween
			scaleTween:Play()
		end
		return
	end

	local promptTween = TweenService:Create(
		prompt,
		TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}
	)
	eatPromptTween = promptTween
	promptTween:Play()
	if scale then
		local scaleTween = TweenService:Create(
			scale,
			TweenInfo.new(GameConfig.HUD.STORE_PROMPT_HIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.98 }
		)
		eatPromptScaleTween = scaleTween
		scaleTween:Play()
	end
	task.spawn(function()
		promptTween.Completed:Wait()
		if eatPromptRevision == revision and not eatPromptShown then
			prompt.Visible = false
		end
	end)
end

local function updateDesktopStorePrompt()
	local draggingWithMouse = activeDraggedItem ~= nil and not dragUsesTouch and not endingDrag
	local target = if draggingWithMouse then activeDraggedItem else hoveredWorldItem
	local hasTarget = target ~= nil
	local shouldShow = isDesktopPointerAvailable()
		and workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("IsAlive") == true
		and isSackEquipped()
		and not isSackAtCapacity()
		and pendingDraggedItem == nil
		and hasTarget
	setSackStorePromptVisible(shouldShow)
end

local function updateDesktopEatPrompt()
	local storeTakesPriority = isSackEquipped() and not isSackAtCapacity()
	local shouldShow = isDesktopPointerAvailable()
		and workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("IsAlive") == true
		and activeDraggedItem == nil
		and pendingDraggedItem == nil
		and isConsumable(hoveredWorldItem)
		and not storeTakesPriority
	setEatPromptVisible(shouldShow)
end

local function setHoveredWorldItem(item: BasePart?)
	if hoveredWorldItem == item then
		updateDesktopStorePrompt()
		updateDesktopEatPrompt()
		return
	end
	hoveredWorldItem = item
	if not activeDraggedItem and not pendingDraggedItem then
		setItemHighlight(item, if item then "Hover" else nil)
	end
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
end

local function updateDesktopHover()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
	then
		setHoveredWorldItem(nil)
		return
	end
	if activeDraggedItem or pendingDraggedItem then
		setHoveredWorldItem(nil)
		return
	end

	local item = getDirectWorldItem(UserInputService:GetMouseLocation())
	setHoveredWorldItem(item)
end

local function createDesktopDragData(item: BasePart, hitPosition: Vector3): DesktopDragData?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	local mousePosition = UserInputService:GetMouseLocation()
	local ray = camera:ScreenPointToRay(mousePosition.X, mousePosition.Y)
	local initialDepth = (hitPosition - ray.Origin):Dot(ray.Direction)
	return {
		depth = math.max(
			GameConfig.WORLD_ITEMS.DESKTOP_MIN_DRAG_DEPTH,
			initialDepth - GameConfig.WORLD_ITEMS.DESKTOP_DRAG_DEPTH_BIAS
		),
		hitOffset = item.CFrame:PointToObjectSpace(hitPosition),
		rotation = item.CFrame.Rotation,
	}
end

local function getDesktopDragPosition(): Vector3?
	local data = activeDesktopDragData
	local root = getRootPart()
	local camera = Workspace.CurrentCamera
	if not data or not root or not camera then
		return nil
	end

	local mousePosition = UserInputService:GetMouseLocation()
	local ray = camera:ScreenPointToRay(mousePosition.X, mousePosition.Y)
	local grabbedPoint = ray.Origin + ray.Direction * data.depth
	local grabbedOffset = grabbedPoint - root.Position
	if grabbedOffset.Magnitude > GameConfig.WORLD_ITEMS.DESKTOP_MAX_DRAG_DISTANCE then
		grabbedPoint = root.Position + grabbedOffset.Unit * GameConfig.WORLD_ITEMS.DESKTOP_MAX_DRAG_DISTANCE
	end

	local targetPosition = grabbedPoint - data.rotation:VectorToWorldSpace(data.hitOffset)
	local centerOffset = targetPosition - root.Position

	-- Mirror the server obstruction clamp so prediction cannot visually pull through a wall.
	if centerOffset.Magnitude > VECTOR_EPSILON then
		local obstruction = Workspace:Raycast(root.Position, centerOffset, interactionRaycastParams)
		if obstruction then
			local clearance = GameConfig.WORLD_ITEMS.ITEM_SIZE / 2
			local travelDistance = math.max(0, obstruction.Distance - clearance)
			targetPosition = root.Position + centerOffset.Unit * travelDistance
		end
	end

	return targetPosition
end

local function clearDesktopDragPresentation()
	if desktopRenderConnection then
		desktopRenderConnection:Disconnect()
		desktopRenderConnection = nil
	end
	setItemHighlight(nil, nil)
	activeDesktopDragData = nil
	desktopPresentedPosition = nil
end

local function beginDesktopDragPresentation(item: BasePart, data: DesktopDragData, initialPosition: Vector3?)
	if desktopRenderConnection then
		desktopRenderConnection:Disconnect()
	end

	activeDesktopDragData = data
	desktopPresentedPosition = initialPosition or item.Position
	setItemHighlight(item, "Drag")

	-- The server remains authoritative at the configured packet rate; this active-only loop removes visual stepping locally.
	desktopRenderConnection = RunService.RenderStepped:Connect(function(deltaTime)
		if activeDraggedItem ~= item or dragUsesTouch or not item:IsDescendantOf(Workspace) then
			setItemHighlight(nil, nil)
			return
		end

		local presentedPosition = desktopPresentedPosition or item.Position
		if not endingDrag then
			local targetPosition = getDesktopDragPosition()
			if targetPosition then
				local alpha = 1 - math.exp(-GameConfig.WORLD_ITEMS.DESKTOP_DRAG_RESPONSIVENESS * math.max(deltaTime, 0))
				presentedPosition = presentedPosition:Lerp(targetPosition, math.clamp(alpha, 0, 1))
				desktopPresentedPosition = presentedPosition
			end
		end

		item.CFrame = CFrame.new(presentedPosition) * data.rotation
	end)
end

local function clearDragState()
	clearDesktopDragPresentation()
	activeDraggedItem = nil
	activeRevision = 0
	dragUsesTouch = false
	endingDrag = false
	pendingDraggedItem = nil
	pendingDragUsesTouch = false
	pendingDesktopDragData = nil
	refreshRaycastFilter()
	updateFuelIntakePresentation()
	updateMobileControls()
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	updateDesktopHover()
end

local function requestEndDrag()
	local item = activeDraggedItem
	if not item or endingDrag then
		return
	end
	endingDrag = true
	Packets.WorldItemRequest.send({
		action = WorldItemAction.EndDrag,
		item = nil,
		revision = activeRevision,
	})
	if not dragUsesTouch then
		clearDesktopDragPresentation()
		if item:IsDescendantOf(Workspace) then
			item.Anchored = false
			item.CanCollide = true
			item.CanTouch = true
		end
	end
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
end

local function requestStoreDraggedItem()
	if activeDraggedItem and isSackEquipped() then
		Packets.SackRequest.send(storeRequestPayload)
	end
end

local function requestStoreHoveredItem()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or activeDraggedItem
		or pendingDraggedItem
		or not isSackEquipped()
		or isSackAtCapacity()
	then
		return
	end
	local item = getDirectWorldItem(UserInputService:GetMouseLocation())
	if not item then
		setHoveredWorldItem(nil)
		return
	end

	Packets.SackRequest.send({
		action = SackAction.StoreWorldItem,
		item = item,
	})
	setHoveredWorldItem(nil)
end

local function requestEatItem(item: BasePart?)
	if item == nil or not isConsumable(item) then
		return
	end
	Packets.ConsumableRequest.send({
		action = ConsumableAction.Eat,
		item = item,
	})
end

local function requestEatHoveredItem()
	if
		not isDesktopPointerAvailable()
		or workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("IsAlive") ~= true
		or activeDraggedItem ~= nil
		or pendingDraggedItem ~= nil
	then
		return
	end

	local item = getDirectWorldItem(UserInputService:GetMouseLocation())
	if not isConsumable(item) then
		setHoveredWorldItem(nil)
		return
	end
	requestEatItem(item)
	setHoveredWorldItem(nil)
end

local function requestEatDraggedItem()
	if UserInputService.TouchEnabled and dragUsesTouch then
		requestEatItem(activeDraggedItem)
	end
end

local function requestDropLastItem()
	if not activeDraggedItem and not pendingDraggedItem and isSackEquipped() then
		Packets.SackRequest.send(dropLastRequestPayload)
	end
end

local function requestBeginDrag(item: BasePart, usesTouch: boolean, hitPosition: Vector3?)
	if activeDraggedItem or pendingDraggedItem then
		return
	end
	local revisionAttribute = item:GetAttribute("Revision")
	local revision = if type(revisionAttribute) == "number" then revisionAttribute else 0
	pendingDraggedItem = item
	pendingDragUsesTouch = usesTouch
	pendingDesktopDragData = if not usesTouch and hitPosition then createDesktopDragData(item, hitPosition) else nil
	setHoveredWorldItem(nil)
	if not usesTouch then
		setItemHighlight(item, "Drag")
	end
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	Packets.WorldItemRequest.send({
		action = WorldItemAction.BeginDrag,
		item = item,
		revision = revision,
	})
end

local function findGuiButton(gameHUD: Instance, names: { string }): GuiButton?
	for _, name in names do
		local instance = gameHUD:FindFirstChild(name, true)
		if instance and instance:IsA("GuiButton") then
			return instance
		end
	end
	return nil
end

local function tryBindHudControls(playerGui: PlayerGui): boolean
	local gameHUD = playerGui:FindFirstChild(GAME_HUD_NAME)
	if not gameHUD then
		return false
	end

	if not dropButton or not dropButton:IsDescendantOf(gameHUD) then
		dropButton = findGuiButton(gameHUD, DROP_BUTTON_NAMES)
		if dropButton then
			dropButton.Activated:Connect(requestEndDrag)
		end
	end
	if not storeButton or not storeButton:IsDescendantOf(gameHUD) then
		storeButton = findGuiButton(gameHUD, STORE_BUTTON_NAMES)
		if storeButton then
			storeButton.Activated:Connect(requestStoreDraggedItem)
		end
	end
	if not dropLastButton or not dropLastButton:IsDescendantOf(gameHUD) then
		dropLastButton = findGuiButton(gameHUD, DROP_LAST_BUTTON_NAMES)
		if dropLastButton then
			dropLastButton.Activated:Connect(requestDropLastItem)
		end
	end
	if not eatButton or not eatButton:IsDescendantOf(gameHUD) then
		eatButton = findGuiButton(gameHUD, EAT_BUTTON_NAMES)
		if eatButton then
			eatButton.Activated:Connect(requestEatDraggedItem)
		end
	end
	if not sackStorePrompt or not sackStorePrompt:IsDescendantOf(gameHUD) then
		local prompt = gameHUD:FindFirstChild(SACK_STORE_PROMPT_NAME)
		if prompt and prompt:IsA("TextLabel") then
			sackStorePrompt = prompt
			local scale = prompt:FindFirstChild("MissionControlScale")
			sackStorePromptScale = if scale and scale:IsA("UIScale") then scale else nil
			sackStorePromptShown = false
			prompt.Visible = false
		end
	end
	if not eatPrompt or not eatPrompt:IsDescendantOf(gameHUD) then
		local prompt = gameHUD:FindFirstChild(EAT_PROMPT_NAME)
		if prompt and prompt:IsA("TextLabel") then
			eatPrompt = prompt
			local scale = prompt:FindFirstChild("MissionControlScale")
			eatPromptScale = if scale and scale:IsA("UIScale") then scale else nil
			eatPromptShown = false
			prompt.Visible = false
		end
	end

	updateMobileControls()
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	return dropButton ~= nil
		and storeButton ~= nil
		and dropLastButton ~= nil
		and eatButton ~= nil
		and sackStorePrompt ~= nil
		and eatPrompt ~= nil
end

local function watchHudControls(playerGui: PlayerGui)
	playerGui.DescendantAdded:Connect(function(instance)
		if
			instance.Name == GAME_HUD_NAME
			or instance.Name == DROP_BUTTON_NAMES[1]
			or instance.Name == DROP_BUTTON_NAMES[2]
			or instance.Name == STORE_BUTTON_NAMES[1]
			or instance.Name == STORE_BUTTON_NAMES[2]
			or instance.Name == DROP_LAST_BUTTON_NAMES[1]
			or instance.Name == DROP_LAST_BUTTON_NAMES[2]
			or instance.Name == EAT_BUTTON_NAMES[1]
			or instance.Name == EAT_BUTTON_NAMES[2]
			or instance.Name == SACK_STORE_PROMPT_NAME
			or instance.Name == EAT_PROMPT_NAME
		then
			task.defer(tryBindHudControls, playerGui)
		end
	end)

	task.spawn(function()
		local gameHUD = playerGui:WaitForChild(GAME_HUD_NAME)
		while not tryBindHudControls(playerGui) do
			gameHUD.DescendantAdded:Wait()
		end
	end)
end

local function getMobileDragPosition(): Vector3?
	local root = getRootPart()
	local camera = Workspace.CurrentCamera
	if not root or not camera then
		return nil
	end

	local look = camera.CFrame.LookVector
	local horizontalLook = Vector3.new(look.X, 0, look.Z)
	if horizontalLook.Magnitude < VECTOR_EPSILON then
		local rootLook = root.CFrame.LookVector
		horizontalLook = Vector3.new(rootLook.X, 0, rootLook.Z)
	end
	if horizontalLook.Magnitude < VECTOR_EPSILON then
		return nil
	end

	return root.Position
		+ horizontalLook.Unit * GameConfig.WORLD_ITEMS.MOBILE_CARRY_RADIUS
		+ Vector3.new(0, GameConfig.WORLD_ITEMS.MOBILE_CARRY_HEIGHT, 0)
end

local function handlePrimaryInput(input: InputObject)
	local usesTouch = input.UserInputType == Enum.UserInputType.Touch
	local screenPosition = getScreenPosition(input)

	if activeDraggedItem or pendingDraggedItem then
		return
	end

	local worldItem, hitPosition = getDirectWorldItem(screenPosition)
	if worldItem then
		requestBeginDrag(worldItem, usesTouch, hitPosition)
		return
	end

	if getEquippedItemType() == "Pickaxe" then
		startPickaxeSwing(screenPosition, usesTouch)
	end
end

local function onInputBegan(input: InputObject, gameProcessedEvent: boolean)
	if gameProcessedEvent then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightMousePending = true
		rightMouseStartedAt = os.clock()
		rightMouseMovement = 0
		return
	end

	if input.KeyCode == Enum.KeyCode.F then
		if activeDraggedItem then
			requestStoreDraggedItem()
		else
			requestStoreHoveredItem()
		end
		return
	end
	if input.KeyCode == Enum.KeyCode.E then
		requestEatHoveredItem()
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryMouseHeld = true
		handlePrimaryInput(input)
	elseif input.UserInputType == Enum.UserInputType.Touch then
		handlePrimaryInput(input)
	end
end

local function onInputChanged(input: InputObject)
	if rightMousePending and input.UserInputType == Enum.UserInputType.MouseMovement then
		rightMouseMovement += input.Delta.Magnitude
	end
end

local function onInputEnded(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		primaryMouseHeld = false
		if activeDraggedItem and not dragUsesTouch then
			requestEndDrag()
		elseif pendingDraggedItem and not pendingDragUsesTouch then
			setItemHighlight(nil, nil)
		end
		return
	end

	if input.UserInputType ~= Enum.UserInputType.MouseButton2 or not rightMousePending then
		return
	end
	local elapsed = os.clock() - rightMouseStartedAt
	local isQuickClick = elapsed <= GameConfig.SACK.QUICK_RIGHT_CLICK_SECONDS
		and rightMouseMovement <= GameConfig.SACK.QUICK_RIGHT_CLICK_MAX_MOVEMENT
	rightMousePending = false
	if isQuickClick then
		requestDropLastItem()
	end
end

local function onDragState(data: DragStateData)
	local item = data.item
	if data.accepted and item and item:IsA("BasePart") then
		local previousItem = activeDraggedItem
		local previousUsesTouch = dragUsesTouch
		local previousDesktopDragData = activeDesktopDragData
		local previousPresentedPosition = desktopPresentedPosition
		local matchedPendingItem = pendingDraggedItem == item
		activeDraggedItem = item
		activeRevision = data.revision
		endingDrag = false
		if matchedPendingItem then
			dragUsesTouch = pendingDragUsesTouch
		elseif previousItem == item then
			dragUsesTouch = previousUsesTouch
		else
			dragUsesTouch = false
		end

		local nextDesktopDragData: DesktopDragData? = nil
		if not dragUsesTouch then
			if matchedPendingItem then
				nextDesktopDragData = pendingDesktopDragData
			elseif previousItem == item then
				nextDesktopDragData = previousDesktopDragData
			end
			nextDesktopDragData = nextDesktopDragData or createDesktopDragData(item, item.Position)
		end

		pendingDraggedItem = nil
		pendingDragUsesTouch = false
		pendingDesktopDragData = nil
		refreshRaycastFilter()
		updateFuelIntakePresentation()
		updateMobileControls()
		updateDesktopStorePrompt()
		updateDesktopEatPrompt()

		if nextDesktopDragData then
			local initialPosition = if previousItem == item then previousPresentedPosition else nil
			beginDesktopDragPresentation(item, nextDesktopDragData, initialPosition)
		else
			clearDesktopDragPresentation()
		end

		if not dragUsesTouch and not primaryMouseHeld then
			requestEndDrag()
		end
		return
	end

	clearDragState()
end

function InteractionController.Init()
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ swingAnimation })
		end)
	end)

	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	refreshRaycastFilter()
	watchHudControls(playerGui)

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputChanged:Connect(onInputChanged)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		primaryMouseHeld = false
		rightMousePending = false
		setHoveredWorldItem(nil)
		if activeDraggedItem and not dragUsesTouch then
			requestEndDrag()
		end
	end)
	Packets.DragState.listen(onDragState)

	local function updateInteractionPresentation()
		updateMobileControls()
		updateDesktopStorePrompt()
		updateDesktopEatPrompt()
	end
	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("SackCount"):Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("SackCapacity"):Connect(updateInteractionPresentation)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateDesktopHover)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateDesktopHover)
	UserInputService:GetPropertyChangedSignal("MouseEnabled"):Connect(updateDesktopHover)
	UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(updateDesktopHover)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateInteractionPresentation)
	localPlayer.CharacterAdded:Connect(function()
		cachedAnimator = nil
		cachedSwingTrack = nil
		setHoveredWorldItem(nil)
		setItemHighlight(nil, nil)
		task.defer(refreshRaycastFilter)
	end)
	Workspace.DescendantAdded:Connect(function(instance)
		if instance.Name == FUEL_INTAKE_NAME then
			updateFuelIntakePresentation()
		end
	end)
	RunService.RenderStepped:Connect(function(deltaTime)
		hoverElapsed += deltaTime
		if hoverElapsed < DESKTOP_HOVER_UPDATE_INTERVAL then
			return
		end
		hoverElapsed %= DESKTOP_HOVER_UPDATE_INTERVAL
		updateDesktopHover()
	end)
end

function InteractionController.Start()
	local updateInterval = 1 / GameConfig.WORLD_ITEMS.DRAG_UPDATE_HZ
	while true do
		task.wait(updateInterval)
		local item = activeDraggedItem
		if not item then
			continue
		elseif not item:IsDescendantOf(Workspace) then
			clearDragState()
			continue
		elseif endingDrag then
			continue
		end

		local position = if dragUsesTouch
			then getMobileDragPosition()
			else desktopPresentedPosition or getDesktopDragPosition()
		if position then
			dragUpdatePayload.revision = activeRevision
			dragUpdatePayload.position = position
			Packets.WorldItemUpdate.send(dragUpdatePayload)
		end
	end
end

return InteractionController
