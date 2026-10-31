--!strict

export type Input = {
	action: any,
	state: string?,
	now: number,
	startAt: number?,
	fadeOutAt: number?,
	eligible: boolean,
	alreadyReady: boolean,
	alreadySkipped: boolean,
	skipEnabledAfterSeconds: number,
}

local Action = table.freeze({
	Ready = 1,
	Skip = 2,
})

local PENDING = "Pending"
local PLAYING = "Playing"

local Rules = { Action = Action }

function Rules.IsTooSoon(now: number, previousAt: number?, minimumInterval: number): boolean
	return previousAt ~= nil and now - previousAt < minimumInterval
end

-- Returns "Ready" or "Skip" when the request should count, otherwise nil. Clients send
-- only an action number, so everything else here comes from server state.
function Rules.Resolve(input: Input): ("Ready" | "Skip")?
	if not input.eligible then
		return nil
	end
	if input.action == Action.Ready then
		return if input.state == PENDING and not input.alreadyReady then "Ready" else nil
	elseif input.action == Action.Skip then
		local startAt, fadeOutAt = input.startAt, input.fadeOutAt
		if input.state ~= PLAYING or input.alreadySkipped or startAt == nil or fadeOutAt == nil then
			return nil
		end
		local open = input.now >= startAt + input.skipEnabledAfterSeconds and input.now < fadeOutAt
		return if open then "Skip" else nil
	end
	return nil
end

return table.freeze(Rules)
