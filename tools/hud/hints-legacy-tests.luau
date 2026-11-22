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
	local panelOpen, resultsOpen = false, false
	local hudPanelOpen = false
	-- The dev panel's cursor claim (docs/specs/dev-panel.md), in the copied API region.
	local devPanelOpen = false
	local appliedFirstPerson, externalCameraActive = true, false
	local activeCinematicCamera: any = nil
	local customCursorVisible, savedMouseIconEnabled = false, true
	local toggleButton, modeGui: any = nil, nil
	local CURSOR_TOGGLE_CONFIG = GameConfig.CAMERA.CURSOR_TOGGLE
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
	CameraModeController.SetResultsOpen(true)
	CameraModeController.SetHudPanelOpen(false)
	expect(
		CameraModeController.IsCursorUnlocked() and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"Results keep the cursor free when HUDPanels closes its panels"
	)
	CameraModeController.SetResultsOpen(false)
	expect(
		not CameraModeController.IsCursorUnlocked() and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter,
		"Closing results returns the cursor to first-person lock"
	)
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
	-- Crafting holds an external camera and keeps the helmet's crosshair as its pointer, so the
	-- system cursor stays hidden.
	customCursorVisible = true
	applyCursorState()
	expect(
		not UserInputService.MouseIconEnabled and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"A non-cinematic external camera keeps the custom cursor alone"
	)
	-- The run intro frees the mouse for Skip under a cinematic camera, which hides the helmet
	-- HUD; the system cursor must show, and hide again when the intro re-locks.
	activeCinematicCamera = {}
	applyCursorState()
	expect(
		UserInputService.MouseIconEnabled and UserInputService.MouseBehavior == Enum.MouseBehavior.Default,
		"A cinematic that frees the mouse shows the system cursor over the custom one"
	)
	CameraModeController.SetCursorUnlocked(false)
	expect(
		not UserInputService.MouseIconEnabled and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter,
		"A locked cinematic keeps the cursor hidden"
	)
	CameraModeController.SetCursorUnlocked(true)
	activeCinematicCamera = nil
	customCursorVisible = false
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
