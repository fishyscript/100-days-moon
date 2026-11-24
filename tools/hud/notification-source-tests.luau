--!strict
-- Executes the production source mapper with the real config copy and wire enums.
local published: { any } = {}
local function moduleToken(name: string): any
	return setmetatable({ _path = name }, {
		__index = function(_self: any, key: string): any
			return moduleToken(key)
		end,
	})
end
local environment: any = setmetatable({
	Enum = Enum,
	script = moduleToken("script"),
	game = {
		GetService = function(_self: any, name: string): any
			assert(name == "ReplicatedStorage", "Source mapping must stay independent of engine state")
			return moduleToken(name)
		end,
	},
}, { __index = getfenv() })
local modules: any = {
	GameConfig = GameConfig,
	Network = Network,
	HUDNotifications = {
		Show = function(key: string, text: string, kind: string, seconds: number?, spotlight: boolean?): ()
			table.insert(published, { key = key, text = text, kind = kind, seconds = seconds, spotlight = spotlight })
		end,
	},
}
environment.require = function(token: any): any
	local name = if type(token) == "string" then token else token._path
	if modules[name] then
		return modules[name]
	end
	local chunk, message = loadstring(assert(sources[name], name), "@" .. name)
	assert(chunk, message)
	setfenv(chunk, environment)
	local value = chunk()
	modules[name] = value
	return value
end
local Sources = environment.require("HUDNotificationSources")
local CONFIG = environment.require("HUDConfig").NOTIFICATIONS
local PHASES = GameConfig.RUN_OPENING.PHASES
local function check(value: any, key: string, kind: string, text: string, seconds: number?): ()
	expect(value ~= nil, "Missing source: " .. key)
	expect(value.key == key, "Wrong key for " .. text)
	expect(value.kind == kind, "Wrong kind for " .. text)
	expect(value.text == text, "Wrong copy: " .. tostring(value.text))
	expect(value.seconds == seconds, "Wrong lifetime for " .. text)
end

-- Step cards: a verb and a count, three words at most (docs/specs/tutorial-overhaul.md).
local function wordCount(text: string): number
	local count = 0
	for _word in string.gmatch(text, "%a+") do
		count += 1
	end
	return count
end
for id, step in
	{
		CollectPickaxe = { "Grab a Pickaxe", "OBJECTIVE_COLLECT_PICKAXE" },
		RestoreEmergencyFuel = { "Carry Alien Body", "OBJECTIVE_CARRY_ALIEN_BODY" },
		RestoreGeneratorIntake = { "Fuel the Generator", "OBJECTIVE_INSERT_FUEL" },
		FirstContactAction = { "Fight the Aliens", "OBJECTIVE_FIGHT_ALIENS" },
		ContextOre = { "Mine Ore", "OBJECTIVE_MINE_ORE" },
		ContextGrinder = { "Refine Ore", "OBJECTIVE_REFINE_ORE" },
		ContextFabricator = { "Craft Gear", "OBJECTIVE_CRAFT_EQUIPMENT" },
		BraceletMineCoal = { "Mine Coal 3/3", "OBJECTIVE_MINE_COAL" },
		BraceletCollectCoal = { "Grab Coal 3/3", "OBJECTIVE_COLLECT_COAL" },
		BraceletGrindCoal = { "Grind Coal 3/3", "OBJECTIVE_GRIND_COAL" },
		BraceletCraftBracelet = { "Craft Bracelet", "OBJECTIVE_CRAFT_BRACELET" },
		BraceletEquipBracelet = { "Equip Bracelet", "OBJECTIVE_EQUIP_BRACELET" },
		BraceletWaitForBracelet = { "Wait for Bracelet", "OBJECTIVE_WAIT_BRACELET" },
	}
do
	local value = Sources.Objective(id, PHASES.NORMAL_RUN, false, 3)
	check(value, "objective", "Tip", step[1], nil)
	expect(value.step == step[2], "Wrong step key for " .. id)
	local contextHint = string.sub(id, 1, 7) == "Context"
	expect(value.spotlight == not contextHint, "Opening steps pop as step cards; context hints don't: " .. id)
	expect(wordCount(value.text) <= 3, "Step card longer than three words: " .. value.text)
