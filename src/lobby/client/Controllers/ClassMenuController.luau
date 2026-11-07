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
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local ClassMenuView = require(script.Parent.Parent.UI.ClassMenuView)
local ClassMenuReveal = require(script.Parent.Parent.UI.ClassMenuReveal)
local ClassShopController = require(script.Parent.ClassShopController)
local ShopLink = require(script.Parent.Parent.Modules.ShopLink)
local CONFIG = GameConfig.LOBBY_CLASSES
local PLAYER = Players.LocalPlayer
local RENDER_NAME = "LobbyClassMenuCamera"
local MOVEMENT_ACTION = "LobbyClassMenuMovement"
local EXIT_ACTION = "LobbyClassMenuExit"

type Session = {
	marker: BasePart?,
	npc: Model,
	previewTarget: Vector3,
	previewDirection: Vector3,
	previewHalfSize: Vector3,
	visibilityDistance: number,
	visibilityParams: RaycastParams,
	visibilityOverlapParams: OverlapParams,
	visibilityExcluded: { Instance },
	interactive: boolean,
	cameraSettled: boolean,
	gui: ScreenGui,
	camera: Camera,
	cameraType: Enum.CameraType,
	cameraSubject: (BasePart | Humanoid)?,
	cameraCFrame: CFrame,
	cameraFocus: CFrame,
	fov: number,
	base: CFrameValue,
	zoomDistance: number,
	zoomTargetDistance: number,
	mouseBehavior: Enum.MouseBehavior,
	mouseIconEnabled: boolean,
	promptsEnabled: boolean,
	humanoid: Humanoid,
	autoRotate: boolean,
	controls: any,
	controlsWereEnabled: boolean,
	connections: { RBXScriptConnection },
	screens: { [ScreenGui]: boolean },
	hiddenParts: { [BasePart | Decal]: number },
	hiddenBillboards: { [BillboardGui]: boolean },
}

local Controller = { Priority = 90 }
local state = "Closed"
local revision = 0
local initialized = false
local session: Session? = nil
local view: ClassMenuView.View? = nil
local reveal: ClassMenuReveal.Reveal? = nil
local boundGui: ScreenGui? = nil
local cameraTween: Tween? = nil
local fovTween: Tween? = nil

local function reducedMotion(): boolean
	return PLAYER:GetAttribute("ReducedHudMotion") == true
end

local function setState(nextState: string)
	state = nextState
	PLAYER:SetAttribute(CONFIG.STATE_ATTRIBUTE, nextState)
	PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE, nextState ~= "Closed")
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

function Controller.GetRestoredMouseState(
	mouseBehavior: Enum.MouseBehavior,
	mouseIconEnabled: boolean
): (Enum.MouseBehavior, boolean)
	-- Camera dragging is transient; only first-person/center lock survives the menu.
	if mouseBehavior == Enum.MouseBehavior.LockCenter then
		return mouseBehavior, mouseIconEnabled
	end
	return Enum.MouseBehavior.Default, true
end

function Controller.GetPreviewDirection(facing: Vector3?, fallback: Vector3, elevation: number, yaw: number): Vector3
	local source = facing or fallback
	local flat = Vector3.new(source.X, 0, source.Z)
	if flat.Magnitude < 0.0001 then
		flat = Vector3.new(fallback.X, 0, fallback.Z)
	end
	if flat.Magnitude < 0.0001 then
		flat = -Vector3.zAxis
	end
	local turned = CFrame.Angles(0, math.rad(yaw), 0):VectorToWorldSpace(flat.Unit)
	local radians = math.rad(elevation)
	return turned * math.cos(radians) + Vector3.yAxis * math.sin(radians)
end

function Controller.GetPreviewTarget(bounds: CFrame, size: Vector3, ratio: number): Vector3
	return bounds:PointToWorldSpace(Vector3.new(0, size.Y * (ratio - 0.5), 0))
end

function Controller.IsVisibleCameraBlocker(transparency: number): boolean
	return transparency < CONFIG.CAMERA_VISIBILITY_TRANSPARENCY_THRESHOLD
