--!strict

-- Pure rules for the dev panel (docs/specs/dev-panel.md): who may use it, the request shape and
-- its validation, and the Studio debug hook command each Run button maps to. No services: callers
-- pass the allowlist, the clock and the run's current ranges.

local Rules = {}

Rules.Action = table.freeze({
	SkipIntro = 1,
	SkipOpening = 2,
	EndDay = 3,
	JumpToDay = 4,
	StartRaid = 5,
	MeteorShower = 6,
	AddFuel = 7,
	BreakGenerator = 8,
	RepairGenerator = 9,
	StartBeacon = 10,
	CompleteBeacon = 11,
	WakeNest = 12,
	OpenCache = 13,
	BurrowerAmbush = 14,
	HoldDay = 15,
	SpawnAliens = 20,
	FreezeAliens = 21,
	UnfreezeAliens = 22,
	ClearAliens = 23,
	GodMode = 30,
	Heal = 31,
	TeleportCamp = 32,
	TeleportSite = 33,
	TeleportTo = 34,
	GiveItem = 35,
	AddMaterial = 36,
})

Rules.ResultCode = table.freeze({
	Done = 1,
	Running = 2,
	Refused = 3,
	Invalid = 4,
	RateLimited = 5,
	NotAllowed = 6,
	CrewNotAllowed = 7,
	Busy = 8,
	Failed = 9,
})

export type NumberKind = "day" | "raid" | "fuel" | "count" | "material"
export type ChoiceKind = "alien" | "item" | "site" | "material"

export type ActionSpec = {
	-- The StudioDebugHook verb this action runs, if any.
	hook: string?,
	number: NumberKind?,
	choice: ChoiceKind?,
	position: boolean?,
	flag: boolean?,
}

export type Context = {
	totalDays: number,
	jumpDayMin: number,
	jumpDayMax: number,
	scheduleLength: number,
	maxFuelUnits: number,
	maxSpawnCount: number,
	maxMaterialAmount: number,
	maxChoiceLength: number,
	repairSeconds: number,
	-- Horizontal map centre and the radius (margin included) a position must lie within.
	mapCenterX: number,
	mapCenterZ: number,
	mapRadius: number,
	maxAbsoluteY: number,
	choices: { [ChoiceKind]: { [string]: boolean } },
}

export type Request = {
	requestId: number,
	action: number,
	number: number,
	choice: string,
	position: Vector3,
	flag: boolean,
}

export type Parsed = {
	requestId: number,
	action: number,
	spec: ActionSpec,
	number: number?,
	choice: string?,
	position: Vector3?,
	flag: boolean,
}

local Action = Rules.Action

local SPECS: { [number]: ActionSpec } = {
	[Action.SkipIntro] = { hook = "SkipIntro" },
	[Action.SkipOpening] = { hook = "SkipOpening" },
	[Action.EndDay] = { hook = "EndDay" },
	[Action.JumpToDay] = { hook = "JumpToDay", number = "day" },
	[Action.StartRaid] = { hook = "StartRaid", number = "raid" },
	[Action.MeteorShower] = { hook = "MeteorShower" },
	[Action.AddFuel] = { hook = "AddFuel", number = "fuel" },
	[Action.BreakGenerator] = { hook = "DrainShield" },
	[Action.RepairGenerator] = { hook = "RepairGenerator" },
	[Action.StartBeacon] = { hook = "StartBeacon" },
	[Action.CompleteBeacon] = { hook = "CompleteBeacon" },
	[Action.WakeNest] = { hook = "WakeNest" },
	[Action.OpenCache] = { hook = "OpenCache" },
	[Action.BurrowerAmbush] = {},
	[Action.HoldDay] = { flag = true },
	[Action.SpawnAliens] = { choice = "alien", number = "count", position = true, flag = true },
	[Action.FreezeAliens] = {},
	[Action.UnfreezeAliens] = {},
	[Action.ClearAliens] = {},
	[Action.GodMode] = { flag = true },
	[Action.Heal] = {},
	[Action.TeleportCamp] = {},
	[Action.TeleportSite] = { hook = "GoToSite", choice = "site" },
	[Action.TeleportTo] = { position = true },
	[Action.GiveItem] = { choice = "item" },
	[Action.AddMaterial] = { choice = "material", number = "material" },
}
for _, spec in SPECS do
	table.freeze(spec)
end
table.freeze(SPECS)

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isWholeNumber(value: any): boolean
	return isFinite(value) and value % 1 == 0
end

function Rules.GetSpec(action: any): ActionSpec?
	if not isWholeNumber(action) then
		return nil
	end
	return SPECS[action]
end

-- Studio gives every player the panel unless a test turns on the live rules there.
function Rules.IsAllowed(
	userId: any,
	allowlist: { [number]: any },
	isStudio: boolean,
	liveRulesInStudio: boolean
): boolean
	if isStudio and not liveRulesInStudio then
		return true
	end
	return isWholeNumber(userId) and userId > 0 and allowlist[userId] ~= nil
