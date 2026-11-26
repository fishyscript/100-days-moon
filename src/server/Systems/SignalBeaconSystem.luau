--!strict

-- Signal Beacon (docs/specs/exploration-content.md, phase 1 "Signal Beacon";
-- docs/systems/SignalBeaconSystem.md).
--
-- A mast stands beside each Crashed Cargo Lander site, spawned at run time (outside the world
-- manifest, so world digests don't change) once its site is shown. A crew member holds its prompt
-- for 1 s to switch it on; the crew then keeps someone within 30 studs for 45 s while two Sword
-- Aliens and a Sapper attack the mast through EnemySystem's objective targets. Success pays the
-- party, marks the nearest unvisited site with a beam and queues a supply pod for the next day
-- change. Leaving the ring past the grace or losing the mast puts it on a 60 s cooldown.
-- A finished mast's ring becomes an air zone for the rest of the run: Oxygen refills players inside
-- it, and its column stays up (docs/specs/beacon-oxygen-zone.md).
--
-- No remote: the server-owned prompt as on supply caches, and replicated state under
-- Workspace.Runtime.SignalBeacons that SignalBeaconController reads. Rules:
-- Shared.Modules.SignalBeaconRules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local SignalBeaconRules = require(ReplicatedStorage.Shared.Modules.SignalBeaconRules)
local SignalBeaconModelFactory = require(script.Parent.Parent.Modules.SignalBeaconModelFactory)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local LootCacheSystem = require(script.Parent.LootCacheSystem)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local Oxygen = require(script.Parent.Oxygen)
local POIEncounterSystem = require(script.Parent.POIEncounterSystem)
local RaidDirector = require(script.Parent.RaidDirector)
local RunCurrencySystem = require(script.Parent.RunCurrencySystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type State = SignalBeaconRules.State
type Outcome = SignalBeaconRules.Outcome

type Site = {
	id: string,
	poiId: string,
	model: Model,
	placementRoot: BasePart,
	requiredLevel: number,
}

type Mast = {
	site: Site,
	model: Model?,
	promptAnchor: Attachment?,
	prompt: ProximityPrompt?,
	-- The mast's grounded base and frame (site yaw), set when it spawns.
	position: Vector3,
	frame: CFrame,
	state: State,
	hold: SignalBeaconRules.Hold,
	cooldownEndsAt: number,
	activatedAt: number,
	activator: Player?,
	objective: EnemySystem.Objective?,
	spawned: { [number]: boolean },
	usedOffsets: { [number]: boolean },
	connections: { RBXScriptConnection },
}

local CONFIG = GameConfig.BEACON
local HOLD: SignalBeaconRules.HoldConfig = CONFIG.HOLD
local PROMPT = CONFIG.PROMPT
local MAST = CONFIG.MAST
local ATTACKERS = CONFIG.ATTACKERS
local REWARD = CONFIG.REWARD
local AIR_ZONE = CONFIG.AIR_ZONE
local POD = CONFIG.POD
local STATE = CONFIG.STATE
local TEXT = CONFIG.TEXT
local NOTICE = CONFIG.NOTICE
local MODEL = CONFIG.MODEL
local MAP = GameConfig.MAP_GENERATION
local GENERATOR_HALF_WIDTH = math.max(GameConfig.GENERATOR.COLLISION.SIZE.X, GameConfig.GENERATOR.COLLISION.SIZE.Z) / 2
local BAND_READY_ATTRIBUTE = "WorldBandReady"

local SignalBeaconSystem = {
	-- After POIEncounterSystem and LootCacheSystem (90) and MeteorShowerSystem (102); before the
	-- Studio debug hook (120), which calls it.
	Priority = 104,
}

local initialized = false
local stateFolder: Folder? = nil
local sites: { Site } = {}
local masts: { Mast } = {}
local marks: { [string]: Folder } = {}
-- Finished beacons' air zones by site id: the published Air_ Folder (the zone itself is Oxygen's).
local airFolders: { [string]: Folder } = {}
local lastTriggerAt: { [Player]: number } = {}
-- Bumped whenever the run state changes, so delayed work from an old run does nothing.
local runEpoch = 0
local attemptSerial = 0
local podSerial = 0
local pendingPods = 0
local completedCount = 0
local templateResolved = false
local templateModel: Model? = nil
local logCustom: ((Player, string, number, { string }?) -> ())? = nil
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string): ()
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[SignalBeaconSystem] {message}`)
end

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function setAttribute(instance: Instance?, name: string, value: any): ()
	if instance ~= nil and instance:GetAttribute(name) ~= value then
		instance:SetAttribute(name, value)
	end
end

local function setStatus(name: string, value: any): ()
	setAttribute(stateFolder, name, value)
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function getCharacters(): { Instance }
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	return characters
end

local function getRuntime(): Instance
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime == nil then
		local created = Instance.new("Folder")
		created.Name = "Runtime"
		created.Parent = Workspace
		runtime = created
	end
	return runtime :: Instance
end

local function raycastDown(position: Vector3, exclude: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return Workspace:Raycast(
		position + Vector3.yAxis * CONFIG.GROUND_RAY_UP_STUDS,
		-Vector3.yAxis * (CONFIG.GROUND_RAY_UP_STUDS + CONFIG.GROUND_RAY_DOWN_STUDS),
		params
	)
end

-- No colliding part (a player, an alien, a crate) in a box of `size` standing on `ground`.
local function isClear(ground: Vector3, size: Vector3): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- The flat ground plates are under every spawn; only things standing on them block it.
	params.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion({})
	params.RespectCanCollide = true
	local center = ground + Vector3.yAxis * (size.Y / 2 + ATTACKERS.CLEARANCE_LIFT_STUDS)
	return #Workspace:GetPartBoundsInBox(CFrame.new(center), size, params) == 0
end

local function isReachable(site: Site): boolean
	return ShieldGenerator.GetLevel() >= site.requiredLevel and MapGenerationSystem.IsLevelReady(site.requiredLevel)
end

local function getActiveMast(): Mast?
	for _, mast in masts do
		if mast.state == "Active" then
			return mast
		end
	end
	return nil
end

local function getSecondsSince(startedAt: number): number
	return math.max(0, os.clock() - startedAt)
end

-- Text and kind to every crew member, then a bumped revision (the meteor notices' pattern).
local function sendNotice(player: Player, text: string, kind: string): ()
	if text == "" or player.Parent ~= Players then
		return
	end
	local revision = player:GetAttribute(NOTICE.REVISION_ATTRIBUTE_NAME)
	player:SetAttribute(NOTICE.TEXT_ATTRIBUTE_NAME, text)
	player:SetAttribute(NOTICE.KIND_ATTRIBUTE_NAME, kind)
	player:SetAttribute(NOTICE.REVISION_ATTRIBUTE_NAME, if type(revision) == "number" then revision + 1 else 1)
end

local function noticeCrew(text: string, kind: string): ()
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			sendNotice(player, text, kind)
		end
	end
end

local function findReporter(preferred: Player?): Player?
	if preferred ~= nil and preferred.Parent == Players and RunState.IsParticipant(preferred) then
		return preferred
	end
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			return player
		end
	end
	return nil
end

local function logEvent(eventName: string, preferred: Player?, value: number, fields: { string }): ()
	local log = logCustom
	local reporter = findReporter(preferred)
	if log ~= nil and reporter ~= nil then
		log(reporter, eventName, value, fields)
	end
end

local function getPartySizeBucket(): string
	return AnalyticsBuckets.PartySize(RunState.GetOriginalCrewSize() or RunState.GetParticipantCount())
end

-- The installed template when valid (warned once when it is missing or broken), else the
-- placeholder, built once.
local function getTemplate(): Model
	if not templateResolved then
		templateResolved = true
		local installed, reason = SignalBeaconModelFactory.FindTemplate()
		if installed ~= nil then
			templateModel = installed
		else
			warnOnce("Template", `Using the placeholder mast: {reason}`)
			templateModel = SignalBeaconModelFactory.Build()
		end
	end
	return templateModel :: Model
end

local function publishMast(mast: Mast): ()
	local model = mast.model
	if model == nil then
		return
	end
	setAttribute(model, STATE.STATE_ATTRIBUTE, mast.state)
	setAttribute(
		model,
		STATE.PROGRESS_ATTRIBUTE,
		SignalBeaconRules.QuantizeRatio(
			SignalBeaconRules.GetProgressRatio(mast.hold, HOLD.SECONDS),
			STATE.PROGRESS_STEP
		)
	)
	setAttribute(model, STATE.HEALTH_ATTRIBUTE, math.ceil(mast.hold.health))
	setAttribute(model, STATE.MAX_HEALTH_ATTRIBUTE, mast.hold.maxHealth)
	setAttribute(model, STATE.COOLDOWN_ENDS_AT_ATTRIBUTE, if mast.state == "Cooldown" then mast.cooldownEndsAt else nil)
end

local function refreshPrompt(mast: Mast, otherActive: boolean): ()
	local prompt = mast.prompt
	if prompt == nil then
		return
	end
	local enabled =
		SignalBeaconRules.IsPromptEnabled(RunState.IsActive(), mast.state, isReachable(mast.site), otherActive)
	if prompt.Enabled ~= enabled then
		prompt.Enabled = enabled
	end
end

local function refreshPrompts(): ()
	local active = getActiveMast()
	for _, mast in masts do
		refreshPrompt(mast, active ~= nil and active ~= mast)
	end
end

local function publishStatus(): ()
	local active = getActiveMast()
	local count = 0
	for _, mast in masts do
		if mast.model ~= nil then
			count += 1
		end
	end
	setStatus(STATE.ACTIVE_SITE_ATTRIBUTE, if active then active.site.id else "")
	setStatus(STATE.COMPLETED_ATTRIBUTE, completedCount)
	setStatus(STATE.PENDING_PODS_ATTRIBUTE, pendingPods)
	setStatus(STATE.MAST_COUNT_ATTRIBUTE, count)
	local airCount = 0
	for _ in airFolders do
		airCount += 1
	end
	setStatus(STATE.AIR_ZONES_ATTRIBUTE, airCount)
end

local function endObjective(mast: Mast): ()
	local objective = mast.objective
	mast.objective = nil
	if objective ~= nil then
		EnemySystem.EndObjective(objective.id)
	end
end

local function logResult(mast: Mast, result: string): ()
	local day = DayCycle.GetCurrentDay()
	logEvent(AnalyticsConfig.EVENTS.BeaconResult, mast.activator, math.floor(getSecondsSince(mast.activatedAt) + 0.5), {
		result,
		AnalyticsBuckets.DayBand(day),
		getPartySizeBucket(),
	})
end

local function applyEvent(mast: Mast, event: SignalBeaconRules.Event): ()
	mast.state = SignalBeaconRules.Transition(mast.state, event)
	if mast.state == "Dormant" then
		mast.hold = SignalBeaconRules.NewHold(MAST.MAX_HEALTH)
		mast.activator = nil
	end
end

local function setDormant(mast: Mast): ()
	applyEvent(mast, "CooldownOver")
	publishMast(mast)
end

-- Drops the mast's model and any attempt. A run reset clears its state; a model removed by
-- anything else keeps Done (it can never pay twice) and Cooldown, and an attempt in progress ends
-- as Interrupted.
local function releaseMast(mast: Mast, event: "Reset" | "Interrupted"): ()
	if mast.state == "Active" then
		logResult(mast, "Interrupted")
	end
	endObjective(mast)
	for _, connection in mast.connections do
		connection:Disconnect()
	end
	table.clear(mast.connections)
	local model = mast.model
	mast.model = nil
	mast.prompt = nil
	mast.promptAnchor = nil
	applyEvent(mast, event)
	if model ~= nil then
		model:Destroy()
	end
end

local onTriggered: (Mast, Player) -> ()

local function spawnMast(mast: Mast): boolean
	local folder = stateFolder
	if folder == nil or mast.model ~= nil then
		return false
	end
	local site = mast.site
	local source = getTemplate()
	local clone = source:Clone()
	local root = clone.PrimaryPart
	local anchor = clone:FindFirstChild(MODEL.PROMPT_ANCHOR_NAME, true)
	if root == nil or anchor == nil or not anchor:IsA("Attachment") then
		clone:Destroy()
		warnOnce("Clone", "The mast template lost its Root or PromptAnchor when cloned")
		return false
	end
	local _, yaw, _ = site.placementRoot.CFrame:ToOrientation()
	local siteFrame = CFrame.new(site.placementRoot.Position) * CFrame.Angles(0, yaw, 0)
	local flat = siteFrame * CONFIG.MAST_LOCAL_OFFSET
	local exclude = getCharacters()
	table.insert(exclude, getRuntime())
	table.insert(exclude, site.model)
	table.insert(exclude, clone)
	local hit = raycastDown(flat, exclude)
	local ground = if hit ~= nil and isFinite(hit.Position.Y)
		then hit.Position
		else Vector3.new(flat.X, site.placementRoot.Position.Y, flat.Z)
	local frame = CFrame.new(ground) * CFrame.Angles(0, yaw + math.rad(CONFIG.MAST_LOCAL_YAW_DEGREES), 0)
	clone:PivotTo(frame * root.CFrame:ToObjectSpace(clone:GetPivot()))
	clone.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	clone.Name = `{STATE.MAST_PREFIX}{site.id}`
	clone:SetAttribute(STATE.SITE_ATTRIBUTE, site.id)
	clone:SetAttribute(STATE.RING_RADIUS_ATTRIBUTE, HOLD.RING_RADIUS_STUDS)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = PROMPT.ACTION_TEXT
	prompt.ObjectText = PROMPT.OBJECT_TEXT
	prompt.HoldDuration = PROMPT.HOLD_SECONDS
	prompt.MaxActivationDistance = PROMPT.MAX_DISTANCE_STUDS
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = PROMPT.KEYBOARD_KEY
	prompt.GamepadKeyCode = PROMPT.GAMEPAD_KEY
	prompt.Enabled = false
	prompt.Parent = anchor

	mast.model = clone
	mast.promptAnchor = anchor
	mast.prompt = prompt
	mast.position = ground
	mast.frame = frame
	-- A respawned mast keeps its state (Done stays done, a cooldown keeps counting).
	publishMast(mast)
	table.insert(
		mast.connections,
		prompt.Triggered:Connect(function(player: Player): ()
			onTriggered(mast, player)
		end)
	)
	table.insert(
		mast.connections,
		clone.Destroying:Connect(function(): ()
			if mast.model == clone then
				-- Removed from outside this system: the attempt is interrupted; the tick spawns a
				-- new mast in the same state.
				mast.model = nil
				releaseMast(mast, "Interrupted")
			end
		end)
	)
	clone.Parent = folder
	return true
end

-- A spawn point for an attacker: open terrain (not a crate or the lander), flat enough, with
-- room to stand. Nil when this offset can't be used now.
local function findSpawnCFrame(mast: Mast, offsetIndex: number): CFrame?
	local offset: Vector3 = ATTACKERS.OFFSETS[offsetIndex]
	local flat = mast.frame * Vector3.new(offset.X, 0, offset.Z)
	local exclude = getCharacters()
	table.insert(exclude, getRuntime())
	local hit = raycastDown(flat, exclude)
	if
		hit == nil
		or not GroundQuery.IsGround(hit.Instance)
		or hit.Normal.Y < ATTACKERS.MIN_GROUND_NORMAL_Y
		or not isFinite(hit.Position.Y)
		or not isClear(hit.Position, ATTACKERS.CLEARANCE_SIZE)
	then
		return nil
	end
	local position = hit.Position + Vector3.yAxis * ATTACKERS.SPAWN_LIFT_STUDS
	local facing = Vector3.new(mast.position.X, position.Y, mast.position.Z)
	return if (facing - position).Magnitude > 1e-3 then CFrame.lookAt(position, facing) else CFrame.new(position)
end

local function countBeaconEnemies(): number
	local count = 0
	for _, mast in masts do
		local objective = mast.objective
		if objective ~= nil then
			count += EnemySystem.CountObjectiveLiving(objective.id)
		end
	end
	return count
end

local function trySpawnAttacker(mast: Mast, index: number): ()
	local objective = mast.objective
	if objective == nil then
		return
	end
	if countBeaconEnemies() >= ATTACKERS.ENEMY_BUDGET or not EnemySystem.HasLivingCapacity(1) then
		setStatus(STATE.LAST_REASON_ATTRIBUTE, "SpawnDeferred:Capacity")
		return
	end
	local spawn: SignalBeaconRules.SpawnSpec = ATTACKERS.SPAWNS[index]
	for _, offsetIndex in SignalBeaconRules.GetOffsetOrder(#ATTACKERS.OFFSETS, spawn.firstOffset) do
		if mast.usedOffsets[offsetIndex] then
			continue
		end
		local spawnCFrame = findSpawnCFrame(mast, offsetIndex)
		if spawnCFrame == nil then
			continue
		end
		local ok, result = xpcall(function(): Model?
			return EnemySystem.Spawn(spawn.enemyType, spawnCFrame, {
				sourceId = `Beacon/{mast.site.id}`,
				objective = objective,
			})
		end, debug.traceback)
		if not ok then
			-- A programming error, not a full map: give up on this attacker.
			mast.spawned[index] = true
			warn(`[SignalBeaconSystem] Could not spawn {spawn.enemyType}:\n{tostring(result)}`)
		elseif result ~= nil then
			mast.spawned[index] = true
			mast.usedOffsets[offsetIndex] = true
			setStatus(STATE.LAST_REASON_ATTRIBUTE, `Spawned:{spawn.enemyType}:Offset{offsetIndex}`)
		end
		return
	end
	setStatus(STATE.LAST_REASON_ATTRIBUTE, `SpawnBlocked:{spawn.enemyType}`)
end

local function onStrike(mast: Mast, objectiveId: string, enemyType: string): ()
	local objective = mast.objective
	if mast.state ~= "Active" or objective == nil or objective.id ~= objectiveId then
		return
	end
	mast.hold = SignalBeaconRules.ApplyDamage(mast.hold, MAST.STRIKE_DAMAGE[enemyType] or 0)
	-- Published at once, so the client's hit cue and bar move with the strike; the next hold step
	-- ends the attempt if the mast is gone.
	publishMast(mast)
end

local function activate(mast: Mast, player: Player?): ()
	attemptSerial += 1
	local objectiveId = `Beacon/{mast.site.id}/{attemptSerial}`
	applyEvent(mast, "Activate")
	mast.hold = SignalBeaconRules.NewHold(MAST.MAX_HEALTH)
	mast.activatedAt = os.clock()
	mast.activator = player
	mast.spawned = {}
	mast.usedOffsets = {}
	mast.objective = {
		id = objectiveId,
		position = mast.position,
		hitRadius = MAST.HIT_RADIUS_STUDS,
		model = mast.model,
		playerAggroRadius = ATTACKERS.PLAYER_AGGRO_RADIUS_STUDS,
		playerLeashRadius = ATTACKERS.PLAYER_LEASH_RADIUS_STUDS,
		playerAnchorRadius = ATTACKERS.PLAYER_ANCHOR_RADIUS_STUDS,
		onStrike = function(enemyType: string): ()
			onStrike(mast, objectiveId, enemyType)
		end,
	}
	publishMast(mast)
	refreshPrompts()
	publishStatus()
	setStatus(STATE.STATUS_ATTRIBUTE, `Active:{mast.site.id}`)
	noticeCrew(string.format(TEXT.SWITCHED_ON, HOLD.SECONDS), "Tip")
	local day = DayCycle.GetCurrentDay()
	logEvent(AnalyticsConfig.EVENTS.BeaconStarted, player, day, {
		AnalyticsBuckets.DayBand(day),
		getPartySizeBucket(),
	})
end

local function collectSiteCandidates(): { SignalBeaconRules.SiteCandidate }
	local candidates: { SignalBeaconRules.SiteCandidate } = {}
	for _, site in sites do
		local position = site.placementRoot.Position
		table.insert(candidates, {
			id = site.id,
			x = position.X,
			z = position.Z,
			visited = POIEncounterSystem.HasVisited(site.id),
			reachable = isReachable(site),
			marked = if marks[site.id] then true else false,
		})
	end
	return candidates
end

local function markSite(site: Site): ()
	local folder = stateFolder
	if folder == nil or marks[site.id] then
		return
	end
	local mark = Instance.new("Folder")
	mark.Name = `{STATE.MARK_PREFIX}{site.id}`
	mark:SetAttribute(STATE.POSITION_ATTRIBUTE, site.placementRoot.Position)
	mark:SetAttribute(STATE.SITE_ID_ATTRIBUTE, site.id)
	mark.Parent = folder
	marks[site.id] = mark
end

-- The nearest unvisited, reachable site other than this lander gets a beam. Returns its id.
local function markNearestSite(mast: Mast): string?
	local chosen =
		SignalBeaconRules.ChooseSiteToMark(mast.position.X, mast.position.Z, collectSiteCandidates(), mast.site.id)
	if chosen == nil then
		return nil
	end
	for _, site in sites do
		if site.id == chosen then
			markSite(site)
			return chosen
		end
	end
	return nil
end

-- The finished mast's air zone: Oxygen refills inside it for the rest of the run, and the Air_
-- Folder (not streamed) tells every client where to draw the column and ring, even before the
-- mast streams in. Once per site per run.
local function openAirZone(mast: Mast): ()
	local folder = stateFolder
	local siteId = mast.site.id
	if folder == nil or airFolders[siteId] then
		return
	end
	local zone = SignalBeaconRules.BuildAirZone(mast.position, AIR_ZONE)
	if not Oxygen.SetAirZone(`{AIR_ZONE.ZONE_ID_PREFIX}{siteId}`, zone) then
		return
	end
	local model = mast.model
	local origin = if model ~= nil then model:FindFirstChild(MODEL.BEAM_ORIGIN_NAME, true) else nil
	local beamOrigin = if origin ~= nil and origin:IsA("Attachment")
		then origin.WorldPosition
		else mast.position + Vector3.yAxis * AIR_ZONE.FALLBACK_BEAM_HEIGHT_STUDS
	local air = Instance.new("Folder")
	air.Name = `{STATE.AIR_PREFIX}{siteId}`
	air:SetAttribute(STATE.POSITION_ATTRIBUTE, mast.position)
	air:SetAttribute(STATE.BEAM_ORIGIN_ATTRIBUTE, beamOrigin)
	air:SetAttribute(STATE.RADIUS_ATTRIBUTE, AIR_ZONE.RADIUS_STUDS)
	air:SetAttribute(STATE.SITE_ID_ATTRIBUTE, siteId)
	air:SetAttribute(STATE.OPENED_AT_ATTRIBUTE, Workspace:GetServerTimeNow())
	air.Parent = folder
	airFolders[siteId] = air
end

local function succeed(mast: Mast): string?
	applyEvent(mast, "Success")
	mast.hold.progressSeconds = HOLD.SECONDS
	endObjective(mast)
	publishMast(mast)
	-- Shares first: each crew member's notice names what they get.
	local shares: { [Player]: number } = {}
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			shares[player] = RunCurrencySystem.GetPartyShare(player, REWARD.COINS)
		end
	end
	RunCurrencySystem.AwardParty(REWARD.COINS)
	local marked = markNearestSite(mast)
	pendingPods += 1
	completedCount += 1
	-- After the rewards, so nothing here can cost the crew a reward the Done state already locked in.
	openAirZone(mast)
	local text = if marked ~= nil then TEXT.SIGNAL_SENT else TEXT.NO_SITE
	for player, share in shares do
		sendNotice(player, string.format(text, share), "Good")
	end
	logResult(mast, "Success")
	refreshPrompts()
	publishStatus()
	setStatus(STATE.STATUS_ATTRIBUTE, `Done:{mast.site.id}`)
	setStatus(STATE.LAST_REASON_ATTRIBUTE, `Success:Marked={marked or "None"}`)
	return marked
end

local function fail(mast: Mast, reason: "LeftRing" | "MastDestroyed"): ()
	applyEvent(mast, reason)
	mast.cooldownEndsAt = Workspace:GetServerTimeNow() + HOLD.COOLDOWN_SECONDS
	endObjective(mast)
	publishMast(mast)
	noticeCrew(string.format(TEXT.LOST, HOLD.COOLDOWN_SECONDS), "Problem")
	logResult(mast, reason)
	refreshPrompts()
	publishStatus()
	setStatus(STATE.STATUS_ATTRIBUTE, `Cooldown:{mast.site.id}`)
	setStatus(STATE.LAST_REASON_ATTRIBUTE, `Lost:{reason}`)
end

local function isAnyoneInside(mast: Mast): boolean
	for _, player in Players:GetPlayers() do
		local root = getRoot(player)
		if
			root ~= nil
			and RunState.IsPlayerAliveInRun(player)
			and SignalBeaconRules.IsInsideRing(
				mast.position,
				root.Position,
				HOLD.RING_RADIUS_STUDS,
				HOLD.RING_HEIGHT_TOLERANCE_STUDS
			)
		then
			return true
		end
	end
	return false
end

local function stepActive(mast: Mast, seconds: number): ()
	local objective = mast.objective
	if objective == nil then
		return
	end
	for _, index in SignalBeaconRules.GetDueSpawns(getSecondsSince(mast.activatedAt), ATTACKERS.SPAWNS, mast.spawned) do
		trySpawnAttacker(mast, index)
	end
	for enemyType, perSecond in MAST.DRAIN_PER_SECOND do
		local latched = EnemySystem.CountObjectiveLatched(objective.id, enemyType)
		mast.hold = SignalBeaconRules.ApplyDrain(mast.hold, latched, perSecond, seconds)
	end
	local nextHold, outcome = SignalBeaconRules.StepHold(mast.hold, seconds, isAnyoneInside(mast), HOLD)
	mast.hold = nextHold
	if outcome == "Success" then
		succeed(mast)
	elseif outcome == "LeftRing" or outcome == "MastDestroyed" then
		fail(mast, outcome)
	else
		publishMast(mast)
	end
end

-- Server-side checks for a prompt trigger, in the supply cache's order: still here, may act, no
-- cinematic, state and reachability, cooldown, a living character in range. The claim (state
-- Active) happens before anything that could yield.
onTriggered = function(mast: Mast, player: Player): ()
	local prompt = mast.prompt
	local anchor = mast.promptAnchor
	if
		player.Parent ~= Players
		or not RunState.IsParticipant(player)
		or prompt == nil
		or prompt.Parent == nil
		or not prompt.Enabled
		or anchor == nil
	then
		return
	end
	local now = os.clock()
	local previous = lastTriggerAt[player]
	local cooledDown = previous == nil or now - previous >= PROMPT.TRIGGER_COOLDOWN_SECONDS
	lastTriggerAt[player] = now
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = getRoot(player)
	local active = getActiveMast()
	local refusal = SignalBeaconRules.GetActivationRefusal({
		runActive = RunState.IsActive(),
		state = mast.state,
		reachable = isReachable(mast.site),
		otherActive = active ~= nil and active ~= mast,
		cinematic = RunState.IsCinematicActive(),
		canAct = RunState.CanPlayerAct(player),
		alive = humanoid ~= nil and humanoid.Health > 0 and root ~= nil,
		distance = if root then (root.Position - anchor.WorldPosition).Magnitude else math.huge,
		maxDistance = PROMPT.MAX_DISTANCE_STUDS + PROMPT.DISTANCE_PADDING_STUDS,
		cooledDown = cooledDown,
	})
	if refusal ~= nil then
		setStatus(STATE.LAST_REASON_ATTRIBUTE, `Refused:{refusal}`)
		return
	end
	activate(mast, player)
end

-- Supply pods --------------------------------------------------------------------------------

local function findPodSpot(serial: number): Vector3?
	local center = ShieldGenerator.GetShieldCenter()
	local exclude = getCharacters()
	table.insert(exclude, getRuntime())
	for _, spot in SignalBeaconRules.GetPodCandidates(center, POD, serial, GENERATOR_HALF_WIDTH) do
		local hit = raycastDown(spot, exclude)
		if
			hit ~= nil
			and hit.Normal.Y >= POD.MIN_GROUND_NORMAL_Y
			and isFinite(hit.Position.Y)
			and isClear(hit.Position, POD.CLEARANCE_SIZE)
		then
			return hit.Position
		end
	end
	return nil
end

local landPod: (epoch: number, attempt: number) -> ()

local function requeuePod(reason: string): ()
	pendingPods += 1
	publishStatus()
	setStatus(STATE.LAST_REASON_ATTRIBUTE, reason)
end

local function spawnPodCache(epoch: number, position: Vector3, serial: number, facing: Vector3, attempt: number): ()
	if epoch ~= runEpoch or not RunState.IsActive() then
		return
	end
	-- Someone may have walked onto the spot during the fall: pick another one (a fresh streak).
	if not isClear(position, POD.CLEARANCE_SIZE) then
		if attempt < POD.MAX_RELANDS then
			landPod(epoch, attempt + 1)
		else
			requeuePod("PodSpotTaken")
		end
		return
	end
	-- LootCacheSystem only reads the socket's position and yaw; it is never parented.
	local socket = Instance.new("Part")
	socket.CFrame = CFrame.lookAt(position, position + facing)
	local root = LootCacheSystem.Spawn(POD.CACHE_ID, socket, {
		poiInstanceId = `{POD.CONTEXT_PREFIX}{serial}`,
		socketName = POD.SOCKET_NAME,
	})
	socket:Destroy()
	if root == nil then
		-- Still owed: it tries again at the next day change.
		warnOnce("PodCache", "A supply pod could not be placed (supply caches disabled?); it waits for the next day")
		requeuePod("PodRefused")
		return
	end
	root:SetAttribute(POD.LANDED_AT_ATTRIBUTE, Workspace:GetServerTimeNow())
	noticeCrew(TEXT.POD_LANDED, "Good")
	setStatus(STATE.LAST_REASON_ATTRIBUTE, `PodLanded:{serial}`)
end

-- One pod: a spot at camp, the incoming Folder (clients start the streak), then the cache when it
-- lands. With no spot, it stays owed for the next day change.
landPod = function(epoch: number, attempt: number): ()
	local folder = stateFolder
	if folder == nil or epoch ~= runEpoch then
		return
	end
	podSerial += 1
	local serial = podSerial
	local position = findPodSpot(serial)
	if position == nil then
		requeuePod("PodNoSpot")
		return
	end
	local center = ShieldGenerator.GetShieldCenter()
	local toward = Vector3.new(center.X - position.X, 0, center.Z - position.Z)
	local facing = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zAxis
	local landAt = Workspace:GetServerTimeNow() + POD.FALL_SECONDS
	local incoming = Instance.new("Folder")
	incoming.Name = `{STATE.POD_PREFIX}{serial}`
	incoming:SetAttribute(STATE.POSITION_ATTRIBUTE, position)
	incoming:SetAttribute(STATE.LAND_AT_ATTRIBUTE, landAt)
	incoming:SetAttribute(STATE.FACING_ATTRIBUTE, facing)
	incoming.Parent = folder
	task.delay(POD.FALL_SECONDS, function(): ()
		spawnPodCache(epoch, position, serial, facing, attempt)
		task.delay(STATE.POD_CLEANUP_SECONDS, function(): ()
			incoming:Destroy()
		end)
	end)
end

-- After the day banner and any cinematic (bounded), the owed pods land one after another.
local function landPods(epoch: number, count: number): ()
	local waited = 0
	while
		epoch == runEpoch
		and waited < POD.MAX_WAIT_SECONDS
		and (RunState.IsCinematicActive() or Workspace:GetServerTimeNow() < DayCycle.GetPresentationEndsAt())
	do
		task.wait(POD.WAIT_RETRY_SECONDS)
		waited += POD.WAIT_RETRY_SECONDS
	end
	for index = 1, count do
		if epoch ~= runEpoch or not RunState.IsActive() then
			return
		end
		landPod(epoch, 0)
		if index < count then
			task.wait(POD.SPACING_SECONDS)
		end
	end
	publishStatus()
end

-- A RaidDirector listener: it must not yield, so the landing is deferred.
local function onDayChangeRecorded(_record: RaidDirector.DayChangeRecord): ()
	if not initialized or not RunState.IsActive() or pendingPods <= 0 then
		return
	end
	local count = pendingPods
	pendingPods = 0
	publishStatus()
	task.defer(landPods, runEpoch, count)
end

-- Run lifecycle ------------------------------------------------------------------------------

local function refreshMarks(): ()
	for siteId, mark in marks do
		if SignalBeaconRules.ShouldClearMark(POIEncounterSystem.HasVisited(siteId), REWARD.CLEAR_BEAM_ON_VISIT) then
			marks[siteId] = nil
			mark:Destroy()
		end
	end
end

local function resetRun(): ()
	runEpoch += 1
	for _, mast in masts do
		releaseMast(mast, "Reset")
	end
	for _, mark in marks do
		mark:Destroy()
	end
	table.clear(marks)
	-- Oxygen also clears every zone on a run state change; this keeps the two in step regardless.
	for siteId, air in airFolders do
		Oxygen.SetAirZone(`{AIR_ZONE.ZONE_ID_PREFIX}{siteId}`, nil)
		air:Destroy()
	end
	table.clear(airFolders)
	table.clear(lastTriggerAt)
	pendingPods = 0
	completedCount = 0
	local folder = stateFolder
	if folder then
		folder:ClearAllChildren()
	end
	publishStatus()
	setStatus(STATE.STATUS_ATTRIBUTE, "Idle")
	setStatus(STATE.LAST_REASON_ATTRIBUTE, "")
end

local function tick(seconds: number): ()
	if not RunState.IsActive() then
		return
	end
	for _, mast in masts do
		if mast.model == nil and mast.site.model:GetAttribute(BAND_READY_ATTRIBUTE) == true then
			spawnMast(mast)
		end
		if mast.model == nil then
			continue
		end
		if mast.state == "Active" then
			stepActive(mast, seconds)
		elseif
			mast.state == "Cooldown"
			and SignalBeaconRules.IsCooldownOver(mast.cooldownEndsAt, Workspace:GetServerTimeNow())
		then
			setDormant(mast)
		end
	end
	refreshPrompts()
	refreshMarks()
	publishStatus()
end

local function bindSites(): ()
	local gameMap = Workspace:FindFirstChild("GameMap")
	local generated = if gameMap then gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME) else nil
	local folder = if generated then generated:FindFirstChild(MAP.POI_RUNTIME_FOLDER_NAME) else nil
	if folder == nil then
		warnOnce("Sites", "No generated POI folder; no masts this server")
		return
	end
	for _, child in folder:GetChildren() do
		local instanceId = child:GetAttribute("POIInstanceId")
		local poiId = child:GetAttribute("POIId")
		local level = child:GetAttribute("RequiredGeneratorLevel")
		local placementRoot = child:FindFirstChild(MAP.ASSETS.PLACEMENT_ROOT_NAME)
		if
			not child:IsA("Model")
			or type(instanceId) ~= "string"
			or instanceId == ""
			or type(poiId) ~= "string"
			or not isFinite(level)
			or placementRoot == nil
			or not placementRoot:IsA("BasePart")
		then
			continue
		end
		local site: Site = {
			id = instanceId,
			poiId = poiId,
			model = child,
			placementRoot = placementRoot,
			requiredLevel = level,
		}
		table.insert(sites, site)
	end
	table.sort(sites, function(a: Site, b: Site): boolean
		return a.id < b.id
	end)
	for _, site in sites do
		if site.poiId == CONFIG.HOST_POI_ID then
			table.insert(masts, {
				site = site,
				model = nil,
				promptAnchor = nil,
				prompt = nil,
				position = site.placementRoot.Position,
				frame = site.placementRoot.CFrame,
				state = "Dormant",
				hold = SignalBeaconRules.NewHold(MAST.MAX_HEALTH),
				cooldownEndsAt = 0,
				activatedAt = 0,
				activator = nil,
				objective = nil,
				spawned = {},
				usedOffsets = {},
				connections = {},
			})
		end
	end
end

-- Studio debug hook ---------------------------------------------------------------------------

-- `StartBeacon`: the mast nearest to `player`, spawned now if its site isn't shown yet, switched on
-- without the reachability and range checks, with the player stood inside the ring.
-- Studio fast mode, or a dev run the dev panel started (docs/specs/dev-panel.md). Fast mode's
-- timing changes stay on isStudioFastMode(); this is only who may call the Studio helpers.
function SignalBeaconSystem.StudioStartBeacon(player: Player): (boolean, string)
	if not DevAccess.CanUseDebugHelpers() then
		return false, "Gate"
	elseif not initialized then
		return false, "NotInitialized"
	elseif not RunState.IsActive() then
		return false, "RunNotActive"
	end
	local root = getRoot(player)
	if root == nil then
		return false, "NoCharacter"
	end
	local nearest: Mast? = nil
	local nearestDistance = math.huge
	for _, mast in masts do
		local distance = (mast.site.placementRoot.Position - root.Position).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = mast, distance
		end
	end
	if nearest == nil then
		return false, "NoMastSite"
	end
	local mast: Mast = nearest
	if mast.model == nil and not spawnMast(mast) then
		return false, "MastSpawnFailed"
	end
	if mast.state ~= "Dormant" then
		return false, `State:{mast.state}`
	end
	local active = getActiveMast()
	if active ~= nil then
		return false, `AnotherActive:{active.site.id}`
	end
	activate(mast, player)
	-- Inside the ring, in front of the prompt face.
	local stand = mast.frame * CONFIG.STUDIO.STAND_OFFSET
	local exclude = getCharacters()
	table.insert(exclude, getRuntime())
	local hit = raycastDown(stand, exclude)
	local ground = if hit then hit.Position else Vector3.new(stand.X, mast.position.Y, stand.Z)
	local character = player.Character
	if character then
		local lift = CONFIG.STUDIO.STAND_LIFT_STUDS
		character:PivotTo(
			CFrame.lookAt(ground + Vector3.yAxis * lift, Vector3.new(mast.position.X, ground.Y + lift, mast.position.Z))
		)
	end
	return true, mast.site.id
end

-- `CompleteBeacon`: the active beacon succeeds now through the real success path.
function SignalBeaconSystem.StudioCompleteBeacon(): (boolean, string)
	if not DevAccess.CanUseDebugHelpers() then
		return false, "Gate"
	elseif not initialized then
		return false, "NotInitialized"
	end
	local active = getActiveMast()
	if active == nil then
		return false, "NoActiveBeacon"
	end
	local marked = succeed(active)
	return true, `{active.site.id}:Marked={marked or "None"}:PendingPods={pendingPods}`
end

function SignalBeaconSystem.GetState(siteId: string): State?
	for _, mast in masts do
		if mast.site.id == siteId then
			return mast.state
		end
	end
	return nil
end

function SignalBeaconSystem.Init(): ()
	if initialized then
		return
	end
	local enemies: { [string]: SignalBeaconRules.EnemyInfo } = {}
	for _, enemyType in GameConfig.ENEMIES.TYPES do
		local definition = (GameConfig.ENEMIES :: any)[enemyType]
		enemies[enemyType] = {
			attackMode = definition.attackMode,
			isLatcher = definition.generatorFuelDrainPerSecond ~= nil,
			strikeReach = definition.attackRange + GameConfig.ENEMIES.ATTACK_RANGE_PADDING_STUDS,
			leashRadius = definition.leashRadius,
		}
	end
	local errors = SignalBeaconRules.ValidateConfig(
		CONFIG,
		enemies,
		GameConfig.ENEMIES.GLOBAL_LIVING_CAP,
		GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP,
		MAP.CONTENT.MAX_LIVING_POI_ENEMIES,
		GameConfig.CACHES.DEFINITIONS
	)
	if #errors > 0 then
		error(`[SignalBeaconSystem] Invalid GameConfig.BEACON:\n - {table.concat(errors, "\n - ")}`, 2)
	end
	initialized = true
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	logCustom = GameAnalytics.LogCustom

	local runtime = getRuntime()
	local existing = runtime:FindFirstChild(STATE.FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = STATE.FOLDER_NAME
	folder:SetAttribute(STATE.OWNED_ATTRIBUTE, true)
	folder:SetAttribute(STATE.STATUS_ATTRIBUTE, "Idle")
	folder.Parent = runtime
	stateFolder = folder

	bindSites()
	publishStatus()
	RaidDirector.OnDayChangeRecorded(onDayChangeRecorded)
	RunState.OnStateChanged(function(_state: string): ()
		resetRun()
	end)
	Players.PlayerRemoving:Connect(function(player: Player): ()
		lastTriggerAt[player] = nil
	end)
end

function SignalBeaconSystem.Start(): ()
	local last = os.clock()
	local stepSeconds = 0
	local function guardedTick(): string?
		tick(stepSeconds)
		return nil
	end
	while true do
		task.wait(HOLD.TICK_SECONDS)
		local now = os.clock()
		stepSeconds = math.min(now - last, HOLD.MAX_STEP_SECONDS)
		last = now
		-- One bad tick is reported (once per distinct error) and the loop carries on, so an error
		-- can't stop beacons for the rest of the server.
		local ok, failure = xpcall(guardedTick, debug.traceback)
		if not ok then
			local message = tostring(failure)
			warnOnce(`Tick:{string.match(message, "^[^\n]*") or message}`, `A beacon tick failed:\n{message}`)
		end
	end
end

return SignalBeaconSystem
