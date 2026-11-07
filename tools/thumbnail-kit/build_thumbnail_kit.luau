--!strict
-- Builds the thumbnail artist's kit from the game dev place and leaves it,
-- selected, at ServerStorage.100DaysMoon_ThumbnailKit for the human to save
-- with right-click > Save to File. Delete the folder after saving.
--
-- Run through the Studio MCP `execute_luau` in the game place's Edit
-- DataModel. Studio can't write files, and the Studio MCP blocks HttpService
-- calls to localhost ("not in the Assistant HTTP allowlist", 2026-11-07), so
-- the save is manual. Nothing else in the place changes: every source is
-- cloned, and an earlier kit folder is replaced.
--
-- The kit holds 3D models and effects only:
--   * Every kind loses scripts, sounds, prompts, remotes, touch and
--     pathfinding objects.
--   * Static models also lose invisible collision and marker boxes and their
--     attributes and tags; every part is anchored and the pivot is the base
--     centre.
--   * Rigs keep their joints; only HumanoidRootPart is anchored, so they can
--     be posed.
--   * Effects keep their attributes (VFXEmit reads EmitCount, EmitDelay and
--     the tween timings from them) and their invisible parts.
-- Rows are packed from each item's bounds on the ground plane (Y = 0), so
-- nothing overlaps when the file is inserted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Selection = game:GetService("Selection")
local SerializationService = game:GetService("SerializationService")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local KIT_NAME = "100DaysMoon_ThumbnailKit"
local ITEM_GAP = 6
local ROW_GAP = 14

-- Gameplay, interaction and sound objects; none of them is a model.
local REMOVED_CLASSES = {
	"LuaSourceContainer",
	"Sound",
	"SoundGroup",
	"AudioPlayer",
	"AudioEmitter",
	"AudioListener",
	"AudioFader",
	"Wire",
	"ProximityPrompt",
	"ClickDetector",
	"DragDetector",
	"TouchTransmitter",
	"PathfindingModifier",
	"RemoteEvent",
	"UnreliableRemoteEvent",
	"RemoteFunction",
	"BindableEvent",
	"BindableFunction",
	"KeyframeSequence",
}
-- An invisible part holding one of these, or a visible part, is kept.
local VISUAL_CLASSES = {
	"ParticleEmitter",
	"Beam",
	"Trail",
	"Light",
	"Decal",
	"SurfaceGui",
	"BillboardGui",
	"Highlight",
	"SelectionBox",
	"HandleAdornment",
	"Fire",
	"Smoke",
	"Sparkles",
	"Bone",
}

-- static: anchored model, invisible boxes and metadata removed.
-- rig: Humanoid model, joints kept, metadata removed.
-- vfx: effect template, kept whole apart from REMOVED_CLASSES.
type Kind = "static" | "rig" | "vfx"

type Entry = {
	source: Instance,
	name: string,
	kind: Kind,
	-- Height of the pivot above the ground, for effects only.
	lift: number?,
}

type Placed = {
	item: PVInstance,
	kind: Kind,
	lift: number,
}

local function find(root: Instance, path: { string }): Instance
	local current = root
	for _, name in path do
		local child = current:FindFirstChild(name)
		if child == nil then
			error(`{current:GetFullName()}.{name} is missing`)
		end
		current = child
	end
	return current
end

local function isAny(instance: Instance, classes: { string }): boolean
	for _, className in classes do
		if instance:IsA(className) then
			return true
		end
	end
	return false
end

local function destroyAll(list: { Instance })
	for _, instance in list do
		instance:Destroy()
	end
end

local function selfAndDescendants(root: Instance): { Instance }
	local list = root:GetDescendants()
	table.insert(list, 1, root)
	return list
end

-- Clone() silently drops non-Archivable descendants, so refuse them.
local function cloneWhole(source: Instance): Instance
	for _, instance in selfAndDescendants(source) do
		if not instance.Archivable then
			error(`{instance:GetFullName()} is not Archivable and would be left out`)
		end
	end
	local copy: Instance? = source:Clone()
	assert(copy ~= nil, `{source:GetFullName()} did not clone`)
	return copy
