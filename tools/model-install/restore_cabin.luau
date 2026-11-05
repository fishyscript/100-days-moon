--!strict
-- Removes the installed Selene 12 cabin template, and the folders it needed if they're now empty.
-- __INSTALL_COMMON__
-- stylua: ignore
local spec: Spec = HttpService:JSONDecode(__INSTALL_SPEC__) :: Spec
checkSpec(spec)
local folder = templateFolder(spec)
local current = if folder then uniqueChild(folder, spec.cabin.name) else nil
local removed = 0
if folder and current then
	assert(owned(current), "A foreign model holds the template name; refusing changes")
	current:Destroy()
	removed = 1
	-- RunIntro usually still holds the shuttle. Assets holds other Studio-owned folders, so only
	-- the two below it are candidates.
	local parent: Instance? = folder.Parent
	if #folder:GetChildren() == 0 then
		folder:Destroy()
		if parent and #parent:GetChildren() == 0 then
			parent:Destroy()
		end
	end
end
local result = { status = if removed > 0 then "RESTORED" else "NO CHANGES", removed = removed }
print(HttpService:JSONEncode(result))
return result
