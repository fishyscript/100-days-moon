--!strict
-- Temporary native QA: copy into server Tests, enable BraceletPickupProbe before
-- Play, then remove the mapped copy. Setup advances combat, seeds 3 Coal, and
-- releases a genuinely purchased T1 output onto the authored plate for client QA.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or workspace:GetAttribute("BraceletPickupProbe") ~= true then
	return
end
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Systems = game.ServerScriptService.Server.Systems
local Config = require(game.ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(Systems.RunState)
local WorldItems = require(Systems.WorldItemSystem)
local Loadout = require(Systems.LoadoutSystem)
local Enemies = require(Systems.EnemySystem)
local Shield = require(Systems.ShieldGenerator)
local Crafting = require(Systems.CraftingSystem)
local function waitFor(predicate: () -> boolean)
	local deadline = os.clock() + 120
	repeat
		task.wait(0.1)
	until predicate() or os.clock() > deadline
	assert(predicate(), "Bracelet pickup probe setup timed out")
end
local function run()
	waitFor(function()
		return workspace:GetAttribute("RunOpeningPhase") == "CollectPickaxes"
	end)
	local player = assert(Players:GetPlayers()[1])
	local character = assert(player.Character)
	for _, item in CollectionService:GetTagged("WorldItem") do
		if item:IsA("BasePart") and item:GetAttribute("OpeningStarterPickaxe") == true then
			character:PivotTo(CFrame.new(item.Position + Vector3.new(0, 2, 3)))
			assert(WorldItems.TryPickupLoadoutItem(player, item, item:GetAttribute("Revision")))
			break
		end
	end
	local killedWaves: { [number]: boolean } = {}
	waitFor(function()
		local wave = workspace:GetAttribute("RaidWave")
		if workspace:GetAttribute("RaidState") == "Active" and type(wave) == "number" and not killedWaves[wave] then
			killedWaves[wave] = true
			for _, enemy in CollectionService:GetTagged(Config.ENEMIES.TAG_NAME) do
				local humanoid = enemy:FindFirstChildOfClass("Humanoid")
				if enemy:IsA("Model") and humanoid and Enemies.IsAlive(enemy) then
					Enemies.Damage(enemy, humanoid.Health, nil, { applyKnockback = false })
				end
			end
		end
		return workspace:GetAttribute("RunOpeningPhase") == "RestoreGenerator"
	end)
	assert(Shield.AddFuel(Config.GENERATOR.ONBOARDING_FUEL_REQUIREMENT))
	waitFor(function()
		return workspace:GetAttribute("RunOpeningPhase") == "NormalRun"
			and workspace:GetAttribute(Config.RUN_OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) == true
	end)
	local fabricator = workspace.GameMap.CraftArea.Fabricator
	local plate = assert(fabricator:FindFirstChild(Config.CRAFTING.BUILD_PLATE_NAME, true)) :: BasePart
	local hover = fabricator:FindFirstChild(Config.CRAFTING.OUTPUT.HOVER_PART_NAME) :: BasePart
	character:PivotTo(CFrame.new(hover.Position + Vector3.new(0, 0, 4)))
	assert(Crafting.AddMaterial(player, "Coal", 3))
	player:SetAttribute(Config.CRAFTING.ACTIVE_ATTRIBUTE_NAME, true)
	local accepted, reason, outputId = Crafting.TryCraft(player, "LunarBraceletT1")
	assert(accepted, tostring(reason))
	task.wait(Config.CRAFTING.OUTPUT.REVEAL_SECONDS + 0.2)
	local output: BasePart? = nil
	for _, item in CollectionService:GetTagged("WorldItem") do
		if item:IsA("BasePart") and item:GetAttribute("CraftedOutputId") == outputId then
			output = item
		end
	end
	local item = assert(output)
	local grabbed, revision = WorldItems.TryBeginDrag(player, item)
	assert(grabbed, "Could not release purchased tray fixture")
	player:SetAttribute(Config.CRAFTING.ACTIVE_ATTRIBUTE_NAME, false)
	WorldItems.EndDrag(player, revision)
	local position = plate.Position + Vector3.yAxis * (plate.Size.Y / 2 + 2)
	assert(WorldItems.SetItemCFrame(item, CFrame.new(position)))
	item.AssemblyLinearVelocity = Vector3.zero
	item:SetAttribute("BraceletPickupProbeOutput", true)
	character:PivotTo(CFrame.new(position + Vector3.new(4, 1, 4)))
	task.wait(1)
	workspace:SetAttribute("BraceletPickupProbeReady", true)
	workspace:SetAttribute("BraceletPickupProbeOutputId", outputId)
	return {
		outputId = outputId,
		slot2 = player:GetAttribute("HotbarSlot2ItemType"),
		capacity = player:GetAttribute("SackCapacity"),
		state = item:GetAttribute("State"),
		revision = item:GetAttribute("Revision"),
		claim = Loadout.CanAcquireStarterPickaxe(player),
		canAct = RunState.CanPlayerAct(player),
	}
end
local ok, result = xpcall(run, debug.traceback)
workspace:SetAttribute("BraceletPickupProbeSetup", HttpService:JSONEncode({ ok = ok, result = result }))
