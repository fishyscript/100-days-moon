--!strict

export type State = {
	observed: { [string]: boolean },
	active: boolean,
	attempt: number,
	startedAt: number,
	firstHitAt: number?,
	hits: number,
	kills: number,
	damage: number,
}

export type Summary = {
	attempt: number,
	durationSeconds: number,
	firstHitSeconds: number?,
	hits: number,
	kills: number,
	damage: number,
}

local Rules = {}
local SOURCES = table.freeze({
	OwnCraft = true,
	TeammateCraft = true,
	TeammateGift = true,
	OwnDrop = true,
	WorldPickup = true,
	Fallback = true,
	Unknown = true,
})

local function finite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function Rules.IsFirstContactSource(sourceId: string?): boolean
	return type(sourceId) == "string" and string.match(sourceId, "^Raid/FirstContact/Wave/[1-9]%d*$") ~= nil
end

function Rules.New(): State
	return {
		observed = {},
		active = false,
		attempt = 0,
		startedAt = 0,
		firstHitAt = nil,
		hits = 0,
		kills = 0,
		damage = 0,
	}
end

function Rules.RecordOnce(state: State, key: string): boolean
	if key == "" or state.observed[key] then
		return false
	end
	state.observed[key] = true
	return true
end

function Rules.RecordCraft(state: State, recipeId: string): boolean
	return recipeId ~= "" and Rules.RecordOnce(state, `Craft:{recipeId}`)
end

function Rules.RecordWeapon(state: State, source: string, itemType: string): boolean
	return (SOURCES :: { [string]: boolean })[source] == true
		and itemType ~= ""
		and Rules.RecordOnce(state, `Weapon:{source}:{itemType}`)
end

function Rules.BeginEncounter(state: State, now: number): boolean
	if state.active or not finite(now) then
		return false
	end
	state.active = true
	state.attempt += 1
	state.startedAt = now
	state.firstHitAt = nil
	state.hits = 0
	state.kills = 0
	state.damage = 0
	return true
end

function Rules.RecordCombat(state: State, actionId: string, damage: number, now: number): (boolean, number?)
	if not state.active or not finite(now) or now < state.startedAt or not finite(damage) or damage < 0 then
		return false, nil
	end
	if actionId == "Kill" then
		state.kills += 1
		return true, nil
	elseif actionId ~= "Hit" then
		return false, nil
	end
	state.hits += 1
	state.damage += damage
	if state.firstHitAt == nil then
		state.firstHitAt = now
		return true, now - state.startedAt
	end
	return true, nil
end

function Rules.FinishEncounter(state: State, now: number): Summary?
	if not state.active or not finite(now) or now < state.startedAt then
		return nil
	end
	state.active = false
	return {
		attempt = state.attempt,
		durationSeconds = now - state.startedAt,
		firstHitSeconds = if state.firstHitAt ~= nil then state.firstHitAt - state.startedAt else nil,
		hits = state.hits,
		kills = state.kills,
		damage = state.damage,
	}
end

return table.freeze(Rules)
