--!strict
-- Builds the Signal Beacon effect templates in ReplicatedStorage.Shared.Assets.VFX
-- (docs/assets/signal-beacon.md section 3): SiteBeam, BeaconActivate, BeaconComplete, BeaconFail,
-- SupplyPodLanding and BeaconAirColumn. Run through the Studio MCP `execute_luau` in the game dev place's Edit
-- DataModel. Templates are instances in the place, not scripts, so Rojo doesn't sync them.
--
-- Textures are the raid-landing set already uploaded (docs/assets/test-raid-drop-landing.md).
-- VFXEmit attributes: EmitDelay, EmitCount (a burst), EmitDuration (Rate for that long); a Folder
-- with Start/End parts is a mesh motion (Duration, Easing). SiteBeam stays up: its Beams ship
-- enabled and it has no VFXEmit timing.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local vfx = game.ReplicatedStorage.Shared.Assets.VFX

local T = {
	Flare = "rbxassetid://126954945301712",
	SkyGlow = "rbxassetid://131050098679151",
	WideGlow = "rbxassetid://129002332518454",
	LensStreak = "rbxassetid://94941864878153",
	StreakTrail = "rbxassetid://135278241334869",
	ImpactFlash = "rbxassetid://97789049891982",
	Dust = "rbxassetid://81132481843803",
	DustRing = "rbxassetid://138903219197077",
}
local rgb = Color3.fromRGB
local CYAN, CYAN_HOT, CYAN_DEEP = rgb(91, 242, 250), rgb(225, 255, 255), rgb(20, 110, 140)
local AMBER, AMBER_HOT, AMBER_DEEP = rgb(255, 150, 50), rgb(255, 225, 160), rgb(150, 50, 10)

