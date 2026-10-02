--!strict
-- Scoped Studio QA only; deliberately absent from default.project.json.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or game.PlaceId ~= 114300851838412 then
	return
end

local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local HttpService = game:GetService("HttpService")
local systems = ServerScriptService:WaitForChild("Server"):WaitForChild("Systems")
local tests = ServerScriptService.Server:WaitForChild("Tests")
local requireModule = require :: (ModuleScript) -> any
local bridge = Instance.new("BindableFunction")
bridge.Name = "TerrainChunk5ReviewBridge"
bridge:SetAttribute("TerrainChunk5Review", true)

local results = Instance.new("Folder")
results.Name = "TerrainChunk5ReviewResults"
results:SetAttribute("TerrainChunk5Review", true)
results.Parent = ServerStorage

local allowed = {
	WorldGenerationReportTests = true,
	ResourceAllocationTests = true,
	GeneratorRevealRulesTests = true,
	RevealBoundaryRulesTests = true,
	LevelBoundaryRulesTests = true,
	ShieldBoundaryTerrainTests = true,
	TerrainHeightmapParityTests = true,
	TerrainReliefTests = true,
	ImportedRockPublisherTests = true,
	RockAssetRegistryTests = true,
	RegionalRockAppearanceTests = true,
	TerrainMaterialPaletteTests = true,
	OreRevealActivationTests = true,
	OreRevealRulesTests = true,
	WorldItemReleaseRulesTests = true,
	WorldItemInfoRulesTests = true,
	ParticleBurstRulesTests = true,
	ShieldRestartRulesTests = true,
}

bridge.OnInvoke = function(action: string, options: any): any
	assert(RunService:IsRunning(), "Use Play")
	local request = options or {}
	if action == "status" then
		local map = requireModule(systems.MapGenerationSystem)
		local shield = requireModule(systems.ShieldGenerator)
		return {
			report = map.GetGenerationReport(),
			runState = requireModule(systems.RunState).GetState(),
			openingPhase = requireModule(systems.RunOpeningSystem).GetPhase(),
			level = shield.GetLevel(),
			fuel = shield.GetFuelPercent(),
			active = shield.IsActive(),
		}
	elseif action == "tests" then
		assert(type(request.names) == "table" and #request.names > 0)
		assert(type(request.id) == "string" and results:FindFirstChild(request.id) == nil)
		for _, name in request.names do
			assert(allowed[name] == true, "Test is outside the chunk-5 allowlist")
		end
		local job = Instance.new("StringValue")
		job.Name = request.id
		job:SetAttribute("State", "Running")
		job.Parent = results
		task.spawn(function()
			local rows = {}
			for _, name in request.names do
				job:SetAttribute("CurrentTest", name)
				local started = os.clock()
				local ok, result = xpcall(function()
					return requireModule(tests:FindFirstChild(name) :: ModuleScript).Run()
				end, debug.traceback)
				table.insert(rows, { name = name, ok = ok, seconds = os.clock() - started, result = result })
				job.Value = HttpService:JSONEncode(rows)
				task.wait()
			end
			job:SetAttribute("State", "Complete")
		end)
		return { started = request.id }
	elseif action == "oreDamage" then
		assert(type(request.nodeId) == "string", "A runtime node ID is required")
		local config = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
		local ore = requireModule(systems.OreSpawner)
		for _, model in workspace.Runtime.OreNodes:GetChildren() do
			if model:GetAttribute("NodeId") == request.nodeId then
				return ore.TryDamage(model, config.MINING.PICKAXE_DAMAGE)
			end
		end
		return { applied = false, missing = true }
	end
	error("Unknown chunk-5 action")
end
bridge.Parent = ServerStorage
script.Destroying:Connect(function()
	bridge:Destroy()
	results:Destroy()
end)
