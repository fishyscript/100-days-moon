--!strict
-- Temporary QA LocalScript. Copy into a synced client Tests folder only for Studio.
-- Commands: set LocalPlayer.OnboardingPresentationProbeCommand to a JSON object
-- with a unique id and action snapshot/reducedMotion/miningHit/craft/worldItem/exitCrafting.
-- This observes by default. It never remounts UI or changes gameplay unless commanded.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
if not RunService:IsStudio() or Workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true then
	return
end

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
while Players.LocalPlayer == nil do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
end
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local SAMPLE_SECONDS = 0.1
local DURATION_SECONDS = 300
local MAX_EVENTS = 240
local MAX_LOG_BYTES = 48000
local LOG_ATTRIBUTE = "OnboardingPresentationProbeLog"
local COMMAND_ATTRIBUTE = "OnboardingPresentationProbeCommand"
local RESULT_ATTRIBUTE = "OnboardingPresentationProbeResult"
local startedAt = Workspace:GetServerTimeNow()
local events: { any } = {}
local dropped = 0
local previous: { [string]: any } = {}
local sequence = 0
local network: any = nil
local connections: { RBXScriptConnection } = {}
local stopped = false

local workspaceAttributes = {
	"RunOpeningPhase",
	"RunOpeningRevision",
	"RunOpeningPhaseStartedAt",
	"RunOpeningPhaseEndsAt",
	"OpeningVitalsRevealEndsAt",
	"OpeningDayOneStartedAt",
	"OpeningDayOneRevision",
	"RunState",
	"CurrentDay",
	"RaidState",
	"RaidCinematicActive",
	"OpeningReservedCoal",
	"OpeningBraceletUnfundedCount",
	"OpeningBraceletOutstandingCount",
}
local playerAttributes = {
	"OpeningPickaxeClaimed",
	"OpeningBraceletAcquired",
	"OpeningProtectedRecovery",
	"ClientOpeningDayOneCompletedRevision",
	"ClientOpeningDayOneCompletedAt",
	"ClientOpeningDayCounterCompletedRevision",
	"ReducedHudMotion",
	"MaxOxygen",
	"CraftingActive",
	"CraftingPresentationActive",
	"CraftingOutputInteractionActive",
	"CraftingMaterial_Coal",
	"EquippedItemType",
	"HotbarSlot1ItemType",
	"HotbarSlot2ItemType",
	"SackCapacity",
	"SackCount",
	"IsAlive",
}

local function rounded(value: number): number
	return math.round(value * 1000) / 1000
end

local function guiState(state: { [string]: any }, key: string, instance: Instance?)
	if instance == nil or not instance:IsA("GuiObject") then
		state[key] = "missing"
		return
	end
	state[key] = instance.Visible
	state[key .. "Position"] = string.format(
		"%.4f,%.1f,%.4f,%.1f",
		instance.Position.X.Scale,
		instance.Position.X.Offset,
		instance.Position.Y.Scale,
		instance.Position.Y.Offset
	)
	state[key .. "BackgroundTransparency"] = rounded(instance.BackgroundTransparency)
end

