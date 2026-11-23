--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DecorCatalog = require(ReplicatedStorage.Shared.Config.DecorCatalog)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)

export type BuildOptions = {
	includeFallbackOreTemplates: boolean?,
}

export type AssetLibrary = {
	root: Folder,
	pois: Folder,
	decor: Folder,
	oreVisuals: Folder?,
	poiTemplatesByName: { [string]: Model },
	decorTemplatesByName: { [string]: Model },
	oreTemplatesByName: { [string]: Model },
	templatePartCount: number,
}

local PrimitiveWorldAssetFactory = {}

local ASSETS = GameConfig.MAP_GENERATION.ASSETS
local TEMPLATE_VERSION = 1
local MARKER_SIZE = Vector3.new(0.5, 0.5, 0.5)

local COLOR = {
	basalt = Color3.fromRGB(42, 47, 54),
	metalDark = Color3.fromRGB(45, 53, 61),
	metal = Color3.fromRGB(91, 104, 114),
	metalLight = Color3.fromRGB(150, 165, 171),
	orange = Color3.fromRGB(224, 111, 43),
	orangeDark = Color3.fromRGB(132, 62, 32),
	cyan = Color3.fromRGB(68, 218, 229),
	cyanDark = Color3.fromRGB(26, 96, 108),
	crimson = Color3.fromRGB(181, 38, 52),
	crimsonBright = Color3.fromRGB(240, 65, 78),
}

local ORE_COLORS: { [string]: Color3 } = {
	Coal = Color3.fromRGB(49, 52, 57),
	Iron = Color3.fromRGB(180, 94, 47),
	Silver = Color3.fromRGB(205, 223, 230),
	Bismuth = Color3.fromRGB(156, 92, 204),
	Gold = Color3.fromRGB(232, 174, 43),
	Rosalite = Color3.fromRGB(236, 105, 164),
	Veridite = Color3.fromRGB(57, 196, 119),
	Lunacite = Color3.fromRGB(64, 170, 224),
	Crimsonite = Color3.fromRGB(221, 43, 61),
}

local function makeFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function configureNoninteractive(part: BasePart, castShadow: boolean)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = castShadow
	part.Massless = true
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Shape = shape or Enum.PartType.Block
	configureNoninteractive(part, true)
	part.Parent = parent
	return part
end

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): WedgePart
	local part = Instance.new("WedgePart")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	configureNoninteractive(part, true)
	part.Parent = parent
	return part
end

local function makeBeam(
	parent: Instance,
	name: string,
	first: Vector3,
	second: Vector3,
	thickness: number,
	color: Color3,
	material: Enum.Material
): Part
	local delta = second - first
	local length = math.max(delta.Magnitude, 0.05)
	local midpoint = (first + second) * 0.5
	return makePart(
		parent,
		name,
		Vector3.new(thickness, thickness, length),
		CFrame.lookAt(midpoint, second),
		color,
		material,
		nil
	)
end

local function makeMarker(parent: Instance, name: string, cframe: CFrame): Part
	local part = makePart(parent, name, MARKER_SIZE, cframe, Color3.new(), Enum.Material.SmoothPlastic, nil)
	part.Transparency = 1
	part.CastShadow = false
	return part
end

