--!strict

local POICatalog = require(script.Parent.Parent.Config.POICatalog)
local SeedUtil = require(script.Parent.SeedUtil)

local POIAllocationRules = {}

local function definitionForOrdinal(poiId: string, ordinal: number): any
	local definition: any = POICatalog.DEFINITIONS[poiId]
	if definition == nil or ordinal % 1 ~= 0 or ordinal < 1 or ordinal > definition.minCount then
		error(`[POIAllocationRules] Invalid site {poiId}:{ordinal}`, 3)
	end
	return definition
end

function POIAllocationRules.GetOrdinal(poiId: string, instanceId: string): number
	local ordinal = tonumber(string.match(instanceId, "_(%d+)$"))
	if ordinal == nil or instanceId ~= `{poiId}_{string.format("%02d", ordinal)}` then
		error(`[POIAllocationRules] Invalid instance ID {instanceId} for {poiId}`, 2)
	end
	definitionForOrdinal(poiId, ordinal)
	return ordinal
end

function POIAllocationRules.GetHostFormationId(poiId: string, ordinal: number): string
	return definitionForOrdinal(poiId, ordinal).hostFormationIdsByOrdinal[ordinal]
end

function POIAllocationRules.GetCaveId(poiId: string, ordinal: number): string?
	definitionForOrdinal(poiId, ordinal)
	if ordinal ~= 1 then
		return nil
	elseif poiId == "AbandonedDrillSite" then
		return "Cave_DrillExcavation"
	elseif poiId == "CrimsonImpactAnomaly" then
		return "Cave_CrimsonChamber"
	end
	return nil
end

function POIAllocationRules.GetContentProfileId(worldSeed: number, poiId: string, ordinal: number): string
	local definition = definitionForOrdinal(poiId, ordinal)
	if definition.rescueSiteCount == 0 then
		return definition.contentProfileId
	end
	local ordinals: { number } = {}
	for index = 1, definition.minCount do
		ordinals[index] = index
	end
	-- This namespace is independent of placements, party size, and content iteration order.
	local random = SeedUtil.NewRandom(worldSeed, `POIRescueSites:{poiId}`)
	for index = #ordinals, 2, -1 do
		local swapIndex = random:NextInteger(1, index)
		ordinals[index], ordinals[swapIndex] = ordinals[swapIndex], ordinals[index]
	end
	for index = 1, definition.rescueSiteCount do
		if ordinals[index] == ordinal then
			return definition.contentProfileId
		end
	end
	return definition.emptyRescueContentProfileId
end

return table.freeze(POIAllocationRules)
