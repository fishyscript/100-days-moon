--!strict

local CameraFit = require(script.Parent.Parent.Modules.ClassMenuCameraFit)

local Tests = {}

local function approximatelyEqual(first: number, second: number, tolerance: number): boolean
	return math.abs(first - second) <= tolerance
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		cases += 1
	end

	local viewportWidth = 749
	local viewportHeight = 361
	local topInset = 58
	local aspect = viewportWidth / viewportHeight
	local padding = 1.05
	local minimumTangent = math.tan(math.rad(70 / 2))
	check(CameraFit.ShouldApplyGuiInsets(aspect, true, 1), "Landscape touch viewport did not apply GUI insets")
	check(not CameraFit.ShouldApplyGuiInsets(aspect, false, 1), "Desktop viewport applied touch-only GUI insets")
	check(not CameraFit.ShouldApplyGuiInsets(0.75, true, 1), "Portrait viewport changed its existing framing path")

	-- Hand-derived from the brief's authored plane and ClassesCam CFrames. A regression in
	-- projection sign or safe-bound selection moves the panel back under the top bar.
	local projectedSlopes = {
		{ 0.355419543, -0.497597891 },
		{ 0.349347123, -0.490777551 },
		{ 0.377263081, 0.537979542 },
		{ 0.370537730, 0.531721441 },
		{ -1.075856703, -0.613341150 },
		{ -1.061984466, -0.603406408 },
		{ -1.156797324, 0.6456481954 },
		{ -1.140610875, 0.636290335 },
	}
	local legacyBounds = {
		left = aspect,
		right = aspect,
		top = 0.6786703601108033,
		bottom = 1,
	}
	local oldTangent = minimumTangent
	for _, slopes in projectedSlopes do
		oldTangent = CameraFit.IncludeProjectedPoint(oldTangent, slopes[1], slopes[2], legacyBounds, padding)
	end

	local oldTopPixel = viewportHeight / 2 - projectedSlopes[7][2] / minimumTangent * viewportHeight / 2
	check(oldTopPixel < topInset, "Regression fixture no longer reproduces the original top-bar overlap")
	check(
		approximatelyEqual(oldTangent, 0.9989099937402858, 1e-8),
		"Legacy device-safe fit no longer matches the observed Studio FOV"
	)
	local fullscreenHalfHeight = 200.49974356539389
	local renderedTopPixel = viewportHeight / 2 - projectedSlopes[7][2] / oldTangent * fullscreenHalfHeight
	check(
		approximatelyEqual(renderedTopPixel, 50.90646, 0.0001),
		"Regression fixture no longer matches the observed fullscreen projection"
	)
	check(renderedTopPixel < topInset, "Regression fixture no longer reproduces the rendered top-bar overlap")

	-- Camera-local slopes measured from ViewportPointToRay at the safe edges with FOV 70.
	local safeBounds = CameraFit.GetSafeProjectionBounds(
		minimumTangent,
		-1.3078688119734079,
		1.3078688953681257,
		0.42780762922727333,
		-0.6303616071653847
	)
	check(
		approximatelyEqual(safeBounds.left, 1.8678302369, 1e-8)
			and approximatelyEqual(safeBounds.right, 1.867830356, 1e-8)
			and approximatelyEqual(safeBounds.top, 0.61097261295, 1e-8)
			and approximatelyEqual(safeBounds.bottom, 0.9002496728, 1e-8),
		"Safe-edge rays produced incorrect normalized bounds"
	)
	local tangent = minimumTangent
	for _, slopes in projectedSlopes do
		tangent = CameraFit.IncludeProjectedPoint(tangent, slopes[1], slopes[2], safeBounds, padding)
	end
	check(
		approximatelyEqual(tangent, 1.109592460939783, 1e-8),
		"Ray-derived safe fit did not expand the tangent for fullscreen rendering"
	)
	local safeRenderedTopPixel = viewportHeight / 2 - projectedSlopes[7][2] / tangent * fullscreenHalfHeight
	check(safeRenderedTopPixel >= topInset, "Ray-derived safe fit still leaves the rendered panel beneath the top bar")

	return { casesTested = cases }
end

return Tests
