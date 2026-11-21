--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)

export type WorldItemClone = {
	root: Instance,
	handle: BasePart,
}

local ASSETS_FOLDER_NAME = GameConfig.MINING.ASSETS.ROOT_FOLDER_NAME
local ITEM_MODELS_FOLDER_NAME = "ItemModels"
local RESOURCES_FOLDER_NAME = GameConfig.MINING.ASSETS.RESOURCES_FOLDER_NAME
local TOOLS_FOLDER_NAME = "Tools"
local WORLD_ITEMS_FOLDER_NAME = "WorldItems"
local HANDLE_NAME = "Handle"
local GAMEPLAY_COLLIDER_NAME = GameConfig.MINING.ASSETS.GAMEPLAY_COLLIDER_NAME
local GENERATED_WELD_NAME = "ItemModelWeld"
local GROUND_TOOL_COLLIDER_NAME = "WorldItemCollider"

local warnedKeys: { [string]: boolean } = {}

local ItemModelFactory = {}

local function warnOnce(key: string, message: string)
	if warnedKeys[key] then
		return
	end
	warnedKeys[key] = true
	warn(`[ItemModelFactory] {message}`)
end

local function isPositiveSize(part: BasePart): boolean
	local size = part.Size
	return size.X > 0 and size.Y > 0 and size.Z > 0 and size.X < math.huge and size.Y < math.huge and size.Z < math.huge
end

local function containsScript(template: Instance): boolean
	for _, descendant in template:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			return true
		end
	end
	return false
end

local function stripScripts(root: Instance): boolean
	local removedAny = false
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
			removedAny = true
		end
	end
	return removedAny
end

local function findDirectGameplayCollider(model: Model): (BasePart?, string?)
	local collider: BasePart? = nil
	local matchingChildren = 0
	for _, child in model:GetChildren() do
		if child.Name == GAMEPLAY_COLLIDER_NAME then
			matchingChildren += 1
			if child:IsA("BasePart") then
				collider = child
			end
		end
	end

	if matchingChildren ~= 1 or collider == nil then
		return nil, `must have exactly one direct BasePart named {GAMEPLAY_COLLIDER_NAME}`
	elseif not isPositiveSize(collider) then
		return nil, `{GAMEPLAY_COLLIDER_NAME} must have a positive finite size`
	end
	return collider, nil
end

local function getResourcePickupTemplate(
	categoryName: string,
	assetMaterialName: string,
	assetPickupName: string
): (Model?, string?)
	local expectedPath =
		`ServerStorage.{ASSETS_FOLDER_NAME}.{RESOURCES_FOLDER_NAME}.{categoryName}.{assetMaterialName}.{assetPickupName}`
	local assets = ServerStorage:FindFirstChild(ASSETS_FOLDER_NAME)
	if assets == nil or not assets:IsA("Folder") then
		return nil, `Missing Folder {expectedPath}`
	end
	local resources = assets:FindFirstChild(RESOURCES_FOLDER_NAME)
	if resources == nil or not resources:IsA("Folder") then
		return nil, `Missing Folder {expectedPath}`
	end
	local category = resources:FindFirstChild(categoryName)
	if category == nil or not category:IsA("Folder") then
		return nil, `Missing Folder {expectedPath}`
	end
	local material = category:FindFirstChild(assetMaterialName)
	if material == nil or not material:IsA("Model") then
		return nil, `Missing material Model {expectedPath}`
	end
	local template = material:FindFirstChild(assetPickupName)
	if template == nil or not template:IsA("Model") then
		return nil, `Missing pickup Model {expectedPath}`
	elseif not template.Archivable then
		return nil, `{template:GetFullName()} must be Archivable`
	elseif containsScript(template) then
		return nil, `{template:GetFullName()} must not contain scripts`
	end
	for _, descendant in template:GetDescendants() do
		if not descendant.Archivable then
			return nil, `{descendant:GetFullName()} must be Archivable`
		end
	end
	local _, colliderError = findDirectGameplayCollider(template)
	if colliderError ~= nil then
		return nil, `{template:GetFullName()} {colliderError}`
	end
	return template, nil
end

