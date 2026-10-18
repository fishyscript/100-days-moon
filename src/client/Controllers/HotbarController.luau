--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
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

local FIRST_HOTBAR_SLOT = 1
local EMPTY_ITEM_TYPE = ""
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

local HotbarController = {
	Priority = 20,
}

local function playEquipSound()
	local audio = GameConfig.AUDIO.GENERAL
	local folder = SoundService:FindFirstChild(audio.FOLDER_NAME)
	local sound = if folder then folder:FindFirstChild(audio.EQUIP_SOUND_NAME) else nil
	if sound and sound:IsA("Sound") then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

local function handleEquippedItemTypeChanged()
	local value = LOCAL_PLAYER:GetAttribute("EquippedItemType")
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
		local feedback = GameConfig.WORLD_ITEMS.PICKUP_FEEDBACK
		local copy: { [string]: string } = feedback.SACK_REASONS
		for name, code in SackReason do
			if data.reason == code then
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
	return `HotbarSlot{slot}ItemType`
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
		return "EMERGENCY SPACE KNIFE"
	end
	return string.upper((string.gsub(itemType, "(%l)(%u)", "%1 %2")))
end

local function cancelCaption()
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

local function updateCaption(slot: number?, itemType: string)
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
	captionDelay = task.delay(PRESENTATION.NAME_HOLD_SECONDS, function()
		captionDelay = nil
		if revision ~= captionRevision or caption.Parent == nil then
			return
		end
		local tween = TweenService:Create(caption, TweenInfo.new(PRESENTATION.NAME_FADE_SECONDS), {
			TextTransparency = 1,
		})
		captionTween = tween
		tween.Completed:Once(function()
			if revision == captionRevision then
				caption.Visible = false
				captionTween = nil
			end
		end)
		tween:Play()
	end)
end

local function createCaption(hotbar: Instance)
	hotbar:SetAttribute("HotbarUsesPreview", true)
	local existing = hotbar:FindFirstChild("LunarItemCaption")
	if existing then
		existing:Destroy()
	end
	local caption = Instance.new("TextLabel")
	caption.Name = "LunarItemCaption"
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

local function disableDefaultBackpack()
	if backpackDisabled then
		return
	end

	local success, message = pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
	backpackDisabled = success
	if not success then
		warn(`[HotbarController] Could not disable the default Backpack: {tostring(message)}`)
	end
end

local function requestEquip(slot: number)
	if isCraftingLocked() or slot < FIRST_HOTBAR_SLOT or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
		return
	end

	Network.Packets.LoadoutRequest.send({
		slot = slot,
	})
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

local function setIndicatorEnabled(indicator: Instance?, enabled: boolean)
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

local function setItemLabel(
	label: ItemLabel?,
	itemType: LoadoutItemType?,
	slot: number,
	sackCount: number,
	sackCapacity: number
)
	if label == nil then
		return
	end

	local rangedDefinition = if itemType then RangedWeaponCatalog.Get(itemType) else nil
	local charge = if rangedDefinition
		then LOCAL_PLAYER:GetAttribute(RangedWeaponCatalog.GetChargeAttributeName(rangedDefinition.id))
		else nil
	local maximumCharge = if rangedDefinition
		then LOCAL_PLAYER:GetAttribute(RangedWeaponCatalog.GetMaxChargeAttributeName(rangedDefinition.id))
		else nil
	local chargePercentage = if rangedDefinition and type(charge) == "number"
		then math.floor(
			(
				charge
				/ if type(maximumCharge) == "number" and maximumCharge > 0
					then maximumCharge
					else rangedDefinition.maxCharge
			)
					* 100
				+ 0.5
		)
		else 100
	local text = if itemType ~= nil and UpgradeCatalog.IsStorageItem(itemType)
		then `{getItemDisplayName(itemType, slot)}\n{sackCount}/{sackCapacity}`
		else if rangedDefinition
			then `{getItemDisplayName(rangedDefinition.id, slot)}\n{chargePercentage}%`
			else if itemType then getItemDisplayName(itemType, slot) else EMPTY_ITEM_TYPE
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
		preview = HotbarItemPreview.Create(button, function()
			queueSourceRefresh()
		end),
	}
end

