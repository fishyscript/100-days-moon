--!strict
-- Shared build-time geometry and rigid import fit. No Instance writes.
local AXIS_EPSILON = 0.0001
local AMBIGUITY_EPSILON = 0.00001
type Triple = { number }
type Bounds = { center: Triple, size: Triple, min: Triple, max: Triple }
type PivotSpec = { position: Triple, right: Triple, up: Triple, look: Triple }
type ObjectSpec = { name: string, triangles: number, material: string, colorRGB: Triple, bounds: Bounds }

local function vec(values: Triple): Vector3
	assert(#values == 3, "Invalid vector")
	for _, value in values do
		assert(value == value and math.abs(value) < math.huge, "Non-finite vector")
	end
	return Vector3.new(values[1], values[2], values[3])
end

local function xyz(value: Vector3): Triple
	return { value.X, value.Y, value.Z }
end

local function pivotCF(pivot: PivotSpec): CFrame
	local right, up, back = vec(pivot.right), vec(pivot.up), -vec(pivot.look)
	assert(
		math.abs(right.Magnitude - 1) < AXIS_EPSILON and math.abs(up.Magnitude - 1) < AXIS_EPSILON,
		"Invalid pivot axes"
	)
	assert((right:Cross(up) - back).Magnitude < AXIS_EPSILON, "Pivot is not right-handed")
	return CFrame.fromMatrix(vec(pivot.position), right, up, back)
end

local function cfClose(a: CFrame, b: CFrame): boolean
	return (a.Position - b.Position).Magnitude < AXIS_EPSILON
		and (a.RightVector - b.RightVector).Magnitude < AXIS_EPSILON
		and (a.UpVector - b.UpVector).Magnitude < AXIS_EPSILON
end

local function uniqueChild(parent: Instance, name: string): Instance?
	local result: Instance? = nil
	for _, child in parent:GetChildren() do
		if child.Name == name then
			assert(result == nil, `Duplicate child {parent:GetFullName()}.{name}`)
			result = child
		end
	end
	return result
end

local function requiredModel(parent: Instance, name: string): Model
	local found = uniqueChild(parent, name)
	assert(found and found:IsA("Model"), `Expected Model {parent:GetFullName()}.{name}`)
	return found
end

local function requiredPart(parent: Instance, name: string): BasePart
	local found = uniqueChild(parent, name)
	assert(found and found:IsA("BasePart"), `Expected BasePart {parent:GetFullName()}.{name}`)
	return found
end

local function partBounds(part: BasePart, frame: CFrame): (Vector3, Vector3)
	local cf = frame:ToObjectSpace(part.CFrame)
	local half = part.Size * 0.5
	local r, u, b = cf.RightVector, cf.UpVector, -cf.LookVector
	local extent = Vector3.new(
		math.abs(r.X) * half.X + math.abs(u.X) * half.Y + math.abs(b.X) * half.Z,
		math.abs(r.Y) * half.X + math.abs(u.Y) * half.Y + math.abs(b.Y) * half.Z,
		math.abs(r.Z) * half.X + math.abs(u.Z) * half.Y + math.abs(b.Z) * half.Z
	)
	return cf.Position, extent * 2
end

local function artBounds(parts: { [string]: BasePart }, frame: CFrame): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in parts do
		local center, size = partBounds(part, frame)
		low = low:Min(center - size * 0.5)
		high = high:Max(center + size * 0.5)
	end
	return (low + high) * 0.5, high - low
end

-- The native importer can read Blender's FBX units as centimetres, which makes
-- every import exactly 100x too large (seen 2026-10-20). Snap the measured ratio
-- to a known unit factor and scale the whole import about its pivot before fitting.
-- The Open Cloud FBX importer also shrinks a whole model uniformly so its largest
-- part fits the 2048-stud MeshPart limit (POI sites arrived ~29x and ~42x,
-- 2026-10-24), so any uniform ratio is accepted too; the rigid fit's 0.05-stud
-- residual gate still rejects a wrong scale.
local IMPORT_SCALE_FACTORS = { 100, 10, 0.1, 0.01 }
local IMPORT_SCALE_TOLERANCE = 0.03
local function normalizeImportScale(source: Model, expectedSize: Triple, label: string): number
	local function sorted(v: Vector3): { number }
		local values = { v.X, v.Y, v.Z }
		table.sort(values)
		return values
	end
	local actual, expected = sorted(source:GetExtentsSize()), sorted(vec(expectedSize))
	local ratio = (actual[1] + actual[2] + actual[3]) / (expected[1] + expected[2] + expected[3])
	if math.abs(ratio - 1) <= IMPORT_SCALE_TOLERANCE then
		return 1
	end
	for _, factor in IMPORT_SCALE_FACTORS do
		if math.abs(ratio / factor - 1) <= IMPORT_SCALE_TOLERANCE then
			source:ScaleTo(source:GetScale() / factor)
			print(`{label}: import was {factor}x the Blender size; scaled down by {factor}`)
			return factor
		end
	end
	for axis = 1, 3 do
		if expected[axis] > 0 and math.abs(actual[axis] / expected[axis] / ratio - 1) > IMPORT_SCALE_TOLERANCE then
			error(`{label}: import is non-uniformly scaled ({ratio}x overall); reimport with Scale Unit = Studs`, 0)
		end
	end
	source:ScaleTo(source:GetScale() / ratio)
	print(`{label}: import was uniformly {ratio}x the Blender size; scaled down to match`)
	return ratio
end

type Fit = { rotation: CFrame, translation: Vector3, yaw: number, rms: number, maximum: number, mirrored: boolean }
local function fitImport(parts: { [string]: BasePart }, objects: { ObjectSpec }, label: string): (Fit, Fit)
	local candidates: { Fit } = {}
	for _, mirror in { false, true } do
		for quarter = 0, 3 do
			local rotation = CFrame.Angles(0, quarter * math.pi * 0.5, 0)
			local translation = Vector3.zero
			for _, object in objects do
				local point = parts[object.name].CFrame.Position
				if mirror then
					point = Vector3.new(-point.X, point.Y, point.Z)
				end
				translation += vec(object.bounds.center) - rotation:VectorToWorldSpace(point)
			end
			translation /= #objects
			local squared, maximum = 0, 0
			for _, object in objects do
				local point = parts[object.name].CFrame.Position
				if mirror then
					point = Vector3.new(-point.X, point.Y, point.Z)
				end
				local errorMagnitude = (rotation:VectorToWorldSpace(point) + translation - vec(object.bounds.center)).Magnitude
				squared += errorMagnitude * errorMagnitude
				maximum = math.max(maximum, errorMagnitude)
			end
			table.insert(candidates, {
				rotation = rotation,
				translation = translation,
				yaw = quarter * 90,
				rms = math.sqrt(squared / #objects),
				maximum = maximum,
				mirrored = mirror,
			})
		end
	end
	table.sort(candidates, function(a: Fit, b: Fit): boolean
		return a.rms < b.rms
	end)
	local best = candidates[1]
	local mirrorBest: Fit? = nil
	for _, candidate in candidates do
		if candidate.mirrored then
			mirrorBest = candidate
			break
		end
	end
	assert(mirrorBest, "No mirror candidate")
	print(
		`{label}: best yaw={best.yaw}, mirrored={best.mirrored}, RMS={best.rms}, max={best.maximum}; mirror RMS={mirrorBest.rms}`
	)
	assert(
		not best.mirrored,
		"Mirrored import detected; reimport with correct axes. Mesh reflection cannot be repaired with CFrame."
	)
	assert(
		best.maximum <= FIT_LIMIT,
		`{label}: orientation residual {best.maximum} > {FIT_LIMIT} studs; check units/axes/names`
	)
	assert(
		candidates[2].rms - best.rms > AMBIGUITY_EPSILON,
		"Ambiguous orientation/mirror fit; named centres do not distinguish the candidates"
	)
	return best, mirrorBest
end
