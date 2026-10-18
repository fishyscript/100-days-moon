--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)

export type Name = HUDConfig.SettingName
export type Value = HUDConfig.SettingValue

local SETTINGS = HUDConfig.SETTINGS
local values: { [Name]: Value } = table.clone(SETTINGS.DEFAULTS)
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

function PlayerSettingsClient.Set(name: Name, value: Value): ()
	local default = SETTINGS.DEFAULTS[name]
	if default == nil then
		return
	end
	local normalized: Value = default
	if type(default) == "number" then
		if type(value) == "number" and value == value and math.abs(value) < math.huge then
			normalized = math.clamp(value, SETTINGS.MIN_VOLUME, SETTINGS.MAX_VOLUME)
		end
	elseif type(value) == "boolean" then
		normalized = value
	end
	if values[name] ~= normalized then
		values[name] = normalized
		changed:Fire(name, normalized)
	end
end

-- The persistence layer can subscribe here when settings are saved in step 8.
function PlayerSettingsClient.Commit(name: Name): ()
	if SETTINGS.DEFAULTS[name] ~= nil then
		committed:Fire(name, values[name])
	end
end

return table.freeze(PlayerSettingsClient)
