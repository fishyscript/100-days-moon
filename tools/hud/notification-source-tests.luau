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
		Show = function(key: string, text: string, kind: string, seconds: number?): ()
			table.insert(published, { key = key, text = text, kind = kind, seconds = seconds })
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

for id, text in
	{
		CollectPickaxe = "Collect a Pickaxe!",
		RestoreEmergencyFuel = "Carry the Alien Body to the Generator!",
		RestoreGeneratorIntake = "Insert Fuel!",
		FirstContactAction = "Defend the Shield!",
		ContextOre = "Mine Ore!",
		ContextGrinder = "Refine Ore!",
		ContextFabricator = "Craft Equipment!",
		BraceletMineCoal = "Mine Coal for Your Storage Bracelet!",
		BraceletCollectCoal = "Coal 3/3 - Pick Up Loose Pieces!",
		BraceletGrindCoal = "Coal 3/3 - Take Coal to the Grinder!",
		BraceletCraftBracelet = "Craft a Tier 1 Storage Bracelet!",
		BraceletEquipBracelet = "Equip Your Storage Bracelet!",
		BraceletWaitForBracelet = "Wait for a Crew Bracelet to Be Available",
	}
do
	check(Sources.Objective(id, PHASES.NORMAL_RUN, false, 3), "objective", "Tip", text, nil)
end
check(
	Sources.Objective("CollectPickaxe", PHASES.COLLECT_PICKAXES, true, 0),
	"objective",
	"Tip",
	"Wait for Your Crew",
	nil
)
check(Sources.Objective(nil, PHASES.RESTORE_GENERATOR, false, 0), "objective", "Tip", "Restore Power!", nil)
check(Sources.Objective(nil, PHASES.COLLECT_PICKAXES, false, 0), "objective", "Tip", "Collect a Pickaxe!", nil)
check(Sources.Objective(nil, PHASES.FIRST_CONTACT, false, 0), "objective", "Tip", "Defend the Shield!", nil)
expect(Sources.Objective(nil, PHASES.NORMAL_RUN, true, 0) == nil, "No objective must clear its persistent key")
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
		[Network.RescueFeedbackCode.Delivered] = "Astronaut Rescued! +25 Coins",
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
expect(environment.require("HUDConfig").LEGACY_ENABLED.NOTICES == false, "Old notice owners must be gated")
print(string.format("PASS %d notification source copy, key, kind, lifetime and reason-code assertions", assertions))
