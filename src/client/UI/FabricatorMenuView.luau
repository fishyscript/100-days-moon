--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Config = require(ReplicatedStorage.Shared.Config.GameConfig).CRAFTING.MENU
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local Layout = require(script.Parent.FabricatorMenuLayout)
local Reveal = require(script.Parent.FabricatorMenuReveal)

export type Snapshot = {
	groups: { Rules.Group },
	selectedRecipeId: string?,
	craftState: Rules.CraftState?,
	materials: { Rules.MaterialRow },
	filter: string?,
}
export type Callbacks = {
	selectRecipe: (string) -> (),
	filter: (string) -> (),
	craft: () -> (),
	back: () -> (),
	reject: (string) -> (),
}
export type View = {
	Render: (self: View, snapshot: Snapshot) -> (),
	SetVisible: (self: View, visible: boolean, quiet: boolean?) -> (),
	Activate: (self: View, intent: string, recipeId: string?) -> (),
	Reject: (self: View) -> (),
	Accept: (self: View) -> (),
	Destroy: (self: View) -> (),
}
local MenuView = {}

function MenuView.new(layout: Layout.Layout, callbacks: Callbacks): View
	local gui = layout.gui
	assert(gui.Parent == Players.LocalPlayer:FindFirstChild("PlayerGui"), "Bind the PlayerGui runtime layout only")
	local colors, art = Config.UI.COLORS, Config.UI.ASSETS
	local motion = Reveal.new(gui, Config)
	local connections: { RBXScriptConnection } = {}
	local rows: { [string]: Layout.Item } = {}
	local headers: { [string]: Layout.Header } = {}
	local materials: { [string]: Layout.Material } = {}
	local current: Snapshot? = nil
	local visible, interactive, destroyed, opening = false, false, false, false
	local pendingRender = false
	local revision = 0
	local pointers: { [InputObject]: Vector2 } = setmetatable({}, { __mode = "k" }) :: any
	local moved: { [InputObject]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local view: View
	local function hints(): ()
		layout.backText.Text = Layout.InputLabel(UserInputService.PreferredInput, "BACK", Config)
		local state = if current then current.craftState else nil
		layout.craftText.Text = if state and state.state ~= "Ready"
			then Layout.DisplayCopy(state.label)
			else Layout.InputLabel(UserInputService.PreferredInput, "CRAFT", Config)
	end
	local function paintButton(): ()
		local state = if current then current.craftState else nil
		hints()
		layout.craft:SetAttribute("CraftState", if state then state.state else "")
		layout.craft.Interactable, layout.back.Interactable = interactive and state ~= nil, interactive
		motion:CraftState(
			layout.craft,
			layout.craftText,
			state ~= nil and state.state == "Ready",
			state ~= nil and state.state == "RequestInFlight"
		)
		for _, button in layout.filters do
			button.Interactable = interactive
		end
		for _, row in rows do
			row.root.Interactable = interactive
		end
	end
	local function bind(button: GuiButton, intent: string, id: string?, visual: GuiObject?): ()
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
	local function renderRows(snapshot: Snapshot): ()
		for _, row in rows do
			row.root.Visible = false
		end
		for _, header in headers do
			header.root.Visible = false
		end
		local order = 0
		for _, group in snapshot.groups do
			order += 1
			local header = headers[group.id]
			if not header then
				header = layout.NewHeader("Category_" .. group.id)
				headers[group.id] = header
			end
			header.root.Visible, header.root.LayoutOrder, header.text.Text =
				true, order, string.gsub(Layout.DisplayCopy(group.title), ".", "%0" .. Config.TEXT.HEADER_SPACING)
			header.root:SetAttribute("CategoryId", group.id)
			for _, item in group.rows do
				order += 1
				local id = item.recipe.id
				local row = rows[id]
				if not row then
					local created = layout.NewItem(id)
					rows[id] = created
					created.root:SetAttribute("RecipeId", id)
					bind(created.root, "Select", id, created.card)
					row = created
				end
				row.root.Visible, row.root.LayoutOrder = true, order
				row.root:SetAttribute("MarkKind", item.mark.kind)
				local active = id == snapshot.selectedRecipeId
				row.selected.Visible = active
				row.card.BackgroundColor3 = if active then colors.WHITE else colors.BLACK
				row.card.BackgroundTransparency = if active
					then Config.UI.ALPHA.ROW_SELECTED
					else Config.UI.ALPHA.ROW_IDLE
				row.stroke.Thickness = if active then Config.UI.SELECTED_STROKE else Config.UI.ROW_STROKE
				row.name.Text = Config.TEXT.RECIPE_NAMES[id] or item.recipe.displayName
				row.root:SetAttribute("DisplayName", row.name.Text)
				row.name.TextColor3, row.icon.ImageColor3 =
					if active then colors.DARK else colors.WHITE, if active then colors.DARK else colors.WHITE
				-- Recharge artwork has not been visually verified offline: use the approved bracelet fallback.
				row.icon.Image = if string.find(item.recipe.outputItemType, "OxygenCapacity", 1, true)
					then art.OXYGEN
					else HUDConfig.HOTBAR.ITEM_ICONS[item.recipe.outputItemType]
						or HUDConfig.HOTBAR.ITEM_ICONS.LunarBraceletT1
				-- The selected row stays fully readable; its mark still says why it is unavailable.
				local dim = if not active and (item.mark.kind == "Lock" or item.mark.kind == "Stock")
					then Config.UI.ALPHA.DISABLED
					else 0
				row.name.TextTransparency, row.icon.ImageTransparency = dim, dim
				row.stroke.Transparency = if active
					then 0
					elseif dim > 0 then Config.UI.ALPHA.FRAME_DIM
					else Config.UI.ALPHA.FRAME
				row.dot.Visible = item.mark.kind == "Ready"
				row.markText.Text = if item.mark.kind == "Ready"
					then ""
					else (if item.mark.kind == "Lock" then Config.TEXT.LOCK_PREFIX else "") .. Layout.DisplayCopy(
						item.mark.text
					)
				row.markText.TextTransparency = if item.mark.kind == "Lock" and not active
					then Config.UI.ALPHA.TEXT_SOFT
					else 0
				row.markText.TextColor3 = if item.mark.kind == "Stock"
					then colors.RED
					elseif active then colors.DARK
					else colors.WHITE
			end
		end
		for id, button in layout.filters do
			local active = id == (snapshot.filter or "ALL")
			local card = button:FindFirstChild("Card") :: Frame
			card.BackgroundColor3 = if active then colors.WHITE else colors.BLACK
			card.BackgroundTransparency = if active then Config.UI.ALPHA.ROW_SELECTED else Config.UI.ALPHA.ROW_IDLE;
			(card:FindFirstChildOfClass("UIStroke") :: UIStroke).Transparency = if active
				then 0
				else Config.UI.ALPHA.FRAME;
			(card:FindFirstChild("T") :: TextLabel).TextColor3 = if active then colors.DARK else colors.WHITE
		end
	end
	local function renderDetails(snapshot: Snapshot): ()
		local selected: Rules.Row? = nil
		for _, group in snapshot.groups do
			for _, row in group.rows do
				if row.recipe.id == snapshot.selectedRecipeId then
					selected = row
				end
			end
		end
		layout.title.Text = if selected then string.upper(selected.recipe.displayName) else ""
		layout.kind.Text = if selected then string.upper(selected.recipe.displayType) else ""
		layout.description.Text = if selected then selected.recipe.description else ""
		layout.stock.value.Text = if snapshot.craftState
			then string.format(Config.TEXT.STOCK_VALUE, math.max(0, snapshot.craftState.remainingStock))
			else ""
		layout.stock.value.TextColor3 = if snapshot.craftState and snapshot.craftState.remainingStock <= 0
			then colors.RED
			else colors.DARK
		layout.unlock.value.Text = if selected
			then string.format(Config.TEXT.UNLOCK_VALUE, selected.recipe.requiredShieldLevel)
			else ""
		layout.status.Text = if snapshot.craftState then snapshot.craftState.statusText else ""
		layout.statusDot.ImageColor3 = if snapshot.craftState and snapshot.craftState.state == "Ready"
			then colors.GREEN
			else colors.RED
		layout.statusDot.Visible = snapshot.craftState ~= nil
		for _, row in materials do
			row.root.Visible = false
		end
		for index, material in snapshot.materials do
			local row = materials[material.id]
			if not row then
				row = layout.NewMaterial("Material_" .. material.id)
				materials[material.id] = row
			end
			row.root.Visible, row.root.LayoutOrder = true, index
			row.root:SetAttribute("Enough", material.enough)
			row.name.Text = material.name
			row.value.Text = string.format(Config.TEXT.MATERIAL_VALUE, material.have, material.need)
			local color = if material.enough then colors.GREEN else colors.RED
			row.dot.ImageColor3, row.fill.BackgroundColor3 = color, color
			local discovered = material.name ~= "???"
			row.dot.Visible = discovered
			row.fill.Size = UDim2.fromScale(
				if discovered and material.need > 0 then math.clamp(material.have / material.need, 0, 1) else 0,
				1
			)
		end
	end
	local function repaint(): ()
		if current then
			renderRows(current)
			renderDetails(current)
		end
		layout.Resize()
		paintButton()
		hints()
		motion:Rebase()
	end
	view = {
		Render = function(_self: View, snapshot: Snapshot): ()
			if destroyed then
				return
			end
			local changed = current ~= nil and current.selectedRecipeId ~= snapshot.selectedRecipeId
			current = snapshot
			if opening and not interactive then
				pendingRender = true
				return
			end
			opening = false
			motion:Cancel()
			interactive = visible
			repaint()
			if changed then
				local selected = rows[snapshot.selectedRecipeId or ""]
				if visible and selected then
					motion:Select(selected.card, true)
				end
				layout.body.CanvasPosition = Vector2.zero
				if visible then
					motion:Details({ layout.top, layout.body }, nil)
				end
			end
		end,
		Activate = function(self: View, intent: string, id: string?): ()
			if destroyed or not interactive then
				return
			end
			if intent == "Back" then
				interactive = false
				paintButton()
				callbacks.back()
			elseif intent == "Filter" and id and layout.filters[id] then
				layout.list.CanvasPosition = Vector2.zero
				callbacks.filter(id)
			elseif intent == "Select" and id then
				local row = rows[id]
				if row and row.root.Visible then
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
						paintButton()
						if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
							GuiService.SelectedObject = layout.back
						end
					end)
					if isCurrent() and opening then
						opening = false
						motion:Cancel()
						repaint()
					end
				end)
			else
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
			layout.Destroy()
		end,
	}
	bind(layout.craft, "Craft", nil, nil)
	bind(layout.back, "Back", nil, nil)
	for id, button in layout.filters do
		bind(button, "Filter", id, button:FindFirstChild("Card") :: Frame)
	end
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local origin = pointers[input]
			if
				origin
				and (Vector2.new(input.Position.X, input.Position.Y) - origin).Magnitude
					> Config.UI.TAP_MOVEMENT_PIXELS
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
		opening = false
		interactive, gui.Enabled = visible, visible
		repaint()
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
		opening = false
		motion:Cancel()
	end
	layout.afterResize = function(): ()
		pendingRender = false
		interactive, gui.Enabled = visible, visible
		repaint()
	end
	hints()
	return view
end
return MenuView
