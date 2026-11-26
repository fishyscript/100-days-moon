--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local DropHintRules = require(ReplicatedStorage.Shared.Modules.DropHintRules)
local CameraModeController = require(script.Parent.Parent.Parent.Controllers.CameraModeController)

type Controller = {
	GetRoot: () -> Frame?,
	RegisterPiece: (HUDConfig.Group, GuiObject) -> () -> (),
	Changed: RBXScriptSignal,
}
type ShortcutRow = { image: ImageLabel, index: number }

local CONFIG = HUDConfig.HINTS
local ATTRIBUTES = HUDConfig.ATTRIBUTES
local DROP = HUDConfig.HOTBAR
local LABELS = CONFIG.LABELS
local localPlayer = Players.LocalPlayer
local HUDHints = {}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function hintText(key: Enum.KeyCode, label: string): string
	return string.format(CONFIG.TEXT_FORMAT, key.Name, label)
end

local function cursorHintText(): string
	return string.format(
		CONFIG.TEXT_FORMAT,
		string.format(CONFIG.CURSOR_TOGGLE_KEYS_FORMAT, GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE.Name),
		if CameraModeController.IsCursorUnlocked() then LABELS.CURSOR_LOCK else LABELS.CURSOR_UNLOCK
	)
end

local function shortcutTexts(): { string }
	return {
		cursorHintText(),
		hintText(GameConfig.SACK.STORE_KEY_CODE, LABELS.STORE),
		hintText(GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE, LABELS.EAT),
		hintText(HUDConfig.GUIDE_KEY_CODE, LABELS.GUIDE),
	}
end

local function dropKind(): DropHintRules.Kind?
	return DropHintRules.GetDropKind({
		runState = Workspace:GetAttribute(ATTRIBUTES.RUN_STATE),
		runParticipant = localPlayer:GetAttribute(ATTRIBUTES.RUN_PARTICIPANT),
		isAlive = localPlayer:GetAttribute(ATTRIBUTES.IS_ALIVE),
		craftingActive = localPlayer:GetAttribute(ATTRIBUTES.CRAFTING_ACTIVE),
		craftingPresentation = localPlayer:GetAttribute(ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE),
		equippedItemType = localPlayer:GetAttribute(CONFIG.ATTRIBUTES.EQUIPPED_ITEM),
		sackCount = localPlayer:GetAttribute(CONFIG.ATTRIBUTES.SACK_COUNT),
	})
end

