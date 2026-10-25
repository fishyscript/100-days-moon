--!strict

local RaidCutsceneSystem = require(script.Parent.Parent.Modules.RaidCutsceneSystem)

-- Creates the owned cutscene state root early. RaidDirector also calls Init, but only
-- after map generation, and the client controller stops waiting for the root long before.
local RaidCutscenePresentationSystem = {
	Priority = 2,
}

function RaidCutscenePresentationSystem.Init()
	RaidCutsceneSystem.Init()
end

return RaidCutscenePresentationSystem
