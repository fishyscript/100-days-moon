--!strict
-- Production regions are injected by run-hints-tests.mjs into the existing engine doubles.
do
	local GameConfig = table.clone(GameConfig)
	GameConfig.CAMERA = table.clone(GameConfig.CAMERA)
	GameConfig.FOUNDATION = {
		TUTORIAL = { CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME = "GuidanceEnabled" },
		HUD = { PRIMARY_TEXT_COLOR = Color3.fromRGB(255, 255, 255) },
	}
	local localPlayer = Instance.new("Player")
	local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
	local UserInputService = Instance.new("UserInputService")
	UserInputService.MouseEnabled = true
	UserInputService.KeyboardEnabled = true
	UserInputService.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
	local focusedTextBox: any = nil
	UserInputService.GetFocusedTextBox = function(): any
		return focusedTextBox
	end
	local GuiService = { MenuIsOpen = false }
	local cursorStateChanged = Instance.new("BindableEvent")
	local CameraModeController: any = { CursorStateChanged = cursorStateChanged.Event }
	local cursorUnlocked, publishedCursorUnlocked = false, false
	local hudPanelOpen = false
	local appliedFirstPerson, externalCameraActive = true, false
	local customCursorVisible, savedMouseIconEnabled = false, true
	local toggleButton, toggleStroke, modeGui: any = nil, nil, nil
	local toggleContentScale, toggleTextConstraint: any = nil, nil
	local CURSOR_TOGGLE_CONFIG = GameConfig.CAMERA.CURSOR_TOGGLE
	local CURSOR_LOCKED_COLOR, CURSOR_UNLOCKED_COLOR = {}, {}
	local ACCENT_COLOR, INACTIVE_STROKE_COLOR = {}, {}
	local VisualSystem = {
		ApplyFoundationPanelStyle = function(): ()
			error("Disabled cursor must not create Foundation artwork")
		end,
	}
	local LunarControls = {
		Cursor = function(): ()
			error("Disabled cursor must not create Lunar artwork")
		end,
	}
	local function isSpectating(): boolean
		return false
	end
	local function updateToggleLayout(): () end
	-- LOAD_CAMERA_POINTER
	-- LOAD_CAMERA_UPDATE
	-- LOAD_CAMERA_TOGGLE
	-- LOAD_CAMERA_CREATE
	-- LOAD_CAMERA_API
	createTemporaryToggle()
	local button = playerGui:FindFirstChild("CursorLockGui"):FindFirstChild("CursorLockButton")
	expect(button == toggleButton and button:IsA("GuiButton"), "Actual cursor factory retains GuiButton")
	expect(button.Visible, "Invisible cursor surface remains Visible for Modal")
	expect(
		button.BackgroundTransparency == 1 and button.TextTransparency == 1,
		"Old cursor surface is fully transparent"
	)
	expect(button.TextStrokeTransparency == 1 and button.Text == "", "Old cursor text/stroke hidden")
	expect(not button.Active and not button.Selectable and not button.Interactable, "Modal surface is noninteractive")
	expect(button.Activated:Count() == 0, "Disabled legacy button has no click action")
	for _, descendant in button:GetDescendants() do
		expect(
			not descendant:IsA("GuiObject") and not descendant:IsA("UIStroke"),
			"Disabled cursor has no visual descendants"
		)
	end
	local changes = {}
	CameraModeController.CursorStateChanged:Connect(function(unlocked: boolean): ()
		table.insert(changes, unlocked)
	end)
	CameraModeController.SetCursorUnlocked(true)
	expect(
		CameraModeController.IsCursorUnlocked() and CameraModeController.IsGameplayCursorReleased(),
		"Real cursor API reports unlock"
	)
	expect(button.Modal and button.Visible, "Unlocked state preserves Modal on visible GuiButton")
	expect(UserInputService.MouseBehavior == Enum.MouseBehavior.Default, "Unlocked state frees mouse behavior")
	expect(#changes == 1 and changes[1] == true, "Cursor signal publishes unlocked boolean")
	CameraModeController.SetCursorUnlocked(true)
	updateButton()
	expect(#changes == 1, "Unchanged cursor state does not emit")
	CameraModeController.SetCursorUnlocked(false)
	expect(
		not button.Modal and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter,
		"Lock restores mouse lock"
	)
	expect(#changes == 2 and changes[2] == false, "Cursor signal publishes locked boolean")
	local binding: any = nil
	local TOGGLE_ACTION_NAME = "ToggleCursorLock"
	local ContextActionService = {
		BindAction = function(_self: any, name: string, callback: any, touch: boolean, ...: any): ()
			binding = { name = name, callback = callback, touch = touch, inputs = { ... } }
		end,
	}
	-- A non-default key demonstrates that the real binder reads configuration.
	GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE = Enum.KeyCode.H
	-- LOAD_CAMERA_BIND
	expect(
		binding.name == TOGGLE_ACTION_NAME and not binding.touch,
		"Real cursor action registration remains desktop-only"
	)
	expect(#binding.inputs == 2 and binding.inputs[1] == Enum.KeyCode.H, "Cursor binding follows configured key")
	expect(binding.inputs[2] == Enum.UserInputType.MouseButton3, "Middle mouse remains bound alongside configured key")
	local keyboard = { UserInputType = Enum.UserInputType.Keyboard }
	local middleMouse = { UserInputType = Enum.UserInputType.MouseButton3 }
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, keyboard)
	expect(
		button.Visible and button.Modal and CameraModeController.IsCursorUnlocked(),
		"Keyboard action still releases cursor"
	)
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.End, keyboard)
	expect(CameraModeController.IsCursorUnlocked(), "Key end does not double toggle")
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, middleMouse)
	expect(not CameraModeController.IsCursorUnlocked() and not button.Modal, "Middle mouse still toggles cursor lock")
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, middleMouse)
	expect(
		button.Visible and button.Modal and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"Middle mouse unlock still frees mouse through a visible Modal button"
	)
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, middleMouse)
	local beforePanelChanges = #changes
	CameraModeController.SetHudPanelOpen(true)
	expect(
		CameraModeController.IsCursorUnlocked() and CameraModeController.IsGameplayCursorReleased(),
		"Open panel publishes effective cursor release"
	)
	expect(
		button.Modal and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"Panel keeps camera stand-in Modal and mouse unlocked"
	)
	expect(#changes == beforePanelChanges + 1 and changes[#changes] == true, "Panel release notifies cursor hints")
	expect(button:GetAttribute("CursorUnlocked") == true, "Camera attributes agree with panel cursor state")
	CameraModeController.SetHudPanelOpen(true)
	expect(#changes == beforePanelChanges + 1, "Repeated open panel state does not duplicate cursor event")
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, keyboard)
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, middleMouse)
	expect(
		CameraModeController.IsCursorUnlocked() and not cursorUnlocked,
		"V and MMB preserve prior manual lock while panel is open"
	)
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	applyCursorState()
	expect(
		UserInputService.MouseBehavior == Enum.MouseBehavior.Default and button.Modal,
		"Camera render refresh cannot relock open panel"
	)
	UserInputService.PreferredInput = Enum.PreferredInput.Touch
	applyCursorState()
	expect(
		UserInputService.MouseBehavior == Enum.MouseBehavior.Default and button.Modal,
		"Touch preference cannot relock a pointer while panel Modal is open"
	)
	UserInputService.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
	customCursorVisible = true
	applyCursorState()
	expect(
		not UserInputService.MouseIconEnabled and CameraModeController.IsGameplayCursorReleased(),
		"Panel keeps existing custom cursor active without duplicate system icon"
	)
	customCursorVisible = false
	applyCursorState()
	expect(UserInputService.MouseIconEnabled, "Panel shows system mouse when custom cursor is unavailable")
	CameraModeController.SetHudPanelOpen(false)
	expect(not CameraModeController.IsCursorUnlocked() and not button.Modal, "Panel close restores prior manual lock")
	expect(
		UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter and changes[#changes] == false,
		"Panel close restores mouse behavior and cursor hint state"
	)
	CameraModeController.SetCursorUnlocked(true)
	local unlockedChanges = #changes
	CameraModeController.SetHudPanelOpen(true)
	binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, middleMouse)
	CameraModeController.SetHudPanelOpen(false)
	expect(
		cursorUnlocked and CameraModeController.IsCursorUnlocked() and button.Modal,
		"Closing panel preserves pre-existing manual unlock"
	)
	expect(#changes == unlockedChanges, "Panel round trip with manual unlock does not misreport cursor changes")
	CameraModeController.SetCursorUnlocked(false)
	focusedTextBox = {}
	expect(
		binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, keyboard) == Enum.ContextActionResult.Pass,
		"TextBox retains keyboard input"
	)
	expect(not CameraModeController.IsCursorUnlocked(), "Typing does not unlock cursor")
	externalCameraActive = true
	expect(
		binding.callback(TOGGLE_ACTION_NAME, Enum.UserInputState.Begin, middleMouse) == Enum.ContextActionResult.Sink,
		"External camera retains toggle lock"
	)
	CameraModeController.SetCursorUnlocked(true)
	expect(button.Visible and button.Modal, "Explicit external-camera unlock retains visible Modal")
	externalCameraActive = false
	appliedFirstPerson = false
	CameraModeController.SetCursorUnlocked(true)
	expect(
		not CameraModeController.IsCursorUnlocked() and not button.Modal,
		"Unavailable gameplay camera cannot remain unlocked"
	)
	CameraModeController.SetHudPanelOpen(true)
	expect(
		button.Modal and CameraModeController.IsGameplayCursorReleased(),
		"Spectator panel still frees a pointer without first-person camera"
	)
	CameraModeController.SetHudPanelOpen(false)
	expect(
		not button.Modal and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"Spectator panel close restores normal third-person pointer"
	)
	appliedFirstPerson = true
	GuiService.MenuIsOpen = true
	applyCursorState()
	expect(
		button.Visible and button.Modal and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"Roblox menu still frees mouse"
	)
	playerGui:Destroy()
