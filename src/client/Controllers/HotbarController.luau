--!strict

-- Hotbar input and data: number keys, equip requests, equip/store/refusal sounds, bracelet
-- refusal notices, and the slot helpers. The new HUD draws the slots
-- (src/client/UI/HUD/HUDHotbar.luau) and redraws on Changed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)

type LoadoutItemType = string
type SackResultData = {
	action: number,
	reason: number,
}

local HOTBAR_CONFIG = HUDConfig.HOTBAR
local FIRST_HOTBAR_SLOT = HOTBAR_CONFIG.FIRST_SLOT
local EMPTY_ITEM_TYPE = HOTBAR_CONFIG.EMPTY_ITEM_TYPE
local HOTBAR_ACTION_NAME = "EquipHotbarSlot"
local LOCAL_PLAYER = Players.LocalPlayer
local SackAction = Network.SackAction
local SackReason = Network.SackReason
local HOTBAR_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
}

local backpackDisabled = false
local equippedAudioHydrated = false
local previousEquippedItemType = ""
local lastItemCueAt = -math.huge
local sourceConnections: { [Instance]: { RBXScriptConnection } } = {}
local sourceRefreshQueued = false
local queueSourceRefresh: () -> ()

local changed = Instance.new("BindableEvent")
local HotbarController = {
	Priority = 20,
	Changed = changed.Event,
}

