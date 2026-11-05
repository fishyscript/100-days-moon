--!strict

-- Timing-pass stand-in for the crew and camp lights, around the real shuttle and effects. Goes
-- away with RUN_INTRO.USE_STAND_IN once the crew is in. Every pose comes from
-- RunIntroShotRules, so the real scene moves exactly the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local Effects = require(script.Parent.RunIntroEffects)
local Shuttle = require(script.Parent.RunIntroShuttle)

local CONFIG = GameConfig.RUN_INTRO
local CREW = CONFIG.CREW
local STAND_IN = CONFIG.STAND_IN
local LIGHT = STAND_IN.LIGHT
local CAMP_LIGHTS = STAND_IN.CAMP_LIGHTS

type CrewActor = {
	body: BasePart,
	helmet: BasePart,
	groundDelta: number,
	walkGroundDelta: number,
	shown: boolean,
}
type CampLight = { part: BasePart, light: PointLight }

export type Scene = {
	folder: Folder,
	landing: CFrame,
	shuttle: Shuttle.Shuttle?,
	effects: Effects.Effects,
	light: PointLight,
	lightAnchor: BasePart,
	campLights: { CampLight },
	campLit: boolean,
	crew: { CrewActor },
	grounded: boolean,
}

local StandIn = {}

local function makePart(folder: Folder, name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = folder
	return part
end

function StandIn.Build(landing: CFrame, campDistance: number): Scene
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.SCENE_FOLDER_NAME

	local shuttle = Shuttle.Build(folder)

	local crew: { CrewActor } = {}
	for index = 1, CONFIG.MAX_CREW do
		local body = makePart(folder, `CrewBody_{index}`, STAND_IN.BODY_SIZE, STAND_IN.SUIT_COLOR)
		local helmet = makePart(
			folder,
			`CrewHelmet_{index}`,
			Vector3.one * STAND_IN.HELMET_DIAMETER,
			STAND_IN.HELMET_COLOR,
			Enum.PartType.Ball
		)
		body.Transparency, helmet.Transparency = 1, 1
		crew[index] = { body = body, helmet = helmet, groundDelta = 0, walkGroundDelta = 0, shown = false }
	end

	local anchor = makePart(folder, "LightAnchor", Vector3.one, STAND_IN.SUIT_COLOR)
	anchor.Transparency = 1
	anchor.CFrame = landing * CFrame.new(LIGHT.OFFSET)
	local light = Instance.new("PointLight")
	light.Range = LIGHT.RANGE_STUDS
	light.Brightness = LIGHT.BRIGHTNESS
	light.Color = LIGHT.COLOR
	light.Enabled = false
	light.Parent = anchor

	local campLights: { CampLight } = {}
	for index, offset in CAMP_LIGHTS.OFFSETS do
		local part: BasePart =
			makePart(folder, `CampLight_{index}`, Vector3.one * CAMP_LIGHTS.SIZE_STUDS, CAMP_LIGHTS.COLOR)
		part.Material = Enum.Material.Neon
		part.CastShadow = false
		part.CFrame = landing * CFrame.new(offset + Vector3.new(0, 0, campDistance))
		local campLight = Instance.new("PointLight")
		campLight.Range = CAMP_LIGHTS.RANGE_STUDS
		campLight.Brightness = CAMP_LIGHTS.BRIGHTNESS
		campLight.Color = CAMP_LIGHTS.COLOR
		campLight.Parent = part
		table.insert(campLights, { part = part, light = campLight })
	end

	folder.Parent = Workspace
	return {
		folder = folder,
		landing = landing,
		shuttle = shuttle,
		effects = Effects.New(landing, folder),
		light = light,
		lightAnchor = anchor,
		campLights = campLights,
		campLit = true,
		crew = crew,
		grounded = false,
	}
end

-- Terrain may stream in after Build, so this waits until the crew step out.
local function groundCrew(scene: Scene)
	scene.grounded = true
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local function groundDeltaAt(point: Vector3): number
		local origin = scene.landing * (point + Vector3.yAxis * STAND_IN.GROUND_RAY_HEIGHT_STUDS)
		local result = Workspace:Raycast(origin, -Vector3.yAxis * STAND_IN.GROUND_RAY_DEPTH_STUDS, params)
		return if result then result.Position.Y - scene.landing.Position.Y else 0
	end
	local walkOut = Vector3.new(0, 0, ShotRules.GetWalkOutStuds())
	for index, actor in scene.crew do
		actor.groundDelta = groundDeltaAt(CREW.STAND_POINTS[index])
		actor.walkGroundDelta = groundDeltaAt(CREW.STAND_POINTS[index] + walkOut)
	end
end

local function updateCrew(scene: Scene, elapsed: number, crewCount: number)
	if not scene.grounded and elapsed >= CREW.FIRST_STEP_AT then
		groundCrew(scene)
	end
	local walkOutAlpha = ShotRules.GetWalkOutAlpha(elapsed)
	for index, actor in scene.crew do
		local frame, fraction, left = ShotRules.GetCrewFrame(index, elapsed)
		local shown = left and index <= crewCount
		if shown ~= actor.shown then
			actor.shown = shown
			local transparency = if shown then 0 else 1
			actor.body.Transparency, actor.helmet.Transparency = transparency, transparency
		end
		if shown then
			local ground = actor.groundDelta + (actor.walkGroundDelta - actor.groundDelta) * walkOutAlpha
			local world = scene.landing * frame + Vector3.yAxis * (ground * fraction)
			actor.body.CFrame = world * CFrame.new(0, STAND_IN.BODY_CENTER_Y, 0)
			actor.helmet.CFrame = world * CFrame.new(0, STAND_IN.HELMET_CENTER_Y, 0)
		end
	end
end

local function updateEffects(scene: Scene, elapsed: number, ship: CFrame)
	Effects.Update(scene.effects, elapsed, ship)

	local crewOut = elapsed >= CREW.FIRST_STEP_AT
	if scene.light.Enabled ~= crewOut then
		scene.light.Enabled = crewOut
	end
	if elapsed >= CREW.WALK_OUT_AT then
		local walked = ShotRules.GetWalkOutAlpha(elapsed) * ShotRules.GetWalkOutStuds()
		scene.lightAnchor.CFrame = scene.landing * CFrame.new(LIGHT.OFFSET + Vector3.new(0, 0, walked))
	end

	local lit = elapsed < CAMP_LIGHTS.OUT_AT
	if elapsed >= CAMP_LIGHTS.FLICKER_STARTS_AT and lit then
		lit = math.floor((elapsed - CAMP_LIGHTS.FLICKER_STARTS_AT) / CAMP_LIGHTS.FLICKER_INTERVAL_SECONDS) % 3 ~= 1
	end
	if lit ~= scene.campLit then
		scene.campLit = lit
		for _, campLight in scene.campLights do
			campLight.part.Transparency = if lit then 0 else 1
			campLight.light.Enabled = lit
		end
	end
end

function StandIn.Update(scene: Scene, elapsed: number, crewCount: number, fallDirection: Vector3)
	local ship = ShotRules.GetShuttleFrame(elapsed, fallDirection)
	local shuttle = scene.shuttle
	if shuttle then
		Shuttle.Update(shuttle, scene.landing * ship, elapsed)
	end
	updateCrew(scene, elapsed, crewCount)
	updateEffects(scene, elapsed, ship)
end

function StandIn.GetPreloadAssets(scene: Scene): { Instance }
	local assets = Effects.GetTemplates(scene.effects)
	table.insert(assets, scene.folder)
	return assets
end

function StandIn.Destroy(scene: Scene)
	Effects.Stop(scene.effects)
	scene.folder:Destroy()
end

return table.freeze(StandIn)