end

-- Game-changing commands need everyone in the server on the list, so a stranger who walked onto
-- an open queue pad never ends up in a dev run.
function Rules.IsCrewAllowed(
	userIds: { number },
	allowlist: { [number]: any },
	isStudio: boolean,
	liveRulesInStudio: boolean
): boolean
	for _, userId in userIds do
		if not Rules.IsAllowed(userId, allowlist, isStudio, liveRulesInStudio) then
			return false
		end
	end
	return true
end

-- Rolling one-second window. `stamps` is the player's own list; it is pruned and appended to.
function Rules.TakeRequestSlot(stamps: { number }, now: number, perSecond: number): boolean
	local index = 1
	while index <= #stamps do
		if now - stamps[index] >= 1 then
			table.remove(stamps, index)
		else
			index += 1
		end
	end
	if #stamps >= perSecond then
		return false
	end
	table.insert(stamps, now)
	return true
end

local function numberRange(kind: NumberKind, context: Context): (number, number)
	if kind == "day" then
		return context.jumpDayMin, math.min(context.jumpDayMax, context.totalDays - 1)
	elseif kind == "raid" then
		return 2, context.scheduleLength
	elseif kind == "fuel" then
		return 1, context.maxFuelUnits
	elseif kind == "count" then
		return 1, context.maxSpawnCount
	end
	return 1, context.maxMaterialAmount
end

function Rules.IsInsideMap(position: any, context: Context): boolean
	if typeof(position) ~= "Vector3" then
		return false
	end
	local x, y, z = position.X, position.Y, position.Z
	if not (isFinite(x) and isFinite(y) and isFinite(z)) then
		return false
	end
	if math.abs(y) > context.maxAbsoluteY then
		return false
	end
	local dx, dz = x - context.mapCenterX, z - context.mapCenterZ
	return dx * dx + dz * dz <= context.mapRadius * context.mapRadius
end

-- Checks every field the action uses and ignores the rest. Returns the parsed request, or nil and
-- a short reason for the server log.
function Rules.ReadRequest(request: any, context: Context): (Parsed?, string?)
	if type(request) ~= "table" then
		return nil, "BadRequest"
	end
	local requestId = request.requestId
	if not isWholeNumber(requestId) or requestId < 1 then
		return nil, "BadRequestId"
	end
	local spec = Rules.GetSpec(request.action)
	if spec == nil then
		return nil, "UnknownAction"
	end
	local parsed: Parsed = {
		requestId = requestId,
		action = request.action,
		spec = spec,
		flag = false,
	}
	if spec.number ~= nil then
		local value = request.number
		if not isWholeNumber(value) then
			return nil, "BadNumber"
		end
		local minimum, maximum = numberRange(spec.number, context)
		if value < minimum or value > maximum then
			return nil, "NumberOutOfRange"
		end
		parsed.number = value
	end
	if spec.choice ~= nil then
		local value = request.choice
		if type(value) ~= "string" or #value == 0 or #value > context.maxChoiceLength then
			return nil, "BadChoice"
		end
		local options = context.choices[spec.choice]
		if options == nil or options[value] ~= true then
			return nil, "UnknownChoice"
		end
		parsed.choice = value
	end
	if spec.position then
		if not Rules.IsInsideMap(request.position, context) then
			return nil, "BadPosition"
		end
		parsed.position = request.position
	end
	if spec.flag then
		if type(request.flag) ~= "boolean" then
			return nil, "BadFlag"
		end
		parsed.flag = request.flag
	end
	return parsed, nil
end

-- The StudioDebugHook command string for a parsed hook action. The hook parses and validates it
-- again with StudioDebugCommandRules.
function Rules.BuildHookCommand(parsed: Parsed, context: Context): string?
	local verb = parsed.spec.hook
	if verb == nil then
		return nil
	end
	if parsed.action == Action.RepairGenerator then
		return `{verb}:{math.floor(context.repairSeconds)}`
	end
	if parsed.number ~= nil then
		return `{verb}:{math.floor(parsed.number)}`
	end
	if parsed.choice ~= nil then
		return `{verb}:{parsed.choice}`
	end
	return verb
end

-- Positions on a ring around `center` for `count` spawned aliens (the first one in the middle).
function Rules.SpreadOffsets(count: number, radius: number): { { x: number, z: number } }
	local offsets: { { x: number, z: number } } = {}
	if count < 1 then
		return offsets
	end
	table.insert(offsets, { x = 0, z = 0 })
	local ringCount = count - 1
	for index = 1, ringCount do
		local angle = (index - 1) / ringCount * math.pi * 2
		table.insert(offsets, { x = math.cos(angle) * radius, z = math.sin(angle) * radius })
	end
	return offsets
end

-- Builds a lookup set from a config choice list.
function Rules.ChoiceSet(list: { { id: string, label: string } }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, entry in list do
		set[entry.id] = true
	end
	return set
end

return table.freeze(Rules)
