--!strict
-- Read-only Edit inspection of the installed supply cache template.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local failures: { string } = {}
local warnings: { string } = {}
local report: CacheReport? = nil
local ok, failure = pcall(function(): ()
	local folder = uniqueChild(assetsFolder(), spec.contract.templateFolder)
	assert(folder and folder:IsA("Folder"), `Missing ServerStorage.Assets.{spec.contract.templateFolder}`)
	local current = requiredModel(folder, spec.cache.name)
	assert(owned(current), "Cache template is not an installation of this tool")
	report = validateCache(current, spec)
end)
if not ok then
	table.insert(failures, tostring(failure))
end
table.insert(
	warnings,
	"Read-only Edit verification does not prove prompts, lid motion, loot or device acceptance (verify)."
)
local result =
	{ status = if #failures == 0 then "PASS" else "FAIL", failures = failures, cache = report, warnings = warnings }
print(HttpService:JSONEncode(result))
return result
