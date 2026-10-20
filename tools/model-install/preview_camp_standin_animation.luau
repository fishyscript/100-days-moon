--!strict
-- Optional, bounded Play SERVER preview. Uses the real rig math and accepted-craft
-- timestamps for Parts, which FabricatorArmController intentionally ignores.
local PREVIEW_SECONDS = 120
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
assert(game.PlaceId == 114300851838412 and RunService:IsStudio() and RunService:IsRunning()
	and RunService:IsServer(), "Dev Play server only")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ArmRig = require(ReplicatedStorage.Shared.Modules.FabricatorArmRig)
local config = GameConfig.CRAFTING
local arm = config.ARM_ANIMATION
local map = Workspace:FindFirstChild(config.GAME_MAP_NAME)
local area = if map then map:FindFirstChild(config.CRAFT_AREA_NAME) else nil
local model = if area then area:FindFirstChild(config.FABRICATOR_NAME) else nil
assert(model and model:IsA("Model") and model:GetAttribute("CampMachineInstaller") == "CampMachines_2026_10_20_v3"
	and model:GetAttribute("InstallMode") == "standin", "Install camp stand-ins before Play")
assert(model:GetAttribute("CampStandinPreviewActive") == nil, "Preview already active; wait for its timeout or stop Play")
local frame = model:GetPivot()
type Saved = { part: BasePart, rest: CFrame, transparency: number, group: string, index: number, offset: CFrame, pulse: boolean }
local saved: { Saved } = {}
local records: { ArmRig.JointRecord } = {}
local seen: { [string]: boolean } = {}
for _, part in model:GetDescendants() do
	if not part:IsA("Part") then continue end
	local group = part:GetAttribute(arm.GROUP_ATTRIBUTE)
	if type(group) ~= "string" then continue end
	local parent, kind = part:GetAttribute(arm.PARENT_ATTRIBUTE), part:GetAttribute(arm.KIND_ATTRIBUTE)
	local axis = part:GetAttribute(arm.AXIS_ATTRIBUTE)
	local craft = part:GetAttribute(arm.CRAFT_VALUE_ATTRIBUTE)
	local minimum, maximum = part:GetAttribute(arm.MIN_ATTRIBUTE), part:GetAttribute(arm.MAX_ATTRIBUTE)
	local pivot = part:FindFirstChild(arm.PIVOT_ATTACHMENT_NAME)
	assert(part.Anchored and part:GetAttribute("StandIn") == true and pivot and pivot:IsA("Attachment"), "Invalid stand-in joint")
	assert(type(parent) == "string" and type(kind) == "string" and typeof(axis) == "Vector3"
		and type(craft) == "number" and type(minimum) == "number" and type(maximum) == "number", "Incomplete joint")
	if not seen[group] then
		seen[group] = true
		table.insert(records, { group = group, parent = parent, kind = kind :: ArmRig.Kind,
			axis = axis, craftValue = craft, limits = { min = minimum, max = maximum },
			pivot = frame:ToObjectSpace(pivot.WorldCFrame) })
	end
	table.insert(saved, { part = part, rest = part.CFrame, transparency = part.Transparency,
		group = group, index = 0, offset = CFrame.identity, pulse = kind == "pulse" })
end
assert(#records > 0, "No stand-in joints")
local rig, failure = ArmRig.Build(records)
assert(rig, failure)
for _, state in saved do
	state.index = rig.indexByGroup[state.group]
	state.offset = rig.joints[state.index].pivot:ToObjectSpace(frame:ToObjectSpace(state.rest))
end
local values, frames = ArmRig.CreatePose(rig), ArmRig.CreateFrames(rig)
local deadline = os.clock() + PREVIEW_SECONDS
local connection: RBXScriptConnection? = nil
local posed = false
local function restore(): ()
	if not posed then return end
	for _, state in saved do
		if state.part.Parent then
			state.part.CFrame, state.part.Transparency = state.rest, state.transparency
		end
	end
	posed = false
end
local function stop(): ()
	if connection then connection:Disconnect() end
	restore()
	model:SetAttribute("CampStandinPreviewActive", nil)
end
model:SetAttribute("CampStandinPreviewActive", true)
connection = RunService.Heartbeat:Connect(function(): ()
	local ok, message = pcall(function(): ()
		if os.clock() >= deadline or not model:IsDescendantOf(Workspace) then stop(); return end
		local started, seconds = model:GetAttribute(arm.STARTED_AT_ATTRIBUTE), model:GetAttribute(arm.SECONDS_ATTRIBUTE)
		if type(started) ~= "number" or type(seconds) ~= "number" then restore(); return end
		local elapsed = Workspace:GetServerTimeNow() - started
		if elapsed < 0 or elapsed >= seconds + arm.EXIT_SECONDS then restore(); return end
		-- Buffers and part offsets are allocated once, outside the frame callback.
		ArmRig.Sample(rig, elapsed, seconds, arm, values)
		ArmRig.EvaluatePose(rig, values, frames)
		posed = true
		for _, state in saved do
			assert(state.part:IsDescendantOf(model), "Stand-in hierarchy changed during preview")
			state.part.CFrame = frame * frames[state.index] * state.offset
			if state.pulse then state.part.Transparency = state.transparency + (1-state.transparency) * math.clamp(values[state.index], 0, 1) end
		end
	end)
	if not ok then stop(); warn(`Stand-in preview stopped: {tostring(message)}`) end
end)
return `Stand-in preview armed for {PREVIEW_SECONDS}s. Perform an accepted craft; stop Play to discard the preview.`
