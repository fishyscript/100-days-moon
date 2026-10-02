--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.OutcropRules)
local Config = require(ReplicatedStorage.Shared.Config.OutcropConfig)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(ok: boolean, message: string)
		cases += 1
		assert(ok, `[OutcropRulesTests] {message}`)
	end
	local hit = Rules.ApplyDamage("Intact", 40, 25, 3, 0)
	check(hit.applied and hit.stage == "Intact" and hit.health == 15 and not hit.releaseRewards, "partial damage")
	local expose = Rules.ApplyDamage("Intact", 15, 1000, 3, 0)
	check(
		expose.applied and expose.stage == "Exposed" and not expose.releaseRewards,
		"overkill must expose without skipping"
	)
	local capped = Rules.ApplyDamage("Exposed", 5, 25, 3, 2)
	check(not capped.applied and capped.health == 5 and capped.stage == "Exposed", "capacity must preserve node")
	local release = Rules.ApplyDamage("Exposed", 5, 25, 3, 3)
	check(release.applied and release.stage == "Spent" and release.releaseRewards, "final break")
	check(not Rules.ApplyDamage("Spent", 0, 25, 3, 10).applied, "spent node paid twice")
	for _, damage in { 0, -1, math.huge, -math.huge, 0 / 0 } do
		check(not Rules.ApplyDamage("Intact", 40, damage, 3, 10).applied, "invalid damage accepted")
	end
	check(not Rules.ApplyDamage("Unknown", 40, 25, 3, 10).applied, "unknown stage")
	check(not Rules.ApplyDamage("Exposed", 0 / 0, 25, 3, 10).applied, "invalid health")
	local foodCount, materialCount = 0, 0
	for level = 1, 5 do
		for seed = 1, 100 do
			local rewards = Rules.RollRewards(seed, level)
			local repeatRewards = Rules.RollRewards(seed, level)
			check(#rewards == #repeatRewards, "reward length is not deterministic")
			local foods = 0
			for index, reward in rewards do
				check(
					reward.itemType == repeatRewards[index].itemType and reward.count == 1,
					"reward changed or invalid quantity"
				)
				if table.find(Config.FOOD_ITEMS, reward.itemType) then
					foods += 1
					foodCount += 1
				else
					materialCount += 1
					check(
						table.find(Config.MATERIAL_ITEMS_BY_LEVEL[level], reward.itemType) ~= nil,
						"material from a later region"
					)
				end
			end
			check(foods >= 1 and foods <= 3, "outcrop lacks food or exceeds food cap")
		end
	end
	check(foodCount > materialCount * 3 and materialCount > 0, "food must predominate, with occasional materials")
	return { casesTested = cases }
end

return table.freeze(Tests)
