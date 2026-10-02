--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local player = Players:GetPlayers()[1]
	assert(player ~= nil, "[LobbySprintSystemTests] A Play-session player is required")
	local character = player.Character
	assert(character ~= nil, "[LobbySprintSystemTests] Player character is required")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	assert(humanoid ~= nil, "[LobbySprintSystemTests] Player humanoid is required")

	local systemScript = script.Parent.Parent.Systems:FindFirstChild("LobbySprintSystem")
	assert(
		systemScript and systemScript:IsA("ModuleScript"),
		"[LobbySprintSystemTests] Lobby sprint system is not installed"
	)
	local system = require(systemScript)

	local originalHunger = player:GetAttribute("Hunger")
	local queueSelectionAttribute = GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME
	local originalQueueSelection = player:GetAttribute(queueSelectionAttribute)
	local casesTested = 0
	local function check(condition: boolean, message: string)
		assert(condition, `[LobbySprintSystemTests] {message}`)
		casesTested += 1
	end

	local ok, err = pcall(function()
		-- Hunger does not exist as lobby gameplay state. Setting it to zero here
		-- proves the lobby system never imports survival sprint eligibility.
		player:SetAttribute("Hunger", 0)
		player:SetAttribute(queueSelectionAttribute, false)
		check(system.SetSprintIntent(player, true), "Lobby sprint rejected a zero-hunger player")
		check(player:GetAttribute("IsSprinting") == true, "Lobby sprint did not publish active state")
		check(humanoid.WalkSpeed == GameConfig.LOBBY_MOVEMENT.SPRINT_SPEED, "Lobby sprint speed was not authoritative")

		check(system.SetSprintIntent(player, false), "Lobby sprint stop was rejected")
		check(player:GetAttribute("IsSprinting") == false, "Lobby sprint stop retained active state")
		check(humanoid.WalkSpeed == GameConfig.LOBBY_MOVEMENT.WALK_SPEED, "Lobby walk speed was not restored")
		check(system.SetSprintIntent(player, true), "Lobby sprint rejected an immediate re-enable")

		player:SetAttribute(queueSelectionAttribute, true)
		task.wait()
		check(player:GetAttribute("IsSprinting") == false, "Queue selection did not cancel active sprint")
		check(humanoid.WalkSpeed == GameConfig.LOBBY_MOVEMENT.WALK_SPEED, "Queue selection did not restore walk speed")
		check(not system.SetSprintIntent(player, true), "Queue selection allowed sprint intent")
	end)
	player:SetAttribute("Hunger", originalHunger)
	player:SetAttribute(queueSelectionAttribute, originalQueueSelection)
	if not ok then
		error(err)
	end

	return { casesTested = casesTested }
end

return Tests
