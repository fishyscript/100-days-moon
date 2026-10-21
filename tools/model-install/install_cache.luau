--!strict
-- Change MODE here, then rebuild. No scripts are inserted into the place.
local MODE: "import" | "standin" = "standin"
local MIN_PART_SIZE = 0.02
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local cache, contract = spec.cache, spec.contract
local assets = assetsFolder()
local backup = backupFor()
local staging = Instance.new("Folder")
staging.Name = "DetachedCacheStaging"

local function newMarker(parent: Instance, name: string, position: Vector3, size: Vector3, collision: boolean): Part
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame = name, size, CFrame.new(position)
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, collision, collision, false
	part.Transparency, part.CastShadow = 1, false
	part.Parent = parent
	return part
end

local function buildCache(source: Model?, model: Model): ()
	local imported: { [string]: BasePart } = {}
	local transform = CFrame.identity
	if source then
		assert(source.Archivable, "Import model must be Archivable")
		local copy = source:Clone()
		copy.Parent = staging
		local count = 0
		for _, item in copy:GetDescendants() do
			assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in import")
			if item:IsA("BasePart") then
				assert(
					item:IsA("MeshPart") and item.MeshId ~= "" and not imported[item.Name],
					"Expected uniquely named uploaded MeshParts"
				)
				imported[item.Name] = item
				count += 1
			end
		end
		assert(count == #cache.objects, "Wrong imported object count; preserve object names, do not merge")
		for _, object in cache.objects do
			assert(imported[object.name], `Missing imported object {object.name}`)
		end
		normalizeImportScale(copy, cache.bounds.size, cache.importModelName)
		local fit = fitImport(imported, cache.objects, cache.importModelName)
		transform = CFrame.new(fit.translation) * fit.rotation
	end
	model.Name = cache.name
	local root = newMarker(model, "Root", vec(cache.root), Vector3.one * ROOT_SIZE, false)
	model.PrimaryPart = root
	local anchor = Instance.new("Attachment")
	anchor.Name = "PromptAnchor"
	anchor.CFrame = root.CFrame:ToObjectSpace(CFrame.new(vec(cache.promptAnchor)))
	anchor.Parent = root
	local parts: { [string]: BasePart } = {}
	for _, object in cache.objects do
		local part: BasePart
		if source then
			part = imported[object.name]:Clone()
			part:ClearAllChildren()
			assert(part:IsA("MeshPart"), "Expected MeshPart clone")
			part.TextureID = ""
			part.CFrame = transform * imported[object.name].CFrame
		else
			part = Instance.new("Part")
			part.Size = vec(object.bounds.size):Max(Vector3.one * MIN_PART_SIZE)
			part.CFrame = CFrame.new(vec(object.bounds.center))
			part:SetAttribute("StandIn", true)
		end
		part.Name, part.Archivable = object.name, true
		part.PivotOffset = CFrame.identity
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.CastShadow, part.Transparency, part.Reflectance = true, 0, 0
		part.MaterialVariant = ""
		part.Material = materialFor(object.material)
		part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		part.Parent = model
		parts[object.name] = part
	end
	local pivotWorld = CFrame.new(vec(cache.lid.pivot))
	for _, name in cache.lid.members do
		local part = parts[name]
		part:SetAttribute(contract.groupAttribute, contract.groupName)
		part.PivotOffset = part.CFrame:ToObjectSpace(pivotWorld)
		local pivot = Instance.new("Attachment")
		pivot.Name = contract.pivotAttachment
		pivot.CFrame = part.PivotOffset
		pivot.Parent = part
	end
	local strip = parts[cache.statusStrip]
	strip.Name = contract.stripName
	local light = Instance.new("PointLight")
	light.Name = contract.lightName
	light.Color = Color3.fromRGB(contract.sealedColorRGB[1], contract.sealedColorRGB[2], contract.sealedColorRGB[3])
	light.Brightness = 1
	light.Range = 10
	light.Shadows = false
	light.Parent = strip
	local collision = Instance.new("Folder")
	collision.Name = "Collision"
	collision.Parent = model
	for _, box in cache.collisions do
		newMarker(collision, box.name, vec(box.center), vec(box.size), true)
	end
	model:SetAttribute("AssetName", cache.name)
	model:SetAttribute("SourceFBX", cache.sourceFBX)
	model:SetAttribute("BlenderSourceOfTruth", true)
	model:SetAttribute("FrontAxis", "-Z")
	model:SetAttribute("StudioSetupVersion", 1)
	model:SetAttribute("InstallMode", MODE)
	model:SetAttribute("InstalledAt", os.time())
	model:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
end

local source: Model? = nil
if MODE == "import" then
	local item = uniqueChild(Workspace, cache.importModelName)
	assert(item and item:IsA("Model"), `Native import Workspace.{cache.importModelName} missing`)
	source = item
end
local model = Instance.new("Model")
model.Parent = staging
local built, buildError = pcall(function(): ()
	buildCache(source, model)
	validateCache(model, spec)
end)
if not built then
	staging:Destroy()
	error(`Preflight failed; nothing changed: {tostring(buildError)}`, 0)
end

local journal: { Undo } = {}
local created: { Instance } = {}
local committed, commitError = pcall(function(): ()
	local folder = uniqueChild(assets, contract.templateFolder)
	if not folder then
		local made = Instance.new("Folder")
		made.Name = contract.templateFolder
		table.insert(created, made)
		made.Parent = assets
		folder = made
	end
	assert(folder and folder:IsA("Folder"), "Caches must be a Folder")
	local old = uniqueChild(folder, cache.name)
	if old then
		if owned(old) then
			move(journal, old, staging)
		else
			if not backup then
				local parent = uniqueChild(ServerStorage, "ModelBackups")
				if not parent then
					local made = Instance.new("Folder")
					made.Name = "ModelBackups"
					table.insert(created, made)
					made.Parent = ServerStorage
					parent = made
				end
				local made = Instance.new("Folder")
				made.Name = BACKUP_NAME
				made:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
				table.insert(created, made)
				made.Parent = parent
				backup = made
			end
			assert(not uniqueChild(backup :: Folder, cache.name), "Backup slot occupied")
			move(journal, old, backup)
		end
	end
	move(journal, model, folder)
	assert(requiredModel(folder, cache.name) == model, "Installation identity mismatch")
end)
if not committed then
	rollback(journal)
	for index = #created, 1, -1 do
		created[index]:Destroy()
	end
	staging:Destroy()
	error(`Install rolled back: {tostring(commitError)}`, 0)
end
if source then
	source:Destroy()
end
staging:Destroy()
local report = validateCache(model, spec)
local result = {
	status = "INSTALLED",
	mode = MODE,
	cache = report,
	warnings = { "Save the place to persist. Prompt, lid motion, loot and device acceptance remain (verify)." },
}
print(HttpService:JSONEncode(result))
return result
