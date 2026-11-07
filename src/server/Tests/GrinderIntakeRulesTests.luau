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
	local box, boxSize = CFrame.new(0, 0, 0), Vector3.new(4, 4, 4)
	local function entry(from: Vector3, to: Vector3): number?
		return Placement.ResolveSegmentEntry(from, to, box, boxSize)
	end
	local through = entry(Vector3.new(0, 0, -10), Vector3.new(0, 0, 10))
	expect(through ~= nil and math.abs(through - 0.4) < 1e-6, "segment entry is not the near face")
	local side = entry(Vector3.new(-10, 0, 1), Vector3.new(10, 0, 1))
	expect(side ~= nil and math.abs(side - 0.4) < 1e-6, "segment entry missed a side face")
	expect(entry(Vector3.new(0, 1, 1), Vector3.new(0, 1, 20)) == 0, "a segment starting inside does not enter at 0")
	expect(entry(Vector3.new(0, 3, -10), Vector3.new(0, 3, 10)) == nil, "a parallel segment outside the box entered it")
	expect(entry(Vector3.new(0, 0, -10), Vector3.new(0, 0, -5)) == nil, "a segment stopping short entered the box")
	expect(entry(Vector3.new(0, 0, -10), Vector3.new(0, 0, -20)) == nil, "a segment pointing away entered the box")
	expect(entry(Vector3.new(0 / 0, 0, -10), Vector3.new(0, 0, 10)) == nil, "a NaN segment entered the box")
	print("PASS 7 segment entry assertions")
	-- The generator feed: the drop reach enters the intake and the line ahead meets the body.
	local intakeSize, bodySize = Vector3.new(11.2, 12.9, 14), Vector3.new(10, 12, 10)
	local function facing(from: Vector3, forward: Vector3, reach: number, target: Vector3?): Vector3?
		return Placement.ResolveFacingEntry(from, forward, reach, box, target or intakeSize, box, bodySize)
	end
	local west = Vector3.new(-1, 0, 0)
	local hit = facing(Vector3.new(8, 0, 0), west, 8)
	expect(hit ~= nil and math.abs(hit.X - 5.6) < 1e-6, "facing the generator in reach misses the intake face")
	expect(facing(Vector3.new(8, 0, 0), Vector3.new(1, 0, 0), 8) == nil, "facing away still feeds")
	expect(facing(Vector3.new(0, 0, 6.5), west, 8) == nil, "standing in the margin facing past the body feeds")
	local inside = facing(Vector3.new(0, 0, 6.5), Vector3.new(0, 0, -1), 8)
	expect(inside ~= nil and inside.Z == 6.5, "standing in the margin facing the body does not feed from the hand")
	expect(facing(Vector3.new(20, 0, 0), west, 8) == nil, "a feed beyond reach was accepted")
	local wide = facing(Vector3.new(14, 0, 0), west, 8, Vector3.new(20, 12.9, 20))
	expect(wide ~= nil and math.abs(wide.X - 10) < 1e-6, "a wider generator footprint misses the intake face")
	expect(facing(Vector3.new(8, 0, 0), west, 0 / 0) == nil, "a NaN reach fed the generator")
	print("PASS 7 generator facing assertions")
	return { casesTested = checks }
end
return table.freeze(Tests)
