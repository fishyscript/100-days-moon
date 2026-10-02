--!strict

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassMenuCameraFit = require(script.Parent.Parent.Modules.ClassMenuCameraFit)
local ClassMenuView = require(script.Parent.Parent.UI.ClassMenuView)
local ClassMenuReveal = require(script.Parent.Parent.UI.ClassMenuReveal)
local ClassShopController = require(script.Parent.ClassShopController)
local CONFIG = GameConfig.LOBBY_CLASSES
local PLAYER = Players.LocalPlayer
local RENDER_NAME = "LobbyClassMenuCamera"
local MOVEMENT_ACTION = "LobbyClassMenuMovement"
local EXIT_ACTION = "LobbyClassMenuExit"

type ProjectionBounds = ClassMenuCameraFit.ProjectionBounds

type Session = {
	npc: Model,
	pivot: CFrame,
	scale: number,
	marker: BasePart,
	plane: BasePart,
	light: PointLight,
	lightEnabled: boolean,
	gui: SurfaceGui,
	camera: Camera,
	cameraType: Enum.CameraType,
	cameraSubject: (BasePart | Humanoid)?,
	cameraCFrame: CFrame,
	cameraFocus: CFrame,
	fov: number,
	base: CFrameValue,
	mouseBehavior: Enum.MouseBehavior,
	mouseIconEnabled: boolean,
	promptsEnabled: boolean,
	humanoid: Humanoid,
	autoRotate: boolean,
	controls: any,
	controlsWereEnabled: boolean,
	connections: { RBXScriptConnection },
	screens: { [ScreenGui]: boolean },
}

local Controller = { Priority = 90 }
local state = "Closed"
local revision = 0
local initialized = false
local session: Session? = nil
local view: ClassMenuView.View? = nil
local reveal: ClassMenuReveal.Reveal? = nil
local boundGui: SurfaceGui? = nil
local cameraTween: Tween? = nil
local fovTween: Tween? = nil
local touchExit: ScreenGui? = nil

local function reducedMotion(): boolean
	return PLAYER:GetAttribute("ReducedHudMotion") == true
end

local function updateTouchExit()
	if touchExit then
		touchExit.Enabled = state ~= "Closed"
			and state ~= "Returning"
			and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
end

local function setState(nextState: string)
	state = nextState
	PLAYER:SetAttribute(CONFIG.STATE_ATTRIBUTE, nextState)
	PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE, nextState ~= "Closed")
	updateTouchExit()
end

local function cancelTweens()
	if cameraTween then
		cameraTween:Cancel()
		cameraTween = nil
	end
	if fovTween then
		fovTween:Cancel()
		fovTween = nil
	end
	if reveal then
		reveal:Cancel()
	end
end

local function cleanup()
	local current = session
	session = nil
	cancelTweens()
	RunService:UnbindFromRenderStep(RENDER_NAME)
	ContextActionService:UnbindAction(MOVEMENT_ACTION)
	ContextActionService:UnbindAction(EXIT_ACTION)
	if view then
		view:SetInteractive(false)
	end
	if current then
		for _, connection in current.connections do
			connection:Disconnect()
		end
		current.gui.Enabled = false
		if reveal then
			reveal:Restore()
		end
		if current.npc:IsDescendantOf(Workspace) then
			current.npc:ScaleTo(current.scale)
			current.npc:PivotTo(current.pivot)
		end
		if current.light.Parent then
			current.light.Enabled = current.lightEnabled
		end
		local camera = current.camera
		if camera == Workspace.CurrentCamera then
			camera.CFrame = current.cameraCFrame
			camera.Focus = current.cameraFocus
			camera.FieldOfView = current.fov
			if current.cameraSubject and current.cameraSubject.Parent then
				camera.CameraSubject = current.cameraSubject
			end
			camera.CameraType = current.cameraType
		end
		current.base:Destroy()
		UserInputService.MouseBehavior = current.mouseBehavior
		UserInputService.MouseIconEnabled = current.mouseIconEnabled
		ProximityPromptService.Enabled = current.promptsEnabled
		if current.humanoid.Parent then
			current.humanoid.AutoRotate = current.autoRotate
		end
		if current.controls and current.controlsWereEnabled then
			current.controls:Enable()
		end
		for screen, enabled in current.screens do
			if screen.Parent then
				screen.Enabled = enabled
			end
		end
	end
	setState("Closed")
