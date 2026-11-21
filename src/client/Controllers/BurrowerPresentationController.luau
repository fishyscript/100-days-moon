--!strict

-- The Burrower's tells (docs/specs/exploration-phase-2.md, "The tell"): a rock hiding one gives a small
-- shake every few seconds with a wisp of dust and a quiet scrape heard only up close; the first hit
-- shakes it hard until it bursts out; underground a dust trail runs along the surface; the ground
-- bulges before it erupts. Replicated state only (the rock's BurrowerRock tag and BurrowerWindupAt
-- attribute, the Burrower's EnemyState), no remote. The dust is VFX templates played through VFXEmit
-- (PRESENTATION.*_EFFECT); the sounds are SoundCues.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)

local CONFIG = GameConfig.BURROWER
local ROCKS = CONFIG.ROCKS
local ENCOUNTER = CONFIG.ENCOUNTER
local PRESENTATION = CONFIG.PRESENTATION
local STATES = CONFIG.STATES
local COLLIDER_NAME: string = GameConfig.MINING.ASSETS.GAMEPLAY_COLLIDER_NAME
local ENEMY_TAG: string = GameConfig.ENEMIES.TAG_NAME
local SCHEDULE_STEP_SECONDS = 0.25

type RockTell = {
	model: Model,
	nextShakeAt: number,
	revision: number,
	-- The visible parts and where they rest, taken while no shake runs, so a shake that starts
	-- during another never takes a jittered position for the rest.
	shaking: boolean,
	parts: { BasePart },
	origins: { CFrame },
	connections: { RBXScriptConnection },
}

type BurrowerTell = {
	model: Model,
	trailRevision: number,
	trail: VFXEmit.Handle?,
	connections: { RBXScriptConnection },
}

local BurrowerPresentationController = {
	Priority = 74,
}

local started = false
local rocks: { [Model]: RockTell } = {}
local burrowers: { [Model]: BurrowerTell } = {}
local rng = Random.new()
local warnedTemplates: { [string]: boolean } = {}
local groundProbe = RaycastParams.new()
groundProbe.FilterType = Enum.RaycastFilterType.Exclude
groundProbe.RespectCanCollide = true

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

local function listenerPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return cameraPosition()
end

local function findTemplate(name: string): Instance?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local assets = if shared then shared:FindFirstChild("Assets") else nil
	local folder = if assets then assets:FindFirstChild("VFX") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	if template == nil and not warnedTemplates[name] then
		warnedTemplates[name] = true
		warn(`[BurrowerPresentationController] Missing VFX template {name}`)
	end
	return template
end

local function playEffect(name: string, cframe: CFrame): VFXEmit.Handle?
	local template = findTemplate(name)
	return if template then VFXEmit.play(template, cframe) else nil
end

-- On the ground at `position`, tilted to its slope (upright where no ground is found).
local function groundFrame(position: Vector3): CFrame
	local exclude: { Instance } = {}
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(exclude, runtime)
	end
	local character = Players.LocalPlayer.Character
	if character then
		table.insert(exclude, character)
	end
	groundProbe.FilterDescendantsInstances = exclude
	local reach = Vector3.yAxis * PRESENTATION.GROUND_PROBE_STUDS
	local hit = Workspace:Raycast(position + reach, -2 * reach, groundProbe)
	if hit == nil then
		return CFrame.new(position)
	end
	local normal = hit.Normal
	local axis = Vector3.yAxis:Cross(normal)
	if axis.Magnitude < 1e-4 then
		return CFrame.new(hit.Position)
	end
	return CFrame.new(hit.Position) * CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(normal.Y, -1, 1)))
end

local function rockBase(model: Model): Vector3
	local center, size = model:GetBoundingBox()
	return center.Position - Vector3.new(0, size.Y / 2 - 0.3, 0)
end

-- Jitters the rock's visible parts (never its GameplayCollider) for `seconds`, then puts them back.
-- Per-step work for at most a second, only for a rock near the camera.
local function shake(tell: RockTell, amplitude: number, seconds: number)
	tell.revision += 1
	local revision = tell.revision
	local model = tell.model
	if not tell.shaking then
		table.clear(tell.parts)
		table.clear(tell.origins)
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") and descendant.Name ~= COLLIDER_NAME then
				table.insert(tell.parts, descendant)
				table.insert(tell.origins, descendant.CFrame)
			end
		end
	end
	local parts, origins = tell.parts, tell.origins
	if #parts == 0 then
		return
	end
	tell.shaking = true
	task.spawn(function()
		local elapsed = 0
		while elapsed < seconds and tell.revision == revision and model.Parent ~= nil do
			local fade = 1 - 0.5 * (elapsed / seconds)
			local offset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-1, 1))
				* (amplitude * fade)
			for index, part in parts do
				part.CFrame = origins[index] + offset
			end
			task.wait(PRESENTATION.SHAKE_STEP_SECONDS)
			elapsed += PRESENTATION.SHAKE_STEP_SECONDS
		end
		if tell.revision ~= revision then
			-- A newer shake took over; it restores the rest positions when it ends.
			return
		end
		if model.Parent ~= nil then
			for index, part in parts do
				if part.Parent ~= nil then
					part.CFrame = origins[index]
				end
			end
		end
		tell.shaking = false
	end)
