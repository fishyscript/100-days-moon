--!strict
--!nolint LocalUnused
--!nolint FunctionUnused
-- Generated operations include the complete shared geometry/check library.
-- Read-only Edit inspection. Spec chunk loaders, if listed, are separate commands.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local sitesByName: { [string]: POISpec } = {}
for _, site in spec.sites do
	sitesByName[site.name] = site
end
local failures: { string } = {}
local warnings: { string } = {}
local reports: { POIReport } = {}
for _, name in spec.siteNames do
	local ok, failure = pcall(function(): boolean
		local site = sitesByName[name]
		assert(site, "Metadata MISSING; rebuild after this site is complete")
		local current = requiredModel(templateFolder(), name)
		local report = validatePOI(current, spec, site)
		local backup = backupFor()
		local saved = if backup then uniqueChild(backup, name) else nil
		if saved then
			assert(saved:IsA("Model") and not owned(saved), "Backup slot must hold the original Model")
		end
		for _, warning in report.warnings do
			table.insert(warnings, `{name}: {warning}`)
		end
		table.insert(reports, report)
		return true
	end)
	if ok then
		print(`PASS {name}`)
	else
		local message = `{name}: {tostring(failure)}`
		table.insert(failures, message)
		print(`FAIL {message}`)
	end
end
table.insert(
	warnings,
	"Read-only Edit checks do not prove persistence, registry startup, generation seed 104729, navigation, caves/caches, Crimson pulse or phone/desktop LOD appearance (verify)."
)
local result =
	{ status = if #failures == 0 then "PASS" else "FAIL", sites = reports, failures = failures, warnings = warnings }
print(HttpService:JSONEncode(result))
return result
