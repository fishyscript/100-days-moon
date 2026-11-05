--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatFeedbackConfig = require(ReplicatedStorage.Shared.Config.CombatFeedbackConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local RangedAimAssist = require(script.Parent.Parent.Modules.RangedAimAssist)
local RangedShotPresentation = require(script.Parent.Parent.Modules.RangedShotPresentation)
local CameraModeController = require(script.Parent.CameraModeController)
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

type PendingFire = {
	weaponId: string,
	chargeCost: number,
}

local CONFIG = GameConfig.RANGED_WEAPONS
local PRIMARY_ACTION_SOURCE = "Ranged"
local PRESENTATION = CONFIG.PRESENTATION
local Packets = Network.Packets
local RejectReason = Network.RangedRejectReason
local localPlayer = Players.LocalPlayer
local SEQUENCE_MODULUS = 65536
local EMPTY_CLICK_MIN_INTERVAL = CombatFeedbackConfig.RIFLE.EMPTY_CLICK_MIN_INTERVAL_SECONDS
local KILL_CONFIRM_OPTIONS: SoundCues.PlayOptions =
	table.freeze({ pitch = CombatFeedbackConfig.HIT_CONFIRM.KILL_PITCH })

local RangedWeaponController = {
	Priority = 32,
}

local fireButton: GuiButton? = nil
local fireHeld = false
local fireGeneration = 0
local requestSequence = 0
local lastLocalShotAt = -math.huge
local activeFireInput: InputObject? = nil
local pendingFireSequences: { [number]: PendingFire } = {}
local predictedChargeByWeapon: { [string]: number } = {}
local warnedMissingShotSound = false
local lastEmptyClickAt = -math.huge

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function validateConfig()
	if not isFiniteNumber(CONFIG.PENDING_RESPONSE_TIMEOUT_SECONDS) or CONFIG.PENDING_RESPONSE_TIMEOUT_SECONDS <= 0 then
		error("[RangedWeaponController] Ranged response timeout configuration is invalid", 2)
	end
end

local function playEnergyShotSound()
	local audio = GameConfig.AUDIO.COMBAT
	local folder = SoundService:FindFirstChild(audio.FOLDER_NAME)
	local sound = if folder then folder:FindFirstChild(audio.ENERGY_SHOT_SOUND_NAME) else nil
	if sound == nil or not sound:IsA("Sound") then
		if not warnedMissingShotSound then
			warnedMissingShotSound = true
			warn(
				`[RangedWeaponController] Optional SoundService.{audio.FOLDER_NAME}.{audio.ENERGY_SHOT_SOUND_NAME} is missing; rifle shots will be silent`
			)
		end
		return
	end
	pcall(function()
		sound.TimePosition = 0
		sound:Play()
	end)
end

local function playEmptyClick()
	local now = os.clock()
	if now - lastEmptyClickAt < EMPTY_CLICK_MIN_INTERVAL then
		return
	end
	lastEmptyClickAt = now
	SoundCues.play("rifle_empty")
end

local function getEquippedDefinition(): WeaponDefinition?
	local itemType = localPlayer:GetAttribute("EquippedItemType")
	return if type(itemType) == "string" then RangedWeaponCatalog.Get(itemType) else nil
end

local function getReplicatedCharge(definition: WeaponDefinition): number
	local value = localPlayer:GetAttribute(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
	return if type(value) == "number" then math.clamp(value, 0, definition.maxCharge) else definition.maxCharge
end

local function getCharge(definition: WeaponDefinition): number
	local predicted = predictedChargeByWeapon[definition.id]
	return if predicted ~= nil then predicted else getReplicatedCharge(definition)
end

local function getPendingChargeCost(weaponId: string): number
	local total = 0
	for _, pending in pendingFireSequences do
		if pending.weaponId == weaponId then
			total += pending.chargeCost
		end
	end
	return total
end

local function reconcileCharge(definition: WeaponDefinition, authoritativeCharge: number)
	predictedChargeByWeapon[definition.id] =
		math.clamp(authoritativeCharge - getPendingChargeCost(definition.id), 0, definition.maxCharge)
end

local function syncChargeFromAttribute(definition: WeaponDefinition)
	if getPendingChargeCost(definition.id) == 0 then
		predictedChargeByWeapon[definition.id] = getReplicatedCharge(definition)
	end
end

local function getEquippedTool(definition: WeaponDefinition): Tool?
	local character = localPlayer.Character
	if character == nil then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("ItemType") == definition.id then
			return child
		end
	end
	return nil
end

local function isActionAvailable(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME) ~= true
		and getEquippedDefinition() ~= nil
		and not InteractionController.IsDraggingWorldItem()
end

local function getAimViewportPosition(): Vector2
	local visorPosition = HelmetVisorHUDController.GetAimViewportPosition()
	if visorPosition then
		return visorPosition
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local camera = Workspace.CurrentCamera
		if camera then
			return camera.ViewportSize / 2
		end
	end
	local topLeftInset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - topLeftInset
end

local function getAimPosition(definition: WeaponDefinition): Vector3?
	local viewportPosition = getAimViewportPosition()
	return RangedAimAssist.ResolveAimPosition(
		definition,
		viewportPosition,
		UserInputService.PreferredInput == Enum.PreferredInput.Touch
	)
end

local function updateButton()
	local button = fireButton
	if button == nil then
		return
	end
	local definition = getEquippedDefinition()
	local shouldShow = UserInputService.TouchEnabled and isActionAvailable() and definition ~= nil
	button.Visible = false
	button.Active = false
	if not shouldShow or definition == nil then
		InteractionController.SetPrimaryToolAction(PRIMARY_ACTION_SOURCE, CONFIG.MOBILE_BUTTON_TEXT, false, false)
		return
	end

	local charge = getCharge(definition)
	local ready = charge >= definition.chargePerShot
	local percentage = math.floor((charge / definition.maxCharge) * 100 + 0.5)
	local label = if ready then `{CONFIG.MOBILE_BUTTON_TEXT} {percentage}%` else "NO CHARGE"
	InteractionController.SetPrimaryToolAction(PRIMARY_ACTION_SOURCE, label, true, ready)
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
	local sequence = requestSequence
	local pending: PendingFire = {
		weaponId = definition.id,
		chargeCost = definition.chargePerShot,
	}
	pendingFireSequences[sequence] = pending
	predictedChargeByWeapon[definition.id] = math.max(0, getCharge(definition) - definition.chargePerShot)
	updateButton()
	task.delay(CONFIG.PENDING_RESPONSE_TIMEOUT_SECONDS, function()
		if pendingFireSequences[sequence] ~= pending then
			return
		end
		pendingFireSequences[sequence] = nil
		syncChargeFromAttribute(definition)
		updateButton()
	end)
	Packets.RangedFireRequest.send({
		sequence = sequence,
		aimPosition = aimPosition,
	})
	playEnergyShotSound()
	RangedShotPresentation.PlayShot(getEquippedTool(definition), definition, aimPosition)
	CameraModeController.AddRangedImpact(PRESENTATION.FIRE_CAMERA_KICK_STRENGTH)
	return true
end

local function startFiring()
	if fireHeld or not isActionAvailable() or InteractionController.IsPrimaryWorldItemTargeted() then
		return
	end
	local definition = getEquippedDefinition()
	if definition == nil or getCharge(definition) < definition.chargePerShot then
		if definition then
			playEmptyClick()
		end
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
			local fireInput = activeFireInput
			if
				fireInput ~= nil
				and fireInput.UserInputType == Enum.UserInputType.Touch
				and InteractionController.IsPrimaryToolButtonBlocked()
			then
				break
			end
			if not sendShot(currentDefinition) and getCharge(currentDefinition) < currentDefinition.chargePerShot then
				-- Held trigger ran dry.
				playEmptyClick()
				break
			end
			task.wait(currentDefinition.fireIntervalSeconds)
		end
		if fireGeneration == generation then
			fireHeld = false
		end
	end)
end

local function fireOnce()
	if not isActionAvailable() or InteractionController.IsPrimaryWorldItemTargeted() then
		return
	end
	local definition = getEquippedDefinition()
	if definition == nil then
		return
	end
	if getCharge(definition) < definition.chargePerShot then
		playEmptyClick()
		HelmetVisorHUDController.PulseCombatRejected()
		return
	end
	sendShot(definition)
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
	local pending = pendingFireSequences[data.sequence]
	if pending == nil then
		return
	end
	pendingFireSequences[data.sequence] = nil
	local definition = RangedWeaponCatalog.Get(pending.weaponId)
	if definition then
		if data.maxCharge > 0 then
			reconcileCharge(definition, data.charge)
		else
			syncChargeFromAttribute(definition)
		end
	end
	if not data.accepted then
		if data.reason == RejectReason.Empty then
			stopFiring()
			playEmptyClick()
		end
		HelmetVisorHUDController.PulseCombatRejected()
	end
	updateButton()
end

local function onRechargeResult(data: RechargeResult)
	local definition = getEquippedDefinition()
	if definition and data.maxCharge > 0 then
		reconcileCharge(definition, data.charge)
	end
	if not data.accepted then
		HelmetVisorHUDController.PulseCombatRejected()
	end
	updateButton()
end

local function onImpact(data: ImpactData)
	local target = data.target
	if target and target:IsA("Model") then
		EnemyHUDController.Focus(target)
		SoundCues.play("hit_confirm", if data.killed then KILL_CONFIRM_OPTIONS else nil)
		HelmetVisorHUDController.PulseCombatConfirmed(data.killed)
		CameraModeController.AddRangedImpact(
			if data.killed then PRESENTATION.KILL_CAMERA_IMPACT_STRENGTH else PRESENTATION.HIT_CAMERA_IMPACT_STRENGTH
		)
		RangedShotPresentation.PlayHitHaptic()
	end
end

function RangedWeaponController.Init()
	validateConfig()
	RangedAimAssist.Init()
	RangedShotPresentation.Init()
	fireButton = ensureFireButton()
	Packets.RangedFireResult.listen(onFireResult)
	Packets.RangedRechargeResult.listen(onRechargeResult)
	Packets.RangedImpact.listen(onImpact)
	InteractionController.OnPrimaryToolTap(fireOnce)
	-- Hold to fire on touch, like the mouse and R2 (release list item 6, 2026-11-05). The rifle
	-- fires from the shared primary button on touch; its own FireButton stays hidden.
	InteractionController.AddPrimaryToolHoldHandler(function(input: InputObject): boolean
		if
			getEquippedDefinition() == nil
			or not isActionAvailable()
			or InteractionController.IsPrimaryWorldItemTargeted()
		then
			return false
		end
		stopFiring()
		activeFireInput = input
		local connection: RBXScriptConnection? = nil
		connection = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if
				input.UserInputState == Enum.UserInputState.End
				or input.UserInputState == Enum.UserInputState.Cancel
			then
				if connection then
					connection:Disconnect()
				end
				if activeFireInput == input then
					stopFiring()
				end
			end
		end)
		startFiring()
		return true
	end)
	UserInputService.GamepadDisconnected:Connect(stopFiring)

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
	localPlayer
		:GetAttributeChangedSignal(GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME)
		:Connect(function()
			stopFiring()
			updateAvailability()
		end)
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		localPlayer
			:GetAttributeChangedSignal(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
			:Connect(function()
				syncChargeFromAttribute(definition)
				updateButton()
			end)
		localPlayer
			:GetAttributeChangedSignal(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id))
			:Connect(updateButton)
	end
	Workspace:GetAttributeChangedSignal("RunState"):Connect(updateAvailability)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateAvailability)
	localPlayer.CharacterAdded:Connect(function()
		lastLocalShotAt = -math.huge
		table.clear(pendingFireSequences)
		table.clear(predictedChargeByWeapon)
		stopFiring()
		task.defer(updateAvailability)
	end)
	localPlayer.CharacterRemoving:Connect(stopFiring)
	task.defer(updateAvailability)
end

return RangedWeaponController
