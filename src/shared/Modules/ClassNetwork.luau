--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

export type Command = {
	action: number,
	requestId: number,
	classId: string,
	expectedRevision: number,
	shopOpen: boolean,
}
export type Snapshot = {
	requestId: number,
	snapshotSequence: number,
	revision: number,
	ready: boolean,
	starDust: number,
	equippedClassId: string,
	ownedClassIds: { string },
	busy: boolean,
	message: string,
	stockReady: boolean,
	stockDay: number,
	stockRollSerial: number,
	inStockClassIds: { string },
	resetAt: number,
	luckyAvailable: boolean,
	-- Saved Lucky Rerolls, and whether rerolls are banned in the player's region.
	luckyRerolls: number,
	randomRestricted: boolean,
	resultRequestId: number,
	resultCode: string,
}

local NAMESPACE_NAME = "HundredDaysMoonClasses"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local Action = table.freeze({
	Sync = 1,
	Unlock = 2,
	Equip = 3,
	Reroll = 4,
	LuckyReroll = 5,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		ClassCommand = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				requestId = ByteNet.uint32,
				classId = ByteNet.string,
				expectedRevision = ByteNet.uint32,
				shopOpen = ByteNet.bool,
			}),
		}),
		ClassSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				snapshotSequence = ByteNet.uint32,
				revision = ByteNet.uint32,
				stockReady = ByteNet.bool,
				stockDay = ByteNet.float64,
				stockRollSerial = ByteNet.float64,
				inStockClassIds = ByteNet.array(ByteNet.string),
				resetAt = ByteNet.float64,
				luckyAvailable = ByteNet.bool,
				luckyRerolls = ByteNet.uint16,
				randomRestricted = ByteNet.bool,
				resultRequestId = ByteNet.uint32,
				resultCode = ByteNet.string,
				ready = ByteNet.bool,
				starDust = ByteNet.float64,
				equippedClassId = ByteNet.string,
				ownedClassIds = ByteNet.array(ByteNet.string),
				busy = ByteNet.bool,
				message = ByteNet.string,
			}),
		}),
	}
end)

return table.freeze({
	Action = Action,
	Packets = Packets,
})
