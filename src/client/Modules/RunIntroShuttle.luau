--!strict

-- The intro's ship: a client-local clone of the installed template. Every pose comes from
-- RunIntroShotRules, so it needs no animation upload. The ramp and the left pod move apart
-- from the hull.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EffectPoolConfig = require(ReplicatedStorage.Shared.Config.EffectPoolConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)

local CONFIG = GameConfig.RUN_INTRO
local SHUTTLE = CONFIG.SHUTTLE
local RAMP = SHUTTLE.RAMP
local POD = SHUTTLE.POD
local BEACON = SHUTTLE.BEACON
local WASH = SHUTTLE.WASH_LIGHT
local THRUSTER = SHUTTLE.THRUSTER_LIGHT
local JETS = SHUTTLE.JETS
local HINGE_FRAME = CFrame.new(RAMP.HINGE)
local POD_FRAME = CFrame.new(POD.CENTER)
local POD_TUMBLE_RADIANS_PER_SECOND = math.rad(POD.TUMBLE_DEGREES_PER_SECOND)
local CABIN_OFF_AT: number = RAMP.CLOSES_AT + RAMP.CLOSE_SECONDS
local CHASE = SHUTTLE.CHASE
local APPROACH_AT: number = SHUTTLE.KEYS[1].at
local IMPACT_AT: number = CONFIG.SKY_STAGE.IMPACT.AT

export type Shuttle = {
	model: Model,
	parent: Instance,
	landed: boolean,
	parts: { BasePart },
	offsets: { CFrame },
	frames: { CFrame },
	rampFirst: number,
	podFirst: number,
	beacon: BasePart?,
	beaconColor: Color3,
	beaconMaterial: Enum.Material,
	beaconLight: PointLight?,
	beaconOn: boolean,
	cabinLights: { PointLight },
	cabinOn: boolean,
	thrusterLight: PointLight,
	thrusterOn: boolean,
	liftJets: { ParticleEmitter },
	mainJets: { ParticleEmitter },
	mainOn: boolean,
	chaseJets: { ParticleEmitter },
	chaseOn: boolean,
}

local Shuttle = {}

local function findTemplate(): Model?
	local current: Instance? = ReplicatedStorage:FindFirstChild("Shared")
	for _, name in CONFIG.TEMPLATE_PATH do
		current = if current then current:FindFirstChild(name) else nil
	end
	local template = if current then current:FindFirstChild(SHUTTLE.TEMPLATE_NAME) else nil
	return if template and template:IsA("Model") then template else nil
end

local function findJetTemplate(): Instance?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local assets = if shared then shared:FindFirstChild("Assets") else nil
	local folder = if assets then assets:FindFirstChild("VFX") else nil
	local template = if folder then folder:FindFirstChild(JETS.TEMPLATE) else nil
	local root = if template then template:FindFirstChild(SHUTTLE.ROOT_NAME) else nil
	if root == nil then
		warn("[RunIntroShuttle] The thruster template is missing; the ship flies without flames")
	end
	return root
end

local function copyJets(source: Instance?, target: Attachment, enabled: boolean, into: { ParticleEmitter })
	if source == nil then
		return
	end
	for _, item in source:GetChildren() do
		if item:IsA("ParticleEmitter") then
			local jet = item:Clone()
			jet.Enabled = enabled
			jet.Parent = target
			table.insert(into, jet)
		end
	end
end

local function findChaseTemplate(): Instance?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = if shared then shared:FindFirstChild(EffectPoolConfig.TEMPLATES_FOLDER_NAME) else nil
	local template = if folder then folder:FindFirstChild(JETS.CHASE_TEMPLATE) else nil
	local source = if template then template:FindFirstChild(JETS.CHASE_SOURCE) else nil
	if source == nil then
		warn("[RunIntroShuttle] The chase exhaust template is missing; the chase has no trails")
	end
	return source
end

