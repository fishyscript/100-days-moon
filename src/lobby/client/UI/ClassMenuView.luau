--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

type Config = typeof(require(ReplicatedStorage.Shared.Config.ClassMenuConfig))
type ShopSnapshot = {
	ready: boolean,
	starDust: number,
	equippedClassId: string,
	ownedClassIds: { string },
	busy: boolean,
	message: string,
}

type ClassDefinition = {
	displayName: string,
	role: string,
	tagline: string,
	description: string,
	icon: string,
	cost: number,
	attributes: { [string]: number },
	startingItem: {
		name: string,
		description: string,
		icon: string,
	},
}

type RowView = {
	button: ImageButton,
	selected: Frame,
	unselected: Frame,
	selectedIcon: ImageLabel,
	unselectedIcon: ImageLabel,
}

export type View = {
	SetInteractive: (self: View, enabled: boolean) -> (),
	SetClass: (self: View, id: string) -> boolean,
	SetShopSnapshot: (self: View, snapshot: ShopSnapshot) -> (),
	Destroy: (self: View) -> (),
}

local ClassMenuView = {}

local function fail(message: string): never
	error(`[ClassMenuView] {message}`, 3)
end

local function expectFrame(parent: Instance, name: string): Frame
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Frame") then
		return fail(`{parent:GetFullName()}.{name} must be a Frame`)
	end
	return child
end

local function expectImageButton(parent: Instance, name: string): ImageButton
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("ImageButton") then
		return fail(`{parent:GetFullName()}.{name} must be an ImageButton`)
	end
	return child
end

local function expectTextButton(parent: Instance, name: string): TextButton
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextButton") then
		return fail(`{parent:GetFullName()}.{name} must be a TextButton`)
	end
	return child
end

local function expectTextLabel(parent: Instance, name: string): TextLabel
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextLabel") then
		return fail(`{parent:GetFullName()}.{name} must be a TextLabel`)
	end
	return child
end

local function expectImageLabel(parent: Instance, name: string): ImageLabel
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("ImageLabel") then
		return fail(`{parent:GetFullName()}.{name} must be an ImageLabel`)
	end
	return child
end

local function expectScrollingFrame(parent: Instance, name: string): ScrollingFrame
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("ScrollingFrame") then
		return fail(`{parent:GetFullName()}.{name} must be a ScrollingFrame`)
	end
	return child
end

local function getRowView(row: ImageButton): RowView
	local variants = expectFrame(row, "Variants")
	local selected = expectFrame(variants, "Selected")
	local unselected = expectFrame(variants, "Unselected")
	return {
		button = row,
		selected = selected,
		unselected = unselected,
		selectedIcon = expectImageLabel(selected, "Icon"),
		unselectedIcon = expectImageLabel(unselected, "Icon"),
	}
end

local function configureRowVariant(variant: Frame, definition: ClassDefinition, index: number)
	expectImageLabel(variant, "Icon").Image = definition.icon
	expectTextLabel(variant, "ClassName").Text = definition.displayName
	expectTextLabel(variant, "Role").Text = definition.role
	expectTextLabel(variant, "Index").Text = string.format("%02d", index)
end

local function setRowSelected(row: RowView, selected: boolean)
	row.selected.Visible = selected
	row.unselected.Visible = not selected
	row.button:SetAttribute("VisualState", if selected then "Selected" else "Unselected")
end

local function statDisplayName(statId: string): string
	local displayName = string.gsub(statId, "(%l)(%u)", "%1 %2")
	return string.upper(displayName)
end

