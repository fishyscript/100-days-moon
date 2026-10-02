--!strict

-- Studio-only import preparation. The returned folder is deliberately unparented.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PLACE_ID = 114300851838412
local REVIEW_FOLDER_NAME = "OreOrganicPrototypeReview"
local COLLIDER_TOLERANCE_STUDS = 0.01
local RESOURCES = { Coal = "Metals", Iron = "Metals", Lunacite = "Crystals" }
local STAGES = { Large = true, Medium = true, Small = true }
local MAP_PROPERTIES = { "ColorMap", "NormalMap", "RoughnessMap" }

type TemplateRef = {
	entry: any,
	source: Model,
	host: MeshPart,
	mineral: MeshPart,
	carrier: MeshPart,
	oldCollider: BasePart,
	oldHostAppearance: SurfaceAppearance,
	oldMineralAppearance: SurfaceAppearance,
}

local PrepareImport = {}

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function vector3(value: any, label: string): Vector3
	local x: any
	local y: any
	local z: any
	if typeof(value) == "Vector3" then
		x, y, z = value.X, value.Y, value.Z
	elseif type(value) == "table" then
		x, y, z = value[1] or value.x or value.X, value[2] or value.y or value.Y, value[3] or value.z or value.Z
	end
	assert(finite(x) and finite(y) and finite(z), `{label} must be a finite XYZ triplet`)
	return Vector3.new(x, y, z)
end

local function assertSizeNear(actual: Vector3, expected: Vector3, label: string)
	assert(
		math.abs(actual.X - expected.X) <= COLLIDER_TOLERANCE_STUDS
			and math.abs(actual.Y - expected.Y) <= COLLIDER_TOLERANCE_STUDS
			and math.abs(actual.Z - expected.Z) <= COLLIDER_TOLERANCE_STUDS,
		`{label} collider size differs by more than {COLLIDER_TOLERANCE_STUDS} studs`
	)
end

local function namedChild(parent: Instance, name: string, className: string): Instance
	local child = parent:FindFirstChild(name)
	assert(child ~= nil and child.ClassName == className, `Missing {parent:GetFullName()}.{name} ({className})`)
	return child
end

local function findUniqueModel(root: Instance, name: string): Model
	local found: Model? = nil
	local function consider(instance: Instance)
		if instance.Name == name then
			assert(instance:IsA("Model"), `{name} import root must be a Model`)
			assert(found == nil, `Duplicate imported model {name}`)
			found = instance
		end
	end
	consider(root)
	for _, descendant in root:GetDescendants() do
		consider(descendant)
	end
	assert(found ~= nil, `Missing imported model {name}`)
	return found
end

local function importedMeshes(model: Model, colliderName: string): (MeshPart, MeshPart, MeshPart)
	local host: MeshPart? = nil
	local mineral: MeshPart? = nil
	local carrier: MeshPart? = nil
	local partCount = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			partCount += 1
			assert(descendant:IsA("MeshPart"), `{model.Name} import has an unexpected Part`)
			local name = descendant.Name
			if name:sub(1, 5) == "HOST_" then
				assert(host == nil, `{model.Name} has multiple HOST_ meshes`)
				host = descendant
			elseif name:sub(1, 8) == "MINERAL_" then
				assert(mineral == nil, `{model.Name} has multiple MINERAL_ meshes`)
				mineral = descendant
			elseif
				name == colliderName
				or (
					descendant.Parent ~= nil
					and descendant.Parent:IsA("Model")
					and descendant.Parent.Name == colliderName
				)
			then
				assert(carrier == nil, `{model.Name} has multiple COLLIDER_ meshes`)
				carrier = descendant
			else
				error(`{model.Name} has an unexpected mesh {name}`, 2)
			end
		end
	end
	assert(partCount == 3 and host and mineral and carrier, `{model.Name} requires HOST_, MINERAL_, COLLIDER_`)
	return host :: MeshPart, mineral :: MeshPart, carrier :: MeshPart
end

local function verifiedAppearance(part: MeshPart, label: string): SurfaceAppearance
	local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
	assert(appearance ~= nil, `{label} is missing its verified SurfaceAppearance`)
	for _, property in MAP_PROPERTIES do
		local assetId = (appearance :: any)[property]
		assert(
			type(assetId) == "string" and assetId:match("^rbxassetid://[1-9]%d*$") ~= nil,
			`{label}.{property} must have a native asset ID`
		)
	end
	return appearance
end

