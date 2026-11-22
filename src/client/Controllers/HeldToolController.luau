--!strict

-- Input and feedback for the hotbar's held tools (docs/specs/playtest-2026-11-22-features.md,
-- parts 2 and 3). The server decides everything (HeldToolSystem); this sends HeldToolRequest and
-- shows the result.
--
-- - Repair Hammer: left mouse, R2 or the touch primary button swings it; holding keeps swinging
--   every HELD_TOOLS.HAMMER.SWING_SECONDS. A swing near a damaged generator plays a spark and a
--   metal hit where it lands (a local guess; the repair itself is the server's). While the hammer
--   is out, the generator's Repair prompt is hidden on this client: one repair action at a time,
--   and no second button on a phone.
-- - Scanner: one scan per press; the touch button counts down the recharge from the player's
--   ScannerReadyAt (server time). The notice, marker and ping sound come from the server's
--   attributes as before (RaidGuidanceController, FieldItemPresentationController).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)
local InteractionController = require(script.Parent.InteractionController)

local HELD_TOOLS = GameConfig.HELD_TOOLS
local ITEM_KINDS: { [string]: string } = HELD_TOOLS.ITEM_KINDS :: any
local HAMMER = HELD_TOOLS.HAMMER
local SCANNER = GameConfig.FIELD_ITEMS.SCANNER
local PRESENTATION = HELD_TOOLS.PRESENTATION
local HEALTH = GameConfig.GENERATOR.HEALTH
local PRIMARY_ACTION_SOURCE = "HeldTool"
local Packets = Network.Packets
local localPlayer = Players.LocalPlayer

local HeldToolController = {
	Priority = 32,
}

local swingAnimation = Instance.new("Animation")
swingAnimation.Name = "HeldToolSwing"
swingAnimation.AnimationId = assert(
	-- The config holds the key as a plain string; Resolve checks it against its own list.
	PlayerAnimationConfig.Resolve(PRESENTATION.SWING_ANIMATION_KEY :: any),
	"[HeldToolController] The held-tool swing must resolve to an animation ID"
)

local sequence = 0
local holdRevision = 0
local holding = false
local lastUseAt = -math.huge
local cachedAnimator: Animator? = nil
local cachedTrack: AnimationTrack? = nil
local sparkTemplate: BasePart? = nil
local hiddenPrompt: ProximityPrompt? = nil
local promptConnection: RBXScriptConnection? = nil

local function getEquippedKind(): HeldToolRules.Kind?
	return HeldToolRules.GetKind(localPlayer:GetAttribute("EquippedItemType"), ITEM_KINDS)
end

local function isActionAvailable(): boolean
	return Workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) ~= true
		and localPlayer:GetAttribute(GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME) ~= true
		and getEquippedKind() ~= nil
		and not InteractionController.IsDraggingWorldItem()
end

local function getRoot(): BasePart?
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function getGeneratorMarker(): BasePart?
	local map = Workspace:FindFirstChild("GameMap")
	local marker = if map then map:FindFirstChild("GeneratorMarker") else nil
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- The generator's centre, its level, and the player's distance from it.
local function getGeneratorState(): (Vector3?, number, number)
	local marker = getGeneratorMarker()
	local root = getRoot()
	if marker == nil or root == nil then
		return nil, 0, math.huge
	end
	local centerValue = marker:GetAttribute("ShieldCenter")
	local center = if typeof(centerValue) == "Vector3" then centerValue else marker.Position
	return center, numberAttribute(marker, "Level"), (root.Position - center).Magnitude
end

-- The local guess that a swing now would repair (the server checks the same rule).
local function isNearRepair(): boolean
	local center, level, distance = getGeneratorState()
	return center ~= nil
		and HeldToolRules.CanHammerRepair(
			distance,
			HEALTH.REPAIR_RANGE_STUDS,
			numberAttribute(Workspace, HEALTH.ATTRIBUTES.HEALTH),
			numberAttribute(Workspace, HEALTH.ATTRIBUTES.MAX_HEALTH),
			level,
			GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
		)
end

