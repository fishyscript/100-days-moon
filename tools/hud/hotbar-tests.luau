--!strict
-- Offline engine doubles. The runner injects and executes the complete production module.
local sources: { [string]: string } = {}
-- LOAD_PRODUCTION_SOURCES

local assertions = 0
local function expect(condition: boolean, message: string): ()
	assert(condition, message)
	assertions += 1
end

local function makeSignal(): any
	local signal: any = { connections = {} }
	function signal:Connect(callback: (...any) -> ()): any
		local connection: any = { Connected = true, callback = callback }
		function connection:Disconnect(): ()
			self.Connected = false
		end
		table.insert(self.connections, connection)
		return connection
	end
	function signal:Once(callback: (...any) -> ()): any
		local connection: any
		connection = self:Connect(function(...: any): ()
			connection:Disconnect()
			callback(...)
		end)
		return connection
	end
	function signal:Fire(...: any): ()
		for _, connection in table.clone(self.connections) do
			if connection.Connected then
				connection.callback(...)
			end
		end
	end
	function signal:Count(): number
		local count = 0
		for _, connection in self.connections do
			if connection.Connected then
				count += 1
			end
		end
		return count
	end
	return signal
end

local vectorMeta: any = {}
local function vector2(x: number, y: number): any
	return setmetatable({ X = x, Y = y }, vectorMeta)
end
vectorMeta.__add = function(a: any, b: any): any
	return vector2(a.X + b.X, a.Y + b.Y)
end
vectorMeta.__sub = function(a: any, b: any): any
	return vector2(a.X - b.X, a.Y - b.Y)
end
vectorMeta.__mul = function(a: any, b: number): any
	return vector2(a.X * b, a.Y * b)
end
local Vector2 = { new = vector2, zero = vector2(0, 0) }
local UDim = {
	new = function(scale: number, offset: number): any
		return { Scale = scale, Offset = offset }
	end,
}
local UDim2: any = {}
function UDim2.new(xs: number, xo: number, ys: number, yo: number): any
	return { X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }
end
function UDim2.fromOffset(x: number, y: number): any
	return UDim2.new(0, x, 0, y)
end
function UDim2.fromScale(x: number, y: number): any
	return UDim2.new(x, 0, y, 0)
end
local Enum: any = setmetatable({}, {
	__index = function(self: any, name: string): any
		local category = setmetatable({}, {
			__index = function(_category: any, item: string): string
				return name .. "." .. item
			end,
		})
		rawset(self, name, category)
		return category
	end,
})
local clockNow = 0
local scheduled: { any } = {}
local task: any = {}
function task.delay(seconds: number, callback: () -> ()): any
	local job = { due = clockNow + seconds, callback = callback, cancelled = false }
	table.insert(scheduled, job)
	return job
end
function task.defer(callback: () -> ()): any
	return task.delay(0, callback)
end
function task.cancel(job: any): ()
	job.cancelled = true
end
local function advance(seconds: number): ()
	local target = clockNow + seconds
	local steps = 0
	while true do
		local nextIndex, nextDue = nil, math.huge
		for index, job in scheduled do
			if job.due <= target and job.due < nextDue then
				nextIndex, nextDue = index, job.due
			end
		end
		if nextIndex == nil then
			break
		end
		local job = table.remove(scheduled, nextIndex)
		clockNow = nextDue
		if not job.cancelled then
			job.callback()
		end
		steps += 1
		assert(steps < 1000, "Unbounded deferred render/rebind loop")
	end
	clockNow = target
end

local methods: any = {}
local guiClasses = {
	Frame = true,
	ScrollingFrame = true,
	ImageButton = true,
	TextButton = true,
	ImageLabel = true,
	TextLabel = true,
	TextBox = true,
	ViewportFrame = true,
}
local allInstances: { any } = {}
function methods:IsA(class: string): boolean
	return self.ClassName == class
		or class == "Instance"
		or (class == "GuiObject" and guiClasses[self.ClassName] == true)
		or (class == "GuiButton" and (self.ClassName == "ImageButton" or self.ClassName == "TextButton"))
end
function methods:GetChildren(): { any }
	return table.clone(self._children)
end
function methods:GetDescendants(): { any }
	local descendants = {}
	for _, child in self._children do
		table.insert(descendants, child)
		for _, descendant in child:GetDescendants() do
			table.insert(descendants, descendant)
		end
	end
	return descendants
end
function methods:FindFirstChild(name: string, recursive: boolean?): any
	for _, child in self._children do
		if child.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in self._children do
			local found = child:FindFirstChild(name, true)
			if found then
				return found
			end
		end
	end
	return nil
end
function methods:FindFirstChildOfClass(class: string): any
	for _, child in self._children do
		if child.ClassName == class then
			return child
		end
	end
	return nil
end
function methods:IsDescendantOf(parent: any): boolean
	local cursor = self.Parent
	while cursor do
		if cursor == parent then
			return true
		end
		cursor = cursor.Parent
	end
	return false
end
function methods:GetPropertyChangedSignal(property: string): any
	if not self._propertySignals[property] then
		self._propertySignals[property] = makeSignal()
	end
	return self._propertySignals[property]
end
function methods:GetAttributeChangedSignal(attribute: string): any
	if not self._attributeSignals[attribute] then
		self._attributeSignals[attribute] = makeSignal()
	end
	return self._attributeSignals[attribute]
end
function methods:GetAttribute(attribute: string): any
	return self._attributes[attribute]
end
function methods:SetAttribute(attribute: string, value: any): ()
	if self._attributes[attribute] ~= value then
		self._attributes[attribute] = value
		self:GetAttributeChangedSignal(attribute):Fire()
		self.AttributeChanged:Fire(attribute)
	end
end
function methods:Clone(): any
	local clone = self._cloneFactory(self.ClassName)
	for property, value in self._props do
		if property ~= "Parent" and not (type(value) == "table" and value.connections) then
			clone[property] = value
		end
	end
	for _, descendant in self:GetChildren() do
		descendant:Clone().Parent = clone
	end
	return clone
