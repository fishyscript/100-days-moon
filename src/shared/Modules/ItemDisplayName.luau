--!strict

-- The game's fallback display name for ids without a displayName, e.g.
-- "RationBar" -> "RATION BAR", "Lunar_MRE" -> "LUNAR MRE". Shared so the
-- interaction prompt and the lobby index name things the same way.

local ItemDisplayName = {}

function ItemDisplayName.Humanize(identifier: string): string
	local displayName = string.gsub(identifier, "_", " ")
	displayName = string.gsub(displayName, "(%l)(%u)", "%1 %2")
	displayName = string.gsub(displayName, "(%u)(%u%l)", "%1 %2")
	displayName = string.gsub(displayName, "%s+", " ")
	return string.upper(displayName)
end

return table.freeze(ItemDisplayName)
