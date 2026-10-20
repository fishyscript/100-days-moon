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
		{ "JumpToDay:0", "JumpToDay:1", "JumpToDay:100", "JumpToDay:999", "StartRaid:0", "StartRaid:1", "StartRaid:9" }
	do
		local parsed = Rules.Parse(raw, limit)
		expect(parsed ~= nil and Rules.Validate(parsed, context) ~= nil, `range {raw}`)
	end
	local invalidArguments: { any } = { 0 / 0, math.huge, -math.huge, 1.5, -2, "20", true }
	for _, verb in { "JumpToDay", "StartRaid" } do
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
		f.modules.StudioDebugCommandRules = Rules
		f.modules.DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
		f.modules.UpgradeCatalog = {
			GetStartingPickaxeItemType = function(): string
				return "Pickaxe"
			end,
		}
		f.modules.RunState = {
			IsActive = function(): boolean
				return f.active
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
				return CFrame.new()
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
				f.attrs.RaidState = "Cinematic"
				return true, "StudioRaid_test"
			end,
		}
		f.modules.ShieldGenerator = {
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
		f.modules.WorldItemSystem = {
			GetWorldItemsContainer = function(): any
				return {
					GetChildren = function(): any
						return f.items
					end,
				}
			end,
			ResolveItemHandle = function(item: any): any
				return item
			end,
			GetDraggedItem = function(_player: any): any
				return f.dragged
			end,
			SetItemCFrame = function(item: any, _cf: any): boolean
				f.moved = item
				return true
			end,
			TryBeginDrag = function(player: any, item: any): (boolean, number, number)
				expect(player.alive and item.attributes.Revision == 0, "real pickup starts with revision zero")
				f.dragged = item
				item.attributes.Revision = 1
				f.pickupTime = f.now
				f.pickups = (f.pickups or 0) + 1
				if f.pickupThrows then
					error("PickupObservationError")
				end
				return true, 1, 0
			end,
			EndDrag = function(_player: any, itemRevision: number, _position: any): ()
				expect(
					f.dragged ~= nil and itemRevision == 1 and f.pickupTime == f.now,
					"release has real pickup revision and no yield"
				)
				f.dragged = nil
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
		local services: any = {
			ReplicatedStorage = node("ReplicatedStorage"),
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
				GetTagged = function(): any
					return f.enemies
				end,
			},
		}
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
				CFrame = CFrame.new(),
				IsA = function(_self: any, class: string): boolean
					return class == "BasePart"
				end,
			}
			local player = {
				alive = true,
				Character = {
					FindFirstChild = function(): any
						return root
					end,
					PivotTo = function(): () end,
				},
			}
			table.insert(f.players, player)
			return player
		end
		f.item = function(attribute: string): any
			local item: any =
				{ attributes = { [attribute] = true, State = "World", DragOwnerUserId = 0, Revision = 0 } }
			item.GetAttribute = function(_self: any, name: string): any
				return item.attributes[name]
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
		f.studio = false
		local before = f.connections
		expect(f.hook.Init() == false and f.connections == before, "live Init is inert")
		expect(
			f.attrs.StudioDebugCommand == nil
				and f.attrs.StudioDebugStatus == nil
				and f.attrs.StudioDebugDetail == nil
				and f.attrs.StudioDebugRevision == nil,
			"live Init writes no debug attributes"
		)
		expect(f.modules.DayCycle.StudioEndDayNow() == false, "live EndDay gated")
		expect(f.modules.DayCycle.StudioSetDayBeforeBoundary(19) == false, "live day setter gated")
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
		f.command("StartRaid:9")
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
	do
		local f = fixture()
		f.hook.Init()
		f.command("StartRaid")
		f.step(0)
		expect(f.attrs.StudioDebugStatus == "Done" and f.busy, "raid command done on cinematic, raid continues")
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
			RunService = {
				IsStudio = function(): boolean
					return f.studio
				end,
			},
			Workspace = f.world,
			RunState = f.modules.RunState,
			DayCycle = f.modules.DayCycle,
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
		f.attrs.StudioFastMode = true
		for _, index in { 0 / 0, math.huge, -math.huge, -2, 1, 2.5, 9 } do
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
