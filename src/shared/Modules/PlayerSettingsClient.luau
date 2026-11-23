--!strict

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local FoundationConfig = require(ReplicatedStorage.Shared.Config.FoundationConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

export type Name = HUDConfig.SettingName
export type Value = HUDConfig.SettingValue
type Request = { action: number, revision: number, enabled: boolean, value: number }
export type Snapshot = {
	revision: number,
	ready: boolean,
	reducedHudMotion: boolean,
	musicVolume: number,
	soundEffectsVolume: number,
	performanceMode: boolean,
	cameraShake: boolean,
	cameraSensitivity: number,
	returnWaypoint: boolean,
}
export type Binding = {
	ApplySnapshot: (snapshot: Snapshot) -> (),
	RequestSync: () -> (),
	SetReducedHudMotion: (enabled: boolean) -> (),
	Destroy: () -> (),
}

local SETTINGS = HUDConfig.SETTINGS
local FOUNDATION_SETTINGS = FoundationConfig.SETTINGS
local PERFORMANCE_CHOSEN = FOUNDATION_SETTINGS.PERFORMANCE_MODE_CHOSEN_ATTRIBUTE

-- Until the player sets Performance Mode, touch-first devices (phones, tablets) run it
-- on and PC and console run it off. Read once: a tablet that later reports a keyboard
-- keeps the default it started with.
local function devicePerformanceDefault(): boolean
	local touchFirst = UserInputService.TouchEnabled
		and not UserInputService.KeyboardEnabled
		and not GuiService:IsTenFootInterface()
	return if touchFirst
		then FOUNDATION_SETTINGS.TOUCH_PERFORMANCE_MODE_DEFAULT
		else FOUNDATION_SETTINGS.OTHER_PERFORMANCE_MODE_DEFAULT
end

local DEVICE_PERFORMANCE_DEFAULT = devicePerformanceDefault()
local DEFAULTS: { [Name]: Value } = table.clone(SETTINGS.DEFAULTS)
DEFAULTS["PerformanceMode" :: Name] = DEVICE_PERFORMANCE_DEFAULT
local values: { [Name]: Value } = table.clone(DEFAULTS)
local authoritativeValues: { [Name]: Value } = table.clone(DEFAULTS)
local previews: { [Name]: boolean } = {}
local changed = Instance.new("BindableEvent")
changed.Name = SETTINGS.CHANGED_EVENT_NAME
local committed = Instance.new("BindableEvent")
committed.Name = SETTINGS.COMMITTED_EVENT_NAME

local PlayerSettingsClient = {
	Changed = changed.Event,
	Committed = committed.Event,
}

function PlayerSettingsClient.Get(name: Name): Value
	return values[name]
end

-- A numeric setting's allowed range (volumes 0..1, camera sensitivity its own).
function PlayerSettingsClient.Range(name: Name): (number, number)
	local range = SETTINGS.RANGES[name]
	if range then
		return range.min, range.max
	end
	return SETTINGS.MIN_VOLUME, SETTINGS.MAX_VOLUME
end

function PlayerSettingsClient.Set(name: Name, value: Value): ()
	local default = SETTINGS.DEFAULTS[name]
	if default == nil then
		return
	end
	local normalized: Value = default
	if type(default) == "number" then
		if type(value) == "number" and value == value and math.abs(value) < math.huge then
			local minimum, maximum = PlayerSettingsClient.Range(name)
			normalized = math.clamp(value, minimum, maximum)
		end
	elseif type(value) == "boolean" then
		normalized = value
	end
	if values[name] ~= normalized then
		values[name] = normalized
		changed:Fire(name, normalized)
	end
end

function PlayerSettingsClient.Commit(name: Name): ()
	if SETTINGS.DEFAULTS[name] ~= nil then
		previews[name] = nil
		committed:Fire(name, values[name])
	end
end

function PlayerSettingsClient.BeginPreview(name: Name): ()
	if SETTINGS.DEFAULTS[name] ~= nil then
		previews[name] = true
	end
end

function PlayerSettingsClient.CancelPreview(name: Name): ()
	if SETTINGS.DEFAULTS[name] ~= nil then
		previews[name] = nil
		PlayerSettingsClient.Set(name, authoritativeValues[name])
	end
end

-- Foundation mounts this in both places, independently of the game-only settings UI.
function PlayerSettingsClient.Start(player: Player): Binding
	local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
	local actions: { [Name]: number } = {
		MusicVolume = FoundationNetwork.SettingsAction.SetMusicVolume,
		SoundEffectsVolume = FoundationNetwork.SettingsAction.SetSoundEffectsVolume,
		PerformanceMode = FoundationNetwork.SettingsAction.SetPerformanceMode,
		CameraShake = FoundationNetwork.SettingsAction.SetCameraShake,
		CameraSensitivity = FoundationNetwork.SettingsAction.SetCameraSensitivity,
		ReturnWaypoint = FoundationNetwork.SettingsAction.SetReturnWaypoint,
	}
	local connections: { RBXScriptConnection } = {}
	local pending: { Request } = {}
	local inFlight: Request? = nil
	local probePending = false
	local revision = 0
	local nextSendAt = 0
	local destroyed = false
	local scheduled: thread? = nil
	local cooldown = FoundationConfig.PROFILE.SETTINGS_REQUEST_COOLDOWN_SECONDS
	local responseTimeout = FoundationConfig.PROFILE.SETTINGS_RESPONSE_TIMEOUT_SECONDS
	local float32 = buffer.create(4)

	local function syncAttribute(name: Name): ()
		if destroyed then
			return
		end
		local attribute = player:GetAttribute(name)
		local value = if type(attribute) == "number" or type(attribute) == "boolean" then attribute else DEFAULTS[name]
		if name == "PerformanceMode" and player:GetAttribute(PERFORMANCE_CHOSEN) ~= true then
			value = DEVICE_PERFORMANCE_DEFAULT
		end
		authoritativeValues[name] = value
		if not previews[name] then
			PlayerSettingsClient.Set(name, value)
		end
	end

	local flush: () -> ()
	local function schedule(delaySeconds: number): ()
		if scheduled ~= nil then
			task.cancel(scheduled)
			scheduled = nil
		end
		if destroyed then
			return
		end
		scheduled = task.delay(delaySeconds, function(): ()
			scheduled = nil
			flush()
		end)
	end

	flush = function(): ()
		if destroyed then
			return
		end
		local remaining = nextSendAt - os.clock()
		if remaining > 0 then
			schedule(remaining)
			return
		end
		if inFlight == nil then
			local request = table.remove(pending, 1)
			if request == nil then
				return
			end
			inFlight = request
			probePending = false
		end
		local request = inFlight :: Request
		if request.action == FoundationNetwork.SettingsAction.Sync then
			request.revision = revision
			nextSendAt = os.clock() + responseTimeout
			schedule(responseTimeout)
			FoundationNetwork.Packets.SettingsRequest.send(request)
		elseif probePending then
			probePending = false
			nextSendAt = os.clock() + responseTimeout
			schedule(responseTimeout)
			FoundationNetwork.Packets.SettingsRequest.send({
				action = FoundationNetwork.SettingsAction.Sync,
				revision = revision,
				enabled = false,
				value = 0,
			})
		else
			request.revision = revision
			probePending = true
			nextSendAt = os.clock() + responseTimeout
			schedule(responseTimeout)
			FoundationNetwork.Packets.SettingsRequest.send(request)
		end
	end

	local function enqueue(action: number, enabled: boolean, value: number): ()
		if destroyed then
			return
		end
		if
			action == FoundationNetwork.SettingsAction.SetMusicVolume
			or action == FoundationNetwork.SettingsAction.SetSoundEffectsVolume
			or action == FoundationNetwork.SettingsAction.SetCameraSensitivity
		then
			buffer.writef32(float32, 0, value)
			value = buffer.readf32(float32, 0)
		end
		-- Keep committed values separate from display state: an earlier snapshot must
		-- not overwrite a different setting still waiting for its cooldown slot.
		for _, request in pending do
			if request.action == action then
				request.enabled = enabled
				request.value = value
				flush()
				return
			end
		end
		table.insert(pending, { action = action, revision = revision, enabled = enabled, value = value })
		flush()
	end

	for _, settingName in SETTINGS.KEYS do
		local name: Name = settingName :: Name
		table.insert(
			connections,
			player:GetAttributeChangedSignal(name):Connect(function(): ()
				syncAttribute(name)
			end)
		)
		syncAttribute(name)
	end
	table.insert(
		connections,
		player:GetAttributeChangedSignal(PERFORMANCE_CHOSEN):Connect(function(): ()
			syncAttribute("PerformanceMode")
		end)
	)
	table.insert(
		connections,
		committed.Event:Connect(function(name: Name, value: Value): ()
			enqueue(actions[name], value == true, if type(value) == "number" then value else 0)
		end)
	)

	return {
		ApplySnapshot = function(snapshot: Snapshot): ()
			if destroyed then
				return
			end
			revision = snapshot.revision
			nextSendAt = os.clock() + cooldown
			local request = inFlight
			if request ~= nil then
				-- A first Performance Mode choice must also be recorded, or a dropped request
				-- whose value matched the old save would never retry and would later revert.
				local action = request.action
				local matches = if action == FoundationNetwork.SettingsAction.SetMusicVolume
					then snapshot.musicVolume == request.value
					elseif
						action == FoundationNetwork.SettingsAction.SetSoundEffectsVolume
					then snapshot.soundEffectsVolume == request.value
					elseif action == FoundationNetwork.SettingsAction.SetPerformanceMode then snapshot.performanceMode
							== request.enabled
						and player:GetAttribute(PERFORMANCE_CHOSEN) == true
					elseif action == FoundationNetwork.SettingsAction.SetCameraShake then snapshot.cameraShake
						== request.enabled
					elseif
						action == FoundationNetwork.SettingsAction.SetCameraSensitivity
					then snapshot.cameraSensitivity == request.value
					elseif action == FoundationNetwork.SettingsAction.SetReturnWaypoint then snapshot.returnWaypoint
						== request.enabled
					else snapshot.reducedHudMotion == request.enabled
				if request.action == FoundationNetwork.SettingsAction.Sync or (snapshot.ready and matches) then
					inFlight = nil
				end
				probePending = false
			end
			-- Sync replies also roll back rejected/no-op optimistic edits, whose
			-- unchanged server attributes would otherwise emit no changed signal.
			-- Later attribute replication wins if the packet arrived first.
			for _, settingName in SETTINGS.KEYS do
				local name: Name = settingName :: Name
				syncAttribute(name)
			end
			if inFlight ~= nil or #pending > 0 then
				schedule(cooldown)
			elseif scheduled ~= nil then
				task.cancel(scheduled)
				scheduled = nil
			end
		end,
		RequestSync = function(): ()
			enqueue(FoundationNetwork.SettingsAction.Sync, false, 0)
		end,
		SetReducedHudMotion = function(enabled: boolean): ()
			enqueue(FoundationNetwork.SettingsAction.SetReducedHudMotion, enabled, 0)
		end,
		Destroy = function(): ()
			destroyed = true
			if scheduled ~= nil then
				task.cancel(scheduled)
				scheduled = nil
			end
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			table.clear(pending)
			table.clear(previews)
			inFlight = nil
		end,
	}
end

return table.freeze(PlayerSettingsClient)
