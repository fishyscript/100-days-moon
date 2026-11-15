--!strict
-- The lobby's pending run recap (RejoinSystem's PendingRunRecapSnapshot) for the results
-- card. FoundationUIClient owns the packet and publishes each validated snapshot here, as
-- it does for the game's RunRecapStore.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LobbyResultsConfig = require(ReplicatedStorage.Shared.Config.LobbyResultsConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)

export type Snapshot = {
	revision: number,
	state: number,
	result: number,
	runId: string,
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDustEarned: number,
	starDustBalance: number,
	message: string,
	newIndexEntries: number,
}
type Listener = () -> ()

local STATES = FoundationNetwork.PendingRunRecapState
local snapshot: Snapshot? = nil
-- The snapshot revision the last acknowledgement was sent for; cleared by any new snapshot.
local sentRevision: number? = nil
local retryThread: thread? = nil
local listeners: { [Listener]: boolean } = {}
local PendingRecapStore = {}

local function notify(): ()
	for listener in listeners do
		listener()
	end
end

local function clearSent(): ()
	sentRevision = nil
	if retryThread then
		task.cancel(retryThread)
		retryThread = nil
	end
end

function PendingRecapStore.GetSnapshot(): Snapshot?
	return snapshot
end

-- True from a Continue press until the server answers or the retry window passes.
function PendingRecapStore.IsAcknowledging(): boolean
	local current = snapshot
	return current ~= nil and sentRevision == current.revision
end

-- Only FoundationUIClient publishes here, after validating the packet revision.
function PendingRecapStore.Update(value: Snapshot): ()
	clearSent()
	snapshot = if value.state == STATES.Hidden then nil else table.freeze(table.clone(value))
	notify()
end

function PendingRecapStore.RequestAcknowledge(): boolean
	local current = snapshot
	if current == nil or current.state ~= STATES.Ready or sentRevision == current.revision then
		return false
	end
	-- Latch before notifying or sending, including reentrant activation.
	clearSent()
	sentRevision = current.revision
	retryThread = task.delay(LobbyResultsConfig.ACKNOWLEDGE_RETRY_SECONDS, function(): ()
		retryThread = nil
		if snapshot == current and sentRevision == current.revision then
			sentRevision = nil
			notify()
		end
	end)
	FoundationNetwork.Packets.PendingRunRecapCommand.send({
		action = FoundationNetwork.PendingRunRecapCommandAction.Acknowledge,
		revision = current.revision,
		runId = current.runId,
	})
	notify()
	return true
end

function PendingRecapStore.Subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	return function(): ()
		listeners[listener] = nil
	end
end

function PendingRecapStore.Reset(): ()
	clearSent()
	snapshot = nil
	notify()
end

return table.freeze(PendingRecapStore)