end

local function stripMetadata(root: Instance)
	for _, instance in selfAndDescendants(root) do
		for name in instance:GetAttributes() do
			instance:SetAttribute(name, nil)
		end
		for _, tag in instance:GetTags() do
			instance:RemoveTag(tag)
		end
	end
end

local function removeInteraction(root: Instance)
	local doomed: { Instance } = {}
	for _, descendant in root:GetDescendants() do
		if isAny(descendant, REMOVED_CLASSES) then
			table.insert(doomed, descendant)
		end
	end
	destroyAll(doomed)
end

local function partOf(value: any): BasePart?
	if typeof(value) ~= "Instance" then
		return nil
	elseif value:IsA("BasePart") then
		return value
	elseif value:IsA("Attachment") and value.Parent ~= nil and value.Parent:IsA("BasePart") then
		return value.Parent
	end
	return nil
end

-- Parts an effect, constraint or adornment points at.
local function referencedParts(root: Instance): { [BasePart]: boolean }
	local referenced: { [BasePart]: boolean } = {}
	for _, descendant in root:GetDescendants() do
		local holder = descendant :: any
		local targets = {}
		if descendant:IsA("Beam") or descendant:IsA("Trail") or descendant:IsA("Constraint") then
			targets = { holder.Attachment0, holder.Attachment1 }
		elseif
			descendant:IsA("Highlight")
			or descendant:IsA("SurfaceGui")
			or descendant:IsA("BillboardGui")
			or descendant:IsA("PVAdornment")
		then
			targets = { holder.Adornee }
		end
		for _, target in targets do
			local part = partOf(target)
			if part ~= nil then
				referenced[part] = true
			end
		end
	end
	return referenced
end

local function keepsInvisiblePart(part: BasePart, referenced: { [BasePart]: boolean }): boolean
	if referenced[part] then
		return true
	end
	for _, descendant in part:GetDescendants() do
		if isAny(descendant, VISUAL_CLASSES) then
			return true
		elseif descendant:IsA("BasePart") and descendant.Transparency < 1 then
			return true
		end
	end
	return false
end

-- Collision boxes, hitboxes, prompt anchors and invisible roots.
local function removeInvisibleParts(root: Instance)
	local referenced = referencedParts(root)
	local doomed: { Instance } = {}
	for _, descendant in root:GetDescendants() do
		if
			descendant:IsA("BasePart")
			and descendant.Transparency >= 1
			and not keepsInvisiblePart(descendant, referenced)
		then
			table.insert(doomed, descendant)
		end
	end
	destroyAll(doomed)

	-- A destroyed part keeps its joints' references, so test membership.
	local orphans: { Instance } = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			local joint = descendant :: any
			local part0: Instance? = joint.Part0
			local part1: Instance? = joint.Part1
			if part0 == nil or part1 == nil or not part0:IsDescendantOf(root) or not part1:IsDescendantOf(root) then
				table.insert(orphans, descendant)
			end
		end
	end
	destroyAll(orphans)

	-- Deepest first, so a folder emptied by its child's removal goes too.
	local folders: { Instance } = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("Folder") then
			table.insert(folders, descendant)
		end
	end
	for index = #folders, 1, -1 do
		if #folders[index]:GetChildren() == 0 then
			folders[index]:Destroy()
		end
	end
end

local function prepareParts(root: Instance, anchorAll: boolean)
	for _, descendant in selfAndDescendants(root) do
		if descendant:IsA("BasePart") then
			descendant.Locked = false
			if anchorAll then
				descendant.Anchored = true
			end
		end
	end
end

local function corners(part: BasePart, into: { Vector3 })
	local half = part.Size / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(into, part.CFrame:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)))
			end
		end
	end
end

