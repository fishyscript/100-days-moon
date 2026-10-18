--!strict
-- Appended to the shared HUD engine doubles by run-hints-tests.mjs.
local localPlayer = Instance.new("Player")
localPlayer:SetAttribute("ReducedHudMotion", true)
local workspace = Instance.new("Workspace")
local UserInputService = Instance.new("UserInputService")
UserInputService.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
UserInputService.LastInputTypeChanged = makeSignal()
local lastInputType = Enum.UserInputType.Keyboard
function UserInputService:GetLastInputType(): any
	return lastInputType
end
function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), "Missing fixture child: " .. name)
end
function methods:Fire(...: any): ()
	self.Event:Fire(...)
end
local originalIsA = methods.IsA
function methods:IsA(class: string): boolean
	return (self.ClassName == "Part" and class == "BasePart")
		or (self.ClassName == "TextButton" and (class == "GuiObject" or class == "GuiButton"))
		or originalIsA(self, class)
end
local cursorUnlocked = false
local CameraModeController: any = { CursorStateChanged = makeSignal() }
function CameraModeController.IsCursorUnlocked(): boolean
	return cursorUnlocked
end
local function setCursor(unlocked: boolean): ()
	cursorUnlocked = unlocked
	CameraModeController.CursorStateChanged:Fire(unlocked)
	advance(0)
end
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local environment: any = setmetatable({
	Instance = Instance,
	Enum = Enum,
	Vector2 = Vector2,
	Vector3 = Vector3,
	UDim2 = UDim2,
	Color3 = Color3,
	TweenInfo = TweenInfo,
	task = task,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			elseif name == "Workspace" then
				return workspace
			elseif name == "TweenService" then
				return TweenService
			elseif name == "UserInputService" then
				return UserInputService
			elseif name == "ReplicatedStorage" then
				return moduleToken("ReplicatedStorage")
			end
			error("Unexpected service in event-driven hint view: " .. name)
		end,
	},
}, { __index = getfenv() })
local modules: any = {
	GameConfig = GameConfig,
	CameraModeController = CameraModeController,
	HUDHotbar = { Start = function(_controller: any): () end },
	HUDVitals = { Start = function(_controller: any): () end },
	HUDDay = { Start = function(_controller: any): () end },
	HUDNotificationView = { Start = function(_controller: any): () end },
	HUDPanels = { Start = function(_controller: any): () end },
	HUDCrewmates = { Start = function(_controller: any): () end },
}
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local loaded, message = loadstring(assert(sources[name], "Missing production source: " .. name), "@" .. name)
	assert(loaded, message)
	setfenv(loaded, environment)
	local result = loaded()
	modules[name] = result
	return result
end
local HUDConfig = environment.require("HUDConfig")
local DropHintRules = environment.require("DropHintRules")
local HUDHints = environment.require("HUDHints")
local CONFIG = HUDConfig.HINTS
local ATTRIBUTES = HUDConfig.ATTRIBUTES
local authored: { [any]: string } = {}
local function makeRoot(): any
	local main = Instance.new("Frame")
	main.Name = "Main"
	local shortcuts = child(main, "Frame", "Shortcuts")
	child(shortcuts, "UIListLayout", "UIListLayout")
	-- Deliberately insert out of order; the artist's LayoutOrder determines rows.
	for _, order in { 4, 2, 1, 3 } do
		local row = child(shortcuts, "ImageLabel", "Bck")
		row.LayoutOrder = order
		local label = child(row, "TextLabel", "T")
		label.Text = "ARTIST ROW " .. tostring(order)
		authored[label] = label.Text
	end
	local bottom = child(main, "Frame", "BottomDropH")
	bottom.Position = UDim2.fromScale(0.5, 0.95)
	local drop = child(bottom, "ImageLabel", "Drop")
	local text = child(drop, "TextLabel", "T")
	text.Text = "ARTIST DROP"
	authored[text] = text.Text
	local itemName = child(main, "TextLabel", HUDConfig.HOTBAR.ITEM_NAME.NAME)
	itemName.Position = UDim2.fromScale(0.5, 0.9)
	itemName.Text = "Space Knife"
	return main
end
local function shortcutsOf(main: any): any
	return main:FindFirstChild("Shortcuts")
