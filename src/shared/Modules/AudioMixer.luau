--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local AUDIO = HUDConfig.AUDIO

type Connections = { RBXScriptConnection }

local AudioMixer = {}
local started = false
local musicGroup: SoundGroup? = nil
local sfxGroup: SoundGroup? = nil
local roots: { [Instance]: boolean } = {}
local sounds: { [Sound]: Connections } = {}
local groups: { [SoundGroup]: Connections } = {}
local playlistNames: { [string]: boolean } = {}
for _, name in AUDIO.PLAYLIST_FOLDER_NAMES do
	playlistNames[name] = true
end

local function disconnect(connections: Connections): ()
	for _, connection in connections do
		connection:Disconnect()
	end
end

local function isObserved(sound: Sound): boolean
	for root in roots do
		if sound:IsDescendantOf(root) then
			return true
		end
	end
	return false
end

local function isMusic(sound: Sound): boolean
	local ancestor = sound.Parent
	while ancestor ~= nil do
		if ancestor:IsA("Folder") then
			if playlistNames[ancestor.Name] then
				return true
			end
			if ancestor.Name == AUDIO.RAID_FOLDER_NAME and sound.Name == AUDIO.RAID_THEME_NAME then
				return true
			end
		end
		ancestor = ancestor.Parent
	end
	return false
end

local function route(sound: Sound): ()
	local current = sound.SoundGroup
	if current ~= nil then
		if current.Name == AUDIO.SOURCE_MUTE_GROUP_NAME then
			return
		end
		-- Authored effect chains remain owned by their existing group. Only our
		-- own routes may change when a sound moves into or out of a playlist.
		if current ~= musicGroup and current ~= sfxGroup then
			return
		end
	end
	local target = if isMusic(sound) then musicGroup else sfxGroup
	if current ~= target then
		sound.SoundGroup = target
	end
end

local function observeSound(sound: Sound): ()
	if sounds[sound] ~= nil then
		return
	end
	local connections: Connections = {}
	sounds[sound] = connections
	local function forget(): ()
		disconnect(connections)
		sounds[sound] = nil
	end
	table.insert(connections, sound.Destroying:Connect(forget))
	table.insert(
		connections,
		sound.AncestryChanged:Connect(function(): ()
			if isObserved(sound) then
				route(sound)
			else
				forget()
			end
		end)
	)
	table.insert(
		connections,
		sound:GetPropertyChangedSignal("Name"):Connect(function(): ()
			route(sound)
		end)
	)
	-- Replication and the footstep mirror can assign a group after parenting.
	-- Re-evaluate nil/owned routes, while leaving a newly assigned group alone.
	table.insert(
		connections,
		sound:GetPropertyChangedSignal("SoundGroup"):Connect(function(): ()
			route(sound)
		end)
	)
	route(sound)
end

local function observeGroup(group: SoundGroup): ()
	if groups[group] ~= nil or group == musicGroup or group == sfxGroup then
		return
	end
	local connections: Connections = {}
	groups[group] = connections
	local function nestFootsteps(): ()
		if group.Name == AUDIO.FOOTSTEPS_GROUP_NAME and group.Parent ~= sfxGroup then
			group.Parent = sfxGroup
		end
	end
	table.insert(connections, group:GetPropertyChangedSignal("Name"):Connect(nestFootsteps))
	table.insert(
		connections,
		group.AncestryChanged:Connect(function(): ()
			if group:IsDescendantOf(SoundService) then
				nestFootsteps()
			else
				disconnect(connections)
				groups[group] = nil
			end
		end)
	)
	table.insert(
		connections,
		group.Destroying:Connect(function(): ()
			disconnect(connections)
			groups[group] = nil
		end)
	)
	nestFootsteps()
end

local function observeRoot(root: Instance): ()
	if roots[root] then
		return
	end
	roots[root] = true
	root.DescendantAdded:Connect(function(instance: Instance): ()
		if instance:IsA("Sound") then
			observeSound(instance)
		elseif root == SoundService and instance:IsA("SoundGroup") then
			observeGroup(instance)
		end
	end)
	root.Destroying:Connect(function(): ()
		roots[root] = nil
	end)
	for _, instance in root:GetDescendants() do
		if instance:IsA("Sound") then
			observeSound(instance)
		elseif root == SoundService and instance:IsA("SoundGroup") then
			observeGroup(instance)
		end
	end
end

local function applyVolumes(): ()
	local music = PlayerSettingsClient.Get("MusicVolume")
	local sfx = PlayerSettingsClient.Get("SoundEffectsVolume")
	if musicGroup ~= nil and type(music) == "number" then
		musicGroup.Volume = music
	end
	if sfxGroup ~= nil and type(sfx) == "number" then
		sfxGroup.Volume = sfx
	end
end

function AudioMixer.Start(): ()
	if started then
		return
	end
	started = true
	local music = Instance.new("SoundGroup")
	music.Name = AUDIO.MUSIC_GROUP_NAME
	musicGroup = music
	local sfx = Instance.new("SoundGroup")
	sfx.Name = AUDIO.SFX_GROUP_NAME
	sfxGroup = sfx
	applyVolumes()
	music.Parent = SoundService
	sfx.Parent = SoundService

	PlayerSettingsClient.Changed:Connect(function(name: PlayerSettingsClient.Name): ()
		if name == "MusicVolume" or name == "SoundEffectsVolume" then
			applyVolumes()
		end
	end)
	observeRoot(SoundService)
	observeRoot(Workspace)
	local player = Players.LocalPlayer
	player.ChildAdded:Connect(function(child: Instance): ()
		if child:IsA("PlayerGui") then
			observeRoot(child)
		end
	end)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui ~= nil then
		observeRoot(playerGui)
	end
end

return AudioMixer
