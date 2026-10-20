--!strict
-- Read-only Edit inspection. Chunk loaders, if listed, are separate commands.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local failures: { string } = {}
local warnings: { string } = {}
local reports: { MachineReport } = {}
local function check(label: string, action: () -> ()): ()
	local ok, failure = pcall(action)
	if not ok then table.insert(failures, `{label}: {tostring(failure)}`) end
end
check("Camp", function(): ()
	local area, map = areaFor(spec)
	local backup = backupFor()
	local center = requiredPart(requiredModel(map, "Generator"), "Root").Position
	for _, machine in spec.machines do
		check(machine.name, function(): ()
			local current = requiredModel(area, machine.name)
			if not owned(current) then
				assert(not backup or not uniqueChild(backup, machine.name), "Backup exists with foreign current model")
				table.insert(warnings, `{machine.name}: original / not installed; new-art contract not checked`)
				return
			end
			assert(backup, "Missing original backup")
			local recovery = recoveryFor(backup, machine, current)
			assert(cfClose(originFrame(current, machine), recovery.frame), "Installation moved from original footprint")
			table.insert(reports, validateMachine(current, spec, machine))
			checkReserve(current, center, spec.contract.reserveRadius)
			local attachment = promptAttachment(current, spec, machine)
			for _, prompt in recovery.prompts do assert(prompt.prompt.Parent == attachment, "Prompt not on marker Attachment") end
			if machine.kind == "fabricator" then assert(#recovery.prompts == 1, "Expected exactly one fabricator prompt") end
			if machine.camera then
				local camera = cameraFor(spec, map)
				assert(recovery.camera == camera and cfClose(camera.CFrame, recovery.frame * pivotCF(machine.camera)), "Camera marker mismatch")
			end
		end)
	end
end)
check("Existing runtime prerequisites", function(): ()
	local _, map = areaFor(spec)
	local cameras = uniqueChild(map, spec.contract.cameras)
	assert(cameras, "Missing Cams")
	-- CraftingFlowSystem gates sessions on the fabricator camera marker.
	requiredPart(cameras, spec.contract.cameraMarker)
	requiredPart(Workspace, spec.contract.playerMarker)
	local sound = uniqueChild(game:GetService("SoundService"), spec.contract.grinder.sound)
	assert(sound and sound:IsA("Sound"), "Missing configured grinder Sound")
end)
table.insert(warnings, "Read-only Edit verification does not prove persistence, crafting, animations, intake or phone/tablet/desktop acceptance (verify).")
local result = { status = if #failures == 0 then "PASS" else "FAIL", failures = failures, machines = reports, warnings = warnings }
print(HttpService:JSONEncode(result))
return result
