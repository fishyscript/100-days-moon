--!strict
-- Run as a Studio edit command. Changes non-script instances only.
-- Requires the native FBX import in Workspace and existing V3 gameplay shells.
assert(game.PlaceId == 114300851838412, "Expected the Moon Game place")
assert(not game:GetService("RunService"):IsRunning(), "Stop Play before installing")
local storage = game:GetService("ServerStorage")
local active = storage.Assets.POIs
assert(not storage:FindFirstChild("AsterPOIStaging"), "Inspect existing staging first")
local imported = workspace:FindFirstChild("Aster_Relay_07") :: Model
assert(imported and imported:IsA("Model"), "Native Aster FBX import is required")
local registry = require(game.ServerScriptService.Server.Modules.POIAssetRegistry)
local staging = Instance.new("Folder")
staging.Name = "AsterPOIStaging"
staging.Parent = storage
local sourcePivot = imported:GetPivot()
-- FBX centimeters imported at 100 studs per authoring unit; normalize to 2.
local meshScale = 2 / 100
-- Keep the existing rescue, food, and cave approach sockets clear of the art.
local artOffset = CFrame.new(-3, 0, 20)
local function bp(x: number, y: number, z: number): Vector3
	return Vector3.new(-x, z, y) * 2
end
local function collider(parent: Instance, name: string, pos: Vector3, size: Vector3, rotation: CFrame?)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = artOffset * CFrame.new(pos) * (rotation or CFrame.identity)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Metal
	part.Parent = parent
	return part
end
local function box(parent: Instance, name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, rotation: CFrame?)
	return collider(parent, name, bp(x, y, z), Vector3.new(sx, sz, sy) * 2, rotation)
end
local reports = {}
for _, name in {"CrashedCargoLander_V3", "AbandonedDrillSite_V3", "RoverConvoyWreck_V3", "CrimsonImpactAnomaly_V3"} do
	artOffset = CFrame.new(if name == "RoverConvoyWreck_V3" then 12 else -3, 0, 20)
	local original = active:FindFirstChild(name) :: Model
	assert(original, "Missing original " .. name)
	local model = original:Clone()
	model.Parent = staging
	model.Visuals:ClearAllChildren()
	model.Collision:ClearAllChildren()
	for _, key in {"PrimitiveWorldAsset", "PrimitiveTemplateVersion", "GeneratedBaseline"} do
		model:SetAttribute(key, nil)
	end
	model:SetAttribute("VisualAssetId", "AsterRelay07")
	model:SetAttribute("VisualAssetVersion", 1)
	model:SetAttribute("TemporaryVisualReplacement", true)
	local meshCount = 0
	for _, source in imported:GetDescendants() do
		if source:IsA("MeshPart") then
			local mesh = source:Clone()
			local relative = sourcePivot:ToObjectSpace(source.CFrame)
			mesh.Size = source.Size * meshScale
			mesh.CFrame = artOffset * CFrame.new(relative.Position * meshScale) * relative.Rotation
			mesh.Anchored = true
			mesh.CanCollide = false
			mesh.CanTouch = false
			mesh.CanQuery = false
			mesh.Material = Enum.Material.SmoothPlastic
			mesh.RenderFidelity = Enum.RenderFidelity.Automatic
			mesh.Parent = model.Visuals
			meshCount += 1
		end
	end
	assert(meshCount == 11, "Expected all eleven exported mesh modules")
	local c = model.Collision
	box(c, "HabitatFloor", 0, 0, .715, 10.1, 7.8, .63)
	for _, x in {-4.85, 4.85} do box(c, "SideWall" .. x, x, 0, 2.65, .30, 7.65, 3.4) end
	box(c, "RearBulkhead", 0, 3.7, 2.85, 9.45, .32, 3.8)
	for _, x in {-3.135, 3.135} do box(c, "FrontCheek" .. x, x, -3.79, 2.55, 3.43, .30, 3.24) end
	box(c, "DoorHeader", 0, -3.8, 4.60, 2.84, .38, .40)
	box(c, "CentralRoof", 0, 0, 5.12, 7.9, 7.95, .27)
	for _, side in {-1, 1} do
		box(c, "RoofShoulder" .. side, side * 4.43, 0, 4.62, 1.61, 7.95, .26, CFrame.Angles(0, 0, math.rad(side * 43)))
	end
	box(c, "EntryDeck", 0, -5.05, .765, 6.5, 2.65, .39)
	for index, step in {{-6.6, .53}, {-7.13, .32}, {-7.65, .13}} do
		box(c, "AccessStep" .. index, 0, step[1], step[2], 5.2, .57, .21)
	end
	for _, x in {-3.1, 3.1} do box(c, "DeckRail" .. x, x, -5.29, 1.5, .12, 1.69, 1.2) end
	box(c, "EquipmentBench", -2.6, 2.5, 1.74, 3.5, 1.6, 1.5)
	box(c, "EmergencyBunk", 3.25, 1.65, 1.51, 2.4, 3.1, 1.0)
	box(c, "GasRack", 5.95, 2.02, 1.48, 1.58, 2.72, 2.85)
	box(c, "RelayPartsCase", -5.02, -5.62, .88, 1.80, 1.13, 1.51)
	box(c, "FieldSuppliesCase", -4.60, -8.12, .75, 1.77, 1.33, 1.25)
	box(c, "ToolCase", -5.12, -6.64, .50, 1.48, .68, .78)
	for _, x in {10.45, 13.55} do
		box(c, "SolarPanel" .. x, x, 4.05, 3.38, 2.7, 4.8, .22, CFrame.Angles(math.rad(-24), 0, 0))
		box(c, "SolarSupport" .. x, x, 4.33, 1.7, 1.9, .25, 3.05)
	end
	for index, angle in {math.rad(-90), math.rad(30), math.rad(150)} do
		local a = bp(-8.1 + 2.7 * math.cos(angle), 3.5 + 2.7 * math.sin(angle), .32)
		local b = bp(-8.1 + .6 * math.cos(angle), 3.5 + .6 * math.sin(angle), 6.1)
		collider(c, "TowerLeg" .. index, (a + b) / 2, Vector3.new(.84, .84, (a - b).Magnitude), CFrame.lookAt(a, b).Rotation)
	end
	box(c, "TowerBearing", -8.1, 3.5, 5.85, 2.5, 2.5, .48)
	local metadata = registry.ValidateTemplate(model:GetAttribute("POIId"), model)
	table.insert(reports, {name=name, meshCount=meshCount, collisionCount=#c:GetChildren(), footprint={model.Footprint.Size.X, model.Footprint.Size.Z}})
end
return game:GetService("HttpService"):JSONEncode({status="StagedAndValidated", templates=reports})
