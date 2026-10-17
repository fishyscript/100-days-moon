--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.HUDControlRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local STYLE = GameConfig.HUD.LUNAR_STYLE
local CONFIG = GameConfig.HUD.CONTROLS
local ASSETS = CONFIG.ASSETS

local LunarControls = {}

local function node(parent: Instance, className: string, name: string): any
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local result = Instance.new(className)
	result.Name = name
	result.Parent = parent
	return result
end

local function label(parent: GuiObject, name: string, text: string, size: number): TextLabel
	local result: TextLabel = node(parent, "TextLabel", name)
	result.BackgroundTransparency = 1
	result.BorderSizePixel = 0
	result.FontFace = STYLE.BODY_FONT
	result.Text = text
	result.TextSize = size
	result.TextScaled = false
	result.TextWrapped = false
	result.TextTruncate = Enum.TextTruncate.AtEnd
	result.TextColor3 = STYLE.ICE
	result.TextStrokeTransparency = 1
	result.TextTransparency = 0
	result.ZIndex = parent.ZIndex + 3
	return result
end

local function icon(parent: GuiObject, name: string, asset: string): ImageLabel
	local result: ImageLabel = node(parent, "ImageLabel", name)
	result.BackgroundTransparency = 1
	result.Image = asset
	result.ScaleType = Enum.ScaleType.Fit
	result.ZIndex = parent.ZIndex + 2
	return result
end

local function shell(panel: GuiObject, selected: boolean)
	panel.BackgroundColor3 = STYLE.NAVY
	panel.BackgroundTransparency = if selected then 0.06 else 0.16
	panel.BorderSizePixel = 0
	for _, child in panel:GetChildren() do
		if string.sub(child.Name, 1, 15) == "FoundationPanel" and child:IsA("GuiObject") then
			child.Visible = false
		elseif child:IsA("UIGradient") then
			child.Enabled = false
		elseif child:IsA("UIStroke") and child.Name ~= "LunarBorder" then
			child.Enabled = false
		elseif child:IsA("UICorner") then
			child.CornerRadius = UDim.new(0, 3)
		end
	end
	local stroke: UIStroke = node(panel, "UIStroke", "LunarBorder")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = if selected then STYLE.CYAN else STYLE.TRACK
	stroke.Thickness = if selected then 2 else 1
	stroke.Transparency = 0
end

function LunarControls.StyleSlot(button: GuiButton, occupied: boolean, selected: boolean)
	button:SetAttribute("LunarControls", true)
	button:SetAttribute("Occupied", occupied)
	button:SetAttribute("Selected", selected)
	button.Visible = true
	button.Active = occupied
	button.Selectable = occupied
	button.AutoButtonColor = false
	shell(button, selected or (occupied and button:GetAttribute("LunarHovered") == true))
	if button:GetAttribute("LunarHoverBound") ~= true then
		button:SetAttribute("LunarHoverBound", true)
		button.MouseEnter:Connect(function()
			button:SetAttribute("LunarHovered", true)
			LunarControls.StyleSlot(
				button,
				button:GetAttribute("Occupied") == true,
				button:GetAttribute("Selected") == true
			)
		end)
		button.MouseLeave:Connect(function()
			button:SetAttribute("LunarHovered", false)
			LunarControls.StyleSlot(
				button,
				button:GetAttribute("Occupied") == true,
				button:GetAttribute("Selected") == true
			)
		end)
	end
	if button:IsA("TextButton") then
		button.Text = ""
	end
	for _, name in { "HotbarSelection", "Selected", "Selection", "Equipped", "Occupied", "Empty" } do
		local old = button:FindFirstChild(name)
		if old and old:IsA("GuiObject") then
			old.Visible = false
		end
	end
	local pip: Frame = node(button, "Frame", "LunarSelected")
	pip.BorderSizePixel = 0
	pip.BackgroundColor3 = STYLE.CYAN
	pip.Position = UDim2.new(1, -10, 0, 6)
	pip.Size = UDim2.fromOffset(4, 4)
	pip.ZIndex = button.ZIndex + 2
	pip.Visible = selected