end
check(Sources.Objective("BraceletCollectCoal", PHASES.NORMAL_RUN, false, 9), "objective", "Tip", "Grab Coal 3/3", nil)
check(Sources.Objective("BraceletMineCoal", PHASES.NORMAL_RUN, false, -2), "objective", "Tip", "Mine Coal 0/3", nil)
check(Sources.Objective("CollectPickaxe", PHASES.COLLECT_PICKAXES, true, 0), "objective", "Tip", "Wait for Crew", nil)
check(Sources.Objective(nil, PHASES.RESTORE_GENERATOR, false, 0), "objective", "Tip", "Restore Power", nil)
check(Sources.Objective(nil, PHASES.COLLECT_PICKAXES, false, 0), "objective", "Tip", "Grab a Pickaxe", nil)
check(Sources.Objective(nil, PHASES.FIRST_CONTACT, false, 0), "objective", "Tip", "Fight the Aliens", nil)
expect(Sources.Objective(nil, PHASES.NORMAL_RUN, true, 0) == nil, "No objective must clear its persistent key")
expect(
	Sources.ObjectiveDone("Mine Coal 3/3") == "Mine Coal 3/3 \u{2705}",
	"Done card must keep the step and add the mark"
)
-- Day 1 lessons (Part 2): each card is a step card of three words at most, and pops.
for id, step in
	{
		LessonMineOre = { "Mine Ore", "OBJECTIVE_LESSON_MINE_ORE" },
		LessonPickUpOre = { "Pick Up Ore", "OBJECTIVE_LESSON_PICK_UP_ORE" },
		LessonStoreOre = { "Store Ore", "OBJECTIVE_LESSON_STORE_ORE" },
		LessonFuelGenerator = { "Fuel the Generator", "OBJECTIVE_LESSON_FUEL" },
		LessonLeaveShield = { "Step Outside", "OBJECTIVE_LESSON_LEAVE_SHIELD" },
		LessonReturnShield = { "Return to Shield", "OBJECTIVE_LESSON_RETURN_SHIELD" },
		LessonGeneratorLevel = { "Fill the Generator", "OBJECTIVE_LESSON_GENERATOR_LEVEL" },
		LessonOxygenCapacity = { "Craft Oxygen Capacity", "OBJECTIVE_LESSON_OXYGEN" },
		LessonRescueAstronaut = { "Rescue the Astronaut", "OBJECTIVE_LESSON_RESCUE" },
		LessonReturnAstronaut = { "Carry Them Inside", "OBJECTIVE_LESSON_RETURN_ASTRONAUT" },
	}
do
	local value = Sources.Objective(id, PHASES.NORMAL_RUN, true, 0, 1)
	check(value, "objective", "Tip", step[1], nil)
	expect(value.step == step[2] and value.spotlight == true, "Lesson cards pop with their own step: " .. id)
	expect(wordCount(value.text) <= 3, "Lesson card longer than three words: " .. value.text)
end
-- One piece to store, so the card reads without a count (docs/specs/day-one-ore-steps.md).
check(Sources.Objective("LessonStoreOre", PHASES.NORMAL_RUN, true, 0, 9), "objective", "Tip", "Store Ore", nil)
check(Sources.Objective("LessonStoreOre", PHASES.NORMAL_RUN, true, 0, nil), "objective", "Tip", "Store Ore", nil)
expect(
	Sources.IsObjectiveProgress("OBJECTIVE_LESSON_MINE_ORE", "OBJECTIVE_LESSON_PICK_UP_ORE")
		and Sources.IsObjectiveProgress("OBJECTIVE_LESSON_PICK_UP_ORE", "OBJECTIVE_LESSON_STORE_ORE")
		and Sources.IsObjectiveProgress("OBJECTIVE_EQUIP_BRACELET", "OBJECTIVE_LESSON_MINE_ORE"),
	"Mine Ore, Pick Up Ore and Store Ore rank in order after the bracelet"
)
-- Carrying ore, the store-ore card says how to store it, on the same step (QA 2026-11-23).
local storeHints = {
	HoldKey = "Hold out your bracelet and press F to store",
	PressKey = "Press F to store",
	HoldTouch = "Tap your bracelet, then tap Store",
	TapStore = "Tap Store",
}
for hint, text in storeHints do
	local value = Sources.Objective("LessonStoreOre", PHASES.NORMAL_RUN, true, 0, 1, false, hint :: any)
	check(value, "objective", "Tip", text, nil)
	expect(
		value ~= nil and value.step == "OBJECTIVE_LESSON_STORE_ORE",
		`The {hint} store hint keeps the store-ore step`
	)
