--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local Config = require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU
local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
local Reveal = require(script.Parent.FabricatorMenuReveal)

-- TODO(config): move these to CRAFTING.MENU.UI when GameConfig is free.
local MIN_TARGET_PIXELS = 44
local HEADER_HEIGHT_PIXELS = 24
local SHORT_SCREEN_PIXELS = 380
local DESCRIPTION_LINES = 3
local BODY_TEXT_PIXELS = 14
local TAP_MOVEMENT_PIXELS = 12
local STOCK_FORMAT = "Expedition stock: %d left"
local LOCK_PREFIX = "🔒 "
local LIST_TITLE = "FABRICATOR"
local LIST_SUBTITLE = "SELECT ITEM"
local DETAILS_TITLE = "MATERIALS"

export type Snapshot = {
	groups: { Rules.Group },
	selectedRecipeId: string?,
	craftState: Rules.CraftState?,
	materials: { Rules.MaterialRow },
}
export type Callbacks = {
	selectRecipe: (string) -> (),
	craft: () -> (),
	back: () -> (),
	reject: (string) -> (),
}
export type View = {
	Render: (self: View, snapshot: Snapshot) -> (),
	SetVisible: (self: View, visible: boolean) -> (),
	Activate: (self: View, intent: string, recipeId: string?) -> (),
	Reject: (self: View) -> (),
	Destroy: (self: View) -> (),
}
type RecipeRow = { root: GuiObject, holder: ImageLabel, hit: TextButton, mark: TextLabel, markColor: Color3 }
local MenuView = {}

local function node(parent: Instance, name: string, class: string): Instance
	local child = parent:FindFirstChild(name)
	assert(child and child:IsA(class), `[FabricatorMenuView] Missing {class} {parent:GetFullName()}.{name}`)
	return child
end

local function firstTemplate(parent: Instance, name: string): GuiObject
	local first: GuiObject? = nil
	for _, child in parent:GetChildren() do
		if child.Name == name and child:IsA("GuiObject") then
			first = first or child
			child.Visible = false
		end
	end
	return assert(first, `[FabricatorMenuView] Missing template {name}`)
end

local function label(parent: Instance, name: string): TextLabel
	return node(parent, name, "TextLabel") :: TextLabel
end