end

local function itemIcon(itemType: string?): string
	if itemType == nil then
		return ""
	end
	if UpgradeCatalog.IsStorageItem(itemType) then
		return ASSETS.BRACELET
	end
	local id = string.lower(itemType)
	if string.find(id, "pickaxe", 1, true) then
		return ASSETS.PICKAXE
	end
	if string.find(id, "knife", 1, true) then
		return ASSETS.KNIFE
	end
	if string.find(id, "rifle", 1, true) or string.find(id, "pistol", 1, true) then
		return ASSETS.RIFLE
	end
	return ASSETS.HAND
end

function LunarControls.UpdateSlot(
	button: GuiButton,
	itemType: string?,
	displayName: string,
	used: number,
	capacity: number
)
	local compact = button:GetAttribute("CompactControls") == true
	local usesPreview = button:GetAttribute("HotbarUsesPreview") == true
	local old = button:FindFirstChild("ItemName")
	local detail = if old and old:IsA("TextLabel") then string.match(old.Text, "\n(.+)$") else nil
	local storage = itemType ~= nil and UpgradeCatalog.IsStorageItem(itemType)
	local pickaxe = itemType ~= nil and string.find(string.lower(itemType), "pickaxe", 1, true) ~= nil
	button:SetAttribute("LunarItemName", displayName)
	local art = icon(button, "LunarItemIcon", itemIcon(itemType))
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.fromScale(0.5, if pickaxe then 0 elseif compact then 0.15 else 0.18)
	art.Size = if pickaxe
		then UDim2.fromScale(1, 1)
		else UDim2.fromOffset(if compact then 22 else 32, if compact then 22 else 32)
	art.ImageColor3 = if button:GetAttribute("Selected") == true then STYLE.CYAN else STYLE.ICE
	art.Visible = itemType ~= nil and not usesPreview
	local nameLabel = label(button, "ItemName", if storage then "BRACELET" else displayName, 11)
	nameLabel.Position = UDim2.fromScale(0.04, 0.56)
	nameLabel.Size = UDim2.fromScale(0.92, 0.18)
	nameLabel.Visible = not usesPreview and not compact and not pickaxe
	local count = label(button, "LunarCount", if storage then `{used}/{capacity}` else detail or "", 12)
	if usesPreview then
		local presentation = GameConfig.LOADOUT.PRESENTATION
		count.AnchorPoint = Vector2.new(0, 1)
		count.Position = UDim2.new(0.04, 0, 1, -presentation.DETAIL_BOTTOM_INSET_PIXELS)
		count.Size = UDim2.new(0.92, 0, 0, presentation.DETAIL_TEXT_HEIGHT_PIXELS)
	else
		count.AnchorPoint = Vector2.zero
		count.Position = UDim2.fromScale(0.04, if compact then 0.59 else 0.75)
		count.Size = UDim2.fromScale(0.92, 0.2)
	end
	count.Visible = storage or detail ~= nil
	local fraction = Rules.CapacityFraction(used, capacity)
	count.TextColor3 = if storage and fraction >= 1 then STYLE.AMBER else STYLE.ICE
	local meter: Frame = node(button, "Frame", "LunarCapacity")
	meter.BackgroundTransparency = 1
	meter.Position = UDim2.new(0, 4, 1, -7)
	meter.Size = UDim2.new(1, -8, 0, 3)
	meter.Visible = storage
	meter.ZIndex = button.ZIndex + 2
	for i = 1, 5 do
		local track: Frame = node(meter, "Frame", `Segment{i}`)
		track.BorderSizePixel = 0
		track.BackgroundColor3 = STYLE.TRACK
		track.Position = UDim2.new((i - 1) / 5, 1, 0, 0)
		track.Size = UDim2.new(1 / 5, -2, 1, 0)
		track.ZIndex = meter.ZIndex
		local fill: Frame = node(track, "Frame", "Fill")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = if fraction >= 1 then STYLE.AMBER else STYLE.CYAN
		fill.Size = UDim2.fromScale(Rules.SegmentFraction(fraction, i), 1)
		fill.ZIndex = meter.ZIndex + 1
	end
	if not usesPreview and button:GetAttribute("Selected") == true and button.Parent and button.Parent:IsA("Frame") then
		local caption = label(button.Parent, "LunarItemCaption", displayName, 12)
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.new(0.5, 0, 0, -6)
		caption.Size = UDim2.new(1, 0, 0, 18)
		caption.Visible = compact
	end
