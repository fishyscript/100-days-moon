--!strict

-- Lobby shop packets (docs/specs/lobby-shop.md "Remotes"). Purchases need no
-- packet: the client opens Roblox's own prompt and only ProcessReceipt grants.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

export type Request = {
	action: number,
	requestId: number,
	code: string,
}

export type Snapshot = {
	revision: number,
	starDust: number,
	luckyRerolls: number,
	starterBought: boolean,
	dealKey: string,
	dealBought: boolean,
	nextResetAt: number,
	randomRestricted: boolean,
	ownedPasses: { string },
}

export type Result = {
	requestId: number,
	result: number,
	productKey: string,
	coins: number,
	lucky: number,
}

local NAMESPACE_NAME = "HundredDaysMoonShop"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local Action = table.freeze({
	Sync = 1,
	Redeem = 2,
})

-- requestId 0 on a Result means a purchase grant rather than a Redeem answer.
local ResultCode = table.freeze({
	Granted = 1,
	AlreadyUsed = 2,
	Expired = 3,
	Invalid = 4,
	RateLimited = 5,
	NotReady = 6,
	SaveFailed = 7,
})

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		ShopRequest = ByteNet.definePacket({
			value = ByteNet.struct({
				action = ByteNet.uint8,
				requestId = ByteNet.uint32,
				code = ByteNet.string,
			}),
		}),
		ShopSnapshot = ByteNet.definePacket({
			value = ByteNet.struct({
				revision = ByteNet.uint32,
				starDust = ByteNet.float64,
				luckyRerolls = ByteNet.uint16,
				starterBought = ByteNet.bool,
				dealKey = ByteNet.string,
				dealBought = ByteNet.bool,
				nextResetAt = ByteNet.float64,
				randomRestricted = ByteNet.bool,
				ownedPasses = ByteNet.array(ByteNet.string),
			}),
		}),
		ShopResult = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				result = ByteNet.uint8,
				productKey = ByteNet.string,
				coins = ByteNet.float64,
				lucky = ByteNet.uint16,
			}),
		}),
	}
end)

return table.freeze({
	Action = Action,
	ResultCode = ResultCode,
	Packets = Packets,
})
