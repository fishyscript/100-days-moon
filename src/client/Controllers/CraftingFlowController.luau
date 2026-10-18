--!strict

local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local CraftingOutputRules = require(ReplicatedStorage.Shared.Modules.CraftingOutputRules)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local CameraModeController = require(script.Parent.CameraModeController)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local InteractionController = require(script.Parent.InteractionController)

type GuiLayer = LayerCollector

type LayerState = {
	gui: GuiLayer,
	enabled: boolean,
	connection: RBXScriptConnection?,
}

type GuiPositionState = {
	gui: GuiObject,
	position: UDim2,
}

type GuiVisibilityState = {
	gui: GuiObject,
	visible: boolean,
	connection: RBXScriptConnection?,
}

type CameraSnapshot = {
	cameraType: Enum.CameraType,
	cameraSubject: Humanoid | BasePart?,
	cframe: CFrame,
	focus: CFrame,
	fieldOfView: number,
	character: Model?,
}

type RigPresentationSnapshot = {
	character: Model,
	returnCFrame: CFrame,
}

type PresentationStage = "UI" | "Output"

local CONFIG = GameConfig.CRAFTING
local SCREEN_EFFECT = GameConfig.HUD.SCREEN_EFFECT
local ITEM_INFO = GameConfig.WORLD_ITEMS.INFO
local Packets = Network.Packets
local CraftingAction = Network.CraftingAction
local localPlayer = Players.LocalPlayer

local EXIT_ACTION_NAME = "ExitCraftingFlow"
local BLOCK_MOVEMENT_ACTION_NAME = "BlockMovementDuringCraftingFlow"
local CAMERA_RENDER_STEP_NAME = "CraftingFlowCameraParallax"
local WORLD_ITEM_TAG = "WorldItem"
local WORLD_ITEM_ROOT_TAG = "WorldItemRoot"

local CraftingFlowController = {
	Priority = 90,
}

local playerGui: PlayerGui
local helmetHudGui: ScreenGui
local flowGui: ScreenGui
local exitButton: TextButton
local exitTextConstraint: UITextSizeConstraint
local exitStroke: UIStroke
local notificationLabel: TextLabel
local notificationTextConstraint: UITextSizeConstraint
local notificationStroke: UIStroke
local resourceGui: GuiLayer? = nil
local resourceGuiAuthoredAlwaysOnTop: boolean? = nil
local resourceScreenTargets: { GuiPositionState }? = nil
local gameHudGui: GuiLayer? = nil
local outputHudVisibilityStates: { GuiVisibilityState }? = nil
local outputHudChildAddedConnection: RBXScriptConnection? = nil
local layerStates: { LayerState }? = nil
local coreGuiStates: { [Enum.CoreGuiType]: boolean }? = nil
local promptServiceWasEnabled: boolean? = nil
local topbarWasEnabled: boolean? = nil
local cameraSnapshot: CameraSnapshot? = nil
local rigPresentationSnapshot: RigPresentationSnapshot? = nil
local cameraOwnershipToken: number? = nil
local hologramClickSound: Sound? = nil
local lastHologramClickAt = -math.huge
local cameraBaseCFrame = Instance.new("CFrameValue")
local cameraTween: Tween? = nil
local fieldOfViewTween: Tween? = nil
local presentationActive = false
local authoritativeActive = false
local presentationStage: PresentationStage = "UI"
local exitRequestPending = false
local exitEnabledAt = math.huge
local transitionRevision = 0
local cameraRenderBound = false
local previousCursorUnlocked = false
local parallaxX = 0
local parallaxY = 0
local notificationRevision = 0
local notificationTweens: { Tween } = {}
local craftedOutputItem: BasePart? = nil
local craftedOutputRoot: Instance? = nil
local craftedOutputBasePivot: CFrame? = nil
local craftedOutputHoverStartedAt = 0
local craftedOutputResolveRevision = 0
local activeOutputId: string? = nil
local activeOutputDragItem: BasePart? = nil
local activeOutputDragRevision: number? = nil
local cinematicSuspended = false

local function blockMovementAction(
	_actionName: string,
	_inputState: Enum.UserInputState,
	_inputObject: InputObject
): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

local function setPresentationLock(locked: boolean)
	localPlayer:SetAttribute(CONFIG.PRESENTATION_ATTRIBUTE_NAME, locked)
	if locked then
		ContextActionService:BindActionAtPriority(
			BLOCK_MOVEMENT_ACTION_NAME,
			blockMovementAction,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.PlayerActions.CharacterForward,
			Enum.PlayerActions.CharacterBackward,
			Enum.PlayerActions.CharacterLeft,
			Enum.PlayerActions.CharacterRight,
			Enum.PlayerActions.CharacterJump
		)
	else
		ContextActionService:UnbindAction(BLOCK_MOVEMENT_ACTION_NAME)
	end
end

local function setOutputInteractionActive(active: boolean)
	localPlayer:SetAttribute(CONFIG.OUTPUT_INTERACTION_ATTRIBUTE_NAME, active)
end