end

local function runTransition(token: number, callback: () -> ())
	task.spawn(function()
		local ok, message = xpcall(function()
			callback()
			return true
		end, debug.traceback)
		if not ok and revision == token then
			revision += 1
			cleanup()
			warn(`[ClassMenuController] Transition failed: {message}`)
		end
	end)
end

local function tweenCamera(
	current: Session,
	target: CFrame,
	fov: number,
	duration: number,
	isCurrent: () -> boolean
): boolean
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
	local movement = TweenService:Create(current.base, info, { Value = target })
	local lens = TweenService:Create(current.camera, info, { FieldOfView = fov })
	cameraTween = movement
	fovTween = lens
	movement:Play()
	lens:Play()
	local result = movement.Completed:Wait()
	return isCurrent() and result == Enum.PlaybackState.Completed
end

local function viewportRaySlopes(camera: Camera, x: number, y: number): (number, number)
	local direction = camera.CFrame:VectorToObjectSpace(camera:ViewportPointToRay(x, y).Direction)
	return direction.X / -direction.Z, direction.Y / -direction.Z
end

local function cameraFraming(current: Session): (CFrame, number)
	local viewport = current.camera.ViewportSize
	local aspect = viewport.X / math.max(viewport.Y, 1)
	local target = current.marker.CFrame
	local padding = CONFIG.CAMERA_FRAME_PADDING
	local safeBounds: ProjectionBounds? = nil
	if
		ClassMenuCameraFit.ShouldApplyGuiInsets(
			aspect,
			UserInputService.PreferredInput == Enum.PreferredInput.Touch,
			CONFIG.PORTRAIT_FOCUS_ASPECT_RATIO
		)
	then
		local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
		local centerX = viewport.X * 0.5
		local centerY = viewport.Y * 0.5
		local leftSlope = viewportRaySlopes(current.camera, topLeftInset.X, centerY)
		local rightSlope = viewportRaySlopes(current.camera, viewport.X - bottomRightInset.X, centerY)
		local _, topSlope = viewportRaySlopes(current.camera, centerX, topLeftInset.Y)
		local _, bottomSlope = viewportRaySlopes(current.camera, centerX, viewport.Y - bottomRightInset.Y)
		safeBounds = ClassMenuCameraFit.GetSafeProjectionBounds(
			math.tan(math.rad(current.camera.FieldOfView / 2)),
			leftSlope,
			rightSlope,
			topSlope,
			bottomSlope
		)
	end
	local tangent = math.tan(math.rad(CONFIG.CAMERA_FIELD_OF_VIEW / 2))
	local halfSize = current.plane.Size / 2
	-- Every device uses the authored ClassesCam pose. Only the lens fits the panel to its viewport.
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				local corner =
					current.plane.CFrame:PointToWorldSpace(Vector3.new(x * halfSize.X, y * halfSize.Y, z * halfSize.Z))
				local relative = target:PointToObjectSpace(corner)
				if relative.Z < 0 then
					if safeBounds then
						tangent = ClassMenuCameraFit.IncludeProjectedPoint(
							tangent,
							relative.X / -relative.Z,
							relative.Y / -relative.Z,
							safeBounds,
							padding
						)
					else
						tangent = math.max(
							tangent,
							math.abs(relative.Y / relative.Z) * padding,
							math.abs(relative.X / relative.Z) / aspect * padding
						)
					end
				end
			end
		end
	end
	return target,
		math.clamp(math.deg(2 * math.atan(tangent)), CONFIG.CAMERA_FIELD_OF_VIEW, CONFIG.CAMERA_MAX_FIELD_OF_VIEW)
end

local function refreshCameraFraming(current: Session)
	if state ~= "Open" or session ~= current then
		return
	end
	local target, fov = cameraFraming(current)
	current.base.Value = target
	current.camera.FieldOfView = fov
end