local function makeCollider(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local part = makePart(parent, name, size, cframe, Color3.new(), Enum.Material.SmoothPlastic, nil)
	part.Transparency = 1
	part.CanCollide = true
	part.CanQuery = true
	part.CastShadow = false
	return part
end

local function setVisualAccent(part: BasePart, transparency: number?)
	part.Material = Enum.Material.Neon
	part.Transparency = transparency or 0
	part.CastShadow = false
end

local function countBaseParts(root: Instance): number
	local count = if root:IsA("BasePart") then 1 else 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

local function makePOIShell(poiId: string, footprintSize: Vector2): (Model, Folder, Folder, Folder)
	local model = Instance.new("Model")
	model.Name = `{poiId}_V3`
	model.Archivable = true
	model:SetAttribute("PrefabSchemaVersion", ASSETS.PREFAB_SCHEMA_VERSION)
	model:SetAttribute("POIId", poiId)
	model:SetAttribute("VariantId", "V3")
	model:SetAttribute("PrimitiveWorldAsset", true)
	model:SetAttribute("PrimitiveTemplateVersion", TEMPLATE_VERSION)

	local placementRoot = makeMarker(model, ASSETS.PLACEMENT_ROOT_NAME, CFrame.identity)
	local footprint = makeMarker(model, ASSETS.FOOTPRINT_NAME, CFrame.new(0, -0.25, 0))
	footprint.Size = Vector3.new(footprintSize.X, 0.5, footprintSize.Y)
	model.PrimaryPart = placementRoot

	local visuals = makeFolder(ASSETS.VISUALS_FOLDER_NAME, model)
	local collision = makeFolder(ASSETS.COLLISION_FOLDER_NAME, model)
	local sockets = makeFolder(ASSETS.SOCKETS_FOLDER_NAME, model)
	for _, folderName in ASSETS.SOCKET_FOLDER_NAMES do
		makeFolder(folderName, sockets)
	end
	makeFolder("NarrativeProps", sockets)
	makeFolder("GameplaySockets", sockets)
	return model, visuals, collision, sockets
end

local function socket(sockets: Folder, folderName: string, name: string, cframe: CFrame)
	local folder = sockets:FindFirstChild(folderName)
	assert(folder ~= nil and folder:IsA("Folder"), `Missing socket folder {folderName}`)
	makeMarker(folder, name, cframe)
end

local function buildCargoLander(): Model
	local model, visuals, collision, sockets = makePOIShell("CrashedCargoLander", Vector2.new(82, 62))

	makePart(
		visuals,
		"LanderHull",
		Vector3.new(23, 7, 14),
		CFrame.new(0, 5.2, 0),
		COLOR.metalDark,
		Enum.Material.Metal,
		nil
	)
	makeWedge(
		visuals,
		"DamagedNose",
		Vector3.new(9, 6, 14),
		CFrame.new(15, 4.7, 0) * CFrame.Angles(0, math.rad(90), 0),
		COLOR.metal,
		Enum.Material.Metal
	)
	makePart(
		visuals,
		"HullStripe",
		Vector3.new(18, 1.1, 14.1),
		CFrame.new(-1, 5.5, 0),
		COLOR.orange,
		Enum.Material.Metal,
		nil
	)
	makePart(
		visuals,
		"CargoRamp",
		Vector3.new(12, 0.8, 10),
		CFrame.new(-15, 1.6, 0) * CFrame.Angles(0, 0, math.rad(-8)),
		COLOR.metal,
		Enum.Material.DiamondPlate,
		nil
	)
	makeBeam(
		visuals,
		"LandingLegLeft",
		Vector3.new(-6, 3, -7),
		Vector3.new(-11, 0.7, -11),
		1.1,
		COLOR.metalLight,
		Enum.Material.Metal
	)
	makeBeam(
		visuals,
		"LandingLegRight",
		Vector3.new(-6, 3, 7),
		Vector3.new(-11, 0.7, 11),
		1.1,
		COLOR.metalLight,
		Enum.Material.Metal
	)
	makeBeam(
		visuals,
		"BrokenLandingLeg",
		Vector3.new(8, 3, -7),
		Vector3.new(14, 1.2, -9),
		1.1,
		COLOR.metalLight,
		Enum.Material.Metal
	)
	makeBeam(
		visuals,
		"DetachedLeg",
		Vector3.new(15, 0.8, -12),
		Vector3.new(22, 1.3, -17),
		1,
		COLOR.metalLight,
		Enum.Material.Metal
	)

	for index, position in
		{
			Vector3.new(-12, 2, 13),
			Vector3.new(-17, 2, 15),
			Vector3.new(-20, 2, 10),
		}
	do
		local crate = makePart(
			visuals,
			`CargoContainer_{string.format("%02d", index)}`,
			Vector3.new(5, 4, 5),
			CFrame.new(position) * CFrame.Angles(0, math.rad(index * 17), 0),
			COLOR.orangeDark,
			Enum.Material.DiamondPlate,
			nil
		)
		crate:SetAttribute("EnvironmentalStoryProp", true)
		makePart(
			visuals,
			`CargoBand_{string.format("%02d", index)}`,
			Vector3.new(5.1, 0.55, 5.1),
			crate.CFrame,
			COLOR.orange,
			Enum.Material.Metal,
			nil
		)
	end

	makePart(
		visuals,
		"FuelCellRack",
		Vector3.new(7, 3, 4),
		CFrame.new(-5, 2, 11),
		COLOR.metal,
		Enum.Material.Metal,
		nil
	)
	for index = 1, 3 do
		makePart(
			visuals,
			`FuelCellCanister_{string.format("%02d", index)}`,
			Vector3.new(1.2, 1.2, 3),
			CFrame.new(-7 + index * 1.8, 2.2, 11),
			COLOR.cyanDark,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	makeBeam(
		visuals,
		"AntennaMast",
		Vector3.new(5, 8.5, 2),
		Vector3.new(7, 16, 3),
		0.55,
		COLOR.metalLight,
		Enum.Material.Metal
	)
	makePart(
		visuals,
		"BrokenAntennaDish",
		Vector3.new(4.5, 0.5, 4.5),
		CFrame.new(9, 13, 5) * CFrame.Angles(math.rad(18), 0, math.rad(24)),
		COLOR.metalLight,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	local beacon = makePart(
		visuals,
		"EmergencyBeacon",
		Vector3.new(1.2, 2.4, 1.2),
		CFrame.new(-10, 8.3, -4),
		COLOR.orange,
		Enum.Material.Neon,
		nil
	)
	setVisualAccent(beacon)
	makeBeam(
		visuals,
		"Hose",
		Vector3.new(-7, 0.6, 9),
		Vector3.new(-14, 0.45, 6),
		0.3,
		COLOR.cyanDark,
		Enum.Material.SmoothPlastic
	)
	for index = 1, 5 do
		local x = 20 + index * 4
		makeWedge(
			visuals,
			`ImpactTrailFragment_{string.format("%02d", index)}`,
			Vector3.new(2.5 + index * 0.2, 0.7, 3),
			CFrame.new(x, 0.25, (index % 2 == 0) and 4 or -3) * CFrame.Angles(0, math.rad(index * 31), 0),
			COLOR.metalDark,
			Enum.Material.Metal
		)
	end

	makeCollider(collision, "HullCollider", Vector3.new(28, 7, 15), CFrame.new(2, 4, 0))
	makeCollider(collision, "RampCollider", Vector3.new(12, 1, 10), CFrame.new(-15, 1.8, 0))
	makeCollider(collision, "CargoCollider", Vector3.new(14, 4, 11), CFrame.new(-16, 2, 13))

	socket(sockets, "Entrances", "Entrance_01", CFrame.new(-29, 1, 0) * CFrame.Angles(0, math.rad(-90), 0))
	socket(sockets, "EnemySpawns", "Enemy_01", CFrame.new(23, 3, 18))
	socket(sockets, "LootSpawns", "Loot_01", CFrame.new(-8, 2, 10))
	socket(sockets, "ConsumableSpawns", "Consumable_01", CFrame.new(-17, 3, 14))
	socket(sockets, "AstronautSpawns", "Astronaut_01", CFrame.new(-4, 3, -9) * CFrame.Angles(0, math.rad(165), 0))
	socket(sockets, "AstronautSpawns", "Astronaut_02", CFrame.new(14, 3, 8) * CFrame.Angles(0, math.rad(-75), 0))
	socket(sockets, "OreRegions", "OreRegion_01", CFrame.new(24, 3, -17))
	socket(sockets, "NarrativeProps", "NarrativeProp_01", CFrame.new(32, 0.5, 0))
	return model
end

local function buildDrillSite(): Model
	local model, visuals, collision, sockets = makePOIShell("AbandonedDrillSite", Vector2.new(88, 68))

	makePart(
		visuals,
		"DrillBase",
		Vector3.new(20, 2.5, 17),
		CFrame.new(4, 1.5, 0),
		COLOR.metalDark,
		Enum.Material.DiamondPlate,
		nil
	)
	for side = -1, 1, 2 do
		makeBeam(
			visuals,
			`MastLeg_{side}`,
			Vector3.new(1, 2, side * 5),
			Vector3.new(1, 24, side * 3),
			1.2,
			COLOR.metal,
			Enum.Material.Metal
		)
		makeBeam(
			visuals,
			`MastBrace_{side}`,
			Vector3.new(1, 5, side * 5),
			Vector3.new(1, 17, -side * 3),
			0.65,
			COLOR.orangeDark,
			Enum.Material.Metal
		)
	end
	makeBeam(
		visuals,
		"MastCrown",
		Vector3.new(1, 24, -3),
		Vector3.new(1, 24, 3),
		1.1,
		COLOR.orange,
		Enum.Material.Metal
	)
	makePart(
		visuals,
		"DrillRail",
		Vector3.new(2.4, 19, 2.4),
		CFrame.new(1, 12, 0),
		COLOR.metalLight,
		Enum.Material.Metal,
		nil
	)
	makePart(
		visuals,
		"DrillHead",
		Vector3.new(5, 5, 5),
		CFrame.new(1, 5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR.orangeDark,
		Enum.Material.DiamondPlate,
		Enum.PartType.Cylinder
	)
	makePart(
		visuals,
		"DrillBit",
		Vector3.new(2, 7, 2),
		CFrame.new(1, 1.8, 0),
		COLOR.metalLight,
		Enum.Material.Metal,
		nil
	)
	makePart(
		visuals,
		"PowerBox",
		Vector3.new(8, 7, 6),
		CFrame.new(-12, 3.6, 8) * CFrame.Angles(0, math.rad(-12), 0),
		COLOR.metalDark,
		Enum.Material.Metal,
		nil
	)
	makePart(
		visuals,
		"PowerBoxDoor",
		Vector3.new(0.4, 5, 4.5),
		CFrame.new(-8, 3.5, 8),
		COLOR.orange,
		Enum.Material.Metal,
		nil
	)
	for index, position in
		{
			Vector3.new(-13, 1.5, -9),
			Vector3.new(-18, 1.5, -7),
			Vector3.new(-16, 1.5, -13),
		}
	do
		makePart(
			visuals,
			`SampleContainer_{string.format("%02d", index)}`,
			Vector3.new(3.5, 3, 3.5),
			CFrame.new(position) * CFrame.Angles(0, math.rad(index * 21), 0),
			COLOR.metal,
			Enum.Material.Metal,
			nil
		)
	end
	for side = -1, 1, 2 do
		local lightHousing = makePart(
			visuals,
			`FloodlightHousing_{side}`,
			Vector3.new(2.8, 1.8, 1.4),
			CFrame.new(-5, 9, side * 7) * CFrame.Angles(math.rad(-18), 0, 0),
			COLOR.orangeDark,
			Enum.Material.Metal,
			nil
		)
		local light = makePart(
			visuals,
			`FloodlightLens_{side}`,
			Vector3.new(2.2, 1.2, 0.25),
			lightHousing.CFrame * CFrame.new(0, 0, -0.82),
			COLOR.cyan,
			Enum.Material.Neon,
			nil
		)
		setVisualAccent(light, if side < 0 then 0.25 else 0.65)
	end
	makeBeam(
		visuals,
		"CollapsedScaffoldA",
		Vector3.new(10, 0.8, -12),
		Vector3.new(22, 7, -18),
		0.8,
		COLOR.metal,
		Enum.Material.Metal
	)
	makeBeam(
		visuals,
		"CollapsedScaffoldB",
		Vector3.new(11, 0.8, -17),
		Vector3.new(23, 4, -11),
		0.8,
		COLOR.metal,
		Enum.Material.Metal
	)
	makeBeam(
		visuals,
		"CableBundleA",
		Vector3.new(-9, 0.5, 7),
		Vector3.new(-2, 0.4, 2),
		0.35,
		COLOR.cyanDark,
		Enum.Material.SmoothPlastic
	)
	makeBeam(
		visuals,
		"CableBundleB",
		Vector3.new(-10, 0.45, 8),
		Vector3.new(-1, 0.35, 4),
		0.28,
		COLOR.orangeDark,
		Enum.Material.SmoothPlastic
	)
	for index = 1, 7 do
		makeWedge(
			visuals,
			`ExtractionRock_{string.format("%02d", index)}`,
			Vector3.new(2 + index * 0.35, 1.5 + (index % 3), 2.2),
			CFrame.new(13 + index * 2.2, 0.6, -7 + (index % 3) * 4)
				* CFrame.Angles(math.rad(index * 7), math.rad(index * 29), math.rad(index * 3)),
			COLOR.basalt,
			Enum.Material.Basalt
		)
	end

	makeCollider(collision, "DrillBaseCollider", Vector3.new(21, 3, 18), CFrame.new(4, 1.5, 0))
	makeCollider(collision, "MastCollider", Vector3.new(5, 24, 9), CFrame.new(1, 12, 0))
	makeCollider(collision, "PowerBoxCollider", Vector3.new(8, 7, 6), CFrame.new(-12, 3.5, 8))

	socket(sockets, "Entrances", "Entrance_01", CFrame.new(34, 2, 0) * CFrame.Angles(0, math.rad(90), 0))
	socket(sockets, "EnemySpawns", "Enemy_01", CFrame.new(24, 3, 16) * CFrame.Angles(0, math.rad(130), 0))
	socket(sockets, "LootSpawns", "Loot_01", CFrame.new(-13, 2, -10))
	socket(sockets, "ConsumableSpawns", "Consumable_01", CFrame.new(-12, 4, 8))
	socket(sockets, "AstronautSpawns", "Astronaut_01", CFrame.new(12, 3, 10) * CFrame.Angles(0, math.rad(-120), 0))
	socket(sockets, "AstronautSpawns", "Astronaut_02", CFrame.new(26, 3, -9) * CFrame.Angles(0, math.rad(75), 0))
	socket(sockets, "OreRegions", "OreRegion_01", CFrame.new(18, -2, 0) * CFrame.Angles(0, math.rad(90), 0))
	socket(sockets, "NarrativeProps", "NarrativeProp_01", CFrame.new(1, 8, 0))
	socket(sockets, "GameplaySockets", "ChamberCenter", CFrame.new(39, -2, 0) * CFrame.Angles(0, math.rad(90), 0))
	return model
end

local function makeRover(visuals: Folder, prefix: string, origin: Vector3, yawDegrees: number, damagedSide: number)
	local rotation = CFrame.Angles(0, math.rad(yawDegrees), 0)
	local bodyCFrame = CFrame.new(origin) * rotation
	makePart(visuals, `{prefix}_Body`, Vector3.new(15, 3.5, 9), bodyCFrame, COLOR.metalDark, Enum.Material.Metal, nil)
	makePart(
		visuals,
		`{prefix}_Cab`,
		Vector3.new(7, 4.5, 8),
		bodyCFrame * CFrame.new(-2, 3.8, 0),
		COLOR.metal,
		Enum.Material.Metal,
		nil
	)
	makePart(
		visuals,
		`{prefix}_EmergencyStripe`,
		Vector3.new(15.2, 0.7, 9.2),
		bodyCFrame * CFrame.new(0, 0.2, 0),
		COLOR.orange,
		Enum.Material.Metal,
		nil
	)
	for axle = -1, 1, 2 do
		for side = -1, 1, 2 do
			if not (axle == damagedSide and side == damagedSide) then
				makePart(
					visuals,
					`{prefix}_Wheel_{axle}_{side}`,
					Vector3.new(2.8, 2.8, 1.4),
					bodyCFrame * CFrame.new(axle * 5, -1.2, side * 5.1) * CFrame.Angles(0, math.rad(90), 0),
					COLOR.basalt,
					Enum.Material.Rubber,
					Enum.PartType.Cylinder
				)
			end
		end
	end
	makeBeam(
		visuals,
		`{prefix}_NavigationMast`,
		bodyCFrame:PointToWorldSpace(Vector3.new(3, 2, 0)),
		bodyCFrame:PointToWorldSpace(Vector3.new(5, 10, 0)),
		0.45,
		COLOR.metalLight,
		Enum.Material.Metal
	)
end

local function buildRoverConvoy(): Model
	local model, visuals, collision, sockets = makePOIShell("RoverConvoyWreck", Vector2.new(108, 72))
	makeRover(visuals, "LeadRover", Vector3.new(-15, 3.2, -4), 18, 1)
	makeRover(visuals, "RearRover", Vector3.new(17, 2.8, 9), -32, -1)
	makePart(
		visuals,
		"DetachedWheel",
		Vector3.new(3.2, 3.2, 1.6),
		CFrame.new(-1, 1.7, -18) * CFrame.Angles(math.rad(15), math.rad(75), math.rad(10)),
		COLOR.basalt,
		Enum.Material.Rubber,
		Enum.PartType.Cylinder
	)
	makePart(
		visuals,
		"CargoSled",
		Vector3.new(18, 1.5, 10),
		CFrame.new(32, 1, -9) * CFrame.Angles(0, math.rad(-18), math.rad(6)),
		COLOR.metalDark,
		Enum.Material.DiamondPlate,
		nil
	)
	for index = 1, 4 do
		makePart(
			visuals,
			`ConvoyCrate_{string.format("%02d", index)}`,
			Vector3.new(4.5, 3.5, 4.5),
			CFrame.new(24 + index * 5, 3, -10 + (index % 2) * 5) * CFrame.Angles(0, math.rad(index * 23), 0),
			if index == 1 then COLOR.orange else COLOR.metal,
			Enum.Material.Metal,
			nil
		)
	end
	makeBeam(
		visuals,
		"BrokenRouteMarker",
		Vector3.new(-35, 0.5, 14),
		Vector3.new(-31, 6.5, 18),
		0.55,
		COLOR.orange,
		Enum.Material.Metal
	)
	local beacon = makePart(
		visuals,
		"DistressBeacon",
		Vector3.new(1.5, 3.2, 1.5),
		CFrame.new(10, 5.5, -15),
		COLOR.orange,
		Enum.Material.Neon,
		nil
	)
	setVisualAccent(beacon)
	makeBeam(
		visuals,
		"BrokenNavigationMast",
		Vector3.new(6, 0.7, -16),
		Vector3.new(14, 1.2, -21),
		0.5,
		COLOR.metalLight,
		Enum.Material.Metal
	)
	for index = 1, 8 do
		makeWedge(
			visuals,
			`FailureTrail_{string.format("%02d", index)}`,
			Vector3.new(2.5, 0.5, 3.5),
			CFrame.new(-33 - index * 3.5, 0.2, -7 + (index % 3) * 3) * CFrame.Angles(0, math.rad(index * 37), 0),
			COLOR.metalDark,
			Enum.Material.Metal
		)
	end

	makeCollider(
		collision,
		"LeadRoverCollider",
		Vector3.new(16, 6, 10),
		CFrame.new(-15, 3, -4) * CFrame.Angles(0, math.rad(18), 0)
	)
	makeCollider(
		collision,
		"RearRoverCollider",
		Vector3.new(16, 6, 10),
		CFrame.new(17, 3, 9) * CFrame.Angles(0, math.rad(-32), 0)
	)
	makeCollider(
		collision,
		"CargoSledCollider",
		Vector3.new(19, 4, 11),
		CFrame.new(32, 2, -9) * CFrame.Angles(0, math.rad(-18), 0)
	)

	socket(sockets, "Entrances", "Entrance_01", CFrame.new(-42, 2, 0) * CFrame.Angles(0, math.rad(-90), 0))
	socket(sockets, "EnemySpawns", "Enemy_01", CFrame.new(-8, 3, 20))
	socket(sockets, "EnemySpawns", "Enemy_02", CFrame.new(34, 3, 17))
	socket(sockets, "LootSpawns", "Loot_01", CFrame.new(30, 3, -8))
	socket(sockets, "ConsumableSpawns", "Consumable_01", CFrame.new(15, 4, 8))
	socket(sockets, "AstronautSpawns", "Astronaut_01", CFrame.new(-18, 3, -4) * CFrame.Angles(0, math.rad(150), 0))
	socket(sockets, "OreRegions", "OreRegion_01", CFrame.new(40, 2, 18))
	socket(sockets, "NarrativeProps", "NarrativeProp_01", CFrame.new(-48, 0.5, -4))
	return model
end

local function buildCrimsonAnomaly(): Model
	local model, visuals, collision, sockets = makePOIShell("CrimsonImpactAnomaly", Vector2.new(112, 92))

	for index = 1, 9 do
		local angle = (index / 9) * math.pi * 2
		local radius = if index % 3 == 0 then 31 else 25
		local position = Vector3.new(math.cos(angle) * radius, 5 + (index % 3) * 2, math.sin(angle) * radius)
		makeWedge(
			visuals,
			`ShatteredUplift_{string.format("%02d", index)}`,
			Vector3.new(7 + (index % 2) * 3, 13 + (index % 3) * 4, 6),
			CFrame.new(position) * CFrame.Angles(math.rad(index * 5), -angle, math.rad((index % 2 == 0) and 12 or -10)),
			if index % 3 == 0 then COLOR.crimson else COLOR.basalt,
			Enum.Material.Basalt
		)
	end
	for index = 1, 8 do
		local angle = (index / 8) * math.pi * 2 + 0.2
		local inner = Vector3.new(math.cos(angle) * 7, 0.28, math.sin(angle) * 7)
		local outer = Vector3.new(math.cos(angle) * (28 + index), 0.3, math.sin(angle) * (28 + index))
		local fracture = makeBeam(
			visuals,
			`CrimsonFracture_{string.format("%02d", index)}`,
			inner,
			outer,
			0.55 + (index % 2) * 0.25,
			COLOR.crimsonBright,
			Enum.Material.Neon
		)
		fracture.CastShadow = false
	end
	for index = 1, 6 do
		local angle = (index / 6) * math.pi * 2
		local lower = Vector3.new(math.cos(angle) * 13, 1.5, math.sin(angle) * 13)
		local upper = Vector3.new(math.cos(angle) * 11, 12, math.sin(angle) * 11)
		makeBeam(
			visuals,
			`ContainmentFrame_{string.format("%02d", index)}`,
			lower,
			upper,
			1.1,
			COLOR.metalDark,
			Enum.Material.Metal
		)
	end
	makePart(
		visuals,
		"FailedProbeCore",
		Vector3.new(8, 5, 8),
		CFrame.new(0, 3, 0) * CFrame.Angles(math.rad(12), math.rad(22), math.rad(-8)),
		COLOR.metal,
		Enum.Material.Metal,
		nil
	)
	makePart(
		visuals,
		"ContainmentRing",
		Vector3.new(2.2, 18, 18),
		CFrame.new(0, 7, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR.metalDark,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	makePart(
		visuals,
		"AnomalyCoreGlow",
		Vector3.new(5, 5, 5),
		CFrame.new(0, 4, 0),
		COLOR.crimsonBright,
		Enum.Material.Neon,
		Enum.PartType.Ball
	).Transparency =
		0.2
	for index = 1, 5 do
		makePart(
			visuals,
			`ResearchCase_{string.format("%02d", index)}`,
			Vector3.new(4.5, 3.5, 3.5),
			CFrame.new(-24 + index * 8, 2, 25 + (index % 2) * 4) * CFrame.Angles(0, math.rad(index * 19), 0),
			if index == 2 then COLOR.orange else COLOR.metalDark,
			Enum.Material.DiamondPlate,
			nil
		)
	end
	local beacon = makePart(
		visuals,
		"FailedWarningBeacon",
		Vector3.new(1.4, 3, 1.4),
		CFrame.new(-18, 5, 18),
		COLOR.orange,
		Enum.Material.Neon,
		nil
	)
	setVisualAccent(beacon)

	makeCollider(collision, "ProbeCollider", Vector3.new(10, 7, 10), CFrame.new(0, 3.5, 0))
	makeCollider(collision, "WestUpliftCollider", Vector3.new(10, 14, 12), CFrame.new(-27, 7, 0))
	makeCollider(collision, "EastUpliftCollider", Vector3.new(10, 14, 12), CFrame.new(27, 7, 0))

	socket(sockets, "Entrances", "Entrance_01", CFrame.new(43, 2, 0) * CFrame.Angles(0, math.rad(90), 0))
	socket(sockets, "EnemySpawns", "Enemy_01", CFrame.new(-22, 3, -19) * CFrame.Angles(0, math.rad(30), 0))
	socket(sockets, "EnemySpawns", "Enemy_02", CFrame.new(24, 3, 17) * CFrame.Angles(0, math.rad(-140), 0))
	socket(sockets, "LootSpawns", "Loot_01", CFrame.new(-12, 3, 24))
	socket(sockets, "ConsumableSpawns", "Consumable_01", CFrame.new(18, 3, 23))
	socket(sockets, "AstronautSpawns", "Astronaut_01", CFrame.new(-20, 3, 20) * CFrame.Angles(0, math.rad(145), 0))
	socket(sockets, "OreRegions", "OreRegion_01", CFrame.new(0, -2, 0))
	socket(sockets, "OreRegions", "OreRegion_02", CFrame.new(-30, 1, -22))
	socket(sockets, "NarrativeProps", "NarrativeProp_01", CFrame.new(0, 4, 0))
	socket(sockets, "GameplaySockets", "ChamberCenter", CFrame.new(0, -4, 0))
	return model
end

local function makeDecorShell(name: string, familyId: string, collisionClass: string): (Model, Folder, Folder)
	local model = Instance.new("Model")
	model.Name = name
	model.Archivable = true
	model:SetAttribute("PrimitiveWorldAsset", true)
	model:SetAttribute("PrimitiveTemplateVersion", TEMPLATE_VERSION)
	model:SetAttribute("DecorFamily", familyId)
	model:SetAttribute("CollisionClass", collisionClass)
	model:SetAttribute("GroundPivotSchemaVersion", 1)
	local root = makeMarker(model, "PlacementRoot", CFrame.identity)
	model.PrimaryPart = root
	return model, makeFolder("Visuals", model), makeFolder("Collision", model)
end

local function buildIndustrialDebris(name: string, familyId: string, collisionClass: string): Model
	local model, visuals, _collision = makeDecorShell(name, familyId, collisionClass)
	local kind = string.match(name, "_([^_]+)$") or "Panel"
	if kind == "Panel" or kind == "Hull" then
		makeWedge(
			visuals,
			kind,
			Vector3.new(if kind == "Hull" then 7 else 5, 0.6, if kind == "Hull" then 4 else 3.5),
			CFrame.new(0, 0.35, 0) * CFrame.Angles(math.rad(8), math.rad(21), math.rad(-4)),
			if kind == "Hull" then COLOR.metalDark else COLOR.orangeDark,
			Enum.Material.Metal
		)
		makePart(
			visuals,
			"WarningStripe",
			Vector3.new(3.8, 0.15, 0.55),
			CFrame.new(0, 0.72, 0),
			COLOR.orange,
			Enum.Material.Neon,
			nil
		).CastShadow =
			false
	elseif kind == "Tube" or kind == "Cable" then
		makePart(
			visuals,
			kind,
			Vector3.new(1.1, 1.1, if kind == "Tube" then 6 else 8),
			CFrame.new(0, 0.55, 0) * CFrame.Angles(0, math.rad(24), math.rad(90)),
			if kind == "Cable" then COLOR.cyanDark else COLOR.metal,
			if kind == "Cable" then Enum.Material.SmoothPlastic else Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	elseif kind == "Crate" then
		makePart(
			visuals,
			"Crate",
			Vector3.new(4.2, 3.4, 4.2),
			CFrame.new(0, 1.7, 0) * CFrame.Angles(0, math.rad(17), 0),
			COLOR.orangeDark,
			Enum.Material.DiamondPlate,
			nil
		)
		makePart(
			visuals,
			"CrateBand",
			Vector3.new(4.3, 0.45, 4.3),
			CFrame.new(0, 1.7, 0) * CFrame.Angles(0, math.rad(17), 0),
			COLOR.orange,
			Enum.Material.Metal,
			nil
		)
	elseif kind == "Light" then
		makePart(
			visuals,
			"Housing",
			Vector3.new(3.4, 1.6, 2),
			CFrame.new(0, 0.8, 0) * CFrame.Angles(math.rad(8), math.rad(31), 0),
			COLOR.metalDark,
			Enum.Material.Metal,
			nil
		)
		local lens = makePart(
			visuals,
			"BrokenLens",
			Vector3.new(2.6, 1.1, 0.2),
			CFrame.new(-0.97, 0.9, -0.62) * CFrame.Angles(0, math.rad(31), 0),
			COLOR.cyan,
			Enum.Material.Neon,
			nil
		)
		setVisualAccent(lens, 0.55)
	elseif kind == "Track" then
		makePart(
			visuals,
			"Track",
			Vector3.new(2.8, 0.6, 7),
			CFrame.new(0, 0.3, 0) * CFrame.Angles(0, math.rad(16), math.rad(3)),
			COLOR.metalDark,
			Enum.Material.Metal,
			nil
		)
		for index = -1, 1 do
			makePart(
				visuals,
				`Tread_{index}`,
				Vector3.new(3, 0.25, 0.55),
				CFrame.new(0, 0.65, index * 2.2) * CFrame.Angles(0, math.rad(16), 0),
				COLOR.metal,
				Enum.Material.Metal,
				nil
			)
		end
	elseif kind == "Beam" then
		for _, x in { -4, 4 } do
			makeBeam(
				visuals,
				if x < 0 then "SupportPostLeft" else "SupportPostRight",
				Vector3.new(x, 0.25, 0),
				Vector3.new(x, 11.75, 0),
				0.7,
				COLOR.orangeDark,
				Enum.Material.Metal
			)
		end
		makeBeam(
			visuals,
			"SupportHeader",
			Vector3.new(-4.5, 11.75, 0),
			Vector3.new(4.5, 11.75, 0),
			0.8,
			COLOR.metal,
			Enum.Material.Metal
		)
		makeBeam(
			visuals,
			"BraceLeft",
			Vector3.new(-4, 7.5, 0),
			Vector3.new(-1.5, 11.75, 0),
			0.35,
			COLOR.metalLight,
			Enum.Material.Metal
		)
		makeBeam(
			visuals,
			"BraceRight",
			Vector3.new(4, 7.5, 0),
			Vector3.new(1.5, 11.75, 0),
			0.35,
			COLOR.metalLight,
			Enum.Material.Metal
		)
	else
		makeBeam(
			visuals,
			"SupportBeam",
			Vector3.new(-3.5, 0.5, 0),
			Vector3.new(3.5, 1.4, 0),
			0.8,
			COLOR.orangeDark,
			Enum.Material.Metal
		)
		makePart(
			visuals,
			"BrokenEnd",
			Vector3.new(1.3, 1.3, 1.3),
			CFrame.new(3.6, 1.4, 0),
			COLOR.metalLight,
			Enum.Material.Metal,
			nil
		)
	end
	return model
end

local function createDecorTemplate(familyId: string, templateName: string): Model
	local family = (DecorCatalog.FAMILIES :: any)[familyId]
	if family == nil then
		error(`[PrimitiveWorldAssetFactory] Unknown decor family {familyId}`, 3)
	end
	-- Templates stay visual-only when the family's placed copies get generated colliders.
	local collisionClass = DecorCatalog.GetTemplateCollisionClass(familyId)
	if familyId == "IndustrialDebris" then
		return buildIndustrialDebris(templateName, familyId, collisionClass)
	end
	error(`[PrimitiveWorldAssetFactory] Decor family {familyId} has no primitive template`, 3)
end

local function createOreTemplate(resourceType: string, depositClass: string): Model
	local definition = (ResourceCatalog.DEFINITIONS :: any)[resourceType]
	local classDefinition = (ResourceCatalog.DEPOSIT_CLASSES :: any)[depositClass]
	if definition == nil then
		error(`[PrimitiveWorldAssetFactory] Unknown resource {resourceType}`, 3)
	elseif classDefinition == nil then
		error(`[PrimitiveWorldAssetFactory] Unknown deposit class {depositClass}`, 3)
	end
	local name = `{definition.assetPrefix}{classDefinition.templateSuffix}`
	local model = Instance.new("Model")
	model.Name = name
	model.Archivable = true
	model:SetAttribute("PrimitiveWorldAsset", true)
	model:SetAttribute("PrimitiveTemplateVersion", TEMPLATE_VERSION)
	model:SetAttribute("ResourceType", resourceType)
	model:SetAttribute("DepositClass", depositClass)

	local classScale = if depositClass == "Small" then 0.72 elseif depositClass == "Rich" then 1.35 else 1
	local colliderSize = Vector3.new(7.5, 4.2, 7.5) * classScale
	local collider = makeCollider(model, "GameplayCollider", colliderSize, CFrame.new(0, colliderSize.Y * 0.5, 0))
	model.PrimaryPart = collider
	local visuals = makeFolder("Visuals", model)
	local pieceCount: number =
		math.floor((classDefinition.visiblePieceCount.minimum + classDefinition.visiblePieceCount.maximum) * 0.5)
	local color: Color3? = ORE_COLORS[resourceType]
	assert(color ~= nil, `Missing primitive ore color for {resourceType}`)
	local isCrystal = definition.category == "Crystal"
	for index = 1, pieceCount do
		local angle = index * 2.399963 + (#resourceType * 0.17)
		local ringRatio = math.sqrt(index / pieceCount)
		local radius = colliderSize.X * 0.34 * ringRatio
		local heightRatio = 0.48 + ((index * 37) % 31) / 100
		local height = colliderSize.Y * heightRatio
		local width = colliderSize.X * (0.12 + ((index * 19) % 17) / 180)
		local position = Vector3.new(math.cos(angle) * radius, height * 0.42, math.sin(angle) * radius)
		if isCrystal then
			local piece = makeWedge(
				visuals,
				`Crystal_{string.format("%02d", index)}`,
				Vector3.new(width, height, width * 0.78),
				CFrame.new(position)
					* CFrame.Angles(math.rad((index % 3) * 4), -angle, math.rad((index % 2 == 0) and 5 or -5)),
				color,
				if resourceType == "Crimsonite" then Enum.Material.Neon else Enum.Material.Glass
			)
			piece.Transparency = if resourceType == "Crimsonite" then 0.08 else 0.16
		else
			makePart(
				visuals,
				`Nodule_{string.format("%02d", index)}`,
				Vector3.new(width * 1.35, height * 0.72, width * 1.2),
				CFrame.new(position) * CFrame.Angles(math.rad(index * 7), angle, math.rad(index * 3)),
				color,
				if resourceType == "Coal" then Enum.Material.Slate else Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
	end
	return model
end

function PrimitiveWorldAssetFactory.CreatePOITemplate(poiId: string): Model
	if poiId == "CrashedCargoLander" then
		return buildCargoLander()
	elseif poiId == "AbandonedDrillSite" then
		return buildDrillSite()
	elseif poiId == "RoverConvoyWreck" then
		return buildRoverConvoy()
	elseif poiId == "CrimsonImpactAnomaly" then
		return buildCrimsonAnomaly()
	end
	error(`[PrimitiveWorldAssetFactory] Unknown primitive POI {poiId}`, 2)
end

function PrimitiveWorldAssetFactory.CreateDecorTemplate(templateName: string): Model
	local familyId = "IndustrialDebris"
	local family = (DecorCatalog.FAMILIES :: any)[familyId]
	for _, candidateName in family.templateNames do
		if candidateName == templateName then
			return createDecorTemplate(familyId, templateName)
		end
	end
	error(`[PrimitiveWorldAssetFactory] Unknown primitive decor template {templateName}`, 2)
end

function PrimitiveWorldAssetFactory.CreateFallbackOreTemplate(resourceType: string, depositClass: string): Model
	return createOreTemplate(resourceType, depositClass)
end

function PrimitiveWorldAssetFactory.Build(options: BuildOptions?): AssetLibrary
	local root = Instance.new("Folder")
	root.Name = "PrimitiveWorldAssets"
	root:SetAttribute("PrimitiveTemplateVersion", TEMPLATE_VERSION)
	local pois = makeFolder(ASSETS.POI_FOLDER_NAME, root)
	local decor = makeFolder(ASSETS.DECOR_FOLDER_NAME, root)
	makeFolder("Rocks", decor)
	local debris = makeFolder("Debris", decor)
	makeFolder("Landmarks", decor)

	local poiTemplatesByName: { [string]: Model } = {}
	for _, poiId in { "CrashedCargoLander", "AbandonedDrillSite", "RoverConvoyWreck", "CrimsonImpactAnomaly" } do
		local model = PrimitiveWorldAssetFactory.CreatePOITemplate(poiId)
		model.Parent = pois
		poiTemplatesByName[model.Name] = model
	end

	local decorTemplatesByName: { [string]: Model } = {}
	local familyId = "IndustrialDebris"
	local family = (DecorCatalog.FAMILIES :: any)[familyId]
	for _, templateName in family.templateNames do
		local model = createDecorTemplate(familyId, templateName)
		local runtimePartCount = countBaseParts(model) - 1
		if runtimePartCount > family.primitivePartBudget then
			model:Destroy()
			root:Destroy()
			error(
				`[PrimitiveWorldAssetFactory] {templateName} uses {runtimePartCount} runtime parts; family budget is {family.primitivePartBudget}`,
				2
			)
		end
		model:SetAttribute("PrimitivePartCount", runtimePartCount)
		model.Parent = debris
		decorTemplatesByName[templateName] = model
	end

	local oreVisuals: Folder? = nil
	local oreTemplatesByName: { [string]: Model } = {}
	if options ~= nil and options.includeFallbackOreTemplates == true then
		oreVisuals = makeFolder("OreVisuals", root)
		for _, resourceType in ResourceCatalog.ORDER do
			for _, depositClass in ResourceCatalog.DEPOSIT_CLASS_ORDER do
				local model = createOreTemplate(resourceType, depositClass)
				model.Parent = oreVisuals
				oreTemplatesByName[model.Name] = model
			end
		end
	end

	return {
		root = root,
		pois = pois,
		decor = decor,
		oreVisuals = oreVisuals,
		poiTemplatesByName = poiTemplatesByName,
		decorTemplatesByName = decorTemplatesByName,
		oreTemplatesByName = oreTemplatesByName,
		templatePartCount = countBaseParts(root),
	}
end

return table.freeze(PrimitiveWorldAssetFactory)
