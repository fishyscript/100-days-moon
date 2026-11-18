--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ArmRig = require(ReplicatedStorage.Shared.Modules.FabricatorArmRig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldFeedbackConfig = require(ReplicatedStorage.Shared.Config.WorldFeedbackConfig)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string): ()
		cases += 1
		assert(condition, `[FabricatorArmRigTests] {message}`)
	end
	local function near(actual: number, expected: number, message: string): ()
		expect(math.abs(actual - expected) < 0.00001, message)
	end
	local function joint(
		group: string,
		parent: string,
		pivot: CFrame,
		kind: ArmRig.Kind,
		craftValue: number
	): ArmRig.JointRecord
		return {
			group = group,
			parent = parent,
			pivot = pivot,
			axis = Vector3.new(0, 0, 1),
			kind = kind,
			limits = { min = -90, max = 90 },
			craftValue = craftValue,
		}
	end

	local root = joint("Turret", "", CFrame.new(1, 2, 3), "yaw", 60)
	local child = joint("Upper", "Turret", CFrame.new(3, 2, 3), "hinge", 30)
	local rig = assert(ArmRig.Build({ child, root }))
	local values = ArmRig.CreatePose(rig)
	local frames = ArmRig.CreateFrames(rig)
	local rootIndex = rig.indexByGroup.Turret
	local childIndex = rig.indexByGroup.Upper
	ArmRig.EvaluatePose(rig, values, frames)
	expect(frames[rootIndex] == root.pivot, "root rest pivot must be exact")
	expect(frames[childIndex] == child.pivot, "child rest pivot must be exact")
	values[rootIndex] = 90
	ArmRig.EvaluatePose(rig, values, frames)
	near(frames[childIndex].Position.X, 1, "parent carries child X")
	near(frames[childIndex].Position.Y, 4, "parent carries child Y")
	near(frames[childIndex].RightVector.Y, 1, "parent carries child orientation")
	values[rootIndex] = 999
	ArmRig.EvaluatePose(rig, values, frames)
	near(frames[childIndex].Position.Y, 4, "pose clamps upper limit")
	values[rootIndex] = -999
	ArmRig.EvaluatePose(rig, values, frames)
	near(frames[childIndex].Position.Y, 0, "pose clamps lower limit")
	ArmRig.Blend(rig, 0.5, values)
	near(values[rootIndex], 30, "halfway blend")
	near(values[childIndex], 15, "child blend")
	ArmRig.Blend(rig, 2, values)
	near(values[rootIndex], 60, "blend clamps alpha")

	local slide = joint("Printer", "Turret", CFrame.new(3, 2, 3), "slide", 2)
	slide.axis = Vector3.new(1, 0, 0)
	local moving = assert(ArmRig.Build({ slide, root }))
	local slideValues = ArmRig.CreatePose(moving)
	local slideFrames = ArmRig.CreateFrames(moving)
	slideValues[moving.indexByGroup.Turret] = 90
	slideValues[moving.indexByGroup.Printer] = 2
	ArmRig.EvaluatePose(moving, slideValues, slideFrames)
	near(slideFrames[moving.indexByGroup.Printer].Position.Y, 6, "slide uses rotated local axis")

	local oriented = joint("Hinge", "", CFrame.Angles(0, math.pi / 2, 0), "hinge", 90)
	local orientedRig = assert(ArmRig.Build({ oriented }))
	local orientedValues = ArmRig.CreatePose(orientedRig)
	local orientedFrames = ArmRig.CreateFrames(orientedRig)
	orientedValues[1] = 90
	ArmRig.EvaluatePose(orientedRig, orientedValues, orientedFrames)
	near(orientedFrames[1].RightVector.Y, 1, "hinge axis is pivot-local")

	local config = GameConfig.CRAFTING.ARM_ANIMATION
	expect(config ~= nil, "arm timing config is registered")
	local seconds = 3
	local function sample(elapsed: number): ArmRig.Phase
		return ArmRig.Sample(rig, elapsed, seconds, config, values)
	end
	expect(sample(-1) == "rest", "future start is at rest")
	expect(sample(0) == "enter", "zero begins enter")
	near(values[rootIndex], 0, "enter begins exactly at rest")
	expect(sample(config.ENTER_SECONDS / 2) == "enter", "enter midpoint phase")
	expect(values[rootIndex] > 30 and values[rootIndex] < 60, "enter uses ease out")
	expect(sample(config.ENTER_SECONDS) == "work", "enter boundary starts work")
	near(values[rootIndex], 60, "work starts at craft pose")
	expect(sample(seconds) == "exit", "reveal boundary starts exit")
	local exitStart = values[rootIndex]
	sample(seconds - 0.00000001)
	near(values[rootIndex], exitStart, "work to exit is continuous")
	expect(sample(seconds + config.EXIT_SECONDS) == "rest", "clip end is rest")
	ArmRig.EvaluatePose(rig, values, frames)
	expect(frames[rootIndex] == root.pivot and frames[childIndex] == child.pivot, "clip ends exactly at rest")
	sample(seconds + 100)
	near(values[rootIndex], 0, "expired clip remains at rest")
	local startedAt = 100
	sample(101.25 - startedAt)
	local lateValue = values[rootIndex]
	sample(0.2)
	sample(1.25)
	near(values[rootIndex], lateValue, "late join derives same phase from absolute server time")
	expect(ArmRig.Sample(rig, 0.1, 0.2, config, values) == "enter", "short clip compresses entry")
	expect(ArmRig.Sample(rig, 0.2, 0.2, config, values) == "exit", "short clip skips work")
	expect(ArmRig.Sample(rig, 0, 0, config, values) == "rest", "zero duration is inert")

	local finger = joint("GripperFinger1", "", CFrame.identity, "hinge", 0)
	local pulse = joint("Tip", "GripperFinger1", CFrame.new(0, 2, 0), "pulse", 1)
	pulse.limits = { min = 0, max = 1 }
	local detailRig = assert(ArmRig.Build({ finger, pulse, slide, root }))
	local detailValues = ArmRig.CreatePose(detailRig)
	local detailFrames = ArmRig.CreateFrames(detailRig)
	ArmRig.Sample(detailRig, config.ENTER_SECONDS + 1 / (2 * config.WORK_OSCILLATION_HZ), seconds, config, detailValues)
	near(detailValues[detailRig.indexByGroup.GripperFinger1], 25, "finger closes by configured degrees")
	ArmRig.Sample(detailRig, config.ENTER_SECONDS + 1 / (4 * config.PRINT_HEAD_SWEEP_HZ), seconds, config, detailValues)
	near(detailValues[detailRig.indexByGroup.Printer], 4, "print head sweeps configured studs")
	ArmRig.Sample(detailRig, config.ENTER_SECONDS + 1 / (2 * config.PULSE_HZ), seconds, config, detailValues)
	near(detailValues[detailRig.indexByGroup.Tip], 0, "pulse reaches low phase")
	ArmRig.Blend(detailRig, 1, detailValues)
	ArmRig.EvaluatePose(detailRig, detailValues, detailFrames)
	expect(detailFrames[detailRig.indexByGroup.Tip] == pulse.pivot, "pulse never changes its own transform")

	expect(ArmRig.Build({ child }) == nil, "missing streamed parent rejected")
	expect(ArmRig.Build({ root, root }) == nil, "duplicate group rejected")
	local cycleA = joint("A", "B", CFrame.identity, "hinge", 0)
	local cycleB = joint("B", "A", CFrame.identity, "hinge", 0)
	expect(ArmRig.Build({ cycleA, cycleB }) == nil, "cycle rejected")
	local invalid = joint("Invalid", "", CFrame.identity, "hinge", 0)
	invalid.axis = Vector3.zero
	expect(ArmRig.Build({ invalid }) == nil, "zero axis rejected")
	invalid.axis = Vector3.new(1, 0, 0)
	invalid.limits = { min = 2, max = 10 }
	expect(ArmRig.Build({ invalid }) == nil, "limits must contain rest")
	invalid.limits = { min = -10, max = 10 }
	invalid.craftValue = 0 / 0
	expect(ArmRig.Build({ invalid }) == nil, "nonfinite craft value rejected")
	return { casesTested = cases }
