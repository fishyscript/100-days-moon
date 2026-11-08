--!strict

-- Daily quest packets (docs/specs/lobby-quests.md "Remotes"). The lobby client
-- loader requires this early so the snapshot reader exists before it arrives.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

export type Request = {
	action: number,
	requestId: number,
	questId: string,
}

export type QuestRow = {
	id: string,
	progress: number,
	target: number,
	reward: number,
	claimed: boolean,
}

export type Snapshot = {
	day: number,
	nextResetAt: number,
	quests: { QuestRow },
}

export type Result = {
	requestId: number,
	result: number,
	reward: number,
}

local NAMESPACE_NAME = "HundredDaysMoonQuests"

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
	NotComplete = 2,
	AlreadyClaimed = 3,
	Expired = 4,
	NotReady = 5,
	SaveFailed = 6,
	RateLimited = 7,
	Invalid = 8,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		QuestRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				requestId = ByteNet.uint32,
				questId = ByteNet.string,
			}),
		}),
		QuestSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				day = ByteNet.uint32,
				nextResetAt = ByteNet.float64,
				quests = ByteNet.array(ByteNet.struct({
					id = ByteNet.string,
					progress = ByteNet.uint16,
					target = ByteNet.uint16,
					reward = ByteNet.uint32,
					claimed = ByteNet.bool,
				})),
			}),
		}),
		QuestResult = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				result = ByteNet.uint8,
				reward = ByteNet.uint32,
			}),
		}),
	}
end)

return table.freeze({
	Action = Action,
	ResultCode = ResultCode,
	Packets = Packets,
})