end

function LunarControls.Layout(gameHUD: ScreenGui, viewport: Vector2, touch: boolean)
	local actions = gameHUD:FindFirstChild("DragControls")
	if actions and actions:IsA("Frame") then
		actions:SetAttribute("LunarControls", true)
		actions.AnchorPoint = Vector2.zero
		actions.Position = UDim2.fromScale(0, 0)
		actions.Size = UDim2.fromScale(1, 1)
		actions.BackgroundTransparency = 1
		actions.ClipsDescendants = false
	end
	local hotbar = gameHUD:FindFirstChild("Hotbar")
	if hotbar and hotbar:IsA("Frame") then
		local compact = touch or viewport.X < 1000
		local size = if compact
			then (if viewport.X < CONFIG.COMPACT_WIDTH then CONFIG.COMPACT_SLOT_SIZE else CONFIG.TOUCH_SLOT_SIZE)
			else CONFIG.DESKTOP_SLOT_SIZE
		local gap = if touch then CONFIG.TOUCH_SLOT_GAP else CONFIG.SLOT_GAP
		local width = size.X * 5 + gap * 4
		hotbar.Size = UDim2.fromOffset(width, size.Y)
		hotbar.ClipsDescendants = false
		hotbar.BackgroundTransparency = 1
		if hotbar:GetAttribute("HelmetVisorOwnsPosition") ~= true then
			hotbar.AnchorPoint = Vector2.new(0.5, 1)
			hotbar.Position = UDim2.new(
				0.5,
				0,
				1,
				-(if touch and viewport.Y > viewport.X then CONFIG.PORTRAIT_BOTTOM_INSET else CONFIG.BOTTOM_INSET)
			)
		end
		local layout = hotbar:FindFirstChildWhichIsA("UIListLayout")
		if layout then
			layout:Destroy()
		end
		for i = 1, 5 do
			local button = hotbar:FindFirstChild(`Slot{i}`)
			if button and button:IsA("GuiButton") then
				button:SetAttribute("CompactControls", compact)
				button.Position = UDim2.fromOffset((i - 1) * (size.X + gap), 0)
				button.Size = UDim2.fromOffset(size.X, size.Y)
				local key = label(button, "SlotNumber", if touch then "" else tostring(i), 12)
				key.Position = UDim2.fromOffset(6, 3)
				key.Size = UDim2.fromOffset(20, 16)
				key.TextXAlignment = Enum.TextXAlignment.Left
			end
		end
		local dock: Frame = node(hotbar, "Frame", "LunarHintDock")
		dock.BackgroundTransparency = 1
		dock.Size = UDim2.fromScale(1, 0)
		local captionHeight = if hotbar:GetAttribute("HotbarUsesPreview") == true
			then GameConfig.LOADOUT.PRESENTATION.NAME_HEIGHT + GameConfig.LOADOUT.PRESENTATION.NAME_GAP
			else if compact then 24 else 0
		dock.Position = UDim2.fromOffset(0, -CONFIG.HINT_GAP - captionHeight)
		dock.ZIndex = 84
	end
	for i, name in { "SackStorePrompt", "EatPrompt" } do
		local prompt = gameHUD:FindFirstChild(name)
		if prompt and prompt:IsA("TextLabel") then
			shell(prompt, false)
			prompt.FontFace = STYLE.BODY_FONT
			prompt.TextSize = CONFIG.HINT_TEXT_SIZE
			prompt.TextScaled = false
			prompt.TextWrapped = false
			prompt.TextColor3 = STYLE.ICE
			prompt.TextStrokeTransparency = 1
			prompt.AnchorPoint = Vector2.new(0, 0.5)
			prompt.Position = UDim2.new(0, 16, 0.5, (i - 1) * (CONFIG.HINT_HEIGHT + 8))
			prompt.Size = UDim2.fromOffset(210, CONFIG.HINT_HEIGHT)
		end
	end