local function auditRawMaps(part: MeshPart, label: string, report: any)
	local appearance = part:FindFirstChildOfClass("SurfaceAppearance")
	local missing: { string } = {}
	if appearance == nil then
		report.visualsWithoutAppearance += 1
	end
	for _, property in MAP_PROPERTIES do
		local assetId = if appearance then (appearance :: any)[property] else ""
		if type(assetId) ~= "string" or assetId == "" then
			report.missingMapBindings += 1
			table.insert(missing, property)
		end
	end
	if appearance ~= nil and appearance.MetalnessMap ~= "" then
		report.nonemptyMetalnessBindings += 1
	end
	if #missing > 0 then
		table.insert(report.incompleteVisuals, { name = label, missing = missing })
	end
	report.visualsInspected += 1
end

local function clearTags(instance: Instance)
	for _, tag in CollectionService:GetTags(instance) do
		CollectionService:RemoveTag(instance, tag)
	end
end

local function visualCopy(
	source: MeshPart,
	name: string,
	localCFrame: CFrame,
	verified: SurfaceAppearance,
	transparency: number
): MeshPart
	local copy = source:Clone()
	copy.Name = name
	copy.CFrame = localCFrame
	copy.PivotOffset = CFrame.identity
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.Massless = true
	copy.Transparency = transparency
	copy.Color = Color3.new(1, 1, 1)
	copy.Material = Enum.Material.Plastic
	copy.TextureID = ""
	clearTags(copy)
	for _, descendant in copy:GetDescendants() do
		clearTags(descendant)
	end
	for _, child in copy:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	local appearance = verified:Clone()
	appearance.Color = Color3.new(1, 1, 1)
	appearance.MetalnessMap = ""
	appearance.AlphaMode = Enum.AlphaMode.Overlay
	clearTags(appearance)
	appearance.Parent = copy
	return copy
end

