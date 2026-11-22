--!strict

-- The dev panel in the game place (docs/specs/dev-panel.md), for a player the server marked
-- DevPanelAllowed (any player in Studio). F8 opens it, F7 hides all UI, F6 toggles the free
-- camera; touch screens get a DEV button. The Camera tab is local; the Run, Aliens and Player tabs
-- send DevPanelNetwork commands, which the server checks again and which make the run a dev run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POICatalog = require(ReplicatedStorage.Shared.Config.POICatalog)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local DevPanelRules = require(ReplicatedStorage.Shared.Modules.DevPanelRules)
local DevCameraTab = require(ReplicatedStorage.Shared.UI.DevPanel.DevCameraTab)
local DevFreecam = require(ReplicatedStorage.Shared.UI.DevPanel.DevFreecam)
local DevPanelView = require(ReplicatedStorage.Shared.UI.DevPanel.DevPanelView)
local VisibilityLease = require(script.Parent.Parent.Modules.CinematicVisibilityLease)
local CameraModeController = require(script.Parent.CameraModeController)

local DevPanelController = {
	-- After CameraModeController (65), whose camera tokens the free camera and third person use.
	Priority = 140,
}

local Action = DevPanelRules.Action
local ResultCode = DevPanelRules.ResultCode
local ATTRIBUTES = DevPanelConfig.ATTRIBUTES
local KEYS = DevPanelConfig.KEYS
local ALIENS = DevPanelConfig.ALIENS
local PLAYER = DevPanelConfig.PLAYER
local RUN = DevPanelConfig.RUN
local MOVES = DevPanelConfig.MOVES
local FREECAM_OWNER = "DevPanelFreecam"
local THIRD_PERSON_OWNER = "DevPanelThirdPerson"

local localPlayer = Players.LocalPlayer
local started = false

type Panel = {
	destroy: () -> (),
}

local RESULT_TEXT: { [number]: string } = {
	[ResultCode.Done] = "Done",
	[ResultCode.Running] = "Working",
	[ResultCode.Refused] = "Refused",
	[ResultCode.Invalid] = "Invalid",
	[ResultCode.RateLimited] = "Too fast",
	[ResultCode.NotAllowed] = "Not allowed",
	[ResultCode.CrewNotAllowed] = "Refused: not everyone here is on the dev list",
	[ResultCode.Busy] = "Busy: another command is still running",
	[ResultCode.Failed] = "Failed",
}

-- "CrashedCargoLander" -> "Crashed Cargo Lander".
local function spaced(id: string): string
	return (string.gsub(id, "(%l)(%u)", "%1 %2"))
end