end
local function rowOf(main: any, order: number): any
	for _, row in shortcutsOf(main):GetChildren() do
		if row:IsA("ImageLabel") and row.LayoutOrder == order then
			return row:FindFirstChild("T")
		end
	end
	error("Missing shortcut row " .. tostring(order))
end
local function dropOf(main: any): any
	return main:FindFirstChild("BottomDropH")
end
local function dropText(main: any): any
	return dropOf(main):FindFirstChild("Drop"):FindFirstChild("T")
end
local root: any = nil
local registrations = 0
local registered: { [any]: string } = {}
local groupVisible = true
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(group == "hints" or group == "drop", "Hints must register only hints/drop groups")
	expect(piece.Parent == root, "Only current root's top-level groups may register")
	expect(registered[piece] == nil, "Piece registered twice without cleanup")
	registered[piece] = group
	registrations += 1
	piece.Visible = groupVisible
	return function(): ()
		registered[piece] = nil
		piece.Visible = false
	end
end
local function changeRoot(nextRoot: any): ()
	root = nextRoot
	Controller.Changed:Fire()
	advance(0)
end
local function playerValue(attribute: string, value: any): ()
	localPlayer:SetAttribute(attribute, value)
	advance(0)
end
local function worldValue(attribute: string, value: any): ()
	workspace:SetAttribute(attribute, value)
	advance(0)
end
local function input(preferred: any, last: any): ()
	UserInputService.PreferredInput = preferred
	lastInputType = last
	UserInputService.LastInputTypeChanged:Fire(last)
	advance(0)
end
local function expectGroup(main: any, group: string, visible: boolean, message: string): ()
	local piece = if group == "hints" then shortcutsOf(main) else dropOf(main)
	expect(piece.Visible == visible, message .. " visibility")
	expect((registered[piece] == group) == visible, message .. " registration")
end
local function expectRestored(main: any, message: string): ()
	for _, descendant in main:GetDescendants() do
		if authored[descendant] then
			expect(descendant.Text == authored[descendant], message .. " artist text")
		end
	end
end

-- This is the same pure production rule consumed by Foundation and the new view.
local validSnapshot: any = {
	runState = "Active",
	runParticipant = true,
	isAlive = true,
	craftingActive = false,
	craftingPresentation = false,
	equippedItemType = "SpaceKnife",
	sackCount = 0,
}
expect(DropHintRules.GetDropKind(validSnapshot) == "Loadout", "Droppable weapon rule")
for _, case in
	{
		{ field = "runState", value = "Waiting" },
		{ field = "runParticipant", value = false },
		{ field = "isAlive", value = false },
		{ field = "craftingActive", value = true },
		{ field = "craftingPresentation", value = true },
		{ field = "equippedItemType", value = "Pickaxe" },
		{ field = "equippedItemType", value = "UnknownItem" },
		{ field = "equippedItemType", value = 12 },
	}
do
	local snapshot = table.clone(validSnapshot)
	snapshot[case.field] = case.value
	expect(
		DropHintRules.GetDropKind(snapshot) == nil,
		"Drop rule must reject " .. case.field .. "=" .. tostring(case.value)
	)
end
for _, item in { "LunarBraceletT1", "LunarBraceletT2", "LunarBraceletT3" } do
	local snapshot = table.clone(validSnapshot)
	snapshot.equippedItemType = item
	snapshot.sackCount = 1
	expect(DropHintRules.GetDropKind(snapshot) == "Sack", item .. " must drop its top item")
	for _, count in { 0, -1, 0 / 0, "1" } do
		snapshot.sackCount = count
		expect(DropHintRules.GetDropKind(snapshot) == nil, "Invalid/empty bracelet count must hide drop")
	end
end
for _, case in
	{
		{ preferred = "Touch", last = "Keyboard", result = "Touch" },
		{ preferred = "Gamepad", last = "MouseMovement", result = "Gamepad" },
		{ preferred = "KeyboardAndMouse", last = "Touch", result = "Keyboard" },
		{ preferred = "Unknown", last = "Gamepad2", result = "Gamepad" },
		{ preferred = "Unknown", last = "Touch", result = "Touch" },
		{ preferred = "Unknown", last = "MouseMovement", result = "Keyboard" },
	}
do
	expect(DropHintRules.ResolveInput(case.preferred, case.last) == case.result, "Preferred/last input precedence")
end