local function snapshot(): { [string]: any }
	local state: { [string]: any } = {}
	for _, name in workspaceAttributes do
		local value = Workspace:GetAttribute(name)
		state["w:" .. name] = if value == nil then "unset" else value
	end
	for _, name in playerAttributes do
		local value = player:GetAttribute(name)
		state["p:" .. name] = if value == nil then "unset" else value
	end
	local oxygen = player:GetAttribute("Oxygen")
	state["p:Oxygen"] = if type(oxygen) == "number" then math.floor(oxygen) else "unset"
	local gameHud = playerGui:FindFirstChild("GameHUD")
	local moonHud = playerGui:FindFirstChild("MoonHUD")
	state.gameHudEnabled = if gameHud and gameHud:IsA("ScreenGui") then gameHud.Enabled else "missing"
	state.moonHudEnabled = if moonHud and moonHud:IsA("ScreenGui") then moonHud.Enabled else "missing"
	guiState(state, "status", if gameHud then gameHud:FindFirstChild("Status") else nil)
	guiState(state, "dayPanel", if gameHud then gameHud:FindFirstChild("DayPanel") else nil)
	local moonRoot = if moonHud then moonHud:FindFirstChild("Root") else nil
	guiState(state, "dayTransition", if moonRoot then moonRoot:FindFirstChild("DayTransition") else nil)
	local resourceGui = playerGui:FindFirstChild("FabricatorUI")
	local main = if resourceGui then resourceGui:FindFirstChild("Main") else nil
	local list = if main then main:FindFirstChild("ListF") else nil
	local grid = if list then list:FindFirstChild("ScrollingFrame") else nil
	local cards: { string } = {}
	if grid then
		for _, child in grid:GetChildren() do
			if child:IsA("GuiButton") and child.Visible and type(child:GetAttribute("RecipeId")) == "string" then
				table.insert(cards, child.Name)
			end
		end
	end
	table.sort(cards)
	state.recipeCards = table.concat(cards, ",")
	state.resourceEnabled = if resourceGui and resourceGui:IsA("ScreenGui") then resourceGui.Enabled else "missing"
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	state.health = if humanoid then rounded(humanoid.Health) else "missing"
	return state
end

