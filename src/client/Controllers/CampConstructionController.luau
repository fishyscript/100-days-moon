--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.CampConstructionRules)

type Kind = "Generator" | "Machines"
type PartState = {
	part: BasePart,
	modifier: number,
	clone: BasePart?,
	tween: Tween?,
}
type EffectState = {
	instance: Instance,
	enabled: boolean,
	applied: boolean,
	connection: RBXScriptConnection?,
}
type RootState = {
	instance: Instance,
	kind: Kind,
	stage: Rules.Stage,
	revision: number,
	parts: { [BasePart]: PartState },
	effects: { [Instance]: EffectState },
	connections: { RBXScriptConnection },
	queued: boolean,
}

local Controller = { Priority = 34 }
local CONFIG = GameConfig.RUN_OPENING.CONSTRUCTION
local player = Players.LocalPlayer
local roots: { [Instance]: RootState } = {}
local completedStarts: { [Instance]: number } = {}
local visualFolder: Folder? = nil
local observedMap: Instance? = nil
local mapConnection: RBXScriptConnection? = nil

local function getStartedAt(instance: Instance, kind: Kind): any
	if kind == "Generator" then
		local upgradeStartedAt = instance:GetAttribute(CONFIG.GENERATOR_STARTED_AT_ATTRIBUTE)
		if upgradeStartedAt ~= nil then
			return upgradeStartedAt
		end
	end
	return Workspace:GetAttribute(
		if kind == "Generator" then CONFIG.GENERATOR_STARTED_AT_ATTRIBUTE else CONFIG.MACHINES_STARTED_AT_ATTRIBUTE
	)
end

local function getStage(instance: Instance, kind: Kind): Rules.Stage
	local startedAt = getStartedAt(instance, kind)
	local stage =
		Rules.GetStage(startedAt, Workspace:GetServerTimeNow(), player:GetAttribute("ReducedHudMotion") == true)
	if stage == "Hidden" then
		completedStarts[instance] = nil
	elseif stage == "Visible" then
		completedStarts[instance] = startedAt
	elseif completedStarts[instance] == startedAt then
		return "Visible"
	end
	return stage :: Rules.Stage
end

local function readEnabled(instance: Instance): boolean?
	if instance:IsA("ParticleEmitter") or instance:IsA("Beam") or instance:IsA("Trail") then
		return instance.Enabled
	elseif instance:IsA("Light") then
		return instance.Enabled
	elseif instance:IsA("LayerCollector") then
		return instance.Enabled
	elseif instance:IsA("Highlight") then
		return instance.Enabled
	end
	return nil
end

local function writeEnabled(state: EffectState, enabled: boolean)
	state.applied = enabled
	local instance = state.instance
	if instance:IsA("ParticleEmitter") then
		instance.Enabled = enabled
		if not enabled then
			instance:Clear()
		end
	elseif instance:IsA("Beam") then
		instance.Enabled = enabled
	elseif instance:IsA("Trail") then
		instance.Enabled = enabled
	elseif instance:IsA("Light") then
		instance.Enabled = enabled
	elseif instance:IsA("LayerCollector") then
		instance.Enabled = enabled
	elseif instance:IsA("Highlight") then
		instance.Enabled = enabled
	end
end

local function clearPartAnimation(state: PartState)
	if state.tween then
		state.tween:Cancel()
		state.tween = nil
	end
	if state.clone then
		state.clone:Destroy()
		state.clone = nil
	end
end

local function ensureVisualFolder(): Folder
	if visualFolder and visualFolder.Parent then
		return visualFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.RUNTIME_FOLDER_NAME
	folder:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	folder.Parent = Workspace
	visualFolder = folder
	return folder
end

local function clonePart(source: BasePart): BasePart?
	if not source.Archivable or source.Transparency >= 1 then
		return nil
	end
	local clone = source:Clone()
	-- Clone only artwork. No server machine geometry, scripts, welds, effects,
	-- interaction prompts, or physics contracts are moved by the presentation.
	for _, descendant in clone:GetDescendants() do
		if
			descendant.Parent ~= nil
			and not descendant:IsA("DataModelMesh")
			and not descendant:IsA("SurfaceAppearance")
			and not descendant:IsA("Decal")
			and not descendant:IsA("Texture")
		then
			descendant:Destroy()
		end
	end
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.LocalTransparencyModifier = 0
	clone.Transparency = 1
	clone:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	return clone