end
expect(
	(Sources.Objective("LessonFuelGenerator", PHASES.NORMAL_RUN, true, 0, 1, false, "HoldKey") :: any).text
		== "Fuel the Generator",
	"A store hint only changes the store-ore card"
)
expect(
	Sources.IsObjectiveProgress("OBJECTIVE_EQUIP_BRACELET", "OBJECTIVE_LESSON_STORE_ORE"),
	"The first lesson card marks the bracelet step done"
)
-- Goal line (tutorial overhaul Part 3): a quiet pill per goal, in ladder order.
for id, text in
	{
		GoalGeneratorLevel3 = "Reach Generator Lv 3",
		GoalDay10 = "Survive to Day 10",
		GoalRescue1 = "Rescue an Astronaut",
		GoalDay100 = "Survive to Day 100",
	}
do
	local value = Sources.Objective(id, PHASES.NORMAL_RUN, true, 0, 0)
	check(value, "objective", "Tip", text, nil)
	expect(value ~= nil and value.spotlight == false, "The goal line never pops: " .. id)
	expect(value ~= nil and value.step == "GOAL:" .. string.sub(id, 5), "A goal's step names the goal: " .. id)
end
-- Infinite runs go on past the day goal; other goals read the same.
check(
	Sources.Objective("GoalDay100", PHASES.NORMAL_RUN, true, 0, 0, true),
	"objective",
	"Tip",
	"Survive Past Day 100",
	nil
)
check(
	Sources.Objective("GoalRescue1", PHASES.NORMAL_RUN, true, 0, 0, true),
	"objective",
	"Tip",
	"Rescue an Astronaut",
	nil
)
expect(Sources.Objective("GoalNope", PHASES.NORMAL_RUN, true, 0, 0) == nil, "An unknown goal shows nothing")
expect(Sources.IsObjectiveProgress("GOAL:GeneratorLevel3", "GOAL:Day10"), "Reaching a goal marks it done")
expect(
	Sources.IsObjectiveProgress("OBJECTIVE_EQUIP_BRACELET", "GOAL:GeneratorLevel3"),
	"The first goal marks the bracelet step done"
)
expect(Sources.IsObjectiveProgress("OBJECTIVE_LESSON_OXYGEN", "GOAL:GeneratorLevel3"), "Goals rank after the lessons")
expect(not Sources.IsObjectiveProgress("GOAL:Day10", "GOAL:GeneratorLevel3"), "An earlier goal is not progress")
expect(not Sources.IsObjectiveProgress("GOAL:Day10", nil), "A goal hidden by a raid is not done")
expect(not Sources.IsObjectiveProgress("GOAL:Nope", "GOAL:Day10"), "An unknown goal has no rank")
-- Only a few payoffs show text since 2026-11-21 (DAY_ONE_LESSONS.SHOWN_PAYOFFS: too much text early on).
for id, text in
	{
		DomeAirOutside = "Air Drains Outside",
	}
do
	local value = Sources.LessonPayoff(id)
	check(value, "lesson-payoff", "Good", text, CONFIG.GOOD_SECONDS)
	expect(value ~= nil and value.spotlight == true, "A lesson payoff pops: " .. id)
	expect(wordCount(text) <= 5, "Lesson payoff longer than five words: " .. text)
