--!strict
-- Run as a Studio edit command. Mutates non-script instances only.
assert(game.PlaceId == 114300851838412, "Expected the Moon Game place")
assert(not game:GetService("RunService"):IsRunning(), "Stop Play before installing")
local storage = game:GetService("ServerStorage")
local active = storage.Assets.POIs
assert(not storage:FindFirstChild("SeleneCargoStaging"), "Inspect existing staging first")
local imported = workspace:FindFirstChild("Selene_Cargo_12") :: Model
assert(imported and imported:IsA("Model"), "Native Selene FBX import is required")
local original = active.CrashedCargoLander_V3
assert(original:GetAttribute("VisualAssetId") == "AsterRelay07", "Unexpected cargo baseline")
local staging = Instance.new("Folder")
staging.Name = "SeleneCargoStaging"
staging.Parent = storage
local model = original:Clone()
model.Parent = staging
model.Visuals:ClearAllChildren()
model.Collision:ClearAllChildren()
model:SetAttribute("VisualAssetId", "SeleneCargo12")
model:SetAttribute("VisualAssetVersion", 1)
model:SetAttribute("TemporaryVisualReplacement", false)
local artTransform = model.PlacementRoot.CFrame * CFrame.new(15, 0, -18.65)
local sourcePivot = imported:GetPivot()
local meshCount = 0
for _, source in imported:GetDescendants() do
	if source:IsA("MeshPart") then
		local mesh = source:Clone()
		local relative = sourcePivot:ToObjectSpace(source.CFrame)
		mesh.Size = source.Size * 0.02
		mesh.CFrame = artTransform * CFrame.new(relative.Position * 0.02) * relative.Rotation
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanTouch = false
		mesh.CanQuery = false
		mesh.DoubleSided = true
		mesh.Material = Enum.Material.SmoothPlastic
		mesh.RenderFidelity = Enum.RenderFidelity.Automatic
		mesh.Parent = model.Visuals
		meshCount += 1
	end
