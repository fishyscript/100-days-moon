--!strict

--[[
	Keeps the vendor-managed local Running sound on HumanoidRootPart so its
	material effects continue to work, but plays an inaudible copy there and a
	non-positional mirror through SoundService. Other players remain spatial.
]]

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local LocalFootstepAudioMirror = {}

local RUNNING_SOUND_NAME = "Running"
local MANAGED_ATTRIBUTE = "BZ1FootstepAudioManaged"
local MUTE_GROUP_NAME = "LocalFootstepSourceMute"
local MIRROR_SOUND_NAME = "LocalFootstepPlayback"
local MIRRORED_EFFECT_ATTRIBUTE = "LocalFootstepMirroredEffect"

type FootstepBinding = {
	source: Sound,
	mirror: Sound,
	originalSoundGroup: SoundGroup?,
	connections: { RBXScriptConnection },
	effectSyncQueued: boolean,
}

local localPlayer = Players.LocalPlayer
local started = false
local muteGroup: SoundGroup? = nil
local activeBinding: FootstepBinding? = nil
local activeCharacter: Model? = nil
local characterConnections: { RBXScriptConnection } = {}
local watchedSounds: { [Sound]: boolean } = {}

local function disconnectAll(connections: { RBXScriptConnection })
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function getMuteGroup(): SoundGroup
	if muteGroup and muteGroup.Parent == SoundService then
		return muteGroup
	end
	muteGroup = nil

	local group = Instance.new("SoundGroup")
	group.Name = MUTE_GROUP_NAME
	group.Volume = 0
	group.Archivable = false
	group.Parent = SoundService
	muteGroup = group
	return group
end

local function syncPlayback(binding: FootstepBinding)
	local source = binding.source
	local mirror = binding.mirror

	if source.Playing then
		if not mirror.Playing then
			-- Beginning at the source position avoids an audible restart if this
			-- adapter binds after the vendor controller has already started it.
			pcall(function()
				mirror.TimePosition = source.TimePosition
			end)
			mirror:Play()
		end
	elseif mirror.Playing then
		mirror:Stop()
	end
end

local function rebuildMirroredEffects(binding: FootstepBinding)
	for _, child in binding.mirror:GetChildren() do
		if child:IsA("SoundEffect") and child:GetAttribute(MIRRORED_EFFECT_ATTRIBUTE) == true then
			child:Destroy()
		end
	end

	for _, child in binding.source:GetChildren() do
		if not child:IsA("SoundEffect") then
			continue
		end

		local clonedEffect: Instance? = nil
		local success = pcall(function()
			clonedEffect = child:Clone()
		end)
		if success and clonedEffect then
			clonedEffect:SetAttribute(MIRRORED_EFFECT_ATTRIBUTE, true)
			clonedEffect.Parent = binding.mirror
		end
	end
end

local function queueEffectSync(binding: FootstepBinding)
	if binding.effectSyncQueued then
		return
	end

	binding.effectSyncQueued = true
	task.defer(function()
		binding.effectSyncQueued = false
		if activeBinding ~= binding or binding.source.Parent == nil then
			return
		end
		rebuildMirroredEffects(binding)
	end)
end

local function releaseBinding(binding: FootstepBinding)
	if activeBinding == binding then
		activeBinding = nil
	end

	disconnectAll(binding.connections)

	pcall(function()
		if binding.source.Parent ~= nil and binding.source.SoundGroup == muteGroup then
			binding.source.SoundGroup = binding.originalSoundGroup
		end
	end)

	binding.mirror:Destroy()
end

