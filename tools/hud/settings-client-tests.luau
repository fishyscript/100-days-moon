--!strict
-- Production store and config execute unchanged; only engine events/transport/time are doubled.
local sources: { [string]: string } = {}
-- LOAD_PRODUCTION_SOURCES

local assertions = 0
local function expect(value: boolean, message: string): ()
	assert(value, message)
	assertions += 1
end

local function signal(): any
	local callbacks = {}
	local event = {}
	function event:Connect(callback: (...any) -> ()): any
		local connection = { Connected = true, callback = callback }
		function connection:Disconnect(): ()
			self.Connected = false
		end
		table.insert(callbacks, connection)
		return connection
	end
	function event:Fire(...: any): ()
		for _, connection in table.clone(callbacks) do
			if connection.Connected then
				connection.callback(...)
			end
		end
	end
	return event
end

local clockNow = 0
local scheduled: { any } = {}
local task: any = {}
function task.delay(seconds: number, callback: () -> ()): any
	local job = { due = clockNow + seconds, callback = callback, cancelled = false }
	table.insert(scheduled, job)
	return job
end
function task.cancel(job: any): ()
	job.cancelled = true
end
local function advance(seconds: number): ()
	local target = clockNow + seconds
	local iterations = 0
	while true do
		local nextIndex, due = nil, math.huge
		for index, job in scheduled do
			if job.due <= target and job.due < due then
				nextIndex, due = index, job.due
			end
		end
		if nextIndex == nil then
			break
		end
		local job = table.remove(scheduled, nextIndex)
		clockNow = due
		if not job.cancelled then
			job.callback()
		end
		iterations += 1
		assert(iterations < 1000, "Settings queue must terminate")
	end
	clockNow = target
end

local function player(attributes: { [string]: any }): any
	local signals: { [string]: any } = {}
	local result = {}
	function result:GetAttribute(name: string): any
		return attributes[name]
	end
	function result:GetAttributeChangedSignal(name: string): any
		if not signals[name] then
			signals[name] = signal()
		end
		return signals[name]
	end
	function result:SetAttribute(name: string, value: any): ()
		if attributes[name] ~= value then
			attributes[name] = value
			self:GetAttributeChangedSignal(name):Fire()
		end
	end
	return result
end

-- The device the module reads once at load, to pick Performance Mode's default.
local device = { TouchEnabled = false, KeyboardEnabled = true }
local tenFoot = false
local guiService = {
	IsTenFootInterface = function(_self: any): boolean
		return tenFoot
	end,
}

local sent: { any } = {}
local onSend: ((request: any) -> ())? = nil
local network: any = {
	Packets = {
		SettingsRequest = {
			send = function(request: any): ()
				table.insert(sent, { request = table.clone(request), at = clockNow })
				if onSend then
					onSend(table.clone(request))
				end
			end,
		},
	},
}
local replicatedStorage = {
	Shared = {
		Config = { HUDConfig = "HUDConfig", FoundationConfig = "FoundationConfig" },
		Modules = { FoundationNetwork = "FoundationNetwork" },
	},
}
local modules: { [string]: any } = { FoundationNetwork = network }
local environment: any = setmetatable({
	Color3 = {
		new = function(r: number, g: number, b: number): any
			return { R = r, G = g, B = b }
		end,
		fromRGB = function(r: number, g: number, b: number): any
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	},
	Vector2 = {
		new = function(x: number, y: number): any
			return { X = x, Y = y }
		end,
	},
	Enum = { EasingStyle = { Sine = "Sine" }, EasingDirection = { InOut = "InOut" } },
	game = {
		GetService = function(_self: any, name: string): any
			if name == "UserInputService" then
				return device
			elseif name == "GuiService" then
				return guiService
			end
			assert(name == "ReplicatedStorage", "Unexpected setting effect/service: " .. name)
			return replicatedStorage
		end,
	},
	task = task,
	os = {
		clock = function(): number
			return clockNow
		end,
	},
	Instance = {
		new = function(class: string): any
			assert(class == "BindableEvent", "Settings persistence must not create effect instances")
			local event = signal()
			return {
				Event = event,
				Fire = function(_self: any, ...: any): ()
					event:Fire(...)
				end,
			}
		end,
	},
}, { __index = getfenv() })
function environment.require(name: string): any
	if modules[name] ~= nil then
		return modules[name]
	end
	local chunk, failure = loadstring(assert(sources[name], name), "@" .. name)
	assert(chunk, failure)
	setfenv(chunk, environment)
	modules[name] = chunk()
	return modules[name]