end

function Controller.AppendTransparentCameraParts(excluded: { Instance }, candidates: { BasePart }): ()
	for _, part in candidates do
		if not Controller.IsVisibleCameraBlocker(part.Transparency) then
			table.insert(excluded, part)
		end
	end
end

function Controller.GetVisibleCameraDistance(
	distance: number,
	hitDistance: number?,
	padding: number,
	minimum: number
): number
	return if hitDistance then math.min(distance, math.max(minimum, hitDistance - padding)) else distance
end

-- The front camera sits behind the player, so hide the local character (and the
-- best-day tag on its root) for this client only while the shop is open.
local function hideLocalCharacter(current: Session): ()
	local character = PLAYER.Character
	if character == nil then
		return
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			current.hiddenParts[descendant] = descendant.LocalTransparencyModifier
			descendant.LocalTransparencyModifier = 1
		elseif descendant:IsA("BillboardGui") then
			current.hiddenBillboards[descendant] = descendant.Enabled
			descendant.Enabled = false
		end
	end
end

local function restoreLocalCharacter(current: Session): ()
	for part, modifier in current.hiddenParts do
		if part.Parent then
			part.LocalTransparencyModifier = modifier
		end
	end
	for billboard, enabled in current.hiddenBillboards do
		if billboard.Parent then
			billboard.Enabled = enabled
		end
	end
	table.clear(current.hiddenParts)
	table.clear(current.hiddenBillboards)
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
		local mouseBehavior, mouseIconEnabled =
			Controller.GetRestoredMouseState(current.mouseBehavior, current.mouseIconEnabled)
		UserInputService.MouseBehavior = mouseBehavior
		UserInputService.MouseIconEnabled = mouseIconEnabled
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
		restoreLocalCharacter(current)
	end
	ClassShopController.SetMenuOpen(false)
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
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	isCurrent: () -> boolean
): boolean
	local info = TweenInfo.new(duration, easingStyle, easingDirection)
	local movement = TweenService:Create(current.base, info, { Value = target })
	local lens = TweenService:Create(current.camera, info, { FieldOfView = fov })
	cameraTween = movement
	fovTween = lens
	movement:Play()
	lens:Play()
	local result = movement.Completed:Wait()
	return isCurrent() and result == Enum.PlaybackState.Completed
end

local function fitCameraDistance(current: Session): number
	local viewport = current.camera.ViewportSize
	local aspect = if viewport.Y > 0 then viewport.X / viewport.Y else 1
	local safeSize = CONFIG.UI.PREVIEW_MAX - CONFIG.UI.PREVIEW_MIN
	local tangent = math.tan(math.rad(CONFIG.CAMERA_FIELD_OF_VIEW) * 0.5)
	local half = current.previewHalfSize
	-- Frame the upper body; the counter in front of the NPC hides its legs anyway.
	local halfHeight = half.Y * CONFIG.CAMERA_FRAME_HEIGHT_FRACTION
	return half.Z
		+ math.max(halfHeight / (tangent * safeSize.Y), half.X / (tangent * aspect * safeSize.X))
			* CONFIG.CAMERA_FIT_PADDING
end