local function colors(...: any): ColorSequence
	local a = { ... }
	local k = {}
	for i = 1, #a, 2 do
		table.insert(k, ColorSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return ColorSequence.new(k)
end

local function numbers(...: number): NumberSequence
	local a = { ... }
	local k = {}
	for i = 1, #a, 2 do
		table.insert(k, NumberSequenceKeypoint.new(a[i], a[i + 1]))
	end
	return NumberSequence.new(k)
end

local function emitter(parent: Instance, name: string, p: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.Rate = 0
	for key, value in p do
		if key ~= "attrs" then
			(e :: any)[key] = value
		end
	end
	for key, value in p.attrs or {} do
		e:SetAttribute(key, value)
	end
	e.Parent = parent
	return e
end

local function root(model: Model): Part
	local part = Instance.new("Part")
	part.Name = "Root"
	part.Size = Vector3.one
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency, part.CastShadow = 1, false
	part.CFrame = CFrame.identity
	part.Parent = model
	model.PrimaryPart = part
	return part
end

local function attachment(parent: Instance, name: string, position: Vector3?): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position or Vector3.zero
	a.Parent = parent
	return a
end

local function newModel(name: string, description: string): Model
	local old = vfx:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Description", description .. " Brief: docs/assets/signal-beacon.md")
	return model
end

-- SiteBeam: a 250-stud cyan light column with a slow upward scroll, one slow base glow.
do
	local model = newModel(
		"SiteBeam",
		"Light column marking a revealed site for the rest of the run: two Beams from Base to Top (250 studs), a billboard glow that reads through the haze at 400+ studs, and one slow base glow."
	)
	local r = root(model)
	local base = attachment(r, "Base")
	local top = attachment(r, "Top", Vector3.new(0, 250, 0))
	local core = Instance.new("Beam")
	core.Name = "Core"
	core.Attachment0, core.Attachment1 = base, top
	core.Texture = T.LensStreak
	-- One streak stretched over the whole column (a scrolling wrap read as dashes at range).
	core.TextureMode = Enum.TextureMode.Stretch
	core.Width0, core.Width1 = 7, 4
	core.FaceCamera = true
	core.LightEmission, core.LightInfluence, core.Brightness = 1, 0, 16
	core.Color = colors(0, CYAN_HOT, 0.25, CYAN, 1, CYAN)
	core.Transparency = numbers(0, 0, 0.55, 0.15, 0.85, 0.6, 1, 1)
	core.Segments = 10
	core.Parent = r
	local glow = Instance.new("Beam")
	glow.Name = "Glow"
	glow.Attachment0, glow.Attachment1 = base, top
	glow.Texture = T.SkyGlow
	glow.TextureMode = Enum.TextureMode.Wrap
	glow.TextureLength = 45
	glow.TextureSpeed = 0.06
	glow.Width0, glow.Width1 = 26, 16
	glow.FaceCamera = true
	glow.LightEmission, glow.LightInfluence, glow.Brightness = 1, 0, 6
	glow.Color = colors(0, CYAN, 1, CYAN_DEEP)
	glow.Transparency = numbers(0, 0.2, 0.55, 0.45, 1, 1)
	glow.Segments = 10
	glow.Parent = r
	-- Beams fade into the runtime haze (Atmosphere density 0.5, haze 2) well before 400 studs; a
	-- BillboardGui glow draws over it. 500 studs tall and centred on the base, so the terrain hides
	-- the lower half and the visible half is brightest at the ground, fading over 250 studs.
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DistanceGlow"
	billboard.Adornee = r
	billboard.Size = UDim2.fromScale(16, 500)
	billboard.LightInfluence = 0
	billboard.Brightness = 3
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 2000
	billboard.ClipsDescendants = false
	billboard.ResetOnSpawn = false
	local column = Instance.new("ImageLabel")
	column.Name = "Column"
	column.Size = UDim2.fromScale(1, 1)
	column.BackgroundTransparency = 1
	column.Image = T.SkyGlow
	column.ImageColor3 = CYAN
	column.ImageTransparency = 0.15
	column.ScaleType = Enum.ScaleType.Stretch
	column.Parent = billboard
	billboard.Parent = r
	local pool = emitter(base, "BaseGlow", {
		Texture = T.WideGlow,
		Rate = 0.8,
		Enabled = true,
		Lifetime = NumberRange.new(3, 3.5),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 10, 1, 15),
		Transparency = numbers(0, 1, 0.25, 0.7, 1, 1),
		Color = colors(0, CYAN, 1, CYAN_DEEP),
		LightEmission = 1,
		Brightness = 1.5,
		LockedToPart = true,
	})
	pool:SetAttribute("PerformanceOptional", true)
	model.Parent = vfx
end

-- BeaconActivate: sparks run up the mast (a mesh motion from 15 studs below), then a cyan pulse.
do
	local model = newModel(
		"BeaconActivate",
		"Switch-on at BeamOrigin: sparks running up the mast, then a cyan pulse and star (1.4 s)."
	)
	local r = root(model)
	local runner = Instance.new("Folder")
	runner.Name = "Runner"
	runner:SetAttribute("EmitDelay", 0)
	runner:SetAttribute("Duration", 0.45)
	runner:SetAttribute("Easing", "Quad")
	runner:SetAttribute("EasingDirection", "In")
	local start = Instance.new("Part")
	start.Name = "Start"
	start.Size = Vector3.one * 0.2
	start.Anchored, start.CanCollide, start.CanQuery, start.CanTouch = true, false, false, false
	start.Transparency = 1
	start.CFrame = CFrame.new(0, -15, 0)
	start.Parent = runner
	local finish = start:Clone()
	finish.Name = "End"
	finish.CFrame = CFrame.new(0, 0, 0)
	finish.Parent = runner
	local head = attachment(start, "Head")
	emitter(head, "RunSparks", {
		Texture = T.SkyGlow,
		Rate = 140,
		Lifetime = NumberRange.new(0.2, 0.4),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 4,
		Size = numbers(0, 0.35, 1, 0),
		Color = colors(0, CYAN_HOT, 0.5, CYAN, 1, CYAN_DEEP),
		LightEmission = 1,
		Brightness = 6,
		attrs = { EmitDelay = 0, EmitDuration = 0.45 },
	})
	emitter(head, "RunHead", {
		Texture = T.SkyGlow,
		Rate = 40,
		Lifetime = NumberRange.new(0.08, 0.1),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 2.2, 1, 2.6),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 5,
		LockedToPart = true,
		attrs = { EmitDelay = 0, EmitDuration = 0.45 },
	})
	runner.Parent = model
	local tip = attachment(r, "Tip")
	emitter(tip, "Pulse", {
		Texture = T.WideGlow,
		Lifetime = NumberRange.new(0.55),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 2, 1, 12),
		Transparency = numbers(0, 0.1, 1, 1),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 3,
		attrs = { EmitDelay = 0.45, EmitCount = 1 },
	})
	emitter(tip, "Star", {
		Texture = T.Flare,
		Lifetime = NumberRange.new(0.18),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 6, 1, 3),
		Transparency = numbers(0, 0, 1, 1),
		Rotation = NumberRange.new(-20, 20),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 8,
		ZOffset = 1,
		attrs = { EmitDelay = 0.45, EmitCount = 1 },
	})
	emitter(tip, "TipSparks", {
		Texture = T.SkyGlow,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(6, 14),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Size = numbers(0, 0.3, 1, 0),
		Color = colors(0, CYAN_HOT, 0.5, CYAN, 1, CYAN_DEEP),
		LightEmission = 1,
		Brightness = 5,
		attrs = { EmitDelay = 0.46, EmitCount = 18 },
	})
	local light = Instance.new("PointLight")
	light.Name = "PulseLight"
	light.Color, light.Range, light.Brightness, light.Shadows = CYAN, 18, 3, false
	light.Enabled = false
	light:SetAttribute("EmitDelay", 0.45)
	light:SetAttribute("EmitDuration", 0.6)
	light.Parent = tip
	model.Parent = vfx
