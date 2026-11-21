--!strict
-- Run through the Studio MCP `execute_luau` in the game dev place's Edit
-- DataModel. Read-only: it prints a compact, tab-separated dump of the index
-- entries that exist only in the game place, for build_index_models.py.
--
-- Lines:
--   E  entryId  sourceClass
--   P  index  class  name  px py pz  qx qy qz qw  sx sy sz  color  material
--      transparency  reflectance  castShadow  shape  meshId  textureId
--      renderFidelity  doubleSided  materialVariant
--   S  partIndex  alphaMode  r g b  colorMap  normalMap  roughnessMap  metalnessMap
--   B  partIndex  sx sy sz  ox oy oz
--   J  part0Index  part1Index  C0 (7 numbers)  C1 (7 numbers)
--   W  partIndexA  partIndexB
--   X  partIndex  className   (a part child the builder can't copy; it stops)
-- CFrames are world space, as position plus quaternion. Part indices count
-- from 1 within an entry.

local ServerStorage = game:GetService("ServerStorage")

-- Part children that carry nothing visible, or that the dump already copies.
local COPIED_OR_HIDDEN = { "SurfaceAppearance", "BlockMesh", "JointInstance", "WeldConstraint", "Attachment" }

-- FindFirstChild, not WaitForChild: in the Edit DataModel a renamed source
-- would wait forever.
local function find(parent: Instance, name: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil then
		error(`{parent:GetFullName()}.{name} is missing`)
	end
	return child
end

local assets = find(ServerStorage, "Assets")
local itemModels = find(assets, "ItemModels")
local tools = find(itemModels, "Tools")
local worldItems = find(itemModels, "WorldItems")
local enemies = find(assets, "Enemies")

local SOURCES: { { id: string, source: Instance } } = {
	{ id = "Lunar_MRE", source = find(worldItems, "Lunar_MRE") },
	{ id = "Battery", source = find(worldItems, "Battery") },
	{ id = "SwordAlien", source = find(enemies, "SwordAlien") },
	{ id = "RifleAlien", source = find(enemies, "RifleAlien") },
	{ id = "BruteAlien", source = find(enemies, "BruteAlien") },
}
for _, name in
	{
		"Pickaxe",
		"LunarTechPickaxeT2",
		"LunarTechPickaxeT3",
		"LunarTechPickaxeT4",
		"LunarBraceletT1",
		"LunarBraceletT2",
		"LunarBraceletT3",
		"SpaceKnife",
		"EnergyRifle",
		"OxygenCapacityUpgradeT1",
		"OxygenCapacityUpgradeT2",
		"OxygenCapacityUpgradeT3",
	}
do
	table.insert(SOURCES, { id = name, source = find(tools, name) })
end
-- Field items, the Data Tape (docs/assets/field-items.md) and the Burrower, once installed. Skipped while
-- missing, so the dump still runs before their upload. IndexOnly holds models the game never
-- spawns.
local indexOnly = assets:FindFirstChild("IndexOnly")
for _, optional in
	{
		{ id = "Flare", parent = worldItems },
		{ id = "MedGel", parent = worldItems },
		{ id = "Scanner", parent = worldItems },
		{ id = "DataTape", parent = indexOnly },
		-- The Burrower (docs/assets/burrower.md), once installed.
		{ id = "BurrowerAlien", parent = enemies },
	} :: { { id: string, parent: Instance? } }
do
	local source = if optional.parent then optional.parent:FindFirstChild(optional.id) else nil
	if source ~= nil then
		table.insert(SOURCES, { id = optional.id, source = source })
	end
end

local function number(value: number, places: number): string
	local text = string.format("%." .. places .. "f", value)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	if text == "-0" then
		return "0"
	end
	return text
end

local function vector(value: Vector3): string
	return number(value.X, 4) .. " " .. number(value.Y, 4) .. " " .. number(value.Z, 4)
end

local function frame(value: CFrame): string
	local axis, angle = value:ToAxisAngle()
	local s = math.sin(angle * 0.5)
	local q = axis * s
	return vector(value.Position)
		.. " "
		.. number(q.X, 6)
		.. " "
		.. number(q.Y, 6)
		.. " "
		.. number(q.Z, 6)
		.. " "
		.. number(math.cos(angle * 0.5), 6)
end

local function asset(value: string): string
	local id = string.match(value, "^rbxassetid://(%d+)$") or string.match(value, "[?&]id=(%d+)")
	if id ~= nil then
		return id
	end
	return if value == "" then "-" else value
end

local function color(value: Color3): string
	local r = math.round(value.R * 255)
	local g = math.round(value.G * 255)
	local b = math.round(value.B * 255)
	return tostring(r * 65536 + g * 256 + b)
end

-- Set to a set of entry ids to dump only those (keeps the output small when adding entries).
local ONLY: { [string]: boolean }? = nil

local lines: { string } = {}

for _, entry in SOURCES do
	if ONLY ~= nil and not ONLY[entry.id] then
		continue
	end
	table.insert(lines, `E\t{entry.id}\t{entry.source.ClassName}`)
	local indices: { [Instance]: number } = {}
	local parts: { BasePart } = {}
	for _, descendant in entry.source:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			indices[descendant] = #parts
		end
	end
	for index, part in parts do
		local meshId, textureId, renderFidelity, doubleSided = "-", "-", "0", "0"
		if part:IsA("MeshPart") then
			meshId = asset(part.MeshId)
			textureId = asset(part.TextureID)
			renderFidelity = tostring(part.RenderFidelity.Value)
			doubleSided = if part.DoubleSided then "1" else "0"
		end
		local shape = if part:IsA("Part") then tostring(part.Shape.Value) else "-"
		table.insert(
			lines,
			table.concat({
				"P",
				tostring(index),
				part.ClassName,
				part.Name,
				frame(part.CFrame),
				vector(part.Size),
				color(part.Color),
				tostring(part.Material.Value),
				number(part.Transparency, 3),
				number(part.Reflectance, 3),
				if part.CastShadow then "1" else "0",
				shape,
				meshId,
				textureId,
				renderFidelity,
				doubleSided,
				if part.MaterialVariant == "" then "-" else part.MaterialVariant,
			}, "\t")
		)
		for _, child in part:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				table.insert(
					lines,
					table.concat({
						"S",
						tostring(index),
						tostring(child.AlphaMode.Value),
						number(child.Color.R, 4) .. " " .. number(child.Color.G, 4) .. " " .. number(child.Color.B, 4),
						asset(child.ColorMap),
						asset(child.NormalMap),
						asset(child.RoughnessMap),
						asset(child.MetalnessMap),
					}, "\t")
				)
			elseif child:IsA("BlockMesh") then
				table.insert(lines, `B\t{index}\t{vector(child.Scale)}\t{vector(child.Offset)}`)
			else
				local known = false
				for _, className in COPIED_OR_HIDDEN do
					known = known or child:IsA(className)
				end
				if not known then
					table.insert(lines, `X\t{index}\t{child.ClassName}`)
				end
			end
		end
	end
	for _, descendant in entry.source:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local a = descendant.Part0 and indices[descendant.Part0]
			local b = descendant.Part1 and indices[descendant.Part1]
			if a ~= nil and b ~= nil then
				table.insert(lines, `J\t{a}\t{b}\t{frame(descendant.C0)}\t{frame(descendant.C1)}`)
			end
		elseif descendant:IsA("WeldConstraint") then
			local a = descendant.Part0 and indices[descendant.Part0]
			local b = descendant.Part1 and indices[descendant.Part1]
			if a ~= nil and b ~= nil then
				table.insert(lines, `W\t{a}\t{b}`)
			end
		end
	end
end

return table.concat(lines, "\n")
