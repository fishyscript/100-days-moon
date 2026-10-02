--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CONFIG = GameConfig.POI_VISUALS.CRIMSON_PULSE

type Vein = { part: BasePart, model: Model, light: PointLight, originalColor: Color3 }
local veins: { [Instance]: Vein } = {}
local started = false
local CrimsonPulseController = {}

local function remove(instance: Instance)
	local vein = veins[instance]
	if vein == nil then
		return
	end
	veins[instance] = nil
	vein.light:Destroy()
	vein.part.Color = vein.originalColor
end

local function add(instance: Instance)
	if veins[instance] ~= nil or not instance:IsA("BasePart") or not instance:IsDescendantOf(Workspace) then
		return
	end
	local model = instance:FindFirstAncestorOfClass("Model")
	if model == nil or model:GetAttribute("POIId") ~= "CrimsonImpactAnomaly" then
		return
	end
	local light = Instance.new("PointLight")
	light.Name = "CrimsonPulseLight"
	light.Color = CONFIG.LIGHT_COLOR
	light.Range = CONFIG.LIGHT_RANGE_STUDS
	light.Shadows = false
	light.Enabled = false
	light.Parent = instance
	veins[instance] = { part = instance, model = model, light = light, originalColor = instance.Color }
end

function CrimsonPulseController.Start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(CONFIG.TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(CONFIG.TAG):Connect(remove)
	for _, instance in CollectionService:GetTagged(CONFIG.TAG) do
		add(instance)
	end
	task.spawn(function()
		-- Two cached veins at most; a bounded 20 Hz loop avoids per-frame discovery or allocations.
		while started do
			local camera = Workspace.CurrentCamera
			local alpha = (1 - math.cos(Workspace:GetServerTimeNow() * math.pi * 2 / CONFIG.PERIOD_SECONDS)) * 0.5
			for instance, vein in veins do
				if not instance:IsDescendantOf(Workspace) then
					remove(instance)
					continue
				end
				local visible = camera ~= nil
					and vein.model:GetAttribute("WorldBandReady") == true
					and vein.part.Transparency < 1
					and (camera.CFrame.Position - vein.part.Position).Magnitude <= CONFIG.MAX_DISTANCE_STUDS
				vein.light.Enabled = visible
				if visible then
					vein.part.Color = CONFIG.DIM_COLOR:Lerp(CONFIG.BRIGHT_COLOR, alpha)
					vein.light.Brightness = CONFIG.MIN_BRIGHTNESS
						+ (CONFIG.MAX_BRIGHTNESS - CONFIG.MIN_BRIGHTNESS) * alpha
				else
					vein.part.Color = vein.originalColor
				end
			end
			task.wait(CONFIG.UPDATE_SECONDS)
		end
	end)
end

return CrimsonPulseController
