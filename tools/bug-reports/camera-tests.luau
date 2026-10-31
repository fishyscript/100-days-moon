--!strict
-- Execute production visibility functions; only Roblox vectors, frames and instances are doubled.
local host = getfenv()
local vector = {}
local vectorMeta = {}
function vector.new(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, vectorMeta)
end
vectorMeta.__sub = function(a, b)
	return vector.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMeta.__mul = function(a, b)
	return vector.new(a.X * b, a.Y * b, a.Z * b)
end
local function frame(position, right, up, back)
	return {
		Position = position,
		LookVector = vector.new(-back.X, -back.Y, -back.Z),
		PointToObjectSpace = function(_, point)
			local p = point - position
			return vector.new(
				p.X * right.X + p.Y * right.Y + p.Z * right.Z,
				p.X * up.X + p.Y * up.Y + p.Z * up.Z,
				p.X * back.X + p.Y * back.Y + p.Z * back.Z
			)
		end,
		VectorToObjectSpace = function(_, p)
			return vector.new(
				p.X * right.X + p.Y * right.Y + p.Z * right.Z,
				p.X * up.X + p.Y * up.Y + p.Z * up.Z,
				p.X * back.X + p.Y * back.Y + p.Z * back.Z
			)
		end,
	}
end
local right = vector.new(1, 0, 0)
local up = vector.new(0, 1, 0)
local back = vector.new(0, 0, 1)
local function facing(position, direction)
	return { Position = position, LookVector = direction }
end
local character = { Name = "Character", Parent = {} }
function character:FindFirstChild(name)
	return self[name]
end
local function part(name, position, size, parent, rotation)
	local instance = {
		Name = name,
		Parent = parent or character,
		Size = size,
		CFrame = rotation or frame(position, right, up, back),
		LocalTransparencyModifier = 0,
	}
	function instance:IsA(kind)
		return kind == "BasePart"
	end
	function instance:IsDescendantOf(ancestor)
		local node = self.Parent
		while node do
			if node == ancestor then
				return true
			end
			node = node.Parent
		end
		return false
	end
	return instance
end
local config = assert(loadstring(clearanceSource))()
local function loadVisibility(bodyConfig)
	local chunk = assert(
		loadstring(
			"local currentCharacter = character\nlocal managedParts = {}\nlocal clearanceParts = {}\nlocal appliedFirstPerson = true\nlocal externalCameraActive = false\nlocal neckCoverPart = nil\n"
				.. visibilitySource
				.. [[
return {
	add = addManagedPart,
	apply = applyManagedTransparency,
	restore = restoreManagedTransparency,
	obstructing = function(part) return clearanceParts[part] end,
	setCover = function(cover) neckCoverPart = cover end,
	setActive = function(active, external) appliedFirstPerson = active; externalCameraActive = external or false end,
}
]],
			"CameraModeVisibility"
		)
	)
	setfenv(
		chunk,
		setmetatable({ character = character, BODY_CLEARANCE_CONFIG = bodyConfig, Vector3 = vector }, { __index = host })
	)
	return chunk()
end
-- The center box test only covers torso/cover parts the hidden-body list leaves visible, so these
-- clearance checks run against a copy with an empty list; the real list is checked at the end.
local clearanceConfig = table.clone(config)
clearanceConfig.HIDDEN_BODY_PART_NAMES = {}
local visibility = loadVisibility(clearanceConfig)
local count = 0
local function expect(condition, message)
	count += 1
	assert(condition, message)
end
local camera = facing(vector.new(0, 0, 0), vector.new(0, 0, -1))
local cover = part("LocalFirstPersonNeckCover", vector.new(0, 0, -0.9), vector.new(0.16, 1.15, 1.15))
visibility.setCover(cover)
visibility.add(cover)
visibility.apply(camera)
expect(cover.LocalTransparencyModifier == 1, "Near-center neck cover must be hidden locally")
local torso = part("UpperTorso", vector.new(0, 0, -1.1), vector.new(2, 2, 1))
visibility.add(torso)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 1, "Animated torso entering near-center view must be hidden")
local arm = part("RightUpperArm", vector.new(0, 0, -0.8), vector.new(1, 2, 1))
local tool = {
	Parent = character,
	IsA = function(_, kind)
		return kind == "Tool"
	end,
}
local handle = part("UpperTorso", vector.new(0, 0, -0.8), vector.new(1, 1, 1), tool)
local leg = part("LeftUpperLeg", vector.new(0, 0, -1), vector.new(1, 2, 1))
for _, item in { arm, handle, leg } do
	visibility.add(item)
