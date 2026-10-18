--!strict
-- Execute the production mixer unchanged against immediate and deferred engine events.
local sources: { [string]: string } = {}
-- LOAD_PRODUCTION_SOURCES

local assertions = 0
local function expect(value: boolean, message: string): ()
	assert(value, message)
	assertions += 1
end

local function scenario(deferred: boolean): ()
	local queued: { () -> () } = {}
	local function flush(): ()
		local count = 0
		while #queued > 0 do
			local callback = table.remove(queued, 1)
			callback()
			count += 1
			assert(count < 1000, "Audio observer must settle without a loop")
		end
	end
	local function signal(): any
		local connections: { any } = {}
		local event = {}
		function event:Connect(callback: (...any) -> ()): any
			local connection = { Connected = true, callback = callback }
			function connection:Disconnect(): ()
				self.Connected = false
			end
			table.insert(connections, connection)
			return connection
		end
		function event:Fire(...: any): ()
			local arguments = table.pack(...)
			for _, connection in table.clone(connections) do
				if connection.Connected then
					local function fire(): ()
						if connection.Connected then
							connection.callback(table.unpack(arguments, 1, arguments.n))
						end
					end
					if deferred then
						table.insert(queued, fire)
					else
						fire()
					end
				end
			end
		end
		return event
	end

	local soundVolumeWrites = 0
	local methods: any = {}
	function methods:IsA(className: string): boolean
		return self.ClassName == className or className == "Instance"
	end
	function methods:GetChildren(): { any }
		return table.clone(self._children)
	end
	function methods:GetDescendants(): { any }
		local found: { any } = {}
		local function visit(parent: any): ()
			for _, child in parent:GetChildren() do
				table.insert(found, child)
				visit(child)
			end
		end
		visit(self)
		return found
	end
	function methods:IsDescendantOf(parent: any): boolean
		local ancestor = self.Parent
		while ancestor ~= nil do
			if ancestor == parent then
				return true
			end
			ancestor = ancestor.Parent
		end
		return false
	end
	function methods:FindFirstChildOfClass(className: string): any
		for _, child in self:GetChildren() do
			if child:IsA(className) then
				return child
			end
		end
		return nil
	end
	function methods:FindFirstChild(name: string): any
		for _, child in self:GetChildren() do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	function methods:GetPropertyChangedSignal(name: string): any
		if self._signals[name] == nil then
			self._signals[name] = signal()
		end
		return self._signals[name]
	end
	function methods:Destroy(): ()
		self.Destroying:Fire()
		for _, child in self:GetChildren() do
			child:Destroy()
		end
		self.Parent = nil
	end
	local function create(className: string): any
		local values: any = {
			Name = className,
			ClassName = className,
			Volume = 1,
			_children = {},
			_signals = {},
			DescendantAdded = signal(),
			ChildAdded = signal(),
			AncestryChanged = signal(),
			Destroying = signal(),
		}
		local instance: any = nil
		instance = setmetatable({}, {
			__index = function(_self: any, key: string): any
				return methods[key] or values[key]
			end,
			__newindex = function(_self: any, key: string, value: any): ()
				local old = values[key]
				if old == value then
					return
				end
				if key == "Volume" and className == "Sound" then
					soundVolumeWrites += 1
				end
				values[key] = value
				if key == "Parent" then
					if old ~= nil then
						local index = table.find(old._children, instance)
						if index ~= nil then
							table.remove(old._children, index)
						end
					end
					if value ~= nil then
						table.insert(value._children, instance)
					end
					local moved = { instance }
					for _, child in instance:GetDescendants() do
						table.insert(moved, child)
					end
					for _, item in moved do
						item.AncestryChanged:Fire(item, item.Parent)
					end
					if value ~= nil then
						value.ChildAdded:Fire(instance)
						local ancestor = value
						while ancestor ~= nil do
							for _, item in moved do
								ancestor.DescendantAdded:Fire(item)
							end
							ancestor = ancestor.Parent
						end
					end
				end
				if values._signals[key] ~= nil then
					values._signals[key]:Fire()
				end
			end,
		})
		return instance
	end
	local function child(className: string, name: string, parent: any): any
		local instance = create(className)
		instance.Name = name
		instance.Parent = parent
		return instance
	end

	local dataModel = create("DataModel")
	local soundService = child("SoundService", "SoundService", dataModel)
	local workspace = child("Workspace", "Workspace", dataModel)
	local player = child("Player", "LocalPlayer", dataModel)
	local playerGui = child("PlayerGui", "PlayerGui", player)
	local ambience = child("Folder", "Ambience", soundService)
	local lobby = child("Folder", "LobbyPlaylist", soundService)
	local raid = child("Folder", "RaidAudio", soundService)
	local music = child("Sound", "MoonMusic", ambience)
	local lobbyMusic = child("Sound", "LobbyMusic", lobby)
	local raidTheme = child("Sound", "theme", child("Folder", "Songs", raid))
	local raidImpact = child("Sound", "DropImpact", raid)
	local hum = child("Sound", "GeneratorHum", workspace)
	local button = child("Sound", "Click", playerGui)
	local footsteps = child("SoundGroup", "Footsteps", soundService)
	footsteps.Volume = 0.7
	local footstepEffect = child("ReverbSoundEffect", "FootstepReverb", footsteps)
	local remoteStep = child("Sound", "Running", workspace)
	remoteStep.SoundGroup = footsteps
	local mute = child("SoundGroup", "LocalFootstepSourceMute", soundService)
	mute.Volume = 0
	local mutedStep = child("Sound", "Running", workspace)
	mutedStep.SoundGroup = mute
	local custom = child("SoundGroup", "CaveEffects", soundService)
	local customSound = child("Sound", "AlreadyAuthored", ambience)
	customSound.SoundGroup = custom
	local values: any = { MusicVolume = 1, SoundEffectsVolume = 1 }
	local settings = { Changed = signal() }
	function settings.Get(name: string): any
		return values[name]
	end
	local function setSetting(name: string, value: number): ()
		values[name] = value
		settings.Changed:Fire(name, value)
		flush()
	end
	local modules: any = { PlayerSettingsClient = settings }
	local replicatedStorage = {
		Shared = {
			Config = { HUDConfig = "HUDConfig" },
			Modules = { PlayerSettingsClient = "PlayerSettingsClient" },
		},
	}
	local services = {
		ReplicatedStorage = replicatedStorage,
		Players = { LocalPlayer = player },
		SoundService = soundService,
		Workspace = workspace,
	}
	local environment: any = setmetatable({
		Instance = { new = create },
		game = {
			GetService = function(_self: any, name: string): any
				assert(services[name] ~= nil, "Unexpected service " .. name)
				return services[name]
			end,
		},
	}, { __index = getfenv() })
	local function requireSource(name: string): any
		if modules[name] == nil then
			local source = assert(sources[name], "Missing fixture source " .. name)
			local chunk = assert(loadstring(source, name))
			setfenv(chunk, environment)
			modules[name] = chunk()
		end
		return modules[name]
	end
	environment.require = requireSource
	local mixer = requireSource("AudioMixer")
	mixer.Start()
	flush()
	local musicGroup = soundService:FindFirstChild("Music")
	local sfxGroup = soundService:FindFirstChild("SFX")
	expect(musicGroup ~= nil and sfxGroup ~= nil, "Start creates both local groups")
	expect(musicGroup.Volume == 1 and sfxGroup.Volume == 1, "Default one preserves today's mix")
	expect(music.SoundGroup == musicGroup, "Existing Ambience track is music")
	expect(lobbyMusic.SoundGroup == musicGroup, "Existing LobbyPlaylist track is music")
	expect(raidTheme.SoundGroup == musicGroup, "Nested RaidAudio.theme is music")
	expect(raidImpact.SoundGroup == sfxGroup, "Raid impact remains SFX")
	expect(hum.SoundGroup == sfxGroup, "Existing Workspace machinery is SFX")
	expect(button.SoundGroup == sfxGroup, "Existing PlayerGui audio is SFX")
	expect(footsteps.Parent == sfxGroup, "Authored Footsteps group is nested under SFX")
	expect(footsteps.Volume == 0.7 and footstepEffect.Parent == footsteps, "Footstep effects and mix are retained")
	expect(remoteStep.SoundGroup == footsteps, "Footsteps members retain their effect group")
	expect(mute.Parent == soundService and mute.Volume == 0, "Source-mute group remains untouched")
	expect(mutedStep.SoundGroup == mute, "Source-mute members stay silent")
	expect(customSound.SoundGroup == custom and custom.Parent == soundService, "Existing custom group is never stolen")
	mixer.Start()
	flush()
	local musicGroupCount, sfxGroupCount = 0, 0
	for _, instance in soundService:GetChildren() do
		musicGroupCount += if instance.Name == "Music" then 1 else 0
		sfxGroupCount += if instance.Name == "SFX" then 1 else 0
	end
	expect(musicGroupCount == 1 and sfxGroupCount == 1, "Start is idempotent")

	setSetting("MusicVolume", 0.25)
	expect(musicGroup.Volume == 0.25 and sfxGroup.Volume == 1, "Music setting changes only its group")
	setSetting("SoundEffectsVolume", 0.4)
	expect(sfxGroup.Volume == 0.4 and musicGroup.Volume == 0.25, "SFX setting changes only its group")
	expect(footsteps.Volume == 0.7 and mute.Volume == 0, "Settings preserve nested footstep volume and source mute")
	setSetting("MusicVolume", 0)
	setSetting("SoundEffectsVolume", 0)
	expect(musicGroup.Volume == 0 and sfxGroup.Volume == 0, "Both settings permit full mute")
	setSetting("MusicVolume", 1)
	setSetting("SoundEffectsVolume", 1)
	expect(musicGroup.Volume == 1 and sfxGroup.Volume == 1, "Both sliders restore the original mix")

	local lateMusic = child("Sound", "LateMusic", ambience)
	local lateSfx = child("Sound", "FoundationUISound", soundService)
	local lateGuiSfx = child("Sound", "LateClick", playerGui)
	local replicatedModel = create("Model")
	local replicatedSound = child("Sound", "ServerRescueChime", replicatedModel)
	replicatedModel.Parent = workspace
	flush()
	expect(lateMusic.SoundGroup == musicGroup, "Late-added playlist tracks route to music")
	expect(
		lateSfx.SoundGroup == sfxGroup and lateGuiSfx.SoundGroup == sfxGroup,
		"Late SoundService and PlayerGui sounds route to SFX"
	)
	expect(replicatedSound.SoundGroup == sfxGroup, "Replicated model descendants route without server tags")
	lateSfx.SoundGroup = custom
	flush()
	expect(lateSfx.SoundGroup == custom, "Custom group assigned after parenting is respected")
	lateSfx.SoundGroup = nil
	flush()
	expect(lateSfx.SoundGroup == sfxGroup, "A cleared group is routed again")
	lateSfx.SoundGroup = mute
	flush()
	expect(lateSfx.SoundGroup == mute, "Late footstep mute assignment remains untouched")
	local localMirror = child("Sound", "LocalFootstepPlayback", soundService)
	flush()
	expect(localMirror.SoundGroup == sfxGroup, "Ungrouped audible local footstep mirror uses SFX")
	local groupedMirror = create("Sound")
	groupedMirror.SoundGroup = footsteps
	groupedMirror.Parent = soundService
	flush()
	expect(groupedMirror.SoundGroup == footsteps, "A mirror carrying authored effects keeps Footsteps under SFX")
	local lateFootsteps = child("SoundGroup", "Footsteps", soundService)
	flush()
	expect(lateFootsteps.Parent == sfxGroup, "Late-created Footsteps group is nested")
	lateFootsteps.Parent = soundService
	flush()
	expect(lateFootsteps.Parent == sfxGroup, "Replicated Footsteps reparent is composed back under SFX")

	lateMusic.Parent = workspace
	flush()
	expect(lateMusic.SoundGroup == sfxGroup, "Moving a managed track out of a playlist changes its route")
	lateMusic.Parent = lobby
	flush()
	expect(lateMusic.SoundGroup == musicGroup, "Moving a managed sound into a playlist changes its route")
	local movingFolder = child("Folder", "Tracks", workspace)
	local movingSound = child("Sound", "MovingMusic", movingFolder)
	flush()
	movingFolder.Parent = ambience
	flush()
	expect(movingSound.SoundGroup == musicGroup, "Moving an ancestor into a playlist reclassifies its sounds")
	movingFolder.Parent = workspace
	flush()
	expect(movingSound.SoundGroup == sfxGroup, "Moving an ancestor out restores SFX routing")
	local lateTheme = child("Sound", "Uninitialized", raid)
	flush()
	lateTheme.Name = "theme"
	flush()
	expect(lateTheme.SoundGroup == musicGroup, "A late-replicated theme name selects music")
	lateTheme.Name = "incoming"
	flush()
	expect(lateTheme.SoundGroup == sfxGroup, "Only the configured raid theme is music")
	local detached = create("Folder")
	replicatedModel.Parent = detached
	flush()
	replicatedSound.SoundGroup = nil
	flush()
	expect(replicatedSound.SoundGroup == nil, "Sounds leaving observed roots release their property listeners")
	replicatedModel.Parent = workspace
	flush()
	expect(replicatedSound.SoundGroup == sfxGroup, "Streamed-back sounds are observed again")
	playerGui:Destroy()
	flush()
	local replacementGui = create("PlayerGui")
	local replacementClick = child("Sound", "ReplacementClick", replacementGui)
	replacementGui.Parent = player
	flush()
	expect(replacementClick.SoundGroup == sfxGroup, "PlayerGui replacement is observed")
	expect(soundVolumeWrites == 0, "Mixer never changes per-Sound volume or fades")
	localMirror:Destroy()
	flush()
	setSetting("SoundEffectsVolume", 0.5)
	expect(sfxGroup.Volume == 0.5 and mutedStep.SoundGroup == mute, "Destroyed sounds do not break later changes")
end

scenario(false)
scenario(true)
print(`PASS {assertions} audio settings assertions`)