-- The chase's exhaust streaks go on the main nozzles beside their flames, off at first.
local function addChaseJets(root: BasePart): { ParticleEmitter }
	local chase: { ParticleEmitter } = {}
	local source = findChaseTemplate()
	if source == nil then
		return chase
	end
	for _, item in root:GetChildren() do
		if item:IsA("Attachment") and string.sub(item.Name, 1, #JETS.MAIN_PREFIX) == JETS.MAIN_PREFIX then
			copyJets(source, item, false, chase)
		end
	end
	return chase
end

-- Only the lift jets are lit at the start: the ship is coming down.
local function addJets(root: BasePart): ({ ParticleEmitter }, { ParticleEmitter })
	local lift: { ParticleEmitter } = {}
	local main: { ParticleEmitter } = {}
	local template = findJetTemplate()
	if template == nil then
		return lift, main
	end
	local liftSource = template:FindFirstChild(JETS.LIFT_SOURCE)
	local mainSource = template:FindFirstChild(JETS.MAIN_SOURCE)
	for _, item in root:GetChildren() do
		if item:IsA("Attachment") then
			if string.sub(item.Name, 1, #JETS.LIFT_PREFIX) == JETS.LIFT_PREFIX then
				copyJets(liftSource, item, true, lift)
			elseif string.sub(item.Name, 1, #JETS.MAIN_PREFIX) == JETS.MAIN_PREFIX then
				copyJets(mainSource, item, false, main)
			end
		end
	end
	return lift, main
end

local function setJets(jets: { ParticleEmitter }, enabled: boolean)
	for _, jet in jets do
		jet.Enabled = enabled
	end
end

local function addLight(
	parent: Instance,
	range: number,
	brightness: number,
	color: Color3,
	enabled: boolean
): PointLight
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Enabled = enabled
	light.Parent = parent
	return light
end

function Shuttle.Build(parent: Instance): Shuttle?
	local template = findTemplate()
	if template == nil then
		warn("[RunIntroShuttle] The shuttle template is missing; the intro plays without it")
		return nil
	end
	local model = template:Clone()
	local root = model:FindFirstChild(SHUTTLE.ROOT_NAME)
	if root == nil or not root:IsA("BasePart") then
		warn("[RunIntroShuttle] The shuttle template has no root; the intro plays without it")
		model:Destroy()
		return nil
	end

	local hull: { BasePart } = {}
	local ramp: { BasePart } = {}
	local pod: { BasePart } = {}
	local beacon: BasePart? = nil
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") then
			local group = item:GetAttribute(SHUTTLE.PART_ATTRIBUTE)
			if group == RAMP.PART then
				table.insert(ramp, item)
			elseif group == POD.PART then
				table.insert(pod, item)
			else
				table.insert(hull, item)
				if group == BEACON.PART then
					beacon = item
				end
			end
		end
	end

	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local function addGroup(group: { BasePart }, pivot: CFrame): number
		local first = #parts + 1
		for _, part in group do
			table.insert(parts, part)
			table.insert(offsets, pivot:ToObjectSpace(part.CFrame))
		end
		return first
	end
	addGroup(hull, root.CFrame)
	local rampFirst = addGroup(ramp, root.CFrame * HINGE_FRAME)
	local podFirst = addGroup(pod, root.CFrame * POD_FRAME)

	local wash = Instance.new("Attachment")
	wash.Name = "WashLight"
	wash.Position = WASH.OFFSET
	wash.Parent = root
	addLight(wash, WASH.RANGE_STUDS, WASH.BRIGHTNESS, WASH.COLOR, true)
	local thruster = Instance.new("Attachment")
	thruster.Name = "ThrusterLight"
	thruster.Position = THRUSTER.OFFSET
	thruster.Parent = root
	local cabinLights: { PointLight } = {}
	for _, cabin in SHUTTLE.CABIN_LIGHTS do
		local attachment = root:FindFirstChild(cabin.ATTACHMENT)
		if attachment then
			table.insert(cabinLights, addLight(attachment, cabin.RANGE_STUDS, cabin.BRIGHTNESS, cabin.COLOR, false))
		end
	end
	local beaconAttachment = root:FindFirstChild(BEACON.ATTACHMENT)
	local liftJets, mainJets = addJets(root)

	model.Parent = parent
	return {
		model = model,
		parent = parent,
		landed = false,
		parts = parts,
		offsets = offsets,
		frames = table.create(#parts, CFrame.identity),
		rampFirst = rampFirst,
		podFirst = podFirst,
		beacon = beacon,
		beaconColor = if beacon then beacon.Color else BEACON.COLOR,
		beaconMaterial = if beacon then beacon.Material else Enum.Material.Neon,
		beaconLight = if beaconAttachment
			then addLight(beaconAttachment, BEACON.RANGE_STUDS, BEACON.BRIGHTNESS, BEACON.COLOR, true)
			else nil,
		beaconOn = true,
		cabinLights = cabinLights,
		cabinOn = false,
		thrusterLight = addLight(thruster, THRUSTER.RANGE_STUDS, THRUSTER.BRIGHTNESS, THRUSTER.COLOR, true),
		thrusterOn = true,
		liftJets = liftJets,
		mainJets = mainJets,
		mainOn = false,
		chaseJets = addChaseJets(root),
		chaseOn = false,
	}
end

local function updateLights(shuttle: Shuttle, elapsed: number)
	local cabinOn = elapsed >= RAMP.OPENS_AT and elapsed < CABIN_OFF_AT
	if cabinOn ~= shuttle.cabinOn then
		shuttle.cabinOn = cabinOn
		for _, light in shuttle.cabinLights do
			light.Enabled = cabinOn
		end
	end
	local inChase = elapsed <= CHASE.ENDS_AT
	local climbing = elapsed >= THRUSTER.LIFTS_AT and elapsed < POD.BREAKS_AT
	local thrusterOn = (elapsed >= APPROACH_AT and elapsed < THRUSTER.LANDS_AT) or climbing
	if thrusterOn ~= shuttle.thrusterOn then
		shuttle.thrusterOn = thrusterOn
		shuttle.thrusterLight.Enabled = thrusterOn
		setJets(shuttle.liftJets, thrusterOn)
	end
	local mainOn = inChase or climbing
	if mainOn ~= shuttle.mainOn then
		shuttle.mainOn = mainOn
		setJets(shuttle.mainJets, mainOn)
	end
	local chaseOn = elapsed >= CHASE.STARTS_AT and inChase
	if chaseOn ~= shuttle.chaseOn then
		shuttle.chaseOn = chaseOn
		setJets(shuttle.chaseJets, chaseOn)
	end
	local beaconOn = elapsed < POD.BREAKS_AT and elapsed % BEACON.PERIOD_SECONDS < BEACON.ON_SECONDS
	if beaconOn ~= shuttle.beaconOn then
		shuttle.beaconOn = beaconOn
		local beacon = shuttle.beacon
		if beacon then
			beacon.Color = if beaconOn then shuttle.beaconColor else BEACON.OFF_COLOR
			beacon.Material = if beaconOn then shuttle.beaconMaterial else Enum.Material.SmoothPlastic
		end
		local light = shuttle.beaconLight
		if light then
			light.Enabled = beaconOn
		end
	end
end

-- Runs every frame of the cutscene, so it reuses the frames table.
function Shuttle.Update(shuttle: Shuttle, hull: CFrame, elapsed: number)
	-- Gone once it hits the ground; the impact effect takes its place.
	local landed = elapsed >= IMPACT_AT
	if landed ~= shuttle.landed then
		shuttle.landed = landed
		shuttle.model.Parent = if landed then nil else shuttle.parent
	end
	if landed then
		return
	end
	local frames, offsets = shuttle.frames, shuttle.offsets
	for index = 1, shuttle.rampFirst - 1 do
		frames[index] = hull * offsets[index]
	end
	local ramp = hull * HINGE_FRAME * CFrame.Angles(ShotRules.GetRampRadians(elapsed), 0, 0)
	for index = shuttle.rampFirst, shuttle.podFirst - 1 do
		frames[index] = ramp * offsets[index]
	end
	local pod = hull * POD_FRAME
	local sinceHit = elapsed - POD.BREAKS_AT
	if sinceHit > 0 then
		pod = pod
			* CFrame.new(POD.DROP_STUDS_PER_SECOND * sinceHit)
			* CFrame.Angles(POD_TUMBLE_RADIANS_PER_SECOND * sinceHit, 0, 0)
	end
	for index = shuttle.podFirst, #frames do
		frames[index] = pod * offsets[index]
	end
	Workspace:BulkMoveTo(shuttle.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	updateLights(shuttle, elapsed)
end

-- The model leaves the scene folder at impact, so the folder can't destroy it.
function Shuttle.Destroy(shuttle: Shuttle)
	shuttle.model:Destroy()
end

return table.freeze(Shuttle)
