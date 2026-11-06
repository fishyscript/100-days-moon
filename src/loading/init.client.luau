--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

require(script:WaitForChild("FootstepAudioOnlyGuard"))

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

-- These values cannot depend on ReplicatedStorage. They protect the handoff
-- while the shared config and React packages are still replicating.
local BOOTSTRAP_SCREEN_NAME = "GameLoadingScreen"
local BOOTSTRAP_INPUT_ACTION_NAME = "BlockLoadingScreenInput"
local BOOTSTRAP_DISPLAY_ORDER = 1000000
local BOOTSTRAP_DEPENDENCY_TIMEOUT_SECONDS = 20
local BOOTSTRAP_FAILSAFE_SECONDS = 45
local INPUT_BLOCK_BATCH_SIZE = 64
-- Game HUDs replace these Roblox elements, so dismissing the loader keeps them off
-- instead of restoring the first-frame snapshot.
local GAME_OWNED_CORE_GUI_TYPES: { [Enum.CoreGuiType]: boolean } = {
	[Enum.CoreGuiType.Backpack] = true, -- HotbarController
	[Enum.CoreGuiType.Health] = true, -- HUDVitals
}
local recoveryDeadline: number? = nil

local existing = playerGui:FindFirstChild(BOOTSTRAP_SCREEN_NAME)
if existing ~= nil then
	existing:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = BOOTSTRAP_SCREEN_NAME
screenGui.DisplayOrder = BOOTSTRAP_DISPLAY_ORDER
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ScreenInsets = Enum.ScreenInsets.None
screenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
screenGui.ClipToDeviceSafeArea = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local fallback = Instance.new("Frame")
fallback.Name = "Fallback"
fallback.Active = true
fallback.BackgroundColor3 = Color3.new(0, 0, 0)
fallback.BorderSizePixel = 0
fallback.Size = UDim2.fromScale(1, 1)
fallback.ZIndex = 1
fallback.Parent = screenGui

local host = Instance.new("Frame")
host.Name = "ReactHost"
host.BackgroundTransparency = 1
host.Size = UDim2.fromScale(1, 1)
host.ZIndex = 2
host.Parent = screenGui

local root: any = nil
local finished = false
local bootstrapAborted = false
local boundInputActions: { string } = {}
local coreGuiStates: { [Enum.CoreGuiType]: boolean } = {}
local topbarWasEnabled: boolean? = nil

local function suppressCoreGui()
	for _, coreGuiType in Enum.CoreGuiType:GetEnumItems() do
		if coreGuiType == Enum.CoreGuiType.All then
			continue
		end

		if coreGuiStates[coreGuiType] == nil then
			local ok, wasEnabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, coreGuiType)
			if ok then
				coreGuiStates[coreGuiType] = wasEnabled
			end
		end
		if coreGuiStates[coreGuiType] ~= nil then
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreGuiType, false)
		end
	end
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)

	if topbarWasEnabled == nil then
		local ok, wasEnabled = pcall(StarterGui.GetCore, StarterGui, "TopbarEnabled")
		if ok and type(wasEnabled) == "boolean" then
			topbarWasEnabled = wasEnabled
		end
	end
	if topbarWasEnabled ~= nil then
		pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", false)
	end
end

local function restoreCoreGui()
	for coreGuiType, wasEnabled in coreGuiStates do
		local restoreEnabled = if GAME_OWNED_CORE_GUI_TYPES[coreGuiType] then false else wasEnabled
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreGuiType, restoreEnabled)
	end
	table.clear(coreGuiStates)

	if topbarWasEnabled ~= nil then
		pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", topbarWasEnabled)
		topbarWasEnabled = nil
	end
end

local function releaseRuntime()
	for _, actionName in boundInputActions do
		ContextActionService:UnbindAction(actionName)
	end
	table.clear(boundInputActions)

	local mountedRoot = root
	root = nil
	if mountedRoot ~= nil then
		local ok, failure = pcall(function()
			mountedRoot:unmount()
		end)
		if not ok then
			warn(`[LoadingScreen] React unmount failed: {failure}`)
		end
	end
end

local function finishAndDestroy()
	if finished then
		return
	end
	finished = true
	bootstrapAborted = true
	releaseRuntime()
	restoreCoreGui()
	if screenGui.Parent ~= nil then
		screenGui:Destroy()
	end
end

screenGui.Destroying:Connect(function()
	if finished then
		return
	end
	finished = true
	bootstrapAborted = true
	releaseRuntime()
	restoreCoreGui()
end)