end

local function bottomY(part: BasePart): number
	local frame, size = part.CFrame, part.Size
	local halfHeight = (
		math.abs(frame.RightVector.Y) * size.X
		+ math.abs(frame.UpVector.Y) * size.Y
		+ math.abs(frame.LookVector.Y) * size.Z
	) * 0.5
	return frame.Position.Y - halfHeight
end

local function revealPart(state: PartState)
	clearPartAnimation(state)
	state.part.LocalTransparencyModifier = state.modifier
end

local reconcileRoot: (RootState) -> ()

local function queueReconcile(root: RootState)
	if root.queued then
		return
	end
	root.queued = true
	task.defer(function()
		root.queued = false
		if roots[root.instance] == root then
			reconcileRoot(root)
		end
	end)
end

local function observeDescendant(root: RootState, instance: Instance)
	if instance:IsA("BasePart") and root.parts[instance] == nil then
		root.parts[instance] =
			{ part = instance, modifier = instance.LocalTransparencyModifier, clone = nil, tween = nil }
		if root.stage ~= "Visible" then
			instance.LocalTransparencyModifier = 1
		end
	end
	local enabled = readEnabled(instance)
	if enabled ~= nil and root.effects[instance] == nil then
		local effect: EffectState = { instance = instance, enabled = enabled, applied = enabled, connection = nil }
		root.effects[instance] = effect
		effect.connection = instance.Changed:Connect(function(property)
			if property ~= "Enabled" then
				return
			end
			local nextEnabled = readEnabled(instance) == true
			-- Comparing the applied value also handles deferred property signals;
			-- our own suppression must not replace the authored enabled state.
			if nextEnabled == effect.applied then
				return
			end
			effect.enabled = nextEnabled
			effect.applied = nextEnabled
			if root.stage ~= "Visible" then
				writeEnabled(effect, false)
			end
		end)
		if root.stage ~= "Visible" then
			writeEnabled(effect, false)
		end
	end
end