function ClassMenuView.new(gui: SurfaceGui, config: Config, onClose: () -> (), onAction: ((string) -> ())?): View
	if config.STAT_MAXIMUM <= 0 then
		return fail("STAT_MAXIMUM must be positive")
	end
	if config.UI.STAT_TWEEN_SECONDS < 0 then
		return fail("UI.STAT_TWEEN_SECONDS cannot be negative")
	end
	if #config.ORDER == 0 then
		return fail("ORDER must contain at least one class")
	end

	local root = expectFrame(gui, "Root")
	local header = expectFrame(root, "Header")
	local closeButton = expectTextButton(header, "CloseButton")
	local balanceValue = expectTextLabel(header, "Balancevalue")
	local currencyName = expectTextLabel(header, "Currencyname")

	local listSection = expectFrame(root, "ClassListSection")
	local classCount = expectTextLabel(listSection, "Classcount")
	local listViewport = expectFrame(listSection, "ListViewport")
	local classList = expectScrollingFrame(listViewport, "ClassList")

	local details = expectFrame(root, "ClassDetails")
	local className = expectTextLabel(details, "Classname")
	local classRole = expectTextLabel(details, "Classrole")
	local classQuote = expectTextLabel(details, "Classquote")
	local description = expectTextLabel(details, "Description")
	local heroIcon = expectImageLabel(expectFrame(details, "HeroIconTile"), "ClassIcon")

	local startingItem = expectFrame(details, "StartingItem")
	local startingItemName = expectTextLabel(startingItem, "Startingitemname")
	local startingItemDescription = expectTextLabel(startingItem, "Startingitemdescription")
	local startingItemIcon = expectImageLabel(startingItem, "ItemIcon")

	local classStatus = expectFrame(details, "ClassStatus")
	local classPrice = expectTextLabel(classStatus, "Classprice")
	local statusCurrency = expectTextLabel(classStatus, "Currency")
	local status = expectTextLabel(classStatus, "Status")
	local attributes = expectFrame(details, "Attributes")

	local action = expectImageButton(expectFrame(root, "ActionSlot"), "PrimaryAction")
	local actionVariants = expectFrame(action, "Variants")
	local affordableAction = expectFrame(actionVariants, "Affordable")
	local unaffordableAction = expectFrame(actionVariants, "Unaffordable")
	local affordableLabel = expectTextLabel(affordableAction, "Label")
	local affordablePrice = expectTextLabel(affordableAction, "Price")
	local unaffordableLabel = expectTextLabel(unaffordableAction, "Label")
	local unaffordablePrice = expectTextLabel(unaffordableAction, "Price")

	local statRows: { [string]: Frame } = {}
	local statFillClips: { [string]: Frame } = {}
	for _, statId in config.STAT_ORDER do
		local existingStatRow: Frame? = statRows[statId]
		if existingStatRow ~= nil then
			return fail(`STAT_ORDER contains duplicate id {statId}`)
		end
		local statRow = expectFrame(attributes, statId)
		local track = expectFrame(statRow, "Track")
		statRows[statId] = statRow
		statFillClips[statId] = expectFrame(track, "FillClip")
		expectTextLabel(statRow, "Label")
		expectTextLabel(statRow, "ValueLabel")
	end

	local template: ImageButton? = nil
	local authoredRows: { [string]: ImageButton } = {}
	for _, child in classList:GetChildren() do
		if child:IsA("ImageButton") then
			template = template or child
			local classIdAttribute = child:GetAttribute("ClassId")
			local classId = if typeof(classIdAttribute) == "string" and classIdAttribute ~= ""
				then classIdAttribute
				else child.Name
			local existingAuthoredRow: ImageButton? = authoredRows[classId]
			if existingAuthoredRow ~= nil then
				return fail(`ClassList contains duplicate ClassId {classId}`)
			end
			authoredRows[classId] = child
		end
	end
	if template == nil then
		return fail("ClassList must contain an authored ImageButton row")
	end

	local rows: { [string]: RowView } = {}
	local usedButtons: { [ImageButton]: boolean } = {}
	local clonedRows: { ImageButton } = {}
	local seenClassIds: { [string]: boolean } = {}
	for index, classId in config.ORDER do
		if seenClassIds[classId] then
			return fail(`ORDER contains duplicate class id {classId}`)
		end
		seenClassIds[classId] = true

		local definition = config.DEFINITIONS[classId]
		if definition == nil then
			return fail(`DEFINITIONS is missing class id {classId}`)
		end

		local existingRow: ImageButton? = authoredRows[classId]
		local row: ImageButton
		if existingRow == nil then
			row = template:Clone()
			row.Name = classId
			row.Parent = classList
			table.insert(clonedRows, row)
		else
			row = existingRow
		end
		row.Name = classId
		row.LayoutOrder = index
		row.Visible = true
		row:SetAttribute("ClassId", classId)
		local rowView = getRowView(row)
		configureRowVariant(rowView.selected, definition, index)
		configureRowVariant(rowView.unselected, definition, index)
		setRowSelected(rowView, false)
		rows[classId] = rowView
		usedButtons[row] = true
	end

	for _, child in classList:GetChildren() do
		if child:IsA("ImageButton") and not usedButtons[child] then
			child.Visible = false
			child.Active = false
			child.Interactable = false
			child.Selectable = false
		end
	end

	classCount.Text = string.format("%02d", #config.ORDER)
	balanceValue.Text = "—"
	action.Active = false
	action.Interactable = false
	action.Selectable = false
	closeButton.Active = true
	closeButton.Interactable = true
	closeButton.Selectable = true

	local connections: { RBXScriptConnection } = {}
	local labelDefaults: { [TextLabel]: { size: UDim2, position: UDim2, textSize: number, wrapped: boolean, scaled: boolean } } =
		{}
	local function mobileLabel(label: TextLabel, textSize: number, size: UDim2, position: UDim2?)
		local original = labelDefaults[label]
		if not original then
			original = {
				size = label.Size,
				position = label.Position,
				textSize = label.TextSize,
				wrapped = label.TextWrapped,
				scaled = label.TextScaled,
			}
			labelDefaults[label] = original
		end
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		label.Size = if touch then size else original.size
		label.Position = if touch and position then position else original.position
		label.TextSize = if touch then textSize else original.textSize
		label.TextScaled = if touch then false else original.scaled
		label.TextWrapped = if touch then true else original.wrapped
	end
	local function updateTouchTypography()
		for _, row in rows do
			for _, variant in { row.selected, row.unselected } do
				mobileLabel(
					expectTextLabel(variant, "ClassName"),
					config.UI.TOUCH_ROW_NAME_SIZE,
					UDim2.fromOffset(258, 40),
					UDim2.fromOffset(96, 12)
				)
				mobileLabel(
					expectTextLabel(variant, "Role"),
					config.UI.TOUCH_ROW_ROLE_SIZE,
					UDim2.fromOffset(258, 32),
					UDim2.fromOffset(96, 54)
				)
			end
		end
		mobileLabel(className, config.UI.TOUCH_DETAIL_NAME_SIZE, UDim2.fromOffset(570, 51))
		mobileLabel(classRole, config.UI.TOUCH_DETAIL_ROLE_SIZE, UDim2.fromOffset(570, 31))
		mobileLabel(classQuote, classQuote.TextSize, UDim2.fromOffset(570, 24), UDim2.fromOffset(118, 144))
		mobileLabel(description, config.UI.TOUCH_DESCRIPTION_SIZE, UDim2.fromOffset(694, 112))
		for _, statId in config.STAT_ORDER do
			local label = expectTextLabel(statRows[statId], "Label")
			mobileLabel(label, config.UI.TOUCH_STAT_SIZE, UDim2.fromOffset(240, 32), UDim2.fromOffset(43, 0))
			if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
				label.TextScaled = true
				local constraint = label:FindFirstChildWhichIsA("UITextSizeConstraint")
				if not constraint then
					local created = Instance.new("UITextSizeConstraint")
					created.Parent = label
					constraint = created
				end
				(constraint :: UITextSizeConstraint).MaxTextSize = config.UI.TOUCH_STAT_SIZE
			end
		end
	end
	updateTouchTypography()
	table.insert(
		connections,
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateTouchTypography)
	)
	local activeStatTweens: { [Frame]: Tween } = {}
	local statTweenConnections: { [Frame]: RBXScriptConnection } = {}
	local statTargets: { [Frame]: UDim2 } = {}
	local interactive = false
	local destroyed = false
	local selectedId = config.DEFAULT_CLASS_ID
	local hasExplicitSelection = false
	local receivedReadySnapshot = false
	local shop: ShopSnapshot = {
		ready = false,
		starDust = 0,
		equippedClassId = "",
		ownedClassIds = {},
		busy = false,
		message = "",
	}
	local canAct = false
	local pressTween: Tween? = nil
	local pressRevision = 0
	local clickScale = action:FindFirstChild("ClickScale") :: UIScale
	assert(clickScale and clickScale:IsA("UIScale"), "PrimaryAction.ClickScale must be a UIScale")

	local function renderShop()
		for classId, row in rows do
			local ownershipState = if shop.ready and shop.equippedClassId == classId
				then "Equipped"
				elseif shop.ready and table.find(shop.ownedClassIds, classId) ~= nil then "Owned"
				else "Locked"
			local color = config.UI.CLASS_ICON_COLORS[ownershipState]
			row.selectedIcon.ImageColor3 = color
			row.unselectedIcon.ImageColor3 = color
			row.button:SetAttribute("OwnershipState", ownershipState)
			if classId == selectedId then
				heroIcon.ImageColor3 = color
			end
		end
		local definition = config.DEFINITIONS[selectedId]
		local owned = table.find(shop.ownedClassIds, selectedId) ~= nil
		local equipped = shop.equippedClassId == selectedId
		local canAfford = shop.starDust >= definition.cost
		local label = if not shop.ready
			then "LOADING"
			elseif shop.busy then "SAVING"
			elseif equipped then "EQUIPPED"
			elseif owned then "EQUIP CLASS"
			elseif canAfford then "UNLOCK CLASS"
			else "NOT ENOUGH STARDUST"
		canAct = shop.ready and not shop.busy and not equipped and (owned or canAfford) and onAction ~= nil
		action.Active = interactive and canAct
		action.Interactable = interactive and canAct
		action.Selectable = interactive and canAct
		local blue = shop.ready and not shop.busy and (owned or canAfford)
		affordableAction.Visible = blue
		unaffordableAction.Visible = not blue
		affordableLabel.Text = label
		unaffordableLabel.Text = label
		local showPrice = shop.ready and not owned and not shop.busy
		for _, variant in { affordableAction, unaffordableAction } do
			for _, name in { "Price", "CurrencyIcon", "PriceDivider" } do
				local ornament = variant:FindFirstChild(name)
				if ornament and ornament:IsA("GuiObject") then
					ornament.Visible = showPrice
				end
			end
		end
		affordablePrice.Text = tostring(definition.cost)
		unaffordablePrice.Text = tostring(definition.cost)
		balanceValue.Text = if shop.ready then tostring(shop.starDust) else "—"
		classPrice.Text = if owned then "OWNED" else tostring(definition.cost)
		statusCurrency.Text = if owned then "" else currencyName.Text
		status.Text = if shop.message ~= ""
			then shop.message
			elseif equipped then "EQUIPPED FOR NEXT RUN"
			elseif owned then "READY TO EQUIP"
			else "PERMANENT UNLOCK"
		action:SetAttribute("ClassId", selectedId)
		action:SetAttribute("DisplayedCost", definition.cost)
		action:SetAttribute("VisualState", if blue then "Affordable" else "Unaffordable")
		action:SetAttribute("ActionState", label)
		gui:SetAttribute("EquippedClassId", shop.equippedClassId)
	end

	local function animatePress()
		pressRevision += 1
		local token = pressRevision
		if pressTween then
			pressTween:Cancel()
		end
		if Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true then
			clickScale.Scale = 1
			return
		end
		local pressInTween = TweenService:Create(
			clickScale,
			TweenInfo.new(config.UI.PRESS_IN_SECONDS),
			{ Scale = config.UI.PRESS_SCALE }
		)
		pressTween = pressInTween
		pressInTween:Play()
		task.delay(config.UI.PRESS_IN_SECONDS, function()
			if destroyed or token ~= pressRevision then
				return
			end
			local pressOutTween =
				TweenService:Create(clickScale, TweenInfo.new(config.UI.PRESS_OUT_SECONDS), { Scale = 1 })
			pressTween = pressOutTween
			pressOutTween:Play()
		end)
	end

	local function stopStatTween(fillClip: Frame)
		local completionConnection: RBXScriptConnection? = statTweenConnections[fillClip]
		if completionConnection ~= nil then
			statTweenConnections[fillClip] = nil
			completionConnection:Disconnect()
		end
		local tween: Tween? = activeStatTweens[fillClip]
		if tween ~= nil then
			activeStatTweens[fillClip] = nil
			tween:Cancel()
		end
	end

	local function setStatFill(fillClip: Frame, target: UDim2)
		stopStatTween(fillClip)
		statTargets[fillClip] = target
		if Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true or config.UI.STAT_TWEEN_SECONDS == 0 then
			fillClip.Size = target
			statTargets[fillClip] = nil
			return
		end

		local tween = TweenService:Create(
			fillClip,
			TweenInfo.new(config.UI.STAT_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = target }
		)
		activeStatTweens[fillClip] = tween
		statTweenConnections[fillClip] = tween.Completed:Connect(function()
			if activeStatTweens[fillClip] ~= tween then
				return
			end
			activeStatTweens[fillClip] = nil
			statTargets[fillClip] = nil
			local completionConnection: RBXScriptConnection? = statTweenConnections[fillClip]
			statTweenConnections[fillClip] = nil
			if completionConnection ~= nil then
				completionConnection:Disconnect()
			end
		end)
		tween:Play()
	end

	local function setClass(id: string, explicit: boolean): boolean
		if destroyed then
			return false
		end

		local definition = config.DEFINITIONS[id]
		local selectedRow = rows[id]
		if definition == nil or selectedRow == nil then
			return false
		end

		for classId, row in rows do
			setRowSelected(row, classId == id)
		end

		className.Text = definition.displayName
		classRole.Text = definition.role
		classQuote.Text = definition.tagline
		description.Text = definition.description
		heroIcon.Image = definition.icon
		startingItemName.Text = definition.startingItem.name
		startingItemDescription.Text = definition.startingItem.description
		startingItemIcon.Image = definition.startingItem.icon

		selectedId = id
		if explicit then
			hasExplicitSelection = true
		end
		renderShop()

		for _, statId in config.STAT_ORDER do
			local value = definition.attributes[statId]
			if value == nil then
				return fail(`Class {id} is missing attribute {statId}`)
			end
			local statRow = statRows[statId]
			local fillClip = statFillClips[statId]
			expectTextLabel(statRow, "Label").Text = statDisplayName(statId)
			expectTextLabel(statRow, "ValueLabel").Text = tostring(value)
			statRow:SetAttribute("Value", value)
			statRow:SetAttribute("Maximum", config.STAT_MAXIMUM)
			setStatFill(fillClip, UDim2.fromScale(math.clamp(value / config.STAT_MAXIMUM, 0, 1), 1))
		end

		gui:SetAttribute("SelectedClassId", id)
		return true
	end

	local view: View
	view = {
		SetInteractive = function(_self: View, enabled: boolean)
			if destroyed then
				return
			end
			interactive = enabled
			renderShop()
			classList.ScrollingEnabled = enabled
			classList.Active = enabled
			for _, row in rows do
				row.button.Active = enabled
				row.button.Interactable = enabled
				row.button.Selectable = enabled
			end
		end,
		SetShopSnapshot = function(_self: View, snapshot: ShopSnapshot)
			if destroyed then
				return
			end
			shop = snapshot
			local selectSavedClass = snapshot.ready and not receivedReadySnapshot and not hasExplicitSelection
			if snapshot.ready then
				receivedReadySnapshot = true
			end
			if selectSavedClass and setClass(snapshot.equippedClassId, false) then
				return
			end
			renderShop()
		end,
		SetClass = function(_self: View, id: string): boolean
			return setClass(id, true)
		end,
		Destroy = function(self: View)
			if destroyed then
				return
			end
			self:SetInteractive(false)
			destroyed = true
			pressRevision += 1
			if pressTween then
				pressTween:Cancel()
			end
			clickScale.Scale = 1
			closeButton.Active = false
			closeButton.Interactable = false
			closeButton.Selectable = false
			for fillClip in activeStatTweens do
				stopStatTween(fillClip)
			end
			for fillClip, completionConnection in statTweenConnections do
				statTweenConnections[fillClip] = nil
				completionConnection:Disconnect()
			end
			table.clear(statTargets)
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			for _, row in clonedRows do
				row:Destroy()
			end
			table.clear(clonedRows)
		end,
	}
	table.insert(
		connections,
		action.Activated:Connect(function()
			if interactive and canAct and not destroyed and onAction then
				animatePress()
				onAction(selectedId)
			end
		end)
	)

	for classId, row in rows do
		table.insert(
			connections,
			row.button.Activated:Connect(function()
				if interactive and not destroyed then
					view:SetClass(classId)
				end
			end)
		)
	end
	table.insert(
		connections,
		closeButton.Activated:Connect(function()
			if not destroyed then
				onClose()
			end
		end)
	)
	table.insert(
		connections,
		Players.LocalPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
			if destroyed or Players.LocalPlayer:GetAttribute("ReducedHudMotion") ~= true then
				return
			end
			for fillClip, target in statTargets do
				stopStatTween(fillClip)
				fillClip.Size = target
				statTargets[fillClip] = nil
			end
		end)
	)

	view:SetInteractive(false)
	if not setClass(config.DEFAULT_CLASS_ID, false) then
		view:Destroy()
		return fail(`DEFAULT_CLASS_ID {config.DEFAULT_CLASS_ID} is not configured`)
	end
	return view
end

return ClassMenuView
