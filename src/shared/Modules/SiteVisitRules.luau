--!strict

-- SiteVisited analytics (docs/specs/exploration-content.md, "Analytics"): the first time any run
-- participant comes within a site's visit radius in a run, log the site once. Every POI type
-- counts, not only the Crashed Probe. Pure rules: POIEncounterSystem feeds them from its existing
-- scan (no new loop) and sends the event through GameAnalytics.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)

-- The sites seen this run, by POIInstanceId.
export type State = { visited: { [string]: boolean } }
export type Site = {
	instanceId: string,
	poiId: string,
	x: number,
	z: number,
	-- The site's footprint radius; the visit radius adds SITE_VISIT.RADIUS_MARGIN_STUDS.
	footprintRadius: number,
	-- Its band is revealed and ready: no one can stand there before that.
	reachable: boolean,
}
export type Visitor<P> = { player: P, x: number, z: number }
export type Visit<P> = { site: Site, player: P }

local SITE_VISIT = GameConfig.POIS.SITE_VISIT

local SiteVisitRules = {}

function SiteVisitRules.NewState(): State
	return { visited = {} }
end

-- A new run sees every site fresh.
function SiteVisitRules.Reset(state: State)
	table.clear(state.visited)
end

function SiteVisitRules.HasVisited(state: State, instanceId: string): boolean
	return state.visited[instanceId] == true
end

-- True only the first time a site instance is marked in a run.
function SiteVisitRules.MarkVisited(state: State, instanceId: string): boolean
	if instanceId == "" or state.visited[instanceId] then
		return false
	end
	state.visited[instanceId] = true
	return true
end

function SiteVisitRules.GetVisitRadius(footprintRadius: number): number
	if footprintRadius ~= footprintRadius or footprintRadius < 0 or footprintRadius == math.huge then
		return 0
	end
	return footprintRadius + SITE_VISIT.RADIUS_MARGIN_STUDS
end

-- Ground distance only: a player on a ridge above the site still visits it.
function SiteVisitRules.IsWithin(site: Site, x: number, z: number): boolean
	local dx, dz = x - site.x, z - site.z
	local distance = math.sqrt(dx * dx + dz * dz)
	return distance == distance and distance <= SiteVisitRules.GetVisitRadius(site.footprintRadius)
end

-- One pass: each reachable, unvisited site with a visitor in range is marked and returned once,
-- with the first visitor (in the given order) as the player to log against.
function SiteVisitRules.Scan<P>(state: State, sites: { Site }, visitors: { Visitor<P> }): { Visit<P> }
	local visits: { Visit<P> } = {}
	for _, site in sites do
		if not site.reachable or SiteVisitRules.HasVisited(state, site.instanceId) then
			continue
		end
		for _, visitor in visitors do
			if SiteVisitRules.IsWithin(site, visitor.x, visitor.z) then
				if SiteVisitRules.MarkVisited(state, site.instanceId) then
					table.insert(visits, { site = site, player = visitor.player })
				end
				break
			end
		end
	end
	return visits
end

-- SiteVisited fields: the site type and the day band.
function SiteVisitRules.GetAnalyticsFields(poiId: string, day: number): { string }
	return { poiId, AnalyticsBuckets.DayBand(day) }
end

return table.freeze(SiteVisitRules)
