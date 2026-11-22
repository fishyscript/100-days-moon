--!strict

-- The dev panel in the lobby (docs/specs/dev-panel.md): only the Camera tab (hide UI, free camera,
-- marks and moves, depth of field), for a player the server marked DevPanelAllowed. It changes only
-- this player's screen and sends nothing. F8 opens it, F7 hides all UI, F6 toggles the free camera.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local DevCameraTab = require(ReplicatedStorage.Shared.UI.DevPanel.DevCameraTab)
local DevFreecam = require(ReplicatedStorage.Shared.UI.DevPanel.DevFreecam)
local DevPanelView = require(ReplicatedStorage.Shared.UI.DevPanel.DevPanelView)

local DevPanelController = {
	Priority = 140,
}

local ATTRIBUTES = DevPanelConfig.ATTRIBUTES
local KEYS = DevPanelConfig.KEYS

local localPlayer = Players.LocalPlayer
local started = false

type Panel = {
	destroy: () -> (),
}

-- The lobby has no camera owner system; the class menu is the only other script camera, and it
-- uses Scriptable, so a Scriptable camera means it is busy.
local function freecamHost(): DevFreecam.Host
	local saved: { cameraType: Enum.CameraType, subject: Instance?, fieldOfView: number }? = nil
	return {
		acquire = function(_onPreempted: () -> ()): boolean
			local camera = Workspace.CurrentCamera
			if camera == nil or camera.CameraType == Enum.CameraType.Scriptable then
				return false
			end
			saved = {
				cameraType = camera.CameraType,
				subject = camera.CameraSubject,
				fieldOfView = camera.FieldOfView,
			}
			camera.CameraType = Enum.CameraType.Scriptable
			return true
		end,
		set = function(cframe: CFrame, fieldOfView: number)
			local camera = Workspace.CurrentCamera
			if camera ~= nil and saved ~= nil then
				camera.CFrame = cframe
				camera.FieldOfView = fieldOfView
			end
		end,
		release = function()
			local camera = Workspace.CurrentCamera
			local state = saved
			saved = nil
			if camera ~= nil and state ~= nil then
				camera.FieldOfView = state.fieldOfView
				if state.subject == nil or state.subject.Parent ~= nil then
					camera.CameraSubject = state.subject
				end
				camera.CameraType = state.cameraType
			end
		end,
		isFree = function(): boolean
			local camera = Workspace.CurrentCamera
			return camera ~= nil and camera.CameraType ~= Enum.CameraType.Scriptable
		end,
	}
end

local function buildPanel(): Panel
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local view = DevPanelView.new(playerGui, "DEV PANEL (LOBBY)")
	local cameraTab = DevCameraTab.Build(view, {
		freecamHost = freecamHost(),
		thirdPerson = nil,
		timeOfDay = false,
		externalHideActive = nil,
	})
	view.setStatus("Run, Aliens and Player tools are in the run itself.")
	local connection = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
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
	return {
		destroy = function()
			connection:Disconnect()
			cameraTab.destroy()
			view.destroy()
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
