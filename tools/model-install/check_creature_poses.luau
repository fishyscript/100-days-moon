--!strict
-- Edit-mode check of an installed creature template (the Burrower) against Blender, through the
-- Studio MCP. Run the generated copy (tools/model-install/out/check_<body>_poses.generated.luau
-- from `build_creature_export.py <body> --pose-check`) after install_creature.luau.
--
-- Clones the template into Workspace with its root part anchored, plays each uploaded clip at a
-- sampled time with Animator:StepAnimations, and compares every part with Blender's posed part
-- (anims/pose-reference.json, converted to Roblox axes): both as the engine places the parts and
-- as the Motor6D rule computes them from each joint's Transform. Then reads each clip's markers
-- back from the uploaded KeyframeSequence. The clone is destroyed afterwards; nothing is saved.

local HttpService = game:GetService("HttpService")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

type PartPose = { r: { number }, t: { number } }
type Pose = { clip: string, animationId: string, time: number, parts: { [string]: PartPose } }
type Marker = { clip: string, animationId: string, name: string, time: number }
type Data = { placeId: number, folder: { string }, name: string, poses: { Pose }, markers: { Marker } }

-- stylua: ignore
local data: Data = HttpService:JSONDecode(__CHECK_DATA__) :: Data

assert(game.PlaceId == data.placeId, "Dev place only")
assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")

local parent: Instance = ServerStorage
for _, name in data.folder do
	local child = parent:FindFirstChild(name)
	assert(child, `{parent:GetFullName()}.{name} is missing`)
	parent = child
end
local template = parent:FindFirstChild(data.name)
assert(template and template:IsA("Model"), `{data.name} template is missing; run the installer first`)

local clone = template:Clone()
clone.Name = `{data.name}_PoseCheck`
local root = clone.PrimaryPart :: BasePart
root.Anchored = true
clone.Parent = Workspace

local rest: { [string]: CFrame } = {}
local motors: { [BasePart]: Motor6D } = {}
for _, item in clone:GetDescendants() do
	if item:IsA("BasePart") then
		rest[item.Name] = item.CFrame
	elseif item:IsA("Motor6D") then
		motors[item.Part1 :: BasePart] = item
	end
end
local animator = (clone:FindFirstChildOfClass("Humanoid") :: Humanoid):FindFirstChildOfClass("Animator") :: Animator

-- Part CFrames from the Motor6D rule: part1 = part0 * C0 * Transform * C1:Inverse().
local function viaJoints(): { [string]: CFrame }
	local placed: { [BasePart]: CFrame } = { [root] = root.CFrame }
	local result: { [string]: CFrame } = {}
	local function place(part: BasePart): CFrame
		local known = placed[part]
		if known then
			return known
		end
		local motor = motors[part]
		assert(motor, `{part.Name} has no Motor6D`)
		local cf = place(motor.Part0 :: BasePart) * motor.C0 * motor.Transform * motor.C1:Inverse()
		placed[part] = cf
		return cf
	end
	for part in motors do
		result[part.Name] = place(part)
	end
	return result
end

local function angleBetween(a: CFrame, b: CFrame): number
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.deg(math.abs(angle))
end

local lines: { string } = {}
local ok, problem = pcall(function()
	for _, pose in data.poses do
		local animation = Instance.new("Animation")
		animation.AnimationId = `rbxassetid://{pose.animationId}`
		local track = animator:LoadAnimation(animation)
		local deadline = os.clock() + 15
		while track.Length == 0 do -- the asset loads asynchronously
			assert(os.clock() < deadline, `{pose.clip} ({pose.animationId}) did not load`)
			task.wait(0.1)
		end
		track:Play(0, 1, 0)
		track.TimePosition = pose.time
		animator:StepAnimations(0)
		local joints = viaJoints()
		local worstEngine, worstJoint, worstMove, worstName = 0, 0, 0, ""
		for name, want in pose.parts do
			local r = want.r
			local g = CFrame.new(want.t[1], want.t[2], want.t[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
			local expected = g * rest[name]
			local part = clone:FindFirstChild(name) :: BasePart
			local engine = angleBetween(expected, part.CFrame)
			local move = (part.Position - expected.Position).Magnitude
			local joint = angleBetween(expected, joints[name]) + (joints[name].Position - expected.Position).Magnitude
			if engine > worstEngine then
				worstEngine, worstName = engine, name
			end
			worstMove = math.max(worstMove, move)
			worstJoint = math.max(worstJoint, joint)
		end
		table.insert(
			lines,
			string.format(
				"%s t=%.3f: engine %.3f deg (%s) / %.4f studs; Motor6D rule %.4f (deg + studs)",
				pose.clip,
				pose.time,
				worstEngine,
				worstName,
				worstMove,
				worstJoint
			)
		)
		track:Stop(0)
		animator:StepAnimations(0)
		track:Destroy()
		animation:Destroy()
	end
end)
clone:Destroy()
if not ok then
	error(problem, 0)
end

for _, marker in data.markers do
	local sequence = KeyframeSequenceProvider:GetKeyframeSequenceAsync(`rbxassetid://{marker.animationId}`)
	local found: number? = nil
	for _, item in sequence:GetDescendants() do
		if item:IsA("KeyframeMarker") and item.Name == marker.name then
			found = (item.Parent :: Keyframe).Time
		end
	end
	table.insert(
		lines,
		if found
			then string.format("%s marker %s at %.3f s (authored %.3f)", marker.clip, marker.name, found, marker.time)
			else `{marker.clip} marker {marker.name} MISSING`
	)
end
local report = table.concat(lines, "\n")
print(`[PoseCheck] {data.name}\n{report}`) -- also in the output log, in case the MCP call times out
return report
