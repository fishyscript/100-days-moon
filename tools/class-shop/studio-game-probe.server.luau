--!strict
-- Finite opt-in Studio QA; commands are Workspace JSON attributes, never source.
local RunService = game:GetService("RunService")
if
	not RunService:IsStudio()
	or not RunService:IsServer()
	or workspace:GetAttribute("ClassShopProbeEnabled") ~= true
then
	return
end
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local handled: { [string]: boolean } = {}
local busy = false
local function playerFor(request: any): Player
	local player = Players:GetPlayerByUserId(request.userId)
	assert(player and player.Parent == Players, "Player absent")
	return player :: Player
end
local State = require(Server.Modules.ExpeditionClassState)
local RunState = require(Server.Systems.RunState)
local Hunger = require(Server.Systems.HungerSystem)
local Loadout = require(Server.Systems.LoadoutSystem)
local Config = require(game.ReplicatedStorage.Shared.Config.GameConfig)
local CollectionService = game:GetService("CollectionService")
local Opening = require(Server.Systems.RunOpeningSystem)
local Enemies = require(Server.Systems.EnemySystem)
local WorldItems = require(Server.Systems.WorldItemSystem)
local Shield = require(Server.Systems.ShieldGenerator)
local restorePhase: (() -> ())? = nil
local phase: any = nil
local function restore()
	local callback = restorePhase
	restorePhase = nil
	phase = nil
	if callback then
		callback()
	end
end
local function targetFor(path: string): Instance
	local node: Instance = workspace
	for name in string.gmatch(path, "[^.]+") do
		if name ~= "Workspace" and name ~= "workspace" then
			node = assert(node:FindFirstChild(name), "Target path missing")
		end
	end
	assert(
		node:IsA("Model") and node:GetAttribute("NodeId") ~= nil and type(node:GetAttribute("Health")) == "number",
		"Registered ordinary ore required"
	)
	return node
