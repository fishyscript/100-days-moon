--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local EnemyHUDController = require(script.Parent.EnemyHUDController)
local HelmetVisorHUDController = require(script.Parent.HelmetVisorHUDController)
local InteractionController = require(script.Parent.InteractionController)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

type WeaponDefinition = RangedWeaponCatalog.WeaponDefinition

type FireResult = {
	sequence: number,
	accepted: boolean,
	reason: number,
	charge: number,
	maxCharge: number,
}

type RechargeResult = {
	sequence: number,
	accepted: boolean,
	reason: number,
	charge: number,
	maxCharge: number,
	restored: number,
}

type ImpactData = {
	sequence: number,
	position: Vector3,
	normal: Vector3,
	target: Instance?,
	killed: boolean,
	healthRatio: number,
}

local CONFIG = GameConfig.RANGED_WEAPONS
local Packets = Network.Packets
local RejectReason = Network.RangedRejectReason
local localPlayer = Players.LocalPlayer
local SEQUENCE_MODULUS = 65536

local RangedWeaponController = {
	Priority = 32,
}

local fireButton: GuiButton? = nil
local fireHeld = false
local fireGeneration = 0
local requestSequence = 0
local lastLocalShotAt = -math.huge
local activeFireInput: InputObject? = nil
local pendingFireSequences: { [number]: boolean } = {}
local aimRaycastParams = RaycastParams.new()
aimRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
aimRaycastParams.IgnoreWater = false

local function setButtonText(button: GuiButton, text: string)
	if button:IsA("TextButton") then
		button.Text = text
		return
	end
	local label = button:FindFirstChildWhichIsA("TextLabel", true)
	if label then
		label.Text = text
	end
end

local function getEquippedDefinition(): WeaponDefinition?
	local itemType = localPlayer:GetAttribute("EquippedItemType")
	return if type(itemType) == "string" then RangedWeaponCatalog.Get(itemType) else nil
end

