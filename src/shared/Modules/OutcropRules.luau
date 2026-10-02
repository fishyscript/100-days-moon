--!strict

local Config = require(script.Parent.Parent.Config.OutcropConfig)
local SeedUtil = require(script.Parent.SeedUtil)

export type Stage = "Intact" | "Exposed" | "Spent"
export type Reward = { itemType: string, count: number }
export type Transition = { applied: boolean, stage: string, health: number, releaseRewards: boolean }

local Rules = {}

local function finite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

function Rules.ApplyDamage(
	stage: string,
	health: number,
	damage: number,
	rewardCount: number,
	freeCapacity: number
): Transition
	local result: Transition = { applied = false, stage = stage, health = health, releaseRewards = false }
	local maximum = (Config.HEALTH_BY_STAGE :: { [string]: number })[stage]
	if
		maximum == nil
		or stage == "Spent"
		or not finite(health)
		or health <= 0
		or health > maximum
		or not finite(damage)
		or damage <= 0
		or not finite(rewardCount)
		or rewardCount < 0
		or rewardCount % 1 ~= 0
		or not finite(freeCapacity)
		or freeCapacity < 0
	then
		return result
	end
	local nextHealth = math.max(0, health - damage)
	if stage == "Exposed" and nextHealth == 0 and freeCapacity < rewardCount then
		return result
	end
	result.applied = true
	result.health = nextHealth
	if nextHealth == 0 then
		result.stage = if stage == "Intact" then "Exposed" else "Spent"
		result.health = (Config.HEALTH_BY_STAGE :: { [string]: number })[result.stage]
		result.releaseRewards = result.stage == "Spent"
	end
	return result
end

function Rules.RollRewards(localSeed: number, level: number): { Reward }
	assert(level % 1 == 0 and level >= 1 and level <= #Config.MATERIAL_ITEMS_BY_LEVEL, "Invalid outcrop level")
	local random = SeedUtil.NewRandom(localSeed, "OutcropRewards")
	local result: { Reward } = {}
	for _ = 1, random:NextInteger(Config.FOOD_COUNT.minimum, Config.FOOD_COUNT.maximum) do
		table.insert(result, { itemType = Config.FOOD_ITEMS[random:NextInteger(1, #Config.FOOD_ITEMS)], count = 1 })
	end
	if random:NextNumber() < Config.MATERIAL_CHANCE then
		local pool = Config.MATERIAL_ITEMS_BY_LEVEL[level]
		table.insert(result, { itemType = pool[random:NextInteger(1, #pool)], count = 1 })
	end
	return result
end

return table.freeze(Rules)