end
local function execute(request: any): any
	if request.action == "restore" then
		restore()
		return { restored = true }
	end
	local player = playerFor(request)
	assert(
		RunState.GetState() == "Active" and RunState.IsPlayerAliveInRun(player) and State.IsReady(player),
		"Authorized living active player required"
	)
	if request.action == "killWave" then
		assert(RunState.IsOriginalParticipant(player), "Original opening participant required")
		assert(Opening.GetPhase() == Config.RUN_OPENING.PHASES.FIRST_CONTACT, "Opening raid is not active")
		local prefix = "Raid/" .. Config.RAIDS.SCHEDULE[1].id .. "/"
		local results = {}
		for _, enemy in CollectionService:GetTagged(Config.ENEMIES.TAG_NAME) do
			local source = enemy:GetAttribute("EnemySourceId")
			local humanoid = enemy:FindFirstChildOfClass("Humanoid")
			if
				enemy:IsA("Model")
				and type(source) == "string"
				and source:sub(1, #prefix) == prefix
				and humanoid
				and Enemies.IsAlive(enemy)
			then
				local damage = Enemies.Damage(enemy, humanoid.Health, nil, { applyKnockback = false })
				table.insert(results, { source = source, damage = damage })
			end
		end
		return {
			damaged = results,
			raidState = workspace:GetAttribute("RaidState"),
			wave = workspace:GetAttribute("RaidWave"),
		}
	elseif request.action == "fuelOne" then
		assert(RunState.IsOriginalParticipant(player), "Original opening participant required")
		assert(
			Opening.GetPhase() == Config.RUN_OPENING.PHASES.RESTORE_GENERATOR and not RunState.IsCinematicActive(),
			"Not in refueling phase"
		)
		local item: BasePart? = nil
		for _, candidate in CollectionService:GetTagged("WorldItem") do
			if
				candidate:IsA("BasePart")
				and candidate:GetAttribute("OpeningRequiredFuel") == true
				and candidate:GetAttribute("State") == "World"
				and candidate:GetAttribute("OpeningFuelConsumed") ~= true
				and candidate.Parent
			then
				item = candidate
				break
			end
		end
		assert(item, "No available required corpse")
		local intake = workspace.GameMap:FindFirstChild(Config.GENERATOR.FUEL_INTAKE.NAME)
		assert(intake and intake:IsA("BasePart"), "No fuel intake")
		local identity, rawFuel = item:GetAttribute("OpeningFuelIdentity"), WorldItems.GetFuelValue(item)
		local originalPose, velocity, angular = item.CFrame, item.AssemblyLinearVelocity, item.AssemblyAngularVelocity
		local originalInteractor = WorldItems.GetLastInteractor(item)
		local ok, failure = pcall(function()
			assert(WorldItems.SetLastInteractor(item, player))
			assert(WorldItems.SetItemCFrame(item, intake.CFrame))
			item.AssemblyLinearVelocity = Vector3.zero
			item.AssemblyAngularVelocity = Vector3.zero
			local deadline = os.clock() + 2
			repeat
				task.wait(0.1)
			until item.Parent == nil or os.clock() >= deadline
		end)
		if item.Parent then
			WorldItems.SetLastInteractor(item, originalInteractor)
			WorldItems.SetItemCFrame(item, originalPose)
			item.AssemblyLinearVelocity = velocity
			item.AssemblyAngularVelocity = angular
		end
		assert(ok, failure)
		return {
			identity = identity,
			rawFuel = rawFuel,
			consumed = item:GetAttribute("OpeningFuelConsumed") == true,
			retained = item.Parent ~= nil,
			active = Shield.IsActive(),
			phase = Opening.GetPhase(),
		}
	end
	if request.action == "snapshot" then
		return {
			classId = State.GetClassId(player),
			hunger = Hunger.GetHunger(player),
			opening = workspace:GetAttribute("RunOpeningPhase"),
			pickaxe = Loadout.GetEquippedItemType(player),
		}
	end
	if request.action == "finishMining" then
		assert(phase and phase.player == player, "No mining phase")
		local result = {
			before = phase.health,
			after = phase.target:GetAttribute("Health"),
			beforeStage = phase.stage,
			afterStage = phase.target:GetAttribute("Stage"),
			retained = phase.target.Parent ~= nil,
			classId = State.GetClassId(player),
			pickaxe = Loadout.GetEquippedItemType(player),
		}
		restore()
		return result
	end
	assert(request.action == "beginMining" or request.action == "hunger", "Unknown finite game action")
	assert(request.classId == "Astronaut" or request.classId == "Prospector", "Only Recruit/Salvager QA")
	restore()
	local character = assert(player.Character, "Character absent")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	assert(root and humanoid and humanoid.Health > 0, "Living rig required")
	assert(not RunState.IsCinematicActive() and player:GetAttribute("IsSprinting") ~= true, "Cinematic/sprint active")
	local originalClass, originalHunger, originalPose = State.GetClassId(player), Hunger.GetHunger(player), root.CFrame
	local originalVelocity, originalAngular = root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
	local originalAnchored = root.Anchored
	restorePhase = function()
		State.Unbind(player)
		State.Bind(player, "studio:" .. game.JobId, originalClass)
		State.MarkReady(player)
		if originalHunger then
			Hunger.SetHungerForRejoin(player, originalHunger)
		end
		if root.Parent then
			root.CFrame = originalPose
			root.Anchored = originalAnchored
			root.AssemblyLinearVelocity = originalVelocity
			root.AssemblyAngularVelocity = originalAngular
		end
	end
	State.Unbind(player)
	State.Bind(player, "class-qa:" .. request.id, request.classId)
	State.MarkReady(player)
	task.delay(30, function()
		if phase and phase.id == request.id then
			restore()
		end
	end)
	phase = { id = request.id, player = player }
	if request.action == "beginMining" then
		local target = targetFor(request.targetPath)
		phase.target = target
		phase.health = target:GetAttribute("Health")
		phase.stage = target:GetAttribute("Stage")
		return {
			before = phase.health,
			stage = phase.stage,
			classId = State.GetClassId(player),
			pickaxe = Loadout.GetEquippedItemType(player),
			targetPath = request.targetPath,
		}
	end
	assert(workspace:GetAttribute("RunOpeningPhase") == "NormalRun", "Normal opening completion required")
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	assert(originalHunger and originalHunger > Config.HUNGER.MAX * 0.5, "Hunger too low")
	local samples: { any } = {}
	local lastAt, lastValue = os.clock(), Hunger.GetHunger(player)
	local connection = player:GetAttributeChangedSignal("Hunger"):Connect(function()
		local at, value = os.clock(), Hunger.GetHunger(player)
		table.insert(samples, {
			at = at,
			elapsed = at - lastAt,
			before = lastValue,
			after = value,
			opening = workspace:GetAttribute("RunOpeningPhase"),
			sprinting = player:GetAttribute("IsSprinting"),
			speed = root.AssemblyLinearVelocity.Magnitude,
		})
		lastAt = at
		lastValue = value
	end)
	local startedAt = os.clock()
	local ok, err = pcall(function()
		task.wait(Config.HUNGER.UPDATE_INTERVAL_SECONDS * 8)
	end)
	connection:Disconnect()
	local result = {
		classId = State.GetClassId(player),
		startedAt = startedAt,
		endedAt = os.clock(),
		samples = samples,
		before = originalHunger,
		after = Hunger.GetHunger(player),
	}
	restore()
	assert(ok, err)
	return result
end
local function handle()
	if busy then
		return
	end
	local encoded = workspace:GetAttribute("ClassShopProbeCommand")
	if type(encoded) ~= "string" then
		return
	end
	local ok, request = pcall(function()
		return HttpService:JSONDecode(encoded)
	end)
	if
		not ok
		or type(request) ~= "table"
		or type(request.id) ~= "string"
		or #request.id > 80
		or handled[request.id]
	then
		return
	end
	handled[request.id] = true
	busy = true
	local succeeded, result = pcall(execute, request)
	if not succeeded then
		restore()
	end
	workspace:SetAttribute(
		"ClassShopProbeResult",
		HttpService:JSONEncode({
			id = request.id,
			ok = succeeded,
			result = if succeeded then result else tostring(result),
		})
	)
	busy = false
end
local connection = workspace:GetAttributeChangedSignal("ClassShopProbeCommand"):Connect(function()
	task.spawn(handle)
end)
task.delay(600, function()
	connection:Disconnect()
	restore()
end)
handle()
