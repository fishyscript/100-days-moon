--!strict

-- Run explicitly in Game's Edit command bar. Not mapped into production.
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local function prepare(): { string }
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Prepare materials in Studio Edit mode")
	assert(game.PlaceId == 114300851838412, "Use the Game place")
	local library = ServerStorage:FindFirstChild("LunarTerrainArtSamplesV3")
	assert(library ~= nil, "Import the approved V3 sample library first")
	local materials = library:FindFirstChild("Materials")
	assert(materials ~= nil, "V3 Materials folder is missing")
	local result: { string } = {}
	for _, entry in
		{
			{ source = "PreviewRegolith", target = Enum.Material.Rock },
			{ source = "PreviewBedrock", target = Enum.Material.Slate },
			{ source = "PreviewBasalt", target = Enum.Material.Basalt },
		}
	do
		local source = materials:FindFirstChild(entry.source)
		assert(source ~= nil and source:IsA("MaterialVariant"), `Missing {entry.source}`)
		local name = `Chunk3Review_{entry.target.Name}`
		local previous = materials:FindFirstChild(name)
		assert(previous == nil or previous:GetAttribute("TerrainChunk3ReviewOwned") == true, `Name collision: {name}`)
		local clone = (source :: MaterialVariant):Clone()
		clone.Name = name
		clone.BaseMaterial = entry.target
		clone:SetAttribute("TerrainChunk3ReviewOwned", true)
		if previous ~= nil then
			previous:Destroy()
		end
		clone.Parent = materials
		table.insert(result, name)
	end
	return result
end

return prepare
