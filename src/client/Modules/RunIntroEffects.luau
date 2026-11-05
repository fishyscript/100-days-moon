--!strict

-- The intro's finished effects, played through VFXEmit. The Moon's Atmosphere washes out
-- anything far away, so the sky effects play on a stage scaled down around the sky shot's
-- camera: the same line of sight and apparent size, at a fraction of the distance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EffectPoolConfig = require(ReplicatedStorage.Shared.Config.EffectPoolConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)

local CONFIG = GameConfig.RUN_INTRO
local SKY = CONFIG.SKY_STAGE
local DUST = CONFIG.GROUND_DUST
local HIT_POSITION: Vector3 = CONFIG.SHUTTLE.KEYS[#CONFIG.SHUTTLE.KEYS].position
local TRAIL_OFFSET = CFrame.new(SKY.FIRE_TRAIL_OFFSET)
local IMPACT = SKY.IMPACT
local FIREBALL = SKY.FIREBALL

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
	impactTemplate: Instance?,
	impactStartsAt: number,
	impactDone: boolean,
	-- Timing-pass stand-in for the falling fireball.
	fireball: BasePart,
	fireballShown: boolean,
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

-- Generated in the repo (tools/vfx) and synced by Rojo into Shared.EffectTemplates.
local function findGeneratedTemplate(name: string): Instance?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = if shared then shared:FindFirstChild(EffectPoolConfig.TEMPLATES_FOLDER_NAME) else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	if template == nil then
		warn(`[RunIntroEffects] Missing generated effect {name}`)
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

local function stageFrame(effects: Effects, point: Vector3, scale: number?): CFrame
	return effects.landing * CFrame.new(ShotRules.GetSkyStagePoint(SHOT_CAMERA, point, scale or SKY.SCALE))
end

function Effects.New(landing: CFrame, parent: Instance): Effects
	local hitTemplate = findTemplate(SKY.HIT_EFFECT)
	local impact = if hitTemplate then hitTemplate:GetAttribute("ImpactTime") else nil
	local impactTemplate = findGeneratedTemplate(IMPACT.EFFECT)
	local groundImpact = if impactTemplate then impactTemplate:GetAttribute("ImpactTime") else nil
	local fireball = Instance.new("Part")
	fireball.Name = "Fireball"
	fireball.Shape = Enum.PartType.Ball
	fireball.Size = Vector3.one * FIREBALL.DIAMETER
	fireball.Color = FIREBALL.COLOR
	fireball.Material = Enum.Material.Neon
	fireball.Transparency = 1
	fireball.CastShadow = false
	fireball.Anchored = true
	fireball.CanCollide, fireball.CanQuery, fireball.CanTouch = false, false, false
	local fireLight = Instance.new("PointLight")
	fireLight.Range = FIREBALL.LIGHT_RANGE
	fireLight.Brightness = FIREBALL.LIGHT_BRIGHTNESS
	fireLight.Color = FIREBALL.COLOR
	fireLight.Enabled = false
	fireLight.Parent = fireball
	fireball.Parent = parent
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
		impactTemplate = impactTemplate,
		impactStartsAt = IMPACT.AT - (if type(groundImpact) == "number" then groundImpact else 0),
		impactDone = false,
		fireball = fireball,
		fireballShown = false,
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
	if effects.impactTemplate then
		table.insert(templates, effects.impactTemplate)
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

-- Where the ship hits the ground. The fall has all but ended by the cue, so the ship's position
-- is the impact point; the landing frame's rotation keeps the dust spreading across the view.
local function playImpact(effects: Effects, elapsed: number, ship: CFrame)
	effects.impactDone = true
	local template = effects.impactTemplate
	if template and elapsed <= effects.impactStartsAt + IMPACT.LATEST_START_SECONDS then
		local frame = stageFrame(effects, ship.Position, SKY.NEAR_SCALE)
		table.insert(effects.handles, VFXEmit.play(template, frame, { parent = effects.parent }))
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
		if elapsed >= IMPACT.AT then
			effects.trail, effects.trailPart = nil, nil
			trail:stop()
		else
			-- The trail's particles stay where they were emitted, so moving it draws the fall.
			part.CFrame = stageFrame(effects, (ship * TRAIL_OFFSET).Position)
		end
	end
	local falling = elapsed >= SKY.HIT_AT and elapsed < IMPACT.AT
	if falling ~= effects.fireballShown then
		effects.fireballShown = falling
		effects.fireball.Transparency = if falling then 0 else 1
		local light = effects.fireball:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = falling
		end
	end
	if falling then
		effects.fireball.CFrame = stageFrame(effects, ship.Position, SKY.NEAR_SCALE)
	end
	if not effects.impactDone and elapsed >= effects.impactStartsAt then
		playImpact(effects, elapsed, ship)
	end
end

function Effects.Stop(effects: Effects)
	effects.hitDone, effects.trailDone, effects.impactDone = true, true, true
	effects.nextDust = #DUST.AT + 1
	effects.trail, effects.trailPart = nil, nil
	for _, handle in effects.handles do
		handle:stop()
	end
	table.clear(effects.handles)
end

return table.freeze(Effects)
