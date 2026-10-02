--!strict

local SoundService = game:GetService("SoundService")

export type PlaylistConfig = {
	FOLDER_NAME: string,
	ORDER_ATTRIBUTE_NAME: string,
}

type TrackEntry = {
	sound: Sound,
	order: number?,
	normalizedName: string,
	serial: number,
}

type LifecycleController = {
	Priority: number,
	Init: () -> (),
}

local OrderedSoundPlaylistController = {}

function OrderedSoundPlaylistController.Create(
	config: PlaylistConfig,
	controllerName: string,
	priority: number?
): LifecycleController
	local playlistFolder: Folder? = nil
	local currentSound: Sound? = nil
	local playbackRevision = 0
	local nextTrackSerial = 0

	local endedConnection: RBXScriptConnection? = nil
	local folderChildAddedConnection: RBXScriptConnection? = nil
	local folderChildRemovedConnection: RBXScriptConnection? = nil
	local soundServiceChildAddedConnection: RBXScriptConnection? = nil
	local soundServiceChildRemovedConnection: RBXScriptConnection? = nil

	local trackSerials: { [Sound]: number } = {}
	local warnedInvalidOrders: { [Sound]: string } = {}
	local warnedDuplicateSignatures: { [string]: boolean } = {}
	local warnedInvalidFolder: Instance? = nil

	local playFirstTrack: () -> ()
	local advanceFrom: (Sound, number) -> ()

	local function disconnect(connection: RBXScriptConnection?)
		if connection ~= nil then
			connection:Disconnect()
		end
	end

	local function getTrackSerial(sound: Sound): number
		local serial = trackSerials[sound]
		if serial ~= nil then
			return serial
		end

		nextTrackSerial += 1
		serial = nextTrackSerial
		trackSerials[sound] = serial
		return serial
	end

	local function getFiniteOrder(sound: Sound): number?
		local value = sound:GetAttribute(config.ORDER_ATTRIBUTE_NAME)
		if typeof(value) == "number" then
			local numericValue = value :: number
			if numericValue == numericValue and numericValue ~= math.huge and numericValue ~= -math.huge then
				warnedInvalidOrders[sound] = nil
				return numericValue
			end
		end

		local signature = `{typeof(value)}:{tostring(value)}`
		if warnedInvalidOrders[sound] ~= signature then
			warnedInvalidOrders[sound] = signature
			warn(
				`[{controllerName}] {sound:GetFullName()} is missing a finite numeric {config.ORDER_ATTRIBUTE_NAME} attribute; it will play after ordered tracks`
			)
		end
		return nil
	end

	local function compareTracks(a: TrackEntry, b: TrackEntry): boolean
		local aOrder = a.order
		local bOrder = b.order
		if aOrder ~= nil and bOrder ~= nil then
			if aOrder ~= bOrder then
				return aOrder < bOrder
			end
		elseif aOrder ~= nil then
			return true
		elseif bOrder ~= nil then
			return false
		end

		if a.normalizedName ~= b.normalizedName then
			return a.normalizedName < b.normalizedName
		end
		if a.sound.Name ~= b.sound.Name then
			return a.sound.Name < b.sound.Name
		end
		return a.serial < b.serial
	end

	local function warnAboutDuplicateOrders(entries: { TrackEntry })
		local namesByOrder: { [number]: { string } } = {}
		for _, entry in entries do
			local order = entry.order
			if order ~= nil then
				local names = namesByOrder[order]
				if names == nil then
					names = {}
					namesByOrder[order] = names
				end
				table.insert(names, entry.sound.Name)
			end
		end

		for order, names in namesByOrder do
			if #names > 1 then
				table.sort(names)
				local signature = `{tostring(order)}:{table.concat(names, "|")}`
				if warnedDuplicateSignatures[signature] ~= true then
					warnedDuplicateSignatures[signature] = true
					warn(
						`[{controllerName}] Duplicate {config.ORDER_ATTRIBUTE_NAME} value {order} on {table.concat(
							names,
							", "
						)}; name order will break the tie`
					)
				end
			end
		end
	end

	local function collectTracks(): { TrackEntry }
		local folder = playlistFolder
		if folder == nil or folder.Parent ~= SoundService then
			return {}
		end

		local entries: { TrackEntry } = {}
		for _, child in folder:GetChildren() do
			if child:IsA("Sound") then
				table.insert(entries, {
					sound = child,
					order = getFiniteOrder(child),
					normalizedName = string.lower(child.Name),
					serial = getTrackSerial(child),
				})
			end
		end

		table.sort(entries, compareTracks)
		warnAboutDuplicateOrders(entries)
		return entries
	end

	local function clearCurrentSound(stopSound: boolean)
		playbackRevision += 1
		disconnect(endedConnection)
		endedConnection = nil

		local sound = currentSound
		currentSound = nil
		if stopSound and sound ~= nil then
			sound:Stop()
		end
	end

	local function playTrack(entry: TrackEntry)
		clearCurrentSound(false)

		local sound = entry.sound
		if playlistFolder == nil or sound.Parent ~= playlistFolder then
			playFirstTrack()
			return
		end

		currentSound = sound
		local revision = playbackRevision
		sound.Looped = false
		sound.TimePosition = 0
		endedConnection = sound.Ended:Connect(function()
			advanceFrom(sound, revision)
		end)
		sound:Play()
	end

	playFirstTrack = function()
		local entries = collectTracks()
		if #entries == 0 then
			clearCurrentSound(false)
			return
		end
		playTrack(entries[1])
	end

	advanceFrom = function(expectedSound: Sound, expectedRevision: number)
		if currentSound ~= expectedSound or playbackRevision ~= expectedRevision then
			return
		end

		local entries = collectTracks()
		if #entries == 0 then
			clearCurrentSound(false)
			return
		end

		local currentIndex: number? = nil
		for index, entry in entries do
			if entry.sound == expectedSound then
				currentIndex = index
				break
			end
		end

		local nextIndex = if currentIndex == nil then 1 else (currentIndex % #entries) + 1
		playTrack(entries[nextIndex])
	end

	local function clearFolderBinding(stopCurrentSound: boolean)
		disconnect(folderChildAddedConnection)
		disconnect(folderChildRemovedConnection)
		folderChildAddedConnection = nil
		folderChildRemovedConnection = nil
		clearCurrentSound(stopCurrentSound)
		playlistFolder = nil
	end

	local function bindFolder(folder: Folder)
		if playlistFolder == folder then
			return
		end

		clearFolderBinding(true)
		playlistFolder = folder

		for _, child in folder:GetChildren() do
			if child:IsA("Sound") then
				child:Stop()
			end
		end

		folderChildAddedConnection = folder.ChildAdded:Connect(function(child: Instance)
			if child:IsA("Sound") and currentSound == nil then
				task.defer(function()
					if playlistFolder == folder and currentSound == nil and child.Parent == folder then
						playFirstTrack()
					end
				end)
			end
		end)
		folderChildRemovedConnection = folder.ChildRemoved:Connect(function(child: Instance)
			if child == currentSound then
				local expectedSound = child :: Sound
				local expectedRevision = playbackRevision
				expectedSound:Stop()
				task.defer(advanceFrom, expectedSound, expectedRevision)
			end
		end)

		playFirstTrack()
	end

	local function tryBindInstance(instance: Instance)
		if instance.Name ~= config.FOLDER_NAME then
			return
		end
		if not instance:IsA("Folder") then
			if warnedInvalidFolder ~= instance then
				warnedInvalidFolder = instance
				warn(`[{controllerName}] SoundService.{config.FOLDER_NAME} must be a Folder`)
			end
			return
		end

		warnedInvalidFolder = nil
		bindFolder(instance)
	end

	local function validateConfig()
		if type(config.FOLDER_NAME) ~= "string" or config.FOLDER_NAME == "" then
			error(`[{controllerName}] FOLDER_NAME must be a non-empty string`, 2)
		end
		if type(config.ORDER_ATTRIBUTE_NAME) ~= "string" or config.ORDER_ATTRIBUTE_NAME == "" then
			error(`[{controllerName}] ORDER_ATTRIBUTE_NAME must be a non-empty string`, 2)
		end
	end

	local controller = {
		Priority = priority or 90,
		Init = function()
			validateConfig()

			disconnect(soundServiceChildAddedConnection)
			disconnect(soundServiceChildRemovedConnection)
			clearFolderBinding(true)

			soundServiceChildAddedConnection = SoundService.ChildAdded:Connect(tryBindInstance)
			soundServiceChildRemovedConnection = SoundService.ChildRemoved:Connect(function(child: Instance)
				if child == playlistFolder then
					clearFolderBinding(true)
				end
			end)

			local existing = SoundService:FindFirstChild(config.FOLDER_NAME)
			if existing ~= nil then
				tryBindInstance(existing)
			end
		end,
	}

	return controller
end

return OrderedSoundPlaylistController
