--!strict
-- Removes the installed supply cache template and puts any pre-install template back.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local folder = uniqueChild(assetsFolder(), spec.contract.templateFolder)
local backup = backupFor()
local current = if folder then uniqueChild(folder, spec.cache.name) else nil
local restored = 0
if current and owned(current) then
	local saved = if backup then uniqueChild(backup, spec.cache.name) else nil
	local journal: { Undo } = {}
	local ok, failure = pcall(function(): ()
		move(journal, current, nil)
		if saved and folder then
			move(journal, saved, folder)
		end
	end)
	if not ok then
		rollback(journal)
		error(`Restore rolled back: {tostring(failure)}`, 0)
	end
	current:Destroy()
	restored = 1
end
if backup and #backup:GetChildren() == 0 then
	backup:Destroy()
end
if folder and #folder:GetChildren() == 0 and restored == 1 then
	folder:Destroy()
end
local result = { status = if restored > 0 then "RESTORED" else "NO CHANGES", restored = restored }
print(HttpService:JSONEncode(result))
return result