end
for _, id in { "StoreOre", "FuelGenerator", "DomeAirInside", "GeneratorLevel", "OxygenCapacity", "RescueAstronaut" } do
	expect(Sources.LessonPayoff(id) == nil, "A hidden lesson payoff shows no text: " .. id)
end
-- Raids are on fixed days (2026-11-21): the payoff names the next one RaidDirector publishes.
check(
	Sources.LessonPayoff("RaidWarning", 4),
	"lesson-payoff",
	"Good",
	"Aliens Attack on Day 4 — Defend the Generator!",
	CONFIG.GOOD_SECONDS
)
check(
	Sources.LessonPayoff("RaidWarning"),
	"lesson-payoff",
	"Good",
	"Aliens Attack Soon — Defend the Generator!",
	CONFIG.GOOD_SECONDS
)
check(
	Sources.LessonPayoff("RaidWarning", 0 / 0),
	"lesson-payoff",
	"Good",
	"Aliens Attack Soon — Defend the Generator!",
	CONFIG.GOOD_SECONDS
)

check(
	Sources.RaidSoon(),
	"raid-soon",
	"Problem",
	"Aliens Land at the End of This Day — Defend the Generator",
	CONFIG.GOOD_SECONDS
)
expect(
	Sources.IsObjectiveProgress("OBJECTIVE_LESSON_OXYGEN", "OBJECTIVE_LESSON_RESCUE")
		and Sources.IsObjectiveProgress("OBJECTIVE_LESSON_RESCUE", "OBJECTIVE_LESSON_RETURN_ASTRONAUT"),
	"Freeing the astronaut marks its card done"
)
expect(
	Sources.IsObjectiveProgress("OBJECTIVE_LESSON_RETURN_ASTRONAUT", "GOAL:GeneratorLevel3"),
	"Goals rank after the rescue lesson"
)
expect(Sources.LessonPayoff("Unknown") == nil, "An unknown payoff shows nothing")
for _, pair in
	{
		{ "OBJECTIVE_COLLECT_PICKAXE", "OBJECTIVE_FIGHT_ALIENS" },
		{ "OBJECTIVE_COLLECT_PICKAXE", "OBJECTIVE_WAIT_FOR_CREW" },
		{ "OBJECTIVE_WAIT_FOR_CREW", "OBJECTIVE_FIGHT_ALIENS" },
		{ "OBJECTIVE_CARRY_ALIEN_BODY", "OBJECTIVE_INSERT_FUEL" },
		{ "OBJECTIVE_INSERT_FUEL", "OBJECTIVE_MINE_COAL" },
		{ "OBJECTIVE_MINE_COAL", "OBJECTIVE_COLLECT_COAL" },
		{ "OBJECTIVE_COLLECT_COAL", "OBJECTIVE_GRIND_COAL" },
		{ "OBJECTIVE_GRIND_COAL", "OBJECTIVE_CRAFT_BRACELET" },
		{ "OBJECTIVE_CRAFT_BRACELET", "OBJECTIVE_EQUIP_BRACELET" },
		{ "OBJECTIVE_WAIT_BRACELET", "OBJECTIVE_EQUIP_BRACELET" },
	}
do
	expect(Sources.IsObjectiveProgress(pair[1], pair[2]), `{pair[1]} -> {pair[2]} must count as done`)
end
for _, pair in
	{
		{ "OBJECTIVE_COLLECT_COAL", "OBJECTIVE_MINE_COAL" },
		{ "OBJECTIVE_GRIND_COAL", "OBJECTIVE_MINE_COAL" },
		{ "OBJECTIVE_WAIT_FOR_CREW", "OBJECTIVE_COLLECT_PICKAXE" },
		{ "OBJECTIVE_CRAFT_BRACELET", "OBJECTIVE_WAIT_BRACELET" },
		{ "OBJECTIVE_MINE_ORE", "OBJECTIVE_REFINE_ORE" },
		{ "OBJECTIVE_EQUIP_BRACELET", "OBJECTIVE_MINE_ORE" },
		{ "OBJECTIVE_EQUIP_BRACELET", nil },
		{ nil, "OBJECTIVE_MINE_COAL" },
	}
