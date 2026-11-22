--!strict

-- Marks dev panel players in the lobby (docs/specs/dev-panel.md). The lobby panel has only the
-- Camera tab, which changes nothing on the server, so the lobby has no dev panel remote.

local ServerScriptService = game:GetService("ServerScriptService")

local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)

local DevPanelAccessSystem = {}

function DevPanelAccessSystem.Init()
	DevAccess.Start()
end

return DevPanelAccessSystem
