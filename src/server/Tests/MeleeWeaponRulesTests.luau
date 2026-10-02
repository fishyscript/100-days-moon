--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.MeleeWeaponRules)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, message: string)
		checks += 1
		assert(condition, message)
	end
	local config = GameConfig.MELEE
	local knife = assert(Rules.GetProfile("SpaceKnife", config))
	expect(knife.DAMAGE == 25 and knife.SWING_COOLDOWN_SECONDS == 0.65, "knife keeps existing tuning")
	for _, item in { "Pickaxe", "LunarTechPickaxeT2", "LunarTechPickaxeT3", "LunarTechPickaxeT4" } do
		local profile = assert(Rules.GetProfile(item, config), item .. " must defend the player")
		expect(profile.DAMAGE > 0 and profile.DAMAGE < knife.DAMAGE, item .. " is a weaker fallback")
		expect(profile.SWING_COOLDOWN_SECONDS > knife.SWING_COOLDOWN_SECONDS, "knife swings faster")
	end
	for _, item in { "", "Sack", "EnergyRifle", "FakePickaxe", "LunarTechPickaxeT99" } do
		expect(Rules.GetProfile(item, config) == nil, "unsupported equipment cannot melee")
	end
	expect(Rules.GetProfile(nil, config) == nil, "unequipped players cannot melee")
	local accepted, nextAt = Rules.ReserveSwing(10, -math.huge, 0.9, 0.1)
	expect(accepted and math.abs(nextAt - 10.9) < 0.00001, "first pickaxe strike reserves full cooldown")
	local switched, unchanged = Rules.ReserveSwing(10.65, nextAt, 0.65, 0.1)
	expect(not switched and unchanged == nextAt, "switching to knife cannot shorten previous cooldown")
	accepted, nextAt = Rules.ReserveSwing(10.81, nextAt, 0.65, 0.1)
	expect(accepted and math.abs(nextAt - 11.55) < 0.00001, "grace preserves scheduled cadence")
	local spam = Rules.ReserveSwing(10.82, nextAt, 0.65, 0.1)
	expect(not spam, "repeated requests are rejected")
	local concurrentMining = Rules.ReserveSwing(10.82, nextAt, 0.45, 0.14)
	expect(not concurrentMining, "mining cannot bypass a reserved combat swing")
	local mined, afterMining = Rules.ReserveSwing(20, nextAt, 0.45, 0.14)
	expect(mined, "mining can resume after combat cooldown")
	local concurrentCombat = Rules.ReserveSwing(20, afterMining, 0.9, 0.1)
	expect(not concurrentCombat, "combat cannot bypass a reserved mining swing")
	accepted, nextAt = Rules.ReserveSwing(20, nextAt, 0.9, 0.1)
	expect(accepted and math.abs(nextAt - 20.9) < 0.00001, "idle time does not bank attacks")
	return { casesTested = checks }
end

return Tests
