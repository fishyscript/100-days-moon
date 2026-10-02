--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ItemModelFactory = require(script.Parent.Parent.Modules.ItemModelFactory)

export type TestReport = {
	modelsTested: number,
	partsTested: number,
}

local ItemModelFactoryTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[ItemModelFactoryTests] {message}`, 3)
	end
end

local function hasDirectWeld(root: Instance, handle: BasePart, part: BasePart): boolean
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("WeldConstraint") then
			if
				(descendant.Part0 == handle and descendant.Part1 == part)
				or (descendant.Part0 == part and descendant.Part1 == handle)
			then
				return true
			end
		end
	end
	return false
end

local function getOrCreateFolder(parent: Instance, name: string, createdFolders: { Folder }): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		expect(existing:IsA("Folder"), `{existing:GetFullName()} is not a Folder`)
		return existing :: Folder
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	table.insert(createdFolders, folder)
	return folder
end

local function verifyGroundTool(itemType: string, fallbackSize: number): number
	local clone = ItemModelFactory.CreateGroundTool(itemType, Color3.new(1, 1, 1), Enum.Material.Metal, fallbackSize)
	local root = clone.root
	local collider = clone.handle
	expect(root:IsA("Model"), "ground tool root is not a Model")
	expect(collider.Parent == root, "gameplay collider is not a direct model child")
	expect(collider.Transparency == 1, "gameplay collider is visible")
	expect(collider.CanCollide, "gameplay collider cannot support the item")
	expect(collider.CanQuery, "gameplay collider cannot be selected")
	expect(not collider.Anchored, "gameplay collider was left anchored")

	local minimumAxis = GameConfig.WORLD_ITEMS.GROUND_TOOL_COLLIDER_MIN_AXIS_STUDS
	local maximumAxis = GameConfig.WORLD_ITEMS.GROUND_TOOL_COLLIDER_MAX_AXIS_STUDS
	for _, axis in { collider.Size.X, collider.Size.Y, collider.Size.Z } do
		expect(axis >= minimumAxis and axis <= maximumAxis, "gameplay collider axis escaped configured bounds")
	end

	local visibleHandle = root:FindFirstChild("Handle", true)
	expect(visibleHandle ~= nil and visibleHandle:IsA("BasePart"), "authored visual Handle was discarded")
	expect(visibleHandle ~= collider, "authored visual Handle was reused as the invisible collider")

	local partsTested = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= collider then
			partsTested += 1
			expect(descendant.Massless, `{descendant.Name} is not massless`)
			expect(not descendant.CanCollide, `{descendant.Name} has unstable visual collision`)
			expect(descendant.CanQuery, `{descendant.Name} cannot resolve visual-hit selection`)
			expect(
				hasDirectWeld(root, collider, descendant),
				`{descendant.Name} is not directly welded to the collider`
			)
		end
	end
	expect(partsTested > 0, "ground tool has no visual BaseParts")
	root:Destroy()
	return partsTested
end

local function verifyAsymmetricGroundTool(): number
	local createdFolders: { Folder } = {}
	local assets = getOrCreateFolder(ServerStorage, GameConfig.MINING.ASSETS.ROOT_FOLDER_NAME, createdFolders)
	local itemModels = getOrCreateFolder(assets, "ItemModels", createdFolders)
	local tools = getOrCreateFolder(itemModels, "Tools", createdFolders)
	local itemType = "__AsymmetricColliderInvariant"
	expect(tools:FindFirstChild(itemType) == nil, `{itemType} fixture already exists`)

	local template = Instance.new("Tool")
	template.Name = itemType
	local visualHandle = Instance.new("Part")
	visualHandle.Name = "Handle"
	visualHandle.Size = Vector3.one
	visualHandle.CFrame = CFrame.new(0, 0, 0)
	visualHandle.Parent = template
	local accent = Instance.new("Part")
	accent.Name = "AsymmetricAccent"
	accent.Size = Vector3.new(2, 1, 1)
	accent.CFrame = CFrame.new(3, 0, 0)
	accent.Parent = template
	template.Parent = tools

	local clone = ItemModelFactory.CreateGroundTool(itemType, Color3.new(1, 1, 1), Enum.Material.Metal, 1)
	template:Destroy()
	local root = clone.root
	local collider = clone.handle
	local clonedHandle = root:FindFirstChild("Handle", true)
	local clonedAccent = root:FindFirstChild("AsymmetricAccent", true)
	expect(clonedHandle ~= nil and clonedHandle:IsA("BasePart"), "asymmetric fixture lost its Handle")
	expect(clonedAccent ~= nil and clonedAccent:IsA("BasePart"), "asymmetric fixture lost its accent")
	expect(math.abs(collider.Position.X - 1.75) <= 1e-5, "collider was not centered on asymmetric visual bounds")
	expect(math.abs(collider.Size.X - 4.5) <= 1e-5, "collider does not span asymmetric visual bounds")
	for _, part in { clonedHandle :: BasePart, clonedAccent :: BasePart } do
		local localCenter = collider.CFrame:PointToObjectSpace(part.Position)
		expect(
			math.abs(localCenter.X) + part.Size.X / 2 <= collider.Size.X / 2 + 1e-5,
			`{part.Name} escapes the collider's X bounds`
		)
		expect(hasDirectWeld(root, collider, part), `{part.Name} is not directly welded to the collider`)
	end
	root:Destroy()
	for index = #createdFolders, 1, -1 do
		createdFolders[index]:Destroy()
	end
	return 2
end

function ItemModelFactoryTests.Run(): TestReport
	local partsTested = verifyGroundTool("__ColliderMaximumInvariant", 20)
	partsTested += verifyGroundTool("__ColliderMinimumInvariant", 0.1)
	partsTested += verifyAsymmetricGroundTool()
	local report = {
		modelsTested = 3,
		partsTested = partsTested,
	}
	print(`[ItemModelFactoryTests] Passed {report.modelsTested} models and {report.partsTested} visual parts`)
	return report
end

return table.freeze(ItemModelFactoryTests)
