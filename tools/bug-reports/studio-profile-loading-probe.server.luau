--!strict
-- Temporary Studio observer: copy to server Tests, enable ProfileLoadingProbe,
-- then remove the mapped script and flag after checking a normal fresh join.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() or workspace:GetAttribute("ProfileLoadingProbe") ~= true then
	return
end
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ProfileStore = require(game.ServerScriptService.ServerShared.Vendor.ProfileStore)
local started = os.clock()
local firstProfileReady: number? = nil
local stateAtProfileReady: string? = nil
repeat
	local player = Players:GetPlayers()[1]
	if player and player:GetAttribute("ProfileReady") == true and firstProfileReady == nil then
		firstProfileReady = os.clock() - started
		stateAtProfileReady = ProfileStore.DataStoreState
	end
	if workspace:GetAttribute("RunState") == "Active" then
		workspace:SetAttribute(
			"ProfileLoadingProbeResult",
			HttpService:JSONEncode({
				profileReadyAfter = firstProfileReady,
				dataStoreStateAtProfileReady = stateAtProfileReady,
				runActiveAfter = os.clock() - started,
				authorized = player and player:GetAttribute("RunSessionAuthorized"),
			})
		)
		return
	end
	task.wait(0.1)
until os.clock() - started > 45
workspace:SetAttribute(
	"ProfileLoadingProbeResult",
	HttpService:JSONEncode({
		profileReadyAfter = firstProfileReady,
		dataStoreStateAtProfileReady = stateAtProfileReady,
		dataStoreState = ProfileStore.DataStoreState,
		timedOut = true,
	})
)
