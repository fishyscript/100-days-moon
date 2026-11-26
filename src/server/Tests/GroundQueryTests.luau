--!strict

-- GroundQuery's pure core (docs/specs/flat-ground.md): Terrain and anything inside the flat
-- ground folder count as the ground; nothing else does. Instance doubles stand in for Roblox.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)

local Tests = {}

type Fake = { Name: string, Parent: Fake?, IsDescendantOf: (Fake, Fake) -> boolean }

local function fake(name: string, parent: Fake?): Fake
	local instance = {} :: any
	instance.Name = name
	instance.Parent = parent
	function instance.IsDescendantOf(self: Fake, ancestor: Fake): boolean
		local current = self.Parent
		while current ~= nil do
			if current == ancestor then
				return true
			end
			current = current.Parent
		end
		return false
	end
	return instance
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end

	local workspace = fake("Workspace")
	local terrain = fake("Terrain", workspace)
	local gameMap = fake("GameMap", workspace)
	local ground = fake("Ground", gameMap)
	local plates = fake("Plates", ground)
	local plate = fake("Plate_0_0", plates)
	local ring = fake("EdgeRing", ground)
	local wedge = fake("EdgeRing_1", ring)
	local cave = fake("Cave_DrillExcavation", fake("Caves", ground))
	local wall = fake("Wall_2", cave)
	local generator = fake("Generator", gameMap)
	local rock = fake("Rock", fake("Decor", fake("Generated", gameMap)))

	local isGround = GroundQuery.IsGroundIn :: any
	check(isGround(nil, terrain, ground) == false, "nil is not the ground")
	check(isGround(terrain, terrain, ground) == true, "Terrain is the ground")
	check(isGround(terrain, terrain, nil) == true, "Terrain is the ground without the flat folder")
	check(isGround(plate, terrain, ground) == true, "a plate is the ground")
	check(isGround(wedge, terrain, ground) == true, "an edge-ring wedge is the ground")
	check(isGround(wall, terrain, ground) == true, "a cave shell wall is the ground")
	check(isGround(generator, terrain, ground) == false, "the generator is not the ground")
	check(isGround(rock, terrain, ground) == false, "a rock is not the ground")
	check(isGround(plate, terrain, nil) == false, "without the flat folder only Terrain counts")
	check(isGround(ground, terrain, ground) == false, "the folder itself is not a part of the ground")

	for _, name in
		{
			"IsGround",
			"GetGroundFolder",
			"GroundInstances",
			"GroundRaycastParams",
			"RefreshGroundRaycastParams",
			"SyncGroundRaycastParams",
			"AppendGroundExclusion",
			"AppendGroundInstances",
		}
	do
		check(type((GroundQuery :: any)[name]) == "function", `GroundQuery.{name} exists`)
	end
	return { casesTested = cases }
end

return Tests
