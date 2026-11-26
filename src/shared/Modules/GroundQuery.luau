--!strict

-- One answer to "is this the ground?" for server and client (docs/specs/flat-ground.md).
-- The ground is Workspace.Terrain (Terrain mode) or any part inside Workspace.GameMap.Ground
-- (the flat plates, backstop, edge ring and cave shells FlatGroundWriter builds). Use it where
-- code used to compare against Workspace.Terrain or include only Terrain in a ray, and to keep
-- box (spawn and drop) checks from treating the ground plates as obstacles.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local GroundQuery = {}

local GROUND_FOLDER_NAME = GameConfig.MAP_GENERATION.FLAT_GROUND.FOLDER_NAME
local GAME_MAP_NAME = GameConfig.RAIDS.GAME_MAP_NAME

-- Pure core, for tests: instance is the ground if it is terrain or inside groundFolder.
function GroundQuery.IsGroundIn(instance: Instance?, terrain: Instance?, groundFolder: Instance?): boolean
	if instance == nil then
		return false
	end
	if terrain ~= nil and instance == terrain then
		return true
	end
	return groundFolder ~= nil and instance:IsDescendantOf(groundFolder)
end

function GroundQuery.GetGroundFolder(): Instance?
	local gameMap = Workspace:FindFirstChild(GAME_MAP_NAME)
	return if gameMap ~= nil then gameMap:FindFirstChild(GROUND_FOLDER_NAME) else nil
end

function GroundQuery.IsGround(instance: Instance?): boolean
	return GroundQuery.IsGroundIn(instance, Workspace.Terrain, GroundQuery.GetGroundFolder())
end

-- Terrain plus the ground folder when it exists (a new table each call).
function GroundQuery.GroundInstances(): { Instance }
	local instances: { Instance } = { Workspace.Terrain }
	local folder = GroundQuery.GetGroundFolder()
	if folder ~= nil then
		table.insert(instances, folder)
	end
	return instances
end

-- Points an Include-style RaycastParams at the ground. Call again before use if the ground
-- folder may have appeared since (it is built during map generation and streams to clients).
function GroundQuery.RefreshGroundRaycastParams(params: RaycastParams): RaycastParams
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = GroundQuery.GroundInstances()
	return params
end

-- For params kept between calls: re-points them only when the ground folder has changed since
-- the last call (cheap enough for a poll loop; no table is built when nothing changed).
local folderByParams: { [RaycastParams]: Instance | false } = setmetatable({}, { __mode = "k" }) :: any

function GroundQuery.SyncGroundRaycastParams(params: RaycastParams): RaycastParams
	local folder: Instance | false = GroundQuery.GetGroundFolder() or false
	if folderByParams[params] ~= folder then
		folderByParams[params] = folder
		GroundQuery.RefreshGroundRaycastParams(params)
	end
	return params
end

-- A fresh Include-style RaycastParams that hits only the ground.
function GroundQuery.GroundRaycastParams(): RaycastParams
	return GroundQuery.RefreshGroundRaycastParams(RaycastParams.new())
end

-- Adds the ground folder to an exclusion list (for GetPartBoundsInBox spawn and drop checks,
-- which never reported Terrain but would report ground plates). Returns the same list.
function GroundQuery.AppendGroundExclusion(exclusions: { Instance }): { Instance }
	local folder = GroundQuery.GetGroundFolder()
	if folder ~= nil and table.find(exclusions, folder) == nil then
		table.insert(exclusions, folder)
	end
	return exclusions
end

-- Exclude-style rays that skipped Terrain to reach a part above it (a site's floor collider)
-- must skip the ground plates too. Returns the same list.
function GroundQuery.AppendGroundInstances(exclusions: { Instance }): { Instance }
	for _, instance in GroundQuery.GroundInstances() do
		if table.find(exclusions, instance) == nil then
			table.insert(exclusions, instance)
		end
	end
	return exclusions
end

return table.freeze(GroundQuery)