worldValue(ATTRIBUTES.RUN_STATE, "Active")
playerValue(ATTRIBUTES.RUN_PARTICIPANT, true)
playerValue(ATTRIBUTES.IS_ALIVE, true)
playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "SpaceKnife")
local stop = HUDHints.Start(Controller)
expect(type(stop) == "function", "HUDHints.Start must return cleanup")
expect(registrations == 0, "No root must not register")
local first = makeRoot()
local itemName = first:FindFirstChild(HUDConfig.HOTBAR.ITEM_NAME.NAME)
local itemNamePosition = itemName.Position
local bottomPosition = dropOf(first).Position
changeRoot(first)
expectGroup(first, "hints", true, "Keyboard shortcuts")
expectGroup(first, "drop", true, "Droppable held item")
expect(rowOf(first, 1).Text == "[V] Unlock Cursor", "Cursor shortcut default")
expect(rowOf(first, 2).Text == "[F] Store", "Storage shortcut default")
expect(rowOf(first, 3).Text == "[E] Eat", "World-item context shortcut default")
expect(rowOf(first, 4).Text == "[G] Guide", "Guide text only")
expect(dropText(first).Text == "[Q] Drop Item", "Held item drop text")
setCursor(true)
expect(rowOf(first, 1).Text == "[V] Lock Cursor", "Cursor signal flips label")
setCursor(false)
expect(rowOf(first, 1).Text == "[V] Unlock Cursor", "Cursor signal resets label")

for _, preferred in { Enum.PreferredInput.Touch, Enum.PreferredInput.Gamepad } do
	input(preferred, Enum.UserInputType.Keyboard)
	expectGroup(first, "hints", false, "Preferred touch/gamepad shortcuts")
	expectGroup(first, "drop", false, "Preferred touch/gamepad drop")
end
input(Enum.PreferredInput.KeyboardAndMouse, Enum.UserInputType.Touch)
expectGroup(first, "hints", true, "Preferred pointer overrides last touch")
expectGroup(first, "drop", true, "Preferred pointer restores drop")
input(Enum.PreferredInput.Unknown, Enum.UserInputType.Gamepad3)
expectGroup(first, "hints", false, "Fallback gamepad shortcuts")
input(Enum.PreferredInput.Unknown, Enum.UserInputType.Touch)
expectGroup(first, "drop", false, "Fallback touch drop")
input(Enum.PreferredInput.Unknown, Enum.UserInputType.MouseMovement)
expectGroup(first, "hints", true, "Fallback mouse shortcuts")
expectGroup(first, "drop", true, "Fallback mouse drop")

playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "LunarBraceletT1")
playerValue(CONFIG.ATTRIBUTES.SACK_COUNT, 1)
expectGroup(first, "drop", true, "Bracelet top item")
expect(dropText(first).Text == "[Q] Drop Last", "Bracelet top item text")
playerValue(CONFIG.ATTRIBUTES.SACK_COUNT, 0)
expectGroup(first, "drop", false, "Empty bracelet")
playerValue(CONFIG.ATTRIBUTES.SACK_COUNT, 4)
expectGroup(first, "drop", true, "Refilled bracelet")
for _, item in { "Pickaxe", "LunarTechPickaxeT2", "UnknownItem", "" } do
	playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, item)
	expectGroup(first, "drop", false, "Non-droppable held item " .. item)
end
playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "EnergyRifle")
expectGroup(first, "drop", true, "Rifle is droppable")
expect(dropText(first).Text == "[Q] Drop Item", "Rifle text resets from bracelet")
for _, attribute in { ATTRIBUTES.CRAFTING_ACTIVE, ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE } do
	playerValue(attribute, true)
	expectGroup(first, "drop", false, "Crafting drops blocked")
	playerValue(attribute, false)
	expectGroup(first, "drop", true, "Crafting gate clears")
end
for _, attribute in { ATTRIBUTES.RUN_PARTICIPANT, ATTRIBUTES.IS_ALIVE } do
	playerValue(attribute, false)
	expectGroup(first, "drop", false, "Drop participant/alive gate")
	playerValue(attribute, true)
end
worldValue(ATTRIBUTES.RUN_STATE, "Waiting")
expectGroup(first, "drop", false, "Run-state event hides drop")
worldValue(ATTRIBUTES.RUN_STATE, "Active")
expectGroup(first, "drop", true, "Run-state event restores drop")

