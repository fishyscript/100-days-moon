--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local Rules = require(ReplicatedStorage.Shared.Modules.POILODRules)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Config = GameConfig.POI_LOD

type Record = {
	model: Model,
	near: { [BasePart]: boolean },
	clones: { [number]: Model },
	connections: { RBXScriptConnection },
	selected: number?,
}
local Controller = {}
local records: { [Model]: Record } = {}
local library: Instance? = nil
local localFolder: Folder? = nil

local function remove(model: Model)
	local record = records[model]
	if not record then
		return
	end
	records[model] = nil
	for _, connection in record.connections do
		connection:Disconnect()
	end
	for part in record.near do
		part.LocalTransparencyModifier = 0
	end
	for _, clone in record.clones do
		clone:Destroy()
	end
end

local function add(instance: Instance)
	if not instance:IsA("Model") or records[instance] then
		return
	end
	local record: Record = { model = instance, near = {}, clones = {}, connections = {}, selected = nil }
	records[instance] = record
	local function track(descendant: Instance)
		local visuals = instance:FindFirstChild(GameConfig.MAP_GENERATION.ASSETS.VISUALS_FOLDER_NAME)
		if descendant:IsA("BasePart") and visuals and descendant:IsDescendantOf(visuals) then
			record.near[descendant] = true
			descendant.LocalTransparencyModifier = if record.selected == 0 then 0 else 1
		end
	end
	table.insert(record.connections, instance.DescendantAdded:Connect(track))
	table.insert(
		record.connections,
		instance.DescendantRemoving:Connect(function(descendant)
			if descendant:IsA("BasePart") and record.near[descendant] then
				record.near[descendant] = nil
				descendant.LocalTransparencyModifier = 0
			end
		end)
	)
	for _, descendant in instance:GetDescendants() do
		track(descendant)
	end
end

local function update(record: Record, cameraPosition: Vector3, level: number)
	local model = record.model
	local root = model:FindFirstChild(GameConfig.MAP_GENERATION.ASSETS.PLACEMENT_ROOT_NAME)
	local required = model:GetAttribute("RequiredGeneratorLevel")
	local revealed = model:IsDescendantOf(Workspace)
		and model:GetAttribute("WorldBandReady") == true
		and type(required) == "number"
		and required <= level
	local selected = if root and root:IsA("BasePart")
		then Rules.Select(
			(root.Position - cameraPosition).Magnitude,
			record.selected,
			revealed,
			if GraphicsQuality.IsOn() then HUDConfig.PERFORMANCE.POI_LOD_NEAR_STUDS else nil
		)
		else nil
	if selected ~= nil and selected > 0 and not record.clones[selected] then
		local id = model:GetAttribute("POIId")
		local variants = if library and type(id) == "string" then library:FindFirstChild(id) else nil
		local template = if variants then variants:FindFirstChild(`LOD{selected}`) else nil
		if template and template:IsA("Model") and root and root:IsA("BasePart") then
			local clone = template:Clone()
			clone.Name = `{model.Name}_LOD{selected}`
			clone:PivotTo(root.CFrame)
			for _, part in clone:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
				end
			end
			record.clones[selected] = clone
		else
			-- A library still arriving over replication must not make a revealed POI disappear.
			selected = 0
		end
	end
	if selected == record.selected then
		return
	end
	record.selected = selected
	for part in record.near do
		part.LocalTransparencyModifier = if selected == 0 then 0 else 1
	end
	for lod, clone in record.clones do
		clone.Parent = if selected == lod then localFolder else nil
	end
end

function Controller.Start()
	library = ReplicatedStorage:WaitForChild(Config.LIBRARY_FOLDER_NAME)
	local folder = Instance.new("Folder")
	folder.Name = "LocalExpeditionPOIs"
	folder.Parent = Workspace
	localFolder = folder
	CollectionService:GetInstanceAddedSignal(Config.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(Config.TAG):Connect(function(instance)
		if instance:IsA("Model") then
			remove(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(Config.TAG) do
		add(instance)
	end
	while true do
		local camera = Workspace.CurrentCamera
		local gameMap = Workspace:FindFirstChild("GameMap")
		local generator = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
		local rawLevel = if generator then generator:GetAttribute("Level") else nil
		local level = if type(rawLevel) == "number"
			then math.max(rawLevel, GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL)
			else 0
		if camera then
			for _, record in records do
				update(record, camera.CFrame.Position, level)
			end
		end
		task.wait(Config.UPDATE_INTERVAL_SECONDS)
	end
end

return Controller
