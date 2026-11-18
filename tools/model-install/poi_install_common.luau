--!strict
-- Build-time include; run generated commands. Contract: POIAssetRegistry and MapGenerationConfig.ASSETS.
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local INSTALLER = "POIs_2026_10_21_v1"
local OWNER_ATTRIBUTE = "POIInstaller"
local BACKUP_NAME = "POIs_Pre2026_10_21"
local FIT_LIMIT = 0.05
local POSITION_TOLERANCE = 0.01
local APRON = 10
-- __MODEL_COMMON__

type POIObjectSpec = ObjectSpec & { tags: { string } }
type CollisionSpec = {
	name: string,
	center: Triple,
	size: Triple,
	yawDegrees: number,
	pitchDegrees: number,
	optionalCave: boolean,
}
type SocketSpec = { name: string, position: Triple, yawDegrees: number }
type POISpec = {
	name: string,
	poiId: string,
	variantId: string,
	importModelName: string,
	sourceFBX: string,
	specId: string,
	footprint: { number },
	objects: { POIObjectSpec },
	bounds: Bounds,
	triangles: number,
	collision: { CollisionSpec },
	sockets: { [string]: { SocketSpec } },
	optionalCaveObjects: { string },
	neon: { string },
}
type Spec = {
	schemaVersion: number,
	placeId: number,
	specId: string,
	sites: { POISpec },
	siteNames: { string },
	missingSites: { { name: string, poiId: string, missingFiles: { string } } },
	contract: { crimsonTag: string },
}
type POIReport = {
	name: string,
	mode: string,
	parts: number,
	objects: number,
	colliders: number,
	sockets: number,
	trianglesFromSpec: number,
	warnings: { string },
}
local SITE_NAMES = {
	"CrashedCargoLander_V3",
	"AbandonedDrillSite_V3",
	"RoverConvoyWreck_V3",
	"CrimsonImpactAnomaly_V3",
	"BuriedResearchHabitat_V3",
	"BrokenRidgeRelay_V3",
	"BrokenMassDriver_V3",
	"CrimsonContainmentSite_V3",
	"CrashedProbe_V3",
}
local SOCKET_FOLDERS = {
	"Entrances",
	"EnemySpawns",
	"LootSpawns",
	"ConsumableSpawns",
	"AstronautSpawns",
	"OreRegions",
	"NarrativeProps",
	"GameplaySockets",
}
local RESERVED_RUNTIME_ATTRIBUTES = {
	"WorldBandReady",
	"WorldOriginalTransparency",
	"WorldOriginalCanCollide",
	"WorldOriginalCanQuery",
}

local function owned(item: Instance): boolean
	return item:GetAttribute(OWNER_ATTRIBUTE) == INSTALLER
end

