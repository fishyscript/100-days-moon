--!strict
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local area, map = areaFor(spec)
local backup = backupFor()
type Pair = { current: Model, recovery: Recovery }
local pairsToRestore: { Pair } = {}
-- Recovery uses recorded instances/frames, not current geometry or rig metadata.
for _, machine in spec.machines do
	local current = requiredModel(area, machine.name)
	local saved = if backup then uniqueChild(backup, machine.name) else nil
	if saved then
		local recovery = recoveryFor(backup :: Folder, machine, current)
		if recovery.camera then assert(recovery.camera == cameraFor(spec, map), "Camera identity changed") end
		table.insert(pairsToRestore, { current = current, recovery = recovery })
	else
		assert(not owned(current), "Original backup missing; refusing partial restore")
	end
end
local journal: { Undo } = {}
local ok, failure = pcall(function(): ()
	for _, pair in pairsToRestore do
		local recovery = pair.recovery
		for _, prompt in recovery.prompts do move(journal, prompt.prompt, prompt.parent) end
		move(journal, pair.current, nil)
		move(journal, recovery.saved, area)
		if recovery.camera then
			assert(recovery.cameraFrame, "Missing camera frame")
			setCamera(journal, recovery.camera, recovery.cameraFrame, nil)
		end
		assert(requiredModel(area, recovery.saved.Name) == recovery.saved, "Restored model identity mismatch")
		for _, prompt in recovery.prompts do assert(prompt.prompt.Parent == prompt.parent, "Restored prompt identity mismatch") end
	end
end)
if not ok then
	rollback(journal)
	error(`Restore rolled back: {tostring(failure)}`, 0)
end
for _, pair in pairsToRestore do
	pair.current:Destroy()
	pair.recovery.record:Destroy()
end
if backup then
	local records = uniqueChild(backup, "Records")
	if records and #records:GetChildren() == 0 then records:Destroy() end
	if #backup:GetChildren() == 0 then backup:Destroy() end
end
local result = { status = if #pairsToRestore > 0 then "RESTORED" else "NO CHANGES",
	restoredModels = #pairsToRestore, warnings = { "Consumed imports are not recreated; reimport before another install." } }
print(HttpService:JSONEncode(result))
return result
