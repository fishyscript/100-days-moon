--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)

local CONFIG = GameConfig.LOADOUT.PRESENTATION
local LIGHTING = GameConfig.CRAFTING.PREVIEW
local LOCAL_PLAYER = Players.LocalPlayer
local assetNames: { [string]: string } = {}
for _, recipe in CraftingCatalog.GetOrderedRecipes() do
	assetNames[recipe.outputItemType] = recipe.previewAssetName
end

export type View = {
	viewport: ViewportFrame,
	world: WorldModel,
	camera: Camera,
	model: Model?,
	source: Instance?,
	sourceDirty: boolean,
	sourceConnections: { RBXScriptConnection },
	onSourceChanged: () -> (),
	itemType: string?,
	radius: number,
	sizeConnection: RBXScriptConnection,
}

local HotbarItemPreview = {}

local function getSource(itemType: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild(GameConfig.CRAFTING.PREVIEW_FOLDER_NAME)
	local template = if folder then folder:FindFirstChild(assetNames[itemType] or itemType) else nil
	if template and template:IsA("Model") and template:FindFirstChildWhichIsA("BasePart", true) then
		return template
	end
	-- The starting pickaxe has no recipe preview; its replicated Tool is the same authored art.
	for _, container in { LOCAL_PLAYER:FindFirstChildOfClass("Backpack"), LOCAL_PLAYER.Character } do
		if container then
			for _, child in container:GetChildren() do
				if child:IsA("Tool") and child:GetAttribute("ItemType") == itemType then
					return child
				end
			end
		end
	end
	return nil
end

local function fitCamera(view: View)
	local size = view.viewport.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local verticalHalfAngle = math.rad(view.camera.FieldOfView * 0.5)
	local horizontalHalfAngle = math.atan(math.tan(verticalHalfAngle) * size.X / size.Y)
	local halfAngle = math.min(verticalHalfAngle, horizontalHalfAngle)
	local distance = view.radius * CONFIG.PREVIEW_PADDING / math.sin(halfAngle)
	view.camera.CFrame = CFrame.lookAt(LIGHTING.CAMERA_DIRECTION.Unit * distance, Vector3.zero, Vector3.yAxis)
	view.camera.Focus = CFrame.identity
end

local function copyVisual(source: Instance): Model?
	local handle = source:FindFirstChild("Handle")
	local pivot = if source:IsA("Model")
		then source:GetPivot()
		elseif handle and handle:IsA("BasePart") then handle.CFrame
		else CFrame.identity
	local model = Instance.new("Model")
	model.Name = "Item"
	for _, descendant in source:GetDescendants() do
		if not descendant:IsA("BasePart") or not descendant.Archivable then
			continue
		end
		local part = descendant:Clone()
		for _, child in part:GetDescendants() do
			if
				not child:IsA("DataModelMesh")
				and not child:IsA("SurfaceAppearance")
				and not child:IsA("Decal")
				and not child:IsA("Texture")
			then
				child:Destroy()
			end
		end
		part.CFrame = pivot:ToObjectSpace(descendant.CFrame)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = model
	end
	if model:FindFirstChildWhichIsA("BasePart") == nil then
		model:Destroy()
		return nil
	end
	local bounds = model:GetBoundingBox()
	model:PivotTo(CFrame.new(-bounds.Position) * model:GetPivot())
	return model
end

function HotbarItemPreview.Create(button: GuiButton, onSourceChanged: () -> ()): View
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "HotbarItemPreview"
	viewport.BackgroundTransparency = 1
	viewport.BorderSizePixel = 0
	viewport.Active = false
	viewport.Selectable = false
	viewport.Position = UDim2.fromScale(CONFIG.PREVIEW_INSET, CONFIG.PREVIEW_INSET)
	viewport.Size = UDim2.fromScale(1 - CONFIG.PREVIEW_INSET * 2, 1 - CONFIG.PREVIEW_INSET * 2)
	viewport.ZIndex = button.ZIndex + 1
	viewport.Ambient = LIGHTING.AMBIENT_COLOR
	viewport.LightColor = LIGHTING.LIGHT_COLOR
	viewport.LightDirection = LIGHTING.LIGHT_DIRECTION
	viewport.Visible = false
	viewport.Parent = button
	local world = Instance.new("WorldModel")
	world.Name = "HotbarPreviewWorld"
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = LIGHTING.FIELD_OF_VIEW
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local view: View
	view = {
		viewport = viewport,
		world = world,
		camera = camera,
		model = nil,
		source = nil,
		sourceDirty = false,
		sourceConnections = {},
		onSourceChanged = onSourceChanged,
		itemType = nil,
		radius = CONFIG.PREVIEW_MINIMUM_RADIUS,
		sizeConnection = viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			fitCamera(view)
		end),
	}
	return view
end

function HotbarItemPreview.Update(view: View, itemType: string?, hasDetail: boolean)
	local detailInset = CONFIG.DETAIL_BOTTOM_INSET_PIXELS
		+ CONFIG.DETAIL_TEXT_HEIGHT_PIXELS
		+ CONFIG.DETAIL_PREVIEW_GAP_PIXELS
	view.viewport.Size = UDim2.new(
		1 - CONFIG.PREVIEW_INSET * 2,
		0,
		if hasDetail then 1 - CONFIG.PREVIEW_INSET else 1 - CONFIG.PREVIEW_INSET * 2,
		if hasDetail then -detailInset else 0
	)
	local source = if itemType then getSource(itemType) else nil
	if
		view.itemType == itemType
		and view.source == source
		and not view.sourceDirty
		and (view.model ~= nil or source == nil)
	then
		return
	end
	for _, connection in view.sourceConnections do
		connection:Disconnect()
	end
	table.clear(view.sourceConnections)
	if view.model then
		view.model:Destroy()
		view.model = nil
	end
	view.itemType = itemType
	view.source = source
	view.sourceDirty = false
	view.viewport.Visible = false
	if source == nil then
		return
	end
	local function invalidate()
		view.sourceDirty = true
		view.onSourceChanged()
	end
	view.sourceConnections = {
		source.DescendantAdded:Connect(invalidate),
		source.DescendantRemoving:Connect(invalidate),
	}
	local model = copyVisual(source)
	if model == nil then
		return
	end
	model.Parent = view.world
	view.model = model
	local _, size = model:GetBoundingBox()
	view.radius = math.max(size.Magnitude * 0.5, CONFIG.PREVIEW_MINIMUM_RADIUS)
	fitCamera(view)
	view.viewport.Visible = true
end

function HotbarItemPreview.Destroy(view: View)
	view.sizeConnection:Disconnect()
	for _, connection in view.sourceConnections do
		connection:Disconnect()
	end
	table.clear(view.sourceConnections)
	view.viewport:Destroy()
	view.model = nil
	view.source = nil
end

return HotbarItemPreview