local function refreshVisibility(current: Session): ()
	local distance = fitCameraDistance(current) + CONFIG.CAMERA_ZOOM_MAX_DISTANCE - CONFIG.CAMERA_ZOOM_MIN_DISTANCE
	local excluded = current.visibilityExcluded
	table.clear(excluded)
	table.insert(excluded, current.npc)
	if PLAYER.Character then
		table.insert(excluded, PLAYER.Character :: Model)
	end
	-- Broadphase every part intersecting the ray corridor, so any number of invisible barriers
	-- can be filtered before one raycast. Queries and their result allocation stay outside render.
	current.visibilityOverlapParams.FilterDescendantsInstances = excluded
	local corridor =
		CFrame.lookAt(current.previewTarget + current.previewDirection * distance * 0.5, current.previewTarget)
	local candidates = Workspace:GetPartBoundsInBox(
		corridor,
		Vector3.new(CONFIG.CAMERA_VISIBILITY_QUERY_WIDTH, CONFIG.CAMERA_VISIBILITY_QUERY_WIDTH, distance),
		current.visibilityOverlapParams
	)
	Controller.AppendTransparentCameraParts(excluded, candidates)
	current.visibilityParams.FilterDescendantsInstances = excluded
	local hit = Workspace:Raycast(current.previewTarget, current.previewDirection * distance, current.visibilityParams)
	current.visibilityDistance = Controller.GetVisibleCameraDistance(
		distance,
		if hit then hit.Distance else nil,
		CONFIG.CAMERA_VISIBILITY_PADDING,
		CONFIG.CAMERA_VISIBILITY_MIN_DISTANCE
	)
end

local function cameraFraming(current: Session): (CFrame, number)
	-- Cached bounds and visibility keep per-frame framing to bounded math.
	local distance = math.min(
		fitCameraDistance(current) + current.zoomDistance - CONFIG.CAMERA_ZOOM_MIN_DISTANCE,
		current.visibilityDistance
	)
	local position = current.previewTarget + current.previewDirection * distance
	return CFrame.lookAt(position, current.previewTarget, Vector3.yAxis), CONFIG.CAMERA_FIELD_OF_VIEW
end

local function refreshCameraFraming(current: Session)
	if session ~= current then
		return
	end
	refreshVisibility(current)
	if not current.cameraSettled then
		return
	end
	local target, fov = cameraFraming(current)
	current.base.Value = target
	current.camera.FieldOfView = fov
end

local function bindZoom(current: Session)
	local pinchStartDistance: number? = nil
	local pinchStartScale = 1
	local function canZoom(): boolean
		return session == current
			and state == "Open"
			and not GuiService.MenuIsOpen
			and view ~= nil
			and not view:IsOddsOpen()
	end
	local function setDistance(distance: number)
		if distance ~= distance or math.abs(distance) == math.huge then
			return
		end
		current.zoomTargetDistance =
			math.clamp(distance, CONFIG.CAMERA_ZOOM_MIN_DISTANCE, CONFIG.CAMERA_ZOOM_MAX_DISTANCE)
	end
	table.insert(
		current.connections,
		UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
			if
				not processed
				and canZoom()
				and input.UserInputType == Enum.UserInputType.MouseWheel
				and view
				and view:IsPreviewPoint(UserInputService:GetMouseLocation())
			then
				setDistance(current.zoomTargetDistance - input.Position.Z * CONFIG.CAMERA_ZOOM_WHEEL_STEP)
			end
		end)
	)
	table.insert(
		current.connections,
		UserInputService.TouchPinch:Connect(
			function(points: { Vector2 }, scale: number, _, inputState: Enum.UserInputState, processed: boolean)
				if
					processed
					or not canZoom()
					or inputState == Enum.UserInputState.End
					or inputState == Enum.UserInputState.Cancel
				then
					pinchStartDistance = nil
					return
				end
				if scale ~= scale or scale <= 0 or scale == math.huge then
					return
				end
				-- Every finger must belong to the exposed preview throughout the gesture.
				if not view or #points < 2 then
					pinchStartDistance = nil
					return
				end
				for _, point in points do
					if not view:IsPreviewPoint(point) then
						pinchStartDistance = nil
						return
					end
				end
				if inputState == Enum.UserInputState.Begin then
					pinchStartDistance = current.zoomDistance
					pinchStartScale = scale
				elseif inputState == Enum.UserInputState.Change and pinchStartDistance then
					setDistance(pinchStartDistance * pinchStartScale / scale)
				end
			end
		)
	)
	table.insert(
		current.connections,
		UserInputService.WindowFocusReleased:Connect(function()
			pinchStartDistance = nil
		end)
	)
end