end

-- BeaconComplete: a bright flash, an upward burst, a ring spreading about 30 studs.
do
	local model = newModel(
		"BeaconComplete",
		"Success at BeamOrigin: flash, upward burst of streaks, a cyan ring spreading about 30 studs (2.6 s)."
	)
	local r = root(model)
	local tip = attachment(r, "Tip")
	emitter(tip, "Flash", {
		Texture = T.ImpactFlash,
		Lifetime = NumberRange.new(0.12),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 6, 1, 14),
		Transparency = numbers(0, 0, 1, 1),
		Rotation = NumberRange.new(-180, 180),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 10,
		ZOffset = 2,
		attrs = { EmitDelay = 0, EmitCount = 1 },
	})
	emitter(tip, "Halo", {
		Texture = T.WideGlow,
		Lifetime = NumberRange.new(1.0),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 8, 1, 22),
		Transparency = numbers(0, 0.2, 1, 1),
		Color = colors(0, CYAN, 1, CYAN_DEEP),
		LightEmission = 1,
		Brightness = 2,
		attrs = { EmitDelay = 0, EmitCount = 1 },
	})
	emitter(tip, "UpBurst", {
		Texture = T.LensStreak,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(40, 80),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(12, 12),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = numbers(0, 3, 1, 0),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 6,
		attrs = { EmitDelay = 0.03, EmitCount = 14 },
	})
	emitter(tip, "Sparkle", {
		Texture = T.Flare,
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(4, 12),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 2,
		Size = numbers(0, 0, 0.2, 1.2, 1, 0),
		Rotation = NumberRange.new(-45, 45),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 5,
		attrs = { EmitDelay = 0.05, EmitCount = 12 },
	})
	local ring = attachment(r, "Ring")
	emitter(ring, "Ring", {
		Texture = T.DustRing,
		Lifetime = NumberRange.new(1.1),
		Speed = NumberRange.new(0.001),
		EmissionDirection = Enum.NormalId.Top,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = numbers(0, 4, 0.6, 50, 1, 60),
		Transparency = numbers(0, 0.1, 0.7, 0.5, 1, 1),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 3,
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		attrs = { EmitDelay = 0.06, EmitCount = 1 },
	})
	local light = Instance.new("PointLight")
	light.Name = "FlashLight"
	light.Color, light.Range, light.Brightness, light.Shadows = CYAN, 30, 5, false
	light.Enabled = false
	light:SetAttribute("EmitDelay", 0)
	light:SetAttribute("EmitDuration", 1.2)
	light.Parent = tip
	model.Parent = vfx
end

-- BeaconFail: falling amber sparks and a puff of smoke.
do
	local model = newModel(
		"BeaconFail",
		"Power-down at BeamOrigin: falling amber sparks, a dim flicker and a puff of smoke (1.9 s)."
	)
	local r = root(model)
	local tip = attachment(r, "Tip")
	emitter(tip, "Pop", {
		Texture = T.Flare,
		Lifetime = NumberRange.new(0.1),
		Speed = NumberRange.new(0.001),
		Size = numbers(0, 3, 1, 1.5),
		Color = colors(0, AMBER_HOT, 1, AMBER),
		LightEmission = 1,
		Brightness = 5,
		attrs = { EmitDelay = 0, EmitCount = 1 },
	})
	emitter(tip, "FallSparks", {
		Texture = T.SkyGlow,
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(3, 8),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -14, 0),
		Drag = 0.6,
		Size = numbers(0, 0.3, 1, 0.05),
		Color = colors(0, AMBER_HOT, 0.4, AMBER, 1, AMBER_DEEP),
		LightEmission = 1,
		Brightness = 5,
		attrs = { EmitDelay = 0, EmitCount = 22 },
	})
	emitter(tip, "LateSparks", {
		Texture = T.SkyGlow,
		Lifetime = NumberRange.new(0.6, 1.0),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -14, 0),
		Size = numbers(0, 0.22, 1, 0.04),
		Color = colors(0, AMBER_HOT, 1, AMBER_DEEP),
		LightEmission = 1,
		Brightness = 4,
		attrs = { EmitDelay = 0.45, EmitCount = 8 },
	})
	local smoke = emitter(tip, "Smoke", {
		Texture = T.Dust,
		Lifetime = NumberRange.new(1.2, 1.8),
		Speed = NumberRange.new(1, 3),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(40, 40),
		Acceleration = Vector3.new(0, 1, 0),
		Size = numbers(0, 1.2, 1, 3.5),
		Transparency = numbers(0, 1, 0.15, 0.55, 1, 1),
		Rotation = NumberRange.new(-180, 180),
		Color = colors(0, rgb(120, 104, 96), 1, rgb(70, 68, 70)),
		LightEmission = 0,
		LightInfluence = 0.7,
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		attrs = { EmitDelay = 0.05, EmitCount = 4 },
	})
	smoke:SetAttribute("PerformanceOptional", true)
	local light = Instance.new("PointLight")
	light.Name = "FailLight"
	light.Color, light.Range, light.Brightness, light.Shadows = AMBER, 12, 2, false
	light.Enabled = false
	light:SetAttribute("EmitDelay", 0)
	light:SetAttribute("EmitDuration", 0.35)
	light.Parent = tip
	model.Parent = vfx
