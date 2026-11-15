--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local DropHintRules = require(ReplicatedStorage.Shared.Modules.DropHintRules)
local TitleCase = require(ReplicatedStorage.Shared.Modules.TitleCase)
local HotbarController = require(script.Parent.Parent.Parent.Controllers.HotbarController)
local HotbarItemPreview = require(script.Parent.Parent.HotbarItemPreview)
local HUDMotion = require(script.Parent.HUDMotion)
local GuidancePayoffs = require(ReplicatedStorage.Shared.UI.GuidancePayoffs)

type Controller = {
	GetRoot: () -> Frame?,
	IsGroupVisible: (HUDConfig.Group) -> boolean,
	RegisterPiece: (HUDConfig.Group, GuiObject, boolean?) -> () -> (),
	Changed: RBXScriptSignal,
}
type Slot = {
	button: ImageButton,
	icon: ImageLabel,
	number: TextLabel,
	preview: HotbarItemPreview.View,
	color: Color3,
	transparency: number,
	iconVisible: boolean,
	iconImage: string,
	numberZIndex: number,
	numberVisible: boolean,
	autoButtonColor: boolean,
	active: boolean,
	selectable: boolean,
	selected: boolean?,
	itemType: string?,
	seen: boolean,
	pressed: InputObject?,
}
type Style = { color: Color3, transparency: number }

local CONFIG = HUDConfig.HOTBAR
local ITEM_ICONS: { [string]: string } = CONFIG.ITEM_ICONS
local MOTION = HUDConfig.MOTION
local FEEDBACK = UIFeedbackConfig.HOTBAR
local localPlayer = Players.LocalPlayer
local HUDHotbar = {}

local topLevelNames: { [string]: boolean } = { [CONFIG.NAME] = true, [CONFIG.DROP_HOLDER_NAME] = true }
local dropPartNames: { [string]: boolean } = { [CONFIG.DROP_NAME] = true, [CONFIG.DROP_TEXT_NAME] = true }
local slotPartNames: { [string]: boolean } = {
	[CONFIG.BUTTON_NAME] = true,
	[CONFIG.ICON_NAME] = true,
	[CONFIG.NUMBER_NAME] = true,
}
for index = CONFIG.FIRST_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
	slotPartNames[string.format(CONFIG.SLOT_NAME_FORMAT, index)] = true
end

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function makeLabel(name: string, source: TextLabel, main: Frame): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Active = false
	label.Selectable = false
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.FontFace = source.FontFace
	label.TextColor3 = source.TextColor3
	label.TextTransparency = source.TextTransparency
	label.TextStrokeColor3 = source.TextStrokeColor3
	label.TextStrokeTransparency = source.TextStrokeTransparency
	label.TextScaled = source.TextScaled
	label.TextSize = source.TextSize
	label.Text = CONFIG.EMPTY_ITEM_TYPE
	label.ZIndex = source.ZIndex + CONFIG.CONTENT_ZINDEX_GAP
	label.Visible = false
	for _, child in source:GetChildren() do
		if child:IsA("UIStroke") or child:IsA("UITextSizeConstraint") then
			local decoration = (child :: Instance):Clone()
			decoration.Parent = label
		end
	end
	label.Parent = main
	return label
end