local function getSwingTrack(): AnimationTrack?
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local animator = if humanoid then humanoid:FindFirstChildOfClass("Animator") else nil
	if animator == nil then
		return nil
	end
	if cachedAnimator == animator and cachedTrack then
		return cachedTrack
	end
	local ok, track = pcall(function(): AnimationTrack
		return animator:LoadAnimation(swingAnimation)
	end)
	if not ok then
		return nil
	end
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	cachedAnimator, cachedTrack = animator, track
	return track
end

-- A small invisible part carrying the mining hit attachment, for VFXEmit.play.
local function getSparkTemplate(): BasePart?
	if sparkTemplate then
		return sparkTemplate
	end
	local mining = GameConfig.MINING.PRESENTATION
	local assets = ReplicatedStorage.Shared:FindFirstChild(mining.HIT_VFX_ASSETS_FOLDER_NAME)
	local vfx = if assets then assets:FindFirstChild(mining.HIT_VFX_FOLDER_NAME) else nil
	local attachment = if vfx then vfx:FindFirstChild(mining.HIT_VFX_ATTACHMENT_NAME) else nil
	if attachment == nil or not attachment:IsA("Attachment") then
		return nil
	end
	local part = Instance.new("Part")
	part.Name = "HammerRepairSpark"
	part.Size = Vector3.one * 0.05
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	attachment:Clone().Parent = part
	sparkTemplate = part
	return part
end

-- Where the swing meets the generator: its collision face on the player's side, at chest height.
local function playRepairHit(): ()
	local center = getGeneratorState()
	local root = getRoot()
	if center == nil or root == nil then
		return
	end
	local flat = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.xAxis
	local position = Vector3.new(center.X, root.Position.Y, center.Z)
		+ direction * (GameConfig.GENERATOR.COLLISION.SIZE.X * 0.5)
	SoundCues.playAt(PRESENTATION.HAMMER_HIT_CUE, position)
	local template = getSparkTemplate()
	if template then
		VFXEmit.play(template, CFrame.lookAt(position, position + direction))
	end
end

local function useOnce(): ()
	local kind = getEquippedKind()
	if kind == nil or not isActionAvailable() then
		return
	end
	local now = os.clock()
	if kind == "Hammer" then
		-- The server shares one swing cooldown with the pickaxe; don't send faster than it takes.
		if now - lastUseAt < HAMMER.SWING_SECONDS then
			return
		end
		lastUseAt = now
		local track = getSwingTrack()
		if track then
			track:Play(PRESENTATION.ANIMATION_FADE_SECONDS)
		end
		if isNearRepair() then
			task.delay(PRESENTATION.HAMMER_HIT_DELAY_SECONDS, playRepairHit)
		end
	end
	sequence = (sequence + 1) % 65536
	Packets.HeldToolRequest.send({ sequence = sequence })
end

local function stopHold(): ()
	holding = false
	holdRevision += 1
end

-- The hammer keeps swinging while held; other kinds use once per press.
local function beginHold(): ()
	stopHold()
	useOnce()
	if getEquippedKind() ~= "Hammer" then
		return
	end
	holding = true
	local revision = holdRevision
	task.spawn(function(): ()
		while holding and holdRevision == revision do
			task.wait(HAMMER.SWING_SECONDS)
			if not holding or holdRevision ~= revision or not isActionAvailable() then
				break
			end
			useOnce()
		end
	end)
end

local function isPromptDamaged(): boolean
	-- The server's rule for showing the prompt (GeneratorRepairSystem.refreshPrompt).
	local marker = getGeneratorMarker()
	return Workspace:GetAttribute("RunState") == "Active"
		and marker ~= nil
		and numberAttribute(marker, "Level") >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL
		and numberAttribute(Workspace, HEALTH.ATTRIBUTES.HEALTH)
			< numberAttribute(Workspace, HEALTH.ATTRIBUTES.MAX_HEALTH)
end

local function releasePrompt(): ()
	if promptConnection then
		promptConnection:Disconnect()
		promptConnection = nil
	end
	local prompt = hiddenPrompt
	hiddenPrompt = nil
	if prompt and prompt.Parent then
		prompt.Enabled = isPromptDamaged()
	end
end

