--!strict

-- Disposable Edit-mode camera preview. The game uses OreRevealPresentation instead.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Preview = {}

function Preview.Start(folder: Folder, config: any, rules: any): BindableFunction
	assert(RunService:IsStudio() and not RunService:IsRunning(), "Glow preview requires Studio Edit")
	assert(folder:IsDescendantOf(Workspace), "Review folder must be visible in Workspace")
	local previous = folder:FindFirstChild("StopLunaciteGlowPreview")
	if previous and previous:IsA("BindableFunction") then
		previous:Invoke()
	end
	local appearances: { { model: Model, part: MeshPart, appearance: SurfaceAppearance, original: number } } = {}
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute(config.RESOURCE_ATTRIBUTE) == config.RESOURCE_ID then
			local near = model:FindFirstChild("MineralNear")
			assert(near and near:IsA("MeshPart"), "Missing near mineral mesh")
			local appearance = near:FindFirstChildOfClass("SurfaceAppearance")
			assert(
				appearance and appearance:GetAttribute(config.APPEARANCE_ATTRIBUTE) == true,
				"Missing glow authoring"
			)
			table.insert(
				appearances,
				{ model = model, part = near, appearance = appearance, original = appearance.EmissiveStrength }
			)
		end
	end
	assert(#appearances > 0, "No authored Lunacite preview")
	local bridge = Instance.new("BindableFunction")
	bridge.Name = "StopLunaciteGlowPreview"
	bridge.Parent = folder
	local running = true
	local frameConnection: RBXScriptConnection? = nil
	local destroyConnection: RBXScriptConnection? = nil
	local function stop(): boolean
		if not running then
			return true
		end
		running = false
		if frameConnection then
			frameConnection:Disconnect()
		end
		if destroyConnection then
			destroyConnection:Disconnect()
		end
		for _, entry in appearances do
			entry.appearance.EmissiveStrength = entry.original
		end
		bridge:Destroy()
		return true
	end
	bridge.OnInvoke = stop
	destroyConnection = bridge.Destroying:Connect(stop)
	local elapsed, cadence = 0, 0
	frameConnection = RunService.Heartbeat:Connect(function(dt)
		if RunService:IsRunning() or not folder:IsDescendantOf(Workspace) then
			stop()
			return
		end
		elapsed = (elapsed + dt) % config.PERIOD_SECONDS
		cadence += dt
		if cadence < config.UPDATE_SECONDS then
			return
		end
		cadence %= config.UPDATE_SECONDS
		local camera = Workspace.CurrentCamera
		-- Only cached preview surfaces at the configured cadence; no per-frame discovery or allocations.
		for _, entry in appearances do
			if entry.model.Parent ~= nil and entry.appearance.Parent ~= nil then
				local distance = if camera
					then (camera.CFrame.Position - entry.model:GetPivot().Position).Magnitude
					else math.huge
				entry.appearance.EmissiveStrength =
					rules.GetGlowStrength(distance, 1 - entry.part.Transparency, elapsed, config)
			end
		end
	end)
	return bridge
end

return table.freeze(Preview)
