--!strict

-- Rebuilds the Index's display models so their meshes draw at the right size.
--
-- The lobby's IndexModels come from Rojo model files that don't store each MeshPart's native mesh
-- size (InitialSize), so MeshSize reads 0 and the engine draws the mesh at its authored scale. The
-- alien rigs are authored at 100x stud scale, so each one filled its viewport whatever the camera
-- distance (Studio, 2026-11-21; human: "the renders for the aliens in the index are way too close to
-- the viewport camera"). Rojo's live sync doesn't apply InitialSize (tried on SwordAlien.rbxmx), so
-- the lobby server loads each distinct mesh once with AssetService:CreateMeshPartAsync, which knows
-- the native size, and swaps a clone of it in for every zero-MeshSize MeshPart, keeping the old
-- part's properties and children. Models authored at stud scale (the ores) come back unchanged.

local AssetService = game:GetService("AssetService")

local IndexModelMeshes = {}

local COPIED_PROPERTIES = {
	"Name",
	"Size",
	"CFrame",
	"Color",
	"Material",
	"MaterialVariant",
	"Transparency",
	"Reflectance",
	"TextureID",
	"CastShadow",
	"Anchored",
	"CanCollide",
	"CanQuery",
	"CanTouch",
	"Massless",
}

-- Points joints, welds and a model's PrimaryPart that named `old` at `new`.
local function retarget(root: Instance, old: MeshPart, new: MeshPart)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			local joint = descendant :: any
			if joint.Part0 == old then
				joint.Part0 = new
			end
			if joint.Part1 == old then
				joint.Part1 = new
			end
		elseif descendant:IsA("Model") and descendant.PrimaryPart == old then
			descendant.PrimaryPart = new
		end
	end
end

local function swap(root: Instance, old: MeshPart, template: MeshPart)
	local new = template:Clone()
	for _, property in COPIED_PROPERTIES do
		(new :: any)[property] = (old :: any)[property]
	end
	for name, value in old:GetAttributes() do
		new:SetAttribute(name, value)
	end
	for _, child in old:GetChildren() do
		child.Parent = new
	end
	new.Parent = old.Parent
	retarget(root, old, new)
	old:Destroy()
end

local function loadTemplate(meshId: string): MeshPart?
	local ok, result = pcall(function(): MeshPart
		return AssetService:CreateMeshPartAsync(meshId, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			-- Display models seen up close in a viewport: no level-of-detail swaps.
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	if ok and typeof(result) == "Instance" and result:IsA("MeshPart") and result.MeshSize ~= Vector3.zero then
		return result :: MeshPart
	end
	return nil
end

-- Rebuilds every zero-MeshSize MeshPart under `root`, loading up to `concurrency` meshes at a time.
-- Yields until every load has returned; returns how many parts were rebuilt and how many were left
-- as they were because their mesh failed to load.
function IndexModelMeshes.Rebuild(root: Instance, concurrency: number): (number, number)
	local partsByMesh: { [string]: { MeshPart } } = {}
	local meshIds: { string } = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("MeshPart") and descendant.MeshId ~= "" and descendant.MeshSize == Vector3.zero then
			local list = partsByMesh[descendant.MeshId]
			if list == nil then
				list = {}
				partsByMesh[descendant.MeshId] = list
				table.insert(meshIds, descendant.MeshId)
			end
			table.insert(list, descendant)
		end
	end
	if #meshIds == 0 then
		return 0, 0
	end

	-- Each mesh's parts are swapped as soon as it loads, so one slow load holds back only its own.
	local rebuilt, failed = 0, 0
	local nextIndex = 1
	local running = math.min(math.max(math.floor(concurrency), 1), #meshIds)
	local finished = Instance.new("BindableEvent")
	local function worker()
		while nextIndex <= #meshIds do
			local meshId = meshIds[nextIndex]
			nextIndex += 1
			local template = loadTemplate(meshId)
			for _, part in partsByMesh[meshId] do
				-- A swap that throws mustn't kill this worker, or Rebuild would wait forever.
				if template ~= nil and part.Parent ~= nil and pcall(swap, root, part, template) then
					rebuilt += 1
				else
					failed += 1
				end
			end
			if template ~= nil then
				template:Destroy()
			end
		end
		running -= 1
		if running == 0 then
			finished:Fire()
		end
	end
	local workers = running
	for _ = 1, workers do
		task.spawn(worker)
	end
	if running > 0 then
		finished.Event:Wait()
	end
	finished:Destroy()
	return rebuilt, failed
end

return table.freeze(IndexModelMeshes)
