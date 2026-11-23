--!strict

-- Offline runtime for the lobby IndexController: the production controller and
-- the real IndexRules/IndexConfig run against small GUI doubles. Layout, art and
-- real touch input still need the Studio playtest in the spec.

local Tests = {}

function Tests.RunRuntime(sources: { [string]: string }): { casesTested: number }
	local loadModule = require
	local GameConfig = loadModule("GameConfig")
	local IndexConfig = loadModule("IndexConfig")
	local IndexRules = loadModule("IndexRules")
	local CLASS_MENU_ATTRIBUTE = GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE
	local PARTY_PICKER_ATTRIBUTE = GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME
	local host = getfenv()
	local checks = 0
	local function expect(condition: boolean, label: string): ()
		if not condition then
			error(`[IndexControllerTests] {label}`, 2)
		end
		checks += 1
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
		function signal:Fire(...: any): ()
			local connections: { any } = table.clone(self.connections)
			for _, connection in connections do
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

	local CLASSES: { [string]: { string } } = {
		ScreenGui = { "ScreenGui", "LayerCollector" },
		Frame = { "Frame", "GuiObject" },
		ScrollingFrame = { "ScrollingFrame", "GuiObject" },
		TextLabel = { "TextLabel", "GuiObject" },
		TextButton = { "TextButton", "GuiButton", "GuiObject" },
		ImageButton = { "ImageButton", "GuiButton", "GuiObject" },
		ViewportFrame = { "ViewportFrame", "GuiObject" },
		UIScale = { "UIScale" },
		Camera = { "Camera" },
		PlayerGui = { "PlayerGui" },
		Folder = { "Folder" },
		Model = { "Model", "PVInstance" },
		Part = { "Part", "BasePart", "PVInstance" },
	}
	local SIGNALS = {
		"ChildAdded",
		"AncestryChanged",
		"Destroying",
		"Activated",
		"InputBegan",
		"InputEnded",
		"MouseButton1Down",
		"MouseButton1Up",
		"MouseLeave",
	}

	local cframeMeta: any = {}
	local function cframe(position: any): any
		return setmetatable({ Position = position or Vector3.new(0, 0, 0) }, cframeMeta)
	end
	cframeMeta.__index = {
		ToObjectSpace = function(_self: any, _other: any): any
			return cframe()
		end,
	}
	cframeMeta.__mul = function(a: any, b: any): any
		if getmetatable(b) == cframeMeta then
			return cframe(a.Position)
		end
		return a.Position + b
	end
	local CFrameDouble = {
		identity = cframe(),
		new = function(position: any): any
			return cframe(position)
		end,
		Angles = function(): any
			return cframe()
		end,
		lookAt = function(at: any): any
			return cframe(at)
		end,
	}

	local new: (class: string, name: string?, parent: any?) -> any
	local methods: any = {}
	local instanceMeta: any = {}
	instanceMeta.__index = function(self: any, key: string): any
		local method = methods[key]
		if method ~= nil then
			return method
		end
		local props: any = rawget(self, "_props")
		local value = props[key]
		if value ~= nil then
			return value
		end
		return methods.FindFirstChild(self, key)
	end
	instanceMeta.__newindex = function(self: any, key: string, value: any): ()
		if key == "Parent" then
			local old = self._props.Parent
			if old ~= nil then
				local index = table.find(old._children, self)
				if index ~= nil then
					table.remove(old._children, index)
				end
			end
			self._props.Parent = value
			if value ~= nil then
				table.insert(value._children, self)
				value.ChildAdded:Fire(self)
			end
			self.AncestryChanged:Fire(self, value)
			return
		end
		self._props[key] = value
	end
	function methods:IsA(class: string): boolean
		return table.find(CLASSES[self._props.ClassName] or {}, class) ~= nil or class == "Instance"
	end
	function methods:GetChildren(): { any }
		return table.clone(self._children)
	end
	function methods:GetDescendants(): { any }
		local result = {}
		for _, item in self._children do
			table.insert(result, item)
			for _, descendant in item:GetDescendants() do
				table.insert(result, descendant)
			end
		end
		return result
	end
	function methods:FindFirstChild(name: string): any
		for _, item in self._children do
			if item.Name == name then
				return item
			end
		end
		return nil
	end
	function methods:FindFirstChildOfClass(class: string): any
		for _, item in self._children do
			if item.ClassName == class then
				return item
			end
		end
		return nil
	end
	function methods:WaitForChild(name: string): any
		return assert(self:FindFirstChildOfClass(name) or self:FindFirstChild(name), name)
	end
	function methods:GetAttribute(name: string): any
		return self._attributes[name]
	end
	function methods:SetAttribute(name: string, value: any): ()
		-- Like Roblox, an unchanged value fires nothing.
		if self._attributes[name] == value then
			return
		end
		self._attributes[name] = value
		local signal = self._attributeSignals[name]
		if signal ~= nil then
			signal:Fire()
		end
	end
	function methods:GetAttributeChangedSignal(name: string): any
		local signal = self._attributeSignals[name]
		if signal == nil then
			signal = makeSignal()
			self._attributeSignals[name] = signal
		end
		return signal
	end
	function methods:Clone(): any
		local copy = new(self._props.ClassName, self._props.Name)
		for key, value in self._props do
			if key ~= "Parent" and table.find(SIGNALS, key) == nil then
				copy._props[key] = value
			end
		end
		copy._bounds = self._bounds
		for _, item in self._children do
			item:Clone().Parent = copy
		end
		return copy
	end
	function methods:Destroy(): ()
		self.Destroying:Fire()
		self._destroyed = true
		self.Parent = nil
	end
	function methods:GetBoundingBox(): (any, any)
		return cframe(Vector3.new(0, 1, 0)), Vector3.new(2, 2, 2)
	end
	function methods:GetPivot(): any
		return cframe(Vector3.new(0, 1, 0))
	end
	function methods:PivotTo(_target: any): ()
		self._props.pivots = (self._props.pivots or 0) + 1
	end
	new = function(class: string, name: string?, parent: any?): any
		local instance = setmetatable({
			_props = { ClassName = class, Name = name or class, Visible = true, Enabled = true, Text = "" },
			_children = {},
			_attributes = {},
			_attributeSignals = {},
			_destroyed = false,
		}, instanceMeta)
		for _, signal in SIGNALS do
			instance._props[signal] = makeSignal()
		end
		if parent ~= nil then
			instance.Parent = parent
		end
		return instance
	end

	local function node(name: string): any
		return setmetatable({ Name = name }, {
			__index = function(_self: any, key: string): any
				return node(key)
			end,
		})
	end

	local Enums = {
		UserInputType = { MouseButton1 = "MouseButton1", Touch = "Touch" },
		KeyCode = { ButtonA = "ButtonA" },
		-- The reward pop (showRewardPop).
		DominantAxis = { Height = "Height" },
		SizeConstraint = { RelativeYY = "RelativeYY" },
		FontWeight = { Heavy = "Heavy" },
		TextXAlignment = { Left = "Left" },
	}

	local function fixture(options: any?): any
		local f: any = { requests = {}, warnings = {}, delayed = {}, layoutsBuilt = {} }
		f.starterGui = new("StarterGui", "StarterGui")
		if options ~= nil and options.starterScreens then
			new("ScreenGui", IndexConfig.UI.HUD_GUI_NAME, f.starterGui)
		end
		local localPlayer = new("Player", "Tester")
		f.player = localPlayer
		f.playerGui = new("PlayerGui", "PlayerGui", localPlayer)
		f.renderStepped = makeSignal()
		local snapshotListeners = {}
		local rewardListeners = {}
		f.models = new("Folder", IndexConfig.MODELS.FOLDER_NAME)
		local coal = new("Model", "Coal", f.models)
		new("Part", IndexConfig.MODELS.COLLIDER_PART_NAME, coal).Transparency = 0
		new("Model", "SwordAlien", f.models)
		local replicated = setmetatable({
			FindFirstChild = function(_self: any, name: string): any
				return if name == IndexConfig.MODELS.FOLDER_NAME then f.models else nil
			end,
		}, {
			__index = function(_self: any, key: string): any
				return node(key)
			end,
		})
		local services: any = {
			Players = { LocalPlayer = localPlayer },
			ReplicatedStorage = replicated,
			RunService = { RenderStepped = f.renderStepped },
			StarterGui = f.starterGui,
			TweenService = {
				Create = function(_self: any, instance: any, _info: any, goal: any): any
					return {
						Play = function(): ()
							for key, value in goal do
								instance[key] = value
							end
						end,
					}
				end,
			},
		}
		local network = {
			Packets = {
				IndexSnapshot = {
					listen = function(callback: any): ()
						table.insert(snapshotListeners, callback)
					end,
				},
				IndexRequest = {
					send = function(data: any): ()
						table.insert(f.requests, data)
					end,
				},
				IndexReward = {
					listen = function(callback: any): ()
						table.insert(rewardListeners, callback)
					end,
				},
			},
			IndexRequestAction = { Sync = 1, MarkSeen = 2 },
		}
		local modules: any = {
			GameConfig = GameConfig,
			HUDConfig = { MOTION = { REDUCED_MOTION_ATTRIBUTE = "ReducedHudMotion" } },
			IndexConfig = IndexConfig,
			-- The ore colours the Index paints on its ore models (prepareModel).
			MiningConfig = GameConfig.MINING,
			IndexRules = IndexRules,
			Network = network,
			-- UI cues are client audio with no offline engine.
			SoundCues = {
				play = function(_name: string, _options: any?): () end,
			},
			-- The real layout needs Roblox; these cases bind hand-built doubles instead.
			IndexLayout = {
				new = function(playerGui: any): ()
					table.insert(f.layoutsBuilt, playerGui)
				end,
				newScreen = function(playerGui: any): ()
					table.insert(f.layoutsBuilt, playerGui)
				end,
			},
			-- These cases bind a hand-built HUD with its own IndexB, so nothing is added.
			LobbyIndexButton = {
				Ensure = function(_hud: any): any
					return nil
				end,
			},
			-- One lobby panel at a time (QA hotfix 8); opening the Index closes the others.
			LobbyPanels = {
				Register = function(name: string, _close: () -> ()): () -> ()
					f.panelsRegistered = name
					return function() end
				end,
				Opening = function(name: string): ()
					f.panelsOpened = (f.panelsOpened or 0) + if name == "Index" then 1 else 0
				end,
			},
		}
		local env = setmetatable({
			game = {
				GetService = function(_self: any, name: string): any
					return assert(services[name], name)
				end,
				IsLoaded = function(_self: any): boolean
					return true
				end,
			},
			require = function(ref: any): any
				return assert(modules[ref.Name], ref.Name)
			end,
			Instance = {
				new = function(class: string): any
					return new(class)
				end,
			},
			CFrame = CFrameDouble,
			Vector3 = Vector3,
			Enum = Enums,
			TweenInfo = {
				new = function(): any
					return {}
				end,
			},
			task = {
				defer = function(callback: any, ...: any): ()
					callback(...)
				end,
				spawn = function(callback: any, ...: any): ()
					callback(...)
				end,
				delay = function(_seconds: number, callback: any): ()
					table.insert(f.delayed, callback)
				end,
			},
			warn = function(message: string): ()
				table.insert(f.warnings, message)
			end,
		}, { __index = host })
		local chunk = assert(loadstring(sources.IndexController, "IndexController"))
		setfenv(chunk, env :: any)
		f.controller = chunk()
		function f.snapshot(entries: { any }): ()
			for _, listener in snapshotListeners do
				listener({ entries = entries })
			end
		end
		function f.reward(entryId: string, coins: number): ()
			for _, listener in rewardListeners do
				listener({ entryId = entryId, coins = coins })
			end
		end
		function f.flush(): ()
			local pending = f.delayed
			f.delayed = {}
			for _, callback in pending do
				callback()
			end
		end
		function f.buildUi(uiOptions: any?): any
			local o = uiOptions or {}
			local ui: any = {}
			ui.hud = new("ScreenGui", "LobbyHUD")
			ui.indexButton = new("ImageButton", "IndexB", ui.hud)
			ui.badge = new("Frame", "NewBadgeF", ui.indexButton)
			ui.count = new("TextLabel", "CountT", ui.badge)
			ui.screen = new("ScreenGui", "IndexUI")
			ui.root = new("Frame", "RootF", ui.screen)
			ui.close = new("TextButton", "CloseB", ui.root)
			ui.tabs = new("Frame", "TabsF", ui.root)
			for _, tabId in IndexConfig.TABS do
				local button = new("TextButton", tabId .. "B", ui.tabs)
				new("TextLabel", "LabelT", button)
				new("TextLabel", "ProgressT", button)
				new("Frame", "NewBadgeF", button)
			end
			if not o.missingGrid then
				ui.grid = new("ScrollingFrame", "GridF", ui.root)
				ui.template = new(o.cardClass or "Frame", "CardTemplateF", ui.grid)
				new("ViewportFrame", "ModelM", ui.template)
				new("TextLabel", "NameT", ui.template)
				new("Frame", "NewBadgeF", ui.template)
				new("Frame", "DefeatedF", ui.template)
			end
			ui.detail = new("Frame", "DetailF", ui.root)
			-- Off to the right of the test taps at (10, 10) unless a case moves it.
			ui.detail.AbsolutePosition = Vector3.new(500, 0, 0)
			ui.detail.AbsoluteSize = Vector3.new(100, 100, 0)
			for _, name in { "NameT", "TypeT", "RangeT", "SourceT", "BodyT", "CounterT" } do
				new("TextLabel", name, ui.detail)
			end
			ui.detailModel = new("ViewportFrame", "ModelM", ui.detail)
			ui.back = new("TextButton", "BackB", ui.detail)
			ui.hud.Parent = f.playerGui
			ui.screen.Parent = f.playerGui
			return ui
		end
		function f.cards(ui: any): { [string]: any }
			local result = {}
			for _, card in ui.grid:GetChildren() do
				if card.Name ~= "CardTemplateF" and card:IsA("GuiObject") then
					result[card.Name] = card
				end
			end
			return result
		end
		function f.tap(object: any, moved: number?): ()
			local input = { UserInputType = Enums.UserInputType.Touch, Position = Vector3.new(10, 10, 0) }
			object.InputBegan:Fire(input)
			input.Position = Vector3.new(10 + (moved or 0), 10, 0)
			object.InputEnded:Fire(input)
		end
		f.controller.Start()
		return f
	end

	local function count(map: { [string]: any }): number
		local total = 0
		for _ in map do
			total += 1
		end
		return total
	end
	local SNAPSHOT = {
		{ id = "Coal", stage = 1, isNew = true },
		{ id = "Iron", stage = 1, isNew = false },
		{ id = "RationBar", stage = 1, isNew = true },
		{ id = "SwordAlien", stage = 2, isNew = true },
		{ id = "RifleAlien", stage = 1, isNew = false },
		{ id = "NotAnEntry", stage = 1, isNew = true },
		{ id = "Gold", stage = 2, isNew = true },
	}

	do
		local f = fixture()
		expect(#f.requests == 1 and f.requests[1].action == 1, "start asks the server for a snapshot")
		expect(#f.layoutsBuilt == 1 and f.layoutsBuilt[1] == f.playerGui, "start builds the screens in code")
		expect(#f.warnings == 0, "no warning while the artist's screens don't exist")
		f.snapshot(SNAPSHOT)
		local ui = f.buildUi()
		expect(ui.screen.Enabled == false, "binding hides the index screen")
		expect(ui.template.Visible == false, "binding hides the card template")
		expect(ui.badge.Visible == true and ui.count.Text == "3", "badge counts NEW catalog entries only")
		expect(ui.tabs.OresB.ProgressT.Text == "2/9", "ore progress ignores an invalid stage")
		expect(ui.tabs.ItemsB.ProgressT.Text == "1/24", "item progress")
		local alienTotal = if GameConfig.BURROWER.ENABLED then 5 else 4
		expect(ui.tabs.AliensB.ProgressT.Text == `2/{alienTotal}`, "alien progress")
		expect(ui.tabs.OresB.LabelT.Text == "ORES", "tab label")
		expect(
			ui.tabs.OresB.NewBadgeF.Visible and ui.tabs.ItemsB.NewBadgeF.Visible and ui.tabs.AliensB.NewBadgeF.Visible,
			"tab NEW badges"
		)

		ui.indexButton.Activated:Fire()
		expect(ui.screen.Enabled == true, "the button opens the screen")
		local cards = f.cards(ui)
		expect(count(cards) == 9, "the ores tab holds nine cards")
		expect(cards.Coal.NameT.Text == "Coal" and cards.Coal.NewBadgeF.Visible, "unlocked card, in title case")
		expect(cards.Silver.NameT.Text == "???" and not cards.Silver.NewBadgeF.Visible, "locked card")
		expect(cards.Gold.NameT.Text == "???", "a non-alien Defeated stage is not trusted")
		expect(cards.Coal.ModelM.ImageColor3 == IndexConfig.UI.UNLOCKED_IMAGE_COLOR, "unlocked model in colour")
		expect(cards.Silver.ModelM.ImageColor3 == IndexConfig.UI.LOCKED_IMAGE_COLOR, "locked model as a silhouette")
		local mounted = cards.Coal.ModelM:FindFirstChild("Coal")
		expect(mounted ~= nil and cards.Coal.ModelM.CurrentCamera ~= nil, "the card mounts its model and camera")
		expect(mounted.GameplayCollider.Transparency == 1, "the collider part is hidden")
		-- Coal is a metal ore: IndexConfig.MODELS.PITCH_DEGREES tilts it once at mount to show its vein.
		expect(mounted.pivots == 1, "a metal ore is tilted once at mount")
		expect(ui.detail.Visible == false, "no detail until a card is opened")

		f.tap(cards.Coal, 40)
		expect(ui.detail.Visible == false, "a drag that scrolls does not open a card")
		local requestsBefore = #f.requests
		f.tap(cards.Coal)
		expect(ui.detail.Visible == true and ui.detail.NameT.Text == "COAL", "a tap opens the detail")
		expect(
			cards.Coal:GetAttribute("Open") == true and cards.Iron:GetAttribute("Open") == false,
			"only the open entry's card is marked Open"
		)
		expect(ui.detail.RangeT.Text == "Comes into range at Shield Level 1", "detail range line")
		expect(ui.detail.CounterT.Visible == false, "ores have no counter line")
		expect(#f.requests == requestsBefore + 1, "opening a NEW entry sends one mark-seen")
		local seen = f.requests[#f.requests]
		expect(seen.action == 2 and seen.entryId == "Coal", "mark-seen names the entry")
		expect(ui.count.Text == "2" and not cards.Coal.NewBadgeF.Visible, "the NEW tag clears at once")
		expect(f.renderStepped:Count() == 1, "the detail model turns")
		expect(ui.detail:FindFirstChild("RewardPopF") == nil, "no coins are shown before the server pays")
		f.reward("Iron", IndexConfig.REWARD.COINS)
		expect(ui.detail:FindFirstChild("RewardPopF") == nil, "a reward for a card not showing shows nothing")
		f.reward("Coal", IndexConfig.REWARD.COINS)
		local pop = ui.detail:FindFirstChild("RewardPopF")
		expect(pop ~= nil and pop.Active == false, "the server's reward shows a pop that never takes taps")
		expect(pop.AmountT.Text == `+{IndexConfig.REWARD.COINS}` and pop.AmountT.TextTransparency == 0, "pop amount")
		f.flush()
		f.flush()
		expect(ui.detail:FindFirstChild("RewardPopF") == nil, "the pop removes itself")
		f.tap(cards.Coal)
		expect(#f.requests == requestsBefore + 1, "a seen entry is not sent twice")
		expect(f.renderStepped:Count() == 1, "reopening keeps one turning connection")
		f.renderStepped:Fire(0.5)
		expect((ui.detailModel:FindFirstChild("Coal") :: any).pivots == 2, "the turn pivots the tilted detail model")

		local detailModel = ui.detailModel:FindFirstChild("Coal")
		f.snapshot({
			{ id = "Coal", stage = 1, isNew = false },
			{ id = "Iron", stage = 1, isNew = false },
			{ id = "RationBar", stage = 1, isNew = true },
			{ id = "SwordAlien", stage = 2, isNew = true },
			{ id = "RifleAlien", stage = 1, isNew = false },
		})
		expect(ui.detailModel:FindFirstChild("Coal") == detailModel, "an unchanged snapshot keeps the turning model")
		f.snapshot({
			{ id = "Coal", stage = 1, isNew = true },
			{ id = "Iron", stage = 1, isNew = false },
			{ id = "RationBar", stage = 1, isNew = true },
			{ id = "SwordAlien", stage = 2, isNew = true },
			{ id = "RifleAlien", stage = 1, isNew = false },
		})
		local beforeResend = #f.requests
		f.tap(cards.Coal)
		expect(#f.requests == beforeResend + 1, "an entry still NEW in a snapshot is marked seen again")

		ui.detail.AbsolutePosition = Vector3.new(0, 0, 0)
		f.tap(cards.Silver)
		expect(ui.detail.NameT.Text == "COAL", "a tap on the visible detail panel does not open the card under it")
		ui.detail.AbsolutePosition = Vector3.new(500, 0, 0)

		ui.back.Activated:Fire()
		expect(ui.detail.Visible == false and f.renderStepped:Count() == 0, "back closes the detail and its turn")
		expect(cards.Coal:GetAttribute("Open") == false, "back clears the Open mark")

		ui.tabs.AliensB.Activated:Fire()
		cards = f.cards(ui)
		expect(
			count(cards) == (if GameConfig.BURROWER.ENABLED then 5 else 4),
			`the aliens tab holds every alien card (got {count(cards)})`
		)
		expect(cards.SwordAlien.DefeatedF.Visible and not cards.RifleAlien.DefeatedF.Visible, "defeated check")
		expect(cards.SwordAlien.NameT.Text == "Sword Alien", `alien card name (got {cards.SwordAlien.NameT.Text})`)
		local alienModel = cards.SwordAlien.ModelM:FindFirstChild("SwordAlien") :: any
		expect(
			IndexConfig.MODELS.YAW_DEGREES.SwordAlien ~= nil and alienModel ~= nil and alienModel.pivots == 1,
			"a model with a yaw is turned once, not its camera"
		)
		f.tap(cards.RifleAlien)
		expect(ui.detail.CounterT.Text == IndexConfig.COPY.COUNTER_LOCKED, "counter hidden until Defeated")
		expect(ui.detail.CounterT.Visible == true, "aliens show the counter line")
		f.tap(cards.SwordAlien)
		expect(ui.detail.CounterT.Text == IndexConfig.ENTRIES.Aliens[1].counter, "counter shown at Defeated")
		f.tap(cards.BruteAlien)
		expect(ui.detail.NameT.Text == "???" and ui.detail.BodyT.Text == "", "a locked entry shows only ???")
		expect(ui.detail.CounterT.Visible == false, "a locked alien hides its counter line")

		f.snapshot({ { id = "SwordAlien", stage = 2, isNew = false } })
		expect(ui.count.Text == "0" and ui.badge.Visible == false, "a server snapshot replaces local state")

		local openAttribute = IndexConfig.UI.HUD_BUTTON.OPEN_ATTRIBUTE
		expect(f.player:GetAttribute(openAttribute) == true, "an open index marks the player for the lobby HUD")
		expect(
			(f.panelsOpened or 0) >= 1 and f.panelsRegistered == "Index",
			"opening the index closes the other panels"
		)
		ui.close.Activated:Fire()
		expect(count(f.cards(ui)) == 0, "closing destroys the cards and their models")
		expect(f.player:GetAttribute(openAttribute) == false, "closing clears the open mark")
		ui.indexButton.Activated:Fire()
		f.flush()
		expect(ui.screen.Enabled == true, "a stale close delay cannot hide a reopened screen")
		ui.close.Activated:Fire()
		f.flush()
		expect(ui.screen.Enabled == false, "the screen disables after the close tween")
		ui.indexButton.Activated:Fire()
		ui.close.Activated:Fire()
		ui.indexButton.Activated:Fire()
		ui.close.Activated:Fire()
		f.flush()
		expect(ui.screen.Enabled == false, "rapid open and close ends closed")
	end
	do
		local f = fixture()
		local ui = f.buildUi()
		ui.indexButton.Activated:Fire()
		local cards = f.cards(ui)
		expect(cards.Coal.ModelM.ImageColor3 == IndexConfig.UI.LOCKED_IMAGE_COLOR, "locked before the snapshot")
		f.snapshot(SNAPSHOT)
		expect(cards.Coal.NameT.Text == "Coal", "a late snapshot unlocks an open card")
		expect(
			cards.Coal.ModelM.ImageColor3 == IndexConfig.UI.UNLOCKED_IMAGE_COLOR,
			"a late snapshot recolours its model"
		)
		ui.hud:Destroy()
		expect(ui.screen.Enabled == false, "losing the HUD hides the bound screen")
		expect(
			f.player:GetAttribute(IndexConfig.UI.HUD_BUTTON.OPEN_ATTRIBUTE) == false,
			"losing the HUD clears the open mark"
		)
		expect(ui.indexButton.Activated:Count() == 0, "the old button's connections are dropped")
	end
	do
		local f = fixture()
		f.player:SetAttribute("ReducedHudMotion", true)
		f.snapshot(SNAPSHOT)
		local ui = f.buildUi({ cardClass = "TextButton" })
		ui.indexButton.Activated:Fire()
		local cards = f.cards(ui)
		cards.Coal.Activated:Fire()
		expect(ui.detail.Visible == true, "a button card opens on Activated")
		expect(f.renderStepped:Count() == 0, "reduced motion stops the turning model")
	end
	do
		local f = fixture()
		f.snapshot(SNAPSHOT)
		local ui = f.buildUi()
		local artistScale = new("UIScale", "ArtistScale", ui.root)
		artistScale.Scale = 0.8
		ui.indexButton.Activated:Fire()
		ui.close.Activated:Fire()
		expect(
			artistScale.Scale == 0.8 and ui.root:FindFirstChild("IndexOpenScale") == nil,
			"an artist UIScale is left alone"
		)
	end
	do
		local f = fixture()
		local ui = f.buildUi({ missingGrid = true })
		ui.hud.Parent = nil
		ui.hud.Parent = f.playerGui
		expect(#f.warnings == 1, "an incomplete screen warns once")
		expect(ui.indexButton.Activated:Count() == 0, "an incomplete screen is never bound")
	end
	do
		local f = fixture()
		f.snapshot(SNAPSHOT)
		local first = f.buildUi()
		first.hud:Destroy()
		first.screen:Destroy()
		local second = f.buildUi()
		expect(second.count.Text == "3", "rebinds to replacement screens")
		second.indexButton.Activated:Fire()
		expect(second.screen.Enabled == true and count(f.cards(second)) == 9, "the replacement screen works")
	end
	do
		local f = fixture()
		f.snapshot(SNAPSHOT)
		local ui = f.buildUi()
		expect(ui.hud.Enabled == true, "the Index button shows with no lobby menu open")
		ui.indexButton.Activated:Fire()
		f.player:SetAttribute(CLASS_MENU_ATTRIBUTE, true)
		f.flush()
		expect(ui.hud.Enabled == false, "the class menu hides the Index button")
		expect(ui.screen.Enabled == false and count(f.cards(ui)) == 0, "the class menu closes an open index")
		ui.indexButton.Activated:Fire()
		expect(ui.screen.Enabled == false, "the index can't open behind the class menu")
		f.player:SetAttribute(CLASS_MENU_ATTRIBUTE, false)
		expect(ui.hud.Enabled == true, "closing the class menu brings the button back")
		f.player:SetAttribute(PARTY_PICKER_ATTRIBUTE, true)
		expect(ui.hud.Enabled == false, "the party picker hides the Index button")
		f.player:SetAttribute(CLASS_MENU_ATTRIBUTE, true)
		f.player:SetAttribute(PARTY_PICKER_ATTRIBUTE, nil)
		expect(ui.hud.Enabled == false, "the button stays hidden while either menu is open")
		f.player:SetAttribute(CLASS_MENU_ATTRIBUTE, false)
		expect(ui.hud.Enabled == true, "the button returns once both menus close")
		ui.indexButton.Activated:Fire()
		expect(ui.screen.Enabled == true, "the index opens again afterwards")
		ui.close.Activated:Fire()
		ui.indexButton.MouseButton1Down:Fire()
		local pressScale = ui.indexButton:FindFirstChild("IndexPressScale")
		expect(pressScale ~= nil and pressScale.Scale == IndexConfig.UI.PRESS_SCALE, "pressing dips the button")
		f.player:SetAttribute(PARTY_PICKER_ATTRIBUTE, true)
		expect(pressScale.Scale == 1, "hiding mid-press restores the button's size")
	end
	do
		-- The artist's LobbyHUD alone: the index screen is built in code (LobbyIndexButton adds the
		-- button to that HUD), and nothing warns.
		local f = fixture({ starterScreens = true })
		expect(#f.layoutsBuilt == 1, "a place that ships only the artist's HUD gets the code-built screen")
		expect(#f.warnings == 0, "shipping only the artist's HUD doesn't warn")
	end
	do
		-- The layout's sizing is pure maths; the Roblox build is checked in Studio.
		local layoutChunk = assert(loadstring(sources.IndexLayout, "IndexLayout"))
		setfenv(
			layoutChunk,
			setmetatable({
				game = {
					GetService = function(_self: any, name: string): any
						return node(name)
					end,
				},
				require = function(ref: any): any
					return assert(({ IndexConfig = IndexConfig } :: any)[ref.Name], ref.Name)
				end,
			}, { __index = host }) :: any
		)
		local Layout = layoutChunk()
		local L = IndexConfig.UI.LAYOUT
		for _, case in { { L.PHONE, 4, "phone" }, { L.TABLET, 4, "tablet" }, { L.DESKTOP, 5, "desktop" } } do
			local reference: any, columns: number, label: string = case[1], case[2] :: number, case[3] :: string
			local size = Vector2.new(reference.WIDTH, reference.HEIGHT)
			local m = Layout.GetMetrics(size)
			for key, value in reference do
				expect(math.abs(m[key] - value) < 1e-6, `{label} metric {key} matches the Figma frame`)
			end
			local plan = Layout.GetPlan(size, m)
			expect(plan.columns == columns, `{label} grid has {columns} columns (got {plan.columns})`)
			expect(plan.columnWidth >= reference.DETAIL_WIDTH - 1, `{label} entry panel keeps its width`)
			expect(
				plan.columnX + plan.columnWidth <= size.X - m.SIDE_MARGIN + 1e-6,
				`{label} grid and entry panel fit the screen`
			)
		end
		local studio = Layout.GetMetrics(Vector2.new(1365, 768))
		expect(
			studio.CARD_WIDTH > L.TABLET.CARD_WIDTH and studio.CARD_WIDTH < L.DESKTOP.CARD_WIDTH,
			"a size between tablet and desktop interpolates"
		)
		local notch = Vector2.new(750, 369)
		local notchMetrics = Layout.GetMetrics(notch)
		expect(Layout.GetPlan(notch, notchMetrics).columns >= 3, "a notched phone's safe area keeps 3 columns")
		expect(notchMetrics.BODY_TEXT >= L.PHONE.BODY_TEXT, "text never drops below the phone size")
		local tiny = Vector2.new(320, 240)
		expect(Layout.GetPlan(tiny, Layout.GetMetrics(tiny)).columns == 1, "a tiny screen still gets one column")
	end
	for _, attribute in { PARTY_PICKER_ATTRIBUTE, CLASS_MENU_ATTRIBUTE } do
		local f = fixture()
		f.player:SetAttribute(attribute, true)
		local ui = f.buildUi()
		expect(ui.hud.Enabled == false, `screens bound while {attribute} is set start hidden`)
		ui.hud:Destroy()
		ui.screen:Destroy()
		local replacement = f.buildUi()
		expect(replacement.hud.Enabled == false, `replacement screens stay hidden while {attribute} is set`)
		f.player:SetAttribute(attribute, false)
		expect(replacement.hud.Enabled == true, `the replacement button returns when {attribute} clears`)
	end
	return { casesTested = checks }
end

return Tests
