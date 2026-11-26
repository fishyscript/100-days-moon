--!strict

-- The intro's crew and pilot: client copies of the models RunIntroSystem clones from each
-- party member's character into ReplicatedStorage (CREW.SOURCE_FOLDER). The local player takes
-- slot 1, the centre seat and stand point, so every client's last shot starts on its own
-- astronaut. The folder is replicated data, so each model is checked before it's used.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local PlayerAnimationConfig = require(ReplicatedStorage.Shared.Config.PlayerAnimationConfig)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)

local CONFIG = GameConfig.RUN_INTRO
local CREW = CONFIG.CREW
local CABIN = CONFIG.CABIN
local SEATED_OFFSET = CFrame.new(0, CREW.SEATED_ROOT_HEIGHT, 0)
local HIDDEN_OFFSET = CFrame.new(CREW.HIDDEN_OFFSET)
local FADE = CREW.TRACK_FADE_SECONDS

type Pose = "Hidden" | "Seated" | "Walking" | "Standing"

type Actor = {
	source: Instance,
	model: Model,
	root: BasePart,
	rootHeight: number,
	sit: AnimationTrack?,
	walk: AnimationTrack?,
	idle: AnimationTrack?,
	pose: Pose,
	-- False after a slot change, so a seated or hidden actor is moved again.
	placed: boolean,
	walkSpeed: number,
	slot: number,
}

export type Crew = {
	folder: Instance,
	landing: CFrame,
	cabinFrame: CFrame,
	actors: { Actor },
	pilot: Actor?,
	groundDeltas: { number },
	walkGroundDeltas: { number },
	grounded: boolean,
}

local Crew = {}

local function makeAnimation(id: string?): Animation?
	if id == nil or id == "" then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	return animation
end

local SIT = makeAnimation(CREW.SIT_ANIMATION)
local WALK = makeAnimation(PlayerAnimationConfig.Resolve("Walk"))
local IDLE = makeAnimation(PlayerAnimationConfig.Resolve("Idle"))

local function getSourceFolder(): Instance?
	return ReplicatedStorage:FindFirstChild(CREW.SOURCE_FOLDER)
end

-- Replicated data: a usable model is a Model with a Humanoid and a root, and not too big.
local function isUsable(source: Instance): boolean
	if not source:IsA("Model") then
		return false
	end
	local root = source:FindFirstChild("HumanoidRootPart")
	if source:FindFirstChildOfClass("Humanoid") == nil or root == nil or not root:IsA("BasePart") then
		return false
	end
	local parts = 0
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BasePart") then
			parts += 1
			if parts > CREW.MAX_PARTS then
				return false
			end
		end
	end
	return true
end

local function loadTrack(animator: Animator, animation: Animation?, looped: boolean): AnimationTrack?
	if animation == nil then
		return nil
	end
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	if not ok then
		return nil
	end
	track.Looped = looped
	return track
end

local function buildActor(source: Model, parent: Instance, hiddenFrame: CFrame): Actor?
	-- A model that isn't Archivable clones to nil.
	local copy: Model? = source:Clone()
	if copy == nil then
		return nil
	end
	local model = copy
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") then
			descendant:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if root == nil or humanoid == nil then
		model:Destroy()
		return nil
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = descendant == root
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		end
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	local found = humanoid:FindFirstChildOfClass("Animator")
	local animator: Animator
	if found then
		animator = found
	else
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	root.CFrame = hiddenFrame
	model.Parent = parent
	local tracksFrom = animator
	return {
		source = source :: Instance,
		model = model,
		root = root,
		rootHeight = humanoid.HipHeight + root.Size.Y * 0.5,
		sit = loadTrack(tracksFrom, SIT, true),
		walk = loadTrack(tracksFrom, WALK, true),
		idle = loadTrack(tracksFrom, IDLE, true),
		pose = "Hidden",
		placed = false,
		walkSpeed = 0,
		slot = 0,
	}
end

local function stopTracks(actor: Actor)
	for _, track in { actor.sit, actor.walk, actor.idle } do
		if track and track.IsPlaying then
			track:Stop(FADE)
		end
	end
end

local function setPose(actor: Actor, pose: Pose, walkSpeed: number)
	if pose == actor.pose and (pose ~= "Walking" or walkSpeed == actor.walkSpeed) then
		return
	end
	local samePose = pose == actor.pose
	actor.pose, actor.walkSpeed = pose, walkSpeed
	local walk = actor.walk
	if samePose and walk then
		walk:AdjustSpeed(math.max(CREW.MIN_WALK_ANIMATION_SPEED, walkSpeed / CREW.WALK_ANIMATION_STUDS_PER_SECOND))
		return
	end
	stopTracks(actor)
	local track = if pose == "Seated"
		then actor.sit
		elseif pose == "Walking" then walk
		elseif pose == "Standing" then actor.idle
		else nil
	if track then
		track:Play(FADE)
		if pose == "Walking" then
			track:AdjustSpeed(math.max(CREW.MIN_WALK_ANIMATION_SPEED, walkSpeed / CREW.WALK_ANIMATION_STUDS_PER_SECOND))
		end
	end
end

function Crew.New(parent: Instance, landing: CFrame, cabinFrame: CFrame): Crew
	return {
		folder = parent,
		landing = landing,
		cabinFrame = cabinFrame,
		actors = {},
		pilot = nil,
		groundDeltas = table.create(CONFIG.MAX_CREW, 0),
		walkGroundDeltas = table.create(CONFIG.MAX_CREW, 0),
		grounded = false,
	}
end

