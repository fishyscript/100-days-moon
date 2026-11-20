--!strict

-- An Alien Nest reinforcement's landing, outside raids (docs/specs/exploration-phase-2.md, "Drop
-- effect outside raids"). Its own Workspace attributes, on RaidArrival.publishDrop's pattern: the
-- payload first, then a bumped revision the clients listen for. RaidPresentationController plays the
-- RaidLanding effect and its sound at the spot at any raid state, with no camera kick, and the
-- lighting sweep only for a player close by. NestSystem publishes; the alien itself appears at
-- `dropAt`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidLandingRules = require(ReplicatedStorage.Shared.Modules.RaidLandingRules)

local ARRIVAL = GameConfig.NEST.ARRIVAL

local NestArrival = {}

local revision = 0

-- A landing at `position` (the ground at a drop socket) at server time `dropAt`, the effect facing
-- from there toward `toward` (the Nest's core).
function NestArrival.Publish(position: Vector3, dropAt: number, toward: Vector3): ()
	local facing = RaidLandingRules.GetFacing(position, toward)
	if not RaidLandingRules.IsValidFacing(facing) then
		-- Directly over the core (never for the authored sockets): any flat facing will do.
		facing = Vector3.new(0, 0, -1)
	end
	Workspace:SetAttribute(ARRIVAL.POSITION_ATTRIBUTE, position)
	Workspace:SetAttribute(ARRIVAL.AT_ATTRIBUTE, dropAt)
	Workspace:SetAttribute(ARRIVAL.FACING_ATTRIBUTE, facing)
	revision += 1
	Workspace:SetAttribute(ARRIVAL.REVISION_ATTRIBUTE, revision)
end

-- No landing pending (a new run): a client that reads the attributes late plays nothing.
function NestArrival.Clear(): ()
	Workspace:SetAttribute(ARRIVAL.POSITION_ATTRIBUTE, Vector3.zero)
	Workspace:SetAttribute(ARRIVAL.AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(ARRIVAL.FACING_ATTRIBUTE, Vector3.zero)
	revision += 1
	Workspace:SetAttribute(ARRIVAL.REVISION_ATTRIBUTE, revision)
end

return table.freeze(NestArrival)