groupVisible = false
shortcutsOf(first).Visible = false
dropOf(first).Visible = false
Controller.Changed:Fire()
setCursor(true)
playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "SpaceKnife")
expect(not shortcutsOf(first).Visible and not dropOf(first).Visible, "View cannot revive controller-hidden groups")
groupVisible = true
shortcutsOf(first).Visible = true
dropOf(first).Visible = true
Controller.Changed:Fire()
advance(0)
expect(
	itemName.Parent == first and itemName.Text == "Space Knife" and itemName.Position == itemNamePosition,
	"Hints must preserve the step-2 item-name label above the drop hint"
)
expect(dropOf(first).Position == bottomPosition, "Hints must preserve artist drop holder placement")

local beforeUnrelated = registrations
local crew = child(first, "Frame", "CrewmatesH")
local unrelatedRows = child(crew, "Frame", "Shortcuts")
local unrelatedRow = child(unrelatedRows, "ImageLabel", "Bck")
child(unrelatedRow, "TextLabel", "T")
local unrelatedDrop = child(crew, "Frame", "BottomDropH")
child(child(unrelatedDrop, "ImageLabel", "Drop"), "TextLabel", "T")
advance(0)
unrelatedRows.Parent = nil
unrelatedDrop.Parent = nil
advance(0)
expect(registrations == beforeUnrelated, "Unrelated shared artist names must not rebuild hint groups")

-- Partial artist replication hides only the incomplete group until valid text arrives.
local lateDrop = dropText(first)
local lateDropParent = lateDrop.Parent
lateDrop.Parent = nil
advance(0)
expectGroup(first, "hints", true, "Missing drop text keeps shortcuts")
expectGroup(first, "drop", false, "Missing drop text hides drop")
local wrongClass = child(lateDropParent, "Frame", "T")
advance(0)
expectGroup(first, "drop", false, "Wrong-class drop text stays hidden")
wrongClass.Parent = nil
lateDrop.Parent = lateDropParent
advance(0)
expectGroup(first, "drop", true, "Late valid drop text rebinds")
local lateShortcut = rowOf(first, 4)
local lateShortcutParent = lateShortcut.Parent
lateShortcut.Parent = nil
advance(0)
expectGroup(first, "hints", false, "Incomplete shortcut rows stay hidden")
expectGroup(first, "drop", true, "Incomplete shortcuts keep drop")
lateShortcut.Parent = lateShortcutParent
advance(0)
expectGroup(first, "hints", true, "Late shortcut text rebinds")

-- Replicated removal events may dispatch after the detached instance lost Parent.
local removingSignal = first.DescendantRemoving
local originalRemovingFire = removingSignal.Fire
removingSignal.Fire = function(_self: any, instance: any): ()
	task.defer(function(): ()
		originalRemovingFire(removingSignal, instance)
	end)
end
lateDrop.Parent = nil
advance(0)
expectGroup(first, "drop", false, "Deferred detached drop text unbinds")
expect(lateDrop.Text == authored[lateDrop], "Deferred removal restores captured text")
lateDrop.Parent = lateDropParent
advance(0)
expectGroup(first, "drop", true, "Deferred removal supports later rebind")

