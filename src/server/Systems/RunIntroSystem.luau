--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RequestRules = require(ReplicatedStorage.Shared.Modules.RunIntroRequestRules)
local ShotRules = require(ReplicatedStorage.Shared.Modules.RunIntroShotRules)
local Timeline = require(ReplicatedStorage.Shared.Modules.RunIntroTimeline)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local RunState = require(script.Parent.RunState)

local RunIntroSystem = { Priority = 101 }
local CONFIG = GameConfig.RUN_INTRO
local ATTRIBUTES = CONFIG.ATTRIBUTES
local STATES = CONFIG.STATES
local LANDING = CONFIG.LANDING
local CREW = CONFIG.CREW
local PILOT = CONFIG.PILOT
-- Nothing a client copy needs to run, make noise, or be clicked.
local STRIPPED_CLASSES = {
	"LuaSourceContainer",
	"Tool",
	"Sound",
	"ForceField",
	"ProximityPrompt",
	"ClickDetector",
	"BillboardGui",
	"SurfaceGui",
	"Highlight",
	"BodyMover",
}
-- Constraints are stripped unless they only hold parts together. The authored face cover is
-- held on with a RigidConstraint, and the template rig is driven by AnimationConstraints;
-- stripping them left bare faces and loose limbs. Anything else, such as a mover Roblox adds
-- later, is stripped by default.
local KEPT_CONSTRAINTS = { "RigidConstraint", "AnimationConstraint" }
-- RagdollUtility's marker: a ragdolled character is copied as the template instead.
local RAGDOLL_STATE_NAME = "RagdollUtilityState"

type Landing = { frame: CFrame, wreckYaw: number }

local state: string = STATES.IDLE
local generation = 0
local revision = 0
local plan: Timeline.Plan? = nil
local readyByUserId: { [number]: boolean } = {}
local skipByUserId: { [number]: boolean } = {}
local wasSkipped = false
local finished = Instance.new("BindableEvent")
local lastRequestAt: { [Player]: number } = {}

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function hasTemplate(): boolean
	local current: Instance? = ReplicatedStorage:FindFirstChild("Shared")
	for _, name in CONFIG.TEMPLATE_PATH do
		current = if current then current:FindFirstChild(name) else nil
	end
	return current ~= nil
end

local function shouldPlay(): boolean
	if not CONFIG.ENABLED then
		return false
	end
	if isStudioFastMode() and Workspace:GetAttribute(CONFIG.STUDIO_FORCE_ATTRIBUTE) ~= true then
		return false
	end
	if CONFIG.USE_STAND_IN then
		return RunService:IsStudio()
	end
	if not hasTemplate() then
		warn("[RunIntroSystem] The intro template is missing; opening without the cutscene")
		return false
	end
	return true
end

-- Payload goes first, so a client that sees the new revision reads a complete plan.
local function publish(nextState: string)
	state = nextState
	local current = plan
	Workspace:SetAttribute(ATTRIBUTES.START_AT, if current then current.startAt else 0)
	Workspace:SetAttribute(ATTRIBUTES.FADE_OUT_AT, if current then current.fadeOutAt else 0)
	Workspace:SetAttribute(ATTRIBUTES.RESTORE_AT, if current then current.restoreAt else 0)
	Workspace:SetAttribute(ATTRIBUTES.GAMEPLAY_AT, if current then current.gameplayAt else 0)
	Workspace:SetAttribute(ATTRIBUTES.STATE, nextState)
	revision += 1
	Workspace:SetAttribute(ATTRIBUTES.REVISION, revision)
end

local function isRequired(player: Player): boolean
	return player.Parent == Players
		and RunState.IsParticipant(player)
		and player:GetAttribute("RunParticipant") == true
		and player:GetAttribute("RejoiningRun") ~= true
end

