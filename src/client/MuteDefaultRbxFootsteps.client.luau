--!strict

local Workspace = game:GetService("Workspace")

local TARGET_SOUND_ID = "rbxasset://sounds/action_footsteps_plastic.mp3"

type TrackedSoundState = {
	volumeChanged: RBXScriptConnection?,
	playingChanged: RBXScriptConnection?,
	soundIdChanged: RBXScriptConnection?,
}

local trackedSounds: { [Sound]: TrackedSoundState } = {}

local function disconnectConnection(connection: RBXScriptConnection?)
	if connection then
		connection:Disconnect()
	end
end

local function stopEnforcing(state: TrackedSoundState)
	disconnectConnection(state.volumeChanged)
	disconnectConnection(state.playingChanged)

	state.volumeChanged = nil
	state.playingChanged = nil
end

local function enforceMuted(sound: Sound)
	if sound.SoundId ~= TARGET_SOUND_ID then
		return
	end

	if sound.Volume ~= 0 then
		sound.Volume = 0
	end

	if sound.Playing then
		sound:Stop()
	end
end

local function refreshSound(sound: Sound)
	local state = trackedSounds[sound]
	if not state then
		return
	end

	if sound.SoundId == TARGET_SOUND_ID then
		if not state.volumeChanged then
			state.volumeChanged = sound:GetPropertyChangedSignal("Volume"):Connect(function()
				enforceMuted(sound)
			end)
			state.playingChanged = sound:GetPropertyChangedSignal("Playing"):Connect(function()
				enforceMuted(sound)
			end)
		end

		enforceMuted(sound)
	else
		stopEnforcing(state)
	end
end

local function untrackSound(sound: Sound)
	local state = trackedSounds[sound]
	if not state then
		return
	end

	stopEnforcing(state)
	disconnectConnection(state.soundIdChanged)
	trackedSounds[sound] = nil
end

local function trackSound(instance: Instance)
	if not instance:IsA("Sound") then
		return
	end

	local sound = instance
	if trackedSounds[sound] then
		return
	end

	trackedSounds[sound] = {
		soundIdChanged = sound:GetPropertyChangedSignal("SoundId"):Connect(function()
			refreshSound(sound)
		end),
	}

	refreshSound(sound)
end

Workspace.DescendantAdded:Connect(trackSound)
Workspace.DescendantRemoving:Connect(function(instance)
	if instance:IsA("Sound") then
		untrackSound(instance)
	end
end)

for _, instance in Workspace:GetDescendants() do
	trackSound(instance)
end
