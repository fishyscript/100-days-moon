--!strict
--!nolint LocalUnused
--!nolint FunctionUnused
-- Generated operations include the complete shared geometry/check library.
-- Change MODE here, then rebuild. Stand-ins are for contract checks only.
local MODE: "import" | "standin" = "import"
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local library = templateFolder()
local backup = backupFor()
local staging = Instance.new("Folder")
staging.Name = "DetachedPOIStaging"
-- Studio applies a MeshPart CollisionFidelity change only once the part is in the
-- DataModel, a frame or more later (seen 2026-10-24), so staging lives in
-- ServerStorage and preflight waits for Box before validating. Every exit path
-- destroys it.
staging.Parent = ServerStorage
local FIDELITY_WAIT_SECONDS = 15

local function awaitCollisionFidelity(model: Model): ()
	-- A value set while the clone was still unparented is dropped, so set it again now.
	for _, item in model:GetDescendants() do
		if item:IsA("MeshPart") and item.CollisionFidelity ~= Enum.CollisionFidelity.Box then
			item.CollisionFidelity = Enum.CollisionFidelity.Box
		end
	end
	local deadline = os.clock() + FIDELITY_WAIT_SECONDS
	while true do
		local pending = 0
		for _, item in model:GetDescendants() do
			if item:IsA("MeshPart") and item.CollisionFidelity ~= Enum.CollisionFidelity.Box then
				pending += 1
			end
		end
		if pending == 0 then
			return
		end
		assert(os.clock() < deadline, `{model.Name}: {pending} MeshParts never reached Box collision fidelity`)
		task.wait(0.1)
	end
end
type Staged = { site: POISpec, model: Model, old: Model?, source: Model? }
local staged: { Staged } = {}
local skipped: { string } = {}

