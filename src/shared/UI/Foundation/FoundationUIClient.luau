--!strict

local HapticService = game:GetService("HapticService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages:WaitForChild("React")) :: any
local ReactRoblox = require(Packages:WaitForChild("ReactRoblox")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local TutorialSkipClient = require(ReplicatedStorage.Shared.Modules.TutorialSkipClient)
local FoundationApp = require(script.Parent.FoundationApp)
local RaidCutsceneOverlay = require(script.Parent.RaidCutsceneOverlay)
local RaidCutsceneStore = require(script.Parent.RaidCutsceneStore)
local RunIntroOverlay = require(script.Parent.RunIntroOverlay)
local RunRecapStore = require(script.Parent.RunRecapStore)

local e = React.createElement
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
local Packets = FoundationNetwork.Packets

type PlaceKind = "Game" | "Lobby"

local mounted = false
local CUTSCENE_SCREEN_GUI_NAME = "RaidCutsceneOverlay"

local function revisionIsCurrentOrNewer(incoming: number, current: number): boolean
	local delta = (incoming - current) % 65536
	return delta == 0 or delta < 32768
end

local function removePacketListener(packet: any, callback: (...any) -> ())
	local listeners = packet.getListeners()
	for index = #listeners, 1, -1 do
		if listeners[index] == callback then
			table.remove(listeners, index)
		end
	end
end

local function setFullscreenInsets(screenGui: ScreenGui)
	screenGui.IgnoreGuiInset = true
	pcall(function()
		(screenGui :: any).ScreenInsets = Enum.ScreenInsets.None
	end)
	pcall(function()
		(screenGui :: any).SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	end)
	pcall(function()
		(screenGui :: any).ClipToDeviceSafeArea = false
	end)
end

local function playConfiguredSound(assetId: string)
	if assetId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "FoundationUISound"
	sound.SoundId = assetId
	sound.Volume = GameConfig.FOUNDATION.HUD.SOUND_VOLUME
	sound.Parent = SoundService
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	task.delay(GameConfig.FOUNDATION.HUD.SOUND_CLEANUP_SECONDS, function()
		if sound.Parent ~= nil then
			sound:Destroy()
		end
	end)
end

local function playAuthoredSound(folderName: string, soundName: string)
	local folder = SoundService:FindFirstChild(folderName)
	local sound = if folder then folder:FindFirstChild(soundName) else nil
	if sound and sound:IsA("Sound") then
		pcall(function()
			sound.TimePosition = 0
			sound:Play()
		end)
	end
end

local function pulseHaptic()
	local preferredInput = UserInputService:GetLastInputType()
	local ok, supported = pcall(function()
		return HapticService:IsVibrationSupported(preferredInput)
	end)
	if (not ok or not supported) and preferredInput ~= Enum.UserInputType.Gamepad1 then
		preferredInput = Enum.UserInputType.Gamepad1
		ok, supported = pcall(function()
			return HapticService:IsVibrationSupported(preferredInput)
		end)
	end
	if not ok or not supported then
		return
	end
	pcall(function()
		HapticService:SetMotor(preferredInput, Enum.VibrationMotor.Small, GameConfig.FOUNDATION.HUD.HAPTIC_STRENGTH)
		task.delay(GameConfig.FOUNDATION.HUD.HAPTIC_SECONDS, function()
			pcall(function()
				HapticService:SetMotor(preferredInput, Enum.VibrationMotor.Small, 0)
			end)
		end)
	end)
end

local function waitForLoadingScreenExit(cancelled: () -> boolean)
	local loadingConfig = GameConfig.HUD.LOADING_SCREEN
	while not cancelled() do
		local loadingGui = playerGui:FindFirstChild(loadingConfig.SCREEN_GUI_NAME)
		if loadingGui == nil then
			return
		end
		if loadingGui:IsA("ScreenGui") and not loadingGui.Enabled then
			return
		end
		task.wait(GameConfig.FOUNDATION.HUD.LOADING_EXIT_POLL_SECONDS)
	end
end

local FoundationUIClient = {}

function FoundationUIClient.Mount(placeKind: PlaceKind, ownerScript: LuaSourceContainer): () -> ()
	if mounted then
		error("[FoundationUIClient] A Foundation UI root is already mounted", 2)
	end
	mounted = true
	-- Sets GuidanceEnabled from a saved skip before any guidance renders (docs/specs/skip-tutorial.md).
	TutorialSkipClient.Start(placeKind)

	local existing = playerGui:FindFirstChild(GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	local existingCutsceneOverlay = playerGui:FindFirstChild(CUTSCENE_SCREEN_GUI_NAME)
	if existingCutsceneOverlay ~= nil then
		existingCutsceneOverlay:Destroy()
	end
	local existingIntroOverlay = playerGui:FindFirstChild(HUDConfig.RUN_INTRO.SCREEN_GUI_NAME)
	if existingIntroOverlay ~= nil then
		existingIntroOverlay:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = GameConfig.FOUNDATION.HUD.SCREEN_GUI_NAME
	screenGui.DisplayOrder = 80
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	setFullscreenInsets(screenGui)
	screenGui.Parent = playerGui

	local cutsceneScreenGui = Instance.new("ScreenGui")
	cutsceneScreenGui.Name = CUTSCENE_SCREEN_GUI_NAME
	cutsceneScreenGui.DisplayOrder = math.max(
		GameConfig.RAIDS.PRESENTATION.CUTSCENE.DISPLAY_ORDER,
		GameConfig.HUD.CROSSHAIR_OVERLAY.DISPLAY_ORDER + 1,
		GameConfig.HUD.LOADING_SCREEN.DISPLAY_ORDER + 1
	)
	cutsceneScreenGui.Enabled = false
	cutsceneScreenGui.IgnoreGuiInset = true
	cutsceneScreenGui.ResetOnSpawn = false
	cutsceneScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	cutsceneScreenGui:SetAttribute("RaidCutsceneOverlay", true)
	pcall(function()
		(cutsceneScreenGui :: any).ScreenInsets = Enum.ScreenInsets.None
	end)
	pcall(function()
		(cutsceneScreenGui :: any).SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	end)
	pcall(function()
		(cutsceneScreenGui :: any).ClipToDeviceSafeArea = false
	end)
	cutsceneScreenGui.Parent = playerGui

	-- Above the fade and its input blocker, and unlike it, inside the device safe area.
	local introScreenGui = Instance.new("ScreenGui")
	introScreenGui.Name = HUDConfig.RUN_INTRO.SCREEN_GUI_NAME
	introScreenGui.DisplayOrder = cutsceneScreenGui.DisplayOrder + 1
	introScreenGui.Enabled = false
	introScreenGui.ResetOnSpawn = false
	introScreenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	introScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	introScreenGui:SetAttribute("RaidCutsceneOverlay", true)
	introScreenGui.Parent = playerGui

	local host = Instance.new("Frame")
	host.Name = "ReactHost"
	host.BackgroundTransparency = 1
	host.Size = UDim2.fromScale(1, 1)
	host.Parent = screenGui

	local root = ReactRoblox.createRoot(host)
	local cleanedUp = false
	local destroyConnection: RBXScriptConnection? = nil
	local guiDestroyConnection: RBXScriptConnection? = nil
	local cutsceneGuiDestroyConnection: RBXScriptConnection? = nil
	local participantConnections: { RBXScriptConnection } = {}
	local listenerRecords: { { packet: any, callback: (...any) -> () } } = {}
	local loadingGateOpen = placeKind ~= "Game"
	local tutorialSyncScheduled = false
	local tutorialHydrated = false
	local settingsBinding = PlayerSettingsClient.Start(localPlayer)

	local profile = {
		revision = 0,
		ready = false,
		starDust = 0,
		runsPlayed = 0,
		wins = 0,
		bestDay = 0,
		totalRescues = 0,
		totalEnemyKills = 0,
		reducedHudMotion = localPlayer:GetAttribute("ReducedHudMotion") == true,
		musicVolume = PlayerSettingsClient.Get("MusicVolume") :: number,
		soundEffectsVolume = PlayerSettingsClient.Get("SoundEffectsVolume") :: number,
		performanceMode = PlayerSettingsClient.Get("PerformanceMode") :: boolean,
		cameraShake = PlayerSettingsClient.Get("CameraShake") :: boolean,
		cameraSensitivity = PlayerSettingsClient.Get("CameraSensitivity") :: number,
		returnWaypoint = PlayerSettingsClient.Get("ReturnWaypoint") :: boolean,
	}
	local tutorial = {
		revision = 0,
		completionEvent = 0,
		stepEvent = 0,
		completedStep = 0,
		stepDetail = "",
		status = FoundationNetwork.TutorialStatus.Unavailable,
		version = GameConfig.FOUNDATION.TUTORIAL.VERSION,
		entryMode = FoundationNetwork.TutorialEntryMode.None,
		activeStep = 0,
		completedMask = 0,
		replaying = false,
		rewardState = FoundationNetwork.TutorialRewardState.Eligible,
		bonusGranted = false,
		canSkip = false,
		canReplay = false,
		saving = false,
	}
	localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_STATUS_ATTRIBUTE_NAME, tutorial.status)
	localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_REPLAYING_ATTRIBUTE_NAME, tutorial.replaying)
	localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_ENTRY_MODE_ATTRIBUTE_NAME, tutorial.entryMode)
	localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_AUTOMATIC_ENTRY_ATTRIBUTE_NAME, false)
	local recap = {
		revision = 0,
		state = FoundationNetwork.RunRecapState.Hidden,
		result = FoundationNetwork.RunResult.None,
		dayReached = 0,
		astronautsRescued = 0,
		enemiesDefeated = 0,
		starDustEarned = 0,
		starDustBalance = 0,
		elapsedSeconds = 0,
		readyCount = 0,
		partySize = 0,
		returnAt = 0,
		message = "",
	}
	local pendingRecap = {
		revision = 0,
		state = FoundationNetwork.PendingRunRecapState.Hidden,
		result = FoundationNetwork.RunResult.None,
		runId = "",
		dayReached = 0,
		astronautsRescued = 0,
		enemiesDefeated = 0,
		starDustEarned = 0,
		starDustBalance = 0,
		message = "",
	}
	local rejoin = {
		revision = 0,
		state = FoundationNetwork.RejoinState.None,
		dayReached = 0,
		partySize = 0,
		expiresAt = 0,
		message = "",
	}

	local function render(): ()
		if cleanedUp then
			return
		end
		localPlayer:SetAttribute(
			HUDConfig.ATTRIBUTES.RECAP_VISIBLE,
			placeKind == "Game" and recap.state ~= FoundationNetwork.RunRecapState.Hidden
		)
		root:render(e(React.Fragment, nil, {
			Foundation = e(FoundationApp, {
				onPendingRecapCommand = function(action: number)
					if action ~= FoundationNetwork.PendingRunRecapCommandAction.Sync then
						SoundCues.play("ui_confirm")
					end
					Packets.PendingRunRecapCommand.send({
						action = action,
						revision = pendingRecap.revision,
						runId = pendingRecap.runId,
					})
				end,
				onReducedMotionChanged = function(enabled: boolean)
					settingsBinding.SetReducedHudMotion(enabled)
				end,
				onRejoinCommand = function(action: number)
					if action ~= FoundationNetwork.RejoinCommandAction.Sync then
						SoundCues.play("ui_confirm")
					end
					Packets.RejoinCommand.send({
						action = action,
						revision = rejoin.revision,
					})
				end,
				onTutorialCommand = function(action: number)
					Packets.TutorialCommand.send({
						action = action,
						revision = tutorial.revision,
					})
				end,
				loadingComplete = loadingGateOpen,
				placeKind = placeKind,
				pendingRecap = pendingRecap,
				profile = profile,
				recap = recap,
				rejoin = rejoin,
				tutorial = tutorial,
			}),
			RaidCutscene = e(RaidCutsceneOverlay, {
				portalTarget = cutsceneScreenGui,
			}),
			RunIntro = e(RunIntroOverlay, {
				portalTarget = introScreenGui,
			}),
		}))
	end

	local function listen(packet: any, callback: (...any) -> ())
		packet.listen(callback)
		table.insert(listenerRecords, { packet = packet, callback = callback })
	end

	listen(Packets.ProfileSnapshot, function(data: any)
		if not revisionIsCurrentOrNewer(data.revision, profile.revision) then
			return
		end
		profile = data
		settingsBinding.ApplySnapshot(data)
		render()
	end)

	listen(Packets.TutorialSnapshot, function(data: any)
		if not revisionIsCurrentOrNewer(data.revision, tutorial.revision) then
			return
		end
		local previousMask = tutorial.completedMask
		local previousActiveStep = tutorial.activeStep
		local previousReplaying = tutorial.replaying
		local previousCompletionEvent = tutorial.completionEvent
		tutorial = data
		localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_STATUS_ATTRIBUTE_NAME, data.status)
		localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_REPLAYING_ATTRIBUTE_NAME, data.replaying)
		localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_ENTRY_MODE_ATTRIBUTE_NAME, data.entryMode)
		if data.entryMode == FoundationNetwork.TutorialEntryMode.Automatic then
			localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_AUTOMATIC_ENTRY_ATTRIBUTE_NAME, true)
		end
		local replayModeChanged = previousReplaying ~= data.replaying
		local newlyCompletedBits = bit32.band(data.completedMask, bit32.bnot(previousMask))
		local tutorialCompleted = tutorialHydrated and data.completionEvent ~= previousCompletionEvent
		if tutorialCompleted then
			local audio = GameConfig.AUDIO.TUTORIAL
			playAuthoredSound(audio.FOLDER_NAME, audio.TUTORIAL_COMPLETE_SOUND_NAME)
		elseif tutorialHydrated and not replayModeChanged and newlyCompletedBits ~= 0 then
			local audio = GameConfig.AUDIO.TUTORIAL
			playAuthoredSound(audio.FOLDER_NAME, audio.STEP_COMPLETE_SOUND_NAME)
		end
		if tutorialHydrated and not replayModeChanged and newlyCompletedBits ~= 0 then
			pulseHaptic()
		end
		if
			not tutorialCompleted
			and tutorialHydrated
			and not replayModeChanged
			and data.activeStep > 0
			and data.activeStep ~= previousActiveStep
		then
			-- The authored slot is blank, so the shared tip cue stands in until one is set. A
			-- step that completed in this snapshot already rang DingShort for the hand-off.
			local assetId = GameConfig.FOUNDATION.HUD.ASSETS.OBJECTIVE_RECEIVED_SOUND
			if assetId ~= "" then
				playConfiguredSound(assetId)
			elseif newlyCompletedBits == 0 then
				SoundCues.play("notify_tip")
			end
		end
		tutorialHydrated = true
		render()
	end)

	listen(Packets.RunRecapSnapshot, function(data: any)
		if not revisionIsCurrentOrNewer(data.revision, recap.revision) then
			return
		end
		local becameReady = recap.state ~= FoundationNetwork.RunRecapState.Ready
			and data.state == FoundationNetwork.RunRecapState.Ready
		recap = data
		if placeKind == "Game" then
			RunRecapStore.Update(data)
		end
		if becameReady then
			playConfiguredSound(GameConfig.FOUNDATION.HUD.ASSETS.RUN_DATA_SEALED_SOUND)
		end
		render()
	end)

	listen(Packets.PendingRunRecapSnapshot, function(data: any)
		if not revisionIsCurrentOrNewer(data.revision, pendingRecap.revision) then
			return
		end
		pendingRecap = data
		render()
	end)

	listen(Packets.RejoinSnapshot, function(data: any)
		if not revisionIsCurrentOrNewer(data.revision, rejoin.revision) then
			return
		end
		rejoin = data
		render()
	end)

	render()

	settingsBinding.RequestSync()
	if placeKind == "Lobby" then
		Packets.PendingRunRecapCommand.send({
			action = FoundationNetwork.PendingRunRecapCommandAction.Sync,
			revision = 0,
			runId = "",
		})
		Packets.RejoinCommand.send({
			action = FoundationNetwork.RejoinCommandAction.Sync,
			revision = 0,
		})
	end

	local function sendTutorialSync()
		Packets.TutorialCommand.send({
			action = FoundationNetwork.TutorialCommandAction.Sync,
			revision = tutorial.revision,
		})
	end

	local function scheduleEligibleTutorialSync()
		if
			cleanedUp
			or not loadingGateOpen
			or tutorialSyncScheduled
			or placeKind ~= "Game"
			or localPlayer:GetAttribute("RunSessionAuthorized") ~= true
			or localPlayer:GetAttribute("RunParticipant") ~= true
		then
			return
		end
		tutorialSyncScheduled = true
		task.delay(GameConfig.FOUNDATION.TUTORIAL.COMMAND_COOLDOWN_SECONDS, function()
			tutorialSyncScheduled = false
			if not cleanedUp then
				sendTutorialSync()
			end
		end)
	end

	if placeKind == "Game" then
		local previousRunState = Workspace:GetAttribute(HUDConfig.ATTRIBUTES.RUN_STATE)
		table.insert(
			participantConnections,
			Workspace:GetAttributeChangedSignal(HUDConfig.ATTRIBUTES.RUN_STATE):Connect(function(): ()
				local state = Workspace:GetAttribute(HUDConfig.ATTRIBUTES.RUN_STATE)
				if HUDConfig.RUN_ENDED_STATES[previousRunState] and not HUDConfig.RUN_ENDED_STATES[state] then
					-- Edit-mode run restarts have no new server recap yet. Keep the revision watermark.
					recap = table.clone(recap)
					recap.state = FoundationNetwork.RunRecapState.Hidden
					RunRecapStore.Reset()
					render()
				end
				previousRunState = state
			end)
		)
		table.insert(
			participantConnections,
			localPlayer:GetAttributeChangedSignal("RunSessionAuthorized"):Connect(scheduleEligibleTutorialSync)
		)
		table.insert(
			participantConnections,
			localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(scheduleEligibleTutorialSync)
		)
	end

	local syncThread = task.spawn(function()
		if placeKind == "Game" then
			waitForLoadingScreenExit(function()
				return cleanedUp
			end)
			loadingGateOpen = true
		end
		if cleanedUp then
			return
		end
		-- Re-render so loading-gated presentation (the Field Manual cue) can start.
		render()
		sendTutorialSync()
		scheduleEligibleTutorialSync()
	end)

	local cleanup: () -> ()
	cleanup = function(): ()
		if cleanedUp then
			return
		end
		cleanedUp = true
		settingsBinding.Destroy()
		mounted = false
		if placeKind == "Game" then
			localPlayer:SetAttribute(HUDConfig.ATTRIBUTES.RECAP_VISIBLE, false)
			RunRecapStore.Reset()
		end
		if destroyConnection ~= nil then
			destroyConnection:Disconnect()
		end
		if guiDestroyConnection ~= nil then
			guiDestroyConnection:Disconnect()
		end
		if cutsceneGuiDestroyConnection ~= nil then
			cutsceneGuiDestroyConnection:Disconnect()
		end
		for _, connection in participantConnections do
			connection:Disconnect()
		end
		table.clear(participantConnections)
		if coroutine.status(syncThread) ~= "dead" and coroutine.running() ~= syncThread then
			task.cancel(syncThread)
		end
		for _, record in listenerRecords do
			removePacketListener(record.packet, record.callback)
		end
		table.clear(listenerRecords)
		local ok, failure = pcall(function()
			root:unmount()
		end)
		if not ok then
			warn(`[FoundationUIClient] React unmount failed: {tostring(failure)}`)
		end
		if screenGui.Parent ~= nil then
			screenGui:Destroy()
		end
		if cutsceneScreenGui.Parent ~= nil then
			cutsceneScreenGui:Destroy()
		end
		if introScreenGui.Parent ~= nil then
			introScreenGui:Destroy()
		end
		RaidCutsceneStore.Reset()
	end

	destroyConnection = ownerScript.Destroying:Connect(cleanup)
	guiDestroyConnection = screenGui.Destroying:Connect(cleanup)
	cutsceneGuiDestroyConnection = cutsceneScreenGui.Destroying:Connect(cleanup)
	return cleanup
end

return table.freeze(FoundationUIClient)
