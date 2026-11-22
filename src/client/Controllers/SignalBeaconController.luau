--!strict

-- Signal Beacon presentation (docs/specs/exploration-content.md, "Signal Beacon";
-- docs/systems/SignalBeaconSystem.md). Cosmetic only, from replicated state: SignalBeaconSystem
-- owns the masts, the hold, damage, rewards and pods. No remotes.
--
-- Under Workspace.Runtime.SignalBeacons:
--  * each mast Model (atomic streaming) carries its state, progress, health and cooldown end.
--    The charge segments light by progress (on attribute change only), the dish turns and the hold
--    ring and health bar show while it charges, the bar counts the cooldown back up, and the
--    switch-on, hit, loss and success cues and effects play on state and health changes;
--  * each Mark_ Folder is a revealed site: a SiteBeam stays up over it until the server removes it;
--  * each Air_ Folder is a finished beacon's air zone: a column rising from the mast's tip and a
--    faint ring at the air's edge, kept until the run resets (docs/specs/beacon-oxygen-zone.md);
--  * each Pod_ Folder is an incoming supply pod: its landing effect and sound.
-- Server notices arrive as player attributes on their own notice key.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local SignalBeaconRules = require(ReplicatedStorage.Shared.Modules.SignalBeaconRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local WorldHealthBar = require(script.Parent.Parent.UI.WorldHealthBar)

type Charge = { part: BasePart, index: number, color: Color3, material: Enum.Material }
type DishPart = { part: BasePart, closed: CFrame }

type MastView = {
	model: Model,
	root: BasePart?,
	charges: { Charge },
	topLight: BasePart?,
	topColor: Color3,
	topMaterial: Enum.Material,
	light: Light?,
	dish: { DishPart },
	pivot: CFrame,
	inversePivot: CFrame,
	healthAnchor: Attachment?,
	beamOrigin: Attachment?,
	state: string,
	health: number?,
	lit: number,
	ring: BasePart?,
	loop: Sound?,
	dishAngle: NumberValue?,
	dishTween: Tween?,
	bar: WorldHealthBar.Bar?,
	countdown: thread?,
	lastHitAt: number,
	connections: { RBXScriptConnection },
}

-- A finished beacon's air zone: its column (once shown) and ring.
type AirView = {
	column: Instance?,
	ring: BasePart?,
	pending: thread?,
	removed: boolean,
}

local CONFIG = GameConfig.BEACON
local STATE = CONFIG.STATE
local MODEL = CONFIG.MODEL
local HOLD = CONFIG.HOLD
local POD = CONFIG.POD
local NOTICE = CONFIG.NOTICE
local PRESENTATION = CONFIG.PRESENTATION
local CUES = PRESENTATION.CUES
local VFX = PRESENTATION.VFX
local AIR_COLUMN = PRESENTATION.AIR_COLUMN
local METEOR_RING_TEXTURE = GameConfig.METEOR.PRESENTATION.RING_TEXTURE

local SignalBeaconController = { Priority = 62 }

local started = false
local localPlayer = Players.LocalPlayer
local views: { [Model]: MastView } = {}
local beams: { [Instance]: Instance } = {}
local airs: { [Instance]: AirView } = {}
local clientFolder: Folder? = nil
local templates: { [string]: Instance | false } = {}
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string): ()
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[SignalBeaconController] {message}`)
end

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector(value: any): boolean
	return typeof(value) == "Vector3" and isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

local function getClientFolder(): Folder
	local existing = clientFolder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = PRESENTATION.CLIENT_FOLDER_NAME
	folder.Parent = Workspace
	clientFolder = folder
	return folder
end

-- A VFX template, looked up once; a missing one warns once and the caller uses its fallback.
local function getTemplate(name: string): Instance?
	local cached = templates[name]
	if cached == false then
		return nil
	elseif cached ~= nil then
		return cached :: Instance
	end
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local vfx = if assets then assets:FindFirstChild("VFX") else nil
	local template = if vfx then vfx:FindFirstChild(name) else nil
	if template == nil or not template.Archivable then
		warnOnce(name, `Missing Archivable ReplicatedStorage.Shared.Assets.VFX.{name}; using a code fallback`)
		templates[name] = false
		return nil
	end
	templates[name] = template
	return template
end

local function makeEffectPart(name: string, shape: Enum.PartType, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	return part
end

-- A quick expanding flash, for a missing switch-on, success or failure template.
local function playFlash(position: Vector3, color: Color3): ()
	local flash = makeEffectPart("BeaconFlash", Enum.PartType.Ball, color, PRESENTATION.FLASH_START_TRANSPARENCY)
	local startSize = PRESENTATION.FLASH_START_STUDS
	local endSize = PRESENTATION.FLASH_END_STUDS
	flash.Size = Vector3.new(startSize, startSize, startSize)
	flash.CFrame = CFrame.new(position)
	flash.Parent = getClientFolder()
	TweenService:Create(
		flash,
		TweenInfo.new(PRESENTATION.FLASH_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(endSize, endSize, endSize), Transparency = 1 }
	):Play()
	Debris:AddItem(flash, PRESENTATION.FLASH_SECONDS + PRESENTATION.EFFECT_CLEANUP_PADDING_SECONDS)
end

local function playEffect(templateName: string, cframe: CFrame, fallbackColor: Color3): ()
	local template = getTemplate(templateName)
	if template ~= nil then
		local ok, failure = pcall(VFXEmit.play, template, cframe)
		if ok then
			return
		end
		warnOnce(`Play{templateName}`, `{templateName} could not play: {failure}`)
	end
	playFlash(cframe.Position, fallbackColor)
end

local function getBeamCFrame(view: MastView): CFrame?
	local origin = view.beamOrigin
	if origin ~= nil and origin.Parent ~= nil then
		return origin.WorldCFrame
	end
	local root = view.root
	return if root then root.CFrame else nil
end

local function playCue(name: string, target: (Vector3 | BasePart)?, options: { [string]: any }?): ()
	if target ~= nil and SoundCues.has(name) then
		SoundCues.playAt(name, target, options :: any)
	end
end

-- Segments ------------------------------------------------------------------------------------

local function setLit(view: MastView, count: number): ()
	if view.lit == count then
		return
	end
	view.lit = count
	for _, charge in view.charges do
		local lit = charge.index <= count
		charge.part.Color = if lit then PRESENTATION.LIT_COLOR else charge.color
		charge.part.Material = if lit then PRESENTATION.LIT_MATERIAL else charge.material
	end
end

local function setTopLight(view: MastView, on: boolean): ()
	local top = view.topLight
	if top ~= nil then
		top.Color = if on then PRESENTATION.LIT_COLOR else view.topColor
		top.Material = if on then PRESENTATION.LIT_MATERIAL else view.topMaterial
	end
	local light = view.light
	if light ~= nil then
		light.Enabled = on
	end
end

local function getProgress(view: MastView): number
	local progress = view.model:GetAttribute(STATE.PROGRESS_ATTRIBUTE)
	return if isFinite(progress) then math.clamp(progress :: number, 0, 1) else 0
end

local function refreshSegments(view: MastView): ()
	if view.state == "Done" then
		setLit(view, MODEL.CHARGE_COUNT)
		setTopLight(view, true)
	elseif view.state == "Active" then
		setLit(view, SignalBeaconRules.GetLitSegments(getProgress(view), MODEL.CHARGE_COUNT))
		setTopLight(view, true)
	else
		setLit(view, 0)
		setTopLight(view, false)
	end
	local loop = view.loop
	if loop ~= nil then
		loop.PlaybackSpeed = SignalBeaconRules.GetPitch(
			getProgress(view),
			PRESENTATION.CHARGE_PITCH_START,
			PRESENTATION.CHARGE_PITCH_END
		)
	end
end

-- Charging presentation ------------------------------------------------------------------------

-- A flat ring on the ground: the meteor ring texture tinted cyan, or a Neon disc without it. The
-- hold ring while a beacon charges, and (fainter) a finished beacon's air ring.
local function buildRing(
	name: string,
	ground: Vector3,
	radius: number,
	decalTransparency: number,
	discTransparency: number
): Part
	local diameter = radius * 2
	local thickness = PRESENTATION.RING_THICKNESS_STUDS
	local ring: Part
	if METEOR_RING_TEXTURE ~= "" then
		ring = makeEffectPart(name, Enum.PartType.Block, PRESENTATION.RING_COLOR, 1)
		ring.Size = Vector3.new(diameter, thickness, diameter)
		ring.CFrame = CFrame.new(ground + Vector3.yAxis * (PRESENTATION.RING_LIFT_STUDS + thickness / 2))
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = METEOR_RING_TEXTURE
		decal.Color3 = PRESENTATION.RING_COLOR
		decal.Transparency = decalTransparency
		decal.Parent = ring
	else
		-- A Cylinder's axis is its X axis: stand it on end as a flat disc.
		ring = makeEffectPart(name, Enum.PartType.Cylinder, PRESENTATION.RING_COLOR, discTransparency)
		ring.Size = Vector3.new(thickness, diameter, diameter)
		ring.CFrame = CFrame.new(ground + Vector3.yAxis * (PRESENTATION.RING_LIFT_STUDS + thickness / 2))
			* CFrame.Angles(0, 0, math.rad(90))
	end
	ring.Parent = getClientFolder()
	return ring
end

local function makeRing(view: MastView): ()
	local root = view.root
	if view.ring ~= nil or root == nil then
		return
	end
	view.ring = buildRing(
		"BeaconRing",
		root.Position,
		HOLD.RING_RADIUS_STUDS,
		PRESENTATION.RING_DECAL_TRANSPARENCY,
		PRESENTATION.RING_DISC_TRANSPARENCY
	)
end

local function startLoop(view: MastView): ()
	local root = view.root
	local loopConfig = SoundCueConfig.LOOPS[CUES.CHARGE_LOOP]
	if view.loop ~= nil or root == nil or loopConfig == nil or loopConfig.assetId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = CUES.CHARGE_LOOP
	sound.SoundId = loopConfig.assetId
	sound.Looped = true
	sound.Volume = 0
	sound.PlaybackSpeed = PRESENTATION.CHARGE_PITCH_START
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = PRESENTATION.LOOP_ROLL_OFF_MIN_STUDS
	sound.RollOffMaxDistance = PRESENTATION.LOOP_ROLL_OFF_MAX_STUDS
	-- Under a part in Workspace it is 3D, and AudioMixer routes it to the SFX group.
	sound.Parent = root
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(PRESENTATION.LOOP_FADE_SECONDS), { Volume = loopConfig.volume }):Play()
	view.loop = sound
end

local function poseDish(view: MastView, angle: number): ()
	local turn = view.pivot * CFrame.Angles(0, angle, 0) * view.inversePivot
	for _, dish in view.dish do
		dish.part.CFrame = turn * dish.closed
	end
end

local function startDish(view: MastView): ()
	if view.dishAngle ~= nil or #view.dish == 0 then
		return
	end
	local angle = Instance.new("NumberValue")
	angle.Value = 0
	-- A Tween, not a RunService callback: the dish only moves while the beacon charges.
	table.insert(
		view.connections,
		angle.Changed:Connect(function(value: number): ()
			poseDish(view, value)
		end)
	)
	local tween = TweenService:Create(
		angle,
		TweenInfo.new(PRESENTATION.DISH_TURN_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
		{ Value = math.pi * 2 }
	)
	tween:Play()
	view.dishAngle = angle
	view.dishTween = tween
end

local function stopCharging(view: MastView): ()
	local ring = view.ring
	view.ring = nil
	if ring then
		ring:Destroy()
	end
	local loop = view.loop
	view.loop = nil
	if loop then
		loop:Destroy()
	end
	local tween = view.dishTween
	view.dishTween = nil
	if tween then
		tween:Cancel()
	end
	local angle = view.dishAngle
	view.dishAngle = nil
	if angle then
		angle:Destroy()
		poseDish(view, 0)
	end
end

local function startCharging(view: MastView): ()
	makeRing(view)
	startLoop(view)
	startDish(view)
end

-- Health and cooldown bar ----------------------------------------------------------------------

local function getBar(view: MastView): WorldHealthBar.Bar?
	local anchor = view.healthAnchor
	if anchor == nil then
		return nil
	end
	local bar = view.bar
	if bar == nil then
		local created = WorldHealthBar.new(
			PRESENTATION.HEALTH_BAR_NAME,
			PRESENTATION.HEALTH_LABEL,
			1,
			PRESENTATION.HEALTH_BAR_MAX_DISTANCE_STUDS
		)
		created.gui.Adornee = anchor
		created.gui.Parent = localPlayer:WaitForChild("PlayerGui")
		view.bar = created
		bar = created
	end
	return bar
end

local function stopCountdown(view: MastView): ()
	local countdown = view.countdown
	view.countdown = nil
	if countdown ~= nil and coroutine.status(countdown) ~= "dead" and countdown ~= coroutine.running() then
		task.cancel(countdown)
	end
end

local function refreshCountdown(view: MastView): ()
	local bar = view.bar
	if bar == nil or view.state ~= "Cooldown" then
		return
	end
	local endsAt = view.model:GetAttribute(STATE.COOLDOWN_ENDS_AT_ATTRIBUTE)
	local left = SignalBeaconRules.GetCooldownSecondsLeft(endsAt, Workspace:GetServerTimeNow())
	WorldHealthBar.SetLabel(bar, string.format(PRESENTATION.COOLDOWN_LABEL, left))
	WorldHealthBar.SetRatio(bar, 1 - math.clamp(left / HOLD.COOLDOWN_SECONDS, 0, 1), true)
end

local function refreshBar(view: MastView, snap: boolean): ()
	stopCountdown(view)
	if view.state == "Active" then
		local bar = getBar(view)
		if bar then
			WorldHealthBar.SetLabel(bar, PRESENTATION.HEALTH_LABEL)
			WorldHealthBar.SetRatio(
				bar,
				SignalBeaconRules.GetHealthRatio(
					view.model:GetAttribute(STATE.HEALTH_ATTRIBUTE),
					view.model:GetAttribute(STATE.MAX_HEALTH_ATTRIBUTE)
				),
				snap
			)
			WorldHealthBar.SetShown(bar, true)
		end
	elseif view.state == "Cooldown" then
		local bar = getBar(view)
		if bar then
			refreshCountdown(view)
			WorldHealthBar.SetShown(bar, true)
			-- Once a second until the cooldown ends or the state changes.
			view.countdown = task.spawn(function(): ()
				while view.state == "Cooldown" and views[view.model] == view do
					task.wait(1)
					refreshCountdown(view)
				end
			end)
		end
	elseif view.bar ~= nil then
		WorldHealthBar.SetShown(view.bar, false)
	end
end

-- State changes ---------------------------------------------------------------------------------

local function applyState(view: MastView, live: boolean): ()
	local previous = view.state
	local stateValue = view.model:GetAttribute(STATE.STATE_ATTRIBUTE)
	local state = if type(stateValue) == "string" then stateValue else "Dormant"
	view.state = state
	if state == "Active" then
		startCharging(view)
	else
		stopCharging(view)
	end
	refreshSegments(view)
	refreshBar(view, previous ~= state)
	-- Cues and effects only for a change seen live, never for a mast streaming in mid-state.
	if not live or previous == state then
		return
	end
	local cframe = getBeamCFrame(view)
	if cframe == nil then
		return
	end
	if state == "Active" then
		playEffect(VFX.ACTIVATE, cframe, PRESENTATION.FLASH_GOOD_COLOR)
		playCue(CUES.ACTIVATE, cframe.Position)
	elseif previous == "Active" and state == "Done" then
		playEffect(VFX.COMPLETE, cframe, PRESENTATION.FLASH_GOOD_COLOR)
		playCue(CUES.COMPLETE, cframe.Position)
	elseif previous == "Active" and state == "Cooldown" then
		playEffect(VFX.FAIL, cframe, PRESENTATION.FLASH_BAD_COLOR)
		playCue(CUES.FAIL, cframe.Position)
	end
end

local function onHealthChanged(view: MastView): ()
	local health = view.model:GetAttribute(STATE.HEALTH_ATTRIBUTE)
	local previous = view.health
	view.health = if isFinite(health) then health :: number else nil
	if view.state ~= "Active" then
		return
	end
	refreshBar(view, false)
	local now = os.clock()
	if
		isFinite(health)
		and previous ~= nil
		and health < previous
		and now - view.lastHitAt >= PRESENTATION.HIT_SOUND_MIN_INTERVAL_SECONDS
	then
		view.lastHitAt = now
		local cframe = getBeamCFrame(view)
		local root = view.root
		playCue(CUES.HIT, if root then root else if cframe then cframe.Position else nil)
	end
end

local function unbindMast(model: Instance): ()
	local view = views[model :: Model]
	if view == nil then
		return
	end
	views[view.model] = nil
	stopCountdown(view)
	stopCharging(view)
	for _, connection in view.connections do
		connection:Disconnect()
	end
	table.clear(view.connections)
	local bar = view.bar
	view.bar = nil
	if bar then
		WorldHealthBar.Destroy(bar)
	end
	if view.model.Parent ~= nil then
		setLit(view, 0)
		setTopLight(view, false)
	end
end

-- Setting a dish part's CFrame on the client is safe only if it is anchored and not joined to a
-- part outside the dish; otherwise it would drag or tear the mast. Returns why not, or nil.
local function getDishProblem(model: Model, dish: { DishPart }): string?
	local isDish: { [BasePart]: boolean } = {}
	for _, entry in dish do
		if not entry.part.Anchored then
			return `{entry.part.Name} is not anchored`
		end
		isDish[entry.part] = true
	end
	if next(isDish) == nil then
		return nil
	end
	for _, descendant in model:GetDescendants() do
		local first: Instance? = nil
		local second: Instance? = nil
		if descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			first, second = (descendant :: any).Part0, (descendant :: any).Part1
		elseif descendant:IsA("RigidConstraint") then
			local a0, a1 = descendant.Attachment0, descendant.Attachment1
			first = if a0 then a0.Parent else nil
			second = if a1 then a1.Parent else nil
		else
			continue
		end
		local firstDish = first ~= nil and first:IsA("BasePart") and isDish[first] == true
		local secondDish = second ~= nil and second:IsA("BasePart") and isDish[second] == true
		if firstDish ~= secondDish and first ~= nil and second ~= nil then
			return `{descendant.Name} joins it to the rest of the mast`
		end
	end
	return nil
end

local function findAttachment(model: Model, name: string): Attachment?
	local found = model:FindFirstChild(name, true)
	return if found ~= nil and found:IsA("Attachment") then found else nil
end

local function bindMast(model: Instance): ()
	if not model:IsA("Model") or views[model] ~= nil then
		return
	end
	local rootValue = model.PrimaryPart or model:FindFirstChild(MODEL.ROOT_NAME)
	local view: MastView = {
		model = model,
		root = if rootValue ~= nil and rootValue:IsA("BasePart") then rootValue else nil,
		charges = {},
		topLight = nil,
		topColor = Color3.new(),
		topMaterial = Enum.Material.SmoothPlastic,
		light = nil,
		dish = {},
		pivot = CFrame.identity,
		inversePivot = CFrame.identity,
		healthAnchor = findAttachment(model, MODEL.HEALTH_ANCHOR_NAME),
		beamOrigin = findAttachment(model, MODEL.BEAM_ORIGIN_NAME),
		state = "Dormant",
		health = nil,
		lit = -1,
		ring = nil,
		loop = nil,
		dishAngle = nil,
		dishTween = nil,
		bar = nil,
		countdown = nil,
		lastHitAt = -math.huge,
		connections = {},
	}
	for _, descendant in model:GetDescendants() do
		if not descendant:IsA("BasePart") then
			continue
		end
		local index = descendant:GetAttribute(MODEL.CHARGE_INDEX_ATTRIBUTE)
		if type(index) == "number" then
			table.insert(view.charges, {
				part = descendant,
				index = index,
				color = descendant.Color,
				material = descendant.Material,
			})
		end
		if descendant:GetAttribute(MODEL.ANIM_GROUP_ATTRIBUTE) == MODEL.DISH_GROUP_NAME then
			table.insert(view.dish, { part = descendant, closed = descendant.CFrame })
		end
		if descendant.Name == MODEL.TOP_LIGHT_NAME then
			view.topLight = descendant
			view.topColor = descendant.Color
			view.topMaterial = descendant.Material
			local light = descendant:FindFirstChild(MODEL.LIGHT_NAME)
			view.light = if light ~= nil and light:IsA("Light") then light else nil
		end
	end
	local pivot = findAttachment(model, MODEL.DISH_PIVOT_NAME)
	local unsafe = getDishProblem(model, view.dish)
	if pivot ~= nil and unsafe == nil then
		view.pivot = pivot.WorldCFrame
		view.inversePivot = pivot.WorldCFrame:Inverse()
	else
		if unsafe ~= nil then
			warnOnce("DishUnsafe", `{model.Name}'s dish won't turn: {unsafe}`)
		end
		view.dish = {}
	end
	views[model] = view
	local health = model:GetAttribute(STATE.HEALTH_ATTRIBUTE)
	view.health = if isFinite(health) then health :: number else nil
	applyState(view, false)
	table.insert(
		view.connections,
		model:GetAttributeChangedSignal(STATE.STATE_ATTRIBUTE):Connect(function(): ()
			applyState(view, true)
		end)
	)
	table.insert(
		view.connections,
		model:GetAttributeChangedSignal(STATE.PROGRESS_ATTRIBUTE):Connect(function(): ()
			refreshSegments(view)
		end)
	)
	table.insert(
		view.connections,
		model:GetAttributeChangedSignal(STATE.HEALTH_ATTRIBUTE):Connect(function(): ()
			onHealthChanged(view)
		end)
	)
	table.insert(
		view.connections,
		model:GetAttributeChangedSignal(STATE.COOLDOWN_ENDS_AT_ATTRIBUTE):Connect(function(): ()
			refreshCountdown(view)
		end)
	)
end

-- Site beams ------------------------------------------------------------------------------------

local function addBeam(folder: Instance): ()
	if beams[folder] then
		return
	end
	local position = folder:GetAttribute(STATE.POSITION_ATTRIBUTE)
	if not isFiniteVector(position) then
		return
	end
	local ground = position :: Vector3
	local template = getTemplate(VFX.SITE_BEAM)
	local beam: Instance
	if template ~= nil and template:IsA("Model") then
		-- A persistent effect: the clone stays up until the server removes the mark.
		local clone = template:Clone()
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				descendant.CastShadow = false
			end
		end
		-- The Base attachment lands on the site's ground point; the pivot only without one.
		local base = clone:FindFirstChild("Base", true)
		if base ~= nil and base:IsA("Attachment") then
			clone:TranslateBy(ground - base.WorldPosition)
		else
			clone:PivotTo(CFrame.new(ground))
		end
		clone.Parent = getClientFolder()
		beam = clone
	else
		if template ~= nil then
			warnOnce("SiteBeamModel", `{VFX.SITE_BEAM} must be a Model; using a code fallback`)
		end
		local height = PRESENTATION.BEAM_HEIGHT_STUDS
		local width = PRESENTATION.BEAM_WIDTH_STUDS
		local column =
			makeEffectPart("SiteBeam", Enum.PartType.Cylinder, PRESENTATION.BEAM_COLOR, PRESENTATION.BEAM_TRANSPARENCY)
		column.Size = Vector3.new(height, width, width)
		column.CFrame = CFrame.new(ground + Vector3.yAxis * (height / 2)) * CFrame.Angles(0, 0, math.rad(90))
		column.Parent = getClientFolder()
		beam = column
	end
	beams[folder] = beam
end

local function removeBeam(folder: Instance): ()
	local beam = beams[folder]
	beams[folder] = nil
	if beam then
		beam:Destroy()
	end
end

-- Air zones -------------------------------------------------------------------------------------

-- A finished beacon's column (docs/specs/beacon-oxygen-zone.md): the BeaconAirColumn template with
-- its Base on the mast's BeamOrigin, kept until the air Folder goes. Its emitters go quiet in
-- Performance Mode; its Beams stay.
local function buildAirColumn(origin: Vector3): Instance
	local template = getTemplate(VFX.AIR_COLUMN)
	if template ~= nil and template:IsA("Model") then
		local clone = template:Clone()
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				descendant.CastShadow = false
			elseif descendant:IsA("ParticleEmitter") then
				GraphicsQuality.SuppressInPerformanceMode(descendant)
			end
		end
		local base = clone:FindFirstChild("Base", true)
		if base ~= nil and base:IsA("Attachment") then
			clone:TranslateBy(origin - base.WorldPosition)
		else
			clone:PivotTo(CFrame.new(origin))
		end
		clone.Parent = getClientFolder()
		return clone
	end
	if template ~= nil then
		warnOnce("AirColumnModel", `{VFX.AIR_COLUMN} must be a Model; using a code fallback`)
	end
	local height = AIR_COLUMN.FALLBACK_HEIGHT_STUDS
	local width = AIR_COLUMN.FALLBACK_WIDTH_STUDS
	local column = makeEffectPart(
		"BeaconAirColumn",
		Enum.PartType.Cylinder,
		PRESENTATION.BEAM_COLOR,
		AIR_COLUMN.FALLBACK_TRANSPARENCY
	)
	column.Size = Vector3.new(height, width, width)
	column.CFrame = CFrame.new(origin + Vector3.yAxis * (height / 2)) * CFrame.Angles(0, 0, math.rad(90))
	column.Parent = getClientFolder()
	return column
end

local function showAirColumn(view: AirView, origin: Vector3): ()
	view.pending = nil
	if view.column == nil and not view.removed then
		view.column = buildAirColumn(origin)
	end
end

local function addAir(folder: Instance): ()
	if airs[folder] ~= nil then
		return
	end
	local position = folder:GetAttribute(STATE.POSITION_ATTRIBUTE)
	local origin = folder:GetAttribute(STATE.BEAM_ORIGIN_ATTRIBUTE)
	local radius = folder:GetAttribute(STATE.RADIUS_ATTRIBUTE)
	if
		not isFiniteVector(position)
		or not isFiniteVector(origin)
		or not isFinite(radius)
		or (radius :: number) <= 0
	then
		warnOnce("AirFolder", `{folder.Name} lacks a finite Position, BeamOrigin or Radius`)
		return
	end
	local view: AirView = { column = nil, ring = nil, pending = nil, removed = false }
	airs[folder] = view
	view.ring = buildRing(
		"BeaconAirRing",
		position :: Vector3,
		radius :: number,
		PRESENTATION.AIR_RING_DECAL_TRANSPARENCY,
		PRESENTATION.AIR_RING_DISC_TRANSPARENCY
	)
	-- Seen just as it opened: wait for BeaconComplete's burst to peak. A late join or a reconnect
	-- shows it at once.
	local openedAt = folder:GetAttribute(STATE.OPENED_AT_ATTRIBUTE)
	local delay = if isFinite(openedAt)
		then math.min(
			(openedAt :: number) + AIR_COLUMN.APPEAR_DELAY_SECONDS - Workspace:GetServerTimeNow(),
			AIR_COLUMN.APPEAR_DELAY_SECONDS
		)
		else 0
	if delay > 0 then
		view.pending = task.delay(delay, showAirColumn, view, origin :: Vector3)
	else
		showAirColumn(view, origin :: Vector3)
	end
end

local function removeAir(folder: Instance): ()
	local view = airs[folder]
	if view == nil then
		return
	end
	airs[folder] = nil
	view.removed = true
	local pending = view.pending
	view.pending = nil
	if pending ~= nil and coroutine.status(pending) == "suspended" then
		task.cancel(pending)
	end
	local column = view.column
	view.column = nil
	if column then
		column:Destroy()
	end
	local ring = view.ring
	view.ring = nil
	if ring then
		ring:Destroy()
	end
end

-- Supply pods -----------------------------------------------------------------------------------

local function playPodStreak(ground: Vector3, seconds: number): ()
	local streak = makeEffectPart(
		"SupplyPodStreak",
		Enum.PartType.Block,
		PRESENTATION.POD_STREAK_COLOR,
		PRESENTATION.POD_STREAK_TRANSPARENCY
	)
	streak.Size = PRESENTATION.POD_STREAK_SIZE
	streak.CFrame = CFrame.new(ground + Vector3.yAxis * PRESENTATION.POD_STREAK_HEIGHT_STUDS)
	streak.Parent = getClientFolder()
	TweenService:Create(
		streak,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = CFrame.new(ground + Vector3.yAxis * (PRESENTATION.POD_STREAK_SIZE.Y / 2)) }
	):Play()
	Debris:AddItem(streak, seconds + PRESENTATION.EFFECT_CLEANUP_PADDING_SECONDS)
end

local function addPod(folder: Instance): ()
	local position = folder:GetAttribute(STATE.POSITION_ATTRIBUTE)
	local landAt = folder:GetAttribute(STATE.LAND_AT_ATTRIBUTE)
	local facingValue = folder:GetAttribute(STATE.FACING_ATTRIBUTE)
	if not isFiniteVector(position) or not isFinite(landAt) then
		return
	end
	local ground = position :: Vector3
	local remaining = landAt - Workspace:GetServerTimeNow()
	if remaining < -PRESENTATION.LATE_TOLERANCE_SECONDS then
		return
	end
	local facing = if isFiniteVector(facingValue) and (facingValue :: Vector3).Magnitude > 1e-3
		then (facingValue :: Vector3).Unit
		else Vector3.zAxis
	local template = getTemplate(VFX.POD_LANDING)
	local impactTime = if template then template:GetAttribute(PRESENTATION.IMPACT_TIME_ATTRIBUTE) else nil
	if template ~= nil then
		-- Like RaidLanding: start ImpactTime before the landing (a template without it plays then).
		local lead = if isFinite(impactTime) and impactTime > 0 then impactTime else 0
		local delay = remaining - lead
		if delay >= -PRESENTATION.LATE_TOLERANCE_SECONDS then
			task.delay(math.max(0, delay), function(): ()
				local ok, failure = pcall(VFXEmit.play, template, CFrame.lookAt(ground, ground + facing))
				if not ok then
					warnOnce("PlayPod", `{VFX.POD_LANDING} could not play: {failure}`)
				end
			end)
		end
	elseif remaining > 0 then
		playPodStreak(ground, math.min(remaining, POD.FALL_SECONDS))
	end
	task.delay(math.max(0, remaining), function(): ()
		playCue(CUES.POD_LAND, ground)
	end)
end

-- Wiring ----------------------------------------------------------------------------------------

local function onChildAdded(child: Instance): ()
	if child:IsA("Model") then
		bindMast(child)
	elseif child:IsA("Folder") then
		if string.sub(child.Name, 1, #STATE.MARK_PREFIX) == STATE.MARK_PREFIX then
			addBeam(child)
		elseif string.sub(child.Name, 1, #STATE.POD_PREFIX) == STATE.POD_PREFIX then
			addPod(child)
		elseif string.sub(child.Name, 1, #STATE.AIR_PREFIX) == STATE.AIR_PREFIX then
			addAir(child)
		end
	end
end

local function onChildRemoved(child: Instance): ()
	if child:IsA("Model") then
		unbindMast(child)
	else
		removeBeam(child)
		removeAir(child)
	end
end

-- Calls back with the named child once it exists, without WaitForChild's infinite-yield warning:
-- the server creates the state folder only after map generation.
local function whenChild(parent: Instance, name: string, callback: (Instance) -> ()): ()
	local existing = parent:FindFirstChild(name)
	if existing then
		callback(existing)
		return
	end
	local connection: RBXScriptConnection? = nil
	connection = parent.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == name and connection ~= nil then
			connection:Disconnect()
			connection = nil
			callback(child)
		end
	end)
end

local function bindState(folder: Instance): ()
	folder.ChildAdded:Connect(onChildAdded)
	folder.ChildRemoved:Connect(onChildRemoved)
	for _, child in folder:GetChildren() do
		onChildAdded(child)
	end
end

function SignalBeaconController.Start(): ()
	if started then
		return
	end
	started = true
	-- Beacon notices: the server bumps the revision after setting the text and kind.
	localPlayer:GetAttributeChangedSignal(NOTICE.REVISION_ATTRIBUTE_NAME):Connect(function(): ()
		local text = localPlayer:GetAttribute(NOTICE.TEXT_ATTRIBUTE_NAME)
		local kind = localPlayer:GetAttribute(NOTICE.KIND_ATTRIBUTE_NAME)
		if type(text) == "string" then
			HUDNotificationSources.Publish(
				HUDNotificationSources.SignalBeacon(text, if type(kind) == "string" then kind else nil)
			)
		end
	end)
	whenChild(Workspace, "Runtime", function(runtime: Instance): ()
		whenChild(runtime, STATE.FOLDER_NAME, bindState)
	end)
end

return SignalBeaconController
