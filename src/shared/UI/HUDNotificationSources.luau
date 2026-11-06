--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local TitleCase = require(ReplicatedStorage.Shared.Modules.TitleCase)
local HUDNotifications = require(script.Parent.HUDNotifications)

export type Message = {
	key: string,
	text: string,
	kind: "Tip" | "Good" | "Problem",
	seconds: number?,
}

local CONFIG = HUDConfig.NOTIFICATIONS
local COPY = CONFIG.COPY
local objectiveCopy: { [string]: string } = {
	CollectPickaxe = COPY.OBJECTIVE_COLLECT_PICKAXE,
	RestoreEmergencyFuel = COPY.OBJECTIVE_CARRY_ALIEN_BODY,
	RestoreGeneratorIntake = COPY.OBJECTIVE_INSERT_FUEL,
	FirstContactAction = COPY.OBJECTIVE_FIGHT_ALIENS,
	ContextOre = COPY.OBJECTIVE_MINE_ORE,
	ContextGrinder = COPY.OBJECTIVE_REFINE_ORE,
	ContextFabricator = COPY.OBJECTIVE_CRAFT_EQUIPMENT,
	BraceletMineCoal = COPY.OBJECTIVE_MINE_COAL,
	BraceletCollectCoal = COPY.OBJECTIVE_COLLECT_COAL,
	BraceletGrindCoal = COPY.OBJECTIVE_GRIND_COAL,
	BraceletCraftBracelet = COPY.OBJECTIVE_CRAFT_BRACELET,
	BraceletEquipBracelet = COPY.OBJECTIVE_EQUIP_BRACELET,
	BraceletWaitForBracelet = COPY.OBJECTIVE_WAIT_BRACELET,
}

local Sources = {}
local touchActionReasons: { [string]: string } = {}

local function message(key: string, text: string, kind: "Tip" | "Good" | "Problem", seconds: number?): Message
	return { key = key, text = text, kind = kind, seconds = seconds }
end

function Sources.Publish(value: Message?): ()
	if value ~= nil then
		HUDNotifications.Show(value.key, value.text, value.kind, value.seconds)
	end
end

function Sources.TouchAction(source: string, reason: string?, touchEnabled: boolean): Message?
	local text = if touchEnabled and reason ~= nil and reason ~= "" then TitleCase.Convert(reason) else nil
	if touchActionReasons[source] == text then
		return nil
	end
	touchActionReasons[source] = text
	local config = HUDConfig.TOUCH_BUTTONS.NOTIFICATION
	return if text ~= nil then message(config.KEY_PREFIX .. source, text, "Problem", config.LIFETIME_SECONDS) else nil
end

function Sources.Objective(cueId: string?, phase: string?, pickaxeClaimed: boolean, coal: number): Message?
	local text = if cueId ~= nil then objectiveCopy[cueId] else nil
	if cueId == "CollectPickaxe" and pickaxeClaimed then
		text = COPY.OBJECTIVE_WAIT_FOR_CREW
	elseif cueId == "BraceletCollectCoal" or cueId == "BraceletGrindCoal" then
		local cost = GameConfig.BRACELET_ONBOARDING.COAL_COST
		text = string.format(COPY.OBJECTIVE_COAL_PROGRESS, math.clamp(math.floor(coal), 0, cost), cost, text :: string)
	end
	-- The opening strip is a fallback only; the adaptive cue owns the more specific instruction.
	if text == nil then
		local phases = GameConfig.RUN_OPENING.PHASES
		if phase == phases.RESTORE_GENERATOR then
			text = COPY.OBJECTIVE_RESTORE_POWER
		elseif phase == phases.COLLECT_PICKAXES then
			text = if pickaxeClaimed then COPY.OBJECTIVE_WAIT_FOR_CREW else COPY.OBJECTIVE_COLLECT_PICKAXE
		elseif phase == phases.FIRST_CONTACT then
			text = COPY.OBJECTIVE_FIGHT_ALIENS
		end
	end
	return if text ~= nil then message("objective", text, "Tip", nil) else nil
end

function Sources.Raid(enemiesRemaining: number): Message
	local count = math.max(0, math.floor(enemiesRemaining))
	return message(
		"raid",
		if count == 1 then COPY.RAID_ENEMY else string.format(COPY.RAID_ENEMIES, count),
		"Problem",
		nil
	)
end

function Sources.RaidSurvived(): Message
	return message("raid-survived", COPY.RAID_SURVIVED, "Good", CONFIG.GOOD_SECONDS)
end

-- The final field cannot grow, so "upgrade the generator" copy would be a dead end there.
function Sources.Boundary(atMaxLevel: boolean): Message
	return message("boundary", if atMaxLevel then COPY.BOUNDARY_CONTACT else COPY.BOUNDARY_LIMIT, "Problem", nil)
end

function Sources.Rescue(code: number): Message?
	local codes = Network.RescueFeedbackCode
	if code == codes.ShieldOffline then
		return message("rescue", COPY.RESCUE_SHIELD_OFFLINE, "Problem", CONFIG.PROBLEM_SECONDS)
	end
	local text = if code == codes.Rescued
		then COPY.RESCUE_READY
		elseif code == codes.Stored then COPY.RESCUE_STORED
		elseif code == codes.Delivered then string.format(COPY.RESCUE_DELIVERED, GameConfig.RESCUE.REWARD_STARDUST)
		else nil
	return if text ~= nil then message("rescue", text, "Good", CONFIG.GOOD_SECONDS) else nil
