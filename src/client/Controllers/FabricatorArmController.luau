--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldFeedbackConfig = require(ReplicatedStorage.Shared.Config.WorldFeedbackConfig)
local EffectPool = require(ReplicatedStorage.Shared.Modules.EffectPool)
local ArmRig = require(ReplicatedStorage.Shared.Modules.FabricatorArmRig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local CRAFTING = GameConfig.CRAFTING
local CONFIG = CRAFTING.ARM_ANIMATION
local COMPLETE = WorldFeedbackConfig.CRAFT_COMPLETE
local localPlayer = Players.LocalPlayer

type PartState = {
	part: MeshPart,
	-- Relative to the model pivot: map generation moves the camp after binding.
	restLocal: CFrame,
	transparency: number,
	groupIndex: number,
	offset: CFrame,
	pulse: boolean,
}
type RootState = {
	model: Model,
	frame: CFrame,
	rig: ArmRig.Rig?,
	values: ArmRig.Pose,
	frames: ArmRig.Frames,
	parts: { PartState },
	saved: { [MeshPart]: PartState },
	connections: { RBXScriptConnection },
	watched: { [Instance]: RBXScriptConnection },
	render: RBXScriptConnection?,
	rebuildQueued: boolean,
	startedAt: number,
	seconds: number,
	posed: boolean,
	-- The clip start this client saw begin live; its completion plays once.
	completeFor: number?,
}

local Controller = {}
local current: RootState? = nil
local initialized = false
local locateQueued = false

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function restore(state: RootState): ()
	if not state.posed then
		return
	end
	local frame = state.model:GetPivot()
	state.frame = frame
	for _, saved in state.parts do
		saved.part.CFrame = frame * saved.restLocal
		if saved.pulse then
			saved.part.Transparency = saved.transparency
		end
	end
	state.posed = false
end

local function stop(state: RootState): ()
	if state.render then
		state.render:Disconnect()
		state.render = nil
	end
	restore(state)
end

local function playCraftComplete(state: RootState): ()
	local hoverPart = state.model:FindFirstChild(CRAFTING.OUTPUT.HOVER_PART_NAME)
	if hoverPart == nil or not hoverPart:IsA("BasePart") then
		return
	end
	local position = hoverPart.Position
	SoundCues.playAt(COMPLETE.CUE, position)
	EffectPool.play(COMPLETE.EFFECT, CFrame.new(position))
	if localPlayer:GetAttribute(WorldFeedbackConfig.REDUCED_MOTION_ATTRIBUTE) ~= true then
		EffectPool.play(COMPLETE.FLASH_EFFECT, CFrame.new(position))
	end
end

local function render(state: RootState): boolean
	local elapsed = Workspace:GetServerTimeNow() - state.startedAt
	-- One comparison per frame; the effect plays once, when a watched clip's output is ready.
	if state.completeFor == state.startedAt and elapsed >= state.seconds then
		state.completeFor = nil
		if elapsed <= state.seconds + COMPLETE.MAX_LATE_SECONDS then
			playCraftComplete(state)
		end
	end
	if elapsed >= state.seconds + CONFIG.EXIT_SECONDS then
		stop(state)
		return false
	end
	local rig = state.rig
	local camera: Camera? = Workspace.CurrentCamera
	if rig == nil or camera == nil or elapsed < 0 then
		restore(state)
		return true
	end
	local delta = camera.CFrame.Position - state.frame.Position
	if delta:Dot(delta) > CONFIG.MAX_CAMERA_DISTANCE_STUDS ^ 2 then
		restore(state)
		return true
	end
	-- The rig/part arrays and offsets are built on descendant/attribute events.
	-- Only immutable CFrame/Vector3 results are produced by the active frame math.
	ArmRig.Sample(rig, elapsed, state.seconds, CONFIG, state.values)
	ArmRig.EvaluatePose(rig, state.values, state.frames)
	for _, saved in state.parts do
		saved.part.CFrame = state.frame * state.frames[saved.groupIndex] * saved.offset
		if saved.pulse then
			saved.part.Transparency = saved.transparency
				+ (1 - saved.transparency) * math.clamp(state.values[saved.groupIndex], 0, 1)
		end
	end
	state.posed = true
	return true
end

local function synchronize(state: RootState): ()
	stop(state)
	if state.rig == nil or state.rebuildQueued then
		return
	end
	state.frame = state.model:GetPivot()
	local startedAt = state.model:GetAttribute(CONFIG.STARTED_AT_ATTRIBUTE)
	local seconds = state.model:GetAttribute(CONFIG.SECONDS_ATTRIBUTE)
	if not finite(startedAt) or not finite(seconds) or (seconds :: number) <= 0 then
		return
	end
	state.startedAt = startedAt :: number
	state.seconds = seconds :: number
	if render(state) then
		state.render = RunService.RenderStepped:Connect(function(): ()
			render(state)
		end)
	end
end

local function readJoint(part: MeshPart, frame: CFrame): ArmRig.JointRecord?
	local group = part:GetAttribute(CONFIG.GROUP_ATTRIBUTE)
	local parent = part:GetAttribute(CONFIG.PARENT_ATTRIBUTE)
	local kind = part:GetAttribute(CONFIG.KIND_ATTRIBUTE)
	local axis = part:GetAttribute(CONFIG.AXIS_ATTRIBUTE)
	local craftValue = part:GetAttribute(CONFIG.CRAFT_VALUE_ATTRIBUTE)
	local minimum = part:GetAttribute(CONFIG.MIN_ATTRIBUTE)
	local maximum = part:GetAttribute(CONFIG.MAX_ATTRIBUTE)
	local pivot = part:FindFirstChild(CONFIG.PIVOT_ATTACHMENT_NAME)
	if
		not part.Anchored
		or type(group) ~= "string"
		or group == ""
		or type(parent) ~= "string"
		or (kind ~= "hinge" and kind ~= "yaw" and kind ~= "slide" and kind ~= "pulse")
		or typeof(axis) ~= "Vector3"
		or not finite(craftValue)
		or not finite(minimum)
		or not finite(maximum)
		or pivot == nil
		or not pivot:IsA("Attachment")
	then
		return nil
	end
	return {
		group = group,
		parent = parent,
		kind = kind :: ArmRig.Kind,
		pivot = frame:ToObjectSpace(pivot.WorldCFrame),
		axis = axis,
		craftValue = craftValue :: number,
		limits = { min = minimum :: number, max = maximum :: number },
	}
end

local function sameJoint(a: ArmRig.JointRecord, b: ArmRig.JointRecord): boolean
	if
		a.parent ~= b.parent
		or a.kind ~= b.kind
		or a.craftValue ~= b.craftValue
		or a.limits.min ~= b.limits.min
		or a.limits.max ~= b.limits.max
		or (a.axis - b.axis).Magnitude > 0.0001
	then
		return false
	end
	-- Equivalent attachments on different material parts can differ by float noise.
	local left, right = { a.pivot:GetComponents() }, { b.pivot:GetComponents() }
	for index, component in left do
		if math.abs(component - right[index]) > 0.0001 then
			return false
		end
	end
	return true
end

local rebuild: (RootState) -> ()

local function queueRebuild(state: RootState): ()
	if state.rebuildQueued or current ~= state then
		return
	end
	stop(state)
	state.rebuildQueued = true
	task.defer(function(): ()
		if current ~= state then
			return
		end
		state.rebuildQueued = false
		rebuild(state)
	end)
end

local function watch(state: RootState, descendant: Instance): ()
	if state.watched[descendant] then
		return
	end
	if descendant:IsA("MeshPart") then
		state.watched[descendant] = descendant.AttributeChanged:Connect(function(name: string): ()
			if
				name == CONFIG.GROUP_ATTRIBUTE
				or name == CONFIG.PARENT_ATTRIBUTE
				or name == CONFIG.KIND_ATTRIBUTE
				or name == CONFIG.AXIS_ATTRIBUTE
				or name == CONFIG.CRAFT_VALUE_ATTRIBUTE
				or name == CONFIG.MIN_ATTRIBUTE
				or name == CONFIG.MAX_ATTRIBUTE
			then
				queueRebuild(state)
			end
		end)
	elseif descendant:IsA("Attachment") and descendant.Name == CONFIG.PIVOT_ATTACHMENT_NAME then
		state.watched[descendant] = descendant:GetPropertyChangedSignal("CFrame"):Connect(function(): ()
			queueRebuild(state)
		end)
	end
end

rebuild = function(state: RootState): ()
	stop(state)
	state.rig = nil
	table.clear(state.parts)
	for instance, connection in state.watched do
		if not instance:IsDescendantOf(state.model) then
			connection:Disconnect()
			state.watched[instance] = nil
		end
	end
	for part in state.saved do
		if not part:IsDescendantOf(state.model) then
			state.saved[part] = nil
		end
	end
	state.frame = state.model:GetPivot()
	local records: { ArmRig.JointRecord } = {}
	local groups: { [string]: ArmRig.JointRecord } = {}
	local partGroups: { [MeshPart]: string } = {}
	local valid = true
	for _, descendant in state.model:GetDescendants() do
		watch(state, descendant)
		if not descendant:IsA("MeshPart") or descendant:GetAttribute(CONFIG.GROUP_ATTRIBUTE) == nil then
			continue
		end
		local record = readJoint(descendant, state.frame)
		if record == nil then
			valid = false
			continue
		end
		local existing = groups[record.group]
		if existing then
			valid = valid and sameJoint(existing, record)
		else
			groups[record.group] = record
			table.insert(records, record)
		end
		partGroups[descendant] = record.group
	end
	if not valid or #records == 0 then
		return
	end
	local rig = ArmRig.Build(records)
	if rig == nil then
		return
	end
	for part, group in partGroups do
		local index = rig.indexByGroup[group]
		local joint = rig.joints[index]
		local saved = state.saved[part]
		if saved == nil then
			saved = {
				part = part,
				restLocal = state.frame:ToObjectSpace(part.CFrame),
				transparency = part.Transparency,
				groupIndex = index,
				offset = CFrame.identity,
				pulse = joint.kind == "pulse",
			}
			state.saved[part] = saved
		end
		saved.groupIndex = index
		saved.offset = joint.pivot:ToObjectSpace(saved.restLocal)
		saved.pulse = joint.kind == "pulse"
		table.insert(state.parts, saved)
	end
	state.rig = rig
	state.values = ArmRig.CreatePose(rig)
	state.frames = ArmRig.CreateFrames(rig)
	synchronize(state)
end

local function unbind(): ()
	local state = current
	if state == nil then
		return
	end
	current = nil
	stop(state)
	for _, connection in state.connections do
		connection:Disconnect()
	end
	for _, connection in state.watched do
		connection:Disconnect()
	end
end

local locate: () -> ()

local function queueLocate(): ()
	if locateQueued then
		return
	end
	locateQueued = true
	task.defer(function(): ()
		locateQueued = false
		locate()
	end)
end

locate = function(): ()
	local map = Workspace:FindFirstChild(CRAFTING.GAME_MAP_NAME)
	local area = if map then map:FindFirstChild(CRAFTING.CRAFT_AREA_NAME) else nil
	local model = if area then area:FindFirstChild(CRAFTING.FABRICATOR_NAME) else nil
	if current and current.model == model then
		return
	end
	unbind()
	if model == nil or not model:IsA("Model") then
		return
	end
	local state: RootState = {
		model = model,
		frame = model:GetPivot(),
		rig = nil,
		values = {},
		frames = {},
		parts = {},
		saved = {},
		connections = {},
		watched = {},
		render = nil,
		rebuildQueued = false,
		startedAt = 0,
		seconds = 0,
		posed = false,
		completeFor = nil,
	}
	current = state
	table.insert(
		state.connections,
		model:GetAttributeChangedSignal(CONFIG.STARTED_AT_ATTRIBUTE):Connect(function(): ()
			-- Only a start that arrives as it happens is watched; values present on bind
			-- (late join, stream-in) and rebuilds never arm the completion.
			local startedAt = model:GetAttribute(CONFIG.STARTED_AT_ATTRIBUTE)
			state.completeFor = if finite(startedAt)
					and math.abs(Workspace:GetServerTimeNow() - (startedAt :: number))
						<= COMPLETE.LIVE_START_WINDOW_SECONDS
				then startedAt :: number
				else nil
			synchronize(state)
		end)
	)
	table.insert(
		state.connections,
		model:GetAttributeChangedSignal(CONFIG.SECONDS_ATTRIBUTE):Connect(function(): ()
			synchronize(state)
		end)
	)
	table.insert(
		state.connections,
		model.DescendantAdded:Connect(function(descendant: Instance): ()
			if descendant:IsA("MeshPart") or descendant.Name == CONFIG.PIVOT_ATTACHMENT_NAME then
				queueRebuild(state)
			end
		end)
	)
	table.insert(
		state.connections,
		model.DescendantRemoving:Connect(function(descendant: Instance): ()
			if descendant:IsA("MeshPart") or descendant.Name == CONFIG.PIVOT_ATTACHMENT_NAME then
				queueRebuild(state)
			end
		end)
	)
	table.insert(
		state.connections,
		model.AncestryChanged:Connect(function(): ()
			if not model:IsDescendantOf(Workspace) then
				unbind()
				queueLocate()
			end
		end)
	)
	rebuild(state)
end

function Controller.Init(): ()
	if initialized then
		return
	end
	initialized = true
	-- Observe arrivals/replacements without yielding the client bootstrap or
	-- polling a map that has not streamed in yet.
	local function hierarchyChanged(instance: Instance): ()
		if
			instance.Name == CRAFTING.GAME_MAP_NAME
			or instance.Name == CRAFTING.CRAFT_AREA_NAME
			or instance.Name == CRAFTING.FABRICATOR_NAME
		then
			queueLocate()
		end
	end
	Workspace.DescendantAdded:Connect(hierarchyChanged)
	Workspace.DescendantRemoving:Connect(hierarchyChanged)
	locate()
end

return Controller
