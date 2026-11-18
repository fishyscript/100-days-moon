--!strict
-- Paints the fabricator menu v3 (FabricatorMenuLayout) from a snapshot built by
-- CraftingUIController: the resource bar, level tabs, the open level's cards, the details
-- card, Craft and Exit. Input comes back through the callbacks; rules stay in
-- FabricatorMenuRules and the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Crafting = require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING
local Config = Crafting.MENU
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local Layout = require(script.Parent.FabricatorMenuLayout)
local Reveal = require(script.Parent.FabricatorMenuReveal)
local GuidanceChevron = require(script.Parent.GuidanceChevron)

export type Snapshot = {
	levels: { Rules.Level },
	level: number,
	selectedRecipeId: string?,
	craftState: Rules.CraftState?,
	costs: { Rules.MaterialRow },
	resources: { Rules.ResourceRow },
	onboarding: boolean,
}
export type Callbacks = {
	selectLevel: (number) -> (),
	selectRecipe: (string) -> (),
	craft: () -> (),
	back: () -> (),
	reject: (string) -> (),
}
export type View = {
	Render: (self: View, snapshot: Snapshot) -> (),
	SetVisible: (self: View, visible: boolean, quiet: boolean?) -> (),
	Activate: (self: View, intent: string, id: (string | number)?) -> (),
	Reject: (self: View) -> (),
	Accept: (self: View) -> (),
	-- Points at what the selected recipe is missing (its first red cost row) once the menu is open.
	Spotlight: (self: View) -> (),
	Destroy: (self: View) -> (),
}
local MenuView = {}

local DIM_MARKS = { Lock = true, Stock = true, Owned = true, Tier = true }

-- Art that isn't made yet warns once per icon and falls back; it never errors.
local warnedIcons: { [string]: boolean } = {}
local function warnMissingIcon(kind: string, id: string): ()
	local key = kind .. "/" .. id
	if not warnedIcons[key] then
		warnedIcons[key] = true
		warn(`[FabricatorMenuView] No {kind} icon for {id}; using the fallback`)
	end
end
local function itemIcon(recipe: Rules.Recipe): string
	-- The colour item icons the hotbar shows; an item without one uses FALLBACK_ICON_ITEM_TYPE's.
	local icons: { [string]: string } = HUDConfig.HOTBAR.ITEM_ICONS
	local icon = icons[recipe.outputItemType]
	if icon == nil then
		warnMissingIcon("item", recipe.outputItemType)
	end
	return icon or icons[Config.UI.FALLBACK_ICON_ITEM_TYPE]
end
local function materialIcon(id: string): string
	local icons: { [string]: string } = Config.UI.ICONS.MATERIALS
	local icon = icons[id]
	if icon == nil then
		warnMissingIcon("material", id)
	end
	return icon or ""
end

