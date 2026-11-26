--!strict
local host = getfenv()
local checks = 0
local function expect(ok, message)
	assert(ok, message)
	checks += 1
end
local function signal()
	local callbacks = {}
	local object = {}
	function object:Connect(cb)
		table.insert(callbacks, cb)
		return { Disconnect = function() end }
	end
	function object:Fire(...)
		for _, cb in callbacks do
			cb(...)
		end
	end
	return object
end
local vectorMeta = {}
local function vector(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, vectorMeta)
end
function vectorMeta.__add(a, b)
	return vector(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
function vectorMeta.__sub(a, b)
	return vector(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
function vectorMeta.__mul(a, b)
	if type(a) == "number" then
		a, b = b, a
	end
	return vector(a.X * b, a.Y * b, a.Z * b)
end
function vectorMeta.__unm(a)
	return vector(-a.X, -a.Y, -a.Z)
end
function vectorMeta.__index(a, k)
	if k == "Magnitude" then
		return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
	end
end
local Vector3 = { new = vector, yAxis = vector(0, 1, 0) }
local Vector2 = {
	new = function(x, y)
		return { Magnitude = math.sqrt(x * x + y * y) }
	end,
}
local function loadSource(source, env)
	local fn = assert(loadstring(source))
	setfenv(fn, setmetatable(env, { __index = host }))
	return fn()
end
local config = loadSource(sources.Config, { Vector3 = Vector3, Color3 = {
	fromRGB = function()
		return {}
	end,
} })
local rules = loadSource(sources.Rules, {})
local GameConfig = {
	RUN_OPENING = config,
	RAIDS = { GAME_MAP_NAME = "GameMap", WARNING_SECONDS = 10, DROP_LEAD_SECONDS = 0.25, ABORTED_MESSAGE_SECONDS = 2 },
	GENERATOR = { FIRST_ACTIVE_LEVEL = 1, ONBOARDING_FUEL_REQUIREMENT = 20 },
	ENEMIES = { SwordAlien = { corpseFuelValue = 20 } },
	STUDIO_TEST = { ATTRIBUTE_NAME = "StudioFastMode" },
	MAP_GENERATION = { TERRAIN = { BOTTOM_Y = -100, TOP_Y = 100 } },
	LOADOUT = { STORAGE_SLOT = 2 },
	BRACELET_ONBOARDING = {
		GRANT_ON_ARRIVAL = true,
		ITEM_TYPE = "LunarBraceletT1",
		ACQUIRED_ATTRIBUTE_NAME = "OpeningBraceletAcquired",
	},
}
local function scenario(options)
	options = options or {}
	local now = 0
	local jobs = {}
	local task = {}
	local function enqueue(co, at, args)
		table.insert(jobs, { co = co, at = at, args = args or {} })
	end
	function task.spawn(fn, ...)
		enqueue(coroutine.create(fn), now, { ... })
	end
	function task.delay(seconds, fn, ...)
		enqueue(coroutine.create(fn), now + seconds, { ... })
	end
	function task.wait(seconds)
		return coroutine.yield(seconds)
	end
	local function advance(target)
		local steps = 0
		while true do
			table.sort(jobs, function(a, b)
				return a.at < b.at
			end)
			local job = jobs[1]
			if not job or job.at > target then
				break
			end
			table.remove(jobs, 1)
			now = job.at
			local ok, delay = coroutine.resume(job.co, table.unpack(job.args))
			assert(ok, delay)
			if coroutine.status(job.co) ~= "dead" then
				enqueue(job.co, now + delay)
			end
			steps += 1
			assert(steps < 100000, "scheduler did not yield")
		end
		now = target
	end
	local attrs = {}
	local items = {}
	local marker = {
		Position = vector(0, 0, 0),
		IsA = function(_, kind)
			return kind == "BasePart"
		end,
	}
	local gameMap = {
		FindFirstChild = function(_, name)
			if name == "GeneratorMarker" then
				return marker
			end
		end,
	}
	local workspace = {}
	function workspace:SetAttribute(k, v)
		attrs[k] = v
	end
	function workspace:GetAttribute(k)
		return attrs[k]
	end
	function workspace:GetServerTimeNow()
		return now
	end
	function workspace:FindFirstChild(k)
		if k == "GameMap" then
			return gameMap
		end
	end
	function workspace:GetPartBoundsInBox(position, size)
		return if position.X == 21 or (options.blockBody and size.Y >= 7) then { true } else {}
	end
	function workspace:Raycast(origin)
		if options.noGround then
			return nil
		end
		return { Position = vector(origin.X, 0, origin.Z), Normal = vector(0, 1, 0), Material = "Rock" }
	end
	local players = { PlayerRemoving = signal() }
	local roster = {}
	local function addPlayer(id)
		local pa = {}
		local player = { UserId = id, Parent = players, original = true, alive = true, classReady = true }
		local root = {
			Position = vector(100, 4, 100),
			AssemblyLinearVelocity = vector(0, 0, 0),
			AssemblyAngularVelocity = vector(0, 0, 0),
			IsA = function(_, kind)
				return kind == "BasePart"
			end,
		}
		local character = { Parent = workspace, moves = 0 }
		function character:FindFirstChild(name)
			return if name == "HumanoidRootPart" then root else nil
		end
		function character:FindFirstChildOfClass(name)
			return if name == "Humanoid" then { Health = 100 } else nil
		end
		function character:PivotTo(position)
			root.Position = position
			self.moves += 1
		end
		player.Character = character
		function player:GetAttribute(k)
			return pa[k]
		end
		function player:SetAttribute(k, v)
			pa[k] = v
		end
		table.insert(roster, player)
		return player
	end
	function players:GetPlayers()
		return roster
	end
	function players:GetPlayerByUserId(id)
		for _, p in roster do
			if p.UserId == id then
				return p
			end
		end
	end
	local active = false
	local cinematic = false
	local stateSignal = signal()
	local run = {
		IsActive = function()
			return active
		end,
		IsCinematicActive = function()
			return cinematic
		end,
		SetCinematicActive = function(value)
			cinematic = value
			return true
		end,
		IsOriginalParticipant = function(p)
			return p.original
		end,
		IsParticipant = function(p)
			return p.original
		end,
		IsPlayerAliveInRun = function(p)
			return p.original and p.alive
		end,
		OnStateChanged = function(cb)
			stateSignal:Connect(cb)
		end,
		GetParticipantUserIds = function()
			local r = {}
			for _, p in roster do
				table.insert(r, p.UserId)
			end
			return r
		end,
	}
	local grants = 0
	local loadout = {
		-- The starter bracelet granted after the intro (RunOpeningSystem.grantStarterBracelet).
		GrantStarterStorage = function(p, itemType)
			assert(itemType == "LunarBraceletT1", "the starter bracelet is T1")
			p:SetAttribute("OpeningBraceletAcquired", true)
			return true
		end,
		CanAcquireStarterPickaxe = function(p)
			return not p:GetAttribute("OpeningPickaxeClaimed")
		end,
		TryAcquireStarterPickaxe = function(p)
			if p:GetAttribute("OpeningPickaxeClaimed") then
				return false
			end
			p:SetAttribute("OpeningPickaxeClaimed", true)
			grants += 1
			return true
		end,
	}
	local function makeItem(kind, position)
		local ia = { ItemType = kind, State = "World" }
		local item = setmetatable({ Parent = items, Position = position, Size = vector(1, 1, 1) }, {
			__index = function(self, key)
				if key == "CFrame" then
					return {
						X = self.Position.X,
						RightVector = vector(1, 0, 0),
						UpVector = vector(0, 1, 0),
						LookVector = vector(0, 0, -1),
					}
				end
				return nil
			end,
		})
		function item:GetAttribute(k)
			return ia[k]
		end
		function item:SetAttribute(k, v)
			ia[k] = v
		end
		table.insert(items, item)
		return item
	end
	local world = {
		ReleaseParticipantDragsForCinematic = function() end,
		IsWorldItemLocked = function(item)
			return item:GetAttribute("Locked") == true
		end,
		GetWorldItemsContainer = function()
			return items
		end,
		GetItemRoot = function(item)
			return if item.Parent then item else nil
		end,
		DestroyItem = function(item)
			item.Parent = nil
		end,
		SpawnRequiredOpeningItem = function(kind, pos)
			return makeItem(kind, pos)
		end,
	}
	local level = 0
	local levelSignal = signal()
	local fuelSignal = signal()
	local corpseSignal = signal()
	local raidSignal = signal()
	local shield = {
		GetLevel = function()
			return level
		end,
		OnLevelChanged = function(cb)
			levelSignal:Connect(cb)
		end,
		OnFuelAccepted = function(cb)
			fuelSignal:Connect(cb)
		end,
	}
	local corpseSpawns = 0
	local enemy = {
		OnOpeningCorpseRegistered = function(cb)
			corpseSignal:Connect(cb)
		end,
		SpawnOpeningFuelCorpse = function(pos, id, kind)
			corpseSpawns += 1
			local item = makeItem(kind or "SwordAlien", pos)
			item:SetAttribute("OpeningFuelIdentity", id)
			item:SetAttribute("OpeningRequiredFuel", true)
			corpseSignal:Fire(item, kind or "SwordAlien", 20)
			return item
		end,
	}
	local raidStarts = 0
	local raid = {
		OnRaidFinished = function(cb)
			raidSignal:Connect(cb)
		end,
		ConsumeOpeningFirstContactSchedule = function() end,
		StartOpeningFirstContact = function()
			raidStarts += 1
			return true
		end,
	}
	local rewardCount = 0
	local dayCount = 0
	local analytics = setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
	local dependencies = {
		GameConfig = GameConfig,
		-- Box checks skip the flat ground folder (GroundQuery); the fixture has none.
		GroundQuery = {
			AppendGroundExclusion = function(list)
				return list
			end,
		},
		ExpeditionClassState = {
			IsReady = function(player)
				return player.classReady
			end,
		},
		RunOpeningRules = rules,
		CampConstructionRules = loadSource(sources.Construction, {
			game = {
				GetService = function()
					return { Shared = { Config = { GameConfig = "GameConfig" } } }
				end,
			},
			require = function()
				return GameConfig
			end,
		}),
		-- The starter bracelet grant checks slot 2 for a storage tier.
		UpgradeCatalog = {
			IsStorageItem = function(itemType)
				return string.sub(itemType, 1, 13) == "LunarBracelet"
			end,
		},
		WorldGeometry = {
			GetRevealRadius = function()
				return 128
			end,
			-- The opening's camp wall (level-one physical shield).
			GetPhysicalShieldRadius = function()
				return 48
			end,
		},
		DayCycle = {
			CompleteOpening = function()
				dayCount += 1
			end,
		},
		EnemySystem = enemy,
		LoadoutSystem = loadout,
		OnboardingAnalyticsSystem = analytics,
		RaidDirector = raid,
		-- The intro is off here, so these scenarios keep the plain one-second Blackout.
		RunIntroSystem = {
			Prepare = function()
				return false
			end,
		},
		RunState = run,
		ShieldGenerator = shield,
		TutorialProgressSystem = {
			CompleteFirstContactForUserId = function()
				rewardCount += 1
			end,
		},
		WorldItemSystem = world,
	}
	local modules = setmetatable({}, {
		__index = function(_, k)
			return k
		end,
	})
	local rs = { Shared = { Config = modules, Modules = modules } }
	local game = {
		JobId = "fixture",
		GetService = function(_, name)
			return ({
				Players = players,
				ReplicatedStorage = rs,
				RunService = {
					IsStudio = function()
						return false
					end,
				},
				Workspace = workspace,
			})[name]
		end,
	}
	local opening = loadSource(sources.Opening, {
		game = game,
		script = { Parent = setmetatable({ Parent = { Modules = modules } }, getmetatable(modules)) },
		require = function(k)
			return assert(dependencies[k], k)
		end,
		task = task,
		Vector3 = Vector3,
		Vector2 = Vector2,
		OverlapParams = {
			new = function()
				return {}
			end,
		},
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		CFrame = {
			new = function(pos)
				return pos
			end,
		},
		Enum = { RaycastFilterType = { Exclude = "Exclude" }, Material = { Water = "Water" } },
		Instance = {
			new = function()
				local s = signal()
				return {
					Event = s,
					Fire = function(_, ...)
						s:Fire(...)
					end,
				}
			end,
		},
	})
	opening.Init()
	local p = addPlayer(1)
	local function start()
		active = true
		stateSignal:Fire("Active")
	end
	local function aliveItems(attr)
		local result = {}
		for _, item in items do
			if item.Parent and (not attr or item:GetAttribute(attr) == true) then
				table.insert(result, item)
			end
		end
		return result
	end
	return {
		opening = opening,
		attrs = attrs,
		p = p,
		advance = advance,
		start = start,
		cinematic = function()
			return cinematic
		end,
		stop = function()
			active = false
			stateSignal:Fire("Lost")
		end,
		aliveItems = aliveItems,
		grant = function(player)
			if loadout.TryAcquireStarterPickaxe(player or p) then
				for _, item in items do
					if item.Parent and item:GetAttribute("OpeningStarterPickaxe") then
						item.Parent = nil
						break
					end
				end
			end
		end,
		now = function()
			return now
		end,
		raidFinish = function(result)
			raidSignal:Fire("FirstContact", 1, result)
		end,
		rewards = function()
			return rewardCount
		end,
		raidStarts = function()
			return raidStarts
		end,
		corpseSpawns = function()
			return corpseSpawns
		end,
		addPlayer = addPlayer,
		dayCount = function()
			return dayCount
		end,
		power = function()
			level = 1
			levelSignal:Fire(1)
		end,
		consume = function(item)
			item:SetAttribute("OpeningFuelConsumed", true)
			item.Parent = nil
			fuelSignal:Fire(p, "SwordAlien", 20, item)
		end,
		grants = function()
			return grants
		end,
	}
end
local s = scenario()
s.start()
s.advance(0.99)
expect(s.opening.GetPhase() == "Blackout", "blackout skipped 1 second")
expect(#s.aliveItems() == 0, "opening seeded unsolicited fuel or tools during blackout")
s.advance(1.01)
expect(s.opening.GetPhase() == "CollectPickaxes", "collection did not follow blackout")
expect(#s.aliveItems("OpeningStarterPickaxe") == 1, "original player did not get one neutral world pickaxe")
s.aliveItems()[1].Parent = nil
s.advance(1.51)
expect(#s.aliveItems("OpeningStarterPickaxe") == 1, "lost pickaxe did not restore")
s.grant()
s.advance(2.01)
expect(s.opening.GetPhase() == "FirstContact" and s.raidStarts() == 1, "all claims did not trigger first contact early")
expect(#s.aliveItems("OpeningStarterPickaxe") == 0, "fallback left duplicate world tools")
expect(s.opening.TryBeginRecovery(s.p), "protected reset did not get replacement")
expect(s.p:GetAttribute("OpeningRecoveryUsed") == false, "protected reset spent one recovery")
s.opening.ResolveRecovery(s.p, true)
s.raidFinish("Cleared")
s.advance(3.6)
local buildStartedAt = s.attrs[config.CONSTRUCTION.GENERATOR_STARTED_AT_ATTRIBUTE]
expect(type(buildStartedAt) == "number" and buildStartedAt > 0, "raid clear did not schedule generator construction")
expect(s.opening.GetPhase() == "FirstContact", "construction lost protected combat phase")
expect(s.cinematic(), "construction did not use authoritative movement/action lock")
local cameraStartedAt = s.attrs[config.CONSTRUCTION.CAMERA.STARTED_AT_ATTRIBUTE]
local cameraEndsAt = s.attrs[config.CONSTRUCTION.CAMERA.ENDS_AT_ATTRIBUTE]
expect(
	buildStartedAt == cameraStartedAt + config.CONSTRUCTION.CAMERA.APPROACH_SECONDS,
	"generator starts before camera approach finishes"
)
expect(
	s.p:GetAttribute("OpeningOxygenSeeded") ~= true,
	"construction started the refueling clock before the intake existed"
)
s.advance(buildStartedAt + config.CONSTRUCTION.DURATION_SECONDS - 0.05)
expect(
	s.opening.GetPhase() == "FirstContact" and s.p:GetAttribute("Oxygen") ~= 20,
	"2.4-second construction consumed refueling time"
)
s.advance(buildStartedAt + config.CONSTRUCTION.DURATION_SECONDS + 0.05)
expect(s.opening.GetPhase() == "FirstContact" and s.cinematic(), "camera return lost protection/control lock")
expect(s.p:GetAttribute("OpeningOxygenSeeded") ~= true, "oxygen started before camera returned")
s.advance(cameraEndsAt + 0.05)
expect(s.opening.GetPhase() == "RestoreGenerator", "raid clear skipped refueling")
expect(not s.cinematic(), "camera return did not restore actions")
expect(s.p:GetAttribute("Oxygen") == 20, "refueling did not seed 20 oxygen")
expect(s.rewards() == 1, "genuine clear lost lifetime reward")
expect(s.attrs.OpeningVitalsRevealEndsAt > s.now(), "refueling reveal grace missing")
expect(
	s.attrs.OpeningVitalsRevealEndsAt >= cameraEndsAt + config.REFUELING.VITALS_REVEAL_SECONDS,
	"status grace began before construction camera returned"
)
expect(#s.aliveItems("OpeningRequiredFuel") == 1, "missing corpses did not provide one 20-raw startup corpse")
local corpse = s.aliveItems("OpeningRequiredFuel")[1]
local id = corpse:GetAttribute("OpeningFuelIdentity")
corpse.Parent = nil
s.advance(s.now() + 0.5)
local recovered = false
for _, item in s.aliveItems("OpeningRequiredFuel") do
	if item:GetAttribute("OpeningFuelIdentity") == id then
		recovered = true
	end
end
expect(recovered and #s.aliveItems("OpeningRequiredFuel") == 1, "lost corpse did not preserve fuel identity")
local carried = s.aliveItems("OpeningRequiredFuel")[1]
carried:SetAttribute("State", "Dragged")
carried.Position = vector(500, 0, 0)
local before = s.corpseSpawns()
s.advance(s.now() + 0.5)
expect(s.corpseSpawns() == before and carried.Parent ~= nil, "carried corpse was replaced")
carried:SetAttribute("State", "World")
s.consume(carried)
s.advance(s.now() + 0.5)
expect(#s.aliveItems("OpeningRequiredFuel") == 0, "consumed startup corpse duplicated")
local late = s.addPlayer(2)
s.advance(s.now() + 0.5)
expect(
	late:GetAttribute("OpeningPickaxeClaimed") ~= true
		and late:GetAttribute("Oxygen") == 20
		and #s.aliveItems("OpeningStarterPickaxe") == 1,
	"late original did not receive world entitlement and oxygen"
)
s.grant(late)
late:SetAttribute("Oxygen", 7)
s.advance(s.now() + 0.5)
expect(late:GetAttribute("Oxygen") == 7, "late original oxygen reseeded repeatedly")
expect(s.opening.TryBeginRecovery(s.p), "refueling death did not grant recovery")
s.power()
expect(s.opening.GetPhase() == "NormalRun" and s.dayCount() == 1, "power did not start normal day once")
expect(s.opening.IsRecoveringUserId(s.p.UserId), "power cancelled pending recovery")
s.opening.ResolveRecovery(s.p, true)
expect(
	s.p:GetAttribute("Oxygen") == 20 and s.p:GetAttribute("OpeningRecoveryUsed") == true,
	"accepted recovery did not survive power transition"
)
expect(not s.opening.TryBeginRecovery(s.p), "normal run granted another recovery")
expect(#s.aliveItems("OpeningRequiredFuel") == 0, "startup failed to release corpse restrictions")
s.power()
expect(s.dayCount() == 1, "duplicate power repeated day one")
local abort = scenario()
abort.addPlayer(2)
abort.start()
abort.advance(1.1)
abort.grant()
-- The 30 s window runs from the first claim (QA hotfix 4), set on the next opening tick.
-- (advance takes the scenario time, not a step.)
abort.advance(31.1)
expect(abort.opening.GetPhase() == "CollectPickaxes", "the window must run from the first claim, not the phase start")
abort.advance(32.2)
expect(
	abort.grants() == 1
		and abort.opening.GetPhase() == "FirstContact"
		and #abort.aliveItems("OpeningStarterPickaxe") == 1,
	"deadline must leave an unclaimed physical pickaxe available"
)
abort.raidFinish("Aborted")
abort.advance(35.3)
expect(abort.raidStarts() == 2, "first abort did not retry")
abort.raidFinish("Aborted")
abort.advance(37.1)
expect(
	abort.opening.GetPhase() == "FirstContact" and abort.p:GetAttribute("OpeningOxygenSeeded") ~= true,
	"abort fallback skipped protected generator construction"
)
abort.advance(abort.attrs[config.CONSTRUCTION.CAMERA.ENDS_AT_ATTRIBUTE] + 0.05)
expect(
	abort.opening.GetPhase() == "RestoreGenerator" and abort.rewards() == 0,
	"second abort deadlocked or granted clear reward"
)
expect(#abort.aliveItems("OpeningRequiredFuel") == 1, "abort did not provide guaranteed single-corpse startup fuel")
local interrupted = scenario()
interrupted.start()
interrupted.advance(1.01)
interrupted.grant()
interrupted.advance(1.6)
interrupted.raidFinish("Cleared")
interrupted.advance(3.2)
expect(interrupted.cinematic(), "interruption fixture never entered construction cinematic")
interrupted.stop()
expect(not interrupted.cinematic(), "run termination left cinematic movement locked")
interrupted.advance(10)
expect(
	interrupted.p:GetAttribute("OpeningOxygenSeeded") ~= true,
	"stale camera completion seeded oxygen after run ended"
)
print("RunOpeningSystem actual-source runtime fixture PASS", checks)

local straggler = s.addPlayer(3)
s.advance(s.now() + 0.5)
local distantPickaxe = s.aliveItems("OpeningStarterPickaxe")[1]
distantPickaxe.Position = vector(80, 2, 0)
s.advance(s.now() + 0.5)
expect(distantPickaxe.Parent ~= nil, "reachable item outside the old shield radius was teleported")
distantPickaxe:SetAttribute("Locked", true)
distantPickaxe.Position = vector(500, 2, 0)
s.advance(s.now() + 0.5)
expect(distantPickaxe.Parent ~= nil, "locked item was duplicated/replaced")
distantPickaxe:SetAttribute("Locked", false)
distantPickaxe.Position = vector(12, -4, 0)
s.advance(s.now() + 0.5)
expect(distantPickaxe.Parent == nil and #s.aliveItems("OpeningStarterPickaxe") == 1, "buried pickaxe did not recover")
local wedged = s.aliveItems("OpeningStarterPickaxe")[1]
wedged.Position = vector(21, 2, 0)
s.advance(s.now() + 0.5)
expect(
	wedged.Parent == nil and #s.aliveItems("OpeningStarterPickaxe") == 1,
	"inaccessible collider overlap did not recover"
)
local rejoined = s.addPlayer(2)
rejoined:SetAttribute("Oxygen", 6)
s.advance(s.now() + 0.5)
expect(
	rejoined:GetAttribute("OpeningOxygenSeeded") == true and rejoined:GetAttribute("Oxygen") == 6,
	"rejoined player was reseeded or remained unseeded forever"
)
print("Actual-source ground recovery/rejoin checks PASS", 5)

local crew = scenario()
local members = { crew.p }
for id = 2, 6 do
	table.insert(members, crew.addPlayer(id))
end
crew.start()
local initialPositions = {}
for _, player in members do
	local pos = player.Character:FindFirstChild("HumanoidRootPart").Position
	expect(
		player.Character.moves == 1 and Vector2.new(pos.X, pos.Z).Magnitude <= 20 and pos.Y >= 3,
		"initial crew did not spawn safely beside generator before collection"
	)
	for _, prior in initialPositions do
		expect((prior - pos).Magnitude >= 6, "initial crew spawn positions overlap")
	end
	table.insert(initialPositions, pos)
end
crew.advance(1.1)
expect(crew.opening.GetPhase() == "CollectPickaxes", "initial placement prevented collection")
local initialMoves = crew.p.Character.moves
crew.advance(2.1)
expect(crew.p.Character.moves == initialMoves, "initial placement kept teleporting player")
local lateSpawn = scenario()
lateSpawn.start()
lateSpawn.advance(1.1)
local arrival = lateSpawn.addPlayer(2)
arrival.classReady = false
lateSpawn.advance(1.6)
expect(arrival.Character.moves == 0, "late player moved before character load completed")
arrival.classReady = true
lateSpawn.advance(2.1)
expect(
	arrival.Character.moves == 1 and arrival.Character:FindFirstChild("HumanoidRootPart").Position.Magnitude <= 20,
	"late original missed initial generator spawn"
)
local returning = lateSpawn.addPlayer(3)
returning:SetAttribute("RejoiningRun", true)
lateSpawn.advance(2.6)
expect(returning.Character.moves == 0, "snapshot restoration was teleported by initial spawn")
local outsider = lateSpawn.addPlayer(4)
outsider.original = false
lateSpawn.advance(3.1)
expect(outsider.Character.moves == 0, "unrelated player received original crew spawn")
print("Initial generator spawn actual-source checks PASS", 27)

local bodyOptions = { blockBody = true }
local blockedBody = scenario(bodyOptions)
blockedBody.start()
expect(blockedBody.p.Character.moves == 0, "blocked avatar volume was accepted as initial spawn")
bodyOptions.blockBody = false
blockedBody.advance(1.1)
expect(blockedBody.p.Character.moves == 1, "safe body spawn did not retry after obstruction cleared")
local groundOptions = { noGround = true }
local noGround = scenario(groundOptions)
noGround.start()
expect(noGround.p.Character.moves == 0, "missing terrain was accepted as initial spawn")
groundOptions.noGround = false
noGround.advance(1.1)
expect(noGround.p.Character.moves == 1, "terrain-safe initial spawn did not retry")
print("Initial generator spawn terrain/obstacle checks PASS", 4)

local waiting = scenario()
waiting.addPlayer(2)
waiting.start()
waiting.advance(100)
expect(waiting.opening.GetPhase() == "CollectPickaxes", "collection deadline started a raid before any pickup")
expect(waiting.raidStarts() == 0, "idle crew received a raid warning or attack")
expect(#waiting.aliveItems("OpeningStarterPickaxe") == 2, "waiting crew lost its claimable pickaxes")
local unrelated = waiting.addPlayer(3)
unrelated.original = false
unrelated:SetAttribute("OpeningPickaxeClaimed", true)
waiting.advance(101)
expect(waiting.raidStarts() == 0, "non-participant claim started the crew's raid")
waiting.grant()
-- The first pickup starts the teammates' 30 s window, however long the crew waited (QA hotfix 4).
waiting.advance(101.6)
expect(
	waiting.opening.GetPhase() == "CollectPickaxes" and waiting.raidStarts() == 0,
	"first pickup must leave teammates the full collection window"
)
expect(#waiting.aliveItems("OpeningStarterPickaxe") == 1, "first pickup removed another player's pickaxe")
waiting.advance(130.9)
expect(waiting.raidStarts() == 0, "the window ended early")
waiting.advance(132.2)
expect(
	waiting.opening.GetPhase() == "FirstContact" and waiting.raidStarts() == 1,
	"the raid didn't start when the window ran out"
)
waiting.advance(140)
expect(waiting.raidStarts() == 1, "first pickup scheduled the raid more than once")
print("First pickup actual-source gate checks PASS", 9)
