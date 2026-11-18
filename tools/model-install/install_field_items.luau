--!strict
-- Installs the field-item models (docs/assets/field-items.md) into the game dev place's Edit
-- DataModel through the Studio MCP `execute_luau`. Fill UPLOADS from
-- tools/model-install/uploaded-assets.json (keys FieldItem_<Name>) and SPEC from
-- assets/models/field-items/install-spec.json before running.
--
-- Each Open Cloud Model asset holds one MeshPart per Blender object. This script:
-- - scales the parts uniformly so the model's longest side matches the Blender size (Open Cloud
--   imports at centimetre scale);
-- - colours each part from the spec (palette colour and Roblox material, Neon for glow parts);
-- - builds a Model named after the item whose body MeshPart is `Handle` (anchored, colliding,
--   the PrimaryPart), the other parts unanchored, massless, non-colliding and welded to it, as the
--   world-item template contract asks (docs/ITEM_MODELS.md);
-- - parents it to ServerStorage.Assets.ItemModels.WorldItems.<Name> (or Assets.IndexOnly for the
--   Data Tape), replacing a same-named template, and records SourceAssetId;
-- - sets CollisionFidelity Box after parenting (an unparented setting is dropped).

local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

type PartSpec = { palette: string, color: { number }, material: string }
type ItemSpec = { parts: { [string]: PartSpec }, size: { number }, folder: string }

-- Filled in before running: item name -> Open Cloud Model asset id.
local UPLOADS: { [string]: number } = {}
-- Filled in before running: install-spec.json's items, plus each item's Blender size
-- (X, Y, Z studs) and its destination folder ("WorldItems" or "IndexOnly").
local SPEC: { [string]: ItemSpec } = {}

local function child(parent: Instance, name: string): Instance
	local found = parent:FindFirstChild(name)
	assert(found ~= nil, `{parent:GetFullName()}.{name} is missing`)
	return found
end

local function destination(folderName: string): Instance
	local assets = child(ServerStorage, "Assets")
	if folderName == "WorldItems" then
		return child(child(assets, "ItemModels"), "WorldItems")
	end
	local folder = assets:FindFirstChild(folderName)
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = folderName
		folder.Parent = assets
	end
	return folder :: Instance
end

local function install(name: string, assetId: number, spec: ItemSpec): string
	local container = InsertService:LoadAsset(assetId)
	local parts: { MeshPart } = {}
	for _, descendant in container:GetDescendants() do
		if descendant:IsA("MeshPart") then
			table.insert(parts, descendant)
		end
	end
	assert(#parts > 0, `{name}: asset {assetId} has no MeshParts`)

	local model = Instance.new("Model")
	model.Name = name
	for _, part in parts do
		part.Parent = model
	end
	container:Destroy()

	-- Uniform scale: longest side to the Blender size's longest side.
	local size = model:GetExtentsSize()
	local current = math.max(size.X, size.Y, size.Z)
	local target = math.max(spec.size[1], spec.size[2], spec.size[3])
	model:ScaleTo(model:GetScale() * target / current)

	local handle: MeshPart? = nil
	for _, part in parts do
		local partSpec = spec.parts[part.Name]
		assert(partSpec ~= nil, `{name}: no spec for part {part.Name}`)
		part.Color = Color3.fromRGB(partSpec.color[1], partSpec.color[2], partSpec.color[3])
		part.Material = (Enum.Material :: any)[partSpec.material]
		part.CastShadow = partSpec.material ~= "Neon"
		for _, child in part:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				child:Destroy() -- flat palette colours only; Open Cloud may add an empty one
			end
		end
		if part.Name == "Handle" then
			handle = part
		end
	end
	assert(handle ~= nil, `{name}: no Handle part`)
	local body = handle :: MeshPart
	body.Anchored = true
	body.CanCollide = true
	body.CanQuery = true
	model.PrimaryPart = body
	for _, part in parts do
		if part ~= body then
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Name = "VisualWeld"
			weld.Part0 = body
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model:SetAttribute("SourceAssetId", assetId)
	model:SetAttribute("Brief", "docs/assets/field-items.md")

	local parent = destination(spec.folder)
	local old = parent:FindFirstChild(name)
	if old ~= nil then
		old:Destroy()
	end
	model.Parent = parent
	task.wait()
	for _, part in parts do
		part.CollisionFidelity = Enum.CollisionFidelity.Box
	end
	local final = model:GetExtentsSize()
	return string.format(
		"%s: %d parts, %.3f x %.3f x %.3f studs -> %s",
		name,
		#parts,
		final.X,
		final.Y,
		final.Z,
		model:GetFullName()
	)
end

-- Check every entry before touching the place, and mark an undo point, so a bad entry can't leave
-- half the items replaced.
for name in UPLOADS do
	local spec = SPEC[name]
	assert(spec ~= nil, `no SPEC for {name}`)
	assert(spec.parts.Handle ~= nil, `{name}: SPEC has no Handle part`)
	assert(#spec.size == 3, `{name}: SPEC size needs X, Y, Z`)
	destination(spec.folder)
end
ChangeHistoryService:SetWaypoint("Before installing field items")
local results: { string } = {}
for name, assetId in UPLOADS do
	table.insert(results, install(name, assetId, SPEC[name]))
end
ChangeHistoryService:SetWaypoint("Install field items")
return table.concat(results, "\n")
