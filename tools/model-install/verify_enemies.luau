--!strict
--!nolint FunctionUnused
--!nolint LocalUnused
-- Read-only Edit inspection of the installed alien rigs.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local failures: { string } = {}
local warnings: { string } = {}
local reports: { EnemyReport } = {}
local function check(label: string, action: () -> ()): ()
	local ok, failure = pcall(function(): boolean
		action()
		return true
	end)
	if not ok then
		table.insert(failures, `{label}: {tostring(failure)}`)
	end
end
check("Enemies", function(): ()
	local folder = templateFolder(spec)
	local backup = backupFor()
	for _, enemy in spec.enemies do
		check(enemy.name, function(): ()
			local current = requiredModel(folder, enemy.name)
			if not owned(current) then
				table.insert(warnings, `{enemy.name}: original / not installed; rig contract not checked`)
				return
			end
			local report = validateEnemy(current, spec, enemy)
			for _, warning in report.warnings do
				table.insert(warnings, warning)
			end
			table.insert(reports, report)
			if backup then
				local saved = uniqueChild(backup, enemy.name)
				if saved then
					assert(saved:IsA("Model") and not owned(saved), "Backup slot holds an installed model")
				end
			end
		end)
	end
end)
table.insert(
	warnings,
	"Read-only Edit verification does not prove spawning, animation, projectiles, corpses or device acceptance (verify)."
)
local result =
	{ status = if #failures == 0 then "PASS" else "FAIL", failures = failures, enemies = reports, warnings = warnings }
print(HttpService:JSONEncode(result))
return result