end
visibility.apply(camera)
for _, item in { arm, handle, leg } do
	expect(item.LocalTransparencyModifier == 0, "Limbs/equipped tools remain visible")
end
local head = part("Head", vector.new(0, 0, -0.8), vector.new(1, 1, 1))
character.Head = head
local accessory = {
	Parent = character,
	IsA = function(_, kind)
		return kind == "Accessory"
	end,
}
local hair = part("Handle", vector.new(0, 0, -1), vector.new(1, 1, 1), accessory)
local root = part("HumanoidRootPart", vector.new(0, 0, 0), vector.new(2, 2, 1))
for _, item in { head, hair, root } do
	visibility.add(item)
end
visibility.apply(camera)
for _, item in { head, hair, root } do
	expect(item.LocalTransparencyModifier == 1, "Head/accessories/root remain hidden")
end
visibility.apply(facing(vector.new(0, 0, 0), vector.new(0, 0, 1)))
expect(
	cover.LocalTransparencyModifier == 0 and torso.LocalTransparencyModifier == 0,
	"Body behind view remains visible"
)
torso.CFrame = frame(vector.new(0, -3, -1), right, up, back)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 0, "Safe body below center remains visible")
torso.CFrame = frame(vector.new(0, 0, -4), right, up, back)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 0, "Body beyond near clearance stays visible")
torso.CFrame = frame(vector.new(0, 0, 0), right, up, back)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 1, "Camera inside torso hides it even facing away")
-- The rotated box has a thin world-Z extent; testing in world axes incorrectly hides it.
torso.Size = vector.new(0.2, 2, 3)
torso.CFrame = frame(vector.new(0, 0, -2.1), vector.new(0, 0, 1), up, vector.new(-1, 0, 0))
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 0, "Rotated box uses oriented bounds")
torso.Size = vector.new(4, 4, 4)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 1, "Scaled avatar bounds entering clearance are hidden")
torso.Size = vector.new(2, 2, 1)
torso.CFrame = frame(vector.new(0, 0, -2.2), right, up, back)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 1, "Hysteresis prevents flicker near clearance boundary")
torso.CFrame = frame(vector.new(0, 0, -2.5), right, up, back)
visibility.apply(camera)
expect(torso.LocalTransparencyModifier == 0, "Torso restores after clearing hysteresis")
local lower = part("LowerTorso", vector.new(0, 0, -1), vector.new(2, 1, 1))
local r6 = part("Torso", vector.new(0, 0, -1), vector.new(2, 2, 1))
for _, item in { lower, r6 } do
	visibility.add(item)
end
visibility.apply(camera)
expect(
	lower.LocalTransparencyModifier == 1 and r6.LocalTransparencyModifier == 1,
	"R15 lower and R6 torso support clearance"
)
visibility.restore()
for _, item in { cover, torso, arm, handle, leg, head, hair, root, lower, r6 } do
	expect(item.LocalTransparencyModifier == 0, "Restore clears local visibility changes")
end
visibility.setActive(false)
visibility.apply(camera)
expect(
	head.LocalTransparencyModifier == 0 and lower.LocalTransparencyModifier == 0,
	"Inactive first-person mode leaves restored body alone"
)
visibility.setActive(true, true)
visibility.apply(camera)
expect(
	head.LocalTransparencyModifier == 0 and lower.LocalTransparencyModifier == 0,
	"External camera leaves restored visibility alone"
)
visibility.setActive(true, false)
-- Native Game baseline at a 70-degree downward look, idle: these body surfaces remain behind the view ray.
local measuredCamera = facing(vector.new(-22.3393, 37.3037, 26.2259), vector.new(0, -0.9397, -0.342))
torso.Size = vector.new(2, 1.600034, 1)
torso.CFrame = frame(
	vector.new(-22.33303, 35.86134, 27.11750),
	vector.new(0.995971, -0.036796, 0.081774),
	vector.new(0.034895, 0.999089, 0.024562),
	vector.new(-0.082603, -0.02161, 0.996348)
)
cover.Size = vector.new(0.16, 1.15, 1.15)
cover.CFrame = frame(
	vector.new(-22.30308, 36.60176, 27.08586),
	vector.new(0.034895, 0.999089, 0.024562),
	vector.new(-0.995971, 0.036796, -0.081774),
	vector.new(-0.082603, -0.02161, 0.996348)
)
visibility.apply(measuredCamera)
expect(torso.LocalTransparencyModifier == 0, "Measured idle torso clears the center box test while looking down")
expect(cover.LocalTransparencyModifier == 0, "Measured idle neck cover clears the center box test while looking down")

