--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidDirector = require(script.Parent.RaidDirector)
local RunOpeningSystem = require(script.Parent.RunOpeningSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type PreludeEvent = {
	id: string,
	secondsBeforeWarning: number,
	target: string,
}

local FirstContactPreludeSystem = {
	Priority = 101,
}

local CONFIG = GameConfig.RAIDS.FIRST_CONTACT
local ATTRIBUTES = CONFIG.ATTRIBUTES
local STATES = CONFIG.STATES
local scheduleRevision = 0
local eventRevision = 0

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getPreludeEvents(): { PreludeEvent }
	return (if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE.EVENTS else CONFIG.EVENTS) :: { PreludeEvent }
end

local function validateEvents(events: { PreludeEvent }, minimumLeadSeconds: number, label: string)
	local seenIds: { [string]: boolean } = {}
	local previousOffset = math.huge
	for index, event in events do
		if type(event.id) ~= "string" or event.id == "" or seenIds[event.id] then
			error(`[FirstContactPreludeSystem] {label}[{index}] has an invalid or duplicate id`, 3)
		end
		if
			type(event.secondsBeforeWarning) ~= "number"
			or not isFinite(event.secondsBeforeWarning)
			or event.secondsBeforeWarning < 0
			or event.secondsBeforeWarning > minimumLeadSeconds
			or event.secondsBeforeWarning >= previousOffset
		then
			error(`[FirstContactPreludeSystem] {label} offsets must be descending within the prelude lead`, 3)
		end
		if event.target ~= "Silhouette" and event.target ~= "Radio" then
			error(`[FirstContactPreludeSystem] {label}[{index}] has an unknown target`, 3)
		end
		seenIds[event.id] = true
		previousOffset = event.secondsBeforeWarning
	end
	if #events ~= 3 then
		error(`[FirstContactPreludeSystem] {label} must contain the three first-contact events`, 3)
	end
end

local function validateConfig()
	for name, value in
		{
			SCHEDULE_POLL_SECONDS = CONFIG.SCHEDULE_POLL_SECONDS,
			SILHOUETTE_DISTANCE_STUDS = CONFIG.SILHOUETTE_DISTANCE_STUDS,
			GROUND_RAY_HEIGHT_STUDS = CONFIG.GROUND_RAY_HEIGHT_STUDS,
			GROUND_RAY_DEPTH_STUDS = CONFIG.GROUND_RAY_DEPTH_STUDS,
			STALE_EVENT_SECONDS = CONFIG.STALE_EVENT_SECONDS,
		}
	do
		if type(value) ~= "number" or not isFinite(value) or value <= 0 then
			error(`[FirstContactPreludeSystem] RAIDS.FIRST_CONTACT.{name} must be positive and finite`, 2)
		end
	end
	if
		type(CONFIG.SILHOUETTE_GROUND_OFFSET_STUDS) ~= "number"
		or not isFinite(CONFIG.SILHOUETTE_GROUND_OFFSET_STUDS)
		or CONFIG.SILHOUETTE_GROUND_OFFSET_STUDS < 0
	then
		error(
			"[FirstContactPreludeSystem] RAIDS.FIRST_CONTACT.SILHOUETTE_GROUND_OFFSET_STUDS must be non-negative and finite",
			2
		)
	end
	validateEvents(CONFIG.EVENTS :: { PreludeEvent }, CONFIG.PRELUDE_MIN_LEAD_SECONDS, "EVENTS")
	validateEvents(
		CONFIG.STUDIO_FAST_MODE.EVENTS :: { PreludeEvent },
		CONFIG.STUDIO_FAST_MODE.PRELUDE_MIN_LEAD_SECONDS,
		"STUDIO_FAST_MODE.EVENTS"
	)
end

local function setState(state: string)
	Workspace:SetAttribute(ATTRIBUTES.PRELUDE_STATE, state)
end

local function initializePresentation()
	scheduleRevision = 0
	eventRevision = 0
	setState(STATES.IDLE)
	Workspace:SetAttribute(ATTRIBUTES.EVENT_ID, "")
	Workspace:SetAttribute(ATTRIBUTES.EVENT_REVISION, eventRevision)
	Workspace:SetAttribute(ATTRIBUTES.EVENT_AT, 0)
	Workspace:SetAttribute(ATTRIBUTES.TARGET_POSITION, Vector3.zero)
end

local function buildRaycastParams(): RaycastParams
	local filter: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(filter, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	params.IgnoreWater = false
	return params
end

local function projectSilhouetteTarget(_warningAt: number): Vector3
	local center = ShieldGenerator.GetShieldCenter()
	local approach = RaidDirector.GetOpeningApproachPosition()
	if approach == nil then
		return center
	end
	local offset = Vector3.new(approach.X - center.X, 0, approach.Z - center.Z)
	local direction = if offset.Magnitude > 0 then offset.Unit else Vector3.xAxis
	local planarTarget = center + direction * CONFIG.SILHOUETTE_DISTANCE_STUDS
	local rayOrigin = planarTarget + Vector3.yAxis * CONFIG.GROUND_RAY_HEIGHT_STUDS
	local rayDirection = -Vector3.yAxis * CONFIG.GROUND_RAY_DEPTH_STUDS
	local result = Workspace:Raycast(rayOrigin, rayDirection, buildRaycastParams())
	local groundPosition = if result ~= nil
		then result.Position
		else Vector3.new(planarTarget.X, center.Y, planarTarget.Z)
	return groundPosition + Vector3.yAxis * CONFIG.SILHOUETTE_GROUND_OFFSET_STUDS
end

local function getRadioTarget(): Vector3
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local onboardingSet = if gameMap ~= nil then gameMap:FindFirstChild(CONFIG.ONBOARDING_SET_NAME) else nil
	local anchor = if onboardingSet ~= nil then onboardingSet:FindFirstChild(CONFIG.RADIO_ANCHOR_NAME, true) else nil
	if anchor ~= nil then
		if anchor:IsA("Attachment") then
			return anchor.WorldPosition
		elseif anchor:IsA("BasePart") then
			return anchor.Position
		end
	end
	return ShieldGenerator.GetShieldCenter()
end

local function publishEvent(event: PreludeEvent, eventAt: number, silhouetteTarget: Vector3)
	if not RunState.IsActive() then
		return
	end
	local target = if event.target == "Radio" then getRadioTarget() else silhouetteTarget
	eventRevision = (eventRevision + 1) % 65536
	setState(STATES.ACTIVE)
	Workspace:SetAttribute(ATTRIBUTES.EVENT_ID, event.id)
	Workspace:SetAttribute(ATTRIBUTES.EVENT_AT, eventAt)
	Workspace:SetAttribute(ATTRIBUTES.TARGET_POSITION, target)
	-- Revision is the commit marker. Clients must never observe a new revision
	-- paired with the previous event's timestamp or target.
	Workspace:SetAttribute(ATTRIBUTES.EVENT_REVISION, eventRevision)
end

local function waitUntil(targetAt: number, token: number): boolean
	while Workspace:GetServerTimeNow() < targetAt do
		if token ~= scheduleRevision or not RunState.IsActive() then
			return false
		end
		local remaining = targetAt - Workspace:GetServerTimeNow()
		task.wait(math.min(CONFIG.SCHEDULE_POLL_SECONDS, math.max(0, remaining)))
	end
	return token == scheduleRevision and RunState.IsActive()
end

local function schedulePrelude(warningAt: number, _hostilesNotBefore: number)
	if not RunState.IsActive() or warningAt <= Workspace:GetServerTimeNow() then
		return
	end
	scheduleRevision += 1
	local token = scheduleRevision
	local silhouetteTarget = projectSilhouetteTarget(warningAt)
	setState(STATES.SCHEDULED)

	task.spawn(function()
		for _, event in getPreludeEvents() do
			local eventAt = warningAt - event.secondsBeforeWarning
			if not waitUntil(eventAt, token) then
				return
			end
			publishEvent(event, eventAt, silhouetteTarget)
		end
		if waitUntil(warningAt, token) then
			setState(STATES.COMPLETE)
		end
	end)
end

local function cancelPrelude()
	scheduleRevision += 1
	setState(STATES.CANCELLED)
end

function FirstContactPreludeSystem.Init()
	validateConfig()
	initializePresentation()
	RunOpeningSystem.OnFirstContactScheduled(schedulePrelude)
	RunState.OnStateChanged(function(state)
		if state == "Won" or state == "Lost" then
			cancelPrelude()
		end
	end)
end

return FirstContactPreludeSystem
