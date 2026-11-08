--!strict

-- Daily Rewards packets (docs/specs/lobby-daily-rewards.md "Remotes"). The lobby client
-- loader requires this early so the snapshot reader exists before it arrives.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

export type Request = {
	action: number,
	requestId: number,
}

export type Snapshot = {
	nextDay: number,
	claimedToday: boolean,
	nextResetAt: number,
	weeks: number,
	restricted: boolean,
	classOwned: boolean,
}

export type Result = {
	requestId: number,
	result: number,
	day: number,
	coins: number,
	lucky: number,
	classId: string,
}

local NAMESPACE_NAME = "HundredDaysMoonDailyRewards"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local Action = table.freeze({
	Sync = 1,
	Claim = 2,
})

local ResultCode = table.freeze({
	Claimed = 1,
	AlreadyClaimed = 2,
	NotReady = 3,
	SaveFailed = 4,
	RateLimited = 5,
	Invalid = 6,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		DailyRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				requestId = ByteNet.uint32,
			}),
		}),
		DailySnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				nextDay = ByteNet.uint8,
				claimedToday = ByteNet.bool,
				nextResetAt = ByteNet.float64,
				weeks = ByteNet.uint32,
				restricted = ByteNet.bool,
				classOwned = ByteNet.bool,
			}),
		}),
		DailyResult = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				result = ByteNet.uint8,
				day = ByteNet.uint8,
				coins = ByteNet.uint32,
				lucky = ByteNet.uint16,
				-- The class the claim granted; "" for none.
				classId = ByteNet.string,
			}),
		}),
	}
end)

return table.freeze({
	Action = Action,
	ResultCode = ResultCode,
	Packets = Packets,
})