end
function methods:Destroy(): ()
	if self._destroyed then
		return
	end
	self.Destroying:Fire()
	for _, child in self:GetChildren() do
		child:Destroy()
	end
	self.Parent = nil
	self._destroyed = true
	for _, value in self._props do
		if type(value) == "table" and value.connections then
			local signal: any = value
			for _, connection in signal.connections do
				connection:Disconnect()
			end
		end
	end
	for _, signal in self._propertySignals do
		for _, connection in signal.connections do
			connection:Disconnect()
		end
	end
end
local function notifyAncestors(parent: any, signal: string, child: any): ()
	local cursor = parent
	while cursor do
		cursor[signal]:Fire(child)
		cursor = cursor.Parent
	end
end
local instanceMeta: any = {}
instanceMeta.__index = function(self: any, key: string): any
	return methods[key] or self._props[key]
end
instanceMeta.__newindex = function(self: any, key: string, value: any): ()
	if string.sub(key, 1, 1) == "_" then
		rawset(self, key, value)
		return
	end
	local previous = self._props[key]
	if previous == value then
		return
	end
	if key == "Parent" then
		if previous then
			notifyAncestors(previous, "DescendantRemoving", self)
			table.remove(previous._children, table.find(previous._children, self))
		end
		self._props.Parent = value
		if previous then
			previous.ChildRemoved:Fire(self)
		end
		if value then
			table.insert(value._children, self)
			value.ChildAdded:Fire(self)
			notifyAncestors(value, "DescendantAdded", self)
		end
		self.AncestryChanged:Fire(self, value)
	else
		self._props[key] = value
	end
	if self._propertySignals[key] then
		self._propertySignals[key]:Fire()
	end
end
local Instance: any = {}
function Instance.new(class: string): any
	local instance = setmetatable({
		_props = {
			ClassName = class,
			Name = class,
			Visible = true,
			ZIndex = 1,
			Text = "",
			Scale = 1,
			LayoutOrder = 0,
			Active = false,
			Interactable = true,
			BackgroundTransparency = 0,
			ImageTransparency = 0,
			TextTransparency = 0,
			TextStrokeTransparency = 1,
			Transparency = 0,
			AbsolutePosition = vector2(0, 0),
			AbsoluteSize = vector2(60, 60),
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.fromOffset(60, 60),
			AnchorPoint = vector2(0, 0),
			ChildAdded = makeSignal(),
			ChildRemoved = makeSignal(),
			DescendantAdded = makeSignal(),
			DescendantRemoving = makeSignal(),
			AncestryChanged = makeSignal(),
			Destroying = makeSignal(),
			Activated = makeSignal(),
			InputBegan = makeSignal(),
			InputEnded = makeSignal(),
			MouseEnter = makeSignal(),
			MouseLeave = makeSignal(),
			AttributeChanged = makeSignal(),
		},
		_children = {},
		_propertySignals = {},
		_attributes = {},
		_attributeSignals = {},
		_destroyed = false,
	}, instanceMeta)
	instance._cloneFactory = Instance.new
	if class == "BindableEvent" then
		instance.Event = makeSignal()
	end
	table.insert(allInstances, instance)
	return instance
end
local function child(parent: any, class: string, name: string): any
	local instance = Instance.new(class)
	instance.Name = name
	instance.Parent = parent
	return instance
end

-- Time-controlled tweens; repeats remain active until explicitly cancelled.
local TweenInfo = {
	new = function(
		duration: number,
		style: any,
		direction: any,
		repeats: number?,
		reverses: boolean?,
		delay: number?
	): any
		return {
			Time = duration,
			EasingStyle = style,
			EasingDirection = direction,
			RepeatCount = repeats or 0,
			Reverses = reverses == true,
			DelayTime = delay or 0,
		}
	end,
}
local TweenService: any = { created = {} }
function TweenService:Create(instance: any, info: any, props: any): any
	local initial = {}
	for property in props do
		initial[property] = instance[property]
	end
	local tween: any =
		{ instance = instance, info = info, props = props, Completed = makeSignal(), cancelled = false, job = nil }
	function tween:Cancel(): ()
		self.cancelled = true
		if self.job then
			task.cancel(self.job)
			self.job = nil
		end
	end
	function tween:Play(): ()
		if info.RepeatCount == -1 then
			return
		end
		self.job = task.delay(
			info.DelayTime + info.Time * (info.RepeatCount + 1) * (if info.Reverses then 2 else 1),
			function(): ()
				self.job = nil
				if self.cancelled then
					return
				end
				for property, value in (if info.Reverses then initial else props) do
					instance[property] = value
				end
				self.Completed:Fire(Enum.PlaybackState.Completed)
			end
		)
	end
	table.insert(self.created, tween)
	return tween
end

local GameConfig: any = {
	RUN_OPENING = {
		EMERGENCY_WEAPON_ITEM_TYPE = "SpaceKnife",
		NOTICES = {
			EMERGENCY_WEAPON_ATTRIBUTE_NAME = "OpeningEmergencyWeapon",
			EMERGENCY_WEAPON_SLOT_ATTRIBUTE_NAME = "OpeningEmergencyWeaponSlot",
		},
		PHASES = {
			BLACKOUT = "Blackout",
			COLLECT_PICKAXES = "CollectPickaxes",
			FIRST_CONTACT = "FirstContact",
			RESTORE_GENERATOR = "RestoreGenerator",
			NORMAL_RUN = "NormalRun",
		},
		ATTRIBUTES = { PHASE = "RunOpeningPhase" },
		CONSTRUCTION = { CAMERA = { LOCAL_ACTIVE_ATTRIBUTE = "GeneratorConstructionCameraActive" } },
	},
	GENERATOR = { VISUALS = { STARTUP_POWER_RESTORED_ATTRIBUTE_NAME = "StartupPowerRestored" } },
	RUN = {
		CINEMATIC_ACTIVE_ATTRIBUTE_NAME = "RaidCinematicActive",
		MODE_ATTRIBUTE = "RunMode",
		MODES = { NORMAL = "Normal", INFINITE = "Infinite" },
	},
	RAIDS = { PRESENTATION = { CUTSCENE = { LOCAL_ACTIVE_ATTRIBUTE_NAME = "RaidCutsceneActive" } } },
	CRAFTING = {
		ACTIVE_ATTRIBUTE_NAME = "CraftingActive",
		PRESENTATION_ATTRIBUTE_NAME = "CraftingPresentationActive",
		OUTPUT_INTERACTION_ATTRIBUTE_NAME = "CraftingOutputInteractionActive",
	},
}
-- LOAD_PRODUCTION_LOADOUT

