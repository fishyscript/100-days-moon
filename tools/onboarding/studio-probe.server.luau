--!strict
-- Temporary Studio launcher: copy beside server Tests, sync, enable the Workspace
-- attribute before Play, then remove the mapped copy after validation.
local RunService = game:GetService("RunService")
if
	not RunService:IsStudio()
	or not RunService:IsServer()
	or workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true
then
	return
end

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Systems = game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Systems")
local Config = require(game.ReplicatedStorage.Shared.Config.GameConfig)
local RunState = require(Systems.RunState)
local Opening = require(Systems.RunOpeningSystem)
local WorldItems = require(Systems.WorldItemSystem)
local Enemies = require(Systems.EnemySystem)
local Shield = require(Systems.ShieldGenerator)
local Life = require(Systems.PlayerLifeSystem)
local Loadout = require(Systems.LoadoutSystem)
type Request = { [string]: any }
local observations: { any } = {}
local busy = false
local handled: { [string]: boolean } = {}
local startedAt = workspace:GetServerTimeNow()
local workspaceKeys = {
	"RunState",
	"RunOpeningPhase",
	"RunOpeningRevision",
	"RunOpeningPhaseStartedAt",
	"RunOpeningPhaseEndsAt",
	"RaidCinematicActive",
	"RaidState",
	"RaidNumber",
	"RaidWave",
	"RaidWaveCount",
	"RaidEnemiesRemaining",
	"OpeningVitalsRevealEndsAt",
	"OpeningDayOneStartedAt",
	"OpeningDayOneRevision",
	"CurrentDay",
	"DayTimeRemaining",
}
local playerKeys = {
	"RunParticipant",
	"IsAlive",
	"OpeningInitialSpawnPlaced",
	"OpeningPickaxeClaimed",
	"OpeningOxygenSeeded",
	"Oxygen",
	"MaxOxygen",
	"OpeningRecoveryUsed",
	"OpeningRecovering",
	"FoundationTutorialFirstContactComplete",
	"OpeningBraceletAcquired",
	"OpeningBraceletCrafted",
}
local generatorKeys = { "Level", "FuelPercent", "RechargePercent", "IsActive", "StartupPowerRestored" }

local function attributes(instance: Instance, keys: { string }): Request
	local values: Request = {}
	for _, key in keys do
		values[key] = instance:GetAttribute(key)
	end
	return values
end

local function position(value: Vector3): { number }
	return { value.X, value.Y, value.Z }
end

local function observe(instance: Instance, label: string, keys: { string })
	local function record(key: string)
		if #observations >= 512 then
			table.remove(observations, 1)
		end
		table.insert(
			observations,
			{ at = workspace:GetServerTimeNow(), subject = label, key = key, value = instance:GetAttribute(key) }
		)
	end
	for _, key in keys do
		record(key)
		instance:GetAttributeChangedSignal(key):Connect(function()
			record(key)
		end)
	end
end

observe(workspace, "workspace", workspaceKeys)
for _, player in Players:GetPlayers() do
	observe(player, tostring(player.UserId), playerKeys)
end
Players.PlayerAdded:Connect(function(player)
	observe(player, tostring(player.UserId), playerKeys)
end)

local function snapshot(): Request
	local result: Request = {
		at = workspace:GetServerTimeNow(),
		startedAt = startedAt,
		apiState = RunState.GetState(),
		participantCount = RunState.GetParticipantCount(),
		originalCrewSize = RunState.GetOriginalCrewSize(),
		phase = Opening.GetSnapshot(),
		workspace = attributes(workspace, workspaceKeys),
		players = {},
		worldItems = {},
		generator = {
			level = Shield.GetLevel(),
			fuelPercent = Shield.GetFuelPercent(),
			active = Shield.IsActive(),
			blocked = Shield.IsFuelIntakeBlocked(),
		},
		observations = table.clone(observations),
	}
	for _, player in Players:GetPlayers() do
		local data = attributes(player, playerKeys)
		data.userId = player.UserId
		data.original = RunState.IsOriginalParticipant(player)
		data.canAct = RunState.CanPlayerAct(player)
		data.canTakeDamage = RunState.CanPlayerTakeDamage(player)
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		data.health = if humanoid then humanoid.Health else nil
		data.position = if root and root:IsA("BasePart") then position(root.Position) else nil
		data.tools = {}
		for _, container in { character, player:FindFirstChildOfClass("Backpack") } do
			if container then
				for _, child in container:GetChildren() do
					if child:IsA("Tool") then
						table.insert(data.tools, child.Name)
					end
				end
			end
		end
		table.insert(result.players, data)
	end
	for _, item in CollectionService:GetTagged("WorldItem") do
		if
			item:IsA("BasePart")
			and (item:GetAttribute("OpeningStarterPickaxe") == true or item:GetAttribute("OpeningRequiredFuel") == true)
		then
			table.insert(result.worldItems, {
				name = item.Name,
				itemType = item:GetAttribute("ItemType"),
				state = item:GetAttribute("State"),
				pickaxe = item:GetAttribute("OpeningStarterPickaxe"),
				fuel = item:GetAttribute("OpeningRequiredFuel"),
				identity = item:GetAttribute("OpeningFuelIdentity"),
				revision = item:GetAttribute("Revision"),
				position = position(item.Position),
				rawFuel = WorldItems.GetFuelValue(item),
			})
		end
	end
	return result
