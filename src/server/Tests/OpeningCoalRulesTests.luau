--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.OpeningCoalRules)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local n = 0
	local function expect(ok: boolean, message: string)
		assert(ok, message)
		n += 1
	end
	local state = Rules.NewState()
	expect(Rules.Register(state, "vein/Small/1"), "first mined identity must register")
	expect(not Rules.Register(state, "vein/Small/1"), "duplicate mining callback must not mint more Coal")
	local generation = Rules.Bind(state, "vein/Small/1")
	expect(generation == 1, "first physical binding")
	expect(Rules.Bind(state, "vein/Small/1") == nil, "live piece cannot duplicate")
	expect(not Rules.Retire(state, "vein/Small/1", 2, false), "stale physical callback cannot lose a live piece")
	expect(Rules.Retire(state, "vein/Small/1", 1, false), "lost unprocessed piece becomes recoverable")
	expect(Rules.Bind(state, "vein/Small/1") == 2, "restored piece has a new physical generation")
	expect(not Rules.Retire(state, "vein/Small/1", 1, true), "old piece cannot consume replacement")
	expect(Rules.Retire(state, "vein/Small/1", 2, true), "processed identity retired once")
	expect(Rules.Bind(state, "vein/Small/1") == nil, "processed coal must never replenish spent material")
	expect(not Rules.Register(state, "vein/Small/1"), "consumed identity cannot be registered again")
	expect(Rules.Register(state, "vein/Small/2"), "each piece in a multi-drop stage is distinct")
	expect(Rules.Bind(state, "vein/Small/2") == 1, "one piece consumed does not consume its neighbor")
	return { casesTested = n }
end
return Tests