screenGui.Parent = playerGui
suppressCoreGui()
ReplicatedFirst:RemoveDefaultLoadingScreen()

task.spawn(function()
	while not finished do
		suppressCoreGui()
		task.wait(0.5)
	end
end)

task.delay(BOOTSTRAP_FAILSAFE_SECONDS, function()
	while not finished and recoveryDeadline ~= nil and os.clock() < recoveryDeadline do
		task.wait()
	end
	if finished then
		return
	end
	warn("[LoadingScreen] Global failsafe elapsed; dismissing the loading screen")
	finishAndDestroy()
end)

local function expectChild(parent: Instance, childName: string): Instance
	local child = parent:WaitForChild(childName, BOOTSTRAP_DEPENDENCY_TIMEOUT_SECONDS)
	if child == nil then
		error(`[LoadingScreen] Timed out waiting for {parent:GetFullName()}.{childName}`, 2)
	end
	return child
end

local function initializeReactScreen()
	local Packages = expectChild(ReplicatedStorage, "Packages")
	local React = require(expectChild(Packages, "React") :: ModuleScript) :: any
	local ReactRoblox = require(expectChild(Packages, "ReactRoblox") :: ModuleScript) :: any
	local Shared = expectChild(ReplicatedStorage, "Shared")
	local Config = expectChild(Shared, "Config")
	local GameConfig = require(expectChild(Config, "GameConfig") :: ModuleScript) :: any
	local CONFIG = GameConfig.HUD.LOADING_SCREEN
	local LoadingScreen = require(expectChild(script, "LoadingScreen") :: ModuleScript) :: any
	local LoadingTimeline = require(expectChild(script, "LoadingTimeline") :: ModuleScript) :: any

	if bootstrapAborted then
		return
	end
	if CONFIG.SCREEN_GUI_NAME ~= BOOTSTRAP_SCREEN_NAME then
		error("[LoadingScreen] Bootstrap and GameConfig screen names must match", 2)
	end
	if CONFIG.INPUT_BLOCK_ACTION_NAME ~= BOOTSTRAP_INPUT_ACTION_NAME then
		error("[LoadingScreen] Bootstrap and GameConfig input action names must match", 2)
	end

	local function sinkInput()
		return Enum.ContextActionResult.Sink
	end
	local function bindInputItems(actionStem: string, inputItems: { any })
		local batchIndex = 1
		local firstIndex = 1
		while firstIndex <= #inputItems do
			local batch: { any } = {}
			local lastIndex = math.min(firstIndex + INPUT_BLOCK_BATCH_SIZE - 1, #inputItems)
			for index = firstIndex, lastIndex do
				table.insert(batch, inputItems[index])
			end

			local actionName = `{BOOTSTRAP_INPUT_ACTION_NAME}{actionStem}{batchIndex}`
			ContextActionService:BindActionAtPriority(
				actionName,
				sinkInput,
				false,
				CONFIG.INPUT_BLOCK_PRIORITY,
				table.unpack(batch)
			)
			table.insert(boundInputActions, actionName)
			batchIndex += 1
			firstIndex = lastIndex + 1
		end
	end

	bindInputItems("KeyCodes", Enum.KeyCode:GetEnumItems())
	bindInputItems("InputTypes", Enum.UserInputType:GetEnumItems())

	screenGui.DisplayOrder = CONFIG.DISPLAY_ORDER
	host.Name = CONFIG.REACT_HOST_NAME

	local mountedRoot = ReactRoblox.createRoot(host)
	root = mountedRoot
	local ready = false
	local forceDismiss = false

	local function handleMounted()
		task.delay(CONFIG.ENTRY_FADE_SECONDS, function()
			if not finished and fallback.Parent ~= nil then
				fallback:Destroy()
			end
		end)
	end

	local function render()
		if finished or bootstrapAborted or root == nil then
			return
		end
		mountedRoot:render(React.createElement(LoadingScreen, {
			forceDismiss = forceDismiss,
			ready = ready,
			onMounted = handleMounted,
			onFinished = finishAndDestroy,
		}))
	end

	render()

	task.spawn(function()
		local startedAt = os.clock()
		local mapConfig = GameConfig.MAP_GENERATION
		local introHoldUntil: number? = nil
		while not finished do
			local gameMap = Workspace:FindFirstChild("GameMap")
			local attempt = if gameMap ~= nil then gameMap:GetAttribute(mapConfig.ATTRIBUTES.ATTEMPT) else nil
			local state = if gameMap ~= nil then gameMap:GetAttribute(mapConfig.ATTRIBUTES.STATE) else nil
			local preparing = state == mapConfig.STATES.INITIALIZING
				or state == mapConfig.STATES.MANIFEST_READY
				or state == mapConfig.STATES.WRITING_PLAYABLE_AREA
			-- The first attempt can fail after the ordinary timeout. Keep polling
			-- while generation is pending so its eventual retry remains covered.
			if preparing or (type(attempt) == "number" and attempt > 1) then
				recoveryDeadline =
					math.max(recoveryDeadline or 0, startedAt + mapConfig.RECOVERY.LOADING_TIMEOUT_SECONDS)
			end
			local deadline = recoveryDeadline or (startedAt + CONFIG.READINESS_TIMEOUT_SECONDS)
			if os.clock() >= deadline then
				break
			end
			local playerScripts = localPlayer:FindFirstChild("PlayerScripts")
			local clientScript = if playerScripts ~= nil then playerScripts:FindFirstChild("Client") else nil
			local lifecycleReady = clientScript ~= nil
				and clientScript:GetAttribute(CONFIG.CLIENT_LIFECYCLE_READY_ATTRIBUTE) == true
			local runState = Workspace:GetAttribute("RunState")
			local runReady = runState == "Won" or runState == "Lost"
			if runState == "Active" then
				local participantState = localPlayer:GetAttribute("RunParticipant")
				local aliveState = localPlayer:GetAttribute("IsAlive")
				if type(participantState) == "boolean" and type(aliveState) == "boolean" then
					-- Excluded late arrivals still need the client return flow to become visible.
					runReady = participantState == false or aliveState == false or localPlayer.Character ~= nil
				end
			end

			if game:IsLoaded() and lifecycleReady and runReady then
				-- The run intro starts the moment this screen leaves: hold while the server is still
				-- getting it ready, for at most INTRO_HOLD_SECONDS. The hold extends the deadlines
				-- so neither timeout cuts it short.
				local introPending = LoadingTimeline.IsIntroPending(GameConfig.RUN_INTRO, GameConfig.RUN_OPENING, {
					runState = runState,
					participant = localPlayer:GetAttribute("RunParticipant"),
					rejoining = localPlayer:GetAttribute("RejoiningRun"),
					alive = localPlayer:GetAttribute("IsAlive"),
					phase = Workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
					introState = Workspace:GetAttribute(GameConfig.RUN_INTRO.ATTRIBUTES.STATE),
				})
				if introPending and introHoldUntil == nil then
					introHoldUntil = os.clock() + CONFIG.INTRO_HOLD_SECONDS
					local exitSeconds = CONFIG.READY_FILL_SECONDS
						+ CONFIG.MOTION.DETAIL_OUT.DURATION
						+ CONFIG.MOTION.EXIT.LINGER
						+ CONFIG.MOTION.EXIT.DURATION
					recoveryDeadline = math.max(
						recoveryDeadline or (startedAt + CONFIG.READINESS_TIMEOUT_SECONDS),
						(introHoldUntil :: number) + exitSeconds
					)
				end
				local capped = introPending and os.clock() >= (introHoldUntil :: number)
				if capped then
					warn(
						`[LoadingScreen] The run intro wasn't ready after {CONFIG.INTRO_HOLD_SECONDS} s; leaving anyway`
					)
				end
				if not introPending or capped then
					ready = true
					render()
					return
				end
			end

			task.wait(CONFIG.READINESS_POLL_SECONDS)
		end

		if finished then
			return
		end
		local gameMap = Workspace:FindFirstChild("GameMap")
		local attributes = mapConfig.ATTRIBUTES
		local function diagnostic(attribute: string): string
			return tostring(if gameMap ~= nil then gameMap:GetAttribute(attribute) else nil)
		end
		warn(
			`[LoadingScreen] Client readiness timed out; dismissing the loading screen. World state={diagnostic(
				attributes.STATE
			)} seed={diagnostic(attributes.SEED)} attempt={diagnostic(attributes.ATTEMPT)} lastFailureStage={diagnostic(
				attributes.LAST_FAILURE_STAGE
			)}`
		)
		forceDismiss = true
		render()
	end)
end

local failure: string? = nil
local ok = xpcall(initializeReactScreen, function(message)
	failure = debug.traceback(tostring(message), 2)
	return message
end)
if not ok then
	warn(`[LoadingScreen] React initialization failed:\n{failure or "unknown error"}`)
	bootstrapAborted = true
	releaseRuntime()
	if game:IsLoaded() then
		finishAndDestroy()
	else
		task.spawn(function()
			game.Loaded:Wait()
			finishAndDestroy()
		end)
	end
end
