--!strict

-- Shows the in-run "New Index Entry" notice when the server records a first
-- ever discovery for this player (docs/specs/items-aliens-index.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local TapeRules = require(ReplicatedStorage.Shared.Modules.TapeRules)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)

type IndexDiscoveredData = {
	entryId: string,
	stage: number,
	upgraded: boolean,
}

local IndexNotificationController = {}
local started = false

local function onIndexDiscovered(data: IndexDiscoveredData)
	local kind = IndexRules.GetKind(data.entryId)
	if kind == nil then
		return
	end
	if kind == "Tape" then
		-- A tape's first find also pays its once-per-account Coins (TapeSystem).
		HUDNotificationSources.Publish(
			HUDNotificationSources.TapeFound(IndexRules.GetNoticeName(data.entryId), TapeRules.GetCoinReward())
		)
		return
	end
	HUDNotificationSources.Publish(
		HUDNotificationSources.IndexEntry(IndexRules.GetNoticeName(data.entryId), kind == "Ore", data.upgraded)
	)
end

function IndexNotificationController.Start()
	if started or not IndexConfig.ENABLED then
		return
	end
	started = true
	Network.Packets.IndexDiscovered.listen(onIndexDiscovered)
end

return IndexNotificationController
