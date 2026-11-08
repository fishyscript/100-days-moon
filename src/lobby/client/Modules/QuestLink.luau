--!strict

-- The daily quests' "!" rule (a finished quest waiting to be claimed), for the
-- LobbyHUD Quest button's AlertF, without requiring QuestsController
-- (docs/specs/lobby-quests.md "What players see").

local alertChanged = Instance.new("BindableEvent")
local alert = false

local QuestLink = {}

function QuestLink.SetAlert(value: boolean)
	if alert ~= value then
		alert = value
		alertChanged:Fire(value)
	end
end

function QuestLink.GetAlert(): boolean
	return alert
end

function QuestLink.OnAlertChanged(callback: (boolean) -> ()): RBXScriptConnection
	return alertChanged.Event:Connect(callback)
end

return table.freeze(QuestLink)
