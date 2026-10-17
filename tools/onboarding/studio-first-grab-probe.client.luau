--!strict
-- Temporary ordinary client-script QA. No corpse teleport or preparatory lift:
-- both first and second grabs use the controller, its prediction, and real packets.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true then
	return
end
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local player = Players.LocalPlayer
local Interaction = require(script.Parent.Controllers.InteractionController)

local function vector(point: Vector3): { number }
	return { point.X, point.Y, point.Z }
end

local function run(): any
	local character = assert(player.Character)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local intake = workspace.GameMap:FindFirstChild("FuelIntake") :: BasePart
	local collision = workspace.GameMap:FindFirstChild("GeneratorCollision") :: BasePart
	local corpse: BasePart? = nil
	local nearest = math.huge
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if
			candidate:IsA("BasePart")
			and candidate:GetAttribute("StoredKind") == "EnemyCorpse"
			and candidate:GetAttribute("State") == "World"
			and candidate:GetAttribute("Revision") == 0
		then
			local distance = (candidate.Position - intake.Position).Magnitude
			if distance < nearest then
				nearest, corpse = distance, candidate
			end
		end
	end
	local item = assert(corpse, "No never-grabbed corpse available")
	local keepPickupHeight = player:GetAttribute("FirstGrabProbeKeepPickupHeight") == true
	local result: any = { item = item:GetFullName(), keepPickupHeight = keepPickupHeight, attempts = {} }
	local camera = assert(workspace.CurrentCamera)
	local originalType, originalFrame = camera.CameraType, camera.CFrame
	local outward = intake.CFrame.LookVector
	local desired = item.Position
	local cameraDistance = 8
	local function pointCamera()
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(desired + outward * cameraDistance, desired)
	end
	RunService:BindToRenderStep("FirstGrabProbeCamera", Enum.RenderPriority.Last.Value + 1, pointCamera)
	for attempt = 1, 2 do
		if not item:IsDescendantOf(workspace) then
			break
		end
		cameraDistance = 8
		desired = item.Position
		character:PivotTo(CFrame.lookAt(desired + outward * 4 + Vector3.yAxis * 3, desired))
		root.AssemblyLinearVelocity = Vector3.zero
		pointCamera()
		task.wait(0.2)
		local data: any = {
			attempt = attempt,
			before = vector(item.Position),
			revisionBefore = item:GetAttribute("Revision"),
			samples = {},
		}
		Interaction._requestBeginDrag(item, true, item.Position)
		local deadline = os.clock() + 2
		repeat
			task.wait(0.05)
		until Interaction.GetDraggedWorldItem() == item or not item:IsDescendantOf(workspace) or os.clock() > deadline
		local consumedOnPickup = not item:IsDescendantOf(workspace)
		data.accepted = Interaction.GetDraggedWorldItem() == item or consumedOnPickup
		if consumedOnPickup then
			data.consumed = true
			data.consumedOnPickup = true
			data.phase = workspace:GetAttribute("RunOpeningPhase")
			data.level = workspace.GameMap.GeneratorMarker:GetAttribute("Level")
			table.insert(result.attempts, data)
			break
		end
		if not data.accepted then
			table.insert(result.attempts, data)
			break
		end
		cameraDistance = 6
		data.poseAfterAcceptance = vector(item.Position)
		local initial = desired
		local localInitial = collision.CFrame:PointToObjectSpace(initial)
		local carryY = if keepPickupHeight
			then localInitial.Y
			else collision.CFrame:PointToObjectSpace(Vector3.new(initial.X, intake.Position.Y, initial.Z)).Y
		local sideX = if localInitial.X >= 0 then collision.Size.X * 0.5 + 10 else -collision.Size.X * 0.5 - 10
		local frontZ = -collision.Size.Z * 0.5 - 10
		-- The low-aim variant keeps the original pickup height around the body;
		-- neither variant directly lifts or repositions the corpse.
		for _, localWaypoint in
			{
				Vector3.new(sideX, carryY, localInitial.Z),
				Vector3.new(sideX, carryY, frontZ),
				Vector3.new(0, carryY, frontZ),
			}
		do
			local waypoint = collision.CFrame:PointToWorldSpace(localWaypoint)
			local from = desired
			local steps = math.max(1, math.ceil((from - waypoint).Magnitude / 1.5))
			for index = 1, steps do
				if not item:IsDescendantOf(workspace) then
					break
				end
				desired = from:Lerp(waypoint, index / steps)
				local position = desired + outward * 4 + Vector3.yAxis * 2.5
				character:PivotTo(CFrame.lookAt(position, desired))
				root.AssemblyLinearVelocity = Vector3.zero
				task.wait(0.08)
			end
		end
		local target = intake.Position
		local front = target + outward * (intake.Size.Z * 0.5 + 4)
		local from = desired
		for index = 1, 8 do
			desired = from:Lerp(front, index / 8)
			character:PivotTo(CFrame.lookAt(desired + outward * 4 + Vector3.yAxis * 2.5, desired))
			root.AssemblyLinearVelocity = Vector3.zero
			task.wait(0.08)
		end
		for index = 0, 14 do
			if not item:IsDescendantOf(workspace) then
				break
			end
			desired = target + outward * (intake.Size.Z * 0.5 + 4 - index * 0.5)
			task.wait(0.1)
			table.insert(data.samples, {
				target = vector(desired),
				actual = vector(item.Position),
				state = item:GetAttribute("State"),
			})
		end
		Interaction._requestEndDrag()
		task.wait(1)
		data.consumed = not item:IsDescendantOf(workspace)
		data.after = vector(item.Position)
		data.phase = workspace:GetAttribute("RunOpeningPhase")
		data.level = workspace.GameMap.GeneratorMarker:GetAttribute("Level")
		table.insert(result.attempts, data)
		if data.consumed then
			break
		end
	end
	RunService:UnbindFromRenderStep("FirstGrabProbeCamera")
	camera.CameraType, camera.CFrame = originalType, originalFrame
	return result
end

player:GetAttributeChangedSignal("FirstGrabProbeCommand"):Connect(function()
	local ok, result = xpcall(run, debug.traceback)
	if not ok then
		RunService:UnbindFromRenderStep("FirstGrabProbeCamera")
		if workspace.CurrentCamera then
			workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		end
	end
	player:SetAttribute("FirstGrabProbeResult", HttpService:JSONEncode({ ok = ok, result = result }))
end)
player:SetAttribute("FirstGrabProbeReady", true)
