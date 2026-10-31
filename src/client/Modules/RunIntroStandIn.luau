--!strict

-- Timing-pass stand-in for the shuttle, crew and hit. Goes away with RUN_INTRO.USE_STAND_IN
-- once the real model and effects are in. Every pose comes from RunIntroShotRules, so the
-- real scene moves exactly the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)

local CONFIG = GameConfig.RUN_INTRO
local SHUTTLE = CONFIG.SHUTTLE
local CREW = CONFIG.CREW
local STAND_IN = CONFIG.STAND_IN
local RAMP = SHUTTLE.RAMP
local LIGHT = STAND_IN.LIGHT
local CAMP_LIGHTS = STAND_IN.CAMP_LIGHTS
local STREAK = STAND_IN.STREAK
local FLASH = STAND_IN.FLASH
local HIT_POSITION: Vector3 = SHUTTLE.KEYS[#SHUTTLE.KEYS].position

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
	parts: { BasePart },
	frames: { CFrame },
	offsets: { CFrame },
	ramp: BasePart,
	rampIndex: number,
	pod: BasePart,
	podIndex: number,
	streak: BasePart,
	flash: BasePart,
	fire: BasePart,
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

local function makeGlow(folder: Folder, name: string, size: Vector3, color: Color3, shape: Enum.PartType): Part
	local part = makePart(folder, name, size, color, shape)
	part.Material = Enum.Material.Neon
	part.CastShadow = false
	part.Transparency = 1
	return part
end

function StandIn.Build(landing: CFrame, campDistance: number): Scene
	local folder = Instance.new("Folder")
	folder.Name = CONFIG.SCENE_FOLDER_NAME

	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local function addRigid(part: BasePart, center: Vector3): number
		table.insert(parts, part)
		table.insert(offsets, CFrame.new(center))
		return #parts
	end

	addRigid(makePart(folder, "Hull", STAND_IN.HULL_SIZE, STAND_IN.HULL_COLOR), STAND_IN.HULL_CENTER)
	local shipLightAnchor = makePart(folder, "ShipLightAnchor", Vector3.one, STAND_IN.SUIT_COLOR)
	shipLightAnchor.Transparency = 1
	addRigid(shipLightAnchor, STAND_IN.SHIP_LIGHT.OFFSET)
	local shipLight = Instance.new("PointLight")
	shipLight.Range = STAND_IN.SHIP_LIGHT.RANGE_STUDS
	shipLight.Brightness = STAND_IN.SHIP_LIGHT.BRIGHTNESS
	shipLight.Color = STAND_IN.SHIP_LIGHT.COLOR
	shipLight.Parent = shipLightAnchor
	local podIndex = 0
	local pod: BasePart? = nil
	for index, center in STAND_IN.POD_CENTERS do
		local part = makePart(folder, `EnginePod_{index}`, STAND_IN.POD_SIZE, STAND_IN.POD_COLOR)
		local added = addRigid(part, center)
		if index == 1 then
			pod, podIndex = part, added
		end
	end
	for index, center in STAND_IN.LEG_CENTERS do
		addRigid(makePart(folder, `Leg_{index}`, STAND_IN.LEG_SIZE, STAND_IN.POD_COLOR), center)
	end
	local ramp = makePart(
		folder,
		"Ramp",
		Vector3.new(STAND_IN.RAMP_WIDTH_STUDS, STAND_IN.RAMP_THICKNESS_STUDS, RAMP.LENGTH_STUDS),
		STAND_IN.RAMP_COLOR
	)
	local rampIndex = addRigid(ramp, Vector3.zero)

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

	local streak = makeGlow(
		folder,
		"Streak",
		Vector3.new(STREAK.WIDTH_STUDS, STREAK.WIDTH_STUDS, STREAK.LENGTH_STUDS),
		STREAK.COLOR,
		Enum.PartType.Block
	)
	local flash = makeGlow(folder, "Flash", Vector3.one * FLASH.START_DIAMETER, FLASH.COLOR, Enum.PartType.Ball)
	local fire = makeGlow(folder, "Fire", Vector3.one * STAND_IN.FIRE.DIAMETER, STAND_IN.FIRE.COLOR, Enum.PartType.Ball)

	folder.Parent = Workspace
	return {
		folder = folder,
		landing = landing,
		parts = parts,
		frames = table.create(#parts, CFrame.identity),
		offsets = offsets,
		ramp = ramp,
		rampIndex = rampIndex,
		pod = pod :: BasePart,
		podIndex = podIndex,
		streak = streak,
		flash = flash,
		fire = fire,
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

local function setTransparency(part: BasePart, transparency: number)
	if part.Transparency ~= transparency then
		part.Transparency = transparency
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

local function updateEffects(scene: Scene, elapsed: number, hull: CFrame)
	local hitPoint = scene.landing * HIT_POSITION
	if elapsed >= STREAK.STARTS_AT and elapsed < STREAK.HIT_AT then
		local from = scene.landing * STREAK.FROM
		local alpha = (elapsed - STREAK.STARTS_AT) / (STREAK.HIT_AT - STREAK.STARTS_AT)
		scene.streak.CFrame = CFrame.lookAt(from + (hitPoint - from) * alpha, hitPoint, Vector3.yAxis)
		setTransparency(scene.streak, 0)
	else
		setTransparency(scene.streak, 1)
	end

	local sinceHit = elapsed - STREAK.HIT_AT
	if sinceHit >= 0 and sinceHit < FLASH.SECONDS then
		local alpha = sinceHit / FLASH.SECONDS
		scene.flash.Size = Vector3.one * (FLASH.START_DIAMETER + (FLASH.END_DIAMETER - FLASH.START_DIAMETER) * alpha)
		scene.flash.CFrame = CFrame.new(hitPoint)
		setTransparency(scene.flash, alpha)
	else
		setTransparency(scene.flash, 1)
	end

	if sinceHit >= 0 then
		scene.fire.CFrame = hull * CFrame.new(STAND_IN.HULL_CENTER)
		setTransparency(scene.fire, 0)
	end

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
	local hull = scene.landing * ShotRules.GetShuttleFrame(elapsed, fallDirection)
	for index, offset in scene.offsets do
		scene.frames[index] = hull * offset
	end
	scene.frames[scene.rampIndex] = hull
		* CFrame.new(RAMP.HINGE)
		* CFrame.Angles(ShotRules.GetRampRadians(elapsed), 0, 0)
		* CFrame.new(0, 0, RAMP.LENGTH_STUDS * 0.5)
	local sinceHit = elapsed - STREAK.HIT_AT
	if sinceHit > 0 then
		scene.frames[scene.podIndex] = scene.frames[scene.podIndex]
			* CFrame.new(STAND_IN.POD_DROP_STUDS_PER_SECOND * sinceHit)
			* CFrame.Angles(math.rad(STAND_IN.POD_TUMBLE_DEGREES_PER_SECOND * sinceHit), 0, 0)
	end
	Workspace:BulkMoveTo(scene.parts, scene.frames, Enum.BulkMoveMode.FireCFrameChanged)
	updateCrew(scene, elapsed, crewCount)
	updateEffects(scene, elapsed, hull)
end

function StandIn.Destroy(scene: Scene)
	scene.folder:Destroy()
end

return table.freeze(StandIn)