local function render()
	local equippedSlotValue = LOCAL_PLAYER:GetAttribute("EquippedSlot")
	local equippedItemTypeValue = LOCAL_PLAYER:GetAttribute("EquippedItemType")
	local equippedSlot = if type(equippedSlotValue) == "number" then equippedSlotValue else nil
	local equippedItemType = if type(equippedItemTypeValue) == "string" then equippedItemTypeValue else EMPTY_ITEM_TYPE
	local sackCountValue = LOCAL_PLAYER:GetAttribute("SackCount")
	local sackCapacityValue = LOCAL_PLAYER:GetAttribute("SackCapacity")
	local hasStorage = UpgradeCatalog.IsStorageItem(getSlotItemType(GameConfig.LOADOUT.STORAGE_SLOT) or "")
	local sackCapacity = if hasStorage and type(sackCapacityValue) == "number" then sackCapacityValue else 0
	local sackCount = if sackCapacity > 0 and type(sackCountValue) == "number" then sackCountValue else 0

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
		setItemLabel(view.itemLabel, view.itemType, slot, sackCount, sackCapacity)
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

queueSourceRefresh = function()
	if sourceRefreshQueued then
		return
	end
	sourceRefreshQueued = true
	task.defer(function()
		sourceRefreshQueued = false
		render()
	end)
end

local function watchSourceContainer(container: Instance)
	if sourceConnections[container] then
		return
	end
	sourceConnections[container] = {
		container.DescendantAdded:Connect(queueSourceRefresh),
		container.DescendantRemoving:Connect(queueSourceRefresh),
		container.Destroying:Connect(function()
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

local function disconnectButtons()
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

local function bindGameHUD(gameHUD: Instance)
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

	for slot = FIRST_HOTBAR_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
		local slotInstance = hotbar:WaitForChild(`Slot{slot}`)
		if boundGameHUD ~= gameHUD then
			return
		end
		if not slotInstance:IsA("GuiButton") then
			error(`[HotbarController] GameHUD.Hotbar.Slot{slot} must be a GuiButton`)
		end

		local slotIndex = slot
		slotViews[slotIndex] = createSlotView(slotInstance, slotIndex)
		table.insert(
			buttonConnections,
			slotInstance.Activated:Connect(function()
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
	if inputState ~= Enum.UserInputState.Begin or UserInputService:GetFocusedTextBox() ~= nil then
		return Enum.ContextActionResult.Pass
	end

	local slot = table.find(HOTBAR_KEYS, input.KeyCode)
	if slot == nil or slot > GameConfig.LOADOUT.HOTBAR_SIZE then
		return Enum.ContextActionResult.Pass
	end

	requestEquip(slot)
	return Enum.ContextActionResult.Sink
end

function HotbarController.Init()
	disableDefaultBackpack()
	ContextActionService:BindAction(HOTBAR_ACTION_NAME, handleHotbarAction, false, table.unpack(HOTBAR_KEYS))
end

function HotbarController.Start()
	disableDefaultBackpack()
	handleEquippedItemTypeChanged()
	Network.Packets.SackResult.listen(handleSackResult)
	LOCAL_PLAYER.CharacterAdded:Connect(watchSourceContainer)
	if LOCAL_PLAYER.Character then
		watchSourceContainer(LOCAL_PLAYER.Character)
	end
	LOCAL_PLAYER.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			watchSourceContainer(child)
		end
	end)
	local backpack = LOCAL_PLAYER:FindFirstChildOfClass("Backpack")
	if backpack then
		watchSourceContainer(backpack)
	end
	ReplicatedStorage.ChildAdded:Connect(function(child)
		if child.Name == GameConfig.CRAFTING.PREVIEW_FOLDER_NAME then
			watchSourceContainer(child)
		end
	end)
	ReplicatedStorage.ChildRemoved:Connect(function(child)
		if child.Name == GameConfig.CRAFTING.PREVIEW_FOLDER_NAME then
			queueSourceRefresh()
		end
	end)
	local previews = ReplicatedStorage:FindFirstChild(GameConfig.CRAFTING.PREVIEW_FOLDER_NAME)
	if previews then
		watchSourceContainer(previews)
	end

	LOCAL_PLAYER:GetAttributeChangedSignal("EquippedSlot"):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal("EquippedItemType"):Connect(function()
		handleEquippedItemTypeChanged()
		render()
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal("SackCount"):Connect(render)
	LOCAL_PLAYER:GetAttributeChangedSignal("SackCapacity"):Connect(render)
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
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "GameHUD" then
			task.spawn(bindGameHUD, child)
		end
	end)
	playerGui.ChildRemoved:Connect(function(child)
		if child == boundGameHUD then
			boundGameHUD = nil
			disconnectButtons()
		end
	end)

	bindGameHUD(playerGui:WaitForChild("GameHUD"))
end

return HotbarController