local function publish()
	local function encode(): string
		return HttpService:JSONEncode({
			version = 1,
			startedAt = startedAt,
			sampleSeconds = SAMPLE_SECONDS,
			dropped = dropped,
			stopped = stopped,
			events = events,
		})
	end
	local encoded = encode()
	while (#events > MAX_EVENTS or #encoded > MAX_LOG_BYTES) and #events > 1 do
		local discardIndex = 2
		for index, event in events do
			if event.reason == "sample" then
				discardIndex = index
				break
			end
		end
		table.remove(events, discardIndex)
		dropped += 1
		encoded = encode()
	end
	player:SetAttribute(LOG_ATTRIBUTE, encoded)
end

local function observe(reason: string, force: boolean?)
	local state = snapshot()
	local changes: { [string]: any } = {}
	for key, value in state do
		if force or previous[key] ~= value then
			changes[key] = value
		end
	end
	previous = state
	if next(changes) ~= nil then
		if
			reason == "sample" and (changes.status ~= nil or changes.dayPanel ~= nil or changes.dayTransition ~= nil)
		then
			reason = "uiVisibility"
		end
		table.insert(events, { t = rounded(Workspace:GetServerTimeNow()), reason = reason, changes = changes })
		publish()
	end
end

local function resolvePath(path: any): Instance?
	local segments: any = if type(path) == "string" then string.split(path, ".") else path
	if type(segments) ~= "table" then
		return nil
	end
	local instance: Instance? = game
	for index, name in segments do
		if index == 1 and (name == "game" or name == "Game") then
			continue
		end
		if index == 1 and (name == "workspace" or name == "Workspace") then
			instance = Workspace
		else
			instance = if instance and type(name) == "string" then instance:FindFirstChild(name) else nil
		end
	end
	return instance
end

local function vector(value: any): Vector3?
	if
		type(value) == "table"
		and type(value[1]) == "number"
		and type(value[2]) == "number"
		and type(value[3]) == "number"
	then
		return Vector3.new(value[1], value[2], value[3])
	end
	return nil
end

local function nearestCoal(): Model?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local best: Model? = nil
	local distance = math.huge
	for _, candidate in CollectionService:GetTagged("OreNode") do
		if candidate:IsA("Model") and candidate:GetAttribute("OpeningRequiredCoal") == true then
			local candidateDistance = (candidate:GetPivot().Position - root.Position).Magnitude
			if candidateDistance < distance then
				best, distance = candidate, candidateDistance
			end
		end
	end
	return best
end

local function handleCommand(command: any): any
	assert(type(command) == "table", "Command must be a JSON object")
	if command.action == "snapshot" then
		observe("commandSnapshot", true)
		return { snapshot = snapshot() }
	elseif command.action == "reducedMotion" then
		assert(type(command.value) == "boolean", "reducedMotion requires boolean value")
		player:SetAttribute("ReducedHudMotion", command.value)
		return { reducedMotion = command.value }
	end
	if network == nil then
		network = require(ReplicatedStorage.Shared.Modules.Network)
	end
	if command.action == "miningHit" then
		local target = if command.targetPath ~= nil then resolvePath(command.targetPath) else nearestCoal()
		assert(target and target:IsA("Model"), "No coal Model target")
		local collider = target.PrimaryPart
			or target:FindFirstChild("GameplayCollider", true)
			or target:FindFirstChild("Collider", true)
		assert(collider and collider:IsA("BasePart"), "Target has no Collider")
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		assert(root and root:IsA("BasePart"), "No character root")
		local half = collider.Size * 0.5
		local localPoint = collider.CFrame:PointToObjectSpace(root.Position)
		local hitPosition = vector(command.hitPosition)
			or collider.CFrame:PointToWorldSpace(
				Vector3.new(
					math.clamp(localPoint.X, -half.X, half.X),
					math.clamp(localPoint.Y, -half.Y, half.Y),
					math.clamp(localPoint.Z, -half.Z, half.Z)
				)
			)
		sequence = (sequence + 1) % 65536
		network.Packets.MiningRequest.send({ sequence = sequence, target = target, hitPosition = hitPosition })
		return {
			sent = true,
			sequence = sequence,
			target = target:GetFullName(),
			nodeId = target:GetAttribute("NodeId"),
		}
	elseif command.action == "craft" then
		assert(type(command.recipeId) == "string", "craft requires recipeId")
		network.Packets.CraftingRequest.send({ recipeId = command.recipeId })
		return { sent = true, recipeId = command.recipeId }
	elseif command.action == "exitCrafting" then
		network.Packets.CraftingSessionRequest.send({ action = network.CraftingAction.Exit })
		return { sent = true }
	elseif command.action == "worldItem" then
		local item = resolvePath(command.targetPath)
		assert(item and item:IsA("BasePart"), "worldItem requires the world-item handle targetPath")
		local action = network.WorldItemAction[command.operation]
		assert(type(action) == "number", "operation must be BeginDrag/EndDrag/Pickup/Use")
		local revision = item:GetAttribute("Revision")
		assert(type(revision) == "number", "Target has no world-item Revision")
		network.Packets.WorldItemRequest.send({
			action = action,
			item = item,
			revision = revision,
			position = vector(command.position),
		})
		return { sent = true, operation = command.operation, target = item:GetFullName(), revision = revision }
	end
	error("Unsupported action (no remount command is implemented)")
end

local function runCommand()
	if stopped or Workspace:GetAttribute("OnboardingPlayProbeEnabled") ~= true then
		return
	end
	local raw = player:GetAttribute(COMMAND_ATTRIBUTE)
	if type(raw) ~= "string" then
		return
	end
	local id: any = nil
	local ok, result = pcall(function()
		local command = HttpService:JSONDecode(raw)
		id = command.id
		return handleCommand(command)
	end)
	player:SetAttribute(
		RESULT_ATTRIBUTE,
		HttpService:JSONEncode({
			id = id,
			ok = ok,
			t = rounded(Workspace:GetServerTimeNow()),
			result = if ok then result else tostring(result),
		})
	)
end

observe("started", true)
for _, name in workspaceAttributes do
	table.insert(
		connections,
		Workspace:GetAttributeChangedSignal(name):Connect(function()
			observe("workspace:" .. name)
		end)
	)
end
for _, name in playerAttributes do
	table.insert(
		connections,
		player:GetAttributeChangedSignal(name):Connect(function()
			observe("player:" .. name)
		end)
	)
end
table.insert(connections, player:GetAttributeChangedSignal(COMMAND_ATTRIBUTE):Connect(runCommand))
player:SetAttribute("OnboardingPresentationProbeReady", true)
while
	Workspace:GetServerTimeNow() - startedAt < DURATION_SECONDS
	and Workspace:GetAttribute("OnboardingPlayProbeEnabled") == true
do
	task.wait(SAMPLE_SECONDS)
	observe("sample")
end
stopped = true
for _, connection in connections do
	connection:Disconnect()
end
observe("stopped", true)
player:SetAttribute("OnboardingPresentationProbeReady", false)
