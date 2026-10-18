--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.MeleeHitRules)

local Tests = {}

type BoxFrameDouble = {
	Position: Vector3,
	PointToObjectSpace: (BoxFrameDouble, Vector3) -> Vector3,
	PointToWorldSpace: (BoxFrameDouble, Vector3) -> Vector3,
}

local function makeTarget(center: Vector3, size: Vector3, quarterTurn: boolean?, onBounds: (() -> ())?): Model
	local frame: BoxFrameDouble = {
		Position = center,
		PointToObjectSpace = function(self: BoxFrameDouble, point: Vector3): Vector3
			local offset = point - self.Position
			return if quarterTurn then Vector3.new(-offset.Z, offset.Y, offset.X) else offset
		end,
		PointToWorldSpace = function(self: BoxFrameDouble, point: Vector3): Vector3
			local offset = if quarterTurn then Vector3.new(point.Z, point.Y, -point.X) else point
			return self.Position + offset
		end,
	}
	local target = {
		GetBoundingBox = function(_self: unknown): (CFrame, Vector3)
			if onBounds then
				onBounds()
			end
			return (frame :: unknown) :: CFrame, size
		end,
		GetPivot = function(_self: unknown): CFrame
			return (frame :: unknown) :: CFrame
		end,
	}
	return (target :: unknown) :: Model
end

local function makeHit(target: Model?, position: Vector3): RaycastResult
	local part = {
		IsDescendantOf = function(_self: unknown, ancestor: Instance): boolean
			return target ~= nil and ancestor == target
		end,
	}
	return (
		{
			Instance = (part :: unknown) :: BasePart,
			Position = position,
			Normal = Vector3.new(0, 0, 1),
			Distance = 1,
			Material = Enum.Material.Plastic,
		} :: unknown
	) :: RaycastResult
end

local function makeWorld(results: { [number]: RaycastResult }): WorldRoot
	local calls = 0
	local world = {
		Raycast = function(
			_self: unknown,
			_origin: Vector3,
			_direction: Vector3,
			_params: RaycastParams
		): RaycastResult?
			calls += 1
			return results[calls]
		end,
	}
	return (world :: unknown) :: WorldRoot
end