end

local function playerFor(request: Request): Player
	local player = if type(request.userId) == "number"
		then Players:GetPlayerByUserId(request.userId)
		else Players:GetPlayers()[1]
	assert(player ~= nil and RunState.IsOriginalParticipant(player), "No eligible original player")
	return player
end

local function findItem(attribute: string): BasePart?
	for _, item in CollectionService:GetTagged("WorldItem") do
		if item:IsA("BasePart") and item:GetAttribute(attribute) == true and item:GetAttribute("State") == "World" then
			return item
		end
	end
	return nil
end

local function moveNear(player: Player, item: BasePart)
	local character = assert(player.Character, "No character")
	local root = character:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), "No character root")
	character:PivotTo(CFrame.new(item.Position + Vector3.new(0, 2, 3)))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function execute(request: Request): any
	assert(
		RunState.GetState() == workspace:GetAttribute("RunState") and RunState.GetParticipantCount() > 0,
		"Probe does not share initialized live server state"
	)
	local action = request.action
	if action == "snapshot" then
		return snapshot()
	end
	local player = playerFor(request)
	if action == "equipSlot" then
		return { accepted = Loadout.EquipSlot(player, request.slot), slot = player:GetAttribute("EquippedSlot") }
	elseif action == "advanceDay" then
		local cycle = require(Systems.DayCycle)
		cycle.AdvanceDay()
		return {
			day = cycle.GetCurrentDay(),
			presentationEndsAt = cycle.GetPresentationEndsAt(),
			at = workspace:GetServerTimeNow(),
		}
	end
	if action == "starter" or action == "secondPickaxe" then
		assert(RunState.CanPlayerAct(player), "Player cannot act during cinematic/crafting/death")
		if action == "secondPickaxe" then
			assert(player:GetAttribute("OpeningPickaxeClaimed") == true, "First acquisition is required")
		end
		local item = findItem("OpeningStarterPickaxe")
		local temporary = false
		if item == nil and action == "secondPickaxe" then
			item = WorldItems.SpawnRequiredOpeningItem(
				"Pickaxe",
				assert(player.Character):GetPivot().Position + Vector3.new(0, 0, 3)
			)
			assert(item, "Could not create duplicate-test item")
			item:SetAttribute("OpeningStarterPickaxe", true)
			temporary = true
		end
		assert(item, "No unclaimed physical pickaxe")
		if request.move ~= false then
			moveNear(player, item)
		end
		local eligible = Loadout.CanAcquireStarterPickaxe(player)
		local accepted, reason = WorldItems.TryPickupLoadoutItem(player, item, item:GetAttribute("Revision"))
		local retained = item.Parent ~= nil
		if temporary and retained then
			WorldItems.DestroyItem(item)
		end
		return {
			accepted = accepted,
			reason = reason,
			eligible = eligible,
			retained = retained,
			claimed = player:GetAttribute("OpeningPickaxeClaimed"),
		}
	elseif action == "damageProtection" then
		assert(Opening.IsVitalsProtected(), "Only run protected damage probe during protected opening")
		local humanoid = assert(assert(player.Character):FindFirstChildOfClass("Humanoid"), "No Humanoid")
		local health = humanoid.Health
		Life.ApplyOxygenDamage(player, 1)
		return {
			before = health,
			after = humanoid.Health,
			canTakeDamage = RunState.CanPlayerTakeDamage(player),
			phase = Opening.GetPhase(),
		}
	elseif action == "killWave" then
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
				table.insert(results, {
					name = enemy.Name,
					source = source,
					damage = Enemies.Damage(enemy, humanoid.Health, nil, { applyKnockback = false }),
				})
			end
		end
		return {
			damaged = results,
			wave = workspace:GetAttribute("RaidWave"),
			raidState = workspace:GetAttribute("RaidState"),
		}
	elseif action == "fuelOne" then
		assert(
			Opening.GetPhase() == Config.RUN_OPENING.PHASES.RESTORE_GENERATOR and not RunState.IsCinematicActive(),
			"Not in refueling phase"
		)
		local item = assert(findItem("OpeningRequiredFuel"), "No available required corpse")
		local intake = workspace.GameMap:FindFirstChild(Config.GENERATOR.FUEL_INTAKE.NAME)
		assert(intake and intake:IsA("BasePart"), "No fuel intake")
		local identity, rawFuel = item:GetAttribute("OpeningFuelIdentity"), WorldItems.GetFuelValue(item)
		assert(WorldItems.SetLastInteractor(item, player))
		assert(WorldItems.SetItemCFrame(item, intake.CFrame))
		item.AssemblyLinearVelocity = Vector3.zero
		item.AssemblyAngularVelocity = Vector3.zero
		local deadline = os.clock() + 2
		repeat
			task.wait(0.1)
		until item.Parent == nil or os.clock() >= deadline
		return {
			identity = identity,
			rawFuel = rawFuel,
			consumed = item:GetAttribute("OpeningFuelConsumed") == true,
			retained = item.Parent ~= nil,
			level = Shield.GetLevel(),
			fuelPercent = Shield.GetFuelPercent(),
			active = Shield.IsActive(),
			blocked = Shield.IsFuelIntakeBlocked(),
			phase = Opening.GetPhase(),
		}
	end
	for _, name in { "OnboardingBraceletProbes", "OnboardingFuelProbes" } do
		local helper = script.Parent:FindFirstChild(name)
		if helper and helper:IsA("ModuleScript") then
			local probes = require(helper)
			if probes.IsAction(action) then
				return probes.Handle(action, request, player)
			end
		end
	end
	error("Unknown probe action: " .. tostring(action))
