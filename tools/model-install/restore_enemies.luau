--!strict
--!nolint FunctionUnused
--!nolint LocalUnused
-- Puts the pre-install enemy templates back and deletes the installed rigs.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local folder = templateFolder(spec)
local backup = backupFor()
type Pair = { current: Model, saved: Model? }
local pairsToRestore: { Pair } = {}
for _, enemy in spec.enemies do
	local current = uniqueChild(folder, enemy.name)
	if current and owned(current) then
		assert(current:IsA("Model"), "Installed template is not a Model")
		local saved = if backup then uniqueChild(backup, enemy.name) else nil
		if saved then
			assert(saved:IsA("Model") and not owned(saved), "Backup slot holds an installed model")
		end
		table.insert(pairsToRestore, { current = current, saved = saved :: Model? })
	end
end
local journal: { Undo } = {}
local ok, failure = pcall(function(): boolean
	for _, pair in pairsToRestore do
		move(journal, pair.current, nil)
		if pair.saved then
			move(journal, pair.saved, folder)
			assert(requiredModel(folder, pair.saved.Name) == pair.saved, "Restored model identity mismatch")
		end
	end
	return true
end)
if not ok then
	rollback(journal)
	error(`Restore rolled back: {tostring(failure)}`, 0)
end
for _, pair in pairsToRestore do
	pair.current:Destroy()
end
if backup and #backup:GetChildren() == 0 then
	backup:Destroy()
end
local result = {
	status = if #pairsToRestore > 0 then "RESTORED" else "NO CHANGES",
	restoredModels = #pairsToRestore,
	warnings = {
		"Consumed imports are not recreated; reimport before another install. Slots with no original are removed.",
	},
}
print(HttpService:JSONEncode(result))
return result