local function newFolder(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = name, parent
	return folder
end

local function newMarker(parent: Instance, name: string, frame: CFrame, size: Vector3, collision: boolean): Part
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame = name, size, frame
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, collision, collision, false
	part.Transparency, part.CastShadow = 1, false
	part.Parent = parent
	return part
end

local function buildModel(site: POISpec, source: Model?, model: Model): ()
	local imported: { [string]: BasePart } = {}
	local transform = CFrame.identity
	if source then
		-- Normalize a detached copy so a failed fit cannot alter the native import.
		assert(source.Archivable, "Import model must be Archivable")
		for _, item in source:GetDescendants() do
			assert(item.Archivable and not item:IsA("LuaSourceContainer"), "Non-Archivable/script content in import")
		end
		local copy = source:Clone()
		copy.Parent = staging
		local count = 0
		for _, item in copy:GetDescendants() do
			if item:IsA("BasePart") then
				assert(
					item:IsA("MeshPart") and item.MeshId ~= "" and not imported[item.Name],
					"Expected uniquely named uploaded MeshParts"
				)
				imported[item.Name] = item
				count += 1
			end
		end
		assert(count == #site.objects, "Wrong imported object count; preserve names, do not merge")
		for _, object in site.objects do
			assert(imported[object.name], `Missing imported object {object.name}`)
		end
		normalizeImportScale(copy, site.bounds.size, site.importModelName)
		local fit = fitImport(imported, site.objects, site.importModelName)
		transform = CFrame.new(fit.translation) * fit.rotation
	end
	model.Name, model.Archivable = site.name, true
	local root = newMarker(model, "PlacementRoot", CFrame.identity, Vector3.one, false)
	model.PrimaryPart = root
	newMarker(
		model,
		"Footprint",
		CFrame.new(0, -0.25, 0),
		Vector3.new(site.footprint[1], 0.5, site.footprint[2]),
		false
	)
	local visuals, collision, sockets =
		newFolder(model, "Visuals"), newFolder(model, "Collision"), newFolder(model, "Sockets")
	local optionalVisuals, optionalCollision = newFolder(visuals, "OptionalCave"), newFolder(collision, "OptionalCave")
	for _, object in site.objects do
		local part: BasePart
		if source then
			part = imported[object.name]:Clone()
			part:ClearAllChildren()
			assert(part:IsA("MeshPart"), "Expected MeshPart clone")
			part.TextureID = ""
			part.RenderFidelity = Enum.RenderFidelity.Automatic
			part.CollisionFidelity = Enum.CollisionFidelity.Box
			part.CFrame = transform * imported[object.name].CFrame
		else
			part = Instance.new("Part")
			part.Size = vec(object.bounds.size)
			part.CFrame = CFrame.new(vec(object.bounds.center))
		end
		for key in part:GetAttributes() do
			part:SetAttribute(key, nil)
		end
		for _, tag in CollectionService:GetTags(part) do
			CollectionService:RemoveTag(part, tag)
		end
		part.Name, part.Archivable, part.PivotOffset = object.name, true, CFrame.identity
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.CastShadow, part.Transparency, part.Reflectance = true, 0, 0
		part.MaterialVariant = ""
		part.Material = materialFor(object.material)
		part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		part:SetAttribute("StandIn", if MODE == "standin" then true else nil)
		part.Parent = if table.find(site.optionalCaveObjects, object.name) then optionalVisuals else visuals
		for _, tag in object.tags do
			CollectionService:AddTag(part, tag)
		end
	end
	for _, box in site.collision do
		newMarker(
			if box.optionalCave then optionalCollision else collision,
			box.name,
			collisionCF(box),
			vec(box.size),
			true
		)
	end
	for _, folderName in SOCKET_FOLDERS do
		local folder = newFolder(sockets, folderName)
		for _, socket in site.sockets[folderName] do
			newMarker(folder, socket.name, socketCF(socket), Vector3.one, false)
		end
	end
	model:SetAttribute("PrefabSchemaVersion", 1)
	model:SetAttribute("POIId", site.poiId)
	model:SetAttribute("VariantId", "V3")
	model:SetAttribute("AssetName", site.name)
	model:SetAttribute("SourceFBX", site.sourceFBX)
	model:SetAttribute("BlenderSourceOfTruth", true)
	model:SetAttribute("FrontAxis", "-Z")
	model:SetAttribute("StudioSetupVersion", 1)
	model:SetAttribute("InstallMode", MODE)
	model:SetAttribute("InstalledAt", os.time())
	model:SetAttribute("POISpecId", site.specId)
	model:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
end

local function skip(message: string): ()
	table.insert(skipped, message)
	print(`SKIP {message}`)
end

local built, buildError = pcall(function(): boolean
	for _, missing in spec.missingSites do
		skip(`{missing.name}: metadata MISSING; rebuild after asset completion`)
	end
	for _, site in spec.sites do
		local source: Model? = nil
		if MODE == "import" then
			local item = uniqueChild(Workspace, site.importModelName)
			if not item then
				skip(`{site.name}: native import missing; current template retained`)
				continue
			end
			assert(item:IsA("Model"), "Native import must be a Model")
			source = item
		end
		local old = uniqueChild(library, site.name)
		if old then
			assert(old:IsA("Model"), `{site.name} template is not a Model`)
		end
		local saved = if backup then uniqueChild(backup, site.name) else nil
		if saved then
			assert(saved:IsA("Model") and not owned(saved), "Backup slot must contain the original Model")
			assert(not old or owned(old), "Original backup exists alongside a foreign current template")
		end
		local model = Instance.new("Model")
		model.Parent = staging
		buildModel(site, source, model)
		if source then
			awaitCollisionFidelity(model)
		end
		validatePOI(model, spec, site)
		table.insert(staged, { site = site, model = model, old = old :: Model?, source = source })
	end
	return true
end)
if not built then
	staging:Destroy()
	error(`Preflight failed; originals and imports unchanged: {tostring(buildError)}`, 0)
end
if #staged == 0 then
	staging:Destroy()
	return { status = "NO CHANGES", skipped = skipped }
end

local journal: { Undo } = {}
local created: { Instance } = {}
local reports: { POIReport } = {}
-- No yields or destruction until every staged template has passed post-commit validation.
local committed, commitError = pcall(function(): boolean
	if not backup then
		local parent = uniqueChild(ServerStorage, "ModelBackups")
		if not parent then
			local made = Instance.new("Folder")
			made.Name = "ModelBackups"
			table.insert(created, made)
			made.Parent = ServerStorage
			parent = made
		end
		assert(parent and parent:IsA("Folder"), "ModelBackups must be Folder")
		local made = Instance.new("Folder")
		made.Name = BACKUP_NAME
		made:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
		table.insert(created, made)
		made.Parent = parent
		backup = made
	end
	local destination = backup :: Folder
	for _, entry in staged do
		if entry.old then
			if owned(entry.old) then
				move(journal, entry.old, staging)
			else
				assert(not uniqueChild(destination, entry.site.name), "Original backup slot occupied")
				move(journal, entry.old, destination)
			end
		end
		move(journal, entry.model, library)
		table.insert(reports, validatePOI(entry.model, spec, entry.site))
		assert(requiredModel(library, entry.site.name) == entry.model, "Installation identity mismatch")
	end
	return true
end)
if not committed then
	rollback(journal)
	for index = #created, 1, -1 do
		created[index]:Destroy()
	end
	staging:Destroy()
	error(`Install rolled back: {tostring(commitError)}`, 0)
end
for _, entry in staged do
	if entry.source then
		entry.source:Destroy()
	end
end
staging:Destroy()
local result = {
	status = "INSTALLED",
	mode = MODE,
	sites = reports,
	skipped = skipped,
	warnings = {
		"Save/reopen, native import geometry, registry startup, paths/caves/caches, Crimson pulse and device acceptance remain (verify).",
	},
}
print(HttpService:JSONEncode(result))
return result
