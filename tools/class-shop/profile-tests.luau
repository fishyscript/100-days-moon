--!strict
-- Standalone boundary fixtures, not a Roblox engine or datastore simulation.
-- Production module text is embedded unchanged by run-profile-tests.mjs.
local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = copy(v)
	end
	return out
end
local function signal()
	local listeners = {}
	local s = {}
	function s:Connect(callback)
		local c = { Connected = true }
		function c:Disconnect()
			self.Connected = false
		end
		table.insert(listeners, { c, callback })
		return c
	end
	function s:Fire(...)
		for _, v in table.clone(listeners) do
			if v[1].Connected then
				v[2](...)
			end
		end
	end
	return s
end
local clientUtcOverride: number? = nil
local now, utcNow, draws, queue = 0, 86400 * 20 + 100, 0, {}
-- `draws` counts stock rolls. Each roll samples once per class whose stock is
-- random, so the raw sample count is divided by that number (set below, once
-- ClassConfig can be loaded).
local samplesPerRoll, rawSamples = 1, 0
local function sample()
	rawSamples += 1
	draws = rawSamples // samplesPerRoll
	return 0.1
end
local function schedule(at, thread, args)
	table.insert(queue, { at = at, thread = thread, args = args or {} })
end
local taskFixture = {}
function taskFixture.cancel(thread)
	for i = #queue, 1, -1 do
		if queue[i].thread == thread then
			table.remove(queue, i)
		end
	end
end
function taskFixture.spawn(callback, ...)
	schedule(now, coroutine.create(callback), { ... })
end
function taskFixture.delay(delay, callback, ...)
	local thread = coroutine.create(callback)
	schedule(now + delay, thread, { ... })
	return thread
end
function taskFixture.wait(delay)
	return coroutine.yield(delay or 0.01)
end
local function advance(seconds)
	local target, steps = now + seconds, 0
	while true do
		local index, at = nil, math.huge
		for i, entry in queue do
			if entry.at <= target and entry.at < at then
				index, at = i, entry.at
			end
		end
		if index == nil then
			break
		end
		steps += 1
		assert(steps < 10000, "Scheduler did not settle")
		local entry = table.remove(queue, index)
		utcNow += entry.at - now
		now = entry.at
		local ok, delay = coroutine.resume(entry.thread, table.unpack(entry.args))
		assert(ok, delay)
		if coroutine.status(entry.thread) ~= "dead" then
			schedule(now + (delay or 0.01), entry.thread)
		end
	end
	utcNow += target - now
	now = target
end
local function node(path)
	return setmetatable({ _path = path }, {
		__index = function(_, key)
			if key == "WaitForChild" or key == "FindFirstChild" then
				return function(_, child)
					return node(path .. "." .. child)
				end
			end
			return node(path .. "." .. key)
		end,
	})
end
local vecMeta = {}
local function vector(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z or 0 }, vecMeta)
end
vecMeta.__sub = function(a, b)
	return vector(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vecMeta.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	end
end
local function object(className, children)
	local o = children or {}
	function o:IsA(name)
		return name == className
	end
	function o:FindFirstChild(name)
		return rawget(self, name)
	end
	function o:FindFirstChildOfClass(name)
		for _, v in self do
			if type(v) == "table" and v.IsA and v:IsA(name) then
				return v
			end
		end
		return nil
	end
	return o
end
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), members = {} }
function players:GetPlayers()
	return table.clone(self.members)
end
function players:GetPlayerByUserId(id)
	for _, p in self.members do
		if p.UserId == id then
			return p
		end
	end
	return nil
end
local workspaceFixture = object("Workspace", {
	ClassNPC = object("Model", {
		UpperTorso = object("BasePart", {
			Position = vector(0, 0, 0),
			ClassPrompt = object("ProximityPrompt", { Enabled = true, MaxActivationDistance = 15 }),
		}),
	}),
})
local guidSequence = 0
local studio = true
local services = {
	MemoryStoreService = {
		GetHashMap = function()
			return {}
		end,
	},
	TeleportService = {},
	HttpService = {
		GenerateGUID = function()
			guidSequence += 1
			return "integration-guid-" .. guidSequence
		end,
	},
	Players = players,
	ReplicatedStorage = node("ReplicatedStorage"),
	ServerScriptService = node("ServerScriptService"),
	Workspace = workspaceFixture,
	RunService = {
		IsStudio = function()
			return studio
		end,
		IsClient = function()
			return false
		end,
	},
	AnalyticsService = {},
}
local packets = {}
local function packet(name)
	if not packets[name] then
		local p = { sent = {} }
		p.listen = function(callback)
			p.callback = callback
		end
		p.send = function(data)
			table.insert(p.sent, copy(data))
		end
		p.sendTo = function(data, player)
			table.insert(p.sent, { data = copy(data), player = player })
		end
		packets[name] = p
	end
	return packets[name]
end
local packetTable = setmetatable({}, {
	__index = function(_, name)
		return packet(name)
	end,
})
local persisted, activeProfiles, saveMode, saveDelay = {}, {}, "success", 0
local savedSettingsOverrides = nil
local template, store = nil, {}
local loadDelay = 0
function store:StartSessionAsync(key, options)
	if loadDelay > 0 then
		taskFixture.wait(loadDelay)
	end
	if options.Cancel() then
		return nil
	end
	local p = {
		Data = copy(persisted[key] or template),
		LastSavedData = copy(persisted[key]),
		OnSessionEnd = signal(),
		OnAfterSave = signal(),
		active = true,
		saves = 0,
	}
	function p:IsActive()
		return self.active
	end
	function p:AddUserId(_) end
	function p:Reconcile()
		local function reconcile(target, defaults)
			for key, value in defaults do
				if target[key] == nil then
					target[key] = copy(value)
				elseif type(target[key]) == "table" and type(value) == "table" then
					reconcile(target[key], value)
				end
			end
		end
		reconcile(self.Data, template)
	end
	function p:MessageHandler(callback)
		self.handler = callback
	end
	function p:Save()
		self.saves += 1
		if saveMode == "drop" then
			return
		end
		local data = copy(self.Data)
		if saveMode == "wrongRevision" then
			data.Classes.Revision -= 1
		end
		if savedSettingsOverrides then
			for key, value in savedSettingsOverrides do
				data.Settings[key] = value
			end
		end
		local function finish()
			if not self.active then
				return
			end
			persisted[key], self.LastSavedData = copy(data), copy(data)
			self.OnAfterSave:Fire(copy(data))
		end
		if saveDelay > 0 then
			taskFixture.delay(saveDelay, finish)
		else
			finish()
		end
	end
	function p:EndSession()
		self.active = false
		self.OnSessionEnd:Fire()
	end
	activeProfiles[key] = p
	return p
end
local profileStore = { OnError = signal(), OnCriticalToggle = signal() }
function profileStore.New(_, initial)
	template = copy(initial)
	return { Mock = store }
end
-- What the ShopPolicy stub answers; `listeners` are its OnChanged callbacks.
local policyFixture = { known = true, restricted = false, listeners = {} }
local function firePolicy(player)
	for _, callback in policyFixture.listeners do
		callback(player)
	end
end
local loaded = {
	ProfileStore = profileStore,
	FoundationNetwork = {
		Packets = packetTable,
		SettingsAction = {
			Sync = 1,
			SetReducedHudMotion = 2,
			SetMusicVolume = 3,
			SetSoundEffectsVolume = 4,
			SetPerformanceMode = 5,
			SetCameraShake = 6,
			SetCameraSensitivity = 7,
			SetReturnWaypoint = 8,
		},
	},

	ByteNet = {
		uint8 = "uint8",
		uint16 = "uint16",
		uint32 = "uint32",
		float32 = "float32",
		float64 = "float64",
		bool = "bool",
		string = "string",
		array = function(v)
			return { array = v }
		end,
		struct = function(v)
			return v
		end,
		definePacket = function(v)
			return v
		end,
		defineNamespace = function(_, callback)
			local definitions = callback()
			for name, value in definitions do
				packet(name).schema = value.value
			end
			return packetTable
		end,
	},
}
local globals = getfenv()
local loadModule
loadModule = function(reference)
	local name = type(reference) == "string" and reference or reference._path:match("[^.]+$")
	if loaded[name] ~= nil then
		return loaded[name]
	end
	if name == "GameConfig" then
		loaded[name] = {
			FOUNDATION = loadModule("FoundationConfig"),
			CLASSES = loadModule("ClassConfig"),
			LOBBY_CLASSES = loadModule("ClassMenuConfig"),
			LOBBY_QUEUE = { MAX_PARTY_SIZE = 4, ZONE_INDEX_ATTRIBUTE_NAME = "QueueZoneIndex" },
			RUN = loadModule("GameConfigRun"),
			INFINITE_MODE = loadModule("GameConfigInfiniteMode"),
		}
		return loaded[name]
	end
	if name == "ShopPolicy" then
		-- The region check is PolicyService. Flows default to an unrestricted
		-- player; the shop suite flips `policyFixture` to test the wait and a ban.
		loaded[name] = {
			Start = function() end,
			IsKnown = function()
				return policyFixture.known
			end,
			IsRestricted = function()
				return not policyFixture.known or policyFixture.restricted
			end,
			AwaitRestricted = function()
				return not policyFixture.known or policyFixture.restricted
			end,
			OnChanged = function(callback)
				table.insert(policyFixture.listeners, callback)
				return { Disconnect = function() end }
			end,
		}
		return loaded[name]
	end
	if name == "IndexRules" then
		-- The real rules read the full GameConfig and are covered by IndexRulesTests;
		-- profile boundary tests only need the saved shape.
		loaded[name] = {
			CreateEmpty = function()
				return { Revision = 0, Entries = {} }
			end,
			Normalize = function(raw)
				return if type(raw) == "table" then raw else { Revision = 0, Entries = {} }
			end,
		}
		return loaded[name]
	end
	assert(sources[name], "Missing module " .. tostring(name))
	local chunk = assert(loadstring(sources[name], "@" .. name))
	local fakeOs = table.clone(os)
	fakeOs.clock = function()
		return now
	end
	fakeOs.time = function()
		if name == "ClassShopController" and clientUtcOverride then
			return clientUtcOverride
		end
		return utcNow
	end
	local env = setmetatable({
		require = loadModule,
		script = node(name),
		game = {
			GetService = function(_, key)
				assert(services[key], key)
				return services[key]
			end,
		},
		Instance = {
			new = function(class)
				assert(class == "BindableEvent")
				local s = signal()
				return {
					Event = s,
					Fire = function(_, ...)
						s:Fire(...)
					end,
				}
			end,
		},
		task = taskFixture,
		Random = {
			new = function()
				return {
					NextNumber = function()
						return sample()
					end,
				}
			end,
		},
		os = fakeOs,
		warn = function(...)
			print("WARN", ...)
		end,
		Color3 = {
			new = function(...)
				return { ... }
			end,
			fromRGB = function(...)
				return { ... }
			end,
		},
		Vector2 = { new = vector },
		UDim2 = {
			new = function(...)
				return { ... }
			end,
			fromScale = function(...)
				return { ... }
			end,
		},
		Enum = node("Enum"),
	}, { __index = globals })
	setfenv(chunk, env)
	loaded[name] = chunk()
	return loaded[name]