local function bindCamera(current: Session)
	local pointerX, pointerY = 0, 0
	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 4, function(dt: number)
		local targetX, targetY = 0, 0
		if state == "Open" and not reducedMotion() and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			local viewport = current.camera.ViewportSize
			local inset = GuiService:GetGuiInset()
			local pointer = UserInputService:GetMouseLocation() - inset
			targetX = math.clamp(pointer.X / math.max(viewport.X, 1) * 2 - 1, -1, 1)
			targetY = math.clamp(pointer.Y / math.max(viewport.Y, 1) * 2 - 1, -1, 1)
		end
		local alpha = 1 - math.exp(-CONFIG.PARALLAX_RESPONSE * dt)
		pointerX += (targetX - pointerX) * alpha
		pointerY += (targetY - pointerY) * alpha
		-- Bounded CFrame math is necessary for responsive parallax; no instance scans or tables per frame.
		current.camera.CFrame = current.base.Value
			* CFrame.new(pointerX * CONFIG.PARALLAX_HORIZONTAL, -pointerY * CONFIG.PARALLAX_VERTICAL, 0)
			* CFrame.Angles(math.rad(pointerY * CONFIG.PARALLAX_PITCH), math.rad(-pointerX * CONFIG.PARALLAX_YAW), 0)
		current.camera.Focus = current.camera.CFrame * CFrame.new(0, 0, -CONFIG.CAMERA_FOCUS_DISTANCE)
	end)
end

local function bindView(gui: SurfaceGui)
	if boundGui == gui then
		return
	end
	if view then
		view:Destroy()
	end
	if reveal then
		reveal:Destroy()
	end
	boundGui = gui
	local newView = ClassMenuView.new(gui, CONFIG, function()
		Controller.Close()
	end, function(classId)
		ClassShopController.RequestAction(classId)
	end)
	view = newView
	local shopSnapshot = ClassShopController.GetSnapshot()
	newView:SetShopSnapshot(shopSnapshot)
	if shopSnapshot.ready then
		newView:SetClass(shopSnapshot.equippedClassId)
	end
	reveal = ClassMenuReveal.new(gui, CONFIG, GameConfig.CRAFTING.UI)
	gui:SetAttribute("ControllerWired", true)
	gui:SetAttribute("ParallaxWired", true)
end

function Controller.GetState(): string
	return state
end

function Controller.SelectClass(id: string): boolean
	local currentView = view
	return state == "Open" and currentView ~= nil and currentView:SetClass(id)
end

function Controller.Close(immediate: boolean?)
	if state == "Closed" then
		return
	end
	if not immediate and (state == "Closing" or state == "Returning") then
		return
	end
	revision += 1
	local token = revision
	local current = session
	cancelTweens()
	if not current then
		cleanup()
		return
	end
	current.light.Enabled = false
	if view then
		view:SetInteractive(false)
	end
	if immediate then
		cleanup()
		return
	end
	setState("Closing")
	local function isCurrent(): boolean
		return revision == token and session == current
	end
	runTransition(token, function()
		local currentReveal = reveal
		if current.gui.Enabled and currentReveal then
			if not currentReveal:Close(isCurrent, reducedMotion()) then
				if isCurrent() then
					Controller.Close(true)
				end
				return
			end
		end
		if not isCurrent() then
			return
		end
		current.gui.Enabled = false
		if currentReveal then
			currentReveal:Restore()
		end
		setState("Returning")
		if tweenCamera(current, current.cameraCFrame, current.fov, CONFIG.CAMERA_EXIT_SECONDS, isCurrent) then
			cleanup()
		end
	end)
end