end

do
	local HUDConfig = { LEGACY_ENABLED = table.clone(HUDConfig.LEGACY_ENABLED) }
	local localPlayer = Instance.new("Player")
	local workspace = Instance.new("Workspace")
	localPlayer:SetAttribute("IsAlive", true)
	workspace:SetAttribute("RunState", "Active")
	local gameHud = Instance.new("ScreenGui")
	local sackStorePrompt = child(gameHud, "TextLabel", "SackStorePrompt")
	local eatPrompt = child(gameHud, "TextLabel", "EatPrompt")
	local dragControls = child(gameHud, "Frame", "DragControls")
	local touchButton = child(dragControls, "TextButton", "StoreButton")
	touchButton.Active = true
	local target = Instance.new("Part")
	local activeDraggedItem, hoveredWorldItem = nil, target
	local pendingDraggedItem = nil
	local dragUsesTouch, endingDrag = false, false
	local CONTEXT_KEY_CODE = GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE
	local function isDesktopPointerAvailable(): boolean
		return true
	end
	local function isCraftingOutputInteractionActive(): boolean
		return false
	end
	local function isReservedCraftedOutput(_item: any): boolean
		return false
	end
	local function isCraftingActive(): boolean
		return false
	end
	local function isSackEquipped(): boolean
		return true
	end
	local function isStorable(_item: any): boolean
		return true
	end
	local function isLoadoutPickup(_item: any): boolean
		return false
	end
	local function isConsumable(_item: any): boolean
		return true
	end
	local function getRechargeAmount(_item: any): number?
		return nil
	end
	local InteractionController = {
		_getStoreActionText = function(_item: any): (string, boolean)
			return "STORE", true
		end,
		_canUseUpgradeItem = function(_item: any): boolean
			return false
		end,
		_getPickupBlockedText = function(_item: any): string?
			return nil
		end,
		_getUpgradeRequirementText = function(_item: any): string?
			return nil
		end,
		_getUpgradeActionText = function(_item: any): string
			return "USE"
		end,
	}
	local function setSackStorePromptVisible(visible: boolean): ()
		sackStorePrompt.Visible = visible
	end
	local function setEatPromptVisible(visible: boolean): ()
		eatPrompt.Visible = visible
	end
	-- LOAD_INTERACTION_PROMPTS
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	expect(not sackStorePrompt.Visible and not eatPrompt.Visible, "Real desktop updaters hide both legacy prompts")
	expect(
		gameHud:FindFirstChild("SackStorePrompt") == sackStorePrompt
			and gameHud:FindFirstChild("EatPrompt") == eatPrompt,
		"Prompt objects remain for dependent controllers"
	)
	expect(
		dragControls.Visible and touchButton.Visible and touchButton.Active,
		"Desktop gate leaves retained touch controls untouched"
	)
	HUDConfig.LEGACY_ENABLED.DESKTOP_PROMPTS = true
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	expect(sackStorePrompt.Visible and eatPrompt.Visible, "Production predicates otherwise allow both prompt fixtures")
	expect(
		string.find(sackStorePrompt.Text, GameConfig.SACK.STORE_KEY_CODE.Name, 1, true) ~= nil,
		"Existing store action still uses configured key"
	)
	expect(
		string.find(eatPrompt.Text, CONTEXT_KEY_CODE.Name, 1, true) ~= nil,
		"Existing eat action still uses context key"
	)
	HUDConfig.LEGACY_ENABLED.DESKTOP_PROMPTS = false
	updateDesktopStorePrompt()
	updateDesktopEatPrompt()
	expect(
		not sackStorePrompt.Visible and not eatPrompt.Visible,
		"Disabled flag suppresses eligible existing prompts again"
	)
	gameHud:Destroy()
end