end

local function playCue(name: string, position: Vector3, maxDistance: number?)
	if not SoundCues.has(name) then
		return
	end
	local listener = listenerPosition()
	if maxDistance ~= nil and (listener == nil or (listener - position).Magnitude > maxDistance) then
		return
	end
	SoundCues.playAt(name, position)
end

local function idleTell(tell: RockTell)
	local camera = cameraPosition()
	local base = rockBase(tell.model)
	if camera == nil or (camera - base).Magnitude > PRESENTATION.TELL_MAX_DISTANCE_STUDS then
		return
	end
	shake(tell, PRESENTATION.SHAKE_AMPLITUDE_STUDS, PRESENTATION.SHAKE_SECONDS)
	playEffect(PRESENTATION.WISP_EFFECT, CFrame.new(base))
	playCue(PRESENTATION.SCRAPE_CUE, base, PRESENTATION.SCRAPE_MAX_DISTANCE_STUDS)
end

local function windupTell(tell: RockTell)
	local startedAt = tell.model:GetAttribute(ROCKS.WINDUP_ATTRIBUTE)
	if type(startedAt) ~= "number" then
		return
	end
	local remaining = ENCOUNTER.WINDUP_SECONDS - (Workspace:GetServerTimeNow() - startedAt)
	if remaining <= 0 then
		return
	end
	shake(tell, PRESENTATION.WINDUP_AMPLITUDE_STUDS, remaining)
	local base = rockBase(tell.model)
	playEffect(PRESENTATION.BULGE_EFFECT, CFrame.new(base))
	playCue(PRESENTATION.RUMBLE_CUE, base, nil)
end

local function removeRock(model: Model)
	local tell = rocks[model]
	if tell == nil then
		return
	end
	rocks[model] = nil
	tell.revision += 1
	for _, connection in tell.connections do
		connection:Disconnect()
	end
end

local function addRock(instance: Instance)
	if not instance:IsA("Model") or rocks[instance] ~= nil then
		return
	end
	local model = instance
	local tell: RockTell = {
		model = model,
		nextShakeAt = os.clock()
			+ rng:NextNumber(PRESENTATION.SHAKE_MIN_GAP_SECONDS, PRESENTATION.SHAKE_MAX_GAP_SECONDS),
		revision = 0,
		shaking = false,
		parts = {},
		origins = {},
		connections = {},
	}
	rocks[model] = tell
	table.insert(
		tell.connections,
		model:GetAttributeChangedSignal(ROCKS.WINDUP_ATTRIBUTE):Connect(function()
			windupTell(tell)
		end)
	)
	table.insert(
		tell.connections,
		model.AncestryChanged:Connect(function()
			if model.Parent == nil then
				removeRock(model)
			end
		end)
	)
	windupTell(tell)
end

local function getRoot(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function groundBelow(model: Model): Vector3?
	local root = getRoot(model)
	if root == nil then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local lift = root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 0)
	return root.Position - Vector3.new(0, lift, 0)
end

local function placeEffect(handle: VFXEmit.Handle, position: Vector3)
	local root = handle.root
	if root:IsA("Model") then
		root:PivotTo(CFrame.new(position))
	elseif root:IsA("BasePart") then
		root.CFrame = CFrame.new(position)
	end
end

-- Ends the trail softly: its emitters stop, and the copy goes once the dust already out has faded
-- (TRAIL_FADE_SECONDS). stop() at once would delete the dust mid-air.
local function endTrail(tell: BurrowerTell)
	local handle = tell.trail
	if handle == nil then
		return
	end
	tell.trail = nil
	if handle.finished then
		return
	end
	for _, descendant in handle.root:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			descendant.Enabled = false
		end
	end
	task.delay(PRESENTATION.TRAIL_FADE_SECONDS, function()
		handle:stop()
	end)
end

-- A dust trail along the surface while it travels underground, until the state changes.
-- Starts once its root has streamed in (a Burrower can arrive mid-dive without it).
local function startTrail(tell: BurrowerTell)
	endTrail(tell)
	local template = findTemplate(PRESENTATION.TRAIL_EFFECT)
	if template == nil then
		return
	end
	local revision = tell.trailRevision
	task.spawn(function()
		local handle: VFXEmit.Handle? = nil
		while tell.trailRevision == revision and tell.model.Parent ~= nil do
			local at = groundBelow(tell.model)
			if at ~= nil then
				if handle == nil then
					handle = VFXEmit.play(template, CFrame.new(at))
					tell.trail = handle
				elseif handle.finished then
					return
				else
					placeEffect(handle, at)
				end
			end
			task.wait(PRESENTATION.TRAIL_STEP_SECONDS)
		end
	end)
