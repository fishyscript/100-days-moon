--!strict
-- Exercises the real publisher, director and arrival using deterministic engine/scheduler doubles.
local Tests = {}
function Tests.RunRuntime(sources: { [string]: string }): { casesTested: number }
	local host = getfenv()
	local checks = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RaidCutsceneRuntimeTests] {message}`)
		checks += 1
	end
	local function fixture(options: any): any
		local f: any = {
			now = 100,
			active = true,
			cinematic = false,
			level = 1,
			pending = {},
			spawns = {},
			drops = {},
			warnings = {},
			snapshots = {},
			writes = {},
		}
		local objects: { any } = {}
		local function instance(class: string): any
			local object: any = { ClassName = class, Name = class, attributes = {} }
			table.insert(objects, object)
			function object:IsA(kind: string): boolean
				return self.ClassName == kind or (kind == "BasePart" and self.ClassName == "Part")
			end
			function object:GetFullName(): string
				return self.Name
			end
			function object:GetChildren(): { any }
				local children = {}
				for _, child in objects do
					if child.Parent == self then
						table.insert(children, child)
					end
				end
				return children
			end
			function object:FindFirstChild(name: string): any
				for _, child in self:GetChildren() do
					if child.Name == name then
						return child
					end
				end
				return nil
			end
			function object:SetAttribute(name: string, value: any): ()
				self.attributes[name] = value
				table.insert(f.writes, { owner = self, name = name, value = value })
				if self == f.world and name == "RaidDropRevision" and (self.attributes.RaidDropAt or 0) > 0 then
					table.insert(f.drops, {
						publishedAt = f.now,
						at = self.attributes.RaidDropAt,
						position = self.attributes.RaidDropPosition,
						state = self.attributes.RaidState,
						wave = self.attributes.RaidWave,
					})
				elseif self == f.world and name == "RaidPresentationRevision" then
					table.insert(f.snapshots, {
						at = f.now,
						state = self.attributes.RaidState,
						wave = self.attributes.RaidWave,
						gameplayAt = self.attributes.RaidPhaseEndsAt,
					})
				end
			end
			function object:GetAttribute(name: string): any
				return self.attributes[name]
			end
			function object:Destroy(): ()
				self.Parent = nil
			end
			function object:Fire(...: any): () end
			object.Event = {
				Connect = function(_self: any, _callback: any): any
					return {}
				end,
			}
			return object
		end
		f.world = instance("Workspace")
		f.world.attributes.StudioFastMode = options.fast == true
		function f.world:GetServerTimeNow(): number
			return f.now
		end
		function f.world:Raycast(origin: Vector3, _direction: Vector3, params: any): any
			f.lastFilter = params.FilterDescendantsInstances
			if options.raycastError and f.cinematic then
				error("forced deployment raycast error")
			end
			return { Position = Vector3.new(origin.X, options.groundHeight or 0, origin.Z), Normal = Vector3.yAxis }
		end
		function f.world:GetPartBoundsInBox(_pose: CFrame, _size: Vector3, _params: any): { any }
			return {}
		end
		local function folder(parent: any, name: string): any
			local result = instance("Folder")
			result.Name = name
			result.Parent = parent
			return result
		end
		local gameMap = folder(f.world, "GameMap")
		local modules: { [string]: any } = {}
		local env: any
		local function ref(name: string): any
			return setmetatable({
				Name = name,
				WaitForChild = function(_self: any, child: string): any
					return ref(child)
				end,
			}, {
				__index = function(_self: any, key: string): any
					return ref(key)
				end,
			})
		end
		local function loadModule(reference: any): any
			local name = if type(reference) == "string" then reference else reference.Name
			if modules[name] ~= nil then
				return modules[name]
			end
			local source = assert(sources[name], name)
			if name == "RaidCutsceneController" then
				source =
					source:gsub("return RaidCutsceneController%s*$", "return { build = buildPlan, phase = getPhase }")
			end
			if name == "RaidDirector" then
				source = source:gsub(
					"return RaidDirector%s*$",
					"RaidDirector.TestStart = function() startRaid(raidDefinitions[2]) end\nreturn RaidDirector"
				)
			end
			local chunk = assert(loadstring(source, name))
			local moduleEnv: { [string]: any } = { script = ref(name) }
			setmetatable(moduleEnv, { __index = env })
			setfenv(chunk, moduleEnv :: any)
			local result = chunk()
			modules[name] = result
			return result
		end
		local function spawn(callback: (...any) -> (), ...: any): ()
			table.insert(f.pending, { at = f.now, thread = coroutine.create(callback), args = { ... } })
		end
		local function step(deadline: number): ()
			local steps = 0
			while #f.pending > 0 do
				table.sort(f.pending, function(a: any, b: any): boolean
					return a.at < b.at
				end)
				if f.pending[1].at > deadline then
					break
				end
				local job = table.remove(f.pending, 1)
				f.now = job.at
				if options.raiseAt and f.now >= options.raiseAt then
					f.level = 2
				end
				if options.cancelAt and f.now >= options.cancelAt and f.active then
					f.active = false
					f.stateChanged("Lost")
				end
				local ok, delay = coroutine.resume(job.thread, table.unpack(job.args))
				assert(ok, tostring(delay))
				if coroutine.status(job.thread) ~= "dead" then
					table.insert(
						f.pending,
						{ at = f.now + math.max(delay or 0, 0.00001), thread = job.thread, args = {} }
					)
				end
				steps += 1
				assert(steps < 100000, "scheduler did not settle")
			end
			f.now = deadline
		end
		env = setmetatable({
			game = {
				GetService = function(_self: any, service: string): any
					if service == "Workspace" then
						return f.world
					end
					if service == "ReplicatedStorage" or service == "ServerScriptService" then
						return ref(service)
					end
					if service == "ContextActionService" then
						return {}
					end
					if service == "Players" then
						return {
							LocalPlayer = instance("Player"),
							GetPlayers = function(): { any }
								return {}
							end,
						}
					end
					if service == "RunService" then
						return {
							IsStudio = function(): boolean
								return true
							end,
						}
					end
					error(service)
				end,
			},
			require = loadModule,
			Instance = { new = instance },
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
			task = {
				spawn = spawn,
				wait = function(seconds: number): any
					return coroutine.yield(seconds)
				end,
			},
			os = {
				clock = function(): number
					return f.now
				end,
			},
			warn = function(message: string): ()
				table.insert(f.warnings, message)
			end,
			Random = {
				new = function(): Random
					return host.Random.new(731)
				end,
			},
			typeof = function(value: any): string
				if
					type(value) == "table"
					and type(rawget(value, "X")) == "number"
					and rawget(value, "__type") == nil
				then
					return "Vector3"
				end
				return host.typeof(value)
			end,
		}, { __index = host })
		local config = loadModule("GameConfig")
		f.config = config
		local spawnRoot = folder(gameMap, config.RAIDS.SPAWN_ROOT_FOLDER_NAME)
		local markers = folder(spawnRoot, config.RAIDS.SPAWN_GROUP_NAME)
		for index = 1, config.RAIDS.REQUIRED_SPAWN_MARKER_COUNT do
			local marker = instance("Part")
			marker.Parent = markers
			marker.Name = tostring(index)
			marker.Position = Vector3.new(math.cos(index) * 100, 2, math.sin(index) * 100)
			marker.Anchored = true
			marker.CanCollide = false
			marker.Transparency = 1
		end
		modules.Network = { Packets = { RaidWaveFocus = { sendTo = function(_data: any, _player: any): () end } } }
		modules.RunState = {
			IsActive = function(): boolean
				return f.active
			end,
			IsCinematicActive = function(): boolean
				return f.cinematic
			end,
			SetCinematicActive = function(value: boolean): boolean
				f.cinematic = value
				return true
			end,
			GetParticipantCount = function(): number
				return options.partySize or 1
			end,
			IsPlayerAliveInRun = function(_player: any): boolean
				return true
			end,
			OnStateChanged = function(callback: any): ()
				f.stateChanged = callback
			end,
		}
		modules.ShieldGenerator = {
			GetShieldCenter = function(): Vector3
				return Vector3.zero
			end,
			GetLevel = function(): number
				return f.level
			end,
			GetShieldRadius = function(): number
				return 20
			end,
		}
		modules.EnemySystem = {
			IsKnownType = function(_name: string): boolean
				return true
			end,
			IsAlive = function(_model: any): boolean
				return false
			end,
			Spawn = function(_kind: string, pose: CFrame, _settings: any): any
				if options.zeroSpawn then
					return nil
				end
				expect(
					not f.cinematic and f.world.attributes.RaidState == "Dropping",
					"enemy never spawns while cinematic-locked"
				)
				local model = instance("Model")
				model.Parent = f.world
				function model:GetPivot(): CFrame
					return pose
				end
				table.insert(f.spawns, { at = f.now, position = pose.Position })
				return model
			end,
		}
		-- The dev panel's helper gate (docs/specs/dev-panel.md); no Studio helper runs here.
		modules.DevAccess = {
			CanUseDebugHelpers = function(): boolean
				return false
			end,
		}
		modules.CraftingFlowSystem = { CloseActiveSessionForCinematic = function(): () end }
		modules.WorldItemSystem = { ReleaseParticipantDragsForCinematic = function(): () end }
		modules.DayCycle = {
			GetPresentationEndsAt = function(): number
				return 0
			end,
			OnDayAdvanced = function(_callback: any): () end,
			OnOpeningCompleted = function(_callback: any): () end,
			HasCompletedOpening = function(): boolean
				return false
			end,
			GetCurrentDay = function(): number
				return 0
			end,
		}
		modules.RescueSystem = {
			GetDeliveredCount = function(): number
				return 0
			end,
			OnDelivered = function(_callback: any): () end,
		}
		modules.OnboardingAnalyticsSystem = setmetatable({}, {
			__index = function(): any
				return function(...: any): () end
			end,
		})
		for _, name in
			{
				"CinematicVisibilityLease",
				"CameraModeController",
				"CraftingFlowController",
				"HelmetPostProcessingController",
				"InteractionController",
				"SpectateController",
				"RaidCutsceneStore",
			}
		do
			modules[name] = {}
		end
		f.client = loadModule("RaidCutsceneController")
		f.director = loadModule("RaidDirector")
		f.director.Init()
		f.publisher = loadModule("RaidCutsceneSystem")
		f.arrival = loadModule("RaidArrival")
		f.step = step
		f.root = f.world:FindFirstChild("Runtime"):FindFirstChild("RaidCutsceneState")
		return f
	end
	for _, fast in { false, true } do
		local f = fixture({ fast = fast })
		f.director.TestStart()
		f.step(100)
		expect(f.cinematic and f.root:GetAttribute("Active") == true, "intro locks and publishes")
		expect(
			#f.drops == 1 and f.drops[1].state == "Cinematic" and f.drops[1].wave == 1,
			"first drop published in cinematic wave 1"
		)
		local impact = f.root:GetAttribute("ImpactAt")
		local gameplay = f.root:GetAttribute("GameplayAt")
		expect(f.drops[1].at == impact, "drop impact matches plan")
		local shot = f.root:FindFirstChild("LandingShot")
		expect(
			shot:GetAttribute("Revision") == f.root:GetAttribute("CutsceneRevision"),
			"shot belongs to committed root"
		)
		f.step(impact)
		expect(#f.spawns == 0 and f.cinematic, "impact never creates hostiles while locked")
		f.step(gameplay - 0.001)
		expect(#f.spawns == 0, "spawn cannot precede gameplay")
		f.step(gameplay + 0.001)
		expect(#f.spawns == 1 and f.spawns[1].at >= gameplay, "spawn at gameplay deadline")
		expect(
			not f.cinematic and f.root:GetAttribute("Active") == false and #f.root:GetChildren() == 0,
			"gameplay clears flag and owned state"
		)
		f.step(140)
		expect(#f.drops == 2 and f.drops[2].state == "Dropping", "later wave keeps normal deployment")
	end
	do
		local f = fixture({})
		expect(f.director.StartOpeningFirstContact(110.25), "opening accepted")
		f.step(100)
		expect(f.root:GetAttribute("GameplayAt") >= 110.25, "first-contact floor is planned")
		f.step(110.249)
		expect(#f.spawns == 0, "first contact cannot precede hostile floor")
		f.step(111)
		expect(#f.spawns > 0 and f.spawns[1].at >= 110.25, "opening first spawn respects floor")
	end
	-- During the prep, just after impact (102.9) and just before gameplay (104.85).
	for _, cancelAt in { 100.1, 102.95, 104.75 } do
		local f = fixture({ cancelAt = cancelAt })
		f.director.TestStart()
		f.step(120)
		expect(#f.spawns == 0 and not f.cinematic, "cancellation before gameplay creates no hostiles")
		expect(not f.root:GetAttribute("Active") and #f.root:GetChildren() == 0, "cancellation clears cutscene")
	end
	do
		local f = fixture({ raycastError = true })
		f.director.TestStart()
		f.step(110)
		expect(
			#f.spawns == 0 and not f.cinematic and not f.root:GetAttribute("Active"),
			"deployment error clears all cinematic state"
		)
		expect(#f.warnings > 0, "forced deployment error reported")
	end
	do
		local f = fixture({ zeroSpawn = true })
		f.director.TestStart()
		f.step(140)
		expect(
			#f.drops == 2 and not f.cinematic and not f.root:GetAttribute("Active"),
			"zero-spawn attempts retry without another cinematic"
		)
		expect(
			f.drops[2].state == "Dropping" and f.drops[2].at > f.drops[2].publishedAt,
			"retry uses ordinary landing lead"
		)
	end
	do
		local f = fixture({ raiseAt = 102 })
		f.director.TestStart()
		-- Before the next wave's drop (published at 107.8 with the 4.85 s cutscene).
		f.step(106)
		expect(
			#f.drops == 2 and f.drops[2].position ~= f.drops[1].position,
			"shield upgrade republishes moved first drop"
		)
		expect(f.drops[2].at >= f.drops[2].publishedAt + 2, "re-cue retains landing lead")
		expect(#f.spawns > 0 and f.spawns[1].at >= 104.85, "re-cue cannot bypass gameplay floor")
	end
	do
		local f = fixture({})
		f.director.TestStart()
		f.step(100)
		f.pending[1].at = 100 + f.config.RAIDS.FAILSAFE_SECONDS
		f.step(f.pending[1].at + 10)
		expect(
			#f.spawns == 0 and not f.cinematic and not f.root:GetAttribute("Active"),
			"failsafe clears lock and cutscene without spawning"
		)
	end
	do
		local f = fixture({ partySize = 6 })
		f.director.TestStart()
		f.step(140)
		expect(#f.drops == 4 and f.drops[1].state == "Cinematic", "large-party first drop is cinematic")
		for i = 2, #f.drops do
			expect(
				f.drops[i].state == "Dropping" and f.drops[i].at >= f.drops[i].publishedAt + 2,
				"later groups use ordinary lead"
			)
		end
	end
	do
		local f = fixture({})
		f.director.TestStart()
		f.step(100)
		local root = f.root
		local shot = root:FindFirstChild("LandingShot")
		local plan = f.client.build(root)
		expect(plan ~= nil and plan.cameraCFrame == shot:GetAttribute("CameraCFrame"), "client uses server pose")
		expect(
			f.client.phase(plan, plan.impactAt) == "Shots" and f.client.phase(plan, plan.restoreAt) == "RestoreBlack",
			"client seeks impact and restore by server time"
		)
		expect(f.client.phase(plan, plan.gameplayAt) == nil, "expired plan has no playable phase")
		for _, mutation in
			{
				{ root, "RaidCutsceneOwned", false },
				{ root, "RaidId", "other" },
				{ root, "ShotCount", 2 },
				{ root, "LandingAt", math.huge },
				{ root, "ImpactAt", 0 / 0 },
				{ root, "GameplayAt", plan.impactAt - 1 },
				{ shot, "Revision", shot:GetAttribute("Revision") + 1 },
				{ shot, "ShotIndex", 2 },
				{ shot, "CameraAt", plan.impactAt + 1 },
				{ shot, "CameraTarget", Vector3.new(math.huge, 0, 0) },
				{ shot, "CameraCFrame", CFrame.new(0, 0, 0, 0 / 0, 0, 0, 0, 1, 0, 0, 0, 1) },
			}
		do
			local owner, key = mutation[1], mutation[2]
			local previous = owner:GetAttribute(key)
			owner:SetAttribute(key, mutation[3])
			expect(f.client.build(root) == nil, `client rejects malformed {key}`)
			owner:SetAttribute(key, previous)
		end
		local pose = shot:GetAttribute("CameraCFrame")
		local committedRevision = root:GetAttribute("CutsceneRevision")
		expect(
			not pcall(f.publisher.BeginRaid, "Bad", CFrame.new(0, 0, 0, 0 / 0, 0, 0, 0, 1, 0, 0, 0, 1), Vector3.xAxis),
			"publisher rejects nonfinite rotation"
		)
		expect(
			root:GetAttribute("Active") == true
				and root:GetAttribute("RaidId") == plan.raidId
				and root:GetAttribute("CutsceneRevision") == committedRevision
				and root:FindFirstChild("LandingShot") == shot
				and shot:GetAttribute("CameraCFrame") == pose,
			"rejected publication preserves live root and shot"
		)
		f.publisher.BeginRaid("Replacement", pose, shot:GetAttribute("CameraTarget"))
		local replacementRevision = root:GetAttribute("CutsceneRevision")
		f.publisher.CompleteCutscene(plan.raidId)
		expect(
			root:GetAttribute("Active") == true
				and root:GetAttribute("RaidId") == "Replacement"
				and root:GetAttribute("CutsceneRevision") == replacementRevision,
			"old raid completion cannot clear replacement"
		)
	end
	return { casesTested = checks }
end
return Tests
