--!strict
-- Edit-mode engine checks. Temporary clones are retained for visual review, then removed by integration.
assert(game.PlaceId == 114300851838412 and not game:GetService("RunService"):IsRunning())
local staging = game.ServerStorage:FindFirstChild("ApprovedPOIStaging") or game.ServerStorage.Assets.POIs
assert(not workspace:FindFirstChild("ApprovedPOIReview"), "Review folder already exists")
local review = Instance.new("Folder")
review.Name = "ApprovedPOIReview"
review.Parent = workspace
local specs = {
	{
		name = "AbandonedDrillSite_V3",
		x = 10000,
		offset = Vector3.new(-8, 0, 0),
		path = { Vector3.new(-10, -10, 0.1301163), Vector3.new(-10, -6, 0.55), Vector3.new(-10, -3, 0.55) },
	},
	{
		name = "RoverConvoyWreck_V3",
		x = 10150,
		offset = Vector3.zero,
		path = {
			Vector3.new(11, -1.4, 0.640512),
			Vector3.new(5, -1.4, 3.226858),
			Vector3.new(3, -1.4, 3.41),
			Vector3.new(0, -1.4, 3.41),
		},
	},
	{ name = "CrimsonImpactAnomaly_V3", x = 10300, offset = Vector3.zero },
}
local results = {}
for _, spec in specs do
	local model = staging[spec.name]:Clone()
	model:PivotTo(CFrame.new(spec.x, 300, 10000))
	model.Parent = review
	local root = model.PlacementRoot.CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { model.Collision }
	local checks = 0
	if spec.path then
		local function point(p: Vector3): Vector3
			return root:PointToWorldSpace(spec.offset + Vector3.new(-p.X, p.Z, p.Y) * 2)
		end
		for index, p in spec.path do
			local floor = point(p)
			local hit = workspace:Raycast(floor + Vector3.new(0, 0.5, 0), Vector3.new(0, -1, 0), params)
			assert(hit and math.abs(hit.Position.Y - floor.Y) < 0.08, spec.name .. " floor discontinuity " .. index)
			assert(
				workspace:Raycast(floor + Vector3.new(0, 0.1, 0), Vector3.new(0, 5.5, 0), params) == nil,
				spec.name .. " headroom " .. index
			)
			checks += 2
			if index < #spec.path then
				local target = point(spec.path[index + 1])
				local obstacle = workspace:Blockcast(
					CFrame.new(floor + Vector3.new(0, 3.5, 0)),
					Vector3.new(3, 5, 2),
					target - floor,
					params
				)
				assert(
					obstacle == nil,
					spec.name
						.. " blocked avatar path "
						.. index
						.. ": "
						.. (if obstacle then obstacle.Instance.Name else "")
				)
				checks += 1
			end
		end
	end
	local optional = model.Collision:FindFirstChild("OptionalCave")
	if optional then
		params.FilterDescendantsInstances = { optional }
		local entrance = model.Sockets.Entrances.Entrance_01.Position
		for _, side in { -2, 0, 2 } do
			for _, height in { 2, 4, 6 } do
				local from = Vector3.new(entrance.X + 7, root.Position.Y + height, entrance.Z + side)
				assert(
					workspace:Raycast(from, Vector3.new(-14, 0, 0), params) == nil,
					spec.name .. " cave entrance obstructed"
				)
				checks += 1
			end
		end
	end
	table.insert(results, { name = model.Name, checks = checks, position = tostring(root.Position) })
end
return results