local function countRequired(votes: { [number]: boolean }): (number, number)
	local needed, voted = 0, 0
	for _, player in Players:GetPlayers() do
		if isRequired(player) then
			needed += 1
			if votes[player.UserId] then
				voted += 1
			end
		end
	end
	return needed, voted
end

local function applySkip(): boolean
	local current = plan
	if current == nil or state ~= STATES.PLAYING then
		return false
	end
	local skipped = Timeline.BuildSkip(current, Workspace:GetServerTimeNow())
	if skipped == current then
		return false
	end
	plan = skipped
	wasSkipped = true
	publish(STATES.PLAYING)
	return true
end

local function refreshSkip()
	local needed, voted = countRequired(skipByUserId)
	Workspace:SetAttribute(ATTRIBUTES.SKIP_NEEDED, needed)
	Workspace:SetAttribute(ATTRIBUTES.SKIP_COUNT, voted)
	if state == STATES.PLAYING and needed > 0 and voted >= needed then
		applySkip()
	end
end

local function isStripped(instance: Instance): boolean
	if instance:IsA("Constraint") then
		for _, className in KEPT_CONSTRAINTS do
			if instance:IsA(className) then
				return false
			end
		end
		return true
	end
	for _, className in STRIPPED_CLASSES do
		if instance:IsA(className) then
			return true
		end
	end
	return false
end

