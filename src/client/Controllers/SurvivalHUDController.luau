--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local CampHudRules = require(ReplicatedStorage.Shared.Modules.CampHudRules)
local DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local LunarHUDPresentation = require(script.Parent.Parent.UI.LunarHUDPresentation)
local HologramReveal = require(script.Parent.Parent.UI.HologramReveal)
local OpeningHudReveal = require(script.Parent.Parent.UI.OpeningHudReveal)
local OPENING_UI = GameConfig.ONBOARDING_PRESENTATION

local localPlayer = Players.LocalPlayer

local SurvivalHUDController = {
	Priority = 70,
}

type GeneratorView = {
	panel: Frame,
	levelValue: TextLabel,
	upgradeFill: Frame,
	upgradePercentValue: TextLabel,
	upgradeFillColor: Color3,
	shieldStatus: TextLabel,
	shieldPip: Frame,
	fuelLabel: TextLabel,
}

type DayTransitionDecoration = {
	instance: Frame | ImageLabel,
	baseTransparency: number,
}

local dayPanel: Frame
local dayValue: TextLabel
local generatorViews: { GeneratorView } = {}
local generatorSurface: SurfaceGui? = nil
local generatorSurfaceAnchor: BasePart? = nil
local resultOverlay: Frame
local resultLabel: TextLabel
local dayTransition: Frame
local dayTransitionKicker: TextLabel
local dayTransitionValue: TextLabel
local dayTransitionValueScale: UIScale
local dayTransitionPhase: TextLabel
local dayTransitionScale: UIScale
local dayTransitionStroke: UIStroke? = nil
local dayTransitionDecorations: { DayTransitionDecoration } = {}
local dayTransitionBackgroundTransparency = 0
local dayTransitionStrokeTransparency = 0
local dayTransitionDesktopScale = 1
local pendingDayTransitionDesktopScale: number? = nil
local dayTransitionValueColor = Color3.new(1, 1, 1)
local generatorMarker: BasePart
local gameHUD: ScreenGui
local viewportConnection: RBXScriptConnection? = nil
local generatorSurfaceOrbitConnection: RBXScriptConnection? = nil
local dayTransitionTweens: { Tween } = {}
local dayTransitionPrimaryTween: Tween? = nil
local dayTransitionGeneration = 0
local dayTransitionRunning = false
local dayTransitionFadingOut = false
local dayTransitionDisplayedDay = 1
local dayTransitionTargetDay = 1
local dayTransitionStartDay = 1
local lastRenderedDay: number? = nil
local dayPanelRevealed = false
local pendingDayTransitionStart: number? = nil
local pendingDayTransitionTarget: number? = nil
local openingDayOneRevision = 0
local openingDayOneRunningRevision = 0
local dayPanelFade: OpeningHudReveal.Fade
local dayPanelRevealTween: Tween? = nil
local dayPanelRevealValue = Instance.new("NumberValue")
local dayPanelRevealPosition = UDim2.new()
local updateOpeningPresentation: () -> ()

local function applyDayPanelReveal(alpha: number)
	dayPanelFade.SetAlpha(alpha)
	dayPanel.Position = dayPanelRevealPosition + UDim2.fromOffset(0, -(1 - alpha) * OPENING_UI.DAY_COUNTER_SLIDE_PIXELS)
end

local function updateLayout()
	local currentCamera = workspace.CurrentCamera
	local viewportSize = if currentCamera ~= nil then currentCamera.ViewportSize else Vector2.new(1280, 720)
	VisualSystem.UpdateLayout(gameHUD, viewportSize, UserInputService.TouchEnabled)
	dayPanelRevealPosition = dayPanel.Position
	if dayPanelRevealed then
		applyDayPanelReveal(dayPanelRevealValue.Value)
	end
	local mobile = UserInputService.TouchEnabled or ResponsiveUIRules.IsCompactViewport(viewportSize)
	local nextDesktopScale = if mobile then 1 else ResponsiveUIRules.GetDesktopContentScale(viewportSize)
	local style = GameConfig.HUD.LUNAR_STYLE
	local transitionSize = if mobile then style.DAY_TRANSITION_TOUCH_SIZE_PIXELS else style.DAY_TRANSITION_SIZE_PIXELS
	local fit = math.min(
		1,
		viewportSize.X
			* (if mobile then style.DAY_TRANSITION_TOUCH_MAX_WIDTH_SCALE else style.DAY_TRANSITION_MAX_WIDTH_SCALE)
			/ (transitionSize.X * nextDesktopScale)
	)
	dayTransition.Size = UDim2.fromOffset(transitionSize.X * fit, transitionSize.Y * fit)
	if dayTransitionRunning then
		pendingDayTransitionDesktopScale = if nextDesktopScale ~= dayTransitionDesktopScale
			then nextDesktopScale
			else nil
	elseif nextDesktopScale ~= dayTransitionDesktopScale then
		dayTransitionScale.Scale *= nextDesktopScale / dayTransitionDesktopScale
		dayTransitionDesktopScale = nextDesktopScale
		pendingDayTransitionDesktopScale = nil
	end
end

local function bindCurrentCamera()
	local previousViewportConnection = viewportConnection
	if previousViewportConnection ~= nil then
		previousViewportConnection:Disconnect()
		viewportConnection = nil
	end

	local currentCamera = workspace.CurrentCamera
	if currentCamera ~= nil then
		viewportConnection = currentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
	end

	updateLayout()
end

local function applyFullscreenInsets(screenGui: ScreenGui)
	-- Visual HUD roots own the full device canvas. Interactive controls still keep
	-- explicit internal margins so full bleed does not make them unreachable.
	screenGui.ScreenInsets = Enum.ScreenInsets.None
	screenGui.IgnoreGuiInset = true
	screenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	screenGui.ClipToDeviceSafeArea = false
end

local function expectFrame(parent: Instance, name: string): Frame
	local child = parent:WaitForChild(name)
	if not child:IsA("Frame") then
		error(`[SurvivalHUDController] Expected {child:GetFullName()} to be a Frame, got {child.ClassName}`, 2)
	end
	return child
end

local function expectTextLabel(parent: Instance, name: string): TextLabel
	local child = parent:WaitForChild(name)
	if not child:IsA("TextLabel") then
		error(`[SurvivalHUDController] Expected {child:GetFullName()} to be a TextLabel, got {child.ClassName}`, 2)
	end
	return child
end

