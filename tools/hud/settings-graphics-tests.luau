--!strict
-- Engine signals/instances are doubled; production quality module and emission expressions execute unchanged.
local sources: { [string]: string } = {}
-- LOAD_PRODUCTION_SOURCES

local assertions = 0
local function expect(value: boolean, message: string): ()
	assert(value, message)
	assertions += 1
end

local function scenario(deferred: boolean, initialOn: boolean, initialShadows: boolean): ()
	local queue: { () -> () } = {}
	local function dispatch(callback: () -> ()): ()
		if deferred then
			table.insert(queue, callback)
		else
			callback()
		end
	end
	local function flush(): ()
		local iterations = 0
		while #queue > 0 do
			local callback = table.remove(queue, 1)
			callback()
			iterations += 1
			assert(iterations < 1000, "Overlay property events must settle without a loop")
		end
	end
	local function signal(): any
		local listeners = {}
		local event = { connectCount = 0 }
		function event:Connect(callback: (...any) -> ()): any
			self.connectCount += 1
			local connection = { Connected = true, callback = callback }
			function connection:Disconnect(): ()
				self.Connected = false
			end
			table.insert(listeners, connection)
			return connection
		end
		function event:Fire(...: any): ()
			local arguments = table.pack(...)
			for _, connection in table.clone(listeners) do
				dispatch(function(): ()
					if connection.Connected then
						connection.callback(table.unpack(arguments, 1, arguments.n))
					end
				end)
			end
		end
		return event
	end
	local newInstance: (string) -> any
	newInstance = function(className: string): any
		local props: any = {
			Name = className,
			ClassName = className,
			Enabled = true,
			GlobalShadows = initialShadows,
			Intensity = 0.8,
			Size = 24,
			Threshold = 1.1,
			Parent = nil,
		}
		local propertySignals: { [string]: any } = {}
		local attributes: { [string]: any } = {}
		local attributeSignals: { [string]: any } = {}
		local children = {}
		local methods: any = {
			Destroying = signal(),
			Changed = signal(),
			DescendantAdded = signal(),
			ChildAdded = signal(),
			ChildRemoved = signal(),
			AncestryChanged = signal(),
			clearCount = 0,
		}
		if className == "BindableEvent" then
			methods.Event = signal()
		end
		function methods:IsA(name: string): boolean
			return className == name
				or name == "Instance"
				or (name == "Light" and (className == "PointLight" or className == "SpotLight"))
				or (name == "LayerCollector" and className == "SurfaceGui")
		end
		function methods:GetPropertyChangedSignal(name: string): any
			if not propertySignals[name] then
				propertySignals[name] = signal()
			end
			return propertySignals[name]
		end
		function methods:GetChildren(): { any }
			return table.clone(children)
		end
		function methods:FindFirstChild(name: string): any
			for _, child in children do
				if child.Name == name then
					return child
				end
			end
			return nil
		end
		function methods:GetAttribute(name: string): any
			return attributes[name]
		end
		function methods:GetAttributeChangedSignal(name: string): any
			if not attributeSignals[name] then
				attributeSignals[name] = signal()
			end
			return attributeSignals[name]
		end
		function methods:SetAttribute(name: string, value: any): ()
			if attributes[name] == value then
				return
			end
			attributes[name] = value
			if attributeSignals[name] then
				attributeSignals[name]:Fire()
			end
		end
		function methods:GetDescendants(): { any }
			local result = {}
			for _, child in children do
				table.insert(result, child)
				for _, descendant in child:GetDescendants() do
					table.insert(result, descendant)
				end
			end
			return result
		end
		function methods:Clear(): ()
			methods.clearCount += 1
		end
		function methods:Fire(...: any): ()
			methods.Event:Fire(...)
		end
		function methods:Destroy(): ()
			methods.Destroying:Fire()
		end
		function methods:addChild(child: any): ()
			table.insert(children, child)
		end
		function methods:removeChild(child: any): ()
			local index = table.find(children, child)
			if index then
				table.remove(children, index)
			end
			methods.ChildRemoved:Fire(child)
		end
		return setmetatable({}, {
			__index = function(_self: any, key: string): any
				if methods[key] ~= nil then
					return methods[key]
				end
				return props[key]
			end,
			__newindex = function(self: any, key: string, value: any): ()
				if props[key] == value then
					return
				end
				local oldValue = props[key]
				props[key] = value
				if key == "Parent" and oldValue ~= nil then
					oldValue:removeChild(self)
				end
				if key == "Parent" and value ~= nil then
					value:addChild(self)
					value.ChildAdded:Fire(self)
					local ancestor = value
					while ancestor do
						ancestor.DescendantAdded:Fire(self)
						ancestor = ancestor.Parent
					end
				end
				if propertySignals[key] then
					propertySignals[key]:Fire()
				end
				methods.Changed:Fire(key)
			end,
		})
	end
	local lighting = newInstance("Lighting")
	local workspace = newInstance("Workspace")
	local bloom = newInstance("BloomEffect")
	bloom.Name = "AuthoredBloom"
	bloom.Parent = lighting
	local disabledBloom = newInstance("BloomEffect")
	disabledBloom.Enabled = false
	disabledBloom.Parent = lighting
	local otherEffect = newInstance("ColorCorrectionEffect")
	otherEffect.Parent = lighting
	flush()
	local values: any = { PerformanceMode = initialOn }
	local settings = {
		Changed = signal(),
		Get = function(name: string): any
			return values[name]
		end,
	}
	local configLoader = assert(loadstring(sources.HUDConfig))
	local config = configLoader()
	local lightingConfig = {
		GAME_MAP_NAME = "GameMap",
		DIAGNOSTICS = { ALLOW_OUTSIDE_STUDIO = false },
		ATTRIBUTES = { DIAGNOSTICS_ENABLED = "DiagnosticsEnabled", DIAGNOSTIC_MODE = "DiagnosticMode" },
		MODES = { NORMAL = "Normal", NO_POST_PROCESSING = "NoPostProcessing", NEUTRAL_TERRAIN = "NeutralTerrain" },
	}
	local studio = true
	local storage = {
		Shared = {
			Config = { HUDConfig = "HUDConfig", WorldLightingConfig = "WorldLightingConfig" },
			Modules = { PlayerSettingsClient = "PlayerSettingsClient" },
		},
	}
	local services = {
		Lighting = lighting,
		ReplicatedStorage = storage,
		Workspace = workspace,
		RunService = {
			IsStudio = function(): boolean
				return studio
			end,
		},
	}
	local environment = setmetatable({
		game = {
			GetService = function(_self: any, name: string): any
				return services[name]
			end,
		},
		Instance = { new = newInstance },
		require = function(name: string): any
			if name == "HUDConfig" then
				return config
			end
			if name == "PlayerSettingsClient" then
				return settings
			end
			if name == "WorldLightingConfig" then
				return lightingConfig
			end
			error("Unexpected module dependency " .. name)
		end,
	}, { __index = getfenv() })
	local loader = assert(loadstring(sources.GraphicsQuality))
	setfenv(loader, environment)
	local quality = loader()
	local changes = {}
	quality.Changed:Connect(function(enabled: boolean): ()
		table.insert(changes, enabled)
	end)
	quality.Start()
	quality.Start()
	flush()
	expect(quality.IsOn() == initialOn, "Start reads the saved performance setting")
	expect(lighting.GlobalShadows == (initialShadows and not initialOn), "Start applies the saved setting to shadows")
	expect(
		bloom.Enabled == not initialOn and not disabledBloom.Enabled,
		"Start preserves authored true/false Bloom values"
	)
	local function setMode(enabled: boolean): ()
		values.PerformanceMode = enabled
		settings.Changed:Fire("PerformanceMode", enabled)
		flush()
	end
	setMode(false)
	expect(lighting.GlobalShadows == initialShadows, "Turning off restores authored shadows, including authored false")
	expect(bloom.Enabled and not disabledBloom.Enabled, "Turning off restores each Bloom's authored state")
	setMode(true)
	expect(quality.ParticleScale() == 0.4, "Performance particle scale is the approved 0.4")
	expect(not lighting.GlobalShadows and not bloom.Enabled, "Performance mode suppresses shadows and Bloom")
	expect(otherEffect.Enabled, "Other post effects retain their owner state")
	lighting.GlobalShadows = true
	bloom.Enabled = true
	flush()
	expect(
		not lighting.GlobalShadows and not bloom.Enabled,
		"Server lighting writes are re-suppressed after property signals"
	)
	local lateBloom = newInstance("BloomEffect")
	lateBloom.Name = "LateReplicatedBloom"
	lateBloom.Parent = lighting
	flush()
	expect(
		not lateBloom.Enabled and quality.GetEnabled(lateBloom),
		"Late replicated Bloom is suppressed with its desired state intact"
	)
	local raidLoader = assert(loadstring(sources.RaidLighting))
	setfenv(
		raidLoader,
		setmetatable({
			GraphicsQuality = quality,
			Lighting = lighting,
			PRESENTATION = { COLOR_CORRECTION_NAME = "RaidGrade", BLOOM_NAME = "AuthoredBloom" },
			warnOnce = function(): () end,
		}, { __index = getfenv() })
	)
	local raid = raidLoader()
	raid.Bind()
	bloom.Intensity = 2.4
	bloom.Size = 56
	bloom.Threshold = 0.25
	quality.SetEnabled(bloom, true)
	flush()
	expect(not bloom.Enabled, "Raid owner enable intent cannot override performance suppression")
	expect(quality.GetEnabled(bloom) == true, "Raid baseline captures desired true, never the forced false")
	raid.Restore()
	flush()
	expect(not bloom.Enabled, "Actual raid restore honors the overlay while performance mode is on")
	expect(
		bloom.Intensity == 0.8 and bloom.Size == 24 and bloom.Threshold == 1.1,
		"Actual raid restore retains numeric baseline ownership"
	)
	bloom.Intensity, bloom.Size, bloom.Threshold = 2.4, 56, 0.25
	setMode(false)
	expect(
		lighting.GlobalShadows and bloom.Enabled and lateBloom.Enabled,
		"Turning off restores latest server and late-effect intent"
	)
	expect(
		bloom.Intensity == 2.4 and bloom.Size == 56 and bloom.Threshold == 0.25,
		"Raid tweened numeric Bloom values are never reset by quality"
	)
	setMode(true)
	local map = newInstance("Folder")
	map.Name = "GameMap"
	map.Parent = workspace
	flush()
	map:SetAttribute("DiagnosticsEnabled", true)
	map:SetAttribute("DiagnosticMode", "NoPostProcessing")
	flush()
	bloom.Enabled = false
	setMode(false)
	expect(
		not bloom.Enabled and not lateBloom.Enabled,
		"Server diagnostic false writes hidden by performance suppression remain off"
	)
	map:SetAttribute("DiagnosticMode", "Normal")
	flush()
	expect(bloom.Enabled and lateBloom.Enabled, "Leaving server diagnostics restores owner intent")
	map:SetAttribute("DiagnosticMode", "NeutralTerrain")
	flush()
	expect(not bloom.Enabled, "Neutral terrain diagnostic also suppresses Bloom")
	map.Parent = nil
	flush()
	expect(bloom.Enabled, "Removing the observed diagnostic map restores Bloom")
	studio = false
	map.Parent = workspace
	flush()
	expect(bloom.Enabled, "Unauthorized diagnostic attributes cannot disable live-place Bloom")
	studio = true
	map.Parent = nil
	flush()
	quality.SetEnabled(bloom, false)
	setMode(true)
	setMode(false)
	expect(not bloom.Enabled, "Raid-owned disabled baseline survives a full quality toggle")
	lighting.GlobalShadows = false
	flush()
	setMode(true)
	setMode(false)
	expect(not lighting.GlobalShadows, "Latest observed server shadows false survives a quality cycle")
	local fx = newInstance("ParticleEmitter")
	quality.SuppressInPerformanceMode(fx)
	quality.SetConstructionHidden(fx, true)
	flush()
	expect(not fx.Enabled and quality.GetEnabled(fx), "Construction hides an effect without losing authored intent")
	setMode(true)
	quality.SetConstructionHidden(fx, false)
	flush()
	expect(not fx.Enabled, "Construction completion cannot resurrect a performance-disabled effect")
	setMode(false)
	expect(fx.Enabled, "Completing construction while quality is on restores once both suppressors clear")
	quality.SetConstructionHidden(fx, true)
	setMode(true)
	setMode(false)
	expect(not fx.Enabled, "Turning quality off cannot resurrect construction-hidden effects")
	quality.SetConstructionHidden(fx, false)
	flush()
	expect(fx.Enabled, "Construction unhide restores the authored baseline")
	local constructionStage = "Hidden"
	local constructionLoader = assert(loadstring(sources.Construction))
	setfenv(
		constructionLoader,
		setmetatable({
			GraphicsQuality = quality,
			getStage = function(): string
				return constructionStage
			end,
			getStartedAt = function(): any
				return nil
			end,
		}, { __index = getfenv() })
	)
	local construction = constructionLoader()
	local root = {
		instance = newInstance("Folder"),
		kind = "Generator",
		parts = {},
		effects = {},
		revision = 0,
		stage = "Hidden",
	}
	local constructionFx = newInstance("ParticleEmitter")
	quality.SuppressInPerformanceMode(constructionFx)
	construction.Observe(root, constructionFx)
	flush()
	expect(not constructionFx.Enabled, "Actual construction DescendantAdded handler hides a late effect")
	setMode(true)
	constructionStage = "Visible"
	construction.Reconcile(root)
	flush()
	expect(not constructionFx.Enabled, "Actual construction completion preserves performance suppression")
	setMode(false)
	expect(constructionFx.Enabled, "Actual construction completion restores after quality turns off")
	constructionStage = "Hidden"
	construction.Reconcile(root)
	setMode(true)
	setMode(false)
	expect(not constructionFx.Enabled, "Actual construction hidden state survives quality toggles")
	constructionStage = "Visible"
	construction.Reconcile(root)
	flush()
	expect(constructionFx.Enabled, "Actual construction reconcile restores once visible")
	setMode(true)
	local lateLight = newInstance("PointLight")
	quality.SuppressInPerformanceMode(lateLight)
	flush()
	expect(not lateLight.Enabled, "Late-created managed lights honor performance mode immediately")
	quality.SetEnabled(lateLight, false)
	setMode(false)
	expect(not lateLight.Enabled, "Owner stop while suppressed remains stopped when quality turns off")
	quality.SetEnabled(lateLight, true)
	flush()
	expect(lateLight.Enabled, "Owner can resume an effect after quality is off")
	local authoredOff = newInstance("Trail")
	authoredOff.Enabled = false
	quality.SuppressInPerformanceMode(authoredOff)
	quality.SetConstructionHidden(authoredOff, true)
	setMode(true)
	quality.SetConstructionHidden(authoredOff, false)
	setMode(false)
	expect(not authoredOff.Enabled, "Construction and performance never enable an authored-disabled trail")
	for _, className in { "ParticleEmitter", "Trail" } do
		local residual = newInstance(className)
		residual.Enabled = false
		quality.SuppressInPerformanceMode(residual)
		flush()
		local clearBefore = residual.clearCount
		setMode(true)
		expect(
			residual.clearCount == clearBefore + 1,
			"Performance entry clears lingering particles even when Enabled was already false"
		)
		quality.SetEnabled(residual, false)
		quality.SetEnabled(residual, false)
		flush()
		expect(
			residual.clearCount == clearBefore + 1,
			"Repeated suppressed owner ticks do not clear effects repeatedly"
		)
		setMode(false)
	end
	local before = #changes
	settings.Changed:Fire("MusicVolume", 0.25)
	settings.Changed:Fire("PerformanceMode", false)
	flush()
	expect(#changes == before, "Unrelated/unchanged settings and duplicate starts do not emit extra quality changes")
	setMode(true)
	expect(#changes == before + 1 and changes[#changes] == true, "A real change emits once with current mode")
	for _, original in { 0, 1, 2, 3, 6, 9, 13, 24, 200 } do
		local expected = if original == 0 then 0 else math.max(1, math.floor(original * 0.4 + 0.5))
		expect(
			quality.ScaleParticleCount(original) == expected,
			"Reduced particle count rounds and preserves nonzero feedback"
		)
	end
	for _, original in { -1, math.huge, 0 / 0 } do
		expect(quality.ScaleParticleCount(original) == 0, "Invalid particle count cannot reach Emit")
	end
	setMode(false)
	expect(quality.ParticleScale() == 1, "Quality off restores full particle scale")
	for _, original in { 0, 1, 2, 6, 24, 200 } do
		expect(
			quality.ScaleParticleCount(original) == original,
			"Quality off retains original positive particle counts"
		)
	end
	local emitLoader = assert(loadstring(sources.EmissionSites))
	setfenv(emitLoader, setmetatable({ GraphicsQuality = quality }, { __index = getfenv() }))
	local sites = emitLoader()
	for _, mode in { true, false } do
		setMode(mode)
		for _, site in sites do
			for _, original in { 0, 1, 3, 9, 24, 200 } do
				local expected = if original == 0
					then 0
					else math.max(1, math.floor(original * (if mode then 0.4 else 1) + 0.5))
				expect(site.evaluate(original) == expected, site.name .. " scales at the production emit site")
			end
		end
	end
	local explosionLoader = assert(loadstring(sources.ExplosionGroup))
	setfenv(explosionLoader, setmetatable({ GraphicsQuality = quality }, { __index = getfenv() }))
	local emitGroup = explosionLoader()
	local emitted = {}
	local group = {
		emissions = {
			{
				emitCount = 9,
				emitter = {
					Emit = function(_self: any, count: number): ()
						table.insert(emitted, count)
					end,
				},
			},
		},
	}
	local slot = { revision = 1, part = { Parent = workspace } }
	local delayedEmission = function(): ()
		emitGroup(slot, group, 1)
	end
	setMode(true)
	delayedEmission()
	expect(emitted[1] == 4, "Pending explosion emission reads the setting when the delay executes")
	setMode(false)
	delayedEmission()
	expect(emitted[2] == 9, "Delayed explosion resumes full counts after quality switches off")
	slot.revision = 2
	delayedEmission()
	expect(#emitted == 2, "Pool revision still rejects stale delayed explosion emission")
	local lodConfig = assert(loadstring(sources.POILODConfig))()
	local lodLoader = assert(loadstring(sources.POILODRules))
	setfenv(
		lodLoader,
		setmetatable({
			script = { Parent = { Parent = { Config = { POILODConfig = "POILODConfig" } } } },
			require = function(): any
				return lodConfig
			end,
		}, { __index = getfenv() })
	)
	local lod = lodLoader()
	local near = config.PERFORMANCE.POI_LOD_NEAR_STUDS
	expect(lod.Select(150, nil, true, nil) == 0, "Normal LOD keeps its authored near distance")
	expect(lod.Select(150, nil, true, near) == 1, "Performance LOD selects the far model earlier")
	expect(
		lod.Select(145, 0, true, near) == 1 and lod.Select(140, 0, true, near) == 0,
		"Performance LOD retains hysteresis"
	)
	expect(lod.Select(500, nil, true, near) == 2, "Performance LOD leaves distant model selection intact")
	expect(lod.Select(150, nil, false, near) == nil, "Performance LOD cannot reveal a hidden POI")
	fx:Destroy()
	flush()
	local clearsAfterDestroy = fx.clearCount
	local listenersAfterDestroy = fx.Changed.connectCount + fx.Destroying.connectCount
	quality.SetConstructionHidden(fx, false)
	quality.SuppressInPerformanceMode(fx)
	quality.SetEnabled(fx, false)
	setMode(true)
	setMode(false)
	expect(fx.Enabled, "Destroy cleanup removes the effect from later overlays")
	expect(fx.clearCount == clearsAfterDestroy, "Late owner cleanup does not clear a destroyed effect")
	expect(
		fx.Changed.connectCount + fx.Destroying.connectCount == listenersAfterDestroy,
		"Late owner cleanup does not reconnect a destroyed effect"
	)
end

scenario(false, false, true)
scenario(true, false, false)
scenario(true, true, true)
print("PASS " .. assertions .. " settings graphics assertions")