function Tests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, message: string): ()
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

	-- Engine boundary doubles keep the resolver and geometry rules real in the offline harness.
	local params = ({} :: unknown) :: RaycastParams
	local center = Vector3.new(0, 2, -3)
	local target = makeTarget(center, Vector3.new(4, 4, 4))
	local insideOrigin = Vector3.new(0, 2, -2)
	local outsideOrigin = Vector3.new(0, 2, 0)
	local function resolve(
		world: WorldRoot,
		origin: Vector3,
		boxPadding: number?,
		diagnostic: Rules.SurfaceDiagnostic?
	): Vector3?
		return Rules.ResolveTargetSurface(
			world,
			target,
			root,
			origin,
			center,
			8,
			0.25,
			params,
			boxPadding or 0.1,
			diagnostic
		)
	end
	local function expectSurface(actual: Vector3?, expected: Vector3, message: string): ()
		expect(actual ~= nil and (actual - expected).Magnitude < 0.0001, message)
	end

	local raySurface = Vector3.new(0.5, 2, -1)
	local boundsReads = 0
	local normalTarget = makeTarget(center, Vector3.new(4, 4, 4), nil, function(): ()
		boundsReads += 1
	end)
	expectSurface(
		Rules.ResolveTargetSurface(
			makeWorld({ [1] = makeHit(normalTarget, raySurface) }),
			normalTarget,
			root,
			outsideOrigin,
			center,
			8,
			0.25,
			params
		),
		raySurface,
		"normal target ray hits keep the actual raycast surface"
	)
	expect(boundsReads == 0, "normal target hits need no bounding-box work when diagnostics are off")
	expectSurface(
		resolve(makeWorld({ [2] = makeHit(target, raySurface) }), outsideOrigin),
		raySurface,
		"pivot ray still resolves the target when the claimed-point ray misses"
	)
	expect(resolve(makeWorld({}), outsideOrigin) == nil, "two ray misses outside the target box stay unresolved")
	local wallHit = makeHit(nil, Vector3.new(0, 2, -0.5))
	local wallDiagnostic: Rules.SurfaceDiagnostic = { target = target }
	expect(
		resolve(makeWorld({ [1] = wallHit, [2] = wallHit }), outsideOrigin, nil, wallDiagnostic) == nil,
		"a wall before the target remains an obstruction when the origin is outside"
	)
	expect(
		wallDiagnostic.claimHit == wallHit.Instance and wallDiagnostic.pivotHit == wallHit.Instance,
		"diagnostics preserve the blocking instance from each ray"
	)
	expect(
		wallDiagnostic.originInsideBox == false and wallDiagnostic.boxFallback == false,
		"diagnostics distinguish outside obstruction from an inside-box fallback"
	)

	local insideDiagnostic: Rules.SurfaceDiagnostic = { target = target }
	local closeSurface = resolve(makeWorld({}), insideOrigin, nil, insideDiagnostic)
	expectSurface(
		closeSurface,
		Vector3.new(0, 0, -1),
		"inside-origin double miss must resolve the nearest unpadded target surface"
	)
	assert(closeSurface)
	expect(rejection(closeSurface) == "None", "close-range fallback surface passes the existing geometry checks")
	expect(
		insideDiagnostic.claimHit == nil and insideDiagnostic.pivotHit == nil,
		"diagnostics preserve both ray misses when a surface comes from the fallback"
	)
	expect(
		insideDiagnostic.originInsideBox == true and insideDiagnostic.boxFallback == true,
		"diagnostics identify an inside-box surface fallback"
	)
	local innerWall = makeHit(nil, Vector3.new(0, 2, -2.5))
	expect(
		resolve(makeWorld({ [1] = innerWall, [2] = innerWall }), insideOrigin) == nil,
		"a wall hit inside the target box blocks the fallback even when the head is inside"
	)
	expect(
		resolve(makeWorld({ [3] = makeHit(nil, Vector3.new(0, 1, -1.5)) }), insideOrigin) == nil,
		"a wall between the head and the fallback surface blocks the fallback"
	)
	local beyondWall = makeHit(nil, Vector3.new(0, 2, -7))
	expectSurface(
		resolve(makeWorld({ [1] = beyondWall, [2] = beyondWall }), insideOrigin),
		Vector3.new(0, 0, -1),
		"a wall beyond the target box doesn't block an inside-box fallback"
	)
	expectSurface(
		resolve(makeWorld({}), Vector3.new(0, 2, -0.95)),
		Vector3.new(0, 0, -1),
		"origin padding admits slight box overlap but never expands the returned surface"
	)
	expect(
		resolve(makeWorld({}), Vector3.new(0, 2, -0.85)) == nil,
		"an origin beyond the box padding cannot use the fallback"
	)
	expect(
		resolve(makeWorld({}), Vector3.new(0, 2, -0.95), 0) == nil,
		"zero box padding keeps just-outside origins unresolved"
	)
	expect(
		Rules.ResolveTargetSurface(makeWorld({}), target, root, insideOrigin, insideOrigin, 8, 0.25, params, 0.1) == nil,
		"a zero-length claimed ray remains unresolved instead of bypassing the ray checks"
	)

	local rotatedTarget = makeTarget(Vector3.new(10, 2, -3), Vector3.new(2, 4, 6), true)
	local rotatedSurface = Rules.ResolveTargetSurface(
		makeWorld({}),
		rotatedTarget,
		Vector3.new(10, 0, 0),
		Vector3.new(12.5, 2, -3),
		Vector3.new(10, 2, -3),
		8,
		0.25,
		params,
		0.1
	)
	expectSurface(
		rotatedSurface,
		Vector3.new(10, 0, -2),
		"rotated target bounds resolve the nearest world-space surface"
	)
	expect(
		Rules.ResolveTargetSurface(
			makeWorld({}),
			rotatedTarget,
			Vector3.new(10, 0, 0),
			Vector3.new(10, 2, -1.85),
			Vector3.new(10, 2, -3),
			8,
			0.25,
			params,
			0.1
		) == nil,
		"containment uses oriented bounds instead of unrotated dimensions"
	)

	local innerRoot = Vector3.new(0.5, 3.8, -3)
	local innerSurface =
		Rules.ResolveTargetSurface(makeWorld({}), target, innerRoot, insideOrigin, center, 8, 0.25, params, 0.1)
	expectSurface(
		innerSurface,
		Vector3.new(0.5, 4, -3),
		"a root inside the box projects to its nearest face instead of staying in the interior"
	)
	local distantSurface = Rules.ResolveTargetSurface(
		makeWorld({}),
		target,
		Vector3.new(0, 0, 10),
		insideOrigin,
		center,
		8,
		0.25,
		params,
		0.1
	)
	assert(distantSurface, "inside-origin fixture must produce a surface before checking range")
	expect(
		Rules.GetGeometryRejection(Vector3.new(0, 0, 10), forward, distantSurface, 8, 140) == "TooFar",
		"fallback does not bypass the existing root-distance limit"
	)
	assert(closeSurface)
	expect(
		Rules.GetGeometryRejection(root, Vector3.new(0, 0, 1), closeSurface, 8, 140) == "OutsideCone",
		"fallback does not bypass the existing facing cone"
	)
	return { casesTested = checks }
end

return Tests
