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
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local FabricatorMenuCamera = require(ReplicatedStorage.Shared.Modules.FabricatorMenuCamera)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local FabricatorMenuLayout = require(script.Parent.Parent.UI.FabricatorMenuLayout)
local CameraModeController = require(script.Parent.CameraModeController)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local InteractionController = require(script.Parent.InteractionController)

type GuiLayer = LayerCollector

type LayerState = {
	gui: GuiLayer,
	enabled: boolean,
	connection: RBXScriptConnection?,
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
local MENU_CAMERA = CONFIG.MENU.CAMERA
local MENU_PREVIEW = CONFIG.MENU.PREVIEW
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
local VISIBILITY_TRANSPARENCY_THRESHOLD = MENU_CAMERA.VISIBILITY_TRANSPARENCY_THRESHOLD
local VISIBILITY_PADDING_STUDS = MENU_CAMERA.VISIBILITY_PADDING_STUDS
local VISIBILITY_MIN_DISTANCE_STUDS = MENU_CAMERA.VISIBILITY_MIN_DISTANCE_STUDS
local REDUCED_FADE_SECONDS = MENU_CAMERA.REDUCED_FADE_SECONDS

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
local notificationPill: ImageLabel
local notificationDot: ImageLabel
local resourceGui: GuiLayer? = nil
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
local cameraFadeGui: ScreenGui? = nil
local cameraFade: Frame? = nil
local cameraFadeTween: Tween? = nil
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
local notificationTargetHidden = true
local notificationTweens: { Tween } = {}
local craftedOutputItem: BasePart? = nil
local craftedOutputRoot: Instance? = nil
local craftedOutputBasePivot: CFrame? = nil
local craftedOutputHoverStartedAt = 0
local craftedOutputFrameTarget: Vector3? = nil
local craftedOutputFrameSize: Vector3? = nil
local craftedOutputResolveRevision = 0
local activeOutputId: string? = nil
local activeOutputDragItem: BasePart? = nil
local activeOutputDragRevision: number? = nil
local autoExitRevision = 0
local cinematicSuspended = false
local selectedRecipeId: string? = nil
local selectedRecipeLocked = false
local previewFolder: Folder? = nil
local previewModel: Model? = nil
local previewBasePivot: CFrame? = nil
local previewStartedAt = 0
local frameTarget: Vector3? = nil
local frameSize: Vector3? = nil
local cameraTargetCFrame: CFrame? = nil
local cameraEnterDeadline = 0
local presentationConnections: { RBXScriptConnection } = {}
local hiddenRigParts: { [BasePart]: number } = {}
local hiddenRigDecals: { [Decal]: number } = {}
local hiddenRigBillboards: { [BillboardGui]: boolean } = {}
local rigVisibilityConnection: RBXScriptConnection? = nil
local rigDeathConnection: RBXScriptConnection? = nil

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
		or CONFIG.AUTO_EXIT_AFTER_OUTPUT_SECONDS < 0
		or CONFIG.EXIT_DISPLAY_ORDER < 0
		or CONFIG.PARALLAX_RESPONSE <= 0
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

local function hideRigDescendant(descendant: Instance): ()
	if descendant:IsA("BasePart") then
		if hiddenRigParts[descendant] == nil then
			hiddenRigParts[descendant] = descendant.LocalTransparencyModifier
		end
		descendant.LocalTransparencyModifier = 1
	elseif descendant:IsA("Decal") then
		if hiddenRigDecals[descendant] == nil then
			hiddenRigDecals[descendant] = descendant.LocalTransparencyModifier
		end
		descendant.LocalTransparencyModifier = 1
	elseif descendant:IsA("BillboardGui") then
		if hiddenRigBillboards[descendant] == nil then
			hiddenRigBillboards[descendant] = descendant.Enabled
		end
		descendant.Enabled = false
	end
end

local function restoreRigVisibility(): ()
	if rigVisibilityConnection then
		rigVisibilityConnection:Disconnect()
		rigVisibilityConnection = nil
	end
	if rigDeathConnection then
		rigDeathConnection:Disconnect()
		rigDeathConnection = nil
	end
	for part, modifier in hiddenRigParts do
		if part.Parent then
			part.LocalTransparencyModifier = modifier
		end
	end
	for billboard, enabled in hiddenRigBillboards do
		if billboard.Parent then
			billboard.Enabled = enabled
		end
	end
	for decal, modifier in hiddenRigDecals do
		if decal.Parent then
			decal.LocalTransparencyModifier = modifier
		end
	end
	table.clear(hiddenRigParts)
	table.clear(hiddenRigDecals)
	table.clear(hiddenRigBillboards)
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
	for _, descendant in character:GetDescendants() do
		hideRigDescendant(descendant)
	end
	rigVisibilityConnection = character.DescendantAdded:Connect(hideRigDescendant)
	return true
end

local function finishRigPresentation(restorePosition: boolean)
	restoreRigVisibility()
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
	return asGuiLayer(playerGui:FindFirstChild(CONFIG.MENU.SCREEN_GUI_NAME))
end

local function findGameHudGui(): GuiLayer?
	return asGuiLayer(playerGui:FindFirstChild(CONFIG.GAME_HUD_NAME))
end

local function isManagedHudLayer(gui: GuiLayer): boolean
	return gui:IsA("ScreenGui") and gui.Parent == playerGui and gui.Name == HUDConfig.NAMES.SCREEN_GUI
end

local function isAllowedLayer(gui: GuiLayer): boolean
	return gui == flowGui
		or gui == cameraFadeGui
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
	return gui.Name == CONFIG.OUTPUT_CONTROLS_CONTAINER_NAME or gui:GetAttribute("CraftingOutputAction") == true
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

local function updateExitButton(): ()
	local ui = CONFIG.MENU.UI
	local viewport = flowGui.AbsoluteSize
	local m = FabricatorMenuLayout.GetMetrics(viewport, ui)
	exitTextConstraint.MinTextSize, exitTextConstraint.MaxTextSize = ui.MIN_TEXT_PIXELS, m.BUTTON_TEXT
	exitStroke.Thickness = ui.BUTTON_STROKE
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local anchor = if touch then CONFIG.TOUCH_EXIT_BOTTOM else CONFIG.DESKTOP_EXIT_CORNER
	-- Centre-anchored so a press scales from the middle, offset back from the placed edge.
	exitButton.Position =
		UDim2.new(anchor.X.Scale, if touch then 0 else -m.BUTTON_WIDTH / 2, anchor.Y.Scale, -m.BUTTON_HEIGHT / 2)
	exitButton.Size = UDim2.fromOffset(m.BUTTON_WIDTH, m.BUTTON_HEIGHT)
	local exitTop = anchor.Y.Scale * viewport.Y - m.BUTTON_HEIGHT
	exitButton.Text = FabricatorMenuLayout.InputLabel(UserInputService.PreferredInput, "EXIT", CONFIG.MENU)
	exitButton.TextSize = m.BUTTON_TEXT
	exitButton.Visible = presentationActive and presentationStage == "Output"
	exitButton.Active = exitButton.Visible
	notificationTextConstraint.MinTextSize, notificationTextConstraint.MaxTextSize = ui.MIN_TEXT_PIXELS, m.TOAST_TEXT
	notificationLabel.Position = UDim2.new(0.5, 0, 0, math.min(m.BUTTON_Y, exitTop) - m.TOAST_GAP)
	notificationLabel.Size =
		UDim2.fromOffset(math.min(m.TOAST_WIDTH, flowGui.AbsoluteSize.X - m.SIDE_MARGIN * 2), m.TOAST_HEIGHT)
	notificationLabel.TextSize = m.TOAST_TEXT
	local pad = notificationLabel:FindFirstChildOfClass("UIPadding") :: UIPadding
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, m.PILL_DOT + m.PILL_GAP * 2), UDim.new(0, m.PILL_GAP)
	-- UIPadding also insets descendants; expand the backing back to the full pill.
	notificationPill.Position = UDim2.fromOffset(-pad.PaddingLeft.Offset, 0)
	notificationPill.Size = UDim2.new(1, pad.PaddingLeft.Offset + pad.PaddingRight.Offset, 1, 0)
	notificationDot.Size = UDim2.fromOffset(m.PILL_DOT, m.PILL_DOT)
	notificationDot.Position = UDim2.new(0, -m.PILL_DOT - m.PILL_GAP, 0.5, 0)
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
	-- The menu closes quietly when the server ends the session, so the press plays the
	-- close cue itself while the menu is up.
	if presentationStage == "UI" then
		SoundCues.play("ui_close")
	else
		playHologramClick()
	end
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

