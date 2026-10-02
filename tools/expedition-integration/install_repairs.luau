--!strict
local d = game:GetService("HttpService"):JSONDecode([==[__REPAIR_SPEC__]==])
assert(game.PlaceId == 114300851838412 and not game:GetService("RunService"):IsRunning())
local stage = game.ServerStorage.ExpeditionStaging
local imported = workspace.Expedition_Material_Repairs
local parents = {}
local originals = {}
for _, name in d.repairs.replaced do
	local found = stage:FindFirstChild(name, true)
	assert(found and found:IsA("MeshPart") and found:GetAttribute("RequiresMaterialRepair"), name)
	parents[name] = found.Parent
	table.insert(originals, found)
end
for _, entry in d.repairs.meshes do
	local source = imported:FindFirstChild(entry.name, true)
	assert(source and source:IsA("MeshPart"), entry.name)
	local clone = source:Clone()
	clone.Size = source.Size / d.normalization.scale
	clone.CFrame = CFrame.new((source.Position - Vector3.new(unpack(d.normalization.origin))) / d.normalization.scale)
		* source.CFrame.Rotation
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.DoubleSided = true
	clone.Color = Color3.new(1, 1, 1)
	clone.Material = Enum.Material.SmoothPlastic
	clone.TextureID = ""
	for _, child in clone:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	local sa = Instance.new("SurfaceAppearance")
	for role, file in entry.maps do
		sa[role] = if role == "RoughnessMap" then d.roughness[file] else d.textures["http://127.0.0.1:8766/" .. file]
	end
	sa.Parent = clone
	clone.Parent = parents[entry.replaces]
end
for _, original in originals do
	original:Destroy()
end
return game:GetService("HttpService"):JSONEncode({ replaced = #originals, replacementMeshes = #d.repairs.meshes })
