--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.StudioDebugCommandRules)

local Tests = {}
export type TestReport = { casesTested: number }

function Tests.Run(): TestReport
	local cases = 0
	local function expect(condition: boolean, label: string): ()
		cases += 1
		assert(condition, `[StudioDebugCommandRulesTests] {label}`)
	end
	local context = {
		currentDay = 1,
		totalDays = GameConfig.RUN.TOTAL_DAYS_TO_WIN,
		scheduleLength = #GameConfig.RAIDS.SCHEDULE,
		deliveredCount = 0,
		maxCoalPieces = 3,
		maxFuelUnits = 5000,
		maxRepairSeconds = 600,
		maxFuelPercent = GameConfig.GENERATOR.MAX_FUEL_PERCENT,
	}
	local limit = GameConfig.STUDIO_TEST.DEBUG_HOOK.MAX_COMMAND_LENGTH
	for _, raw in
		{
			"SkipOpening",
			"SkipOpening:RestoreGenerator",
			"EndDay",
			"JumpToDay:20",
			"StartRaid",
			"StartRaid:2",
			"StartRaid:8",
			"DeliverCoal",
			"DeliverCoal:1",
			"DeliverCoal:3",
			"AddFuel:1",
			"AddFuel:300",
			"AddFuel:5000",
			"SetFuel:0",
			"SetFuel:5",
			"SetFuel:100",
			"UseHeldTool",
			"OpenCache",
			"DrainShield",
			"DeliverFuel",
			"SkipIntro",
			"IndexStatus",
			"OpenFabricator",
			"MeteorShower",
			"StartBeacon",
			"CompleteBeacon",
			"OccupyNearestRock",
			"TriggerBurrower",
			"BurrowerStatus",
			"NestStatus",
			"DestroyNestCore",
			"HitNestCore",
			"WakeNest",
			"LavaTubeStatus",
			"GoToSite:AlienNest",
			"GoToSite:LavaTube",
		}
	do
		local command, reason = Rules.Parse(raw, limit)
		expect(command ~= nil and reason == nil, `parse {raw}`)
		expect(command ~= nil and Rules.Validate(command, context) == nil, `validate {raw}`)
	end
	local command = Rules.Parse("JumpToDay:20", limit)
	expect(command ~= nil and command.verb == "JumpToDay" and command.argument == 20, "typed numeric argument")
	local invalidInputs: { any } = {
		true,
		false,
		{},
		20,
		0 / 0,
		math.huge,
		-math.huge,
		"",
		"skipopening",
		"Unknown",
		" EndDay",
		"EndDay ",
		"\tEndDay",
		"EndDay\n",
		"End Day",
		"EndDay:",
		"EndDay:2",
		"SkipIntro:2",
		"IndexStatus:1",
		"SkipOpening:NormalRun",
		"SkipOpening:",
		"SkipOpening:RestoreGenerator:extra",
		"StartRaid:",
		"StartRaid:2:3",
		"JumpToDay",
		"JumpToDay:",
		"JumpToDay:20:1",
		"JumpToDay:nan",
		"JumpToDay:inf",
		"JumpToDay:1.5",
		"JumpToDay:-2",
		"JumpToDay:+2",
		"JumpToDay:2e1",
		"JumpToDay:0x14",
		"JumpToDay: 20",
		"JumpToDay:20 ",
		"JumpToDay:2\n",
		"StartRaid:2.0",
		"StartRaid:-2",
		"DeliverCoal:",
		"DeliverCoal:-1",
		"DeliverCoal:1.5",
		"DeliverCoal:2:3",
		"DeliverCoal:nan",
		"AddFuel",
		"AddFuel:",
		"AddFuel:-1",
		"AddFuel:1.5",
		"AddFuel:1:2",
		"SetFuel",
		"SetFuel:",
		"SetFuel:-1",
		"SetFuel:2.5",
		"UseHeldTool:1",
		"OpenCache:",
		"OpenCache:1",
		"DrainShield:",
		"DrainShield:1",
		"DrainShield:extra",
		"OpenFabricator:",
		"OpenFabricator:1",
		"MeteorShower:",
		"MeteorShower:1",
		"MeteorShower:Now",
		"StartBeacon:",
		"StartBeacon:1",
		"CompleteBeacon:Now",
		"NestStatus:1",
		"DestroyNestCore:",
		"HitNestCore:1",
		"WakeNest:Now",
		"LavaTubeStatus:1",
		"LavaTubeStatus:",
		"lavatubestatus",
		"GoToSite",
		"GoToSite:",
		"GoToSite:Alien Nest",
		"GoToSite:Alien_Nest",
		"GoToSite:1Nest",
		"GoToSite:AlienNest:2",
		"startbeacon",
		"Start Beacon",
		"meteorshower",
		"Meteor Shower",
		string.rep("x", limit + 1),
	}
	for _, raw in invalidInputs do
		local parsed, reason = Rules.Parse(raw, limit)
		expect(parsed == nil and reason ~= nil, `reject {tostring(raw)}`)
	end
	local nilCommand, nilReason = Rules.Parse(nil, limit)
	expect(nilCommand == nil and nilReason ~= nil, "nil")
	expect(Rules.Parse("EndDay", #"EndDay") ~= nil, "length limit inclusive")
	expect(Rules.Parse("EndDay", #"EndDay" - 1) == nil, "length limit enforced")
	for _, raw in
		{
			"JumpToDay:0",
			"JumpToDay:1",
			"JumpToDay:100",
			"JumpToDay:999",
			"StartRaid:0",
			"StartRaid:1",
			`StartRaid:{#GameConfig.RAIDS.SCHEDULE + 1}`,
			"DeliverCoal:0",
			"DeliverCoal:4",
			"AddFuel:0",
			"AddFuel:5001",
			"SetFuel:101",
		}
	do
		local parsed = Rules.Parse(raw, limit)
		expect(parsed ~= nil and Rules.Validate(parsed, context) ~= nil, `range {raw}`)
	end
	local invalidArguments: { any } = { 0 / 0, math.huge, -math.huge, 1.5, -2, "20", true }
	for _, verb in { "JumpToDay", "StartRaid", "DeliverCoal", "AddFuel", "SetFuel" } do
		for _, argument in invalidArguments do
			expect(
				Rules.Validate({ verb = verb, argument = argument } :: any, context) ~= nil,
				`numeric validation {verb}`
			)
		end
	end
	context.currentDay = 18
	context.deliveredCount = 2
	expect(Rules.Validate({ verb = "JumpToDay", argument = 20 }, context) == "RescueOvershoot", "rescue overshoot")
	expect(Rules.Validate({ verb = "JumpToDay", argument = 21 }, context) == nil, "rescue-adjusted exact next boundary")
	context.currentDay = 96
	expect(Rules.Validate({ verb = "JumpToDay", argument = 99 }, context) == nil, "rescue target below win")
	expect(Rules.Validate({ verb = "JumpToDay", argument = 100 }, context) ~= nil, "cannot jump to win")
	expect(Rules.Validate({ verb = "Other", argument = nil } :: any, context) ~= nil, "unknown parsed verb")
	expect(Rules.Validate({ verb = "EndDay", argument = 2 } :: any, context) ~= nil, "forged argument")
	expect(Rules.Validate({ verb = "DrainShield", argument = 2 }, context) == "BadArgument", "drain takes no argument")
	expect(
		Rules.Validate({ verb = "MeteorShower", argument = 1 }, context) == "BadArgument",
		"a forged meteor shower argument is refused"
	)
	for _, verb in { "StartBeacon", "CompleteBeacon" } do
		expect(Rules.Validate({ verb = verb, argument = 1 }, context) == "BadArgument", `a forged {verb} argument`)
		local parsed = Rules.Parse(verb, limit)
		expect(parsed ~= nil and parsed.verb == verb and parsed.argument == nil, `{verb} parses bare`)
	end
	local shower = Rules.Parse("MeteorShower", limit)
	expect(shower ~= nil and shower.verb == "MeteorShower" and shower.argument == nil, "meteor shower parses bare")
	local repair = Rules.Parse("RepairGenerator:30", 64)
	expect(repair ~= nil and repair.verb == "RepairGenerator" and repair.argument == 30, "repair parses its seconds")
	expect(Rules.Parse("RepairGenerator", 64) == nil, "repair needs its seconds")
	expect(Rules.Validate({ verb = "RepairGenerator", argument = 30 }, context) == nil, "repair in range")
	expect(
		Rules.Validate({ verb = "RepairGenerator", argument = 0 }, context) == "RepairOutOfRange",
		"repair at least a second"
	)
	expect(Rules.Validate({ verb = "RepairGenerator", argument = 601 }, context) == "RepairOutOfRange", "repair capped")
	expect(Rules.Validate({ verb = "DeliverFuel", argument = 2 }, context) == "BadArgument", "fuel takes no argument")
	expect(Rules.Parse("DeliverFuel:2", limit) == nil, "a fuel argument is refused")
	local craft = Rules.Parse("CraftAndUse:12", limit)
	expect(craft ~= nil and craft.verb == "CraftAndUse" and craft.argument == 12, "craft parses its recipe index")
	expect(Rules.Parse("CraftAndUse", limit) == nil, "craft needs a recipe index")
	expect(Rules.Parse("CraftAndUse:RepairHammer", limit) == nil, "craft takes an index, not a name")
	expect(Rules.Validate({ verb = "CraftAndUse", argument = 0 }, context) == nil, "the bracelet is index 0")
	local goTo = Rules.Parse("GoToSite:AlienNest", limit)
	expect(goTo ~= nil and goTo.verb == "GoToSite" and goTo.argument == "AlienNest", "go to site parses its type")
	local forgedSites: { any } = { 3, "", "Alien Nest", true }
	for _, forged in forgedSites do
		expect(
			Rules.Validate({ verb = "GoToSite", argument = forged } :: any, context) == "BadArgument",
			`a forged site type ({tostring(forged)}) is refused`
		)
	end
	for _, verb in { "NestStatus", "DestroyNestCore", "HitNestCore", "WakeNest", "LavaTubeStatus" } do
		expect(Rules.Validate({ verb = verb, argument = 1 }, context) == "BadArgument", `a forged {verb} argument`)
	end
	expect(
		Rules.Validate({ verb = "CraftAndUse", argument = -1 } :: any, context) == "RecipeIndexOutOfRange",
		"a forged negative index is refused"
	)
	return table.freeze({ casesTested = cases })
end

-- Executes the production hook/DayCycle with a deterministic scheduler and server doubles.
-- Engine collision, replication, camera/UI and asset behavior still require a dev-place Play test.
function Tests.RunRuntime(sources: { [string]: string }): TestReport
	local cases = 0
	local function expect(condition: boolean, label: string): ()
		cases += 1
		assert(condition, `[StudioDebugRuntime] {label}`)
	end
	local function node(name: string): any
		return setmetatable({ Name = name }, {
			__index = function(_self: any, key: string): any
				return node(key)
			end,
		})
	end
	local function near(a: any, b: any): boolean
		return a ~= nil and b ~= nil and (a - b).Magnitude < 1e-6
	end
	-- Yaw-only rigid transform double: enough for the hook's stand-point math and the real
	-- GrinderIntakeRules front-face test, including a capture turned away from world axes.
	local frameMeta: any = {}
	local function rotate(yaw: number, v: Vector3): Vector3
		local c, s = math.cos(yaw), math.sin(yaw)
		return Vector3.new(v.X * c + v.Z * s, v.Y, -v.X * s + v.Z * c)
	end
	local function frame(position: Vector3, yaw: number?, lookAt: Vector3?): any
		return setmetatable({ Position = position, yaw = yaw or 0, lookAt = lookAt }, frameMeta)
	end
	frameMeta.__index = {
		PointToWorldSpace = function(self: any, v: Vector3): Vector3
			return self.Position + rotate(self.yaw, v)
		end,
		PointToObjectSpace = function(self: any, v: Vector3): Vector3
			return rotate(-self.yaw, v - self.Position)
		end,
	}
	frameMeta.__mul = function(a: any, b: any): any
		if getmetatable(b) == frameMeta then
			return frame(a:PointToWorldSpace(b.Position), a.yaw + b.yaw)
		end
		return a:PointToWorldSpace(b)
	end
	local frameConstructor = {
		new = function(x: any, y: number?, z: number?): any
			return frame(if type(x) == "number" then Vector3.new(x, y, z) else x)
		end,
		lookAt = function(at: Vector3, target: Vector3): any
			return frame(at, 0, target)
		end,
	}
	local function fixture(): any
		local f: any = {
			now = 10,
			studio = true,
			active = true,
			cinematic = false,
			rescues = 0,
			phase = "NormalRun",
			phaseRevision = 5,
			attrs = { StudioFastMode = true, CurrentDay = 1, OpeningDayOneStartedAt = 1 },
			events = {},
			tasks = {},
			modules = {},
			busy = false,
			level = 0,
			enemies = {},
			items = {},
			players = {},
			publishedDays = {},
			connections = 0,
			powered = true,
			nodes = {},
			details = {},
			-- In front of the default root's open-face approach, and distinct from the root.
			capture = frame(Vector3.new(0, 2, 4)),
			captureSize = Vector3.new(2, 2, 2),
		}
		f.container = {
			GetChildren = function(): any
				return f.items
			end,
		}
		local function signal(): any
			local callbacks: { any } = {}
			return {
				Connect = function(_self: any, callback: any): any
					f.connections += 1
					table.insert(callbacks, callback)
					return { Disconnect = function(): () end }
				end,
				Fire = function(_self: any, ...: any): ()
					for _, callback in callbacks do
						callback(...)
					end
				end,
			}
		end
		local world: any = {
			GetAttribute = function(_self: any, key: string): any
				return f.attrs[key]
			end,
			SetAttribute = function(_self: any, key: string, value: any): ()
				local old = f.attrs[key]
				f.attrs[key] = value
				if key == "StudioDebugDetail" then
					table.insert(f.details, value)
				end
				if key == "CurrentDay" and old ~= value then
					table.insert(f.publishedDays, value)
				end
				if old ~= value and f.events[key] then
					f.events[key]:Fire()
				end
			end,
			GetAttributeChangedSignal = function(_self: any, key: string): any
				if not f.events[key] then
					f.events[key] = signal()
				end
				return f.events[key]
			end,
			GetServerTimeNow = function(): number
				return f.now
			end,
			-- Flat ground under every stand ray unless a test removes, tilts or moves it.
			Raycast = function(_self: any, origin: Vector3, direction: Vector3, params: any): any
				f.rayParams = params
				if f.groundMiss then
					return nil
				end
				local groundY = f.groundY or -GameConfig.RUN_OPENING.INITIAL_SPAWN.GROUND_CLEARANCE_STUDS
				expect(
					direction.X == 0 and direction.Z == 0 and origin.Y > groundY and origin.Y + direction.Y < groundY,
					"stand ray points down through the ground"
				)
				return {
					Position = Vector3.new(origin.X, groundY, origin.Z),
					Normal = Vector3.new(0, f.groundNormalY or 1, 0),
					Material = "Ground",
				}
			end,
			GetPartBoundsInBox = function(_self: any, cf: any, size: Vector3, _params: any): any
				expect(
					size == GameConfig.RUN_OPENING.INITIAL_SPAWN.CLEARANCE_SIZE,
					"stand uses the spawn clearance box"
				)
				f.standBox = cf.Position
				return if f.standOccupied then { true } else {}
			end,
			FindFirstChild = function(): any
				return {
					GetAttribute = function(): boolean
						return true
					end,
				}
			end,
		}
		f.world = world
		f.stateSignal = signal()
		f.raidSignal = signal()
		f.phaseSignal = signal()
		f.modules.GameConfig = GameConfig
		f.modules.DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
		-- The stand-position box check skips the flat ground; the fixture never reaches it.
		f.modules.GroundQuery = {
			AppendGroundExclusion = function(exclusions: { any }): { any }
				return exclusions
			end,
		}
		f.modules.StudioDebugCommandRules = Rules
		f.modules.DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
		f.modules.RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
		f.modules.UpgradeCatalog = {
			GetPickaxeStats = function(itemType: string): any
				return if itemType == "Pickaxe" or itemType == "PickaxeT2" then {} else nil
			end,
			GetStartingPickaxeItemType = function(): string
				return "Pickaxe"
			end,
		}
		f.modules.RunState = {
			IsActive = function(): boolean
				return f.active
			end,
			GetMode = function(): string
				return f.mode or "Normal"
			end,
			IsInfinite = function(): boolean
				return f.mode == "Infinite"
			end,
			IsCinematicActive = function(): boolean
				return f.cinematic
			end,
			IsPlayerAliveInRun = function(player: any): boolean
				return player.alive
			end,
			CanPlayerAct = function(player: any): boolean
				return player.alive and not f.cinematic
			end,
			OnStateChanged = function(callback: any): any
				return f.stateSignal:Connect(callback)
			end,
			EndRun = function(state: string): ()
				f.active = false
				f.stateSignal:Fire(state)
			end,
		}
		f.modules.RescueSystem = {
			GetDeliveredCount = function(): number
				return f.rescues
			end,
		}
		f.modules.RunIntroSystem = {
			IsPlaying = function(): boolean
				return f.introPlaying == true
			end,
			StudioSkip = function(): boolean
				return f.introPlaying == true
			end,
		}
		f.modules.RunOpeningSystem = {
			GetPhase = function(): string
				return f.phase
			end,
			GetSnapshot = function(): any
				return { phase = f.phase, revision = f.phaseRevision }
			end,
			OnPhaseChanged = function(callback: any): any
				return f.phaseSignal:Connect(callback)
			end,
			GetRecoveryCFrame = function(): any
				-- Successive calls walk the ring like the real global bearing counter.
				f.recoveryCalls = (f.recoveryCalls or 0) + 1
				if f.noRecovery then
					return nil
				end
				local list = f.recoveryPositions
				return frame(
					if list then list[(f.recoveryCalls - 1) % #list + 1] else f.recoveryPosition or Vector3.zero
				)
			end,
		}
		f.modules.RaidDirector = {
			IsRaidBusy = function(): boolean
				return f.busy
			end,
			OnRaidFinished = function(callback: any): any
				return f.raidSignal:Connect(callback)
			end,
			StudioSyncCadence = function(day: number): boolean
				f.syncedDay = day
				return true
			end,
			StudioStartRaid = function(_index: number?): (boolean, string)
				f.busy = true
				f.attrs.RaidId = "StudioRaid_test"
				f.attrs.RaidState = f.raidStateAtStart or "Cinematic"
				f.attrs.RaidWave = 1
				return true, "StudioRaid_test"
			end,
		}
		f.modules.ShieldGenerator = {
			IsActive = function(): boolean
				return f.powered
			end,
			GetLevel = function(): number
				return f.level
			end,
			GetFuelIntakeCFrame = function(): any
				return { Position = Vector3.zero }
			end,
			IsFuelIntakeBlocked = function(): boolean
				return f.fuelBlocked == true
			end,
		}
		f.modules.GrinderSystem = {
			GetCaptureCFrame = function(): (any, any)
				if f.noCapture then
					return nil, nil
				end
				return f.capture, f.captureSize
			end,
		}
		f.modules.GrinderIntakeRules = require(ReplicatedStorage.Shared.Modules.GrinderIntakeRules)
		f.modules.HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
		f.modules.HeldToolSystem = {
			HandleRequest = function(): any
				return nil
			end,
		}
		f.modules.LootCacheSystem = {
			StudioOpenNearest = function(_player: any): (boolean, string)
				f.cacheOpenCalls = (f.cacheOpenCalls or 0) + 1
				return false, "NoSealedCache"
			end,
		}
		f.modules.MiningSystem = {
			StudioMineNode = function(player: any, ore: any): (boolean, string, any)
				f.mineCalls = (f.mineCalls or 0) + 1
				if f.onMine then
					return f.onMine(player, ore)
				end
				return false, "InvalidTarget", nil
			end,
		}
		f.modules.WorldItemSystem = {
			GetWorldItemsContainer = function(): any
				return f.container
			end,
			ResolveItemHandle = function(item: any): any
				return item
			end,
			GetDraggedItem = function(_player: any): any
				return f.dragged
			end,
			IsWorldItemLocked = function(item: any): boolean
				return item.locked == true
			end,
			SetItemCFrame = function(item: any, cf: any): boolean
				f.moved = item
				item.Position = cf.Position
				return not f.moveRefused
			end,
			TryBeginDrag = function(player: any, item: any): (boolean, number, number)
				expect(
					player.alive and item.attributes.State == "World",
					"pickup needs living participant and loose item"
				)
				if f.pickupRefused then
					return false, item.attributes.Revision, 7
				end
				f.dragged = item
				item.attributes.Revision += 1
				item.attributes.State = "Dragged"
				f.pickupTime = f.now
				f.pickups = (f.pickups or 0) + 1
				if f.pickupThrows then
					error("PickupObservationError")
				end
				return true, item.attributes.Revision, 0
			end,
			UpdateDrag = function(player: any, itemRevision: number, position: any, bypassRateLimit: boolean?): ()
				expect(
					f.dragged ~= nil
						and itemRevision == f.dragged.attributes.Revision
						and f.pickupTime == f.now
						and bypassRateLimit == true,
					"lift leg has real pickup revision, no yield and the release's rate-limit bypass"
				)
				f.lift = position
				if f.onLift then
					f.onLift(player, f.dragged, position)
				end
			end,
			EndDrag = function(player: any, itemRevision: number, position: any): ()
				expect(
					f.dragged ~= nil and itemRevision == f.dragged.attributes.Revision and f.pickupTime == f.now,
					"release has real pickup revision and no yield"
				)
				f.releases = (f.releases or 0) + 1
				if f.releaseThrows and position ~= nil then
					error("ReleaseObservationError")
				end
				local item = f.dragged
				f.dragged = nil
				item.attributes.State = "World"
				if f.onRelease then
					f.onRelease(player, item, position)
					return
				end
				f.level = 1
				f.phase = "NormalRun"
				f.phaseRevision += 1
				f.modules.DayCycle.CompleteOpening()
			end,
			TryPickupLoadoutItem = function(_player: any, item: any, _revision: number): (boolean, number)
				f.groundPickup = true
				table.remove(f.items, table.find(f.items, item))
				f.phase = "FirstContact"
				f.phaseRevision += 1
				return true, 0
			end,
		}
		f.modules.LoadoutSystem = {
			GetEquippedItemType = function(player: any): string?
				return player.equipped
			end,
			EquipSlot = function(player: any, slot: number): ()
				expect(slot == GameConfig.LOADOUT.PICKAXE_SLOT, "equip configured pickaxe slot")
				f.equips = (f.equips or 0) + 1
				if not f.equipRefused then
					player.equipped = if player.equipped == "Pickaxe" then nil else "Pickaxe"
				end
			end,
			CanAcquireStarterPickaxe = function(): boolean
				return true
			end,
		}
		f.modules.EnemySystem = {
			IsAlive = function(enemy: any): boolean
				return enemy.alive
			end,
			Damage = function(enemy: any, amount: number, player: any): any
				expect(
					player.alive and amount == GameConfig.STUDIO_TEST.DEBUG_HOOK.HOSTILE_KILL_DAMAGE,
					"living kill credit"
				)
				if f.damageRefused then
					return { applied = false, killed = false }
				end
				enemy.alive = false
				f.kills = (f.kills or 0) + 1
				return { applied = true, killed = true }
			end,
		}
		f.modules.TutorialProgressSystem = {
			RecordAcceptedAction = function(): ()
				f.hitObserved = true
			end,
		}
		f.modules.OnboardingAnalyticsSystem = {
			RecordCombatAction = function(): ()
				f.combatObserved = true
			end,
		}
		f.modules.CraftingSystem = {}
		f.modules.CraftingFlowSystem = {}
		f.modules.IndexSystem = {
			StudioDescribe = function(_player: any): string
				return "Rev=2:Saved=true:Coal=1*"
			end,
		}
		f.modules.MeteorShowerSystem = {
			StudioStartShower = function(): (boolean, string)
				f.showerCalls = (f.showerCalls or 0) + 1
				if f.showerRefusal then
					return false, f.showerRefusal
				end
				return true, "Meteors=4"
			end,
		}
		f.modules.BurrowerSystem = {
			StudioOccupyNearest = function(_player: any): (boolean, string)
				return true, "Deposit-1:Iron:Medium:L3:12studs"
			end,
			StudioTrigger = function(_player: any): (boolean, string)
				return true, "Deposit-1:12studs"
			end,
			StudioDescribe = function(): string
				return "occupied=1 living=0 nest=true"
			end,
		}
		f.modules.NestSystem = {
			StudioDescribe = function(): string
				return "site=AlienNest_01 active=true core=300/300"
			end,
			StudioDestroyCore = function(player: any): (boolean, string)
				f.nestDestroyCalls = (f.nestDestroyCalls or 0) + 1
				f.nestPlayer = player
				if f.nestRefusal then
					return false, f.nestRefusal
				end
				return true, "CoreKilled"
			end,
			StudioHitCore = function(player: any): (boolean, string)
				f.nestHitPlayer = player
				if player == nil then
					return false, "NoPlayer"
				end
				if f.nestRefusal then
					return false, f.nestRefusal
				end
				return true, "CoreHit:299/300"
			end,
			StudioWake = function(): (boolean, string)
				f.nestWakeCalls = (f.nestWakeCalls or 0) + 1
				if f.nestRefusal then
					return false, f.nestRefusal
				end
				return true, "Spawned=2:Pending=0"
			end,
		}
		f.modules.LavaTubeSystem = {
			StudioDescribe = function(): string
				return "site=LavaTube_01 open=true rocks=6/6 pinned=Ore_02 cache=Spawned air=[]"
			end,
		}
		f.modules.POIEncounterSystem = {
			FindFirstSite = function(poiId: string): any
				f.siteQuery = poiId
				return f.sites and f.sites[poiId] or nil
			end,
		}
		f.modules.SignalBeaconSystem = {
			StudioStartBeacon = function(player: any): (boolean, string)
				f.beaconStartCalls = (f.beaconStartCalls or 0) + 1
				f.beaconPlayer = player
				if f.beaconRefusal then
					return false, f.beaconRefusal
				end
				return true, "POI_Lander_1"
			end,
			StudioCompleteBeacon = function(): (boolean, string)
				f.beaconCompleteCalls = (f.beaconCompleteCalls or 0) + 1
				if f.beaconRefusal then
					return false, f.beaconRefusal
				end
				return true, "POI_Lander_1:Marked=POI_Drill_2:PendingPods=1"
			end,
		}
		-- The dev panel's gate (docs/specs/dev-panel.md): Studio fast mode, or a dev run.
		f.modules.DevAccess = {
			CanUseDebugHelpers = function(): boolean
				return (f.studio and f.attrs.StudioFastMode == true) or f.devRun == true
			end,
		}
		local services: any = {
			ReplicatedStorage = node("ReplicatedStorage"),
			ServerScriptService = node("ServerScriptService"),
			RunService = {
				IsStudio = function(): boolean
					return f.studio
				end,
			},
			Workspace = world,
			Players = {
				GetPlayers = function(): any
					return f.players
				end,
			},
			CollectionService = {
				GetTagged = function(_self: any, tag: string): any
					return if tag == "OreNode" then f.nodes else f.enemies
				end,
			},
		}
		f.services = services
		local env: any = setmetatable({
			workspace = world,
			game = {
				GetService = function(_self: any, name: string): any
					return services[name]
				end,
			},
			script = node("Script"),
			require = function(ref: any): any
				return assert(f.modules[ref.Name], ref.Name)
			end,
			Vector3 = setmetatable({ yAxis = Vector3.new(0, 1, 0) }, { __index = Vector3 }),
			CFrame = frameConstructor,
			RaycastParams = {
				new = function(): any
					return {}
				end,
			},
			OverlapParams = {
				new = function(): any
					return {}
				end,
			},
			Instance = {
				new = function(_class: string): any
					local event = signal()
					return {
						Event = event,
						Fire = function(_self: any, ...: any): ()
							event:Fire(...)
						end,
					}
				end,
			},
			os = {
				clock = function(): number
					return f.now
				end,
			},
			task = {
				spawn = function(callback: any): ()
					table.insert(f.tasks, { thread = coroutine.create(callback), at = f.now })
				end,
				wait = function(seconds: number): any
					return coroutine.yield(seconds)
				end,
			},
		}, { __index = getfenv() })
		f.env = env
		f.load = function(name: string): any
			local chunk = assert(loadstring(sources[name], name))
			setfenv(chunk, env)
			local module = chunk()
			f.modules[name] = module
			return module
		end
		f.step = function(seconds: number): ()
			local untilAt = f.now + seconds
			while true do
				local nextIndex: number? = nil
				local nextAt = math.huge
				for index, taskEntry in f.tasks do
					if taskEntry.at < nextAt then
						nextAt = taskEntry.at
						nextIndex = index
					end
				end
				if not nextIndex or nextAt > untilAt then
					break
				end
				f.now = nextAt
				local taskEntry: { thread: thread, at: number } = assert(table.remove(f.tasks, nextIndex))
				local ok, delay = coroutine.resume(taskEntry.thread)
				assert(ok, tostring(delay))
				if coroutine.status(taskEntry.thread) ~= "dead" then
					taskEntry.at = f.now + delay
					table.insert(f.tasks, taskEntry)
				end
			end
			f.now = untilAt
		end
		f.command = function(raw: any): ()
			world:SetAttribute("StudioDebugCommand", raw)
		end
		f.participant = function(): any
			local root = {
				Position = Vector3.zero,
				CFrame = { Position = Vector3.zero },
				IsA = function(_self: any, class: string): boolean
					return class == "BasePart"
				end,
			}
			local player = {
				alive = true,
				UserId = #f.players + 1,
				equipped = "Pickaxe",
				GetAttribute = function(_self: any, name: string): any
					return if name == "CraftingMaterial_Coal" then f.startingCoal or 0 else nil
				end,
				Character = {
					FindFirstChild = function(): any
						return root
					end,
					PivotTo = function(_self: any, cf: any): ()
						f.repositions = (f.repositions or 0) + 1
						f.pivot = cf
						root.Position = cf.Position
						root.CFrame = cf
					end,
				},
			}
			table.insert(f.players, player)
			return player
		end
		f.item = function(attribute: string): any
			local item: any = {
				attributes = { [attribute] = true, State = "World", DragOwnerUserId = 0, Revision = 0 },
				Parent = world,
				Position = Vector3.zero,
				Size = Vector3.new(1, 1, 1),
			}
			item.GetAttribute = function(_self: any, name: string): any
				return item.attributes[name]
			end
			item.SetAttribute = function(_self: any, name: string, value: any): ()
				item.attributes[name] = value
			end
			item.IsDescendantOf = function(): boolean
				return item.Parent ~= nil
			end
			table.insert(f.items, item)
			return item
		end
		local day = f.load("DayCycle")
		day.Init()
		day.CompleteOpening()
		f.now += f.modules.DayTransitionRules.GetDuration(1, 1)
		table.clear(f.publishedDays)
		f.hook = f.load("StudioDebugHook")
		return f
	end
	do
		local f = fixture()
		f.level = 3
		f.busy = true
		local damageCalls = 0
		f.modules.ShieldGenerator.DamageShield = function(amount: number): ()
			expect(
				amount == GameConfig.GENERATOR.PRESENTATION.SHIELD_COLLAPSE.DEBUG_DRAIN_DAMAGE,
				"configured drain damage"
			)
			damageCalls += 1
		end
		f.modules.ShieldGenerator.GetFuelPercent = function(): number
			return 0
		end
		-- Alien damage hits generator health now (docs/specs/generator-health-and-oxygen-bubble.md).
		f.modules.ShieldGenerator.GetHealth = function(): number
			return 0
		end
		f.modules.ShieldGenerator.IsCritical = function(): boolean
			return true
		end
		f.hook.Init()
		for _ = 1, 2 do
			f.command("DrainShield")
			f.step(0)
			expect(
				f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Level=3:Health=0:Critical=true",
				"drain uses normal damage path during raids and reports level/health/critical"
			)
		end
		expect(damageCalls == 2, "each drain command applies damage exactly once")
	end
	for _, gate in { "FastMode", "Run", "Opening", "Cinematic", "Banner" } do
		local f = fixture()
		local damageCalls = 0
		f.modules.ShieldGenerator.DamageShield = function(_amount: number): ()
			damageCalls += 1
		end
		f.hook.Init()
		if gate == "FastMode" then
			f.attrs.StudioFastMode = false
		elseif gate == "Run" then
			f.active = false
		elseif gate == "Opening" then
			f.phase = "RestoreGenerator"
		elseif gate == "Cinematic" then
			f.cinematic = true
		else
			f.attrs.OpeningDayOneStartedAt = f.now
		end
		f.command("DrainShield")
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Rejected" and damageCalls == 0, `drain respects {gate} gate`)
	end
	do
		local f = fixture()
		local damageCalls = 0
		f.modules.ShieldGenerator.DamageShield = function(_amount: number): ()
			damageCalls += 1
		end
		f.hook.Init()
		f.command("DrainShield")
		f.cinematic = true
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Failed" and damageCalls == 0, "drain rechecks gate before damage")
	end
	do
		local f = fixture()
		f.hook.Init()
		f.command("SkipIntro")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Rejected" and f.attrs.StudioDebugDetail == "IntroNotPlaying",
			"skip intro is refused when no intro is playing"
		)
		f.introPlaying = true
		f.command("SkipIntro")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "IntroSkipped",
			"skip intro goes through the intro's own skip path"
		)
		f.attrs.StudioFastMode = false
		f.command("SkipIntro")
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Rejected", "skip intro keeps the fast-mode gate")
	end
	do
		local f = fixture()
		f.hook.Init()
		f.command("MeteorShower")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail == "ShowerStarted:Meteors=4"
				and f.showerCalls == 1,
			`meteor shower starts through the system ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
		f.showerRefusal = "Critical"
		f.command("MeteorShower")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "ShowerRefused:Critical",
			"the system's own refusal is reported"
		)
	end
	for _, gate in { "FastMode", "Run", "Opening", "Cinematic", "Banner", "Raid" } do
		local f = fixture()
		f.hook.Init()
		if gate == "FastMode" then
			f.attrs.StudioFastMode = false
		elseif gate == "Run" then
			f.active = false
		elseif gate == "Opening" then
			f.phase = "RestoreGenerator"
		elseif gate == "Cinematic" then
			f.cinematic = true
		elseif gate == "Raid" then
			f.busy = true
		else
			f.attrs.OpeningDayOneStartedAt = f.now
		end
		f.command("MeteorShower")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Rejected" and (f.showerCalls or 0) == 0,
			`meteor shower respects the {gate} gate`
		)
	end
	do
		local f = fixture()
		f.hook.Init()
		f.command("StartBeacon")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed"
				and f.attrs.StudioDebugDetail == "NoLivingParticipant"
				and (f.beaconStartCalls or 0) == 0,
			"start beacon needs a living participant"
		)
		local player = f.participant()
		f.command("StartBeacon")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail == "BeaconStarted:POI_Lander_1"
				and f.beaconPlayer == player,
			`start beacon goes through the system for that player ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
		f.command("CompleteBeacon")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail == "BeaconCompleted:POI_Lander_1:Marked=POI_Drill_2:PendingPods=1",
			`complete beacon uses the real success path ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
		f.beaconRefusal = "NoActiveBeacon"
		f.command("CompleteBeacon")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "BeaconRefused:NoActiveBeacon",
			"the beacon's own refusal is reported"
		)
	end
	do
		local f = fixture()
		f.hook.Init()
		f.attrs.OpeningDayOneStartedAt = f.now
		f.command("NestStatus")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail == "site=AlienNest_01 active=true core=300/300",
			"nest status is read-only and ignores the day banner"
		)
		f.command("LavaTubeStatus")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail
					== "site=LavaTube_01 open=true rocks=6/6 pinned=Ore_02 cache=Spawned air=[]",
			"lava tube status is read-only and ignores the day banner"
		)
		f.attrs.OpeningDayOneStartedAt = 1
		f.command("DestroyNestCore")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "CoreKilled" and f.nestPlayer == nil,
			"destroy nest core goes through the system (no living participant credited)"
		)
		local player = f.participant()
		f.command("DestroyNestCore")
		f.step(0)
		expect(f.nestPlayer == player, "the kill is credited to the first living participant")
		f.command("HitNestCore")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail == "CoreHit:299/300"
				and f.nestHitPlayer == player,
			`hit nest core goes through the system as the first living participant ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
		f.command("WakeNest")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "NestWoken:Spawned=2:Pending=0",
			`wake nest goes through the system ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
		f.nestRefusal = "NotActive"
		f.command("WakeNest")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "NestRefused:NotActive",
			"the Nest's own refusal is reported"
		)
		f.command("GoToSite:AlienNest")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed"
				and f.attrs.StudioDebugDetail == "SiteNotFound:AlienNest"
				and f.siteQuery == "AlienNest",
			"go to site reports a missing site"
		)
		local function part(name: string, position: Vector3): any
			return {
				Name = name,
				Position = position,
				IsA = function(_self: any, class: string): boolean
					return class == "BasePart"
				end,
			}
		end
		local function folder(children: { [string]: any }): any
			return {
				FindFirstChild = function(_self: any, name: string): any
					return children[name]
				end,
				GetChildren = function(): any
					local list = {}
					for _, child in children do
						table.insert(list, child)
					end
					return list
				end,
			}
		end
		local entrances = folder({ Entrance_01 = part("Entrance_01", Vector3.new(100, 0, -14.5)) })
		local site = folder({
			PlacementRoot = part("PlacementRoot", Vector3.new(100, 0, 0)),
			Sockets = folder({ Entrances = entrances }),
		})
		site.Name = "AlienNest_01"
		f.sites = { AlienNest = site }
		f.command("GoToSite:AlienNest")
		f.step(0)
		local expectedZ = -14.5 - GameConfig.STUDIO_TEST.DEBUG_HOOK.GO_TO_SITE_STANDOFF_STUDS
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugDetail == `AtSite:AlienNest_01:{math.floor(-expectedZ + 0.5)}studs`
				and f.pivot ~= nil
				and math.abs(f.pivot.Position.X - 100) < 1e-6
				and math.abs(f.pivot.Position.Z - expectedZ) < 1e-6,
			`go to site stands the player beyond the entrance ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
	end
	for _, gate in { "FastMode", "Run", "Opening", "Cinematic", "Banner" } do
		for _, verb in { "DestroyNestCore", "HitNestCore", "WakeNest", "GoToSite:AlienNest" } do
			local f = fixture()
			f.hook.Init()
			f.participant()
			if gate == "FastMode" then
				f.attrs.StudioFastMode = false
			elseif gate == "Run" then
				f.active = false
			elseif gate == "Opening" then
				f.phase = "RestoreGenerator"
			elseif gate == "Cinematic" then
				f.cinematic = true
			else
				f.attrs.OpeningDayOneStartedAt = f.now
			end
			f.command(verb)
			f.step(0)
			expect(
				f.attrs.StudioDebugStatus == "Rejected"
					and (f.nestDestroyCalls or 0) == 0
					and (f.nestWakeCalls or 0) == 0
					and f.siteQuery == nil,
				`{verb} respects the {gate} gate`
			)
		end
	end
	for _, gate in { "FastMode", "Run", "Opening", "Cinematic", "Banner" } do
		for _, verb in { "StartBeacon", "CompleteBeacon" } do
			local f = fixture()
			f.hook.Init()
			f.participant()
			if gate == "FastMode" then
				f.attrs.StudioFastMode = false
			elseif gate == "Run" then
				f.active = false
			elseif gate == "Opening" then
				f.phase = "RestoreGenerator"
			elseif gate == "Cinematic" then
				f.cinematic = true
			else
				f.attrs.OpeningDayOneStartedAt = f.now
			end
			f.command(verb)
			f.step(0)
			expect(
				f.attrs.StudioDebugStatus == "Rejected"
					and (f.beaconStartCalls or 0) == 0
					and (f.beaconCompleteCalls or 0) == 0,
				`{verb} respects the {gate} gate`
			)
		end
	end
	do
		local f = fixture()
		f.hook.Init()
		f.command("MeteorShower")
		f.busy = true
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and (f.showerCalls or 0) == 0,
			"meteor shower rechecks the raid gate before starting"
		)
	end
	do
		local f = fixture()
		f.hook.Init()
		f.phase = "RestoreGenerator"
		f.command("IndexStatus")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "NoPlayer",
			`index status needs a player ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
		table.insert(f.players, { UserId = 1, Name = "Reader" })
		f.command("IndexStatus")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Rev=2:Saved=true:Coal=1*",
			`index status reads during the opening ({f.attrs.StudioDebugStatus} {f.attrs.StudioDebugDetail})`
		)
	end
	local function coalFixture(count: number): any
		local f = fixture()
		f.participant()
		f.coal = function(itemType: string?, required: boolean?): any
			local item = f.item("OpeningRequiredCoal")
			item.attributes.OpeningRequiredCoal = required ~= false
			item.attributes.ItemType = itemType or "Coal_Fragment"
			return item
		end
		for _ = 1, count do
			f.coal()
		end
		-- Stands in for the grinder's claim and processing; the hook never calls it directly.
		f.claim = function(player: any, item: any): ()
			expect(not f.processing, "previous hook piece must finish before the next delivery")
			f.processing = item
			item.attributes.GrinderContributorUserId = player.UserId
			item.locked = true
			f.env.task.spawn(function(): ()
				f.env.task.wait(f.processSeconds or GameConfig.CRAFTING.GRINDER.PROCESS_SECONDS)
				item.attributes.OpeningCoalProcessed = true
				item.Parent = nil
				item.locked = false
				table.remove(f.items, assert(table.find(f.items, item)))
				f.processing = nil
			end)
		end
		f.onRelease = function(player: any, item: any, position: any): ()
			if position == nil then
				return
			end
			-- The capture center differs from the root and the item, so a release at either fails.
			local center = f.capture.Position
			expect(near(position, center), "release targets the grinder capture center")
			expect(
				near(f.lift, center + Vector3.new(0, f.captureSize.Y / 2 + item.Size.Y / 2, 0)),
				"carry first lifts the piece to just over the capture top"
			)
			f.lift = nil
			if f.noClaim then
				return
			end
			f.claim(player, item)
		end
		f.ore = function(id: string, position: Vector3, required: boolean): any
			local ore: any = {
				attributes = {
					NodeId = id,
					OreType = "Coal",
					Stage = "Large",
					WorldBandReady = true,
					OpeningRequiredCoal = required,
				},
				Parent = f.world,
			}
			ore.GetAttribute = function(_self: any, key: string): any
				return ore.attributes[key]
			end
			ore.IsA = function(_self: any, class: string): boolean
				return class == "Model"
			end
			ore.IsDescendantOf = function(): boolean
				return ore.Parent ~= nil
			end
			ore.GetPivot = function(): any
				return { Position = position }
			end
			table.insert(f.nodes, ore)
			return ore
		end
		f.hook.Init()
		return f
	end
	do
		local f = coalFixture(3)
		f.startingCoal = 2
		f.attrs.OpeningDayOneStartedAt = f.now -- Coal is allowed during banners.
		f.command("DeliverCoal:3")
		f.step(0)
		expect(
			string.find(f.attrs.StudioDebugDetail, "Delivered=1/3", 1, true) ~= nil,
			"first claim reports 1/3 immediately"
		)
		expect(
			string.find(f.attrs.StudioDebugDetail, "StartingCoal=2", 1, true) ~= nil,
			"starting shared pool reported"
		)
		f.step(20)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Delivered=3",
			"three pieces processed"
		)
		local progress = table.concat(f.details, "|")
		expect(string.find(progress, "Delivered=2/3", 1, true) ~= nil, "second claim publishes 2/3")
		expect(string.find(progress, "Delivered=3/3", 1, true) ~= nil, "third claim publishes 3/3")
		expect(f.pickups == 3 and #f.items == 0, "one real carry for each piece")
	end
	do
		local f = coalFixture(0)
		f.coal("Coal_Chunk")
		local fragment = f.coal("Coal_Fragment")
		f.command("DeliverCoal")
		f.step(0)
		expect(f.moved == fragment, "fragment preferred to chunk for one-unit HUD progression")
		f.step(10)
		expect(f.attrs.StudioDebugDetail == "Delivered=1", "default is one piece")
	end
	do
		local f = coalFixture(0)
		f.players[1].equipped = nil
		f.ore("ordinary", Vector3.zero, false)
		local original = f.ore("opening", Vector3.new(100, 0, 0), true)
		local replacement: any = nil
		f.onMine = function(_player: any, ore: any): (boolean, string, any)
			if f.mineCalls == 1 then
				expect(ore == original, "opening coal preferred even when farther away")
				return false, "Cooldown", nil
			elseif f.mineCalls == 2 then
				original.Parent = nil
				replacement = f.ore("opening", Vector3.new(100, 0, 0), true)
				replacement.attributes.Stage = "Medium"
				return true, "None", replacement
			end
			expect(ore == replacement, "mining re-resolves replacement stage")
			f.coal()
			return true, "None", replacement
		end
		f.command("DeliverCoal")
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.mineCalls == 3,
			"mining fallback retries cooldown and finds drop"
		)
		expect(f.equips == 1, "pickaxe equip toggle used once")
	end
	for _, failure in { "pickupRefused", "moveRefused", "pickupThrows", "releaseThrows" } do
		local f = coalFixture(1)
		f[failure] = true
		f.command("DeliverCoal")
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Failed" and f.dragged == nil, `coal refusal/cleanup {failure}`)
	end
	do
		local f = coalFixture(1)
		f.noClaim = true
		f.command("DeliverCoal")
		f.step(GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS + 1)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and string.find(f.attrs.StudioDebugDetail, "Timeout", 1, true) ~= nil,
			"unclaimed coal times out"
		)
		expect(
			string.find(f.attrs.StudioDebugDetail, "NotClaimed:ObstructedOrOutsideCapture", 1, true) ~= nil,
			"timeout names capture obstruction"
		)
		expect(f.repositions == 1 and f.pickups == 2, "obstruction gets exactly one recovery retry")
	end
	do
		local f = coalFixture(1)
		f.noClaim = true
		local item = f.items[1]
		f.command("DeliverCoal")
		f.step(0)
		item.attributes.State = "Dragged"
		item.attributes.DragOwnerUserId = 99
		f.moved = nil
		f.step(0.25)
		expect(f.moved == nil and f.pickups == 1, "pending retry must not move another player's dragged coal")
	end
	do
		local f = coalFixture(1)
		local original = f.items[1]
		original.attributes.OpeningCoalDropId = "coal/Large/1"
		f.noClaim = true
		f.command("DeliverCoal")
		f.step(0)
		original.Parent = nil
		table.clear(f.items)
		local replacement = f.coal()
		replacement.attributes.OpeningCoalDropId = "coal/Large/1"
		f.noClaim = false
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.moved == replacement,
			"recovered required drop is re-resolved by identity"
		)
	end
	do
		local f = coalFixture(1)
		f.onRelease = function(): () end
		f.command("DeliverCoal")
		f.step(0)
		local item = f.items[1]
		item.attributes.GrinderContributorUserId = f.players[1].UserId
		item.locked = true
		f.step(0.25)
		expect(
			string.find(f.attrs.StudioDebugDetail, "Delivered=1/1", 1, true) ~= nil,
			"delayed scan claim is observed"
		)
		item.Parent = nil
		item.locked = false
		f.step(0.25)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "ClaimLost",
			"destroyed without processed marker is not success"
		)
	end
	for _, raw in
		{
			"DeliverCoal:0",
			"DeliverCoal:-1",
			"DeliverCoal:1.5",
			"DeliverCoal:2:3",
			`DeliverCoal:{GameConfig.STUDIO_TEST.DEBUG_HOOK.MAX_COAL_PIECES + 1}`,
		}
	do
		local f = coalFixture(1)
		f.command(raw)
		expect(f.attrs.StudioDebugStatus == "Rejected" and f.pickups == nil, `coal runtime argument rejection {raw}`)
	end
	do
		local f = coalFixture(0)
		f.players[1].equipped = nil
		f.equipRefused = true
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "MiningRefused:NotEquipped",
			"missing pickaxe fails without mining"
		)
	end
	do
		local f = coalFixture(1)
		f.command("DeliverCoal")
		f.step(0)
		f.powered = false
		f.step(0.25)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "GrinderUnpowered",
			"power loss fails mid-job"
		)
	end
	do
		local f = coalFixture(1)
		f.command("DeliverCoal")
		f.step(0)
		f.processing.attributes.GrinderContributorUserId = nil
		f.processing.locked = false
		f.step(0.25)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "ClaimLost",
			"released claim is not delivery success"
		)
	end
	do
		local f = coalFixture(1)
		f.command("DeliverCoal")
		f.step(0)
		f.command("EndDay")
		expect(
			f.attrs.StudioDebugStatus == "Rejected" and f.attrs.StudioDebugDetail == "Busy",
			"coal job uses existing Busy gate"
		)
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Job1:Delivered=1",
			"superseded coal job publishes terminal revision"
		)
	end
	do
		local f = coalFixture(3)
		f.processSeconds = GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS / 2
		f.command("DeliverCoal:3")
		f.step(f.processSeconds * 3 + 15)
		expect(f.attrs.StudioDebugStatus == "Done", "timeout resets per piece across a job longer than one timeout")
	end
	do
		local f = coalFixture(2)
		f.command("DeliverCoal:2")
		f.step(GameConfig.CRAFTING.GRINDER.PROCESS_SECONDS)
		f.step(GameConfig.STUDIO_TEST.DEBUG_HOOK.COAL_PIECE_GAP_SECONDS / 2)
		expect(f.pickups == 1, "processing completion still waits the configured gap")
		f.step(GameConfig.STUDIO_TEST.DEBUG_HOOK.COAL_PIECE_GAP_SECONDS)
		expect(f.pickups == 2, "next carry starts after the processing gap")
	end
	do
		local f = coalFixture(1)
		f.processSeconds = GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS + 1
		f.command("DeliverCoal")
		f.step(GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and string.find(f.attrs.StudioDebugDetail, "Timeout", 1, true) ~= nil,
			"a claim without processing completion remains bounded"
		)
	end
	do
		local f = coalFixture(1)
		f.modules.DayCycle.HasCompletedOpening = function(): boolean
			return false
		end
		f.command("DeliverCoal")
		expect(
			f.attrs.StudioDebugStatus == "Rejected" and f.attrs.StudioDebugDetail == "NotNormalRun",
			"NormalRun still requires completed opening"
		)
	end
	for _, gate in
		{
			"NotNormalRun",
			"RunNotActive",
			"Cinematic",
			"GrinderUnpowered",
			"MachinesNotReady",
			"Gate:StudioFastModeOff",
		}
	do
		local f = coalFixture(1)
		if gate == "NotNormalRun" then
			f.phase = "RestoreGenerator"
		elseif gate == "RunNotActive" then
			f.active = false
		elseif gate == "Cinematic" then
			f.cinematic = true
		elseif gate == "GrinderUnpowered" then
			f.powered = false
		elseif gate == "MachinesNotReady" then
			f.attrs.OpeningMachinesReady = false
		else
			f.attrs.StudioFastMode = false
		end
		f.command("DeliverCoal")
		expect(
			f.attrs.StudioDebugStatus == "Rejected" and f.attrs.StudioDebugDetail == gate and f.pickups == nil,
			`coal gate {gate}`
		)
	end
	for _, cancel in { "fast", "run", "opening", "cinematic", "machines" } do
		local f = coalFixture(2)
		f.command("DeliverCoal:2")
		f.step(0)
		if cancel == "fast" then
			f.world:SetAttribute("StudioFastMode", false)
			f.world:SetAttribute("StudioFastMode", true)
		elseif cancel == "run" then
			f.active = false
			f.stateSignal:Fire("Lost")
			f.active = true
			f.stateSignal:Fire("Active")
		elseif cancel == "opening" then
			f.phaseRevision += 1
		elseif cancel == "cinematic" then
			f.cinematic = true
		else
			f.attrs.OpeningMachinesReady = false
		end
		f.step(0.25)
		expect(f.attrs.StudioDebugStatus == "Failed" and f.pickups == 1, `coal cancellation {cancel}`)
	end
	local standoff = GameConfig.STUDIO_TEST.DEBUG_HOOK.COAL_CARRY_STANDOFF_STUDS
	local timeout = GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS
	-- Default capture: center (0, 2, 4), size 2, open face toward world -Z; flat ground puts
	-- a grounded root at Y = 0.
	local frontStand = Vector3.new(0, 0, 4 - (1 + standoff))
	do
		local f = coalFixture(1)
		local player = f.players[1]
		local root = player.Character:FindFirstChild()
		root.Position = Vector3.new(100, 0, 0)
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.repositions == 1 and near(root.Position, frontStand),
			"out-of-reach carrier moves once, in front of the open face"
		)
		expect(near(f.pivot.lookAt, Vector3.new(0, frontStand.Y, 4)), "carrier faces the tray at its own height")
		expect(near(f.standBox, frontStand), "stand point passes the spawn clearance box")
		local filter = f.rayParams.FilterDescendantsInstances
		expect(
			f.rayParams.FilterType.Name == "Exclude"
				and table.find(filter, f.container) ~= nil
				and table.find(filter, player.Character) ~= nil,
			"stand ground ray ignores characters and world items"
		)
		expect(f.recoveryCalls == nil, "a valid front stand point needs no ring recovery")
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.pickups == 1,
			"delivery from the front stand point succeeds first time"
		)
	end
	for _, case in { { name = "side", start = Vector3.new(5, 0, 4) }, { name = "rear", start = Vector3.new(0, 0, 10) } } do
		-- In drag reach, but the side or rear wall would block the straight carry.
		local f = coalFixture(1)
		local root = f.players[1].Character:FindFirstChild()
		root.Position = case.start
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.repositions == 1 and near(root.Position, frontStand),
			`{case.name} carrier in reach still moves to the open face first`
		)
		f.step(10)
		expect(f.attrs.StudioDebugStatus == "Done" and f.pickups == 1, `{case.name} carrier delivers from the front`)
	end
	do
		-- The open face is the capture's own -Z, not world -Z.
		local f = coalFixture(1)
		f.capture = frame(Vector3.new(0, 2, 0), math.pi)
		local root = f.players[1].Character:FindFirstChild()
		root.Position = Vector3.new(100, 0, 0)
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.repositions == 1 and near(root.Position, Vector3.new(0, 0, 1 + standoff)),
			"stand point follows a rotated capture's open face"
		)
		f.step(10)
		expect(f.attrs.StudioDebugStatus == "Done", "rotated capture delivery succeeds")
	end
	for _, blocked in { "groundMiss", "standOccupied", "steepGround", "lowGround" } do
		local f = coalFixture(1)
		local root = f.players[1].Character:FindFirstChild()
		root.Position = Vector3.new(100, 0, 0)
		if blocked == "steepGround" then
			f.groundNormalY = GameConfig.RUN_OPENING.PICKAXES.MIN_GROUND_NORMAL_Y / 2
		elseif blocked == "lowGround" then
			f.groundY = -10 -- In drag reach, but the carry ray would pass under the tray lip.
		else
			f[blocked] = true
		end
		-- Behind the tray; in front and in reach but outside the face (side wall); then a front approach.
		f.recoveryPositions = { Vector3.new(0, 0, 10), Vector3.new(12, 0, -3), Vector3.new(0.5, 0, -3) }
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.recoveryCalls == 3 and f.repositions == 1 and near(root.Position, Vector3.new(0.5, 0, -3)),
			`{blocked}: ring fallback takes the first bearing that reaches the open face`
		)
		expect(near(f.pivot.lookAt, Vector3.new(0, 0, 4)), `{blocked}: fallback carrier faces the tray`)
		f.step(10)
		expect(f.attrs.StudioDebugStatus == "Done" and f.pickups == 1, `{blocked}: fallback delivery succeeds`)
	end
	for _, outcome in { "recovers", "timesOut" } do
		local f = coalFixture(1)
		local root = f.players[1].Character:FindFirstChild()
		root.Position = Vector3.new(100, 0, 0)
		f.groundMiss = true
		f.recoveryPosition = Vector3.new(100, 0, 0)
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Running"
				and string.find(f.attrs.StudioDebugDetail, "CoalBlocked:NoFrontStandPoint", 1, true) ~= nil
				and f.recoveryCalls == GameConfig.RUN_OPENING.PICKAXES.GROUND_ATTEMPTS
				and f.pickups == nil
				and f.repositions == nil,
			"no front approach on any bearing is a Running detail, not a failure"
		)
		if outcome == "recovers" then
			f.recoveryPosition = Vector3.new(0.5, 0, -3)
			f.step(10)
			expect(
				f.attrs.StudioDebugStatus == "Done" and f.repositions == 1 and f.pickups == 1,
				"a later poll retries the ring and delivers"
			)
		else
			f.step(timeout + 1)
			expect(
				f.attrs.StudioDebugStatus == "Failed"
					and string.find(f.attrs.StudioDebugDetail, "Timeout", 1, true) ~= nil
					and string.find(f.attrs.StudioDebugDetail, "CoalBlocked:NoFrontStandPoint", 1, true) ~= nil
					and f.pickups == nil,
				"no front approach stays bounded by the timeout"
			)
		end
	end
	do
		-- The grinder's drag callback can claim and release the piece during the lift leg.
		local f = coalFixture(1)
		f.onLift = function(player: any, item: any, _position: any): ()
			f.dragged = nil
			item.attributes.State = "World"
			f.claim(player, item)
		end
		f.command("DeliverCoal")
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.releases == nil,
			"no stale release after a claim during the lift"
		)
	end
	do
		local f = coalFixture(0)
		f.coal("Coal_Fragment", false)
		local required = f.coal("Coal_Chunk", true)
		f.command("DeliverCoal")
		f.step(0)
		expect(f.moved == required, "required opening coal preferred over an ordinary fragment")
	end
	do
		local f = coalFixture(0)
		f.coal("Iron_Fragment")
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.moved == nil and f.attrs.StudioDebugDetail == "NoLooseCoal:NoEligibleCoalNode",
			"non-coal pickups are never carried"
		)
	end
	do
		-- Ineligible pieces outrank the eligible one, so only the filters keep them out.
		local f = coalFixture(0)
		local contributed = f.coal("Coal_Fragment", true)
		contributed.attributes.GrinderContributorUserId = 99
		local locked = f.coal("Coal_Fragment", true)
		locked.locked = true
		local eligible = f.coal("Coal_Chunk", false)
		f.command("DeliverCoal")
		f.step(0)
		expect(f.moved == eligible, "coal with a grinder contributor or a lock is skipped")
	end
	do
		-- A contributor without the exclusive world-item lock is not a claim.
		local f = coalFixture(1)
		f.onRelease = function(player: any, item: any, position: any): ()
			if position ~= nil then
				item.attributes.GrinderContributorUserId = player.UserId
			end
		end
		f.command("DeliverCoal")
		f.step(0)
		expect(
			string.find(f.attrs.StudioDebugDetail, "Delivered=0/1", 1, true) ~= nil
				and string.find(f.attrs.StudioDebugDetail, "NotClaimed", 1, true) ~= nil,
			"unlocked contributor is not counted as delivered"
		)
		f.step(timeout + 1)
		expect(
			f.attrs.StudioDebugStatus == "Failed"
				and string.find(f.attrs.StudioDebugDetail, "Timeout", 1, true) ~= nil
				and string.find(f.attrs.StudioDebugDetail, "NotClaimed", 1, true) ~= nil,
			"unlocked contributor times out as unclaimed"
		)
	end
	do
		-- A claim late in the window restarts the timeout, so processing can finish.
		local f = coalFixture(1)
		f.onRelease = function(): () end
		f.command("DeliverCoal")
		f.step(timeout - 10)
		f.processSeconds = 15
		f.claim(f.players[1], f.items[1])
		f.step(0.25)
		expect(string.find(f.attrs.StudioDebugDetail, "Delivered=1/1", 1, true) ~= nil, "late scan claim is observed")
		f.step(20)
		expect(f.attrs.StudioDebugStatus == "Done", "claim resets the timeout for processing")
	end
	do
		local f = coalFixture(0)
		f.command("DeliverCoal")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "NoLooseCoal:NoEligibleCoalNode",
			"no coal or eligible node fails clearly"
		)
	end
	for _, case in
		{
			{ name = "dragged", label = "another player's dragged coal is never selected" },
			{ name = "draggedState", label = "coal outside the World state is never selected" },
			{ name = "ownedInWorld", label = "coal with a drag owner is never selected" },
			{ name = "outsideWorkspace", label = "unowned coal outside Workspace is never selected" },
		}
	do
		-- The only piece fails one first-selection filter, so selecting it means that filter broke.
		local f = coalFixture(0)
		local held = f.coal()
		if case.name == "dragged" then
			held.attributes.State = "Dragged"
			held.attributes.DragOwnerUserId = 99
		elseif case.name == "draggedState" then
			held.attributes.State = "Dragged"
		elseif case.name == "ownedInWorld" then
			held.attributes.DragOwnerUserId = 99
		else
			held.Parent = nil
		end
		f.command("DeliverCoal")
		f.step(0)
		expect(f.moved == nil and f.attrs.StudioDebugDetail == "NoLooseCoal:NoEligibleCoalNode", case.label)
	end
	-- Records each mined node and drops one coal piece, as an accepted hit's SpawnDrop would.
	local function recordMining(f: any): { any }
		local mined: { any } = {}
		f.onMine = function(_player: any, ore: any): (boolean, string, any)
			table.insert(mined, ore)
			f.coal()
			return true, "None", ore
		end
		return mined
	end
	do
		-- Each ineligible node sits nearer the capture than the eligible one, so only the filters keep it out.
		local f = coalFixture(0)
		local center = f.capture.Position
		local eligible = f.ore("eligible", center + Vector3.new(40, 0, 0), false)
		local iron = f.ore("iron", center + Vector3.new(1, 0, 0), false)
		iron.attributes.OreType = "Iron"
		local unready = f.ore("unready", center + Vector3.new(2, 0, 0), false)
		unready.attributes.WorldBandReady = false
		local depleted = f.ore("depleted", center + Vector3.new(3, 0, 0), false)
		depleted.attributes.Stage = "Depleted"
		local mined = recordMining(f)
		f.command("DeliverCoal")
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and #mined == 1 and mined[1] == eligible,
			"iron, unready and depleted nodes are never mined"
		)
	end
	for _, nearerFirst in { true, false } do
		-- Capture (0, 2, 4), carrier at the origin: one node is nearer the capture, the other
		-- nearer the carrier, so the choice shows distance is measured from the capture.
		local f = coalFixture(0)
		local nearer: any
		if nearerFirst then
			nearer = f.ore("nearCapture", Vector3.new(0, 2, 24), false)
			f.ore("nearCarrier", Vector3.new(0, 2, -18), false)
		else
			f.ore("nearCarrier", Vector3.new(0, 2, -18), false)
			nearer = f.ore("nearCapture", Vector3.new(0, 2, 24), false)
		end
		local mined = recordMining(f)
		f.command("DeliverCoal")
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and #mined == 1 and mined[1] == nearer,
			`ordinary node nearest the capture is mined (listed {if nearerFirst then "first" else "second"})`
		)
	end
	do
		-- After a Cooldown on A, A's stage break puts its replacement farther than B. Both are
		-- opening nodes, so only the NodeId lookup keeps the hook on A.
		local f = coalFixture(0)
		local center = f.capture.Position
		local a = f.ore("A", center + Vector3.new(10, 0, 0), true)
		f.ore("B", center + Vector3.new(20, 0, 0), true)
		local mined: { any } = {}
		f.onMine = function(_player: any, ore: any): (boolean, string, any)
			table.insert(mined, ore)
			if #mined == 1 then
				return false, "Cooldown", nil
			end
			f.coal()
			return true, "None", ore
		end
		f.command("DeliverCoal")
		f.step(0)
		a.Parent = nil
		local replacement = f.ore("A", center + Vector3.new(30, 0, 0), true)
		replacement.attributes.Stage = "Medium"
		f.step(10)
		expect(
			f.attrs.StudioDebugStatus == "Done" and #mined == 2 and mined[1] == a and mined[2] == replacement,
			"mining follows the NodeId to a replacement farther than another opening node"
		)
	end
	local gap = GameConfig.STUDIO_TEST.DEBUG_HOOK.COAL_PIECE_GAP_SECONDS
	do
		local f = coalFixture(1)
		f.command("DeliverCoal")
		f.step(GameConfig.CRAFTING.GRINDER.PROCESS_SECONDS)
		expect(#f.items == 0 and f.processing == nil, "the only piece has finished processing")
		f.step(gap / 2)
		expect(
			f.attrs.StudioDebugStatus == "Running" and string.find(f.attrs.StudioDebugDetail, ":Gap", 1, true) ~= nil,
			"the last piece still waits the configured gap"
		)
		f.step(gap)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Delivered=1",
			"Done follows the last piece's gap"
		)
	end
	do
		local max = GameConfig.STUDIO_TEST.DEBUG_HOOK.MAX_COAL_PIECES
		local f = coalFixture(max)
		f.command(`DeliverCoal:{max}`)
		expect(f.attrs.StudioDebugStatus == "Running", "the configured piece cap itself is accepted")
		f.step(max * (GameConfig.CRAFTING.GRINDER.PROCESS_SECONDS + gap + 1))
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == `Delivered={max}` and f.pickups == max,
			"a job at the cap delivers every piece"
		)
	end
	do
		local f = coalFixture(1)
		f.noCapture = true
		f.command("DeliverCoal")
		f.step(1)
		expect(
			f.attrs.StudioDebugStatus == "Running"
				and string.find(f.attrs.StudioDebugDetail, "WaitingForGrinderCapture", 1, true) ~= nil
				and f.pickups == nil,
			"a missing grinder capture is a Running wait"
		)
		f.noCapture = false
		f.step(10)
		expect(f.attrs.StudioDebugStatus == "Done" and f.pickups == 1, "delivery resumes once the capture exists")
	end
	do
		local f = coalFixture(1)
		f.players[1].alive = false
		f.command("DeliverCoal")
		f.step(timeout - 1)
		expect(
			f.attrs.StudioDebugStatus == "Running"
				and string.find(f.attrs.StudioDebugDetail, "CoalBlocked:NoEligibleParticipant", 1, true) ~= nil
				and f.pickups == nil,
			"no eligible participant is a Running wait"
		)
		f.step(2)
		expect(
			f.attrs.StudioDebugStatus == "Failed"
				and string.find(f.attrs.StudioDebugDetail, "Timeout", 1, true) ~= nil
				and string.find(f.attrs.StudioDebugDetail, "NoEligibleParticipant", 1, true) ~= nil,
			"no eligible participant fails after the phase timeout"
		)
	end
	do
		local f = fixture()
		f.studio = false
		local before = f.connections
		-- Live servers track only the run lifecycle and First Contact's outcome, for dev panel jobs.
		expect(f.hook.Init() == false and f.connections == before + 2, "live Init adds only the lifecycle listeners")
		expect(
			f.attrs.StudioDebugCommand == nil
				and f.attrs.StudioDebugStatus == nil
				and f.attrs.StudioDebugDetail == nil
				and f.attrs.StudioDebugRevision == nil,
			"live Init writes no debug attributes"
		)
		expect(f.modules.DayCycle.StudioEndDayNow() == false, "live EndDay gated")
		expect(f.modules.DayCycle.StudioSetDayBeforeBoundary(19) == false, "live day setter gated")
		local panelPlayer = f.participant()
		local accepted, reason = f.hook.SubmitCommand("DrainShield", panelPlayer, function() end)
		expect(not accepted and reason == "Gate:StudioFastModeOff", "a live panel command needs a dev run")
	end
	do
		-- A live dev run: the panel's sender is the one acted on, and the outcome comes back.
		local f = fixture()
		f.studio = false
		f.devRun = true
		f.hook.Init()
		local first = f.participant()
		local sender = f.participant()
		sender.Parent = f.services.Players
		local repairedBy: any = nil
		f.modules.ShieldGenerator.RepairGenerator = function(player: any, seconds: number): number
			repairedBy = player
			expect(seconds == 600, "the panel's repair seconds arrive")
			return 40
		end
		f.modules.ShieldGenerator.GetHealth = function(): number
			return 100
		end
		f.modules.ShieldGenerator.IsCritical = function(): boolean
			return false
		end
		local finished: { ok: boolean, detail: string }? = nil
		local accepted = f.hook.SubmitCommand("RepairGenerator:600", sender, function(ok: boolean, detail: string)
			finished = { ok = ok, detail = detail }
		end)
		expect(accepted and f.hook.IsBusy(), "a dev run accepts the panel's command outside Studio")
		f.step(0)
		expect(repairedBy == sender and repairedBy ~= first, "the panel's sender repairs, not the first player")
		expect(
			finished ~= nil and finished.ok and finished.detail == "Added=40:Health=100:Critical=false",
			"the outcome reaches the panel"
		)
		expect(not f.hook.IsBusy(), "the job is done")
		sender.alive = false
		repairedBy = nil
		f.hook.SubmitCommand("RepairGenerator:600", sender, function() end)
		f.step(0)
		expect(repairedBy == first, "a dead sender falls back to a living player")
		local rejected, why = f.hook.SubmitCommand("JumpToDay:1", sender, function() end)
		expect(not rejected and why == "DayOutOfRange", "the hook's own validation still applies")
	end
	do
		local f = fixture()
		f.attrs.StudioDebugCommand = "EndDay"
		f.attrs.StudioFastMode = false
		expect(
			f.hook.Init() == false and f.attrs.StudioDebugCommand == "" and f.attrs.StudioDebugStatus == "Idle",
			"stale command cleared, disabled Init"
		)
		f.command("EndDay")
		expect(
			f.attrs.StudioDebugStatus == "Rejected" and f.attrs.StudioDebugRevision == 1,
			"disabled request rejected with revision"
		)
		f.world:SetAttribute("StudioFastMode", true)
		f.command("JumpToDay:abc")
		expect(f.attrs.StudioDebugStatus == "Rejected" and f.attrs.StudioDebugRevision == 2, "bad request revision")
		f.command(`StartRaid:{#GameConfig.RAIDS.SCHEDULE + 1}`)
		expect(f.attrs.StudioDebugDetail == "RaidIndexOutOfRange", "raid upper bound")
		f.active = false
		f.command("SkipOpening")
		expect(f.attrs.StudioDebugDetail == "RunNotActive", "waiting run rejected")
	end
	for _, rescueCount in { 0, 2 } do
		local f = fixture()
		f.rescues = rescueCount
		f.hook.Init()
		f.command("JumpToDay:20")
		f.step(0)
		expect(f.attrs.CurrentDay == 1 and #f.publishedDays == 0, "intermediate day not published")
		expect(f.syncedDay == 19 - rescueCount, "cadence uses rescue-adjusted previous day")
		f.env.task.spawn(f.modules.DayCycle.Start)
		f.step(1)
		expect(f.attrs.CurrentDay == 20 and #f.publishedDays == 1, "exactly one published target day")
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Day=20",
			"day completion records target"
		)
		expect(f.attrs.DayTimeRemaining >= GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS - 1, "next day full length")
	end
	do
		local f = fixture()
		f.now += GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS + 5
		f.hook.Init()
		f.command("EndDay")
		f.step(0)
		f.env.task.spawn(f.modules.DayCycle.Start)
		f.step(1)
		expect(f.attrs.CurrentDay == 2, "overdue timer ends exactly one day")
		f.command("EndDay")
		expect(f.attrs.StudioDebugDetail == "BannerShowing", "active day banner rejected")
		f.busy = true
		f.command("JumpToDay:20")
		expect(f.attrs.StudioDebugDetail == "BannerShowing", "banner still protected while a raid is busy")
		f.step(f.modules.DayTransitionRules.GetDuration(1, 2) + 1)
		f.command("StartRaid")
		expect(f.attrs.StudioDebugDetail == "RaidBusy", "StartRaid rejected while a raid runs or waits")
		local publishedBefore = #f.publishedDays
		f.command("JumpToDay:20")
		local jumpRevision = f.attrs.StudioDebugRevision
		expect(f.attrs.StudioDebugStatus == "Running", "JumpToDay accepted while a raid runs or waits")
		f.command("EndDay")
		expect(
			f.attrs.StudioDebugDetail == "Busy" and f.attrs.StudioDebugRevision == jumpRevision + 1,
			"second command during the jump is Busy"
		)
		f.step(2)
		expect(
			f.attrs.CurrentDay == 20 and #f.publishedDays == publishedBefore + 1,
			"busy-raid jump crosses one real boundary"
		)
		expect(
			f.attrs.StudioDebugStatus == "Done"
				and f.attrs.StudioDebugRevision == jumpRevision + 2
				and f.attrs.StudioDebugDetail == `Job{jumpRevision}:Day=20`,
			`superseded Done lands under a newer revision: {f.attrs.StudioDebugDetail}`
		)
		f.step(f.modules.DayTransitionRules.GetDuration(19, 20) + 1)
		f.command("EndDay")
		f.step(2)
		expect(
			f.attrs.CurrentDay == 21 and f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "Day=21",
			"EndDay accepted while a raid runs or waits"
		)
	end
	for _, verb in { "EndDay", "JumpToDay:20" } do
		local f = fixture()
		f.hook.Init()
		f.command(verb)
		f.step(0)
		-- A rescue delivered after acceptance but before DayCycle's next tick enlarges the one boundary.
		f.rescues = 1
		f.env.task.spawn(f.modules.DayCycle.Start)
		f.step(1)
		local detail = f.attrs.StudioDebugDetail
		if verb == "EndDay" then
			expect(
				f.attrs.CurrentDay == 3
					and #f.publishedDays == 1
					and f.attrs.StudioDebugStatus == "Done"
					and detail == "Day=3",
				`EndDay reports the real boundary, rescue bonus included: {detail}`
			)
		else
			expect(
				f.attrs.CurrentDay == 21
					and f.attrs.StudioDebugStatus == "Failed"
					and detail == "DayOvershoot:RescueDuringBoundary:Expected=20:Actual=21",
				`JumpToDay overshoot names the rescue window: {detail}`
			)
		end
	end
	do
		local f = fixture()
		f.hook.Init()
		f.command("JumpToDay:20")
		f.step(0)
		f.modules.DayCycle.CurrentDay = 25
		f.step(1)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "DayOvershoot:Expected=20:Actual=25",
			`overshoot without a rescue keeps the plain detail: {f.attrs.StudioDebugDetail}`
		)
	end
	for _, cancellationKind in { "off", "off-on", "ended", "restart", "skipped-restart", "timeout" } do
		local f = fixture()
		f.phase = "Blackout"
		f.phaseRevision = 1
		f.hook.Init()
		f.command("SkipOpening")
		f.step(0)
		if cancellationKind == "off" or cancellationKind == "off-on" then
			f.world:SetAttribute("StudioFastMode", false)
			if cancellationKind == "off-on" then
				f.world:SetAttribute("StudioFastMode", true)
			end
		elseif cancellationKind == "ended" then
			f.active = false
			f.stateSignal:Fire("Lost")
		elseif cancellationKind == "restart" then
			f.phaseRevision += 1
		elseif cancellationKind == "skipped-restart" then
			f.phase = "FirstContact"
			f.phaseRevision += 8
		end
		f.step(if cancellationKind == "timeout" then GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS else 1)
		expect(f.attrs.StudioDebugStatus == "Failed", `cancellation {cancellationKind}`)
	end
	for _, supersededBy in { "Busy", "Gate" } do
		local f = fixture()
		f.phase = "Blackout"
		f.phaseRevision = 1
		f.hook.Init()
		f.command("SkipOpening")
		f.step(0)
		if supersededBy == "Gate" then
			f.world:SetAttribute("StudioFastMode", false)
		end
		f.command("EndDay")
		local expectedDetail = if supersededBy == "Busy" then "Busy" else "Gate:StudioFastModeOff"
		expect(
			f.attrs.StudioDebugStatus == "Rejected"
				and f.attrs.StudioDebugDetail == expectedDetail
				and f.attrs.StudioDebugRevision == 2,
			`{supersededBy} response gets own revision`
		)
		if supersededBy == "Busy" then
			f.step(1)
			expect(
				f.attrs.StudioDebugDetail == "Busy" and f.attrs.StudioDebugRevision == 2,
				"older job progress cannot replace the busy result"
			)
			f.active = false
		end
		f.step(1)
		local detail = f.attrs.StudioDebugDetail
		expect(
			f.attrs.StudioDebugStatus == "Failed"
				and f.attrs.StudioDebugRevision == 3
				and string.sub(detail, 1, #"Job1:") == "Job1:",
			`superseded job's Failed result lands after {supersededBy}: {detail}`
		)
	end
	do
		local f = fixture()
		f.phase = "RestoreGenerator"
		f.phaseRevision = 4
		f.hook.Init()
		f.raidSignal:Fire("FirstContact", 1, "Cleared")
		f.command("SkipOpening:RestoreGenerator")
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Done" and f.pickups == nil, "stop before carry")
		f.participant()
		f.item("OpeningRequiredFuel")
		f.item("OpeningRequiredFuel")
		f.command("SkipOpening")
		f.step(1)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.pickups == 1 and f.level == 1,
			`one pickup/release completes opening: {f.attrs.StudioDebugDetail}`
		)
	end
	do
		local f = fixture()
		f.phase = "CollectPickaxes"
		f.phaseRevision = 2
		f.hook.Init()
		f.command("SkipOpening")
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Running", "no participant yet retries")
		f.participant()
		f.item("OpeningStarterPickaxe")
		f.step(1)
		expect(f.groundPickup == true and #f.items == 0, "real ground pickup consumes item")
		local function enemy(source: string): any
			local e: any = { alive = true }
			e.GetAttribute = function(): string
				return source
			end
			e.IsA = function(): boolean
				return true
			end
			e.FindFirstChildOfClass = function(): any
				return { Health = 45 }
			end
			table.insert(f.enemies, e)
			return e
		end
		local unrelated = enemy("POI/test")
		enemy("Raid/FirstContact/Wave/1")
		f.step(1)
		enemy("Raid/FirstContact/Wave/2")
		f.step(1)
		expect(f.kills == 2 and unrelated.alive, "all opening waves only")
		expect(f.hitObserved and f.combatObserved, "accepted hit and combat observations")
		f.raidSignal:Fire("FirstContact", 1, "Aborted")
		f.step(1)
		expect(
			f.attrs.StudioDebugStatus == "Running" and f.attrs.StudioDebugDetail == "WaitingForFirstContactRetry",
			"aborted attempt waits for the opening retry"
		)
		enemy("Raid/FirstContact/Wave/1")
		f.step(1)
		expect(f.kills == 3 and f.attrs.StudioDebugStatus == "Running", "retry hostiles are cleared too")
		-- Retry limit reached: the opening advances without a clear.
		f.phase = "RestoreGenerator"
		f.phaseRevision += 1
		f.step(1)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "FirstContact:ClearNotObserved",
			"fallback after an abort is not a skip"
		)
	end
	do
		local f = fixture()
		f.phase = "FirstContact"
		f.phaseRevision = 3
		f.participant()
		f.hook.Init()
		-- Aborted before the command arrived (manual attempt or earlier failed skip).
		f.raidSignal:Fire("FirstContact", 1, "Aborted")
		f.command("SkipOpening:RestoreGenerator")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Running" and f.attrs.StudioDebugDetail == "WaitingForFirstContactRetry",
			"stale abort does not fail a new skip"
		)
		table.insert(f.enemies, {
			alive = true,
			GetAttribute = function(): string
				return "Raid/FirstContact/Wave/1"
			end,
			IsA = function(): boolean
				return true
			end,
			FindFirstChildOfClass = function(): any
				return { Health = 45 }
			end,
		})
		f.step(1)
		expect(f.kills == 1, "live retry hostiles damaged")
		f.raidSignal:Fire("FirstContact", 1, "Cleared")
		f.step(1)
		expect(f.attrs.StudioDebugDetail == "Cinematic", "retry clear observed")
		f.phase = "RestoreGenerator"
		f.phaseRevision += 1
		f.step(1)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.attrs.StudioDebugDetail == "RestoreGenerator:FuelUntouched",
			"skip succeeds through the retry"
		)
	end
	for _, state in { "Cinematic", "Dropping", "Active" } do
		local f = fixture()
		f.raidStateAtStart = state
		f.hook.Init()
		f.command("StartRaid")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Done" and f.busy and f.attrs.RaidWave == 1,
			`raid command completes on landing {state} publication; raid continues`
		)
	end
	do
		local f = fixture()
		f.phase = "Blackout"
		f.phaseRevision = 1
		f.hook.Init()
		f.command("SkipOpening")
		f.step(GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS - 1)
		f.phase = "CollectPickaxes"
		f.phaseRevision = 2
		f.step(GameConfig.STUDIO_TEST.DEBUG_HOOK.PHASE_TIMEOUT_SECONDS - 1)
		expect(f.attrs.StudioDebugStatus == "Running", "each new phase gets its own timeout")
		f.step(2)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and string.find(f.attrs.StudioDebugDetail, "CollectPickaxes") ~= nil,
			"timeout names the stalled phase"
		)
	end
	do
		local f = fixture()
		f.hook.Init()
		f.attrs.OpeningDayOneStartedAt = f.now
		f.command("EndDay")
		expect(f.attrs.StudioDebugDetail == "BannerShowing", "day one banner protected without transition deadline")
		f.attrs.OpeningDayOneStartedAt = 1
		f.cinematic = true
		f.command("StartRaid")
		expect(f.attrs.StudioDebugDetail == "Cinematic", "unrelated cinematic protected")
	end
	do
		local f = fixture()
		f.phase = "FirstContact"
		f.phaseRevision = 3
		f.damageRefused = true
		f.participant()
		table.insert(f.enemies, {
			alive = true,
			GetAttribute = function(): string
				return "Raid/FirstContact/Wave/1"
			end,
			IsA = function(): boolean
				return true
			end,
			FindFirstChildOfClass = function(): any
				return { Health = 45 }
			end,
		})
		f.hook.Init()
		f.command("SkipOpening")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and string.find(f.attrs.StudioDebugDetail, "DamageNotApplied") ~= nil,
			"forcefield or refused damage is a visible failure"
		)
	end
	do
		local f = fixture()
		f.phase = "RestoreGenerator"
		f.phaseRevision = 4
		f.participant()
		f.item("OpeningRequiredFuel")
		f.pickupThrows = true
		f.hook.Init()
		f.raidSignal:Fire("FirstContact", 1, "Cleared")
		f.command("SkipOpening")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.dragged == nil,
			"pickup exception releases only the owned corpse"
		)
	end
	do
		local f = fixture()
		f.phase = "RestoreGenerator"
		f.phaseRevision = 4
		f.hook.Init()
		f.command("SkipOpening")
		f.step(0)
		expect(
			f.attrs.StudioDebugStatus == "Failed" and f.attrs.StudioDebugDetail == "FirstContact:ClearNotObserved",
			"fallback opening completion is not a real raid clearance"
		)
	end
	do
		local f = fixture()
		f.hook.Init()
		expect(f.modules.DayCycle.StudioSetDayBeforeBoundary(99) == false, "day setter cannot prepare a win")
		for _, day in { 0 / 0, math.huge, -math.huge, 0, 1.5 } do
			expect(f.modules.DayCycle.StudioSetDayBeforeBoundary(day) == false, "day setter validates direct callers")
		end
		f.modules.DayCycle.CurrentDay = 99
		f.command("EndDay")
		f.step(0)
		f.env.task.spawn(f.modules.DayCycle.Start)
		f.step(1)
		expect(
			f.attrs.CurrentDay == 100 and not f.active and f.attrs.StudioDebugStatus == "Failed",
			"winning boundary preserves win and run-end cancellation"
		)
		expect(f.attrs[GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE] == 0, "the win leaves no day counting down")
	end
	do
		-- DayEndsAt, the server time the day ends, which the HUD clock counts down to.
		local f = fixture()
		local key = GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE
		local length = GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS
		local floor = GameConfig.RUN.DAY_BOUNDARY_MIN_WAIT_SECONDS
		-- fixture() completes the opening at now = 10.
		local dayEnd = 10 + length
		expect(f.attrs[key] == dayEnd, "CompleteOpening publishes the day's end")
		local writes = 0
		f.world:GetAttributeChangedSignal(key):Connect(function(): ()
			writes += 1
		end)
		-- The synced server clock wobbles against os.clock, so each tick's end time differs a little.
		local reads = 0
		f.world.GetServerTimeNow = function(): number
			reads += 1
			return f.now + (reads % 2) * 0.01
		end
		f.env.task.spawn(f.modules.DayCycle.Start)
		f.step(dayEnd - 1 - f.now)
		expect(writes == 0 and f.attrs.CurrentDay == 1, "ticks within a day don't rewrite it")
		f.step(1 + floor)
		expect(f.attrs.CurrentDay == 2, "the loop wakes on the boundary, not up to a tick later")
		expect(writes == 1 and math.abs(f.attrs[key] - (dayEnd + length)) <= 0.01, "a boundary moves it a day")
		f.step(length * 0.5)
		expect(f.modules.DayCycle.StudioEndDayNow(), "EndDay accepted")
		f.step(1)
		expect(f.attrs.CurrentDay == 3, "EndDay ends the day")
		expect(math.abs(f.attrs[key] - (f.now + length)) <= 1, "EndDay restarts the end time")
		f.modules.RunState.EndRun("Lost")
		expect(f.attrs[key] == 0, "a lost run leaves no day counting down")
	end
	do
		local f = fixture()
		local source = sources.RaidDirector
		local function section(from: string, to: string): string
			local start = assert(string.find(source, from, 1, true))
			local finish = assert(string.find(source, to, start, true))
			return string.sub(source, start, finish - 1)
		end
		local env: any = setmetatable({
			RaidDirector = {},
			GameConfig = GameConfig,
			raidDefinitions = GameConfig.RAIDS.SCHEDULE,
			initialized = true,
			raidTaskRunning = false,
			pendingRaid = nil,
			normalCyclesCompleted = 4,
			recurringRaidsScheduled = 2,
			studioRaidsStarted = 0,
			-- The real isFinite/isStudioFastMode section runs against these, so the live gate is tested.
			DevAccess = f.modules.DevAccess,
			RunService = {
				IsStudio = function(): boolean
					return f.studio
				end,
			},
			Workspace = f.world,
			RunState = f.modules.RunState,
			RunModeRules = f.modules.RunModeRules,
			DayCycle = f.modules.DayCycle,
			-- The cadence sync republishes the raid outlook.
			CONFIG = GameConfig.RAIDS,
			RaidCadenceRules = {
				ChangesUntilNextRaid = function(): number?
					return nil
				end,
			},
			RaidScheduleRules = {
				NextRaidDay = function(): number?
					return nil
				end,
			},
			RescueSystem = {
				GetDeliveredCount = function(): number
					return 0
				end,
			},
		}, { __index = getfenv() })
		env.startRaid = function(definition: any): ()
			env.startedRaid = definition
			env.raidTaskRunning = true
		end
		local chunk = assert(
			loadstring(
				section("local function isFinite(", "local function getWarningSeconds(")
					.. section("local function getRecurringDifficulty(", "local function recordDayAdvance(")
					.. section("function RaidDirector.IsRaidBusy(", "local function getOpeningRaid(")
					.. "\nreturn RaidDirector"
			)
		)
		setfenv(chunk, env)
		local director = chunk()
		f.studio = false
		expect(director.StudioStartRaid() == false and director.StudioSyncCadence(1) == false, "raid APIs live gated")
		f.studio = true
		f.attrs.StudioFastMode = false
		expect(
			director.StudioStartRaid() == false and director.StudioSyncCadence(1) == false,
			"raid APIs fast-mode gated"
		)
		f.studio = false
		f.attrs.StudioFastMode = true
		f.devRun = true
		local devAccepted, devReason = director.StudioStartRaid(0 / 0)
		expect(not devAccepted and devReason ~= "Gate", "a live dev run passes the raid gate")
		f.devRun = false
		f.studio = true
		f.attrs.StudioFastMode = true
		for _, index in { 0 / 0, math.huge, -math.huge, -2, 1, 2.5, #GameConfig.RAIDS.SCHEDULE + 1 } do
			expect(director.StudioStartRaid(index) == false, "raid API validates direct index")
		end
		local accepted, firstId = director.StudioStartRaid(3)
		expect(
			accepted and env.startedRaid.number >= 2 and env.startedRaid.waves == GameConfig.RAIDS.SCHEDULE[3].waves,
			"raid uses validated tier and nonopening number"
		)
		expect(
			env.normalCyclesCompleted == 4 and env.recurringRaidsScheduled == 2,
			"manual raid preserves cadence and recurring ids"
		)
		expect(director.StudioStartRaid() == false, "hidden active task busy")
		env.raidTaskRunning = false
		local secondAccepted, secondId = director.StudioStartRaid(3)
		expect(secondAccepted and secondId ~= firstId, "repeated tier has unique banner id")
		env.raidTaskRunning = false
		local queued = {}
		env.pendingRaid = queued
		expect(director.StudioStartRaid() == false, "pending queue busy")
		expect(
			director.StudioSyncCadence(1) and env.normalCyclesCompleted == 0 and env.pendingRaid == queued,
			"cadence sync allowed with a queued raid, queue untouched"
		)
		env.raidTaskRunning = true
		env.normalCyclesCompleted = 4
		expect(
			director.StudioSyncCadence(1) and env.normalCyclesCompleted == 0 and env.raidTaskRunning,
			"cadence sync allowed while a raid runs"
		)
		env.raidTaskRunning = false
		env.pendingRaid = nil
		f.modules.DayCycle.StudioSetDayBeforeBoundary(19)
		expect(director.StudioSyncCadence(20) == false, "cadence must match silent module day")
		expect(
			director.StudioSyncCadence(19) and env.normalCyclesCompleted == 18 and env.recurringRaidsScheduled == 2,
			"cadence sync preserves recurring sequence"
		)
	end
	return table.freeze({ casesTested = cases })
end

return table.freeze(Tests)
