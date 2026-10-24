--!strict
--!nolint FunctionUnused
-- Change MODE here, then rebuild. No scripts are inserted into the place.
local MODE: "import" | "standin" = "import"
local MIN_PART_SIZE = 0.05
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local folder = templateFolder(spec)
local backup = backupFor()
local staging = Instance.new("Folder")
staging.Name = "DetachedEnemyStaging"
type Staged = { enemy: EnemySpec, model: Model, old: Model?, source: Model? }
local staged: { Staged } = {}
local skipped: { string } = {}

local function buildRig(enemy: EnemySpec, source: Model?, model: Model): ()
	local imported: { [string]: BasePart } = {}
	local transform = CFrame.identity
	if source then
		assert(source.Archivable, "Import model must be Archivable")
		for _, item in source:GetDescendants() do
			assert(not item:IsA("LuaSourceContainer"), "Scripts forbidden in import")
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
		assert(count == #enemy.objects, "Wrong imported object count; preserve object names, do not merge")
		for _, object in enemy.objects do
			assert(imported[object.name], `Missing imported object {object.name}`)
		end
		normalizeImportScale(copy, enemy.bounds.size, enemy.importModelName)
		local fit = fitImport(imported, enemy.objects, enemy.importModelName)
		transform = CFrame.new(fit.translation) * fit.rotation
	end
	model.Name = enemy.name
	local parts: { [string]: BasePart } = {}
	for _, object in enemy.objects do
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
		for key in part:GetAttributes() do
			if key ~= "StandIn" then
				part:SetAttribute(key, nil)
			end
		end
		part.Name, part.Archivable = object.name, true
		part.PivotOffset = CFrame.identity
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = false, false, true, true
		part.CastShadow, part.Transparency, part.Reflectance, part.Massless = true, 0, 0, true
		part.MaterialVariant = ""
		part.Material = materialFor(object.material)
		part.Color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		part.Parent = model
		parts[object.name] = part
	end
	-- Invisible root, then leaders renamed to the schema's body part names.
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = vec(enemy.root.size)
	root.CFrame = CFrame.new(vec(enemy.root.center))
	root.Transparency, root.Anchored, root.CanCollide, root.CanQuery, root.CanTouch = 1, false, false, true, true
	root.Massless = false
	root.Parent = model
	model.PrimaryPart = root
	local bodies: { [string]: BasePart } = { HumanoidRootPart = root }
	for _, partName in bodyParts(enemy) do
		local partSpec = enemy.parts[partName]
		local leader = parts[partSpec.leader]
		leader.Name = partName
		leader.CanCollide = partSpec.collide
		leader.Massless = false
		bodies[partName] = leader
		for _, memberName in partSpec.members do
			if memberName ~= partSpec.leader then
				local weld = Instance.new("WeldConstraint")
				weld.Name = "DetailWeld"
				weld.Part0, weld.Part1 = leader, parts[memberName]
				weld.Parent = parts[memberName]
			end
		end
	end
	-- equipment: leader renamed to the handle, details welded, handle welded to its limb (the factory re-welds)
	local handle = parts[enemy.equipment.leader]
	handle.Name = enemy.equipment.handleName
	for _, memberName in enemy.equipment.members do
		if memberName ~= enemy.equipment.leader then
			local weld = Instance.new("WeldConstraint")
			weld.Name = "DetailWeld"
			weld.Part0, weld.Part1 = handle, parts[memberName]
			weld.Parent = parts[memberName]
		end
	end
	local equipmentWeld = Instance.new("WeldConstraint")
	equipmentWeld.Name = "EquipmentWeld"
	equipmentWeld.Part0, equipmentWeld.Part1 = bodies[enemy.equipment.limb], handle
	equipmentWeld.Parent = handle
	for _, attachment in enemy.attachments do
		local host = parts[attachment.part]
		local look = vec(attachment.look)
		local position = vec(attachment.position)
		local world = CFrame.lookAt(position, position + look)
		local item = Instance.new("Attachment")
		item.Name = attachment.name
		item.CFrame = host.CFrame:ToObjectSpace(world)
		item.Parent = host
	end
	-- R6 retains its stock frames; rig 2 uses translation-only C0/C1.
	for jointName, joint in enemy.joints do
		local part0, part1 = bodies[joint.part0], bodies[joint.part1]
		local pivot = vec(joint.position)
		local rotation = jointRotation(enemy, jointName)
		local motor = Instance.new("Motor6D")
		motor.Name = jointName
		motor.Part0, motor.Part1 = part0, part1
		motor.C0 = CFrame.new(part0.CFrame:PointToObjectSpace(pivot)) * rotation
		motor.C1 = CFrame.new(part1.CFrame:PointToObjectSpace(pivot)) * rotation
		motor.Parent = part0
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = if enemy.schema == "alien-rig-2" then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
	humanoid.HipHeight = enemy.hipHeight
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0
	humanoid.Parent = model
	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	model:SetAttribute("AssetName", enemy.importModelName)
	model:SetAttribute("SourceFBX", enemy.sourceFBX)
	model:SetAttribute("BlenderSourceOfTruth", true)
	model:SetAttribute("FrontAxis", "-Z")
	model:SetAttribute("StudioSetupVersion", if enemy.schema == "alien-rig-2" then 2 else 1)
	model:SetAttribute("RigSchema", enemy.schema)
	model:SetAttribute("InstallMode", MODE)
	model:SetAttribute("InstalledAt", os.time())
	model:SetAttribute(OWNER_ATTRIBUTE, INSTALLER)
end

local built, buildError = pcall(function(): boolean
	for _, enemy in spec.enemies do
		local source: Model? = nil
		if MODE == "import" then
			local item = uniqueChild(Workspace, enemy.importModelName)
			if not item then
				table.insert(skipped, `{enemy.name}: native import missing; current template retained`)
				continue
			end
			assert(item:IsA("Model"), "Native import must be a Model")
			source = item
		end
		local old = uniqueChild(folder, enemy.name)
		if old then
			assert(old:IsA("Model"), `{enemy.name} template is not a Model`)
		end
		local model = Instance.new("Model")
		model.Parent = staging
		buildRig(enemy, source, model)
		validateEnemy(model, spec, enemy)
		table.insert(staged, { enemy = enemy, model = model, old = old :: Model?, source = source })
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
local reports: { EnemyReport } = {}
local discarded: { Instance } = {}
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
		local old = entry.old
		if old then
			if owned(old) then
				-- a previous installation: discard, keep the first backup
				move(journal, old, staging)
				table.insert(discarded, old)
			else
				assert(not uniqueChild(destination, entry.enemy.name), "Backup slot occupied by a foreign model")
				move(journal, old, destination)
			end
		end
		move(journal, entry.model, folder)
		table.insert(reports, validateEnemy(entry.model, spec, entry.enemy))
		assert(requiredModel(folder, entry.enemy.name) == entry.model, "Installation identity mismatch")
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
	enemies = reports,
	skipped = skipped,
	warnings = {
		"Save the place to persist. Spawn, animation, attacks, corpse carry and device acceptance remain (verify).",
	},
}
print(HttpService:JSONEncode(result))
return result
