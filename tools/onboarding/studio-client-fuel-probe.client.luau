--!strict
-- Temporary ordinary client-script probe; camera/character are scripted, carry uses the real controller and packets.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true then
	return
end
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local player = Players.LocalPlayer
local Interaction = require(script.Parent.Controllers.InteractionController)

local function run(): any
	local character = assert(player.Character)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local intake = workspace.GameMap:FindFirstChild("FuelIntake") :: BasePart
	local item: BasePart? = nil
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if
			candidate:IsA("BasePart")
			and candidate:GetAttribute("StoredKind") == "EnemyCorpse"
			and candidate:GetAttribute("State") == "World"
		then
			item = candidate
			break
		end
	end
	local corpse = assert(item, "No corpse available")
	local camera = assert(workspace.CurrentCamera)
	local originalType, originalFrame = camera.CameraType, camera.CFrame
	local outward = intake.CFrame.LookVector
	local desired = corpse.Position
	local cameraDistance = 8
	local function pointCamera()
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(desired + outward * cameraDistance, desired)
	end
	character:PivotTo(CFrame.lookAt(corpse.Position + outward * 4 + Vector3.yAxis * 3, corpse.Position))
	root.AssemblyLinearVelocity = Vector3.zero
	RunService:BindToRenderStep("ClientFuelProbeCamera", Enum.RenderPriority.Last.Value + 1, pointCamera)
	pointCamera()
	task.wait(0.2)
	Interaction._requestBeginDrag(corpse, true, corpse.Position)
	local deadline = os.clock() + 2
	repeat
		task.wait(0.05)
	until Interaction.GetDraggedWorldItem() == corpse or os.clock() > deadline
	local result: any = {
		accepted = Interaction.GetDraggedWorldItem() == corpse,
		samples = {},
		oxygenBefore = player:GetAttribute("Oxygen"),
	}
	if result.accepted then
		cameraDistance = 6
		local target = intake.Position + outward * 5
		local initial = corpse.Position
		local carryY = math.max(initial.Y + 2, intake.Position.Y + 1)
		local sideZ = if initial.Z >= 0 then math.max(initial.Z, 14) else math.min(initial.Z, -14)
		-- Walk around the solid generator, never script a shortcut through its body.
		for _, waypoint in {
			Vector3.new(initial.X, carryY, initial.Z),
			Vector3.new(initial.X, carryY, sideZ),
			Vector3.new(target.X, carryY, sideZ),
			Vector3.new(target.X, carryY, target.Z),
			target,
		} do
			local from = desired
			local steps = math.max(1, math.ceil((from - waypoint).Magnitude / 1.5))
			for index = 1, steps do
				desired = from:Lerp(waypoint, index / steps)
				local position = desired + outward * 4 + Vector3.yAxis * 1.5
				character:PivotTo(CFrame.lookAt(position, desired))
				root.AssemblyLinearVelocity = Vector3.zero
				task.wait(0.08)
			end
		end
		for index = 0, 14 do
			if not corpse:IsDescendantOf(workspace) then
				break
			end
			desired = intake.Position + outward * (5 - index * 0.5)
			task.wait(0.1)
			table.insert(
				result.samples,
				{ target = tostring(desired), actual = tostring(corpse.Position), state = corpse:GetAttribute("State") }
			)
		end
		Interaction._requestEndDrag()
		task.wait(0.3)
	end
	result.consumed = not corpse:IsDescendantOf(workspace)
	result.oxygenAfter = player:GetAttribute("Oxygen")
	result.phase = workspace:GetAttribute("RunOpeningPhase")
	result.level = workspace.GameMap.GeneratorMarker:GetAttribute("Level")
	RunService:UnbindFromRenderStep("ClientFuelProbeCamera")
	camera.CameraType, camera.CFrame = originalType, originalFrame
	return result
end

player:GetAttributeChangedSignal("ClientFuelProbeCommand"):Connect(function()
	local ok, result = xpcall(run, debug.traceback)
	if not ok then
		RunService:UnbindFromRenderStep("ClientFuelProbeCamera")
		if workspace.CurrentCamera then
			workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		end
	end
	player:SetAttribute("ClientFuelProbeResult", HttpService:JSONEncode({ ok = ok, result = result }))
end)
player:SetAttribute("ClientFuelProbeReady", true)