local function validateConfig()
	if
		CONFIG.CAMERA_ENTER_TWEEN_SECONDS <= 0
		or CONFIG.CAMERA_EXIT_TWEEN_SECONDS <= 0
		or CONFIG.CAMERA_FIELD_OF_VIEW <= 0
		or CONFIG.CAMERA_FIELD_OF_VIEW >= 120
		or CONFIG.CAMERA_FOCUS_DISTANCE_STUDS <= 0
		or CONFIG.OUTPUT_INTERACTION_ATTRIBUTE_NAME == ""
		or CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME == ""
		or CONFIG.PLAYER_MARKER_NAME == ""
		or CONFIG.EXIT_ARM_DELAY_SECONDS < 0
		or CONFIG.EXIT_DISPLAY_ORDER < 0
		or CONFIG.PARALLAX_RESPONSE <= 0
		or CONFIG.PARALLAX_MAX_X_SCALE < 0
		or CONFIG.PARALLAX_MAX_Y_SCALE < 0
		or CONFIG.PARALLAX_MAX_HORIZONTAL_STUDS < 0
		or CONFIG.PARALLAX_MAX_VERTICAL_STUDS < 0
		or CONFIG.PARALLAX_MAX_YAW_DEGREES < 0
		or CONFIG.PARALLAX_MAX_PITCH_DEGREES < 0
		or CONFIG.OUTPUT.HOVER_TRAVEL_STUDS < 0
		or CONFIG.OUTPUT.HOVER_FREQUENCY_HZ <= 0
		or CONFIG.OUTPUT.SPIN_SPEED_DEGREES_PER_SECOND < 0
		or CONFIG.NOTIFICATION.DISPLAY_SECONDS <= 0
		or CONFIG.NOTIFICATION.TWEEN_SECONDS <= 0
		or CONFIG.UI.FLOW_TEXT_MIN_SIZE <= 0
		or CONFIG.UI.FLOW_TEXT_MAX_SIZE < CONFIG.UI.FLOW_TEXT_MIN_SIZE
		or CONFIG.UI.FLOW_STROKE_THICKNESS_PIXELS <= 0
		or CONFIG.UI.CLICK_SOUND_NAME == ""
		or CONFIG.UI.CLICK_SOUND_RETRIGGER_SECONDS < 0
		or SCREEN_EFFECT.SCREEN_GUI_NAME == ""
		or ITEM_INFO.SCREEN_GUI_NAME == ""
	then
		error("[CraftingFlowController] Crafting presentation configuration is invalid", 2)
	end
end

local function asGuiLayer(instance: Instance?): GuiLayer?
	if instance and instance:IsA("LayerCollector") then
		return instance
	end
	return nil
end

local function setGuiLayerEnabled(gui: GuiLayer, enabled: boolean)
	gui.Enabled = enabled
end

local function restoreResourceGuiAlwaysOnTop()
	local gui = resourceGui
	local authoredAlwaysOnTop = resourceGuiAuthoredAlwaysOnTop
	resourceGuiAuthoredAlwaysOnTop = nil
	if gui ~= nil and gui:IsA("SurfaceGui") and authoredAlwaysOnTop ~= nil and gui.Parent ~= nil then
		gui.AlwaysOnTop = authoredAlwaysOnTop
	end
end

local function setResourceGuiPresentationVisible(gui: GuiLayer, visible: boolean)
	if gui:IsA("SurfaceGui") then
		if resourceGuiAuthoredAlwaysOnTop == nil then
			resourceGuiAuthoredAlwaysOnTop = gui.AlwaysOnTop
		end
		gui.AlwaysOnTop = if visible then true else resourceGuiAuthoredAlwaysOnTop == true
	end
	setGuiLayerEnabled(gui, visible)
end

local function findCameraMarker(markerName: string): BasePart?
	local gameMap = Workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
	local cameras = if gameMap then gameMap:FindFirstChild(CONFIG.CAMERAS_FOLDER_NAME) else nil
	local marker = if cameras then cameras:FindFirstChild(markerName) else nil
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function findPlayerMarker(): BasePart?
	local marker = Workspace:FindFirstChild(CONFIG.PLAYER_MARKER_NAME)
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function zeroCharacterVelocity(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.AssemblyLinearVelocity = Vector3.zero
			descendant.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function beginRigPresentation(marker: BasePart): boolean
	local existing = rigPresentationSnapshot
	if existing ~= nil then
		return existing.character == localPlayer.Character and existing.character.Parent ~= nil
	end

	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if
		character == nil
		or character.Parent == nil
		or humanoid == nil
		or humanoid.Health <= 0
		or root == nil
		or not root:IsA("BasePart")
	then
		return false
	end

	rigPresentationSnapshot = {
		character = character,
		returnCFrame = character:GetPivot(),
	}
	character:PivotTo(marker.CFrame)
	zeroCharacterVelocity(character)
	return true
end

local function finishRigPresentation(restorePosition: boolean)
	local snapshot = rigPresentationSnapshot
	rigPresentationSnapshot = nil
	if
		not restorePosition
		or snapshot == nil
		or localPlayer.Character ~= snapshot.character
		or snapshot.character.Parent == nil
	then
		return
	end

	local humanoid = snapshot.character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	snapshot.character:PivotTo(snapshot.returnCFrame)
	zeroCharacterVelocity(snapshot.character)
end

local function findResourceGui(): GuiLayer?
	return asGuiLayer(playerGui:FindFirstChild(CONFIG.RESOURCE_UI_NAME, true))
end

local function findGameHudGui(): GuiLayer?
	return asGuiLayer(playerGui:FindFirstChild(CONFIG.GAME_HUD_NAME))
end

local function captureResourceScreenTargets(gui: GuiLayer): { GuiPositionState }
	local targets: { GuiPositionState } = {}
	if not gui:IsA("ScreenGui") then
		return targets
	end
	local namedRoot = gui:FindFirstChild(CONFIG.RESOURCE_UI_ROOT_NAME, true)
	if namedRoot and namedRoot:IsA("GuiObject") then
		table.insert(targets, {
			gui = namedRoot,
			position = namedRoot.Position,
		})
		return targets
	end

	for _, descendant in gui:GetDescendants() do
		if not descendant:IsA("GuiObject") then
			continue
		end
		local ancestor = descendant.Parent
		local hasGuiObjectAncestor = false
		while ancestor and ancestor ~= gui do
			if ancestor:IsA("GuiObject") then
				hasGuiObjectAncestor = true
				break
			end
			ancestor = ancestor.Parent
		end
		if not hasGuiObjectAncestor then
			table.insert(targets, {
				gui = descendant,
				position = descendant.Position,
			})
		end
	end
	return targets
end

local function isManagedHudLayer(gui: GuiLayer): boolean
	return gui:IsA("ScreenGui") and gui.Parent == playerGui and gui.Name == HUDConfig.NAMES.SCREEN_GUI
end

local function isAllowedLayer(gui: GuiLayer): boolean
	return gui == flowGui
		or isManagedHudLayer(gui)
		or gui == helmetHudGui
		or (resourceGui ~= nil and gui == resourceGui)
		or (presentationStage == "Output" and gameHudGui ~= nil and gui == gameHudGui)
		or (gui:IsA("ScreenGui") and gui.Parent == playerGui and gui.Name == GameConfig.HUD.CROSSHAIR_OVERLAY.SCREEN_GUI_NAME)
		or (gui:IsA("ScreenGui") and gui.Parent == playerGui and gui.Name == GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME)
		or (gui:IsA("ScreenGui") and gui.Parent == playerGui and gui.Name == SCREEN_EFFECT.SCREEN_GUI_NAME)
		or (gui:IsA("ScreenGui") and gui.Parent == playerGui and gui.Name == ITEM_INFO.SCREEN_GUI_NAME)
end

local function rememberAndSuppressLayer(gui: GuiLayer): ()
	-- HUDController owns Enabled through crafting, cinematics and run end.
	-- Exclude its root from both suppression and stale-state restoration.
	if isManagedHudLayer(gui) then
		return
	end
	local states = layerStates
	if states == nil then
		return
	end
	for _, state in states do
		if state.gui == gui then
			gui.Enabled = isAllowedLayer(gui)
			return
		end
	end
	local state: LayerState = {
		gui = gui,
		enabled = gui.Enabled,
		connection = nil,
	}
	table.insert(states, state)
	gui.Enabled = isAllowedLayer(gui)
	state.connection = gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if layerStates == states and presentationActive and gui.Parent and gui.Enabled and not isAllowedLayer(gui) then
			gui.Enabled = false
		end
	end)
