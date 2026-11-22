--!strict

-- Missing: lost and waiting to respawn. Present: a live piece of the given generation. Held: in a
-- bracelet, so not lost (docs/specs/bracelet-crew-coal.md). Processed: ground, never comes back.
export type Entry = { generation: number, status: "Missing" | "Present" | "Held" | "Processed" }
export type State = { [string]: Entry }
local Rules = {}

function Rules.NewState(): State
	return {}
end

function Rules.Register(state: State, identity: string): boolean
	if state[identity] ~= nil then
		return false
	end
	state[identity] = { generation = 0, status = "Missing" }
	return true
end

function Rules.Bind(state: State, identity: string): number?
	local entry = state[identity]
	if entry == nil or entry.status ~= "Missing" then
		return nil
	end
	entry.generation += 1
	entry.status = "Present"
	return entry.generation
end

function Rules.Retire(state: State, identity: string, generation: number, processed: boolean): boolean
	local entry = state[identity]
	if entry == nil or entry.status ~= "Present" or entry.generation ~= generation then
		return false
	end
	entry.status = if processed then "Processed" else "Missing"
	return true
end

-- The live piece went into a bracelet.
function Rules.Hold(state: State, identity: string, generation: number): boolean
	local entry = state[identity]
	if entry == nil or entry.status ~= "Present" or entry.generation ~= generation then
		return false
	end
	entry.status = "Held"
	return true
end

-- A held piece came back out of a bracelet as a new physical piece.
function Rules.Release(state: State, identity: string): number?
	local entry = state[identity]
	if entry == nil or entry.status ~= "Held" then
		return nil
	end
	entry.generation += 1
	entry.status = "Present"
	return entry.generation
end

function Rules.IsHeld(state: State, identity: string): boolean
	local entry = state[identity]
	return entry ~= nil and entry.status == "Held"
end

return Rules
