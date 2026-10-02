--!strict
-- Studio command; creates non-script staging assets only. Source data is injected by the build tool.
local spec = game:GetService("HttpService"):JSONDecode([==[__INSTALL_SPEC__]==])
assert(game.PlaceId == 114300851838412 and not game:GetService("RunService"):IsRunning())
local storage = game:GetService("ServerStorage")
assert(not storage:FindFirstChild("ExpeditionStaging"), "Inspect existing staging before re-running")
local imported = workspace:FindFirstChild("Expedition_Import") :: Model
assert(imported ~= nil, "Expected native import")
local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end
local stage = folder(storage, "ExpeditionStaging")
local poiFolder = folder(stage, "POIs")
local lodFolder = folder(stage, "ExpeditionPOILODs")
local outcrops = folder(stage, "ExpeditionOutcrops")
local foods = folder(stage, "Foods")
local basis = CFrame.fromMatrix(Vector3.zero, -Vector3.xAxis, Vector3.zAxis, Vector3.yAxis)
local function marker(parent: Instance, name: string, size: Vector3, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame = name, size, cf
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Parent = parent
	return p
end
local function visual(p: MeshPart, parent: Instance, offset: Vector3)
	local clone = p:Clone()
	local n = spec.normalization
	clone.Size = p.Size / n.scale
	clone.CFrame = CFrame.new((p.Position - Vector3.new(unpack(n.origin))) / n.scale - offset) * p.CFrame.Rotation
	clone.Anchored, clone.CanCollide, clone.CanQuery, clone.CanTouch = true, false, false, false
	clone.Color = Color3.new(1, 1, 1)
	clone.Material = Enum.Material.SmoothPlastic
	clone.DoubleSided = true
	local maps = spec.textures.meshes[p.Name]
	if #maps.ColorMap == 1 then
		local appearance = Instance.new("SurfaceAppearance")
		for role, files in maps do
			if #files == 1 then
				(appearance :: any)[role] = if role == "RoughnessMap"
					then spec.roughnessIds[files[1]]
					else spec.textureIds["http://127.0.0.1:8766/" .. files[1]]
			end
		end
		appearance.Parent = clone
	else
		clone:SetAttribute("RequiresMaterialRepair", true)
	end
	clone.Parent = parent
end
for _, asset in spec.manifest.assets do
	local model = Instance.new("Model")
	local visuals: Instance = model
	if asset.variant == "LOD0" then
		model.Name = asset.id .. "_V3"
		model.Parent = poiFolder
		model:SetAttribute("POIId", asset.id)
		model:SetAttribute("VariantId", "V3")
		model:SetAttribute("PrefabSchemaVersion", 1)
		model:SetAttribute("VisualAssetId", asset.id)
		model:SetAttribute("VisualAssetVersion", 1)
		model:SetAttribute("HasExpeditionLOD", true)
		local root = marker(model, "PlacementRoot", Vector3.one, CFrame.identity)
		model.PrimaryPart = root
		local definition = spec.pois[asset.id]
		marker(model, "Footprint", Vector3.new(definition.footprint[1], 0.2, definition.footprint[2]), CFrame.identity)
		visuals = folder(model, "Visuals")
		local collision = folder(model, "Collision")
		for index, shape in definition.colliders do
			local p = Instance.new(shape.kind) :: BasePart
			local r = shape.rotation
			p.Name = string.format("%03d_%s", index, shape.name)
			p.Size = Vector3.new(unpack(shape.size))
			p.CFrame = basis
				* CFrame.new(unpack(shape.center))
				* CFrame.new(0, 0, 0, r[1][1], r[1][2], r[1][3], r[2][1], r[2][2], r[2][3], r[3][1], r[3][2], r[3][3])
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, true, true, false, false
			p.Transparency = 1
			p.Parent = collision
		end
		local sockets = folder(model, "Sockets")
		for _, name in { "Entrances", "EnemySpawns", "LootSpawns", "ConsumableSpawns", "AstronautSpawns", "OreRegions" } do
			folder(sockets, name)
		end
		for _, entry in
			{
				{ "entrances", "Entrances", "Entrance" },
				{ "enemies", "EnemySpawns", "Enemy" },
				{ "loot", "LootSpawns", "Loot" },
			}
		do
			for index, point in definition[entry[1]] do
				marker(
					sockets[entry[2]],
					string.format("%s_%02d", entry[3], index),
					Vector3.one * 0.2,
					basis * CFrame.new(unpack(point))
				)
			end
		end
	elseif asset.variant:match("^LOD") then
		local collection = lodFolder:FindFirstChild(asset.id) or folder(lodFolder, asset.id)
		model.Name, model.Parent = asset.variant, collection
		model.PrimaryPart = marker(model, "PlacementRoot", Vector3.one, CFrame.identity)
	elseif asset.variant == "Food" then
		model.Name, model.Parent = asset.id, foods
	else
		local collection = outcrops:FindFirstChild(asset.id) or folder(outcrops, asset.id)
		model.Name, model.Parent = asset.variant, collection
		model.PrimaryPart = marker(model, "PlacementRoot", Vector3.one * 0.1, CFrame.identity)
	end
	local source = imported:FindFirstChild(asset.key)
	assert(source ~= nil, asset.key)
	local offset = basis:VectorToWorldSpace(Vector3.new(unpack(asset.offset)))
	for _, p in source:GetDescendants() do
		if p:IsA("MeshPart") then
			visual(p, visuals, offset)
		end
	end
	if asset.variant == "Food" then
		local cf, size = model:GetBoundingBox()
		model.PrimaryPart = marker(model, "Handle", size, cf)
		model.PrimaryPart.CanCollide = true
		model.PrimaryPart.CanQuery = true
	end
end
local verified = {}
for _, model in poiFolder:GetChildren() do
	assert(model.PrimaryPart == model:FindFirstChild("PlacementRoot"))
	assert(model:GetAttribute("PrefabSchemaVersion") == 1)
	assert(#model.Collision:GetChildren() > 0 and #model.Visuals:GetChildren() > 0)
	table.insert(verified, model.Name)
end
return {
	status = "StagedAwaitingSevenMaterialRepairs",
	assembledPrefabs = verified,
	assetGroups = #spec.manifest.assets,
}
