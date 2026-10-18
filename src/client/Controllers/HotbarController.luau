--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local LunarControls = require(script.Parent.Parent.UI.LunarControls)
local HotbarItemPreview = require(script.Parent.Parent.UI.HotbarItemPreview)

type LoadoutItemType = string
type SackResultData = {
	action: number,
	reason: number,
}
type ItemLabel = TextLabel | TextButton
type SlotView = {
	button: GuiButton,
	itemType: LoadoutItemType?,
	selectedIndicator: Instance?,
	occupiedIndicator: Instance?,
	emptyIndicator: Instance?,
	itemLabel: ItemLabel?,
	preview: HotbarItemPreview.View,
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

local slotViews: { [number]: SlotView? } = {}
local buttonConnections: { RBXScriptConnection } = {}
local boundGameHUD: Instance? = nil
local backpackDisabled = false
local equippedAudioHydrated = false
local previousEquippedItemType = ""
local PRESENTATION = GameConfig.LOADOUT.PRESENTATION
local itemCaption: TextLabel? = nil
local captionKey = ""
local captionRevision = 0
local captionTween: Tween? = nil
local captionDelay: thread? = nil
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

local function handleEquippedItemTypeChanged(): ()
	local value = LOCAL_PLAYER:GetAttribute(HOTBAR_CONFIG.EQUIPPED_ITEM_ATTRIBUTE)
	local current = if type(value) == "string" then value else EMPTY_ITEM_TYPE
	if not equippedAudioHydrated then
		equippedAudioHydrated = true
		previousEquippedItemType = current
		return
	end
	if current ~= previousEquippedItemType then
		playEquipSound()
		previousEquippedItemType = current
	end
end

local function handleSackResult(data: SackResultData): ()
	if
		data.reason == SackReason.None
		and (data.action == SackAction.StoreDragged or data.action == SackAction.StoreWorldItem)
	then
		playEquipSound()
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
		or LOCAL_PLAYER:GetAttribute(GameConfig.RAIDS.PRESENTATION.UFO.CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME) == true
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

local function cancelCaption(): ()
	captionRevision += 1
	if captionDelay then
		task.cancel(captionDelay)
		captionDelay = nil
	end
	if captionTween then
		captionTween:Cancel()
		captionTween = nil
	end
	if itemCaption then
		itemCaption.Visible = false
	end
end

local function updateCaption(slot: number?, itemType: string): ()
	if not HUDConfig.LEGACY_ENABLED.HOTBAR then
		cancelCaption()
		return
	end
	local caption = itemCaption
	if caption == nil then
		return
	end
	local valid = slot ~= nil and itemType ~= EMPTY_ITEM_TYPE and getSlotItemType(slot) == itemType
	local key = if valid then `{slot}:{itemType}` else ""
	if valid and slot ~= nil then
		caption.Text = getItemDisplayName(itemType, slot)
	end
	if captionKey == key then
		return
	end
	captionKey = key
	cancelCaption()
	if not valid or slot == nil then
		return
	end
	caption.TextTransparency = 0
	caption.Visible = true
	local revision = captionRevision
	captionDelay = task.delay(PRESENTATION.NAME_HOLD_SECONDS, function(): ()
		captionDelay = nil
		if revision ~= captionRevision or caption.Parent == nil then
			return
		end
		local tween = TweenService:Create(caption, TweenInfo.new(PRESENTATION.NAME_FADE_SECONDS), {
			TextTransparency = 1,
		})
		captionTween = tween
		tween.Completed:Once(function(): ()
			if revision == captionRevision then
				caption.Visible = false
				captionTween = nil
			end
		end)
		tween:Play()
	end)
end

local function createCaption(hotbar: Instance): ()
	hotbar:SetAttribute("HotbarUsesPreview", true)
	local existing = hotbar:FindFirstChild(HOTBAR_CONFIG.LEGACY_CAPTION_NAME)
	if existing then
		existing:Destroy()
	end
	local caption = Instance.new("TextLabel")
	caption.Name = HOTBAR_CONFIG.LEGACY_CAPTION_NAME
	caption.BackgroundTransparency = 1
	caption.BorderSizePixel = 0
	caption.FontFace = GameConfig.HUD.LUNAR_STYLE.BODY_FONT
	caption.TextColor3 = GameConfig.HUD.LUNAR_STYLE.ICE
	caption.TextSize = PRESENTATION.NAME_TEXT_SIZE
	caption.TextTruncate = Enum.TextTruncate.AtEnd
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.new(0.5, 0, 0, -PRESENTATION.NAME_GAP)
	caption.Size = UDim2.new(1, 0, 0, PRESENTATION.NAME_HEIGHT)
	caption.ZIndex = if hotbar:IsA("GuiObject") then hotbar.ZIndex + 3 else 3
	caption.Visible = false
	caption.Parent = hotbar
	itemCaption = caption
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
	if isCraftingLocked() or slot < FIRST_HOTBAR_SLOT or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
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

local function findIndicator(button: GuiButton, names: { string }): Instance?
	for _, name in names do
		local indicator = button:FindFirstChild(name, true)
		if indicator ~= nil and (indicator:IsA("GuiObject") or indicator:IsA("UIStroke")) then
			return indicator
		end
	end
	return nil
end

local function setIndicatorEnabled(indicator: Instance?, enabled: boolean): ()
	if indicator == nil then
		return
	end
	if indicator:IsA("GuiObject") then
		indicator.Visible = enabled
	elseif indicator:IsA("UIStroke") then
		indicator.Enabled = enabled
	end
end

local function findItemLabel(button: GuiButton): ItemLabel?
	local label = button:FindFirstChild("ItemName", true)
	if label and label:IsA("TextLabel") then
		return label
	elseif label and label:IsA("TextButton") then
		return label
	end
	return nil
end

local function setItemLabel(label: ItemLabel?, itemType: LoadoutItemType?, slot: number): ()
	if label == nil then
		return
	end

	local detail = HotbarController.GetSlotDetail(slot)
	local name = if itemType then getItemDisplayName(itemType, slot) else EMPTY_ITEM_TYPE
	local text = if detail then `{name}\n{detail}` else name
	if label:IsA("TextLabel") then
		label.Text = text
	elseif label:IsA("TextButton") then
		label.Text = text
	end
end

local function createSlotView(button: GuiButton, slot: number): SlotView
	local selectedIndicator = findIndicator(button, { "HotbarSelection", "Selected", "Selection", "Equipped" })
	if selectedIndicator == nil then
		error(`[HotbarController] {button:GetFullName()} must define an authored HotbarSelection indicator`)
	end

	local itemType = getSlotItemType(slot)
	button:SetAttribute("HotbarSlot", slot)
	button:SetAttribute("ItemType", itemType or EMPTY_ITEM_TYPE)
	button:SetAttribute("HotbarUsesPreview", true)

	return {
		button = button,
		itemType = itemType,
		selectedIndicator = selectedIndicator,
		occupiedIndicator = findIndicator(button, { "Occupied" }),
		emptyIndicator = findIndicator(button, { "Empty" }),
		itemLabel = findItemLabel(button),
		preview = HotbarItemPreview.Create(button, function(): ()
			queueSourceRefresh()
		end),
	}
end

local function render(): ()
	changed:Fire()
	if not HUDConfig.LEGACY_ENABLED.HOTBAR then
		return
	end
	local equippedSlotValue = LOCAL_PLAYER:GetAttribute(HOTBAR_CONFIG.EQUIPPED_SLOT_ATTRIBUTE)
	local equippedItemTypeValue = LOCAL_PLAYER:GetAttribute(HOTBAR_CONFIG.EQUIPPED_ITEM_ATTRIBUTE)
	local equippedSlot = if type(equippedSlotValue) == "number" then equippedSlotValue else nil
	local equippedItemType = if type(equippedItemTypeValue) == "string" then equippedItemTypeValue else EMPTY_ITEM_TYPE
	local sackCount, sackCapacity = getStorageCounts()

	for slot, view in slotViews do
		if view == nil then
			continue
		end
		view.itemType = getSlotItemType(slot)
		view.button:SetAttribute("ItemType", view.itemType or EMPTY_ITEM_TYPE)
		local occupied = view.itemType ~= nil
		local selected = occupied and equippedSlot == slot and equippedItemType == view.itemType

		view.button:SetAttribute("Occupied", occupied)
		view.button:SetAttribute("Selected", selected)
		setIndicatorEnabled(view.selectedIndicator, selected)
		setIndicatorEnabled(view.occupiedIndicator, occupied)
		setIndicatorEnabled(view.emptyIndicator, not occupied)
		setItemLabel(view.itemLabel, view.itemType, slot)
		VisualSystem.SetHotbarSlotState(view.button, occupied, selected)
		LunarControls.UpdateSlot(
			view.button,
			view.itemType,
			if view.itemType then getItemDisplayName(view.itemType, slot) else "EMPTY",
			sackCount,
			sackCapacity
		)
		local hasDetail = view.itemType ~= nil
			and (UpgradeCatalog.IsStorageItem(view.itemType) or RangedWeaponCatalog.Get(view.itemType) ~= nil)
		HotbarItemPreview.Update(view.preview, view.itemType, hasDetail)
	end
	updateCaption(equippedSlot, equippedItemType)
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

local function disconnectButtons(): ()
	for _, connection in buttonConnections do
		connection:Disconnect()
	end
	table.clear(buttonConnections)
	for _, view in slotViews do
		if view then
			HotbarItemPreview.Destroy(view.preview)
		end
	end
	table.clear(slotViews)
	cancelCaption()
	captionKey = ""
	if itemCaption then
		itemCaption:Destroy()
		itemCaption = nil
	end
end

local function bindGameHUD(gameHUD: Instance): ()
	if boundGameHUD == gameHUD then
		return
	end

	boundGameHUD = gameHUD
	disconnectButtons()

	local hotbar = gameHUD:WaitForChild("Hotbar")
	if boundGameHUD ~= gameHUD then
		return
	end
	createCaption(hotbar)
	if not HUDConfig.LEGACY_ENABLED.HOTBAR and itemCaption then
		local caption = itemCaption
		table.insert(
			buttonConnections,
			caption:GetPropertyChangedSignal("Visible"):Connect(function(): ()
				if caption.Visible then
					caption.Visible = false
				end
			end)
		)
	end

	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local slotInstance = hotbar:WaitForChild(`Slot{slot}`)
		if boundGameHUD ~= gameHUD then
			return
		end
		if not slotInstance:IsA("GuiButton") then
			error(`[HotbarController] GameHUD.Hotbar.Slot{slot} must be a GuiButton`)
		end

		local slotIndex = slot
		if not HUDConfig.LEGACY_ENABLED.HOTBAR then
			slotInstance.Visible = false
			-- VisualSystem/LunarControls can restyle these; the hint dock needs the parent alive.
			table.insert(
				buttonConnections,
				slotInstance:GetPropertyChangedSignal("Visible"):Connect(function(): ()
					if slotInstance.Visible then
						slotInstance.Visible = false
					end
				end)
			)
			continue
		end
		slotViews[slotIndex] = createSlotView(slotInstance, slotIndex)
		table.insert(
			buttonConnections,
			slotInstance.Activated:Connect(function(): ()
				requestEquip(slotIndex)
			end)
		)
	end

	if gameHUD:IsA("ScreenGui") then
		LunarControls.Layout(gameHUD, gameHUD.AbsoluteSize, UserInputService.TouchEnabled)
	end
	table.insert(
		buttonConnections,
		gameHUD:GetAttributeChangedSignal(GameConfig.HUD.LAYOUT_REVISION_ATTRIBUTE_NAME):Connect(render)
	)
	render()
end

local function handleHotbarAction(
	_actionName: string,
	inputState: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if isCraftingLocked() then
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

	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == "GameHUD" then
			task.spawn(bindGameHUD, child)
		end
	end)
	playerGui.ChildRemoved:Connect(function(child: Instance): ()
		if child == boundGameHUD then
			boundGameHUD = nil
			disconnectButtons()
		end
	end)

	bindGameHUD(playerGui:WaitForChild("GameHUD"))
end

return HotbarController
