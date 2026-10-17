--!strict
-- Temporary ordinary-script QA helper. Copy beside OnboardingPlayProbe and remove
-- the mapped copy after Play. Uses the real drag API without repositioning corpses.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Config = require(game.ReplicatedStorage.Shared.Config.GameConfig)
local Systems = game.ServerScriptService.Server.Systems
local WorldItems = require(Systems.WorldItemSystem)
local Shield = require(Systems.ShieldGenerator)

type Request = { [string]: any }
local Probes = {}
local trace: { Request } = {}
local traceOriginalUpdate: any = nil

local function vector(value: Vector3): { number }
	return { value.X, value.Y, value.Z }
end

local function getIntake(): BasePart
	local map = assert(Workspace:FindFirstChild("GameMap"))
	local intake = map:FindFirstChild(Config.GENERATOR.FUEL_INTAKE.NAME)
	assert(intake and intake:IsA("BasePart"), "Fuel intake missing")
	return intake
end

local function summary(item: BasePart, intake: BasePart): Request
	local include = OverlapParams.new()
	include.FilterType = Enum.RaycastFilterType.Include
	include.FilterDescendantsInstances = { item }
	local model = item:FindFirstAncestorOfClass("Model")
	local data: Request = {
		position = vector(item.Position),
		size = vector(item.Size),
		intakeLocal = vector(intake.CFrame:PointToObjectSpace(item.Position)),
		canQuery = item.CanQuery,
		state = item:GetAttribute("State"),
		inWorkspace = item:IsDescendantOf(Workspace),
		handleOverlap = #Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, include),
		modelOverlaps = {},
	}
	if model then
		include.FilterDescendantsInstances = { model }
		for _, part in Workspace:GetPartBoundsInBox(intake.CFrame, intake.Size, include) do
			table.insert(data.modelOverlaps, part.Name)
		end
	end
	return data
end

function Probes.IsAction(action: string): boolean
	return action == "FuelDrag" or action == "FuelTraceArm" or action == "FuelTrace"
end

local function armTrace(): Request
	if traceOriginalUpdate then
		WorldItems.UpdateDrag = traceOriginalUpdate
	end
	trace = {}
	local original = WorldItems.UpdateDrag
	traceOriginalUpdate = original
	WorldItems.UpdateDrag = function(player: Player, revision: number, position: Vector3, bypassRateLimit: boolean?)
		local item = WorldItems.GetDraggedItem(player)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local sample: Request? = nil
		if item and root and root:IsA("BasePart") and #trace < 140 then
			local filters: { Instance } = { assert(WorldItems.GetItemRoot(item)) }
			if character then
				table.insert(filters, character)
			end
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = filters
			params.RespectCanCollide = true
			local ray = Workspace:Raycast(root.Position, position - root.Position, params)
			local block = if (position - item.Position).Magnitude > 0
				then Workspace:Blockcast(item.CFrame, item.Size, position - item.Position, params)
				else nil
			local overlaps = OverlapParams.new()
			overlaps.FilterType = Enum.RaycastFilterType.Exclude
			overlaps.FilterDescendantsInstances = filters
			overlaps.RespectCanCollide = true
			local blockers = {}
			for _, part in
				Workspace:GetPartBoundsInBox(CFrame.new(position) * item.CFrame.Rotation, item.Size, overlaps)
			do
				table.insert(blockers, part:GetFullName())
			end
			sample = {
				at = Workspace:GetServerTimeNow(),
				before = vector(item.Position),
				requested = vector(position),
				player = vector(root.Position),
				revision = revision,
				itemRevision = item:GetAttribute("Revision"),
				bypass = bypassRateLimit == true,
				rayHit = if ray then ray.Instance:GetFullName() else nil,
				rayDistance = if ray then ray.Distance else nil,
				blockHit = if block then block.Instance:GetFullName() else nil,
				blockDistance = if block then block.Distance else nil,
				requestedOverlaps = blockers,
			}
		end
		original(player, revision, position, bypassRateLimit)
		if sample and item then
			sample.after = vector(item.Position)
			sample.state = item:GetAttribute("State")
			table.insert(trace, sample)
		end
	end
	task.delay(60, function()
		if traceOriginalUpdate == original then
			WorldItems.UpdateDrag = original
			traceOriginalUpdate = nil
		end
	end)
	return { armed = true }
end

