--!strict

export type Snapshot = {
	runId: string,
	active: boolean,
	normal: boolean,
	firstContact: boolean,
	recap: boolean,
	day: number,
	revision: number,
	startedAt: number,
	raidId: string,
	raidNumber: number,
	raidActive: boolean,
	shotId: string,
	cutscene: boolean,
	-- A raid starts at this day's start, or the day ends in one (RaidDirector's warning).
	raidDay: boolean,
	preRaidDay: boolean,
}
export type State = {
	ready: boolean,
	runId: string,
	day: number,
	revision: number,
	raids: { [string]: boolean },
}
export type Request = {
	kind: "day" | "raid",
	day: number,
	firstContact: boolean,
	raidId: string,
	raidDay: boolean?,
	preRaidDay: boolean?,
}
export type CopyConfig = {
	DAY_TITLE: string,
	DAY_SUBTITLE: string,
	PRE_RAID_SUBTITLE: string,
	RAID_DAY_SUBTITLE: string,
	RAID_TITLE: string,
	RAID_SUBTITLE: string,
	FIRST_CONTACT_SUBTITLE: string,
}
local Rules = {}

function Rules.New(s: Snapshot): State
	return { ready = s.day >= 1, runId = s.runId, day = s.day, revision = s.revision, raids = {} }
end

function Rules.Step(state: State, s: Snapshot): Request?
	if not state.ready then
		state.ready = s.day >= 1
		state.runId, state.day, state.revision = s.runId, s.day, s.revision
		return nil
	end
	if state.runId ~= s.runId then
		state.runId, state.day, state.revision = s.runId, s.day, s.revision
		table.clear(state.raids)
		return nil
	end
	local newDay = s.day > state.day
	state.day = math.max(state.day, s.day)
	local dayOne = s.normal and s.day == 1 and s.revision > state.revision and s.startedAt > 0
	if s.normal and (s.day ~= 1 or s.startedAt > 0) then
		state.revision = math.max(state.revision, s.revision)
	end
	local raid = s.raidId ~= "" and (s.shotId == s.raidId or (s.raidActive and not s.cutscene))
	local newRaid = raid and not state.raids[s.raidId]
	if raid then
		state.raids[s.raidId] = true
	end
	if not s.active or s.recap then
		return nil
	end
	if newRaid then
		return { kind = "raid", day = s.day, firstContact = s.firstContact or s.raidNumber == 1, raidId = s.raidId }
	elseif s.normal and (newDay or dayOne) then
		return {
			kind = "day",
			day = s.day,
			firstContact = false,
			raidId = "",
			raidDay = s.raidDay,
			preRaidDay = s.preRaidDay,
		}
	end
	return nil
end

function Rules.Copy(request: Request, copy: CopyConfig): (string, string)
	if request.kind == "day" then
		local subtitle = if request.raidDay == true
			then copy.RAID_DAY_SUBTITLE
			elseif request.preRaidDay == true then copy.PRE_RAID_SUBTITLE
			else copy.DAY_SUBTITLE
		return (string.gsub(copy.DAY_TITLE, "{n}", tostring(request.day))), subtitle
	end
	return copy.RAID_TITLE, if request.firstContact then copy.FIRST_CONTACT_SUBTITLE else copy.RAID_SUBTITLE
end

return Rules
