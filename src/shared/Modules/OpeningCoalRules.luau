--!strict

export type Entry = { generation: number, status: "Missing" | "Present" | "Processed" }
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

return Rules