function MenuView.new(gui: ScreenGui, callbacks: Callbacks): View
	assert(gui.Parent == Players.LocalPlayer:FindFirstChild("PlayerGui"), "Bind the PlayerGui copy only")
	local classes = node(gui, "ClassesF", "GuiObject") :: GuiObject
	local perks = node(gui, "PerksF", "GuiObject") :: GuiObject
	local info = node(gui, "TopInfoH", "GuiObject") :: GuiObject
	local bottom = node(gui, "BottomButtons", "GuiObject") :: GuiObject
	local list = node(
		node(node(classes, "Holder", "GuiObject"), "ItemsHolder", "GuiObject"),
		"ScrollingFrame",
		"ScrollingFrame"
	) :: ScrollingFrame
	local perkHolder = node(perks, "Holder", "GuiObject")
	local top = node(perkHolder, "Top", "GuiObject") :: GuiObject
	local materialList =
		node(node(perkHolder, "ItemsHolder", "GuiObject"), "ScrollingFrame", "ScrollingFrame") :: ScrollingFrame
	local template = firstTemplate(list, "ClassTemp")
	local plus = firstTemplate(materialList, "PlusH")
	local minus = firstTemplate(materialList, "MinH")
	local buy = node(bottom, "BuyB", "ImageButton") :: ImageButton
	local back = node(bottom, "BackB", "ImageButton") :: ImageButton
	local buyText = label(buy, "T")
	local description = label(top, "T2")
	local title = label(node(info, "ClassH", "GuiObject"), "ClassT")
	local kind = label(info, "OwnedT")
	local stock = description:Clone()
	stock.Name = "ExpeditionStock"
	stock.Text = ""
	stock.Parent = top
	label(back, "T").Text = Config.TEXT.BACK
	local listTop = node(node(classes, "Holder", "GuiObject"), "Top", "GuiObject")
	label(listTop, "Classes").Text = LIST_TITLE
	label(listTop, "T2").Text = LIST_SUBTITLE
	label(top, "Classes").Text = DETAILS_TITLE
	local motion = Reveal.new(gui, Config)
	local connections: { RBXScriptConnection } = {}
	local created: { Instance } = { stock }
	local rows: { [string]: RecipeRow } = {}
	local headers: { [string]: TextLabel } = {}
	local materialRows: { GuiObject } = {}
	local current: Snapshot? = nil
	local selected: string? = nil
	local visible, interactive, destroyed, pendingDetails = false, false, false, false
	local revision = 0
	local descriptionPosition, descriptionSize = description.Position, description.Size
	local descriptionAnchor = description.AnchorPoint
	local descriptionTextSize = description.TextSize
	local listRowSize = template.Size
	local authoredButtons: { [GuiButton]: UDim2 } = { [buy] = buy.Size, [back] = back.Size }
	local targetConstraints: { [GuiObject]: UISizeConstraint } = {}
	local pointers: { [InputObject]: Vector2 } = setmetatable({}, { __mode = "k" }) :: any
	local moved: { [InputObject]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local view: View

	local function minimumHeight(object: GuiObject, size: UDim2): ()
		local parent = object.Parent
		if parent and parent:IsA("GuiObject") then
			local height = parent.AbsoluteSize.Y * size.Y.Scale + size.Y.Offset
			object.Size = UDim2.new(
				size.X.Scale,
				size.X.Offset,
				size.Y.Scale,
				size.Y.Offset + math.max(0, MIN_TARGET_PIXELS - height)
			)
		end
		local constraint: UISizeConstraint? = targetConstraints[object]
		if not constraint then
			local authored = object:FindFirstChildOfClass("UISizeConstraint")
			if authored then
				constraint = authored
			else
				local minimum = Instance.new("UISizeConstraint")
				minimum.Name = "FabricatorTouchMinimum"
				minimum.Parent = object
				table.insert(created, minimum)
				constraint = minimum
			end
			targetConstraints[object] = constraint
		end
		assert(constraint)
		-- A Size edit alone can be overridden by the authored aspect/layout.
		constraint.MaxSize = Vector2.new(constraint.MaxSize.X, math.max(MIN_TARGET_PIXELS, constraint.MaxSize.Y))
		constraint.MinSize = Vector2.new(constraint.MinSize.X, math.max(MIN_TARGET_PIXELS, constraint.MinSize.Y))
	end

	local function layoutDescription(text: string): ()
		local short = gui.AbsoluteSize.Y <= SHORT_SCREEN_PIXELS
		local textSize = if short then BODY_TEXT_PIXELS else math.max(BODY_TEXT_PIXELS, descriptionTextSize)
		local width = math.max(1, top.AbsoluteSize.X * descriptionSize.X.Scale + descriptionSize.X.Offset)
		local topY = top.AbsoluteSize.Y * descriptionPosition.Y.Scale
			+ descriptionPosition.Y.Offset
			- (top.AbsoluteSize.Y * descriptionSize.Y.Scale + descriptionSize.Y.Offset) * descriptionAnchor.Y
		local stockHeight = textSize
		local available = math.max(textSize, top.AbsoluteSize.Y - topY - stockHeight)
		local lines = if short then DESCRIPTION_LINES else math.max(1, math.floor(available / textSize))
		local height = math.min(available, lines * textSize)
		-- Clamp words before appending stock in its own cloned label. The stock
		-- never gets truncated together with a long localized description.
		local shown = text
		-- Labels authored with FontFace report Font = Unknown, which GetTextSize rejects.
		-- Those rely on TextTruncate.AtEnd (set below) instead of word-level trimming.
		local measurable = description.Font ~= Enum.Font.Unknown
		while
			measurable
			and #shown > 0
			and TextService:GetTextSize(shown, textSize, description.Font, Vector2.new(width, math.huge)).Y > height
		do
			local trimmed = string.match(string.gsub(shown, "…$", ""), "^(.*)%s+%S+$")
			if trimmed == nil then
				shown = "…"
				break
			end
			shown = trimmed .. "…"
		end
		description.AnchorPoint = Vector2.new(description.AnchorPoint.X, 0)
		description.Position = UDim2.new(descriptionPosition.X.Scale, descriptionPosition.X.Offset, 0, topY)
		description.Size = UDim2.new(descriptionSize.X.Scale, descriptionSize.X.Offset, 0, height)
		description.TextScaled = false
		description.TextWrapped = true
		description.TextSize = textSize
		description.TextTruncate = Enum.TextTruncate.AtEnd
		description.Text = shown
		stock.AnchorPoint = Vector2.new(description.AnchorPoint.X, 1)
		stock.Position = UDim2.new(descriptionPosition.X.Scale, descriptionPosition.X.Offset, 1, 0)
		stock.Size = UDim2.new(descriptionSize.X.Scale, descriptionSize.X.Offset, 0, stockHeight)
		stock.TextScaled = true
		stock.TextWrapped = false
	end

	local function selectedRow(snapshot: Snapshot): Rules.Row?
		for _, group in snapshot.groups do
			for _, row in group.rows do
				if row.recipe.id == snapshot.selectedRecipeId then
					return row
				end
			end
		end
		return nil
	end

	local function renderDetails(): ()
		local snapshot = current
		if snapshot == nil then
			return
		end
		local row = selectedRow(snapshot)
		title.Text = if row then row.recipe.displayName else ""
		kind.Text = if row then row.recipe.displayType else ""
		layoutDescription(if row then row.recipe.description else "")
		stock.Text = if snapshot.craftState then string.format(STOCK_FORMAT, snapshot.craftState.remainingStock) else ""
		for _, item in materialRows do
			motion:Forget(item)
			item:Destroy()
		end
		table.clear(materialRows)
		for index, material in snapshot.materials do
			local item = (if material.enough then plus else minus):Clone()
			item.Name = "Material_" .. material.id
			item:SetAttribute("MaterialId", material.id)
			item:SetAttribute("Enough", material.enough)
			item.LayoutOrder = index
			label(item, "T").Text = `{material.name}  {material.have} / {material.need}`
			item.Visible = true
			item.Parent = materialList
			table.insert(materialRows, item)
		end
		materialList.CanvasPosition = Vector2.zero
	end

	local function paintButton(): ()
		local state = if current then current.craftState else nil
		buyText.Text = if state then state.label else Config.TEXT.CRAFT
		buy:SetAttribute("CraftState", if state then state.state else "")
		-- Gray controls stay interactive so their rejection explains the block.
		buy.Interactable = interactive and state ~= nil
		back.Interactable = interactive
		motion:CraftState(
			buy,
			buyText,
			state ~= nil and state.state == "Ready",
			state ~= nil and state.state == "RequestInFlight"
		)
	end

	local function bind(button: GuiButton, intent: string, id: string?, visual: GuiObject?): ()
		button.AutoButtonColor = false
		button.Active = true
		button.Selectable = true
		motion:BindButton(button, visual)
		table.insert(
			connections,
			button.InputBegan:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					pointers[input] = Vector2.new(input.Position.X, input.Position.Y)
					moved[input] = false
				end
			end)
		)
		table.insert(
			connections,
			button.Activated:Connect(function(input: InputObject?)
				if input and moved[input] then
					return
				end
				view:Activate(intent, id)
			end)
		)
	end

	local function renderRows(snapshot: Snapshot): ()
		for _, row in rows do
			row.root.Visible = false
		end
		for _, header in headers do
			header.Visible = false
		end
		local order = 0
		for _, group in snapshot.groups do
			order += 1
			local header: TextLabel? = headers[group.id]
			if header == nil then
				local copy = label(node(template, "Holder", "ImageLabel"), "ClassNameT"):Clone() :: TextLabel
				copy.Name = "Category_" .. group.id
				copy.Size = UDim2.new(listRowSize.X.Scale, listRowSize.X.Offset, 0, HEADER_HEIGHT_PIXELS)
				copy.Parent = list
				headers[group.id] = copy
				table.insert(created, copy)
				header = copy
			end
			assert(header)
			header.Text, header.Visible, header.LayoutOrder = group.title, true, order
			header:SetAttribute("CategoryId", group.id)
			for _, item in group.rows do
				order += 1
				local id = item.recipe.id
				local row = rows[id]
				if row == nil then
					local root = template:Clone()
					root.Name = id
					root:SetAttribute("RecipeId", id)
					local holder = node(root, "Holder", "ImageLabel") :: ImageLabel
					for _, name in { "PriceH", "StockButton", "PlayerIcon" } do
						local decoration = holder:FindFirstChild(name)
						if decoration and decoration:IsA("GuiObject") then
							decoration.Visible = false
						end
					end
					label(holder, "ClassNameT").Text = item.recipe.displayName
					local hit = Instance.new("TextButton")
					hit.Name, hit.Text, hit.BackgroundTransparency = "SelectHit", "", 1
					hit.Size, hit.ZIndex = UDim2.fromScale(1, 1), holder.ZIndex + 1
					hit.Parent = root
					local mark = label(holder, "OwnedT")
					row = { root = root, holder = holder, hit = hit, mark = mark, markColor = mark.TextColor3 }
					rows[id] = row
					root.Parent = list
					table.insert(created, root)
					bind(hit, "Select", id, holder)
				end
				row.root.Visible, row.root.LayoutOrder = true, order
				minimumHeight(row.root, listRowSize)
				row.hit.Interactable = interactive
				local active = id == snapshot.selectedRecipeId
				row.holder.Image = (
					node(row.holder, if active then "Active" else "Default", "StringValue") :: StringValue
				).Value
				row.mark.Text = (if item.mark.kind == "Lock" then LOCK_PREFIX else "") .. item.mark.text
				row.mark.TextColor3 = if item.mark.kind == "Ready" then Config.COLORS.CRAFT_READY else row.markColor
				row.root:SetAttribute("MarkKind", item.mark.kind)
				motion:Select(row.holder, active)
			end
		end
	end

	view = {
		Render = function(_self: View, snapshot: Snapshot): ()
			if destroyed then
				return
			end
			local changed = selected ~= snapshot.selectedRecipeId
			selected, current = snapshot.selectedRecipeId, snapshot
			renderRows(snapshot)
			paintButton()
			if changed and visible then
				pendingDetails = true
				motion:Details({ info, description, stock, materialList }, function()
					pendingDetails = false
					renderDetails()
				end)
			elseif not pendingDetails then
				renderDetails()
			end
		end,
		Activate = function(self: View, intent: string, recipeId: string?): ()
			if destroyed or not interactive then
				return
			end
			if intent == "Back" then
				interactive = false
				paintButton()
				callbacks.back()
			elseif intent == "Select" and recipeId then
				local row = rows[recipeId]
				if row and row.root.Visible then
					callbacks.selectRecipe(recipeId)
				end
			elseif intent == "Craft" then
				local state = if current then current.craftState else nil
				if state == nil or state.state == "RequestInFlight" then
					return
				end
				if state.state == "Ready" then
					callbacks.craft()
				else
					self:Reject()
					if state.notification then
						callbacks.reject(state.notification)
					end
				end
			end
		end,
		SetVisible = function(_self: View, enabled: boolean): ()
			if destroyed or visible == enabled then
				return
			end
			visible = enabled
			interactive = false
			revision += 1
			local token = revision
			pendingDetails = false
			motion:Cancel()
			renderDetails()
			paintButton()
			local function isCurrent(): boolean
				return not destroyed and token == revision
			end
			if enabled then
				gui.Enabled = true
				list.CanvasPosition = Vector2.zero
				task.spawn(function()
					motion:Open(isCurrent, Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true, function()
						interactive = true
						if current then
							renderRows(current)
						end
						paintButton()
						if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
							GuiService.SelectedObject = back
						end
					end)
				end)
			else
				if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
					GuiService.SelectedObject = nil
				end
				task.spawn(function()
					motion:Close(isCurrent, Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true)
					if isCurrent() then
						gui.Enabled = false
						motion:Restore()
					end
				end)
			end
		end,
		Reject = function(_self: View): ()
			if not destroyed then
				motion:Feedback(buyText, buy)
			end
		end,
		Destroy = function(_self: View): ()
			if destroyed then
				return
			end
			destroyed = true
			revision += 1
			for _, connection in connections do
				connection:Disconnect()
			end
			motion:Destroy()
			for _, item in materialRows do
				item:Destroy()
			end
			for _, item in created do
				item:Destroy()
			end
		end,
	}
	for _, scrolling in { list, materialList } do
		scrolling.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scrolling.ScrollingDirection = Enum.ScrollingDirection.Y
		scrolling.ScrollingEnabled = true
		local layout = scrolling:FindFirstChildOfClass("UIListLayout")
		assert(layout, "Authored scrolling lists need UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
	end
	bind(buy, "Craft", nil, nil)
	bind(back, "Back", nil, nil)
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local origin = pointers[input]
			if
				origin
				and (Vector2.new(input.Position.X, input.Position.Y) - origin).Magnitude > TAP_MOVEMENT_PIXELS
			then
				moved[input] = true
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.WindowFocusReleased:Connect(function()
			for input in pointers do
				moved[input] = true
			end
			motion:Cancel()
			pendingDetails = false
			interactive = visible
			gui.Enabled = visible
			if current then
				renderRows(current)
			end
			renderDetails()
			paintButton()
		end)
	)
	table.insert(
		connections,
		Players.LocalPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
			pendingDetails = false
			motion:SetReducedMotion(Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true)
			interactive = visible
			gui.Enabled = visible
			if current then
				renderRows(current)
			end
			renderDetails()
			paintButton()
		end)
	)
	local function resize(): ()
		for button, size in authoredButtons do
			minimumHeight(button, size)
		end
		for _, row in rows do
			minimumHeight(row.root, listRowSize)
		end
		renderDetails()
	end
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))
	resize()
	gui.ResetOnSpawn = false
	return view
end

return MenuView
