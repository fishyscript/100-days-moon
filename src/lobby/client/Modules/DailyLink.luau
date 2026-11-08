--!strict

-- The Daily Rewards "!" rule (a claim waiting today), for the LobbyHUD Daily button's
-- AlertF, without requiring DailyRewardsController (docs/specs/lobby-daily-rewards.md).

local alertChanged = Instance.new("BindableEvent")
local alert = false

local DailyLink = {}

function DailyLink.SetAlert(value: boolean)
	if alert ~= value then
		alert = value
		alertChanged:Fire(value)
	end
end

function DailyLink.GetAlert(): boolean
	return alert
end

function DailyLink.OnAlertChanged(callback: (boolean) -> ()): RBXScriptConnection
	return alertChanged.Event:Connect(callback)
end

return table.freeze(DailyLink)