end

local function isOutputHudControl(gui: GuiObject): boolean
	return gui.Name == CONFIG.OUTPUT_CONTROLS_CONTAINER_NAME
		or gui.Name == CONFIG.OUTPUT_CONTEXT_PROMPT_NAME
		or gui.Name == CONFIG.OUTPUT_STORE_PROMPT_NAME
		or gui:GetAttribute("CraftingOutputAction") == true
end

local function setOutputHudLayerActive(active: boolean)
	local existingStates = outputHudVisibilityStates
	if existingStates then
		outputHudVisibilityStates = nil
		if outputHudChildAddedConnection then
			outputHudChildAddedConnection:Disconnect()
			outputHudChildAddedConnection = nil
		end
		for _, state in existingStates do
			if state.connection then
				state.connection:Disconnect()
			end
			if state.gui.Parent then
				state.gui.Visible = state.visible
			end
		end
	end

	local hud = gameHudGui
	if not active then
		if presentationActive and hud and hud.Parent then
			hud.Enabled = false
		end
		return
	end
	if hud == nil or not hud.Parent then
		return
	end

	local states: { GuiVisibilityState } = {}
	outputHudVisibilityStates = states
	local function suppressChild(child: Instance)
		if not child:IsA("GuiObject") or isOutputHudControl(child) then
			return
		end
		local state: GuiVisibilityState = {
			gui = child,
			visible = child.Visible,
			connection = nil,
		}
		table.insert(states, state)
		child.Visible = false
		state.connection = child:GetPropertyChangedSignal("Visible"):Connect(function()
			if
				outputHudVisibilityStates == states
				and presentationStage == "Output"
				and child.Parent
				and child.Visible
				and not isOutputHudControl(child)
			then
				child.Visible = false
			end
		end)
	end
	for _, child in hud:GetChildren() do
		suppressChild(child)
	end
	outputHudChildAddedConnection = hud.ChildAdded:Connect(suppressChild)
	hud.Enabled = true
end

local function suppressPlayerGui()
	layerStates = {}
	for _, descendant in playerGui:GetDescendants() do
		local gui = asGuiLayer(descendant)
		if gui then
			rememberAndSuppressLayer(gui)
		end
	end
	flowGui.Enabled = true
	local craftingGui = resourceGui
	if craftingGui then
		craftingGui.Enabled = true
	end
end

local function restorePlayerGui()
	local states = layerStates
	layerStates = nil
	if states == nil then
		flowGui.Enabled = false
		return
	end
	for _, state in states do
		if state.connection then
			state.connection:Disconnect()
			state.connection = nil
		end
	end
	-- Two deterministic passes preserve exact authored states when one HUD mirrors another's Enabled property.
	for _ = 1, 2 do
		for _, state in states do
			if state.gui.Parent then
				state.gui.Enabled = state.enabled
			end
		end
	end
	flowGui.Enabled = false
end

local function suppressCoreGui()
	local states: { [Enum.CoreGuiType]: boolean } = {}
	for _, coreGuiType in Enum.CoreGuiType:GetEnumItems() do
		if coreGuiType == Enum.CoreGuiType.All then
			continue
		end
		local success, enabled = pcall(function()
			return StarterGui:GetCoreGuiEnabled(coreGuiType)
		end)
		if success and type(enabled) == "boolean" then
			states[coreGuiType] = enabled
			pcall(function()
				StarterGui:SetCoreGuiEnabled(coreGuiType, false)
			end)
		end
	end
	coreGuiStates = states
	local topbarSuccess, topbarEnabled = pcall(function()
		return StarterGui:GetCore("TopbarEnabled")
	end)
	if topbarSuccess and type(topbarEnabled) == "boolean" then
		topbarWasEnabled = topbarEnabled
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", false)
		end)
	end
	promptServiceWasEnabled = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
end

local function restoreCoreGui()
	local states = coreGuiStates
	coreGuiStates = nil
	if states then
		for coreGuiType, enabled in states do
			pcall(function()
				StarterGui:SetCoreGuiEnabled(coreGuiType, enabled)
			end)
		end
	end
	local topbarEnabled = topbarWasEnabled
	topbarWasEnabled = nil
	if topbarEnabled ~= nil then
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", topbarEnabled)
		end)
	end
	local promptsEnabled = promptServiceWasEnabled
	promptServiceWasEnabled = nil
	if promptsEnabled ~= nil then
		ProximityPromptService.Enabled = promptsEnabled
	end
