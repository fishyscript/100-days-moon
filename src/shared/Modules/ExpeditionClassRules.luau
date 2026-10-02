--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)

export type Record = { classId: string, nextKitItem: number, kitClosed: boolean }
export type Records = { [string]: { [number]: Record } }
export type HealingSource = {
	eligible: boolean,
	distance: number,
	amount: number,
	radius: number,
	cooldown: number,
	interval: number,
}
local Rules = {}

function Rules.Bind(records: Records, runId: string, userId: number, classId: any): Record
	local run = records[runId]
	if run == nil then
		run = {}
		records[runId] = run
	end
	local existing = run[userId]
	if existing ~= nil then
		return existing
	end
	local record: Record = {
		classId = if ClassRules.IsValidClassId(classId) then classId else ClassConfig.DEFAULT_CLASS_ID,
		nextKitItem = 1,
		kitClosed = false,
	}
	run[userId] = record
	return record
end

function Rules.CloseKit(record: Record)
	record.kitClosed = true
end

-- The authoritative grant callback must not yield: receipt advancement and
-- inventory mutation form one server operation, including partial failures.
function Rules.DeliverKit(record: Record, items: { string }, grant: (string) -> boolean): boolean
	if record.kitClosed then
		return false
	end
	while record.nextKitItem <= #items do
		if not grant(items[record.nextKitItem]) then
			return false
		end
		record.nextKitItem += 1
	end
	return true
end

function Rules.GetHealAmount(
	eligible: boolean,
	health: number,
	maxHealth: number,
	now: number,
	lastDamageAt: number,
	lastHealAt: number,
	sources: { HealingSource }
): number
	if not eligible or health <= 0 or health >= maxHealth then
		return 0
	end
	local amount = 0
	for _, source in sources do
		if
			source.eligible
			and source.distance <= source.radius
			and now - lastDamageAt >= source.cooldown
			and now - lastHealAt >= source.interval
		then
			amount = math.max(amount, source.amount)
		end
	end
	return math.min(amount, maxHealth - health)
end

return table.freeze(Rules)
