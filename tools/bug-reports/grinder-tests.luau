--!strict
-- Only vector/frame engine operations are doubled; tests execute repository rule modules.
local host = getfenv()
local vector = {}
local vectorMeta = {}
function vector.new(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, vectorMeta)
end
vector.zero = vector.new(0, 0, 0)
vectorMeta.__add = function(a, b)
	return vector.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vectorMeta.__sub = function(a, b)
	return vector.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMeta.__mul = function(a, b)
	return vector.new(a.X * b, a.Y * b, a.Z * b)
end
vectorMeta.__div = function(a, b)
	return vector.new(a.X / b, a.Y / b, a.Z / b)
end
vectorMeta.__index = function(a, key)
	if key == "Magnitude" then
		return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
	end
	if key == "Unit" then
		return a / a.Magnitude
	end
	if key == "Dot" then
		return function(self, b)
			return self.X * b.X + self.Y * b.Y + self.Z * b.Z
		end
	end
end
local frame = {}
local frameMeta = {}
local IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
-- A frame with a row-major rotation r. frame.new frames keep the identity, so their
-- point transforms are the plain translations older cases were written against.
local function makeFrame(position, r)
	local function rotate(point)
		return vector.new(
			r[1] * point.X + r[2] * point.Y + r[3] * point.Z,
			r[4] * point.X + r[5] * point.Y + r[6] * point.Z,
			r[7] * point.X + r[8] * point.Y + r[9] * point.Z
		)
	end
	return setmetatable({
		Position = position,
		RightVector = vector.new(r[1], r[4], r[7]),
		UpVector = vector.new(r[2], r[5], r[8]),
		LookVector = vector.new(-r[3], -r[6], -r[9]),
		_rotation = r,
		PointToObjectSpace = function(_, point)
			local d = point - position
			return vector.new(
				r[1] * d.X + r[4] * d.Y + r[7] * d.Z,
				r[2] * d.X + r[5] * d.Y + r[8] * d.Z,
				r[3] * d.X + r[6] * d.Y + r[9] * d.Z
			)
		end,
		PointToWorldSpace = function(_, point)
			return rotate(point) + position
		end,
	}, frameMeta)
end
frameMeta.__mul = function(a, b)
	local ra, rb = a._rotation or IDENTITY, b._rotation or IDENTITY
	local r = table.create(9, 0)
	for row = 0, 2 do
		for column = 1, 3 do
			r[row * 3 + column] = ra[row * 3 + 1] * rb[column]
				+ ra[row * 3 + 2] * rb[3 + column]
				+ ra[row * 3 + 3] * rb[6 + column]
		end
	end
	local pb = b.Position
	local rotated = vector.new(
		ra[1] * pb.X + ra[2] * pb.Y + ra[3] * pb.Z,
		ra[4] * pb.X + ra[5] * pb.Y + ra[6] * pb.Z,
		ra[7] * pb.X + ra[8] * pb.Y + ra[9] * pb.Z
	)
	return makeFrame(rotated + a.Position, r)
end
function frame.new(x, y, z)
	local position = if type(x) == "table" then x else vector.new(x or 0, y or 0, z or 0)
	return makeFrame(position, IDENTITY)