end

local function setPromptServiceForStage()
	if promptServiceWasEnabled == nil then
		return
	end
	ProximityPromptService.Enabled = false
end

local function updateExitButton()
	local preferredInput = UserInputService.PreferredInput
	local touchPreferred = preferredInput == Enum.PreferredInput.Touch
	local desktopScale = ResponsiveUIRules.GetDesktopContentScale(flowGui.AbsoluteSize)
	local maximumTextSize = math.floor(CONFIG.UI.FLOW_TEXT_MAX_SIZE * desktopScale + 0.5)
	exitTextConstraint.MinTextSize = CONFIG.UI.FLOW_TEXT_MIN_SIZE
	exitTextConstraint.MaxTextSize = maximumTextSize
	notificationTextConstraint.MinTextSize = CONFIG.UI.FLOW_TEXT_MIN_SIZE
	notificationTextConstraint.MaxTextSize = maximumTextSize
	exitStroke.Thickness = CONFIG.UI.FLOW_STROKE_THICKNESS_PIXELS * desktopScale
	notificationStroke.Thickness = CONFIG.UI.FLOW_STROKE_THICKNESS_PIXELS * desktopScale
	exitButton.Position = if touchPreferred then CONFIG.TOUCH_EXIT_POSITION else CONFIG.DESKTOP_EXIT_POSITION
	exitButton.Size = if touchPreferred then CONFIG.TOUCH_EXIT_SIZE else CONFIG.DESKTOP_EXIT_SIZE
	if touchPreferred then
		exitButton.Text = "EXIT FABRICATOR"
	elseif preferredInput == Enum.PreferredInput.Gamepad then
		exitButton.Text = "PRESS [B] TO EXIT"
	else
		exitButton.Text = `PRESS [{CONFIG.EXIT_KEY_CODE.Name}] TO EXIT`
	end
	exitButton.Visible = presentationActive
	exitButton.Active = presentationActive
end

local function playHologramClick()
	local sound = hologramClickSound
	local now = os.clock()
	if sound == nil or now - lastHologramClickAt < CONFIG.UI.CLICK_SOUND_RETRIGGER_SECONDS then
		return
	end
	lastHologramClickAt = now
	sound:Stop()
	sound.TimePosition = 0
	sound:Play()
end

local function requestExit()
	if not presentationActive or exitRequestPending or os.clock() < exitEnabledAt then
		return
	end
	playHologramClick()
	exitRequestPending = true
	Packets.CraftingSessionRequest.send({
		action = CraftingAction.Exit,
	})
end

local function handleExitAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	_inputObject: InputObject
): Enum.ContextActionResult
	if not presentationActive then
		return Enum.ContextActionResult.Pass
	end
	if inputState == Enum.UserInputState.Begin then
		requestExit()
	end
	return Enum.ContextActionResult.Sink
end

local function bindExitAction()
	ContextActionService:BindActionAtPriority(
		EXIT_ACTION_NAME,
		handleExitAction,
		false,
		Enum.ContextActionPriority.High.Value,
		CONFIG.EXIT_KEY_CODE,
		CONFIG.EXIT_GAMEPAD_KEY_CODE
	)
end

local function createExitGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CraftingFlowGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = CONFIG.EXIT_DISPLAY_ORDER
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.ClipToDeviceSafeArea = true
	gui.Enabled = false
	gui.Parent = playerGui
	flowGui = gui

	local button = Instance.new("TextButton")
	button.Name = "ExitButton"
	button.AnchorPoint = Vector2.new(1, 1)
	button.BackgroundColor3 = Color3.fromRGB(9, 22, 31)
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(220, 247, 255)
	button.TextScaled = true
	button.TextWrapped = true
	button.Visible = false
	button.Parent = gui
	exitButton = button

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MinTextSize = CONFIG.UI.FLOW_TEXT_MIN_SIZE
	textConstraint.MaxTextSize = CONFIG.UI.FLOW_TEXT_MAX_SIZE
	textConstraint.Parent = button
	exitTextConstraint = textConstraint

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.18, 0)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(93, 222, 255)
	stroke.Thickness = CONFIG.UI.FLOW_STROKE_THICKNESS_PIXELS
	stroke.Transparency = 0.15
	stroke.Parent = button
	exitStroke = stroke

	button.Activated:Connect(requestExit)

	local notification = Instance.new("TextLabel")
	notification.Name = "Notification"
	notification.AnchorPoint = Vector2.new(0.5, 0)
	notification.Position = UDim2.fromScale(0.5, 0.045)
	notification.Size = UDim2.fromScale(0.52, 0.055)
	notification.BackgroundColor3 = Color3.fromRGB(9, 22, 31)
	notification.BackgroundTransparency = 1
	notification.BorderSizePixel = 0
	notification.Font = Enum.Font.GothamBold
	notification.Text = ""
	notification.TextColor3 = CONFIG.NOTIFICATION.ERROR_COLOR
	notification.TextScaled = true
	notification.TextStrokeTransparency = 0.72
	notification.TextTransparency = 1
	notification.TextWrapped = true
	notification.Visible = false
	notification.ZIndex = 20
	notification.Parent = gui
	notificationLabel = notification

	local notificationConstraint = Instance.new("UITextSizeConstraint")
	notificationConstraint.MinTextSize = CONFIG.UI.FLOW_TEXT_MIN_SIZE
	notificationConstraint.MaxTextSize = CONFIG.UI.FLOW_TEXT_MAX_SIZE
	notificationConstraint.Parent = notification
	notificationTextConstraint = notificationConstraint

	local notificationCorner = Instance.new("UICorner")
	notificationCorner.CornerRadius = UDim.new(0.2, 0)
	notificationCorner.Parent = notification

	local toastStroke = Instance.new("UIStroke")
	toastStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	toastStroke.Color = CONFIG.NOTIFICATION.ERROR_COLOR
	toastStroke.Thickness = CONFIG.UI.FLOW_STROKE_THICKNESS_PIXELS
	toastStroke.Transparency = 1
	toastStroke.Parent = notification
	notificationStroke = toastStroke

	updateExitButton()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateExitButton)