local function createExitGui(): ()
	local ui = CONFIG.MENU.UI
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "CraftingFlowGui", false, CONFIG.EXIT_DISPLAY_ORDER
	gui.IgnoreGuiInset, gui.ScreenInsets = true, Enum.ScreenInsets.DeviceSafeInsets
	gui.SafeAreaCompatibility, gui.ClipToDeviceSafeArea = Enum.SafeAreaCompatibility.None, true
	gui.Enabled, gui.Parent = false, playerGui
	flowGui = gui

	local button = Instance.new("TextButton")
	button.Name, button.AnchorPoint = "ExitButton", Vector2.new(0.5, 0.5)
	button.AutoButtonColor, button.Selectable = false, true
	button.FontFace = Font.new(ui.FONT_ASSET, Enum.FontWeight.Heavy)
	button.TextColor3, button.TextStrokeTransparency = ui.COLORS.WHITE, 1
	button.TextScaled, button.Visible, button.Parent = true, false, gui
	exitButton = button
	exitStroke = FabricatorMenuLayout.StyleSurface(button, ui, ui.BUTTON_RADIUS, ui.BUTTON_STROKE)
	exitTextConstraint = Instance.new("UITextSizeConstraint")
	exitTextConstraint.Parent = button
	local minimum = Instance.new("UISizeConstraint")
	minimum.MinSize, minimum.Parent = Vector2.new(0, ui.MIN_TARGET_PIXELS), button
	button.Activated:Connect(requestExit)

	local scale = Instance.new("UIScale")
	scale.Parent = button
	local animation: Tween? = nil
	local hovered, pressed = false, false
	local function retarget(): ()
		if animation then
			animation:Cancel()
			animation = nil
		end
		if localPlayer:GetAttribute("ReducedHudMotion") == true or not button.Visible then
			scale.Scale = 1
			return
		end
		local motion = CONFIG.MENU.MOTION
		animation = TweenService:Create(
			scale,
			TweenInfo.new(
				if pressed then motion.PRESS_IN_SECONDS else motion.HOVER_SECONDS,
				motion.INTERACTION_EASING_STYLE,
				motion.INTERACTION_EASING_DIRECTION
			),
			{
				Scale = if pressed then motion.PRESS_SCALE elseif hovered then motion.HOVER_SCALE else 1,
			}
		)
		if animation then
			animation:Play()
		end
	end
	button.MouseEnter:Connect(function()
		hovered = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		retarget()
	end)
	button.MouseLeave:Connect(function()
		hovered, pressed = false, false
		retarget()
	end)
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.KeyCode == Enum.KeyCode.ButtonA
	end
	button.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			pressed = true
			retarget()
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if isPress(input) then
			pressed = false
			retarget()
		end
	end)
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		hovered, pressed = false, false
		retarget()
	end)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
		retarget()
		if localPlayer:GetAttribute("ReducedHudMotion") == true and notificationLabel.Visible then
			for _, tween in notificationTweens do
				tween:Cancel()
			end
			table.clear(notificationTweens)
			notificationLabel.TextTransparency = if notificationTargetHidden then 1 else 0
			notificationPill.ImageTransparency = if notificationTargetHidden then 1 else ui.ALPHA.PILL
			notificationDot.ImageTransparency = if notificationTargetHidden then 1 else 0
			notificationLabel.Visible = not notificationTargetHidden
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		hovered, pressed = false, false
		retarget()
	end)

	local notification = Instance.new("TextLabel")
	notification.Name, notification.AnchorPoint = "Notification", Vector2.new(0.5, 1)
	notification.BackgroundTransparency, notification.BorderSizePixel = 1, 0
	notification.FontFace = Font.new(ui.FONT_ASSET, Enum.FontWeight.Heavy)
	notification.Text, notification.TextColor3 = "", ui.COLORS.WHITE
	notification.TextScaled, notification.TextWrapped, notification.TextStrokeTransparency = true, true, 1
	notification.TextTransparency, notification.Visible, notification.ZIndex = 1, false, 20
	notification.Parent, notificationLabel = gui, notification
	Instance.new("UIPadding").Parent = notification
	notificationTextConstraint = Instance.new("UITextSizeConstraint")
	notificationTextConstraint.Parent = notification
	local pill = Instance.new("ImageLabel")
	pill.Name, pill.BackgroundTransparency, pill.Image = "Bck", 1, ui.ASSETS.PILL
	pill.ImageColor3, pill.ImageTransparency = ui.COLORS.BLACK, ui.ALPHA.PILL
	pill.Size, pill.ZIndex, pill.Parent = UDim2.fromScale(1, 1), notification.ZIndex - 1, notification
	notificationPill = pill
	local dot = Instance.new("ImageLabel")
	dot.Name, dot.BackgroundTransparency, dot.Image = "Dot", 1, ui.ASSETS.DOT
	dot.ScaleType, dot.AnchorPoint, dot.ZIndex, dot.Parent =
		Enum.ScaleType.Fit, Vector2.new(0, 0.5), notification.ZIndex, notification
	notificationDot = dot
	updateExitButton()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateExitButton)
