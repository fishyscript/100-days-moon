--!strict
--!nolint LocalUnused
--!nolint FunctionUnused
-- Generated operations include the complete shared geometry/check library.
-- Restore all eight known slots, even if a site's source files are now missing.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local library = templateFolder()
local backup = backupFor()
type Pair = { current: Model?, saved: Model? }
local pairsToRestore: { Pair } = {}
for _, name in spec.siteNames do
	local currentItem = uniqueChild(library, name)
	local savedItem = if backup then uniqueChild(backup, name) else nil
	local current: Model? = nil
	local saved: Model? = nil
	if currentItem and owned(currentItem) then
		assert(currentItem:IsA("Model"), "Owned template is not a Model")
		current = currentItem
	end
	if savedItem then
		assert(savedItem:IsA("Model") and not owned(savedItem), "Backup slot must hold the original Model")
		assert(not currentItem or current == currentItem, `Foreign current template blocks restore: {name}`)
		saved = savedItem
	end
	if saved or current then
		table.insert(pairsToRestore, { current = current, saved = saved })
	end
end
local journal: { Undo } = {}
local ok, failure = pcall(function(): boolean
	for _, pair in pairsToRestore do
		if pair.current then
			move(journal, pair.current, nil)
		end
		if pair.saved then
			move(journal, pair.saved, library)
			assert(requiredModel(library, pair.saved.Name) == pair.saved, "Restored model identity mismatch")
		end
	end
	return true
end)
if not ok then
	rollback(journal)
	error(`Restore rolled back: {tostring(failure)}`, 0)
end
for _, pair in pairsToRestore do
	if pair.current then
		pair.current:Destroy()
	end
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
