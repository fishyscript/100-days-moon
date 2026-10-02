--!strict
-- Run from the Studio command bridge with an injected chunk4Manifest table.
local ServerStorage = game:GetService("ServerStorage")
local source = assert(workspace:FindFirstChild("Scene"), "Imported Scene missing")
assert(#source:GetChildren() == 57, "Expected 57 imported prototypes")
assert(not ServerStorage:FindFirstChild("LunarTerrainChunk4Staging"), "Staging already exists")
local assets = ServerStorage:WaitForChild("Assets")
local resources = assets:WaitForChild("Resources")
local rough = {
	bedrock = { "rbxassetid://123136051588758", "rbxassetid://116920237249572", "rbxassetid://81226144750892" },
	regolith = { "rbxassetid://132418304654804", "rbxassetid://139998731552518", "rbxassetid://125652561419298" },
	basalt = { "rbxassetid://103826253638487", "rbxassetid://130400355205045", "rbxassetid://71486222010495" },
}
local function child(parent, name, class)
	local value = parent:FindFirstChild(name)
	if not value then
		value = Instance.new(class)
		value.Name = name
		value.Parent = parent
	end
	return value
end
local prepared = {}
for _, entry in chunk4Manifest.prototypes do
	local original = assert(source:FindFirstChild(entry.name), entry.name)
	local parts = {}
	for _, x in original:GetDescendants() do
		assert(not x:IsA("LuaSourceContainer"), "Imported scripts disallowed")
		if x:IsA("MeshPart") then
			table.insert(parts, x)
		end
	end
	if entry.kind == "ore" then
		local category = if table.find({ "Coal", "Iron", "Silver", "Bismuth", "Gold" }, entry.resource)
			then "Metals"
			else "Crystals"
		local material = assert(resources[category]:FindFirstChild(entry.resource), entry.resource)
		local old = assert(material:FindFirstChild(entry.name), entry.name)
		local oldCollider = assert(old:FindFirstChild("GameplayCollider"), "Missing old collider")
		local host, mineral, carrier
		for _, part in parts do
			if string.sub(part.Name, 1, 5) == "HOST_" then
				host = part
			elseif string.sub(part.Name, 1, 8) == "MINERAL_" then
				mineral = part
			else
				assert(carrier == nil and not part:FindFirstChildOfClass("SurfaceAppearance"), "Ambiguous carrier")
				carrier = part
			end
		end
		assert(#parts == 3 and host and mineral and carrier, "Ore import shape mismatch")
		assert((carrier.Size - oldCollider.Size).Magnitude < 0.001, "Carrier size changed")
		table.insert(prepared, {
			entry = entry,
			host = host,
			mineral = mineral,
			carrier = carrier,
			oldCollider = oldCollider,
			category = category,
		})
	else
		assert(#parts == 1 and parts[1]:FindFirstChildOfClass("SurfaceAppearance"), "Geology shape mismatch")
		local expected = Vector3.new(unpack(entry.sourceVisualDimensionsRobloxXYZ))
		assert((parts[1].Size - expected).Magnitude < 0.01, "Geology import scale changed")
		table.insert(prepared, { entry = entry, visual = parts[1] })
	end
end
local staging = Instance.new("Folder")
staging.Name = "LunarTerrainChunk4Staging"
staging:SetAttribute("SourceBundleSha256", chunk4Manifest.sha)
staging:SetAttribute("ImportedOwnerGroupId", 751477154)
local function visualCopy(part, name, cf, family, preserveColor)
	local copy = part:Clone()
	copy.Name = name
	copy.CFrame = cf
	copy.PivotOffset = CFrame.identity
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.Transparency = 0
	copy.Color = Color3.new(1, 1, 1)
	copy.Material = Enum.Material.Plastic
	copy.TextureID = ""
	copy.CastShadow = true
	copy.Massless = true
	local sa = assert(copy:FindFirstChildOfClass("SurfaceAppearance"), "Missing PBR")
	local maps = assert(rough[family])
	if not preserveColor then
		sa.ColorMap = maps[1]
	end
	sa.NormalMap = maps[2]
	sa.RoughnessMap = maps[3]
	sa.MetalnessMap = ""
	sa.Color = Color3.new(1, 1, 1)
	sa.AlphaMode = Enum.AlphaMode.Overlay
	return copy
end
local ok, failure = pcall(function()
	for _, row in prepared do
		local entry = row.entry
		local model = Instance.new("Model")
		model.Name = entry.name
		model.Archivable = true
		model:SetAttribute("LunarArtRevision", "chunk4-bold-rough")
		model:SetAttribute("SourceBundleSha256", chunk4Manifest.sha)
		if entry.kind == "ore" then
			local bottom = row.carrier.CFrame * CFrame.new(0, -row.carrier.Size.Y / 2, 0)
			local transform = bottom:Inverse()
			local host = visualCopy(row.host, "HostRock", transform * row.host.CFrame, "bedrock", false)
			host.Parent = model
			local mineral = visualCopy(row.mineral, "MineralNear", transform * row.mineral.CFrame, "bedrock", true)
			mineral.Parent = model
			local collider = Instance.new("Part")
			collider.Name = "GameplayCollider"
			collider.Size = row.oldCollider.Size
			collider.CFrame = CFrame.new(0, collider.Size.Y / 2, 0)
			collider.Transparency = 1
			collider.Anchored = true
			collider.CanCollide = true
			collider.CanQuery = true
			collider.CanTouch = false
			collider.CastShadow = false
			collider.TopSurface = Enum.SurfaceType.Smooth
			collider.BottomSurface = Enum.SurfaceType.Smooth
			collider.Parent = model
			model.PrimaryPart = collider
			model:SetAttribute("LunarResourceId", if entry.resource == "Rosalight" then "Rosalite" else entry.resource)
			model:SetAttribute("LunarResourceForm", entry.stage)
			if entry.stage == "Large" or entry.stage == "Medium" or entry.stage == "Small" then
				local far = visualCopy(row.mineral, "MineralFar", transform * row.mineral.CFrame, "bedrock", false)
				far.Parent = model
				mineral:SetAttribute("OreRevealMineral", true)
				mineral:SetAttribute("OreRevealLayer", "Near")
				mineral.Transparency = 1
				far:SetAttribute("OreRevealMineral", true)
				far:SetAttribute("OreRevealLayer", "Far")
				far.Transparency = 0
				model:SetAttribute("OreRevealReady", true)
			end
			model.Parent =
				child(child(child(staging, "Resources", "Folder"), row.category, "Folder"), entry.resource, "Model")
		else
			local part = row.visual
			local bottom = CFrame.new(part.Position.X, part.Position.Y - part.Size.Y / 2, part.Position.Z)
			local copy =
				visualCopy(part, "RockVisual", bottom:Inverse() * part.CFrame, entry.LunarMaterialFamily, false)
			copy.Parent = model
			model.WorldPivot = CFrame.identity
			model:SetAttribute("LunarSharedMaterial", true)
			model:SetAttribute("LunarMaterialFamily", entry.LunarMaterialFamily)
			model:SetAttribute("GeologyProfile", entry.GeologyProfile)
			local group = if string.sub(entry.category, 1, 10) == "Formation_" then "Formation" else "Loose"
			model.Parent = child(child(child(staging, "Rocks", "Folder"), group, "Folder"), entry.category, "Folder")
		end
	end
	staging.Parent = ServerStorage
end)
if not ok then
	staging:Destroy()
	error(failure)
end
return { prototypes = #prepared, staging = staging:GetFullName(), originalRetained = source.Parent == workspace }
