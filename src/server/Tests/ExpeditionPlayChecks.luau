--!strict
-- Explicit Studio-only smoke test. Consumes one cache in the disposable Play session.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Tests = {}

function Tests.Run(): { [string]: any }
	assert(RunService:IsStudio() and RunService:IsServer() and RunService:IsRunning(), "Requires Studio server Play")
	local Systems = script.Parent.Parent.Systems
	local Map = require(Systems.MapGenerationSystem)
	local Outcrops = require(Systems.OutcropSystem)
	local Items = require(Systems.WorldItemSystem)
	local RunState = require(Systems.RunState)
	local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
	assert(Map.GetGenerationState() == "Ready", "Wait for all world regions to reach Ready")
	local player: Player? = nil
	for _, candidate in Players:GetPlayers() do
		if RunState.CanPlayerAct(candidate) then
			player = candidate
			break
		end
	end
	assert(player and player.Character, "A living player must finish the opening sequence first")
	local actor = player :: Player
	local root = (actor.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	assert(root, "Missing player root")
	local created: { BasePart } = {}
	local foodResults = {}
	local ok, failure = xpcall(function()
		for _, id in Config.OUTCROPS.FOOD_ITEMS do
			local item = Items.SpawnItem(id, root.Position, actor)
			assert(item, `Could not spawn {id}`)
			table.insert(created, item)
			local stored = Items.TakeNearbyForStorage(actor, item)
			assert(stored and stored.kind == "WorldItem" and stored.itemType == id, `Could not store {id}`)
			local released = Items.SpawnStoredItem(id, root.Position, false, actor)
			assert(released, `Could not release {id}`)
			table.insert(created, released)
			local consumed, hunger = Items.ConsumeConsumable(actor, released)
			assert(consumed == id and hunger == (Config.CONSUMABLES :: any)[id].hungerRestore, `Could not eat {id}`)
			assert(released.Parent == nil, `Consumed {id} remained in world`)
			assert(Items.ConsumeConsumable(actor, released) == nil, `Consumed {id} twice`)
			table.insert(foodResults, { itemType = id, hungerRestore = hunger })
		end
	end, debug.traceback)
	for _, item in created do
		Items.DestroyItem(item)
	end
	assert(ok, tostring(failure))
	local folder = workspace:FindFirstChild(Config.OUTCROPS.RUNTIME_FOLDER_NAME, true)
	assert(folder, "Missing runtime caches")
	local target: Model? = nil
	local lockedCount = 0
	for _, instance in folder:GetChildren() do
		if instance:IsA("Model") then
			if instance:GetAttribute("WorldBandReady") ~= true then
				assert(not Outcrops.TryDamage(instance, 10000, actor).applied, "Damaged a locked cache")
				assert(instance.PrimaryPart and not instance.PrimaryPart.CanQuery, "Locked cache accepts ray hits")
				lockedCount += 1
			elseif instance:GetAttribute("Stage") == "Intact" then
				target = target or instance
			end
		end
	end
	assert(target, "No accessible intact cache remains for the test")
	local cache = target :: Model
	local visual = cache:FindFirstChild("Visuals") :: Model
	local anchor = visual:GetPivot()
	assert(not Outcrops.TryDamage(cache, 0 / 0, actor).applied, "Accepted invalid damage")
	assert(
		Outcrops.TryDamage(cache, 1, actor).applied and cache:GetAttribute("Stage") == "Intact",
		"Partial hit failed"
	)
	assert(
		Outcrops.TryDamage(cache, 10000, actor).applied and cache:GetAttribute("Stage") == "Exposed",
		"First break skipped exposure"
	)
	assert((cache:FindFirstChild("Visuals") :: Model):GetPivot() == anchor, "Exposure moved the ground anchor")
	local expected = Outcrops.GetRequiredRewardCapacity(cache, 10000)
	assert(expected and expected > 0, "No final rewards")
	local container = Items.GetWorldItemsContainer()
	local before: { [Instance]: boolean } = {}
	for _, item in container:GetChildren() do
		before[item] = true
	end
	local result = Outcrops.TryDamage(cache, 10000, actor)
	assert(result.applied and result.destroyed and cache:GetAttribute("Stage") == "Spent", "Final break failed")
	assert((cache:FindFirstChild("Visuals") :: Model):GetPivot() == anchor, "Depletion moved the ground anchor")
	assert(
		not CollectionService:HasTag(cache, "MineableOre") and not (cache.PrimaryPart :: BasePart).CanQuery,
		"Spent cache remains mineable"
	)
	local rewards = {}
	for _, item in container:GetChildren() do
		if not before[item] then
			local handle = Items.ResolveItemHandle(item)
			assert(handle, "Reward has no item handle")
			table.insert(rewards, Items.GetItemType(handle))
			Items.DestroyItem(handle)
		end
	end
	assert(#rewards == expected, "Final reward count differs from reserved capacity")
	assert(not Outcrops.TryDamage(cache, 10000, actor).applied, "Depleted cache paid out twice")
	return { foods = foodResults, minedCache = cache.Name, rewards = rewards, lockedCachesChecked = lockedCount }
end

return table.freeze(Tests)
