--!strict

-- Keeps the third-person camera inside the Lava Tube (docs/specs/exploration-phase-2.md, "Camera").
--
-- A living player is always in first person (CameraModeController locks it), so the camera sits at
-- their head. A dead run player spectates a teammate in third person (Classic, up to
-- CAMERA.THIRD_PERSON_MAX_ZOOM_DISTANCE studs back), and Roblox's occlusion stops only at parts that
-- collide and are mostly opaque: the tube's visible rock doesn't collide (POI prefab contract) and
-- its colliders are invisible, so that camera would pass through the roof and walls. While the
-- camera's subject is under a tube's Collision parts, this pulls the camera in front of the first
-- Collision part between the subject's focus and the camera, after Roblox's camera has placed it.
-- It reads only the contract's Collision folder, so the authored kit needs nothing more than
-- colliders that cover its roof and walls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LavaTubeRules = require(ReplicatedStorage.Shared.Modules.LavaTubeRules)

local CAMERA = GameConfig.LAVA_TUBE.CAMERA
local MAP = GameConfig.MAP_GENERATION
local TUBE_POI_ID = GameConfig.EXPLORATION_PHASE_2.LAVA_TUBE.POI_ID
local RENDER_STEP_NAME = "LavaTubeCameraClamp"
local ROOF_PROBE = Vector3.new(0, CAMERA.ROOF_PROBE_STUDS, 0)

local LavaTubeCameraController = {
	-- After CameraModeController (65), which owns the camera mode it reads.
	Priority = 66,
}

local localPlayer = Players.LocalPlayer
-- Every tube's Collision folder present on this client (sites stream in and out).
local collisionBySite: { [Model]: Instance? } = {}
local collisionFolders: { Instance } = {}
-- Each tube model's watch for its Collision folder.
local watching: { [Model]: RBXScriptConnection? } = {}
local tubeParams = RaycastParams.new()
tubeParams.FilterType = Enum.RaycastFilterType.Include
tubeParams.FilterDescendantsInstances = {}
local bound = false

local function refreshFilter()
	table.clear(collisionFolders)
	for _, folder in collisionBySite do
		if folder ~= nil then
			table.insert(collisionFolders, folder)
		end
	end
	tubeParams.FilterDescendantsInstances = collisionFolders
end

-- Runs every frame while the subject is inside, right after Roblox's camera update: one raycast
-- against the tube's few colliders, because the camera module re-places the camera every frame. No
-- tables are made here.
local function clampCamera()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local focus = camera.Focus.Position
	local cameraCFrame = camera.CFrame
	local offset = cameraCFrame.Position - focus
	local distance = offset.Magnitude
	if distance <= CAMERA.MINIMUM_DISTANCE_STUDS then
		return
	end
	local result = Workspace:Raycast(focus, offset, tubeParams)
	if result == nil then
		return
	end
	local allowed = LavaTubeRules.ClampCameraDistance(
		distance,
		result.Distance,
		CAMERA.PADDING_STUDS,
		CAMERA.MINIMUM_DISTANCE_STUDS
	)
	-- Along the line to the focus, so the camera keeps looking the same way.
	camera.CFrame = cameraCFrame - offset * (1 - allowed / distance)
end

local function setBound(inside: boolean)
	if inside == bound then
		return
	end
	bound = inside
	if inside then
		RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, clampCamera)
	else
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	end
end

local function getSubjectPosition(camera: Camera): Vector3?
	local subject = camera.CameraSubject
	if subject == nil then
		return nil
	elseif subject:IsA("Humanoid") then
		local root = subject.RootPart
		return if root then root.Position else nil
	elseif subject:IsA("BasePart") then
		return subject.Position
	elseif subject:IsA("Model") then
		local primary = subject.PrimaryPart
		return if primary then primary.Position else nil
	end
	return nil
end

-- Inside: a third-person camera whose subject has a tube's roof (Collision) straight above it.
local function update()
	local camera = Workspace.CurrentCamera
	local inside = false
	if
		camera ~= nil
		and #collisionFolders > 0
		and camera.CameraType == Enum.CameraType.Custom
		and localPlayer.CameraMode ~= Enum.CameraMode.LockFirstPerson
	then
		local position = getSubjectPosition(camera)
		if position ~= nil then
			inside = Workspace:Raycast(position, ROOF_PROBE, tubeParams) ~= nil
		end
	end
	setBound(inside)
end

local function addSite(child: Instance)
	if not child:IsA("Model") or child:GetAttribute("POIId") ~= TUBE_POI_ID or watching[child] ~= nil then
		return
	end
	local function bindCollision()
		local folder = child:FindFirstChild(MAP.ASSETS.COLLISION_FOLDER_NAME)
		if folder ~= nil and collisionBySite[child] ~= folder then
			collisionBySite[child] = folder
			refreshFilter()
		end
	end
	watching[child] = child.ChildAdded:Connect(bindCollision)
	bindCollision()
end

local function removeSite(child: Instance)
	if not child:IsA("Model") then
		return
	end
	local connection = watching[child]
	if connection ~= nil then
		connection:Disconnect()
		watching[child] = nil
	end
	if collisionBySite[child] ~= nil then
		collisionBySite[child] = nil
		refreshFilter()
	end
end

local function watchSites()
	local gameMap = Workspace:WaitForChild("GameMap", math.huge)
	local generated = gameMap and gameMap:WaitForChild(MAP.RUNTIME_FOLDER_NAME, math.huge)
	local folder = generated and generated:WaitForChild(MAP.POI_RUNTIME_FOLDER_NAME, math.huge)
	if folder == nil then
		return
	end
	folder.ChildAdded:Connect(addSite)
	folder.ChildRemoved:Connect(removeSite)
	for _, child in folder:GetChildren() do
		addSite(child)
	end
end

function LavaTubeCameraController.Init()
	task.spawn(watchSites)
end

function LavaTubeCameraController.Start()
	while true do
		task.wait(CAMERA.CHECK_SECONDS)
		update()
	end
end

return LavaTubeCameraController
