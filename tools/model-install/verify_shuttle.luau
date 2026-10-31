--!strict
-- Read-only Edit inspection of the installed Selene 12 template.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local failures: { string } = {}
local report: ShuttleReport? = nil
local ok, failure = pcall(function(): ()
	local folder = templateFolder(spec)
	assert(folder, "Missing template folder")
	report = validateShuttle(requiredModel(folder, spec.shuttle.name), spec)
end)
if not ok then
	table.insert(failures, tostring(failure))
end
local result = {
	status = if #failures == 0 then "PASS" else "FAIL",
	failures = failures,
	shuttle = report,
	warnings = { "Read-only Edit verification does not prove the cutscene, lighting or device acceptance (verify)." },
}
print(HttpService:JSONEncode(result))
return result