local function bindCamera(current: Session)
	local pointerX, pointerY = 0, 0
	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 4, function(dt: number)
		-- Keep the cursor free after camera/input updates, including while Equip changes button state.
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		if not UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = true
		end
		local targetX, targetY = 0, 0
		if state == "Open" and not reducedMotion() and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			local viewport = current.camera.ViewportSize
			local inset = GuiService:GetGuiInset()
			local pointer = UserInputService:GetMouseLocation() - inset
			targetX = math.clamp(pointer.X / math.max(viewport.X, 1) * 2 - 1, -1, 1)
			targetY = math.clamp(pointer.Y / math.max(viewport.Y, 1) * 2 - 1, -1, 1)
		end
		local alpha = 1 - math.exp(-CONFIG.PARALLAX_RESPONSE * dt)
		pointerX = if reducedMotion() then 0 else pointerX + (targetX - pointerX) * alpha
		pointerY = if reducedMotion() then 0 else pointerY + (targetY - pointerY) * alpha
		if current.cameraSettled and state ~= "Closing" and state ~= "Returning" then
			local zoomAlpha = if reducedMotion() then 1 else 1 - math.exp(-CONFIG.CAMERA_ZOOM_RESPONSE * dt)
			current.zoomDistance += (current.zoomTargetDistance - current.zoomDistance) * zoomAlpha
			current.base.Value = cameraFraming(current)
		end
		-- Bounded CFrame math is necessary for responsive parallax; no instance scans or tables per frame.
		current.camera.CFrame = current.base.Value
			* CFrame.new(pointerX * CONFIG.PARALLAX_HORIZONTAL, -pointerY * CONFIG.PARALLAX_VERTICAL, 0)
			* CFrame.Angles(math.rad(pointerY * CONFIG.PARALLAX_PITCH), math.rad(-pointerX * CONFIG.PARALLAX_YAW), 0)
		current.camera.Focus = current.camera.CFrame * CFrame.new(0, 0, -CONFIG.CAMERA_FOCUS_DISTANCE)
	end)
end

local function bindView(gui: ScreenGui)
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
	end, function(lucky)
		ClassShopController.RequestReroll(lucky)
	end, function(tab: string): boolean
		if not ShopLink.IsAvailable() then
			return false
		end
		-- The shop opens once this menu has finished closing (ShopLink).
		Controller.Close()
		return ShopLink.Open(tab)
	end)
	view = newView
	local shopSnapshot = ClassShopController.GetSnapshot()
	newView:SetShopSnapshot(shopSnapshot)
	reveal = newView:GetReveal()
	gui:SetAttribute("ControllerWired", true)
	gui:SetAttribute("ParallaxWired", true)
end

function Controller.GetState(): string
	return state
end

function Controller.SelectClass(id: string): boolean
	local currentView = view
	return session ~= nil and session.interactive and currentView ~= nil and currentView:SetClass(id)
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
	if view then
		view:SetInteractive(false)
	end
	current.interactive = false
	current.cameraSettled = false
	if immediate then
		cleanup()
		return
	end
	setState("Closing")
	SoundCues.play("ui_close")
	local function isCurrent(): boolean
		return revision == token and session == current
	end
	runTransition(token, function()
		local currentReveal = reveal
		if current.gui.Enabled and currentReveal then
			currentReveal:Close(isCurrent, reducedMotion())
		end
		if not isCurrent() then
			return
		end
		current.gui.Enabled = false
		setState("Returning")
		if reducedMotion() then
			cleanup()
		elseif
			tweenCamera(
				current,
				current.cameraCFrame,
				current.fov,
				CONFIG.CAMERA_EXIT_SECONDS,
				CONFIG.CAMERA_EXIT_EASING_STYLE,
				CONFIG.CAMERA_EXIT_EASING_DIRECTION,
				isCurrent
			)
		then
			cleanup()
		end
	end)
end

