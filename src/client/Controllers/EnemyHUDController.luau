--!strict

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)
local MoonConfig = require(ReplicatedStorage.Shared.Config.MoonUIConfig)

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)

local CONFIG = GameConfig.ENEMIES
local HUD_CONFIG = CONFIG.HUD
local localPlayer = Players.LocalPlayer

local enemies: { [Model]: boolean } = {}
local aimTarget: Model? = nil
local focusedTarget: Model? = nil
local focusedUntil = -math.huge
local acceptedMeleeTarget: Model? = nil
local acceptedMeleeUntil = -math.huge
local panel: CanvasGroup? = nil
local nameLabel: TextLabel? = nil
local healthFill: Frame? = nil
local healthValue: TextLabel? = nil
local visibleTarget: Model? = nil
local panelTween: Tween? = nil
local healthTween: Tween? = nil
local lastHealthTarget: Model? = nil
local lastHealthRatio: number? = nil
local panelRevision = 0
local panelHiding = false

local EnemyHUDController = {
	Priority = 25,
}

local function getRoot(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getLocalRoot(): BasePart?
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function isValidEnemy(model: Model?): boolean
	if
		model == nil
		or enemies[model] ~= true
		or not model:IsDescendantOf(Workspace)
		or model:GetAttribute("EnemyDead") == true
	then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function chooseThreatTarget(): Model?
	local localRoot = getLocalRoot()
	if localRoot == nil then
		return nil
	end
	local nearest: Model? = nil
	local nearestDistance = HUD_CONFIG.MAX_THREAT_DISTANCE_STUDS
	for model in enemies do
		if model:GetAttribute("TargetUserId") ~= localPlayer.UserId or not isValidEnemy(model) then
			continue
		end
		local root = getRoot(model)
		if root then
			local distance = (root.Position - localRoot.Position).Magnitude
			if distance <= nearestDistance then
				nearest = model
				nearestDistance = distance
			end
		end
	end
	return nearest
end

local function chooseTarget(): Model?
	if os.clock() <= acceptedMeleeUntil and isValidEnemy(acceptedMeleeTarget) then
		return acceptedMeleeTarget
	end
	if isValidEnemy(aimTarget) then
		return aimTarget
	end
	if os.clock() <= focusedUntil and isValidEnemy(focusedTarget) then
		return focusedTarget
	end
	return chooseThreatTarget()
end

local function showPanel(): ()
	local targetPanel = panel
	if targetPanel == nil or not HUDConfig.LEGACY_ENABLED.ENEMY_TARGET then
		return
	end
	panelRevision += 1
	if panelTween then
		panelTween:Cancel()
	end
	panelHiding = false
	targetPanel.Visible = true
	local tween = TweenService:Create(targetPanel, TweenInfo.new(0.12), { GroupTransparency = 0 })
	panelTween = tween
	tween:Play()
end

local function hidePanel()
	local targetPanel = panel
	if targetPanel == nil or not targetPanel.Visible or panelHiding then
		return
	end
	panelHiding = true
	panelRevision += 1
	local revision = panelRevision
	if panelTween then
		panelTween:Cancel()
	end
	local tween = TweenService:Create(targetPanel, TweenInfo.new(0.18), { GroupTransparency = 1 })
	panelTween = tween
	tween:Play()
	task.spawn(function()
		tween.Completed:Wait()
		if panelRevision == revision and visibleTarget == nil then
			targetPanel.Visible = false
			panelHiding = false
		end
	end)
end

local function renderTarget(target: Model?): ()
	local targetPanel = panel
	if not HUDConfig.LEGACY_ENABLED.ENEMY_TARGET then
		if targetPanel ~= nil then
			targetPanel.Visible = false
		end
		return
	end
	local targetName = nameLabel
	local fill = healthFill
	local value = healthValue
	if targetPanel == nil or targetName == nil or fill == nil or value == nil then
		return
	end
	if target == nil or not isValidEnemy(target) then
		visibleTarget = nil
		lastHealthTarget = nil
		lastHealthRatio = nil
		if healthTween then
			healthTween:Cancel()
			healthTween = nil
		end
		hidePanel()
		return
	end

	local humanoid = target:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	local ratio = if humanoid.MaxHealth > 0 then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1) else 0
	if visibleTarget ~= target or not targetPanel.Visible then
		visibleTarget = target
		showPanel()
	end
	targetName.Text = tostring(target:GetAttribute("EnemyDisplayName") or "ENEMY")
	value.Text = `{math.ceil(humanoid.Health)} / {math.ceil(humanoid.MaxHealth)}`
	local fillSize = UDim2.fromScale(ratio, 1)
	local fillColor = MoonConfig.HEALTH
	local targetChanged = lastHealthTarget ~= target
	local ratioChanged = lastHealthRatio == nil or math.abs(ratio - lastHealthRatio) > 1e-4
	if targetChanged or localPlayer:GetAttribute("ReducedHudMotion") == true then
		if healthTween then
			healthTween:Cancel()
			healthTween = nil
		end
		fill.Size = fillSize
		fill.BackgroundColor3 = fillColor
	elseif ratioChanged then
		if healthTween then
			healthTween:Cancel()
		end
		local tween = TweenService:Create(
			fill,
			TweenInfo.new(HUD_CONFIG.HEALTH_TWEEN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{
				Size = fillSize,
				BackgroundColor3 = fillColor,
			}
		)
		healthTween = tween
		tween:Play()
	end
	lastHealthTarget = target
	lastHealthRatio = ratio
end

local function bindPanel()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild(GameConfig.CRAFTING.GAME_HUD_NAME)
	if not gameHUD:IsA("ScreenGui") then
		error(`[EnemyHUDController] {gameHUD:GetFullName()} must be a ScreenGui`, 2)
	end
	local targetPanel = gameHUD:WaitForChild(HUD_CONFIG.PANEL_NAME)
	if not targetPanel:IsA("CanvasGroup") then
		error(`[EnemyHUDController] {targetPanel:GetFullName()} must be a CanvasGroup`, 2)
	end
	local targetName = targetPanel:WaitForChild(HUD_CONFIG.NAME_LABEL_NAME)
	local bar = targetPanel:WaitForChild(HUD_CONFIG.HEALTH_BAR_NAME)
	local value = targetPanel:WaitForChild(HUD_CONFIG.HEALTH_VALUE_NAME)
	local fill = bar:WaitForChild(HUD_CONFIG.HEALTH_FILL_NAME)
	if
		not targetName:IsA("TextLabel")
		or not bar:IsA("Frame")
		or not value:IsA("TextLabel")
		or not fill:IsA("Frame")
	then
		error("[EnemyHUDController] EnemyTargetPanel authored hierarchy is invalid", 2)
	end
	Moon.Shell(targetPanel)
	targetPanel.Size = UDim2.fromOffset(MoonConfig.ENEMY_SIZE.X, MoonConfig.ENEMY_SIZE.Y)
	Moon.Text(targetName, 16, true)
	targetName.ZIndex = targetPanel.ZIndex + 2
	targetName.Position = UDim2.fromOffset(10, 4)
	targetName.Size = UDim2.new(1, -110, 0, 22)
	targetName.TextTruncate = Enum.TextTruncate.AtEnd
	Moon.Text(value, 12)
	value.ZIndex = targetPanel.ZIndex + 2
	value.Position = UDim2.new(1, -100, 0, 4)
	value.Size = UDim2.fromOffset(90, 22)
	value.TextXAlignment = Enum.TextXAlignment.Right
	bar.Position = UDim2.fromOffset(10, 30)
	bar.Size = UDim2.new(1, -20, 0, 8)
	bar.BackgroundColor3 = MoonConfig.TRACK
	bar.ZIndex = targetPanel.ZIndex + 1
	fill.ZIndex = bar.ZIndex + 1
	bar.ClipsDescendants = true
	fill.BackgroundColor3 = MoonConfig.HEALTH
	panel = targetPanel
	nameLabel = targetName
	healthFill = fill
	healthValue = value
	if targetPanel.Position == HUD_CONFIG.LEGACY_OCCLUDED_POSITION then
		targetPanel.Position = HUD_CONFIG.VISOR_SAFE_POSITION
	end
	local scaleInstance = targetPanel:FindFirstChild("DesktopContentScale")
	if scaleInstance ~= nil and not scaleInstance:IsA("UIScale") then
		error(`[EnemyHUDController] {scaleInstance:GetFullName()} must be a UIScale`, 2)
	end
	local desktopScale = if scaleInstance and scaleInstance:IsA("UIScale")
		then scaleInstance
		else Instance.new("UIScale")
	desktopScale.Name = "DesktopContentScale"
	desktopScale.Parent = targetPanel
	local function updateDesktopScale()
		desktopScale.Scale = ResponsiveUIRules.GetDesktopContentScale(gameHUD.AbsoluteSize)
	end
	gameHUD:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateDesktopScale)
	updateDesktopScale()
	targetPanel.GroupTransparency = 1
	targetPanel.Visible = false