-- A dead or ragdolled character would be copied limp, so it isn't copied at all.
local function isCopyable(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and character:FindFirstChild(RAGDOLL_STATE_NAME, true) == nil
end

-- A still copy for the cutscene: anchored at the root, no collisions, nothing that runs.
local function copyForIntro(source: Model): Model?
	local archivable = source.Archivable
	source.Archivable = true
	local ok, copy = pcall(function(): Instance
		return source:Clone()
	end)
	source.Archivable = archivable
	if not ok or typeof(copy) ~= "Instance" or not copy:IsA("Model") then
		return nil
	end
	local model = copy :: Model
	for _, descendant in model:GetDescendants() do
		if descendant.Parent ~= nil and isStripped(descendant) then
			descendant:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local parts = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			parts += 1
			descendant.Anchored = descendant == root
			descendant.CanCollide, descendant.CanQuery, descendant.CanTouch = false, false, false
		end
	end
	if root == nil or not root:IsA("BasePart") or humanoid == nil or parts > CREW.MAX_PARTS then
		model:Destroy()
		return nil
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	return model
end

-- The player's astronaut (StarterCharacter) first, as rescued astronauts do; the old
-- ServerStorage template is a blocky placeholder, tried only if the suit can't be copied.
local function copyFallbackTemplate(): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	for _, template in
		{
			StarterPlayer:FindFirstChild("StarterCharacter"),
			if assets then assets:FindFirstChild(CREW.FALLBACK_TEMPLATE_NAME) else nil,
		}
	do
		if template and template:IsA("Model") then
			local copy = copyForIntro(template)
			if copy then
				return copy
			end
		end
	end
	return nil
end

local function getCrewFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(CREW.SOURCE_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = CREW.SOURCE_FOLDER
	folder.Parent = ReplicatedStorage
	return folder
end

local function clearCrewModels()
	local folder = ReplicatedStorage:FindFirstChild(CREW.SOURCE_FOLDER)
	if folder then
		folder:ClearAllChildren()
	end
end

-- One copy per required crew member, in join order, plus the pilot. Copies that already exist
-- are kept, and anyone who left is dropped. A missing character falls back to the template.
local function syncCrewModels()
	local folder = getCrewFolder()
	local byUserId: { [number]: Instance } = {}
	for _, child in folder:GetChildren() do
		local userId = child:GetAttribute(CREW.USER_ID_ATTRIBUTE)
		if child.Name ~= CREW.PILOT_NAME and type(userId) == "number" then
			byUserId[userId] = child
		end
	end
	local keep: { [Instance]: boolean } = {}
	local order = 0
	for _, player in Players:GetPlayers() do
		if order < CONFIG.MAX_CREW and isRequired(player) then
			order += 1
			local model: Instance? = byUserId[player.UserId]
			local found = player.Character
			local character = if found and isCopyable(found) then found else nil
			-- A stand-in from the template gives way to the real character once it has loaded.
			if model and model:GetAttribute(CREW.FROM_TEMPLATE_ATTRIBUTE) == true and character then
				local real = copyForIntro(character)
				if real then
					model:Destroy()
					real.Name = `Crew_{player.UserId}`
					real:SetAttribute(CREW.USER_ID_ATTRIBUTE, player.UserId)
					real.Parent = folder
					model = real
				end
			end
			if model == nil then
				local copy = if character then copyForIntro(character) else nil
				if copy == nil then
					copy = copyFallbackTemplate()
					if copy then
						copy:SetAttribute(CREW.FROM_TEMPLATE_ATTRIBUTE, true)
					end
				end
				if copy then
					copy.Name = `Crew_{player.UserId}`
					copy:SetAttribute(CREW.USER_ID_ATTRIBUTE, player.UserId)
					copy.Parent = folder
				end
				model = copy
			end
			if model then
				model:SetAttribute(CREW.ORDER_ATTRIBUTE, order)
				keep[model] = true
			end
		end
	end
	for _, child in folder:GetChildren() do
		if child.Name ~= CREW.PILOT_NAME and not keep[child] then
			child:Destroy()
		end
	end
	if folder:FindFirstChild(CREW.PILOT_NAME) == nil then
		local pilot = copyFallbackTemplate()
		if pilot then
			pilot.Name = CREW.PILOT_NAME
			-- The suit's visor (Head.Helmet.Visor); the placeholder's glass ball as a fallback.
			local head = pilot:FindFirstChild("Head")
			local helmet = if head then head:FindFirstChild(GameConfig.VISOR.HELMET_NAME) else nil
			local visor = if helmet then helmet:FindFirstChild(GameConfig.VISOR.VISOR_NAME) else nil
			if visor == nil then
				visor = pilot:FindFirstChild(PILOT.VISOR_PART)
			end
			if visor and visor:IsA("BasePart") then
				visor.Color = PILOT.VISOR_COLOR
			end
			pilot.Parent = folder
		end
	end
end

local function syncCrewSafely()
	local synced, failure = pcall(function(): boolean
		syncCrewModels()
		return true
	end)
	if not synced then
		warn(`[RunIntroSystem] Couldn't copy the crew; the scene plays without them: {failure}`)
	end
end

-- The last timestamps stay published, so a stalled client can still find the real end.
local function finish()
	publish(STATES.FINISHED)
	plan = nil
	RunState.SetCinematicActive(false)
	clearCrewModels()
	finished:Fire(wasSkipped)
end

local function getWreckYaw(from: Vector3): number?
	local manifest = MapGenerationSystem.GetManifest()
	if manifest == nil then
		return nil
	end
	local nearest: Vector3? = nil
	local nearestDistance = math.huge
	for _, poi in manifest.pois do
		if poi.poiId == CONFIG.LANDING.WRECK_POI_ID then
			local position = Vector3.new(poi.x, from.Y, poi.z)
			local distance = (position - from).Magnitude
			if distance < nearestDistance then
				nearest, nearestDistance = position, distance
			end
		end
	end
	return if nearest then ShotRules.GetYawToward(from, nearest) else nil
end

local function countBlockedCameras(landing: CFrame, params: RaycastParams): number
	local blocked = 0
	local function check(position: Vector3, target: Vector3, follow: Vector3)
		local from = landing * (position + follow)
		local toward = landing * (target + follow) - from
		local surface = MapGenerationSystem.GetSurfaceHeight(from.X, from.Z)
		local underground = surface ~= nil and from.Y < surface + LANDING.CAMERA_CLEARANCE_STUDS
		local reach = math.min(toward.Magnitude, LANDING.CAMERA_CHECK_STUDS)
		if underground or Workspace:Raycast(from, toward.Unit * reach, params) ~= nil then
			blocked += 1
		end
	end
	for _, shot in CONFIG.SHOTS do
		-- Only shots on the ground can be blocked; the fall turns from the hit's camera.
		if not ShotRules.IsLandingShot(shot) or shot.tracksShuttle then
			continue
		end
		local followSeconds = ShotRules.GetFollowSeconds(shot, shot.endsAt, false)
		check(shot.fromPosition, shot.fromTarget, Vector3.zero)
		check(
			shot.toPosition,
			shot.toTarget,
			CONFIG.CREW.WALK_OUT_DIRECTION * (followSeconds * CONFIG.CREW.WALK_OUT_STUDS_PER_SECOND)
		)
	end
	return blocked
end

local function chooseLanding(): Landing?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	if marker == nil or not marker:IsA("BasePart") then
		return nil
	end
	-- Camera blockers: Terrain or the flat ground plates (GroundQuery).
	local params = GroundQuery.GroundRaycastParams()

	local wreckYaw = getWreckYaw(marker.Position)
	local best: Landing? = nil
	local bestScore = math.huge
	for _, site in ShotRules.GetCandidateSites(marker.Position, LANDING.DISTANCE_STUDS, LANDING.BEARING_COUNT) do
		local probe = ShotRules.GetLandingFrame(site.position, site.outward)
		local heights: { number } = {}
		for _, offset in LANDING.FOOTPRINT_OFFSETS do
			local point = probe * offset
			local height = MapGenerationSystem.GetSurfaceHeight(point.X, point.Z)
			if height == nil then
				break
			end
			table.insert(heights, height)
		end
		if #heights == #LANDING.FOOTPRINT_OFFSETS then
			local center = Vector3.new(site.position.X, heights[1], site.position.Z)
			local frame = ShotRules.GetLandingFrame(center, site.outward)
			local offset = if wreckYaw then ShotRules.GetBearingOffsetDegrees(site.bearingRadians, wreckYaw) else nil
			local score = ShotRules.ScoreSite(heights, countBlockedCameras(frame, params), offset)
			if score < bestScore then
				bestScore = score
				best = { frame = frame, wreckYaw = wreckYaw or site.bearingRadians }
			end
		end
	end
	return best
end

local function runIntro(current: number)
	local startedWaitingAt = os.clock()
	while generation == current and RunState.IsActive() do
		local needed, ready = countRequired(readyByUserId)
		refreshSkip()
		if ready >= needed or os.clock() - startedWaitingAt >= CONFIG.READY_TIMEOUT_SECONDS then
			break
		end
		task.wait(CONFIG.POLL_SECONDS)
	end
	if generation ~= current or not RunState.IsActive() then
		if generation == current then
			clearCrewModels()
		end
		return
	end

	local crew = countRequired(readyByUserId)
	syncCrewSafely()
	Workspace:SetAttribute(ATTRIBUTES.CREW_COUNT, math.clamp(crew, 1, CONFIG.MAX_CREW))
	plan = Timeline.Build(Workspace:GetServerTimeNow() + CONFIG.START_LEAD_SECONDS)
	publish(STATES.PLAYING)

	while generation == current and RunState.IsActive() do
		local active = plan
		if active == nil or Workspace:GetServerTimeNow() >= active.gameplayAt then
			break
		end
		refreshSkip()
		task.wait(CONFIG.POLL_SECONDS)
	end
	if generation == current and RunState.IsActive() then
		finish()
	elseif generation == current then
		-- The run ended some other way; don't leave character copies replicated.
		clearCrewModels()
	end
end

-- Decides before Blackout publishes, so Blackout's one revision carries the right end time
-- and clients learn straight away when no intro is coming.
function RunIntroSystem.Prepare(): boolean
	generation += 1
	plan = nil
	clearCrewModels()
	table.clear(readyByUserId)
	table.clear(skipByUserId)
	local plays = shouldPlay()
	publish(if plays then STATES.IDLE else STATES.OFF)
	return plays
end

function RunIntroSystem.Begin()
	local current = generation
	if not RunState.SetCinematicActive(true) then
		publish(STATES.OFF)
		return
	end
	local ok, landing = pcall(chooseLanding)
	if not ok or landing == nil then
		warn(`[RunIntroSystem] No landing site; opening without the cutscene: {if ok then "NoGround" else landing}`)
		finish()
		return
	end
	Workspace:SetAttribute(ATTRIBUTES.LANDING_CFRAME, landing.frame)
	Workspace:SetAttribute(ATTRIBUTES.WRECK_YAW, landing.wreckYaw)
	-- Copied before Pending, so clients can build the crew while they get ready.
	syncCrewSafely()
	publish(STATES.PENDING)
	task.spawn(runIntro, current)
end

-- Fires when the intro ends, with whether the crew skipped it. It does not fire on a
-- run where the intro doesn't play.
function RunIntroSystem.OnFinished(callback: (boolean) -> ()): RBXScriptConnection
	return finished.Event:Connect(callback)
end

function RunIntroSystem.IsFinished(): boolean
	return state ~= STATES.PENDING and state ~= STATES.PLAYING and state ~= STATES.IDLE
end

function RunIntroSystem.GetLatestSeconds(): number
	return Timeline.GetLatestSeconds()
end

function RunIntroSystem.IsPlaying(): boolean
	return state == STATES.PLAYING
end

-- Same path as an all-crew skip, without the votes.
-- Studio fast mode, or a dev run the dev panel started (docs/specs/dev-panel.md). Fast mode's
-- timing changes stay on isStudioFastMode(); this is only who may call the Studio helpers.
function RunIntroSystem.StudioSkip(): boolean
	return DevAccess.CanUseDebugHelpers() and applySkip()
end

local function handleRequest(player: Player, action: any)
	local now = Workspace:GetServerTimeNow()
	if RequestRules.IsTooSoon(now, lastRequestAt[player], CONFIG.REQUEST_MIN_INTERVAL_SECONDS) then
		return
	end
	lastRequestAt[player] = now
	local current = plan
	local resolved = RequestRules.Resolve({
		action = action,
		state = state,
		now = now,
		startAt = if current then current.startAt else nil,
		fadeOutAt = if current then current.fadeOutAt else nil,
		eligible = isRequired(player),
		alreadyReady = readyByUserId[player.UserId] == true,
		alreadySkipped = skipByUserId[player.UserId] == true,
		skipEnabledAfterSeconds = CONFIG.SKIP_ENABLED_AFTER_SECONDS,
	})
	if resolved == "Ready" then
		readyByUserId[player.UserId] = true
	elseif resolved == "Skip" then
		skipByUserId[player.UserId] = true
		refreshSkip()
	end
end

function RunIntroSystem.Init()
	Workspace:SetAttribute(ATTRIBUTES.SKIP_COUNT, 0)
	Workspace:SetAttribute(ATTRIBUTES.SKIP_NEEDED, 0)
	Workspace:SetAttribute(ATTRIBUTES.CREW_COUNT, 1)
	publish(STATES.IDLE)
	Network.Packets.RunIntroRequest.listen(function(action: number, player: Player?)
		if player ~= nil then
			handleRequest(player, action)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastRequestAt[player] = nil
	end)
	RunState.OnStateChanged(function(runState)
		if (runState == "Won" or runState == "Lost") and (state == STATES.PENDING or state == STATES.PLAYING) then
			generation += 1
			plan = nil
			publish(STATES.OFF)
			RunState.SetCinematicActive(false)
			clearCrewModels()
		end
	end)
end

return RunIntroSystem
