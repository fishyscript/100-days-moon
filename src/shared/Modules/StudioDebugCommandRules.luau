--!strict

local Rules = {}

export type Command = {
	verb: string,
	argument: (number | string)?,
}
export type Context = {
	currentDay: number,
	totalDays: number,
	scheduleLength: number,
	deliveredCount: number,
	maxCoalPieces: number,
	maxFuelUnits: number,
	maxRepairSeconds: number,
	maxFuelPercent: number,
}

local function isInteger(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge and value % 1 == 0
end

-- No services/config imports: callers supply the command budget and current run ranges.
function Rules.Parse(raw: any, maxLength: number): (Command?, string?)
	if type(raw) ~= "string" then
		return nil, "BadType"
	end
	if #raw > maxLength then
		return nil, "TooLong"
	end
	if raw == "" or string.find(raw, "%s") then
		return nil, "BadSyntax"
	end
	local verb, text = string.match(raw, "^([^:]+):([^:]+)$")
	if verb == nil then
		if string.find(raw, ":", 1, true) then
			return nil, "BadSyntax"
		end
		verb = raw
	end
	local command: Command = { verb = assert(verb) }
	if verb == "SkipOpening" then
		if text ~= nil and text ~= "RestoreGenerator" then
			return nil, "BadArgument"
		end
		command.argument = text
		return command, nil
	elseif
		verb == "EndDay"
		or verb == "OpenCache"
		or verb == "DrainShield"
		or verb == "DeliverFuel"
		or verb == "SkipIntro"
		or verb == "IndexStatus"
		or verb == "OpenFabricator"
		or verb == "MeteorShower"
		or verb == "StartBeacon"
		or verb == "CompleteBeacon"
		or verb == "OccupyNearestRock"
		or verb == "TriggerBurrower"
		or verb == "BurrowerStatus"
		or verb == "NestStatus"
		or verb == "DestroyNestCore"
		or verb == "HitNestCore"
		or verb == "WakeNest"
		or verb == "LavaTubeStatus"
		or verb == "UseHeldTool"
	then
		if text ~= nil then
			return nil, "BadArgument"
		end
		return command, nil
	elseif verb == "GoToSite" then
		-- A POICatalog site type (letters and digits); the hook finds it in the world.
		if text == nil then
			return nil, "MissingArgument"
		end
		if not string.match(text, "^%a%w*$") then
			return nil, "BadArgument"
		end
		command.argument = text
		return command, nil
	elseif
		verb == "JumpToDay"
		or verb == "StartRaid"
		or verb == "DeliverCoal"
		or verb == "AddFuel"
		or verb == "SetFuel"
		or verb == "RepairGenerator"
		or verb == "CraftAndUse"
	then
		if text == nil then
			local optional = verb == "StartRaid" or verb == "DeliverCoal"
			return if optional then command else nil, if optional then nil else "MissingArgument"
		end
		if not string.match(text, "^%d+$") then
			return nil, "BadInteger"
		end
		local argument = tonumber(text)
		if not isInteger(argument) then
			return nil, "BadInteger"
		end
		command.argument = argument
		return command, nil
	end
	return nil, "UnknownVerb"
end

function Rules.Validate(command: Command, context: Context): string?
	local verb, argument = command.verb, command.argument
	if verb == "SkipOpening" then
		return if argument == nil or argument == "RestoreGenerator" then nil else "BadArgument"
	elseif
		verb == "EndDay"
		or verb == "OpenCache"
		or verb == "DrainShield"
		or verb == "DeliverFuel"
		or verb == "SkipIntro"
		or verb == "IndexStatus"
		or verb == "OpenFabricator"
		or verb == "MeteorShower"
		or verb == "StartBeacon"
		or verb == "CompleteBeacon"
		or verb == "OccupyNearestRock"
		or verb == "TriggerBurrower"
		or verb == "BurrowerStatus"
		or verb == "NestStatus"
		or verb == "DestroyNestCore"
		or verb == "HitNestCore"
		or verb == "WakeNest"
		or verb == "LavaTubeStatus"
		or verb == "UseHeldTool"
	then
		return if argument == nil then nil else "BadArgument"
	elseif verb == "GoToSite" then
		return if type(argument) == "string" and string.match(argument, "^%a%w*$") then nil else "BadArgument"
	elseif (verb == "StartRaid" or verb == "DeliverCoal") and argument == nil then
		return nil
	elseif
		verb ~= "JumpToDay"
		and verb ~= "StartRaid"
		and verb ~= "DeliverCoal"
		and verb ~= "AddFuel"
		and verb ~= "SetFuel"
		and verb ~= "RepairGenerator"
		and verb ~= "CraftAndUse"
	then
		return "UnknownVerb"
	end
	if not isInteger(argument) then
		return "BadInteger"
	end
	local number = argument :: number
	if verb == "DeliverCoal" then
		return if number >= 1 and number <= context.maxCoalPieces then nil else "CoalCountOutOfRange"
	end
	if verb == "StartRaid" then
		return if number >= 2 and number <= context.scheduleLength then nil else "RaidIndexOutOfRange"
	end
	if verb == "AddFuel" then
		return if number >= 1 and number <= context.maxFuelUnits then nil else "FuelOutOfRange"
	end
	if verb == "SetFuel" then
		-- A percent of the current level's bar (0 empties it).
		return if number >= 0 and number <= context.maxFuelPercent then nil else "FuelPercentOutOfRange"
	end
	if verb == "RepairGenerator" then
		return if number >= 1 and number <= context.maxRepairSeconds then nil else "RepairOutOfRange"
	end
	if verb == "CraftAndUse" then
		-- A recipe index (RM-0xx); the hook resolves it against the catalog at run time.
		return if number >= 0 then nil else "RecipeIndexOutOfRange"
	end
	if number <= context.currentDay or number >= context.totalDays then
		return "DayOutOfRange"
	end
	if number - 1 - context.deliveredCount < context.currentDay then
		return "RescueOvershoot"
	end
	return nil
end

return table.freeze(Rules)
