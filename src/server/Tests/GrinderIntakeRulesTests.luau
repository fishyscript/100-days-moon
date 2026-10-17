--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Intake = require(ReplicatedStorage.Shared.Modules.GrinderIntakeRules)
local Placement = require(script.Parent.Parent.Modules.WorldItemPlacementRules)
local Tests = {}
function Tests.Run()
	local checks = 0
	local function expect(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local size = Vector3.new(5.445435, 2.244, 2.70174)
	local cf = CFrame.new(0, 6.622, 0)
	local front = -size.Z / 2
	for _, distance in { 1, 3, 6 } do
		local origin = Vector3.new(0, 6.622, front - distance)
		local intersection = if Intake.IntersectFrontSegment
			then Intake.IntersectFrontSegment(origin, origin + Vector3.new(0, 0, 8), cf, size)
			else nil
		expect(intersection ~= nil, `front drop at {distance} studs misses intake`)
		if intersection then
			expect(math.abs(intersection.Z - front) < 1e-5, "first crossing is not front face")
		end
	end
	expect(
		Intake.IntersectFrontSegment(Vector3.new(5, 6.622, 0), Vector3.new(0, 6.622, 0), cf, size) == nil,
		"side cursor targets intake"
	)
	expect(
		Intake.IntersectFrontSegment(Vector3.new(0, 6.622, 5), Vector3.new(0, 6.622, 0), cf, size) == nil,
		"rear cursor targets intake"
	)
	expect(
		Intake.IntersectFrontSegment(Vector3.new(0, 6.622, front - 9), Vector3.new(0, 6.622, front - 1), cf, size)
			== nil,
		"drop exceeds eight-stud reach"
	)
	expect(
		Intake.IntersectFrontSegment(Vector3.new(0, 2, front - 1), Vector3.new(0, 2, 2), cf, size) == nil,
		"below-floor segment targets intake"
	)
	local origin = Vector3.new(0, 4, 0)
	local destination = origin + Vector3.new(0, 0, 8)
	local itemSize = Vector3.new(2, 2, 2)
	local function support(point: Vector3): Vector3?
		return point
	end
	local function free(_point: Vector3): boolean
		return false
	end
	local function blocked(_origin: Vector3, _size: Vector3, _direction: Vector3): number?
		return 3
	end
	local point = Placement.ResolveReachableSegment(origin, destination, itemSize, 0.1, 0.5, blocked, free, support)
	expect(point ~= nil and (point - origin).Magnitude < 3, "obstruction before intake not clamped")
	local function initialOverlap(point: Vector3): boolean
		return (point - origin).Magnitude < 0.1
	end
	expect(
		Placement.ResolveReachableSegment(origin, destination, itemSize, 0.1, 0.5, blocked, initialOverlap, support)
			== nil,
		"overlapping sweep origin permits tunneling"
	)
	local seenSize: Vector3? = nil
	local function captureSweep(_origin: Vector3, sizeArg: Vector3, _direction: Vector3): number?
		seenSize = sizeArg
		return nil
	end
	point = Placement.ResolveReachableSegment(origin, destination, itemSize, 0.1, 0.5, captureSweep, free, support)
	expect(
		point ~= nil and math.abs((point - origin).Magnitude - 8) < 1e-5,
		"unblocked drop loses existing eight-stud reach"
	)
	expect(seenSize ~= nil and seenSize.X == 2 and seenSize.Y == 2, "sweep does not use item clearance")
	local function occupiedDestination(point: Vector3): boolean
		return point.Z > 6
	end
	point = Placement.ResolveReachableSegment(
		origin,
		destination,
		itemSize,
		0.1,
		0.5,
		captureSweep,
		occupiedDestination,
		support
	)
	expect(point ~= nil and point.Z <= 6, "occupied destination was accepted")
	local surface = Placement.ResolveSurfacePosition(Vector3.zero, Vector3.new(0, 1, 0), CFrame.new(), itemSize, 0.1)
	expect(surface ~= nil and math.abs(surface.Y - 1.1) < 1e-5, "item floor clearance lost")
	print(`PASS {checks} grinder geometry and clearance assertions`)
	local rotated = CFrame.new()
	local diagonal = math.sqrt(0.5)
	-- The CLI frame double exposes axes directly; Studio uses the equivalent rotated frame.
	if type(rotated) == "table" then
		local mutable = rotated :: any
		mutable.RightVector = Vector3.new(diagonal, 0, -diagonal)
		mutable.LookVector = Vector3.new(-diagonal, 0, -diagonal)
	else
		rotated = CFrame.Angles(0, math.pi * 0.25, 0)
	end
	local envelope = if Placement.ResolveWorldAlignedSize
		then Placement.ResolveWorldAlignedSize(rotated, itemSize)
		else nil
	expect(
		envelope ~= nil and math.abs(envelope.X - math.sqrt(8)) < 1e-5 and math.abs(envelope.Z - math.sqrt(8)) < 1e-5,
		"rotated collider corners escape the drop clearance envelope"
	)
	expect(envelope ~= nil and math.abs(envelope.Y - 2) < 1e-5, "rotated envelope changed vertical support height")
	local unrotated = Placement.ResolveWorldAlignedSize(CFrame.new(), Vector3.new(2.5, 1.2, 1.2))
	expect(
		unrotated ~= nil and unrotated.X == 2.5 and unrotated.Y == 1.2 and unrotated.Z == 1.2,
		"startup fuel clearance inflated incorrectly"
	)
	print("PASS 3 rotated authored collider envelope assertions")
	return { casesTested = checks }
end
return table.freeze(Tests)
