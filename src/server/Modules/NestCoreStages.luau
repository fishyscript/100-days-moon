--!strict

-- Swaps the live Nest Core's look to one of its damage stages (docs/assets/nest-core.md, "Damage
-- stages"; NestConfig.CORE_STAGES). A stage is an anchored swap-source Model in
-- ServerStorage.Assets.Enemies.<FOLDER>: a PIVOT_NAME part where the template's root falls, and the
-- stage's parts (Head, Cage, Heart) placed around it. NestSystem decides when (NestRules.CoreStageIndex).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local STAGES = GameConfig.NEST.CORE_STAGES
local TEMPLATE_FOLDER_NAME = GameConfig.ENEMIES.TEMPLATE_FOLDER_NAME

local NestCoreStages = {}

local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string)
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[NestCoreStages] {message}`)
end

local function findStage(stageName: string): (Model?, BasePart?)
	local assets = ServerStorage:FindFirstChild("Assets")
	local enemies = if assets then assets:FindFirstChild(TEMPLATE_FOLDER_NAME) else nil
	local folder = if enemies then enemies:FindFirstChild(STAGES.FOLDER) else nil
	local stage = if folder then folder:FindFirstChild(stageName) else nil
	local pivot = if stage then stage:FindFirstChild(STAGES.PIVOT_NAME) else nil
	if stage == nil or not stage:IsA("Model") or pivot == nil or not pivot:IsA("BasePart") then
		return nil, nil
	end
	return stage, pivot
end

-- The configured stages that aren't installed (empty when all are), for NestSystem.Init's warning.
function NestCoreStages.FindMissing(): { string }
	local missing: { string } = {}
	for _, stage in STAGES.STAGES do
		if findStage(stage.model) == nil then
			table.insert(missing, stage.model)
		end
	end
	return missing
end

-- Replaces every part of the live core but its root with the stage's, welded to the root at the
-- same offsets from it as from the stage's pivot. The health bar re-measures from the new Head
-- (EnemyHealthBarController listens for it). False, leaving the core as it was, when the stage
-- isn't installed or has no parts.
function NestCoreStages.Apply(model: Model, root: BasePart, stageName: string): boolean
	local stage, pivot = findStage(stageName)
	if stage == nil or pivot == nil then
		warnOnce(stageName, `{STAGES.FOLDER}.{stageName} with a {STAGES.PIVOT_NAME} part is not installed`)
		return false
	end
	local fresh: { BasePart } = {}
	for _, source in stage:GetChildren() do
		if not source:IsA("BasePart") or source == pivot then
			continue
		end
		-- Nil for a part that isn't Archivable.
		local part: BasePart? = source:Clone()
		if part == nil then
			warnOnce(stageName, `{source:GetFullName()} must be Archivable`)
			return false
		end
		part.CFrame = root.CFrame * pivot.CFrame:ToObjectSpace(source.CFrame)
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CollisionGroup = root.CollisionGroup
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
		table.insert(fresh, part)
	end
	if #fresh == 0 then
		warnOnce(stageName, `{stage:GetFullName()} has no parts besides its {STAGES.PIVOT_NAME}`)
		return false
	end
	local old: { [Instance]: boolean } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= root then
			old[child] = true
		end
	end
	-- The template welds its parts from the root: those welds go with the parts.
	for _, child in root:GetChildren() do
		if
			child:IsA("WeldConstraint") and ((child.Part0 and old[child.Part0]) or (child.Part1 and old[child.Part1]))
		then
			child:Destroy()
		end
	end
	for part in old do
		part:Destroy()
	end
	for _, part in fresh do
		part.Parent = model
	end
	return true
end

return table.freeze(NestCoreStages)