local function bindGeneratorView(panel: Frame): GeneratorView
	local upgradeTrack = expectFrame(panel, "UpgradeTrack")
	local upgradeFill = expectFrame(upgradeTrack, "UpgradeFill")
	return {
		panel = panel,
		levelValue = expectTextLabel(panel, "LevelValue"),
		upgradeFill = upgradeFill,
		upgradePercentValue = expectTextLabel(panel, "UpgradePercentValue"),
		upgradeFillColor = upgradeFill.BackgroundColor3,
		shieldStatus = expectTextLabel(panel, "ShieldStatus"),
		shieldPip = expectFrame(panel, "ShieldStatusPip"),
		fuelLabel = expectTextLabel(panel, "FuelLabel"),
	}
end

local function isFinitePositiveNumber(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

local function shouldShowGeneratorUI(): boolean
	local construction = GameConfig.RUN_OPENING.CONSTRUCTION
	return CampHudRules.ShouldShowGeneratorUI(
		workspace:GetAttribute(construction.GENERATOR_READY_ATTRIBUTE),
		workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME),
		localPlayer:GetAttribute(construction.CAMERA.LOCAL_ACTIVE_ATTRIBUTE)
	)
end

local function createGeneratorSurface(playerGui: PlayerGui, gameMap: Instance, sourcePanel: Frame)
	local config = GameConfig.HUD.GENERATOR_BILLBOARD
	if not config.ENABLED then
		local function refreshPanel()
			sourcePanel.Visible = shouldShowGeneratorUI()
		end
		workspace
			:GetAttributeChangedSignal(GameConfig.RUN_OPENING.CONSTRUCTION.GENERATOR_READY_ATTRIBUTE)
			:Connect(refreshPanel)
		workspace:GetAttributeChangedSignal(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME):Connect(refreshPanel)
		localPlayer
			:GetAttributeChangedSignal(GameConfig.RUN_OPENING.CONSTRUCTION.CAMERA.LOCAL_ACTIVE_ATTRIBUTE)
			:Connect(refreshPanel)
		refreshPanel()
		return
	end
	if
		not isFinitePositiveNumber(config.ORBIT_UPDATE_INTERVAL_SECONDS)
		or not isFinitePositiveNumber(config.ORBIT_MIN_HORIZONTAL_DISTANCE_STUDS)
	then
		error(
			"[SurvivalHUDController] Generator billboard orbit cadence and minimum horizontal distance must be finite positive numbers",
			2
		)
	end

	local existing = playerGui:FindFirstChild(config.NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local oldAnchor = gameMap:FindFirstChild(config.SURFACE_ANCHOR_NAME)
	if oldAnchor ~= nil and oldAnchor:GetAttribute("MissionControlClientSurface") == true then
		oldAnchor:Destroy()
	end

	local surfaceAnchor = Instance.new("Part")
	surfaceAnchor.Name = config.SURFACE_ANCHOR_NAME
	surfaceAnchor.Anchored = true
	surfaceAnchor.CanCollide = false
	surfaceAnchor.CanQuery = false
	surfaceAnchor.CanTouch = false
	surfaceAnchor.CastShadow = false
	surfaceAnchor.Size = Vector3.new(config.SIZE_STUDS.X, config.SIZE_STUDS.Y, config.SURFACE_DEPTH_STUDS)
	surfaceAnchor.Transparency = 1
	surfaceAnchor:SetAttribute("MissionControlClientSurface", true)
	surfaceAnchor.Parent = gameMap
	generatorSurfaceAnchor = surfaceAnchor

	local surface = Instance.new("SurfaceGui")
	surface.Name = config.NAME
	surface.Adornee = surfaceAnchor
	surface.AlwaysOnTop = config.ALWAYS_ON_TOP
	surface.Brightness = config.BRIGHTNESS
	surface.Face = Enum.NormalId.Front
	surface.LightInfluence = config.LIGHT_INFLUENCE
	-- Visibility is owned below so engine distance culling cannot cut off the close animation.
	surface.MaxDistance = 0
	surface.PixelsPerStud = config.PIXELS_PER_STUD
	surface.ResetOnSpawn = false
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surface.Parent = playerGui
	generatorSurface = surface

	local clonedPanel = sourcePanel:Clone()
	for _, descendant in clonedPanel:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end
	clonedPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	clonedPanel.Position = UDim2.fromScale(0.5, 0.5)
	clonedPanel.Size = UDim2.fromScale(1, 1)
	clonedPanel.Visible = true
	clonedPanel.Parent = surface
	local reveal = HologramReveal.new(surface, clonedPanel)
	table.insert(generatorViews, bindGeneratorView(clonedPanel))
	sourcePanel.Visible = false

	local visualAnchorName = GameConfig.GENERATOR.VISUALS.VISUAL_ANCHOR_NAME
	local runtimeModelName = GameConfig.GENERATOR.VISUALS.RUNTIME_MODEL_NAME
	local visualAnchorConnection: RBXScriptConnection? = nil
	local boundVisualAnchor: BasePart? = nil
	local runtimeConnections: { RBXScriptConnection } = {}
	local boundRuntimeModel: Model? = nil
	local geometryRevision = 0
	local orbitOrigin = generatorMarker.CFrame
	local orbitCenterY = config.MARKER_FALLBACK_OFFSET_WORLD_SPACE.Y
	local orbitMinimumX = -generatorMarker.Size.X * 0.5
	local orbitMaximumX = generatorMarker.Size.X * 0.5
	local orbitMinimumZ = -generatorMarker.Size.Z * 0.5
	local orbitMaximumZ = generatorMarker.Size.Z * 0.5
	local orbitElapsed = config.ORBIT_UPDATE_INTERVAL_SECONDS
	local lastDirectionX = 0
	local lastDirectionZ = -1
	local updateGeometry: () -> ()

	local function updateOrbit()
		if surfaceAnchor.Parent == nil then
			return
		end
		if not shouldShowGeneratorUI() then
			reveal.SetVisible(false, true)
			return
		end

		local currentCamera = workspace.CurrentCamera
		if currentCamera == nil then
			reveal.SetVisible(false, localPlayer:GetAttribute("ReducedHudMotion") == true)
			return
		end

		local character = localPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local shieldCenter = generatorMarker:GetAttribute("ShieldCenter")
		local shieldRadius = generatorMarker:GetAttribute("ShieldRadius")
		if
			not root
			or not root:IsA("BasePart")
			or typeof(shieldCenter) ~= "Vector3"
			or type(shieldRadius) ~= "number"
			or shieldRadius <= 0
		then
			reveal.SetVisible(false, localPlayer:GetAttribute("ReducedHudMotion") == true)
			return
		end
		local boundary = if reveal.IsTargetVisible()
			then shieldRadius
			else math.max(0, shieldRadius - config.REENTER_HYSTERESIS_STUDS)
		-- Test the footprint even while power is down, so recharge progress remains available at the generator.
		if (root.Position - shieldCenter).Magnitude > boundary then
			reveal.SetVisible(false, localPlayer:GetAttribute("ReducedHudMotion") == true)
			return
		end

		local cameraPosition = currentCamera.CFrame.Position

		local localCameraPosition = orbitOrigin:PointToObjectSpace(cameraPosition)
		local directionX = localCameraPosition.X
		local directionZ = localCameraPosition.Z
		local horizontalDistance = math.sqrt(directionX * directionX + directionZ * directionZ)
		if horizontalDistance > config.ORBIT_MIN_HORIZONTAL_DISTANCE_STUDS then
			directionX /= horizontalDistance
			directionZ /= horizontalDistance
			lastDirectionX = directionX
			lastDirectionZ = directionZ
		else
			directionX = lastDirectionX
			directionZ = lastDirectionZ
		end

		local supportX = if directionX >= 0 then orbitMaximumX * directionX else orbitMinimumX * directionX
		local supportZ = if directionZ >= 0 then orbitMaximumZ * directionZ else orbitMinimumZ * directionZ
		local orbitDistance = math.max(config.FRONT_GAP_STUDS, supportX + supportZ + config.FRONT_GAP_STUDS)
		local anchorPosition = orbitOrigin:PointToWorldSpace(
			Vector3.new(directionX * orbitDistance, orbitCenterY, directionZ * orbitDistance)
		)
		local outwardDirection = orbitOrigin:VectorToWorldSpace(Vector3.new(directionX, 0, directionZ))
		surfaceAnchor.CFrame = CFrame.lookAt(anchorPosition, anchorPosition + outwardDirection, orbitOrigin.UpVector)
		reveal.SetVisible(true, localPlayer:GetAttribute("ReducedHudMotion") == true)
	end

	local function disconnectRuntimeConnections()
		for _, connection in runtimeConnections do
			connection:Disconnect()
		end
		table.clear(runtimeConnections)
	end

	local function bindRuntimeModel(candidate: Model?)
		if candidate == boundRuntimeModel then
			return
		end
		disconnectRuntimeConnections()
		boundRuntimeModel = candidate
		if candidate ~= nil then
			table.insert(runtimeConnections, candidate.DescendantAdded:Connect(updateGeometry))
			table.insert(runtimeConnections, candidate.DescendantRemoving:Connect(updateGeometry))
		end
	end

	local function bindVisualAnchor(candidate: BasePart?)
		if candidate == boundVisualAnchor then
			return
		end
		if visualAnchorConnection ~= nil then
			visualAnchorConnection:Disconnect()
			visualAnchorConnection = nil
		end
		boundVisualAnchor = candidate
		if candidate ~= nil then
			visualAnchorConnection = candidate:GetPropertyChangedSignal("CFrame"):Connect(updateGeometry)
		end
	end

	local function projectBounds(
		origin: CFrame,
		runtimeModel: Model
	): (number?, number?, number?, number?, number?, number?)
		local minimumX = math.huge
		local maximumX = -math.huge
		local minimumY = math.huge
		local maximumY = -math.huge
		local minimumZ = math.huge
		local maximumZ = -math.huge
		local foundPart = false
		for _, descendant in runtimeModel:GetDescendants() do
			if not descendant:IsA("BasePart") or descendant == surfaceAnchor then
				continue
			end
			foundPart = true
			local halfSize = descendant.Size / 2
			local partCFrame = descendant.CFrame
			local center = origin:PointToObjectSpace(descendant.Position)
			local radiusY = math.abs(partCFrame.RightVector:Dot(origin.UpVector)) * halfSize.X
				+ math.abs(partCFrame.UpVector:Dot(origin.UpVector)) * halfSize.Y
				+ math.abs(partCFrame.ZVector:Dot(origin.UpVector)) * halfSize.Z
			local radiusZ = math.abs(partCFrame.RightVector:Dot(origin.ZVector)) * halfSize.X
				+ math.abs(partCFrame.UpVector:Dot(origin.ZVector)) * halfSize.Y
				+ math.abs(partCFrame.ZVector:Dot(origin.ZVector)) * halfSize.Z
			minimumY = math.min(minimumY, center.Y - radiusY)
			maximumY = math.max(maximumY, center.Y + radiusY)
			local radiusX = math.abs(partCFrame.RightVector:Dot(origin.RightVector)) * halfSize.X
				+ math.abs(partCFrame.UpVector:Dot(origin.RightVector)) * halfSize.Y
				+ math.abs(partCFrame.ZVector:Dot(origin.RightVector)) * halfSize.Z
			minimumX = math.min(minimumX, center.X - radiusX)
			maximumX = math.max(maximumX, center.X + radiusX)
			minimumZ = math.min(minimumZ, center.Z - radiusZ)
			maximumZ = math.max(maximumZ, center.Z + radiusZ)
		end
		return if foundPart then minimumY else nil,
			if foundPart then maximumY else nil,
			if foundPart then minimumX else nil,
			if foundPart then maximumX else nil,
			if foundPart then minimumZ else nil,
			if foundPart then maximumZ else nil
	end

	updateGeometry = function()
		geometryRevision += 1
		local scheduledRevision = geometryRevision
		task.defer(function()
			if scheduledRevision ~= geometryRevision or surfaceAnchor.Parent == nil then
				return
			end
			local visualAnchorInstance = gameMap:FindFirstChild(visualAnchorName)
			local visualAnchor = if visualAnchorInstance and visualAnchorInstance:IsA("BasePart")
				then visualAnchorInstance
				else nil
			bindVisualAnchor(visualAnchor)

			local runtimeInstance = gameMap:FindFirstChild(runtimeModelName)
			local runtimeModel = if runtimeInstance and runtimeInstance:IsA("Model") then runtimeInstance else nil
			bindRuntimeModel(runtimeModel)

			local origin = if visualAnchor ~= nil then visualAnchor.CFrame else generatorMarker.CFrame
			local minimumY: number? = nil
			local maximumY: number? = nil
			local minimumX: number? = nil
			local maximumX: number? = nil
			local minimumZ: number? = nil
			local maximumZ: number? = nil
			if runtimeModel ~= nil then
				minimumY, maximumY, minimumX, maximumX, minimumZ, maximumZ = projectBounds(origin, runtimeModel)
			end
			local centerY: number
			if
				minimumY ~= nil
				and maximumY ~= nil
				and minimumX ~= nil
				and maximumX ~= nil
				and minimumZ ~= nil
				and maximumZ ~= nil
			then
				centerY = minimumY + (maximumY - minimumY) * config.VERTICAL_CENTER_RATIO
				orbitMinimumX = minimumX
				orbitMaximumX = maximumX
				orbitMinimumZ = minimumZ
				orbitMaximumZ = maximumZ
			else
				centerY = config.MARKER_FALLBACK_OFFSET_WORLD_SPACE.Y
				orbitMinimumX = -generatorMarker.Size.X * 0.5
				orbitMaximumX = generatorMarker.Size.X * 0.5
				orbitMinimumZ = -generatorMarker.Size.Z * 0.5
				orbitMaximumZ = generatorMarker.Size.Z * 0.5
			end
			orbitOrigin = origin
			orbitCenterY = centerY
			updateOrbit()
		end)
	end

	gameMap.ChildAdded:Connect(function(child)
		if child.Name == runtimeModelName or child.Name == visualAnchorName then
			updateGeometry()
		end
	end)
	local readinessConnection = workspace
		:GetAttributeChangedSignal(GameConfig.RUN_OPENING.CONSTRUCTION.GENERATOR_READY_ATTRIBUTE)
		:Connect(updateOrbit)
	local cinematicConnection =
		workspace:GetAttributeChangedSignal(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME):Connect(updateOrbit)
	local constructionCameraConnection = localPlayer
		:GetAttributeChangedSignal(GameConfig.RUN_OPENING.CONSTRUCTION.CAMERA.LOCAL_ACTIVE_ATTRIBUTE)
		:Connect(updateOrbit)
	gameMap.ChildRemoved:Connect(function(child)
		if child == boundRuntimeModel or child == boundVisualAnchor then
			updateGeometry()
		end
	end)
	if generatorSurfaceOrbitConnection ~= nil then
		generatorSurfaceOrbitConnection:Disconnect()
	end
	-- This callback performs only scalar/vector math and one CFrame assignment at
	-- a configured cadence; model bounds are recomputed only when geometry changes.
	generatorSurfaceOrbitConnection = RunService.RenderStepped:Connect(function(deltaTime)
		orbitElapsed += deltaTime
		if orbitElapsed < config.ORBIT_UPDATE_INTERVAL_SECONDS then
			return
		end
		orbitElapsed = 0
		updateOrbit()
	end)
	surface.Destroying:Once(function()
		readinessConnection:Disconnect()
		cinematicConnection:Disconnect()
		constructionCameraConnection:Disconnect()
		reveal.Destroy()
		disconnectRuntimeConnections()
		if visualAnchorConnection then
			visualAnchorConnection:Disconnect()
		end
		if generatorSurfaceOrbitConnection then
			generatorSurfaceOrbitConnection:Disconnect()
			generatorSurfaceOrbitConnection = nil
		end
		if surfaceAnchor.Parent then
			surfaceAnchor:Destroy()
		end
	end)
	updateGeometry()
end

local function cancelDayTransitionTweens()
	dayTransitionPrimaryTween = nil
	local tweens = dayTransitionTweens
	dayTransitionTweens = {}
	for _, tween in tweens do
		tween:Cancel()
	end
end

local function transitionPanelTransparency(textTransparency: number): number
	return dayTransitionBackgroundTransparency + (1 - dayTransitionBackgroundTransparency) * textTransparency
end

local function transitionStrokeTransparency(textTransparency: number): number
	return dayTransitionStrokeTransparency + (1 - dayTransitionStrokeTransparency) * textTransparency
end

local function applyDayTransitionTransparency(textTransparency: number)
	dayTransitionValue.TextTransparency = textTransparency
	dayTransitionKicker.TextTransparency = math.clamp(textTransparency + 0.08, 0, 1)
	dayTransitionPhase.TextTransparency = math.clamp(textTransparency + 0.12, 0, 1)
	dayTransition.BackgroundTransparency = transitionPanelTransparency(textTransparency)
	if dayTransitionStroke then
		dayTransitionStroke.Transparency = transitionStrokeTransparency(textTransparency)
	end
	for _, target in dayTransitionDecorations do
		local transparency = target.baseTransparency + (1 - target.baseTransparency) * textTransparency
		if target.instance:IsA("ImageLabel") then
			target.instance.ImageTransparency = transparency
		else
			target.instance.BackgroundTransparency = transparency
		end
	end
end

local function cancelDayTransition(resetDay: number)
	dayTransitionGeneration += 1
	dayTransitionRunning = false
	dayTransitionFadingOut = false
	dayTransitionDisplayedDay = resetDay
	dayTransitionTargetDay = resetDay
	dayTransitionStartDay = resetDay
	cancelDayTransitionTweens()
	if pendingDayTransitionDesktopScale ~= nil then
		dayTransitionDesktopScale = pendingDayTransitionDesktopScale
		pendingDayTransitionDesktopScale = nil
	end
	dayTransition.Visible = false
	applyDayTransitionTransparency(1)
	dayTransitionScale.Scale = dayTransitionDesktopScale
	dayTransitionValueScale.Scale = 1
	dayTransitionValue.TextColor3 = dayTransitionValueColor
end

local function playDayTransitionTween(
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	textTransparency: number,
	scale: number
): Enum.PlaybackState
	cancelDayTransitionTweens()

	local reducedMotion = localPlayer:GetAttribute("ReducedHudMotion") == true
	local tweenInfo = TweenInfo.new(if reducedMotion then 0 else duration, easingStyle, easingDirection)
	local valueTween = TweenService:Create(dayTransitionValue, tweenInfo, {
		TextTransparency = textTransparency,
		TextColor3 = dayTransitionValueColor,
	})
	local kickerTween = TweenService:Create(dayTransitionKicker, tweenInfo, {
		TextTransparency = math.clamp(textTransparency + 0.08, 0, 1),
	})
	local phaseTween = TweenService:Create(dayTransitionPhase, tweenInfo, {
		TextTransparency = math.clamp(textTransparency + 0.12, 0, 1),
	})
	local panelTween = TweenService:Create(dayTransition, tweenInfo, {
		BackgroundTransparency = transitionPanelTransparency(textTransparency),
	})
	local scaleTween = TweenService:Create(dayTransitionScale, tweenInfo, {
		Scale = scale * dayTransitionDesktopScale,
	})
	local tweens: { Tween } = { valueTween, kickerTween, phaseTween, panelTween, scaleTween }
	if dayTransitionStroke then
		table.insert(
			tweens,
			TweenService:Create(dayTransitionStroke, tweenInfo, {
				Transparency = transitionStrokeTransparency(textTransparency),
			})
		)
	end
	for _, target in dayTransitionDecorations do
		local transparency = target.baseTransparency + (1 - target.baseTransparency) * textTransparency
		if target.instance:IsA("ImageLabel") then
			table.insert(
				tweens,
				TweenService:Create(target.instance, tweenInfo, {
					ImageTransparency = transparency,
				})
			)
		else
			table.insert(
				tweens,
				TweenService:Create(target.instance, tweenInfo, {
					BackgroundTransparency = transparency,
				})
			)
		end
	end
	dayTransitionTweens = tweens
	dayTransitionPrimaryTween = valueTween
	for _, tween in tweens do
		tween:Play()
	end

	local playbackState = valueTween.Completed:Wait()
	if dayTransitionPrimaryTween == valueTween then
		dayTransitionPrimaryTween = nil
		dayTransitionTweens = {}
	end
	return playbackState
end

local function playDayNumberTween(duration: number): Enum.PlaybackState
	cancelDayTransitionTweens()

	local tweenInfo = TweenInfo.new(duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local scaleTween = TweenService:Create(dayTransitionValueScale, tweenInfo, {
		Scale = 1,
	})
	local colorTween = TweenService:Create(dayTransitionValue, tweenInfo, {
		TextColor3 = dayTransitionValueColor,
	})
	dayTransitionTweens = { scaleTween, colorTween }
	dayTransitionPrimaryTween = scaleTween
	scaleTween:Play()
	colorTween:Play()

	local playbackState = scaleTween.Completed:Wait()
	if dayTransitionPrimaryTween == scaleTween then
		dayTransitionPrimaryTween = nil
		dayTransitionTweens = {}
	end
	return playbackState
end

local function updateDayTransitionCopy(startDay: number)
	local rescuedCount = workspace:GetAttribute("RescuedAstronautCount")
	local bonusDays = if type(rescuedCount) == "number" and rescuedCount == rescuedCount
		then math.clamp(math.floor(rescuedCount), 0, GameConfig.RESCUE.MAX_DELIVERED)
		else 0
	local hasRescueBonus = bonusDays > 0 and dayTransitionTargetDay - startDay > 1
	dayTransitionKicker.Text = if hasRescueBonus then "RESCUE BONUS" else "NEW DAY"
	dayTransitionPhase.Text = if hasRescueBonus
		then `+{bonusDays} {if bonusDays == 1 then "DAY" else "DAYS"}`
		else "SURFACE OPERATIONS"
end

local function completeOpeningDayTransition(openingRevision: number): ()
	if openingRevision > 0 and openingRevision == openingDayOneRevision then
		openingDayOneRunningRevision = 0
		localPlayer:SetAttribute(OPENING_UI.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME, workspace:GetServerTimeNow())
		localPlayer:SetAttribute(OPENING_UI.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME, openingRevision)
		task.delay(OPENING_UI.DAY_COUNTER_DELAY_SECONDS, updateOpeningPresentation)
	end
end

local function runDayTransition(startDay: number, generation: number): ()
	if generation ~= dayTransitionGeneration then
		return
	end
	local openingRevision = openingDayOneRunningRevision
	if not HUDConfig.LEGACY_ENABLED.DAY_TRANSITION then
		cancelDayTransition(dayTransitionTargetDay)
		completeOpeningDayTransition(openingRevision)
		return
	end
	local function stageDuration(duration: number, reservedSeconds: number): number
		local announcedDeadline = workspace:GetAttribute(GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE)
		local deadline = if openingRevision == 0
				and type(announcedDeadline) == "number"
				and announcedDeadline > 0
			then announcedDeadline
			else nil
		return DayTransitionRules.GetStageDuration(deadline, workspace:GetServerTimeNow(), duration, reservedSeconds)
	end
	-- A delayed/remounted announcement seeks the shared window. It must never
	-- replay a full entrance or every number tick over the next raid cinematic.
	if stageDuration(math.huge, 0) == 0 then
		cancelDayTransition(dayTransitionTargetDay)
		return
	end
	dayTransitionDisplayedDay = startDay
	dayTransitionValue.Text = string.format("%03d", startDay)
	updateDayTransitionCopy(startDay)
	applyDayTransitionTransparency(1)
	dayTransitionScale.Scale = GameConfig.HUD.DAY_TRANSITION_ENTRY_SCALE * dayTransitionDesktopScale
	dayTransitionValueScale.Scale = 1
	dayTransitionValue.TextColor3 = dayTransitionValueColor
	dayTransition.Visible = true

	playDayTransitionTween(
		stageDuration(GameConfig.HUD.DAY_TRANSITION_FADE_IN_SECONDS, GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS),
		Enum.EasingStyle.Back,
		Enum.EasingDirection.Out,
		0,
		1
	)
	if generation ~= dayTransitionGeneration then
		return
	end

	while true do
		updateDayTransitionCopy(startDay)
		while dayTransitionDisplayedDay < dayTransitionTargetDay do
			updateDayTransitionCopy(startDay)
			local tickDuration = stageDuration(
				GameConfig.HUD.DAY_TRANSITION_TICK_SECONDS,
				GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS
			)
			if tickDuration == 0 then
				dayTransitionDisplayedDay = dayTransitionTargetDay
				dayTransitionValue.Text = string.format("%03d", dayTransitionDisplayedDay)
				dayTransitionValueScale.Scale = 1
				dayTransitionValue.TextColor3 = dayTransitionValueColor
				break
			end
			dayTransitionDisplayedDay += 1
			dayTransitionValue.Text = string.format("%03d", dayTransitionDisplayedDay)
			dayTransitionValue.TextColor3 = dayTransitionKicker.TextColor3
			dayTransitionValueScale.Scale = GameConfig.HUD.DAY_TRANSITION_NUMBER_TICK_SCALE
			playDayNumberTween(tickDuration)
			if generation ~= dayTransitionGeneration then
				return
			end
		end

		task.wait(
			stageDuration(GameConfig.HUD.DAY_TRANSITION_HOLD_SECONDS, GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS)
		)
		if generation ~= dayTransitionGeneration then
			return
		elseif dayTransitionDisplayedDay < dayTransitionTargetDay then
			continue
		end

		dayTransitionFadingOut = true
		local fadeState = playDayTransitionTween(
			stageDuration(GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS, 0),
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In,
			1,
			GameConfig.HUD.DAY_TRANSITION_EXIT_SCALE
		)
		dayTransitionFadingOut = false
		if generation ~= dayTransitionGeneration then
			return
		elseif dayTransitionDisplayedDay < dayTransitionTargetDay then
			applyDayTransitionTransparency(0)
			dayTransitionScale.Scale = dayTransitionDesktopScale
			continue
		elseif fadeState ~= Enum.PlaybackState.Completed then
			continue
		end

		dayTransition.Visible = false
		dayTransitionRunning = false
		if pendingDayTransitionDesktopScale ~= nil then
			dayTransitionDesktopScale = pendingDayTransitionDesktopScale
			pendingDayTransitionDesktopScale = nil
		end
		dayTransitionScale.Scale = dayTransitionDesktopScale
		completeOpeningDayTransition(openingRevision)
		return
	end
end

local function queueDayTransition(previousDay: number, currentDay: number)
	dayTransitionTargetDay = math.max(dayTransitionTargetDay, currentDay)
	if dayTransitionRunning then
		if dayTransitionFadingOut then
			cancelDayTransitionTweens()
		end
		return
	end

	dayTransitionGeneration += 1
	dayTransitionRunning = true
	dayTransitionStartDay = previousDay
	local generation = dayTransitionGeneration
	task.spawn(runDayTransition, previousDay, generation)
end

local function getCurrentDay(): number
	local day = workspace:GetAttribute("CurrentDay")
	return if type(day) == "number" and day == day
		then math.clamp(math.floor(day), 1, GameConfig.RUN.TOTAL_DAYS_TO_WIN)
		else 1
end

local function isFoundationPresentationBlockingDayTransition(): boolean
	if not HUDConfig.LEGACY_ENABLED.DAY_TRANSITION then
		return false
	end
	local tutorialConfig = GameConfig.FOUNDATION.TUTORIAL
	if workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) == true then
		return true
	end
	local deadline = workspace:GetAttribute(GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE)
	if type(deadline) == "number" and workspace:GetServerTimeNow() < deadline then
		-- The day announcement takes precedence over optional coaching/notices.
		return false
	end
	return localPlayer:GetAttribute(tutorialConfig.CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(tutorialConfig.CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME) == true
end

local function clearPendingDayTransition()
	pendingDayTransitionStart = nil
	pendingDayTransitionTarget = nil
end

local function deferDayTransition(previousDay: number, currentDay: number)
	pendingDayTransitionStart = pendingDayTransitionStart or previousDay
	pendingDayTransitionTarget = math.max(pendingDayTransitionTarget or currentDay, currentDay)
end

local function flushPendingDayTransition()
	if isFoundationPresentationBlockingDayTransition() then
		return
	end
	updateOpeningPresentation()
	local previousDay = pendingDayTransitionStart
	local currentDay = pendingDayTransitionTarget
	if previousDay == nil or currentDay == nil then
		return
	end
	clearPendingDayTransition()
	if dayPanelRevealed and currentDay > previousDay and workspace:GetAttribute("RunState") == "Active" then
		queueDayTransition(previousDay, currentDay)
	end
end

local function reconcileFoundationPresentationBlocker()
	if isFoundationPresentationBlockingDayTransition() then
		if dayTransitionRunning then
			local startDay = dayTransitionStartDay
			local targetDay = dayTransitionTargetDay
			deferDayTransition(startDay, targetDay)
			cancelDayTransition(startDay)
		end
		return
	end
	flushPendingDayTransition()
end

updateOpeningPresentation = function(): ()
	if workspace:GetAttribute("RunState") ~= "Active" then
		dayPanel.Visible = false
		return
	end
	local phase = workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	local startupAttribute = GameConfig.GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME
	if phase ~= GameConfig.RUN_OPENING.PHASES.NORMAL_RUN then
		local legacyVisible = phase == nil and generatorMarker:GetAttribute(startupAttribute) == true
		dayPanel.Visible = legacyVisible and HUDConfig.LEGACY_ENABLED.DAY_PANEL
		dayPanelRevealed = legacyVisible
		dayPanelFade.SetAlpha(if legacyVisible then 1 else 0)
		if dayPanelRevealTween ~= nil then
			dayPanelRevealTween:Cancel()
			dayPanelRevealTween = nil
		end
		if dayTransitionRunning then
			cancelDayTransition(getCurrentDay())
		end
		return
	end
	local revision = workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.DAY_ONE_REVISION)
	if type(revision) ~= "number" or revision <= 0 then
		return
	end
	openingDayOneRevision = revision
	local completedRevision = localPlayer:GetAttribute(OPENING_UI.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME)
	if completedRevision ~= revision and getCurrentDay() == 1 then
		dayPanel.Visible = false
		dayPanelRevealed = false
		if not dayTransitionRunning and not isFoundationPresentationBlockingDayTransition() then
			openingDayOneRunningRevision = revision
			dayTransitionTargetDay = 1
			queueDayTransition(1, 1)
		end
		return
	end
	local completedAt = localPlayer:GetAttribute(OPENING_UI.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME)
	if
		not RunOpeningPresentationRules.ShouldShowDayCounter(
			phase,
			revision,
			completedRevision,
			completedAt,
			workspace:GetServerTimeNow(),
			getCurrentDay()
		)
	then
		if type(completedAt) == "number" then
			local remaining = completedAt + OPENING_UI.DAY_COUNTER_DELAY_SECONDS - workspace:GetServerTimeNow()
			if remaining > 0 then
				task.delay(remaining, updateOpeningPresentation)
			end
		end
		return
	end
	if dayPanelRevealed or isFoundationPresentationBlockingDayTransition() then
		return
	end
	dayPanelRevealed = true
	dayPanel.Visible = HUDConfig.LEGACY_ENABLED.DAY_PANEL
	dayPanelRevealPosition = dayPanel.Position
	if not HUDConfig.LEGACY_ENABLED.DAY_PANEL then
		dayPanelRevealValue.Value = 1
		applyDayPanelReveal(1)
		localPlayer:SetAttribute(OPENING_UI.DAY_COUNTER_COMPLETED_REVISION_ATTRIBUTE_NAME, revision)
		return
	end
	if
		not RunOpeningPresentationRules.ShouldAnimateDayCounter(
			revision,
			localPlayer:GetAttribute(OPENING_UI.DAY_COUNTER_COMPLETED_REVISION_ATTRIBUTE_NAME)
		)
	then
		dayPanelRevealValue.Value = 1
		applyDayPanelReveal(1)
		return
	end
	dayPanelRevealValue.Value = 0
	dayPanelFade.SetAlpha(0)
	local reducedMotion = localPlayer:GetAttribute("ReducedHudMotion") == true
	local revealTween = TweenService:Create(
		dayPanelRevealValue,
		TweenInfo.new(
			if reducedMotion then 0 else OPENING_UI.DAY_COUNTER_REVEAL_SECONDS,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		),
		{ Value = 1 }
	)
	dayPanelRevealTween = revealTween
	revealTween.Completed:Once(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed and dayPanelRevealTween == revealTween then
			dayPanelRevealTween = nil
			localPlayer:SetAttribute(OPENING_UI.DAY_COUNTER_COMPLETED_REVISION_ATTRIBUTE_NAME, revision)
		end
	end)
	revealTween:Play()
end

local function updateDay(): ()
	local currentDay = getCurrentDay()
	local previousDay = lastRenderedDay
	dayValue.Text = string.format("%03d", currentDay)
	if previousDay ~= nil and currentDay ~= previousDay then
		if dayPanelRevealed and currentDay > previousDay and workspace:GetAttribute("RunState") == "Active" then
			if currentDay - previousDay > 1 then
				local rescuedCount = workspace:GetAttribute("RescuedAstronautCount")
				local bonusDays = if type(rescuedCount) == "number" and rescuedCount == rescuedCount
					then math.clamp(math.floor(rescuedCount), 0, GameConfig.RESCUE.MAX_DELIVERED)
					else 0
				if bonusDays > 0 then
					HUDNotificationSources.Publish(HUDNotificationSources.RescueBonus(bonusDays))
				end
			end
			if isFoundationPresentationBlockingDayTransition() then
				deferDayTransition(previousDay, currentDay)
			else
				queueDayTransition(previousDay, currentDay)
			end
		else
			clearPendingDayTransition()
			cancelDayTransition(currentDay)
		end
	end
	lastRenderedDay = currentDay
	updateOpeningPresentation()
end

local function updateGenerator()
	local level = generatorMarker:GetAttribute("Level")
	local restarting = generatorMarker:GetAttribute("RestartRequired") == true
	local fuel = generatorMarker:GetAttribute(if restarting then "RechargePercent" else "FuelPercent")
	local active = generatorMarker:GetAttribute("IsActive") == true
	local currentLevel = if type(level) == "number" and level == level
		then math.clamp(math.floor(level), 0, 99)
		else GameConfig.GENERATOR.STARTING_LEVEL
	local fuelPercent = if type(fuel) == "number" and fuel == fuel
		then math.clamp(fuel, 0, GameConfig.GENERATOR.MAX_FUEL_PERCENT)
		else 0
	local fuelRatio = fuelPercent / GameConfig.GENERATOR.MAX_FUEL_PERCENT
	local charging = restarting or currentLevel < GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
	local roundedFuelPercent = if charging then math.min(99, math.floor(fuelPercent)) else math.floor(fuelPercent + 0.5)

	for _, view in generatorViews do
		view.levelValue.Text = string.format("%02d", currentLevel)
		view.upgradePercentValue.Text = string.format("%d%%", roundedFuelPercent)
		view.panel:SetAttribute("MissionControlGeneratorActive", active)
		view.fuelLabel.Text = if restarting then "RECHARGE" elseif charging then "STARTUP" else "FUEL"
		view.shieldStatus.Text = if restarting
			then "RECHARGE TO 100%"
			elseif charging then "CHARGE TO 100%"
			elseif active then "SHIELD ONLINE"
			else "SHIELD OFFLINE"
		view.shieldStatus.TextColor3 = if active
			then GameConfig.HUD.LUNAR_STYLE.ICE
			else GameConfig.HUD.LUNAR_STYLE.WARNING
		view.shieldPip.BackgroundColor3 = if active
			then GameConfig.HUD.LUNAR_STYLE.CYAN
			else GameConfig.HUD.LUNAR_STYLE.WARNING
		VisualSystem.UpdateProgress(view.upgradeFill, fuelRatio, view.upgradeFillColor)
	end
end

local function updateRunState()
	local state = workspace:GetAttribute("RunState")
	if state == "Won" then
		clearPendingDayTransition()
		resultLabel.Text = "DAY 100 SURVIVED"
		resultLabel.TextColor3 = Color3.fromRGB(116, 236, 168)
		cancelDayTransition(lastRenderedDay or GameConfig.RUN.TOTAL_DAYS_TO_WIN)
	elseif state == "Lost" then
		clearPendingDayTransition()
		resultLabel.Text = "RUN LOST"
		resultLabel.TextColor3 = Color3.fromRGB(242, 112, 112)
		cancelDayTransition(lastRenderedDay or 1)
	end

	local resultState = if state == "Won" or state == "Lost" then state else nil
	VisualSystem.ShowResult(resultOverlay, resultLabel, resultState)
	updateOpeningPresentation()
end

local function bindDayTransitionHud(moonHUD: ScreenGui): ()
	local moonRoot = moonHUD:WaitForChild("Root")
	dayTransition = moonRoot:WaitForChild("DayTransition") :: Frame
	dayTransition.Visible = false
	local transitionArtwork = LunarHUDPresentation.ApplyDayTransition(dayTransition)
	dayTransitionDecorations = { { instance = transitionArtwork, baseTransparency = 0 } }
	dayTransitionKicker = dayTransition:WaitForChild("Kicker") :: TextLabel
	dayTransitionValue = dayTransition:WaitForChild("Value") :: TextLabel
	local valueScaleInstance = dayTransitionValue:FindFirstChild("DayNumberScale")
	if valueScaleInstance ~= nil and not valueScaleInstance:IsA("UIScale") then
		error(`[SurvivalHUDController] {valueScaleInstance:GetFullName()} must be a UIScale`, 2)
	end
	if valueScaleInstance and valueScaleInstance:IsA("UIScale") then
		dayTransitionValueScale = valueScaleInstance
	else
		dayTransitionValueScale = Instance.new("UIScale")
		dayTransitionValueScale.Name = "DayNumberScale"
		dayTransitionValueScale.Parent = dayTransitionValue
	end
	dayTransitionValueScale.Scale = 1
	dayTransitionPhase = dayTransition:WaitForChild("Phase") :: TextLabel
	dayTransitionScale = dayTransition:WaitForChild("TransitionScale") :: UIScale
	dayTransitionValueColor = dayTransitionValue.TextColor3
	local transitionStroke = dayTransition:FindFirstChildWhichIsA("UIStroke")
	if transitionStroke and transitionStroke:IsA("UIStroke") then
		dayTransitionStroke = transitionStroke
		dayTransitionStrokeTransparency = transitionStroke.Transparency
	end
	dayTransitionBackgroundTransparency = dayTransition.BackgroundTransparency
	dayTransition.Visible = false
	applyDayTransitionTransparency(1)
	dayTransitionScale.Scale = dayTransitionDesktopScale
end

function SurvivalHUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local gameHUDInstance = playerGui:WaitForChild("GameHUD")
	if not gameHUDInstance:IsA("ScreenGui") then
		error("[SurvivalHUDController] PlayerGui.GameHUD must be a ScreenGui")
	end
	gameHUD = gameHUDInstance
	applyFullscreenInsets(gameHUD)
	dayPanel = expectFrame(gameHUD, "DayPanel")
	dayPanel:SetAttribute(GameConfig.HUD.VISIBILITY_OWNER_ATTRIBUTE_NAME, true)
	dayPanel.Visible = false
	LunarHUDPresentation.ApplyDay(dayPanel)
	dayPanelFade = OpeningHudReveal.Bind(dayPanel)
	dayPanelFade.SetAlpha(0)
	dayPanelRevealValue.Changed:Connect(applyDayPanelReveal)
	dayValue = expectTextLabel(dayPanel, "DayValue")
	local generatorSourcePanel = expectFrame(gameHUD, "GeneratorPanel")
	generatorSourcePanel:SetAttribute(GameConfig.HUD.VISIBILITY_OWNER_ATTRIBUTE_NAME, true)
	LunarHUDPresentation.ApplyGenerator(generatorSourcePanel)
	table.clear(generatorViews)
	table.insert(generatorViews, bindGeneratorView(generatorSourcePanel))

	local moonHUD = playerGui:WaitForChild("MoonHUD")
	if not moonHUD:IsA("ScreenGui") then
		error("[SurvivalHUDController] PlayerGui.MoonHUD must be a ScreenGui")
	end
	applyFullscreenInsets(moonHUD)
	local legacyHudController = moonHUD:FindFirstChild("MoonHUDV2Controller")
	if legacyHudController and legacyHudController:IsA("LocalScript") then
		-- Existing Studio clones can outlive a Rojo project-tree change; stop the retired bindings immediately.
		legacyHudController.Enabled = false
	end
	bindDayTransitionHud(moonHUD)

	resultOverlay = expectFrame(gameHUD, "ResultOverlay")
	resultLabel = expectTextLabel(resultOverlay, "ResultLabel")

	local gameMap = workspace:WaitForChild("GameMap")
	generatorMarker = gameMap:WaitForChild("GeneratorMarker") :: BasePart

	VisualSystem.ApplyGameHUD(gameHUD)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCurrentCamera)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateLayout)
	bindCurrentCamera()
	createGeneratorSurface(playerGui, gameMap, generatorSourcePanel)

	workspace:GetAttributeChangedSignal("CurrentDay"):Connect(updateDay)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateRunState)
	local tutorialConfig = GameConfig.FOUNDATION.TUTORIAL
	localPlayer
		:GetAttributeChangedSignal(tutorialConfig.CLIENT_COMPLETION_SEQUENCE_ACTIVE_ATTRIBUTE_NAME)
		:Connect(function()
			task.defer(reconcileFoundationPresentationBlocker)
		end)
	localPlayer
		:GetAttributeChangedSignal(tutorialConfig.CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME)
		:Connect(function()
			task.defer(reconcileFoundationPresentationBlocker)
		end)
	local openingAttributes = GameConfig.RUN_OPENING.ATTRIBUTES
	workspace:GetAttributeChangedSignal(openingAttributes.REVISION):Connect(updateOpeningPresentation)
	workspace:GetAttributeChangedSignal(openingAttributes.DAY_ONE_REVISION):Connect(function()
		task.defer(updateOpeningPresentation)
	end)
	workspace
		:GetAttributeChangedSignal(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME)
		:Connect(reconcileFoundationPresentationBlocker)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
		if localPlayer:GetAttribute("ReducedHudMotion") == true and dayPanelRevealTween ~= nil then
			dayPanelRevealTween:Cancel()
			dayPanelRevealValue.Value = 1
			localPlayer:SetAttribute(OPENING_UI.DAY_COUNTER_COMPLETED_REVISION_ATTRIBUTE_NAME, openingDayOneRevision)
		end
	end)
	workspace:GetAttributeChangedSignal(openingAttributes.PHASE):Connect(function()
		-- Revision is the atomic commit marker. Phase-only listening is a compatibility
		-- fallback for old servers that do not publish revisioned snapshots.
		task.defer(function()
			if workspace:GetAttribute(openingAttributes.REVISION) == nil then
				updateOpeningPresentation()
			end
		end)
	end)
	generatorMarker
		:GetAttributeChangedSignal(GameConfig.GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME)
		:Connect(updateOpeningPresentation)
	generatorMarker:GetAttributeChangedSignal("Level"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("FuelPercent"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("RechargePercent"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("RestartRequired"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("IsActive"):Connect(updateGenerator)

	updateDay()
	updateOpeningPresentation()
	updateGenerator()
	updateRunState()
	playerGui.ChildAdded:Connect(function(child: Instance)
		if not child:IsA("ScreenGui") or (child.Name ~= "GameHUD" and child.Name ~= "MoonHUD") then
			return
		end
		task.spawn(function()
			if child.Name == "GameHUD" then
				if dayPanelRevealTween ~= nil then
					dayPanelRevealTween:Cancel()
					dayPanelRevealTween = nil
				end
				gameHUD = child
				applyFullscreenInsets(gameHUD)
				dayPanel = expectFrame(gameHUD, "DayPanel")
				dayPanel:SetAttribute(GameConfig.HUD.VISIBILITY_OWNER_ATTRIBUTE_NAME, true)
				dayPanel.Visible = false
				dayPanelRevealed = false
				LunarHUDPresentation.ApplyDay(dayPanel)
				dayPanelFade = OpeningHudReveal.Bind(dayPanel)
				dayValue = expectTextLabel(dayPanel, "DayValue")
				resultOverlay = expectFrame(gameHUD, "ResultOverlay")
				resultLabel = expectTextLabel(resultOverlay, "ResultLabel")
				updateLayout()
				updateDay()
			else
				cancelDayTransition(getCurrentDay())
				applyFullscreenInsets(child)
				bindDayTransitionHud(child)
			end
			if child.Parent == playerGui then
				updateOpeningPresentation()
			end
		end)
	end)
end

return SurvivalHUDController
