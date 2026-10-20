--!strict

export type Kind = "hinge" | "yaw" | "slide" | "pulse"
export type Phase = "rest" | "enter" | "work" | "exit"
export type JointRecord = {
	group: string,
	parent: string,
	pivot: CFrame,
	axis: Vector3,
	kind: Kind,
	limits: { min: number, max: number },
	craftValue: number,
}
export type Joint = {
	group: string,
	parentIndex: number,
	pivot: CFrame,
	relativePivot: CFrame,
	axis: Vector3,
	kind: Kind,
	min: number,
	max: number,
	craftValue: number,
	finger: boolean,
}
export type Rig = {
	joints: { Joint },
	indexByGroup: { [string]: number },
}
export type Easing = { Style: Enum.EasingStyle, Direction: Enum.EasingDirection }
export type ClipConfig = {
	ENTER_SECONDS: number,
	EXIT_SECONDS: number,
	ENTER_EASING: Easing,
	EXIT_EASING: Easing,
	WORK_OSCILLATION_DEGREES: number,
	WORK_OSCILLATION_HZ: number,
	FINGER_CLOSE_DEGREES: number,
	PRINT_HEAD_SWEEP_STUDS: number,
	PRINT_HEAD_SWEEP_HZ: number,
	PULSE_HZ: number,
}
export type Pose = { number }
export type Frames = { CFrame }

local ArmRig = {}

local function finite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