do
	expect(
		not Sources.IsObjectiveProgress(pair[1], pair[2]),
		`{pair[1] or "nil"} -> {pair[2] or "nil"} must not count as done`
	)
end
check(
	Sources.MeteorShower("METEOR SHOWER TOMORROW"),
	"meteor-shower",
	"Problem",
	"Meteor Shower Tomorrow",
	CONFIG.HINT_SECONDS
)
expect(Sources.MeteorShower("") == nil, "An empty meteor notice shows nothing")
do
	local meteor = Sources.MeteorShower("METEOR SHOWER TOMORROW")
	local fieldItem = Sources.FieldItem("BLUEPRINT FOUND: FLARE")
	expect(
		meteor ~= nil and fieldItem ~= nil and meteor.key ~= fieldItem.key,
		"A field-item notice can't replace the meteor warning"
	)
end
check(
	Sources.SignalBeacon("BEACON LOST: TRY AGAIN IN 60 SECONDS", "Problem"),
	"signal-beacon",
	"Problem",
	"Beacon Lost: Try Again in 60 Seconds",
	CONFIG.HINT_SECONDS
)
for _, case in
	{
		{ kind = "Good", expected = "Good" },
		{ kind = "Weird", expected = "Tip" },
		{ kind = nil, expected = "Tip" },
	} :: { { kind: string?, expected: string } }
do
	check(
		Sources.SignalBeacon("SUPPLY POD LANDED AT CAMP", case.kind),
		"signal-beacon",
		case.expected,
		"Supply Pod Landed at Camp",
		CONFIG.HINT_SECONDS
	)
end
expect(Sources.SignalBeacon("", "Good") == nil, "An empty beacon notice shows nothing")
do
	local beacon = Sources.SignalBeacon("BEACON ON: STAY NEAR IT FOR 45 SECONDS", "Tip")
	local meteor = Sources.MeteorShower("METEOR SHOWER TOMORROW")
	local fieldItem = Sources.FieldItem("BLUEPRINT FOUND: FLARE")
	expect(
		beacon ~= nil
			and meteor ~= nil
			and fieldItem ~= nil
			and beacon.key ~= meteor.key
			and beacon.key ~= fieldItem.key,
		"Meteor and field-item notices can't replace a beacon notice"
	)
end
check(Sources.Raid(7), "raid", "Problem", "7 Enemies Left", nil)
check(Sources.Raid(1), "raid", "Problem", "1 Enemy Left", nil)
check(Sources.RaidSurvived(), "raid-survived", "Good", "Raid Survived!", CONFIG.GOOD_SECONDS)
check(Sources.Boundary(true), "boundary", "Problem", "Field Boundary — Turn Back", nil)
check(
	Sources.Boundary(false),
	"boundary",
	"Problem",
	"Exploration Limit — Upgrade the Generator to Explore Farther",
	nil
)

for code, text in
	{
		[Network.RescueFeedbackCode.Rescued] = "Astronaut Ready for Transport",
		[Network.RescueFeedbackCode.Stored] = "Astronaut Stored",
		[Network.RescueFeedbackCode.Delivered] = `Astronaut Rescued! +{GameConfig.RESCUE.REWARD_STARDUST} Coins`,
	}
do
	check(Sources.Rescue(code), "rescue", "Good", text, CONFIG.GOOD_SECONDS)
end
check(
	Sources.Rescue(Network.RescueFeedbackCode.ShieldOffline),
	"rescue",
	"Problem",
	"Shield Offline — Restore Power to Revive",
	CONFIG.PROBLEM_SECONDS
)
expect(Sources.Rescue(999) == nil, "Unknown rescue code must not show server text")
check(Sources.Training(true, true), "training", "Good", "Training Complete! +50 Coins", CONFIG.GOOD_SECONDS)
check(
	Sources.Training(false, false),
	"training",
	"Good",
	"Training Complete! Coins Reward — Syncing",
	CONFIG.GOOD_SECONDS
)
check(
	Sources.Training(true, false),
	"training",
	"Good",
	"Training Complete! Record Sealed — Reward Unchanged",
	CONFIG.GOOD_SECONDS
)