local function bindSource(source: Sound)
	if activeBinding and activeBinding.source == source then
		return
	end
	if activeBinding then
		releaseBinding(activeBinding)
	end

	local mirror = Instance.new("Sound")
	mirror.Name = MIRROR_SOUND_NAME
	mirror.Archivable = false
	mirror.SoundId = source.SoundId
	mirror.Volume = source.Volume
	mirror.PlaybackSpeed = source.PlaybackSpeed
	mirror.Looped = source.Looped
	mirror.SoundGroup = source.SoundGroup
	mirror.Parent = SoundService

	local binding: FootstepBinding = {
		source = source,
		mirror = mirror,
		originalSoundGroup = source.SoundGroup,
		connections = {},
		effectSyncQueued = false,
	}
	activeBinding = binding

	source.SoundGroup = getMuteGroup()
	rebuildMirroredEffects(binding)
	syncPlayback(binding)

	table.insert(
		binding.connections,
		source:GetPropertyChangedSignal("SoundId"):Connect(function()
			mirror.SoundId = source.SoundId
			pcall(function()
				mirror.TimePosition = source.TimePosition
			end)
			syncPlayback(binding)
		end)
	)
	table.insert(
		binding.connections,
		source:GetPropertyChangedSignal("Volume"):Connect(function()
			mirror.Volume = source.Volume
		end)
	)
	table.insert(
		binding.connections,
		source:GetPropertyChangedSignal("PlaybackSpeed"):Connect(function()
			mirror.PlaybackSpeed = source.PlaybackSpeed
		end)
	)
	table.insert(
		binding.connections,
		source:GetPropertyChangedSignal("Looped"):Connect(function()
			mirror.Looped = source.Looped
		end)
	)
	table.insert(
		binding.connections,
		source:GetPropertyChangedSignal("Playing"):Connect(function()
			syncPlayback(binding)
		end)
	)
	table.insert(
		binding.connections,
		source.ChildAdded:Connect(function(child)
			if child:IsA("SoundEffect") then
				queueEffectSync(binding)
			end
		end)
	)
	table.insert(
		binding.connections,
		source.ChildRemoved:Connect(function(child)
			if child:IsA("SoundEffect") then
				queueEffectSync(binding)
			end
		end)
	)
	table.insert(
		binding.connections,
		source.AncestryChanged:Connect(function()
			local character = activeCharacter
			if activeBinding == binding and (not character or not source:IsDescendantOf(character)) then
				releaseBinding(binding)
			end
		end)
	)
	table.insert(
		binding.connections,
		source.Destroying:Connect(function()
			releaseBinding(binding)
		end)
	)
end

local function tryBindSource(sound: Sound, character: Model)
	if activeCharacter ~= character or not sound:IsDescendantOf(character) then
		return
	end
	if sound.Name ~= RUNNING_SOUND_NAME or sound:GetAttribute(MANAGED_ATTRIBUTE) ~= true then
		return
	end

	bindSource(sound)
end

local function watchPossibleSource(instance: Instance, character: Model)
	if not instance:IsA("Sound") or instance.Name ~= RUNNING_SOUND_NAME or watchedSounds[instance] then
		return
	end

	local sound = instance
	watchedSounds[sound] = true
	table.insert(
		characterConnections,
		sound:GetAttributeChangedSignal(MANAGED_ATTRIBUTE):Connect(function()
			if sound:GetAttribute(MANAGED_ATTRIBUTE) ~= true then
				local binding = activeBinding
				if binding and binding.source == sound then
					releaseBinding(binding)
				end
				return
			end
			tryBindSource(sound, character)
		end)
	)

	-- Vendor setup may parent the sound before applying its ownership attribute.
	task.defer(function()
		tryBindSource(sound, character)
	end)
end

local function clearCharacter()
	disconnectAll(characterConnections)
	table.clear(watchedSounds)
	activeCharacter = nil

	if activeBinding then
		releaseBinding(activeBinding)
	end
end

local function bindCharacter(character: Model)
	clearCharacter()
	activeCharacter = character

	table.insert(
		characterConnections,
		character.DescendantAdded:Connect(function(instance)
			watchPossibleSource(instance, character)
		end)
	)

	for _, descendant in character:GetDescendants() do
		watchPossibleSource(descendant, character)
	end
end

function LocalFootstepAudioMirror.Start()
	if started then
		return
	end
	started = true

	localPlayer.CharacterAdded:Connect(bindCharacter)
	localPlayer.CharacterRemoving:Connect(function(character)
		if activeCharacter == character then
			clearCharacter()
		end
	end)

	if localPlayer.Character then
		bindCharacter(localPlayer.Character)
	end
end

return table.freeze(LocalFootstepAudioMirror)