function ArmRig.Build(records: { JointRecord }): (Rig?, string?)
	local byGroup: { [string]: JointRecord } = {}
	for _, record in records do
		if record.group == "" or byGroup[record.group] ~= nil then
			return nil, "Empty or duplicate group"
		end
		if
			not finite(record.craftValue)
			or not finite(record.limits.min)
			or not finite(record.limits.max)
			or record.limits.min > 0
			or record.limits.max < 0
			or not finite(record.axis.Magnitude)
			or math.abs(record.axis.Magnitude - 1) > 0.0001
		then
			return nil, "Invalid joint values, axis or rest limits"
		end
		if record.kind ~= "hinge" and record.kind ~= "yaw" and record.kind ~= "slide" and record.kind ~= "pulse" then
			return nil, "Invalid joint kind"
		end
		local components = { record.pivot:GetComponents() }
		for _, component in components do
			if not finite(component) then
				return nil, "Invalid rest pivot"
			end
		end
		byGroup[record.group] = record
	end
	local joints: { Joint } = table.create(#records)
	local indexByGroup: { [string]: number } = {}
	while #joints < #records do
		local previousCount = #joints
		for _, record in records do
			if indexByGroup[record.group] ~= nil then
				continue
			end
			local parentIndex = if record.parent == "" then 0 else indexByGroup[record.parent]
			if parentIndex == nil then
				continue
			end
			table.insert(joints, {
				group = record.group,
				parentIndex = parentIndex,
				pivot = record.pivot,
				relativePivot = if parentIndex == 0
					then record.pivot
					else joints[parentIndex].pivot:ToObjectSpace(record.pivot),
				axis = record.axis,
				kind = record.kind,
				min = record.limits.min,
				max = record.limits.max,
				craftValue = math.clamp(record.craftValue, record.limits.min, record.limits.max),
				finger = string.find(string.lower(record.group), "finger", 1, true) ~= nil,
			})
			indexByGroup[record.group] = #joints
		end
		if #joints == previousCount then
			return nil, "Missing parent or joint cycle"
		end
	end
	return { joints = joints, indexByGroup = indexByGroup }, nil
end

function ArmRig.CreatePose(rig: Rig): Pose
	return table.create(#rig.joints, 0)
end

function ArmRig.CreateFrames(rig: Rig): Frames
	local frames: Frames = table.create(#rig.joints)
	for index, joint in rig.joints do
		frames[index] = joint.pivot
	end
	return frames
end

function ArmRig.Blend(rig: Rig, alpha: number, values: Pose): ()
	local weight = if finite(alpha) then math.clamp(alpha, 0, 1) else 0
	for index, joint in rig.joints do
		values[index] = joint.craftValue * weight
	end
end

function ArmRig.EvaluatePose(rig: Rig, values: Pose, frames: Frames): ()
	-- Buffers are caller-owned. CFrame/Vector3 arithmetic necessarily produces
	-- immutable engine values; no Lua tables, closures or Instances are allocated.
	for index, joint in rig.joints do
		local raw = values[index]
		local value = if raw and finite(raw) then math.clamp(raw, joint.min, joint.max) else 0
		local parentAtRest = joint.parentIndex == 0 or frames[joint.parentIndex] == rig.joints[joint.parentIndex].pivot
		local base = if parentAtRest then joint.pivot else frames[joint.parentIndex] * joint.relativePivot
		if value == 0 or joint.kind == "pulse" then
			frames[index] = base
		elseif joint.kind == "slide" then
			frames[index] = base * CFrame.new(joint.axis * value)
		else
			frames[index] = base * CFrame.fromAxisAngle(joint.axis, math.rad(value))
		end
	end
end

local function easeIn(alpha: number, style: Enum.EasingStyle): number
	local name = style.Name
	if name == "Linear" then
		return alpha
	elseif name == "Sine" then
		return 1 - math.cos(alpha * math.pi / 2)
	elseif name == "Quad" then
		return alpha * alpha
	elseif name == "Cubic" then
		return alpha ^ 3
	elseif name == "Quart" then
		return alpha ^ 4
	elseif name == "Quint" then
		return alpha ^ 5
	end
	error(`Unsupported fabricator easing style: {name}`)
end

local function ease(alpha: number, easing: Easing): number
	local direction = easing.Direction.Name
	if direction == "In" then
		return easeIn(alpha, easing.Style)
	elseif direction == "Out" then
		return 1 - easeIn(1 - alpha, easing.Style)
	elseif alpha < 0.5 then
		return easeIn(alpha * 2, easing.Style) / 2
	end
	return 1 - easeIn((1 - alpha) * 2, easing.Style) / 2
end

local function workValue(joint: Joint, elapsed: number, config: ClipConfig): number
	local value = joint.craftValue
	if joint.kind == "pulse" then
		value *= (1 + math.cos(elapsed * math.pi * 2 * config.PULSE_HZ)) / 2
	elseif joint.kind == "slide" then
		value += config.PRINT_HEAD_SWEEP_STUDS * math.sin(elapsed * math.pi * 2 * config.PRINT_HEAD_SWEEP_HZ)
	elseif joint.finger then
		local direction = if value < 0 then -1 else 1
		value += direction * config.FINGER_CLOSE_DEGREES * (1 - math.cos(
			elapsed * math.pi * 2 * config.WORK_OSCILLATION_HZ
		)) / 2
	else
		value += config.WORK_OSCILLATION_DEGREES * math.sin(elapsed * math.pi * 2 * config.WORK_OSCILLATION_HZ)
	end
	return math.clamp(value, joint.min, joint.max)
end

-- `seconds` is the server's reveal duration, including entry. Exit follows it.
-- Samples depend only on elapsed time, never on the previous frame or clip.
function ArmRig.Sample(rig: Rig, elapsed: number, seconds: number, config: ClipConfig, values: Pose): Phase
	local exitSeconds = math.max(0, config.EXIT_SECONDS)
	if
		not finite(elapsed)
		or not finite(seconds)
		or seconds <= 0
		or elapsed < 0
		or elapsed >= seconds + exitSeconds
	then
		ArmRig.Blend(rig, 0, values)
		return "rest"
	end
	local enterSeconds = math.clamp(config.ENTER_SECONDS, 0, seconds)
	if elapsed < enterSeconds then
		ArmRig.Blend(rig, ease(elapsed / enterSeconds, config.ENTER_EASING), values)
		return "enter"
	end
	local workElapsed = math.min(elapsed, seconds) - enterSeconds
	local exiting = elapsed >= seconds
	local weight = if exiting then 1 - ease((elapsed - seconds) / exitSeconds, config.EXIT_EASING) else 1
	for index, joint in rig.joints do
		-- Freeze the final working pose during exit so neither joint motion nor
		-- lights jump when the reveal ends.
		values[index] = workValue(joint, workElapsed, config) * weight
	end
	return if exiting then "exit" else "work"
end

return ArmRig