-- Nested replacement and root generations must restore old text and registrations.
local detached = rowOf(first, 2)
local detachedParent = detached.Parent
detached.Parent = nil
local replacement = child(detachedParent, "TextLabel", "T")
replacement.Text = "REPLACEMENT ARTIST"
authored[replacement] = replacement.Text
advance(0)
expect(detached.Text == authored[detached], "Detached label must restore artist text")
expect(replacement.Text == "[F] Store", "Replacement label must render current shortcut")
local oldShortcuts, oldDrop = shortcutsOf(first), dropOf(first)
replacement.Parent = nil
local second = makeRoot()
changeRoot(second)
expectRestored(first, "Root replacement")
expect(replacement.Text == authored[replacement], "Root replacement restores detached label")
expect(registered[oldShortcuts] == nil and registered[oldDrop] == nil, "Root replacement unregisters old groups")
expect(first.DescendantAdded:Count() == 0 and first.DescendantRemoving:Count() == 0, "Old root subscriptions leak")
expectGroup(second, "hints", true, "Replacement root shortcuts")
expectGroup(second, "drop", true, "Replacement root drop")
changeRoot(nil)
expectRestored(second, "Root unbind")
expect(registered[shortcutsOf(second)] == nil and registered[dropOf(second)] == nil, "Unbind unregisters every piece")
changeRoot(second)
expectGroup(second, "hints", true, "Rebound root shortcuts")
expectGroup(second, "drop", true, "Rebound root drop")
local pending = rowOf(second, 3)
pending.Parent = nil
local queued = table.clone(scheduled)
stop()
local cleanupRegistrations = registrations
expectRestored(second, "Cleanup")
expect(pending.Text == authored[pending], "Cleanup restores detached pending label")
expect(registered[shortcutsOf(second)] == nil and registered[dropOf(second)] == nil, "Cleanup unregisters groups")
expect(not shortcutsOf(second).Visible and not dropOf(second).Visible, "Cleanup leaves groups hidden")
expect(
	Controller.Changed:Count() == 0 and CameraModeController.CursorStateChanged:Count() == 0,
	"Cleanup leaks controller signals"
)
expect(UserInputService.LastInputTypeChanged:Count() == 0, "Cleanup leaks last-input signal")
for _, object in { localPlayer, workspace, UserInputService, second } do
	for property, signal in object._propertySignals do
		expect(signal:Count() == 0, "Cleanup leaks property signal " .. property)
	end
	for attribute, signal in object._attributeSignals do
		expect(signal:Count() == 0, "Cleanup leaks attribute signal " .. attribute)
	end
end
expect(second.DescendantAdded:Count() == 0 and second.DescendantRemoving:Count() == 0, "Cleanup leaks root listeners")
for _, job in queued do
	job.callback()
end
Controller.Changed:Fire()
setCursor(false)
playerValue(CONFIG.ATTRIBUTES.SACK_COUNT, 7)
advance(0)
expect(registrations == cleanupRegistrations, "Stale callbacks ghost-register after cleanup")
stop()

-- Execute a fresh production view against deliberately altered config keys/copy.
local changedConfig = table.clone(HUDConfig)
local originalKeys = {
	cursor = GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE,
	store = GameConfig.SACK.STORE_KEY_CODE,
	eat = GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE,
	drop = GameConfig.LOADOUT.DROP_KEY_CODE,
}
changedConfig.HINTS = table.clone(CONFIG)
changedConfig.HINTS.LABELS = table.clone(CONFIG.LABELS)
for key, value in changedConfig.HINTS.LABELS do
	changedConfig.HINTS.LABELS[key] = "Configured " .. value
end
changedConfig.GUIDE_KEY_CODE = Enum.KeyCode.H
modules.HUDConfig = changedConfig
GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE = Enum.KeyCode.C
GameConfig.SACK.STORE_KEY_CODE = Enum.KeyCode.R
GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE = Enum.KeyCode.T
GameConfig.LOADOUT.DROP_KEY_CODE = Enum.KeyCode.X
modules.HUDHints = nil
local changedView = environment.require("HUDHints")
local third = makeRoot()
changeRoot(third)
local changedStop = changedView.Start(Controller)
advance(0)
expect(rowOf(third, 1).Text == "[C] Configured Unlock Cursor", "Cursor key/copy must come from config")
expect(rowOf(third, 2).Text == "[R] Configured Store", "Store key/copy must come from config")
expect(rowOf(third, 3).Text == "[T] Configured Eat", "Eat key/copy must come from config")
expect(rowOf(third, 4).Text == "[H] Configured Guide", "Guide key/copy must come from config")
expect(dropText(third).Text == "[X] Configured Drop Item", "Held-drop key/copy must come from config")
setCursor(true)
expect(rowOf(third, 1).Text == "[C] Configured Lock Cursor", "Unlocked cursor copy must come from config")
playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "LunarBraceletT3")
expect(dropText(third).Text == "[X] Configured Drop Last", "Bracelet drop copy must come from config")
changedStop()
GameConfig.CAMERA.CURSOR_TOGGLE_KEY_CODE = originalKeys.cursor
GameConfig.SACK.STORE_KEY_CODE = originalKeys.store
GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE = originalKeys.eat
GameConfig.LOADOUT.DROP_KEY_CODE = originalKeys.drop
modules.HUDConfig = HUDConfig
modules.HUDHints = HUDHints