end
assert(meshCount == 13, "Expected all thirteen mesh assemblies")
-- Merge sealed container lids with their bodies; tiny landing shoes are visual only.
local data = game:GetService("HttpService"):JSONDecode(
	[==[[{"name":"Cargo floor","source_collection":"Hull_Deck","center":[-1.100000023841858,0,1.3200000524520874],"size":[18.799999237060547,7,0.17000000178813934],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Keel and underfloor","source_collection":"Hull_Deck","center":[-1.100000023841858,0,1.0199999809265137],"size":[18.799999237060547,7.300000190734863,0.46000000834465027],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Cargo opening lintel","source_collection":"Hull_PortPanels","center":[0,-4.380000114440918,6.139999866485596],"size":[6.800000190734863,0.25,1.059999942779541],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Lower impact chine","source_collection":"Hull_PortPanels","center":[-6.849999904632568,-3.950000047683716,1.7000000476837158],"size":[7.099999904632568,1.2041594982147217,0.12999999523162842],"rotation3x3":[[1,0,0],[0,-0.7474093437194824,-0.6643637418746948],[0,0.6643637418746948,-0.7474093437194824]]},{"name":"Lower impact chine.001","source_collection":"Hull_PortPanels","center":[5.650000095367432,-3.950000047683716,1.7000000476837158],"size":[4.699999809265137,1.2041594982147217,0.12999999523162842],"rotation3x3":[[1,0,0],[0,-0.7474093437194824,-0.6643637418746948],[0,0.6643637418746948,-0.7474093437194824]]},{"name":"Port roof shoulder","source_collection":"Hull_PortPanels","center":[-6.849999904632568,-3.6500000953674316,5.875],"size":[7.099999904632568,2.229910373687744,0.12999999523162842],"rotation3x3":[[1,0,0],[0,0.6726727485656738,-0.7399401664733887],[0,0.7399401664733887,0.6726727485656738]]},{"name":"Port roof shoulder.001","source_collection":"Hull_PortPanels","center":[5.650000095367432,-3.6500000953674316,5.875],"size":[4.699999809265137,2.229910373687744,0.12999999523162842],"rotation3x3":[[1,0,0],[0,0.6726727485656738,-0.7399401664733887],[0,0.7399401664733887,0.6726727485656738]]},{"name":"Port white plating","source_collection":"Hull_PortPanels","center":[-6.849999904632568,-4.400000095367432,3.575000047683716],"size":[7.099999904632568,2.950000047683716,0.12999999523162842],"rotation3x3":[[1,0,0],[0,3.422854177870249e-8,-0.9999999403953552],[0,0.9999999403953552,3.422854177870249e-8]]},{"name":"Port white plating.001","source_collection":"Hull_PortPanels","center":[5.650000095367432,-4.400000095367432,3.575000047683716],"size":[4.699999809265137,2.950000047683716,0.12999999523162842],"rotation3x3":[[1,0,0],[0,3.422854177870249e-8,-0.9999999403953552],[0,0.9999999403953552,3.422854177870249e-8]]},{"name":"Side hatch bright jamb","source_collection":"Hull_PortPanels","center":[-3.25,-4.539999961853027,3.430000066757202],"size":[0.1599999964237213,0.25,4.099999904632568],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Side hatch bright jamb.001","source_collection":"Hull_PortPanels","center":[3.25,-4.539999961853027,3.430000066757202],"size":[0.1599999964237213,0.25,4.099999904632568],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Side threshold","source_collection":"Hull_PortPanels","center":[0,-4.03000020980835,1.3200000524520874],"size":[6.449999809265137,0.8500000238418579,0.17000000178813934],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Starboard lower chine","source_collection":"Hull_StarboardPanels","center":[-8.149999618530273,3.950000047683716,1.7000000476837158],"size":[4.5,1.2041594982147217,0.12999999523162842],"rotation3x3":[[1,0,0],[0,-0.7474093437194824,0.6643637418746948],[0,-0.6643637418746948,-0.7474093437194824]]},{"name":"Starboard lower chine.001","source_collection":"Hull_StarboardPanels","center":[2.6500000953674316,3.950000047683716,1.7000000476837158],"size":[10.699999809265137,1.2041594982147217,0.12999999523162842],"rotation3x3":[[1,0,0],[0,-0.7474093437194824,0.6643637418746948],[0,-0.6643637418746948,-0.7474093437194824]]},{"name":"Starboard plating","source_collection":"Hull_StarboardPanels","center":[-8.149999618530273,4.400000095367432,3.575000047683716],"size":[4.5,2.950000047683716,0.12999999523162842],"rotation3x3":[[1,0,0],[0,3.422854177870249e-8,0.9999999403953552],[0,-0.9999999403953552,3.422854177870249e-8]]},{"name":"Starboard plating.001","source_collection":"Hull_StarboardPanels","center":[2.6500000953674316,4.400000095367432,3.575000047683716],"size":[10.699999809265137,2.950000047683716,0.12999999523162842],"rotation3x3":[[1,0,0],[0,3.422854177870249e-8,0.9999999403953552],[0,-0.9999999403953552,3.422854177870249e-8]]},{"name":"Starboard shoulder","source_collection":"Hull_StarboardPanels","center":[-8.149999618530273,3.6500000953674316,5.875],"size":[4.5,2.229910373687744,0.12999999523162842],"rotation3x3":[[1,0,0],[0,0.6726727485656738,0.7399401664733887],[0,-0.7399401664733887,0.6726727485656738]]},{"name":"Starboard shoulder.001","source_collection":"Hull_StarboardPanels","center":[2.6500000953674316,3.6500000953674316,5.875],"size":[10.699999809265137,2.229910373687744,0.12999999523162842],"rotation3x3":[[1,0,0],[0,0.6726727485656738,0.7399401664733887],[0,-0.7399401664733887,0.6726727485656738]]},{"name":"Aft crown panel","source_collection":"Hull_RemovableRoof","center":[-7.199999809265137,0,6.769999980926514],"size":[6.25,5.849999904632568,0.18000000715255737],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Fore crown panel","source_collection":"Hull_RemovableRoof","center":[4.800000190734863,0,6.769999980926514],"size":[5.900000095367432,5.849999904632568,0.18000000715255737],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Interior flight bulkhead","source_collection":"Cockpit_Nose","center":[7.550000190734863,0,3.5999999046325684],"size":[0.2199999988079071,7,4.400000095367432],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Rear boarding ramp","source_collection":"Ramp_Access","center":[-13.399999618530273,0,0.7400000095367432],"size":[6.099999904632568,6.849999904632568,0.23999999463558197],"rotation3x3":[[0.9800665974617004,0,-0.19866931438446045],[0,1,0],[0.19866931438446045,0,0.9800665974617004]]},{"name":"Side access deck","source_collection":"Ramp_Access","center":[0,-5.300000190734863,0.7799999713897705],"size":[6.349999904632568,2.1500000953674316,0.25],"rotation3x3":[[1,0,0],[0,0.9047516584396362,-0.4259394705295563],[0,0.4259394705295563,0.9047516584396362]]},{"name":"Freight_01_Medical_Envelope","source_collection":"Cargo_Freight","center":[-5.699999809265137,-8.449999809265137,0.8425000160932541],"size":[2.2899999618530273,1.590000033378601,1.6850000321865082],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Freight_02_Industrial_Envelope","source_collection":"Cargo_Freight","center":[-4.170000076293945,-10.069999694824219,0.6174999922513962],"size":[2.0899999141693115,1.5199999809265137,1.2349999845027924],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Freight_03_Power_Envelope","source_collection":"Cargo_Freight","center":[-6.039999961853027,-10.15999984741211,0.4624999910593033],"size":[1.6799999475479126,1.3600000143051147,0.9249999821186066],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"Freight_04_Tipped_Envelope","source_collection":"Cargo_Freight","center":[8.244162310239181,-7,1.1420360669231409],"size":[1.8899999856948853,1.5199999809265137,1.5549998526253148],"rotation3x3":[[0.5299191474914551,0,0.8480481505393982],[0,1,0],[-0.8480481505393982,0,0.5299191474914551]]},{"name":"FirstAidLocker_Cabinet","source_collection":"Interior_LifeSupport","center":[3.569999933242798,2.9100000858306885,4.019999980926514],"size":[1.1799999475479126,0.6000000238418579,1.440000057220459],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"FoldedSeat_01_FoldedSeatPan","source_collection":"Interior_LifeSupport","center":[2.6500000953674316,2.575000047683716,2.0399999618530273],"size":[1.1100000143051147,0.20999999344348907,0.7300000190734863],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"FoldedSeat_01_WallFrame","source_collection":"Interior_LifeSupport","center":[2.6500000953674316,2.9000000953674316,2.390000104904175],"size":[1.2999999523162842,0.1899999976158142,1.5299999713897705],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"FoldedSeat_02_FoldedSeatPan","source_collection":"Interior_LifeSupport","center":[4.300000190734863,2.575000047683716,2.0399999618530273],"size":[1.1100000143051147,0.20999999344348907,0.7300000190734863],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"FoldedSeat_02_WallFrame","source_collection":"Interior_LifeSupport","center":[4.300000190734863,2.9000000953674316,2.390000104904175],"size":[1.2999999523162842,0.1899999976158142,1.5299999713897705],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]},{"name":"LowStorage_Envelope","source_collection":"Interior_LifeSupport","center":[-4.5,2.640000104904175,1.83499994315207],"size":[2.9600000381469727,0.699999988079071,1.0699999816715717],"rotation3x3":[[1,0,0],[0,1,0],[0,0,1]]}]]==]
)
table.insert(data, {
	name = "Nose envelope",
	center = { 10.5, 0, 2.3 },
	size = { 5.5, 6.7, 4 },
	rotation3x3 = {
		{ 1, 0, 0 },
		{ 0, 1, 0 },
		{ 0, 0, 1 },
	},
})
for _, side in { -1, 1 } do
	table.insert(data, {
		name = "Engine envelope " .. side,
		center = { -7.65, side * 5.75, 2.63 },
		size = { 8, 3.1, 3.1 },
		rotation3x3 = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } },
	})
end
-- Authoring axes map to Roblox as (-x,z,y), at two studs per unit.
local basis = CFrame.fromMatrix(Vector3.zero, Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 1, 0))
for index, spec in data do
	local r = spec.rotation3x3
	local rotation =
		CFrame.new(0, 0, 0, r[1][1], r[1][2], r[1][3], r[2][1], r[2][2], r[2][3], r[3][1], r[3][2], r[3][3])
	local part = Instance.new("Part")
	part.Name = string.format("%02d_%s", index, spec.name)
	part.Size = Vector3.new(unpack(spec.size)) * 2
	part.CFrame = artTransform * basis * CFrame.new(Vector3.new(unpack(spec.center)) * 2) * rotation
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Metal
	part.Parent = model.Collision
end
local registry = require(game.ServerScriptService.Server.Modules.POIAssetRegistry)
registry.ValidateTemplate("CrashedCargoLander", model)
return {
	status = "StagedAndValidated",
	meshes = meshCount,
	colliders = #model.Collision:GetChildren(),
	descendants = #model:GetDescendants(),
}
