--!strict
-- DayCycle: tracks the current day and fires day changes.
-- Also serves as the reference example of the system module pattern:
-- return a table with optional Init() and Start().

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig"))

local DayCycle = {}

DayCycle.CurrentDay = 1

function DayCycle.Init()
	-- Setup that must happen before any system's Start() runs goes here.
end

function DayCycle.Start()
	while DayCycle.CurrentDay < GameConfig.TOTAL_DAYS_TO_WIN do
		task.wait(GameConfig.DAY_LENGTH_SECONDS)
		DayCycle.CurrentDay += 1
		print(`[DayCycle] Day {DayCycle.CurrentDay} begins`)
		-- TODO: fire a signal/remote so other systems and clients react
	end
	print("[DayCycle] Day 100 reached — WIN")
	-- TODO: win handling → teleport party back to lobby
end

return DayCycle