local function getCharge(definition: WeaponDefinition): number
	local value = localPlayer:GetAttribute(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
	return if type(value) == "number" then math.clamp(value, 0, definition.maxCharge) else definition.maxCharge
end

local function isActionAvailable(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) ~= true
		and getEquippedDefinition() ~= nil
		and not InteractionController.IsDraggingWorldItem()
end

local function getAimScreenPosition(): Vector2
	local visorPosition = HelmetVisorHUDController.GetAimScreenPosition()
	if visorPosition then
		return visorPosition
	end
	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

local function getAimPosition(definition: WeaponDefinition): Vector3?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local screenPosition = getAimScreenPosition()
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local character = localPlayer.Character
	aimRaycastParams.FilterDescendantsInstances = if character then { character } else {}
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local cameraOffset = if root and root:IsA("BasePart") then (ray.Origin - root.Position).Magnitude else 0
	local rayDistance = definition.detonationDistanceStuds + cameraOffset
	local result = Workspace:Raycast(ray.Origin, ray.Direction * rayDistance, aimRaycastParams)
	return if result then result.Position else ray.Origin + ray.Direction * rayDistance
end

local function updateButton()
	local button = fireButton
	if button == nil then
		return
	end
	local definition = getEquippedDefinition()
	local shouldShow = UserInputService.TouchEnabled and isActionAvailable() and definition ~= nil
	button.Visible = shouldShow
	button.Active = shouldShow
	if not shouldShow or definition == nil then
		return
	end

	local charge = getCharge(definition)
	local ready = charge >= definition.chargePerShot
	local percentage = math.floor((charge / definition.maxCharge) * 100 + 0.5)
	setButtonText(button, if ready then `{CONFIG.MOBILE_BUTTON_TEXT} {percentage}%` else "NO CHARGE")
	button.BackgroundColor3 = if ready
		then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_READY_COLOR
		else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_COLOR
	if button:IsA("TextButton") then
		button.TextColor3 = if ready
			then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_TEXT_COLOR
			else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_TEXT_COLOR
	end
	local stroke = button:FindFirstChild("MissionControlStroke")
	if stroke and stroke:IsA("UIStroke") then
		stroke.Color = if ready
			then GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_READY_STROKE_COLOR
			else GameConfig.MINING.PRESENTATION.MOBILE_BUTTON_IDLE_STROKE_COLOR
	end
end

local function stopFiring()
	activeFireInput = nil
	if not fireHeld then
		return
	end
	fireHeld = false
	fireGeneration += 1
end

local function sendShot(definition: WeaponDefinition): boolean
	if
		not isActionAvailable()
		or InteractionController.IsPrimaryWorldItemTargeted()
		or getCharge(definition) < definition.chargePerShot
	then
		return false
	end
	local aimPosition = getAimPosition(definition)
	if aimPosition == nil then
		return false
	end
	local now = os.clock()
	if now - lastLocalShotAt < definition.fireIntervalSeconds then
		return false
	end

	lastLocalShotAt = now
	requestSequence = (requestSequence + 1) % SEQUENCE_MODULUS
	pendingFireSequences[requestSequence] = true
	Packets.RangedFireRequest.send({
		sequence = requestSequence,
		aimPosition = aimPosition,
	})
	return true
end

local function startFiring()
	if fireHeld or not isActionAvailable() or InteractionController.IsPrimaryWorldItemTargeted() then
		return
	end
	local definition = getEquippedDefinition()
	if definition == nil or getCharge(definition) < definition.chargePerShot then
		HelmetVisorHUDController.PulseCombatRejected()
		return
	end

	fireHeld = true
	fireGeneration += 1
	local generation = fireGeneration
	task.spawn(function()
		while fireHeld and fireGeneration == generation do
			local currentDefinition = getEquippedDefinition()
			if currentDefinition == nil or currentDefinition.id ~= definition.id or not isActionAvailable() then
				break
			end
			if not sendShot(currentDefinition) and getCharge(currentDefinition) < currentDefinition.chargePerShot then
				break
			end
			task.wait(currentDefinition.fireIntervalSeconds)
		end
		if fireGeneration == generation then
			fireHeld = false
		end
	end)
end

local function ensureFireButton(): GuiButton
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild(GameConfig.CRAFTING.GAME_HUD_NAME)
	local controls = gameHUD:WaitForChild(GameConfig.CRAFTING.OUTPUT_CONTROLS_CONTAINER_NAME)
	assert(controls:IsA("Frame"), `[RangedWeaponController] {controls:GetFullName()} must be a Frame`)

	local existing = controls:FindFirstChild(CONFIG.MOBILE_BUTTON_NAME)
	local button: GuiButton
	if existing and existing:IsA("GuiButton") then
		button = existing
	else
		if existing then
			existing:Destroy()
		end
		local template = controls:FindFirstChild("MineButton") or controls:FindFirstChild("DropLastButton")
		assert(template and template:IsA("GuiButton"), "[RangedWeaponController] DragControls needs a button template")
		button = template:Clone()
		button.Name = CONFIG.MOBILE_BUTTON_NAME
		button:SetAttribute("MissionControlPressBound", nil)
		button:SetAttribute("MiningInputBound", nil)
		button.AutoButtonColor = false
		button.Visible = false
		button.Parent = controls
	end
	button.Selectable = false
	button.InputBegan:Connect(function(input)
		if
			button.Active
			and activeFireInput == nil
			and (
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			activeFireInput = input
			startFiring()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input == activeFireInput then
			stopFiring()
		end
	end)
	VisualSystem.BindPressFeedback(button)
	return button
end

local function updateAvailability()
	if not isActionAvailable() then
		stopFiring()
	end
	updateButton()
end

local function onFireResult(data: FireResult)
	if not pendingFireSequences[data.sequence] then
		return
	end
	pendingFireSequences[data.sequence] = nil
	if not data.accepted then
		if data.reason == RejectReason.Empty then
			stopFiring()
		end
		HelmetVisorHUDController.PulseCombatRejected()
	end
	updateButton()
end

local function onRechargeResult(data: RechargeResult)
	if not data.accepted then
		HelmetVisorHUDController.PulseCombatRejected()
	end
	updateButton()
end

local function onImpact(data: ImpactData)
	local target = data.target
	if target and target:IsA("Model") then
		EnemyHUDController.Focus(target)
		HelmetVisorHUDController.PulseCombatConfirmed(data.killed)
	end
end

function RangedWeaponController.Init()
	fireButton = ensureFireButton()
	Packets.RangedFireResult.listen(onFireResult)
	Packets.RangedRechargeResult.listen(onRechargeResult)
	Packets.RangedImpact.listen(onImpact)

	UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
		if gameProcessedEvent or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if
			(
				input.UserInputType == Enum.UserInputType.MouseButton1
				and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch
			) or input.KeyCode == Enum.KeyCode.ButtonR2
		then
			startFiring()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			stopFiring()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(stopFiring)
	InteractionController.OnDragStateChanged(updateAvailability)

	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME):Connect(updateAvailability)
	localPlayer:GetAttributeChangedSignal(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME):Connect(updateAvailability)
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		localPlayer
			:GetAttributeChangedSignal(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
			:Connect(updateButton)
		localPlayer
			:GetAttributeChangedSignal(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id))
			:Connect(updateButton)
	end
	Workspace:GetAttributeChangedSignal("RunState"):Connect(updateAvailability)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateAvailability)
	localPlayer.CharacterAdded:Connect(function()
		lastLocalShotAt = -math.huge
		table.clear(pendingFireSequences)
		stopFiring()
		task.defer(updateAvailability)
	end)
	localPlayer.CharacterRemoving:Connect(stopFiring)
	task.defer(updateAvailability)
end

return RangedWeaponController