function HUDHotbar.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local hotbar: Frame? = nil
	local motion: HUDMotion.Motion? = nil
	local dropHolder: GuiObject? = nil
	local slots: { Slot } = {}
	local selectedStyle: Style? = nil
	local unselectedStyle: Style? = nil
	local detail: TextLabel? = nil
	local itemName: TextLabel? = nil
	local unregisterHotbar: (() -> ())? = nil
	local unregisterDetail: (() -> ())? = nil
	local unregisterName: (() -> ())? = nil
	local couldAnnounce = false
	local captionKey = CONFIG.EMPTY_ITEM_TYPE
	local captionRevision = 0
	local captionDelay: thread? = nil
	local captionFade: HUDMotion.Handle? = nil
	local captionMove: HUDMotion.Handle? = nil
	local captionPhase: HUDMotion.Handle? = nil
	local captionPosition: UDim2? = nil
	local detailText: string? = nil
	local detailFade: HUDMotion.Handle? = nil
	local generation = 0
	local renderQueued = false
	local bindQueued = false
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local bindingConnections: { RBXScriptConnection } = {}
	local render: () -> ()
	local reconcile: () -> ()

	local function hideCaption(): ()
		captionRevision += 1
		if captionPhase then
			captionPhase:Cancel()
			captionPhase = nil
		end
		if captionFade then
			captionFade:Cancel()
			captionFade = nil
		end
		if captionMove then
			captionMove:Cancel()
			captionMove = nil
		end
		if captionDelay then
			task.cancel(captionDelay)
			captionDelay = nil
		end
		if unregisterName then
			unregisterName()
			unregisterName = nil
		end
	end

	local function positionLabels(): ()
		local root = main
		local detailLabel = detail
		local nameLabel = itemName
		local drop = dropHolder
		if root == nil or detailLabel == nil or nameLabel == nil or drop == nil then
			return
		end
		local size = root.AbsoluteSize
		local origin = root.AbsolutePosition
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local equipped = localPlayer:GetAttribute(CONFIG.EQUIPPED_SLOT_ATTRIBUTE)
		local slot = if type(equipped) == "number" then slots[equipped] else nil
		if slot then
			local button = slot.button
			local height = button.AbsoluteSize.Y * CONFIG.DETAIL.HEIGHT_SCALE
			local bottom = button.AbsolutePosition.Y + button.AbsoluteSize.Y
			local y = bottom + CONFIG.DETAIL.GAP_PIXELS
			if y + height > origin.Y + size.Y then
				y = math.min(bottom - height * CONFIG.DETAIL.BOTTOM_OVERLAP_SCALE, origin.Y + size.Y - height)
			end
			detailLabel.Size =
				UDim2.fromScale(button.AbsoluteSize.X * CONFIG.DETAIL.WIDTH_SCALE / size.X, height / size.Y)
			detailLabel.Position = UDim2.fromScale(
				(button.AbsolutePosition.X + button.AbsoluteSize.X * 0.5 - origin.X) / size.X,
				(y - origin.Y) / size.Y
			)
		end
		nameLabel.AnchorPoint = Vector2.new(0.5, 1)
		nameLabel.Size = UDim2.fromScale(CONFIG.ITEM_NAME.WIDTH_SCALE, CONFIG.ITEM_NAME.HEIGHT_SCALE)
		local nextCaptionPosition = UDim2.fromScale(
			(drop.AbsolutePosition.X + drop.AbsoluteSize.X * 0.5 - origin.X) / size.X,
			(drop.AbsolutePosition.Y - CONFIG.ITEM_NAME.GAP_PIXELS - origin.Y) / size.Y
		)
		local previous = captionPosition
		if
			previous == nil
			or previous.X.Scale ~= nextCaptionPosition.X.Scale
			or previous.Y.Scale ~= nextCaptionPosition.Y.Scale
		then
			if captionMove then
				captionMove:Cancel()
				captionMove = nil
			end
			nameLabel.Position = nextCaptionPosition
		end
		captionPosition = nextCaptionPosition
	end

	local function updateCaption(slot: number?, itemType: string?): ()
		local label = itemName
		local animator = motion
		if label == nil or animator == nil then
			return
		end
		local key = if slot and itemType then `{slot}:{itemType}` else CONFIG.EMPTY_ITEM_TYPE
		if slot and itemType then
			label.Text = TitleCase.Convert(HotbarController.GetItemDisplayName(itemType, slot))
		end
		if key == captionKey then
			return
		end
		captionKey = key
		hideCaption()
		if slot == nil or itemType == nil then
			return
		end
		unregisterName = controller.RegisterPiece("itemName", label)
		local revision = captionRevision
		local position = captionPosition or label.Position
		animator:capture(label, { "Position" })
		animator:setFade(label, 1)
		label.Position = animator:offset(position, 0, MOTION.ITEM_NAME_IN.OFFSET)
		captionMove = animator:play(label, { Position = position }, "ITEM_NAME_IN")
		captionFade = animator:fade(label, 0, "ITEM_NAME_IN")
		-- Lifetime cannot depend on a fade's completion: a HUD visibility fade can
		-- supersede those transparency channels while this caption is entering.
		captionPhase = animator:after(MOTION.ITEM_NAME_IN.DURATION, function(): ()
			if not alive or revision ~= captionRevision then
				return
			end
			-- The reading hold is content lifetime, so reduced motion retains it.
			captionDelay = task.delay(MOTION.ITEM_NAME_HOLD_SECONDS, function(): ()
				if not alive or revision ~= captionRevision then
					return
				end
				captionDelay = nil
				captionFade = animator:fade(label, 1, "ITEM_NAME_OUT")
				captionPhase = animator:after(MOTION.ITEM_NAME_OUT.DURATION, function(): ()
					if alive and revision == captionRevision then
						hideCaption()
					end
				end)
			end)
		end)
	end

	render = function(): ()
		local selected = selectedStyle
		local unselected = unselectedStyle
		local label = detail
		local animator = motion
		if not alive or hotbar == nil or selected == nil or unselected == nil or label == nil or animator == nil then
			return
		end
		local equippedValue = localPlayer:GetAttribute(CONFIG.EQUIPPED_SLOT_ATTRIBUTE)
		local equipped = if type(equippedValue) == "number" then equippedValue else nil
		local itemValue = localPlayer:GetAttribute(CONFIG.EQUIPPED_ITEM_ATTRIBUTE)
		local itemType = if type(itemValue) == "string" and itemValue ~= CONFIG.EMPTY_ITEM_TYPE then itemValue else nil
		-- The first render after bind only records contents, and the fabricator menu owns
		-- its own collect cue. A rejoin restores the loadout in the same server step that
		-- sets RunParticipant, so with deferred signals both land in one render: announce
		-- only when the render before could announce too.
		local canAnnounce = localPlayer:GetAttribute("RunParticipant") == true
			and controller.IsGroupVisible("hotbar")
			and not HotbarController.IsInputLocked()
		local announceAdds = canAnnounce and couldAnnounce
		couldAnnounce = canAnnounce
		local added = false
		-- Slot numbers are keyboard hotkeys; on touch they only cover the item art.
		local touch = DropHintRules.ResolveInput(
			UserInputService.PreferredInput.Name,
			UserInputService:GetLastInputType().Name
		) == "Touch"
		for index, slot in slots do
			slot.number.Visible = slot.numberVisible and not touch
			local contents = HotbarController.GetSlotItemType(index)
			local isSelected = equipped == index
			local style = if isSelected then selected else unselected
			if slot.selected ~= isSelected then
				slot.selected = isSelected
				-- Group fades may supersede opacity without interrupting the selected color.
				animator:play(slot.button, { ImageColor3 = style.color }, "SLOT_STYLE")
				animator:play(slot.button, { ImageTransparency = style.transparency }, "SLOT_STYLE")
				if slot.pressed == nil then
					animator:play(
						animator:scale(slot.button),
						{ Scale = if isSelected then MOTION.SLOT_SELECT.SCALE else MOTION.SLOT_DESELECT.SCALE },
						if isSelected then "SLOT_SELECT" else "SLOT_DESELECT"
					)
				end
			end
			local acceptsInput = contents ~= nil and controller.IsGroupVisible("hotbar")
			slot.button.Active = acceptsInput
			slot.button.Selectable = acceptsInput
			-- The artist's ItemIcon shows the colour item icon when one exists; the 3D preview
			-- is only a fallback for item types that don't have an icon yet.
			local iconImage = if contents then ITEM_ICONS[contents] else nil
			slot.icon.Image = iconImage or slot.iconImage
			slot.icon.Visible = iconImage ~= nil
			HotbarItemPreview.Update(slot.preview, if iconImage then nil else contents, false)
			if contents ~= slot.itemType then
				added = added or (contents ~= nil and slot.seen)
				slot.itemType = contents
				local scale = animator:scale(if iconImage then slot.icon else slot.preview.viewport)
				animator:cancel(scale)
				scale.Scale = if contents ~= nil and not animator:isReduced() then MOTION.PREVIEW_POP.FROM_SCALE else 1
				if contents ~= nil then
					animator:play(scale, { Scale = 1 }, "PREVIEW_POP")
				end
			end
			slot.seen = true
		end
		if added and announceAdds and HotbarController.ClaimItemCue() then
			SoundCues.play("item_acquired")
		end
		-- Equipped attributes can replicate separately; wait for a matching occupied slot.
		local valid = equipped ~= nil
			and slots[equipped] ~= nil
			and itemType ~= nil
			and HotbarController.GetSlotItemType(equipped) == itemType
		local text = if valid and equipped then HotbarController.GetSlotDetail(equipped) else nil
		if text then
			label.Text = text
			if unregisterDetail == nil then
				-- This view positions and fades the label itself; a controller arrival would
				-- slide it back to the spot it had before positionLabels placed it.
				unregisterDetail = controller.RegisterPiece("hotbar", label, true)
			end
			if detailText ~= text then
				if detailFade then
					detailFade:Cancel()
				end
				animator:setFade(label, 1)
				detailFade = animator:fade(label, 0, "DETAIL_FADE")
				local scale = animator:scale(label)
				animator:cancel(scale)
				scale.Scale = 1
				animator:play(scale, { Scale = MOTION.DETAIL_BUMP.SCALE }, "DETAIL_BUMP")
			end
		elseif unregisterDetail then
			unregisterDetail()
			unregisterDetail = nil
		end
		detailText = text
		positionLabels()
		updateCaption(if valid then equipped else nil, if valid then itemType else nil)
	end

	local function queueRender(): ()
		if renderQueued or not alive then
			return
		end
		renderQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			renderQueued = false
			render()
		end)
	end

	local function unbind(): ()
		generation += 1
		renderQueued = false
		bindQueued = false
		disconnectAll(bindingConnections)
		hideCaption()
		captionKey = CONFIG.EMPTY_ITEM_TYPE
		if unregisterDetail then
			unregisterDetail()
			unregisterDetail = nil
		end
		if unregisterHotbar then
			unregisterHotbar()
			unregisterHotbar = nil
		end
		if motion then
			motion:destroy()
			motion = nil
		end
		detailText = nil
		detailFade = nil
		captionPosition = nil
		for _, slot in slots do
			HotbarItemPreview.Destroy(slot.preview)
			slot.button.ImageColor3 = slot.color
			slot.button.ImageTransparency = slot.transparency
			slot.button.AutoButtonColor = slot.autoButtonColor
			slot.button.Active = slot.active
			slot.button.Selectable = slot.selectable
			slot.icon.Visible = slot.iconVisible
			slot.icon.Image = slot.iconImage
			slot.number.ZIndex = slot.numberZIndex
			slot.number.Visible = slot.numberVisible
		end
		table.clear(slots)
		if detail then
			detail:Destroy()
			detail = nil
		end
		if itemName then
			itemName:Destroy()
			itemName = nil
		end
		hotbar = nil
		dropHolder = nil
		selectedStyle = nil
		unselectedStyle = nil
	end

	local function bind(root: Frame): ()
		local bar = root:FindFirstChild(CONFIG.NAME)
		local drop = root:FindFirstChild(CONFIG.DROP_HOLDER_NAME)
		local dropImage = if drop then drop:FindFirstChild(CONFIG.DROP_NAME) else nil
		local source = if dropImage then dropImage:FindFirstChild(CONFIG.DROP_TEXT_NAME) else nil
		if
			not bar
			or not bar:IsA("Frame")
			or not drop
			or not drop:IsA("GuiObject")
			or not source
			or not source:IsA("TextLabel")
		then
			return
		end
		local buttons: { ImageButton } = {}
		local icons: { ImageLabel } = {}
		local numbers: { TextLabel } = {}
		for index = CONFIG.FIRST_SLOT, GameConfig.LOADOUT.HOTBAR_SIZE do
			local holder = bar:FindFirstChild(string.format(CONFIG.SLOT_NAME_FORMAT, index))
			local button = if holder then holder:FindFirstChild(CONFIG.BUTTON_NAME) else nil
			local icon = if button then button:FindFirstChild(CONFIG.ICON_NAME) else nil
			local number = if button then button:FindFirstChild(CONFIG.NUMBER_NAME) else nil
			if
				not button
				or not button:IsA("ImageButton")
				or not icon
				or not icon:IsA("ImageLabel")
				or not number
				or not number:IsA("TextLabel")
			then
				return
			end
			buttons[index] = button
			icons[index] = icon
			numbers[index] = number
		end
		local selected = buttons[CONFIG.SELECTED_STYLE_SLOT]
		local unselected = buttons[CONFIG.UNSELECTED_STYLE_SLOT]
		selectedStyle = { color = selected.ImageColor3, transparency = selected.ImageTransparency }
		unselectedStyle = { color = unselected.ImageColor3, transparency = unselected.ImageTransparency }
		hotbar = bar
		dropHolder = drop
		local animator = HUDMotion.new(root, localPlayer)
		motion = animator
		for index, button in buttons do
			local icon = icons[index]
			local number = numbers[index]
			local preview = HotbarItemPreview.Create(button, queueRender)
			slots[index] = {
				button = button,
				icon = icon,
				number = number,
				preview = preview,
				color = button.ImageColor3,
				transparency = button.ImageTransparency,
				iconVisible = icon.Visible,
				iconImage = icon.Image,
				numberZIndex = number.ZIndex,
				numberVisible = number.Visible,
				autoButtonColor = button.AutoButtonColor,
				active = button.Active,
				selectable = button.Selectable,
				selected = nil,
				itemType = nil,
				seen = false,
				pressed = nil,
			}
			local slot = slots[index]
			icon.Visible = false
			number.ZIndex = math.max(number.ZIndex, preview.viewport.ZIndex + CONFIG.CONTENT_ZINDEX_GAP)
			button.AutoButtonColor = false
			table.insert(
				bindingConnections,
				button.InputBegan:Connect(function(input: InputObject): ()
					if
						(
							input.UserInputType == Enum.UserInputType.MouseButton1
							or input.UserInputType == Enum.UserInputType.Touch
						)
						and button.Active
						and controller.IsGroupVisible("hotbar")
					then
						slot.pressed = input
						-- A locked hotbar answers the tap with HotbarController's refusal cue instead.
						if not HotbarController.IsInputLocked() then
							SoundCues.play("ui_click", { pitch = FEEDBACK.SLOT_TAP_PITCH })
						end
						animator:play(animator:scale(button), { Scale = MOTION.SLOT_PRESS.SCALE }, "SLOT_PRESS")
					end
				end)
			)
			table.insert(
				bindingConnections,
				button.Activated:Connect(function(): ()
					if controller.IsGroupVisible("hotbar") then
						HotbarController.RequestEquip(index)
					end
				end)
			)
			table.insert(
				bindingConnections,
				button:GetPropertyChangedSignal("AbsolutePosition"):Connect(positionLabels)
			)
			table.insert(bindingConnections, button:GetPropertyChangedSignal("AbsoluteSize"):Connect(positionLabels))
		end
		table.insert(
			bindingConnections,
			UserInputService.InputEnded:Connect(function(input: InputObject): ()
				for _, slot in slots do
					if slot.pressed == input then
						slot.pressed = nil
						animator:play(
							animator:scale(slot.button),
							{ Scale = if slot.selected then MOTION.SLOT_SELECT.SCALE else MOTION.SLOT_DESELECT.SCALE },
							"SLOT_RELEASE"
						)
					end
				end
			end)
		)
		detail = makeLabel(CONFIG.DETAIL.NAME, numbers[CONFIG.FIRST_SLOT], root)
		itemName = makeLabel(CONFIG.ITEM_NAME.NAME, source, root)
		local positionSources: { GuiObject } = { root, drop }
		for _, object in positionSources do
			table.insert(
				bindingConnections,
				object:GetPropertyChangedSignal("AbsolutePosition"):Connect(positionLabels)
			)
			table.insert(bindingConnections, object:GetPropertyChangedSignal("AbsoluteSize"):Connect(positionLabels))
		end
		unregisterHotbar = controller.RegisterPiece("hotbar", bar)
		render()
	end

	local function structureChanged(instance: Instance): ()
		if bindQueued or not alive or not instance:IsA("GuiObject") then
			return
		end
		-- Only the hotbar's and drop hint's own artist pieces matter. Other views clone
		-- rows whose children reuse names like "T" and "Drop" elsewhere under Main.
		local root = main
		local top: Instance? = instance
		while top ~= nil and top.Parent ~= root do
			top = top.Parent
		end
		if top == nil or topLevelNames[top.Name] ~= true then
			return
		end
		local name = instance.Name
		local relevant = top == instance
			or (top.Name == CONFIG.NAME and slotPartNames[name] == true)
			or (top.Name == CONFIG.DROP_HOLDER_NAME and dropPartNames[name] == true)
		if not relevant then
			return
		end
		bindQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			bindQueued = false
			unbind()
			reconcile()
		end)
	end

	reconcile = function(): ()
		if not alive then
			return
		end
		local root = controller.GetRoot()
		if main ~= root then
			disconnectAll(rootConnections)
			unbind()
			main = root
			if root then
				table.insert(rootConnections, root.DescendantAdded:Connect(structureChanged))
				table.insert(rootConnections, root.DescendantRemoving:Connect(structureChanged))
			end
		end
		if hotbar == nil and root then
			bind(root)
		else
			render()
		end
	end

	table.insert(connections, controller.Changed:Connect(reconcile))
	table.insert(connections, HotbarController.Changed:Connect(render))
	table.insert(connections, UserInputService.LastInputTypeChanged:Connect(queueRender))
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(queueRender))
	-- The store-ore lesson's payoff bumps the bracelet's slot (DayOneLessons).
	local disconnectPayoffs = GuidancePayoffs.Connect(function(payoffId: string): ()
		local animator = motion
		local slot = slots[GameConfig.LOADOUT.STORAGE_SLOT]
		if
			not alive
			or animator == nil
			or animator:isReduced()
			or slot == nil
			or slot.pressed ~= nil
			or GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.BRACELET_SLOT_PAYOFFS[payoffId] ~= true
		then
			return
		end
		animator:play(animator:scale(slot.button), { Scale = MOTION.ATTENTION.SCALE }, "ATTENTION")
	end)
	reconcile()
	return function(): ()
		alive = false
		disconnectPayoffs()
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main = nil
	end
end

return HUDHotbar