for reason, text in
	{
		[Network.SackReason.Full] = "Bracelet Full",
		[Network.SackReason.NotEquipped] = "Equip a Bracelet First",
		[Network.SackReason.Cooldown] = "Wait a Moment, Then Try Again",
		[Network.SackReason.Invalid] = "Can't Do That Right Now",
		[Network.SackReason.NotAlive] = "Can't Do That Right Now",
		[Network.SackReason.Busy] = "Can't Do That Right Now",
	}
do
	check(Sources.SackRefusal(reason), "bracelet-refusal", "Problem", text, CONFIG.PROBLEM_SECONDS)
end
expect(Sources.SackRefusal(Network.SackReason.None) == nil, "Accepted sack result is silent")
expect(Sources.SackRefusal(999) == nil, "Unknown sack reason stays silent")
for reason, text in
	{
		[Network.DragReason.TooFar] = "Move Closer to the Item",
		[Network.DragReason.Stale] = "Item Changed — Try Again",
		[Network.DragReason.Invalid] = "Can't Do That Right Now",
		[Network.DragReason.NotAlive] = "Can't Do That Right Now",
		[Network.DragReason.Busy] = "Can't Do That Right Now",
	}
do
	check(Sources.DragRefusal(reason), "pickup-refusal", "Problem", text, CONFIG.PROBLEM_SECONDS)
end
expect(Sources.DragRefusal(Network.DragReason.None) == nil, "Accepted drag result is silent")
expect(Sources.DragRefusal(999) == nil, "Unknown drag reason stays silent")
check(
	Sources.GeneratorRefusal(),
	"generator-refusal",
	"Problem",
	"Can't Refuel During a Raid While Aliens Are Nearby",
	2
)
check(Sources.Discovery("IRON"), "discovery:Iron", "Good", "Iron Discovered!", CONFIG.GOOD_SECONDS)
check(Sources.Refined("COPPER", 4, 12), "refined:Copper", "Good", "+4 Copper Refined (12 Total)", CONFIG.GOOD_SECONDS)
check(
	Sources.MapExpanded(),
	"map-expansion",
	"Good",
	"Shield Level Increased — The Map Has Expanded!",
	CONFIG.GOOD_SECONDS
)
check(Sources.EmergencyKnife(false), "emergency-knife", "Good", "Emergency Knife Equipped", CONFIG.GOOD_SECONDS)
check(
	Sources.EmergencyKnife(true),
	"emergency-knife",
	"Problem",
	"Emergency Knife Weakening — Get a Replacement",
	CONFIG.PROBLEM_SECONDS
)
check(Sources.Revived(), "revive", "Problem", "Revived — Next Death Is Final", CONFIG.PROBLEM_SECONDS)
check(Sources.OxygenHint(true), "oxygen-hint", "Tip", "Craft Oxygen Capacity at the Fabricator to Double Your Tank", 6)
check(Sources.OxygenHint(false), "oxygen-hint", "Tip", "Craft a Storage Bracelet First, Then Oxygen Capacity", 6)
check(Sources.RescueBonus(1), "rescue-bonus", "Good", "Rescue Bonus! +1 Day", CONFIG.GOOD_SECONDS)
check(Sources.RescueBonus(3), "rescue-bonus", "Good", "Rescue Bonus! +3 Days", CONFIG.GOOD_SECONDS)
Sources.Publish(nil)
expect(#published == 0, "Absent message must not publish")
Sources.Publish(Sources.MapExpanded())
check(published[1], "map-expansion", "Good", "Shield Level Increased — The Map Has Expanded!", CONFIG.GOOD_SECONDS)
print(string.format("PASS %d notification source copy, key, kind, lifetime and reason-code assertions", assertions))
