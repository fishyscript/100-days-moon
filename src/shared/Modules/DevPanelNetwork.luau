--!strict

-- Dev panel packets (docs/specs/dev-panel.md "Remote and validation"). Only the game place
-- defines this namespace, so the lobby client must never require it. The game client requires it
-- lazily, and only for a player the server marked DevPanelAllowed.
--
-- Every field is always sent; the server reads only the fields the action uses
-- (DevPanelRules.ReadRequest) and treats all of them as hostile.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ByteNet = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ByteNet"))

export type Command = {
	requestId: number,
	action: number,
	number: number,
	choice: string,
	position: Vector3,
	flag: boolean,
}

export type Result = {
	requestId: number,
	code: number,
	detail: string,
}

local NAMESPACE_NAME = "HundredDaysMoonDevPanel"

if RunService:IsClient() then
	local storage = ReplicatedStorage:WaitForChild("BytenetStorage")
	local namespaceValue = storage:WaitForChild(NAMESPACE_NAME) :: StringValue
	while namespaceValue.Value == "" do
		namespaceValue:GetPropertyChangedSignal("Value"):Wait()
	end
end

local Packets = ByteNet.defineNamespace(NAMESPACE_NAME, function()
	return {
		DevCommand = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				action = ByteNet.uint8,
				number = ByteNet.float64,
				choice = ByteNet.string,
				position = ByteNet.vec3,
				flag = ByteNet.bool,
			}),
		}),
		DevResult = ByteNet.definePacket({
			value = ByteNet.struct({
				requestId = ByteNet.uint32,
				code = ByteNet.uint8,
				detail = ByteNet.string,
			}),
		}),
	}
end)

return table.freeze({
	Packets = Packets,
})
