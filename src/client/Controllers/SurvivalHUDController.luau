--!strict

-- The generator's in-world status screen, the end-of-run result overlay, the rescue
-- day-bonus notice, and the day-one bookkeeping the new HUD day counter reads
-- (src/client/UI/HUD/HUDDay.luau). The old day panel and full-screen day transition
-- were deleted with the old HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local CampHudRules = require(ReplicatedStorage.Shared.Modules.CampHudRules)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local LunarHUDPresentation = require(script.Parent.Parent.UI.LunarHUDPresentation)
local HologramReveal = require(script.Parent.Parent.UI.HologramReveal)
local OPENING_UI = GameConfig.ONBOARDING_PRESENTATION
local OPENING_ATTRIBUTES = GameConfig.RUN_OPENING.ATTRIBUTES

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

local generatorViews: { GeneratorView } = {}
local generatorSurface: SurfaceGui? = nil
local generatorSurfaceAnchor: BasePart? = nil
local resultOverlay: Frame
local resultLabel: TextLabel
local generatorMarker: BasePart
local gameHUD: ScreenGui
local viewportConnection: RBXScriptConnection? = nil
local generatorSurfaceOrbitConnection: RBXScriptConnection? = nil
local lastRenderedDay: number? = nil

local function updateLayout(): ()
	local currentCamera = workspace.CurrentCamera
	local viewportSize = if currentCamera ~= nil then currentCamera.ViewportSize else Vector2.new(1280, 720)
	VisualSystem.UpdateLayout(gameHUD, viewportSize, UserInputService.TouchEnabled)
end

local function bindCurrentCamera(): ()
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

local function applyFullscreenInsets(screenGui: ScreenGui): ()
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

local function getCurrentDay(): number
	local value = workspace:GetAttribute("CurrentDay")
	if type(value) == "number" and value == value then
		return math.clamp(math.floor(value), 1, GameConfig.RUN.TOTAL_DAYS_TO_WIN)
	end
	return 1
end

-- Once power is restored, record day one as reached so HUDDay shows the counter
-- after OPENING_UI.DAY_COUNTER_DELAY_SECONDS.
local function acknowledgeDayOne(): ()
	if
		workspace:GetAttribute("RunState") ~= "Active"
		or workspace:GetAttribute(OPENING_ATTRIBUTES.PHASE) ~= GameConfig.RUN_OPENING.PHASES.NORMAL_RUN
	then
		return
	end
	local revision = workspace:GetAttribute(OPENING_ATTRIBUTES.DAY_ONE_REVISION)
	if
		type(revision) ~= "number"
		or revision <= 0
		or localPlayer:GetAttribute(OPENING_UI.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME) == revision
	then
		return
	end
	localPlayer:SetAttribute(OPENING_UI.DAY_ONE_COMPLETED_AT_ATTRIBUTE_NAME, workspace:GetServerTimeNow())
	localPlayer:SetAttribute(OPENING_UI.DAY_ONE_COMPLETED_REVISION_ATTRIBUTE_NAME, revision)
end

local function updateDay(): ()
	local currentDay = getCurrentDay()
	local previousDay = lastRenderedDay
	lastRenderedDay = currentDay
	if
		previousDay == nil
		or currentDay - previousDay <= 1
		or workspace:GetAttribute("RunState") ~= "Active"
		or workspace:GetAttribute(OPENING_ATTRIBUTES.PHASE) ~= GameConfig.RUN_OPENING.PHASES.NORMAL_RUN
	then
		return
	end
	-- Each delivered astronaut skips a day; announce the jump.
	local rescuedCount = workspace:GetAttribute("RescuedAstronautCount")
	local bonusDays = if type(rescuedCount) == "number" and rescuedCount == rescuedCount
		then math.clamp(math.floor(rescuedCount), 0, GameConfig.RESCUE.MAX_DELIVERED)
		else 0
	if bonusDays > 0 then
		HUDNotificationSources.Publish(HUDNotificationSources.RescueBonus(bonusDays))
	end
end

local function updateGenerator(): ()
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

local function updateRunState(): ()
	local state = workspace:GetAttribute("RunState")
	if state == "Won" then
		resultLabel.Text = "DAY 100 SURVIVED"
		resultLabel.TextColor3 = Color3.fromRGB(116, 236, 168)
	elseif state == "Lost" then
		resultLabel.Text = "RUN LOST"
		resultLabel.TextColor3 = Color3.fromRGB(242, 112, 112)
	end

	local resultState = if state == "Won" or state == "Lost" then state else nil
	VisualSystem.ShowResult(resultOverlay, resultLabel, resultState)
	acknowledgeDayOne()
end

local function bindGameHUD(screenGui: ScreenGui): ()
	gameHUD = screenGui
	applyFullscreenInsets(gameHUD)
	resultOverlay = expectFrame(gameHUD, "ResultOverlay")
	resultLabel = expectTextLabel(resultOverlay, "ResultLabel")
end

function SurvivalHUDController.Init(): ()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local gameHUDInstance = playerGui:WaitForChild("GameHUD")
	if not gameHUDInstance:IsA("ScreenGui") then
		error("[SurvivalHUDController] PlayerGui.GameHUD must be a ScreenGui")
	end
	bindGameHUD(gameHUDInstance)
	-- GeneratorPanel is the template for the generator's in-world screen; it never shows on screen.
	local generatorSourcePanel = expectFrame(gameHUD, "GeneratorPanel")
	generatorSourcePanel:SetAttribute(GameConfig.HUD.VISIBILITY_OWNER_ATTRIBUTE_NAME, true)
	LunarHUDPresentation.ApplyGenerator(generatorSourcePanel)
	table.clear(generatorViews)
	table.insert(generatorViews, bindGeneratorView(generatorSourcePanel))

	local gameMap = workspace:WaitForChild("GameMap")
	generatorMarker = gameMap:WaitForChild("GeneratorMarker") :: BasePart

	VisualSystem.ApplyGameHUD(gameHUD)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCurrentCamera)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateLayout)
	bindCurrentCamera()
	createGeneratorSurface(playerGui, gameMap, generatorSourcePanel)

	workspace:GetAttributeChangedSignal("CurrentDay"):Connect(updateDay)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateRunState)
	for _, attribute in { OPENING_ATTRIBUTES.PHASE, OPENING_ATTRIBUTES.DAY_ONE_REVISION } do
		workspace:GetAttributeChangedSignal(attribute):Connect(function(): ()
			task.defer(acknowledgeDayOne)
		end)
	end
	for _, attribute in { "Level", "FuelPercent", "RechargePercent", "RestartRequired", "IsActive" } do
		generatorMarker:GetAttributeChangedSignal(attribute):Connect(updateGenerator)
	end

	updateDay()
	updateGenerator()
	updateRunState()
	playerGui.ChildAdded:Connect(function(child: Instance): ()
		if child:IsA("ScreenGui") and child.Name == "GameHUD" then
			task.spawn(function(): ()
				bindGameHUD(child)
				updateLayout()
				updateRunState()
			end)
		end
	end)
end

return SurvivalHUDController