end

-- A one-shot at the Burrower's feet with its sound. Before the root has streamed in, it waits up to
-- ROOT_WAIT_SECONDS for it, and plays only if the state hasn't changed meanwhile (trailRevision moves
-- on every state change).
local function playAtFeet(tell: BurrowerTell, effect: string, cue: string)
	local position = groundBelow(tell.model)
	if position ~= nil then
		playEffect(effect, groundFrame(position))
		playCue(cue, position, nil)
		return
	end
	local revision = tell.trailRevision
	task.spawn(function()
		local root = tell.model:WaitForChild("HumanoidRootPart", PRESENTATION.ROOT_WAIT_SECONDS)
		local at = if root ~= nil and tell.trailRevision == revision then groundBelow(tell.model) else nil
		if at ~= nil then
			playEffect(effect, groundFrame(at))
			playCue(cue, at, nil)
		end
	end)
end

-- `initial` is the first look at a Burrower that spawned or streamed in mid-state: a running trail
-- starts, and only the bulge and eruption play (below); no other one-shot plays out of step.
local function onBurrowerState(tell: BurrowerTell, initial: boolean)
	local state = tell.model:GetAttribute("EnemyState")
	tell.trailRevision += 1
	endTrail(tell)
	if state == STATES.BURROWING then
		startTrail(tell)
	end
	-- A Burrower is born surfacing (a Nest guard) or erupting (a triggered rock: BurrowerSystem spawns
	-- and erupts it in one step), so a first look at either still plays it.
	if initial and state ~= STATES.SURFACING and state ~= STATES.ERUPTING then
		return
	end
	if state == STATES.BURROWING or state == STATES.RETREATING then
		local position = groundBelow(tell.model)
		if position then
			playCue(PRESENTATION.DIG_CUE, position, nil)
		end
	end
	if state == STATES.SURFACING then
		playAtFeet(tell, PRESENTATION.BULGE_EFFECT, PRESENTATION.RUMBLE_CUE)
	elseif state == STATES.ERUPTING then
		playAtFeet(tell, PRESENTATION.ERUPT_EFFECT, PRESENTATION.ERUPT_CUE)
	elseif state == PRESENTATION.BITE_STATE then
		local root = getRoot(tell.model)
		if root then
			playCue(PRESENTATION.BITE_CUE, root.Position, nil)
		end
	end
end

local function removeBurrower(model: Model)
	local tell = burrowers[model]
	if tell == nil then
		return
	end
	burrowers[model] = nil
	tell.trailRevision += 1
	endTrail(tell)
	for _, connection in tell.connections do
		connection:Disconnect()
	end
end

local function addEnemy(instance: Instance)
	if not instance:IsA("Model") or burrowers[instance] ~= nil then
		return
	end
	if instance:GetAttribute("EnemyType") ~= CONFIG.ENEMY_TYPE then
		return
	end
	local model = instance
	local tell: BurrowerTell = {
		model = model,
		trailRevision = 0,
		trail = nil,
		connections = {},
	}
	burrowers[model] = tell
	table.insert(
		tell.connections,
		model:GetAttributeChangedSignal("EnemyState"):Connect(function()
			onBurrowerState(tell, false)
		end)
	)
	table.insert(
		tell.connections,
		model.AncestryChanged:Connect(function()
			if model.Parent == nil then
				removeBurrower(model)
			end
		end)
	)
	onBurrowerState(tell, true)
end

function BurrowerPresentationController.Start(): ()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(ROCKS.TAG):Connect(addRock)
	CollectionService:GetInstanceRemovedSignal(ROCKS.TAG):Connect(function(instance: Instance)
		if instance:IsA("Model") then
			removeRock(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(ROCKS.TAG) do
		addRock(instance)
	end
	CollectionService:GetInstanceAddedSignal(ENEMY_TAG):Connect(addEnemy)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(function(instance: Instance)
		if instance:IsA("Model") then
			removeBurrower(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(ENEMY_TAG) do
		addEnemy(instance)
	end
	-- The idle shakes, on a low-rate schedule (no RunService callback).
	task.spawn(function()
		while true do
			task.wait(SCHEDULE_STEP_SECONDS)
			local now = os.clock()
			for _, tell in rocks do
				if now >= tell.nextShakeAt then
					tell.nextShakeAt = now
						+ rng:NextNumber(PRESENTATION.SHAKE_MIN_GAP_SECONDS, PRESENTATION.SHAKE_MAX_GAP_SECONDS)
					local startedAt = tell.model:GetAttribute(ROCKS.WINDUP_ATTRIBUTE)
					if type(startedAt) ~= "number" then
						idleTell(tell)
					end
				end
			end
		end
	end)
end

return BurrowerPresentationController