local function getCategoryFolder(categoryName: string, itemType: string): Folder?
	local warningKey = `{categoryName}/{itemType}`
	local assets = ServerStorage:FindFirstChild(ASSETS_FOLDER_NAME)
	if assets == nil then
		warnOnce(
			warningKey,
			`Missing ServerStorage.{ASSETS_FOLDER_NAME}.{ITEM_MODELS_FOLDER_NAME}.{categoryName}.{itemType}; using a generated placeholder`
		)
		return nil
	elseif not assets:IsA("Folder") then
		warnOnce(warningKey, `ServerStorage.{ASSETS_FOLDER_NAME} must be a Folder; using a generated placeholder`)
		return nil
	end

	local itemModels = assets:FindFirstChild(ITEM_MODELS_FOLDER_NAME)
	if itemModels == nil then
		warnOnce(
			warningKey,
			`Missing {assets:GetFullName()}.{ITEM_MODELS_FOLDER_NAME}.{categoryName}.{itemType}; using a generated placeholder`
		)
		return nil
	elseif not itemModels:IsA("Folder") then
		warnOnce(warningKey, `{itemModels:GetFullName()} must be a Folder; using a generated placeholder`)
		return nil
	end

	local category = itemModels:FindFirstChild(categoryName)
	if category == nil then
		warnOnce(
			warningKey,
			`Missing {itemModels:GetFullName()}.{categoryName}.{itemType}; using a generated placeholder`
		)
		return nil
	elseif not category:IsA("Folder") then
		warnOnce(warningKey, `{category:GetFullName()} must be a Folder; using a generated placeholder`)
		return nil
	end
	return category
end

local function getTemplate(categoryName: string, itemType: string): Instance?
	local category = getCategoryFolder(categoryName, itemType)
	if category == nil then
		return nil
	end

	local template = category:FindFirstChild(itemType)
	if template == nil then
		warnOnce(
			`{categoryName}/{itemType}`,
			`Missing {category:GetFullName()}.{itemType}; using a generated placeholder`
		)
		return nil
	end
	return template
end

local function findSingleModelHandle(model: Model): BasePart?
	local handle: BasePart? = nil
	for _, descendant in model:GetDescendants() do
		if descendant.Name == HANDLE_NAME and descendant:IsA("BasePart") then
			if handle ~= nil then
				return nil
			end
			handle = descendant
		end
	end
	return handle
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
		elseif descendant:IsA("JointInstance") then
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

local function getPhysicalParts(root: Instance): { BasePart }
	local parts: { BasePart } = {}
	if root:IsA("BasePart") then
		table.insert(parts, root)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	return parts
end

local function normalizeRigidModel(root: Instance, handle: BasePart, handleCollides: boolean, queryVisuals: boolean)
	for _, part in getPhysicalParts(root) do
		part.Anchored = false
		part.CollisionGroup = GameConfig.WORLD_ITEMS.COLLISION_GROUP_NAME
		part.CanCollide = part == handle and handleCollides
		part.CanQuery = (part == handle and handleCollides) or queryVisuals
		part.CanTouch = part == handle and handleCollides
		part.Massless = part ~= handle

		if part ~= handle and not hasDirectWeld(root, handle, part) then
			local weld = Instance.new("WeldConstraint")
			weld.Name = GENERATED_WELD_NAME
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end
end

local function createGroundToolCollider(model: Model, visualHandle: BasePart, itemType: string): BasePart
	model.PrimaryPart = visualHandle
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	local minimumAxis = GameConfig.WORLD_ITEMS.GROUND_TOOL_COLLIDER_MIN_AXIS_STUDS
	local maximumAxis = GameConfig.WORLD_ITEMS.GROUND_TOOL_COLLIDER_MAX_AXIS_STUDS
	if boundingSize.X > maximumAxis or boundingSize.Y > maximumAxis or boundingSize.Z > maximumAxis then
		warnOnce(
			`ground-collider-cap/{itemType}`,
			`{itemType} visual bounds ({boundingSize}) exceed the {maximumAxis}-stud ground collider cap; full visual coverage is impossible`
		)
	end
	local collider = Instance.new("Part")
	collider.Name = GROUND_TOOL_COLLIDER_NAME
	collider.Size = Vector3.new(
		math.clamp(boundingSize.X, minimumAxis, maximumAxis),
		math.clamp(boundingSize.Y, minimumAxis, maximumAxis),
		math.clamp(boundingSize.Z, minimumAxis, maximumAxis)
	)
	-- Asymmetric art needs the visual bounding-box center rather than the authored
	-- Handle position. The configured size cap bounds malformed templates.
	collider.CFrame = boundingCFrame
	collider.Transparency = 1
	collider.CastShadow = false
	collider.Parent = model
	return collider
