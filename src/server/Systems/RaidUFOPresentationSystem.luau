--!strict

local RaidUFOSystem = require(script.Parent.Parent.Modules.RaidUFOSystem)

local RaidUFOPresentationSystem = {
	Priority = 2,
}

function RaidUFOPresentationSystem.Init()
	RaidUFOSystem.Init()
end

return RaidUFOPresentationSystem