local function playEquipSound(): ()
	local audio = GameConfig.AUDIO.GENERAL
	local folder = SoundService:FindFirstChild(audio.FOLDER_NAME)
	local sound = if folder then folder:FindFirstChild(audio.EQUIP_SOUND_NAME) else nil
	if sound and sound:IsA("Sound") then
		pcall(function(): ()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

-- A pickup can fill a slot and equip it in one server step; only the first of the
-- equip sound and the hotbar's item_acquired inside the window is heard.
local function claimItemCue(): boolean
	local now = os.clock()
	if now - lastItemCueAt < UIFeedbackConfig.HOTBAR.ITEM_CUE_DEDUPE_SECONDS then
		return false
	end
	lastItemCueAt = now
	return true
end

local function handleEquippedItemTypeChanged(): ()
	local value = LOCAL_PLAYER:GetAttribute(HOTBAR_CONFIG.EQUIPPED_ITEM_ATTRIBUTE)
	local current = if type(value) == "string" then value else EMPTY_ITEM_TYPE
	if not equippedAudioHydrated then
		equippedAudioHydrated = true
		previousEquippedItemType = current
		return
	end
	if current ~= previousEquippedItemType then
		previousEquippedItemType = current
		-- Deferred so a slot that filled in the same step renders, and claims the cue, first.
		task.defer(function(): ()
			if claimItemCue() then
				playEquipSound()
			end
		end)
	end
end

local function handleSackResult(data: SackResultData): ()
	if
		data.reason == SackReason.None
		and (data.action == SackAction.StoreDragged or data.action == SackAction.StoreWorldItem)
	then
		SoundCues.play("sack_store")
	elseif data.reason ~= SackReason.None then
		HUDNotificationSources.Publish(HUDNotificationSources.SackRefusal(data.reason))
		local feedback = GameConfig.WORLD_ITEMS.PICKUP_FEEDBACK
		local copy: { [string]: string } = feedback.SACK_REASONS
		for name, code in SackReason do
			if data.reason == code and type(name) == "string" then
				local text = copy[name]
				if text then
					local revision = LOCAL_PLAYER:GetAttribute(feedback.REVISION_ATTRIBUTE_NAME)
					LOCAL_PLAYER:SetAttribute(feedback.TEXT_ATTRIBUTE_NAME, text)
					LOCAL_PLAYER:SetAttribute(
						feedback.REVISION_ATTRIBUTE_NAME,
						if type(revision) == "number" then revision + 1 else 1
					)
				end
				break
			end
		end
	end
end

local function getHotbarSlotAttributeName(slot: number): string
	return string.format(HOTBAR_CONFIG.SLOT_ATTRIBUTE_FORMAT, slot)
end

local function getSlotItemType(slot: number): LoadoutItemType?
	local value = LOCAL_PLAYER:GetAttribute(getHotbarSlotAttributeName(slot))
	if type(value) == "string" and value ~= EMPTY_ITEM_TYPE then
		return value
	end
	return nil
end

local function isCraftingLocked(): boolean
	return LOCAL_PLAYER:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		or LOCAL_PLAYER:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
		or LOCAL_PLAYER:GetAttribute(GameConfig.RAIDS.PRESENTATION.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME) == true
end

local function getItemDisplayName(itemType: LoadoutItemType, slot: number): string
	local noticeConfig = GameConfig.RUN_OPENING.NOTICES
	if
		itemType == GameConfig.RUN_OPENING.EMERGENCY_WEAPON_ITEM_TYPE
		and LOCAL_PLAYER:GetAttribute(noticeConfig.EMERGENCY_WEAPON_ATTRIBUTE_NAME) == true
		and LOCAL_PLAYER:GetAttribute(noticeConfig.EMERGENCY_WEAPON_SLOT_ATTRIBUTE_NAME) == slot
	then
		return HOTBAR_CONFIG.EMERGENCY_WEAPON_NAME
	end
	return string.upper((string.gsub(itemType, "(%l)(%u)", "%1 %2")))
end

local function disableDefaultBackpack(): ()
	if backpackDisabled then
		return
	end

	local success, message = pcall(function(): nil
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		return nil
	end)
	backpackDisabled = success
	if not success then
		warn(`[HotbarController] Could not disable the default Backpack: {tostring(message)}`)
	end
end

local function requestEquip(slot: number): ()
	if slot < FIRST_HOTBAR_SLOT or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
		return
	end
	if isCraftingLocked() then
		SoundCues.play("ui_error")
		return
	end

	Network.Packets.LoadoutRequest.send({
		slot = slot,
	})
end

function HotbarController.RequestEquip(slot: number): ()
	requestEquip(slot)
end

function HotbarController.IsInputLocked(): boolean
	return isCraftingLocked()
end

function HotbarController.ClaimItemCue(): boolean
	return claimItemCue()
end

function HotbarController.GetSlotItemType(slot: number): string?
	return getSlotItemType(slot)
end

function HotbarController.GetItemDisplayName(itemType: string, slot: number): string
	return getItemDisplayName(itemType, slot)
end

local function getStorageCounts(): (number, number)
	local count = LOCAL_PLAYER:GetAttribute(HOTBAR_CONFIG.SACK_COUNT_ATTRIBUTE)
	local capacity = LOCAL_PLAYER:GetAttribute(HOTBAR_CONFIG.SACK_CAPACITY_ATTRIBUTE)
	local hasStorage = UpgradeCatalog.IsStorageItem(getSlotItemType(GameConfig.LOADOUT.STORAGE_SLOT) or EMPTY_ITEM_TYPE)
	local validCapacity = if hasStorage and type(capacity) == "number" then capacity else 0
	return if validCapacity > 0 and type(count) == "number" then count else 0, validCapacity
end

function HotbarController.GetSlotDetail(slot: number): string?
	local itemType = getSlotItemType(slot)
	if slot == GameConfig.LOADOUT.STORAGE_SLOT and itemType and UpgradeCatalog.IsStorageItem(itemType) then
		local count, capacity = getStorageCounts()
		return string.format(HOTBAR_CONFIG.DETAIL.COUNT_FORMAT, count, capacity)
	end
	local definition = if itemType then RangedWeaponCatalog.Get(itemType) else nil
	if definition == nil then
		return nil
	end
	local charge = LOCAL_PLAYER:GetAttribute(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
	local maximum = LOCAL_PLAYER:GetAttribute(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id))
	local percentage = if type(charge) == "number"
		then math.floor(
			charge / (if type(maximum) == "number" and maximum > 0 then maximum else definition.maxCharge) * 100 + 0.5
		)
		else 100
	return string.format(HOTBAR_CONFIG.DETAIL.CHARGE_FORMAT, percentage)
end

local function render(): ()
	changed:Fire()
end

queueSourceRefresh = function(): ()
	if sourceRefreshQueued then
		return
	end
	sourceRefreshQueued = true
	task.defer(function(): ()
		sourceRefreshQueued = false
		render()
	end)
end

local function watchSourceContainer(container: Instance): ()
	if sourceConnections[container] then
		return
	end
	sourceConnections[container] = {
		container.DescendantAdded:Connect(queueSourceRefresh),
		container.DescendantRemoving:Connect(queueSourceRefresh),
		container.Destroying:Connect(function(): ()
			local connections = sourceConnections[container]
			if connections then
				for _, connection in connections do
					connection:Disconnect()
				end
			end
			sourceConnections[container] = nil
			queueSourceRefresh()
		end),
	}
	queueSourceRefresh()
end

local function handleHotbarAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if isCraftingLocked() then
		if inputState == Enum.UserInputState.Begin and UserInputService:GetFocusedTextBox() == nil then
			SoundCues.play("ui_error")
		end
		return Enum.ContextActionResult.Sink
	end
	local focusedTextBox: TextBox? = UserInputService:GetFocusedTextBox()
	if inputState ~= Enum.UserInputState.Begin or focusedTextBox ~= nil then
		return Enum.ContextActionResult.Pass
	end

	local slot = table.find(HOTBAR_KEYS, input.KeyCode)
	if slot == nil or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
		return Enum.ContextActionResult.Pass
	end

	-- Same local tap as a touched slot; the server-confirmed equip sound follows.
	if getSlotItemType(slot) ~= nil then
		SoundCues.play("ui_click", { pitch = UIFeedbackConfig.HOTBAR.SLOT_TAP_PITCH })
	end
	requestEquip(slot)
	return Enum.ContextActionResult.Sink
end

function HotbarController.Init(): ()
	disableDefaultBackpack()
	ContextActionService:BindAction(HOTBAR_ACTION_NAME, handleHotbarAction, false, table.unpack(HOTBAR_KEYS))
end

function HotbarController.Start(): ()
	disableDefaultBackpack()
	handleEquippedItemTypeChanged()
	Network.Packets.SackResult.listen(handleSackResult)
	LOCAL_PLAYER.CharacterAdded:Connect(watchSourceContainer)
	if LOCAL_PLAYER.Character then
		watchSourceContainer(LOCAL_PLAYER.Character)
	end
	LOCAL_PLAYER.ChildAdded:Connect(function(child: Instance): ()
		if child:IsA("Backpack") then
			watchSourceContainer(child)
		end
	end)
	local backpack = LOCAL_PLAYER:FindFirstChildOfClass("Backpack")
	if backpack then
		watchSourceContainer(backpack)
	end
	ReplicatedStorage.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == GameConfig.CRAFTING.PREVIEW_FOLDER_NAME then
			watchSourceContainer(child)
		end
	end)
	ReplicatedStorage.ChildRemoved:Connect(function(child: Instance): ()
		if child.Name == GameConfig.CRAFTING.PREVIEW_FOLDER_NAME then
			queueSourceRefresh()
		end
	end)
	local previews = ReplicatedStorage:FindFirstChild(GameConfig.CRAFTING.PREVIEW_FOLDER_NAME)
	if previews then
		watchSourceContainer(previews)
	end

	LOCAL_PLAYER:GetAttributeChangedSignal(HOTBAR_CONFIG.EQUIPPED_SLOT_ATTRIBUTE):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal(HOTBAR_CONFIG.EQUIPPED_ITEM_ATTRIBUTE):Connect(function(): ()
		handleEquippedItemTypeChanged()
		render()
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal(HOTBAR_CONFIG.SACK_COUNT_ATTRIBUTE):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal(HOTBAR_CONFIG.SACK_CAPACITY_ATTRIBUTE):Connect(render)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal(GameConfig.RUN_OPENING.NOTICES.EMERGENCY_WEAPON_ATTRIBUTE_NAME)
		:Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal(GameConfig.RUN_OPENING.NOTICES.EMERGENCY_WEAPON_SLOT_ATTRIBUTE_NAME)
		:Connect(render)
	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		LOCAL_PLAYER:GetAttributeChangedSignal(getHotbarSlotAttributeName(slot)):Connect(render)
	end
	for _, definition in RangedWeaponCatalog.GetOrdered() do
		LOCAL_PLAYER:GetAttributeChangedSignal(RangedWeaponCatalog.GetChargeAttributeName(definition.id))
			:Connect(render)
		LOCAL_PLAYER:GetAttributeChangedSignal(RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id))
			:Connect(render)
	end
end

return HotbarController
