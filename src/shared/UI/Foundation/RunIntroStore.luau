--!strict

export type State = {
	active: boolean,
	caption: string,
	-- Typewriter: graphemes visible when the caption appears, and seconds to type the rest.
	captionVisibleFrom: number,
	captionTypeSeconds: number,
	skipVisible: boolean,
	skipLabel: string,
	titleAlpha: number,
	titleSeconds: number,
	lineAlpha: number,
	lineSeconds: number,
	revision: number,
}

export type StateUpdate = {
	active: boolean?,
	caption: string?,
	captionVisibleFrom: number?,
	captionTypeSeconds: number?,
	skipVisible: boolean?,
	skipLabel: string?,
	titleAlpha: number?,
	titleSeconds: number?,
	lineAlpha: number?,
	lineSeconds: number?,
}

type Listener = (State) -> ()

local DEFAULT_STATE: State = table.freeze({
	active = false,
	caption = "",
	captionVisibleFrom = 0,
	captionTypeSeconds = 0,
	skipVisible = false,
	skipLabel = "",
	titleAlpha = 0,
	titleSeconds = 0,
	lineAlpha = 0,
	lineSeconds = 0,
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
		captionVisibleFrom = if update.captionVisibleFrom == nil
			then state.captionVisibleFrom
			else update.captionVisibleFrom,
		captionTypeSeconds = if update.captionTypeSeconds == nil
			then state.captionTypeSeconds
			else update.captionTypeSeconds,
		skipVisible = if update.skipVisible == nil then state.skipVisible else update.skipVisible,
		skipLabel = if update.skipLabel == nil then state.skipLabel else update.skipLabel,
		titleAlpha = if update.titleAlpha == nil then state.titleAlpha else update.titleAlpha,
		titleSeconds = if update.titleSeconds == nil then state.titleSeconds else update.titleSeconds,
		lineAlpha = if update.lineAlpha == nil then state.lineAlpha else update.lineAlpha,
		lineSeconds = if update.lineSeconds == nil then state.lineSeconds else update.lineSeconds,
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
		captionVisibleFrom = DEFAULT_STATE.captionVisibleFrom,
		captionTypeSeconds = DEFAULT_STATE.captionTypeSeconds,
		skipVisible = DEFAULT_STATE.skipVisible,
		skipLabel = DEFAULT_STATE.skipLabel,
		titleAlpha = DEFAULT_STATE.titleAlpha,
		titleSeconds = DEFAULT_STATE.titleSeconds,
		lineAlpha = DEFAULT_STATE.lineAlpha,
		lineSeconds = DEFAULT_STATE.lineSeconds,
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