function Controller.Open(): boolean
	if state == "Closing" or state == "Returning" then
		Controller.Close(true)
	end
	if state ~= "Closed" or PLAYER:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true then
		return false
	end
	local npc = Workspace:FindFirstChild(CONFIG.NPC_NAME)
	local torso = npc and npc:FindFirstChild(CONFIG.PROMPT_PARENT_NAME)
	local prompt = torso and torso:FindFirstChild(CONFIG.PROMPT_NAME)
	local map = Workspace:FindFirstChild(CONFIG.MAP_NAME)
	local cams = map and map:FindFirstChild(CONFIG.CAMERAS_FOLDER_NAME)
	local marker = cams and cams:FindFirstChild(CONFIG.CAMERA_NAME)
	local npcRoot = npc and npc:FindFirstChild("HumanoidRootPart")
	local validMarker = if marker and marker:IsA("BasePart") then marker else nil
	local validNpcRoot = if npcRoot and npcRoot:IsA("BasePart") then npcRoot else nil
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
			and (validNpcRoot or validMarker)
			and gui
			and gui:IsA("ScreenGui")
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
	local zoomDistance = math.clamp(
		if validMarker then (validMarker.Position - torso.Position).Magnitude else CONFIG.CAMERA_ZOOM_MIN_DISTANCE,
		CONFIG.CAMERA_ZOOM_MIN_DISTANCE,
		CONFIG.CAMERA_ZOOM_MAX_DISTANCE
	)
	local bounds, size = npc:GetBoundingBox()
	local target = Controller.GetPreviewTarget(bounds, size, CONFIG.CAMERA_TARGET_HEIGHT_RATIO)
	local direction = Controller.GetPreviewDirection(
		if validNpcRoot then validNpcRoot.CFrame.LookVector else nil,
		if validMarker then validMarker.Position - target else -Vector3.zAxis,
		CONFIG.CAMERA_ELEVATION_DEGREES,
		CONFIG.CAMERA_YAW_DEGREES
	)
	local basis = CFrame.lookAt(Vector3.zero, -direction, Vector3.yAxis)
	local half = size * 0.5
	local function extent(axis: Vector3): number
		return math.abs(axis:Dot(bounds.RightVector)) * half.X
			+ math.abs(axis:Dot(bounds.UpVector)) * half.Y
			+ math.abs(axis:Dot(bounds.LookVector)) * half.Z
	end
	local targetOffset = bounds.Position - target
	local previewHalfSize = Vector3.new(
		extent(basis.RightVector) + math.abs(targetOffset:Dot(basis.RightVector)),
		extent(basis.UpVector) + math.abs(targetOffset:Dot(basis.UpVector)),
		extent(basis.LookVector) + math.abs(targetOffset:Dot(basis.LookVector))
	)
	local visibilityParams = RaycastParams.new()
	visibilityParams.FilterType = Enum.RaycastFilterType.Exclude
	local visibilityOverlapParams = OverlapParams.new()
	visibilityOverlapParams.FilterType = Enum.RaycastFilterType.Exclude
	local current: Session = {
		marker = validMarker,
		npc = npc,
		previewTarget = target,
		previewDirection = direction,
		previewHalfSize = previewHalfSize,
		visibilityDistance = math.huge,
		visibilityParams = visibilityParams,
		visibilityOverlapParams = visibilityOverlapParams,
		visibilityExcluded = {},
		interactive = false,
		cameraSettled = false,
		gui = gui,
		camera = camera,
		cameraType = camera.CameraType,
		cameraSubject = camera.CameraSubject,
		cameraCFrame = camera.CFrame,
		cameraFocus = camera.Focus,
		fov = camera.FieldOfView,
		base = base,
		zoomDistance = zoomDistance,
		zoomTargetDistance = zoomDistance,
		mouseBehavior = UserInputService.MouseBehavior,
		mouseIconEnabled = UserInputService.MouseIconEnabled,
		promptsEnabled = ProximityPromptService.Enabled,
		humanoid = humanoid,
		autoRotate = humanoid.AutoRotate,
		controls = controls,
		controlsWereEnabled = controls ~= nil and controls.controlsEnabled ~= false,
		connections = {},
		screens = {},
		hiddenParts = {},
		hiddenBillboards = {},
	}
	session = current
	revision += 1
	local token = revision
	local cameraReady: (() -> ())? = nil
	local function isCurrent(): boolean
		return revision == token and session == current
	end
	setState("Entering")
	local ok, message = xpcall(function()
		gui.Enabled = false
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
				and (child.Name == GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME or child.Name == "TouchGui")
			then
				current.screens[child] = child.Enabled
				child.Enabled = false
			end
		end
		hideLocalCharacter(current)
		camera.CameraType = Enum.CameraType.Scriptable
		refreshVisibility(current)
		bindCamera(current)
		bindZoom(current)
		local watchedInstances: { Instance } = { npc, gui }
		if validMarker then
			table.insert(watchedInstances, validMarker)
		end
		for _, instance in watchedInstances do
			table.insert(
				current.connections,
				instance.AncestryChanged:Connect(function()
					if session == current and not instance:IsDescendantOf(game) then
						Controller.Close(true)
					end
				end)
			)
		end
		table.insert(
			current.connections,
			humanoid.Died:Connect(function()
				if session == current then
					Controller.Close(true)
				end
			end)
		)
		table.insert(
			current.connections,
			PLAYER:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
				if session ~= current or not reducedMotion() then
					return
				end
				if state == "Closing" or state == "Returning" then
					Controller.Close(true)
					return
				end
				if cameraTween then
					cameraTween:Cancel()
					cameraTween = nil
				end
				if fovTween then
					fovTween:Cancel()
					fovTween = nil
				end
				current.cameraSettled = true
				refreshCameraFraming(current)
				if cameraReady then
					cameraReady()
				end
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
	ClassShopController.SetMenuOpen(true)
	runTransition(token, function()
		while isCurrent() do
			task.wait(CONFIG.CAMERA_VISIBILITY_REFRESH_SECONDS)
			if isCurrent() and state ~= "Closing" and state ~= "Returning" then
				refreshVisibility(current)
			end
		end
	end)
	runTransition(token, function()
		local currentReveal = reveal
		if not currentReveal then
			Controller.Close(true)
			return
		end
		local target, fov = cameraFraming(current)
		local revealComplete = false
		local function onCardsVisible(): ()
			if isCurrent() and view then
				current.interactive = true
				view:SetInteractive(true)
			end
		end
		local function finishOpening(): ()
			if not isCurrent() or not current.cameraSettled or not revealComplete then
				return
			end
			current.base.Value = cameraFraming(current)
			camera.FieldOfView = CONFIG.CAMERA_FIELD_OF_VIEW
			setState("Open")
			onCardsVisible()
		end
		cameraReady = finishOpening
		if reducedMotion() then
			-- Existing panels supply the permitted short fade; the scene camera cuts without movement.
			current.base.Value = target
			camera.FieldOfView = fov
			current.cameraSettled = true
		else
			runTransition(token, function()
				if
					tweenCamera(
						current,
						target,
						fov,
						CONFIG.CAMERA_ENTER_SECONDS,
						CONFIG.CAMERA_ENTER_EASING_STYLE,
						CONFIG.CAMERA_ENTER_EASING_DIRECTION,
						isCurrent
					)
				then
					current.cameraSettled = true
					finishOpening()
				end
			end)
		end
		setState("Opening")
		SoundCues.play("ui_open")
		gui.Enabled = true
		currentReveal:Open(isCurrent, reducedMotion(), onCardsVisible)
		revealComplete = true
		finishOpening()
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
	UserInputService.WindowFocusReleased:Connect(function()
		Controller.Close(true)
	end)
	PLAYER.CharacterRemoving:Connect(function()
		Controller.Close(true)
	end)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local current = session
		-- Deferred notifications for a restored camera must not close a new session using it.
		if current and current.camera ~= Workspace.CurrentCamera then
			Controller.Close(true)
		end
	end)
	PLAYER:GetAttributeChangedSignal(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME):Connect(function()
		if PLAYER:GetAttribute(GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME) == true then
			Controller.Close(true)
		end
	end)
end

return Controller
