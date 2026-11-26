--!strict

-- Pure rules for Play Again (Same Team) on the end screen (spec starter-bracelet-and-replay,
-- part 3): when the vote ends, who goes to a new run together, and which arrivals the game
-- server accepts.
local PlayAgainRules = {}

export type Resolution = {
	done: boolean,
	voters: { number },
	others: { number },
}

-- `connected` are the participants still on the end screen. Each has voted Play Again, pressed
-- Back to Lobby, or neither. The vote ends when nobody is left, everyone has chosen, or the
-- deadline passes (a NaN clock never ends it early, so the caller's deadline still applies).
-- Voters go together; everyone else (Back to Lobby or no choice) goes to the lobby.
function PlayAgainRules.Resolve(
	connected: { number },
	votes: { [number]: boolean },
	lobbyReady: { [number]: boolean },
	now: number,
	deadline: number
): Resolution
	local voters: { number } = {}
	local others: { number } = {}
	local undecided = 0
	for _, userId in connected do
		if votes[userId] then
			table.insert(voters, userId)
		else
			table.insert(others, userId)
			if not lobbyReady[userId] then
				undecided += 1
			end
		end
	end
	local timedOut = now == now and deadline == deadline and now >= deadline
	return {
		done = #connected == 0 or undecided == 0 or timedOut,
		voters = voters,
		others = others,
	}
end

-- Players arrive from the lobby, or from a finished run of this game through Play Again. Any
-- other source is refused before the route is read. The route itself (a Reserved route for this
-- job that lists the player) still decides whether they may join.
function PlayAgainRules.IsAcceptedJoinSource(
	sourcePlaceId: unknown,
	source: unknown,
	lobbyPlaceId: number,
	gamePlaceId: number,
	rematchSource: string
): boolean
	if sourcePlaceId == lobbyPlaceId then
		return true
	end
	return sourcePlaceId == gamePlaceId and source == rematchSource
end

return table.freeze(PlayAgainRules)