-- Integrate the real controller's startup and visibility rules.
local integratedStop: (() -> ())? = nil
modules.HUDHints = {
	Start = function(controller: any): () -> ()
		local cleanup = HUDHints.Start(controller)
		integratedStop = cleanup
		return cleanup
	end,
}
local playerGui = child(localPlayer, "PlayerGui", "PlayerGui")
local screenGui = child(playerGui, "ScreenGui", "HUD")
local integratedRoot = makeRoot()
integratedRoot.Parent = screenGui
local gameMap = child(workspace, "Folder", "GameMap")
local marker = child(gameMap, "Part", "GeneratorMarker")
marker:SetAttribute(ATTRIBUTES.STARTUP_POWER_RESTORED, true)
worldValue(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.BLACKOUT)
local actualController = environment.require("HUDController")
actualController.Init()
advance(0)
expect(integratedStop ~= nil, "HUDController.Init must start HUDHints")
expect(not shortcutsOf(integratedRoot).Visible and dropOf(integratedRoot).Visible, "Opening shows drop only")
worldValue(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR)
expect(not shortcutsOf(integratedRoot).Visible and dropOf(integratedRoot).Visible, "RestorePower shows drop only")
worldValue(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.NORMAL_RUN)
expect(shortcutsOf(integratedRoot).Visible and dropOf(integratedRoot).Visible, "Full stage shows both hints")
playerValue(ATTRIBUTES.IS_ALIVE, false)
expect(not shortcutsOf(integratedRoot).Visible and not dropOf(integratedRoot).Visible, "Spectating hides both")
playerValue(ATTRIBUTES.IS_ALIVE, true)
playerValue(ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE, true)
expect(not shortcutsOf(integratedRoot).Visible and not dropOf(integratedRoot).Visible, "Crafting hides both")
playerValue(ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE, true)
expect(
	shortcutsOf(integratedRoot).Visible and not dropOf(integratedRoot).Visible,
	"Output preview restores shortcuts only"
)
playerValue(ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE, false)
playerValue(ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE, false)
input(Enum.PreferredInput.Touch, Enum.UserInputType.Touch)
expect(
	not shortcutsOf(integratedRoot).Visible and not dropOf(integratedRoot).Visible,
	"Input gate survives real controller updates"
)
worldValue(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.BLACKOUT)
worldValue(ATTRIBUTES.PHASE, GameConfig.RUN_OPENING.PHASES.NORMAL_RUN)
expect(
	not shortcutsOf(integratedRoot).Visible and not dropOf(integratedRoot).Visible,
	"Controller refresh cannot revive touch hints"
)
assert(integratedStop)()

expect(HUDConfig.LEGACY_ENABLED.CURSOR_BUTTON == false, "Old cursor art must be disabled")
expect(HUDConfig.LEGACY_ENABLED.DESKTOP_PROMPTS == false, "Old desktop prompts must be disabled")
expect(HUDConfig.LEGACY_ENABLED.DROP_HINT == false, "Old Foundation drop hint must be disabled")