-- Hides the server's Repair prompt on this client while the hammer is out.
local function refreshPrompt(): ()
	local marker = getGeneratorMarker()
	local found = if marker then marker:FindFirstChild(HEALTH.PROMPT.NAME) else nil
	local prompt = if found and found:IsA("ProximityPrompt") then found else nil
	if getEquippedKind() ~= "Hammer" or prompt == nil then
		releasePrompt()
		return
	end
	if hiddenPrompt ~= prompt then
		releasePrompt()
		hiddenPrompt = prompt
		promptConnection = prompt:GetPropertyChangedSignal("Enabled"):Connect(function(): ()
			if prompt.Enabled and getEquippedKind() == "Hammer" then
				prompt.Enabled = false
			end
		end)
	end
	prompt.Enabled = false
end

local function refreshButton(): ()
	local kind: HeldToolRules.Kind? = getEquippedKind()
	local show = UserInputService.TouchEnabled and kind ~= nil and isActionAvailable()
	local nearRepair = kind == "Hammer" and isNearRepair()
	local secondsLeft = if kind == "Scanner"
		then HeldToolRules.GetSecondsUntilReady(
			Workspace:GetServerTimeNow(),
			localPlayer:GetAttribute(SCANNER.READY_AT_ATTRIBUTE_NAME)
		)
		else 0
	local label = if kind ~= nil
		then HeldToolRules.GetTouchLabel(kind :: HeldToolRules.Kind, HELD_TOOLS.TOUCH_LABELS, nearRepair, secondsLeft)
		else ""
	InteractionController.SetPrimaryToolAction(PRIMARY_ACTION_SOURCE, label, show, show)
end

local function onEquippedChanged(): ()
	stopHold()
	refreshPrompt()
	refreshButton()
end

function HeldToolController.Init(): ()
	InteractionController.OnDragStateChanged(refreshButton)
	InteractionController.OnPrimaryToolTap(function(): ()
		if getEquippedKind() ~= nil and not InteractionController.IsPrimaryWorldItemTargeted() then
			useOnce()
		end
	end)
	InteractionController.AddPrimaryToolHoldHandler(function(input: InputObject): boolean
		if
			getEquippedKind() ~= "Hammer"
			or not isActionAvailable()
			or InteractionController.IsPrimaryWorldItemTargeted()
		then
			return false
		end
		beginHold()
		local connection: RBXScriptConnection
		connection = input:GetPropertyChangedSignal("UserInputState"):Connect(function(): ()
			if
				input.UserInputState == Enum.UserInputState.End
				or input.UserInputState == Enum.UserInputState.Cancel
			then
				connection:Disconnect()
				stopHold()
			end
		end)
		return true
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean): ()
		local primary = input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2
		if
			gameProcessedEvent
			or not primary
			or (input.UserInputType == Enum.UserInputType.MouseButton1 and UserInputService.PreferredInput == Enum.PreferredInput.Touch)
			or getEquippedKind() == nil
			or not isActionAvailable()
			or InteractionController.IsPrimaryWorldItemTargeted()
		then
			return
		end
		beginHold()
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject): ()
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			stopHold()
		end
	end)
	GuiService.MenuOpened:Connect(stopHold)
	UserInputService.GamepadDisconnected:Connect(stopHold)
	UserInputService.TextBoxFocused:Connect(stopHold)
	UserInputService.WindowFocusReleased:Connect(stopHold)
	localPlayer:GetAttributeChangedSignal("EquippedItemType"):Connect(onEquippedChanged)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(onEquippedChanged)
	localPlayer.CharacterAdded:Connect(function(): ()
		cachedAnimator, cachedTrack = nil, nil
		onEquippedChanged()
	end)
end

function HeldToolController.Start(): ()
	-- The touch label follows the generator's health and the player's distance. A slow poll while
	-- a held tool is out is cheaper than watching every attribute it depends on.
	task.spawn(function(): ()
		while true do
			task.wait(PRESENTATION.LABEL_REFRESH_SECONDS)
			if getEquippedKind() ~= nil then
				refreshButton()
				refreshPrompt()
			end
		end
	end)
end

return HeldToolController