end

function Sources.Training(confirmed: boolean, bonusGranted: boolean): Message
	local text = if not confirmed
		then COPY.TRAINING_SYNCING
		elseif bonusGranted then string.format(
			COPY.TRAINING_COMPLETE,
			GameConfig.FOUNDATION.TUTORIAL.COMPLETION_REWARD_STAR_DUST
		)
		else COPY.TRAINING_SEALED
	return message("training", text, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.SackRefusal(reason: number): Message?
	local reasons = Network.SackReason
	local text = if reason == reasons.Full
		then COPY.BRACELET_FULL
		elseif reason == reasons.NotEquipped then COPY.BRACELET_REQUIRED
		elseif reason == reasons.Cooldown then COPY.TRY_AGAIN
		elseif reason == reasons.Invalid or reason == reasons.Busy or reason == reasons.NotAlive then COPY.CANNOT_ACT
		else nil
	return if text ~= nil then message("bracelet-refusal", text, "Problem", CONFIG.PROBLEM_SECONDS) else nil
end

function Sources.DragRefusal(reason: number): Message?
	local reasons = Network.DragReason
	local text = if reason == reasons.TooFar
		then COPY.PICKUP_TOO_FAR
		elseif reason == reasons.Stale then COPY.PICKUP_STALE
		elseif reason == reasons.Invalid or reason == reasons.Busy or reason == reasons.NotAlive then COPY.CANNOT_ACT
		else nil
	return if text ~= nil then message("pickup-refusal", text, "Problem", CONFIG.PROBLEM_SECONDS) else nil
end

function Sources.GeneratorRefusal(): Message
	return message("generator-refusal", COPY.GENERATOR_REFUSAL, "Problem", CONFIG.GENERATOR_REFUSAL_SECONDS)
end

function Sources.Discovery(materialName: string): Message
	local name = TitleCase.Convert(materialName)
	return message("discovery:" .. name, string.format(COPY.DISCOVERY, name), "Good", CONFIG.GOOD_SECONDS)
end

-- Items & Aliens Index; the title is already in notice case (IndexRules.GetNoticeName).
-- An ore shares the per-run discovery key, so its first ever discovery
-- replaces "Coal Discovered!" instead of stacking a second row.
function Sources.IndexEntry(title: string, isOre: boolean, upgraded: boolean): Message
	local key = if isOre then "discovery:" .. title else "index:" .. title
	local text = string.format(if upgraded then COPY.INDEX_ENTRY_DEFEATED else COPY.INDEX_ENTRY_NEW, title)
	return message(key, text, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.Refined(materialName: string, gain: number, total: number): Message
	local name = TitleCase.Convert(materialName)
	return message(
		"refined:" .. name,
		string.format(COPY.REFINED_MATERIAL, gain, name, total),
		"Good",
		CONFIG.GOOD_SECONDS
	)
end

function Sources.MapExpanded(): Message
	return message("map-expansion", COPY.MAP_EXPANDED, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.EmergencyKnife(weakening: boolean): Message
	return message(
		"emergency-knife",
		if weakening then COPY.EMERGENCY_KNIFE_WEAKENING else COPY.EMERGENCY_KNIFE_EQUIPPED,
		if weakening then "Problem" else "Good",
		if weakening then CONFIG.PROBLEM_SECONDS else CONFIG.GOOD_SECONDS
	)
end

function Sources.Revived(): Message
	return message("revive", COPY.REVIVED, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.OxygenHint(hasBracelet: boolean): Message
	return message(
		"oxygen-hint",
		if hasBracelet then COPY.OXYGEN_UPGRADE else COPY.OXYGEN_BRACELET_FIRST,
		"Tip",
		CONFIG.HINT_SECONDS
	)
end

-- Keeps the normal notification sound: at 30% the low-oxygen warning loop hasn't started yet.
function Sources.OxygenLow(): Message
	return message("oxygen-low", COPY.OXYGEN_LOW, "Problem", CONFIG.PROBLEM_SECONDS)
end

-- Infinite mode (docs/specs/infinite-mode.md): once when the run's first day starts, and
-- once when it passes day 100.
function Sources.InfiniteStart(): Message
	return message("infinite-start", COPY.INFINITE_START, "Tip", CONFIG.GOOD_SECONDS)
end

function Sources.InfiniteMilestone(): Message
	return message("infinite-milestone", COPY.INFINITE_MILESTONE, "Good", CONFIG.GOOD_SECONDS)
end

function Sources.OxygenCritical(): Message
	return message("oxygen-critical", COPY.OXYGEN_CRITICAL, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.GeneratorLowFuel(): Message
	return message("generator-low-fuel", COPY.GENERATOR_LOW_FUEL, "Problem", CONFIG.PROBLEM_SECONDS)
end

function Sources.RescueBonus(days: number): Message
	return message(
		"rescue-bonus",
		if days == 1 then COPY.RESCUE_BONUS_DAY else string.format(COPY.RESCUE_BONUS_DAYS, days),
		"Good",
		CONFIG.GOOD_SECONDS
	)
end

return table.freeze(Sources)