function Controller.Open(): boolean
	if state ~= "Closed" or PLAYER:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true then
		return false
	end
	local npc = Workspace:FindFirstChild(CONFIG.NPC_NAME)
	local torso = npc and npc:FindFirstChild(CONFIG.PROMPT_PARENT_NAME)
	local prompt = torso and torso:FindFirstChild(CONFIG.PROMPT_NAME)
	local map = Workspace:FindFirstChild(CONFIG.MAP_NAME)
	local cams = map and map:FindFirstChild(CONFIG.CAMERAS_FOLDER_NAME)
	local marker = cams and cams:FindFirstChild(CONFIG.CAMERA_NAME)
	local plane = Workspace:FindFirstChild(CONFIG.DISPLAY_PLANE_NAME)
	local light = plane and plane:FindFirstChild(CONFIG.LIGHT_NAME)
	local playerGui = PLAYER:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild(CONFIG.GUI_NAME)
	local character = PLAYER.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = Workspace.CurrentCamera
	if
		not (
			npc
			and npc:IsA("Model")
			and torso
			and torso:IsA("BasePart")
			and prompt
			and prompt:IsA("ProximityPrompt")
			and marker
			and marker:IsA("BasePart")
			and plane
			and plane:IsA("BasePart")
			and light
			and light:IsA("PointLight")
			and gui
			and gui:IsA("SurfaceGui")
			and playerGui
			and camera
			and humanoid
			and humanoid.Health > 0
			and root
			and root:IsA("BasePart")
		)
	then
		warn("[ClassMenuController] Class scene or player is not ready")
		return false
	end
	local previewPosition = npc:GetAttribute(CONFIG.PREVIEW_POSITION_ATTRIBUTE)
	if typeof(previewPosition) ~= "Vector3" then
		warn(`[ClassMenuController] {CONFIG.NPC_NAME}.{CONFIG.PREVIEW_POSITION_ATTRIBUTE} must be a Vector3`)
		return false
	end
	if
		not prompt.Enabled
		or (root.Position - torso.Position).Magnitude
			> prompt.MaxActivationDistance + CONFIG.PROMPT_DISTANCE_TOLERANCE
	then
		return false
	end
	bindView(gui)
	local controls: any = nil
	local playerScripts = PLAYER:FindFirstChild("PlayerScripts")
	local playerModule = playerScripts and playerScripts:FindFirstChild("PlayerModule")
	if playerModule and playerModule:IsA("ModuleScript") then
		-- PlayerModule is supplied at runtime by Roblox, outside the Rojo source map.
		controls = (require :: any)(playerModule):GetControls()
	end
	local base = Instance.new("CFrameValue")
	base.Value = camera.CFrame
	local current: Session = {
		npc = npc,
		pivot = npc:GetPivot(),
		scale = npc:GetScale(),
		marker = marker,
		plane = plane,
		light = light,
		lightEnabled = light.Enabled,
		gui = gui,
		camera = camera,
		cameraType = camera.CameraType,
		cameraSubject = camera.CameraSubject,
		cameraCFrame = camera.CFrame,
		cameraFocus = camera.Focus,
		fov = camera.FieldOfView,
		base = base,
		mouseBehavior = UserInputService.MouseBehavior,
		mouseIconEnabled = UserInputService.MouseIconEnabled,
		promptsEnabled = ProximityPromptService.Enabled,
		humanoid = humanoid,
		autoRotate = humanoid.AutoRotate,
		controls = controls,
		controlsWereEnabled = controls ~= nil and controls.controlsEnabled ~= false,
		connections = {},
		screens = {},
	}
	session = current
	revision += 1
	local token = revision
	local function isCurrent(): boolean
		return revision == token and session == current
	end
	setState("Entering")
	local ok, message = xpcall(function()
		gui.Enabled = false
		gui.Adornee = plane
		light.Enabled = false
		-- Move the whole rig on this client before creating/playing any camera tween.
		npc:ScaleTo(current.scale * CONFIG.PREVIEW_SCALE_MULTIPLIER)
		npc:PivotTo(CFrame.new(previewPosition) * current.pivot.Rotation)
		ProximityPromptService.Enabled = false
		humanoid.AutoRotate = false
		if controls then
			controls:Disable()
		end
		ContextActionService:BindActionAtPriority(
			MOVEMENT_ACTION,
			function()
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.PlayerActions.CharacterForward,
			Enum.PlayerActions.CharacterBackward,
			Enum.PlayerActions.CharacterLeft,
			Enum.PlayerActions.CharacterRight,
			Enum.PlayerActions.CharacterJump
		)
		ContextActionService:BindActionAtPriority(EXIT_ACTION, function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				Controller.Close()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, CONFIG.EXIT_KEY, CONFIG.EXIT_GAMEPAD_KEY)
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		for _, child in playerGui:GetChildren() do
			if
				child:IsA("ScreenGui")
				and (
					child.Name == GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME
					or child.Name == "LobbyPlayerListUI"
					or child.Name == "TouchGui"
				)
			then
				current.screens[child] = child.Enabled
				child.Enabled = false
			end
		end
		camera.CameraType = Enum.CameraType.Scriptable
		bindCamera(current)
		for _, instance in { npc, marker, plane, gui } do
			table.insert(
				current.connections,
				instance.AncestryChanged:Connect(function()
					if not instance:IsDescendantOf(game) then
						Controller.Close(true)
					end
				end)
			)
		end
		table.insert(
			current.connections,
			humanoid.Died:Connect(function()
				Controller.Close(true)
			end)
		)
		table.insert(
			current.connections,
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
				refreshCameraFraming(current)
			end)
		)
	end, debug.traceback)
	if not ok then
		revision += 1
		cleanup()
		warn(`[ClassMenuController] Could not open: {message}`)
		return false
	end
	runTransition(token, function()
		local target, fov = cameraFraming(current)
		if not tweenCamera(current, target, fov, CONFIG.CAMERA_ENTER_SECONDS, isCurrent) then
			return
		end
		local currentReveal = reveal
		if not currentReveal then
			Controller.Close(true)
			return
		end
		setState("Opening")
		gui.Enabled = true
		if not currentReveal:Open(isCurrent, reducedMotion()) or not isCurrent() then
			if isCurrent() then
				Controller.Close(true)
			end
			return
		end
		local settledTarget, settledFov = cameraFraming(current)
		current.base.Value = settledTarget
		camera.FieldOfView = settledFov
		light.Enabled = true
		setState("Open")
		if view then
			view:SetInteractive(true)
		end
	end)
	return true