end
network.SettingsAction = environment.require("SettingsAction")
local Settings = environment.require("PlayerSettingsClient")
local defaults = environment.require("FoundationConfig").SETTINGS.DEFAULTS
local cooldown = environment.require("FoundationConfig").PROFILE.SETTINGS_REQUEST_COOLDOWN_SECONDS
local responseTimeout = environment.require("FoundationConfig").PROFILE.SETTINGS_RESPONSE_TIMEOUT_SECONDS
local action = network.SettingsAction
local float32 = buffer.create(4)
local function wire(value: number): number
	buffer.writef32(float32, 0, value)
	return buffer.readf32(float32, 0)
end
local function snapshot(subject: any, revision: number): any
	return {
		revision = revision,
		ready = true,
		reducedHudMotion = subject:GetAttribute("ReducedHudMotion") == true,
		musicVolume = wire(subject:GetAttribute("MusicVolume") or defaults.MusicVolume),
		soundEffectsVolume = wire(subject:GetAttribute("SoundEffectsVolume") or defaults.SoundEffectsVolume),
		performanceMode = subject:GetAttribute("PerformanceMode") == true,
		cameraShake = subject:GetAttribute("CameraShake") ~= false,
		cameraSensitivity = wire(subject:GetAttribute("CameraSensitivity") or defaults.CameraSensitivity),
		returnWaypoint = subject:GetAttribute("ReturnWaypoint") ~= false,
	}
end
local commits = 0
local changes = 0
Settings.Committed:Connect(function(): ()
	commits += 1
end)
Settings.Changed:Connect(function(): ()
	changes += 1
end)

local emptyPlayer = player({})
local binding = Settings.Start(emptyPlayer)
for name in environment.require("HUDConfig").SETTINGS.DEFAULTS do
	expect(Settings.Get(name) == defaults[name], "Missing attributes use shared default for " .. name)