-- Real hidden-body list: torso, legs, feet and models welded under them hide at every first-person pitch.
visibility.restore()
local body = loadVisibility(config)
local suit = part("Union", vector.new(0, 0, -1), vector.new(2, 2, 2), torso)
local backpack = part("Backpack", vector.new(0, 0, 1), vector.new(2, 2, 1), suit)
local rightLeg = part("RightFoot", vector.new(0, -2, 0), vector.new(1, 0.5, 1))
local r6Leg = part("Left Leg", vector.new(0, -2, 0), vector.new(1, 2, 1))
local cuff = part("Union", vector.new(0, 0, -1), vector.new(1, 1, 1), arm)
local toolFoot = part("LeftFoot", vector.new(0, 0, -1), vector.new(1, 1, 1), tool)
local hiddenBody = { torso, lower, r6, leg, rightLeg, r6Leg, suit, backpack, cover }
local keptVisible = { arm, cuff, handle, toolFoot }
local alwaysHidden = { head, hair, root }
local function allAt(items, value)
	for _, item in items do
		if item.LocalTransparencyModifier ~= value then
			return false
		end
	end
	return true
end
body.setCover(cover)
for _, items in { hiddenBody, keptVisible, alwaysHidden } do
	for _, item in items do
		body.add(item)
	end
end
expect(
	allAt(hiddenBody, 1) and allAt(keptVisible, 0) and allAt(alwaysHidden, 1),
	"Adding parts in first person hides torso, legs, feet, welded suit/backpack and neck cover at once"
)
expect(
	body.obstructing(torso) == nil and body.obstructing(cover) == nil,
	"Always-hidden torso/cover skip the per-frame center box test"
)
body.apply(nil)
expect(allAt(hiddenBody, 1) and allAt(keptVisible, 0), "Hidden body needs no camera frame")
body.apply(measuredCamera)
expect(
	torso.LocalTransparencyModifier == 1 and cover.LocalTransparencyModifier == 1,
	"Measured idle torso and neck cover are hidden at 70 degrees down"
)
local function pitchedCamera(downDegrees)
	local radians = math.rad(downDegrees)
	return facing(vector.new(0, 50, 0), vector.new(0, -math.sin(radians), -math.cos(radians)))
end
-- No pitch gate: tilting through level never toggles the body, so its local shadow cannot pop.
local steady = true
for _, downDegrees in { -30, -1, 0, 1, 6, 9, 45, 80, 6, 0, -1, -30 } do
	body.apply(pitchedCamera(downDegrees))
	steady = steady and allAt(hiddenBody, 1) and allAt(keptVisible, 0) and allAt(alwaysHidden, 1)
end
expect(steady, "Body stays hidden and arms, arm cuffs and tools stay visible at every pitch")
body.setActive(true, true)
body.restore()
expect(allAt(hiddenBody, 0) and allAt(alwaysHidden, 0), "External-camera handoff restores the hidden body")
body.apply(pitchedCamera(45))
expect(allAt(hiddenBody, 0), "External camera never re-hides the body")
body.setActive(false)
body.apply(pitchedCamera(45))
expect(allAt(hiddenBody, 0), "Third person leaves the body visible")
body.setActive(true, false)
body.apply(nil)
expect(allAt(hiddenBody, 1) and allAt(keptVisible, 0), "Returning to first person hides the body again")
print(`PASS {count} camera visibility checks (offline; native visual QA required)`)
