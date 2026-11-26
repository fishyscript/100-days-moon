--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)

export type Snapshot = {
	revision: number,
	state: number,
	result: number,
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDustEarned: number,
	starDustBalance: number,
	elapsedSeconds: number,
	readyCount: number,
	partySize: number,
	returnAt: number,
	message: string,
}
type Listener = () -> ()
local snapshot: Snapshot? = nil
local readySent = false
local listeners: { [Listener]: boolean } = {}
local RunRecapStore = {}

local function notify(): ()
	for listener in listeners do
		listener()
	end
end

function RunRecapStore.GetSnapshot(): Snapshot?
	return snapshot
end

function RunRecapStore.IsReadySent(): boolean
	return readySent
end

-- Only FoundationUIClient publishes here, after validating the packet revision.
function RunRecapStore.Update(value: Snapshot): ()
	if value.state == FoundationNetwork.RunRecapState.Hidden then
		snapshot, readySent = nil, false
	else
		snapshot = table.freeze(table.clone(value))
	end
	notify()
end

function RunRecapStore.RequestReady(): boolean
	local current = snapshot
	if current == nil or current.state ~= FoundationNetwork.RunRecapState.Ready or readySent then
		return false
	end
	-- Latch before notifying observers or sending, including reentrant activation.
	readySent = true
	FoundationNetwork.Packets.RunRecapReady.send(true)
	notify()
	return true
end

-- A Play Again vote replaces Back to Lobby on the server, so the Return button comes back
-- (spec starter-bracelet-and-replay; full review, 2026-11-25).
function RunRecapStore.ClearReady(): ()
	if readySent then
		readySent = false
		notify()
	end
end

function RunRecapStore.Subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	return function(): ()
		listeners[listener] = nil
	end
end

function RunRecapStore.Reset(): ()
	snapshot, readySent = nil, false
	notify()
end

return table.freeze(RunRecapStore)
