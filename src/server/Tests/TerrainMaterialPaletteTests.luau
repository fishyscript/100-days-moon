--!strict

local MaterialService = game:GetService("MaterialService")
local TerrainWriter = require(script.Parent.Parent.Modules.TerrainWriter)

local Tests = {}

function Tests.Run(): { checks: number }
	local snapshot = TerrainWriter.CaptureMaterialPalette()
	local before = {}
	local expected = {
		{ material = Enum.Material.Rock, variant = "LunarV3_Regolith" },
		{ material = Enum.Material.Slate, variant = "LunarV3_Bedrock" },
		{ material = Enum.Material.Basalt, variant = "LunarV3_Basalt" },
		{ material = Enum.Material.CrackedLava, variant = "LunarV3_Altered" },
	}
	for _, entry in expected do
		local material = entry.material
		before[material] = {
			color = workspace.Terrain:GetMaterialColor(material),
			variant = MaterialService:GetBaseMaterialOverride(material),
		}
	end
	local ok, failure = pcall(function()
		TerrainWriter.ApplyMaterialPalette()
		for _, entry in expected do
			local material = entry.material
			assert(
				MaterialService:GetBaseMaterialOverride(material) == entry.variant,
				"Terrain must apply the saved rough material override"
			)
			assert(
				workspace.Terrain:GetMaterialColor(material) == Color3.new(1, 1, 1),
				"Terrain shared-map tint must be white"
			)
		end
		TerrainWriter.RestoreMaterialPalette(snapshot)
		for material, previous in before do
			assert(
				MaterialService:GetBaseMaterialOverride(material) == previous.variant,
				"Rollback must restore the previous material override"
			)
			assert(
				workspace.Terrain:GetMaterialColor(material) == previous.color,
				"Rollback must restore previous tint"
			)
		end
	end)
	for material, previous in before do
		MaterialService:SetBaseMaterialOverride(material, previous.variant)
		workspace.Terrain:SetMaterialColor(material, previous.color)
	end
	assert(ok, tostring(failure))
	return { checks = #expected * 4 }
end

return Tests
