--!strict

-- Walls a queue zone off for the local player while the server's same-zone cooldown blocks them
-- from it (human, 2026-11-21: "instead of kicking the player out, just make it so that they can't
-- walk into that queue zone to create a party for a second"). The server publishes the block as two
-- player attributes (the zone's index and the server time it ends; PartyQueueSystem.blockSameZone)
-- and stays the authority: it refuses the zone until then either way. The wall is a client-only part,
-- so it stops this player's own character (whose physics the client owns) and nobody else.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local CONFIG = GameConfig.LOBBY_QUEUE
local LOCAL_PLAYER = Players.LocalPlayer

local QueueZoneBlockController = { Priority = 100 }

local wall: BasePart? = nil
local revision = 0

local function removeWall()
	if wall ~= nil then
		wall:Destroy()
		wall = nil
	end
end

local function findZonePart(zoneIndex: number): BasePart?
	local map = Workspace:FindFirstChild(CONFIG.MAP_NAME)
	local zones = if map ~= nil then map:FindFirstChild(CONFIG.ZONES_FOLDER_NAME) else nil
	local container = if zones ~= nil then zones:FindFirstChild(`{CONFIG.ZONE_NAME_PREFIX}{zoneIndex}`) else nil
	if container == nil then
		return nil
	end
	if container:IsA("BasePart") then
		return container
	end
	local part = container:FindFirstChild(CONFIG.ZONE_PART_NAME)
	return if part ~= nil and part:IsA("BasePart") then part else nil
end

-- Whether a point lies inside a box given by its CFrame and size.
local function isInside(boxFrame: CFrame, size: Vector3, point: Vector3): boolean
	local localPoint = boxFrame:PointToObjectSpace(point)
	return math.abs(localPoint.X) <= size.X / 2
		and math.abs(localPoint.Y) <= size.Y / 2
		and math.abs(localPoint.Z) <= size.Z / 2
end

local function refresh()
	revision += 1
	local token = revision
	removeWall()
	local zoneIndex = LOCAL_PLAYER:GetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME)
	local blockedUntil = LOCAL_PLAYER:GetAttribute(CONFIG.BLOCKED_UNTIL_ATTRIBUTE_NAME)
	if type(zoneIndex) ~= "number" or type(blockedUntil) ~= "number" or blockedUntil ~= blockedUntil then
		return
	end
	local remaining = blockedUntil - Workspace:GetServerTimeNow()
	if remaining <= 0 then
		return
	end
	local zonePart = findZonePart(zoneIndex)
	if zonePart == nil then
		return
	end
	local padding = CONFIG.BLOCK_WALL_PADDING_STUDS
	local size = Vector3.new(
		zonePart.Size.X + padding * 2,
		math.max(zonePart.Size.Y, CONFIG.BLOCK_WALL_MIN_HEIGHT_STUDS),
		zonePart.Size.Z + padding * 2
	)
	-- A wall that appeared around the player would shove them out sideways. The server moves them out
	-- first, but that move can replicate after the block, so check again until they're outside; the
	-- server's expiry check handles anyone still inside when the block ends.
	local character = LOCAL_PLAYER.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") and isInside(zonePart.CFrame, size, root.Position) then
		task.delay(CONFIG.BLOCK_WALL_RETRY_SECONDS, function()
			if token == revision then
				refresh()
			end
		end)
		return
	end
	local part = Instance.new("Part")
	part.Name = CONFIG.BLOCK_WALL_NAME
	part.Anchored = true
	part.CanCollide = true
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = zonePart.CFrame
	part.Parent = Workspace
	wall = part
	task.delay(remaining, function()
		if token == revision then
			removeWall()
		end
	end)
end

function QueueZoneBlockController.Init()
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME):Connect(refresh)
	LOCAL_PLAYER:GetAttributeChangedSignal(CONFIG.BLOCKED_UNTIL_ATTRIBUTE_NAME):Connect(refresh)
	refresh()
end

return QueueZoneBlockController
