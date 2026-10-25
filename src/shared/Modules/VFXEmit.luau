--!strict
-- Plays effects authored as instances with attributes, the convention the
-- popular VFX editors share, so an artist can open and tune what an agent
-- builds. Port of the roblox-vfx-animation skill's emit template (MIT, see
-- .claude/skills/roblox-vfx-animation). Require it from client code; effects
-- are presentation.
--
--   local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)
--   local handle = VFXEmit.play(ReplicatedStorage.Shared.Assets.VFX.Slam, hitCFrame)
--   handle:freeze(0.06)          -- hitstop
--   VFXEmit.emit(tool.Blade)     -- an effect already in place (a weapon, an aura)
--
-- Attributes it reads:
--   ParticleEmitter  EmitDelay, EmitCount (a burst), EmitDuration (emit at Rate for that long)
--   Beam, Trail      EmitDelay, EmitDuration (enabled for that long)
--   PointLight, SpotLight, SurfaceLight
--                    EmitDelay, EmitDuration (on, then Brightness fades to 0 over it)
--   Mesh motion      a Model or Folder holding BaseParts named Start and End.
--                    Start is shown and moves to End's CFrame, Size, Transparency
--                    and Color (and a SpecialMesh's Scale) over Duration seconds;
--                    Decals on Start fade to the Transparency of End's same-named Decal.
--                    Container attributes: EmitDelay, Duration, Easing ("Quad"),
--                    EasingDirection ("Out"), Spin (degrees about Start's up axis).
--   The effect root  EffectDuration overrides when the effect ends, for an
--                    effect whose emitters run on their own without attributes.
--
-- EmitDelay is absolute, counted from the effect's start; editors that set a
-- delay on a group write it onto every descendant, so delays are not summed.
--
-- One clock drives everything, scaled by the handle's time scale, which also
-- multiplies every emitter's own TimeScale and stretches every trail's Lifetime:
-- setTimeScale(0.1) is slow motion and freeze(seconds) is hitstop for
-- particles, trails and meshes alike. VFXCapture relies on the handle's time,
-- finished, root, setTimeScale and stop.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type Properties = { [string]: any }
type ScheduledEvent = { at: number, run: () -> () }
type Track = { from: number, seconds: number, step: (number) -> () }
type TrailEntry = { trail: Trail, lifetime: number }
type DecalFade = { decal: Decal, from: number, to: number }
type MeshMotion = { container: Instance, start: BasePart, finish: BasePart }

export type Options = {
	parent: Instance?,
	timeScale: number?,
	onDone: (() -> ())?,
}

local CONFIG = GameConfig.VFX_EMIT
-- Trail.Lifetime stops at 20 s, which is as near to frozen as a trail gets.
local TRAIL_LIFETIME_LIMIT = 20

-- Performance Mode lowers burst counts on a running client. GraphicsQuality
-- reads player settings, so edit-mode previews and captures play full counts.
local scaleBurst: (number) -> number = function(count: number): number
	return count
end
if RunService:IsRunning() and RunService:IsClient() then
	scaleBurst = require(ReplicatedStorage.Shared.Modules.GraphicsQuality).ScaleParticleCount
end

local VFXEmit = {}

local Handle = {}
Handle.__index = Handle

export type Handle = typeof(setmetatable(
	{} :: {
		root: Instance,
		time: number,
		finished: boolean,
		_owned: boolean,
		_scale: number,
		_events: { ScheduledEvent },
		_tracks: { Track },
		_emitters: { ParticleEmitter },
		_timeScales: { [ParticleEmitter]: number },
		_trails: { TrailEntry },
		_restore: { [Instance]: Properties },
		_ending: number,
		_onDone: (() -> ())?,
		_connection: RBXScriptConnection?,
	},
	Handle
))

local function numberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	if typeof(value) == "number" and value == value then
		return value
	end
	if value ~= nil then
		warn(`VFXEmit: {instance:GetFullName()}.{name} should be a number, got {typeof(value)}`)
	end
	return nil
end

local function enumAttribute(instance: Instance, name: string, enumType: Enum, default: any): any
	local value = instance:GetAttribute(name)
	if value == nil then
		return default
	end
	local ok, item = pcall(function()
		return (enumType :: any)[value]
	end)
	if ok and item then
		return item
	end
	warn(`VFXEmit: {instance:GetFullName()}.{name} is not a valid {tostring(enumType)} name: {tostring(value)}`)
	return default
end

-- Schedules `run` at effect time `at`.
local function scheduleAt(self: Handle, at: number, run: () -> ()): ()
	table.insert(self._events, { at = at, run = run })
	self._ending = math.max(self._ending, at)
end

-- Runs `step(alpha)` every frame from `from` for `seconds` of effect time.
local function scheduleOver(self: Handle, from: number, seconds: number, step: (number) -> ()): ()
	table.insert(self._tracks, { from = from, seconds = math.max(seconds, 1e-3), step = step })
	self._ending = math.max(self._ending, from + seconds)
end

local function collectEmitter(self: Handle, emitter: ParticleEmitter): ()
	local delay = numberAttribute(emitter, "EmitDelay") or 0
	local count = numberAttribute(emitter, "EmitCount")
	local duration = numberAttribute(emitter, "EmitDuration")
	if count == nil and duration == nil then
		return
	end
	table.insert(self._emitters, emitter)
	-- An emitter's own TimeScale (lingering smoke at 0.7, say) is part of the
	-- design; the handle's time scale multiplies it rather than replacing it.
	local authored = emitter.TimeScale
	self._timeScales[emitter] = authored
	self._restore[emitter] = { Enabled = emitter.Enabled, TimeScale = authored }
	emitter.Enabled = false
	local lifetime = emitter.Lifetime.Max / math.max(authored, 0.05)
	if count ~= nil then
		local bounded = math.clamp(math.floor(count), 0, CONFIG.MAX_EMIT_COUNT)
		if bounded ~= count then
			warn(`VFXEmit: {emitter:GetFullName()} EmitCount {count} was bounded to {bounded}`)
		end
		local scaled = scaleBurst(bounded)
		scheduleAt(self, delay, function()
			emitter:Emit(scaled)
		end)
		self._ending = math.max(self._ending, delay + lifetime)
	end
	if duration ~= nil then
		scheduleAt(self, delay, function()
			emitter.Enabled = true
		end)
		scheduleAt(self, delay + duration, function()
			emitter.Enabled = false
		end)
		self._ending = math.max(self._ending, delay + duration + lifetime)
	end
end

local function collectRibbon(self: Handle, ribbon: Beam | Trail): ()
	local delay = numberAttribute(ribbon, "EmitDelay") or 0
	local duration = numberAttribute(ribbon, "EmitDuration")
	if duration == nil then
		return
	end
	-- Beam and Trail share Enabled, but the type checker can't index their union.
	local toggled: any = ribbon
	local restore: Properties = { Enabled = toggled.Enabled }
	self._restore[ribbon] = restore
	toggled.Enabled = false
	scheduleAt(self, delay, function()
		toggled.Enabled = true
	end)
	scheduleAt(self, delay + duration, function()
		toggled.Enabled = false
	end)
	if ribbon:IsA("Trail") then
		-- A trail fades in real time; its lifetime follows the time scale instead.
		restore.Lifetime = ribbon.Lifetime
		table.insert(self._trails, { trail = ribbon, lifetime = ribbon.Lifetime })
		self._ending = math.max(self._ending, delay + duration + ribbon.Lifetime)
	end
end

local function collectLight(self: Handle, light: Light): ()
	local delay = numberAttribute(light, "EmitDelay") or 0
	local duration = numberAttribute(light, "EmitDuration")
	if duration == nil then
		return
	end
	local brightness = light.Brightness
	self._restore[light] = { Enabled = light.Enabled, Brightness = brightness }
	light.Enabled = false
	scheduleAt(self, delay, function()
		light.Enabled = true
	end)
	scheduleOver(self, delay, duration, function(alpha: number)
		light.Brightness = brightness
			* (1 - TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	end)
	scheduleAt(self, delay + duration, function()
		light.Enabled = false
	end)
end

local function collectMesh(self: Handle, motion: MeshMotion): ()
	local container, start, finish = motion.container, motion.start, motion.finish
	local delay = numberAttribute(container, "EmitDelay") or 0
	local duration = numberAttribute(container, "Duration") or CONFIG.DEFAULT_MESH_SECONDS
	local style: Enum.EasingStyle = enumAttribute(container, "Easing", Enum.EasingStyle, Enum.EasingStyle.Quad)
	local direction: Enum.EasingDirection =
		enumAttribute(container, "EasingDirection", Enum.EasingDirection, Enum.EasingDirection.Out)
	local spin = math.rad(numberAttribute(container, "Spin") or 0)

	local fromCFrame, fromSize, fromTransparency, fromColor = start.CFrame, start.Size, start.Transparency, start.Color
	local toCFrame, toSize, toTransparency, toColor = finish.CFrame, finish.Size, finish.Transparency, finish.Color
	local startMesh = start:FindFirstChildOfClass("SpecialMesh")
	local finishMesh = finish:FindFirstChildOfClass("SpecialMesh")
	local startScale = if startMesh then startMesh.Scale else nil
	local finishScale = if finishMesh then finishMesh.Scale else nil
	if startMesh then
		self._restore[startMesh] = { Scale = startMesh.Scale }
	end
	-- Decals on Start fade to the Transparency of End's decal of the same name.
	-- A Decal is how a mesh shows a texture that fades: TextureID ignores alpha.
	local decals: { DecalFade } = {}
	for _, child in start:GetChildren() do
		if child:IsA("Decal") then
			local target = finish:FindFirstChild(child.Name)
			local to = if target and target:IsA("Decal") then target.Transparency else child.Transparency
			table.insert(decals, { decal = child, from = child.Transparency, to = to })
			self._restore[child] = { Transparency = child.Transparency }
			child.Transparency = 1
		end
	end
	-- End only carries the target values; it is never shown.
	if self._owned then
		finish:Destroy()
	else
		self._restore[finish] = { Transparency = finish.Transparency }
		finish.Transparency = 1
	end
	self._restore[start] = { CFrame = fromCFrame, Size = fromSize, Transparency = fromTransparency, Color = fromColor }
	start.Transparency = 1

	scheduleOver(self, delay, duration, function(alpha: number)
		local eased = TweenService:GetValue(alpha, style, direction)
		start.CFrame = fromCFrame:Lerp(toCFrame, eased) * CFrame.Angles(0, spin * eased, 0)
		start.Size = fromSize:Lerp(toSize, eased)
		start.Transparency = fromTransparency + (toTransparency - fromTransparency) * eased
		start.Color = fromColor:Lerp(toColor, eased)
		if startMesh and startScale and finishScale then
			startMesh.Scale = startScale:Lerp(finishScale, eased)
		end
		for _, entry in decals do
			entry.decal.Transparency = entry.from + (entry.to - entry.from) * eased
		end
	end)
	scheduleAt(self, delay + duration, function()
		start.Transparency = 1
		for _, entry in decals do
			entry.decal.Transparency = 1
		end
	end)
end

local function collect(self: Handle, root: Instance): ()
	local meshes: { MeshMotion } = {}
	local everything = root:GetDescendants()
	table.insert(everything, root)
	for _, instance in everything do
		if instance:IsA("BasePart") and self._owned then
			-- Effect parts never collide, cast shadows or answer raycasts.
			instance.Anchored = true
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
			instance.CastShadow = false
		end
		if instance:IsA("ParticleEmitter") then
			collectEmitter(self, instance)
		elseif instance:IsA("Beam") or instance:IsA("Trail") then
			collectRibbon(self, instance)
		elseif instance:IsA("Light") then
			collectLight(self, instance)
		elseif instance:IsA("Model") or instance:IsA("Folder") then
			local start = instance:FindFirstChild("Start")
			local finish = instance:FindFirstChild("End")
			if start and finish and start:IsA("BasePart") and finish:IsA("BasePart") then
				table.insert(meshes, { container = instance :: Instance, start = start, finish = finish })
			end
		end
	end
	-- Meshes last, so End is read before anything else could change it.
	for _, motion in meshes do
		collectMesh(self, motion)
	end
end

-- Advances the effect clock. Runs on Heartbeat for every live handle, so it
-- compacts its event and track lists in place instead of allocating new ones.
-- Tracks run before events, so an event at a track's end (hiding a mesh's
-- Start) lands after the track's last frame. A callback that stops the handle
-- ends the step at once, so nothing writes over the restored state.
local function step(self: Handle, dt: number): ()
	if self.finished then
		return
	end
	self.time += dt * self._scale
	local now = self.time

	local tracks = self._tracks
	local trackCount = #tracks
	local keptTracks = 0
	for index = 1, trackCount do
		local track = tracks[index]
		local running = true
		if now >= track.from then
			local alpha = math.min((now - track.from) / track.seconds, 1)
			track.step(alpha)
			if self.finished then
				return
			end
			running = alpha < 1
		end
		if running then
			keptTracks += 1
			tracks[keptTracks] = track
		end
	end
	for index = trackCount, keptTracks + 1, -1 do
		tracks[index] = nil
	end

	local events = self._events
	local eventCount = #events
	local keptEvents = 0
	for index = 1, eventCount do
		local event = events[index]
		if event.at <= now then
			event.run()
			if self.finished then
				return
			end
		else
			keptEvents += 1
			events[keptEvents] = event
		end
	end
	for index = eventCount, keptEvents + 1, -1 do
		events[index] = nil
	end

	-- MAX_EFFECT_SECONDS is a hard deadline, even with work still scheduled.
	local drained = now >= self._ending and keptEvents == 0 and keptTracks == 0
	if drained or now >= CONFIG.MAX_EFFECT_SECONDS then
		self:stop()
	end
end

function Handle.setTimeScale(self: Handle, scale: number): ()
	-- A finished effect has put back what it changed; scaling it again would undo that.
	if self.finished then
		return
	end
	self._scale = math.clamp(scale, 0, 1)
	for _, emitter in self._emitters do
		emitter.TimeScale = self._timeScales[emitter] * self._scale
	end
	for _, entry in self._trails do
		entry.trail.Lifetime = math.min(
			entry.lifetime / math.max(self._scale, entry.lifetime / TRAIL_LIFETIME_LIMIT),
			TRAIL_LIFETIME_LIMIT
		)
	end
end

-- Hitstop: holds particles and meshes for `seconds` of real time.
function Handle.freeze(self: Handle, seconds: number): ()
	local resume = self._scale
	self:setTimeScale(0)
	task.delay(seconds, function()
		if not self.finished then
			self:setTimeScale(resume)
		end
	end)
end

-- Ends the effect now. An owned copy is destroyed; an effect played in place
-- gets back the state it had before.
function Handle.stop(self: Handle): ()
	if self.finished then
		return
	end
	self.finished = true
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	if self._owned then
		self.root:Destroy()
	else
		for instance, properties in self._restore do
			local target: any = instance
			for name, value in properties do
				target[name] = value
			end
		end
	end
	local onDone = self._onDone
	if onDone then
		task.spawn(onDone)
	end
end

local function start(root: Instance, owned: boolean, options: Options?): Handle
	local resolved: Options = options or {}
	local self: Handle = setmetatable({
		root = root,
		time = 0,
		finished = false,
		_owned = owned,
		_scale = 1,
		_events = {},
		_tracks = {},
		_emitters = {},
		_timeScales = {},
		_trails = {},
		_restore = {},
		_ending = 0,
		_onDone = resolved.onDone,
		_connection = nil,
	}, Handle)
	collect(self, root)
	local override = numberAttribute(root, "EffectDuration")
	if override ~= nil then
		self._ending = override
	elseif #self._events == 0 and #self._tracks == 0 then
		warn(`VFXEmit: nothing under {root:GetFullName()} has EmitCount, EmitDuration or Start/End to play`)
	end
	self._ending = math.min(self._ending, CONFIG.MAX_EFFECT_SECONDS)
	self:setTimeScale(resolved.timeScale or 1)
	self._connection = RunService.Heartbeat:Connect(function(dt: number)
		step(self, dt)
	end)
	step(self, 0)
	return self
end

-- Clones `template` (a Model or a BasePart), places it at `cframe`, plays it
-- and destroys the copy when the last particle is gone.
function VFXEmit.play(template: Instance, cframe: CFrame, options: Options?): Handle
	local copy = template:Clone()
	if copy:IsA("Model") then
		copy:PivotTo(cframe)
	elseif copy:IsA("BasePart") then
		copy.CFrame = cframe
	else
		copy:Destroy()
		error(`VFXEmit.play: {template:GetFullName()} must be a Model or a BasePart`)
	end
	copy.Parent = if options and options.parent then options.parent else Workspace
	return start(copy, true, options)
end

-- Plays the effects under `root` where they already are, and restores them
-- afterwards. For an effect that lives on a weapon or a character.
function VFXEmit.emit(root: Instance, options: Options?): Handle
	return start(root, false, options)
end

return VFXEmit
