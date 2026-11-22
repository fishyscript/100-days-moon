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

	-- Bracelet storage (docs/specs/bracelet-crew-coal.md): a stored piece is held, not lost.
	expect(Rules.Register(state, "vein/Small/3"), "third piece registers")
	expect(Rules.Bind(state, "vein/Small/3") == 1, "third piece binds")
	expect(not Rules.Hold(state, "vein/Small/3", 2), "a stale generation cannot be stored")
	expect(not Rules.IsHeld(state, "vein/Small/3"), "a live piece is not held")
	expect(Rules.Hold(state, "vein/Small/3", 1), "the live piece goes into a bracelet")
	expect(Rules.IsHeld(state, "vein/Small/3"), "a stored piece is held")
	expect(Rules.Bind(state, "vein/Small/3") == nil, "recovery cannot respawn a held piece")
	expect(not Rules.Retire(state, "vein/Small/3", 1, false), "a late loss callback cannot unhold it")
	expect(not Rules.Hold(state, "vein/Small/3", 1), "a held piece cannot be stored twice")
	expect(Rules.Release(state, "vein/Small/3") == 2, "dropped from the bracelet as a new generation")
	expect(Rules.Release(state, "vein/Small/3") == nil, "one stored piece comes out once")
	expect(not Rules.Retire(state, "vein/Small/3", 1, false), "the stored generation cannot lose the dropped piece")
	expect(Rules.Retire(state, "vein/Small/3", 2, false), "a dropped piece can still be lost")
	expect(Rules.Bind(state, "vein/Small/3") == 3, "and recovered")
	expect(Rules.Hold(state, "vein/Small/3", 3), "stored again")
	expect(Rules.Release(state, "vein/Small/3") == 4, "and dropped again")
	expect(Rules.Retire(state, "vein/Small/3", 4, true), "then ground")
	expect(Rules.Release(state, "vein/Small/3") == nil, "processed coal never leaves a bracelet")
	expect(not Rules.Hold(state, "vein/Small/3", 4), "processed coal cannot be stored")
	expect(not Rules.Hold(state, "unknown", 1) and Rules.Release(state, "unknown") == nil, "unknown identity")
	expect(not Rules.IsHeld(state, "unknown"), "unknown identity is not held")
	return { casesTested = n }
end
return Tests
