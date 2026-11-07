--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
export type StockState = { Day: number, RollSerial: number, Available: { [string]: boolean } }
local Stock = {}
local function validInteger(value: any): boolean
	return type(value) == "number"
		and value == value
		and value >= 0
		and value < math.huge
		and value % 1 == 0
		and value <= 9_007_199_254_740_991
end
function Stock.GetDay(now: number): number
	return math.floor(now / ClassConfig.SHOP.RESET_INTERVAL_SECONDS)
end
function Stock.GetResetAt(now: number): number
	return (Stock.GetDay(now) + 1) * ClassConfig.SHOP.RESET_INTERVAL_SECONDS
end
function Stock.Normalize(value: any): StockState
	local empty: StockState = { Day = -1, RollSerial = 0, Available = {} }
	if
		type(value) ~= "table"
		or not validInteger(value.Day)
		or not validInteger(value.RollSerial)
		or type(value.Available) ~= "table"
	then
		return empty
	end
	local available: { [string]: boolean } = {}
	for _, id in ClassConfig.SHOP_ORDER do
		local saved = value.Available[id]
		if id == ClassConfig.DEFAULT_CLASS_ID then
			if saved ~= true then
				return empty
			end
		elseif saved == nil then
			-- A class added to the shop after this stock was rolled stays out of
			-- stock until the next roll, so a paid reroll isn't thrown away.
			saved = false
		elseif type(saved) ~= "boolean" then
			return empty
		end
		available[id] = saved
	end
	return { Day = value.Day, RollSerial = value.RollSerial, Available = available }
end
function Stock.IsCurrent(stock: StockState, now: number): boolean
	return Stock.Normalize(stock).Day == Stock.GetDay(now)
end
function Stock.Roll(now: number, serial: number, lucky: boolean, sample: () -> number): StockState
	local available: { [string]: boolean } = {}
	for _, id in ClassConfig.SHOP_ORDER do
		local odds = ClassConfig.SHOP.STOCK_ODDS[id]
		local chance = if lucky then odds.lucky else odds.normal
		available[id] = if chance == 1 then true else sample() < chance
	end
	return { Day = Stock.GetDay(now), RollSerial = serial, Available = available }
end
return table.freeze(Stock)