end
do
	local classConfig = loadModule("ClassConfig")
	local normal, lucky = 0, 0
	for _, id in classConfig.SHOP_ORDER do
		if classConfig.SHOP.STOCK_ODDS[id].normal < 1 then
			normal += 1
		end
		if classConfig.SHOP.STOCK_ODDS[id].lucky < 1 then
			lucky += 1
		end
	end
	-- `draws` assumes normal and Lucky rolls sample the same number of times.
	assert(normal == lucky and normal > 0, "normal and Lucky rolls sample a different number of classes")
	samplesPerRoll = normal
end
local function addPlayer(id)
	local p = {
		UserId = id,
		Name = "Fixture" .. id,
		Parent = players,
		attrs = {},
		Character = object("Model", {
			Humanoid = object("Humanoid", { Health = 100, MaxHealth = 100 }),
			HumanoidRootPart = object("BasePart", { Position = vector(0, 0, 0) }),
		}),
	}
	function p:SetAttribute(k, v)
		self.attrs[k] = v
	end
	function p:GetAttribute(k)
		return self.attrs[k]
	end
	function p:Kick(message)
		self.kicked = message
	end
	table.insert(players.members, p)
	players.PlayerAdded:Fire(p)
	advance(0)
	return p
end
local function removePlayer(p)
	p.Parent = nil
	players.PlayerRemoving:Fire(p)
	table.remove(players.members, table.find(players.members, p))
end
local checks = 0
local function check(ok, message)
	assert(ok, message)
	checks += 1