end

-- SupplyPodLanding: the raid landing at 0.36 scale, no sky gather, a 0.6 s steep streak, tinted
-- toward the beacon's cyan with dust and rocks left regolith.
do
	local IMPACT_SCALE, STREAK_SECONDS = 0.36, 0.6
	local RAID_STREAK_DELAY, RAID_IMPACT_TIME = 0.95, 1.18
	local TINT, TINT_BLEND = rgb(120, 225, 255), 0.6
	local MATTER = {
		ColumnDust = true,
		ColumnDark = true,
		HangHaze = true,
		Skirt = true,
		RingDust = true,
		Debris = true,
		ScatterBlack = true,
		StarsBlack = true,
		Backing = true,
	}
	local old = vfx:FindFirstChild("SupplyPodLanding")
	if old then
		old:Destroy()
	end
	local effect = vfx.RaidLanding:Clone()
	effect.Name = "SupplyPodLanding"
	effect.SkyGatherShell:Destroy()
	effect.Root.SkyPoint:Destroy()
	local function scaleSequence(sequence: NumberSequence, k: number): NumberSequence
		local kp = {}
		for _, p in sequence.Keypoints do
			table.insert(kp, NumberSequenceKeypoint.new(p.Time, p.Value * k, p.Envelope * k))
		end
		return NumberSequence.new(kp)
	end
	local function shiftDelay(instance: Instance, seconds: number)
		local delay = instance:GetAttribute("EmitDelay")
		if type(delay) == "number" then
			instance:SetAttribute("EmitDelay", math.max(0, delay + seconds))
		end
	end
	local streak = effect.Streak
	streak:SetAttribute("EmitDelay", 0)
	streak:SetAttribute("Duration", STREAK_SECONDS)
	streak.Start.CFrame = CFrame.new(8, 90, 4)
	for _, d in streak:GetDescendants() do
		shiftDelay(d, -RAID_STREAK_DELAY)
		if d:GetAttribute("EmitDuration") ~= nil then
			d:SetAttribute("EmitDuration", STREAK_SECONDS + 0.01)
		end
		if d:IsA("ParticleEmitter") then
			d.Size = scaleSequence(d.Size, 0.5)
		end
		if d:IsA("Attachment") and d.Name ~= "Head" and d.Name ~= "Tail" then
			d.Position *= 0.45
		end
	end
	for _, a in effect.Root:GetChildren() do
		if a:IsA("Attachment") then
			a.Position *= IMPACT_SCALE
		end
	end
	for _, d in effect.Root:GetDescendants() do
		shiftDelay(d, STREAK_SECONDS - RAID_IMPACT_TIME)
		if d:IsA("ParticleEmitter") then
			d.Size = scaleSequence(d.Size, IMPACT_SCALE)
			d.Speed = NumberRange.new(d.Speed.Min * IMPACT_SCALE, d.Speed.Max * IMPACT_SCALE)
			d.Acceleration *= IMPACT_SCALE
		elseif d:IsA("PointLight") or d:IsA("SpotLight") then
			d.Range *= 0.5
		end
	end
	local hue, sat = TINT:ToHSV()
	local function tint(c: Color3): Color3
		local _, s, v = c:ToHSV()
		return c:Lerp(Color3.fromHSV(hue, math.max(s, sat), v), TINT_BLEND)
	end
	local function tintSequence(sequence: ColorSequence): ColorSequence
		local kp = {}
		for _, p in sequence.Keypoints do
			table.insert(kp, ColorSequenceKeypoint.new(p.Time, tint(p.Value)))
		end
		return ColorSequence.new(kp)
	end
	for _, d in effect:GetDescendants() do
		if d:IsA("ParticleEmitter") and MATTER[d.Name] then
			continue
		end
		if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") then
			d.Color = tintSequence(d.Color)
		elseif d:IsA("Light") then
			d.Color = tint(d.Color)
		elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
			d.Color = tint(d.Color)
		end
	end
	effect:SetAttribute("ImpactTime", STREAK_SECONDS)
	effect:SetAttribute(
		"Description",
		"Supply pod landing at camp: a short steep streak and a dust impact, the raid landing at 0.36 scale tinted cyan. Built by assets/vfx/SignalBeacon/build_beacon_fx.luau. Brief: docs/assets/signal-beacon.md"
	)
	effect.Parent = vfx