reconcileRoot = function(root: RootState)
	root.revision += 1
	local revision = root.revision
	local stage = getStage(root.instance, root.kind)
	root.stage = stage :: Rules.Stage
	for _, effect in root.effects do
		writeEnabled(effect, stage == "Visible" and effect.enabled)
	end
	local minimumY, maximumY = math.huge, -math.huge
	if stage == "Building" then
		for part in root.parts do
			if part.Transparency < 1 then
				local height = bottomY(part)
				minimumY = math.min(minimumY, height)
				maximumY = math.max(maximumY, height)
			end
		end
	end
	local startedAt = getStartedAt(root.instance, root.kind)
	for part, state in root.parts do
		clearPartAnimation(state)
		if stage == "Visible" then
			part.LocalTransparencyModifier = state.modifier
		else
			part.LocalTransparencyModifier = 1
			if stage == "Building" and part.Transparency < 1 then
				local delaySeconds = Rules.GetPartDelay(bottomY(part), minimumY, maximumY)
				local now = Workspace:GetServerTimeNow()
				local progress = Rules.GetPartProgress(startedAt, now, delaySeconds)
				if progress >= 1 then
					revealPart(state)
				else
					local clone = clonePart(part)
					if clone then
						state.clone = clone
						local finalFrame = part.CFrame
						local lowFrame = finalFrame - Vector3.yAxis * CONFIG.RISE_DISTANCE_STUDS
						local eased = TweenService:GetValue(progress, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
						clone.CFrame = lowFrame:Lerp(finalFrame, eased)
						clone.Transparency = 1 + (part.Transparency - 1) * eased
						clone.Parent = ensureVisualFolder()
						local function beginTween()
							if roots[root.instance] ~= root or root.revision ~= revision or state.clone ~= clone then
								return
							end
							local remaining = math.max(
								0,
								startedAt + delaySeconds + CONFIG.PART_TWEEN_SECONDS - Workspace:GetServerTimeNow()
							)
							if remaining <= 0 then
								revealPart(state)
								return
							end
							local tween = TweenService:Create(
								clone,
								TweenInfo.new(remaining, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
								{
									CFrame = finalFrame,
									Transparency = part.Transparency,
								}
							)
							state.tween = tween
							tween.Completed:Once(function(playbackState)
								if playbackState == Enum.PlaybackState.Completed and root.revision == revision then
									revealPart(state)
								end
							end)
							tween:Play()
						end
						task.delay(math.max(0, startedAt + delaySeconds - now), beginTween)
					end
				end
			end
		end
	end
	if stage == "Building" then
		task.delay(math.max(0, startedAt + CONFIG.DURATION_SECONDS - Workspace:GetServerTimeNow()), function()
			if roots[root.instance] == root and root.revision == revision then
				reconcileRoot(root)
			end
		end)
	elseif stage == "Hidden" and type(startedAt) == "number" and startedAt < math.huge then
		local untilStart = startedAt - Workspace:GetServerTimeNow()
		if untilStart > 0 then
			-- Replication may beat the local estimate of server time by a frame.
			task.delay(untilStart, function()
				if roots[root.instance] == root and root.revision == revision then
					reconcileRoot(root)
				end
			end)
		end
	end
end

local function unbindRoot(root: RootState)
	roots[root.instance] = nil
	completedStarts[root.instance] = nil
	root.revision += 1
	for _, connection in root.connections do
		connection:Disconnect()
	end
	for _, effect in root.effects do
		if effect.connection then
			effect.connection:Disconnect()
		end
		writeEnabled(effect, effect.enabled)
	end
	for _, state in root.parts do
		revealPart(state)
	end
end

local function bindRoot(instance: Instance, kind: Kind)
	if roots[instance] then
		return
	end
	local root: RootState = {
		instance = instance,
		kind = kind,
		stage = getStage(instance, kind),
		revision = 0,
		parts = {},
		effects = {},
		connections = {},
		queued = false,
	}
	roots[instance] = root
	if kind == "Generator" then
		table.insert(
			root.connections,
			instance:GetAttributeChangedSignal(CONFIG.GENERATOR_STARTED_AT_ATTRIBUTE):Connect(function()
				queueReconcile(root)
			end)
		)
	end
	observeDescendant(root, instance)
	for _, descendant in instance:GetDescendants() do
		observeDescendant(root, descendant)
	end
	table.insert(
		root.connections,
		instance.DescendantAdded:Connect(function(descendant)
			observeDescendant(root, descendant)
			queueReconcile(root)
		end)
	)
	table.insert(
		root.connections,
		instance.DescendantRemoving:Connect(function(descendant)
			local state = root.parts[descendant :: BasePart]
			if state then
				revealPart(state)
				root.parts[state.part] = nil
			end
			local effect = root.effects[descendant]
			if effect then
				if effect.connection then
					effect.connection:Disconnect()
				end
				writeEnabled(effect, effect.enabled)
				root.effects[descendant] = nil
			end
		end)
	)
	table.insert(
		root.connections,
		instance.AncestryChanged:Connect(function()
			if not instance:IsDescendantOf(Workspace) then
				unbindRoot(root)
			end
		end)
	)
	reconcileRoot(root)
end

local function considerMapChild(child: Instance)
	if
		child.Name == GameConfig.GENERATOR.VISUALS.RUNTIME_MODEL_NAME
		or child.Name == GameConfig.GENERATOR.FUEL_INTAKE.NAME
	then
		bindRoot(child, "Generator")
	elseif child.Name == GameConfig.CRAFTING.CRAFT_AREA_NAME then
		bindRoot(child, "Machines")
	end
end

local function observeMap(map: Instance)
	if observedMap == map then
		return
	end
	if mapConnection then
		mapConnection:Disconnect()
	end
	observedMap = map
	mapConnection = map.ChildAdded:Connect(considerMapChild)
	for _, child in map:GetChildren() do
		considerMapChild(child)
	end
end

function Controller.Init()
	local old = Workspace:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	if old and old:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true then
		old:Destroy()
	end
	local function reconcileAll()
		for _, root in roots do
			reconcileRoot(root)
		end
	end
	Workspace:GetAttributeChangedSignal(CONFIG.GENERATOR_STARTED_AT_ATTRIBUTE):Connect(reconcileAll)
	Workspace:GetAttributeChangedSignal(CONFIG.MACHINES_STARTED_AT_ATTRIBUTE):Connect(reconcileAll)
	player:GetAttributeChangedSignal("ReducedHudMotion"):Connect(reconcileAll)
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == GameConfig.CRAFTING.GAME_MAP_NAME then
			observeMap(child)
		end
	end)
	local map = Workspace:FindFirstChild(GameConfig.CRAFTING.GAME_MAP_NAME)
	if map then
		observeMap(map)
	end
end

return Controller
