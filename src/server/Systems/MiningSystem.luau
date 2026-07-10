--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OreSpawner = require(script.Parent.OreSpawner)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type MiningRequest = {
	target: Instance?,
}

type DamageResult = {
	applied: boolean,
	destroyed: boolean,
	oreType: string?,
	dropCount: number?,
	dropPosition: Vector3?,
}

local ORE_NODE_TAG = "OreNode"

local MiningSystem = {
	Priority = 65,
}

local lastSwingAt: { [Player]: number } = {}
local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.IgnoreWater = false

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function getRootPart(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function resolveNode(target: Instance): Model?
	local current: Instance? = target
	while current and current ~= Workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, ORE_NODE_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function getNodePosition(node: Model): Vector3?
	if not node:IsDescendantOf(Workspace) or not OreSpawner.IsNodeTarget(node) then
		return nil
	end

	local position = node:GetPivot().Position
	if not isFiniteVector3(position) then
		return nil
	end
	return position
end

local function isInSwingCone(root: BasePart, targetPosition: Vector3): boolean
	local offset = targetPosition - root.Position
	local horizontalOffset = Vector3.new(offset.X, 0, offset.Z)
	if horizontalOffset.Magnitude == 0 then
		return true
	end

	local look = root.CFrame.LookVector
	local horizontalLook = Vector3.new(look.X, 0, look.Z)
	if horizontalLook.Magnitude == 0 then
		return true
	end

	local halfAngle = math.rad(GameConfig.MINING.HIT_CONE_DEGREES / 2)
	return horizontalLook.Unit:Dot(horizontalOffset.Unit) >= math.cos(halfAngle)
end

local function hasLineOfSight(player: Player, node: Model, targetPosition: Vector3): boolean
	local character = player.Character
	if character == nil then
		return false
	end

	local root = getRootPart(player)
	if root == nil then
		return false
	end

	local head = character:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else root.Position
	lineOfSightParams.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(origin, targetPosition - origin, lineOfSightParams)
	return result ~= nil and result.Instance:IsDescendantOf(node)
end

local function validateCandidate(player: Player, root: BasePart, node: Model): number?
	local targetPosition = getNodePosition(node)
	if targetPosition == nil then
		return nil
	end

	local distance = (targetPosition - root.Position).Magnitude
	if not isFiniteNumber(distance) or distance > GameConfig.MINING.REACH then
		return nil
	end
	if not isInSwingCone(root, targetPosition) or not hasLineOfSight(player, node, targetPosition) then
		return nil
	end
	return distance
end

local function chooseTarget(player: Player, requestedTarget: Instance?): Model?
	local root = getRootPart(player)
	if root == nil then
		return nil
	end

	if requestedTarget ~= nil then
		local requestedNode = resolveNode(requestedTarget)
		if requestedNode and validateCandidate(player, root, requestedNode) ~= nil then
			return requestedNode
		end
	end

	local nearestNode: Model? = nil
	local nearestDistance = math.huge
	for _, candidate in CollectionService:GetTagged(ORE_NODE_TAG) do
		if candidate:IsA("Model") then
			local distance = validateCandidate(player, root, candidate)
			if distance and distance < nearestDistance then
				nearestNode = candidate
				nearestDistance = distance
			end
		end
	end
	return nearestNode
end

local function spawnDrops(result: DamageResult)
	local oreType = result.oreType
	local dropCount = result.dropCount
	local dropPosition = result.dropPosition
	if oreType == nil or dropCount == nil or dropPosition == nil or dropCount <= 0 then
		warn("[MiningSystem] OreSpawner returned incomplete drop data")
		return
	end

	for index = 1, dropCount do
		local angle = (index - 1) / dropCount * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.MINING.DROP_SCATTER_RADIUS
		local itemPosition = dropPosition + offset + Vector3.yAxis * GameConfig.MINING.DROP_HEIGHT
		if WorldItemSystem.SpawnItem(oreType, itemPosition) == nil then
			warn(`[MiningSystem] Could not spawn {oreType} drop {index} of {dropCount}`)
		end
	end
end

local function handleMiningRequest(player: Player, request: MiningRequest)
	if player.Parent ~= Players or not RunState.CanPlayerAct(player) then
		return
	end
	if LoadoutSystem.GetEquippedItemType(player) ~= "Pickaxe" then
		return
	end

	local now = os.clock()
	local previousSwingAt = lastSwingAt[player] or -math.huge
	if now - previousSwingAt < GameConfig.MINING.SWING_COOLDOWN_SECONDS then
		return
	end
	lastSwingAt[player] = now

	local target = chooseTarget(player, request.target)
	if target == nil then
		return
	end

	local result = OreSpawner.TryDamage(target, GameConfig.MINING.PICKAXE_DAMAGE) :: DamageResult
	if result.applied and result.destroyed then
		spawnDrops(result)
	end
end

function MiningSystem.Init()
	Network.Packets.MiningRequest.listen(function(request: MiningRequest, player: Player?)
		if player ~= nil then
			handleMiningRequest(player, request)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastSwingAt[player] = nil
	end)
end

return MiningSystem
