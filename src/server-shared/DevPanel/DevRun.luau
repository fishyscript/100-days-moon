--!strict

-- Dev runs (docs/specs/dev-panel.md "Dev runs"). DevPanelSystem marks the run before its first
-- game-changing command. Nothing clears the mark: a game server hosts one run. The state is
-- server-only; the Workspace attribute only drives the panel's DEV RUN badge.
--
-- Systems that save or pay something during a run ask IsActive() and skip the write.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)

local DevRun = {}

local active = false
local listeners: { () -> () } = {}

function DevRun.IsActive(): boolean
	return active
end

function DevRun.Mark(reason: string, userId: number)
	if active then
		return
	end
	active = true
	Workspace:SetAttribute(DevPanelConfig.ATTRIBUTES.DEV_RUN, true)
	print(`[DevRun] Now a dev run ({reason}, UserId {userId}): no rewards, records or analytics from here on`)
	for _, listener in listeners do
		task.spawn(listener)
	end
end

function DevRun.OnMarked(listener: () -> ())
	table.insert(listeners, listener)
end

-- Offline tests only: the rules harness has no Workspace to publish to.
function DevRun.SetActiveForTests(value: boolean)
	active = value
end

return DevRun
