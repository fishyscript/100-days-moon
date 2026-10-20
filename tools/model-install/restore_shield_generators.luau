--!strict
-- __INSTALL_COMMON__

-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local library = libraryFor(spec)
checkLibraryChildren(library, spec)
local backup = backupFor()
local gameMap = uniqueChild(Workspace, "GameMap")
assert(gameMap, "Workspace.GameMap missing")
local legacy = requiredModel(gameMap, "Generator")
local changes: { string } = {}
type RestorePair = { current: Model, saved: Model, parent: Instance, name: string }
local pairsToRestore: { RestorePair } = {}

if backup then
	assert(owned(backup), "Backup is not owned by this installer; refusing changes")
end

local function prepare(parent: Instance, currentName: string, backupName: string): ()
	local current = requiredModel(parent, currentName)
	local saved = if backup then uniqueChild(backup, backupName) else nil
	if saved then
		assert(saved:IsA("Model"), `Backup {backupName} is not a Model`)
		assert(owned(current), `Current {currentName} is not an installation; refusing to delete it`)
		assert(not owned(saved), `Backup {backupName} is itself an installation; original is missing`)
		table.insert(pairsToRestore, { current = current, saved = saved, parent = parent, name = currentName })
	else
		assert(
			not owned(current),
			`Original backup missing for installed {currentName}; refusing partial destructive restore`
		)
		table.insert(changes, `{currentName}: already original / never installed`)
	end
end

-- All conflicts are checked before removing anything. Missing metadata does not
-- block restoration: the contract always contains all five configured names.
for _, name in spec.contract.templateNames do
	prepare(library, name, name)
end
prepare(legacy, "Visual", "GameMapGeneratorVisual")

type UndoMove = { item: Instance, parent: Instance?, name: string }
local undo: { UndoMove } = {}
local function move(item: Instance, parent: Instance?, name: string): ()
	table.insert(undo, { item = item, parent = item.Parent, name = item.Name })
	item.Name, item.Parent = name, parent
end

local ok, failure = pcall(function(): boolean
	for _, entry in pairsToRestore do
		move(entry.current, nil, entry.current.Name)
		move(entry.saved, entry.parent, entry.name)
		assert(uniqueChild(entry.parent, entry.name) == entry.saved, "Restore identity check failed")
		table.insert(
			changes,
			`{entry.name}: restored original; removed {tostring(entry.current:GetAttribute("InstallMode"))} installation`
		)
	end
	checkLibraryChildren(library, spec)
	return true
end)
if not ok then
	for index = #undo, 1, -1 do
		local entry = undo[index]
		entry.item.Name, entry.item.Parent = entry.name, entry.parent
	end
	error(`Restore rolled back: {tostring(failure)}`, 0)
end
for _, entry in pairsToRestore do
	entry.current:Destroy()
end
if backup and #backup:GetChildren() == 0 then
	backup:Destroy()
	table.insert(changes, "Removed empty dated backup folder; ModelBackups retained")
end
local result = {
	status = if #pairsToRestore > 0 then "RESTORED" else "NO CHANGES",
	restoredModels = #pairsToRestore,
	changes = changes,
	warnings = { "Consumed native imports are not recreated. Reimport FBX files before another import install." },
}
print(HttpService:JSONEncode(result))
return result
