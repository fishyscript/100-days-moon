--!strict

-- The intro's finished effects, played through VFXEmit. The Moon's Atmosphere washes out
-- anything far away, so the sky effects play on a stage scaled down around the sky shot's
-- camera: the same line of sight and apparent size, at a fraction of the distance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)

local CONFIG = GameConfig.RUN_INTRO
local SKY = CONFIG.SKY_STAGE
local DUST = CONFIG.GROUND_DUST
local HIT_POSITION: Vector3 = CONFIG.SHUTTLE.KEYS[#CONFIG.SHUTTLE.KEYS].position
local TRAIL_OFFSET = CFrame.new(SKY.FIRE_TRAIL_OFFSET)

export type Effects = {
	landing: CFrame,
	parent: Instance,
	hitTemplate: Instance?,
	hitStartsAt: number,
	hitDone: boolean,
	trailTemplate: Instance?,
	trailDone: boolean,
	trail: VFXEmit.Handle?,
	trailPart: BasePart?,
	dustTemplate: Instance?,
	nextDust: number,
	handles: { VFXEmit.Handle },
}

local Effects = {}

local function findTemplate(name: string): Instance?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local assets = if shared then shared:FindFirstChild("Assets") else nil
	local folder = if assets then assets:FindFirstChild("VFX") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	if template == nil then
		warn(`[RunIntroEffects] Missing VFX template {name}`)
	end
	return template
end

local function findShotCamera(): Vector3
	for _, shot in CONFIG.SHOTS do
		if shot.id == SKY.SHOT_ID then
			return shot.fromPosition
		end
	end
	error(`[RunIntroEffects] No shot named {SKY.SHOT_ID}`)
end

local SHOT_CAMERA = findShotCamera()

local function stageFrame(effects: Effects, point: Vector3): CFrame
	return effects.landing * CFrame.new(ShotRules.GetSkyStagePoint(SHOT_CAMERA, point, SKY.SCALE))
end

function Effects.New(landing: CFrame, parent: Instance): Effects
	local hitTemplate = findTemplate(SKY.HIT_EFFECT)
	local impact = if hitTemplate then hitTemplate:GetAttribute("ImpactTime") else nil
	return {
		landing = landing,
		parent = parent,
		hitTemplate = hitTemplate,
		hitStartsAt = SKY.HIT_AT - (if type(impact) == "number" then impact else 0),
		hitDone = false,
		trailTemplate = findTemplate(SKY.FIRE_TRAIL_EFFECT),
		trailDone = false,
		trail = nil,
		trailPart = nil,
		dustTemplate = findTemplate(DUST.EFFECT),
		nextDust = 1,
		handles = {},
	}
end

-- The templates are cloned at their cues, so their textures need loading up front.
function Effects.GetTemplates(effects: Effects): { Instance }
	local templates: { Instance } = {}
	if effects.hitTemplate then
		table.insert(templates, effects.hitTemplate)
	end
	if effects.trailTemplate then
		table.insert(templates, effects.trailTemplate)
	end
	if effects.dustTemplate then
		table.insert(templates, effects.dustTemplate)
	end
	return templates
end

local function playHit(effects: Effects, elapsed: number)
	effects.hitDone = true
	local template = effects.hitTemplate
	-- A client that arrives after the cue skips it, so the hit never plays over a later shot.
	if template and elapsed <= effects.hitStartsAt + SKY.LATEST_START_SECONDS then
		table.insert(
			effects.handles,
			VFXEmit.play(template, stageFrame(effects, HIT_POSITION), { parent = effects.parent })
		)
	end
end

local function playTrail(effects: Effects, elapsed: number, ship: CFrame)
	effects.trailDone = true
	local template = effects.trailTemplate
	-- The fall is still on screen for a late client, so the trail can start well after its cue.
	if template and elapsed <= SKY.FIRE_TRAIL_LATEST_AT then
		local frame = stageFrame(effects, (ship * TRAIL_OFFSET).Position)
		local handle = VFXEmit.play(template, frame, { parent = effects.parent })
		table.insert(effects.handles, handle)
		effects.trail = handle
		local root = handle.root
		effects.trailPart = if root:IsA("Model") then root.PrimaryPart else nil
	end
end

local function playDust(effects: Effects, elapsed: number, cue: number)
	effects.nextDust += 1
	local template = effects.dustTemplate
	if template and elapsed <= cue + DUST.LATEST_START_SECONDS then
		table.insert(effects.handles, VFXEmit.play(template, effects.landing, { parent = effects.parent }))
	end
end

-- Runs every frame of the cutscene. `ship` is the shuttle's frame in the landing frame.
function Effects.Update(effects: Effects, elapsed: number, ship: CFrame)
	local dustCue = DUST.AT[effects.nextDust]
	if dustCue and elapsed >= dustCue then
		playDust(effects, elapsed, dustCue)
	end
	if not effects.hitDone and elapsed >= effects.hitStartsAt then
		playHit(effects, elapsed)
	end
	if not effects.trailDone and elapsed >= SKY.FIRE_TRAIL_AT then
		playTrail(effects, elapsed, ship)
	end
	local trail, part = effects.trail, effects.trailPart
	if trail and part and not trail.finished then
		-- The trail's particles stay where they were emitted, so moving it draws the fall.
		part.CFrame = stageFrame(effects, (ship * TRAIL_OFFSET).Position)
	end
end

function Effects.Stop(effects: Effects)
	effects.hitDone, effects.trailDone = true, true
	effects.nextDust = #DUST.AT + 1
	effects.trail, effects.trailPart = nil, nil
	for _, handle in effects.handles do
		handle:stop()
	end
	table.clear(effects.handles)
end

return table.freeze(Effects)