end

function LunarControls.Cursor(button: TextButton, unlocked: boolean, inputHint: string)
	shell(button, not unlocked)
	button.Text = ""
	local pointer = icon(button, "LunarPointer", ASSETS.POINTER)
	pointer.Position = UDim2.new(0, 12, 0.5, -14)
	pointer.Size = UDim2.fromOffset(28, 28)
	pointer.ImageColor3 = if unlocked then STYLE.ICE else STYLE.CYAN
	local action = label(button, "LunarAction", if unlocked then "LOCK CURSOR" else "UNLOCK CURSOR", 14)
	action.Position = UDim2.fromOffset(52, 12)
	action.Size = UDim2.new(1, -62, 0, 20)
	action.TextXAlignment = Enum.TextXAlignment.Left
	local shortcut = label(button, "LunarShortcut", inputHint, 12)
	shortcut.Position = UDim2.fromOffset(52, 35)
	shortcut.Size = UDim2.new(1, -62, 0, 16)
	shortcut.TextXAlignment = Enum.TextXAlignment.Left
	shortcut.TextColor3 = STYLE.MUTED
end

local ACTION_ICONS = {
	["PICK UP"] = ASSETS.HAND,
	INTERACT = ASSETS.HAND,
	GRABBING = ASSETS.HAND,
	EAT = ASSETS.APPLE,
	RECHARGE = ASSETS.BATTERY,
	INSERT = ASSETS.INSERT,
	MINE = ASSETS.PICKAXE,
	SWING = ASSETS.KNIFE,
	STRIKE = ASSETS.PICKAXE,
	FIRE = ASSETS.RIFLE,
	SHOOT = ASSETS.RIFLE,
	STORE = ASSETS.STORE,
	SPRINT = ASSETS.SPRINT,
	DROP = ASSETS.DROP,
	["DROP LAST"] = ASSETS.DROP,
	["DROP ITEM"] = ASSETS.DROP,
}

function LunarControls.Action(button: GuiButton, text: string)
	local secondary = button:GetAttribute("LunarSecondary") == true or button.Name == "SprintButton"
	if button:IsA("TextButton") then
		button.Text = ""
	end
	if button:IsA("ImageButton") then
		button.ImageTransparency = 1
	end
	button:SetAttribute("LunarAction", text)
	local actionName = string.gsub(text, " %d+%%$", "")
	local art = icon(
		button,
		"LunarActionIcon",
		ACTION_ICONS[actionName] or (if text == "NO CHARGE" then ASSETS.RIFLE else ASSETS.HAND)
	)
	local pixels = if secondary then 22 else 32
	art.Size = UDim2.fromOffset(pixels, pixels)
	art.Position = UDim2.new(0.5, -pixels / 2, 0.17, 0)
	local copy = label(button, "LunarActionCopy", string.gsub(text, "DROP ", "DROP\n"), if secondary then 10 else 12)
	copy.Position = UDim2.fromScale(0.04, 0.59)
	copy.Size = UDim2.fromScale(0.92, 0.32)
	copy.TextWrapped = true
	copy.TextTruncate = Enum.TextTruncate.None
	local color = button:GetAttribute("LunarActionColor")
	if typeof(color) == "Color3" then
		art.ImageColor3 = color
		copy.TextColor3 = color
	end
end

function LunarControls.ActionState(button: GuiButton, color: Color3, enabled: boolean)
	button:SetAttribute("LunarActionColor", color)
	for _, name in { "LunarActionIcon", "LunarActionCopy" } do
		local child = button:FindFirstChild(name)
		if child and child:IsA("ImageLabel") then
			child.ImageColor3 = color
		end
		if child and child:IsA("TextLabel") then
			child.TextColor3 = color
		end
	end
	button.BackgroundColor3 = STYLE.NAVY
	button.BackgroundTransparency = if enabled then 0.08 else 0.35
end

return LunarControls
