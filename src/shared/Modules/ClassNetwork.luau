--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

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
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		ClassCommand = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				requestId = ByteNet.uint32,
				classId = ByteNet.string,
			}),
		}),
		ClassSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				revision = ByteNet.uint32,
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
