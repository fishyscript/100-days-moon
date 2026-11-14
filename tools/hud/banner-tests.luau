--!strict
local assertions = 0
local function expect(value: boolean, message: string): ()
	assert(value, message)
	assertions += 1
end
local function snapshot(): any
	return {
		runId = "a",
		active = true,
		normal = true,
		firstContact = false,
		recap = false,
		day = 5,
		revision = 1,
		startedAt = 10,
		raidId = "",
		raidNumber = 0,
		raidActive = false,
		shotId = "",
		cutscene = false,
		raidDay = false,
		preRaidDay = false,
	}
end
local pending = snapshot()
pending.day = 0
local baseline = Rules.New(pending)
pending.day = 5
expect(Rules.Step(baseline, pending) == nil, "initial replicated day establishes baseline")
pending.day = 6
expect(Rules.Step(baseline, pending) ~= nil, "day after initial replication announces")
pending = snapshot()
pending.day = 1
pending.revision = 0
pending.startedAt = 0
baseline = Rules.New(pending)
pending.revision = 1
expect(Rules.Step(baseline, pending) == nil, "revision alone is incomplete")
pending.startedAt = 30
expect(Rules.Step(baseline, pending) ~= nil, "timestamp arriving after revision still announces")
local s = snapshot()
local state = Rules.New(s)
expect(Rules.Step(state, s) == nil, "join never replays current day")
s.day = 9
local request = Rules.Step(state, s)
expect(request ~= nil and request.kind == "day" and request.day == 9, "rescue skip only latest day")
expect(Rules.Step(state, s) == nil, "day dedup")
s.day = 8
expect(Rules.Step(state, s) == nil, "day regression does not replay")
s.day = 9
expect(Rules.Step(state, s) == nil, "regressed day still deduped")
s = snapshot()
s.day = 1
s.normal = false
s.revision = 0
s.startedAt = 0
state = Rules.New(s)
s.revision = 1
s.startedAt = 20
expect(Rules.Step(state, s) == nil, "revision waits for normal run")
s.normal = true
request = Rules.Step(state, s)
expect(request ~= nil and request.kind == "day" and request.day == 1, "normal day one start")
expect(Rules.Step(state, s) == nil, "day one dedup")
state = Rules.New(s)
expect(Rules.Step(state, s) == nil, "day one rejoin baseline")
s.raidId = "raid1"
s.raidNumber = 1
s.cutscene = true
expect(Rules.Step(state, s) == nil, "no banner during black fade")
s.shotId = "raid1"
s.day = 2
request = Rules.Step(state, s)
expect(request ~= nil and request.kind == "raid" and request.firstContact, "first shot wins day collision")
s.raidActive = true
s.shotId = ""
s.cutscene = false
expect(Rules.Step(state, s) == nil, "active fallback does not replay cinematic raid")
s.raidId = "raid2"
s.raidNumber = 2
request = Rules.Step(state, s)
expect(request ~= nil and not request.firstContact, "no-cutscene active fallback later raid")
s.raidId = "raid3"
s.firstContact = true
request = Rules.Step(state, s)
expect(request ~= nil and request.firstContact, "opening phase selects first-contact copy")
s.recap = true
s.day = 3
s.raidId = "raid4"
expect(Rules.Step(state, s) == nil, "recap suppresses both")
s.recap = false
expect(Rules.Step(state, s) == nil, "suppressed events do not replay after recap")
s.active = false
s.day = 4
s.raidId = "raid5"
expect(Rules.Step(state, s) == nil, "ended run suppresses both")
s = snapshot()
s.runId = "b"
s.day = 1
s.revision = 0
s.startedAt = 0
expect(Rules.Step(state, s) == nil, "new run rebases")
s.revision = 1
s.startedAt = 40
expect(Rules.Step(state, s) ~= nil, "new run can announce day one")
local copy = {
	DAY_TITLE = "Day {n}",
	DAY_SUBTITLE = "A New Day Begins",
	RAID_TITLE = "The Aliens Are Attacking!",
	RAID_SUBTITLE = "Defend the Shield!",
	FIRST_CONTACT_SUBTITLE = "Fight Off the Aliens!",
	PRE_RAID_SUBTITLE = "Raid When This Day Ends",
	RAID_DAY_SUBTITLE = "Raid Incoming!",
}
local title, subtitle = Rules.Copy({ kind = "day", day = 12, firstContact = false, raidId = "" }, copy)
expect(title == "Day 12" and subtitle == copy.DAY_SUBTITLE, "day copy")
title, subtitle = Rules.Copy({ kind = "raid", day = 1, firstContact = true, raidId = "r" }, copy)
expect(title == copy.RAID_TITLE and subtitle == copy.FIRST_CONTACT_SUBTITLE, "first contact copy")
-- The raid warning: the day banner says when a day ends in a raid, or starts with one.
local raidState = Rules.New(snapshot())
local raidSnap = snapshot()
raidSnap.day = 6
raidSnap.preRaidDay = true
local preRaid = Rules.Step(raidState, raidSnap)
expect(preRaid ~= nil and preRaid.preRaidDay == true, "the day before a raid is flagged")
title, subtitle = Rules.Copy(preRaid :: any, copy)
expect(title == "Day 6" and subtitle == copy.PRE_RAID_SUBTITLE, "the day before a raid says so")
raidSnap.day = 7
raidSnap.preRaidDay = false
raidSnap.raidDay = true
local raidDay = Rules.Step(raidState, raidSnap)
title, subtitle = Rules.Copy(raidDay :: any, copy)
expect(subtitle == copy.RAID_DAY_SUBTITLE, "a raid day says the raid is coming")
title, subtitle = Rules.Copy({ kind = "day", day = 8, firstContact = false, raidId = "", raidDay = true, preRaidDay = true }, copy)
expect(subtitle == copy.RAID_DAY_SUBTITLE, "a raid day outranks the next warning")
print(`PASS {assertions} banner rules checks`)
