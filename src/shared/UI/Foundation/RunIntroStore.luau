--!strict

export type State = {
	active: boolean,
	caption: string,
	skipVisible: boolean,
	skipLabel: string,
	revision: number,
}

export type StateUpdate = {
	active: boolean?,
	caption: string?,
	skipVisible: boolean?,
	skipLabel: string?,
}

type Listener = (State) -> ()

local DEFAULT_STATE: State = table.freeze({
	active = false,
	caption = "",
	skipVisible = false,
	skipLabel = "",
	revision = 0,
})

local state = DEFAULT_STATE
local listeners: { [Listener]: boolean } = {}
local skipListeners: { [() -> ()]: boolean } = {}

local RunIntroStore = {}

function RunIntroStore.GetSnapshot(): State
	return state
end

function RunIntroStore.SetState(update: StateUpdate): State
	local nextState: State = table.freeze({
		active = if update.active == nil then state.active else update.active,
		caption = if update.caption == nil then state.caption else update.caption,
		skipVisible = if update.skipVisible == nil then state.skipVisible else update.skipVisible,
		skipLabel = if update.skipLabel == nil then state.skipLabel else update.skipLabel,
		revision = state.revision + 1,
	})
	state = nextState
	for listener in listeners do
		local ok, failure = pcall(function(): boolean
			listener(nextState)
			return true
		end)
		if not ok then
			warn(`[RunIntroStore] Listener failed: {tostring(failure)}`)
		end
	end
	return nextState
end

function RunIntroStore.Subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	return function()
		listeners[listener] = nil
	end
end

function RunIntroStore.Reset(): State
	return RunIntroStore.SetState({
		active = DEFAULT_STATE.active,
		caption = DEFAULT_STATE.caption,
		skipVisible = DEFAULT_STATE.skipVisible,
		skipLabel = DEFAULT_STATE.skipLabel,
	})
end

function RunIntroStore.PressSkip()
	for listener in skipListeners do
		task.spawn(listener)
	end
end

function RunIntroStore.OnSkipPressed(listener: () -> ()): () -> ()
	skipListeners[listener] = true
	return function()
		skipListeners[listener] = nil
	end
end

return table.freeze(RunIntroStore)