end
if suite == "controller" then
	local controller = nil
	local namespaceValue = { Value = "" }
	function namespaceValue:GetPropertyChangedSignal(_)
		return {
			Wait = function()
				taskFixture.wait(0.1)
			end,
		}
	end
	services.RunService.IsClient = function()
		return true
	end
	services.ReplicatedStorage.WaitForChild = function(_, name)
		if name == "BytenetStorage" then
			return {
				WaitForChild = function()
					return namespaceValue
				end,
			}
		end
		return node("ReplicatedStorage." .. name)
	end
	taskFixture.spawn(function()
		controller = loadModule("ClassShopController")
	end)
	advance(0.5)
	check(controller == nil and #packet("ClassCommand").sent == 0, "client registered before namespace readiness")
	namespaceValue.Value = "ready"
	advance(0.2)
	check(controller ~= nil, "namespace readiness did not unblock controller")
	local network = loadModule("ClassNetwork")
	local sent = packet("ClassCommand").sent
	controller.Init()
	local function deliver(sequence, overrides)
		local value = {
			requestId = 0,
			snapshotSequence = sequence,
			revision = 7,
			ready = true,
			starDust = 100,
			equippedClassId = "Astronaut",
			ownedClassIds = { "Astronaut" },
			busy = false,
			message = "",
			stockReady = true,
			stockDay = 20,
			stockRollSerial = 1,
			inStockClassIds = { "Astronaut", "Prospector" },
			resetAt = utcNow + 10,
			luckyAvailable = true,
			resultRequestId = 0,
			resultCode = "",
		}
		for k, v in overrides or {} do
			value[k] = v
		end
		packet("ClassSnapshot").callback(value)
		return value
	end
	check(not controller.RequestAction("Prospector"), "initial loading allowed spend")
	deliver(10)
	deliver(9, { starDust = 0 })
	check(
		controller.GetSnapshot().snapshotSequence == 10 and controller.GetSnapshot().starDust == 100,
		"delayed_snapshot_does_not_regress"
	)
	local incoming = deliver(11)
	table.clear(incoming.ownedClassIds)
	table.clear(incoming.inStockClassIds)
	local snapshot = controller.GetSnapshot()
	check(#snapshot.ownedClassIds == 1 and #snapshot.inStockClassIds == 2, "incoming arrays alias controller state")
	table.clear(snapshot.ownedClassIds)
	table.clear(snapshot.inStockClassIds)
	check(#controller.GetSnapshot().inStockClassIds == 2, "outgoing arrays alias controller state")
	check(controller.RequestAction("Prospector"), "unlock rejected")
	local request = sent[#sent]
	check(request.expectedRevision == 7 and request.action == 2, "unlock missing revision")
	deliver(12, { requestId = request.requestId, busy = true, resultRequestId = 0 })
	check(controller.GetSnapshot().busy, "pending response cleared awaiting")
	controller.SetMenuOpen(false)
	controller.SetMenuOpen(true)
	deliver(13, { resultRequestId = request.requestId + 99, resultCode = "InsufficientFunds" })
	check(controller.GetSnapshot().busy, "unrelated result cleared awaiting")
	advance(36)
	local unlocks, rerolls = 0, 0
	for _, v in sent do
		if v.action == 2 then
			unlocks += 1
		elseif v.action == 4 then
			rerolls += 1
		end
	end
	check(sent[#sent].action == 1 and unlocks == 1 and rerolls == 0, "timeout_reads_without_replaying")
	check(not controller.GetSnapshot().ready and controller.GetSnapshot().busy, "timeout forgot pending transaction")
	deliver(14, {
		resultRequestId = request.requestId,
		resultCode = "Unlocked",
		revision = 8,
		starDust = 0,
		ownedClassIds = { "Astronaut", "Prospector" },
		equippedClassId = "Prospector",
	})
	check(
		not controller.GetSnapshot().busy and controller.GetSnapshot().starDust == 0,
		"lost success not recovered through Sync"
	)
	check(not controller.RequestReroll(false), "local insufficient balance spent")
	deliver(15, { starDust = 100 })
	check(controller.RequestReroll(false), "reroll rejected")
	request = sent[#sent]
	advance(36)
	deliver(16, { resultRequestId = request.requestId, resultCode = "InsufficientFunds" })
	check(
		not controller.GetSnapshot().busy and controller.GetSnapshot().resultCode == "InsufficientFunds",
		"lost rejection not recovered by stable result code"
	)
	check(not controller.RequestAction("Medic"), "hidden legacy class sent")
	deliver(17, { stockReady = false })
	check(not controller.RequestReroll(false), "uninitialized stock spent")
	deliver(18, { resetAt = utcNow - 1 })
	check(not controller.RequestAction("Prospector"), "expired stock spent")
	deliver(19, { luckyAvailable = false })
	check(not controller.RequestReroll(true), "unavailable Lucky sent")
	-- Modular half-range ordering: walk forward less than half the uint32 range.
	deliver(2147483660)
	deliver(4294967290)
	deliver(2)
	check(controller.GetSnapshot().snapshotSequence == 2, "sequence wrap rejected")
	deliver(4294967295)
	check(controller.GetSnapshot().snapshotSequence == 2, "pre-wrap stale response accepted")

	deliver(3, { resetAt = utcNow + 5 })
	controller.SetMenuOpen(true)
	local beforeExpiry = #sent
	advance(5)
	check(
		#sent == beforeExpiry + 1 and sent[#sent].action == 1 and not controller.GetSnapshot().stockReady,
		"expiry scheduler did not Sync/disable spend"
	)
	deliver(4, { resetAt = utcNow + 5 })
	controller.SetMenuOpen(false)
	local afterClose = #sent
	advance(6)
	check(#sent == afterClose, "closed view left expiry request scheduled")
	deliver(5, { ownedClassIds = { "Astronaut", "Prospector" }, inStockClassIds = { "Astronaut" } })
	check(controller.RequestAction("Prospector") and sent[#sent].action == 3, "owned unavailable stock could not equip")
	request = sent[#sent]
	deliver(6, { resultRequestId = request.requestId, resultCode = "Equipped", equippedClassId = "Prospector" })
	deliver(7, { starDust = 0 })
	check(controller.RequestReroll(true) and sent[#sent].action == 5, "Studio Lucky simulation charged Coins")
	request = sent[#sent]
	deliver(8, { resultRequestId = request.requestId, resultCode = "LuckyRerolled" })
	local beforeDuplicate = controller.GetSnapshot().starDust
	deliver(8, { starDust = 0 })
	check(controller.GetSnapshot().starDust == beforeDuplicate, "equal sequence regressed state")

	deliver(9, { ready = false })
	local beforeRetry = #sent
	taskFixture.spawn(controller.Start)
	advance(3.1)
	check(
		#sent == beforeRetry + 2 and sent[#sent].action == network.Action.Sync,
		"readiness retry did not send only reads"
	)
	print("ClassShopController PASS", checks, "network reconciliation cases")
	return
end
if suite == "settings" then
	loaded.FoundationNetwork = nil
end
local data = loadModule("PlayerDataService")
data.Init()
if suite == "settings" then
	local config = loadModule("FoundationConfig")
	local defaults = config.SETTINGS.DEFAULTS
	local action = loadModule("FoundationNetwork").SettingsAction
	local profileTemplate = loadModule("ProfileTemplate")
	local nextPlayerId = 3000
	local function newPlayer(settings)
		nextPlayerId += 1
		local seed = profileTemplate.Create()
		seed.Settings = settings
		persisted[config.PROFILE.KEY_PREFIX .. nextPlayerId] = seed
		return addPlayer(nextPlayerId)
	end
	local function assertSettings(actual, expected, context)
		for name in defaults do
			check(actual[name] == expected[name], context .. ": " .. name)
		end
	end
	local function send(p, request)
		packet("SettingsRequest").callback(request, p)
	end
	local function commit(p, command, value)
		send(p, { action = command, revision = 0, enabled = value, value = value })
	end
	local function current(p)
		return activeProfiles[config.PROFILE.KEY_PREFIX .. p.UserId]
	end
	local function snapshot(p)
		local sent = packet("ProfileSnapshot").sent
		for i = #sent, 1, -1 do
			if sent[i].player == p then
				return sent[i].data
			end
		end
		error("missing profile snapshot")
	end
	local function assertPublished(p, expected)
		local actual = snapshot(p)
		local fields = {
			ReducedHudMotion = "reducedHudMotion",
			MusicVolume = "musicVolume",
			SoundEffectsVolume = "soundEffectsVolume",
			PerformanceMode = "performanceMode",
			CameraShake = "cameraShake",
			CameraSensitivity = "cameraSensitivity",
			ReturnWaypoint = "returnWaypoint",
		}
		for name, field in fields do
			check(p:GetAttribute(name) == expected[name], "attribute " .. name)
			check(actual[field] == expected[name], "snapshot " .. field)
		end
	end
	check(config.PROFILE.SCHEMA_VERSION == 3 and profileTemplate.Create().SchemaVersion == 3, "settings bumped schema")
	assertSettings(profileTemplate.Create().Settings, defaults, "template defaults")
	for _, settings in { {}, { ReducedHudMotion = true }, "bad settings" } do
		local p = newPlayer(settings)
		local expected = copy(defaults)
		if type(settings) == "table" and settings.ReducedHudMotion then
			expected.ReducedHudMotion = true
		end
		assertSettings(data.GetProfileData(p).Settings, expected, "legacy normalization")
		assertPublished(p, expected)
		removePlayer(p)
	end
	for _, case in
		{
			{ value = nil, expected = 1 },
			{ value = 0 / 0, expected = 1 },
			{ value = math.huge, expected = 1 },
			{ value = -math.huge, expected = 1 },
			{ value = "0.4", expected = 1 },
			{ value = false, expected = 1 },
			{ value = {}, expected = 1 },
			{ value = -0.2, expected = 0 },
			{ value = 2, expected = 1 },
			{ value = 0.375, expected = 0.375 },
		}
	do
		local p = newPlayer({ MusicVolume = case.value, SoundEffectsVolume = case.value })
		local settings = data.GetProfileData(p).Settings
		check(
			settings.MusicVolume == case.expected and settings.SoundEffectsVolume == case.expected,
			"volume normalization"
		)
		removePlayer(p)
	end
	-- Camera sensitivity: missing, non-finite or non-number saves take the default; others clamp.
	local sensitivityDefault = defaults.CameraSensitivity
	check(sensitivityDefault == 0.8, "camera sensitivity default")
	for _, case in
		{
			{ value = nil, expected = sensitivityDefault },
			{ value = 0 / 0, expected = sensitivityDefault },
			{ value = math.huge, expected = sensitivityDefault },
			{ value = -math.huge, expected = sensitivityDefault },
			{ value = "1.5", expected = sensitivityDefault },
			{ value = true, expected = sensitivityDefault },
			{ value = {}, expected = sensitivityDefault },
			{ value = 0, expected = config.SETTINGS.MIN_CAMERA_SENSITIVITY },
			{ value = 0.1, expected = config.SETTINGS.MIN_CAMERA_SENSITIVITY },
			{ value = 9, expected = config.SETTINGS.MAX_CAMERA_SENSITIVITY },
			{ value = 1.25, expected = 1.25 },
		}
	do
		local p = newPlayer({ CameraSensitivity = case.value })
		check(data.GetProfileData(p).Settings.CameraSensitivity == case.expected, "camera sensitivity normalization")
		check(p:GetAttribute("CameraSensitivity") == case.expected, "camera sensitivity attribute")
		check(snapshot(p).cameraSensitivity == case.expected, "camera sensitivity snapshot")
		removePlayer(p)
	end
	for _, value in { true, false, "false", 0, 1, {} } do
		local p = newPlayer({
			ReducedHudMotion = value,
			PerformanceMode = value,
			CameraShake = value,
			ReturnWaypoint = value,
		})
		local settings = data.GetProfileData(p).Settings
		check(settings.ReducedHudMotion == (value == true), "reduced motion normalization")
		check(settings.PerformanceMode == (value == true), "performance normalization")
		check(settings.CameraShake == (value ~= false), "camera normalization")
		check(settings.ReturnWaypoint == (value ~= false), "base marker normalization")
		check(p:GetAttribute("ReturnWaypoint") == (value ~= false), "base marker attribute")
		check(snapshot(p).returnWaypoint == (value ~= false), "base marker snapshot")
		removePlayer(p)
	end
	loadDelay = 1
	local notReady = newPlayer({ MusicVolume = 0.4, CameraShake = false })
	send(notReady, { action = action.Sync })
	check(not snapshot(notReady).ready, "not-ready Sync claims ready")
	assertPublished(notReady, defaults)
	advance(0.21)
	commit(notReady, action.SetMusicVolume, 0.8)
	advance(1)
	loadDelay = 0
	check(data.GetProfileData(notReady).Settings.MusicVolume == 0.4, "request changed an unloaded profile")
	removePlayer(notReady)

	local commands = {
		{ action = action.SetReducedHudMotion, name = "ReducedHudMotion", value = true },
		{ action = action.SetMusicVolume, name = "MusicVolume", value = 0.375 },
		{ action = action.SetSoundEffectsVolume, name = "SoundEffectsVolume", value = 0.625 },
		{ action = action.SetPerformanceMode, name = "PerformanceMode", value = true },
		{ action = action.SetCameraShake, name = "CameraShake", value = false },
		{ action = action.SetCameraSensitivity, name = "CameraSensitivity", value = 1.5 },
		{ action = action.SetReturnWaypoint, name = "ReturnWaypoint", value = false },
	}
	for _, command in commands do
		local p = newPlayer({})
		local profile = current(p)
		local expected = copy(defaults)
		local before = #packet("ProfileSnapshot").sent
		commit(p, command.action, command.value)
		expected[command.name] = command.value
		assertSettings(profile.Data.Settings, expected, "accepted mutation")
		assertPublished(p, expected)
		check(#packet("ProfileSnapshot").sent == before + 1, "accepted mutation did not publish once")
		commit(p, command.action, defaults[command.name])
		assertSettings(profile.Data.Settings, expected, "cooldown")
		advance(0.21)
		commit(p, command.action, command.value)
		check(#packet("ProfileSnapshot").sent == before + 1 and profile.saves == 0, "unchanged request was not a no-op")
		advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS)
		check(profile.saves == 1, "debounced mutation did not save exactly once")
		assertSettings(profile.LastSavedData.Settings, expected, "persisted settings")
		advance(0.21)
		commit(p, command.action, command.value)
		advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS)
		check(profile.saves == 1, "unchanged request scheduled another save")
		removePlayer(p)
	end
	-- Performance Mode records whether the player chose it. Saves from before the flag
	-- count "on" as a choice, since it was never the default.
	local chosenName = config.SETTINGS.PERFORMANCE_MODE_CHOSEN_ATTRIBUTE
	check(profileTemplate.Create().Settings.PerformanceModeChosen == false, "template starts unchosen")
	for _, case in { { saved = true, chosen = true }, { saved = false, chosen = false } } do
		local p = newPlayer({ PerformanceMode = case.saved })
		check(data.GetProfileData(p).Settings.PerformanceModeChosen == case.chosen, "legacy chosen migration")
		check(p:GetAttribute(chosenName) == case.chosen, "chosen attribute published")
		removePlayer(p)
	end
	local keptChoice = newPlayer({ PerformanceMode = false, PerformanceModeChosen = true })
	check(data.GetProfileData(keptChoice).Settings.PerformanceModeChosen == true, "saved choice kept")
	removePlayer(keptChoice)
	local firstChoice = newPlayer({})
	local firstProfile = current(firstChoice)
	local beforeChoice = #packet("ProfileSnapshot").sent
	commit(firstChoice, action.SetPerformanceMode, false)
	check(
		firstProfile.Data.Settings.PerformanceModeChosen == true and firstProfile.Data.Settings.PerformanceMode == false,
		"first choice of the saved value is recorded"
	)
	check(firstChoice:GetAttribute(chosenName) == true, "first choice publishes the flag")
	check(#packet("ProfileSnapshot").sent == beforeChoice + 1, "first choice publishes once")
	advance(0.21)
	commit(firstChoice, action.SetPerformanceMode, false)
	check(#packet("ProfileSnapshot").sent == beforeChoice + 1, "repeated choice is a no-op")
	advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS)
	check(
		firstProfile.saves == 1 and firstProfile.LastSavedData.Settings.PerformanceModeChosen == true,
		"choice persisted"
	)
	removePlayer(firstChoice)

	-- Camera sensitivity accepts both range endpoints.
	do
		local boundaryPlayer = newPlayer({})
		commit(boundaryPlayer, action.SetCameraSensitivity, config.SETTINGS.MIN_CAMERA_SENSITIVITY)
		check(
			data.GetProfileData(boundaryPlayer).Settings.CameraSensitivity == config.SETTINGS.MIN_CAMERA_SENSITIVITY,
			"minimum camera sensitivity was rejected"
		)
		advance(0.21)
		commit(boundaryPlayer, action.SetCameraSensitivity, config.SETTINGS.MAX_CAMERA_SENSITIVITY)
		check(
			data.GetProfileData(boundaryPlayer).Settings.CameraSensitivity == config.SETTINGS.MAX_CAMERA_SENSITIVITY
				and boundaryPlayer:GetAttribute("CameraSensitivity") == config.SETTINGS.MAX_CAMERA_SENSITIVITY
				and snapshot(boundaryPlayer).cameraSensitivity == config.SETTINGS.MAX_CAMERA_SENSITIVITY,
			"maximum camera sensitivity was rejected"
		)
		removePlayer(boundaryPlayer)
	end
	for _, command in { action.SetMusicVolume, action.SetSoundEffectsVolume } do
		local boundaryPlayer = newPlayer({})
		local before = #packet("ProfileSnapshot").sent
		commit(boundaryPlayer, command, config.SETTINGS.MIN_VOLUME)
		local name = if command == action.SetMusicVolume then "MusicVolume" else "SoundEffectsVolume"
		check(
			data.GetProfileData(boundaryPlayer).Settings[name] == config.SETTINGS.MIN_VOLUME,
			"minimum volume was rejected"
		)
		advance(0.21)
		commit(boundaryPlayer, command, config.SETTINGS.MAX_VOLUME)
		assertSettings(data.GetProfileData(boundaryPlayer).Settings, defaults, "volume endpoints accepted")
		check(#packet("ProfileSnapshot").sent == before + 2, "volume endpoints did not publish")
		removePlayer(boundaryPlayer)
	end
	local firstPlayer, secondPlayer = newPlayer({}), newPlayer({})
	commit(firstPlayer, action.SetMusicVolume, 0.2)
	commit(secondPlayer, action.SetMusicVolume, 0.3)
	check(
		data.GetProfileData(firstPlayer).Settings.MusicVolume == 0.2
			and data.GetProfileData(secondPlayer).Settings.MusicVolume == 0.3,
		"cooldown was shared between players"
	)
	removePlayer(firstPlayer)
	removePlayer(secondPlayer)
	local p = newPlayer({})
	local profile = current(p)
	local sentBeforeInvalid = #packet("ProfileSnapshot").sent
	for _, command in commands do
		local malformed = if command.name == "CameraSensitivity"
			then { 0 / 0, math.huge, -math.huge, 0, 0.19, 2.01, 5, "1.5", true, {} }
			elseif type(command.value) == "number" then { 0 / 0, math.huge, -math.huge, -0.1, 5, "0.5", true, {} }
			else { 0 / 0, math.huge, 5, "true", {} }
		for _, value in malformed do
			commit(p, command.action, value)
			advance(0.21)
		end
		send(p, { action = command.action })
		advance(0.21)
	end
	for _, badAction in { 0 / 0, math.huge, -1, 0, 3.5, 9, 255, "3", {}, false } do
		send(p, { action = badAction, value = 0.5, enabled = true })
		advance(0.21)
	end
	for _, badRequest in { "request", false, 5 } do
		send(p, badRequest)
	end
	send(p, nil)
	send(nil, { action = action.SetMusicVolume, value = 0.5 })
	send({ Parent = nil }, { action = action.SetMusicVolume, value = 0.5 })
	assertSettings(profile.Data.Settings, defaults, "invalid mutation")
	check(
		profile.saves == 0 and #packet("ProfileSnapshot").sent == sentBeforeInvalid,
		"invalid request published or saved"
	)
	removePlayer(p)

	-- Different controls changed inside the debounce must produce one whole-state save.
	p = newPlayer({})
	profile = current(p)
	local expected = copy(defaults)
	for _, command in commands do
		commit(p, command.action, command.value)
		expected[command.name] = command.value
		advance(0.21)
	end
	-- Setting Performance Mode also records that the player chose it.
	expected.PerformanceModeChosen = true
	advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS)
	check(profile.saves == 1, "mixed changes did not coalesce")
	assertSettings(profile.LastSavedData.Settings, expected, "mixed changes persisted")
	local userId = p.UserId
	removePlayer(p)
	p = addPlayer(userId)
	assertSettings(data.GetProfileData(p).Settings, expected, "settings restored on a later session")
	assertPublished(p, expected)
	removePlayer(p)

	-- An older save completing during a newer worker cannot satisfy the new marker.
	p = newPlayer({})
	profile = current(p)
	local markers = {}
	local originalConfirm = data.SaveAndConfirm
	data.SaveAndConfirm = function(player, marker, timeout)
		table.insert(markers, marker)
		return originalConfirm(player, marker, timeout)
	end
	saveDelay = 3
	commit(p, action.SetMusicVolume, 0.2)
	advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS + 0.1)
	commit(p, action.SetCameraShake, false)
	advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS + 1.1)
	check(
		#markers == 2 and markers[1].settings.CameraShake == true and markers[2].settings.CameraShake == false,
		"debounced save markers alias mutable Settings"
	)
	check(profile.LastSavedData.Settings.CameraShake == true, "older save fixture did not complete first")
	advance(2)
	check(
		profile.saves == 2
			and profile.LastSavedData.Settings.MusicVolume == 0.2
			and profile.LastSavedData.Settings.CameraShake == false,
		"in-flight mixed changes did not confirm latest state"
	)
	data.SaveAndConfirm = originalConfirm
	saveDelay = 0
	removePlayer(p)

	-- An OnAfterSave event with any stale setting must fail whole-table confirmation.
	p = newPlayer(expected)
	profile = current(p)
	for name, default in defaults do
		savedSettingsOverrides = { [name] = default }
		local confirmed = nil
		taskFixture.spawn(function()
			confirmed = data.SaveAndConfirm(p, { settings = copy(expected) }, 0.1)
		end)
		advance(0.2)
		check(confirmed == false, "stale " .. name .. " incorrectly confirmed whole Settings")
	end
	savedSettingsOverrides = { PerformanceModeChosen = false }
	local staleChoice = nil
	taskFixture.spawn(function()
		staleChoice = data.SaveAndConfirm(p, { settings = copy(expected) }, 0.1)
	end)
	advance(0.2)
	check(staleChoice == false, "stale PerformanceModeChosen incorrectly confirmed whole Settings")
	savedSettingsOverrides = nil
	local confirmed = nil
	taskFixture.spawn(function()
		confirmed = data.SaveAndConfirm(p, { settings = copy(expected) }, 0.1)
	end)
	advance(0.2)
	check(confirmed == true, "complete Settings snapshot did not confirm")
	removePlayer(p)

	-- Index saves confirm only a completed save that carried the revision.
	p = newPlayer(expected)
	check(data.GetIndexRevision(p) == 0, "index starts at revision 0")
	check(
		data.UpdateIndex(p, function(index)
			index.Entries.Coal = { Stage = 1, New = true }
			return true
		end),
		"index update did not apply"
	)
	check(not data.UpdateIndex(p, function()
		return false
	end), "an unchanged index reported a change")
	local indexRevision = data.GetIndexRevision(p)
	check(indexRevision == 1, "a change did not bump the index revision exactly once")
	local indexMarker = data.GetIndexSaveMarker(indexRevision)
	check(not data.HasSavedMarker(p, indexMarker), "an unsaved index revision was confirmed")
	local indexConfirmed = nil
	taskFixture.spawn(function()
		indexConfirmed = data.SaveAndConfirm(p, indexMarker, 0.1)
	end)
	advance(0.2)
	check(
		indexConfirmed == true and data.HasSavedMarker(p, indexMarker),
		"a save carrying the revision did not confirm"
	)
	check(data.HasSavedMarker(p, data.GetIndexSaveMarker(0)), "a later save did not cover an earlier revision")
	check(not data.HasSavedMarker(p, data.GetIndexSaveMarker(indexRevision + 1)), "a future revision confirmed early")

	-- Lobby shop markers (docs/specs/lobby-shop.md): one per purchase and per code,
	-- confirmed only by a save that holds them.
	local receiptMarker = data.GetShopReceiptMarker("purchase-1")
	local codeMarker = data.GetShopCodeMarker("MOON")
	check(not data.HasSavedMarker(p, receiptMarker), "an unsaved receipt was confirmed")
	check(
		data.UpdateShop(p, function(profileData)
			table.insert(profileData.Shop.ReceiptIds, "purchase-1")
			profileData.Shop.RedeemedCodes.MOON = true
			return true
		end),
		"shop update did not apply"
	)
	check(not data.HasSavedMarker(p, receiptMarker), "an in-memory receipt counted as saved")
	check(not data.HasSavedMarker(p, codeMarker), "an in-memory code counted as saved")
	local shopConfirmed = nil
	taskFixture.spawn(function()
		shopConfirmed = data.SaveAndConfirm(p, receiptMarker, 0.1)
	end)
	advance(0.2)
	check(shopConfirmed == true and data.HasSavedMarker(p, receiptMarker), "a save holding the receipt did not confirm")
	check(data.HasSavedMarker(p, codeMarker), "a save holding the code did not confirm it")
	check(not data.HasSavedMarker(p, data.GetShopReceiptMarker("purchase-2")), "another receipt confirmed")
	check(not data.HasSavedMarker(p, data.GetShopReceiptMarker("")), "an empty receipt id confirmed")
	check(not data.HasSavedMarker(p, data.GetShopCodeMarker("STAR")), "another code confirmed")
	local savedShop = current(p).LastSavedData.Shop
	current(p).LastSavedData.Shop = nil
	check(not data.HasSavedMarker(p, receiptMarker), "a save without a Shop table confirmed a receipt")
	current(p).LastSavedData.Shop = "junk"
	check(not data.HasSavedMarker(p, codeMarker), "a junk Shop table confirmed a code")
	current(p).LastSavedData.Shop = savedShop
	saveMode = "drop"
	check(
		data.UpdateShop(p, function(profileData)
			table.insert(profileData.Shop.ReceiptIds, "purchase-3")
			return true
		end),
		"second shop update did not apply"
	)
	local droppedConfirm = nil
	taskFixture.spawn(function()
		droppedConfirm = data.SaveAndConfirm(p, data.GetShopReceiptMarker("purchase-3"), 0.1)
	end)
	advance(0.2)
	check(droppedConfirm == false, "a dropped save confirmed a receipt")
	saveMode = "success"
	removePlayer(p)
	check(not data.UpdateShop(p, function()
		return true
	end), "a departed player's shop updated")

	-- Retried saves retain telemetry, name every pending setting, and stop once durable.
	local events = {}
	services.AnalyticsService.LogCustomEvent = function(_, _, name, _, fields)
		table.insert(events, { name = name, fields = copy(fields) })
	end
	studio = false
	p = newPlayer({})
	saveMode = "drop"
	commit(p, action.SetMusicVolume, 0.2)
	advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS + 0.1)
	commit(p, action.SetCameraShake, false)
	advance(config.PROFILE.SAVE_CONFIRM_TIMEOUT_SECONDS + 0.1)
	for _, event in events do
		check(event.name ~= "ProfileSettingsSaveRetry", "superseded worker logged a stale retry")
	end
	removePlayer(p)
	table.clear(events)
	p = newPlayer({})
	profile = current(p)
	saveMode = "drop"
	commit(p, action.SetMusicVolume, 0.2)
	advance(0.21)
	commit(p, action.SetCameraShake, false)
	advance(config.PROFILE.SETTINGS_SAVE_DEBOUNCE_SECONDS + config.PROFILE.SAVE_CONFIRM_TIMEOUT_SECONDS + 0.1)
	local retries = {}
	for _, event in events do
		if event.name == "ProfileSettingsSaveRetry" then
			table.insert(retries, event)
		end
	end
	check(#retries == 1, "retry health event not logged once")
	check(
		string.find(retries[1].fields.CustomField01, "MusicVolume", 1, true) ~= nil
			and string.find(retries[1].fields.CustomField01, "CameraShake", 1, true) ~= nil,
		"retry log omitted mixed setting names (in CustomField01, the key Roblox keeps)"
	)
	saveMode = "success"
	advance(config.PROFILE.SAVE_RETRY_SECONDS + 0.1)
	check(
		profile.saves == 2
			and profile.LastSavedData.Settings.MusicVolume == 0.2
			and profile.LastSavedData.Settings.CameraShake == false,
		"retry did not persist mixed state"
	)
	advance(config.PROFILE.SAVE_RETRY_SECONDS + 0.1)
	check(profile.saves == 2, "successful retry kept saving")
	removePlayer(p)
	studio = true

	check(
		action.Sync == 1
			and action.SetReducedHudMotion == 2
			and action.SetMusicVolume == 3
			and action.SetSoundEffectsVolume == 4
			and action.SetPerformanceMode == 5
			and action.SetCameraShake == 6
			and action.SetCameraSensitivity == 7
			and action.SetReturnWaypoint == 8,
		"settings action IDs drifted"
	)
	local requestSchema = packet("SettingsRequest").schema
	check(
		requestSchema.action == "uint8"
			and requestSchema.revision == "uint16"
			and requestSchema.enabled == "bool"
			and requestSchema.value == "float32",
		"settings packet layout"
	)
	local snapshotSchema = packet("ProfileSnapshot").schema
	check(
		snapshotSchema.musicVolume == "float32"
			and snapshotSchema.soundEffectsVolume == "float32"
			and snapshotSchema.performanceMode == "bool"
			and snapshotSchema.cameraShake == "bool"
			and snapshotSchema.cameraSensitivity == "float32"
			and snapshotSchema.returnWaypoint == "bool",
		"profile settings packet layout"
	)
	-- The server publishes the Base Marker setting under its own name, which is the attribute
	-- ReturnWaypointController reads and PlayerSettingsClient syncs.
	check(
		loadModule("ReturnWaypointConfig").ENABLED_ATTRIBUTE_NAME == "ReturnWaypoint"
			and defaults.ReturnWaypoint == true,
		"base marker attribute name or default drifted"
	)
	print("Settings PASS", checks, "normalization, hostile requests, publication, debounce, and durable-save cases")
	return
end
if suite == "shop" then
	local network = loadModule("ClassNetwork")
	loadModule("ClassShopSystem").Init()
	local config = loadModule("FoundationConfig")
	local seed = loadModule("ProfileTemplate").Create()
	seed.Currencies.StarDust = 200
	seed.Classes.Revision = 7
	seed.ClassShop = { Day = 20, RollSerial = 1, Available = { Astronaut = true, Prospector = true } }
	persisted[config.PROFILE.KEY_PREFIX .. 201] = copy(seed)
	local p = addPlayer(201)
	local profile = data.GetProfileData(p)
	local function send(action, id, revision, requestId, open)
		packet("ClassCommand").callback({
			action = action,
			classId = id or "",
			expectedRevision = revision or profile.Classes.Revision,
			requestId = requestId or 1,
			shopOpen = open ~= false,
		}, p)
	end
	local function latest()
		local sent = packet("ClassSnapshot").sent
		for i = #sent, 1, -1 do
			if sent[i].player == p then
				return sent[i].data
			end
		end
		error("no shop snapshot")
	end
	check(#packet("ClassSnapshot").sent == 0, "profile push raced first Sync registration")
	send(1)
	check(latest().stockReady and latest().snapshotSequence == 1, "confirmed stock snapshot missing")
	saveDelay = 40
	send(2, "Prospector", 7, 2)
	check(
		profile.Currencies.StarDust == 100 and profile.Classes.Equipped == "Prospector",
		"unlock did not debit and auto-equip"
	)
	local pendingRevision = profile.Classes.Revision
	local s = latest()
	check(
		s.busy
			and s.starDust == 200
			and s.revision == 7
			and #s.ownedClassIds == 1
			and s.stockRollSerial == 1
			and s.resultRequestId ~= 2,
		"unconfirmed mutation leaked presentation or success"
	)
	advance(0.4)
	send(2, "Prospector", 7, 2)
	check(
		profile.Currencies.StarDust == 100 and profile.Classes.Revision == pendingRevision,
		"duplicate unlock spent twice"
	)
	check(latest().resultRequestId ~= 2, "duplicate pending transaction received terminal Busy")
	advance(41)
	check(
		latest().resultCode == "Unlocked" and latest().resultRequestId == 2 and not latest().busy,
		"confirmation did not publish outcome"
	)

	local successCount = 0
	for _, reply in packet("ClassSnapshot").sent do
		if reply.player == p and reply.data.resultRequestId == 2 and reply.data.resultCode == "Unlocked" then
			successCount += 1
		end
	end
	check(successCount == 1, "confirmation published success more than once before recovery reads")
	send(2, "Prospector", 7, 3)
	check(latest().resultCode == "StaleRevision", "replayed revision not rejected")
	saveDelay = 0
	advance(0.4)
	send(4, "", pendingRevision, 4)
	advance(0.1)
	check(profile.Currencies.StarDust == 75 and latest().resultCode == "Rerolled", "paid reroll failed")
	advance(0.4)
	send(4, "", pendingRevision, 5)
	check(profile.Currencies.StarDust == 75 and latest().resultCode == "StaleRevision", "stale reroll charged again")

	local schema = packet("ClassCommand").schema
	check(
		schema.expectedRevision == "uint32"
			and schema.shopOpen == "bool"
			and packet("ClassSnapshot").schema.resultRequestId == "uint32",
		"network omitted reconciliation fields"
	)
	-- Currency callbacks update confirmed balance only when no shop mutation is pending.
	data.GrantStarDustOnce(p, "FixtureTopup", 100)
	check(latest().starDust == 175, "currency-only snapshot did not refresh balance")
	local balanceBefore = profile.Currencies.StarDust
	local drawsBefore = draws
	local savesBefore = activeProfiles[config.PROFILE.KEY_PREFIX .. 201].saves
	local function blocked(code, action, id, revision)
		advance(0.4)
		send(action or 4, id or "", revision, 100 + checks)
		check(
			latest().resultCode == code and profile.Currencies.StarDust == balanceBefore and draws == drawsBefore,
			"hostile command escaped " .. code
		)
	end
	p.Character.HumanoidRootPart.Position = vector(100, 0, 0)
	blocked("TooFar")
	p.Character.HumanoidRootPart.Position = vector(0, 0, 0)
	p.Character.Humanoid.Health = 0
	blocked("TooFar")
	p.Character.Humanoid.Health = 100
	p:SetAttribute("QueueZoneIndex", 1)
	blocked("Queued")
	p:SetAttribute("QueueZoneIndex", nil)
	p:SetAttribute("ClassTravelPending", true)
	blocked("TravelPending")
	p:SetAttribute("ClassTravelPending", false)
	blocked("InvalidAction", 99)
	blocked("InvalidClass", 2, "Ghost")
	blocked("InvalidClass", 4, "Prospector")
	blocked("InvalidRequest", 4, "", -1)
	blocked("InvalidRequest", 4, "", 0 / 0)
	blocked("InvalidRequest", 4, "", 4294967296)
	blocked("InvalidRequest", 4, "", "7")
	studio = false
	blocked("LuckyUnavailable", 5)
	studio = true
	check(activeProfiles[config.PROFILE.KEY_PREFIX .. 201].saves == savesBefore, "hostile input initiated save")
	advance(0.4)
	send(4, "", profile.Classes.Revision, 300)
	advance(0.1)
	local afterPaid = profile.Currencies.StarDust
	send(4, "", profile.Classes.Revision, 301)
	check(latest().resultCode == "Wait" and profile.Currencies.StarDust == afterPaid, "spam cooldown allowed spend")
	advance(0.4)
	send(5, "", profile.Classes.Revision, 302)
	advance(0.1)
	check(
		profile.Currencies.StarDust == afterPaid
			and latest().resultCode == "LuckyRerolled"
			and profile.ClassShop.Available.Prospector,
		"same-result Lucky did not confirm free simulation"
	)
	-- Lost rejection/success are recoverable through a Sync, with no new mutation.
	advance(0.4)
	send(2, "Prospector", 7, 303)
	advance(0.3)
	send(1, "", profile.Classes.Revision, 304)
	check(
		latest().resultRequestId == 303 and latest().resultCode == "StaleRevision",
		"Sync forgot rejected transaction"
	)
	-- Refresh due while a paid reroll is ambiguously saving must wait for that exact roll.
	utcNow = 86400 * 21 - 1
	advance(0.4)
	send(1, "", profile.Classes.Revision, 305)
	saveMode = "drop"
	advance(0.4)
	send(4, "", profile.Classes.Revision, 306)
	local pendingRevision = profile.Classes.Revision
	local pendingRoll = profile.ClassShop.RollSerial
	local callsAfterOriginalRoll = draws
	local pendingBalance = profile.Currencies.StarDust
	local confirmedBefore = latest()
	advance(35)
	check(
		draws == callsAfterOriginalRoll and profile.Classes.Revision == pendingRevision and latest().busy,
		"expiry_waits_for_confirmation"
	)
	send(1, "", pendingRevision, 307)
	check(
		latest().starDust == confirmedBefore.starDust
			and latest().stockRollSerial == confirmedBefore.stockRollSerial
			and latest().resultRequestId ~= 306,
		"Sync exposed pending reroll"
	)
	saveMode = "success"
	advance(35)
	check(
		profile.Currencies.StarDust == pendingBalance
			and draws == callsAfterOriginalRoll + 1
			and profile.ClassShop.RollSerial == pendingRoll + 1
			and profile.ClassShop.Day == 21,
		"save retry debited/redrew or midnight refreshed twice"
	)
	check(
		latest().resultRequestId == 306 and latest().resultCode == "Rerolled" and not latest().busy,
		"midnight refresh lost original terminal result"
	)
	local drawsAfterMidnight = draws
	advance(0.4)
	send(1, "", profile.Classes.Revision, 308)
	check(draws == drawsAfterMidnight and latest().resultRequestId == 306, "Sync replayed paid transaction")
	-- An expired spend performs one confirmed refresh, but never silently performs the spend.
	utcNow = 86400 * 22 + 10
	advance(0.4)
	send(4, "", profile.Classes.Revision, 309)
	advance(0.1)
	check(
		latest().resultCode == "StockExpired"
			and latest().resultRequestId == 309
			and profile.Currencies.StarDust == pendingBalance
			and draws == drawsAfterMidnight + 1,
		"expired spend replayed after refresh"
	)
	-- Close cancels the only wake; far/queued/travelling users cannot trigger housekeeping.
	advance(0.4)
	send(1, "", profile.Classes.Revision, 310, false)
	local lazyDraws = draws
	utcNow = 86400 * 23 + 10
	advance(86400)
	check(draws == lazyDraws, "closed shop kept midnight wake")
	p.Character.HumanoidRootPart.Position = vector(100, 0, 0)
	send(1, "", profile.Classes.Revision, 311)
	check(draws == lazyDraws, "far Sync initiated housekeeping")
	p.Character.HumanoidRootPart.Position = vector(0, 0, 0)
	p:SetAttribute("QueueZoneIndex", 1)
	advance(0.3)
	send(1, "", profile.Classes.Revision, 312)
	check(draws == lazyDraws, "queued Sync initiated housekeeping")
	p:SetAttribute("QueueZoneIndex", nil)
	p:SetAttribute("ClassTravelPending", true)
	advance(0.3)
	send(1, "", profile.Classes.Revision, 313)
	check(draws == lazyDraws, "travel Sync initiated housekeeping")
	p:SetAttribute("ClassTravelPending", false)
	advance(0.3)
	send(1, "", profile.Classes.Revision, 314)
	advance(0.1)
	check(draws == lazyDraws + 1 and latest().stockReady, "lazy refresh did not recover")
	local savedStock = copy(profile.ClassShop)
	removePlayer(p)
	p = addPlayer(201)
	profile = data.GetProfileData(p)
	send(1, "", profile.Classes.Revision, 315)
	check(
		draws == lazyDraws + 1
			and latest().snapshotSequence == 1
			and profile.ClassShop.RollSerial == savedStock.RollSerial,
		"reconnect rerolled saved stock or retained old connection sequence"
	)
	local other = addPlayer(202)
	local otherBefore = copy(data.GetProfileData(other))
	advance(0.4)
	send(4, "", profile.Classes.Revision, 316)
	advance(0.1)
	check(
		data.GetProfileData(other).Currencies.StarDust == otherBefore.Currencies.StarDust
			and data.GetProfileData(other).ClassShop.Day == -1,
		"player state leaked to another player"
	)
	-- Initial Sync arrives before asynchronous profile readiness.
	removePlayer(p)
	loadDelay = 1
	p = addPlayer(203)
	packet("ClassCommand").callback(
		{ action = 1, classId = "", expectedRevision = 0, requestId = 317, shopOpen = true },
		p
	)
	check(not latest().ready, "loading profile presented ready")
	loadDelay = 0
	advance(1.1)
	profile = data.GetProfileData(p)
	check(
		latest().ready and latest().stockReady and not latest().busy,
		"delayed readiness did not refresh active session"
	)

	data.GrantStarDustOnce(p, "ClosedHintFixture", 25)
	advance(0.4)
	send(4, "", profile.Classes.Revision, 318, false)
	advance(0.1)
	local closedDraws = draws
	advance(86400)
	check(draws == closedDraws, "spend command overrode closed scheduling hint")

	advance(0.3)
	send(1, "", profile.Classes.Revision, 319, true)
	advance(0.1)
	send(1, "", profile.Classes.Revision, 320, false)
	send(1, "", profile.Classes.Revision, 321, true)
	local beforeReopenedMidnight = draws
	advance(86400)
	check(draws == beforeReopenedMidnight + 1, "throttled reopen lost midnight scheduler")

	-- The old ready presentation can still be actionable just before the client's
	-- clock reaches midnight while the server has already started its refresh.
	data.GrantStarDustOnce(p, "BusyRaceFixture", 100)
	advance(0.4)
	send(1, "", profile.Classes.Revision, 322)
	local controller = loadModule("ClassShopController")
	controller.Init()
	clientUtcOverride = utcNow
	packet("ClassSnapshot").callback(copy(latest()))
	local balanceBeforeRefresh = profile.Currencies.StarDust
	local drawsBeforeRefresh = draws
	utcNow = (profile.ClassShop.Day + 1) * 86400
	saveDelay = 5
	advance(0.4)
	send(1, "", profile.Classes.Revision, 323)
	check(latest().busy and draws == drawsBeforeRefresh + 1, "race fixture did not start delayed housekeeping")
	check(controller.RequestAction("Prospector"), "last-ready client could not submit race command")
	local command = packet("ClassCommand").sent[#packet("ClassCommand").sent]
	packet("ClassCommand").callback(command, p)
	check(
		latest().resultRequestId == command.requestId and latest().resultCode == "Busy",
		"housekeeping rejection has no retained terminal Busy"
	)
	-- Drop both immediate Busy and the refresh completion packet; recover by read.
	advance(6)
	controller.Sync()
	packet("ClassCommand").callback(packet("ClassCommand").sent[#packet("ClassCommand").sent], p)
	packet("ClassSnapshot").callback(copy(latest()))
	check(
		not controller.GetSnapshot().busy and controller.GetSnapshot().resultCode == "Busy",
		"Sync terminal Busy did not clear client awaiting"
	)
	check(
		profile.Currencies.StarDust == balanceBeforeRefresh and draws == drawsBeforeRefresh + 1,
		"rejected race command spent or repeated refresh RNG"
	)
	check(controller.RequestAction("Prospector"), "next action remained blocked after Busy recovery")
	saveDelay = 0
	packet("ClassCommand").callback(packet("ClassCommand").sent[#packet("ClassCommand").sent], p)
	advance(0.1)
	packet("ClassSnapshot").callback(copy(latest()))
	check(
		profile.Currencies.StarDust == 0
			and profile.Classes.Equipped == "Prospector"
			and draws == drawsBeforeRefresh + 1
			and not controller.GetSnapshot().busy,
		"recovered client did not unlock once without repeated RNG"
	)
	-- Region check (docs/specs/lobby-shop.md "Regions"): rolls wait for the
	-- answer, rerolls stay hidden meanwhile, and only a ban opens every class.
	local shopOrder = loadModule("ClassConfig").SHOP_ORDER
	local realStock = 0
	for _, id in shopOrder do
		if loadModule("ClassStockRules").Normalize(profile.ClassShop).Available[id] then
			realStock += 1
		end
	end
	policyFixture.known = false
	advance(0.4)
	send(1, "", profile.Classes.Revision, 340)
	check(
		latest().randomRestricted and not latest().luckyAvailable and #latest().inStockClassIds == realStock,
		"unknown region showed rerolls or opened every class"
	)
	advance(0.4)
	local coinsBeforeWait, drawsBeforeWait = profile.Currencies.StarDust, draws
	send(4, "", profile.Classes.Revision, 341)
	advance(0.1)
	check(
		latest().resultRequestId == 341
			and latest().resultCode == "Wait"
			and profile.Currencies.StarDust == coinsBeforeWait
			and draws == drawsBeforeWait,
		"a roll ran before the region check answered"
	)
	policyFixture.known = true
	policyFixture.restricted = true
	firePolicy(p)
	check(
		latest().randomRestricted and #latest().inStockClassIds == #shopOrder,
		"a ban didn't reach the class shop or open every class"
	)
	advance(0.4)
	send(5, "", profile.Classes.Revision, 342)
	advance(0.1)
	check(
		latest().resultRequestId == 342 and latest().resultCode == "RandomRestricted" and draws == drawsBeforeWait,
		"a Lucky roll ran where rerolls are banned"
	)
	policyFixture.restricted = false
	firePolicy(p)
	check(
		not latest().randomRestricted and #latest().inStockClassIds == realStock,
		"lifting the ban kept every class in stock"
	)
	print("ClassShopSystem PASS", checks, "confirmed flow and hostile-input cases")
	return
end
local before = loadModule("ProfileTemplate").Create()
before.SchemaVersion = 2
before.Currencies.StarDust = 321
before.Classes.Owned.Medic = true
before.Classes.Owned.Prospector = true
before.Classes.Equipped = "Medic"
before.Tutorial.CompletedMask = loadModule("FoundationConfig").TUTORIAL.ALL_COMPLETED_MASK
before.Tutorial.Status = "Completed"
before.Tutorial.FirstContactComplete = true
before.Tutorial.RewardState = "Granted"
before.Unlocks["Grant:TutorialV1"] = true
before.Unlocks.Unrelated = true
before.RecentSettledRunIds = { "old-run" }
before.RecentAcknowledgedRunRecapIds = { "old-recap" }
before.PendingRunRecap = {
	runId = "pending",
	result = "Lost",
	dayReached = 12,
	astronautsRescued = 2,
	enemiesDefeated = 4,
	starDust = 5,
	occurredAt = 100,
}
before.ClassShop = nil
before.Classes.Stock = { Day = 20, RollSerial = 5, Available = {} }
local config = loadModule("FoundationConfig")
persisted[config.PROFILE.KEY_PREFIX .. 101] = copy(before)
local p = addPlayer(101)
local profile = data.GetProfileData(p)
check(
	profile.SchemaVersion == 3 and profile.Currencies.StarDust == 321,
	"Schema 2 did not migrate to 3 preserving Coins"
)
check(profile.Classes.Equipped == "Medic" and profile.Classes.Owned.Prospector, "Legacy class identities lost")
check(
	profile.ClassShop.Day == -1 and profile.ClassShop.RollSerial == 0 and next(profile.ClassShop.Available) == nil,
	"Migration fabricated stock"
)
check(profile.Classes.Stock == nil, "Nested stock survived normalization")
check(profile.Tutorial.CompletedMask == before.Tutorial.CompletedMask, "Tutorial completion lost")
check(
	profile.RecentSettledRunIds[1] == before.RecentSettledRunIds[1]
		and profile.PendingRunRecap.runId == before.PendingRunRecap.runId,
	"Settlement or recap lost"
)
check(
	profile.Unlocks.Unrelated
		and profile.Unlocks["Grant:TutorialV1"]
		and profile.RecentAcknowledgedRunRecapIds[1] == "old-recap",
	"Receipt ledgers or Unlocks lost"
)
local other = addPlayer(102)
local otherBefore = copy(data.GetProfileData(other))
local function mutate(action, id)
	return data.MutateClassShop(p, action, id or "", profile.Classes.Revision, utcNow, true, sample, false)
end
local function confirm(session, revision, seconds)
	local result = nil
	taskFixture.spawn(function()
		result = data.ConfirmClassRevision(p, session, revision)
	end)
	advance(seconds or 31)
	return result
end
local changed, code, revision, session = mutate("Refresh")
check(changed and code == "StockRefreshed" and draws == 1, "Refresh did not produce one stock draw")
check(p:GetAttribute("ClassMutationPending"), "Mutation gate not set before publication")
check(profile.ClassShop.Day == 20 and profile.ClassShop.RollSerial == 1, "Wrong initial stock")
saveMode = "drop"
check(
	confirm(session, revision) == false and p:GetAttribute("ClassMutationPending"),
	"Dropped save confirmed or released gate"
)
local balance = profile.Currencies.StarDust
local roll = profile.ClassShop.RollSerial
local busy, busyCode = mutate("Reroll")
check(
	not busy and busyCode == "Busy" and profile.Currencies.StarDust == balance and draws == 1,
	"Busy mutation spent or redrew"
)
saveMode = "wrongRevision"
check(confirm(session, revision) == false and p:GetAttribute("ClassMutationPending"), "Wrong revision confirmed")
saveMode = "success"
saveDelay = 40
check(
	confirm(session, revision) == false and p:GetAttribute("ClassMutationPending"),
	"Delayed save confirmed before completion"
)
advance(10)
saveDelay = 0
utcNow = 86400 * 21 + 5
check(
	confirm(session, revision, 0.1) == true and profile.Classes.Revision == revision and draws == 1,
	"Retry repeated RNG or failed exact revision over midnight"
)
changed, code, revision, session = mutate("Refresh")
check(
	changed and profile.ClassShop.Day == 21 and profile.ClassShop.RollSerial == roll + 1 and draws == 2,
	"Next midnight refresh did not advance exactly once"
)
check(confirm(session, revision, 0.1), "Midnight refresh did not confirm")
changed, code = mutate("Refresh")
check(not changed and code == "StockCurrent" and draws == 2, "Current stock rerolled")
changed, code, revision, session = mutate("Reroll")
check(changed and profile.Currencies.StarDust == 296 and draws == 3, "Reroll debit failed")
saveMode = "drop"
check(confirm(session, revision) == false, "Dropped paid reroll save confirmed")
check(profile.Currencies.StarDust == 296 and draws == 3, "Paid retry spent or redrew before confirmation")
saveMode = "success"
saveDelay = 40
check(confirm(session, revision) == false, "Delayed paid reroll save confirmed early")
advance(10)
saveDelay = 0
check(
	confirm(session, revision, 0.1) and profile.Currencies.StarDust == 296 and draws == 3,
	"Paid reroll save retry repeated debit/RNG"
)
local savedStock = copy(profile.ClassShop)
local oldSession = session
removePlayer(p)
p = addPlayer(101)
profile = data.GetProfileData(p)
check(
	profile.SchemaVersion == 3
		and profile.ClassShop.Day == savedStock.Day
		and profile.ClassShop.RollSerial == savedStock.RollSerial
		and profile.ClassShop.Available.Prospector == savedStock.Available.Prospector,
	"Schema 3 stock lost during normalization"
)
changed, code = mutate("Refresh")
check(not changed and draws == 3, "Reconnect rerolled saved stock")
check(not data.IsClassMutationCurrent(p, oldSession, revision), "Replacement session accepted old token")
changed, code, revision, session = mutate("LuckyReroll")
check(changed, "New session mutation failed")
saveMode = "drop"
local confirmation = nil
local oldPlayer = p
taskFixture.spawn(function()
	confirmation = data.ConfirmClassRevision(oldPlayer, session, revision)
end)
advance(0.1)
removePlayer(p)
p = addPlayer(101)
profile = data.GetProfileData(p)
advance(0.1)
check(confirmation == false and not p:GetAttribute("ClassMutationPending"), "Old callback changed replacement gate")
check(
	data.GetProfileData(other).Currencies.StarDust == otherBefore.Currencies.StarDust
		and data.GetProfileData(other).ClassShop.Day == otherBefore.ClassShop.Day,
	"Second player changed"
)
local newer = loadModule("ProfileTemplate").Create()
newer.SchemaVersion = 4
persisted[config.PROFILE.KEY_PREFIX .. 103] = newer
local rejected = addPlayer(103)
check(not data.IsReady(rejected) and rejected.kicked ~= nil, "Unsupported newer schema accepted")
saveMode = "success"
local buyer = addPlayer(104)
data.GrantStarDustOnce(buyer, "PurchaseFixture", 100)
local buyerData = data.GetProfileData(buyer)
local fresh, _, freshRevision, freshSession = data.MutateClassShop(buyer, "Refresh", "", 0, utcNow, true, sample, false)
check(fresh, "Buyer refresh failed")
local bought = nil
taskFixture.spawn(function()
	bought = data.ConfirmClassRevision(buyer, freshSession, freshRevision)
end)
advance(0.1)
check(bought, "Buyer stock confirmation failed")
local boughtChanged, boughtCode, boughtRevision, boughtSession =
	data.MutateClassShop(buyer, "Unlock", "Prospector", freshRevision, utcNow, true, sample, false)
check(
	boughtChanged
		and boughtCode == "Unlocked"
		and buyerData.Currencies.StarDust == 0
		and buyerData.Classes.Owned.Prospector
		and buyerData.Classes.Equipped == "Prospector",
	"Exact balance did not unlock and auto-equip atomically"
)
local duplicate, duplicateCode =
	data.MutateClassShop(buyer, "Unlock", "Prospector", boughtRevision, utcNow, true, sample, false)
check(
	not duplicate and duplicateCode == "Busy" and buyerData.Currencies.StarDust == 0,
	"Pending purchase accepted duplicate"
)
local purchaseDraws = draws
saveMode = "drop"
taskFixture.spawn(function()
	bought = data.ConfirmClassRevision(buyer, boughtSession, boughtRevision)
end)
advance(31)
check(
	bought == false and buyerData.Currencies.StarDust == 0 and draws == purchaseDraws,
	"Dropped unlock save retried purchase/RNG"
)
saveMode = "success"
saveDelay = 40
taskFixture.spawn(function()
	bought = data.ConfirmClassRevision(buyer, boughtSession, boughtRevision)
end)
advance(31)
check(
	bought == false and buyerData.Currencies.StarDust == 0 and draws == purchaseDraws,
	"Delayed unlock save repeated debit/RNG"
)
advance(10)
saveDelay = 0
taskFixture.spawn(function()
	bought = data.ConfirmClassRevision(buyer, boughtSession, boughtRevision)
end)
advance(0.1)
check(buyerData.Currencies.StarDust == 0 and draws == purchaseDraws, "Unlock confirmation retry changed debit/RNG")
check(bought, "Buyer purchase confirmation failed")
local routing = loadModule("RunSessionRouting")
local state = loadModule("ExpeditionClassState")
local function bindRoute(player, selected)
	local reserved = routing.ReserveRunAsync({ player.UserId }, { [tostring(player.UserId)] = selected })
	check(reserved ~= nil, "Integration reservation failed")
	local job = "integration-job-" .. reserved.runId
	local route = routing.ActivateRunAsync(reserved.runId, job, 1)
	check(
		route ~= nil and route.status == "Active" and routing.RouteContainsUser(route, player.UserId),
		"Integration authorization failed"
	)
	state.Bind(player, route.runId, route.participantClasses[tostring(player.UserId)])
	state.MarkReady(player)
	return route, job
end
local function modifiers(player, mining, hunger)
	check(
		state.IsReady(player)
			and state.GetModifier(player, "miningDamageMultiplier") == mining
			and state.GetModifier(player, "hungerDrainMultiplier") == hunger,
		"Integration frozen modifiers mismatch"
	)
end
check(
	buyer:GetAttribute("ClassMutationPending") ~= true and data.GetEquippedClassId(buyer) == "Prospector",
	"Unconfirmed purchase selected for route"
)
local purchasedRoute, purchasedJob = bindRoute(buyer, data.GetEquippedClassId(buyer))
modifiers(buyer, 1.15, 1.10)
local equipped, _, equipRevision, equipSession =
	data.MutateClassShop(buyer, "Equip", "Astronaut", boughtRevision, utcNow, true, sample, false)
check(equipped, "Integration Recruit equip failed")
local equipConfirmed = false
taskFixture.spawn(function()
	equipConfirmed = data.ConfirmClassRevision(buyer, equipSession, equipRevision)
end)
advance(0.1)
check(equipConfirmed and data.GetEquippedClassId(buyer) == "Astronaut", "Integration Recruit confirmation failed")
check(
	routing.GetRouteAsync(purchasedRoute.runId).participantClasses[tostring(buyer.UserId)] == "Prospector",
	"Lobby equip altered route"
)
check(state.Bind(buyer, "ignored", "Astronaut") == "Prospector", "Lobby equip altered frozen binding")
modifiers(buyer, 1.15, 1.10)
check(routing.CloseRunAsync(purchasedRoute.runId, purchasedJob), "Integration close failed")
state.Unbind(buyer)
local recruitRoute, recruitJob = bindRoute(buyer, data.GetEquippedClassId(buyer))
modifiers(buyer, 1, 1)
routing.CloseRunAsync(recruitRoute.runId, recruitJob)
state.Unbind(buyer)
-- Medic used to be a hidden legacy class; now that it's on sale, an owner who
-- had it equipped keeps it equipped.
check(
	profile.Classes.Owned.Medic and profile.Classes.Equipped == "Medic" and data.GetEquippedClassId(p) == "Medic",
	"Former hidden Medic selection lost"
)
local hiddenRoute, hiddenJob = bindRoute(p, data.GetEquippedClassId(p))
modifiers(p, 0.9, 1)
routing.CloseRunAsync(hiddenRoute.runId, hiddenJob)
state.Unbind(p)
local legacyRoute, legacyJob = bindRoute(p, "Medic")
check(
	state.GetClassId(p) == "Medic" and state.GetModifier(p, "medicHealRadiusStuds") == 10,
	"Frozen legacy definition lost"
)
state.Unbind(p)
check(state.Bind(p, legacyRoute.runId, "Astronaut") == "Medic", "Legacy same-run rebind lost identity")
routing.CloseRunAsync(legacyRoute.runId, legacyJob)
state.Unbind(p)
print(
	"Confirmed purchase authorized route frozen state PASS: Salvager 1.15/1.10, next-run Recruit 1/1, legacy Medic retained"
)

local stale, staleCode = data.MutateClassShop(buyer, "Reroll", "", freshRevision, utcNow, true, sample, false)
check(not stale and staleCode == "StaleRevision", "Boundary accepted stale revision")
activeProfiles[config.PROFILE.KEY_PREFIX .. 104]:EndSession()
local inactive, inactiveCode = data.MutateClassShop(buyer, "Refresh", "", boughtRevision, utcNow, true, sample, false)
check(not inactive and inactiveCode == "InvalidProfile", "Inactive profile mutated")
check(rawSamples % samplesPerRoll == 0, "A stock roll sampled only some of the classes")
-- Shop gifts are a profile message kind owned by ShopGifts
-- (docs/specs/lobby-shop-gifting.md); PlayerDataService only dispatches it and
-- knows its save marker.
local giftRecipient = addPlayer(301)
local seenGifts = {}
data.OnProfileMessage(function(_player, message, processed)
	if type(message) ~= "table" or message.kind ~= "ShopGift" then
		return false
	end
	table.insert(seenGifts, message.giftId)
	processed()
	return true
end)
local giftProfile = activeProfiles[config.PROFILE.KEY_PREFIX .. 301]
local processedGifts = 0
giftProfile.handler(
	{ kind = "ShopGift", giftId = "gift-1", fromUserId = 7, fromName = "A", key = "CoinsPod" },
	function()
		processedGifts += 1
	end
)
advance(0.1)
check(#seenGifts == 1 and seenGifts[1] == "gift-1" and processedGifts == 1, "Gift message not dispatched once")
giftProfile.handler({ kind = "SomethingElse" }, function()
	processedGifts += 1
end)
advance(0.1)
check(#seenGifts == 1 and processedGifts == 1, "Unknown message kind was handled")
data.UpdateShop(giftRecipient, function(profileData)
	profileData.Shop.GiftIds = { "gift-1" }
	return true
end)
local giftSaved = nil
taskFixture.spawn(function()
	giftSaved = data.SaveAndConfirm(giftRecipient, data.GetShopGiftMarker("gift-1"))
end)
advance(1)
check(giftSaved == true, "Gift save marker not confirmed")
check(not data.HasSavedMarker(giftRecipient, data.GetShopGiftMarker("gift-2")), "Unknown gift marker confirmed")
data.UpdateShop(giftRecipient, function(profileData)
	profileData.Shop.PendingGift = { key = "VIP", recipientUserId = 9, createdAt = 100 }
	profileData.Shop.SendingGifts = { p9 = { key = "VIP", recipientUserId = 9 } }
	return true
end)
local intentSaved = nil
taskFixture.spawn(function()
	intentSaved = data.SaveAndConfirm(giftRecipient, data.GetShopGiftIntentMarker("100:9:VIP"))
end)
advance(1)
check(intentSaved == true, "Gift intent marker not confirmed")
check(data.HasSavedMarker(giftRecipient, data.GetShopGiftBindMarker("p9")), "Gift binding marker not confirmed")
check(not data.HasSavedMarker(giftRecipient, data.GetShopGiftIntentMarker("100:8:VIP")), "Wrong intent confirmed")
-- Daily quest claims confirm through their own marker (docs/specs/lobby-quests.md).
data.UpdateQuests(giftRecipient, function(profileData)
	profileData.Quests = { Day = 500, Progress = { EatMeals = 5 }, Claimed = { EatMeals = true } }
	return true
end)
local questSaved = nil
taskFixture.spawn(function()
	questSaved = data.SaveAndConfirm(giftRecipient, data.GetQuestClaimMarker(500, "EatMeals"))
end)
advance(1)
check(questSaved == true, "Quest claim marker not confirmed")
check(not data.HasSavedMarker(giftRecipient, data.GetQuestClaimMarker(500, "MineHits")), "Unclaimed quest confirmed")
check(
	data.HasSavedMarker(giftRecipient, data.GetQuestClaimMarker(499, "MineHits")),
	"A later day's save lost an older claim"
)
check(not data.HasSavedMarker(giftRecipient, data.GetQuestClaimMarker(501, "EatMeals")), "A future claim confirmed")
print("FoundationDataTests PASS", loadModule("FoundationDataTests").Run())
print("RunSettlementRulesTests PASS", loadModule("RunSettlementRulesTests").Run())
print("Profile data boundary PASS", checks, "cases; fixture-backed durability, not production datastore proof")