end

local function cancelNotificationTweens()
	for _, tween in notificationTweens do
		tween:Cancel()
	end
	table.clear(notificationTweens)
end

local function showNotification(message: string, success: boolean): ()
	if message == "" or not presentationActive then
		return
	end
	notificationRevision += 1
	local revision = notificationRevision
	cancelNotificationTweens()
	local ui = CONFIG.MENU.UI
	notificationLabel.Text, notificationLabel.TextColor3 = message, ui.COLORS.WHITE
	notificationDot.ImageColor3 = if success then ui.COLORS.GREEN else ui.COLORS.RED
	notificationLabel.Visible = true
	local function fade(hidden: boolean): ()
		notificationTargetHidden = hidden
		cancelNotificationTweens()
		local seconds = if localPlayer:GetAttribute("ReducedHudMotion") == true
			then 0
			else CONFIG.NOTIFICATION.TWEEN_SECONDS
		local targets: { { object: Instance, property: string, value: number } } = {
			{ object = notificationLabel, property = "TextTransparency", value = if hidden then 1 else 0 },
			{
				object = notificationPill,
				property = "ImageTransparency",
				value = if hidden then 1 else ui.ALPHA.PILL,
			},
			{ object = notificationDot, property = "ImageTransparency", value = if hidden then 1 else 0 },
		}
		for _, entry in targets do
			if seconds == 0 then
				(entry.object :: any)[entry.property] = entry.value
			else
				local tween = TweenService:Create(
					entry.object,
					TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ [entry.property] = entry.value }
				)
				table.insert(notificationTweens, tween)
				tween:Play()
			end
		end
	end
	notificationLabel.TextTransparency, notificationPill.ImageTransparency, notificationDot.ImageTransparency = 1, 1, 1
	fade(false)
	task.delay(CONFIG.NOTIFICATION.DISPLAY_SECONDS, function()
		if revision ~= notificationRevision or not notificationLabel.Visible then
			return
		end
		fade(true)
		local seconds = if localPlayer:GetAttribute("ReducedHudMotion") == true
			then 0
			else CONFIG.NOTIFICATION.TWEEN_SECONDS
		task.delay(seconds, function()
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
	if cameraFadeTween then
		cameraFadeTween:Cancel()
		cameraFadeTween = nil
	end
	if cameraFadeGui then
		cameraFadeGui.Enabled = false
	end
end

local function fadeCameraCut(): ()
	local gui = cameraFadeGui
	local fade = cameraFade
	if gui == nil or fade == nil then
		local newGui = Instance.new("ScreenGui")
		newGui.Name = "FabricatorCameraFade"
		newGui.ResetOnSpawn = false
		newGui.IgnoreGuiInset = true
		newGui.ScreenInsets = Enum.ScreenInsets.None
		newGui.DisplayOrder = CONFIG.EXIT_DISPLAY_ORDER
		local newFade = Instance.new("Frame")
		newFade.Size = UDim2.fromScale(1, 1)
		newFade.BackgroundColor3 = Color3.new(0, 0, 0)
		newFade.BorderSizePixel = 0
		newFade.Parent = newGui
		cameraFadeGui = newGui
		cameraFade = newFade
		newGui.Parent = playerGui
		gui, fade = newGui, newFade
	end
	assert(gui ~= nil and fade ~= nil)
	gui.Enabled = true
	fade.BackgroundTransparency = 0
	local tween = TweenService:Create(fade, TweenInfo.new(REDUCED_FADE_SECONDS), { BackgroundTransparency = 1 })
	cameraFadeTween = tween
	tween:Play()
end

local function tweenCameraBase(
	targetCFrame: CFrame,
	targetFieldOfView: number,
	duration: number,
	easingStyle: Enum.EasingStyle?,
	easingDirection: Enum.EasingDirection?
): Tween
	cancelCameraTweens()
	cameraTargetCFrame = targetCFrame
	local reducedMotion = localPlayer:GetAttribute("ReducedHudMotion") == true
	local camera = Workspace.CurrentCamera
	if reducedMotion then
		-- Cut under a short fade; the completion tween holds the already-set
		-- target so the normal exit cleanup still runs after the fade.
		cameraBaseCFrame.Value = targetCFrame
		if camera then
			camera.CFrame = targetCFrame
			camera.FieldOfView = targetFieldOfView
		end
		fadeCameraCut()
	end
	local tweenInfo = TweenInfo.new(
		if reducedMotion then REDUCED_FADE_SECONDS else duration,
		easingStyle or Enum.EasingStyle.Quint,
		easingDirection or Enum.EasingDirection.Out
	)
	local baseTween = TweenService:Create(cameraBaseCFrame, tweenInfo, { Value = targetCFrame })
	cameraTween = baseTween
	if camera then
		local fovTween = TweenService:Create(camera, tweenInfo, { FieldOfView = targetFieldOfView })
		fieldOfViewTween = fovTween
		fovTween:Play()
	end
	baseTween:Play()
	return baseTween
end

local function clearPreview(): ()
	local folder = previewFolder
	previewFolder = nil
	previewModel = nil
	previewBasePivot = nil
	if folder then
		folder:Destroy()
	end
end

local function findFabricator(): Instance?
	local gameMap = Workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
	local craftArea = if gameMap then gameMap:FindFirstChild(CONFIG.CRAFT_AREA_NAME) else nil
	return if craftArea then craftArea:FindFirstChild(CONFIG.FABRICATOR_NAME) else nil
end

local function findPreviewSpot(): CFrame?
	local fabricator = findFabricator()
	if fabricator == nil then
		return nil
	end
	local hoverPart = fabricator:FindFirstChild(CONFIG.OUTPUT.HOVER_PART_NAME)
	if hoverPart and hoverPart:IsA("BasePart") then
		return hoverPart.CFrame
	end
	local plate = fabricator:FindFirstChild(CONFIG.BUILD_PLATE_NAME, true)
	return if plate and plate:IsA("BasePart")
		then plate.CFrame * CFrame.new(0, plate.Size.Y * 0.5 + MENU_PREVIEW.HEIGHT_STUDS, 0)
		else nil
end

local function isOutputSlotOccupied(): boolean
	for _, candidate in CollectionService:GetTagged(WORLD_ITEM_TAG) do
		if
			candidate:IsDescendantOf(Workspace)
			and candidate:GetAttribute(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME) == true
		then
			return true
		end
	end
	return false
end

local function cacheItemFraming(root: Model | BasePart, pivot: CFrame): ()
	local bounds: CFrame
	local size: Vector3
	if root:IsA("Model") then
		bounds, size = root:GetBoundingBox()
	else
		bounds, size = root.CFrame, root.Size
	end
	local radius = 0
	local minY, maxY = math.huge, -math.huge
	-- Cache the complete spin/hover envelope once. A long off-center handle
	-- cannot rotate into the panels between selection changes.
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				local corner = pivot:PointToObjectSpace(
					bounds:PointToWorldSpace(Vector3.new(size.X * x, size.Y * y, size.Z * z) * 0.5)
				)
				radius = math.max(radius, math.sqrt(corner.X * corner.X + corner.Z * corner.Z))
				minY = math.min(minY, corner.Y)
				maxY = math.max(maxY, corner.Y)
			end
		end
	end
	maxY += CONFIG.OUTPUT.HOVER_TRAVEL_STUDS
	local orbitSize = Vector3.new(radius * 2, maxY - minY, radius * 2)
	local right, up, look = pivot.RightVector, pivot.UpVector, pivot.LookVector
	frameSize = Vector3.new(
		math.abs(right.X) * orbitSize.X + math.abs(up.X) * orbitSize.Y + math.abs(look.X) * orbitSize.Z,
		math.abs(right.Y) * orbitSize.X + math.abs(up.Y) * orbitSize.Y + math.abs(look.Y) * orbitSize.Z,
		math.abs(right.Z) * orbitSize.X + math.abs(up.Z) * orbitSize.Y + math.abs(look.Z) * orbitSize.Z
	)
	frameTarget = pivot:PointToWorldSpace(Vector3.new(0, (minY + maxY) * 0.5, 0))
end

local function getMenuCameraTarget(): CFrame?
	local marker = findCameraMarker(CONFIG.FABRICATOR_CAMERA_MARKER_NAME)
	local camera = Workspace.CurrentCamera
	local target = frameTarget
	local size = frameSize
	if target == nil or size == nil then
		local spot = findPreviewSpot()
		target = if spot then spot.Position else nil
		size = Vector3.zero
	end
	if marker == nil or camera == nil or target == nil or size == nil then
		return nil
	end
	local direction = FabricatorMenuCamera.GetMarkerDirection(
		marker.CFrame.LookVector,
		MENU_CAMERA.ELEVATION_DEGREES,
		MENU_CAMERA.YAW_DEGREES
	)
	local viewport = camera.ViewportSize
	local aspect = if viewport.Y > 0 then viewport.X / viewport.Y else MENU_CAMERA.REFERENCE_ASPECT
	local reach = math.max(1, MENU_CAMERA.REFERENCE_ASPECT / aspect)
	local distance = FabricatorMenuCamera.GetFitDistance(
		size,
		direction,
		CONFIG.CAMERA_FIELD_OF_VIEW,
		viewport,
		MENU_CAMERA.PREVIEW_MIN,
		MENU_CAMERA.PREVIEW_MAX,
		MENU_CAMERA.MIN_DISTANCE_STUDS * reach,
		MENU_CAMERA.MAX_DISTANCE_STUDS * reach
	)
	-- Queries and exclusion allocations are event-driven, never in the render step.
	local excluded: { Instance } = { marker }
	if previewFolder then
		table.insert(excluded, previewFolder)
	end
	if craftedOutputRoot then
		table.insert(excluded, craftedOutputRoot)
	end
	if localPlayer.Character then
		table.insert(excluded, localPlayer.Character :: Model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	local hit = Workspace:Raycast(target, direction * distance, params)
	while hit and hit.Instance:IsA("BasePart") and hit.Instance.Transparency >= VISIBILITY_TRANSPARENCY_THRESHOLD do
		table.insert(excluded, hit.Instance)
		params.FilterDescendantsInstances = excluded
		hit = Workspace:Raycast(target, direction * distance, params)
	end
	if hit then
		-- Visibility takes precedence over the normal fit minimum at a nearby wall.
		distance = math.min(distance, math.max(VISIBILITY_MIN_DISTANCE_STUDS, hit.Distance - VISIBILITY_PADDING_STUDS))
	end
	return CFrame.lookAt(target + direction * distance, target)
end

local function reframeMenuCamera(): ()
	if not presentationActive or not authoritativeActive or exitRequestPending then
		return
	end
	local target = getMenuCameraTarget()
	if target == nil then
		return
	end
	local previous = cameraTargetCFrame
	if
		previous
		and (previous.Position - target.Position).Magnitude < 0.0001
		and previous.LookVector:Dot(target.LookVector) > 0.999999
	then
		return
	end
	local enterRemaining = cameraEnterDeadline - os.clock()
	tweenCameraBase(
		target,
		CONFIG.CAMERA_FIELD_OF_VIEW,
		if enterRemaining > 0 then enterRemaining else MENU_CAMERA.REFRAME_SECONDS,
		if enterRemaining > 0 then Enum.EasingStyle.Quint else MENU_CAMERA.REFRAME_EASING_STYLE,
		if enterRemaining > 0 then Enum.EasingDirection.Out else MENU_CAMERA.REFRAME_EASING_DIRECTION
	)
end

local function refreshPreview(shouldReframe: boolean): ()
	if
		not presentationActive
		or not authoritativeActive
		or exitRequestPending
		or presentationStage ~= "UI"
		or isOutputSlotOccupied()
	then
		clearPreview()
		return
	end
	if previewModel and previewModel.Parent then
		return
	end
	local recipeId = selectedRecipeId
	local recipe = if recipeId then CraftingCatalog.GetRecipe(recipeId) else nil
	local assets = ReplicatedStorage:FindFirstChild(CONFIG.PREVIEW_FOLDER_NAME)
	local template = if assets and recipe then assets:FindFirstChild(recipe.previewAssetName) else nil
	local spot = findPreviewSpot()
	if
		template == nil
		or not template:IsA("Model")
		or template:FindFirstChildWhichIsA("BasePart", true) == nil
		or spot == nil
	then
		return
	end
	clearPreview()
	local folder = Instance.new("Folder")
	folder.Name = "FabricatorMenuPreview"
	local clone = template:Clone()
	clone.PrimaryPart = nil
	clone.WorldPivot = CFrame.identity
	if recipe and GameConfig.WORLD_ITEMS.DEFINITIONS[recipe.outputItemType] == nil then
		-- CreateGroundTool centers its collider on bounds aligned to the visual
		-- Handle. Reproduce that pivot from the same published art.
		local handle = clone:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			clone.PrimaryPart = handle
			local bounds = clone:GetBoundingBox()
			clone.PrimaryPart = nil
			clone.WorldPivot = bounds
		end
	end
	for _, descendant in clone:GetDescendants() do
		for _, tag in CollectionService:GetTags(descendant) do
			CollectionService:RemoveTag(descendant, tag)
		end
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			if selectedRecipeLocked then
				descendant.Color = MENU_PREVIEW.LOCKED_FILL_COLOR
				descendant.Transparency = math.max(descendant.Transparency, MENU_PREVIEW.LOCKED_FILL_TRANSPARENCY)
			end
		elseif descendant:IsA("LuaSourceContainer") or descendant:IsA("Highlight") then
			descendant:Destroy()
		end
	end
	for _, tag in CollectionService:GetTags(clone) do
		CollectionService:RemoveTag(clone, tag)
	end
	if selectedRecipeLocked then
		local highlight = Instance.new("Highlight")
		highlight.Name = "LockedRecipe"
		highlight.Adornee = clone
		highlight.FillColor = MENU_PREVIEW.LOCKED_FILL_COLOR
		highlight.FillTransparency = MENU_PREVIEW.LOCKED_FILL_TRANSPARENCY
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = clone
	end
	clone:PivotTo(spot)
	clone.Parent = folder
	previewFolder = folder
	previewModel = clone
	previewBasePivot = spot
	previewStartedAt = os.clock()
	folder.Parent = Workspace
	cacheItemFraming(clone, spot)
	if shouldReframe then
		reframeMenuCamera()
	end
end

local function updatePreview(): ()
	local model = previewModel
	local pivot = previewBasePivot
	if model == nil or pivot == nil or model.Parent == nil then
		return
	end
	local elapsed = os.clock() - previewStartedAt
	local offset = (1 - math.cos(elapsed * math.pi * 2 * CONFIG.OUTPUT.HOVER_FREQUENCY_HZ))
		* 0.5
		* CONFIG.OUTPUT.HOVER_TRAVEL_STUDS
	local yaw = math.rad(elapsed * CONFIG.OUTPUT.SPIN_SPEED_DEGREES_PER_SECOND)
	-- Only bounded transform math in the existing camera callback; no scans or connections.
	model:PivotTo(pivot * CFrame.new(0, offset, 0) * CFrame.Angles(0, yaw, 0))
end

local function getPointerTarget(camera: Camera): (number, number)
	if
		UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or localPlayer:GetAttribute("ReducedHudMotion") == true
		or not authoritativeActive
	then
		return 0, 0
	end
	if presentationStage == "Output" then
		-- Hold the displayed pose while taking an item; easing back to zero here
		-- would move the camera on acceptance even when the bounds are identical.
		return parallaxX, parallaxY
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
	craftedOutputFrameTarget = nil
	craftedOutputFrameSize = nil
end

local function captureCraftedOutput(): boolean
	for _, candidate in CollectionService:GetTagged(WORLD_ITEM_TAG) do
		local itemState = candidate:GetAttribute("State")
		if
			candidate:IsA("BasePart")
			and candidate:GetAttribute("CraftedOutput") == true
			and (activeOutputId == nil or candidate:GetAttribute("CraftedOutputId") == activeOutputId)
			and candidate:GetAttribute(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME) == true
			and (candidate:GetAttribute("PickupOwnerUserId") == localPlayer.UserId or candidate:GetAttribute(
				"CraftedByUserId"
			) == localPlayer.UserId or candidate:GetAttribute("CraftedOutputId") == activeOutputId)
			and (itemState == "Locked" or itemState == "World")
		then
			local root = getWorldItemPresentationRoot(candidate)
			if activeOutputId == nil then
				local outputId = candidate:GetAttribute("CraftedOutputId")
				if type(outputId) == "string" then
					activeOutputId = outputId
				end
			end
			if craftedOutputItem ~= candidate or craftedOutputRoot ~= root or craftedOutputBasePivot == nil then
				craftedOutputItem = candidate
				craftedOutputRoot = root
				craftedOutputBasePivot = if root:IsA("Model") then root:GetPivot() else (root :: BasePart).CFrame
				craftedOutputHoverStartedAt = os.clock()
				cacheItemFraming(root :: Model | BasePart, craftedOutputBasePivot :: CFrame)
				craftedOutputFrameTarget = frameTarget
				craftedOutputFrameSize = frameSize
			end
			if presentationActive then
				clearPreview()
				frameTarget = craftedOutputFrameTarget
				frameSize = craftedOutputFrameSize
				reframeMenuCamera()
			end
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
	updatePreview()
	local targetX, targetY = getPointerTarget(camera)
	local alpha = 1 - math.exp(-CONFIG.PARALLAX_RESPONSE * math.max(deltaTime, 0))
	parallaxX += (targetX - parallaxX) * alpha
	parallaxY += (targetY - parallaxY) * alpha

	camera.CameraType = Enum.CameraType.Scriptable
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

local function finalizePresentation(revision: number, restoreCameraSnapshot: boolean)
	-- A closed session never inherits an earlier craft's auto-exit timer.
	autoExitRevision += 1
	if revision ~= transitionRevision or authoritativeActive then
		return
	end
	cancelCameraTweens()
	clearPreview()
	craftedOutputResolveRevision += 1
	for _, connection in presentationConnections do
		connection:Disconnect()
	end
	table.clear(presentationConnections)
	frameTarget = nil
	frameSize = nil
	cameraTargetCFrame = nil
	cameraEnterDeadline = 0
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
	cameraSnapshot = nil
	resourceGui = nil
	parallaxX = 0
	parallaxY = 0
	setPresentationLock(false)
end

local function setPresentationStage(stage: PresentationStage): boolean
	if not presentationActive or not authoritativeActive then
		return false
	end

	transitionRevision += 1
	if gameHudGui == nil then
		gameHudGui = findGameHudGui()
	end
	presentationStage = stage
	updateExitButton()
	setOutputInteractionActive(stage == "Output")
	setOutputHudLayerActive(stage == "Output")
	if stage == "Output" then
		clearPreview()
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
	if stage == "Output" then
		GuiService.SelectedObject = nil
	end
	setPromptServiceForStage()
	if stage == "UI" then
		-- Respawning the same selection must not restart a camera transition.
		refreshPreview(false)
	end
	return true
end

local function closePresentation()
	if not presentationActive then
		return
	end
	autoExitRevision += 1
	clearPreview()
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

local function observePresentation(): ()
	for _, connection in presentationConnections do
		connection:Disconnect()
	end
	table.clear(presentationConnections)
	local function refresh(): ()
		refreshPreview(true)
	end
	local function watchOutput(candidate: Instance): ()
		table.insert(
			presentationConnections,
			candidate:GetAttributeChangedSignal(CONFIG.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME):Connect(refresh)
		)
		table.insert(presentationConnections, candidate.AncestryChanged:Connect(refresh))
		refresh()
	end
	for _, candidate in CollectionService:GetTagged(WORLD_ITEM_TAG) do
		watchOutput(candidate)
	end
	table.insert(presentationConnections, CollectionService:GetInstanceAddedSignal(WORLD_ITEM_TAG):Connect(watchOutput))
	table.insert(presentationConnections, CollectionService:GetInstanceRemovedSignal(WORLD_ITEM_TAG):Connect(refresh))
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(
			presentationConnections,
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(reframeMenuCamera)
		)
	end
	local assets = ReplicatedStorage:FindFirstChild(CONFIG.PREVIEW_FOLDER_NAME)
	if assets then
		table.insert(presentationConnections, assets.ChildAdded:Connect(refresh))
	end
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		if rigDeathConnection then
			rigDeathConnection:Disconnect()
		end
		rigDeathConnection = humanoid.Died:Connect(function()
			authoritativeActive = false
			transitionRevision += 1
			finalizePresentation(transitionRevision, false)
		end)
	end
end

local function openPresentation()
	if cinematicSuspended then
		return
	end
	local marker = findCameraMarker(CONFIG.FABRICATOR_CAMERA_MARKER_NAME)
	local playerMarker = findPlayerMarker()
	local craftingGui = findResourceGui()
	local camera = Workspace.CurrentCamera
	if marker == nil or playerMarker == nil or craftingGui == nil or camera == nil or findPreviewSpot() == nil then
		warn(
			"[CraftingFlowController] Missing FabricatorMarker, preview spot, DELETERIG, crafting menu, or CurrentCamera; exiting"
		)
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
	cameraEnterDeadline = os.clock() + CONFIG.CAMERA_ENTER_TWEEN_SECONDS
	if presentationActive then
		transitionRevision += 1
		cancelCameraTweens()
		presentationStage = "UI"
		setOutputInteractionActive(false)
		setOutputHudLayerActive(false)
		resourceGui = craftingGui
		setPromptServiceForStage()
		exitRequestPending = false
		exitEnabledAt = os.clock() + CONFIG.EXIT_ARM_DELAY_SECONDS
		bindExitAction()
		updateExitButton()
		camera.CameraType = Enum.CameraType.Scriptable
		bindCameraRenderStep()
		refreshPreview(false)
		observePresentation()
		captureCraftedOutput()
		local target = getMenuCameraTarget()
		if target then
			tweenCameraBase(target, CONFIG.CAMERA_FIELD_OF_VIEW, CONFIG.CAMERA_ENTER_TWEEN_SECONDS)
		end
		return
	end

	transitionRevision += 1
	resourceGui = craftingGui
	gameHudGui = findGameHudGui()
	presentationStage = "UI"
	setOutputInteractionActive(false)
	setPresentationLock(true)
	presentationActive = true
	exitRequestPending = false
	exitEnabledAt = os.clock() + CONFIG.EXIT_ARM_DELAY_SECONDS
	previousCursorUnlocked = CameraModeController.IsCursorUnlocked()
	cameraOwnershipToken = CameraModeController.AcquireExternalCamera("CraftingFlow")
	-- Acquiring an external camera restores CameraModeController's managed parts.
	-- Reapply our hiding without replacing the pre-menu transparency snapshots.
	local character = localPlayer.Character
	if character then
		for _, descendant in character:GetDescendants() do
			hideRigDescendant(descendant)
		end
	end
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
	suppressCoreGui()
	setPromptServiceForStage()
	HelmetVisorHUDController.SetCrosshairOnly(true)
	CameraModeController.SetCursorUnlocked(true)
	bindExitAction()
	updateExitButton()

	camera.CameraType = Enum.CameraType.Scriptable
	bindCameraRenderStep()
	refreshPreview(false)
	observePresentation()
	captureCraftedOutput()
	local target = getMenuCameraTarget()
	if target then
		tweenCameraBase(target, CONFIG.CAMERA_FIELD_OF_VIEW, CONFIG.CAMERA_ENTER_TWEEN_SECONDS)
	end
end

function CraftingFlowController.SetSelectedRecipe(recipeId: string, locked: boolean): boolean
	if CraftingCatalog.GetRecipe(recipeId) == nil then
		return false
	end
	if selectedRecipeId ~= recipeId or selectedRecipeLocked ~= locked then
		clearPreview()
		selectedRecipeId = recipeId
		selectedRecipeLocked = locked
	end
	refreshPreview(true)
	return true
end

function CraftingFlowController.ClearPreview(): ()
	clearPreview()
end

function CraftingFlowController.FocusFabricator(outputId: string?): boolean
	clearPreview()
	if outputId and outputId ~= "" and outputId ~= activeOutputId then
		activeOutputId = outputId
		activeOutputDragItem = nil
		activeOutputDragRevision = nil
		clearCraftedOutputPresentation(false)
	end
	return setPresentationStage("Output")
end

-- Leaves the fabricator once this craft's arm clip has produced its output. The server
-- publishes the clip start before it answers the craft, so the fabricator's attributes
-- normally hold this clip; a clip that already ended is a stale read and waits a full one.
function CraftingFlowController.ExitAfterCraftOutput(outputId: string): ()
	autoExitRevision += 1
	local revision = autoExitRevision
	local fabricator = findFabricator()
	local arm = CONFIG.ARM_ANIMATION
	local startedAt = if fabricator then fabricator:GetAttribute(arm.STARTED_AT_ATTRIBUTE) else nil
	local seconds = if fabricator then fabricator:GetAttribute(arm.SECONDS_ATTRIBUTE) else nil
	local fullClip = CONFIG.OUTPUT.REVEAL_SECONDS
	local remaining = fullClip
	if type(startedAt) == "number" and type(seconds) == "number" then
		local left = startedAt + seconds - Workspace:GetServerTimeNow()
		if left == left and left > 0 then
			remaining = math.min(left, fullClip)
		end
	end
	task.delay(remaining + CONFIG.AUTO_EXIT_AFTER_OUTPUT_SECONDS, function()
		if
			revision ~= autoExitRevision
			or presentationStage ~= "Output"
			or activeOutputId ~= outputId
			or activeOutputDragItem ~= nil
		then
			return
		end
		requestExit()
	end)
end

function CraftingFlowController.ReturnToCraftingUI(): boolean
	activeOutputId = nil
	activeOutputDragItem = nil
	activeOutputDragRevision = nil
	return setPresentationStage("UI")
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
			observePresentation()
			cameraTargetCFrame = nil
			reframeMenuCamera()
		end
	end)
	task.defer(reconcileAuthoritativeState)
end

return CraftingFlowController
