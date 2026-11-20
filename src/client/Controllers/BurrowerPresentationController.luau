--!strict

-- The Burrower's tells (docs/specs/exploration-phase-2.md, "The tell"): a rock hiding one gives a small
-- shake every few seconds with a wisp of dust and a quiet scrape heard only up close; the first hit
-- shakes it hard until it bursts out; underground a dust trail runs along the surface; the ground
-- bulges before it erupts. Replicated state only (the rock's BurrowerRock tag and BurrowerWindupAt
-- attribute, the Burrower's EnemyState), no remote. Dust is code-built particles until the VFX are
-- made; the sounds are blank cue slots until takes are picked.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)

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
	dust: Attachment?,
	emitter: ParticleEmitter?,
	connections: { RBXScriptConnection },
}

type BurrowerTell = {
	model: Model,
	trailRevision: number,
	dust: Attachment?,
	emitter: ParticleEmitter?,
	connections: { RBXScriptConnection },
}

local BurrowerPresentationController = {
	Priority = 74,
}

local started = false
local rocks: { [Model]: RockTell } = {}
local burrowers: { [Model]: BurrowerTell } = {}
local rng = Random.new()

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

-- A dust emitter on an attachment in Terrain, emitted in bursts (never left enabled).
local function createDust(position: Vector3): (Attachment, ParticleEmitter)
	local attachment = Instance.new("Attachment")
	attachment.Name = "BurrowerDust"
	attachment.WorldPosition = position
	attachment.Parent = Workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = PRESENTATION.DUST_TEXTURE
	emitter.Color = ColorSequence.new(PRESENTATION.DUST_COLOR)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1.8),
	})
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = Vector3.new(0, -2, 0)
	emitter.Drag = 2
	emitter.LightEmission = 0
	emitter.Enabled = false
	emitter.Parent = attachment
	return attachment, emitter
end

local function rockBase(model: Model): Vector3
	local center, size = model:GetBoundingBox()
	return center.Position - Vector3.new(0, size.Y / 2 - 0.3, 0)
end

local function emitAtRock(tell: RockTell, count: number)
	local dust, emitter = tell.dust, tell.emitter
	if dust == nil or emitter == nil then
		local newDust, newEmitter = createDust(rockBase(tell.model))
		tell.dust, tell.emitter = newDust, newEmitter
		dust, emitter = newDust, newEmitter
	else
		dust.WorldPosition = rockBase(tell.model)
	end
	(emitter :: ParticleEmitter):Emit(count)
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
	emitAtRock(tell, PRESENTATION.TELL_DUST_COUNT)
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
	emitAtRock(tell, PRESENTATION.BULGE_DUST_COUNT)
	playCue(PRESENTATION.RUMBLE_CUE, rockBase(tell.model), nil)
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
	local dust = tell.dust
	if dust ~= nil then
		-- Let the last puff fade before it goes.
		task.delay(1, function()
			dust:Destroy()
		end)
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
		dust = nil,
		emitter = nil,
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

local function emitAtBurrower(tell: BurrowerTell, count: number)
	local position = groundBelow(tell.model)
	if position == nil then
		return
	end
	local dust, emitter = tell.dust, tell.emitter
	if dust == nil or emitter == nil then
		local newDust, newEmitter = createDust(position)
		tell.dust, tell.emitter = newDust, newEmitter
		dust, emitter = newDust, newEmitter
	else
		dust.WorldPosition = position
	end
	(emitter :: ParticleEmitter):Emit(count)
end

-- A dust trail along the surface while it travels underground, until the state changes.
local function startTrail(tell: BurrowerTell)
	local revision = tell.trailRevision
	task.spawn(function()
		while tell.trailRevision == revision and tell.model.Parent ~= nil do
			emitAtBurrower(tell, PRESENTATION.TRAIL_DUST_COUNT)
			task.wait(PRESENTATION.TRAIL_STEP_SECONDS)
		end
	end)
end

-- `initial` is the first look at a Burrower that spawned or streamed in mid-state: a running trail
-- starts, but no one-shot sound or burst plays out of step.
local function onBurrowerState(tell: BurrowerTell, initial: boolean)
	local state = tell.model:GetAttribute("EnemyState")
	tell.trailRevision += 1
	if state == STATES.BURROWING then
		startTrail(tell)
	end
	if initial then
		return
	end
	if state == STATES.BURROWING or state == STATES.RETREATING then
		local position = groundBelow(tell.model)
		if position then
			playCue(PRESENTATION.DIG_CUE, position, nil)
		end
	end
	if state == STATES.SURFACING then
		emitAtBurrower(tell, PRESENTATION.BULGE_DUST_COUNT)
		local position = groundBelow(tell.model)
		if position then
			playCue(PRESENTATION.RUMBLE_CUE, position, nil)
		end
	elseif state == STATES.ERUPTING then
		emitAtBurrower(tell, PRESENTATION.ERUPT_DUST_COUNT)
		local position = groundBelow(tell.model)
		if position then
			playCue(PRESENTATION.ERUPT_CUE, position, nil)
		end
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
	for _, connection in tell.connections do
		connection:Disconnect()
	end
	local dust = tell.dust
	if dust ~= nil then
		task.delay(1, function()
			dust:Destroy()
		end)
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
		dust = nil,
		emitter = nil,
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
