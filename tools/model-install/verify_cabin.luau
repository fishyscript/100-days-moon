--!strict
-- Read-only Edit inspection of the installed Selene 12 cabin template.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local failures: { string } = {}
local report: CabinReport? = nil
local ok, failure = pcall(function(): ()
	local folder = templateFolder(spec)
	assert(folder, "Missing template folder")
	report = validateCabin(requiredModel(folder, spec.cabin.name), spec)
end)
if not ok then
	table.insert(failures, tostring(failure))
end
local warnings: { string } = if report then table.clone(report.warnings) else {}
table.insert(
	warnings,
	"Read-only Edit verification does not prove the cutscene, lighting or device acceptance (verify)."
)
local result = {
	status = if #failures == 0 then "PASS" else "FAIL",
	failures = failures,
	cabin = report,
	warnings = warnings,
}
print(HttpService:JSONEncode(result))
return result