end

workspace:SetAttribute("OnboardingPlayProbeReady", false)
workspace:GetAttributeChangedSignal("OnboardingPlayProbeCommand"):Connect(function()
	if workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true then
		return
	end
	local raw = workspace:GetAttribute("OnboardingPlayProbeCommand")
	if type(raw) ~= "string" then
		return
	end
	local decoded, request = pcall(HttpService.JSONDecode, HttpService, raw)
	if not decoded or type(request) ~= "table" or (type(request.id) ~= "string" and type(request.id) ~= "number") then
		return
	end
	local id = tostring(request.id)
	if handled[id] then
		return
	end
	local function respond(ok: boolean, result: any, failure: string?)
		workspace:SetAttribute(
			"OnboardingPlayProbeResult",
			HttpService:JSONEncode({
				id = request.id,
				action = request.action,
				ok = ok,
				result = result,
				error = failure,
				at = workspace:GetServerTimeNow(),
			})
		)
	end
	if busy then
		respond(false, nil, "Probe busy; retry with a new id")
		return
	end
	if workspace:GetAttribute("OnboardingPlayProbeReady") ~= true then
		respond(false, nil, "Live run is not ready")
		return
	end
	handled[id] = true
	busy = true
	local ok, result = xpcall(function()
		return execute(request)
	end, debug.traceback)
	busy = false
	respond(ok, if ok then result else nil, if ok then nil else tostring(result))
end)

while RunState.GetState() ~= "Active" and workspace:GetAttribute("OnboardingPlayProbeEnabled") == true do
	task.wait(0.1)
end
if workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true then
	return
end
local marker = workspace.GameMap:FindFirstChild("GeneratorMarker")
if marker then
	observe(marker, "generator", generatorKeys)
end
workspace:SetAttribute("OnboardingPlayProbeReady", true)
print("[OnboardingPlayProbe] Ready in live server; awaiting explicit command")
