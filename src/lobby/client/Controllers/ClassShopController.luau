--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassNetwork = require(ReplicatedStorage.Shared.Modules.ClassNetwork)

export type Snapshot = {
	requestId: number,
	revision: number,
	ready: boolean,
	starDust: number,
	equippedClassId: string,
	ownedClassIds: { string },
	busy: boolean,
	message: string,
}

local Controller = { Priority = 85 }
local changed = Instance.new("BindableEvent")
local initialized = false
local sequence = 0
local awaitingRequest: number? = nil
local snapshot: Snapshot = {
	requestId = 0,
	revision = 0,
	ready = false,
	starDust = 0,
	equippedClassId = GameConfig.CLASSES.DEFAULT_CLASS_ID,
	ownedClassIds = {},
	busy = false,
	message = "",
}

function Controller.GetSnapshot(): Snapshot
	local result = table.clone(snapshot)
	result.ownedClassIds = table.clone(snapshot.ownedClassIds)
	result.busy = snapshot.busy or awaitingRequest ~= nil
	return result
end

local function publish()
	changed:Fire(Controller.GetSnapshot())
end

function Controller.OnChanged(callback: (Snapshot) -> ()): RBXScriptConnection
	return changed.Event:Connect(callback)
end

local function nextRequestId(): number
	sequence = (sequence % 4294967295) + 1
	return sequence
end

function Controller.Sync()
	ClassNetwork.Packets.ClassCommand.send({
		action = ClassNetwork.Action.Sync,
		requestId = nextRequestId(),
		classId = "",
	})
end

function Controller.RequestAction(classId: string): boolean
	local definition = GameConfig.CLASSES.DEFINITIONS[classId]
	if definition == nil or not snapshot.ready or snapshot.busy or awaitingRequest ~= nil then
		return false
	end
	local owned = table.find(snapshot.ownedClassIds, classId) ~= nil
	if snapshot.equippedClassId == classId or (not owned and snapshot.starDust < definition.cost) then
		return false
	end
	local requestId = nextRequestId()
	awaitingRequest = requestId
	snapshot.message = ""
	publish()
	ClassNetwork.Packets.ClassCommand.send({
		action = if owned then ClassNetwork.Action.Equip else ClassNetwork.Action.Unlock,
		requestId = requestId,
		classId = classId,
	})
	-- A missing response prompts a read, never a repeated debit/equip command.
	task.delay(GameConfig.CLASSES.SHOP.CLIENT_REQUEST_TIMEOUT_SECONDS, function()
		if awaitingRequest == requestId then
			awaitingRequest = nil
			snapshot.ready = false
			snapshot.message = "RECONNECTING TO CLASS REGISTRY"
			publish()
			Controller.Sync()
		end
	end)
	return true
end

function Controller.Init()
	if initialized then
		return
	end
	initialized = true
	ClassNetwork.Packets.ClassSnapshot.listen(function(data: Snapshot)
		if data.requestId == awaitingRequest then
			awaitingRequest = nil
		end
		snapshot = data
		publish()
	end)
end

function Controller.Start()
	Controller.Sync()
	while true do
		task.wait(GameConfig.CLASSES.SHOP.CLIENT_SYNC_RETRY_SECONDS)
		if not snapshot.ready or snapshot.busy then
			Controller.Sync()
		end
	end
end

return Controller