function Probes.Handle(action: string, request: Request, player: Player): Request
	assert(RunService:IsStudio() and Workspace:GetAttribute("OnboardingPlayProbeEnabled") == true)
	if action == "FuelTraceArm" then
		return armTrace()
	elseif action == "FuelTrace" then
		return { samples = trace }
	end
	local intake = getIntake()
	local character = assert(player.Character)
	local root = character:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), "Character root missing")
	local approach = request.approach or "Front"
	assert(approach == "Front" or approach == "Back" or approach == "Left" or approach == "Right")
	local height = if type(request.height) == "number" then request.height else 0
	local collision = assert(intake.Parent):FindFirstChild(Config.GENERATOR.COLLISION.NAME)
	assert(collision and collision:IsA("BasePart"), "Generator collision missing")
	local corpse: BasePart? = nil
	local distance = math.huge
	for _, candidate in CollectionService:GetTagged("WorldItem") do
		if
			candidate:IsA("BasePart")
			and (
				candidate:GetAttribute("OpeningRequiredFuel") == true
				or (request.anyCorpse == true and candidate:GetAttribute("StoredKind") == "EnemyCorpse")
			)
		then
			local candidateDistance = (candidate.Position - intake.Position).Magnitude
			if candidateDistance < distance and candidate:GetAttribute("State") == "World" then
				distance, corpse = candidateDistance, candidate
			end
		end
	end
	local item = assert(corpse, "No available opening corpse")
	local result: Request = {
		before = summary(item, intake),
		fuelBefore = Shield.GetFuelPercent(),
		levelBefore = Shield.GetLevel(),
		blocked = Shield.IsFuelIntakeBlocked(),
		phase = Workspace:GetAttribute(Config.RUN_OPENING.ATTRIBUTES.PHASE),
		approach = approach,
		height = height,
		trace = {},
	}
	-- Character movement is test-controlled; every corpse move is an ordinary,
	-- range/ownership/collision-validated drag update, including intake delivery.
	local origin = item.Position + Vector3.new(0, 3, 3)
	character:PivotTo(CFrame.lookAt(origin, item.Position))
	root.AssemblyLinearVelocity = Vector3.zero
	local accepted, revision, reason = WorldItems.TryBeginDrag(player, item)
	result.accepted, result.reason = accepted, reason
	if not accepted then
		return result
	end
	local faceFrame = intake.CFrame
	local faceHalfExtent = intake.Size.Z * 0.5
	local outward = -Vector3.zAxis
	if approach ~= "Front" then
		faceFrame = collision.CFrame
		outward = if approach == "Back"
			then Vector3.zAxis
			elseif approach == "Left" then -Vector3.xAxis
			else Vector3.xAxis
		faceHalfExtent = if approach == "Back" then collision.Size.Z * 0.5 else collision.Size.X * 0.5
	end
	local heightOffset = intake.Position.Y - faceFrame.Position.Y + height
	local outside = faceFrame:PointToWorldSpace(outward * (faceHalfExtent + 8))
	outside = Vector3.new(outside.X, origin.Y, outside.Z)
	local carryHeight = math.max(origin.Y + 3, collision.Position.Y + collision.Size.Y * 0.5 + 4)
	-- Lift by ordinary drag before relocating the test character around camp, so
	-- its route cannot accidentally feed the front intake while testing another face.
	WorldItems.UpdateDrag(player, revision, Vector3.new(item.Position.X, carryHeight, item.Position.Z), true)
	task.wait(0.08)
	local steps = math.max(1, math.ceil((outside - origin).Magnitude / 2))
	for step = 1, steps do
		local position = origin:Lerp(outside, step / steps)
		character:PivotTo(CFrame.lookAt(position, Vector3.new(intake.Position.X, position.Y, intake.Position.Z)))
		root.AssemblyLinearVelocity = Vector3.zero
		local target = Vector3.new(position.X, carryHeight, position.Z)
		WorldItems.UpdateDrag(player, revision, target, true)
		task.wait(0.05)
	end
	local finalTarget: Vector3? = nil
	for step = 0, 12 do
		if not item:IsDescendantOf(Workspace) then
			break
		end
		local localPoint = outward * (faceHalfExtent + 5 - step * 0.5) + Vector3.yAxis * heightOffset
		local target = faceFrame:PointToWorldSpace(localPoint)
		finalTarget = target
		WorldItems.UpdateDrag(player, revision, target, true)
		local sample = summary(item, intake)
		sample.requested = vector(target)
		table.insert(result.trace, sample)
		task.wait(0.08)
	end
	if WorldItems.GetDraggedItem(player) == item then
		-- Preserve the requested face and height. Snapping the final packet to the
		-- intake center would incorrectly turn a failed high/side attempt into a pass.
		WorldItems.EndDrag(player, revision, finalTarget)
	end
	task.wait(0.2)
	result.after = summary(item, intake)
	result.fuelAfter = Shield.GetFuelPercent()
	result.levelAfter = Shield.GetLevel()
	result.consumed = not item:IsDescendantOf(Workspace)
	return result
end

return table.freeze(Probes)
