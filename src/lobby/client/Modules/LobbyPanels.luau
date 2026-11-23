--!strict

-- One main lobby panel at a time (QA hotfix 8: the Index stacked over Daily Rewards and Quests).
-- Each panel registers how to close itself and calls Opening as it opens; every other
-- registered panel closes. No requires, so any controller can use it without a cycle.

local LobbyPanels = {}

local closers: { [string]: () -> () } = {}

-- Returns a function that unregisters this close (only if it is still the registered one).
function LobbyPanels.Register(name: string, close: () -> ()): () -> ()
	closers[name] = close
	return function(): ()
		if closers[name] == close then
			closers[name] = nil
		end
	end
end

-- Closes every registered panel except `name`.
function LobbyPanels.Opening(name: string): ()
	local others: { () -> () } = {}
	for other, close in closers do
		if other ~= name then
			table.insert(others, close)
		end
	end
	for _, close in others do
		close()
	end
end

return table.freeze(LobbyPanels)
