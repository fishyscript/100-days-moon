--!strict
local Tests = {}
function Tests.RunRuntime(sources: { [string]: string }): { casesTested: number }
	local host = getfenv()
	local loadModule = require
	local armVector = Vector3
	local function node(name: string): any
		return setmetatable({ Name = name }, {
			__index = function(_self: any, key: string): any
				return node(key)
			end,
		})
	end
	local Config = loadModule("GameConfig")
	local rules = loadModule("RaidLandingRules")
	local checks = 0
	local function expect(condition: boolean, label: string): ()
		assert(condition, label)
		checks += 1
	end

	local function fixture(options: any): any
		options = options or {}
		local now = options.now or 10
		local pending: { any }, events: { any }, warnings: { string }, handles: { any } = {}, {}, {}, {}
		local function recordEvent(name: string, payload: any): ()
			local event: { any } = { name, now, payload }
			table.insert(events, event)
		end
		local attributes: any = {
			RaidDropRevision = 1,
			RaidDropPosition = armVector.new(40, 3, 0),
			RaidDropAt = 12,
			RaidDropIntensity = 0.35,
			RaidDropKind = options.kind or "Landing",
			RaidDropFacing = options.facing or armVector.new(-1, 0, 0),
			RunState = "Active",
		}
		local characterRoot: any = if options.characterAt
			then {
				Position = options.characterAt,
				IsA = function(_: any, class: string): boolean
					return class == "BasePart"
				end,
			}
			else nil
		local playersDouble = {
			LocalPlayer = {
				Character = if characterRoot
					then {
						FindFirstChild = function(_: any, name: string): any
							return if name == "HumanoidRootPart" then characterRoot else nil
						end,
					}
					else nil,
			},
		}
		local workspaceDouble = {
			GetAttribute = function(_: any, name: string): any
				return attributes[name]
			end,
			GetServerTimeNow = function(): number
				return now
			end,
		}
		local template: any = {
			Archivable = options.archivable ~= false,
			IsA = function(_: any, class: string): boolean
				return class == (options.class or "Model")
			end,
			GetAttribute = function(): any
				return if options.impact == nil then 1.18 else options.impact
			end,
			GetFullName = function(): string
				return "Shared.Assets.VFX.RaidLanding"
			end,
		}
		local vfx = {
			FindFirstChild = function(_: any, name: string): any
				return if name == "RaidLanding" and not options.missing then template else nil
			end,
		}
		local assets = {
			FindFirstChild = function(_: any, name: string): any
				return if name == "VFX" then vfx else nil
			end,
		}
		local shared = setmetatable({
			FindFirstChild = function(_: any, name: string): any
				return if name == "Assets" then assets else nil
			end,
		}, {
			__index = function(_: any, name: string): any
				return node(name)
			end,
		})
		local overrides: any = {
			GameConfig = Config,
			RaidLandingRules = rules,
			GraphicsQuality = {},
			Network = {},
			SoundCues = {
				has = function(): boolean
					return false
				end,
			},
			CameraModeController = {
				AddCombatImpact = function(strength: number): ()
					recordEvent("kick", strength)
				end,
			},
			HelmetPostProcessingController = {
				PulseInterference = function(strength: number): ()
					recordEvent("interference", strength)
				end,
			},
			VFXEmit = {
				play = function(actualTemplate: any, frame: any, settings: any): any
					if options.playError then
						error("authored template failed")
					end
					expect(actualTemplate == template, "wrong landing template")
					recordEvent("landing", frame)
					local handle = { finished = false, stops = 0 }
					function handle.stop(self: { stops: number, finished: boolean }): ()
						self.stops += 1
						self.finished = true
						settings.onDone()
					end
					table.insert(handles, handle)
					if options.immediateFinish then
						handle:stop()
					end
					return handle
				end,
			},
		}
		local source = sources.RaidPresentationController:gsub(
			"return RaidPresentationController%s*$",
			[[
                playSpatialDropSound = function() record("sound") end
        sweepLighting = function() record("lighting") end
        return {
            reconcile = reconcileDrop,
            nest = reconcileNestArrival,
            nestTracked = function() local count=0; for _ in activeNestLandingHandles do count+=1 end; return count end,
            cleanup = destroyTrackedDropRoots,
            runChanged = handleRunStateChanged,
            setSnapshot = function(s) currentSnapshot = s end,
            tracked = function() local count=0; for _ in activeLandingHandles do count+=1 end; return count end,
        }
    ]]
		)
		local chunk = assert(loadstring(source, "RaidPresentationController"))
		local env: { [string]: any } = {
			game = {
				GetService = function(_: any, service: string): any
					if service == "Workspace" then
						return workspaceDouble
					end
					if service == "ReplicatedStorage" then
						return { Shared = shared }
					end
					if service == "Players" then
						return playersDouble
					end
					return node(service)
				end,
			},
			script = node("Controller"),
			require = function(ref: any): any
				return overrides[ref.Name] or loadModule(ref)
			end,
			task = {
				delay = function(delay: number, callback: () -> ()): ()
					table.insert(pending, { at = now + delay, callback = callback })
				end,
			},
			warn = function(message: string): ()
				table.insert(warnings, message)
			end,
			typeof = function(v: any): string
				return if type(v) == "table" and rawget(v, "__type") then v.__type else host.typeof(v)
			end,
			Vector3 = armVector,
			CFrame = {
				lookAt = function(position: Vector3, target: Vector3): any
					return { position = position, target = target }
				end,
			},
			record = function(event: string): ()
				recordEvent(event, nil)
			end,
		}
		setmetatable(env, { __index = host })
		setfenv(chunk, env :: any)
		local controller = chunk()
		local snapshot: any =
			{ id = "raid1", wave = 1, state = options.state or "Dropping", presentationId = "RaidDrop" }
		controller.setSnapshot(snapshot)
		local function advance(time: number, hitch: boolean?): ()
			while #pending > 0 do
				table.sort(pending, function(a: any, b: any): boolean
					return a.at < b.at
				end)
				if pending[1].at > time then
					break
				end
				local job = table.remove(pending, 1)
				now = if hitch then time else math.max(now, job.at)
				job.callback()
			end
			now = time
		end
		local function count(event: string): number
			local n = 0
			for _, entry in events do
				if entry[1] == event then
					n += 1
				end
			end
			return n
		end
		local function find(event: string): any
			for _, entry in events do
				if entry[1] == event then
					return entry
				end
			end
			return nil
		end
		return {
			c = controller,
			attributes = attributes,
			snapshot = snapshot,
			advance = advance,
			count = count,
			find = find,
			warnings = warnings,
			handles = handles,
		}
	end

	do
		local f = fixture(nil)
		f.c.reconcile()
		f.c.reconcile()
		f.advance(10.81)
		expect(f.count("landing") == 0, "landing started early")
		f.advance(10.82)
		expect(f.count("landing") == 1, "landing start or revision deduplication failed")
		expect(f.count("sound") == 0, "impact fired during run-up")
		expect(f.c.tracked() == 1, "live handle not tracked")
		local pose: any = f.find("landing")[3]
		expect(pose.position.X == 40 and pose.target.X == 39, "landing did not face camp")
		f.advance(12)
		expect(f.count("group") == 0 and f.count("sound") == 1, "landing cloned group FX or missed sound")
		expect(f.find("sound")[2] == 12 and f.find("kick")[2] == 12, "impact did not match dropAt")
		expect(
			f.find("kick")[3] == 0.6 and f.count("interference") == 1 and f.count("lighting") == 1,
			"landing impact cues changed"
		)
		f.handles[1]:stop()
		expect(f.c.tracked() == 0, "onDone did not untrack handle")
		f.c.cleanup()
		expect(f.handles[1].stops == 1, "finished handle was retained")
	end

	local invalidCases: { { [string]: any } } = {
		{ kind = "Group" },
		{ missing = true },
		{ archivable = false },
		{ class = "Folder" },
		{ impact = false },
		{ impact = 0 },
		{ impact = math.huge },
		{ facing = armVector.zero },
		{ kind = "Invalid" },
		{ now = 11 },
		{ playError = true },
	}
	for _, options in invalidCases do
		local f = fixture(options)
		f.c.reconcile()
		f.advance(12)
		expect(f.count("landing") == 0 and f.count("sound") == 1, "invalid or late landing did not fall back")
		expect(math.abs(f.find("kick")[3] - 0.6) < 1e-6, "ordinary camera strength changed")
		if options.now or options.kind == "Group" then
			expect(#f.warnings == 0, "late landing or ordinary group warned")
		else
			expect(#f.warnings == 1, "invalid landing must warn once")
			f.attributes.RaidDropRevision = 2
			f.attributes.RaidDropAt = 14
			f.c.reconcile()
			f.advance(14)
			expect(#f.warnings == 1, "invalid landing warning repeated")
		end
	end

	do
		local f = fixture({ now = 10.85 })
		f.c.reconcile()
		f.advance(10.85)
		expect(f.count("landing") == 1, "within-tolerance landing skipped")
		f.c.cleanup()
		expect(f.handles[1].finished and f.c.tracked() == 0, "cleanup did not stop landing")
	end
	do
		local f = fixture({ now = 12.26 })
		f.c.reconcile()
		f.advance(13)
		expect(f.count("group") == 0 and f.count("landing") == 0, "existing impact lateness cutoff changed")
	end
	do
		local f = fixture(nil)
		f.c.reconcile()
		f.advance(12, true)
		expect(
			f.count("landing") == 0 and f.count("sound") == 1 and #f.warnings == 0,
			"scheduler hitch must fall back silently"
		)
	end
	local changes: { { any } } =
		{ { "id", "newraid" }, { "wave", 2 }, { "state", "Idle" }, { "state", "Cleared" }, { "state", "Aborted" } }
	for _, change in changes do
		local f = fixture(nil)
		f.c.reconcile()
		f.snapshot[change[1]] = change[2]
		f.advance(12)
		expect(f.count("landing") == 0 and f.count("sound") == 0, "stale raid/wave/state scheduled work ran")
	end
	for _, state in { "Won", "Lost" } do
		local f = fixture(nil)
		f.c.reconcile()
		f.advance(10.82)
		f.attributes.RunState = state
		f.c.runChanged()
		f.advance(12)
		expect(
			f.handles[1].finished and f.c.tracked() == 0 and f.count("sound") == 0,
			"run cancellation did not stop/cancel landing"
		)
		local before = fixture(nil)
		before.c.reconcile()
		before.attributes.RunState = state
		before.c.runChanged()
		before.advance(12)
		expect(before.count("landing") == 0 and before.count("sound") == 0, "run cancellation before start failed")
		local after = fixture(nil)
		after.attributes.RunState = state
		after.c.runChanged()
		after.c.reconcile()
		after.advance(12)
		expect(
			after.count("landing") == 0 and after.count("sound") == 0,
			"drop revision arriving after run cancellation revived presentation"
		)
	end
	do
		local f = fixture({ immediateFinish = true })
		f.c.reconcile()
		f.advance(10.82)
		expect(f.c.tracked() == 0, "synchronously finished handle leaked")
	end
	for _, state in { "Cinematic", "Dropping", "Active" } do
		local f = fixture({ state = state })
		f.c.reconcile()
		f.advance(10.82)
		expect(f.count("landing") == 1, `landing starts in {state}`)
		f.advance(12)
		expect(f.count("sound") == 1, `impact plays in {state}`)
	end
	do
		local f = fixture({ state = "Cinematic" })
		f.c.reconcile()
		f.advance(10.82)
		f.advance(12)
		f.snapshot.state = "Dropping"
		f.advance(14)
		expect(
			f.count("landing") == 1 and f.count("sound") == 1,
			"cinematic-to-dropping transition preserves one landing"
		)
	end

	-- The Alien Nest's reinforcement landings (NestArrival): any raid state, no camera kick or
	-- interference, the lighting sweep only within NEST.ARRIVAL.LIGHTING_RADIUS_STUDS.
	local NEST_ARRIVAL = Config.NEST.ARRIVAL
	local function nestFixture(options: any): any
		local f = fixture(options)
		f.attributes[NEST_ARRIVAL.REVISION_ATTRIBUTE] = 1
		f.attributes[NEST_ARRIVAL.POSITION_ATTRIBUTE] = armVector.new(100, 1, 0)
		f.attributes[NEST_ARRIVAL.AT_ATTRIBUTE] = 12
		f.attributes[NEST_ARRIVAL.FACING_ATTRIBUTE] = armVector.new(-1, 0, 0)
		return f
	end
	do
		local f = nestFixture({ state = "Idle", characterAt = armVector.new(110, 3, 0) })
		f.c.nest()
		f.c.nest()
		f.advance(10.81)
		expect(f.count("landing") == 0, "nest landing started early")
		f.advance(10.82)
		expect(f.count("landing") == 1 and f.c.nestTracked() == 1, "nest landing plays once outside a raid")
		local pose: any = f.find("landing")[3]
		expect(pose.position.X == 100 and pose.target.X == 99, "nest landing faces the core")
		f.advance(12)
		expect(f.find("sound") ~= nil and f.find("sound")[2] == 12, "nest landing sound at the drop time")
		expect(f.count("kick") == 0 and f.count("interference") == 0, "no camera kick or interference")
		expect(f.count("lighting") == 1, "the lighting sweep for a player close by")
		f.handles[1]:stop()
		expect(f.c.nestTracked() == 0, "a finished nest landing is untracked")
	end
	do
		local far = nestFixture({
			state = "Idle",
			characterAt = armVector.new(100 + NEST_ARRIVAL.LIGHTING_RADIUS_STUDS + 5, 3, 0),
		})
		far.c.nest()
		far.advance(12)
		expect(far.count("sound") == 1 and far.count("lighting") == 0, "no sweep for a player further off")
		local nobody = nestFixture({ state = "Active" })
		nobody.c.nest()
		nobody.advance(12)
		expect(nobody.count("sound") == 1 and nobody.count("lighting") == 0, "no sweep without a character")
		expect(nobody.count("kick") == 0, "no kick during a raid either")
	end
	do
		local late = nestFixture({ now = 12.3 })
		late.c.nest()
		late.advance(13)
		expect(late.count("landing") == 0 and late.count("sound") == 0, "a late nest landing plays nothing")
		local ended = nestFixture({ characterAt = armVector.new(100, 3, 0) })
		ended.c.nest()
		ended.advance(10.82)
		ended.attributes.RunState = "Lost"
		ended.c.runChanged()
		ended.advance(12)
		expect(
			ended.handles[1].finished and ended.c.nestTracked() == 0 and ended.count("sound") == 0,
			"the run ending stops a nest landing"
		)
	end
	return { casesTested = checks }
end
return Tests
