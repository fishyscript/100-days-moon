--!strict

export type State = {
	active: boolean,
	angleRadians: number,
	kind: number,
	revision: number,
}

type Listener = (State) -> ()

local DEFAULT_STATE: State = table.freeze({
	active = false,
	angleRadians = 0,
	kind = 0,
	revision = 0,
})

local state = DEFAULT_STATE
local listeners: { [Listener]: boolean } = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function notify(nextState: State)
	for listener in listeners do
		local ok, failure = pcall(function()
			listener(nextState)
		end)
		if not ok then
			warn(`[CombatDamageStore] Listener failed: {tostring(failure)}`)
		end
	end
end

local CombatDamageStore = {}

function CombatDamageStore.GetSnapshot(): State
	return state
end

function CombatDamageStore.Pulse(angleRadians: number, kind: number): State
	if not isFiniteNumber(angleRadians) then
		return state
	end
	state = table.freeze({
		active = true,
		angleRadians = angleRadians,
		kind = kind,
		revision = state.revision + 1,
	})
	notify(state)
	return state
end

function CombatDamageStore.Hide(expectedRevision: number?): State
	if expectedRevision ~= nil and state.revision ~= expectedRevision then
		return state
	end
	state = table.freeze({
		active = false,
		angleRadians = state.angleRadians,
		kind = state.kind,
		revision = state.revision + 1,
	})
	notify(state)
	return state
end

function CombatDamageStore.Subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	local connected = true
	return function()
		if not connected then
			return
		end
		connected = false
		listeners[listener] = nil
	end
end

function CombatDamageStore.Reset(): State
	state = table.freeze({
		active = DEFAULT_STATE.active,
		angleRadians = DEFAULT_STATE.angleRadians,
		kind = DEFAULT_STATE.kind,
		revision = state.revision + 1,
	})
	notify(state)
	return state
end

return table.freeze(CombatDamageStore)