-- Exercise the actual Foundation hook and its render props with the extracted pure rule.
do
	local state: { any } = {}
	local stateIndex = 0
	local effectCleanups: { () -> () } = {}
	local React: any = {}
	function React.useState(initial: any): (any, (any) -> ())
		stateIndex += 1
		local index = stateIndex
		state[index] = initial
		return initial, function(nextValue: any): ()
			state[index] = nextValue
		end
	end
	function React.useEffect(effect: () -> (() -> ())?, _dependencies: { any }): ()
		local cleanup = effect()
		if cleanup then
			table.insert(effectCleanups, cleanup)
		end
	end
	local foundationEnvironment: any = setmetatable({
		React = React,
		Workspace = workspace,
		localPlayer = localPlayer,
		UserInputService = UserInputService,
		HUDConfig = HUDConfig,
		DropHintRules = DropHintRules,
		noop = function(): () end,
	}, { __index = environment })
	local hookChunk, message = loadstring(sources.FoundationDropHook, "@FoundationDropHook")
	assert(hookChunk, message)
	setfenv(hookChunk, foundationEnvironment)
	local useDropActionHint = hookChunk()
	input(Enum.PreferredInput.KeyboardAndMouse, Enum.UserInputType.Keyboard)
	playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "SpaceKnife")
	local beforePreferred = UserInputService:GetPropertyChangedSignal("PreferredInput"):Count()
	local beforeLast = UserInputService.LastInputTypeChanged:Count()
	useDropActionHint("Game")
	expect(state[1] == "Loadout" and state[2] == "Keyboard", "Foundation hook preserves droppable snapshot")
	playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "LunarBraceletT2")
	playerValue(CONFIG.ATTRIBUTES.SACK_COUNT, 2)
	expect(state[1] == "Sack", "Foundation shares bracelet top-item rule")
	playerValue(CONFIG.ATTRIBUTES.SACK_COUNT, 0)
	expect(state[1] == nil, "Foundation shares empty-bracelet rule")
	playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "EnergyRifle")
	expect(state[1] == "Loadout", "Foundation shares droppable-rifle rule")
	playerValue(ATTRIBUTES.CRAFTING_ACTIVE, true)
	expect(state[1] == nil, "Foundation crafting activity gate remains")
	playerValue(ATTRIBUTES.CRAFTING_ACTIVE, false)
	playerValue(ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE, true)
	expect(state[1] == nil, "Foundation crafting presentation gate remains")
	playerValue(ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE, false)
	worldValue(ATTRIBUTES.RUN_STATE, "Won")
	expect(state[1] == nil, "Foundation ended-run gate remains")
	worldValue(ATTRIBUTES.RUN_STATE, "Active")
	playerValue(ATTRIBUTES.IS_ALIVE, false)
	expect(state[1] == nil, "Foundation alive gate remains")
	playerValue(ATTRIBUTES.IS_ALIVE, true)
	playerValue(ATTRIBUTES.RUN_PARTICIPANT, false)
	expect(state[1] == nil, "Foundation participant gate remains")
	playerValue(ATTRIBUTES.RUN_PARTICIPANT, true)
	input(Enum.PreferredInput.Touch, Enum.UserInputType.Keyboard)
	expect(state[2] == "Touch", "Foundation input honors preferred touch")
	input(Enum.PreferredInput.Gamepad, Enum.UserInputType.Keyboard)
	expect(state[2] == "Gamepad", "Foundation input honors preferred gamepad")
	input(Enum.PreferredInput.KeyboardAndMouse, Enum.UserInputType.Touch)
	expect(state[2] == "Keyboard", "Foundation preferred pointer overrides last input")
	for _, cleanup in effectCleanups do
		cleanup()
	end
	expect(
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Count() == beforePreferred,
		"Foundation cleanup disconnects preferred input"
	)
	expect(UserInputService.LastInputTypeChanged:Count() == beforeLast, "Foundation cleanup disconnects last input")
	playerValue(CONFIG.ATTRIBUTES.EQUIPPED_ITEM, "Pickaxe")
	expect(state[1] == "Loadout", "Foundation cleanup disconnects drop snapshot")
	stateIndex = 0
	table.clear(effectCleanups)
	useDropActionHint("Lobby")
	expect(state[1] == nil, "Foundation lobby must have no drop hint")
	for _, cleanup in effectCleanups do
		cleanup()
	end

	local propsChunk, propsMessage = loadstring(sources.FoundationDropProps, "@FoundationDropProps")
	assert(propsChunk, propsMessage)
	local propsEnvironment: any = setmetatable({
		HUDConfig = HUDConfig,
		DropActionHint = {},
		e = function(_component: any, props: any): any
			return props
		end,
		desktopScale = 1,
		dropHintInput = "Keyboard",
		dropHintKind = "Loadout",
		viewportSize = Vector2.new(1440, 900),
		guidanceEnabled = true,
		recapVisible = false,
		transmissionVisible = false,
		openingSharedCuePhase = false,
		abandonConfirmOpen = false,
	}, { __index = environment })
	setfenv(propsChunk, propsEnvironment)
	local props = propsChunk()
	expect(
		props.visible == false and props.kind == "Loadout",
		"Legacy Foundation hint is hidden while its hook remains live"
	)
	local enabledConfig = table.clone(HUDConfig)
	enabledConfig.LEGACY_ENABLED = table.clone(HUDConfig.LEGACY_ENABLED)
	enabledConfig.LEGACY_ENABLED.DROP_HINT = true
	propsEnvironment.HUDConfig = enabledConfig
	expect(propsChunk().visible == true, "Foundation visual flag is the gate that hides its old hint")
end
-- LOAD_LEGACY_TESTS
print("PASS " .. tostring(assertions) .. " HUD hint checks")