end

function Controller.Init()
	if initialized then
		return
	end
	initialized = true
	ClassShopController.OnChanged(function(snapshot)
		if view then
			view:SetShopSnapshot(snapshot)
		end
	end)
	setState("Closed")
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local npc = Workspace:FindFirstChild(CONFIG.NPC_NAME)
		local torso = npc and npc:FindFirstChild(CONFIG.PROMPT_PARENT_NAME)
		if player == PLAYER and torso and prompt == torso:FindFirstChild(CONFIG.PROMPT_NAME) then
			Controller.Open()
		end
	end)
	PLAYER.CharacterRemoving:Connect(function()
		Controller.Close(true)
	end)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		Controller.Close(true)
	end)
	PLAYER:GetAttributeChangedSignal(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME):Connect(function()
		if PLAYER:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true then
			Controller.Close(true)
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		updateTouchExit()
		local current = session
		if current then
			refreshCameraFraming(current)
		end
	end)
end

function Controller.Start()
	local playerGui = PLAYER:WaitForChild("PlayerGui")
	local overlay = Instance.new("ScreenGui")
	overlay.Name = "ClassMenuTouchExit"
	overlay.ResetOnSpawn = false
	overlay.DisplayOrder = CONFIG.UI.TOUCH_EXIT_DISPLAY_ORDER
	overlay.Enabled = false
	local button = Instance.new("TextButton")
	button.Name = "CloseButton"
	button.AnchorPoint = Vector2.one
	button.Position = CONFIG.UI.TOUCH_EXIT_POSITION
	button.Size = UDim2.fromOffset(CONFIG.UI.TOUCH_EXIT_SIZE.X, CONFIG.UI.TOUCH_EXIT_SIZE.Y)
	button.BackgroundColor3 = CONFIG.UI.TOUCH_EXIT_BACKGROUND
	button.BorderColor3 = CONFIG.UI.TOUCH_EXIT_COLOR
	button.BorderSizePixel = CONFIG.UI.TOUCH_EXIT_BORDER
	button.Font = Enum.Font.RobotoMono
	button.Text = "CLOSE"
	button.TextSize = CONFIG.UI.TOUCH_EXIT_TEXT_SIZE
	button.TextColor3 = CONFIG.UI.TOUCH_EXIT_COLOR
	button.Activated:Connect(function()
		Controller.Close()
	end)
	button.Parent = overlay
	overlay.Parent = playerGui
	touchExit = overlay
	updateTouchExit()
end

return Controller