end
-- Rotation about Y only (the grinder's turn); the X and Z angles must be 0.
function frame.Angles(rx, ry, rz)
	assert(rx == 0 and rz == 0, "the test frame only rotates about Y")
	local c, s = math.cos(ry), math.sin(ry)
	return makeFrame(vector.new(0, 0, 0), { c, 0, s, 0, 1, 0, -s, 0, c })
end
local environment = { Vector3 = vector, CFrame = frame }
local function load(name, extra)
	local chunk = assert(loadstring(sources[name], name))
	local env = extra or {}
	for k, v in environment do
		env[k] = v
	end
	setfenv(chunk, setmetatable(env, { __index = host }))
	return chunk()
end
local rules = load("Intake")
local placement = load("Placement")
local tests = load("Tests", {
	game = {
		GetService = function()
			return { Shared = { Modules = { GrinderIntakeRules = "Intake" } } }
		end,
	},
	script = { Parent = { Parent = { Modules = { WorldItemPlacementRules = "Placement" } } } },
	require = function(name)
		return if name == "Intake" then rules else placement
	end,
})
tests.Run()

local count = 0
local function expect(condition, message)
	count += 1
	assert(condition, message)
end
for _, capacity in { 5, 10, 15 } do
	local players = {}
	local player = { Parent = players }
	local items = {}
	local expectedYield = 0
	for index = 1, capacity do
		local amount = if index % 2 == 0 then 2 else 1
		items[index] =
			{ kind = "WorldItem", itemType = if amount == 2 then "IronChunk" else "IronFragment", amount = amount }
		expectedYield += amount
	end
	local sack = { items = items, lastDropAt = -math.huge }
	local loose, materials, consumed = {}, 0, 0
	local environment = {
		SackSystem = {},
		Players = players,
		RunState = {
			CanPlayerAct = function()
				return true
			end,
		},
		hasSackEquipped = function()
			return true
		end,
		playerSacks = { [player] = sack },
		WorldItemSystem = {
			GetDraggedItem = function()
				return nil
			end,
		},
		GameConfig = { SACK = { DROP_COOLDOWN_SECONDS = 0 } },
		SackReason = { Invalid = 1, NotAlive = 2, NotEquipped = 3, Busy = 4, Cooldown = 5, None = 0 },
		getDropPosition = function()
			return vector.zero
		end,
		syncAttributes = function() end,
		feedGenerator = function()
			return false
		end,
	}
	local failRestore = true
	environment.restoreStoredItem = function(stored)
		expect(sack.items[#sack.items] == stored, "bracelet removed its item before the spawn succeeded")
		if failRestore then
			return false
		end
		local item =
			{ Parent = {}, Anchored = false, amount = stored.amount, itemType = stored.itemType, locked = false }
		item.SetAttribute = function() end
		loose[#loose + 1] = item
		return true
	end
	local dropSystem = load("SackDrop", environment)
	local before = items[#items]
	expect(not dropSystem.DropLast(player), "failed spawn reported success")
	expect(#items == capacity and items[#items] == before, "failed spawn changed bracelet contents/order")
	failRestore = false
	local active = true
	local machinesReady = true
	local processQueue, claimed = {}, {}
	local processEnvironment = {
		GameConfig = { RUN_OPENING = { CONSTRUCTION = { MACHINES_READY_ATTRIBUTE = "OpeningMachinesReady" } } },
		Workspace = {
			GetAttribute = function(_, key)
				return if key == "OpeningMachinesReady" then machinesReady else nil
			end,
		},
		ShieldGenerator = {
			IsActive = function()
				return active
			end,
		},
		claimedItems = claimed,
		processQueue = processQueue,
		processQueueHead = 1,
		activeProcess = nil,
		getItemDefinition = function(item)
			return item.itemType,
				if item.itemType == "EmergencyFuelCell" then nil else { materialId = "Iron", yieldCount = item.amount }
		end,
		touchesGrinderCollision = function()
			return false
		end,
		overlapsVisualCapture = function()
			return true
		end,
		resolveContributor = function()
			return player
		end,
		moveItemIntoGrinder = function(item)
			item.Anchored = true
			return true
		end,
		applyProcessingCollisionGroup = function()
			return {}
		end,
		restoreProcessingState = function(process)
			process.item.Anchored = process.originalAnchored
		end,
		startNextProcess = function() end,
		CONFIG = { CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME = "Contributor" },
		CraftingSystem = {
			AddMaterial = function(_, _, amount)
				materials += amount
				return true
			end,
		},
		TutorialProgressSystem = { RecordAction = function() end },
		WorldItemSystem = {
			TryLockWorldItem = function(item)
				if item.locked then
					return false
				end
				item.locked = true
				return true
			end,
			UnlockWorldItem = function(item)
				item.locked = false
			end,
			IsWorldItemLocked = function(item)
				return item.locked
			end,
			SetLastInteractor = function(item, who)
				item.lastInteractor = who
			end,
			DestroyItem = function(item)
				item.Parent = nil
				consumed += 1
			end,
		},
		Players = players,
		grinder = { Parent = nil },
		stopGrinderSound = function() end,
	}
	local process = load("Claim", processEnvironment)
	while #items > 0 do
		expect(dropSystem.DropLast(player), "full bracelet drop failed")
		local item = loose[#loose]
		machinesReady = false
		expect(
			not process.claim(item, player, true) and not item.locked and not item.Anchored,
			"unfinished grinder captured ore"
		)
		machinesReady = true
		expect(process.claim(item, player, true), "dropped ore was not claimed")
		expect(process.claim(item, player, true), "repeat claim should acknowledge existing claim")
	end
	expect(#processQueue == capacity, "repeat claim duplicated processing queue")
	local reject = { itemType = "EmergencyFuelCell", locked = false }
	expect(not process.claim(reject, player, true) and not reject.locked, "startup fuel was locked by grinder")
	active = false
	local stopped = load("PowerLoss", processEnvironment)
	stopped()
	expect(#processQueue == 0, "power loss retained queue")
	for _, item in loose do
		expect(not item.locked and not item.Anchored, "power loss stranded locked/anchored ore")
		-- Kept, so the scan takes it again for the same player when power returns.
		expect(item.lastInteractor == player, "power loss cleared the queued ore's contributor")
	end
	active = true
	for _, item in loose do
		expect(process.claim(item, player, true), "restored loose ore was not claimable")
	end
	for _, entry in table.clone(processQueue) do
		processEnvironment.activeProcess = entry
		process.finish(entry)
		process.finish(entry)
	end
	expect(materials == expectedYield, `capacity {capacity} violated fragment=1/chunk=2 material conservation`)
	expect(consumed == capacity, "ore item destroyed zero or multiple times")
	expect(#items == 0, "successfully dropped items remained in bracelet")
end
print(`PASS {count} grinder transaction, queue and material conservation assertions`)

-- The loose-ore capture zone (playtest 2026-11-22, part 1): ore anywhere around the machine goes
-- in, through the real tryClaimItem, onItemReleased and scan; carried or ownerless ore does not.
do
	local zoneChecks = 0
	local function expectZone(condition, message)
		zoneChecks += 1
		assert(condition, message)
	end
	local player = { UserId = 7 }
	local inZone, contributor = true, player
	local credited, queue, claimed = 0, {}, {}
	local zoneEnvironment = {
		GameConfig = { RUN_OPENING = { CONSTRUCTION = { MACHINES_READY_ATTRIBUTE = "OpeningMachinesReady" } } },
		Workspace = {
			GetAttribute = function()
				return true
			end,
		},
		ShieldGenerator = {
			IsActive = function()
				return true
			end,
		},
		claimedItems = claimed,
		processQueue = queue,
		getItemDefinition = function(item)
			return item.itemType, if item.itemType == "RationBar" then nil else { materialId = "Coal", yieldCount = 1 }
		end,
		overlapsVisualCapture = function()
			error("the zone claim must not depend on the tray box")
		end,
		overlapsCaptureZone = function()
			return inZone
		end,
		resolveContributor = function(_, preferred)
			return preferred or contributor
		end,
		moveItemIntoGrinder = function(item)
			item.Anchored = true
			return true
		end,
		applyProcessingCollisionGroup = function()
			return {}
		end,
		restoreProcessingState = function() end,
		startNextProcess = function() end,
		CONFIG = { CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME = "Contributor" },
		CraftingSystem = {
			AddMaterial = function(_, _, amount)
				credited += amount
				return true
			end,
		},
		TutorialProgressSystem = { RecordAction = function() end },
		WorldItemSystem = {
			-- The real lock refuses anything that isn't lying loose in the world.
			TryLockWorldItem = function(item)
				if item.locked or item.state ~= "World" then
					return false
				end
				item.locked = true
				return true
			end,
			UnlockWorldItem = function(item)
				item.locked = false
			end,
			IsWorldItemLocked = function(item)
				return item.locked
			end,
			SetLastInteractor = function() end,
			DestroyItem = function(item)
				item.Parent = nil
			end,
		},
		grinder = { Parent = nil },
		stopGrinderSound = function() end,
	}
	local function ore(state)
		local attributes = {}
		return {
			itemType = "CoalFragment",
			state = state or "World",
			locked = false,
			Anchored = false,
			Parent = {},
			SetAttribute = function(_, key, value)
				attributes[key] = value
			end,
			attributes = attributes,
		}
	end
	local claim = load("Claim", zoneEnvironment)

	local onRoof = ore()
	expectZone(claim.claim(onRoof, nil, false), "a loose piece on the grinder's roof was not claimed")
	expectZone(onRoof.locked and onRoof.Anchored, "a roof claim did not lock and seat the piece")
	expectZone(onRoof.attributes.Contributor == 7, "a roof claim lost its contributor")
	expectZone(claim.claim(onRoof, nil, false) and #queue == 1, "a second touch queued the piece twice")

	inZone = false
	local outside = ore()
	expectZone(not claim.claim(outside, nil, false) and not outside.locked, "a piece outside the zone was claimed")
	inZone = true

	local carried = ore("Dragged")
	expectZone(not claim.claim(carried, nil, false), "a piece in someone's hands was claimed")
	expectZone(not carried.locked and not carried.Anchored, "a carried piece was locked or seated")

	contributor = nil
	local spilled = ore()
	expectZone(not claim.claim(spilled, nil, false) and not spilled.locked, "a piece with no contributor was claimed")
	contributor = player

	local food = ore()
	food.itemType = "RationBar"
	expectZone(not claim.claim(food, nil, false) and not food.locked, "a non-grindable item was claimed")

	for _, process in table.clone(queue) do
		zoneEnvironment.activeProcess = process
		claim.finish(process)
		claim.finish(process)
	end
	expectZone(credited == 1, "a zone claim credited zero or several times")

	-- Letting go anywhere in the zone claims; a cancelled release or a piece outside doesn't.
	local releasedClaims = {}
	local releaseEnvironment = {
		DragReason = { None = 0, Cancelled = 3 },
		overlapsCaptureZone = function()
			return inZone
		end,
		overlapsVisualCapture = function()
			return false
		end,
		tryClaimItem = function(item, who, confirmed)
			table.insert(releasedClaims, { item = item, player = who, confirmed = confirmed })
			return true
		end,
	}
	local onReleased = load("Release", releaseEnvironment)
	local released = ore()
	onReleased(player, released, vector.zero, 0)
	expectZone(
		#releasedClaims == 1 and releasedClaims[1].player == player and releasedClaims[1].confirmed == true,
		"letting go beside the grinder (outside the tray) did not claim for the carrier"
	)
	onReleased(player, ore(), vector.zero, 3)
	inZone = false
	onReleased(player, ore(), vector.zero, 0)
	expectZone(#releasedClaims == 1, "a cancelled release or one outside the zone claimed")
	inZone = true

	-- The scan queries the capture zone, not the tray box.
	local zoneFrame, zoneSize = frame.new(1, 2, 3), vector.new(15, 10, 11)
	local queried, scanned = nil, {}
	local piece = ore()
	local scanEnvironment = {
		scanSeenItems = {},
		captureZoneCFrame = zoneFrame,
		captureZoneSize = zoneSize,
		visualHitbox = { CFrame = frame.new(), Size = vector.new(4, 2, 2) },
		worldItemOverlapParams = {},
		Workspace = {
			GetPartBoundsInBox = function(_, cf, size)
				queried = { cf = cf, size = size }
				return { piece, piece }
			end,
		},
		WorldItemSystem = {
			ResolveItemHandle = function(part)
				return part
			end,
		},
		tryClaimItem = function(item, who, confirmed)
			table.insert(scanned, { item = item, player = who, confirmed = confirmed })
			return true
		end,
	}
	load("Scan", scanEnvironment)()
	expectZone(queried ~= nil and queried.cf == zoneFrame and queried.size == zoneSize, "the scan did not use the zone")
	expectZone(
		#scanned == 1 and scanned[1].player == nil and scanned[1].confirmed == true,
		"the scan claimed a piece twice or re-queried the zone it already searched"
	)
	print(`PASS {zoneChecks} grinder capture zone claim assertions`)
end

-- Fuel dropped from the bracelet while facing the generator goes straight in; anything else drops normally.
do
	local feedChecks = 0
	local function expectFeed(condition, message)
		feedChecks += 1
		assert(condition, message)
	end
	local player = { Parent = {} }
	local feedPosition = vector.new(1, 2, 3)
	local generatorTakes, consumeResult, restoreWorks, storeAgainWorks = true, true, true, true
	local asked, restored, consumed, takenBack, warned = {}, {}, {}, {}, 0
	local feed = load("SackFeed", {
		ShieldGenerator = {
			ResolveHandFeedPosition = function(who, itemType, fuelValue)
				table.insert(asked, { who = who, itemType = itemType, fuelValue = fuelValue })
				return if generatorTakes then feedPosition else nil
			end,
			ConsumeHandFedItem = function(handle)
				table.insert(consumed, handle)
				if consumeResult == "error" then
					error("level visual swap failed")
				end
				return consumeResult
			end,
		},
		WorldItemSystem = {
			GetStoredFuelValue = function(itemType)
				return if itemType == "Coal_Chunk" then 15 else nil
			end,
			TakeNearbyForStorage = function(who, handle)
				table.insert(takenBack, { who = who, handle = handle })
				if storeAgainWorks == "error" then
					error("rigid carry failed")
				end
				return if storeAgainWorks then { kind = handle.stored.kind, itemType = handle.stored.itemType } else nil
			end,
		},
		restoreStoredItem = function(stored, position, context, who)
			table.insert(restored, { stored = stored, position = position, context = context, who = who })
			return if restoreWorks then { stored = stored } else nil
		end,
		warn = function()
			warned += 1
		end,
	})
	expectFeed(type(feed) == "function", "SackSystem has no feedGenerator")
	local coal = { kind = "WorldItem", itemType = "Coal_Chunk" }
	local fed, again = feed(player, coal)
	expectFeed(fed and again == nil, "coal aimed at the generator did not go in")
	expectFeed(
		asked[1].who == player and asked[1].itemType == "Coal_Chunk" and asked[1].fuelValue == 15,
		"the generator was asked about the wrong item"
	)
	expectFeed(
		restored[1].context == "Feed" and restored[1].position == feedPosition and restored[1].who == player,
		"the fed item was not restored at the generator's spot"
	)
	expectFeed(#consumed == 1 and consumed[1].stored == coal, "the fed item was not handed to the generator")
	local corpse = { kind = "EnemyCorpse", corpseId = "c", enemyType = "SwordAlien", fuelValue = 20 }
	expectFeed(feed(player, corpse), "a corpse aimed at the generator did not go in")
	expectFeed(
		-- The enemy type, as the corpse's ItemType at the intake (its fuel credit multiplier).
		asked[2].itemType == "SwordAlien" and asked[2].fuelValue == 20,
		"a corpse feed lost its enemy type or fuel value"
	)
	expectFeed(not feed(player, { kind = "Astronaut", astronautId = "a" }), "an astronaut was fed to the generator")
	expectFeed(not feed(player, { kind = "WorldItem", itemType = "Lunar_MRE" }), "food was fed to the generator")
	expectFeed(#asked == 2, "the generator was asked about an item with no fuel")
	generatorTakes = false
	expectFeed(not feed(player, coal) and #restored == 2, "a feed the generator declined still restored the item")
	generatorTakes, restoreWorks = true, false
	expectFeed(not feed(player, coal) and #consumed == 2, "a feed whose restore failed was reported as fed")
	restoreWorks, consumeResult = true, false
	fed, again = feed(player, coal)
	expectFeed(
		not fed and again ~= nil and again.itemType == "Coal_Chunk" and #takenBack == 1 and takenBack[1].who == player,
		"an item the generator turned down was not stored again for a normal drop"
	)
	expectFeed(warned == 0, "storing a turned-down item again was logged as a fault")
	storeAgainWorks = false
	fed, again = feed(player, coal)
	expectFeed(fed and again == nil and warned == 1, "an item that couldn't be stored again stayed in the bracelet")
	storeAgainWorks = "error"
	fed, again = feed(player, coal)
	expectFeed(fed and again == nil and warned == 2, "an item whose store-back threw stayed in the bracelet too")
	storeAgainWorks, consumeResult = true, "error"
	fed, again = feed(player, coal)
	expectFeed(
		fed and again == nil and warned == 3 and #takenBack == 3,
		"a take-in error must leave the bracelet, so the item can't be fed twice"
	)
	consumeResult = true

	-- DropLast: a fed item leaves the bracelet without a drop spot; an unfed one drops normally.
	local mre = { kind = "WorldItem", itemType = "Lunar_MRE" }
	local items = { mre, coal }
	local sack = { items = items, lastDropAt = -math.huge }
	local feedReply, dropSpots, drops, syncs, dropRefused = { true }, 0, {}, 0, false
	local dropSystem = load("SackDrop", {
		SackSystem = {},
		Players = player.Parent,
		RunState = {
			CanPlayerAct = function()
				return true
			end,
		},
		hasSackEquipped = function()
			return true
		end,
		playerSacks = { [player] = sack },
		WorldItemSystem = {
			GetDraggedItem = function()
				return nil
			end,
		},
		GameConfig = { SACK = { DROP_COOLDOWN_SECONDS = 0 } },
		SackReason = { Invalid = 1, NotAlive = 2, NotEquipped = 3, Busy = 4, Cooldown = 5, None = 0 },
		getDropPosition = function()
			dropSpots += 1
			return if dropRefused then nil else vector.zero
		end,
		syncAttributes = function()
			syncs += 1
		end,
		feedGenerator = function()
			return table.unpack(feedReply)
		end,
		restoreStoredItem = function(stored, _position, context)
			table.insert(drops, { stored = stored, context = context })
			return { stored = stored }
		end,
	})
	expectFeed(dropSystem.DropLast(player) and #items == 1, "a fed item stayed in the bracelet")
	expectFeed(dropSpots == 0 and #drops == 0, "a fed item also looked for a drop spot")
	local storedAgain = { kind = "WorldItem", itemType = "Lunar_MRE", again = true }
	feedReply, dropRefused = { false, storedAgain }, true
	expectFeed(
		not dropSystem.DropLast(player) and #items == 1 and items[1] == storedAgain,
		"a turned-down item lost its stored-again entry when the normal drop refused"
	)
	expectFeed(sack.lastDropAt > -math.huge, "a turned-down feed didn't start the drop cooldown")
	sack.lastDropAt, dropRefused, dropSpots, syncs = -math.huge, false, 0, 1
	expectFeed(dropSystem.DropLast(player) and #items == 0, "an unfed item did not drop")
	expectFeed(
		dropSpots == 1 and drops[1].context == "Drop" and drops[1].stored == storedAgain,
		"an item stored again skipped the normal drop or dropped the old entry"
	)
	expectFeed(syncs == 3, "the bracelet entry swap was not published")
	print(`PASS {feedChecks} generator hand-feed assertions`)
end

-- The real restore: a fed world item spawns exactly where the generator asked, past the item cap.
do
	local restoreChecks = 0
	local function expectRestore(condition, message)
		restoreChecks += 1
		assert(condition, message)
	end
	local spawns, handle = {}, { name = "handle" }
	local restore = load("SackRestore", {
		WorldItemSystem = {
			SpawnStoredItem = function(itemType, position, bypassCap, sourcePlayer, exactPosition)
				table.insert(spawns, {
					itemType = itemType,
					position = position,
					bypassCap = bypassCap,
					sourcePlayer = sourcePlayer,
					exactPosition = exactPosition,
				})
				return handle
			end,
		},
		restorers = {
			EnemyCorpse = function(_item, _position, context)
				if context == "Spill" then
					error("restorer exploded")
				end
				return handle
			end,
		},
		warn = function() end,
	})
	local player = {}
	local coal = { kind = "WorldItem", itemType = "Coal_Chunk" }
	local at = vector.new(4, 5, 6)
	expectRestore(restore(coal, at, "Feed", player) == handle, "a fed world item lost its handle")
	expectRestore(
		spawns[1].position == at
			and spawns[1].bypassCap == true
			and spawns[1].sourcePlayer == player
			and spawns[1].exactPosition == true,
		"a fed world item was re-fitted, capped or lost its feeder"
	)
	restore(coal, at, "Drop", player)
	expectRestore(
		spawns[2].bypassCap == false and spawns[2].sourcePlayer == player and spawns[2].exactPosition == false,
		"an ordinary drop changed how it spawns"
	)
	restore(coal, at, "Spill", player)
	expectRestore(
		spawns[3].bypassCap == true and spawns[3].sourcePlayer == nil and spawns[3].exactPosition == false,
		"a spill changed how it spawns"
	)
	local corpse = { kind = "EnemyCorpse", corpseId = "c", fuelValue = 20 }
	expectRestore(restore(corpse, at, "Feed", player) == handle, "a restorer's handle was dropped")
	expectRestore(restore(corpse, at, "Spill", nil) == nil, "a failing restorer reported a handle")
	expectRestore(restore({ kind = "Unknown" }, at, "Drop", player) == nil, "an unregistered kind restored")
	print(`PASS {restoreChecks} bracelet restore context assertions`)
end

local releaseCount, claimCount = 0, 0
local actualOverlap, blocked, startBlocked = false, true, false
local guide = { CFrame = frame.new(0, 6.622, 0), Size = vector.new(5.445435, 2.244, 2.70174) }
local item = {
	Position = vector.new(0, 6.622, -3),
	CFrame = frame.new(0, 6.622, -3),
	Size = vector.new(1, 1, 1),
	GetAttribute = function()
		return 1
	end,
}
local env = {
	getItemDefinition = function()
		return "IronFragment", {}
	end,
	ShieldGenerator = {
		IsActive = function()
			return true
		end,
	},
	overlapsVisualCapture = function()
		return actualOverlap
	end,
	touchesGrinderCollision = function()
		return false
	end,
	isPositionInsideVisualCapture = function(position)
		return rules.IsInside(position, guide.CFrame, guide.Size)
	end,
	GrinderIntakeRules = rules,
	GroundQuery = {
		AppendGroundExclusion = function(list)
			return list
		end,
	},
	visualHitbox = guide,
	WorldItemSystem = {
		GetWorldItemsContainer = function()
			return {}
		end,
		EndDrag = function()
			releaseCount += 1
		end,
	},
	tryClaimItem = function()
		claimCount += 1
		return true
	end,
	RaycastParams = {
		new = function()
			return {}
		end,
	},
	OverlapParams = {
		new = function()
			return {}
		end,
	},
	Enum = { RaycastFilterType = { Exclude = 1 } },
	Workspace = {
		GetPartBoundsInBox = function()
			return if startBlocked then { {} } else {}
		end,
		Blockcast = function()
			return if blocked then {} else nil
		end,
	},
}
local drag = load("DragCapture", env)
drag({}, item, vector.new(0, 6.622, -2), vector.new(0, 6.622, 0))
expect(releaseCount == 0 and claimCount == 0, "unclamped through-wall cursor authorized grinder capture")
drag({}, item, vector.new(0, 6.622, 0), vector.new(0, 6.622, 0))
expect(releaseCount == 0, "blocked front sweep authorized assisted capture")
blocked = false
startBlocked = true
drag({}, item, vector.new(0, 6.622, 0), vector.new(0, 6.622, 0))
expect(releaseCount == 0, "starting item overlap bypassed sweep")
startBlocked = false
drag({}, item, vector.new(0, 6.622, 0), vector.new(0, 6.622, 0))
expect(releaseCount == 1 and claimCount == 1, "clear front assisted capture did not release/claim exactly once")
actualOverlap = true
drag({}, item, vector.new(0, 6.622, -2), vector.new(0, 6.622, -2))
expect(releaseCount == 2 and claimCount == 2, "actual item overlap was not accepted")
print("PASS 5 real grinder drag authorization assertions")

-- Real drop resolver, with deterministic axis-aligned engine query doubles.
local worldBoxes = {}
local function rayBox(origin, delta, min, max)
	local first, last = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		if math.abs(delta[axis]) < 1e-8 then
			if origin[axis] < min[axis] or origin[axis] > max[axis] then
				return nil
			end
		else
			local a, b = (min[axis] - origin[axis]) / delta[axis], (max[axis] - origin[axis]) / delta[axis]
			if a > b then
				a, b = b, a
			end
			first, last = math.max(first, a), math.min(last, b)
			if first > last then
				return nil
			end
		end
	end
	return first
end
local root = { Position = vector.new(0, 5.5, -4), CFrame = frame.new() }
root.CFrame.LookVector = vector.new(0, 0, 1)
local intake = {
	Position = vector.new(0, 6.62251, 0),
	CFrame = frame.new(0, 6.62251, 0),
	Size = vector.new(5.445435, 2.244088, 2.70174),
	IsA = function()
		return true
	end,
}
local tray = {
	FindFirstChild = function()
		return intake
	end,
}
local area = {
	FindFirstChild = function()
		return tray
	end,
}
local map = {
	FindFirstChild = function()
		return area
	end,
}
local resolverEnv = {
	WorldItemSystem = {},
	getRootPart = function()
		return root
	end,
	isFiniteVector3 = function()
		return true
	end,
	ensureWorldItemsFolder = function()
		return {}
	end,
	dropRaycastParams = {},
	GrinderIntakeRules = rules,
	WorldItemPlacementRules = placement,
	-- The flat ground's box-check exclusion (GroundQuery); this fixture has no ground folder.
	GroundQuery = {
		AppendGroundExclusion = function(list)
			return list
		end,
	},
	OverlapParams = {
		new = function()
			return {}
		end,
	},
	Enum = { RaycastFilterType = { Exclude = 1 } },
	GameConfig = {
		WORLD_ITEMS = {
			DROP_ORIGIN_UP_STUDS = 2.5,
			DROP_DISTANCE = 8,
			DROP_SURFACE_PROBE_UP_STUDS = 12,
			DROP_SURFACE_PROBE_DOWN_STUDS = 28,
			DROP_SURFACE_CLEARANCE_STUDS = 0.1,
			DROP_SEARCH_STEP_STUDS = 0.5,
		},
		CRAFTING = {
			GAME_MAP_NAME = "GameMap",
			CRAFT_AREA_NAME = "CraftArea",
			GRINDER = { MODEL_NAME = "Grinder", VISUAL_HITBOX_NAME = "VisualHitbox" },
		},
	},
	Workspace = {
		FindFirstChild = function()
			return map
		end,
		GetPartBoundsInBox = function(_, cf, size)
			for _, box in worldBoxes do
				local min, max = box[1] - size * 0.5, box[2] + size * 0.5
				local p = cf.Position
				if p.X > min.X and p.X < max.X and p.Y > min.Y and p.Y < max.Y and p.Z > min.Z and p.Z < max.Z then
					return { {} }
				end
			end
			return {}
		end,
		Blockcast = function(_, cf, size, direction)
			local first = nil
			for _, box in worldBoxes do
				local t = rayBox(cf.Position, direction, box[1] - size * 0.5, box[2] + size * 0.5)
				if t and (not first or t < first) then
					first = t
				end
			end
			return if first then { Distance = direction.Magnitude * first } else nil
		end,
		Raycast = function(_, origin, _direction)
			return { Position = vector.new(origin.X, 2.5, origin.Z), Normal = vector.new(0, 1, 0) }
		end,
	},
}
local resolver = load("DropResolver", resolverEnv)
for _, distance in { 1, 3, 6 } do
	root.Position = vector.new(0, 5.5, -intake.Size.Z * 0.5 - distance)
	worldBoxes = { { vector.new(-2.7227, 5.066, -1.35087), vector.new(2.7227, 5.500466, 1.35087) } }
	local point = resolver({}, vector.new(2, 2, 2))
	expect(
		point ~= nil and rules.IsInside(point, intake.CFrame, intake.Size),
		`real resolver misses tray at {distance} studs`
	)
	expect(point ~= nil and point.Z < 0, "close drop spawned behind machine")
end
root.Position = vector.new(0, 5.5, -4)
worldBoxes = { { vector.new(-10, 0, -2.1), vector.new(10, 20, -1.9) } }
local point = resolver({}, vector.new(2, 2, 2))
expect(point ~= nil and point.Z < -3, "blocking wall did not retain drop on player's side")
worldBoxes = { { vector.new(-2, 0, -5), vector.new(2, 20, -3) } }
expect(resolver({}, vector.new(2, 2, 2)) == nil, "occupied starting point spawned through wall")
print("PASS 8 real drop resolver assertions with deterministic physics doubles")

local collisionContainer = {}
local function fixturePart(name, collidable, isCollision)
	return {
		Name = name,
		CanCollide = collidable,
		CanQuery = true,
		IsA = function(_, class)
			return class == "BasePart"
		end,
		IsDescendantOf = function(_, ancestor)
			return isCollision and ancestor == collisionContainer
		end,
	}
end
local decorativeHopper = fixturePart("Runtime_RSP_Hopper_WarmWhiteArmor", false, false)
local decorativeDrum = fixturePart("Runtime_RSP_Drum", false, false)
local authoredBlocker = fixturePart("AuthoredBlocker", true, false)
local floor = fixturePart("IntakeFloor", true, true)
local wall = fixturePart("IntakeRear", true, true)
local base = fixturePart("Runtime_RSP_Collision_Base", true, true)
local model = {
	GetDescendants = function()
		return { decorativeHopper, decorativeDrum, authoredBlocker, floor, wall, base }
	end,
}
load("QuerySetup", {})(model, collisionContainer)
expect(not decorativeHopper.CanQuery, "noncolliding hopper art still blocks the fuel pickup ray")
expect(not decorativeDrum.CanQuery, "noncolliding drum art still blocks world-item queries")
expect(authoredBlocker.CanQuery, "physical authored blocker lost queries")
expect(floor.CanQuery and wall.CanQuery and base.CanQuery, "real grinder floor/wall/base lost obstruction queries")
print("PASS 4 real grinder decorative-query setup assertions")

local restoredChecks = 0
local function expectRestored(value, message)
	restoredChecks += 1
	assert(value, message)
end
local rotatedFrame = frame.new(0, 0, 0)
local diagonal = math.sqrt(0.5)
rotatedFrame.RightVector = vector.new(diagonal, 0, -diagonal)
rotatedFrame.LookVector = vector.new(-diagonal, 0, -diagonal)
local handle = { Position = vector.new(0, 0, 0), CFrame = rotatedFrame, Size = vector.new(2, 2, 2) }
local rootIsModel = false
local modelFrame = frame.new(10, 0, 0)
local root = {
	IsA = function(_, class)
		return rootIsModel and class == "Model"
	end,
	GetBoundingBox = function()
		return modelFrame, vector.new(6, 4, 3)
	end,
}
local record = { root = root }
local definition = { storable = true, resourcePickup = {} }
local seenEnvelope, seenPosition = nil, nil
local shouldFail, shouldThrow = false, false
local destroyed = 0
local spawnEnvironment = {
	WorldItemSystem = {
		ResolveDropPosition = function(_, size)
			seenEnvelope = size
			if shouldThrow then
				error("query failure")
			end
			return if shouldFail then nil else vector.new(20, 5, 0)
		end,
		DestroyItem = function()
			destroyed += 1
		end,
	},
	WorldItemPlacementRules = placement,
	recordsByPart = { [handle] = record },
	getItemDefinition = function()
		return "IronFragment", definition
	end,
	createItem = function()
		return handle
	end,
	setRecordPosition = function(_, position)
		seenPosition = position
	end,
}
local spawn = load("StoredSpawn", spawnEnvironment)
expectRestored(spawn("IronFragment", vector.zero, false, {}) == handle, "rotated authored stored item did not spawn")
expectRestored(
	seenEnvelope ~= nil
		and math.abs(seenEnvelope.X - math.sqrt(8)) < 1e-5
		and math.abs(seenEnvelope.Z - math.sqrt(8)) < 1e-5,
	"SpawnStoredItem ignored rotated collider corners"
)
definition.resourcePickup = nil
rootIsModel = true
handle.Position = vector.new(11, 0, 0)
spawn("RationBar", vector.zero, false, {})
expectRestored(
	seenEnvelope ~= nil and seenEnvelope.X == 6 and seenEnvelope.Y == 4 and seenEnvelope.Z == 3,
	"SpawnStoredItem omitted complete model envelope"
)
expectRestored(seenPosition ~= nil and seenPosition.X == 21, "model bounding-box center offset was lost during spawn")
shouldFail = true
expectRestored(
	spawn("RationBar", vector.zero, false, {}) == nil and destroyed == 1,
	"unsafe stored spawn was not rolled back"
)
shouldFail = false
shouldThrow = true
expectRestored(
	spawn("RationBar", vector.zero, false, {}) == nil and destroyed == 2,
	"query exception left a duplicate loose item"
)
shouldThrow = false
seenEnvelope, seenPosition = nil, nil
destroyed = 0
expectRestored(
	spawn("RationBar", vector.new(3, 0, 0), true, {}, true) == handle
		and seenEnvelope == nil
		and seenPosition == nil
		and destroyed == 0,
	"an exact-position stored spawn (the generator feed) was re-fitted to a drop spot"
)

local storedFolder, worldFolder, astronautFolder = {}, {}, {}
local actor = { UserId = 42 }
local restoredModel = { Parent = storedFolder }
local restoredHandle = { Position = vector.new(11, 0, 0), lastInteractor = nil }
local offsetCalls = 0
local failGeometry, failRegistration = false, false
local boundsFrame = frame.new(10, 0, 0)
restoredModel.GetBoundingBox = function()
	return boundsFrame, vector.new(6, 4, 3)
end
restoredModel.TranslateBy = function(_, offset)
	restoredHandle.Position = restoredHandle.Position + offset
	boundsFrame = frame.new(boundsFrame.Position + offset)
end
local externalWorld = {
	ResolveDropPosition = function(_, size)
		seenEnvelope = size
		return if failGeometry then nil else vector.new(20, 5, 0)
	end,
	GetWorldItemsContainer = function()
		return worldFolder
	end,
	SetLastInteractor = function(item, player)
		item.lastInteractor = player
		return true
	end,
}
local modelResolver = load("ModelOffset", { WorldItemSystem = externalWorld, WorldItemPlacementRules = placement })
externalWorld.ResolveModelDropOffset = function(player, model)
	offsetCalls += 1
	return modelResolver(player, model)
end
local corpseRecord = { dead = true, corpseState = "Stored", model = restoredModel, root = restoredHandle }
local heldPoses = 0
local corpse = load("CorpseRestore", {
	holdDeathPose = function(record)
		if record == corpseRecord then
			heldPoses += 1
		end
	end,
	recordsById = { corpse = corpseRecord },
	getStoredCorpseFolder = function()
		return storedFolder
	end,
	WorldItemSystem = externalWorld,
	setCollisionGroup = function() end,
	CORPSE_COLLISION_GROUP = "Corpse",
	registerCorpse = function(record)
		record.root.lastInteractor = nil
		return not failRegistration
	end,
})
local corpseItem = { kind = "EnemyCorpse", corpseId = "corpse", fuelValue = 20 }
failGeometry = true
local originalPosition = restoredHandle.Position
expectRestored(not corpse(corpseItem, vector.zero, "Drop", actor), "unsafe corpse drop succeeded")
expectRestored(
	restoredModel.Parent == storedFolder
		and corpseRecord.corpseState == "Stored"
		and restoredHandle.Position == originalPosition,
	"unsafe corpse drop mutated stored parent/state/position"
)
failGeometry = false
expectRestored(corpse(corpseItem, vector.zero, "Drop", actor), "safe corpse drop failed")
expectRestored(
	restoredHandle.lastInteractor == actor,
	"successful corpse bracelet drop lost rejection-notice attribution"
)
expectRestored(
	seenEnvelope ~= nil and seenEnvelope.X == 6 and restoredHandle.Position.X == 21 and restoredHandle.Position.Y == 5,
	"corpse drop did not use actual bounds and center offset"
)
corpseRecord.corpseState = "Stored"
restoredModel.Parent = storedFolder
local callsBefore = offsetCalls
expectRestored(corpse(corpseItem, vector.new(5, 2, 1), "Spill", nil), "corpse spill contract failed")
expectRestored(
	offsetCalls == callsBefore and restoredHandle.lastInteractor == nil and restoredHandle.Position.X == 5,
	"corpse spill changed geometry or attribution semantics"
)
corpseRecord.corpseState = "Stored"
restoredModel.Parent = storedFolder
callsBefore = offsetCalls
expectRestored(
	corpse(corpseItem, vector.new(9, 4, 2), "Feed", nil) == nil
		and corpseRecord.corpseState == "Stored"
		and restoredModel.Parent == storedFolder,
	"a corpse feed without a player left storage"
)
expectRestored(corpse(corpseItem, vector.new(9, 4, 2), "Feed", actor) == restoredHandle, "corpse feed lost its handle")
expectRestored(
	offsetCalls == callsBefore and restoredHandle.Position.X == 9 and restoredHandle.lastInteractor == actor,
	"corpse feed moved off the generator's spot or lost the feeder"
)
corpseRecord.corpseState = "Stored"
restoredModel.Parent = storedFolder
failRegistration = true
expectRestored(
	not corpse(corpseItem, vector.zero, "Drop", actor)
		and corpseRecord.corpseState == "Stored"
		and restoredModel.Parent == storedFolder,
	"failed corpse registration did not roll back storage"
)
failRegistration = false
-- Three restores succeeded (drop, spill, feed); the three refused ones must not re-pose the corpse.
expectRestored(heldPoses == 3, "corpse death pose was not re-held exactly once per successful restore")

local astronautRecord = { state = "Stored", model = restoredModel, root = restoredHandle }
local astronaut = load("AstronautRestore", {
	recordsById = { astronaut = astronautRecord },
	getStoredFolder = function()
		return storedFolder
	end,
	getAstronautFolder = function()
		return astronautFolder
	end,
	WorldItemSystem = externalWorld,
	zeroVelocities = function() end,
	finishModelCarry = function()
		return true
	end,
	setState = function(record, state)
		record.state = state
	end,
	setCollisionGroupForModel = function() end,
	ASTRONAUT_COLLISION_GROUP = "Astronaut",
	setActivity = function() end,
	registerCarryable = function()
		return true
	end,
	notifyShieldOffline = function() end,
})
local astronautItem = { kind = "Astronaut", astronautId = "astronaut" }
failGeometry = true
restoredModel.Parent = storedFolder
originalPosition = restoredHandle.Position
expectRestored(not astronaut(astronautItem, vector.zero, "Drop", actor), "unsafe astronaut drop succeeded")
expectRestored(
	restoredModel.Parent == storedFolder
		and astronautRecord.state == "Stored"
		and restoredHandle.Position == originalPosition,
	"unsafe astronaut drop mutated stored parent/state/position"
)
failGeometry = false
expectRestored(astronaut(astronautItem, vector.zero, "Drop", actor), "safe astronaut drop failed")
expectRestored(
	astronautRecord.state == "Ragdolled" and astronautRecord.lastReleasedBy == actor and restoredHandle.Position.X == 21,
	"astronaut actual bounds or dropper contract changed"
)
astronautRecord.state = "Stored"
restoredModel.Parent = storedFolder
callsBefore = offsetCalls
expectRestored(astronaut(astronautItem, vector.new(7, 2, 1), "Spill", nil), "astronaut spill failed")
expectRestored(
	offsetCalls == callsBefore and restoredHandle.Position.X == 7,
	"astronaut spill changed geometry semantics"
)
astronautRecord.state = "Stored"
restoredModel.Parent = storedFolder
expectRestored(
	astronaut(astronautItem, vector.new(7, 2, 1), "Feed", actor) == nil
		and astronautRecord.state == "Stored"
		and restoredModel.Parent == storedFolder,
	"an astronaut was fed to the generator"
)
print(`PASS {restoredChecks} real authored spawn/corpse/astronaut restore assertions`)
