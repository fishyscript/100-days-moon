--!nocheck
-- Appended to the production ConsumableSpawner source by run-consumable-resupply-tests.mjs.
-- Checks infinite-mode food resupply (docs/specs/infinite-mode.md) against doubles: no
-- respawn before resupply, a fixed wait after it, and no early refill on a level-up.

local cases = 0
local function check(condition, message)
	assert(condition, message)
	cases += 1
end

local function signal()
	local s = { callbacks = {} }
	function s:Connect(callback)
		table.insert(self.callbacks, callback)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, callback in table.clone(self.callbacks) do
			callback(...)
		end
	end
	return s
end

-- Fake clock shared by os.clock and task.delay.
local now = 0
local jobs = {}
local taskDouble = {
	delay = function(seconds, callback)
		table.insert(jobs, { due = now + seconds, callback = callback })
	end,
}
local function advance(seconds)
	local target = now + seconds
	while true do
		local nextIndex, nextDue = nil, math.huge
		for index, job in jobs do
			if job.due <= target and job.due < nextDue then
				nextIndex, nextDue = index, job.due
			end
		end
		if nextIndex == nil then
			break
		end
		local job = table.remove(jobs, nextIndex)
		now = nextDue
		job.callback()
	end
	now = target
end

local function vector(x)
	return { X = x, Y = 0, Z = 0 }
end
local function marker(name, level, x)
	local attributes = { RequiredGeneratorLevel = level, ConsumableType = "RationBar" }
	return {
		Name = name,
		Position = vector(x),
		Parent = true,
		Destroying = signal(),
		IsA = function(_self, class)
			return class == "BasePart"
		end,
		GetAttribute = function(_self, key)
			return attributes[key]
		end,
		GetFullName = function(self)
			return "ConsumableSpawns." .. self.Name
		end,
	}
end
local markers = { marker("A", 1, 0), marker("B", 1, 10), marker("High", 3, 20) }
local spawnFolder = {
	ChildAdded = signal(),
	GetChildren = function()
		return markers
	end,
}
local gameMap = {
	FindFirstChild = function(_self, name)
		return if name == "ConsumableSpawns" then spawnFolder else nil
	end,
}
local workspaceDouble = {
	FindFirstChild = function(_self, name)
		return if name == "GameMap" then gameMap else nil
	end,
}

local active = true
local level = 1
local levelChanged = signal()
local stateChanged = signal()
local spawned = {}
local function spawnedAt(x)
	local count = 0
	for _, item in spawned do
		if item.alive and item.Position.X == x then
			count += 1
		end
	end
	return count
end
local modules = {
	GameConfig = {
		CONSUMABLE_SPAWNER = { DEFAULT_ITEM_TYPE = "RationBar", RETRY_SECONDS = 5 },
		CONSUMABLES = { RationBar = {} },
		GENERATOR = { LEVELS = { {}, {}, {}, {}, {} } },
	},
	MapGenerationSystem = {
		IsLevelReady = function()
			return true
		end,
	},
	RunState = {
		IsActive = function()
			return active
		end,
		OnStateChanged = function(callback)
			return stateChanged:Connect(callback)
		end,
	},
	ShieldGenerator = {
		GetLevel = function()
			return level
		end,
		OnLevelChanged = function(callback)
			return levelChanged:Connect(callback)
		end,
	},
	WorldItemSystem = {
		SpawnConsumable = function(_itemType, position)
			local item = { Position = position, alive = true, Destroying = signal() }
			function item:SetAttribute() end
			function item:Destroy()
				if self.alive then
					self.alive = false
					self.Destroying:Fire()
				end
			end
			table.insert(spawned, item)
			return item
		end,
	},
}
local function token(name)
	return setmetatable({ Name = name }, {
		__index = function(_self, key)
			return token(key)
		end,
	})
end
local chunk = assert(loadstring(source, "ConsumableSpawner"))
setfenv(
	chunk,
	setmetatable({
		game = {
			GetService = function(_self, name)
				return if name == "Workspace" then workspaceDouble else token(name)
			end,
		},
		script = token("script"),
		require = function(ref)
			return assert(modules[ref.Name], "Unexpected require " .. tostring(ref.Name))
		end,
		task = taskDouble,
		os = {
			clock = function()
				return now
			end,
		},
		warn = function() end,
	}, { __index = getfenv() })
)
local Spawner = chunk()
local SECONDS = 240

Spawner.Init()
Spawner.Start()
check(spawnedAt(0) == 1 and spawnedAt(10) == 1, "Level-1 markers spawn at start")
check(spawnedAt(20) == 0, "A level-3 marker waits for its level")

-- Before resupply (normal runs, and infinite runs before day 100), food never returns.
local function itemAt(x)
	for _, item in spawned do
		if item.alive and item.Position.X == x then
			return item
		end
	end
	return nil
end
itemAt(0):Destroy()
advance(SECONDS * 3)
check(spawnedAt(0) == 0, "Without resupply an eaten item never returns")
levelChanged:Fire(2)
check(spawnedAt(0) == 0, "A level-up doesn't refill a used marker without resupply")

-- Resupply on: the marker emptied before it refills after the full wait.
Spawner.EnableResupply(SECONDS)
Spawner.EnableResupply(SECONDS)
advance(SECONDS - 1)
check(spawnedAt(0) == 0, "Not before the wait")
advance(1)
check(spawnedAt(0) == 1, "The marker emptied before day 100 refills after the wait")
check(spawnedAt(10) == 1, "An occupied marker is untouched")

-- After resupply, an eaten item returns after the wait, and a level-up can't hurry it.
itemAt(10):Destroy()
advance(SECONDS / 2)
level = 2
levelChanged:Fire(2)
check(spawnedAt(10) == 0, "A level-up during the wait doesn't refill early")
advance(SECONDS / 2)
check(spawnedAt(10) == 1, "The eaten item returns after the wait")
advance(SECONDS * 2)
check(spawnedAt(10) == 1 and spawnedAt(0) == 1, "Calling EnableResupply twice never doubles a refill")

-- A marker above the generator level stays empty until its level, then fills.
level = 3
levelChanged:Fire(3)
check(spawnedAt(20) == 1, "The level-3 marker fills on its level")
itemAt(20):Destroy()
level = 3
active = false
advance(SECONDS)
check(spawnedAt(20) == 0, "Nothing refills while the run isn't active")

print("ConsumableSpawner resupply PASS", cases)
