--!strict
-- Import the disabled model into ServerScriptService and enable it manually during Play.
-- A normal Script shares initialized system modules; the Command Bar does not.
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local EXPECTED_PLACE_ID = 114300851838412
local PREFLIGHT_TIMEOUT_SECONDS = 120
local CHECK_TIMEOUT_SECONDS = 180
local POLL_SECONDS = 0.25

local function run()
	assert(RunService:IsStudio() and RunService:IsServer() and RunService:IsRunning(), "Requires Studio server Play")
	assert(game.PlaceId == EXPECTED_PLACE_ID, "Import this test into the Game place")
	assert(script:IsDescendantOf(ServerScriptService), "Put this test under ServerScriptService")
	local server = ServerScriptService:WaitForChild("Server")
	local systems = server:WaitForChild("Systems")
	local map = require(systems:WaitForChild("MapGenerationSystem"))
	local state = require(systems:WaitForChild("RunState"))
	local deadline = os.clock() + PREFLIGHT_TIMEOUT_SECONDS
	local ready = false
	while os.clock() < deadline do
		local worldState = map.GetGenerationState()
		assert(worldState ~= "Failed", "World generation failed; inspect Output")
		script:SetAttribute("State", if worldState == "Ready" then "WaitingForPlayer" else "WaitingForWorld")
		if worldState == "Ready" then
			for _, player in Players:GetPlayers() do
				if state.CanPlayerAct(player) then
					ready = true
					break
				end
			end
		end
		if ready then
			break
		end
		task.wait(POLL_SECONDS)
	end
	assert(ready, "World/player was not ready within two minutes; finish the opening while staying alive")
	assert(map.GetManifest() ~= nil, "Test did not load the running server's initialized module state")
	script:SetAttribute("State", "Running")
	print("[ExpeditionPlayQA] Checks running in the initialized game server")
	local tests = server:WaitForChild("Tests")
	local job = require(tests:WaitForChild("ExpeditionStudioChecks")).Start()
	local checkDeadline = os.clock() + CHECK_TIMEOUT_SECONDS
	while job:GetAttribute("State") == "Running" and os.clock() < checkDeadline do
		script:SetAttribute("Phase", job:GetAttribute("Phase"))
		script:SetAttribute("SeedsCompleted", job:GetAttribute("SeedsCompleted"))
		task.wait(POLL_SECONDS)
	end
	if job:GetAttribute("State") == "Running" then
		job:SetAttribute("Cancel", true)
		error("Expedition checks exceeded three minutes; cancellation requested")
	end
	assert(job:GetAttribute("State") == "Passed", tostring(job:GetAttribute("Error")))
	script:SetAttribute("State", "Passed")
	print("[ExpeditionPlayQA] PASSED: foods, mining, native rules and seeded generation")
end

local ok, failure = xpcall(run, debug.traceback)
if not ok then
	script:SetAttribute("State", "Failed")
	script:SetAttribute("Error", tostring(failure))
	warn(`[ExpeditionPlayQA] {failure}`)
end