end

-- Executed only by the offline runner. Native rendering/streaming remains a
-- Studio acceptance check; these doubles exercise the real controller lifecycle.
function Tests.RunRuntime(sources: { [string]: string }): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string): ()
		cases += 1
		assert(condition, `[FabricatorArmControllerTests] {message}`)
	end
	local function signal(): any
		local listeners = {}
		local result = {}
		function result:Connect(callback: (...any) -> ()): any
			local connection = { Connected = true, callback = callback }
			function connection:Disconnect(): ()
				self.Connected = false
			end
			table.insert(listeners, connection)
			return connection
		end
		function result:Fire(...: any): ()
			for _, connection in table.clone(listeners) do
				if connection.Connected then
					connection.callback(...)
				end
			end
		end
		function result:Count(): number
			local count = 0
			for _, connection in listeners do
				if connection.Connected then
					count += 1
				end
			end
			return count
		end
		return result
	end
	local function instance(class: string, name: string): any
		local object: any = {
			ClassName = class,
			Name = name,
			children = {},
			attributes = {},
			attributeSignals = {},
			propertySignals = {},
			AttributeChanged = signal(),
			DescendantAdded = signal(),
			DescendantRemoving = signal(),
			AncestryChanged = signal(),
			CFrame = CFrame.identity,
			Transparency = 0.2,
			Anchored = true,
			Size = Vector3.new(1, 2, 3),
		}
		function object:IsA(kind: string): boolean
			return self.ClassName == kind
				or ((self.ClassName == "MeshPart" or self.ClassName == "Part") and kind == "BasePart")
		end
		function object:FindFirstChild(childName: string): any
			for _, child in self.children do
				if child.Name == childName then
					return child
				end
			end
			return nil
		end
		function object:GetDescendants(): { any }
			local descendants = {}
			for _, child in self.children do
				table.insert(descendants, child)
				for _, descendant in child:GetDescendants() do
					table.insert(descendants, descendant)
				end
			end
			return descendants
		end
		function object:IsDescendantOf(ancestor: any): boolean
			local parent = self.Parent
			while parent do
				if parent == ancestor then
					return true
				end
				parent = parent.Parent
			end
			return false
		end
		function object:GetAttribute(key: string): any
			return self.attributes[key]
		end
		function object:GetAttributeChangedSignal(key: string): any
			self.attributeSignals[key] = self.attributeSignals[key] or signal()
			return self.attributeSignals[key]
		end
		function object:SetAttribute(key: string, value: any): ()
			self.attributes[key] = value
			self:GetAttributeChangedSignal(key):Fire()
			self.AttributeChanged:Fire(key)
		end
		function object:GetPropertyChangedSignal(key: string): any
			self.propertySignals[key] = self.propertySignals[key] or signal()
			return self.propertySignals[key]
		end
		function object:GetPivot(): CFrame
			return self.CFrame
		end
		return setmetatable(object, {
			__index = function(self: any, key: string): any
				return if key == "WorldCFrame" then self.Parent.CFrame * self.CFrame else nil
			end,
		})
	end
	local function attach(parent: any, child: any): ()
		child.Parent = parent
		table.insert(parent.children, child)
		local ancestor = parent
		while ancestor do
			ancestor.DescendantAdded:Fire(child)
			ancestor = ancestor.Parent
		end
		child.AncestryChanged:Fire()
	end
	local function detach(child: any): ()
		local parent = child.Parent
		local ancestor = parent
		while ancestor do
			ancestor.DescendantRemoving:Fire(child)
			for _, descendant in child:GetDescendants() do
				ancestor.DescendantRemoving:Fire(descendant)
			end
			ancestor = ancestor.Parent
		end
		table.remove(parent.children, assert(table.find(parent.children, child)))
		child.Parent = nil
		child.AncestryChanged:Fire()
		for _, descendant in child:GetDescendants() do
			descendant.AncestryChanged:Fire()
		end
	end
	local queued: { () -> () } = {}
	local function flush(): ()
		while #queued > 0 do
			local callback = assert(table.remove(queued, 1))
			callback()
		end
	end
	local now = 100
	local workspaceDouble = instance("Workspace", "Workspace")
	function workspaceDouble:GetServerTimeNow(): number
		return now
	end
	workspaceDouble.CurrentCamera = { CFrame = CFrame.new(0, 0, 5) }
	local runService = { RenderStepped = signal() }
	local replicated = {
		Shared = {
			Config = { GameConfig = "config", WorldFeedbackConfig = "feedback" },
			Modules = { FabricatorArmRig = "rig", SoundCues = "sounds", EffectPool = "effects" },
		},
	}
	-- Craft-complete presentation doubles record what played, in order.
	local COMPLETE = WorldFeedbackConfig.CRAFT_COMPLETE
	local played: { string } = {}
	local reducedMotion = false
	local localPlayerDouble = {
		GetAttribute = function(_: any, key: string): any
			return if key == WorldFeedbackConfig.REDUCED_MOTION_ATTRIBUTE then reducedMotion else nil
		end,
	}
	local presentationDoubles: { [string]: any } = {
		feedback = WorldFeedbackConfig,
		sounds = {
			playAt = function(name: string): ()
				table.insert(played, name)
			end,
		},
		effects = {
			play = function(name: string): ()
				table.insert(played, name)
			end,
		},
	}
	local services = {
		Workspace = workspaceDouble,
		RunService = runService,
		ReplicatedStorage = replicated,
		Players = { LocalPlayer = localPlayerDouble },
	}
	local chunk = assert(loadstring(sources.FabricatorArmController, "FabricatorArmController"))
	local environment: { [string]: any } = setmetatable({
		game = {
			GetService = function(_: any, name: string): any
				return services[name]
			end,
		},
		require = function(name: string): any
			return if name == "rig" then ArmRig else presentationDoubles[name] or GameConfig
		end,
		task = {
			defer = function(callback: () -> ()): ()
				table.insert(queued, callback)
			end,
		},
		warn = function(): ()
			error("Unexpected controller warning")
		end,
		print = function(): ()
			error("Unexpected controller log")
		end,
	}, { __index = getfenv() }) :: any
	setfenv(chunk, environment)
	local controller = chunk()
	controller.Init()
	controller.Init()
	expect(runService.RenderStepped:Count() == 0, "absent map is idle")
	expect(workspaceDouble.DescendantAdded:Count() == 1, "Init is idempotent")
	local map = instance("Model", "GameMap")
	local area = instance("Model", "CraftArea")
	local model = instance("Model", "Fabricator")
	attach(workspaceDouble, map)
	attach(map, area)
	attach(area, model)
	local hoverPart = instance("Part", GameConfig.CRAFTING.OUTPUT.HOVER_PART_NAME)
	hoverPart.Position = Vector3.new(0, 2, 0)
	attach(model, hoverPart)
	flush()
	model:SetAttribute("CraftAnimSeconds", 3)
	model:SetAttribute("CraftAnimStartedAt", now)
	expect(runService.RenderStepped:Count() == 0, "unrigged model stays silent and idle")

	local function part(group: string, parent: string, kind: string, rest: CFrame, pivot: CFrame): any
		local mesh = instance("MeshPart", group)
		mesh.CFrame = rest
		mesh.attributes = {
			AnimGroup = group,
			AnimParent = parent,
			AnimKind = kind,
			AnimAxis = Vector3.new(0, 0, 1),
			AnimCraftValue = if kind == "pulse" then 1 else 45,
			AnimMin = if kind == "pulse" then 0 else -90,
			AnimMax = if kind == "pulse" then 1 else 90,
		}
		local attachment = instance("Attachment", "AnimPivot")
		attachment.CFrame = rest:ToObjectSpace(pivot)
		attach(mesh, attachment)
		return mesh
	end
	local upper = part("Upper", "Turret", "hinge", CFrame.new(2, 0, 0), CFrame.new(2, 0, 0))
	attach(model, upper)
	flush()
	expect(runService.RenderStepped:Count() == 0, "incomplete streamed hierarchy waits")
	local turret = part("Turret", "", "yaw", CFrame.identity, CFrame.identity)
	local material = part("Upper", "Turret", "hinge", CFrame.new(3, 0, 0), CFrame.new(2, 0, 0))
	local tip = part("Tip", "Upper", "pulse", CFrame.new(3, 1, 0), CFrame.new(3, 1, 0))
	local tipSize, tipRest = tip.Size, tip.CFrame
	local upperRest, materialRest = upper.CFrame, material.CFrame
	attach(model, turret)
	attach(model, material)
	attach(model, tip)
	now = 101
	flush()
	expect(runService.RenderStepped:Count() == 1, "late stream starts one active callback")
	expect(upper.CFrame ~= upperRest, "late join seeks directly to current pose")
	local lateFrame = upper.CFrame
	expect(
		math.abs((material.CFrame.Position - upper.CFrame.Position).Magnitude - 1) < 0.00001,
		"materials remain rigid"
	)
	expect(tip.Transparency ~= 0.2 and tip.Size == tipSize, "pulse affects opacity without resizing")
	workspaceDouble.CurrentCamera.CFrame = CFrame.new(0, 0, 1000)
	runService.RenderStepped:Fire()
	expect(upper.CFrame == upperRest and tip.Transparency == 0.2, "far camera restores rest")
	workspaceDouble.CurrentCamera.CFrame = CFrame.new(0, 0, 5)
	runService.RenderStepped:Fire()
	expect(upper.CFrame == lateFrame, "returning camera seeks same absolute phase")
	model:SetAttribute("CraftAnimStartedAt", now)
	expect(runService.RenderStepped:Count() == 1, "replacement clip keeps one callback")
	now = 104.5
	runService.RenderStepped:Fire()
	expect(runService.RenderStepped:Count() == 0, "clip completion disconnects callback")
	expect(
		#played == 3
			and played[1] == COMPLETE.CUE
			and played[2] == COMPLETE.EFFECT
			and played[3] == COMPLETE.FLASH_EFFECT,
		"watched craft completes once with its cue, burst and flash"
	)
	expect(
		upper.CFrame == upperRest and material.CFrame == materialRest and tip.CFrame == tipRest,
		"exact rest restored"
	)
	expect(tip.Transparency == 0.2 and tip.Size == tipSize, "pulse restores authored appearance")
	-- Map generation lifts the whole camp after the client has bound the rig.
	local lift = CFrame.new(0, 30, 0)
	local function move(by: CFrame): ()
		model.CFrame = by * model.CFrame
		for _, moved in { turret, upper, material, tip } do
			moved.CFrame = by * moved.CFrame
		end
	end
	move(lift)
	model:SetAttribute("CraftAnimStartedAt", now)
	now += 1
	runService.RenderStepped:Fire()
	expect((turret.CFrame.Position - Vector3.new(0, 30, 0)).Magnitude < 0.00001, "clip poses around the moved pivot")
	expect(
		math.abs((upper.CFrame.Position - turret.CFrame.Position).Magnitude - 2) < 0.00001,
		"moved clip keeps the arm rigid"
	)
	now += 3
	runService.RenderStepped:Fire()
	expect(
		upper.CFrame == lift * upperRest and material.CFrame == lift * materialRest and tip.CFrame == lift * tipRest,
		"rest restored at the moved pivot"
	)
	expect(#played == 3, "a completion first noticed after the late window stays silent")
	move(lift:Inverse())
	now = 105
	model:SetAttribute("CraftAnimStartedAt", now)
	now = 106
	runService.RenderStepped:Fire()
	detach(turret)
	flush()
	expect(runService.RenderStepped:Count() == 0 and upper.CFrame == upperRest, "parent stream-out cleans clip")
	attach(model, turret)
	flush()
	expect(runService.RenderStepped:Count() == 1 and upper.CFrame ~= upperRest, "parent return resumes current phase")
	detach(model)
	flush()
	expect(runService.RenderStepped:Count() == 0, "model removal disconnects callback")
	expect(
		model.AttributeChanged:Count() == 0 and upper.AttributeChanged:Count() == 0,
		"removed part observers released"
	)
	attach(area, model)
	now = 110
	flush()
	expect(runService.RenderStepped:Count() == 0 and upper.CFrame == upperRest, "expired re-stream stays at rest")
	now = 111
	model:SetAttribute("CraftAnimStartedAt", now)
	now = 112
	runService.RenderStepped:Fire()
	-- Streaming out and back mid-clip is a late join: the arms resume, the completion stays silent.
	detach(model)
	flush()
	attach(area, model)
	flush()
	expect(runService.RenderStepped:Count() == 1, "mid-clip re-stream resumes the clip")
	now = 114.6
	runService.RenderStepped:Fire()
	expect(runService.RenderStepped:Count() == 0 and #played == 3, "late-joined clip completes silently")
	reducedMotion = true
	model:SetAttribute("CraftAnimStartedAt", now)
	now += 3.2
	runService.RenderStepped:Fire()
	expect(
		#played == 5 and played[4] == COMPLETE.CUE and played[5] == COMPLETE.EFFECT,
		"reduced motion keeps the cue and burst but skips the flash"
	)
	local replacement = instance("Model", "Fabricator")
	detach(map)
	flush()
	expect(runService.RenderStepped:Count() == 0 and upper.CFrame == upperRest, "map removal restores and disconnects")
	detach(model)
	attach(area, replacement)
	attach(workspaceDouble, map)
	flush()
	replacement:SetAttribute("CraftAnimSeconds", 3)
	replacement:SetAttribute("CraftAnimStartedAt", now)
	expect(runService.RenderStepped:Count() == 0, "unrigged replacement stays idle")
	return { casesTested = cases }
end

function Tests.RunServer(source: string): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string): ()
		cases += 1
		assert(condition, `[FabricatorArmServerTests] {message}`)
	end
	local first = assert(string.find(source, "function CraftingSystem.TryCraft(", 1, true))
	local last = assert(string.find(source, "\nfunction CraftingSystem.", first + 1, true))
	local now = 300
	local writes = {}
	local attributes: { [string]: number } = {}
	local fabricator = {
		IsA = function(_: any, name: string): boolean
			return name == "Model"
		end,
		SetAttribute = function(_: any, name: string, value: number): ()
			attributes[name] = value
			table.insert(writes, name)
		end,
	}
	local players = {
		GetPlayers = function(): { any }
			return {}
		end,
	}
	local active, spends, creates = true, true, true
	local player = {
		Parent = players,
		GetAttribute = function(): boolean
			return active
		end,
	}
	local recipe = { id = "Test", outputItemType = "Tool", requiredShieldLevel = 1 }
	local output = { item = {}, outputId = "first" }
	local system = {
		-- The arm clip is not about blueprints: every recipe here counts as unlocked.
		IsBlueprintUnlocked = function(): boolean
			return true
		end,
		GetRemainingStock = function(): number
			return 1
		end,
		CanAfford = function(): boolean
			return true
		end,
	}
	local function noop(): () end
	local environment: any = setmetatable({
		CraftingSystem = system,
		Players = players,
		RunState = {
			IsPlayerAliveInRun = function(): boolean
				return true
			end,
		},
		ShieldGenerator = {
			IsActive = function(): boolean
				return true
			end,
			GetLevel = function(): number
				return 1
			end,
		},
		Workspace = {
			GetAttribute = function(): boolean
				return true
			end,
			GetServerTimeNow = function(): number
				return now
			end,
		},
		GameConfig = GameConfig,
		CONFIG = GameConfig.CRAFTING,
		OUTPUT_CONFIG = GameConfig.CRAFTING.OUTPUT,
		BRACELET_CONFIG = GameConfig.BRACELET_ONBOARDING,
		CraftingResultReason = { None = 0, InvalidSession = 1, InsufficientMaterials = 2, OutputUnavailable = 3 },
		CraftingCatalog = {
			GetRecipe = function(): any
				return recipe
			end,
		},
		BraceletOnboardingSystem = {
			IsRecipeAllowed = function(): boolean
				return true
			end,
		},
		initializeStock = function(): boolean
			return true
		end,
		canReceiveRecipeOutput = function(): boolean
			return true
		end,
		createPendingOutput = function(): any
			return if creates then output else nil
		end,
		spendRecipeMaterials = function(): boolean
			return spends
		end,
		destroyPendingOutput = noop,
		stockByRecipe = { Test = { used = 0 } },
		syncStock = noop,
		startOutputReveal = noop,
		hoverPart = { Parent = fabricator },
		TutorialProgressSystem = { RecordAcceptedAction = noop },
		OnboardingAnalyticsSystem = { RecordCraft = noop },
		craftedCallbacks = {},
	}, { __index = getfenv() })
	local chunk = assert(loadstring(string.sub(source, first, last - 1), "CraftingSystem.TryCraft"))
	setfenv(chunk, environment)
	chunk()
	expect((system :: any).TryCraft(player, "Test") == true, "valid craft accepted")
	expect(attributes.CraftAnimStartedAt == 300, "accept publishes server timestamp")
	expect(attributes.CraftAnimSeconds == 3, "accept publishes reveal seconds")
	expect(writes[1] == "CraftAnimSeconds" and writes[2] == "CraftAnimStartedAt", "duration published before trigger")
	environment.pendingOutput = nil
	now = 301
	active = false
	expect((system :: any).TryCraft(player, "Test") == false and #writes == 2, "rejection cannot trigger clip")
	active = true
	creates = false
	expect((system :: any).TryCraft(player, "Test") == false and #writes == 2, "failed output cannot trigger clip")
	creates = true
	spends = false
	expect((system :: any).TryCraft(player, "Test") == false and #writes == 2, "failed spend cannot trigger clip")
	environment.pendingOutput = nil
	spends = true
	expect((system :: any).TryCraft(player, "Test") == true, "next craft accepted")
	expect(attributes.CraftAnimStartedAt == 301 and #writes == 4, "new acceptance overwrites timeline")
	return { casesTested = cases }
end

return Tests