-- World-axis bounds. Visible parts only when asked and any exist, so a rig's
-- root part or a model's leftover boxes don't move it off the ground.
local function bounds(root: Instance, visibleOnly: boolean): (Vector3, Vector3)
	local visible: { Vector3 }, all: { Vector3 } = {}, {}
	for _, descendant in selfAndDescendants(root) do
		if descendant:IsA("BasePart") then
			corners(descendant, all)
			if descendant.Transparency < 1 then
				corners(descendant, visible)
			end
		end
	end
	local points: { Vector3 } = if visibleOnly and #visible > 0 then visible else all
	assert(#points > 0, `{root:GetFullName()} has no parts`)
	local low, high = points[1], points[1]
	for _, point in points do
		low = low:Min(point)
		high = high:Max(point)
	end
	return low, high
end

local function toolToModel(tool: Instance): Model
	local model = Instance.new("Model")
	model.Name = tool.Name
	for _, child in tool:GetChildren() do
		child.Parent = model
	end
	tool:Destroy()
	return model
end

local function prepare(entry: Entry): Placed
	local copy = cloneWhole(entry.source)
	local item: Instance = if copy:IsA("Tool") then toolToModel(copy) else copy
	item.Name = entry.name
	removeInteraction(item)

	if entry.kind == "static" then
		assert(item:IsA("Model"), `{entry.name} must be a Model`)
		stripMetadata(item)
		removeInvisibleParts(item)
		prepareParts(item, true)
		item.PrimaryPart = nil
		local low, high = bounds(item, true)
		item.WorldPivot = CFrame.new((low.X + high.X) / 2, low.Y, (low.Z + high.Z) / 2)
	elseif entry.kind == "rig" then
		assert(item:IsA("Model"), `{entry.name} must be a Model`)
		stripMetadata(item)
		prepareParts(item, false)
		local root = item:FindFirstChild("HumanoidRootPart")
		assert(root ~= nil and root:IsA("BasePart"), `{entry.name} has no HumanoidRootPart`)
		root.Anchored = true
	else
		assert(item:IsA("PVInstance"), `{entry.name} is a {item.ClassName}, not a Model or part`)
		prepareParts(item, true)
	end
	return { item = item :: PVInstance, kind = entry.kind, lift = entry.lift or 0 }
end

-- An attachment-only effect needs a part to sit on.
local function wrapAttachment(source: Instance, name: string, lift: number): Placed
	local holder = Instance.new("Part")
	holder.Name = name
	holder.Size = Vector3.one
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	local copy = cloneWhole(source)
	removeInteraction(copy)
	copy.Parent = holder
	return { item = holder, kind = "vfx", lift = lift }
end

-- Packs one row along +X, starting at x = 0, and returns the next row's z.
-- Models and rigs stand on the ground; effects keep their pivot `lift` studs
-- above it, since their pivot is the ground point they play from.
local function layRow(row: { Placed }, rowZ: number): number
	local depth = 0
	local extents: { { low: Vector3, high: Vector3 } } = {}
	for index, placed in row do
		local low, high = bounds(placed.item, placed.kind ~= "vfx")
		extents[index] = { low = low, high = high }
		depth = math.max(depth, high.Z - low.Z)
	end
	local cursor = 0
	for index, placed in row do
		local low, high = extents[index].low, extents[index].high
		local pivot = placed.item:GetPivot()
		local dy = if placed.kind == "vfx" then placed.lift - pivot.Position.Y else -low.Y
		local delta = Vector3.new(cursor - low.X, dy, rowZ + depth / 2 - (low.Z + high.Z) / 2)
		placed.item:PivotTo(pivot + delta)
		cursor += high.X - low.X + ITEM_GAP
	end
	return rowZ + depth + ROW_GAP
end

local assets = find(ServerStorage, { "Assets" })
local generators = find(assets, { "HighFidelityPipeline" })
local tools = find(assets, { "ItemModels", "Tools" })
local enemies = find(assets, { "Enemies" })
local vfx = find(ReplicatedStorage, { "Shared", "Assets", "VFX" })
local gameMap = find(Workspace, { "GameMap" })
-- The same rule as AstronautFactory.EnsureTemplate: players and rescued
-- astronauts use StarterCharacter when the place has one.
local astronaut = StarterPlayer:FindFirstChild("StarterCharacter") or find(assets, { "RescueAstronautTemplate" })

local kit = Instance.new("Folder")
kit.Name = KIT_NAME
local rows: { { Placed } } = {}

local function addFolder(name: string, groups: { { Placed } })
	local folder = Instance.new("Folder")
	folder.Name = name
	for _, group in groups do
		for _, placed in group do
			placed.item.Parent = folder
		end
		table.insert(rows, group)
	end
	folder.Parent = kit
end

local function prepareAll(entries: { Entry }): { Placed }
	local placed: { Placed } = {}
	for _, entry in entries do
		table.insert(placed, prepare(entry))
	end
	return placed
end

local shieldRow = prepareAll({
	{ source = find(generators, { "MK1_Lunar_Shield_Generator" }), name = "ShieldGenerator_MK1", kind = "static" },
	{
		source = find(generators, { "MK2_Lunar_Shield_Generator_Enhanced" }),
		name = "ShieldGenerator_MK2",
		kind = "static",
	},
	{ source = find(generators, { "MK3_Lunar_Shield_Generator" }), name = "ShieldGenerator_MK3", kind = "static" },
	{ source = find(generators, { "MK4_Lunar_Shield_Generator" }), name = "ShieldGenerator_MK4", kind = "static" },
	{ source = find(generators, { "MK5_Lunar_Shield_Generator" }), name = "ShieldGenerator_MK5", kind = "static" },
})
table.insert(shieldRow, wrapAttachment(find(vfx, { "FuelAtt" }), "GeneratorFuelBurstVFX", 4))
-- In game the dome's centre sits on the ground at the generator.
local shieldEffects = prepareAll({
	{ source = find(gameMap, { "ShieldVisual" }), name = "ShieldDome", kind = "vfx" },
	{ source = find(vfx, { "ShieldCollapse" }), name = "ShieldCollapseVFX", kind = "vfx" },
})
addFolder("ShieldGenerator", { shieldRow, shieldEffects })

addFolder("CampMachines", {
	prepareAll({
		{ source = find(gameMap, { "CraftArea", "Fabricator" }), name = "Fabricator", kind = "static" },
		{ source = find(gameMap, { "CraftArea", "Grinder" }), name = "Grinder", kind = "static" },
		{ source = find(assets, { "Caches", "SupplyCache" }), name = "SupplyCache", kind = "static" },
	}),
})

addFolder("Characters", {
	prepareAll({
		{ source = astronaut, name = "Astronaut", kind = "rig" },
		{ source = find(enemies, { "SwordAlien" }), name = "Alien_Scythe", kind = "rig" },
		{ source = find(enemies, { "BruteAlien" }), name = "Alien_Brute", kind = "rig" },
		{ source = find(enemies, { "RifleAlien" }), name = "Alien_Lancer", kind = "rig" },
	}),
})

local toolEntries: { Entry } = {}
for _, pair in
	{
		{ "Pickaxe", "Pickaxe_T1" },
		{ "LunarTechPickaxeT2", "Pickaxe_T2" },
		{ "LunarTechPickaxeT3", "Pickaxe_T3" },
		{ "LunarTechPickaxeT4", "Pickaxe_T4" },
		{ "EnergyRifle", "EnergyRifle" },
		{ "SpaceKnife", "SpaceKnife" },
		{ "LunarBraceletT1", "LunarBracelet_T1" },
		{ "LunarBraceletT2", "LunarBracelet_T2" },
		{ "LunarBraceletT3", "LunarBracelet_T3" },
	}
do
	table.insert(toolEntries, { source = find(tools, { pair[1] }), name = pair[2], kind = "static" })
end
addFolder("Tools", { prepareAll(toolEntries) })

-- One row per ore, every size in the row (nodes, chunks, fragments).
local ores = Instance.new("Folder")
ores.Name = "Ores"
for _, path in
	{
		{ "Metals", "Coal" },
		{ "Metals", "Iron" },
		{ "Metals", "Silver" },
		{ "Metals", "Gold" },
		{ "Metals", "Bismuth" },
		{ "Crystals", "Lunacite" },
		{ "Crystals", "Crimsonite" },
		{ "Crystals", "Veridite" },
		{ "Crystals", "Rosalight" },
	}
do
	local source = find(assets, { "Resources", path[1], path[2] })
	local group = Instance.new("Model")
	group.Name = source.Name
	local sizes = source:GetChildren()
	table.sort(sizes, function(a: Instance, b: Instance): boolean
		return a.Name < b.Name
	end)
	local entries: { Entry } = {}
	for _, child in sizes do
		if not child:IsA("Model") then
			error(`{child:GetFullName()} is a {child.ClassName}; ore sizes must be Models`)
		end
		table.insert(entries, { source = child :: Instance, name = child.Name, kind = "static" })
	end
	local row = prepareAll(entries)
	for _, placed in row do
		placed.item.Parent = group
	end
	table.insert(rows, row)
	group.Parent = ores
end
ores.Parent = kit

addFolder("Vehicles", {
	prepareAll({
		{
			source = find(ReplicatedStorage, { "Shared", "Assets", "Cinematics", "RunIntro", "Shuttle_Selene12" }),
			name = "Shuttle_Selene12",
			kind = "static",
		},
	}),
})

addFolder("RaidVFX", {
	prepareAll({
		{ source = find(vfx, { "RaidLanding" }), name = "RaidLandingVFX", kind = "vfx" },
		{ source = find(vfx, { "Explosion" }), name = "ExplosionVFX", kind = "vfx", lift = 6 },
	}),
})

local rowZ = 0
for _, row in rows do
	rowZ = layRow(row, rowZ)
end

local function census(roots: { Instance }): ({ [string]: number }, { [string]: number })
	local counts: { [string]: number } = { instances = 0, forbidden = 0, meshParts = 0, emitters = 0 }
	local classes: { [string]: number } = {}
	for _, root in roots do
		for _, instance in selfAndDescendants(root) do
			counts.instances += 1
			classes[instance.ClassName] = (classes[instance.ClassName] or 0) + 1
			if isAny(instance, REMOVED_CLASSES) then
				counts.forbidden += 1
			end
			if instance:IsA("MeshPart") then
				counts.meshParts += 1
			end
			if instance:IsA("ParticleEmitter") then
				counts.emitters += 1
			end
		end
	end
	return counts, classes
end

local before = census({ kit })
assert(before.forbidden == 0, "the kit still has scripts, sounds or prompts")

local bytes: buffer = SerializationService:SerializeInstancesAsync({ kit })
local restored = SerializationService:DeserializeInstancesAsync(bytes)
local after, classes = census(restored)
destroyAll(restored)
assert(after.forbidden == 0, "the serialized kit has scripts, sounds or prompts")
assert(after.instances == before.instances, `round trip kept {after.instances} of {before.instances} instances`)

local previous = ServerStorage:FindFirstChild(KIT_NAME)
if previous ~= nil then
	previous:Destroy()
end
kit.Parent = ServerStorage
Selection:Set({ kit })

local classNames = {}
for className, count in classes do
	table.insert(classNames, `{className}={count}`)
end
table.sort(classNames)
local lines = {
	`ServerStorage.{KIT_NAME} is selected; it serializes to {buffer.len(bytes)} bytes`,
	`instances {after.instances}, MeshParts {after.meshParts}, ParticleEmitters {after.emitters}, forbidden {after.forbidden}`,
	`classes: {table.concat(classNames, ", ")}`,
}
for _, folder in kit:GetChildren() do
	local names = {}
	for _, child in folder:GetChildren() do
		table.insert(names, child.Name)
	end
	table.insert(lines, `{folder.Name}: {table.concat(names, ", ")}`)
end
local low, high = bounds(kit, false)
table.insert(lines, `kit spans {low} to {high}`)
return table.concat(lines, "\n")
