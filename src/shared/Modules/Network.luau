--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

local NAMESPACE_NAME = "HundredDaysMoon"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local WorldItemAction = table.freeze({
	BeginDrag = 1,
	EndDrag = 2,
})

local SackAction = table.freeze({
	StoreDragged = 1,
	DropLast = 2,
	StoreWorldItem = 3,
})

local ConsumableAction = table.freeze({
	Eat = 1,
})

local DragReason = table.freeze({
	None = 0,
	Invalid = 1,
	TooFar = 2,
	Busy = 3,
	NotAlive = 4,
	Stale = 5,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		LoadoutRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				slot = ByteNet.uint8,
			}),
		}),
		MiningRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				target = ByteNet.optional(ByteNet.inst),
			}),
		}),
		WorldItemRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				item = ByteNet.optional(ByteNet.inst),
				revision = ByteNet.uint16,
			}),
		}),
		WorldItemUpdate = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint16,
				position = ByteNet.vec3,
			}),
			reliabilityType = "unreliable",
		}),
		DragState = ByteNet.definePacket({
			value = ByteNet.struct({
				accepted = ByteNet.bool,
				item = ByteNet.optional(ByteNet.inst),
				revision = ByteNet.uint16,
				reason = ByteNet.uint8,
			}),
		}),
		SackRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				item = ByteNet.optional(ByteNet.inst),
			}),
		}),
		SprintRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				enabled = ByteNet.bool,
			}),
		}),
		ConsumableRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				item = ByteNet.optional(ByteNet.inst),
			}),
		}),
	}
end)

return table.freeze({
	Packets = Packets,
	WorldItemAction = WorldItemAction,
	SackAction = SackAction,
	ConsumableAction = ConsumableAction,
	DragReason = DragReason,
})