end

function EnemyHUDController.SetAimTarget(target: Model?)
	aimTarget = if isValidEnemy(target) then target else nil
end

local function diagnosticHealth(target: Model?): string
	local humanoid = if target then target:FindFirstChildOfClass("Humanoid") else nil
	return if humanoid then string.format("%.2f/%.2f", humanoid.Health, humanoid.MaxHealth) else "na"
end

local function diagnosticName(target: Model?): string
	return if target then string.format("%q", target.Name) else "nil"
end

function EnemyHUDController.Focus(target: Model?, holdSeconds: number?, acceptedMelee: boolean?): ()
	local valid = isValidEnemy(target)
	if valid then
		focusedTarget = target
		focusedUntil = os.clock() + (holdSeconds or HUD_CONFIG.FOCUS_HOLD_SECONDS)
		if acceptedMelee then
			acceptedMeleeTarget = target
			acceptedMeleeUntil = focusedUntil
		end
	end
	if
		acceptedMelee
		and RunService:IsStudio()
		and Workspace:GetAttribute(GameConfig.MELEE.DIAGNOSTICS_ATTRIBUTE_NAME) == true
	then
		local selected = chooseTarget()
		print(
			string.format(
				"[MeleeDiag] H event=Focus aim=%s aimHealth=%s focus=%s focusHealth=%s displayed=%s displayedHealth=%s panelVisible=%s selected=%s selectedHealth=%s",
				diagnosticName(aimTarget),
				diagnosticHealth(aimTarget),
				diagnosticName(target),
				diagnosticHealth(target),
				diagnosticName(visibleTarget),
				diagnosticHealth(visibleTarget),
				tostring(panel ~= nil and panel.Visible),
				diagnosticName(selected),
				diagnosticHealth(selected)
			)
		)
	end
end

function EnemyHUDController.Init()
	for _, instance in CollectionService:GetTagged(CONFIG.TAG_NAME) do
		if instance:IsA("Model") then
			enemies[instance] = true
		end
	end
	CollectionService:GetInstanceAddedSignal(CONFIG.TAG_NAME):Connect(function(instance)
		if instance:IsA("Model") then
			enemies[instance] = true
		end
	end)
	CollectionService:GetInstanceRemovedSignal(CONFIG.TAG_NAME):Connect(function(instance)
		if instance:IsA("Model") then
			enemies[instance] = nil
			if aimTarget == instance then
				aimTarget = nil
			end
		end
	end)
	bindPanel()
end

function EnemyHUDController.Start()
	local interval = 1 / HUD_CONFIG.UPDATE_HZ
	while true do
		task.wait(interval)
		renderTarget(chooseTarget())
	end
end

return EnemyHUDController