end
expect(#sent == 0, "Initialization has no implicit setting mutation")
binding.RequestSync()
expect(#sent == 1 and sent[1].request.action == action.Sync, "Initial sync sends action 1")
expect(sent[1].request.value == 0 and sent[1].request.enabled == false, "Initial sync populates all packet fields")
binding.Destroy()

local localPlayer = player({
	MusicVolume = 0.3,
	SoundEffectsVolume = 0.4,
	PerformanceMode = true,
	PerformanceModeChosen = true,
	CameraShake = false,
})
binding = Settings.Start(localPlayer)
expect(
	Settings.Get("MusicVolume") == 0.3 and Settings.Get("SoundEffectsVolume") == 0.4,
	"Saved fractional volumes initialize"
)
expect(Settings.Get("PerformanceMode") == true and Settings.Get("CameraShake") == false, "Saved toggles initialize")
localPlayer:SetAttribute("MusicVolume", 0.8)
expect(Settings.Get("MusicVolume") == 0.8, "Attribute changes update store")
local beforeChanges = changes
localPlayer:SetAttribute("MusicVolume", 0.8)
expect(changes == beforeChanges, "Unchanged attributes do not emit redundant changes")

table.clear(sent)
Settings.BeginPreview("MusicVolume")
Settings.Set("MusicVolume", 0.2)
Settings.Set("MusicVolume", 0.25)
expect(#sent == 0 and commits == 0, "Slider preview sends nothing before release commit")
Settings.Commit("MusicVolume")
expect(commits == 1 and #sent == 1, "Commit sends current slider value")
expect(
	sent[1].request.action == action.SetMusicVolume and sent[1].request.value == 0.25,
	"Music packet uses action 3 and fraction"
)
expect(sent[1].request.enabled == false, "Volume packet supplies bool field")
Settings.Set("SoundEffectsVolume", 0.6)
Settings.Commit("SoundEffectsVolume")
Settings.Set("PerformanceMode", false)
Settings.Commit("PerformanceMode")
Settings.Set("CameraShake", true)
Settings.Commit("CameraShake")
Settings.Set("SoundEffectsVolume", 0.7)
Settings.Commit("SoundEffectsVolume")
binding.SetReducedHudMotion(true)
expect(#sent == 1, "Rapid mixed changes wait for cooldown")

-- A snapshot for an earlier request restores display without erasing unsent commits.
binding.ApplySnapshot(snapshot(localPlayer, 9))
expect(
	Settings.Get("MusicVolume") == 0.8 and Settings.Get("SoundEffectsVolume") == 0.4,
	"Snapshot reconciles unchanged authoritative attributes"
)
local serverRevision = 9
local actionNames = {
	[action.SetReducedHudMotion] = "ReducedHudMotion",
	[action.SetMusicVolume] = "MusicVolume",
	[action.SetSoundEffectsVolume] = "SoundEffectsVolume",
	[action.SetPerformanceMode] = "PerformanceMode",
	[action.SetCameraShake] = "CameraShake",
	[action.SetCameraSensitivity] = "CameraSensitivity",
	[action.SetReturnWaypoint] = "ReturnWaypoint",
}
onSend = function(request: any): ()
	task.delay(0.01, function(): ()
		local name = actionNames[request.action]
		if name then
			local value = if request.action == action.SetMusicVolume
					or request.action == action.SetSoundEffectsVolume
				then request.value
				else request.enabled
			localPlayer:SetAttribute(name, value)
			if request.action == action.SetPerformanceMode then
				localPlayer:SetAttribute("PerformanceModeChosen", true)
			end
		end
		serverRevision += 1
		binding.ApplySnapshot(snapshot(localPlayer, serverRevision))
	end)
end
advance(cooldown * 7)
expect(#sent == 6, "Unconfirmed mutation retries before the four queued actions advance")
expect(
	sent[2].request.action == action.SetMusicVolume and sent[2].request.value == 0.25,
	"Mismatching snapshot retains committed intent"
)
expect(
	sent[3].request.action == action.SetSoundEffectsVolume and sent[3].request.value == wire(0.7),
	"Queued slider commits coalesce and use canonical float32"
)
expect(
	sent[4].request.action == action.SetPerformanceMode and sent[4].request.enabled == false,
	"Performance commit uses action 5"
)
expect(
	sent[5].request.action == action.SetCameraShake and sent[5].request.enabled == true,
	"Camera commit uses action 6"
)
expect(
	sent[6].request.action == action.SetReducedHudMotion and sent[6].request.enabled == true,
	"Reduced motion shares cooldown queue"
)
expect(sent[5].request.value == 0 and sent[6].request.value == 0, "Boolean packets include value 0")
for index = 2, #sent do
	expect(sent[index].at - sent[index - 1].at >= cooldown - 1e-9, "Requests respect shared cooldown")
	expect(sent[index].request.revision >= 9, "Queued requests use current snapshot revision")
end
expect(localPlayer:GetAttribute("SoundEffectsVolume") == wire(0.7), "Fractional acknowledgement advances the queue")
onSend = nil

-- Packet-before-attributes and attributes-before-packet both converge to server values.
Settings.Set("CameraShake", false)
binding.ApplySnapshot(snapshot(localPlayer, 20))
expect(Settings.Get("CameraShake") == true, "Rejected optimistic toggle rolls back even with no attribute event")
localPlayer:SetAttribute("CameraShake", false)
expect(Settings.Get("CameraShake") == false, "Rejected optimistic toggle rolls back even with no attribute event")
localPlayer:SetAttribute("CameraShake", true)
expect(Settings.Get("CameraShake") == true, "Later attribute arrival wins after earlier snapshot")
localPlayer:SetAttribute("MusicVolume", 0.55)
binding.ApplySnapshot(snapshot(localPlayer, 21))
expect(Settings.Get("MusicVolume") == 0.55, "Attributes arriving before snapshot remain authoritative")
expect(commits == 5, "Server sync never emits a new commit")

-- Incoming music state cannot replace a separate slider's active uncommitted drag.
Settings.BeginPreview("SoundEffectsVolume")
Settings.Set("SoundEffectsVolume", 0.73)
localPlayer:SetAttribute("SoundEffectsVolume", 0.42)
binding.ApplySnapshot(snapshot(localPlayer, 22))
expect(Settings.Get("SoundEffectsVolume") == 0.73, "Active drag survives attributes and unrelated snapshot")
Settings.CancelPreview("SoundEffectsVolume")
expect(Settings.Get("SoundEffectsVolume") == 0.42, "Cancelled drag restores latest authoritative attribute")
Settings.BeginPreview("SoundEffectsVolume")
Settings.Set("SoundEffectsVolume", 0.73)
binding.ApplySnapshot(snapshot(localPlayer, 23))
Settings.Commit("SoundEffectsVolume")
advance(cooldown)
expect(sent[#sent].request.value == wire(0.73), "Release without further motion commits protected drag value")
localPlayer:SetAttribute("SoundEffectsVolume", wire(0.73))
binding.ApplySnapshot(snapshot(localPlayer, 24))
localPlayer:SetAttribute("SoundEffectsVolume", 0.42)
expect(Settings.Get("SoundEffectsVolume") == 0.42, "Commit ends preview protection and attributes win again")
Settings.Set("MusicVolume", math.huge)
expect(Settings.Get("MusicVolume") == defaults.MusicVolume, "Non-finite local preview falls back to canonical default")
Settings.Set("MusicVolume", -0.5)
expect(Settings.Get("MusicVolume") == 0, "Local slider preview clamps low")
Settings.Set("MusicVolume", 5)
expect(Settings.Get("MusicVolume") == 1, "Local slider preview clamps high")
Settings.Set("MusicVolume", 0 / 0)
expect(Settings.Get("MusicVolume") == defaults.MusicVolume, "NaN local preview uses default")

local beforeDestroy = #sent
Settings.Set("CameraShake", false)
Settings.Commit("CameraShake")
binding.Destroy()
binding.Destroy()
binding.RequestSync()
binding.SetReducedHudMotion(false)
binding.ApplySnapshot(snapshot(localPlayer, 25))
advance(cooldown * 10)
expect(#sent == beforeDestroy, "Destroy cancels unsent commits and sync")
localPlayer:SetAttribute("MusicVolume", 0.1)
expect(Settings.Get("MusicVolume") == defaults.MusicVolume, "Destroy disconnects attribute listeners")
Settings.Commit("PerformanceMode")
expect(#sent == beforeDestroy, "Destroy disconnects commit listener")

-- The same shared binding starts afresh when the next place mounts Foundation.
local lobbyPlayer = player({
	MusicVolume = 0.12,
	SoundEffectsVolume = 0.23,
	PerformanceMode = true,
	PerformanceModeChosen = true,
	CameraShake = false,
})
local lobbyBinding = Settings.Start(lobbyPlayer)
expect(
	Settings.Get("MusicVolume") == 0.12 and Settings.Get("SoundEffectsVolume") == 0.23,
	"Next place reads its loaded profile attributes"
)
expect(
	Settings.Get("PerformanceMode") == true and Settings.Get("CameraShake") == false,
	"Next place restores toggles without settings UI"
)
lobbyBinding.Destroy()

-- Transport fixture: dropped first mutation and missing/no-op acknowledgements.
-- A one-shot queue would lose MusicVolume permanently; production retains it.
local retryPlayer = player({ MusicVolume = 1, SoundEffectsVolume = 1, PerformanceMode = false, CameraShake = true })
local retryBinding = Settings.Start(retryPlayer)
table.clear(sent)
local dropped = false
local droppedProbe = false
local serverAt = -math.huge
local retryRevision = 0
onSend = function(request: any): ()
	if request.action == action.SetMusicVolume and not dropped then
		dropped = true
		return
	end
	if request.action == action.Sync and not droppedProbe then
		droppedProbe = true
		return
	end
	task.delay(0.03, function(): ()
		if clockNow - serverAt < cooldown then
			return
		end
		serverAt = clockNow
		local name = actionNames[request.action]
		if name then
			local value = if request.action == action.SetMusicVolume
					or request.action == action.SetSoundEffectsVolume
				then request.value
				else request.enabled
			-- The actual handler leaves unchanged values as a no-op, except a first
			-- Performance Mode choice, which it records.
			local firstChoice = request.action == action.SetPerformanceMode
				and retryPlayer:GetAttribute("PerformanceModeChosen") ~= true
			if retryPlayer:GetAttribute(name) == value and not firstChoice then
				return
			end
			retryPlayer:SetAttribute(name, value)
			if request.action == action.SetPerformanceMode then
				retryPlayer:SetAttribute("PerformanceModeChosen", true)
			end
		end
		retryRevision += 1
		local reply = snapshot(retryPlayer, retryRevision)
		task.delay(0.04, function(): ()
			retryBinding.ApplySnapshot(reply)
		end)
	end)
end
Settings.Set("MusicVolume", 0.123456789)
Settings.Commit("MusicVolume")
Settings.Set("SoundEffectsVolume", 0.61)
Settings.Commit("SoundEffectsVolume")
Settings.Set("PerformanceMode", true)
Settings.Commit("PerformanceMode")
advance(responseTimeout * 2 + cooldown * 8)
expect(
	retryPlayer:GetAttribute("MusicVolume") == wire(0.123456789),
	"Dropped mutation and probe recover after response timeout"
)
expect(
	retryPlayer:GetAttribute("SoundEffectsVolume") == wire(0.61),
	"Rapid mixed slider remains queued until prior confirmation"
)
expect(retryPlayer:GetAttribute("PerformanceMode") == true, "Rapid mixed toggle survives lost first mutation")
local settledCount = #sent
advance(responseTimeout * 2)
expect(#sent == settledCount, "Confirmed float32 values terminate retries without network polling")
Settings.Set("MusicVolume", wire(0.123456789))
Settings.Commit("MusicVolume")
Settings.Set("CameraShake", false)
Settings.Commit("CameraShake")
advance(responseTimeout + cooldown * 6)
expect(retryPlayer:GetAttribute("CameraShake") == false, "Sync acknowledges unchanged no-op so next setting advances")
local foundProbe = false
for index = settledCount + 1, #sent do
	if sent[index].request.action == action.Sync then
		foundProbe = sent[index].request.enabled == false and sent[index].request.value == 0
	end
end
expect(foundProbe, "No-op confirmation probe sends the complete Sync packet")
retryBinding.Destroy()
onSend = nil

local initialBinding = Settings.Start(player({}))
table.clear(sent)
initialBinding.RequestSync()
advance(responseTimeout)
expect(
	#sent == 2 and sent[2].request.action == action.Sync,
	"Missing initial sync reply retries after configured timeout"
)
initialBinding.Destroy()

-- Camera sensitivity (QA hotfix 7): its own range, default, NaN fallback and a float32 round trip.
local foundationSettings = environment.require("FoundationConfig").SETTINGS
local minSensitivity, maxSensitivity = Settings.Range("CameraSensitivity")
expect(
	minSensitivity == foundationSettings.MIN_CAMERA_SENSITIVITY
		and maxSensitivity == foundationSettings.MAX_CAMERA_SENSITIVITY
		and minSensitivity == 0.2
		and maxSensitivity == 2,
	"Camera sensitivity range is 0.2..2"
)
local minVolume, maxVolume = Settings.Range("MusicVolume")
expect(minVolume == 0 and maxVolume == 1, "Volume range is unchanged")
expect(action.SetCameraSensitivity == 7, "Camera sensitivity uses action 7")
local sensitivityPlayer = player({})
local sensitivityBinding = Settings.Start(sensitivityPlayer)
expect(Settings.Get("CameraSensitivity") == 0.8, "Missing sensitivity attribute uses the 0.8 default")
sensitivityPlayer:SetAttribute("CameraSensitivity", 1.5)
expect(Settings.Get("CameraSensitivity") == 1.5, "Sensitivity attribute updates the store")
Settings.Set("CameraSensitivity", 5)
expect(Settings.Get("CameraSensitivity") == 2, "Sensitivity preview clamps high")
Settings.Set("CameraSensitivity", 0.05)
expect(Settings.Get("CameraSensitivity") == 0.2, "Sensitivity preview clamps low (not to the volume floor)")
Settings.Set("CameraSensitivity", 0 / 0)
expect(Settings.Get("CameraSensitivity") == 0.8, "NaN sensitivity preview uses the default")
Settings.Set("CameraSensitivity", math.huge)
expect(Settings.Get("CameraSensitivity") == 0.8, "Infinite sensitivity preview uses the default")
table.clear(sent)
local sensitivityRevision = 30
onSend = function(request: any): ()
	task.delay(0.01, function(): ()
		if request.action == action.SetCameraSensitivity then
			sensitivityPlayer:SetAttribute("CameraSensitivity", request.value)
		end
		sensitivityRevision += 1
		sensitivityBinding.ApplySnapshot(snapshot(sensitivityPlayer, sensitivityRevision))
	end)
end
Settings.BeginPreview("CameraSensitivity")
Settings.Set("CameraSensitivity", 1.37)
Settings.Commit("CameraSensitivity")
advance(cooldown * 4)
expect(
	#sent >= 1 and sent[1].request.action == action.SetCameraSensitivity and sent[1].request.value == wire(1.37),
	"Sensitivity commit sends action 7 with the float32 value"
)
expect(sensitivityPlayer:GetAttribute("CameraSensitivity") == wire(1.37), "Sensitivity round trip lands on the server")
local settledSensitivity = #sent
advance(responseTimeout * 2)
expect(#sent == settledSensitivity, "Matching sensitivity snapshot ends retries")
onSend = nil
sensitivityBinding.Destroy()

-- Base Marker (QA hotfix 5): an On / Off setting like Camera Shake, synced from the same player
-- attribute ReturnWaypointController reads.
local returnWaypointKey = environment.require("HUDConfig").SETTINGS.KEYS.RETURN_WAYPOINT
expect(
	returnWaypointKey == "ReturnWaypoint" and returnWaypointKey == environment.require("ReturnWaypointAttribute"),
	"Base Marker setting name is the attribute ReturnWaypointController reads"
)
expect(action.SetReturnWaypoint == 8, "Base Marker uses action 8")
local waypointPlayer = player({})
local waypointBinding = Settings.Start(waypointPlayer)
expect(Settings.Get("ReturnWaypoint") == true, "Missing Base Marker attribute uses the On default")
waypointPlayer:SetAttribute("ReturnWaypoint", false)
expect(Settings.Get("ReturnWaypoint") == false, "Base Marker attribute updates the store")
-- Start from Off, so a bad value that was merely ignored (left Off) fails these checks.
Settings.Set("ReturnWaypoint", false)
expect(Settings.Get("ReturnWaypoint") == false, "Base Marker can be set Off locally")
Settings.Set("ReturnWaypoint", 0 :: any)
expect(Settings.Get("ReturnWaypoint") == true, "A non-boolean Base Marker value falls back to On")
Settings.Set("ReturnWaypoint", false)
Settings.Set("ReturnWaypoint", "false" :: any)
expect(Settings.Get("ReturnWaypoint") == true, "A string Base Marker value falls back to On")
waypointPlayer:SetAttribute("ReturnWaypoint", true)
table.clear(sent)
local waypointRevision = 40
onSend = function(request: any): ()
	task.delay(0.01, function(): ()
		if request.action == action.SetReturnWaypoint then
			waypointPlayer:SetAttribute("ReturnWaypoint", request.enabled)
		end
		waypointRevision += 1
		waypointBinding.ApplySnapshot(snapshot(waypointPlayer, waypointRevision))
	end)
end
Settings.Set("ReturnWaypoint", false)
Settings.Commit("ReturnWaypoint")
advance(cooldown * 4)
expect(
	#sent >= 1
		and sent[1].request.action == action.SetReturnWaypoint
		and sent[1].request.enabled == false
		and sent[1].request.value == 0,
	"Base Marker Off sends action 8 with enabled false"
)
-- The fake server above writes the attribute; the real validation is in the profile settings suite.
expect(waypointPlayer:GetAttribute("ReturnWaypoint") == false, "The client settles on the (fake) server's Off reply")
local settledWaypoint = #sent
advance(responseTimeout * 2)
expect(#sent == settledWaypoint, "Matching Base Marker snapshot ends retries")
Settings.Set("ReturnWaypoint", true)
Settings.Commit("ReturnWaypoint")
advance(cooldown * 4)
expect(
	waypointPlayer:GetAttribute("ReturnWaypoint") == true and Settings.Get("ReturnWaypoint") == true,
	"Base Marker On round trip"
)
onSend = nil
waypointBinding.Destroy()

-- Performance Mode follows the device until the player picks it.
local chosenAttribute = environment.require("FoundationConfig").SETTINGS.PERFORMANCE_MODE_CHOSEN_ATTRIBUTE
local desktopPlayer = player({ PerformanceMode = true })
local desktopBinding = Settings.Start(desktopPlayer)
expect(Settings.Get("PerformanceMode") == false, "Unchosen saved value is ignored on a keyboard device")
desktopPlayer:SetAttribute(chosenAttribute, true)
expect(Settings.Get("PerformanceMode") == true, "A recorded choice applies the saved value")
desktopBinding.Destroy()

local function loadOn(touch: boolean, keyboard: boolean, console: boolean): any
	device.TouchEnabled = touch
	device.KeyboardEnabled = keyboard
	tenFoot = console
	modules.PlayerSettingsClient = nil
	return environment.require("PlayerSettingsClient")
end
local phoneSettings = loadOn(true, false, false)
expect(phoneSettings.Get("PerformanceMode") == true, "A phone starts in Performance Mode before its profile loads")
local phonePlayer = player({ PerformanceMode = false })
local phoneBinding = phoneSettings.Start(phonePlayer)
expect(phoneSettings.Get("PerformanceMode") == true, "A phone keeps Performance Mode on until the player chooses")
phonePlayer:SetAttribute(chosenAttribute, true)
expect(phoneSettings.Get("PerformanceMode") == false, "A phone player's saved off wins once chosen")
phonePlayer:SetAttribute(chosenAttribute, false)
expect(phoneSettings.Get("PerformanceMode") == true, "Clearing the choice returns to the device default")
phoneBinding.Destroy()
expect(loadOn(true, true, false).Get("PerformanceMode") == false, "A touch laptop with a keyboard defaults off")
expect(loadOn(true, false, true).Get("PerformanceMode") == false, "A console defaults off")
print(`PASS {assertions} settings client assertions (production module, offline engine doubles)`)