local function aimPoint(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if localPlayer.Character then { localPlayer.Character } else {}
	local origin = camera.CFrame.Position
	local hit = Workspace:Raycast(origin, camera.CFrame.LookVector * MOVES.AIM_RAY_DISTANCE, params)
	return if hit then hit.Position else nil
end

local function freecamHost(): DevFreecam.Host
	local token: number? = nil
	return {
		acquire = function(onPreempted: () -> ()): boolean
			token = CameraModeController.AcquireYieldableCinematicCamera(FREECAM_OWNER, function()
				token = nil
				onPreempted()
			end)
			return token ~= nil
		end,
		set = function(cframe: CFrame, fieldOfView: number)
			local current = token
			if current ~= nil then
				CameraModeController.SetCinematicCamera(current, cframe, fieldOfView)
			end
		end,
		release = function()
			local current = token
			token = nil
			if current ~= nil then
				CameraModeController.ReleaseCinematicCamera(current, true)
			end
		end,
		isFree = CameraModeController.IsCameraFree,
	}
end

local function thirdPersonHost(): DevCameraTab.ThirdPersonHost
	local token: number? = nil
	local function applyZoom(zoom: number)
		localPlayer.CameraMaxZoomDistance = zoom
		localPlayer.CameraMinZoomDistance = zoom
	end
	return {
		acquire = function(zoom: number, onPreempted: () -> ()): boolean
			token = CameraModeController.AcquireYieldableExternalCamera(THIRD_PERSON_OWNER, function()
				token = nil
				onPreempted()
			end)
			if token == nil then
				return false
			end
			local camera = Workspace.CurrentCamera
			local character = localPlayer.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			localPlayer.CameraMode = Enum.CameraMode.Classic
			if camera ~= nil then
				camera.CameraType = Enum.CameraType.Custom
				if humanoid ~= nil then
					camera.CameraSubject = humanoid
				end
			end
			applyZoom(zoom)
			-- Leaving LockFirstPerson resets the zoom range once on the next frame; set it again.
			local held = token
			task.spawn(function()
				RunService.RenderStepped:Wait()
				if token == held then
					applyZoom(zoom)
				end
			end)
			return true
		end,
		setZoom = function(zoom: number)
			if token ~= nil then
				applyZoom(zoom)
			end
		end,
		release = function()
			local current = token
			token = nil
			if current ~= nil then
				-- The controller puts its own first-person settings back.
				CameraModeController.ReleaseExternalCamera(current)
			end
		end,
	}
end

local function buildPanel(): Panel
	-- Required only here: the namespace is waited on, and only allowed players need it.
	local DevPanelNetwork = require(ReplicatedStorage.Shared.Modules.DevPanelNetwork)
	local Packets = DevPanelNetwork.Packets
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local view = DevPanelView.new(playerGui, "DEV PANEL")
	view.onOpenChanged(CameraModeController.SetDevPanelOpen)
	local connections: { RBXScriptConnection } = {}
	local cameraTab = DevCameraTab.Build(view, {
		freecamHost = freecamHost(),
		thirdPerson = thirdPersonHost(),
		timeOfDay = true,
		externalHideActive = VisibilityLease.IsActive,
	})

	local nextRequestId = 0
	local labels: { [number]: string } = {}
	-- Puts the toggles back to the server's state; assigned once the toggles exist.
	local resync: () -> () = function() end
	local function send(action: number, label: string, fields: { [string]: any }?)
		nextRequestId += 1
		local values: { [string]: any } = fields or {}
		labels[nextRequestId] = label
		Packets.DevCommand.send({
			requestId = nextRequestId,
			action = action,
			number = values.number or 0,
			choice = values.choice or "",
			position = values.position or Vector3.zero,
			flag = values.flag == true,
		})
		view.setStatus(`{label}...`)
	end
	Packets.DevResult.listen(function(result: any)
		if type(result) ~= "table" then
			return
		end
		local label = labels[result.requestId] or "Command"
		local text = RESULT_TEXT[result.code] or "Result"
		local detail = if type(result.detail) == "string" and result.detail ~= "" then ` ({result.detail})` else ""
		view.setStatus(`{label}: {text}{detail}`)
		if result.code ~= ResultCode.Running then
			labels[result.requestId] = nil
		end
		if result.code ~= ResultCode.Done and result.code ~= ResultCode.Running then
			resync()
		end
	end)

	-- Run ---------------------------------------------------------------------------------
	local run = "Run"
	view.addTab(run)
	view.note(run, "Anything on the Run, Aliens or Player tabs makes this a dev run: nothing from it is saved.")
	view.section(run, "Run")
	view.button(run, "Skip intro", function()
		send(Action.SkipIntro, "Skip intro")
	end)
	view.button(run, "Skip opening", function()
		send(Action.SkipOpening, "Skip opening")
	end)
	view.button(run, "End day", function()
		send(Action.EndDay, "End day")
	end)
	local jumpDay = view.slider(
		run,
		"Jump to day",
		RUN.JUMP_DAY_MIN,
		RUN.JUMP_DAY_MAX,
		1,
		10,
		function(value: number): string
			return tostring(math.floor(value))
		end,
		function() end
	)
	view.button(run, "Jump", function()
		send(Action.JumpToDay, `Jump to day {jumpDay.get()}`, { number = jumpDay.get() })
	end)
	local holdDay = view.toggle(run, "Hold day timer", false, function(value: boolean)
		send(Action.HoldDay, if value then "Hold day" else "Release day", { flag = value })
	end)

	view.section(run, "Raids and events")
	local raidLabels: { string } = {}
	for index = 2, #GameConfig.RAIDS.SCHEDULE do
		table.insert(raidLabels, `Raid {index}`)
	end
	local raidChoice = view.choice(run, "Raid", raidLabels)
	view.button(run, "Start raid", function()
		local index = raidChoice.get() + 1
		send(Action.StartRaid, `Start raid {index}`, { number = index })
	end)
	view.button(run, "Meteor shower", function()
		send(Action.MeteorShower, "Meteor shower")
	end)

	view.section(run, "Generator")
	for _, amount in RUN.FUEL_STEPS do
		view.button(run, `Add {amount} fuel`, function()
			send(Action.AddFuel, `Add {amount} fuel`, { number = amount })
		end)
	end
	view.button(run, "Break generator (Life Support Critical)", function()
		send(Action.BreakGenerator, "Break generator")
	end)
	view.button(run, "Repair generator", function()
		send(Action.RepairGenerator, "Repair generator")
	end)

	view.section(run, "Sites")
	view.button(run, "Start nearest beacon", function()
		send(Action.StartBeacon, "Start beacon")
	end)
	view.button(run, "Complete beacon", function()
		send(Action.CompleteBeacon, "Complete beacon")
	end)
	view.button(run, "Wake the Alien Nest", function()
		send(Action.WakeNest, "Wake nest")
	end)
	view.button(run, "Open nearest cache", function()
		send(Action.OpenCache, "Open cache")
	end)
	view.button(run, "Burrower ambush (nearest ore rock)", function()
		send(Action.BurrowerAmbush, "Burrower ambush")
	end)

	-- Aliens --------------------------------------------------------------------------------
	local aliens = "Aliens"
	view.addTab(aliens)
	local alienLabels: { string } = {}
	for _, entry in ALIENS.TYPES do
		table.insert(alienLabels, entry.label)
	end
	local alienChoice = view.choice(aliens, "Alien", alienLabels)
	local alienCount = view.slider(aliens, "How many", 1, ALIENS.MAX_PER_SPAWN, 1, 1, function(value: number): string
		return tostring(math.floor(value))
	end, function() end)
	local frozen = view.toggle(aliens, "Spawn frozen (posed, no AI)", false, function() end)
	view.button(aliens, "Spawn where I'm looking", function()
		local target = aimPoint()
		if target == nil then
			view.setStatus("Aim at the ground first.")
			return
		end
		local entry = ALIENS.TYPES[alienChoice.get()]
		send(Action.SpawnAliens, `Spawn {entry.label}`, {
			choice = entry.id,
			number = alienCount.get(),
			position = target,
			flag = frozen.get(),
		})
	end)
	view.section(aliens, "All aliens")
	view.button(aliens, "Freeze all", function()
		send(Action.FreezeAliens, "Freeze all")
	end)
	view.button(aliens, "Unfreeze all", function()
		send(Action.UnfreezeAliens, "Unfreeze all")
	end)
	view.button(aliens, "Clear all aliens", function()
		send(Action.ClearAliens, "Clear aliens")
	end)

	-- Player --------------------------------------------------------------------------------
	local playerTab = "Player"
	view.addTab(playerTab)
	local godMode = view.toggle(playerTab, "God mode", false, function(value: boolean)
		send(Action.GodMode, if value then "God mode on" else "God mode off", { flag = value })
	end)
	view.button(playerTab, "Heal and refill", function()
		send(Action.Heal, "Heal")
	end)
	view.section(playerTab, "Teleport")
	view.button(playerTab, "To camp", function()
		send(Action.TeleportCamp, "Teleport to camp")
	end)
	local siteIds: { string } = {}
	local siteLabels: { string } = {}
	for _, poiId in POICatalog.ORDER do
		local definition: any = (POICatalog.DEFINITIONS :: any)[poiId]
		if definition ~= nil and definition.enabled ~= false and (definition.maxCount or 1) > 0 then
			table.insert(siteIds, poiId)
			table.insert(siteLabels, spaced(poiId))
		end
	end
	local siteChoice = view.choice(playerTab, "Site", siteLabels)
	view.button(playerTab, "Go to site", function()
		local poiId = siteIds[siteChoice.get()]
		if poiId ~= nil then
			send(Action.TeleportSite, `Go to {spaced(poiId)}`, { choice = poiId })
		end
	end)
	view.button(playerTab, "Move me to the camera", function()
		local camera = Workspace.CurrentCamera
		local target = if DevFreecam.IsActive() and camera then camera.CFrame.Position else aimPoint()
		if target == nil then
			view.setStatus("Fly the free camera somewhere, or aim at the ground.")
			return
		end
		send(Action.TeleportTo, "Move me", { position = target })
	end)
	view.section(playerTab, "Items")
	local itemLabels: { string } = {}
	for _, entry in PLAYER.ITEMS do
		table.insert(itemLabels, entry.label)
	end
	local itemChoice = view.choice(playerTab, "Item", itemLabels)
	view.button(playerTab, "Drop it at my feet", function()
		local entry = PLAYER.ITEMS[itemChoice.get()]
		send(Action.GiveItem, `Give {entry.label}`, { choice = entry.id })
	end)
	local materials = CraftingCatalog.GetOrderedMaterials()
	local materialLabels: { string } = {}
	for _, material in materials do
		table.insert(materialLabels, material.displayName)
	end
	local materialChoice = view.choice(playerTab, "Material", materialLabels)
	for _, amount in PLAYER.MATERIAL_STEPS do
		view.button(playerTab, `Add {amount}`, function()
			local material = materials[materialChoice.get()]
			if material ~= nil then
				send(Action.AddMaterial, `Add {amount} {material.displayName}`, {
					choice = material.id,
					number = amount,
				})
			end
		end)
	end

	view.selectTab("Camera")

	-- Server state shown on the panel.
	local function syncState()
		view.setBadge(Workspace:GetAttribute(ATTRIBUTES.DEV_RUN) == true)
		holdDay.set(Workspace:GetAttribute(ATTRIBUTES.DAY_HELD) == true)
		godMode.set(localPlayer:GetAttribute(ATTRIBUTES.GOD_MODE) == true)
	end
	table.insert(connections, Workspace:GetAttributeChangedSignal(ATTRIBUTES.DEV_RUN):Connect(syncState))
	table.insert(connections, Workspace:GetAttributeChangedSignal(ATTRIBUTES.DAY_HELD):Connect(syncState))
	table.insert(connections, localPlayer:GetAttributeChangedSignal(ATTRIBUTES.GOD_MODE):Connect(syncState))
	resync = syncState
	syncState()

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed and UserInputService:GetFocusedTextBox() ~= nil then
				return
			end
			if input.KeyCode == KEYS.TOGGLE_PANEL then
				view.toggleOpen()
			elseif input.KeyCode == KEYS.TOGGLE_UI then
				cameraTab.toggleUi()
			elseif input.KeyCode == KEYS.TOGGLE_FREECAM then
				cameraTab.toggleFreecam()
			end
		end)
	)

	return {
		destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			cameraTab.destroy()
			view.destroy()
			CameraModeController.SetDevPanelOpen(false)
		end,
	}
end

function DevPanelController.Init(): () end

function DevPanelController.Start(): ()
	if started then
		return
	end
	started = true
	local panel: Panel? = nil
	local function refresh()
		local allowed = localPlayer:GetAttribute(ATTRIBUTES.ALLOWED) == true
		if allowed and panel == nil then
			local ok, result = pcall(buildPanel)
			if ok then
				panel = result
			else
				warn(`[DevPanelController] Could not build the dev panel: {result}`)
				-- Don't leave a half-built screen behind.
				local partial = localPlayer.PlayerGui:FindFirstChild("DevPanel")
				if partial ~= nil then
					partial:Destroy()
				end
			end
		elseif not allowed and panel ~= nil then
			(panel :: Panel).destroy()
			panel = nil
		end
	end
	localPlayer:GetAttributeChangedSignal(ATTRIBUTES.ALLOWED):Connect(refresh)
	refresh()
end

return DevPanelController