function PrepareImport.Prepare(importRoot: Instance, manifest: any): (Folder, any)
	assert(RunService:IsStudio() and game.PlaceId == PLACE_ID, "PrepareImport requires the Game place in Studio")
	assert(importRoot:IsDescendantOf(game), "Imported root must remain in Studio")
	assert(Workspace:FindFirstChild(REVIEW_FOLDER_NAME) == nil, "Review folder name is already in Workspace")
	assert(type(manifest) == "table" and type(manifest.templates) == "table", "Missing prototype manifest.templates")
	assert(#manifest.templates == 9, "Organic prototype must contain exactly nine node templates")

	local assets = namedChild(ServerStorage, "Assets", "Folder")
	local resources = namedChild(assets, "Resources", "Folder")
	local refs: { TemplateRef } = {}
	local seen: { [string]: boolean } = {}
	local rawImport = {
		visualsInspected = 0,
		visualsWithoutAppearance = 0,
		missingMapBindings = 0,
		nonemptyMetalnessBindings = 0,
		incompleteVisuals = {} :: { any },
	}
	for _, descendant in importRoot:GetDescendants() do
		assert(not descendant:IsA("LuaSourceContainer"), "Imported root contains a script")
	end

	-- Complete validation precedes creation of even the unparented output folder.
	for _, entry in manifest.templates do
		assert(type(entry) == "table", "Each manifest template must be a table")
		local resource = entry.resource
		local stage = entry.stage
		local templateName = entry.templateName
		assert(type(resource) == "string" and RESOURCES[resource] ~= nil, "Unexpected prototype resource")
		assert(type(stage) == "string" and STAGES[stage] == true, "Unexpected prototype stage")
		assert(templateName == `{resource}_Node_{stage}`, "Prototype template name does not match its resource/stage")
		assert(not seen[templateName], `Duplicate manifest template {templateName}`)
		seen[templateName] = true
		local category = RESOURCES[resource]
		assert(entry.category == nil or entry.category == category, `{templateName} category mismatch`)
		local expectedSize = vector3(entry.studioColliderXYZ, `{templateName}.studioColliderXYZ`)
		assert(
			expectedSize.X > 0 and expectedSize.Y > 0 and expectedSize.Z > 0,
			`{templateName} collider must be positive`
		)
		local contactRing = entry.contactRingLocal
		assert(type(contactRing) == "table" and #contactRing == 32, `{templateName} requires 32 contact points`)
		for index, point in contactRing do
			local localPoint = vector3(point, `{templateName}.contactRing[{index}]`)
			assert(
				math.abs(localPoint.Y) <= COLLIDER_TOLERANCE_STUDS,
				`{templateName} contact ring must lie in local XZ`
			)
		end
		assert(finite(entry.rootDepthStuds) and entry.rootDepthStuds >= 0, `{templateName}.rootDepthStuds invalid`)
		assert(
			finite(entry.abovegroundTopStuds) and entry.abovegroundTopStuds > 0,
			`{templateName}.abovegroundTopStuds invalid`
		)

		local source = findUniqueModel(importRoot, templateName)
		local host, mineral, carrier = importedMeshes(source, `COLLIDER_{resource}_{stage}`)
		local categoryRoot = namedChild(resources, category, "Folder")
		local materialRoot = namedChild(categoryRoot, resource, "Model")
		local oldTemplate = namedChild(materialRoot, templateName, "Model") :: Model
		local oldCollider = namedChild(oldTemplate, "GameplayCollider", "Part") :: BasePart
		assert(oldTemplate.PrimaryPart == oldCollider, `{templateName} native PrimaryPart is not GameplayCollider`)
		assertSizeNear(carrier.Size, expectedSize, `{templateName} imported`)
		assertSizeNear(carrier.Size, oldCollider.Size, `{templateName} versus native`)
		local oldHost = namedChild(oldTemplate, "HostRock", "MeshPart") :: MeshPart
		local oldMineral = namedChild(oldTemplate, "MineralNear", "MeshPart") :: MeshPart
		local hostAppearance = verifiedAppearance(oldHost, `{templateName}.HostRock`)
		local mineralAppearance = verifiedAppearance(oldMineral, `{templateName}.MineralNear`)
		auditRawMaps(host, `{templateName}.HOST_`, rawImport)
		auditRawMaps(mineral, `{templateName}.MINERAL_`, rawImport)
		table.insert(refs, {
			entry = entry,
			source = source,
			host = host,
			mineral = mineral,
			carrier = carrier,
			oldCollider = oldCollider,
			oldHostAppearance = hostAppearance,
			oldMineralAppearance = mineralAppearance,
		})
	end
	for resource in RESOURCES do
		for stage in STAGES do
			assert(seen[`{resource}_Node_{stage}`] == true, `Missing {resource} {stage} prototype`)
		end
	end

	local output = Instance.new("Folder")
	output.Name = REVIEW_FOLDER_NAME
	local ok, failure = pcall(function()
		for _, ref in refs do
			local entry = ref.entry
			local bottom = ref.carrier.CFrame * CFrame.new(0, -ref.carrier.Size.Y / 2, 0)
			local toLocal = bottom:Inverse()
			local model = Instance.new("Model")
			model.Name = entry.templateName
			model.Archivable = true
			model.Parent = output
			model:SetAttribute("LunarResourceId", entry.resource)
			model:SetAttribute("LunarResourceForm", entry.stage)
			model:SetAttribute("OreRevealReady", true)
			local host = visualCopy(ref.host, "HostRock", toLocal * ref.host.CFrame, ref.oldHostAppearance, 0)
			host.Parent = model
			local near =
				visualCopy(ref.mineral, "MineralNear", toLocal * ref.mineral.CFrame, ref.oldMineralAppearance, 0)
			near:SetAttribute("OreRevealMineral", true)
			near:SetAttribute("OreRevealLayer", "Near")
			if entry.resource == "Lunacite" then
				local appearance = near:FindFirstChildOfClass("SurfaceAppearance") :: SurfaceAppearance
				-- Authoring-only: the client animates strength, never protected texture content.
				appearance.EmissiveMaskContent = Content.fromUri(appearance.RoughnessMap)
				appearance.EmissiveTint = Color3.new(1, 1, 1)
				appearance.EmissiveStrength = 0
				appearance:SetAttribute("OreGlowReady", true)
			end
			near.Parent = model
			local far = visualCopy(ref.mineral, "MineralFar", toLocal * ref.mineral.CFrame, ref.oldHostAppearance, 1)
			far:SetAttribute("OreRevealMineral", true)
			far:SetAttribute("OreRevealLayer", "Far")
			far.Parent = model
			local collider = Instance.new("Part")
			collider.Name = "GameplayCollider"
			collider.Size = ref.oldCollider.Size
			collider.CFrame = CFrame.new(0, collider.Size.Y / 2, 0)
			collider.Anchored = true
			collider.CanCollide = true
			collider.CanQuery = true
			collider.CanTouch = false
			collider.CastShadow = false
			collider.Transparency = 1
			collider.TopSurface = Enum.SurfaceType.Smooth
			collider.BottomSurface = Enum.SurfaceType.Smooth
			collider.Parent = model
			model.PrimaryPart = collider
		end
	end)
	if not ok then
		output:Destroy()
		error(failure, 2)
	end
	return output,
		{
			preparedTemplates = #refs,
			folderName = REVIEW_FOLDER_NAME,
			unparented = output.Parent == nil,
			originalImportsRetained = importRoot:IsDescendantOf(game),
			rawImport = rawImport,
			appearanceSource = "Existing ServerStorage.Assets.Resources native templates",
		}
end

return table.freeze(PrepareImport)