end

-- BeaconAirColumn: a finished beacon's light column (docs/specs/beacon-oxygen-zone.md), the looping
-- cousin of BeaconComplete's upward streaks. Always on, so lean: two Beams with their own scrolls
-- and one slow streak emitter (about 11 alive), no light or billboard. Thinner and dimmer than
-- SiteBeam and starting at the mast's tip, so it doesn't read as a marked site. The client puts
-- Base on the mast's BeamOrigin and suppresses the emitter in Performance Mode.
do
	local HEIGHT = 150
	local model = newModel(
		"BeaconAirColumn",
		"A finished beacon's air column, kept up for the rest of the run: two Beams from the mast's tip (150 studs) with streaks scrolling up, and one slow upward streak emitter. Built by assets/vfx/SignalBeacon/build_beacon_fx.luau. Spec: docs/specs/beacon-oxygen-zone.md."
	)
	local r = root(model)
	local base = attachment(r, "Base")
	local top = attachment(r, "Top", Vector3.new(0, HEIGHT, 0))
	-- Untextured: a stretched streak texture left most of a 150-stud beam clear (Studio, 2026-11-22),
	-- so the core is a plain thin glowing line, hot at the tip.
	local core = Instance.new("Beam")
	core.Name = "Core"
	core.Attachment0, core.Attachment1 = base, top
	core.Texture = ""
	core.Width0, core.Width1 = 1.1, 0.8
	core.FaceCamera = true
	core.LightEmission, core.LightInfluence, core.Brightness = 1, 0, 3
	core.Color = colors(0, CYAN_HOT, 0.15, CYAN, 1, CYAN)
	-- Eased in over the first 3% so it rises out of the tip light instead of starting on a hard edge.
	core.Transparency = numbers(0, 0.6, 0.03, 0.2, 0.6, 0.5, 1, 1)
	core.Segments = 12
	core.Parent = r
	local rise = Instance.new("Beam")
	rise.Name = "Rise"
	rise.Attachment0, rise.Attachment1 = base, top
	rise.Texture = T.SkyGlow
	rise.TextureMode = Enum.TextureMode.Wrap
	rise.TextureLength = 30
	-- A soft glow scrolling from Base toward Top (SiteBeam's Glow scrolls up the same way).
	rise.TextureSpeed = 0.5
	rise.Width0, rise.Width1 = 12, 7
	rise.FaceCamera = true
	rise.LightEmission, rise.LightInfluence, rise.Brightness = 1, 0, 8
	rise.Color = colors(0, CYAN, 1, CYAN_DEEP)
	rise.Transparency = numbers(0, 0.7, 0.05, 0.1, 0.6, 0.4, 1, 1)
	rise.Segments = 12
	rise.Parent = r
	local streaks = emitter(base, "Streaks", {
		Texture = T.LensStreak,
		Rate = 8,
		Enabled = true,
		Lifetime = NumberRange.new(1.2, 1.6),
		Speed = NumberRange.new(30, 45),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(4, 4),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = numbers(0, 2.4, 1, 0),
		Transparency = numbers(0, 0.2, 0.7, 0.4, 1, 1),
		Color = colors(0, CYAN_HOT, 1, CYAN),
		LightEmission = 1,
		Brightness = 6,
	})
	streaks:SetAttribute("PerformanceOptional", true)
	model.Parent = vfx
end

ChangeHistoryService:SetWaypoint("Build Signal Beacon effects")
return "built SiteBeam, BeaconActivate, BeaconComplete, BeaconFail, SupplyPodLanding, BeaconAirColumn"
