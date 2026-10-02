--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.MeleeHitRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, message: string)
		checks += 1
		assert(condition, message)
	end
	local root = Vector3.new(0, 0, 0)
	local forward = Vector3.new(0, 0, -1)
	local function rejection(surface: Vector3, reach: number?, cone: number?): string
		return Rules.GetGeometryRejection(root, forward, surface, reach or 8, cone or 140)
	end
	expect(rejection(Vector3.new(0, 0, -8)) == "None", "knife reaches its nominal surface boundary")
	expect(rejection(Vector3.new(0, 0, -8.01)) == "TooFar", "client must not advertise extra reach")
	expect(
		rejection(Vector3.new(0, 0, -8.75), 9) == "None",
		"bounded server movement allowance accepts near-edge drift"
	)
	expect(rejection(Vector3.new(0, 0, -9.01), 9) == "TooFar", "movement allowance cannot admit distant strikes")
	expect(rejection(Vector3.new(0, 0, 3)) == "OutsideCone", "camera aim behind the body cannot claim readiness")
	expect(rejection(Vector3.new(4, 0, -4)) == "None", "forward diagonal is inside the swing cone")
	expect(rejection(Vector3.new(4, 0, 0)) == "OutsideCone", "sideways enemy is outside the knife cone")
	local nearEdge = Vector3.new(4 * math.sin(math.rad(72)), 0, -4 * math.cos(math.rad(72)))
	expect(rejection(nearEdge) == "OutsideCone", "client keeps nominal facing requirements")
	expect(rejection(nearEdge, 9, 145) == "None", "server allows only the configured small facing difference")
	expect(rejection(Vector3.new(0, 0, 3), 9, 145) == "OutsideCone", "facing allowance cannot hit behind the player")
	expect(rejection(Vector3.new(0, 9, 0)) == "TooFar", "vertical separation still consumes reach")
	expect(rejection(root) == "None", "overlapping surface has no undefined facing direction")
	expect(rejection(Vector3.new(0 / 0, 0, -1)) == "InvalidTarget", "NaN positions are rejected")
	expect(rejection(Vector3.new(0, math.huge, -1)) == "InvalidTarget", "infinite positions are rejected")
	return { casesTested = checks }
end

return Tests