end

local function cancelNotificationTweens()
	for _, tween in notificationTweens do
		tween:Cancel()
	end
	table.clear(notificationTweens)
end

local function showNotification(message: string, success: boolean)
	if message == "" or not presentationActive then
		return
	end
	notificationRevision += 1
	local revision = notificationRevision
	cancelNotificationTweens()

	local color = if success then CONFIG.NOTIFICATION.SUCCESS_COLOR else CONFIG.NOTIFICATION.ERROR_COLOR
	notificationLabel.Text = message
	notificationLabel.TextColor3 = color
	notificationStroke.Color = color
	notificationLabel.Visible = true
	notificationLabel.BackgroundTransparency = 1
	notificationLabel.TextTransparency = 1
	notificationStroke.Transparency = 1

	local tweenInfo = TweenInfo.new(CONFIG.NOTIFICATION.TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local labelTween = TweenService:Create(notificationLabel, tweenInfo, {
		BackgroundTransparency = 0.08,
		TextTransparency = 0,
	})
	local strokeTween = TweenService:Create(notificationStroke, tweenInfo, { Transparency = 0.12 })
	table.insert(notificationTweens, labelTween)
	table.insert(notificationTweens, strokeTween)
	labelTween:Play()
	strokeTween:Play()

	task.delay(CONFIG.NOTIFICATION.DISPLAY_SECONDS, function()
		if revision ~= notificationRevision or not notificationLabel.Visible then
			return
		end
		cancelNotificationTweens()
		local fadeInfo =
			TweenInfo.new(CONFIG.NOTIFICATION.TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local fadeLabel = TweenService:Create(notificationLabel, fadeInfo, {
			BackgroundTransparency = 1,
			TextTransparency = 1,
		})
		local fadeStroke = TweenService:Create(notificationStroke, fadeInfo, { Transparency = 1 })
		table.insert(notificationTweens, fadeLabel)
		table.insert(notificationTweens, fadeStroke)
		fadeLabel:Play()
		fadeStroke:Play()
		fadeLabel.Completed:Once(function()
			if revision == notificationRevision then
				notificationLabel.Visible = false
				table.clear(notificationTweens)
			end
		end)
	end)
end

local function cancelCameraTweens()
	if cameraTween then
		cameraTween:Cancel()
		cameraTween = nil
	end
	if fieldOfViewTween then
		fieldOfViewTween:Cancel()
		fieldOfViewTween = nil
	end
end

local function getPointerTarget(camera: Camera): (number, number)
	if
		UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or localPlayer:GetAttribute("ReducedHudMotion") == true
		or not authoritativeActive
		or presentationStage ~= "UI"
	then
		return 0, 0
	end
	local viewportSize = camera.ViewportSize
	if viewportSize.X <= 0 or viewportSize.Y <= 0 then
		return 0, 0
	end
	local topLeftInset = GuiService:GetGuiInset()
	local mousePosition = UserInputService:GetMouseLocation() - topLeftInset
	return math.clamp(mousePosition.X / viewportSize.X * 2 - 1, -1, 1),
		math.clamp(mousePosition.Y / viewportSize.Y * 2 - 1, -1, 1)
end

local function getWorldItemPresentationRoot(item: BasePart): Instance
	local current: Instance? = item.Parent
	while current and current ~= Workspace do
		if CollectionService:HasTag(current, WORLD_ITEM_ROOT_TAG) then
			return current
		end
		current = current.Parent
	end
	return item
end

local function clearCraftedOutputPresentation(restorePivot: boolean)
	craftedOutputResolveRevision += 1
	local root = craftedOutputRoot
	local basePivot = craftedOutputBasePivot
	if restorePivot and root and root.Parent and basePivot then
		if root:IsA("Model") then
			root:PivotTo(basePivot)
		elseif root:IsA("BasePart") then
			root.CFrame = basePivot
		end
	end
	craftedOutputItem = nil
	craftedOutputRoot = nil
	craftedOutputBasePivot = nil
	craftedOutputHoverStartedAt = 0
end

local function captureCraftedOutput(): boolean
	for _, candidate in CollectionService:GetTagged(WORLD_ITEM_TAG) do
		local itemState = candidate:GetAttribute("State")
		if
			candidate:IsA("BasePart")
			and candidate:GetAttribute("CraftedOutput") == true
			and (activeOutputId == nil or candidate:GetAttribute("CraftedOutputId") == activeOutputId)
			and candidate:GetAttribute(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME) == true
			and candidate:GetAttribute("PickupOwnerUserId") == localPlayer.UserId
			and (itemState == "Locked" or itemState == "World")
		then
			local root = getWorldItemPresentationRoot(candidate)
			if activeOutputId == nil then
				local outputId = candidate:GetAttribute("CraftedOutputId")
				if type(outputId) == "string" then
					activeOutputId = outputId
				end
			end
			craftedOutputItem = candidate
			craftedOutputRoot = root
			craftedOutputBasePivot = if root:IsA("Model") then root:GetPivot() else (root :: BasePart).CFrame
			craftedOutputHoverStartedAt = os.clock()
			return true
		end
	end
	return false
end

local function resolveCraftedOutputSoon()
	craftedOutputResolveRevision += 1
	local revision = craftedOutputResolveRevision
	task.spawn(function()
		for _ = 1, 30 do
			if revision ~= craftedOutputResolveRevision then
				return
			end
			if captureCraftedOutput() then
				return
			end
			task.wait(0.1)
		end
	end)
end

local function updateCraftedOutputHover()
	local item = craftedOutputItem
	local root = craftedOutputRoot
	local basePivot = craftedOutputBasePivot
	if item == nil or root == nil or basePivot == nil then
		return
	end
	if item.Parent == nil or root.Parent == nil then
		clearCraftedOutputPresentation(false)
		return
	end
	local itemState = item:GetAttribute("State")
	if itemState ~= "Locked" and itemState ~= "World" then
		clearCraftedOutputPresentation(false)
		return
	end

	local elapsed = os.clock() - craftedOutputHoverStartedAt
	local hoverPhase = elapsed * math.pi * 2 * CONFIG.OUTPUT.HOVER_FREQUENCY_HZ
	local offset = (1 - math.cos(hoverPhase)) * 0.5 * CONFIG.OUTPUT.HOVER_TRAVEL_STUDS
	local yaw = math.rad(elapsed * CONFIG.OUTPUT.SPIN_SPEED_DEGREES_PER_SECOND)
	local targetPivot = basePivot * CFrame.new(0, offset, 0) * CFrame.Angles(0, yaw, 0)
	-- Animate the reserved output through its reveal and ready states without per-frame network replication.
	if root:IsA("Model") then
		root:PivotTo(targetPivot)
	else
		(root :: BasePart).CFrame = targetPivot
	end
end

local function updateCraftingCamera(deltaTime: number)
	local camera = Workspace.CurrentCamera
	if not presentationActive or camera == nil then
		return
	end
	local targetX, targetY = getPointerTarget(camera)
	local alpha = 1 - math.exp(-CONFIG.PARALLAX_RESPONSE * math.max(deltaTime, 0))
	parallaxX += (targetX - parallaxX) * alpha
	parallaxY += (targetY - parallaxY) * alpha

	camera.CameraType = Enum.CameraType.Scriptable
	local craftingGui = resourceGui
	local screenTargets = resourceScreenTargets
	if craftingGui and craftingGui:IsA("ScreenGui") and screenTargets then
		local cameraCFrame = cameraBaseCFrame.Value
		camera.CFrame = cameraCFrame
		camera.Focus = cameraCFrame * CFrame.new(0, 0, -CONFIG.CAMERA_FOCUS_DISTANCE_STUDS)
		-- The tiny fixed target list bounds the transient UDim2 work required for pointer-responsive parallax.
		for _, state in screenTargets do
			if state.gui.Parent then
				local position = state.position
				state.gui.Position = UDim2.new(
					position.X.Scale + parallaxX * CONFIG.PARALLAX_MAX_X_SCALE,
					position.X.Offset,
					position.Y.Scale + parallaxY * CONFIG.PARALLAX_MAX_Y_SCALE,
					position.Y.Offset
				)
			end
		end
		return
	end

	-- This is the sole scriptable-camera update while the modal is active, so transient CFrames stay bounded.
	local translation =
		CFrame.new(parallaxX * CONFIG.PARALLAX_MAX_HORIZONTAL_STUDS, -parallaxY * CONFIG.PARALLAX_MAX_VERTICAL_STUDS, 0)
	local rotation = CFrame.Angles(
		math.rad(-parallaxY * CONFIG.PARALLAX_MAX_PITCH_DEGREES),
		math.rad(-parallaxX * CONFIG.PARALLAX_MAX_YAW_DEGREES),
		0
	)
	local cameraCFrame = cameraBaseCFrame.Value * translation * rotation
	camera.CFrame = cameraCFrame
	camera.Focus = cameraCFrame * CFrame.new(0, 0, -CONFIG.CAMERA_FOCUS_DISTANCE_STUDS)
end

local function bindCameraRenderStep()
	if cameraRenderBound then
		return
	end
	cameraRenderBound = true
	RunService:BindToRenderStep(CAMERA_RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 4, updateCraftingCamera)
end

local function unbindCameraRenderStep()
	if not cameraRenderBound then
		return
	end
	cameraRenderBound = false
	RunService:UnbindFromRenderStep(CAMERA_RENDER_STEP_NAME)
end

local function tweenCameraBase(targetCFrame: CFrame, targetFieldOfView: number, duration: number): Tween
	cancelCameraTweens()
	local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local baseTween = TweenService:Create(cameraBaseCFrame, tweenInfo, { Value = targetCFrame })
	cameraTween = baseTween
	local camera = Workspace.CurrentCamera
	if camera then
		local fovTween = TweenService:Create(camera, tweenInfo, { FieldOfView = targetFieldOfView })
		fieldOfViewTween = fovTween
		fovTween:Play()
	end
	baseTween:Play()
	return baseTween
end

local function finalizePresentation(revision: number, restoreCameraSnapshot: boolean)
	if revision ~= transitionRevision or authoritativeActive then
		return
	end
	cancelCameraTweens()
	unbindCameraRenderStep()
	ContextActionService:UnbindAction(EXIT_ACTION_NAME)
	finishRigPresentation(true)

	local snapshot = cameraSnapshot
	local camera = Workspace.CurrentCamera
	if snapshot and camera and restoreCameraSnapshot then
		camera.CFrame = snapshot.cframe
		camera.Focus = snapshot.focus
		camera.FieldOfView = snapshot.fieldOfView
		local subject = snapshot.cameraSubject
		if subject == nil or subject.Parent then
			camera.CameraSubject = subject
		end
		camera.CameraType = snapshot.cameraType
	elseif camera then
		camera.CameraType = Enum.CameraType.Custom
	end
	local ownershipToken = cameraOwnershipToken
	cameraOwnershipToken = nil
	if ownershipToken ~= nil then
		CameraModeController.ReleaseExternalCamera(ownershipToken)
	end

	setOutputHudLayerActive(false)
	restoreResourceGuiAlwaysOnTop()
	presentationActive = false
	presentationStage = "UI"
	setOutputInteractionActive(false)
	exitRequestPending = false
	exitEnabledAt = math.huge
	updateExitButton()
	notificationRevision += 1
	cancelNotificationTweens()
	notificationLabel.Visible = false
	restorePlayerGui()
	gameHudGui = nil
	restoreCoreGui()
	HelmetVisorHUDController.SetCrosshairOnly(false)
	CameraModeController.SetCursorUnlocked(previousCursorUnlocked)
	local screenTargets = resourceScreenTargets
	if screenTargets then
		for _, state in screenTargets do
			if state.gui.Parent then
				state.gui.Position = state.position
			end
		end
	end
	cameraSnapshot = nil
	resourceGui = nil
	resourceScreenTargets = nil
	parallaxX = 0
	parallaxY = 0
	setPresentationLock(false)
end

local function focusPresentationMarker(markerName: string, stage: PresentationStage): boolean
	if not presentationActive or not authoritativeActive then
		return false
	end
	local marker = findCameraMarker(markerName)
	local camera = Workspace.CurrentCamera
	if marker == nil or camera == nil then
		warn(`[CraftingFlowController] Missing camera marker {markerName} or CurrentCamera`)
		return false
	end

	transitionRevision += 1
	if gameHudGui == nil then
		gameHudGui = findGameHudGui()
	end
	presentationStage = stage
	setOutputInteractionActive(stage == "Output")
	setOutputHudLayerActive(stage == "Output")
	if stage == "Output" then
		local item = craftedOutputItem
		local root = craftedOutputRoot
		local itemState = if item then item:GetAttribute("State") else nil
		if
			item == nil
			or root == nil
			or item.Parent == nil
			or root.Parent == nil
			or (itemState ~= "Locked" and itemState ~= "World")
		then
			clearCraftedOutputPresentation(false)
			resolveCraftedOutputSoon()
		end
	end
	parallaxX = 0
	parallaxY = 0
	local craftingGui = resourceGui
	if craftingGui then
		setResourceGuiPresentationVisible(craftingGui, stage == "UI")
	end
	if stage == "Output" then
		GuiService.SelectedObject = nil
	end
	setPromptServiceForStage()
	camera.CameraType = Enum.CameraType.Scriptable
	bindCameraRenderStep()
	tweenCameraBase(marker.CFrame, CONFIG.CAMERA_FIELD_OF_VIEW, CONFIG.CAMERA_ENTER_TWEEN_SECONDS)
	return true
end

local function closePresentation()
	if not presentationActive then
		return
	end
	-- The server has already restored the authoritative character; restore the
	-- local presentation before the camera tween so no displaced rig is exposed.
	finishRigPresentation(true)
	transitionRevision += 1
	local revision = transitionRevision
	exitRequestPending = true
	setOutputInteractionActive(false)
	setOutputHudLayerActive(false)
	ContextActionService:UnbindAction(EXIT_ACTION_NAME)

	local snapshot = cameraSnapshot
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local canTweenBack = snapshot ~= nil
		and snapshot.character == character
		and character ~= nil
		and character.Parent ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
	if not canTweenBack or snapshot == nil then
		finalizePresentation(revision, false)
		return
	end

	local tween = tweenCameraBase(snapshot.cframe, snapshot.fieldOfView, CONFIG.CAMERA_EXIT_TWEEN_SECONDS)
	tween.Completed:Once(function()
		finalizePresentation(revision, true)
	end)
end

local function openPresentation()
	if cinematicSuspended then
		return
	end
	local marker = findCameraMarker(CONFIG.CAMERA_MARKER_NAME)
	local playerMarker = findPlayerMarker()
	local craftingGui = findResourceGui()
	local camera = Workspace.CurrentCamera
	if marker == nil or playerMarker == nil or craftingGui == nil or camera == nil then
		warn(
			"[CraftingFlowController] Missing CraftingUIMarker, DELETERIG, ResourceMatrixHologramUI, or CurrentCamera; exiting"
		)
		Packets.CraftingSessionRequest.send({
			action = CraftingAction.Exit,
		})
		return
	end
	local capturedScreenTargets = captureResourceScreenTargets(craftingGui)
	if craftingGui:IsA("ScreenGui") and #capturedScreenTargets == 0 then
		warn("[CraftingFlowController] ResourceMatrixHologramUI needs a Root or at least one top-level GuiObject")
		Packets.CraftingSessionRequest.send({
			action = CraftingAction.Exit,
		})
		return
	end
	if not beginRigPresentation(playerMarker) then
		warn("[CraftingFlowController] A living local character is required to open the fabricator")
		Packets.CraftingSessionRequest.send({
			action = CraftingAction.Exit,
		})
		return
	end
	if presentationActive then
		transitionRevision += 1
		cancelCameraTweens()
		presentationStage = "UI"
		setOutputInteractionActive(false)
		setOutputHudLayerActive(false)
		local resourceGuiChanged = resourceGui ~= craftingGui
		if resourceGuiChanged then
			restoreResourceGuiAlwaysOnTop()
		end
		resourceGui = craftingGui
		setResourceGuiPresentationVisible(craftingGui, true)
		setPromptServiceForStage()
		if resourceGuiChanged or resourceScreenTargets == nil then
			resourceScreenTargets = capturedScreenTargets
		end
		exitRequestPending = false
		exitEnabledAt = os.clock() + CONFIG.EXIT_ARM_DELAY_SECONDS
		bindExitAction()
		updateExitButton()
		camera.CameraType = Enum.CameraType.Scriptable
		bindCameraRenderStep()
		tweenCameraBase(marker.CFrame, CONFIG.CAMERA_FIELD_OF_VIEW, CONFIG.CAMERA_ENTER_TWEEN_SECONDS)
		return
	end

	transitionRevision += 1
	resourceGui = craftingGui
	resourceScreenTargets = capturedScreenTargets
	gameHudGui = findGameHudGui()
	presentationStage = "UI"
	setOutputInteractionActive(false)
	setPresentationLock(true)
	presentationActive = true
	exitRequestPending = false
	exitEnabledAt = os.clock() + CONFIG.EXIT_ARM_DELAY_SECONDS
	previousCursorUnlocked = CameraModeController.IsCursorUnlocked()
	cameraOwnershipToken = CameraModeController.AcquireExternalCamera("CraftingFlow")
	cameraSnapshot = {
		cameraType = camera.CameraType,
		cameraSubject = camera.CameraSubject,
		cframe = camera.CFrame,
		focus = camera.Focus,
		fieldOfView = camera.FieldOfView,
		character = localPlayer.Character,
	}
	cameraBaseCFrame.Value = camera.CFrame
	parallaxX = 0
	parallaxY = 0

	suppressPlayerGui()
	setResourceGuiPresentationVisible(craftingGui, true)
	suppressCoreGui()
	setPromptServiceForStage()
	HelmetVisorHUDController.SetCrosshairOnly(true)
	CameraModeController.SetCursorUnlocked(true)
	bindExitAction()
	updateExitButton()

	camera.CameraType = Enum.CameraType.Scriptable
	bindCameraRenderStep()
	tweenCameraBase(marker.CFrame, CONFIG.CAMERA_FIELD_OF_VIEW, CONFIG.CAMERA_ENTER_TWEEN_SECONDS)
end

function CraftingFlowController.FocusFabricator(outputId: string?): boolean
	if outputId and outputId ~= "" and outputId ~= activeOutputId then
		activeOutputId = outputId
		activeOutputDragItem = nil
		activeOutputDragRevision = nil
		clearCraftedOutputPresentation(false)
	end
	return focusPresentationMarker(CONFIG.FABRICATOR_CAMERA_MARKER_NAME, "Output")
end

function CraftingFlowController.ReturnToCraftingUI(): boolean
	activeOutputId = nil
	activeOutputDragItem = nil
	activeOutputDragRevision = nil
	return focusPresentationMarker(CONFIG.CAMERA_MARKER_NAME, "UI")
end

local function reconcileOutputDrag()
	if activeOutputId == nil or presentationStage ~= "Output" then
		return
	end
	local item, revision = InteractionController.GetDraggedWorldItem()
	if CraftingOutputRules.HasDragEnded(activeOutputDragItem, activeOutputDragRevision, item, revision) then
		CraftingFlowController.ReturnToCraftingUI()
	elseif
		item and CraftingOutputRules.MatchesOutput(activeOutputId, item:GetAttribute("CraftedOutputId") :: string)
	then
		activeOutputDragItem = item
		activeOutputDragRevision = revision
	end
end

function CraftingFlowController.HandleOutputFeedback(outputId: string, reason: number): boolean
	if not CraftingOutputRules.MatchesOutput(activeOutputId, outputId) then
		return false
	end
	if reason == Network.CraftingResultReason.OutputCollected then
		CraftingFlowController.ReturnToCraftingUI()
	elseif reason == Network.CraftingResultReason.OutputGrabbed then
		-- The slot is available for another craft, but the exact held item still
		-- owns output interaction until pickup/use/store/drop actually succeeds.
		reconcileOutputDrag()
	end
	return true
end

function CraftingFlowController.SetCinematicSuspended(suspended: boolean)
	if cinematicSuspended == suspended then
		return
	end
	cinematicSuspended = suspended
	if suspended then
		if authoritativeActive then
			Packets.CraftingSessionRequest.send({
				action = CraftingAction.Exit,
			})
		end
		if presentationActive then
			local serverWasActive = authoritativeActive
			authoritativeActive = false
			transitionRevision += 1
			finalizePresentation(transitionRevision, false)
			authoritativeActive = serverWasActive
		end
	elseif authoritativeActive then
		-- Never reopen a stale server session as the final cutscene fade clears.
		Packets.CraftingSessionRequest.send({
			action = CraftingAction.Exit,
		})
	end
end

function CraftingFlowController.ShowNotification(message: string, success: boolean)
	showNotification(message, success)
end

function CraftingFlowController.PlayHologramClick()
	playHologramClick()
end

local function reconcileAuthoritativeState()
	authoritativeActive = localPlayer:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) == true
	if authoritativeActive then
		if not cinematicSuspended then
			openPresentation()
		end
	else
		closePresentation()
	end
end

function CraftingFlowController.Init()
	validateConfig()
	playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	setPresentationLock(false)
	setOutputInteractionActive(false)
	local helmetGui = playerGui:WaitForChild("HelmetVisorHUD")
	if not helmetGui:IsA("ScreenGui") then
		error("[CraftingFlowController] PlayerGui.HelmetVisorHUD must be a ScreenGui", 2)
	end
	helmetHudGui = helmetGui
	local clickSound = SoundService:FindFirstChild(CONFIG.UI.CLICK_SOUND_NAME)
	if clickSound and clickSound:IsA("Sound") then
		hologramClickSound = clickSound
	else
		warn(`[CraftingFlowController] SoundService.{CONFIG.UI.CLICK_SOUND_NAME} must be a Sound`)
	end
	createExitGui()
	InteractionController.OnDragStateChanged(reconcileOutputDrag)

	localPlayer:GetAttributeChangedSignal(CONFIG.ACTIVE_ATTRIBUTE_NAME):Connect(reconcileAuthoritativeState)
	localPlayer:GetAttributeChangedSignal(CONFIG.ACTIVE_ATTRIBUTE_NAME):Connect(function()
		if localPlayer:GetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME) ~= true then
			activeOutputId = nil
			activeOutputDragItem = nil
			activeOutputDragRevision = nil
		end
	end)
	localPlayer.CharacterRemoving:Connect(function()
		finishRigPresentation(false)
		if presentationActive then
			authoritativeActive = false
			transitionRevision += 1
			finalizePresentation(transitionRevision, false)
		end
	end)
	playerGui.DescendantAdded:Connect(function(descendant)
		if not presentationActive then
			return
		end
		local gui = asGuiLayer(descendant)
		if gui then
			rememberAndSuppressLayer(gui)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateExitButton)
	-- The idle path returns before allocating; keeping this separate lets a single output animate after the modal closes.
	RunService.RenderStepped:Connect(updateCraftedOutputHover)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local camera = Workspace.CurrentCamera
		if presentationActive and camera then
			camera.CameraType = Enum.CameraType.Scriptable
			local snapshot = cameraSnapshot
			camera.FieldOfView = if authoritativeActive
				then CONFIG.CAMERA_FIELD_OF_VIEW
				else if snapshot then snapshot.fieldOfView else camera.FieldOfView
		end
	end)
	task.defer(reconcileAuthoritativeState)
end

return CraftingFlowController
