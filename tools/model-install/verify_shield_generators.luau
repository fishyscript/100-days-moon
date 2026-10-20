--!strict
-- Read-only: does not create, rename, reparent, set attributes or destroy instances.
-- __INSTALL_COMMON__

-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local failures: { string } = {}
local warnings: { string } = {}
local reports: { LevelReport } = {}
local library: Folder? = nil

local function check(label: string, action: () -> ()): ()
	local ok, failure = pcall(function(): boolean
		action()
		return true
	end)
	if not ok then
		table.insert(failures, `{label}: {tostring(failure)}`)
	end
end

check("Library", function(): ()
	library = libraryFor(spec)
	checkLibraryChildren(library :: Folder, spec)
end)
if library then
	for _, name in spec.contract.templateNames do
		check(name, function(): ()
			table.insert(reports, validateTemplate(requiredModel(library :: Folder, name), spec, levelFor(spec, name)))
		end)
		task.wait()
	end
end
check("Legacy generator", function(): ()
	local gameMap = uniqueChild(Workspace, "GameMap")
	assert(gameMap, "Workspace.GameMap missing")
	local legacy = requiredModel(gameMap, "Generator")
	requiredPart(legacy, "Root")
	for _, name in { "FuelIntake", "Collision", "CoreLightAnchor" } do
		assert(uniqueChild(legacy, name), `Legacy child missing: {name}`)
	end
	local visual = requiredModel(legacy, "Visual")
	if not owned(visual) then
		table.insert(warnings, "Legacy Visual is original / MK1 not installed")
		return
	end
	local level = levelFor(spec, spec.contract.templateNames[1])
	assert(level, "MK1 metadata unavailable")
	assert(
		uniqueChild(visual, spec.contract.rootName) == nil and visual.PrimaryPart == nil,
		"Preview must not contain GeneratorRoot"
	)
	assert(visual:GetAttribute("InstallLevelSpecId") == level.levelSpecId, "Preview spec is stale")
	local target = _anchorFor(spec, legacy)
	assert(cfClose(visual:GetPivot(), target), "Preview WorldPivot differs from runtime anchor")
	local parts = partsByName(visual, spec.contract.rootName)
	local count = 0
	for _, _part in parts do
		count += 1
	end
	assert(count == #level.objects, "Wrong preview art count")
	for _, object in level.objects do
		local part = parts[object.name]
		assert(
			part and part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch,
			`Invalid preview part {object.name}`
		)
		local center, size = partBounds(part, target)
		assert((center - vec(object.bounds.center)).Magnitude <= FIT_LIMIT, `Preview origin mismatch: {object.name}`)
		if visual:GetAttribute("InstallMode") == "standin" then
			assert((size - vec(object.bounds.size)).Magnitude <= FIT_LIMIT, `Preview size mismatch: {object.name}`)
		end
	end
	for _, group in level.groups do
		for _, member in group.members do
			local part = parts[member.name]
			local attachment = uniqueChild(part, "AnimPivot")
			assert(attachment and attachment:IsA("Attachment"), "Missing preview AnimPivot")
			assert(cfClose(part:GetPivot(), target * pivotCF(group.pivot)), "Preview part pivot mismatch")
			assert(cfClose(attachment.WorldCFrame, part:GetPivot()), "Preview attachment mismatch")
		end
	end
end)
check("Recovery backups", function(): ()
	local backup = backupFor()
	if backup then
		assert(owned(backup), "Foreign backup folder")
	end
	local function checkOriginal(name: string): ()
		assert(backup, `Missing backup folder for {name}`)
		local saved = uniqueChild(backup, name)
		assert(saved and saved:IsA("Model") and not owned(saved), `Missing or unusable original backup: {name}`)
	end
	if library then
		for _, name in spec.contract.templateNames do
			local model = requiredModel(library :: Folder, name)
			if owned(model) then
				checkOriginal(name)
			end
		end
	end
	local gameMap = uniqueChild(Workspace, "GameMap")
	if gameMap then
		local legacy = requiredModel(gameMap, "Generator")
		local visual = requiredModel(legacy, "Visual")
		if owned(visual) then
			checkOriginal("GameMapGeneratorVisual")
		end
	end
end)
for _, missing in spec.missingLevels do
	table.insert(warnings, `MK{missing.level}: {missing.reason}; only original-template contract can be checked`)
end
table.insert(
	warnings,
	"Read-only Edit inspection cannot prove mesh upload permissions, saved persistence, power transitions or mobile appearance (verify)"
)
local result =
	{ status = if #failures == 0 then "PASS" else "FAIL", failures = failures, levels = reports, warnings = warnings }
print(HttpService:JSONEncode(result))
return result