function HUDHints.Start(controller: Controller): () -> ()
	local alive = true
	local main: Frame? = nil
	local bound = false
	local shortcuts: Frame? = nil
	local dropHolder: Frame? = nil
	local dropLabel: TextLabel? = nil
	local shortcutLabels: { TextLabel } = {}
	local originalTexts: { [TextLabel]: string } = {}
	local originalSizes: { [GuiObject]: UDim2 } = {}
	local boundParts: { [Instance]: boolean } = {}
	local unregisterHints: (() -> ())? = nil
	local unregisterDrop: (() -> ())? = nil
	local generation = 0
	local bindQueued = false
	local renderQueued = false
	local connections: { RBXScriptConnection } = {}
	local rootConnections: { RBXScriptConnection } = {}
	local bindingConnections: { RBXScriptConnection } = {}
	local reconcile: () -> ()
	local queueBind: () -> ()

	local function render(): ()
		if not alive then
			return
		end
		local keyboard = DropHintRules.ResolveInput(
			UserInputService.PreferredInput.Name,
			UserInputService:GetLastInputType().Name
		) == "Keyboard"
		local texts = shortcutTexts()
		if #shortcutLabels == #texts then
			for index, label in shortcutLabels do
				label.Text = texts[index]
			end
		end
		local holder = shortcuts
		if holder and keyboard and #shortcutLabels == #texts then
			if unregisterHints == nil then
				unregisterHints = controller.RegisterPiece("hints", holder)
			end
		else
			if unregisterHints then
				unregisterHints()
				unregisterHints = nil
			end
		end
		local drop, label = dropHolder, dropLabel
		local kind = dropKind()
		if drop and label and keyboard and kind ~= nil then
			-- F both stores and takes out of the bracelet (SackInputRules); Q still drops tools.
			label.Text = if kind == "Sack"
				then hintText(GameConfig.SACK.STORE_KEY_CODE, LABELS.DROP_LAST)
				else hintText(GameConfig.LOADOUT.DROP_KEY_CODE, LABELS.DROP_ITEM)
			if unregisterDrop == nil then
				unregisterDrop = controller.RegisterPiece("drop", drop)
			end
		else
			if unregisterDrop then
				unregisterDrop()
				unregisterDrop = nil
			end
		end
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
		bindQueued, renderQueued = false, false
		disconnectAll(bindingConnections)
		if unregisterHints then
			unregisterHints()
			unregisterHints = nil
		end
		if unregisterDrop then
			unregisterDrop()
			unregisterDrop = nil
		end
		if shortcuts then
			shortcuts.Visible = false
		end
		if dropHolder then
			dropHolder.Visible = false
		end
		for label, text in originalTexts do
			label.Text = text
		end
		table.clear(originalTexts)
		for row, size in originalSizes do
			row.Size = size
		end
		table.clear(originalSizes)
		table.clear(shortcutLabels)
		table.clear(boundParts)
		shortcuts, dropHolder, dropLabel = nil, nil, nil
		bound = false
	end

	local function capture(label: TextLabel): ()
		originalTexts[label] = label.Text
		boundParts[label] = true
	end

	local function bind(root: Frame): ()
		bound = true
		local candidate = root:FindFirstChild(CONFIG.SHORTCUTS_NAME)
		if candidate and candidate:IsA("Frame") then
			shortcuts = candidate
			boundParts[candidate] = true
			candidate.Visible = false
			local rows: { ShortcutRow } = {}
			for index, child in candidate:GetChildren() do
				if child.Name == CONFIG.ROW_NAME and child:IsA("ImageLabel") then
					table.insert(rows, { image = child, index = index })
				end
			end
			table.sort(rows, function(a: ShortcutRow, b: ShortcutRow): boolean
				if a.image.LayoutOrder == b.image.LayoutOrder then
					return a.index < b.index
				end
				return a.image.LayoutOrder < b.image.LayoutOrder
			end)
			for _, row in rows do
				local image = row.image
				boundParts[image] = true
				-- The artist sized these for a phone-height screen; they only show for keyboard
				-- players, so draw them larger. Text is TextScaled and grows with the row.
				local size = image.Size
				originalSizes[image] = size
				image.Size = UDim2.new(
					size.X.Scale * CONFIG.ROW_SCALE,
					size.X.Offset,
					size.Y.Scale * CONFIG.ROW_SCALE,
					size.Y.Offset
				)
				table.insert(bindingConnections, image:GetPropertyChangedSignal("LayoutOrder"):Connect(queueBind))
				local label = image:FindFirstChild(CONFIG.TEXT_NAME)
				if label and label:IsA("TextLabel") then
					capture(label)
					table.insert(shortcutLabels, label)
				end
			end
		end
		local drop = root:FindFirstChild(DROP.DROP_HOLDER_NAME)
		if drop and drop:IsA("Frame") then
			dropHolder = drop
			boundParts[drop] = true
			drop.Visible = false
			local image = drop:FindFirstChild(DROP.DROP_NAME)
			local label = if image then image:FindFirstChild(DROP.DROP_TEXT_NAME) else nil
			if image then
				boundParts[image] = true
			end
			if label and label:IsA("TextLabel") then
				dropLabel = label
				capture(label)
			end
		end
		render()
	end

	queueBind = function(): ()
		if bindQueued or not alive then
			return
		end
		bindQueued = true
		local revision = generation
		task.defer(function(): ()
			if not alive or revision ~= generation then
				return
			end
			unbind()
			reconcile()
		end)
	end

	local function structureChanged(instance: Instance): ()
		local parent = instance.Parent
		local relevant = boundParts[instance] == true
			or (parent == main and (instance.Name == CONFIG.SHORTCUTS_NAME or instance.Name == DROP.DROP_HOLDER_NAME))
			or (parent == shortcuts and instance.Name == CONFIG.ROW_NAME)
			or (parent == dropHolder and instance.Name == DROP.DROP_NAME)
			or (
				parent ~= nil
				and (
					(
						parent.Parent == shortcuts
						and parent.Name == CONFIG.ROW_NAME
						and instance.Name == CONFIG.TEXT_NAME
					)
					or (
						parent.Parent == dropHolder
						and parent.Name == DROP.DROP_NAME
						and instance.Name == DROP.DROP_TEXT_NAME
					)
				)
			)
		if relevant then
			queueBind()
		end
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
		if not bound and root then
			bind(root)
		else
			render()
		end
	end

	for _, attribute in
		{
			ATTRIBUTES.RUN_PARTICIPANT,
			ATTRIBUTES.IS_ALIVE,
			ATTRIBUTES.CRAFTING_ACTIVE,
			ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE,
			CONFIG.ATTRIBUTES.EQUIPPED_ITEM,
			CONFIG.ATTRIBUTES.SACK_COUNT,
		}
	do
		table.insert(connections, localPlayer:GetAttributeChangedSignal(attribute):Connect(queueRender))
	end
	table.insert(connections, Workspace:GetAttributeChangedSignal(ATTRIBUTES.RUN_STATE):Connect(queueRender))
	table.insert(connections, UserInputService.LastInputTypeChanged:Connect(queueRender))
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(queueRender))
	table.insert(connections, CameraModeController.CursorStateChanged:Connect(queueRender))
	table.insert(connections, controller.Changed:Connect(reconcile))
	reconcile()
	return function(): ()
		alive = false
		disconnectAll(connections)
		disconnectAll(rootConnections)
		unbind()
		main = nil
	end
end

return HUDHints