function MenuView.new(layout: Layout.Layout, callbacks: Callbacks): View
	local gui = layout.gui
	assert(gui.Parent == Players.LocalPlayer:FindFirstChild("PlayerGui"), "Bind the PlayerGui runtime layout only")
	local ui, colors, copy = Config.UI, Config.UI.COLORS, Config.TEXT
	local motion = Reveal.new(gui, Config)
	local connections: { RBXScriptConnection } = {}
	local cards: { [string]: Layout.Card } = {}
	local resources: { [string]: Layout.Resource } = {}
	local costs: { [string]: Layout.Cost } = {}
	local current: Snapshot? = nil
	local visible, interactive, destroyed, opening = false, false, false, false
	local pendingRender = false
	local revision = 0
	local spotlightRevision = 0
	local spotlightPending = false
	-- True while the open reveal still slides the panels in; the spotlight waits for it, since
	-- its pointer is placed once from the target's on-screen position.
	local revealing = false
	local spotlightPointer: GuidanceChevron.Chevron? = nil
	local function stopSpotlight(): ()
		spotlightRevision += 1
		spotlightPending = false
		local pointer = spotlightPointer
		spotlightPointer = nil
		if pointer then
			GuidanceChevron.Destroy(pointer)
		end
	end
	-- The first short cost row names what is missing; with nothing short, Craft.
	local function spotlightTarget(): GuiObject
		if current then
			for _, material in current.costs do
				local row = costs[material.id]
				if not material.enough and row and row.root.Visible then
					return row.root
				end
			end
		end
		return layout.craft
	end
	-- The target flashes with the menu's own alpha pulse (it honours reduced motion and keeps
	-- the layout's colours), and a guidance chevron to its left points at it, then goes after
	-- POINTER_SECONDS.
	local function runSpotlight(): ()
		stopSpotlight()
		if destroyed or not visible then
			return
		end
		local target = spotlightTarget()
		local token = spotlightRevision
		local spot = Config.SPOTLIGHT
		local reduced = Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true
		for index = 0, spot.PULSE_REPEATS - 1 do
			task.delay(index * spot.PULSE_INTERVAL_SECONDS, function(): ()
				if token == spotlightRevision and not destroyed and visible then
					motion:Pulse(target, nil, spot.PULSE_SECONDS)
				end
			end)
		end
		local pointer = GuidanceChevron.new({
			name = spot.POINTER_NAME,
			size = spot.POINTER_SIZE_PIXELS,
			zIndex = spot.POINTER_Z_INDEX,
		})
		-- The art points right, at the target.
		pointer.arrow.Rotation = 0
		local beside = target.AbsolutePosition
			- gui.AbsolutePosition
			+ Vector2.new(-spot.POINTER_GAP_PIXELS - spot.POINTER_SIZE_PIXELS * 0.5, target.AbsoluteSize.Y * 0.5)
		pointer.root.Position = UDim2.fromOffset(beside.X, beside.Y)
		pointer.root.Parent = gui
		GuidanceChevron.SetNudging(pointer, not reduced)
		spotlightPointer = pointer
		task.delay(spot.POINTER_SECONDS, function(): ()
			if token == spotlightRevision then
				stopSpotlight()
			end
		end)
	end
	local pointers: { [InputObject]: Vector2 } = setmetatable({}, { __mode = "k" }) :: any
	local moved: { [InputObject]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local view: View
	local function hints(): ()
		layout.exitText.Text = Layout.InputLabel(UserInputService.PreferredInput, "EXIT", Config)
		local state = if current then current.craftState else nil
		layout.craftText.Text = if state and state.state ~= "Ready"
			then Layout.DisplayCopy(state.label)
			else Layout.InputLabel(UserInputService.PreferredInput, "CRAFT", Config)
	end
	local function paintButtons(): ()
		local state = if current then current.craftState else nil
		hints()
		layout.craft:SetAttribute("CraftState", if state then state.state else "")
		layout.craft.Interactable, layout.exit.Interactable = interactive and state ~= nil, interactive
		motion:CraftState(
			layout.craft,
			layout.craftText,
			state ~= nil and state.state == "Ready",
			state ~= nil and state.state == "RequestInFlight"
		)
		for _, tab in layout.tabs do
			tab.root.Interactable = interactive
		end
		for _, card in cards do
			card.root.Interactable = interactive
		end
	end
	local function bind(button: GuiButton, intent: string, id: (string | number)?, visual: GuiObject?): ()
		motion:BindButton(button, visual)
		table.insert(
			connections,
			button.InputBegan:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					pointers[input], moved[input] = Vector2.new(input.Position.X, input.Position.Y), false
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
	local function openLevel(snapshot: Snapshot): Rules.Level?
		for _, level in snapshot.levels do
			if level.level == snapshot.level then
				return level
			end
		end
		return nil
	end
	local function renderResources(snapshot: Snapshot): ()
		for _, row in resources do
			row.root.Visible = false
		end
		for index, resource in snapshot.resources do
			local row = resources[resource.id]
			if not row then
				row = layout.NewResource(resource.id)
				resources[resource.id] = row
			end
			row.root.Visible, row.root.LayoutOrder = true, index
			row.icon.Image = materialIcon(resource.id)
			-- An undiscovered material shows as a black silhouette, like the Index.
			row.icon.ImageColor3 = if resource.discovered then colors.WHITE else colors.BLACK
			row.name.Text = resource.name
			row.count.Text = tostring(resource.count)
		end
	end
	local function renderTabs(snapshot: Snapshot): ()
		for index, tab in layout.tabs do
			local level = snapshot.levels[index]
			local active = index == snapshot.level
			local locked = level == nil or not level.unlocked
			local count = if level then #level.rows else 0
			tab.root:SetAttribute("Locked", locked)
			tab.card.BackgroundColor3 = if active then colors.WHITE else colors.BLACK
			tab.card.BackgroundTransparency = if active then ui.ALPHA.ROW_SELECTED else ui.ALPHA.ROW_IDLE
			tab.stroke.Thickness = if active then ui.SELECTED_STROKE else ui.ROW_STROKE
			tab.stroke.Transparency = if active then 0 elseif locked then ui.ALPHA.FRAME_DIM else ui.ALPHA.FRAME
			tab.level.Text = string.format(copy.LEVEL_NAME, index)
			tab.sub.Text = if locked
				then copy.LEVEL_LOCKED
				elseif count == 1 then copy.LEVEL_ITEM
				else string.format(copy.LEVEL_ITEMS, count)
			local textColor = if active then colors.DARK else colors.WHITE
			tab.level.TextColor3, tab.sub.TextColor3 = textColor, textColor
			tab.level.TextTransparency = if locked and not active then ui.ALPHA.TEXT_DIM else 0
			tab.sub.TextTransparency = if active then 0 elseif locked then ui.ALPHA.TEXT_DIM else ui.ALPHA.TEXT_SOFT
			tab.dot.Visible = not locked and level ~= nil and level.readyCount > 0
			tab.lock.Visible = locked and not active
			tab.lock.ImageTransparency = ui.ALPHA.TEXT_DIM
		end
	end
	local function renderCards(snapshot: Snapshot, level: Rules.Level?): ()
		for _, card in cards do
			card.root.Visible = false
		end
		local locked = level == nil or not level.unlocked
		layout.gridTitle.Text = string.format(copy.GRID_TITLE, snapshot.level)
		layout.gridSub.Text = if locked
			then string.format(copy.GRID_SUBTITLE_LOCKED, snapshot.level)
			elseif snapshot.onboarding then copy.GRID_SUBTITLE_ONBOARDING
			else copy.GRID_SUBTITLE
		-- The largest level decides the columns, so cards keep one size across tabs.
		local most = 0
		for _, other in snapshot.levels do
			most = math.max(most, #other.rows)
		end
		layout.cardCount = most
		if level == nil then
			return
		end
		for index, item in level.rows do
			local id = item.recipe.id
			local card = cards[id]
			if not card then
				local created = layout.NewCard(id)
				cards[id] = created
				created.root:SetAttribute("RecipeId", id)
				bind(created.root, "Select", id, created.card)
				card = created
			end
			card.root.Visible, card.root.LayoutOrder = true, index
			card.root:SetAttribute("MarkKind", item.mark.kind)
			local active = id == snapshot.selectedRecipeId
			-- The selected card stays fully readable; its tag still says why it is unavailable.
			local dim = not active and DIM_MARKS[item.mark.kind] == true
			card.selected.Visible = active
			card.card.BackgroundColor3 = if active then colors.WHITE else colors.BLACK
			card.card.BackgroundTransparency = if active then ui.ALPHA.ROW_SELECTED else ui.ALPHA.ROW_IDLE
			card.stroke.Thickness = if active then ui.SELECTED_STROKE else ui.ROW_STROKE
			card.stroke.Transparency = if active then 0 elseif dim then ui.ALPHA.FRAME_DIM else ui.ALPHA.FRAME
			card.model.BackgroundColor3 = if active then colors.BLACK else colors.WHITE
			card.model.BackgroundTransparency = if active
				then ui.ALPHA.MODEL_SELECTED
				elseif dim then ui.ALPHA.MODEL_DIM
				else ui.ALPHA.MODEL_IDLE
			card.icon.Image = itemIcon(item.recipe)
			card.icon.ImageTransparency = if dim then ui.ALPHA.DISABLED else 0
			card.name.Text = copy.RECIPE_NAMES[id] or Layout.DisplayCopy(item.recipe.displayName)
			card.name.TextColor3 = if active then colors.DARK else colors.WHITE
			card.name.TextTransparency = if dim then ui.ALPHA.TEXT_DIM else 0
			card.dot.Visible = item.mark.kind == "Ready"
			local tagged = item.mark.kind ~= "Ready" and item.mark.kind ~= "None"
			card.tag.Visible = tagged
			card.tagText.Text = if tagged then Layout.DisplayCopy(item.mark.text) else ""
			card.tagText.TextColor3 = if item.mark.kind == "Stock" then colors.RED else colors.WHITE
		end
	end
	local function renderDetails(snapshot: Snapshot, level: Rules.Level?): ()
		local selected: Rules.Row? = nil
		if level then
			for _, row in level.rows do
				if row.recipe.id == snapshot.selectedRecipeId then
					selected = row
				end
			end
		end
		layout.details.Visible = selected ~= nil
		local recipe = if selected then selected.recipe else nil
		layout.title.Text = if recipe then string.upper(recipe.displayName) else ""
		layout.kind.Text = if recipe then string.upper(recipe.displayType) else ""
		layout.badgeText.Text = if recipe then string.format(copy.BADGE, recipe.requiredShieldLevel) else ""
		layout.icon.Image = if recipe then itemIcon(recipe) else ""
		layout.description.Text = if recipe then recipe.description else ""
		local remaining = if snapshot.craftState then math.max(0, snapshot.craftState.remainingStock) else 0
		local stockText = if snapshot.craftState then string.format(copy.STOCK_VALUE, remaining) else ""
		layout.stockValue.Text, layout.stockInline.Text = stockText, stockText
		layout.stockValue.TextColor3 = if snapshot.craftState and remaining <= 0
			then colors.STOCK_EMPTY
			else colors.DARK
		layout.stockInline.TextColor3 = if snapshot.craftState and remaining <= 0 then colors.RED else colors.WHITE
		for _, row in costs do
			row.root.Visible = false
		end
		for index, material in snapshot.costs do
			local row = costs[material.id]
			if not row then
				row = layout.NewCost(material.id)
				costs[material.id] = row
			end
			row.root.Visible, row.root.LayoutOrder = true, index
			row.root:SetAttribute("Enough", material.enough)
			local discovered = material.name ~= Crafting.UNDISCOVERED_MATERIAL_NAME
			row.icon.Image = materialIcon(material.id)
			row.icon.ImageColor3 = if discovered then colors.WHITE else colors.BLACK
			row.name.Text = material.name
			row.value.Text = string.format(copy.MATERIAL_VALUE, material.have, material.need)
			local color = if material.enough then colors.GREEN else colors.RED
			row.dot.ImageColor3, row.fill.BackgroundColor3 = color, color
			row.dot.Visible = discovered
			row.fill.Size = UDim2.fromScale(
				if discovered and material.need > 0 then math.clamp(material.have / material.need, 0, 1) else 0,
				1
			)
		end
	end
	local function repaint(): ()
		if current then
			local level = openLevel(current)
			renderResources(current)
			renderTabs(current)
			renderCards(current, level)
			renderDetails(current, level)
		end
		layout.Resize()
		paintButtons()
		motion:Rebase()
	end
	view = {
		Render = function(_self: View, snapshot: Snapshot): ()
			if destroyed then
				return
			end
			local changed = current ~= nil and current.selectedRecipeId ~= snapshot.selectedRecipeId
			local levelChanged = current ~= nil and current.level ~= snapshot.level
			if changed or levelChanged then
				-- The spotlight speaks for one recipe (a pick or a level switch moves it).
				stopSpotlight()
			end
			current = snapshot
			if opening and not interactive then
				pendingRender = true
				return
			end
			opening = false
			motion:Cancel()
			interactive = visible
			repaint()
			if levelChanged then
				layout.list.CanvasPosition = Vector2.zero
			end
			if changed then
				local selected = cards[snapshot.selectedRecipeId or ""]
				if visible and selected then
					motion:Select(selected.card, true)
				end
				layout.body.CanvasPosition = Vector2.zero
				if visible then
					motion:Details({ layout.body }, nil)
				end
			end
		end,
		Activate = function(self: View, intent: string, id: (string | number)?): ()
			if destroyed or not interactive then
				return
			end
			if intent == "Back" then
				interactive = false
				paintButtons()
				callbacks.back()
			elseif intent == "Level" and type(id) == "number" and layout.tabs[id] then
				callbacks.selectLevel(id)
			elseif intent == "Select" and type(id) == "string" then
				local card = cards[id]
				if card and card.root.Visible then
					callbacks.selectRecipe(id)
				end
			elseif intent == "Craft" then
				local state = if current then current.craftState else nil
				if not state or state.state == "RequestInFlight" then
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
		SetVisible = function(_self: View, enabled: boolean, quiet: boolean?): ()
			if destroyed or visible == enabled then
				return
			end
			visible, interactive, opening = enabled, false, enabled
			pendingRender = false
			revision += 1
			local token = revision
			motion:Cancel()
			repaint()
			local function isCurrent(): boolean
				return not destroyed and revision == token
			end
			revealing = enabled
			if enabled then
				gui.Enabled = true
				layout.list.CanvasPosition = Vector2.zero
				task.spawn(function()
					motion:Open(isCurrent, Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true, function()
						if pendingRender then
							pendingRender, opening = false, false
							motion:Cancel()
							repaint()
						end
						interactive = true
						paintButtons()
						if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
							local selected = cards[if current then current.selectedRecipeId or "" else ""]
							GuiService.SelectedObject = if selected then selected.root else layout.exit
						end
					end)
					revealing = false
					if isCurrent() and opening then
						opening = false
						motion:Cancel()
						repaint()
					end
					if isCurrent() and spotlightPending then
						runSpotlight()
					end
				end)
			else
				stopSpotlight()
				-- Opening keeps its authored hologram sound (CraftingUIController.syncSession).
				if not quiet then
					SoundCues.play("ui_close")
				end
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
		-- Every refusal lands here: a local not-ready press and a server reject.
		Reject = function(_self: View): ()
			if not destroyed then
				SoundCues.play("ui_error")
				motion:Feedback(layout.craftText, layout.craft)
			end
		end,
		Accept = function(_self: View): ()
			if not destroyed then
				SoundCues.play("ui_confirm")
				motion:Success(layout.craft)
			end
		end,
		Spotlight = function(_self: View): ()
			if destroyed or not visible then
				return
			end
			-- Wait until the open reveal has finished: the details card slides in last.
			if interactive and not revealing then
				runSpotlight()
			else
				spotlightPending = true
			end
		end,
		Destroy = function(_self: View): ()
			if destroyed then
				return
			end
			destroyed = true
			revision += 1
			stopSpotlight()
			for _, connection in connections do
				connection:Disconnect()
			end
			motion:Destroy()
			layout.Destroy()
		end,
	}
	bind(layout.craft, "Craft", nil, nil)
	bind(layout.exit, "Back", nil, nil)
	for index, tab in layout.tabs do
		bind(tab.root, "Level", index, tab.card)
	end
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local origin = pointers[input]
			if
				origin
				and (Vector2.new(input.Position.X, input.Position.Y) - origin).Magnitude > ui.TAP_MOVEMENT_PIXELS
			then
				moved[input] = true
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			-- Q / gamepad B remain owned by CraftingFlowController's exit action.
			if not processed and input.KeyCode == Config.CRAFT_KEY_CODE then
				view:Activate("Craft")
			end
		end)
	)
	local function settle(): ()
		if destroyed then
			return
		end
		motion:Cancel()
		opening, revealing = false, false
		interactive, gui.Enabled = visible, visible
		repaint()
		-- A cancelled reveal never reaches its ready callback; place the pointer here instead.
		if spotlightPending or spotlightPointer ~= nil then
			runSpotlight()
		end
	end
	table.insert(
		connections,
		UserInputService.WindowFocusReleased:Connect(function()
			for input in pointers do
				moved[input] = true
			end
			settle()
		end)
	)
	table.insert(
		connections,
		Players.LocalPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
			motion:SetReducedMotion(Players.LocalPlayer:GetAttribute("ReducedHudMotion") == true)
			settle()
		end)
	)
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(hints))
	layout.beforeResize = function(): ()
		opening, revealing = false, false
		motion:Cancel()
	end
	layout.afterResize = function(): ()
		pendingRender = false
		interactive, gui.Enabled = visible, visible
		repaint()
		-- The pointer sits in pixels beside its target, so a resize places it again.
		if spotlightPending or spotlightPointer ~= nil then
			runSpotlight()
		end
	end
	hints()
	return view
end
return MenuView