local function checkSpec(spec: Spec): ()
	assert(game.PlaceId == 114300851838412 and spec.placeId == game.PlaceId, "Dev place 114300851838412 only")
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Studio Edit mode only; stop Play")
	assert(spec.schemaVersion == 1 and #spec.siteNames == #SITE_NAMES, "Wrong POI spec")
	for index, name in SITE_NAMES do
		assert(spec.siteNames[index] == name, "Unexpected POI site names")
	end
	local seen: { [string]: boolean } = {}
	for _, site in spec.sites do
		assert(table.find(SITE_NAMES, site.name) and not seen[site.name], "Unknown/duplicate POI")
		assert(
			site.variantId == "V3" and site.name == `{site.poiId}_V3` and site.importModelName == site.poiId,
			"Wrong POI identity"
		)
		assert(#site.objects > 0 and #site.collision > 0, "Empty POI geometry")
		assert(#site.footprint == 2 and site.footprint[1] > 0 and site.footprint[2] > 0, "Wrong footprint")
		seen[site.name] = true
	end
end

local function requiredFolder(parent: Instance, name: string): Folder
	local item = uniqueChild(parent, name)
	assert(item and item:IsA("Folder"), `Expected Folder {parent:GetFullName()}.{name}`)
	return item
end

local function templateFolder(): Folder
	return requiredFolder(requiredFolder(ServerStorage, "Assets"), "POIs")
end

local function backupFor(): Folder?
	local parent = uniqueChild(ServerStorage, "ModelBackups")
	if not parent then
		return nil
	end
	assert(parent:IsA("Folder"), "ModelBackups must be Folder")
	local backup = uniqueChild(parent, BACKUP_NAME)
	if not backup then
		return nil
	end
	assert(backup:IsA("Folder") and owned(backup), "Foreign POI backup; refusing changes")
	return backup
end

local function materialFor(name: string): Enum.Material
	for _, value in Enum.Material:GetEnumItems() do
		if value.Name == name then
			return value :: Enum.Material
		end
	end
	error(`Unknown palette material {name}`)
end

local function collisionCF(box: CollisionSpec): CFrame
	return CFrame.new(vec(box.center))
		* CFrame.Angles(0, math.rad(box.yawDegrees), 0)
		* CFrame.Angles(math.rad(box.pitchDegrees), 0, 0)
end

local function socketCF(socket: SocketSpec): CFrame
	return CFrame.new(vec(socket.position)) * CFrame.Angles(0, math.rad(socket.yawDegrees), 0)
end

local function checkPointBounds(point: Vector3, footprint: { number }, geometry: boolean, label: string): ()
	local half = Vector2.new(footprint[1], footprint[2]) * 0.5
	local outside = Vector2.new(math.max(0, math.abs(point.X) - half.X), math.max(0, math.abs(point.Z) - half.Y))
	assert(outside.Magnitude <= APRON + POSITION_TOLERANCE, `{label}: outside Footprint and Terrain apron`)
	local radius = half.Magnitude + (if geometry then APRON else 0)
	assert(Vector2.new(point.X, point.Z).Magnitude <= radius + POSITION_TOLERANCE, `{label}: outside placement radius`)
end

local function checkGeometry(part: BasePart, root: BasePart, site: POISpec): ()
	local half = part.Size * 0.5
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local corner = root.CFrame:PointToObjectSpace(
					part.CFrame:PointToWorldSpace(Vector3.new(half.X * x, half.Y * y, half.Z * z))
				)
				checkPointBounds(corner, site.footprint, true, part:GetFullName())
			end
		end
	end
end

local function validatePOI(model: Model, spec: Spec, site: POISpec): POIReport
	assert(owned(model) and model.Archivable and model.Name == site.name, "Not an owned Archivable POI installation")
	assert(
		model:GetAttribute("PrefabSchemaVersion") == 1
			and model:GetAttribute("POIId") == site.poiId
			and model:GetAttribute("VariantId") == "V3",
		"Wrong prefab attributes"
	)
	assert(
		model:GetAttribute("AssetName") == site.name
			and model:GetAttribute("SourceFBX") == site.sourceFBX
			and model:GetAttribute("POISpecId") == site.specId,
		"Wrong source or stale spec; rebuild/reinstall"
	)
	assert(
		model:GetAttribute("BlenderSourceOfTruth") == true
			and model:GetAttribute("FrontAxis") == "-Z"
			and model:GetAttribute("StudioSetupVersion") == 1
			and typeof(model:GetAttribute("InstalledAt")) == "number",
		"Wrong installer metadata"
	)
	local mode = model:GetAttribute("InstallMode")
	assert(mode == "import" or mode == "standin", "Invalid install mode")
	local allowed: { [Instance]: boolean } = { [model] = true }
	local function folder(parent: Instance, name: string): Folder
		local found = requiredFolder(parent, name)
		allowed[found] = true
		return found
	end
	local function marker(part: BasePart, frame: CFrame, size: Vector3, collides: boolean): ()
		allowed[part] = true
		assert(part:IsA("Part") and #part:GetChildren() == 0, `Marker must be a leaf Part: {part.Name}`)
		assert(
			cfClose(part.CFrame, frame) and (part.Size - size).Magnitude < AXIS_EPSILON,
			`Wrong marker transform {part.Name}`
		)
		assert(
			part.Anchored
				and part.Transparency == 1
				and part.CanCollide == collides
				and part.CanQuery == collides
				and not part.CanTouch
				and not part.CastShadow,
			`Wrong marker flags {part.Name}`
		)
	end
	assert(#model:GetChildren() == 5, "POI must contain exactly PlacementRoot, Footprint, Visuals, Collision, Sockets")
	local root = requiredPart(model, "PlacementRoot")
	marker(root, CFrame.identity, Vector3.one, false)
	assert(model.PrimaryPart == root and cfClose(model:GetPivot(), CFrame.identity), "Wrong PrimaryPart/pivot")
	marker(
		requiredPart(model, "Footprint"),
		CFrame.new(0, -0.25, 0),
		Vector3.new(site.footprint[1], 0.5, site.footprint[2]),
		false
	)
	local visuals, collision, sockets = folder(model, "Visuals"), folder(model, "Collision"), folder(model, "Sockets")
	local optionalVisuals, optionalCollision = folder(visuals, "OptionalCave"), folder(collision, "OptionalCave")
	local warnings: { string } = {}
	if mode == "standin" then
		table.insert(warnings, "Stand-in contract check only; restore before saving/playing (verify).")
	end
	for _, object in site.objects do
		local parent = if table.find(site.optionalCaveObjects, object.name) then optionalVisuals else visuals
		local part = requiredPart(parent, object.name)
		allowed[part] = true
		assert(
			#part:GetChildren() == 0
				and part.Anchored
				and not part.CanCollide
				and not part.CanTouch
				and not part.CanQuery,
			`Wrong visual hierarchy/flags {part.Name}`
		)
		assert(
			part.CastShadow and part.Transparency == 0 and part.Reflectance == 0,
			`Wrong visual appearance {part.Name}`
		)
		assert(
			part.Material.Name == object.material and part.MaterialVariant == "",
			`Wrong palette material {part.Name}`
		)
		local color = Color3.fromRGB(object.colorRGB[1], object.colorRGB[2], object.colorRGB[3])
		assert(
			math.abs(part.Color.R - color.R) + math.abs(part.Color.G - color.G) + math.abs(part.Color.B - color.B)
				< AXIS_EPSILON,
			`Wrong palette color {part.Name}`
		)
		if mode == "standin" then
			assert(part:IsA("Part") and part:GetAttribute("StandIn") == true, "Wrong stand-in")
		else
			assert(
				part:IsA("MeshPart")
					and part.MeshId ~= ""
					and part.TextureID == ""
					and part:GetAttribute("StandIn") == nil,
				"Invalid persistent mesh"
			)
			assert(
				part.RenderFidelity == Enum.RenderFidelity.Automatic
					and part.CollisionFidelity == Enum.CollisionFidelity.Box,
				"Wrong mesh fidelity"
			)
		end
		local center, size = partBounds(part, root.CFrame)
		assert((center - vec(object.bounds.center)).Magnitude <= FIT_LIMIT, `Art centre mismatch {part.Name}`)
		if (size - vec(object.bounds.size)).Magnitude > FIT_LIMIT then
			assert(mode == "import", `Stand-in size mismatch {part.Name}`)
			table.insert(warnings, `Imported Size-box envelope differs from vertex bounds: {part.Name} (verify)`)
		end
		assert(
			CollectionService:HasTag(part, spec.contract.crimsonTag)
				== (table.find(object.tags, spec.contract.crimsonTag) ~= nil),
			`Wrong Crimson tag {part.Name}`
		)
		if table.find(site.neon, object.name) then
			assert(part.Material == Enum.Material.Neon, `Missing Neon on {part.Name}`)
		end
		checkGeometry(part, root, site)
	end
	for _, box in site.collision do
		local part = requiredPart(if box.optionalCave then optionalCollision else collision, box.name)
		marker(part, collisionCF(box), vec(box.size), true)
		checkGeometry(part, root, site)
	end
	assert(#sockets:GetChildren() == #SOCKET_FOLDERS, "Wrong socket folder count")
	local socketCount = 0
	for _, folderName in SOCKET_FOLDERS do
		local socketFolder = folder(sockets, folderName)
		local entries = site.sockets[folderName]
		assert(entries and #socketFolder:GetChildren() == #entries, `Wrong socket count {folderName}`)
		for _, socket in entries do
			local part = requiredPart(socketFolder, socket.name)
			marker(part, socketCF(socket), Vector3.one, false)
			checkPointBounds(root.CFrame:PointToObjectSpace(part.Position), site.footprint, false, part:GetFullName())
			socketCount += 1
		end
	end
	local count = 0
	local instances: { Instance } = { model }
	for _, item in model:GetDescendants() do
		table.insert(instances, item)
	end
	for _, item in instances do
		assert(allowed[item] and item.Archivable, `Unexpected/non-Archivable instance {item:GetFullName()}`)
		assert(
			not item:IsA("LuaSourceContainer") and not item:IsA("ProximityPrompt") and not item:IsA("ClickDetector"),
			"Runtime behavior forbidden in POI prefabs"
		)
		for _, attribute in RESERVED_RUNTIME_ATTRIBUTES do
			assert(item:GetAttribute(attribute) == nil, `Reserved runtime attribute {attribute} on {item.Name}`)
		end
		if item:IsA("BasePart") then
			count += 1
		end
	end
	assert(count == #site.objects + #site.collision + socketCount + 2, "Wrong POI part count")
	return {
		name = site.name,
		mode = mode,
		parts = count,
		objects = #site.objects,
		colliders = #site.collision,
		sockets = socketCount,
		trianglesFromSpec = site.triangles,
		warnings = warnings,
	}
end

type Undo = () -> ()
local function move(journal: { Undo }, item: Instance, parent: Instance?): ()
	local before = item.Parent
	table.insert(journal, function(): ()
		item.Parent = before
	end)
	item.Parent = parent
end

local function rollback(journal: { Undo }): ()
	for index = #journal, 1, -1 do
		journal[index]()
	end
end
