--!strict

-- A Day 1 lesson's payoff (DayOneLessons), as a one-shot signal. The HUD views and the client
-- effects controller each show their part (a bar or slot pulse, the shield pulse, the camera
-- turn) without the shared guidance UI requiring client code.

export type Listener = (payoffId: string) -> ()

local listeners: { Listener } = {}

local GuidancePayoffs = {}

function GuidancePayoffs.Connect(listener: Listener): () -> ()
	table.insert(listeners, listener)
	return function(): ()
		local index = table.find(listeners, listener)
		if index ~= nil then
			table.remove(listeners, index)
		end
	end
end

function GuidancePayoffs.Fire(payoffId: string): ()
	-- A listener can disconnect itself while the payoff is delivered.
	for _, listener in table.clone(listeners) do
		task.spawn(listener, payoffId)
	end
end

return GuidancePayoffs