local localPlayer = Instance.new("Player")
localPlayer:SetAttribute("ReducedHudMotion", true)
local inputSignals: { [string]: any } = { PreferredInput = makeSignal() }
local lastInputType: any = { Name = "MouseMovement" }
local UserInputService: any = {
	InputEnded = makeSignal(),
	LastInputTypeChanged = makeSignal(),
	PreferredInput = { Name = "KeyboardAndMouse" },
}
function UserInputService:GetLastInputType(): any
	return lastInputType
end
function UserInputService:GetPropertyChangedSignal(property: string): any
	return assert(inputSignals[property], "Unexpected UserInputService property " .. property)
end
local function setInput(preferred: string, last: string): ()
	UserInputService.PreferredInput = { Name = preferred }
	lastInputType = { Name = last }
	inputSignals.PreferredInput:Fire()
	UserInputService.LastInputTypeChanged:Fire(lastInputType)
	advance(0)
end
local slots: { [number]: string } =
	{ [1] = "Pickaxe", [2] = "LunarBraceletT1", [3] = "EnergyRifle", [4] = "SpaceKnife" }
local details: { [number]: string } = { [2] = "3/8", [3] = "75%" }
local equipRequests: { number } = {}
local locked = false
local HotbarController: any = { Changed = makeSignal() }
function HotbarController.GetSlotItemType(slot: number): string?
	return slots[slot]
end
function HotbarController.GetSlotDetail(slot: number): string?
	return details[slot]
end
function HotbarController.GetItemDisplayName(itemType: string, slot: number): string
	return if itemType == "SpaceKnife" then "EMERGENCY SPACE KNIFE" else string.upper(itemType) .. " " .. tostring(slot)
end
function HotbarController.IsInputLocked(): boolean
	return locked
end
-- The production window is covered with ProductionHotbarController below.
local itemCueClaims = 0
function HotbarController.ClaimItemCue(): boolean
	itemCueClaims += 1
	return true
end
function HotbarController.RequestEquip(slot: number): ()
	if not locked then
		table.insert(equipRequests, slot)
	end
end
local previews: { any } = {}
local HotbarItemPreview: any = {}
function HotbarItemPreview.Create(button: any, onSourceChanged: () -> ()): any
	expect(button:IsA("GuiButton"), "Preview host must be a GuiButton")
	local viewport = child(button, "ViewportFrame", "HotbarItemPreview")
	viewport.ZIndex = button.ZIndex + 1
	local preview = { viewport = viewport, destroyed = false, updates = 0, onSourceChanged = onSourceChanged }
	table.insert(previews, preview)
	return preview
end
function HotbarItemPreview.Update(preview: any, itemType: string?, hasDetail: boolean): ()
	expect(not preview.destroyed, "Stale callback updated a destroyed preview")
	expect(hasDetail == false, "Artist slots must retain their full preview area")
	preview.itemType = itemType
	preview.updates += 1
	preview.viewport.Visible = itemType ~= nil
end
function HotbarItemPreview.Destroy(preview: any): ()
	expect(not preview.destroyed, "Preview was destroyed twice")
	preview.destroyed = true
	preview.viewport:Destroy()
end

-- Records UI cues; SoundCues itself is client audio with no offline engine.
local cuePlays: { { name: string, pitch: number? } } = {}
local function takeCues(): { [string]: number? }
	local played: { [string]: number? } = {}
	for _, play in cuePlays do
		played[play.name] = play.pitch or 1
	end
	table.clear(cuePlays)
	return played
