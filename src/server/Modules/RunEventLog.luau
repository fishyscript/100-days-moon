--!strict

-- One custom analytics event about the run (AnalyticsConfig.EVENTS), logged against a crew member:
-- `preferred` while it is still a participant in this server, else a living participant, else any
-- participant. With nobody from the crew connected nothing is logged. Used by the phase-2 systems
-- (BurrowerSystem, NestSystem, LavaTubeSystem; docs/specs/exploration-phase-2.md, "Analytics").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local RunState = require(script.Parent.Parent.Systems.RunState)

type LogCustom = (Player, string, number, { string }?) -> ()

local RunEventLog = {}

local logCustom: LogCustom? = nil

-- GameAnalytics is loaded on first use, as the systems that log events load it in Init.
local function getLogger(): LogCustom
	local log = logCustom
	if log == nil then
		local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
		log = GameAnalytics.LogCustom :: LogCustom
		logCustom = log
	end
	return log :: LogCustom
end

local function findReporter(preferred: Player?): Player?
	if preferred ~= nil and preferred.Parent == Players and RunState.IsParticipant(preferred) then
		return preferred
	end
	local fallback: Player? = nil
	for _, player in Players:GetPlayers() do
		if RunState.IsPlayerAliveInRun(player) then
			return player
		elseif fallback == nil and RunState.IsParticipant(player) then
			fallback = player
		end
	end
	return fallback
end

-- The crew's size bucket: the crew that started the run, else who is in it now.
function RunEventLog.PartySize(): string
	return AnalyticsBuckets.PartySize(RunState.GetOriginalCrewSize() or RunState.GetParticipantCount())
end

function RunEventLog.Log(eventName: string, preferred: Player?, value: number, fields: { string }): ()
	local reporter = findReporter(preferred)
	if reporter ~= nil then
		getLogger()(reporter, eventName, value, fields)
	end
end

return RunEventLog