end

local function getToolTemplateError(template: Instance, itemType: string): string?
	if not template:IsA("Tool") then
		return "must be a Tool"
	end
	local handle = template:FindFirstChild(HANDLE_NAME)
	if handle == nil or not handle:IsA("BasePart") or not isPositiveSize(handle) then
		return "must have a direct BasePart named Handle with a positive finite size"
	elseif not template.Archivable then
		return "must be Archivable"
	end

	if RangedWeaponCatalog.Get(itemType) ~= nil then
		local muzzle: Attachment? = nil
		for _, descendant in template:GetDescendants() do
			if descendant:IsA("Attachment") and descendant.Name == GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME then
				if muzzle ~= nil then
					return `must have exactly one Attachment named {GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME}`
				end
				muzzle = descendant
			end
		end
		if muzzle == nil then
			return `must have exactly one Attachment named {GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME}`
		end
		local parent = muzzle.Parent
		if parent ~= template and (parent == nil or (not parent:IsA("BasePart") and not parent:IsA("Bone"))) then
			return `{GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME} must be parented to the Tool, a BasePart, or a Bone`
		end
	end
	return nil
end

local function createPlaceholderTool(itemType: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = itemType

	local handle = Instance.new("Part")
	handle.Name = HANDLE_NAME
	handle.Parent = tool
	if RangedWeaponCatalog.Get(itemType) ~= nil then
		local muzzle = Instance.new("Attachment")
		muzzle.Name = GameConfig.RANGED_WEAPONS.MUZZLE_ATTACHMENT_NAME
		muzzle.CFrame = CFrame.new(0, 0, -handle.Size.Z / 2)
		muzzle.Parent = handle
	end
	return tool
end

function ItemModelFactory.CreateTool(itemType: string): (Tool, boolean)
	local template = getTemplate(TOOLS_FOLDER_NAME, itemType)
	local tool: Tool? = nil
	if template ~= nil then
		local templateError = getToolTemplateError(template, itemType)
		if templateError ~= nil then
			warnOnce(
				`invalid/{TOOLS_FOLDER_NAME}/{itemType}`,
				`{template:GetFullName()} {templateError}; using a generated placeholder`
			)
		else
			local clone = template:Clone()
			if clone:IsA("Tool") then
				if stripScripts(clone) then
					warnOnce(
						`scripts/{TOOLS_FOLDER_NAME}/{itemType}`,
						`Removed scripts from the runtime clone of {template:GetFullName()}; authored item scripts are never executed`
					)
				end
				tool = clone
			end
		end
	end

	local resolvedTool: Tool = tool or createPlaceholderTool(itemType)
	local handle = resolvedTool:FindFirstChild(HANDLE_NAME)
	assert(handle ~= nil and handle:IsA("BasePart"), "ItemModelFactory created a Tool without a valid Handle")
	resolvedTool.Name = itemType
	resolvedTool.CanBeDropped = false
	resolvedTool.ManualActivationOnly = true
	resolvedTool.RequiresHandle = true
	normalizeRigidModel(resolvedTool, handle, false, false)
	handle.Massless = true
	return resolvedTool, tool ~= nil
end

function ItemModelFactory.CreateGroundTool(
	itemType: string,
	fallbackColor: Color3,
	fallbackMaterial: Enum.Material,
	fallbackSize: number
): WorldItemClone
	local tool, usesTemplate = ItemModelFactory.CreateTool(itemType)
	local handle = tool:FindFirstChild(HANDLE_NAME)
	assert(handle ~= nil and handle:IsA("BasePart"), "ItemModelFactory created a ground Tool without a valid Handle")
	if not usesTemplate then
		handle.Color = fallbackColor
		handle.Material = fallbackMaterial
		handle.Size = Vector3.one * fallbackSize
	end

	local model = Instance.new("Model")
	model.Name = `{itemType}WorldItem`
	for _, child in tool:GetChildren() do
		child.Parent = model
	end
	tool:Destroy()

	local collider = createGroundToolCollider(model, handle, itemType)
	model.PrimaryPart = collider
	local definition = (GameConfig.GROUND_TOOLS :: { [string]: any })[itemType]
	local groundRotation = if definition then definition.groundRotationDegrees else nil
	if typeof(groundRotation) == "Vector3" then
		model:PivotTo(
			CFrame.new(collider.Position)
				* CFrame.fromOrientation(
					math.rad(groundRotation.X),
					math.rad(groundRotation.Y),
					math.rad(groundRotation.Z)
				)
		)
	end
	normalizeRigidModel(model, collider, true, true)
	return {
		root = model,
		handle = collider,
	}
end

local function createPlaceholderWorldItem(
	itemType: string,
	color: Color3,
	material: Enum.Material,
	size: number
): WorldItemClone
	local handle = Instance.new("Part")
	handle.Name = `{itemType}WorldItem`
	handle.Size = Vector3.one * size
	handle.Color = color
	handle.Material = material
	return {
		root = handle,
		handle = handle,
	}
end

function ItemModelFactory.CreateWorldItem(
	itemType: string,
	fallbackColor: Color3,
	fallbackMaterial: Enum.Material,
	fallbackSize: number
): WorldItemClone
	local template = getTemplate(WORLD_ITEMS_FOLDER_NAME, itemType)
	local result: WorldItemClone? = nil
	if template ~= nil then
		local validTemplate = not containsScript(template) and template.Archivable
		local templateHandle: BasePart? = nil
		if template:IsA("BasePart") then
			templateHandle = template
		elseif template:IsA("Model") then
			templateHandle = findSingleModelHandle(template)
		else
			validTemplate = false
		end

		if templateHandle == nil or not isPositiveSize(templateHandle) then
			validTemplate = false
		end

		if not validTemplate then
			warnOnce(
				`invalid/{WORLD_ITEMS_FOLDER_NAME}/{itemType}`,
				`{template:GetFullName()} must be an Archivable BasePart, or a Model with exactly one BasePart named Handle, and contain no scripts; using a generated placeholder`
			)
		else
			local clone = template:Clone()
			if clone:IsA("BasePart") then
				result = {
					root = clone :: Instance,
					handle = clone,
				}
			elseif clone:IsA("Model") then
				local handle = findSingleModelHandle(clone)
				if handle ~= nil then
					clone.PrimaryPart = handle
					result = {
						root = clone :: Instance,
						handle = handle,
					}
				end
			end
		end
	end

	local resolvedResult: WorldItemClone = result
		or createPlaceholderWorldItem(itemType, fallbackColor, fallbackMaterial, fallbackSize)
	resolvedResult.root.Name = `{itemType}WorldItem`
	normalizeRigidModel(resolvedResult.root, resolvedResult.handle, true, true)
	return resolvedResult
end

-- scale (MINING.PICKUP_SCALE) resizes the whole clone, collider included; the template is untouched.
function ItemModelFactory.CreateResourcePickup(
	itemType: string,
	categoryName: string,
	assetMaterialName: string,
	assetPickupName: string,
	scale: number?
): WorldItemClone
	local template, validationError = getResourcePickupTemplate(categoryName, assetMaterialName, assetPickupName)
	if template == nil then
		error(`[ItemModelFactory] {validationError or "Invalid resource pickup template"}`, 2)
	end

	local clone = template:Clone()
	local handle, colliderError = findDirectGameplayCollider(clone)
	if handle == nil then
		local clonePath = clone:GetFullName()
		clone:Destroy()
		error(`[ItemModelFactory] {clonePath} {colliderError or "has an invalid gameplay collider"}`, 2)
	end
	clone.Name = `{itemType}WorldItem`
	clone.PrimaryPart = handle
	if scale ~= nil and scale ~= 1 and scale == scale and scale > 0 and scale < math.huge then
		clone:ScaleTo(clone:GetScale() * scale)
	end
	normalizeRigidModel(clone, handle, true, false)
	return {
		root = clone,
		handle = handle,
	}
end

return table.freeze(ItemModelFactory)