end
local SoundCues: any = {
	play = function(name: string, options: any?): ()
		table.insert(cuePlays, { name = name, pitch = if options then options.pitch else nil })
	end,
	preload = function(): () end,
}
local environment: any = setmetatable({
	TweenInfo = TweenInfo,
	Instance = Instance,
	Vector2 = Vector2,
	UDim = UDim,
	UDim2 = UDim2,
	Enum = Enum,
	task = task,
	os = {
		clock = function(): number
			return clockNow
		end,
	},
	game = {
		GetService = function(_self: any, name: string): any
			if name == "TweenService" then
				return TweenService
			end
			if name == "UserInputService" then
				return UserInputService
			end
			if name == "Players" then
				return { LocalPlayer = localPlayer }
			end
			if name == "ReplicatedStorage" then
				return {
					Shared = {
						Config = {
							HUDConfig = "HUDConfig",
							GameConfig = "GameConfig",
							UIFeedbackConfig = "UIFeedbackConfig",
						},
						Modules = {
							SoundCues = "SoundCues",
							Network = "Network",
							DropHintRules = "DropHintRules",
							UpgradeCatalog = "UpgradeCatalog",
							RangedWeaponCatalog = "RangedWeaponCatalog",
							TitleCase = "TitleCase",
						},
						UI = { HUDNotificationSources = "HUDNotificationSources", GuidancePayoffs = "GuidancePayoffs" },
					},
				}
			end
			return Instance.new(name)
		end,
	},
}, { __index = getfenv() })
-- Day 1 lesson payoffs (GuidancePayoffs), delivered synchronously for the tests.
local guidancePayoffListeners: { (string) -> () } = {}
local GuidancePayoffsStub = {
	Connect = function(listener: (string) -> ()): () -> ()
		table.insert(guidancePayoffListeners, listener)
		return function(): ()
			local index = table.find(guidancePayoffListeners, listener)
			if index then
				table.remove(guidancePayoffListeners, index)
			end
		end
	end,
	Fire = function(payoffId: string): ()
		for _, listener in table.clone(guidancePayoffListeners) do
			listener(payoffId)
		end
	end,
}
local modules: any = {
	GameConfig = GameConfig,
	GuidancePayoffs = GuidancePayoffsStub,
	HotbarController = HotbarController,
	HotbarItemPreview = HotbarItemPreview,
	SoundCues = SoundCues,
	-- DropHintRules only needs this for drop kinds; the hotbar reads its input classification.
	UpgradeCatalog = {},
}
local function moduleToken(path: string): any
	return setmetatable({ _path = path }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
environment.script = moduleToken("script")
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local loaded, message = loadstring(sources[name], "@" .. name)
	assert(loaded, message)
	setfenv(loaded, environment)
	local result = loaded()
	modules[name] = result
	return result
end
local HUDConfig = environment.require("HUDConfig")
local HUDHotbar = environment.require("HUDHotbar")

local function makeRoot(selectedColor: string?, selectedTransparency: number?): any
	local main = Instance.new("Frame")
	main.Name = "Main"
	main.AbsoluteSize = vector2(1000, 800)
	local hotbar = child(main, "Frame", "HotBar")
	hotbar.AbsolutePosition = vector2(350, 740)
	hotbar.AbsoluteSize = vector2(300, 60)
	for slot = 1, 5 do
		local holder = child(hotbar, "Frame", "Slot" .. tostring(slot))
		holder.AbsolutePosition = vector2(350 + (slot - 1) * 60, 740)
		local button = child(holder, "ImageButton", "SlotButton")
		button.AbsolutePosition = holder.AbsolutePosition
		button.ImageColor3 = if slot == 1 then selectedColor or "authored-selected" else "authored-unselected"
		button.ImageTransparency = if slot == 1 then selectedTransparency or 0.3 else 0.7
		local icon = child(button, "ImageLabel", "ItemIcon")
		icon.ZIndex = 2
		local number = child(button, "TextLabel", "SlotNumberT")
		number.Text = tostring(slot)
		number.ZIndex = 3
		number.FontFace = "authored-slot-font"
		number.TextColor3 = "authored-slot-color"
		number.TextStrokeColor3 = "authored-slot-stroke"
		number.TextStrokeTransparency = 0.25
		number.TextScaled = true
		local stroke = child(number, "UIStroke", "ArtistStroke")
		stroke.Thickness = 2
	end
	local drop = child(main, "Frame", "BottomDropH")
	drop.AbsolutePosition = vector2(400, 648)
	drop.AbsoluteSize = vector2(200, 32)
	local dropImage = child(drop, "ImageLabel", "Drop")
	local dropText = child(dropImage, "TextLabel", "T")
	dropText.FontFace = "authored-drop-font"
	dropText.TextColor3 = "authored-drop-color"
	dropText.TextStrokeColor3 = "authored-drop-stroke"
	dropText.TextStrokeTransparency = 0.15
	dropText.TextScaled = true
	return main
end

local root: any = nil
local groups: { [string]: boolean } = { hotbar = true, itemName = true }
local registered: { [any]: string } = {}
local Controller: any = { Changed = makeSignal() }
function Controller.GetRoot(): any
	return root
end
function Controller.IsGroupVisible(group: string): boolean
	return groups[group] == true
end
local function applyVisibility(): ()
	if not root then
		return
	end
	local active: { [string]: boolean } = {}
	for piece, group in registered do
		if piece:IsDescendantOf(root) then
			active[group] = true
			piece.Visible = Controller.IsGroupVisible(group)
		end
	end
	for _, piece in root:GetChildren() do
		local group = HUDConfig.GROUP_NAMES[piece.Name] or registered[piece]
		if piece:IsA("GuiObject") then
			piece.Visible = group ~= nil and active[group] == true and Controller.IsGroupVisible(group)
		end
	end
end
function Controller.RegisterPiece(group: string, piece: any): () -> ()
	expect(root ~= nil and piece:IsDescendantOf(root), "View registered a piece from the previous root")
	registered[piece] = group
	applyVisibility()
	return function(): ()
		registered[piece] = nil
		piece.Visible = false
		applyVisibility()
	end
end
local function changeRoot(nextRoot: any): ()
	root = nextRoot
	table.clear(registered)
	applyVisibility()
	Controller.Changed:Fire()
	advance(0)
end
local function refreshGroups(): ()
	applyVisibility()
	Controller.Changed:Fire()
	advance(0)
end
local function equip(slot: number): ()
	localPlayer:SetAttribute("EquippedSlot", slot)
	localPlayer:SetAttribute("EquippedItemType", slots[slot])
	HotbarController.Changed:Fire()
	advance(0)
end
local function button(main: any, slot: number): any
	return main:FindFirstChild("HotBar"):FindFirstChild("Slot" .. tostring(slot)):FindFirstChild("SlotButton")
end
local function runtimeLabel(main: any, style: string): any
	local matches = {}
	for _, descendant in main:GetDescendants() do
		if
			descendant:IsA("TextLabel")
			and descendant.Name ~= "T"
			and descendant.Name ~= "SlotNumberT"
			and descendant.FontFace == style
		then
			table.insert(matches, descendant)
		end
	end
	expect(#matches == 1, "Expected exactly one runtime label styled from " .. style)
	return matches[1]
end

local stop = HUDHotbar.Start(Controller)
expect(#previews == 0, "Missing root must not create previews")
local first = makeRoot()
changeRoot(first)
expect(#previews == 5, "Late root did not create exactly five previews")
local caption = runtimeLabel(first, "authored-drop-font")
local detail = runtimeLabel(first, "authored-slot-font")
expect(not caption.Visible and not detail.Visible, "Unequipped labels must start hidden")
refreshGroups()
expect(not caption.Visible and not detail.Visible, "HUD visibility refresh revived inactive labels")
for slot = 1, 5 do
	local slotButton = button(first, slot)
	-- ItemIcon shows the configured colour item icons; the artist's placeholder art never shows.
	local itemIcon = slotButton:FindFirstChild("ItemIcon")
	local configuredIcon = false
	for _, image in HUDConfig.HOTBAR.ITEM_ICONS do
		configuredIcon = configuredIcon or itemIcon.Image == image
	end
	expect(not itemIcon.Visible or configuredIcon, "Placeholder art must never show")
	expect(
		slotButton:FindFirstChild("SlotNumberT").ZIndex > previews[slot].viewport.ZIndex,
		"Slot number must remain above preview"
	)
end
expect(previews[5].itemType == nil and not previews[5].viewport.Visible, "Empty slot must not display a preview")
-- Slot numbers are keyboard hotkeys; on touch they only cover the item art.
local function expectNumbers(main: any, visible: { boolean }, message: string): ()
	for slot = 1, 5 do
		expect(
			button(main, slot):FindFirstChild("SlotNumberT").Visible == visible[slot],
			message .. " (slot " .. tostring(slot) .. ")"
		)
	end
end
local allNumbers = { true, true, true, true, true }
local noNumbers = { false, false, false, false, false }
expectNumbers(first, allNumbers, "Keyboard shows slot hotkey numbers")
setInput("Touch", "Touch")
expectNumbers(first, noNumbers, "Touch hides slot hotkey numbers")
setInput("Gamepad", "Gamepad1")
expectNumbers(first, allNumbers, "Only touch hides slot hotkey numbers")
setInput("KeyboardAndMouse", "MouseMovement")
expectNumbers(first, allNumbers, "Returning to keyboard shows slot hotkey numbers")
equip(2)
expect(
	button(first, 2).ImageColor3 == "authored-selected" and button(first, 2).ImageTransparency == 0.3,
	"Equipped slot did not use Slot1's captured authored style"
)
expect(
	button(first, 1).ImageColor3 == "authored-unselected" and button(first, 1).ImageTransparency == 0.7,
	"Unequipped slot did not use Slot2's captured authored style"
)
expect(detail.Visible and detail.Text == "3/8", "Equipped bracelet count missing")
expect(
	detail.TextColor3 == "authored-slot-color" and detail.TextStrokeTransparency == 0.25,
	"Bracelet label did not retain artist text treatment"
)
expect(detail:FindFirstChild("ArtistStroke").Thickness == 2, "Runtime detail must preserve the artist's UIStroke")
expect(caption.Visible and caption.Text == "Lunarbracelett1 2", "Equipped caption must use shared display-name API")
expect(caption.TextColor3 == "authored-drop-color", "Caption did not retain drop-hint color")
expect(registered[caption] == "itemName", "Active caption must be registered in itemName")
local detailTop = detail.Position.Y.Scale * first.AbsoluteSize.Y
local detailHeight = detail.Size.Y.Scale * first.AbsoluteSize.Y
expect(
	detailTop < 800 and detailTop + detailHeight <= 800,
	"Detail must overlap slot bottom when there is no space beneath it"
)
expect(
	math.abs(detail.Position.X.Scale * first.AbsoluteSize.X - 440) < 0.001,
	"Detail must follow the equipped slot's center"
)
expect(
	caption.AnchorPoint.Y == 1 and caption.Position.Y.Scale * first.AbsoluteSize.Y < 648,
	"Caption must sit just above BottomDropH"
)
first.AbsoluteSize = vector2(1000, 1000)
expect(detail.Position.Y.Scale * first.AbsoluteSize.Y > 800, "Detail must sit below the slot when room exists")
first.AbsoluteSize = vector2(1000, 800)
local previousExpiry = scheduled[#scheduled].callback

local hold = GameConfig.LOADOUT.PRESENTATION.NAME_HOLD_SECONDS
advance(hold * 0.6)
equip(3)
expect(detail.Visible and detail.Text == "75%", "Equipped ranged charge missing")
previousExpiry()
expect(
	caption.Visible and caption.Text == "Energyrifle 3",
	"A stale timer callback bypassed the caption revision guard"
)
advance(hold * 0.5)
expect(caption.Visible and caption.Text == "Energyrifle 3", "Previous equip timer hid a newer caption")
details[3] = "40%"
HotbarController.Changed:Fire()
advance(0)
expect(detail.Text == "40%", "Charge changes did not update the active detail")
advance(hold * 0.6)
expect(not caption.Visible, "Non-equip refresh incorrectly restarted caption duration")
refreshGroups()
expect(not caption.Visible and registered[caption] == nil, "Expired caption resurrected after root visibility pass")
equip(4)
expect(caption.Text == "Emergency Space Knife", "Caption did not preserve shared emergency-weapon copy in Title Case")
expect(not detail.Visible, "Non-storage, non-ranged equipment must hide detail")
refreshGroups()
expect(not detail.Visible, "Root visibility pass revived inactive detail")
button(first, 3).Activated:Fire()
expect(#equipRequests == 1 and equipRequests[1] == 3, "Activated did not use shared equip request")
locked = true
button(first, 1).Activated:Fire()
expect(#equipRequests == 1, "Input lock allowed a touch/click equip")
locked = false
groups.hotbar, groups.itemName = false, false
refreshGroups()
expect(
	not first:FindFirstChild("HotBar").Visible and not caption.Visible and not detail.Visible,
	"Group hide did not conceal hotbar pieces"
)
groups.hotbar, groups.itemName = true, true
refreshGroups()

local previousPreviews = table.clone(previews)
local previousCaption = caption
localPlayer:SetAttribute("RunParticipant", true)
takeCues()
local replacement = makeRoot("replacement-selected", 0.22)
button(replacement, 5):FindFirstChild("SlotNumberT").Visible = false
local authoredNumbers = { true, true, true, true, false }
setInput("Touch", "Touch")
-- Queue both model invalidation and a structure change, then replace the root
-- before either deferred callback runs. Neither may rebind the new root again.
previousPreviews[1].onSourceChanged()
local removedSlot = first:FindFirstChild("HotBar"):FindFirstChild("Slot5")
removedSlot.Parent = nil
changeRoot(replacement)
expect(takeCues().item_acquired == nil, "Binding a root over existing items must not chime")
expect(#previews == 10, "Old root's queued structure callback rebound the replacement")
for slot = 1, 4 do
	expect(
		button(first, slot):FindFirstChild("SlotNumberT").Visible,
		"Root replacement restores the old root's authored slot numbers"
	)
end
expectNumbers(replacement, noNumbers, "Replacement root hides slot numbers on touch")
setInput("KeyboardAndMouse", "MouseMovement")
expectNumbers(replacement, authoredNumbers, "Keyboard keeps an authored-hidden slot number hidden")
for _, preview in previousPreviews do
	expect(preview.destroyed, "Root replacement leaked old preview")
	local before = preview.updates
	preview.onSourceChanged()
	advance(0)
	expect(preview.updates == before, "Queued source callback touched a previous root")
end
expect(previousCaption._destroyed and detail._destroyed, "Root replacement leaked runtime labels")
expect(button(first, 3).Activated:Count() == 0, "Root replacement retained old button activation")
expect(
	button(replacement, 4).ImageColor3 == "replacement-selected" and button(replacement, 4).ImageTransparency == 0.22,
	"Replacement did not capture its own authored style"
)
caption = runtimeLabel(replacement, "authored-drop-font")
detail = runtimeLabel(replacement, "authored-slot-font")
equip(2)
advance(hold * 0.5)
expect(caption.Visible, "Previous root's expiry hid replacement caption")
local replacementPreviewCount = #previews
slots[3] = nil
HotbarController.Changed:Fire()
advance(0)
expect(previews[8].itemType == nil and not previews[8].viewport.Visible, "Removing item left stale preview content")

-- Real production motion runs against a deterministic TweenService clock.
localPlayer:SetAttribute("ReducedHudMotion", false)
equip(1)
expect(button(replacement, 1).Active, "Selection animation must not delay input")
advance(HUDConfig.MOTION.SLOT_SELECT.DURATION)
local selectedScale = button(replacement, 1):FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
expect(selectedScale.Scale == HUDConfig.MOTION.SLOT_SELECT.SCALE, "Selection must reach the configured scale")
local touch = { UserInputType = Enum.UserInputType.Touch }
takeCues()
button(replacement, 1).InputBegan:Fire(touch)
expect(
	takeCues().ui_click == environment.require("UIFeedbackConfig").HOTBAR.SLOT_TAP_PITCH,
	"Slot tap must click at the hotbar pitch"
)
advance(HUDConfig.MOTION.SLOT_PRESS.DURATION)
expect(selectedScale.Scale == HUDConfig.MOTION.SLOT_PRESS.SCALE, "Touch press must squish the slot")
UserInputService.InputEnded:Fire(touch)
advance(HUDConfig.MOTION.SLOT_RELEASE.DURATION)
expect(
	selectedScale.Scale == HUDConfig.MOTION.SLOT_SELECT.SCALE,
	"Release outside the button must restore selected scale"
)
locked = true
button(replacement, 1).InputBegan:Fire(touch)
expect(takeCues().ui_click == nil, "A locked slot tap leaves the sound to the refusal cue")
UserInputService.InputEnded:Fire(touch)
locked = false
advance(HUDConfig.MOTION.SLOT_RELEASE.DURATION)
equip(4)
equip(1)
advance(HUDConfig.MOTION.SLOT_SELECT.DURATION)
expect(selectedScale.Scale == HUDConfig.MOTION.SLOT_SELECT.SCALE, "Slot spam left a stale selection tween")
expect(
	button(replacement, 4):FindFirstChild(HUDConfig.MOTION.SCALE_NAME).Scale == 1,
	"Previous slot must return to one"
)
-- A rejoin restores the loadout in the same server step that sets RunParticipant, so
-- with deferred signals both land in one render, which must not chime.
local slotBeforeRejoin = slots[3]
localPlayer:SetAttribute("RunParticipant", false)
HotbarController.Changed:Fire()
takeCues()
slots[3] = "EnergyRifle"
localPlayer:SetAttribute("RunParticipant", true)
HotbarController.Changed:Fire()
expect(takeCues().item_acquired == nil, "A rejoin's restored loadout must not chime")
slots[3] = slotBeforeRejoin
HotbarController.Changed:Fire()
slots[3] = "EnergyRifle"
takeCues()
local claimsBefore = itemCueClaims
HotbarController.Changed:Fire()
expect(takeCues().item_acquired ~= nil, "A slot gaining an item must chime")
expect(itemCueClaims == claimsBefore + 1, "The acquired chime must claim the shared item-cue window")
-- Items with a configured icon pop the artist's ItemIcon instead of the 3D preview.
local rifleIcon = button(replacement, 3):FindFirstChild("ItemIcon")
expect(
	rifleIcon.Visible and rifleIcon.Image == HUDConfig.HOTBAR.ITEM_ICONS.EnergyRifle,
	"Configured item must show its flat icon"
)
local previewScale = rifleIcon:FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
expect(previewScale.Scale == HUDConfig.MOTION.PREVIEW_POP.FROM_SCALE, "Added item must begin at the preview pop scale")
advance(HUDConfig.MOTION.PREVIEW_POP.DURATION)
expect(previewScale.Scale == 1, "Preview pop must finish at one")
-- An item type without a configured icon falls back to the 3D preview.
slots[3] = "UnmappedTestItem"
locked = true
HotbarController.Changed:Fire()
locked = false
expect(takeCues().item_acquired == nil, "The fabricator owns the acquired cue while input is locked")
expect(not rifleIcon.Visible, "Items without an icon must hide ItemIcon")
expect(previews[8].itemType == "UnmappedTestItem", "Items without an icon must use the 3D preview")
slots[3] = "EnergyRifle"
HotbarController.Changed:Fire()
expect(rifleIcon.Visible and previews[8].itemType == nil, "Icon items must clear the fallback preview")
advance(HUDConfig.MOTION.PREVIEW_POP.DURATION)
equip(2)
advance(HUDConfig.MOTION.ITEM_NAME_IN.DURATION)
expect(
	caption.TextTransparency == 0 and caption.TextStrokeTransparency == 0.15,
	"Caption arrival must restore authored transparency"
)
details[2] = "4/8"
HotbarController.Changed:Fire()
details[2] = "5/8"
HotbarController.Changed:Fire()
advance(HUDConfig.MOTION.DETAIL_FADE.DURATION)
expect(detail.Text == "5/8" and detail.TextTransparency == 0, "Rapid count updates must settle to the latest detail")
expect(detail:FindFirstChild(HUDConfig.MOTION.SCALE_NAME).Scale == 1, "Count bump must return to one")
advance(HUDConfig.MOTION.ITEM_NAME_HOLD_SECONDS)
expect(caption.Visible, "Caption must remain until its exit completes")
localPlayer:SetAttribute("ReducedHudMotion", true)
expect(not caption.Visible, "Reduced motion must finish the running caption exit and unregister it")
localPlayer:SetAttribute("ReducedHudMotion", false)
equip(3)
local visibilityMotion = environment.require("HUDMotion").new(replacement, localPlayer)
visibilityMotion:fade(replacement:FindFirstChild("HotBar"), 1, "GROUP_OUT")
advance(HUDConfig.MOTION.SLOT_STYLE.DURATION)
expect(
	button(replacement, 3).ImageColor3 == "replacement-selected",
	"Whole-hotbar fade must not cancel the selected-slot color transition"
)
expect(
	button(replacement, 2).ImageColor3 == "authored-unselected",
	"Whole-hotbar fade must not cancel the previous-slot color transition"
)
visibilityMotion:restoreGroup(replacement:FindFirstChild("HotBar"))
visibilityMotion:fade(caption, 1, "GROUP_OUT")
advance(
	HUDConfig.MOTION.ITEM_NAME_IN.DURATION
		+ HUDConfig.MOTION.ITEM_NAME_HOLD_SECONDS
		+ HUDConfig.MOTION.ITEM_NAME_OUT.DURATION
)
expect(not caption.Visible and registered[caption] == nil, "Superseding caption arrival must not strand its lifetime")
equip(4)
advance(HUDConfig.MOTION.ITEM_NAME_IN.DURATION + HUDConfig.MOTION.ITEM_NAME_HOLD_SECONDS)
visibilityMotion:fade(caption, 0, "HINT_SHOW")
advance(HUDConfig.MOTION.ITEM_NAME_OUT.DURATION)
expect(not caption.Visible and registered[caption] == nil, "Superseding caption exit must still unregister on time")
visibilityMotion:destroy()
-- The store-ore lesson's payoff bumps the bracelet slot, then it settles back.
GameConfig.FOUNDATION = {
	TUTORIAL = {
		DAY_ONE_LESSONS = {
			BRACELET_SLOT_PAYOFFS = { StoreOre = true },
			SHOWN_PAYOFFS = { DomeAirOutside = true, RaidWarning = true },
		},
	},
}
local storageScale = button(replacement, GameConfig.LOADOUT.STORAGE_SLOT):FindFirstChild(HUDConfig.MOTION.SCALE_NAME)
local restingStorageScale = storageScale.Scale
local tweensBeforePayoff = #TweenService.created
GuidancePayoffsStub.Fire("FuelGenerator")
expect(#TweenService.created == tweensBeforePayoff, "Other payoffs must leave the bracelet slot alone")
GuidancePayoffsStub.Fire("StoreOre")
local slotBump = TweenService.created[#TweenService.created]
expect(
	slotBump ~= nil and slotBump.instance == storageScale and slotBump.props.Scale == HUDConfig.MOTION.ATTENTION.SCALE,
	"The store-ore payoff must bump the bracelet slot"
)
advance(HUDConfig.MOTION.ATTENTION.DURATION * (HUDConfig.MOTION.ATTENTION.REPEAT_COUNT + 1) * 2)
expect(storageScale.Scale == restingStorageScale, "The bracelet slot bump must settle back")
equip(1)

setInput("Touch", "Touch")
stop()
advance(hold * 2)
expectNumbers(replacement, authoredNumbers, "Stop restores authored slot number visibility")
expect(
	UserInputService.LastInputTypeChanged:Count() == 0 and inputSignals.PreferredInput:Count() == 0,
	"Stop retained input-type listeners"
)
setInput("KeyboardAndMouse", "MouseMovement")
expect(caption._destroyed and detail._destroyed, "Stop leaked runtime labels")
expect(
	Controller.Changed:Count() == 0 and HotbarController.Changed:Count() == 0,
	"Stop retained controller subscriptions"
)
for _, preview in previews do
	expect(preview.destroyed, "Stop leaked preview")
end
for slot = 1, 5 do
	expect(button(replacement, slot).Activated:Count() == 0, "Stop retained activation subscription")
	expect(
		button(replacement, slot):FindFirstChild(HUDConfig.MOTION.SCALE_NAME) == nil,
		"Stop leaked a runtime slot scale"
	)
end
expect(UserInputService.InputEnded:Count() == 0, "Stop retained global press release listener")
changeRoot(makeRoot())
HotbarController.Changed:Fire()
advance(0)
expect(#previews == replacementPreviewCount, "Stopped view rebound to a later root")

-- A root can arrive before the artist children finish cloning into PlayerGui.
local partial = makeRoot()
local lateSlot = partial:FindFirstChild("HotBar"):FindFirstChild("Slot5")
lateSlot.Parent = nil
root = partial
table.clear(registered)
local beforeLateBind = #previews
local stopLate = HUDHotbar.Start(Controller)
expect(#previews == beforeLateBind, "Incomplete artist tree must not create partial previews")
lateSlot.Parent = partial:FindFirstChild("HotBar")
advance(0)
expect(#previews == beforeLateBind + 5, "Late artist slot did not complete binding")
stopLate()
expect(
	Controller.Changed:Count() == 0 and HotbarController.Changed:Count() == 0,
	"Late-bound view retained controller connections"
)

-- Load the complete real controller separately; Init is intentionally not run.
-- Only catalog/network dependencies are doubled, so these checks execute the
-- shared attribute/display/input helpers that both hotbar presentations use.
local packets: { any } = {}
modules.Network = {
	SackAction = {},
	SackReason = {},
	Packets = { LoadoutRequest = {
		send = function(packet: any): ()
			table.insert(packets, packet)
		end,
	} },
}
modules.UpgradeCatalog = {
	IsStorageItem = function(itemType: string): boolean
		return itemType == "LunarBraceletT1"
	end,
}
local rifle = { id = "EnergyRifle", maxCharge = 100 }
modules.RangedWeaponCatalog = {
	Get = function(itemType: string): any
		return if itemType == rifle.id then rifle else nil
	end,
	GetChargeAttributeName = function(itemType: string): string
		return itemType .. "Charge"
	end,
	GetMaxChargeAttributeName = function(itemType: string): string
		return itemType .. "MaxCharge"
	end,
}
modules.VisualSystem = {}
modules.LunarControls = {}
-- The notification harness owns refusal delivery; this suite exercises shared hotbar helpers.
modules.HUDNotificationSources = {}
local shared = environment.require("ProductionHotbarController")
table.clear(localPlayer._attributes)
localPlayer:SetAttribute("HotbarSlot1ItemType", "Pickaxe")
expect(shared.GetSlotItemType(1) == "Pickaxe", "Shared item lookup did not read slot attribute")
localPlayer:SetAttribute("HotbarSlot1ItemType", "")
expect(shared.GetSlotItemType(1) == nil, "Empty item attribute must resolve to no item")
localPlayer:SetAttribute("HotbarSlot1ItemType", 9)
expect(shared.GetSlotItemType(1) == nil, "Non-string item attribute must resolve to no item")
localPlayer:SetAttribute("HotbarSlot1ItemType", "Pickaxe")
expect(shared.GetSlotDetail(1) == nil, "Ordinary item must have no storage/charge detail")
localPlayer:SetAttribute("HotbarSlot2ItemType", "LunarBraceletT1")
localPlayer:SetAttribute("SackCount", 3)
localPlayer:SetAttribute("SackCapacity", 8)
expect(shared.GetSlotDetail(2) == "3/8", "Storage detail did not read count and capacity")
localPlayer:SetAttribute("SackCapacity", 0)
expect(shared.GetSlotDetail(2) == "0/0", "Zero storage capacity must clear stale count")
localPlayer:SetAttribute("SackCapacity", "unknown")
expect(shared.GetSlotDetail(2) == "0/0", "Non-number storage capacity must clear stale count")
localPlayer:SetAttribute("SackCapacity", 8)
localPlayer:SetAttribute("SackCount", nil)
expect(shared.GetSlotDetail(2) == "0/8", "Missing storage count must default to zero")
localPlayer:SetAttribute("HotbarSlot2ItemType", "Pickaxe")
expect(shared.GetSlotDetail(2) == nil, "Non-storage item in storage slot must not display stale sack counts")
localPlayer:SetAttribute("HotbarSlot4ItemType", "LunarBraceletT1")
expect(shared.GetSlotDetail(4) == nil, "Bracelet outside configured storage slot must not display sack counts")
localPlayer:SetAttribute("HotbarSlot2ItemType", "")
expect(shared.GetSlotDetail(2) == nil, "Empty storage slot must not display sack counts")
localPlayer:SetAttribute("HotbarSlot3ItemType", "EnergyRifle")
expect(shared.GetSlotDetail(3) == "100%", "Missing charge must retain old hotbar default")
localPlayer:SetAttribute("EnergyRifleCharge", 50.5)
expect(shared.GetSlotDetail(3) == "51%", "Charge percent must round to nearest whole percent using catalog maximum")
localPlayer:SetAttribute("EnergyRifleMaxCharge", 200)
expect(shared.GetSlotDetail(3) == "25%", "Replicated maximum charge did not override catalog maximum")
localPlayer:SetAttribute("EnergyRifleMaxCharge", 0)
expect(shared.GetSlotDetail(3) == "51%", "Zero replicated maximum must use catalog fallback")
localPlayer:SetAttribute("EnergyRifleMaxCharge", "unknown")
expect(shared.GetSlotDetail(3) == "51%", "Non-number replicated maximum must use catalog fallback")
localPlayer:SetAttribute("EnergyRifleCharge", 0)
expect(shared.GetSlotDetail(3) == "0%", "Zero charge must remain visible as zero percent")
localPlayer:SetAttribute("EnergyRifleCharge", "unknown")
expect(shared.GetSlotDetail(3) == "100%", "Non-number charge must retain old hotbar default")
expect(
	shared.GetItemDisplayName("LunarBraceletT1", 2) == "LUNAR BRACELET T1",
	"Normal display name must preserve camel-case word separation"
)
expect(shared.GetItemDisplayName("SpaceKnife", 4) == "SPACE KNIFE", "Ordinary knife must not use emergency copy")
localPlayer:SetAttribute("OpeningEmergencyWeapon", true)
localPlayer:SetAttribute("OpeningEmergencyWeaponSlot", 4)
expect(shared.GetItemDisplayName("SpaceKnife", 4) == "EMERGENCY SPACE KNIFE", "Emergency knife display copy changed")
expect(shared.GetItemDisplayName("SpaceKnife", 3) == "SPACE KNIFE", "Emergency copy must match the equipped slot")
expect(shared.GetItemDisplayName("EnergyRifle", 4) == "ENERGY RIFLE", "Emergency flag must not rename a different item")
expect(not shared.IsInputLocked(), "Idle hotbar should accept input")
for _, attribute in { "CraftingActive", "CraftingPresentationActive", "RaidCutsceneActive" } do
	localPlayer:SetAttribute(attribute, true)
	expect(shared.IsInputLocked(), "Input lock missing for " .. attribute)
	takeCues()
	shared.RequestEquip(3)
	expect(#packets == 0, "Equip request escaped " .. attribute)
	expect(takeCues().ui_error ~= nil, "Locked equip request must play the refusal cue")
	localPlayer:SetAttribute(attribute, false)
end
local dedupe = environment.require("UIFeedbackConfig").HOTBAR.ITEM_CUE_DEDUPE_SECONDS
advance(dedupe)
expect(shared.ClaimItemCue(), "The first item cue in a quiet window plays")
expect(not shared.ClaimItemCue(), "A second item cue inside the window stays quiet")
advance(dedupe)
expect(shared.ClaimItemCue(), "The window reopens after its configured length")
shared.RequestEquip(0)
shared.RequestEquip(6)
expect(#packets == 0, "Out-of-range slots must not send equip requests")
expect(takeCues().ui_error == nil, "Out-of-range slots are not a refusal")
shared.RequestEquip(1)
shared.RequestEquip(5)
expect(
	#packets == 2 and packets[1].slot == 1 and packets[2].slot == 5,
	"Shared equip request did not preserve slot packet shape"
)
local fields = 0
for _ in packets[1] do
	fields += 1
end
expect(fields == 1, "LoadoutRequest must contain only the slot field")
print(
	"PASS "
		.. tostring(assertions)
		.. " offline HUD hotbar lifecycle, geometry, preview, shared attribute, display, and input assertions"
)
