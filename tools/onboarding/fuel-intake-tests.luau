--!strict
-- Offline engine doubles; geometry/reuse checks run the actual production functions.
local nativeTypeof = typeof
local Vector3 = {}
local vectorMeta = {}
function Vector3.new(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z, kind = "Vector3" }, vectorMeta)
end
Vector3.one = Vector3.new(1, 1, 1)
vectorMeta.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vectorMeta.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMeta.__mul = function(a, b)
	return Vector3.new(a.X * b, a.Y * b, a.Z * b)
end
local function dot(a, b)
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end
local frameMeta = {}
frameMeta.__index = frameMeta
local CFrame = {}
function CFrame.new(x, y, z)
	return setmetatable({
		Position = Vector3.new(x or 0, y or 0, z or 0),
		RightVector = Vector3.new(1, 0, 0),
		UpVector = Vector3.new(0, 1, 0),
		ZVector = Vector3.new(0, 0, 1),
	}, frameMeta)
end
function frameMeta:PointToWorldSpace(point)
	return self.Position + self.RightVector * point.X + self.UpVector * point.Y + self.ZVector * point.Z
end
function frameMeta:PointToObjectSpace(point)
	local offset = point - self.Position
	return Vector3.new(dot(offset, self.RightVector), dot(offset, self.UpVector), dot(offset, self.ZVector))
end
frameMeta.__mul = function(a, b)
	local result = CFrame.new()
	result.Position = a:PointToWorldSpace(b.Position)
	for _, key in { "RightVector", "UpVector", "ZVector" } do
		local axis = b[key]
		result[key] = a.RightVector * axis.X + a.UpVector * axis.Y + a.ZVector * axis.Z
	end
	return result
end
local function authoredFrame(position, yaw, pitch)
	local result = CFrame.new(position.X, position.Y, position.Z)
	result.RightVector = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	result.UpVector = Vector3.new(math.sin(yaw) * math.sin(pitch), math.cos(pitch), math.cos(yaw) * math.sin(pitch))
	result.ZVector = Vector3.new(math.sin(yaw) * math.cos(pitch), -math.sin(pitch), math.cos(yaw) * math.cos(pitch))
	return result
end
local Color3 = {
	fromRGB = function(r, g, b)
		return { R = r, G = g, B = b, kind = "Color3" }
	end,
}
local Enum = { Material = { SmoothPlastic = "SmoothPlastic" } }
local function typeof(value)
	return if type(value) == "table" and value.kind then value.kind else nativeTypeof(value)
end
local function isFinite(value)
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end
-- CONFIGURATION
local instancesCreated = 0
local Instance = {
	new = function(className)
		instancesCreated += 1
		return {
			ClassName = className,
			IsA = function(_, name)
				return name == "BasePart" or name == className
			end,
		}
	end,
}
local existing = nil
local gameMap = {
	FindFirstChild = function(_, name)
		assert(name == FUEL_INTAKE_CONFIG.NAME)
		return existing
	end,
}
local intake = nil
local function getFuelIntake()
	return intake
end
-- PRODUCTION FUNCTIONS
local function validate()
	-- PRODUCTION VALIDATION
end
local count = 0
local function expect(condition, message)
	count += 1
	assert(condition, message)
end
intake = configureFuelIntake(gameMap)
existing = intake
expect(configureFuelIntake(gameMap) == intake and instancesCreated == 1, "configuration duplicated the existing intake")
expect(not intake.CanCollide and not intake.CanQuery and intake.CanTouch, "intake changed collision or touch policy")
expect(intake.Color.R > intake.Color.G and intake.Color.R > intake.Color.B, "intake lost red presentation")
local margin = FUEL_INTAKE_CONFIG.BOUNDS_MARGIN_STUDS or 2
local visuals = {
	{ frame = authoredFrame(Vector3.new(19, 5, -37), 0, 0), size = Vector3.new(12, 15, 10) },
	{ frame = authoredFrame(Vector3.new(-81, 44, 26), math.pi / 3, 0), size = Vector3.new(20, 23, 18) },
	{ frame = authoredFrame(Vector3.new(53, 78, -29), -math.pi / 5, math.pi / 8), size = Vector3.new(34, 31, 28) },
}
for visualIndex, bounds in visuals do
	local visual = {
		GetBoundingBox = function()
			return bounds.frame, bounds.size
		end,
	}
	updateFuelIntakeTransform(visual)
	local firstSize, firstFrame = intake.Size, intake.CFrame
	-- Corners and six face centers are inside, including the approach space
	-- beyond every authored face. An exact top/front-only box cannot pass.
	for _, x in { -1, 0, 1 } do
		for _, y in { -1, 0, 1 } do
			for _, z in { -1, 0, 1 } do
				local worldPoint = bounds.frame:PointToWorldSpace(
					Vector3.new(
						x * (bounds.size.X * 0.5 + margin * 0.9),
						y * (bounds.size.Y * 0.5 + margin * 0.9),
						z * (bounds.size.Z * 0.5 + margin * 0.9)
					)
				)
				local localPoint = intake.CFrame:PointToObjectSpace(worldPoint)
				expect(
					math.abs(localPoint.X) <= intake.Size.X * 0.5
						and math.abs(localPoint.Y) <= intake.Size.Y * 0.5
						and math.abs(localPoint.Z) <= intake.Size.Z * 0.5,
					`visual {visualIndex} intake excludes approach point ({x}, {y}, {z})`
				)
			end
		end
	end
	for _, key in { "X", "Y", "Z" } do
		expect(
			math.abs(intake.Size[key] - bounds.size[key] - margin * 2) < 1e-5,
			"intake padding grew beyond configured margin"
		)
	end
	updateFuelIntakeTransform(visual)
	expect(intake == existing and intake.CFrame == firstFrame, "refresh replaced or shifted the intake")
	expect(
		intake.Size.X == firstSize.X and intake.Size.Y == firstSize.Y and intake.Size.Z == firstSize.Z,
		"refresh inflated bounds"
	)
end
expect(pcall(validate), "valid intake configuration rejected")
for _, invalidMargin in { -1, 0, math.huge, 0 / 0 } do
	FUEL_INTAKE_CONFIG.BOUNDS_MARGIN_STUDS = invalidMargin
	expect(not pcall(validate), "invalid intake margin accepted")
end
FUEL_INTAKE_CONFIG.BOUNDS_MARGIN_STUDS = margin
print(`PASS {count} generator intake geometry and configuration cases`)
