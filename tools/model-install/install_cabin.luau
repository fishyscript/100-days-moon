--!strict
-- Change MODE here, then rebuild. No scripts are inserted into the place.
local MODE: "import" | "standin" = "import"
local MIN_PART_SIZE = 0.02
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local cabin, contract = spec.cabin, spec.contract
local staging = Instance.new("Folder")
staging.Name = "DetachedCabinStaging"

local function buildCabin(source: Model?, model: Model): CabinFit?
	local imported: { [string]: BasePart } = {}
	local transform = CFrame.identity
	local fit: CabinFit? = nil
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
		assert(count == #cabin.objects, `Wrong imported object count {count}; preserve object names, do not merge`)
		for _, object in cabin.objects do
			assert(imported[object.name], `Missing imported object {object.name}`)
		end
		normalizeImportScale(copy, cabin.bounds.size, cabin.importModelName)
		local result = fitCabin(imported, cabin.objects, cabin.importModelName)
		transform = CFrame.new(result.translation) * result.rotation
		fit = result
	end
	model.Name = cabin.name
	local root = Instance.new("Part")
	root.Name = contract.rootName
	root.Size = Vector3.one * ROOT_SIZE
	root.CFrame = CFrame.identity
	root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = true, false, false, false
	root.Transparency, root.CastShadow = 1, false
	root.Parent = model
	model.PrimaryPart = root
	for _, item in cabin.attachments do
		local attachment = Instance.new("Attachment")
		attachment.Name = item.name
		local direction = item.direction
		attachment.CFrame = if direction
			then CFrame.lookAlong(vec(item.position), vec(direction))
			else CFrame.new(vec(item.position))
		attachment.Parent = root
	end
	for _, object in cabin.objects do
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
		part.CastShadow, part.Transparency, part.Reflectance = object.castShadow, object.transparency, 0
		part.MaterialVariant = ""
		part.Material = materialFor(object.material)
		part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		part:SetAttribute(contract.partAttribute, object.part)
		part.Parent = model
	end
	model:SetAttribute("AssetName", cabin.name)
	model:SetAttribute("SourceFBX", cabin.sourceFBX)
	model:SetAttribute("BlenderSourceOfTruth", true)
	model:SetAttribute("FrontAxis", "-Z")
	model:SetAttribute("InstallMode", MODE)
	model:SetAttribute("InstalledAt", os.time())
	model:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
	return fit
end

local source: Model? = nil
if MODE == "import" then
	local item = uniqueChild(Workspace, cabin.importModelName)
	assert(item and item:IsA("Model"), `Import Workspace.{cabin.importModelName} missing`)
	source = item
end
local model = Instance.new("Model")
model.Parent = staging
local fit: CabinFit? = nil
local built, buildError = pcall(function(): ()
	fit = buildCabin(source, model)
	validateCabin(model, spec)
end)
if not built then
	staging:Destroy()
	error(`Preflight failed; nothing changed: {tostring(buildError)}`, 0)
end

local created: { Instance } = {}
local replaced: Instance? = nil
local committed, commitError = pcall(function(): ()
	local folder = templateFolder(spec, created)
	assert(folder, "Template folder missing")
	local old = uniqueChild(folder, cabin.name)
	if old then
		assert(owned(old), "A foreign model holds the template name; refusing changes")
		replaced = old
		old.Parent = staging
	end
	model.Parent = folder
	assert(requiredModel(folder, cabin.name) == model, "Installation identity mismatch")
end)
if not committed then
	local folder = templateFolder(spec)
	if replaced and folder then
		replaced.Parent = folder
	end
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
local report = validateCabin(model, spec)
local warnings = table.clone(report.warnings)
table.insert(warnings, "Save the place to persist. Lighting, seating and device acceptance remain (verify).")
local result = {
	status = "INSTALLED",
	mode = MODE,
	cabin = report,
	fit = if fit then { yaw = fit.yaw, rms = fit.rms, maximum = fit.maximum } else nil,
	warnings = warnings,
}
print(HttpService:JSONEncode(result))
return result
