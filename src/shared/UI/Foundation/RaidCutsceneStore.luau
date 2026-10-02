--!strict

export type State = {
	active: boolean,
	blackAlpha: number,
	vignetteAlpha: number,
	inputBlocked: boolean,
	transitionSeconds: number,
	revision: number,
}

export type StateUpdate = {
	active: boolean?,
	blackAlpha: number?,
	vignetteAlpha: number?,
	inputBlocked: boolean?,
	transitionSeconds: number?,
}

type Listener = (State) -> ()

local DEFAULT_STATE: State = table.freeze({
	active = false,
	blackAlpha = 0,
	vignetteAlpha = 0,
	inputBlocked = false,
	transitionSeconds = 0,
	revision = 0,
})

local state = DEFAULT_STATE
local listeners: { [Listener]: boolean } = {}

local function finiteOrFallback(value: number?, fallback: number): number
	if value == nil or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function notify(nextState: State)
	for listener in listeners do
		local ok, failure = pcall(function(): boolean
			listener(nextState)
			return true
		end)
		if not ok then
			warn(`[RaidCutsceneStore] Listener failed: {tostring(failure)}`)
		end
	end
end

local RaidCutsceneStore = {}

function RaidCutsceneStore.GetSnapshot(): State
	return state
end

function RaidCutsceneStore.SetState(update: StateUpdate): State
	local nextState: State = table.freeze({
		active = if update.active == nil then state.active else update.active,
		blackAlpha = math.clamp(finiteOrFallback(update.blackAlpha, state.blackAlpha), 0, 1),
		vignetteAlpha = math.clamp(finiteOrFallback(update.vignetteAlpha, state.vignetteAlpha), 0, 1),
		inputBlocked = if update.inputBlocked == nil then state.inputBlocked else update.inputBlocked,
		transitionSeconds = math.max(0, finiteOrFallback(update.transitionSeconds, state.transitionSeconds)),
		revision = state.revision + 1,
	})
	state = nextState
	notify(nextState)
	return nextState
end

function RaidCutsceneStore.Subscribe(listener: Listener): () -> ()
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

function RaidCutsceneStore.Reset(): State
	return RaidCutsceneStore.SetState({
		active = DEFAULT_STATE.active,
		blackAlpha = DEFAULT_STATE.blackAlpha,
		vignetteAlpha = DEFAULT_STATE.vignetteAlpha,
		inputBlocked = DEFAULT_STATE.inputBlocked,
		transitionSeconds = DEFAULT_STATE.transitionSeconds,
	})
end

return table.freeze(RaidCutsceneStore)
