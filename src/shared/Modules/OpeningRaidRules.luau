--!strict

local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local OpeningRaidRules = {}
local COMBAT = GameConfig.RAIDS.FIRST_CONTACT.COMBAT

function OpeningRaidRules.GetMaxHealth(normalMaxHealth: number, openingRaid: boolean?): number
	return if openingRaid == true then math.min(normalMaxHealth, COMBAT.MAX_HEALTH) else normalMaxHealth
end

function OpeningRaidRules.GetSpawnCenterDistance(normalDistance: number, openingRaid: boolean?): number
	return if openingRaid == true then COMBAT.SPAWN_CENTER_DISTANCE_STUDS else normalDistance
end

function OpeningRaidRules.GetSpawnOffset(random: Random, openingRaid: boolean?): Vector3
	local minimumRadiusSquared = if openingRaid then 0 else GameConfig.RAIDS.SPAWN_OFFSET_MIN_RADIUS_STUDS ^ 2
	local maximumRadiusSquared = if openingRaid
		then COMBAT.SPAWN_OFFSET_MAX_RADIUS_STUDS ^ 2
		else GameConfig.RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS ^ 2
	local angle = random:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(random:NextNumber(minimumRadiusSquared, maximumRadiusSquared))
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

function OpeningRaidRules.IsPositionAllowed(position: Vector3, center: Vector3, playerPositions: { Vector3 }): boolean
	local offset = position - center
	local horizontalDistance = Vector2.new(offset.X, offset.Z).Magnitude
	if horizontalDistance < COMBAT.SPAWN_MIN_DISTANCE_STUDS or horizontalDistance > COMBAT.SPAWN_MAX_DISTANCE_STUDS then
		return false
	end
	for _, playerPosition in playerPositions do
		local playerOffset = position - playerPosition
		if Vector2.new(playerOffset.X, playerOffset.Z).Magnitude < COMBAT.MIN_PLAYER_SEPARATION_STUDS then
			return false
		end
	end
	return true
end

return table.freeze(OpeningRaidRules)
