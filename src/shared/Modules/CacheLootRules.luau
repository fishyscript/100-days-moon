--!strict

export type Item = { spawnKind: string, itemType: string }
-- minimumLevel: the draw is left out of the pool while the shield is below that level.
export type PoolItem = { spawnKind: string, itemType: string, weight: number, minimumLevel: number? }
export type Definition = {
	displayName: string,
	templateName: string,
	starDust: number,
	guaranteed: { Item },
	rolls: { count: number, pool: { PoolItem } },
}

local Rules = {}

local function expect(condition: boolean, message: string): ()
	if not condition then
		error(`[CacheLootRules] {message}`, 3)
	end
end

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function expectString(value: any, path: string): ()
	expect(type(value) == "string" and value ~= "", `{path} must be a non-empty string`)
end

local function expectArray(value: any, path: string): ()
	expect(type(value) == "table", `{path} must be an array`)
	local count = 0
	for key in value do
		expect(type(key) == "number" and key % 1 == 0 and key >= 1, `{path} must be a dense array`)
		count += 1
	end
	for index = 1, count do
		expect(value[index] ~= nil, `{path} must be a dense array`)
	end
end

function Rules.ValidateDefinition(
	definition: any,
	isRegisteredItem: (spawnKind: string, itemType: string) -> boolean
): ()
	expect(type(definition) == "table", "definition must be a table")
	expectString(definition.displayName, "displayName")
	expectString(definition.templateName, "templateName")
	expect(
		isFinite(definition.starDust) and definition.starDust >= 0 and definition.starDust % 1 == 0,
		"starDust must be a finite nonnegative integer"
	)
	expectArray(definition.guaranteed, "guaranteed")
	expect(type(definition.rolls) == "table", "rolls must be a table")
	expectArray(definition.rolls.pool, "rolls.pool")
	local count = definition.rolls.count
	expect(
		isFinite(count) and count >= 0 and count % 1 == 0 and count <= #definition.rolls.pool,
		"rolls.count must be a nonnegative integer no larger than the pool"
	)
	local function validateItem(item: any, path: string): ()
		expect(type(item) == "table", `{path} must be a table`)
		expect(
			item.spawnKind == "Consumable" or item.spawnKind == "WorldItem",
			`{path}.spawnKind must be Consumable or WorldItem`
		)
		expectString(item.itemType, `{path}.itemType`)
		expect(
			isRegisteredItem(item.spawnKind, item.itemType),
			`{path} references unregistered {item.spawnKind} item {item.itemType}`
		)
	end
	for index, item in definition.guaranteed do
		validateItem(item, `guaranteed[{index}]`)
	end
	local seen: { [string]: boolean } = {}
	local totalWeight = 0
	local ungated = 0
	for index, item in definition.rolls.pool do
		local path = `rolls.pool[{index}]`
		validateItem(item, path)
		expect(isFinite(item.weight) and item.weight > 0, `{path}.weight must be positive and finite`)
		local minimumLevel = item.minimumLevel
		expect(
			minimumLevel == nil or (isFinite(minimumLevel) and minimumLevel >= 1 and minimumLevel % 1 == 0),
			`{path}.minimumLevel must be a positive integer when set`
		)
		local key = `{item.spawnKind}:{item.itemType}`
		expect(not seen[key], `{path} duplicates pool entry {key}`)
		seen[key] = true
		totalWeight += item.weight
		if minimumLevel == nil then
			ungated += 1
		end
	end
	expect(isFinite(totalWeight), "rolls.pool total weight must be finite")
	-- Every draw must be filled at level 1, so a cache never comes up short.
	expect(count <= ungated, "rolls.count must be no larger than the pool's draws without a minimumLevel")
end

-- Whether a draw is in the pool at this shield level.
function Rules.IsAvailableAt(item: PoolItem, level: number): boolean
	local minimumLevel = item.minimumLevel
	return minimumLevel == nil or (isFinite(level) and level >= minimumLevel)
end

-- `level` is the shield level when the cache is opened: draws gated above it are left out
-- (ValidateDefinition keeps enough ungated draws to fill every roll).
function Rules.Roll(definition: Definition, random: Random, level: number): { Item }
	local result: { Item } = {}
	for _, item in definition.guaranteed do
		table.insert(result, { spawnKind = item.spawnKind, itemType = item.itemType })
	end
	local pool: { PoolItem } = {}
	for _, item in definition.rolls.pool do
		if Rules.IsAvailableAt(item, level) then
			table.insert(pool, item)
		end
	end
	for _ = 1, definition.rolls.count do
		local totalWeight = 0
		for _, item in pool do
			totalWeight += item.weight
		end
		local remaining = random:NextNumber(0, totalWeight)
		local chosen = #pool
		for index, item in pool do
			remaining -= item.weight
			if remaining < 0 then
				chosen = index
				break
			end
		end
		local item = table.remove(pool, chosen)
		assert(item ~= nil, "[CacheLootRules] rolls.count exceeds the pool")
		table.insert(result, { spawnKind = item.spawnKind, itemType = item.itemType })
	end
	return result
end

function Rules.ArcPositions(
	count: number,
	origin: Vector3,
	forward: Vector3,
	right: Vector3,
	radiusStuds: number,
	arcDegrees: number,
	heightStuds: number
): { Vector3 }
	local positions: { Vector3 } = {}
	local arc = math.rad(arcDegrees)
	for index = 1, count do
		local angle = if count == 1 then 0 else -arc / 2 + arc * (index - 1) / (count - 1)
		local ahead = math.cos(angle) * radiusStuds
		local across = math.sin(angle) * radiusStuds
		table.insert(
			positions,
			Vector3.new(
				origin.X + forward.X * ahead + right.X * across,
				origin.Y + forward.Y * ahead + right.Y * across + heightStuds,
				origin.Z + forward.Z * ahead + right.Z * across
			)
		)
	end
	return positions
end

return table.freeze(Rules)
