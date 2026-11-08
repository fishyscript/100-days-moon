--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassNetwork = require(ReplicatedStorage.Shared.Modules.ClassNetwork)
export type Snapshot = ClassNetwork.Snapshot
local Controller = { Priority = 85 }
local changed = Instance.new("BindableEvent")
local initialized = false
local sequence = 0
local lastSnapshotSequence: number? = nil
local awaitingRequest: number? = nil
local shopOpen = false
local expiryWake: thread? = nil
local timeoutWake: thread? = nil
local snapshot: Snapshot = {
	requestId = 0,
	snapshotSequence = 0,
	revision = 0,
	ready = false,
	starDust = 0,
	equippedClassId = GameConfig.CLASSES.DEFAULT_CLASS_ID,
	ownedClassIds = {},
	busy = false,
	message = "",
	stockReady = false,
	stockDay = -1,
	stockRollSerial = 0,
	inStockClassIds = {},
	resetAt = 0,
	luckyAvailable = false,
	luckyRerolls = 0,
	randomRestricted = false,
	resultRequestId = 0,
	resultCode = "",
}
local function copySnapshot(value: Snapshot): Snapshot
	local result = table.clone(value)
	result.ownedClassIds = table.clone(value.ownedClassIds)
	result.inStockClassIds = table.clone(value.inStockClassIds)
	return result
end
function Controller.GetSnapshot(): Snapshot
	local result = copySnapshot(snapshot)
	result.busy = snapshot.busy or awaitingRequest ~= nil
	result.stockReady = snapshot.stockReady and snapshot.resetAt > os.time()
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
local function send(action: number, requestId: number, classId: string)
	ClassNetwork.Packets.ClassCommand.send({
		action = action,
		requestId = requestId,
		classId = classId,
		expectedRevision = snapshot.revision,
		shopOpen = shopOpen,
	})
end
function Controller.Sync()
	send(ClassNetwork.Action.Sync, nextRequestId(), "")
end
local function scheduleExpiry()
	if expiryWake then
		task.cancel(expiryWake)
		expiryWake = nil
	end
	if not shopOpen or not snapshot.ready or not snapshot.stockReady then
		return
	end
	local seconds = snapshot.resetAt - os.time()
	if seconds <= 0 then
		return
	end
	expiryWake = task.delay(seconds, function()
		expiryWake = nil
		snapshot.stockReady = false
		publish()
		Controller.Sync()
	end)
end
function Controller.SetMenuOpen(open: boolean)
	if shopOpen == open then
		return
	end
	shopOpen = open
	scheduleExpiry()
	publish()
	Controller.Sync()
end
local function canAct(): boolean
	return snapshot.ready
		and snapshot.stockReady
		and snapshot.resetAt > os.time()
		and not snapshot.busy
		and awaitingRequest == nil
end
local function request(action: number, classId: string): boolean
	local requestId = nextRequestId()
	awaitingRequest = requestId
	snapshot.message = ""
	publish()
	send(action, requestId, classId)
	timeoutWake = task.delay(GameConfig.CLASSES.SHOP.CLIENT_REQUEST_TIMEOUT_SECONDS, function()
		timeoutWake = nil
		if awaitingRequest == requestId then
			-- Keep the correlation across timeout and view closure; reads recover either outcome.
			snapshot.ready = false
			snapshot.message = "RECONNECTING TO CLASS REGISTRY"
			publish()
			Controller.Sync()
		end
	end)
	return true
end
function Controller.RequestAction(classId: string): boolean
	local definition = GameConfig.CLASSES.DEFINITIONS[classId]
	if not canAct() or definition == nil then
		return false
	end
	local owned = table.find(snapshot.ownedClassIds, classId) ~= nil
	if snapshot.equippedClassId == classId then
		return false
	end
	-- An exclusive class is earned, never bought: it can only be equipped once owned.
	local buyable = table.find(GameConfig.CLASSES.SHOP_ORDER, classId) ~= nil
	if
		not owned
		and (not buyable or snapshot.starDust < definition.cost or table.find(snapshot.inStockClassIds, classId) == nil)
	then
		return false
	end
	return request(if owned then ClassNetwork.Action.Equip else ClassNetwork.Action.Unlock, classId)
end
function Controller.RequestReroll(lucky: boolean): boolean
	if
		not canAct()
		or (lucky and not snapshot.luckyAvailable)
		or (not lucky and snapshot.starDust < GameConfig.CLASSES.SHOP.REROLL_COST)
	then
		return false
	end
	return request(if lucky then ClassNetwork.Action.LuckyReroll else ClassNetwork.Action.Reroll, "")
end
function Controller.Init()
	if initialized then
		return
	end
	initialized = true
	ClassNetwork.Packets.ClassSnapshot.listen(function(data: Snapshot)
		if lastSnapshotSequence ~= nil then
			-- uint32 sequence order, including wrap; distances of half a range are ambiguous.
			local distance = (data.snapshotSequence - lastSnapshotSequence) % 4294967296
			if distance == 0 or distance >= 2147483648 then
				return
			end
		end
		lastSnapshotSequence = data.snapshotSequence
		if data.resultRequestId == awaitingRequest and data.resultCode ~= "" then
			awaitingRequest = nil
			if timeoutWake then
				task.cancel(timeoutWake)
				timeoutWake = nil
			end
		end
		snapshot = copySnapshot(data)
		scheduleExpiry()
		publish()
	end)
end
function Controller.Start()
	Controller.Sync()
	while true do
		task.wait(GameConfig.CLASSES.SHOP.CLIENT_SYNC_RETRY_SECONDS)
		if
			not snapshot.ready
			or snapshot.busy
			or awaitingRequest ~= nil
			or (shopOpen and not Controller.GetSnapshot().stockReady)
		then
			Controller.Sync()
		end
	end
end
return Controller
