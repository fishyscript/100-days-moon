--!strict

local SeedUtil = {}

local MAX_RANDOM_SEED = 2_147_483_647
local HASH_MULTIPLIER = 33
local HASH_START = 5381

local function isFiniteInteger(value: number): boolean
	return value == value and math.abs(value) < math.huge and value % 1 == 0
end

function SeedUtil.NormalizeSeed(value: number): number
	if not isFiniteInteger(value) then
		error(`[SeedUtil] Seed must be a finite integer; received {value}`, 2)
	end
	local normalized = value % MAX_RANDOM_SEED
	if normalized <= 0 then
		normalized += MAX_RANDOM_SEED
	end
	return normalized
end

function SeedUtil.HashString(value: string): number
	local hash = HASH_START
	for index = 1, #value do
		hash = bit32.band(hash * HASH_MULTIPLIER + string.byte(value, index), 0x7FFFFFFF)
	end
	return if hash == 0 then 1 else hash
end

function SeedUtil.DeriveSeed(worldSeed: number, namespace: string): number
	if namespace == "" then
		error("[SeedUtil] Namespace must not be empty", 2)
	end
	return SeedUtil.HashString(`{SeedUtil.NormalizeSeed(worldSeed)}:{namespace}`)
end

function SeedUtil.NewRandom(worldSeed: number, namespace: string): Random
	return Random.new(SeedUtil.DeriveSeed(worldSeed, namespace))
end

function SeedUtil.MakeDigest(parts: { string }): string
	return string.format("%08x", SeedUtil.HashString(table.concat(parts, "|")))
end

return table.freeze(SeedUtil)
