--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.CampConstructionRules)

local System = { Priority = 53 }
local CONFIG = GameConfig.RUN_OPENING.CONSTRUCTION

type PartState = { part: BasePart, collide: boolean, query: boolean, touch: boolean }
type Group = { parts: { PartState }, roots: { Instance }, ready: boolean?, timestamp: string, attribute: string }
local generator: Group = {
	parts = {},
	roots = {},
	ready = nil,
	timestamp = CONFIG.GENERATOR_STARTED_AT_ATTRIBUTE,
	attribute = CONFIG.GENERATOR_READY_ATTRIBUTE,
}
local machines: Group = {
	parts = {},
	roots = {},
	ready = nil,
	timestamp = CONFIG.MACHINES_STARTED_AT_ATTRIBUTE,
	attribute = CONFIG.MACHINES_READY_ATTRIBUTE,
}
local captured: { [BasePart]: boolean } = {}

local function applyPart(state: PartState, ready: boolean)
	state.part.CanCollide = ready and state.collide
	state.part.CanQuery = ready and state.query
	state.part.CanTouch = ready and state.touch
end

local function capture(group: Group, instance: Instance)
	if not instance:IsA("BasePart") or captured[instance] then
		return
	end
	captured[instance] = true
	local state =
		{ part = instance, collide = instance.CanCollide, query = instance.CanQuery, touch = instance.CanTouch }
	table.insert(group.parts, state)
	applyPart(state, group.ready == true)
end

local function bindRoot(group: Group, root: Instance)
	if table.find(group.roots, root) then
		return
	end
	table.insert(group.roots, root)
	capture(group, root)
	for _, descendant in root:GetDescendants() do
		capture(group, descendant)
	end
	root.DescendantAdded:Connect(function(descendant)
		capture(group, descendant)
	end)
end

local function clearPlayersFromNewColliders(group: Group)
	local colliders: { Instance } = {}
	for _, state in group.parts do
		if state.collide and state.part:IsDescendantOf(Workspace) then
			table.insert(colliders, state.part)
		end
	end
	if #colliders == 0 then
		return
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = colliders
	params.RespectCanCollide = true
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			if
				#Workspace:GetPartBoundsInBox(root.CFrame, GameConfig.RUN_OPENING.INITIAL_SPAWN.CLEARANCE_SIZE, params)
				> 0
			then
				-- Resolve only at construction completion; the existing opening placement validates ground and body clearance.
				local opening = require(script.Parent.RunOpeningSystem)
				local safePose = opening.GetRecoveryCFrame(character)
				if safePose then
					character:PivotTo(safePose)
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end
	end
end

local function refresh(group: Group)
	local ready = Rules.IsReady(Workspace:GetAttribute(group.timestamp), Workspace:GetServerTimeNow())
	if group.ready == ready then
		return
	end
	group.ready = ready
	for _, state in group.parts do
		if state.part:IsDescendantOf(Workspace) then
			applyPart(state, ready)
		end
	end
	if ready then
		clearPlayersFromNewColliders(group)
	end
	Workspace:SetAttribute(group.attribute, ready)
end

function System.Init()
	Workspace:SetAttribute(CONFIG.GENERATOR_READY_ATTRIBUTE, false)
	Workspace:SetAttribute(CONFIG.MACHINES_READY_ATTRIBUTE, false)
	local map = Workspace:WaitForChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local function bind(instance: Instance)
		if
			instance.Name == GameConfig.GENERATOR.VISUALS.RUNTIME_MODEL_NAME
			or instance.Name == GameConfig.GENERATOR.COLLISION.NAME
			or instance.Name == GameConfig.GENERATOR.COLLISION.ROOF_BLOCKER_NAME
			or instance.Name == GameConfig.GENERATOR.FUEL_INTAKE.NAME
		then
			bindRoot(generator, instance)
		elseif instance.Name == GameConfig.CRAFTING.CRAFT_AREA_NAME then
			bindRoot(machines, instance)
		end
	end
	for _, instance in map:GetChildren() do
		bind(instance)
	end
	map.ChildAdded:Connect(bind)
	Workspace:GetAttributeChangedSignal(generator.timestamp):Connect(function()
		refresh(generator)
	end)
	Workspace:GetAttributeChangedSignal(machines.timestamp):Connect(function()
		refresh(machines)
	end)
	refresh(generator)
	refresh(machines)
end

function System.Start()
	-- Two readiness checks only; descendant capture and collision work happen on changes, never per frame.
	while true do
		refresh(generator)
		refresh(machines)
		task.wait(CONFIG.UPDATE_SECONDS)
	end
end

return System