-- Picks up models that arrived since the last call and reassigns slots: the local player in
-- the centre, the others in the server's order. Runs on a few events, never per frame.
function Crew.Refresh(crew: Crew)
	local source = getSourceFolder()
	if source == nil then
		return
	end
	local hidden = crew.landing * HIDDEN_OFFSET
	local known: { [Instance]: Actor } = {}
	for _, actor in crew.actors do
		known[actor.source] = actor
	end
	local present: { [Instance]: boolean } = {}
	for _, child in source:GetChildren() do
		present[child] = true
		if child.Name == CREW.PILOT_NAME then
			if crew.pilot == nil and isUsable(child) then
				crew.pilot = buildActor(child :: Model, crew.folder, hidden)
			end
		elseif known[child] == nil and #crew.actors < CONFIG.MAX_CREW and isUsable(child) then
			local actor = buildActor(child :: Model, crew.folder, hidden)
			if actor then
				table.insert(crew.actors, actor)
			end
		end
	end
	-- Someone who left before the plan was published is dropped.
	for index = #crew.actors, 1, -1 do
		local actor = crew.actors[index]
		if not present[actor.source] then
			actor.model:Destroy()
			table.remove(crew.actors, index)
		end
	end
	local localUserId = Players.LocalPlayer.UserId
	table.sort(crew.actors, function(a: Actor, b: Actor): boolean
		return ShotRules.CompareCrew(
			a.source:GetAttribute(CREW.USER_ID_ATTRIBUTE),
			a.source:GetAttribute(CREW.ORDER_ATTRIBUTE),
			b.source:GetAttribute(CREW.USER_ID_ATTRIBUTE),
			b.source:GetAttribute(CREW.ORDER_ATTRIBUTE),
			localUserId
		)
	end)
	for slot, actor in crew.actors do
		if actor.slot ~= slot then
			actor.slot = slot
			actor.placed = false
		end
	end
end

-- The ground (Terrain or flat plates) may stream in late, so this waits until the crew step out.
local function groundCrew(crew: Crew)
	crew.grounded = true
	local params = GroundQuery.GroundRaycastParams()
	local function groundDeltaAt(point: Vector3): number
		local origin = crew.landing * (point + Vector3.yAxis * CREW.GROUND_RAY_HEIGHT_STUDS)
		local result = Workspace:Raycast(origin, -Vector3.yAxis * CREW.GROUND_RAY_DEPTH_STUDS, params)
		return if result then result.Position.Y - crew.landing.Position.Y else 0
	end
	local walkOut = CREW.WALK_OUT_DIRECTION * ShotRules.GetWalkOutStuds()
	for slot, stand in CREW.STAND_POINTS do
		crew.groundDeltas[slot] = groundDeltaAt(stand)
		crew.walkGroundDeltas[slot] = groundDeltaAt(stand + walkOut)
	end
end

local function place(actor: Actor, pose: Pose, frame: CFrame)
	if actor.pose ~= pose or not actor.placed then
		setPose(actor, pose, 0)
		actor.root.CFrame = frame
		actor.placed = true
	end
end

local function updateActor(crew: Crew, actor: Actor, elapsed: number, crewCount: number)
	local slot = actor.slot
	if slot < 1 or slot > crewCount then
		place(actor, "Hidden", crew.landing * HIDDEN_OFFSET)
		return
	end
	if elapsed < CREW.SEATED_UNTIL then
		place(actor, "Seated", crew.cabinFrame * ShotRules.GetSeatFrame(slot) * SEATED_OFFSET)
		return
	end
	local frame, fraction, left = ShotRules.GetCrewFrame(slot, elapsed)
	if not left then
		place(actor, "Hidden", crew.landing * HIDDEN_OFFSET)
		return
	end
	local walkOutAlpha = ShotRules.GetWalkOutAlpha(elapsed)
	local ground = crew.groundDeltas[slot] + (crew.walkGroundDeltas[slot] - crew.groundDeltas[slot]) * walkOutAlpha
	actor.root.CFrame = (crew.landing * frame + Vector3.yAxis * (ground * fraction))
		* CFrame.new(0, actor.rootHeight, 0)
	actor.placed = true
	if elapsed >= CREW.WALK_OUT_AT then
		setPose(actor, "Walking", CREW.WALK_OUT_STUDS_PER_SECOND)
	elseif fraction < 1 then
		setPose(actor, "Walking", CREW.WALK_STUDS_PER_SECOND)
	else
		setPose(actor, "Standing", 0)
	end
end

-- Runs every frame of the cutscene: one root CFrame per actor, and a track change only when
-- a pose changes.
function Crew.Update(crew: Crew, elapsed: number, crewCount: number)
	if not crew.grounded and elapsed >= CREW.FIRST_STEP_AT then
		groundCrew(crew)
	end
	for _, actor in crew.actors do
		updateActor(crew, actor, elapsed, crewCount)
	end
	local pilot = crew.pilot
	if pilot then
		local seated = elapsed < CREW.SEATED_UNTIL
		local pose: Pose = pilot.pose
		if seated then
			if pose ~= "Seated" then
				setPose(pilot, "Seated", 0)
				pilot.root.CFrame = crew.cabinFrame
					* CFrame.lookAt(CABIN.PILOT_SEAT, CABIN.PILOT_SEAT + Vector3.new(0, 0, -1), Vector3.yAxis)
					* SEATED_OFFSET
			end
		elseif pose ~= "Hidden" then
			setPose(pilot, "Hidden", 0)
			pilot.root.CFrame = crew.landing * HIDDEN_OFFSET
		end
	end
end

function Crew.Destroy(crew: Crew)
	for _, actor in crew.actors do
		actor.model:Destroy()
	end
	table.clear(crew.actors)
	local pilot = crew.pilot
	crew.pilot = nil
	if pilot then
		pilot.model:Destroy()
	end
end

return table.freeze(Crew)
